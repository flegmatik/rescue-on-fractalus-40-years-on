"""
mshipfar.py - the docking's whole-station pictures (ST1, 2026-11-23): the approved v11 mockup's own SPACE STATION rendering
(analysis/mothership/mock_mothership.py v11, mothership-notes.md), ported here so the build does not depend on the analysis tree:
the side view drawn once into a master raster at 8 units a pixel (the mock's LO master), each step scaled by s around the vanishing
point (area average through a summed-area table, snapped to the station palette = pre-scaled pixel art), the running lights, the
chevrons and the steady pink dot in screen space. (v10's carrier, M2, was this file's previous content.)

Shape, proportions and parts come from the user's own drawing (via the mock's constants: PANELS, GREEBLES, CAPSULES, ANTENNAS,
the drum's bands; nothing of the drawing itself is used or stored here).

Used by mship.py:
  far_view(k)        steps 2..9: 162 rows x 336 RGB tuples (black = (0, 0, 0)), the mock's picture exactly
  side_view(k, oy)   the hybrid steps (10..): the same rendering around (168, oy) without the screen-space mouth decorations (the
                     tube, chevrons, guide lights); mship.py takes only the columns outside the hangar drum from it
"""
import math
from array import array

W, VH = 336, 162
VPX, VPY = 168.0, 81.5                       # the mock's vanishing point (pixel edges)
MW, MH = 168.0, 43.0                         # the docking mouth's half size in units
T0 = 43.0 / 82.5
S_TUBE = 1.0 / T0
R = 1.327
NSTEP = 24
S = [0.0, 0.0] + [S_TUBE / R ** (NSTEP - k) for k in range(2, NSTEP)]


def hexc(s):
    s = s.lstrip("#")
    return tuple(int(s[i:i + 2], 16) for i in (0, 2, 4))


PAL = {
    "K": "#000000",
    "H0": "#161b22", "H1": "#232a34", "H2": "#323b48", "H3": "#465262", "H4": "#5e6b7c", "H5": "#7c8a9c",
    "H6": "#a6b2c0", "H7": "#d6dee8",
    "AMB": "#ffb030", "AMBD": "#6a4416",
    "WHT": "#f4f8ff", "RED": "#ff3a28", "GRN": "#46ff6a",
    "P0": "#4a1638", "P1": "#9a4078", "P2": "#f6d7f6",
    "WIN": "#ffd890",
    "YEL": "#e8c030", "BLK": "#1a1a14",
    "S0": "#363d48", "S1": "#464e5a", "S2": "#56606c", "S3": "#68727e", "S4": "#7a8490", "S5": "#8e98a4", "S6": "#a6b0bc",
    "SB1": "#26344c", "SB2": "#3c5274",
}
PAL = {k: hexc(v) for k, v in PAL.items()}
# what averaged pixels may snap to: the mock's v11 QPAL (no lights, no WIN: the lit windows only show unsnapped, never in a step)
QPAL = [PAL[k] for k in ("K", "H0", "H1", "H2", "H3", "H4", "H5", "H6", "H7", "S0", "S1", "S2", "S3", "S4", "S5", "S6",
                         "SB1", "SB2", "YEL", "BLK", "AMBD", "P0", "P1", "P2")]

# ---------------------------------------------------------------- the station's geometry (the mock's, units; the docking mouth = 0, 0)
U = 35.0                                     # units per pixel of the user's drawing
PCX, PCY = 158.25, 118.0                     # the hangar drum's centre / the station's axis in the drawing
NCH = 50                                     # tubes a column (7.2 deg pitch); 2 columns = 100
COL_DX = (-298, 298)                         # the two columns of mouths, from the drum's centre
COL_A0 = (0.5, 0.0)                          # their angular offset in pitches: the left column staggered by half a pitch
DOCK_C = 1                                   # the docking mouth: the right column's mouth on the axis
DRUM_C = -COL_DX[DOCK_C]                     # the drum's centre in units


def PX(px):
    return (px - PCX) * U + DRUM_C


def PY(py):
    return (py - PCY) * U


DRUM_HL = 50.75 * U                          # the drum: x 107.5..209, y 60.5..175.5 in the drawing
DRUM_R = 57.5 * U
RIM_IN = 34.25 * U                           # the outer rim bands, the middle bands, the recessed band with the columns
REC = 17.0 * U
SX0, SX1, SY0, SY1 = int(PX(3)) - 200, int(PX(314)) + 200, int(PY(53)) - 200, int(PY(183)) + 200
SHIPW = PX(314) - PX(3)
TRANSP = (1, 2, 3)
CHEV_X = (-280, -240)
GUIDE_X = list(range(-182, 183, 28))
GUIDE_Y = (-63, 63)


class Master:
    def __init__(self, x0, y0, x1, y1, k):
        self.x0, self.y0, self.k = x0, y0, k
        self.w, self.h = int(math.ceil((x1 - x0) / float(k))), int(math.ceil((y1 - y0) / float(k)))
        self.buf = bytearray(self.w * self.h * 3)


class _CV:
    pass


CV = _CV()


def use_canvas(buf, x0, y0, w, h, k=1):
    CV.buf, CV.x0, CV.y0, CV.w, CV.h, CV.k = buf, x0, y0, w, h, k


def use_master(m):
    use_canvas(m.buf, m.x0, m.y0, m.w, m.h, m.k)


def span(y, xa, xb, c):
    k = CV.k
    py = int(math.floor((y - CV.y0) / float(k)))
    if not 0 <= py < CV.h:
        return
    a = max(0, int(math.floor((xa - CV.x0) / float(k))))
    b = min(CV.w, int(math.floor((xb - CV.x0) / float(k))))
    if b <= a:
        if k > 1 and xb - xa >= 1 and 0 <= a < CV.w:
            b = a + 1
        else:
            return
    o = (py * CV.w + a) * 3
    CV.buf[o:o + (b - a) * 3] = bytes(c) * (b - a)


def _rows(y0, y1):
    k = CV.k
    if k == 1:
        return range(int(y0), int(y1))
    p0 = int(math.floor((y0 - CV.y0) / float(k)))
    p1 = int(math.floor((y1 - 1 - CV.y0) / float(k)))
    out = []
    for p in range(max(0, p0), min(CV.h - 1, p1) + 1):
        out.append(int(max(y0, min(y1 - 1, CV.y0 + p * k + k // 2))))
    return out


def rect(x0, y0, x1, y1, c):
    for y in _rows(y0, y1):
        cc = c(y) if callable(c) else c
        span(y, x0, x1, cc)


def poly(pts, c):
    ys = [p[1] for p in pts]
    n = len(pts)
    for y in _rows(int(min(ys)), int(max(ys)) + 1):
        yc = y + 0.5
        xs = []
        for i in range(n):
            (xa, ya), (xb, yb) = pts[i], pts[(i + 1) % n]
            if (ya <= yc < yb) or (yb <= yc < ya):
                xs.append(xa + (yc - ya) * (xb - xa) / (yb - ya))
        xs.sort()
        cc = c(y) if callable(c) else c
        for a, b in zip(xs[::2], xs[1::2]):
            span(y, a, b, cc)


def bands(top, bot, cols):
    def f(y):
        t = min(0.999, max(0.0, (y - top) / float(bot - top)))
        return PAL[cols[int(t * len(cols))]]
    return f


def chevron(cx, d, cy=0):
    p = [(-24, -40), (-8, -40), (22, 0), (-8, 40), (-24, 40), (6, 0)]
    return [(cx + d * x, cy + y) for x, y in p]


def plate(x0, y0, x1, y1, tone, cols):
    rect(x0, y0, x1, y1, PAL[cols[0]])
    rect(x0 + 2, y0 + 2, x1 - 2, y1 - 2, PAL[cols[min(len(cols) - 1, tone + 1)]])
    rect(x0 + 5, y0 + 5, x1 - 2, y1 - 2, PAL[cols[max(1, tone - 1)]])
    rect(x0 + 5, y0 + 5, x1 - 5, y1 - 5, PAL[cols[tone]])
    rect(x0 + 5, y0 + 5 + int((y1 - y0 - 10) * 0.7), x1 - 5, y1 - 5, PAL[cols[max(1, tone - 1)]])
    if x1 - x0 > 40 and y1 - y0 > 30:
        for rx, ry in ((x0 + 10, y0 + 9), (x1 - 14, y0 + 9), (x0 + 10, y1 - 13), (x1 - 14, y1 - 13)):
            rect(rx, ry, rx + 4, ry + 4, PAL[cols[0]])
            rect(rx, ry, rx + 2, ry + 2, PAL[cols[-1]])


def stripes(x0, y0, x1, y1, phase=0, w=14):
    for y in _rows(int(y0), int(y1)):
        if y < y0 + 2 or y >= y1 - 2:
            span(y, x0, x1, PAL["BLK"])
            continue
        x = x0
        while x < x1:
            k = int(math.floor((x + (y - y0) * 2 + phase) / w))
            nx = min(x1, (k + 1) * w - (y - y0) * 2 - phase)
            span(y, x, nx, PAL["YEL"] if k % 2 == 0 else PAL["BLK"])
            x = nx


def chamber(cur, phase):
    """one tube's mouth in its frame (the mock's chamber(cur, phase, None)): the docking one open, the others closed by mini bay
    doors in the dark grey plate ramp."""
    rect(-214, -76, 214, 76, bands(-76, 76, ("H6", "H5", "H5", "H4", "H4", "H3")))
    stripes(-214, -76, 214, -62, phase=phase)
    stripes(-214, 62, 214, 76, phase=(phase + 14) % 28)
    rc = ("H0", "P0", "P1") if cur else ("H0", "H1", "P0")
    for k, (hx, hy) in enumerate(((190, 58), (182, 52), (175, 47))):
        rect(-hx, -hy, hx, hy, PAL[rc[k]])
    if cur:
        rect(-MW, -MH, MW, MH, PAL["P2"])
        for gx in GUIDE_X:
            for gy in GUIDE_Y:
                rect(gx - 4, gy - 4, gx + 4, gy + 4, PAL["H2"])
    else:
        for (x0, x1) in ((-168, -56), (-56, 56), (56, 168)):
            plate(x0, -43, x1, -7, 3, ("BLK", "H0", "H1", "H2", "H3", "H4"))
            plate(x0, 7, x1, 43, 2, ("BLK", "H0", "H1", "H2", "H3", "H4"))
        stripes(-168, -7, 168, 7, phase=4)


def paste_scaled(buf, lx0, ly0, lw, lh, cx, cy, sy):
    k = CV.k
    tr = bytes(TRANSP)
    px0 = int(math.floor((cx + lx0 - CV.x0) / k))
    px1 = int(math.ceil((cx + lx0 + lw - CV.x0) / k))
    py0 = int(math.floor((cy + ly0 * sy - CV.y0) / k))
    py1 = int(math.ceil((cy + (ly0 + lh) * sy - CV.y0) / k))
    if px1 <= 0 or py1 <= 0 or px0 >= CV.w or py0 >= CV.h:
        return
    for py in range(max(0, py0), min(CV.h, py1)):
        uy = CV.y0 + (py + 0.5) * k
        v = int(math.floor((uy - cy) / sy)) - ly0
        if not 0 <= v < lh:
            continue
        for px in range(max(0, px0), min(CV.w, px1)):
            u = int(math.floor(CV.x0 + (px + 0.5) * k - cx)) - lx0
            if 0 <= u < lw:
                o = (v * lw + u) * 3
                c = buf[o:o + 3]
                if c != tr:
                    p = (py * CV.w + px) * 3
                    CV.buf[p:p + 3] = c


_CH = {}


def chamber_img(cur, phase):
    key = (cur, phase)
    if key not in _CH:
        lx0, ly0, lw, lh = -340, -90, 570, 180
        buf = bytearray(bytes(TRANSP) * (lw * lh))
        saved = (CV.buf, CV.x0, CV.y0, CV.w, CV.h, CV.k)
        use_canvas(buf, lx0, ly0, lw, lh, 1)
        chamber(cur, phase)
        use_canvas(*saved)
        _CH[key] = (buf, lx0, ly0, lw, lh)
    return _CH[key]


SILVER_T = ((-1.0, "S3"), (-0.85, "S5"), (-0.62, "S6"), (-0.42, "S5"), (-0.18, "S4"), (0.12, "S3"), (0.42, "S2"),
            (0.70, "S1"), (0.90, "S0"))


def silver_at(t, shift=0):
    """polished cylinder shading for t = y / half height (-1 top .. 1 bottom), lit from above; shift darkens by steps."""
    k = 0
    for i, (tt, _) in enumerate(SILVER_T):
        if t >= tt:
            k = i
    k = min(len(SILVER_T) - 1, k + shift)
    return PAL[SILVER_T[k][1]]


def front_k(t, shift=0):
    """the drum / radiators front-lit (the mock's front_at): the ramp step S0..S6 for t = y / radius."""
    b = math.sqrt(max(0.0, 1 - t * t)) * (1.0 - 0.18 * t)
    return max(0, min(6, int(b * 6.4)) - shift)


def front_at(t, shift=0):
    return PAL["S%d" % front_k(t, shift)]


class LCG:
    def __init__(self, seed):
        self.g = seed

    def __call__(self, n):
        self.g = (self.g * 1103515245 + 12345) & 0x7FFFFFFF
        return (self.g >> 9) % n


def hline(x0, x1, y, th, c):
    rect(x0, y - th / 2.0, x1, y + th / 2.0, c)


def thick_line(xa, ya, xb, yb, th, c):
    n = int(max(abs(xb - xa), abs(yb - ya)) / 6) + 1
    for i in range(n + 1):
        x, y = xa + (xb - xa) * i / float(n), ya + (yb - ya) * i / float(n)
        rect(x - th / 2.0, y - th / 2.0, x + th / 2.0, y + th / 2.0, c)


def solar_panel(x0, y0, x1, y1):
    rect(x0, y0, x1, y1, PAL["H4"])
    rect(x0 + 24, y0 + 24, x1 - 24, y1 - 24, PAL["H1"])
    pitch, cell = 70, 50
    y = y0 + 34
    while y + cell <= y1 - 24:
        x = x0 + 34
        while x + cell <= x1 - 24:
            rect(x, y, x + cell, y + cell, PAL["SB1"])
            rect(x, y, x + cell, y + 12, PAL["SB2"])
            x += pitch
        y += pitch
    ym = (y0 + y1) / 2.0
    rect(x0, ym - 14, x1, ym + 14, PAL["H3"])


def lattice(x0, x1, y0, y1):
    w = x1 - x0
    n = max(1, int(round((y1 - y0) / w)))
    ch = (y1 - y0) / float(n)
    for i in range(n):
        ya, yb = y0 + i * ch, y0 + (i + 1) * ch
        thick_line(x0 + 30, ya + 30, x1 - 30, yb - 30, 18, PAL["H3"])
        thick_line(x1 - 30, ya + 30, x0 + 30, yb - 30, 18, PAL["H3"])
        rect(x0, ya, x1, ya + 28, PAL["S3"])
    rect(x0, y1 - 28, x1, y1, PAL["S3"])
    rect(x0, y0, x0 + 38, y1, PAL["S4"])
    rect(x1 - 38, y0, x1, y1, PAL["S2"])
    rect(x0, y0, x0 + 12, y1, PAL["S5"])


def greeble(x0, y0, x1, y1, seed):
    rnd = LCG(seed)
    rect(x0, y0, x1, y1, PAL["S1"])
    rect(x0 + 18, y0 + 18, x1 - 18, y1 - 18, PAL["S2"])
    cols = ("S1", "S3", "S3", "S4", "S4", "S5", "S6", "H2", "H1", "S2")
    y = y0 + 30
    while y < y1 - 40:
        h = (36, 36, 52, 70)[rnd(4)]
        h = min(h, y1 - 30 - y)
        x = x0 + 24 + rnd(60)
        while x < x1 - 40:
            ln = 80 + rnd(420)
            c = cols[rnd(len(cols))]
            xe = min(x1 - 24, x + ln)
            rect(x, y, xe, y + h - 8, PAL[c])
            if c in ("S4", "S5", "S6") and h > 40:
                rect(x, y, xe, y + 8, PAL["S6"])
                rect(x, y + h - 16, xe, y + h - 8, PAL["S1"])
            x = xe + 20 + rnd(70)
        y += h
    rect(x0, y0, x1, y0 + 10, PAL["S5"])
    rect(x0, y1 - 10, x1, y1, PAL["H0"])


def capsule(x0, y0, x1, y1, lit_seed):
    cy, h = (y0 + y1) / 2.0, (y1 - y0) / 2.0
    for y in _rows(y0, y1):
        t = (y + 0.5 - cy) / h
        if abs(t) >= 1:
            continue
        e = h * (1 - math.sqrt(1 - t * t))
        span(y, x0 + e, x1 - e, silver_at(t))
    rnd = LCG(lit_seed)
    x = x0 + h * 0.9
    while x + 60 < x1 - h * 0.9:
        rect(x, cy - h * 0.45, x + 60, cy + h * 0.25, PAL["WIN"] if rnd(3) else PAL["H1"])
        x += 105
    rect(x0 + h * 0.5, cy + h * 0.55, x1 - h * 0.5, cy + h * 0.7, PAL["S1"])


def box(x0, y0, x1, y1):
    rect(x0, y0, x1, y1, bands(y0, y1, ("S5", "S4", "S3", "S3", "S2", "S1")))
    rect(x0 + 30, (y0 + y1) / 2.0 - 25, x1 - 30, (y0 + y1) / 2.0 + 25, PAL["H1"])


def radiator(x0, x1):
    ya, yb = PY(60), PY(176)
    R_ = (yb - ya) / 2.0
    y = ya
    while y < yb:
        t = (y + 20 - (ya + R_)) / R_
        rect(x0, y, x1, min(yb, y + 42), front_at(t, 2))
        rect(x0, y + 42, x1, min(yb, y + 70), PAL["H1"])
        y += 70
    rect(x0, ya, x0 + 22, yb, PAL["S1"])
    rect(x1 - 22, ya, x1, yb, PAL["S1"])


def truss_tube():
    xa, xb = PX(10), PX(306)
    hh = 12.5 * U
    for y in _rows(-hh, hh):
        span(y, xa, xb, silver_at((y + 0.5) / hh))
    rnd = LCG(11)
    for wy in (-100, 130):
        x = xa + 120
        while x < xb - 120:
            rect(x, wy - 20, x + 40, wy + 20, PAL["WIN"] if rnd(5) == 0 else PAL["H0"])
            x += 122
    for c0, c1 in ((33, 45), (271, 283)):
        hc = 14 * U
        rect(PX(c0), -hc, PX(c1), hc, bands(-hc, hc, ("S5", "S5", "S4", "S4", "S3", "S3", "S2", "S1")))
        rect(PX(c0), -hc, PX(c0) + 14, hc, PAL["S6"])
        rect(PX(c1) - 14, -hc, PX(c1), hc, PAL["S0"])
        for yy in (-hc * 0.6, 0, hc * 0.6):
            rect(PX(c0) + 60, yy - 10, PX(c1) - 60, yy + 10, PAL["S2"])
    hl = 10.25 * U
    rect(PX(3), -hl, PX(11), hl, bands(-hl, hl, ("S4", "S3", "S3", "S2", "S2", "S1")))
    for yy in range(int(-hl + 60), int(hl - 40), 80):
        rect(PX(3) + 30, yy, PX(11) - 30, yy + 24, PAL["H1"])
    rect(PX(3), -hl, PX(3) + 18, hl, PAL["S5"])
    hr = 8 * U
    rect(PX(306), -hr, PX(311), hr, bands(-hr, hr, ("S6", "S5", "S4", "S3", "S2")))


def hangar_drum():
    cx, R_, hl = DRUM_C, DRUM_R, DRUM_HL
    pitch = 360.0 / NCH
    segs = ((-hl, -RIM_IN, 1), (-RIM_IN, -REC, 2), (-REC, REC, 3), (REC, RIM_IN, 2), (RIM_IN, hl, 1))
    for y in _rows(-R_, R_):
        t = (y + 0.5) / R_
        for a, b, sh in segs:
            span(y, cx + a, cx + b, front_at(t, sh))
    for xs in (-RIM_IN, -REC, REC, RIM_IN):
        rect(cx + xs - 10, -R_, cx + xs + 10, R_, PAL["S0"])
        rect(cx + xs + (10 if xs < 0 else -16), -R_, cx + xs + (16 if xs < 0 else -10), R_, PAL["S5"])
    rect(cx - hl, -R_, cx - hl + 18, R_, PAL["S0"])
    rect(cx + hl - 18, -R_, cx + hl, R_, PAL["S0"])
    nj = int(85 / pitch)
    for j in range(nj + 1):
        for sgn in (-1, 1):
            yy = sgn * R_ * math.sin(math.radians((j + 0.5) * pitch))
            x0, x1 = (cx - hl + 18, cx + hl - 18) if j % 3 == 1 else (cx - REC + 10, cx + REC - 10)
            rect(x0, yy - 3, x1, yy + 3, PAL["S1"])
    for j in range(-nj, nj + 1, 2):
        a = pitch * (j + 0.5)
        sy = math.cos(math.radians(a))
        cy = -R_ * math.sin(math.radians(a))
        h = max(2, int(60 * sy))
        for sx in (-(RIM_IN + REC) / 2, (RIM_IN + REC) / 2):
            xa = cx + sx - 110
            rect(xa, cy - h, xa + 220, cy + h, PAL["S2"])
            rect(xa + 8, cy - h + max(1, h // 4), xa + 212, cy + h - max(1, h // 4), PAL["S1"] if (j // 2) % 2 else PAL["H2"])
            rect(xa, cy - h, xa + 220, cy - h + max(1, h // 6), PAL["S5"])
    stripes(cx - hl + 18, -R_ + 60, cx - hl + 58, R_ - 60, phase=0, w=14)
    stripes(cx + hl - 58, -R_ + 60, cx + hl - 18, R_ - 60, phase=5, w=14)
    for ci, dx in enumerate(COL_DX):
        js = [j for j in range(-nj - 1, nj + 2) if abs(pitch * (j + COL_A0[ci])) <= 85]
        for j in sorted(js, key=lambda j: -abs(j + COL_A0[ci])):
            a = pitch * (j + COL_A0[ci])
            sy = math.cos(math.radians(a))
            cy = -R_ * math.sin(math.radians(a))
            cur = ci == DOCK_C and j == 0
            buf, lx0, ly0, lw, lh = chamber_img(cur, ((ci * 3 + j) * 7) % 28)
            paste_scaled(buf, lx0, ly0, lw, lh, cx + dx, cy, sy)
    for x in CHEV_X:
        poly(chevron(x, 1), PAL["AMBD"])
        poly(chevron(-x, -1), PAL["AMBD"])


PANELS = ((16, 54, 35, 74), (45, 54, 64, 74), (252, 54, 271, 74), (281, 54, 300, 74), (285, 75, 299, 107),
          (300, 75, 313, 107))
GREEBLES = ((42.5, 77, 63, 105), (63, 73, 94, 105), (222.5, 72, 253, 107), (253, 77, 274, 105))
CAPSULES = ((69, 53, 94, 61), (65, 63, 97, 73))
ANTENNAS = ((12, 32, 104), (12, 32, 132), (249, 307, 64), (249, 307, 172), (284, 314, 91), (284, 314, 145))


def prect(x0, y0, x1, y1, c, mirror=True):
    rect(PX(x0), PY(y0), PX(x1), PY(y1), c)
    if mirror:
        rect(PX(x0), PY(2 * PCY - y1), PX(x1), PY(2 * PCY - y0), c)


def build_master():
    for x0, x1, y in ANTENNAS:
        hline(PX(x0), PX(x1), PY(y), 18, PAL["S3"])
        rect(PX(x0) - 20, PY(y) - 26, PX(x0) + 30, PY(y) + 26, PAL["S4"])
    for my in ((92, 107), (129, 144)):
        rect(PX(295) - 10, PY(my[0]), PX(295) + 10, PY(my[1]), PAL["S3"])
    for (x0, y0, x1, y1) in PANELS:
        for ya, yb in ((y0, y1), (2 * PCY - y1, 2 * PCY - y0)):
            solar_panel(PX(x0), PY(ya), PX(x1), PY(yb))
    for (x0, x1) in ((35, 42.5), (274, 281)):
        lattice(PX(x0), PX(x1), PY(53), PY(183))
    for (x0, y0, x1, y1) in ((29, 87, 35, 97), (281, 87, 285.5, 97)):
        for ya, yb in ((y0, y1), (2 * PCY - y1, 2 * PCY - y0)):
            box(PX(x0), PY(ya), PX(x1), PY(yb))
    for i, (x0, y0, x1, y1) in enumerate(GREEBLES):
        for k, (ya, yb) in enumerate(((y0, y1), (2 * PCY - y1, 2 * PCY - y0))):
            greeble(PX(x0), PY(ya), PX(x1), PY(yb), 101 + 17 * i + 5 * k)
    prect(80.5, 60, 82.5, 64, PAL["S2"])
    for i, (x0, y0, x1, y1) in enumerate(CAPSULES):
        for k, (ya, yb) in enumerate(((y0, y1), (2 * PCY - y1, 2 * PCY - y0))):
            capsule(PX(x0), PY(ya), PX(x1), PY(yb), 31 + 7 * i + 3 * k)
    radiator(PX(94), PX(107.5))
    radiator(PX(209), PX(222))
    truss_tube()
    hangar_drum()


LIGHTS = [  # (x, y, colour, blink: 0 steady, 1 even steps, 2 odd steps)
    (PX(3) - 6, 0, "WHT", 1), (PX(311) + 6, 0, "WHT", 2),
    (PX(38.75), PY(53) - 6, "RED", 1), (PX(38.75), PY(183) + 6, "RED", 2),
    (PX(277.5), PY(53) - 6, "GRN", 2), (PX(277.5), PY(183) + 6, "GRN", 1),
    (DRUM_C - DRUM_HL + 40, -DRUM_R - 6, "AMB", 1), (DRUM_C + DRUM_HL - 40, DRUM_R + 6, "AMB", 2),
    (PX(313) + 6, PY(75), "WHT", 0), (PX(313) + 6, PY(161), "WHT", 0),
]


def build_sat(m):
    W_, H_ = m.w, m.h
    sat = [array("q", bytes(8 * (W_ + 1) * (H_ + 1))) for _ in range(3)]
    for ch in range(3):
        s = sat[ch]
        for y in range(H_):
            run = 0
            o = (y + 1) * (W_ + 1)
            p = y * (W_ + 1)
            row = m.buf[y * W_ * 3 + ch:(y + 1) * W_ * 3:3]
            for x in range(W_):
                run += row[x]
                s[o + x + 1] = s[p + x + 1] + run
    return sat


_qcache = {}


def snap(c):
    r = _qcache.get(c)
    if r is None:
        r = min(QPAL, key=lambda p: (p[0] - c[0]) ** 2 * 3 + (p[1] - c[1]) ** 2 * 4 + (p[2] - c[2]) ** 2 * 2)
        _qcache[c] = r
    return r


def fill_rect(img, x0, y0, x1, y1, c):
    xa, xb = int(math.floor(x0 + 0.5)), max(int(math.floor(x0 + 0.5)) + 1, int(math.floor(x1 + 0.5)))
    ya, yb = int(math.floor(y0 + 0.5)), max(int(math.floor(y0 + 0.5)) + 1, int(math.floor(y1 + 0.5)))
    for y in range(max(0, ya), min(VH, yb)):
        for x in range(max(0, xa), min(W, xb)):
            img[y][x] = c


def fill_poly(img, pts, c):
    n = len(pts)
    ys = [p[1] for p in pts]
    hit = False
    for y in range(max(0, int(min(ys))), min(VH, int(max(ys)) + 1)):
        yc = y + 0.5
        xs = []
        for i in range(n):
            (xa, ya), (xb, yb) = pts[i], pts[(i + 1) % n]
            if (ya <= yc < yb) or (yb <= yc < ya):
                xs.append(xa + (yc - ya) * (xb - xa) / (yb - ya))
        xs.sort()
        for a, b in zip(xs[::2], xs[1::2]):
            for x in range(max(0, int(math.ceil(a - 0.5))), min(W, int(math.ceil(b - 0.5)))):
                img[y][x] = c
                hit = True
    if not hit:
        cx = int(sum(p[0] for p in pts) / n)
        cy = int(sum(p[1] for p in pts) / n)
        if 0 <= cx < W and 0 <= cy < VH:
            img[cy][cx] = c


_M = {}


def master():
    if not _M:
        m = Master(SX0, SY0, SX1, SY1, 8)            # the whole station at 8 units a pixel (the mock's LO, s <= 0.125)
        use_master(m)
        build_master()
        _M["m"], _M["sat"] = m, build_sat(m)
    return _M["m"], _M["sat"]


def ship_view(s, step, oy=VPY, deco=True):
    """the mock's ship_view for an LO step (s <= 0.125) around (VPX, oy); deco = the screen-space mouth decorations (chevrons,
    guide lights) and the steady dot; without them (side_view) the mouth's inside is left as the master's averaged pixels."""
    assert 0 < s <= 0.125
    m, sat = master()
    img = [[(0, 0, 0)] * W for _ in range(VH)]
    OX, OY = VPX, oy
    mouth_px = 2 * MW * s
    if deco:
        assert mouth_px < 14                          # (no tube in the mouth: the far steps)
    k, MXN, MYN = float(m.k), m.w, m.h
    bx0, bx1 = max(0, int(OX + SX0 * s)), min(W, int(math.ceil(OX + SX1 * s)))
    by0, by1 = max(0, int(OY + SY0 * s)), min(VH, int(math.ceil(OY + SY1 * s)))
    stride = MXN + 1
    for y in range(by0, by1):
        my0, my1 = ((y - OY) / s - m.y0) / k, ((y + 1 - OY) / s - m.y0) / k
        for x in range(bx0, bx1):
            mx0, mx1 = ((x - OX) / s - m.x0) / k, ((x + 1 - OX) / s - m.x0) / k
            ra0, ra1, rb0, rb1 = int(round(mx0)), int(round(mx1)), int(round(my0)), int(round(my1))
            ra1, rb1 = max(ra1, ra0 + 1), max(rb1, rb0 + 1)
            area = (ra1 - ra0) * (rb1 - rb0)
            a0, a1 = max(0, ra0), min(MXN, ra1)
            b0, b1 = max(0, rb0), min(MYN, rb1)
            if a1 <= a0 or b1 <= b0:
                continue
            c = []
            for ch in range(3):
                t = sat[ch]
                v = t[b1 * stride + a1] - t[b0 * stride + a1] - t[b1 * stride + a0] + t[b0 * stride + a0]
                c.append(min(255, int(v / area)))
            c = tuple(c)
            if max(c) < 10:
                continue
            img[y][x] = snap(c)
    if deco and s >= 0.035:
        lit = step % len(CHEV_X)
        for i, cx in enumerate(CHEV_X):
            col = PAL["AMB"] if i == lit or (s < 0.08) else None
            if col is None:
                continue
            for dd, x0 in ((1, cx), (-1, -cx)):
                pts = [(OX + px * s, OY + py * s) for px, py in chevron(x0, dd)]
                fill_poly(img, pts, col)
    for lx, ly, cn, blink in LIGHTS:
        if blink == 1 and step % 2 == 1 or blink == 2 and step % 2 == 0:
            continue
        px, py = OX + lx * s, OY + ly * s
        sz = 1 if s < 0.2 else 2
        x0, y0 = int(px - sz / 2.0 + 0.5), int(py - sz / 2.0 + 0.5)
        for yy in range(y0, y0 + sz):
            for xx in range(x0, x0 + sz):
                if 0 <= xx < W and 0 <= yy < VH:
                    img[yy][xx] = PAL[cn]
    if deco and mouth_px < 5:
        for x in (167, 168):
            for y in (81, 82):
                img[y][x] = PAL["P2"]
    return img


def far_view(k):
    return ship_view(S[k], k)


def side_view(k, oy):
    return ship_view(S[k], k, oy, deco=False)
