; probe5.s - VBXE blitter START-after-list probe cartridge (ART1 / PROBE5): when is a
; START written right after a blitter list ended ignored? (analysis/art1/PROBE5-notes.md)
;
; probe4.car on the real machine (FX 1.27, XDL off): after a CHAINED list (80 fill BCBs)
; the game's `: lda f:VB_BLIT / bne :-` poll, then BL_ADR + START of a 1-BCB marker list:
; the marker list did not run in ~10000 of 10000 trials; after one 2048-byte BCB it always
; ran; with the XDL on it always ran. This cart pins the rule down.
;
; A separate cart (make probe5_car -> build/probe5.car, CAR type 75), framework as
; probe4.s: the OS sets up the machine; the tests run from bank-0 RAM ($2000), native
; mode, A8 X16, DBR = 0, D = 0, NMIs and IRQs off, ANTIC DMA on (this screen), the XDL
; (a transparent 200-line SR overlay) on or off (SELECT). Every VBXE register access is
; `lda f:` / `sta f:` like the game's, assembled for $D6xx, patched to $D7xx (VRELOC)
; when the VBXE answers at $D740. Never writes the Antonia's CONF registers.
;
; Every trial: the blitter idle for sure (waitsure: 64 reads of 0 in a row), the marker
; ($7FF00) cleared, the trial, waitsure, then FAIL = the marker list did not run.
; The first list ("chain N") is N fill BCBs of 24 bytes (one row each, NEXT set but on
; the last), the last one 24 bytes or 2048 bytes (64 x 32). Lines (N = 10000 trials,
; 2000 on the beam-gated lines):
;  1  chain N = 1, 2, 3, 8, 80, last 24 B / 2 KB: START, poll as the game does (stsafe
;     @prep: `: lda f:VB_BLIT / bne :-`), BL_ADR + START of the marker list (MK).
;  2  chain 80 and chain 2 (last 24 B), every trial started with VCOUNT in 124..149
;     (vertical blank: no overlay fetch) or in 16..99 (the visible overlay lines).
;  3  chain 80: the poll, then a delay of ~0/1/2/4/8/16/32/64 us (dex/bne, 0.35 us a pass
;     at 14.18 MHz; "0" = the game's form, no delay code), then BL_ADR + START.
;     ADR WRITTEN WHILE BUSY: MK's BL_ADR written before the poll, START right after it.
;  4  retry: START, two reads; both 0 -> BL_ADR + START again (up to 8 times). RETRIED =
;     trials needing a retry. WAIT: START, wait up to 32 reads for non-zero (TIMEOUT if
;     never), then poll for idle; no restart. MK = the 1-byte marker list (it may be done
;     before the read: a retry / timeout then is not a lost start), MK2 = a 2048-byte fill
;     then the marker (a started MK2 is always seen busy).
;  5  side effects (chain 80, game form): LOST = marker missing after waitsure; LATE = it
;     appeared ~1 ms later; else START again WITHOUT writing BL_ADR: RAN MK = the marker
;     list ran (BL_ADR kept MK), W80 = the chain's first BCB ran again (BL_ADR / the list
;     pointer still at the chain).
;  6  REBUSY: after the poll first reads 0, 16 more reads: a non-zero one = the register
;     read 0 inside a running list (between BCBs); then MK as in 1.

        .p816
        .smart -

VCOUNT  = $D40B
DMACTL  = $D400
DLISTL  = $D402
CHBASE  = $D409
NMIEN   = $D40E
COLPF0  = $D016
COLBK   = $D01A
CONSOL  = $D01F
ATRACT  = $4D
SDMCTL  = $022F
SDLSTL  = $0230
COLOR0  = $02C4
CHBAS   = $02F4

; VBXE FX registers, page $D6 (vbxe.inc names; analysis/HARDWARE.md table)
VB_VCTL  = $D640                ; write VIDEO_CONTROL, read CORE_VERSION
VB_XDLA  = $D641                ; write XDL_ADR0..2, read $D641 MINOR_REVISION
VB_BLADR = $D650                ; BL_ADR0..2
VB_BLIT  = $D653                ; write BLITTER_START, read BLITTER_BUSY
VB_IRQC  = $D654                ; IRQ_CONTROL
VB_MCTL  = $D65E                ; MEMAC_CONTROL
VB_MBNK  = $D65F                ; MEMAC_BANK_SEL

N        = 10000                ; trials per line
NG       = 2000                 ; trials per beam-gated line

; the VRAM map (VBXE addresses); the MEMAC A window is 4K at $7000, bank $7F = $7F000
VA_IMG  = $07F000               ; vimg (BCBs, XDL) copied here
VA_MK2  = VA_IMG + $040         ; 2048 bytes at $7C000 (NEXT), then the marker
VA_MK   = VA_IMG + $070         ; the marker: 1 byte $5A at $7FF00
VA_CLR  = VA_IMG + $090         ; the overlay's 320 x 200 bytes cleared at $00000
VA_CH   = VA_IMG + $100         ; 80 chained fills, 24 bytes each from $7D000; chain N starts at VA_CH + (80 - N) * 21
VA_XDL  = VA_IMG + $800
VIMGN   = $80A                  ; bytes of vimg
LASTW   = $7000 + $100 + 79 * 21        ; the chain's last BCB through the window (patched per line)
MARK    = $7F00                 ; the marker through the window (bank $7F)
FILLV   = $A5                   ; every fill's value but the marker's and the clear's

.define CHN(nn) VA_CH + (80 - (nn)) * 21

; bank 0 RAM
V       = $3800
row     = V + $00               ; words
col     = V + $02
num     = V + $04
p       = V + $06
runs    = V + $08
tcnt    = V + $0A
lx      = V + $0C               ; line table offset
slot    = V + $0E               ; line * 2
vpage   = V + $18               ; bytes
vcore   = V + $19
vrev    = V + $1A
xdlon   = V + $1B
aux     = V + $1C
LDV     = V + $30               ; the line's descriptor (15 bytes, ltab)
trp     = LDV + 0               ; the trial routine
ladr    = LDV + 2               ; the first list (24 bit)
last    = LDV + 5               ; 0: last BCB 24 bytes, 1: 2048
dly     = LDV + 6               ; delay passes (tdly)
glo     = LDV + 8               ; VCOUNT gate lo..hi-1 (glo = 0: none)
ghi     = LDV + 9
ntr     = LDV + 10              ; trials
CNT     = $3900                 ; the counts (words), cleared every run
fail    = CNT                   ; per line
auxc    = CNT + $40             ; per line
lostc   = CNT + $80
latec   = CNT + $82
rmk     = CNT + $84
rw80    = CNT + $86
CNTEND  = CNT + $88
DL      = $3C00
SCR     = $3C40                 ; 1 row of 20 + 20 rows of 40 = 820 bytes (below $4000: no 4K crossing)
SCRN    = 820

        .import __RAMCODE_LOAD__, __RAMCODE_RUN__, __RAMCODE_SIZE__
        .import __VRELOC_LOAD__, __VRELOC_SIZE__

; a VBXE register access, its operand's high byte recorded for the $D740 patch
.macro VSTA reg
        .local h
h:      sta f:reg
        .pushseg
        .segment "VRELOC"
        .addr h + 2
        .popseg
.endmacro
.macro VLDA reg
        .local h
h:      lda f:reg
        .pushseg
        .segment "VRELOC"
        .addr h + 2
        .popseg
.endmacro
; BL_ADR as the game writes it (hires.s bstart)
.macro LADR addr
        lda #<(addr)
        VSTA VB_BLADR
        lda #>(addr)
        VSTA VB_BLADR+1
        lda #^(addr)
        VSTA VB_BLADR+2
.endmacro
; the line's first list started (BL_ADR from ladr) and the game's poll until idle
.macro STPOLL
        .local w
        lda ladr
        VSTA VB_BLADR
        lda ladr+1
        VSTA VB_BLADR+1
        lda ladr+2
        VSTA VB_BLADR+2
        lda #1
        VSTA VB_BLIT
w:      VLDA VB_BLIT
        bne w
.endmacro
; a fill BCB (constant source: AND 0, XOR = the value; mode 0; ctl $08 = NEXT)
.macro BCB dst, stepy, w, h, val, ctl
        .faraddr 0              ; source
        .word 0                 ; source step y
        .byte 0                 ; source step x
        .faraddr dst
        .word stepy
        .byte 1                 ; dest step x
        .word (w) - 1
        .byte (h) - 1
        .byte 0                 ; AND
        .byte val               ; XOR
        .byte 0                 ; collision mask
        .byte 0                 ; zoom
        .byte 0                 ; pattern
        .byte ctl
.endmacro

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
        ldx #0                  ; the tests to RAM (linked for it)
:       lda f:__RAMCODE_LOAD__,x
        sta f:__RAMCODE_RUN__,x
        inx
        cpx #__RAMCODE_SIZE__
        bne :-
        ldx #0
:       stz V,x
        inx
        cpx #$100
        bne :-
        lda #1
        sta xdlon
        ; the VBXE: CORE_VERSION $10 (FX) at $D640, else at $D740 (docs/kb/10-vbxe.md, hwd.s)
        lda $D640
        sta vcore
        cmp #$10
        bne :+
        lda $D641
        sta vrev
        lda #$D6
        sta vpage
        bra @ok
:       lda $D740
        cmp #$10
        bne @scr
        sta vcore
        lda $D741
        sta vrev
        lda #$D7
        sta vpage
        ldy #0                  ; every VBXE operand of the RAM code to $D7xx
:       cpy #__VRELOC_SIZE__
        beq @ok
        ldx __VRELOC_LOAD__,y
        lda #$D7
        sta a:0,x
        iny
        iny
        bra :-
@ok:
@scr:   jsr scrinit
loop:   jsr frame
        lda vpage
        bne :+
        ldx #s_novb
        jsr status
        bra idle
:       jsr main
idle:   sec                     ; the OS's interrupts back (emulation mode) for the wait
        xce
        .a8
        .i8
        lda #$40
        sta NMIEN
        cli
@rel:   lda #0
        sta ATRACT
        lda CONSOL              ; (active low: bit 0 START, bit 1 SELECT)
        and #3
        cmp #3
        bne @rel
@w:     lda #0
        sta ATRACT
        lda CONSOL
        and #3
        cmp #3
        beq @w
        ldx vpage
        beq @rel                ; (no FX core: nothing to run)
        and #2
        bne :+
        lda xdlon               ; SELECT: the XDL on / off
        eor #1
        sta xdlon
:       sei
        lda #0
        sta NMIEN
        clc
        xce
        rep #$10
        .i16
        sep #$20
        .a8
        jmp loop

; ---- the screen: own display list, mode 7 title and C rows, mode 2 for the rest
scrinit:
:       lda VCOUNT              ; (DLISTL written in the vertical blank)
        cmp #124
        bcc :-
        ldx #0
:       lda dltab,x
        sta DL,x
        inx
        cpx #dlend - dltab
        bne :-
        lda #<DL
        sta SDLSTL
        sta DLISTL
        lda #>DL
        sta SDLSTL+1
        sta DLISTL+1
        lda #$22
        sta SDMCTL
        sta DMACTL
        lda #$E0
        sta CHBAS
        sta CHBASE
        ldx #0
:       lda colors,x
        sta COLOR0,x
        sta COLPF0,x
        inx
        cpx #5
        bne :-
        rts
colors: .byte $1E, $0E, $00, $00, $00   ; PF0 (title), PF1 (lum), PF2 (mode 2 bg), PF3, BK
dltab:  .byte $70, $70, $47, <SCR, >SCR
        .repeat 20
        .byte $00, $02          ; (a blank line between the text rows: easier to read on the CRT)
        .endrep
        .byte $41, <DL, >DL
dlend:

; row Y offsets in SCR
rowofs: .word 0
        .repeat 20, k
        .word 20 + 40 * k
        .endrep

; clear, the fixed text, the header's values
frame:  rep #$20
        .a16
        ldx #0
        lda #0
:       sta SCR,x
        inx
        inx
        cpx #SCRN
        bne :-
        sep #$20
        .a8
        ldy #0
@r:     lda rowtxt,y
        cmp #$FF
        beq @h
        sta row
        stz row+1
        rep #$20
        .a16
        lda rowtxt+1,y
        tax
        sep #$20
        .a8
        phy
        jsr puts
        ply
        iny
        iny
        iny
        bra @r
@h:     lda #1
        sta row
        lda #5
        sta col
        lda vpage
        jsr phex
        lda #15
        sta col
        lda vcore
        jsr phex
        lda #22
        sta col
        lda vrev
        jsr phex
        lda #29
        sta col
        ldx #s_on
        lda xdlon
        bne :+
        ldx #s_off
:       jsr pstr
        lda #35
        sta col
        rep #$20
        .a16
        lda runs
        sta num
        sep #$20
        .a8
        jmp pdec

; every count to its place
nums:   ldy #0
@n:     lda numtab,y
        cmp #$FF
        beq @x
        sta row
        stz row+1
        lda numtab+1,y
        sta col
        stz col+1
        rep #$20
        .a16
        lda numtab+2,y
        tax
        lda a:0,x
        sta num
        sep #$20
        .a8
        phy
        jsr pdec
        ply
        iny
        iny
        iny
        iny
        bra @n
@x:     rts

; string X on row 2
status: lda #2
        sta row
        stz row+1
        stz col
        stz col+1
        phx
        ldx #s_blank
        jsr pstr
        plx
; string X at (row, 0)
puts:   stz col
        stz col+1
; string X at (row, col): ASCII $20-$5F, 0-terminated
pstr:   jsr pos
:       lda a:0,x
        beq @x
        sec
        sbc #$20                ; ASCII -> screen code
        sta SCR,y
        iny
        inx
        inc col
        bra :-
@x:     rts
; Y = the offset of (row, col) in SCR
pos:    rep #$20
        .a16
        phx
        lda row
        asl a
        tax
        lda rowofs,x
        clc
        adc col
        tay
        plx
        sep #$20
        .a8
        rts
; num as 5 digits at (row, col)
pdec:   ldx #0
@d:     rep #$20
        .a16
        ldy #0
@s:     lda num
        cmp pw10,x
        bcc @o
        sbc pw10,x
        sta num
        iny
        bra @s
@o:     tya
        clc
        adc #$10                ; screen code of '0'
        sep #$20
        .a8
        jsr pch
        inx
        inx
        cpx #10
        bne @d
        rts
; A as 2 hex digits
phex:   pha
        lsr a
        lsr a
        lsr a
        lsr a
        jsr @h
        pla
        and #$0F
@h:     cmp #10
        bcc :+
        adc #$21 - 10 - 1 - $10 ; 'A'.. screen code $21
:       clc
        adc #$10
; one screen code at (row, col)
pch:    pha
        jsr pos
        pla
        sta SCR,y
        inc col
        rts
pw10:   .word 10000, 1000, 100, 10, 1

; the fixed text: row, string

; the fixed text: row, string
rowtxt:
        .byte 0
        .word s0
        .byte 1
        .word s1
        .byte 3
        .word s3
        .byte 4
        .word s4
        .byte 5
        .word s5
        .byte 6
        .word s6
        .byte 7
        .word s7
        .byte 8
        .word s8
        .byte 9
        .word s9
        .byte 10
        .word s10
        .byte 11
        .word s11
        .byte 12
        .word s12
        .byte 13
        .word s13
        .byte 14
        .word s14
        .byte 15
        .word s15
        .byte 16
        .word s16
        .byte 17
        .word s17
        .byte 18
        .word s18
        .byte 19
        .word s19
        .byte 20
        .word s20
        .byte $FF
s0:   .byte "PROBE5 VBXE START", 0
s1:   .byte "BASE   00 CORE    REV    XDL     R", 0
s3:   .byte "1: CHAIN N, POLL, START  LAST 24B / 2KB", 0
s4:   .byte "N1                 N2", 0
s5:   .byte "N3                 N8", 0
s6:   .byte "N80", 0
s7:   .byte "2: N80 VBL       VIS        (OF 2000)", 0
s8:   .byte "   N2  VBL       VIS", 0
s9:   .byte "3: US FROM IDLE TO START, N80", 0
s10:  .byte "0        1        2        4", 0
s11:  .byte "8        16       32       64", 0
s12:  .byte "   ADR WRITTEN WHILE BUSY", 0
s13:  .byte "4: RETRY  MK  FAIL       RETRIED", 0
s14:  .byte "          MK2 FAIL       RETRIED", 0
s15:  .byte "   WAIT   MK  FAIL       TIMEOUT", 0
s16:  .byte "          MK2 FAIL       TIMEOUT", 0
s17:  .byte "5: LOST       LATE", 0
s18:  .byte "   RESTART RAN MK       W80", 0
s19:  .byte "6: REBUSY N80       N8", 0
s20:  .byte "N=10000 (2: 2000) START=RERUN SELECT=XDL", 0
s_on:   .byte "ON ", 0
s_off:  .byte "OFF", 0
s_blank: .byte "                                        ", 0
s_novb: .byte "NO VBXE FX CORE AT D640 / D740", 0
s_ra:   .byte "RUNNING (ABOUT 2.5 MINUTES)", 0
s_done: .byte "DONE", 0

; count places: row, col, address
.macro NUM rr, cc, aa
        .byte rr, cc
        .word aa
.endmacro
numtab:
        NUM 4, 4, fail+0
        NUM 4, 10, fail+2
        NUM 4, 23, fail+4
        NUM 4, 29, fail+6
        NUM 5, 4, fail+8
        NUM 5, 10, fail+10
        NUM 5, 23, fail+12
        NUM 5, 29, fail+14
        NUM 6, 4, fail+16
        NUM 6, 10, fail+18
        NUM 7, 11, fail+20
        NUM 7, 21, fail+22
        NUM 8, 11, fail+24
        NUM 8, 21, fail+26
        NUM 10, 3, fail+28
        NUM 10, 12, fail+30
        NUM 10, 21, fail+32
        NUM 10, 30, fail+34
        NUM 11, 3, fail+36
        NUM 11, 12, fail+38
        NUM 11, 21, fail+40
        NUM 11, 30, fail+42
        NUM 12, 26, fail+44
        NUM 13, 19, fail+46
        NUM 13, 33, auxc+46
        NUM 14, 19, fail+48
        NUM 14, 33, auxc+48
        NUM 15, 19, fail+50
        NUM 15, 33, auxc+50
        NUM 16, 19, fail+52
        NUM 16, 33, auxc+52
        NUM 17, 8, lostc
        NUM 17, 19, latec
        NUM 18, 18, rmk
        NUM 18, 28, rw80
        NUM 19, 14, auxc+56
        NUM 19, 23, auxc+58
        .byte $FF

; the VRAM image at VA_IMG (BCBs, the XDL)
vimg:   .res $040, 0
        BCB $07C000, 64, 64, 32, FILLV, $08                     ; +$040 VA_MK2
        BCB $07FF00, 1, 1, 1, $5A, $00
        .res vimg + $070 - *, 0
        BCB $07FF00, 1, 1, 1, $5A, $00                          ; +$070 VA_MK
        .res vimg + $090 - *, 0
        BCB $000000, 320, 320, 200, $00, $00                    ; +$090 VA_CLR
        .res vimg + $100 - *, 0
        .repeat 80, k                                           ; +$100 VA_CH
        BCB $07D000 + 24 * k, 24, 24, 1, FILLV, (k < 79) * $08
        .endrep
        .res vimg + $800 - *, 0
        ; +$800 the XDL: GMON + RPTL + OVADR + ATT + END (docs/kb/10-vbxe.md): 200 lines
        ; SR, 320 bytes a line from $00000 (zeros: transparent, the text stays visible)
        .word $0002 + $0020 + $0040 + $0800 + $8000
        .byte 199
        .faraddr 0
        .word 320
        .byte $11, $FF          ; normal width, overlay palette 1; priority
vimgend:
        .assert vimgend - vimg = VIMGN, error, "vimg size"
        .assert LASTW + 21 <= $7800, error, "chain"

; the last BCB's stepy (2), width - 1 (2), height - 1 (1): 24 x 1, 64 x 32
lastp:  .byte 24, 0, 23, 0, 0
        .byte 64, 0, 63, 0, 31

; the lines: routine, first list, last BCB 2K, delay passes, VCOUNT gate, trials (15 bytes; ltab end: routine 0)
.macro LINE rt, la, lst, dl, lo, hi, nn
        .addr rt
        .faraddr la
        .byte lst
        .word dl
        .byte lo, hi
        .word nn
        .res 3, 0
.endmacro
ltab:   LINE tchain, CHN(1), 0, 0, 0, 0, N               ; 0  (test 1)
        LINE tchain, CHN(1), 1, 0, 0, 0, N               ; 1
        LINE tchain, CHN(2), 0, 0, 0, 0, N               ; 2
        LINE tchain, CHN(2), 1, 0, 0, 0, N               ; 3
        LINE tchain, CHN(3), 0, 0, 0, 0, N               ; 4
        LINE tchain, CHN(3), 1, 0, 0, 0, N               ; 5
        LINE tchain, CHN(8), 0, 0, 0, 0, N               ; 6
        LINE tchain, CHN(8), 1, 0, 0, 0, N               ; 7
        LINE tchain, CHN(80), 0, 0, 0, 0, N              ; 8
        LINE tchain, CHN(80), 1, 0, 0, 0, N              ; 9
        LINE tchain, CHN(80), 0, 0, 124, 150, NG         ; 10 (test 2) vertical blank
        LINE tchain, CHN(80), 0, 0, 16, 100, NG          ; 11 visible
        LINE tchain, CHN(2), 0, 0, 124, 150, NG          ; 12
        LINE tchain, CHN(2), 0, 0, 16, 100, NG           ; 13
        LINE tchain, CHN(80), 0, 0, 0, 0, N              ; 14 (test 3) 0 us: the game's form
        LINE tdly, CHN(80), 0, 3, 0, 0, N                ; 15 ~1 us
        LINE tdly, CHN(80), 0, 6, 0, 0, N                ; 16 ~2
        LINE tdly, CHN(80), 0, 11, 0, 0, N               ; 17 ~4
        LINE tdly, CHN(80), 0, 23, 0, 0, N               ; 18 ~8
        LINE tdly, CHN(80), 0, 45, 0, 0, N               ; 19 ~16
        LINE tdly, CHN(80), 0, 91, 0, 0, N               ; 20 ~32
        LINE tdly, CHN(80), 0, 182, 0, 0, N              ; 21 ~64
        LINE tpre, CHN(80), 0, 0, 0, 0, N                ; 22 BL_ADR written while busy
        LINE trmk, CHN(80), 0, 0, 0, 0, N                ; 23 (test 4) retry MK
        LINE trmk2, CHN(80), 0, 0, 0, 0, N               ; 24 retry MK2
        LINE twmk, CHN(80), 0, 0, 0, 0, N                ; 25 wait MK
        LINE twmk2, CHN(80), 0, 0, 0, 0, N               ; 26 wait MK2
        LINE tside, CHN(80), 0, 0, 0, 0, N               ; 27 (test 5)
        LINE trebusy, CHN(80), 0, 0, 0, 0, N             ; 28 (test 6)
        LINE trebusy, CHN(8), 0, 0, 0, 0, N              ; 29
        .word 0

; ======================================================================= RAM
        .segment "RAMCODE"
        .a8
        .i16
; one run: every line of ltab, the counts shown after each
main:   rep #$20
        .a16
        inc runs
        ldx #0
        lda #0
mn_c:   sta CNT,x
        inx
        inx
        cpx #CNTEND - CNT
        bne mn_c
        stz lx
        stz slot
        sep #$20
        .a8
        jsr frame
        jsr vinit
        ldx #s_ra
        jsr status
mn_l:   rep #$20
        .a16
        lda lx
        tax
        sep #$20
        .a8
        ldy #0
mn_d:   lda ltab,x              ; the descriptor
        sta LDV,y
        inx
        iny
        cpy #15
        bne mn_d
        lda trp
        ora trp+1
        beq mn_x
        jsr patchl
        jsr runline
        jsr nums
        rep #$21
        .a16
        lda lx
        adc #15
        sta lx
        inc slot
        inc slot
        sep #$20
        .a8
        bra mn_l
mn_x:   lda #0                  ; MEMAC A off (the XDL stays as set)
        VSTA VB_MCTL
        VSTA VB_MBNK
        ldx #s_done
        jmp status

; the chain's last BCB: 24 x 1 or 64 x 32 (last)
patchl: ldx #0
        lda last
        beq pl_s
        ldx #5
pl_s:   lda lastp,x
        sta LASTW + 9
        lda lastp+1,x
        sta LASTW + 10
        lda lastp+2,x
        sta LASTW + 12
        lda lastp+3,x
        sta LASTW + 13
        lda lastp+4,x
        sta LASTW + 14
        rts

; ntr trials of trp: FAIL = marker missing, aux set -> auxc
runline:
        rep #$20
        .a16
        lda ntr
        sta tcnt
        sep #$20
        .a8
rl_t:   stz MARK
        stz aux
        lda glo
        beq rl_go
rl_g:   lda VCOUNT              ; (the beam gate: lo <= VCOUNT < hi)
        cmp glo
        bcc rl_g
        cmp ghi
        bcs rl_g
rl_go:  jsr calltr
        .a8
        jsr waitsure
        ldx slot
        lda MARK
        cmp #$5A
        beq rl_ok
        rep #$20
        .a16
        inc fail,x
        sep #$20
        .a8
rl_ok:  lda aux
        beq rl_n
        rep #$20
        .a16
        inc auxc,x
        sep #$20
        .a8
rl_n:   rep #$20
        .a16
        dec tcnt
        sep #$20
        .a8
        bne rl_t
        rts
calltr: jmp (trp)

; the VBXE: blitter stopped, MEMAC A at $7000 (4K, CPU, bank $7F), vimg in, the overlay
; area cleared, the XDL on or off
vinit:  lda #0
        VSTA VB_BLIT            ; (BLITTER_START bit 0 = 0: stop a list left running)
        VSTA VB_IRQC            ; (blitter IRQ off and acknowledged)
        lda #$78                ; MEMAC_CONTROL: base $7000, CPU access, 4K
        VSTA VB_MCTL
        lda #$FF                ; MEMAC_BANK_SEL: enable, bank $7F
        VSTA VB_MBNK
        ldx #0
vi_c:   lda vimg,x
        sta $7000,x
        inx
        cpx #VIMGN
        bne vi_c
        LADR VA_CLR
        lda #1
        VSTA VB_BLIT
        jsr waitsure
        lda #<VA_XDL
        VSTA VB_XDLA
        lda #>VA_XDL
        VSTA VB_XDLA+1
        lda #^VA_XDL
        VSTA VB_XDLA+2
        lda xdlon               ; VIDEO_CONTROL: b0 xdl_enabled (the rest 0)
        VSTA VB_VCTL
        ldx #3                  ; (the XDL takes effect after a VBL)
vi_f:   lda VCOUNT
        cmp #120
        bcc vi_f
vi_g:   lda VCOUNT
        cmp #120
        bcs vi_g
        dex
        bne vi_f
        rts

; the blitter idle for sure: 64 reads of 0 in a row. Y lost.
waitsure:
        ldy #64
ws_l:   VLDA VB_BLIT
        bne waitsure
        dey
        bne ws_l
        rts

; ---------------------------------------------------------------- the trials (A8 X16)
; 1 / 2 / 3 (0 us): hires.s stsafe @prep's form: list, `: lda f:VB_BLIT / bne :-`, BL_ADR, START
tchain: STPOLL
        LADR VA_MK
        lda #1
        VSTA VB_BLIT
tc_w:   VLDA VB_BLIT            ; (stsafe polls after the second start too)
        bne tc_w
        rts
; 3: the poll, dly passes of dex / bne, BL_ADR, START
tdly:   STPOLL
        ldx dly
td_l:   dex
        bne td_l
        LADR VA_MK
        lda #1
        VSTA VB_BLIT
        rts
; 3: BL_ADR of MK written while the chain runs, START right after the poll
tpre:   lda ladr
        VSTA VB_BLADR
        lda ladr+1
        VSTA VB_BLADR+1
        lda ladr+2
        VSTA VB_BLADR+2
        lda #1
        VSTA VB_BLIT
        LADR VA_MK              ; (BL_ADR is buffered: 1.27 manual, BL_ADR)
tp_w:   VLDA VB_BLIT
        bne tp_w
        lda #1
        VSTA VB_BLIT
        rts
; 4: retry: START, two reads, both 0 -> again (up to 8 starts)
.macro TRETRY ma
        .local r, ok
        STPOLL
        ldy #8
r:      LADR ma
        lda #1
        VSTA VB_BLIT
        VLDA VB_BLIT
        bne ok
        VLDA VB_BLIT
        bne ok
        lda #1
        sta aux
        dey
        bne r
ok:     rts
.endmacro
; 4: wait: START, up to 32 reads for non-zero (TIMEOUT), then the poll for idle
.macro TWAIT ma
        .local w, i, got
        STPOLL
        LADR ma
        lda #1
        VSTA VB_BLIT
        ldy #32
w:      VLDA VB_BLIT
        bne got
        dey
        bne w
        lda #1
        sta aux
got:
i:      VLDA VB_BLIT
        bne i
        rts
.endmacro
trmk:   TRETRY VA_MK
trmk2:  TRETRY VA_MK2
twmk:   TWAIT VA_MK
twmk2:  TWAIT VA_MK2
; 5: the game's form; a lost start: ~1 ms later, then START without BL_ADR
tside:  STPOLL
        LADR VA_MK
        lda #1
        VSTA VB_BLIT
        jsr waitsure
        lda MARK
        cmp #$5A
        bne ts_lost
        rts
ts_lost:
        rep #$20
        .a16
        inc lostc
        sep #$20
        .a8
        ldx #2836               ; (~1 ms)
ts_d:   dex
        bne ts_d
        lda MARK
        cmp #$5A
        bne ts_r
        rep #$20
        .a16
        inc latec
        sep #$20
        .a8
        rts
ts_r:   lda #$80 + $7D          ; the chain's first destination byte ($7D000) cleared
        VSTA VB_MBNK
        stz $7000
        lda #$FF
        VSTA VB_MBNK
        lda #1                  ; START, BL_ADR not written
        VSTA VB_BLIT
        jsr waitsure
        lda MARK
        cmp #$5A
        bne ts_w
        rep #$20
        .a16
        inc rmk
        sep #$20
        .a8
ts_w:   lda #$80 + $7D
        VSTA VB_MBNK
        lda $7000
        pha
        lda #$FF
        VSTA VB_MBNK
        pla
        cmp #FILLV
        bne ts_x
        rep #$20
        .a16
        inc rw80
        sep #$20
        .a8
ts_x:   rts
; 6: after the first idle read, 16 more: one non-zero -> aux (then idle again), then MK
trebusy:
        STPOLL
        .repeat 16
        VLDA VB_BLIT
        bne trb_f
        .endrep
        bra trb_s
trb_f:  lda #1
        sta aux
trb_w:  VLDA VB_BLIT
        bne trb_w
trb_s:  LADR VA_MK
        lda #1
        VSTA VB_BLIT
        rts

        .segment "HEADER"
        .word start             ; $BFFA
        .byte 0                 ; $BFFC: a cartridge
        .byte $04               ; $BFFD: run it (no disk boot, not diagnostic)
        .word init              ; $BFFE
