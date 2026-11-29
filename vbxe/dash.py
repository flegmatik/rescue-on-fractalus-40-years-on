"""
dash.py - the flight dashboard image (overlay rows 122..207, 86 rows x 336), as RGB.

Pure Python, no anti-aliasing.  Local y = overlay row - 122 (mockup.py y - 122).
dash_rgb() -> 86 rows of 336 entries: (r, g, b) tuples, or WINDOW for the window
triangles (pixels above the wings' top edges; genhr.py fills them with the
landscape's terrain index).  The centre console's instruments are copied from the
old cockpit image (no longer: cockpit v4 C3 draws all instruments here).
ah_window() / ah_symbol() -> the AH's live window rows and its fixed overlay (symbol, pitch marks).  Run as a script: writes dash.ppm (1x) to argv[1].
"""
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
W, H = 336, 86
WINDOW = "window"
BLACK = (0, 0, 0)
AMBER = (0xFF, 0xB0, 0x4A)
AMBER2 = (0xC0, 0x78, 0x28)

# --- fonts (mockup.py): 5x7 and 3x5
G = """
A .###. #...# #...# ##### #...# #...# #...#
B ####. #...# #...# ####. #...# #...# ####.
D ####. #...# #...# #...# #...# #...# ####.
E ##### #.... #.... ####. #.... #.... #####
H #...# #...# #...# ##### #...# #...# #...#
L #.... #.... #.... #.... #.... #.... #####
N #...# ##..# #.#.# #..## #...# #...# #...#
P ####. #...# #...# ####. #.... #.... #....
R ####. #...# #...# ####. #.#.. #..#. #...#
S .#### #.... #.... .###. ....# ....# ####.
T ##### ..#.. ..#.. ..#.. ..#.. ..#.. ..#..
W #...# #...# #...# #.#.# #.#.# ##.## #...#
Y #...# #...# .#.#. ..#.. ..#.. ..#.. ..#..
. ..... ..... ..... ..... ..... ..##. ..##.
0 .###. #...# #..## #.#.# ##..# #...# .###.
1 ..#.. .##.. ..#.. ..#.. ..#.. ..#.. .###.
2 .###. #...# ....# ..##. .#... #.... #####
3 .###. #...# ....# ..##. ....# #...# .###.
4 ...#. ..##. .#.#. #..#. ##### ...#. ...#.
5 ##### #.... ####. ....# ....# #...# .###.
G .###. #.... #.... #.### #...# #...# .###.
I .###. ..#.. ..#.. ..#.. ..#.. ..#.. .###.
M #...# ##.## #.#.# #.#.# #...# #...# #...#
O .###. #...# #...# #...# #...# #...# .###.
6 ..##. .#... #.... ####. #...# #...# .###.
8 .###. #...# #...# .###. #...# #...# .###.
9 .###. #...# #...# .#### ....# ...#. .##..
7 ##### ....# ...#. ..#.. .#... .#... .#...
"""
FONT = {r.split()[0]: "".join(r.split()[1:]) for r in G.strip().splitlines()}
FONT[' '] = "." * 35
SM = """
A .#. #.# ### #.# #.#
B ##. #.# ##. #.# ##.
C .## #.. #.. #.. .##
D ##. #.# #.# #.# ##.
E ### #.. ##. #.. ###
F ### #.. ##. #.. #..
G .## #.. #.# #.# .##
H #.# #.# ### #.# #.#
I ### .#. .#. .#. ###
K #.# #.# ##. #.# #.#
L #.. #.. #.. #.. ###
M #.# ### ### #.# #.#
N ##. #.# #.# #.# #.#
O .#. #.# #.# #.# .#.
P ##. #.# ##. #.. #..
R ##. #.# ##. #.# #.#
S .## #.. .#. ..# ##.
T ### .#. .#. .#. .#.
U #.# #.# #.# #.# ###
V #.# #.# #.# #.# .#.
W #.# #.# ### ### #.#
Y #.# #.# .#. .#. .#.
"""
SMF = {r.split()[0]: "".join(r.split()[1:]) for r in SM.strip().splitlines()}
SMF[' '] = "." * 15
for _k, _g in FONT.items():
    assert len(_g) == 35, _k
for _k, _g in SMF.items():
    assert len(_g) == 15, _k


def hexc(s):
    s = s.lstrip("#")
    return tuple(int(s[i:i + 2], 16) for i in (0, 2, 4))


PANEL_STEPS = None


def lerp(c0, c1, t):
    return tuple(int(round(a + (b - a) * t)) for a, b in zip(c0, c1))


def blend(over, under, a):
    return tuple(int(round(o * a + u * (1 - a))) for o, u in zip(over, under))


def grad_steps(c0, c1, n):
    """n quantised steps of a gradient, both ends included."""
    return [lerp(c0, c1, k / (n - 1)) for k in range(n)]


# the HUD chrome (genhr.py HUD_CHROME_RGB / HUD_CHROME_STOPS / HUD_LINE_RGB)
PANEL_STEPS = grad_steps(hexc("#6c7a8c"), hexc("#424c5a"), 6)     # the console panel, by row (6 steps over the 86 rows)
CHROME = ((0xE4, 0xEA, 0xF2), (0xB7, 0xC0, 0xCC), (0x8A, 0x96, 0xA6), (0xD0, 0xD8, 0xE2))
CHROME_STOPS = ((0.0, (0xE4, 0xEA, 0xF2)), (0.5, (0x8A, 0x96, 0xA6)), (1.0, (0xD0, 0xD8, 0xE2)))
LINE_RGB = (0x1C, 0x21, 0x28)


def chrome_at(t):
    """The chrome gradient at t, quantised to the 4 HUD chrome shades (as genhr hud_image)."""
    for (t0, c0), (t1, c1) in zip(CHROME_STOPS, CHROME_STOPS[1:]):
        if t <= t1:
            k = (t - t0) / (t1 - t0)
            want = tuple(a + (b - a) * k for a, b in zip(c0, c1))
            break
    else:
        want = CHROME_STOPS[-1][1]
    return min(CHROME, key=lambda c: math.dist(want, c))


# cockpit v4 (C3): the targeting monitor (mock4.py dashboard(): A tape | scope | E tape, the lock meter under the scope)
MON = (124, 19, 212, 74)                 # the monitor's bezel, outer (inclusive), r 3
TAPE_Y0, TAPE_N = 28, 42                 # the tape wells' rows (local = overlay row - 122)
TAPE_X = (128, 203)                      # A, E: the wells' left x (TAPE_W wide)
TAPE_W = 6
SCOPE = (140, 23, 196, 62)               # the scope's art (grid x 140 + 8k, rows 26 + 8k; brackets; the reticle at (168, 42))
SCOPE_DY = 3                             # the game's 51 x 34 marker box (genhr.py SCREEN) is drawn this many rows lower: its centre
                                         # (168, 39) lands on the reticle (168, 42)
METER = (140, 66)                        # the lock meter: 6 segments of 8 x 4 at x 140 + 10 k
SEG_W, SEG_H, SEG_PITCH = 8, 4, 10

# live readouts (panel.s hdash, drawn into the dashboard on change): geometry and colours
SCR_STEPS = grad_steps(hexc("#06122a"), hexc("#0e2448"), 3)         # the screens' face (3 steps by line)
DIG_RNG = (254, 63)                      # pilot range: one 5 x 7 digit inside the LR monitor, bottom right (rows 63..69 are the plate's screen
                                         # step 2 throughout: one background)
DIG_BG2_ROW = 5                          # ... the glyph row from which panel.s hcell's second background applies (the same colour now)
DIG_ENEMY, DIG_PILOT = (280, 48), (309, 48)   # two 5 x 7 digits (pitch 6) under the ENEMY / PILOT labels; rows
                                         # 48..54 are one screen step (SCR_STEPS[1]: the digits' background)
DIG_ORANGE, DIG_GREEN, DIG_FLASH = hexc("#ff9a50"), hexc("#7fe07a"), hexc("#c8ffc0")
LAMP_DARK = hexc("#2a2226")
# cockpit v4 (C3) colours (mock4.py; merged into the pool's near duplicates: #04080f -> #050608, #ff9683 -> the lamp glint #ffb9ac)
WELL, TICK, GRID = hexc("#050608"), hexc("#5a7aa8"), hexc("#173058")
SEG_DARK, SEG_LIT = hexc("#3a1810"), hexc("#ff5030")
# the four lamps (inner 4 x 3 at x, y): SHLD, LOCK, MSHP, BEAC and their lit colours (the mockup's lamp(): a glint
# of 2 x 1 at the top left, white at 60 %)
LAMP_Y, LAMP_LABEL_Y = 27, 21            # the lamps' inner row and their labels' row (the plates start at row 36; the right pair is the left pair mirrored: x' = 336 - x)
LAMP_POS = ((84, LAMP_Y, hexc("#60ff80")), (102, LAMP_Y, hexc("#5aa0e0")), (336 - 105, LAMP_Y, hexc("#ff5030")), (336 - 87, LAMP_Y, hexc("#60ff80")))


def lamp_glint(c):
    return blend(hexc("#ffffff"), c, 0.6)


# cockpit v4 (C3): the LR fan (mock4.py dashboard()): apex (240, 64), R 34, +-40 degrees, a chrome rim (R + 2, +-45 degrees),
# 9 dotted range rings (every 5 degrees, the pilot's range lit every 2 degrees: live sprites), the cone's edges, the apex
# cockpit v4 (LR in the AH's monitor shape): the fan inside LR_PLATE's interior (x 219..261, rows 28..60), apex at the plate's centre column
# 240 (FAN_FX is the column's left edge + 0.5 so that the dots, rim and cone are symmetric about it), R 27
FAN_CX = 240
FAN_FX, FAN_FY, FAN_R = FAN_CX + 0.5, 69, 27
FAN_HA = math.radians(40)
# the live restore (panel.s blip): BCB 0 restores FAN_BBOX (x0, y0, x1, y1 exclusive; rows 30..52 of the fan) from the pristine copy,
# BCB 1 the apex box APEX_BOX (rows 53..60, x 233..247: the glow, the two lowest rings' and plus' rows) from the pristine / lit sprite;
# the label "LR" (x 222.., rows 55..59) and the digit DIG_RNG (x 254.., rows 53..59) lie outside both (asserted by genhr)
FAN_BBOX = (220, 40, 261, 63)
APEX_BOX = (233, 63, 248, 71)
LR_LABEL = (222, 65)
RING_DIM, RING_LIT, CONE = hexc("#1c3a66"), hexc("#7fb4e8"), AMBER2
FAN_RANGES = 9


def ring_dots(k, step):
    """The pixels of range ring k (1..9), a dot every `step` degrees from -40 to +40 (mock4.py: floor() of the position)."""
    r = k * FAN_R / 9.5
    out = []
    for a10 in range(-40, 41, step):
        a = math.radians(a10)
        out.append((math.floor(FAN_FX + r * math.sin(a)), int(FAN_FY - r * math.cos(a))))
    return out


def blip_xy(rng, o):
    """The blip's centre for range 1..9, bearing offset o = -8..+8 (mock4.py: angle o / 8 * 36 degrees, radius rng * 34 / 9.5)."""
    a = o / 8.0 * math.radians(36)
    r = rng * FAN_R / 9.5
    return math.floor(FAN_FX + r * math.sin(a)), int(round(FAN_FY - r * math.cos(a)))


# the LR pilot-proximity flash: a glow at the V's apex (the cream dot at (240, 51)), 7 x 5: a 5 x 3 core and a 1-px halo
APEX_XY = (237, 66)                      # its top left (centred on the fan's apex, column 240)
APEX_CORE, APEX_HALO = hexc("#fff0c8"), hexc("#c07828")
# the AH's live colours (genhr.py ahbake: 11 baked bank images; the sky is attached to the horizon, 6 steps)
AH_SKY = grad_steps(hexc("#0e2448"), hexc("#2a64a8"), 6)
AH_G0, AH_G1 = hexc("#5a2f17"), hexc("#6b3a1e")      # the ground's stripes (3 rows each, parallel to the horizon)
AH_MARK = hexc("#9aa6b6")                            # (the pitch marks; = the knobs' tick colour)
EXTRA_COLOURS = [AH_G0, AH_G1, AH_MARK] + AH_SKY + [APEX_CORE, APEX_HALO, DIG_ORANGE, DIG_GREEN, DIG_FLASH] + [c for x, y, c in LAMP_POS] + [lamp_glint(c) for x, y, c in LAMP_POS]
_cache = {}

# --- C4: the flight's throttle and L / S / A buttons (panel.s dthr / dbtn draw them live in DB_IMG)
THR_X0, THR_Y0, THR_W, THR_ROWS = 5, 43, 17, 39       # the throttle's live tile: x 5..21, rows 43..81 (grip + shaft + detents)
THR_DET0 = 79                                         # detent k (0..8) at row THR_DET0 - 4k, x 19, 3 px wide for k % 4 == 0 else 2
THR_DET_OFF = hexc("#5a6676")
THR_RED, THR_HI, THR_LO, THR_THUMB = hexc("#b02a20"), hexc("#ff8a70"), hexc("#701810"), hexc("#e0c020")
BTN_X = {"L": 25, "S": 37, "A": 49}
BTN_Y = 61
BTN_X0, BTN_Y0, BTN_W, BTN_H = 23, 59, 37, 11         # the buttons' span (glow rings included): x 23..59, rows 59..69
BTN_PW = 13                                           # one lit patch: x - 2 .. x + 10 (13) x rows 59..69 (11)
BTN_LIT = {"L": hexc("#58b8ff"), "S": hexc("#60ff80"), "A": hexc("#ffb030")}      # (mock4.py: landing, systems on, airlock open)
# --- the booster indicator (2026-11-20; analysis/cockpit-redesign/mock13.py "stripes", approved by the user): while the booster runs,
# the BST guard's hazard stripes and the "BST" label flash (dcr.s draws the tiles into DB_IMG: pristine / on / off phase). The tile:
# the label's cell x 24..36 (mock13 label()) to the guard's right edge x 48, rows 71 (the guard's red edge) .. 80.
BST_X0, BST_Y0, BST_W, BST_H = 24, 71, 25, 10
# (stripes k even, stripes k odd, label). mock13: on #fff060 / #ff5a20 / #ffb04a, off #806010 / #14181e / #8a6a3a; palette 2 has no
# free entry for them (1..90 are the dashboard's, 91..134 the doors' / door camera's / pillars'), so the nearest existing dashboard
# colours are used (genhr.py asserts that the tiles add no colour): #ffd27a, #ff5030 (the MSHP lamp), #ffb04a (AMBER, exact);
# #7e5c26, #14181e (exact), #7e6742.
BST_ON = (hexc("#ffd27a"), hexc("#ff5030"), AMBER)
BST_OFF = (hexc("#7e5c26"), hexc("#14181e"), hexc("#7e6742"))


def throttle_live(cv, t):
    """The throttle at thrust t (0..8; $6F = 8 - t): lit detents k <= t, the shaft, the grip (top row 75 - 4t) with its thumb button."""
    gy = 75 - 4 * t
    for k in range(t + 1):
        cv.rect(19, THR_DET0 - k * 4, 3 if k % 4 == 0 else 2, 1, AMBER)
    for y in range(gy + 7, 81):                          # the shaft (rows below the grip, down to the slot's end)
        cv.rect(11, y, 2, 1, CHROME[1] if (80 - y) % 3 else CHROME[2])      # (stripes anchored at the slot's end, not at the grip: a change redraws only the rows between the old and the new grip)
    for j in range(7):                                   # the grip, rounded
        x0, x1 = (6, 17) if j in (0, 6) else (5, 18)
        cv.hline(x0, x1, gy + j, THR_RED)
    cv.hline(6, 17, gy, THR_HI)
    cv.hline(6, 17, gy + 6, THR_LO)
    cv.rect(16, gy + 2, 2, 3, THR_THUMB)


def button_lit(cv, x, y, label):
    """A lit button's 13 x 11 patch (x - 2.., y - 2..), read from cv with the button unlit: mock4.py button(lit): a 1-px glow
    ring (the corners are left as they are), the bezel, the face, the top highlight, the label."""
    lit = BTN_LIT[label]
    c2 = Canvas()
    c2.px = [list(r) for r in cv.px]
    for j in range(y - 2, y + 9):
        for i in range(x - 2, x + 11):
            edge = i in (x - 2, x + 10) or j in (y - 2, y + 8)
            if edge and not ((i in (x - 2, x + 10)) and (j in (y - 2, y + 8))):
                c2.set(i, j, blend(lit, cv.get(i, j), 0.35))
    c2.rect(x - 1, y - 1, 11, 9, blend(lit, hexc("#14181e"), 0.45))
    c2.rect(x, y, 9, 7, lit)
    c2.hline(x, x + 8, y, blend(hexc("#ffffff"), lit, 0.55))
    c2.stext(label, x + 3, y + 1, blend(hexc("#000000"), lit, 0.7))
    return [[c2.get(i, j) for i in range(x - 2, x + 11)] for j in range(y - 2, y + 9)]


def bst_lit(cv, a, b, lab):
    """A BST tile (BST_H rows of BST_W colours, read from cv with the guard pristine) lit as mock13.py "stripes": the guard's box
    filled #14181e, its stripes k even in colour a, k odd in b (the pristine stripes' geometry); the label's pixels in colour lab."""
    c2 = Canvas()
    c2.px = [list(r) for r in cv.px]
    c2.rect(38, 72, 11, 9, hexc("#14181e"))
    for k in range(-3, 5):
        for y in range(72, 81):
            xa = 38 + 4 * k + (y - 72)
            for x in range(xa, xa + 2):
                if 38 <= x < 49:
                    c2.set(x, y, a if k % 2 == 0 else b)
    mark = Canvas()
    mark.stext("BST", 25, 72, (1, 2, 3))
    for y in range(BST_Y0, BST_Y0 + BST_H):
        for x in range(BST_X0, BST_X0 + BST_W):
            if mark.get(x, y) == (1, 2, 3):
                c2.set(x, y, lab)
    return [r[BST_X0:BST_X0 + BST_W] for r in c2.px[BST_Y0:BST_Y0 + BST_H]]


def bst_tiles():
    """-> [pristine, on phase, off phase]: the BST tiles (BST_H rows of BST_W colours) for dcr.s."""
    build()
    return [_cache["bst0"]] + _cache["bstl"]


def thr_tile():
    """The throttle's pristine tile (no grip, shaft or lit detent): THR_ROWS rows of THR_W colours (panel.s dthr)."""
    build()
    return _cache["thr0"]


def btn_tiles():
    """-> (pristine span (BTN_H rows of BTN_W colours), {label: lit patch (BTN_H rows of BTN_PW)}) for panel.s dbtn."""
    build()
    return _cache["btn0"], _cache["btnl"]


def tail_colours():
    """Every colour of the live throttle / button tables (dash.img's tail): palette-2 entries beyond the static art's."""
    thr0, (btn0, btnl) = thr_tile(), btn_tiles()
    return set(c for r in thr0 for c in r) | set(c for r in btn0 for c in r) | set(c for p in btnl.values() for r in p for c in r)


def thr_state(t):
    """THR_ROWS rows of THR_W colours: the throttle tile at thrust t (the reference the live drawing must equal)."""
    build()
    cv = Canvas()
    for j, row in enumerate(_cache["thr0"]):
        cv.px[THR_Y0 + j][THR_X0:THR_X0 + THR_W] = row
    throttle_live(cv, t)
    return [r[THR_X0:THR_X0 + THR_W] for r in cv.px[THR_Y0:THR_Y0 + THR_ROWS]]


class Canvas:
    def __init__(self):
        self.px = [[BLACK] * W for _ in range(H)]

    def set(self, x, y, c):
        if 0 <= x < W and 0 <= y < H:
            self.px[y][x] = c

    def get(self, x, y):
        return self.px[y][x]

    def rect(self, x, y, w, h, c):
        for j in range(y, y + h):
            for i in range(x, x + w):
                self.set(i, j, c)

    def hline(self, x0, x1, y, c):
        self.rect(x0, y, x1 - x0 + 1, 1, c)

    def line(self, x0, y0, x1, y1, c):
        """1-px Bresenham line, end points included."""
        dx, dy = abs(x1 - x0), -abs(y1 - y0)
        sx, sy = (1 if x0 < x1 else -1), (1 if y0 < y1 else -1)
        err = dx + dy
        while True:
            self.set(x0, y0, c)
            if x0 == x1 and y0 == y1:
                break
            e2 = 2 * err
            if e2 >= dy:
                err += dy
                x0 += sx
            if e2 <= dx:
                err += dx
                y0 += sy

    def circle(self, cx, cy, r2, c):
        """Filled circle, centre pixel (cx, cy), squared radius r2."""
        r = int(math.sqrt(r2)) + 1
        for j in range(-r, r + 1):
            for i in range(-r, r + 1):
                if i * i + j * j <= r2:
                    self.set(cx + i, cy + j, c)

    def poly(self, pts, colfn):
        """Filled polygon, pixel centres (even-odd); colfn(x, y) -> colour or None."""
        n = len(pts)
        for y in range(H):
            yc = y + 0.5
            xs = []
            for i in range(n):
                (xa, ya), (xb, yb) = pts[i], pts[(i + 1) % n]
                if (ya <= yc < yb) or (yb <= yc < ya):
                    xs.append(xa + (yc - ya) * (xb - xa) / (yb - ya))
            xs.sort()
            for a, b in zip(xs[::2], xs[1::2]):
                for x in range(math.ceil(a - 0.5), math.ceil(b - 0.5)):
                    c = colfn(x, y)
                    if c is not None:
                        self.set(x, y, c)

    def text(self, s, x, y, c):       # 5x7
        for ch in s:
            for i, v in enumerate(FONT[ch]):
                if v == '#':
                    self.set(x + i % 5, y + i // 5, c)
            x += 6

    def stext(self, s, x, y, c):      # 3x5
        for ch in s:
            for i, v in enumerate(SMF[ch]):
                if v == '#':
                    self.set(x + i % 3, y + i // 3, c)
            x += 4


def swidth(s):
    return 4 * len(s) - 1


LIP_X0, LIP_X1 = 106, 230                # lip's x range (the pillars' feet)
SIL = [(106, 0), (230, 0), (336, 40), (336, 86), (284, 86), (268, 76),
       (68, 76), (52, 86), (0, 86), (0, 40)]


def slope_y(x):                          # the left wing's top edge at x (local)
    return (106 - x) * 40 / 106.0


NOTE_BOX = (114, 2, 222, 15)             # the notification strip: bezel, outer (inclusive); interior x 116..220, rows 4..13
NOTE_BG = hexc("#160c04")
AH_PLATE = (73, 36, 119, 72)             # the AH's rounded plate, outer (inclusive), r AH_R; the live window is its interior
AH_R = 4
LR_PLATE = (336 - 119, 36, 336 - 73, 72)  # the LR's plate: the AH's mirrored about the dashboard's axis (column 168: the strip's and the
                                         # targeting monitor's centre, x' = 336 - x), (217, 26, 263, 62)
AH_LABEL = (78, 65)                      # "AH" inside the AH's monitor, bottom left (drawn by the symbol sprite: panel.s ahp), as "LR"



def bezel(cv, x0, y0, x1, y1, inner, r=0):
    """Chrome bezel (2 px, lit top / left) around an inner rectangle filled by inner(x, y); corners cut by r
    (mock4.py bezel)."""
    for y in range(y0, y1 + 1):
        for x in range(x0, x1 + 1):
            dx, dy = min(x - x0, x1 - x), min(y - y0, y1 - y)
            if r and dx + dy < r:
                continue
            ring = min(dx, dy)
            if r and dx + dy < r + 2:
                ring = min(ring, dx + dy - r)
            if ring >= 2:
                cv.set(x, y, inner(x, y))
            else:
                tl = (x - x0 <= 1) or (y - y0 <= 1)
                cv.set(x, y, (CHROME[0] if ring == 0 else CHROME[1]) if tl else (CHROME[3] if ring == 0 else CHROME[2]))


def build():
    if "img" in _cache:
        return _cache["img"]
    cv = Canvas()
    PANEL = PANEL_STEPS
    WING = grad_steps(hexc("#2c333d"), hexc("#3e4754"), 4)
    SCR = SCR_STEPS
    DARK, HILITE = hexc("#1c2128"), hexc("#8c98a8")

    # --- silhouette: the panel, then the wings (x < 68 / x >= 268, gradient along the diagonal)
    def panel_c(x, y):
        return PANEL[min(5, int((y + 0.5) / H * 6))]
    insil = [[False] * W for _ in range(H)]

    def mark(x, y):
        insil[y][x] = True
        return panel_c(x, y)
    cv.poly(SIL, mark)
    for y in range(H):
        for x in range(W):
            if insil[y][x]:
                if x < 68:
                    t = ((x + 0.5) / 106.0 + (y + 0.5) / 86.0) / 2
                    cv.set(x, y, WING[min(3, int(t * 4))])
                elif x >= 268:
                    t = ((W - x - 0.5) / 106.0 + (y + 0.5) / 86.0) / 2
                    cv.set(x, y, WING[min(3, int(t * 4))])
            elif y < 41 and (x < LIP_X0 or x >= LIP_X1):
                cv.set(x, y, WINDOW)
    # seams: x = 68 / 267 dark with a highlight beside it, from the wing top to the recess
    ytop = next(y for y in range(H) if insil[y][68])
    for y in range(ytop, 76):
        cv.set(68, y, DARK)
        cv.set(267, y, DARK)
    for y in range(ytop + 1, 76):
        cv.set(69, y, HILITE)
        cv.set(266, y, HILITE)
    # lip highlight (the flat top) and the sloped edges' highlight (one pixel per column)
    cv.hline(LIP_X0, LIP_X1 - 1, 0, hexc("#c8d2de"))
    for x in list(range(0, LIP_X0)) + list(range(LIP_X1, W)):
        y = next(y for y in range(H) if insil[y][x])
        cv.set(x, y, hexc("#a8b4c4"))
    # the recess's outline, below the console
    cv.hline(68, 267, 76, DARK)
    # (cockpit v4: no rivets; the AH plate covers the old places)

    # cockpit v4 (C1): the notification strip (live text: panel.s hud)
    bezel(cv, *NOTE_BOX, lambda x, y: NOTE_BG, r=2)

    # --- cockpit v4 (C3): the targeting monitor, mock4.py dashboard()
    tx0, ty0, tx1, ty1 = MON
    bezel(cv, tx0, ty0, tx1, ty1, lambda x, y: SCR[min(2, (y - ty0) * 3 // (ty1 - ty0))], r=3)
    # the tapes (live fill: panel.s ae): wells TAPE_W x TAPE_N, a scale on the inner side (1 px, 2 px every 14 rows), the letters
    for x0, lab, side in ((TAPE_X[0], "A", 1), (TAPE_X[1], "E", -1)):
        cv.rect(x0, TAPE_Y0, TAPE_W, TAPE_N, WELL)
        for j in range(0, TAPE_N, 7):
            xs = x0 + 7 if side > 0 else x0 - 3
            cv.rect(xs, TAPE_Y0 + TAPE_N - 1 - j, 2 if j % 14 == 0 else 1, 1, TICK)
        cv.stext(lab, x0 + 2, 22, AMBER)
    # the scope: a dim dotted grid, amber corner brackets, the reticle (the live marker is player 3, panel.s plot)
    sx0, sy0, sx1, sy1 = SCOPE
    for x in range(sx0, sx1 + 1, 8):
        for y in range(sy0, sy1 + 1, 2):
            cv.set(x, y, GRID)
    for y in range(sy0 + 3, sy1 + 1, 8):
        for x in range(sx0, sx1 + 1, 2):
            cv.set(x, y, GRID)
    for bx, by, ddx, ddy in ((sx0, sy0, 1, 1), (sx1, sy0, -1, 1), (sx0, sy1, 1, -1), (sx1, sy1, -1, -1)):
        for k in range(4):
            cv.set(bx + ddx * k, by, AMBER2)
            cv.set(bx, by + ddy * k, AMBER2)
    rcx, rcy = (sx0 + sx1) // 2, (sy0 + sy1) // 2
    for k in range(3, 9):
        for ddx, ddy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            cv.set(rcx + ddx * k, rcy + ddy * k, AMBER)
    cv.set(rcx, rcy, AMBER)
    # the lock meter (live: the game's six lamp cells, panel.s lamps): unlit segments
    for k in range(6):
        cv.rect(METER[0] + SEG_PITCH * k, METER[1], SEG_W, SEG_H, SEG_DARK)

    # --- the AH (cockpit v4 C1 + C3)
    # cockpit v4 (C1): the AH's rounded plate (mock4's AH screen); C3: its interior is the live window (panel.s ahdraw)
    ax0, ay0, ax1, ay1 = AH_PLATE
    bezel(cv, ax0, ay0, ax1, ay1, lambda x, y: SCR[min(2, (y - ay0 - 2) * 3 // (ay1 - ay0 - 3))], r=AH_R)
    assert (ax0, ay0, ax1, ay1) == (336 - LR_PLATE[2], LR_PLATE[1], 336 - LR_PLATE[0], LR_PLATE[3])
    lx0, ly0, lx1, ly1 = LR_PLATE
    bezel(cv, lx0, ly0, lx1, ly1, lambda x, y: SCR[min(2, (y - ly0 - 2) * 3 // (ly1 - ly0 - 3))], r=AH_R)

    # --- cockpit v4 (C3): the LR fan
    def infan(x, y, rad, ha):
        dx, dy = x + 0.5 - FAN_FX, FAN_FY - (y + 0.5)
        return dy > 0 and math.hypot(dx, dy) <= rad and abs(math.atan2(dx, dy)) <= ha
    fx0, fy0, fx1, fy1 = FAN_BBOX
    outer = []
    for y in range(FAN_FY - FAN_R - 3, FAN_FY + 3):
        for x in range(FAN_CX - FAN_R - 3, FAN_CX + FAN_R + 4):
            if infan(x, y, FAN_R + 2, FAN_HA + math.radians(5)):
                outer.append((x, y))
                if infan(x, y, FAN_R, FAN_HA):
                    t = (FAN_FY - y) / FAN_R
                    cv.set(x, y, SCR[2 - min(2, int(t * 3))])
                else:
                    cv.set(x, y, CHROME[0] if x < FAN_FX else CHROME[2])
    bx0, by0, bx1, by1 = APEX_BOX
    assert all((fx0 <= x < fx1 and fy0 <= y < fy1) or (bx0 <= x < bx1 and by0 <= y < by1) for x, y in outer)
    assert min(x for x, y in outer) == fx0 and max(x for x, y in outer) == fx1 - 1 and min(y for x, y in outer) == fy0
    assert all(LR_PLATE[0] + 2 <= x <= LR_PLATE[2] - 2 and LR_PLATE[1] + 2 <= y <= LR_PLATE[3] - 2 for x, y in outer)
    for k in range(1, FAN_RANGES + 1):
        for x, y in ring_dots(k, 5):
            cv.set(x, y, RING_DIM)
    for sgn in (-1, 1):
        for t in range(2, FAN_R):
            cv.set(int(FAN_FX + sgn * t * math.sin(FAN_HA - 0.03)), int(FAN_FY - t * math.cos(FAN_HA - 0.03)), CONE)
    cv.rect(FAN_CX - 1, FAN_FY - 1, 3, 2, APEX_CORE)
    cv.stext("LR", LR_LABEL[0], LR_LABEL[1], AMBER)

    # --- hardware (mockup.py helpers; y = mockup y - 122)
    def chrome_rect(x, y, w, h):
        for j in range(h):
            cv.hline(x, x + w - 1, y + j, chrome_at((j + 0.5) / h))

    def knob(cx, cy, r, ang):
        """A knob: chrome disc (filled circle, no AA), dark cap, pointer, scale ticks."""
        cv.circle(cx + 1, cy + 1, r * r, LINE_RGB)
        for j in range(-r, r + 1):
            for i in range(-r, r + 1):
                if i * i + j * j <= r * r:
                    cv.set(cx + i, cy + j, chrome_at((j + r + 0.5) / (2 * r + 1)))
        cv.circle(cx, cy, int((r - 1.2) ** 2), hexc("#2a2f36"))
        a = math.radians(ang)
        cv.line(cx, cy, int(round(cx + (r - 1) * math.sin(a))), int(round(cy - (r - 1) * math.cos(a))), hexc("#ffd27a"))
        for t in range(-135, 136, 45):
            b = math.radians(t)
            cv.set(int(round(cx + (r + 2) * math.sin(b))), int(round(cy - (r + 2) * math.cos(b))), hexc("#9aa6b6"))

    def toggle(x, y, up, lamp=None):
        cv.rect(x - 2, y - 2, 5, 5, hexc("#1a1f26"))
        chrome_rect(x - 1, y - 1, 3, 3)
        if up:
            cv.rect(x, y - 6, 1, 5, CHROME[3])             # (mockup d8e0ea / f2f6fa / b8c2d0 -> the chrome shades)
            cv.rect(x - 1, y - 7, 3, 2, CHROME[0])
        else:
            cv.rect(x, y + 2, 1, 5, CHROME[1])
            cv.rect(x - 1, y + 6, 3, 2, CHROME[3])
        if lamp:
            cv.rect(x - 1, y + 5 if up else y - 7, 3, 2, lamp)

    def button(x, y, label):                                # unlit
        cv.rect(x - 1, y - 1, 11, 9, hexc("#14181e"))
        cv.rect(x, y, 9, 7, hexc("#3a4250"))
        cv.hline(x, x + 8, y, blend(hexc("#ffffff"), hexc("#3a4250"), 0.35))
        cv.stext(label, x + 3, y + 1, hexc("#c8d2de"))

    def lamp(x, y):                                         # unlit
        cv.rect(x - 1, y - 1, 6, 5, hexc("#14181e"))
        cv.rect(x, y, 4, 3, LAMP_DARK)

    def screw(x, y):
        cv.rect(x, y, 2, 2, hexc("#2a3038"))
        cv.set(x, y, hexc("#b8c2d0"))

    LAB = hexc("#c8d2de")
    # lamps above the AH (SHLD, LOCK) and the LR (MSHP, BEAC)
    for x, lab, mir in ((80, "SHLD", None), (98, "LOCK", None), (227, "MSHP", 98), (245, "BEAC", 80)):    # (right pair: the left lamps mirrored, x + 4 = 231 / 249)
        lamp(x + 4, LAMP_Y)
        assert (x + 4, LAMP_Y) in [(a, b) for a, b, c in LAMP_POS]
        w = swidth(lab)
        xl = x + 6 - w // 2 if mir is None else 337 - (mir + 6 - w // 2) - w          # right labels: the partner's span mirrored (x' = 336 - x)
        cv.stext(lab, xl, LAMP_LABEL_Y, LAB)

    # left wing: throttle quadrant, lever, SYS toggles, knob, buttons, BST guard, screws
    # throttle (mock4.py throttle; C4: the grip, shaft and lit detents are drawn live by panel.s dthr; this static art is the
    # flight-start state, thrust 1 = $6F 7)
    # (mock4's quadrant starts at row 40 with the label at 34: there the label would cut the window run of rows 34..36,
    # which sbl_bcbs needs contiguous; the label stays at 37 and the quadrant starts 3 rows lower.  C4: the whole grip
    # travel is 1 row lower than mock4 (gy = 75 - 4t, detent k at row 79 - 4k) so that the grip stays inside the quadrant
    # at thrust 8 and does not touch the label)
    cv.rect(6, 43, 12, 40, hexc("#1a1f26"))                  # the quadrant
    cv.rect(10, 45, 4, 36, hexc("#050608"))                  # the slot
    for k in range(9):                                       # 9 detents, unlit
        cv.rect(19, THR_DET0 - k * 4, 3 if k % 4 == 0 else 2, 1, THR_DET_OFF)
    cv.stext("THR", 6, 37, LAB)
    thr0 = [row[THR_X0:THR_X0 + THR_W] for row in cv.px[THR_Y0:THR_Y0 + THR_ROWS]]     # the pristine tile (panel.s dthr)
    throttle_live(cv, 1)
    cv.stext("SYS", 30, 35, LAB)
    off = LAMP_DARK
    toggle(28, 50, True, off)
    toggle(36, 50, True, off)
    toggle(44, 50, False, off)
    knob(57, 49, 5, 60)
    for lab, bx in BTN_X.items():
        button(bx, BTN_Y, lab)
    btn0 = [row[BTN_X0:BTN_X0 + BTN_W] for row in cv.px[BTN_Y0:BTN_Y0 + BTN_H]]     # the pristine span (panel.s dbtn)
    btnl = {lab: button_lit(cv, bx, BTN_Y, lab) for lab, bx in BTN_X.items()}
    for j, row in enumerate(btnl["S"]):                      # flight start: S lit (systems on)
        for i, c in enumerate(row):
            cv.set(BTN_X["S"] - 2 + i, BTN_Y - 2 + j, c)
    cv.stext("BST", 25, 72, LAB)
    cv.rect(38, 72, 11, 9, hexc("#14181e"))
    yel = hexc("#e0c020")
    for k in range(-3, 5):
        # the diagonal stripes of the guard (parallelograms (38+4k, 72)..(49+4k, 81), clipped)
        for y in range(72, 81):
            xa = 38 + 4 * k + (y - 72)
            for x in range(xa, xa + 2):
                if 38 <= x < 49:
                    cv.set(x, y, yel)
    cv.hline(38, 48, 71, hexc("#c02a20"))
    bst0 = [row[BST_X0:BST_X0 + BST_W] for row in cv.px[BST_Y0:BST_Y0 + BST_H]]     # the pristine BST tile (dcr.s bst)
    bstl = [bst_lit(cv, *BST_ON), bst_lit(cv, *BST_OFF)]
    screw(3, 46)
    screw(3, 82)

    # right wing: the ENEMY / PILOT screen frame (no digits), knobs, toggles, screw
    MX0, MY0, MW, MH = 272, 38, 58, 26
    cv.rect(MX0 + 8, MY0 - 4, 4, 4, hexc("#2a3038"))
    cv.rect(MX0 + MW - 12, MY0 - 4, 4, 4, hexc("#2a3038"))
    cv.rect(MX0 - 3, MY0 - 3, MW + 6, MH + 6, hexc("#1a1f26"))
    chrome_rect(MX0 - 2, MY0 - 2, MW + 4, MH + 4)
    for j in range(MH):
        cv.hline(MX0, MX0 + MW - 1, MY0 + j, SCR[min(2, j * 3 // MH)])
    cv.rect(MX0 + MW // 2, MY0 + 2, 1, MH - 4, hexc("#2a4a70"))
    cv.stext("ENEMY", MX0 + 4, MY0 + 3, hexc("#7fb4e8"))
    cv.stext("PILOT", MX0 + MW // 2 + 4, MY0 + 3, hexc("#7fb4e8"))
    for x, y in ((MX0 - 2, MY0 - 2), (MX0 + MW, MY0 - 2), (MX0 - 2, MY0 + MH), (MX0 + MW, MY0 + MH)):
        screw(x, y)
    knob(293, 75, 4, -40)
    knob(305, 75, 4, 90)
    toggle(316, 76, True)
    toggle(323, 76, False)
    screw(W - 5, 72)

    _cache["img"] = cv.px
    _cache["thr0"], _cache["btn0"], _cache["btnl"] = thr0, btn0, btnl
    _cache["bst0"], _cache["bstl"] = bst0, bstl
    for j in range(BST_H):                                   # nothing after the guard touches the BST tile: it is the static art
        assert cv.px[BST_Y0 + j][BST_X0:BST_X0 + BST_W] == bst0[j]
    # nothing after the throttle / buttons touches their regions: the static art there = the live drawing's result
    chk = Canvas()
    chk.px = [list(r) for r in cv.px]
    for j, row in enumerate(thr0):
        chk.px[THR_Y0 + j][THR_X0:THR_X0 + THR_W] = row
    throttle_live(chk, 1)
    assert [r[THR_X0:THR_X0 + THR_W] for r in chk.px[THR_Y0:THR_Y0 + THR_ROWS]] == [r[THR_X0:THR_X0 + THR_W] for r in cv.px[THR_Y0:THR_Y0 + THR_ROWS]]
    return _cache["img"]


def dash_rgb():
    """86 rows x 336 of (r, g, b) tuples; WINDOW marks the window triangles."""
    return [list(r) for r in build()]


def ah_window():
    """The AH's live window: the plate's interior (bezel(): ring >= 2) as {row: (x0, x1)} inclusive, local rows."""
    ax0, ay0, ax1, ay1 = AH_PLATE
    out = {}
    for y in range(ay0, ay1 + 1):
        xs = []
        for x in range(ax0, ax1 + 1):
            dx, dy = min(x - ax0, ax1 - x), min(y - ay0, ay1 - y)
            if dx + dy < AH_R:
                continue
            ring = min(dx, dy)
            if dx + dy < AH_R + 2:
                ring = min(ring, dx + dy - AH_R)
            if ring >= 2:
                xs.append(x)
        if xs:
            assert xs[-1] - xs[0] + 1 == len(xs)
            out[y] = (xs[0], xs[-1])
    return out


def ah_symbol():
    """The AH's fixed overlay (aircraft symbol and the pitch marks at +-8, mock4.py): {(x, y): colour}, centred on the plate."""
    ax0, ay0, ax1, ay1 = AH_PLATE
    scx, scy = (ax0 + ax1) // 2, (ay0 + ay1) // 2
    px = {}

    def hl(x0, x1, y, c):
        for x in range(x0, x1 + 1):
            px[(x, y)] = c
    for d in (-8, 8):
        hl(scx - 3, scx + 3, scy + d, AH_MARK)
    hl(scx - 13, scx - 5, scy, AMBER)
    hl(scx + 5, scx + 13, scy, AMBER)
    for y in range(scy, scy + 3):
        px[(scx - 5, y)] = AMBER
        px[(scx + 5, y)] = AMBER
    for y in range(scy - 1, scy + 2):
        hl(scx - 1, scx + 1, y, AMBER)
    x = AH_LABEL[0]                                              # the label (3 x 5, pitch 4) inside the monitor, bottom left
    for ch in "AH":
        for i, v in enumerate(SMF[ch]):
            if v == '#':
                px[(x + i % 3, AH_LABEL[1] + i // 3)] = AMBER
        x += 4
    return px


if __name__ == "__main__":
    img = dash_rgb()
    out = bytearray(b"P6\n%d %d\n255\n" % (W, H))
    for row in img:
        for c in row:
            out += bytes(hexc("#7a3420") if c == WINDOW else c)
    open(sys.argv[1] if len(sys.argv) > 1 else "dash.ppm", "wb").write(out)
    print("AH symbol pixels:", len(ah_symbol()))
