; pilot.s - the rescued pilot at 2x, in bank 5 at $050000 (the launchers and
; mkstate_hr.py copy build/pilot.bin there). The game's walk routine ($7952)
; calls $79EB once per walk frame to draw the 1x figure; mkpatch.py turns
; $79EB into a native call of pdraw (JSL $050000, A16/X16), which draws the
; figure into the shown overlay buffer instead: the 24 x 36 frames of
; pilot.py, sampled with the game's own step ($50/$51, source pixels per
; screen pixel, 8.8) at twice the resolution, so the figure keeps the game's
; size, position and animation. The 1x figure is no longer drawn.
;
; The overlay is static during the rescue (no buffer flips): before drawing,
; the rectangle saved under the last figure is put back, then the new one is
; saved. A save older than 8 VBIs is dropped (the buffer may have been redrawn).
        .p816
        .include "build/hr.inc"
        .include "build/hook0syms.inc"
        .include "build/hrsyms.inc"     ; HR_HUD: hires.s hr_hud, the shown buffer's HUD blitter list
        .include "hw.inc"               ; HW_VMINOR: the VBXE core's revision, read at boot (hwd.s)

; RC1 (2026-11-25): the figure's scaling by the blitter's raycasting container (pbfig, segment PBLT) on a VBXE core >= 1.27,
; the CPU's pplot otherwise. make PILOTBLT=auto (0, default): by the core's revision; =force (1): always the blitter path (test
; carts for a 1.27 core: on 1.26 the figure is missing); =off (2): always pplot.
.ifndef PILOTBLT
PILOTBLT = 0
.endif

MCTLSH    = $0005FE             ; copy of VB_MCTL (nmi816.inc)
HDRAW     = $0005FF             ; hook0: overlay buffer being drawn
        .include "vbxe.inc"             ; VB_* at VBPAGE (assembled for $D6 and $D7: mkreloc.py)
SBLK      = $01D2FF             ; hires.s SB_LOCK (bank 1): non-zero = the VBI starts no window copy
PS_FRM    = $01D2FE             ; hires.s PS_FRM: non-zero = a flight frame was drawn since (pinval drops the saves)
WIN       = $007000             ; MEMAC A window (4K)
TAB       = $018000             ; Atari colour -> R [256], G [256], B [256]

G_X       = $00003F             ; the game's pilot: x (1x column)
G_Y       = $000040             ; ... its top (1x, $97 - y = playfield row + 1)
G_STEP    = $000050             ; ... scale step (8.8, $50 low, $51 high)
G_MIRR    = $0028DF             ; ... 12: frames 0-3 mirrored
G_FRAME   = $00291F             ; ... walk frame 0-7 (0-3 and again)
G_PF0     = $0000DD             ; landscape colours (the game's DLI $4A0B):
G_PF1     = $0000DA             ; COLPF0, COLPF1, COLPF2
G_PF2     = $0000DB
G_TICK    = $00062D             ; counts VBIs

FRAME_N   = PIL_W * PIL_H
TSAVE     = $4000               ; bank 5: the DB_IMG window pixels under the figure's part below the view (ttri; <= 41 x 48)
P2OFF     = 175                 ; palette 2 entry of the figure's colour code c: P2OFF + c (DB_IMG is palette 2; palette 1's
                                ; PIL_PAL + c cannot be mirrored at + 128: 160 + 128 > 255). 175.. are free in flight: the
                                ; dashboard's entries are < 118, the pillars 118..134, the door camera 102..128, the window's
                                ; landscape mirror 129..174, the objects 224..245 (objs.s pal); the tube / bay (135..230) rewrites
                                ; its entries every VBI of its phase
SAVEBUF   = $3000               ; bank 5: the pilot's saved rectangle (< $4000;
                                ; the step >= $80: at most 48 x 72); RC2: only for a rectangle bigger than PS_N (CPU fallback)
PS_BUF    = HR_PSBUF            ; RC2 (genhr.py): VRAM, the saved rectangle (rows of srw bytes, at most PS_N bytes) ...
PS_N      = HR_PSN
PS_L      = HR_PSL              ; ... and its two BCBs: R (PS_BUF -> the buffer), S (the buffer -> PS_BUF)
PS_LB     = (PS_L >> 12) | $80  ; MEMAC bank select of both
PS_R      = WIN + (PS_L & $FFF) ; R in the window (S at + 21)
.ifndef PSCHK
PSCHK     = 0                   ; 1: test builds only: the CPU checks every blitter save / restore (pschk, counters pscn)
.endif
G_FROW    = $00292F             ; the face: the row being composed (playfield row)
G_FTOP    = $002930             ; ... its first playfield row
G_FBYTE   = $002931             ; ... its first byte in the row (4 pixels each)
G_FBUF    = $00008F             ; ... the composed row, 17 bytes (2 bpp)
G_STPH    = $000089             ; stars: >= 4 while they fly by (2: the approach)
G_DL      = $000201             ; the game's display list, high byte ($6A: stars)
G_STCOL   = $0002C0             ; the stars' colour (COLPM0 shadow)
PM        = $000C00             ; players 0-3 (PMBASE $0800, single line)
COLPM0    = $00D012
RANDOM    = $00D20A
ST_ROW0   = $32                 ; the stars: player rows $32.. (view line 0..)
DCX0      = 271                 ; the door camera (frame included; dash.py: the ENEMY / PILOT screen's MX0 = 272, 1 px
DCY0      = 0                   ; outside it), in DB_IMG (dashboard rows 0..): left, top; it rises out of that screen,
DCW       = DW + 2              ; its bottom edge on dashboard row DCY0 + DCH - 1 = 33 (above the screen's hinges, rows 34..37)
DCH       = DH + 2
DSAVE     = $D400               ; bank 5: DB_IMG under the camera (DCW x DCH), kept while it is up
WBUF      = $E000               ; bank 5: the camera's image being composed (DCW x DCH, frame included)
DSTLOG    = 3                   ; log2(DSTEPS): dheight divides by shifting
DSTEPS    = 1 << DSTLOG         ; the rise / the lowering: steps, one a VBI
colsrc    = $D200               ; bank 5: per output column: source x (pplot, 256)
DIDLE     = 12                  ; door camera: VBIs after a burst until the arm goes down
DBACK     = 3                   ; ... wait frames after a knock until the fist is drawn back
G_TER     = $0000DC             ; the game's terrain colour
G_HL      = $00292A             ; the alien's frame: left hand, right hand,
G_HR      = $00292B             ; face (1-7; face $0C.. mirrored)
G_FACE    = $00292C
AL_BANK   = 6                   ; alien.py's art
G_VCNT    = $000014             ; counted by the flight VBI ($5025; the game sets it too)
MASK      = $C000               ; bank 5: the 1x pixels the figure covers
MSTR      = 64                  ; ... per row (1x columns, < 64)
G_ROWLO   = $00073D             ; the game's playfield row addresses (buffer A)
G_ROWHI   = $000793
ST_IDX    = 140                 ; palette 3 entry of the dots (approach XDL)
ST_N      = 40                  ; the stars (depth field)
ST_LINES  = HR_APLN + 40      ; step 2: the star field's lines: the picture's, then the 40 rows of the dashboard's window triangles
ST_MAX    = 400                 ; dot pixels remembered for the erase:
stbank    = $B000               ; ... their 4K bank (bank 5)
stofs     = $B200               ; ... and offset in the window
stxs      = $B520               ; the star field: x (overlay), ST_N words
stys      = stxs + 2 * ST_N     ; ... line (8.8)
stl       = stys + 2 * ST_N     ; ... depth 0-2, ST_N bytes
.assert stofs + 2 * ST_MAX <= stxs && stl + ST_N <= $B600, error, "star field: bank 5 $B520-$B5FF"
.ifndef ST_SHOWPM
ST_SHOWPM = 0                   ; 1: leave the game's players visible (calibration)
.endif

        .segment "PILOT"
        .a16
        .i16
        jmp pdraw               ; $050000: the walking pilot ($79EB)
        jmp frow                ; $050003: the alien's face, a row ($7E2B)
        jmp stars               ; $050006: the stars before the approach ($685E)
        jmp door                ; $050009: the knocking loop ($775A, the door camera)
        jmp dknock              ; $05000C: a knock ($77AF)
        jmp dshut               ; $05000F: the door opens ($772A)
        jmp dwait               ; $050012: a frame of the wait between knocks ($77B4)
        jmp dlost               ; $050015: the pilot lost ($7783 -> ddie; $766F -> dthrow)
        jmp dthrow              ; $050018: the systems on, the alien outside ($7679)
        jmp ahook               ; $05001B: the alien's break / kill, once per VBI ($7A75 stub)

pdraw:  phb
        phk
        plb                     ; DBR = 5
        sep #$20
        .a8
        rep #$10
        .i16
        jsr pinval              ; RC2: no save survives a flight frame (the next rescue never pastes a stale rectangle)
        jsr ppal
        jsr pgeom
        lda #$78                ; MEMAC A on ($7000, CPU)
        sta f:MCTLSH
        sta f:VB_MCTL
        jsr prest               ; RC2: the last rectangle back and the new one saved: two BCBs queued (or the CPU, too big)
        jsr psave
        jsr psgo                ; ... started as one list (the restore first) ...
        jsr mclear              ; ... while the CPU clears MASK (bank 5)
        jsr pswait              ; ... and done before the figure is drawn
.if PILOTBLT = 2
        jsr pplot
.else
        jsr pfig                ; pplot, or the blitter path (pbfig: core >= 1.27)
.endif
        jsr pcut
        jsr phud                ; the HUD in front of the figure again
        jsr ttri                ; the part below the view: DB_IMG's window triangles
        lda #0
        sta f:MCTLSH
        sta f:VB_MCTL
        rep #$30
        .a16
        plb
        rtl

; ------------------------------------------------------------------ colours
; palette 1 entries PIL_PAL + 1..8 from the game's colours (pilot.py codes)
        .a8
        .i16
ppal:   lda xart+1              ; the thrown pilot (wthrow): the colours of
        beq :+                  ; his last walk frame (the game changes
        rts                     ; them when the systems come on)
:       lda #1
        sta f:PV_PSEL
        lda f:G_PF2
        ldy #1
        jsr pent
        lda f:G_PF1
        ldy #2
        jsr pent
        lda f:G_PF0
        ldy #3
        jsr pent
        lda f:G_PF0
        jsr lumdn
        ldy #4
        jsr pent
        lda f:G_PF2
        jsr lumdn
        ldy #5
        jsr pent
        lda f:G_PF2
        jsr lumup
        ldy #6
        jsr pent
        lda f:G_PF1
        jsr lumup
        ldy #7
        jsr pent
        lda f:G_PF2             ; the visor: the helmet's hue, dark
        and #$F0
        ora #$02
        ldy #8
        jsr pent
        ldx #0                  ; the ground (the thrown pilot's shadow) from the terrain ($DC)
:       txa
        clc
        adc #24
        tay
        lda dglum,x
        sta ldelta
        lda f:G_TER
        jsr lumx
        phx
        jsr pent
        plx
        inx
        cpx #4
        bne :-
        lda #4                  ; the alien (alien.py): COLPF0 + 4,
        sta ldelta              ; COLPF2 + 8, a white glint, COLPF1 + 2
        lda f:G_PF0
        jsr lumx
        ldy #28
        jsr pent
        lda #8
        sta ldelta
        lda f:G_PF2
        jsr lumx
        ldy #29
        jsr pent
        lda #$0E
        ldy #30
        jsr pent
        lda #2
        sta ldelta
        lda f:G_PF1
        jsr lumx
        ldy #31
        jsr pent
        rts

dglum:  .byte 0, <-2, 2, <-3    ; ground, darker, lighter, shadow

; entry PIL_PAL + Y := Atari colour A
pent:   pha
        tya
        clc
        adc #PIL_PAL
        sta f:PV_CSEL
        pla
        rep #$20
        .a16
        and #$00FF
        tax
        sep #$20
        .a8
        lda f:TAB,x
        sta f:PV_CR
        lda f:TAB+256,x
        sta f:PV_CG
        lda f:TAB+512,x
        jsl PV_CB
        jmp pent2               ; (and the same colour in palette 2, for the window triangles)

lumdn:  pha                     ; luminance - 4 (down to 0)
        and #$0F
        sec
        sbc #4
        bcs :+
        lda #0
:       sta tmp
        pla
        and #$F0
        ora tmp
        rts

lumx:   pha                     ; luminance + ldelta (signed), 0 .. 15
        and #$0F
        clc
        adc ldelta
        bpl :+
        lda #0
:       cmp #$10
        bcc :+
        lda #$0F
:       sta tmp
        pla
        and #$F0
        ora tmp
        rts

ldelta: .byte 0

lumup:  pha                     ; luminance + 4 (up to 15)
        and #$0F
        clc
        adc #4
        cmp #$10
        bcc :+
        lda #$0F
:       sta tmp
        pla
        and #$F0
        ora tmp
        rts

; ------------------------------------------------------------------ geometry
; The game's 1x figure ($79EB): n = the steps of $600 (half the width) until
; a borrow, the first figure column $3F - n + 1, the first figure row $40 - 1
; (playfield row $98 - $40). In the overlay: x = 2 * column - XLO, line =
; 2 * (row - 1). Columns until the source x reaches PIL_W, rows PIL_H.
pgeom:  rep #$20
        .a16
        lda f:G_STEP
        cmp #$0080              ; (never below 1/2: bounded loops and sizes;
        bcs :+                  ; the game's walk ends at $100)
        lda #$0080
:       sta step
        lda #$0600
        ldx #0
:       inx
        sec
        sbc step
        bcs :-
        stx tmp16
        lda f:G_X
        and #$00FF
        sec
        sbc tmp16
        inc a
        sta col0                ; (the figure's first 1x column)
        asl a
        sec
        sbc #HR_XLO
        sta ox
        lda f:G_Y
        and #$00FF
        sta tmp16
        lda #$97
        sec
        sbc tmp16
        inc a
        sta row0                ; (its first playfield row)
        dec a
        asl a
        sta oy
        lda #0                  ; output columns
        ldx #0
:       inx
        clc
        adc step
        cmp #PIL_W * 256
        bcc :-
        stx w2
        lda #0                  ; output rows
        ldx #0
:       inx
        clc
        adc step
        cmp #PIL_H * 256
        bcc :-
        stx h2
; the visible part of ox, oy, w2, h2 (the view: lines 0..HR_FVIEW - 1,
; x 0..HR_W - 1) and the shown buffer; A16 in, A8 out
        .a16
prect:  stz rw
        lda ox
        bpl :+
        lda #0
:       sta rx0
        lda ox
        clc
        adc w2
        bmi @none
        cmp #HR_W
        bcc :+
        lda #HR_W
:       sec
        sbc rx0
        beq @none
        bmi @none
        sta rw
        lda oy                  ; view lines -HR_FOFF .. HR_FVIEW - 1: the top band above the view (buffer lines 0..) is drawn too
        clc
        adc #HR_FOFF
        bpl :+
        lda #0
:       sec
        sbc #HR_FOFF
        sta ry0
        lda oy
        clc
        adc h2
        clc
        adc #HR_FOFF
        bmi @none
        cmp #HR_FVIEW + HR_FOFF
        bcc :+
        lda #HR_FVIEW + HR_FOFF
:       sec
        sbc #HR_FOFF
        sec
        sbc ry0
        beq @none
        bmi @none
        sta rh
        bra @buf
@none:  stz rw
        stz rh
@buf:   sep #$20
        .a8
        lda #0                  ; (B = 0: TAX; after @none B was $FF)
        xba
        lda f:HDRAW             ; shown: the buffer before the one being drawn
        clc
        adc #HR_NBUF - 1
        and #HR_NBUF - 1
        tax
        lda bufbank,x
        sta cbase
        rts

; MEMAC bank for view line A (16-bit, A16; buffer line HR_FOFF + A) of the buffer at 4K bank `base`;
; returns A = the line's offset in the window ((line & 7) * HR_STEP), A16
        .a16
setln:  clc
        adc #HR_FOFF            ; (flight: the landscape's lines start at buffer line HR_FOFF)
        pha
        lsr a
        lsr a
        lsr a
        clc
        adc base16
        sep #$20
        .a8
        ora #$80
        sta f:VB_MBANK
        rep #$20
        .a16
        pla
        and #7
        xba
        asl a                   ; * 512
        rts
        .a8

; ------------------------------------------------------------------ save / restore
; RC2 (2026-11-25): by the blitter on every core (two plain mode 0 BCBs, no 1.27 feature) through VRAM PS_BUF (genhr.py) when the
; rectangle fits PS_N bytes (always in the game's walk: step >= $100, at most 24 x 36), else by the CPU into SAVEBUF as before
; (smode says where the last save is). prest / psave only write their BCB in full (PS_L: R = PS_BUF -> the buffer, S = the buffer
; -> PS_BUF, rows of srw bytes) and queue it (psq); psgo starts the queue as one list, R (NEXT) then S, so the restore is done
; before the save reads the buffer; pswait waits for its end, before anything draws into the buffer. SBLK is held from before the
; idle check until the list is done (phud's rule: the VBI starts nothing meanwhile). Same validity rules as before (svalid, a save
; older than 8 VBIs is dropped). A8 X16, MEMAC on, DBR = 5.
.assert (PS_L >> 12) = ((PS_L + 41) >> 12) && (PS_L >> 8) = ((PS_L + 21) >> 8), error, "PS_L: one 4K bank, R and S in one page"
.assert (HR_HB0 & $FFFF) = 0 && (HR_HBSTEP & $FFFF) = 0 && HR_FOFF + HR_FVIEW <= 128 && HR_STEP = 512, error, "psadr: 64K buffers"
.assert PS_N >= PIL_W * PIL_H, error, "PS_N: the walk's rectangle at step $100"
prest:  lda svalid
        bne :+
        rts
:       stz svalid
        lda f:G_TICK
        sec
        sbc stick
        cmp #9
        bcc :+
        rts                     ; too old: that buffer may have been redrawn
:       lda smode
        bne @blt
        lda sbase               ; the CPU's save (SAVEBUF: a rectangle bigger than PS_N)
        sta base
        stz base+1              ; (the saved rectangle's buffer)
        rep #$20
        .a16
        lda srx0
        sta cx
        lda sry0
        sta cy
        lda srh
        sta cnt
        ldy #0
@row:   lda cy
        jsr setln
        clc
        adc cx
        tax
        sep #$20
        .a8
        lda srw
        sta cntx
:       lda SAVEBUF,y
        sta f:WIN,x
        inx
        iny
        dec cntx
        bne :-
        rep #$20
        .a16
        inc cy
        dec cnt
        bne @row
        sep #$20
        .a8
        rts
@blt:   lda #PS_LB              ; R: PS_BUF (rows of srw) -> the saved rectangle's buffer (rows of HR_STEP)
        sta f:VB_MBANK
        lda srw
        sta psw
        lda srh
        sta psh
        ldx #0
        jsr pscom
        lda #^PS_BUF
        sta f:PS_R + 2
        lda sbase               ; (the buffer's 64K bank)
        lsr a
        lsr a
        lsr a
        lsr a
        sta f:PS_R + 8
        rep #$20
        .a16
        lda #PS_BUF & $FFFF
        sta f:PS_R
        lda srw
        and #$00FF
        sta f:PS_R + 3          ; source_step_y
        lda #HR_STEP
        sta f:PS_R + 9          ; dest_step_y
        lda srx0
        sta cx
        lda sry0
        jsr psadr
        sta f:PS_R + 6
.if PSCHK
        lda srx0                ; (the check's copy of the rectangle)
        sta pkx0
        lda sry0
        sta pky0
        lda srw
        sta pkw
        lda srh
        sta pkhr
        lda sbase
        sta pkb
.endif
        sep #$20
        .a8
        lda psq
        ora #1
        sta psq
        rts

psave:  lda rw
        bne :+
        rts                     ; nothing visible
:       lda cbase
        sta sbase
        lda rw
        sta srw
        lda rh
        sta srh
        rep #$20
        .a16
        lda rx0
        sta srx0
        lda ry0
        sta sry0
        lda rw                  ; does it fit PS_BUF?
        sta mula
        lda rh
        sta mulb
        jsr umul
        lda mulr
        cmp #PS_N + 1
        bcc @blt
        sep #$20
        .a8
        jsr psgo                ; too big: the CPU, after a restore the blitter may have queued
        jsr pswait
        lda cbase
        sta base
        stz base+1
        rep #$20
        .a16
        lda rx0
        sta cx
        lda ry0
        sta cy
        lda rh
        and #$00FF
        sta cnt
        ldy #0
@row:   lda cy
        jsr setln
        clc
        adc cx
        tax
        sep #$20
        .a8
        lda rw
        sta cntx
:       lda f:WIN,x
        sta SAVEBUF,y
        inx
        iny
        dec cntx
        bne :-
        rep #$20
        .a16
        inc cy
        dec cnt
        bne @row
        sep #$20
        .a8
        stz smode
        bra @ok
        .a16
@blt:   sep #$20                ; S: the visible rectangle of the shown buffer (rows of HR_STEP) -> PS_BUF (rows of rw)
        .a8
        lda #PS_LB
        sta f:VB_MBANK
        lda rw
        sta psw
        lda rh
        sta psh
        ldx #21
        jsr pscom
        lda cbase
        lsr a
        lsr a
        lsr a
        lsr a
        sta f:PS_R + 21 + 2
        lda #^PS_BUF
        sta f:PS_R + 21 + 8
        rep #$20
        .a16
        lda rx0
        sta cx
        lda ry0
        jsr psadr
        sta f:PS_R + 21
        lda #HR_STEP
        sta f:PS_R + 21 + 3     ; source_step_y
        lda #PS_BUF & $FFFF
        sta f:PS_R + 21 + 6
        lda rw
        and #$00FF
        sta f:PS_R + 21 + 9     ; dest_step_y
        sep #$20
        .a8
        lda psq
        ora #2
        sta psq
        lda #1
        sta smode
@ok:    lda f:G_TICK
        sta stick
        lda #1
        sta svalid
        rts

; the BCB at PS_R + X (X = 0: R, 21: S): the fields R and S share; psw x psh bytes, steps x 1, copied as they are (mode 0, AND $FF,
; XOR 0), control 0 = the list's end (psgo sets R's NEXT when S follows). The MEMAC bank is PS_LB. A8 X16.
        .a8
pscom:  lda #1
        sta f:PS_R + 5,x        ; source_step_x
        sta f:PS_R + 11,x       ; dest_step_x
        lda psw
        dec a
        sta f:PS_R + 12,x       ; blt_width - 1
        lda psh
        dec a
        sta f:PS_R + 14,x       ; blt_height - 1
        lda #$FF
        sta f:PS_R + 15,x       ; and
        lda #0
        sta f:PS_R + 13,x       ; (width bit 8)
        sta f:PS_R + 16,x       ; xor
        sta f:PS_R + 17,x       ; collision mask
        sta f:PS_R + 18,x       ; zoom
        sta f:PS_R + 19,x       ; pattern
        sta f:PS_R + 20,x       ; control
        rts

; A16: the offset in its 64K buffer of view line A, column cx (buffer line HR_FOFF + A < 128, rows of HR_STEP)
        .a16
psadr:  clc
        adc #HR_FOFF
        xba                     ; * 256 (the line's high byte is 0)
        asl a                   ; * 512
        clc
        adc cx
        rts
        .a8

; a flight frame was drawn since the last walk frame (hires.s hr_fend sets PS_FRM): the buffers were redrawn / flipped, and the
; window triangles copied again, so neither save (svalid: the overlay, tsvalid: DB_IMG's triangles) may be put back. This replaces
; trusting the 8-bit VBI age alone, which wraps (a save from an earlier rescue could look 0..8 VBIs old). A8 X16.
        .a8
pinval: lda f:PS_FRM
        beq :+
        lda #0
        sta f:PS_FRM
        stz svalid
        stz tsvalid
:       rts

; start the queued BCBs (psq) as one list: R, then S; SBLK held until pswait. A8 X16.
psgo:   lda psq
        bne :+
        rts
:       lda #PS_LB
        sta f:VB_MBANK
        lda psq
        cmp #3
        bne :+
        lda #$08                ; R: NEXT (mode 0): on to S
        sta f:PS_R + 20
:       lda f:SBLK              ; (a main-code start sequence: SBLK from before the idle check)
        inc a
        sta f:SBLK
:       lda f:VB_BLIT
        bne :-
        lda psq
        lsr a
        lda #<(PS_L + 21)       ; S alone, or R first
        bcc :+
        lda #<PS_L
:       sta f:VB_BLADR
        lda #>PS_L
        sta f:VB_BLADR + 1
        lda #^PS_L
        sta f:VB_BLADR + 2
.if PSCHK
        lda psq                 ; (the check: what ran)
        sta pkq
.endif
        lda #1
        BSTART 30
        stz psq
        sta psrun
        rts

; the list psgo started is done (then SBLK released). A8 X16.
pswait: lda psrun
        bne :+
        rts
:       stz psrun
:       lda f:VB_BLIT
        bne :-
        lda f:SBLK
        dec a
        sta f:SBLK
.if PSCHK
        jmp pschk
.else
        rts
.endif

.if PSCHK
; test builds only: the copies just done, checked by the CPU. R (pkq bit 0): the restored rectangle (pkx0 / pky0 / pkw / pkh in the
; buffer pkb) = SAVEBUF, the CPU's copy of what S saved then. S (bit 1): SAVEBUF := the shown buffer's rectangle (srx0..), then
; PS_BUF = SAVEBUF. Mismatching bytes are counted (pser R, pses S), the checks too (pscr, pscs); signature "PSCK" before them.
        .a8
        .i16
pschk:  lda pkq
        lsr a
        bcc @s
        rep #$20
        .a16
        inc pscr
        lda pkb
        and #$00FF
        sta base
        lda pkx0
        ldx pky0
        ldy pkhr
        sty pkh
        ldy pkw
        jsr pkrow               ; compare (C clear)
@s:     sep #$20
        .a8
        lda pkq
        and #2
        beq @x
        rep #$20
        .a16
        inc pscs
        lda sbase
        and #$00FF
        sta base
        lda srw
        and #$00FF
        tay
        lda srh
        sta pkh
        lda srx0
        ldx sry0
        sec
        jsr pkrow0              ; copy into SAVEBUF (C set)
        sep #$20
        .a8
        lda #PS_LB
        sta f:VB_MBANK
        rep #$20
        .a16
        lda srw                 ; PS_BUF = SAVEBUF (srw * srh bytes)
        and #$00FF
        sta mula
        lda srh
        sta mulb
        jsr umul
        ldx #0
        sep #$20
        .a8
:       lda f:WIN + (PS_BUF & $FFF),x
        cmp SAVEBUF,x
        beq :+
        rep #$20
        inc pses
        sep #$20
:       inx
        cpx mulr
        bne :--
@x:     sep #$20
        .a8
        rts

; the rectangle A = column, X = line, Y = width, pkh = rows of the buffer `base`: C clear: compared with SAVEBUF (pser), C set:
; copied into it. A16 in, A16 out.
        .a16
pkrow:  clc
pkrow0: sta cx
        stx cy
        sty pkn
        lda #0
        rol a
        sta pkm
        ldy #0
@row:   lda cy
        jsr setln
        clc
        adc cx
        tax
        sep #$20
        .a8
        lda pkn
        sta cntx
@b:     lda pkm
        bne @cp
        lda f:WIN,x
        cmp SAVEBUF,y
        beq @n
        rep #$20
        inc pser
        sep #$20
        bra @n
@cp:    lda f:WIN,x
        sta SAVEBUF,y
@n:     inx
        iny
        dec cntx
        bne @b
        rep #$20
        .a16
        inc cy
        dec pkh
        bne @row
        rts
        .a8

pkq:    .byte 0
pkb:    .word 0
pkx0:   .word 0
pky0:   .word 0
pkw:    .word 0
pkh:    .word 0
pkhr:   .word 0                 ; (R's rows)
pkn:    .word 0
pkm:    .word 0
        .byte "PSCK"
pscr:   .word 0                 ; R checks, mismatching bytes
pser:   .word 0
pscs:   .word 0                 ; S checks, mismatching bytes
pses:   .word 0
.endif

; ------------------------------------------------------------------ plot
; Row r (source row = r * step >> 8) at line oy + r, column j (source column
; = j * step >> 8, mirrored when the game mirrors) at x = ox + j; code 0 is
; transparent. Only the visible rectangle is touched.
pplot:  lda rw
        bne :+
        rts
:       lda cbase
        sta base
        stz base+1
        ; far away (step >= 2) the game's own 12 x 18 frames (pil_mip):
        ; the detailed ones would only alias at that size
        rep #$20
        .a16
        stz mip
        lda #PIL_W - 1
        sta wmax
        lda step
        cmp #$0200
        bcc :+
        ldy xart                ; (the thrown pilot: no mip frames)
        bne :+
        inc mip
        lda #PIL_W / 2 - 1
        sta wmax
        ; the columns' source x (mirrored: wmax - x)
:       lda #0
        sta acc
        ldx #0
@col:   lda acc
        xba
        and #$00FF
        ldy mip
        beq :+
        lsr a
:       sta tmp16
        lda f:G_MIRR
        and #$00FF
        beq :+
        lda wmax
        sec
        sbc tmp16
        sta tmp16
:       sep #$20
        .a8
        lda tmp16
        sta colsrc,x
        rep #$20
        .a16
        lda acc
        clc
        adc step
        sta acc
        inx
        cpx w2
        bne @col
        ; visible columns j = rx0 - ox .. + rw
        lda rx0
        sec
        sbc ox
        sta jbeg
        clc
        adc rw
        sta jend
        ; the frame's art
        lda f:G_FRAME
        and #3
        asl a
        tax
        lda frmofs,x
        ldy mip
        beq :+
        lda mipofs,x
:       ldy xart                ; the thrown pilot's frame (wthrow, bank 6)
        beq :+
        tya
:       sta fbase
        lda #0
        sta acc                 ; source y, 8.8
        lda oy
        sta cy
        lda #0
        sta r
@row:   lda cy
        clc
        adc #HR_FOFF
        bpl :+
        brl @next               ; above the screen
:       cmp #HR_FVIEW + HR_FOFF
        bcc :+
        brl @done               ; below the view
:       lda cy
        jsr setln
        clc
        adc ox
        clc
        adc #WIN & $FFFF
        sta @vst+1               ; sta f:WIN + line + ox, x (x = j)
        ; (2026-11-20: no strut clip any more: every pixel is drawn, phud stamps the canopy arcs over the figure afterwards)
        lda r                   ; the 1x mask row: MASK + (r / 2) * MSTR
        lsr a
        asl a
        asl a
        asl a
        asl a
        asl a
        asl a
        clc
        adc #MASK
        sta @mor+1
        sta @mst+1
        lda r                   ; its bit: 1 / 2 (even line), 4 / 8 (odd)
        and #1
        beq :+
        lda #3
:       inc a
        sta rbit
        lda acc
        xba
        and #$00FF
        ldy mip
        beq :+
        lsr a
:       sta tmp16               ; source row
        asl a
        clc
        adc tmp16               ; * 3
        asl a
        asl a                   ; * 12
        ldy mip
        bne :+
        asl a                   ; * 24 (PIL_W)
:       clc
        adc fbase
        sta @artld+1             ; lda pil_art + frame + row, x (x = source x)
        lda #0                  ; B = 0 for TAX below
        sep #$20
        .a8
        lda xbnk                ; the art's bank (5; 6: wthrow)
        sta @artld+3
        ldy jbeg
@px:    lda colsrc,y
        tax
@artld: lda f:pil_art + $050000,x
        beq :+
        clc
        adc #PIL_PAL
        tyx
@vst:   sta f:WIN,x
        tya                     ; (B = 0) the 1x pixel j / 2 is covered:
        lsr a                   ; the bit of this quarter
        tax
        lda rbit
        bcc @mor
        asl a
@mor:   ora MASK,x
@mst:   sta MASK,x
:       iny
        cpy jend
        bne @px
        rep #$20
        .a16
@next:  lda acc
        clc
        adc step
        sta acc
        inc cy
        inc r
        lda r
        cmp h2
        beq @done
        brl @row
@done:  sep #$20
        .a8
        rts


; ------------------------------------------------------------------ the 1x cut
; The game's figure replaced the playfield pixels under it, so it stood in
; front of the scenery the game plots into the 1x playfield (the downed
; ship), which is above the overlay. pplot marks the 1x pixels the 2x figure
; covers (MASK, a 2 x 2 block each); pcut puts the last cut back from the
; game's clean background (buffer A, the row table $073D/$0793, as $7AC7
; does) and clears the marked pixels in the shown buffer (B = A + $30), so
; the overlay's figure shows there. The game's bounds: x $28..$D7, rows
; 1..43; x / 4 - 8 is the byte, x & 3 the pixel.
        .a8
        .i16
mclear: rep #$20
        .a16
        lda w2                  ; 1x size (each 2 x 2 overlay pixels)
        inc a
        lsr a
        sta cw1
        lda h2
        inc a
        lsr a
        sta ch1
        lda #MASK
        sta acc
        ldy ch1
@r:     ldx acc
        lda cw1
        sta cnt
        sep #$20
        .a8
:       stz a:0,x
        inx
        dec cnt
        bne :-
        rep #$20
        .a16
        lda acc
        clc
        adc #MSTR
        sta acc
        dey
        bne @r
        sep #$20
        .a8
        rts

pcut:   lda cvalid              ; the last cut back (unless too old: the
        beq @new                ; game may have redrawn its buffer)
        stz cvalid
        lda f:G_TICK
        sec
        sbc ctick
        cmp #9
        bcs @new
        stz cmode
        jsr cpass
@new:   rep #$20
        .a16
        lda col0
        sta cx0
        lda row0
        sta cr0
        lda cw1
        sta cw
        lda ch1
        sta ch
        sep #$20
        .a8
        lda #1
        sta cmode
        jsr cpass
        lda #1
        sta cvalid
        lda f:G_TICK
        sta ctick
        rts

; one pass over the cut rectangle cx0, cr0, cw x ch: cmode 0 = restore from
; buffer A, 1 = clear where MASK is set. A8, X16.
cpass:  rep #$20
        .a16
        lda cw
        bne :+
        brl @x
:       lda ch
        bne :+
        brl @x
:       stz ck
@row:   lda cr0
        clc
        adc ck
        cmp #1                  ; rows 1..43 (signed)
        bmi @nrow
        cmp #44
        bcs @nrow
        sta prow
        lda ck                  ; this row's mask
        asl a
        asl a
        asl a
        asl a
        asl a
        asl a
        clc
        adc #MASK
        sta mrow
        stz ci
@col:   lda cx0
        clc
        adc ci
        cmp #$28
        bmi @ncol
        cmp #$D8
        bcs @ncol
        sta px
        lda cmode
        and #$00FF
        beq @put                ; restore
        lda mrow
        clc
        adc ci
        tax
        lda a:0,x
        and #$00FF
        beq @ncol               ; not covered
        sta mk
@put:   jsr cpix
        lda cmode
        and #$00FF
        beq @ncol
        lda pv                  ; partly covered, over a 1x pixel: the
        and #$00FF              ; quarters the figure leaves get its colour
        beq @ncol
        lda mk
        and #$000F
        cmp #$000F
        beq @ncol
        jsr halo
@ncol:  inc ci
        lda ci
        cmp cw
        bne @col
@nrow:  inc ck
        lda ck
        cmp ch
        beq @x
        brl @row
@x:     sep #$20
        .a8
        rts

; pixel px of row prow (A16 in and out): restore it from buffer A
; (cmode 0) or clear it (1) in buffer B
        .a16
cpix:
@go:    lda prow
        tax
        lda f:G_ROWLO,x         ; row address in buffer A
        and #$00FF
        sta tmp16
        lda f:G_ROWHI,x
        and #$00FF
        xba
        ora tmp16
        sta tmp16
        lda px
        lsr a
        lsr a
        sec
        sbc #8
        clc
        adc tmp16
        tax                     ; buffer A byte (bank 0); B = X + $30
        lda px
        and #3
        tay
        sep #$20
        .a8
        lda cmode
        bne @clr
        lda f:0,x               ; (A & m) | (B & ~m)
        and pmask,y
        sta tmp
        lda pmask,y
        eor #$FF
        and f:$30,x
        ora tmp
        sta f:$30,x
        rep #$20
        .a16
        rts
        .a8
@clr:   lda f:0,x               ; (its value in buffer A: pv)
        and pmask,y
        sta pv
        lda pmask,y
        eor #$FF
        and f:$30,x
        sta f:$30,x
        lda pv
        beq @v
:       bit #$03
        bne @v
        lsr a
        lsr a
        bra :-
@v:     sta pv
        rep #$20
        .a16
        rts
        .a8

; the overlay quarters of the 1x pixel ci, ck that the figure does not cover
; (mk bits clear) in the 1x pixel's colour pv (as the alien: fcode), inside
; the figure's saved rectangle and the view only. A16 in and out.
        .a16
halo:   stz hb
@q:     lda hb
        tax
        lda hbit,x
        and mk
        and #$00FF
        bne @n
        lda hb                  ; j = 2 * ci + (hb & 1)
        and #1
        sta tmp16
        lda ci
        asl a
        ora tmp16
        cmp w2
        bcs @n
        clc
        adc ox
        bmi @n
        cmp #HR_W
        bcs @n
        sta hx
        lda hb                  ; line = oy + 2 * ck + (hb >> 1)
        lsr a
        sta tmp16
        lda ck
        asl a
        ora tmp16
        cmp h2
        bcs @n
        clc
        adc oy
        bmi @n
        cmp #HR_FVIEW
        bcs @n
        jsr setln
        clc
        adc hx
        clc
        adc #WIN & $FFFF
        tax
        lda pv
        and #$00FF
        tay
        sep #$20
        .a8
        lda fcode,y
        clc
        adc #PIL_PAL
        sta f:0,x               ; (bank 0: the window)
        rep #$20
        .a16
@n:     inc hb
        lda hb
        cmp #4
        bne @q
        rts
        .a8

hbit:   .byte 1, 2, 4, 8

pmask:  .byte $C0, $30, $0C, $03

; mulr = mula * mulb (unsigned 16 x 16)
umul:   stz mulr
        stz mulr+2
        lda mula
        sta mt
        stz mt+2
        lda mulb
        sta mb2
@l:     lda mb2
        beq @x
        lsr a
        sta mb2
        bcc @s
        clc
        lda mulr
        adc mt
        sta mulr
        lda mulr+2
        adc mt+2
        sta mulr+2
@s:     asl mt
        rol mt+2
        bra @l
@x:     rts
        .a8

; ------------------------------------------------------------------ the door camera
; When the pilot reaches the ship and knocks (phase 4, the door shut: the
; game's loop calls $7768 at $775A, which plays the knock bursts), the door
; camera shows him: a camera on the hull above the doors sees the pilot from
; the front and above as he knocks (pilot.py DOOR_BG, DOOR_FR, drawn 1:1). It
; lives in the dashboard (DB_IMG, palette 2), above the ENEMY / PILOT screen
; (dash.py MX0 = 272, MY0 = 38) and rises out of it: DCW x DCH pixels at
; (DCX0, DCY0), frame included, its bottom edge on dashboard row 33. The
; image is composed in bank 5 (WBUF), the pixels under the rectangle are kept
; (DSAVE) and put back when it goes down. The rise and the lowering take
; DSTEPS VBIs each: at step k the top h = ceil(DCH * k / DSTEPS) rows of the
; image are shown, ending on the bottom row (rows above: the saved background).
; While it is up panel.s's dcam stops the window triangles' landscape copy
; (it would overwrite the camera). The game's overlay is not touched.
; Each knock ($77AF) shows the fist thrust at the door (frame 2); 3 frames into the
; game's wait between knocks ($77B4, one call per frame) the fist is drawn back
; (frame 1); after a burst he lowers the arm (frame 0). The camera goes down
; when the door opens ($772A) or after the endings.
; mkpatch.py: trampolines at $79FB (door), $7A0D (dknock), $7A25 (dshut),
; $7A37 (dwait).
DCAM      = $07C02F             ; panel.s dcam
VCOUNT    = $00D40B
PALVC     = 112                 ; palette writes only below this VCOUNT (panel.s)
        .a16
        .i16
door:   phb
        phk
        plb
        sep #$20
        .a8
        lda wst                 ; the first call comes in the pass where the game's $14
        cmp #3                  ; wraps to 0 and it plays the first knock in this very
        beq :+                  ; pass (the walk waits for $14 before $775A is reached).
        cmp #1                  ; A blocking rise here made the game miss that $14 == 0:
        beq @r                  ; the knock came a $14 wrap (~240 frames) later. So the
        jsr dbegin              ; camera starts rising non-blocking (wst = 1) and
        bra @x                  ; one step per VBI is taken here (the loop runs flat
@r:     lda f:G_VCNT            ; out) and in dwait (each knock-wait frame)
        cmp dtick
        beq @x
        sta dtick
        jsr dstep
        bra @x
:       lda f:G_VCNT            ; (the loop runs flat out: once per VBI; $062D
        cmp dtick               ; does not count during the rescue, $14 is the
        beq @x                  ; flight VBI's, also set by the game: changed)
        sta dtick
        lda dcnt                ; a burst over: the arm down
        cmp #DIDLE
        bcs :+
        inc dcnt
        bra @x
:       lda dfr
        beq @x
        stz dfr
        jsr drender
@x:     rep #$30
        .a16
        plb
        rtl
        .a8

        .a16
dknock: phb
        phk
        plb
        sep #$20
        .a8
        lda wst                 ; (a knock before the loop opened the camera)
        bne @k
        jsr dbegin
@k:     lda #2                  ; the fist on the door
        sta dfr
        stz dkt
        stz dcnt
        lda wst
        cmp #3
        beq :+
        jsr dcomp               ; still rising: the next steps show the fist
        bra @e
:       jsr drender
@e:
        rep #$30
        .a16
        plb
        rtl
        .a8

        .a16
dwait:  phb
        phk
        plb
        sep #$20
        .a8
        lda wst
        cmp #1
        bne @n
        jsr dstep               ; (one call per frame)
        bra :+
@n:     cmp #3
        bne :+
        stz dcnt
        lda dfr
        cmp #2
        bne :+
        inc dkt
        lda dkt
        cmp #DBACK
        bcc :+
        lda #1                  ; the fist drawn back
        sta dfr
        jsr drender
:       rep #$30
        .a16
        plb
        rtl
        .a8

        .a16
dshut:  phb
        phk
        plb
        sep #$20
        .a8
        jsr dchk
        bne :+
        jsr dlower
:       rep #$30
        .a16
        plb
        rtl
        .a8

; MEMAC A on / off (A8)
dmon:   lda #$78
        sta f:MCTLSH
        sta f:VB_MCTL
        rts
dmoff:  lda #0
        sta f:MCTLSH
        sta f:VB_MCTL
        rts

; one VBI (G_VCNT changes)
dvbi:   lda f:G_VCNT
:       cmp f:G_VCNT
        beq :-
        rts

; open: the colours, the pixels under the camera kept, the camera slides up with frame 0
dbegin: jsr pclr
        jsr dpal2
        lda #1                  ; no window copy from now on (panel.s), and none running
        sta f:DCAM
:       lda f:VB_BLIT
        bne :-
        jsr dmon
        lda #0                  ; the rectangle: row 0 ..
        jsr dpos
        rep #$20
        .a16
        lda #DSAVE
        sta dsp
        sep #$20
        .a8
        lda #DCH
        sta dnr
        jsr dgrab
        jsr dmoff
        lda #1                  ; rising (dstep, one per VBI)
        sta wst
        stz dfr
        stz dhp
        jsr dcomp
        stz dstp
        lda f:G_VCNT
        sta dtick
        rts

; one step of the rise (wst = 1): the next height; up (wst = 3) after DSTEPS
dstep:  inc dstp
        lda dstp
        jsr dheight
        jsr dmon
        jsr dputh
        jsr dmoff
        lda dstp
        cmp #DSTEPS
        bne @x
        lda #3
        sta wst
        stz dcnt
@x:     rts

; a rise still running is finished at once (the door opens / an ending starts);
; returns with Z set if the camera is up (wst = 3)
dchk:   lda wst
        cmp #1
        bne @x
        lda #DSTEPS
        sta dstp
        jsr dheight
        jsr dmon
        jsr dputh
        jsr dmoff
        lda #3
        sta wst
@x:     lda wst
        cmp #3
        rts

; down: the camera slides back (the rows shown now: dhp = DCH), the saved pixels put back
dlower: lda #DCH
        sta dhp
        lda #DSTEPS
        sta dstp
@k:     dec dstp
        lda dstp
        jsr dheight
        jsr dvbi
        jsr dmon
        lda #DCH                ; the rows the camera leaves: DCH - dhp .. DCH - dh - 1
        sec
        sbc dhp
        jsr dpos
        rep #$20
        .a16
        lda dro
        clc
        adc #DSAVE
        sta dsp
        sep #$20
        .a8
        lda dhp
        sec
        sbc dh
        sta dnr
        jsr dout
        jsr dputh
        jsr dmoff
        lda dstp
        bne @k
        stz wst
        lda #0
        sta f:DCAM
        rts

; dh = ceil(DCH * A / DSTEPS) (A = 0 .. DSTEPS)
dheight: rep #$30
        .a16
        and #$00FF
        tax
        lda #DSTEPS - 1
        cpx #0
        beq @d
@a:     clc
        adc #DCH
        dex
        bne @a
@d:     .repeat DSTLOG
        lsr a
        .endrepeat
        sep #$20
        .a8
        sta dh
        rts

; the top dh rows of WBUF to DB_IMG's rows DCH - dh .. (the bottom edge stays); dhp = dh. MEMAC on.
dputh:  lda dh
        sta dnr
        beq @x
        lda #DCH
        sec
        sbc dh
        jsr dpos
        rep #$20
        .a16
        lda #WBUF
        sta dsp
        sep #$20
        .a8
        jsr dout
@x:      lda dh
        sta dhp
        rts

; the whole camera shown: the image to DB_IMG (full height), MEMAC on and off here
dshow:  jsr dmon
        lda #DCH
        sta dh
        jsr dputh
        jmp dmoff

; the pilot's frame dfr in the camera, shown
drender: jsr dcomp
        jmp dshow

; dop = DB_IMG's offset of the rectangle's row A (x DCX0), dro = that row's offset in the bank-5 images (A * DCW)
        .a8
dpos:   rep #$20
        .a16
        and #$00FF
        asl a
        asl a
        sta dro                 ; 4 r
        asl a
        asl a
        sta dt1                 ; 16 r
        asl a
        asl a
        sta dt2                 ; 64 r
        asl a
        asl a                   ; 256 r (HR_W = 336 = 256 + 64 + 16)
        clc
        adc dt1
        adc dt2
        adc #DCX0 + DCY0 * HR_W
        sta dop
        lda dt2
        sec
        sbc dro
        sta dro                 ; 60 r
        sep #$20
        .a8
        rts

; the window for DB_IMG offset dop: the bank (DC_BANK0 + (dop >> 12)), X = $7000 + (dop & $FFF); dbk = the bank
dwin:   lda dop+1
        lsr a
        lsr a
        lsr a
        lsr a
        clc
        adc #DC_BANK0
        sta dbk
        sta f:VB_MBANK
        rep #$20
        .a16
        lda dop
        and #$0FFF
        ora #$7000
        tax
        sep #$20
        .a8
        rts

; dnr rows of DCW pixels from bank 5 (dsp, + DCW a row) to DB_IMG (dop, + HR_W a row). MEMAC on. A8 X16.
dout:   lda dnr
        beq @x
@row:   jsr dwin
        rep #$20
        .a16
        stx dxw
        lda #$8000
        sec
        sbc dxw                 ; bytes up to the window's end
        cmp #DCW
        bcc @sp
        txy
        ldx dsp
        lda #DCW - 1
        phb
        .byte $54, $00, $05     ; mvn: dest bank 0 (the window), source bank 5
        plb
        bra @n
@sp:    sta dn1
        txy
        ldx dsp
        dec a
        phb
        .byte $54, $00, $05
        plb
        sep #$20
        .a8
        inc dbk                 ; the row goes on in the next bank
        lda dbk
        sta f:VB_MBANK
        rep #$20
        .a16
        lda #DCW
        sec
        sbc dn1
        dec a
        ldy #WIN & $FFFF
        phb
        .byte $54, $00, $05
        plb
@n:     lda dsp
        clc
        adc #DCW
        sta dsp
        lda dop
        clc
        adc #HR_W
        sta dop
        sep #$20
        .a8
        dec dnr
        beq @x
        brl @row
@x:     rts

; dnr rows of DB_IMG (dop) to bank 5 (dsp): the reverse of dout. MEMAC on.
dgrab:  lda dnr
        beq @x
@row:   jsr dwin
        rep #$20
        .a16
        stx dxw
        lda #$8000
        sec
        sbc dxw
        cmp #DCW
        bcc @sp
        ldy dsp
        lda #DCW - 1
        phb
        .byte $54, $05, $00     ; mvn: dest bank 5, source bank 0 (the window)
        plb
        bra @n
@sp:    sta dn1
        ldy dsp
        dec a
        phb
        .byte $54, $05, $00
        plb
        sep #$20
        .a8
        inc dbk
        lda dbk
        sta f:VB_MBANK
        rep #$20
        .a16
        lda #DCW
        sec
        sbc dn1
        dec a
        ldx #WIN & $FFFF
        phb
        .byte $54, $05, $00
        plb
@n:     lda dsp
        clc
        adc #DCW
        sta dsp
        lda dop
        clc
        adc #HR_W
        sta dop
        sep #$20
        .a8
        dec dnr
        beq @x
        brl @row
@x:     rts

; WBUF := the scene (door_bg: frame included) and the pilot's frame dfr over it (A8 X16 in and out)
dcomp:  rep #$30
        .a16
        ldx #door_bg
        ldy #WBUF
        lda #DCW * DCH - 1
        .byte $54, $05, $05     ; mvn (DBR = 5)
        lda dfr                 ; the frame: door_fr + dfr * DFW * DFH
        and #$00FF
        tax
        lda #0
:       dex
        bmi :+
        clc
        adc #DFW * DFH
        bra :-
:       clc
        adc #door_fr
        sta dxs
        lda #WBUF + (DPY + 1) * DCW + DPX + 1
        sta dxd
        sep #$20
        .a8
        lda #5
        sta dxb
        jmp dovl

; the frame (dxs, bank dxb; DFW x DFH codes, 0 transparent) over WBUF at dxd. A8 X16.
dovl:   rep #$20
        .a16
        lda dxs
        sta @rd+1
        lda dxd
        sta @wr+1
        sep #$20
        .a8
        lda dxb
        sta @rd+3
        ldy #DFH
@row:   ldx #DFW - 1
@px:
@rd:    lda f:$050000,x
        beq :+
        clc
        adc #DPAL2
@wr:    sta a:$FFFF,x
:       dex
        bpl @px
        rep #$20
        .a16
        lda @rd+1
        clc
        adc #DFW
        sta @rd+1
        lda @wr+1
        clc
        adc #DCW
        sta @wr+1
        sep #$20
        .a8
        dey
        bne @row
        rts

; palette 2 entries DPAL2 + 1..: the pilot's (the walk's colours, from the game's), the hull and frame (fixed RGB),
; the hazard stripes and lamp, the ground (the terrain $DC) and his shadow. Each entry only below PALVC, PSEL set
; again (the VBI selects palettes too, panel.s wtab). A8 X16.
dpal2:  lda f:G_PF2
        ldy #1
        jsr d2ent
        lda f:G_PF1
        ldy #2
        jsr d2ent
        lda f:G_PF0
        ldy #3
        jsr d2ent
        lda f:G_PF0
        jsr lumdn
        ldy #4
        jsr d2ent
        lda f:G_PF2
        jsr lumdn
        ldy #5
        jsr d2ent
        lda f:G_PF2
        jsr lumup
        ldy #6
        jsr d2ent
        lda f:G_PF1
        jsr lumup
        ldy #7
        jsr d2ent
        lda f:G_PF2             ; the visor: the helmet's hue, dark
        and #$F0
        ora #$02
        ldy #8
        jsr d2ent
        ldx #0                  ; hull 9-14, frame 15-17
        ldy #9
:       phx
        phy
        jsr d2rgb
        ply
        plx
        inx
        inx
        inx
        iny
        cpy #18
        bne :-
        ldx #0                  ; hazard stripes, lamp: 18-21
:       txa
        clc
        adc #18
        tay
        lda dcol,x
        phx
        jsr d2ent
        plx
        inx
        cpx #4
        bne :-
        ldx #0                  ; the ground 24-27
:       txa
        clc
        adc #24
        tay
        lda dglum,x
        sta ldelta
        lda f:G_TER
        jsr lumx
        phx
        jsr d2ent
        plx
        inx
        cpx #4
        bne :-
        lda #0
        sta f:PV_PSEL
        rts

dcol:   .byte $1E, $02, $36, $32        ; hazard yellow / black, lamp (pilot.py DOOR_COLS)

d2wait: lda f:VCOUNT
        cmp #PALVC
        bcs d2wait
        lda #2
        sta f:PV_PSEL
        rts

; palette 2 entry DPAL2 + Y := Atari colour A
d2ent:  pha
        jsr d2wait
        tya
        clc
        adc #DPAL2
        sta f:PV_CSEL
        pla
        rep #$20
        .a16
        and #$00FF
        tax
        sep #$20
        .a8
        lda f:TAB,x
        sta f:PV_CR
        lda f:TAB+256,x
        sta f:PV_CG
        lda f:TAB+512,x
        jsl PV_CB
        rts

; palette 2 entry DPAL2 + Y := dc_rgb + X (R, G, B)
d2rgb:  jsr d2wait
        tya
        clc
        adc #DPAL2
        sta f:PV_CSEL
        lda dc_rgb,x
        sta f:PV_CR
        lda dc_rgb+1,x
        sta f:PV_CG
        lda dc_rgb+2,x
        jsl PV_CB
        rts

.macro dcrgb v
        .byte (v >> 16) & $FF, (v >> 8) & $FF, v & $FF
.endmacro
dc_rgb: dcrgb DC_RGB0           ; genhr.py: the cockpit's metal (hull 1-6), the dashboard's chrome (frame)
        dcrgb DC_RGB1
        dcrgb DC_RGB2
        dcrgb DC_RGB3
        dcrgb DC_RGB4
        dcrgb DC_RGB5
        dcrgb DC_RGB6
        dcrgb DC_RGB7
        dcrgb DC_RGB8

; ------------------------------------------------------------------ the door camera's endings
; The two endings (pilot.py DIE_FR, THROW_FR; frames in bank 6 at dx_fr, each at its
; own place dx_ofs and shown dx_time VBIs, the last one stays until the camera goes
; down). Both run their frames here, waiting for the VBIs, before the game goes on:
; the main loop stops meanwhile, the VBI runs on.
; ddie: $7783 (jsr $788A: the knocking gave up, $7B < 0, the pilot is lost; the game
; sets $3D = 2 next).
; dthrow: $766F (the same jsr: the systems came on with the pilot outside; Y = the
; phase $3D had, 4 = at the door), then the ship takes off.
; The approaching alien ($281E <> 0) is killed on the same occasion by $7679 jsr $78CE
; (ALIEN KILLED, $44 = $40) instead of $788A: it gets dthrow too (Y = 3: wthrow, the
; throw on the walk; Y = 4: the door camera is never up for an alien - it shows the
; attack face, whose kill video ahook plays - so xplay draws nothing).
; mkpatch.py: trampolines at $7A51 (dlost; both pilot sites, then $788A) and $7A63
; (dthrow; the alien's site, then $78CE): no room for a third one.
        .a16
        .i16
dlost:  cpy #$0080              ; Y: $7783 has $7B (bit 7 set), $766F the phase (3, 4)
        bcc dthrow              ; (the trampoline's rep #$30 leaves Y's high byte 0)
ddie:   phb
        phk
        plb
        sep #$20
        .a8
        lda #DX_DIE
        ldx #DX_NDIE
        bra xplay

        .a16
dthrow: phb
        phk
        plb
        sep #$20
        .a8
        cpy #3                  ; walking to us: thrown in the view
        bne :+
        jmp wthrow
:       cpy #4                  ; at the door
        bne xdone
        lda #DX_THROW
        ldx #DX_NTHROW
        ; (fall through)

; A8 X16: frames A .. A + X - 1, if the door camera is up; then it goes down
xplay:  pha
        jsr dchk
        beq :+
        pla
        bra xdone
:       pla
        sta xf
        txa
        sta xn
@fr:    jsr xrender
        ldx xf                  ; (X16: high byte 0)
        lda dx_time,x
        beq @nx
        sta xn+1
@w:     jsr dvbi
        dec xn+1
        bne @w
@nx:    inc xf
        dec xn
        bne @fr
        jsr dlower
xdone:  rep #$30
        .a16
        plb
        rtl
        .a8

; the camera: the scene without the standing pilot's shadow, frame xf of dx_fr at dx_ofs, shown (A8 X16)
xrender:
        ldx #DCW * DCH - 1
:       lda door_bg,x
        cmp #DPAL2 + 27         ; (pilot.py DOOR_COLS "s")
        bne :+
        lda #DPAL2 + 24         ; ... the ground "G"
:       sta WBUF,x
        dex
        bpl :--
        rep #$30
        .a16
        lda xf
        and #$00FF
        asl a
        tax
        lda dx_ofs,x
        clc
        adc #WBUF
        sta dxd
        lda xf
        and #$00FF
        tax
        lda #0
:       dex
        bmi :+
        clc
        adc #DFW * DFH
        bra :-
:       clc
        adc #.loword(dx_fr)
        sta dxs
        sep #$20
        .a8
        lda #AL_BANK
        sta dxb
        jsr dovl
        jmp dshow

        .segment "XCODE"        ; (bank 5 $C900.., after MASK's rows)
; wthrow: the systems came on while the pilot walked to us ($766F via dthrow,
; Y = 3). The walk's own drawing (pgeom, pplot, pcut) shows him thrown away
; along pilot.py's TW_PATH: per step the game's step x d, his feet from the
; ground row towards the far end TW_HOR (x 1 / d), lifted by a fraction of
; his height, a frame of tw_fr (bank 6, xart / xbnk), mirrored or not, for
; tw_t VBIs; the last frame (lying far out) stays. The game's pilot bytes
; (step, top, mirrored) are put back after.
        .a8
        .i16
wthrow: lda #6
        sta xbnk
        rep #$20
        .a16
        lda f:G_STEP
        sta twso
        cmp #$0080
        bcs :+
        lda #$0080
:       sta tws0
        lda f:G_Y
        and #$00FF
        sta twy0
        lda f:G_MIRR
        and #$00FF
        sta twm0
        lda #18 * 256           ; his height h0 in 1x rows: 18 * 256 / step
        ldx #0
:       inx
        sec
        sbc tws0
        bcs :-
        dex
        stx twh0
        lda #$98                ; his feet: top + h0 (top = $98 - G_Y)
        sec
        sbc twy0
        clc
        adc twh0
        sec
        sbc #TW_HOR
        bpl :+
        lda #0
:       sta twf0                ; ... above the far end
        stz twi
@st:    ldx twi
        lda tws0                ; the step: x d
        ldy tw_d,x
        jsr twmul
        sta f:G_STEP
        lda twh0                ; his height: / d
        ldy tw_inv,x
        jsr twmul
        sta twh
        lda twf0                ; his feet: towards the far end
        ldy tw_inv,x
        jsr twmul
        clc
        adc #TW_HOR
        sta twf
        lda twh                 ; in the air: a part of his height
        ldy tw_z,x
        jsr twmul
        sta twt
        lda twf                 ; the top: feet - height - lift
        sec
        sbc twh
        sec
        sbc twt
        sta twt
        lda #$98
        sec
        sbc twt
        sep #$20
        .a8
        sta f:G_Y
        rep #$20
        .a16
        lda tw_f,x
        sta xart
        txa
        lsr a
        tax
        sep #$20
        .a8
        lda tw_m,x
        sta f:G_MIRR
        lda tw_t,x
        sta twn
        jsl $050000             ; pdraw (drawn as a walk frame)
        sep #$20
        .a8
@w:     lda f:G_VCNT            ; its VBIs
:       cmp f:G_VCNT
        beq :-
        dec twn
        bne @w
        rep #$20
        .a16
        lda twi
        inc a
        inc a
        sta twi
        cmp #TW_N * 2
        beq :+
        brl @st
:       lda twso                ; the game's bytes back
        sta f:G_STEP
        stz xart
        sep #$20
        .a8
        lda twy0
        sta f:G_Y
        lda twm0
        sta f:G_MIRR
        lda #5
        sta xbnk
        jmp xdone

; A16 X16: A * Y >> 8 (Y 8.8, A >= 0); X kept
        .a16
twmul:  sta mula
        sty mulb
        phx
        jsr umul
        plx
        lda mulr+1
        rts
        .a8

xart:   .word 0                 ; pplot: 0, or the thrown pilot's frame (bank 6)
xbnk:   .byte 5                 ; ... the art's bank
twso:   .word 0                 ; wthrow: the game's step, top, mirrored
twy0:   .word 0
twm0:   .word 0
tws0:   .word 0                 ; ... the step (>= $80), his height (1x rows),
twh0:   .word 0                 ; his feet above TW_HOR
twf0:   .word 0
twi:    .word 0                 ; ... the path's step (x 2)
twh:    .word 0
twf:    .word 0
twt:    .word 0
twn:    .byte 0

        .segment "PILOT"

; ------------------------------------------------------------------ the alien
; The alien's attack (alien2.py): an animation converted from two videos, in
; linear RAM banks $19-$1E (alien2.bin, copied there by the cart boot), drawn into
; the shown buffer's 122 view lines in 2 x 2 pixel blocks (like the pilot), the
; pillars in front. Frames are stored at block resolution (168 x 61) as delta
; streams against the previous frame of the chain (alien2.py: tokens per block row):
;   $00-$3F skip n+1 blocks, $40-$7F fill n+1 blocks with the next byte (0 = the
;   saved background), $80-$BF n+1 literal blocks (never 0), $C0-$FF end the row
;   and skip $C0..-more rows; each block is expanded to 2 pixels on 2 lines as it
;   is drawn (a literal: one loop, a fill / the background: block moves per line).
;   Blocks that touch a pillar pixel are not in the runs: a list of patches
;   (row, x, colour, mask of the clear pixels) follows the rows, so no pillar
;   pixel is ever written (the rise shifts the picture: arest puts them back).
; Clean background of the view: bank $1F (page p = buffer lines 8p..8p+7, 4K each),
; saved once when the attack starts (the first rise compose).
; Timing: the game composes every 5 VBIs (frow, row 43 -> aframe), a bang every 4
; composes. The smash is a loop of the video's 39 frames (alien2.py)
; with 2 punches: bang k lands on punch k mod 2 (a2_sched: the frame to show at each of the
; 20 VBIs after the bang, the frames to the next impact spread over them), the
; compose serves its 5 VBIs (spinning on the game's $14, cleared at the
; compose's start); late frames are caught up in order (aplay). The break (22 VBIs
; of glass noise, $7FB4) and the kill ($78E5,
; 15 + 60 VBIs) call ahook once per VBI from three stubs (mkpatch.py).
A2BG      = $1F0000
HR_LV     = 122                 ; the flight view's lines (buffer lines 0..121)
G_5E      = $00005E             ; the game's alien cells (alien-design.md)
G_PL      = $002924             ; left hand's pose pointer (0 = a bang)
G_PR      = $00005F             ; right hand's
G_C1      = $0000C1             ; the break's step counter ($15 .. 0)
A2_ROWS   = HR_LV               ; a frame's pixel rows (alien2.py: one line each)
CVX_PLAY  = $260000             ; cvx.s (bank $26): the creature sounds on the Covox; A = sound id
CVX_PUMP  = $260004             ; ... the Covox's sample clock (one sample per VCOUNT step)
CVX_PUMPW = $260008             ; ... pumped until the beam is short of the next VBI (an idle wait)
CVX_ON    = $26000C             ; ... a sound is playing (a word: the test is the same in A8 and A16)
CVX_LAST  = $26000E             ; ... the last VCOUNT it saw
P_VCOUNT  = $00D40B
SND_GROWL = 0                   ; sound ids (build/cvx.inc): the long growl, the punch growls 1 + punch, the scream
SND_PUNCH = 1
SND_SCREAM = 3
.macro PUMPQ                    ; the Covox's sample clock, polled in the loops (no sound / Covox off: one load and a branch); A free
        .local @n
        lda f:CVX_ON
        beq @n
        jsl CVX_PUMP
@n:
.endmacro
.macro PUMPT                    ; A8, A free: poll only when the beam has moved (a token loop: a few cycles when not due)
        .local @n
        lda f:CVX_ON
        beq @n
        lda f:P_VCOUNT
        cmp f:CVX_LAST
        beq @n
        jsl CVX_PUMP
@n:
.endmacro
.macro PUMPW                    ; A16 in and out, A free: PUMPT for the 16-bit loops (a word read of VCOUNT would take PENH along)
        sep #$20
        .a8
        PUMPT
        rep #$20
        .a16
.endmacro

        .a16
        .i16
frow:   PUMPQ                   ; (the compose's 44 rows are the longest stretch the alien code does not own)
        phb
        sep #$30                ; the game's row write ($7E2B) without the
        .a8                     ; 1x face: shown B = clean A with the face's
        .i8                     ; pixels cleared ($BE00 mask), so the objects
        lda #0                  ; (the alien's ship) are gone behind it
        pha
        plb                     ; (DBR = 0; $8B/$8D the game's row pointers)
        ldy #16
:       ldx a:G_FBUF,y
        lda $BE00,x
        and ($8B),y
        sta ($8D),y
        dey
        bpl :-
        phk
        plb
        lda f:G_FROW
        cmp #43
        bne :+
        rep #$10
        .i16
        jsr aframe              ; the compose is complete
:       rep #$30
        .a16
        plb
        rtl
        .a8

fcode:  .byte 0, 3, 2, 1        ; pixel pair -> code (01 PF0, 10 PF1, 11 PF2) (pcut's halo)

; --- MEMAC A on / off (A8)
amon:   lda #$78
        sta f:MCTLSH
        sta f:VB_MCTL
        rts
amoff:  lda #0
        sta f:MCTLSH
        sta f:VB_MCTL
        rts

; --- palette 1: A = count, X = table (entry, R, G, B)
apal:   sta tmp
        lda #1
        sta f:PV_PSEL
@e:     lda a:0,x
        sta f:PV_CSEL
        lda a:1,x
        sta f:PV_CR
        lda a:2,x
        sta f:PV_CG
        lda a:3,x
        jsl PV_CB
        inx
        inx
        inx
        inx
        dec tmp
        bne @e
        rts

; --- the shown buffer's 4K bank -> cbase (A8)
ashown: rep #$20
        .a16
        lda #0
        sep #$20
        .a8
        lda f:HDRAW             ; shown: the buffer before the one being drawn
        clc
        adc #HR_NBUF - 1
        and #HR_NBUF - 1
        rep #$20
        .a16
        tax
        sep #$20
        .a8
        lda bufbank,x
        sta cbase
        rts

; --- the background of the view -> bank $1F (A8, MEMAC on)
asave:  jsr ashown
        rep #$20
        .a16
        stz cy                  ; page
        stz acc                 ; its destination (page * 4K)
@pg:    sep #$20
        .a8
        lda cy
        clc
        adc cbase
        ora #$80
        sta f:VB_MBANK
        rep #$20
        .a16
        ldx #WIN & $FFFF
        ldy acc
        lda #$0FFF
        phb
        .byte $54, $1F, $00     ; mvn: dest bank $1F, source bank 0 (the window)
        plb
        lda acc
        clc
        adc #$1000
        sta acc
        inc cy
        lda cy
        cmp #16
        bne @pg
        sep #$20
        .a8
        rts

; --- aframe: a compose is complete (A8, X16, DBR = 5)
aframe: rep #$20              ; (B = 0: TAX below)
        .a16
        lda #0
        sep #$20
        .a8
        lda f:G_5E
        cmp #1
        beq @rise
        lda ast
        cmp #1
        bcc @x                  ; no attack seen (a state loaded mid-way)
        beq @l1                 ; the first compose of the loop
        cmp #2
        beq @loop
@x:     rts
@rise:  lda arise
        bne :+
        jsr astart
:       lda arise
        cmp #5
        bcs @x
        rep #$20
        .a16
        and #$00FF
        asl a
        tax
        sep #$20
        .a8
        lda adytab,x
        sta ady
        lda adytab+1,x
        sta ady+1
        inc arise
        lda #A2_RISE            ; the loop's frame 0 (a full redraw), rising from below
        sta afr
        stz afr+1
        jmp adraw
@l1:    lda arise               ; the game gives the rise only 4 composes with $5E = 1 (ady 96, 52, 24, 8: Altirra trace):
        cmp #5                  ; frame 0 is not yet at line 0, and the loop's deltas expect it there (pixels that are the
        bcs :+                  ; background in every loop frame kept the shifted copy: the claws left of the left pillar)
        stz ady
        stz ady + 1
        lda #A2_RISE            ; the full redraw at line 0 first
        sta afr
        stz afr + 1
        jsr adraw
:       lda #2
        sta ast
        stz arise
        lda #2
        sta ak                  ; (this compose is no. 3 of a cycle: the first bang follows)
        lda #1
        sta afirst
@loop:  rep #$20                ; the attack's clock: 5 VBIs a compose
        .a16
        lda anow
        clc
        adc #5
        sta anow
        sep #$20
        .a8
        lda f:G_PL              ; a bang: a hand's pointer at 0 (or $0D: the last blow)
        beq @bang
        cmp #$0D
        beq @bang
        lda f:G_PR
        beq @bang
        cmp #$0D
        beq @bang
        lda ak
        inc a
        and #3
        sta ak
        bra @sl
@bang:  stz ak
        lda anx                 ; this bang's punch; the next bang's is the next one (of A2_NCYC = 2)
        sta acyc
        inc a
        and #A2_NCYC - 1
        sta anx
        lda asnf                ; the first bang: the opening growl has it (no punch growl)
        beq :+
        stz asnf
        bra :++
:       lda acyc                ; the punch growl of this punch
        clc
        adc #SND_PUNCH
        jsl CVX_PLAY
:       jsr cbang               ; the glass: this blow's damage target (canopy.py)
@sl:    stz ady                 ; (the rise may have ended on a shifted compose: the loop is drawn at line 0)
        stz ady + 1
        lda afirst
        beq :+
        ldx #a2_first           ; before the first bang: the wind-up frames
        bra @tb
:       rep #$20                ; (B must be 0 for the TAX: the 16-bit work above left its high byte there)
        .a16
        lda acyc                ; the table of this compose: a2_sched + 20 * punch + 5 * compose
        and #$00FF
        asl a
        asl a
        sta atmp
        asl a
        asl a
        clc
        adc atmp
        sta atmp                ; 20 * punch
        lda ak
        and #$00FF
        sta aptr
        asl a
        asl a
        clc
        adc aptr                ; 5 * compose
        clc
        adc atmp
        clc
        adc #a2_sched
        tax
        sep #$20
        .a8
@tb:    stx aptr
        rep #$20
        .a16
        stz atn                 ; the VBI of the compose being served (0..4)
        sep #$20
        .a8
@slot:  PUMPQ
        lda f:G_VCNT            ; wait for the VBI
        cmp atn
        bcc @slot
        ldx aptr
        lda a:0,x               ; the loop frame to show now ($FF: none, the cracks grow)
        inx
        stx aptr
        jsr clastf              ; (the last blow: the frame after the impact, held)
        cmp #$FF
        beq @tk
        sta atgt
        jsr aplay
        bra @nx
@tk:    jsr atick
@nx:    inc atn
        lda atn
        cmp #5
        bcc @slot
        stz afirst
        rts

; bring the screen to the loop frame atgt (A8): the frames in between (late / the first compose) are drawn in turn, the
; deltas being a chain; a target behind the screen's frame (an early bang) is held. Nothing drawn: the cracks grow.
        .a8
aplay:  stz adn
@l:     lda atgt
        sec
        sbc acf
        bcs :+
        adc #A2_NLOOP           ; (the loop's length is not a power of 2: carry is clear here)
:       beq @e
        cmp #A2_NLOOP / 2 + 1   ; more than half the loop ahead = behind the screen: held
        bcs @e
        lda acf
        inc a
        cmp #A2_NLOOP
        bcc :+
        lda #0
:       sta acf
        sta afr
        stz afr + 1
        rep #$20
        .a16
        lda anow                ; (the time of this VBI of the compose)
        clc
        adc atn
        sta anw
        sep #$20
        .a8
        jsr adraw
        lda #1
        sta adn
        bra @l
@e:     lda adn
        bne @x
        jmp atick
@x:     rts

; one VBI's crack growth: the new pixels are drawn (A8; atn = the VBI of the compose)
atick:  rep #$20
        .a16
        lda anow
        clc
        adc atn
        sta anw
        sep #$20
        .a8
        jmp aglass

; A8: the frame afr at line offset ady, the glass over it (anw = now)
adraw:  jsr amon
        jsr cgres               ; (the glint off first)
        stz adrw                ; the web's growth up to now is only counted: acrack draws it below
        jsr agrow
        jsr adec
        jsr acrack              ; (the new entries on the lines the frame did not write; crow did the written ones)
        jsr cgdraw
        jmp amoff

; first compose of an attack: the background, the palette
astart: jsr amon
        jsr asave
        jsr amoff
        lda #1
        sta ast
        stz abangs
        stz afirst
        stz akcall
        stz akcall+1
        stz anow
        stz anow+1
        stz anx
        stz acyc
        stz acf                 ; (frame 0 of the loop is what the rise shows)
        lda #39
        ldx #a2pal_S
        jsr apal
        lda #5
        ldx #a2pal_G
        jsr apal
        lda #255
        sta athr
        lda #SND_GROWL          ; the alien appears: the long growl (it carries the first punch: no punch growl at the first bang)
        jsl CVX_PLAY
        lda #1
        sta asnf
        jmp cstart              ; the glass layer (canopy.py), the landscape's tint entries

; --- the frame's token stream -> the window (A8 X16, MEMAC on): frame afr, first line ady
; One pixel row per line (alien2.py's 1 x 1 format). The row loop runs with DBR = 0 (the window) and keeps everything in
; registers: X = the stream (bank patched per frame), Y = the window address of the next pixel; the clean-background
; offset of the row's page (abgd) is on the stack. No variable is touched until the row ends.
        .a8
adec:   rep #$20
        .a16
        lda afr
        asl a
        asl a
        tax                     ; the frame's table entry: stream offset (word), bank
        lda f:A2_BASE,x
        sta apos
        sep #$20
        .a8
        lda f:A2_BASE + 2,x
        sta @t1 + 3
        sta @t2 + 3
        sta @lmv + 2            ; (mvn: the source bank is the third byte)
        ldy #A2_ROWS            ; the lines written by this frame (acrack redraws only the cracks on those)
        lda #0
:       dey
        sta a:adirty,y
        bne :-
        rep #$20
        .a16
        lda ady
        sta aln                 ; the screen line of the row
        lda #A2_ROWS
        sta abln                ; rows left
        ldx apos
@row:   lda aln
        cmp #HR_LV
        bcc :+
        jmp @end                ; (the rise: the rest is below the view)
:       jsr alsel
        lda abgd
        pha                     ; (window address + abgd = the same pixel in bank $1F)
        ldy awb                 ; the destination: the window address of the row's pixel 0
        phb
        sep #$20
        .a8
        lda #0
        pha
        plb                     ; DBR = 0: the window (variables are out of reach until the row ends)
@tok:   PUMPT
@t1:    .byte $BF, 0, 0, 0      ; lda f:$000000,x: the token (the bank byte is patched per frame)
        inx
        cmp #$80
        bcs @hi
        cmp #$40
        bcs @fill
        rep #$20                ; skip n + 1 pixels
        .a16
        and #$00FF
        pha
        tya
        sec
        adc 1,s
        tay
        pla
        sep #$20
        .a8
        bra @tok
@hi:    cmp #$C0
        bcs @eol
        rep #$20                ; n + 1 literal pixels: one block move from the stream (X) to the window (Y)
        .a16
        and #$003F
@lmv:   .byte $54, $00, $00     ; mvn: dest bank 0, source bank (patched per frame)
        sep #$20
        .a8
        bra @tok
@fill:  and #$3F                ; n + 1 pixels of the colour that follows
        pha
@t2:    .byte $BF, 0, 0, 0      ; lda f:$000000,x: the colour
        inx
        cmp #0
        beq @bg
        sta a:0,y               ; the first pixel, the rest by a block move that copies it on
        pla
        beq @f1
        phx
        rep #$20
        .a16
        and #$00FF
        dec a                   ; n - 1: n pixels follow the first
        tyx
        iny
        .byte $54, $00, $00     ; mvn 0, 0: copies the pixel on
        plx
        sep #$20
        .a8
        bra @tok
@f1:    iny
        bra @tok
@bg:    pla                     ; the saved background (bank $1F, the same window page): n + 1 pixels
        phx                     ; (stack: the count, the stream, the saved DBR, abgd)
        rep #$20
        .a16
        and #$00FF
        pha
        tya
        clc
        adc 6,s                 ; abgd
        tax
        pla                     ; n
        .byte $54, $00, $1F     ; mvn: dest bank 0, source bank $1F
        plx
        sep #$20
        .a8
        bra @tok
@eol:   plb                     ; DBR = 5 again; the token's low 6 bits: skip k more rows
        rep #$20
        .a16
        and #$003F
        sta atmp
        pla                     ; (abgd)
        lda aln                 ; the row was written: its cracks are to be redrawn
        tay
        sep #$20
        .a8
        lda #1
        sta a:adirty,y
        rep #$20
        .a16
        lda ady                 ; shifted (the rise): the arc pixels of the line are put back
        beq :+
        jsr arest
:       phx
        jsr crow                ; the glass of the line again, right away (no flicker: canopy.py's web is dense)
        plx
        lda atmp
        inc a
        sta anr                 ; 1 + k rows
        clc
        adc aln
        sta aln
        lda abln
        sec
        sbc anr
        sta abln
        bcc @end
        beq @end
        jmp @row
@end:   sep #$20
        .a8
        rts

; the canopy arcs' pixels of line aln put back from the saved background (A16; X kept; DBR = 5): the rise draws the frames shifted,
; so a frame's own gaps (alien2.py: no run covers an arc pixel of its row) are not this line's arcs. alien2.inc a2_ai / a2_ax: line
; y's pixels are the x of the entries a2_ai[y] .. a2_ai[y + 1] - 1 (2026-11-20; the struts' span and its mirror before)
        .a16
arest:  phx
        ldx aln
        lda a2_ai,x
        and #$00FF
        sta aplx                ; the line's first entry
        lda a2_ai+1,x
        and #$00FF
        sec
        sbc aplx
        beq @r
        sta anr                 ; its pixels
        lda aplx
        asl a
        tay
@p:     lda a2_ax,y
        clc
        adc awb
        pha                     ; the pixel in the window (bank 0)
        clc
        adc abgd
        tax                     ; ... in the saved background (bank $1F)
        sep #$20
        .a8
        lda f:$1F0000,x
        plx
        sta f:$000000,x
        rep #$20
        .a16
        iny
        iny
        dec anr
        bne @p
@r:     plx
        rts

; window / background addresses and the MEMAC page of line asl (A16)
alsel:  lda aln
        and #7
        xba
        asl a
        clc
        adc #WIN & $FFFF
        sta awb                 ; the line's window address
        lda aln
        lsr a
        lsr a
        lsr a
        pha                     ; the page (8 lines)
        xba
        asl a
        asl a
        asl a
        asl a
        sec
        sbc #WIN & $FFFF
        sta abgd                ; (window address + abgd = the same pixel in the saved background, bank $1F)
        pla
        sep #$20
        .a8
        clc
        adc cbase
        ora #$80
        sta f:VB_MBANK
        rep #$20
        .a16
        rts

; --- the glass layer (the web, the glint, the break): pilot.s ACODE at the end of this file (canopy.py)

; ------------------------------------------------------------------ hooks: the break and the kill
; Called by jsl from the stub at $7A75 (mkpatch.py), once per VBI, from the
; three jsr $3CC3 it replaced: $78F9 / $7906 (the kill's 15 + 60 VBIs) and
; $7FB4 (the break's 22). Stack: DBR, jsl return (3), X (2), P, jsr return (2).
; A16, X16 on entry; X was pushed (the second kill loop counts with it).
ahook:  phb
        phk
        plb
        rep #$30
        lda 8,s                 ; the jsr's return address - 1 tells the caller
        cmp #$7FB6
        bne :+
        jmp @brk
:
        cmp #$78FB
        beq @kill
        cmp #$7908
        beq @kill
@x:     jsl CVX_PUMPW           ; the Covox's idle time: samples until the beam is short of the next VBI
        plb
        rtl
        .a16
@kill:  sep #$20
        .a8
        lda ast
        cmp #2                  ; an attack was running (a loop)
        beq @ks
        cmp #4
        beq @kc
        bra @x
@ks:    lda #4
        sta ast
        stz akcall
        stz akcall + 1
        lda #SND_SCREAM         ; the kill starts: the scream
        jsl CVX_PLAY
        lda #38
        ldx #a2pal_K
        jsr apal
@kc:    rep #$20
        .a16
        inc anow                ; (the cracks keep growing, a step every VBI)
        lda akcall
        lsr a
        bcs @kg                 ; (a frame every 2nd VBI)
        cmp #A2_NKF
        bcs @kg
        tax
        sep #$20
        .a8
        lda a2_thr,x
        sta athr
        rep #$20
        .a16
        txa
        clc
        adc #A2_KILL
        sta afr
        stz ady
        lda anow
        sta anw
        sep #$20
        .a8
        jsr adraw
        bra @kn
        .a16
@kg:    lda anow
        sta anw
        sep #$20
        .a8
        jsr aglass
@kn:    rep #$20
        .a16
        inc akcall
        lda akcall
        cmp #2 * A2_NKF + A2_KHOLD
        bcs :+
        jmp @x
:       sep #$20
        .a8
        stz ast                 ; over (the game's flicker goes on)
        jmp @x
@brk:   sep #$20
        .a8
        lda ast
        cmp #3
        beq @bs
        cmp #2
        beq :+
        jmp @x
:       lda #3
        sta ast
@bs:    lda #$15
        sec
        sbc f:G_C1              ; the step 0..21
        sta abcb
        jsr cbreak              ; the hole, the fist through it and pulled back, the chips (ACODE; the last step freezes)
        jmp @x

; the rise: the picture's offset down (lines) at the 5 composes
adytab: .word 96, 52, 24, 8, 0


        .segment "XCODE"
; ------------------------------------------------------------------ the glass's tint tables (canopy.py)
; a2_tt (pilot.s ACODE, from alien2.inc): [strength][palette index] -> the index drawn for a pixel seen through the frosted glass.
OUTL      = $018400             ; hires.s OUT: the landscape's RGB, channel * 64 + role * 16 + band
RTR       = awrk                ; the landscape's 45 colours: R, G, B, palette index (48 each), distance to the tint (words)
RTG       = awrk + 48
RTB       = awrk + 96
RPI       = awrk + 144
RDT       = awrk + 192
W_BASE    = awrk + 288
W_CNT     = awrk + 289
W_T       = awrk + 290
W_C       = awrk + 292
W_K       = awrk + 294
W_M       = awrk + 296
W_M2      = awrk + 298
W_TR      = awrk + 300
W_TG      = awrk + 302
W_TB      = awrk + 304
W_D       = awrk + 306
W_BEST    = awrk + 308
W_BJ      = awrk + 310
W_I       = awrk + 312
W_DTI     = awrk + 314
W_S       = awrk + 316

; ---- the landscape's tint entries: its colours are written at run time (hires.s OUT), so the tint table's entries for
; palette indices 1..15 (terrain), 16..30 (sky), 32..46 (ridges) are made here: for each colour the blend toward the
; glass tint (200, 226, 244) by 9/32 (weak) and 14/32 (strong), and the nearest of the 45 colours that is nearer to the
; tint than the colour itself (the colour stays if there is none).  Called at the attack's start (cstart): the frost needs them
; from the first blow on.  Work area awrk (bank 5, DBR = 5).
        .a8
        .i16
attbuild:
        phb
        phk
        plb
        lda #1
        ldx #48
        ldy #0
        jsr attgrp
        lda #16
        ldx #0
        jsr attgrp
        lda #32
        ldx #16
        jsr attgrp
        rep #$30
        .a16
        .i16
        ldx #0
        ldy #0
@d:     lda a:RTR,x
        and #$00FF
        sec
        sbc #200
        jsr attabs
        sta a:W_D
        lda a:RTG,x
        and #$00FF
        sec
        sbc #226
        jsr attabs
        clc
        adc a:W_D
        sta a:W_D
        lda a:RTB,x
        and #$00FF
        sec
        sbc #244
        jsr attabs
        clc
        adc a:W_D
        sta a:RDT,y
        inx
        iny
        iny
        cpx #45
        bne @d
        lda #9
        sta a:W_K
        stz a:W_S
        jsr attpass
        lda #14
        sta a:W_K
        lda #256
        sta a:W_S
        jsr attpass
        sep #$20
        .a8
        plb
        rts

; 15 bands: A = first palette index, X = OUT offset, Y = slot (advanced)
        .a8
attgrp: sta a:W_BASE
        lda #15
        sta a:W_CNT
@l:     lda f:OUTL,x
        sta a:RTR,y
        lda f:OUTL + 64,x
        sta a:RTG,y
        lda f:OUTL + 128,x
        sta a:RTB,y
        lda a:W_BASE
        sta a:RPI,y
        inc a:W_BASE
        inx
        iny
        dec a:W_CNT
        bne @l
        rts

        .a16
attabs: bpl :+
        eor #$FFFF
        inc a
:       rts

; A = a channel c, W_T = the tint's, W_K = 9 / 14: A = c + (T - c) * K / 32
attmix: sta a:W_C
        lda a:W_T
        sec
        sbc a:W_C
        bpl @p
        eor #$FFFF
        inc a
        jsr attmul
        eor #$FFFF
        inc a
        bra @a
@p:     jsr attmul
@a:     clc
        adc a:W_C
        rts
attmul: sta a:W_M
        lda a:W_K
        cmp #9
        bne @k
        lda a:W_M
        asl a
        asl a
        asl a
        clc
        adc a:W_M
        bra @s
@k:     lda a:W_M
        asl a
        sta a:W_M2
        asl a
        asl a
        asl a
        sec
        sbc a:W_M2
@s:     lsr a
        lsr a
        lsr a
        lsr a
        lsr a
        rts

; the 45 colours for the strength W_K (table half W_S)
attpass:
        stz a:W_I
@i:     ldx a:W_I
        txa
        asl a
        tay
        lda a:RDT,y
        sta a:W_DTI
        lda #200
        sta a:W_T
        lda a:RTR,x
        and #$00FF
        jsr attmix
        sta a:W_TR
        lda #226
        sta a:W_T
        lda a:RTG,x
        and #$00FF
        jsr attmix
        sta a:W_TG
        lda #244
        sta a:W_T
        lda a:RTB,x
        and #$00FF
        jsr attmix
        sta a:W_TB
        lda #$FFFF
        sta a:W_BEST
        lda a:W_I
        sta a:W_BJ
        ldx #0
        ldy #0
@c:     PUMPW                   ; (C2: 2 x 45 x 45 steps at the attack's start, while the growl plays)
        lda a:RDT,y
        cmp a:W_DTI
        bcs @n
        lda a:RTR,x
        and #$00FF
        sec
        sbc a:W_TR
        jsr attabs
        sta a:W_D
        lda a:RTG,x
        and #$00FF
        sec
        sbc a:W_TG
        jsr attabs
        clc
        adc a:W_D
        sta a:W_D
        lda a:RTB,x
        and #$00FF
        sec
        sbc a:W_TB
        jsr attabs
        clc
        adc a:W_D
        cmp a:W_BEST
        bcs @n
        sta a:W_BEST
        stx a:W_BJ
@n:     inx
        iny
        iny
        cpx #45
        bne @c
        ldx a:W_BJ
        lda a:RPI,x
        and #$00FF
        pha                     ; the entry to draw
        ldx a:W_I
        lda a:RPI,x
        and #$00FF
        clc
        adc a:W_S
        tax
        pla
        sep #$20
        .a8
        sta a:a2_tt,x
        rep #$20
        .a16
        inc a:W_I
        lda a:W_I
        cmp #45
        beq @out
        jmp @i
@out:   rts

        .segment "PILOT"

; ------------------------------------------------------------------ the stars
; Between the tube and the planet approach the game's stars are the four
; players at double width (SIZEP 1, set at $623A): single bits ($80, $20,
; $04, $01) scrolled up one row per ring ($685E). mkpatch.py turns that
; scroll into a native call of stars, which scrolls the same way, then (stars
; phase only) hides the players (COLPM0-3 = 0, the sky is black) and draws
; each star as a 2 x 1 dot at the centre of its 4-pixel dash into approach
; buffer 0 (hr_stars shows it; pixels already used by the pillars or the
; cockpit are left alone). The last frame's dots are erased first. During
; the planet approach ($89 = 2) the game scrolls them every VBI; the dots go
; into the approach buffer being shown (only on its transparent pixels, the
; sky), the players stay hidden.
        .a16
        .i16
stars:  phb
        phk
        plb
        sep #$20
        .a8
        rep #$10
        .i16
        ldx #0                  ; the game's scroll: rows $32..$8A <- $33..
@scr:   lda f:PM + $33,x
        sta f:PM + $32,x
        lda f:PM + $133,x
        sta f:PM + $132,x
        lda f:PM + $233,x
        sta f:PM + $232,x
        lda f:PM + $333,x
        sta f:PM + $332,x
        inx
        cpx #$59
        bne @scr
        lda f:$00008F           ; (lsr $8F)
        lsr a
        sta f:$00008F
        ldx #0                  ; a new bottom row: a star in 1 of 32 ($6898)
@new:   lda f:RANDOM
        and #$1F
        beq :+
        lda #0
        bra :++
:       lda f:RANDOM
        and #3
        phx
        tax
        lda stbits,x
        plx
:       sta stnew,x
        inx
        cpx #4
        bne @new
        lda stnew
        sta f:PM + $8B
        lda stnew+1
        sta f:PM + $18B
        lda stnew+2
        sta f:PM + $28B
        lda stnew+3
        sta f:PM + $38B
        ; stars phase?
        lda f:G_DL
        cmp #$6A
        bne @off
        jsr stmove              ; our star field moves as the game's scrolls
        lda f:G_STPH            ; (>= $80 at first, then counting; 2 at the
        cmp #4                  ; approach)
        bcc @appr
        lda #0                  ; before the approach: buffer 0 (hr_stars)
        bra @drw
@appr:  jsr sthide              ; the approach (approach stars): no dots drawn any more, the last ones stay where they are: hires.s
        jsr strecol             ; hr_appr copies buffer 0 (with them) into buffer 1 and the planet covers them as it rises (the
        bcc @x                  ; dots moving on over the approach were a second star field); C clear: MEMAC busy, the next VBI
        stz stn                 ; (forgotten, not erased)
        stz stn+1
        bra @x
@drw:   jsr stdraw
        bra @x
@off:   stz stinit              ; the next stars phase: a fresh field
        lda stsaved             ; the game's star colours back
        beq :++
        stz stsaved
        ldx #3
:       lda stcol,x
        sta f:G_STCOL,x
        dex
        bpl :-
:       lda stn
        ora stn+1
        beq @x
        lda #$78
        sta f:MCTLSH
        sta f:VB_MCTL
        jsr sterase             ; the approach: remove our dots
        lda #0
        sta f:MCTLSH
        sta f:VB_MCTL
@x:     rep #$30
        .a16
        plb
        rtl
        .a8

stbits: .byte $80, $20, $04, $01

; erase the dots of the last frame (they were drawn on 0 pixels)
sterase:
        ldy #0
@e:     cpy stn
        beq @d
        lda stbank,y
        sta f:VB_MBANK
        rep #$20
        .a16
        tya
        asl a
        tax
        lda stofs,x
        tax
        sep #$20
        .a8
        lda stbank,y            ; (step 2: the dots in the window triangles were drawn on its terrain index: DB_IMG's banks $81..$84)
        cmp #$90
        lda #HR_APSP            ; (the dots were drawn on space pixels)
        bcs :+
        lda #HR_DASHTER
:       sta f:WIN,x
        iny
        bra @e
@d:     stz stn
        stz stn+1
        rts

; approach stars: the dots left in the dashboard's window triangles (DB_IMG, palette 2) get the stars picture's own entries
; (HR_SFP0 dim, HR_SFP1 light): their palette 2 entries ST_IDX..ST_IDX + 2 become the approach glow's (hires.s ap_pal: palette 3
; index i as palette 2 entry i + 128). The window's dots (approach buffer 0, palette 3) keep theirs. A8, X16; C clear: the MEMAC
; window is in use (nothing done), C set: done (or no dots).
        .a8
        .i16
strecol:
        lda stn
        ora stn+1
        beq @ok
        lda f:MCTLSH
        bne @busy
        lda #$78
        sta f:MCTLSH
        sta f:VB_MCTL
        ldy #0
@e:     cpy stn
        beq @d
        lda stbank,y
        cmp #$90                ; (DB_IMG's banks $81..$84; approach buffer 0's $E0..)
        bcs @n
        sta f:VB_MBANK
        rep #$20
        .a16
        tya
        asl a
        tax
        lda stofs,x
        tax
        sep #$20
        .a8
        lda f:WIN,x
        cmp #ST_IDX
        beq @nr
        cmp #ST_IDX + 1
        beq @fr
        cmp #ST_IDX + 2
        bne @n
@fr:    lda #HR_SFP0            ; mid, far: dim
        bra @w
@nr:    lda #HR_SFP1            ; near: light
@w:     sta f:WIN,x
@n:     iny
        bra @e
@d:     lda #0
        sta f:MCTLSH
        sta f:VB_MCTL
@ok:    sec
        rts
@busy:  clc
        rts

; A = the approach buffer (0/1) the dots go into: the shown one, which the
; blitter does not touch (hr_appr shows a buffer once its list is done and
; draws the next list into the other). When the buffer changed, the last
; dots are in the one being redrawn: dropped, not erased.
; the stars' players hidden (their colour shadows 0, the colours kept)
sthide:
.if ST_SHOWPM = 0
        ; the game's dashes: black on the black sky. The launch VBI copies the
        ; shadows $2C0-$2C3 to COLPM0-3 every frame ($52F5), and this routine
        ; only runs on frames the rings move, so the shadows are set to 0 (the
        ; colours are kept for the dots and put back if the stars routine runs
        ; outside the stars phase)
        ldx #3
:       lda f:G_STCOL,x
        beq :+
        sta stcol,x
        lda #1
        sta stsaved
        lda #0
        sta f:G_STCOL,x
        sta f:COLPM0,x
:       dex
        bpl :--
.endif
        rts

stdraw: cmp stbuf
        beq :+
        sta stbuf
        stz stn
        stz stn+1
:       jsr sthide
        lda f:MCTLSH            ; main code using the MEMAC window (hr_appr
        bne @busy               ; writing its list): its bank must stay, the
        lda #$78                ; dots wait for the next VBI
        sta f:MCTLSH
        sta f:VB_MCTL
        jsr sterase
        bra @col
@busy:  rts
@col:   lda #3                  ; the dots' colours: the stars' own (near),
        sta f:VB_PSEL           ; 4 and 8 darker (mid, far)
        jsr stpals
        lda #2                  ; (step 2: palette 2 too: the dots in the dashboard's window triangles)
        sta f:VB_PSEL
        jsr stpals
        lda #3
        sta f:VB_PSEL
        bra stdots
stpals:
.ifdef ST_RED
        lda #$34                ; (calibration: red dots)
.else
        lda stcol
.endif
        ldy #ST_IDX
        jsr stpal
        lda stcol
        jsr lumdn
        ldy #ST_IDX + 1
        jsr stpal
        lda stcol
        jsr lumdn
        jsr lumdn
        ldy #ST_IDX + 2
        jsr stpal
        rts
stdots: ldx #0                  ; the stars (stmove placed them)
@st:    phx
        lda stys + 1,x           ; line
        sta stline
        rep #$20
        .a16
        lda stxs,x
        sta tmp16
        txa
        lsr a
        tax
        lda stl,x               ; depth: width, colour
        and #$00FF
        tay
        sep #$20
        .a8
        lda stwid,y
        sta stw
        lda stidx,y
        sta stci
        jsr stdot
        plx
        inx
        inx
        cpx #2 * ST_N
        bne @st
        lda #0
        sta f:MCTLSH
        sta f:VB_MCTL
        rts

; palette 3 entry Y = Atari colour A (VB_PSEL set)
stpal:  pha
        tya
        sta f:VB_CSEL
        pla
        rep #$20
        .a16
        and #$00FF
        tax
        sep #$20
        .a8
        lda f:TAB,x
        sta f:VB_CR
        lda f:TAB+256,x
        sta f:VB_CG
        lda f:TAB+512,x
        sta f:VB_CB
        rts

        .segment "DFRAMES"      ; (bank 5 $B600.., room after the door frames)
; The star field (depth): ST_N stars, each with an overlay x, a line (8.8)
; and a depth 0 far / 1 mid / 2 near. Each call of the game's scroll moves
; them up by the depth's speed (mid = the game's one line); one that leaves
; the top comes back at the bottom with a new x and depth. The first call of
; a stars phase spreads them over the whole view. A8, X16.
stmove: lda stinit
        bne @go
        lda #1
        sta stinit
        ldx #0
@sd:    jsr strnd               ; x, depth
:       lda f:RANDOM            ; line 0 .. HR_APLN - 1 (step 1: the approach picture is the whole view, 122 lines)
        and #$FF
        cmp #ST_LINES
        bcs :-
        sta stys + 1,x
        lda f:RANDOM
        sta stys,x
        inx
        inx
        cpx #2 * ST_N
        bne @sd
        rts
@go:    ldx #0
@mv:    rep #$20
        .a16
        phx
        txa
        lsr a
        tax
        lda stl,x
        and #$00FF
        asl a
        tay
        plx
        lda stys,x
        sec
        sbc stspd,y
        bcs :+                  ; above the top: a new star at the bottom (step 1: the whole 122-line picture again)
        lda #(ST_LINES - 1) * 256
        sta stys,x
        sep #$20
        .a8
        jsr strnd
        bra :++
        .a16
:       sta stys,x
        sep #$20
        .a8
:       inx
        inx
        cpx #2 * ST_N
        bne @mv
        rts

; star X / 2: a random x (0 .. HR_W - 3) and depth (far 4, mid 3, near 1 in 8)
strnd:  rep #$20
        .a16
:       lda f:RANDOM - 1        ; (bits 8-15: RANDOM; 0-7 another read)
        and #$FF00
        sta acc
        sep #$20
        .a8
        lda f:RANDOM
        rep #$20
        .a16
        and #$00FF
        ora acc
        and #$01FF
        cmp #HR_W - 2
        bcs :-
        sta stxs,x
        sep #$20
        .a8
        phx
        rep #$20
        .a16
        txa
        lsr a
        tax
        lda f:RANDOM
        and #$0007
        tay
        sep #$20
        .a8
        lda stdep,y
        sta stl,x
        plx
        rts

stdep:  .byte 0, 0, 0, 0, 1, 1, 1, 2
stspd:  .word $0080, $0100, $0200 ; lines per call (8.8): far, mid, near
stwid:  .byte 1, 2, 2           ; dot width in pixels
stidx:  .byte ST_IDX + 2, ST_IDX + 1, ST_IDX
        .segment "PILOT"

; the dot at overlay x tmp16 (stw pixels wide, colour stci) on line stline
stdot:  rep #$20
        .a16
        lda stline              ; line * AP_STEP + x
        and #$00FF
        stz stwin
        ldx #HR_APSP
        stx stexp
        cmp #HR_APLN            ; step 2: lines below the picture are the dashboard's window triangles (DB_IMG row line - HR_APLN,
        bcc :+                  ; only where the pixel is the window's terrain index)
        sbc #HR_APLN
        inc stwin
        ldx #HR_DASHTER
        stx stexp
:       sta acc
        asl a                   ; AP_STEP = 336 = 256 + 64 + 16
        asl a
        asl a
        asl a
        sta cx                  ; * 16
        asl a
        asl a                   ; * 64
        clc
        adc cx
        sta cx
        lda acc
        xba                     ; * 256
        clc
        adc cx
        clc
        adc tmp16
        sta cx                  ; offset in the buffer
        stz stcc
        lda stwin
        bne :+                  ; (DB_IMG: no second buffer)
        lda stbuf               ; buffer 1: + HR_APB1 - HR_APBUF0 (step 1: $B000; cx + it can pass 64K: the carry is stcc, a bank step)
        and #$00FF
        beq :+
        lda #(HR_APB1 - HR_APBUF0) & $FFFF
        clc
        adc cx
        sta cx                  ; offset from approach buffer 0
        lda #0
        rol a
        sta stcc
:       jsr stpix
        lda stw
        and #$00FF
        cmp #2
        bcc @sx
        inc cx
        bne @s2
        inc stcc
@s2:    jsr stpix
@sx:    sep #$20
        .a8
        rts


; one dot pixel at approach buffer 0 + cx (A16 in and out): only on 0
        .a16
stpix:  lda stn
        cmp #ST_MAX
        bcs @r
        lda cx
        clc
        ldy stwin
        bne @wb
        adc #HR_APBUF0 & $FFFF
        sta acc
        lda #HR_APBUF0 >> 16
        bra @bb
@wb:    adc #HR_DBIMG & $FFFF   ; (step 2: a window triangle dot: DB_IMG, bank 0..4)
        sta acc
        lda #HR_DBIMG >> 16
@bb:    adc stcc                ; (carry; step 1: + the carry of cx's offset) bits 16-23
        sta tmp
        lda acc                 ; 4K bank = bits 12-19
        xba
        lsr a
        lsr a
        lsr a
        lsr a
        and #$000F
        sta cy
        lda tmp
        and #$000F
        asl a
        asl a
        asl a
        asl a
        ora cy
        sep #$20
        .a8
        ora #$80
        sta f:VB_MBANK
        ldy stn
        sta stbank,y            ; (with bit 7: written as it is)
        rep #$20
        .a16
        lda acc
        and #$0FFF
        tax
        sep #$20
        .a8
        lda f:WIN,x
        cmp stexp
        bne @r8                 ; (step 0c-c: the sky is the opaque space index) a pillar / the planet: not over it
        lda stci
        sta f:WIN,x
        rep #$20
        .a16
        tya
        asl a
        tay
        txa
        sta stofs,y
        inc stn
        rts
@r8:    rep #$20
        .a16
@r:     rts
        .a8

; ------------------------------------------------------------------ data
.assert PIL_W = 24 && PIL_H = 36, error, "pplot: rows of 24 (12 far)"
bufbank:                        ; 4K bank of each overlay buffer
        .byte HR_HB0 >> 12, (HR_HB0 + HR_HBSTEP) >> 12
        .byte (HR_HB0 + 2 * HR_HBSTEP) >> 12, (HR_HB0 + 3 * HR_HBSTEP) >> 12
frmofs: .word pil_art, pil_art + FRAME_N, pil_art + 2 * FRAME_N, pil_art + 3 * FRAME_N
mipofs: .word pil_mip, pil_mip + FRAME_N / 4, pil_mip + FRAME_N / 2, pil_mip + 3 * FRAME_N / 4
mip:    .word 0                 ; 1: far, the 12 x 18 frames
wmax:   .word 0                 ; the frames' last column

step:   .word 0
ox:     .word 0                 ; figure's top left in the overlay (signed)
oy:     .word 0
w2:     .word 0                 ; output columns, rows
h2:     .word 0
rx0:    .word 0                 ; visible rectangle
ry0:    .word 0
rw:     .word 0
rh:     .word 0
base:                           ; 4K bank of the buffer setln works on
base16: .word 0
cx:     .word 0
cy:     .word 0
cnt:    .word 0
cntx:   .byte 0
acc:    .word 0
r:      .word 0
jbeg:   .word 0
jend:   .word 0
fbase:  .word 0
tmp16:  .word 0
tmp:    .byte 0
cbase:  .byte 0                 ; 4K bank of the shown buffer
col0:   .word 0                 ; the figure's first 1x column, playfield row
row0:   .word 0
cw1:    .word 0                 ; ... its 1x size
ch1:    .word 0
cx0:    .word 0                 ; the cut rectangle (1x)
cr0:    .word 0
cw:     .word 0
ch:     .word 0
ci:     .word 0
ck:     .word 0
px:     .word 0
prow:   .word 0
mrow:   .word 0
cmode:  .byte 0, 0              ; 0: restore, 1: clear
mk:     .word 0                 ; the pixel's MASK bits (quarters covered)
pv:     .byte 0, 0              ; ... its value in buffer A (0-3)
hb:     .word 0                 ; halo: quarter
hx:     .word 0
rbit:   .word 0                 ; pplot: this line's MASK bit (even column)
cvalid: .byte 0                 ; a cut is in the shown buffer
ctick:  .byte 0                 ; ... made at this VBI count
smode:  .byte 0                 ; RC2: the saved rectangle is in PS_BUF (1, the blitter) or SAVEBUF (0, the CPU)
psq:    .byte 0                 ; ... BCBs queued for psgo: bit 0 R (restore), bit 1 S (save)
psrun:  .byte 0                 ; ... psgo started them (SBLK held until pswait)
psw:    .byte 0                 ; ... pscom: the BCB's width, height
psh:    .byte 0
svalid: .byte 0                 ; a rectangle is saved:
stick:  .byte 0                 ; ... at this VBI count
sbase:  .byte 0                 ; ... in this buffer (4K bank)
srx0:   .word 0
sry0:   .word 0
srw:    .byte 0
srh:    .byte 0, 0
stn:    .word 0                 ; the stars: dot pixels drawn (stbank, stofs)
stline: .byte 0
stw:    .byte 0                 ; ... the dot: width, colour
stci:   .byte 0
stinit: .byte 0                 ; 0: spread the stars at the next move
stnew:  .byte 0, 0, 0, 0
stcol:  .byte $0C, $0C, $0C, $0C ; the stars' colours (COLPM0-3 shadows), kept
stsaved: .byte 0
stwin:  .word 0                 ; stdot: the dot is in DB_IMG's window (step 2)
stexp:  .word 0                 ; ... the pixel value it may be drawn over (HR_APSP, or HR_DASHTER in the window)
stcc:   .word 0                 ; stdot: the bank carry of the dot's offset in the buffer (step 1)
stbuf:  .byte 0                 ; approach buffer of the dots                ; 1: the shadows are 0 (put stcol back)
ast:    .byte 0                 ; the alien: 0 off, 1 rise, 2 loop, 3 break, 4 kill
asnf:   .byte 0                 ; ... the first bang is still to come (its punch growl is left out: the opening growl has it)
arise:  .byte 0                 ; ... rise composes drawn
ak:     .byte 0                 ; ... compose of the bang's cycle (0 = the bang)
afirst: .byte 0                 ; ... the first loop compose (slot 0 is on the screen)
abangs: .byte 0                 ; ... bangs so far (the blow k)
athr:   .byte 255               ; ... glass pixels with d > athr are gone (the repair)
acf:    .byte 0                 ; the loop frame on the screen (0..63)
atgt:   .byte 0                 ; ... the one to show
adn:    .byte 0                 ; aplay: a frame was drawn
adirty: .res 128                ; adec: the lines written by the frame
anx:    .byte 0                 ; the next bang's punch cycle
acyc:   .byte 0                 ; ... this bang's
apm:    .byte 0
adrw:   .byte 0                 ; agrow: 1 = draw the new pixels
amode:  .byte 0
acol:   .byte 0
ash:    .byte 0
axt:    .word 0
axn:    .word 0
axm:    .byte 0
anow:   .word 0                 ; the attack's clock (VBIs, +5 a compose)
anw:    .word 0                 ; ... now, at the frame / tick being served
atn:    .word 0                 ; ... the next VBI of the compose
afr:    .word 0                 ; the frame being drawn, its first line
ady:    .word 0
aptr:   .word 0
akcall: .word 0
atb:    .word 0
aln:    .word 0
ablk:   .word 0
apos:   .word 0
abln:   .word 0
awb:    .word 0
abgd:   .word 0
anr:    .word 0
atmp:   .word 0
aplx:   .word 0
acx:    .word 0
acy:    .word 0
aszw:   .word 0
adyy:   .word 0
ahalf:  .word 0
alo:    .word 0
ahi:    .word 0
axl:    .word 0
axr:    .word 0
ax2:    .word 0
wst:    .byte 0                 ; the door camera: 0 down, 3 up
dtick:  .byte 0                 ; ... last VBI count
dfr:    .byte 0, 0              ; ... the pilot's frame (0 idle, 1 fist back, 2 knock)
dkt:    .byte 0                 ; ... wait frames since the knock
xf:     .byte 0, 0              ; ... its endings: the frame (xrender),
xn:     .byte 0, 0              ; ... frames left, VBIs left
dcnt:   .byte 0                 ; ... VBIs since the last knock / wait frame
dstp:   .byte 0                 ; ... the rise / the lowering: the step (0..DSTEPS)
dh:     .byte 0                 ; ... rows shown now (the top ones of the image, ending on its bottom row)
dhp:    .byte 0                 ; ... rows shown before
dnr:    .byte 0                 ; dout / dgrab: rows
dsp:    .word 0                 ; ... the bank-5 side's address of the row
dop:    .word 0                 ; ... DB_IMG's offset of the row (DCY0 * HR_W + DCX0 +)
dn1:    .word 0                 ; ... bytes of a row up to the window's end
dxs:    .word 0                 ; dovl: the frame's source (bank dxb), the destination in WBUF
dxd:    .word 0
dxb:    .byte 0
dxw:    .word 0
dbk:    .byte 0
dro:    .word 0
dt1:    .word 0
dt2:    .word 0
mula:   .word 0
mulb:   .word 0
mulr:   .word 0, 0
mt:     .word 0, 0
mb2:    .word 0
pil_n = * - pdraw
        .segment "TRI"          ; (bank 5 $F000.., after the door camera's scene: pilot.cfg)
; ------------------------------------------------------------------ the part below the view (DB_IMG's window triangles)
; The overlay shows the draw buffer's lines 0..HR_LINES - 1; below them (landscape lines HR_FVIEW .. HR_FVIEW + 40 = DB_IMG
; rows 0..40) the dashboard's window triangles hold a copy of SB (panel.s sbflip, at each flip: none during the rescue, so the
; copy of the last flip stays). The figure's rows there are drawn straight into DB_IMG (palette 2: colour code c = entry
; P2OFF + c), only on window pixels (genhr.py tw_l / tw_r: x < tw_l[y] or x >= tw_r[y]), after the DB_IMG pixels under the
; window part were saved (TSAVE) and the last frame's put back. Another save than the main buffer's: the next flip copies SB
; over the triangles anyway, so a save older than 8 VBIs (a gap in the walk) is dropped as there. Not while the door camera is
; up (it uses DB_IMG's rows 0..33 at x 271.. and its own save). A8 X16, MEMAC on, DBR = 5.
; palette 2 entry P2OFF + Y := the colour X (pent, A8; Y = the entry's index PIL_PAL + c - PIL_PAL)
        .a8
        .i16
pent2:  lda #2
        sta f:PV_PSEL
        tya
        clc
        adc #P2OFF
        sta f:PV_CSEL
        lda f:TAB,x
        sta f:PV_CR
        lda f:TAB+256,x
        sta f:PV_CG
        lda f:TAB+512,x
        jsl PV_CB
        lda #1
        sta f:PV_PSEL
        rts

; DB_IMG offset A (16-bit, A16 in; row * HR_W + x) -> the window (X = its offset, A8 out; the bank is selected)
        .a16
tmap:   pha
        xba
        and #$00FF
        lsr a
        lsr a
        lsr a
        lsr a
        sep #$20
        .a8
        clc
        adc #DC_BANK0
        cmp tbk
        beq :+
        sta tbk
        sta f:VB_MBANK
:       rep #$20
        .a16
        pla
        and #$0FFF
        tax
        sep #$20
        .a8
        rts

; A16 = DB_IMG row y -> y * HR_W (336 = 256 + 64 + 16)
        .a16
trowo:  asl a
        asl a
        asl a
        asl a
        sta tt1                 ; 16 y
        asl a
        asl a
        sta tt2                 ; 64 y
        asl a
        asl a                   ; 256 y
        clc
        adc tt1
        adc tt2
        rts

; the row ty (A16 in, DB_IMG row): trow = its offset, twl / twr = its window runs. A16.
        .a16
trow_:  tax
        asl a
        tay
        lda tw_r,y
        sta twr
        txa
        and #$00FF
        tax
        lda tw_l,x
        and #$00FF
        sta twl
        txa
        jsr trowo
        sta trow
        rts

; save (tmode 0) / put back (1) the window pixels of the rectangle tx0, ty0, tw x th: bank 5 TSAVE + (row * tw + column).
; A8 X16 in and out (A16 inside).
        .a8
tsr:    rep #$20
        .a16
        stz tr_i
        stz tr_r
@row:   lda ty0
        clc
        adc tr_r
        jsr trow_
        lda tx0
        sta txx
        stz tr_c
@px:    lda txx
        cmp twl
        bcc @in
        cmp twr
        bcc @skip
@in:    clc
        adc trow
        jsr tmap                ; (A8)
        ldy tr_i
        lda tmode
        bne @put
        lda f:WIN,x
        sta TSAVE,y
        bra @n
@put:   lda TSAVE,y
        sta f:WIN,x
@n:     rep #$20
        .a16
@skip:  inc tr_i
        inc txx
        inc tr_c
        lda tr_c
        cmp tw
        bne @px
        inc tr_r
        lda tr_r
        cmp th
        bne @row
        sep #$20
        .a8
        rts

; the last frame's window pixels back (unless too old), the save dropped. A8 X16, MEMAC on.
trst:   lda #$FF
        sta tbk
        lda tsvalid
        beq @x
        stz tsvalid
        lda f:G_TICK
        sec
        sbc tstick
        cmp #9
        bcs @x
        rep #$20
        .a16
        lda ts_x
        sta tx0
        lda ts_y
        sta ty0
        lda ts_w
        sta tw
        lda ts_h
        sta th
        sep #$20
        .a8
        lda #1
        sta tmode
        jsr tsr
@x:     rts

; the door camera is about to rise (dbegin): the last figure's pixels out of the main buffer (SAVEBUF) and of the window
; triangles (TSAVE), both saves dropped, before the camera grabs DB_IMG; nothing flips until the systems come on, so they would stay.
pclr:   jsr pinval              ; (RC2)
        jsr dmon
        jsr prest
        jsr psgo                ; (RC2: the blitter's restore, done before the camera grabs DB_IMG)
        jsr pswait
        stz svalid
        jsr trst
        stz tsvalid
        jmp dmoff

; the HUD in front of the figure: the shown buffer's tail (hires.s hr_fend records its slot 3, HR_HUD): the pillars, the
; ladders, the heading tape, the score (its rectangle restored from the frame's clean copy first) and the bars are blitted again over the pixels the figure just wrote (the lists are
; still in VRAM: nothing redraws a buffer during the walk). They are the very BCBs of the frame, so whatever that frame showed
; of the HUD stays on top, and with the systems off (the chain ends after the pillars and the score: panel.s plad) nothing but those comes back.
; The figure's own pixels in the top band (buffer lines 0..HR_FOFF - 1) are what that hides; the save (SAVEBUF) holds the clean
; pixels, so the next frame's put-back is unaffected. Under the SB lock (the VBI's window copy waits), the blitter idle before
; and after. A8 X16 in and out, MEMAC on.
        .a8
        .i16
phud:   lda rw
        beq @x                  ; (nothing drawn into the main buffer)
        rep #$20
        .a16
        lda f:HDRAW
        and #$00FF
        clc
        adc #HR_NBUF - 1        ; the shown buffer: the one before the one being drawn
        and #HR_NBUF - 1
        asl a
        asl a
        tax
        sep #$20
        .a8
        lda f:HR_HUD + 2,x      ; (0: no flight frame has built its list yet)
        beq @x
        lda f:SBLK
        inc a
        sta f:SBLK
:       lda f:VB_BLIT
        bne :-
        lda f:HR_HUD,x
        sta f:VB_BLADR
        lda f:HR_HUD + 1,x
        sta f:VB_BLADR + 1
        lda f:HR_HUD + 2,x
        sta f:VB_BLADR + 2
        lda #1
        BSTART 31
:       lda f:VB_BLIT
        bne :-
        lda f:SBLK
        dec a
        sta f:SBLK
@x:     rts

ttri:   lda f:DCAM
        beq :+
        rts
:       jsr trst
        rep #$20
        .a16
        lda oy                  ; the figure's rows r0 .. r1 - 1 below the view: DB_IMG rows oy + r - HR_FVIEW, 0 .. SB_N - 1
        clc
        adc h2
        sec
        sbc #HR_FVIEW
        bpl :+
        brl @none
:
        bne :+
        brl @none
:
        lda #HR_FVIEW
        sec
        sbc oy
        bpl :+
        lda #0
:       sta tr0
        lda #HR_FVIEW + HR_SBN
        sec
        sbc oy
        bpl :+
        brl @none
:
        cmp h2
        bcc :+
        lda h2
:       sta tr1
        sec
        sbc tr0
        bcs :+
        brl @none
:
        bne :+
        brl @none
:
        sta th
        lda #0                  ; the columns j0 .. j1 - 1 inside the screen
        sec
        sbc ox
        bpl :+
        lda #0
:       sta tj0
        lda #HR_W
        sec
        sbc ox
        bpl :+
        brl @none
:
        cmp w2
        bcc :+
        lda w2
:       sta tj1
        sec
        sbc tj0
        bcs :+
        brl @none
:
        bne :+
        brl @none
:
        sta tw
        lda ox
        clc
        adc tj0
        sta tx0
        lda oy
        clc
        adc tr0
        sec
        sbc #HR_FVIEW
        sta ty0
        sep #$20
        .a8
        stz tmode               ; save
        jsr tsr
        rep #$20
        .a16
        lda tx0                 ; kept for the next frame's put-back
        sta ts_x
        lda ty0
        sta ts_y
        lda tw
        sta ts_w
        lda th
        sta ts_h
        sep #$20
        .a8
        lda #1
        sta tsvalid
        lda f:G_TICK
        sta tstick
        ; the columns' source x (as pplot: the mip frames far away, mirrored)
        rep #$20
        .a16
        stz mip
        lda #PIL_W - 1
        sta wmax
        lda step
        cmp #$0200
        bcc :+
        ldy xart
        bne :+
        inc mip
        lda #PIL_W / 2 - 1
        sta wmax
:       lda #0
        sta acc
        ldx #0
@col:   lda acc
        xba
        and #$00FF
        ldy mip
        beq :+
        lsr a
:       sta tmp16
        lda f:G_MIRR
        and #$00FF
        beq :+
        lda wmax
        sec
        sbc tmp16
        sta tmp16
:       sep #$20
        .a8
        lda tmp16
        sta colsrc,x
        rep #$20
        .a16
        lda acc
        clc
        adc step
        sta acc
        inx
        cpx w2
        bne @col
        lda f:G_FRAME           ; the frame's art
        and #3
        asl a
        tax
        lda frmofs,x
        ldy mip
        beq :+
        lda mipofs,x
:       ldy xart
        beq :+
        tya
:       sta fbase
        lda #0                  ; source y = tr0 * step (8.8)
        sta acc
        ldx tr0
        beq @rows
:       clc
        adc step
        dex
        bne :-
        sta acc
@rows:  lda tr0
        sta tr_r
@row:   lda oy
        clc
        adc tr_r
        sec
        sbc #HR_FVIEW
        jsr trow_               ; (DB row)
        lda acc                 ; the source row's art address
        xba
        and #$00FF
        ldy mip
        beq :+
        lsr a
:       sta tmp16
        asl a
        clc
        adc tmp16
        asl a
        asl a                   ; * 12
        ldy mip
        bne :+
        asl a                   ; * 24
:       clc
        adc fbase
        sta @artld + 1
        sep #$20
        .a8
        lda xbnk
        sta @artld + 3
        rep #$20
        .a16
        lda ox
        clc
        adc tj0
        sta txx
        ldy tj0
@px:    lda txx
        cmp twl
        bcc @in
        cmp twr
        bcc @skip
@in:    lda colsrc,y
        and #$00FF
        tax
        sep #$20
        .a8
@artld: lda f:pil_art + $050000,x
        beq @s8
        clc
        adc #P2OFF
        sta tcode
        rep #$20
        .a16
        lda trow
        clc
        adc txx
        jsr tmap                ; (A8)
        lda tcode
        sta f:WIN,x
@s8:    rep #$20
        .a16
@skip:  inc txx
        iny
        cpy tj1
        bne @px
        lda acc
        clc
        adc step
        sta acc
        inc tr_r
        lda tr_r
        cmp tr1
        beq @done
        brl @row
@done:  sep #$20
        .a8
        rts
@none:  sep #$20
        .a8
        rts

tbk:    .byte 0                 ; the window's current bank
tmode:  .byte 0
tcode:  .byte 0
tsvalid: .byte 0                ; the last frame's window pixels are saved (TSAVE) ...
tstick: .byte 0                 ; ... at this G_TICK
ts_x:    .word 0                 ; ... the rectangle: x, DB_IMG row, width, rows
ts_y:    .word 0
ts_w:    .word 0
ts_h:    .word 0
tx0:    .word 0                 ; the rectangle being saved / put back / drawn
ty0:    .word 0
tw:     .word 0
th:     .word 0
tr0:    .word 0
tr1:    .word 0
tj0:    .word 0
tj1:    .word 0
tr_r:   .word 0
tr_c:   .word 0
tr_i:   .word 0
txx:    .word 0
trow:   .word 0                 ; the row's DB_IMG offset, its window runs
twl:    .word 0
twr:    .word 0
tt1:    .word 0
tt2:    .word 0
.assert HR_SBN * 48 <= $0800, error, "TSAVE: bank 5 $4000-$47FF"
        .segment "PILOT"
        .include "build/pilot.inc"      ; PIL_W, PIL_H, PIL_PAL, pil_art
        .include "build/hrpl.inc"       ; pl_lo / pl_hi: the flight pillars per view line
        .include "build/alien2.inc"     ; the alien animation: frame table symbols, palettes, windshield tables
        .segment "ACODE"
; ------------------------------------------------------------------ the canopy's glass (canopy.py; 2026-11-22, replaces the
; crack sets and the shatter): one crack web that grows blow by blow, and the fist punching through on the last blow.
; Data (alien2.inc A2C_*, in bank $19 from A2_BASE, long addressing): the web entries sorted by damage threshold th6
; (word x | th6 << 9 | shadow << 15, byte y | frost << 7, byte d = the kill's repair distance), the glint arcs, dtab
; [N][k] = D(k, N) (th6), the break's box map / spans / rim + band list / chips.
; Blow k of N (N = the game's blows left $292E + 1 at the first bang) sets the target aD6 = D(k, N): 0.15 on blow 1, 1.0 on the
; last ($292E = 0 at the bang: the game's dec then breaks, $7DFD), linear between.  The growth front runs from the previous
; target at 5 th6 a VBI (4 px / VBI) to aD6; agrow draws the entries up to it (cursor acur).
; Frost entries tint the pixel under them (a2_tt, strong); a memo per entry (afm: the pixel under it, what was written) makes the
; redraw idempotent: a pixel that still holds our tint is left alone, a pixel the frame decode rewrote is tinted again.  The
; glint (16 VBIs after a blow but the last), the chips (the break) and the rim / band (the break) keep their memos the same way;
; the glint and the chips are taken off again before anything else is drawn in a VBI.
GLEFT     = $00292E             ; the game's blows left (set after the rise, dec at each bang's compose end)

        .a8
        .i16
; --- the attack starts (astart; A8 X16): the glass layer reset, the landscape's tint entries
cstart: rep #$20
        .a16
        lda #A2C_W
        sta acur
        sta acur0
        stz aD6
        stz aDp
        stz atk
        stz cgn
        stz ccn
        sep #$20
        .a8
        stz aN
        stz alast
        stz amapm
        stz agst
        stz abfn
        jmp attbuild

; --- a bang (aframe; A8 X16): blow k = abangs + 1, its damage target, the glint
cbang:  jsr amon                ; (the last blow's glint is taken off: agi changes)
        jsr cgres
        jsr amoff
        lda abangs
        bne @k
        lda f:GLEFT             ; the first blow: N = the blows left + 1 (the game's $292E >= 1 here: N >= 2)
        inc a
        cmp #A2C_NMAX
        bcc :+
        lda #A2C_NMAX - 1
:       sta aN
@k:     lda abangs
        cmp #255
        beq :+
        inc abangs              ; k
:       rep #$20
        .a16
        lda aD6                 ; the previous target: where the front starts
        sta aDp
        lda anow                ; the bang's VBI (the compose's VBI 0)
        sta atk
        sep #$20
        .a8
        lda f:GLEFT
        bne @mid
        lda #1                  ; the last blow: the web runs out to the full damage, no glint
        sta alast
        stz agst
        lda #63
        sta aD6
        stz aD6 + 1
        rts
@mid:   rep #$20
        .a16
        lda aN
        and #$00FF
        asl a
        asl a
        asl a
        sta atw                 ; N * 8
        asl a
        clc
        adc atw                 ; N * 24 (A2C_NMAX)
        sta atw
        lda abangs
        and #$00FF
        cmp #A2C_NMAX
        bcc :+
        lda #A2C_NMAX - 1
:       clc
        adc atw
        tax
        lda f:A2_BASE + A2C_DTAB,x
        and #$00FF
        sta aD6
        tax
        lda f:A2_BASE + A2C_GSEL,x      ; the glint arc for this damage (radius 4 + 22 D)
        and #$00FF
        asl a
        sta agi
        sep #$20
        .a8
        lda #1
        sta agst
        rts

; --- the last blow's compose (aframe @slot; A8, A = the scheduled frame or $FF): after the bang VBI the frame after the impact is
; held (the impact frame carries the knock star; the break's push holds the same frame)
clastf: pha
        lda alast
        beq @k
        lda atn
        beq @k
        pla
        rep #$20
        .a16
        lda acyc
        and #$00FF
        tay
        sep #$20
        .a8
        lda a2_imp1,y
        rts
@k:     pla
        rts

; --- one VBI's growth without a frame (atick, the kill's odd VBIs; A8): the glint off, the new entries, the glint on
aglass: jsr amon
        jsr cgres
        lda #1
        sta adrw
        jsr agrow
        jsr cgdraw
        jmp amoff

; --- the growth front (A8; anw = now): the cursor moves over the entries with th6 <= the front; drawn when adrw = 1
        .a8
agrow:  lda abangs
        bne :+
        rts
:       rep #$20
        .a16
        lda anw
        sec
        sbc atk                 ; VBIs since the bang
        bpl :+
        lda #0
:       cmp #13
        bcc :+
        lda #13                 ; (13 * 5 >= 63)
:       sta aage
        asl a
        asl a
        clc
        adc aage                ; 5 th6 a VBI = 4 px / VBI
        clc
        adc aDp
        cmp aD6
        bcc :+
        lda aD6
:       sta afront
        stz amode               ; (an entry beyond the repair radius is not drawn at all)
        ldx acur
@e:     PUMPQ
        cpx #A2C_W + 4 * A2C_WN
        bcs @done
        lda f:A2_BASE,x
        and #$7E00              ; th6
        xba
        lsr a
        cmp afront
        beq :+
        bcs @done               ; not yet
:       lda adrw
        and #$00FF
        beq :+
        phx
        jsr apx
        plx
:       inx
        inx
        inx
        inx
        bra @e
@done:  stx acur
        lda adrw
        and #$00FF
        beq :+
        stx acur0               ; (drawn: not new any more)
:       sep #$20
        .a8
        rts

; --- the web after a frame decode (A8; MEMAC on): the new entries (from acur0) on the lines the frame did not write (adec's crow
; drew the written ones).  acfull = 1 (cdirty): every visible entry on the lines marked in adirty.  The kill's repair (athr < 255):
; every line (crow leaves those frames to this pass).
        .a8
acrack: lda abangs
        beq @x
        lda #1
        sta amode
        lda athr
        cmp #255
        beq :+
        jsr cdirty              ; the repair removes glass pixels anywhere
:       rep #$20
        .a16
        ldx acur0
        lda acfull
        and #$00FF
        beq @e
        ldx #A2C_W
@e:     PUMPQ
        cpx acur
        bcs @nx
        lda f:A2_BASE + 2,x     ; y
        and #$007F
        tay
        lda acfull
        and #$00FF
        bne @fu
        lda a:adirty,y          ; after a decode: a new entry on a line the frame did not write
        and #$00FF
        bne @s
        bra @d
@fu:    lda a:adirty,y          ; full: the marked lines
        and #$00FF
        beq @s
@d:     phx
        jsr apx
        plx
@s:     inx
        inx
        inx
        inx
        bra @e
@nx:    stx acur0
        sep #$20
        .a8
        stz acfull
@x:     rts

; --- the glass of view line aln after adec wrote it (A16; DBR = 5; MEMAC: any page): the line's web entries shown so far, after
; the break the line's rim / band entries.  Not in the kill's repair (acrack redraws every line then).
        .a16
crow:   lda abangs
        and #$00FF
        beq @x0
        lda athr
        and #$00FF
        cmp #255
        beq :+
@x0:    rts                     ; (C2: the loops' pump made @x too far for the branches)
:
        sep #$20
        .a8
        lda #1
        sta amode
        rep #$20
        .a16
        lda aln
        asl a
        tax
        lda a2_rowi,x
        sta crp
        lda a2_rowi + 2,x
        sta cre
@e:     PUMPW                   ; (C2: the Covox's clock: a dense line's entries took many VCOUNT ticks, the creature sounds slipped)
        ldx crp
        cpx cre
        bcs @b
        lda a2_rowl,x           ; the entry (the line's are in th order: the first one not shown ends it)
        cmp acur
        bcs @b
        inx
        inx
        stx crp
        tax
        jsr apx
        bra @e
@b:     lda amapm
        and #$0001
        beq @x
        lda aln
        sec
        sbc #A2C_BY0
        cmp #A2C_BH
        bcs @x
        asl a
        tax
        lda a2_bri,x
        sta crp
        lda a2_bri + 2,x
        sta cre
@r:     PUMPW
        ldy crp
        cpy cre
        bcs @x
        tya
        asl a
        clc
        adc #A2C_BRK
        tax
        jsr cbr1
        iny
        iny
        sty crp
        bra @r
@x:     rts

; --- the pixel (cwx, cwy) in the window (A16): MEMAC page selected, X = its offset from WIN; Y kept
        .a16
cwin:   lda cwy
        lsr a
        lsr a
        lsr a
        sep #$20
        .a8
        clc
        adc cbase
        ora #$80
        sta f:VB_MBANK
        rep #$20
        .a16
        lda cwy
        and #7
        xba
        asl a                   ; (y & 7) * 512
        clc
        adc cwx
        tax
        rts

; --- the break box's flags of (cwx, cwy) (A16 in, A8 out: 0 outside the box)
        .a16
cmapf:  lda cwy
        sec
        sbc #A2C_BY0
        cmp #A2C_BH
        bcs @o
        asl a
        tax
        lda a2_mrow,x
        sta atw
        lda cwx
        sec
        sbc #A2C_BX0
        cmp #A2C_BW
        bcs @o
        clc
        adc atw
        tax
        sep #$20
        .a8
        lda f:A2_BASE + A2C_MAP,x
        rts
        .a16
@o:     sep #$20
        .a8
        lda #0
        rts

; --- one web entry (A16; X = its offset from A2_BASE; MEMAC on): drawn, or (amode 1, beyond athr) put back.  After the break the
; entries on the hole / rim / band are not drawn, while the arm pushes through not those on the region around the hole either.
; An entry at or after acur0 is new: a frost entry takes the pixel under it whatever its memo holds.
        .a16
apx:    stx axe
        lda f:A2_BASE + 2,x     ; y | frost << 7 (low), d (high)
        sta axt
        and #$007F
        sta cwy
        lda f:A2_BASE,x         ; x | th6 << 9 | shadow << 15
        sta axn
        and #$01FF
        sta cwx
        sep #$20
        .a8
        lda amapm
        beq @nm
        rep #$20
        .a16
        jsr cmapf
        .a8
        and amapm               ; (bit 0: broken, the hole / rim / band; bit 1: pushing, the region around the hole)
        beq @nm
        rep #$20
        .a16
        rts
        .a8
@nm:    stz axm
        lda axt + 1             ; d
        cmp athr
        beq @in
        bcc @in
        lda amode               ; beyond the repair radius
        bne @bgm
        rep #$20
        .a16
        rts
        .a8
@bgm:   inc axm
@in:    rep #$20
        .a16
        jsr cwin                ; X = the window offset
        sep #$20
        .a8
        bit axt                 ; (N = bit 7 of y: frost)
        bmi @fr
        lda axm
        bne @bg
        lda #A2_PCRACK
        bit axn + 1
        bpl :+
        lda #A2_PCRACKSH
:       sta f:WIN,x
        rep #$20
        .a16
        rts
        .a8
@bg:    rep #$20                ; the background: y * 512 + x in bank $1F
        .a16
        txy                     ; Y = window offset
        lda cwy
        xba
        asl a
        clc
        adc cwx
        tax
        sep #$20
        .a8
        lda f:A2BG,x
        tyx
        sta f:WIN,x
        rep #$20
        .a16
        rts
@fr:    rep #$20                ; frost: the memo afm + (entry - A2C_W) / 2: the pixel under it, the tint written
        lda axe
        sec
        sbc #A2C_W
        lsr a
        tay
        lda axe
        cmp acur0               ; C = 1: a new entry
        sep #$20
        .a8
        lda axm
        bne @frm
        bcs @frn
        lda f:WIN,x
        cmp afm + 1,y
        beq @fre                ; still our tint
        bra @frt
@frn:   lda f:WIN,x
@frt:   sta afm,y               ; the pixel under the glass
        phx
        rep #$20
        .a16
        and #$00FF
        tax
        sep #$20
        .a8
        lda a2_tt + 256,x       ; its strong tint
        plx
        sta afm + 1,y
        sta f:WIN,x
@fre:   rep #$20
        .a16
        rts
        .a8
@frm:   lda f:WIN,x             ; the repair: our tint taken back off (a pixel the frame rewrote stays)
        cmp afm + 1,y
        bne @fre
        lda afm,y
        sta f:WIN,x
        bra @fre

; --- the glint: an arc of SHARD pixels on the dome's lit side for 8 VBIs after a blow, then the strong tint of the pixel for 8
; (A8; MEMAC on): drawn last in a VBI (crack pixels are left as they are), taken off first (cgres)
        .a8
cgdraw: lda agst
        beq @x
        rep #$20
        .a16
        lda anw
        sec
        sbc atk
        cmp #16
        bcc :+
        sep #$20
        .a8
        stz agst                ; over
@x:     rts
        .a16
:       sta cga                 ; the glint's age
        ldx agi
        lda f:A2_BASE + A2C_GLI,x
        sta cgp
        sta cgp0
        lda f:A2_BASE + A2C_GLI + 2,x
        sta cge
        ldy #0
@p:     ldx cgp
        cpx cge
        bcs @d
        lda f:A2_BASE,x         ; x | y << 9
        inx
        inx
        stx cgp
        pha
        and #$01FF
        sta cwx
        pla
        xba
        lsr a
        and #$007F
        sta cwy
        jsr cwin
        sep #$20
        .a8
        lda f:WIN,x
        sta cgs,y               ; the pixel under it
        cmp #A2_PCRACK
        beq @k
        cmp #A2_PCRACKSH
        beq @k
        lda cga
        cmp #8
        bcs @h
        lda #A2_PSHARD
        bra @w
@h:     lda cgs,y
        phx
        rep #$20
        .a16
        and #$00FF
        tax
        sep #$20
        .a8
        lda a2_tt + 256,x       ; half way: the strong tint of the pixel
        plx
@w:     sta f:WIN,x
@k:     lda f:WIN,x
        sta cgs + 1,y           ; what is there now
        rep #$20
        .a16
        iny
        iny
        bra @p
@d:     sty cgn
        sep #$20
        .a8
        rts

; --- the glint's pixels back (A8; MEMAC on): where it still shows, the pixel that was under it
        .a8
cgres:  rep #$20
        .a16
        lda cgn
        beq @x
        lda cgp0
        sta cgp
        ldy #0
@p:     cpy cgn
        bcs @d
        ldx cgp
        lda f:A2_BASE,x
        inx
        inx
        stx cgp
        pha
        and #$01FF
        sta cwx
        pla
        xba
        lsr a
        and #$007F
        sta cwy
        jsr cwin
        sep #$20
        .a8
        lda f:WIN,x
        cmp cgs + 1,y
        bne :+
        lda cgs,y
        sta f:WIN,x
:       rep #$20
        .a16
        iny
        iny
        bra @p
@d:     stz cgn
@x:     sep #$20
        .a8
        rts

; --- the chips of the break's callback abcb (A8; MEMAC on): 2-3 px each falling off the lower rim, the pixels under them kept
        .a8
ccdraw: rep #$20
        .a16
        lda abcb
        and #$00FF
        asl a
        tax
        lda f:A2_BASE + A2C_CHI,x
        sta ccp
        sta ccp0
        lda f:A2_BASE + A2C_CHI + 2,x
        sta cce
        ldy #0
@p:     ldx ccp
        cpx cce
        bcs @d
        lda f:A2_BASE,x         ; x
        sta cwx
        lda f:A2_BASE + 2,x     ; y, colour
        sta axt
        and #$00FF
        sta cwy
        txa
        clc
        adc #4
        sta ccp
        jsr cwin
        sep #$20
        .a8
        lda f:WIN,x
        sta ccs,y
        lda axt + 1
        sta f:WIN,x
        sta ccs + 1,y
        rep #$20
        .a16
        iny
        iny
        bra @p
@d:     sty ccn
        sep #$20
        .a8
        rts

; --- the chips off again, the last one first (they may overlap) (A8; MEMAC on)
        .a8
ccres:  rep #$20
        .a16
        ldy ccn
        beq @x
@p:     dey
        dey
        tya
        asl a                   ; (entry i at ccp0 + 4 i; Y = 2 i)
        clc
        adc ccp0
        tax
        lda f:A2_BASE,x
        sta cwx
        lda f:A2_BASE + 2,x
        and #$00FF
        sta cwy
        jsr cwin
        sep #$20
        .a8
        lda f:WIN,x
        cmp ccs + 1,y
        bne :+
        lda ccs,y
        sta f:WIN,x
:       rep #$20
        .a16
        cpy #0
        bne @p
        stz ccn
@x:     sep #$20
        .a8
        rts

; --- the rim and the crushed band around the hole (after the break; A8; MEMAC on): each entry's memo (abm: the pixel under it,
; what was written); abfn = 1 takes the pixel under it whatever the memo holds.  While the arm pushes through, an entry of the
; region around the hole over an alien pixel (not the landscape's, bank $1F) shows the alien: the fist is in front of the glass.
        .a8
cbrkd:  lda amapm
        and #1
        bne :+
        rts
:       rep #$20
        .a16
        ldx #A2C_BRK
        ldy #0
@e:     PUMPQ
        cpy #2 * A2C_BRKN
        bcs @d
        phx
        phy
        jsr cbr1
        ply
        plx
        inx
        inx
        inx
        inx
        iny
        iny
        bra @e
@d:     sep #$20
        .a8
        stz abfn
        rts

; one rim / band entry (A16; X = its offset from A2_BASE, Y = 2 * its index: the memo abm; MEMAC: any page; Y kept)
        .a16
cbr1:   lda f:A2_BASE,x
        sta axn                 ; x | grow << 15
        and #$01FF
        sta cwx
        lda f:A2_BASE + 2,x
        sta axt                 ; y, colour (0: the strong tint of the pixel)
        and #$00FF
        sta cwy
        jsr cwin
        sep #$20
        .a8
        lda f:WIN,x
        sta cpb                 ; the window's pixel
        lda abfn
        bne @new
        lda cpb
        cmp abm + 1,y
        beq @nx                 ; ours, unchanged
@new:   lda cpb
        sta abm,y               ; the pixel under the glass
        lda amapm
        and #2
        beq @gl
        bit axn + 1
        bpl @gl
        phx                     ; pushing through, an entry around the hole: the landscape's pixel here?
        rep #$20
        .a16
        lda cwy
        xba
        asl a
        clc
        adc cwx
        tax
        sep #$20
        .a8
        lda f:A2BG,x
        plx
        cmp cpb
        beq @gl
        lda cpb                 ; the alien (the arm): it stays in front
        bra @wr
@gl:    lda axt + 1
        bne @wr
        phx
        rep #$20
        .a16
        lda cpb
        and #$00FF
        tax
        sep #$20
        .a8
        lda a2_tt + 256,x
        plx
@wr:    sta abm + 1,y
        sta f:WIN,x
@nx:    rep #$20
        .a16
        rts

; --- the break: the game's 22 glass-noise callbacks ($7F88; abcb = 0..21; A8 X16).  0: the hole (cprep); 0..11 the fist held
; through it (the frame after the impact, a2_brk), 12..21 pulled back; the chips fall over the first 12 + 3; then frozen (ast 0)
        .a8
cbreak: rep #$20
        .a16
        inc anow                ; (the clock goes on: a VBI per callback)
        stz atn
        sep #$20
        .a8
        jsr amon
        jsr ccres
        lda abcb
        bne :+
        jsr cprep               ; the hole
        bra @f
:       cmp #12
        bne @f
        lda amapm               ; the push is over: the web and the rim in front of the arm again
        and #$FD
        sta amapm
        jsr cdirty
        jsr acrack
        lda #1
        sta abfn
        jsr cbrkd
@f:     jsr amoff
        rep #$20
        .a16
        lda acyc                ; a2_brk + 22 * punch + callback
        and #$00FF
        asl a
        sta atw
        asl a
        asl a
        asl a
        clc
        adc atw
        sta atw                 ; 18 * punch
        lda acyc
        and #$00FF
        asl a
        asl a
        clc
        adc atw                 ; 22 * punch
        sta atw
        lda abcb
        and #$00FF
        clc
        adc atw
        tax
        sep #$20
        .a8
        lda a2_brk,x
        sta atgt
        jsr aplay               ; the frame (aplay: anw = anow + atn)
        jsr amon
        jsr ccdraw
        jsr amoff
        lda abcb
        cmp #21
        bne :+
        stz ast                 ; the last callback: the picture is frozen (nothing of ours draws any more)
:       rts

; every line to be redrawn by acrack (A8)
        .a8
cdirty: ldy #A2_ROWS
        lda #1
        sta acfull
:       dey
        sta a:adirty,y
        bne :-
        rts

; --- the hole (the break's step 0; A8 X16; MEMAC on).  The break box's spans (the hole, the rim, the band and the region around
; them) are written from the clean copy of the frame on the screen (alien2.py: the frame after this punch's impact, 0 = the
; landscape, bank $1F): the view without any glass, the arm included.  Then the web outside the hole and the rim / band are drawn.
        .a8
cprep:  jsr cgres
        stz agst
        rep #$20
        .a16
        lda acyc
        and #$00FF
        beq :+
        lda #A2C_BW * A2C_BH
:       clc
        adc #A2C_CLN
        sta ccb                 ; this punch's clean box
        stz cr
@w:     lda cr
        asl a
        asl a
        tax
        lda f:A2_BASE + A2C_SPAN,x      ; x0
        sta cwx
        lda f:A2_BASE + A2C_SPAN + 2,x  ; x1
        sta atl
        cmp cwx
        bcc @wn                 ; (x1 < x0: none)
        lda cr
        clc
        adc #A2C_BY0
        sta cwy
        jsr cwin
        stx atw                 ; the window offset of (x0, y)
        lda cr
        asl a
        tay
        lda a2_mrow,y
        clc
        adc ccb
        sec
        sbc #A2C_BX0
        clc
        adc cwx
        sta ccsi                ; the clean pixel's offset from A2_BASE
        lda cwy
        xba
        asl a
        clc
        adc cwx
        sta cbg                 ; the landscape's (bank $1F)
@p:     PUMPW                   ; (C2: the box is ~1,900 pixels)
        ldx ccsi
        sep #$20
        .a8
        lda f:A2_BASE,x
        bne :+
        ldx cbg
        lda f:A2BG,x
:       ldx atw
        sta f:WIN,x
        rep #$20
        .a16
        inc ccsi
        inc cbg
        inc atw
        inc cwx
        lda atl
        cmp cwx
        bcs @p
@wn:    inc cr
        lda cr
        cmp #A2C_BH
        bcs :+
        jmp @w
:       sep #$20
        .a8
        lda #3                  ; broken, the arm pushing through
        sta amapm
        jsr cdirty
        jsr acrack              ; the web outside the hole again
        lda #1
        sta abfn
        jmp cbrkd               ; the rim and the band

; --- the glass layer's variables
acur:   .word 0                 ; the web: the first entry not shown (offset from A2_BASE)
acur0:  .word 0                 ; ... the first one not drawn yet (frost: no memo)
aD6:    .word 0                 ; the blow's damage target (th6 0..63)
aDp:    .word 0                 ; ... the previous blow's (the front starts there)
atk:    .word 0                 ; ... the bang's time (anow)
afront: .word 0                 ; ... the front now
aage:   .word 0
aN:     .byte 0                 ; the attack's blows (N)
alast:  .byte 0                 ; this blow is the last (it breaks through)
amapm:  .byte 0                 ; the break: bit 0 broken (no web on the hole / rim / band), bit 1 the arm pushes through
abfn:   .byte 0                 ; cbrkd: the next pass takes the pixels under the rim / band anew
abcb:   .byte 0                 ; the break's callback 0..21
agst:   .byte 0                 ; the glint of this blow is on
agi:    .word 0                 ; ... its arc (index * 2)
cga:    .word 0                 ; ... its age
cgp:    .word 0
cgp0:   .word 0                 ; ... the arc's first point (what cgres walks)
cge:    .word 0
cgn:    .word 0                 ; ... the memo bytes on the screen (0: none)
ccp:    .word 0                 ; the chips: the entry being drawn
ccp0:   .word 0                 ; ... the first entry on the screen
cce:    .word 0
ccn:    .word 0                 ; ... the memo bytes on the screen
axe:    .word 0                 ; apx: the entry
cwx:    .word 0                 ; cwin: the pixel
cwy:    .word 0
cpb:    .byte 0
cr:     .word 0
atw:    .word 0
atl:    .word 0
acfull: .byte 0                 ; acrack: every visible entry on the marked lines (cdirty)
crp:    .word 0                 ; crow: the list's position, end
cre:    .word 0
ccb:    .word 0                 ; cprep: the clean box, the pixel, the landscape's offset
ccsi:   .word 0
cbg:    .word 0

        .segment "AWORK"
afm:    .res 2 * A2C_WN         ; per web entry: the pixel under it, what was written (frost)
abm:    .res 2 * A2C_BRKN       ; per rim / band entry
cgs:    .res 2 * A2C_GLMAX      ; per glint point
ccs:    .res 2 * A2C_CHMAX      ; per chip pixel
awrk:   .res 320                ; attbuild's work area

; ================================================================== RC1: the figure by the blitter (VBXE core >= 1.27)
; pdraw -> pfig -> pbfig replaces pplot (same visible rectangle, same MASK for pcut; save / restore, the cut, the HUD re-run
; and the part below the view stay as they are). Manual v1.27 section 12: a raycasting container (BCB + 6 bytes) addresses
; the source as a power-of-two texture through two 15-bit 8.8 accumulators that step after every destination byte; texel =
; source_adr | (Y int << log2 width) | X int. One BCB per visible output column j (blt_width 0: one byte a line, so only Y
; matters): X = colsrc[j] << 8 (pplot's own source column, mirrored included), source_step_x = 0, Y = r0 * step (+ PB_DTOP
; rows), source_step_y = step; so output row r samples art row (r * step) >> 8 as pplot does: pixel-exact.
; VRAM (genhr.py PB_TEX / PB_L; staged by pbstg, checked by pbchk every frame):
;   PB_TEX + f * $800 (walk frame f): the mip frame as a 16 x 64 texture (art row R / 2 in texture row R: pplot's mip row
;   (acc >> 8) >> 1) in $000-$23F, the detailed frame as a 32 x 64 texture (art row R in texture row PB_DTOP + R) in $380-$7FF;
;   texels PIL_PAL + code, 0 = transparent; both textures based at the block (aligned to their size: manual, bits [13:6] = 0).
;   PB_L: F (the figure at 2x, 24 x 36 of PB_FS; 0 outside the visible part), M (MASK's format, cw1 x ch1 of PB_MS), Q1-Q3,
;   the mode 7 table, the template, the head (3 BCBs that build the column BCBs from the template: replicate, scatter X,
;   scatter the destination's low byte; a jump container on to the first column), the column slots (24 x 27 bytes, the last
;   one ending at the tail) and the tail: F -> the shown buffer (mode 1), M's quarters (mode 7: table[(F & $80) ^ 2k] =
;   1 << k for an opaque texel, 0 for a transparent one; PIL_PAL + code always has bit 7), ORed into M (mode 3), F = 0.
; One start (BL_ADR = the head) under SBLK; while the blitter runs the CPU puts the last cut back (pcut's first pass: it needs
; neither VRAM nor the new MASK; pcut then finds cvalid = 0), then it waits for the blitter and copies M into MASK.
.if PILOTBLT <> 2
        .segment "PBLT"
PB_TEX  = HR_PBTEX
PB_L    = HR_PBL
PBV     = $7000                 ; MEMAC A window
PB_LB   = (PB_L >> 12) | $80    ; MEMAC bank select: the lists' bank
PB_FS   = 32                    ; F's step
PB_MS   = 16                    ; M's, Q1-Q3's step
PB_DTOP = 28                    ; the detailed art's first texture row
PBO_F   = $000                  ; F: 24 x 36 used
PBO_M   = $480                  ; M: 12 x 18 used
PBO_Q1  = $5A0
PBO_Q2  = $6C0
PBO_Q3  = $7E0
PBO_RMP = $900                  ; 0, 1, .. 31
PBO_X   = $920                  ; per visible column: its texture column
PBO_TPL = $940                  ; the column BCB's template (27 bytes)
PBO_H   = $960                  ; the head (3 BCBs + a jump container + 17 bytes a 1.26 core reads as an end BCB)
PBO_TBL = $A00                  ; mode 7's table
PBO_S   = $B00                  ; the column slots
PBO_T   = PBO_S + 24 * 27       ; the tail (9 BCBs)
PBO_MK  = $FFC                  ; a marker
PB_MK0  = (PB_TEX & $FFF) + $00C            ; markers: block 0's mip row 0, columns 12..15 (never sampled)
PB_MK1  = ((PB_TEX + $1800) & $FFF) + $7FC  ; block 3's last 4 bytes (detailed row 63, columns 28..31)
PB_TAUX = (PB_L + PBO_TBL) >> 16        ; mode 7: the table's address bits 18:16 (AUX_CONTROL), 15:8 (the collision mask)
PB_TCOL = ((PB_L + PBO_TBL) >> 8) & $FF
.assert PBO_T + 9 * 21 <= PBO_MK && PBO_H + 3 * 21 + 4 + 17 <= PBO_TBL && PBO_TPL + 27 <= PBO_H, error, "PB_L layout"
.assert PBO_X + 24 <= PBO_TPL && PBO_RMP + 32 <= PBO_X && PBO_Q3 + 18 * PB_MS <= PBO_RMP && PBO_F + 36 * PB_FS <= PBO_M, error, "PB_L layout"
.assert ((PB_L + PBO_F) & $FF) = 0 && ((PB_L + PBO_TBL) & $FF) = 0 && PB_TAUX <= 7, error, "PB_L alignment"
.assert (PB_TEX & $FF) = 0 && (PB_TEX >> 16) = (PB_L >> 16) && (PB_L & $FFF) = 0, error, "PB_TEX / PB_L"
.assert PIL_PAL >= $80 && PIL_PAL + 31 <= $FF, error, "pbfig: opaque texels need bit 7 (the mode 7 mask passes)"
.assert (HR_HB0 & $FFFF) = 0 && (HR_HBSTEP & $FFFF) = 0, error, "pbfig: the buffers are 64K aligned"
.assert PIL_W = 24 && PIL_H = 36 && PIL_W / 2 <= 16 && PIL_H + PB_DTOP <= 64, error, "pbfig: texture sizes"

; a BCB (manual section 12): source, source_step_y (15 bits), source_step_x, dest, dest_step_y (13 bits), dest_step_x,
; blt_width + 1, blt_height + 1, and, xor, collision mask, (zoom 0), pattern_feature, blt_control
.macro PBCB src, ssy, ssx, dst, dsy, dsx, w, h, andm, xorm, coll, pat, ctl
        .faraddr src
        .word (ssy) & $7FFF
        .byte (ssx) & $FF
        .faraddr dst
        .word (dsy) & $1FFF
        .byte (dsx) & $FF
        .word (w) - 1
        .byte (h) - 1
        .byte andm, xorm, coll, 0, pat, ctl
.endmacro

; the figure: CPU or blitter. pbfig only for the walk's own frames (not the thrown pilot's: xart) at step $100..$3FFF (<= 24 x 36
; output pixels: its scratch sizes; source_step_y is 15 bits); everything else, and every core < 1.27 (auto build), goes to
; pplot. (Here, not in PILOT: pilot.bin keeps its layout, only pdraw's jsr changes.)
        .a8
        .i16
pfig:
.if PILOTBLT = 0
        lda f:HW_VMINOR         ; CORE_REVISION as hwd.s read it (bit 7 = the RAMBO 'r' core)
        and #$7F
        cmp #$27
        bcc @cpu                ; FX 1.26 and older: no raycasting container
.endif
        lda rw
        beq @cpu                ; (nothing visible: pplot returns at once)
        lda xart
        ora xart+1
        bne @cpu                ; the thrown pilot (wthrow): its own frames
        lda step+1
        beq @cpu                ; step < $100
        cmp #$40
        bcs @cpu
        jmp pbfig
@cpu:   jmp pplot

        .a8
        .i16
pbfig:  lda cbase               ; (halo, in pcut: setln on the shown buffer, as pplot leaves it)
        sta base
        stz base+1
        rep #$20
        .a16
        stz mip                 ; the columns' source x: pplot's loop (the mip frames far away, mirrored)
        lda #PIL_W - 1
        sta wmax
        lda step
        cmp #$0200
        bcc :+
        inc mip
        lda #PIL_W / 2 - 1
        sta wmax
:       lda #0
        sta acc
        ldx #0
@col:   lda acc
        xba
        and #$00FF
        ldy mip
        beq :+
        lsr a
:       sta tmp16
        lda f:G_MIRR
        and #$00FF
        beq :+
        lda wmax
        sec
        sbc tmp16
        sta tmp16
:       sep #$20
        .a8
        lda tmp16
        sta colsrc,x
        rep #$20
        .a16
        lda acc
        clc
        adc step
        sta acc
        inx
        cpx w2
        bne @col
        lda rx0                 ; the visible columns jbeg.., rows pbr0..
        sec
        sbc ox
        sta jbeg
        lda ry0
        sec
        sbc oy
        sta pbr0
        asl a                   ; F's row pbr0 (low word; its low byte is a multiple of 32: F + 32 * r + j never carries)
        asl a
        asl a
        asl a
        asl a
        clc
        adc #(PB_L + PBO_F) & $FFFF
        sta pbfr
        lda rw                  ; the first column's slot: rw slots end at the tail
        and #$00FF
        sta pbtmp
        asl a
        asl a
        asl a
        asl a
        asl a
        sec
        sbc pbtmp
        sbc pbtmp
        sbc pbtmp
        sbc pbtmp
        sbc pbtmp               ; rw * 27 (no borrow: C stays set)
        sta pbtmp
        lda #(PB_L + PBO_T) & $FFFF
        sec
        sbc pbtmp
        sta pbs0
        lda pbr0                ; Y0 = r0 * step (+ PB_DTOP rows in the detailed texture)
        sta mula
        lda step
        sta mulb
        jsr umul
        lda mulr
        ldy mip
        bne :+
        clc
        adc #PB_DTOP * 256
:       and #$7FFF
        sta pby0
        sep #$20
        .a8
        jsr pbchk               ; the textures and the lists' constants still in VRAM?
        bcc :+
        jsr pbstg
:       lda #PB_LB
        sta f:VB_MBANK
        ldy jbeg                ; the visible columns' texture columns
        ldx #PBV + PBO_X
        lda rw
        sta pbn
:       lda colsrc,y
        sta f:0,x
        inx
        iny
        dec pbn
        bne :-
        lda f:G_FRAME           ; the template: the frame's block, ..
        and #3
        asl a
        asl a
        asl a
        clc
        adc #>(PB_TEX & $FFFF)
        sta f:PBV + PBO_TPL + 1
        lda pbfr+1              ; .. F's row (high byte; the low one is scattered)
        sta f:PBV + PBO_TPL + 7
        lda rh                  ; .. the visible rows
        dec a
        sta f:PBV + PBO_TPL + 14
        lda #$1A                ; .. the texture: 32 x 64 (height 64: 3 << 3, width 32: 2)
        ldy mip
        beq :+
        lda #$19                ; .. or 16 x 64 (the mip frame)
:       sta f:PBV + PBO_TPL + 19
        rep #$20
        .a16
        lda step                ; .. source_step_y: Y's step
        sta f:PBV + PBO_TPL + 3
        lda pby0                ; .. the container's initial Y
        sta f:PBV + PBO_TPL + 24
        lda pbs0                ; the head: R replicates the template rw times into the slots
        sta f:PBV + PBO_H + 6
        clc
        adc #23
        sta f:PBV + PBO_H + 21 + 6      ; .. SX scatters X into each slot's container (rc_src_x_1)
        lda pbs0
        clc
        adc #6
        sta f:PBV + PBO_H + 42 + 6      ; .. SL scatters each slot's destination low byte (RAMP[jbeg + k] ^ F's row)
        lda jbeg
        clc
        adc #(PB_L + PBO_RMP) & $FFFF
        sta f:PBV + PBO_H + 42
        lda pbs0
        sta f:PBV + PBO_H + 63 + 1      ; .. then on to the first slot (SL's jump container)
        lda pbfr                ; the tail: F -> the shown buffer
        clc
        adc jbeg
        sta f:PBV + PBO_T
        lda ry0
        clc
        adc #HR_FOFF            ; (buffer line < 128: * 256, * 2)
        xba
        asl a
        clc
        adc rx0
        sta f:PBV + PBO_T + 6
        sep #$20
        .a8
        lda cbase               ; (the buffer's 64K bank)
        lsr a
        lsr a
        lsr a
        lsr a
        sta f:PBV + PBO_T + 8
        lda rw
        dec a
        sta f:PBV + PBO_H + 14          ; (R's height)
        sta f:PBV + PBO_H + 21 + 12     ; (the scatters' widths)
        sta f:PBV + PBO_H + 42 + 12
        sta f:PBV + PBO_T + 12
        lda pbfr
        sta f:PBV + PBO_H + 42 + 16     ; (SL's xor: F's row, low byte)
        lda rh
        dec a
        sta f:PBV + PBO_T + 14
        ldx #21                 ; the quarters and the ORs: cw1 x ch1 cells
@wq:    lda cw1
        dec a
        sta f:PBV + PBO_T + 12,x
        lda ch1
        dec a
        sta f:PBV + PBO_T + 14,x
        rep #$20
        .a16
        txa
        clc
        adc #21
        tax
        sep #$20
        .a8
        cpx #8 * 21
        bne @wq
        lda f:SBLK              ; the start (a main-code start sequence: SBLK from before the idle check until after the start)
        inc a
        sta f:SBLK
:       lda f:VB_BLIT
        bne :-
        lda #<(PB_L + PBO_H)
        sta f:VB_BLADR
        lda #>(PB_L + PBO_H)
        sta f:VB_BLADR + 1
        lda #^(PB_L + PBO_H)
        sta f:VB_BLADR + 2
        lda #1
        BSTART 32
        lda f:SBLK
        dec a
        sta f:SBLK
        lda cvalid              ; meanwhile pcut's first part: the last cut back from buffer A (no VRAM, no MASK)
        beq @nc
        stz cvalid
        lda f:G_TICK
        sec
        sbc ctick
        cmp #9
        bcs @nc
        stz cmode
        jsr cpass
@nc:    lda f:VB_BLIT           ; the figure and M done
        bne @nc
        lda #PB_LB              ; M -> MASK (bank 5), cw1 cells a row
        sta f:VB_MBANK
        rep #$30
        .a16
        lda #PBV + PBO_M
        sta pbtmp
        lda #MASK
        sta pbmd
        lda ch1
        sta pbq
@m:     ldx pbtmp
        ldy pbmd
        lda cw1
        dec a
        .byte $54, $05, $00     ; mvn: dest bank 5 (MASK), source bank 0 (the window); DBR = 5 after it
        lda pbtmp
        clc
        adc #PB_MS
        sta pbtmp
        lda pbmd
        clc
        adc #MSTR
        sta pbmd
        dec pbq
        bne @m
        sep #$20
        .a8
        rts

; C clear: the three markers are there. A8 X16; the MEMAC bank is left at some bank of the region.
        .a8
        .i16
pbchk:  lda #(PB_TEX >> 12) | $80
        sta f:VB_MBANK
        ldx #3
:       lda f:PBV + PB_MK0,x
        cmp pbmk,x
        bne @no
        dex
        bpl :-
        lda #((PB_TEX + $1800) >> 12) | $80
        sta f:VB_MBANK
        ldx #3
:       lda f:PBV + PB_MK1,x
        cmp pbmk,x
        bne @no
        dex
        bpl :-
        lda #PB_LB
        sta f:VB_MBANK
        ldx #3
:       lda f:PBV + PBO_MK,x
        cmp pbmk,x
        bne @no
        dex
        bpl :-
        clc
        rts
@no:    sec
        rts

; Stage it all (the first walk frame after boot, or after a phase that used this VRAM): the 4 frames' textures, F / M / Q = 0,
; the ramp, the table, the template, the head, the tail; the markers last. ~8.5 KB through MEMAC, once. A8 X16.
pbstg:  stz pbf
@f:     lda pbf                 ; frame f's block: bank (PB_TEX >> 12) + f / 2, window offset (f & 1) * $800
        lsr a
        clc
        adc #(PB_TEX >> 12) | $80
        sta f:VB_MBANK
        rep #$20
        .a16
        lda pbf
        and #1
        beq :+
        lda #$800
:       clc
        adc #PBV
        sta pbblk
        lda pbf
        and #$00FF
        asl a
        tax
        lda mipofs,x            ; the mip frame: art row R / 2 -> texture row R (16 bytes each)
        sta pbsrc
        lda pbblk
        sta pbdst
        lda #PIL_H
        sta pbq
@mr:    lda #PIL_W / 2
        jsr pbrow
        lda pbdst
        clc
        adc #16
        sta pbdst
        lda pbq                 ; (texture row R = PIL_H - pbq: the art row advances after every odd R)
        lsr a
        bcc :+
        lda pbsrc
        clc
        adc #PIL_W / 2
        sta pbsrc
:       dec pbq
        bne @mr
        lda pbf
        and #$00FF
        asl a
        tax
        lda frmofs,x            ; the detailed frame: art row R -> texture row PB_DTOP + R (32 bytes each)
        sta pbsrc
        lda pbblk
        clc
        adc #PB_DTOP * 32
        sta pbdst
        lda #PIL_H
        sta pbq
@dr:    lda #PIL_W
        jsr pbrow
        lda pbdst
        clc
        adc #32
        sta pbdst
        lda pbsrc
        clc
        adc #PIL_W
        sta pbsrc
        dec pbq
        bne @dr
        sep #$20
        .a8
        inc pbf
        lda pbf
        cmp #4
        beq :+
        jmp @f
:       lda #PB_LB              ; the lists' bank
        sta f:VB_MBANK
        rep #$20
        .a16
        lda #0
        ldx #PBV + PBO_F        ; F, M, Q1-Q3 = 0
:       sta f:0,x
        inx
        inx
        cpx #PBV + PBO_RMP
        bne :-
        ldx #PBV + PBO_TBL      ; the table: 0 ..
:       sta f:0,x
        inx
        inx
        cpx #PBV + PBO_TBL + 256
        bne :-
        sep #$20
        .a8
        lda #1                  ; .. table[$80 + 2k] = 1 << k (k = 0..3: the quarter's MASK bit)
        sta f:PBV + PBO_TBL + $80
        lda #2
        sta f:PBV + PBO_TBL + $82
        lda #4
        sta f:PBV + PBO_TBL + $84
        lda #8
        sta f:PBV + PBO_TBL + $86
        ldx #0                  ; the ramp
:       txa
        sta f:PBV + PBO_RMP,x
        inx
        cpx #32
        bne :-
        ldx #pbtpl_end - pbtpl - 1      ; the template and the head (contiguous here and in VRAM)
:       lda pbtpl,x
        sta f:PBV + PBO_TPL,x
        dex
        bpl :-
        ldx #pbtail_end - pbtail - 1
:       lda pbtail,x
        sta f:PBV + PBO_T,x
        dex
        bpl :-
        ldx #3                  ; the markers
:       lda pbmk,x
        sta f:PBV + PBO_MK,x
        dex
        bpl :-
        lda #(PB_TEX >> 12) | $80
        sta f:VB_MBANK
        ldx #3
:       lda pbmk,x
        sta f:PBV + PB_MK0,x
        dex
        bpl :-
        lda #((PB_TEX + $1800) >> 12) | $80
        sta f:VB_MBANK
        ldx #3
:       lda pbmk,x
        sta f:PBV + PB_MK1,x
        dex
        bpl :-
        rts

; A (A16) bytes from pbsrc (bank 5) to pbdst (the window), PIL_PAL added to the non-zero codes. A16 X16 in and out.
        .a16
pbrow:  sta pbn
        ldy pbsrc
        ldx pbdst
        sep #$20
        .a8
:       lda a:0,y
        beq :+
        clc
        adc #PIL_PAL
:       sta f:0,x
        inx
        iny
        dec pbn
        bne :--
        rep #$20
        .a16
        rts
        .a8

pbmk:   .byte "RC1", $A5
; the column BCB's template (* = written every frame, + = scattered by the head)
pbtpl:  PBCB PB_TEX, 0, 0, PB_L + PBO_F, PB_FS, 1, 1, 1, $FF, 0, 0, $1A, $88   ; * source (block), * step, *+ dest, * height, * pattern
        .byte $20, 0, 0, 0, 0, 0        ; raycasting container: X (+ integer part), * Y, source_step_x bits 14:8 = 0
.assert * - pbtpl = 27, error, "pbtpl"
        .res PBO_H - PBO_TPL - 27, 0
; the head: R replicates the template (source_step_y 0: the same 27 bytes every line) into rw slots of 27 bytes; SX scatters X
; (PBO_X) into the slots' rc_src_x_1, SL the destination's low byte (RAMP + jbeg, xor F's row) into their dest_adr_0; SL's jump
; container then sends the blitter on to the first slot (* = written every frame)
        PBCB PB_L + PBO_TPL, 0, 1, PB_L + PBO_S, 27, 1, 27, 1, $FF, 0, 0, 0, $08          ; R: * dest, * height
        PBCB PB_L + PBO_X, 0, 1, PB_L + PBO_S + 23, 0, 27, 1, 1, $FF, 0, 0, 0, $08      ; SX: * dest, * width
        PBCB PB_L + PBO_RMP, 0, 1, PB_L + PBO_S + 6, 0, 27, 1, 1, $FF, 0, 0, 0, $88     ; SL: * source, * dest, * width, * xor
        .byte $00                       ; jump container: the last one, absolute ..
        .faraddr PB_L + PBO_S           ; .. * the first slot
        ; a 1.26 core ignores EXTENDED and reads the container + these 17 bytes as one more BCB: one 0 byte to PB_L + $FF0, the end
        .byte 0, 0
        .faraddr PB_L + $FF0
        .byte 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
pbtpl_end:
.assert pbtpl_end - pbtpl = PBO_H - PBO_TPL + 3 * 21 + 4 + 17, error, "pbhd"
; the tail (* = written every frame)
pbtail: PBCB PB_L + PBO_F, PB_FS, 1, 0, 512, 1, 1, 1, $FF, 0, 0, 0, $09                 ; F -> the buffer (mode 1): * source, * dest, * size
        PBCB PB_L + PBO_F, 2 * PB_FS, 2, PB_L + PBO_M, PB_MS, 1, 1, 1, $80, 0, PB_TCOL, 0, $08 | (PB_TAUX << 4) | 7          ; M = quarter 0 (mode 7)
        PBCB PB_L + PBO_F + 1, 2 * PB_FS, 2, PB_L + PBO_Q1, PB_MS, 1, 1, 1, $80, 2, PB_TCOL, 0, $08 | (PB_TAUX << 4) | 7     ; Q1, Q2, Q3: * size
        PBCB PB_L + PBO_F + PB_FS, 2 * PB_FS, 2, PB_L + PBO_Q2, PB_MS, 1, 1, 1, $80, 4, PB_TCOL, 0, $08 | (PB_TAUX << 4) | 7
        PBCB PB_L + PBO_F + PB_FS + 1, 2 * PB_FS, 2, PB_L + PBO_Q3, PB_MS, 1, 1, 1, $80, 6, PB_TCOL, 0, $08 | (PB_TAUX << 4) | 7
        PBCB PB_L + PBO_Q1, PB_MS, 1, PB_L + PBO_M, PB_MS, 1, 1, 1, $FF, 0, 0, 0, $0B   ; M |= Q1, Q2, Q3 (mode 3): * size
        PBCB PB_L + PBO_Q2, PB_MS, 1, PB_L + PBO_M, PB_MS, 1, 1, 1, $FF, 0, 0, 0, $0B
        PBCB PB_L + PBO_Q3, PB_MS, 1, PB_L + PBO_M, PB_MS, 1, 1, 1, $FF, 0, 0, 0, $0B
        PBCB 0, 0, 0, PB_L + PBO_F, PB_FS, 1, 24, 36, 0, 0, 0, 0, $00                   ; F = 0 (constant source), the end
pbtail_end:
.assert pbtail_end - pbtail = 9 * 21, error, "pbtail"

pbr0:   .word 0                 ; the first visible row (figure rows)
pbfr:   .word 0                 ; F's row pbr0 (VRAM, low word)
pbs0:   .word 0                 ; the first column's slot (VRAM, low word)
pby0:   .word 0                 ; Y's initial value
pbtmp:  .word 0
pbmd:   .word 0
pbq:    .word 0
pbn:    .word 0
pbf:    .word 0
pbblk:  .word 0
pbsrc:  .word 0
pbdst:  .word 0
.endif
