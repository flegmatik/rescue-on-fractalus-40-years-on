"""arcs.py - the canopy's reflection arcs (user, 2026-11-20: analysis/cockpit-redesign/mock11.py variant "arcs"), the one
picture every phase stamps where the window struts used to be (genhr.py ph_pillars; alien2.py / shatter.py read the pixels).

The three dashed arcs of mock5.py arc() (width 1; strength a * sin(pi u) ** 0.7 rounded to thirds, 0 = no pixel), in view
coordinates (x 0..335, buffer line y 0..121, the flight view's lines):
  long arc upper left       (168, 128) r (160, 132)  196..246 deg  a 0.85  dash 14 / 4
  its fainter twin inside   (168, 128) r (150, 124)  202..236 deg  a 0.45  dash 6 / 5
  short arc upper right     (168, 128) r (160, 132)  300..322 deg  a 0.65  dash 10 / 4
The colour is GLINT blended over BASE (fixed: the palette cannot blend over the pixel below) at 1/3, 2/3, 1: three palette
entries (genhr.py FP_PAL..FP_PAL + 2, the same in palettes 1, 2 and 3).

Two groups = two boxes = two BCBs: L (both left arcs) and R (the right arc). A box is stored SHEARED: row r (view line y0 + r)
covers x = u0 - d * r .. u0 - d * r + w - 1, so the BCB's destination step is (picture step - d); the arcs follow the
diagonal and the boxes shrink from 84 x 80 + 42 x 31 (8,022 bytes) to 21 x 80 + 13 x 31 (2,083 bytes).
No game material: pure geometry.
"""
import math

W, FLINES = 336, 122
GLINT = (0xF4, 0xF8, 0xFF)
BASE = (0x58, 0x60, 0x6C)                   # the fixed colour under the glint (a typical sky, C1 prototype's choice)
ARCS = (                                    # (cx, cy, rx, ry, a0, a1, strength, dash, group)
    (168, 128, 160, 132, 196, 246, 0.85, (14, 4), 0),
    (168, 128, 150, 124, 202, 236, 0.45, (6, 5), 0),
    (168, 128, 160, 132, 300, 322, 0.65, (10, 4), 1),
)
NGROUP = 2


def _blend(over, under, a):
    return tuple(int(round(o * a + u * (1 - a))) for o, u in zip(over, under))


def rgb():
    """the three colours (strength 1/3, 2/3, 3/3)."""
    return [_blend(GLINT, BASE, s / 3) for s in (1, 2, 3)]


def pixels():
    """{(x, y): (level 1..3, group)} (mock5.py arc(): the first arc to reach a pixel keeps it)."""
    px = {}
    for cx, cy, rx, ry, a0, a1, a, dash, grp in ARCS:
        n = int(abs(a1 - a0) * max(rx, ry) * math.pi / 180) * 2
        for i in range(n + 1):
            u = i / n
            if int(u * n / 2) % sum(dash) >= dash[0]:
                continue
            t = math.radians(a0 + (a1 - a0) * u)
            f = math.sin(math.pi * u) ** 0.7
            x = int(round(cx + rx * math.cos(t)))
            y = int(round(cy + ry * math.sin(t)))
            if (x, y) in px or not (0 <= x < W and 0 <= y < FLINES):
                continue
            lv = round(a * f * 3)
            if lv:
                px[(x, y)] = (lv, grp)
    return px


PX = pixels()


def rows():
    """per view line y: the sorted x of its arc pixels (all groups)."""
    out = [[] for _ in range(FLINES)]
    for (x, y) in PX:
        out[y].append(x)
    return [sorted(r) for r in out]


def bbox(g):
    """group g's pixels' bounding box (x0, y0, x1, y1), inclusive."""
    q = [p for p, v in PX.items() if v[1] == g]
    return (min(x for x, _ in q), min(y for _, y in q), max(x for x, _ in q), max(y for _, y in q))


def box(g):
    """group g's sheared box: (y0, h, d, u0, w, data): data = h rows of w bytes, the levels 1..3 (0 = transparent); row r's byte c
    is the pixel (u0 + c - d * r, y0 + r). d (-3..3) minimises w * h (ties: the smaller |d|)."""
    q = [(p, v[0]) for p, v in PX.items() if v[1] == g]
    x0, y0, x1, y1 = bbox(g)
    h = y1 - y0 + 1
    best = None
    for d in sorted(range(-3, 4), key=abs):
        us = [x + d * (y - y0) for (x, y), _ in q]
        w = max(us) - min(us) + 1
        if best is None or w * h < best[0]:
            best = (w * h, d, w, min(us))
    _, d, w, u0 = best
    data = bytearray(w * h)
    for (x, y), lv in q:
        r = y - y0
        c = x - u0 + d * r
        assert 0 <= c < w and data[r * w + c] == 0
        data[r * w + c] = lv
    for r in range(h):                      # (every destination pixel stays inside the view's columns)
        assert 0 <= u0 - d * r and u0 - d * r + w <= W
    return y0, h, d, u0, w, bytes(data)


BOXES = [box(g) for g in range(NGROUP)]


if __name__ == "__main__":
    for g in range(NGROUP):
        y0, h, d, u0, w, _ = BOXES[g]
        print("group %d: %d pixels, bbox %s, sheared box y0 %d h %d d %d u0 %d w %d (%d bytes)"
              % (g, sum(1 for v in PX.values() if v[1] == g), bbox(g), y0, h, d, u0, w, w * h))
    print("colours", ["#%02x%02x%02x" % c for c in rgb()])
