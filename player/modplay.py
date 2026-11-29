"""modplay.py - ProTracker MOD reader + replay simulation (build time) for the standalone player.

The Atari side has no effect logic: this module plays the MOD tick by tick (speed / tempo, arpeggio 0xy, tone portamento
3xx, vibrato 4xy, volume Cxx, retrigger E9x, note cut ECx, note delay EDx, pattern break Dxx, position jump Bxx, speed /
tempo Fxx) and returns the state of every channel at every tick.

A tick is 2.5 / tempo s; at tempo 125 exactly one 50 Hz PAL VBI (all four songs run at speed 6, tempo 125).
"""
import struct

PERIODS = [856, 808, 762, 720, 678, 640, 604, 570, 538, 508, 480, 453,
           428, 404, 381, 360, 339, 320, 302, 285, 269, 254, 240, 226,
           214, 202, 190, 180, 170, 160, 151, 143, 135, 127, 120, 113]
SINE = [0, 24, 49, 74, 97, 120, 141, 161, 180, 197, 212, 224, 235, 244, 250, 253,
        255, 253, 250, 244, 235, 224, 212, 197, 180, 161, 141, 120, 97, 74, 49, 24]   # ProTracker vibrato table
NCH = {b'M.K.': 4, b'M!K!': 4, b'4CHN': 4, b'6CHN': 6, b'8CHN': 8, b'10CH': 10, b'12CH': 12}


def parse_mod(path):
    b = open(path, 'rb').read()
    if len(b) < 1084:
        raise ValueError('too short for a ProTracker MOD (%d bytes)' % len(b))
    magic = b[1080:1084]
    nch = NCH.get(magic)
    if nch is None:
        raise ValueError('not a ProTracker MOD (unknown tag %r at offset 1080)' % magic)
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
        s['data'] = [x - 256 if x > 127 else x for x in b[p:p + s['len']]]
        p += s['len']
    if p != len(b):
        raise ValueError('file size %d does not match its header (%d bytes of patterns + samples expected)' % (len(b), p))
    return dict(nch=nch, samples=smp, order=order, patterns=pats, name=b[:20].rstrip(b'\0').decode('latin1'))


def semitone(period, delta):
    idx = None
    for i, p in enumerate(PERIODS):
        if p <= period:
            idx = i
            break
    if idx is None:
        idx = len(PERIODS) - 1
    return PERIODS[min(len(PERIODS) - 1, idx + delta)]


class Chan:
    def __init__(self):
        self.period = 0
        self.inst = 0
        self.vol = 0
        self.target = 0
        self.porta = 0
        self.arp = None
        self.arp_base = 0
        self.vib_speed = self.vib_depth = self.vib_pos = 0
        self.vib = False
        self.playing = False
        self.trig = False
        self.cut = False
        self.pending = None      # note delay: (inst, period)


def simulate(mod):
    """-> (ticks, info).  ticks[t][ch] = dict(inst, period, vol, trig, playing); info: loop tick, tempo set."""
    ch = [Chan() for _ in range(mod['nch'])]
    smp = mod['samples']
    speed, tempo = 6, 125
    ticks = []
    rowmap = []                                # (order index, row) per row start tick
    pos, row = 0, 0
    visited = set()
    rowmap_ticks = {}
    loop_tick = None
    total = None
    tempos = set()
    while True:
        key = (pos, row)
        if key in visited:
            if loop_tick is not None:
                break                              # second revisit: the extra row (pass-2 state of the loop tick) is done
            loop_tick = rowmap_ticks[key]
            total = len(ticks)
            extra_left = True
        if key not in visited:
            visited.add(key)
            rowmap_ticks[key] = len(ticks)
        cells = mod['patterns'][mod['order'][pos]][row]
        jump = None
        brk = None
        for (s, per, e, par) in cells:
            if e == 0xF:
                if par < 32:
                    speed = par or 1
                else:
                    tempo = par
            elif e == 0xB:
                jump = par
            elif e == 0xD:
                brk = (par >> 4) * 10 + (par & 15)
        tempos.add(tempo)
        for t in range(speed):
            for c, (s, per, e, par) in zip(ch, cells):
                c.trig = False
                x, y = par >> 4, par & 15
                if t == 0:
                    c.arp = None
                    c.vib = False
                    c.cut = False
                    c.pending = None
                    delay = (e == 0xE and x == 0xD and y > 0)
                    if s:
                        if not delay:
                            c.inst = s
                            c.vol = smp[s - 1]['vol']
                    if per:
                        if e == 3:
                            c.target = per
                        elif delay:
                            c.pending = (s if s else c.inst, per, y)
                        else:
                            c.period = per
                            c.target = per
                            c.trig = True
                            c.playing = True
                            if c.vib_pos is not None:
                                c.vib_pos = 0
                    if e == 3 and par:
                        c.porta = par
                    if e == 4:
                        if x:
                            c.vib_speed = x
                        if y:
                            c.vib_depth = y
                        c.vib = True
                    if e == 0xC:
                        c.vol = min(64, par)
                    if e == 0 and par:
                        c.arp = (x, y)
                        c.arp_base = c.period
                else:
                    if c.pending and c.pending[2] == t:
                        s2, per2, _ = c.pending
                        c.inst = s2
                        c.vol = smp[s2 - 1]['vol']
                        c.period = per2
                        c.target = per2
                        c.trig = True
                        c.playing = True
                        c.vib_pos = 0
                    if e == 3 and c.period and c.target:
                        if c.period < c.target:
                            c.period = min(c.target, c.period + c.porta)
                        elif c.period > c.target:
                            c.period = max(c.target, c.period - c.porta)
                    if e == 4:
                        c.vib_pos = (c.vib_pos + c.vib_speed) & 63
                    if e == 0xE and x == 9 and y and t % y == 0:
                        c.trig = True
                if e == 0xE and x == 0xC and t == y:
                    c.vol = 0
                    c.cut = True
                per_out = c.period
                if c.arp and c.period:
                    per_out = (c.arp_base, semitone(c.arp_base, c.arp[0]), semitone(c.arp_base, c.arp[1]))[t % 3]
                if c.vib and t > 0 and c.period:
                    d = SINE[c.vib_pos & 31] * c.vib_depth // 128
                    per_out = c.period + (d if (c.vib_pos & 32) == 0 else -d)
                c._out = per_out
            ticks.append([dict(inst=c.inst, period=c._out, vol=c.vol, trig=c.trig, playing=c.playing and c.period > 0)
                          for c in ch])
        # advance
        if brk is not None or jump is not None:
            pos = jump if jump is not None else pos + 1
            row = brk if brk is not None else 0
        else:
            row += 1
            if row >= 64:
                row = 0
                pos += 1
        if pos >= len(mod['order']):
            pos = 0
    if tempos != {125}:
        raise ValueError('MOD tempo %s: only tempo 125 (1 tick = one 50 Hz frame) is supported' % sorted(tempos))
    return ticks, loop_tick, total
