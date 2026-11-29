; snd.s - the sound driver (bank $12, linear $120000): the settings block, the OPTION key (the detection moved to hwd.s, 2026-11-20).
;
; The music itself is music.s (bank $22); this driver proves whether a second POKEY exists, holds the settings block and passes the OPTION
; key to the options page (opt.s, bank $24: O4a; the page edits the block):
;   The music mode is SET_MUSIC of the settings block (settings.inc; O3: the block lives here, at $120010, and holds the detection results too):
;   0 AUTO      the Covox song (music.s / cvx.s) when a Covox is available, else stereo (two POKEYs) when a second POKEY is proven, else the single POKEY song
;   1 COVOX     the same (the options page warns "COVOX: NONE FOUND" when there is no Covox)
;   2 STEREO    the stereo song; no second POKEY proven: the single POKEY song plays instead
;   3 MONO      the single POKEY song on POKEY 1
;   4 ORIGINAL  the game's own tune
;   5 OFF       no title music (the game's tune is muted, the POKEYs silent; the game's sound effects are untouched)
;
; Entries (a jump table at $120000; JSLs; both keep A, X, Y, the direct page and the data bank):
;   $120000 snd_vbi    the per-VBI service, called by hook0.s's vbipn in place of panel.s pvbi (it chains to pvbi at the
;                      end: JML, so pvbi's RTL returns to hook0): the title music's tick (music.s); while the options page is open
;                      (H0_OPG) the page's VBI (opt.s) and no pvbi (hook0.s does not run the game's VBI either); else the OPTION
;                      key: a press opens the page (opt.s opt_open: only the bay idle / the title / score screen accept it)
;   $120004 snd_init   once at boot (launch_side.s; native, M and X 16): the settings' defaults, the page's picture
;
; Detection: hwd.s (bank $30) runs once at boot just before snd_init (the PokeyMAX / second POKEY / PAL / VBXE page, probe3's tested
; order, moved there unchanged) and fills the read-only results of the block (SET_HW_*); snd_init no longer touches them.
        .p816
        .smart -
        .include "settings.inc"
        .include "hw.inc"               ; HW_MIRR / HW_CVXRB (hwd.s): the availability masks
        .include "build/hook0syms.inc"
        .include "vbxe.inc"             ; VB_* at VBPAGE (assembled for $D6 and $D7: mkreloc.py): the palette owner's writes

; ----------------------------------------------------------------- hardware (long addresses: any data bank)
P_CONSOL  = $00D01F

PVBI      = $07C013             ; panel.s pvbi

        .segment "SND"
        jml $120000 + vbi_entry           ; $120000
        jml $120000 + snd_init            ; $120004
busy:   .byte 0                 ; $120008 (SND_BUSY, settings.inc): the page's VBI is running (OPT_VBI), set only while OPG; ttl.s sets it (with H0_OPG)
        .assert busy = SND_BUSY & $FFFF, error, "settings.inc SND_BUSY"      ; around its SIO (H2: the name entry's disk write), so that nested NMIs return at once
avcov:  .byte $01               ; $120009 SET_AVCOV: the COVOX choices usable here (snd_init; AUTO only until then)
avmus:  .byte $01               ; $12000A SET_AVMUS: the MUSIC choices usable here
cvauto: .byte 0                 ; $12000B SET_CVAUTO: the Covox COVOX AUTO plays on (0 none, 1 D280)
        .assert avcov = SET_AVCOV & $FFFF, error, "settings.inc SET_AVCOV"
        .assert avmus = SET_AVMUS & $FFFF, error, "settings.inc SET_AVMUS"
        .assert cvauto = SET_CVAUTO & $FFFF, error, "settings.inc SET_CVAUTO"
.ifdef DEBUG
        jml $120000 + dbg_e     ; $12000C DBG_E (vbxe.inc, debug builds only): an XDL_ADR write / a 1x fallback object, counted
.else
        .res $10-$0C            ; $12000C..$12000F: free
.endif
; (SHIFT8, analysis/ntsc/SHIFT8-notes.md) the test builds' ANTIC counter lines (DEBUG / DIAG / FPS50 below): DL_NBL blank-8
; entries above them: 27 = lines 8..223 (the old overlay), 28 = lines 8..231 (below the overlay moved 8 lines down)
.ifdef SHIFT8
DL_NBL = 28
.else
DL_NBL = 27
.endif
; the settings block (settings.inc): $120010..$12002F.  Defaults are written by snd_init (long addressing, SET_*); the results
; are hwd.s's (snd_init reads vbxp below; DBR = $12 here).  They are labels, not equates: an equate below $100 would assemble as DIRECT PAGE
; addressing (the game's zero page, DP is not this bank's).
setblk: .res SET_SAVE_LEN       ; the saved settings
idv:    .res 1                  ; $D20C as read
vok:    .res 1                  ; 0 no PokeyMAX, 1 version string plausible, 2 not
cap:    .res 1
res:    .res 1
p2ok:   .res 1                  ; a second POKEY is proven
isntsc: .res 1
cvxf:   .res 1                  ; a Covox is proven (1: $D280; 2 / 3, $D600 / $D700, are never detected)
vbxp:   .res 1                  ; SET_COVOX value that is the VBXE's page (2 D600, 3 D700), 0 none found
ver:    .res 8                  ; the version string
        .assert setblk = SET_BASE & $FFFF, error, "settings block moved: settings.inc SET_BASE"
        .assert idv = SET_HW_ID & $FFFF, error, "settings.inc SET_HW_ID"
        .assert vbxp = SET_HW_VBX & $FFFF, error, "settings.inc SET_HW_VBX"
        .assert vok = SET_HW_MAX & $FFFF, error, "settings.inc SET_HW_MAX"
        .assert cap = SET_HW_CAP & $FFFF, error, "settings.inc SET_HW_CAP"
        .assert res = SET_HW_RES & $FFFF, error, "settings.inc SET_HW_RES"
        .assert p2ok = SET_HW_P2 & $FFFF, error, "settings.inc SET_HW_P2"
        .assert isntsc = SET_HW_NTSC & $FFFF, error, "settings.inc SET_HW_NTSC"
        .assert cvxf = SET_HW_COVOX & $FFFF, error, "settings.inc SET_HW_COVOX"
        .assert ver = SET_HW_VER & $FFFF, error, "settings.inc SET_HW_VER"
; Blank ANTIC step 3 (2026-11-23): the palette's one owner (pq_* below). Fixed entries for the other units (vbxe.inc PV_*):
pv_cbj: jml $120000 + pv_cb     ; $120030 PV_CB: the CB write of the virtual palette registers (jsl in place of sta f:VB_CB)
pv_poj: jml $120000 + vpoff     ; $120034 PV_VPOFF: panel.s poff from the VBI (hires.s hr_tube), in VBI mode
pv_ppj: jml $120000 + rpphp     ; $120038 PV_RPPHP: panel.s pphp2 requested by the main thread (hires.s hr_appr): pqd runs it
; the virtual palette registers, in the hardware's order (CSEL, PSEL, CR, CG; then the blue byte of the entry being put, the slot
; hires.s ap_pal's indexed CR / CG / CB store reaches with X = 2)
pv_csel: .byte 0                ; $12003C PV_CSEL
pv_psel: .byte 0                ; $12003D PV_PSEL
pv_cr:  .byte 0                 ; $12003E PV_CR
pv_cg:  .byte 0                 ; $12003F PV_CG
pv_bl:  .byte 0                 ; $120040 PV_CBX
pq_vm:  .byte 0                 ; 1: VBI mode (vpoff); saved with the five above on the stack (vcall)
        .assert pq_vm = pv_csel + 5, error, "vcall saves pv_csel .. pq_vm as one block"
        .assert pv_cbj = PV_CB & $FFFF && pv_poj = PV_VPOFF & $FFFF && pv_ppj = PV_RPPHP & $FFFF, error, "vbxe.inc PV_ entries"
        .assert pv_csel = PV_CSEL & $FFFF && pv_psel = PV_PSEL & $FFFF && pv_cr = PV_CR & $FFFF && pv_cg = PV_CG & $FFFF, error, "vbxe.inc PV_ registers"
        .assert pv_bl = PV_CBX & $FFFF && ^PV_CB = $12, error, "vbxe.inc PV_CBX"
CVX_PUMP   = $260004            ; cvx.s (bank $26): the Covox sample clock
CVX_ON     = $26000C            ; ... a creature sound is playing (a word)
CVM_BUILD  = $26001C            ; cvx.s: all Covox volume tables for the current SET_CVOL (~15 ms; boot only)
CVX_RF     = $26000F            ; (CVXREST) cvx.s: bit 0 = the Covox's ramp down to $00 is due (SND2)
CVX_RVBI   = $260020            ; (CVXREST) cvx.s cvx_rvbi: one VBI of that ramp
MUS_VBI    = $220000            ; music.s (bank $22): the title music
MUS_INIT   = $220004
MUS_OPT    = $220008
OPT_INIT   = $240000            ; opt.s (bank $24): the options page
OPT_OPEN   = $240004
OPT_VBI    = $240008
TTL_INIT   = $2A0000            ; ttl.s (bank $2A): the title screen's overlay picture
OPG        = H0_OPG             ; hook0.s: the options page is open (the game's VBI is held)

; ------------------------------------------------------------------ save / restore (native, any widths on entry)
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
        plb                     ; DBR = $12: the variables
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

; ================================================================== snd_vbi
        .a8
        .i16
vbi_entry:
        ENTER
.ifdef DEBUG
        jsr dbg_vbi             ; (make DEBUG=1) the on-screen counters below the overlay (dbg_vbi, end of this file)
.endif
.ifdef DIAG
        jsr dg_vbi              ; (make DIAG=1, test carts) the lost-START lines below the overlay (dg_vbi, below)
.endif
.if .defined(FPS50) .and .not .defined(DIAG)
        jsr f50_vbi             ; (make FPS50=1, measurement cart) the flips-per-second line below the overlay (f50_vbi, below)
.endif
        lda f:OPG
        beq @go
        lda busy                ; the options page is open and this VBI's work (the Covox song's start / volume tables take ~10 frames) overran:
        bne @skip               ; the next NMI re-entered here and drew the page's items twice at once (the COVOX line showed the SAVE text).
        inc busy                ; The page's code is not re-entrant: a VBI that finds the previous one still running does nothing.
@go:    jsr pqd                 ; (blank ANTIC step 3) the main thread's palette entries, right after hook0's commit of XDL / VCTL
        lda f:CVX_ON            ; a creature sound is playing: its Covox sample clock (cvx.s) is polled here too
        beq :+
        jsl CVX_PUMP
:
.ifdef CVXREST
        lda f:CVX_RF            ; (SND2) after a Covox sound / song: the registers ramp from $80 down to $00, a step per VBI
        lsr a
        bcc :+
        jsl CVX_RVBI
:
.endif
        jsl MUS_VBI             ; the title music (music.s): the tune flag, the tick clock, a tick
        lda f:OPG
        beq @game
        jsl OPT_VBI             ; the options page is open: its VBI; the game's VBI (pvbi too) is held
        stz busy
@skip:  LEAVE
        rtl
@game:  stz busy                ; (the page was left in this VBI: opt_vbi cleared OPG)
        jsr vbi_opt             ; the OPTION key
        LEAVE
        jml PVBI                ; the dashboard (pvbi): its RTL returns to hook0's JSL

; the OPTION key: a press (edge) asks the options page to open (opt.s checks that the game is in a state for it)
        .a8
        .i16
vbi_opt:
        lda f:P_CONSOL
        and #4                  ; 0 = OPTION held
.ifdef OPTTEST
        sta tmp                 ; test builds only (make SNDFLAGS=-DOPTTEST): the debugger forces OPTION with bit 0 of $01EF40
        lda f:$01EF40
        and #1
        beq :+
        stz tmp
:       lda tmp
.endif
        sta cur
        lda prev
        sta tmp                 ; the previous state
        lda cur
        sta prev
        lda cur
        bne @x                  ; released
        lda tmp
        beq @x                  ; was held already
        jsl OPT_OPEN
@x:     rts

; ================================================================== the palette's one owner (blank ANTIC step 3, 2026-11-23)
; Only this code writes PSEL / CSEL / CR / CG / CB at run time from the main thread's side, and it does so only inside the VBI
; (pqd), right after hook0's commit of VIDEO_CONTROL / XDL_ADR (body: commit, then vbipn -> here, in every path). The main thread's
; writers (pilot.s ppal / dpal2 / apal, objs.s pal, saucer.s pal, panel.s colours / pck's chain, hires.s ap_pal, and panel.s
; poff's dpblack / dpbay when hires.s hr_appr calls poff) store into the virtual registers PV_CSEL / PV_PSEL / PV_CR / PV_CG (vbxe.inc,
; same byte count as the VB_ stores) and call PV_CB (jsl, same byte count as sta f:VB_CB) for the CB write, which puts the entry
; into a shadow of the four palettes and, the first time, its id into a ring. A main thread interrupted halfway never leaves a
; half-written sequence in the hardware: before, the VBI's own writers (hr_calc's palent, the tube's, ...) could move CSEL / PSEL
; between its CSEL and its CR / CG / CB (pilot.s ppal / pent vs hr_calc, 2026-11-21). The VBI's own writers still write the
; registers directly (they run after pqd in the same VBI, nothing interrupts them; no main thread writer shares their entries).
; Shadow + dirty flag: an entry the main thread changes many times between two VBIs (objs.s pal while $DA / $DB flash) is
; written once, with its latest value; at most 1024 ids can be pending, the ring holds 1025 (it never overflows).
; panel.s pphp2 (the phases' pillar entries, the bay's fades) stays a VBI writer (hr_tube, stsafe: direct, as before); hr_appr's
; one main-thread call of it is a request (PV_RPPHP) that pqd runs just before the queue: pphp first, then ap_pal's queued
; entries over it, the order hr_appr wants.
PQ_RING   = 1025                ; ring slots (ids: palette * 256 + index, 0..1023)
PQ_BUDGET = 256                 ; entries a VBI writes at most (the rest: the next VBI)
PN_POFF   = $07C006             ; panel.s poff (jump table)
PN_PPHP   = $07C03A             ; panel.s pphp2 (jump table)

; PV_CB (jsl, in place of sta f:VB_CB): A (low byte) = the blue value; the entry is palette PV_PSEL & 3, index PV_CSEL, red PV_CR,
; green PV_CG. Then PV_CSEL + 1 (the hardware's CB advances CSEL; PSEL stays, also over 255 -> 0). Main mode (pq_vm = 0): into the
; shadow and the ring (pq_lock set meanwhile: pqd skips a VBI that interrupted it). VBI mode (pq_vm = 1, vpoff): the
; five registers written at once, as the routine's own stores did before. Native mode, any register sizes, any DBR / D; A, X, Y,
; P, DBR and D kept.
        .a16
        .i16
pv_cb:  php
        rep #$30
        pha
        phx
        phb
        phk
        plb                     ; DBR = $12
        sep #$20
        .a8
        sta pv_bl
        lda pq_vm
        bne @dir
        inc pq_lock
        lda pv_psel
        and #3
        xba
        lda pv_csel
        tax                     ; X = palette * 256 + index (X16: TAX moves B too)
        lda pv_cr
        sta sh_r,x
        lda pv_cg
        sta sh_g,x
        lda pv_bl
        sta sh_b,x
        lda pq_dt,x
        bne @un                 ; already pending: the drain takes this newer value
        inc a
        sta pq_dt,x             ; (flagged before the tail moves: a drain in between does not see it, the next one does)
        rep #$20
        .a16
        txa
        ldx pq_tail
        sta pq_ring,x
        inx
        inx
        cpx #PQ_RING * 2
        bcc :+
        ldx #0
:       stx pq_tail
        sep #$20
        .a8
@un:    stz pq_lock
        bra @in
@dir:   lda pv_psel
        sta f:VB_PSEL
        lda pv_csel
        sta f:VB_CSEL
        lda pv_cr
        sta f:VB_CR
        lda pv_cg
        sta f:VB_CG
        lda pv_bl
        sta f:VB_CB
@in:    inc pv_csel
        rep #$30
        plb
        plx
        pla
        plp
        rtl

; pqd (vbi_entry, A8 X16, DBR = $12; A, X, Y lost): the pending entries to the hardware, oldest first, PQ_BUDGET at most; PSEL
; written when it changes, CSEL when it is not the previous entry's + 1. Palette 0 selected after (the phases' convention).
; First a requested pphp2 (PV_RPPHP), written directly as any VBI writer.
        .a8
        .i16
pqd:    lda pq_vm
        beq :+
        rts                     ; this VBI is nested in one that is inside vpoff: all of it next VBI
:       lda pq_rq
        beq @q
        stz pq_rq
        rep #$30
        jsl PN_PPHP             ; (it keeps P: A16 X16 back)
        sep #$20
@q:     lda pq_lock
        bne @r                  ; the main thread is inside pv_cb: the queue next VBI
        ldx pq_head
        cpx pq_tail
        beq @r
        ldy #PQ_BUDGET
        lda #$FF
        sta pq_lp               ; (no palette selected yet)
@l:     rep #$20
        .a16
        lda pq_ring,x
        inx
        inx
        cpx #PQ_RING * 2
        bcc :+
        ldx #0
:       stx pq_head
        tax                     ; X = the id
        sep #$20
        .a8
        stz pq_dt,x
        xba                     ; A = the palette, B = the index
        cmp pq_lp
        beq @same
        sta pq_lp
        sta f:VB_PSEL
        xba
        bra @cs
@same:  xba
        cmp pq_nc
        beq @rgb
@cs:    sta f:VB_CSEL
@rgb:   inc a
        sta pq_nc               ; CSEL after this entry's CB
        lda sh_r,x
        sta f:VB_CR
        lda sh_g,x
        sta f:VB_CG
        lda sh_b,x
        sta f:VB_CB
        dey
        beq @d
        ldx pq_head
        cpx pq_tail
        bne @l
@d:     lda #0
        sta f:VB_PSEL
@r:     rts

; vpoff (jsl from the VBI: hires.s hr_tube): panel.s poff with PV_CB in VBI mode (its writes, dpblack / dpbay, go to the registers
; at once, as before; hr_appr's main-thread call of poff queues them). The virtual registers and the mode are saved on the stack
; around it (the VBI may have interrupted the main thread inside a sequence of them; a nested VBI, one that came while a long one
; still ran, may call it inside the outer one's call: each level puts back what it found) and the palette the routine selected
; last is selected after, as its own PSEL store left it. Any sizes in; A, X, P kept.
.macro vcall target
        .local @s, @p, @n, @r
        php
        rep #$30
        .a16
        .i16
        pha
        phx
        sep #$20
        .a8
        ldx #5                  ; pv_csel .. pv_bl, pq_vm
@s:     lda f:$120000 + pv_csel,x
        pha
        dex
        bpl @s
        lda #$FF                ; (no palette selected by the routine yet)
        sta f:$120000 + pv_psel
        lda #1
        sta f:$120000 + pq_vm
        rep #$30
        .a16
        jsl target              ; (it keeps P: A16 X16 back)
        sep #$20
        .a8
        lda f:$120000 + pv_psel
        cmp #$FF
        beq @n                  ; (it selected none: the hardware's PSEL untouched, as before)
        sta f:VB_PSEL
@n:     ldx #0
@r:     pla
        sta f:$120000 + pv_csel,x
        inx
        cpx #6
        bne @r
        rep #$30
        .a16
        plx
        pla
        plp
        rtl
.endmacro
        .a16
        .i16
vpoff:  vcall PN_POFF

; rpphp (PV_RPPHP, jsl from the main thread: hires.s hr_appr): panel.s pphp2 wanted; pqd runs it at the next VBI's start. All kept.
rpphp:  php
        sep #$20
        .a8
        pha
        lda #1
        sta f:$120000 + pq_rq
        pla
        plp
        rtl

pq_rq:  .byte 0                 ; 1: pphp2 requested (rpphp)
pq_lock: .byte 0                ; pv_cb in main mode is changing the shadow / ring
pq_head: .word 0                ; ring offsets (2 bytes a slot)
pq_tail: .word 0
pq_lp:  .byte 0                 ; pqd: the palette selected
pq_nc:  .byte 0                 ; pqd: CSEL after the last CB

        .a8
        .i16
snd_init:
        ENTER
        ldx #0                  ; the saved settings: all zero (reserved bytes), then the defaults.  The detection results behind
        lda #0                  ; them (SET_HW_*) are hwd.s's (bank $30, run just before): not touched here
:       sta f:SET_BASE,x
        inx
        cpx #SET_SAVE_LEN
        bne :-
        lda #SET_MAGIC_V
        sta f:SET_MAGIC
        lda #SET_VER_V
        sta f:SET_VER
        lda #MUS_AUTO
        sta f:SET_MUSIC
        lda #15
        sta f:SET_PVOL          ; 15 = the music as recorded
        sta f:SET_CVOL          ; Covox: full (issue 19: it was too quiet)
        lda #0
        sta f:SET_COVOX         ; AUTO
        ; the availability masks (settings.inc SET_AVCOV / SET_AVMUS / SET_CVAUTO; hwd.s's results are final now)
        lda #$1F                ; COVOX: AUTO, D280, D600, D700, OFF
        sta avcov
        lda f:HW_MIRR
        beq @d2                 ; $D280 is no POKEY 1 mirror: a separate device decodes it
        lda cvxf
        beq @n2
        lda f:HW_CVXRB
        cmp #1
        beq @d2                 ; the PokeyMAX Covox: its registers and the read-back say so
@n2:    lda #$02                ; else a write to $D280 would land on POKEY 1's AUDF1: no D280
        trb avcov
@d2:    lda vbxp                ; the VBXE's page (2 D600 / 3 D700) is never a Covox
        cmp #2
        bne :+
        lda #$04
        trb avcov
:       lda vbxp
        cmp #3
        bne :+
        lda #$08
        trb avcov
:       lda #$3F                ; MUSIC: AUTO, COVOX, STEREO, MONO, ORIGINAL, OFF; STEREO only with a proven second POKEY
        sta avmus
        lda p2ok
        bne :+
        lda #$04
        trb avmus
:       stz cvauto              ; AUTO's Covox: the detected one (only ever D280) when D280 is usable
        lda cvxf
        cmp #1
        bne :+
        lda avcov
        and #$02
        beq :+
        lda #1
        sta cvauto
:
@done:  lda vbxp               ; a Covox choice that is the VBXE's page (old saved settings later: O5) counts as AUTO
        beq @nv
        cmp f:SET_COVOX
        bne @nv
        lda #0
        sta f:SET_COVOX
@nv:    jsl CVM_BUILD           ; the Covox music's volume tables, here and now: never inside an interrupt (the page rebuilds by slices)
        jsl MUS_INIT            ; the title music's streams unpacked (music.s)
        jsl OPT_INIT            ; the options page's picture unpacked (opt.s)
        jsl TTL_INIT            ; the title screen's picture unpacked (ttl.s)
        LEAVE
        rtl

; ------------------------------------------------------------------ variables (RAM; zero from the cart)
cur:    .byte 0
prev:   .byte 0                 ; OPTION as last seen (0 = held; at power-up: held, so a key held at boot is no press)
tmp:    .byte 0
.if .defined(FPS50) .and .not .defined(DIAG)
; ================================================================== the measurement cart's frame rate line (make FPS50=1; test only)
; (With DIAG=1 as well, DIAGFPS: not built; dg_vbi below shows FPS / LO on its second line.)
; The 25 Hz gate is off in this build (gate.s hgon = 0): the renderer flips as fast as it can (the world still ticks at 25 Hz).
; One ANTIC mode 6 text line below the overlay (scan lines 224..231, the debug build's place, DL and page-1 text; DMACTL playfield
; width 2: hires.s HR_DMW, mkpatch.py's VSTUB), rewritten every VBI:
;   FPS nn  LO nn  HI nn
;   FPS  the overlay flips (hook0.s fcnt, counted at the flip) in the last 50 VBIs (1 s PAL), updated once a second
;   LO / HI  the lowest / highest FPS of a full second of rendering since the reset ("--" until the first one). A second counts
;        only when the seconds before and after it had flips too (the edges of the flight, a landing, the docking, the options
;        page are partial seconds), so the value shows one second late. Reset when the flight VBI ($4FE1) becomes hook0's
;        chain again (each launch; after the planet approach / a landing as well when the chain changes there).
F5_DL     = $0003C0             ; as DBG_DL: 27 x $70 (216 blank lines), $46 + the text (mode 6, LMS), $41 + F5_DL (JVB)
F5_TXT    = $000100             ; 20 characters (as DBG_TXT: the stack's bottom; the stack never went below $01AE)
F5_SMIN   = $0160               ; S below this: page 1 is not touched
F5_FLT    = $4FE1               ; hook0's chain in flight (the game's flight VBI)
.ifdef DEBUG
        .error "FPS50 and DEBUG share the counter line: build one of them"
.endif

        .a8
        .i16
f50_vbi:
        lda f:F5_DL             ; the display list in place (the first VBI, or anything wrote over it)
        cmp #$70
        beq :+
        jsr f5init
:       lda #<F5_DL             ; ANTIC on it (the game's DLIST stores go to mkpatch.py's sink)
        sta f:$00D402
        lda #>F5_DL
        sta f:$00D403
        rep #$20                ; the flight VBI chained again (a launch): LO / HI from scratch
        .a16
        lda f:H0_CHAIN
        cmp fchain
        beq @same
        sta fchain
        cmp #F5_FLT
        bne @same
        sep #$20
        .a8
        lda #$FF
        sta flo
        stz fhi
        stz fp1
        stz fp2
@same:  sep #$20
        .a8
        inc fvb                 ; a second: 50 VBIs
        lda fvb
        cmp #50
        bcc @txt
        stz fvb
        lda f:H0_FCNT           ; this second's flips
        sta fcur
        lda #0
        sta f:H0_FCNT
        lda fp2                 ; the second before last had flips,
        beq @sh
        lda fcur                ; ... this one too: the last one was a full second of rendering
        beq @sh
        lda fp1
        beq @sh
        cmp flo
        bcs :+
        sta flo
:       cmp fhi
        bcc @sh
        sta fhi
@sh:    lda fp1
        sta fp2
        lda fcur
        sta fp1
@txt:   rep #$20                ; the text (only with S well above it)
        .a16
        tsc
        cmp #F5_SMIN
        sep #$20
        .a8
        bcc @x
        ldx #4
        lda fcur
        jsr f5put
        ldx #11
        lda flo
        jsr f5put
        ldx #18
        lda flo                 ; (HI: "--" with LO)
        cmp #$FF
        beq :+
        lda fhi
:       jsr f5put
@x:     rts

; A8 = 0..99 as two digits at F5_TXT + X, X + 1 ($FF: "--"); A, Y lost
f5put:  cmp #$FF
        bne :+
        lda #$0D + $40          ; '-' (the font's internal code $0D) in COLPF1
        sta f:F5_TXT,x
        sta f:F5_TXT + 1,x
        rts
:       ldy #0
:       cmp #10
        bcc :+
        sbc #10
        iny
        bra :-
:       clc
        adc #$10 + $40          ; units: '0' (the font's internal code $10) in COLPF1 ($40)
        sta f:F5_TXT + 1,x
        tya
        clc
        adc #$10 + $40
        sta f:F5_TXT,x
        rts

; the display list and the text's letters (A8 X16)
f5init: ldx #0
        lda #$70
:       sta f:F5_DL,x
        inx
        cpx #DL_NBL
        bne :-
        ldy #0
:       lda f5dlt,y
        sta f:F5_DL,x
        inx
        iny
        cpy #6
        bne :-
        ldx #0
:       lda f5txt,x
        sta f:F5_TXT,x
        inx
        cpx #20
        bne :-
        rts
f5dlt:  .byte $46, <F5_TXT, >F5_TXT, $41, <F5_DL, >F5_DL
; "FPS --  LO --  HI --" (the font's internal codes: F $26, P $30, S $33, L $2C, O $2F, H $28, I $29, '-' $0D; COLPF1 = + $40)
f5txt:  .byte $26 + $40, $30 + $40, $33 + $40, 0, $4D, $4D, 0, 0, $2C + $40, $2F + $40
        .byte 0, $4D, $4D, 0, 0, $28 + $40, $29 + $40, 0, $4D, $4D
fchain: .word 0                 ; hook0's chain at the last VBI
fvb:    .byte 0                 ; VBIs in this second
fcur:   .byte $FF               ; flips in the last second ($FF: none counted yet)
fp1:    .byte 0                 ; ... the second before
fp2:    .byte 0                 ; ... and the one before that
flo:    .byte $FF               ; LO ($FF: none yet)
fhi:    .byte 0                 ; HI
.endif
.ifdef DIAG
; ================================================================== DIAG1: the lost-START lines (make DIAG=1; test carts only)
; Two ANTIC mode 6 text lines below the overlay (scan lines 224..239: every phase's XDL ends at line 223; the debug build's place,
; DL and page-1 text; DMACTL playfield width 2: hires.s HR_DMW, mkpatch.py's VSTUB), rewritten every VBI from the counters of
; hires.s DIAG (vbxe.inc DG_*, bank $4B):
;   LOST nnnnn  T mm:ss     LOST: STARTs written on a busy blitter since power-on (all sites); T: the flight time since the launch
;   S xx nnnnn  R nnnnn     S: the site of the last lost START and its count; R: races (another START inside a stub's check)
; T counts the VBIs with the flight VBI ($4FE1) as hook0's chain (50 a second PAL, 60 NTSC: SET_HW_NTSC), from 0 each time the launch
; sequence's VBI ($52D0: bay, doors, tube, stars, approach, docking) becomes the chain; stops at 99:59.
; DIAGFPS (make DIAG=1 FPS50=1: the 25 Hz gate off, gate.s hgon = 0; analysis/art1/DIAGFPS-notes.md): the second line is instead
;   FPS nn  LO nn  S xx     FPS: the shown flips (hook0.s fcnt) in the last 50 VBIs, updated once a second (as FPS3's f50_vbi);
;                           LO: the lowest full second of rendering since the launch ("--" until one; a second counts only with
;                           flips in the seconds before and after it, so one second late; reset when the flight VBI $4FE1 becomes
;                           the chain); S: the site of the last lost START (00: none). The races stay in the options-page table.
DG_DL     = $0003C0             ; as DBG_DL: 27 x $70 (216 blank lines), $46 + the text (mode 6, LMS), $06, $41 + DG_DL (JVB)
DG_TXT    = $000100             ; 40 characters (as DBG_TXT: the stack's bottom; the stack never went below $01AE)
DG_SMIN   = $0160               ; S below this: page 1 is not touched
DG_FLT    = $4FE1               ; hook0's chain in flight (the game's flight VBI)
DG_LCH    = $52D0               ; ... in the launch sequence / docking
.ifdef DEBUG
        .error "DIAG and DEBUG share the counter lines: build one of them"
.endif

        .a8
        .i16
dg_vbi:
        lda f:DG_DL             ; the display list in place (the first VBI, or anything wrote over it)
        cmp #$70
        bne :+
        lda f:DG_DL + DL_NBL
        cmp #$46
        beq :++
:       jsr dginit
:       lda #<DG_DL             ; ANTIC on it (the game's DLIST stores go to mkpatch.py's sink)
        sta f:$00D402
        lda #>DG_DL
        sta f:$00D403
        rep #$20                ; a new chain: the launch sequence's -> the flight time from 0
        .a16
        lda f:H0_CHAIN
        cmp f:DG_CH
        beq @same
        sta f:DG_CH
.ifdef FPS50
        cmp #DG_FLT             ; (DIAGFPS) the flight VBI chained again (a launch): LO from scratch (as f50_vbi)
        bne :+
        sep #$20
        .a8
        lda #$FF
        sta dflo
        stz dfp1
        stz dfp2
        bra @same
        .a16
:
.endif
        cmp #DG_LCH
        bne @same
        sep #$20
        .a8
        lda #0
        sta f:DG_TF
        sta f:DG_TS
        sta f:DG_TM
@same:  sep #$20
        .a8
        lda f:DG_CH + 1         ; in flight: one VBI more
        cmp #>DG_FLT
        bne @txt
        lda f:DG_CH
        cmp #<DG_FLT
        bne @txt
        lda f:SET_HW_NTSC
        beq :+
        lda #60
        bra :++
:       lda #50
:       sta dgt
        lda f:DG_TF
        inc a
        cmp dgt
        bcc @f
        lda f:DG_TS
        inc a
        cmp #60
        bcc @s
        lda f:DG_TM
        cmp #99
        bcs :+
        inc a
        sta f:DG_TM
:       lda #0
@s:     sta f:DG_TS
        lda #0
@f:     sta f:DG_TF
@txt:
.ifdef FPS50
        .a8
        inc dfvb                ; (DIAGFPS, as f50_vbi) a second: 50 VBIs
        lda dfvb
        cmp #50
        bcc @ftx
        stz dfvb
        lda f:H0_FCNT           ; this second's shown flips
        sta dfcur
        lda #0
        sta f:H0_FCNT
        lda dfp2                ; the second before last had flips,
        beq @fsh
        lda dfcur               ; ... this one too: the last one was a full second of rendering
        beq @fsh
        lda dfp1
        beq @fsh
        cmp dflo
        bcs @fsh
        sta dflo
@fsh:   lda dfp1
        sta dfp2
        lda dfcur
        sta dfp1
@ftx:
.endif
        rep #$20                ; the text (only with S well above it)
        .a16
        tsc
        cmp #DG_SMIN
        sep #$20
        .a8
        bcc @x
        rep #$20
        .a16
        lda f:DG_TOT
        ldx #5
        jsr dgd5
        .a8
        lda f:DG_TM
        ldx #14
        jsr dgd2
        lda f:DG_TS
        ldx #17
        jsr dgd2
.ifdef FPS50
        lda dfcur               ; (DIAGFPS) "FPS nn  LO nn  S xx"
        ldx #24
        jsr dgd2f
        lda dflo
        ldx #31
        jsr dgd2f
        lda f:DG_LSITE
        ldx #37
        jsr dgd2
.else
        lda f:DG_LSITE
        ldx #22
        jsr dgd2
        rep #$20
        .a16
        lda f:DG_LSITE
        and #$00FF
        asl a
        tax
        lda f:DG_CNT,x
        ldx #25
        jsr dgd5
        .a8
        rep #$20
        .a16
        lda f:DG_RTOT
        ldx #34
        jsr dgd5
        .a8
.endif
@x:     rts

; A16 = 0..65535 as five digits at DG_TXT + X..X + 4; A8 out, X + 5, Y lost
        .a16
dgd5:   sta dgv
        ldy #0
@p:     lda #$10 + $40          ; '0' (the font's internal code $10) in COLPF1 ($40)
        sta dgc
        lda dgv
@s:     cmp dgpw,y
        bcc @o
        sbc dgpw,y
        inc dgc
        bra @s
@o:     sta dgv
        sep #$20
        .a8
        lda dgc
        sta f:DG_TXT,x
        rep #$20
        .a16
        inx
        iny
        iny
        cpy #10
        bne @p
        sep #$20
        .a8
        rts
dgpw:   .word 10000, 1000, 100, 10, 1

.ifdef FPS50
; A8 = 0..99 as dgd2, $FF: "--" (DIAGFPS: FPS / LO before the first value); A, Y lost
        .a8
dgd2f:  cmp #$FF
        bne dgd2
        lda #$0D + $40          ; '-' (the font's internal code $0D) in COLPF1
        sta f:DG_TXT,x
        sta f:DG_TXT + 1,x
        rts
.endif

; A8 = 0..99 as two digits at DG_TXT + X, X + 1; A, Y lost
        .a8
dgd2:   ldy #0
:       cmp #10
        bcc :+
        sbc #10
        iny
        bra :-
:       clc
        adc #$10 + $40
        sta f:DG_TXT + 1,x
        tya
        clc
        adc #$10 + $40
        sta f:DG_TXT,x
        rts

; the display list and the text's letters (A8 X16)
dginit: ldx #0
        lda #$70
:       sta f:DG_DL,x
        inx
        cpx #DL_NBL
        bne :-
        ldy #0
:       lda dgdlt,y
        sta f:DG_DL,x
        inx
        iny
        cpy #7
        bne :-
        ldx #0
:       lda dgtxt,x
        sta f:DG_TXT,x
        inx
        cpx #40
        bne :-
        rts
dgdlt:  .byte $46, <DG_TXT, >DG_TXT, $06, $41, <DG_DL, >DG_DL
; "LOST 00000  T 00:00 " / "S 00 00000  R 00000 " (the font's internal codes: L $2C, O $2F, S $33, T $34, R $32, ':' $1A,
; digits $10..; COLPF1 = + $40)
dgtxt:  .byte $2C + $40, $2F + $40, $33 + $40, $34 + $40, 0, $50, $50, $50, $50, $50
        .byte 0, 0, $34 + $40, 0, $50, $50, $1A + $40, $50, $50, 0
.ifdef FPS50
; (DIAGFPS) "FPS --  LO --  S 00 " (F $26, P $30, S $33, L $2C, O $2F, '-' $0D)
        .byte $26 + $40, $30 + $40, $33 + $40, 0, $4D, $4D, 0, 0, $2C + $40, $2F + $40
        .byte 0, $4D, $4D, 0, 0, $33 + $40, 0, $50, $50, 0
.else
        .byte $33 + $40, 0, $50, $50, 0, $50, $50, $50, $50, $50
        .byte 0, 0, $32 + $40, 0, $50, $50, $50, $50, $50, 0
.endif
        .assert * - dgtxt = 40, error, "DIAG: text size"
dgt:    .byte 0                 ; VBIs per second
dgv:    .word 0                 ; dgd5's value
dgc:    .word 0                 ; ... its digit
.ifdef FPS50
dfvb:   .byte 0                 ; (DIAGFPS) VBIs in this second
dfcur:  .byte $FF               ; ... shown flips in the last second ($FF: none counted yet)
dfp1:   .byte 0                 ; ... the second before
dfp2:   .byte 0                 ; ... and the one before that
dflo:   .byte $FF               ; ... LO ($FF: none yet)
.endif
.endif

.ifdef DEBUG
; ================================================================== the debug build's counters (make DEBUG=1; blank ANTIC step 0)
; Four saturating counters, shown as one ANTIC mode 6 text line (20 characters, the game's font at CHBASE $B6, COLPF1) in the
; blank lines BELOW the overlay (scan lines 224..231: every phase's XDL ends at line 223; ANTIC's own picture is blank there):
;   X nnn  late XDL_ADR writes: VBIs with at least one XDL_ADR write that landed outside lines 248..271 (VCOUNT 124..135; the
;          1.27 core takes XDL_ADR at the end of VSYNC). Since blank ANTIC step 2 the registers are written by hook0.s's commit
;          (first in every VBI, from its shadow), which calls DBG_E after its write; the sites that still write XDL_ADR
;          themselves as well (ms.s xdl, ttl.s xdl_blk) call it right after theirs (vbxe.inc XDLCHK)
;   E nnn  the latest VBI end seen: the scan line where the VBI returned to the main code (248 + 2 x lines after the start;
;          above 559 = past the next VBI's start, shows as an overrun in S instead)
;   S nnn  skipped VBIs: a VBI NMI that came while the previous VBI was still running (nested: that frame got no VBI of its
;          own; hook0's chain ran inside the other one), or this VBI's code could not run its checks (S below DBG_SMIN)
;   F nnn  1x fallback objects: objs.s left an object / beam / dot to the game's own 1x drawing (DONE / BON / ODONE 0),
;          invisible with blank ANTIC
; X, E and F restart at 0 when the game's VBI routine changes (hook0's chain: bay / launch / docking $52D0, flight $4FE1, title
; $53C5, ...); S counts from power-on.
; The VBI end: each VBI's NMI return address (the OS's frame below hook0's: Y X A P PCL PCH) is pointed at a trampoline in
; page 1 that notes VCOUNT and jumps on to the interrupted code (also the native NMI's nmi_tramp). Memory (bank 0, ANTIC must
; see it): the display list at $03C0 (the OS printer buffer: no reference in the game, zero in every saved state), the text,
; the trampoline and its bytes at the stack's bottom $0100..$0127 (the stack never went below $01AE in the saved states).
DBG_DL    = $0003C0             ; 27 x $70 (216 blank lines), $46 + the text (mode 6, LMS), $41 + DBG_DL (JVB)
DBG_TXT   = $000100             ; 20 characters
DBG_TR    = $000114             ; the trampoline (dbg_trc, 16 bytes)
DBG_VEND  = $000124             ; VCOUNT at the VBI's end (the trampoline's)
DBG_TF    = $000125             ; 1 = the frame points at the trampoline, which has not run yet
DBG_ORIG  = $000126             ; the interrupted code's address (word)
DBG_SMIN  = $0160               ; S below this: page 1 is not touched (the stack would be near the text / trampoline)
DBG_CHAIN = H0_CHAIN            ; hook0's chain: the game's VBI routine
        .assert DBG_TR = DBG_TXT + 20 && DBG_VEND = DBG_TR + 16, error, "debug: page 1 layout"
; frame offsets in dbg_vbi (S-relative): its jsr 2, ENTER 8, hook0 vbipn's jsl 3 + php 1, hook0's jsr vbipn 2, the OS's Y X A P
DBG_FPC   = 2 + 8 + 3 + 1 + 2 + 4 + 1

        .a8
        .i16
dbg_vbi:
        lda f:DBG_DL            ; the display list in place (the first VBI, or anything wrote over it)
        cmp #$70
        beq :+
        jsr dbg_init
:       lda #<DBG_DL            ; ANTIC on it (the game's DLIST stores go to mkpatch.py's sink)
        sta f:$00D402
        lda #>DBG_DL
        sta f:$00D403
        rep #$20                ; a new phase: X, E, F from 0
        .a16
        lda f:DBG_CHAIN
        cmp dchain
        beq :+
        sta dchain
        stz dx
        stz de
        stz df
:       tsc
        sta dsp
        cmp #DBG_SMIN
        sep #$20
        .a8
        bcs :+
        jsr dinc_s              ; no room on the stack's page: this VBI is not checked
        jmp @late
:       lda f:DBG_TF
        beq @ended
        rep #$20                ; the trampoline has not run: the VBI it waits for is still running (this one is nested in it:
        .a16                    ; S below that one's) or its frame was dropped (the BREAK path's own RTI: S not below)
        lda dsp
        cmp dpsp
        sep #$20
        .a8
        bcs @patch
        jsr dinc_s
        bra @late
@ended: lda dpend               ; the last patched VBI's end
        beq @patch
        lda f:DBG_VEND
        sec
        sbc #124                ; (VCOUNT 124 = line 248, the VBI's start)
        bcs :+
        adc #156                ; (PAL: 156 VCOUNT steps a frame)
:       rep #$20
        .a16
        and #$00FF
        asl a
        clc
        adc #248
        cmp de
        bcc :+
        sta de
:       sep #$20
        .a8
@patch: rep #$20                ; this VBI's return through the trampoline
        .a16
        lda DBG_FPC,s
        sta f:DBG_ORIG
        lda #DBG_TR & $FFFF
        sta DBG_FPC,s
        lda dsp
        sta dpsp
        sep #$20
        .a8
        lda #1
        sta f:DBG_TF
        sta dpend
@late:                          ; (blank ANTIC step 2: hook0's commit, its XDL_ADR write in every VBI, calls DBG_E itself; test cart
                                ; G's rule for hook0's flip / approach writes, which was here, is gone with them)
@xc:    lda dxl                 ; a late write since the last VBI's check: one more
        beq :+
        stz dxl
        inc dx
        bne :+
        dec dx
:       rep #$20                ; the text (only with S well above it)
        .a16
        lda dsp
        cmp #DBG_SMIN
        sep #$20
        .a8
        bcc @x
        ldx #0
        lda dx
        jsr dput8
        ldx #5
        rep #$20
        .a16
        lda de
        jsr dput
        sep #$20
        .a8
        ldx #10
        lda ds
        jsr dput8
        ldx #15
        lda df
        jsr dput8
@x:     rts

; S + 1 (saturating)
dinc_s: inc ds
        bne :+
        dec ds
:       rts

; the letter's slot X (0, 5, 10, 15): A8 = the value as three digits at X + 1.. (A16 variant dput: 0..999)
        .a8
dput8:  rep #$20
        .a16
        and #$00FF
dput:   ldy #0                  ; hundreds
:       cmp #100
        bcc :+
        sbc #100
        iny
        bra :-
:       sty dt
        ldy #0                  ; tens
:       cmp #10
        bcc :+
        sbc #10
        iny
        bra :-
:       sty dt + 2
        sep #$20
        .a8
        clc
        adc #$10 + $40          ; units: '0' (the font's internal code $10) in COLPF1 ($40)
        sta f:DBG_TXT + 3,x
        lda dt + 2
        adc #$10 + $40
        sta f:DBG_TXT + 2,x
        lda dt
        adc #$10 + $40
        sta f:DBG_TXT + 1,x
        rts

; the display list, the text's letters, the trampoline (A8 X16)
dbg_init:
        ldx #0
        lda #$70
:       sta f:DBG_DL,x
        inx
        cpx #DL_NBL
        bne :-
        ldy #0
:       lda dlt,y
        sta f:DBG_DL,x
        inx
        iny
        cpy #6
        bne :-
        ldx #0
:       lda dtxt,x
        sta f:DBG_TXT,x
        inx
        cpx #20
        bne :-
        ldx #0
:       lda dbg_trc,x
        sta f:DBG_TR,x
        inx
        cpx #16
        bne :-
        lda #0
        sta f:DBG_TF            ; (no frame waits for it)
        stz dpend
        rts
dlt:    .byte $46, <DBG_TXT, >DBG_TXT, $41, <DBG_DL, >DBG_DL
; "X000 E000 S000 F000 " (the font's internal codes: X $38, E $25, S $33, F $26, digits $10..; COLPF1 = + $40)
dtxt:   .byte $38 + $40, $50, $50, $50, 0, $25 + $40, $50, $50, $50, 0
        .byte $33 + $40, $50, $50, $50, 0, $26 + $40, $50, $50, $50, 0
; at DBG_TR, run in emulation mode by the VBI's RTI: php / pha / lda VCOUNT / sta VEND / stz TF / pla / plp / jmp (ORIG)
dbg_trc:
        .byte $08, $48, $AD, $0B, $D4, $8D, <DBG_VEND, >DBG_VEND, $9C, <DBG_TF, >DBG_TF, $68, $28, $6C, <DBG_ORIG, >DBG_ORIG
        .assert * - dbg_trc = 16, error, "debug: trampoline size"

; DBG_E ($12000C, jsl; A8, any X / DBR; A lost, the rest kept): A = 0: an XDL_ADR write just done (late outside VCOUNT
; 124..135: the next VBI counts it in X), 1: objs.s left an object to the game's 1x drawing (F)
dbg_e:  php
        cmp #0
        bne @fb
        lda f:$00D40B
        cmp #124
        bcc :+
        cmp #136
        bcc @x
:       lda #1
        sta f:$120000 + dxl
        bra @x
@fb:    lda f:$120000 + df
        inc a
        beq @x
        sta f:$120000 + df
@x:     plp
        rtl

dchain: .word 0                 ; the phase (hook0's chain) the counters are for
dsp:    .word 0                 ; S in this VBI
dpsp:   .word 0                 ; S of the VBI whose frame was patched
dpend:  .byte 0                 ; a VBI was patched: its end (DBG_VEND) is due
dx:     .byte 0                 ; X
dxl:    .byte 0                 ; a late XDL_ADR write since the last check
de:     .word 0                 ; E (scan line)
ds:     .byte 0                 ; S
df:     .byte 0                 ; F
dt:     .word 0, 0              ; dput's digits
.endif

; ------------------------------------------------------------------ the palette owner's shadow and ring (blank ANTIC step 3; zero from the cart)
; snd.bin grew to 8 KB for them (snd.cfg): $121000..$121FFF were free (nothing else is loaded or kept in bank $12)
sh_r:   .res 1024               ; the four palettes' red, by id (palette * 256 + index)
sh_g:   .res 1024
sh_b:   .res 1024
pq_dt:  .res 1024               ; 1: the id is in the ring, not yet written
pq_ring: .res PQ_RING * 2       ; pending ids, oldest at pq_head
