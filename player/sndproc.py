"""sndproc.py - the creature-sound processing shared by the standalone player (mkplayer.py) and the game (vbxe/mksnd.py).

alien_sound(path, boost_low, rate): the audio track of an alien clip -> mono, `rate` Hz, 8-bit signed: high-passed at 40 Hz, an
optional low shelf (+9 dB below 300 Hz: the growl's lows, a 7.8 kHz Covox has no highs to spare), a peak compressor, then a tanh
soft limiter that drives the RMS to 30% of full scale (peak < 1).  Needs ffmpeg.  (Moved out of mkplayer.py 2026-11-16, unchanged.)
"""
import math
import struct
import subprocess


def biquad_lowshelf(x, fs, f0, gain_db, S=1.0):
    A = 10 ** (gain_db / 40.0)
    w0 = 2 * math.pi * f0 / fs
    cw, sw = math.cos(w0), math.sin(w0)
    alpha = sw / 2 * math.sqrt((A + 1 / A) * (1 / S - 1) + 2)
    b0 = A * ((A + 1) - (A - 1) * cw + 2 * math.sqrt(A) * alpha)
    b1 = 2 * A * ((A - 1) - (A + 1) * cw)
    b2 = A * ((A + 1) - (A - 1) * cw - 2 * math.sqrt(A) * alpha)
    a0 = (A + 1) + (A - 1) * cw + 2 * math.sqrt(A) * alpha
    a1 = -2 * ((A - 1) + (A + 1) * cw)
    a2 = (A + 1) + (A - 1) * cw - 2 * math.sqrt(A) * alpha
    b0, b1, b2, a1, a2 = b0 / a0, b1 / a0, b2 / a0, a1 / a0, a2 / a0
    y = []
    x1 = x2 = y1 = y2 = 0.0
    for v in x:
        o = b0 * v + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
        x2, x1 = x1, v
        y2, y1 = y1, o
        y.append(o)
    return y


def highpass(x, fs, f0):
    a = math.exp(-2 * math.pi * f0 / fs)
    y = []
    px = py = 0.0
    for v in x:
        o = a * (py + v - px)
        px, py = v, o
        y.append(o)
    return y


def compress(x, fs, thr_db=-26.0, ratio=4.0, attack_ms=3.0, release_ms=90.0):
    """feed-forward peak compressor (log domain); returns the compressed signal"""
    ca = math.exp(-1.0 / (fs * attack_ms / 1000.0))
    cr = math.exp(-1.0 / (fs * release_ms / 1000.0))
    env = 0.0
    out = []
    for v in x:
        a = abs(v)
        env = ca * env + (1 - ca) * a if a > env else cr * env + (1 - cr) * a
        db = 20 * math.log10(max(env, 1e-6))
        g = 0.0 if db <= thr_db else -(db - thr_db) * (1 - 1 / ratio)
        out.append(v * 10 ** (g / 20.0))
    return out


def alien_sound(path, boost_low, rate):
    """the creature sound of a clip: mono, `rate` Hz, 8-bit signed; compressed and soft-limited to ~30% RMS"""
    raw = subprocess.run(['ffmpeg', '-v', 'error', '-i', path, '-vn', '-ac', '1', '-ar', str(int(rate)), '-f', 's16le', '-'],
                         check=True, stdout=subprocess.PIPE).stdout
    n = len(raw) // 2
    x = [v / 32768.0 for v in struct.unpack('<%dh' % n, raw)]
    x = highpass(x, rate, 40.0)
    if boost_low:
        x = biquad_lowshelf(x, rate, 300.0, 9.0)          # boost the growl's lows (the 7.8 kHz Covox has no highs to spare)
    x = compress(x, rate)
    rms0 = math.sqrt(sum(v * v for v in x) / n)
    # soft limiter y = tanh(k x): find k so that the RMS is 30% of full scale (peak < 1)
    lo, hi = 0.1, 400.0
    for _ in range(60):
        k = math.sqrt(lo * hi)
        y = [math.tanh(k * v) for v in x]
        rms = math.sqrt(sum(v * v for v in y) / n)
        if rms < 0.30:
            lo = k
        else:
            hi = k
    y = [math.tanh(k * v) for v in x]
    rms = math.sqrt(sum(v * v for v in y) / n)
    pk = max(abs(v) for v in y)
    data = [max(-127, min(127, int(round(v * 127.0)))) for v in y]
    return data, dict(rms=rms, peak=pk, k=k, n=n)
