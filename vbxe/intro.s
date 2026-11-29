; intro.s - the boot INTRO screen with its briefing music (RAM bank $2D, linear $2D0000): once per cart boot, before the first hangar.
;
; "ETHERCORPS HOME FRONT NETWORK" + a blinking red LIVE tally, then the body of analysis/story/intro.txt revealed like a teletype, one
; line every ~0.4 s (a blank line is a pause of the same length); the approved mockup is analysis/cockpit-redesign/mock9.py
; (mock9-intro.png / .gif), the picture is mkintro.py's.  Input (START, fire, any key): the first press shows every remaining line at
; once, a second press (after everything was released) ends the intro; without input it waits (no timeout since 2026-11-21,
; user: the intro waits for START / fire / a key).  The music: the briefing (music.s songs MUS_SONG_BRIEF_PK / _CX, mkmusic.py), chosen from the settings block that
; HOF_LOAD has just loaded: MUSIC OFF -> silent; AUTO / COVOX with a Covox in use (music.s's own rule) -> the Covox drums; else (STEREO,
; MONO, ORIGINAL; no scores disk = AUTO without a Covox) -> the POKEY drums.  The saved POKEY / Covox volumes apply (music.s mkout, cvx.s
; mtab).
;
; Called by the launcher (launch_side.s) right after HOF_LOAD and the VBXE check, before it writes VB_VCTL and the bay's palettes or
; uploads anything to VRAM: `jsl $2D0000`, native, I set, NMIEN 0, ANTIC DMA off, VRAM still unwritten (the launcher's uploads come
; after and overwrite it).  No OS, no interrupts: frames are VCOUNT's (the work runs at VCOUNT VB_LINE, below the picture), the Covox
; pump runs in the waits between frames.
;
; VRAM: INTRO_VRAM.. (mkintro.py: the stored rows, the hidden bands, the XDL, then the clearing BCB), uploaded through MEMAC A at $7000
; (as the launcher does; its code stays below $7000).  The reveal rewrites the 3 overlay-address bytes of a line's XDL entry (hidden ->
; shown rows).  Palette: overlay palette 3, entries INTRO_PAL0.. (C_LIVE is the LIVE tally: the blink rewrites that one entry).
; The briefing's Covox drums (sample ids 6..9, cvx.s cvm_sid) live in bank $26 over the creature sounds' samples and in the bank's free
; tail only while the intro plays: `swap` exchanges them with this module's copy (brief.pcm) before and after, so bank $26 is byte for
; byte as before when the intro ends (only done for the Covox briefing).
; At the end: the overlay off, the music stopped (mus_bstop: POKEY silent, AUDCTL 0, the Covox channels at rest, music.s's mact = 0 so
; that the title's song starts exactly as without the intro), the palette entries black, the VRAM cleared by the blitter, IRQEN 0, MEMAC
; and PSEL as they were, VCTL 0.
;
; Entry (JSL, any register widths; everything is kept, the flags too):
;   $2D0000 intro_run
        .p816
        .smart -
        .include "settings.inc"
        .include "build/intro.inc"      ; equates (mkintro.py)
        .include "build/cvxsyms.inc"    ; CVX_SIDTAB: cvx.s's sample table (bank $26), the briefing drums' places

MUS_BSTART = $22000E            ; music.s: the briefing (A = the song), one frame, the end
MUS_BTICK  = $220012
MUS_BSTOP  = $220016
CVX_PUMP   = $260004            ; cvx.s: the Covox sample clock (a poll)
CVXBANK    = $260000

        .include "vbxe.inc"             ; VB_* at VBPAGE (assembled for $D6 and $D7: mkreloc.py)
WINDOW    = $007000             ; MEMAC A: $7000, 4K, CPU (the launcher's)
P_VCOUNT  = $00D40B
P_CONSOL  = $00D01F
P_TRIG0   = $00D010
SKSTAT    = $D20F               ; (POKEY: DBR 0 + absolute, LDIO / STIO)
IRQST     = $D20E
IRQEN     = $D20E

VB_LINE   = 124                 ; the frame's work starts here (scan line 248: below the picture, PAL and NTSC)
LINE_PAL  = 20                  ; a body line every 0.4 s
LINE_NTSC = 24
BLINK_PAL = 25                  ; LIVE on / off every 0.5 s
BLINK_NTSC = 30
TMO_PAL   = 1000                ; (unused since 2026-11-21: no timeout, the intro waits for a press)
TMO_NTSC  = 1200
BLT_WAIT  = 60000               ; blitter busy polls before giving up (the clear takes ~5 ms)

        .segment "INTRO"
        jml $2D0000 + intro_run ; $2D0000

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
        plb                     ; DBR = $2D: the variables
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
; POKEY: DBR = 0 and 16-bit absolute addressing (as snd.s / music.s / sio.s / ttl.s)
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
        pha
        pea 0
        plb
        plb
        pla
        sta a:addr
        plb
.endmacro

; ================================================================== the intro
        .a8
        .i16
intro_run:
        ENTER
        lda f:VB_MCTL           ; MEMAC as it was (readable registers): put back at the end
        sta smctl
        lda f:VB_MBANK
        sta smbank
        lda f:SET_HW_NTSC       ; the frame counts
        beq @pal
        lda #LINE_NTSC
        sta tline
        lda #BLINK_NTSC
        sta tblink
        rep #$20
        .a16
        lda #TMO_NTSC
        sta ttmo
        sep #$20
        .a8
        bra @song
@pal:   lda #LINE_PAL
        sta tline
        lda #BLINK_PAL
        sta tblink
        rep #$20
        .a16
        lda #TMO_PAL
        sta ttmo
        sep #$20
        .a8
@song:  jsr choose              ; the briefing for the loaded settings
        lda song
        cmp #MUS_SONG_BRIEF_CX
        bne :+
        jsr swap                ; the Covox drums into bank $26 (the creature sounds' samples into this bank meanwhile)
:       jsr upload              ; the picture + XDL (every body line hidden)
        jsr palset
        jsr frame               ; (the first frame's line: the overlay goes on below the picture)
        lda #<INTRO_XDL
        sta f:VB_XDL
        lda #>INTRO_XDL
        sta f:VB_XDL+1
        lda #^INTRO_XDL
        sta f:VB_XDL+2
        lda #1
        sta f:VB_VCTL           ; the XDL on
        lda #0                  ; the keyboard: IRQEN keyboard + BREAK (polled: I is set, no handler runs); acknowledged first
        STIO IRQEN
        lda #$C0
        STIO IRQEN
        lda song
        bmi :+
        jsl MUS_BSTART          ; (A = the song)
:       stz nxt
        stz armed               ; a press counts only after everything was released
        stz phase
        lda tline
        sta rcnt
        lda tblink
        sta bcnt
        lda #1
        sta live
; ---- one frame (the work runs at VB_LINE)
@fr:    lda song
        bmi :+
        jsl MUS_BTICK
:       jsr blink
        jsr input               ; C set: a press
        bcc @noin
        lda phase
        bne @end                ; the second press: the end
        jsr showall             ; the first press: every line now
        bra @next
@noin:  lda phase
        bne @wait
        dec rcnt                ; the teletype: the next line when its time has come
        bne @next
        lda tline
        sta rcnt
        jsr reveal
        lda nxt
        cmp #INTRO_NBODY
        bcc @next
        jsr alldone             ; the last line: from now on only a press ends it
        bra @next
@wait:                          ; (2026-11-21, user: no timeout: the intro waits for START / fire / a key)
@next:  jsr frame
        bra @fr
@end:   jsr finish
        LEAVE
        rtl

; ---- which briefing: song = MUS_SONG_BRIEF_CX / _PK, $FF none (MUSIC OFF)
        .a8
        .i16
choose: lda f:SET_MUSIC
        cmp #MUS_OFF
        beq @none
        cmp #MUS_STEREO         ; STEREO, MONO, ORIGINAL: the POKEY drums
        bcs @pk
        jsr covox_base          ; AUTO / COVOX: the Covox drums when a Covox is in use (music.s begin's rule)
        cmp #$FF
        beq @pk
        lda #MUS_SONG_BRIEF_CX
        bra @s
@pk:    lda #MUS_SONG_BRIEF_PK
        bra @s
@none:  lda #$FF
@s:     sta song
        rts

; the Covox's base index (0 D280, 1 D600, 2 D700), $FF none: music.s covox_base (SET_COVOX 1..3 explicit, the VBXE's page never;
; 0 AUTO = the detected one if usable, SET_CVAUTO; 4 OFF)
covox_base:
        lda f:SET_COVOX
        beq @auto
        cmp #4
        bcs @none
        cmp f:SET_HW_VBX
        beq @none
        dec a
        rts
@auto:  lda f:SET_CVAUTO        ; (AUTO: the detected Covox when it is usable here: snd_init, settings.inc)
        beq @none
        dec a
        cmp #3
        bcs @none
        rts
@none:  lda #$FF
        rts

; ---- wait for the next frame: VCOUNT leaves VB_LINE.., then reaches it again; the Covox pump polls meanwhile (Covox briefing only)
        .a8
        .i16
frame:
@a:     jsr pump
        lda f:P_VCOUNT
        cmp #VB_LINE
        bcs @a
@b:     jsr pump
        lda f:P_VCOUNT
        cmp #VB_LINE
        bcc @b
        rts
pump:   lda song
        cmp #MUS_SONG_BRIEF_CX
        bne @x
        jsl CVX_PUMP
@x:     rts

; ---- the LIVE tally: palette entry C_LIVE on / off every tblink frames
        .a8
        .i16
blink:  dec bcnt
        bne @x
        lda tblink
        sta bcnt
        lda live
        eor #1
        sta live
        jmp setlive
@x:     rts
setlive:
        lda #3
        sta f:VB_PSEL
        lda #C_LIVE
        sta f:VB_CSEL
        lda live
        beq @off
        lda #LIVE_ON_R
        sta f:VB_CR
        lda #LIVE_ON_G
        sta f:VB_CG
        lda #LIVE_ON_B
        sta f:VB_CB
        bra @x
@off:   lda #LIVE_OFF_R
        sta f:VB_CR
        lda #LIVE_OFF_G
        sta f:VB_CG
        lda #LIVE_OFF_B
        sta f:VB_CB
@x:     lda #0
        sta f:VB_PSEL
        rts

; ---- input: C set = a new press.  Held = START (CONSOL bit 0 = 0), fire (TRIG0 bit 0 = 0) or a key down (SKSTAT bit 2 = 0); a key
; press also latches IRQST bit 6 (BREAK bit 7), acknowledged every frame.  A press counts only when everything was released since the
; last one (armed); the latched key of a press that came and went between two frames counts too.
        .a8
        .i16
input:  stz kev
        LDIO IRQST
        and #$C0
        cmp #$C0
        beq @nk
        inc kev                 ; a key (or BREAK) since the last frame: acknowledge it
        lda #0
        STIO IRQEN
        lda #$C0
        STIO IRQEN
@nk:    stz held
        lda f:P_CONSOL
        and #1
        beq @h
        lda f:P_TRIG0
        and #1
        beq @h
        LDIO SKSTAT
        and #4
        bne @nh
@h:     inc held
@nh:    lda armed
        bne @arm
        lda held                ; not armed: wait until everything is released (a latched key is dropped)
        bne @no
        lda kev
        bne @no
        lda #1
        sta armed
@no:    clc
        rts
@arm:   lda held
        ora kev
        beq @no
        stz armed               ; a press: the next one only after a release
        sec
        rts

; ---- the teletype: body line nxt shown (a blank line: nothing to do), nxt + 1
        .a8
        .i16
reveal: rep #$20
        .a16
        lda nxt
        and #$00FF
        sta tw
        asl a
        clc
        adc tw
        asl a                   ; * 6: two .faraddr per line
        tax
        lda a:intro_rev,x       ; the entry's address bytes in VRAM (0: a blank line)
        ora a:intro_rev+1,x
        beq @blank
        lda a:intro_rev,x
        sta va
        lda a:intro_rev+2,x
        sta va+2                ; (va+3: junk, unused)
        lda a:intro_rev+3,x
        sta sa
        lda a:intro_rev+5,x
        sep #$20
        .a8
        sta sa+2
        jsr vset
        lda sa                  ; the shown rows' address: low, middle, high
        jsr vput
        lda sa+1
        jsr vput
        lda sa+2
        jsr vput
        bra @n
        .a16
@blank: sep #$20
        .a8
@n:     inc nxt
        rts

; ---- every remaining line at once (the first press), then wait for the second press (no timeout since 2026-11-21)
showall:
@l:     lda nxt
        cmp #INTRO_NBODY
        bcs alldone
        jsr reveal
        bra @l
alldone:
        lda #1
        sta phase
        rep #$20
        .a16
        lda ttmo
        sta tmo
        sep #$20
        .a8
        rts

; ================================================================== VRAM through MEMAC A ($7000, 4K)
; vset: the window at VRAM address va (19 bit: va, va+1, va+2), X = the offset in it; vput: A -> VRAM, the address + 1
        .a8
        .i16
vset:   lda #$78                ; MEMAC A: window $7000, CPU, 4K (the launcher's setting)
        sta f:VB_MCTL
        rep #$20
        .a16
        lda va
        and #$0FFF
        tax
        lda va+1                ; (va+1, va+2) >> 4: bits 12-18 of the address, the 4K bank
        lsr a
        lsr a
        lsr a
        lsr a
        sep #$20
        .a8
        and #$7F
        sta vbank
        ora #$80
        sta f:VB_MBANK
        rts
vput:   sta f:WINDOW,x
        inx
        cpx #$1000
        bne @x
        ldx #0
        inc vbank
        lda vbank
        ora #$80
        sta f:VB_MBANK
@x:     rts

; upload: the RLE picture (count, value pairs: mkintro.py) to INTRO_VRAM.., XDL included
upload: lda #<INTRO_VRAM
        sta va
        lda #>INTRO_VRAM
        sta va+1
        lda #^INTRO_VRAM
        sta va+2
        jsr vset
        ldy #0
@run:   lda a:intro_img,y
        sta rn
        lda a:intro_img+1,y
        iny
        iny
@fill:  sta f:WINDOW,x
        inx
        cpx #$1000
        bne :+
        ldx #0
        pha
        inc vbank
        lda vbank
        ora #$80
        sta f:VB_MBANK
        pla
:       dec rn
        bne @fill
        cpy #INTRO_IMG_LEN
        bcc @run
        rts

; ================================================================== the palette (overlay palette 3, entries INTRO_PAL0..)
        .a8
        .i16
palset: lda #3
        sta f:VB_PSEL
        lda #INTRO_PAL0
        sta f:VB_CSEL
        ldx #0
@p:     lda a:intro_pal,x
        sta f:VB_CR
        lda a:intro_pal+1,x
        sta f:VB_CG
        lda a:intro_pal+2,x
        sta f:VB_CB             ; (advances CSEL)
        inx
        inx
        inx
        cpx #3 * INTRO_NPAL
        bne @p
        lda #0
        sta f:VB_PSEL
        rts
palblack:
        lda #3
        sta f:VB_PSEL
        lda #INTRO_PAL0
        sta f:VB_CSEL
        ldx #INTRO_NPAL
        lda #0
@p:     sta f:VB_CR
        sta f:VB_CG
        sta f:VB_CB
        dex
        bne @p
        sta f:VB_PSEL
        rts

; ================================================================== the briefing drums <-> bank $26 (cvx.s cvm_sid entries 6..9)
; Every used id: its bytes in brief.pcm (brf_tab: offset, length) are exchanged with bank $26 at the id's start address (cvm_sid).  Run
; twice, the second run puts both banks back exactly.
        .a8
        .i16
swap:   ldy #0                  ; brf_tab index (4 bytes an id)
@id:    rep #$20
        .a16
        lda a:brf_tab+2,y       ; length
        beq @nx
        sta rlen
        tya
        clc
        adc #BRF_ID0 * 4        ; cvm_sid entry of this id: (start, end)
        tax
        lda f:CVX_SIDTAB,x
        sta dofs                ; its start in bank $26
        lda a:brf_tab,y
        clc
        adc #brief_pcm
        sta sofs                ; the briefing copy in this bank
        phy
        ldx dofs
        ldy sofs
        sep #$20
        .a8
@b:     lda f:CVXBANK,x         ; bank $26 byte <-> this bank's byte
        sta tb
        lda a:0,y
        sta f:CVXBANK,x
        lda tb
        sta a:0,y
        inx
        iny
        rep #$20
        .a16
        dec rlen
        sep #$20
        .a8
        bne @b
        rep #$20
        .a16
        ply
@nx:    iny
        iny
        iny
        iny
        cpy #BRF_NID * 4
        sep #$20
        .a8
        bcc @id
        rts

; ================================================================== the end
        .a8
        .i16
finish: jsr frame               ; below the picture: the overlay off
        lda #0
        sta f:VB_VCTL
        lda song
        bmi :+
        jsl MUS_BSTOP           ; POKEY silent (AUDCTL 0), the Covox channels at rest, music.s mact = 0
:       jsr palblack
        lda #<INTRO_BCB         ; the clearing BCB(s) into VRAM behind the picture, then the blitter fills the whole range with 0
        sta va
        lda #>INTRO_BCB
        sta va+1
        lda #^INTRO_BCB
        sta va+2
        jsr vset
        ldy #0
@c:     lda a:intro_bcb,y
        jsr vput
        iny
        cpy #INTRO_BCB_LEN
        bne @c
        lda #<INTRO_BCB
        sta f:VB_BLADR
        lda #>INTRO_BCB
        sta f:VB_BLADR+1
        lda #^INTRO_BCB
        sta f:VB_BLADR+2
        lda #1
        BSTART 37
        ldx #BLT_WAIT
@w:     lda f:VB_BLIT
        beq @bd
        dex
        bne @w
@bd:    lda song
        cmp #MUS_SONG_BRIEF_CX
        bne :+
        jsr swap                ; the creature sounds back into bank $26 (and the briefing drums back here)
:       lda #0                  ; the keyboard IRQ off again (the launcher's state), its latch cleared
        STIO IRQEN
        lda smbank              ; MEMAC as it was
        sta f:VB_MBANK
        lda smctl
        sta f:VB_MCTL
        lda #0
        sta f:VB_PSEL
        rts

; ------------------------------------------------------------------ variables
song:   .byte $FF               ; MUS_SONG_BRIEF_PK / _CX, $FF none
nxt:    .byte 0                 ; the next body line to show
phase:  .byte 0                 ; 0 the teletype runs, 1 every line shown (waiting for the second press)
rcnt:   .byte 0                 ; frames to the next line
bcnt:   .byte 0                 ; frames to the next LIVE toggle
live:   .byte 0
armed:  .byte 0
held:   .byte 0
kev:    .byte 0
tline:  .byte 0
tblink: .byte 0
smctl:  .byte 0
smbank: .byte 0
vbank:  .byte 0
rn:     .byte 0
tb:     .byte 0
ttmo:   .word 0
tmo:    .word 0
tw:     .word 0
rlen:   .word 0
dofs:   .word 0
sofs:   .word 0
va:     .res 4                  ; a VRAM address (19 bit; the 4th byte is scratch)
sa:     .res 4                  ; ... the shown rows' address

        .include "build/introdat.inc"   ; intro_pal, intro_rev, intro_bcb (mkintro.py)
        .include "build/brief.inc"      ; brf_tab, MUS_SONG_BRIEF_PK / _CX (mkmusic.py)
intro_img:
        .incbin "build/introimg.bin"
INTRO_IMG_LEN = * - intro_img
brief_pcm:
        .incbin "build/brief.pcm"
        .assert brief_pcm + BRF_PCM_LEN <= $10000, error, "intro.s: the module overflows bank $2D"
