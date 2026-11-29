; opt.s - the options page (O4a), bank $24 (linear $240000).
;
; OPTION at the bay (idle) or at the title / score screen opens a 336 x 190 overlay page (the approved mockup, analysis/cockpit-redesign/
; mock4_options.py): MUSIC, POKEY VOL, COVOX VOL, COVOX, SOUND HW (read only), SAVE; the stick picks a line (up / down, repeat when held)
; and changes it (left / right, at once), fire or OPTION leaves. The settings are the block of settings.inc (snd.s / music.s read it).
;
; The game underneath is held: hook0.s body skips the game's VBI routine while opg (H0_OPG) is set, so there is no input poll, no
; launch, no idle / attract timer (E2) and no register copy; only snd.s (the music tick) and this page run in the VBI. fvpopen /
; fvpclose (hires.s FAR, the fades' side) prepare and undo the game's state: the bay's door starts afresh with the boot's black +
; 0.5 s fade-in, the title fades in again (FPM), E2 = 0.
;
; Pictures: build/optimg.bin (mkopt.py, RLE) is unpacked at boot (opt_init) into a shadow copy at linear $250000 (OPT_W * OPT_H
; bytes, palette indices; palette 3 entries OPT_PAL0 .. written when the page opens). All dynamic drawing goes into the shadow by the
; CPU (flat addressing) and the changed rows are uploaded to VRAM (OPT_VRAM = TB_BUF $70000, scratch in the bay / title: the tube image
; is marked stale at close and panel.s ptbup uploads it again) through the MEMAC window, a 4K chunk a VBI.
;
; Entries (JSL; A8 X16 on entry as snd.s's vbi, DBR / D untouched on return):
;   $240000 opt_init   once at boot (snd_init): the rows table, the picture unpacked
;   $240004 opt_open   the OPTION key was pressed (snd.s): opens the page when fvpopen allows it
;   $240008 opt_vbi    every VBI while opg is set
        .p816
        .smart -
        .include "settings.inc"
        .include "sio.inc"
        .include "build/hook0syms.inc"
        .include "build/optpg.inc"      ; equates (mkopt.py)

SHADOW    = $250000             ; the page picture, OPT_W bytes a row
SHB       = $25
P_PORTA   = $00D300
P_TRIG0   = $00D010
P_CONSOL  = $00D01F
        .include "vbxe.inc"             ; VB_* at VBPAGE (assembled for $D6 and $D7: mkreloc.py)
MCTLSH    = $0005FE
HDRAW     = $0005FF             ; hook0.s hdraw
FAR_OPEN  = $10100C             ; hires.s fvpopen
FAR_CLOSE = $10100F             ; hires.s fvpclose

; O4b (the page from every phase)
SAVEB     = $28                 ; RAM bank: the copy of VRAM $70000..$7FFFF while the page shows (the page's picture overwrites it)
BLK_ROW   = $57A00              ; VRAM: a black row (336 bytes of the page's black index) and an XDL showing it, in the free hole behind
BLK_XDL   = $57B80              ; the flight's sky lists ($57000..$579D7); the page is faded out to black over it while the phase's VRAM is restored
CH_FLIGHT = $4FE1               ; hook0.s chain values (the game's VBI routine)
CH_LAUNCH = $52D0
FDM_      = $01EF30             ; hires.s / panel.s: the bay's fade state; FPM_: the text screen's fade
FPM_      = $01EF33
CVX_ON    = $26000C             ; cvx.s: a creature sound is playing (a word)
QN_PASS   = 8                   ; quiet VBIs (blitter idle) before the VRAM is saved
QN_FLIGHT = 40                  ; ... in flight with no frame waiting for its flip (the landed / rescue loops)
QT_MAX    = 150                 ; VBIs to wait for it: then the game goes on (OPTION refused)
FADE_STEPS = 24

REP_DELAY_PAL = 20              ; VBIs before the stick repeats (0.4 s PAL), then every REP_RATE (4 a second)
REP_DELAY_NTSC = 24
REP_RATE_PAL  = 12
REP_RATE_NTSC = 15

I_MUSIC = 0
I_PVOL  = 1
I_CVOL  = 2
I_COVOX = 3
I_HW    = 4
I_SAVE  = 5
I_FOOT  = 6

X_LAB   = 34
X_VAL   = 108

        .segment "OPT"
        jml $240000 + opt_init  ; $240000
        jml $240000 + opt_open_e ; $240004
        jml $240000 + opt_vbi_e ; $240008

.macro ENTER
        php
        rep #$30
        .a16
        .i16
        pha
        phx
        phy
        phb
        phk
        plb                     ; DBR = $24: the variables
        sep #$20
        .a8
.endmacro
.macro LEAVE
        rep #$30
        .a16
        .i16
        plb
        ply
        plx
        pla
        plp
.endmacro
; X = A (8-bit variable) zero-extended
.macro LDX8 v
        rep #$20
        .a16
        lda v
        and #$00FF
        tax
        sep #$20
        .a8
.endmacro

; ================================================================== boot
        .a8
        .i16
opt_init:
        ENTER
        rep #$20                ; the rows table: row y starts at y * OPT_W
        .a16
        ldx #0
        lda #0
@r:     sta rowt,x
        clc
        adc #OPT_W
        inx
        inx
        cpx #2 * (OPT_H + 24)
        bne @r
        sep #$20
        .a8
        ldx #0                  ; the picture: (count, value) pairs until OPT_SIZE bytes are out
        ldy #0
@run:   lda a:opt_img,y
        iny
        sta cnt
        lda a:opt_img,y
        iny
@fill:  sta f:SHADOW,x
        inx
        dec cnt
        bne @fill
        cpx #OPT_SIZE
        bcc @run
        ldx #0                  ; the page's XDL, in the shadow behind the picture (OPT_XDL - OPT_VRAM), uploaded when the page opens
@x:     lda a:xdl_data,x
        sta f:SHADOW + (OPT_XDL - OPT_VRAM),x
        inx
        cpx #XDL_LEN
        bne @x
        ldx #0                  ; O4b: the black XDL (BLK_ROW, step 0), behind the page's XDL in the shadow ($F9E0)
@b:     lda a:bxdl_data,x
        sta f:SHADOW + (OPT_XDL - OPT_VRAM) + $20,x
        inx
        cpx #XDL_LEN
        bne @b
        stz ost
        stz gen
        LEAVE
        rtl

; the XDL: the page (OPT_H lines, overlay palette 3), the rest of the screen (OPT_BLACKN lines) the picture's row 0 again (step 0: it is
; the black backdrop of palette 3; palette 0's black band entry (HR_TOPBLKI) is the Atari palette's at the title: not black there), END
xdl_data:
.ifdef SHIFT8
        .byte $34, $00, 7       ; (SHIFT8, analysis/ntsc/SHIFT8-notes.md) OVOFF | MAPOFF | RPTL: lines 8..15 off, the page from line 16
.endif
        .byte $62, $08, OPT_H - 1, <OPT_VRAM, >OPT_VRAM, ^OPT_VRAM, <OPT_W, >OPT_W, $02 | 3 << 4, $FF
        .byte $62, $08, OPT_BLACKN - 1, <OPT_VRAM, >OPT_VRAM, ^OPT_VRAM, 0, 0, $02 | 3 << 4, $FF
        .byte $14, $80
XDL_LEN = * - xdl_data
; O4b: the same, the whole screen the black row (the page's palette 3 entry OPT_PAL0 repeated: black once the page is faded out)
bxdl_data:
.ifdef SHIFT8
        .byte $34, $00, 7       ; (SHIFT8) as above
.endif
        .byte $62, $08, OPT_H - 1, <BLK_ROW, >BLK_ROW, ^BLK_ROW, 0, 0, $02 | 3 << 4, $FF
        .byte $62, $08, OPT_BLACKN - 1, <BLK_ROW, >BLK_ROW, ^BLK_ROW, 0, 0, $02 | 3 << 4, $FF
        .byte $14, $80
        .assert * - bxdl_data = XDL_LEN, error, "bxdl size"
        .assert XDL_LEN <= $20 .and OPT_XDL + $20 + XDL_LEN <= $7FA00, error, "the black XDL sits $20 behind the page's, below AH_BCB"

; ================================================================== open
; entered from snd.s (the OPTION press): hires.s fvpopen says whether the game is in a state to show the page (the bay idle, the title)
        .a8
        .i16
opt_open_e:
        ENTER
.ifdef OPTTEST
        inc dbg0
.endif
        lda ost
        bne @x                  ; (already open)
        stz gen
        jsl FAR_OPEN
        and #1
        bne @go                 ; the bay idle / the title: the O4a path
.ifdef OPTTEST
        inc dbg1
.endif
        jsr gen_ok              ; any other phase (O4b): the generic path
        bcc @x
.ifdef OPTTEST
        inc dbg2
.endif
        lda #1
        sta gen
@go:    stz sel
        lda #$7F                ; every item drawn
        sta dirty
.ifdef DIAG
        jsr dgopen              ; (DIAG1) the lost-START table instead of the items (SELECT held: the normal page)
.endif
        stz svst
        stz svp
        rep #$20
        .a16
        stz upoff
        sep #$20
        .a8
        jsr readin              ; the stick / fire / OPTION as they are now: held keys do nothing until they change
        lda dirs
        sta lastdir
        lda fire
        sta pfire
        lda optk
        sta popt
@gen:   lda f:$000012           ; the game's clock stops (RTCLOK is put back every VBI: the main thread's waits stall)
        sta rt0
        lda f:$000013
        sta rt1
        lda f:$000014
        sta rt2
        stz qn
        stz qt
        stz svi
        stz rinit
        lda #5
        sta ost
@hold:  lda #1
        sta f:H0_OPG            ; the game's VBI is held from the next VBI on
@x:     LEAVE
        rtl

; the generic path may open only in the flight and the launch sequence (bay doors, tube, stars, approach, docking: chain $52D0), and
; not while a fade of the bay (the boot's, the attract's, the return from the page / the text screens) or of the text screen runs.
; C set = yes
        .a8
        .i16
gen_ok: lda f:FDM_
        bne @no
        lda f:FPM_
        bne @no
        lda f:H0_CHAIN+1
        cmp #>CH_FLIGHT
        bne @l
        lda f:H0_CHAIN
        cmp #<CH_FLIGHT
        beq @yes
@l:     lda f:H0_CHAIN+1
        cmp #>CH_LAUNCH
        bne @no
        lda f:H0_CHAIN
        cmp #<CH_LAUNCH
        bne @no
@yes:   sec
        rts
@no:    clc
        rts

; ================================================================== the VBI while the page is open
        .a8
        .i16
opt_vbi_e:
        ENTER
.ifdef OPTTEST
        inc nstc
        lda nstc
        cmp #2
        bcc :+
        inc dbg3                ; re-entered
:
.endif
        lda gen
        beq :+
        jsr genhold             ; (the generic path: the clock stays, the game's sound is muted)
:       lda ost
        cmp #1
        beq @build
        cmp #3
        beq @run
        cmp #4
        beq @leave
        cmp #5
        beq @quiet
        cmp #6
        beq @save
        cmp #7
        beq @fade
        cmp #8
        beq @rest
        lda #0                  ; (nothing open: the game's VBI must not stay held)
        sta f:H0_OPG
        bra @out
@build: jsr build
        bra @out
@run:   lda #1
        sta f:H0_VBSV           ; (overlay on, the page's XDL; blank ANTIC step 2: hook0's shadow, committed at the next VBI's start)
        jsr run
        bra @out
@leave: jsr leave
        bra @out
@quiet: jsr quiet
        bra @out
@save:  jsr saveb
        bra @out
@fade:  jsr fadeo
        bra @out
@rest:  jsr restb
@out:
.ifdef OPTTEST
        dec nstc
.endif
        LEAVE
        rtl

; ---- the generic path's per-VBI hold: RTCLOK back to the value at the open; the POKEY 1 volumes 0 unless the title tune plays ($E7: the tune
; flag; music.s / the game's sequencer keep running as in O4a); a creature sound on the Covox is cut
        .a8
        .i16
genhold:
        lda rt0
        sta f:$000012
        lda rt1
        sta f:$000013
        lda rt2
        sta f:$000014
        lda f:$0000E7
        bne @x                  ; the tune plays: CVX_ON may be the Covox title music (cvx.s music mode): leave it alone
        lda #0
        sta f:$00D201
        sta f:$00D203
        sta f:$00D205
        sta f:$00D207
        lda f:CVX_ON
        ora f:CVX_ON+1
        beq @x
        lda #0
        sta f:CVX_ON
        sta f:CVX_ON+1
@x:     rts

; ---- ost 5: the game is held; wait until its main thread has gone quiet (it finishes the frame it was in and stalls at its next wait:
; in flight at the frame gate with $42 set; the blitter idle for QN_PASS VBIs), then the VRAM is saved. Not quiet in time: nothing was
; touched, the game goes on
        .a8
        .i16
quiet:  inc qt
        lda qt
        cmp #QT_MAX
        bcs @abort
        lda f:VB_BLIT
        beq :+
        stz qn
        rts
:       inc qn
        lda #QN_PASS
        sta tmpv
        lda f:H0_CHAIN+1
        cmp #>CH_FLIGHT
        bne @t
        lda f:H0_CHAIN
        cmp #<CH_FLIGHT
        bne @t
        lda f:$000042           ; a flight frame waits for its flip: the main thread is at the gate
        bne @t
        lda #QN_FLIGHT          ; no frame: the landed / rescue loops (or a frame in progress: that is done within a few VBIs)
        sta tmpv
@t:     lda qn
        cmp tmpv
        bcc @x
        ldx #3                  ; (blank ANTIC step 2) the game's VIDEO_CONTROL / XDL_ADR as it left them: hook0's shadow (the game's
@sv:    lda f:H0_VBSV,x         ; VBI is held now: nothing else writes it until the close), put back at the restore's end
        sta vbsav,x
        dex
        bpl @sv
        stz svi
        lda #6
        sta ost
@x:     rts
@abort: stz ost
        stz gen
        lda #0
        sta f:H0_OPG
        rts

; ---- ost 6: VRAM $70000..$7FFFF to RAM bank SAVEB, one 4K bank a VBI
        .a8
        .i16
saveb:  lda f:VB_BLIT
        beq :+
        rts
:       lda f:MCTLSH
        pha
        lda f:VB_MBANK
        pha
        lda #$78
        sta f:MCTLSH
        sta f:VB_MCTL
        lda svi
        clc
        adc #$F0                ; VRAM bank $70 + svi, window on
        sta f:VB_MBANK
        rep #$20
        .a16
        lda svi
        and #$00FF
        xba
        asl a
        asl a
        asl a
        asl a                   ; svi * $1000
        tay
        ldx #$7000
        lda #$0FFF
        phb
        .byte $54, SAVEB, $00   ; mvn: dest bank SAVEB, source bank 0 (the window)
        plb
        sep #$20
        .a8
        pla
        sta f:VB_MBANK
        pla
        sta f:MCTLSH
        sta f:VB_MCTL
        inc svi
        lda svi
        cmp #16
        bcc @x
        lda #1                  ; saved: the page is built (ost 1: the dynamic items, the picture, the palette, the XDL)
        sta ost
@x:     rts

; ---- ost 7: the page fades to black (palette 3 entries OPT_PAL0 ..: the page's own, nothing of the game's)
        .a8
        .i16
fadeo:  LDX8 fk
        lda a:fadetab,x
        sta fsm
        lda #3
        sta f:VB_PSEL
        lda #OPT_PAL0
        sta f:VB_CSEL
        ldx #0
@pl:    lda a:opt_pal,x
        phx
        jsr scal
        plx
        sta f:VB_CR
        lda a:opt_pal+1,x
        phx
        jsr scal
        plx
        sta f:VB_CG
        lda a:opt_pal+2,x
        phx
        jsr scal
        plx
        sta f:VB_CB
        inx
        inx
        inx
        cpx #3 * OPT_NPAL
        bne @pl
        lda #0
        sta f:VB_PSEL
        lda fk
        beq @d
        dec fk
        rts
@d:     lda #8
        sta ost
        stz svi
        stz rinit
        rts

; A = (A * (fsm + 1)) >> 8 (8 x 8 bit shift-add)
        .a8
        .i16
scal:   sta sv
        lda fsm
        sta sm
        rep #$20
        .a16
        lda sv
        and #$00FF
        sta tmpw
        stz pr
        sep #$20
        .a8
        lda #8
        sta sc
@b:     lsr sm
        bcc @n
        rep #$20
        .a16
        lda pr
        clc
        adc tmpw
        sta pr
        sep #$20
        .a8
@n:     rep #$20
        .a16
        asl tmpw
        sep #$20
        .a8
        dec sc
        bne @b
        rep #$20
        .a16
        lda sv
        and #$00FF
        clc
        adc pr
        xba
        and #$00FF
        sep #$20
        .a8
        rts

; ---- ost 8: the black XDL on (a black row in free VRAM), VRAM $70000..$7FFFF back from SAVEB (a 4K bank a VBI), the phase's XDL (flight:
; the buffer the game's flip shows; the other phases set their own in every VBI), the game's VBI released
        .a8
        .i16
restb:  lda f:VB_BLIT
        beq :+
        rts
:       lda rinit
        bne @chunk
        rep #$20
        .a16
        stz usrc                ; the black row: the shadow's row 0
        lda #BLK_ROW & $FFFF
        sta ulo
        lda #OPT_W
        sta ucnt
        sep #$20
        .a8
        lda #^BLK_ROW
        sta uhi
        jsr upl
        rep #$20
        .a16
        lda #OPT_XDL - OPT_VRAM + $20
        sta usrc
        lda #BLK_XDL & $FFFF
        sta ulo
        lda #XDL_LEN
        sta ucnt
        sep #$20
        .a8
        lda #^BLK_XDL
        sta uhi
        jsr upl
        lda #<BLK_XDL           ; (blank ANTIC step 2: into hook0's shadow, committed at the next VBI's start, before that VBI's
        sta f:H0_VBSX           ; first chunk below: the page never shows while its VRAM is restored)
        lda #>BLK_XDL
        sta f:H0_VBSX+1
        lda #^BLK_XDL
        sta f:H0_VBSX+2
        lda #1
        sta f:H0_VBSV
        sta rinit
        rts
@chunk: lda f:MCTLSH
        pha
        lda f:VB_MBANK
        pha
        lda #$78
        sta f:MCTLSH
        sta f:VB_MCTL
        lda svi
        clc
        adc #$F0
        sta f:VB_MBANK
        rep #$20
        .a16
        lda svi
        and #$00FF
        xba
        asl a
        asl a
        asl a
        asl a
        tax                     ; the source: svi * $1000 in bank SAVEB
        ldy #$7000              ; the window
        lda #$0FFF
        phb
        .byte $54, $00, SAVEB   ; mvn: dest bank 0 (the window), source bank SAVEB
        plb
        sep #$20
        .a8
        pla
        sta f:VB_MBANK
        pla
        sta f:MCTLSH
        sta f:VB_MCTL
        inc svi
        lda svi
        cmp #16
        bcc @x
        ldx #3                  ; (blank ANTIC step 2) the game's shadow as it was at the open (VIDEO_CONTROL, XDL_ADR): the next
@rs:    lda vbsav,x             ; VBI's commit shows the phase again, nothing reverts it
        sta f:H0_VBSV,x
        dex
        bpl @rs
        lda f:H0_CHAIN+1        ; flight: the XDL of the buffer that the game's next flip shows (hook0.s shxdl)
        cmp #>CH_FLIGHT
        bne @fin
        lda f:H0_CHAIN
        cmp #<CH_FLIGHT
        bne @fin
        lda f:HDRAW
        and #3
        sta tmpv
        LDX8 tmpv
        lda f:H0_PRV,x
        sta tmpv
        LDX8 tmpv
        lda f:H0_XDL_L,x
        sta f:H0_VBSX           ; (the shadow: as saved, unless a flip was due)
        lda f:H0_XDL_M,x
        sta f:H0_VBSX+1
        lda #0
        sta f:H0_VBSX+2
@fin:   lda gen
        bne :+
        jsl FAR_CLOSE           ; the bay idle / the title (O4a): the fades' side (the bay's door afresh + fade-in, the title's fade-in)
:       stz ost
        stz gen
        lda #0
        sta f:H0_OPG
@x:     rts

; ---- build: the dynamic items into the shadow, one a VBI, then the picture uploaded 4K a VBI, then palette, XDL, on
        .a8
        .i16
build:  lda f:VB_BLIT           ; (the blitter must be done with the bay's last job: the window writes would race it)
        beq :+
        rts
:
.ifdef DIAG
        jsr dgbuild             ; (DIAG1) a picture restore step or one table line this VBI: C set
        bcc :+
        rts
:
.endif
        jsr pick
        bcc @upl
        jsr draw_item
        rts
@upl:   rep #$20
        .a16
        lda upoff
        cmp #OPT_SIZE
        bcs @fin
        sta usrc
        sta ulo
        lda #OPT_SIZE
        sec
        sbc upoff
        cmp #4096
        bcc :+
        lda #4096
:       sta ucnt
        clc
        adc upoff
        pha
        sep #$20
        .a8
        lda #^OPT_VRAM
        sta uhi
        jsr upl
        rep #$20
        .a16
        pla
        sta upoff
        sep #$20
        .a8
        rts
        .a8
@fin:   sep #$20
        .a8
        rep #$20                ; the XDL (22 bytes behind the picture in the shadow) to VRAM
        .a16
        lda #OPT_XDL - OPT_VRAM
        sta usrc
        sta ulo
        lda #XDL_LEN
        sta ucnt
        sep #$20
        .a8
        lda #^OPT_VRAM
        sta uhi
        jsr upl
        lda #3                  ; palette 3: the page's colours (OPT_PAL0 ..)
        sta f:VB_PSEL
        lda #OPT_PAL0
        sta f:VB_CSEL
        ldx #0
@pl:    lda a:opt_pal,x
        sta f:VB_CR
        lda a:opt_pal+1,x
        sta f:VB_CG
        lda a:opt_pal+2,x
        sta f:VB_CB
        inx
        inx
        inx
        cpx #3 * OPT_NPAL
        bne @pl
        lda #0
        sta f:VB_PSEL
        lda #<OPT_XDL           ; (blank ANTIC step 2: into hook0's shadow, committed at the next VBI's start)
        sta f:H0_VBSX
        lda #>OPT_XDL
        sta f:H0_VBSX+1
        lda #^OPT_XDL
        sta f:H0_VBSX+2
        lda #1
        sta f:H0_VBSV
        lda #3
        sta ost
        rts

; ---- running: the stick, one dirty item a VBI
        .a8
        .i16
run:    jsr readin
        lda svp
        beq :+
        jmp svrun               ; SAVE is pending (SAVING... drawn / the SIO running): no input
:       lda fire                ; fire or OPTION (a press) leaves
        beq :+
        lda pfire
        beq @leave
:       lda optk
        beq :+
        lda popt
        beq @leave
:       lda fire
        sta pfire
        lda optk
        sta popt
.ifdef DIAG
        lda dgm                 ; (DIAG1) the table: its own stick handling (dgrun)
        beq :+
        jmp dgrun
:
.endif
        lda dirs
        cmp lastdir
        beq @same
        sta lastdir             ; a new direction: acts now, the repeat starts after the delay
        cmp #0
        beq @pick
        lda f:SET_HW_NTSC
        beq :+
        lda #REP_DELAY_NTSC
        bra :++
:       lda #REP_DELAY_PAL
:       sta rept
        stz isrep
        lda lastdir
        jsr act
        bra @pick
@same:  cmp #0
        beq @pick
        dec rept
        bne @pick
        lda f:SET_HW_NTSC
        beq :+
        lda #REP_RATE_NTSC
        bra :++
:       lda #REP_RATE_PAL
:       sta rept
        lda #1
        sta isrep
        lda lastdir
        jsr act
@pick:  jsr pick
        bcc @r
        pha
        jsr draw_item
        pla
        jsr upload_item
@r:     rts
@leave: lda #4                  ; wait for everything to be released, then the game gets the VBI back
        sta ost
        jsr leave_hook
        rts

; the stick, fire, OPTION as they are: dirs bit0 up, 1 down, 2 left, 3 right (the first of them in that order), fire, optk (1 = pressed)
        .a8
        .i16
readin: lda f:P_PORTA
        and #$0F
        eor #$0F
        beq @d
        lsr a
        bcs @up
        lsr a
        bcs @dn
        lsr a
        bcs @lf
        lda #8
        bra @d
@up:    lda #1
        bra @d
@dn:    lda #2
        bra @d
@lf:    lda #4
@d:     sta dirs
        lda f:P_TRIG0
        and #1
        eor #1
        sta fire
        lda f:P_CONSOL
        and #4
        eor #4
        lsr a
        lsr a
        sta optk
.ifdef OPTTEST
        lda f:$01EF40           ; test builds only: bit 0 OPTION, bit 1 fire, bits 2..5 the stick (up, down, left, right)
        and #1
        ora optk
        sta optk
        lda f:$01EF40
        and #2
        beq :+
        lda #1
        sta fire
:       lda dirs
        bne :+
        lda f:$01EF40
        lsr a
        lsr a
        and #$0F
        sta dirs
:
.endif
        rts

; leaving: everything released (stick centred, fire, START, SELECT, OPTION up) so that the game's poll sees nothing
        .a8
        .i16
leave:  lda f:VB_BLIT
        bne @w
        lda f:P_PORTA
        and #$0F
        cmp #$0F
        bne @w
        lda f:P_TRIG0
        and #1
        beq @w
        lda f:P_CONSOL
        and #7
        cmp #7
        bne @w
        lda #FADE_STEPS         ; fade out, restore (ost 7, 8); the bay / title path closes (fvpclose) at the end of the restore
        sta fk
        lda #7
        sta ost
@w:     rts

; O5: SAVE (stick right on the SAVE line, a press: not the repeat) shows "SAVING..." (svst 3, both items drawn and uploaded in the next two
; VBIs), then svrun does the SIO in the VBI after that and sets svst to the result.  Nothing is written when the page is left (leave_hook stays empty).
; The SIO (HOF_SAVE, sio.s: ~0.3 - 1 s with a real drive, polled, I set) runs inside this VBI: snd.s vbi_entry's `busy` guard (set from the start of every
; page VBI) makes each NMI that arrives meanwhile return at once (the music pauses; its tick clock and RTCLOK catch up / are put back by the next held VBI).
        .a8
        .i16
leave_hook:
        rts

savereq:
        lda isrep               ; (a held stick does not save again)
        bne @x
        lda #3                  ; SAVING...: drawn first, the SIO follows in svrun
        sta svst
        lda #1
        sta svp
        lda #(1 << I_SAVE) | (1 << I_FOOT)
        ora dirty
        sta dirty
@x:     rts

; SAVE pending: the input is only tracked (a held stick is no new action afterwards), one dirty item a VBI, then the SIO
svrun:  lda dirs
        sta lastdir
        lda fire
        sta pfire
        lda optk
        sta popt
        lda dirty
        beq @io
        jsr pick
        bcc @r
        pha
        jsr draw_item
        pla
        jsr upload_item
@r:     rts
@io:    jsl HOF_SAVE            ; A = 0 saved, 1 no disk, 2 foreign, 3 error (sio.s looks for RFSCORES.DAT on D1: / D2: again: the disk may have been swapped)
        cmp #1
        bcc @ok
        beq @nd
        cmp #3
        bcc @fo
        lda #5                  ; DISK ERROR (a drive that answered: write protected, bad sector, ...)
        bra @st
@fo:    lda #4                  ; NO SCORES FILE
        bra @st
@nd:    lda #1                  ; NO DISK DRIVE
        bra @st
@ok:    lda #2                  ; SAVED
@st:    sta svst
        stz svp
        lda #(1 << I_SAVE) | (1 << I_FOOT)
        ora dirty
        sta dirty
        rts

; ---- act: A = the direction (1 up, 2 down, 4 left, 8 right)
        .a8
        .i16
act:    sta adir
        cmp #1
        beq @up
        cmp #2
        beq @dn
        lda sel
        cmp #I_MUSIC
        beq @mus
        cmp #I_PVOL
        beq @pv
        cmp #I_CVOL
        beq @cv
        cmp #I_COVOX
        beq @cov
        lda adir                ; the SAVE line: right saves
        cmp #8
        beq :+
        rts
:       jmp savereq
@mus:   jsr wmus
        sta f:SET_MUSIC         ; (music.s mus_vbi sees the change and restarts the song choice)
        lda #1 << I_FOOT        ; (the footer's "COVOX: NONE FOUND" / "STEREO: NO 2ND POKEY")
        ora dirty
        sta dirty
        bra @chg
@cov:   jsr wcov
        sta f:SET_COVOX
        lda #(1 << I_CVOL) | (1 << I_FOOT)      ; (the COVOX volume shows dim while COVOX is OFF)
        ora dirty
        sta dirty
        bra @chg
@pv:    lda f:SET_PVOL
        jsr volstep
        sta f:SET_PVOL
        bra @chg
@cv:    lda f:SET_CVOL
        jsr volstep
        sta f:SET_CVOL
        bra @chg
@up:    LDX8 sel
        lda a:selup,x
        bra @mv
@dn:    LDX8 sel
        lda a:seldn,x
@mv:    pha
        LDX8 sel
        lda a:bitm,x
        ora dirty
        sta dirty
        pla
        sta sel
        LDX8 sel
        lda a:bitm,x
        ora dirty
        sta dirty
@x:     rts
@chg:   LDX8 sel                ; a value changed: its line, and the SAVE state is "not saved" again
        lda a:bitm,x
        ora dirty
        sta dirty
        lda svst
        beq @x
        stz svst
        lda #(1 << I_SAVE) | (1 << I_FOOT)
        ora dirty
        sta dirty
        rts

        .a8
        .i16
wmus:   lda f:SET_AVMUS         ; MUSIC stepped (STEREO only with a second POKEY: snd_init's mask) -> A
        ldx #6
        jsr wrapm
        lda f:SET_MUSIC
        bra wrapx

wcov:   lda f:SET_AVCOV         ; COVOX stepped (D280 / D600 / D700 only where they can be: snd_init's mask) -> A
        ldx #5
        jsr wrapm
        lda f:SET_COVOX
        bra wrapx

wrapm:  ora #1                  ; the choices' availability mask (bit n = choice n; AUTO, bit 0, forced: the loop below always ends)
        sta wm                  ; and X = their number (5 COVOX, 6 MUSIC), for wrapx
        stx wn
        rts

        .a8
        .i16
wrapx:  sta tmpv                ; a value 0..wn-1 stepped by adir (8 right, 4 left), wrapping; a choice whose bit is clear in wm is
@again: lda adir                ; skipped (this machine lacks it: settings.inc SET_AVCOV / SET_AVMUS; the VBXE's page as before)
        cmp #8
        beq @r
        lda tmpv
        bne :+
        lda wn
:       dec a
        bra @c
@r:     lda tmpv
        inc a
        cmp wn
        bcc @c
        lda #0
@c:     sta tmpv
        LDX8 tmpv
        lda a:bitm,x
        and wm
        beq @again
        lda tmpv
        rts

        .a8
        .i16
volstep: sta tmpv               ; 0..15, no wrap
        lda adir
        cmp #8
        beq @r
        lda tmpv
        beq @k
        dec a
        rts
@r:     lda tmpv
        cmp #15
        bcs @k
        inc a
        rts
@k:     lda tmpv
        rts

; the next dirty item (lowest first): C set, A = item, its bit cleared; C clear: none
        .a8
        .i16
pick:   lda dirty
        beq @none
        ldx #0
@f:     lsr a
        bcs @got
        inx
        bra @f
@got:   lda a:bitm,x
        eor #$FF
        and dirty
        sta dirty
        txa
        sec
        rts
@none:  clc
        rts

; ================================================================== drawing into the shadow
; rect: rx (16), ry, rh (rows), rw (16), rcol; ry runs on
        .a8
        .i16
rect:   rep #$20
        .a16
        lda ry
        and #$00FF
        asl a
        tax
        lda rowt,x
        clc
        adc rx
        tax
        ldy rw
        sep #$20
        .a8
        lda rcol
@px:    sta f:SHADOW,x
        inx
        dey
        bne @px
        inc ry
        dec rh
        bne rect
        rts

; text: tp -> zero-terminated ASCII, tx (16) / ty, tcol; tx runs on (7 a character)
        .a8
        .i16
text:   ldx tp
@ch:    lda a:0,x
        beq @d
        inx
        stx tp
        jsr glyph
        rep #$20
        .a16
        lda tx
        clc
        adc #7
        sta tx
        sep #$20
        .a8
        ldx tp
        bra @ch
@d:     rts

; glyph: A = ASCII, drawn at tx / ty in tcol (the set bits only)
        .a8
        .i16
glyph:  rep #$20
        .a16
        and #$00FF
        sec
        sbc #32
        cmp #59
        bcc :+
        lda #0
:       sta tmpw
        asl a
        asl a
        asl a
        sec
        sbc tmpw
        clc
        adc #opt_font
        tay                     ; Y = the glyph's 7 rows
        lda ty
        and #$00FF
        asl a
        tax
        lda rowt,x
        clc
        adc tx
        tax                     ; X = the shadow offset of the top left pixel
        sep #$20
        .a8
        lda #7
        sta gr
@row:   lda a:0,y
        asl a
        asl a
        sta gb
        phx
        lda #6
        sta gc
@bit:   asl gb
        bcc :+
        lda tcol
        sta f:SHADOW,x
:       inx
        dec gc
        bne @bit
        rep #$20
        .a16
        pla                     ; (the row's start, pushed as a word)
        clc
        adc #OPT_W
        tax
        sep #$20
        .a8
        iny
        dec gr
        bne @row
        rts

; text centred: tp, ty, tcol
        .a8
        .i16
ctext:  jsr slen
        rep #$20
        .a16
        lda sl
        and #$00FF
        sta tmpw
        asl a
        asl a
        asl a
        sec
        sbc tmpw                ; 7 n
        sta tmpw
        lda #OPT_W + 1
        sec
        sbc tmpw
        lsr a
        sta tx
        sep #$20
        .a8
        jmp text

; sl = the length of the string at tp
        .a8
        .i16
slen:   ldx tp
        ldy #0
@l:     lda a:0,x
        beq @d
        inx
        iny
        bra @l
@d:     tya
        sta sl
        rts

; the band rows of an item: rk rows from ry; colour: selected (edge / bar) or the backdrop
        .a8
        .i16
bandrows:
        stz rk
@row:   lda isel
        beq @bg
        lda rk
        beq @edge
        cmp #14
        beq @edge
        lda #C_SELBAR
        bra @c
@edge:  lda #C_SELEDGE
        bra @c
@bg:    LDX8 ry
        lda a:opt_bg,x
@c:     sta rcol
        rep #$20
        .a16
        lda #20
        sta rx
        lda #OPT_W - 40
        sta rw
        sep #$20
        .a8
        lda #1
        sta rh
        jsr rect
        inc rk
        lda rk
        cmp rkn
        bne @row
        rts

        .a8
        .i16
draw_item:
        sta it
        cmp #I_FOOT
        bne :+
        jmp draw_foot
:       LDX8 it
        lda a:ytab,x
        sta iy
        stz isel
        lda it
        cmp sel
        bne :+
        inc isel                ; (the SOUND HW line is never selected)
:       lda iy
        sec
        sbc #4
        sta ry
        lda #15
        sta rkn
        jsr bandrows
        lda isel
        beq @nl
        ldx #0                  ; the arrow: 4 columns, 7 / 5 / 3 / 1 high
@ar:    rep #$20
        .a16
        txa
        clc
        adc #25
        sta rx
        sep #$20
        .a8
        txa
        clc
        adc iy
        sta ry
        txa
        asl a
        eor #$FF
        sec
        adc #7                  ; 7 - 2 i
        sta rh
        lda #C_GREEN
        sta rcol
        rep #$20
        .a16
        lda #1
        sta rw
        sep #$20
        .a8
        phx
        jsr rect
        plx
        inx
        cpx #4
        bne @ar
@nl:    LDX8 it                 ; the label
        txa
        asl a
        tax
        rep #$20
        .a16
        lda a:labels,x
        sta tp
        lda #X_LAB
        sta tx
        sep #$20
        .a8
        lda iy
        sta ty
        lda it
        cmp #I_HW
        bne :+
        lda #C_DIM
        bra @lc
:       lda isel
        beq :+
        lda #C_GREEN
        bra @lc
:       lda #C_LABEL
@lc:    sta tcol
        jsr text
        lda it                  ; the value
        cmp #I_MUSIC
        bne :+
        ldx #ch_music
        lda f:SET_AVMUS
        sta chav
        lda #6
        sta chn
        lda #5
        sta chgap
        lda f:SET_MUSIC
        jmp choices
:       cmp #I_COVOX
        bne :+
        ldx #ch_covox
        lda f:SET_AVCOV
        sta chav
        lda #5
        sta chn
        lda #7
        sta chgap
        lda f:SET_COVOX
        jmp choices
:       cmp #I_PVOL
        bne :+
        lda #1
        sta ven
        stz ven+1
        lda f:SET_PVOL
        jmp vol
:       cmp #I_CVOL
        bne :+
        stz ven+1
        lda #1                  ; enabled unless COVOX is OFF
        sta ven
        lda f:SET_COVOX
        cmp #4
        bne @cvon
        stz ven
@cvon:  lda f:SET_CVOL
        jmp vol
:       cmp #I_HW
        bne @save
        jmp hwline
@save:  lda svst                ; SAVE
        bne :+
        ldx #s_push
        lda isel
        beq @a
        lda #C_GREEN
        bra @st
@a:     lda #C_AMBER
        bra @st
:       cmp #1
        bne :+
        ldx #s_nodisk
        lda #C_OFFC
        bra @st
:       cmp #2
        bne :+
        jsr unitfix
        ldx #s_saved
        lda #C_GREEN
        bra @st
:       cmp #3
        bne :+
        ldx #s_saving
        lda #C_AMBER
        bra @st
:       cmp #4
        bne :+
        ldx #s_notsc
        lda #C_OFFC
        bra @st
:       ldx #s_dskerr
        lda #C_OFFC
@st:    sta tcol
        stx tp
        rep #$20
        .a16
        lda #X_VAL
        sta tx
        sep #$20
        .a8
        lda iy
        sta ty
        jmp text

; the choice words: X = table of chn string pointers (chn, chgap set by the caller), A = the current one; the current is lit (a block behind it)
        .a8
        .i16
choices:
        sta chcur
        stx chp
        rep #$20
        .a16
        lda #X_VAL
        sta cx
        sep #$20
        .a8
        stz ci
@w:     rep #$20
        .a16
        lda ci
        and #$00FF
        asl a
        clc
        adc chp
        tax
        lda a:0,x
        sta tp
        sep #$20
        .a8
        jsr slen
        rep #$20
        .a16
        lda sl
        and #$00FF
        sta tmpw
        asl a
        asl a
        asl a
        sec
        sbc tmpw
        dec a
        sta cw                  ; the width: 7 n - 1
        sep #$20
        .a8
        lda ci
        cmp chcur
        bne @off
        rep #$20                ; lit: the block, the text in amber (green on the selected line)
        .a16
        lda cx
        sec
        sbc #2
        sta rx
        lda cw
        clc
        adc #4
        sta rw
        sep #$20
        .a8
        lda iy
        sec
        sbc #2
        sta ry
        lda #11
        sta rh
        lda isel
        beq :+
        lda #C_GREENBG
        bra :++
:       lda #C_AMBERBG
:       sta rcol
        jsr rect
        lda isel
        beq :+
        lda #C_GREEN
        bra @tc
:       lda #C_AMBER
        bra @tc
@off:   LDX8 ci                 ; (a choice this machine lacks, e.g. the VBXE's page in the COVOX row: dimmed, never selectable: wrapx)
        lda a:bitm,x
        and chav
        bne :+
        lda #C_DIM
        bra @tc
:       lda #C_OFFC
@tc:    sta tcol
        rep #$20
        .a16
        lda cx
        sta tx
        sep #$20
        .a8
        lda iy
        sta ty
        jsr text
        rep #$20
        .a16
        lda cx
        clc
        adc cw
        clc
        adc chgap               ; (7 px between the words; the MUSIC line's six words use 5)
        sta cx
        sep #$20
        .a8
        inc ci
        lda ci
        cmp chn                 ; (5 words: COVOX; 6: MUSIC)
        beq :+
        jmp @w
:       rts

; a volume line: A = 0..15, ven = 1 enabled / 0 dim: 16 segments and the number
        .a8
        .i16
vol:    sta vv
        stz ci
@s:     rep #$20
        .a16
        lda ci
        and #$00FF
        asl a
        asl a
        asl a
        clc
        adc #X_VAL
        sta rx
        lda #6
        sta rw
        sep #$20
        .a8
        lda iy
        sta ry
        lda #7
        sta rh
        lda #C_SEGOFF
        ldy ven
        beq @c                  ; (ven is a byte followed by a zero)
        lda ci
        cmp vv
        bcs @c0
        lda isel
        beq :+
        lda #C_GREEN
        bra @c
:       lda #C_AMBER
        bra @c
@c0:    lda #C_SEGOFF
@c:     sta rcol
        jsr rect
        inc ci
        lda ci
        cmp #15
        bne @s
        lda ven                 ; the number (two characters, the first blank below 10) / "--"
        beq @dash
        lda vv
        ldx #0
        cmp #10
        bcc :+
        sec
        sbc #10
        ldx #1
:       clc
        adc #'0'
        sta numbuf+1
        txa
        beq :+
        lda #'1'
        bra :++
:       lda #' '
:       sta numbuf
        lda isel
        beq :+
        lda #C_GREEN
        bra @n
:       lda #C_AMBER
        bra @n
@dash:  lda #'-'
        sta numbuf
        sta numbuf+1
        lda #C_OFFC
@n:     sta tcol
        stz numbuf+2
        rep #$20
        .a16
        lda #numbuf
        sta tp
        lda #X_VAL + 15 * 8 + 6
        sta tx
        sep #$20
        .a8
        lda iy
        sta ty
        jmp text

; the SOUND HW line from the detection results (settings.inc)
        .a8
        .i16
hwline: rep #$20
        .a16
        stz hwi
        sep #$20
        .a8
        lda f:SET_HW_MAX
        cmp #1
        beq @mx
        cmp #2
        beq @unk
        ldx #s_stock
        lda f:SET_HW_P2         ; (a plain stereo POKEY found by snd.s probe2)
        beq :+
        ldx #s_stock2
:       jsr app
        bra @cv
@unk:   ldx #s_unk
        jsr app
        bra @cv
@mx:    ldx #s_max
        jsr app
        lda f:SET_HW_P2
        beq :+
        ldx #s_p2
        bra :++
:       ldx #s_p1
:       jsr app
@cv:    lda f:SET_HW_COVOX
        beq @e
        ldx #s_cov
        jsr app
@e:     ldy hwi
        lda #0
        sta hwbuf,y
        rep #$20
        .a16
        lda #hwbuf
        sta tp
        lda #X_VAL
        sta tx
        sep #$20
        .a8
        lda iy
        sta ty
        lda #C_CYAN
        sta tcol
        jmp text
app:    ldy hwi                 ; append the string at X to hwbuf
@l:     lda a:0,x
        beq @d
        sta hwbuf,y
        inx
        iny
        bra @l
@d:     sty hwi
        rts

; the footer: the controls, and the disk state of the SAVE
        .a8
        .i16
draw_foot:
        lda #FOOT_Y0
        sta ry
        lda #FOOT_N
        sta rkn
        stz isel
        jsr bandrows
        rep #$20
        .a16
        lda #s_help
        sta tp
        sep #$20
        .a8
        lda #152
        sta ty
        lda #C_LABEL
        sta tcol
        jsr ctext
        lda svst
        bne @sv0
        jmp @m
@sv0:   cmp #1
        bne @s2
        ldx #s_nosave
        lda #C_OFFC
        bra @t
@s2:    cmp #2
        bne @s3
        ldx #s_ondisk
        lda #C_DIM
        bra @t
@s3:    cmp #3
        bne @s4
        ldx #s_wait
        lda #C_AMBER
        bra @t
@s4:    cmp #4
        bne @s5
        ldx #s_foreign
        lda #C_OFFC
        bra @t
@s5:    ldx #s_fail
        lda #C_OFFC
@t:     sta tcol
        stx tp
        lda #163
        sta ty
        jmp ctext
@m:     lda f:SET_MUSIC         ; no save message: the music mode's warning (the old OPTION strip messages)
        cmp #MUS_COVOX
        bne @st
        lda f:SET_COVOX         ; a Covox is available: D280 / D600 / D700 chosen, or AUTO and one detected
        beq @au
        cmp #4
        bcc @x
        bra @nc                 ; OFF
@au:    lda f:SET_CVAUTO        ; (what AUTO plays on: snd_init)
        bne @x
@nc:    ldx #s_nocvx
        bra @mm
@st:    cmp #MUS_STEREO
        bne @x
        lda f:SET_HW_P2
        bne @x
        ldx #s_nop2
@mm:    stx tp
        lda #C_AMBER
        sta tcol
        lda #163
        sta ty
        jmp ctext
@x:     jsr unitfix
        lda f:HOF_STATE         ; no save message and no music warning: what the disk drive had at boot / at the last SAVE
        cmp #5
        bcs @dx
        asl a
        sta tmpv
        LDX8 tmpv
        lda a:dsttab,x
        sta tp
        lda a:dsttab+1,x
        sta tp+1
        lda #C_DIM
        sta tcol
        lda #163
        sta ty
        jmp ctext
@dx:    rts
dsttab: .word s_dnone, s_ddisk, s_dblank, s_dforn, s_derr

; the unit digit of the texts that name it (SAVED TO D1: / SCORES FILE ON D1:): sio.s HOF_UNIT, 1 or 2 (0: 1)
        .a8
unitfix: lda f:HOF_UNIT
        cmp #2
        beq :+
        lda #1
:       ora #'0'
        sta u_saved
        sta u_ddisk
        rts

; an item's rows to VRAM
        .a8
        .i16
upload_item:
        sta it2
        LDX8 it2
        lda a:r0tab,x
        sta r0v
        lda a:nrtab,x
        sta nrv
        rep #$20
        .a16
        lda r0v
        and #$00FF
        asl a
        tax
        lda rowt,x
        sta usrc
        sta ulo
        lda nrv
        and #$00FF
        asl a
        tax
        lda rowt,x
        sta ucnt
        sep #$20
        .a8
        lda #^OPT_VRAM
        sta uhi
        jmp upl

; upl: usrc (offset in the shadow, bank SHB) -> VRAM uhi:ulo, ucnt bytes, through the MEMAC window in 4K pieces
        .a8
        .i16
upl:    lda f:MCTLSH
        pha
        lda f:VB_MBANK
        pha
        lda #$78                ; MEMAC A on: window $7000, CPU, 4K
        sta f:MCTLSH
        sta f:VB_MCTL
@lp:    rep #$20
        .a16
        lda ulo
        and #$0FFF
        sta uoff
        lda #$1000
        sec
        sbc uoff
        sta un
        lda ucnt
        cmp un
        bcs :+
        sta un
:       lda ulo
        .repeat 12
        lsr a
        .endrepeat
        sep #$20
        .a8
        sta tmpv
        lda uhi
        asl a
        asl a
        asl a
        asl a
        ora tmpv
        ora #$80
        sta f:VB_MBANK
        rep #$20
        .a16
        lda uoff
        clc
        adc #$7000
        tay
        ldx usrc
        lda un
        dec a
        phb
        .byte $54, $00, SHB     ; mvn: dest bank 0 (the window), source bank
        plb
        stx usrc
        lda ulo
        clc
        adc un
        sta ulo
        sep #$20
        .a8
        bcc :+
        inc uhi
:       rep #$20
        .a16
        lda ucnt
        sec
        sbc un
        sta ucnt
        sep #$20
        .a8
        lda ucnt
        ora ucnt+1
        beq :+
        jmp @lp
:       pla
        sta f:VB_MBANK
        pla
        sta f:MCTLSH
        sta f:VB_MCTL
        rts

.ifdef DIAG
; ================================================================== DIAG1: the lost-START table (make DIAG=1; test carts only)
; OPTION (any phase the page opens in) shows hires.s DIAG's counters (vbxe.inc DG_*, bank $4B) instead of the items, in the
; page's font at twice its size (14 x 14 pixels a character), DG_NL lines of 18 rows, one line drawn a VBI into the shadow (the
; build step), then the whole page uploaded as usual. SELECT held at the OPTION press: the normal page (the shadow's picture is
; unpacked again first, 4 KB a VBI, when the table drew over it). In the table a new stick direction turns the page:
;   page 1  LOST nnnnn  RACE nnnnn          lost STARTs (all sites), races
;           LAST xx AT mm:ss  P1            the last lost START's site and flight time
;           xx nnnnn M  xx nnnnn M          per site with a count or races: site, lost STARTs, M = SB_LOCK at them
;                                           (L held = a main-code start sequence, U = 0, B = both, blank = races only)
;   page 2  CALLERS  RACES  P2
;           xx AAAA nnnn BBBB nnnn          per site with lost STARTs: caller A (hex: the return address above the site's
;                                           routine), its lost STARTs (up to 9999), caller B the same (a third: only the total)
;           xx RACE nnnnn                   per site with races: their number
;   page 3  WAIT nnnnn  TO nnnnn            (SAFESTART) starts that found the blitter busy and waited, waits that timed out
;           FI nnnnn  T:TIMEOUT P3          (SAFE2) false idles: an idle read, then a busy one inside the confirmation window
;           xx W nnnnn F nnnnn T            per site with waits or false idles (up to 8): site, its waits, its false idles,
;                                           T = it had a timeout
; Fire / OPTION leave as on the normal page; the settings cannot be changed from the table.
DG_NL   = 10                    ; text lines
DG_Y0   = 4                     ; the first line's top row
        .a8
        .i16
dgopen: lda f:P_CONSOL
        and #2                  ; (0 = SELECT held)
        beq @norm
        lda #1
        sta dgm
        sta dgpic
        stz dirty               ; no items
        stz dgpg
        stz dgln
        rts
@norm:  stz dgm
        lda dgpic
        beq @x
        stz dgpic
        lda #1                  ; the table drew over the picture: unpack it again first (dgunstep)
        sta dgunp
        rep #$20
        .a16
        stz dux
        stz duy
        stz dun
        sep #$20
        .a8
@x:     rts

; run, the table showing (after the fire / OPTION tests): a new stick direction turns its page (redrawn and uploaded again by
; the build step); no settings
dgrun:  lda dirs
        cmp lastdir
        beq @x
        sta lastdir
        cmp #0
        beq @x
        lda dgpg
.ifdef SAFESTART
        inc a                   ; (pages 0, 1, 2)
        cmp #3
        bcc :+
        lda #0
:
.else
        eor #1
.endif
        sta dgpg
        stz dgln
        rep #$20
        .a16
        stz upoff
        sep #$20
        .a8
        lda #1
        sta ost
@x:     rts

; the build step's share (C set: done for this VBI)
dgbuild:
        lda dgunp
        beq @t
        jsr dgunstep
        sec
        rts
@t:     lda dgm
        beq @no
        lda dgln
        cmp #DG_NL
        bcs @no
        jsr dgline
        inc dgln
        sec
        rts
@no:    clc
        rts

; the picture (opt_img, as opt_init) into the shadow again, up to 4 KB a call; dgunp = 0 when done
dgunstep:
        rep #$20
        .a16
        lda #4096
        sta dgb
        ldx dux
        ldy duy
@lp:    lda dun
        bne @f
        cpx #OPT_SIZE
        bcs @end
        lda a:opt_img,y         ; (count, value): count 0 = 256 (opt_init's dec / bne)
        iny
        iny
        sta dgw
        and #$00FF
        bne :+
        lda #256
:       sta dun
@f:     cpx #OPT_SIZE
        bcs @end
        sep #$20
        .a8
        lda dgw + 1
        sta f:SHADOW,x
        rep #$20
        .a16
        inx
        dec dun
        dec dgb
        bne @lp
        stx dux
        sty duy
        sep #$20
        .a8
        rts
@end:   sep #$20
        .a8
        stz dgunp
        rts

; line dgln of page dgpg: its rows cleared to the backdrop (line 0 from row 0, the last one to the page's end), then the text
dgline: lda dgln
        asl a
        sta dgy
        asl a
        asl a
        asl a
        clc
        adc dgy                 ; 18 rows a line
        adc #DG_Y0
        sta dgy
        lda dgln
        beq :+
        lda dgy
        sec
        sbc #2
        bra :++
:       lda #0
:       sta ry
        lda dgln
        cmp #DG_NL - 1
        bne :+
        lda #OPT_H
        bra :++
:       lda dgy
        clc
        adc #16
:       sec
        sbc ry
        sta dgn
@cl:    LDX8 ry
        cpx #OPT_GRAD_ROWS
        bcc :+
        ldx #OPT_GRAD_ROWS - 1
:       lda a:opt_bg,x
        sta rcol
        rep #$20
        .a16
        stz rx
        lda #OPT_W
        sta rw
        sep #$20
        .a8
        lda #1
        sta rh
        jsr rect                ; (ry runs on)
        dec dgn
        bne @cl
        jsr dgtext
        lda dgy
        sta ty
        rep #$20
        .a16
        lda #14
        sta tx
        lda #dgbuf
        sta tp
        sep #$20
        .a8
        jmp text2

; the line's text into dgbuf (zero-terminated), its colour into tcol
dgtext: ldy #0
        lda dgpg
        beq :+
        jmp dgtx1
:       lda dgln
        bne @l1
        ldx #dgs_lost           ; LOST nnnnn  RACE nnnnn
        jsr dgps
        rep #$20
        .a16
        lda f:DG_TOT
        jsr dgp5
        .a8
        ldx #dgs_race
        jsr dgps
        rep #$20
        .a16
        lda f:DG_RTOT
        jsr dgp5
        .a8
        lda #C_AMBER
        jmp dgtend
@l1:    cmp #1
        bne @tab
        ldx #dgs_last           ; LAST xx AT mm:ss  P1
        jsr dgps
        lda f:DG_LSITE
        bne :+
        ldx #dgs_none
        jsr dgps
        bra @p
:       jsr dgp2
        ldx #dgs_at
        jsr dgps
        lda f:DG_LMIN
        jsr dgp2
        lda #':'
        jsr dgpc
        lda f:DG_LSEC
        jsr dgp2
@p:     ldx #dgs_p1
        jsr dgps
        lda #C_LABEL
        jmp dgtend
@tab:   stz dgkind              ; two entries a line: sites with lost STARTs or races
        sec
        sbc #2
        asl a
        sta dgk2
        jsr dgent
        ldx #dgs_sp2
        jsr dgps
        lda dgk2
        inc a
        jsr dgent
        lda #C_LABEL
        jmp dgtend
dgtx1:
.ifdef SAFESTART
        cmp #2                  ; (A = dgpg) page 3: the waits
        bne :+
        jmp dgtx2
:
.endif
        lda dgln                ; page 2
        bne @l
        ldx #dgs_cal
        jsr dgps
        lda #C_AMBER
        jmp dgtend
@l:     dec a
        sta dgk2
        lda #1                  ; first the sites with lost STARTs: their callers
        sta dgkind
        lda dgk2
        jsr dgfind
        bcc @r
        rep #$20
        .a16
        txa
        lsr a
        sep #$20
        .a8
        jsr dgp2
        lda #' '
        jsr dgpc
        rep #$20
        .a16
        lda f:DG_CA,x
        jsr dgph4
        .a8
        lda #' '
        jsr dgpc
        rep #$20
        .a16
        lda f:DG_NA,x
        jsr dgp4
        .a8
        rep #$20
        .a16
        lda f:DG_NB,x
        sep #$20
        .a8
        beq @x1
        lda #' '
        jsr dgpc
        rep #$20
        .a16
        lda f:DG_CB,x
        jsr dgph4
        .a8
        lda #' '
        jsr dgpc
        rep #$20
        .a16
        lda f:DG_NB,x
        jsr dgp4
        .a8
@x1:    lda #C_LABEL
        bra dgtend
@r:     lda dgk2                ; then the sites with races
        sec
        sbc dgnm                ; (dgfind: the number of sites with lost STARTs)
        pha
        lda #2
        sta dgkind
        pla
        jsr dgfind
        bcc @e
        rep #$20
        .a16
        txa
        lsr a
        sep #$20
        .a8
        jsr dgp2
        phx
        ldx #dgs_rc
        jsr dgps
        plx
        rep #$20
        .a16
        lda f:DG_RC,x
        jsr dgp5
        .a8
        lda #C_CYAN
        bra dgtend
@e:     lda #C_LABEL
dgtend: sta tcol
        lda #0
        sta dgbuf,y
        rts

; A = k: the k-th site with lost STARTs or races as "xx nnnnn M" (nothing when there are fewer); X lost
dgent:  jsr dgfind
        bcc @x
        rep #$20
        .a16
        txa
        lsr a
        sep #$20
        .a8
        jsr dgp2
        lda #' '
        jsr dgpc
        rep #$20
        .a16
        lda f:DG_CNT,x
        jsr dgp5
        .a8
        lda #' '
        jsr dgpc
        rep #$20
        .a16
        lda f:DG_MASK,x
        and #$0003
        phx
        tax
        sep #$20
        .a8
        lda dgml,x
        plx
        jsr dgpc
@x:     rts
dgml:   .byte " ULB"            ; DG_MASK bits: 1 SB_LOCK = 0, 2 SB_LOCK held

.ifdef SAFESTART
; page 3 (SAFESTART): WAIT nnnnn  TO nnnnn / FI nnnnn  T:TIMEOUT P3 / one site with waits or false idles a line
dgtx2:  lda dgln
        bne @l1
        ldx #dgs_wait
        jsr dgps
        rep #$20
        .a16
        lda f:DG_WTOT
        jsr dgp5
        .a8
        ldx #dgs_to
        jsr dgps
        rep #$20
        .a16
        lda f:DG_TTOT
        jsr dgp5
        .a8
        lda #C_AMBER
        jmp dgtend
@l1:    cmp #1
        bne @tab
        ldx #dgs_fi             ; (SAFE2) FI nnnnn  T:TIMEOUT P3
        jsr dgps
        rep #$20
        .a16
        lda f:DG_FTOT
        jsr dgp5
        .a8
        ldx #dgs_p3
        jsr dgps
        lda #C_LABEL
        jmp dgtend
@tab:   lda #3
        sta dgkind
        lda dgln
        sec
        sbc #2
        jsr dgwent
        lda #C_LABEL
        jmp dgtend

; A = k: the k-th site with waits or false idles as "xx W nnnnn F nnnnn T" (T: it had a timeout; nothing when there are
; fewer); X lost
dgwent: jsr dgfind
        bcc @x
        rep #$20
        .a16
        txa
        lsr a
        sep #$20
        .a8
        jsr dgp2
        lda #'W'                ; (dgpc, not dgps: X = the site is kept)
        jsr dgsp
        rep #$20
        .a16
        lda f:DG_WT,x
        jsr dgp5
        .a8
        lda #'F'
        jsr dgsp
        rep #$20
        .a16
        lda f:DG_FI,x
        jsr dgp5
        .a8
        lda #' '
        jsr dgpc
        rep #$20
        .a16
        lda f:DG_TO,x
        sep #$20                ; (Z from the word)
        .a8
        beq :+
        lda #'T'
        bra :++
:       lda #' '
:       jsr dgpc
@x:     rts
; " c " (A8 = c) appended, X kept
dgsp:   pha
        lda #' '
        jsr dgpc
        pla
        jsr dgpc
        lda #' '
        jmp dgpc
.endif

; A = k, dgkind (0: lost STARTs or races, 1: lost STARTs, 2: races, 3: waits, SAFESTART) -> C set, X = 2 * the site of the k-th such site (from site 1
; on); C clear when there are fewer: dgnm = their number
dgfind: sta dgk
        stz dgnm
        ldx #2
@l:     rep #$20
        .a16
        stz dgw
        sep #$20
        .a8
        lda dgkind
.ifdef SAFESTART
        cmp #3
        bne :+
        rep #$20
        .a16
        lda f:DG_WT,x
        ora f:DG_FI,x           ; (SAFE2) or its false idles
        sta dgw
        sep #$20
        .a8
        bra @t
:
.endif
        cmp #2
        beq @r
        rep #$20
        .a16
        lda f:DG_CNT,x
        sta dgw
        sep #$20
        .a8
        lda dgkind
        bne @t
@r:     rep #$20
        .a16
        lda f:DG_RC,x
        ora dgw
        sta dgw
        sep #$20
        .a8
@t:     rep #$20
        .a16
        lda dgw
        sep #$20                ; (Z from the word)
        .a8
        beq @nx
        lda dgnm
        cmp dgk
        beq @fd
        inc dgnm
@nx:    inx
        inx
        cpx #DG_NSITE * 2
        bcc @l
        clc
        rts
@fd:    sec
        rts

; appending to dgbuf at Y (Y runs on; X kept unless noted): dgps the string at X (X lost), dgpc the character A, dgp2 A8 = 0..99,
; dgp5 A16 as five digits, dgp4 A16 as four (9999 and more: 9999), dgph4 A16 as four hex digits; A8 out
dgps:   lda a:0,x
        beq @x
        sta dgbuf,y
        inx
        iny
        bra dgps
@x:     rts
dgpc:   sta dgbuf,y
        iny
        rts
dgp2:   phx
        ldx #0
:       cmp #10
        bcc :+
        sbc #10
        inx
        bra :-
:       pha
        txa
        clc
        adc #'0'
        sta dgbuf,y
        iny
        pla
        clc
        adc #'0'
        sta dgbuf,y
        iny
        plx
        rts
        .a16
dgp5:   sta dgv
        phx
        ldx #0
        bra dgpn
dgp4:   cmp #10000
        bcc :+
        lda #9999
:       sta dgv
        phx
        ldx #2
dgpn:   sep #$20
        .a8
        lda #'0'
        sta dgc
        rep #$20
        .a16
        lda dgv
@s:     cmp dgpw,x
        bcc @o
        sbc dgpw,x
        inc dgc
        bra @s
@o:     sta dgv
        sep #$20
        .a8
        lda dgc
        sta dgbuf,y
        iny
        rep #$20
        .a16
        inx
        inx
        cpx #10
        bne dgpn
        sep #$20
        .a8
        plx
        rts
dgpw:   .word 10000, 1000, 100, 10, 1
        .a16
dgph4:  sta dgv
        sep #$20
        .a8
        lda dgv + 1
        jsr dgph2
        lda dgv
dgph2:  pha
        lsr a
        lsr a
        lsr a
        lsr a
        jsr dgnib
        pla
        and #$0F
dgnib:  cmp #10
        bcc :+
        adc #'A' - '0' - 10 - 1 ; (C set: + 7)
:       adc #'0'
        sta dgbuf,y
        iny
        rts

; text2: text at twice the size (14 pixels a character): tp, tx (16) / ty, tcol
        .a8
        .i16
text2:  ldx tp
@ch:    lda a:0,x
        beq @d
        inx
        stx tp
        jsr glyph2
        rep #$20
        .a16
        lda tx
        clc
        adc #14
        sta tx
        sep #$20
        .a8
        ldx tp
        bra @ch
@d:     rts

; glyph2: A = ASCII at tx / ty in tcol, each set bit 2 x 2 pixels (as glyph)
glyph2: rep #$20
        .a16
        and #$00FF
        sec
        sbc #32
        cmp #59
        bcc :+
        lda #0
:       sta tmpw
        asl a
        asl a
        asl a
        sec
        sbc tmpw
        clc
        adc #opt_font
        tay                     ; Y = the glyph's 7 rows
        lda ty
        and #$00FF
        asl a
        tax
        lda rowt,x
        clc
        adc tx
        tax
        sep #$20
        .a8
        lda #7
        sta gr
@row:   lda a:0,y
        asl a
        asl a
        sta gb
        phx
        lda #6
        sta gc
@bit:   asl gb
        bcc :+
        lda tcol
        sta f:SHADOW,x
        sta f:SHADOW + 1,x
        sta f:SHADOW + OPT_W,x
        sta f:SHADOW + OPT_W + 1,x
:       inx
        inx
        dec gc
        bne @bit
        rep #$20
        .a16
        pla
        clc
        adc #2 * OPT_W
        tax
        sep #$20
        .a8
        iny
        dec gr
        bne @row
        rts

dgs_lost: .byte "LOST ", 0
dgs_race: .byte "  RACE ", 0
dgs_last: .byte "LAST ", 0
dgs_none: .byte "--", 0
dgs_at:   .byte " AT ", 0
dgs_p1:   .byte "  P1", 0
dgs_sp2:  .byte "  ", 0
dgs_cal:  .byte "CALLERS  RACES  P2", 0
dgs_rc:   .byte " RACE ", 0
.ifdef SAFESTART
dgs_wait: .byte "WAIT ", 0
dgs_to:   .byte "  TO ", 0
dgs_p3:   .byte "  T:TIMEOUT P3", 0
dgs_fi:   .byte "FI ", 0
.endif
dgm:    .byte 0                 ; the page shows the table
dgpg:   .byte 0                 ; its page (0 / 1; SAFESTART: 0 / 1 / 2)
dgln:   .byte 0                 ; the next line to draw (DG_NL: all drawn)
dgpic:  .byte 0                 ; the shadow holds the table (the picture must be unpacked again)
dgunp:  .byte 0                 ; the picture is being unpacked (dgunstep)
dux:    .word 0                 ; ... its shadow offset
duy:    .word 0                 ; ... its opt_img offset
dun:    .word 0                 ; ... the bytes left of the run
dgw:    .word 0                 ; ... the run (count, value); scratch
dgb:    .word 0                 ; ... this call's budget
dgy:    .byte 0                 ; the line's top row
dgn:    .byte 0                 ; rows to clear
dgk:    .byte 0                 ; dgfind's k
dgk2:   .byte 0
dgnm:   .byte 0                 ; dgfind's count
dgkind: .byte 0
dgv:    .word 0                 ; dgp5's value
dgc:    .word 0                 ; ... its digit
dgbuf:  .res 32
.endif

; ------------------------------------------------------------------ tables, strings
bitm:   .byte 1, 2, 4, 8, 16, 32, 64
selup:  .byte I_SAVE, I_MUSIC, I_PVOL, I_CVOL, 0, I_COVOX     ; (the SOUND HW line is skipped)
seldn:  .byte I_PVOL, I_CVOL, I_COVOX, I_SAVE, 0, I_MUSIC
ytab:   .byte 42, 58, 74, 90, 112, 134
r0tab:  .byte 38, 54, 70, 86, 108, 130, 150
nrtab:  .byte 15, 15, 15, 15, 15, 15, 22
FOOT_Y0 = 150
FOOT_N  = 22
labels: .word l_music, l_pvol, l_cvol, l_covox, l_hw, l_save
l_music: .byte "MUSIC", 0
l_pvol:  .byte "POKEY VOL", 0
l_cvol:  .byte "COVOX VOL", 0
l_covox: .byte "COVOX", 0
l_hw:    .byte "SOUND HW", 0
l_save:  .byte "SAVE", 0
ch_music: .word w_auto, w_covox, w_stereo, w_mono, w_orig, w_off
ch_covox: .word w_auto, w_d280, w_d600, w_d700, w_off
w_auto:  .byte "AUTO", 0
w_stereo: .byte "STEREO", 0
w_mono:  .byte "MONO", 0
w_covox: .byte "COVOX", 0
w_orig:  .byte "ORIG", 0                ; (six words on the 336 px row: ORIGINAL does not fit)
w_off:   .byte "OFF", 0
w_d280:  .byte "D280", 0
w_d600:  .byte "D600", 0
w_d700:  .byte "D700", 0
s_push:  .byte "PUSH RIGHT TO SAVE", 0
s_nodisk: .byte "NO DISK DRIVE", 0
s_saved: .byte "SAVED TO D"
u_saved: .byte "1:", 0          ; (the unit: unitfix)
s_help:  .byte "STICK: CHOOSE   FIRE: BACK", 0
s_nosave: .byte "NOT SAVED: NO DISK DRIVE", 0
s_saving: .byte "SAVING...", 0
s_notsc: .byte "NO SCORES FILE", 0
s_dskerr: .byte "DISK ERROR", 0
s_wait:  .byte "WRITING THE SCORES FILE  PLEASE WAIT", 0
s_foreign: .byte "NOT SAVED: NO SCORES FILE", 0
s_fail:  .byte "NOT SAVED: CHECK DISK / WRITE PROTECT", 0
s_dnone: .byte "NO DISK DRIVE", 0
s_ddisk: .byte "SCORES FILE ON D"
u_ddisk: .byte "1:", 0          ; (the unit: unitfix)
s_dblank: .byte "NO SCORES FILE", 0           ; (HOF_BLANK: no longer produced)
s_dforn: .byte "NO SCORES FILE", 0
s_derr:  .byte "SCORES FILE DAMAGED", 0
s_ondisk: .byte "SETTINGS ARE IN THE SCORES FILE", 0
s_stock: .byte "STOCK POKEY", 0
s_stock2: .byte "STOCK: 2 POKEYS", 0
s_unk:   .byte "POKEYMAX: UNKNOWN", 0
s_max:   .byte "POKEYMAX: ", 0
s_p2:    .byte "2 POKEYS", 0
s_p1:    .byte "1 POKEY", 0
s_cov:   .byte ", COVOX", 0
s_nocvx: .byte "COVOX: NONE FOUND", 0
s_nop2:  .byte "STEREO: NO 2ND POKEY", 0

; ------------------------------------------------------------------ variables (RAM; zero from the cart)
dbg0:   .byte 0
dbg1:   .byte 0
dbg2:   .byte 0
dbg3:   .byte 0
nstc:   .byte 0
gen:    .byte 0                 ; O4b: the generic path (any phase but the bay idle / the title)
qn:     .byte 0
qt:     .byte 0
svi:    .byte 0                 ; the 4K bank being saved / restored
fk:     .byte 0                 ; the fade-out step
fsm:    .byte 0
sv:     .byte 0
sm:     .byte 0
sc:     .byte 0
pr:     .word 0
rinit:  .byte 0
vbsav:  .byte 0, 0, 0, 0        ; (blank ANTIC step 2) hook0's shadow (VIDEO_CONTROL, XDL_ADR0..2) as the game left it at the open
rt0:    .byte 0                 ; RTCLOK at the open
rt1:    .byte 0
rt2:    .byte 0
fadetab: .repeat FADE_STEPS + 1, k
        .byte 10 * k + k / 5    ; (as hires.s fv_tab: 255 at step 25; here 24 steps)
        .endrepeat
ost:    .byte 0                 ; 0 closed, 1 building (items drawn, picture uploaded), 3 open, 4 leaving (waiting for the release)
sel:    .byte 0                 ; the selected item
dirty:  .byte 0                 ; items to redraw (bit = item)
svst:   .byte 0                 ; SAVE: 0 not yet, 1 no disk drive, 2 saved, 3 saving, 4 no scores file (foreign: never written), 5 disk error
svp:    .byte 0                 ; SAVE pending: the SIO runs once the SAVING... text is on screen (svrun)
isrep:  .byte 0                 ; the action in progress is a stick repeat (SAVE ignores it)
upoff:  .word 0                 ; the build's upload position
dirs:   .byte 0
fire:   .byte 0
optk:   .byte 0
pfire:  .byte 0
popt:   .byte 0
lastdir: .byte 0
rept:   .byte 0
adir:   .byte 0
tmpv:   .byte 0
tmpw:   .word 0
cnt:    .byte 0
it:     .byte 0
it2:    .byte 0
iy:     .byte 0
isel:   .byte 0
rk:     .byte 0
rkn:    .byte 0
r0v:    .byte 0
nrv:    .byte 0
rx:     .word 0
ry:     .byte 0, 0
rw:     .word 0
rh:     .byte 0, 0
rcol:   .byte 0
tp:     .word 0
tx:     .word 0
ty:     .byte 0, 0
tcol:   .byte 0
gr:     .byte 0
gb:     .byte 0
gc:     .byte 0
sl:     .byte 0
chp:    .word 0
chcur:  .byte 0
chav:   .byte $FF               ; the availability mask of the line being drawn (bit n clear: word n dimmed)
wm:     .byte 1                 ; wrapx: the availability mask of the setting being stepped
wn:     .word 0                 ; ... its number of choices (stx: a word)
chn:    .byte 0                 ; the number of choice words of the line being drawn
chgap:  .word 0                 ; the pixels between them
ci:     .byte 0
cx:     .word 0
cw:     .word 0
vv:     .byte 0
ven:    .byte 0, 0
hwi:    .word 0
usrc:   .word 0
ulo:    .word 0
uhi:    .byte 0
ucnt:   .word 0
uoff:   .word 0
un:     .word 0
numbuf: .res 4
hwbuf:  .res 40
rowt:   .res 2 * (OPT_H + 24)

        .include "build/optdat.inc"     ; the palette, the row backdrop table, the font (mkopt.py)
opt_img: .incbin "build/optimg.bin"
