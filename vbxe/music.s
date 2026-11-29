; music.s - the title music (bank $22, linear $220000): replaces the game's own title tune (its sequencer $6E4A, called from its
; VBI at $534F every 2nd frame) with the user's POKEY-register MOD arrangements, converted by mkmusic.py (build/music.dat, build/music.inc).
;
;   song 0 SINGLE   one POKEY ($D200): a stock Atari / no second POKEY proven; the music mode MONO
;   song 1 STEREO   two POKEYs: MOD channels 1-4 -> POKEY 1 voices 1-4, channels 5-8 -> POKEY 2 ($D210..) voices 1-4
;   song 2 COVOX    12 channels: 1-4 -> the four Covox sample channels (cvx.s, bank $26), 5-8 -> POKEY 1, 9-12 -> POKEY 2 (skipped
;                   without a proven second POKEY).  Music mode AUTO / COVOX when a Covox is available (SET_COVOX: D280 / D600 / D700,
;                   AUTO = the detected one, OFF = none); else the POKEY fallback (stereo when POKEY 2 is proven, else single)
;   ORIGINAL        (the music mode) the game's own tune;  OFF: no title music at all
;   songs 3 / 4     BRIEF_PK / BRIEF_CX: the boot intro's briefing (mus_bstart)
;   songs 5 / 6     DEATH_PK / DEATH_ST: the game-over tune (mus_dgo), one-shot: played once, then silence and the game's flags
;                   cleared as its own tune's end ($6E7E) does
;
; Both songs run at tempo 125: one tick per 50 Hz VBI.  NTSC (60 VBIs a second): the accumulator drops every 6th tick.
; The game's sequencer is muted by an RTS at $6E4A while a song of ours is chosen ($CE put back for ORIGINAL).  The game's flag $E7
; (set by its init $6E38, cleared by its stop $6E7E) is the tune's on / off: our song starts when $E7 rises and ends when it falls.
; Entries (JSL, native):
;   $220000 mus_vbi    every VBI (snd.s vbi_entry): E7, the tick clock, a tick
;   $220004 mus_init   once at boot (snd_init): unpack the streams into bank $23
;   $220008 mus_opt    the OPTION setting changed: the song is chosen afresh
; State shared with snd.s (bank $12): the settings block (settings.inc): music mode (0 AUTO, 1 COVOX, 2 STEREO, 3 MONO, 4 ORIGINAL, 5 OFF),
; POKEY volume, Covox choice / volume, second POKEY proven, NTSC.
; B (the high byte of C) is kept 0 in the 8-bit sections: TAX / TAY take all of C when the index registers are 16 bit.
        .p816
        .smart -
        .include "settings.inc"   ; the settings block (bank $12, snd.s): SET_MUSIC / SET_PVOL, SET_HW_P2 / SET_HW_NTSC

G_E7      = $0000E7             ; the game's tune flag
G_E5      = $0000E5             ; the game-over tune's number while it plays (5; the title loop / the name entry's HOLD wait for 0)
G_SEQ655  = $000655             ; the game's sound-sequence flag (its player $6FA4 runs from the text VBI while non-zero)
G_DINIT   = $006F89             ; the game's sound-sequence init (Y = the sequence): MUSIC ORIGINAL keeps it for the game over
G_SEQ     = $006E4A             ; the game's sequencer: $CE (dec abs) / $60 (RTS: muted)
TICKHZ    = 50                  ; both songs: tempo 125 = one tick per PAL VBI
STRM      = $230000             ; the unpacked streams (bank $23)
BANK22    = $220000

CVM_START = $260010             ; cvx.s (bank $26): the Covox song's sample channels (see its header)
CVM_EVENT = $260014
CVM_STOP  = $260018
CVX_RF    = $26000F             ; (CVXREST) cvx.s: bit 7 = the Covox channels ramp up from $00 to $80: the song's ticks wait (SND2)

PK1       = $D200
PK2       = $D210
PK2SKCTL  = $D21F

        .segment "MUS"
        jml BANK22 + mus_vbi    ; $220000
        jml BANK22 + mus_init   ; $220004
        jml BANK22 + mus_opt    ; $220008
mact:   .byte 0                 ; $22000C: a song of ours plays
mforce: .byte 0                 ; $22000D: test only: 1 / 2 / 3 forces SINGLE / STEREO / COVOX (POKEY 2 assumed)
        jml BANK22 + mus_bstart ; $22000E: the boot intro's briefing (intro.s): A = the song (MUS_SONG_BRIEF_PK / _CX)
        jml BANK22 + mus_btick  ; $220012: ... one frame: the tick clock, a tick, the POKEY registers
        jml BANK22 + mus_bstop  ; $220016: ... the end: silence, the Covox channels at rest
        jml BANK22 + mus_dgo    ; $22001A: the game-over tune's start (the game's $588F: jsl, emulation mode; see mus_dgo)

.macro MENTER
        php
        rep #$30
        .a16
        .i16
        pha
        phx
        phy
        phb
        phk
        plb                     ; DBR = $22: the variables
        lda #0                  ; B = 0
        sep #$20
        .a8
.endmacro
.macro MLEAVE
        rep #$30
        .a16
        .i16
        plb
        ply
        plx
        pla
        plp
        .a8                     ; (the callers' state after the macro is the caller's: see each routine's .a8 / .i16)
.endmacro
; POKEY registers: DBR = 0 and 16-bit absolute addressing (snd.s: long addressing may decode differently)
.macro STIO addr
        phb
        pea 0
        plb
        plb
        sta addr
        plb
.endmacro

; ================================================================== mus_vbi
        .a8
        .i16
mus_vbi:
        MENTER
        lda mdth                ; the game-over tune plays: nothing else (a changed setting is noticed after it, when mlast is
        beq @nod                ; compared again)
        jsr dtick
        jmp @x
@nod:   lda f:SET_COVOX        ; the Covox choice changed (options page): AUTO / COVOX choose the song afresh (a Covox may have appeared
        cmp mlastc              ; or gone); STEREO, MONO, ORIGINAL, OFF do not look at it
        beq @c2
        sta mlastc
        lda f:SET_MUSIC
        cmp #MUS_STEREO
        bcs @c2
        lda mact
        beq :+
        jsr stop
:       stz mskip
@c2:    lda f:SET_MUSIC         ; the music mode changed (the OPTION key, the options page, a loaded record): the song is chosen
        cmp mlast               ; afresh at once, whoever wrote the block
        beq @same
        sta mlast
        lda mact
        beq :+
        jsr stop
:       stz mskip
@same:  lda f:G_E7
        bne @tune
        stz mskip               ; the tune is off: our song ends with it (a new rise starts afresh)
        lda mact
        beq @x
        jsr stop
        bra @x
@tune:  lda pbusy
        bne @x                  ; (a VBI that came in the middle of a tick: it is skipped)
        inc pbusy
        lda mact
        bne @run
        lda mskip
        bne @d                  ; ORIGINAL: the game's own tune plays
        jsr begin
        lda mact
        beq @d
@run:
.ifdef CVXREST
        lda mcvx
        beq :+
        lda f:CVX_RF            ; (SND2) the Covox channels still ramp up to $80: the song waits (POKEY and Covox alike)
        bmi @d
:
.endif
        lda tacc                ; 50 ticks / s: tacc += 50 per VBI, a tick when it reaches the VBI rate (PAL 50: every VBI;
        clc                     ; NTSC 60: five VBIs in six)
        adc #TICKHZ
        cmp fps
        bcc @st
        sbc fps                 ; (carry set)
        sta tacc
        jsr run_tick
        jsr pokey_out
        bra @d
@st:    sta tacc
@d:     stz pbusy
@x:     MLEAVE
        rtl

; ================================================================== mus_opt: the setting changed (mus_vbi notices a change itself; kept for snd.s)
mus_opt:
        MENTER
        lda mdth
        bne @n                  ; (the game-over tune plays on: it ends by itself)
        lda mact
        beq @n
        jsr stop
@n:     stz mskip               ; (the next VBI chooses afresh)
        MLEAVE
        rtl

; ================================================================== choose and start a song
        .a8
        .i16
begin:  lda mforce
        beq @auto
        dec a
        sta msong
        bra @go
@auto:  lda f:SET_MUSIC
        cmp #MUS_ORIG
        bne @nor
        jsr unmute              ; ORIGINAL: the game's own tune
        lda #1
        sta mskip
        rts
@nor:   cmp #MUS_OFF
        bne @sel
        jsr mute                ; OFF: the game's tune muted too (its sound effects do not use the sequencer), the POKEY 1
        jsr silence1            ; voices quiet (an original note may still sound), nothing of ours plays
        lda #1
        sta mskip
        rts
@sel:   stz msong               ; MONO: SINGLE.  STEREO: STEREO when a second POKEY is proven (snd.s says so), else SINGLE.
        cmp #MUS_MONO           ; AUTO / COVOX: the Covox song when a Covox is available, else as STEREO.  An unknown value plays like AUTO.
        beq @go
        cmp #MUS_STEREO
        beq @st
        jsr covox_base
        cmp #$FF
        beq @st
        lda #2
        sta msong
        bra @go
@st:    lda f:SET_HW_P2
        beq @go
        lda #1
        sta msong
@go:    jsr mute
        ; (falls through: sstart)

; start song msong: its stream, flags, the shadows cleared, the POKEYs silent, the Covox channels on for a Covox song (begin; mus_bstart)
        .a8
        .i16
sstart: rep #$20
        .a16
        lda msong
        and #$00FF
        sta tmpw
        asl a
        asl a
        clc
        adc tmpw
        asl a                   ; * 10: the song's table entry
        tax
        sep #$20
        .a8
        lda mus_songtab+8,x
        sta sflags
        and #2
        sta usep1
        lda sflags
        and #4
        beq :+
        lda #1
:       sta usep2
        stz mcvx
        lda sflags
        and #8
        beq @nocx
        lda f:SET_HW_P2         ; the Covox song without a proven second POKEY: its POKEY 2 events are skipped (nothing is written there)
        bne :+
        stz usep2
:       jsr covox_base
        cmp #$FF
        beq @nocx               ; (only a forced test song gets here without a Covox: its Covox events are skipped)
        sta mcvb
        lda #1
        sta mcvx
@nocx:
        rep #$20
        .a16
        lda mus_songtab+4,x
        sta sptr                ; the stream in bank $23
        lda mus_songtab+6,x
        sta lptr                ; where the loop goes on (tick 1)
        stz skip
        stz tacc
        stz lfl
        ldx #0
        lda #0
:       sta psh,x
        inx
        inx
        cpx #18
        bcc :-
        sep #$20
        .a8
        lda f:SET_HW_NTSC
        beq :+
        lda #60
        bra :++
:       lda #50
:       sta fps
        jsr pokey_out           ; silence: AUDC 0, AUDCTL 0
        lda usep2
        beq :+
        lda #3
        STIO PK2SKCTL           ; POKEY 2 out of its init mode: audio runs (SKCTL = 3)
:       lda mcvx
        beq :+
        lda mcvb
        jsl CVM_START           ; the Covox channels at rest, the volume table built
:       lda #1
        sta mact
        rts

; ================================================================== the boot intro's briefing (intro.s, before the game exists)
; Not the title's path: no $E7, no mskip / mlast / mlastc (they keep following the settings block as before), no game sequencer mute
; ($6E4A is not the game's yet).  intro.s chooses the song (OFF: none, a Covox in use: BRIEF_CX, else BRIEF_PK) and calls mus_btick
; once a frame; mus_bstop leaves mact = 0, so the title's first VBI starts its own song exactly as without the intro.
; mus_bstart: A (low byte) = the song number
        .a8
        .i16
mus_bstart:
        MENTER
        lda 6,s                 ; A's low byte as MENTER pushed it (stack: DBR 1,s, Y 2,s, X 4,s, A 6,s, P 8,s)
        sta msong
        jsr sstart
        stz pbusy
        MLEAVE
        rtl

; mus_btick: one frame of the briefing (the tick clock as mus_vbi's: PAL every frame, NTSC five frames in six)
mus_btick:
        MENTER
        lda mact
        beq @x
.ifdef CVXREST
        lda mcvx
        beq :+
        lda f:CVX_RF            ; (SND2) the Covox channels still ramp up to $80: the song waits (POKEY and Covox alike)
        bmi @x
:
.endif
        lda tacc
        clc
        adc #TICKHZ
        cmp fps
        bcc @st
        sbc fps                 ; (carry set)
        sta tacc
        jsr run_tick
        jsr pokey_out
        bra @x
@st:    sta tacc
@x:     MLEAVE
        rtl

; mus_bstop: the briefing ends: POKEY 1 (and 2) silent with AUDCTL 0 (the launcher's state), the Covox channels at rest, mact = 0
mus_bstop:
        MENTER
        lda mact
        beq @x
        jsr stop                ; (AUDC 0, AUDCTL $60, CVM_STOP)
        lda usep1
        beq @x
        lda #0
        STIO PK1+8              ; AUDCTL 0: as the launcher left it
@x:     stz tacc
        stz pbusy
        stz usep1
        stz usep2
        MLEAVE
        rtl

; ================================================================== the game-over tune (replaces the game's own one: $6F89 / $6FA4)
; The game: the ship lost -> $4F86 `sty $E5` (5) -> the title's print $5885 `ldy $E5 / beq` ... $588F `jsr $6F89` (the sequence init:
; $0655 = 1, AUDCTL 0; its player $6FA4 runs from the text VBI while $0655 is set and ends with $6E7E: AUDC1-4 0, AUDCTL $60, $E5 /
; $E7 / $0655 = 0).  The title loop ($5962 / $5966) and the name entry's HOLD wait for $E5 = 0.  mkpatch.py turns $588F..$5898 into
; `jsl $22001A` (+ the same lda $04 / bne $58F8 / beq $58A4 in fewer bytes).  The song (one-shot, mkmusic.py DEATH_PK / DEATH_ST) is
; ticked by mus_vbi (dtick); at its end dfin does what $6E7E does, so the game goes on exactly as after its own tune.
;   MUSIC ORIGINAL  the game's own $6F89 (tail call: it returns to the game as its jsr did)
;   MUSIC OFF       DEATH_PK's timing without POKEY writes (silent), $E5 cleared at its end: the game waits as long as with a song
;   MONO            DEATH_PK;  AUTO / COVOX / STEREO: DEATH_ST with a proven second POKEY (SET_HW_P2), else DEATH_PK
;                   (there is no Covox game-over song: a Covox setting plays the POKEY version)
; Someone else clearing $E5 meanwhile (the game's $6E7E: a BREAK, a new game) ends the song at once, the game's flags untouched.

; mus_dgo: JSL from the game (emulation mode, A / X / flags free, Y = the tune number for $6F89)
        .a8
        .i8
mus_dgo:
        lda f:SET_MUSIC
        cmp #MUS_ORIG
        beq @orig
        php
        sei
        clc
        xce                     ; native (M and X stay set: 8 bit)
        rep #$30
        .a16
        .i16
        jsr dstart
        sep #$30
        .a8
        .i8
        sec
        xce
        plp
        rtl
@orig:  pla                     ; ORIGINAL: the JSL's return (PCL, PCH, PBR = 0) becomes an RTS's (PCL, PCH) and the game's own
        tax                     ; init runs as a tail call: its RTS goes back behind the JSL ($6F89 sets X itself, Y is kept)
        pla
        xba
        pla                     ; (the PBR byte: dropped)
        xba
        pha
        txa
        pha
        jml G_DINIT

; dstart: choose, unpack and start the song (native; called with M and X 16)
        .a16
        .i16
dstart: MENTER
        lda #1
        sta pbusy               ; a VBI meanwhile does not tick (dtick checks pbusy first)
        sta mdth                ; ... nor runs the title's logic (which would stop the song: $E7 is 0)
        stz dend
        lda mact
        beq :+
        jsr stop                ; (a title song: not expected here, $E7 is 0 at a game over)
:       stz mskip
        stz dsil
        lda f:SET_MUSIC
        cmp #MUS_OFF
        bne :+
        inc dsil                ; OFF: the song runs without POKEY writes (the game waits as long as with a song)
        bra @pk
:       cmp #MUS_MONO
        beq @pk
        lda f:SET_HW_P2
        beq @pk
        lda #MUS_SONG_DEATH_ST
        bra @go
@pk:    lda #MUS_SONG_DEATH_PK
@go:    sta msong
        jsr unpk                ; the stream into bank $23 (over the boot intro's briefing streams: flags 32)
        jsr sstart              ; the POKEYs silent (AUDCTL 0, as the game's $6F89), mact = 1
        lda #0
        sta f:G_SEQ655          ; a sequence of the game's ends here (its $6F89 would have replaced it)
        stz pbusy
        MLEAVE
        rts

; unpk: song msong's packed stream -> bank $23 (its table entry)
        .a8
        .i16
unpk:   rep #$20
        .a16
        lda msong
        and #$00FF
        sta tmpw
        asl a
        asl a
        clc
        adc tmpw
        asl a                   ; * 10: the song's table entry
        tax
        lda mus_songtab,x
        sta usrc
        lda mus_songtab+2,x
        sta ulen
        lda mus_songtab+4,x
        sta udst
        jsr unpack
        lda #0                  ; (B = 0)
        sep #$20
        .a8
        rts

; dtick: one VBI of the game-over tune (mus_vbi while mdth is set; DBR = $22, A8 X16)
        .a8
        .i16
dtick:  lda pbusy
        bne @x                  ; (dstart is running, or a VBI that came in the middle of a tick)
        lda f:G_E5
        bne @on
        jsr stop                ; $E5 cleared by the game itself ($6E7E): the song ends, the game's flags stay as they are
        stz mdth
        rts
@on:    inc pbusy
        lda tacc                ; the tick clock as mus_vbi's (PAL every VBI, NTSC five in six)
        clc
        adc #TICKHZ
        cmp fps
        bcc @st
        sbc fps                 ; (carry set)
        sta tacc
        jsr run_tick
        lda dsil
        bne :+
        jsr pokey_out
:       lda dend
        beq @d
        jsr dfin                ; the last tick was played
        bra @d
@st:    sta tacc
@d:     stz pbusy
@x:     rts

; dfin: the song is over: what the game's $6E7E does (AUDC1-4 0, AUDCTL $60, $E7 / $0655 / $E5 = 0); POKEY 2 silent too
        .a8
        .i16
dfin:   jsr stop
        stz mdth
        stz dend
        stz dsil
        lda #0
        sta f:G_E7
        sta f:G_SEQ655
        sta f:G_E5
        rts

; the Covox's base index for cvx.s (0 D280, 1 D600, 2 D700): SET_COVOX 1..3 explicit, 0 AUTO = the detected one (SET_CVAUTO, 0 = none),
; 4 OFF; A = $FF: none
        .a8
        .i16
covox_base:
        lda f:SET_COVOX
        beq @auto
        cmp #4
        bcs @none
        cmp f:SET_HW_VBX        ; the VBXE's page is never a Covox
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

; the game's sequencer: $6E4A is `dec $073A` ($CE): an RTS there mutes it
        .a8
        .i16
mute:   lda f:G_SEQ
        cmp #$CE
        bne @x
        lda #$60
        sta f:G_SEQ
@x:     rts
unmute: lda f:G_SEQ
        cmp #$60
        bne @x
        lda #$CE
        sta f:G_SEQ
@x:     rts

; the tune is off (or the setting changes): silence the POKEYs (the game's stop state: AUDC 0, AUDCTL $60)
        .a8
        .i16
stop:   stz mact
        lda mcvx
        beq :+
        stz mcvx
        jsl CVM_STOP            ; the Covox channels back to rest
:       lda usep1
        beq @p2
        phb
        pea 0
        plb
        plb
        lda #0
        sta a:PK1+1
        sta a:PK1+3
        sta a:PK1+5
        sta a:PK1+7
        lda #$60
        sta a:PK1+8
        plb
@p2:    lda usep2
        beq @x
        phb
        pea 0
        plb
        plb
        lda #0
        sta a:PK2+1
        sta a:PK2+3
        sta a:PK2+5
        sta a:PK2+7
        sta a:PK2+8
        plb
@x:     rts

; POKEY 1's four volumes to 0 (OFF after the game's own tune was playing)
        .a8
        .i16
silence1:
        phb
        pea 0
        plb
        plb
        lda #0
        sta a:PK1+1
        sta a:PK1+3
        sta a:PK1+5
        sta a:PK1+7
        plb
        rts

; the shadows -> the POKEYs (all nine registers of each, every tick: whatever the game wrote meanwhile is overwritten)
        .a8
        .i16
pokey_out:
        jsr mkout
        lda usep1
        beq @2
        phb
        pea 0
        plb
        plb
        ldx #0
@a:     lda f:BANK22+pout,x
        sta a:PK1,x
        inx
        cpx #9
        bne @a
        plb
@2:     lda usep2
        beq @x
        phb
        pea 0
        plb
        plb
        ldx #0
@b:     lda f:BANK22+pout+9,x
        sta a:PK2,x
        inx
        cpx #9
        bne @b
        plb
@x:     rts

; the output shadow pout = psh, the AUDC volume nibbles through the POKEY volume (SET_PVOL, 0..15; 15 leaves psh as it is, byte
; for byte): vtab row (volume * 16), column = the nibble.  The distortion / volume-only bits ($F0) stay.
        .a8
        .i16
mkout:  ldx #0
:       lda psh,x
        sta pout,x
        inx
        cpx #18
        bne :-
        lda f:SET_PVOL
        and #$0F
        cmp #15
        bne :+
        rts
:       asl a
        asl a
        asl a
        asl a
        sta vbase
        ldy #0
@l:     lda audcpos,y
        sta spos
        tax                     ; (B = 0)
        lda pout,x
        pha
        and #$0F
        ora vbase
        tax
        lda vtab,x
        sta stmp
        pla
        and #$F0
        ora stmp
        pha
        lda spos
        tax
        pla
        sta pout,x
        iny
        cpy #8
        bne @l
        rts
audcpos: .byte 1, 3, 5, 7, 10, 12, 14, 16
; vtab[v * 16 + n] = (n * v + 7) / 15: v = 15 is the identity, 8 about half
vtab:
        .repeat 16, v
        .repeat 16, n
        .byte (n * v + 7) / 15
        .endrep
        .endrep

; one tick of the stream (see mkmusic.py): events -> the POKEY shadows psh
        .a8
        .i16
run_tick:
        lda skip
        beq @read
        dec skip
        rts
@read:  ldx sptr
        lda f:STRM,x
        inx
        cmp #$7F
        bne @h
        lda #1                  ; the end: the loop tick follows, then the stream goes on at lptr
        sta lfl
        lda f:STRM,x
        inx
@h:     cmp #$80
        bcc @ev
        and #$7F                ; an empty tick: this one and `skip` more
        sta skip
        jmp @fin
@ev:    sta cnt
        cmp #0                  ; (Z here was still the `cmp #$80`'s: a tick of 0 events, a one-shot song's silent last tick, read on
        bne :+                  ; into the bytes behind the stream)
        jmp @fin
:
@e:     lda f:STRM,x            ; a POKEY event: 1 p x x rrrr: reg 0..8 one value, 9..12 AUDF / AUDC of voice r - 9
        inx
        sta e0
        cmp #$80
        bcc @cx                 ; a Covox event: 0 0 1 t t c c ($20 | ch trigger + sample id + level, $24 | ch level + level, $28 | ch stop)
        and #$0F
        cmp #9
        bcs @pair
        tay
        lda e0
        and #$10
        beq @p1
        tya
        clc
        adc #9
        tay
@p1:    lda f:STRM,x
        inx
        sta psh,y
        bra @nx
@pair:  sec
        sbc #9
        asl a
        tay
        lda e0
        and #$10
        beq @p2
        tya
        clc
        adc #9
        tay
@p2:    lda f:STRM,x
        inx
        sta psh,y
        lda f:STRM,x
        inx
        sta psh+1,y
@nx:    dec cnt
        beq :+
        jmp @e
:       jmp @fin
@cx:    and #$0C
        beq @ct
        cmp #4
        beq @cl
        ldy #0                  ; stop
        bra @cj
@ct:    lda f:STRM,x
        inx
        sta e1
        lda f:STRM,x
        inx
        sta e1 + 1
        ldy e1
        bra @cj
@cl:    lda f:STRM,x
        inx
        sta e1
        stz e1 + 1
        ldy e1
@cj:    lda mcvx
        beq @nx
        lda e0
        jsl CVM_EVENT           ; (cvx.s keeps X, the stream pointer)
        bra @nx
@fin:   lda lfl
        beq @st
        stz lfl
        lda sflags              ; a one-shot song (flags 16): this was its last tick (every voice silent); dend tells the caller,
        and #16                 ; the pointer stays at the end (the caller stops the song before another tick)
        beq @lp
        lda #1
        sta dend
        bra @st
@lp:    ldx lptr
@st:    stx sptr
        rts

; LZ4 block (mkmusic.py lz4_block): usrc / ulen in bank $22 -> udst in bank $23.  MVN copies the literals and (byte by byte, so an
; overlapping match repeats) the matches; it leaves DBR = $23, so the variables are reached after a phk / plb.
        .a16
        .i16
unpack: lda usrc
        clc
        adc ulen
        sta uend
        ldx usrc
        ldy udst
@tok:   lda f:BANK22,x
        and #$00FF
        inx
        sta utok
        lsr a
        lsr a
        lsr a
        lsr a
        sta ul
        cmp #15
        bne @lit
@l1:    lda f:BANK22,x
        and #$00FF
        inx
        pha
        clc
        adc ul
        sta ul
        pla
        cmp #255
        beq @l1
@lit:   lda ul
        beq @nolit
        dec a
        mvn $220000, $230000    ; the literals: X (bank $22) -> Y (bank $23)
        phk
        plb
@nolit: cpx uend
        bcs @done
        lda f:BANK22,x          ; the match: offset, then the length
        inx
        inx
        sta uoff
        lda utok
        and #$000F
        sta um
        cmp #15
        bne @mm
@m1:    lda f:BANK22,x
        and #$00FF
        inx
        pha
        clc
        adc um
        sta um
        pla
        cmp #255
        beq @m1
@mm:    lda um
        clc
        adc #4
        dec a                   ; (count - 1)
        sta um
        phx                     ; the packed stream's pointer
        tya
        sec
        sbc uoff
        tax
        lda um
        mvn $230000, $230000    ; the match: the output behind it
        phk
        plb
        plx
        jmp @tok
@done:  rts

; ================================================================== mus_init: unpack the streams into bank $23 (native, X and M 16)
        .a8
        .i16
mus_init:
        MENTER
        ldx #0                  ; the song's table entry
@s:     stx sx
        rep #$20
        .a16
        lda mus_songtab+8,x
        and #32
        bne @n                  ; (flags 32: the game-over tune, unpacked by its start over the briefing's streams)
        lda mus_songtab,x
        sta usrc
        lda mus_songtab+2,x
        sta ulen
        lda mus_songtab+4,x
        sta udst
        jsr unpack
@n:     lda #0
        sep #$20
        .a8
        ldx sx
        txa
        clc
        adc #10
        tax
        cpx #10*MUS_NSONG
        bne @s
        MLEAVE
        rtl

; ------------------------------------------------------------------ variables (RAM; zero from the cart)
msong:  .byte 0
mlast:  .byte 0                 ; SET_MUSIC as last seen (AUTO at boot, as snd_init sets it)
mlastc: .byte 0                 ; SET_COVOX as last seen (AUTO at boot)
mcvx:   .byte 0                 ; the song's Covox channels are running (cvx.s music mode on)
mcvb:   .byte 0                 ; the Covox's base index (0 D280, 1 D600, 2 D700)
e1:     .word 0
mskip:  .byte 0                 ; the setting is ORIGINAL: the game's own tune
pbusy:  .byte 0                 ; a start / tick is running (a nested VBI skips)
mdth:   .byte 0                 ; the game-over tune plays (mus_vbi: dtick only)
dsil:   .byte 0                 ; ... silently (MUSIC OFF): no POKEY writes while it runs
dend:   .byte 0                 ; run_tick: a one-shot song's last tick was played
sflags: .byte 0
vbase:  .byte 0
spos:   .byte 0
stmp:   .byte 0
usep1:  .byte 0
usep2:  .byte 0
tacc:   .byte 0
fps:    .byte 50
skip:   .byte 0
lfl:    .byte 0
cnt:    .byte 0
e0:     .byte 0
sptr:   .word 0
lptr:   .word 0
tmpw:   .word 0
sx:     .word 0
usrc:   .word 0
ulen:   .word 0
udst:   .word 0
uend:   .word 0
utok:   .word 0
ul:     .word 0
um:     .word 0
uoff:   .word 0
pout:   .res 18                 ; the POKEY registers as written (psh with the volume applied)
psh:    .res 18                 ; the POKEY registers: POKEY 1 AUDF1 AUDC1 .. AUDF4 AUDC4 AUDCTL, then POKEY 2

        .include "build/music.inc"

        .segment "DAT"
        .incbin "build/music.dat"
