#!/usr/bin/env python3
# docs/manual/mkfigure.py - the manual's numbered cockpit figure (MAN1).
#
#   uv run --no-project --with pillow python docs/manual/mkfigure.py
#
# Reads docs/screenshots/flight.png (918 x 547, Altirra, release v0.2, in flight) and writes
# docs/manual/cockpit-numbered.png: the screenshot doubled (nearest neighbour, the pixels stay
# sharp in print), a band above and below it for the badges that do not fit on the picture,
# and round numbered badges 1-26 with short leader lines. The numbers are those of the manual's
# "Instrument Detail" list (docs/manual/forty-years-on.md); the positions below were read off
# the screenshot by eye, in its own 918 x 547 pixel coordinates.

import os
from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(HERE, "..", "screenshots", "flight.png")
OUT = os.path.join(HERE, "cockpit-numbered.png")
FONT = "/usr/share/fonts/noto/NotoSans-Bold.ttf"

S = 2                   # scale
TOP = 34                # band above the picture (source pixels)
BOT = 40                # band below it
R = 11                  # badge radius (source pixels)
BAND = (34, 38, 46)     # the bands' colour (dark slate, as the dashboard)

# number: (badge centre, [leader end, ...]) in screenshot pixels (y < 0: the top band,
# y > 547: the bottom band). An empty list: the badge sits right beside its instrument.
CALLOUTS = {
    1:  ((885, -17), [(885, 12)]),                  # score, top right
    2:  ((465, -17), [(465, 30)]),                  # compass tape
    3:  ((27, -17),  [(27, 15)]),                   # DCR recording light
    4:  ((835, 112), [(772, 100)]),                 # canopy arc (right)
    5:  ((330, 92),  [(372, 61)]),                  # left wing clearance bar
    6:  ((460, 150), [(350, 139), (570, 139)]),     # SPD and GND
    7:  ((520, 200), [(489, 228)]),                 # cross hairs
    8:  ((800, 276), [(745, 303)]),                 # pilot's beacon on the ground
    9:  ((655, 312), [(604, 337)]),                 # message display
    10: ((210, 396), []),                           # SHLD lamp
    11: ((311, 396), []),                           # LOCK lamp
    12: ((611, 396), []),                           # MSHP lamp
    13: ((711, 396), []),                           # BEAC lamp
    14: ((262, 572), [(262, 512)]),                 # artificial horizon
    15: ((357, 572), [(357, 503)]),                 # A (altitude) tape
    16: ((506, 404), [(472, 428)]),                 # targeting scope
    17: ((430, 572), [(430, 502)]),                 # lock-on squares
    18: ((563, 572), [(563, 503)]),                 # E (energy) tape
    19: ((640, 572), [(640, 509)]),                 # long range scanner
    20: ((705, 572), [(703, 503)]),                 # range digit
    21: ((820, 392), [(820, 410)]),                 # ENEMY / PILOT
    22: ((32, 572),  [(32, 540)]),                  # thrust lever
    23: ((177, 489), [(160, 489)]),                 # L / S / A buttons
    24: ((160, 523), [(136, 521)]),                 # boosters (striped button)
    25: ((163, 419), [(158, 437)]),                 # thermostat dial
    26: ((850, 572), [(850, 530)]),                 # audio knobs
}


def main():
    src = Image.open(SRC).convert("RGB")
    w, h = src.size
    assert (w, h) == (918, 547), (w, h)
    img = Image.new("RGB", (w * S, (h + TOP + BOT) * S), BAND)
    img.paste(src.resize((w * S, h * S), Image.NEAREST), (0, TOP * S))
    d = ImageDraw.Draw(img)
    font = ImageFont.truetype(FONT, int(R * S * 1.25))

    def p(x, y):
        return (x * S, (y + TOP) * S)

    # leaders first (dark casing + white core), then the badges over them
    for (bx, by), ends in CALLOUTS.values():
        for ex, ey in ends:
            d.line([p(bx, by), p(ex, ey)], fill=(20, 20, 24), width=3 * S)
    for (bx, by), ends in CALLOUTS.values():
        for ex, ey in ends:
            d.line([p(bx, by), p(ex, ey)], fill=(255, 255, 255), width=S)
            cx, cy = p(ex, ey)
            d.ellipse([cx - 2 * S, cy - 2 * S, cx + 2 * S, cy + 2 * S], fill=(255, 255, 255),
                      outline=(20, 20, 24), width=1)
    for n, ((bx, by), _) in sorted(CALLOUTS.items()):
        cx, cy = p(bx, by)
        r = R * S
        d.ellipse([cx - r, cy - r, cx + r, cy + r], fill=(255, 255, 255), outline=(20, 20, 24), width=S + 1)
        d.text((cx, cy), str(n), fill=(20, 24, 40), font=font, anchor="mm")
    img.save(OUT, optimize=True)
    print(OUT, img.size)


if __name__ == "__main__":
    main()
