#!/usr/bin/env python3
"""POKEY register-stream -> WAV renderer (pure Python, standard library only).

Model (after docs/kb/06-pokey-audio.md and the usual POKEY descriptions):
  * 4 channels, AUDF1-4 / AUDC1-4 / AUDCTL ($D200-$D208 = offsets 0-8).
  * Clocks: 64 kHz (every 28 CPU cycles) or 15 kHz (every 114), channel 1 / 3
    optionally the 1.79 MHz machine clock (AUDCTL bits 6 / 5); 16-bit joined
    pairs 1+2 / 3+4 (bits 4 / 3): the output is the high channel, period
    AUDF16 + 1 base ticks (+7 cycles at 1.79 MHz; unjoined 1.79 MHz: AUDF + 4).
  * A channel's divider reloads from the CURRENT AUDF at each underflow (writes
    to AUDF do not restart the count); it is armed by the first AUDF write.
  * Underflow: AUDC bit 7 = 0 -> the flip-flop is clocked only when the 5-bit
    poly is 1; then bit 5 = 1 toggles it, else it takes the 4-bit poly (bit 6 = 1)
    or the 17-bit poly (AUDCTL bit 7 = 1: 9-bit) (bit 6 = 0).  => $A0/$E0 pure
    tone, $C0 poly4, $80 poly17, $20/$60 gated square, $00 / $40 noise.
  * The poly counters run on the 1.79 MHz clock: the poly bit is looked up by
    absolute cycle (4: 15, 5: 31, 9: 511, 17: 131071 long; the LFSR taps are the
    POKEY ones: x^4+x^3+1, x^5+x^3+1, x^9+x^5+1, x^17+x^12+1; phase at cycle 0 is
    an arbitrary all-ones start, not the exact power-up phase).
  * AUDC bit 4 = volume-only: the channel output is its volume (DC).
  * High-pass (AUDCTL bit 2: ch1 by ch3, bit 1: ch2 by ch4): output = flip-flop
    XOR latch, latch sampled from the flip-flop on every underflow of the clocking
    channel (approximation, as in common emulators).
  * Mix: linear sum of the 4 volumes (0..60), DC removed (1-pole high-pass ~ 10 Hz),
    scaled to 16 bit.  The real POKEY DAC is slightly non-linear: not modelled.
  * Output: the exact piecewise-constant waveform is integrated (box filter) over
    each output sample; render at a multiple of the rate and decimate with
    ffmpeg for a better anti-alias (see --oversample).

Event log format for the CLI: one "cycle reg value" per line (decimal or $hex),
cycle = CPU cycle since the start; reg 0-8 or $D200-$D208.
"""
import array, bisect, heapq, math, struct, subprocess, sys, wave

PAL_CLOCK = 1773447
NTSC_CLOCK = 1789773


def _lfsr(bits, taps, length, init=None):
    """Bit sequence of a max-length Fibonacci LFSR (shift right, feedback in the top bit)."""
    reg = init if init is not None else (1 << bits) - 1
    seq = bytearray()
    for _ in range(length):
        seq.append(reg & 1)
        fb = 0
        for t in taps:
            fb ^= (reg >> t) & 1
        reg = (reg >> 1) | (fb << (bits - 1))
    assert reg == (init if init is not None else (1 << bits) - 1), 'LFSR is not maximal length'
    return seq


POLY4 = _lfsr(4, (0, 1), 15)
POLY5 = _lfsr(5, (0, 2), 31)
POLY9 = _lfsr(9, (0, 4), 511)
POLY17 = _lfsr(17, (0, 5), 131071)


class Pokey:
    def __init__(self, clock=PAL_CLOCK):
        self.clock = clock
        self.audf = [0] * 4
        self.audc = [0] * 4
        self.audctl = 0
        self.ff = [0] * 4            # flip-flops
        self.nxt = [None] * 4        # next underflow cycle (None = not armed)
        self.hp = [0, 0]             # high-pass latches (ch1, ch2)
        self.level = 0               # current mixed level 0..60
        self.changes = [(0, 0)]      # (cycle, level)

    # --- configuration derived from AUDCTL ---------------------------------
    def _div(self, ch):
        """(cycles per clock tick, extra) for the channel clock."""
        c = self.audctl
        if ch == 0 and c & 0x40: return 1
        if ch == 2 and c & 0x20: return 1
        return 114 if c & 1 else 28

    def _joined_high(self, ch):
        """True if `ch` (1 or 3) is the high byte of a joined pair."""
        return (ch == 1 and self.audctl & 0x10) or (ch == 3 and self.audctl & 0x08)

    def _joined_low(self, ch):
        return (ch == 0 and self.audctl & 0x10) or (ch == 2 and self.audctl & 0x08)

    def _period(self, ch):
        """Underflow period in CPU cycles for output channel `ch`."""
        if self._joined_high(ch):
            lo = ch - 1
            n = self.audf[ch] * 256 + self.audf[lo]
            d = self._div(lo)
            return (n + 7) if d == 1 else (n + 1) * d
        d = self._div(ch)
        return (self.audf[ch] + 4) if d == 1 else (self.audf[ch] + 1) * d

    def _active(self, ch):
        return not self._joined_low(ch)

    # --- output ----------------------------------------------------------
    def _mix(self):
        tot = 0
        for ch in range(4):
            if not self._active(ch): continue
            c = self.audc[ch]; vol = c & 15
            if c & 0x10:
                tot += vol; continue
            bit = self.ff[ch]
            if ch == 0 and self.audctl & 4: bit ^= self.hp[0]
            if ch == 1 and self.audctl & 2: bit ^= self.hp[1]
            if bit: tot += vol
        return tot

    def _update(self, t):
        lv = self._mix()
        if lv != self.level:
            self.level = lv
            self.changes.append((t, lv))

    # --- events ----------------------------------------------------------
    def write(self, t, reg, val):
        reg &= 0xFF
        if reg >= 0xD200: reg -= 0xD200
        if reg == 8:
            self.audctl = val
            # re-arm clocks lazily: pending underflows keep their time
            self._update(t)
        elif reg < 8:
            ch = reg >> 1
            if reg & 1:
                self.audc[ch] = val
            else:
                first = self.nxt[ch] is None
                self.audf[ch] = val
                if first:
                    d = self._div(ch)
                    self.nxt[ch] = (t // d + 1) * d + self._period(ch)
            self._update(t)

    def underflow(self, t, ch):
        """Process the underflow of output channel `ch` at cycle t; returns False if the channel is not active."""
        if not self._active(ch):
            self.nxt[ch] = t + 28 * 256   # joined low byte: no output; keep it parked
            return
        c = self.audc[ch]
        if not c & 0x10:
            if (c & 0x80) or POLY5[t % 31]:
                if c & 0x20:
                    self.ff[ch] ^= 1
                elif c & 0x40:
                    self.ff[ch] = POLY4[t % 15]
                elif self.audctl & 0x80:
                    self.ff[ch] = POLY9[t % 511]
                else:
                    self.ff[ch] = POLY17[t % 131071]
        # high-pass latches: ch3 clocks the ch1 filter, ch4 the ch2 filter
        if ch == 2 and self.audctl & 4: self.hp[0] = self.ff[0]
        if ch == 3 and self.audctl & 2: self.hp[1] = self.ff[1]
        self.nxt[ch] = t + self._period(ch)
        self._update(t)

    def run(self, events, end):
        """events: sorted list of (cycle, reg, value); runs until cycle `end`."""
        i = 0; n = len(events)
        while True:
            tw = events[i][0] if i < n else end
            # next underflow
            best = None
            for ch in range(4):
                if self.nxt[ch] is not None and (best is None or self.nxt[ch] < self.nxt[best]):
                    best = ch
            tu = self.nxt[best] if best is not None else end
            if min(tw, tu) >= end:
                break
            if tw <= tu:
                _, reg, val = events[i]; i += 1
                self.write(tw, reg, val)
            else:
                self.underflow(tu, best)
        self.changes.append((end, self.level))


def integrate(changes, end, clock, rate):
    """Box-filter the piecewise-constant (cycle, level) list to `rate`; returns floats (level units)."""
    spc = clock / rate               # cycles per sample
    n = int(end / spc)
    out = [0.0] * n
    lvl = changes[0][1]
    t = 0.0; k = 0; acc = 0.0        # time, sample index, integral inside sample k
    for ct, cl in changes[1:]:
        while t < ct and k < n:      # the level `lvl` holds from t to ct
            kend = (k + 1) * spc
            if ct < kend:
                acc += lvl * (ct - t); t = ct
                break
            acc += lvl * (kend - t)
            out[k] = acc / spc
            k += 1; acc = 0.0; t = kend
            cnt = int((ct - t) // spc)       # whole constant samples
            if cnt > 0:
                cnt = min(cnt, n - k)
                out[k:k + cnt] = [float(lvl)] * cnt
                k += cnt; t = k * spc
        lvl = cl
        if k >= n: break
    return out


def to_pcm(levels, peak=0.9, fade=None, rate=44100, hp_hz=10.0):
    """Remove DC (1-pole high-pass), scale: full scale (60) maps to `peak` of 16 bit / ~ (use fixed scaling)."""
    a = math.exp(-2 * math.pi * hp_hz / rate)
    out = array.array('h')
    px = 0.0; py = 0.0
    scale = peak * 32767 / 30.0          # +-30 = full swing of four volume-15 channels about the mean
    for x in levels:
        y = a * (py + x - px)
        px = x; py = y
        v = int(round(y * scale))
        out.append(max(-32768, min(32767, v)))
    if fade:
        n0, n1 = fade               # fade-out from sample n0 to n1
        for i in range(n0, min(n1, len(out))):
            out[i] = int(out[i] * (1 - (i - n0) / (n1 - n0)))
        for i in range(n1, len(out)): out[i] = 0
    return out


def write_wav(path, pcm, rate):
    w = wave.open(path, 'wb')
    w.setnchannels(1); w.setsampwidth(2); w.setframerate(rate)
    w.writeframes(pcm.tobytes() if sys.byteorder == 'little' else bytes(pcm))
    w.close()


def render(events, end, clock=PAL_CLOCK, rate=44100, **kw):
    """events [(cycle, reg, value)] -> array('h') mono PCM."""
    p = Pokey(clock)
    p.run(sorted(events, key=lambda e: e[0]), end)
    return to_pcm(integrate(p.changes, end, clock, rate), rate=rate, **kw)


def resample_ffmpeg(src, dst, rate):
    subprocess.run(['ffmpeg', '-y', '-loglevel', 'error', '-i', src, '-ar', str(rate), '-ac', '1', dst], check=True)


def main():
    import argparse
    ap = argparse.ArgumentParser(description=__doc__.split('\n')[0])
    ap.add_argument('log'); ap.add_argument('wav')
    ap.add_argument('--clock', type=int, default=PAL_CLOCK)
    ap.add_argument('--rate', type=int, default=44100)
    ap.add_argument('--tail', type=float, default=0.5, help='seconds after the last event')
    ap.add_argument('--oversample', type=int, default=1, help='render at N x rate, then ffmpeg-resample')
    a = ap.parse_args()
    ev = []
    for l in open(a.log):
        f = l.split('#')[0].split()
        if len(f) >= 3:
            ev.append((int(f[0].replace('$', '0x'), 0), int(f[1].replace('$', '0x'), 0), int(f[2].replace('$', '0x'), 0)))
    end = max(e[0] for e in ev) + int(a.tail * a.clock)
    pcm = render(ev, end, a.clock, a.rate * a.oversample)
    if a.oversample > 1:
        tmp = a.wav + '.os.wav'; write_wav(tmp, pcm, a.rate * a.oversample)
        resample_ffmpeg(tmp, a.wav, a.rate)
    else:
        write_wav(a.wav, pcm, a.rate)


if __name__ == '__main__':
    main()
