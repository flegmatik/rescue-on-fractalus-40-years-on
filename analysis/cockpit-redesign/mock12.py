"""
mock12.py - mockup (2026-11-20): the DCR-8 recorder's tally in the top-left corner of the view at the start of a game, from the
user's manual "Rescue on Fractalus! - Forty Years On" (USB docs: "DCR-8 Digital Combat Recorder ... sending every second of your
flight home in full 8-bit color ... all live on the Home Front Network").  A red recording circle with "DCR" beside it, "LIVE" under it
blinking (~0.5 s), in small fonts, part of the canopy HUD (drawn with the HUD, on top).  The base is the current flight look
(mock11 "arcs": no struts, the three dashed arcs).  The top-left corner is clear of the long arc (it starts at x ~14, y 7..92).

Variants: small = all in the 3x5 font (dot 7 px); medium = "DCR" in the 6x7 title font (dot 9 px), "LIVE" in 3x5.
Run: python3 mock12.py [outdir] -> mock12-small.png / mock12-medium.png (4x), mock12-compare.png (2x, plus a 6x crop of the corner),
mock12-blink.gif (medium, LIVE blinking, 3x). Needs ImageMagick (magick).
"""
import os
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import mock4 as m4                                          # noqa: E402
import mock4_title as T                                     # noqa: E402
import mock5 as m5                                          # noqa: E402
import mock11 as m11                                        # noqa: E402
from mock4 import Canvas, hexc, save_ppm                    # noqa: E402

RED, RED_HI, RED_DIM = hexc("#e8302a"), hexc("#ff8a7a"), hexc("#5a1410")
LABEL = hexc("#f2e6d8")


def dot(cv, x0, y0, d, c, hi):
    r = (d - 1) / 2.0
    for y in range(d):
        for x in range(d):
            if (x - r) ** 2 + (y - r) ** 2 <= (r + 0.35) ** 2:
                cv.set(x0 + x, y0 + y, c)
    cv.set(x0 + int(r) - 1, y0 + int(r) - 1, hi)          # a small highlight: reads as a lamp
    if d >= 9:
        cv.set(x0 + int(r) - 2, y0 + int(r) - 1, hi)


def tally(cv, variant, live_on):
    if variant == "small":
        dot(cv, 6, 5, 7, RED, RED_HI)
        cv.stext("DCR", 16, 6, LABEL)
        if live_on:
            cv.stext("LIVE", 6, 15, RED)
    else:
        dot(cv, 6, 5, 9, RED, RED_HI)
        T.bt(cv, "DCR", 19, 6, LABEL)
        if live_on:
            cv.stext("LIVE", 7, 18, RED)


def frame(variant, live_on=True, off=0):
    cv = Canvas()
    m5.view(cv, off)
    m11.arcs(cv)
    m4.hud(cv, spd=5)
    tally(cv, variant, live_on)
    m4.dashboard(cv, msg="MANUAL")
    return cv


def main():
    od = sys.argv[1] if len(sys.argv) > 1 else os.path.dirname(os.path.abspath(__file__))
    tmp, lab = [], []
    for v, l in (("small", "small: all 3x5"), ("medium", "medium: DCR 6x7, LIVE 3x5")):
        p = os.path.join(od, "mock12-%s.ppm" % v)
        save_ppm(frame(v), p)
        subprocess.run(["magick", p, "-scale", "400%", os.path.join(od, "mock12-%s.png" % v)], check=True)
        q = os.path.join(od, "mock12-l%s.png" % v)
        subprocess.run(["magick", p, "-scale", "200%", "-gravity", "north", "-background", "#101418", "-splice", "0x34",
                        "-fill", "#d0d8e2", "-pointsize", "22", "-annotate", "+0+4", l, q], check=True)
        c = os.path.join(od, "mock12-c%s.png" % v)            # the corner, 6x
        subprocess.run(["magick", p, "-crop", "60x32+0+0", "+repage", "-scale", "600%", c], check=True)
        tmp += [p, q, c]
        lab += [q, c]
    subprocess.run(["magick", "montage"] + lab + ["-tile", "2x", "-geometry", "+6+6", "-background", "#101418",
                    os.path.join(od, "mock12-compare.png")], check=True)
    frames = []
    for i in range(8):
        q = os.path.join(od, "mock12-b%02d.ppm" % i)
        save_ppm(frame("medium", live_on=(i % 2 == 0), off=i * 3), q)
        frames.append(q)
    subprocess.run(["magick", "-delay", "50", "-loop", "0"] + frames + ["-scale", "300%",
                    os.path.join(od, "mock12-blink.gif")], check=True)
    for q in tmp + frames:
        os.remove(q)


if __name__ == "__main__":
    main()
