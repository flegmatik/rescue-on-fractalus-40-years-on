; ms.s - the mothership docking (M2, 2026-11-22): the approved mockup's 24 steps (analysis/mothership; since ST1, 2026-11-23, the
; v11 SPACE STATION, before v10's carrier: only mship.py / mshipfar.py changed) on the game's own docking timing. RAM bank $46
; (mkcar.py: build/ms.bin); its data build/dkship.bin at linear $470000.. and its tables build/hrms.inc (mship.py).
;
; Steps 0 / 1 are today's dot (hires.s gwdot). From $CA = $92 (step 2) to $9A (step 10) the step is $CA - $90 (ms_dot, called from
; hires.s stsafe in the docking's stars picture); in the growth the step is 10 + the growth's step (ms_grow, hires.s tbsafe: $B9 /
; the rectangle's width -> genhr's map, 1..13), so steps 11..23. Each step is ONE blitter list in VRAM (mship.py): it draws into
; the display buffer k & 1 (draw buffers 2 / 3, the same layout); the steps run in order and are never skipped (a late one is
; drawn as soon as its data is in, the next ones follow 2 VBIs each), so consecutive steps always alternate the buffers. A step's
; list is started in a VBI when the blitter is idle, the target has reached it and its upload group is complete; at the next VBI
; with the blitter idle it is shown: its buffer's XDL into hook0's shadow (committed at the start of the VBI after), the ship
; palette. (2026-11-23, the show / next-list split: commit-first like every other phase.) The VBI after the show, its buffer is on
; screen and the other one no longer is: only then the next list may start (it draws into that other buffer), and the shown step's
; window triangles (the scratch boxes) are copied into DB_IMG in that VBI (the frame it appears): as a 42-byte prefix in front of
; the next list when one starts, else the resident 2-BCB list. So a step takes at least 2 VBIs (start, show; the next start one
; VBI after the show): the dot's 3 and the growth's 2 VBIs a step keep their target VBIs, every step appears one VBI later than
; with the old immediate XDL write; a late step catches up at 2 VBIs a step (was 1).
;
; Upload: through MEMAC A (4K window at $7000, CPU only) from linear RAM, the chunks in order (group 0: the resident masks, the
; triangle list, the XDLs, the shared tiles; then one group per step 2..23), up to MS_BUD bytes a VBI and never a chunk started
; after VCOUNT MS_VDL of the next frame. A group waits until the step whose VRAM it reuses has been drawn (ms_gwait: mship.py's
; static allocation; "drawn" = its list ran: the blitter was idle when a later list started, or is idle now).
;
; Entries (JSL; A8, X / Y any size; DBR any; register sizes and DBR kept, A / X / Y not kept):
;   $460000 ms_upl   one VBI's upload (the caller checks that the tube image is in: panel.s tbst = 0)
;   $460003 ms_dot   the docking's stars / dot VBI: C set = a ship step is shown (its XDL in the shadow; no stars picture, no dot)
;   $460006 ms_grow  the growth VBI (hires.s tbsafe): the ship's XDL, palette, the next step
;   $460009 ms_rst   all afresh (hires.s stsafe's preparation)
;   $46000C ms_pnd   C set = a step's list was started and is not on screen yet, or a step's XDL was just put into the shadow
;                    (hires.s gwgo: the gap goes on; the next list starts, or the last step's commit lands, in the next VBI)
;   $460012 ms_tm    measurements (read by the Altirra scripts; written always, cheap): see below
        .p816
        .smart -
        .include "build/hr.inc"
        .include "build/hook0syms.inc"  ; H0_VBSX (hook0's XDL_ADR shadow)
        .include "vbxe.inc"             ; VB_* at VBPAGE (assembled for $D6 and $D7: mkreloc.py)

MCTLSH    = $0005FE             ; copy of VB_MCTL in bank 0 (nmi816.inc)
VCOUNT    = $00D40B
G_STARS   = $0000CA             ; the game's stars phase / the dot ($90..$9A)
G_GROW    = $0000B9             ; the growth's counter ($FF: none)
G_RL      = $00009C             ; the growth rectangle's left / right ($9D)
MS_BANK   = $46                 ; this module's RAM bank (linked at $0000)
MS_BUD    = 6144                ; upload bytes a VBI at most
MS_VDL    = 8                   ; no chunk started from VCOUNT MS_VDL (line 16 of the next frame) to 119 (the VBI begins ~124)
MS_NEAR   = 10                  ; the growth's step g is ship step MS_NEAR + g

        .segment "MS"
        .a8
        .i8
        jmp ms_upl              ; $460000
        jmp ms_dot              ; $460003
        jmp ms_grow             ; $460006
        jmp ms_rst              ; $460009
        jmp ms_pnd              ; $46000C
        jmp ms_rst              ; $46000F (spare)
; $460012: the measurements
ms_tm:
tm_nup: .byte 0                 ; +0 VBIs that uploaded
tm_vb0: .byte 0                 ; +1 VCOUNT at the start of the last upload VBI
tm_vb1: .byte 0                 ; +2 ... at its end
tm_max: .byte 0                 ; +3 the longest upload VBI (VCOUNT units = 2 lines)
tm_mxb: .word 0                 ; +4 the most bytes uploaded in one VBI
tm_lst: .word 0                 ; +6 bytes uploaded in the last upload VBI
tm_rd:  .res 24                 ; +8   per step: mfr when its group was complete
tm_tg:  .res 24                 ; +32  ... mfr when the target first reached it
tm_go:  .res 24                 ; +56  ... mfr at its list's start
tm_gv:  .res 24                 ; +80  ... VCOUNT then
tm_be:  .res 24                 ; +104 ... (MSMEAS build) VCOUNT when its list had run (waited for here)
tm_bf:  .res 24                 ; +128 ... (MSMEAS build) the frames (VCOUNT wraps) it took
tm_sh:  .res 24                 ; +152 ... mfr when on screen (the VBI whose commit shows it: one after its XDL went into the shadow)
msup:   .word 0                 ; +176 chunks uploaded
msg:    .byte 0                 ; +178 the group of the next chunk
mcur:   .byte 1                 ; +179 the last step whose list was started (1: none)
mshow:  .byte 0                 ; +180 the step shown (0: none, the stars picture)
mpend:  .byte 0                 ; +181 mcur's list started, not shown yet
mtgt:   .byte 0                 ; +182 the target step (never shrinks)
mtgl:   .byte 1                 ; +183 the last step whose target time is noted
mtrq:   .byte 0                 ; +184 the shown step's triangles still to copy
mdr:    .byte 0                 ; +185 (ms_upl) the last step known drawn
mvl:    .byte 0                 ; +186 VBIs with a late step (the target ahead of a step whose data is not in)
mfr:    .byte 0                 ; +187 the docking's VBIs (ms_dot / ms_grow: one a VBI; the game resets RTCLOK in the dot loop)
mshq:   .byte 0                 ; +188 mshow's XDL went into the shadow in the last ms VBI (committed at this VBI's start)
mwn:    .byte 0                 ; +189 VBIs that waited for a step's list (vbi @w)
mwv:    .byte 0                 ; +190 VCOUNT when the last wait ended

mss:    .byte 0                 ; MEMAC A as found
msr:    .byte 0
msb:    .byte 0
bud:    .word 0                 ; (scratch) the VBI's bytes left
tmp:    .word 0

        .include "build/hrms.inc"

; ---------------------------------------------------------------------------------------------------------------------------------
ms_rst: php
        phb
        phk
        plb
        rep #$30
        .a16
        .i16
        stz msup
        ldx #0
:       stz tm_rd,x             ; (the per-step arrays, 7 x 24 bytes, and the counters)
        inx
        inx
        cpx #7 * 24
        bcc :-
        sep #$20
        .a8
        stz msg
        stz mshow
        stz mpend
        stz mshq
        stz mwn
        stz mwv
        stz mtgt
        stz mtrq
        stz mvl
        stz mfr
        stz tm_nup
        stz tm_max
        lda #1
        sta mcur
        sta mtgl
        rep #$20
        .a16
        stz tm_mxb
        plb
        plp
        rtl

        .a8
        .i8
; ---------------------------------------------------------------------------------------------------------------------------------
ms_pnd: php
        phb
        phk
        plb
        sep #$20
        lda mpend
        ora mshq
        bne @y
        plb
        plp
        clc
        rtl
@y:     plb
        plp
        sec
        rtl

; ---------------------------------------------------------------------------------------------------------------------------------
; the stars / dot VBI: the step from $CA ($90..$9A -> 0..10)
ms_dot: php
        phb
        phk
        plb
        sep #$30
        inc mfr
        lda f:G_STARS
        cmp #$90
        bcc @k
        cmp #$9B
        bcs @k
        sbc #$90 - 1            ; (C clear: - $90)
        bra @v
@k:     lda mtgt
@v:     jsr vbi
        bcs @s
        plb
        plp
        clc
        rtl
@s:     plb
        plp
        sec
        rtl

; the growth VBI: the step from the rectangle's width (genhr's map), never below MS_NEAR
ms_grow:
        php
        phb
        phk
        plb
        sep #$30
        inc mfr
        lda f:G_GROW
        cmp #$FF
        beq @k
        lda f:G_RL + 1
        sec
        sbc f:G_RL
        cmp #MS_GWFULL
        bcs @k
        lsr a
        tax
        lda ms_gmap,x
        beq @k
        clc
        adc #MS_NEAR
        bra @v
@k:     lda mtgt
        cmp #MS_NEAR
        bcs @v
        lda #MS_NEAR
@v:     jsr vbi
        plb
        plp
        rtl

; one VBI of the ship (A = the target step; A8 X8, DBR = this bank): C set = a ship step is shown
vbi:    cmp mtgt                ; the target never shrinks
        bcc :+
        sta mtgt
:       ldx mtgl                ; (the time each step became the target)
@tg:    cpx mtgt
        bcs :+
        inx
        lda mfr
        sta tm_tg,x
        stx mtgl
        bra @tg
:       lda mshq                ; the XDL put into the shadow last VBI is committed now (hook0 body, before this): mshow is on
        beq @nq                 ; screen from this frame, its buffer's partner no longer; its triangles in this VBI
        stz mshq
        ldx mshow
        lda mfr
        sta tm_sh,x
        txa
        asl a
        asl a
        tax
        lda ms_lst + 3,x
        sta mtrq
@nq:    lda mpend               ; our step's list still runs: wait for it here, up to VCOUNT MS_VDL of the next frame. (Since the
        beq @nw                 ; split the shown step's triangles always ride as the prefix of the list started in the commit VBI;
        lda f:VB_BLIT           ; the longest list, step 20, then ends a few lines after this check: one VBI late without the wait)
        beq @nw
        inc mwn
@w:     lda f:VCOUNT
        sta mwv
        lda f:VB_BLIT
        beq @nw
        lda f:VCOUNT
        cmp #120
        bcs @w
        cmp #MS_VDL
        bcc @w
@nw:    lda f:VB_BLIT
        beq @idle
        lda mshow               ; a list runs: the picture shown stays
        beq @no
        jsr xdl
        jsr pal
        sec
        rts
@no:    clc
        rts
@idle:  lda mpend
        beq @np
        stz mpend               ; the step drawn: its XDL into the shadow (on screen from the next VBI's commit)
        lda mcur
        sta mshow
        lda #1
        sta mshq
@np:    lda mshow
        beq :+
        jsr xdl
        jsr pal
:       lda mshq                ; just put into the shadow: the buffer the next list would draw into is still on screen in
        bne @nnj                ; this frame; the next list from the next VBI on
        lda mcur                ; the next step: once the target has reached it and its data is in
        inc a
        cmp #MS_KN + 1
        bcs @nnj
        cmp mtgt
        beq :+
        bcs @nnj
:       tax
        jsr rdy
        bcs @go
        inc mvl                 ; (late: the target is there, the data not yet)
@nnj:   jmp @nn
@go:    stx mcur
        lda #1
        sta mpend
        lda mfr
        sta tm_go,x
        lda f:VCOUNT
        sta tm_gv,x
        txa
        asl a
        asl a
        tax
        lda mtrq                ; the shown step's triangles first: the 42-byte prefix in front of the list
        beq @np2
        stz mtrq
        rep #$21
        .a16
        lda ms_lst,x
        sbc #42 - 1             ; (C clear: - 42)
        sta f:VB_BLADR
        sep #$20
        .a8
        lda ms_lst + 2,x
        sbc #0
        sta f:VB_BLADR + 2
        bra @st
@np2:   rep #$20
        .a16
        lda ms_lst,x
        sta f:VB_BLADR
        sep #$20
        .a8
        lda ms_lst + 2,x
        sta f:VB_BLADR + 2
@st:    lda #1
        BSTART 33
.ifdef MSMEAS
        ldx mcur                ; (measurement build: wait here for the list; note VCOUNT when it ended and the frames it took:
        stz tm_bf,x             ; the VCOUNT wraps counted while waiting, the VBI blocks the frame counters meanwhile)
        lda f:VCOUNT
        sta tmp
@w:     lda f:VCOUNT
        cmp tmp
        sta tmp
        bcs :+
        inc tm_bf,x
:       lda f:VB_BLIT
        bne @w
        lda f:VCOUNT
        sta tm_be,x
.endif
        bra @r
@nn:    lda mtrq                ; no list now: the shown step's triangles alone
        beq @r
        stz mtrq
        lda #<MS_TRIL
        sta f:VB_BLADR
        lda #>MS_TRIL
        sta f:VB_BLADR + 1
        lda #^MS_TRIL
        sta f:VB_BLADR + 2
        lda #1
        BSTART 34
@r:     lda mshow               ; C set: a ship step is shown
        cmp #1
        rts

; X = step: C set = its group's chunks are all up (X kept)
rdy:    txa
        sec
        sbc #MS_K0 - 1          ; the group: step - MS_K0 + 1
        asl a
        tay
        rep #$20
        .a16
        lda msup
        cmp ms_gend,y
        sep #$20
        .a8
        rts

; the shown step's buffer's XDL into hook0's shadow (H0_VBSX), committed at the next VBI's start (A8 X8). (Blank ANTIC step 2 left
; this the last immediate XDL_ADR writer; since the show / next-list split, 2026-11-23, vbi starts no list in the VBI that puts a
; new buffer into the shadow, so the shadow alone is enough.)
xdl:    lda mshow
        and #1
        sta tmp
        asl a
        adc tmp                 ; * 3 (C clear)
        tax
        lda ms_xdl,x
        sta f:H0_VBSX
        lda ms_xdl + 1,x
        sta f:H0_VBSX + 1
        lda ms_xdl + 2,x
        sta f:H0_VBSX + 2
        rts

; the ship's colours into palette 2 (PSEL left 0); A8 X8. A VBI-only direct writer (S3): it runs after the queue drain (pqd) in the
; same VBI; its entries (mship.py: 91..117, 47 and the clear 255) are free in palette 2 from the boost to the tunnel
pal:    lda #2
        sta f:VB_PSEL
        ldx #0
@p:     lda ms_pal_t,x
        sta f:VB_CSEL
        lda ms_pal_t + 1,x
        sta f:VB_CR
        lda ms_pal_t + 2,x
        sta f:VB_CG
        lda ms_pal_t + 3,x
        sta f:VB_CB
        inx
        inx
        inx
        inx
        cpx #MS_NPAL * 4
        bcc @p
        lda #0
        sta f:VB_PSEL
        rts

; ---------------------------------------------------------------------------------------------------------------------------------
ms_upl: php
        phb
        phk
        plb
        sep #$30
        .a8
        .i8
        rep #$20
        .a16
        lda msup
        cmp #MS_NCH
        sep #$20
        .a8
        bcc :+
        jmp @x
:       lda mcur                ; the last step known drawn: mcur's list once the blitter is idle, else the one before
        sta mdr
        lda f:VB_BLIT
        beq :+
        dec mdr
:
        lda f:VCOUNT
        sta tm_vb0
        rep #$20
        .a16
        lda #MS_BUD
        sta bud
        sep #$20
        .a8
        jsr mon
        ldy #0                  ; (Y: chunks in this VBI)
@c:     lda msg                 ; the group's last chunk passed: the next group (complete: note the time for its step)
        asl a
        tax
        rep #$20
        .a16
        lda msup
        cmp ms_gend,x
        sep #$20
        .a8
        bcc @g
        lda msg
        beq :+
        clc
        adc #MS_K0 - 1
        tax
        lda mfr
        sta tm_rd,x
:       inc msg
        lda msg
        cmp #MS_NG
        bcs @d
        bra @c
@g:     ldx msg
        lda ms_gwait,x          ; its VRAM still in use: later
        cmp mdr
        beq :+
        bcs @d
:       lda f:VCOUNT            ; the time: not from MS_VDL of the next frame on
        cmp #120
        bcs :+
        cmp #MS_VDL
        bcs @d
:       jsr clen                ; the budget (the first chunk always); A16 = its length
        cpy #0
        beq @ok
        cmp bud
        beq @ok
        bcc @ok
        sep #$20
        bra @d
@ok:    sep #$20
        phy
        jsr chunk
        ply
        iny
        rep #$21
        .a16
        lda msup
        inc a
        sta msup
        cmp #MS_NCH
        sep #$20
        .a8
        bcc @c
        lda msg                 ; (all up: the last group's time)
        clc
        adc #MS_K0 - 1
        tax
        lda mfr
        sta tm_rd,x
@d:     jsr moff
        cpy #0
        beq @x
        inc tm_nup
        rep #$20
        .a16
        lda #MS_BUD
        sec
        sbc bud
        sta tm_lst
        cmp tm_mxb
        bcc :+
        sta tm_mxb
:       sep #$20
        .a8
        lda f:VCOUNT
        sta tm_vb1
        sec
        sbc tm_vb0
        bcs :+
        adc #156                ; (PAL: VCOUNT 0..155)
:       cmp tm_max
        bcc @x
        sta tm_max
@x:     plb
        plp
        rtl

; the next chunk's length (A16 out, = bud - its length in bud after chunk); A8 in
        .a8
clen:   rep #$30
        .a16
        .i16
        lda msup
        asl a
        asl a
        asl a
        tax
        lda ms_ch + 6,x
        sep #$10
        .i8
        rts                     ; (A16)

; one chunk (msup): A8 X8 in and out, DBR = this bank; bud -= its length
        .a8
chunk:  rep #$30
        .a16
        .i16
        lda msup
        asl a
        asl a
        asl a
        tax                     ; the entry: VRAM (3), source (3), bytes (2)
        lda bud
        sec
        sbc ms_ch + 6,x
        sta bud
        lda ms_ch + 1,x         ; VRAM bits 8..23 -> the window's 4K bank
        lsr a
        lsr a
        lsr a
        lsr a
        ora #$0080
        sep #$20
        .a8
        sta f:VB_MBANK
        lda ms_ch + 5,x         ; the source bank (MVN's operand)
        sta mvb
        rep #$20
        .a16
        lda ms_ch,x
        and #$0FFF
        ora #$7000
        tay
        lda ms_ch + 6,x
        dec a
        pha
        lda ms_ch + 3,x
        tax
        pla
        phb
        .byte $54, $00          ; mvn: dest bank 0 (the window), source bank:
mvb:    .byte $47
        plb
        sep #$30
        .a8
        .i8
        rts

; MEMAC A on (CPU, 4K at $7000), as hires.s gmon (own copies: the main code may be inside its memon, a VBI's f_sfstep its sfon).
; A8, DBR = this bank.
mon:    lda f:MCTLSH
        sta mss
        lda f:VB_MCTL
        sta msr
        lda f:VB_MBANK
        sta msb
        lda #$78
        sta f:MCTLSH            ; (copy for nmi816.inc)
        sta f:VB_MCTL
        rts
moff:   lda msb
        sta f:VB_MBANK
        lda mss
        sta f:MCTLSH
        lda msr
        sta f:VB_MCTL
        rts
