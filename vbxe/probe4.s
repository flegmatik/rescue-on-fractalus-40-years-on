; probe4.s - VBXE blitter BUSY probe cartridge (ART1 / PROBE4): does BLITTER_BUSY
; read 0 for a moment right after a write to BLITTER_START, and is a start written
; while the blitter is busy ignored? (analysis/art1/PROBE4-notes.md)
;
; A separate cart (make probe4_car -> build/probe4.car, CAR type 75 like the game's),
; not part of the game. A normal cart: the OS sets up the machine, then start runs.
; It never writes the Antonia's CONF registers (the CPU speed stays as it is).
;
; The tests run from bank-0 RAM ($2000, copied by start; bank 0 runs as fast as the
; game's banks: analysis/HARDWARE.md), native mode, A8 X16, DBR = 0, D = 0, NMIs and
; IRQs off, ANTIC DMA on (this screen), and by default an XDL with a transparent SR
; overlay (200 lines of VRAM fetch, as the game's flight XDL has; SELECT toggles it).
; Every VBXE register access is `lda f:` / `sta f:` (long, bank 0) like the game's
; (vbxe.inc VB_BLIT = BLITTER_START / BLITTER_BUSY), assembled for $D6xx; when the
; VBXE answers at $D740 every such operand's high byte is patched to $D7 (VRELOC).
;
; N = 10000 trials per line; every trial starts on an idle blitter (waitsure: 64
; reads of 0 in a row) and every count is how often the event happened:
;  A    one fill BCB of 2048 bytes (>= 145 us). `lda #1 / sta f:VB_BLIT`, then
;       D extra CPU cycles (+0 = the game's `sta f:VB_BLIT / : lda f:VB_BLIT`), then
;       8 reads `lda f:VB_BLIT / sta abs`. K1..K8: register = 0 at read K (D = +0);
;       BIT1=0: BUSY bit clear at read K (BCB_LOAD alone, or 0); +2..+16: register
;       = 0 at the first read after D extra cycles; G2 / G3 / G4: the first read
;       after the game's own instruction paths (dfpump step 4, chunkend0 after
;       SB_FEND, chunkend0's jobs loop), the 2048-byte BCB started instead of the
;       game's list.
;  A2   a 2-BCB list (128-byte fill, NEXT, then 2048-byte fill), 64 reads right after
;       the start: 1ST0 = first read 0, GAP0 = a 0 read followed by a non-zero one
;       (the register idle for a moment between BCBs), X = a value above 3 seen;
;       SEEN v = trials in which the value v was read at least once.
;  B    start a 4096-byte fill (A), wait IMM / ~20 us / ~100 us (A still busy), start
;       a 1-byte marker fill (B). B RAN = the marker was written, A DONE = A's last
;       byte written. The 1.27 manual: a start while busy is ignored (B RAN = 0).
;  C    the game's chain: start list A, wait with the game's poll, start the marker
;       list B. FAIL = B's marker missing. C1: stsafe @prep's code with A = the one
;       2048-byte BCB; C2: the same with A = 80 chained one-row fills (as HR_WFIL);
;       C3: dfpump step 4 (SB_FEND's copy list, here the 80-BCB list) -> step 5
;       (lstartx); C4: chunkend0 (SB_FEND, wait_blit, lstartx). UNDONE: A's last
;       byte missing.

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

; the VRAM map (VBXE addresses); the MEMAC A window is 4K at $7000, bank $7F = $7F000
VA_IMG  = $07F000               ; vimg (BCBs, XDL) copied here
VA_LA   = VA_IMG + $000         ; one fill BCB, 2048 bytes at $7C000
VA_GAP  = VA_IMG + $020         ; 128 bytes at $7C800 (NEXT), then 2048 at $7C000
VA_LB   = VA_IMG + $050         ; one fill BCB, 4096 bytes at $78000
VA_MK   = VA_IMG + $070         ; the marker: 1 byte $5A at $7FF00
VA_CLR  = VA_IMG + $090         ; the overlay's 320 x 200 bytes cleared at $00000
VA_W80  = VA_IMG + $100         ; 80 chained fills, 24 bytes each, $7D000..$7D77F
VA_XDL  = VA_IMG + $800
VIMGN   = $80A                  ; bytes of vimg
MARK    = $7F00                 ; the marker through the window (bank $7F)
FILLV   = $A5                   ; every fill's value but the marker's and the clear's

; bank 0 RAM
V       = $3800
row     = V + $00               ; words
col     = V + $02
num     = V + $04
p       = V + $06
runs    = V + $08
tcnt    = V + $0A
av      = V + $0C
sbx     = V + $0E               ; (word, high byte 0: ldx sbx)
sbfe    = V + $10
sbtri   = V + $12
tq      = V + $14
qs      = V + $16
vpage   = V + $18               ; bytes
vcore   = V + $19
vrev    = V + $1A
xdlon   = V + $1B
dfq     = V + $1C
sbpend  = V + $1D
sbbuf   = V + $1E
dcam    = V + $1F
lm0     = V + $20
ahp     = V + $21
blp     = V + $22
cpp     = V + $23
bgp     = V + $24
sbp     = V + $25
flg     = V + $26
nzf     = V + $27
gapf    = V + $28
RB      = V + $40               ; 8 reads (test A)
RB2     = V + $80               ; 64 reads (test A2)
CNT     = $3900                 ; the counts (words), cleared every run
cA      = CNT                   ; 12 variants x (8 words reg = 0, 8 words bit 1 = 0)
a2first = CNT + $180
a2gap   = CNT + $182
seen    = CNT + $184            ; 4 words
a2x     = CNT + $18C            ; (= seen + 8: bitv's bit 4)
bran    = CNT + $18E            ; 3 words
bdone   = CNT + $194            ; 3 words
cfail   = CNT + $19A            ; 4 words
cund    = CNT + $1A2            ; 4 words
CNTEND  = CNT + $1AA
DL      = $3C00
SCR     = $3D00                 ; 5 rows of 20 + 16 rows of 40 = 740 bytes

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
; 8 reads of BLITTER_BUSY into RB (A8)
.macro RD8
        .repeat 8, k
        VLDA VB_BLIT
        sta RB + k
        .endrep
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
colors: .byte $1E, $0E, $00, $00, $00   ; PF0 (big rows), PF1 (lum), PF2 (mode 2 bg), PF3, BK
dltab:  .byte $70, $70, $47, <SCR, >SCR
        .res 15, $02
        .res 4, $07
        .byte $02, $41, <DL, >DL
dlend:

; row Y offsets in SCR
rowofs: .word 0
        .repeat 15, k
        .word 20 + 40 * k
        .endrep
        .word 620, 640, 660, 680, 700

; clear, the fixed text, the header's values
frame:  rep #$20
        .a16
        ldx #0
        lda #0
:       sta SCR,x
        inx
        inx
        cpx #740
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
rowtxt: .byte 0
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
;               0123456789012345678901234567890123456789
s0:     .byte "PROBE4 VBXE BUSY", 0
s1:     .byte "BASE   00 CORE    REV    XDL     R", 0
s3:     .byte "A: BUSY REG=0 COUNTS (K=READ, +C=CYCLES)", 0
s4:     .byte "K1       K2       K3       K4", 0
s5:     .byte "K5       K6       K7       K8", 0
s6:     .byte "BIT1=0 K1       K2       K3", 0
s7:     .byte "+2       +3       +4       +5", 0
s8:     .byte "+6       +8       +12       +16", 0
s9:     .byte "G2       G3       G4", 0
s10:    .byte "A2 2BCB 1ST0       GAP0       X", 0
s11:    .byte "SEEN 0:      1:      2:      3:", 0
s12:    .byte "B: START WHILE BUSY  B RAN / A DONE", 0
s13:    .byte "IMM      /       20US      /", 0
s14:    .byte "100US      /", 0
s15:    .byte "C: A UNDONE", 0
s16:    .byte "C1 FAIL", 0
s17:    .byte "C2 FAIL", 0
s18:    .byte "C3 FAIL", 0
s19:    .byte "C4 FAIL", 0
s20:    .byte "N=10000  START=RERUN  SELECT=XDL ON/OFF", 0
s_on:   .byte "ON ", 0
s_off:  .byte "OFF", 0
s_blank: .byte "                                        ", 0
s_novb: .byte "NO VBXE FX CORE AT D640 / D740", 0
s_ra:   .byte "RUNNING A (ABOUT 1 MINUTE IN ALL)", 0
s_ra2:  .byte "RUNNING A2", 0
s_rb:   .byte "RUNNING B", 0
s_rc:   .byte "RUNNING C", 0
s_done: .byte "DONE", 0

; count places: row, col, address
.macro NUM rr, cc, aa
        .byte rr, cc
        .word aa
.endmacro
numtab: NUM 4, 3, cA + 0
        NUM 4, 12, cA + 2
        NUM 4, 21, cA + 4
        NUM 4, 30, cA + 6
        NUM 5, 3, cA + 8
        NUM 5, 12, cA + 10
        NUM 5, 21, cA + 12
        NUM 5, 30, cA + 14
        NUM 6, 10, cA + 16
        NUM 6, 19, cA + 18
        NUM 6, 28, cA + 20
        NUM 7, 3, cA + 32 * 1
        NUM 7, 12, cA + 32 * 2
        NUM 7, 21, cA + 32 * 3
        NUM 7, 30, cA + 32 * 4
        NUM 8, 3, cA + 32 * 5
        NUM 8, 12, cA + 32 * 6
        NUM 8, 22, cA + 32 * 7
        NUM 8, 32, cA + 32 * 8
        NUM 9, 3, cA + 32 * 9
        NUM 9, 12, cA + 32 * 10
        NUM 9, 21, cA + 32 * 11
        NUM 10, 13, a2first
        NUM 10, 24, a2gap
        NUM 10, 32, a2x
        NUM 11, 7, seen + 0
        NUM 11, 15, seen + 2
        NUM 11, 23, seen + 4
        NUM 11, 31, seen + 6
        NUM 13, 4, bran + 0
        NUM 13, 10, bdone + 0
        NUM 13, 22, bran + 2
        NUM 13, 28, bdone + 2
        NUM 14, 6, bran + 4
        NUM 14, 12, bdone + 4
        NUM 15, 12, cund + 0
        NUM 15, 18, cund + 2
        NUM 15, 24, cund + 4
        NUM 15, 30, cund + 6
        NUM 16, 8, cfail + 0
        NUM 17, 8, cfail + 2
        NUM 18, 8, cfail + 4
        NUM 19, 8, cfail + 6
        .byte $FF

; the VRAM image at VA_IMG (BCBs, the XDL)
vimg:   BCB $07C000, 64, 64, 32, FILLV, $00                     ; +$000 VA_LA
        .res vimg + $020 - *, 0
        BCB $07C800, 32, 32, 4, FILLV, $08                      ; +$020 VA_GAP
        BCB $07C000, 64, 64, 32, FILLV, $00
        .res vimg + $050 - *, 0
        BCB $078000, 256, 256, 16, FILLV, $00                   ; +$050 VA_LB
        .res vimg + $070 - *, 0
        BCB $07FF00, 1, 1, 1, $5A, $00                          ; +$070 VA_MK
        .res vimg + $090 - *, 0
        BCB $000000, 320, 320, 200, $00, $00                    ; +$090 VA_CLR
        .res vimg + $100 - *, 0
        .repeat 80, k                                           ; +$100 VA_W80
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

; ======================================================================= RAM
        .segment "RAMCODE"
        .a8
        .i16
; one run: all tests, the counts shown after each
main:   rep #$20
        .a16
        inc runs
        ldx #0
        lda #0
:       sta CNT,x
        inx
        inx
        cpx #CNTEND - CNT
        bne :-
        sep #$20
        .a8
        jsr frame
        jsr vinit
        ldx #s_ra
        jsr status
        jsr testA
        jsr nums
        ldx #s_ra2
        jsr status
        jsr testA2
        jsr nums
        ldx #s_rb
        jsr status
        jsr testB
        jsr nums
        ldx #s_rc
        jsr status
        jsr testC
        jsr nums
        lda #0                  ; MEMAC A off (the XDL stays as set)
        VSTA VB_MCTL
        VSTA VB_MBNK
        ldx #s_done
        jmp status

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
:       lda vimg,x
        sta $7000,x
        inx
        cpx #VIMGN
        bne :-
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
vinit_f:     lda VCOUNT
        cmp #120
        bcc vinit_f
:       lda VCOUNT
        cmp #120
        bcs :-
        dex
        bne vinit_f
        rts

; the blitter idle for sure: 64 reads of 0 in a row. Y lost.
waitsure:
        ldy #64
waitsure_l:     VLDA VB_BLIT
        bne waitsure
        dey
        bne waitsure_l
        rts

; ---------------------------------------------------------------- test A
testA:  ldx #0
testA_v:     stx av
        rep #$20
        .a16
        lda #N
        sta tcnt
        sep #$20
        .a8
testA_t:     ldx av
        jsr (tav,x)
        .a8
        jsr waitsure
        rep #$20
        .a16
        lda av                  ; X = variant * 32
        asl a
        asl a
        asl a
        asl a
        tax
        sep #$20
        .a8
        ldy #0
testA_k:     lda RB,y
        bne testA_nz
        rep #$20
        .a16
        inc cA,x
        inc cA + 16,x
        sep #$20
        .a8
        bra testA_n
testA_nz:    and #2
        bne testA_n
        rep #$20
        .a16
        inc cA + 16,x
        sep #$20
        .a8
testA_n:     inx
        inx
        iny
        cpy #8
        bne testA_k
        rep #$20
        .a16
        dec tcnt
        sep #$20
        .a8
        bne testA_t
        ldx av
        inx
        inx
        cpx #24
        bne testA_v
        rts
tav:    .addr ta0, ta2, ta3, ta4, ta5, ta6, ta8, ta12, ta16, g2, g3, g4

; start the 2048-byte BCB, nn NOPs (2 cycles each) and b3 * `bit $00` (3 cycles, D = 0),
; then 8 reads
.macro TADLY nn, b3
        LADR VA_LA
        lda #1
        VSTA VB_BLIT
        .repeat nn
        nop
        .endrep
        .if b3
        bit z:$00
        .endif
        RD8
        rts
.endmacro
ta0:    TADLY 0, 0                ; (= stsafe @prep, panel.s go / wfix: `sta f:VB_BLIT / : lda f:VB_BLIT`)
ta2:    TADLY 1, 0
ta3:    TADLY 0, 1
ta4:    TADLY 2, 0
ta5:    TADLY 1, 1
ta6:    TADLY 3, 0
ta8:    TADLY 4, 0
ta12:   TADLY 6, 0
ta16:   TADLY 8, 0

; G2: dfpump step 4 -> its next loop pass: SB_FEND's tail after sbstart, rtl, `bra @lp`,
; `lda dfq / bne`, the read (hires.s dfpump, panel.s sbfend / sbstart)
g2:     lda #1                  ; (sbstart's buffer 0: pnadr's first list, VA_LA)
        sta sbpend
        lda #5
        sta dfq
        jsl sbfr
        .a8
        bra g2_lp
g2_lp:    lda dfq
        bne :+
        rts
:       RD8
        rts
; G3: chunkend0: `jsl SB_FEND` (A16), `jsr wait_blit`: sep, the read
g3:     lda #1
        sta sbpend
        rep #$20
        .a16
        jsl sbfr
        .a16
        jsr wbrec
        sep #$20
        .a8
        rts
        .a16
wbrec:  sep #$20
        .a8
        RD8
        rep #$20
        .a16
        rts
        .a8
; G4: chunkend0's loop: jobs' bstart (sec, rts), the pending flags, rep, bne, jsr wait_blit
g4:     lda #1
        sta ahp
        stz blp
        stz cpp
        stz bgp
        stz sbp
        jsr g4jobs
        lda ahp
        ora blp
        ora cpp
        ora bgp
        ora sbp
        rep #$20
        .a16
        bne :+
        jsr wbrec
:       sep #$20
        .a8
        rts
g4jobs: lda ahp
        beq g4jobs_n
        stz ahp
        LADR VA_LA
        lda #1
        VSTA VB_BLIT
        sec
        rts
g4jobs_n:     clc
        rts

; panel.s sbfend's replica (JSL; A8 or A16, X16 in, P kept): the blitter idle, the beam
; test (a counter only), sbstart of list sbpend - 1, the counter, the epilogue
sbfr:   php
        phb
        phk
        plb
        rep #$10
        sep #$20
        .a8
        .i16
        phx
        phy
        lda dcam
        bne sbfr_x
        lda sbpend
        beq sbfr_x
:       VLDA VB_BLIT
        bne :-
        lda f:VCOUNT
        cmp #8
        bcc sbfr_s
        cmp #9
        bcs sbfr_s
        ldx sbtri
        inx
        stx sbtri
sbfr_s:     lda sbpend
        dec a
        stz sbpend
        jsr sbsr
        ldx sbfe
        inx
        stx sbfe
sbfr_x:     ply
        plx
        plb
        plp
        rtl
; panel.s sbstart's replica: list A (0, 1) from pnadr. A8; X lost
sbsr:   and #3
        sta sbbuf
        asl a
        clc
        adc sbbuf
        sta sbx
        ldx sbx
        lda pnadr,x
        VSTA VB_BLADR
        lda pnadr+1,x
        VSTA VB_BLADR+1
        lda pnadr+2,x
        VSTA VB_BLADR+2
        lda #1
        VSTA VB_BLIT
        rts
pnadr:  .faraddr VA_LA, VA_W80

; hires.s lstartx's replica: A16 in, the list at lm0:A in bank ^VA_MK. A16 out
        .a16
lsx:    sta tq
        sep #$20
        .a8
        lda tq
        VSTA VB_BLADR
        lda lm0
        clc
        adc tq+1
        VSTA VB_BLADR+1
        lda #^VA_MK
        VSTA VB_BLADR+2
        lda #1
        VSTA VB_BLIT
        rep #$20
        .a16
        rts
; hires.s wait_blit (A16 in and out)
wblit:  sep #$20
        .a8
:       VLDA VB_BLIT
        bne :-
        rep #$20
        .a16
        rts
        .a8

; ---------------------------------------------------------------- test A2
testA2: rep #$20
        .a16
        lda #N
        sta tcnt
        sep #$20
        .a8
testA2_t:     LADR VA_GAP
        lda #1
        VSTA VB_BLIT
        .repeat 64, k
        VLDA VB_BLIT
        sta RB2 + k
        .endrep
        jsr waitsure
        stz flg
        stz nzf
        stz gapf
        lda RB2
        bne :+
        rep #$20
        .a16
        inc a2first
        sep #$20
        .a8
:       ldy #63
testA2_k:     lda RB2,y
        beq testA2_z
        sta p
        lda #1
        sta nzf
        lda p
        cmp #4
        bcc :+
        lda #4
:       rep #$20
        .a16
        and #$00FF
        tax
        sep #$20
        .a8
        lda bitv,x
        tsb flg
        bra testA2_n
testA2_z:     lda #1                  ; (value 0)
        tsb flg
        cpy #0
        beq testA2_n
        lda nzf                 ; a 0 at read 2..64 with a non-zero read after it
        beq testA2_n
        sta gapf
testA2_n:     dey
        bpl testA2_k
        lda gapf
        beq :+
        rep #$20
        .a16
        inc a2gap
        sep #$20
        .a8
:       ldx #0
        lda flg
testA2_s:     lsr a
        bcc :+
        rep #$20
        .a16
        inc seen,x
        sep #$20
        .a8
:       inx
        inx
        cpx #10
        bne testA2_s
        rep #$20
        .a16
        dec tcnt
        sep #$20
        .a8
        beq :+
        jmp testA2_t
:       rts
bitv:   .byte $01, $02, $04, $08, $10   ; (seen + 8 = a2x)

; ---------------------------------------------------------------- test B
testB:  ldy #0
testB_v:     sty av
        rep #$20
        .a16
        lda #N
        sta tcnt
        sep #$20
        .a8
testB_t:     lda #$80 + $78          ; A's last byte ($78FFF) and the marker cleared
        ldx #$7FFF
        jsr clrc
        ldy av
        rep #$20
        .a16
        lda bdly,y
        tax
        sep #$20
        .a8
        LADR VA_LB
        lda #1
        VSTA VB_BLIT
        cpx #0
        beq testB_go
:       dex                     ; (5 cycles a pass, ~0.35 us at 14 MHz)
        bne :-
testB_go:    LADR VA_MK
        lda #1
        VSTA VB_BLIT
        jsr waitsure
        ldx av
        lda MARK
        cmp #$5A
        bne :+
        rep #$20
        .a16
        inc bran,x
        sep #$20
        .a8
:       lda #$80 + $78
        ldx #$7FFF
        jsr chk
        ldx av
        cmp #FILLV
        bne :+
        rep #$20
        .a16
        inc bdone,x
        sep #$20
        .a8
:       rep #$20
        .a16
        dec tcnt
        sep #$20
        .a8
        beq :+
        jmp testB_t
:       ldy av
        iny
        iny
        cpy #6
        beq :+
        jmp testB_v
:
        rts
bdly:   .word 0, 57, 285        ; IMM, ~20 us, ~100 us (A: 4096 bytes, >= 290 us)

; the marker and the byte at window address X of bank A (MEMAC_BANK_SEL value) cleared
clrc:   VSTA VB_MBNK
        stz a:0,x
        lda #$FF
        VSTA VB_MBNK
        stz MARK
        rts
; A = the byte at window address X of bank A (MEMAC_BANK_SEL value); bank $7F again
chk:    VSTA VB_MBNK
        lda a:0,x
        pha
        lda #$FF
        VSTA VB_MBNK
        pla
        rts

; ---------------------------------------------------------------- test C
testC:  ldx #0
testC_v:     stx av
        rep #$20
        .a16
        lda #N
        sta tcnt
        sep #$20
        .a8
testC_t:     ldx av
        lda cbank,x
        pha
        rep #$20
        .a16
        lda cadr,x
        tax
        sep #$20
        .a8
        pla
        jsr clrc
        ldx av
        jsr (tcv,x)
        .a8
        jsr waitsure
        ldx av
        lda MARK
        cmp #$5A
        beq :+
        rep #$20
        .a16
        inc cfail,x
        sep #$20
        .a8
:       lda cbank,x
        pha
        rep #$20
        .a16
        lda cadr,x
        tax
        sep #$20
        .a8
        pla
        jsr chk
        ldx av
        cmp #FILLV
        beq :+
        rep #$20
        .a16
        inc cund,x
        sep #$20
        .a8
:       rep #$20
        .a16
        dec tcnt
        sep #$20
        .a8
        bne testC_t
        ldx av
        inx
        inx
        cpx #8
        bne testC_v
        rts
tcv:    .addr c1, c2, c3, c4
cbank:  .word $80 + $7C, $80 + $7D, $80 + $7D, $80 + $7D        ; A's last byte: $7C7FF / $7D77F
cadr:   .word $77FF, $777F, $777F, $777F

; C1 / C2: hires.s stsafe @prep: list A, `: lda f:VB_BLIT / bne :-`, list B, the same wait
c1:     LADR VA_LA
        bra c12
c2:     LADR VA_W80
c12:    lda #1
        VSTA VB_BLIT
:       VLDA VB_BLIT
        bne :-
        LADR VA_MK
        lda #1
        VSTA VB_BLIT
:       VLDA VB_BLIT
        bne :-
        rts
; C3: hires.s dfpump from step 4 (SB_FEND starts the copy list: VA_W80) to step 5
; (lstartx: VA_MK), each pass returning while the blitter reads busy
c3:     lda #2
        sta sbpend
        lda #4
        sta dfq
        rep #$20
        .a16
        lda #VA_MK & $FFFF
        sta qs
        sep #$20
        .a8
:       jsr dfp
        lda dfq
        cmp #6
        bne :-
        rts
; dfpump's replica (steps 4 and 5; A8 X16)
dfp:
dfp_lp:    lda dfq
        bne :+
        rts
:       VLDA VB_BLIT
        bne dfp_r
        lda dfq
        cmp #4
        bne dfp_s5
        inc dfq
        jsl sbfr
        .a8
        bra dfp_lp
dfp_s5:    cmp #5
        bne dfp_s6
        rep #$20
        .a16
        lda qs
        jsr lsx
        sep #$20
        .a8
        inc dfq
dfp_r:     rts
dfp_s6:    stz dfq
        rts
; C4: hires.s chunkend0's end: `jsl SB_FEND`, `jsr wait_blit`, `lda qs`, lstartx (A16)
c4:     lda #2
        sta sbpend
        rep #$20
        .a16
        lda #VA_MK & $FFFF
        sta qs
        jsl sbfr
        .a16
        jsr wblit
        lda qs
        jsr lsx
        sep #$20
        .a8
        rts

        .segment "HEADER"
        .word start             ; $BFFA
        .byte 0                 ; $BFFC: a cartridge
        .byte $04               ; $BFFD: run it (no disk boot, not diagnostic)
        .word init              ; $BFFE
