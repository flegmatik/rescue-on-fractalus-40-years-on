; nmi816.inc - run emulation-mode NMI handlers while the CPU is in native mode.
; AltirraOS 816: the native NMI vector does "jml [$0259]"; point $0259 at
; nmi_native. It saves everything, fakes an emulation-mode NMI (return frame
; -> nmi_tramp) through the normal vector $FFFA, and nmi_tramp switches back
; to native mode and returns. Both routines must be in bank 0.
; The VBXE MEMAC A window is switched off while the handler runs (the game's
; interrupt code may use $7000-$7FFF): MCTLSH is the native code's copy of
; the MEMAC control register (written before the register itself).
NATNMI  = $0259                 ; 24-bit vector used by the OS native NMI entry
MCTLSH  = $05FE
        .include "vbxe.inc"             ; VB_* at VBPAGE (assembled for $D6 and $D7: mkreloc.py)
VB_MCTL_ = VB_MCTL

.macro nmi816_code
        .a8
        .i8
nmi_native:                     ; native mode, any register sizes
        rep #$30
        .a16
        .i16
        pha
        phx
        phy
        phb
        phd
        lda #0
        tcd                     ; D = 0
        sep #$30
        .a8
        .i8
        pha                     ; DBR = 0
        plb
.ifdef NMIT
        lda $D40B               ; NMIT: time in handlers -> nmit (VCOUNT units)
        pha
.endif
        lda MCTLSH              ; MEMAC A off for the handler
        pha
        lda #0
        sta VB_MCTL_
        sec
        xce                     ; emulation mode (S stays in page 1)
        lda #>nmi_tramp         ; fake interrupt frame: PC = nmi_tramp, P = I set
        pha
        lda #<nmi_tramp
        pha
        lda #$24
        pha
        jmp ($FFFA)
nmi_tramp:                      ; the handler's RTI lands here, emulation mode
        pla                     ; MEMAC A as it was
        sta VB_MCTL_
.ifdef NMIT
        pla
        sta ntmp
        lda $D40B
        sec
        sbc ntmp
        bcs :+
        adc #156
:       clc
        adc nmit
        sta nmit
        bcc :+
        inc nmit+1
:
.endif
        clc
        xce
        rep #$30
        .a16
        .i16
        pld
        plb
        ply
        plx
        pla
        rti                     ; native RTI: P, PC, PBR
        .a8
        .i8
.endmacro

.macro nmi816_install
        lda #<nmi_native
        sta NATNMI
        lda #>nmi_native
        sta NATNMI+1
        lda #0
        sta NATNMI+2
.endmacro
