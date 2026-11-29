"""
mship.py - the docking (ST1, 2026-11-23): the approved v11 mockup's SPACE STATION, 24 steps (analysis/mothership/mock_mothership.py,
mothership-notes.md) as VRAM data + one blitter list per step for the cart, on the game's own docking timing. (M2, 2026-11-22, built
v10's carrier the same way; the far / near mechanism, the upload and ms.s are M2's.)

  steps 0, 1   the dot as today (hires.s gwdot: the 2 x 2 pink dot on the stars picture, $CA = $90 / $91)
  steps 2..9   FAR: the whole station, full v11 detail: the mock's own pre-scaled images (mshipfar.py), stored losslessly as column
               slices (one copy BCB each), repeated columns (one stored column, source step x 0) and the black clear; $CA $92..$99
  steps 10..   NEAR: the hangar drum, simplified: its front-lit bands as stored profile columns repeated across their width (the
               circumferential seams baked in; the band grooves / lips / ends are columns of their own), the hatches as two
               transparent profile columns, the hazard-striped outer rims as one stored row read with a source step of 2 a line,
               the two columns of mouths (the left one staggered by half a pitch) from one shared closed-mouth tile set (pre-scaled
               at 4 sizes, the nearest per step; foreshortened mouths lose their middle rows), the open docking mouth (the right
               column's mouth on the axis: frame bands, rings, guide lights, chevrons) with the tube inside it: steps 11..16
               rendered (genhr's tube indices, so the colour cycling runs), 17..21 the left half rendered and mirrored (source step
               x -1), 22 / 23 the tube image TB_BUF itself (the hand-over: tube frame 1 is that image).
               HYBRID (the near steps that still show more than the drum, 10..14): the columns left / right of the drum are the
               mock's own picture (mshipfar.side_view), stored as column slices like the far steps.
               $CA $9A (10), then the growth's 13 steps (hires.s: $B9 / the rectangle width -> genhr's map) = 11..23. The tube follows.

Every step is drawn by one list into the hidden one of two display buffers with the same layout (draw buffers 2 / 3: step k into
buffer k & 1; the steps are drawn in order, never skipped, so consecutive steps alternate). The view's lines 122..161 go into a
scratch of the window triangles' two boxes, ANDed with a window mask, and copied into DB_IMG at the VBI that shows the step (a
42-byte prefix in front of the next list, or a resident 2-BCB list).

Outputs (python3 -I mship.py [preview_dir]):
  build/dkship.bin   the data in linear RAM (MS_LIN, cart banks $47..): per upload group (0: resident; 1..22: steps 2..23) the
                     bytes the chunks copy into VRAM
  build/hrms.inc     ms.s's tables: chunks, groups (end, wait), per step its list address and flags, the palette
  preview_dir        PPM pictures of every step as the cart composes it (the blitter ops simulated), and a text report
"""
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import genhr as G                            # noqa: E402
import mshipfar as F                         # noqa: E402

# ---------------------------------------------------------------- scope, homes
K_FAR0, K_NEAR0, K_LAST = 2, 10, 23           # far steps 2..9, near steps 10..23
NSTEP = 24
MS_LIN = 0x470000                             # linear RAM: the data (cart banks $47..; ms.s code + tables at $460000)
MS_CH = 2048                                  # upload chunk (never crosses a VRAM 4K bank or a linear 64K bank)
BUF = (G.HB[2], G.HB[3])                      # the display buffers: draw buffers 2 / 3, their data columns (x < W), FLINES lines
BSTEP = G.STEP                                # (512: both the same layout; step k -> BUF[k & 1])
XDL = (G.GW_XDL[0], G.GW_XDL[1])              # their XDLs (genhr's growth XDL homes, free: the growth copies are not used now)
# VRAM free during the docking (boost .. the tunnel, ~429), as (start, end, free after step): the docking door's store and the
# growth copies' regions (hires.s dkup uploads the store at the tunnel; genhr GW_REG: the copies are no longer uploaded), and
# approach buffer 0 (the stars picture: free once step 2 replaced it and step 3 was drawn: no more dot, stars or score tail there)
REGIONS = [(0x10000, 0x30000, 0), (0x0A000, 0x10000, 0), (0x6A020, 0x70000, 0), (G.AP_BUF[0], 0x6A020, 3)]
assert G.DK_BASE == 0x10000 and G.GW_REG[2] == (0x2D000, G.HB[2]) and G.GW_REG[0] == (0x0A000, 0x10000)
assert G.GW_REG[1] == (0x6A020, 0x70000) and G.AP_BUF[0] + G.AP_LINES * G.AP_STEP == 0x6A020

W, VH, FL = G.W, 162, G.FLINES                # 336, the 162-line view, 122 lines in the display buffer
TBW, TRX, TRN = G.TRI_BW, G.TRI_RX, G.DR_TRIN
VPX, VPY = 168.0, 82.0                        # near steps: the docking mouth's centre = the tube's vanishing point (pixel edges)
SS = 4                                        # supersampling per axis (tiles)

# ---------------------------------------------------------------- the mockup's geometry (v11, units: the docking mouth = 0, 0)
MW, MH = F.MW, F.MH
S = F.S
NCH = F.NCH
DRUM_C, DRUM_HL, DRUM_R = F.DRUM_C, F.DRUM_HL, F.DRUM_R
RIM_IN, REC = F.RIM_IN, F.REC
COL_DX, COL_A0, DOCK_C = F.COL_DX, F.COL_A0, F.DOCK_C
CHEV_X, GUIDE_X, GUIDE_Y = F.CHEV_X, F.GUIDE_X, F.GUIDE_Y
PITCH = 360.0 / NCH
NJ = int(85 / PITCH)                          # 11: the visible half of a column (|angle| <= 85 deg)
THIN = 0.4                                    # a thin feature (seam, lip) is drawn (at least 1 px) once it is this many pixels

# ---------------------------------------------------------------- palette 2 (the growth XDLs' palette; hires.s / ms.s ms_pal)
RGB = {
    "H0": "#161b22", "H1": "#232a34", "H2": "#323b48", "H3": "#465262", "H4": "#5e6b7c", "H5": "#7c8a9c",
    "H6": "#a6b2c0", "H7": "#d6dee8",
    "S0": "#363d48", "S1": "#464e5a", "S2": "#56606c", "S3": "#68727e", "S4": "#7a8490", "S5": "#8e98a4", "S6": "#a6b0bc",
    "YEL": "#e8c030", "BLK": "#1a1a14", "AMB": "#ffb030", "AMBD": "#6a4416",
    "WHT": "#f4f8ff", "RED": "#ff3a28", "GRN": "#46ff6a",
    "P0": "#4a1638", "P1": "#9a4078", "P2": "#f6d7f6",
    "SB1": "#26344c", "SB2": "#3c5274", "WIN": "#ffd890",
}
# free in palette 2 from the boost to the tunnel: the doors' 91..104 (dkstep writes them only at the door), the door camera's
# 105..117 (flight only), the alien attack's reserved odd 47 (M1 / M2: v10's E2). v11 (ST1): the engine colours E0..E3 dropped,
# the solar cells SB1 / SB2 take E0 / E1's 116 / 117, the lit windows WIN E2's 47 (49, v10's E3, is no longer written). AMB must be
# AMBD with bit 0 clear (the lit chevron is the unlit tile ANDed with $FE). Black is the growth's own clear GW_BLACK (255; ms_pal
# writes it black: in the dot loop hr_tube's palette is not running yet)
NAMES = list(RGB)
assert len(NAMES) == 28
IDX = dict(zip(NAMES, list(range(91, 118)) + [47]))
assert IDX["AMB"] == IDX["AMBD"] & 0xFE and IDX["AMB"] != IDX["AMBD"]
assert (IDX["SB1"], IDX["SB2"], IDX["WIN"]) == (116, 117, 47)
BLACK = G.GW_BLACK
PAL = dict(IDX)
PAL["K"] = BLACK


def hexc(s):
    s = s.lstrip("#")
    return tuple(int(s[i:i + 2], 16) for i in (0, 2, 4))


IRGB = {IDX[n]: hexc(RGB[n]) for n in NAMES}
IRGB[BLACK] = (0, 0, 0)
RGB2I = {hexc(RGB[n]): IDX[n] for n in NAMES}
RGB2I[(0, 0, 0)] = BLACK
QIDX = [i for n, i in PAL.items() if n not in ("AMB", "WHT", "RED", "GRN", "WIN")]    # what averaged pixels may snap to (the mock's)


# ---------------------------------------------------------------- the index canvas (the mock's primitives) for tiles and blocks
class CV:
    buf = None
    x0 = y0 = 0.0
    w = h = 0
    k = 1.0


def use(buf, x0, y0, w, h, k):
    CV.buf, CV.x0, CV.y0, CV.w, CV.h, CV.k = buf, x0, y0, w, h, k


def span(y, xa, xb, c):
    k = CV.k
    py = int(math.floor((y - CV.y0) / k))
    if not 0 <= py < CV.h:
        return
    a = max(0, int(math.floor((xa - CV.x0) / k)))
    b = min(CV.w, int(math.floor((xb - CV.x0) / k)))
    if b <= a:
        if k > 1 and xb - xa >= 1 and 0 <= a < CV.w:
            b = a + 1
        else:
            return
    o = py * CV.w
    CV.buf[o + a:o + b] = bytes((c,)) * (b - a)


def _rows(y0, y1):
    k = CV.k
    if k <= 1:
        lo = max(int(y0), int(math.floor(CV.y0)))
        hi = min(int(y1), int(math.ceil(CV.y0 + CV.h * k)))
        return range(lo, hi)
    p0 = int(math.floor((y0 - CV.y0) / k))
    p1 = int(math.floor((y1 - 1 - CV.y0) / k))
    out = []
    for p in range(max(0, p0), min(CV.h - 1, p1) + 1):
        out.append(max(y0, min(y1 - 1, CV.y0 + p * k + k / 2.0)))
    return out


def rect(x0, y0, x1, y1, c):
    x0, x1 = max(x0, CV.x0 - 2 * CV.k), min(x1, CV.x0 + (CV.w + 2) * CV.k)
    if x1 <= x0:
        return
    for y in _rows(y0, y1):
        span(y, x0, x1, c(y) if callable(c) else c)


def disc(cx, cy, r, c):
    for y in _rows(int(cy - r), int(cy + r) + 1):
        dy = y + 0.5 - cy
        if abs(dy) < r:
            hh = math.sqrt(r * r - dy * dy)
            span(y, cx - hh, cx + hh, c(abs(dy) / r) if callable(c) else c)


def bands(top, bot, cols):
    def f(y):
        t = min(0.999, max(0.0, (y - top) / float(bot - top)))
        return PAL[cols[int(t * len(cols))]]
    return f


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
            nx = (k + 1) * w - (y - y0) * 2 - phase
            if nx <= x:                         # (float rows: never stall on a boundary)
                k += 1
                nx += w
            nx = min(x1, nx)
            span(y, x, nx, PAL["YEL"] if k % 2 == 0 else PAL["BLK"])
            x = nx


def closed_chamber():
    """one closed mouth (the mock's chamber(False, phase)), around (0, 0): frame, hazard rims, rings, the mini bay doors."""
    phase = 14
    rect(-214, -76, 214, 76, bands(-76, 76, ("H6", "H5", "H5", "H4", "H4", "H3")))
    stripes(-214, -76, 214, -62, phase=phase)
    stripes(-214, 62, 214, 76, phase=(phase + 14) % 28)
    for k, (hx, hy) in enumerate(((190, 58), (182, 52), (175, 47))):
        rect(-hx, -hy, hx, hy, PAL[("H0", "H1", "P0")[k]])
    for (x0, x1) in ((-168, -56), (-56, 56), (56, 168)):
        plate(x0, -43, x1, -7, 3, ("BLK", "H0", "H1", "H2", "H3", "H4"))
        plate(x0, 7, x1, 43, 2, ("BLK", "H0", "H1", "H2", "H3", "H4"))
    stripes(-168, -7, 168, 7, phase=4)


_snap = {}


def snap(c):
    r = _snap.get(c)
    if r is None:
        r = min(QIDX, key=lambda i: (IRGB[i][0] - c[0]) ** 2 * 3 + (IRGB[i][1] - c[1]) ** 2 * 4 + (IRGB[i][2] - c[2]) ** 2 * 2)
        _snap[c] = r
    return r


_avg = {}


def render_box(ux0, uy0, sigma, w, h, draw, transparent=False):
    """units (ux0 + x / sigma, uy0 + y / sigma) -> w x h pixels, drawn at SS x SS samples a pixel, averaged and snapped (0 = transparent
    where most samples are unpainted, if transparent)."""
    k = 1.0 / (sigma * SS)
    sw, sh = w * SS, h * SS
    buf = bytearray(sw * sh)
    use(buf, ux0, uy0, sw, sh, k)
    draw()
    out = bytearray(w * h)
    for py in range(h):
        rows = [buf[(py * SS + i) * sw:(py * SS + i + 1) * sw] for i in range(SS)]
        for px in range(w):
            key = b"".join(r[px * SS:(px + 1) * SS] for r in rows)
            v = _avg.get((key, transparent))
            if v is None:
                ids = [c for c in key if c]
                if transparent and len(ids) * 2 <= len(key):
                    v = 0
                elif not ids:
                    v = BLACK
                else:
                    if not transparent:
                        ids = [c if c else BLACK for c in key]
                    n = len(ids)
                    v = snap(tuple(sum(IRGB[c][ch] for c in ids) // n for ch in range(3)))
                _avg[(key, transparent)] = v
            out[py * w + px] = v
    return bytes(out)


# ---------------------------------------------------------------- the tube in the open mouth (genhr gw_copies' mapping)
_TUBE = {}


def tube_setup():
    if not _TUBE:
        px = G.tb_px()
        _TUBE["view"] = [[px(n, x) for x in range(W)] for n in range(VH)]
        vec = G.gw_vectors()
        _TUBE["vec"] = vec
        _TUBE["cand"] = sorted(vec)
        _TUBE["norm"] = {j: sum(v * v for v in vec[j]) for j in vec}
        _TUBE["gram"] = {}
        _TUBE["cache"] = {}
    return _TUBE


def tube_index(s, x, y):
    """the tube's palette-2 index for view pixel (x, y) inside the mouth at scale s: the tube picture (162 lines) shrunk by s around
    the vanishing point (its 336 x 86 cross-section = the mouth), area-averaged over the colour cycle, the nearest index."""
    T = tube_setup()
    sx0, sx1 = VPX + (x - VPX) / s, VPX + (x + 1 - VPX) / s
    sy0, sy1 = VPY + (y - VPY) / s, VPY + (y + 1 - VPY) / s
    hist = {}
    for sy in range(max(0, int(sy0)), min(VH, int(math.ceil(sy1)))):
        wy = min(sy1, sy + 1) - max(sy0, sy)
        if wy <= 0:
            continue
        row = T["view"][sy]
        for sx in range(max(0, int(sx0)), min(W, int(math.ceil(sx1)))):
            wx = min(sx1, sx + 1) - max(sx0, sx)
            if wx > 0:
                hist[row[sx]] = hist.get(row[sx], 0.0) + wx * wy
    key = tuple(sorted((i, round(v, 4)) for i, v in hist.items()))
    if key in T["cache"]:
        return T["cache"][key]
    vec, gram = T["vec"], T["gram"]

    def g(i, j):
        kk = (i, j) if i < j else (j, i)
        if kk not in gram:
            gram[kk] = sum(a * b for a, b in zip(vec[i], vec[j]))
        return gram[kk]
    tot = sum(hist.values())
    best = min(T["cand"], key=lambda j: T["norm"][j] - 2 * sum(w * g(i, j) for i, w in hist.items()) / tot)
    T["cache"][key] = best
    return best


# ---------------------------------------------------------------- blocks (VRAM data) and ops (what a list does, view coordinates)
class Block:
    """VRAM data: bytes uploaded (data) or a fixed home (addr, e.g. the tube image); a home is given by the allocator."""

    def __init__(self, data=None, name="", addr=None, w=0):
        self.data, self.name, self.addr, self.w = data, name, addr, w

    def __len__(self):
        return len(self.data) if self.data is not None else 0


# op kinds (x0..x1 / y0..y1 exclusive ends, view pixels, clipped to the view):
#   ("F", x0, x1, y0, y1, c)                              fill
#   ("C", blk, stride, x0, x1, y0, y1, sx, sy, mode, xs, andm)  copy: dest (x, y) <- blk[(sy + y - y0) * stride + sx + xs * (x - x0)]
#   ("R", blk, x0, x1, y0, y1, sy, mode)                  column repeat: dest (x, y) <- blk[sy + y - y0] (source step x 0)
#   ("S", blk, x0, x1, y0, y1, sstep)                     shear: dest (x, y) <- blk[(x - x0) + sstep * (y - y0)]
#   ("T", x0, x1, y0, y1)                                 the tube image TB_BUF (view line n = image line n; 122.. its pad boxes)
def clipr(x0, x1, y0, y1):
    a, b, c, d = max(0, x0), min(W, x1), max(0, y0), min(VH, y1)
    return (a, b, c, d) if a < b and c < d else None


class Ops:
    def __init__(self):
        self.ops = []

    def fill(self, x0, x1, y0, y1, c):
        r = clipr(x0, x1, y0, y1)
        if r:
            self.ops.append(("F",) + r + (c,))

    def copy(self, blk, stride, x0, x1, y0, y1, mode=0, xs=1, andm=0xFF, sx=0, sy=0):
        """blk's pixel (sx, sy) at view (x0, y0) (xs = -1: read leftwards), clipped."""
        r = clipr(x0, x1, y0, y1)
        if not r:
            return
        a, b, c, d = r
        nsx = sx + xs * (a - x0)
        self.ops.append(("C", blk, stride, a, b, c, d, nsx, sy + c - y0, mode, xs, andm))

    def colrep(self, blk, x0, x1, y0=0, y1=VH, mode=0, sy=0):
        r = clipr(x0, x1, y0, y1)
        if r:
            a, b, c, d = r
            self.ops.append(("R", blk, a, b, c, d, sy + c - y0, mode))

    def shear(self, blk, x0, x1, y0, y1, sstep=2):
        r = clipr(x0, x1, y0, y1)
        if r:
            a, b, c, d = r
            # the source origin moves with the clip: (a - x0) + sstep * (c - y0)
            self.ops.append(("S", blk, a, b, c, d, sstep, (a - x0) + sstep * (c - y0)))

    def tube(self, x0, x1, y0, y1):
        r = clipr(x0, x1, y0, y1)
        if r:
            self.ops.append(("T",) + r)


def simulate(ops, tube_img=None):
    """the picture the ops draw (W x VH indices) on a black view; tube_img: the tube image's 162 lines (for "T")."""
    img = bytearray([BLACK]) * (W * VH)
    for op in ops:
        k = op[0]
        if k == "F":
            _, x0, x1, y0, y1, c = op
            for y in range(y0, y1):
                img[y * W + x0:y * W + x1] = bytes((c,)) * (x1 - x0)
        elif k == "C":
            _, blk, stride, x0, x1, y0, y1, sx, sy, mode, xs, andm = op
            d = blk.data
            for y in range(y0, y1):
                o = (sy + y - y0) * stride
                for x in range(x0, x1):
                    v = d[o + sx + xs * (x - x0)] & andm
                    if mode == 0 or v:
                        img[y * W + x] = v
        elif k == "R":
            _, blk, x0, x1, y0, y1, sy, mode = op
            for y in range(y0, y1):
                v = blk.data[sy + y - y0]
                if mode == 0 or v:
                    img[y * W + x0:y * W + x1] = bytes((v,)) * (x1 - x0)
        elif k == "S":
            _, blk, x0, x1, y0, y1, sstep, so = op
            for y in range(y0, y1):
                for x in range(x0, x1):
                    img[y * W + x] = blk.data[so + (x - x0) + sstep * (y - y0)]
        elif k == "T":
            _, x0, x1, y0, y1 = op
            for y in range(y0, y1):
                for x in range(x0, x1):
                    img[y * W + x] = tube_img[y][x] if tube_img else 135
    return img


# ---------------------------------------------------------------- the FAR steps: the mock's images, losslessly as column slices
def rgb_img(rows):
    return [[RGB2I[c] for c in row] for row in rows]


def col_slices(o, img, xlo, xhi):
    """columns xlo..xhi of img (index rows) as ops: one copy per slice of columns (its non-black rows), repeated columns as one
    stored column (source step x 0); black is not drawn (the caller clears). A DP over x for the fewest bytes + BCBs."""
    cols = [bytes(img[y][x] for y in range(VH)) for x in range(W)]
    ext = [None] * W
    for x in range(xlo, xhi):
        ys = [y for y in range(VH) if cols[x][y] != BLACK]
        ext[x] = (ys[0], ys[-1] + 1) if ys else None
    BC = 21 + 16                              # a BCB's cost in bytes (the list) + a little blitter time
    INF = 10 ** 9
    best = [INF] * (W + 1)
    how = [None] * (W + 1)
    best[xlo] = 0
    for x1 in range(xlo + 1, xhi + 1):
        if ext[x1 - 1] is None and best[x1 - 1] < best[x1]:
            best[x1], how[x1] = best[x1 - 1], ("skip", x1 - 1)
        t, b = VH, 0
        same = True
        for x0 in range(x1 - 1, xlo - 1, -1):
            e = ext[x0]
            if e is None:
                break
            t, b = min(t, e[0]), max(b, e[1])
            if cols[x0] != cols[x1 - 1]:
                same = False
            c = best[x0] + (x1 - x0) * (b - t) + BC
            if c < best[x1]:
                best[x1], how[x1] = c, ("slice", x0, t, b)
            if same and x1 - x0 >= 2:
                c = best[x0] + (b - t) + BC
                if c < best[x1]:
                    best[x1], how[x1] = c, ("rep", x0, t, b)
    segs = []
    x = xhi
    while x > xlo:
        h = how[x]
        if h is None:
            x -= 1
            continue
        if h[0] != "skip":
            segs.append((h[0], h[1], x, h[2], h[3]))
        x = h[1]
    segs.reverse()
    for kind, x0, x1, t, b in segs:
        if kind == "slice":
            data = bytes(img[y][xx] for y in range(t, b) for xx in range(x0, x1))
            o.copy(Block(data, "slice"), x1 - x0, x0, x1, t, b)
        else:
            o.colrep(Block(cols[x0][t:b], "col"), x0, x1, t, b)
    return any(e and e[1] > FL for e in ext[xlo:xhi])


def far_ops(k):
    img = rgb_img(F.far_view(k))
    o = Ops()
    o.fill(0, W, 0, VH, BLACK)                # the clear (cut below to the view when the station stays above the triangles)
    tri = col_slices(o, img, 0, W)
    if not tri:
        o.ops[0] = ("F", 0, W, 0, FL, BLACK)
    return o.ops, tri, bytes(v for row in img for v in row)


# ---------------------------------------------------------------- the NEAR steps
def Xp(u, s):
    return VPX + u * s


def Yp(v, s):
    return VPY + v * s


def pr(a, b, minw=0):
    """pixel range [round(a), round(b)) of a coordinate range, at least minw pixels (centred) when it is thinner."""
    p, q = int(math.floor(a + 0.5)), int(math.floor(b + 0.5))
    if q - p < minw:
        c = (a + b) / 2.0
        p = int(math.floor(c - minw / 2.0 + 0.5))
        q = p + minw
    return p, q


def xr(u0, u1, s, minw=0):
    return pr(Xp(u0, s), Xp(u1, s), minw)


def yr(v0, v1, s, minw=0):
    return pr(Yp(v0, s), Yp(v1, s), minw)


def vrow(y, s):
    """the unit v of view row y's centre."""
    return (y + 0.5 - VPY) / s


def put_rows(col, v0, v1, s, c, minw=1):
    a, b = yr(v0, v1, s, minw)
    for y in range(max(0, a), min(VH, b)):
        col[y] = c


def seam_ys(which):
    """the drum's circumferential seams (units): "all" = at every mouth (the recess), "third" = every third (across the ring)."""
    out = []
    for j in range(NJ + 1):
        if which == "all" or j % 3 == 1:
            yy = DRUM_R * math.sin(math.radians((j + 0.5) * PITCH))
            out += [-yy, yy]
    return out


def drum_col(s, shade, seams):
    """one profile column of the hangar drum: shade = a band's front-lit ramp shift (1 rim, 2 middle, 3 recess: the mock's
    front_at) or a fixed colour (the grooves / lips / ends); seams None / "third" / "all" (6 units, S1, once they are THIN px)."""
    col = bytearray([BLACK]) * VH
    for y in range(VH):
        v = vrow(y, s)
        if abs(v) < DRUM_R:
            col[y] = PAL["S%d" % F.front_k(v / DRUM_R, shade)] if isinstance(shade, int) else PAL[shade]
    if seams and 6 * s >= THIN:
        for yy in seam_ys(seams):
            put_rows(col, yy - 3, yy + 3, s, PAL["S1"])
    return bytes(col)


def drum_keys(s):
    """the drum's view columns -> (shade, seams), as the mock paints it: the five bands, then the band grooves (S0, 20 units, at
    least 1 px) and lips (S5, 6 units, once THIN), the ends (S0, 18 units, at least 1 px; no seams), the seams by the column's
    centre (the recess's at every mouth between its grooves, else every third ring). -> (x0, x1, {x: key})"""
    cx, hl = DRUM_C, DRUM_HL
    xa, xb = xr(cx - hl, cx + hl, s)
    a, b = max(0, xa), min(W, xb)
    segs = ((-RIM_IN, 1), (-REC, 2), (REC, 3), (RIM_IN, 2), (hl + 1, 1))
    keys = {}
    for x in range(a, b):
        u = (x + 0.5 - VPX) / s - cx
        sh = next(v for u1, v in segs if u < u1)
        se = None if (u < -hl + 18 or u >= hl - 18) else "all" if -REC + 10 <= u < REC - 10 else "third"
        keys[x] = [sh, se]

    def over(u0, u1, colour, end=False):
        p, q = xr(cx + u0, cx + u1, s, 1)
        for x in range(max(a, p), min(b, q)):
            keys[x][0] = colour
            if end:
                keys[x][1] = None
    for xs in (-RIM_IN, -REC, REC, RIM_IN):
        over(xs - 10, xs + 10, "S0")
        if 6 * s >= THIN:
            over(*((xs + 10, xs + 16) if xs < 0 else (xs - 16, xs - 10)), "S5")
    over(-hl, -hl + 18, "S0", True)
    over(hl - 18, hl, "S0", True)
    return a, b, {x: tuple(v) for x, v in keys.items()}


def hatch_profiles(s):
    """the hatches' rows (all hatch rows of a drum: x +-430 / +-680), as two columns, 0 = transparent: the frame (S2, the S5 top)
    and the inside (S2 frame rows, the inner colour, the S5 top)."""
    fr = bytearray(VH)
    inn = bytearray(VH)
    for j in range(-NJ, NJ + 1, 2):
        a = PITCH * (j + 0.5)
        sy = math.cos(math.radians(a))
        cy = -DRUM_R * math.sin(math.radians(a))
        h = max(2, int(60 * sy))
        y0, y1 = yr(cy - h, cy + h, s, 1)
        for y in range(max(0, y0), min(VH, y1)):
            fr[y] = inn[y] = PAL["S2"]
        a0, a1 = yr(cy - h + max(1, h // 4), cy + h - max(1, h // 4), s)
        for y in range(max(0, a0), min(VH, a1)):
            inn[y] = PAL["S1"] if (j // 2) % 2 else PAL["H2"]
        if y1 - y0 >= 2:
            t0, t1 = yr(cy - h, cy - h + max(1, h // 6), s, 1)
            for y in range(max(0, t0), min(VH, t1)):
                fr[y] = inn[y] = PAL["S5"]
    return bytes(fr), bytes(inn)


# the shared tile set: the closed mouth (M2's, unchanged), pre-scaled at a few sizes (resident during the docking)
MOUTH_SIG = (S[10], S[12], S[14], S[16])
_TILES = {}


def nearest(sigs, s):
    return min(range(len(sigs)), key=lambda i: (abs(math.log(sigs[i] / s)), -sigs[i]))


def mouth_tile(i, sg=None):
    """the closed mouth pre-scaled to MOUTH_SIG[i] (resident), or with sg to that scale (a step's own block)."""
    key = ("mouth", i) if sg is None else ("mouth_s", sg)
    if key not in _TILES:
        if sg is None:
            sg = MOUTH_SIG[i]
        w, h = int(round(428 * sg)), int(round(152 * sg))
        data = render_box(-214.0, -76.0 - (h / sg - 152) / 2.0, sg, w, h, closed_chamber)
        _TILES[key] = Block(data, "mouth%d" % i if key[0] == "mouth" else "mouths", w=w)
        _TILES[key].h = h
    return _TILES[key]


def step_mouth(s):
    """the closed-mouth tile for scale s: the nearest resident one when it is within 15 % (steps 10..16), else (17, 18: the
    neighbours beside / above the docking mouth are 113..150 px wide, the largest resident tile 85) one at s itself, uploaded
    with the step only if a closed mouth is in view."""
    i = nearest(MOUTH_SIG, s)
    if abs(math.log(MOUTH_SIG[i] / s)) < 0.15:
        return mouth_tile(i)
    return mouth_tile(None, s)


def all_tiles():
    return [mouth_tile(i) for i in range(len(MOUTH_SIG))]


def stripe_row(s, xa, xb, ya, yb, v0u, phase, w=14):
    """the hazard stripes of a band whose top is at unit v0u: pixel (x, y) -> YEL / BLK by the mock's rule; the colour depends on
    x + 2y only: the row P[i], i = (x - xa) + 2 (y - ya), read with a source line step of 2."""
    n = (xb - xa) + 2 * (yb - ya - 1)
    out = bytearray()
    for i in range(max(1, n)):
        x, y = xa + i, ya
        ux, uy = (x + 0.5 - VPX) / s, (y + 0.5 - VPY) / s
        kk = int(math.floor((ux + (uy - v0u) * 2 + phase) / w))
        out.append(PAL["YEL"] if kk % 2 == 0 else PAL["BLK"])
    return bytes(out)


def stripe_band(o, s, u0, u1, v0, v1, phase, w=14, flat=None):
    """a hazard-striped band (the mock's stripes(u0, v0, u1, v1, phase, w)): its BLK edge rows (2 units), the diagonal stripes
    between as one shear op; below 0.07 (stripes ~1 px) one flat colour (the band's average) instead."""
    xa, xb = xr(u0, u1, s, 1)
    ya, yb = yr(v0, v1, s, 1)
    if s < 0.07:
        o.fill(xa, xb, ya, yb, flat)
        return
    rows = [y for y in range(ya, yb)]
    edge = [y for y in rows if not (v0 + 2 <= vrow(y, s) < v1 - 2)]
    mid = [y for y in rows if y not in edge]
    for y in edge:
        o.fill(xa, xb, y, y + 1, PAL["BLK"])
    if mid:
        m0, m1 = mid[0], mid[-1] + 1
        o.shear(Block(stripe_row(s, xa, xb, m0, m1, v0, phase, w), "stripes"), xa, xb, m0, m1)


def stripe_flat():
    """the average of the hazard stripes (YEL / BLK half and half), snapped."""
    a, b = hexc(RGB["YEL"]), hexc(RGB["BLK"])
    return snap(tuple((p + q) // 2 for p, q in zip(a, b)))


def chevron_tile(s):
    """the chevron (the mock's chevron(-280, 1), filled crisp in screen space like its lit ones) at scale s: AMBD on 0, and where it
    lands (x0, y0); the other chevrons are the same tile moved / mirrored."""
    pts = [(Xp(-280 + x, s), Yp(y, s)) for x, y in ((-24, -40), (-8, -40), (22, 0), (-8, 40), (-24, 40), (6, 0))]
    cells = set()
    ys = [p[1] for p in pts]
    for y in range(int(min(ys)) - 1, int(max(ys)) + 2):
        yc = y + 0.5
        xs = []
        for i in range(6):
            (xa, ya), (xb, yb) = pts[i], pts[(i + 1) % 6]
            if (ya <= yc < yb) or (yb <= yc < ya):
                xs.append(xa + (yc - ya) * (xb - xa) / (yb - ya))
        xs.sort()
        for a, b in zip(xs[::2], xs[1::2]):
            for x in range(int(math.ceil(a - 0.5)), int(math.ceil(b - 0.5))):
                cells.add((x, y))
    if not cells:
        cells.add((int(sum(p[0] for p in pts) / 6), int(sum(p[1] for p in pts) / 6)))
    x0, x1 = min(c[0] for c in cells), max(c[0] for c in cells) + 1
    y0, y1 = min(c[1] for c in cells), max(c[1] for c in cells) + 1
    data = bytearray((x1 - x0) * (y1 - y0))
    for x, y in cells:
        data[(y - y0) * (x1 - x0) + x - x0] = PAL["AMBD"]
    return Block(bytes(data), "chevron", w=x1 - x0), x0, y0, y1 - y0


def near_ops(k):
    """step k (10..23): the ops, and for a hybrid step the side picture with its column ranges (for the preview's check)."""
    s = S[k]
    o = Ops()
    cx, hl = DRUM_C, DRUM_HL
    dxa, dxb, keys = drum_keys(s)
    sides = [r for r in ((0, dxa), (dxb, W)) if r[0] < r[1]]
    # ---- the clears: the side columns, the rows above / below the drum
    col0 = drum_col(s, 3, None)
    rows = [y for y in range(VH) if col0[y] != BLACK]
    ya, yb = (rows[0], rows[-1] + 1) if rows else (0, 0)
    for x0, x1 in sides:
        o.fill(x0, x1, 0, VH, BLACK)
    if dxa < dxb:
        o.fill(dxa, dxb, 0, ya, BLACK)
        o.fill(dxa, dxb, yb, VH, BLACK)
    # ---- the drum's bands: one profile column per run of equal columns
    blks = {}
    x = dxa
    while x < dxb:
        key = keys[x]
        e = x
        while e < dxb and keys[e] == key:
            e += 1
        if key not in blks:
            blks[key] = Block(drum_col(s, *key), "drum")
        o.colrep(blks[key], x, e)
        x = e
    # ---- the hatches on the middle bands (two transparent profile columns: frame, inside)
    hfr, hin = hatch_profiles(s)
    hfrb, hinb = Block(hfr, "hatchf"), Block(hin, "hatchi")
    for sx in (-(RIM_IN + REC) / 2, (RIM_IN + REC) / 2):
        xa = cx + sx - 110
        i0, i1 = xr(xa + 8, xa + 212, s, 1)
        f0, f1 = xr(xa, xa + 220, s, 1)
        if i0 > f0:
            o.colrep(hfrb, f0, i0, mode=1)
        o.colrep(hinb, i0, i1, mode=1)
        if f1 > i1:
            o.colrep(hfrb, i1, f1, mode=1)
    # ---- the hazard-striped outer rims
    stripe_band(o, s, cx - hl + 18, cx - hl + 58, -DRUM_R + 60, DRUM_R - 60, 0, flat=stripe_flat())
    stripe_band(o, s, cx + hl - 58, cx + hl - 18, -DRUM_R + 60, DRUM_R - 60, 5, flat=stripe_flat())
    # ---- the two columns of closed mouths (the shared tile; foreshortened: its middle rows left out), far ones first
    mt = step_mouth(s)
    for ci, dx in enumerate(COL_DX):
        a0 = COL_A0[ci]
        js = [j for j in range(-NJ - 1, NJ + 2) if abs(PITCH * (j + a0)) <= 85]
        for j in sorted(js, key=lambda j: -abs(j + a0)):
            if ci == DOCK_C and j == 0:
                continue
            a = PITCH * (j + a0)
            sy = math.cos(math.radians(a))
            cyp = Yp(-DRUM_R * math.sin(math.radians(a)), s)
            ht = max(1, int(round(mt.h * sy)))
            top = (ht + 1) // 2
            y0 = int(math.floor(cyp - ht / 2.0 + 0.5))
            x0 = int(math.floor(Xp(cx + dx, s) - mt.w / 2.0 + 0.5))
            if y0 + ht <= 0 or y0 >= VH or x0 + mt.w <= 0 or x0 >= W:
                continue
            o.copy(mt, mt.w, x0, x0 + mt.w, y0, y0 + top)
            if ht > top:
                o.copy(mt, mt.w, x0, x0 + mt.w, y0 + top, y0 + ht, sy=mt.h - (ht - top))
    # ---- the open docking mouth (the right column, on the axis)
    open_mouth(o, k, s)
    # ---- the chevrons (unlit AMBD; the chase's lit one(s) ANDed with $FE = AMB), mirrored on the right
    if s >= 0.035:
        ct, cx0, cy0, ch = chevron_tile(s)
        lit = k % len(CHEV_X)
        for i, cxu in enumerate(CHEV_X):
            dx = int(round((cxu - CHEV_X[0]) * s))
            andm = 0xFE if (i == lit or s < 0.08) else 0xFF
            x0 = cx0 + dx
            o.copy(ct, ct.w, x0, x0 + ct.w, cy0, cy0 + ch, mode=1, andm=andm)
            xm0 = (W - 1) - (x0 + ct.w - 1)                     # the mirror (about the pixel edge 168)
            o.copy(ct, ct.w, xm0, xm0 + ct.w, cy0, cy0 + ch, mode=1, xs=-1, andm=andm, sx=ct.w - 1)
    # ---- the running lights over the drum's columns (the drum rims' amber ones; the others are in the side picture)
    for lx, ly, cn, blink in F.LIGHTS:
        if blink == 1 and k % 2 == 1 or blink == 2 and k % 2 == 0:
            continue
        sz = 1 if s < 0.2 else 2
        px0 = int(VPX + lx * s - sz / 2.0 + 0.5)
        py0 = int(Yp(ly, s) - sz / 2.0 + 0.5)
        if dxa <= px0 < dxb:
            o.fill(px0, px0 + sz, py0, py0 + sz, PAL[cn])
    # ---- HYBRID: the columns beside the drum = the mock's own picture there (column slices)
    side = None
    if sides:
        img = rgb_img(F.side_view(k, VPY))
        for x0, x1 in sides:
            col_slices(o, img, x0, x1)
        side = (img, sides)
    return o.ops, side


def open_mouth(o, k, s):
    """the docking mouth: frame bands, hazard rims, the three rings, the inside (the dot's pink while it is small, then the tube),
    the guide lights."""
    fx0, fx1 = xr(-214, 214, s, 1)
    for v0, v1, c in ((-76, -76 + 152 / 6.0, "H6"), (-76 + 152 / 6.0, 0, "H5"), (0, 76 - 152 / 6.0, "H4"), (76 - 152 / 6.0, 76, "H3")):
        o.fill(fx0, fx1, *yr(v0, v1, s, 1), PAL[c])
    ph = (DOCK_C * 3 + 0) * 7 % 28                        # the docking mouth's stripe phase (the mock's v11 chamber phase)
    stripe_band(o, s, -214, 214, -76, -62, ph, flat=stripe_flat())
    stripe_band(o, s, -214, 214, 62, 76, (ph + 14) % 28, flat=stripe_flat())
    for hx, hy, c in ((190, 58, "H0"), (182, 52, "P0"), (175, 47, "P1")):
        o.fill(*xr(-hx, hx, s, 1), *yr(-hy, hy, s, 1), PAL[c])
    mx0, mx1 = xr(-MW, MW, s, 1)
    my0, my1 = yr(-MH, MH, s, 1)
    if 2 * MW * s < 14:
        o.fill(mx0, mx1, my0, my1, PAL["P2"])
    elif k <= 16:
        data = bytes(tube_index(s, x, y) for y in range(my0, my1) for x in range(mx0, mx1))
        o.copy(Block(data, "tube"), mx1 - mx0, mx0, mx1, my0, my1)
    elif k <= 21:
        assert mx0 + mx1 == W
        hw = W // 2 - mx0
        cy0, cy1 = max(0, my0), min(VH, my1)
        data = bytes(tube_index(s, x, y) for y in range(cy0, cy1) for x in range(mx0, W // 2))
        blk = Block(data, "tubeL", w=hw)
        o.copy(blk, hw, mx0, W // 2, cy0, cy1)
        o.copy(blk, hw, W // 2, mx1, cy0, cy1, xs=-1, sx=hw - 1)
    else:
        o.tube(mx0, mx1, my0, my1)
    if s >= 0.09:
        n = len(GUIDE_X) // 2
        on = k % (n + 1)
        for gi, gx in enumerate(GUIDE_X):
            kk = min(gi, len(GUIDE_X) - 1 - gi)
            col = PAL["WHT"] if kk == on else PAL["H4"]
            for gy in GUIDE_Y:
                x0, y0, x1, y1 = Xp(gx - 4, s), Yp(gy - 4, s), Xp(gx + 4, s), Yp(gy + 4, s)
                xa, xb = int(math.floor(x0 + 0.5)), max(int(math.floor(x0 + 0.5)) + 1, int(math.floor(x1 + 0.5)))
                ya, yb = int(math.floor(y0 + 0.5)), max(int(math.floor(y0 + 0.5)) + 1, int(math.floor(y1 + 0.5)))
                o.fill(xa, xb, ya, yb, col)


def op_rect(op):
    k = op[0]
    if k == "F" or k == "T":
        return op[1:5]
    return op[3:7] if k == "C" else op[2:6]


def opaque(op):
    k = op[0]
    return k in "FST" or (k == "C" and op[9] == 0) or (k == "R" and op[7] == 0)


def sub_rect(r, o):
    x0, x1, y0, y1 = r
    a0, a1, b0, b1 = o
    if a1 <= x0 or a0 >= x1 or b1 <= y0 or b0 >= y1:
        return [r]
    out = []
    if b0 > y0:
        out.append((x0, x1, y0, b0))
    if b1 < y1:
        out.append((x0, x1, b1, y1))
    m0, m1 = max(y0, b0), min(y1, b1)
    if a0 > x0:
        out.append((x0, a0, m0, m1))
    if a1 < x1:
        out.append((a1, x1, m0, m1))
    return out


def frag(op, r):
    """op cut to the rectangle r (inside it)."""
    fx0, fx1, fy0, fy1 = r
    k = op[0]
    if k == "F":
        return ("F", fx0, fx1, fy0, fy1, op[5])
    if k == "T":
        return ("T", fx0, fx1, fy0, fy1)
    if k == "C":
        _, blk, stride, x0, x1, y0, y1, sx, sy, mode, xs, andm = op
        return ("C", blk, stride, fx0, fx1, fy0, fy1, sx + xs * (fx0 - x0), sy + fy0 - y0, mode, xs, andm)
    if k == "R":
        _, blk, x0, x1, y0, y1, sy, mode = op
        return ("R", blk, fx0, fx1, fy0, fy1, sy + fy0 - y0, mode)
    _, blk, x0, x1, y0, y1, sstep, so = op
    return ("S", blk, fx0, fx1, fy0, fy1, sstep, so + (fx0 - x0) + sstep * (fy0 - y0))


def occlude(ops, gain=1500, maxfrag=6):
    """drop what later opaque ops cover: an op wholly hidden goes, one mostly hidden is cut into the pieces that show (when that
    saves at least `gain` pixels and needs at most `maxfrag` pieces). Blitter time, not looks: the picture stays the same."""
    occ = []
    out = []
    for op in reversed(ops):
        r = op_rect(op)
        pieces = [r]
        for o in occ:
            nxt = []
            for p in pieces:
                nxt += sub_rect(p, o)
            pieces = nxt
            if not pieces or len(pieces) > 64:
                break
        area = (r[1] - r[0]) * (r[3] - r[2])
        if not pieces:
            pass
        elif len(pieces) <= maxfrag and area - sum((p[1] - p[0]) * (p[3] - p[2]) for p in pieces) >= gain:
            out += [frag(op, p) for p in reversed(pieces)]
        else:
            out.append(op)
        if opaque(op):
            occ.append(r)
    out.reverse()
    return out


# ---------------------------------------------------------------- ops -> BCBs
def targets(x0, x1, y0, y1):
    """split a view rectangle: ('buf', x0, x1, y0, y1) for lines < FL, ('tri', box, x0, x1, y0, y1) for the boxes below."""
    out = []
    if y0 < FL:
        out.append(("buf", x0, x1, y0, min(y1, FL)))
    if y1 > FL:
        for box, (b0, b1) in enumerate(((0, TBW), (TRX, W))):
            a, b = max(x0, b0), min(x1, b1)
            if a < b:
                out.append(("tri", box, a, b, max(y0, FL), y1))
    return out


def dest_of(t, fb, scr):
    if t[0] == "buf":
        _, a, b, ya, yb = t
        return fb + ya * BSTEP + a, BSTEP, a, b, ya, yb
    _, box, a, b, ya, yb = t
    return scr[box] + (ya - FL) * TBW + a - (0 if box == 0 else TRX), TBW, a, b, ya, yb


def bcb_fill(dst, dstep, w, h, c):
    b = bytearray(G.bcb(dst, dstep, 1, dst, dstep, 1, w, h, 0x08))
    b[15], b[16] = 0x00, c
    return bytes(b)


def ops_bcbs(ops, fb, scr, addr):
    """the ops' BCBs (NEXT set) for display buffer fb; addr(blk) = the block's VRAM address. -> (bytes, count, cost)"""
    out = bytearray()
    cost = 0
    for op in ops:
        kind = op[0]
        if kind == "F":
            _, x0, x1, y0, y1, c = op
            for t in targets(x0, x1, y0, y1):
                dst, dstep, a, b, ya, yb = dest_of(t, fb, scr)
                out += bcb_fill(dst, dstep, b - a, yb - ya, c)
                cost += (b - a) * (yb - ya) + 40
            continue
        if kind == "T":
            _, x0, x1, y0, y1 = op
            for t in targets(x0, x1, y0, y1):
                dst, dstep, a, b, ya, yb = dest_of(t, fb, scr)
                if t[0] == "buf":
                    src = G.TB_BUF + ya * G.STEP + a
                else:
                    box = t[1]
                    e = ya - FL
                    src = G.TB_BUF + (e + box * TRN) * G.STEP + G.TB_PAD + a - (0 if box == 0 else TRX)
                out += G.bcb(src, G.STEP, 1, dst, dstep, 1, b - a, yb - ya, 0x08)
                cost += 2 * (b - a) * (yb - ya) + 40
            continue
        if kind == "C":
            _, blk, stride, x0, x1, y0, y1, sx, sy, mode, xs, andm = op
        elif kind == "R":
            _, blk, x0, x1, y0, y1, sy, mode = op
        else:
            _, blk, x0, x1, y0, y1, sstep, so = op
        base = addr(blk)
        for t in targets(x0, x1, y0, y1):
            dst, dstep, a, b, ya, yb = dest_of(t, fb, scr)
            if kind == "C":
                src = base + (sy + ya - y0) * stride + sx + xs * (a - x0)
                e = bytearray(G.bcb(src, stride, xs, dst, dstep, 1, b - a, yb - ya, 0x08 | mode))
                e[15] = andm
            elif kind == "R":
                src = base + sy + (ya - y0)
                e = bytearray(G.bcb(src, 1, 0, dst, dstep, 1, b - a, yb - ya, 0x08 | mode))
            else:
                src = base + so + (a - x0) + sstep * (ya - y0)
                e = bytearray(G.bcb(src, sstep, 1, dst, dstep, 1, b - a, yb - ya, 0x08))
            out += e
            cost += 2 * (b - a) * (yb - ya) + 40
    return bytes(out), len(out) // 21, cost


def tri_list(src_l, src_r, last_ctrl):
    """the window triangles: the scratch boxes (or the masks) -> DB_IMG, mode 1 (0 transparent); 2 BCBs (42 bytes)."""
    return (G.bcb(src_l, TBW, 1, G.DB_IMG, W, 1, TBW, TRN, 0x09)
            + G.bcb(src_r, TBW, 1, G.DB_IMG + TRX, W, 1, TBW, TRN, last_ctrl))


def window_mask(box):
    m = bytearray(TBW * TRN)
    for e in range(TRN):
        for c in range(TBW):
            x = c + (0 if box == 0 else TRX)
            if e < G.TRI_ROWS[x]:
                m[e * TBW + c] = 0xFF
    return bytes(m)


def step_list(k, ops, tri, scr, masks, addr):
    """step k's list (after the 42-byte prefix): the ops, the scratch ANDed with the masks, the pillars, the score."""
    fb = BUF[k & 1]
    body, n, cost = ops_bcbs(ops, fb, scr, addr)
    if tri:
        for box in range(2):
            body += G.bcb(masks[box], TBW, 1, scr[box], TBW, 1, TBW, TRN, 0x08 | 4)
            cost += 3 * TBW * TRN + 40
    tail = G.ph_pillars(fb, BSTEP, 0, FL, -G.FOFF, last=False) + G.score_bcb(fb, BSTEP)
    out = bytearray(body + tail)
    assert out[-1] & 0x08 == 0 and len(out) % 21 == 0
    cost += 2 * 3000 + 200
    return bytes(out), cost


# ---------------------------------------------------------------- VRAM allocation (static, at build time)
class Mem:
    """free VRAM as intervals [a, b) with the step after whose drawing they are free ('avail'); placing an item of step k marks its
    bytes busy until step k is drawn (k), a resident item for ever."""
    FOREVER = 1000

    def __init__(self, regions):
        self.iv = sorted([a, b, av] for a, b, av in regions)

    def place(self, n, until, align=1):
        best = None
        for a0, _, _ in self.iv:
            p = (a0 + align - 1) // align * align
            e = p + n
            reg = [r for r in REGIONS if r[0] <= p < r[1]]
            if not reg or e > reg[0][1]:
                continue
            w = max(av for a, b, av in self.iv if a < e and b > p)
            cand = (w, p)
            if best is None or cand < best:
                best = cand
        assert best is not None, ("no VRAM for", n)
        w, p = best
        self._mark(p, p + n, until)
        return p, w

    def _mark(self, p, e, until):
        out = []
        for a, b, av in self.iv:
            if b <= p or a >= e:
                out.append([a, b, av])
                continue
            if a < p:
                out.append([a, p, av])
            out.append([max(a, p), min(b, e), until])
            if b > e:
                out.append([e, b, av])
        self.iv = sorted(out)


# ---------------------------------------------------------------- the whole build
def build():
    steps = {}
    for k in range(K_FAR0, K_NEAR0):
        ops, tri, img = far_ops(k)
        steps[k] = dict(ops=ops, tri=tri, ref=img)
    for k in range(K_NEAR0, K_LAST + 1):
        ops, side = near_ops(k)
        steps[k] = dict(ops=occlude(ops), tri=True, ref=None, raw=ops, side=side)
    mem = Mem(REGIONS)
    res = []                                   # resident: (name, addr, data or None)
    masks = []
    for box in range(2):
        a, _ = mem.place(TBW * TRN, Mem.FOREVER)
        masks.append(a)
        res.append(("mask%d" % box, a, window_mask(box)))
    scr = []
    for box in range(2):
        a, _ = mem.place(TBW * TRN, Mem.FOREVER)
        scr.append(a)
    tri_a, _ = mem.place(42, Mem.FOREVER)
    res.append(("trilist", tri_a, tri_list(scr[0], scr[1], 0x01)))
    for b in range(2):
        x = G.S8.LEAD + G.ph_seg(FL, BUF[b], BSTEP, 2, G.TB_PRIO) + G.ph_tail()     # (SHIFT8: genhr's lead-in first)
        assert len(x) <= 0x40
        res.append(("xdl%d" % b, XDL[b], x))
    tiles = all_tiles()
    for t in tiles:
        t.addr, _ = mem.place(len(t), Mem.FOREVER)
        res.append((t.name, t.addr, t.data))
    groups = [dict(k=None, items=[(a, d) for _, a, d in res], wait=0)]
    info = {}
    for k in range(K_FAR0, K_LAST + 1):
        st = steps[k]
        blocks = []
        seen = set()
        for op in st["ops"]:
            if op[0] in "CRS":
                blk = op[1]
                if blk.data is not None and blk.addr is None and id(blk) not in seen and blk not in tiles:
                    seen.add(id(blk))
                    blocks.append(blk)
        # dedup identical block contents within the step
        uniq = {}
        for blk in blocks:
            if blk.data in uniq:
                blk.alias = uniq[blk.data]
            else:
                uniq[blk.data] = blk
                blk.alias = None
        ulist = [b for b in blocks if b.alias is None]
        lst0, _ = step_list(k, st["ops"], st["tri"], scr, masks, lambda b: 0)
        n_list = 42 + len(lst0)
        waits = []
        la, w = mem.place(n_list, k)
        waits.append(w)
        for blk in sorted(ulist, key=lambda b: -len(b)):
            blk.addr, w = mem.place(len(blk), k)
            waits.append(w)

        def addr(b):
            if b.addr is None and getattr(b, "alias", None) is not None:
                return b.alias.addr
            return b.addr
        lst, cost = step_list(k, st["ops"], st["tri"], scr, masks, addr)
        assert len(lst) + 42 == n_list
        pre = tri_list(scr[0], scr[1], 0x09)
        items = [(la, pre + lst)] + [(b.addr, b.data) for b in ulist]
        wait = max(waits)
        assert wait < k, (k, wait)
        groups.append(dict(k=k, items=items, wait=wait))
        st.update(list=la + 42, cost=cost, nbcb=len(lst) // 21, data=sum(len(b) for b in ulist), lbytes=n_list, wait=wait)
        info[k] = st
    # linear RAM and chunks
    lin = bytearray()
    chunks = []
    ends = []
    for g in groups:
        for vram, data in g["items"]:
            o = 0
            while o < len(data):
                n = min(MS_CH, len(data) - o, 0x1000 - ((vram + o) & 0xFFF))
                lo = len(lin)
                room = 0x10000 - (lo & 0xFFFF)
                if room < n:
                    lin += bytes(room)
                    lo = len(lin)
                chunks.append((vram + o, lo, n))
                lin += data[o:o + n]
                o += n
        ends.append(len(chunks))
    # checks: every uploaded byte lies in a free region (or the XDL homes), no two uploaded items of overlapping life collide
    for g in groups:
        for vram, data in g["items"]:
            e = vram + len(data)
            ok = any(a <= vram and e <= b for a, b, _ in REGIONS) or (vram in XDL and len(data) <= 0x40)
            assert ok, hex(vram)
    for b in range(2):
        assert BUF[b] + (FL - 1) * BSTEP + W <= BUF[b] + 0x10000
        assert all(not (a <= BUF[b] < e) for a, e, _ in REGIONS)
    return dict(steps=info, groups=groups, lin=bytes(lin), chunks=chunks, ends=ends, masks=masks, scr=scr, tri=tri_a,
                tiles=tiles, res=res)


def write_inc(r, path):
    L = ["; build/hrms.inc - mship.py (the mothership docking): ms.s's tables. Do not edit.\n"]
    L.append(f"MS_K0 = {K_FAR0}\nMS_KN = {K_LAST}\nMS_NCH = {len(r['chunks'])}\nMS_NG = {len(r['groups'])}\n")
    L.append(f"MS_TRIL = ${r['tri']:05X}\n")
    L.append("ms_ch:                          ; chunks: VRAM address (3), linear source (3), bytes (2)\n")
    for v, o, n in r["chunks"]:
        a = MS_LIN + o
        L.append(f"        .byte ${v & 255:02X}, ${v >> 8 & 255:02X}, ${v >> 16:02X}, ${a & 255:02X}, ${a >> 8 & 255:02X}, ${a >> 16:02X}, "
                 f"${n & 255:02X}, ${n >> 8:02X}\n")
    L.append("ms_gend:                        ; per group (0 = resident, 1.. = steps MS_K0..): the chunk count after it (word)\n")
    L.append("        .word " + ", ".join(str(e) for e in r["ends"]) + "\n")
    L.append("ms_gwait:                       ; per group: upload only once this step's list has run (its VRAM is free)\n")
    L.append("        .byte " + ", ".join(str(g["wait"]) for g in r["groups"]) + "\n")
    L.append("ms_lst:                         ; per step 0..MS_KN: its list's VRAM address (3; the prefix 42 below), flags (bit 0: triangles)\n")
    for k in range(K_LAST + 1):
        st = r["steps"].get(k)
        if st is None:
            L.append("        .byte 0, 0, 0, 0\n")
        else:
            a = st["list"]
            L.append(f"        .byte ${a & 255:02X}, ${a >> 8 & 255:02X}, ${a >> 16:02X}, {1 if st['tri'] else 0}     ; step {k}\n")
    L.append("ms_xdl:                         ; the display buffers' XDLs (buffer 0 = even steps, 1 = odd)\n")
    for x in XDL:
        L.append(f"        .faraddr ${x:05X}\n")
    names = NAMES + ["K"]
    L.append(f"MS_NPAL = {len(names)}\nms_pal_t:                       ; palette 2: index, R, G, B\n")
    for n in names:
        c = hexc(RGB[n]) if n != "K" else (0, 0, 0)
        L.append(f"        .byte {PAL[n]}, ${c[0]:02X}, ${c[1]:02X}, ${c[2]:02X}     ; {n}\n")
    gm = bytearray()
    for kk in range(G.GW_FULL // 2 + 1):        # the growth's width / 2 -> its step (genhr gw_blob's map), 0 none
        gm.append(max([i for i, u in enumerate(G.GW_U, 1) if u <= 2 * kk] or [0]))
    L.append(f"MS_GWFULL = {G.GW_FULL}\nms_gmap:                        ; the growth: width / 2 -> its step 1..13 (genhr GW_U)\n")
    L.append("        .byte " + ", ".join(str(v) for v in gm) + "\n")
    open(path, "w").write("".join(L))


def report(r, out=sys.stdout):
    p = lambda *a: print(*a, file=out)
    p("mship.py: steps %d..%d; display buffers $%05X / $%05X; resident:" % (K_FAR0, K_LAST, BUF[0], BUF[1]))
    for name, a, d in r["res"]:
        p("  %-8s $%05X %6d" % (name, a, len(d) if d else 0))
    p("  scratch  $%05X / $%05X (2 x %d, not uploaded)" % (r["scr"][0], r["scr"][1], TBW * TRN))
    tot = 0
    far = near = 0
    for k, st in sorted(r["steps"].items()):
        n = st["data"] + st["lbytes"]
        tot += n
        if k < K_NEAR0:
            far += n
        else:
            near += n
        p("  step %2d s %.4f  list %5d B (%3d BCBs)  data %6d B  wait %2d  blit ~%4d lines  list $%05X" % (
            k, S[k], st["lbytes"], st["nbcb"], st["data"], st["wait"], st["cost"] // 520, st["list"]))
    resb = sum(len(d) for _, _, d in r["res"] if d)
    p("  far %d B, near %d B, resident %d B, total uploaded %d B; linear %d B, %d chunks" % (
        far, near, resb, tot + resb, len(r["lin"]), len(r["chunks"])))


def preview(r, d):
    os.makedirs(d, exist_ok=True)
    tpal, tglow = G.tb_palette(G.atari_rgb())
    vec = G.gw_vectors()
    col = dict(IRGB)
    for i, v in vec.items():
        col[i] = tuple(v[0:3])
    px = G.tb_px()
    timg = [[px(n, x) for x in range(W)] for n in range(VH)]
    for k, st in sorted(r["steps"].items()):
        img = simulate(st["ops"], timg)
        if st["ref"] is not None:
            assert img == st["ref"], ("far step %d: the ops do not draw the image" % k)
        if st.get("raw") is not None:
            assert img == simulate(st["raw"], timg), ("near step %d: occlude() changed the picture" % k)
        if st.get("side") is not None:                  # hybrid: the side columns are the mock's picture exactly
            simg, ranges = st["side"]
            for x0, x1 in ranges:
                for y in range(VH):
                    assert all(img[y * W + x] == simg[y][x] for x in range(x0, x1)), ("hybrid step %d: side" % k)
        out = bytearray(b"P6\n%d %d\n255\n" % (W, VH))
        for v in img:
            out += bytes(col.get(v, (255, 0, 255)))
        open(os.path.join(d, "ms%02d.ppm" % k), "wb").write(out)
    with open(os.path.join(d, "report.txt"), "w") as f:
        report(r, f)


def main():
    r = build()
    os.makedirs(os.path.join(HERE, "build"), exist_ok=True)
    open(os.path.join(HERE, "build", "dkship.bin"), "wb").write(r["lin"])
    write_inc(r, os.path.join(HERE, "build", "hrms.inc"))
    report(r)
    if len(sys.argv) > 1:
        preview(r, sys.argv[1])


if __name__ == "__main__":
    main()
