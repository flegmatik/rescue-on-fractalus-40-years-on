"""The game's landscape objects at 2x (objs.s): art and constants.

The game draws its objects with one plotter ($A8EB): a 32 x 12 one-bit
shape, scaled by the step $51:$50 (source pixels per screen pixel, 8.8),
in one colour ($58: $AA = colour 2 = COLPF1 $DA, $FF = colour 3 = COLPF2
$DB). The shapes (pointer $28DC/$28DD):
    $A542  the downed ship (colour 2), mirrored by $28DF
    $A44A  the turret's dome (colour 3)
    $A47A, $A4AA, $A4DA, $A50A  an explosion, frames 0-3 ($0A00 >= $FA,
           $A8CC; the step quartered), in the object's colour
Here each becomes a 64 x 24 image of overlay palette 1 indices (0 =
transparent), sampled by objs.s with the same step (2x source pixels per
2x screen pixel):
    0       the ship: pilot.py's SHIP (the close-up's art), codes S d l h k c g
    1       the turret: a shaded dome on a ring base
    2-5     explosion frames 0-3 in colour 2
    6-9     explosion frames 0-3 in colour 3
Palette 1 entries OB_PAL + n (objs.s sets them from the game's colours):
    0-6     ship: $DA luminance +2, 0, +4, +6, -2; canopy $84, glint $8C
    7-11    turret: $DB luminance -6, -3, 0, +3, +6
    12, 13  explosion colour 2: $DA +2, +8
    14, 15  explosion colour 3: $DB +2, +8
    16, 17  the laser beams (objs.s brec, no art): $DB, its edges $DB -4
    18-21   the ships' signal light (objs.s odot, no art): $AE $BA $B6 $B2

usage: objs.py GAME.64k OUT.inc [PREVIEW.ppm]
"""
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import pilot  # noqa: E402

W, H = 64, 24
OB_PAL = 96                         # palette 1 entries 96..111 (free: 82-159, see saucer.py, pilot.py)
NART = 10
EXPL = (0xA47A, 0xA4AA, 0xA4DA, 0xA50A)
SHIP_MAP = {" ": 0, "S": 1, "d": 2, "l": 3, "h": 4, "k": 5, "c": 6, "g": 7}


def ship():
    img = []
    for row in pilot.SHIP:
        assert len(row) == W, row
        img += [OB_PAL + SHIP_MAP[c] - 1 if SHIP_MAP[c] else 0 for c in row]
    assert len(pilot.SHIP) == H
    return img


def turret():
    """A dome (half ellipsoid, rows 0-13) on a ring base (rows 14-23), the
    1x outline doubled ($A44A: dome rows 0-6, full width from row 7), lit
    from the upper left and the front; 5 shades."""
    lx, ly, lz = -0.55, 0.65, 0.52
    n = math.sqrt(lx * lx + ly * ly + lz * lz)
    lx, ly, lz = lx / n, ly / n, lz / n
    img = [0] * (W * H)
    a, b, cy = 32.0, 14.5, 14.0
    for y in range(H):
        for x in range(W):
            px = x + 0.5 - 32.0
            if y < 14:
                py = cy - (y + 0.5)
                t = (px / a) ** 2 + (py / b) ** 2
                if t > 1.0:
                    continue
                nz = math.sqrt(max(0.0, 1.0 - t))
                nx, ny = px / a, py / b
                k = nx * lx + ny * ly + nz * lz
                lv = 0.15 + 0.85 * max(0.0, k)
                if t > 0.93:            # the rim, darker
                    lv *= 0.75
            else:
                nx = px / 32.0          # the base: a cylinder, lit from the left
                nz = math.sqrt(max(0.0, 1.0 - nx * nx))
                lv = 0.1 + 0.7 * max(0.0, nx * lx + nz * lz)
                if y == 14 or y == 23:  # seam under the dome, the foot
                    lv *= 0.45
                elif y in (18, 19) and int(x) % 8 in (3, 4):
                    lv *= 0.55          # ports around the ring
            s = min(4, max(0, int(lv * 5.0)))
            img[y * W + x] = OB_PAL + 7 + s
    return img


def explosion(game, addr, col):
    """The game's frame doubled: each pixel a 2 x 2 spark (bright corner)."""
    base, bright = (OB_PAL + 12, OB_PAL + 13) if col == 2 else (OB_PAL + 14, OB_PAL + 15)
    img = [0] * (W * H)
    for r in range(12):
        for c in range(32):
            if game[addr + 4 * r + c // 8] >> (7 - c % 8) & 1:
                for dy in range(2):
                    for dx in range(2):
                        img[(2 * r + dy) * W + 2 * c + dx] = bright if dx == dy == 0 else base
    return img


def arts(game):
    out = [ship(), turret()]
    out += [explosion(game, a, 2) for a in EXPL]
    out += [explosion(game, a, 3) for a in EXPL]
    assert len(out) == NART and all(len(a) == W * H for a in out)
    return out


def preview(path, imgs):
    pal = {0: (40, 60, 90)}
    hull = [(150, 150, 140), (110, 110, 100), (190, 190, 180), (230, 230, 220), (50, 50, 45),
            (60, 110, 200), (160, 210, 255)]
    for i, c in enumerate(hull):
        pal[OB_PAL + i] = c
    for i in range(5):
        v = 50 + 45 * i
        pal[OB_PAL + 7 + i] = (v, v // 2 + 20, v // 3)
    pal[OB_PAL + 12], pal[OB_PAL + 13] = (170, 170, 160), (255, 255, 240)
    pal[OB_PAL + 14], pal[OB_PAL + 15] = (230, 120, 40), (255, 230, 120)
    s = 3
    pw, ph = (W + 4) * len(imgs) * s, H * s
    px = bytearray(pw * ph * 3)
    for k, img in enumerate(imgs):
        for y in range(H):
            for x in range(W):
                c = pal[img[y * W + x]]
                for dy in range(s):
                    for dx in range(s):
                        o = ((y * s + dy) * pw + ((W + 4) * k + x) * s + dx) * 3
                        px[o:o + 3] = bytes(c)
    with open(path, "wb") as f:
        f.write(b"P6 %d %d 255\n" % (pw, ph) + bytes(px))


def main():
    game = open(sys.argv[1], "rb").read()
    imgs = arts(game)
    with open(sys.argv[2], "w") as f:
        f.write("; generated by objs.py - do not edit\n")
        f.write(f"OB_PAL = {OB_PAL}\nOB_W = {W}\nOB_H = {H}\nOB_NART = {NART}\n")
        f.write("ob_art:\n")
        for img in imgs:
            for y in range(H):
                f.write("        .byte " + ", ".join(str(v) for v in img[y * W:(y + 1) * W]) + "\n")
    if len(sys.argv) > 3:
        preview(sys.argv[3], imgs)


if __name__ == "__main__":
    main()
