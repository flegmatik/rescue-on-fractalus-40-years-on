"""
mock4_title.py - the title screen (the game's text screen after the bay idles, $5A02) touched up in the cockpit's new
bold font, and the new Hall of Fame pages (high-score table, name entry). 336 x 208, as the overlay.

The game's title text (game image): RESCUE ON FRACTALUS! / (c)1985 LUCASFILM LTD. / STARTING LEVEL: / RANKING
LEVEL: / LAST SCORE: / HIGH SCORE: (and "by d.fox l.carpenter c.kellner p.langston"). The seed scores come from the
community list (score.txt on the USB archive); names are upper case (the game's character set has no lower case).

Run: python3 mock4_title.py [outdir] -> mock4-title.png, mock4-halloffame.png, mock4-newscore.png (4x).
"""
import math
import os
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mock4 import Canvas, FONT, bold, hexc, lerp, blend, save_ppm, AMBER, GREEN  # noqa: E402

W, H = 336, 208
TITLE_TOP, TITLE_BOT = hexc("#ffe0a0"), hexc("#e8603a")
COPY = hexc("#d070b0")
LABEL = hexc("#a88cff")
VALUE = AMBER
DIM = hexc("#4a3a78")
CYAN = hexc("#7fd0f0")

# the community records (score.txt): name, score, starting level, highest level reached (None: not stated)
SEED = [("MCKONG", 213829, 16, 28), ("JBLENKLE", 129153, 1, None), ("JBLENKLE", 101237, None, None),
        ("ADAM242", 99714, None, None), ("ADAM242", 72307, None, 12)]
LOCAL = [("PLAYER", 48210, 4, 9), ("PLAYER", 31775, 1, 6)]          # (examples of scores saved on the disk)


def big(cv, s, x, y, scale=2, pitch=14):
    """the bold 6x7 font scaled 2x, a vertical gradient, a dark 1-px drop shadow."""
    for pass_ in (0, 1):
        xx = x
        for ch in s:
            g = bold(FONT[ch])
            for r in range(7):
                c = lerp(TITLE_TOP, TITLE_BOT, r / 6.0) if pass_ else hexc("#3a1408")
                for i in range(6):
                    if g[r][i]:
                        off = 0 if pass_ else 1
                        cv.rect(xx + i * scale + off, y + r * scale + off, scale, scale, c)
            xx += pitch


def bt(cv, s, x, y, c, pitch=7):
    cv.btext(s, x, y, c, pitch=pitch)


def width(s, pitch=7):
    return pitch * (len(s) - 1) + 6


def centre(cv, s, y, c, pitch=7):
    bt(cv, s, (W - width(s, pitch)) // 2, y, c, pitch)


def backdrop(cv):
    """near-black with a faint violet gradient and a dark fractal ridge at the bottom."""
    for y in range(H):
        cv.hline(0, W - 1, y, lerp(hexc("#000000"), hexc("#140a24"), y / H))
    for x in range(W):
        top = int(184 - 9 * (0.55 * math.sin(x / 21.0 + 0.7) + 0.3 * math.sin(x / 8.3 + 2.1)
                             + 0.15 * math.sin(x / 3.9)))
        for y in range(top, H):
            cv.set(x, y, lerp(hexc("#24123a"), hexc("#0c0614"), (y - top) / 24.0))
        cv.set(x, top, hexc("#3c2260"))


def title(level=4, rank="", last=0, high=213829, version=None):
    cv = Canvas(W, H)
    backdrop(cv)
    s = "RESCUE ON FRACTALUS!"
    big(cv, s, (W - (14 * (len(s) - 1) + 12)) // 2, 34)
    cr = "1985 LUCASFILM LTD."
    cx = (W - (9 + width(cr))) // 2
    for r, row in enumerate(("..###..", ".#...#.", "#.###.#", "#.#...#", "#.###.#", ".#...#.", "..###..")):
        for i, v in enumerate(row):
            if v == "#":
                cv.set(cx + i, 62 + r, COPY)
    bt(cv, cr, cx + 9, 62, COPY)
    rows = (("STARTING LEVEL:", str(level), 92), ("RANKING LEVEL:", rank, 102),
            ("LAST SCORE:", str(last), 124), ("HIGH SCORE:", str(high), 134))
    lx, vx = 58, 278                                   # labels right-aligned to the colon column, values right-aligned
    for lab, val, y in rows:
        bt(cv, lab, lx + width("STARTING LEVEL:") - width(lab), y, LABEL)
        if val:
            bt(cv, val, vx - width(val), y, VALUE)
    centre(cv, "BY D.FOX  L.CARPENTER  C.KELLNER", 153, DIM, pitch=7)     # two lines: with G.WINNICK one line would be
    centre(cv, "P.LANGSTON  G.WINNICK", 163, DIM, pitch=7)                # 385 px (55 chars x 7) of the 336
    note = "FAN NONPROFIT PROJECT, VBXE/65C816 VERSION BY R.PLESTENJAK AND AI"
    if version:                                        # the release (mkttl.py: ../VERSION): "  V0.1" ends the line, recentred
        note += "  V" + version
    cv.stext(note, (W - (4 * len(note) - 1)) // 2, 199, hexc("#6a5a98"))
    return cv


def fmt_lv(a, b):
    if a is None and b is None:
        return ""
    return "%2s-%-2s" % (a or "?", b or "?")


def halloffame(entries, new_at=None, cursor=None, disk="D1: SCORES LOADED"):
    cv = Canvas(W, H)
    backdrop(cv)
    s = "HALL OF FAME"
    big(cv, s, (W - (14 * (len(s) - 1) + 12)) // 2, 10)
    # columns: rank, name (8), score (6), start-best level
    x_rank, x_name, x_score, x_lv = 30, 58, 170, 234
    hy = 36
    for t, x in (("NO", x_rank), ("NAME", x_name), ("SCORE", x_score + width("000000") - width("SCORE")),
                 ("LEVELS", x_lv)):
        bt(cv, t, x, hy, DIM)
    cv.hline(28, W - 29, hy + 9, DIM)
    y = hy + 14
    for i, (name, score, a, b) in enumerate(entries[:10]):
        community = (name, score, a, b) in SEED
        col_n = CYAN if community else AMBER
        if new_at == i:
            col_n = GREEN
        bt(cv, "%2d" % (i + 1), x_rank, y, LABEL)
        nm = name if cursor is None or new_at != i else name + ("_" if cursor else "")
        bt(cv, nm, x_name, y, col_n)
        sc = "%06d" % score
        bt(cv, sc, x_score, y, GREEN if new_at == i else VALUE)
        bt(cv, fmt_lv(a, b), x_lv, y, LABEL)
        if community:
            cv.rect(x_rank - 8, y + 2, 3, 3, CYAN)
        y += 11
    for i in range(len(entries), 10):
        bt(cv, "%2d" % (i + 1), x_rank, y, DIM)
        bt(cv, "........", x_name, y, DIM)
        bt(cv, "000000", x_score, y, DIM)
        y += 11
    if disk.startswith("NEW"):
        centre(cv, disk, 170, GREEN)
        return cv
    cv.rect(28, 172, 3, 3, CYAN)
    bt(cv, "COMMUNITY RECORDS", 36, 170, CYAN)
    bt(cv, disk, W - 28 - width(disk), 170, DIM if "NO" in disk else LABEL)
    return cv


def main():
    od = sys.argv[1] if len(sys.argv) > 1 else os.path.dirname(os.path.abspath(__file__))
    allent = sorted(SEED + LOCAL, key=lambda e: -e[1])
    outs = (("mock4-title", title()),
            ("mock4-halloffame", halloffame(allent)),
            ("mock4-newscore", None))
    newent = sorted(allent + [("ANNA", 84060, 4, 11)], key=lambda e: -e[1])
    k = newent.index(("ANNA", 84060, 4, 11))
    nc = halloffame(newent, new_at=k, cursor=True, disk="NEW HIGH SCORE: TYPE NAME")
    for name, cv in outs[:2] + (("mock4-newscore", nc),):
        p = os.path.join(od, name + ".ppm")
        save_ppm(cv, p)
        subprocess.run(["magick", p, "-scale", "400%", os.path.join(od, name + ".png")], check=True)
        os.remove(p)


if __name__ == "__main__":
    main()
