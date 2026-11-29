"""
pilot.py - the rescued pilot at 2x (pilot.s): four 24 x 36 walk frames, the
game's 12 x 18 frames ($7B40.., 2 bits per pixel) redrawn at twice the
resolution and hand-detailed (helmet rim and highlight, visor glint, chest
straps and badge, belt buckle, shaded arms and legs, lit boot edges).
pilot.s samples them with the game's own scale step ($50/$51),
so the figure keeps its size, position and animation; the game shows frames
0-3 mirrored, then 0-3 as drawn ($28DF).

Characters (pixel codes; palette 1 entries PIL_PAL + code, set by pilot.s
every frame from the game's landscape colours, so the pilot types keep their
colours):
    ' ' 0  transparent
    '.' 1  helmet / gloves      COLPF2 ($DB)
    'o' 2  visor, belt, boots   COLPF1 ($DA)
    '#' 3  suit                 COLPF0 ($DD)
    '+' 4  suit, shadow side    $DD, luminance - 4
    ',' 5  helmet, shadow side  $DB, luminance - 4
    '*' 6  helmet highlight     $DB, luminance + 4
    '-' 7  visor glint          $DA, luminance + 4
    'v' 8  dark visor           $DB's hue, luminance 2 (tinted by the type)

(The door camera's colours: palette 2 entries DPAL2 + code, set by pilot.s dpal2: 1-8 the pilot's,
9-14 the hull, 15-17 the frame, 18-21 hazard / lamp, 24-27 the ground and the shadow.)

usage: pilot.py OUT.inc [PREVIEW.ppm]
"""
import sys

W, H = 24, 36
CODES = " .o#+,*-v"
PIL_PAL = 160                       # palette 1 entries PIL_PAL + 1..8 (48-192 are free)

FRAMES = [
    [   # frame 0
        "                        ",
        "                        ",
        "             *,         ",
        "           **...,       ",
        "           *....,       ",
        "          .-vvvv,,      ",
        "          .vvvvv,,      ",
        "          ,,,,,,,,      ",
        "       #oooooooo##+     ",
        "     ##+oooooooo###+    ",
        "     ##+oo#.#+oo ##+    ",
        "   ###++oo###+oo  #+    ",
        "  ####+#*..,##+   *,    ",
        "  ####++..,,##+   .,    ",
        "       ##+#####+  .,    ",
        "        ###+###+  ,,    ",
        "        #######+        ",
        "        ++++++++        ",
        "        oo-..ooo        ",
        "        oooooooo        ",
        "       ###+####+        ",
        "     ####+#####+        ",
        "     ###+oo####+        ",
        "    ###+oooo###+        ",
        "    ##+-oooo###+        ",
        "     #+-oooo###+        ",
        "         ooo#+#+        ",
        "           oo#++        ",
        "           o-ooo        ",
        "            -ooo        ",
        "            -ooo        ",
        "             -oo        ",
        "             -oo        ",
        "              -oo       ",
        "              oooo      ",
        "               ooo      ",
    ],
    [   # frame 1
        "           *,           ",
        "         **...,         ",
        "         *....,         ",
        "        *-vvvv,,        ",
        "        .vvvvv,,        ",
        "         .....,         ",
        "         ,,,,,,         ",
        "          ,,,,          ",
        "       #oooooooo#       ",
        "     ##+oooooooo##+     ",
        "   ####+oo#.#+oo##+     ",
        "  #####+oo###+oo###+    ",
        "  ###+  ###+###+  #+    ",
        "   ##+  ###+###+  #+    ",
        "   ##+  ##+####+*..,    ",
        "    #+  #######+..,,    ",
        "    *..,oooooooo        ",
        "    ..,,oo-..ooo        ",
        "    ###########+        ",
        "   ############+        ",
        "  ######+++####+        ",
        "  ######+++####+        ",
        "    -ooo   ####+        ",
        "     -ooo   ###+        ",
        "     -ooo   ###+        ",
        "      -ooo  ###+        ",
        "      -ooo  ##++        ",
        "       -o   ##++        ",
        "            -ooo        ",
        "            -ooo        ",
        "            -ooo        ",
        "            -oo         ",
        "            -oo         ",
        "            -o          ",
        "            oo          ",
        "            oo          ",
    ],
    [   # frame 2
        "             *,         ",
        "           **...,       ",
        "           *....,       ",
        "          *-vvvv,,      ",
        "          .vvvvv,,      ",
        "           .....,       ",
        "           ,,,,,,       ",
        "            ,,,,        ",
        "     ##+#oooooooo#+     ",
        "    ####+oooooooo##+    ",
        "    ###+ oo#.#+oo##+    ",
        "   ##+   o###+#oo#+     ",
        "   ##+   ##+##*.,       ",
        "  ##+    ###+*..,       ",
        "  *,     oooooooo       ",
        "  .,     oo-..ooo       ",
        "  .,   #########+       ",
        "  ,, ###########+       ",
        "     ###########+       ",
        "    ######+#####+       ",
        "    -ooo     ###+       ",
        "     -oo       ##+      ",
        "      -o       ##+      ",
        "      -o        #+      ",
        "     -oo       -o#      ",
        "    -ooo      -oo+      ",
        "    oooo      -ooo      ",
        "     oo       -oo       ",
        "              -oo       ",
        "              -o        ",
        "              -o        ",
        "              -o        ",
        "              -o        ",
        "              oo        ",
        "                        ",
        "                        ",
    ],
    [   # frame 3
        "             *,         ",
        "           **...,       ",
        "           *....,       ",
        "          *.....,,      ",
        "          .-vvvv,,      ",
        "          .vvvvv,,      ",
        "       ##+,,,,,,,,      ",
        "     ####+oooooooo      ",
        "     ####+ooooo#+ooo#+  ",
        "    #####+oo###+oo####+ ",
        "    ###+  ###+*..,####+ ",
        "    ##+   ###+..,,####+ ",
        "    *,    ########+     ",
        "    .,    #######+      ",
        "    .,    ###+###+      ",
        "    ,,    #######+      ",
        "          oo-..ooo      ",
        "          oooooooo      ",
        "         #########+     ",
        "       ############+    ",
        "       ############+    ",
        "      #############+    ",
        "      ####+   o####+    ",
        "      ###+   -oo##+     ",
        "      -ooo   -oooo      ",
        "      -ooo  -oooo       ",
        "      -ooo  -oo         ",
        "     -ooo   -o          ",
        "     -ooo               ",
        "    -ooo                ",
        "    -ooo                ",
        "     oo                 ",
        "                        ",
        "                        ",
        "                        ",
        "                        ",
    ],
]


# Far away (step >= 2 source pixels per screen pixel) pilot.s samples these
# instead: the game's own 12 x 18 frames, made to read at that size (plus a
# 2-pixel visor, the rest of the helmet keeps its colour).
MIP = [
    [   # frame 0
        "            ",
        "     ..     ",
        "    ....    ",
        "    .vv.    ",
        "   #oooo##  ",
        "  ##o##o #  ",
        " ###..## .  ",
        "    #### .  ",
        "    ####    ",
        "    oooo    ",
        "   #####    ",
        "  ##oo##    ",
        "  ##oo##    ",
        "     o##    ",
        "      oo    ",
        "      oo    ",
        "       o    ",
        "       oo   ",
    ],
    [   # frame 1
        "     ..     ",
        "    ....    ",
        "    .vv.    ",
        "     ..     ",
        "   #oooo#   ",
        " ###o##o##  ",
        " ## #### #  ",
        "  # ####..  ",
        "  ..oooo    ",
        "  ######    ",
        " #######    ",
        "  oo  ##    ",
        "   oo ##    ",
        "   oo ##    ",
        "      oo    ",
        "      oo    ",
        "      o     ",
        "      o     ",
    ],
    [   # frame 2
        "     ..     ",
        "    ....    ",
        "    .vv.    ",
        "     ..     ",
        " ###oooo##  ",
        " ## o##o##  ",
        "##  ##..    ",
        ".   oooo    ",
        ". ######    ",
        " #######    ",
        " oo   ###   ",
        "  o    ##   ",
        " oo   o##   ",
        " oo   oo    ",
        "      o     ",
        "      o     ",
        "      o     ",
        "            ",
    ],
    [   # frame 3
        "     ..     ",
        "    ....    ",
        "    .vv.    ",
        "  ##oooo    ",
        " ###o##o##  ",
        " ## ##..### ",
        " .  ####    ",
        " .  ####    ",
        "    oooo    ",
        "   ######   ",
        "  #######   ",
        "  ##  o##   ",
        "  oo ooo    ",
        "  oo o      ",
        " oo         ",
        " oo         ",
        "            ",
        "            ",
    ],
]

# The downed ship's art (objs.py draws it for the game's $A542 shape; pilot.s no longer uses it)
SW, SH = 64, 24
SHIP_CODES = {" ": 0, "S": 9, "d": 10, "l": 11, "h": 12, "k": 13, "c": 14, "g": 15}
SHIP = [
    "                                 hhhhhhhhhhhhhhhhhhhhhhh        ",
    "                              hhhlllllllllllllllllllllll        ",
    "                          hhhhlllSSSSSSSSSSSSdSSSSSkkSSd        ",
    "                      hhhhllllSSdSSSSSSSSSSSSdSSSSkkkSSd        ",
    "                  hhhhcccccSSSSSdSSSkkSSSSSSSdSSSSSkSSSd        ",
    "              hhhhggcccccccSSSSSdSSkkkkSSSSSSdSSSSSSSSSd        ",
    "          hhhhlccgccgccccckSSSSSdSSSkkSSSSSSSdSSSSSSSSSd        ",
    "       hhhllllSccccccckkkkSSSSSSdSSSSSSSSSSSSdSSSSSSSSSd        ",
    "   hhhhlllSSSSSccckkkkkkkSSSSSSSdSSSSSSSSSSSSdSSSSSSSSSd        ",
    "hhhllllSSSSSSSSkkkSSSSSSSSSSSSSSdSSSSSSSSSSSSdSSSSSSSSSd        ",
    "ldddddddddddddddddddddddddddddddddddddddSSSSSSSSSSSSdddd        ",
    " kkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkdddddddddddkkkk         ",
    "                                        ddddddddddkk            ",
    "                                        kdddddddddkk            ",
    "                             hhhhhhhhhhhllllllllllllhhh         ",
    "                            hlllllllllllSSSSSSSSSSSSSlkk        ",
    "        ld                  lSSSSSSSSSSSSSSSSSSSSSSSSSkk        ",
    "        dk                   ddddddddddddddddddddddddkk         ",
    "                ld                   dddk                       ",
    "                dk                    kk                        ",
    "  ld                                                        ld  ",
    "  dk                                                        dk  ",
    "                          ld                                    ",
    "                          dk                                    ",
]


# The door camera (pilot.s): the pilot at our airlock, seen by a camera on
# the hull above the doors, looking out and down: the pilot from the front
# and above (a big helmet, short legs), facing the door. The edge of the
# hull above the door runs along the bottom (the lintel's hazard stripes, the
# cockpit's metal, palette 1 PL_PAL.., the red lamp); the ground around him
# (the game's terrain colour $DC, lighter with distance) with his shadow.
# The pilot in three frames: idle, the fist drawn back beside the helmet,
# the knock (the fist thrust at the door, towards the camera, a flash).
DW, DH = 58, 32                     # the camera's inside (in the dashboard, DB_IMG; pilot.s adds a 1-px frame: 60 x 34)
DPX, DPY = 16, 2                    # the pilot frames' place in it
DPAL2 = 101                         # the camera's palette 2 entries DPAL2 + 1..27 (genhr.py keeps them out of the dashboard's pool)
DPAL_N = 27
DFW, DFH = 26, 24
# background characters -> palette 2 codes (entry DPAL2 + code)
DOOR_COLS = {"1": 9, "2": 10, "3": 11, "4": 12, "5": 13, "6": 14,        # hull, dark .. lit (the cockpit pillars' metal)
             "Y": 18, "B": 19,                  # hazard stripes: yellow $1E, black $02
             "R": 20, "r": 21,                  # lamp: $36, $32
             "G": 24, "g": 25, "f": 26,         # ground: $DC, -2, +2
             "s": 27}                           # shadow: $DC, -4
FRAME_COLS = (15, 16, 17)                       # the frame: top, sides, bottom (the dashboard's chrome)
DOOR_BG = [   # (cropped from the old 62 x 46 scene: 2 columns off each side, 14 rows off the top)
    "GGGGGGGGGGGfffGGgGGGfGgfGfGGGGGGGGGfGGGGGGfGGGfGGGGGgGGGGG",
    "GGGGGGfGGGGGGGfGfGGGGGGGGGfGGGGGGgGffgGGGGGGGGGfGGfGGgGGGG",
    "GGGGGGGGGGGGGGGGGGGGGfGGGGGGGffGGGfGGGGGGfGGGGGGGGGGfGfGGf",
    "GGGGGffGGGGGGGGGGGGGGgGGGGGGffGGGGGfGGGfGGGGgGGGGGGGGGGGGG",
    "GfGGGGfGGGGGGGGfGGGGGgGGGGGGGGGGGgGgGGGGGGGGGGGfGGGGggfGGG",
    "GGGGgGfGGGGGfGgGgGGGfGGGGfGGGgGGfGGgGGGffGGGGGGGGGGGGGfGGf",
    "GGGGGGGGGGgGGGGGGGGGGfGGGfGGGGGGGgGGGGGfGGfGGGGfGGfgGfGGGg",
    "gGGGGGGGGGGffGGGGGGGGGGGGGGfGGfGGGGgGGgGGfGGgGGGGfGGfGfGGG",
    "GGGGGGGGGGGGGGGGGGGGGfgGGGGgGGGGfGGGGGGGGGGGGGGGGGGGgGGGGG",
    "GGGgfffGfGGGgGGfGGGGGGGGGGGGGGGGGGgGGGGfGGGgGGGGGGfGgfGGGg",
    "GGGGGGGGGGGGGgGfGGGgGfGgGGGGGGffGGfGGGGGGGGGfGGGGGGGGGGGfg",
    "GGfGGfGGGGGGGGGfGGGGGfGGGGGGGGGGGGfGGGGGGGfgGGfGGGGGGGGGgG",
    "GGG111GGGgGGGGGGGGGGgGGGGGGGGGGfGGGGGgGGGGGGGGgGGGGGGGGGGf",
    "GGG222fGGGGGGGGGGgGgfGGGgGGGGGfGGGGGGGGfGGGGGGGgGGggGGGGGG",
    "gGGGGGGGGGGGGGGGGGGGGGGfGGGGGGGGGgGGGGGGGGgGfGGGGGGGfGGGGG",
    "GGGGGGfGGGGGGGgGGfGGGGGGGGgGfGGGfGGGgGGGgGgfGGGGGfGGGGGgGg",
    "GGGfgGGGgGfgGGGGfGfGgGGGGGGGGGGGGGGGGGGGfGfGGGGgGGGGG111Gf",
    "GGGGGGGGfgGGGGGGGGgGGGGGGGfGfGGGGfGGGfGGGGGfGGGGGGgGG222GG",
    "GGGGGGgGGfGGGGGGGGgGGGGGGGGGGGGGGGGGGGGGGGfGGGGGGGGGGGGgGG",
    "GgGGGgGGGGGgGGGGGGGGGGGGGfGGGGgGGGGGGGGGGGGGGGGGfGGGGGGGGG",
    "gGGgGgGgGGGfGgfGGGGGGgGGGGGGGGGgGGGGgGGGGGGGGGfGGGGGGgGGfg",
    "GGGGGGfgGGGGGGfGGGGGGGGGGgGGGGGGGGGGGGGGGGGGgGGGGGGGGGGgGG",
    "GGGGfGGgGg111GGGgGGGgGGGGGGgGGgGGfGGgGGGGGGgGgGGGGGGGGGGGG",
    "GfGGfGGGGf222GGGfGfGsssssssssssssGGGGGGGGGGGGGG111GGGGGGfG",
    "gGGGGGGgGGGGGGGsssssssssssssssssssssssGGfGGGGGG222gGGGGGGG",
    "GGGGGGGGGGfGGGGsssssssssssssssssssssssGGGGGGGGggGGGGGGGGGg",
    "1111111111111111111111111111111111111111111111111111111111",
    "BYYBBYYBBYYBBYYBBYYBBYYBBYYBBYYBBYYBBYYBBYYBBYYBBYYBBYYBBY",
    "YYBBYYBBYYBBYYBBYYBBYYBBYYBBYYBBYYBBYYBBYYBBYYBBYYBBYYBBYY",
    "55555555555555555555555555RRRRRR55555555555555555555555555",
    "44444444444424444444444444rRRRRr44444444444442444444444444",
    "3333333333332333333333333333333333333333333332333333333333",
]
DOOR_FR = [
    [
        "          *****,          ",
        "        **.....,,         ",
        "       *.........,        ",
        "      *..........,,       ",
        "      *...........,       ",
        "      .............       ",
        "      ,...........,       ",
        "      ,-vvvvvvvvv,,       ",
        "      ,vvvvvvvvvv,        ",
        "       ,vvvvvvvv,,        ",
        "        ,,,,,,,,,         ",
        "     ##ooooooooo##+       ",
        "   ####+ooooooooo###+     ",
        "  ####+#oo#.#+oo####+     ",
        "  ###+ ##oo###oo# ###+    ",
        "  ###+ ##########+ ##+    ",
        "  ##+  #########+  ##+    ",
        "  *.,  ooo-..ooo+  *.,    ",
        "  .,,  ooooooooo   .,,    ",
        "       ####+####+         ",
        "       ###+ ###+          ",
        "       ###+ ###+          ",
        "       -oo  -oo           ",
        "      -ooo  -ooo          ",
    ],
    [
        "          *****,          ",
        "        **.....,,         ",
        "       *.........,        ",
        "      *..........,,       ",
        "  *.,  *...........,      ",
        " *..,, ..............     ",
        " ..,,  ,...........,      ",
        " #+    ,-vvvvvvvvv,,      ",
        " ##+   ,vvvvvvvvvv,       ",
        "  ##+   ,vvvvvvvv,,       ",
        "   ##+   ,,,,,,,,,        ",
        "    ##ooooooooooo##+      ",
        "     #+ooooooooo###+      ",
        "      #oo#.#+oo####+      ",
        "      ##oo###oo# ###+     ",
        "      ##########+ ##+     ",
        "      #########+  ##+     ",
        "      ooo-..ooo+  *.,     ",
        "      ooooooooo   .,,     ",
        "       ####+####+         ",
        "       ###+ ###+          ",
        "       ###+ ###+          ",
        "       -oo  -oo           ",
        "      -ooo  -ooo          ",
    ],
    [
        "          *****,          ",
        "        **.....,,         ",
        "       *.........,        ",
        "      *..........,,       ",
        "      *...........,       ",
        "      .............       ",
        "      ,...........,       ",
        "      ,-vvvvvvvvv,,       ",
        "      ,vvvvvvvvvv,        ",
        "       ,vvvvvvvv,,        ",
        "        ,,,,,,,,,         ",
        "     ##ooooooooo##+       ",
        "   ####+ooooooooo###+     ",
        "  ####+#oo#.#+oo####+     ",
        "  ###+###oo###oo# ###+    ",
        "  ##+###########+ ##+     ",
        "  ##+  #########+  ##+    ",
        "   #+  ooo-..ooo+  *.,    ",
        "  *..,,ooooooooo   .,,    ",
        " *.....,####+####+        ",
        " *.....,###+ ###+         ",
        "  ,...,,###+ ###+         ",
        "* ,,,, *-oo  -oo          ",
        " *    *-ooo  -ooo         ",
    ],
]

# The door camera's two endings (pilot.s ddie / dthrow), DFW x DFH frames in
# bank 6 ($06A000, after the alien's art), each at its own place in the window
# and shown for its own number of VBIs (the last one stays). The scene's
# shadow under the standing pilot is left out (the frames bring their own).
# Extra codes: 's' shadow (PIL_PAL + 27), 'f' lit ground / dust (26), 'Y' and
# 'R' the engine flash (yellow 18, red 20).
#  - ddie: the door stayed shut, the knocking stopped ($7783): he sags, goes
#    down on his knees, falls on his side and lies there.
#  - dthrow: the systems came on while he was at the door ($766F): the
#    engines' blast throws him back, he tumbles away from the ship (smaller,
#    higher in the picture) and lands far out.
XCODES = {c: i for i, c in enumerate(CODES)}
XCODES.update({"s": 27, "f": 26, "Y": 18, "R": 20})
DIE_FR = [
    ((16, 2), 8, [                 # sagging, the knees giving way
        "",
        "",
        "           *****,",
        "         **.....,,",
        "        *.........,",
        "       *..........,,",
        "       *...........,",
        "       .............",
        "       ,...........,",
        "       ,-vvvvvvvvv,,",
        "       ,vvvvvvvvvv,",
        "        ,vvvvvvvv,,",
        "      ##+,,,,,,,,##+",
        "    ###+ooooooooo###+",
        "   ###+#oo#.#+oo####+",
        "   ##+ ##oo###oo# ##+",
        "   ##+ ##########+ ##+",
        "   *., #########+  *.,",
        "   .,, ooo-..ooo+  .,,",
        "       ####+####+",
        "      ###+   ###+",
        "     -oo+     -oo+",
        "    -ooo  sss  -ooo",
        "     sssssssssssss",
    ]),
    ((16, 2), 12, [                # on his knees, the head down
        "",
        "",
        "",
        "",
        "",
        "          *****,",
        "        **.....,,",
        "       *.........,",
        "      *...........,",
        "      *...........,,",
        "      ,............,",
        "      ,,..........,,",
        "     ##,-vvvvvvvv,,##+",
        "   ####+,vvvvvvv,,###+",
        "  ####+#,,,,,,,,,####+",
        "  ###+#oooooooooo#####+",
        "  ##+ #oo#.#+oo### ##+",
        "  ##+ ##oo###oo##  ##+",
        "  *.,  #########+  *.,",
        "  .,,  ooo-..ooo+  .,,",
        "  ss  ##+#####+##  ss",
        "      ###+  ###+",
        "     s###+ss###+s",
        "      ssssssssss",
    ]),
    ((16, 2), 0, [                 # fallen on his side, still
        "",
        "",
        "",
        "",
        "",
        "",
        "",
        "",
        "",
        "",
        "",
        "",
        "",
        "    *****,",
        "  **......,,",
        " *..........,  *.,",
        " *...........,##+##+",
        " .-vvvv......#ooooo###+",
        " ,vvvvv.....,#oo#.#oo##+--",
        " ,vvvvv....,,##oooo###+ooo",
        "  ,vvv....,,  ###+  ##+ oo",
        "   ,,,,,,,     *.,   oo",
        "  sssssssssssssssssssssss",
        "    ssssssssssssssssss",
    ]),
]
THROW_FR = [
    ((16, 2), 6, [                 # the blast: arms flung up, feet off the ground
        "  *.,                *.,",
        "  .,,                .,,",
        "  ##+     *****,     ##+",
        "   ##+  **.....,,  ##+",
        "    ##+*.........,##+",
        "     ##..........,,+",
        "      *...........,",
        "      .............",
        "      ,...........,",
        "      ,-vvvvvvvvv,,",
        "      ,vvvvvvvvvv,",
        "       ,vvvvvvvv,,",
        "       #,,,,,,,,,#+",
        "       #ooooooooo#+",
        "       #oo#.#+oo##+",
        "       ##oo###oo#+",
        "       ##########+",
        "       ooo-..ooo+",
        "       ooooooooo",
        "      ###+   ###+",
        "     -oo+     -oo+",
        "    -ooo       -ooo",
        "  f Y R  YfY  R Y  f",
        " fYRYYRYRYYRYYRYRYYf f",
    ]),
    ((16, 0), 8, [                  # tumbling back, away from the ship
        "",
        "",
        "",
        "        *.,      -o",
        "   ****, ##+    -oo",
        "  *.....,,##+  ##+",
        " *.......##ooo###+",
        " .-vvv...#oo#oo##+-oo",
        " ,vvvv..,##ooo###+-ooo",
        "  ,vv..,,  ##+  ##+",
        "   ,,,,    *.,",
        "",
        "",
        "",
        "",
        "",
        "",
        "",
        "",
        "",
        "",
        "      ssssssssss",
        "        ssssss",
        "",
    ]),
    ((18, 0), 8, [                  # further out, head over heels
        "",
        "        o  o",
        "        #+ #+",
        "      *.#oo#+*.",
        "       ##.#.##",
        "        ,....,",
        "        .vvv.",
        "         ,.,",
        "",
        "",
        "",
        "",
        "",
        "",
        "        sssss",
        "",
        "",
        "",
        "",
        "",
        "",
        "",
        "",
        "",
    ]),
    ((20, 0), 45, [                 # down, far out
        "",
        "    f   f",
        "   **,##oo f",
        "   .v.#+#oo",
        "   ssssssss",
        "",
        "",
        "",
        "",
        "",
        "",
        "",
        "",
        "",
        "",
        "",
        "",
        "",
        "",
        "",
        "",
        "",
        "",
        "",
    ]),
]
XFR = DIE_FR + THROW_FR

# The pilot thrown away on his walk to us (pilot.s wthrow, $766F with the
# phase 3: the systems came on while he walked): the walk's own drawing
# (pgeom / pplot, the game's scale step) with these W x H frames (bank 6,
# after XFR) along a flight path: the blast lifts him, he tumbles away from
# us (smaller, towards the horizon) and lands lying far out.
# Codes as the walk's, plus 's' a shadow (PIL_PAL + 27).
TWCODES = dict(XCODES)
PIL_H_TW = H
TW_A = [                            # the blast: arms flung up, legs apart
    "",
    "  *,               *,",
    "  .,               .,",
    "  #+      *,       #+",
    "  ##+   **...,    ##+",
    "   ##+  *....,   ##+",
    "    ##+.-vvvv,,##+",
    "     ##.vvvvv,##+",
    "      #,,,,,,,#+",
    "      #oooooooo#+",
    "      #oooooooo#+",
    "      #oo#.#+oo#+",
    "      ##oo###oo+",
    "      ##*..,###+",
    "      ##..,,###+",
    "       ##+#####+",
    "       ###+###+",
    "       #######+",
    "       ++++++++",
    "       oo-..ooo",
    "       oooooooo",
    "      ###+  ###+",
    "     ###+    ###+",
    "    ###+      ###+",
    "   ###+        ###+",
    "   -oo          -oo",
    "  -ooo          -ooo",
    "  oooo           oooo",
] + [""] * 8
TW_B = [""] * 12 + [                # tumbling, flat in the air
    "      *,          -o",
    " **,  .,        -ooo",
    "*...,  #+      ###+",
    "*....,,##+oooo####+",
    ".-vvvv,##oooooo###++oo-",
    ".vvvvv,#oo#.#oo####+ooo-",
    " ,,,,,,##oooo####+",
    "       ##+   ###+",
    "      *,      -oo",
    "      .,       ooo",
] + [""] * 14
TW_C = TW_A[::-1]                   # head over heels
TW_D = [""] * 28 + [                # down, lying far out
    "  **,",
    " *...,      #+ #+",
    " .-vvv,#ooooooo####oooo",
    " .vvvv,##oo#.#oo###+ooo-",
    "  ,,,,  *.,    *.,",
    " ssssssssssssssssssssss",
] + [""] * 2
TW_FR = [TW_A, TW_B, TW_C, TW_D]
# the path: per step the distance d (the scale step x d), the height above
# the ground (a fraction of his height), the frame, mirrored, VBIs
TW_HOR = 10                         # the ground's far end (playfield row)
TW_PATH = [
    (1.00, 0.00, 0, 0, 4),
    (1.05, 0.25, 0, 0, 2),
    (1.12, 0.45, 1, 0, 2),
    (1.21, 0.62, 2, 0, 2),
    (1.32, 0.74, 1, 1, 2),
    (1.45, 0.80, 0, 0, 2),
    (1.60, 0.80, 1, 0, 2),
    (1.76, 0.74, 2, 0, 2),
    (1.94, 0.62, 1, 1, 2),
    (2.14, 0.45, 0, 0, 2),
    (2.36, 0.25, 1, 0, 2),
    (2.60, 0.00, 3, 0, 50),
]


def xframe(rows):
    assert len(rows) == DFH and all(len(r) <= DFW and set(r) <= set(XCODES) for r in rows), rows
    return [r.ljust(DFW) for r in rows]


def check():
    assert len(FRAMES) == 4
    for f in FRAMES:
        assert len(f) == H and all(len(r) == W and set(r) <= set(CODES) for r in f)
    assert len(MIP) == 4
    for f in MIP:
        assert len(f) == H // 2 and all(len(r) == W // 2 and set(r) <= set(CODES) for r in f)
    assert len(DOOR_BG) == DH and all(len(r) == DW and set(r) <= set(DOOR_COLS) for r in DOOR_BG)
    assert DPX + DFW <= DW and DPY + DFH <= DH and max(list(DOOR_COLS.values()) + list(FRAME_COLS) + list(range(9))) <= DPAL_N
    for (x, y), _, _ in XFR:
        assert 0 <= x and x + DFW <= DW and 0 <= y and y + DFH <= DH, (x, y)
    for _, _, f in XFR:
        xframe(f)
    for f in TW_FR:
        assert len(f) == PIL_H_TW and all(len(r) <= W and set(r) <= set(TWCODES) for r in f), f
    for f in DOOR_FR:
        assert len(f) == DFH and all(len(r) == DFW and set(r) <= set(CODES) for r in f)


def data(frames=None):
    return b"".join(bytes(CODES.index(c) for c in r) for f in frames or FRAMES for r in f)


def write_inc(path):
    d = data()
    with open(path, "w") as f:
        f.write("; generated by pilot.py - the pilot's 2x walk frames\n")
        f.write(f"PIL_W = {W}\nPIL_H = {H}\nPIL_PAL = {PIL_PAL}\n")
        f.write("pil_art:\n")
        for i in range(0, len(d), 24):
            f.write("        .byte " + ", ".join(str(v) for v in d[i:i + 24]) + "\n")
        m = data(MIP)
        f.write("pil_mip:\n")
        for i in range(0, len(m), 12):
            f.write("        .byte " + ", ".join(str(v) for v in m[i:i + 12]) + "\n")
        f.write(f"DPX = {DPX}\nDPY = {DPY}\nDFW = {DFW}\nDFH = {DFH}\nDW = {DW}\nDH = {DH}\nDPAL2 = {DPAL2}\n")
        f.write('        .segment "DFRAMES"\n')         # bank 5 $B600 (pilot.cfg)
        f.write("door_fr:\n")
        for fr in DOOR_FR:
            for r in fr:
                f.write("        .byte " + ", ".join(str(CODES.index(c)) for c in r) + "\n")
        f.write('        .segment "DSCENE"\n')          # bank 5 $F000
        f.write("door_bg:                        ; DW + 2 x DH + 2 palette 2 codes (+ DPAL2), the frame included\n")
        fr = [[FRAME_COLS[0]] * (DW + 2)]
        fr += [[FRAME_COLS[1]] + [DOOR_COLS[c] for c in r] + [FRAME_COLS[1]] for r in DOOR_BG]
        fr += [[FRAME_COLS[2]] * (DW + 2)]
        for r in fr:
            f.write("        .byte " + ", ".join(str(DPAL2 + v) for v in r) + "\n")
        f.write('        .segment "DFX"\n')             # bank 6 $A000 (pilot.cfg)
        f.write("dx_fr:\n")
        for _, _, fr in XFR:
            for r in xframe(fr):
                f.write("        .byte " + ", ".join(str(XCODES[c]) for c in r) + "\n")
        f.write('        .segment "PILOT"\n')
        f.write(f"DX_DIE = 0\nDX_NDIE = {len(DIE_FR)}\n")
        f.write(f"DX_THROW = {len(DIE_FR)}\nDX_NTHROW = {len(THROW_FR)}\n")
        f.write("dx_ofs: .word " + ", ".join(str((y + 1) * (DW + 2) + x + 1) for (x, y), _, _ in XFR) + "\n")
        f.write("dx_time: .byte " + ", ".join(str(t) for _, t, _ in XFR) + "\n")
        f.write('        .segment "DFX"\n')
        f.write("tw_fr:\n")
        for fr in TW_FR:
            for r in fr:
                f.write("        .byte " + ", ".join(str(TWCODES[c]) for c in r.ljust(W)) + "\n")
        f.write('        .segment "XCODE"\n')
        f.write(f"TW_N = {len(TW_PATH)}\nTW_HOR = {TW_HOR}\n")
        f.write("tw_d: .word " + ", ".join(str(round(d * 256)) for d, _, _, _, _ in TW_PATH) + "\n")
        f.write("tw_inv: .word " + ", ".join(str(round(256 / d)) for d, _, _, _, _ in TW_PATH) + "\n")
        f.write("tw_z: .word " + ", ".join(str(round(z * 256)) for _, z, _, _, _ in TW_PATH) + "\n")
        f.write("tw_f: .word " + ", ".join(f"tw_fr + {i * W * H}" for _, _, i, _, _ in TW_PATH) + "\n")
        f.write("tw_m: .byte " + ", ".join(str(12 * m) for _, _, _, m, _ in TW_PATH) + "\n")
        f.write("tw_t: .byte " + ", ".join(str(t) for _, _, _, _, t in TW_PATH) + "\n")
        f.write('        .segment "PILOT"\n')


def write_preview(path, cols=None):
    """The four frames side by side (4x), codes as grey levels or (r, g, b)."""
    cols = cols or {i: (30 * i, 30 * i, 30 * i) for i in range(9)}
    s = 4
    rows = []
    for y in range(H * s):
        row = []
        for f in FRAMES:
            for x in range(W * s):
                c = CODES.index(f[y // s][x // s])
                row.append(cols[c] if c else (60, 30, 10))
            row += [(90, 90, 90)] * 4
        rows.append(row)
    with open(path, "w") as f:
        f.write(f"P3 {len(rows[0])} {len(rows)} 255\n")
        for r in rows:
            f.write(" ".join(f"{a} {b} {c}" for a, b, c in r) + "\n")


if __name__ == "__main__":
    check()
    write_inc(sys.argv[1])
    if len(sys.argv) > 2:
        write_preview(sys.argv[2])
