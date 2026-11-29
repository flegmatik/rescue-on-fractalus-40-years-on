; scene.s - the game's scene setup $9BA5 (the frame's terrain decode: prelude $A9E4, sin / cos $98F1, the four
; products $9DF4 / $99E8, the 45-point grid walk $9BAB..$9D98 and the post-pass $9D99) in native code, bank $10
; ($104000; SPEED-PLAN 1.3, analysis/speed/C1-notes.md). mkpatch.py puts a 16-byte native call at $9BA5 (php, sei,
; clc, xce, rep #$30, jsl $104000, sep #$30, sec, xce, plp, rts); the game's code behind it is left in place, dead.
;
; Bit-exact: every byte of bank 0 the game's routine writes is written with the same final value, the scratch bytes
; included ($75-$78, $80/$81, $A8-$AD, $B4-$B6, $280D-$280F, $2813-$2818, $28DB), so the RAM after the call equals the
; original's except the stack below S (analysis/speed/scenechk.py: c816, recorded calls and random states). Every
; byte is stored once with its final value (8-bit stores; no transient values in the arrays, which other code may
; read), except where the game itself rewrites (the post-pass). A, X, Y and the flags at the return are dead (the
; callers $3EA3 / $3EE1 go on with ldx #).
;
; How (cycles: c816 on the flight snapshot, game 12,833):
; - prelude: the game's instructions (8-bit where its carries matter), the shifts in 16-bit;
; - sin / cos: acc = (8 - f) T(a) + f T(a + 1) = T8[a] + FD[f][a] (mkscene.py tables from the game's sine table);
; - products: (m * |v|) >> 8 by quarter squares (two 8x8 per product), the scratch it leaves computed as the game's
;   shift-add would ($AC = low 7 bits << 1 | the carry chained in from the third call);
; - grid: unrolled per heading quadrant (mkscene.py), running 16-bit x / z, cell index by step tables, E = cell * 16 + K;
; - post-pass unrolled (mkscene.py).
; Idea of the unrolled grid / post-pass and table interpolation: Rescue-on-Fractalus-Optimization (nosty / Solo /
; ilmenit, v14 scene_grid / scene_pre / scene_post2); this is an independent 65C816 implementation.
;
; In: A16 X16, D = 0, DBR = 0 (the trampoline). Uses the game's zero page only where the routine writes it.

        .p816
        .smart -

B10     = $100000               ; bank $10: this code, its tables and variables (long addressing: f:B10+label)

; zero-page temporaries (all bytes the game's routine writes itself; their final values are set at the end)
XR      = $80                   ; grid: running x (16-bit)
ZR      = $B5                   ; grid: running z
VS      = $A8                   ; grid: A + B
VD      = $AA                   ; grid: A - B
VK      = $AC                   ; grid: K = -(($8B + 15) >> 4) - $8C * 16 (E = cell * 16 + K)
ANG     = $80                   ; sin / cos: the angle a (16-bit, high byte 0)
F512    = $B5                   ; sin / cos: f * 512 (the FD row)
SL      = $A8                   ; sin / cos: T8 low / mid
SH      = $AA                   ; sin / cos: T8 high (+ the sign of FD)
MM      = $80                   ; products: the multiplier m (16-bit, high byte 0)
MU      = $B5                   ; products: |v|
MT      = $A8                   ; products: an 8-bit factor (16-bit, high byte 0)
MPL     = $AA                   ; products: m * low byte of |v|
MPH     = $AC                   ; products: m * high byte of |v|

        .segment "SCENE"
        jmp scene               ; $104000

; bank $10 variables (long addressing)
v_r1:   .word 0                 ; r1 (signed)
v_r3:   .word 0                 ; r3 (signed)
v_p3:   .word 0                 ; low byte of m * |B| (third product), for the carry chained into the fourth
v_save: .res 6                  ; $A8-$AD (their final values) while the grid uses them
v_ang2: .word 0                 ; a + $40
v_r4:   .word 0                 ; r4 (signed)
v_ox:   .word 0                 ; the origin's x
v_oz:   .word 0                 ; the origin's z

; A16 = MM * MT (both 0..255; A = MT on entry): quarter squares, a * b = Q(a + b) - Q(|a - b|). A16 X16.
.macro  mul8
        .local pos
        clc
        adc MM
        asl a
        tax                     ; 2 (m + t)
        lda MM
        sec
        sbc MT
        bcs pos
        eor #$FFFF
        inc a
pos:    asl a
        tay                     ; 2 |m - t|
        lda f:B10+qsq,x
        tyx
        sec
        sbc f:B10+qsq,x
.endmacro

; (m * |v|) for MM = m (0..255), MU = |v| (0..$8000): A16 = (m * |v|) >> 8, MPL = m * low byte (its low byte = the
; product's low byte). A16 X16.
.macro  mul
        lda MU
        and #$00FF
        sta MT
        mul8
        sta MPL
        lda MU+1
        and #$00FF
        sta MT
        mul8
        sta MPH
        lda MPL
        xba
        and #$00FF
        clc
        adc MPH                 ; (no carry: m * |v| < $800000)
.endmacro

scene:  .a16
        .i16
; --- prelude ($A9E4)
        lda $2887               ; $87 / $88 = ($2888:$2887) >> 4
        lsr a
        lsr a
        lsr a
        lsr a
        sta $87
        lda $2889               ; $89 / $8A = ($288A:$2889) >> 4
        lsr a
        lsr a
        lsr a
        lsr a
        sta $89
        sep #$30
        .a8
        .i8
        lda $33                 ; the game's instructions: their carry goes into $92
        sta $8B
        lda $34
        cmp #$40
        bcc @low
        lda #$FF
        sta $8C
        bra @q
@low:   asl $8B
        rol a
        rol $8B
        rol a
        sta $8C
@q:     lda $2886
        rol a
        rol a
        sta $92
        lda $88                 ; (the grid's $B4 = ($88 & $0F) | the old $B5, before $B5 is used)
        and #$0F
        ora $B5
        sta $B4

; --- sin / cos ($98F1): a = ($2886:$2885) >> 6, f = ($2885 >> 3) & 7; acc(a) = T8[a] + FD[f][a] (24-bit)
        rep #$30
        .a16
        .i16
        lda $2885
        asl a
        asl a
        xba
        and #$00FF
        sta ANG
        lda $2885
        lsr a
        lsr a
        lsr a
        and #$0007
        sep #$20
        .a8
        sta $280D               ; f
        stz $280F               ; (the game's loop shifts it out)
        rep #$20
        .a16
        xba
        asl a
        sta F512                ; f * 512
        lda ANG                 ; sin: acc(a) -> $2809 / $280A (bytes 1, 2)
        asl a
        tax
        lda f:B10+t8w,x
        sta SL
        lda f:B10+t8hw,x
        sta SH
        txa
        ora F512
        tax
        lda f:B10+fdw,x
        bpl :+
        dec SH                  ; FD < 0: high byte - 1
:       clc
        adc SL
        sta SL
        lda SH
        adc #0
        sep #$20
        .a8
        sta $280A
        lda SL+1
        sta $2809
        rep #$20
        .a16
        lda ANG                 ; cos: a + $40
        clc
        adc #$40
        and #$00FF
        sta f:B10+v_ang2
        inc a                   ; T8[a + $41] -> $2816-$2818
        and #$00FF
        asl a
        tax
        lda f:B10+t8w,x
        sta $2816
        lda f:B10+t8hw,x
        sep #$20
        .a8
        sta $2818
        rep #$20
        .a16
        lda f:B10+v_ang2            ; T8[a + $40] -> $2813-$2815, acc -> $76-$78, $280B / $280C
        asl a
        tax
        lda f:B10+t8w,x
        sta $2813
        sta SL
        lda f:B10+t8hw,x
        sta SH
        sep #$20
        .a8
        sta $2815
        rep #$20
        .a16
        txa
        ora F512
        tax
        lda f:B10+fdw,x
        bpl :+
        dec SH
:       clc
        adc SL
        sta $76                 ; acc bytes 0, 1 ($76 / $77)
        lda SH
        adc #0
        sep #$20
        .a8
        sta $78                 ; acc byte 2
        sta $280C
        lda $77
        sta $280B
        lda f:B10+v_ang2
        sta $75                 ; $75 = a + $40 (the game's inc / dec / adc #$40 leave it there)
        lsr a                   ; $280E = (a + $40) >> 6
        lsr a
        lsr a
        lsr a
        lsr a
        lsr a
        sta $280E

; --- prelude, the part after the sin / cos ($AA33)
        lda $2809
        sta $A0
        lda $280A
        sta $A1
        lda $280B
        sta $A2
        lda $280C
        sta $A3
        rep #$20
        .a16
        lda $28                 ; $A6 = 6 - (($29:$28) >> 6)
        asl a
        asl a
        xba
        sep #$20
        .a8
        eor #$FF
        sec
        adc #$06
        sta $A6
        lda $24                 ; $A4 / $A5 = ($24:$23) >> 1 (arithmetic)
        cmp #$80
        ror a
        sta $A4
        lda $23
        ror a
        sta $A5
        lda $24
        clc
        adc #$04
        bpl :+
        lda #$00
        bra @s22
:       cmp #$09
        bcc @s22
        lda #$08
@s22:   sta $2822

; --- the four products ($9DF4): r(m, v) = (m * |v|) >> 8, negated for v < 0
        rep #$30
        .a16
        .i16
        lda $89                 ; r1 = r($89, A)
        and #$00FF
        sta MM
        lda $A0
        bpl :+
        eor #$FFFF
        inc a
:       sta MU
        mul
        bit $A0
        bpl :+
        eor #$FFFF
        inc a
:       sta f:B10+v_r1
        lda $A2                 ; r3 = r($89, B)
        bpl :+
        eor #$FFFF
        inc a
:       sta MU
        mul
        bit $A2
        bpl :+
        eor #$FFFF
        inc a
:       sta f:B10+v_r3
        lda MPL
        sta f:B10+v_p3
        lda $87                 ; r2 = r($87, B) (MU = |B| still)
        and #$00FF
        sta MM
        mul
        bit $A2
        bpl :+
        eor #$FFFF
        inc a
:       eor #$FFFF              ; the origin's x = r1 - r2
        sec
        adc f:B10+v_r1
        sta f:B10+v_ox
        lda $A0                 ; r4 = r($87, A)
        bpl :+
        eor #$FFFF
        inc a
:       sta MU
        mul
        bit $A0
        bpl :+
        eor #$FFFF
        inc a
:       sta f:B10+v_r4
        clc                     ; the origin's z = -(r3 + r4)
        adc f:B10+v_r3
        eor #$FFFF
        inc a
        sta f:B10+v_oz
        sep #$20
        .a8
        ; $AC = ((P4 & $7F) << 1) | c, c = the carry the game's fourth call rotated in: 0 for A < 0, else the third
        ; call's carry out: for B < 0 (r3 = 0), else bit 7 of P3's low byte
        lda $A1
        bmi @c0
        lda $A3
        bpl @cb
        lda f:B10+v_r3
        ora f:B10+v_r3+1
        cmp #1                  ; carry = (r3 != 0)
        lda #0
        rol a
        eor #1
        bra @cs
@cb:    lda f:B10+v_p3
        asl a
        lda #0
        rol a
        bra @cs
@c0:    lda #0
@cs:    lsr a                   ; c -> carry
        lda MPL                 ; P4's low byte (the last mul)
        rol a
        sta $AC
        lda $A1                 ; $AD = the high byte of A
        sta $AD
        rep #$20
        .a16
        lda MU                  ; $AA / $AB = |A|
        sta $AA
        lda f:B10+v_r4              ; $A8 / $A9 = r4
        sta $A8
        sep #$20
        .a8
        lda f:B10+v_ox              ; the origin into the game's arrays (point -1)
        sta $22A3
        lda f:B10+v_ox+1
        sta $22D1
        lda f:B10+v_oz
        sta $22FF
        lda f:B10+v_oz+1
        sta $232D

; --- grid setup
        sep #$30
        .a8
        .i8
        lda $8A                 ; X = the first cell index: (($8A & $0F) << 4) | ($88 & $0F) ($B6 as a temporary,
        asl a                   ; before ZR is set)
        asl a
        asl a
        asl a
        sta $B6
        lda $88
        and #$0F
        ora $B6
        tax
        rep #$20
        .a16
        lda $A8                 ; the final $A8-$AD aside while the grid uses them
        sta f:B10+v_save
        lda $AA
        sta f:B10+v_save+2
        lda $AC
        sta f:B10+v_save+4
        lda f:B10+v_ox              ; XR / ZR = the origin
        sta XR
        lda f:B10+v_oz
        sta ZR
        lda $A0                 ; S = A + B, D = A - B
        clc
        adc $A2
        sta VS
        lda $A0
        sec
        sbc $A2
        sta VD
        lda $8B                 ; K = -(($8B + 15) >> 4) - $8C * 16 (16-bit)
        and #$00FF
        clc
        adc #15
        lsr a
        lsr a
        lsr a
        lsr a
        eor #$FFFF
        inc a
        sta VK
        lda $8C
        and #$00FF
        asl a
        asl a
        asl a
        asl a
        eor #$FFFF
        sec
        adc VK
        sta VK
        sep #$20
        .a8
        bit $92                 ; the heading quadrant (the game's $9BAB): bits 7, 6 (the bodies start in A8)
        bmi @q1x
        bvs @q01
        jmp grid_q00
@q01:   jmp grid_q01
@q1x:   bvs @q11
        jmp grid_q10
@q11:   jmp grid_q11

gdone:  .a16
        .i8
        sep #$20
        .a8
        txa                     ; $B6 = the last point's row
        and #$F0
        sta $B6
        lda $235B+44            ; $B5: point 44's E low, or the low byte of -x when its class test negated x
        ldy $24B4+44
        bmi @b5
        ldy XR+1
        bpl @b5
        lda #0
        sec
        sbc XR
@b5:    sta $B5
        rep #$20
        .a16
        lda f:B10+v_save        ; the final scratch back
        sta $A8
        lda f:B10+v_save+2
        sta $AA
        lda f:B10+v_save+4
        sta $AC
        sep #$20
        .a8
        lda #$77                ; $80 / $81 = the command table's address (the game's pointer)
        bit $92
        bmi @p1
        bvc @ps
        lda #$A4
        bra @ps
@p1:    lda #$4A
        bvc @ps
        lda #$1D
@ps:    sta $80
        lda #$B3
        sta $81
        jsr postpass
        rtl

        .include "build/scene.inc"
