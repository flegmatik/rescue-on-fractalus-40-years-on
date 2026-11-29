; hook0.s - bank-0 part of the 2x landscape renderer ($0480-$05DF and
; $B4E2-$B5FF; $05E0-$05FD is hires.s's direct page, $05FF hdraw). The game's
; character set starts at $B600 and must stay intact: glyph 0, the space, is
; its first eight bytes.
; Test switches: SKIP=n leaves out jump table entry n of hires.s (1 = the
; whole ridge routine: no landscape at all; 2 = hr_flush, 3 = frame end;
; 4 calc, 5 approach, 6 tube, 7 door, 8 cockpit colours, 9/10 the DLIs,
; 11 stars); NOBLIT = SKIP=3; NORENDER.
;
; vbi     in VVBLKI for good (the game's VBI routine is in chain, see
;         patch.inc). In flight: overlay on, palette rebuilt when the
;         landscape colours change, overlay flipped together with the game's
;         own buffer flip ($4A and $42 set): it shows the buffer before hdraw
;         (hires.s hr_fend moves hdraw on; four buffers in turn).
;         Then jmp (chain).
; stubs   called from patched game code; switch to native mode and JSL into
;         hires.s in high memory (IRQs masked; NMIs via nmi816.inc).
        .p816
        .a8
        .i8
        .include "nmi816.inc"
        .include "build/hr.inc"

        .include "vbxe.inc"             ; VB_* at VBPAGE (assembled for $D6 and $D7: mkreloc.py)
FLIGHT   = $4FE1
HR       = $01A000              ; hires.s jump table
HRJ_SEG  = HR + 0
HRJ_FLUSH = HR + 3
HRJ_FEND = HR + 6
HRJ_CALC = HR + 9
HRJ_APPR = HR + 12
HRJ_TUBE = HR + 15
HRJ_CKP  = HR + 21
HRJ_STARS = HR + 30
.ifdef DFLIP
HRJ_DFW  = HR + 24              ; (DF1) hires.s dfw: the last frame's starts drained, its deferred flip waited for (hwclr)
HRJ_DFPN = HR + 27              ; (DF1) hires.s dfpn: the queue's rest after the commit, then PNL_VBI (vbipn)
DF_TRAMP = $9F6A                ; (DF1) mkpatch.py: jml hires.s dfvbi in $9E70's dead rest (6 free bytes $9F6A-$9F6F)
.endif
HRJ_VBIW = $110015              ; objs.s ovbi (bank $11)
PNL_VBI  = $120000              ; snd.s snd_vbi (bank $12): the sound service, then JML panel.s pvbi ($07C013: the dashboard's readouts while the rescue waits)
CLRSTUB  = $9FBE                ; mkpatch.py: the frame start's clear -> objs.s oclr
LAUNCH   = $52D0                ; the game's VBI routine of the launch sequence
hdraw    = $05FF                ; overlay buffer being drawn (read by hires.s)
OBJV     = $01DC00              ; object pixels recorded by hobj (hires.s
OBJY     = $01DD00              ; hr_flush plots them, count nobj): bits,
                                ; byte, row address low / high
OBJL     = $01DE00
OBJH     = $01DF00
; Blank ANTIC step 2 (2026-11-23): the shadow of VIDEO_CONTROL and XDL_ADR0..2, in the hardware's order (VB_VCTL, VB_XDL..+2).
; Every runtime writer stores here (hook0 vcset / apxdl / shxdl / tube; hires.s, brf.s, ttl.s, opt.s with sta f:H0_VBSV / H0_VBSX);
; body's commit copies it to the registers first in every VBI (the 1.27 core takes XDL_ADR only at the end of VSYNC). Home: the 4
; bytes $9F22..$9F25 in $9E70's dead rest, free since the top area was retired (mkpatch.py zeroes them with CFULL / HLATCH at
; $9F20 and asserts the place); hook0's own areas are full. Bank 0: hook0 (DBR 0) reaches it absolute, the native units long.
; installer_hr.s sets it to what the launcher left in the registers when it installs this VBI.
vbsv    := $9F22                ; VIDEO_CONTROL
vbsx    := $9F23                ; XDL_ADR0..2
        .assert vbsx = vbsv + 1 && VB_XDL = VB_VCTL + 1, error, "the shadow mirrors VB_VCTL, VB_XDL..+2"
        .assert vbsv = $9F22, error, "the shadow's home (mkpatch.py's $9F20 site zeroes $9F22..$9F25)"

.macro native_call target
.ifdef NORENDER
    .if target <> HRJ_CALC
        .exitmacro
    .endif
.endif
.ifdef SKIP
    .if target = HR + (SKIP - 1) * 3
        .exitmacro
    .endif
.endif
.ifdef NOBLIT
    .if target = HRJ_FEND
        .exitmacro
    .endif
.endif
        php
        sei
        clc
        xce
        rep #$30
        jsl target
        sep #$30
        sec
        xce
        plp
.endmacro

        .segment "CODE"
.ifdef DFLIP
vbi:    jmp DF_TRAMP            ; $0480 (DF1: hires.s dfvbi first, the deferred flip's release; it jumps to body)
.else
vbi:    jmp body                ; $0480
.endif
chain:  .word FLIGHT            ; $0483: the game's current VBI routine
; O4a: while the options page is open (opg, set by opt.s) the game is held: its VBI routine is not run (no input poll, no timers, no
; attract, no register copies), only snd.s (the music, the page) runs through vbipn and the VBI ends as the game's routines end ($E462).
; Blank ANTIC (B2, 2026-11-22): the main thread's Y into $CA first. The game's DLI dispatchers ($49DA / $69FE / $6A13: sty $CA)
; left it there in every DLI, and hires.s reads $CA as the docking's stars phase (G_STARS: the go-out loop's Y at $5DB4 / $5DD1,
; 0..5 then $90..$9A, the main thread waiting in $3CB1 with it); with no DLI any more $CA froze and the docking's stars stayed.
; Y here is still the interrupted code's (the OS NMI entry and nmi816 push it unchanged), as the DLIs saw it.
body:   sty $CA
        lda opg
        beq @game
        jsr commit              ; (step 2) the shadow to the registers first: what opt.s wrote last VBI
        jsr vbipn
        jsr $9B00               ; mkpatch.py TUNESTUB: the game's tune sequencer (only for MUSIC = ORIGINAL and the tune on: $E7)
        jmp $E462               ; XITVBV
; (2026-11-21, VBXE core 1.27) The XDL_ADR write comes FIRST, before any slow work: the 1.27 core takes a new XDL_ADR only at
; the end of VSYNC (manual section 7), a few dozen lines after this VBI starts, not at the overlay's first line. Measured in
; Altirra: the flight flip ran after vbipn and every 25 VBIs (the DCR tally's LIVE blink: dcr.s wimg writes its 594 bytes through
; the MEMAC window in that VBI) it landed at lines 276-279 instead of 249; the approach's switch the same (278-282). A switch
; that misses the latch shows the previous buffer for one more frame, the one the next frame's background fill is clearing.
; (Blank ANTIC step 2, 2026-11-23) Every phase now: the registers are written only by commit, from the shadow (vbsv / vbsx), at
; the VBI's start. The flight's flip and the approach's buffer are decided from the main code's state first (into the shadow),
; then committed, so they still take effect in this VBI; everything later in the VBI (vbiw, vbipn, tube, the game's VBI routine:
; ttl.s) only writes the shadow and shows from the next VBI on (it was landing past the latch anyway). The bytes for it: the
; chain test is inflight's, apxdl runs into commit (apc), @apo no longer writes the approach's XDL a second time (the same value:
; apon / apshow are the main code's, hires.s hr_appr; fv_main only clears apon, and then @apo skipped it too).
@game:  jsr inflight
        bne @off
@on:    lda #1
        jsr vcset
        lda apon                ; just after the planet approach: its last
        beq @flip               ; image (the cockpit's top in it) until the
        lda $42                 ; first flight frame is done, then the flight
        beq @aph                ; XDL at its flip; the next approach starts
        stz apon                ; afresh (stz: the 2 bytes body's sty $CA needs)
        stz apinit
@flip:  lda $4A                 ; the game flips its buffers this VBI ($4A, $42 and hdraw are the main code's:
        beq @cm                 ; nothing in vbipn / vbiw changes them, so the flip is the same one as before)
        lda $42
        beq @cm
        jsr shxdl
.if .defined(FPS) .or .defined(FPS50)
        inc fcnt
.endif
@cm:    jsr commit              ; (step 2) the flip (or the buffer shown so far) and VIDEO_CONTROL 1, now
@col:   jsr vbipn               ; the dashboard's readouts, when no flight frame will draw them;
                                ; panel.s pvfl: the window copy, started right after the flip (sbflip: blitter only)
; the landscape colours (objs.s ovbi -> hires.s hr_calc) AFTER the flip: on a colour step ($DA, $DC, $DD
; changed: the altitude fade, the hit flash) hr_calc takes ~140 scan lines; run before the flip it put the
; XDL switch ~75 lines into the next frame and that frame showed no overlay in the window (the one-frame
; blink of the pillars and the landscape while climbing).
@cw:    jsr vbiw
@out:   jmp (chain)             ; (FPS: hires.s hr_fend shows fcnt once a second; FPS50: snd.s f50_vbi / dg_vbi)
@aph:   jsr apxdl               ; the approach's last image held: its buffer, committed (as @apo did, with vcset(1) above)
        bra @out
@off:   stz defer               ; not in flight: hobj draws at once
        jsr apc                 ; the approach's buffer first (as the flight's flip above), then the commit
        jsr vbiw                ; (the top area's LCD)
        jsr vbipn               ; step 0d: the dashboard's readouts in the phases (panel.s pvbi -> pvfl)
        jsr tube                ; launch bay / tube: the 3D tunnel
        bcs @out
@apo:   lda apon                ; planet approach (hires.s hr_appr): overlay on (its buffer is in the shadow since apc)
        beq @vc                 ; (A = 0: overlay off)
        lda #1
@vc:    jsr vcset
        jmp (chain)

; apc: while the approach shows (apon), its buffer apshow's XDL into the shadow (apxdl: A, X lost), then commit: the shadow
; to the registers, XDL_ADR0..2 before VIDEO_CONTROL (the manual's order; the 1.27 core takes XDL_ADR at the end of VSYNC,
; so any byte order works). A, X lost; C kept.
apc:    lda apon
        beq commit
apxdl:  ldx apshow
        lda apxl,x
        sta vbsx
        lda #>HR_APXDL0
        sta vbsx+1
        stz vbsx+2
commit: ldx #3                  ; X = 3..1: XDL_ADR2..0, X = 0: VIDEO_CONTROL
@l:     lda vbsv,x
        sta VB_VCTL,x
        dex
        bpl @l
.ifdef DEBUG
        jmp dbgc                ; (debug build: the X counter's check, in CODE2: no room here)
.else
        rts
.endif

; A = 1: overlay on (VIDEO_CONTROL = A, in the shadow) and the cockpit's colours in
; palette 0's odd entries; 0: overlay off and the standard ones (ckset)
vcset:  sta vbsv
; A = 1: the cockpit's colours in palette 0's odd entries, 0: the standard
; ones (hires.s hr_ckp), when not already there
ckset:  cmp ckon
        beq :+
        sta ckon
        native_call HRJ_CKP
:       rts
ckon:   .byte 0

; launch, stars phase: until the approach shows its buffer (apon), approach
; buffer 0 cleared with the pillars and the cockpit (hires.s hr_stars);
; C set = overlay done
stars:  lda apon
        bne :+
        lda #1
        jsr vcset
        native_call HRJ_STARS
        sec
        rts
:       clc
        rts


; $B092: jmp hb092 / nop (replaces stx $60 / lda $95): the whole ridge
; segment is done by hires.s hr_seg (the game's routine at 2x, natively)
hb092:  stx $60
        native_call HRJ_SEG
        ldx $60
        rts

; lda #n / sta $42 (frame done) -> jsr hfendN / nop (hires.s hr_fend first, then $42 = n as before; A = n on return
; again. One copy of the native call: the bytes for step 2's commit; hr_fend does not read A)
hfend1: lda #1
        bra fend
hfend2: lda #2
fend:   pha
        native_call HRJ_FEND
        pla
.ifndef DFLIP
        sta $42
.endif
        rts                     ; (DF1: hr_fend keeps A as dfn; hires.s dfvbi writes $42 when the frame's lists are done)

        nmi816_code

        .segment "CODE2"
; In flight the overlay was under all playfield colours (genhr.py PRIO $83, to B3); since blank
; ANTIC (no playfield DMA) and B4 (PRIO $FF: the overlay over everything, no P/M either) the 1x
; playfield is never shown: rows 1-43 still hold only the game's objects (turrets,
; lasers, pilots, ships), no 1x landscape. Nothing reads the playfield back.
; The game's 1x landscape (its outer byte columns, game columns $2C-$3F,
; $C0-$D3, were the only part that showed below the 86-line view) is now
; under the overlay too: the view's last CK_TRI lines (rows 44-47) cover it
; (session 8). So hsky no longer fills anything and hr_seg records no 1x
; pixels: the buffer stays as the game's clear left it (0 = COLBAK, the
; overlay is above it). The objects are at 2x (objs.s), so only what falls
; back to 1x is drawn there; in flight the clear is objs.s oclr (the bytes
; drawn), else the game's $AAB0.
;
; jsr $AAB0 (wait for the flip, clear; X = buffer offset) -> jsr hfstart.
; In flight this is deferred to hsky: the landscape ($A06F: the ridges by
; hires.s, objects such as turrets by $A41C) draws into the third overlay
; buffer and only records its object pixels, so it runs while the previous
; frame still waits for its flip. The overlay buffer to draw into was
; already cleared: hr_fend chained its background copy after the sky.
hfstart:
        jsr inflight
        bne hwclr
        lda #$80
        sta defer
        rts
hwclr:
.ifdef DFLIP
        php                     ; (DF1) hires.s dfw: the last frame's starts drained, its deferred flip done (X, Y kept)
        sei
        clc
        xce
        jsl HRJ_DFW
        sec
        xce
        plp
.endif
@w:     lda $42                 ; the previous frame must be on screen first
.ifdef PROF
        beq :+
        inc spin                ; idle time, read by hires.s
        bne @w
        inc spin+1
        bra @w
:
.endif
.ifndef PROF
        bne @w                  ; (with PROF the loop above only exits at 0)
.endif
        jmp CLRSTUB             ; in flight only the bytes drawn (objs.s oclr), else $AAB0

; jsr $ABA8 (sky fill, X = buffer offset) -> jsr hsky: nothing in flight.
; Its fill is only the outer 5 + 5 byte columns (rows 0-42), and those are
; under the overlay now: rows 0-43 by the view (PRIO $83; $FF since B4), rows 44-47 by its
; last CK_TRI lines (the cockpit's top composited in). The buffer stays as
; the clear left it (0 = COLBAK, overlay above), so hr_seg records no 1x
; pixels any more either and hr_flush only plots the game's objects.
hsky:   stx hsx
        lda defer
        beq :+
        stz defer               ; (stz: step 2's debug bytes)
        jsr hwclr               ; the deferred wait and clear
:       native_call HRJ_FLUSH   ; the recorded object pixels
        ldx hsx
        jsr inflight
        bne @full
        rts
@full:  jmp $ABA8

; $A442 in the object plotter $A41C: ora ($80),y / sta ($80),y -> jsr hobj /
; nop. While defer has bit 7 (in flight: from hfstart, and again after each
; flush, objs.s oflush) the pixel is recorded instead, plotted by the flush
; at hsky or at the frame end and noted for oclr (at most 255 per flush;
; more are dropped). A, X, Y as the game expects (A is
; not used after it).
hobj:   sta objf            ; (an object pixel this frame: hires.s pl_clear)
        bit defer
        bmi @rec
        ora ($80),y
        sta ($80),y
        rts
@rec:   phx
        pha
        lda nobj
        tax
        inc a
        beq @drop
        sta nobj
        pla
        sta f:OBJV,x
        tya
        sta f:OBJY,x
        lda $80
        sta f:OBJL,x
        lda $81
        sta f:OBJH,x
        plx
        rts
@drop:  pla
        plx
        rts

; jsr $68F9 (planet approach, every 2nd frame) -> jsr happr: the game's
; effect, then the limb at 2x (hires.s hr_appr)
happr:  jsr $68F9
        native_call HRJ_APPR
        rts

shxdl:  ldx hdraw               ; show what was just drawn (into the shadow: body commits it next)
        lda prv,x
        tax
        lda xdl_l,x
        sta vbsx
        lda xdl_m,x
        sta vbsx+1
        stz vbsx+2
        rts

; Launch bay and tube (the launch VBI with the bay's DLIs, $69xx): the doors
; while closed (hires.s hr_door), then the doors opening and the 3D tunnel
; (hr_tube; both set the XDL and the palettes). C set: done.
tube:   lda chain
        cmp #<LAUNCH
        bne @no
        lda chain+1
        cmp #>LAUNCH
        bne @no
.ifndef PROF
        jsr dockcheck           ; (PROF builds are flight benchmarks only)
        bne @dockoff
.endif
        lda $0201
        cmp #$69
        beq :+
        jmp stars               ; (launch, $6Axx: stars / approach)
:
        lda $8A
        beq :+
        sta tbrev               ; the doors are opening
:       lda #1
@tube:
        jsr vcset               ; (VIDEO_CONTROL into the shadow, shows from the next VBI; the cockpit colours)
        native_call HRJ_TUBE
        sec
        rts
@dockoff:
        stz tbrev               ; level complete: the tunnel ends at the bay
                                ; wall/doors; hr_tube with tbrev = 0 draws the
        lda #1                  ; 2x door image (hr_door) with the level text
        bra @tube
@no:    stz tbrev               ; (stz: step 2's debug bytes; the caller reloads A)
        stz drstep
        clc
        rts
drstep: .byte 0                 ; hr_door's step
; The byte variables live in the last six bytes of the low hook area: the
; second hook area must stop at $B5FF, the game's character set starts at
; $B600 (glyph 0, the space, is its first eight bytes).
        .segment "VARS"
tbrev:  .byte 0                 ; the doors have started opening
hsx:    .byte 0
defer:  .byte 0                 ; $80: object pixels recorded (in flight)
nobj:   .byte 0                 ; object pixels recorded (hires.s resets it)
objf:   .byte 0                 ; object pixels drawn (hires.s pl_clear resets it)
dockview: .byte 0
        .segment "CODE2"

; Z = in flight (the game's VBI routine is the flight one)
.ifdef DEBUG
; the debug build's check of commit's XDL_ADR write (make DEBUG=1: snd.s DBG_E counts it in X when outside lines 248..271).
; vbxe.inc XDLCHK without its A / P saves (A is free after commit, dbg_e keeps P itself; the bytes): a jsl works in
; emulation mode, and dbg_e is 8-bit code with long addressing only (X 8-bit here: it uses none)
dbgc:   lda #0                  ; A = 0: an XDL_ADR write
        jsl DBG_E
        rts
.endif
inflight:
        lda chain
        cmp #<FLIGHT
        bne :+
        lda chain+1
        cmp #>FLIGHT
:       rts
.ifdef NMIT
ntmp:   .byte 0
nmit:   .word 0
.endif
.ifdef PROF
spin:   .word 0
.endif

; Docking / level complete: the game's own door with the current level and
; the next-level sequence are the reference (the 2x door/tunnel images do not
; reproduce them), so while the status line shows "LEVEL ..."/"BONUS ..." the
; overlay is switched off and the game's 1x display shows. It comes back when
; the next phase (stars/approach, $0201 != $69) starts.
.ifndef PROF
dockcheck:
.ifdef DFLIP
        lda $32B7               ; (DF1: absolute, DBR = 0 here as for every hook0 variable: the 2 bytes hwclr's call needs)
.else
        lda f:$32B7             ; the status line's first character
.endif
        and #$7F
        cmp #$2C                ; "LEVEL COMPLETE"
        beq @set
        cmp #$22                ; "BONUS POINTS"
        beq @set
.ifdef DFLIP
        lda $0201               ; (DF1, as above)
.else
        lda f:$0201
.endif
        cmp #$69
        beq :+
        lda #0
        sta dockview
:       lda dockview
        rts
@set:   lda #1
        sta dockview
        rts
.endif

        .segment "CODE"

; objs.s ovbi: the landscape colours (hires.s hr_calc when they changed)
; and the top area's LCD characters
; (step 2: vbiw runs into vbipn's return, the native_call tail written out once: the bytes for the commit. vbipn's own frame,
; php + jsl, is the one snd.s dbg_vbi's DBG_FPC counts.)
vbiw:
.ifndef NORENDER
        php
        sei
        clc
        xce
        rep #$30
        .a16
        .i16
        jsl HRJ_VBIW
        bra ncret
.endif
        .a8
        .i8
vbipn:
.ifndef NORENDER
        php
        sei
        clc
        xce
        rep #$30
        .a16
        .i16
.ifdef DFLIP
        jsl HRJ_DFPN            ; (DF1) the deferred flip's queue after the commit, then PNL_VBI
.else
        jsl PNL_VBI
.endif
ncret:  sep #$30
        .a8
        .i8
        sec
        xce
        plp
.endif
        rts
.if .defined(FPS) .or .defined(FPS50)
fcnt:   .byte 0
.endif
.assert HR_NBUF = 4, error, "xdl_l, xdl_m, prv: four buffers"
xdl_l:  .byte <(HR_XDLS - 3 * $40), <(HR_XDLS - 2 * $40), <(HR_XDLS - $40), <HR_XDLS
xdl_m:  .byte >(HR_XDLS - 3 * $40), >(HR_XDLS - 2 * $40), >(HR_XDLS - $40), >HR_XDLS
prv:    .byte 3, 0, 1, 2
.assert >HR_APXDL0 = >HR_APXDL1, error, "approach XDLs in one page"
apxl:   .byte <HR_APXDL0, <HR_APXDL1
apon:   .byte 0                 ; approach overlay on (set by hires.s)
apshow: .byte 0                 ; ... buffer to show
apinit: .byte 0                 ; ... palette 3 done (hires.s)
opg:    .byte 0                 ; the options page is open (opt.s): the game's VBI is held
