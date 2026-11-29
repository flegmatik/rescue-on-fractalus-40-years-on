"""
mock_credits.py - a credits page for the title rotation (after the Hall of Fame), in the style of the title and
Hall of Fame pages (mock4_title.py): 336 x 208 overlay, the bold 6x7 font, the violet backdrop with the dark ridge.
The bold font has no '/', '(' or ')', so the texts avoid them (the 3x5 small font has '/').

Run: python3 mock_credits.py [outdir] -> credits.png at 4x (layout A, every line centred; chosen 2026-11-29).
"""
import os
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "cockpit-redesign"))
from mock4 import Canvas, hexc, save_ppm, AMBER  # noqa: E402
from mock4_title import W, H, big, bt, width, centre, backdrop, COPY, LABEL, DIM, CYAN  # noqa: E402

ORIG = ["DAVID FOX", "LOREN CARPENTER", "CHARLIE KELLNER", "PETER LANGSTON", "GARY WINNICK"]
SPEED = ["NOSTY", "SOLO", "ILMENIT"]
NOTE = hexc("#6a5a98")


def heading(cv):
    s = "CREDITS"
    big(cv, s, (W - (14 * (len(s) - 1) + 12)) // 2, 10)


def centre2(cv, parts, y):
    """one centred line drawn in several colours: parts = [(text, colour), ...]."""
    x = (W - width("".join(t for t, _ in parts))) // 2
    for t, c in parts:
        bt(cv, t, x, y, c)
        x += 7 * len(t)


def credits():
    """every line centred: section labels in violet, names in amber / cyan."""
    cv = Canvas(W, H)
    backdrop(cv)
    heading(cv)
    y = 36
    centre(cv, "ORIGINAL GAME", y, LABEL)
    centre(cv, "LUCASFILM GAMES 1985", y + 10, COPY)
    centre(cv, "DAVID FOX   LOREN CARPENTER", y + 22, AMBER)
    centre(cv, "CHARLIE KELLNER   PETER LANGSTON", y + 32, AMBER)
    centre(cv, "GARY WINNICK", y + 42, AMBER)
    y = 94
    centre(cv, "SPECIAL THANKS FOR SPEED-UP IDEAS", y, LABEL)
    centre(cv, "TO OPTIMIZATION PROJECT BY", y + 10, LABEL)
    centre(cv, "NOSTY   SOLO   ILMENIT", y + 22, CYAN)
    y = 134
    centre(cv, "VBXE 65C816 VERSION", y, LABEL)
    centre2(cv, [("DESIGN AND TESTING BY ", DIM), ("NOLIUM", AMBER)], y + 12)
    centre2(cv, [("CODING BY ", DIM), ("CLAUDE, ANTHROPIC", AMBER)], y + 22)
    return cv


def main():
    od = sys.argv[1] if len(sys.argv) > 1 else HERE
    for name, cv in (("credits", credits()),):
        p = os.path.join(od, name + ".ppm")
        save_ppm(cv, p)
        subprocess.run(["magick", p, "-scale", "400%", os.path.join(od, name + ".png")], check=True)
        os.remove(p)


if __name__ == "__main__":
    main()
