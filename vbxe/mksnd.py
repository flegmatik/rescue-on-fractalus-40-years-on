"""
mksnd.py OUT.pcm OUT.inc - the game's creature sounds (cvx.s, the CPU-fed Covox driver).

The audio of two alien-redesign clips (the growl: angry_alien_right_strike_loop_faster, 1.49 s; the scream:
shocked_alien_blasted_away_faster, 1.51 s) through the SAME processing as the standalone player's Covox clips
(player/sndproc.py alien_sound: 40 Hz high-pass, the growl +9 dB low shelf below 300 Hz, compressor, tanh soft limiter to 30% RMS),
mono, RATE Hz, 8-bit SIGNED.  RATE is the in-game Covox clock: one sample per VCOUNT step (every 2nd scan line = 156 per PAL frame
x 50 = 7800 Hz; NTSC 131 x 60 = 7860, 0.8% fast).  The driver turns a sample into the Covox byte through a 256-entry table (the
settings block's COVOX VOL), so the file holds signed values.

Layout (cvx.s .incbin's the file; offsets are from its start): growl, scream, then the two punch growls (separate copies of two
bursts of the growl, cut at zero crossings and faded over FADE samples at both ends: no click when a short growl lands on a bang).
OUT.inc: the sound ids and the table cvxtab (offset word, length word).
Needs ffmpeg.
"""
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "player"))
from sndproc import alien_sound          # noqa: E402  (shared with player/mkplayer.py)

RATE = 7800
SRC = os.path.join(HERE, "..", "analysis", "alien-redesign", "src")
GROWL = "angry_alien_right_strike_loop_faster_320x240.mp4"
SCREAM = "shocked_alien_blasted_away_faster.mp4"
# the video's two punches land at 0.40 s and 1.32 s; the bursts of the growl around them (RMS envelope): 0.25-0.50 s and 1.20-1.45 s
PUNCH_T = [(0.25, 0.50), (1.20, 1.45)]
FADE = 40                                 # samples (5 ms)


def snap(s, i, up):
    """the nearest near-zero sample around i (+-150 samples)"""
    for d in range(0, 150):
        for j in ((i + d, i - d) if up else (i - d, i + d)):
            if 0 < j < len(s) - 1 and abs(s[j]) <= 6:
                return j
    return i


growl, gi = alien_sound(os.path.join(SRC, GROWL), True, RATE)
scream, si = alien_sound(os.path.join(SRC, SCREAM), False, RATE)
snds = [("GROWL", list(growl)), ("SCREAM", list(scream))]
for k, (t0, t1) in enumerate(PUNCH_T):
    a, b = snap(growl, int(t0 * RATE), True), snap(growl, int(t1 * RATE), False)
    w = list(growl[a:b])
    for i in range(min(FADE, len(w) // 2)):
        w[i] = int(round(w[i] * i / FADE))
        w[len(w) - 1 - i] = int(round(w[len(w) - 1 - i] * i / FADE))
    snds.append(("PUNCH%d" % k, w))
order = ["GROWL", "PUNCH0", "PUNCH1", "SCREAM"]          # id order (pilot.s SND_*)
pcm = bytearray()
offs = {}
for n, d in snds:
    offs[n] = (len(pcm), len(d))
    pcm += bytes(v & 255 for v in d)
inc = ["CVX_RATE = %d" % RATE, "CVX_PCM_LEN = %d" % len(pcm)]
for i, n in enumerate(order):
    inc.append("CVX_%s = %d" % (n, i))
inc.append("; the sound table: offset in the pcm (word), length in samples (word)")
inc.append("cvxtab:")
for n in order:
    o, l = offs[n]
    inc.append("        .word %d, %d        ; %s %.3f s" % (o, l, n, l / float(RATE)))
    print("%-7s offset %5d length %5d (%.3f s)" % (n, o, l, l / float(RATE)))
print("growl rms %.3f peak %.3f, scream rms %.3f peak %.3f; pcm %d bytes" % (gi["rms"], gi["peak"], si["rms"], si["peak"], len(pcm)))
open(sys.argv[1], "wb").write(pcm)
open(sys.argv[2], "w").write("\n".join(inc) + "\n")
