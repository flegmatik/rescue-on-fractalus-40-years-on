"""
mock4.py - cockpit mockup v4 (2026-11-12): the full 336 x 208 overlay (view rows 0..121, dashboard 122..207).

User's changes over the implemented cockpit (vbxe/dash.py + the HUD band):
- canopy as clear as possible: no monitors on it any more;
- compass: a boxless HUD heading tape (top centre);
- no score monitor: the score is boxless overlay text, top right (right of the pillar);
- the notification monitor remodelled: every game message (at most 14 characters) in a more readable bold 6x7
  font; it sits on the console's top edge, right under the view;
- primary targeting monitor: one larger screen holding the A / E tapes, the scope and the turret lock meter;
- AH: a rounded-rectangle screen; LR: a fan (bearing = angle, range 1..9 = radius, far = up), the range ring
  and digit built in (no separate range box);
- throttle: an animated stick (9 positions from the game's thrust, as the SPD ladder).

Pure Python. Run: python3 mock4.py [outdir]  ->  mock4-flight.png (4x), mock4-messages.png (2x),
mock4-throttle.gif (4x, thrust 0..8..0),
mock4-buttons.gif / .png (the L / S / A buttons through a landing and rescue), mock4-1x.ppm. Needs ImageMagick (magick) for the PNG / GIF.
"""
import math
import os
import subprocess
import sys

W, H = 336, 208
DY = 122                                   # dashboard: local row 0 = overlay row 122
VIEW_H = 122


def hexc(s):
    s = s.lstrip("#")
    return tuple(int(s[i:i + 2], 16) for i in (0, 2, 4))


def lerp(c0, c1, t):
    return tuple(int(round(a + (b - a) * t)) for a, b in zip(c0, c1))


def blend(over, under, a):
    return tuple(int(round(o * a + u * (1 - a))) for o, u in zip(over, under))


def grad(stops, t):
    for (t0, c0), (t1, c1) in zip(stops, stops[1:]):
        if t <= t1:
            return lerp(c0, c1, (t - t0) / (t1 - t0) if t1 > t0 else 0)
    return stops[-1][1]


# ---------------------------------------------------------------- fonts
F57 = """
A .###. #...# #...# ##### #...# #...# #...#
B ####. #...# #...# ####. #...# #...# ####.
C .###. #...# #.... #.... #.... #...# .###.
D ####. #...# #...# #...# #...# #...# ####.
E ##### #.... #.... ####. #.... #.... #####
F ##### #.... #.... ####. #.... #.... #....
G .###. #...# #.... #.### #...# #...# .####
H #...# #...# #...# ##### #...# #...# #...#
I .###. ..#.. ..#.. ..#.. ..#.. ..#.. .###.
J ..### ...#. ...#. ...#. ...#. #..#. .##..
K #...# #..#. #.#.. ##... #.#.. #..#. #...#
L #.... #.... #.... #.... #.... #.... #####
M #...# ##.## #.#.# #.#.# #...# #...# #...#
N #...# #...# ##..# #.#.# #..## #...# #...#
O .###. #...# #...# #...# #...# #...# .###.
P ####. #...# #...# ####. #.... #.... #....
Q .###. #...# #...# #...# #.#.# #..#. .##.#
R ####. #...# #...# ####. #.#.. #..#. #...#
S .#### #.... #.... .###. ....# ....# ####.
T ##### ..#.. ..#.. ..#.. ..#.. ..#.. ..#..
U #...# #...# #...# #...# #...# #...# .###.
V #...# #...# #...# #...# #...# .#.#. ..#..
W #...# #...# #...# #.#.# #.#.# #.#.# .#.#.
X #...# #...# .#.#. ..#.. .#.#. #...# #...#
Y #...# #...# #...# .#.#. ..#.. ..#.. ..#..
Z ##### ....# ...#. ..#.. .#... #.... #####
0 .###. #...# #..## #.#.# ##..# #...# .###.
1 ..#.. .##.. ..#.. ..#.. ..#.. ..#.. .###.
2 .###. #...# ....# ..##. .#... #.... #####
3 .###. #...# ....# ..##. ....# #...# .###.
4 ...#. ..##. .#.#. #..#. ##### ...#. ...#.
5 ##### #.... ####. ....# ....# #...# .###.
6 ..##. .#... #.... ####. #...# #...# .###.
7 ##### ....# ...#. ..#.. .#... .#... .#...
8 .###. #...# #...# .###. #...# #...# .###.
9 .###. #...# #...# .#### ....# ...#. .##..
. ..... ..... ..... ..... ..... .##.. .##..
! ..#.. ..#.. ..#.. ..#.. ..#.. ..... ..#..
* ..... ..#.. #.#.# .###. #.#.# ..#.. .....
' ..#.. ..#.. .#... ..... ..... ..... .....
, ..... ..... ..... ..... .##.. ..#.. .#...
: ..... .##.. .##.. ..... .##.. .##.. .....
- ..... ..... ..... .###. ..... ..... .....
_ ..... ..... ..... ..... ..... ..... #####
? .###. #...# ....# ...#. ..#.. ..... ..#..
"""
FONT = {r.split()[0]: "".join(r.split()[1:]) for r in F57.strip().splitlines()}
FONT[' '] = "." * 35
SM = """
A .#. #.# ### #.# #.#
B ##. #.# ##. #.# ##.
C .## #.. #.. #.. .##
D ##. #.# #.# #.# ##.
E ### #.. ##. #.. ###
G .## #.. #.# #.# .##
H #.# #.# ### #.# #.#
K #.# #.# ##. #.# #.#
L #.. #.. #.. #.. ###
M #.# ### ### #.# #.#
N ##. #.# #.# #.# #.#
O .#. #.# #.# #.# .#.
P ##. #.# ##. #.. #..
R ##. #.# ##. #.# #.#
S .## #.. .#. ..# ##.
T ### .#. .#. .#. .#.
Y #.# #.# .#. .#. .#.
I ### .#. .#. .#. ###
F ### #.. ##. #.. #..
J ..# ..# ..# #.# .#.
U #.# #.# #.# #.# ###
V #.# #.# #.# #.# .#.
X #.# #.# .#. #.# #.#
2 ##. ..# .#. #.. ###
/ ..# ..# .#. #.. #..
W #.# #.# ### ### #.#
, ... ... ... .#. #..
. ... ... ... ... .#.
0 ### #.# #.# #.# ###
1 .#. ##. .#. .#. ###
3 ##. ..# .#. ..# ##.
4 #.# #.# ### ..# ..#
5 ### #.. ##. ..# ##.
6 .## #.. ##. #.# .#.
7 ### ..# .#. .#. .#.
8 .#. #.# .#. #.# .#.
9 .#. #.# .## ..# ##.
- ... ... ### ... ...
"""
SMF = {r.split()[0]: "".join(r.split()[1:]) for r in SM.strip().splitlines()}
for _k, _g in FONT.items():
    assert len(_g) == 35, _k
for _k, _g in SMF.items():
    assert len(_g) == 15, _k


def bold(g):
    """5x7 -> 6x7 bold: each row OR'd with itself shifted right by one."""
    out = []
    for r in range(7):
        row = [g[r * 5 + i] == '#' for i in range(5)] + [False]
        out.append([row[i] or (i > 0 and row[i - 1]) for i in range(6)])
    return out


# the game's in-flight notifications (table at $480A in the game image; the status routine $47D5)
MESSAGES = ["ALIEN KILLED", "AIRLOCK OPENED", "FIRE BOOSTERS", "LEVEL COMPLETE", "NOW LANDING...",
            "** TOO HIGH **", "PILOT IN RANGE", "PILOT TOO FAR", "SHIP OFF SCOPE", "PILOT KILLED!",
            "AIRLOCK CLOSED", "STAND BY...", "BONUS POINTS", "NO MOTHER SHIP", "SYSTEMS ON", "SYSTEMS OFF",
            "ALIEN IN SHIP!", "AIRLOCK JAMMED", "MOTHER SHIP!", "DEMO DROID", "MANUAL", "IT'S THE ACE!"]
# (decoded as the game's status routine $47C8.. does: offsets $4913,y into $480A (y < $15) / $4906, at most
# 14 characters or up to the one with bit 7 set; 0..$15 are real texts)
MSG_MAX = max(len(m) for m in MESSAGES)        # 14


class Canvas:
    def __init__(self, w=W, h=H, bg=(0, 0, 0)):
        self.w, self.h = w, h
        self.px = [[bg] * w for _ in range(h)]

    def set(self, x, y, c):
        if 0 <= x < self.w and 0 <= y < self.h and c is not None:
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
        r = int(math.sqrt(r2)) + 1
        for j in range(-r, r + 1):
            for i in range(-r, r + 1):
                if i * i + j * j <= r2:
                    self.set(cx + i, cy + j, c)

    def poly(self, pts, colfn):
        n = len(pts)
        for y in range(self.h):
            yc = y + 0.5
            xs = []
            for i in range(n):
                (xa, ya), (xb, yb) = pts[i], pts[(i + 1) % n]
                if (ya <= yc < yb) or (yb <= yc < ya):
                    xs.append(xa + (yc - ya) * (xb - xa) / (yb - ya))
            xs.sort()
            for a, b in zip(xs[::2], xs[1::2]):
                for x in range(math.ceil(a - 0.5), math.ceil(b - 0.5)):
                    self.set(x, y, colfn(x, y))

    def text(self, s, x, y, c, shadow=None):
        for ch in s:
            for i, v in enumerate(FONT[ch]):
                if v == '#':
                    if shadow:
                        self.set(x + i % 5 + 1, y + i // 5 + 1, shadow)
            x += 6
        x -= 6 * len(s)
        for ch in s:
            for i, v in enumerate(FONT[ch]):
                if v == '#':
                    self.set(x + i % 5, y + i // 5, c)
            x += 6

    def btext(self, s, x, y, c, pitch=7, ys=1, shadow=None):
        """bold 6x7 (rows scaled by ys)."""
        for layer in ((shadow, 1),) if shadow else ():
            pass
        for col, off in (((shadow, 1),) if shadow else ()) + ((c, 0),):
            xx = x
            for ch in s:
                g = bold(FONT[ch])
                for r in range(7):
                    for i in range(6):
                        if g[r][i]:
                            self.rect(xx + i + off, y + r * ys + off, 1, ys, col)
                xx += pitch

    def stext(self, s, x, y, c):
        for ch in s:
            if ch != ' ':
                for i, v in enumerate(SMF[ch]):
                    if v == '#':
                        self.set(x + i % 3, y + i // 3, c)
            x += 4


def swidth(s):
    return 4 * len(s) - 1


# ---------------------------------------------------------------- colours
AMBER = hexc("#ffb04a")
AMBER2 = hexc("#c07828")
AMBER3 = hexc("#7a4a1c")
GREEN = hexc("#7fe07a")
RED = hexc("#ff5030")
LAB = hexc("#c8d2de")
DARK = hexc("#1c2128")
HILITE = hexc("#8c98a8")
CHROME = (hexc("#e4eaf2"), hexc("#b7c0cc"), hexc("#8a96a6"), hexc("#d0d8e2"))
CHROME_STOPS = ((0.0, hexc("#e4eaf2")), (0.5, hexc("#8a96a6")), (1.0, hexc("#d0d8e2")))
SCR = [lerp(hexc("#06122a"), hexc("#0e2448"), k / 2) for k in range(3)]
LAMP_DARK = hexc("#2a2226")
SKY_STOPS = ((0.0, hexc("#3a1630")), (0.45, hexc("#a4482a")), (0.62, hexc("#f09a5c")), (1.0, hexc("#ffc48a")))
FAR_STOPS = ((0.0, hexc("#c8704a")), (1.0, hexc("#9a4a2c")))
NEAR_STOPS = ((0.0, hexc("#7a3420")), (1.0, hexc("#3e170e")))
PILLAR_STOPS = ((0.0, hexc("#3a424e")), (0.4, hexc("#9aa6b6")), (1.0, hexc("#4a5462")))


def chrome_at(t):
    want = grad(CHROME_STOPS, t)
    return min(CHROME, key=lambda c: math.dist(want, c))


# ---------------------------------------------------------------- the view (fake landscape, as the old mockups)
def view(cv):
    for y in range(162):
        t = min(1.0, y / 130.0)
        c = grad(SKY_STOPS, int(t * 15) / 15.0)          # 16 bands, as the game's sky
        cv.hline(0, W - 1, y, c)

    def ridge(x, base, amp, ph):
        return (base - amp * (0.55 * math.sin(x / 23.0 + ph) + 0.3 * math.sin(x / 9.0 + 2 * ph)
                              + 0.15 * math.sin(x / 4.3 + ph)))
    for x in range(W):
        top = int(ridge(x, 92, 16, 0.4))
        for y in range(top, 162):
            cv.set(x, y, grad(FAR_STOPS, int(min(1, (y - top) / 40) * 5) / 5))
    for x in range(W):
        top = int(ridge(x, 128, 22, 2.1) + 18 * math.exp(-((x - 300) / 30.0) ** 2) * -1)
        for y in range(top, 162):
            cv.set(x, y, grad(NEAR_STOPS, int(min(1, (y - top) / 40) * 5) / 5))


def pillars(cv):
    """flight pillars (genhr FP_TOP / FP_BOT / FP_Y1): outer 66 -> 106, inner 74 -> 113 over rows 0..124."""
    for y in range(VIEW_H):
        t = y / 124.0
        xo, xi = 66 + 40 * t, 74 + 39 * t
        for x in range(int(xo), int(math.ceil(xi))):
            u = (x + 0.5 - xo) / (xi - xo)
            if not 0 <= u <= 1:
                continue
            c = grad(PILLAR_STOPS, u)
            if x == int(math.ceil(xi)) - 1:
                c = DARK
            cv.set(x, y, c)
            cv.set(W - 1 - x, y, c)


# ---------------------------------------------------------------- HUD (canopy: boxless, live parts only)
def hud(cv, heading=262, score="001735", clear=(38, 30), spd=5, gnd=3):
    # compass tape: 8 px per 10 degrees, +-55 degrees around x 168; ticks every 10, major every 30, cardinal letters
    cx, y0 = 168, 3
    for d in range(-60, 61):
        a = heading + d
        if a % 10:
            continue
        x = cx + round((a - heading) * 0.8)
        if abs(x - cx) > 44:
            continue
        fade = abs(x - cx) / 44.0
        col = AMBER if fade < 0.55 else (AMBER2 if fade < 0.8 else AMBER3)
        a %= 360
        if a % 90 == 0:
            cv.text("NESW"[a // 90], x - 2, y0, col)
            cv.rect(x, y0 + 9, 1, 3, col)
        elif a % 30 == 0:
            cv.rect(x, y0 + 9, 1, 3, col)
        else:
            cv.rect(x, y0 + 10, 1, 2, col)
    cv.rect(cx - 1, y0 + 13, 3, 1, AMBER)                 # the index caret
    cv.set(cx, y0 + 12, AMBER)
    # score: bold digits, double height (6 x 14, pitch 8), right of the right pillar, with a 1-px shadow
    sx = W - 6 - (8 * len(score) - 2)
    cv.btext(score, sx, 4, AMBER, pitch=8, ys=2, shadow=hexc("#1a1008"))
    # wing clearance bars (stage 2a: rows 31..32, left x 100..153, right 182..235, filled from the outer end)
    yb = 31
    for (x0, x1, v, outer_left) in ((100, 153, clear[0], True), (182, 235, clear[1], False)):
        n = round(v * 54 / 56)
        if outer_left:
            cv.rect(x0, yb, n, 2, AMBER)
            cv.rect(x0, yb - 2, 1, 6, AMBER2)
        else:
            cv.rect(x1 - n + 1, yb, n, 2, AMBER)
            cv.rect(x1, yb - 2, 1, 6, AMBER2)
    cv.rect(167, yb - 3, 2, 8, AMBER2)                    # the centre mark
    # SPD / GND ladders (stage 2c): lit 9x3 segments only + labels
    for k in range(8):
        y = 50 + (7 - k) * 6
        if k < spd:
            cv.rect(116, y, 9, 3, AMBER)
        if k < gnd:
            cv.rect(211, 50 + k * 6, 9, 3, RED)
    cv.stext("SPD", 115, 43, AMBER)
    cv.stext("GND", 210, 43, RED)


# ---------------------------------------------------------------- dashboard
SIL = [(106, 0), (230, 0), (336, 40), (336, 86), (284, 86), (268, 76), (68, 76), (52, 86), (0, 86), (0, 40)]


def bezel(cv, x0, y0, x1, y1, inner, r=0):
    """chrome bezel (2 px, lit top/left) around an inner rectangle filled by inner(x, y); corners cut by r."""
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


def dashboard(cv, thrust=5, msg="PILOT IN RANGE", lock_lit=4, rng=4, bearing=3, ah_bank=-0.22, ah_pitch=3,
              enemy="12", pilot="03", amp=0.55, eng=0.62, buttons="S"):
    PANEL = [lerp(hexc("#6c7a8c"), hexc("#424c5a"), k / 5) for k in range(6)]
    WING = [lerp(hexc("#2c333d"), hexc("#3e4754"), k / 3) for k in range(4)]
    ins = set()
    pts = [(x, y + DY) for x, y in SIL]

    def mark(x, y):
        ins.add((x, y))
        ly = y - DY
        if x < 68:
            t = ((x + 0.5) / 106.0 + (ly + 0.5) / 86.0) / 2
            return WING[min(3, int(t * 4))]
        if x >= 268:
            t = ((W - x - 0.5) / 106.0 + (ly + 0.5) / 86.0) / 2
            return WING[min(3, int(t * 4))]
        return PANEL[min(5, int((ly + 0.5) / 86 * 6))]
    cv.poly(pts, mark)
    for y in range(DY + 162 - DY, H):                     # below the triangles: black where not panel
        for x in range(W):
            if (x, y) not in ins:
                cv.set(x, y, (0, 0, 0))
    for y in range(DY, H):
        for x in range(W):
            if (x, y) not in ins and y - DY >= 41:
                cv.set(x, y, (0, 0, 0))

    def L(y):
        return y + DY
    ytop = next(y for y in range(H) if (68, y) in ins)
    for y in range(ytop, L(76)):
        cv.set(68, y, DARK)
        cv.set(267, y, DARK)
    for y in range(ytop + 1, L(76)):
        cv.set(69, y, HILITE)
        cv.set(266, y, HILITE)
    cv.hline(106, 229, L(0), hexc("#c8d2de"))
    for x in list(range(0, 106)) + list(range(230, W)):
        y = next(y for y in range(DY, H) if (x, y) in ins)
        cv.set(x, y, hexc("#a8b4c4"))
    cv.hline(68, 267, L(76), DARK)

    def screw(x, y):
        cv.rect(x, L(y), 2, 2, hexc("#2a3038"))
        cv.set(x, L(y), hexc("#b8c2d0"))

    # --- notification monitor: on the console's top edge, 14 characters of bold 6x7 at pitch 7 (97 px)
    nx0, nx1, ny0, ny1 = 114, 222, 2, 15
    bezel(cv, nx0, L(ny0), nx1, L(ny1), lambda x, y: hexc("#160c04"), r=2)
    tw = 7 * (len(msg) - 1) + 6
    cv.btext(msg, (nx0 + nx1 + 1) // 2 - tw // 2, L(ny0 + 4), AMBER)

    # --- lamps (SHLD, LOCK over the AH; MSHP, BEAC over the LR)
    lit = {"SHLD": hexc("#60ff80"), "LOCK": None, "MSHP": hexc("#ff5030"), "BEAC": hexc("#60ff80")}
    for cxl, lab in ((83, "SHLD"), (101, "LOCK"), (234, "MSHP"), (252, "BEAC")):
        cv.stext(lab, cxl - swidth(lab) // 2, L(14), LAB)
        cv.rect(cxl - 3, L(20) - 1, 6, 5, hexc("#14181e"))
        c = lit[lab]
        cv.rect(cxl - 2, L(20), 4, 3, c or LAMP_DARK)
        if c:
            cv.rect(cxl - 2, L(20), 2, 1, blend(hexc("#ffffff"), c, 0.6))

    # --- primary targeting monitor: A tape | scope | E tape, the lock meter under the scope
    tx0, tx1, ty0, ty1 = 124, 212, 19, 74

    def tscr(x, y):
        return SCR[min(2, (y - L(ty0)) * 3 // (ty1 - ty0))]
    bezel(cv, tx0, L(ty0), tx1, L(ty1), tscr, r=3)
    # tapes: 6 wide, rows 28..69, a scale on the inner side; A: red under light blue, E: amber
    t0, t1 = 28, 69
    for (x0, lab, v, cols, side) in ((128, "A", amp, (hexc("#c03030"), hexc("#70c0f0")), 1),
                                     (203, "E", eng, (hexc("#e0a020"), hexc("#e0a020")), -1)):
        cv.rect(x0, L(t0), 6, t1 - t0 + 1, hexc("#04080f"))
        n = round(v * (t1 - t0 + 1))
        for j in range(n):
            y = t1 - j
            cv.hline(x0, x0 + 5, L(y), cols[0] if j < n * 0.45 else cols[1])
        for j in range(0, t1 - t0 + 1, 7):
            xs = x0 + 7 if side > 0 else x0 - 3
            cv.rect(xs, L(t1 - j), 2 if j % 14 == 0 else 1, 1, hexc("#5a7aa8"))
        cv.stext(lab, x0 + 2, L(22), AMBER)
    # scope: x 140..196, rows 23..62, a dim grid, corner brackets, the reticle, a target
    sx0, sx1, sy0, sy1 = 140, 196, 23, 62
    grid = hexc("#173058")
    for x in range(sx0, sx1 + 1, 8):
        for y in range(sy0, sy1 + 1, 2):
            cv.set(x, L(y), grid)
    for y in range(sy0 + 3, sy1 + 1, 8):
        for x in range(sx0, sx1 + 1, 2):
            cv.set(x, L(y), grid)
    for (bx, by, ddx, ddy) in ((sx0, sy0, 1, 1), (sx1, sy0, -1, 1), (sx0, sy1, 1, -1), (sx1, sy1, -1, -1)):
        for k in range(4):
            cv.set(bx + ddx * k, L(by), AMBER2)
            cv.set(bx, L(by + ddy * k), AMBER2)
    rcx, rcy = (sx0 + sx1) // 2, (sy0 + sy1) // 2
    for k in range(3, 9):
        for (ddx, ddy) in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            cv.set(rcx + ddx * k, L(rcy + ddy * k), AMBER)
    cv.set(rcx, L(rcy), AMBER)
    tgx, tgy = rcx + 14, rcy - 9                          # a target (turret / saucer)
    for (ddx, ddy) in ((0, 0), (1, 0), (-1, 0), (0, 1), (0, -1)):
        cv.set(tgx + ddx, L(tgy + ddy), GREEN)
    for (ddx, ddy) in ((2, 2), (-2, 2), (2, -2), (-2, -2)):
        cv.set(tgx + ddx, L(tgy + ddy), hexc("#3f8a3c"))
    # turret lock meter: 6 segments 8 x 4 under the scope (rows 66..69), lit from the left
    for k in range(6):
        x = 140 + k * 10
        cv.rect(x, L(66), 8, 4, RED if k < lock_lit else hexc("#3a1810"))
        if k < lock_lit:
            cv.hline(x, x + 7, L(66), blend(hexc("#ffffff"), RED, 0.4))

    # --- AH: rounded rectangle 47 x 37 (x 71..117, rows 26..62); sky over ground, bank and pitch, amber symbol
    ax0, ax1, ay0, ay1 = 71, 117, 26, 62
    acx, acy = (ax0 + ax1) / 2.0, (L(ay0) + L(ay1)) / 2.0 + ah_pitch

    def ahc(x, y):
        h = acy + ah_bank * (x + 0.5 - acx)
        if y + 0.5 < h:
            return lerp(hexc("#0e2448"), hexc("#2a64a8"), (y - L(ay0)) / (ay1 - ay0))
        stripe = int((y - h) / 3) % 2
        return hexc("#6b3a1e") if stripe else hexc("#5a2f17")
    bezel(cv, ax0, L(ay0), ax1, L(ay1), ahc, r=4)
    for x in range(ax0 + 2, ax1 - 1):                       # the horizon line
        y = int(acy + ah_bank * (x + 0.5 - acx))
        if L(ay0) + 2 <= y <= L(ay1) - 2:
            cv.set(x, y, hexc("#e8eef8"))
    for d in (-8, 8):                                       # pitch marks
        y = int(acy + d - ah_pitch)
        cv.hline(int(acx) - 3, int(acx) + 3, y, hexc("#9fb4d0"))
    scx, scy = int(acx), int(L(ay0) + L(ay1)) // 2
    cv.hline(scx - 13, scx - 5, scy, AMBER)
    cv.hline(scx + 5, scx + 13, scy, AMBER)
    cv.rect(scx - 5, scy, 1, 3, AMBER)
    cv.rect(scx + 5, scy, 1, 3, AMBER)
    cv.rect(scx - 1, scy - 1, 3, 3, AMBER)
    cv.stext("AH", 94 - 3, L(66), AMBER)

    # --- LR: a fan, apex (240, 64), radius 34, +-40 degrees; bearing -8..+8 = angle, range 1..9 = radius (far = up)
    fx, fy, R, HA = 240, L(64), 34, math.radians(40)

    def infan(x, y, rad, ha):
        dx, dy = x + 0.5 - fx, fy - (y + 0.5)
        if dy <= 0:
            return False
        return math.hypot(dx, dy) <= rad and abs(math.atan2(dx, dy)) <= ha
    for y in range(L(64) - R - 3, L(64) + 3):
        for x in range(fx - R - 3, fx + R + 4):
            if infan(x, y, R + 2, HA + math.radians(5)):
                inner = infan(x, y, R, HA)
                if inner:
                    t = (fy - y) / R
                    cv.set(x, y, lerp(hexc("#0e2448"), hexc("#06122a"), t))
                else:
                    lit_side = (x < fx)
                    cv.set(x, y, CHROME[0] if lit_side else CHROME[2])
    for k in range(1, 10):                                  # range rings 1..9 (dotted), the pilot's range lit
        r = k * R / 9.5
        on = (k == rng)
        for a10 in range(-40, 41, 2 if on else 5):
            a = math.radians(a10)
            x, y = fx + r * math.sin(a), fy - r * math.cos(a)
            cv.set(int(x), int(y), hexc("#7fa8e0") if on else hexc("#1c3a66"))
    for s in (-1, 1):                                       # the cone's edges
        for t in range(2, R):
            cv.set(int(fx + s * t * math.sin(HA - 0.03)), int(fy - t * math.cos(HA - 0.03)), hexc("#c09048"))
    cv.rect(fx - 1, fy - 1, 3, 2, hexc("#fff0c8"))          # the apex (flashes at range 1..2)
    a = bearing / 8.0 * math.radians(36)
    r = rng * R / 9.5
    bx, by = int(round(fx + r * math.sin(a))), int(round(fy - r * math.cos(a)))
    for (ddx, ddy) in ((0, 0), (1, 0), (-1, 0), (0, 1), (0, -1), (2, 0), (-2, 0), (0, 2), (0, -2)):
        cv.set(bx + ddx, by + ddy, GREEN)
    cv.stext("LR", fx - 9, L(68), AMBER)
    cv.text(str(rng), fx + 1, L(67), GREEN)

    # --- left wing: the throttle (animated stick), SYS toggles, knob, buttons, BST guard
    throttle(cv, thrust)
    toggle(cv, 28, L(50), True, LAMP_DARK)
    toggle(cv, 36, L(50), True, LAMP_DARK)
    toggle(cv, 44, L(50), False, LAMP_DARK)
    cv.stext("SYS", 30, L(35), LAB)
    knob(cv, 57, L(49), 5, 60)
    for bx_, lab in ((25, "L"), (37, "S"), (49, "A")):
        button(cv, bx_, L(61), lab, BTN_LIT[lab] if lab in buttons else None)
    cv.stext("BST", 25, L(72), LAB)
    cv.rect(38, L(72), 11, 9, hexc("#14181e"))
    for k in range(-3, 5):
        for y in range(72, 81):
            xa = 38 + 4 * k + (y - 72)
            for x in range(xa, xa + 2):
                if 38 <= x < 49:
                    cv.set(x, L(y), hexc("#e0c020"))
    cv.hline(38, 48, L(71), hexc("#c02a20"))
    screw(3, 46)
    screw(3, 82)

    # --- right wing: ENEMY / PILOT counters, knobs, toggles
    MX0, MY0, MW, MH = 272, 38, 58, 26
    bezel(cv, MX0 - 2, L(MY0 - 2), MX0 + MW + 1, L(MY0 + MH + 1), lambda x, y: SCR[min(2, (y - L(MY0)) * 3 // MH)])
    cv.rect(MX0 + MW // 2, L(MY0 + 2), 1, MH - 4, hexc("#2a4a70"))
    cv.stext("ENEMY", MX0 + 4, L(MY0 + 3), hexc("#7fb4e8"))
    cv.stext("PILOT", MX0 + MW // 2 + 4, L(MY0 + 3), hexc("#7fb4e8"))
    cv.text(enemy, MX0 + 8, L(MY0 + 12), hexc("#ff9a50"))
    cv.text(pilot, MX0 + MW // 2 + 8, L(MY0 + 12), GREEN)
    knob(cv, 293, L(75), 4, -40)
    knob(cv, 305, L(75), 4, 90)
    toggle(cv, 316, L(76), True)
    toggle(cv, 323, L(76), False)
    screw(W - 5, 72)


def toggle(cv, x, y, up, lamp=None):
    cv.rect(x - 2, y - 2, 5, 5, hexc("#1a1f26"))
    for j in range(3):
        cv.hline(x - 1, x + 1, y - 1 + j, chrome_at((j + 0.5) / 3))
    if up:
        cv.rect(x, y - 6, 1, 5, CHROME[3])
        cv.rect(x - 1, y - 7, 3, 2, CHROME[0])
    else:
        cv.rect(x, y + 2, 1, 5, CHROME[1])
        cv.rect(x - 1, y + 6, 3, 2, CHROME[3])
    if lamp:
        cv.rect(x - 1, y + 5 if up else y - 7, 3, 2, lamp)


def knob(cv, cx, cy, r, ang):
    cv.circle(cx + 1, cy + 1, r * r, DARK)
    for j in range(-r, r + 1):
        for i in range(-r, r + 1):
            if i * i + j * j <= r * r:
                cv.set(cx + i, cy + j, chrome_at((j + r + 0.5) / (2 * r + 1)))
    cv.circle(cx, cy, int((r - 1.2) ** 2), hexc("#2a2f36"))
    a = math.radians(ang)
    cv.line(cx, cy, int(round(cx + (r - 1) * math.sin(a))), int(round(cy - (r - 1) * math.cos(a))), hexc("#ffd27a"))


def button(cv, x, y, label, lit=None):
    """a push button 9 x 7 in a dark bezel; lit = the colour of an activated one: a bright face, a dark label,
    and a 1-px glow over the bezel and the panel around it."""
    if lit:
        for j in range(y - 2, y + 9):
            for i in range(x - 2, x + 11):
                edge = i in (x - 2, x + 10) or j in (y - 2, y + 8)
                if edge and not ((i in (x - 2, x + 10)) and (j in (y - 2, y + 8))):
                    cv.set(i, j, blend(lit, cv.get(i, j), 0.35))
        cv.rect(x - 1, y - 1, 11, 9, blend(lit, hexc("#14181e"), 0.45))
        cv.rect(x, y, 9, 7, lit)
        cv.hline(x, x + 8, y, blend(hexc("#ffffff"), lit, 0.55))
        cv.stext(label, x + 3, y + 1, blend(hexc("#000000"), lit, 0.7))
        return
    cv.rect(x - 1, y - 1, 11, 9, hexc("#14181e"))
    cv.rect(x, y, 9, 7, hexc("#3a4250"))
    cv.hline(x, x + 8, y, blend(hexc("#ffffff"), hexc("#3a4250"), 0.35))
    cv.stext(label, x + 3, y + 1, hexc("#c8d2de"))


# the L / S / A buttons' lit colours: L landing mode (off in flight), S systems on, A airlock open
BTN_LIT = {"L": hexc("#58b8ff"), "S": hexc("#60ff80"), "A": hexc("#ffb030")}


def throttle(cv, thrust):
    """The throttle stick: a gated slot (x 7..17, local rows 40..82) with 9 detents; the lever pivots below the
    panel, so pushing it forward moves the grip up the slot and shows more of the shaft. thrust 0..8 (the game's
    lit thrust cells, as the SPD ladder)."""
    L = lambda y: y + DY
    cv.rect(6, L(40), 12, 43, hexc("#1a1f26"))            # the quadrant
    cv.rect(10, L(42), 4, 39, hexc("#050608"))            # the slot
    for k in range(9):                                     # detents: lit up to the current thrust
        y = 78 - k * 4
        cv.rect(19, L(y), 3 if k % 4 == 0 else 2, 1, AMBER if k <= thrust else hexc("#5a6676"))
    cv.stext("THR", 6, L(34), LAB)
    gy = 74 - thrust * 4                                   # the grip's top row
    for y in range(gy + 6, 81):                            # the shaft (chrome, in the slot)
        cv.rect(11, L(y), 2, 1, CHROME[1] if (y - gy) % 3 else CHROME[2])
    red, hi, lo = hexc("#b02a20"), hexc("#ff8a70"), hexc("#701810")
    for j in range(7):                                     # the grip, rounded
        x0, x1 = (6, 17) if j in (0, 6) else (5, 18)
        cv.hline(x0, x1, L(gy + j), red)
    cv.hline(6, 17, L(gy), hi)
    cv.hline(6, 17, L(gy + 6), lo)
    cv.rect(16, L(gy + 2), 2, 3, hexc("#e0c020"))         # the thumb (boost) button


def frame(**kw):
    cv = Canvas()
    view(cv)
    pillars(cv)
    hud(cv, spd=kw.get("thrust", 5))
    dashboard(cv, **kw)
    return cv


def save_ppm(cv, path):
    out = bytearray(b"P6\n%d %d\n255\n" % (cv.w, cv.h))
    for row in cv.px:
        for c in row:
            out += bytes(c)
    open(path, "wb").write(out)


def main():
    od = sys.argv[1] if len(sys.argv) > 1 else os.path.dirname(os.path.abspath(__file__))
    cv = frame()
    p1 = os.path.join(od, "mock4-1x.ppm")
    save_ppm(cv, p1)
    subprocess.run(["magick", p1, "-scale", "400%", os.path.join(od, "mock4-flight.png")], check=True)
    # all notifications in the monitor (2x)
    sheet = Canvas(2 * 120 + 12, (len(MESSAGES) + 1) // 2 * 16 + 4, bg=hexc("#424c5a"))
    for i, m in enumerate(MESSAGES):
        ox, oy = 4 + (i % 2) * 124, 2 + (i // 2) * 16
        bezel(sheet, ox, oy, ox + 108, oy + 13, lambda x, y: hexc("#160c04"), r=2)
        tw = 7 * (len(m) - 1) + 6
        sheet.btext(m, ox + 54 - tw // 2 + 1, oy + 4, AMBER)
    p2 = os.path.join(od, "mock4-msg.ppm")
    save_ppm(sheet, p2)
    subprocess.run(["magick", p2, "-scale", "300%", os.path.join(od, "mock4-messages.png")], check=True)
    # throttle animation: thrust 0..8..0 (the SPD ladder follows)
    seq = list(range(9)) + list(range(7, 0, -1))
    paths = []
    for i, t in enumerate(seq):
        p = os.path.join(od, "mock4-t%02d.ppm" % i)
        save_ppm(frame(thrust=t), p)
        paths.append(p)
    subprocess.run(["magick", "-delay", "18", "-loop", "0"] + paths + ["-scale", "300%",
                    os.path.join(od, "mock4-throttle.gif")], check=True)
    for p in paths + [p2]:
        os.remove(p)
    # the L / S / A buttons through a rescue: flight, landing, systems off, airlock open / closed, systems on, lift-off
    steps = [("S", 5, "STAND BY..."), ("LS", 2, "NOW LANDING..."), ("LS", 0, "NOW LANDING..."),
             ("L", 0, "SYSTEMS OFF"), ("LA", 0, "AIRLOCK OPENED"), ("L", 0, "AIRLOCK CLOSED"),
             ("LS", 0, "SYSTEMS ON"), ("S", 4, "STAND BY...")]
    paths, crops = [], []
    for i, (b, t, m) in enumerate(steps):
        p = os.path.join(od, "mock4-b%02d.ppm" % i)
        save_ppm(frame(buttons=b, thrust=t, msg=m), p)
        paths.append(p)
    subprocess.run(["magick", "-delay", "90", "-loop", "0"] + paths + ["-scale", "300%",
                    os.path.join(od, "mock4-buttons.gif")], check=True)
    # a still: the left wing and the notification strip in each step (4x), side by side in two rows
    subprocess.run(["magick"] + paths + ["-crop", "232x86+0+122", "+repage", "-scale", "300%",
                    "-bordercolor", "#000000", "-border", "4", "-define", "png:color-type=2"]
                   + ["miff:-"], check=True, stdout=open(os.path.join(od, "mock4-b.miff"), "wb"))
    subprocess.run(["magick", "montage", os.path.join(od, "mock4-b.miff"), "-tile", "2x", "-geometry", "+0+0",
                    os.path.join(od, "mock4-buttons.png")], check=True)
    for p in paths + [os.path.join(od, "mock4-b.miff")]:
        os.remove(p)


if __name__ == "__main__":
    main()
