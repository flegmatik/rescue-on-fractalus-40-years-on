"""gunsight.py - the flight gunsight's picture (B4, 2026-11-22; user: "match the rest of the cockpit elements, more modern looking:
it's a refit after 40 years").

The game shows its gunsight as GTIA missiles M1..M3 (a crosshair in COLPF3, centred on M2's column HPOS [$2840] + $0C, P/M row $5F,
shown while [$2840] != 0, i.e. $28FC set: $A1EB). objs.s gsfill blits this picture instead (one mode-1 BCB: index 0 transparent)
at the same centre, from VRAM (genhr.py GS_IMG, uploaded with the HUD image build/hud.img). Colours: the HUD's own amber family
and its dark shadow (genhr.py HUD_A_BRIGHT / HUD_A_MID / HUD_A_DIM / HUD_SHADOW, palette 1, written by panel.s): no new hue.

Coordinates: overlay pixels (x; one pixel = half a colour clock) and lines (y), relative to the aim point: the centre is the
pixel pair x 0..1 (the game's 1-colour-clock M2 column) on line 0. A0 / B / C: strokes 2 pixels wide where vertical, 1 line
where horizontal, with a 1-pixel dark outline (HUD_SHADOW) around every lit pixel. A (the user's pick, made less obtrusive on
2026-11-22: "no black outline"): 1-pixel lines in the HUD amber, no outline.

VARIANT picks the design (a one-line change):
  "A"  open reticle, light: four short 1-pixel ticks around a centre gap + a 1-pixel centre dot, no outline, in A_ROLE's
       amber (bright; "Am" = the same in the mid amber, for the mockup)
  "A0" the first A (bright amber, 2-pixel vertical strokes, dark outline; for the mockup only)
  "B"  broken ring: four arcs (gaps at the cardinal points) + outer range ticks + a centre dot
  "C"  chevron: a caret whose apex is the aim point + two side wings with inner hooks
  "OLD" the game's missile crosshair (for the mockup only)
`python3 gunsight.py OUT.png BG.png:X:LINE ...` renders the mockup sheet (needs build/tab.bin for the old crosshair's GTIA colour $26).
No game material: pure geometry.
"""
import math

VARIANT = "A"
VARIANTS = ("A", "B", "C")
OUTLINED = ("A0", "B", "C")                 # the variants with the dark outline

ROLES = ("b", "m", "d", "s")                # bright, mid, dim amber; shadow


def _sym(px, pts, role):
    """pts mirrored about the centre column pair (x -> 1 - x), every point lit with role."""
    for x, y in pts:
        px[(x, y)] = role
        px[(1 - x, y)] = role


A_ROLE = "b"                                # A's shade: "b" bright amber 159 ("m" = mid 155 nearly vanished on the ridge: mockup)


def _a(role=None):
    role = role or A_ROLE
    px = {}
    for x in list(range(-11, -5)) + list(range(6, 12)):         # horizontal ticks: 6 px each, an 11 px gap around the centre
        px[(x, 0)] = role
    for y in list(range(-8, -4)) + list(range(5, 9)):           # vertical ticks: 4 lines each, a 9 line gap (1 px wide, x 0)
        px[(0, y)] = role
    px[(0, 0)] = role                                           # the centre dot (1 x 1)
    return px


def _a0():
    px = {}
    _sym(px, [(x, 0) for x in range(7, 17)], "b")              # horizontal ticks: 10 px each, a 12 px gap around the centre
    _sym(px, [(0, y) for y in list(range(-10, -4)) + list(range(5, 11))], "b")   # vertical ticks: 6 lines each, gap 9 lines
    _sym(px, [(0, 0)], "b")                                     # the centre dot (2 x 1)
    return px


def _b():
    px = {}
    rx, ry = 17.0, 14.0                                         # (a pixel is ~0.83 of a line wide on a PAL TV)
    for k in range(720):
        a = math.radians(k / 2)
        d = min(abs(((k / 2 - c + 180) % 360) - 180) for c in (0, 90, 180, 270))
        if d < 20:                                              # the gaps at the cardinal points
            continue
        x = round(0.5 + rx * math.cos(a) - 0.5)
        y = round(ry * math.sin(a))
        px[(x, y)] = "m"
        px[(x + 1, y)] = "m"
    _sym(px, [(x, 0) for x in range(19, 24)], "b")             # range ticks outside the ring's gaps
    _sym(px, [(0, y) for y in list(range(-19, -15)) + list(range(16, 20))], "b")
    _sym(px, [(0, 0)], "b")
    return px


def _c():
    px = {}
    for i in range(1, 7):                                       # the caret: 2 px a line outwards, apex on the aim point
        _sym(px, [(-2 * i, i), (-2 * i + 1, i)], "b")
    _sym(px, [(0, 0)], "b")
    _sym(px, [(x, 0) for x in range(18, 30)], "b")             # the wings (from x 18 out to 29) ...
    _sym(px, [(18, y) for y in range(1, 4)], "m")              # ... with a hook down at the inner end (2 px wide)
    _sym(px, [(17, y) for y in range(1, 4)], "m")
    return px


def _old():
    """The game's crosshair (objs.s / analysis: missile rows $4D..$5A and $64..$71 = M2 (bit 5, 1 colour clock) at HPOS + $0C,
    row $5F = M3 at HPOS and M1 at HPOS + $11, both quadruple width (8 colour clocks)); one colour ("b": its COLPF3 $26)."""
    px = {}
    for y in list(range(0x4D - 0x5F, 0x5B - 0x5F)) + list(range(0x64 - 0x5F, 0x72 - 0x5F)):
        px[(0, y)] = px[(1, y)] = "b"
    for x in range(-24, -8):                                    # M3: colour clocks HPOS .. +7 = M2 column - 12 .. - 5
        px[(x, 0)] = "b"
    for x in range(10, 26):                                     # M1: HPOS + $11 .. + $18 = M2 column + 5 .. + 12
        px[(x, 0)] = "b"
    return px


def pixels(variant=VARIANT, outline=True):
    """{(x, y): role} relative to the aim point, with the dark outline (8-neighbours of lit pixels) unless OLD."""
    px = {"A": _a, "Am": lambda: _a("m"), "A0": _a0, "B": _b, "C": _c, "OLD": _old}[variant]()
    if outline and variant in OUTLINED:
        for (x, y) in list(px):
            for dx in (-1, 0, 1):
                for dy in (-1, 0, 1):
                    px.setdefault((x + dx, y + dy), "s")
    return px


def image(idx, variant=VARIANT):
    """-> (w, h, cx, cy, bytes): the picture row by row (palette indices idx[role], 0 = transparent); (cx, cy) = the aim point's
    left pixel in it."""
    px = pixels(variant)
    x0 = min(x for x, _ in px)
    x1 = max(x for x, _ in px)
    y0 = min(y for _, y in px)
    y1 = max(y for _, y in px)
    w, h = x1 - x0 + 1, y1 - y0 + 1
    d = bytearray(w * h)
    for (x, y), r in px.items():
        d[(y - y0) * w + x - x0] = idx[r]
    return w, h, -x0, -y0, bytes(d)


def _rgb_png(path):
    import subprocess
    w, h = map(int, subprocess.run(["magick", "identify", "-format", "%w %h", path], capture_output=True, text=True).stdout.split())
    d = subprocess.run(["magick", path, "-depth", "8", "rgb:-"], capture_output=True).stdout
    return w, h, d


def mockup(out, tiles, rgb, old_rgb, scale=3, tw=72, th=48, cols=None):
    """The sheet: one row per background tile (bg, x, line): the overlay centre (x, line) on the flight screenshot bg (a 912 x 524
    thumbnail with lines doubled, the overlay at x 176 + 2 * x, y 16 + 2 * line), one column per design: OLD, A, B, C; scale x."""
    import subprocess
    cols = cols or ["OLD"] + list(VARIANTS)
    gap = 4
    W = len(cols) * (tw * scale + gap) + gap
    H = len(tiles) * (th * scale + gap) + gap
    img = bytearray(b"\x20\x20\x20" * (W * H))
    for r, (bg, cx, cy) in enumerate(tiles):
        bw, bh, bd = _rgb_png(bg)
        for c, v in enumerate(cols):
            px = pixels(v)
            col = {k: rgb[k] for k in ROLES} if v != "OLD" else {"b": old_rgb}
            ox, oy = gap + c * (tw * scale + gap), gap + r * (th * scale + gap)
            for ty in range(th):
                for tx in range(tw):
                    x, y = cx - tw // 2 + tx, cy - th // 2 + ty
                    p = px.get((x - cx, y - cy))
                    if p:
                        rgbv = col[p]
                    else:
                        i = ((16 + 2 * y) * bw + 176 + 2 * x) * 3
                        rgbv = tuple(bd[i:i + 3])
                    for sy in range(scale):
                        o = ((oy + ty * scale + sy) * W + ox + tx * scale) * 3
                        img[o:o + 3 * scale] = bytes(rgbv) * scale
    subprocess.run(["magick", "-size", "%dx%d" % (W, H), "-depth", "8", "rgb:-", out], input=bytes(img), check=True)


if __name__ == "__main__":
    import os
    import sys
    sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
    import genhr
    t = open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "build", "tab.bin"), "rb").read()
    old = (t[0x26], t[256 + 0x26], t[512 + 0x26])
    rgb = {"b": genhr.HUD_A_RGB[genhr.HUD_A_BRIGHT], "m": genhr.HUD_A_RGB[genhr.HUD_A_MID],
           "d": genhr.HUD_A_RGB[genhr.HUD_A_DIM], "s": genhr.HUD_A_RGB[genhr.HUD_SHADOW]}
    cols = None
    args = sys.argv[2:]
    if args and args[0].startswith("cols="):
        cols = args[0][5:].split(",")
        args = args[1:]
    tiles = [(a.split(":")[0], int(a.split(":")[1]), int(a.split(":")[2])) for a in args]
    mockup(sys.argv[1], tiles, rgb, old, cols=cols)
