"""
mkttl.py - step 5: the title screen's static picture and tables (ttl.s).

The picture is the agreed mockup (analysis/cockpit-redesign/mock4_title.py -> title(): the backdrop with its ridge, RESCUE ON
FRACTALUS! at 2x with the gradient and shadow, the credits line, the labels, "BY D.FOX ...", the 3x5 sidenote) as a 336 x 208
overlay picture. Only the four VALUES (STARTING LEVEL, RANKING LEVEL, LAST SCORE, HIGH SCORE) are left out: ttl.s draws them at run
time from the game's own text screen ($365B..) into a shadow copy and uploads the changed rows.

The 208 rows do not fit the 64 KB VRAM region the picture may borrow ($70000..$7FFFF, saved / restored through RAM like the options
page does) as a plain bitmap (69,888 B), and the picture is mostly a gradient: rows that are identical to the row above (the plain
gradient between the text rows) are stored once and repeated by the XDL (step 0, RPTL). Rows of the four value bands are never shared
(they are drawn into at run time). The stored rows are laid out in order; the XDL follows them.

The release version (VER1): the 3x5 credits line at the bottom ends with "  V<version>" (recentred). The version comes from the file
named by the only argument (the Makefile passes build/version.sel, a copy of ../VERSION that changes only when VERSION does): upper
case, the 3x5 face's characters only (A-Y less Q/Z, 0-9, '.', '-', '/'), at most VER_MAX characters (longer ones are cut, ending in
'.'), so the line keeps a 4-px margin either side. No dates or hashes: the image depends only on that string.

Run (in vbxe/): python3 -I mkttl.py build/version.sel

Writes (run in vbxe/):
  build/ttlimg.bin   the stored rows, RLE: (count 1..255, value) pairs, TTL_SIZE bytes unpacked, palette indices (overlay palette 3, TTL_PAL0..)
  build/ttlxdl.bin   the picture's XDL (TTL_XDL_LEN bytes; its VRAM address = TTL_VRAM + TTL_XDL_OFF) and the black screen's XDL (BLK_XDL form)
  build/ttlpg.inc    ca65 equates: geometry, offsets, the named colour indices
  build/ttldat.inc   ca65 data: the palette, the bands' backdrop indices, the digit font
  build/ttl_preview.png  the picture as the XDL shows it (with sample values drawn), for the check
  build/ttlh.bin     the Hall of Fame picture (build_hof)
  build/ttlc.bin, ttlcpg.inc, ttlcdat.inc, ttlc_preview.png   CRED1: the credits page (build_credits; used with CREDITS=1 only)
"""
import math
import os
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(HERE, "..", "analysis", "cockpit-redesign"))
from font67 import F67  # noqa: E402
from mock4 import Canvas, GREEN, hexc, lerp  # noqa: E402
import mock4_title as T  # noqa: E402
import shift8 as S8  # noqa: E402   (SHIFT8: the XDL starts with S8.LEAD)

W, H = 336, 208
TTL_VRAM = 0x70000
TTL_LINES = 216                         # the screen: the picture's 208 rows + 8 black lines (the first stored row)
TTL_PAL0 = 170                          # overlay palette 3 entries 170.. (the options page's range: 170..229, rewritten after the page)
TTL_PAL_MAX = 60
NGRAD = 16

# the four value bands: first row, 7 rows each (the mockup's text rows); value right edge x = 278 (mock4_title: vx)
BANDS = [92, 102, 124, 134]             # STARTING LEVEL, RANKING LEVEL, LAST SCORE, HIGH SCORE
BAND_H = 7
VX = 278                                # right edge of a value (the last digit's last column + 1)
ERASE_X0 = 218                          # the erased zone of a value: x 218..VX+3 (8 digits at pitch 7 = 55 px start at 223)
ERASE_W = 64
VER_MAX = 12                            # the credits line: 66 + 3 ("  V") + 12 = 81 chars = 323 px of the 336 (6 px margins)


def grad_level(y):
    return min(NGRAD - 1, int(y / float(H) * NGRAD))


def grad_colour(k):
    return lerp(hexc("#000000"), hexc("#140a24"), k / float(NGRAD - 1))


def ridge_top(x):
    # the mockup's ridge (mock4_title.backdrop)
    return int(184 - 9 * (0.55 * math.sin(x / 21.0 + 0.7) + 0.3 * math.sin(x / 8.3 + 2.1) + 0.15 * math.sin(x / 3.9)))


def ridge_colour(t):
    return lerp(hexc("#24123a"), hexc("#0c0614"), min(5, int(t * 6)) / 5.0)


def backdrop_q():
    """the mockup's backdrop in the quantised form the palette allows (16 gradient steps, 6 ridge steps), as the options page's"""
    cv = Canvas(W, H)
    for y in range(H):
        cv.hline(0, W - 1, y, grad_colour(grad_level(y)))
    for x in range(W):
        top = ridge_top(x)
        for y in range(top, H):
            cv.set(x, y, ridge_colour((y - top) / 24.0))
        cv.set(x, top, hexc("#3c2260"))
    return cv


def read_version(path):
    """the version string for the credits line (see the header): upper case, checked against the 3x5 face, cut to VER_MAX"""
    v = open(path).read().strip().upper()
    assert v, "%s: empty version" % path
    from mock4 import SMF
    bad = sorted(set(ch for ch in v if ch not in SMF))
    assert not bad, "%s: version %r has characters the 3x5 face lacks: %r" % (path, v, "".join(bad))
    if len(v) > VER_MAX:
        v = v[:VER_MAX - 1] + "."
    return v


def static_canvas(version=None):
    """the mockup with blank values: a pixel the mockup drew over its own backdrop keeps its colour, the rest is the quantised backdrop"""
    full = T.title(level="", rank="", last="", high="", version=version)
    bg = Canvas(W, H)
    T.backdrop(bg)
    q = backdrop_q()
    out = Canvas(W, H)
    for y in range(H):
        for x in range(W):
            c = full.get(x, y)
            out.set(x, y, c if c != bg.get(x, y) else q.get(x, y))
    return out


def rle(data):
    out = bytearray()
    i = 0
    while i < len(data):
        v = data[i]
        n = 1
        while i + n < len(data) and data[i + n] == v and n < 255:
            n += 1
        out += bytes((n, v))
        i += n
    return bytes(out)


def layout(rows, bands, band_h=BAND_H):
    """rows -> stored rows + XDL: rows identical to the one above are stored once and repeated (RPTL); the rows of every band are never
    shared and each band lies whole in one unique block. Returns segs, stored, size, band offsets, xdl, xdl_off, 4K banks."""
    dyn = set()
    starts = set(bands)
    for b in bands:
        dyn.update(range(b, b + band_h))
    segs = []
    y = 0
    while y < H:
        n = 1
        if y not in dyn:
            while y + n < H and (y + n) not in dyn and rows[y + n] == rows[y]:
                n += 1
        if n > 1:
            while n > 256:
                segs.append(["R", y, 256])
                y += 256
                n -= 256
            segs.append(["R", y, n])
        else:
            if segs and segs[-1][0] == "U" and segs[-1][2] < 256 and y not in starts:
                segs[-1][2] += 1
            else:
                segs.append(["U", y, 1])
        y += n
    stored = bytearray()
    off = {}
    for k, (kind, y, n) in enumerate(segs):
        off[k] = len(stored)
        if kind == "R":
            stored += rows[y]
        else:
            for j in range(n):
                stored += rows[y + j]
    size = len(stored)
    bandoff = []
    for b in bands:
        for k, (kind, y, n) in enumerate(segs):
            if kind == "U" and y <= b and b + band_h <= y + n:
                bandoff.append(off[k] + (b - y) * W)
                break
        else:
            raise SystemExit("band %d is not in one unique block" % b)
    xdl = bytearray(S8.LEAD)                # (SHIFT8: lines 8..15 off, the picture from line 16)

    def entry(addr, n, step):
        xdl.extend([0x62, 0x08, n - 1, addr & 255, (addr >> 8) & 255, (addr >> 16) & 255, step & 255, step >> 8,
                    0x02 | 3 << 4, 0xFF])

    for k, (kind, y, n) in enumerate(segs):
        entry(TTL_VRAM + off[k], n, 0 if kind == "R" else W)
    entry(TTL_VRAM + 0, TTL_LINES - H, 0)
    xdl.extend([0x14, 0x80])
    xdl_off = (size + 15) & ~15
    banks = (xdl_off + len(xdl) + 4095) // 4096
    assert xdl_off + len(xdl) <= 0x10000
    return segs, bytes(stored), size, bandoff, bytes(xdl), xdl_off, banks


HY0 = 50                                # the Hall of Fame's first table row, pitch 11 (the mockup's hy + 14)
HFOOT = 170                             # the footer row
HBANDS = [HY0 + 11 * i for i in range(10)] + [HFOOT]


def hof_static(legend=True):
    """the Hall of Fame mockup (mock4_title.halloffame) without the table rows and the footer's disk text: backdrop, heading, column heads,
    the rule, the footer's left part. Same rule as static_canvas: pixels the mockup drew keep their colour, the rest is the quantised backdrop."""
    def draw(cv):
        s = "HALL OF FAME"
        T.big(cv, s, (W - (14 * (len(s) - 1) + 12)) // 2, 10)
        x_rank, x_name, x_score, x_lv = 30, 58, 170, 234
        hy = 36
        for t, x in (("NO", x_rank), ("NAME", x_name), ("SCORE", x_score + T.width("000000") - T.width("SCORE")), ("LEVELS", x_lv)):
            T.bt(cv, t, x, hy, T.DIM)
        cv.hline(28, W - 29, hy + 9, T.DIM)
        if legend:
            cv.rect(28, 172, 3, 3, T.CYAN)
            T.bt(cv, "COMMUNITY RECORDS", 36, 170, T.CYAN)
    full = Canvas(W, H)
    T.backdrop(full)
    bg = Canvas(W, H)
    T.backdrop(bg)
    draw(full)
    q = backdrop_q()
    out = Canvas(W, H)
    for y in range(H):
        for x in range(W):
            c = full.get(x, y)
            out.set(x, y, c if c != bg.get(x, y) else q.get(x, y))
    return out


def build_hof():
    """the Hall of Fame picture (bank $2C: build/ttlh.bin = RLE of the stored rows + the XDL, then the clean footer band) and its tables"""
    cv = hof_static()
    pal = []

    def idx(c):
        c = tuple(c)
        if c not in pal:
            pal.append(c)
            assert len(pal) <= TTL_PAL_MAX, "hof palette overflow"
        return TTL_PAL0 + pal.index(c)

    rows = [bytes(idx(cv.get(x, y)) for x in range(W)) for y in range(H)]
    assert rows[0][0] == TTL_PAL0 and pal[0] == (0, 0, 0)
    names = [("AMBER", T.VALUE), ("CYAN", T.CYAN), ("LABEL", T.LABEL), ("DIM", T.DIM), ("GREEN", GREEN)]
    for n, c in names:
        idx(c)
    bandbg = [[idx(grad_colour(grad_level(b + j))) for j in range(BAND_H)] for b in HBANDS[:10]]
    segs, stored, size, bandoff, xdl, xdl_off, banks = layout(rows, HBANDS)
    stream = stored + bytes(xdl_off - size) + xdl
    packed = rle(stream)
    foot = b"".join(rows[HFOOT + j] for j in range(BAND_H))
    cv2 = hof_static(legend=False)          # H2: the footer band without the community legend (the name entry's "NEW HIGH SCORE: TYPE NAME")
    foot2 = b"".join(bytes(idx(cv2.get(x, HFOOT + j)) for x in range(W)) for j in range(BAND_H))
    open(os.path.join("build", "ttlh.bin"), "wb").write(packed + foot + foot2)
    inc = (f"HOF_NPAL = {len(pal)}\nHOF_XDL_OFF = ${xdl_off:X}\nHOF_XDL_LEN = {len(xdl)}\nHOF_USIZE = {xdl_off + len(xdl)}\n"
           f"HOF_NBANK = {banks}\nHOFB_FOOT = {len(packed)}\nHOFB_FOOT2 = {len(packed) + len(foot)}\n")
    for i, o in enumerate(bandoff):
        inc += f"HOF_BAND{i} = {o}\n"
    for n, c in names:
        inc += f"CH_{n} = {idx(c)}\n"
    dat = "hof_pal:\n" + "".join(f"        .byte {c[0]}, {c[1]}, {c[2]}\n" for c in pal)
    dat += "hof_bandbg:                      ; the backdrop's palette index of each table row's 7 rows\n"
    for r in bandbg:
        dat += "        .byte " + ", ".join(str(v) for v in r) + "\n"
    dat += "hof_bandoff:\n        .word " + ", ".join(f"HOF_BAND{i}" for i in range(11)) + "\n"
    dat += "hf_font:                         ; ASCII 32..95, 7 rows of 6 bits (leftmost pixel = bit 5; the glyphs the face lacks are blank)\n"
    for c in range(32, 96):
        g = F67.get(chr(c), [0] * 7)
        dat += "        .byte " + ", ".join(f"${r:02X}" for r in g) + f"   ; {chr(c)}\n"
    print(f"ttlh.bin {len(packed)} + {len(foot)} bytes, {len(stored) // W} stored rows, XDL {len(xdl)} at +${xdl_off:X}, {banks} banks, palette {len(pal)}")
    return {"inc": inc, "dat": dat, "banks": banks}


CRB_OFF = 0x4000                        # CRED1: the credits picture's place in RAM bank $2C ($2C4000.., behind ttlh.bin)


def build_credits():
    """CRED1: the credits page (analysis/credits/mock_credits.py credits()), static: the same rule as hof_static (pixels the mockup drew keep their
    colour, the rest is the quantised backdrop), its own palette C (overlay palette 3 entries TTL_PAL0..), the shared layout() with no bands (rows
    identical to the one above are repeated by the XDL). build/ttlc.bin = RLE of the stored rows + the XDL (linear $2C0000 + CRB_OFF, mkcar.py with
    CREDITS=1); build/ttlcpg.inc / ttlcdat.inc = its equates / palette (ttl.s includes them only with -D CREDITS, so CREDITS=0 is unchanged)."""
    sys.path.insert(0, os.path.join(HERE, "..", "analysis", "credits"))
    import mock_credits as C
    full = C.credits()
    bg = Canvas(W, H)
    T.backdrop(bg)
    q = backdrop_q()
    pal = []

    def idx(c):
        c = tuple(c)
        if c not in pal:
            pal.append(c)
            assert len(pal) <= TTL_PAL_MAX, "credits palette overflow"
        return TTL_PAL0 + pal.index(c)

    rows = []
    for y in range(H):
        r = bytearray()
        for x in range(W):
            c = full.get(x, y)
            r.append(idx(c if c != bg.get(x, y) else q.get(x, y)))
        rows.append(bytes(r))
    assert rows[0] == bytes([TTL_PAL0]) * W and pal[0] == (0, 0, 0)     # (the XDL's 8 black lines show stored row 0)
    segs, stored, size, bandoff, xdl, xdl_off, banks = layout(rows, [])
    stream = stored + bytes(xdl_off - size) + xdl
    packed = rle(stream)
    hofb = os.path.getsize(os.path.join("build", "ttlh.bin"))
    assert hofb <= CRB_OFF, "ttlh.bin (%d bytes) runs into the credits picture at $2C%04X" % (hofb, CRB_OFF)
    assert CRB_OFF + len(packed) <= 0x10000, "the credits picture does not fit in bank $2C"
    open(os.path.join("build", "ttlc.bin"), "wb").write(packed)
    with open(os.path.join("build", "ttlcpg.inc"), "w") as f:
        f.write("; generated by mkttl.py - do not edit (CRED1: the credits page; ttl.s includes it with -D CREDITS only)\n")
        f.write(f"CRD_NPAL = {len(pal)}\nCRD_XDL_OFF = ${xdl_off:X}\nCRD_XDL_LEN = {len(xdl)}\nCRD_USIZE = {xdl_off + len(xdl)}\n"
                f"CRD_NBANK = {banks}\nCRB_OFF = ${CRB_OFF:X}\nCRB_LEN = {len(packed)}\n")
    with open(os.path.join("build", "ttlcdat.inc"), "w") as f:
        f.write("; generated by mkttl.py - do not edit (CRED1: the credits page's palette C; ttl.s includes it with -D CREDITS only)\n")
        f.write("crd_pal:\n" + "".join(f"        .byte {c[0]}, {c[1]}, {c[2]}\n" for c in pal))
    prev = os.path.join("build", "ttlc_preview.ppm")    # the picture as the XDL shows it (a check)
    with open(prev, "wb") as f:
        f.write(b"P6\n%d %d\n255\n" % (W, H))
        for y in range(H):
            for x in range(W):
                f.write(bytes(pal[rows[y][x] - TTL_PAL0]))
    try:
        subprocess.run(["magick", prev, "-scale", "300%", os.path.join("build", "ttlc_preview.png")], check=True)
        os.remove(prev)
    except (OSError, subprocess.CalledProcessError):
        pass
    print(f"ttlc.bin {len(packed)} bytes at $2C{CRB_OFF:04X} (RLE of {size} stored bytes = {size // W} rows, {len(segs)} segments), XDL {len(xdl)} "
          f"at +${xdl_off:X}, {banks} banks, palette {len(pal)} of {TTL_PAL_MAX}")
    return banks


def main():
    if len(sys.argv) != 2:
        raise SystemExit("usage: python3 -I mkttl.py build/version.sel")
    version = read_version(sys.argv[1])
    cv = static_canvas(version)
    pal = []

    def idx(c):
        c = tuple(c)
        if c not in pal:
            pal.append(c)
            assert len(pal) <= TTL_PAL_MAX, "palette overflow"
        return TTL_PAL0 + pal.index(c)

    rows = [bytes(idx(cv.get(x, y)) for x in range(W)) for y in range(H)]
    assert rows[0][0] == TTL_PAL0 and pal[0] == (0, 0, 0)
    named = [("VALUE", T.VALUE)]
    for n, c in named:
        idx(c)
    blk = bytearray([0x62, 0x08, TTL_LINES - 1, 0, 0, 0, 0, 0, 0x02 | 3 << 4, 0xFF, 0x14, 0x80])   # (the black screen's XDL: ttl.s builds its own)
    lay = layout(rows, BANDS)
    segs, stored, size, bandoff, xdl, xdl_off, banks = lay
    bandbg = [[idx(grad_colour(grad_level(b + j))) for j in range(BAND_H)] for b in BANDS]
    hof = build_hof()
    banks = max(banks, hof['banks'])
    crd_banks = build_credits()             # (CRED1; after build_hof: it checks ttlh.bin's size)
    assert crd_banks <= banks, "the credits picture needs %d 4K banks, the borrowed region is %d" % (crd_banks, banks)
    packed = rle(bytes(stored))
    open(os.path.join("build", "ttlimg.bin"), "wb").write(packed)
    open(os.path.join("build", "ttlxdl.bin"), "wb").write(bytes(xdl))
    with open(os.path.join("build", "ttlpg.inc"), "w") as f:
        f.write("; generated by mkttl.py - do not edit\n")
        f.write(f"TTL_W = {W}\nTTL_H = {H}\nTTL_LINES = {TTL_LINES}\nTTL_VRAM = ${TTL_VRAM:X}\nTTL_SIZE = {size}\n")
        f.write(f"TTL_XDL_OFF = ${xdl_off:X}\nTTL_XDL_LEN = {len(xdl)}\nTTL_NBANK = {banks}\n")
        f.write(f"TTL_PAL0 = {TTL_PAL0}\nTTL_NPAL = {len(pal)}\nTTL_NBLK_LEN = {len(blk)}\n")
        f.write(f"TTL_BANDH = {BAND_H}\nTTL_VX = {VX}\nTTL_ERASE_X0 = {ERASE_X0}\nTTL_ERASE_W = {ERASE_W}\n")
        for i, o in enumerate(bandoff):
            f.write(f"TTL_BAND{i} = {o}\n")
        for n, c in named:
            f.write(f"C_{n} = {idx(c)}\n")
        f.write(hof["inc"])
    with open(os.path.join("build", "ttldat.inc"), "w") as f:
        f.write("; generated by mkttl.py - do not edit (data: included inside ttl.s's segment)\n")
        f.write("ttl_pal:\n")
        for c in pal:
            f.write(f"        .byte {c[0]}, {c[1]}, {c[2]}\n")
        f.write("ttl_bandbg:                      ; the backdrop's palette index of each band's 7 rows\n")
        for r in bandbg:
            f.write("        .byte " + ", ".join(str(v) for v in r) + "\n")
        f.write("ttl_font:                        ; the bold 6 x 7 digits 0..9 (font67.py): 7 rows of 6 bits, leftmost pixel = bit 5\n")
        for d in "0123456789":
            f.write("        .byte " + ", ".join(f"${r:02X}" for r in F67[d]) + f"   ; {d}\n")
        f.write(hof["dat"])
    # the picture as the XDL shows it, with sample values drawn (a check)
    prev = Canvas(W, H)
    for y in range(H):
        for x in range(W):
            prev.set(x, y, cv.get(x, y))
    for b, s in zip(BANDS, ("4", "", "48210", "213829")):
        if s:
            T.bt(prev, s, VX - T.width(s), b, T.VALUE)
    ppm = os.path.join("build", "ttl_preview.ppm")
    with open(ppm, "wb") as f:
        f.write(b"P6\n%d %d\n255\n" % (W, H))
        for y in range(H):
            for x in range(W):
                f.write(bytes(prev.get(x, y)))
    try:                                    # (the preview is only a check: no ImageMagick, no PNG)
        subprocess.run(["magick", ppm, "-scale", "300%", os.path.join("build", "ttl_preview.png")], check=True)
        os.remove(ppm)
    except (OSError, subprocess.CalledProcessError):
        pass
    print(f"title version: V{version}")
    print(f"ttlimg.bin {len(packed)} bytes (RLE of {size} stored bytes = {size // W} rows, {len(segs)} segments), XDL {len(xdl)} bytes "
          f"at +${xdl_off:X}, {banks} banks, palette {len(pal)} of {TTL_PAL_MAX} entries, bands {bandoff}")


if __name__ == "__main__":
    main()
