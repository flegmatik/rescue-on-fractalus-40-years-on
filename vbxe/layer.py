"""
layer.py - VBXE colour layer for the Fractalus landscape (layout + palettes).

Landscape = 92 scanlines starting LAND_TOP lines into the XDL, split into BANDS
horizontal bands of BAND_LINES lines.
  - attribute map: per band, PF0 (sky), PF1, PF2 (mountain edges) point at
    palette 2 entries that hold the gradient colours; palette 2 is otherwise
    the Atari palette, so player/missile colours are unchanged. ANTIC colour
    indices ignore bit 0, so gradient entries are even values taken from
    hues the game does not use for players (SLOT_HUES).
  - LR overlay behind the playfield (priority P0 = $80: only over COLBAK) gives
    the terrain body (COLBAK) a per-band colour from palette 1.
"""
LAND_TOP = 42
LAND_LINES = 86          # 43 mode D rows; a DLI recolours the rows below (no map)
BAND_LINES = 6
BANDS = (LAND_LINES + BAND_LINES - 1) // BAND_LINES
OV_ADDR, OV_W = 0x01000, 168
MAP_ADDR, MAP_FIELDS = 0x08000, 13
SLOT_HUES = (0x3, 0x5, 0x6, 0x8, 0xA, 0xE, 0xF)
SLOTS = [h << 4 | l for h in SLOT_HUES for l in range(0, 16, 2)]
SKY = SLOTS[0:BANDS]
PF1 = SLOTS[BANDS:2 * BANDS]
PF2 = SLOTS[2 * BANDS:3 * BANDS]
TER = list(range(1, BANDS + 1))                     # overlay palette 1
MAP_CTRL = 2 << 6 | 1 << 4                          # ANTIC palette 2, overlay palette 1, P0
assert 3 * BANDS <= len(SLOTS)


def rgb(v):
    return (v >> 16) & 255, (v >> 8) & 255, v & 255


def pack(c):
    return (int(c[0]) & 0xFE) << 16 | (int(c[1]) & 0xFE) << 8 | (int(c[2]) & 0xFE)


# Per-band coefficients (also used by hook.s, so keep them integer):
#   KS sky brightness x128, HP haze of the edges towards the sky x256,
#   KT terrain brightness x128, HT haze of the terrain towards the sky x256.
KS, HP, KT, HT = [], [], [], []
for _b in range(BANDS):
    _t = _b / (BANDS - 1)                    # 0 = top of the view, 1 = bottom
    _haze = max(0.0, 1 - _t * 1.25)          # rows near the horizon are far away
    KS.append(round(128 * (0.72 + 0.5 * _t)))
    HP.append(round(255 * 0.5 * _haze))
    KT.append(round(128 * (0.85 + 0.35 * _t)))
    HT.append(round(255 * 0.6 * _haze))


def mul_shr(a, k, sh):
    """a * k >> sh (clamped to 255 for the x128 brightness factors), as hook.s."""
    return min(255, (a * k) >> sh)


def mix(a, b, k):
    """a moved towards b by k/256, as in hook.s."""
    return a + mul_shr(b - a, k, 8) if b >= a else a - mul_shr(a - b, k, 8)


def band_colours(sky, pf1, pf2, ter):
    """RGB tuples per band: (sky, pf1, pf2, terrain), from base RGB tuples."""
    out = []
    for b in range(BANDS):
        s = tuple(mul_shr(c, KS[b], 7) for c in sky)
        p1 = tuple(mix(c, d, HP[b]) for c, d in zip(pf1, s))
        p2 = tuple(mix(c, d, HP[b]) for c, d in zip(pf2, s))
        t = tuple(mix(mul_shr(c, KT[b], 7), d, HT[b]) for c, d in zip(ter, s))
        out.append((s, p1, p2, t))
    return out


def palettes(pal0, sky, pf1, pf2, ter):
    """Palettes 1 (overlay) and 2 (ANTIC in the map) for the game colours given
    as Atari colour values (reference for what hook.s writes)."""
    base = [rgb(pal0[c & 0xFE]) for c in (sky, pf1, pf2, ter)]
    p1, p2 = [0] * 256, list(pal0)
    for b, (s, c1, c2, t) in enumerate(band_colours(*base)):
        p2[SKY[b]], p2[PF1[b]], p2[PF2[b]] = pack(s), pack(c1), pack(c2)
        p1[TER[b]] = pack(t)
    return p1, p2


def xdl():
    x = bytearray()
    x += bytes([0x34, 0x00, LAND_TOP - 1])                   # OVOFF|MAPOFF|RPTL
    x += bytes([0x6A, 0x2E, LAND_LINES - 1])                 # GMON|MAPON|RPTL|OVADR
    x += bytes([OV_ADDR & 255, OV_ADDR >> 8 & 255, OV_ADDR >> 16, OV_W & 255, OV_W >> 8])
    step = MAP_FIELDS * 4                                    # MAPADR|MAPPAR|OVATT|LR
    x += bytes([MAP_ADDR & 255, MAP_ADDR >> 8 & 255, MAP_ADDR >> 16, step & 255, step >> 8])
    x += bytes([0, 0, 31, BAND_LINES - 1])                   # 32 px x BAND_LINES fields
    x += bytes([0x02 | 1 << 4, 0x00])                        # wide, overlay palette 1, ANTIC 0
    x += bytes([0x14, 0x80])                                 # OVOFF|MAPOFF, END
    return bytes(x)


def vram_images():
    """(address, bytes) blocks to place in VRAM."""
    ov = bytearray()
    for line in range(LAND_LINES):
        ov += bytes([TER[line // BAND_LINES]]) * OV_W
    mp = bytearray()
    for b in range(BANDS):
        mp += bytes([SKY[b], PF1[b], PF2[b], MAP_CTRL]) * MAP_FIELDS
    return [(0, xdl()), (OV_ADDR, bytes(ov)), (MAP_ADDR, bytes(mp))]
