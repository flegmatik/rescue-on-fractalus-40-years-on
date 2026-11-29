"""
mock10.py - cockpit mockup v10 (2026-11-20): the canopy reworked as a ROUNDED bubble without struts and without anything that
could hide the incoming pilot or other objects.

The cue is only the line where the forward glass bends into the side glass: a rounded-rectangle ("squircle") outline
|x - CX|^N / A^N + |y - CY|^N / B^N = 1 whose top lies above the view, so inside the 336 x 122 view it shows as the two side bends
rising and rounding off into the top corners. No frame fill, no struts, no tint over the middle of the view. In the game these marks
would be drawn with the landscape (before the objects), so the pilot, aliens, saucers and shots always pass in front of them; the HUD
(score, tape, ladders) is drawn on top as today.

Variants:
  none    - the bend line only: a 1-px dark edge (outer) with a 1-px glint (inner), no shading at all;
  minimal - the same plus a very faint 50 % checker darkening of the glass OUTSIDE the bend (the side / corner glass), one step.
The frames show a stand-in pilot figure running in and a saucer, both in front of the marks (simple shapes, not game art).
Run: python3 mock10.py [outdir] -> mock10-none.png / mock10-minimal.png (4x), mock10-compare.png (2x: none | minimal),
mock10-scroll.gif (minimal, the landscape scrolls, the pilot runs in, 3x). Needs ImageMagick (magick).
"""
import os
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import mock4 as m4                                          # noqa: E402
import mock5 as m5                                          # noqa: E402
from mock4 import W, VIEW_H, Canvas, blend, hexc, save_ppm  # noqa: E402

CX, CY, A, B, N = 167.5, 150.0, 163.0, 160.0, 4.0           # the squircle: top at y = -10 (above the view)
EDGE, EDGE_A = hexc("#1a2230"), 0.45                        # the dark bend line
GLINT, GLINT_A = hexc("#f4f8ff"), 0.22                      # its glint, inside
SHADE, SHADE_A = hexc("#1a2230"), 0.16                      # minimal: the side glass, 50 % checker


def inside(x, y):
    return (abs(x + 0.5 - CX) / A) ** N + (abs(y + 0.5 - CY) / B) ** N <= 1.0


def canopy(cv, shade):
    for y in range(VIEW_H):
        for x in range(W):
            if inside(x, y):
                continue
            if shade and (x + y) % 2 == 0:
                cv.set(x, y, blend(SHADE, cv.get(x, y), SHADE_A))
    for y in range(VIEW_H):                                 # the bend: outside pixels that touch the inside (4-neighbour)
        for x in range(W):
            if inside(x, y):
                if any(0 <= xx < W and 0 <= yy < VIEW_H and not inside(xx, yy)
                       for xx, yy in ((x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1))):
                    cv.set(x, y, blend(GLINT, cv.get(x, y), GLINT_A))
            elif any(0 <= xx < W and 0 <= yy < VIEW_H and inside(xx, yy)
                     for xx, yy in ((x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1))):
                cv.set(x, y, blend(EDGE, cv.get(x, y), EDGE_A))


def pilot(cv, x0, y0, s=1.0):
    """a stand-in pilot running in: white helmet, orange suit (simple shapes)."""
    suit, helm, visor, dark = hexc("#e07a2a"), hexc("#f0f0f0"), hexc("#203048"), hexc("#5a2a10")
    def r(x, y, w, h, c):
        for yy in range(int(y0 + y * s), int(y0 + (y + h) * s)):
            for xx in range(int(x0 + x * s), int(x0 + (x + w) * s)):
                cv.set(xx, yy, c)
    r(2, 0, 6, 5, helm); r(3, 2, 4, 2, visor)
    r(1, 5, 8, 8, suit); r(0, 6, 1, 5, suit); r(9, 6, 1, 5, suit)
    r(1, 13, 3, 7, suit); r(6, 13, 3, 7, suit); r(1, 19, 3, 1, dark); r(6, 19, 3, 1, dark)


def saucer(cv, x0, y0):
    body, dome, rim = hexc("#9aa4b0"), hexc("#c8e0f0"), hexc("#4a525c")
    for y in range(-4, 5):
        for x in range(-14, 15):
            if (x / 14.0) ** 2 + (y / 4.0) ** 2 <= 1:
                cv.set(x0 + x, y0 + y, rim if y >= 2 else body)
    for y in range(-8, -2):
        for x in range(-6, 7):
            if (x / 6.0) ** 2 + ((y + 3) / 5.0) ** 2 <= 1:
                cv.set(x0 + x, y0 + y, dome)


def frame(variant, off=0, pilot_s=1.0, pilot_xy=(150, 88), saucer_xy=(26, 30), **kw):
    cv = Canvas()
    m5.view(cv, off)
    canopy(cv, variant == "minimal")
    saucer(cv, *saucer_xy)
    pilot(cv, pilot_xy[0], pilot_xy[1], pilot_s)
    m4.hud(cv, spd=kw.get("thrust", 5))
    m4.dashboard(cv, **kw)
    return cv


def main():
    od = sys.argv[1] if len(sys.argv) > 1 else os.path.dirname(os.path.abspath(__file__))
    tmp, lab = [], []
    for v, l in (("none", "none: the bend line only"), ("minimal", "minimal: + faint side shading")):
        p = os.path.join(od, "mock10-%s.ppm" % v)
        save_ppm(frame(v), p)
        subprocess.run(["magick", p, "-scale", "400%", os.path.join(od, "mock10-%s.png" % v)], check=True)
        q = os.path.join(od, "mock10-l%s.png" % v)
        subprocess.run(["magick", p, "-scale", "200%", "-gravity", "north", "-background", "#101418", "-splice", "0x34",
                        "-fill", "#d0d8e2", "-pointsize", "22", "-annotate", "+0+4", l, q], check=True)
        tmp += [p, q]
        lab.append(q)
    subprocess.run(["magick", "montage"] + lab + ["-tile", "2x", "-geometry", "+6+6", "-background", "#101418",
                    os.path.join(od, "mock10-compare.png")], check=True)
    frames = []
    for i in range(24):                                     # the landscape scrolls, the pilot runs in, a saucer crosses the corner
        q = os.path.join(od, "mock10-s%02d.ppm" % i)
        t = i / 23.0
        save_ppm(frame("minimal", off=i * 6, pilot_s=0.6 + 0.9 * t, pilot_xy=(int(160 - 30 * t), int(80 + 14 * t)),
                       saucer_xy=(int(6 + 60 * t), int(40 - 14 * t))), q)
        frames.append(q)
    subprocess.run(["magick", "-delay", "8", "-loop", "0"] + frames + ["-scale", "300%",
                    os.path.join(od, "mock10-scroll.gif")], check=True)
    for q in tmp + frames:
        os.remove(q)


if __name__ == "__main__":
    main()
