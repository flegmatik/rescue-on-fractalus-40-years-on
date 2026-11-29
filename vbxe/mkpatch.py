"""
mkpatch.py - patch list for the 2x renderer, from build/hook0syms.inc and the
hires.s jump table (build/hires.lbl: the DLI entries are hard-coded as JML
targets in the game, so they must follow a jump table change).

Writes build/hrpatch.inc (ca65 macro hr_patch: a table and a loop that
checks every site still holds the original bytes, then patches; carry set =
mismatch, nothing patched) and
build/hrpatch.json (same list, for mkstate tests).
"""
import json
import os

HERE = os.path.dirname(os.path.abspath(__file__))
# the debug build (make DEBUG=1, snd.s dbg_vbi): DMACTL with playfield width 2 for the counter line below the overlay (VSTUB);
# the Makefile passes DEBUG in the environment
DMW = 2 if os.environ.get("DEBUG") == "1" or os.environ.get("DIAG") == "1" or os.environ.get("FPS50") == "1" else 0   # (also DIAG1, make DIAG=1: snd.s dg_vbi; the FPS50 cart: f50_vbi)


def symbols(name):
    out = {}
    for line in open(os.path.join(HERE, "build", name)):
        parts = line.split()
        if len(parts) >= 3:
            try:
                out[parts[2].lstrip(".")] = int(parts[1], 16)
            except ValueError:
                pass
    return out


syms = {}
for line in open(os.path.join(HERE, "build", "hook0syms.inc")):
    if "=" in line:
        k, v = line.split("=")
        syms[k.strip()] = int(v.strip().lstrip("$"), 16)
hsyms = symbols("hires.lbl")
gsyms = symbols("gate.lbl")             # gate.s (render once per tick), at $9E80
GATE = list(open(os.path.join(HERE, "build", "gate.bin"), "rb").read())


def lohi(a):
    return [a & 255, a >> 8]


def jml(label):                      # bank 1, as the game's DLI patches do
    return [0x5C] + lohi(hsyms[label]) + [0x01]


HELPPOLL = [0xA5, 0x04, 0xD0, 0x21, 0xAD, 0x21, 0x9F, 0xE0, 0x11, 0xD0, 0x02, 0xA9, 0xA8,
            0xC9, 0x04, 0xF0, 0x07, 0x18, 0x69, 0x08, 0x90, 0x02, 0xA9, 0x04, 0x8D, 0x21, 0x9F,
            0xE0, 0x80, 0xD0, 0x03, 0x4C, 0xAF, 0x52, 0x4C, 0x9C, 0x53,
            0xA9, 0x04, 0x8D, 0x21, 0x9F, 0xE0, 0xFF, 0xD0, 0x0E, 0xAD, 0x10, 0xD0, 0xF0, 0x09,
            0xAD, 0x1F, 0xD0, 0x29, 0x07, 0xC9, 0x07, 0xF0, 0xE6, 0x4C, 0xE0, 0x9A, 0xEA]
assert len(HELPPOLL) == 64
# the flight loop's own poll ($518F: cpx #$80 / bne $5196 / jmp $52AF) with the same demo rule; lives in the old divide
# $9AB8-$9BA4 (dead: its only callers were the retired $9E70 code). lda $04 / beq n / cpx #$FF / bne b / lda $D010 /
# beq b / lda $D01F / and #7 / cmp #7 / bne b / n: cpx #$80 / bne c / b: jmp $52AF / c: jmp $5196
HELPFLT = [0xA5, 0x04, 0xF0, 0x12, 0xE0, 0xFF, 0xD0, 0x18, 0xAD, 0x10, 0xD0, 0xF0, 0x13,
           0xAD, 0x1F, 0xD0, 0x29, 0x07, 0xC9, 0x07, 0xD0, 0x0A,
           0xE0, 0x80, 0xD0, 0x03, 0x4C, 0xAF, 0x52, 0x4C, 0x96, 0x51,
           0x4C, 0xE0, 0x9A]
assert len(HELPFLT) == 35
# DEMOEXIT ($9AE0, the demo's end from either poll): the cart's phase state back to a fresh title's (apon, apinit,
# tbrev, drstep, dockview, defer all 0), else the stale approach / tube / flight overlay stays on over the restarted
# game; then the BREAK path. lda #0 / sta apon / apinit / tbrev / drstep / dockview / defer / jmp $52AF.
# (C4, 2026-11-22) The addresses come from build/hook0syms.inc: the stub had $05C8 / $05CA hard-coded as apon / apinit,
# stale since hook0's layout moved (they became xdl_l[0] / xdl_l[2]): after the demo's end buffer 2's XDL entry was $00,
# every later flight showed buffer 0's old picture every 4th frame, and apon / apinit stayed set. Every target is a hook0
# label (asserted below: the six variables, in bank 0, none of them the XDL / prv tables).
DEMOEXIT_VARS = ["H0_APON", "H0_APINIT", "H0_TBREV", "H0_DRSTEP", "H0_DOCKVIEW", "H0_DEFER"]
DEMOEXIT = [0xA9, 0x00]
for _v in DEMOEXIT_VARS:
    DEMOEXIT += [0x8D] + lohi(syms[_v])         # sta abs
DEMOEXIT += [0x4C, 0xAF, 0x52]
assert len(DEMOEXIT) == 23 and len(set(syms[v] for v in DEMOEXIT_VARS)) == len(DEMOEXIT_VARS)
assert all(syms[v] < 0x10000 and not (syms["H0_XDL_L"] <= syms[v] < syms["H0_PRV"] + 4) for v in DEMOEXIT_VARS), \
    "DEMOEXIT would clear hook0's XDL / prv tables"

# TUNESTUB ($9B00, the dead old divide): the options page holds the game's VBI (hook0 body), whose tail runs the title tune's sequencer:
# lda $E7 / beq . ; $E7 = the tune is on, then (the gate) inc $062D / lda $E7 / bit $062D / bne . / jsr $6E4A. Called from hook0 body while
# the page is open, only for MUSIC = ORIGINAL (SET_MUSIC $120012 = 4: settings.inc MUS_ORIG): lda $E7 / beq r / lda $120012 / cmp #4 / bne r /
# inc $062D / lda $E7 / bit $062D / bne r / jmp $6E4A / r: rts
TUNESTUB = [0xA5, 0xE7, 0xF0, 0x15, 0xAF, 0x12, 0x00, 0x12, 0xC9, 0x04, 0xD0, 0x0D, 0xEE, 0x2D, 0x06, 0xA5, 0xE7,
            0x2C, 0x2D, 0x06, 0xD0, 0x03, 0x4C, 0x4A, 0x6E, 0x60]


# TUNESTUB's neighbour: the Covox title music's sample clock in the game's idle loops (cvx.s music mode; CVMON = its flag byte at $9B20 =
# 1 while music plays, set / cleared by cvx.s with `sta f:$009B20`: the byte is zero in the patched RAM). Both stubs are 6502 code that
# calls cvx.s cvx_pump ($260004) through the usual native switch (php sei clc xce rep #$30 jsl .. sep #$30 sec xce plp), only when the flag
# is set (a plain `lda flag / beq` otherwise):
#  PSTUB $9B21 (the START poll $5A71, called in a loop by the bay's idle code at $609B and by the title / score loop at $5A02): its first
#    instruction `lda $D01F` is replaced by `jsr PSTUB`; PSTUB: lda CVMON / beq n / <native pump> / n: lda $D01F / rts
#  WSTUB $9B39 (the game's frame wait $3CB2: lda #0 / sta $14 / lda $4C / cmp $14 / bne .., called by the title loop's `jsr $3CCA` for 2
#    frames): $3CB6..$3CBB (lda $4C / cmp $14 / bne) becomes `jsr WSTUB / nop nop nop`; WSTUB: lda $4C / pha / l: lda CVMON / beq s /
#    <native pump> / s: pla / pha / cmp $14 / bne l / pla / rts   (A is kept by the pump; the loop's exit test is unchanged)
CVX_PUMP_JSL = [0x22, 0x04, 0x00, 0x26]
NATIVE_PUMP = [0x08, 0x78, 0x18, 0xFB, 0xC2, 0x30] + CVX_PUMP_JSL + [0xE2, 0x30, 0x38, 0xFB, 0x28]
assert len(NATIVE_PUMP) == 15
PUMPSTUB = ([0x00] +                                                       # $9B20 CVMON
            [0xAD, 0x20, 0x9B, 0xF0, 0x0F] + NATIVE_PUMP + [0xAD, 0x1F, 0xD0, 0x60] +      # $9B21 PSTUB .. $9B38
            [0xA5, 0x4C, 0x48, 0xAD, 0x20, 0x9B, 0xF0, 0x0F] + NATIVE_PUMP +               # $9B39 WSTUB
            [0x68, 0x48, 0xC5, 0x14, 0xD0, 0xE6, 0x68, 0x60])
assert len(PUMPSTUB) == 1 + 24 + 31, len(PUMPSTUB)
assert 0x9B20 + len(PUMPSTUB) <= 0x9BA4


# The title screen's overlay (ttl.s, bank $2A; step 5). State bytes in the dead old divide behind PUMPSTUB: TTL_ST $9B59 (the module's state, 0 idle),
# TTL_REQ $9B5A (the exit asked for), TTL_LATCH $9B5B (an exit's tail: the module does not restart; hires.s fv_main clears it in every VBI of another
# chain). VSTUB $9B5C replaces the text VBI's first instruction (`lda $022F`, $53C5): the usual native call of ttl_vbi ($2A0004), then lda #$20 / rts
# (blank ANTIC, 2026-11-22: the text VBI's `sta $D400` gets list DMA only, no playfield; it was lda $022F; the shadow stays the game's).
# XSTUB $9B6F replaces the title screen's one exit call (`jsr $6E7E` at $5A07, every way out ends there: START / fire, HELP, the attract): latch = 1,
# and if the overlay is up: REQ = 1 and wait (the VBIs run, the Covox pump too: jsr PSTUB $9B21) until ttl.s has put the borrowed VRAM back (TTL_ST = 0),
# then jmp $6E7E; a watchdog of 200 frames (RTCLOK low byte $14 reaches the deadline kept at $9B98) ends the wait if the overlay never answers.
# lda #1 / sta LATCH / lda ST / beq chk / lda #1 / sta REQ / lda $14 / clc / adc #200 / sta $9B98 / w: jsr $9B21 / lda ST / beq chk /
# lda $14 / cmp $9B98 / bne w / chk: lda LATCH / cmp #2 / bne out / lda #0 / rts / out: jmp $6E7E / (the deadline byte $9B98 follows)
# (LATCH = 2 is set by ttl.s when the exit is the rotation's own: H1, the title music runs on through bay -> title -> Hall of Fame)
TTLSTUB = ([0x00, 0x00, 0x00] +
           [0x08, 0x78, 0x18, 0xFB, 0xC2, 0x30, 0x22, 0x04, 0x00, 0x2A, 0xE2, 0x30, 0x38, 0xFB, 0x28, 0xA9, 0x20 | DMW, 0xEA, 0x60] +
           [0xA9, 0x01, 0x8D, 0x5B, 0x9B, 0x8D, 0x5A, 0x9B,                       # LATCH = 1, REQ = 1 (harmless without the overlay: ttl.s clears it)
            0xAD, 0x59, 0x9B, 0xF0, 0x17,                                          # lda ST / beq chk
            0xA5, 0x14, 0x18, 0x69, 0xC8, 0x8D, 0x58, 0x9B,                        # the watchdog's deadline (200 frames) in $9B58
            0x20, 0x21, 0x9B, 0xAD, 0x59, 0x9B, 0xF0, 0x07, 0xA5, 0x14, 0xCD, 0x58, 0x9B, 0xD0, 0xF1,
            0xAD, 0x5B, 0x9B, 0xC9, 0x02, 0xF0, 0x03,                              # chk: LATCH = 2: the rotation's own exit
            0x4C, 0x7E, 0x6E,                                                      # (the game's tune stop)
            0xA2, 0xF7, 0x9A, 0x4C, 0x31, 0x3D])                                   # idle: S = $F7 (the base depth), jmp $3D31 (ttl.s has set $060B = 0: the bay again)
assert len(TTLSTUB) == 3 + 19 + 52 and 0x9B59 + len(TTLSTUB) == 0x9BA3 <= 0x9BA4


# HOLDSTUB ($9AF7, the dead old divide's last bytes before TUNESTUB; H2): the title loop's wait for the game-over tune ($5966: lda $E5 / bne $5966) becomes
# jsr HOLDSTUB / nop: lda $E5 / ora HOLD / bne HOLDSTUB / rts; HOLD ($9AFF) is set by ttl.s while the name entry is open (it also keeps the loop's other inputs,
# START / stick / OPTION, from running). The loop is only entered when E5 is non-zero at $5962 (a game over).
HOLDSTUB = [0xA5, 0xE5, 0x0D, 0xFF, 0x9A, 0xD0, 0xF9, 0x60, 0x00]
assert len(HOLDSTUB) == 9 and 0x9AF7 + len(HOLDSTUB) == 0x9B00


# Blank ANTIC step 2 (2026-11-23): hook0's register shadow (VIDEO_CONTROL, XDL_ADR0..2) lives in the 4 bytes the $9F20 site
# below zeroes ($9F22..$9F25, behind CFULL and HLATCH)
assert syms["H0_VBSV"] == 0x9F22 and syms["H0_VBSX"] == syms["H0_VBSV"] + 1, "hook0's shadow is not at $9F22..$9F25"


# Blank ANTIC (2026-11-22, analysis/blank-antic/plan.md step 1): in every game phase ANTIC runs only a JVB-only display list (no
# line is displayed; the picture is the VBXE overlay's alone; ANTIC stays for the VBI NMI, VCOUNT and WSYNC). BLANKDL $9ADB: the
# dead old divide's 5 bytes between HELPFLT ($9AB8..$9ADA) and DEMOEXIT ($9AE0): `41 DB 9A` (JVB to itself: ANTIC fetches it at
# the top of the frame and waits for the vertical blank) + DLSINK $9ADE/$9ADF, where the game's 14 DLISTL / DLISTH stores go
# (the RAM shadows the hooks read, VDSLST and the DL memory, stay as they are). installer_hr.s points ANTIC at it once.
BLANKDL = 0x9ADB
DLSINK = BLANKDL + 3
assert 0x9AB8 + len(HELPFLT) == BLANKDL and DLSINK + 2 == 0x9AE0
DLSTORES = [0x3E62, 0x5077, 0x5083, 0x5B7B, 0x5CAC, 0x5D37, 0x6294]       # each `sta $D402`, its `sta $D403` 5 bytes on


PATCHES = [  # (address, original bytes, new bytes, comment)
    (0xB092, [0x86, 0x60, 0xA5, 0x95], [0x4C] + lohi(syms["H0_HB092"]) + [0xEA], "ridge segment -> hb092"),
    (0x3EA8, [0x20, 0xB0, 0xAA], [0x20] + lohi(syms["H0_HFSTART"]), "frame start (buffer 2)"),
    (0x3EE6, [0x20, 0xB0, 0xAA], [0x20] + lohi(syms["H0_HFSTART"]), "frame start (buffer 1)"),
    (0x3EBD, [0xA9, 0x02, 0x85, 0x42], [0x20] + lohi(syms["H0_HFEND2"]) + [0xEA], "frame end, flip to 2"),
    (0x3F22, [0xA9, 0x01, 0x85, 0x42], [0x20] + lohi(syms["H0_HFEND1"]) + [0xEA], "frame end, flip to 1"),
    (0x3EB2, [0x20, 0xA8, 0xAB], [0x20] + lohi(syms["H0_HSKY"]), "1x sky fill (buffer 2)"),
    (0x3EF0, [0x20, 0xA8, 0xAB], [0x20] + lohi(syms["H0_HSKY"]), "1x sky fill (buffer 1)"),
    (0xA442, [0x11, 0x80, 0x91, 0x80], [0x20] + lohi(syms["H0_HOBJ"]) + [0xEA], "object pixel -> hobj"),
    # (blank ANTIC: the DLI hooks hr_dlia / hr_dlib / hr_dlap / hr_dlbay / hr_dl134 and the DLI colour patches of 61ba72c / F are
    # retired: the JVB-only list has no DLI bits, the game's DLI handlers never run)
    (BLANKDL, [0xB0, 0x85, 0xB1, 0x26, 0xB2], [0x41] + lohi(BLANKDL) + [0x00, 0x00], "blank ANTIC: the JVB-only display list + the DLIST sink"),
    ] + [
    (a + d, [0x8D, 0x02 + d // 5, 0xD4], [0x8D] + lohi(DLSINK + d // 5), "blank ANTIC: the game's DLIST%s store -> the sink" % "LH"[d // 5])
    for a in DLSTORES for d in (0, 5)] + [
    # DMACTL: list DMA only ($20: no playfield, no P/M) in the launch VBI (hires.s hr_lvbi: also GRACTL 0 / GRAFM 0, the flight's
    # missiles off), the title / score VBI (TTLSTUB's VSTUB above) and the display start's own write ($5D0C, A = $3F: the next
    # VBI writes $20 anyway); its GRACTL 3 -> 0 (no P/M to GTIA). The flight's VBI (hr_flvbi) likewise since B4 (the torpedo / gunsight are drawn in the overlay: objs.s gsfill).
    # The RAM shadow SDMCTL $022F keeps the game's values (ttl.s, hires.s read it).
    (0x52D0, [0xAD, 0x2F, 0x02, 0x8D, 0x00, 0xD4], jml("hr_lvbi") + [0xEA, 0xEA], "blank ANTIC: launch VBI DMACTL -> hr_lvbi ($20, GRACTL 0)"),
    (0x5D0C, [0x8D, 0x00, 0xD4], [0xEA, 0xEA, 0xEA], "blank ANTIC: display start DMACTL $3F write: nop"),
    (0x5D0F, [0xA9, 0x03], [0xA9, 0x00], "blank ANTIC: display start GRACTL 3 -> 0"),
    # COLBK is now the whole picture's background (every line, and the overlay's transparent pixels): the day / night flicker's
    # COLBK write ($5291, flight VBI, levels >= 16) becomes HITCLR (no collision reads in the game), the title VBI's colour loop
    # ($53E6 ldx #4 .. sta $D016,x) writes COLPF0..3 only (no attract colour cycling in COLBK)
    (0x5291, [0x8D, 0x1A, 0xD0], [0x8D, 0x1E, 0xD0], "blank ANTIC: flicker COLBK write -> HITCLR"),
    (0x53E6, [0xA2, 0x04], [0xA2, 0x03], "blank ANTIC: title VBI colour loop COLPF0..3 only (no COLBK)"),
    (0x62D3, [0x20, 0xF9, 0x68], [0x20] + lohi(syms["H0_HAPPR"]), "planet approach -> happr"),
    # approach: the 1x planet one colour lower, under the overlay (body PF1, band
    # PF0; PF2 would be above it, with the pillars), the end test to match
    (0x6959, [0xA9, 0xFF], [0xA9, 0xAA], "approach: 1x planet body $AA"),
    (0x696A, [0xA9, 0xAA], [0xA9, 0x55], "approach: 1x band $55"),
    (0x62D9, [0xC9, 0xFF], [0xC9, 0xAA], "approach ends when the body reaches row 0"),
    # HELP starts the demo droid (where OPTION did): the game's start test ($604F lda $D01F / and #$04 / bne $605A, the
    # bay before the first launch) and the score screen's ($5A10, same) read HLATCH ($9F21: $04 idle, bit 2 clear while a
    # HELP press is armed) instead of CONSOL; the `and #$04` stays as the game has it. The VBI input poll's start ($5395 cpx
    # #$80 / bne $539C, X = the IRQ's key code, $FF none, $11 = HELP) jumps to the stub HELPPOLL at $9EC0 (the dead rest of
    # $9E70, after the tick gate, 64 bytes). Outside the demo ($04 = 0): HLATCH counts: HELP loads $A8, each poll adds 8 and
    # bit 2 stays clear until the carry (10 polls), then back to $04; BREAK ($80) -> $52AF as the game. In the demo ($04 != 0):
    # HLATCH idle, any key, TRIG0 or a console key sets X = $80 (the BREAK path: restart at the bay, $04 cleared at $3CF5).
    # $9EC0: lda $04 / bne demo / lda L / cpx #$11 / bne n1 / lda #$A8 / n1: cmp #4 / beq st / clc / adc #8 / bcc st /
    # lda #4 / st: sta L / chk: cpx #$80 / bne ok / jmp $52AF / ok: jmp $539C / demo: lda #4 / sta L / cpx #$FF / bne brk /
    # lda $D010 / beq brk / lda $D01F / and #7 / cmp #7 / beq ok / brk: ldx #$80 / bne chk
    (0x9EC0, [0x9D, 0x2D],
     HELPPOLL, "HELP poll stub (HLATCH $9F21) in $9E70's dead rest"),
    (0x5395, [0xE0, 0x80, 0xD0, 0x03], [0x4C, 0xC0, 0x9E, 0xEA], "VBI input poll -> HELP poll stub"),
    (0x9AB8, [0x06, 0xB0], HELPFLT, "HELP: flight poll stub in the dead old divide"),
    (0x9AE0, [0x06, 0xB0], DEMOEXIT, "demo exit: phase state reset, then BREAK"),
    (0x9AF7, [0xB0, 0x85], HOLDSTUB, "H2: HOLDSTUB + HOLD ($9AFF) in the dead old divide"),
    (0x5966, [0xA5, 0xE5, 0xD0, 0xFC], [0x20, 0xF7, 0x9A, 0xEA], "H2: the title loop's wait for the game-over tune also waits for HOLD (the name entry)"),
    # the game-over tune (music.s mus_dgo, $22001A): the title's print starts it at $588F (`jsr $6F89`, Y = $E5 = 5) and then tests the
    # demo flag (lda $04 / bne $58F8 / jmp $58A4). A JSL needs 4 bytes: the jmp becomes a beq (always taken after the bne), the same
    # 10 bytes: jsl $22001A / lda $04 / bne $58F8 / beq $58A4 (nothing branches or jumps into $5890..$5898). mus_dgo plays the user's
    # MOD (one-shot; at its end $E5 / $E7 / $0655 = 0 as the game's $6E7E), or for MUSIC ORIGINAL tail-calls $6F89 (its RTS returns to
    # $5893). The other $6F89 call ($5F14, Y = $0B) stays the game's.
    (0x588F, [0x20, 0x89, 0x6F, 0xA5, 0x04, 0xD0, 0x62, 0x4C, 0xA4, 0x58],
     [0x22, 0x1A, 0x00, 0x22, 0xA5, 0x04, 0xD0, 0x61, 0xF0, 0x0B], "game-over tune: jsl music.s mus_dgo instead of jsr $6F89"),
    (0x9B00, [0x30, 0x04], TUNESTUB, "options page: the game's tune sequencer once per held VBI (MUSIC = ORIGINAL)"),
    (0x9B20, [0x50, 0x10], PUMPSTUB, "Covox title music: CVMON flag + the pump stubs in the dead old divide (cvx.s music mode)"),
    (0x5A71, [0xAD, 0x1F, 0xD0], [0x20, 0x21, 0x9B], "START poll (bay idle loop, title loop) -> PSTUB: the Covox pump"),
    (0x9B59, [0x10, 0x38], TTLSTUB, "title overlay (ttl.s): state bytes, VSTUB (text VBI), XSTUB (the title's exit) in the dead old divide"),
    (0x53C5, [0xAD, 0x2F, 0x02], [0x20, 0x5C, 0x9B], "text VBI's first instruction -> VSTUB (ttl.s once per VBI, then lda $022F)"),
    (0x5A07, [0x20, 0x7E, 0x6E], [0x20, 0x6F, 0x9B], "title screen exit -> XSTUB (waits for the overlay's VRAM to be restored)"),
    (0x59FA, [0xA5, 0x6C, 0xF0, 0x04, 0xA5, 0x49, 0x10, 0x05], [0x4C, 0x07, 0x5A, 0xEA, 0xEA, 0xEA, 0xEA, 0xEA], "H1: the title's idle exit ($E2 >= $80 and $91 = $C0, forced by ttl.s after the Hall of Fame) no longer needs $6C / $49"),
    (0x9B1A, [0x26, 0xB1, 0x30, 0x04, 0x24], [0x38, 0x6E, 0x1F, 0x9B, 0x60], "H1: BAYSTUB: sec / ror BAYLIVE ($9B1F: non-zero once the bay's idle loop has run) / rts"),
    (0x605A, [0xA5, 0xE2, 0x10, 0x17, 0xA6, 0xE7, 0xD0, 0x0D], [0x20, 0x1A, 0x9B, 0xA5, 0xE2, 0x10, 0x14, 0xEA], "H1: the bay's idle loop announces itself (BAYSTUB) and its attract ($E2 >= $80) no longer waits for the game's tune to end ($E7 = 0 / $91 = $C0: never true with our music)"),
    (0x3CB6, [0xA5, 0x4C, 0xC5, 0x14, 0xD0, 0xFC], [0x20, 0x39, 0x9B, 0xEA, 0xEA, 0xEA], "frame wait $3CB2 -> WSTUB: the Covox pump"),
    (0x518F, [0xE0, 0x80, 0xD0, 0x03], [0x4C, 0xB8, 0x9A, 0xEA], "flight poll -> demo-end stub"),
    (0x604F, [0xAD, 0x1F, 0xD0], [0xAD, 0x21, 0x9F], "bay start test: HLATCH instead of CONSOL"),
    (0x5A10, [0xAD, 0x1F, 0xD0], [0xAD, 0x21, 0x9F], "score screen test: HLATCH instead of CONSOL"),
    # the rescued pilot: the walk routine's 1x figure ($79EB, called once per
    # walk frame from $79D6) becomes a native call of pilot.s (bank 5), which
    # draws the 2x figure into the overlay: php, sei, clc, xce, rep #$30,
    # jsl $050000, sep #$30, sec, xce, plp, rts
    (0x79EB, [0xA9, 0x06, 0x85, 0xC2, 0xA9, 0x00, 0x85, 0xC1,
              0x38, 0xA5, 0xC1, 0xE5, 0x50, 0x85, 0xC1, 0xA5],
     [0x08, 0x78, 0x18, 0xFB, 0xC2, 0x30, 0x22, 0x00, 0x00, 0x05,
      0xE2, 0x30, 0x38, 0xFB, 0x28, 0x60], "pilot figure -> pilot.s (2x)"),
    # the alien's attack face: each row the game composes ($7E16, at $8F) is
    # handed to pilot.s instead of plotted 1x; pilot.s draws the frame at 2x
    # after the last row. php, sei, clc, xce, rep #$30, jsl $050003,
    # sep #$30, sec, xce, plp, nop x 4 (then $7E3F moves the row pointers on)
    (0x7E2B, [0xA0, 0x10, 0xB9, 0x8F, 0x00, 0x85, 0x84, 0xAA, 0xBD, 0x00,
              0xBE, 0x31, 0x8B, 0x05, 0x84, 0x91, 0x8D, 0x88, 0x10, 0xEE],
     [0x08, 0x78, 0x18, 0xFB, 0xC2, 0x30, 0x22, 0x03, 0x00, 0x05,
      0xE2, 0x30, 0x38, 0xFB, 0x28, 0xEA, 0xEA, 0xEA, 0xEA, 0xEA], "alien face row -> pilot.s (2x)"),
    # the stars between the tube and the approach: the game's scroll of the
    # four star players ($685E..$6897, called from the VBI effect $683F) is
    # done by pilot.s, which then draws them as small dots in the overlay.
    # php, sei, clc, xce, rep #$30, jsl $050006, sep #$30, sec, xce, plp, rts
    # the per-point projection ($9E70, from $A125 / $A153: two 16-bit divides
    # and the scaling of the 1x screen position) in native code, bank $10
    # (proj.s, SPEED-PLAN 1.1): php, sei, clc, xce, rep #$30, jsl $100000,
    # sep #$30, sec, xce, plp, rts
    (0x9E70, [0xBD, 0xB4, 0x24, 0x09, 0x10, 0x9D, 0xB4, 0x24, 0xA0, 0x00, 0xBD, 0x00, 0x23, 0x85, 0xAE, 0xBD],
     [0x08, 0x78, 0x18, 0xFB, 0xC2, 0x30, 0x22, 0x00, 0x00, 0x10,
      0xE2, 0x30, 0x38, 0xFB, 0x28, 0x60], "projection $9E70 -> proj.s (native)"),
    # the scene setup / terrain decode ($9BA5, from hgate at the frame start: prelude $A9E4, sin / cos $98F1, the four
    # products $9DF4, the 45-point grid walk, the post-pass) in native code, bank $10 offset $4000 (scene.s, SPEED-PLAN
    # 1.3, C1): php, sei, clc, xce, rep #$30, jsl $104000, sep #$30, sec, xce, plp, rts (the game's code behind it is dead)
    (0x9BA5, [0x20, 0xE4, 0xA9, 0x20, 0xF4, 0x9D, 0xA5, 0x92, 0x30, 0x27, 0x2A, 0x30, 0x1E, 0xAD, 0xA3, 0x22],
     [0x08, 0x78, 0x18, 0xFB, 0xC2, 0x30, 0x22, 0x00, 0x40, 0x10,
      0xE2, 0x30, 0x38, 0xFB, 0x28, 0x60], "scene setup $9BA5 -> scene.s (native)"),
    # render once per simulation tick (gate.s, in $9E70's dead rest at $9E80;
    # only its first bytes are checked): the tick's reload counts the ticks,
    # each frame of the flight loop starts after a new one
    (0x9E80, [0x2E, 0x23], GATE, "tick gate (gate.s) in $9E70's dead rest"),
    (0x5135, [0xA9, 0x02, 0x8D, 0x43, 0x06], [0x20] + lohi(gsyms["htick"]) + [0xEA, 0xEA], "tick reload -> htick"),
    (0x3EA3, [0x20, 0xA5, 0x9B], [0x20] + lohi(gsyms["hgate"]), "frame (buffer 2): after a new tick"),
    (0x3EE1, [0x20, 0xA5, 0x9B], [0x20] + lohi(gsyms["hgate"]), "frame (buffer 1): after a new tick"),
    # the landscape objects at 2x (objs.s, bank $11; SPEED-PLAN phase 5): the
    # shape plotter's two calls ($A5FD jmp, $A6B3 jsr $A8EB) go to a stub in
    # $9E70's dead rest: php, sei, clc, xce, rep #$30, jsl $110000, sep #$30,
    # sec, xce, plp; objs.s set DONE ($9F1F): ldx $28E1 / rts (as $A8EB
    # ends), else jmp $A8EB (the 1x shape)
    (0x9F00, [0xB5, 0xBD],
     [0x08, 0x78, 0x18, 0xFB, 0xC2, 0x30, 0x22, 0x00, 0x00, 0x11,
      0xE2, 0x30, 0x38, 0xFB, 0x28, 0xAD, 0x1F, 0x9F, 0xD0, 0x03,
      0x4C, 0xEB, 0xA8, 0xAE, 0xE1, 0x28, 0x60, 0, 0, 0, 0, 0], "object shape stub -> objs.s"),
    # the laser beams at 2x (objs.s brec): $9F2A BON, $9F2B BMODE; $9F30:
    # lda $D20A / and #$80 / sta BMODE / jsr $9F5A / lda BMODE / bmi + /
    # jmp $A825 / +: jmp $A878 (as $A820, which picks the routine by RANDOM);
    # $9F46: lda #0 / sta BMODE / jsr $9F5A / jmp $A825 (the shot that hits);
    # $9F51: bit BON / bmi + / jmp $A424 / +: rts (the routines' pixels);
    # $9F5A: php, sei, clc, xce, rep #$30, jsl $110006, sep #$30, sec, xce,
    # plp, rts
    (0x9F2A, [0xA9, 0x00],
     [0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
      0xAD, 0x0A, 0xD2, 0x29, 0x80, 0x8D, 0x2B, 0x9F, 0x20, 0x5A, 0x9F,
      0xAD, 0x2B, 0x9F, 0x30, 0x03, 0x4C, 0x25, 0xA8, 0x4C, 0x78, 0xA8,
      0xA9, 0x00, 0x8D, 0x2B, 0x9F, 0x20, 0x5A, 0x9F, 0x4C, 0x25, 0xA8,
      0x2C, 0x2A, 0x9F, 0x30, 0x03, 0x4C, 0x24, 0xA4, 0x60,
      0x08, 0x78, 0x18, 0xFB, 0xC2, 0x30, 0x22, 0x06, 0x00, 0x11,
      0xE2, 0x30, 0x38, 0xFB, 0x28, 0x60], "beam stubs -> objs.s brec"),
    (0xA781, [0x20, 0x20, 0xA8], [0x20, 0x30, 0x9F], "turret shot -> beam stub"),
    (0xA7B6, [0x20, 0x25, 0xA8], [0x20, 0x46, 0x9F], "hit shot -> beam stub"),
    (0xA848, [0x20, 0x24, 0xA4], [0x20, 0x51, 0x9F], "beam row pixel -> stub"),
    (0xA890, [0x20, 0x24, 0xA4], [0x20, 0x51, 0x9F], "beam column pixel -> stub"),
    (0xA5FD, [0x4C, 0xEB, 0xA8], [0x4C, 0x00, 0x9F], "turret shape -> stub"),
    (0xA6B3, [0x20, 0xEB, 0xA8], [0x20, 0x00, 0x9F], "ship / explosion shape -> stub"),
    # the far turret's dot and the ship's marker at 2x (objs.s odot): $9F70
    # OCALL: stx OX ($9F2C) / sty OY / sta OKIND / php, sei, clc, xce,
    # rep #$30, jsl $110009, sep #$30, sec, xce, plp / ldx OX / ldy OY /
    # lda ODONE ($9F2F) / rts. $9F92 the dot ($A5C3 jsr $A41C, before the
    # dome; only when no dome follows): lda $51 / cmp #$0D / bcs + / rts /
    # +: lda #0 / jsr OCALL / bne + / jmp $A41C / +: rts. $9FA4 the marker
    # (its four pixels at $A6D7): lda #1 / jsr OCALL / bne + / the four
    # pixels as the game / +: rts
    (0x9F70, [0x00, 0xFD],
     [0x8E, 0x2C, 0x9F, 0x8C, 0x2D, 0x9F, 0x8D, 0x2E, 0x9F,
      0x08, 0x78, 0x18, 0xFB, 0xC2, 0x30, 0x22, 0x09, 0x00, 0x11,
      0xE2, 0x30, 0x38, 0xFB, 0x28,
      0xAE, 0x2C, 0x9F, 0xAC, 0x2D, 0x9F, 0xAD, 0x2F, 0x9F, 0x60,
      0xA5, 0x51, 0xC9, 0x0D, 0xB0, 0x01, 0x60,
      0xA9, 0x00, 0x20, 0x70, 0x9F, 0xD0, 0x03, 0x4C, 0x1C, 0xA4, 0x60,
      0xA9, 0x01, 0x20, 0x70, 0x9F, 0xD0, 0x12,
      0x20, 0x1C, 0xA4, 0xCA, 0x88, 0x20, 0x1C, 0xA4, 0xCA, 0xC8,
      0x20, 0x1C, 0xA4, 0xE8, 0xC8, 0x4C, 0x1C, 0xA4, 0x60], "dot / marker stubs -> objs.s odot"),
    # $9F20 CFULL (objs.s oclr); $9F21-$9F25 were TVALID, TPTR, TWANT (the top area, retired in step 0c-d: free, zeroed).
    # $9F21 is HLATCH since; $9F22-$9F25 (zeroed here) are hook0's shadow of VIDEO_CONTROL / XDL_ADR0..2 (blank ANTIC step 2:
    # H0_VBSV / H0_VBSX, asserted above; installer_hr.s sets its first values)
    (0x9F20, [0xA9, 0x00, 0xE5, 0xB5, 0x9D, 0x2D], [0, 4, 0, 0, 0, 0], "CFULL, HLATCH ($9F21, idle = $04; the HELP stub), the top area"),
    # the frame start's 1x clear in flight (hook0 hwclr, after the flip
    # wait): $9FBE: php, sei, clc, xce, rep #$30, jsl $11000F (objs.s oclr:
    # clears the bytes drawn, or asks for the game's clear), sep #$30, sec,
    # xce, plp / lda CFULL ($9F20) / bne + / rts / +: jmp $AAB0
    (0x9FBE, [0x00, 0x06],
     [0x08, 0x78, 0x18, 0xFB, 0xC2, 0x30, 0x22, 0x0F, 0x00, 0x11,
      0xE2, 0x30, 0x38, 0xFB, 0x28, 0xAD, 0x20, 0x9F, 0xD0, 0x01, 0x60,
      0x4C, 0xB0, 0xAA], "frame start clear -> objs.s oclr"),
    # the objects the game hides (base below its horizon at that moment: with nothing in front the floor $6B = landscape line
    # 88, under the dashboard) but the private horizon PHZ (floor $5A = line 162, the window triangles) shows: the compare of
    # the visibility test ($A5B4 turret: cmp $260E,x before bcs $A5BD; $A6A2 ship: cmp $260E,y before bcc $A6B6) becomes a
    # jsr to $9FD6 (turret) / $9FE0 (ship), in the dead rest of $9E70. Visible: cmp / rts (carry set). Hidden: kind -> OKIND
    # ($9F2E, 0 turret / 1 ship), A X Y kept, objs.s ohid ($110012) draws the 2x object / dot into the overlay only when
    # the base is above PHZ (no game state touched: no lock, no shooting setup, no 1x pixels), clc / rts (the cmp's carry).
    # $9FD6: cmp $260E,x / bcs R / pha / lda #0 / beq C; $9FE0: cmp $260E,y / bcs R / pha / lda #1;
    # C: sta $9F2E / phx / phy / php, sei, clc, xce, rep #$30, jsl $110012, sep #$30, sec, xce, plp / ply / plx / pla /
    # clc; R: rts
    (0x9FD6, [0xB2, 0x4A],
     [0xDD, 0x0E, 0x26, 0xB0, 0x25, 0x48, 0xA9, 0x00, 0xF0, 0x08,
      0xD9, 0x0E, 0x26, 0xB0, 0x1B, 0x48, 0xA9, 0x01,
      0x8D, 0x2E, 0x9F, 0xDA, 0x5A,
      0x08, 0x78, 0x18, 0xFB, 0xC2, 0x30, 0x22, 0x12, 0x00, 0x11,
      0xE2, 0x30, 0x38, 0xFB, 0x28, 0x7A, 0xFA, 0x68, 0x18, 0x60], "hidden turret / ship base test stubs -> objs.s ohid"),
    (0xA5B4, [0xDD, 0x0E, 0x26], [0x20, 0xD6, 0x9F], "turret base test -> stub"),
    (0xA69F, [0xD9, 0x0E, 0x26], [0x20, 0xE0, 0x9F], "ship base test -> stub"),
    (0xA5C3, [0x20, 0x1C, 0xA4], [0x20, 0x92, 0x9F], "turret dot -> stub"),
    (0xA6D7, [0x20, 0x1C, 0xA4, 0xCA, 0x88, 0x20], [0x20, 0xA4, 0x9F, 0x4C, 0xE9, 0xA6], "ship marker -> stub"),
    (0x685E, [0xA0, 0x00, 0xB9, 0x33, 0x0C, 0x99, 0x32, 0x0C, 0xB9, 0x33, 0x0D, 0x99, 0x32, 0x0D, 0xB9, 0x33],
     [0x08, 0x78, 0x18, 0xFB, 0xC2, 0x30, 0x22, 0x06, 0x00, 0x05,
      0xE2, 0x30, 0x38, 0xFB, 0x28, 0x60], "stars scroll -> pilot.s (dots)"),
    # the door camera (pilot.s): three trampolines in the remains of the
    # game's 1x pilot routine ($79FB-$7A88, dead since the trampoline at
    # $79EB returns before it; only the first bytes are checked):
    # $79FB: each pass of the knocking loop ($775A jsr $7768) -> door
    (0x79FB, [0xC2, 0xE5],
     [0x08, 0x78, 0x18, 0xFB, 0xC2, 0x30, 0x22, 0x09, 0x00, 0x05,
      0xE2, 0x30, 0x38, 0xFB, 0x28, 0x4C, 0x68, 0x77], "knocking loop -> pilot.s door"),
    # $7A0D: each knock (the sound at $77AF, Y kept for its loop) -> dknock
    (0x7A0D, [0x85, 0x55],
     [0x98, 0x48, 0x08, 0x78, 0x18, 0xFB, 0xC2, 0x30, 0x22, 0x0C, 0x00, 0x05,
      0xE2, 0x30, 0x38, 0xFB, 0x28, 0x68, 0xA8, 0xA2, 0x1B, 0x4C, 0x0E, 0x58], "knock -> pilot.s dknock"),
    # $7A25: the door opens ($772A jsr $77DA) -> dshut
    (0x7A25, [0x85, 0x52],
     [0x08, 0x78, 0x18, 0xFB, 0xC2, 0x30, 0x22, 0x0F, 0x00, 0x05,
      0xE2, 0x30, 0x38, 0xFB, 0x28, 0x4C, 0xDA, 0x77], "door opens -> pilot.s dshut"),
    # $7A37: each frame of the wait between knocks ($77B4 jsr $3CC3; X is
    # its counter, Y the burst's) -> dwait
    (0x7A37, [0x7A, 0x7D],
     [0x98, 0x48, 0x8A, 0x48, 0x08, 0x78, 0x18, 0xFB, 0xC2, 0x30, 0x22, 0x12, 0x00, 0x05,
      0xE2, 0x30, 0x38, 0xFB, 0x28, 0x68, 0xAA, 0x68, 0xA8, 0x4C, 0xC3, 0x3C], "knock wait -> pilot.s dwait"),
    # the door camera's endings (pilot.s): $7A51 replaces the jsr $788A (the
    # pilot lost) both when the knocking gave up ($7783, Y = $7B, bit 7 set) and
    # when the systems came on with the pilot outside ($766F, Y = his phase 3 / 4):
    # pilot.s dlost tells them by Y (ddie / dthrow), then $788A. $7A63 replaces the
    # jsr $78CE (ALIEN KILLED) when the systems came on with the approaching alien
    # outside ($7679, Y = its phase): pilot.s dthrow (the throw on the walk), then $78CE
    (0x7A51, [0x29, 0x03],
     [0x08, 0x78, 0x18, 0xFB, 0xC2, 0x30, 0x22, 0x15, 0x00, 0x05,
      0xE2, 0x30, 0x38, 0xFB, 0x28, 0x4C, 0x8A, 0x78], "pilot lost / thrown -> pilot.s dlost (ddie / dthrow)"),
    (0x7A63, [0x65, 0x51],
     [0x08, 0x78, 0x18, 0xFB, 0xC2, 0x30, 0x22, 0x18, 0x00, 0x05,
      0xE2, 0x30, 0x38, 0xFB, 0x28, 0x4C, 0xCE, 0x78], "systems on, alien outside -> pilot.s dthrow"),
    # the alien's break (22 VBIs of glass noise) and kill (15 + 60 VBIs) ending: each wait (jsr $3CC3) calls
    # this stub first, pilot.s ahook draws that VBI's frame. The stub (in the old pilot routine's dead tail
    # $7A75-$7A88, 20 bytes) keeps X (the kill's second loop counts with it); ahook tells the caller by the
    # jsr's return address on the stack ($7FB6 break, $78FB / $7908 the kill's two loops).
    # php, sei, clc, xce, rep #$30, phx, jsl $05001B, plx, sep #$30, sec, xce, plp, jmp $3CC3
    (0x7A75, [0xC6, 0x4E],
     [0x08, 0x78, 0x18, 0xFB, 0xC2, 0x30, 0xDA, 0x22, 0x1B, 0x00, 0x05, 0xFA,
      0xE2, 0x30, 0x38, 0xFB, 0x28, 0x4C, 0xC3, 0x3C], "alien break / kill per VBI -> pilot.s ahook"),
    (0x7FB4, [0x20, 0xC3, 0x3C], [0x20, 0x75, 0x7A], "alien break noise: jsr $7A75 (ahook)"),
    (0x78F9, [0x20, 0xC3, 0x3C], [0x20, 0x75, 0x7A], "alien kill, first loop: jsr $7A75 (ahook)"),
    (0x7906, [0x20, 0xC3, 0x3C], [0x20, 0x75, 0x7A], "alien kill, second loop: jsr $7A75 (ahook)"),
    (0x7783, [0x20, 0x8A, 0x78], [0x20, 0x51, 0x7A], "knocking gave up: jsr $7A51"),
    (0x766F, [0x20, 0x8A, 0x78], [0x20, 0x51, 0x7A], "systems on, pilot outside: jsr $7A51"),
    (0x7679, [0x20, 0xCE, 0x78], [0x20, 0x63, 0x7A], "systems on, alien outside: jsr $7A63"),
    # the saucer (player 3, $4293 from the VBI): its store into the view rows
    # ($437C sta $0F1E,x) is dropped, saucer.s draws it in the overlay (the
    # LR scope copy, $438B sta $0F71,x, stays)
    (0x437C, [0x9D, 0x1E, 0x0F], [0xEA, 0xEA, 0xEA], "saucer P3 view rows -> saucer.s (2x)"),
    (0x775A, [0x20, 0x68, 0x77], [0x20, 0xFB, 0x79], "knocking loop: jsr $79FB"),
    (0x77B4, [0x20, 0xC3, 0x3C], [0x20, 0x37, 0x7A], "knock wait: jsr $7A37"),
    (0x77AF, [0x20, 0x0E, 0x58], [0x20, 0x0D, 0x7A], "knock sound: jsr $7A0D"),
    (0x772A, [0x20, 0xDA, 0x77], [0x20, 0x25, 0x7A], "door opens: jsr $7A25"),
    # COLBK black: the launch VBI's top rows (now the whole picture), the flight VBI's write -> HITCLR (hires.s hr_flvbi, which
    # also sets the flight's DMACTL $20 / GRACTL 0, B4: no P/M DMA, the torpedo / gunsight are overlay BCBs); the DLIs' COLBK / player colour patches retired with
    # the DLIs (blank ANTIC: they never run)
    (0x52EA, [0xAD, 0xC8, 0x02], [0xA9, 0x00, 0xEA], "launch VBI COLBK (top rows): lda #bk"),
    (0x4FF0, [0xA5, 0xD4, 0x8D, 0x1A, 0xD0], jml("hr_flvbi") + [0xEA], "flight VBI: COLBK write -> HITCLR + DMACTL $20 / GRACTL 0 (no P/M)"),
    # the game's display start ($5D02: NMIEN, DMACTL, GRACTL, COLOR4 = $06) also wrote COLBK $06 itself, in the vertical
    # blank after its VBI: the first frame showed a grey band over the top (to the L40 DLI) and the sides. The shadow
    # $02C8 keeps its $06 (the VBIs copy it where the game shows it: $53C5); only the direct hardware write goes
    (0x5D1E, [0x8D, 0x1A, 0xD0], [0xEA, 0xEA, 0xEA], "display start COLBK $06 write: nop"),
    # story (2026-11-23, the mothership is a space station): the status routine ($47CE) copies a message from $480A + the
    # offset byte $4913,y (index < $15) into G_STAT $32B7 up to the char with bit 7 set or 14 chars; no length table, no
    # centring (G_STAT is left-aligned, code 0 padding; panel.s hmsg centres by content). Index 13 (offset $AC, $48B6) is
    # "NO " + the bytes of index 18 (offset $AF, $48B9) "MOTHER SHIP!" (shown truncated to 14: "NO MOTHER SHIP"). "STATION!"
    # (internal codes, '!' | $80) at $48B9 makes index 13 "NO STATION!" (the B key with no ship: $4929) and index 18
    # "STATION!" (the arrival: timer $2849 -> $7917); the offset table is unchanged, $48C1-$48C4 ("HIP!") are dead bytes
    (0x48B9, [0x2D, 0x2F, 0x34, 0x28, 0x25, 0x32, 0x00, 0x33, 0x28, 0x29, 0x30, 0x81],
     [0x33, 0x34, 0x21, 0x34, 0x29, 0x2F, 0x2E, 0x81], "messages 13 / 18: NO STATION! / STATION!"),
    # the B key's request for index 13 ($4931 ldy #$CD) has bit 7 set: G_STAT is not cleared first ($47A4). The old 14-char
    # text overwrote all 14 cells; the 11-char "NO STATION!" would leave a previous long message's last 3 chars behind (and
    # move the strip's centring, hmsg n = last non-blank + 1). $4D: the same message, sound (bit 6) and colour (bit 5), cleared
    # first (the $7816 request, $6D, already clears); `bne $4944` still taken
    (0x4931, [0xA0, 0xCD], [0xA0, 0x4D], "B key, no ship: NO STATION! clears G_STAT first"),
]
# DF1, the deferred flip (make DFLIP=1, the Makefile passes DFLIP in the environment): hook0's vbi ($0480) jumps to a trampoline
# in $9E70's dead rest ($9F6A-$9F6F, 6 free bytes between the beam and the dot stubs): jml hires.s dfvbi (the release of the
# deferred flip, before hook0 body's commit; it jumps on to body). hires.s reads gate.s's htc / hlast / hgon by fixed addresses.
if os.environ.get("DFLIP") == "1":
    assert (gsyms["htc"], gsyms["hlast"], gsyms["hgon"]) == (0x9EBA, 0x9EBB, 0x9EBC), "hires.s G_HTC / G_HLAST / G_HGON"
    assert syms["H0_VBI"] == 0x0480
    # (R1) dfvbi is in hires.s RSEG, bank $4B $0000-$3FFF (hires.cfg RS; RS_BANK in hires.s), not bank 1
    assert hsyms["dfvbi"] < 0x4000, "hires.s dfvbi: in RSEG"
    PATCHES.append((0x9F6A, [0xB0, 0x4C], [0x5C] + lohi(hsyms["dfvbi"]) + [0x4B],
                    "DF1 / R1: VBI trampoline -> hires.s dfvbi (deferred flip, RSEG bank $4B)"))
VECTORS = [(0x0259, lohi(syms["H0_NMI_NATIVE"]) + [0], "native NMI -> nmi_native"),
           (0x05FE, [0], "MEMAC copy = off"),
           (0x05FF, [0], "hdraw = 0")]


def main():
    # hr_patch: a table of all sites (address, check count, write count, the
    # original bytes to check, the new bytes; the vectors are written
    # unchecked) and one loop over it: pass 1 checks every site, pass 2
    # writes. Carry set = a site differs: nothing patched. Run from bank 1
    # (installer_hr.s at $019000, linked at $9000: its own labels are reached
    # as $010000 + label), DBR = 0, emulation mode in and out.
    entries = [(a, o, n, c) for a, o, n, c in PATCHES] + [(a, [], d, c) for a, d, c in VECTORS]
    out = ["; generated by mkpatch.py - do not edit",
           f"HR_BLANKDL = ${BLANKDL:04X}            ; blank ANTIC: the JVB-only display list (installer_hr.s)",
           ".macro hr_patch",
           "        .local tbl, cnt, ncnt, res, chk, cl, cs, wr, wsk, wl, wn, done, fin",
           "        clc",
           "        xce",
           "        rep #$10",
           "        .i16",
           "        ldx #0                  ; pass 1: every site as expected?",
           "chk:    jsr cnts",
           "        beq wr                  ; (end of the table)",
           "        lda f:$010000 + cnt",
           "        beq cs",
           "cl:     lda f:$010000 + tbl,x",
           "        cmp a:0,y",
           "        bne bad",
           "        inx",
           "        iny",
           "        lda f:$010000 + cnt",
           "        dec a",
           "        sta f:$010000 + cnt",
           "        bne cl",
           "cs:     jsr skipn               ; (the new bytes)",
           "        bra chk",
           "wr:     ldx #0                  ; pass 2: write",
           "wsk:    jsr cnts",
           "        beq ok",
           "        jsr skipc               ; (the check bytes)",
           "        lda f:$010000 + ncnt",
           "        beq wn",
           "wl:     lda f:$010000 + tbl,x",
           "        sta a:0,y",
           "        inx",
           "        iny",
           "        lda f:$010000 + ncnt",
           "        dec a",
           "        sta f:$010000 + ncnt",
           "        bne wl",
           "wn:     bra wsk",
           "ok:     lda #0",
           "        bra fin",
           "bad:    lda #1",
           "fin:    sep #$10",
           "        .i8",
           "        sec",
           "        xce",
           "        lsr a                   ; carry = a site differs",
           "        jmp done",
           "        .i16",
           "; X = entry: Y = its address (Z: end), cnt / ncnt = its counts, X past",
           "; the header (A8)",
           "cnts:   rep #$20",
           "        .a16",
           "        lda f:$010000 + tbl,x",
           "        tay",
           "        beq :+",
           "        lda f:$010000 + tbl + 2,x",
           "        sep #$20",
           "        .a8",
           "        sta f:$010000 + cnt",
           "        xba",
           "        sta f:$010000 + ncnt",
           "        inx",
           "        inx",
           "        inx",
           "        inx",
           "        rep #$02                ; (Z clear: an entry)",
           "        rts",
           "        .a16",
           ":       sep #$20",
           "        .a8",
           "        rts",
           "skipn:  lda f:$010000 + ncnt     ; X += ncnt",
           "        bra :+",
           "skipc:  lda f:$010000 + cnt      ; X += cnt",
           ":       rep #$21",
           "        .a16",
           "        and #$00FF",
           "        sta f:$010000 + res",
           "        txa",
           "        adc f:$010000 + res",
           "        tax",
           "        sep #$20",
           "        .a8",
           "        rts",
           "cnt:    .byte 0",
           "ncnt:   .byte 0",
           "res:    .word 0",
           "tbl:"]
    for addr, orig, new, c in entries:
        assert len(orig) < 256 and len(new) < 256
        out.append(f"        ; ${addr:04X}: {c}")
        out.append(f"        .word ${addr:04X}")
        out.append(f"        .byte {len(orig)}, {len(new)}")
        for blk in (orig, new):
            for i in range(0, len(blk), 16):
                out.append("        .byte " + ", ".join(f"${b:02X}" for b in blk[i:i + 16]))
    out += ["        .word 0", "done:", ".endmacro"]
    open(os.path.join(HERE, "build", "hrpatch.inc"), "w").write("\n".join(out) + "\n")
    json.dump({"patches": PATCHES, "vectors": VECTORS},
              open(os.path.join(HERE, "build", "hrpatch.json"), "w"), indent=1)


if __name__ == "__main__":
    main()
