; init.s - one-shot VBXE setup, runs from 65C816 high memory ($019000).
; Entered with JML from hook.s initstub inside the VBI (VVBLKI pointed there).
; DLIs are disabled while running outside bank 0: in emulation mode an
; interrupt would return to bank 0.
;   palette 2 = Atari palette (gradient slots are filled in by the hook),
;   palette 1 = black (terrain entries filled in by the hook),
;   P0 = $80 (overlay over COLBAK only), XDL at VRAM $00000,
;   VBI vector stores redirected into the hook (patch.inc); continue in the
;   hook with chain = the flight VBI (the state was saved in flight)
        .p816
        .a8
        .i8
        .include "patch.inc"
NMIEN    = $D40E
VB_VCTL  = $D640
VB_XDL   = $D641
VB_CSEL  = $D644
VB_PSEL  = $D645
VB_CR    = $D646
VB_CG    = $D647
VB_CB    = $D648
VB_P0    = $D655
GAMEVBI  = $4FE1
TAB      = $018000      ; Atari colour -> R[256], G[256], B[256]
PRIO     = $80          ; overlay over COLBAK only (bit 7; PF0-2 = bits 4-6, PM0-3 = 0-3)

        .segment "CODE"
        lda #$40                ; VBI only
        sta NMIEN
        lda #2
        sta VB_PSEL
        lda #0
        sta VB_CSEL
        ldx #0
@p2:    lda f:TAB,x
        sta VB_CR
        lda f:TAB+256,x
        sta VB_CG
        lda f:TAB+512,x
        sta VB_CB
        inx
        bne @p2
        lda #1
        sta VB_PSEL
        lda #0
        sta VB_CSEL
@p1:    sta VB_CR
        sta VB_CG
        sta VB_CB
        inx
        bne @p1
        lda #PRIO
        sta VB_P0
        lda #0
        sta VB_XDL
        sta VB_XDL+1
        sta VB_XDL+2
        patch_vbi
        lda #<GAMEVBI           ; VVBLKI pointed at the init stub, not the game
        sta CHAIN
        lda #>GAMEVBI
        sta CHAIN+1
        lda #$C0                ; the game's NMIEN: VBI + DLI
        sta NMIEN
        jml HOOK_VBI
