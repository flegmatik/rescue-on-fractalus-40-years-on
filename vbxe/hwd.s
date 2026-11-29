; hwd.s - the hardware detection at boot (RAM bank $30, linear $300000): step 1 of the detection plan (PROJECT.md "hardware detection
; at boot"): detect once, store the results, show them on a plain ANTIC screen, stop politely when the game cannot run.
;
; Called by the launcher (launch_side.s) as its FIRST native call, right after its I/O init and before snd_init: `jsl $300000`, native,
; I set, NMIEN 0, ANTIC DMA off (the cart boot / the FujiNet loader left the screen black), the OS never initialised (diagnostic cart).
;
; Detection (the Antonia turbo off meanwhile, as snd.s did: the PokeyMAX registers read wrong at 14 MHz; CONF1 restored before the
; screen):
;   Rapidus    first, reads only: the core ID at $FF0000 (hw.inc RAPIDCHK) -> HW_ACCEL = 1, and CONF1 is then never read or written
;   high RAM   write / read-back / restore of HW_HITEST ($5FFFF0, no unit's destination) -> HW_HIRAM
;   VBXE       CORE_VERSION at $D640, then $D740: $10 FX / $11 GTIA emu (docs/kb/10-vbxe.md "Core detection"); an FX core counts
;              only with (MINOR_REVISION & $70) = $20 (the 1.2x family) and a MEMAC_BANK_SEL ($Dx5F) write / read-back / restore
;              -> HW_VPAGE / HW_VCORE / HW_VMINOR / HW_VSTAT.  vbxprobe (moved from snd.s, unchanged) still fills SET_HW_VBX by the
;              old $1x / $2x rule, so every reader of the settings block sees what it saw before.
;   PAL / NTSC, PokeyMAX (ID / MODE / CAPABILITY / RESTRICT / version), second POKEY (PokeyMAX or probe2): moved from snd.s snd_init
;              verbatim -> SET_HW_ID .. SET_HW_VER (settings.inc), filled exactly as before; snd_init only writes the defaults now.
;   $D280      a POKEY 1 shadow?  $D28A read 8 times: changing like RANDOM = POKEY 1 there -> HW_MIRR (nothing written).
;   Covox      the PokeyMAX Covox read-back ($55 / $AA at $D280, docs/kb/12-pokeymax.md step 4) when the PokeyMAX says CAPABILITY
;              COVOX and RESTRICT bit 4; $D280 restored -> HW_CVXRB (cross-check only: SET_HW_COVOX keeps the register rule).
;              A standalone Covox ($D280 / $D600 / $D700) is write-only: not detectable, not probed.
;
; The VBXE at $D740 (step 2): every unit is assembled for $D640 (vbxe.inc VBPAGE = $D6).  When the VBXE is usable at $D740, vreloc
; stores $D7 at every address of build/vbreloc.bin (mkreloc.py: each VBXE register operand's high byte in every unit's destination,
; the launcher's own code and its hook0 / tbd copies included) before the summary; all of them run only after this returns.  Stores,
; never increments: a second run is harmless.  At $D640 nothing is touched.
;
; The screen (every boot, the mockup analysis/cockpit-redesign/mock14.py): ANTIC modes 7 / 6, the ROM font (CHBASE $E0), the
; display list at $0B00 and the screen at $0C00 in bank 0 (nothing reads those pages before the game's own copy of bank 0 replaces
; them; the launcher's DISKTEST screen used them too), colours written by polling the beam (see `screen`), no VBXE use (it works on
; every configuration).  The summary stays ~3 s (frames: 150 PAL / 180 NTSC); START, fire or a key skips it (a press counts after a
; release, as intro.s); then DMACTL 0, the colours black, IRQEN 0, as the launcher had them, and RTL.  A stop (HW_STOP non-zero):
; the same screen with the problem row's value MISSING and its reason in red, "GAME CANNOT START", and the CPU halts here (the
; colour program still runs every frame; no game start).
;
; Entry (JSL, any register widths; everything is kept, the flags too):
;   $300000 hwd_run
        .p816
        .smart -
        .include "settings.inc"
        .include "hw.inc"

; ----------------------------------------------------------------- hardware (docs/kb)
P_PAL     = $00D014             ; GTIA PAL: bits 1-3 are 0 on PAL
P_CONSOL  = $00D01F
P_TRIG0   = $00D010
P_VCOUNT  = $00D40B
DMACTL    = $00D400
CHACTL    = $00D401
DLISTL    = $00D402
CHBASE    = $00D409
COLPF0    = $00D016
COLPF1    = $00D017
COLPF2    = $00D018
COLPF3    = $00D019
WSYNC     = $00D40A
COLBK     = $00D01A
PRIOR     = $00D01B
GRACTL    = $00D01D
GTIA0     = $00D000             ; HPOSP0..GRAFM ($D000..$D011): written 0 (no stray players / missiles on the text screen)
P_ID      = $00D20C             ; read: 1 = PokeyMAX; write $3F: map the config bank at $D210
C_MODE    = $00D210
C_CAP     = $00D211
C_VER     = $00D214
C_RES     = $00D217
SKSTAT    = $D20F               ; (POKEY: DBR 0 + absolute, LDIO / STIO)
IRQST     = $D20E
IRQEN     = $D20E
CONF1     = $FFF001             ; Antonia 2: b7 TURBO

DL        = $000B00             ; the display list (39 bytes)
SCR       = $000C00             ; 15 lines x 20 screen codes ($0C00..$0D2B)
SCR_N     = 15 * 20
VB_LINE   = 124                 ; the frame's mark (scan line 248: below the picture, PAL and NTSC; as intro.s)
SUM_PAL   = 150                 ; the summary: ~3 s
SUM_NTSC  = 180
SYNC_V    = 17                  ; prog: VCOUNT below this = the frame's top (lines 0..33; the first change is at line 36)

        .segment "HWD"
        jml $300000 + hwd_run   ; $300000
sig:    .byte "HWD1"            ; $300004 (HWD_SIG): the launcher compares it before the jsl
        .res 8                  ; $300008..$30000F: free
; the result block (hw.inc): labels, not equates (an equate below $100 would assemble as direct page; DBR = $30 here)
hcpu:   .res 1
hvpage: .res 1
hvcore: .res 1
hvminor: .res 1
hvstat: .res 1
hhiram: .res 1
hmirr:  .res 1
hcvxrb: .res 1
hconf1: .res 1
hstop:  .res 1
hpmode: .res 1
haccel: .res 1
        .res 4
        .assert sig = HWD_SIG & $FFFF, error, "hw.inc HWD_SIG"
        .assert hcpu = HW_CPU & $FFFF, error, "hw.inc HW_CPU"
        .assert hvpage = HW_VPAGE & $FFFF, error, "hw.inc HW_VPAGE"
        .assert hvcore = HW_VCORE & $FFFF, error, "hw.inc HW_VCORE"
        .assert hvminor = HW_VMINOR & $FFFF, error, "hw.inc HW_VMINOR"
        .assert hvstat = HW_VSTAT & $FFFF, error, "hw.inc HW_VSTAT"
        .assert hhiram = HW_HIRAM & $FFFF, error, "hw.inc HW_HIRAM"
        .assert hmirr = HW_MIRR & $FFFF, error, "hw.inc HW_MIRR"
        .assert hcvxrb = HW_CVXRB & $FFFF, error, "hw.inc HW_CVXRB"
        .assert hconf1 = HW_CONF1 & $FFFF, error, "hw.inc HW_CONF1"
        .assert hstop = HW_STOP & $FFFF, error, "hw.inc HW_STOP"
        .assert hpmode = HW_PMODE & $FFFF, error, "hw.inc HW_PMODE"
        .assert haccel = HW_ACCEL & $FFFF, error, "hw.inc HW_ACCEL"
        .assert HW_RESV = HW_ACCEL + 1, error, "hw.inc HW_RESV"
        .assert * = (HW_BASE & $FFFF) + HW_LEN, error, "hw.inc HW_LEN"
        .assert ^HW_BASE = $30, error, "hw.inc: the block is in this bank"
; the settings block's detection results (SET_HW_ID .. SET_HW_VER, 16 bytes), built here in snd.s's old order and layout, then
; copied to bank $12 (settings.inc)
hwset:
idv:    .res 1                  ; $D20C as read
vok:    .res 1                  ; 0 no PokeyMAX, 1 version string plausible, 2 not
cap:    .res 1
res:    .res 1
p2ok:   .res 1                  ; a second POKEY is proven
isntsc: .res 1
cvxf:   .res 1                  ; a Covox is proven (1: $D280; 2 / 3, $D600 / $D700, are never detected)
vbxp:   .res 1                  ; SET_COVOX value that is the VBXE's page (2 D600, 3 D700), 0 none found
ver:    .res 8                  ; the version string
        .assert idv - hwset = SET_HW_ID - SET_HW_ID, error, "settings.inc SET_HW_ID"
        .assert vok - hwset = SET_HW_MAX - SET_HW_ID, error, "settings.inc SET_HW_MAX"
        .assert cap - hwset = SET_HW_CAP - SET_HW_ID, error, "settings.inc SET_HW_CAP"
        .assert res - hwset = SET_HW_RES - SET_HW_ID, error, "settings.inc SET_HW_RES"
        .assert p2ok - hwset = SET_HW_P2 - SET_HW_ID, error, "settings.inc SET_HW_P2"
        .assert isntsc - hwset = SET_HW_NTSC - SET_HW_ID, error, "settings.inc SET_HW_NTSC"
        .assert cvxf - hwset = SET_HW_COVOX - SET_HW_ID, error, "settings.inc SET_HW_COVOX"
        .assert vbxp - hwset = SET_HW_VBX - SET_HW_ID, error, "settings.inc SET_HW_VBX"
        .assert ver - hwset = SET_HW_VER - SET_HW_ID, error, "settings.inc SET_HW_VER"
        .assert SET_HW_VER + 8 = SET_BASE + 32, error, "settings.inc: the results end the block"

; ------------------------------------------------------------------ helpers
; POKEY / VBXE registers are accessed with DBR = 0 and 16-bit ABSOLUTE addressing, as probe3 (6502 mode) and snd.s did: long
; addressing of bank-0 I/O may decode differently on the Antonia. A is kept (LDIO loads it); the flags are not.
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
; the same, indexed by X (16-bit: $0000 = the $D6 page, $0100 = $D7)
.macro LDIOX addr
        phb
        pea 0
        plb
        plb
        lda a:addr,x
        plb
.endmacro
.macro STIOX addr
        phb
        pea 0
        plb
        plb
        sta a:addr,x
        plb
.endmacro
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
        plb                     ; DBR = $30: the variables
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
; the screen cursor: line (0..14), column (0..19)
.macro AT row, col
        ldx #(row) * 20 + (col)
        stx pos
.endmacro
; the text colour: the register COLPF0..3 (0..3)
.macro COL c
        lda #(c) << 6
        sta ccol
.endmacro
; print the 0-terminated text at label txt
.macro PR txt
        ldx #txt
        jsr prs
.endmacro

; ================================================================== hwd_run
        .a8
        .i16
hwd_run:
        ENTER
        ldx #0                  ; both result blocks: zero
        lda #0
:       sta hcpu,x
        sta hwset,x
        inx
        cpx #16
        bne :-
        lda #1
        sta hcpu                ; this code runs: a 65C816 (a 6502 never gets here; step 3: car_boot.s)
        RAPIDCHK @anton         ; a Rapidus (hw.inc: the core ID, reads only)?  Then CONF1 is never read or written: bank $FF
        lda #1                  ; is the Rapidus's own register space there (hconf1 stays 0)
        sta haccel
        bra @det0
@anton: lda f:CONF1             ; the Antonia turbo off for the detection: the PokeyMAX's registers read wrong
        sta conf1               ; at 14 MHz (hardware test: CAPABILITY / RESTRICT); restored at the end.
        sta hconf1              ; (clearing TURBO is always safe, docs/kb/11-antonia2.md)
        and #$7F
        sta f:CONF1
@det0:  jsr hiram               ; the Antonia's high linear RAM
        jsr vbxe                ; the VBXE: page, core, MEMAC (the result block)
        jsr vbxprobe            ; which page the VBXE occupies: a Covox must never be put there (SET_HW_VBX, snd.s's rule)
; ---- moved from snd.s snd_init (2026-11-20), unchanged but for the labels' bank
        lda f:P_PAL             ; GTIA PAL: bits 1-3 are 0 on PAL
        and #$0E
        beq @pal
        lda #1
        sta isntsc
        bra @det
@pal:   stz isntsc
@det:   stz idv                 ; the detection results (the options page's SOUND HW line): ID, CAP, RESTRICT, version ok
        stz cap
        stz res
        stz vok
        jsr dlyl                ; (the PokeyMAX core runs at 2 * PHI2: settle after the launcher's POKEY writes)
        LDIO P_ID              ; (a) 1 = PokeyMAX candidate; a stock POKEY: an unused register
        sta idv
        cmp #1
        beq :+
        jsr probe2              ; not a PokeyMAX: a plain stereo POKEY (Altirra's, a second chip at $D210) is probed by its behaviour
        jmp @done
:       lda #$3F                ; (b) map the config bank
        STIO P_ID
        jsr dlyl
        LDIO C_MODE             ; (probe3 reads MODE first: the same sequence)
        sta hpmode
        jsr dlyl
        LDIO C_CAP
        sta cap
        jsr dlyl
        LDIO C_RES
        sta res
        jsr dlyl
        ldx #0
@v:     txa
        STIO C_VER
        jsr dlyl
        LDIO C_VER
        sta ver,x
        jsr dlyl
        inx
        cpx #8
        bne @v
        lda #0                  ; unmap (probe3: any other value; harmless)
        STIO P_ID
        jsr dlyl
        ldx #0                  ; plausible: the version string printable, CAPABILITY neither 0 nor $FF
@pc:    lda ver,x
        cmp #$20
        bcc @no
        cmp #$7F
        bcs @no
        inx
        cpx #8
        bne @pc
        lda #1
        sta vok
        lda cap
        beq @no
        cmp #$FF
        beq @no
        bra @cap
@no:    lda vok
        bne :+
        lda #2                  ; version string implausible
        sta vok
:       jmp @done
@cap:   lda cap                 ; a second POKEY, proven: CAPABILITY and RESTRICT say stereo (or quad) and, the config
        and #3                  ; bank unmapped, $D211 no longer reads the CAPABILITY (the area is a POKEY now, not the config)
        beq @done
        lda res
        and #3
        beq @done
        LDIO C_CAP
        cmp cap
        beq @done
        lda #1
        sta p2ok
        lda cap                 ; the Covox ($D280..$D283): CAPABILITY says "four 8-bit Covox registers" ($10), RESTRICT has the
        and #$10                ; Covox / sample area on ($10) and a second POKEY is proven (in mono mode the area shadows POKEY 1:
        beq @done               ; never written then).  Registers, not read-backs (the read-back below is a cross-check only).
        lda res                 ; UNVERIFIED on a real PokeyMAX v2 (options page: SOUND HW shows ", COVOX" when it passes).
        and #$10
        beq @done
        lda #1
        sta cvxf
; ---- end of the moved part
@done:  jsr mirror              ; $D280: a POKEY 1 shadow?
        jsr cvxrb               ; the PokeyMAX Covox read-back
        lda haccel
        bne :+                  ; (a Rapidus: CONF1 was never touched)
        lda conf1
        sta f:CONF1             ; the turbo as it was
:
        ldx #0                  ; the settings block's results (bank $12): every reader sees them as snd_init left them before
:       lda hwset,x
        sta f:SET_HW_ID,x
        inx
        cpx #16
        bne :-
        jsr decide
        lda hstop               ; the game starts with the VBXE at $D740: its units address $D740 from now on
        bne :+
        lda hvpage
        cmp #$D7
        bne :+
        jsr vreloc
:       jsr screen              ; the summary (returns), or a stop screen (never returns)
        LEAVE
        rtl

; ---- the Antonia's high linear RAM: HW_HITEST written $55 / $AA, read back, restored
        .a8
        .i16
hiram:  lda f:HW_HITEST
        sta tsav
        lda #$55
        sta f:HW_HITEST
        lda f:HW_HITEST
        cmp #$55
        bne @x
        lda #$AA
        sta f:HW_HITEST
        lda f:HW_HITEST
        cmp #$AA
        bne @x
        lda #1
        sta hhiram
@x:     lda tsav
        sta f:HW_HITEST
        rts

; ---- the VBXE (docs/kb/10-vbxe.md): CORE_VERSION ($Dx40) $10 / $11 at $D640, else at $D740; for an FX core the family 1.2x and
; MEMAC_BANK_SEL ($Dx5F, read / write) read back with two values (MGE bit 7 clear: the window stays off), then restored.
        .a8
        .i16
vbxe:   ldx #$0000
        jsr vcore               ; $D640
        bcs @f
        lda tver                ; nothing at $D640: its values are what the block records when $D740 has none either
        sta hvcore
        lda tmin
        sta hvminor
        ldx #$0100
        jsr vcore               ; $D740
        bcs @f
        lda #HWV_NONE
        sta hvstat
        rts
@f:     lda tver                ; a core at this page
        sta hvcore
        lda tmin
        sta hvminor
        lda #$D6
        cpx #$0100
        bne :+
        lda #$D7
:       sta hvpage
        lda hvcore
        cmp #$11
        bne :+
        lda #HWV_GTIA
        sta hvstat
        rts
:       lda hvminor
        and #$70
        cmp #$20
        beq :+
        lda #HWV_REV
        sta hvstat
        rts
:       LDIOX $D65F             ; MEMAC_BANK_SEL as it is
        sta tsav
        lda #$15
        STIOX $D65F
        LDIOX $D65F
        cmp #$15
        bne @mf
        lda #$2A
        STIOX $D65F
        LDIOX $D65F
        cmp #$2A
        bne @mf
        lda tsav
        STIOX $D65F
        lda #HWV_OK
        sta hvstat
        rts
@mf:    lda tsav
        STIOX $D65F
        lda #HWV_MEMAC
        sta hvstat
        rts
; C set: CORE_VERSION at $D640 + X is $10 or $11 (tver / tmin: the two registers as read)
vcore:  LDIOX $D641
        sta tmin
        LDIOX $D640
        sta tver
        cmp #$10
        beq @y
        cmp #$11
        beq @y
        clc
        rts
@y:     sec
        rts

; ---- moved from snd.s (unchanged): the SET_HW_VBX page
; vbxprobe: the VBXE's page by its core version register (CORE_VERSION, read at $Dx40: $10 FX core, $11 GTIA emu core, docs/kb/10-vbxe.md;
; the launcher accepts $1x / $2x, as here): $D640 -> D600 (SET_COVOX 2), $D740 -> D700 (3), none -> 0.  The game addresses the VBXE at
; HW_VPAGE (vreloc); nothing else is derived from this but the Covox choices (the VBXE's page is never a Covox).
        .a8
        .i16
vbxprobe:
        stz vbxp
        LDIO $00D640
        jsr iscore
        bcc @t7
        lda #2
        sta vbxp
        rts
@t7:    LDIO $00D740
        jsr iscore
        bcc @x
        lda #3
        sta vbxp
@x:     rts
iscore: sta tmp                 ; C set: A is a core version ($10..$2F)
        and #$C0
        bne @no
        lda tmp
        and #$30
        beq @no
        sec
        rts
@no:    clc
        rts

; probe2: a second POKEY at $D210 on a machine without PokeyMAX config registers (Altirra's stereo POKEY).  By behaviour, in two phases:
;  A  POKEY 2 running (SKCTL $D21F = 3): its RANDOM ($D21A) must CHANGE between reads (an unmapped $D21A reads a constant);
;  B  POKEY 2 in init (SKCTL = 0: the poly counters held): its RANDOM must stay constant while POKEY 1's ($D20A) still changes.
; A stock single POKEY mirrors $D21F / $D21A onto POKEY 1: phase B stops both (fails).  SKCTL ends at 3 (the launcher's value; POKEY 1's
; is touched for ~100 us only on a stock machine).  Sets p2ok on success.
        .a8
        .i16
probe2: stz cnt2
        lda #3
        STIO $00D21F            ; A: POKEY 2 running
        jsr dlyl
        LDIO $00D21A
        sta tmp2
        ldx #8
@a:     jsr dlyl
        LDIO $00D21A
        cmp tmp2
        beq :+
        inc cnt2
:       sta tmp2
        dex
        bne @a
        lda cnt2
        cmp #4
        bcc @bad                ; POKEY 2's RANDOM does not run: not there
        stz cnt2
        lda #0
        STIO $00D21F            ; B: POKEY 2 into init
        jsr dlyl
        LDIO $00D21A
        sta tmp                 ; POKEY 2's RANDOM, must stay equal
        LDIO $00D20A
        sta tmp2
        ldx #8
@l:     jsr dlyl
        LDIO $00D20A
        cmp tmp2
        beq :+
        inc cnt2                ; changes seen on POKEY 1
:       sta tmp2
        LDIO $00D21A
        cmp tmp
        bne @bad2
        dex
        bne @l
        lda cnt2
        cmp #4
        bcc @bad2               ; POKEY 1's RANDOM did not change: a mirror (or a stuck chip)
        lda #3
        STIO $00D21F
        lda #1
        sta p2ok
        rts
@bad2:  lda #3
        STIO $00D21F            ; (the mirror: POKEY 1's SKCTL back to 3: keyboard scan, audio running)
@bad:   rts

; ---- $D280 a POKEY 1 shadow?  $D28A = RANDOM there (a stock POKEY decodes A0-A3 only): it changes between reads (as probe2
; phase A).  Only reads.
        .a8
        .i16
mirror: stz cnt2
        LDIO $00D28A
        sta tmp2
        ldx #8
@l:     jsr dlyl
        LDIO $00D28A
        cmp tmp2
        beq :+
        inc cnt2
:       sta tmp2
        dex
        bne @l
        lda cnt2
        cmp #4
        bcc @x
        lda #1
        sta hmirr
@x:     rts

; ---- the PokeyMAX Covox read-back (docs/kb/12-pokeymax.md step 4; verified on the user's PokeyMAX 2026-11-14): only with a
; plausible PokeyMAX whose CAPABILITY has COVOX ($10) and RESTRICT the Covox / sample area on ($10).  $D280 is restored: its value
; as read when the read-back passed (a Covox register), else 0 (then it was POKEY 1's AUDF1, write-only: 0 is harmless).
        .a8
        .i16
cvxrb:  lda vok
        cmp #1
        bne @x
        lda cap
        and #$10
        beq @x
        lda res
        and #$10
        beq @x
        LDIO $00D280
        sta tsav
        lda #$55
        STIO $00D280
        jsr dlyl
        LDIO $00D280
        cmp #$55
        bne @bad
        lda #$AA
        STIO $00D280
        jsr dlyl
        LDIO $00D280
        cmp #$AA
        bne @bad
        lda tsav
        STIO $00D280
        lda #1
        sta hcvxrb
@x:     rts
@bad:   lda #0
        STIO $00D280
        lda #2
        sta hcvxrb
        rts

; settle delay (the PokeyMAX core runs at about 3.6 MHz, the CPU at 14): ~12 us
dlyl:   phy
        ldy #12
:       dey
        bne :-
        ply
        rts

; ---- HW_STOP: the first problem (high RAM, then the VBXE)
        .a8
        .i16
decide: lda hhiram
        bne :+
        lda #HWS_HIRAM
        bra @s
:       rep #$20
        .a16
        lda hvstat
        and #$00FF
        tax
        sep #$20
        .a8
        lda vstop,x             ; a usable VBXE at $D640 or $D740 (vreloc): HWS_GO
@s:     sta hstop
        rts
vstop:  .byte HWS_GO, HWS_NOVBXE, HWS_GTIA, HWS_REV, HWS_MEMAC          ; by HW_VSTAT
        .assert HWV_OK = 0 && HWV_NONE = 1 && HWV_GTIA = 2 && HWV_REV = 3 && HWV_MEMAC = 4, error, "vstop: HWV_* order"

; ---- the VBXE at $D740: STORE $D7 at every address of the list (mkreloc.py format: per bank: bank, count (16-bit), count entries:
; a byte d 1..255 = offset + d, or 0 + a 16-bit offset; the bank byte $FF ends it).  DBR = the destination bank, the stores absolute,Y
; (Y = the offset; bank 0 is RAM below $D000 here: the launcher at $2E00..); X walks the list with long reads (bank $30); the
; bank's remaining count is on the stack.  ~760 entries, ~60 cycles each (~46K cycles, ~3.3 ms at 14 MHz).
        .a8
        .i16
vreloc: phb
        ldx #0
@bk:    lda f:VBREL,x           ; a destination bank, $FF = the end
        cmp #$FF
        beq @end
        pha
        plb                     ; DBR = that bank
        rep #$20
        .a16
        lda f:VBREL+1,x         ; its entry count (>= 1)
        pha                     ; (1,s)
        inx
        inx
        inx
        ldy #0                  ; the offset (the first entry is always absolute)
@e:     lda f:VBREL,x           ; low byte: the delta
        inx
        and #$00FF
        bne @d
        lda f:VBREL,x           ; 0: an absolute offset follows
        inx
        inx
        bra @st
@d:     phy                     ; offset + delta (count now at 3,s)
        clc
        adc 1,s
        ply
@st:    tay
        sep #$20
        .a8
        lda #$D7
        sta a:0,y               ; DBR:offset = $D7 (store, never increment)
        rep #$20
        .a16
        lda 1,s
        dec a
        sta 1,s
        bne @e
        pla
        sep #$20
        .a8
        bra @bk
@end:   plb                     ; DBR = $30 again
        rts
VBREL = $300000 + vbrel         ; (long: DBR is the destination bank meanwhile)

; ================================================================== the screen
; The look of the title screen in ANTIC text modes (analysis/cockpit-redesign/mock14.py, approved 2026-11-21): black, the ROM font
; (CHBASE $E0: its first 64 characters, upper case / digits / punctuation), normal width (20 columns in modes 6 and 7):
;   scan line  40..55   mode 7 (16 lines)  "RESCUE ON FRACTALUS!" in COLPF0, rewritten on every line: the title's orange gradient
;              62..69   mode 6             "(C) 1985 LUCASFILM" in COLPF3 (pink)
;   80 + 22r   mode 6, r = 0..5            a device: label COLPF0 (lavender), value COLPF1 (amber), CHECK / MISSING COLPF2
;   90 + 22r   mode 6                      its detail (indented 7 columns) in COLPF3 (dim lavender; red on a stop's problem row)
;             214..221  mode 6             the footer in COLPF3 (dim; red on a stop)
; In modes 6 / 7 a character's two high bits pick its colour register (00 COLPF0 .. 11 COLPF3), so one line shows four colours;
; the fifth (red) comes from the line timing: COLPF2 is red only on the problem row's main line, COLPF3 only on its detail line
; and the footer.  No DLIs (NMIs stay off: the OS never ran on the diagnostic cart): `prog` polls the beam every frame instead:
; it waits for the frame's top, then walks `evtop` / `evtab` (line, value, register), each store after VCOUNT reached its line
; (the changes fall into blank lines: 2 / 4 / 6+ lines of slack), and the title's 15 gradient steps one per line with WSYNC (the
; store lands in the horizontal blank).
; PAL and NTSC: the same scan lines (8..247 visible on both); `prog` returns after the footer's change (line 210), so the input
; check and the timer run once per frame in the lines below the picture.
        .a8
        .i16
screen: lda #0
        sta f:DMACTL            ; (already off: the boot's screen is black)
        lda hvcore              ; an FX core: its overlay off, so the ANTIC screen shows (the launcher writes VCTL 0 later anyway)
        cmp #$10
        bne @nv
        ldx #$0000
        lda hvpage
        beq @nv
        cmp #$D6
        beq :+
        ldx #$0100
:       lda #0
        STIOX $D640
@nv:    ldx #0                  ; the screen: spaces (screen code 0)
        lda #0
:       sta f:SCR,x
        inx
        cpx #SCR_N
        bne :-
        ldx #0                  ; the display list
:       lda dltab,x
        sta f:DL,x
        inx
        cpx #dltab_n
        bne :-
        jsr text
        jsr stopcol             ; a stop: the problem row and the footer red
.ifdef NTFIX
        jsr ntcol               ; NTSC: every colour one hue step on (after stopcol: its red too)
.endif
        ldx #0                  ; GTIA: no players / missiles ($D000..$D011 = 0), plain priority, P/M DMA off
        lda #0
:       sta f:GTIA0,x
        inx
        cpx #$12
        bne :-
        sta f:PRIOR
        sta f:GRACTL
        sta f:COLBK             ; black; the playfield colours: `prog` sets them before the first line every frame
        sta f:COLPF0
        sta f:COLPF1
        sta f:COLPF2
        sta f:COLPF3
        lda #<DL
        sta f:DLISTL
        lda #>DL
        sta f:DLISTL+1
        lda #$E0                ; the ROM character set
        sta f:CHBASE
        lda #2                  ; (the OS's CHART value; modes 6 / 7 ignore it)
        sta f:CHACTL
        jsr frame               ; (switched on below the picture)
        lda #$22                ; normal playfield + display list DMA
        sta f:DMACTL
        lda hstop
        beq @sum
@halt:  jsr prog                ; a stop: the screen stays (its colours every frame), no game start
        bra @halt
@sum:   lda #0                  ; the keyboard: IRQEN keyboard + BREAK (polled: I is set, no handler runs); acknowledged first
        STIO IRQEN
        lda #$C0
        STIO IRQEN
        stz armed               ; a press counts only after everything was released
        lda isntsc              ; ~3 s of frames
        beq :+
        lda #SUM_NTSC
        bra :++
:       lda #SUM_PAL
:       sta fcnt
@fr:    jsr prog                ; one frame's colours (returns at line ~210)
        jsr input
        bcs @end
        dec fcnt
        bne @fr
@end:   jsr frame               ; off below the picture
        lda #0                  ; as the launcher had it: no DMA, black, no POKEY IRQs
        sta f:DMACTL
        sta f:COLPF0
        sta f:COLPF1
        sta f:COLPF2
        sta f:COLPF3
        sta f:COLBK
        STIO IRQEN
        rts

; ANTIC (docs/kb/04-antic-graphics.md): 4 x 8 blank lines (24 + mockup y 0..7), mode 7 + LMS (lines 40..55), 6 blank, mode 6 (62..69),
; 8 + 2 blank, then per device: mode 6, 2 blank, mode 6, 4 blank (22 lines; 6 blank after the last one), the footer (214..221), JVB.
dltab:  .byte $70, $70, $70, $70, $47, <SCR, >SCR
        .byte $50, $06, $70, $10
        .repeat 5
        .byte $06, $10, $06, $30
        .endrepeat
        .byte $06, $10, $06, $50
        .byte $06
        .byte $41, <DL, >DL
dltab_n = * - dltab

; ---- one frame's colour changes.  Waits for the frame's top (VCOUNT below SYNC_V: prog returns at line ~210), then:
;   evtop / evtab entries: wait until VCOUNT reaches line / 2, store.  VCOUNT changes at the end of the line before an even line
;     (Altirra: the edge seen, then a WSYNC releases at the end of that even line), so the store shows from about that even line;
;     every such entry targets an even line inside blank lines (several lines of slack), and each one re-syncs on VCOUNT: no drift,
;     whatever the CPU speed or the DMA (the loop is ~50 cycles a store: also fine at 1.79 MHz).
;   the gradient: VCOUNT reaches 20 at the end of line 39; then per title line 41..55: WSYNC (released in the horizontal blank at
;     the end of the line before) and the store, ~20 cycles a line (fits a mode-7 line's DMA even at 1.79 MHz).
        .a8
        .i16
prog:
@a:     lda f:P_VCOUNT
        cmp #SYNC_V
        bcs @a
        ldy #0
        jsr run                 ; evtop (line 36)
        lda #40 / 2             ; the title's first line (40) is under way
@g:     cmp f:P_VCOUNT
        beq :+
        bcs @g
:       ldx #1
:       lda grad,x
        sta f:WSYNC
        sta f:COLPF0            ; title line x (40 + x)
        inx
        cpx #16
        bne :-
        jmp run                 ; evtab: the rest (Y past evtop's end mark)

; Y = the entry (evtop / evtab); returns with Y past the table's $FF
run:
@ev:    lda evtop,y             ; the line; $FF = the end
        cmp #$FF
        beq @x
        lsr a                   ; its VCOUNT
@w:     cmp f:P_VCOUNT
        beq :+
        bcs @w                  ; (VCOUNT still below)
:       ldx evtop+2,y           ; the register ($D016..$D019)
        lda evtop+1,y           ; the value
        sta f:$000000,x
        iny
        iny
        iny
        iny
        bra @ev
@x:     iny
        rts

; the colour program: line (even; the value shows from it), value, register (little-endian word).  Lines: the DL above.
.macro EV line, val, reg
        .assert (line) .mod 2 = 0, error, "EV: an even line"
        .byte line, val
        .word reg & $FFFF
.endmacro
evtop:  EV 36, HWC_GR0, COLPF0                  ; before the title: its first colour (line 40), and the rows' colours
        EV 36, HWC_VAL, COLPF1
        EV 36, HWC_CHK, COLPF2
        EV 36, HWC_PINK, COLPF3                 ; (the copyright line)
        .byte $FF
evtab:  EV 58, HWC_LAB, COLPF0                  ; the labels (the title ends at line 55, the rows start at 80)
evrow:  .repeat 6, r                    ; per device row r (main line 80 + 22r, detail 90 + 22r): 12 bytes
        EV 78 + 22 * r, HWC_CHK, COLPF2         ; CHECK green (red: the stop's MISSING) - in the 4 blank lines above the row
        EV 78 + 22 * r, HWC_DET, COLPF3         ; (back from the copyright / the row before)
        EV 88 + 22 * r, HWC_DET, COLPF3         ; the detail line (red: the stop's reason) - in the 2 blank lines between
        .endrepeat
evftr:  EV 210, HWC_DIM, COLPF3                 ; the footer (214..221; red on a stop) - in the 6 blank lines above it
        .byte $FF
        .assert evtab - evtop = 17, error, "prog: run continues from evtop into evtab"
; the title's gradient: line 40 + x (x = 0 is set by evtop)
grad:   .byte HWC_GR0, HWC_GR1, HWC_GR2, HWC_GR3, HWC_GR4, HWC_GR5, HWC_GR6, HWC_GR7
        .byte HWC_GR8, HWC_GR9, HWC_GR10, HWC_GR11, HWC_GR12, HWC_GR13, HWC_GR14, HWC_GR15
EVROW = 12                              ; bytes per row in evrow

; ---- a stop: COLPF2 of the problem row's main line (MISSING), COLPF3 of its detail line and of the footer red.  The row: RAM (1)
; for HWS_HIRAM, VIDEO (2) for the VBXE stops.
        .a8
        .i16
stopcol:
        lda hstop
        beq @x
        ldx #1 * EVROW
        cmp #HWS_HIRAM
        beq :+
        ldx #2 * EVROW
:       lda #HWC_RED
        sta evrow+1,x           ; the row's first entry (COLPF2)
        sta evrow+9,x           ; its third (COLPF3, the detail line)
        sta evftr+1
@x:     rts
.ifdef NTFIX
; ---- (NTFIX, analysis/ntsc/SHIFT8-notes.md) NTSC: the colour program's values with hue + 1, as fuji.s tcols does (the PAL
; hues show one step off on NTSC: NTSC1-notes.md item 3; no HWC_ value has hue 0, so no grey turns coloured). Once, after
; stopcol; the tables are this RAM bank's. A8 X16.
        .a8
        .i16
ntcol:  lda isntsc
        beq @x
        ldx #0
@e:     lda evtop,x             ; an entry's line, $FF = a table's end mark
        cmp #$FF
        bne :+
        inx
        bra @n
:       lda evtop+1,x           ; its value
        clc
        adc #$10
        sta evtop+1,x
        inx
        inx
        inx
        inx
@n:     cpx #evftr + 5 - evtop  ; (evftr's entry and the last end mark)
        bcc @e
        ldx #0
:       lda grad,x              ; the title's gradient
        clc
        adc #$10
        sta grad,x
        inx
        cpx #16
        bne :-
@x:     rts
.endif
; ---- wait for the next frame: VCOUNT leaves VB_LINE.., then reaches it again (as intro.s)
        .a8
        .i16
frame:
@a:     lda f:P_VCOUNT
        cmp #VB_LINE
        bcs @a
@b:     lda f:P_VCOUNT
        cmp #VB_LINE
        bcc @b
        rts

; ---- input: C set = a new press (intro.s's rule).  Held = START (CONSOL bit 0 = 0), fire (TRIG0 bit 0 = 0) or a key down (SKSTAT
; bit 2 = 0); a key press also latches IRQST bit 6 (BREAK bit 7), acknowledged every frame.  A press counts only when everything was
; released since the start (armed); the latched key of a press that came and went between two frames counts too.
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
        sec
        rts

; ---- the texts (mock14.py screen()): 15 lines of 20 columns; labels at column 0, values at 7, CHECK at 15 / MISSING at 13
; (7 + 8 + 5 = 7 + 6 + 7 = 20), details at 7 (<= 13 characters)
        .a8
        .i16
text:   COL 0
        AT 0, 0
        PR t_title
        COL 3
        AT 1, 1
        PR t_copy
        COL 0                   ; the labels
        AT 2, 0
        PR t_cpu
        AT 4, 0
        PR t_ram
        AT 6, 0
        PR t_video
        AT 8, 0
        PR t_sound
        AT 10, 0
        PR t_covox
        AT 12, 0
        PR t_tv
; CPU: always a 65C816 here; the clock from CONF1 TURBO (bit 7) as read at entry; a Rapidus: "RAPIDUS" (no documented turbo bit)
        COL 1
        AT 2, 7
        PR t_816
        COL 2
        AT 2, 15
        PR t_check
        COL 3
        AT 3, 7
        lda haccel
        beq :+
        PR t_rapid
        bra @ram
:       lda hconf1
        bpl :+
        PR t_turbo
        bra @ram
:       lda isntsc
        bne :+
        PR t_177
        bra @ram
:       PR t_179
; RAM: the Antonia's (a Rapidus's) high linear RAM (no high RAM = the only RAM stop: HWS_HIRAM comes first)
@ram:   COL 1
        AT 4, 7
        lda hhiram
        beq @nohi
        ldx #t_anton
        lda haccel
        beq :+
        ldx #t_rapid
:       jsr prs
        COL 2
        AT 4, 15
        PR t_check
        COL 3
        AT 5, 7
        PR t_hiok
        bra @vid
@nohi:  PR t_none
        COL 2
        AT 4, 13
        PR t_miss
        COL 3
        AT 5, 7
        PR t_nohi
; VIDEO: "VBXE" / "NONE"; usable: CHECK and "FX1.26A $D640"; else the reason, with MISSING when it is the stop's reason
@vid:   COL 1
        AT 6, 7
        lda hvpage
        bne :+
        PR t_none
        bra :++
:       PR t_vbxe
:       lda hvstat
        bne @vbad
        COL 2
        AT 6, 15
        PR t_check
        COL 3
        AT 7, 7
        PR t_fx
        lda hvminor
        and #$7F
        jsr puthex
        lda hvminor             ; bit 7: the 'r' core (RAMBO emulation), else 'a'
        bmi :+
        lda #'A'
        bra :++
:       lda #'R'
:       jsr putc
        PR t_at
        lda hvpage
        jsr puthex
        PR t_40
        bra @snd
@vbad:  lda hstop               ; (not OK: hstop is a VBXE stop or HWS_HIRAM, which is shown on the RAM row)
        cmp #HWS_HIRAM
        beq :+
        COL 2
        AT 6, 13
        PR t_miss
:       COL 3
        AT 7, 7
        rep #$20
        .a16
        lda hvstat
        and #$00FF
        asl a
        tax
        lda vrsn-2,x            ; (HWV_* 1..4)
        tax
        sep #$20
        .a8
        jsr prs
; SOUND: stereo = a second POKEY proven; the detail: the PokeyMAX and its version, else the POKEY count
@snd:   COL 1
        AT 8, 7
        lda p2ok
        beq :+
        PR t_stereo
        bra :++
:       PR t_mono
:       COL 3
        AT 9, 7
        lda vok
        beq @pk
        cmp #1
        beq :+
        PR t_pmax               ; a PokeyMAX ID, its version string implausible
        lda #'?'
        jsr putc
        bra @cvx
:       jsr pver
        bra @cvx
@pk:    lda p2ok
        beq :+
        PR t_two
        bra @cvx
:       PR t_one
; COVOX: $D280 when the PokeyMAX's registers say so (SET_HW_COVOX's rule), detail: POKEYMAX / the read-back failed
@cvx:   COL 1
        AT 10, 7
        lda cvxf
        beq :++
        PR t_d280
        COL 3
        AT 11, 7
        lda hcvxrb
        cmp #2
        beq :+
        PR t_pmx
        bra @tv
:       PR t_norb
        bra @tv
:       PR t_none
; TV
@tv:    COL 1
        AT 12, 7
        lda isntsc
        beq :+
        PR t_ntsc
        COL 3
        AT 13, 7
        PR t_60
        bra @ft
:       PR t_pal
        COL 3
        AT 13, 7
        PR t_50
; the footer (centred)
@ft:    lda hstop
        bne :+
        AT 14, 0
        PR t_go
        rts
:       AT 14, 1
        PR t_cant
        rts

; the PokeyMAX version string (8 characters) without its leading / trailing spaces: "POKEYMAX " + up to 4 characters, else
; "PMAX " + up to 8 (13 columns)
        .a8
        .i16
pver:   ldx #0
:       lda ver,x               ; the first non-space
        cmp #' '
        bne :+
        inx
        cpx #8
        bne :-
        rts                     ; (all spaces: cannot be: vok = 1 needs printable characters, but then nothing is shown)
:       stx vfst
        ldx #7
:       lda ver,x               ; the last non-space
        cmp #' '
        bne :+
        dex
        bra :-
:       inx
        stx vend                ; one past it
        rep #$20
        .a16
        txa
        sec
        sbc vfst
        cmp #5
        sep #$20
        .a8
        bcs :+
        PR t_pmax               ; <= 4 characters
        bra :++
:       PR t_pmx5
:       ldx vfst
:       lda ver,x
        jsr putc
        inx
        cpx vend
        bne :-
        rts

; X = text (0-terminated); X ends past the 0
prs:    lda a:0,x
        inx
        cmp #0
        beq @x
        jsr putc
        bra prs
@x:     rts

; A = an ASCII character -> its mode 6 / 7 screen code (the font's first 64 characters: $20..$5F - $20; lower case as upper case;
; anything else a space) in the colour ccol (bits 7-6) at pos; pos + 1.  Keeps X and Y.
putc:   and #$7F
        cmp #$60
        bcc :+
        sbc #$20                ; (C set) lower case -> upper case
:       cmp #$20
        bcs :+
        lda #$20
:       sec
        sbc #$20
        ora ccol
        phx
        ldx pos
        sta f:SCR,x
        inx
        stx pos
        plx
        rts

; A as two hex digits
puthex: pha
        lsr a
        lsr a
        lsr a
        lsr a
        jsr @d
        pla
        and #$0F
@d:     cmp #10
        bcc :+
        adc #'A' - 10 - 1       ; (C set)
        bra putc
:       adc #'0'
        bra putc

t_title: .byte "RESCUE ON FRACTALUS!", 0
t_copy:  .byte "(C) 1985 LUCASFILM", 0
t_cpu:   .byte "CPU", 0
t_ram:   .byte "RAM", 0
t_video: .byte "VIDEO", 0
t_sound: .byte "SOUND", 0
t_covox: .byte "COVOX", 0
t_tv:    .byte "TV", 0
t_check: .byte "CHECK", 0
t_miss:  .byte "MISSING", 0
t_816:   .byte "65C816", 0
t_turbo: .byte "14 MHZ TURBO", 0
t_177:   .byte "1.77 MHZ", 0
t_179:   .byte "1.79 MHZ", 0
t_anton: .byte "ANTONIA", 0
t_rapid: .byte "RAPIDUS", 0
t_hiok:  .byte "HIGH RAM OK", 0
t_nohi:  .byte "NO HIGH RAM", 0
t_none:  .byte "NONE", 0
t_vbxe:  .byte "VBXE", 0
t_fx:    .byte "FX1.", 0
t_at:    .byte " $", 0
t_40:    .byte "40", 0
t_stereo: .byte "STEREO", 0
t_mono:  .byte "MONO", 0
t_pmax:  .byte "POKEYMAX ", 0
t_pmx5:  .byte "PMAX ", 0
t_two:   .byte "2 POKEYS", 0
t_one:   .byte "1 POKEY", 0
t_d280:  .byte "$D280", 0
t_pmx:   .byte "POKEYMAX", 0
t_norb:  .byte "NO READ-BACK", 0
t_pal:   .byte "PAL", 0
t_ntsc:  .byte "NTSC", 0
t_50:    .byte "50 HZ", 0
t_60:    .byte "60 HZ", 0
t_go:    .byte "PRESS START OR FIRE", 0
t_cant:  .byte "GAME CANNOT START", 0
; the VIDEO row's detail when the VBXE is not usable (by HW_VSTAT)
r_none:  .byte "NEEDS VBXE FX", 0
r_gtia:  .byte "HAS GTIA CORE", 0
r_rev:   .byte "NEEDS FX 1.2X", 0
r_memac: .byte "MEMAC FAILED", 0
vrsn:    .word r_none, r_gtia, r_rev, r_memac
        .assert HWV_NONE = 1 && HWV_GTIA = 2 && HWV_REV = 3 && HWV_MEMAC = 4, error, "vrsn: HWV_* order"
; the relocation list for the VBXE at $D740 (mkreloc.py: generated from the $D6 / $D7 assemblies of every VBXE-using unit)
vbrel:  .incbin "build/vbreloc.bin"

; ------------------------------------------------------------------ variables (RAM; zero from the cart)
conf1:  .byte 0
tsav:   .byte 0
tver:   .byte 0
tmin:   .byte 0
cnt2:   .byte 0
tmp2:   .byte 0
tmp:    .byte 0
ccol:   .byte 0                 ; the text's colour bits ($00 / $40 / $80 / $C0: COLPF0..3)
pos:    .word 0                 ; the screen cursor (an offset from SCR)
vfst:   .word 0                 ; pver: the version string's first / one past its last non-space
vend:   .word 0
fcnt:   .byte 0
armed:  .byte 0
held:   .byte 0
kev:    .byte 0
        .assert * <= (OSV & $FFFF) && ^OSV = $30, error, "hw.inc OSV: the saved OS vectors must stay behind hwd.s in bank $30"
