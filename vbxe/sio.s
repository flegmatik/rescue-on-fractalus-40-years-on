; sio.s - the scores file (O5 + H3, item 9): polled SIO to D1: / D2:, the options record and the Hall of Fame table.  RAM bank $29 (linear $290000).
;
; One module for boot (launch_side.s: HOF_LOAD, I set, before the OS-less game starts) and for run time (the options page's SAVE inside the
; VBI: HOF_SAVE).  The SIO is the polled one of launch_side.s's DISKTEST (tested on the real machine by the user's disktest carts; same timing
; approach): POKEY at 19200 baud (AUDCTL $28, AUDF3 / AUDF4 = $28 / $00), the command line is PIA CB2 (PBCTL $D303: $34 low = asserted, $3C
; high), IRQST polled with only the serial-input bit enabled and the CPU's I flag set (no IRQ is ever taken), sent bytes paced by
; 10 VCOUNT ticks, every timeout counted in VCOUNT ticks (one tick = 2 scan lines = 129 us, CPU-speed independent).
; Item 9 step 3 (HSIO): after the FujiNet loader the drive stays at its HSIO speed; the loader hands its divisors over (HOF_DIV / HOF_CDIV,
; sio.inc), every session starts at the last working one and alternates with 40 after a silent NO ACK (sio_begin / swspd); bytes are paced 4
; ticks below divisor 26, the command line goes high 1.27 ms after the checksum's write at every speed (divn, as fuji.s).  The cart: 19200 as before.
;
; The OS's SIOV / DSKINV is not used (the cart is entered before the OS init: no page-2 serial vectors; the game runs on its own IRQ).
; Bank-0 I/O goes through DBR 0 + 16-bit absolute addressing (LDIO / STIO, the form snd.s and music.s use for the POKEYs); the module's own
; variables are absolute with DBR = $29 (every entry does phk / plb).  No direct page is used.
;
; The data (item 9): the file RFSCORES.DAT on a single-density DOS 2 disk in D1: or D2: (D2: = the FujiNet boot's data disk; mkhof.py
; --disk makes a fresh one, --convert one from an old raw-sector scores disk, whose format 1 is no longer read).  187 bytes, format 2:
;   +0..+7 "RFSCORES", +8 version 2, +9 0, +10..+25 the options record (settings.inc SET_SAVE_LEN bytes from SET_BASE), +26..+185 the table
;   (10 x 16, mkhof.py's entry format), +186 checksum over +0..+185 = 8-bit sum with end-around carry (the SIO frame's), seeded $A5.
; DOS 2 (Mapping the Atari; mkhof.py checks it against Altirra's DOS 2 disk): directory sectors 361-368, 8 x 16-byte entries (+0 flag: $00
; never used = the end, bit 7 deleted, bit 6 in use; +3/+4 start sector; +5..+12 name, +13..+15 extension); a data sector holds +0..+124 data,
; +125 = file number << 2 | next sector >> 8, +126 next sector low, +127 the data bytes in it (file number = the entry's index 0..63).
; find: unit 1, then 2: the directory, then the chain until 187 bytes are in (at most 8 sectors, numbers 1..1023, file numbers checked).  A
; unit without ACK is skipped; one that answers but fails a read (a double-density disk sends 256 bytes) is drained (the line silent for 51 ms)
; and skipped.  Writes (SAVE: the record, HOF_WRITE: the table) go back into the sectors the find just read, link bytes as they were: the VTOC
; and the directory are never written.  A file of ours whose content is bad (magic / version / checksum) is rewritten whole.
        .p816
        .smart -
        .include "settings.inc"
        .include "sio.inc"

; ----------------------------------------------------------------- hardware (bank 0)
SKCTLW   = $D20F
SKREST   = $D20A
SEROUT   = $D20D
SERIN    = $D20D
IRQEN    = $D20E
IRQST    = $D20E
STIMER   = $D209
AUDF2    = $D202
AUDC2    = $D203
AUDF3    = $D204
AUDF4    = $D206
AUDC3    = $D205
AUDC4    = $D207
AUDCTLW  = $D208
PBCTL    = $D303
VCOUNT   = $D40B
G_E7     = $0000E7              ; the game's tune flag (non-zero while a tune plays)
CVM_BUILD = $26001C             ; cvx.s: all Covox volume tables for the current SET_CVOL

CSSEED   = $A5
FLEN     = 187                  ; the file's bytes (format 2)
FVER     = 2
F_REC    = 10                   ; the options record in the file
F_TAB    = 26                   ; the table
F_SUM    = 186
MAXFS    = 8                    ; sectors a chain may have before it counts as foreign
DIR0     = 361                  ; DOS 2 directory: sectors 361..368
DRNQ     = 400                  ; drain: the line must be silent this long (51 ms)
DRNMAX   = 3900                 ; drain: give up after 0.5 s
ACKTMO   = 1000                 ; ticks (129 ms; the OS waits 16 ms at most)
CMPTMO   = 15000                ; ticks (1.9 s: a read with the drive's spin-up; a write + verify)
BYTETMO  = 2000
WACKTMO  = 6000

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
; entry / exit: A8 X16 on entry (the callers' contract), DBR = $29, I set; A returned by the entry, X / Y / DBR / the flags restored
.macro ENTER
        php
        rep #$10
        .i16
        phx
        phy
        phb
        phk
        plb
        sep #$20
        .a8
        sei
.endmacro
.macro LEAVE
        rep #$10
        .i16
        plb
        ply
        plx
        plp
.endmacro
.macro LDY8 v                   ; Y = the byte v (A changed)
        rep #$20
        .a16
        lda v
        and #$00FF
        tay
        sep #$20
        .a8
.endmacro
.macro SETTMO n
        lda #<(n)
        sta tmo
        lda #>(n)
        sta tmo+1
.endmacro

        .segment "SIO"
        jml $290000 + sio_read_e        ; $290000
        jml $290000 + sio_write_e       ; $290004
        jml $290000 + sio_status_e      ; $290008
        jml $290000 + hof_load_e        ; $29000C
        jml $290000 + hof_save_e        ; $290010
        jml $290000 + hof_rank_e        ; $290014
        jml $290000 + hof_insert_e      ; $290018
        jml $290000 + hof_write_e       ; $29001C
hstate: .byte 0                         ; $290020
herr:   .byte 0                         ; $290021
hdrv:   .res 4                          ; $290022
hunit:  .byte 0                         ; $290026: HOF_UNIT, the unit the file was found on (0 none)
        .assert hstate = HOF_STATE & $FFFF, error, "sio.inc HOF_STATE"
        .assert herr = HOF_ERR & $FFFF, error, "sio.inc HOF_ERR"
        .assert hdrv = HOF_DRV & $FFFF, error, "sio.inc HOF_DRV"
        .assert hunit = HOF_UNIT & $FFFF, error, "sio.inc HOF_UNIT"
hdiv:   .byte 0                         ; $290027: HOF_DIV, the loader's HSIO divisor ($80 + d; 0 none: the cart)
hcdiv:  .byte 0                         ; $290028: HOF_CDIV, the divisor the drive last answered at ($80 + d; 0 none)
        .assert hdiv = HOF_DIV & $FFFF, error, "sio.inc HOF_DIV"
        .assert hcdiv = HOF_CDIV & $FFFF, error, "sio.inc HOF_CDIV"
        .res $30 - 41
hnew:   .res 16                         ; $290030: HOF_NEW, the entry to insert (H2)
        .assert hnew = HOF_NEW & $FFFF, error, "sio.inc HOF_NEW"
        .res $100 - $40
hoftab: .incbin "build/hof.bin"         ; $290100: the built-in seed (mkhof.py)
        .assert hoftab = HOF_TAB & $FFFF, error, "sio.inc HOF_TAB"
        .res $200 - $100 - 160
s1buf:  .res 128                        ; $290200: SIO_READ's buffer / the directory sectors
        .assert s1buf = HOF_BUF & $FFFF, error, "sio.inc HOF_BUF"
        .res 128
img:    .res FLEN                       ; $290300: the file's first 187 bytes (FLEN), as found / to be written
        .res 256 - FLEN
fsbuf:  .res 128 * MAXFS                ; $290400: the file's sectors as the find read them (link bytes kept for the write)
fsec:   .res 2 * MAXFS                  ; their numbers
fcnt:   .res MAXFS                      ; their data byte counts (1..125)

; ------------------------------------------------------------------ variables
dst:    .word 0                         ; where a read goes / a write comes from
src:    .word 0
cf:     .res 4                          ; the command frame: device, command, aux1, aux2
tmo:    .word 0                         ; timeout, ticks
vc:     .byte 0
txn:    .byte 0                         ; bytes to send
txtail: .byte 0                         ; ticks to wait after the checksum byte
rxcnt:  .byte 0                         ; bytes to receive (a command's data)
rxn:    .byte 0
cs:     .byte 0
scnt:   .byte 0
wm:     .byte 0
expb:    .byte 0
ebase:  .byte 0                         ; error code of "no byte" (the next is "wrong byte")
lastb:  .byte 0
lasterr: .byte 0
tn:     .byte 0
nk:     .byte 0
tries:  .byte 0                         ; attempts of a command (any error but "no ACK")
noackm: .byte 0                         ; attempts that may end in "no ACK"
rmode:  .byte 0                         ; 0 boot (POKEY back to the launcher's state), 1 run time (the game's state)
rv:     .byte 0
ri:     .byte 0                         ; H2: the row loops
rp:     .byte 0
unit:   .byte 1                         ; the command frame's drive: 1 = D1: ($31), 2 = D2: ($32)
ansd:   .byte 0                         ; find: a unit answered
dsec:   .word 0                         ; find: the directory sector
fno:    .byte 0                         ; find: the entry's file number (0..63)
nxt:    .word 0                         ; find: the chain's next sector
nfs:    .byte 0                         ; find: the file's sectors read (fsec / fcnt / fsbuf)
imgn:   .word 0                         ; bytes collected into img / written from it
ccnt:   .word 0                         ; the current sector's data byte count
dtot:   .word 0                         ; drain: the ticks left
hsdiv:  .byte 40                        ; this session's HSIO divisor (HOF_DIV's, else 40 = no alternative speed)
curdiv: .byte 40                        ; the divisor in use (AUDF3)
cmdn:   .word 81                        ; t64 units from the command frame's checksum write to the line release (divn)

magic:  .byte "RFSCORES"
fname:  .byte "RFSCORESDAT"             ; the directory entry's name + extension

        .a8
        .i16
; ================================================================== entries
sio_read_e:
        ENTER
        lda #1
        sta rmode
        sta unit                ; (the raw entries talk to D1:)
        lda #3
        sta tries
        lda #2
        sta noackm
        jsr sio_begin
        ldy #s1buf
        sty dst
        lda #$52
        jsr setcf
        lda #128
        sta rxcnt
        jsr rdcmd
        sta rv
        jsr sio_end
        lda rv
        LEAVE
        rtl

sio_write_e:
        ENTER
        lda #1
        sta rmode
        sta unit                ; (the raw entries talk to D1:)
        lda #3
        sta tries
        lda #2
        sta noackm
        jsr sio_begin
        ldy #s1buf
        sty src
        lda #$57
        jsr setcf
        jsr wrcmd
        sta rv
        jsr sio_end
        lda rv
        LEAVE
        rtl

sio_status_e:
        ENTER
        lda #1
        sta rmode
        sta unit                ; (the raw entries talk to D1:)
        lda #3
        sta tries
        lda #2
        sta noackm
        jsr sio_begin
        ldy #hdrv
        sty dst
        ldx #0
        lda #$53
        jsr setcf
        lda #4
        sta rxcnt
        jsr rdcmd
        sta rv
        jsr sio_end
        lda rv
        LEAVE
        rtl

; hof_load: boot.  One attempt when nobody answers (a boot without a drive stays short: the ACK wait is ~130 ms), two for other errors.
hof_load_e:
        ENTER
        stz rmode
        lda #2
        sta tries
        lda #1
        sta noackm
        jsr sio_begin
        jsr load_main
        jsr sio_end
        lda f:SET_CVOL          ; a loaded Covox volume: the volume tables are built for the old one (snd_init built them, boot only)
        cmp #15
        beq :+
        jsl CVM_BUILD
:       lda hstate
        LEAVE
        rtl

hof_save_e:
        ENTER
        lda #1
        sta rmode
        lda #3
        sta tries
        lda #2
        sta noackm
        jsr sio_begin
        jsr save_main
        sta rv
        jsr sio_end
        lda rv
        LEAVE
        rtl

; ---- H2: the Hall of Fame's new entry.  HOF_NEW (16 bytes, the table's entry format) is staged by the caller (ttl.s).
; hof_rank: A = the row it would take (0..9: below every entry with a score >= its own, so a tie goes under the older one), $FF = it does not
; qualify (score 0, or not above the table's lowest).  hof_insert: A = hof_rank's row ($FF / > 9: nothing): rows A..8 move down one, row 9 drops
; out, HOF_NEW goes to row A.  hof_write: the table to D1: (sectors 2 and 3 only; a blank disk is claimed as hof_save does it): A = 0 saved,
; 1 no disk, 2 foreign disk (nothing written), 3 error; HOF_STATE follows.
hof_rank_e:
        ENTER
        jsr rank_main
        LEAVE
        rtl

hof_insert_e:
        ENTER
        jsr insert_main
        LEAVE
        rtl

hof_write_e:
        ENTER
        lda #1
        sta rmode
        lda #3
        sta tries
        lda #2
        sta noackm
        jsr sio_begin
        jsr write_main
        sta rv
        jsr sio_end
        lda rv
        LEAVE
        rtl

; ================================================================== POKEY / PIA
; the SIO's setup: ch 3 + 4 joined as the 19200 baud clock, volumes 0 (silent), the command line released.  The other channels are not touched.
        .a8
        .i16
; Item 9 step 3: the speed.  hsdiv = HOF_DIV's divisor (else 40), curdiv = HOF_CDIV's (else hsdiv); with a real HSIO divisor (hsdiv != 40)
; a silent NO ACK switches curdiv between it and 40 (swspd), so "no ACK" gets 2 more attempts (the FujiNet itself toggles after 2 bad command
; frames: at most 3 attempts until both sides agree).  The cart (HOF_DIV 0): curdiv 40, AUDF3 $28, cmdn 81, noackm as the entry set it.
sio_begin:
        lda #40
        sta hsdiv
        lda hdiv
        jsr divok
        bcs :+
        sta hsdiv
:       lda hsdiv
        sta curdiv
        lda hcdiv
        jsr divok
        bcs :+
        sta curdiv
:       jsr divn
        lda hsdiv
        cmp #40
        beq :+
        inc noackm
        inc noackm
:       lda #0
        STIO AUDC2              ; channel 2 = the 15.6 us timer of t64 (silent while it runs)
        STIO AUDF2
        STIO AUDC3
        STIO AUDC4
        STIO STIMER
        lda #$28
        STIO AUDCTLW
        lda curdiv              ; (the cart: $28 as before)
        STIO AUDF3
        lda #0
        STIO AUDF4
        lda #$3C
        STIO PBCTL
        rts

; A = a HOF_DIV / HOF_CDIV byte: C clear and A = the divisor when it is $80 + 0..40, else C set
divok:  eor #$80
        cmp #41
        rts

; cmdn = t64 units (15.64 us) from the command frame's checksum SEROUT write to the line release: 81 (1.27 ms) at EVERY divisor, as fuji.s
; (variant B: 0.52 ms + 0.75 ms at 19200; at HSIO the same 1.27 ms is what the real FujiNet answered at index 3 and 6 in F2 / F3, so it
; is kept rather than a shorter byte time + 0.75 ms).  One place to change it: divn runs at every speed set.
divn:   rep #$20
        .a16
        lda #81
        sta cmdn
        sep #$20
        .a8
        rts

; a new divisor between two frames: AUDF3 = curdiv, AUDF4 0, STIMER restarts the counters (fuji.s setdiv).  Channel 2 (t64's timer, AUDF2 0,
; 64 kHz: AUDCTL $28 leaves bit 0 clear) does not depend on AUDF3 / AUDF4; STIMER only restarts its count, and t64 clears / re-enables its
; IRQST bit every round, so it keeps working.
setdiv: lda curdiv
        STIO AUDF3
        lda #0
        STIO AUDF4
        STIO STIMER
        jmp divn

; after a failed attempt, before the retry (fuji.s swspd): a silent drive (no ACK) or a wrong byte that is not a real NAK ('N') means it may
; listen at the other speed: curdiv hsdiv <-> 40.  Nothing to switch when hsdiv is 40 (the cart); any other error keeps the speed.
swspd:  lda lasterr
        cmp #1
        beq @sw
        cmp #2
        bne @x
        lda lastb
        cmp #$4E
        beq @x
@sw:    lda hsdiv
        cmp #40
        beq @x
        cmp curdiv
        bne @h                  ; at 40: back to hsdiv
        lda #40
@h:     sta curdiv
        jmp setdiv
@x:     rts

; a good command: HOF_CDIV = the divisor it went through at (the next session starts there)
okdiv:  lda curdiv
        ora #$80
        sta hcdiv
        rts

; back to what the callers expect.  Boot: the launcher's state (AUDCTL 0, IRQEN 0).  Run time (the options page inside the VBI): the game's
; (IRQEN $C0 = keyboard + break, as its own handler leaves it, $3D8C / $462C; AUDCTL $60 = its "stop" state, $6E95 / $7CC2 / $7FBD, or 0 while
; its tune plays, $6E3D: music.s writes all its POKEY registers every tick anyway, the game's sequencer every note); AUDF3 / 4 and AUDC3 / 4 = 0
; (the AUDC were 0 already: the next tick / note / sound sets what it needs).
        .a8
        .i16
sio_end:
        lda #0
        STIO AUDF2              ; (AUDC2 stays 0: the next music tick / note / sound sets both)
        STIO AUDC3
        STIO AUDC4
        STIO AUDF3
        STIO AUDF4
        lda rmode
        bne @rt
        lda #0
        STIO AUDCTLW
        lda #3
        STIO SKCTLW
        lda #$FF
        STIO SKREST
        lda #$3C
        STIO PBCTL
        lda #0
        STIO IRQEN
        rts
@rt:    LDIO G_E7
        beq :+
        lda #0
        bra :++
:       lda #$60
:       STIO AUDCTLW
        lda #3
        STIO SKCTLW
        lda #$FF
        STIO SKREST
        lda #$3C
        STIO PBCTL
        lda #$C0
        STIO IRQEN
        rts

; ================================================================== the polled SIO (launch_side.s disktest, native)
; scanline timer: one count per new VCOUNT value; C set when tmo ran out
        .a8
        .i16
tick:   LDIO VCOUNT
        cmp vc
        beq @no
        sta vc
        lda tmo
        ora tmo+1
        beq @expb
        lda tmo
        bne @d
        dec tmo+1
@d:     dec tmo
@no:    clc
        rts
@expb:   sec
        rts

; wait A ticks
dly:    sta tmo
        stz tmo+1
@l:     jsr tick
        bcc @l
        rts

; wait until IRQST bit(s) in A read 0 (pending), timeout in tmo; C = timeout
wait:   sta wm
@l:     LDIO IRQST
        and wm
        beq @ok
        jsr tick
        bcc @l
        rts
@ok:    clc
        rts

; send txn bytes from a:0,x plus the checksum, one byte at a time paced by the tick counter (see launch_side.s: the IRQST output flags are
; not trusted: a byte is 525 us, 10 ticks = 1.3 ms)
tx:     lda #$23
        STIO SKCTLW
        STIO SKREST
        stz cs
@b:     lda a:0,x
        STIO SEROUT
        clc
        adc cs
        adc #0                  ; end-around carry
        sta cs
        lda curdiv              ; item 9 step 3 (fuji.s tx): 4 ticks (>= 3 x 128.6 us) below divisor 26 (a byte at 25 takes ~361 us), else 10
        cmp #26
        lda #10
        bcs :+
        lda #4
:       jsr dly
        inx
        dec txn
        bne @b
        lda cs
        STIO SEROUT
        lda txtail
        bne @dt
        ldx cmdn                ; a command frame (txtail 0): cmdn x 15.6 us after the checksum's SEROUT write (divn: 81 = 1.27 ms at every
        jmp t64                 ; divisor, as fuji.s), then the caller releases the command line (variant B of DISKTEST=3: the real SUBCART
                                ; answered ACK only with this timing)
@dt:    jsr dly                 ; a data frame (txtail 6 = 0.65 - 0.77 ms): the receiver must be armed before the drive's ACK ($41, t4 >= 850 us)
        rts

; X x 15.6 us: POKEY channel 2 (AUDF2 = 0, 64 kHz clock: (AUDF2 + 1) / 63921 s per underflow) polled through IRQST bit 1 / IRQEN bit 1 (kb/06 "SIO and
; IRQ"); every round clears the latch and waits for the next underflow.  The timer runs since sio_begin's STIMER; STIMER is never written during a frame
; (it would restart the baud counters of channels 3 + 4 in the middle of a byte).  The poll gives up after 256 reads: no hang if the timer does not run.
t64:    lda #0
        STIO IRQEN
        lda #2
        STIO IRQEN
        ldy #256
@p:     LDIO IRQST
        and #2
        beq @g
        dey
        bne @p
@g:     dex
        bne t64
        rts

rxon:   lda #$13
        STIO SKCTLW
        STIO SKREST
rxre:   lda #0
        STIO IRQEN
        lda #$20
        STIO IRQEN              ; serial input ready
        rts

; one byte, timeout in tmo; C set = timeout, else A = the byte
rx:     lda #$20
        jsr wait
        bcs @r
        LDIO SERIN
        pha
        jsr rxre                ; reset the latch
        pla
        clc
@r:     rts

; a one-byte answer: A = the expected byte, tmo set, ebase = the error code when none arrives (+1 when it differs); A = error (0 ok)
ans:    sta expb
        jsr rx
        bcc @g
        lda ebase
        rts
@g:     sta lastb
        cmp expb
        beq @ok
        lda ebase
        inc a
        rts
@ok:    lda #0
        rts

; the command frame + the drive's ACK; A = error
frame:  lda #$34
        STIO PBCTL              ; command line asserted
        lda #16
        jsr dly
        stz txtail
        lda #4
        sta txn
        ldx #cf
        jsr tx                  ; (returns 0.75 ms after the checksum's stop bit)
        jsr rxon
        lda #$3C
        STIO PBCTL              ; command line released
        SETTMO ACKTMO
        lda #1
        sta ebase
        lda #$41
        jmp ans

; cf = device $30 + unit (D1: $31, D2: $32), A = command, X = aux1 (low) / aux2 (high)
setcf:  sta cf+1
        stx cf+2
        lda unit
        clc
        adc #$30
        sta cf
        rts

; one read-type transaction: cf set, rxcnt bytes to (dst); A = error (0 ok), flags set
rdone:  jsr frame
        bne @r
        SETTMO CMPTMO
        lda #3
        sta ebase
        lda #$43
        jsr ans
        bne @r
        stz cs
        ldx dst
        lda rxcnt
        sta rxn
@d:     SETTMO BYTETMO
        jsr rx
        bcs @to
        sta a:0,x
        clc
        adc cs
        adc #0
        sta cs
        inx
        dec rxn
        bne @d
        SETTMO BYTETMO
        jsr rx
        bcs @to
        cmp cs
        beq @r0
        lda #6
        rts
@to:    lda #5
        rts
@r0:    lda #0
@r:     rts

; with retries: `tries` attempts for every error but "no ACK", which ends after `noackm` attempts
rdcmd:  stz nk
        lda tries
        sta tn
@try:   jsr rdone
        beq @ok
        sta lasterr
        cmp #1
        bne @oth
        inc nk
        lda nk
        cmp noackm
        bcs @fail
        bra @again
@oth:   dec tn
        beq @fail
        jsr drain               ; the drive may still be sending (a 256-byte sector): let it finish before the next frame
@again: jsr swspd               ; (only before a retry: a unit that never answers ends at the speed it started with)
        lda #100
        jsr dly                 ; the line goes idle
        bra @try
@ok:    jsr okdiv
        lda #0
        bra @out
@fail:  lda lasterr
@out:   sta herr
        rts

; drain: reads and drops serial input until the line has been silent for DRNQ ticks (51 ms), at most DRNMAX ticks (0.5 s) in all.  After a
; failed read: a drive that answered may still be sending (a double-density sector is 256 bytes, the read takes 128).
drain:  jsr rxon
        SETTMO DRNQ
        lda #<DRNMAX
        sta dtot
        lda #>DRNMAX
        sta dtot+1
@l:     LDIO IRQST
        and #$20
        bne @nb
        LDIO SERIN              ; a byte: dropped, the silence starts again
        jsr rxre
        SETTMO DRNQ
@nb:    LDIO VCOUNT
        cmp vc
        beq @l
        sta vc
        rep #$20
        .a16
        dec dtot
        beq @x
        dec tmo
        beq @x
        sep #$20
        .a8
        bra @l
@x:     sep #$20
        .a8
        rts

; one write transaction ('W': write with verify): cf set, 128 bytes from (src); A = error
wrone:  jsr frame
        bne @r
        lda #16
        jsr dly
        ldx src
        lda #128
        sta txn
        lda #6
        sta txtail
        jsr tx
        jsr rxon                ; ACK of the data frame
        SETTMO WACKTMO
        lda #1
        sta ebase
        lda #$41
        jsr ans
        bne @r
        SETTMO CMPTMO           ; COMPLETE (write + verify)
        lda #3
        sta ebase
        lda #$43
        jmp ans
@r:     rts

wrcmd:  stz nk
        lda tries
        sta tn
@try:   jsr wrone
        beq @ok
        sta lasterr
        cmp #1
        bne @oth
        inc nk
        lda nk
        cmp noackm
        bcs @fail
        bra @again
@oth:   dec tn
        beq @fail
@again: jsr swspd
        lda #100
        jsr dly
        bra @try
@ok:    jsr okdiv
        lda #0
        bra @out
@fail:  lda lasterr
@out:   sta herr
        rts

; read sector X (128 bytes) to (dst), write sector X from (src); A = error, flags set
rdsec:  lda #$52
        jsr setcf
        lda #128
        sta rxcnt
        jmp rdcmd
wrsec:  lda #$57
        jsr setcf
        jmp wrcmd

; ================================================================== the scores file
; the checksum: A = seed, X = start, scnt = count (1..255) -> A
sumr:   clc
        adc a:0,x
        adc #0
        inx
        dec scnt
        bne sumr
        rts

; A = img's checksum over +0..+185
imgsum: lda #F_SUM
        sta scnt
        ldx #img
        lda #CSSEED
        jmp sumr

; C set: img is a good file (magic, version 2, checksum)
chkimg: ldx #0
@l:     lda img,x
        cmp magic,x
        bne @no
        inx
        cpx #8
        bne @l
        lda img+8
        cmp #FVER
        bne @no
        jsr imgsum
        cmp img+F_SUM
        bne @no
        sec
        rts
@no:    clc
        rts

; the options record: the settings block's saved part -> img +10
mkrec:  ldx #0
@l:     lda f:SET_BASE,x
        sta img+F_REC,x
        inx
        cpx #SET_SAVE_LEN
        bne @l
        rts

; the in-RAM table -> img +26
mktab:  ldx #0
@l:     lda hoftab,x
        sta img+F_TAB,x
        inx
        cpx #160
        bne @l
        rts

; a whole new image (a file of ours whose content was bad): magic, version, 0, the record, the table (the checksum: wrimg)
mkimg:  ldx #0
@m:     lda magic,x
        sta img,x
        inx
        cpx #8
        bne @m
        lda #FVER
        sta img+8
        stz img+9
        jsr mkrec
        jmp mktab

; img's record (a loaded file) -> the settings block, if it is ours (magic + version) and sane; a choice this machine lacks counts as AUTO
; (COVOX) / MONO (MUSIC) in RAM (hardware detection step 4)
applyrec:
        lda img+F_REC
        cmp #SET_MAGIC_V
        bne @x
        lda img+F_REC+1
        cmp #SET_VER_V
        bne @x
        lda img+F_REC+2         ; MUSIC 0..5
        cmp #6
        bcs @x
        lda img+F_REC+3         ; POKEY volume 0..15
        cmp #16
        bcs @x
        lda img+F_REC+4         ; Covox volume
        cmp #16
        bcs @x
        lda img+F_REC+5         ; COVOX 0..4
        cmp #5
        bcs @x
        ldx #0
@c:     lda img+F_REC,x
        sta f:SET_BASE,x
        inx
        cpx #SET_SAVE_LEN
        bne @c
        lda f:SET_COVOX         ; a choice this machine lacks (snd_init's SET_AVCOV: D280 without a PokeyMAX Covox where $D280 mirrors
        jsr avbit               ; POKEY 1, the VBXE's page) counts as AUTO in RAM; the disk keeps it until an explicit SAVE (opt.s)
        and f:SET_AVCOV
        bne :+
        lda #0
        sta f:SET_COVOX
:       lda f:SET_MUSIC         ; STEREO without a second POKEY (SET_AVMUS): MONO in RAM, the single POKEY song STEREO played there
        jsr avbit               ; anyway (and still POKEY music, not the Covox song AUTO may pick)
        and f:SET_AVMUS
        bne @x
        lda #MUS_MONO
        sta f:SET_MUSIC
@x:     rts

; A = a choice 0..7 -> A = 1 << A, its bit in the availability masks (settings.inc SET_AVCOV / SET_AVMUS); X changed
avbit:  rep #$20
        .a16
        and #$0007
        tax
        sep #$20
        .a8
        lda #1
@l:     dex
        bmi @k
        asl a
        bra @l
@k:     rts

; find: RFSCORES.DAT on unit 1, then unit 2.  A = 0 found (hunit = the unit, img = its first 187 bytes, nfs sectors in fsec / fcnt / fsbuf),
; 1 no unit answered, 2 the file is on no unit that answered (foreign); flags set.  `unit` is left on the unit of the file.
find:   stz ansd
        stz hunit
        lda #1
        sta unit
@u:     jsr find1
        beq @hit
        cmp #1
        beq @nx
        lda #1
        sta ansd
@nx:    inc unit
        lda unit
        cmp #3
        bcc @u
        lda ansd
        beq @na
        lda #2
        rts
@na:    lda #1
        rts
@hit:   lda unit
        sta hunit
        lda #0
        rts

; find1: the file on `unit`: A = 0 found, 1 the unit did not answer, 2 it answered (no file, a bad chain, a failed read); flags set
find1:  ldx #DIR0
        stx dsec
        stz fno
@ds:    ldy #s1buf
        sty dst
        ldx dsec
        jsr rdsec
        beq @rd
        cmp #3                  ; no ACK / NAK: no answer, unless an earlier sector was read
        bcs @drn
        ldx dsec
        cpx #DIR0
        bne @fo
        lda #1
        rts
@drn:   jsr drain               ; (it answered: whatever it still sends must be over before the next unit's frame)
@fo:    lda #2
        rts
@rd:    ldx #0                  ; X = the entry's offset in the sector
@e:     lda s1buf,x
        beq @fo                 ; never used: the end of the directory
        bmi @sk                 ; deleted
        and #$40
        beq @sk                 ; not in use
        phx
        ldy #0
@c:     lda s1buf+5,x
        cmp fname,y
        bne @ne
        inx
        iny
        cpy #11
        bne @c
        plx
        jmp chain
@ne:    plx
@sk:    inc fno
        rep #$20
        .a16
        txa
        clc
        adc #16
        tax
        sep #$20
        .a8
        cpx #128
        bne @e
        ldx dsec
        inx
        stx dsec
        cpx #DIR0 + 8
        bne @ds
        bra @fo

; the file's chain from the entry at s1buf + X: the sectors to fsbuf, their first 187 data bytes to img; A as find1
chain:  rep #$20
        .a16
        lda s1buf+3,x
        sta nxt
        stz imgn
        sep #$20
        .a8
        stz nfs
@s:     ldx nxt
        beq @fo                 ; the chain ended before 187 bytes
        cpx #1024
        bcs @fo
        lda nfs
        cmp #MAXFS
        bcs @fo
        rep #$20                ; Y = nfs * 2, dst = fsbuf + nfs * 128
        .a16
        and #$00FF
        asl a
        tay
        txa
        sta fsec,y
        tya
        asl a
        asl a
        asl a
        asl a
        asl a
        asl a
        clc
        adc #fsbuf
        sta dst
        sep #$20
        .a8
        jsr rdsec
        beq @rd
        cmp #3
        bcc @fo
        jsr drain
@fo:    lda #2
        rts
@rd:    ldx dst
        lda a:125,x             ; the file number
        lsr a
        lsr a
        cmp fno
        bne @fo
        lda a:127,x             ; the data bytes: 1..125
        beq @fo
        cmp #126
        bcs @fo
        sta ccnt
        stz ccnt+1
        LDY8 nfs
        lda ccnt
        sta fcnt,y
        lda a:125,x             ; the next sector
        and #3
        xba
        lda a:126,x
        rep #$20
        .a16
        sta nxt
        txa
        clc
        adc ccnt
        sta ccnt                ; the end of this sector's data
        sep #$20
        .a8
        inc nfs
        ldy imgn
@cp:    cpx ccnt
        beq @nx
        lda a:0,x
        sta img,y
        inx
        iny
        cpy #FLEN
        bcc @cp
@nx:    sty imgn
        cpy #FLEN
        bcs @in
        jmp @s
@in:    lda #0                  ; 187 bytes are in
        rts

; img back into the file: the checksum, then each sector of the find with its data bytes from img (link bytes as read); A = 0 ok, 3 error
wrimg:  jsr imgsum
        sta img+F_SUM
        stz rp                  ; the sector
        ldy #0
        sty imgn
@s:     rep #$20                ; X = fsbuf + rp * 128, ccnt = its end
        .a16
        lda rp
        and #$00FF
        asl a
        asl a
        asl a
        asl a
        asl a
        asl a
        asl a
        clc
        adc #fsbuf
        sta src
        tax
        sep #$20
        .a8
        LDY8 rp
        lda fcnt,y
        sta ccnt
        stz ccnt+1
        rep #$20
        .a16
        txa
        clc
        adc ccnt
        sta ccnt
        sep #$20
        .a8
        ldy imgn
@cp:    cpx ccnt
        beq @w
        lda img,y
        sta a:0,x
        inx
        iny
        cpy #FLEN
        bcc @cp
@w:     sty imgn
        rep #$20
        .a16
        lda rp
        and #$00FF
        asl a
        tay
        lda fsec,y
        tax
        sep #$20
        .a8
        jsr wrsec
        bne @err
        inc rp
        lda rp
        cmp nfs
        bcc @s
        lda #0
        rts
@err:   lda #3
        rts

; boot: the find -> hstate; a good file: the settings record and the table are taken over
load_main:
        jsr find
        beq @f
        cmp #1
        bne @fo
        lda #HOF_NOANS
        sta hstate
        rts
@fo:    lda #HOF_FOREIGN
        sta hstate
        rts
@f:     jsr chkimg
        bcs @good
        lda #HOF_ERROR          ; ours but damaged: defaults, the built-in table (SAVE / HOF_WRITE rewrite it)
        sta hstate
        rts
@good:  jsr applyrec
        ldx #0
@cp:    lda img+F_TAB,x
        sta hoftab,x
        inx
        cpx #160
        bne @cp
        lda #HOF_DISK
        sta hstate
        rts

; SAVE / HOF_WRITE: the find again (the disk may have been swapped), hstate, A = 1 no disk / 2 foreign, or 0 found; flags set
wfind:  jsr find
        beq @x
        cmp #1
        bne @fo
        lda #HOF_NOANS
        sta hstate
        lda #1
        rts
@fo:    lda #HOF_FOREIGN
        sta hstate
        lda #2
@x:     rts

; SAVE: A = 0 saved, 1 no disk, 2 foreign, 3 error.  A good file: only its record changes; a bad one: rewritten whole
save_main:
        jsr wfind
        bne @r
        jsr chkimg
        bcs @ok
        jsr mkimg
        bra @w
@ok:    jsr mkrec
@w:     jsr wrimg
        bne @r
        lda #HOF_DISK
        sta hstate
        lda #0
@r:     rts

; ---- H2 routines
; the row HOF_NEW takes: A = 0..9, $FF none
rank_main:
        lda hnew+8
        ora hnew+9
        ora hnew+10
        beq @no                 ; score 0 never qualifies (an empty slot has score 0)
        ldx #0
        stz ri
@e:     lda hoftab+8,x
        cmp hnew+8
        bne @c
        lda hoftab+9,x
        cmp hnew+9
        bne @c
        lda hoftab+10,x
        cmp hnew+10
@c:     bcc @yes                ; the entry's score is below the new one (equal: the new one goes under it)
        rep #$20
        .a16
        txa
        clc
        adc #16
        tax
        sep #$20
        .a8
        inc ri
        lda ri
        cmp #10
        bcc @e
@no:    lda #$FF
        rts
@yes:   lda ri
        rts

; A = the row (rank_main's result)
insert_main:
        sta rp
        cmp #10
        bcs @x
        lda #8
        sta ri
@s:     lda ri                  ; rows 8 .. rp one down (row 9 is lost)
        cmp rp
        bcc @in
        rep #$20
        .a16
        lda ri
        and #$00FF
        asl a
        asl a
        asl a
        asl a
        tax
        sep #$20
        .a8
        ldy #16
@m:     lda hoftab,x
        sta hoftab+16,x
        inx
        dey
        bne @m
        dec ri
        bpl @s
@in:    rep #$20
        .a16
        lda rp
        and #$00FF
        asl a
        asl a
        asl a
        asl a
        tax
        sep #$20
        .a8
        ldy #0
@n:     lda hnew,y
        sta hoftab,x
        inx
        iny
        cpy #16
        bne @n
@x:     rts

; the table to the file: a good file: only its table changes; a bad one: rewritten whole; A and hstate as save_main
write_main:
        jsr wfind
        bne @r
        jsr chkimg
        bcs @ok
        jsr mkimg
        bra @w
@ok:    jsr mktab
@w:     jsr wrimg
        bne @r
        lda #HOF_DISK
        sta hstate
        lda #0
@r:     rts
