; probe.s - Antonia 2 / VBXE probe cartridge (SPEED-PLAN phase 0.3).
;
; A separate cart (make probe_car -> build/probe.car, CAR type 75 like the
; game's), not part of the game. A normal cart: the OS initialises the
; machine and its text screen, then jumps to start. It never writes the
; Antonia's CONF0/CONF1 (the CPU speed stays as it is; they are only read
; and shown); the only Antonia registers written are MUL/DIV ($FF:F008-F00F).
;
; Each test routine runs N times (X counts down) with interrupts off; the
; time is read from VCOUNT (units of 2 lines = 128 us, 156 per PAL frame),
; once with ANTIC DMA off (DMACTL = 0) and once with the normal text screen
; ($22). The table on screen: test, N, units (DMA off), units (DMA on).
; Time per iteration = units * 128 us / N.
;
;  EXEC ...   dex / bne from cart ROM, bank-0 RAM, bank 1, bank $10
;  RD / WR .. lda / sta long,X into bank 0 ($4000), bank 1, bank $10 (the
;             code runs from bank-0 RAM)
;  RD VCOUNT  an Atari I/O register read
;  MUL / DIV  16-bit write of both operands, 16-bit read of both result words
;  VBXE ..    (only with an FX core at $D640) a register read, MEMAC A writes
; Then MUL and DIV against software results for 8 operand pairs, read at
; once after the writes ("IMM") and after a delay ("DLY"): OK count of 8,
; NONE when the read gives back the written bytes (no such registers, as
; in Altirra), and the raw results of FFFF*FFFF and 1234*5678, FFFF/2.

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
VB_CORE = $D640
VB_MCTL = $D65E
VB_MBNK = $D65F

RAMC    = $2000                 ; test routines copied here (bank 0, 1, $10)
V       = $3000                 ; variables (bank 0)
tptr    = V + $00               ; 24-bit test routine address
cnt     = V + $04
res     = V + $06               ; units
row     = V + $08
col     = V + $0A
num     = V + $0C
sptr    = V + $0E
m1      = V + $10
m2      = V + $12
p       = V + $14               ; 32-bit
t1      = V + $18               ; 32-bit
hw      = V + $1C               ; 32-bit
okc     = V + $20
oki     = V + $22
vec     = V + $24
q       = V + $26
r       = V + $28
dly     = V + $2A
vbx     = V + $2C

        .segment "CODE"
init:   rts

start:  sei
        lda #0
        sta NMIEN               ; no VBI / DLI during the probe
        clc
        xce                     ; native mode
        rep #$30
        .a16
        .i16
        lda #0
        tcd                     ; D = 0
        sep #$20
        .a8
        lda #0
        pha
        plb                     ; DBR = 0
        jsr clear
        ; copy the test routines to bank 0, 1 and $10
        ldx #0
:       lda f:routines,x
        sta f:$000000 + RAMC,x
        sta f:$010000 + RAMC,x
        sta f:$100000 + RAMC,x
        inx
        cpx #routines_end - routines
        bne :-

        lda #0
        sta row
        sta row+1
        ldx #title
        jsr puts
        lda f:CONF0
        jsr phex
        ldx #s_c1
        jsr pstr
        lda f:CONF1
        jsr phex
        lda #1
        sta row
        ldx #head
        jsr puts

        ldy #0                  ; the table of tests
@t:     lda tests,y
        ora tests+1,y
        beq @tdone
        phy
        jsr runtest
        ply
        rep #$21
        .a16
        tya
        adc #7
        tay
        sep #$20
        .a8
        bra @t
@tdone:
        ; VBXE tests if an FX core answers
        lda f:VB_CORE
        sta vbx
        inc row
        lda #0
        sta row+1
        ldx #s_vbxe
        jsr puts
        lda vbx
        jsr phex
        lda vbx
        and #$F0
        cmp #$10
        bne @novbxe
        ldy #vtbl - tests       ; (runtest reads tests,Y)
:       lda tests,y
        ora tests+1,y
        beq @vdone
        phy
        lda #$78                ; MEMAC A: $7000, 4K, CPU
        sta f:VB_MCTL
        lda #$FF                ; global enable, VRAM bank 127 ($7F000)
        sta f:VB_MBNK
        jsr runtest
        lda #0
        sta f:VB_MCTL
        sta f:VB_MBNK
        ply
        rep #$21
        .a16
        tya
        adc #7
        tay
        sep #$20
        .a8
        bra :-
@novbxe:
        ldx #s_novb
        jsr pstr
@vdone:
        jsr muldiv

        lda #$22                ; the text screen and the VBI back
        sta DMACTL
        sec
        xce
        lda #$40
        sta NMIEN
        cli
@end:   jmp @end

; one test: Y = offset in a table (name ptr, routine 24-bit, N), its row
        .a8
        .i16
runtest:
        inc row
        lda #0
        sta row+1
        rep #$20
        .a16
        lda tests,y             ; (Y = offset from tests: vtbl too)
        sta sptr
        lda tests+2,y
        sta tptr
        lda tests+4,y
        and #$00FF
        sta tptr+2
        lda tests+5,y
        sta cnt
        sep #$20
        .a8
        ldx sptr
        jsr puts
        lda #16
        sta col
        rep #$20
        .a16
        lda cnt
        sta num
        sep #$20
        .a8
        jsr pdec
        lda #0
        sta DMACTL
        jsr measure
        lda #23
        sta col
        jsr pdec
        lda #$22
        sta DMACTL
        jsr measure
        lda #30
        sta col
        jsr pdec
        rts

; run the test at tptr cnt times; num = VCOUNT units
measure:
:       lda VCOUNT
        cmp #7
        bne :-
:       lda VCOUNT
        cmp #8
        bne :-
        ldx cnt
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

; ------------------------------------------------------------------ MUL/DIV
muldiv: inc row
        inc row
        lda #0
        sta row+1
        ldx #s_mul
        jsr puts
        lda #0
        sta dly
        jsr mulchk
        lda #1
        sta dly
        jsr mulchk
        inc row
        lda #0
        sta row+1
        ldx #s_div
        jsr puts
        lda #0
        sta dly
        jsr divchk
        lda #1
        sta dly
        jsr divchk
        ; raw results
        inc row
        lda #0
        sta row+1
        ldx #s_ff
        jsr puts
        rep #$20
        .a16
        lda #$FFFF
        sta m1
        sta m2
        jsr hmul
        jsr phw32               ; (A8 out)
        .a8
        rts

; hardware multiply m1 * m2 -> hw (dly: 64 nops between write and read)
        .a16
hmul:   lda m1
        sta f:MUL
        lda m2
        sta f:MUL + 2
        lda dly
        and #$00FF
        beq :++
        ldx #64
:       nop
        dex
        bne :-
:       lda f:MUL
        sta hw
        lda f:MUL + 2
        sta hw + 2
        rts
hdiv:   lda m1
        sta f:DIV
        lda m2
        sta f:DIV + 2
        lda dly
        and #$00FF
        beq :++
        ldx #64
:       nop
        dex
        bne :-
:       lda f:DIV
        sta hw
        lda f:DIV + 2
        sta hw + 2
        rts

; software 16 x 16 -> 32 (m1, m2 kept) -> p
smul:   stz p
        stz p + 2
        lda m1
        sta t1
        stz t1 + 2
        lda m2
        sta q
        ldx #16
@l:     lsr q
        bcc :+
        clc
        lda p
        adc t1
        sta p
        lda p + 2
        adc t1 + 2
        sta p + 2
:       asl t1
        rol t1 + 2
        dex
        bne @l
        rts
; software 16 / 16 unsigned: p = quotient, p+2 = remainder (m2 != 0)
sdiv:   stz r
        lda m1
        sta q
        ldx #16
@l:     asl q
        rol r
        lda r
        sec
        sbc m2
        bcc :+
        sta r
        inc q
:       dex
        bne @l
        lda q
        sta p
        lda r
        sta p + 2
        rts

; 8 pairs: OK count, or NONE when the read gives back the written operands
        .a8
mulchk: rep #$20
        .a16
        stz okc
        stz oki
        stz vec
@v:     ldx vec
        lda mvec,x
        sta m1
        lda mvec+2,x
        sta m2
        jsr hmul
        jsr smul
        lda hw
        cmp p
        bne :+
        lda hw + 2
        cmp p + 2
        bne :+
        inc okc
:       lda hw
        cmp m1
        bne :+
        lda hw + 2
        cmp m2
        bne :+
        inc oki                 ; echo of the operands
:       lda vec
        clc
        adc #4
        sta vec
        cmp #32
        bne @v
        sep #$20
        .a8
        jmp report
divchk: rep #$20
        .a16
        stz okc
        stz oki
        stz vec
@v:     ldx vec
        lda dvec,x
        sta m1
        lda dvec+2,x
        sta m2
        jsr hdiv
        jsr sdiv
        lda hw
        cmp p
        bne :+
        lda hw + 2
        cmp p + 2
        bne :+
        inc okc
:       lda hw
        cmp m1
        bne :+
        lda hw + 2
        cmp m2
        bne :+
        inc oki
:       lda vec
        clc
        adc #4
        sta vec
        cmp #32
        bne @v
        sep #$20
        .a8
report: lda dly                 ; col 8: IMM, col 22: DLY
        beq :+
        lda #22
        bra :++
:       lda #8
:       sta col
        ldx #s_imm
        lda dly
        beq :+
        ldx #s_dly
:       jsr pstr
        lda oki
        cmp #8
        bne :+
        ldx #s_none
        jmp pstr
:       rep #$20
        .a16
        lda okc
        sta num
        sep #$20
        .a8
        jsr pdec1
        ldx #s_of8
        jmp pstr

        .a16
phw32:  sep #$20                ; hw as 8 hex digits, then 1234*5678, FFFF/2
        .a8
        lda hw + 3
        jsr phex
        lda hw + 2
        jsr phex
        lda hw + 1
        jsr phex
        lda hw
        jsr phex
        ldx #s_12
        jsr pstr
        rep #$20
        .a16
        lda #$1234
        sta m1
        lda #$5678
        sta m2
        jsr hmul
        sep #$20
        .a8
        lda hw + 3
        jsr phex
        lda hw + 2
        jsr phex
        lda hw + 1
        jsr phex
        lda hw
        jsr phex
        inc row
        lda #0
        sta row+1
        ldx #s_f2
        jsr puts
        rep #$20
        .a16
        lda #$FFFF
        sta m1
        lda #2
        sta m2
        jsr hdiv
        sep #$20
        .a8
        lda hw + 1
        jsr phex
        lda hw
        jsr phex
        ldx #s_rem
        jsr pstr
        lda hw + 3
        jsr phex
        lda hw + 2
        jsr phex
        rts

        .include "probe_lib.inc"

; ------------------------------------------------------------------- tables
; name, routine (24-bit), N
.macro test name, addr, n
        .word name
        .faraddr addr
        .word n
.endmacro
NEX  = 30000
NRW  = 12000
NIO  = 4000
NMD  = 3000
tests:  test s_ex0, r_exec, 3000            ; in place: cart ROM
        test s_ex1, RAMC + (r_exec - routines), NEX
        test s_ex2, $010000 + RAMC + (r_exec - routines), NEX
        test s_ex3, $100000 + RAMC + (r_exec - routines), NEX
        test s_rd0, RAMC + (r_rd0 - routines), NRW
        test s_rd1, RAMC + (r_rd1 - routines), NRW
        test s_rd2, RAMC + (r_rd2 - routines), NRW
        test s_wr0, RAMC + (r_wr0 - routines), NRW
        test s_wr1, RAMC + (r_wr1 - routines), NRW
        test s_wr2, RAMC + (r_wr2 - routines), NRW
        test s_io,  RAMC + (r_io - routines), NIO
        test s_mul, RAMC + (r_mul - routines), NMD
        test s_div, RAMC + (r_div - routines), NMD
        .word 0
vtbl:   test s_vr,  RAMC + (r_vr - routines), NIO
        test s_vw,  RAMC + (r_vw - routines), NIO
        .word 0

mvec:   .word 3, 5, $1234, $5678, $FFFF, $FFFF, $8000, 2
        .word $FFFF, 2, 0, $1234, $00FF, $0101, $ABCD, 1
dvec:   .word 100, 7, $FFFF, 2, $1234, 1, $8000, 3
        .word $FFFF, $FFFF, 5, 9, $ABCD, 12, 0, 5

title:  .byte "ANTONIA 2 PROBE 1   CONF0 ", 0
s_c1:   .byte " CONF1 ", 0
head:   .byte "TEST            N      OFF    ON", 0
s_ex0:  .byte "EXEC CART ROM", 0
s_ex1:  .byte "EXEC BANK 0", 0
s_ex2:  .byte "EXEC BANK 1", 0
s_ex3:  .byte "EXEC BANK $10", 0
s_rd0:  .byte "RD BANK 0", 0
s_rd1:  .byte "RD BANK 1", 0
s_rd2:  .byte "RD BANK $10", 0
s_wr0:  .byte "WR BANK 0", 0
s_wr1:  .byte "WR BANK 1", 0
s_wr2:  .byte "WR BANK $10", 0
s_io:   .byte "RD VCOUNT", 0
s_mul:  .byte "MUL", 0
s_div:  .byte "DIV", 0
s_vr:   .byte "VBXE REG RD", 0
s_vw:   .byte "MEMAC WR", 0
s_vbxe: .byte "VBXE CORE ", 0
s_novb: .byte "  NO FX CORE: SKIPPED", 0
s_imm:  .byte "IMM ", 0
s_dly:  .byte "DLY ", 0
s_none: .byte "NONE", 0
s_of8:  .byte "/8 OK", 0
s_ff:   .byte "FFFF*FFFF=", 0
s_12:   .byte " 1234*5678=", 0
s_f2:   .byte "FFFF/2=", 0
s_rem:  .byte " REM ", 0

; ---------------------------------------------------- test routines (PIC)
; A8, X16 = count on entry; RTL. Copied to $2000 in banks 0, 1, $10.
        .a8
        .i16
routines:
r_exec: dex
        bne r_exec
        rtl
r_rd0:  lda f:$004000,x
        dex
        bne r_rd0
        rtl
r_rd1:  lda f:$014000,x
        dex
        bne r_rd1
        rtl
r_rd2:  lda f:$104000,x
        dex
        bne r_rd2
        rtl
r_wr0:  sta f:$004000,x
        dex
        bne r_wr0
        rtl
r_wr1:  sta f:$014000,x
        dex
        bne r_wr1
        rtl
r_wr2:  sta f:$104000,x
        dex
        bne r_wr2
        rtl
r_io:   lda f:$00D40B
        dex
        bne r_io
        rtl
r_mul:  rep #$20
        .a16
:       sta f:MUL
        sta f:MUL + 2
        lda f:MUL
        lda f:MUL + 2
        dex
        bne :-
        sep #$20
        .a8
        rtl
r_div:  rep #$20
        .a16
:       lda #$FFFF
        sta f:DIV
        lda #7
        sta f:DIV + 2
        lda f:DIV
        lda f:DIV + 2
        dex
        bne :-
        sep #$20
        .a8
        rtl
r_vr:   lda f:$00D640
        dex
        bne r_vr
        rtl
r_vw:   sta f:$007000,x
        dex
        bne r_vw
        rtl
routines_end:

        .segment "HEADER"
        .word start             ; $BFFA
        .byte 0                 ; $BFFC: a cartridge
        .byte $04               ; $BFFD: run it (no disk boot, not diagnostic)
        .word init              ; $BFFE
