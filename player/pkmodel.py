"""pkmodel.py - the POKEY voice model shared by the player converter (mkplayer.py) and the game's title-music converter
(vbxe/mkmusic.py): MOD channel state per tick ("PK ..." instruments, pkinst.py) -> (AUDF, AUDC) of one POKEY voice."""
import pkinst


def vol4(v, amp):
    """AUDC volume 0..15 from the MOD volume 0..64 and the sample window's peak-to-peak (0..1)"""
    return int(round(15.0 * (v / 64.0) * min(1.0, amp)))


def valid15(x):
    """nearest integer AUDF+1 for a 15-step poly4 pattern: not a multiple of 3 or 5 (else the pattern is 5 / 3 / 1 steps)"""
    x = int(round(x))
    for d in range(0, 6):
        for c in (x - d, x + d):
            if 1 <= c <= 256 and c % 3 and c % 5:
                return c
    return x


def valid5(x):
    """nearest AUDF+1 for the 5-step pattern of poly4 (the '1:4' bass): a multiple of 3, not of 5"""
    x = int(round(x))
    best = None
    for c in range(max(3, x - 3), x + 4):
        if c % 3 == 0 and c % 5 and 1 <= c <= 256:
            if best is None or abs(c - x) < abs(best - x):
                best = c
    return best


class PkModel:
    """one POKEY voice: MOD channel state per tick -> (AUDF, AUDC) or None (silent)"""

    def __init__(self, instrs):
        self.instrs = instrs
        self.pos = 0.0                  # bytes since the trigger
        self.k = 0                      # ticks since the trigger
        self.macro_cache = {}
        self.stats = {}

    def state(self, st):
        """st = tick channel dict; returns (audf, audc) | None"""
        i = st['inst']
        ins = self.instrs.get(i)
        if st['trig']:
            self.pos = 0.0
            self.k = 0
        k, pos = self.k, self.pos
        self.k += 1
        if ins is None or not st['playing'] or st['vol'] <= 0:
            if ins is not None and st['period']:
                self.pos += pkinst.TICK * pkinst.PAULA / st['period']
            return None
        period = st['period']
        w = pkinst.TICK * pkinst.PAULA / period
        self.pos += w
        if ins.kind == 'drum':
            key = (i, period)
            mac = self.macro_cache.get(key)
            if mac is None:
                mac = self.macro_cache[key] = pkinst.drum_macro(ins.s, period)
            if k >= len(mac):
                return None
            m = mac[k]
            v = vol4(st['vol'], m['amp'])
            if v == 0 or m['kind'] == 'off':
                return None
            if m['kind'] == 'noise':
                a = max(1, min(256, int(round(m['audf1']))))
                return (a - 1, 0x80 | v)
            if m['kind'] == 'tone':
                a = max(1, min(256, int(round(m['audf1']))))
                return (a - 1, 0xA0 | v)
            a = valid15(max(1.0, m['audf1']))
            return (a - 1, 0xC0 | v)
        # tonal
        pp = self.window_pp(ins, pos, w)
        v = vol4(st['vol'], pp / 254.0)
        if v == 0:
            return None
        a1 = ins.tone_audf1(period)
        if ins.kind == 'tone':
            a = max(1, min(256, int(round(a1))))
            return (a - 1, 0xA0 | v)
        if ins.kind == 'poly4fix':
            a = max(1, min(256, int(round(a1))))
            return (a - 1, 0xC0 | v)
        if ins.kind == 'poly5fix':
            a = max(1, min(256, int(round(a1))))
            return (a - 1, 0x20 | v)
        if ins.kind == 'bass':
            if a1 > 256.4:
                # below the 8-bit divider range at 64 kHz: the 15-step poly4 pattern (3x the divider: a1 / 3)
                self.stats['bass15'] = self.stats.get('bass15', 0) + 1
                a = valid15(a1 / 3.0)
                return (a - 1, 0xC0 | v)
            a = valid5(a1)
            self.stats['bass_err'] = max(self.stats.get('bass_err', 0), abs(a - a1) / a1)
            return (a - 1, 0xC0 | v)
        raise ValueError(ins.kind)

    @staticmethod
    def window_pp(ins, pos, w):
        s = ins.s
        d = s['data']
        n = len(d)
        lo, hi = 127, -128
        a, b = int(pos), int(pos + max(w, 1))
        for i in range(a, b):
            if i >= n:
                if s['ll'] <= 2:
                    break
                i = s['ls'] + (i - s['ls']) % s['ll']
            x = d[i]
            lo = min(lo, x)
            hi = max(hi, x)
        if hi < lo:
            return 0
        return hi - lo
