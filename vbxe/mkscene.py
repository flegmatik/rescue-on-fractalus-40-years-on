"""
mkscene.py RFGAME.64K OUT.inc - the generated part of scene.s (the game's scene setup $9BA5 in native code, bank $10;
SPEED-PLAN 1.3, analysis/speed/C1-notes.md): the 45-point grid walk unrolled for each of the four heading quadrants, the
post-pass unrolled, and the tables (cell-index steps, quarter squares, the sine interpolation tables).

Read from the game image (asserted, so a different binary fails the build instead of building something wrong):
- the code of $9BA5..$9E6F (the routine this replaces) and of $98F1..$99E7 (sin / cos), byte for byte as analysed;
- the four 45-command tables $B31D / $B34A / $B377 / $B3A4 and the post-pass pair table $B3D1 (12 bytes);
- the sine table $4EA5 (high) / $4EE6 (low), 64 entries each, and the quadrant tables $98E9 / $98ED.
No game bytes are copied into the output: the commands become code, the sine table becomes T8 / FD (derived values).

Command byte c (per point i, the game's $9BFC loop): bit 7: x += A, z -= B, row - 1; else bit 6: x -= A, z += B, row + 1;
then (bit 5 / bit 4, after bit 7 or 6 tested from the same rotated byte): bit 5: x -= B, z -= A, column - 1; else bit 4:
x += B, z += A, column + 1. A = $A0/$A1, B = $A2/$A3. Point i = point i - 1 + the moves (point -1 = the origin $22A3 /
$22D1 / $22FF / $232D); c = 0 writes nothing (only point 0 of quadrant 00, after the game's copy of the origin).
The cell index steps column / row with nibble wrap: STEP tables per (column, row) step.

The idea of unrolling the 45 commands per quadrant, table-driven cell-index steps and an unrolled post-pass comes from the
Rescue-on-Fractalus-Optimization project (nosty / Solo / ilmenit: v14 scene_grid, scene_post2, gen_scene.py); this is an
independent 65C816 implementation for the disk version's addresses.
"""
import sys

G = open(sys.argv[1], "rb").read()
assert len(G) == 0x10000
out = open(sys.argv[2], "w")
L = []
A = L.append

# --- the code this replaces and the data it reads, as analysed (C1-notes.md), by SHA-256 (no game bytes in this file):
# any other binary stops the build
import hashlib
for lo, hi, h in ((0x9BA5, 0x9E70, "17ab26d2a81af6d94fe41e2b4d58f96452af999e0f2bd12ccf980dde953883da"),   # decode $9BA5..$9E6F
                  (0x98F1, 0x99E8, "04808fea802a99cd175a8411e05778882e0d151caa106e21decfc8c13e0e5717"),   # sin / cos $98F1
                  (0x98E9, 0x98F1, "11c3eaa708e0eeb9d26bc8c688d7b9f1f0697e0056e0307c8f833d8aa4174731"),   # quadrant tables
                  (0xB31D, 0xB3DD, "95cd0ca2ad4a2e79a904caa0254fc79d046cc6746a5c17d0f130eb8c1e6787bd"),   # commands + pairs
                  (0x4EA5, 0x4F26, "848a6dd051bb83b6b19438f0317d4b882c997244089067a33b5f138dba1721ad")):  # sine table
    assert hashlib.sha256(G[lo:hi]).hexdigest() == h, f"the game's ${lo:04X}..${hi - 1:04X} is not the analysed one"
assert G[0x98E9:0x98F1] == bytes([0, 0, 0xFF, 0xFF, 0, 0x3F, 0, 0x3F]), "quadrant tables $98E9 / $98ED"

QUADS = [("q11", 0xB31D), ("q10", 0xB34A), ("q01", 0xB3A4), ("q00", 0xB377)]   # $92 bits 7,6 -> table (the game's $9BAB)
PAIRS = list(G[0xB3D1:0xB3D1 + 12])
assert len(set(G[0xB31D:0xB3D1])) > 4 and all(p < 45 for p in PAIRS)

# --- moves: (dx, dz) as (sign, vector) with vectors A, B, S = A + B, D = A - B (DP names below)
MOVE = {0x80: ((1, "A"), (-1, "B"), 0, -1), 0x40: ((-1, "A"), (1, "B"), 0, 1),
        0x20: ((-1, "B"), (-1, "A"), -1, 0), 0x10: ((1, "B"), (1, "A"), 1, 0)}


def combine(c):
    """the point's total move for command c: (x as {A: k, B: k}, z as {..}, column step, row step); None = no write.
    The game tests bit 7 (first move +), else bit 6 (first move -), rotating the byte once per test; the second move is
    then tested on the next two bits: after bit 7 on bits 6 / 5, after bit 6 (or neither) on bits 5 / 4: the first of
    the two set: column - 1 (x -= B, z -= A), else the second: column + 1 (x += B, z += A)."""
    if c & 0x80:
        first, minus, plus = 0x80, 0x40, 0x20
    elif c & 0x40:
        first, minus, plus = 0x40, 0x20, 0x10
    else:
        first, minus, plus = 0, 0x20, 0x10
    second = 0x20 if c & minus else 0x10 if c & plus else 0
    if not first and not second:
        return None
    x, z, dc, dr = {"A": 0, "B": 0}, {"A": 0, "B": 0}, 0, 0
    for mv in (first, second):
        if mv:
            (sx, vx), (sz, vz), cc, rr = MOVE[mv]
            x[vx] += sx; z[vz] += sz; dc += cc; dr += rr
    return x, z, dc, dr


def vec(d):
    """{A: a, B: b} with a, b in -1..1 -> (sign, name) of A, B, S = A + B or D = A - B"""
    a, b = d["A"], d["B"]
    return {(1, 0): (1, "A"), (-1, 0): (-1, "A"), (0, 1): (1, "B"), (0, -1): (-1, "B"),
            (1, 1): (1, "S"), (-1, -1): (-1, "S"), (1, -1): (1, "D"), (-1, 1): (-1, "D")}[(a, b)]


DPN = {"A": "$A0", "B": "$A2", "S": "VS", "D": "VD"}
STEPS = sorted({(dc, dr) for _, t in QUADS for c in G[t:t + 45] for r in [combine(c)] if r for dc, dr in [r[2:]]
                if (dc, dr) != (0, 0)})


def step_label(dc, dr):
    return f"step_{'m' if dc < 0 else 'p' if dc > 0 else 'z'}{'m' if dr < 0 else 'p' if dr > 0 else 'z'}"


A("; generated by mkscene.py from build/side/rfgame.64k (the game's command / pair tables): do not edit")
A("; (scene.s includes this; .a16 .i8 on entry of each grid body, DP = 0, DBR = 0)")
A("")
for qn, t in QUADS:
    cmds = list(G[t:t + 45])
    A(f"; quadrant {qn}: commands ${t:04X} ({' '.join(f'{c:02X}' for c in cmds)})")
    A(f"grid_{qn}:")
    A("        .a8")
    A("        .i8")
    A("        rep #$20")
    A("        .a16")
    for i, c in enumerate(cmds):
        r = combine(c)
        if r is None:
            # point 0 of quadrant 00: the game copied the origin into point 0 before its loop; XR / ZR hold it
            assert i == 0 and qn == "q00", (qn, i, c)
        else:
            (sx, vx) = vec(r[0]); (sz, vz) = vec(r[1])
            A(f"        lda XR                  ; point {i}: command ${c:02X}")
            A(f"        {'clc' if sx > 0 else 'sec'}")
            A(f"        {'adc' if sx > 0 else 'sbc'} {DPN[vx]}")
            A("        sta XR")
            A("        lda ZR")
            A(f"        {'clc' if sz > 0 else 'sec'}")
            A(f"        {'adc' if sz > 0 else 'sbc'} {DPN[vz]}")
            A("        sta ZR")
        if r is None:
            A(f"        lda ZR                  ; point {i}: command $00 (the origin)")
        # class: z < $20 (signed): $80; else x >= 0: x < z ? 0 : $20; x < 0: -x < z ? 0 : $40 (16-bit unsigned)
        A(f"        bmi f{qn}{i}")
        A("        cmp #$0020")
        A(f"        bcc f{qn}{i}")
        A("        lda XR")
        A(f"        bmi n{qn}{i}")
        A("        ldy #$20")
        A("        cmp ZR")
        A(f"        bcs c{qn}{i}")
        A("        ldy #$00")
        A(f"        bra c{qn}{i}")
        A(f"n{qn}{i}:   eor #$FFFF")
        A("        inc a")
        A("        ldy #$40")
        A("        cmp ZR")
        A(f"        bcs c{qn}{i}")
        A("        ldy #$00")
        A(f"        bra c{qn}{i}")
        A(f"f{qn}{i}:   ldy #$80")
        A(f"c{qn}{i}:   sep #$20")
        A("        .a8")
        A(f"        sty $24B4+{i}")
        A("        lda XR")
        A(f"        sta $22A4+{i}")
        A("        lda XR+1")
        A(f"        sta $22D2+{i}")
        A("        lda ZR")
        A(f"        sta $2300+{i}")
        A("        lda ZR+1")
        A(f"        sta $232E+{i}")
        if r is not None and r[2:] != (0, 0):
            A(f"        lda f:B10+{step_label(*r[2:])},x")
            A("        tax")
        A(f"        stx $2276+{i}")
        A("        lda $0900,x")
        A(f"        sta $23B5+{i}")
        A("        tax                     ; E = cell * 16 + K (= ((cell - $8C) * 256 - $8B) >> 4, arithmetic)")
        A("        lda f:B10+e16l,x")
        A("        clc")
        A("        adc VK")
        A(f"        sta $235B+{i}")
        A("        lda f:B10+e16h,x")
        A("        adc VK+1")
        A(f"        sta $2388+{i}")
        A(f"        ldx $2276+{i}")
        A("        rep #$20")
        A("        .a16")
    A("        jmp gdone")
    A("")

# post-pass ($9D99): pairs (p, q) in order; p class 0 and q far ($80): q -> z = $0020, class 0; p far and q class 0:
# p -> the same. $B5 = the pair's end index (2k + 2) at a change, $28DB = the last pair's first point.
A("; the post-pass ($9D99), pairs from $B3D1: " + " ".join(f"({PAIRS[k]},{PAIRS[k + 1]})" for k in range(0, 12, 2)))
A("postpass:")
A("        .a8")
for k in range(0, 12, 2):
    p, q = PAIRS[k], PAIRS[k + 1]
    A(f"        lda $24B4+{p}")
    A(f"        bmi pf{k}")
    A(f"        bne pn{k}")
    A(f"        lda $24B4+{q}")
    A(f"        bpl pn{k}")
    A(f"        lda #{k + 2}")
    A("        sta $B5")
    A(f"        stz $232E+{q}")
    A("        lda #$20")
    A(f"        sta $2300+{q}")
    A(f"        stz $24B4+{q}")
    A(f"        bra pn{k}")
    A(f"pf{k}:   lda $24B4+{q}")
    A(f"        bne pn{k}")
    A(f"        lda #{k + 2}")
    A("        sta $B5")
    A(f"        stz $232E+{p}")
    A("        lda #$20")
    A(f"        sta $2300+{p}")
    A(f"        stz $24B4+{p}")
    A(f"pn{k}:")
A(f"        lda #{PAIRS[10]}")
A("        sta $28DB")
A("        rts")
A("")

# --- tables
def byts(label, data):
    A(f"{label}:")
    for i in range(0, len(data), 16):
        A("        .byte " + ",".join(f"${b:02X}" for b in data[i:i + 16]))


def words(label, data):
    A(f"{label}:")
    for i in range(0, len(data), 8):
        A("        .word " + ",".join(f"${w & 0xFFFF:04X}" for w in data[i:i + 8]))


A("; cell-index steps: (index & $0F) + column step, (index & $F0) + 16 * row step, nibbles wrapped")
for dc, dr in STEPS:
    byts(step_label(dc, dr), [((v + dc) & 0x0F) | ((v & 0xF0) + 16 * dr) & 0xF0 for v in range(256)])

A("; cell * 16, low and high byte")
byts("e16l", [(c << 4) & 255 for c in range(256)])
byts("e16h", [c >> 4 for c in range(256)])
A("; quarter squares x * x / 4, x = 0..510, and Q(|k - 255|), k = 0..510 (a * b = Q(a + b) - Q(|a - b|))")
words("qsq", [x * x // 4 for x in range(511)])
words("qsqd", [abs(k - 255) ** 2 // 4 for k in range(511)])


def T(a):
    """the game's $99A6: the sine table value for angle a (24-bit, quadrant mirrored / negated)"""
    q = a >> 6
    y = (a & 0x3F) ^ (0, 0x3F, 0, 0x3F)[q]
    v = G[0x4EA5 + y] << 8 | G[0x4EE6 + y]
    return v if q < 2 else (-v) & 0xFFFFFF


def s24(v):
    return v - (1 << 24) if v & 0x800000 else v


T8 = [(8 * s24(T(a))) & 0xFFFFFF for a in range(256)]
A("; T8[a] = 8 * T(a) (24-bit): low / mid word and high byte (as a word); FD[f][a] = f * (T(a + 1) - T(a)), 16-bit signed")
words("t8w", [t & 0xFFFF for t in T8])
words("t8hw", [t >> 16 for t in T8])
FD = []
for f in range(8):
    for a in range(256):
        d = f * (s24(T((a + 1) & 255)) - s24(T(a)))
        assert -0x8000 <= d < 0x8000
        FD.append(d & 0xFFFF)
words("fdw", FD)
out.write("\n".join(L) + "\n")
