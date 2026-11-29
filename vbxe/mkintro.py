"""
mkintro.py - the boot INTRO screen's picture and tables (intro.s, RAM bank $2D).

The picture is the approved mockup (analysis/cockpit-redesign/mock9.py intro(): the title screen's backdrop with its ridge, the header
"ETHERCORPS HOME FRONT NETWORK" in amber with a red LIVE tally, a rule, the body lines of analysis/story/intro.txt centred 10 px apart
from y 32, "STAY TUNED..." in amber, the rest lavender, the hint "PRESS START OR FIRE" in the 3x5 face) as a 336 x 208 overlay picture
(the title's geometry: 208 rows + 8 black lines, wide, overlay palette 3). The drawing is mock9.intro()'s, repeated here so that the
build does not import the mockup script (it pulls in genhr.py for the pilot-brief mockup); the backdrop is quantised as mkttl.py's.

The teletype reveal costs no drawing at run time: every body line with text is one 7-row XDL entry of its own (step 336) whose overlay
address points either at the line's rows with the text (shown) or at a copy of the plain backdrop rows behind it (hidden). intro.s
reveals a line by rewriting the 3 address bytes of its XDL entry in VRAM. Rows identical to the row above (the plain gradient) are
stored once and repeated by the XDL (RPTL, step 0), as mkttl.py does; identical hidden bands are stored once.

The LIVE tally (the 5 x 5 dot and the word) has a palette entry of its own (C_LIVE): intro.s blinks it by rewriting that one entry.

Writes (run in vbxe/):
  build/introimg.bin   the VRAM image (stored rows, the hidden bands, then the XDL at INTRO_XDL_OFF), RLE: (count 1..255, value) pairs
  build/intro.inc      ca65 equates: geometry, the VRAM map, the palette range, the LIVE colours
  build/introdat.inc   ca65 data: the palette, the reveal table (per body line: its XDL entry's address bytes
                       in VRAM and the shown rows' VRAM address; 0 = a blank line, a pause), the clearing BCB
  build/intro_preview.png  the picture with all lines shown (a check; ImageMagick)
"""
import os
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(HERE, "..", "analysis", "cockpit-redesign"))
from mock4 import Canvas, hexc  # noqa: E402
import mock4_title as T  # noqa: E402
from mkttl import backdrop_q, rle  # noqa: E402
import shift8 as S8  # noqa: E402   (SHIFT8: the XDL starts with S8.LEAD)

W, H = 336, 208
LINES = 216                             # the screen: 208 rows + 8 black lines (the title's geometry)
VRAM = 0x60000                          # the intro's VRAM (nothing else is in VRAM yet at boot; the launcher's uploads come later)
VRAM_MAX = 0x20000                      # it may use $60000..$7FFFF (asserted)
PAL0 = 170                              # overlay palette 3 entries 170.. (the launcher blacks palettes 2 and 3 right after the intro)
PAL_MAX = 60
STORY = os.path.join(HERE, "..", "analysis", "story", "intro.txt")
RED = hexc("#ff3a2a")                   # mock9: the LIVE tally on / off
RED_DIM = hexc("#5a1410")
LIVE_KEY = (1, 2, 3)                    # a sentinel colour: the LIVE pixels get their own palette entry
BAND_Y0, BAND_PITCH, BAND_H = 32, 10, 7


def story():
    txt = open(STORY).read().rstrip("\n").split("\n")
    return txt[0], txt[2:]              # the header line, (a blank line), the body


def draw(head, body, live=LIVE_KEY):
    """mock9.intro() with all lines shown; the LIVE tally in `live`"""
    cv = Canvas(W, H)
    T.backdrop(cv)
    name = head.split(" - ")[0]
    x0 = (W - (T.width(name) + 10 + T.width("LIVE"))) // 2
    T.bt(cv, name, x0, 12, T.AMBER)
    lx = x0 + T.width(name) + 10
    cv.rect(lx - 7, 13, 5, 5, live)
    T.bt(cv, "LIVE", lx, 12, live)
    cv.hline(24, W - 25, 23, T.DIM)
    y = BAND_Y0
    for s in body:
        if s:
            T.centre(cv, s, y, T.AMBER if s.startswith("STAY TUNED") else T.LABEL)
        y += BAND_PITCH
    hint = "PRESS START OR FIRE"
    cv.stext(hint, (W - (4 * len(hint) - 1)) // 2, 199, hexc("#6a5a98"))
    return cv


def main():
    head, body = story()
    full = draw(head, body)
    bg = Canvas(W, H)
    T.backdrop(bg)
    q = backdrop_q()
    pal = []

    def idx(c):
        c = tuple(c)
        if c not in pal:
            pal.append(c)
            assert len(pal) <= PAL_MAX, "palette overflow"
        return PAL0 + pal.index(c)

    idx((0, 0, 0))                      # entry PAL0: black (row 0, the 8 lines below the picture)
    live = idx(LIVE_KEY)
    pic = [bytes(idx(full.get(x, y) if full.get(x, y) != bg.get(x, y) else q.get(x, y)) for x in range(W)) for y in range(H)]
    hid = [bytes(idx(q.get(x, y)) for x in range(W)) for y in range(H)]
    assert pic[0] == bytes([PAL0]) * W, "row 0 must be black (the 8 lines below the picture show it)"
    pal[live - PAL0] = tuple(RED)
    # the bands: one per body line with text
    bands = {}                          # body index -> first row
    for i, s in enumerate(body):
        y = BAND_Y0 + BAND_PITCH * i
        if s:
            assert y + BAND_H <= H
            bands[i] = y
    brow = {}
    for y in bands.values():
        for j in range(BAND_H):
            brow[y + j] = y
    for y in range(BAND_Y0, BAND_Y0 + BAND_PITCH * len(body)):      # the body's text lies inside its bands (the gaps stay backdrop)
        assert y in brow or pic[y] == hid[y], "row %d: text outside a band" % y
    # segments over the rows: ["B", y, 7] a band, ["R", y, n] a row repeated n times, ["U", y, n] n unique rows
    segs = []
    y = 0
    while y < H:
        if y in brow:
            segs.append(["B", y, BAND_H])
            y += BAND_H
            continue
        n = 1
        while y + n < H and (y + n) not in brow and pic[y + n] == pic[y] and n < 256:
            n += 1
        if n > 1:
            segs.append(["R", y, n])
        elif segs and segs[-1][0] == "U" and segs[-1][2] < 256:
            segs[-1][2] += 1
        else:
            segs.append(["U", y, 1])
        y += n
    stored = bytearray()
    soff = []
    for kind, y, n in segs:
        soff.append(len(stored))
        if kind == "R":
            stored += pic[y]
        else:
            for j in range(n):
                stored += pic[y + j]
    hidoff = {}                         # band row -> offset of its hidden copy (identical copies stored once)
    seen = {}
    for y in sorted(bands.values()):
        blob = b"".join(hid[y + j] for j in range(BAND_H))
        if blob not in seen:
            seen[blob] = len(stored)
            stored += blob
        hidoff[y] = seen[blob]
    size = len(stored)
    xdl = bytearray(S8.LEAD)            # (SHIFT8: lines 8..15 off; entry_at below counts it, so the reveal table follows)
    entry_at = {}                       # band row -> offset of its XDL entry in the XDL
    shown_at = {}

    def entry(addr, n, step):
        xdl.extend([0x62, 0x08, n - 1, addr & 255, (addr >> 8) & 255, (addr >> 16) & 255, step & 255, step >> 8, 0x02 | 3 << 4, 0xFF])

    for k, (kind, y, n) in enumerate(segs):
        if kind == "B":
            entry_at[y] = len(xdl)
            shown_at[y] = VRAM + soff[k]
            entry(VRAM + hidoff[y], n, W)            # hidden at first
        else:
            entry(VRAM + soff[k], n, 0 if kind == "R" else W)
    entry(VRAM + 0, LINES - H, 0)
    xdl.extend([0x14, 0x80])                        # OVOFF + MAPOFF, END
    xdl_off = (size + 15) & ~15
    usize = xdl_off + len(xdl)
    # the clearing BCB (fill 0, 256 bytes x lines) right behind the XDL; the cleared range covers the BCB too (it is read first)
    bcb_off = (usize + 15) & ~15
    nbcb = 1
    while True:                                     # 256 lines (64 KB) a BCB; the cleared range covers every BCB of the list too
        clr_lines = (bcb_off + 21 * nbcb + 255) // 256
        if (clr_lines + 255) // 256 <= nbcb:
            break
        nbcb += 1
    assert clr_lines <= 512 and VRAM + clr_lines * 256 <= VRAM + VRAM_MAX, "the intro's VRAM is too large"
    bcbs = []
    done = 0
    while done < clr_lines:
        n = min(256, clr_lines - done)
        d = VRAM + done * 256
        bcbs.append([0, 0, 0, 0, 0, 0, d & 255, (d >> 8) & 255, d >> 16, 0x00, 0x01, 1, 0xFF, 0x00, n - 1, 0, 0, 0, 0, 0, 0])
        done += n
    for b in bcbs[:-1]:
        b[20] = 0x08                                # NEXT
    stream = stored + bytes(xdl_off - size) + xdl
    packed = rle(stream)
    open(os.path.join("build", "introimg.bin"), "wb").write(packed)
    with open(os.path.join("build", "intro.inc"), "w") as f:
        f.write("; generated by mkintro.py - do not edit\n")
        f.write(f"INTRO_VRAM = ${VRAM:X}\nINTRO_LINES = {LINES}\nINTRO_USIZE = {usize}\nINTRO_XDL = ${VRAM + xdl_off:X}\n")
        f.write(f"INTRO_BCB = ${VRAM + bcb_off:X}\nINTRO_BCB_LEN = {21 * len(bcbs)}\nINTRO_CLR_END = ${VRAM + clr_lines * 256:X}\n")
        f.write(f"INTRO_PAL0 = {PAL0}\nINTRO_NPAL = {len(pal)}\nC_LIVE = {live}\nINTRO_NBODY = {len(body)}\n")
        f.write(f"LIVE_ON_R = {RED[0]}\nLIVE_ON_G = {RED[1]}\nLIVE_ON_B = {RED[2]}\n")
        f.write(f"LIVE_OFF_R = {RED_DIM[0]}\nLIVE_OFF_G = {RED_DIM[1]}\nLIVE_OFF_B = {RED_DIM[2]}\n")
    with open(os.path.join("build", "introdat.inc"), "w") as f:
        f.write("; generated by mkintro.py - do not edit (data: included inside intro.s's segment)\n")
        f.write("intro_pal:\n")
        for c in pal:
            f.write(f"        .byte {c[0]}, {c[1]}, {c[2]}\n")
        f.write("; per body line (intro.txt from its 3rd line): the VRAM address of its XDL entry's 3 overlay-address bytes (0: a blank line, a\n")
        f.write("; pause), then the address of its shown rows\n")
        f.write("intro_rev:\n")
        for i in range(len(body)):
            if i in bands:
                y = bands[i]
                a = VRAM + xdl_off + entry_at[y] + 3
                f.write(f"        .faraddr ${a:X}, ${shown_at[y]:X}   ; {body[i]}\n")
            else:
                f.write("        .faraddr 0, 0\n")
        f.write("intro_bcb:                       ; fill 0 over the intro's VRAM (BCB in VRAM at INTRO_BCB)\n")
        for b in bcbs:
            f.write("        .byte " + ", ".join(f"${v:02X}" for v in b) + "\n")
    # the preview: the picture with every line shown
    ppm = os.path.join("build", "intro_preview.ppm")
    with open(ppm, "wb") as f:
        f.write(b"P6\n%d %d\n255\n" % (W, H))
        for y in range(H):
            for x in range(W):
                f.write(bytes(pal[pic[y][x] - PAL0]))
    try:                                            # (a check only: no ImageMagick, no PNG)
        subprocess.run(["magick", ppm, "-scale", "400%", os.path.join("build", "intro_preview.png")], check=True)
        os.remove(ppm)
    except (OSError, subprocess.CalledProcessError):
        pass
    nb = sum(1 for s in segs if s[0] == "B")
    print(f"introimg.bin {len(packed)} bytes (RLE of {usize} VRAM bytes: {size // W} stored rows, {nb} bands, {len(seen)} hidden copies), "
          f"XDL {len(xdl)} at +${xdl_off:X}, clear {clr_lines} lines, palette {len(pal)} of {PAL_MAX}")


if __name__ == "__main__":
    main()
