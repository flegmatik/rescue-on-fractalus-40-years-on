#!/usr/bin/env python3
"""
mkmusic.py OUT.dat OUT.inc [CVM.pcm CVM.inc [BRIEF.pcm BRIEF.inc]] [--dir D] [--mono F] [--stereo F] [--covox F] [--brief-dir D]
[--brief-pokey F] [--brief-covox F] [--death-pokey F] [--death-stereo F] - the title music (music.s, bank $22): the user's two POKEY-register MOD arrangements of the game's title
tune, converted to compact per-tick event streams.  No samples: POKEY registers only.  Also the boot intro's briefing music (two slots
of their own, see "the briefing" below).

  STEREO  an 8-channel MOD  8CHN: ch1-4 -> POKEY 1 voices 1-4, ch5-8 -> POKEY 2 voices 1-4 ($D210..)
  SINGLE  a 4-channel MOD   4 voices -> POKEY 1; played at tempo 125 (an older PKY MOD may say 120)
  COVOX   a 12-channel MOD  12CH: ch1-4 -> 4 Covox sample channels ("CVX ..." drums, played by cvx.s from bank $26), ch5-8 -> POKEY 1,
                            ch9-12 -> POKEY 2.  Converted with the player's own code (player/mkplayer.py: build_song / encode_song /
                            collect_covox, imported), re-packed into this file's event format (Covox events: b0 < $80: $20 | ch trigger
                            (sample id, level 0-15), $24 | ch level, $28 | ch stop); the drum samples (only those the song uses,
                            resampled to 7.8 kHz) go to build/cvm.pcm + build/cvm.inc (cvx.s).

The briefing (the boot INTRO screen only, intro.s; the title / hangar keep the songs above): two 4-channel MODs taken ONLY from
../analysis/music/user/briefing/ (--brief-dir D, make BRIEF_DIR=D; a MOD there never lands in a title slot, the title's choice reads only
the files of the drop folder itself):
  BRIEF_PK  a 4-channel "PK ..." MOD (POKEY 1), like SINGLE; CUT to its first BRIEF_PK_POS order positions (~30 s), which loop from the
            start (user decision 2026-11-20: the whole song does not convert at its loop seam: the long poly17 cymbal)
  BRIEF_CX  a 4-channel MOD of "CVX ..." drums only: all four channels -> the four Covox sample channels (no POKEY); its drums have sample
            ids of their own (BRIEF_IDS 6..9), placed in bank $26 over the creature sounds' samples and the bank's free tail: intro.s swaps
            them in from its own bank for the intro and back afterwards (BRIEF.pcm / BRIEF.inc: the samples for intro.s)
  --brief-pokey F / --brief-covox F (make BRIEF_PK_MOD= BRIEF_CX_MOD=) name them explicitly; else the newest valid one per slot.

The game-over tune (replaces the game's own one; music.s mus_dgo, called from the game's $588F): two "PK ..." MODs named ONLY
explicitly (--death-pokey F / --death-stereo F, make DEATH_PK_MOD= / DEATH_ST_MOD=; default ../analysis/music/death/
death_single_pokey.mod and death_stereo_pokey.mod; never chosen from a folder, so they never land in a title slot):
  DEATH_PK  4 channels, POKEY 1 (like SINGLE)
  DEATH_ST  8 channels: ch1-4 POKEY 1, ch5-8 POKEY 2 (like STEREO)
  Both are ONE-SHOT (flags 16): the song plays once (intro + body, no loop); its stream ends with $7F + a last tick that silences
  every voice, after which music.s stops the song (see the stream format below).

No fixed file names: the MODs are the *.mod files of the drop folder ../analysis/music/user/ (untracked: the user's
arrangements; --dir D or make MOD_DIR=D to use another).  Slot choice: among the valid MODs of the right channel count whose
instruments are all POKEY ones ("PK SQ AUDF=.." naming of the player: converted with the player's pkinst.py / pkmodel.py /
modplay.py, tempo 125, intro once then the body loops; or the older "PKY AUDC=.." naming: this file's own model; a Covox "CVX"
instrument disqualifies a MOD) the most recently modified file wins (ties: the last file name); --mono F / --stereo F (make MONO_MOD=F STEREO_MOD=F) name the file explicitly.  A missing slot is an error.
The COVOX slot (--covox F, make COVOX_MOD=F): the newest 12-channel MOD whose channels 1-4 use only known "CVX ..." drums (not the bagpipe)
and channels 5-12 only "PK ..." instruments.
mkmusic.py --select OUT.sel [same options]: only the choice, written as "SLOT path sha1" lines (the Makefile's stamp: a new,
removed or edited MOD changes it) and printed.  Run as a script for the build; import for the checks (the reference
register streams: see check_music.py in the scratch dir).

MOD playback model (ProTracker, finetune 0): a tick = 2.5 / tempo s (tempo 125: 20 ms = exactly one 50 Hz PAL VBI).
Effects in these MODs: C (volume), 3 (tone portamento), 0xy (arpeggio), F (speed / tempo).  The converter plays the MOD and
records, every tick, the state of every channel; the Atari only decodes deltas (no effect logic on the Atari).

POKEY voices ("PKY" instruments): the instrument selects the AUDC distortion, the note the AUDF.  The pitch of a note is that
of the instrument's sample loop: f_cycle = PAULA / (period * cycle_bytes) (the same convention mod_export.py used for the game's
tune: 32 bytes per cycle for the pure tone, the poly patterns' repetition), and the divider is chosen so that the POKEY's
pattern repeats at f_cycle:  f_step = f_cycle * pattern_steps,  AUDF + 1 = clock / f_step  (clock = PHI2 / 28, 63337 Hz PAL).
  pure tone ($Ax): pattern 2 steps, 32 bytes / cycle ("lo": 128 bytes / cycle); poly4 ($Cx): 15 steps, 32 ("hi") or 128 bytes;
  poly5 ($2x): 31 steps, 128 bytes; poly17 ($8x): noise, 1 byte per divider step (the sample's runs are 1 byte minimum).
Volume: 0-64 -> AUDC volume 0-15 ((v * 15 + 32) // 64).

The event stream (per song, one byte stream; the player in music.s decodes one tick per call):
  tick header  h:  $00-$7E  h events follow;   $80 + n: n + 1 empty ticks (n = 0..126);   $7F: end of the song
                    (a looping song: the loop tick follows, then the stream goes on at the loop offset; a one-shot song, flags 16:
                    the last tick follows (every voice silent), then the song is over)
  event        b0:  $80 | pokey << 4 | reg  (reg 0..8: AUDF1, AUDC1, ..., AUDCTL; pokey 0 / 1), b1 = value;
                    reg 9..12: AUDF / AUDC of voice reg - 9 together, b1 = AUDF, b2 = AUDC
"""
import math
import os
import struct
import sys

HERE = os.path.dirname(os.path.realpath(__file__))
sys.path.insert(0, os.path.join(HERE, '../analysis/music'))
import pokey_render as P                                  # noqa: E402
sys.path.insert(0, os.path.join(HERE, '../player'))
import modplay                                            # noqa: E402  (the player's MOD replay: "PK ..." MODs)
import pkinst                                             # noqa: E402
from pkmodel import PkModel                               # noqa: E402  (the player's POKEY voice model)

USER = os.path.join(HERE, '../analysis/music/user/')
BRIEF_DIR = os.path.join(USER, 'briefing')                 # the intro's briefing MODs (BRIEF_PK / BRIEF_CX): only from here
DEATH_DIR = os.path.join(HERE, '../analysis/music/death/')   # the game-over tune's MODs (DEATH_PK / DEATH_ST): named explicitly
DEATH_DEFAULT = {'DEATH_PK': os.path.join(DEATH_DIR, 'death_single_pokey.mod'), 'DEATH_ST': os.path.join(DEATH_DIR, 'death_stereo_pokey.mod')}
ONESHOT = ('DEATH_PK', 'DEATH_ST')                          # slots that play once and stop (no loop)
BRIEF_PK_POS = 4                                            # the POKEY briefing: order positions kept (4 x 384 ticks = 30.7 s, loops from 0)
CVX_PCM = 'build/cvx.pcm'                                   # the creature sounds' samples (mksnd.py): the room the briefing drums borrow
SONGS = {}                                                  # slot -> MOD path, set by choose_songs() (main / the checks)
TICKHZ = 50                                                 # both songs play at tempo 125: one tick per PAL VBI
PAULA = 3546895.0
PAL_PHI2 = 1773447.0
BASE_CLK = PAL_PHI2 / 28.0                                  # 64 kHz step clock
PERIODS = [856, 808, 762, 720, 678, 640, 604, 570, 538, 508, 480, 453,
           428, 404, 381, 360, 339, 320, 302, 285, 269, 254, 240, 226,
           214, 202, 190, 180, 170, 160, 151, 143, 135, 127, 120, 113]
TICKS_PER_ROW = 3


def parse_mod(path):
    b = open(path, 'rb').read()
    if len(b) < 1084:
        raise ValueError('too short for a ProTracker MOD (%d bytes)' % len(b))
    magic = b[1080:1084]
    nch = {b'M.K.': 4, b'M!K!': 4, b'4CHN': 4, b'8CHN': 8}.get(magic)
    if nch is None:
        raise ValueError('not a 4 / 8-channel ProTracker MOD (magic %r at offset 1080)' % magic)
    smp = []
    for i in range(31):
        o = 20 + i * 30
        nm = b[o:o + 22].rstrip(b'\0').decode('latin1')
        ln, ft, vol, ls, ll = struct.unpack('>HBBHH', b[o + 22:o + 30])
        smp.append(dict(name=nm, len=ln * 2, vol=vol, ls=ls * 2, ll=ll * 2))
    n = b[950]
    order = list(b[952:952 + n])
    npat = max(b[952:1080]) + 1
    p = 1084
    pats = []
    for _ in range(npat):
        rows = []
        for r in range(64):
            row = []
            for ch in range(nch):
                c = b[p:p + 4]
                p += 4
                s = (c[0] & 0xF0) | (c[2] >> 4)
                per = ((c[0] & 15) << 8) | c[1]
                row.append((s, per, c[2] & 15, c[3]))
            rows.append(row)
        pats.append(rows)
    for s in smp:
        s['data'] = b[p:p + s['len']]
        p += s['len']
    assert p == len(b)
    return dict(nch=nch, samples=smp, order=order, patterns=pats)


class Chan:
    def __init__(self):
        self.period = 0
        self.inst = 0            # 1-based
        self.vol = 0
        self.target = 0
        self.porta = 0
        self.arp = None          # (x, y)
        self.base_idx = None
        self.playing = False
        self.trig = False


def semitone(period, delta):
    """period shifted by delta semitones (ProTracker table lookup)."""
    idx = None
    for i, p in enumerate(PERIODS):
        if p <= period:
            idx = i
            break
    if idx is None:
        idx = len(PERIODS) - 1
    i2 = min(len(PERIODS) - 1, idx + delta)
    return PERIODS[i2]


def simulate(mod):
    """Play the MOD: returns per tick a list of per-channel dicts (inst, period, vol, trig)."""
    ch = [Chan() for _ in range(mod['nch'])]
    smp = mod['samples']
    speed, tempo = 6, 125
    ticks = []
    speeds = []
    for pi in mod['order']:
        for row in mod['patterns'][pi]:
            # F effects first (they apply from this row)
            for (s, per, e, par) in row:
                if e == 0xF:
                    if par < 32:
                        speed = par or 1
                    else:
                        tempo = par
            speeds.append((speed, tempo))
            for t in range(speed):
                for c, (s, per, e, par) in zip(ch, row):
                    c.trig = False
                    if t == 0:
                        c.arp = None
                        if s:
                            c.inst = s
                            c.vol = smp[s - 1]['vol']
                        if per:
                            if e == 3:
                                c.target = per
                            else:
                                c.period = per
                                c.target = per
                                c.trig = True
                                c.playing = True
                        if e == 3 and par:
                            c.porta = par
                        if e == 0xC:
                            c.vol = min(64, par)
                        if e == 0 and par:
                            c.arp = (par >> 4, par & 15)
                            c.arp_base = c.period
                    else:
                        if e == 3 and c.period and c.target:
                            if c.period < c.target:
                                c.period = min(c.target, c.period + c.porta)
                            elif c.period > c.target:
                                c.period = max(c.target, c.period - c.porta)
                if True:
                    pass
                ticks.append([dict(inst=c.inst, period=c.period if c.arp is None else
                                   (c.arp_base, semitone(c.arp_base, c.arp[0]), semitone(c.arp_base, c.arp[1]))[t % 3],
                                   vol=c.vol, trig=c.trig, playing=c.playing) for c in ch])
    return ticks, speeds


# ---------------------------------------------------------------- the instruments
# instrument-name fragment -> replacement kind (same note, same loop-rate pitch, same volume).  The poly4-hi voice is a
# harsh high buzz on the real POKEY (user's hardware test); empty the dict to revert.
INSTR_OVERRIDE = {'poly4 hi': 'pure'}


def pky_kind(name, data):
    """('pure'|'poly4'|'poly5'|'poly17', AUDC high nibble, pattern steps, cycle bytes)."""
    n = name.lower()
    for frag, repl in INSTR_OVERRIDE.items():
        if frag in n:
            n = repl + ' ' + n.replace(frag, '')            # 'pure' (32 bytes / cycle; the 'lo' variant is not used here)
            break
    if 'pure lo' in n:
        return ('pure', 0xA0, 2, 128)
    if 'pure' in n:
        return ('pure', 0xA0, 2, 32)
    if 'poly4 hi' in n:
        return ('poly4', 0xC0, 15, 32)
    if 'poly4' in n:
        return ('poly4', 0xC0, 15, 128)
    if 'poly5' in n:
        return ('poly5', 0x20, 31, 128)
    if 'poly17' in n:
        return ('poly17', 0x80, None, None)
    raise SystemExit('unknown PKY instrument ' + name)


def audf_of(kind, period, clock=BASE_CLK):
    """the (real) AUDF + 1 for a note of this instrument kind."""
    k, hi, steps, cyc = kind
    if k == 'poly17':
        return clock * period / PAULA                   # one byte per divider step
    f_cycle = PAULA / (period * cyc)
    return clock / (f_cycle * steps)


def vol16(v):
    return (v * 15 + 32) // 64


# ---------------------------------------------------------------- the event streams
class Song:
    def __init__(self, key):
        self.key = key
        self.mod = parse_mod(SONGS[key])
        self.fmt = mod_format(self.mod)
        self.loop = 0                                           # the tick the song loops back to (PKY MODs: the start)
        self.tickhz = TICKHZ
        self.nch = self.mod['nch']
        self.smp = self.mod['samples']
        if self.fmt == 'PK':
            # the player's model (modplay.py replay + pkinst.py / pkmodel.py voices): intro once, then the body loops
            self.mod = modplay.parse_mod(SONGS[key])            # (signed sample data, as pkinst.py wants it)
            self.smp = self.mod['samples']
            if key == 'BRIEF_PK':                               # the cut: the first positions only, looping from the start (no jump)
                self.mod['order'] = self.mod['order'][:BRIEF_PK_POS]
            ticks, loop, total = modplay.simulate(self.mod)
            self.ticks, self.loop, self.mod_tempo = ticks, loop, 125
            instrs = {i + 1: pkinst.Instr(i + 1, sm) for i, sm in enumerate(self.smp) if sm['name'].startswith('PK')}
            models = [PkModel(instrs) for _c in range(self.nch)]
            self.pkst = [[models[c].state(ticks[t][c]) for c in range(self.nch)] for t in range(len(ticks))]
            self.nt = total                                     # pkst[total] = the loop tick in its second pass (the sync tick)
        else:
            self.ticks, self.speeds = simulate(self.mod)
            tempos = set(t for _s, t in self.speeds)
            assert len(tempos) == 1, tempos
            self.mod_tempo = list(tempos)[0]                    # the MOD's own (SINGLE: 120): the converter plays both at 125
            self.nt = len(self.ticks)
        assert key != 'BRIEF_PK' or self.fmt == 'PK', 'the POKEY briefing must use "PK ..." instruments'
        assert key not in ONESHOT or self.fmt == 'PK', 'the game-over tune must use "PK ..." instruments'
        self.oneshot = key in ONESHOT
        if key in ('SINGLE', 'BRIEF_PK', 'DEATH_PK'):
            assert self.nch == 4
            self.pk = [[0, 1, 2, 3], []]                    # MOD channels per POKEY (voice i -> hardware channel i + 1)
        else:
            assert self.nch == 8
            self.pk = [[0, 1, 2, 3], [4, 5, 6, 7]]
        self.ntick = self.nt

    # --- POKEY voices
    def voice_state(self, t, ch):
        """(kind, audf_real_plus_1, dist, vol16) of an active POKEY voice, else None."""
        c = self.ticks[t][ch]
        i = c['inst']
        if not i or not c['playing']:
            return None
        v16 = vol16(c['vol'])
        if v16 == 0:
            return None
        kind = pky_kind(self.smp[i - 1]['name'], None)
        return (kind, audf_of(kind, c['period']), kind[1], v16)

    def sync_regs(self):
        """the registers of the loop tick in its second pass (the tick after the end of the stream; PKY MODs: tick 0)"""
        return self.pokey_tick(self.nt if self.fmt == 'PK' else 0)

    def pokey_tick(self, t):
        """{(pokey, reg): value} desired at tick t; AUDCTL (reg 8) included.  PKY MODs: dynamic 16-bit join (3+4) for the low
        notes (AUDF + 1 > 256 at 64 kHz) of a single POKEY song: the joined pair is one voice, the others share ch1 / ch2.
        PK MODs: the player's voices (no join: low bass notes use the 15-step poly4 pattern), AUDCTL stays 0."""
        if self.fmt == 'PK':
            regs = {}
            for pk in (0, 1):
                if not self.pk[pk]:
                    continue
                for r in range(9):
                    regs[(pk, r)] = 0
                for i, c in enumerate(self.pk[pk]):
                    w = self.pkst[t][c]
                    if w:
                        regs[(pk, 2 * i)], regs[(pk, 2 * i + 1)] = w
            return regs
        regs = {}
        for pk in (0, 1):
            chans = self.pk[pk]
            if not chans:
                continue
            for r in range(9):
                regs[(pk, r)] = 0
            st = [self.voice_state(t, c) for c in chans]
            lo = [i for i, s in enumerate(st) if s and s[1] > 256.5]
            if not lo:
                for i, s in enumerate(st):
                    if s:
                        regs[(pk, 2 * i)] = max(0, min(255, int(round(s[1] - 1))))
                        regs[(pk, 2 * i + 1)] = s[2] | s[3]
                continue
            assert len(lo) == 1 and len(chans) == 4
            L = lo[0]
            n = max(0, min(65535, int(round(st[L][1] - 1))))
            regs[(pk, 8)] = 0x08                                # ch3 + ch4 joined: output ch4
            regs[(pk, 4)] = n & 255
            regs[(pk, 6)] = n >> 8
            regs[(pk, 7)] = st[L][2] | st[L][3]
            others = [i for i in range(4) if i != L and i in self.keep(t, pk, L) and st[i]]
            for hw, i in zip((0, 1), others):
                s = st[i]
                regs[(pk, 2 * hw)] = max(0, min(255, int(round(s[1] - 1))))
                regs[(pk, 2 * hw + 1)] = s[2] | s[3]
        return regs

    def keep(self, t, pk, L):
        """The two voices (besides the low one L) that stay while ch3 + ch4 are joined: for the whole run of ticks in which
        L is low, the two with the greatest total volume."""
        if not hasattr(self, '_runs'):
            self._runs = {}
        chans = self.pk[pk]
        # find the run
        def is_lo(tt):
            s = self.voice_state(tt, chans[L])
            return bool(s and s[1] > 256.5)
        a = t
        while a > 0 and is_lo(a - 1):
            a -= 1
        key = (pk, a, L)
        if key not in self._runs:
            b = t
            while b + 1 < self.ntick and is_lo(b + 1):
                b += 1
            tot = {}
            for i in range(4):
                if i == L:
                    continue
                tot[i] = sum((self.voice_state(tt, chans[i]) or (0, 0, 0, 0))[3] for tt in range(a, b + 1))
            best = sorted(tot, key=lambda i: -tot[i])[:2]
            self._runs[key] = set(best)
        return self._runs[key]

def pk_events(state, want):
    """delta events (bytes) turning the POKEY shadow `state` into `want`; AUDF + AUDC of a voice together when both change."""
    ev = []
    for pk in (0, 1):
        done = set()
        for v in range(4):
            a, c = (pk, 2 * v), (pk, 2 * v + 1)
            if a in want or a in state or c in want or c in state:
                na, nc = want.get(a, 0), want.get(c, 0)
                da, dc = state.get(a, 0) != na, state.get(c, 0) != nc
                if da and dc:
                    ev.append(bytes([0x80 | pk << 4 | (9 + v), na, nc]))
                elif da:
                    ev.append(bytes([0x80 | pk << 4 | 2 * v, na]))
                elif dc:
                    ev.append(bytes([0x80 | pk << 4 | 2 * v + 1, nc]))
                state[a], state[c] = na, nc
        k = (pk, 8)
        if k in want or k in state:
            if state.get(k, 0) != want.get(k, 0):
                ev.append(bytes([0x80 | pk << 4 | 8, want.get(k, 0)]))
            state[k] = want.get(k, 0)
    return ev


def silent_regs(song):
    """every register of the song's POKEYs 0: the last tick of a one-shot song"""
    return {(pk, r): 0 for pk in (0, 1) if song.pk[pk] for r in range(9)}


def encode(song):
    """-> (bytes, offset of tick 1, ...).  Stream: tick headers + events, $7F + the loop tick, see the module doc.  A one-shot song
    (song.oneshot): $7F + the last tick (every voice silent); the song ends there (the player does not use s1)."""
    n = song.ntick
    st = {}
    ticks_ev = []
    for t in range(n):
        ev = pk_events(st, song.pokey_tick(t))
        ticks_ev.append(ev)
    loop_ev = pk_events(dict(st), silent_regs(song) if song.oneshot else song.sync_regs())
    out = bytearray()
    empty = 0
    s1 = None

    def flush_empty():
        nonlocal empty
        while empty:
            k = min(empty, 127)
            out.append(0x80 + k - 1)
            empty -= k
    for t, ev in enumerate(ticks_ev):
        if t == song.loop + 1:
            flush_empty()
            s1 = len(out)
        if not ev:
            empty += 1
            continue
        flush_empty()
        assert len(ev) < 0x7F
        out.append(len(ev))
        for e in ev:
            out += e
    flush_empty()
    out.append(0x7F)
    assert len(loop_ev) < 0x7F
    out.append(len(loop_ev))
    for e in loop_ev:
        out += e
    return bytes(out), s1


def decode(stream, s1, nticks, oneshot=False):
    """Reference player (what music.s does): yields per tick (pokey writes [(pk, reg, val)], []).  oneshot: the tick after $7F is the
    last one (music.s stops the song after it)."""
    p = 0
    ticks = 0
    looped = False
    while ticks < nticks:
        h = stream[p]
        p += 1
        wr, se = [], []
        if h == 0x7F:
            h = stream[p]
            p += 1
            looped = True
        if h >= 0x80:
            k = h - 0x80 + 1
            for _ in range(k):
                yield [], []
                ticks += 1
                if ticks >= nticks:
                    return
            continue
        for _ in range(h):
            b0 = stream[p]
            p += 1
            if b0 & 0x80:
                pk = b0 >> 4 & 1
                r = b0 & 15
                if r >= 9:
                    v = r - 9
                    wr += [(pk, 2 * v, stream[p]), (pk, 2 * v + 1, stream[p + 1])]
                    p += 2
                else:
                    wr.append((pk, r, stream[p]))
                    p += 1
            else:
                raise SystemExit('bad event byte')
        if looped:
            looped = False
            p = s1
            if oneshot:
                yield wr, se
                return
        yield wr, se
        ticks += 1


def verify_stream(song, stream, s1):
    """The reference player (what music.s does) must reproduce the converter's POKEY states for two loops (the loop tick
    included)"""
    st = {}
    n, L = song.ntick, song.loop
    if song.oneshot:
        # once: ticks 0 .. n - 1 as the converter, then the last tick silences every voice and the stream ends there
        got = list(decode(stream, s1, n + 1000, oneshot=True))
        assert len(got) == n + 1, ('one-shot stream length', song.key, len(got), n + 1)
        for t, (wr, se) in enumerate(got):
            for pk, r, v in wr:
                st[(pk, r)] = v
            want = song.pokey_tick(t) if t < n else silent_regs(song)
            for key in set(want) | set(st):
                assert st.get(key, 0) == want.get(key, 0), ('stream mismatch', song.key, t, key)
        return
    P_ = n - L                                          # ticks of one loop: the sync tick + ticks L + 1 .. n - 1
    for t, (wr, se) in enumerate(decode(stream, s1, n + 2 * P_)):
        for pk, r, v in wr:
            st[(pk, r)] = v
        if t < n:
            want = song.pokey_tick(t)
        else:
            u = (t - n) % P_
            want = song.sync_regs() if u == 0 else song.pokey_tick(L + u)
        for key in set(want) | set(st):
            assert st.get(key, 0) == want.get(key, 0), ('stream mismatch', song.key, t, key)


# ---------------------------------------------------------------- LZ4 block compression (music.s unpacks it with MVN)
def lz4_block(src, window=65535):
    """LZ4 block format, greedy with a hash chain; no end-of-block rules relaxed: the last token has literals only."""
    n = len(src)
    out = bytearray()
    head = {}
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
        for j in reversed(cand[-64:]):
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


# ---------------------------------------------------------------- the choice of the two MODs
def mod_format(mod):
    """'PKY' (the older "PKY AUDC=.." naming) or 'PK' (the player's "PK SQ AUDF=.." naming); ValueError if the MOD is not pure
    POKEY (a Covox "CVX" instrument, anything else) or mixes the two namings"""
    kinds = set()
    for i, sm in enumerate(mod['samples']):
        if sm['len'] <= 2:
            continue
        n = sm['name']
        if n.startswith('CVX'):
            raise ValueError('Covox instrument %d "%s": the game music must be pure POKEY' % (i + 1, n))
        if n.upper().startswith('PKY'):
            kinds.add('PKY')
        elif n.startswith('PK'):
            kinds.add('PK')
        else:
            raise ValueError('instrument %d "%s" is neither a "PK ..." nor a "PKY ..." POKEY instrument' % (i + 1, n))
    if len(kinds) != 1:
        raise ValueError('no POKEY instruments' if not kinds else 'mixes "PK" and "PKY" instruments')
    return kinds.pop()


def check_mod(path, nch):
    """None if `path` is a MOD this converter can play with `nch` channels, else the reason (a string)."""
    try:
        mod = parse_mod(path)
    except ValueError as e:
        return str(e)
    except (AssertionError, IndexError, KeyError, struct.error, OSError) as e:
        return 'not a valid MOD (%s)' % (e or type(e).__name__)
    if mod['nch'] != nch:
        return '%d channels, %d wanted' % (mod['nch'], nch)
    try:
        mod_format(mod)
    except ValueError as e:
        return str(e)
    return None


def choose_songs(folder=None, mono=None, stereo=None, quiet=False, covox=None, brief_dir=None, brief_pk=None, brief_cx=None,
                 death_pk=None, death_st=None):
    """fills SONGS: {'SINGLE': 4-channel MOD, 'STEREO': 8-channel MOD, 'COVOX': 12-channel MOD, 'BRIEF_PK' / 'BRIEF_CX': the intro's
    4-channel briefing MODs (from the briefing folder only), 'DEATH_PK' / 'DEATH_ST': the game-over tune (4 / 8 channels: only the
    named files or DEATH_DEFAULT, never a folder's choice)}; exits with a message when a slot has no MOD"""
    folder = folder or USER
    brief_dir = brief_dir or BRIEF_DIR
    want = {'SINGLE': (4, mono), 'STEREO': (8, stereo), 'COVOX': (12, covox), 'BRIEF_PK': (4, brief_pk), 'BRIEF_CX': (4, brief_cx),
            'DEATH_PK': (4, death_pk or DEATH_DEFAULT['DEATH_PK']), 'DEATH_ST': (8, death_st or DEATH_DEFAULT['DEATH_ST'])}
    files = []
    if os.path.isdir(folder):
        files = sorted(os.path.join(folder, f) for f in os.listdir(folder) if f.lower().endswith('.mod'))
    bfiles = []
    if os.path.isdir(brief_dir):
        bfiles = sorted(os.path.join(brief_dir, f) for f in os.listdir(brief_dir) if f.lower().endswith('.mod'))
    chosen = {}
    for slot, (nch, forced) in want.items():
        check = check_covox_mod if slot == 'COVOX' else check_brief_cx if slot == 'BRIEF_CX' else (lambda f, nch=nch: check_mod(f, nch))
        files_ = bfiles if slot.startswith('BRIEF') else files
        if forced:
            if slot in ONESHOT and not os.path.isfile(forced):
                sys.exit('mkmusic: %s MOD %s: no such file (DEATH_PK_MOD= / DEATH_ST_MOD= name another)' % (slot, forced))
            why = check(forced)
            if why:
                sys.exit('mkmusic: %s MOD %s: %s' % (slot, forced, why))
            chosen[slot] = forced
            continue
        good, bad = [], []
        for f in files_:
            why = check(f)
            (bad if why else good).append((f, why))
        if not good:
            sys.exit('mkmusic: no %d-channel MOD for the %s slot in %s (MONO_MOD= / STEREO_MOD= / COVOX_MOD= / BRIEF_PK_MOD= / BRIEF_CX_MOD= '
                     'name one explicitly)%s' % (nch, slot, brief_dir if slot.startswith('BRIEF') else folder,
                                                 ''.join('\n  skipped %s: %s' % (os.path.basename(f), w) for f, w in bad)))
        chosen[slot] = max(good, key=lambda g: (os.stat(g[0]).st_mtime_ns, g[0]))[0]
    SONGS.clear()
    SONGS.update(chosen)
    if not quiet:
        for slot in ALL_SLOTS:
            print('music: %-8s <- %s' % (slot, chosen[slot]))
    return chosen


# ---------------------------------------------------------------- the COVOX slot (12 channels: 4 Covox drums + 2 x 4 POKEY voices)
SLOTS = ('SINGLE', 'STEREO', 'COVOX')
BRIEF_SLOTS = ('BRIEF_PK', 'BRIEF_CX')                      # the intro's briefing (music.s songs 3 and 4)
DEATH_SLOTS = ('DEATH_PK', 'DEATH_ST')                      # the game-over tune (music.s songs 5 and 6, one-shot)
ALL_SLOTS = SLOTS + BRIEF_SLOTS + DEATH_SLOTS
# the briefing's Covox drums: sample ids of their own (cvx.s cvm_sid entries 6..9; the two snares share one sample, the soft one plays it
# at its lower MOD volume).  mkplayer.CVX_IDS is extended only while the briefing converts (the player's own build is untouched)
BRIEF_IDS = {'CVX BASS DRUM felt': 6, 'CVX SNARE muffled': 7, 'CVX SNARE muffled soft': 7, 'CVX TENOR DRUM': 8, 'CVX SUSP CYMBAL swell': 9}
BRIEF_BASE = {6: 'CVX BASS DRUM felt', 7: 'CVX SNARE muffled', 8: 'CVX TENOR DRUM', 9: 'CVX SUSP CYMBAL swell'}   # per id: the exact name wins
CVX_BAGPIPE = 'CVX BAGPIPE chanter'


def _player():
    """the player's converter (player/mkplayer.py), imported on demand: it brings pkinst / pkmodel / modplay with it"""
    import mkplayer
    return mkplayer


def check_covox_mod(path):
    """None if `path` is a 12-channel MOD for the COVOX slot (channels 1-4 only known "CVX ..." drums, no bagpipe; channels 5-12
    only "PK ..." instruments; tempo 125), else the reason (a string)"""
    mp = _player()
    try:
        mod = modplay.parse_mod(path)
    except ValueError as e:
        return str(e)
    except (AssertionError, IndexError, KeyError, struct.error, OSError) as e:
        return 'not a valid MOD (%s)' % (e or type(e).__name__)
    if mod['nch'] != 12:
        return '%d channels, 12 wanted' % mod['nch']
    used = [set() for _c in range(12)]
    for pi in set(mod['order']):
        for row in mod['patterns'][pi]:
            for c, (smp, _per, _e, _par) in enumerate(row):
                if smp:
                    used[c].add(smp)
    names = [sm['name'] for sm in mod['samples']]
    ncx = npk = 0
    for c in range(12):
        for i in sorted(used[c]):
            nm = names[i - 1]
            if c < 4:
                if nm == CVX_BAGPIPE:
                    return 'channel %d uses the bagpipe instrument %d "%s" (the game has no stepped Covox channel)' % (c + 1, i, nm)
                if nm not in mp.CVX_IDS:
                    return 'channel %d (Covox) uses instrument %d "%s", not a known CVX drum' % (c + 1, i, nm)
                ncx += 1
            else:
                if not nm.startswith('PK'):
                    return 'channel %d (POKEY) uses instrument %d "%s", not a "PK ..." instrument' % (c + 1, i, nm)
                npk += 1
    if not ncx:
        return 'no CVX drum on channels 1-4'
    if not npk:
        return 'no PK instrument on channels 5-12'
    try:
        modplay.simulate(mod)                                   # tempo 125 only (ValueError otherwise)
    except ValueError as e:
        return str(e)
    return None


def check_brief_cx(path):
    """None if `path` is a 4-channel MOD for the BRIEF_CX slot (every used instrument one of the briefing's "CVX ..." drums, BRIEF_IDS;
    tempo 125), else the reason (a string)"""
    try:
        mod = modplay.parse_mod(path)
    except ValueError as e:
        return str(e)
    except (AssertionError, IndexError, KeyError, struct.error, OSError) as e:
        return 'not a valid MOD (%s)' % (e or type(e).__name__)
    if mod['nch'] != 4:
        return '%d channels, 4 wanted' % mod['nch']
    names = [sm['name'] for sm in mod['samples']]
    used = set()
    for pi in set(mod['order']):
        for row in mod['patterns'][pi]:
            for smp, _per, _e, _par in row:
                if smp:
                    used.add(smp)
    if not used:
        return 'no notes'
    for i in sorted(used):
        if names[i - 1] not in BRIEF_IDS:
            return 'instrument %d "%s" is not one of the briefing\'s Covox drums (%s)' % (i, names[i - 1], ', '.join(sorted(BRIEF_IDS)))
    try:
        modplay.simulate(mod)                                   # tempo 125 only (ValueError otherwise)
    except ValueError as e:
        return str(e)
    return None


def covox_ticks(S):
    """the song's per-tick event lists as the player's stream decoder yields them (intro, then the body; the body ends with the loop
    sync tick): list of lists of tuples ('pk', pokey, reg, val) / ('cxt', ch, sid, lvl) / ('cxv', ch, lvl) / ('cxs', ch) / ('cxp', ...)"""
    mp = _player()
    return list(mp.decode_ticks(S['intro'])) + list(mp.decode_ticks(S['body']))


def covox_encode(S):
    """-> (stream, s1): this file's stream format (module doc) for the player's tick lists: ticks 0 .. total - 1, $7F, the loop
    (sync) tick; s1 = the offset of tick loop + 1 (where the stream goes on after the loop tick)"""
    ticks = covox_ticks(S)
    total, loop = S['total'], S['loop']
    assert len(ticks) == total + 1, (len(ticks), total)

    def ev_bytes(ev):
        out = []
        for e in ev:
            if e[0] == 'pk':
                out.append(bytes([0x80 | e[1] << 4 | e[2], e[3]]))
            elif e[0] == 'cxt':
                out.append(bytes([0x20 | e[1], e[2], e[3]]))
            elif e[0] == 'cxv':
                out.append(bytes([0x24 | e[1], e[2]]))
            elif e[0] == 'cxs':
                out.append(bytes([0x28 | e[1]]))
            else:
                raise SystemExit('mkmusic: COVOX song: unsupported event %r (a stepped bagpipe channel?)' % (e,))
        assert len(out) < 0x7F
        return out
    out = bytearray()
    empty = 0
    s1 = None

    def flush_empty():
        nonlocal empty
        while empty:
            k = min(empty, 127)
            out.append(0x80 + k - 1)
            empty -= k
    for t in range(total):
        if t == loop + 1:
            flush_empty()
            s1 = len(out)
        ev = ev_bytes(ticks[t])
        if not ev:
            empty += 1
            continue
        flush_empty()
        out.append(len(ev))
        for e in ev:
            out += e
    flush_empty()
    assert s1 is not None
    out.append(0x7F)
    ev = ev_bytes(ticks[total])
    out.append(len(ev))
    for e in ev:
        out += e
    return bytes(out), s1


def covox_decode(stream, s1, nticks):
    """reference of music.s run_tick for this stream: yields the tick's events as the player's tuples"""
    p, n, looped = 0, 0, False
    while n < nticks:
        h = stream[p]
        p += 1
        if h == 0x7F:
            h = stream[p]
            p += 1
            looped = True
        if h >= 0x80:
            for _ in range(h - 0x80 + 1):
                yield []
                n += 1
                if n >= nticks:
                    return
            continue
        ev = []
        for _ in range(h):
            b0 = stream[p]
            p += 1
            if b0 & 0x80:
                ev.append(('pk', b0 >> 4 & 1, b0 & 15, stream[p]))
                p += 1
            elif b0 & 0x0C == 0:
                ev.append(('cxt', b0 & 3, stream[p], stream[p + 1]))
                p += 2
            elif b0 & 0x0C == 4:
                ev.append(('cxv', b0 & 3, stream[p]))
                p += 1
            elif b0 & 0x0C == 8:
                ev.append(('cxs', b0 & 3))
            else:
                raise SystemExit('bad Covox event byte %02X' % b0)
        if looped:
            looped = False
            p = s1
        yield ev
        n += 1


def covox_build(path):
    """converts the COVOX MOD: -> dict(stream, s1, ntick, loop, pcm (bytes), sids (sample id -> (offset, length)), info (report lines))"""
    mp = _player()
    mod = modplay.parse_mod(path)
    sd = dict(key='COVOX', file=os.path.basename(path), path=path, layout=mp.LAYOUTS[12], mod=mod)
    S = mp.build_song(sd)
    S['intro'], S['body'] = mp.encode_song(S)
    mp.verify_song(S, S['intro'], S['body'])
    stream, s1 = covox_encode(S)
    # the stream must give back the player's events (two loops)
    want = covox_ticks(S)
    total, loop = S['total'], S['loop']
    got = list(covox_decode(stream, s1, total + 1 + 2 * (total - loop)))
    for t, ev in enumerate(got):
        if t <= loop:
            ref = want[t]
        else:
            u = (t - loop - 1) % (total - loop)                 # body ticks + the sync tick
            ref = want[loop + 1 + u]
        assert ev == ref, ('COVOX stream mismatch', t, ev, ref)
    # the Covox drums this song plays (by sample id), resampled to 7.8 kHz by the player's code
    src = {}
    for i, sm in enumerate(mod['samples']):
        sid = mp.CVX_IDS.get(sm['name'])
        if sid is not None and sm['len'] > 2:
            base = mp.CVX_NAMES[sid]
            ref = src.setdefault(base, sm)
            if ref is not sm and ref['data'] != sm['data']:
                # the Covox driver has one sample per drum type: the instrument named exactly like the base name wins
                # (else the first one); the others (ghost/roll variants) keep only their own MOD volume levels
                if sm['name'].strip() == 'CVX ' + base and ref['name'].strip() != 'CVX ' + base:
                    win, lose = sm, ref
                    src[base] = sm
                else:
                    win, lose = ref, sm
                print('WARNING: CVX instruments "%s" and "%s" (one sample id %s) differ: using the data of "%s"' % (
                    ref['name'], sm['name'], base, win['name']))
    sids_used = set(e[2] for ev in want for e in ev if e[0] == 'cxt')
    src = {k: v for k, v in src.items() if mp.CVX_NAMES.index(k) in sids_used}
    mp.CRASH_KEEP = 1.0                                         # the whole crash: this bank has room (the player trims it for its 16 KB)
    cvx = mp.collect_covox(src)
    peak = max(max(abs(x) for x in v) for v in cvx.values())
    # one common gain for all drums (the balance the MOD author made stays): the loudest sample peaks at 127.  The player kept
    # them at their natural level because it summed the 4 channels into ONE Covox byte; here every channel has its own register.
    scale = 127.0 / peak
    pcm = bytearray()
    sids = {}
    for nm in mp.CVX_NAMES:
        if nm in cvx:
            sid = mp.CVX_NAMES.index(nm)
            sids[sid] = (len(pcm), len(cvx[nm]))
            pcm += bytes(max(-127, min(127, int(round(x * scale)))) & 255 for x in cvx[nm])
    info = ['covox drums: %s, peak %d -> x%.2f (common gain)' % (
        ', '.join('%s %d' % (mp.CVX_NAMES[k], v[1]) for k, v in sorted(sids.items())), peak, scale)]
    return dict(stream=stream, s1=s1, ntick=total, loop=loop, pcm=bytes(pcm), sids=sids, info=info,
                gains=GAINS)


def brief_cx_build(path):
    """converts the BRIEF_CX MOD (4 channels, all Covox): -> dict(stream, s1, ntick, loop, pcm ({sample id: bytes}), info).  The player's
    converter with the briefing's sample ids added for the conversion only; the stream is checked against the player's events for two
    loops (as covox_build); the drums are resampled to 7.8 kHz by the player's code, one common gain (the loudest peaks at 127)"""
    mp = _player()
    mod = modplay.parse_mod(path)
    saved = dict(mp.CVX_IDS)
    mp.CVX_IDS.update(BRIEF_IDS)
    try:
        sd = dict(key='BRIEF_CX', file=os.path.basename(path), path=path, layout=[('cx', c) for c in range(4)], mod=mod)
        S = mp.build_song(sd)
        S['intro'], S['body'] = mp.encode_song(S)
        mp.verify_song(S, S['intro'], S['body'])
    finally:
        mp.CVX_IDS.clear()
        mp.CVX_IDS.update(saved)
    stream, s1 = covox_encode(S)
    want = covox_ticks(S)
    total, loop = S['total'], S['loop']
    for t, ev in enumerate(covox_decode(stream, s1, total + 1 + 2 * (total - loop))):
        ref = want[t] if t <= loop else want[loop + 1 + (t - loop - 1) % (total - loop)]
        assert ev == ref, ('BRIEF_CX stream mismatch', t, ev, ref)
    assert not any(e[0] == 'pk' for ev in want for e in ev)
    src = {}
    for sm in mod['samples']:
        sid = BRIEF_IDS.get(sm['name'])
        if sid is None or sm['len'] <= 2:
            continue
        ref = src.setdefault(sid, sm)
        if ref is not sm and ref['data'] != sm['data']:
            win = sm if sm['name'] == BRIEF_BASE[sid] else ref         # one sample per id: the exact base name wins
            print('WARNING: CVX instruments "%s" and "%s" (one sample id %d) differ: using the data of "%s"' % (
                ref['name'], sm['name'], sid, win['name']))
            src[sid] = win
    used = set(e[2] for ev in want for e in ev if e[0] == 'cxt')
    ratio = mp.MIXHZ / mp.NATIVE214
    drums = {}
    for sid in sorted(used):
        r = mp.resample(src[sid]['data'], ratio)
        pk = max(abs(x) for x in r) or 1
        drums[sid] = mp.to_i8(r, min(1.0, 127.0 / pk))
    peak = max(max(abs(x) for x in v) for v in drums.values())
    scale = 127.0 / peak
    pcm = {sid: bytes(max(-127, min(127, int(round(x * scale)))) & 255 for x in v) for sid, v in drums.items()}
    info = ['briefing drums: %s, peak %d -> x%.2f (common gain)' % (
        ', '.join('%d %s %d' % (k, BRIEF_BASE[k][4:], len(v)) for k, v in sorted(pcm.items())), peak, scale)]
    return dict(stream=stream, s1=s1, ntick=total, loop=loop, pcm=pcm, info=info)


def brief_place(pcm, room_a):
    """the briefing drums' places in bank $26: region A = the creature sounds' samples (room_a bytes at cvx.s `pcm`), region B = the
    bank's free tail behind cvx.bin (cvmpcm + CVM_PCM_LEN ..; its room is asserted at link time).  Largest first into A while it
    fits.  -> {sid: ('A' | 'B', offset)}, used A, used B"""
    place, ua, ub = {}, 0, 0
    for sid in sorted(pcm, key=lambda k: (-len(pcm[k]), k)):
        n = len(pcm[sid])
        if ua + n <= room_a:
            place[sid] = ('A', ua)
            ua += n
        else:
            place[sid] = ('B', ub)
            ub += n
    return place, ua, ub


def brief_files(bcx, out_pcm, out_inc):
    """build/brief.pcm (the briefing drums, sample id order) and build/brief.inc (intro.s: per id 6..9 the offset and length in it)"""
    blob = bytearray()
    lines = ['; generated by mkmusic.py: the briefing drums for intro.s (%s); per sample id 6..%d: offset in brief.pcm, length (0: unused)'
             % (os.path.basename(SONGS['BRIEF_CX']), NSID - 1), 'BRF_ID0 = 6', 'BRF_NID = %d' % (NSID - 6),
             'MUS_SONG_BRIEF_PK = %d                ; music.s song numbers (music.inc: every slot is always present)' % ALL_SLOTS.index('BRIEF_PK'),
             'MUS_SONG_BRIEF_CX = %d' % ALL_SLOTS.index('BRIEF_CX'), 'brf_tab:']
    for sid in range(6, NSID):
        b = bcx['pcm'].get(sid, b'')
        lines.append('        .word %d, %d' % (len(blob), len(b)))
        blob += b
    lines.append('BRF_PCM_LEN = %d' % len(blob))
    open(out_pcm, 'wb').write(blob)
    open(out_inc, 'w').write('\n'.join(lines) + '\n')


# SET_CVOL 0..15 -> gain 0..256: the same list as cvx.s `gains` (3 dB steps)
GAINS = [0, 2, 3, 4, 6, 8, 11, 16, 23, 32, 46, 64, 91, 128, 181, 256]
NSID = 10                                                       # the player's sample ids (mkplayer CVX_NAMES: 0..5) + the briefing's (6..9)


def covox_inc(cb, bcx=None):
    """build/cvm.inc: the sample table cvm_sid (start, end of each id as an address in bank $26: cvmpcm + offset; the briefing's ids 6..9:
    their places over the creature sounds (`pcm`) and in the free tail, see brief_place) and the volume table cvm_gl (G = gain(CVOL) *
    level / 15, 0..256: index CVOL * 16 + level)"""
    inc = ['; generated by mkmusic.py: the Covox title-music drums (cvx.s), %d bytes of 7.8 kHz 8-bit signed samples (cvm.pcm)' % len(cb['pcm']),
           'CVM_PCM_LEN = %d' % len(cb['pcm']),
           '; sample id -> (first address, end address) in bank $26 (ids of mkplayer.CVX_NAMES: SNARE KICK HIHAT CRASH TOM PIPE; 6..9 the intro\'s',
           '; briefing drums: only valid while intro.s has swapped them in); an id the song does not use is empty',
           'cvm_sid:']
    for sid in range(6):
        o, n = cb['sids'].get(sid, (0, 0))
        inc.append('        .word cvmpcm + %d, cvmpcm + %d' % (o, o + n))
    ua = ub = 0
    if bcx is not None:
        place, ua, ub = brief_place(bcx['pcm'], os.path.getsize(CVX_PCM))
    for sid in range(6, NSID):
        if bcx is None or sid not in bcx['pcm']:
            inc.append('        .word 0, 0')
            continue
        reg, o = place[sid]
        base = 'pcm' if reg == 'A' else 'cvmpcm + CVM_PCM_LEN'
        inc.append('        .word %s + %d, %s + %d   ; %s' % (base, o, base, o + len(bcx['pcm'][sid]), BRIEF_BASE[sid]))
    inc.append('BRF_A_LEN = %d                   ; the briefing drums over the creature sounds\' samples (intro.s swaps them)' % ua)
    inc.append('BRF_B_LEN = %d                   ; ... and in the free tail of the bank' % ub)
    inc.append('        .assert pcm + BRF_A_LEN <= cvmpcm, error, "the briefing drums overflow the creature sounds\' samples"')
    inc.append('        .assert cvmpcm + CVM_PCM_LEN + BRF_B_LEN <= $10000, error, "the briefing drums overflow bank $26"')
    inc.append('; volume: G[CVOL * 16 + level] = (gain * level + 7) / 15')
    inc.append('cvm_gl:')
    for k in range(16):
        inc.append('        .word ' + ', '.join(str((GAINS[k] * l + 7) // 15) for l in range(16)))
    return '\n'.join(inc) + '\n'


def sha1_of(path):
    import hashlib
    return hashlib.sha1(open(path, 'rb').read()).hexdigest()


def cli(argv):
    opts = {'--dir': None, '--mono': None, '--stereo': None, '--covox': None, '--brief-dir': None, '--brief-pokey': None, '--brief-covox': None,
            '--death-pokey': None, '--death-stereo': None}
    pos = []
    i = 0
    while i < len(argv):
        if argv[i] in opts and i + 1 < len(argv):
            opts[argv[i]] = argv[i + 1]
            i += 2
        else:
            pos.append(argv[i])
            i += 1
    return opts, pos


def main(out_dat, out_inc, out_pcm=None, out_cvm=None, out_bpcm=None, out_binc=None):
    pk_slots = [k for k in SONGS if k not in ('COVOX', 'BRIEF_CX')]
    songs = {k: Song(k) for k in pk_slots}
    cb = covox_build(SONGS['COVOX']) if 'COVOX' in SONGS else None
    bcx = brief_cx_build(SONGS['BRIEF_CX']) if 'BRIEF_CX' in SONGS else None
    dat = bytearray()
    DAT = 0x2000                                            # the packed streams from here in bank $22 (music.cfg)
    ent = []
    dst = 0
    dovl = None                                             # the game-over tune's place in bank $23 (over the briefing's streams)
    dmax = 0
    info = []
    for key in ALL_SLOTS:
        if key not in SONGS:
            continue
        if key == 'COVOX':
            stream, s1, ntick = cb['stream'], cb['s1'], cb['ntick']
            flags = 2 | 4 | 8                               # POKEY 1, POKEY 2 (music.s skips it without a second POKEY), Covox
            fmt, loop = 'PK+CVX', cb['loop']
        elif key == 'BRIEF_CX':
            stream, s1, ntick = bcx['stream'], bcx['s1'], bcx['ntick']
            flags = 8                                       # the four Covox channels only
            fmt, loop = 'CVX', bcx['loop']
        else:
            s = songs[key]
            stream, s1 = encode(s)
            verify_stream(s, stream, s1)
            flags = (2 if s.pk[0] else 0) | (4 if s.pk[1] else 0) | (16 if s.oneshot else 0)
            fmt, loop, ntick = s.fmt, s.loop, s.ntick
        comp = lz4_block(stream)
        assert lz4_unblock(comp, len(stream)) == stream
        coff = DAT + len(dat)
        dat += comp
        if key in DEATH_SLOTS:
            # bank $23 is full with the five songs above: the game-over tune is unpacked on demand (music.s dstart, flags 32) over the
            # briefing's streams, which only the boot intro plays (mus_init unpacks them afresh at every boot); one at a time
            flags |= 32
            assert dovl is not None, "the game-over tune overlays the briefing: BRIEF_PK comes first"
            d = dovl
            assert d + len(stream) + 8 <= 0x10000, ('the game-over tune overflows bank $23', key, hex(d + len(stream)))
            dmax = max(dmax, d + len(stream) + 8)
        else:
            d = dst
            dst += len(stream) + 8
            assert dst < 0x10000
            if key == 'BRIEF_PK':
                dovl = d                                    # the first of the briefing's streams: the game-over tune's place
        ent.append((coff, len(comp), d, d + s1, flags))
        info.append((key, len(stream), len(comp), ntick))
        print('  %s: %s instruments, %s' % (key, fmt, 'once (one-shot)' if flags & 16 else 'loop at tick %d' % loop))
    assert DAT + len(dat) <= 0xC000, hex(DAT + len(dat))
    inc = ['; generated by mkmusic.py: the title music tables (music.s)',
           'MUS_NSONG = %d' % len(ent),
           '; per song (10 bytes): packed stream (offset in bank $22, length), unpacked at (offset in bank $23), the loop restart tick offset,',
           '; flags (2 POKEY 1, 4 POKEY 2, 8 Covox, 16 one-shot: no loop, the song ends after its $7F tick, 32 unpacked on demand by its',
           '; start, not by mus_init: over the briefing\'s streams); songs: 0 SINGLE, 1 STEREO, 2 COVOX (the title), 3 BRIEF_PK, 4 BRIEF_CX',
           '; (the intro), 5 DEATH_PK, 6 DEATH_ST (the game-over tune: one-shot, on demand)',
           'mus_songtab:']
    for (coff, cl, d, l, fl), (key, *_r) in zip(ent, info):
        inc.append('        .word $%04X, %d, $%04X, $%04X\n        .byte %d, 0   ; %s' % (coff, cl, d, l, fl, key))
    for k, (key, *_r) in enumerate(info):
        inc.append('MUS_SONG_%s = %d' % (key, k))
    open(out_inc, 'w').write('\n'.join(inc) + '\n')
    open(out_dat, 'wb').write(dat)
    print('music.dat: %d bytes (packed streams), unpacked %d bytes in bank $23' % (len(dat), dst))
    if dovl is not None and dmax:
        print('  the game-over tune: unpacked on demand at $23%04X (over the briefing), up to $%04X (%d bytes free behind it)' % (
            dovl, dmax, 0x10000 - dmax))
    for key, raw, c, nt in info:
        print('  %-8s %d ticks, stream %d -> %d bytes packed' % (key, nt, raw, c))
    if cb is not None and out_pcm:
        open(out_pcm, 'wb').write(cb['pcm'])
        open(out_cvm, 'w').write(covox_inc(cb, bcx))
        for line in cb['info']:
            print('  ' + line)
        print('cvm.pcm: %d bytes' % len(cb['pcm']))
    if bcx is not None and out_bpcm:
        brief_files(bcx, out_bpcm, out_binc)
        for line in bcx['info']:
            print('  ' + line)
        place, ua, ub = brief_place(bcx['pcm'], os.path.getsize(CVX_PCM))
        print('brief.pcm: %d bytes; in bank $26: %d over the creature sounds (%d), %d in the free tail' % (
            sum(len(v) for v in bcx['pcm'].values()), ua, os.path.getsize(CVX_PCM), ub))


if __name__ == '__main__':
    opts, pos = cli(sys.argv[1:])
    bopts = dict(brief_dir=opts['--brief-dir'], brief_pk=opts['--brief-pokey'], brief_cx=opts['--brief-covox'],
                 death_pk=opts['--death-pokey'], death_st=opts['--death-stereo'])
    if pos[:1] == ['--select'] and len(pos) == 2:
        ch = choose_songs(opts['--dir'], opts['--mono'], opts['--stereo'], covox=opts['--covox'], **bopts)
        open(pos[1], 'w').write(''.join('%s %s %s\n' % (k, ch[k], sha1_of(ch[k])) for k in ALL_SLOTS))
    elif len(pos) in (2, 4, 6):
        choose_songs(opts['--dir'], opts['--mono'], opts['--stereo'], quiet=True, covox=opts['--covox'], **bopts)
        main(*pos)
    else:
        choose_songs(opts['--dir'], opts['--mono'], opts['--stereo'], covox=opts['--covox'], **bopts)
        for k in SONGS:
            if k not in ('COVOX', 'BRIEF_CX'):
                s = Song(k)
                print(k, s.ntick, 'mod tempo', s.mod_tempo)
