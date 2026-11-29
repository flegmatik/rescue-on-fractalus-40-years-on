"""
ahbake.py - the baked attitude-indicator images (cockpit v4, C3).

The game draws its AH ball (player 2) from `$4B43 + $4547[bank]`: 21 rows of 8 bits (4 overlay pixels a bit), the ground
as bits, for the 11 banks 0..10 (`$291C`, 7 frames delayed from `$2871` = `$24` + 5 + carry of `$23`, `$8EAB`; `$24` is clamped
to -5..+4 by `$8D94`: bank 0..10) at the row `$87 + $291D` (`$2873` = `$29` + 12 + carry of `$28`, `$8EA1`; `$29` is clamped
to -12..+11 by `$8DC7`: pitch 0..24). Our window is drawn by the CPU (panel.s ahdraw) from one image per bank: the horizon's slope fitted from the game's own table, the
ground in 3-row stripes parallel to the horizon, the sky as 6 gradient steps attached to the horizon, a white horizon line.
An image is IW x IH (43 x 59), the horizon at the centre column in row IH0 = 29; the window row r shows image row
r + 26 - pitch.
"""
import math
import os

HERE = os.path.dirname(os.path.abspath(__file__))
IW, IH, IH0 = 43, 59, 29
CX = 96                                     # the plate's centre column (dash.AH_PLATE)
SKY_RANGE = 22.0                            # rows above the horizon over which the sky goes from light to dark


def game_table():
    """(slot table $4547 (11 bytes), pattern data $4B43..) from the cart's game image (build/side/rfgame.64k); the same bytes
    from analysis/ram.bin when the game image is not on this machine."""
    for p in (os.path.join(HERE, "build", "side", "rfgame.64k"), os.path.join(HERE, "..", "analysis", "ram.bin")):
        if os.path.exists(p):
            d = open(p, "rb").read()
            return d, p
    raise SystemExit("ahbake: no game image (build/side/rfgame.64k, analysis/ram.bin)")


def patterns():
    d, _ = game_table()
    return [list(d[0x4B43 + d[0x4547 + b]:0x4B43 + d[0x4547 + b] + 21]) for b in range(11)]


def slopes():
    """Horizon slope (rows per pixel, + = the horizon falls to the right) per bank 0..10, fitted from the game's patterns
    (banks 5..10: the leftmost ground bit of each partial row; banks 0..4 are their mirror images: asserted)."""
    pat = patterns()
    rev = lambda v: int("{:08b}".format(v)[::-1], 2)
    for b in range(11):
        assert pat[b] == [rev(v) for v in pat[10 - b]], "bank %d is not the mirror of bank %d" % (b, 10 - b)
    out = [0.0] * 11
    for b in range(5, 11):
        pts = []
        for r, v in enumerate(pat[b]):
            if v in (0, 0xFF):
                continue
            for bit in range(8):
                if v & (0x80 >> bit):
                    pts.append((bit * 4, r))
                    break
        if len(pts) >= 3:
            n = len(pts)
            sx, sy = sum(p[0] for p in pts), sum(p[1] for p in pts)
            sxx, sxy = sum(p[0] ** 2 for p in pts), sum(p[0] * p[1] for p in pts)
            s = (n * sxy - sx * sy) / (n * sxx - sx * sx)
        else:
            s = 0.0
        q = round(s * 8) / 8.0
        assert abs(s - q) < 0.02, (b, s)
        out[b] = q
    for b in range(5):
        out[b] = -out[10 - b]
    assert out[5] == 0 and out == sorted(out, reverse=True) and out[10] == -0.75
    return out


def bake(win, x0, sky, g0, g1, white):
    """11 banks x IH rows x IW columns of palette indices (the window's x from x0; columns outside the plate's rounded
    corners are never copied, but filled the same). sky: 6 indices dark -> light."""
    out = bytearray()
    for s in slopes():
        for ir in range(IH):
            for i in range(IW):
                x = x0 + i
                h = IH0 + s * (x + 0.5 - CX)
                y = ir + 0.5
                if y < h:
                    t = 1 - min(1.0, (h - y) / SKY_RANGE)
                    c = sky[min(5, int(t * 6))]
                else:
                    c = g1 if int((y - h) / 3) % 2 else g0
                if ir == int(h):
                    c = white
                out.append(c)
    assert len(out) == 11 * IH * IW
    return bytes(out)


if __name__ == "__main__":
    print("slopes:", slopes(), "from", game_table()[1])
