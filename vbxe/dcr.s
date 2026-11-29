; dcr.s - the DCR-8 recorder's tally (2026-11-20; analysis/cockpit-redesign/mock12.py "medium", approved by the user): a red lamp,
; "DCR" and a blinking "LIVE" in the view's top-left corner, from a launch until the docking.  RAM bank $2F (mkcar.py: build/dcr.bin).
;
; Nothing here draws on the screen.  Every list that shows the tally stamps ONE image, DCR_IMG (genhr.py: VRAM $56000, 33 x 18, step
; 33, palette entries 121..123): the flight tail (also with the systems off and in the rescue walk's re-runs), the tube picture, the
; stars, the approach.  This module only changes that image's CONTENT, when the wanted state changes (blank ANTIC step 4, 2026-11-23:
; by a short blitter list from the variants staged in VRAM at boot, genhr.py s4_data / DCR_BL_*, no longer by the CPU through the
; MEMAC A window: see vblit):
;   0 = off (all zero: every stamp is a no-op), 1 = the lamp, DCR and LIVE, 2 = the lamp and DCR (LIVE's rows zero: the blink's dark
;   half; every list restores LIVE's rectangle before its stamp, so the background comes back).
; ON / OFF (every VBI, from the game's own state):
;   - on: the bay doors open for a launch (the launch chain $52D0, the stage $0201 = $69, the doors counter $8A non-zero) and the demo
;     droid's flag $04 is clear (the demo never shows it);
;   - off: the chain switches from the flight's ($4FE1) to the launch chain's (the docking: its stars / growth / tube / doors / bay),
;     the text chain (title, game over, Hall of Fame), or the demo flag set.  (START at the first bay also switches flight -> launch:
;     off for that VBI, then on as the doors open.)
; Blink: a VBI counter, the half period 25 VBIs (PAL) / 30 (NTSC: SET_HW_NTSC); it restarts lit at every switch on.
; Writing: from the VBI when vblit can start its list (no main-code blitter start sequence in flight, the blitter idle); else again
; from panel.s's hud (pck in flight frames, pvbi in the frame-less loops) and the next VBIs.  pend tells panel.s pvx to re-run the
; shown flight buffer's tail when no flight frames are drawn (the rescue walk), so the blink shows there too.
;
; Entries (JSL):
;   $2F0000 dcr_vbi   hires.s fv_main, every VBI of every chain (A8 X8, DBR = 1)
;   $2F0003 dcr_hud   panel.s hmsq (hud): the image again if the VBI could not write it (A8 X16, DBR = 7)
;   $2F0006 pend      (byte) the image changed since panel.s pvx's last re-run (pvx clears it)
;   $2F0007 dcr_bst   panel.s hdash (via hbst, after dbtn; the window is the caller's, not used here) (A8 X16, DBR = 7); A = the button
;                     shadow before dbtn ($FF: the dashboard was uploaded again, panel.s rdsh: the BST tile in VRAM is the pristine one)
; All entries keep the register sizes and DBR; A / X / Y are not kept.
;
; (2026-11-20) THE BOOSTER INDICATOR (analysis/cockpit-redesign/mock13.py "stripes", approved by the user): while the booster runs,
; the dashboard's BST guard (left wing, under L / S / A) flashes: stripes and "BST" bright (on phase) / dim (off phase), 10 / 10 VBIs
; (PAL; 12 / 12 NTSC), starting lit; else the pristine art. Three tiles (pristine, on, off; dash.py bst_tiles) in dash.img's tail
; (RAM bank BST_SB; blank ANTIC step 4: staged in VRAM at boot, BST_BL0..2), copied into DB_IMG by a blitter list (vblit) on change
; (bshown), from panel.s hdash: in flight frames (pck), the frame-less loops (pvbi) and every phase (pvfl), under hdash's own guards
; (the dashboard in VRAM: dbon; the window free).
; The game's booster (rfgame: the B key $4630 -> $4929 -> $4942 stores $72 = 2; the demo droid: $7917 with $04 set): while $72 = 2
; the flight forces the climb and the boost speed every frame ($8C1D: $27 = $30, $22 = $F0) until the flight leaves ($3F45) for
; the docking (launch chain): stars, growth, tube and door ($8D non-zero from $5E2F), docked when $8D is 0 again ($5E49). The
; launch's boost: the tube ($61E7: the same engine call as the B key's, $4E91; $88 = 1 at $61F9 until the tube ends, then the
; stars). ON / OFF, every VBI (bvbi, from dcr_vbi):
;   - docking: on when $72 becomes 2 in the flight chain ($72 <> 2 at the VBI before); off when the flight chain sees $72 <> 2 (a
;     thrust key cancels the game's boost: $72 = $FF), or in the launch chain (stage $69) when $8D falls to 0 after it was
;     non-zero (docked), or in any other chain (text: title, game over);
;   - launch: on while the launch chain runs the tube ($88 <> 0).
;   The demo's own boost shows too (it is the game's); its thrust is left alone.
; THRUST TO MINIMUM (the user: "when booster is activated set thrust to minimum"): at both activations (the docking: $72 becomes 2;
; the launch: $88 becomes non-zero), not in the demo, $6F = 7 (thrust t = 8 - $6F = 1: the lowest flying detent; 8 is the landing
; mode). Only $6F: the speed $22 is the boost's own ($F0, forced every flight frame while $72 = 2) and the next flight's start sets
; it from $6F (its lift-off: $473E lda #7 / jsr $441C). Race-free: the main loop reads $6F only in the thrust keys ($4746, $4760),
; which first store $72 = $FF; this write happens only in a VBI that sees $72 = 2 (the docking) or in the launch (no key handling).
        .p816
        .smart -
        .include "build/hook0syms.inc"  ; H0_CHAIN
        .include "settings.inc"         ; SET_HW_NTSC

CH_LAUNCH = $52D0               ; H0_CHAIN: the launch / bay VBI (also the docking's phases)
CH_TEXT   = $53C5               ; ... the title / score screen
CH_FLIGHT = $4FE1               ; ... the flight (also the idle bay before the first launch)
G_DEMO    = $000004             ; the demo droid flag
G_STAGE   = $000201             ; the game's phase: $69 = the bay / doors / tube
TB_DOOR   = $00008A             ; the bay doors opening (counts down from 43)
        .include "vbxe.inc"             ; VB_* at VBPAGE (assembled for $D6 and $D7: mkreloc.py)
SBLK      = $01D2FF             ; hires.s SB_LOCK: non-zero = a main-code blitter start sequence is in flight (panel.s sbflip's rule)
PAL_HALF  = 25                  ; VBIs a blink half (~0.5 s)
NTSC_HALF = 30
G_BOOST   = $000072             ; the game's flight mode: 2 = the boosters fired
G_TUBE    = $000088             ; the launch tube runs (non-zero)
G_DOCK    = $00008D             ; the docking's growth / tube / door (launch chain, non-zero); 0 again = docked
G_THR     = $00006F             ; thrust: 0 full .. 7 minimum, 8 landing mode (panel.s dthr: t = 8 - min($6F, 8))
THR_MIN   = 7
B_PAL     = 10                  ; VBIs a booster blink half (mock13: ~10 on / 10 off)
B_NTSC    = 12

        .segment "DCR"
        .a8
        .i8
        jmp dcr_vbi             ; $2F0000
        jmp dcr_hud             ; $2F0003
pend:   .byte 0                 ; $2F0006 (panel.s pvx: DCR_PEND)
dcr_bst_v:
        jmp dcr_bst             ; $2F0007 (panel.s hbst: DCR_BST)
on:     .byte 0                 ; the tally is on
want:   .byte 0                 ; the image wanted: 0 off, 1 lit, 2 LIVE dark
shown:  .byte $FF               ; the image in VRAM ($FF: not known yet: the first VBI with the window free writes it blank; hud.img's
                                ; boot upload also writes it blank)
wv:     .byte 0                 ; dwr: the state being written
ph:     .byte 0                 ; the blink: 0 lit, 1 dark
cnt:    .byte 0                 ; VBIs in this half
chn:    .word 0                 ; H0_CHAIN now / at the last VBI
pchn:   .word 0
        .assert pend = $0006, error, "pend must stay at $2F0006 (panel.s DCR_PEND)"
        .assert dcr_bst_v = $0007, error, "dcr_bst's jmp must stay at $2F0007 (panel.s DCR_BST)"
        .include "build/dcrdat.inc"     ; DCR_BL_OFF / LIT / DARK, BST_BL0..2: the lists in VRAM (mkdcr.py; genhr.py s4_bcbs)
        .assert ^DCR_BL_OFF = ^BST_BL2 && ^DCR_BL_LIT = ^BST_BL2 && ^DCR_BL_DARK = ^BST_BL2 && ^BST_BL0 = ^BST_BL2 && ^BST_BL1 = ^BST_BL2, error, "the lists share one 64K bank (vblit)"

; ---- every VBI (A8 X8, DBR = 1 in; the sizes and DBR kept)
dcr_vbi:
        php
        phb
        phk
        plb
        sep #$30
        .a8
        .i8
        rep #$20
        .a16
        lda f:H0_CHAIN
        sta chn
        sep #$20
        .a8
        jsr bvbi                ; (2026-11-20) the booster indicator's state, the thrust at an activation (A8 X8 kept)
        lda f:G_DEMO            ; the demo droid: never
        bne @off
        rep #$20
        .a16
        lda chn
        cmp #CH_TEXT
        beq @off
        cmp #CH_LAUNCH
        bne @keep               ; (the flight chain, or anything else: as it is)
        lda pchn
        cmp #CH_FLIGHT
        beq @off                ; flight -> launch chain: the docking begins (or START at the first bay: on again below next VBI)
        sep #$20
        .a8
        lda f:G_STAGE           ; the doors opening for a launch
        cmp #$69
        bne @keep
        lda f:TB_DOOR
        beq @keep
        lda on
        bne @keep
        lda #1                  ; on, the blink starts lit
        sta on
        stz ph
        stz cnt
        bra @keep
@off:   sep #$20
        .a8
        stz on
@keep:  rep #$20
        .a16
        lda chn
        sta pchn
        sep #$20
        .a8
        lda on                  ; the blink
        beq @w
        ldx #PAL_HALF
        lda f:SET_HW_NTSC
        beq :+
        ldx #NTSC_HALF
:       inc cnt
        txa
        cmp cnt                 ; (C clear: cnt > the half: never; C set and Z: the half is over)
        bne @lit
        stz cnt
        lda ph
        eor #1
        sta ph
@lit:   lda ph
        inc a                   ; 1 lit, 2 dark
@w:     sta want
        jsr dwr                 ; (step 4: a blitter list, when one can start; else hud / the next VBI)
        plb
        plp
        rtl

; ---- panel.s hud (hmsq) (A8 X16, DBR = 7 in; the sizes and DBR kept): the image, when the VBI could not start its list
dcr_hud:
        php
        phb
        phk
        plb
        sep #$20
        .a8
        jsr dwr
        plb
        plp
        rtl

; the image for want into DCR_IMG when it is not there yet (shown): its list started by vblit; then shown = it, pend = 1. Not now
; (vblit: C set): shown stays, the next VBI / hud call tries again. A8 in; X16 out.
        .a8
dwr:    lda want                ; (latched: the VBI may change want meanwhile)
        sta wv
        cmp shown
        beq @x
        rep #$10
        .i16
        ldx #DCR_BL_OFF & $FFFF ; 0: off
        lda wv
        beq @s
        ldx #DCR_BL_LIT & $FFFF ; 1: lit
        cmp #1
        beq @s
        ldx #DCR_BL_DARK & $FFFF        ; 2: LIVE dark
@s:     jsr vblit
        bcs @x
        lda wv
        sta shown
        lda #1
        sta pend
@x:     rep #$10
        .i16
        rts

; (Blank ANTIC step 4, 2026-11-23) The list at ^DCR_BL_OFF:X (X16 = its low word) started and waited for: only when no main-code
; blitter start sequence is in flight (SBLK = 0: every one holds it from before its idle check until after its start; hires.s jpump /
; chunkck / chunkend / hr_appr, panel.s wfix / initbl, pilot.s phud) and the blitter is idle, the rule panel.s sbflip / pvx follow.
; SBLK is held meanwhile, so a VBI that interrupts a main-thread call (hud / hdash from pck) starts nothing of its own on top.  The
; wait (the lists are 250..594 bytes) leaves the blitter idle for whoever comes next: the VBI's later starters (hr_tube, the doors,
; the stars, the docking) and the main code's idle checks see it as it was.  C clear: done; C set: not now.  A8 X16 in and out.
        .a8
        .i16
vblit:  lda f:SBLK
        bne @no
        lda #1
        sta f:SBLK
        lda f:VB_BLIT
        bne @nb                 ; (busy: a list of the frame / the phase still runs)
        rep #$20
        .a16
        txa
        sta f:VB_BLADR          ; BL_ADR0, BL_ADR1
        sep #$20
        .a8
        lda #^DCR_BL_OFF
        sta f:VB_BLADR+2
        lda #1
        BSTART 35
.ifdef DIAGTEST
        BSTART 35               ; (DIAG1's forced-loss test cart, make DIAG=1 DIAGTEST=1: the same START again, on the busy blitter)
.endif
:       lda f:VB_BLIT
        bne :-
        lda #0
        sta f:SBLK
        clc
        rts
@nb:    lda #0
        sta f:SBLK
@no:    sec
        rts

; ============================================================ the booster indicator (2026-11-20; see the top)
; every VBI (from dcr_vbi, chn = H0_CHAIN now): bdk (the docking's boost), the launch's tube, bwant (0 pristine, 1 on, 2 off phase)
; and the thrust at an activation. A8 X8, DBR = $2F.
        .a8
        .i8
bvbi:   rep #$20
        .a16
        lda chn
        cmp #CH_FLIGHT
        beq @fl
        cmp #CH_LAUNCH
        beq @la
        sep #$20
        .a8
        stz bdk                 ; any other chain (the text chain: title, game over, Hall of Fame): off
        bra @lb
@fl:    sep #$20
        .a8
        lda f:G_BOOST
        cmp #2
        bne @f0                 ; not boosting (or a thrust key cancelled the game's boost: $72 = $FF)
        cmp p72
        beq @lb                 ; (boosting since an earlier VBI)
        lda #1                  ; the boosters fired
        sta bdk
        stz bdt
        jsr bthr
        bra @lb
@f0:    stz bdk
        bra @lb
@la:    sep #$20
        .a8
        lda bdk                 ; the docking: on until docked
        beq @lb
        lda f:G_STAGE
        cmp #$69
        bne @lb
        lda f:G_DOCK
        beq @d0
        sta bdt                 ; (its growth / tube / door has begun)
        bra @lb
@d0:    lda bdt
        beq @lb
        stz bdk                 ; docked
@lb:    lda f:G_BOOST
        sta p72
        stz btn                 ; the launch's boost: the tube
        rep #$20
        .a16
        lda chn
        cmp #CH_LAUNCH
        sep #$20
        .a8
        bne @t
        lda f:G_TUBE
        beq @t
        inc btn
        lda btb
        bne @t
        jsr bthr                ; the tube starts
@t:     lda btn
        sta btb
        ora bdk                 ; the indicator on?
        bne @on
        stz bwant               ; off: the pristine tile
        stz bon
        rts
@on:    lda bon
        bne @bl
        inc bon                 ; switched on: the blink starts lit
        stz bph
        stz bcnt
@bl:    ldx #B_PAL
        lda f:SET_HW_NTSC
        beq :+
        ldx #B_NTSC
:       inc bcnt
        txa
        cmp bcnt
        bne @w
        stz bcnt                ; the half is over
        lda bph
        eor #1
        sta bph
@w:     lda bph
        inc a                   ; 1 on, 2 off phase
        sta bwant
        rts

; the thrust to its minimum (not in the demo). A8.
bthr:   lda f:G_DEMO
        bne :+
        lda #THR_MIN
        sta f:G_THR
:       rts

; ---- panel.s hdash (hbst), the window on (A8 X16, DBR = 7 in; the sizes and DBR kept); A = $FF: DB_IMG was uploaded again
dcr_bst:
        php
        phb
        phk
        plb
        sep #$20
        .a8
        rep #$10
        .i16
        cmp #$FF
        bne :+
        stz bshown              ; (the upload wrote the pristine tile)
:       lda bwant               ; (latched: the VBI may change bwant meanwhile)
        sta bv
        cmp bshown
        beq @x
        rep #$20                ; (step 4: tile bv by its list, when one can start; else the next hdash call)
        .a16
        and #$0003
        asl a
        tax
        lda btab,x
        tax
        sep #$20
        .a8
        jsr vblit
        bcs @x
        lda bv
        sta bshown
@x:     plb
        plp
        rtl

btab:   .word BST_BL0 & $FFFF, BST_BL1 & $FFFF, BST_BL2 & $FFFF  ; the tiles' lists (pristine, on, off phase)
bdk:    .byte 0                 ; the docking's boost is on
bdt:    .byte 0                 ; ... and its growth / tube / door has begun ($8D non-zero)
p72:    .byte 0                 ; $72 at the last VBI
btn:    .byte 0                 ; the launch tube runs (this VBI)
btb:    .byte 0                 ; ... at the last VBI
bon:    .byte 0                 ; the indicator is on
bph:    .byte 0                 ; the blink: 0 on, 1 off phase
bcnt:   .byte 0                 ; VBIs in this half
bwant:  .byte 0                 ; the tile wanted: 0 pristine, 1 on, 2 off phase
bshown: .byte $FF               ; the tile in DB_IMG ($FF: not known yet)
bv:     .byte 0                 ; dcr_bst: the tile being written
