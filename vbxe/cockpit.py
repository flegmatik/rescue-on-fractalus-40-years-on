"""
cockpit.py - the re-skinned cockpit for the overlay (analysis/cockpit2x.py,
approved look): 336 x 80 pixels over the cockpit's lines 128-207 (playfield
rows 44-47 and the nine character rows), rendered from the game's own
cockpit in a flight save state so that it lines up exactly.

Opaque where the game shows plain panel or console grey (our panel: brushed
blue-grey metal, bevelled; consoles: dark metal shaded along their slope);
transparent windows where it draws live instruments (dials, bars, scanner,
pilot lamps, heading bar, console lamps and digits); chrome bezels around
the instruments; the labels (AH, LR, A, E) in amber. Colours: palette 0's
odd entries (ANTIC/GTIA ignore bit 0 of colour indices), up to 127.

Writes build/cockpit.bin (indices, 80 lines of 336; 0 = transparent),
build/ckpal.bin (128 x R, G, B for indices 1, 3, 5, ... 255; the last one is
the LR blip's colour), build/ckspr.bin (the lamp sprites) and build/ckae.bin, build/topbar.bin (the top area, lines 8-49) and
build/lcdfont.bin (its LCD characters)
(the A / E bars' empty channel rows).

usage: python3 -I cockpit.py STATE.altstat2
"""
import json
import math
import os
import sys
import zipfile

HERE = os.path.dirname(os.path.abspath(__file__))
W, H = 336, 80
CC0 = 0x2C                          # the overlay's first colour clock
ROWS_D = (44, 45, 46, 47)           # playfield rows (mode D, 2 lines each), lines 0-7
SCR, NCR = 0x332D, 9                # character rows (mode 4, 8 lines each), lines 8-79
CHSET = 0x3800                      # the cockpit font (a DLI at line 35 sets CHBASE $38)
# char cells (row, column) of the labels and instruments
LABELS = (("AH", 4, (12, 13)), ("LR", 4, (34, 35)), ("A", 7, (16,)), ("E", 7, (31,)))
LAMP_CHARS = (0xB4, 0xB7, 0xB8)     # the left console's animated lamps
# lines 0-7 (rows 44-47) beside the panel (x < CK_X0, x >= W - CK_X0): the
# consoles' tops, ours: a diagonal edge (CK_SLOPE pixels per line, the
# game's is a staircase of 8 per row), mirrored; above it the landscape
# (transparent here; in flight the 2x view, genhr.py CK_TRI)
CK_X0, CK_TRI, CK_SLOPE = 40, 8, 5
# the 2x instruments (panel.s, genhr.py): the wing clearance bars' window
# (lines 2-7), the targeting screen and the lamps under it (their windows),
# and their colours
BAR_WIN = (48, 2, 288, 8)
BAR_FILL = ((252, 190, 138), (240, 160, 110), (226, 136, 88), (206, 112, 68))
BAR_NOTCH = (60, 16, 12)
SCREEN = (144, 23, 194, 56)
LAMPS = (144, 65, 192, 71)
SC_AMBER, SC_AMBER_D = (255, 176, 96), (170, 100, 50)
LAMP_DARK = ((92, 44, 30), (70, 34, 24), (46, 24, 18), (120, 80, 70))     # centre .. rim, glint
LAMP_LIT = ((255, 214, 150), (244, 160, 84), (230, 104, 36), (255, 250, 235))
# the A and E bars' windows (an 8-pixel channel, then a 4-pixel scale): the
# channel stays transparent (outside flight the game's 1x bar shows), in
# flight panel.s writes its rows from the game's players; the empty glass
# row and the one with a graduation (every 8 lines) are ckae.bin
AE_A = (116, 16, 128, 72)
AE_E = (212, 16, 224, 72)
AE_GLASS = ((12, 14, 19), (18, 22, 29), (24, 29, 37), (27, 33, 42), (25, 30, 39), (21, 25, 33),
            (16, 19, 26), (11, 13, 18))
AE_SCALE = (20, 22, 26)
AE_TICK, AE_TICK_D = (255, 176, 96), (190, 124, 70)
# the top area (lines 8-49 above the view, genhr.py TOP_*): brushed metal,
# one LCD screen (white 5 x 7 dots on black glass: the game's whole status
# line, 20 characters across the glass, the message's 14 then the score's 6;
# a message may run on into the score's) and the compass's housing; the LCD
# characters are 9 x 20 cells (dots 1 pixel wide, 2 lines tall; 15 pixels
# apart) drawn from build/lcdfont.bin (objs.s)
TOP_H = 42
LCD_BG, LCD_GHOST, LCD_DOT = (8, 9, 12), (22, 25, 30), (236, 240, 246)
LCD_JOIN = tuple(a * 0.7 + b * 0.3 for a, b in zip(LCD_DOT, LCD_GHOST))
LCD_MX, LCD_DX, LCD_Y = 21, 15, 7   # first character, character pitch, first line
LCD_GLASS = (16, 4, 320, 30)        # x0, y0, x1, y1
CP_HOUSE = (135, 31, 201, 41)       # the compass (genhr.py CP_*) in rows 31-40
F57 = {  # 5 x 7 dot matrix (HD44780 style), rows top..bottom, 5 bits (MSB = left)
    ' ': [0, 0, 0, 0, 0, 0, 0], '!': [4, 4, 4, 4, 4, 0, 4], "'": [12, 4, 8, 0, 0, 0, 0],
    '*': [0, 4, 21, 14, 21, 4, 0], '.': [0, 0, 0, 0, 0, 12, 12], '-': [0, 0, 0, 31, 0, 0, 0],
    ':': [0, 12, 12, 0, 12, 12, 0], ',': [0, 0, 0, 0, 12, 4, 8], '?': [14, 17, 1, 2, 4, 0, 4],
    '0': [14, 17, 19, 21, 25, 17, 14], '1': [4, 12, 4, 4, 4, 4, 14], '2': [14, 17, 1, 2, 4, 8, 31],
    '3': [31, 2, 4, 2, 1, 17, 14], '4': [2, 6, 10, 18, 31, 2, 2], '5': [31, 16, 30, 1, 1, 17, 14],
    '6': [6, 8, 16, 30, 17, 17, 14], '7': [31, 1, 2, 4, 8, 8, 8], '8': [14, 17, 17, 14, 17, 17, 14],
    '9': [14, 17, 17, 15, 1, 2, 12],
    'A': [14, 17, 17, 17, 31, 17, 17], 'B': [30, 17, 17, 30, 17, 17, 30], 'C': [14, 17, 16, 16, 16, 17, 14],
    'D': [28, 18, 17, 17, 17, 18, 28], 'E': [31, 16, 16, 30, 16, 16, 31], 'F': [31, 16, 16, 30, 16, 16, 16],
    'G': [14, 17, 16, 23, 17, 17, 15], 'H': [17, 17, 17, 31, 17, 17, 17], 'I': [14, 4, 4, 4, 4, 4, 14],
    'J': [7, 2, 2, 2, 2, 18, 12], 'K': [17, 18, 20, 24, 20, 18, 17], 'L': [16, 16, 16, 16, 16, 16, 31],
    'M': [17, 27, 21, 21, 17, 17, 17], 'N': [17, 17, 25, 21, 19, 17, 17], 'O': [14, 17, 17, 17, 17, 17, 14],
    'P': [30, 17, 17, 30, 16, 16, 16], 'Q': [14, 17, 17, 17, 21, 18, 13], 'R': [30, 17, 17, 30, 20, 18, 17],
    'S': [15, 16, 16, 14, 1, 1, 30], 'T': [31, 4, 4, 4, 4, 4, 4], 'U': [17, 17, 17, 17, 17, 17, 14],
    'V': [17, 17, 17, 17, 17, 10, 4], 'W': [17, 17, 17, 21, 21, 21, 10], 'X': [17, 17, 10, 4, 10, 17, 17],
    'Y': [17, 17, 17, 10, 4, 4, 4], 'Z': [31, 1, 2, 4, 8, 16, 31],
}


def lcd_cell(code):
    """The 9 x 20 LCD cell (RGB) of the game's internal character code 0-63."""
    g = F57.get(chr(32 + (code & 0x3F)), F57[' '])
    on = lambda r, c: 0 <= r < 7 and 0 <= c < 5 and (g[r] >> (4 - c)) & 1
    cell = [[LCD_BG] * 9 for _ in range(20)]
    for r in range(7):
        for c in range(5):
            for dy in range(2):
                cell[3 * r + dy][2 * c] = LCD_DOT if on(r, c) else LCD_GHOST
                if c < 4 and on(r, c) and on(r, c + 1):
                    cell[3 * r + dy][2 * c + 1] = LCD_JOIN
            if r < 6 and on(r, c) and on(r + 1, c):
                cell[3 * r + 2][2 * c] = LCD_JOIN
    return cell


def top_image(metal):
    """The top area (336 x TOP_H, RGB): brushed metal lit from below, the
    LCD windows' glass (blank: ghost dots) in chrome bezels, the compass's
    housing, the canopy's top rail."""
    def mul(c, k):
        return tuple(max(0.0, min(255.0, v * k)) for v in c)
    img = [[None] * W for _ in range(TOP_H)]
    for y in range(TOP_H):
        t = y / (TOP_H - 1)
        brush = (math.sin(y * 2.3) * 0.5 + math.sin(y * 0.9) * 0.5) * 0.025
        for x in range(W):
            img[y][x] = mul(metal, 0.62 + 0.38 * t + brush)

    def window(x0, y0, x1, y1, glass, depth=3, rad=3):
        for y in range(y0 - depth, y1 + depth):
            for x in range(x0 - depth, x1 + depth):
                if not (0 <= x < W and 0 <= y < TOP_H):
                    continue
                inside = x0 <= x < x1 and y0 <= y < y1
                cx, cy = min(x - x0, x1 - 1 - x), min(y - y0, y1 - 1 - y)
                if inside and cx < rad and cy < rad and (rad - cx) ** 2 + (rad - cy) ** 2 > rad * rad + 1:
                    inside = False
                if inside:
                    img[y][x] = glass
                else:
                    d = max(x0 - x, 0, x - (x1 - 1), y0 - y, 0, y - (y1 - 1))
                    ch = (1.55 if d == depth else 1.05) * (0.8 + 0.4 * ((y - y0 + depth) / (y1 - y0 + 2 * depth)))
                    img[y][x] = mul(metal, ch * (1.0 if (y >= y0 and x >= x0) else 0.75))
    window(*LCD_GLASS, LCD_BG)
    window(*CP_HOUSE, (8, 10, 14))
    for x in range(W):                  # the canopy's top rail
        for y, k in ((38, 1.45), (39, 1.15), (40, 0.75), (41, 0.45)):
            if not (CP_HOUSE[0] - 3 <= x < CP_HOUSE[2] + 3 and y < CP_HOUSE[3]):
                img[y][x] = mul(metal, k)
    blank = lcd_cell(0)
    for i in range(20):                 # one row across the glass: the message, the score
        for y in range(20):
            for x in range(9):
                img[LCD_Y + y][LCD_MX + LCD_DX * i + x] = blank[y][x]
    return img


AE_FIRST = 233                      # palette 0 entries 233-249: the bars' shades (panel.s)


def side_console(x, y):
    """Lines 0..CK_TRI - 1 beside the panel: True for the consoles' tops."""
    d = min(x, W - 1 - x)
    return d < CK_X0 and d >= CK_X0 - CK_SLOPE * y


def classes(m):
    """Per overlay pixel: (kind, value): 'd' playfield rows (value 0-3) or
    'c' character rows (value 0-3, 4 = PF3 lamp), and the char code."""
    out = [[None] * W for _ in range(H)]
    for i, k in enumerate(ROWS_D):
        a = 0x1010 + 0x30 + k * 0x60
        for x in range(W):
            cc = CC0 + x // 2
            px = cc - 0x20                          # mode D: 1 pixel per colour clock
            b = m[a + (px >> 2)]
            v = (b >> (6 - 2 * (px & 3))) & 3
            out[2 * i][x] = out[2 * i + 1][x] = ('d', v, None)
    for r in range(NCR):
        for line in range(8):
            for x in range(W):
                cc = CC0 + x // 2
                c = (cc - 0x20) >> 2                 # mode 4: char = 4 colour clocks
                p = (cc - 0x20) & 3
                code = m[SCR + 48 * r + c]
                g = m[CHSET + (code & 0x7F) * 8 + line]
                v = (g >> (6 - 2 * p)) & 3
                if v == 3 and code & 0x80:
                    v = 4
                out[8 + 8 * r + line][x] = ('c', v, code)
    return out


def cell_rect(r0, c0, r1, c1):
    """Overlay rectangle of char cells rows r0..r1, columns c0..c1 (inclusive)."""
    return ((c0 * 4 + 0x20 - CC0) * 2, 8 + 8 * r0, ((c1 + 1) * 4 + 0x20 - CC0) * 2, 8 + 8 * (r1 + 1))


def main():
    z = zipfile.ZipFile(sys.argv[1])
    m = z.read("memory.bin")[:65536]
    st = json.loads(z.read("savestate.json"))
    pal = next(o for o in st["objects"] if o.get("_type") == "ATSaveStateVbxe")["arch_pal"][:256]
    rgb = [((v >> 16) & 255, (v >> 8) & 255, v & 255) for v in pal]
    cls = classes(m)
    panel = [[(k == 'd' and v == 3) or (k == 'c' and v == 2) for k, v, c in row] for row in cls]
    console = [[k == 'c' and v == 1 for k, v, c in row] for row in cls]
    for y in range(CK_TRI):
        for x in range(W):
            if min(x, W - 1 - x) < CK_X0:
                panel[y][x] = False
                console[y][x] = side_console(x, y)
    win = [[False] * W for _ in range(H)]

    def wrect(x0, y0, x1, y1):
        for y in range(max(0, y0), min(H, y1)):
            for x in range(max(0, x0), min(W, x1)):
                win[y][x] = True

    def wellipse(x0, y0, x1, y1):
        cx, cy, rx, ry = (x0 + x1) / 2, (y0 + y1) / 2, (x1 - x0) / 2, (y1 - y0) / 2
        for y in range(H):
            for x in range(W):
                if ((x + 0.5 - cx) / rx) ** 2 + ((y + 0.5 - cy) / ry) ** 2 <= 1:
                    win[y][x] = True
    # instruments: the bounding box of their non-panel pixels within their
    # char cells (dials as ellipses)
    def fit(cells):
        x0, y0, x1, y1 = cell_rect(*cells)
        pts = [(x, y) for y in range(max(0, y0), min(H, y1)) for x in range(max(0, x0), min(W, x1))
               if not panel[y][x]]
        xs, ys = [p[0] for p in pts], [p[1] for p in pts]
        return min(xs), min(ys), max(xs) + 1, max(ys) + 1
    dials = [fit((0, 11, 3, 14)), fit((0, 33, 3, 36))]
    for d in dials:
        wellipse(d[0] - 0.5, d[1] - 0.5, d[2] + 0.5, d[3] + 0.5)
    bars = [fit((1, 17, 7, 18)), fit((1, 29, 7, 30)), fit((1, 21, 5, 27)), fit((7, 21, 7, 26))]
    assert bars[2] == SCREEN and bars[3] == LAMPS, bars
    assert bars[0] == AE_A and bars[1] == AE_E, bars
    for b in bars:
        wrect(*b)
    # heading bar and its marker (playfield rows 45-47)
    for y in range(2, 8):
        for x in range(CK_X0, W - CK_X0):
            if cls[y][x][1] in (1, 2):
                win[y][x] = True
    xs = [x for x in range(CK_X0, W - CK_X0) if cls[4][x][1] == 1]
    if xs:
        wrect(min(xs), 2, max(xs) + 1, 8)
    # the left console's lamps: any pixel not console grey in one of their glyphs
    for r in range(NCR):
        for c in range(48):
            if m[SCR + 48 * r + c] in LAMP_CHARS:
                x0, y0, x1, y1 = cell_rect(r, c, r, c)
                for line in range(8):
                    for code in LAMP_CHARS:
                        g = m[CHSET + (code & 0x7F) * 8 + line]
                        for p in range(4):
                            if (g >> (6 - 2 * p)) & 3 == 3:     # the lamp's colour (PF3)
                                for x in (x0 + 2 * p, x0 + 2 * p + 1):
                                    if 0 <= x < W:
                                        win[y0 + line][x] = True
    # right console: its digit cells (anything but plain console)
    for r in range(NCR):
        for c in range(33, 48):
            code = m[SCR + 48 * r + c]
            if code not in (0x01, 0x75) and code not in (0x21, 0x22, 0x23, 0x24) and c >= 37:
                wrect(*cell_rect(r, c, r, c))
    # labels: ours (opaque) in place of the game's
    label = [[False] * W for _ in range(H)]
    for txt, r, cols in LABELS:
        x0, y0, x1, y1 = cell_rect(r, cols[0], r, cols[-1])
        for y in range(y0, y1):
            for x in range(max(0, x0), min(W, x1)):
                label[y][x] = True
                win[y][x] = False
                panel[y][x] = True

    def mul(c, k):
        return tuple(v * k for v in c)

    def mix(a, b, k):
        return tuple(x * (1 - k) + y * k for x, y in zip(a, b))
    metal = tuple(a * 0.55 + b * 0.2 + c * 0.25 for a, b, c in zip(rgb[0x06], rgb[0x94], rgb[0x04]))
    img = [[None] * W for _ in range(H)]
    for y in range(H):
        t = y / H
        brush = (math.sin(y * 2.3) * 0.5 + math.sin(y * 0.9) * 0.5) * 0.025
        for x in range(W):
            if win[y][x]:
                continue
            if panel[y][x]:
                img[y][x] = mul(metal, 1.15 - 0.35 * t + brush)
            elif console[y][x]:
                img[y][x] = rgb[0x04]               # plain: the game's console colour
    # --- the LR scope's face, at the overlay's own resolution ---
    # The AH ball stays the game's: its ground fill is a live GTIA player
    # (P2, moved/grown with the attitude), so an opaque AH face would hide it.
    # The LR scope's only live part was the M2 blip, which the blitter draws
    # (palette entry 255) over this face; the apex flash cells stay
    # transparent for the game's proximity flash.
    def fmix(a, b, t):
        t = 0.0 if t < 0 else 1.0 if t > 1 else t
        return tuple(x + (y - x) * t for x, y in zip(a, b))

    def fsmooth(e0, e1, v):
        t = 0.0 if v <= e0 else 1.0 if v >= e1 else (v - e0) / (e1 - e0)
        return t * t * (3 - 2 * t)

    def put(y, x, c, a=1.0):
        if 0 <= x < W and 0 <= y < H:
            img[y][x] = tuple(max(0, min(255, int(v))) for v in
                              (fmix(img[y][x], c, a) if img[y][x] is not None and a < 1.0 else c))

    dot = (232, 198, 150)
    # discrete shades: a smooth 256-colour gradient would push the whole panel
    # to a coarser palette step (the cockpit shares palette 0 with the scene)
    nav = ((6, 12, 30), (8, 18, 40), (10, 24, 52), (12, 30, 64))
    rimk = (0.0, 0.18, 0.36, 0.55)
    apex = cell_rect(3, 34, 3, 35)          # the game's proximity flash (transparent)
    x0, y0, x1, y1 = dials[1]
    cx, cy = (x0 + x1) / 2.0, (y0 + y1) / 2.0
    rx, ry = (x1 - x0) / 2.0, (y1 - y0) / 2.0
    for y in range(y0, y1):
        for x in range(x0, x1):
            ex, ey = (x + 0.5 - cx) / rx, (y + 0.5 - cy) / ry
            r = math.hypot(ex, ey)
            if r > 1.0:
                continue
            if apex[0] <= x < apex[2] and apex[1] <= y < apex[3]:
                continue                    # the game draws the flash
            c = nav[min(3, max(0, int(r * 4)))]
            c = fmix(c, (0, 0, 0), rimk[min(3, int(fsmooth(0.75, 1.0, r) * 4))])
            put(y, x, c)
    # the game's dial pixels outside our circle (the fitted box's corners):
    # opaque bezel, else they show through
    for y in range(y0, y1):
        for x in range(x0, x1):
            if img[y][x] is None and not (apex[0] <= x < apex[2] and apex[1] <= y < apex[3]):
                put(y, x, mul(metal, 0.7))
    # --- the AH ball: our sky, the game's cream marks (PF3) transparent;
    # the live P2 ground is cleared into the overlay every frame (hires.s
    # ah_ground), so the game's own ground shape shows.
    ax0, ay0, ax1, ay1 = dials[0]
    acx, acy = (ax0 + ax1) / 2.0, (ay0 + ay1) / 2.0
    arx, ary = (ax1 - ax0) / 2.0, (ay1 - ay0) / 2.0
    for y in range(ay0, ay1):
        for x in range(ax0, ax1):
            ex, ey = (x + 0.5 - acx) / arx, (y + 0.5 - acy) / ary
            r = math.hypot(ex, ey)
            if r > 1.0:
                continue
            if cls[y][x][1] == 3:       # the game's cream ladder (PF3)
                img[y][x] = None
                continue
            c = nav[min(3, max(0, int(r * 4)))]
            c = fmix(c, (0, 0, 0), rimk[min(3, int(fsmooth(0.75, 1.0, r) * 4))])
            put(y, x, c)
    # dotted V: the field of view, apex at the bottom, arms to the rim
    for i in range(9):
        t = i / 8.0
        xo = int(round(12.0 * t))
        y = int(round(cy + 7 - 15 * t))
        for s in (-1, 1):
            if i % 2 == 0:
                put(y, int(cx) + s * xo, dot)
    for x in range(int(cx) - 11, int(cx) + 12):     # far edge
        if (x - int(cx)) % 3 == 0:
            put(int(cy) - 8, x, dot, 0.55)
    for x in range(int(cx) - 5, int(cx) + 6):       # mid range
        if (x - int(cx)) % 3 == 0:
            put(int(cy), x, dot, 0.4)
    for y in range(int(cy) - 6, int(cy) + 5):       # centre line
        if (y - int(cy)) % 3 == 0:
            put(y, int(cx), dot, 0.45)
    # panel bevel: lighter top / left edges, darker bottom / right ones
    for y in range(H):
        for x in range(W):
            if img[y][x] is None or not panel[y][x]:
                continue
            for dy, dx, k in ((-1, 0, 1.35), (0, -1, 1.2), (1, 0, 0.6), (0, 1, 0.75)):
                yy, xx = y + dy, x + dx
                if 0 <= yy < H and 0 <= xx < W and not (panel[yy][xx] or win[yy][xx]):
                    img[y][x] = mul(img[y][x], k)
                    break
    # chrome bezels: 2 pixels around each instrument window, lit from the top left
    chrome_l, chrome_d = rgb[0x0C], rgb[0x02]
    shapes = [('e', d) for d in dials] + [('r', b) for b in bars]
    for kind, (x0, y0, x1, y1) in shapes:
        cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
        for y in range(max(0, y0 - 2), min(H, y1 + 2)):
            for x in range(max(0, x0 - 2), min(W, x1 + 2)):
                if kind == 'e':
                    rx, ry = (x1 - x0) / 2, (y1 - y0) / 2
                    d = math.hypot((x + 0.5 - cx) / rx, (y + 0.5 - cy) / ry)
                    ring = 1.0 < d <= 1.0 + 2.5 / min(rx, ry)
                else:
                    ring = not (x0 <= x < x1 and y0 <= y < y1)
                if ring and img[y][x] is not None:
                    a = math.atan2(y + 0.5 - cy, x + 0.5 - cx)
                    t = 0.5 - 0.5 * math.sin(a + math.pi / 4)
                    img[y][x] = mix(chrome_d, chrome_l, t)
    # amber labels (3 x 4 font, 2 pixels per font pixel across: half the
    # size of the first 5 x 7 ones), centred on the cells
    font = {"A": [".X.", "X.X", "XXX", "X.X"],
            "H": ["X.X", "XXX", "X.X", "X.X"],
            "L": ["X..", "X..", "X..", "XXX"],
            "R": ["XX.", "X.X", "XX.", "X.X"],
            "E": ["XXX", "XX.", "X..", "XXX"]}
    amber = rgb[0x2E]
    for txt, r, cols in LABELS:
        x0, y0, x1, y1 = cell_rect(r, cols[0], r, cols[-1])
        tw = len(txt) * 8 - 2
        xs0 = (x0 + x1 - tw) // 2
        for i, ch in enumerate(txt):
            for fr, row in enumerate(font[ch]):
                for fc, v in enumerate(row):
                    if v == "X":
                        for x in (xs0 + 8 * i + 2 * fc, xs0 + 8 * i + 2 * fc + 1):
                            if 0 <= x < W and img[y0 + 2 + fr][x] is not None:
                                img[y0 + 2 + fr][x] = amber
    # --- the 2x instruments (panel.s draws their live parts in flight) ---
    # the wing clearance bars (lines 2-7, x 48-287; the game's $282E / $282F):
    # a channel shown full here (so every phase has them full), panel.s
    # draws the empty parts from the badge outward; colours from the
    # pillars' metal (genhr.py pl_palette) so lines 0-7 need few extras
    pl = [(31, 39, 42), (33, 41, 45), (35, 44, 48), (37, 46, 51), (39, 49, 53),
          (46, 58, 63), (64, 80, 87), (82, 103, 113), (101, 126, 138), (122, 153, 167)]
    bx0, bx1 = BAR_WIN[0], BAR_WIN[2]
    bcx = (bx0 + bx1) // 2
    for x in range(bx0, bx1):
        img[2][x] = pl[0]
        img[7][x] = pl[7]
        for i, c in enumerate(BAR_FILL):
            img[3 + i][x] = c
    for y in range(2, 8):
        img[y][bx0] = pl[0]
        img[y][bx1 - 1] = pl[7]
    for y in range(1, 8):                   # the centre badge with a notch
        for x in range(bcx - 8, bcx + 8):
            img[y][x] = pl[9] if y == 1 else pl[8] if y < 4 else pl[7] if y < 6 else pl[6]
        img[y][bcx - 8] = pl[9]
        img[y][bcx + 7] = pl[5]
    for k in range(4):
        for x in range(bcx - 4 + k, bcx + 4 - k):
            img[2 + k][x] = BAR_NOTCH
    # the targeting screen: navy, a faint grid, cream corner brackets, a thin
    # amber crosshair (panel.s plots player 3 over it at 2x)
    sx0, sy0, sx1, sy1 = SCREEN
    scx, scy = (sx0 + sx1 - 1) // 2, (sy0 + sy1 - 1) // 2
    for y in range(sy0, sy1):
        for x in range(sx0, sx1):
            r = math.hypot((x - scx) / 25.0, (y - scy) / 16.5)
            c = nav[3 - min(3, int(r * 3))]
            if (x - sx0) % 8 == 1 or (y - sy0) % 8 == 0:
                c = (20, 44, 78)
            if x in (sx0, sx1 - 1) or y in (sy0, sy1 - 1):
                c = (2, 4, 10)
            img[y][x] = c
    for x in list(range(scx - 14, scx - 4)) + list(range(scx + 5, scx + 15)):
        img[scy][x] = SC_AMBER
    for y in list(range(scy - 9, scy - 3)) + list(range(scy + 4, scy + 10)):
        img[y][scx] = SC_AMBER
    for t in (-14, 14):
        img[scy - 1][scx + t] = SC_AMBER_D
        img[scy + 1][scx + t] = SC_AMBER_D
    img[scy][scx] = (255, 230, 190)
    for ax, ay, dx, dy in ((sx0 + 2, sy0 + 2, 1, 1), (sx1 - 3, sy0 + 2, -1, 1),
                           (sx0 + 2, sy1 - 3, 1, -1), (sx1 - 3, sy1 - 3, -1, -1)):
        for k in range(4):
            img[ay][ax + dx * k] = dot
            img[ay + dy * k][ax] = dot
    # the lamps under it: a dark housing, six round lamps (dark here; panel.s
    # copies the lit or dark one per lamp from the game's cells)
    lx0, ly0, lx1, ly1 = LAMPS
    for y in range(ly0, ly1):
        for x in range(lx0, lx1):
            img[y][x] = (16, 16, 20)
    lit = [[None] * 8 for _ in range(6)]
    for i in range(6):
        for y in range(6):
            for x in range(8):
                lit[y][x] = (16, 16, 20)
                r = math.hypot((x - 3.5) / 3.2, (y - 2.5) / 2.4)
                if r <= 1.0:
                    k = min(2, int(r * 3))
                    img[ly0 + y][lx0 + 8 * i + x] = LAMP_DARK[k]
                    lit[y][x] = LAMP_LIT[k]
        img[ly0 + 1][lx0 + 8 * i + 2] = LAMP_DARK[3]
    lit[1][2] = LAMP_LIT[3]
    # the A and E bars: our scale (long ticks every 8 lines as the game's,
    # short ones between); the channel's empty rows are panel.s's
    glass = [AE_GLASS, tuple(fmix(c, (92, 104, 120), 0.35) for c in AE_GLASS)]
    for bx0, by0, bx1, by1 in (AE_A, AE_E):
        for y in range(by0, by1):
            k = y - by0
            for x in range(bx0 + 8, bx1):
                img[y][x] = AE_SCALE
            if k % 8 == 0:
                for x in range(bx0 + 8, bx1):
                    img[y][x] = AE_TICK
            elif k % 8 == 4:
                for x in range(bx0 + 8, bx0 + 10):
                    img[y][x] = AE_TICK_D
    # to at most 116 colours (palette 0, odd entries; 233-249 are the A and E
    # bars' shades, 251 and 253 the targeting screen's player 3, all set by
    # panel.s; 255 the LR blip)
    extra = ([c for row in lit for c in row] + [c for g in glass for c in g]
             + [LCD_BG, LCD_GHOST, LCD_DOT, LCD_JOIN])
    cols = {}
    flat = []
    q = 4
    while True:
        cols = {}
        for y in range(H):
            for x in range(W):
                if img[y][x] is not None:
                    key = tuple(min(255, int(v)) // q for v in img[y][x])
                    cols.setdefault(key, []).append(img[y][x])
        for c in extra:
            cols.setdefault(tuple(min(255, int(v)) // q for v in c), []).append(c)
        if len(cols) <= (AE_FIRST - 1) // 2:
            break
        q += 1
    keys = sorted(cols)
    index = {k: 1 + 2 * i for i, k in enumerate(keys)}
    pal = bytearray()
    for k in keys:
        n = len(cols[k])
        pal += bytes(min(255, int(sum(c[j] for c in cols[k]) / n)) for j in range(3))
    pal += bytes(3 * (127 - len(keys)))
    assert 1 + 2 * (len(keys) - 1) < AE_FIRST
    # entry 255 is not used by the image: the LR pilot blip (hires.s blits
    # an 8x8 sprite into the scope) in the game's own blip colour, $26
    # (COLPM2 above the panel DLI at line 144)
    pal += bytes(rgb[0x26])
    out = bytearray()
    for y in range(H):
        for x in range(W):
            out.append(0 if img[y][x] is None else index[tuple(min(255, int(v)) // q for v in img[y][x])])
    os.makedirs(os.path.join(HERE, "build"), exist_ok=True)
    open(os.path.join(HERE, "build", "cockpit.bin"), "wb").write(bytes(out))
    open(os.path.join(HERE, "build", "ckpal.bin"), "wb").write(bytes(pal))
    # the lamp sprites (8 x 6, indices): dark (as in the image), lit
    key = lambda c: index[tuple(min(255, int(v)) // q for v in c)]
    dark = bytes(out[(LAMPS[1] + y) * W + LAMPS[0] + x] for y in range(6) for x in range(8))
    open(os.path.join(HERE, "build", "ckspr.bin"), "wb").write(dark + bytes(key(lit[y][x]) for y in range(6) for x in range(8)))
    # the bars' empty channel rows (8 indices each): plain, graduation
    open(os.path.join(HERE, "build", "ckae.bin"), "wb").write(bytes(key(c) for g in glass for c in g))
    # the top area (build/topbar.bin, 336 x TOP_H) in the same entries: the
    # LCD's own four, the rest the nearest of the cockpit's colours; the LCD
    # font (build/lcdfont.bin: 64 cells of 9 x 20)
    pent = [(1 + 2 * i, tuple(pal[3 * i:3 * i + 3])) for i in range(len(keys))]

    def near(c):
        k = tuple(min(255, int(v)) // q for v in c)
        if c in (LCD_BG, LCD_GHOST, LCD_DOT, LCD_JOIN):
            return index[k]
        return min(pent, key=lambda e: sum((a - b) ** 2 for a, b in zip(e[1], c)))[0]
    memo = {}
    top = top_image(metal)
    tb = bytes(memo.setdefault(c, near(c)) for row in top for c in row)
    open(os.path.join(HERE, "build", "topbar.bin"), "wb").write(tb)
    font = bytes(memo.setdefault(c, near(c)) for g in range(64) for row in lcd_cell(g) for c in row)
    open(os.path.join(HERE, "build", "lcdfont.bin"), "wb").write(font)
    print(f"cockpit: {len(keys)} colours (step {q}), {sum(1 for v in out if v)} opaque pixels")


if __name__ == "__main__":
    main()
