; brf.s - the pilot brief over the first hangar after power-on, bank $2E (linear $2E0000).
;
; The approved mockup (analysis/cockpit-redesign/mock9.py brief(), mock9-brief.png): a dark panel with the text of
; analysis/story/pilot-brief.txt in front of the closed doors and the window struts, at the first bay after power-on only.
; User rules (2026-11-20): it goes for good when the player selects another level (stick / SELECT: at the first bay the game
; restarts into a new bay) or starts the game (START / fire: the doors open); OPTION opens the page as usual and the brief is
; there again after it; a key does nothing to it; if the bay is left any other way (the attract to the title, HELP's demo) it
; is gone for good too: no later bay (the attract restart, a docking, a game over, the demo's end) ever shows it.
;
; Picture (mkbrf.py, build/brfdat.inc): the panel is a band of BR_H lines in draw buffer 2 (BR_BAND, step 512, data columns:
; free at the first bay, used only by the level scroll's compose buffer, the flight and the docking): the closed door's lines
; BR_Y0.. are copied from DR_BUF by the blitter (pillars, score and digits as shown), the panel filled over them, then the text
; is drawn by the CPU through the MEMAC A window, one line a VBI.  A second closed-bay XDL (BR_XDL: DR_BUF, the band, DR_BUF,
; the dashboard tail) shows it: hr_door writes its own XDL every VBI and brf_xdl replaces it while the brief shows.  So the
; door's picture is never touched: the brief goes by showing hr_door's own XDL again.
; Palette: overlay palette 3 entries BR_PAL0.. (5; free in the bay, asserted by mkbrf.py), written every VBI while shown: at
; full strength when no fade runs (FDM 0), scaled by FDS1 while the attract fades the bay out (FDM 3 / 4); during the bay's
; black / fade-in (FDM 1 / 2: the boot's and the return from the options page) the brief is not shown (it appears when done).
;
; The flag: bst is 1 in the module's cart image (car_boot.s / the FujiNet loader unpack it at every power-on); the game's own
; restarts never reload it.  1 = pending, 2 = the first bay is up (armed), 0 = never again.
;
; Entries (JSL from hires.s FAR, A8 X8, DBR = 1; A / X / Y are not kept, DBR and the register sizes are):
;   $2E0000 brf_watch  every VBI (fv_main's start): the bay left / the level changed -> gone for good
;   $2E0003 brf_door   every hr_door VBI (its @show): builds the band; C set = the door's own lists are not started this VBI
;   $2E0006 brf_xdl    every hr_door VBI (its end, after its XDL write): the brief's XDL and colours while it shows
        .p816
        .smart -
        .include "build/hook0syms.inc"  ; H0_CHAIN, H0_DRSTEP, H0_TBREV, H0_VBSX

FDM      = $01EF30              ; hires.s / panel.s: the bay's fade (0 none, 1 black, 2 fading in, 3 fading out, 4 held black)
FDS1     = $01EF32              ; ... the fade-out's scale (0..255)
CH_LAUNCH = $52D0               ; H0_CHAIN: the launch / bay VBI
G_STAGE  = $000201              ; the game's phase: $69 = the bay (hook0.s tube)
G_LEVEL  = $00006D              ; the game's level
TB_DOOR  = $00008A              ; the doors opening (counts down)
G_060B   = $00060B              ; the game's "not the first bay" byte: 0 at the first bay; START sets it before the doors open
        .include "vbxe.inc"             ; VB_* at VBPAGE (assembled for $D6 and $D7: mkreloc.py)
MCTLSH   = $0005FE              ; copy of VB_MCTL in bank 0 (nmi816.inc)
WINDOW   = $007000              ; MEMAC A window, 4K

        .segment "BRF"
        .a8
        .i8
        jmp brf_watch           ; $2E0000
        jmp brf_door            ; $2E0003
        jmp brf_xdl             ; $2E0006

; ---- every VBI: is the first bay still up? (chain $52D0, the stage $69, the doors not opening, the level unchanged)
brf_watch:
        phb
        phk
        plb
        lda bst
        beq @r
        lda f:H0_CHAIN
        cmp #<CH_LAUNCH
        bne @off
        lda f:H0_CHAIN+1
        cmp #>CH_LAUNCH
        bne @off
        lda f:G_STAGE
        cmp #$69
        bne @off
        lda f:TB_DOOR
        ora f:H0_TBREV
        bne @off
        lda bst                 ; at the bay
        cmp #2
        beq @lv
        lda #2                  ; the first bay: armed (from now on any departure ends it)
        sta bst
        lda f:G_LEVEL
        sta blvl
        lda f:G_060B
        sta b60b
        lda #0
        sta bph
        bra @r
@lv:    lda f:G_LEVEL           ; another level selected (in case it ever changes without leaving the bay)
        cmp blvl
        bne @gone
        lda f:G_060B            ; START / fire: the game sets $060B at once ($35 seen), the doors open ~80 VBIs later: gone now
        cmp b60b
        beq @r
        bra @gone
@off:   lda bst                 ; not at the bay: pending (the boot before the bay) stays, armed is gone
        cmp #2
        bne @r
@gone:  lda #0
        sta bst
@r:     plb
        rtl

; ---- every hr_door VBI, at its @show: the band (one blitter list, then one text line a VBI). C set: the door's lists wait.
brf_door:
        phb
        phk
        plb
        lda bst
        cmp #2
        beq :+
        plb
        clc
        rtl
:       lda f:H0_DRSTEP         ; the door being drawn (the boot, the return from the options page): the band afresh when it is
        cmp #2
        beq :+
        lda #0
        sta bph
        bra @no
:       lda bph
        bmi @no                 ; ($FF: ready)
        beq @start
        cmp #1
        bne @line
        lda f:VB_BLIT           ; 1: the list running
        bne @yes
        lda #2
        sta bph
@line:  jsr bline               ; 2 ..: one text line
        inc bph
        lda bph
        cmp #2 + BR_NLINE
        bcc @no
        lda #$FF
        sta bph
        bra @no
@start: lda f:VB_BLIT           ; 0: the door's last list done? (the digits, the score, the triangles)
        bne @no
        jsr memon               ; the XDL and the list into VRAM (one 4K bank), then the list
        lda #$80 | ((BR_XDL >> 12) & $7F)
        sta f:VB_MBANK
        ldx #0
:       lda br_xdl,x
        sta f:WINDOW + (BR_XDL & $FFF),x
        inx
        cpx #BR_NXDL
        bne :-
        ldx #0
:       lda br_list,x
        sta f:WINDOW + (BR_LIST & $FFF),x
        inx
        cpx #BR_NLIST
        bne :-
        jsr memoff
        lda #<BR_LIST
        sta f:VB_BLADR
        lda #>BR_LIST
        sta f:VB_BLADR+1
        lda #^BR_LIST
        sta f:VB_BLADR+2
        lda #1
        BSTART 36
        sta bph
@yes:   plb
        sec
        rtl
@no:    plb
        clc
        rtl

; ---- every hr_door VBI, at its end: the brief's XDL and colours (ready, no black / fade-in running)
brf_xdl:
        phb
        phk
        plb
        lda bst
        cmp #2
        bne @r
        lda bph
        cmp #$FF
        bne @r
        lda f:FDM
        beq @full
        cmp #3
        bcc @r                  ; (1 / 2: black / fading in: the plain door; the brief comes when the fade is done)
        lda f:FDS1
        bra @pal
@full:  lda #$FF
@pal:   sta bsc
        lda #3
        sta f:VB_PSEL
        ldx #0
        ldy #BR_PAL0
@pe:    tya
        sta f:VB_CSEL
        lda br_pal,x
        jsr scl
        sta f:VB_CR
        lda br_pal+1,x
        jsr scl
        sta f:VB_CG
        lda br_pal+2,x
        jsr scl
        sta f:VB_CB
        inx
        inx
        inx
        iny
        cpy #BR_PAL0 + BR_NPAL
        bne @pe
        lda #<BR_XDL            ; (blank ANTIC step 2: into hook0's shadow, after hr_door's: committed at the next VBI's start)
        sta f:H0_VBSX
        lda #>BR_XDL
        sta f:H0_VBSX+1
        lda #^BR_XDL
        sta f:H0_VBSX+2
@r:     plb
        rtl

; A = A * (bsc + 1) / 256 (bsc = 255: A as it is). A8 X8, X / Y kept.
scl:    sta sc0
        lda bsc
        cmp #$FF
        bne :+
        lda sc0
        rts
:       phx
        rep #$20
        .a16
        lda bsc
        and #$00FF
        inc a
        sta scm                 ; the multiplier (1..255)
        lda sc0
        and #$00FF
        sta scw
        lda #0
        ldx #8
@l:     lsr scm
        bcc :+
        clc
        adc scw
:       asl scw
        dex
        bne @l
        xba                     ; the high byte
        sep #$20
        .a8
        plx
        rts

; one text line (bph - 2) into the band: 7 glyph rows, each in its own MEMAC bank (the band's step 512: 8 lines a 4K bank). A8 X8 in / out.
bline:  lda bph
        sec
        sbc #2
        sta bln
        asl a
        tax
        lda br_lx,x
        sta btx
        lda br_lx+1,x
        sta btx+1
        lda br_lt,x
        sta bpt
        lda br_lt+1,x
        sta bpt+1
        ldx bln
        lda br_ly,x
        sta bty
        lda br_lc,x
        sta btc
        jsr memon
        lda #0
        sta bgr
@row:   lda bty                 ; the band's line: its 4K bank, its offset
        clc
        adc bgr
        sta brow
        lsr a
        lsr a
        lsr a
        clc
        adc #(BR_BAND >> 12) & $7F
        ora #$80
        sta f:VB_MBANK
        rep #$30
        .a16
        .i16
        lda brow
        and #$0007
        xba                     ; (row & 7) * 256
        asl a                   ; * 512
        clc
        adc #(WINDOW & $FFFF) + (BR_BAND & $FFF)
        adc btx
        sta bwa                 ; the line's first pixel in the window (bank 0)
        ldy bpt                 ; the string (absolute, this bank)
@gc:    sep #$20
        .a8
        lda a:0,y
        bne :+
        jmp @rowe
:       rep #$20
        .a16
        and #$00FF
        sec
        sbc #32
        sta bgi                 ; (ASCII 32..95: the face's glyphs; mkbrf.py asserts the text uses only these)
        asl a
        asl a
        asl a
        sec
        sbc bgi                 ; * 7
        clc
        adc bgr                 ; + the glyph row (a word: at most 63 * 7 + 6)
        tax
        sep #$20
        .a8
        lda br_font,x
        asl a                   ; bit 5 -> bit 7
        asl a
        sta bgb
        ldx bwa
        lda #6
        sta bgc
@bit:   asl bgb
        bcc :+
        lda btc
        sta f:$000000,x
:       inx
        dec bgc
        bne @bit
        inx                     ; the 7-pixel pitch
        stx bwa
        iny
        bra @gc
        .a8
@rowe:  sep #$30
        .i8
        inc bgr
        lda bgr
        cmp #7
        beq :+
        jmp @row
:       jsr memoff
        rts

; MEMAC A on for the CPU (4K at $7000; the control as found is kept), off again as found. A8.
memon:  lda f:MCTLSH
        sta bms
        lda f:VB_MCTL
        sta bmr
        lda #$78
        sta f:MCTLSH
        sta f:VB_MCTL
        rts
memoff: lda bms
        sta f:MCTLSH
        lda bmr
        sta f:VB_MCTL
        rts

; (data and variables after the code: every reference above is absolute, never direct page)
        .include "build/brfdat.inc"
bst:    .byte 1                 ; 1 pending (the power-on value), 2 the first bay is up, 0 never again
blvl:   .byte 0                 ; the level at the first bay
b60b:   .byte 0                 ; ... and its $060B
bph:    .byte 0                 ; the band: 0 to build, 1 its list running, 2.. the next text line, $FF ready
bsc:    .byte 0                 ; brf_xdl: the colours' scale
sc0:    .byte 0
scm:    .word 0
scw:    .word 0
bln:    .byte 0                 ; bline: the line, its x, y, colour, string
btx:    .word 0
bty:    .byte 0
btc:    .byte 0
bpt:    .word 0
bgr:    .word 0                 ; ... the glyph row, the band's line, the window address, glyph scratch
brow:   .byte 0, 0
bwa:    .word 0
bgi:    .word 0
bgb:    .byte 0
bgc:    .byte 0
bms:    .byte 0                 ; MEMAC A's control as found
bmr:    .byte 0
