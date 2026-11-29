; cvx.s - the creature sounds on a CPU-fed Covox (bank $26, linear $260000): the growl when the alien appears, short growls on the
; punches, the scream at the kill.  The samples are mksnd.py's (build/cvx.pcm, 7.8 kHz, 8-bit signed, the player's alien_sound
; processing); the settings block (settings.inc) says where they go and how loud.
;
; Entries (JSL, any register widths; A, X, Y, the data bank and the flags are kept):
;   $260000 cvx_play   A (low byte) = sound id (build/cvx.inc: CVX_GROWL, CVX_PUNCH0, CVX_PUNCH1, CVX_SCREAM): starts the sound unless
;                      the Covox is off; a punch growl never cuts a sound that is playing
;   $260004 cvx_pump   the sample clock: writes the sample that belongs to now (callers test CVX_ON first: pilot.s PUMPQ / PUMPT)
;   $260008 cvx_pumpw  pump until the beam is just short of the next VBI (the game's idle waits: pilot.s ahook)
; Shared words (long addressing from pilot.s): CVX_ON $26000C (a word: a sound is playing), CVX_LAST $26000E (the last VCOUNT seen).
; Statistics (read by the debugger): cvwr = samples written, cvtk = VCOUNT ticks that passed while a sound played, cvlate = writes
; that came more than one tick after the previous one.
;
; MUSIC MODE (title music, music.s; cvx.s serves both, they never overlap: the creature sounds are flight-only): the title song's four
; Covox channels (CVX drums: snare, kick, hihat, crash, tom) are played here, each on its OWN register (channel 0 -> base+0, 1 -> base+3,
; 2 -> base+1, 3 -> base+2: a PokeyMAX v2 plays $D280 / $D283 left, $D281 / $D282 right, a plain 4-channel Covox its four DACs; an idle
; channel rests at $80).  Samples = build/cvm.pcm (mkmusic.py: only the drums the song uses, 7.8 kHz 8-bit signed); a trigger names a sample
; id and a level 0..15; the volume is one 256-byte table per level (mtab: 16 x 256, SET_CVOL x level / 15, rebuilt when SET_CVOL changes).
; Entries (JSL, A8 on entry, any X / Y; every register and the flags are kept):
;   $260010 cvm_start  A = the Covox's base index (0 D280, 1 D600, 2 D700): the music mode on, all channels at rest, tables built
;   $260014 cvm_event  A = the stream's event byte ($20 | ch trigger, $24 | ch level, $28 | ch stop), Y = sample id | level << 8
;                      (trigger) or level (level event); queued while a poll is running, applied at its end
;   $260018 cvm_stop   the music mode off, the four registers back to $80
;   $26001C cvm_build  A = any: builds all 16 volume tables for the current SET_CVOL at once (~15 ms: snd_init calls it at boot, outside every
;                      interrupt; nothing else ever builds a whole table set).  A later SET_CVOL change rebuilds in small slices (mpump: bcheck / bslice,
;                      BSLICE entries a poll = one Covox tick or less; the old tables keep playing until a level is rebuilt)
; CVX_ON (the word at $26000C) is non-zero while music plays, too (the callers' test is the same); the pump (every VCOUNT step: from snd.s's
; VBI and, through CVMON's stubs in the game's idle loops, from the bay's START poll and the 2-frame wait) writes ONE sample per active
; channel and slips when late, as for the creature sounds.  CVMON ($009B20, game RAM: mkpatch.py PUMPSTUB) is 1 while music plays: the
; stubs only call the pump then.
;
; Timing: the Covox clock is the beam, VCOUNT ($D40B, a step every 2nd scan line = 156 per PAL frame = 7.8 kHz): no timer, no IRQ
; (the game's sound effects own the POKEY channels, its IRQ is the keyboard's).  Whoever polls (the alien's decode / crack loops, the
; compose's row hook, the compose's idle spin, ahook's idle wait, the VBI service) writes one sample per tick.  A poll that finds
; several ticks passed writes ONE sample and goes on from the next sample: the sound slips late by the gap instead of skipping
; waveform (a skip would be a click every VBI; a slip is a short hold).  The sound ends when the last sample is out.
; Output: the Covox chosen by SET_COVOX ($D280 / $D600 / $D700; AUTO = the one detected if usable, SET_CVAUTO; OFF = nothing), all FOUR
; registers get the same byte (a PokeyMAX v2: $D280 / $D283 left, $D281 / $D282 right: each is a quarter of the output, so one
; register alone is far too quiet; a plain 4-channel Covox plays the same on all its channels).  SET_CVOL scales the sample
; through a 256-entry table built when the sound starts (16 steps of 3 dB, 15 = full, 0 = silent); the Covox rests at $80.
;
; REST LEVEL (SND2, make CVXREST=1, the default; analysis/sound/SND2-notes.md): outside a sound / song the four registers rest at $00,
; not $80.  The PokeyMAX adds its Covox registers to the POKEY mix BEFORE the clip at 65535 (docs/_sources/pokeymax_block.txt:
; L = POKEY1 + ... + SAMPLE1*128), so a $80 rest is a half-scale DC offset that clips the loud POKEY moments in flight (SND1).
; rlev = the level the registers rest at now (the power-on value 0, docs/_sources/pokeymax_dev_131.txt: COVOX default 0).
;   ramp up:   a sound / song that starts with rlev < $80 does not play at once: the pump raises rlev by one level per RUPT VCOUNT ticks
;              (at most RCAP ticks counted per poll) and writes it to the four registers until it reaches $80 (~66 ms when polled
;              every tick); then the first sample plays (every sample starts at the midpoint 0 = $80: no step).  CVX_RF bit 7 is set
;              meanwhile: music.s holds the song's ticks (POKEY and Covox alike), so the song plays as before, only later.
;   ramp down: the end of a sound / song writes $80 as before, then sets CVX_RF bit 0: cvx_rvbi (from snd.s's VBI) waits rhold VBIs
;              (RHOLD after a creature sound: the punch growls follow each other without a ramp; 0 after a song), then lowers rlev
;              by RSTEP a VBI to $00 (32 VBIs, 0.64 s PAL) and clears bit 0.
;   Nothing is written while no Covox has been chosen (cvbase = 0).
        .p816
        .smart -
        .include "settings.inc"

P_VCOUNT  = $00D40B
CVMON     = $009B20                     ; game RAM: the pump stubs' music flag (mkpatch.py PUMPSTUB: its first byte)
CVX_ENABLE = 1                          ; 0: the sounds are OFF (cvx_play returns at once, CVX_ON stays 0: nothing is polled or written)
                                        ; (the first sound-on test froze: an assembler width bug, fixed 2026-11-17: LEAVE ends in .a16)

        .segment "CVX"
        jml $260000 + play_entry        ; $260000
        jml $260000 + pump_entry        ; $260004
        jml $260000 + pumpw_entry       ; $260008
cvon:   .word 0                         ; $26000C
cvlast: .byte 0                         ; $26000E
cvrf:   .byte 0                         ; $26000F (CVXREST) CVX_RF: bit 7 = a ramp up runs (music.s holds the song), bit 0 = a ramp down is due (snd.s)
        jml $260000 + cvm_start_e       ; $260010
        jml $260000 + cvm_event_e       ; $260014
        jml $260000 + cvm_stop_e        ; $260018
cvbent: jml $260000 + cvm_build_e       ; $26001C
.ifdef CVXREST
cvrent: jml $260000 + rvbi_e            ; $260020 cvx_rvbi: one VBI of the ramp down (snd.s calls it while CVX_RF bit 0 is set)
        .assert cvrent = $0020, error, "cvx.s: cvx_rvbi entry moved"
        .assert cvrf = $000F, error, "cvx.s: CVX_RF moved"
.endif
        .assert cvon = $000C, error, "cvx.s: CVX_ON moved"
        .assert cvlast = $000E, error, "cvx.s: CVX_LAST moved"
        .assert cvbent = $001C, error, "cvx.s: cvm_build entry moved"
cvpos:  .word 0                         ; the next sample (offset in the pcm)
cvend:  .word 0
cvbase: .word 0                         ; the Covox's first register (0 = off)
cvwr:   .word 0
cvtk:   .word 0
cvlate: .word 0
vper:   .byte 156                       ; VCOUNT steps per frame (PAL 156, NTSC 131)
vbl:    .byte 118                       ; pumpw stops here (the VBI is at VCOUNT 124 / 120)
pbusy:  .byte 0                         ; a pump is running (the VBI's and the main thread's never overlap)
dl:     .byte 0
id:     .byte 0
q8:     .byte 0
acc:    .word 0
gv:     .word 0
; music mode (per channel arrays are WORDS indexed by ch * 2: the 8-bit code reads / writes their low bytes)
cvmus:  .byte 0                         ; the music mode is on (cvon = 1 too)
cvbuilt: .byte $FF                      ; SET_CVOL that mtab was completely built for
bt:     .word $FF                       ; the CVOL being built (word: read with A16); $FF none
blv:    .word 32                        ; the next level * 2 (32: nothing pending)
bcnt:   .word 0
bacc:   .word 0
bsz:    .byte 0                         ; entries a slice
bsl:    .byte 0
ev:     .byte 0
targ:   .word 0
gbase:  .word 0
tp:     .word 0
lv:     .word 0
cnt:    .word 0
mact:   .res 8                          ; the channel plays
mpos:   .res 8                          ; the next sample (address in this bank)
mend:   .res 8
mtp:    .res 8                          ; its level's table in mtab
cvmreg: .res 8                          ; its Covox register (the base + 0 / 3 / 1 / 2)
ppend:  .res 8                          ; a queued event: 0 none, 1 trigger, 2 level, 3 stop
pps:    .res 8                          ; ... the trigger's sample start / end / level
ppe:    .res 8
ppl:    .res 8
regofs: .word 0, 3, 1, 2
.ifdef CVXREST
RUPT    = 4                             ; ramp up: VCOUNT ticks per level (128 levels: 512 ticks = 66 ms PAL)
RCAP    = 8                             ; ... ticks counted at most per poll (a sparse poll never makes a big step)
RSTEP   = 4                             ; ramp down: levels per VBI ($80 -> $00 in 32 VBIs)
RHOLD   = 50                            ; ... VBIs at $80 after a creature sound before the ramp down starts (1 s PAL)
rlev:   .byte 0                         ; the level the registers rest at now ($00 .. $80; 0 = the power-on value)
rhold:  .byte 0                         ; VBIs left before the ramp down
racc:   .byte 0                         ; ramp up: ticks not yet turned into a level (0 .. RUPT - 1)
.endif

; SET_COVOX values -> base: 1 D280, 2 D600, 3 D700 (SET_HW_COVOX uses the same numbers)
cvbases: .word $D280, $D600, $D700
; SET_CVOL 0..15 -> gain 0..256 (3 dB steps: 256 * 10^(-3 (15 - k) / 20))
gains:  .word 0, 2, 3, 4, 6, 8, 11, 16, 23, 32, 46, 64, 91, 128, 181, 256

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
        plb                     ; DBR = $26: the variables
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

        .a8
        .i16
play_entry:
        .if !CVX_ENABLE
        rtl
        .endif
        ENTER                   ; (A's low byte is still the id)
        sta id
        lda cvmus               ; (the title music never overlaps a creature sound: ignored if it does)
        bne @x
        bra @start
@off:   stz cvon                ; (the exits sit up here: the branches to them are short)
        stz cvon + 1
@x:     LEAVE
        rtl
        .a8                     ; (LEAVE ends in .a16: back to the 8-bit code that follows)
        .i16
@start: lda f:SET_COVOX
        beq @auto
        cmp #4
        bcs @off
        cmp f:SET_HW_VBX        ; the VBXE's page is never a Covox
        beq @off
        dec a
        bra @ix
@auto:  lda f:SET_CVAUTO        ; (AUTO: the detected Covox when it is usable here: snd_init, settings.inc)
        beq @off
        dec a
@ix:    cmp #3
        bcs @off
        rep #$20
        .a16
        and #$00FF
        asl a
        tax
        lda cvbases,x
        sta cvbase
        sep #$20
        .a8
        lda cvon                ; a punch growl does not cut the sound that is playing
        beq @go
        lda id
        cmp #CVX_PUNCH0
        beq @x
        cmp #CVX_PUNCH1
        beq @x
@go:    stz cvon
        stz cvon + 1
.ifdef CVXREST
        lda #1
        trb cvrf                ; no ramp down now (trb: the VBI's ramp may interrupt any time)
        lda rlev
        bmi :+                  ; at $80 already (a sound that cuts one, or a punch within the hold): plays at once
        stz racc
        lda #$80
        tsb cvrf                ; the pump ramps up first
:
.endif
        ; the sample -> Covox byte table (gtab) for the volume: i = 0..127: $80 + (i g >> 8), i = 129..255 ($100 - j): $80 - (j g >> 8)
        lda f:SET_CVOL
        and #15
        rep #$20
        .a16
        and #$00FF
        asl a
        tax
        lda gains,x
        sta gv
        stz acc
        ldx #0
        ldy #$100
@g:     lda acc
        xba
        and #$00FF
        sep #$20
        .a8
        sta q8
        cpx #128
        bcs @ng
        lda #$80
        clc
        adc q8
        sta gtab,x
@ng:    cpx #0
        beq @nx
        lda #$80
        sec
        sbc q8
        sta gtab,y
@nx:    rep #$20
        .a16
        lda acc
        clc
        adc gv
        sta acc
        inx
        dey
        cpx #129
        bne @g
        lda id                  ; the sound's place in the pcm
        and #$00FF
        asl a
        asl a
        tax
        lda cvxtab,x
        sta cvpos
        clc
        adc cvxtab + 2,x
        sta cvend
        sep #$20
        .a8
        lda f:SET_HW_NTSC
        bne @ntsc
        lda #156
        ldx #118
        bra @pv
@ntsc:  lda #131
        ldx #114
@pv:    sta vper
        txa
        sta vbl
        lda f:P_VCOUNT
        sta cvlast
        lda #1
        sta cvon
        jmp @x

        .a8
        .i16
pump_entry:
        ENTER
        jsr pump
        LEAVE
        rtl

pumpw_entry:
        ENTER
        lda cvon
        beq @x
@w:     jsr pump
        lda cvon
        beq @x
        lda f:P_VCOUNT
        cmp vbl
        bcc @w
@x:     LEAVE
        rtl

; one poll: the beam moved -> the next sample
        .a8
        .i16
pump:   lda cvon
.ifdef CVXREST
        beq @r                  ; (CVXREST: @x is out of a branch's reach)
.else
        beq @x
.endif
        lda cvmus
        beq :+
        jmp mpump               ; the title music
:       lda pbusy               ; the main thread's poll and the VBI's: one at a time
.ifdef CVXREST
        bne @r
.else
        bne @x
.endif
        inc pbusy
        lda f:P_VCOUNT
        cmp cvlast
        beq @done
        pha
        sec
        sbc cvlast
        bcs :+
        clc
        adc vper                ; the beam wrapped
:       sta dl
        pla
        sta cvlast
        rep #$20
        .a16
        lda dl
        and #$00FF
        clc
        adc cvtk
        sta cvtk
        lda dl
        and #$00FF
        cmp #2
        bcc :+
        inc cvlate
:       inc cvwr
.ifdef CVXREST
        sep #$20
        .a8
        lda rlev
        bmi @pl                 ; at $80: the samples
        jsr rampup              ; below $80: one step of the ramp up, the sample waits
        bra @done
@r:     rts
@pl:    rep #$20
        .a16
.endif
        lda cvpos
        cmp cvend
        bcs @end
        tax
        inc cvpos
        sep #$20
        .a8
        lda a:pcm,x
        rep #$20
        .a16
        and #$00FF
        tax
        sep #$20
        .a8
        lda a:gtab,x
        jsr cvwrite
        bra @done
        .a16
@end:   sep #$20
        .a8
        stz cvon
        stz cvon + 1
        lda #$80                ; the Covox back to its rest level
        jsr cvwrite
.ifdef CVXREST
        lda #RHOLD              ; ... then down to $00 (the VBI), after the hold
        sta rhold
        lda #1
        tsb cvrf
.endif
@done:  stz pbusy
@x:     rts

.ifdef CVXREST
; one step of the ramp up (pump / mpump, A8 I16, DBR = $26; X lost): dl ticks passed (at most RCAP counted) -> rlev + ticks / RUPT,
; written to the four registers; at $80 CVX_RF bit 7 is cleared (the next poll plays the first sample)
        .a8
        .i16
rampup: lda dl
        cmp #RCAP
        bcc :+
        lda #RCAP
:       clc
        adc racc
        sta racc                ; (< RUPT + RCAP)
        lsr a
        lsr a                   ; / RUPT: whole levels
        .assert RUPT = 4, error, "cvx.s rampup: the shifts assume RUPT = 4"
        clc
        adc rlev
        cmp #$80
        bcc :+
        lda #$80
:       sta rlev
        lda racc
        and #RUPT - 1
        sta racc
        lda rlev
        bpl :+
        lda #$80
        trb cvrf                ; the ramp up is done
        lda rlev
:       jmp cvwrite

; cvx_rvbi (snd.s vbi_entry, while CVX_RF bit 0 is set): one VBI of the ramp down
        .a8
        .i16
rvbi_e: ENTER
        lda pbusy               ; a main-thread poll is writing the registers: the next VBI
        bne @x
        lda cvon
        bne @x                  ; a sound / song plays (its start cleared bit 0 already)
        rep #$20
        .a16
        lda cvbase
        sep #$20
        .a8
        beq @end                ; no Covox chosen: nothing to write
        lda rhold
        beq @dn
        dec rhold
        bra @x
@dn:    lda rlev
        sec
        sbc #RSTEP
        bcs :+
        lda #0
:       sta rlev
        jsr cvwrite
        lda rlev
        bne @x
@end:   lda #1
        trb cvrf                ; at $00: done
@x:     LEAVE
        rtl
        .a8                     ; (LEAVE ends in .a16)
        .i16

; the end of a song (cvm_stop, mpump): the registers to $80 as before (unless a ramp up was still running: from where it is), then
; the ramp down from the VBI at once
rstop:  lda #$80
        trb cvrf
        lda rlev
        bpl :+
        jsr rest4
:       stz rhold
        lda #1
        tsb cvrf
        rts
.endif

; A -> the Covox's four registers (DBR = 0, 16-bit absolute: the I/O page; the rest of the code runs with DBR = $26)
        .a8
        .i16
cvwrite:
        ldx cvbase
        phb
        pea 0
        plb
        plb
        sta a:0,x
        sta a:1,x
        sta a:2,x
        sta a:3,x
        plb
        rts


; ================================================================== music mode
        .a8
        .i16
mx:     LEAVE
        rtl
        .a8                     ; (LEAVE ends in .a16)
        .i16

cvm_start_e:
        ENTER                   ; A = the base index
        rep #$20
        .a16
        and #$00FF
        asl a
        tax
        lda cvbases,x
        sta cvbase
        ldx #0
@r:     lda cvbase              ; register of channel c = base + regofs[c]
        clc
        adc regofs,x
        sta cvmreg,x
        lda #0
        sta mact,x
        sta ppend,x
        inx
        inx
        cpx #8
        bne @r
        stz cvwr
        stz cvtk
        stz cvlate
        sep #$20
        .a8
        lda f:SET_HW_NTSC
        bne @ntsc
        lda #156
        ldx #118
        bra @pv
@ntsc:  lda #131
        ldx #114
@pv:    sta vper
        txa
        sta vbl
.ifdef CVXREST
        lda #1
        trb cvrf                ; no ramp down now
        lda rlev
        bpl @rup
        jsr rest4               ; at $80 already (e.g. right after the briefing): as before
        bra @r2
@rup:   stz racc                ; below $80: mpump ramps up first, music.s holds the song meanwhile (CVX_RF bit 7)
        lda #$80
        tsb cvrf
@r2:
.else
        jsr rest4               ; (the tables: built at boot, a changed SET_CVOL is rebuilt by mpump's slices)
.endif
        stz pbusy
        lda f:P_VCOUNT
        sta cvlast
        lda #1
        sta cvmus
        sta cvon
        stz cvon + 1
        sta f:CVMON
        jmp mx

cvm_stop_e:
        ENTER
        lda cvmus
        bne :+
        jmp mx
:       lda #0
        sta f:CVMON
        stz cvmus
        stz cvon
        stz cvon + 1
        rep #$20
        .a16
        ldx #0
        lda #0
@c:     sta mact,x
        sta ppend,x
        inx
        inx
        cpx #8
        bne @c
        sep #$20
        .a8
.ifdef CVXREST
        jsr rstop               ; $80, then the ramp down
.else
        jsr rest4
.endif
        jmp mx

cvm_event_e:
        ENTER                   ; A = the event byte, Y = sample id | level << 8
        sta ev
        sty targ
        lda cvmus
        bne :+
        jmp mx
:       rep #$20
        .a16
        lda ev
        and #3
        asl a
        tax                     ; X = ch * 2
        sep #$20
        .a8
        lda ev
        and #$0C
        beq @trig
        cmp #4
        beq @lvl
        lda #3                  ; stop
        sta ppend,x
        bra @ap
@lvl:   lda targ
        and #15
        sta ppl,x
        lda ppend,x
        bne @ap                 ; (a queued trigger gets the new level, a queued stop stays)
        lda #2
        sta ppend,x
        bra @ap
@trig:  rep #$20
        .a16
        lda targ
        and #$00FF
        asl a
        asl a
        tay
        lda cvm_sid,y
        sta pps,x
        lda cvm_sid + 2,y
        sta ppe,x
        sep #$20
        .a8
        lda targ + 1
        and #15
        sta ppl,x
        lda #1
        sta ppend,x
@ap:    lda pbusy               ; a poll is running (the main thread's, this is the VBI): it applies the queue at its end
        beq :+
        jmp mx
:       inc pbusy
        jsr mapply
        stz pbusy
        jmp mx

; the queued events -> the channels
        .a8
        .i16
mapply: ldx #0
@a:     lda ppend,x
        beq @n
        stz ppend,x
        cmp #1
        beq @t
        cmp #2
        beq @l
        stz mact,x              ; stop: the channel at rest
        lda #$80
        ldy cvmreg,x
        jsr put
        bra @n
@t:     rep #$20
        .a16
        lda pps,x
        sta mpos,x
        lda ppe,x
        sta mend,x
        lda ppl,x
        and #15
        xba
        clc
        adc #mtab
        sta mtp,x
        sep #$20
        .a8
        lda #1
        sta mact,x
        bra @n
@l:     rep #$20
        .a16
        lda ppl,x
        and #15
        xba
        clc
        adc #mtab
        sta mtp,x
        sep #$20
        .a8
@n:     inx
        inx
        cpx #8
        bne @a
        rts

; A -> the register at the address in Y (DBR = 0, 16-bit absolute: the I/O page)
        .a8
        .i16
put:    phb
        pea 0
        plb
        plb
        sta a:0,y
        plb
        rts

; all four registers to the rest level
        .a8
        .i16
rest4:  ldx #0
@l:     lda #$80
        ldy cvmreg,x
        jsr put
        inx
        inx
        cpx #8
        bne @l
        rts

; one poll of the music: the beam moved -> the next sample of every playing channel
        .a8
        .i16
mpump:  lda pbusy
        beq :+
        rts                     ; (a poll is running)
:       inc pbusy
        jsr bcheck              ; the volume was changed on the options page: the tables are rebuilt a slice a poll
        lda f:P_VCOUNT
        cmp cvlast
.ifdef CVXREST
        bne :+                  ; (CVXREST: @done is out of a branch's reach)
        jmp @done
:
.else
        beq @done
.endif
        pha
        sec
        sbc cvlast
        bcs :+
        clc
        adc vper                ; the beam wrapped
:       sta dl
        pla
        sta cvlast
        rep #$20
        .a16
        lda dl
        and #$00FF
        clc
        adc cvtk
        sta cvtk
        lda dl
        and #$00FF
        cmp #2
        bcc :+
        inc cvlate
:       inc cvwr
        sep #$20
        .a8
.ifdef CVXREST
        lda rlev
        bmi @pl                 ; at $80: the channels
        jsr rampup              ; below $80: one step of the ramp up (no tick of the song runs meanwhile: music.s holds it)
        bra @done
@pl:
.endif
        ldx #0
@ch:    lda mact,x
        beq @nx
        rep #$20
        .a16
        lda mpos,x
        cmp mend,x
        bcs @end
        tay
        inc a
        sta mpos,x
        lda a:0,y               ; the sample (signed byte)
        and #$00FF
        clc
        adc mtp,x
        tay
        sep #$20
        .a8
        lda a:0,y               ; its level's output byte
        ldy cvmreg,x
        jsr put
        bra @nx
        .a16
@end:   sep #$20
        .a8
        stz mact,x              ; the sample is over: the channel back to rest
        lda #$80
        ldy cvmreg,x
        jsr put
@nx:    inx
        inx
        cpx #8
        bne @ch
        jsr mapply              ; the events the VBI queued meanwhile
@done:  lda cvmus
        bne :+
.ifdef CVXREST
        jsr rstop               ; stopped meanwhile (cvm_stop in the VBI): the registers back to rest, then the ramp down
.else
        jsr rest4               ; stopped meanwhile (cvm_stop in the VBI): the registers back to rest
.endif
:       stz pbusy
@x:     rts

; mtab: 16 levels x 256 bytes, index level * 256 + (signed sample as a byte): $80 + (s G >> 8), G = cvm_gl[CVOL * 16 + level] (0..256).
; Built by slices (bslice builds up to bsz entries of the level being built; one level = 129 entries, ~1 ms) so that no poll / VBI ever
; spends more than ~120 us on it.  State: bt = the CVOL being built (target), blv = the next level * 2 (32 = all done), bcnt = the next
; entry of that level, bacc = its running sum j * G.  cvbuilt = the target of the last COMPLETE build ($FF: none).
BSLICE = 8
        .a8
        .i16
; the options page changed SET_CVOL (or nothing is pending): restart / continue the build by one slice
bcheck: lda f:SET_CVOL
        and #15
        cmp bt
        beq @same
        sta bt                  ; a new target: start again at level 0 (the tables built so far keep playing until each level is redone)
        rep #$20
        .a16
        stz blv
        stz bcnt
        stz bacc
        sep #$20
        .a8
@same:  rep #$20
        .a16
        lda blv
        cmp #32
        sep #$20
        .a8
        bcs @x                  ; nothing pending
        lda #BSLICE
        sta bsz
        jmp bslice              ; (its rts returns to bcheck's caller)
@x:     rts

; cvm_build: all 16 levels for the current SET_CVOL, now (outside any interrupt: snd_init)
cvm_build_e:
        ENTER
        lda f:SET_CVOL
        and #15
        sta bt
        rep #$20
        .a16
        stz blv
        stz bcnt
        stz bacc
        sep #$20
        .a8
        lda #129
        sta bsz                 ; a whole level a call
@l:     jsr bslice
        rep #$20
        .a16
        lda blv
        cmp #32
        sep #$20
        .a8
        bcc @l
        jmp mx

; one slice: up to bsz entries of level blv / 2 from entry bcnt (the old buildmtab's loop body, resumable)
        .a8
        .i16
bslice: rep #$20
        .a16
        lda bt
        and #$00FF
        asl a
        asl a
        asl a
        asl a
        asl a                   ; * 32: the row of 16 words in cvm_gl
        clc
        adc blv
        tax
        lda cvm_gl,x
        sta gv                  ; G
        lda blv                 ; this level's table: mtab + level * 256 = mtab + lv * 128
        xba
        and #$FF00
        lsr a
        clc
        adc #mtab
        sta tp
        clc
        adc bcnt
        tax                     ; X: the positive side (+ j), Y: the mirror (256 - j)
        lda tp
        clc
        adc #256
        sec
        sbc bcnt
        tay
        lda bacc
        sta acc
        lda bcnt
        sta cnt
        sep #$20
        .a8
        lda bsz
        sta bsl
@j:     rep #$20
        .a16
        lda acc
        xba
        and #$00FF              ; v = (j G) >> 8
        sep #$20
        .a8
        sta q8
        lda cnt
        cmp #128
        bcs @np                 ; (j = 128 only has the negative side)
        lda #$80
        clc
        adc q8
        sta a:0,x
@np:    lda cnt
        beq @nn                 ; (j = 0: the mirror would be the next level's first entry)
        lda #$80
        sec
        sbc q8
        sta a:0,y
@nn:    rep #$20
        .a16
        lda acc
        clc
        adc gv
        sta acc
        inx
        dey
        inc cnt
        lda cnt
        cmp #129
        sep #$20
        .a8
        beq @lv                 ; the level is done
        dec bsl
        bne @j
        rep #$20                ; the slice is done: keep the state
        .a16
        lda acc
        sta bacc
        lda cnt
        sta bcnt
        sep #$20
        .a8
        rts
@lv:    rep #$20
        .a16
        stz bcnt
        stz bacc
        lda blv
        clc
        adc #2
        sta blv
        cmp #32
        sep #$20
        .a8
        bcc @x
        lda bt                  ; all 16 levels: the tables belong to bt now
        sta cvbuilt
@x:     rts

        .include "build/cvx.inc"                ; the sound ids (CVX_*) and cvxtab
gtab:   .res 256                        ; sample byte (signed) -> Covox byte, for the volume of the sound that is playing
mtab:   .res 4096                       ; music: 16 level tables of 256 bytes (buildmtab)
        .include "build/cvm.inc"                ; the music's sample table cvm_sid and the volume table cvm_gl (mkmusic.py)
pcm:    .incbin "build/cvx.pcm"
cvmpcm: .incbin "build/cvm.pcm"
