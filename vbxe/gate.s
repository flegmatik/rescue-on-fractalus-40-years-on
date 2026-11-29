; gate.s - render once per simulation tick (SPEED-PLAN, render-on-tick),
; in the game's dead code at $9E80 (the rest of $9E70, a native call to
; proj.s since 1.1). mkpatch.py writes it there and patches:
;   $5135 lda #2 / sta $0643 (the 25 Hz tick's reload)  -> jsr htick / nop nop
;   $3EA3, $3EE1 jsr $9BA5 (the frame's start: the terrain decode) -> jsr hgate
; The game advances its world in the VBI every second frame ($0643 counts
; down from 2: the flight, the view's position, heading, pitch, bank on the
; tick; the saucer and other objects on the VBI between). The renderer drew
; up to 50 frames a second, so a state was shown for 1, 2 or 3 VBIs (judder)
; or drawn twice. Now each frame starts right after a tick: every state is
; shown for 2 VBIs. If no tick comes within 3 frames (another VBI routine
; runs), the frame starts anyway. hgon = 0 turns the gate off (mkstate_hr.py
; FREEZE=1: the frozen benchmark never ticks; make UNLOCK=1, the release default since REL1, below).
; Emulation mode, 8-bit registers, bank 0, as the game.
        .p02

        .segment "GATE"
htick:  lda #2                  ; $9E80: as the game's $5135
        sta $0643
        inc htc
        rts
hgate:  lda hgon                ; $9E89
        beq go
        lda #3                  ; frames to wait at most
        sta hto
        lda $D40B
        sta hvc
wt:     lda htc
        cmp hlast
        bne got
        lda $D40B               ; a new frame: VCOUNT went down
        cmp hvc
        sta hvc
        bcs wt
        dec hto
        bne wt
got:    lda htc
        sta hlast
go:     jmp $9BA5
htc:    .byte 0                 ; ticks counted
hlast:  .byte 0                 ; ... at the last frame start
; The gate OFF = unlocked frames, the RELEASE mode since REL1 (make UNLOCK=1, the default; analysis/art1/REL1-notes.md):
; frames as fast as the renderer goes, the world still ticks at 25 Hz in the VBI. FPS50=1 (the measurement carts, snd.s
; f50_vbi / dg_vbi readout) implies it. make UNLOCK=0 (without FPS50): the gate on, the old 25 Hz frame start.
.if .defined(UNLOCK) .or .defined(FPS50)
hgon:   .byte 0                 ; the gate OFF (unlocked frames)
.else
hgon:   .byte 1                 ; the gate on
.endif
hto:    .byte 0
hvc:    .byte 0
