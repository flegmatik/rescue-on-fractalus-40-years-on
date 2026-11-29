"""
saucer.py - the attacking saucer at 2x. The game shows it as player 3
($4293, from the VBI): one colour, 8 bits wide (SIZEP3 quad / double /
normal by distance), one of 9 tilt shapes per distance class from the
pointer table $4D2A (5 of the 9 built in RAM, $272F..). Here a small 3D
model (rim disc, upper and lower hull, glass dome, rim lights) is ray-cast
for each class and tilt, in overlay pixels (half a colour clock wide, one
scanline tall), fitted to the game's shape: same width, same centre, the
tilt matched to the shape's apparent tilt.

Pixel codes (0 transparent):
    1 .. NHULL          hull, dark .. light
    DOME .. DOME + 3    glass dome, dark .. highlight
    LIGHT_A, LIGHT_B    rim lights, two alternating sets (pulsed by palette)

usage: saucer.py GAME.64k OUT.inc [PREVIEW.png]
"""
import math
import os
import struct
import sys
import zlib

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

# --- the game's shapes ----------------------------------------------------
SHP = 0x4D2A                        # pointers, index = tilt + 9 * class
NCLS = 8                            # classes 0..7 (then $48 / $49: one row)
SIZEW = {0: 4, 1: 2, 2: 2}          # colour clocks per bit (SIZEP3), else 1


def mirror(v):
    return int("{:08b}".format(v)[::-1], 2)


def game_shapes(mem):
    """{(cls, tilt): [row bytes]}. Tilts 0-4 are in the image; the game builds
    5-8 in RAM ($272F..) as the mirror images of 3-0 (checked against a
    state: all 32 identical), so they are mirrored here."""
    out = {}
    for c in range(NCLS):
        for t in range(9):
            if t > 4:
                out[c, t] = [mirror(v) for v in out[c, 8 - t]]
                continue
            i = t + 9 * c
            p = mem[SHP + 2 * i] | mem[SHP + 2 * i + 1] << 8
            rows = []
            while mem[p] and len(rows) < 40:
                rows.append(mem[p])
                p += 1
            out[c, t] = rows
    return out


def shape_stats(rows, w):
    """centroid (cc, line) and apparent tilt (degrees, + = right side down)."""
    pts = [(b * w + w / 2, r + 0.5) for r, v in enumerate(rows) for b in range(8) if v >> (7 - b) & 1]
    n = len(pts)
    cx = sum(p[0] for p in pts) / n
    cy = sum(p[1] for p in pts) / n
    sxx = sum((p[0] - cx) ** 2 for p in pts) / n
    syy = sum((p[1] - cy) ** 2 for p in pts) / n
    sxy = sum((p[0] - cx) * (p[1] - cy) for p in pts) / n
    return cx, cy, 0.5 * math.degrees(math.atan2(2 * sxy, sxx - syy))


# --- the model (units: rim radius 1; y up) ----------------------------------
# ellipsoids (centre y, radius xz, radius y, part: 0 whole / 1 upper / -1 lower, material)
PARTS = [
    (0.00, 1.00, 0.09, 0, "rim"),
    (0.00, 0.80, 0.27, 1, "top"),
    (0.00, 0.64, 0.24, -1, "bot"),
    (0.20, 0.30, 0.30, 1, "dome"),
]
NLIGHTS = 8                         # around the rim
PITCH = math.radians(9)             # seen a little from above
LIGHTV = (-0.45, 0.80, -0.40)       # towards the light (x right, y up, z to the viewer)

NHULL = 12
DOME = NHULL + 1
LIGHT_A = DOME + 4
LIGHT_B = LIGHT_A + 1
NCODES = LIGHT_B + 1


def norm(v):
    l = math.sqrt(sum(c * c for c in v))
    return tuple(c / l for c in v)


LV = norm(LIGHTV)


def hit(ox, oy, roll):
    """the ray through screen point (ox, oy) (units of the rim radius, y up)
    along -z: (material, value 0..1) or None."""
    # screen -> model: undo roll (about z), then pitch (about x)
    cr, sr = math.cos(roll), math.sin(roll)
    cp, sp = math.cos(PITCH), math.sin(PITCH)
    def to_model(x, y, z):
        x, y = cr * x + sr * y, -sr * x + cr * y
        y, z = cp * y - sp * z, sp * y + cp * z
        return x, y, z
    def to_view(x, y, z):
        y, z = cp * y + sp * z, -sp * y + cp * z
        x, y = cr * x - sr * y, sr * x + cr * y
        return x, y, z
    o = to_model(ox, oy, 5.0)
    d = to_model(0.0, 0.0, -1.0)
    best = None
    for cy, a, b, part, mat in PARTS:
        # ((x / a)^2 + ((y - cy) / b)^2 + (z / a)^2 = 1
        px, py, pz = o[0] / a, (o[1] - cy) / b, o[2] / a
        dx, dy, dz = d[0] / a, d[1] / b, d[2] / a
        A = dx * dx + dy * dy + dz * dz
        B = 2 * (px * dx + py * dy + pz * dz)
        C = px * px + py * py + pz * pz - 1
        disc = B * B - 4 * A * C
        if disc < 0:
            continue
        t = (-B - math.sqrt(disc)) / (2 * A)
        hx, hy, hz = o[0] + t * d[0], o[1] + t * d[1], o[2] + t * d[2]
        if part and (hy - cy) * part < 0:
            continue
        if best is None or t < best[0]:
            n = norm(((hx) / (a * a), (hy - cy) / (b * b), (hz) / (a * a)))
            best = (t, mat, (hx, hy, hz), n)
    if best is None:
        return None
    t, mat, (hx, hy, hz), n = best
    nv = to_view(*n)
    lam = max(0.0, sum(a * b for a, b in zip(nv, LV)))
    h = norm((LV[0], LV[1], LV[2] + 1.0))
    spec = max(0.0, sum(a * b for a, b in zip(nv, h))) ** 24
    if mat == "dome":
        return "dome", min(1.0, 0.35 + 0.5 * lam + 0.9 * spec)
    if mat == "rim":
        az = math.atan2(hz, hx) / (2 * math.pi) * NLIGHTS
        k = round(az)
        if abs(az - k) < 0.11 and abs(hy) < 0.05 and hz > 0.25:
            return ("la" if k % 2 else "lb"), 1.0
        return "hull", 0.30 + 0.45 * lam + 0.6 * spec
    if mat == "bot":
        return "hull", 0.12 + 0.35 * lam + 0.3 * spec
    return "hull", 0.38 + 0.55 * lam + 0.8 * spec


SS = 4                              # supersampling per axis


def render(wcc, tilt_deg, cx, cy, cls):
    """one sprite: rim radius wcc / 2 colour clocks, tilt, centred on (cx, cy)
    (colour clocks / lines in the game's box). Returns (x0, y0, w, h, rows of
    codes): x0 in overlay pixels from the box's left, y0 in lines from its top."""
    r = wcc / 2.0
    roll = -math.radians(tilt_deg) * ROLL_K
    ext = r * 1.05
    # overlay pixel = 0.5 cc wide, 1 line tall (1 cc ~ 1 line)
    x_lo = math.floor((cx - ext) * 2)
    x_hi = math.ceil((cx + ext) * 2)
    y_lo = math.floor(cy - ext)
    y_hi = math.ceil(cy + ext)
    rows = []
    for py in range(y_lo, y_hi):
        row = []
        for px in range(x_lo, x_hi):
            cnt = {}
            n = 0
            for sy in range(SS):
                for sx in range(SS):
                    X = ((px + (sx + 0.5) / SS) / 2.0 - cx) / r
                    Y = -((py + (sy + 0.5) / SS) - cy) / r
                    hres = hit(X, Y, roll)
                    if hres is None:
                        continue
                    n += 1
                    mat, v = hres
                    cnt.setdefault(mat, []).append(v)
            if n * 2 < SS * SS:
                row.append(0)
                continue
            mat = max(cnt, key=lambda k: len(cnt[k]))
            v = sum(cnt[mat]) / len(cnt[mat])
            if mat == "hull":
                code = 1 + min(NHULL - 1, int(v * NHULL))
            elif mat == "dome":
                code = DOME + min(3, int(v * 4))
            elif mat == "la":
                code = LIGHT_A
            else:
                code = LIGHT_B
            row.append(code)
        rows.append(row)
    # trim empty rows / columns
    while rows and not any(rows[0]):
        rows.pop(0)
        y_lo += 1
    while rows and not any(rows[-1]):
        rows.pop()
    if not rows:
        return 0, 0, 0, 0, []
    l = min(next(i for i, c in enumerate(r_) if c) for r_ in rows if any(r_))
    rt = max(len(r_) - next(i for i, c in enumerate(reversed(r_)) if c) for r_ in rows if any(r_))
    rows = [r_[l:rt] for r_ in rows]
    return x_lo + l, y_lo, rt - l, len(rows), rows


ROLL_K = 1.0                        # model roll per degree of apparent tilt


def sprites(shapes):
    """{(cls, tilt): (x0, y0, w, h, rows)} for classes 0..7."""
    out = {}
    for (c, t), rows in shapes.items():
        w = SIZEW.get(c, 1)
        cx, cy, ang = shape_stats(rows, w)
        out[c, t] = render(level_width(shapes[c, 4]) * w, ang, cx, cy, c)
    return out


def level_width(rows):
    """the level shape's widest row in bits (the saucer's diameter)."""
    best = 0
    for v in rows:
        bits = [b for b in range(8) if v >> (7 - b) & 1]
        if bits:
            best = max(best, bits[-1] - bits[0] + 1)
    return best


# --- preview ----------------------------------------------------------------
PREV_PAL = {0: (232, 140, 96)}
for i in range(NHULL):
    f = i / (NHULL - 1)
    PREV_PAL[1 + i] = (int(28 + 200 * f ** 1.3), int(52 + 196 * f ** 1.0), int(110 + 145 * f ** 0.7))
for i, c in enumerate(((40, 110, 130), (80, 190, 210), (150, 235, 245), (240, 255, 255))):
    PREV_PAL[DOME + i] = c
PREV_PAL[LIGHT_A] = (255, 250, 200)
PREV_PAL[LIGHT_B] = (255, 70, 60)


def write_png(path, w, h, px):
    raw = b"".join(b"\x00" + bytes(c for p in px[y * w:(y + 1) * w] for c in p) for y in range(h))
    def chunk(t, d):
        return struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d) & 0xFFFFFFFF)
    with open(path, "wb") as f:
        f.write(b"\x89PNG\r\n\x1a\n")
        f.write(chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0)))
        f.write(chunk(b"IDAT", zlib.compress(raw, 9)))
        f.write(chunk(b"IEND", b""))


def write_preview(path, shapes, spr):
    """per class a row: the game's 9 shapes (top) and ours (below), each
    cell the game's box + margin; overlay pixel shown 3 x 6 screen pixels."""
    SX, SY = 3, 6
    cw, ch = 40 * 2, 26                 # cell in overlay px / lines
    W = 9 * cw * SX
    H = sum(2 * ch * SY for c in range(NCLS))
    px = [(40, 40, 40)] * (W * H)
    def put(x, y, col):
        for yy in range(SY):
            for xx in range(SX):
                X, Y = x * SX + xx, y * SY + yy
                if 0 <= X < W and 0 <= Y < H:
                    px[Y * W + X] = col
    gy = 0
    for c in range(NCLS):
        w = SIZEW.get(c, 1)
        for t in range(9):
            ox, oy = t * cw + 4, gy + 3
            for y in range(ch - 2):
                for x in range(cw - 4):
                    put(ox + x - 4 + 4, oy + y - 1, PREV_PAL[0])
                    put(ox + x, oy + ch + y - 1, PREV_PAL[0])
            for r, v in enumerate(shapes[c, t]):
                for b in range(8):
                    if v >> (7 - b) & 1:
                        for k in range(2 * w):
                            put(ox + 2 * b * w + k, oy + r, (90, 170, 255))
            x0, y0, sw, sh, rows = spr[c, t]
            for y, row in enumerate(rows):
                for x, code in enumerate(row):
                    if code:
                        put(ox + x0 + x, oy + ch + y0 + y, PREV_PAL[code])
        gy += 2 * ch
    write_png(path, W, H, px)


# --- the sprites in VRAM ----------------------------------------------------
SC_PAL = 64                         # palette 1 entries SC_PAL .. SC_PAL + NCODES - 2 (free: 48-159)
TINY = [  # the game's one-row shapes $48 ('18') and $49 ('08'): x0, codes
    (6, [5, 10, 10, 5]),
    (8, [9, 9]),
]


def all_sprites(spr):
    """[(x0, y0, w, h, rows)]: index = tilt + 9 * class, then 72 / 73 ($48 / $49)."""
    out = [spr[c, t] for c in range(NCLS) for t in range(9)]
    for x0, codes in TINY:
        out.append((x0, 0, len(codes), 1, [codes]))
    return out


def pack(sprs):
    """VRAM address of each sprite: shelves in the line padding (x W..STEP-1)
    of draw buffers 0-2 (buffer 3's holds the LR blip and the AH patches);
    rows STEP apart, so the blitter reads a sprite with step y = STEP."""
    import genhr as G
    pages = [G.HB[b] for b in range(3)]
    order = sorted(range(len(sprs)), key=lambda i: (-sprs[i][3], -sprs[i][2]))
    addr = [0] * len(sprs)
    page, sy, sh, sx = 0, 0, 0, G.W
    for i in order:
        w, h = sprs[i][2], sprs[i][3]
        if sx + w > G.STEP:                     # next shelf
            sy += sh
            sh, sx = 0, G.W
        if sy + h > G.FLINES:                   # next page
            page += 1
            sy, sh, sx = 0, 0, G.W
            assert page < len(pages), "saucer sprites do not fit"
        addr[i] = pages[page] + sy * G.STEP + sx
        sx += w
        sh = max(sh, h)
    return addr, G.STEP


def rgb_table():
    """palette 1 RGB for codes 1 .. NCODES - 1 (the lights: their bright
    colour; saucer.s dims them)."""
    return [PREV_PAL[c] for c in range(1, NCODES)]


def write_inc(path, spr):
    """saucer.s data: per sprite its offset from the game's box (x in overlay
    pixels from 2 * HPOSP3 - XLO, y in lines from the shape's first row;
    signed), size, VRAM address, and pixels (palette indices, row by row)."""
    sprs = all_sprites(spr)
    addr, step = pack(sprs)
    n = len(sprs)
    with open(path, "w") as f:
        f.write("; saucer.py: the saucer at 2x, index = tilt + 9 * class, 72 / 73 = $48 / $49\n")
        f.write("SC_N = %d\nSC_PAL = %d\nSC_NCOL = %d\nSC_LIGHTA = %d\nSC_LIGHTB = %d\nSC_STEP = %d\n"
                % (n, SC_PAL, NCODES - 1, SC_PAL - 1 + LIGHT_A, SC_PAL - 1 + LIGHT_B, step))
        f.write("SC_PIXN = %d\n" % sum(s[2] * s[3] for s in sprs))
        def table(name, vals):
            f.write("%s:\n" % name)
            for i in range(0, len(vals), 16):
                f.write("        .byte %s\n" % ", ".join("$%02X" % (v & 0xFF) for v in vals[i:i + 16]))
        table("sc_x0", [s[0] for s in sprs])
        table("sc_y0", [s[1] for s in sprs])
        table("sc_w", [s[2] for s in sprs])
        table("sc_h", [s[3] for s in sprs])
        table("sc_va0", [a for a in addr])
        table("sc_va1", [a >> 8 for a in addr])
        table("sc_va2", [a >> 16 for a in addr])
        f.write("sc_rgb:                         ; codes 1 .. %d: R, G, B\n" % (NCODES - 1))
        for r, g, b in rgb_table():
            f.write("        .byte $%02X, $%02X, $%02X\n" % (r, g, b))
        f.write("sc_pix:                         ; pixels, sprite by sprite, row by row\n")
        for i, s in enumerate(sprs):
            f.write("; %d: %d x %d at $%06X\n" % (i, s[2], s[3], addr[i]))
            for row in s[4]:
                f.write("        .byte %s\n" % ", ".join("%d" % (SC_PAL - 1 + v if v else 0) for v in row))


def main():
    mem = open(sys.argv[1], "rb").read()[:0x10000]
    shapes = game_shapes(mem)
    spr = sprites(shapes)
    write_inc(sys.argv[2], spr)
    if len(sys.argv) > 3:
        write_preview(sys.argv[3], shapes, spr)


if __name__ == "__main__":
    main()
