"""pkinst.py - the POKEY imitation instruments ("PK ..." samples of the user's MODs) -> POKEY voice state per tick.

Tonal instruments (pure tone $Ax, poly4 $Cx, poly5 $2x): the instrument name gives the AUDF (hex) at the sample's base
pitch; the pitch of a note is that of the sample loop:  f_cycle = PAULA / (period * loop_bytes / cycles)  (cycles counted
in the loop: rising edges for the tones, the pattern repetition for the poly instruments), and the POKEY divider is chosen
so that the chip's own pattern repeats at f_cycle:
    pure tone    2 divider steps per cycle           AUDF + 1 = BASE / (2 f_cycle)
    poly4 $Cx    steps per cycle from the sample     BASE = PHI2 / 28 (64 kHz)
Amplitude envelopes (LEAD decay, ARP pluck, the drums) are read from the samples (peak per tick window) and baked into
the AUDC volume of each tick: the Atari only plays register writes.
"""
import math

PAULA = 3546895.0
PAL_PHI2 = 1773447.0
BASE = PAL_PHI2 / 28.0              # 63337.4 Hz, the 64 kHz clock of POKEY
TICK = 0.02                         # 1 tick = 20 ms (tempo 125)


def audf_name(name):
    if 'AUDF=' in name:
        return int(name.split('AUDF=')[1][:2], 16)
    return None


def loop_part(s):
    d = s['data']
    if s['ll'] > 2:
        return d[s['ls']:s['ls'] + s['ll']]
    return d


def count_rises(lp, lo=0):
    """rising edges of a +-level square wave over the (cyclic) loop"""
    n = 0
    for k in range(len(lp)):
        if lp[k - 1] < lo and lp[k] >= lo:
            n += 1
    return n


def peak_env(s, pos0, nbytes):
    """peak |sample| (0..127) of bytes [pos0, pos0 + nbytes) of the sample, looping if it loops; 0 past the end"""
    d = s['data']
    n = len(d)
    if nbytes < 1:
        nbytes = 1
    pk = 0
    ls, ll = s['ls'], s['ll']
    for i in range(int(pos0), int(pos0) + int(nbytes)):
        if i >= n:
            if ll <= 2:
                break
            i = ls + (i - ls) % ll
        pk = max(pk, abs(d[i]))
    return pk


class Instr:
    """one PK instrument: kind in 'tone', 'poly4fix', 'poly5fix', 'bass', 'drum'"""

    def __init__(self, idx, s):
        self.idx = idx
        self.s = s
        self.name = s['name']
        n = self.name
        self.audf_nn = audf_name(n)
        self.loops = s['ll'] > 2
        if ' SQ ' in n or 'pure' in n:
            self.kind = 'tone'
            lp = loop_part(s)
            self.cycles = count_rises(lp)
            self.bpc = len(lp) / self.cycles
        elif ' P4 ' in n:
            self.kind = 'poly4fix'
            self.base_period = 113                     # the poly instruments are played at B-3 (113) only
        elif ' P5 ' in n:
            self.kind = 'poly5fix'
            self.base_period = 113
        elif 'BASS' in n:
            self.kind = 'bass'
            lp = loop_part(s)
            self.cycles = count_rises(lp)
            self.bpc = len(lp) / self.cycles
        else:
            self.kind = 'drum'
        self.ref = None

    def tone_audf1(self, period):
        """real AUDF + 1 of the pure tone / poly pattern for this note"""
        if self.kind == 'tone':
            return BASE * period * self.bpc / (2.0 * PAULA)
        if self.kind in ('poly4fix', 'poly5fix'):
            return (self.audf_nn + 1) * period / float(self.base_period)
        if self.kind == 'bass':
            return BASE * period * self.bpc / (5.0 * PAULA)
        raise ValueError(self.kind)


# ---------------------------------------------------------------- the drums (PK samples with a noise / sweep content)
def crossings(d):
    """fractional sample positions of the zero crossings of d (linear interpolation)"""
    out = []
    prev = d[0]
    for i in range(1, len(d)):
        a, b = prev, d[i]
        if (a < 0) != (b < 0) and a != b:
            out.append(i - 1 + (0 - a) / float(b - a))
        prev = b
    return out


def drum_macro(s, period, tick=TICK):
    """Per-tick macro of a drum sample played at `period`: list of dict(kind, audf1, amp)
       kind 'tone' (pure $Ax, AUDF+1 = audf1), 'poly4' (15-step poly4, $Cx), 'noise' (poly17 $8x), 'off'.
       amp = peak of the window / 127 (volume factor); the window is the sample bytes of the tick (at this period)."""
    d = s['data']
    rate = PAULA / period
    w = tick * rate
    cx = crossings(d)
    out = []
    nwin = int(math.ceil(len(d) / w))
    for k in range(nwin):
        a, b = k * w, (k + 1) * w
        seg = d[int(a):int(b)]
        if not seg:
            break
        pk = max(abs(x) for x in seg)
        # crossings inside the window
        inside = [c for c in cx if a <= c < b]
        n = len(inside)
        # run structure: tonal if most samples sit in long runs of constant sign
        runs = []
        run = 1
        for j in range(1, len(seg)):
            if (seg[j] < 0) == (seg[j - 1] < 0):
                run += 1
            else:
                runs.append(run)
                run = 1
        runs.append(run)
        longfrac = sum(r for r in runs if r >= 10) / float(len(seg))
        if pk < 6:
            kind, audf1 = 'off', 1
        elif n >= 40 or longfrac < 0.5:
            # noise: crossings per second -> divider steps per second (the flip-flop takes a random bit: 1 crossing / 2 steps)
            zc_rate = n / tick
            fstep = max(2.0 * zc_rate, 1.0)
            kind, audf1 = 'noise', BASE / fstep
        else:
            # tone: frequency from the half-cycle lengths (crossing intervals whose middle lies in the window), else the
            # nearest crossing intervals
            ivs = []
            for j in range(1, len(cx)):
                mid = 0.5 * (cx[j] + cx[j - 1])
                if a <= mid < b:
                    ivs.append(cx[j] - cx[j - 1])
            if not ivs:
                near = [j for j in range(1, len(cx)) if cx[j - 1] <= a <= cx[j]]
                ivs = [cx[near[0]] - cx[near[0] - 1]] if near else [w]
            half = sum(ivs) / len(ivs)
            f = rate / (2.0 * half)
            kind, audf1 = 'tone', BASE / (2.0 * f)
            if audf1 > 256:
                kind, audf1 = 'poly4', BASE / (15.0 * f)
        out.append(dict(kind=kind, audf1=audf1, amp=pk / 127.0, n=n, long=longfrac))
    return out
