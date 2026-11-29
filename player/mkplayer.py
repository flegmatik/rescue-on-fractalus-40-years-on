#!/usr/bin/env python3
"""mkplayer.py - converter of the standalone music / sound player (player/): MODs + alien clips -> player data.

Run from player/:  python3 -I mkplayer.py [MOD_FOLDER]   (writes build/*.bin, build/data.inc, build/report.txt, build/ref_*.txt)
Every *.mod of the drop folder ../analysis/music/user/ (untracked; MOD_FOLDER or $ROF_MOD_DIR for another) that is a valid
ProTracker MOD of 4 / 8 / 12 channels becomes a menu song (rules: README "Adding songs").  Also needs ffmpeg + the alien
clips for the two creature sounds.
See README (player/README.txt) for the data formats; the format summary is repeated here:

POKEY / Covox event stream of a song (one stream per song; the Atari decodes it, no effect logic on the Atari):
  tick header  h:  $00-$7E  h events follow;  $80 + n: n + 1 empty ticks (n = 0..126)
  A song = the intro part (ticks 0..loop tick) and the body part (the rest + the loop-sync tick), each packed on its own (LZ4);
  the Atari plays the intro once and the body again and again.
  events:  b0 = pokey << 4 | reg (reg 0..7 = AUDF1, AUDC1 .. AUDF4, AUDC4; pokey 0 / 1)  b1 = value             a POKEY write
           b0 = $20 | ch (0-3)            b1 = sample id, b2 = level (0-15)                   Covox trigger (restart at the sample start, step 1.0)
           b0 = $24 | ch                  b1 = level                                          Covox volume level
           b0 = $28 | ch                                                                       Covox stop
           b0 = $2C | ch                  b1 = step lo (fraction), b2 = step hi (integer)     Covox step (8.8)
"""
import hashlib
import math
import os
import struct
import subprocess
import sys

HERE = os.path.dirname(os.path.realpath(__file__))
sys.path.insert(0, HERE)
import modplay                                          # noqa: E402
import pkinst                                           # noqa: E402

USER = os.path.join(HERE, '../analysis/music/user/')      # the drop folder (main() takes another from argv / $ROF_MOD_DIR)
OUT = os.path.join(HERE, 'build')
PAULA = 3546895.0
SLOTHZ = 15625 / 2.0                                    # PAL: 312 lines * 50 Hz / 2 = 7800 slots (Covox samples) / s
SLOTHZ = 312 * 50 / 2.0
MIXHZ = SLOTHZ
NATIVE214 = PAULA / 214.0                               # the drums' native sample rate (period 214)

# the channel layout of a MOD follows from its channel count (README "Adding songs")
PK4 = [('pk', 0, 0), ('pk', 0, 1), ('pk', 0, 2), ('pk', 0, 3)]
PK8 = PK4 + [('pk', 1, 0), ('pk', 1, 1), ('pk', 1, 2), ('pk', 1, 3)]
LAYOUTS = {4: PK4, 8: PK8, 12: [('cx', 0), ('cx', 1), ('cx', 2), ('cx', 3)] + PK8}
MAXSONGS = 6                                            # menu rows: player.s shows NSONGS + 4 entries between row 9 / 10 and row 18

# Covox sample (global ids): by the MOD instrument name
CVX_IDS = {'CVX SNARE': 0, 'CVX SNARE roll/ghost': 0, 'CVX KICK': 1, 'CVX HIHAT': 2, 'CVX CRASH': 3,
           'CVX TENOR TOM': 4, 'CVX BAGPIPE chanter': 5}
CVX_NAMES = ['SNARE', 'KICK', 'HIHAT', 'CRASH', 'TOM', 'PIPE']
CRASH_KEEP = 0.62                                       # fraction of the crash kept (its tail is -30 dB): fits bank 0


from pkmodel import PkModel, vol4, valid15, valid5   # noqa: E402  (the POKEY voice model: shared with vbxe/mkmusic.py)


def lvl_of(v):
    return (v * 15 + 32) // 64


def build_song(sd):
    mod = sd['mod']
    assert mod['nch'] == len(sd['layout'])
    ticks, loop, total = modplay.simulate(mod)
    nt = len(ticks)
    smp = mod['samples']
    instrs = {i + 1: pkinst.Instr(i + 1, s) for i, s in enumerate(smp) if s['name'].startswith('PK')}
    models = {c: PkModel(instrs) for c, l in enumerate(sd['layout']) if l[0] == 'pk'}
    pk = []                                         # per tick: {(pokey, voice): (audf, audc) | None}
    cx = []                                         # per tick: {ch: dict(trig, sid, lvl, step)}
    for t in range(nt):
        pt, ct = {}, {}
        for c, l in enumerate(sd['layout']):
            st = ticks[t][c]
            if l[0] == 'pk':
                pt[(l[1], l[2])] = models[c].state(st)
            else:
                name = smp[st['inst'] - 1]['name'] if st['inst'] else ''
                sid = CVX_IDS.get(name)
                if sid is None or not st['playing']:
                    ct[l[1]] = None
                    continue
                step = None
                if name == 'CVX BAGPIPE chanter' and st['period']:
                    step = pipe_step(st['period'])
                ct[l[1]] = dict(trig=st['trig'], sid=sid, lvl=lvl_of(st['vol']), step=step)
        pk.append(pt)
        cx.append(ct)
    stats = {}
    for m in models.values():
        for k, v in m.stats.items():
            stats[k] = max(stats.get(k, 0), v) if k.endswith('err') else stats.get(k, 0) + v
    return dict(sd=sd, mod=mod, ticks=ticks, pk=pk, cx=cx, loop=loop, total=total, stats=stats, instrs=instrs)


PIPE_STORED_LEN = 2304                                  # 9 pages: the loop of the bagpipe at 7800 Hz, page-aligned wrap
PIPE_NATIVE = 5072


def pipe_step(period):
    """8.8 step of the bagpipe (stored loop of PIPE_STORED_LEN bytes for PIPE_NATIVE native bytes) per Covox slot"""
    r = PIPE_STORED_LEN / float(PIPE_NATIVE)
    step = r * (PAULA / period) / MIXHZ
    return int(round(step * 256))


# ---------------------------------------------------------------- the stream encoder
def encode_song(S):
    nt = S['total']                                 # ticks of the song, 0..nt-1; the sync tick is the pass-2 state of the loop tick
    pk, cx = S['pk'], S['cx']
    loop = S['loop']
    shadow = {}
    cshadow = {}
    out = bytearray()
    events_per_tick = []
    tick_off = []
    ref = []                                        # reference: per tick the list of (kind, ...) writes in event order

    def tick_events(t, fresh_cx):
        ev = []
        writes = []
        want = pk[t]
        for pkn in (0, 1):
            for v in range(4):
                key = (pkn, v)
                if key not in want and key not in shadow:
                    continue
                w = want.get(key)
                cur = shadow.get(key, (0, 0))
                if w is None:
                    audf, audc = cur[0], 0
                else:
                    audf, audc = w
                if audf != cur[0]:
                    ev.append(bytes([pkn << 4 | 2 * v, audf]))
                if audc != cur[1]:
                    ev.append(bytes([pkn << 4 | 2 * v + 1, audc]))
                shadow[key] = (audf, audc)
        # Covox
        for ch, w in sorted(cx[t].items()):
            cur = cshadow.get(ch)
            if fresh_cx:
                cur = None
            if w is None:
                if cur is not None:
                    ev.append(bytes([0x28 | ch]))
                    cshadow[ch] = None
                continue
            if w['trig'] or cur is None:
                ev.append(bytes([0x20 | ch, w['sid'], w['lvl']]))
                if w['step'] is not None:
                    ev.append(bytes([0x2C | ch, w['step'] & 255, w['step'] >> 8]))
                cshadow[ch] = dict(sid=w['sid'], lvl=w['lvl'], step=w['step'])
            else:
                if w['lvl'] != cur['lvl']:
                    ev.append(bytes([0x24 | ch, w['lvl']]))
                if w['step'] is not None and w['step'] != cur['step']:
                    ev.append(bytes([0x2C | ch, w['step'] & 255, w['step'] >> 8]))
                cshadow[ch] = dict(sid=cur['sid'], lvl=w['lvl'], step=w['step'] if w['step'] is not None else cur['step'])
        return ev

    all_ev = []
    for t in range(nt):
        all_ev.append(tick_events(t, False))
    # loop-sync tick: pass-2 state of the loop tick; every Covox channel stopped first (a sample cannot be resumed)
    sync_ev = []
    for ch in sorted(cshadow):
        if cshadow[ch] is not None:
            sync_ev.append(bytes([0x28 | ch]))
            cshadow[ch] = None
    sync_ev += tick_events(nt, True)
    def pack(evlist):
        out = bytearray()
        empty = 0

        def flush():
            nonlocal empty
            while empty:
                k = min(empty, 127)
                out.append(0x80 + k - 1)
                empty -= k
        for ev in evlist:
            if not ev:
                empty += 1
                continue
            flush()
            assert len(ev) < 0x7F
            out.append(len(ev))
            for e in ev:
                out += e
        flush()
        return bytes(out)
    # intro = ticks 0..loop (played once), body = ticks loop + 1 .. nt - 1 + the sync tick (loops: the Atari restarts the
    # body's packed stream when it ends, no jump needed).  A tick of the body never ends in an empty run across the parts.
    intro = pack(all_ev[:loop + 1])
    body = pack(all_ev[loop + 1:] + [sync_ev])
    return intro, body


def part_ticks(stream):
    """number of ticks of a packed (unpacked LZ) part"""
    p = 0
    n = 0
    while p < len(stream):
        h = stream[p]
        p += 1
        if h >= 0x80:
            n += h - 0x80 + 1
            continue
        n += 1
        for _ in range(h):
            b0 = stream[p]
            p += 1
            p += EVLEN[b0]
    return n


EVLEN = {}
for _b in range(0x30):
    EVLEN[_b] = (1 if _b < 0x18 else 2 if _b < 0x24 else 1 if _b < 0x28 else 0 if _b < 0x2C else 2)


def decode_ticks(data):
    """reference decoder of one part: yields per tick the list of events (tuples) in stream order"""
    p = 0
    while p < len(data):
        h = data[p]
        p += 1
        if h >= 0x80:
            for _ in range(h - 0x80 + 1):
                yield []
            continue
        ev = []
        for _ in range(h):
            b0 = data[p]
            p += 1
            if b0 < 0x18 and (b0 & 8) == 0:
                ev.append(('pk', b0 >> 4, b0 & 7, data[p]))
            elif b0 < 0x24:
                ev.append(('cxt', b0 & 3, data[p], data[p + 1]))
            elif b0 < 0x28:
                ev.append(('cxv', b0 & 3, data[p]))
            elif b0 < 0x2C:
                ev.append(('cxs', b0 & 3))
            elif b0 < 0x30:
                ev.append(('cxp', b0 & 3, data[p] | data[p + 1] << 8))
            else:
                raise SystemExit('bad event %02X' % b0)
            p += EVLEN[b0]
        yield ev


def play_ticks(intro, body, n):
    """the tick event lists the Atari decodes: intro once, then the body forever"""
    k = 0
    for ev in decode_ticks(intro):
        if k >= n:
            return
        yield ev
        k += 1
    while k < n:
        for ev in decode_ticks(body):
            if k >= n:
                return
            yield ev
            k += 1


def pokey_writes(ev):
    """the POKEY register writes (pokey, reg 0-7, value) of one tick's events, in order"""
    return [(e[1], e[2], e[3]) for e in ev if e[0] == 'pk']


def verify_song(S, intro, body):
    """the reference decoder must reproduce the converter's POKEY states for 3 loops (the loop-sync tick included)"""
    nt, loop = S['total'], S['loop']
    st = {}
    n = nt + 2 * (nt - loop)
    t = 0
    bodylen = nt - loop                              # body ticks incl. the sync tick
    for ev in play_ticks(intro, body, n):
        for pk, reg, val in pokey_writes(ev):
            st[(pk, reg // 2)] = (val, st.get((pk, reg // 2), (0, 0))[1]) if reg % 2 == 0 else \
                (st.get((pk, reg // 2), (0, 0))[0], val)
        if t <= loop:
            want = S['pk'][t]
        else:
            u = (t - loop - 1) % bodylen
            want = S['pk'][loop + 1 + u] if u < bodylen - 1 else S['pk'][nt]
        for key, w in want.items():
            cur = st.get(key, (0, 0))
            if w is None:
                assert cur[1] == 0, ('not silent', S['sd']['key'], t, key, cur)
            else:
                assert cur[1] == w[1] and (cur[1] & 15 == 0 or cur[0] == w[0]), ('mismatch', S['sd']['key'], t, key, cur, w)
        t += 1


# ---------------------------------------------------------------- samples: resampling to the mixing rate
def sinc(x):
    return 1.0 if x == 0 else math.sin(math.pi * x) / (math.pi * x)


def resample(data, ratio, cyclic=False, cutoff=0.9, lobes=8):
    """windowed-sinc resample of data (signed ints) by `ratio` (out rate / in rate); cyclic: the data is a loop"""
    n = len(data)
    m = int(round(n * ratio))
    fc = min(1.0, ratio) * cutoff                      # cutoff, in units of the input Nyquist
    half = int(math.ceil(lobes / fc))
    out = []
    for i in range(m):
        c = i / ratio if not cyclic else i * n / float(m)
        j0 = int(math.floor(c)) - half
        acc = 0.0
        for j in range(j0, j0 + 2 * half + 1):
            if cyclic:
                v = data[j % n]
            elif 0 <= j < n:
                v = data[j]
            else:
                continue
            x = (j - c)
            w = 0.5 + 0.5 * math.cos(math.pi * x / (half + 1)) if abs(x) <= half else 0.0
            acc += v * fc * sinc(fc * x) * w
        out.append(acc)
    return out


def to_i8(v, scale=1.0):
    return [max(-127, min(127, int(round(x * scale)))) for x in v]


from sndproc import biquad_lowshelf, highpass, compress, alien_sound   # noqa: E402  (shared with vbxe/mksnd.py)


# ---------------------------------------------------------------- the data banks
def page_pad(b):
    return bytes(b) + bytes((-len(b)) % 256)


def to_bytes(v):
    return bytes(x & 255 for x in v)


def collect_covox(src):
    """src: slot name -> the MOD sample (collected by instrument name, see load_mods) -> dict(slot name -> stored samples)
    for the Covox drums and the bagpipe that exist in the loaded MODs"""
    ratio = MIXHZ / NATIVE214
    out = {}
    for nm in ('SNARE', 'KICK', 'HIHAT', 'TOM', 'CRASH'):
        if nm not in src:
            continue
        d = src[nm]['data']
        if nm == 'CRASH':
            d = d[:int(len(d) * CRASH_KEEP)]
        r = resample(d, ratio)
        if nm == 'CRASH':                                           # fade the cut tail
            fade = min(300, len(r))
            for i in range(fade):
                r[len(r) - 1 - i] *= i / float(fade)
        pk = max(abs(x) for x in r) or 1
        out[nm] = to_i8(r, min(1.0, 127.0 / pk))
    if 'PIPE' in src:
        d = src['PIPE']['data']
        assert src['PIPE']['ll'] == len(d)
        r = resample(d, PIPE_STORED_LEN / float(len(d)), cyclic=True)
        assert len(r) == PIPE_STORED_LEN
        pk = max(abs(x) for x in r) or 1
        out['PIPE'] = to_i8(r, min(1.0, 127.0 / pk))
    return out


CVX_LOOP = {0: False, 1: False, 2: False, 3: False, 4: False, 5: True}


def cx_mix_peak(S, tab):
    """(peak, 99.9 percentile) of |sum| of the 4 Covox channels at gain 1.0 (levels l / 15), simulated at the slot rate"""
    ch = {}
    vals = []
    nsim = S['total'] + (S['total'] - S['loop']) + 2
    for ev in play_ticks(S['intro'], S['body'], nsim):
        for e in ev:
            if e[0] == 'cxt':
                ch[e[1]] = dict(sid=e[2], lvl=e[3], pos=0.0, step=1.0)
            elif e[0] == 'cxv' and e[1] in ch:
                ch[e[1]]['lvl'] = e[2]
            elif e[0] == 'cxs':
                ch.pop(e[1], None)
            elif e[0] == 'cxp' and e[1] in ch:
                ch[e[1]]['step'] = e[2] / 256.0
        if not ch:
            continue
        for _ in range(156):
            tot = 0.0
            for c in list(ch.values()):
                d = tab[c['sid']]
                i = int(c['pos'])
                if i >= len(d):
                    if CVX_LOOP[c['sid']]:
                        c['pos'] -= len(d)
                        i = int(c['pos'])
                    else:
                        continue
                tot += d[i] * c['lvl'] / 15.0
                c['pos'] += c['step']
            vals.append(abs(tot))
    vals.sort()
    return vals[-1], vals[int(len(vals) * 0.999)]


def lz4_block(src, window=8191):
    """LZ4 block format (mkmusic.py's encoder: greedy, hash chain); the offsets stay below the 8 KB ring of the player"""
    n = len(src)
    out = bytearray()
    i = 0
    anchor = 0
    MINM = 4
    chains = {}

    def emit(lits_end, mlen, off):
        nonlocal anchor
        ll = lits_end - anchor
        tok = (min(ll, 15) << 4)
        if mlen is not None:
            tok |= min(mlen - MINM, 15)
        out.append(tok)
        if ll >= 15:
            r = ll - 15
            while r >= 255:
                out.append(255)
                r -= 255
            out.append(r)
        out.extend(src[anchor:lits_end])
        if mlen is not None:
            out.append(off & 255)
            out.append(off >> 8)
            if mlen - MINM >= 15:
                r = mlen - MINM - 15
                while r >= 255:
                    out.append(255)
                    r -= 255
                out.append(r)
    while i + MINM <= n:
        key = bytes(src[i:i + MINM])
        best = (0, 0)
        cand = chains.get(key, [])
        for j in reversed(cand[-96:]):
            if i - j > window:
                break
            m = 0
            while i + m < n and src[j + m] == src[i + m] and m < 65535:
                m += 1
            if m > best[0]:
                best = (m, i - j)
        chains.setdefault(key, []).append(i)
        if best[0] >= MINM:
            emit(i, best[0], best[1])
            for k in range(i + 1, min(i + best[0], n - MINM + 1)):
                chains.setdefault(bytes(src[k:k + MINM]), []).append(k)
            i += best[0]
            anchor = i
        else:
            i += 1
    emit(n, None, 0)
    return bytes(out)


def lz4_unblock(comp, size):
    out = bytearray()
    p = 0
    while p < len(comp):
        tok = comp[p]
        p += 1
        ll = tok >> 4
        if ll == 15:
            while True:
                b = comp[p]
                p += 1
                ll += b
                if b != 255:
                    break
        out += comp[p:p + ll]
        p += ll
        if p >= len(comp):
            break
        off = comp[p] | comp[p + 1] << 8
        p += 2
        ml = tok & 15
        if ml == 15:
            while True:
                b = comp[p]
                p += 1
                ml += b
                if b != 255:
                    break
        ml += 4
        for _ in range(ml):
            out.append(out[-off])
    assert len(out) == size, (len(out), size)
    return bytes(out)


BANKVAL = {0: 0xE3, 1: 0xE7, 2: 0xEB, 3: 0xEF, 'M': 0xFF}      # PORTB: extended bank n for the CPU, bit 4 = 0 (docs/kb/03)


def collect_covox_fit(src):
    """collect_covox with the crash trimmed so that bank 0 (pipe + drums + crash, page aligned) fits (full if it needs trimming)"""
    global CRASH_KEEP
    ratio = MIXHZ / NATIVE214
    fixed = [PIPE_STORED_LEN if 'PIPE' in src else 0]
    for nm in ('SNARE', 'KICK', 'HIHAT', 'TOM'):
        if nm in src:
            fixed.append(int(round(len(src[nm]['data']) * ratio)))
    base = sum((x + 255) // 256 * 256 for x in fixed)
    if base > 16384:
        raise SystemExit('mkplayer: the Covox samples (bagpipe + snare + kick + hihat + tom = %d bytes) do not fit bank 0 (16384)' % base)
    if 'CRASH' not in src:
        CRASH_KEEP = 1.0
        return collect_covox(src)

    def fits(keep):
        n = int(len(src['CRASH']['data']) * keep * ratio)         # (an estimate: checked on the real result below)
        return base + (n + 255) // 256 * 256 <= 16384
    if fits(1.0):
        CRASH_KEEP = 1.0
    else:
        lo, hi = 0.30, 1.0
        while hi - lo > 0.001:
            mid = (lo + hi) / 2
            if fits(mid):
                lo = mid
            else:
                hi = mid
        CRASH_KEEP = lo
        if not fits(lo):
            raise SystemExit('mkplayer: bank 0 has room for less than 30 %% of the CRASH sample; remove a Covox sample')
    while True:
        out = collect_covox(src)
        if sum((len(v) + 255) // 256 * 256 for v in out.values()) <= 16384 or CRASH_KEEP <= 0.30:
            return out
        CRASH_KEEP -= 0.001                                           # the estimate was one sample short


def report_instruments(songs):
    rep = ['', 'POKEY drum macros (kind T = pure tone $Ax, P4 = 15-step poly4 $Cx, N = poly17 noise $8x; AUDF+1 / amplitude %):']
    S = songs[0]
    for i, ins in sorted(S['instrs'].items()):
        if ins.kind == 'drum':
            mac = pkinst.drum_macro(ins.s, 214)
            rep.append(' %-22s (%d ticks): ' % (ins.name, len(mac)) +
                       ' '.join('%s%d/%d' % ({'noise': 'N', 'tone': 'T', 'poly4': 'P4', 'off': '-'}[m['kind']],
                                             round(m['audf1']), round(100 * m['amp'])) for m in mac))
    return rep


def slug(name):
    st = os.path.splitext(name)[0].lower()
    return ''.join(c if c.isalnum() else '_' for c in st).strip('_') or 'song'


def screen_text(t, n):
    """ASCII text for the player's screen codes (ASCII 32..95): upper case, anything else '?', at most n characters"""
    out = ''
    for c in t.upper()[:n]:
        out += c if 32 <= ord(c) <= 95 and c != '"' else ("'" if c == '"' else '?')
    return out.rstrip()


def warn(msg):
    print('mkplayer: WARNING: ' + msg, file=sys.stderr)


def load_mods(folder):
    """every *.mod of the folder (sorted by file name) -> (songs, covox sample sources); invalid / unsupported / unplayable
    MODs are skipped with a warning naming the file and the reason"""
    if not os.path.isdir(folder):
        raise SystemExit('mkplayer: MOD folder %s does not exist' % folder)
    files = sorted((f for f in os.listdir(folder) if f.lower().endswith('.mod')), key=lambda f: (f.lower(), f))
    songs, src, owner, slugs = [], {}, {}, set()
    for f in files:
        path = os.path.join(folder, f)
        try:
            mod = modplay.parse_mod(path)
        except ValueError as e:
            warn('skipping %s: %s' % (f, e))
            continue
        except (AssertionError, IndexError, KeyError, struct.error, OSError) as e:
            warn('skipping %s: not a valid MOD (damaged or truncated: %s)' % (f, e or type(e).__name__))
            continue
        nch = mod['nch']
        if nch not in LAYOUTS:
            warn('skipping %s: %d channels (supported: 4, 8, 12)' % (f, nch))
            continue
        names = [sm['name'] for sm in mod['samples']]
        if not any(n.startswith('PK') for n in names):
            warn('skipping %s: no "PK ..." instrument (a POKEY song needs them)' % f)
            continue
        # Covox samples by instrument name (12-channel MODs); a name must carry the same data in every MOD
        new, bad = {}, None
        for i, sm in enumerate(mod['samples']):
            if not sm['name'].startswith('CVX'):
                continue
            if nch != 12:
                warn('%s: "%s" (instrument %d) is ignored in a %d-channel MOD' % (f, sm['name'], i + 1, nch))
                continue
            slot = CVX_NAMES[CVX_IDS[sm['name']]] if sm['name'] in CVX_IDS else None
            if slot is None:
                warn('%s: unknown Covox instrument "%s" (instrument %d): its notes are silent' % (f, sm['name'], i + 1))
                continue
            if sm['len'] < 2:
                continue
            if slot == 'PIPE' and sm['ll'] != len(sm['data']):
                bad = 'instrument "%s" must be looped over the whole sample' % sm['name']
                break
            ref = new.get(slot) or src.get(slot)
            if ref is not None and ref['data'] != sm['data']:
                bad = 'Covox instrument "%s" differs from the same instrument of %s' % (sm['name'], owner.get(slot, 'this MOD'))
                break
            new.setdefault(slot, sm)
        if bad:
            warn('skipping %s: %s' % (f, bad))
            continue
        key = slug(f)
        while key in slugs:
            key += '_'
        title = screen_text(mod['name'].strip(), 22) or screen_text(os.path.splitext(f)[0], 22) or key.upper()
        short = screen_text(''.join(c for c in title if c.isalnum()).replace('ROF', '', 1) or title, 5)
        sd = dict(key=key, file=f, path=path, title=title, short=short, layout=LAYOUTS[nch], mod=mod)
        try:
            S = build_song(sd)
            S['intro'], S['body'] = encode_song(S)
            verify_song(S, S['intro'], S['body'])
            assert part_ticks(S['intro']) == S['loop'] + 1 and part_ticks(S['body']) == S['total'] - S['loop']
        except (ValueError, AssertionError, IndexError, KeyError, struct.error) as e:
            warn('skipping %s: cannot be played / converted (%s: %s)' % (f, type(e).__name__, e))
            continue
        slugs.add(key)
        for slot, sm in new.items():
            if slot not in src:
                src[slot] = sm
                owner[slot] = f
        songs.append(S)
    if not songs:
        raise SystemExit('mkplayer: no usable *.mod in %s (see the warnings above; rules: README "Adding songs")' % folder)
    return songs, src


def main(folder=None):
    folder = folder or os.environ.get('ROF_MOD_DIR') or USER
    os.makedirs(OUT, exist_ok=True)
    for f in os.listdir(OUT):                                   # reference lists of earlier builds (other song names)
        if f.startswith('ref_') and f.endswith('.txt'):
            os.remove(os.path.join(OUT, f))
    rep = ['MOD folder: %s' % folder]
    songs, src = load_mods(folder)
    for S in songs:
        rep.append('%s (%s): %d ticks, loop at tick %d, stats %s' % (S['sd']['key'], S['sd']['file'], S['total'], S['loop'], S['stats']))
    cvx = collect_covox_fit(src)
    if 'CRASH' in cvx:
        rep.append('crash kept: %.1f%% of the original' % (100 * CRASH_KEEP))
    bank0 = bytearray()
    cvxtab = {}
    for nm in ('PIPE', 'SNARE', 'KICK', 'HIHAT', 'TOM', 'CRASH'):
        start = len(bank0)
        if nm in cvx:
            bank0 += page_pad(to_bytes(cvx[nm]))
            rep.append('covox %-6s %5d samples at bank 0 $%04X-$%04X' % (nm, len(cvx[nm]), 0x4000 + start, 0x4000 + len(bank0)))
        cvxtab[CVX_NAMES.index(nm)] = (0x40 + start // 256, 0x40 + len(bank0) // 256, 1 if nm == 'PIPE' else 0)
    assert len(bank0) <= 16384, len(bank0)
    SRC = os.path.join(HERE, '../analysis/alien-redesign/src/')
    growl, gi = alien_sound(SRC + 'angry_alien_right_strike_loop_faster_320x240.mp4', True, MIXHZ)
    scream, si = alien_sound(SRC + 'shocked_alien_blasted_away_faster.mp4', False, MIXHZ)
    rep.append('growl: %d samples (%.2f s), rms %.3f peak %.3f' % (gi['n'], gi['n'] / MIXHZ, gi['rms'], gi['peak']))
    rep.append('scream: %d samples (%.2f s), rms %.3f peak %.3f' % (si['n'], si['n'] / MIXHZ, si['rms'], si['peak']))
    bank1 = to_bytes(growl)
    bank2 = to_bytes(scream)
    alien = [(BANKVAL[1], 0x4000, 0x4000 + len(bank1)), (BANKVAL[2], 0x4000, 0x4000 + len(bank2))]
    tab = {CVX_IDS[n]: cvx[CVX_NAMES[CVX_IDS[n]]] for n in CVX_IDS if CVX_NAMES[CVX_IDS[n]] in cvx}
    for S in songs:
        if any(l[0] == 'cx' for l in S['sd']['layout']):
            pkv, p999 = cx_mix_peak(S, tab)
            S['gain'] = min(0.99, 124.0 / max(p999, 1.0))
            rep.append('%s: Covox sum peak %.0f, 99.9%% %.0f at gain 1 -> gain %.3f (saturating mixer)'
                       % (S['sd']['key'], pkv, p999, S['gain']))
        else:
            S['gain'] = 0.0
    # bank packing: Covox songs -> bank 3 (each <= 6400 bytes: the copy area $0700-$1FFF), the others -> the main window;
    # a song that does not fit is skipped with a warning (in file-name order: the earlier songs keep their place)
    wm = bytearray()
    bank3 = bytearray()
    kept = []
    for S in songs:
        covox = any(l[0] == 'cx' for l in S['sd']['layout'])
        packed = b''
        parts = []
        for part in ('intro', 'body'):
            raw = S[part]
            comp = lz4_block(raw)
            assert lz4_unblock(comp, len(raw)) == raw
            S[part + '_len'] = len(comp)
            packed += comp
            parts.append('%-6s %-5s %6d bytes -> %5d packed (LZ4, window 8191) in %s' %
                         (S['sd']['key'], part, len(raw), len(comp), 'bank 3' if covox else 'main window'))
        tgt = bank3 if covox else wm
        if covox and len(packed) > 0x1900:
            warn('skipping %s: packed Covox song %d bytes > 6400 (the copy area $0700-$1FFF)' % (S['sd']['file'], len(packed)))
            continue
        if len(tgt) + len(packed) > 16384:
            warn('skipping %s: %d packed bytes do not fit the %s (%d of 16384 used by the earlier songs)'
                 % (S['sd']['file'], len(packed), 'Covox bank 3' if covox else 'main-window bank', len(tgt)))
            continue
        S['bank'] = BANKVAL[3] if covox else BANKVAL['M']
        S['src'] = 0x4000 + len(tgt)
        tgt += packed
        S['len'] = len(packed)
        rep += parts
        kept.append(S)
    songs = kept
    if not songs:
        raise SystemExit('mkplayer: no song fits the banks')
    if len(songs) > MAXSONGS:
        raise SystemExit('mkplayer: %d songs but the menu has room for %d; remove: %s' % (
            len(songs), MAXSONGS, ', '.join(S['sd']['file'] for S in songs[MAXSONGS:])))
    assert len(wm) <= 16384 and len(bank3) <= 16384
    for nm, b in (('bank0', bank0), ('bank1', bank1), ('bank2', bank2), ('bank3', bank3), ('wm', wm)):
        open(os.path.join(OUT, nm + '.bin'), 'wb').write(bytes(b))
    inc = ['; generated by mkplayer.py: songs, samples (player.s)', 'NSONGS = %d' % len(songs),
           'MENU0 = %d                      ; first menu row: NSONGS + 4 entries end at row 18 at the latest' % (10 if len(songs) <= 4 else 9)]
    for i, S in enumerate(songs):
        inc.append('s_ms%d: .byte "%s", $FF        ; %s' % (i, S['sd']['title'], S['sd']['file']))
        inc.append('n_t%d: .byte "%s", $FF' % (i, S['sd']['short']))
    inc.append('mrow_lo: .byte ' + ', '.join(['<s_ms%d' % i for i in range(len(songs))] + ['<s_m4', '<s_m5', '<s_m6', '<s_m7']))
    inc.append('mrow_hi: .byte ' + ', '.join(['>s_ms%d' % i for i in range(len(songs))] + ['>s_m4', '>s_m5', '>s_m6', '>s_m7']))
    inc.append('sname_lo: .byte ' + ', '.join('<s_ms%d' % i for i in range(len(songs))))
    inc.append('sname_hi: .byte ' + ', '.join('>s_ms%d' % i for i in range(len(songs))))
    inc.append('sname1_lo: .byte ' + ', '.join('<n_t%d' % i for i in range(len(songs))))
    inc.append('sname1_hi: .byte ' + ', '.join('>n_t%d' % i for i in range(len(songs))))

    def flags(S):
        lay = S['sd']['layout']
        return ((1 if any(l[0] == 'pk' and l[1] == 0 for l in lay) else 0) | (2 if any(l[0] == 'pk' and l[1] == 1 for l in lay) else 0)
                | (4 if any(l[0] == 'cx' for l in lay) else 0))
    inc.append('song_flags: .byte ' + ', '.join(str(flags(S)) for S in songs) + '   ; 1 POKEY 1, 2 POKEY 2, 4 Covox')
    inc.append('song_bank: .byte ' + ', '.join('$%02X' % S['bank'] for S in songs) + '   ; PORTB of the packed data (Covox songs: copied to $0700)')
    inc.append('song_srcl: .byte ' + ', '.join('<$%04X' % S['src'] for S in songs))
    inc.append('song_srch: .byte ' + ', '.join('>$%04X' % S['src'] for S in songs))
    inc.append('song_lenl: .byte ' + ', '.join('<%d' % S['len'] for S in songs) + '   ; packed bytes (intro + body)')
    inc.append('song_lenh: .byte ' + ', '.join('>%d' % S['len'] for S in songs))
    inc.append('song_il: .byte ' + ', '.join('<%d' % S['intro_len'] for S in songs) + '   ; packed intro length')
    inc.append('song_ih: .byte ' + ', '.join('>%d' % S['intro_len'] for S in songs))
    inc.append('song_itl: .byte ' + ', '.join('<%d' % (S['loop'] + 1) for S in songs) + '   ; ticks of the intro')
    inc.append('song_ith: .byte ' + ', '.join('>%d' % (S['loop'] + 1) for S in songs))
    inc.append('song_ticks_lo: .byte ' + ', '.join('<%d' % (S['total'] - S['loop']) for S in songs) + '   ; ticks of the body')
    inc.append('song_ticks_hi: .byte ' + ', '.join('>%d' % (S['total'] - S['loop']) for S in songs))
    inc.append('; 8.8 unit of each Covox level 0..15 (level / 15 * song gain), per song: index song * 16 + level')
    for nm, shift in (('lo', 0), ('hi', 8)):
        rows = []
        for S in songs:
            u = [int(round(S['gain'] * 256 * k / 15.0)) for k in range(16)]
            rows += [(x >> shift) & 255 for x in u]
        inc.append('song_gain_%s: .byte ' % nm + ', '.join(str(x) for x in rows))
    inc.append('cvx_start: .byte ' + ', '.join('$%02X' % cvxtab[i][0] for i in range(6)))
    inc.append('cvx_end: .byte ' + ', '.join('$%02X' % cvxtab[i][1] for i in range(6)))
    inc.append('cvx_loop: .byte ' + ', '.join('%d' % cvxtab[i][2] for i in range(6)))
    inc.append('alien_bank: .byte ' + ', '.join('$%02X' % a[0] for a in alien))
    inc.append('alien_startl: .byte ' + ', '.join('<$%04X' % a[1] for a in alien))
    inc.append('alien_starth: .byte ' + ', '.join('>$%04X' % a[1] for a in alien))
    inc.append('alien_endl: .byte ' + ', '.join('<$%04X' % a[2] for a in alien))
    inc.append('alien_endh: .byte ' + ', '.join('>$%04X' % a[2] for a in alien))
    open(os.path.join(OUT, 'data.inc'), 'w').write('\n'.join(inc) + '\n')
    for S in songs:
        lines = []
        for t, ev in enumerate(play_ticks(S['intro'], S['body'], S['total'] + 2 * (S['total'] - S['loop']))):
            for pk, reg, val in pokey_writes(ev):
                lines.append('%d %d %d %d' % (t, pk, reg, val))
        open(os.path.join(OUT, 'ref_%s.txt' % S['sd']['key'].lower()), 'w').write('\n'.join(lines) + '\n')
    rep += report_instruments(songs)
    open(os.path.join(OUT, 'report.txt'), 'w').write('\n'.join(rep) + '\n')
    return songs, rep


if __name__ == '__main__':
    songs, rep = main(sys.argv[1] if len(sys.argv) > 1 else None)
    print('\n'.join(rep))
