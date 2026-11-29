"""
mock11.py - cockpit mockup v11 (2026-11-20): mock5 variant a WITHOUT the edge tint: no struts, only the canopy's reflection arcs
(mock5 arc(): the long dashed arc upper left, its fainter twin, the short arc upper right), optionally the glare spot (mock5 glare()).
In the game the marks would be drawn with the landscape, before the objects, so the pilot, aliens, saucers and shots pass in front;
the HUD stays on top. Cost measured by the C1 prototype ("reflections only"): ~2.3 KB blitter a frame, 6 palette entries.

Variants: arcs = the three arcs only; arcsglare = the arcs + the glare spot. Stand-in pilot / saucer from mock10 (simple shapes).
Run: python3 mock11.py [outdir] -> mock11-arcs.png / mock11-arcsglare.png (4x), mock11-compare.png (mock5-a | arcs + glare | arcs, 2x),
mock11-scroll.gif (arcs + glare, 3x). Needs ImageMagick (magick).
"""
import os
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import mock4 as m4                                          # noqa: E402
import mock5 as m5                                          # noqa: E402
import mock10 as m10                                        # noqa: E402
from mock4 import Canvas, save_ppm                          # noqa: E402


def arcs(cv):
    m5.arc(cv, 168, 128, 160, 132, 196, 246, 0.85, dash=(14, 4))
    m5.arc(cv, 168, 128, 150, 124, 202, 236, 0.45, dash=(6, 5))
    m5.arc(cv, 168, 128, 160, 132, 300, 322, 0.65, dash=(10, 4))


def frame(variant, off=0, pilot_s=1.0, pilot_xy=(150, 88), saucer_xy=(40, 52), **kw):
    cv = Canvas()
    m5.view(cv, off)
    arcs(cv)
    if variant == "arcsglare":
        m5.glare(cv)
    m10.saucer(cv, *saucer_xy)
    m10.pilot(cv, pilot_xy[0], pilot_xy[1], pilot_s)
    m4.hud(cv, spd=kw.get("thrust", 5))
    m4.dashboard(cv, **kw)
    return cv


def main():
    od = sys.argv[1] if len(sys.argv) > 1 else os.path.dirname(os.path.abspath(__file__))
    tmp, lab = [], []
    p5 = os.path.join(od, "mock11-m5.ppm")
    save_ppm(m5.frame("a"), p5)
    srcs = [(p5, "mock5-a: tint + arcs + glare")]
    for v, l in (("arcsglare", "no tint: arcs + glare"), ("arcs", "no tint: arcs only")):
        p = os.path.join(od, "mock11-%s.ppm" % v)
        save_ppm(frame(v), p)
        subprocess.run(["magick", p, "-scale", "400%", os.path.join(od, "mock11-%s.png" % v)], check=True)
        srcs.append((p, l))
    for i, (p, l) in enumerate(srcs):
        q = os.path.join(od, "mock11-l%d.png" % i)
        subprocess.run(["magick", p, "-scale", "200%", "-gravity", "north", "-background", "#101418", "-splice", "0x34",
                        "-fill", "#d0d8e2", "-pointsize", "22", "-annotate", "+0+4", l, q], check=True)
        lab.append(q)
        tmp.append(p)
    subprocess.run(["magick", "montage"] + lab + ["-tile", "3x", "-geometry", "+6+6", "-background", "#101418",
                    os.path.join(od, "mock11-compare.png")], check=True)
    frames = []
    for i in range(24):
        q = os.path.join(od, "mock11-s%02d.ppm" % i)
        t = i / 23.0
        save_ppm(frame("arcsglare", off=i * 6, pilot_s=0.6 + 0.9 * t, pilot_xy=(int(160 - 30 * t), int(80 + 14 * t)),
                       saucer_xy=(int(20 + 60 * t), int(60 - 30 * t))), q)
        frames.append(q)
    subprocess.run(["magick", "-delay", "8", "-loop", "0"] + frames + ["-scale", "300%",
                    os.path.join(od, "mock11-scroll.gif")], check=True)
    for q in tmp + lab + frames:
        os.remove(q)


if __name__ == "__main__":
    main()
