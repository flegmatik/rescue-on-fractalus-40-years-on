; ttl.s - step 5: the title screen redrawn in the VBXE overlay, bank $2A (linear $2A0000).
;
; The game's title / score screen (its text screen, VBI chain $53C5, main loop $5962..$5A07) is covered by an opaque overlay picture: the
; agreed mockup (analysis/cockpit-redesign/mock4_title.py; mkttl.py renders its static part). The game's own 1x text stays on and is
; read: the four values (STARTING LEVEL, RANKING LEVEL, LAST SCORE, HIGH SCORE) are the digit characters the game printed into its
; screen memory ($3694 / $36A8 / $36B7 / $36CB, `$50 + digit`, blank = $00), drawn here in the bold 6x7 face into a shadow copy of the
; picture and uploaded by rows whenever they change.
;
; Hooks into the game (mkpatch.py): the text VBI ($53C5, the first instruction) calls VSTUB at $9B5C, which calls ttl_vbi here once per VBI
; of the text screen; the screen's one exit ($5A07: START / fire, HELP, the attract all end there) calls XSTUB at $9B6D, which asks for the
; exit and waits (main thread, the VBIs keep running) until the picture's VRAM is back. State bytes live in the game's bank 0 (a dead area
; of the old divide, so that the 6502 stubs can read them): TTL_ST $9B59, TTL_REQ $9B5A, TTL_LATCH $9B5B (set by an exit, cleared by
; hires.s fv_main in every VBI of another chain: a new title starts afresh, the last one's tail does not).
;
; VRAM: the picture borrows $70000.. (TTL_NBANK 4K banks: the stored rows then the XDL, mkttl.py), like the options page borrows $70000..$7FFFF
; (the tube image / SB / approach scratch): the borrowed banks are copied to RAM bank $2B first (4K a VBI) and put back at the exit, exact.
; The options page opened from the title saves / restores the whole 64 KB itself (bank $28), picture included; hires.s fvpclose then sets
; state 10 (the page left black palette entries 170..: the title's palette is written afresh and fades in again).
; Palette: overlay palette 3 entries 170.. (TTL_NPAL: 35), the options page's range (170..229).
;
; States (TTL_ST): 0 idle; 1 black screen on (BLK_ROW / BLK_XDL as the page's, uploaded); 4 wait for the game's screen (SDMCTL on = the values are
; printed and the restart's own VRAM work is over); 2 borrowed VRAM saved (bank $2B, 4K a VBI); 3 picture uploaded (the shadow $2A4000.., 4K a VBI);
; 5 values drawn + uploaded, one a VBI; 6 fade in (palette scaled, 26 VBIs); 7 shown (a value that changed is redrawn); 8 exit: black XDL, VRAM
; restored, then idle + latch; 10 after the options page.  H2 (name entry after a game over, see "the name entry" below): 30 typing, 31 the footer
; says SAVING, 32 the SIO (HOF_WRITE), 33 the result shown for ~3 s, then 16 (fade out) -> the title.
; CRED1 (CREDITS=1): the credits page follows the Hall of Fame's dwell with the page's own states 12, 14, 15, 16, 18 (cpg = 1: its picture, XDL and
; palette C); so every input does there what it does on the Hall of Fame (hires.s opens the options page at state 15 and closes it to 18).
;
; Entries (JSL; the VSTUB's native call: A8 X8 on entry is not assumed, everything is set here):
;   $2A0000 ttl_init   once at boot (snd_init): the picture unpacked into the shadow
;   $2A0004 ttl_vbi    every VBI of the game's text screen
        .p816
        .smart -
        .include "build/ttlpg.inc"      ; equates (mkttl.py)
.ifdef CREDITS
        .include "build/ttlcpg.inc"     ; CRED1: the credits page's equates (mkttl.py build_credits)
.endif
        .include "settings.inc"         ; SET_HW_NTSC (the dwell times count VBIs)
        .include "sio.inc"              ; HOF_TAB / HOF_STATE (bank $29: the table the Hall of Fame page draws)
        .include "build/hrsyms.inc"     ; HR_SLVL (hires.s: the start level of the game in progress)
        .include "build/hook0syms.inc"  ; H0_OPG (the options page is open = the game's VBI is held: also the SIO's guard against nested NMIs), H0_VBSV / H0_VBSX

SHADOW    = $2A4000             ; the picture (stored rows, then the XDL) at the same offsets as in VRAM, then the black row / XDL
SHB       = $2A
SHOFF     = $4000               ; the shadow's start inside bank $2A (below it: the module)
SAVEB     = $2B                 ; RAM bank: the borrowed VRAM banks while the title shows
TTL_ST    = $009B59
TTL_REQ   = $009B5A
TTL_LATCH = $009B5B
G_SDMA    = $00022F             ; the game's SDMCTL shadow: 0 = its screen is off
        .include "vbxe.inc"             ; VB_* at VBPAGE (assembled for $D6 and $D7: mkreloc.py)
MCTLSH    = $0005FE
BLK_ROW   = $57A00              ; VRAM: the black row and an XDL showing it (the options page's: free VRAM behind the flight's sky lists)
BLK_XDL   = $57B80
SO_BLK    = (TTL_XDL_OFF + TTL_XDL_LEN + 15) & $FFF0      ; shadow offsets of the black row / its XDL (not part of the borrowed region)
SO_BLKX   = SO_BLK + TTL_W
        .assert SHOFF + SO_BLKX + 12 <= BUFOFF, error, "the band scratch overlaps the title shadow"
HOFB      = $2C0000             ; the Hall of Fame picture (mkttl.py ttlh.bin: RLE of the stored rows + XDL, then the clean footer band)
.ifdef CREDITS
; CRED1: the credits page's picture (mkttl.py ttlc.bin: RLE of the stored rows + XDL) is HOFB + CRB_OFF ($2C4000, mkcar.py with CREDITS=1): st12
; unpacks it with the Hall of Fame's own loop, the source offset rsrc starting at CRB_OFF. It goes into the same borrowed VRAM ($70000..) as the
; title / Hall of Fame pictures, which bank $2B has saved (TTL_NBANK banks).
        .assert CRD_NBANK <= TTL_NBANK, error, "the credits picture is larger than the borrowed (saved) VRAM region"
        .assert CRD_USIZE <= CRD_NBANK * 4096, error, "CRD_NBANK"
        .assert CRB_OFF + CRB_LEN <= $10000, error, "the credits picture runs out of bank $2C"
        .assert HOFB_FOOT2 + 7 * TTL_W <= CRB_OFF, error, "ttlh.bin runs into the credits picture"
.endif
BUFOFF    = $D800               ; the band scratch (7 rows, to $E12F) in bank $2A, behind the title's shadow (which ends below $D6C0: two credits lines)
BANDBUF   = $2A0000 + BUFOFF
FADE_STEPS = 24
BLINK_T   = 16                  ; H2: the cursor blinks every 16 VBIs
HOLD_PAL  = 150                 ; H2: the result stays 3 s (PAL / NTSC VBIs)
HOLD_NTSC = 180
DW_PAL    = 500                 ; the title's / Hall of Fame's dwell: 10 s of VBIs (PAL 50 Hz, NTSC 60 Hz)
DW_NTSC   = 600
G_E2      = $0000E2             ; the game's idle timer / the "tune over" marker $91: forced at the end of the rotation (state 20)
G_91      = $000091
G_060B   = $00060B             ; the game's "a game has been started" flag: 0 = a cold start (the bay first, no title)
G_E5     = $0000E5             ; the game-over tune (the dirge): non-zero from the ship's destruction ($4F86) until the tune ends ($6E7E); the title loop waits for it
G_04     = $000004             ; the demo droid flag
G_6D     = $00006D             ; the current level (binary); at a game over: the level the ship was lost on
G_LASTSC = $0036B7             ; the title's LAST SCORE text: 8 characters, $50 + digit, $00 = a suppressed leading zero
HOLD     = $009AFF             ; mkpatch.py HOLDSTUB: the title loop's wait for the dirge (`lda $E5` at $5966) also waits while this byte is non-zero
IRQST    = $D20E
IRQEN    = $D20E
KBCODE   = $D209
VCOUNT   = $D40B
K_RETURN = $0C
K_BACK   = $34
IN_CONSOL = $00D01F
IN_TRIG0  = $00D010
IN_PORTA  = $00D300
IN_SKSTAT = $00D20F
BLK_WAIT  = 60                  ; VBIs to wait for the blitter, then go on
SCR_WAIT  = 200                 ; VBIs to wait for the game's screen (as hires.s fv_main)

        .segment "TTL"
        jml $2A0000 + ttl_init  ; $2A0000
        jml $2A0000 + ttl_vbi_e ; $2A0004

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
        plb                     ; DBR = $2A: the variables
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

; POKEY (and the PokeyMAX's page) is accessed with DBR = 0 and 16-bit absolute addressing, as snd.s / music.s / sio.s do (long addressing of bank-0 I/O may
; decode differently on the Antonia)
.macro LDIO addr
        phb
        pea 0
        plb
        plb
        lda a:addr
        plb
.endmacro
.macro STIO addr
        phb
        pea 0
        plb
        plb
        sta a:addr
        plb
.endmacro

; PUTS x: the string in sbuf at pixel x of the band, colour tc
.macro PUTS xp
        rep #$20
        .a16
        lda #xp
        sta tx
        sep #$20
        .a8
        ldx #sbuf
        jsr drawstr
.endmacro

; ================================================================== boot
        .a8
        .i16
ttl_init:
        ENTER
        ldx #0                  ; the stored rows: (count, value) pairs until TTL_SIZE bytes are out
        ldy #0
@run:   lda a:ttl_img,y
        iny
        sta cnt
        lda a:ttl_img,y
        iny
@fill:  sta f:SHADOW,x
        inx
        dec cnt
        bne @fill
        cpx #TTL_SIZE
        bcc @run
        ldx #0                  ; the XDL behind them (TTL_XDL_OFF, the same offset in VRAM)
@x:     lda a:ttl_xdl,x
        sta f:SHADOW + TTL_XDL_OFF,x
        inx
        cpx #TTL_XDL_LEN
        bne @x
        ldx #0                  ; the black row (the picture's first row: the backdrop's black) and its XDL
        lda #TTL_PAL0
@b:     sta f:SHADOW + SO_BLK,x
        inx
        cpx #TTL_W
        bne @b
        ldx #0
@bx:    lda a:blk_xdl,x
        sta f:SHADOW + SO_BLKX,x
        inx
        cpx #BLK_XDL_LEN
        bne @bx
        LEAVE
        rtl

; the black screen's XDL: all TTL_LINES lines the black row, END
blk_xdl:
.ifdef SHIFT8
        .byte $34, $00, 7       ; (SHIFT8, analysis/ntsc/SHIFT8-notes.md) OVOFF | MAPOFF | RPTL: lines 8..15 off, as every XDL
.endif
        .byte $62, $08, TTL_LINES - 1, <BLK_ROW, >BLK_ROW, ^BLK_ROW, 0, 0, $02 | 3 << 4, $FF
        .byte $14, $80
BLK_XDL_LEN = * - blk_xdl

; ================================================================== the VBI of the game's text screen
        .a8
        .i16
ttl_vbi_e:
        ENTER
        lda f:TTL_REQ
        beq @n
        jsr request
@n:     lda f:TTL_ST
        bne @s
        lda f:TTL_LATCH         ; idle: a new title starts (an exit's latch holds it until the next phase's VBI clears it)
        beq :+
        jmp @out
:
        lda #1
        sta f:TTL_ST
        stz wt
        jsr go_probe            ; H2: is this title the end of a real player's game?
@s:     lda #1
        sta f:H0_VBSV           ; the overlay is the game's hook0 vcset(0) off every VBI of this chain: on again (blank ANTIC step 2:
                                ; both into hook0's shadow, this one last: the next VBI's commit writes only the 1)
        lda f:TTL_ST
        cmp #20
        beq :+
        lda #0                  ; the game's own idle exit ($59E9: E2 >= $80 and $91 = $C0, which the original tune sets every round) must not fire:
        sta f:G_E2              ; the attract hands the title an E2 of $80; only the rotation's end (state 20) forces the exit
        lda f:TTL_ST
:       cmp #6
        beq @title
        cmp #7
        beq @title
        cmp #11
        beq @title
        cmp #30
        bcc :+
        cmp #34
        bcc @hof
:       cmp #14
        beq @hof
        cmp #15
        beq @hof
        cmp #16
        beq @hof
        jsr xdl_blk
        bra @d
@hof:   jsr xdl_hof
        bra @d
@title: jsr xdl_title
@d:     lda f:TTL_ST
        cmp #1
        bne :+
        jmp @s1
:
        cmp #2
        bne :+
        jmp @s2
:
        cmp #3
        bne :+
        jmp @s3
:
        cmp #4
        bne :+
        jmp @s4
:
        cmp #5
        bne :+
        jmp @s5
:
        cmp #6
        bne :+
        jmp @s6
:
        cmp #7
        bne :+
        jmp @s7
:
        cmp #8
        bne :+
        jmp @s8
:
        cmp #10
        bne :+
        jmp @s10
:
        cmp #11
        bne :+
        jmp @s11
:       cmp #12
        bne :+
        jmp @s12
:       cmp #13
        bne :+
        jmp @s13
:       cmp #14
        bne :+
        jmp @s14
:       cmp #15
        bne :+
        jmp @s15
:       cmp #16
        bne :+
        jmp @s16
:       cmp #18
        bne :+
        jmp @s18
:       cmp #20
        bne :+
        jmp @s20
:       cmp #30
        bne :+
        jmp @s30
:       cmp #31
        bne :+
        jmp @s31
:       cmp #32
        bne :+
        jmp @s32
:       cmp #33
        bne :+
        jmp @s33
:       lda #0                  ; (unknown: idle)
        sta f:TTL_ST
        bra @out
@s1:    jsr st1
        bra @out
@s2:    jsr st2
        bra @out
@s3:    jsr st3
        bra @out
@s4:    jsr st4
        bra @out
@s5:    jsr st5
        bra @out
@s6:    jsr st6
        bra @out
@s7:    jsr st7
        bra @out
@s8:    jsr st8
        bra @out
@s10:   jsr st10
        bra @out
@s11:   jsr st11
        bra @out
@s12:   jsr st12
        bra @out
@s13:   jsr st13
        bra @out
@s14:   jsr st14
        bra @out
@s15:   jsr st15
        bra @out
@s16:   jsr st16
        bra @out
@s18:   jsr st18
        bra @out
@s20:   jsr st20
        bra @out
@s30:   jsr st30
        bra @out
@s31:   jsr st31
        bra @out
@s32:   jsr st32
        bra @out
@s33:   jsr st33
@out:   LEAVE
        rtl

; the exit was asked for (XSTUB): nothing changed yet (states 1, 2: only the black screen) = done; else restore the borrowed VRAM
        .a8
        .i16
request:
        lda #0
        sta f:HOLD              ; (H2: an exit asked for means the title loop is running: never hold it)
        lda f:TTL_ST
        cmp #8
        beq @r
        cmp #4
        beq @plain              ; (waiting for the screen: nothing borrowed yet)
        cmp #3
        bcc @plain
        lda #8
        sta f:TTL_ST
        stz svi
        stz wt
@r:     rts
@plain: lda #1
        sta f:TTL_LATCH
        lda #0
        sta f:TTL_ST
        sta f:TTL_REQ
        rts

; Blank ANTIC step 2 (2026-11-23): the pictures' XDLs go into hook0's shadow only (H0_VBSX: committed at the next VBI's start, the
; black screen one VBI longer). The black XDL is still written to XDL_ADR at once as well (and into the shadow, so the commit keeps
; it): the exit's request switches to it and st8 restores the borrowed VRAM (the picture and its XDL) from that same VBI on; a
; black XDL that showed one VBI later would show that frame's half-restored picture.
        .a8
        .i16
xdl_blk:
        lda #<BLK_XDL
        sta f:VB_XDL
        sta f:H0_VBSX
        lda #>BLK_XDL
        sta f:VB_XDL+1
        sta f:H0_VBSX+1
        lda #^BLK_XDL
        sta f:VB_XDL+2
        sta f:H0_VBSX+2
        XDLCHK                  ; (debug build: a late write is counted, vbxe.inc)
        rts
xdl_hof:
.ifdef CREDITS
        lda cpg                 ; CRED1: the credits page's XDL in the same states
        bne xdl_crd
.endif
        lda #<(TTL_VRAM + HOF_XDL_OFF)
        sta f:H0_VBSX
        lda #>(TTL_VRAM + HOF_XDL_OFF)
        sta f:H0_VBSX+1
        lda #^(TTL_VRAM + HOF_XDL_OFF)
        sta f:H0_VBSX+2
        rts
.ifdef CREDITS
xdl_crd:
        lda #<(TTL_VRAM + CRD_XDL_OFF)
        sta f:H0_VBSX
        lda #>(TTL_VRAM + CRD_XDL_OFF)
        sta f:H0_VBSX+1
        lda #^(TTL_VRAM + CRD_XDL_OFF)
        sta f:H0_VBSX+2
        rts
.endif
xdl_title:
        lda #<(TTL_VRAM + TTL_XDL_OFF)
        sta f:H0_VBSX
        lda #>(TTL_VRAM + TTL_XDL_OFF)
        sta f:H0_VBSX+1
        lda #^(TTL_VRAM + TTL_XDL_OFF)
        sta f:H0_VBSX+2
        rts

; the blitter must be idle before the window writes (the bay's last job); C set = not now (at most BLK_WAIT VBIs, then go on)
        .a8
        .i16
bwait:  lda f:VB_BLIT
        beq @ok
        lda wt
        cmp #BLK_WAIT
        bcs @ok
        inc wt
        sec
        rts
@ok:    stz wt
        clc
        rts

; ---- 1: the black screen: palette 3 entry TTL_PAL0 black, the black row and its XDL into free VRAM, then it shows
        .a8
        .i16
st1:    jsr bwait
        bcs @x
        lda #3
        sta f:VB_PSEL
        lda #TTL_PAL0
        sta f:VB_CSEL
        lda #0
        sta f:VB_CR
        sta f:VB_CG
        sta f:VB_CB
        lda #0
        sta f:VB_PSEL
        rep #$20
        .a16
        lda #SO_BLK
        sta usrc
        lda #BLK_ROW & $FFFF
        sta ulo
        lda #TTL_W
        sta ucnt
        sep #$20
        .a8
        lda #^BLK_ROW
        sta uhi
        jsr upl
        rep #$20
        .a16
        lda #SO_BLKX
        sta usrc
        lda #BLK_XDL & $FFFF
        sta ulo
        lda #BLK_XDL_LEN
        sta ucnt
        sep #$20
        .a8
        lda #^BLK_XDL
        sta uhi
        jsr upl
        stz wt2
        stz idlex
        jsr selpal_a
        lda #4
        sta f:TTL_ST
@x:     rts

; ---- 2: VRAM $70000.. to RAM bank SAVEB, one 4K bank a VBI
        .a8
        .i16
st2:    jsr bwait
        bcc :+
        rts
:
        lda f:MCTLSH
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
        cmp #TTL_NBANK
        bcs @d
        rts
@d:     lda entg                ; saved: H2 decides first (a qualifying score: the Hall of Fame with the new row, no title picture yet)
        beq @t
        jsr go_decide
        bcs @x                  ; (set up: state 12)
@t:     rep #$20                ; the title's picture is uploaded next
        .a16
        stz upoff
        sep #$20
        .a8
        lda #3
        sta f:TTL_ST
@x:     rts

; ---- 3: the picture (stored rows + XDL) from the shadow to VRAM, a 4K bank a VBI
        .a8
        .i16
st3:    jsr bwait
        bcs @x
        rep #$20
        .a16
        lda upoff
        cmp #TTL_XDL_OFF + TTL_XDL_LEN
        bcs @fin
        sta usrc
        sta ulo
        lda #TTL_XDL_OFF + TTL_XDL_LEN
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
        lda #^TTL_VRAM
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
        ldx #0                  ; no value drawn yet: every group differs
        lda #$FF
@l:     sta a:lastscr,x
        inx
        cpx #20
        bne @l
        stz grp
        stz wt
        lda #5
        sta f:TTL_ST
@x:     rts

; ---- 4: wait until the game's screen is on (its SDMCTL: the values are printed, its restart work in VRAM is done: the main thread
; of the restart runs hires.s code that writes TB_BUF while the first VBIs run), at most SCR_WAIT VBIs; then the borrowed VRAM is saved
        .a8
        .i16
st4:    lda f:G_SDMA
        bne @go
        inc wt2
        lda wt2
        cmp #SCR_WAIT
        bcc @x
@go:    stz svi
        stz wt
        lda #2
        sta f:TTL_ST
@x:     rts

; ---- 5: the four values, one a VBI, then the fade-in
        .a8
        .i16
st5:    jsr bwait
        bcs @x
        lda grp
        jsr setgrp
        jsr chkgrp
        jsr drawgrp             ; (drawn and uploaded even when the group is unchanged from $FF: it always differs)
        inc grp
        lda grp
        cmp #4
        bcc @x
        jsr palblack            ; the palette black before the title's XDL shows
        stz fk
        lda #6
        sta f:TTL_ST
@x:     rts

; ---- 6: fade in: the palette scaled by fadetab[fk], 24 steps, then full
        .a8
        .i16
st6:    lda fk
        cmp #FADE_STEPS + 1
        bcc @s
        lda #255
        bra @w
@s:     LDX8 fk
        lda a:fadetab,x
@w:     sta fsm
        jsr palwrite
        lda fk
        cmp #FADE_STEPS + 1
        bcs @d
        inc fk
        rts
@d:     stz tmr                 ; shown: the dwell counts from here
        stz tmr+1
        lda #7
        sta f:TTL_ST
        rts

; ---- 7: shown: a value that changed (the stick moved the level, a score) is redrawn, one a VBI
        .a8
        .i16
st7:    jsr inp_any             ; the title's dwell (10 s): any input restarts it; then the Hall of Fame
        bcc @t
        stz tmr
        stz tmr+1
        bra @c
@t:     jsr tick_dwell
        bcc @c
        lda #FADE_STEPS
        sta fk
        lda #11
        sta f:TTL_ST
        rts
@c:     jsr bwait
        bcs @x
        stz grp
@g:     lda grp
        jsr setgrp
        jsr chkgrp
        bcs @draw
        inc grp
        lda grp
        cmp #4
        bcc @g
@x:     rts
@draw:  jmp drawgrp

; ---- 8: the exit: the black XDL is on (set at the top); the borrowed VRAM banks back from SAVEB, 4K a VBI, then idle with the latch
        .a8
        .i16
st8:    jsr bwait
        bcs @x
        lda f:MCTLSH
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
        cmp #TTL_NBANK
        bcc @x
        lda idlex               ; done: the latch holds this instance's tail off, the main thread (XSTUB) goes on;
        beq :+                  ; LATCH = 2: the rotation's own exit: XSTUB restarts the game as a cold start ($060B = 0: the bay, not the launch
        lda #0                  ; the game's title exit would lead to) with the tune running on
        sta f:G_060B
        lda #2
        bra :++
:       lda #1
:       sta f:TTL_LATCH
        stz idlex
        lda #0
        sta f:TTL_REQ
        sta f:TTL_ST
@x:     rts

; ---- 10: back from the options page (hires.s fvpclose): VRAM is the picture again (restored by the page), the palette entries 170.. are black:
; written black again (all of ours), then the fade-in
        .a8
        .i16
st10:   jsr selpal_a
        jsr palblack
        stz fk
        lda #6
        sta f:TTL_ST
        rts

; ================================================================== groups
; the game's screen digits: group = (screen address, bytes, offset in lastscr, band's shadow offset, band row table base)
; setgrp: A = group
        .a8
        .i16
setgrp: sta grp
        asl a
        sta grp2
        rts

; chkgrp: the group's screen bytes against lastscr; C set = changed (lastscr updated)
        .a8
        .i16
chkgrp: LDX8 grp2
        rep #$20
        .a16
        lda a:g_scr,x
        sta sa
        lda a:g_off,x
        sta bo
        lda a:g_last,x
        sta gl
        lda a:g_n,x
        sta gn
        sep #$20
        .a8
        ldx sa
        ldy gl
        stz chg
        lda gn
        sta cnt
@c:     lda f:$000000,x
        cmp a:lastscr,y
        beq :+
        sta a:lastscr,y
        inc chg
:       inx
        iny
        dec cnt
        bne @c
        lda chg
        beq @same
        sec
        rts
@same:  clc
        rts

; drawgrp: the group's digits (lastscr) into the band, right aligned at TTL_VX, bold 6x7 at pitch 7; the band's rows uploaded
        .a8
        .i16
drawgrp:
        ldy gl                  ; the digits: bytes $50..$59 (colour 1 + digit); blank = $00
        ldx #0
        lda gn
        sta cnt
@d:     lda a:lastscr,y
        sec
        sbc #$50
        cmp #10
        bcs @sk
        sta a:dgs,x
        inx
@sk:    iny
        dec cnt
        bne @d
        txa
        sta nd
        ; erase: the band's 7 rows from TTL_ERASE_X0, TTL_ERASE_W wide, in the rows' backdrop index
        LDX8 grp
        lda a:g_bgi,x
        sta bgi
        rep #$20
        .a16
        lda bo
        clc
        adc #TTL_ERASE_X0
        sta pp
        sep #$20
        .a8
        stz rj
@er:    lda bgi
        clc
        adc rj
        sta tmpv
        LDX8 tmpv
        lda a:ttl_bandbg,x
        sta col
        ldx pp
        ldy #TTL_ERASE_W
@f:     sta f:SHADOW,x
        inx
        dey
        bne @f
        rep #$20
        .a16
        lda pp
        clc
        adc #TTL_W
        sta pp
        sep #$20
        .a8
        inc rj
        lda rj
        cmp #TTL_BANDH
        bcc @er
        ; the digits: x start = TTL_VX + 1 - 7 nd
        rep #$20
        .a16
        lda nd
        and #$00FF
        sta tmpw
        asl a
        asl a
        asl a
        sec
        sbc tmpw                ; 7 nd
        sta tmpw
        lda #TTL_VX + 1
        sec
        sbc tmpw
        clc
        adc bo
        sta pp                  ; the first digit's top left pixel (shadow offset)
        sep #$20
        .a8
        stz dk
@dg:    lda dk
        cmp nd
        bcs @up
        LDX8 dk
        lda a:dgs,x
        jsr glyph
        rep #$20
        .a16
        lda pp
        clc
        adc #7
        sta pp
        sep #$20
        .a8
        inc dk
        bra @dg
@up:    rep #$20                ; the band's rows to VRAM
        .a16
        lda bo
        sta usrc
        sta ulo
        lda #TTL_BANDH * TTL_W
        sta ucnt
        sep #$20
        .a8
        lda #^TTL_VRAM
        sta uhi
        jmp upl

; glyph: A = digit 0..9 at the shadow offset pp, colour C_VALUE (the set bits only)
        .a8
        .i16
glyph:  rep #$20
        .a16
        and #$00FF
        sta tmpw
        asl a
        asl a
        asl a
        sec
        sbc tmpw                ; digit * 7
        clc
        adc #ttl_font
        tay                     ; Y = the glyph's 7 rows
        ldx pp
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
        lda #C_VALUE
        sta f:SHADOW,x
:       inx
        dec gc
        bne @bit
        rep #$20
        .a16
        pla                     ; (the row's start, pushed as a word)
        clc
        adc #TTL_W
        tax
        sep #$20
        .a8
        iny
        dec gr
        bne @row
        rts

; ================================================================== palette
; palblack: the title's palette entries all black
        .a8
        .i16
palblack:
        lda #0
        sta fsm
; palwrite: palette 3 entries TTL_PAL0.. = ttl_pal scaled by fsm (0..255: (v * (fsm + 1)) >> 8)
palwrite:
        lda #3
        sta f:VB_PSEL
        lda #TTL_PAL0
        sta f:VB_CSEL
        ldx pst
@pl:    lda a:0,x
        phx
        jsr scal
        plx
        sta f:VB_CR
        lda a:1,x
        phx
        jsr scal
        plx
        sta f:VB_CG
        lda a:2,x
        phx
        jsr scal
        plx
        sta f:VB_CB
        inx
        inx
        inx
        cpx pen
        bne @pl
        lda #0
        sta f:VB_PSEL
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

; ================================================================== shadow -> VRAM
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
        rep #$20
        .a16
        lda usrc                ; (the shadow starts at SHOFF in the bank)
        clc
        adc #SHOFF
        sta usrc
        sep #$20
        .a8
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
        .byte $54, $00, SHB     ; mvn: dest bank 0 (the window), source bank SHB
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

; ================================================================== the Hall of Fame (H1): a third picture of the same module
; The title's dwell is over: the title fades out (11), the Hall of Fame picture (bank $2C, RLE) is unpacked straight into the same VRAM region
; (12, a 4K bank a VBI; the borrowed banks are saved in bank $2B already), the table is drawn band by band (13: 10 rows + the footer, each into the
; scratch BANDBUF and uploaded), the picture fades in (14) and shows (15, dwell 10 s). Then it fades out (16): to the title (stick / SELECT: the
; value changed under the title) or, at the end of the dwell, out of the module (20: the game's own idle exit is forced, the bay follows).

; the palette in use: ttl_pal (the title's) / hof_pal (the page's), both written to overlay palette 3 entries TTL_PAL0..
        .a8
        .i16
selpal_a:
        rep #$20
        .a16
        lda #ttl_pal
        sta pst
        lda #ttl_pal + 3 * TTL_NPAL
        sta pen
        sep #$20
        .a8
        rts
selpal_b:
        rep #$20
        .a16
        lda #hof_pal
        sta pst
        lda #hof_pal + 3 * HOF_NPAL
        sta pen
        sep #$20
        .a8
        rts
.ifdef CREDITS
selpal_c:                               ; CRED1: the credits page's palette C
        rep #$20
        .a16
        lda #crd_pal
        sta pst
        lda #crd_pal + 3 * CRD_NPAL
        sta pen
        sep #$20
        .a8
        rts
.endif

; C set: some input is active (stick, trigger, the console keys, a key down); the idle timers restart on it
        .a8
        .i16
inp_any:
        lda f:IN_CONSOL
        and #7
        cmp #7
        bne @y
        lda f:IN_TRIG0
        beq @y
        lda f:IN_SKSTAT
        and #4
        beq @y
        lda f:IN_PORTA
        and #$0F
        cmp #$0F
        bne @y
        clc
        rts
@y:     sec
        rts

; C set: the stick moved or SELECT is held (the Hall of Fame goes back to the title)
inp_stick:
        lda f:IN_CONSOL
        and #2
        beq @y
        lda f:IN_PORTA
        and #$0F
        cmp #$0F
        bne @y
        clc
        rts
@y:     sec
        rts

; tmr + 1; C set when it has reached the dwell (10 s)
tick_dwell:
        rep #$20
        .a16
        inc tmr
        lda f:SET_HW_NTSC
        and #$00FF
        bne @n
        lda tmr
        cmp #DW_PAL
        bra @e
@n:     lda tmr
        cmp #DW_NTSC
@e:     sep #$20
        .a8
        rts

; ---- 11: the title fades out (palette A), then the Hall of Fame picture is unpacked
        .a8
        .i16
st11:   LDX8 fk
        lda a:fadetab,x
        sta fsm
        jsr palwrite
        lda fk
        beq @d
        dec fk
        rts
@d:     stz svi                 ; (palette A is black now)
        stz rn
        rep #$20
        .a16
        stz rsrc
        sep #$20
        .a8
        lda #12
        sta f:TTL_ST
        rts

; ---- 12: the Hall of Fame picture's RLE (count, value pairs) from bank $2C into VRAM $70000.., one 4K bank a VBI (the black XDL shows)
        .a8
        .i16
st12:   jsr bwait
        bcc :+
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
        sta tmpw                ; svi * $1000
.ifdef CREDITS
        lda cpg                 ; (CRED1: the credits picture's size; cpg is a byte, the high byte of the word read is masked)
        and #$00FF
        beq :+
        lda #CRD_USIZE
        bra :++
:       lda #HOF_USIZE
:
.else
        lda #HOF_USIZE
.endif
        sec
        sbc tmpw
        cmp #4096
        bcc :+
        lda #4096
:       sta ulim
        sep #$20
        .a8
        ldx #0
@l:     lda rn
        bne @p
        phx
        ldx rsrc
        lda f:HOFB,x
        sta rn
        inx
        lda f:HOFB,x
        sta rv
        inx
        stx rsrc
        plx
@p:     lda rv
        sta f:$007000,x
        dec rn
        inx
        cpx ulim
        bcc @l
        pla
        sta f:VB_MBANK
        pla
        sta f:MCTLSH
        sta f:VB_MCTL
        inc svi
.ifdef CREDITS
        lda cpg                 ; CRED1: the credits page has no bands: straight to its fade-in (14, palette C)
        beq @hb
        lda svi
        cmp #CRD_NBANK
        bcc @x
        jsr selpal_c
        stz fk
        lda #14
        sta f:TTL_ST
        rts
@hb:
.endif
        lda svi
        cmp #HOF_NBANK
        bcc @x
        stz hk
        lda #13
        sta f:TTL_ST
@x:     rts

; ---- 13: the table: one band a VBI (rows 0..9, then the footer = band 10), then the fade-in
        .a8
        .i16
st13:   jsr bwait
        bcs @x
        lda hk
        jsr drawband
        inc hk
        lda hk
        cmp #11
        bcc @x
        jsr selpal_b
        stz fk
        lda #14
        sta f:TTL_ST
@x:     rts

; ---- 14: the Hall of Fame fades in (palette B)
        .a8
        .i16
st14:   lda fk
        cmp #FADE_STEPS + 1
        bcc @s
        lda #255
        bra @w
@s:     LDX8 fk
        lda a:fadetab,x
@w:     sta fsm
        jsr palwrite
        lda fk
        cmp #FADE_STEPS + 1
        bcs @d
        inc fk
        rts
@d:     stz tmr
        stz tmr+1
        lda edit                ; H2: the name entry instead of the dwell
        beq :+
        stz kcnt
        lda #30
        sta f:TTL_ST
        rts
:       lda #15
        sta f:TTL_ST
        rts

; ---- 15: shown: input restarts the dwell; the stick / SELECT go back to the title, the end of the dwell leaves
        .a8
        .i16
st15:   jsr inp_stick
        bcc @n
        stz fo_exit
        bra @go
@n:     jsr inp_any
        bcc @t
        stz tmr
        stz tmr+1
        rts
@t:     jsr tick_dwell
        bcc @x
        lda #1
        sta fo_exit
@go:    lda #FADE_STEPS
        sta fk
        lda #16
        sta f:TTL_ST
@x:     rts

; ---- 16: the Hall of Fame fades out; then the title is built again (3: its picture from the shadow, 5: the values, 6: fade-in) or the exit is forced (20)
        .a8
        .i16
st16:   LDX8 fk
        lda a:fadetab,x
        sta fsm
        jsr palwrite
        lda fk
        beq @d
        dec fk
        rts
@d:     jsr selpal_a
        lda fo_exit
        bne @ex
.ifdef CREDITS
        stz cpg                 ; (CRED1: back to the title from either page)
.endif
        rep #$20
        .a16
        stz upoff
        sep #$20
        .a8
        stz wt
        lda #3
        sta f:TTL_ST
        rts
@ex:
.ifdef CREDITS
        lda cpg                 ; CRED1: the Hall of Fame's dwell is over: the credits page next (12: its picture from $2C4000, 14 fade in,
        bne @end                ; 15 shown); the credits page's dwell is over: the rotation's end (20) as before
        lda #1
        sta cpg
        stz svi
        stz rn
        rep #$20
        .a16
        lda #CRB_OFF
        sta rsrc
        sep #$20
        .a8
        lda #12
        sta f:TTL_ST
        rts
@end:
.endif
        lda #20
        sta f:TTL_ST
        rts

; ---- 18: back from the options page opened over the Hall of Fame: its palette entries are black: fade in again
        .a8
        .i16
st18:
.ifdef CREDITS
        lda cpg                 ; (CRED1: or over the credits page: palette C)
        beq :+
        jsr selpal_c
        bra :++
:       jsr selpal_b
:
.else
        jsr selpal_b
.endif
        jsr palblack
        stz fk
        lda #14
        sta f:TTL_ST
        rts

; ---- 20: the end of the rotation: the black screen stays, the game's own idle exit of its title loop ($59E9: E2 >= $80, $91 = $C0) is forced every
; VBI; the main thread then calls XSTUB, which asks for the exit (state 8: VRAM back) and, LATCH = 2, leaves the game's tune running
        .a8
        .i16
st20:   jsr inp_any             ; (a press during the exit is not an idle exit: START / fire stop the tune as usual)
        bcs @in
        lda #1
        sta idlex
        bra @f
@in:    stz idlex
@f:
        lda #$80
        sta f:G_E2
        lda #$C0
        sta f:G_91
        rts

; ================================================================== H2: the name entry after a game over
; Game over = the ship was lost ($4F86: E5 = 5, then the restart $3D21 -> the title): at the title's first VBI the game-over tune flag E5 is non-zero and the demo
; flag $04 is clear (a BREAK / RESET, the demo droid's end and an attract that times out never have E5 set). go_probe notes it, takes the levels (hires.s keeps the
; start level, $0626, which the game zeroes at its game over; $6D = the level the ship was lost on) and sets HOLD ($9AFF, mkpatch.py HOLDSTUB: the title loop's wait for the tune also waits for it), so that the
; title loop (START / stick / OPTION) does not run while the entry is open.  When the title's screen is printed (state 4 passed) and the borrowed VRAM saved,
; go_decide reads the final score from the LAST SCORE text ($36B7: the game zeroes $0600.. right after printing it, a game over leaves $6C = 0) and asks sio.s
; (HOF_RANK).  Qualifying: HOF_INSERT, then 12 / 13 / 14 as the Hall of Fame page (the new row green, a blinking "_" after the name typed so far), 30 typing,
; 31 / 32 the footer says SAVING and HOF_WRITE runs (the game's VBI is held and nested NMIs return at once: H0_OPG + snd.s busy, as the options page's SAVE),
; 33 the result (SAVED TO Dn: / NO DISK DRIVE / NO SCORES FILE / DISK ERROR) for ~3 s, then 16: fade out to the title (LAST SCORE shown) and the rotation goes on.
; Not qualifying: HOLD is cleared and the title comes up as before.
; Keys: the game's keyboard IRQ ($4616) leaves the key code in X for the VBI's `cli / sei` poll ($5391); here the pending keyboard / BREAK IRQ is taken in the
; first instruction of the VBI (ttl_vbi runs before the poll) and acknowledged as the game's handler does (IRQEN = 0, then $C0), so neither the game's poll (HELP,
; BREAK, the hidden credits keys) nor anything else ever sees it while the entry is open (states 30 - 33).
        .a8
        .i16
go_probe:
.ifdef CREDITS
        stz cpg                 ; (CRED1: a new title starts on the title page)
.endif
        lda #0
        sta f:HOLD
        sta entg
        sta edit
        sta fmode
        lda #$FF
        sta hl
        lda f:G_E5
        beq @x
        lda f:G_04
        bne @x
        lda #1
        sta entg
        sta f:HOLD
        lda f:G_6D
        sta glv_r
        lda f:HR_SLVL
        sta glv_s
@x:     rts

; the borrowed VRAM is saved: C set = the Hall of Fame with a new row is set up (state 12), clear = no entry (HOLD cleared)
go_decide:
        ldx #0
@d:     lda f:G_LASTSC,x        ; the 8 score characters ($50 + digit; a suppressed zero = 0)
        sec
        sbc #$50
        cmp #10
        bcc :+
        lda #0
:       sta a:dgs,x
        inx
        cpx #8
        bne @d
        lda a:dgs               ; >= 1,000,000: the table has 6 digits, clamp to 999999
        ora a:dgs+1
        beq @pk
        lda #$99
        sta f:HOF_NEW+8
        sta f:HOF_NEW+9
        sta f:HOF_NEW+10
        bra @nm
@pk:    lda a:dgs+2
        asl a
        asl a
        asl a
        asl a
        ora a:dgs+3
        sta f:HOF_NEW+8
        lda a:dgs+4
        asl a
        asl a
        asl a
        asl a
        ora a:dgs+5
        sta f:HOF_NEW+9
        lda a:dgs+6
        asl a
        asl a
        asl a
        asl a
        ora a:dgs+7
        sta f:HOF_NEW+10
@nm:    ldx #0
        lda #' '
:       sta f:HOF_NEW,x
        inx
        cpx #8
        bne :-
        lda glv_s
        sta f:HOF_NEW+11
        lda glv_r
        sta f:HOF_NEW+12
        lda #2                  ; flags: a local score
        sta f:HOF_NEW+13
        lda #0
        sta f:HOF_NEW+14
        sta f:HOF_NEW+15
        jsl HOF_RANK
        cmp #$FF
        bne @q
        lda #0
        sta f:HOLD
        sta entg
        clc
        rts
@q:     sta hl
        jsl HOF_INSERT          ; (A = the row)
        lda #1
        sta edit
        sta fmode
        sta blink
        stz nlen
        stz kcnt
        stz svi
        stz rn
        rep #$20
        .a16
        stz rsrc
        sep #$20
        .a8
        lda #12                 ; the Hall of Fame page: 12 unpack, 13 the bands (the new row among them), 14 fade in, then 30
        sta f:TTL_ST
        sec
        rts

; A = the key code (KBCODE & $3F) of a key pressed since the last call, $FF none (the keyboard / BREAK IRQ is acknowledged: the game does not see it)
kb_poll:
        LDIO IRQST
        sta kst
        and #$C0
        cmp #$C0
        bne @act
        lda #$FF
        rts
@act:   lda kst
        and #$40
        bne @brk                ; (bit 6 set: no key, only BREAK)
        LDIO KBCODE
        and #$3F
        bra @ack
@brk:   lda #$FF
@ack:   sta kcode
        lda #0
        STIO IRQEN
        lda #$C0
        STIO IRQEN
        lda kcode
        rts

; ---- 30: typing
st30:   jsr kb_poll
        cmp #$FF
        beq @blink
        cmp #K_RETURN
        beq @ret
        cmp #K_BACK
        beq @del
        sta tmpv
        LDX8 tmpv
        lda a:kmap,x
        beq @blink              ; (a key that is no letter / digit / space)
        pha
        lda nlen
        cmp #8
        bcc :+
        pla                     ; (8 characters: full)
        bra @blink
:       LDX8 nlen
        pla
        sta a:nbuf,x
        inc nlen
        bra @chg
@del:   lda nlen
        beq @blink
        dec nlen
@chg:   lda #1                  ; the cursor shows at once after a key
        sta blink
        stz kcnt
        jmp redraw
@blink: inc kcnt
        lda kcnt
        cmp #BLINK_T
        bcc @x
        stz kcnt
        lda blink
        eor #1
        sta blink
        jmp redraw
@x:     rts
@ret:   lda nlen                ; RETURN: an empty name is PLAYER
        bne :+
        ldx #0
@pl:    lda a:s_player,x
        sta a:nbuf,x
        inx
        cpx #6
        bne @pl
        lda #6
        sta nlen
:       stz edit                ; no cursor any more, the footer says SAVING...
        lda #2
        sta fmode
        jsr setname
        lda hl
        jsr drawband
        lda #10
        jsr drawband
        lda #31
        sta f:TTL_ST
        rts

; the name typed so far (nbuf, nlen) into the table row hl (spaces after it), then that row redrawn
redraw: jsr setname
        lda hl
        jmp drawband

setname:
        rep #$20
        .a16
        lda hl
        and #$00FF
        asl a
        asl a
        asl a
        asl a
        tax
        sep #$20
        .a8
        ldy #0
        stz si
@l:     lda si
        cmp nlen
        bcs @sp
        lda a:nbuf,y
        bra @st
@sp:    lda #' '
@st:    sta f:HOF_TAB,x
        inx
        iny
        inc si
        lda si
        cmp #8
        bcc @l
        rts

; ---- 31: the SAVING... footer is on screen (drawn in the previous VBI); the keys are still taken
st31:   jsr kb_poll
        lda #32
        sta f:TTL_ST
        rts

; ---- 32: the SIO.  The game's VBI is held (H0_OPG) and snd.s makes every nested NMI return at once (busy): the polled serial I/O needs the CPU for ~seconds
; (a disk write with verify), the music pauses meanwhile as with the options page's SAVE.  H0_OPG first: the nested NMI then finds the page "open" with
; nothing to do (opt.s clears OPG) rather than running the whole game VBI, i.e. this routine, again.
; C6 (the hang with no SIO device, real HW + Altirra, also B4): OPG / busy were cleared right after HOF_WRITE, BEFORE the result footer was drawn and the
; state set to 33.  With no device the SIO always ends at the same place of the frame (all timeouts are VCOUNT ticks counted from this VBI: line ~172), the
; footer's drawband did not finish before the next VBI (line 248), and that nested NMI ran the whole game VBI again: ttl_vbi in state 32, HOF_WRITE again,
; for ever (each round 29 frames deeper in the stack, $2B bytes, until it wrapped).  Now everything (result, footer, state 33) is done while the guard is
; still on, and the guard is dropped only at the top of a frame (VCOUNT < 8, the skipped VBI behind us), so the rest of this long VBI has ~15 ms before
; the next NMI can run the game's VBI (state 33 then: harmless) and never nests into st32.
st32:   lda #1
        sta f:H0_OPG
        sta f:SND_BUSY
        jsl HOF_WRITE           ; A = 0 saved, 1 no disk, 2 foreign, 3 error
        cmp #0
        beq @ok
        cmp #3
        beq @err
        lda #0                  ; no disk / foreign: HOF_STATE tells which (NO DISK DRIVE / NO SCORES FILE)
        bra @f
@ok:    lda #3
        bra @f
@err:   lda #4
@f:     sta fmode
        lda #10
        jsr drawband
        stz tmr
        stz tmr+1
        lda #33
        sta f:TTL_ST
@top:   LDIO VCOUNT             ; (a frame is 156 / 131 VCOUNT values: at most one frame of waiting)
        cmp #8
        bcs @top
        lda #0
        sta f:SND_BUSY
        sta f:H0_OPG
        rts

; ---- 33: the result for ~3 s (keys taken), then the Hall of Fame fades out, the game's title loop is released and the title follows
st33:   jsr kb_poll
        rep #$20
        .a16
        inc tmr
        lda f:SET_HW_NTSC
        and #$00FF
        bne @n
        lda tmr
        cmp #HOLD_PAL
        bra @e
@n:     lda tmr
        cmp #HOLD_NTSC
@e:     sep #$20
        .a8
        bcc @x
        lda #0
        sta f:HOLD              ; the title loop goes on (the tune's end may have cleared E5 long ago)
        sta entg
        sta edit
        sta fmode
        stz fo_exit
        lda #$FF
        sta hl
        lda #FADE_STEPS
        sta fk
        lda #16
        sta f:TTL_ST
@x:     rts

; ---- the table
; drawband: A = 0..9 a table row, 10 the footer: the band (7 rows x 336) composed in BANDBUF and uploaded to its place in the picture
        .a8
        .i16
drawband:
        sta hb
        cmp #10
        bcc @tab
        jmp footer
@tab:   rep #$20                ; the backdrop under the row
        .a16
        lda hb
        and #$00FF
        sta tmpw
        asl a
        asl a
        asl a
        sec
        sbc tmpw                ; hb * 7
        tay
        ldx #0
        sep #$20
        .a8
        lda #7
        sta rj
@bg:    lda a:hof_bandbg,y
        phy
        ldy #TTL_W
@f:     sta f:BANDBUF,x
        inx
        dey
        bne @f
        ply
        iny
        dec rj
        bne @bg
        rep #$20                ; the entry (bank $29, 16 bytes)
        .a16
        lda hb
        and #$00FF
        asl a
        asl a
        asl a
        asl a
        tax
        sep #$20
        .a8
        ldy #0
@e:     lda f:HOF_TAB,x
        sta a:ent,y
        inx
        iny
        cpy #16
        bne @e
        lda a:ent+13            ; the rank
        sta fst
        lda hb
        cmp #9
        bcs @r10
        clc
        adc #'1'
        sta sbuf+1
        lda #' '
        sta sbuf
        bra @rz
@r10:   lda #'1'
        sta sbuf
        lda #'0'
        sta sbuf+1
@rz:    stz sbuf+2
        lda fst
        bne @full
        lda #CH_DIM             ; an empty slot: the dim "NN ........ 000000"
        sta tc
        PUTS 30
        ldx #0
        lda #'.'
:       sta a:sbuf,x
        inx
        cpx #8
        bne :-
        stz sbuf+8
        PUTS 58
        ldx #0
        lda #'0'
:       sta a:sbuf,x
        inx
        cpx #6
        bne :-
        stz sbuf+6
        PUTS 170
        jmp upband
@full:  lda #CH_LABEL
        sta tc
        PUTS 30
        lda #CH_CYAN            ; a community record: cyan; a local score: amber
        sta ncol
        lda fst
        and #1
        bne :+
        lda #CH_AMBER
        sta ncol
:       lda #CH_AMBER
        sta scol
        lda hb
        cmp hl
        bne :+
        lda #CH_GREEN
        sta ncol
        sta scol
:       ldx #0                  ; the name
@nm:    lda a:ent,x
        bne :+
        lda #' '
:       sta a:sbuf,x
        inx
        cpx #8
        bne @nm
        lda edit                ; H2: the new row while a name is typed: the blinking cursor after the last character
        beq @nocur
        lda hb
        cmp hl
        bne @nocur
        lda blink
        beq @nocur
        lda nlen
        cmp #8
        bcs @nocur
        LDX8 nlen
        lda #'_'
        sta a:sbuf,x
@nocur: stz sbuf+8
        lda ncol
        sta tc
        PUTS 58
        ldx #0                  ; the score: 6 BCD digits
        ldy #0
@sc:    lda a:ent+8,x
        pha
        lsr a
        lsr a
        lsr a
        lsr a
        clc
        adc #'0'
        sta a:sbuf,y
        iny
        pla
        and #$0F
        clc
        adc #'0'
        sta a:sbuf,y
        iny
        inx
        cpx #3
        bne @sc
        stz sbuf+6
        lda scol
        sta tc
        PUTS 170
        lda a:ent+11            ; the levels: start-reached, an unknown one ?; both unknown: nothing
        ora a:ent+12
        beq @nolv
        lda a:ent+11
        bne :+
        lda #' '
        sta sbuf
        lda #'?'
        sta sbuf+1
        bra @lb
:       jsr div10               ; X = tens, A = ones
        clc
        adc #'0'
        sta sbuf+1
        txa
        beq :+
        clc
        adc #'0'
        bra :++
:       lda #' '
:       sta sbuf
@lb:    lda #'-'
        sta sbuf+2
        lda a:ent+12
        bne :+
        lda #'?'
        sta sbuf+3
        lda #' '
        sta sbuf+4
        bra @lz
:       jsr div10
        clc
        adc #'0'
        cpx #0
        beq @one
        sta sbuf+4
        txa
        clc
        adc #'0'
        sta sbuf+3
        bra @lz
@one:   sta sbuf+3
        lda #' '
        sta sbuf+4
@lz:    stz sbuf+5
        lda #CH_LABEL
        sta tc
        PUTS 234
@nolv:  lda fst
        and #1
        beq upband
        ldx #2 * TTL_W + 22     ; the community marker: 3 x 3 at (22, 2)
        ldy #3
@mk:    lda #CH_CYAN
        sta f:BANDBUF,x
        sta f:BANDBUF+1,x
        sta f:BANDBUF+2,x
        rep #$20
        .a16
        txa
        clc
        adc #TTL_W
        tax
        sep #$20
        .a8
        dey
        bne @mk
upband: rep #$20                ; the band to VRAM
        .a16
        lda hb
        and #$00FF
        asl a
        tax
        lda a:hof_bandoff,x
        sta ulo
        lda #BUFOFF - SHOFF
        sta usrc
        lda #7 * TTL_W
        sta ucnt
        sep #$20
        .a8
        lda #^TTL_VRAM
        sta uhi
        jmp upl

; A (1..99, capped) -> X = tens, A = ones
div10:  cmp #100
        bcc :+
        lda #99
:       ldx #0
@d:     cmp #10
        bcc @r
        sbc #10
        inx
        bra @d
@r:     rts

; the footer: the picture's own footer band (the left part is static) + a text: fmode 0 the disk state's (right aligned at x 308), 2 SAVING / 3 SAVED /
; 4 DISK ERROR (the same place); fmode 1 (H2, the name entry): the band without the community legend and "NEW HIGH SCORE: TYPE NAME" centred, green
footer: lda fmode
        cmp #1
        bne @n1
        jmp footer_entry
@n1:    jsr unitfix
        rep #$20
        .a16
        lda #7 * TTL_W - 1
        ldx #HOFB_FOOT
        ldy #BUFOFF
        phb
        .byte $54, $2A, $2C     ; mvn: dest bank $2A, source bank $2C
        plb
        sep #$20
        .a8
        lda fmode
        bne @sv
        lda f:HOF_STATE
        cmp #5
        bcc :+
        lda #4
:       sta fst
        LDX8 fst
        lda #CH_LABEL
        cpx #0
        beq @dim
        cpx #3
        bne :+
@dim:   lda #CH_DIM
:       sta tc
        rep #$20
        .a16
        txa
        asl a
        tax
        lda a:ftab,x
        sta tmpw                ; the string
        sep #$20
        .a8
        bra @go
@sv:    sec
        sbc #2
        sta fst
        LDX8 fst
        lda a:fcol2,x
        sta tc
        rep #$20
        .a16
        txa
        asl a
        tax
        lda a:ftab2,x
        sta tmpw
        sep #$20
        .a8
@go:    ldx tmpw
        jsr strlen              ; Y = n
        rep #$20                ; x = 309 - 7 n
        .a16
        tya
        sta pr
        asl a
        asl a
        asl a
        sec
        sbc pr
        sta pr
        lda #309
        sec
        sbc pr
        sta tx
        sep #$20
        .a8
        ldx tmpw
        jsr drawstr
        jmp upband

; the unit digit of the texts that name it (SCORES FILE ON D1: / SAVED TO D1:): sio.s HOF_UNIT, 1 or 2 (0: 1)
        .a8
unitfix: lda f:HOF_UNIT
        cmp #2
        beq :+
        lda #1
:       ora #'0'
        sta u_fs1
        sta u_fs6
        rts

footer_entry:
        rep #$20
        .a16
        lda #7 * TTL_W - 1
        ldx #HOFB_FOOT2
        ldy #BUFOFF
        phb
        .byte $54, $2A, $2C     ; mvn: dest bank $2A, source bank $2C
        plb
        sep #$20
        .a8
        ldx #fsE
        jsr strlen
        rep #$20                ; x = (337 - 7 n) / 2
        .a16
        tya
        sta pr
        asl a
        asl a
        asl a
        sec
        sbc pr
        sta pr
        lda #337
        sec
        sbc pr
        lsr a
        sta tx
        sep #$20
        .a8
        lda #CH_GREEN
        sta tc
        ldx #fsE
        jsr drawstr
        jmp upband

; X = a zero-terminated string (bank $2A): Y = its length
strlen: ldy #0
@n:     lda a:0,x
        beq @w
        inx
        iny
        bra @n
@w:     rts

; drawstr: X = a zero-terminated string (bank $2A), pixel x tx, colour tc
        .a8
        .i16
drawstr:
        lda a:0,x
        beq @e
        phx
        jsr drawch
        plx
        inx
        bra drawstr
@e:     rts

; drawch: A = ASCII, at (tx, 0) of BANDBUF in colour tc (6 x 7, hf_font); tx += 7
        .a8
        .i16
drawch: rep #$20
        .a16
        and #$00FF
        sec
        sbc #32
        cmp #64
        bcs @adv
        sta tmpw
        asl a
        asl a
        asl a
        sec
        sbc tmpw
        clc
        adc #hf_font
        tay
        ldx tx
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
        lda tc
        sta f:BANDBUF,x
:       inx
        dec gc
        bne @bit
        rep #$20
        .a16
        pla
        clc
        adc #TTL_W
        tax
        sep #$20
        .a8
        iny
        dec gr
        bne @row
        rep #$20
        .a16
@adv:   lda tx
        clc
        adc #7
        sta tx
        sep #$20
        .a8
        rts

; the keyboard codes (KBCODE & $3F) of A-Z, 0-9 and space -> ASCII; 0 = no character (docs/kb/07-input-pia.md "Keyboard code table")
kmap:   .byte 'L', 'J', 0, 0, 0, 'K', 0, 0, 'O', 0, 'P', 'U', 0, 'I', 0, 0      ; $00..$0F  ($0C RETURN is handled apart)
        .byte 'V', 0, 'C', 0, 0, 'B', 'X', 'Z', '4', 0, '3', '6', 0, '5', '2', '1'     ; $10..$1F
        .byte 0, ' ', 0, 'N', 0, 'M', 0, 0, 'R', 0, 'E', 'Y', 0, 'T', 'W', 'Q'   ; $20..$2F
        .byte '9', 0, '0', '7', 0, '8', 0, 0, 'F', 'H', 'D', 0, 0, 'G', 'S', 'A'  ; $30..$3F  ($34 DELETE BACK S is handled apart)
s_player: .byte "PLAYER"
ftab:   .word fs0, fs1, fs2, fs3, fs4
fs0:    .byte "NO DISK DRIVE", 0
fs1:    .byte "SCORES FILE ON D"
u_fs1:  .byte "1:", 0                   ; (the unit: unitfix)
fs2:    .byte "NO SCORES FILE", 0       ; (HOF_BLANK: no longer produced)
fs3:    .byte "NO SCORES FILE", 0
fs4:    .byte "SCORES FILE DAMAGED", 0
ftab2:  .word fs5, fs6, fs7
fcol2:  .byte CH_LABEL, CH_GREEN, CH_AMBER
fs5:    .byte "SAVING SCORES...", 0
fs6:    .byte "SAVED TO D"
u_fs6:  .byte "1:", 0                   ; (the unit: unitfix)
fs7:    .byte "NOT SAVED: DISK ERROR", 0
fsE:    .byte "NEW HIGH SCORE: TYPE NAME", 0

; ------------------------------------------------------------------ tables, data
g_scr:  .word $3694, $36A8, $36B7, $36CB        ; the game's screen memory: STARTING LEVEL (2), RANKING LEVEL (2), LAST SCORE (8), HIGH SCORE (8)
g_n:    .word 2, 2, 8, 8
g_last: .word 0, 2, 4, 12                       ; offsets in lastscr
g_off:  .word TTL_BAND0, TTL_BAND1, TTL_BAND2, TTL_BAND3
g_bgi:  .byte 0, 7, 14, 21                      ; the bands' rows in ttl_bandbg
fadetab: .repeat FADE_STEPS + 1, k
        .byte 10 * k + k / 5    ; (as hires.s fv_tab: 255 at step 25; the last step is written at full)
        .endrepeat

cnt:    .byte 0
entg:   .byte 0                 ; H2: this title is a game over (E5 set, no demo)
edit:   .byte 0                 ; the name entry is open (the cursor row)
fmode:  .byte 0                 ; the footer: 0 the disk state, 1 the entry, 2 SAVING, 3 SAVED, 4 DISK ERROR
glv_s:  .byte 0                 ; the start level / the level reached of the game just over
glv_r:  .byte 0
nlen:   .byte 0                 ; the name typed so far
nbuf:   .res 8
blink:  .byte 0
kcnt:   .byte 0
kst:    .byte 0
kcode:  .byte 0
si:     .byte 0
tmr:    .word 0                 ; the dwell: VBIs since the screen was shown / the last input
pst:    .word 0                 ; the palette in use (ttl_pal / hof_pal): start and end address
pen:    .word 0
fo_exit: .byte 0                ; the Hall of Fame's fade-out leads to the bay (1) or back to the title (0)
idlex:  .byte 0                 ; the rotation's own exit is under way (XSTUB: the game's tune goes on)
.ifdef CREDITS
cpg:    .byte 0                 ; CRED1: states 12 / 14 / 15 / 16 / 18 show the credits page (1) instead of the Hall of Fame (0)
.endif
rn:     .byte 0                 ; the Hall of Fame picture's unpacker: run count left, value, source offset in bank $2C
rv:     .byte 0
rsrc:   .word 0
ulim:   .word 0
hb:     .byte 0
hk:     .byte 0                 ; the band being drawn
hl:     .byte $FF               ; the table row drawn highlighted (green, H2's new entry); $FF none
ncol:   .byte 0
scol:   .byte 0
tx:     .word 0                 ; drawch: the pixel x in the band, colour
tc:     .byte 0
fst:    .byte 0
ent:    .res 16                 ; the table entry being drawn
sbuf:   .res 24
wt:     .byte 0
wt2:    .byte 0
svi:    .byte 0                 ; the 4K bank being saved / restored
fk:     .byte 0                 ; the fade step
fsm:    .byte 0
sv:     .byte 0
sm:     .byte 0
sc:     .byte 0
pr:     .word 0
tmpv:   .byte 0
tmpw:   .word 0
usrc:   .word 0
ulo:    .word 0
uhi:    .byte 0
ucnt:   .word 0
uoff:   .word 0
un:     .word 0
upoff:  .word 0
grp:    .byte 0
grp2:   .byte 0
sa:     .word 0
bo:     .word 0
gl:     .word 0
gn:     .word 0
chg:    .byte 0
nd:     .byte 0
bgi:    .byte 0
rj:     .byte 0
col:    .byte 0
dk:     .byte 0
pp:     .word 0
gr:     .byte 0
gb:     .byte 0
gc:     .byte 0
dgs:    .res 8
lastscr: .res 20

        .include "build/ttldat.inc"     ; the palette, the bands' backdrop indices, the digit font (mkttl.py)
.ifdef CREDITS
        .include "build/ttlcdat.inc"    ; CRED1: the credits page's palette C (mkttl.py build_credits)
.endif
ttl_xdl: .incbin "build/ttlxdl.bin"
ttl_img: .incbin "build/ttlimg.bin"
