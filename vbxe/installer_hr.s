; installer_hr.s - 2x landscape renderer: runs from 65C816 high memory
; ($019000) when the game's loader hands over (its final RTI is redirected
; to the stub at $BBC0, which disables NMIs and IRQs and JMLs here). The game
; is fully loaded and decrypted at this point.
;   - copy hook0 (-> $0480, .hi -> $B4E2) into bank 0
;   - patch the game (build/hrpatch.inc: every site is checked first; if the
;     game differs, nothing is patched and the game runs as it is)
;   - redirect the game's VBI vector stores into hook0 (patch.inc)
;   - continue at the game entry $3CDD with P = 0, as the loader's RTI would
        .p816
        .a8
        .i8
        .include "patch.inc"
        .include "build/hrpatch.inc"
        .include "build/hook0syms.inc"  ; H0_VBSV / H0_VBSX: hook0's shadow of VIDEO_CONTROL / XDL_ADR (blank ANTIC step 2)
        .include "build/hr.inc"         ; HR_DRXDL
NMIEN    = $D40E
HOOK     = $0480
HOOK_N   = $0160                ; hook0.cfg LOW
HOOKHI   = $B4E2
HOOKHI_N = $011E                ; hook0.cfg HIGH: ends at $B5FF, the game's
                                ; character set starts at $B600 (its glyph 0,
                                ; the space, is the first 8 bytes there)
SRC_LO   = $019C00              ; hook0 copies in high memory (launch_side.s;
                                ; the installer ends below)
SRC_HI   = $019E00
ENTRY    = $003CDD

        .segment "CODE"
        ldx #0
@lo1:   lda f:SRC_LO,x
        sta HOOK,x
        inx
        bne @lo1
@lo2:   lda f:SRC_LO+$100,x
        sta HOOK+$100,x
        inx
        cpx #<HOOK_N
        bne @lo2
        ldx #0
@hi1:   lda f:SRC_HI,x
        sta HOOKHI,x
        inx
        bne @hi1
@hi2:   lda f:SRC_HI+$100,x
        sta HOOKHI+$100,x
        inx
        cpx #<HOOKHI_N
        bne @hi2
        hr_patch
        .a8                     ; (IP2b) hr_patch returns in emulation mode (8-bit) but its macro text ends with ca65 in .i16:
        .i8                     ; without these, `ldx #4` below assembled as A2 04 00 and the 00 ran as a BRK (the OS's RTI then
                                ; continued in bank 0 at the same 16-bit address: the rest of this file never ran in any build;
                                ; with some patch-table lengths that landed on code ending in "ILLEGAL SYSTEM CALL")
        bcc :+
        jmp @plain              ; not the expected game code: no 2x
:       patch_vbi
        lda #0                  ; (blank ANTIC step 2) hook0's VBI commits its shadow to VIDEO_CONTROL / XDL_ADR first in every VBI
        sta f:H0_VBSV           ; from now on: the shadow starts as the registers are, as launch_side.s left them (overlay off, the
        lda #<HR_DRXDL          ; closed bay's XDL; mkpatch.py's $9F20 site zeroed it); every later writer stores there
        sta f:H0_VBSX
        lda #>HR_DRXDL
        sta f:H0_VBSX+1
        lda #^HR_DRXDL
        sta f:H0_VBSX+2
        lda #<HR_BLANKDL        ; blank ANTIC (mkpatch.py BLANKDL): ANTIC on the JVB-only display list from now on (the game's
        sta $D402               ; DLIST stores go to a sink), list DMA only (the game's VBIs write DMACTL again every frame),
        lda #>HR_BLANKDL        ; no P/M data to GTIA (GRACTL 0) and the graphics latches GRAFP0..3 / GRAFM cleared (with no
        sta $D403               ; DMA they would show on every line), COLBK black: the overlay's picture is the only one
        lda #$20
        sta $D400               ; DMACTL
        lda #0
        sta $D01D               ; GRACTL
        ldx #4
@gr:    sta $D00D,x             ; GRAFP0..3, GRAFM
        dex
        bpl @gr
        sta $D01A               ; COLBK
@plain: lda #$3C               ; PIA control A, as the loader leaves it at
        sta $D302               ; the handover (the cart boot never sets it;
                                ; the game does not re-initialise it either)
                                ; (POKEY: SKCTL, AUDCTL, SKREST and POTGO
                                ; are set by launch_side.s)
        lda #$40                ; OS default: VBI on (the game sets its own)
        sta NMIEN
        lda #0                  ; the loader's RTI frame had P = $00
        pha
        plp
        jml ENTRY

; the launcher puts the hook0 copies at SRC_LO: the installer must end below
; (the generated patch code grows with mkpatch.py's list)
        .assert * <= (SRC_LO & $FFFF), lderror, "installer_hr overlaps the hook0 copies (SRC_LO)"
