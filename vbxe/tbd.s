; tbd.s - the tunnel door (hr_tube's), in bank 1 at $01D300 (launcher/bench
; copies it there; JSL from hires.s). While docking (the game's tube effect
; $67E0 runs, $8D != 0) with its bay door image in the tube image ($1000
; centre = nibble 8) the tunnel ends at a plain dark green wall that grows
; from the tunnel end to the whole view as the game's ring position $A4
; comes down to 0 (tb_ka): the blitter fills the rectangle of the tunnel
; buffer with palette 2 entry HR_TBDIDX, which fades in from black (tbdfade). When the game's door is gone
; H0_TBREV = 0 makes hook0 use hr_door, whose first step calls tbdrst to
; mark the tunnel buffer stale (panel.s tbmark): ptbup uploads the tube image
; again from its linear home (TB_SRC), 4 lines a VBI, long before the next
; tube shows it (no pristine copy in VRAM); the launch bay's door screens have
; tbdirty = 0 (nothing to do).
        .p816
        .a8
        .i8
        .include "build/hr.inc"

TBD_N     = HR_TBDN
TBD       = $01D300
TBD_FAR   = $101000             ; hires.s FAR: three jmps (the door's upload, one step, reset)

HR_PANEL_TBMK = $07C037         ; panel.s ptbmk (a JSL entry after the variables)

        .include "vbxe.inc"             ; VB_* at VBPAGE (assembled for $D6 and $D7: mkreloc.py)
MCTLSH    = $0005FE             ; copy of VB_MCTL in bank 0 (hook0 nmi816.inc)
H0_TBREV  = $0005DA             ; hook0: 1 = tunnel, 0 = hr_door

        .segment "TBD"
        .a8
        .i8
        jmp tbdmain
        jmp tbdrstmain
        jmp tbdnew

; A = 1: the game's bay door image is there, 0: not. DBR = 1.
tbdmain:
        tax
        cpx #0
        beq @gone
        stz tbdmiss
        lda f:$00008D           ; only while docking (or once drawn): before
        bne :+                  ; the docking tube the game shows its door in
        lda tbdirty             ; a dark view
        beq @rts
        lda #0                  ; the docking tube is over ($8D = 0) with the
        sta f:H0_TBREV          ; wall drawn: the game's bay door image stays
        rtl                     ; in $1000 (no "gone"), so hr_door now
:       lda f:VB_MBANK          ; (VBI code: dkup / dkstep switch the window bank; a main-loop MVN we
        pha                     ; interrupted carries on through it, so it is put back, as f_hr_doorw)
        jsl TBD_FAR + 0         ; step 5b: the docking door: its store uploaded 1 KB a VBI, the tail started
        jsr tbdstep
        pla                     ; (A8: dkup, dkstep and tbdstep all return A8)
        sta f:VB_MBANK
        rtl
@gone:  lda f:$00008D           ; the docking tube runs: its rings cover the
        bne @rts                ; door in the game's image until $A4 < 20
        lda tbdirty
        beq @rts                ; never drawn
        inc tbdmiss
        lda tbdmiss
        cmp #2
        bcc @rts
        lda #0
        sta f:H0_TBREV          ; the tube image was dropped: hr_door
@rts:   rtl

; A new tube (hr_stars' first frame after one, A8, DBR = 1): the wall grows afresh.
tbdnew: jsl TBD_FAR + 6         ; (the door's upload afresh)
        stz tbdk
        stz tbdmiss
        stz tbdw
        stz tbdw+1
        rtl

; hr_door's step 0: the tunnel buffer marked stale (ptbup uploads the tube image
; again, hr_tube's VBI). A = 1 while that is pending (never now), else 0.
tbdrstmain:
        lda tbdirty
        beq @done
        jsl HR_PANEL_TBMK       ; panel.s tbmark (stale: lines done = 0)
        stz tbdirty
@done:  lda #0
        rtl

; one growth step (only when the blitter is idle), A8/X8: the game's ring position -> the step ($A4: tb_ka), never shrinking; hires.s FAR's dkstep draws the
; door of that step (the doorway's frame and rim, the scaled door, the level number; its palette) when its image is uploaded
tbdstep:
        lda f:VB_BLIT
        beq :+
        rts
:       lda f:$0000A3           ; the game's ring position in quarter rings: $A4 * 4 + $A3 / 64 (its door is there from the
        lsr a                   ; tunnel start but grows only for $A4 < 20, $67E0)
        lsr a
        lsr a
        lsr a
        lsr a
        lsr a
        sta tbdt
        lda f:$0000A4
        cmp #TB_KAN / 4
        bcc :+
        lda #TB_KAN / 4 - 1
:       asl a
        asl a
        ora tbdt
        tax
        lda tb_ka,x
        cmp tbdk
        bcc @size               ; (never shrinks)
        sta tbdk
@size:  lda tbdk
        jsl TBD_FAR + 3
        bcc @r
        lda #1
        sta tbdirty
@r:     rts

        .include "build/tbdt.inc"
tbdirty: .byte 0                ; TB_BUF holds the door (restore in hr_door)
tbdmiss: .byte 0                ; frames without the door image
tbdk:   .byte 0                 ; growth step (tb_dsz)
tbdw:   .word 0                 ; width - 1
tbdh:   .byte 0                 ; height - 1
tbdof:  .word 0                 ; offset in the tunnel buffer
tbdd:   .byte 0, 0, 0           ; its address there
tbdx:   .word 0                 ; x0
tbdt:   .word 0                 ; (scratch)
tbd_n = * - tbdmain
