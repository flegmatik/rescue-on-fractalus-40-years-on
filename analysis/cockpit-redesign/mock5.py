"""
mock5.py - cockpit mockup v5 (2026-11-19): mock4's cockpit without the window struts, with a one-piece
canopy whose curvature shows (the Valkyrie's low, frameless glass blending into the nose, manual p. 12-13).

Cues that the glass is curved (all fixed to the cockpit; the landscape moves behind them):
- edge tint: the glass gets thicker / more reflective towards its edges -> 3 steps of a cool blue-grey
  over the view, on an ellipse centred low in the view (3 tinted palette copies in VBXE terms);
- reflections: thin dashed highlight arcs that follow the canopy's curve (upper left long, upper right short),
  and a soft glare spot near the top;
- sills (variant b, c): the glass's lower edge curving away into the fuselage at both sides;
- refraction (variant c): the landscape bends slightly upward near the side edges.

Variants: a = tint + reflections, b = a + sills, c = b + refraction.
Run: python3 mock5.py [outdir] -> mock5-a.png / -b.png / -c.png (4x), mock5-compare.png (current mock4 | a | b | c,
2x), mock5-scroll.gif (variant b, the landscape scrolls behind the glass, 3x). Needs ImageMagick (magick).
"""
import math
import os
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import mock4 as m4                                          # noqa: E402
from mock4 import W, VIEW_H, Canvas, grad, blend, hexc, save_ppm   # noqa: E402

TINT = hexc("#24344c")                  # the glass's edge colour (cool blue-grey)
TINT_STEPS = (0.22, 0.38, 0.52)          # 3 steps = 3 tinted palette copies
GLINT = hexc("#f4f8ff")
CX, CY, RX, RY = 168, 118, 196, 150     # the tint ellipse (centre low in the view)


def view(cv, off=0, refract=False):
    """mock4's fake landscape, scrolled by off pixels; refract: columns near the side edges lifted (curved glass)."""
    for y in range(162):
        t = min(1.0, y / 130.0)
        cv.hline(0, W - 1, y, grad(m4.SKY_STOPS, int(t * 15) / 15.0))

    def ridge(x, base, amp, ph):
        return (base - amp * (0.55 * math.sin(x / 23.0 + ph) + 0.3 * math.sin(x / 9.0 + 2 * ph)
                              + 0.15 * math.sin(x / 4.3 + ph)))

    def lift(x):
        if not refract:
            return 0
        e = max(0.0, (abs(x + 0.5 - W / 2) - 110) / (W / 2 - 110))     # 0 inside, 1 at the edge
        return int(round(10 * e * e))
    for x in range(W):
        xs = x + off
        top = int(ridge(xs, 92, 16, 0.4)) - lift(x)
        for y in range(top, 162):
            cv.set(x, y, grad(m4.FAR_STOPS, int(min(1, (y - top) / 40) * 5) / 5))
    for x in range(W):
        xs = x + off
        top = int(ridge(xs, 128, 22, 2.1) - 18 * math.exp(-((xs % 420 - 300) / 30.0) ** 2)) - lift(x)
        for y in range(top, 162):
            cv.set(x, y, grad(m4.NEAR_STOPS, int(min(1, (y - top) / 40) * 5) / 5))


def tint(cv):
    """3 steps of the edge colour on the ellipse; a 2x2 ordered dither softens each step boundary."""
    bayer = ((0.0, 0.5), (0.75, 0.25))
    for y in range(VIEW_H + 40):
        for x in range(W):
            r = math.hypot((x + 0.5 - CX) / RX, (y + 0.5 - CY) / RY)
            s = (r - 0.58) / 0.11 + bayer[y & 1][x & 1] - 0.5           # 0 .. 3 across the outer band
            k = min(3, max(0, int(s)))
            if k:
                cv.set(x, y, blend(TINT, cv.get(x, y), TINT_STEPS[k - 1]))


def arc(cv, cx, cy, rx, ry, a0, a1, a, dash=(9, 3), width=1):
    """a dashed highlight along an ellipse arc (degrees, 0 = right, 90 = down), strength a fading at both ends."""
    n = int(abs(a1 - a0) * max(rx, ry) * math.pi / 180) * 2
    seen = set()
    for i in range(n + 1):
        u = i / n
        if int(u * n / 2) % sum(dash) >= dash[0]:
            continue
        t = math.radians(a0 + (a1 - a0) * u)
        f = math.sin(math.pi * u) ** 0.7                                 # fade in / out
        for w in range(width):
            x = int(round(cx + (rx - w) * math.cos(t)))
            y = int(round(cy + (ry - w) * math.sin(t)))
            if (x, y) in seen or not (0 <= x < W and 0 <= y < VIEW_H):
                continue
            seen.add((x, y))
            k = a * f * (1.0 if w == 0 else 0.5)
            cv.set(x, y, blend(GLINT, cv.get(x, y), round(k * 3) / 3))   # 3 strengths = 3 palette copies


def glare(cv):
    """a soft, flattened glare spot near the top left, where the canopy faces the sky most."""
    gx, gy = 112, 10
    for y in range(0, 26):
        for x in range(60, 170):
            d = math.hypot((x - gx) / 52.0, (y - gy) / 11.0)
            if d < 1:
                a = 0.22 * (1 - d) ** 1.5
                if a >= 0.04 and (x + y) % 2 == 0:                       # checker: reads as a sheen, not a blob
                    cv.set(x, y, blend(GLINT, cv.get(x, y), round(a * 3 / 0.22) / 3 * 0.22))


def sills(cv):
    """the glass's lower edge at both sides: a thin metal rail falling towards the nose (perspective), the fuselage
    side below it in the dashboard wing's colours; the glass's edge just above the rail catches a light line."""
    lit, rail, dark = hexc("#9aa6b6"), hexc("#5a6676"), hexc("#20262e")
    for side in (0, 1):
        for x in range(0, 40):
            y = int(round(100 + 22 * (x / 40.0) ** 1.4))                # row 100 at the edge -> 122 at x 40
            xx = x if side == 0 else W - 1 - x
            cv.set(xx, y - 1, blend(lit, cv.get(xx, y - 1), 0.5))       # the glass edge's glint
            cv.set(xx, y, lit)
            cv.set(xx, y + 1, rail)
            cv.set(xx, y + 2, dark)
            for y2 in range(y + 3, VIEW_H):                                # the fuselage side, shaded downwards
                t = (y2 - y - 3) / 22.0
                cv.set(xx, y2, m4.lerp(hexc("#3e4754"), hexc("#2c333d"), min(1.0, t)))


def reflections(cv):
    arc(cv, 168, 128, 160, 132, 196, 246, 0.85, dash=(14, 4))            # long arc, upper left
    arc(cv, 168, 128, 150, 124, 202, 236, 0.45, dash=(6, 5))             # its fainter twin inside
    arc(cv, 168, 128, 160, 132, 300, 322, 0.65, dash=(10, 4))            # short arc, upper right
    glare(cv)


def frame(variant="b", off=0, **kw):
    cv = Canvas()
    view(cv, off, refract=(variant == "c"))
    tint(cv)
    if variant in ("b", "c"):
        sills(cv)
    reflections(cv)
    m4.hud(cv, spd=kw.get("thrust", 5))
    m4.dashboard(cv, **kw)
    return cv


def main():
    od = sys.argv[1] if len(sys.argv) > 1 else os.path.dirname(os.path.abspath(__file__))
    tmp = []
    for v in "abc":
        p = os.path.join(od, "mock5-%s.ppm" % v)
        save_ppm(frame(v), p)
        tmp.append(p)
        subprocess.run(["magick", p, "-scale", "400%", os.path.join(od, "mock5-%s.png" % v)], check=True)
    p0 = os.path.join(od, "mock5-cur.ppm")
    save_ppm(m4.frame(), p0)
    labels = ["now (struts)", "a: tint + reflections", "b: a + sills", "c: b + refraction"]
    lab = []
    for i, (p, l) in enumerate(zip([p0] + tmp, labels)):
        q = os.path.join(od, "mock5-l%d.png" % i)
        subprocess.run(["magick", p, "-scale", "200%", "-gravity", "north", "-background", "#101418",
                        "-splice", "0x34", "-fill", "#d0d8e2", "-pointsize", "22", "-annotate", "+0+4", l, q],
                       check=True)
        lab.append(q)
    subprocess.run(["magick", "montage"] + lab + ["-tile", "2x", "-geometry", "+6+6", "-background", "#101418",
                    os.path.join(od, "mock5-compare.png")], check=True)
    tmp += lab
    frames = []
    for i in range(24):
        p = os.path.join(od, "mock5-s%02d.ppm" % i)
        save_ppm(frame("b", off=i * 6), p)
        frames.append(p)
    subprocess.run(["magick", "-delay", "8", "-loop", "0"] + frames + ["-scale", "300%",
                    os.path.join(od, "mock5-scroll.gif")], check=True)
    for p in tmp + frames + [p0]:
        os.remove(p)


if __name__ == "__main__":
    main()
