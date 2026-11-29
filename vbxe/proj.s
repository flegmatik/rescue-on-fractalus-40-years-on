; proj.s - the game's per-point projection $9E70 in native code (bank $10,
; $100000; SPEED-PLAN 1.1). mkpatch.py puts a 16-byte native call at $9E70
; (php, sei, clc, xce, rep #$30, jsl $100000, sep #$30, sec, xce, plp, rts).
;
; $9E70 (from $A125 / $A153, X = the point): $24B4,x |= $10; two
; projections of the point, each |N| / D with D = $232E:$2300,x:
;   N = $22D2:$22A4,x -> $242D:$2400,x;  N = $2388:$235B,x -> $2487:$245A,x
; D is doubled (Y times, at most 7) until it is above |N|; 8 doublings:
; saturated ($40 / $C0 : $00). Else q = $9AC0's 8-bit quotient (both
; normalised until D has bit 14, then 8 restoring steps: q = |N| * 256 / D
; for |N| < D), V = q << Y, R = (V + V / 2) / 4, out = $0080 + R (N >= 0)
; or $0080 - R; for Y = 0: out = $80 | t or $80 - t, t = (q + q / 2 + 1) / 4.
; Then the second result gets a signed byte added from $270E (by the first
; result: $270E[$2400 / 8] when $242D = 0, $270E when negative, $272D when
; above).
;
; The results are the original's, bit for bit (analysis/projchk.py runs
; both in c816.py and compares all of bank 0 except the routine's scratch
; bytes). Fast path while the doubled D is below $8000: the doubling in a
; register, then the 8 steps without $9AC0's tests for bit 15 / bit 14 (they
; cannot fire: D < $8000 after normalising and the remainder stays below
; it). Doubled D >= $8000 (where $9AC0's 16-bit truncation matters): its
; steps as they are. The scratch bytes $AE/$AF, $B0/$B1 (the quotient in
; $B0), $9F are left differently from the original ($B2 and $B5 are not
; written): nothing reads them after $9E70 (callers $A125 / $A153 go on to
; $A38C, which loads its own; see SPEED-PLAN 1.1).
; In: A16 X16, X = the point (high byte 0), DBR = 0, D = 0. X kept.

        .p816
        .smart -

B10     = $100000               ; bank $10 (long addressing of the PROJT tables)

        .segment "PROJ"
.ifdef DFLIP
        .include "build/hrsyms.inc"     ; HR_DFQ / HR_DFPP: hires.s's deferred flip queue (DF1 / R1)
        jmp proj                ; $100000: hires.s dfend arms it (operand $0003) while its queue is not empty
        jmp dfproj              ; $100003
; DF1: the last frame's blitter starts pumped (hires.s dfpp, no wait) while its queue is not empty: the projection stage
; starts right after the decode, before the first hr_seg call. Empty: the jmp above disarmed (no cost per point then).
; A16 X16 (X = the point, kept; A is not an input), DBR = 0.
        .a16
        .i16
dfproj: sep #$20
        .a8
        lda f:HR_DFQ
        rep #$20
        .a16
        bne :+
        lda #proj               ; (the queue is empty: straight to proj from the next call on)
        sta f:$100001
        bra proj
:       jsl HR_DFPP
        bra proj
.else
        jmp proj                ; $100000
.endif

; one projection: N from NLO/NHI, the result to OLO/OHI; then to DONE
.macro half NLO, NHI, OLO, OHI, DONE
        .local nneg, nok, dbl, dd, div, satn, nl, nn, slow, snl, snn, steps, z0, z0n, pneg, post
        .a16
        .i16
        sep #$20
        .a8
        lda $232E,x             ; D
        xba
        lda $2300,x
        rep #$20
        .a16
        sta $AE
        sep #$20
        .a8
        lda NHI,x               ; |N|
        bmi nneg
        xba
        lda NLO,x
        rep #$20
        .a16
        bra nok
nneg:   xba
        lda NLO,x
        rep #$20
        .a16
        eor #$FFFF
        inc a
nok:    sta $B0
        lda $AE                 ; D doubled until above |N|
        ldy #0
dbl:    cmp $B0
        beq dd
        bcs div
dd:     asl a
        iny
        cpy #8
        bne dbl
        sep #$20                ; saturated
        .a8
        lda #0
        sta OLO,x
        lda NHI,x
        bmi satn
        lda #$40
        sta OHI,x
        jmp DONE
satn:   lda #$C0
        sta OHI,x
        jmp DONE
        .a16
div:    cmp #$8000
        bcs slow
        bit #$4000              ; normalise until D has bit 14
        bne nn
nl:     asl $B0
        asl a
        bit #$4000
        beq nl
nn:     sta $AE
        lda $B0                 ; R = |N| (below D: no overflow)
.repeat 8
        asl a
        cmp $AE
        bcc :+
        sbc $AE
:       rol $B0                 ; the quotient into $B0's low byte
.endrep
        jmp steps
slow:   bit #$4000              ; doubled D >= $8000: $9AC0 exactly
        bne snn
snl:    asl $B0
        asl a
        bit #$4000
        beq snl
snn:    sta $AE
        lda $B0
.repeat 8
        asl a
        bmi :+
        bit #$4000
        beq :++
:       cmp $AE
        bcc :+
        sbc $AE
:       rol $B0
.endrep
steps:  dey
        bmi z0
        lda $B0                 ; V = q << Y
        and #$00FF
:       asl a
        dey
        bpl :-
        pha
        lsr a
        clc
        adc 1,s                 ; V + V / 2
        lsr a
        lsr a                   ; R
        ply
        tay
        sep #$20
        .a8
        lda NHI,x
        rep #$20
        .a16
        bmi pneg
        tya
        clc
        adc #$0080
        bra post
pneg:   tya
        eor #$FFFF
        clc
        adc #$0081              ; $0080 - R
post:   sep #$20
        .a8
        sta OLO,x
        xba
        sta OHI,x
        jmp DONE
        .a16
z0:     lda $B0                 ; Y = 0: t = (q + q / 2 + 1) / 4
        and #$00FF
        pha
        lsr a
        sec
        adc 1,s
        lsr a
        lsr a
        ply
        sep #$20
        .a8
        tay                     ; (B = 0: t < 256)
        lda #0
        sta OHI,x
        lda NHI,x
        bmi z0n
        tya
        ora #$80
        sta OLO,x
        jmp DONE
z0n:    tya
        eor #$FF
        sec
        adc #$80
        sta OLO,x
        jmp DONE
.endmacro

; ---------------------------------------------------------------- C2a
; proj: the fast path for D < $8000 (all but ~2% of the calls; D >= $8000
; goes to proj_old, the 1.1 code, where the game's 16-bit truncation in its
; normalising and steps matters). Per projection:
; - |N| < D (Y = 0, ~75%): q from qtree (projt.inc, mkproj.py: the 8 steps
;   as a tree, no normalising: with D < $8000 it cannot change q), the
;   result from a table (TPOS / TNEG: $80 | t, $80 - t; high byte 0).
; - |N| >= D: bigy (the doublings as the game's loop, then qtree, or the
;   game's steps when the doubled D >= $8000; R = (V + V / 2) / 4).
; The signed byte from $270E is taken straight from the first result (for
; Y = 0 by a table of its index) and folded into the second result's store
; ($245A / $2487 are written once, with the final value). The point index
; lives in Y; X indexes the tables (bank $10, long,x). Scratch: $AE/$AF
; (the divisor), $B0/$B1 (D, then the signed byte sign-extended); $B2, $B5,
; $9F are not written, as in proj_old.
        .a16
        .i16
proj:   sep #$30
        .a8
        .i8
        lda $232E,x             ; D high
        bpl :+
        rep #$30
        jmp proj_old            ; D >= $8000
        .a8
        .i8
:       xba
        lda $2300,x
        txy                     ; Y = the point
        rep #$20
        .a16
        sta $AE                 ; the divisor
        sta $B0                 ; D (for the second projection)
        sep #$20
        .a8
        lda $24B4,y
        ora #$10
        sta $24B4,y
; the first projection: N = $22D2:$22A4 -> $242D:$2400
        lda $22D2,y
        bmi p1n
        xba
        lda $22A4,y
        rep #$20
        .a16
        cmp $AE
        bcs p1pb                ; |N| >= D
        jsr qtree
        tax
        sep #$20
        .a8
        lda f:B10+TPOS,x
        sta $2400,y
        lda #0
        sta $242D,y
        lda f:B10+TPOSI,x       ; ($242D = 0: the byte is $270E[$2400 / 8])
        bra p1s
p1n:    xba
        lda $22A4,y
        rep #$20
        .a16
        eor #$FFFF
        inc a                   ; |N|
        cmp $AE
        bcs p1nb
        jsr qtree
        tax
        sep #$20
        .a8
        lda f:B10+TNEG,x
        sta $2400,y
        lda #0
        sta $242D,y
        lda f:B10+TNEGI,x
p1s:    tax
        lda $270E,x
        bra half2
        .a16
p1pb:   jsr bigy                ; C = 1: saturated, else A = R (C = 0)
        pha
        lda $B0                 ; the divisor back to D
        sta $AE
        pla
        bcs :+
        adc #$0080
        bra p1st
:       lda #$4000
        bra p1st
p1nb:   jsr bigy
        pha
        lda $B0
        sta $AE
        pla
        bcs :+
        eor #$FFFF
        adc #$0081              ; $0080 - R
        bra p1st
:       lda #$C000
p1st:   sep #$20
        .a8
        sta $2400,y
        xba
        sta $242D,y
        bmi :+
        bne :++
        xba
        lsr a
        lsr a
        lsr a
        tax
        lda $270E,x
        bra half2
:       lda $270E
        bra half2
:       lda $272D
; the second projection: N = $2388:$235B -> $2487:$245A, plus the signed
; byte (A)
half2:  sta $B0
        ldx #0
        cmp #$80
        bcc :+
        dex
:       stx $B1                 ; $B1:$B0 = the signed byte, sign-extended
        lda $2388,y
        bmi p2n
        xba
        lda $235B,y
        rep #$20
        .a16
        cmp $AE
        bcs p2pb
        jsr qtree
        tax
        sep #$20
        .a8
        lda f:B10+TPOS,x
        clc
        adc $B0
        sta $245A,y
        lda $B1
        adc #0
        sta $2487,y
        tyx                     ; (X = the point again)
        rtl
p2n:    xba
        lda $235B,y
        rep #$20
        .a16
        eor #$FFFF
        inc a
        cmp $AE
        bcs p2nb
        jsr qtree
        tax
        sep #$20
        .a8
        lda f:B10+TNEG,x
        clc
        adc $B0
        sta $245A,y
        lda $B1
        adc #0
        sta $2487,y
        tyx
        rtl
        .a16
p2pb:   jsr bigy
        bcs :+
        adc #$0080
        bra p2st
:       lda #$4000
        bra p2st
p2nb:   jsr bigy
        bcs :+
        eor #$FFFF
        adc #$0081
        bra p2st
:       lda #$C000
p2st:   clc
        adc $B0                 ; + the signed byte
        sep #$20
        .a8
        sta $245A,y
        xba
        sta $2487,y
        tyx
        rtl

; bigy: A16 = |N| >= the divisor $AE (D < $8000), X8. The game's doubling
; loop (16-bit, truncating as asl / rol), Y = the doublings in X; after 8
; doublings: C = 1 (saturated). Else C = 0, A = R = (V + V / 2) / 4 with
; V = q << Y. Leaves $AE changed, $B0/$B1 kept.
        .a16
bigy:   ldx #1
:       asl $AE
        cmp $AE
        bcc @dv
        inx
        cpx #8
        bne :-
        rts                     ; (C = 1)
@dv:    bit $AE
        bmi @slow               ; the doubled D >= $8000: the game's steps
        jsr qtree
@q:     asl a                   ; V = q << Y (Y >= 1)
        dex
        bne @q
        sta $AE
        lsr a
        clc
        adc $AE                 ; V + V / 2 (< $C000)
        lsr a
        lsr a
        clc
        rts
@slow:  pei ($B0)               ; $9AC0 exactly (as proj_old's slow path)
        sta $B0
        lda $AE
        bit #$4000
        bne @sn
@sl:    asl $B0
        asl a
        bit #$4000
        beq @sl
@sn:    sta $AE
        lda $B0
.repeat 8
        asl a
        bmi :+
        bit #$4000
        beq :++
:       cmp $AE
        bcc :+
        sbc $AE
:       rol $B0
.endrep
        lda $B0
        and #$00FF              ; q
        sta $AE
        pla
        sta $B0
        lda $AE
        jmp @q

        .a16
        .i16
proj_old:                       ; D >= $8000 only (see proj)
        sep #$20
        .a8
        lda $24B4,x
        ora #$10
        sta $24B4,x
        rep #$20
        .a16
        half $22A4, $22D2, $2400, $242D, second
second: rep #$20
        .a16
        half $235B, $2388, $245A, $2487, adjust
        .a8
adjust: lda $242D,x             ; the signed byte for the second result
        bmi @m
        bne @p
        rep #$20
        .a16
        lda $2400,x
        and #$00FF
        lsr a
        lsr a
        lsr a
        tay
        sep #$20
        .a8
        lda $270E,y
        bra @add
@m:     lda $270E
        bra @add
@p:     lda $272D
@add:   rep #$20
        .a16
        and #$00FF
        cmp #$0080
        bcc :+
        ora #$FF00
:       pha                     ; (the signed byte, 16-bit)
        sep #$20
        .a8
        lda $2487,x
        xba
        lda $245A,x
        rep #$20
        .a16
        clc
        adc 1,s
        ply
        sep #$20
        .a8
        sta $245A,x
        xba
        sta $2487,x
        rtl

; ---------------------------------------------------------------- C2a
; bank $10 $C000 (proj.bin.2): the quotient tree and the result tables
        .segment "PROJT"
        .include "build/projt.inc"
; t = (q + q / 2 + 1) / 4 (the game's result for Y = 0): $80 | t, $80 - t,
; and their $270E indexes (/ 8)
TPOS:
.repeat 256, q
        .byte $80 | ((q + q / 2 + 1) / 4)
.endrep
TNEG:
.repeat 256, q
        .byte ($80 - (q + q / 2 + 1) / 4) & $FF
.endrep
TPOSI:
.repeat 256, q
        .byte ($80 | ((q + q / 2 + 1) / 4)) / 8
.endrep
TNEGI:
.repeat 256, q
        .byte (($80 - (q + q / 2 + 1) / 4) & $FF) / 8
.endrep
