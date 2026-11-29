; cpuchk.inc - hardware detection step 3: the CPU check that is safe on every 6502 an Atari can have, and the "needs 65C816" stop
; screen.  Used before the first 65C816-only instruction of the cart boot (car_boot.s start) and of the FujiNet loader (fuji.s S2
; start); hwd.s (native code, later) cannot run on a 6502 at all.  Needs hw.inc (the HWC_* colours).
;
; CPUCHK (inline, 20 bytes; ~24 cycles on the 65C816: it goes straight on, A / X / flags changed, D = 0):
;   1. Decimal mode: $99 + $01 with D set.  The CMOS parts (65C02, 65C816) set Z from the BCD result ($00: Z = 1); the NMOS 6502
;      sets Z from the binary sum ($9A: Z = 0) (docs/kb/01-6502-isa.md "Decimal mode"; Altirra-checked on all three).  Only
;      documented NMOS opcodes so far, so an NMOS 6502 leaves here (X = 0) without ever meeting a 65C816 opcode.
;   2. $E2 $01: on the 65C816 SEP #$01 (sets C, emulation mode included); on the 65C02 $E2 is an unused opcode = a 2-byte, 2-cycle
;      NOP (C stays 0).  Only a CMOS part gets here (X = 1 for the 65C02).
;   The NMOS 6502's $E2 (an undocumented 2-byte NOP) and $EB / $FB (undocumented SBC # / ISB abs,y: XBA / XCE would write memory
;   on it) are never executed: step 1 sorts the NMOS part out first.
;   Expects I set and NMIs off (D is set for 5 cycles).
;
; CPUSTOP (the stop routine `cpustop`, entered with X = 0 (6502) / 1 (65C02) by a jmp; 6502 code only, no stack, no OS): the boot
; hardware check screen's look (hwd.s `screen`, the mockup analysis/cockpit-redesign/mock14.py), only its CPU row filled:
;   lines 40..55  mode 7 "RESCUE ON FRACTALUS!"   COLPF1, the title's gradient HWC_GR0..15 (polled per line, as hwd.s prog)
;         62..69  mode 6 " (C) 1985 LUCASFILM"   COLPF3 pink
;         80..87  mode 6 "CPU    6502   MISSING"  label COLPF0 lavender, value COLPF1 amber (from line 56), MISSING COLPF2 red
;         90..97  mode 6 "       NEEDS 65C816"    COLPF2 red
;       214..221  mode 6 " GAME CANNOT START"     COLPF2 red
; (the lines of hwd.s's dltab; its other rows are blank lines here).  ROM font (CHBASE $E0), display list CS_DL, screen CS_SCR
; (5 x 20 bytes) in RAM; every ANTIC / GTIA register it needs is written (a diagnostic cart: the OS initialised nothing), the
; POKEY's AUDF1..AUDCTL are cleared (no noise).  Then it halts: the colour loop runs every frame.

CS_DL   = $0B00                 ; display list (33 bytes; as hwd.s DL)
CS_SCR  = $0C00                 ; screen, 5 lines x 20 (as hwd.s SCR)

; ASCII -> mode 6 / 7 screen code (the ROM font's first 64 characters: $20..$5F - $20), colour register (0..3) in bits 7-6
.macro CS6 str, col
        .repeat .strlen(str), i
        .byte (.strat(str, i) - $20) | ((col) << 6)
        .endrepeat
.endmacro

.macro CPUCHK
        .local nmos, go
        .pushcpu
        .setcpu "6502"
        ldx #0                  ; 0 = NMOS 6502
        sed
        lda #$99
        clc
        adc #$01                ; CMOS: $00, Z = 1 (valid BCD flags); NMOS: Z from the binary $9A = 0
        cld
        bne nmos
        inx                     ; 1 = a CMOS part: the 65C02 unless the next test says 65C816
        clc
        .byte $E2, $01          ; 65C816: SEP #$01 (C = 1); 65C02: a 2-byte NOP (C = 0)
        bcs go
nmos:   jmp cpustop
go:
        .popcpu
.endmacro

.macro CPUSTOP
        .local gt, pk, dl, sc, cp, fr, gw, gl
        .pushcpu
        .setcpu "6502"
cpustop:
        sei
        cld
        lda #0
        sta $D40E               ; NMIEN: no NMIs
        sta $D400               ; DMACTL: off while building
        ldy #$1E
gt:     sta $D000,y             ; GTIA $D000..$D01E: P/M positions / sizes / graphics, colours (COLBK black), PRIOR, VDELAY, GRACTL,
        dey                     ; HITCLR = 0 (not CONSOL)
        bpl gt
        ldy #8
pk:     sta $D200,y             ; POKEY AUDF1..AUDC4, AUDCTL = 0: silent
        dey
        bpl pk
        ldy #cs_dl_n - 1
dl:     lda cs_dl,y
        sta CS_DL,y
        dey
        bpl dl
        ldy #5 * 20 - 1
sc:     lda cs_scr,y
        sta CS_SCR,y
        dey
        bpl sc
        dex                     ; X = 1 (65C02): "6502 " -> "65C02"
        bne cp
        ldy #2
:       lda cs_c02,y
        sta CS_SCR + 2 * 20 + 9,y
        dey
        bpl :-
cp:     lda #<CS_DL
        sta $D402               ; DLISTL
        lda #>CS_DL
        sta $D403               ; DLISTH
        lda #$E0
        sta $D409               ; CHBASE: the ROM font
        lda #2
        sta $D401               ; CHACTL: the OS's value (no reflect)
        lda #HWC_LAB
        sta $D016               ; COLPF0: the label
        lda #HWC_RED
        sta $D018               ; COLPF2: MISSING, the reason, the footer
        lda #HWC_PINK
        sta $D019               ; COLPF3: the copyright
        lda #$22
        sta $D400               ; DMACTL: standard playfield + display list DMA
; every frame (no DLIs): COLPF1 = the title's gradient, one value per line 40..55 (WSYNC + store, as hwd.s prog: VCOUNT reaches 20
; at the end of line 39), then the value's amber from line 56 (blank) on; ~20 cycles a line, fine at 1.79 MHz
fr:     lda $D40B               ; VCOUNT: wait for the frame's top (lines 0..33)
        cmp #17
        bcs fr
        lda #HWC_GR0
        sta $D017               ; COLPF1: title line 40
        lda #40 / 2
gw:     cmp $D40B
        bne gw
        ldx #1
gl:     lda cs_grad,x
        sta $D40A               ; WSYNC
        sta $D017               ; COLPF1: title line 40 + x
        inx
        cpx #16
        bne gl
        sta $D40A               ; the end of line 55
        lda #HWC_VAL
        sta $D017               ; COLPF1: the value (line 80)
        jmp fr

; ANTIC (docs/kb/04-antic-graphics.md; hwd.s dltab's lines): 4 x 8 blank (8..39), mode 7 + LMS (40..55), 6 blank, mode 6 (62..69),
; 8 + 2 blank, CPU (80..87), 2 blank, its detail (90..97), 116 blank (98..213: hwd.s's empty rows), the footer (214..221), JVB
cs_dl:  .byte $70, $70, $70, $70, $47, <CS_SCR, >CS_SCR
        .byte $50, $06, $70, $10, $06, $10, $06
        .res 14, $70
        .byte $30, $06
        .byte $41, <CS_DL, >CS_DL
cs_dl_n = * - cs_dl
        .assert cs_dl_n = 33, error, "cpustop: the display list"
cs_scr: CS6 "RESCUE ON FRACTALUS!", 1
        CS6 " (C) 1985 LUCASFILM ", 3
        CS6 "CPU    ", 0
        CS6 "6502  ", 1
        CS6 "MISSING", 2
        CS6 "       NEEDS 65C816 ", 2
        CS6 " GAME CANNOT START  ", 2
        .assert * - cs_scr = 5 * 20, error, "cpustop: 5 lines of 20"
cs_c02: CS6 "C02", 1                    ; columns 9..11 of the CPU line for a 65C02
cs_grad:
        .byte HWC_GR0, HWC_GR1, HWC_GR2, HWC_GR3, HWC_GR4, HWC_GR5, HWC_GR6, HWC_GR7
        .byte HWC_GR8, HWC_GR9, HWC_GR10, HWC_GR11, HWC_GR12, HWC_GR13, HWC_GR14, HWC_GR15
        .popcpu
.endmacro
