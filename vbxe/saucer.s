; saucer.s - the attacking saucer at 2x (bank 7, $070000; art: saucer.py).
;
; The game shows the saucer as player 3, drawn in its VBI ($50D1 -> $4293):
; class $6A (0..$1F shown; negative: none), tilt $2822 (0..8), shape index
; tilt + 9 * class (classes 0..7; $0C..$14: $48, $15..$1F: $49), first row
; $286F (P3 row $286F + $1E), left edge HPOSP3 $2870, sparkle while $2826 =
; 0 (rows ANDed with RANDOM), colour $D9. mkpatch.py drops its P3 store in
; the view ($437C), so only the overlay shows it (the LR scope copy, P3
; rows $71.., stays).
;
; hires.s hr_fend calls this at the frame end with the frame's list in the
; MEMAC window: one BCB of the list tail (after the background copy, before
; the pillars) is a no-op from genhr.py (one padding pixel onto itself);
; when the saucer is shown it becomes a transparent copy (mode 1) of the
; sprite for its class and tilt from VRAM (saucer.py packs them into the
; line padding of draw buffers 0-1; uploaded here on the first call) to the
; game's position, clipped to the view (HR_FVIEW lines from buffer line HR_FOFF). The view:
; x = 2 * HPOS - XLO,
; line = P3 row - $32 (+ HR_FOFF).
;
; In: A16/X16, A = the list's 4K bank (VB_MBANK value), X = the BCB's
; offset in the window, MEMAC on. DBR, D and P kept.
        .p816
        .include "build/hr.inc"

        .include "vbxe.inc"             ; VB_* at VBPAGE (assembled for $D6 and $D7: mkreloc.py)
VCOUNT    = $00D40B
WIN       = $007000             ; MEMAC A window (4K)

G_ON      = $00004A             ; saucer active (0: none)
G_CLS     = $00006A             ; distance class (0..$1F shown)
G_TILT    = $002822             ; tilt 0..8
G_SPARK   = $002826             ; 0: sparkle (rows ANDed with RANDOM)
G_ROW     = $00286F             ; the shape's first row - $1E (P3 row)
G_HPOS    = $002870             ; HPOSP3

P3ROW     = $1E                 ; P3 row = $286F + P3ROW
VIEWROW   = $32                 ; P3 row of view line 0
PALVC     = 112                 ; palette writes only below this VCOUNT (the
                                ; VBI, at 124, writes palette 1 too)

        .segment "SAUCER"
        .a16
        .i16
        brl saucer              ; $070000: the frame-end call (hires.s hr_fend)
; $070003: the sprites in VRAM are stale (the doors / the level scroll / the docking store write packed data over the
; draw buffers' line padding, hires.s hr_tube / hr_appr call this): upload them again on the next flight frame.
; Any register size in; P kept.
inval:  php
        sep #$20
        .a8
        lda #0
        sta f:$070000 + upl
        plp
        .a16
        rtl
saucer: php                     ; (the clearance bars' BCBs, panel.s pbars, are gone from
                                ; the flight view: they come back in the HUD)
        phb
        phk
        plb
        sep #$20
        .a8
        sta lbk
        stx bofs
        lda upl                 ; the sprites into VRAM, once
        bne :+
        jsr upload
        lda lbk                 ; the list's bank back in the window
        sta f:VB_MBANK
        lda #1
        sta upl
        stz palok
:       inc frm
        jsr place
        bcs @x                  ; not shown: no colours either
        lda frm                 ; colours: once, then every 8 frames (the rim
        and #7                  ; lights alternate)
        beq :+
        lda palok
        bne :++
:       jsr pal
:       jsr setbcb
@x:     plb
        plp
        rtl

; ------------------------------------------------------------ upload
; every sprite row to its VRAM address (rows SC_STEP apart; a row never
; crosses a 4K bank: the padding of one buffer line). A8, X16.
upload: rep #$10
        .i16
        ldy #0                  ; Y = pixel index in sc_pix
        stz spr
@s:     ldx spr
        lda sc_va0,x
        sta va
        lda sc_va1,x
        sta va+1
        lda sc_va2,x
        sta va+2
        lda sc_h,x
        sta h
@r:     ldx spr
        lda sc_w,x
        sta cnt
        lda va+1                ; 4K bank = address bits 12-19
        lsr a
        lsr a
        lsr a
        lsr a
        sta tmp
        lda va+2
        asl a
        asl a
        asl a
        asl a
        ora tmp
        ora #$80
        sta f:VB_MBANK
        rep #$20
        .a16
        lda va
        and #$0FFF
        tax
        sep #$20
        .a8
@b:     lda sc_pix,y
        sta f:WIN,x
        iny
        inx
        dec cnt
        bne @b
        rep #$21                ; next row: + SC_STEP
        .a16
        lda va
        adc #SC_STEP
        sta va
        sep #$20
        .a8
        bcc :+
        inc va+2
:       dec h
        bne @r
        inc spr
        lda spr
        cmp #SC_N
        bne @s
        rts

; ------------------------------------------------------------ colours
; palette 1 entries SC_PAL.. from sc_rgb; the two rim light sets alternate
; bright / dim (a quarter) every 8 frames. Only at a VCOUNT clear of the
; VBI (its hr_calc / cockpit / pilot code selects palette entries too): too
; late in the frame, palok = 0 and the next frame tries again; after 8 such
; frames in a row it waits for the next frame's top.
pal:    rep #$10
        .i16
        lda f:VCOUNT
        cmp #PALVC
        bcc @go
        inc pskip
        lda pskip
        cmp #8
        bcs :+
        stz palok
        rts
:       lda f:VCOUNT
        cmp #PALVC
        bcs :-
@go:    stz pskip
        lda #1
        sta f:PV_PSEL
        ldx #0
        lda #SC_PAL
@p:     sta f:PV_CSEL
        pha
        cmp #SC_LIGHTA
        beq @la
        cmp #SC_LIGHTB
        beq @lb
@full:  lda sc_rgb,x
        sta f:PV_CR
        lda sc_rgb+1,x
        sta f:PV_CG
        lda sc_rgb+2,x
        jsl PV_CB
@nx:    inx
        inx
        inx
        pla
        inc a
        cmp #SC_PAL + SC_NCOL
        bne @p
        lda #1
        sta palok
        rts
@la:    lda frm
        and #8
        bne @full
        bra @dim
@lb:    lda frm
        and #8
        beq @full
@dim:   lda sc_rgb,x
        lsr a
        lsr a
        sta f:PV_CR
        lda sc_rgb+1,x
        lsr a
        lsr a
        sta f:PV_CG
        lda sc_rgb+2,x
        lsr a
        lsr a
        jsl PV_CB
        bra @nx

; ------------------------------------------------------------ placement
; carry set: nothing to draw. Else src (24 bits), dx / dy (view), w, h. A8, X16.
place:  rep #$10
        .i16
        bra @go
@no:    sec                     ; (in reach of the tests below)
        rts
@go:
        lda f:G_ON
        beq @no
        lda f:G_CLS
        cmp #$20                ; (negative: not shown either)
        bcs @no
        sta cls
        lda f:G_SPARK           ; sparkle: every other frame
        bne :+
        lda frm
        lsr a
        bcs @no
:       lda cls
        cmp #$15
        bcc :+
        lda #73                 ; $49
        bra @idx
:       cmp #$0C
        bcc :+
        lda #72                 ; $48
        bra @idx
:       cmp #9                  ; class 0..4, 5 (5-6), 6 (7-8), 7 (9-$0B)
        bcc :+
        lda #7
        bra @k
:       cmp #7
        bcc :+
        lda #6
        bra @k
:       cmp #5
        bcc @k
        lda #5
@k:     sta tmp                 ; index = tilt + 9 * k
        asl a
        asl a
        asl a
        clc
        adc tmp
        sta tmp
        lda f:G_TILT
        cmp #9
        bcs @no
        clc
        adc tmp
@idx:   sta idx
        rep #$20
        .a16
        and #$00FF
        tax
        sep #$20
        .a8
        lda sc_va0,x
        sta src
        lda sc_va1,x
        sta src+1
        lda sc_va2,x
        sta src+2
        lda sc_w,x
        sta w
        stz w+1
        lda sc_h,x
        sta h
        stz h+1
        lda sc_x0,x             ; x = 2 * HPOS - XLO + x0 (x0 signed)
        sta tmp
        lda sc_y0,x             ; line = row + P3ROW - VIEWROW + y0
        sta tmp+1
        rep #$20
        .a16
        lda f:G_HPOS
        and #$00FF
        asl a
        sec
        sbc #HR_XLO
        sta dx
        lda tmp
        and #$00FF
        cmp #$0080
        bcc :+
        ora #$FF00
:       clc
        adc dx
        sta dx
        lda f:G_ROW
        and #$00FF
        sec
        sbc #VIEWROW - P3ROW    ; (negative above the view)
        sta dy
        lda tmp+1
        and #$00FF
        cmp #$0080
        bcc :+
        ora #$FF00
:       clc
        adc dy
        sta dy
        ; clip the top: skip -dy rows of the sprite
        lda dy
        bpl @bot
        eor #$FFFF
        inc a                   ; n = -dy
        cmp h
        bcs @none16
        sta tmp
        lda h
        sec
        sbc tmp
        sta h
        lda tmp                 ; src += n * SC_STEP (512)
        xba
        asl a
        jsr addsrc
        stz dy
@bot:   lda dy                  ; the bottom: the view's lines
        cmp #HR_FVIEW
        bcs @none16
        clc
        adc h
        cmp #HR_FVIEW + 1
        bcc @lft
        lda #HR_FVIEW
        sec
        sbc dy
        sta h
@lft:   lda dx                  ; the left edge
        bpl @rgt
        eor #$FFFF
        inc a
        cmp w
        bcs @none16
        sta tmp
        lda w
        sec
        sbc tmp
        sta w
        lda tmp
        jsr addsrc
        stz dx
@rgt:   lda dx                  ; the right edge
        cmp #HR_W
        bcs @none16
        clc
        adc w
        cmp #HR_W + 1
        bcc @ok
        lda #HR_W
        sec
        sbc dx
        sta w
@ok:    sep #$20
        .a8
        clc
        rts
        .a16
@none16:
        sep #$20
        .a8
@none:  sec
        rts

        .a16
addsrc: clc                     ; src (24 bits) += A
        adc src
        sta src
        sep #$20
        .a8
        bcc :+
        inc src+2
:       rep #$20
        .a16
        rts
        .a8

; ------------------------------------------------------------ the BCB
; source, destination (the buffer: the template's dest - (SC_STEP - 1)),
; width and height; the template's steps (SC_STEP, 1) and mode (1:
; transparent, chained) stay. A8, X16.
setbcb: ldx bofs
        lda src
        sta f:WIN+0,x
        lda src+1
        sta f:WIN+1,x
        lda src+2
        sta f:WIN+2,x
        rep #$20
        .a16
        lda dy                  ; offset = (HR_FOFF + dy) * 512 + dx (< 64K: dy < HR_FVIEW)
        xba
        asl a
        clc
        adc dx
        clc
        adc #HR_FOFF * SC_STEP
        sta tmp
        lda f:WIN+6,x           ; dest = the template's dest - 511 (its low 9
        sec                     ; bits are $1FF: no borrow) + offset
        sbc #SC_STEP - 1
        clc
        adc tmp
        sta f:WIN+6,x
        sep #$20
        .a8
        lda f:WIN+8,x
        adc #0
        sta f:WIN+8,x
        lda w                   ; width - 1 (w <= 64), height - 1
        dec a
        sta f:WIN+12,x
        lda #0
        sta f:WIN+13,x
        lda h
        dec a
        sta f:WIN+14,x
        rts

; ------------------------------------------------------------ variables
lbk:    .byte 0                 ; the list's 4K bank
bofs:   .word 0                 ; the BCB's offset in the window
upl:    .byte 0                 ; 1: the sprites are in VRAM
palok:  .byte 0                 ; 1: the colours were written
pskip:  .byte 0                 ; pal: frames skipped in a row (too late)
frm:    .byte 0                 ; frame counter
cls:    .byte 0
idx:    .byte 0
spr:    .word 0
cnt:    .byte 0
tmp:    .word 0
va:     .res 3
src:    .res 3
dx:     .word 0
dy:     .word 0
w:      .word 0
h:      .word 0

; ------------------------------------------------------------ sprites
        .include "build/saucer.inc"     ; (after the code: saucer at $070000)
