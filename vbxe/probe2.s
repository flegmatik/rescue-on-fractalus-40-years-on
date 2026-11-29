; probe2.s - divide probe cartridge (SPEED-PLAN 1.1): the projection's
; divide, q = |N| * 256 / D for |N| < D < $8000 (the game's $9AC0; 8-bit
; quotient), three ways, timed and cross-checked on the real machine.
;
; A separate cart (make probe2_car -> build/probe2.car, CAR type 75, a
; normal cart like probe.s; CONF0/CONF1 only read). With interrupts off it
; makes K pseudo-random pairs (N, D) in bank 1, with edge cases, and divides
; them all with:
;  6502    the game's method (my code, not the game's): normalise until D
;          has bit 14, then 8 restoring steps with its bit-15 / bit-14 tests,
;          8-bit zero-page operations
;  NATIVE  proj.s's fast path: the same steps in 16-bit registers, no tests
;  HW      the Antonia's DIV and MUL: D < 256 or N < 256: one exact DIV
;          (N * 256 / D); else DIV of N shifted up (top bit 15) by D shifted
;          down by the rest of the 8 bits: at most ~3 too high, never too
;          low; then MUL q * D and step q down while it is above N * 256
; Shown: VCOUNT units for all K (DMA off; cycles per divide = units * 1816
; / K, with the loop's own ~40), and the results against the 6502 way:
; matching count and the first pair that differs. In Altirra the HW way
; gives wrong results (no MUL/DIV there).

        .p816
        .smart -

VCOUNT  = $D40B
DMACTL  = $D400
NMIEN   = $D40E
SAVMSC  = $58
MUL     = $FFF00C
DIV     = $FFF008
CONF0   = $FFF000
CONF1   = $FFF001

K       = 400                   ; pairs
PN      = $014000               ; N[K] (words), bank 1
PD      = $014400               ; D[K]
RA      = $014800               ; results 6502, NATIVE, HW (words)
RB      = $014C00
RC      = $015000

        .import __RAMCODE_LOAD__, __RAMCODE_RUN__, __RAMCODE_SIZE__
V       = $3000                 ; variables (bank 0)
tptr    = V + $00
cnt     = V + $04
row     = V + $08
col     = V + $0A
num     = V + $0C
p       = V + $0E
rnd     = V + $10
okb     = V + $12
okc     = V + $14
badb    = V + $16               ; first mismatch index + 1 (0: none)
badc    = V + $18
t0      = V + $1A
nohw    = V + $1C               ; 1: no MUL answers (Altirra): HW skipped
DPG     = $3100                 ; the divides' direct page
zN      = $00                   ; (D = DPG)
zD      = $02
zq      = $04
zPl     = $06
zPh     = $08
zTl     = $0A
zTh     = $0C
zb      = $0E

        .segment "CODE"
init:   rts

start:  sei
        lda #0
        sta NMIEN
        clc
        xce
        rep #$30
        .a16
        .i16
        lda #0
        tcd
        sep #$20
        .a8
        lda #0
        pha
        plb
        jsr clear
        ldx #0                  ; the loops to RAM (linked for it)
:       lda f:__RAMCODE_LOAD__,x
        sta f:__RAMCODE_RUN__,x
        inx
        cpx #__RAMCODE_SIZE__
        bne :-
        rep #$20                ; MUL there? (3 * 5)
        .a16
        lda #3
        sta f:MUL
        lda #5
        sta f:MUL + 2
        lda f:MUL
        cmp #15
        sep #$20
        .a8
        beq :+
        lda #1
        sta nohw
:
        stz row
        stz row+1
        ldx #title
        jsr puts
        lda f:CONF0
        jsr phex
        ldx #s_c1
        jsr pstr
        lda f:CONF1
        jsr phex
        jsr pairs
        lda #2
        sta row
        ldx #head
        jsr puts
        lda #0
        sta DMACTL              ; (all timings with DMA off)
        ldy #0
@t:     lda tests,y
        ora tests+1,y
        beq @td
        cpy #10                 ; (the HW line)
        bne :+
        lda nohw
        beq :+
        inc row
        ldx #s_nohw
        jsr puts
        bra @td
:       phy
        rep #$20
        .a16
        lda tests,y
        tax
        lda tests+2,y
        sta tptr
        lda tests+4,y
        and #$00FF
        sta tptr+2
        sep #$20
        .a8
        inc row
        jsr puts
        jsr measure
        lda #16
        sta col
        jsr pdec
        ply
        rep #$21
        .a16
        tya
        adc #5
        tay
        sep #$20
        .a8
        bra @t
@td:    lda #$22
        sta DMACTL
        jsr check
        sec
        xce
        lda #$40
        sta NMIEN
        cli
@end:   jmp @end

; num = VCOUNT units of the routine at tptr (A8 X16)
measure:
:       lda VCOUNT
        cmp #7
        bne :-
:       lda VCOUNT
        cmp #8
        bne :-
        jsl tramp
        lda VCOUNT
        rep #$20
        .a16
        and #$00FF
        sec
        sbc #8
        bpl :+
        clc
        adc #156
:       sta num
        sep #$20
        .a8
        rts
tramp:  jml [tptr]

; K pairs: D: a quarter 1..255, the rest 256..$7FFF; N below D. The first
; four are edge cases.
        .a8
pairs:  rep #$30
        .a16
        lda #$ACE1
        sta rnd
        ldx #0
@p:     jsr xs                  ; D
        sta t0
        and #$0003
        bne @big
        lda t0
        lsr a
        lsr a
        and #$00FF
        ora #$0001
        bra @d
@big:   lda t0
        and #$7FFF
        cmp #$0100
        bcs @d
        ora #$0100
@d:     sta f:PD,x
        sta t0
        jsr xs                  ; N: below D
        and #$7FFF
:       cmp t0
        bcc :+
        lsr a
        bra :-
:       sta f:PN,x
        inx
        inx
        cpx #K * 2
        bne @p
        lda #$7FFF              ; edges: N = D - 1 at the top, N = 0, D = 1,
        sta f:PD                ; D = $100 / N = $FF
        dec a
        sta f:PN
        lda #$4000
        sta f:PD + 2
        lda #0
        sta f:PN + 2
        lda #1
        sta f:PD + 4
        lda #0
        sta f:PN + 4
        lda #$100
        sta f:PD + 6
        lda #$FF
        sta f:PN + 6
        sep #$20
        .a8
        rts
        .a16
xs:     lda rnd                 ; xorshift16
        asl a
        asl a
        asl a
        asl a
        asl a
        asl a
        asl a
        eor rnd
        sta rnd
        lsr a
        lsr a
        lsr a
        lsr a
        lsr a
        lsr a
        lsr a
        lsr a
        lsr a
        eor rnd
        sta rnd
        xba
        and #$FF00
        eor rnd
        sta rnd
        rts

; results against the 6502 way
        .a8
check:  rep #$30
        .a16
        stz okb
        stz okc
        stz badb
        stz badc
        ldx #0
@c:     lda f:RA,x
        cmp f:RB,x
        bne :+
        inc okb
        bra :++
:       lda badb
        bne :+
        txa
        inc a
        sta badb
:       lda f:RA,x
        cmp f:RC,x
        bne :+
        inc okc
        bra :++
:       lda badc
        bne :+
        txa
        inc a
        sta badc
:       inx
        inx
        cpx #K * 2
        bne @c
        sep #$20
        .a8
        lda #8
        sta row
        ldx #s_nat
        jsr puts
        rep #$20
        .a16
        lda okb
        ldx badb
        jsr okline
        sep #$20
        .a8
        inc row
        lda nohw
        beq :+
        rts
:       ldx #s_hw
        jsr puts
        rep #$20
        .a16
        lda okc
        ldx badc
        jsr okline
        sep #$20
        .a8
        rts
; A16: A = matches, X = first mismatch index * 2 + 1 (0: none)
        .a16
okline: sta num
        stx t0
        sep #$20
        .a8
        lda #16
        sta col
        jsr pdec
        ldx #s_ofk
        jsr pstr
        rep #$20
        .a16
        lda t0
        bne :+
        sep #$20
        .a8
        rts
        .a16
:       dec a
        tax
        phx
        sep #$20
        .a8
        inc row
        ldx #s_n
        jsr puts
        plx
        phx
        lda f:PN + 1,x
        jsr phex
        lda f:PN,x
        jsr phex
        ldx #s_d
        jsr pstr
        plx
        phx
        lda f:PD + 1,x
        jsr phex
        lda f:PD,x
        jsr phex
        ldx #s_q
        jsr pstr
        plx
        phx
        lda f:RA,x
        jsr phex
        ldx #s_sl
        jsr pstr
        plx
        phx
        lda f:RB,x
        jsr phex
        ldx #s_sl
        jsr pstr
        plx
        lda f:RC,x
        jsr phex
        rts

        .include "probe_lib.inc"

; -------------------------------------------------------------- tables
.macro test name, addr
        .word name
        .faraddr addr
.endmacro
tests:  test s_6502, loop_a
        test s_nat, loop_b
        test s_hw, loop_c
        .word 0

title:  .byte "DIVIDE PROBE 2      CONF0 ", 0
s_c1:   .byte " CONF1 ", 0
head:   .byte "Q=N*256/D  400 PAIRS  UNITS (DMA OFF)", 0
s_6502: .byte "6502", 0
s_nat:  .byte "NATIVE", 0
s_hw:   .byte "HW DIV+MUL", 0
s_ofk:  .byte " OF 400 = 6502", 0
s_n:    .byte "  N=", 0
s_d:    .byte " D=", 0
s_q:    .byte " Q=", 0
s_sl:   .byte "/", 0
s_nohw: .byte "HW DIV+MUL      NONE (NO MUL): SKIPPED", 0

; ----------------------------------------------- the divide loops (RAM)
; Each: all K pairs from bank 1, results to RA / RB / RC; RTL. In: A8 X16.
; Linked to run at $2000 (probe2.cfg: RAMCODE), copied there by start.
        .segment "RAMCODE"
        .a8
        .i16
.macro dloop DIVR, RES
        .local l
        phd
        pea DPG
        pld
        rep #$30
        .a16
        ldx #0
l:      lda f:PN,x
        sta zN
        lda f:PD,x
        sta zD
        phx
        jsr DIVR
        plx
        and #$00FF
        sta f:RES,x
        inx
        inx
        cpx #K * 2
        bne l
        sep #$20
        .a8
        pld
        rtl
.endmacro
loop_a: dloop div_a, RA
loop_b: dloop div_b, RB
loop_c: dloop div_c, RC

; 6502 way: 8-bit, zero page (here D = DPG). A16 X16 in, A = q out.
        .a16
div_a:  sep #$30
        .a8
        .i8
        bra @c
@n:     asl zN
        rol zN+1
        asl zD
        rol zD+1
@c:     bit zD+1
        bvc @n
.repeat 8
        asl zN
        rol zN+1
        bmi :+
        bit zN+1
        bvc :++
:       sec
        lda zN
        sbc zD
        tay
        lda zN+1
        sbc zD+1
        bcc :+
        sty zN
        sta zN+1
:       rol zq
.endrep
        rep #$30
        .a16
        .i16
        lda zq
        rts

; NATIVE: proj.s's fast path
div_b:  lda zD
        bit #$4000
        bne @nn
@nl:    asl zN
        asl a
        bit #$4000
        beq @nl
@nn:    sta zD
        lda zN
.repeat 8
        asl a
        cmp zD
        bcc :+
        sbc zD
:       rol zq
.endrep
        lda zq
        rts

; HW: DIV, then MUL to correct
div_c:  lda zD
        cmp #$0100
        bcc @ex
        lda zN
        cmp #$0100
        bcc @ex
        ldy #0                  ; N up to bit 15: a shifts
:       asl a
        iny
        bcc :-
        ror a                   ; (back: bit 15 set)
        dey
        sta f:DIV               ; N << a
        tya
        eor #$0007              ; b = 8 - a (a = 1..7 here)
        inc a
        tay
        lda zD
:       lsr a
        dey
        bne :-
        sta f:DIV + 2           ; D >> b
        lda f:DIV               ; q0 >= q
        sta zq
        sta f:MUL
        lda zD
        sta f:MUL + 2
        lda f:MUL               ; P = q0 * D
        sta zPl
        lda f:MUL + 2
        sta zPh
        lda zN                  ; T = N * 256
        xba
        tay
        and #$FF00
        sta zTl
        tya
        and #$00FF
        sta zTh
        lda #8                  ; (at most ~3 steps; 8 for safety)
        sta zb
@cmp:   lda zPh                 ; P > T: q - 1
        cmp zTh
        bcc @ok
        bne @dn
        lda zPl
        cmp zTl
        bcc @ok
        beq @ok
@dn:    dec zb
        beq @ok
        dec zq
        lda zPl
        sec
        sbc zD
        sta zPl
        lda zPh
        sbc #0
        sta zPh
        bra @cmp
@ok:    lda zq
        rts
@ex:    lda zN                  ; N * 256 fits 16 bits
        xba
        and #$FF00
        sta f:DIV
        lda zD
        sta f:DIV + 2
        lda f:DIV
        rts

        .segment "HEADER"
        .word start             ; $BFFA
        .byte 0                 ; $BFFC: a cartridge
        .byte $04               ; $BFFD: run it (no disk boot, not diagnostic)
        .word init              ; $BFFE
