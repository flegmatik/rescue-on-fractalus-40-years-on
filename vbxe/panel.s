; panel.s - the 2x instruments in the middle of the panel (bank 7, $07C000;
; cockpit.py draws their static art, genhr.py the VRAM data in panel.inc).
;
; pck ($07C000), from hires.s hr_fend every flight frame (the blitter may
; be busy: the blip's and the compass's lists are only patched here, hires.s
; starts them when it finds the blitter idle; pck2 ($07C00A), from hr_fend's
; chunkend with the blitter idle, restores the targeting screen and plots
; the marker on it at once):
;  - the LR pilot blip (moved here from hires.s for room);
;  - the six lamps under the targeting screen: the game's cells (row 7,
;    columns 21-26 at $3492; char $A9 lit, $29 dark: bit 7) pick the lit or
;    dark sprite of each lamp's BCB;
;  - the targeting screen: a pristine copy restores it (the same list),
;    then player 3's rows for its lines are plotted over it at 2x (the
;    game's target marker, $4456, or its copy of the saucer, $4388): HPOSP3
;    on the panel is $CC (0: none), the width per bit SIZEP3 (the saucer's
;    class: $4552 quad, double, double, else normal), its colour COLPM3 =
;    $D6 (the panel DLI $4A64; palette 0 entries PN_MK0, PN_MK1 for the lit
;    top edge);
;  - the A and E bars (lines 16-71, one per player row $98-$CF): A is
;    player 0 (altitude, $40D1: $281A empty rows on top; COLPM0 = $D5) in
;    front of missile 3 ($281B; COLPM3 = $D6), E player 1 (energy $062F,
;    $41A7 / $41D0; COLPM1 = $DE, which the game sets by the energy level).
;    Each channel row is written (MEMAC) only when it changes: empty glass,
;    or the bar's shaded body, with a lit top row (genhr.py AE_*);
;  - the compass (genhr.py TAPE_*, cockpit v4): a boxless heading tape. The 89-pixel window of the 340-column
;    strip (252 per turn, 7 px per 10 degrees, N W S E: the game's order) is copied by 5 chained BCBs (the fade:
;    AND masks) into HUD_IMG, from the column pos = (hd >> 4) * 63 >> 8, hd = $3A.80 - $2886.$2885 (or $3A - $14
;    while $283D is set, as the game's $8EB5), the centre column pos + 44 at x 168; blank (zeros) while the game
;    blanks its characters ($45F2: $01).
; poff ($07C006), from hires.s hr_tube and hr_appr (every frame of the bay,
;    tube and approach): the VRAM blocks uploaded once; the A / E rows forgotten; step 0b: the HUD band (hdstep) and
;    the flight dashboard (genhr.py DB_IMG, build/dash.img, dbstep) uploaded a 4K bank a call, at boot and again
;    after each flight (ddirty); DB_IMG is permanent now (the doors' work image is in the scratch, DR_BUF).
; pdash ($07C00D) / pdrst ($07C010): the approach's tails, ladders, window copy lists and the dashboard's palette.
;    All the instruments below draw into it (palette 1).
; pbars ($07C003): NOT called now (saucer.s dropped the call: the flight view no
; longer carries the clearance bars; they come back in the HUD). It was, from
; saucer.s with the frame's list tail in the MEMAC
; window: the last two BCBs draw the clearance bars' empty parts
; (genhr.py bar_bcbs). The game's $282E / $282F (0..56, $9703 / $9764) cut
; its bars (salmon from the centre marker out, playfield value 1) from the
; outer ends ($4509 writes value 3 there): the empty parts are 2 * value
; overlay pixels from each outer end.
;
; The first pck uploads panel.inc's blocks, finishes the dashboard upload if the approach
; did not, and copies the scope's and the AH's faces into their pristine patches.
        .p816
        .include "build/hr.inc"
        .include "build/hook0syms.inc"  ; (equates only: H0_DRSTEP, H0_TBREV for the boot fade-in)

MCTLSH    = $0005FE             ; copy of VB_MCTL (nmi816.inc)
DCR_HUD   = $2F0003             ; dcr.s: the DCR tally's image written (hmsq, the window on)
DCR_PEND  = $2F0006             ; dcr.s: the image changed (pvx re-runs the shown buffer's tail; it clears it)
DCR_BST   = $2F0007             ; dcr.s: the booster indicator's tile into DB_IMG on change (hbst, from hdash; the window on)
        .include "vbxe.inc"             ; VB_* at VBPAGE (assembled for $D6 and $D7: mkreloc.py)
VCOUNT    = $00D40B
WIN       = $007000             ; MEMAC A window (4K)
TAB       = $018000             ; Atari colour -> R [256], G [256], B [256]
PALVC     = 112                 ; palette writes only below this VCOUNT (the
                                ; VBI, at 124, writes palette 1 too)

SBLK      = $01D2FF             ; hires.s SB_LOCK (bank 1)
FDM       = $01EF30             ; boot fade-in mode (bank 1 scratch; hires.s dr_pal3 reads it): 0 off, 1 black, 2 fading in, 3 fading out, 4 held black
FDA       = $01EF31             ; hires.s fvbi: non-zero = write palettes 2 / 3 scaled by FDS1 in this VBI's pphp2, then 0
FDS1      = $01EF32
TB_DOOR_  = $00008A             ; the game's bay doors counter (non-zero: the doors are opening)
G_LAMP    = $003492             ; the game's lamp cells (bit 7 clear: lit)
G_HP3     = $0000CC             ; HPOSP3 on the panel (0: none)
G_P3      = $000F00             ; player 3 (single line)
G_COL3    = $0000D6             ; COLPM3 on the panel (player 3, missile 3)
G_COL0    = $0000D5             ; COLPM0 (player 0: A)
G_COL1    = $0000DE             ; COLPM1 (player 1: E)
G_P0      = $000C00             ; players 0 and 1, the missiles (single line)
G_P1      = $000D00
G_M       = $000B00
G_ON      = $00004A             ; the saucer: active
G_CLS     = $00006A             ; ... its class (negative: none)
G_HDG     = $002885             ; the heading, 8.8 ($2886: 64 per turn)
G_HDGM    = $00283D             ; non-zero: the compass shows $14 instead
G_HDGA    = $000014
G_CPS     = $0032E3             ; the game's compass characters ($01: blank)
G_STAT    = $0032B7             ; the game's status line: message (14), score (6)
G_BARL    = $00282E             ; the clearance bars, 0..56
G_BARR    = $00282F
P3ROW0    = $88                 ; player row of cockpit line 0
BARH      = 56                  ; a bar's full length (game pixels)

        .segment "PANEL"
        jmp pck
        jmp pbars
        jmp poff
palok:  .byte 0                 ; ($07C009) the colours are set; hires.s hr_ckp
                                ; clears it when it rewrites palette 0
        jmp pck2                ; ($07C00A)
        jmp pdash               ; ($07C00D)
        jmp pdrst               ; ($07C010)
        jmp pvbi_f              ; ($07C013; the fades' hook, then pvbi)
        jmp plad                ; ($07C016)
        jmp sbjob               ; ($07C019) hires.s jobs: start a pending window copy (step B1)
        jmp sbfend              ; ($07C01C) hires.s chunkend: ... whenever (before the frame's list)
        jmp ptbup               ; ($07C01F) hires.s hr_tube (VBI): the tube image uploaded again (4 lines a call)
; step B1 (the landscape in the dashboard's window triangles; genhr.py SB_*): hires.s's blitter-start
; sequences in flight run with SBLK ($01D2FF, bank 1) != 0 (inc before the idle check, dec after the start);
; pvbi starts the copy list of the buffer the flip shows (SBL[b]: SB[b] -> DB_IMG's window pixels) if SBLK = 0 and the
; blitter is idle, else sbpend = buffer + 1 and hires.s starts it (sbjob when the beam is clear of the
; triangle lines, else sbfend before the frame's list). The counters are for the test (Altirra: db $07C022 L0D).
sbpend: .byte 0                 ; ($07C022) a copy is pending: buffer + 1
sbvbi:  .word 0                 ; ($07C023) copies started in the VBI
sbdef:  .word 0                 ; ($07C025) copies deferred (the VBI found the lock or a busy blitter)
sbtri:  .word 0                 ; ($07C027) deferred copies started while the beam was in the triangle lines
sbjb:   .word 0                 ; ($07C029) deferred copies started by hires.s jobs
sbfe:   .word 0                 ; ($07C02B) ... by chunkend
sbwarm: .byte 0                 ; ($07C02D) flips seen since the dashboard upload (the side storages are filled in time)
sbon:   .byte 0                 ; ($07C02E) the copy lists are in VRAM
dcam:   .byte 0                 ; ($07C02F) the door camera is up in DB_IMG (pilot.s): no window copy starts (it would overwrite it)
tlst:   .byte 0                 ; a flight frame has run since the approach lists' tails were last written
tbst:   .byte 1                 ; the tube image in TB_BUF is stale (the approach / the flight overwrote it; step 0c-b: at boot, the launcher
                                ; no longer bakes the pillars in): ptbup uploads it
tbl:    .word 0                 ; ... lines done
tbsrc:  .word 0                 ; ... next source offset (linear RAM bank PN_TBSB)
tbcnt:  .byte 0
        jmp ptbmk               ; ($07C037) tbd.s tbdrst: mark the tube image stale (JSL)
        jmp pphp2               ; ($07C03A) hires.s hr_tube (VBI): palette 2's phase pillar entries (step 0c-b)
sbk:    .byte 0                 ; the next list to build
sbbuf:  .word 0                 ; the buffer to copy (high byte 0)
sbd:    .word 0                 ; sbstep: the source offset of the buffer
sbad:   .word 0                 ; ... the list's VRAM address (low word)

; ------------------------------------------------------------ screen, lamps
        .a16
        .i16
pck:    php
        phb
        phk
        plb
        rep #$30
        sep #$20
        .a8
.ifdef R4JOB
        jsr r4ent               ; (R4: the jobs' invalidation, then stz nofr; the same 3 bytes: nothing moves)
.else
        stz nofr                ; (a flight frame: pvbi's watchdog)
.endif
        jsr wfix                ; (step 1: tlst = 1 below, as before; first the window triangles' pristine fill when an approach ran:
        nop                     ; 5 bytes as `lda #1 / sta tlst`: panel.s code before the end must not move (poff $07D55A))
        nop
        lda #$FF                ; (the blip list redraws the LR apex glow: pvbi's copy of it is stale)
        sta dshad+9
        lda #1                  ; (a flight draws into DB_IMG: poff uploads it again after the flight)
        sta ddirty
        lda #$78                ; MEMAC A on (the AH left it on)
        sta f:MCTLSH
        sta f:VB_MCTL
        lda upl
        bne :+
        jsr upload
        lda #1
        sta upl
:       lda hdon                ; the HUD band in VRAM (uploaded at boot by poff, a bank a call; a state that
        bne :+                  ; starts in flight finishes it here)
@hd:    jsr hdstep
        lda hdon
        beq @hd
:       lda dbon                ; the dashboard in VRAM (boot / after a flight: poff; a state that starts in flight
        bne :+                  ; finishes it here, before anything draws into it)
        jsr wait_blit
        sep #$20
        .a8
@db:    jsr dbstep
        lda dbon
        beq @db
        ldx #0                  ; the A / E rows are the dashboard's empty glass again
        lda #$FF
@sh:    sta sh,x
        inx
        cpx #2 * PN_AEG
        bne @sh
:       lda dpnd                ; palette 2's dashboard colours not written yet (pdash does it in the approach): colours below
        beq :+
        stz dpnd
        stz palok
:       lda lon                 ; the HUD ladders' sprites (a state that starts in flight)
        bne :+
@lad:   jsr ladstep
        lda lon
        beq @lad
:       lda sbon                ; the window copy lists (a state that starts in flight)
        bne :+
@sb:    jsr sbstep
        lda sbon
        beq @sb
:       lda ini
        bne :+
        lda f:SBLK              ; (a blitter start sequence: the VBI's window copy waits)
        inc a
        sta f:SBLK
        jsr wait_blit           ; (the last frame's lists may still run)
        sep #$20
        .a8
        jsr initbl
        lda f:SBLK
        dec a
        sta f:SBLK
        lda #1
        sta ini
:       rep #$30
.ifdef R4JOB
        jsr r4blip              ; (R4, PANELX: each job's list only when its inputs changed or it is invalid; every call
        sep #$20                ; the same 3 bytes as before: nothing in PANEL moves)
        .a8
        jsr r4lamps
        jsr r4cmp
        jsr colours
.ifdef AESKIP
        jsr aesk                ; (SPEED1, PANELX: ae only when its input rows or sh changed; the same 3 bytes)
.else
        jsr ae
.endif
        jsr r4ah
        lda #$FF                ; (every changed character)
        sta hbud
        jsr hud
        jsr r4fin               ; (hdashf, then the AH / blip / compass job flags into hires.s)
.else
        jsr blip
        sep #$20
        .a8
        jsr lamps
        jsr compass
        jsr colours
.ifdef AESKIP
        jsr aesk
.else
        jsr ae
.endif
        jsr ahdraw
        lda #$FF                ; (every changed character)
        sta hbud
        jsr hud
        jsr hdashf
.endif
        plb
        plp
        rtl

; the targeting screen and the lamps (PN_LIST, patched by pck), then the
; marker plotted on the restored screen; the blitter is idle. MEMAC A is
; on only for this (hr_fend has switched it off).
pck2:   php
        phb
        phk
        plb
        rep #$30
        sep #$20
        .a8
        lda #$78
        sta f:MCTLSH
        sta f:VB_MCTL
        jsr runbl
        jsr plot
        lda #0
        sta f:MCTLSH
        sta f:VB_MCTL
        plb
        plp
        rtl

; The LR pilot blip, taken over from GTIA missile M2 (mkpatch.py parks it at
; $B5). Cockpit v4 (C3): the LR is a fan. Every frame a list in draw buffer 3's padding restores the whole fan from a
; pristine patch (mode 0), draws the apex glow (lit or off), and, when there is a pilot ($0642 = range 1..9), his lit
; range ring (sprite, source / dest / size from the pn_r* tables) and, when he is on the scope ($CE = bearing $A3..$B3,
; $B5 = off it), the 5 x 5 plus at pn_bpos[(range - 1) * 17 + $CE - $A3] (genhr.py blip_tables). The BCBs' controls end
; the list after the last one wanted: apex ($01), ring ($09 on to it, then $01), plus.
; A16/X16 (from pck), DBR = 7: the tables are panel.inc's (genhr.py).
blip:
        rep #$20
        .a16
        lda #0                  ; B = 0 (tax copies B:A)
        sep #$20
        .a8
        lda #$78                ; MEMAC A on (hr_fend had switched it off)
        sta f:MCTLSH
        sta f:VB_MCTL
        lda #HR_BLBANK          ; sprites, patch and list: buffer 3's padding
        sta f:VB_MBANK
        lda #0                  ; BCB 1 (the LR apex box: pristine / lit, mode 0) ends the list: the fan and the glow, no ring, no blip
        sta f:HR_BLC0
        lda f:$0033DF           ; the game's flash cell: bit 7 set = lit; the glow's source: the lit or the zero sprite
        bpl @ao
        lda #<HR_APXLIT
        sta f:HR_BLAS
        lda #>HR_APXLIT
        sta f:HR_BLAS+1
        bra @ad
@ao:    lda #<HR_APXOFF
        sta f:HR_BLAS
        lda #>HR_APXOFF
        sta f:HR_BLAS+1
@ad:    lda f:$0642             ; range
        beq @skp
        cmp #HR_BLIPN + 1
        bcs @skp
        dec a
        tax                     ; X = range - 1
        lda pn_rsl,x            ; the lit ring's BCB
        sta f:HR_BLRS
        lda pn_rsh,x
        sta f:HR_BLRS+1
        lda pn_rdl,x
        sta f:HR_BLRD
        lda pn_rdh,x
        sta f:HR_BLRD+1
        lda pn_rw,x
        sta f:HR_BLRW
        lda pn_rh,x
        sta f:HR_BLRH
        lda #$08                ; the apex box chains to the ring, which ends the list
        sta f:HR_BLC0
        lda #$01
        sta f:HR_BLRC
        lda f:$CE               ; bearing: on the scope?
        sec
        sbc #HR_BCE0
        bcc @skp
        cmp #HR_BCEN
        bcs @skp
        rep #$20
        .a16
        and #$00FF
        sta bnew                ; o + 8 = 0 .. 16
        txa
        sta tmpw
        asl a
        asl a
        asl a
        asl a
        clc
        adc tmpw                ; (range - 1) * 17
        clc
        adc bnew
        asl a                   ; words
        tax
        lda pn_bpos,x
        sta f:HR_BLW1           ; the plus' destination
        sep #$20
        .a8
        lda #$09                ; the ring chains to the plus
        sta f:HR_BLRC
@skp:   rep #$20                ; (hires.s starts the list: jobs)
        .a16
        rts

wait_blit:                      ; (A16 out, as hires.s's)
        sep #$20
        .a8
:       lda f:VB_BLIT
        bne :-
        rep #$20
        .a16
        rts
        .a8

; the flight's compass tape strip, HUD band image and pillar strip (genhr.py TAPE_VRAM / HUD_IMG /
; FP_IMG, PN_HUDLEN bytes, build/hud.img at PN_HUDSB:0 in linear RAM) into VRAM, one 4K
; bank a call (hdstep) by MVN through the MEMAC A window (on: poff, pck); hdon after the last. Boot only
; (poff, a bank a call): nothing else uses that VRAM (the doors' buffer is not it). A8, X16 in and out.
hdstep: lda hdbk                ; (hdoff = 0, hdbk = 0 at the start: the first call sets the bank)
        bne @b
        rep #$20
        .a16
        stz hdoff
        sep #$20
        .a8
        lda #PN_HUDUP           ; the VRAM bank of the file's start (the compass strip; HUD_IMG follows: PN_HUDBK)
        sta hdbk
@b:     lda hdbk
        sta f:VB_MBANK
        rep #$20
        .a16
        lda #PN_HUDLEN
        sec
        sbc hdoff               ; bytes left
        cmp #$1001
        bcc :+
        lda #$1000              ; (4K a bank)
:       dec a                   ; (MVN moves A + 1; PN_HUDLEN > hdoff here)
        ldx hdoff               ; source: bank PN_HUDSB, offset hdoff
        ldy #WIN & $FFFF        ; dest: the window's start
        phb
        .byte $54, $00, PN_HUDSB    ; mvn: dest bank 0 (the window), source bank
        plb
        lda hdoff
        clc
        adc #$1000
        sta hdoff
        sep #$20
        .a8
        inc hdbk
        rep #$20
        .a16
        lda hdoff
        cmp #PN_HUDLEN
        sep #$20
        .a8
        bcc @r
        lda #1
        sta hdon
@r:     rts

; the blocks of panel.inc into VRAM (none crosses a 4K bank). A8, X16.
uptl:   ldx #PN_TAILOFS         ; (the approach lists' tails only: they come last in pn_blk)
        bra upblk
upload: ldx #0
upblk:  lda pn_blk,x
        ora pn_blk+1,x
        ora pn_blk+2,x
        beq @x
        lda pn_blk+1,x          ; 4K bank = address bits 12-19
        lsr a
        lsr a
        lsr a
        lsr a
        sta tmp
        lda pn_blk+2,x
        asl a
        asl a
        asl a
        asl a
        ora tmp
        ora #$80
        sta f:VB_MBANK
        rep #$20
        .a16
        lda pn_blk,x
        and #$0FFF
        tay
        sep #$20
        .a8
        lda pn_blk+3,x
        sta cnt
        inx
        inx
        inx
        inx
@b:     lda pn_blk,x
        phx
        tyx
        sta f:WIN,x
        plx
        inx
        iny
        dec cnt
        bne @b
        bra upblk
@x:     rts

initbl: lda #<PN_INIT
        sta f:VB_BLADR
        lda #>PN_INIT
        sta f:VB_BLADR+1
        lda #^PN_INIT
        bra go
runbl:  lda #<PN_LIST
        sta f:VB_BLADR
        lda #>PN_LIST
        sta f:VB_BLADR+1
        lda #^PN_LIST
go:     sta f:VB_BLADR+2
        lda #1
        BSTART 24
:       lda f:VB_BLIT
        bne :-
        rts

; the compass's BCBs patched and run. A8, X16.
compass:
        lda #PN_CPBANK
        sta f:VB_MBANK
        stz cbl
        lda f:G_CPS
        cmp #1
        bne @on
        lda f:G_CPS + 3
        cmp #1
        bne @on
        lda #1                  ; blank: every BCB copies the strip's last byte (0) to its whole window part
        sta cbl
        rep #$20
        .a16
        lda #PN_STRIPZ
        sta tmpw
        stz cstp
        sep #$20
        .a8
        stz cstx
        bra @put
@on:    lda f:G_HDGM
        beq @fine
        lda #$3A                ; (the game's other source: whole steps)
        sec
        sbc f:G_HDGA
        xba
        lda #$80
        rep #$20
        .a16
        bra @h
@fine:  rep #$20
        lda #$3A80              ; (+ half a step: centred on the game's)
        sec
        sbc f:G_HDG
@h:     and #$3FFF              ; hd: 0..16383, one turn
        lsr a
        lsr a
        lsr a
        lsr a                   ; n = hd >> 4 (0..1023)
        sta tmpw
        asl a
        asl a
        asl a
        asl a
        asl a
        asl a                   ; n * 64
        sec
        sbc tmpw                ; n * 63 (< 65536)
        xba
        and #$00FF              ; pos = n * 63 >> 8 = the window's left column of the 252-column strip (0..251)
        clc
        adc #PN_STRIP
        sta tmpw                ; (the first part's source; its window's centre = column pos + 44)
        lda #PN_STRIPW
        sta cstp
        sep #$20
        .a8
        lda #1
        sta cstx
@put:   ldx #0                  ; the 5 BCBs: source, source step y / x, then the next part's source
        ldy #0
@k:     rep #$20
        .a16
        lda tmpw
        sta f:WIN + PN_CPOFS,x
        lda cstp
        sta f:WIN + PN_CPOFS + 3,x
        sep #$20
        .a8
        lda cstx
        sta f:WIN + PN_CPOFS + 5,x
        lda cbl
        bne :+
        rep #$20
        .a16
        lda tmpw
        clc
        adc pn_cpinc,y
        sta tmpw
        sep #$20
        .a8
:       rep #$20
        .a16
        txa
        clc
        adc #21
        tax
        iny
        iny
        cpy #10
        bne @k
        sep #$20
        .a8
        rts                     ; (hires.s starts the list: jobs)

; each lamp's BCB copies the lit or the dark sprite. A8, X16.
lamps:  lda #PN_BANK
        sta f:VB_MBANK
        rep #$20
        .a16
        stz li
        lda #PN_SRC1
        sta lofs
@l:     ldx li
        sep #$20
        .a8
        lda f:G_LAMP,x
        rep #$20
        .a16
        and #$0080
        beq :+                  ; (bit 7 clear = lit, as the game's other lamps: $A9 dark, $29 lit)
        lda #PN_DARK
        bra :++
:       lda #PN_LIT
:       ldx lofs
        sta f:0,x               ; the source's low word (X = $7000 + offset)
        txa
        clc
        adc #21
        sta lofs
        inc li
        lda li
        cmp #6
        bne @l
        sep #$20
        .a8
        rts

; palette 2: entries PN_MK0 (COLPM3) and PN_MK1 (4 lighter), and the A / E
; bars' shades (4 darker, the colour, 4 lighter: COLPM3, COLPM0, COLPM1 from
; PN_CM3, PN_CP0, PN_CE), when one of the colours changes or hr_ckp has
; rewritten the palette (palok = 0); with them the fixed colours: the HUD's,
; the dashboard's (pn_p4: its art, the lamp sprites' and glass patterns', the
; blip, the AH ground). A8, X16.
colours:
        lda f:G_COL3
        cmp lastc
        bne @set
        lda f:G_COL0
        cmp lastc0
        bne @set
        lda f:G_COL1
        cmp lastc1
        bne @set
        lda palok
        beq @set
        rts
@set:   lda f:G_COL3
        sta lastc
        lda f:G_COL0
        sta lastc0
        lda f:G_COL1
        sta lastc1
:       lda f:VCOUNT
        cmp #PALVC
        bcs :-
        lda #2                  ; palette 2: the marker and the A / E shades
        sta f:PV_PSEL
        ldy #PN_MK0
        lda lastc
        jsr ent
        lda #4
        sta tmp
        lda lastc
        jsr lum
        ldy #PN_MK1
        jsr ent
        ldy #PN_CM3
        lda lastc
        jsr shades
        ldy #PN_CP0
        lda lastc0
        jsr shades
        jsr cecol               ; E's shades (+ the green of the normal level); the 9 bytes keep their size (cecol is at the end of
        .res 6, $EA             ; the file, like the step 0c-b routines: no existing code moves)
        lda palok               ; the fixed colours only after a rewrite of the palettes
        bne @fx
        lda #1                  ; palette 1: the HUD band's colours (pillar gradient, chrome,
        sta f:PV_PSEL           ; navy, compass; fixed RGB, genhr.py hud_palette)
        ldx #0
        lda #PN_HUDPAL
        sta tmp
@h:     lda tmp
        sta f:PV_CSEL
        lda pn_hudpal,x
        sta f:PV_CR
        lda pn_hudpal+1,x
        sta f:PV_CG
        lda pn_hudpal+2,x
        jsl PV_CB
        inx
        inx
        inx
        inc tmp
        cpx #PN_HUDN * 3
        bne @h
        lda #1                  ; ... the score's green and the amber (palette 1)
        ldx #PN_DASHN * 4
        ldy #PN_P4N * 4
        jsr wtab
        jsr dpal                ; the dashboard's (palette 2)
        lda #1
        sta palok
@fx:    lda #0                  ; (palette 0 selected, as before)
        sta f:PV_PSEL
@x:     rts

; palette A: entries X.. of pn_p4 (index, R, G, B) up to Y (exclusive); each one only below PALVC (the
; VBI selects palettes too: PSEL is set again for each). A8, X16.
wtab:   sta wpal
        sty wend
@e:     lda f:VCOUNT
        cmp #PALVC
        bcs @e
        lda wpal
        sta f:PV_PSEL
        lda pn_p4,x
        sta f:PV_CSEL
        lda pn_p4+1,x
        sta f:PV_CR
        lda pn_p4+2,x
        sta f:PV_CG
        lda pn_p4+3,x
        jsl PV_CB
        inx
        inx
        inx
        inx
        cpx wend
        bne @e
        rts
; the dashboard's colours in palette 2 (the tube rewrites it every VBI of its phase): the table, and entry
; PN_DTER (the terrain the window triangles show) = hires.s's OUT (palette 1's terrain band, panel.s PN_OUTR)
dpal:   lda #2
        ldx #0
        ldy #PN_DASHN * 4
        jsr wtab
@t:     lda f:VCOUNT
        cmp #PALVC
        bcs @t
        lda #2
        sta f:PV_PSEL
        lda #PN_DTER
        sta f:PV_CSEL
        lda f:PN_OUTR
        sta f:PV_CR
        lda f:PN_OUTR + 64
        sta f:PV_CG
        lda f:PN_OUTR + 128
        jsl PV_CB
        lda #0                  ; palette 1's landscape entries 1..46 mirrored into palette 2 at + 128 (the window copy's
        sta mrk                 ; XOR $80: hires.s palent keeps them current): terrain, sky, ridge
@r:     ldx mrk                 ; (high byte 0)
        lda mr_ent,x
        sta mre
        lda mr_role,x
        sta mrr
        ldy #0                  ; the band
@b:     tya
        clc
        adc mre
        sta f:PV_CSEL
        tya
        clc
        adc mrr
        sta mrx                 ; (high byte 0)
        ldx mrx
        lda f:PN_OUTB,x
        sta f:PV_CR
        lda f:PN_OUTB + 64,x
        sta f:PV_CG
        lda f:PN_OUTB + 128,x
        jsl PV_CB
        iny
        cpy #HR_BANDS
        bne @b
        inc mrk
        lda mrk
        cmp #3
        bne @r
        lda #PN_TINT            ; (STEPB_TINT: the side storage's conspicuous colour, palette 1 index 31)
        beq @n
        lda #PN_TINTE
        sta f:PV_CSEL
        lda #$FF
        sta f:PV_CR
        lda #$00
        sta f:PV_CG
        lda #$FF
        jsl PV_CB
@n:     rts
mr_role: .byte 48, 0, 16        ; OUT offsets (hires.s: terrain, sky, ridge role * 16 + band)
mr_ent:  .byte HR_TER + 128, HR_SKYC + 128, HR_RIDGE + 128
mrk:    .word 0
mre:    .byte 0
mrr:    .byte 0
mrx:    .word 0
; A = colour: entries Y, Y + 2, Y + 4 = 4 darker, it, 4 lighter
shades: sta col
        lda #<-4
        sta tmp
        lda col
        jsr lum
        jsr ent
        iny
        iny
        lda col
        jsr ent
        iny
        iny
        lda #4
        sta tmp
        lda col
        jsr lum
; palette 0 entry Y = Atari colour A (Y kept)
ent:    sta cw                  ; (cw + 1 stays 0)
        tya
        sta f:PV_CSEL
        ldx cw
        bra rgb
; A = colour with its luminance moved by tmp (signed), clamped to 0..$0E
lum:    pha
        and #$0E
        clc
        adc tmp
        bpl :+
        lda #0
:       cmp #$0F
        bcc :+
        lda #$0E
:       sta tmp2
        pla
        and #$F0
        ora tmp2
        rts
rgb:    lda f:TAB,x
        sta f:PV_CR
        lda f:TAB+256,x
        sta f:PV_CG
        lda f:TAB+512,x
        jsl PV_CB
        rts

; player 3's rows for the screen's inner lines, 2 overlay pixels per colour
; clock, clipped to the inside. A8, X16.
plot:   lda f:G_HP3
        bne :+
        rts
:       rep #$20
        .a16
        and #$00FF
        sec
        sbc #$2C
        asl a
        sta x0                  ; overlay x of the player's left edge
        lda #2
        sta w2                  ; overlay pixels per bit
        sep #$20
        .a8
        lda f:G_ON
        beq :+
        lda f:G_CLS
        bmi :+
        cmp #3
        bcs :+
        rep #$20
        .a16
        and #$00FF
        asl a
        tax
        lda sizw,x
        sta w2
        sep #$20
        .a8
:       rep #$20
        .a16
        lda #PN_SY0 + 1
        sta yy
        lda #PN_CKROW0 + PN_W
        sta ra
        stz prev
@row:   lda yy
        clc
        adc #P3ROW0
        tax
        sep #$20
        .a8
        lda f:G_P3,x
        sta cur
        beq @nr
        jsr prow
@nr:    lda cur
        sta prev
        rep #$20
        .a16
        lda ra
        clc
        adc #PN_W
        sta ra
        inc yy
        lda yy
        cmp #PN_SY1 - 1
        bne @row
        sep #$20
        .a8
        rts

; one row: cur's bits (bit 7 left), lit where the row above has none. A8.
prow:   lda #$80
        sta mask
        rep #$20
        .a16
        lda x0
        sta px
@bit:   sep #$20
        .a8
        lda cur
        and mask
        beq @skip
        lda prev
        and mask
        beq :+
        lda #PN_MK0
        bra :++
:       lda #PN_MK1
:       sta colr
        rep #$20
        .a16
        lda w2
        sta k
        lda px
        sta xx
@px:    lda xx                  ; inside the screen's frame?
        sec
        sbc #PN_SX0 + 1
        bmi @nx
        lda xx
        sec
        sbc #PN_SX1 - 1
        bpl @nx
        lda ra                  ; VRAM address (bank 0: genhr.py asserts it)
        clc
        adc xx
        sta va
        xba
        and #$00F0
        lsr a
        lsr a
        lsr a
        lsr a
        ora #$0080
        sep #$20
        .a8
        sta f:VB_MBANK
        rep #$20
        .a16
        lda va
        and #$0FFF
        ora #$7000
        tax
        sep #$20
        .a8
        lda colr
        sta f:0,x
        rep #$20
        .a16
@nx:    inc xx
        dec k
        bne @px
@skip:  rep #$20
        .a16
        lda px
        clc
        adc w2
        sta px
        sep #$20
        .a8
        lsr mask
        beq :+
        brl @bit
:       rts

; ------------------------------------------------------------ live HUD band
; Cockpit v4 (C1 + C2). The message is drawn into the dashboard's notification strip (DB_IMG, palette 2), the rest
; into HUD_IMG (genhr.py; VRAM $52000, step W, uploaded once by hudcp, so these shadows stay valid across the
; phases), through the MEMAC A window; only what changed:
;  - the message (hmsg): the game's status line G_STAT chars 0..13, each glyph a bold 6 x 7 cell (amber on the
;    strip's dark brown), pitch 7, centred in the 97 px field by the message's length (the last non-blank code + 1);
;    a change of that length clears the field and redraws, otherwise only the cells that changed;
;  - the score (top right, boxless): chars 14..19, bold faces doubled in height with a 1-px shadow (hscell),
;    cells of 8 x 15, pitch 8, palette 1 amber / shadow;
;  - the wing clearance bars (2 lines x 54): $282E / $282F, 0..56: the empty part is
;    round(v * 54 / 56) pixels from the outer end (sky), the rest amber.
; A byte of the shadow per character (the code & $3F); bar shadows $FF. A8, X16.
        .a8
        .i16
hud:    jsr hmsg
        lda #1                  ; the score (HUD_IMG, mode "score cells")
        sta hsc
        lda #PN_HUDBK
        sta hbs
        rep #$20
        .a16
        lda #14                 ; (the score: characters 14..19)
        sta ci
        lda #PN_SCOFF
        sta cofs
        lda #0                  ; (the bold faces)
        sta fofs
        sep #$20
        .a8
@s:     jsr hchar
        rep #$20
        .a16
        lda cofs
        clc
        adc #PN_SCPITCH
        sta cofs
        sep #$20
        .a8
        lda ci
        cmp #20
        bne @s
        lda f:G_BARL            ; the bars
        cmp #57
        bcc :+
        lda #56
:       cmp bshl
        beq @r
        sta bshl
        ldx #PN_BARLOFF
        stz bside
        jsr hbar
@r:     lda f:G_BARR
        cmp #57
        bcc :+
        lda #56
:       cmp bshr
        beq @x
        sta bshr
        ldx #PN_BARROFF
        ldy #1                  ; (bside first: A holds the value for hbar)
        sty bside
        jsr hbar
@x:     rts

; the message in the notification strip (DB_IMG): n = its length (G_STAT's last non-blank code + 1; 0 = blank). When
; n differs from the length drawn (mshn) the field is cleared (the cells' codes mshad = blank) and the cells follow
; (at most hbud a call); the cells' x offset pn_msgx[n] centres the text.
hmsg:   jmp hmsq                ; (step 0d marquee, at the end of the file; the same size as stz hsc: nothing moves)
        ldx #PN_MSGN - 1
@t:     lda f:G_STAT,x
        and #$3F
        bne @f
        dex
        bpl @t
@f:     inx                     ; X = n (0 when all blank)
        txa
        sta mn
        cmp mshn
        beq @s
        sta mshn
        lda #PN_DBBK            ; clear the field
        sta hbs
        rep #$20
        .a16
        lda #PN_MSGOFF
        sta hoff
        sep #$20
        .a8
        lda #PN_MSGH
        sta syc
@c:     jsr hsel
        lda #PN_NBG
        ldy #PN_MSGW
        jsr hwrun
        jsr hnext
        dec syc
        bne @c
        ldx #0
        txa
:       sta mshad,x             ; (no cell drawn)
        inx
        cpx #PN_MSGN
        bne :-
@s:     lda mn
        beq @x
        lda #PN_DBBK
        sta hbs
        lda #PN_NBG
        sta bgc
        lda #PN_NAMB
        sta fgc
        lda #6
        sta gw
        lda #1
        sta sy
        rep #$20
        .a16
        stz ci
        lda #1
        sta sxw
        lda #0
        sta fofs
        lda mn
        and #$00FF
        tax
        sep #$20
        .a8
        lda pn_msgx,x
        rep #$20
        .a16
        and #$00FF
        clc
        adc #PN_MSGOFF
        sta cofs
        sep #$20
        .a8
@m:     jsr hchar
        rep #$20
        .a16
        lda cofs
        clc
        adc #PN_MSGPITCH
        sta cofs
        sep #$20
        .a8
        lda ci
        cmp mn
        bne @m
@x:     rts

; character ci (cofs: its cell's offset in HUD_IMG): redrawn if its code changed; ci + 1
hchar:  ldx ci
        lda f:G_STAT,x
        and #$3F
        cmp mshad,x
        beq @n
        pha
        lda hbud                ; at most hbud redraws a call (pvbi: 2 a VBI; the rest follows)
        beq @s
        dec hbud
        pla
        sta mshad,x
        jsr hglyph
        rep #$20
        .a16
        lda cofs
        sta hoff
        sep #$20
        .a8
        lda hsc
        beq :+
        jsr hscell
        bra @n
:       jsr hcell
        bra @n
@s:     pla
@n:     inc ci
        rts

; the glyph of the game's character code A (0..63): its 7 rows (fofs: the 4 x 7 or the 5 x 7 faces) in gbuf
hglyph: rep #$20
        .a16
        and #$00FF
        tax
        sep #$20
        .a8
        lda pn_gidx,x           ; the glyph's slot
        rep #$20
        .a16
        and #$00FF
        sta tmpw
        asl a
        asl a
        asl a
        sec
        sbc tmpw                ; * 7
        clc
        adc fofs
        tax
        sep #$20
        .a8
        ldy #0
@c:     lda pn_font,x
        sta gbuf,y
        inx
        iny
        cpy #7
        bne @c
        rts

; the glyph in gbuf (rows left-aligned from bit 7, gw bits wide, each sxw pixels wide, sy lines
; high) at hoff: fgc on bgc
hcell:  ldy #0
        sty gr
@row:   ldy gr
        lda gbuf,y
        sta gb
        lda sy
        sta syc
        lda gr                  ; the background of this glyph row: bgc2 from row bg2r on
        cmp bg2r
        lda bgc
        bcc :+
        lda bgc2
:       sta bgr
@sub:   jsr hsel
        lda gb
        sta gbt
        lda gw
        sta gcnt
@bit:   asl gbt
        lda bgr
        bcc @c
        lda fgc
@c:     ldy sxw
        jsr hwrun
        dec gcnt
        bne @bit
        jsr hnext
        dec syc
        bne @sub
        inc gr
        lda gr
        cmp #7
        bne @row
        rts

; a score cell (hsc = 1): the glyph in gbuf (6 bits a row, left-aligned from bit 7) in 15 lines of 8 pixels at hoff:
; amber (PN_AMB) where the glyph's row line >> 1 has a bit (lines 0..13: each row twice), else PN_SHAD where it
; has one at (-1, -1) (the shadow: (+1, +1)), else 0 (transparent). One window select a line (genhr asserts that
; no 4K boundary falls inside a cell row). A8, X16.
hscell: rep #$20
        .a16
        stz gr
@l:     sep #$20
        .a8
        stz am
        stz sm
        rep #$20
        .a16
        lda gr
        cmp #14
        bcs @s
        lsr a
        tax
        sep #$20
        .a8
        lda gbuf,x
        sta am
        rep #$20
        .a16
@s:     lda gr
        beq @w
        dec a
        lsr a
        tax
        sep #$20
        .a8
        lda gbuf,x
        lsr a
        sta sm
@w:     sep #$20
        .a8
        jsr hsel
        lda #PN_SCPITCH
        sta gcnt
@px:    asl sm
        lda #0
        bcc :+
        lda #PN_SHAD
:       asl am
        bcc :+
        lda #PN_AMB
:       sta f:0,x
        inx
        dec gcnt
        bne @px
        jsr hnext
        inc gr
        lda gr
        cmp #PN_SCH
        bne @l
        rts

; a bar (X = its first pixel's offset, bside 0 left / 1 right), value A: 1 line
hbar:   stx hoff
        rep #$20
        .a16
        and #$00FF
        tax
        sep #$20
        .a8
        lda pn_bare,x
        rep #$20
        .a16
        and #$00FF
        sta be                  ; empty pixels
        lda #54
        sec
        sbc be
        sta bl                  ; lit ones
        sep #$20
        .a8
        lda #1
        sta syc
@l:     jsr hsel
        lda bside
        bne @rt
        ldy be                  ; left: the empty part from the outer end, then the lit one
        lda #PN_SKY
        jsr hwrun
        ldy bl
        lda #PN_AMB
        jsr hwrun
        bra @n
@rt:    ldy bl                  ; right: lit, then the empty part at the outer end
        lda #PN_AMB
        jsr hwrun
        ldy be
        lda #PN_SKY
        jsr hwrun
@n:     jsr hnext
        dec syc
        bne @l
        rts

; ------------------------------------------------------------ live dashboard readouts
; DB_IMG (palette 2), drawn on change like the HUD band (shadows dshad: 5 digits, then 4 lamps; $FF at every
; upload of the dashboard, dbstep). The game's right console: RANGE $0642 (one digit; the game shows 0 when no
; pilot), ENEMIES $0641 (BCD, 2 digits), PILOT $0628 (BCD, 2 digits; orange, steady green (bit 7) once $062B <> 0:
; the quota reached; the game blinks its cells, the blink is not copied); lamps: the game's cells $3355 SHIELDS, $3388 AIR LOCK,
; $3356 MOTHER SHIP (bit 7 clear: lit; written $35/$B5 flashing by $50F0); BEAC: $0642 (1..9: lit; 0: dark;
; 1..2: the flash cell $33DF, bit 7 set = $9E). A8, X16.
hdash:  lda #PN_DBBK
        sta hbs
        rep #$20
        .a16
        lda #1
        sta sxw
        lda #PN_F5OFS
        sta fofs
        sep #$20
        .a8
        lda #5
        sta gw
        lda #1
        sta sy
        lda rngv                ; (step 0d: 0 in the phases)
        nop                     ; (was lda f:$000642: the same size, nothing below moves)
        and #$0F
        ldx #0
        jsr dfield
        lda f:$000641
        lsr a
        lsr a
        lsr a
        lsr a
        ldx #1
        jsr dfield
        lda f:$000641
        and #$0F
        ldx #2
        jsr dfield
        stz hf
        lda f:$00062B
        beq @p
        lda f:$00004B
        and #$00                ; (was #$0C: the game's blink phase; now steady: bit 7 = the green colour (pn_dfld)
        bne @p                  ;  whenever the quota is reached; same size, nothing below moves (poff $07D55A))
        lda #$80
        sta hf
@p:     lda f:$000628
        lsr a
        lsr a
        lsr a
        lsr a
        ora hf
        ldx #3
        jsr dfield
        lda f:$000628
        and #$0F
        ora hf
        ldx #4
        jsr dfield
        lda f:$003355           ; SHLD
        and #$80
        eor #$80
        ldx #0
        jsr dlamp
        lda f:$003388           ; LOCK
        and #$80
        eor #$80
        ldx #1
        jsr dlamp
        lda f:$003356           ; MSHP
        and #$80
        eor #$80
        ldx #2
        jsr dlamp
        lda rngv                ; BEAC: lit while the LR has a pilot (range 1..9), flashing as the game's apex
        nop
        beq @b                  ; cells while within 2 (they are $9E / $1E), dark at 0
        cmp #3
        bcs @bl
        lda f:$0033DF
        and #$80
        bra @b
@bl:    lda #$80
@b:     ldx #3
        jsr dlamp
        jsr dthr
        jsr hbst                ; (2026-11-20: was jsr dbtn, the same size: hbst runs dbtn, then dcr.s's booster indicator)
        rts

; ------------------------------------------------------------ C4: the throttle and the L / S / A buttons
; Both are drawn in DB_IMG by the CPU through the MEMAC window, on change (shadows dshad+10 / +11, $FF after an upload), from
; tables in dash.img's tail (cart bank PN_DBSB, never uploaded; genhr.py dash_tail). Rows go through MVN: the pristine row
; (or lit patch row) of the table is moved into the window, the throttle's rows through a 17-byte buffer (trow) with the
; grip / shaft / lit detents laid over it. No row crosses a 4K boundary (genhr asserts); hsel per row. A8, X16 in and out.
PNBANK = $07                    ; this code's bank (the MVN destination / source of trow)

; THROTTLE. Thrust t = 8 - min($6F, 8) (0..8; $6F = 8 is the landing mode: t = 0, the grip at the bottom). Grip top row
; gy = 75 - 4t (local row), 7 rows: row d = 0 x 6..17 highlight, d = 1..5 x 5..18 red (d = 2..4: the thumb button x 16..17),
; d = 6 x 6..17 lower edge; below it, down to row 80, the shaft x 11..12 ((80 - y) % 3 = 0: the darker chrome); detent k (row 79 - 4k,
; x 19, 3 px wide for k % 4 = 0, else 2) is amber for k <= t. A change redraws the rows between the old and the new grip
; (detents and shaft flip only there); after an upload (shadow $FF) all 39 rows (local rows 43..81).
dthr:   lda f:$00006F
        cmp #9
        bcc :+
        lda #8                  ; (min($6F, 8))
:       cmp dshad+10
        bne :+
        rts
:       sta thm
        lda #8
        sec
        sbc thm
        sta thn                 ; the new thrust
        lda dshad+10
        cmp #$FF
        beq @all
        lda #8
        sec
        sbc dshad+10
        sta tho                 ; the old thrust
        lda thn
        sta thl                 ; tmin, tmax
        lda tho
        sta thh
        cmp thn
        bcs @rng                ; (old >= new)
        lda thn
        sta thh
        lda tho
        sta thl
        bra @rng
@all:   stz thl
        lda #8
        sta thh
@rng:   lda thh                 ; the first row: 75 - 4 tmax; the row count: 7 + 4 (tmax - tmin)
        asl a
        asl a
        sta tmp
        lda #75
        sec
        sbc tmp
        sta thy
        lda thh
        sec
        sbc thl
        asl a
        asl a
        clc
        adc #7
        sta thrc
        lda thn
        asl a
        asl a
        sta thn4
        lda #8
        sec
        sbc thh
        sta thk                 ; tmax rows of 4 above the first of the tile (row 43 = the grip's top at t = 8)
        rep #$20
        .a16
        lda #PN_THROFF
        sta hoff
        lda #PN_THRSRC
        sta tsrc
        sep #$20
        .a8
@o:     lda thk
        beq @row
        rep #$20
        .a16
        lda hoff
        clc
        adc #4 * PN_HUDW
        sta hoff
        lda tsrc
        clc
        adc #4 * PN_THRW
        sta tsrc
        sep #$20
        .a8
        dec thk
        bra @o
@row:   rep #$30                ; the pristine row into the buffer
        .a16
        .i16
        lda #PN_THRW - 1
        ldx tsrc
        ldy #trow
        phb
        .byte $54, PNBANK, PN_DBSB      ; mvn: dest bank (this code's), source bank
        plb
        stx tsrc                ; (X ran on to the next row)
        sep #$20
        .a8
        lda thy                 ; d = y - gy
        sec
        sbc #75
        clc
        adc thn4
        bmi @det                ; above the grip
        sta thd
        cmp #7
        bcs @sh
        cmp #0
        bne @g1
        lda #PN_THI             ; d = 0
        ldx #1
        ldy #12
        jsr thrun
        bra @det
@g1:    cmp #6
        beq @g6
        lda #PN_TRED            ; d = 1..5
        ldx #0
        ldy #14
        jsr thrun
        lda thd
        cmp #2
        bcc @det
        cmp #5
        bcs @det
        lda #PN_TTHUMB          ; d = 2..4: the thumb button
        ldx #11
        ldy #2
        jsr thrun
        bra @det
@g6:    lda #PN_TLO
        ldx #1
        ldy #12
        jsr thrun
        bra @det
@sh:    lda thy                 ; d >= 7: the shaft down to row 80 (its stripes anchored at row 80: (80 - y) % 3 = 0 darker)
        cmp #81
        bcs @det
        lda #80
        sec
        sbc thy
@m:     cmp #3
        bcc @mm
        sbc #3
        bra @m
@mm:    cmp #0
        beq @c2
        lda #PN_TCH1
        bra @sw
@c2:    lda #PN_TCH2
@sw:    ldx #6
        ldy #2
        jsr thrun
@det:   lda #79                 ; a detent row: 79 - y = 4k
        sec
        sbc thy
        bmi @out
        sta thd
        and #3
        bne @out
        lda thd
        lsr a
        lsr a
        sta thk
        lda thn
        cmp thk
        bcc @out                ; k > t: unlit
        ldy #2
        lda thk
        and #3
        bne :+
        ldy #3
:       lda #PN_TAMB
        ldx #14
        jsr thrun
@out:   jsr hsel               ; the buffer into the window
        rep #$30
        .a16
        .i16
        txy
        ldx #trow
        lda #PN_THRW - 1
        phb
        .byte $54, $00, PNBANK  ; mvn: dest bank 0 (the window), source bank
        plb
        sep #$20
        .a8
        jsr hnext
        inc thy
        dec thrc
        beq @done
        brl @row
@done:  lda thm
        sta dshad+10
        rts

; Y bytes of colour A into the row buffer from index X
thrun:  sta trow,x
        inx
        dey
        bne thrun
        rts

; BUTTONS L (landing mode: $6F = 8, or on the ground: $3D <> 0), S (systems on: $3E = 0), A (the airlock lamp: $3388 bit 7
; clear, as the LOCK lamp). mask L 1, S 2, A 4. On a change: pass 1 the unlit span (3 buttons, 37 x 11), pass 2 each lit
; button's 13 x 11 patch in the order L, S, A (the right-hand lit button's glow ring wins on a shared column).
dbtn:   stz bm
        lda f:$00006F
        cmp #8
        beq @l
        lda f:$00003D
        beq @s
@l:     lda #1
        sta bm
@s:     lda f:$00003E
        bne @a
        lda bm
        ora #2
        sta bm
@a:     lda f:$003388
        bmi @c
        lda bm
        ora #4
        sta bm
@c:     lda bm
        cmp dshad+11
        bne :+
        rts
:       sta dshad+11
        rep #$20
        .a16
        lda #PN_BTNOFF
        sta hoff
        lda #PN_BTNSRC
        sta tsrc
        sep #$20
        .a8
        lda #PN_BTNH
        sta thrc
@p1:    jsr hsel
        rep #$30
        .a16
        .i16
        txy
        ldx tsrc
        lda #PN_BTNW - 1
        phb
        .byte $54, $00, PN_DBSB
        plb
        stx tsrc
        sep #$20
        .a8
        jsr hnext
        dec thrc
        bne @p1
        rep #$20
        .a16
        lda #PN_BLSRC
        sta btsrc
        lda #PN_BTNOFF
        sta btdst
        sep #$20
        .a8
        lda bm
        sta bmk
        lda #3
        sta bi
@b:     lsr bmk
        bcc @nx
        rep #$20
        .a16
        lda btsrc
        sta tsrc
        lda btdst
        sta hoff
        sep #$20
        .a8
        lda #PN_BTNH
        sta thrc
@r:     jsr hsel
        rep #$30
        .a16
        .i16
        txy
        ldx tsrc
        lda #PN_BLW - 1
        phb
        .byte $54, $00, PN_DBSB
        plb
        stx tsrc
        sep #$20
        .a8
        jsr hnext
        dec thrc
        bne @r
@nx:    rep #$20
        .a16
        lda btsrc
        clc
        adc #PN_BLLEN
        sta btsrc
        lda btdst
        clc
        adc #PN_BLW - 1         ; (the next button: 12 columns on)
        sta btdst
        sep #$20
        .a8
        dec bi
        bne @b
        rts

; digit A (0..15, bit 7: flash) in field X (pn_dfld): drawn if changed
dfield: cmp dshad,x
        beq @x
        sta dshad,x
        sta dv
        rep #$20
        .a16
        txa
        and #$00FF
        sta tmpw
        asl a
        clc
        adc tmpw
        asl a                   ; * 6
        tax
        lda pn_dfld,x
        sta hoff
        sep #$20
        .a8
        lda pn_dfld+4,x
        sta bgc
        lda pn_dfld+5,x
        sta bgc2
        lda pn_dfld+2,x
        sta fgc
        lda dv
        bpl @n
        lda pn_dfld+3,x
        sta fgc
@n:     lda dv
        and #$0F
        ora #$10                ; the game's character code of the digit
        jsr hglyph
        lda #PN_DBG2ROW         ; (the range digit's lower rows are on the next panel step: bgc2)
        sta bg2r
        jsr hcell
        lda #7                  ; (the other cells: one background)
        sta bg2r
@x:     rts

; lamp X, A = $80 lit, 0 dark: its inner 4 x 3 pixels (a glint of 2 x 1 on top when lit)
dlamp:  cmp dshad+5,x
        beq @x
        sta dshad+5,x
        sta dv
        rep #$20
        .a16
        txa
        and #$00FF
        asl a
        asl a
        tax                     ; * 4
        lda pn_dlamp,x
        sta hoff
        sep #$20
        .a8
        lda pn_dlamp+2,x
        sta lc
        lda pn_dlamp+3,x
        sta lg
        lda dv
        bmi @l
        lda #PN_LDARK
        sta lc
        sta lg
@l:     stz gr
@r:     jsr hsel
        lda gr
        bne @p
        ldy #2
        lda lg
        jsr hwrun
        ldy #2
        lda lc
        jsr hwrun
        bra @n
@p:     ldy #4
        lda lc
        jsr hwrun
@n:     jsr hnext
        inc gr
        lda gr
        cmp #3
        bne @r
@x:     rts

; the LR apex glow in DB_IMG by the CPU (pvbi: no flight frame redraws the face, whose blip list draws it): lit when
; the game's flash cell $33DF has bit 7 set; drawn on change. A8, X16.
dapex:  lda f:$0033DF
        and #$80
        cmp dshad+9
        beq @x
        sta dshad+9
        sta dv
        lda #PN_DBBK
        sta hbs
        rep #$20
        .a16
        lda #PN_APXOFF
        sta hoff
        sep #$20
        .a8
        stz gr
        ldy #0
@r:     jsr hsel
        lda #PN_APXW
        sta lck
@p:     lda dv
        bmi @l
        lda pn_apx0,y
        bra @w
@l:     lda pn_apxl,y
@w:     sta f:0,x
        inx
        iny
        dec lck
        bne @p
        jsr hnext
        inc gr
        lda gr
        cmp #PN_APXH
        bne @r
@x:     rts

; (dbstep, at the end of an upload) every readout redraws
rdsh:   rep #$20                ; (the AH window is drawn again)
        .a16
        lda #$FFFF
        sta ahsb
        sta ahsp
        sep #$20
        .a8
        ldx #0
        lda #$FF
:       sta dshad,x
        inx
        cpx #12
        bne :-
        ldx #0                  ; the notification strip is blank again: no message cell is drawn
        txa
:       sta mshad,x
        inx
        cpx #PN_MSGN
        bne :-
        stz mshn
        rts

hnext:  rep #$20                ; hoff: the next line
        .a16
        lda hoff
        clc
        adc #PN_HUDW
        sta hoff
        sep #$20
        .a8
        rts

; the window for HUD_IMG offset hoff: bank PN_HUDBK + (hoff >> 12), X = $7000 + (hoff & $FFF)
hsel:   lda hoff+1
        lsr a
        lsr a
        lsr a
        lsr a
        clc
        adc hbs
        sta hbk
        sta f:VB_MBANK
        rep #$20
        .a16
        lda hoff
        and #$0FFF
        ora #$7000
        tax
        sep #$20
        .a8
        rts

; Y pixels of colour A at X (the window), the next bank where the run crosses the window's end
hwrun:  cpy #0
        beq @x
@l:     sta f:0,x
        inx
        cpx #$8000
        bne @n
        pha
        inc hbk
        lda hbk
        sta f:VB_MBANK
        pla
        ldx #$7000
@n:     dey
        bne @l
@x:     rts

; ------------------------------------------------------------ A and E tapes
; Cockpit v4 (C3): per tape row t (0..PN_AEN - 1, top to bottom) the game's row X = pn_aemap[t] (player row PN_AEP0 + X; the
; game has PN_AEG = 56 rows, a tape 42): the pattern the game's players give (A: player 0 over missile 3 over the empty well;
; E: player 1 over the well; a bar's top row where the sampled row above has none of it), written (PN_AEW pixels) when it
; differs from the one shown. The shadows and the tables pn_aeb / pn_aeo are indexed by the game's row X (A: X, E: PN_AEG + X).
; (SPEED1 AESKIP) the rows are read from aesk's copy AE_CP (vbxe.inc; taken right before, so the rows shown are a function of
; the copy, which aesk compares with the game's rows next time); without AESKIP from the game's player / missile bytes.
; A8, X16.
.ifdef AESKIP
AE_P0   = AE_CP                 ; player 0 rows PN_AEP0 ..
AE_M    = AE_CP + PN_AEG        ; the missiles' rows, AND $C0 (missile 3)
AE_P1   = AE_CP + 2 * PN_AEG    ; player 1 rows
.else
AE_P0   = G_P0 + PN_AEP0
AE_M    = G_M + PN_AEP0
AE_P1   = G_P1 + PN_AEP0
.endif
        .a8
        .i16
ae:     lda #1
        sta aeon
        ldx #0
        stx pp0                 ; (pp0, pm3: the row above, none at row 0)
        stz pp1
        stx aet
@row:   rep #$20
        .a16
        lda aet
        asl a
        tax
        lda pn_aemap,x
        tax                     ; X = the game's row of this tape row
        sep #$20
        .a8
        ldy #5                  ; A
        lda f:AE_P0,x
        beq @m
        lda pp0
        beq @a
        dey
        bra @a
@m:     ldy #3
        lda f:AE_M,x
        and #$C0
        beq @e
        lda pm3
        beq @a
        dey
        bra @a
@e:     jsr glass
@a:     tya
        cmp sh,x
        beq @ad
        sta sh,x
        sta pat
        jsr wrow
@ad:    ldy #7                  ; E
        lda f:AE_P1,x
        beq @f
        lda pp1
        beq @b
        dey
        bra @b
@f:     jsr glass
@b:     tya
        cmp sh + PN_AEG,x
        beq @bd
        sta sh + PN_AEG,x
        sta pat
        phx
        rep #$20
        .a16
        txa
        clc
        adc #PN_AEG
        tax
        sep #$20
        .a8
        jsr wrow
        plx
@bd:    lda f:AE_P0,x
        sta pp0
        lda f:AE_M,x
        and #$C0
        sta pm3
        lda f:AE_P1,x
        sta pp1
        rep #$20
        .a16
        inc aet
        lda aet
        cmp #PN_AEN
        sep #$20
        .a8
        beq :+
        brl @row
:       rts
glass:  ldy #0                  ; the empty well
        rts

; tape row X (A: the game's row 0..PN_AEG - 1, E: PN_AEG..) = pattern pat. A8, X16
; (X, Y kept).
wrow:   phx
        phy
        lda pn_aeb,x
        sta f:VB_MBANK
        rep #$20
        .a16
        txa
        asl a
        tax
        lda pn_aeo,x
        tax                     ; X = the row in the MEMAC window
        lda pat
        and #$00FF
        asl a
        asl a
        asl a
        tay                     ; Y = the pattern
        sep #$20
        .a8
        lda #PN_AEW
        sta cnt
:       lda pn_aep,y
        sta f:0,x
        inx
        iny
        dec cnt
        bne :-
        ply
        plx
        rts

; ------------------------------------------------------------ AH window
; Cockpit v4 (C3). The game's bank ($291C, 0..10) and pitch ($291D, 0..24: the ranges the game's code gives them, clamped here
; anyway) pick one of 11 baked images (ahbake.py, linear RAM bank PN_AHSB, IW x IH = 43 x 59): when either differs from
; the one drawn (ahsb / ahsp, $FFFF after a dashboard upload: rdsh), the window's PN_AHROWS rows are copied into DB_IMG
; (MVN through the MEMAC A window, one bank select a row, pn_ahrow: bank, window address, source column offset, width):
; window row r shows image row r + 26 - pitch (pn_ahoff = (26 - pitch) * IW). The fixed symbol is blitted over it by
; hires.s every frame (ahp). The redraw waits (up to 2 frames) while the beam is within PN_AHVC0..PN_AHVC1 (VCOUNT: about 31
; scanlines before the window's first line until its last). A8, X16 in and out.
        .a8
        .i16
ahdraw: rep #$20
        .a16
        lda f:$00291C
        and #$00FF
        cmp #11
        bcc :+
        lda #10
:       sta ahbn
        lda f:$00291D
        and #$00FF
        cmp #25
        bcc :+
        lda #24
:       sta ahpn
        cmp ahsp
        bne @go
        lda ahbn
        cmp ahsb
        bne @go
        sep #$20
        .a8
        rts
        .a16
@go:    sep #$20                ; (the beam is at the AH or about to reach it: next frame, at most twice in a row)
        .a8
        lda f:VCOUNT
        cmp #PN_AHVC1
        bcs @ok
        cmp #PN_AHVC0
        bcc @ok
        lda ahdef
        cmp #2
        bcs @ok
        inc ahdef
        rts
@ok:    stz ahdef
        rep #$20
        .a16
        lda ahbn
        asl a
        tax
        lda pn_ahbase,x
        sta ahsrc
        lda ahpn
        asl a
        tax
        lda pn_ahoff,x
        clc
        adc ahsrc
        sta ahsrc               ; the source of window row 0, column 0 of the image
        ldy #0
        sty ahri                ; the row table's index
        stz ahr
@row:   ldx ahri
        sep #$20
        .a8
        lda pn_ahrow,x          ; the destination row's MEMAC bank
        sta f:VB_MBANK
        rep #$20
        .a16
        lda pn_ahrow+1,x
        sta ahdst               ; ... its window address
        lda pn_ahrow+3,x        ; low: the source column offset, high: the width
        xba
        and #$00FF
        dec a
        pha                     ; (count - 1)
        lda pn_ahrow+3,x
        and #$00FF
        clc
        adc ahsrc
        tax                     ; X = the source
        ldy ahdst               ; Y = the destination (the window)
        pla                     ; A = count - 1
        phb
        .byte $54, $00, PN_AHSB ; mvn: dest bank 0 (the window), source bank
        plb
        lda ahsrc
        clc
        adc #43                 ; the next image row
        sta ahsrc
        lda ahri
        clc
        adc #5
        sta ahri
        inc ahr
        lda ahr
        cmp #PN_AHROWS
        bne @row
        lda ahbn
        sta ahsb
        lda ahpn
        sta ahsp
        sep #$20
        .a8
        rts

; pdash ($07C00D), from hires.s hr_appr every approach frame (after poff): the approach's other VRAM work, a step a
; call: the approach lists' 84-byte tails (tlst: after a flight; pfirst: after the tube / at boot, whose images
; overwrite them) and TB_BUF's stale mark, then (once) the HUD ladders' sprites, then the window copy lists
; (sbstep). The dashboard (DB_IMG) is no longer here: it is permanent, uploaded at boot and again after each
; flight by poff (step 0b); pdash only writes its palette 2 once the upload is done (dpnd). CPU only (MVN
; through the MEMAC A window), the blitter may be busy. pdrst ($07C010), from hr_tube (every VBI of the bay, doors
; and tube): what the tube / doors overwrite is marked again: the window copy lists (VRAM $7A406.., the tube image's
; region), the approach tails and the palette 2 colours. (The doors no longer overwrite DB_IMG.)
        .a16
        .i16
pdash:  php
        phb
        phk
        plb
        sep #$20
        .a8
        rep #$10
        .i16
        lda tlst                ; every approach after a flight (with or without a tube between: the booster): the
        beq @nt                 ; boot-only tails of the approach lists, before any approach list runs
        lda f:MCTLSH
        pha
        lda #$78                ; MEMAC A on
        sta f:MCTLSH
        sta f:VB_MCTL
        jsr uptl
        stz tlst
        pla
        sta f:MCTLSH
        sta f:VB_MCTL
@nt:    bra @np                 ; step 0c-c: no dpal here any more: the approach shows the dashboard with black window triangles (palette 2
        .res 17, $EA            ; entries 1..90 from poff / dpbay, entry PN_DTER black); the terrain colour comes with the flight's first frame
                                ; (pck: dpnd stays set, palok = 0, colours -> dpal). Padding: panel.s code before the end must not move
                                ; (the cart boot hung with poff at $07D599..$07D59F, step 0c-b; step 0c-d: 20 -> 17 pad bytes make room for
                                ; ptbup's `jsr tbph`, poff stays at $07D55A)
@np:    lda pfirst              ; the HUD ladders' sprites, then the window copy lists
        bne @go
        lda lon
        and sbon
        bne @x
@go:
        lda f:MCTLSH
        pha
        lda #$78                ; MEMAC A on
        sta f:MCTLSH
        sta f:VB_MCTL
        lda pfirst
        beq @nf
        jsr uptl                ; (the first call of an approach after the tube / at boot: the tails put back)
        jsr tbmark              ; (the approach's scratch is about to overwrite TB_BUF)
        stz pfirst
        bra @e
@nf:    lda lon
        bne @s
        jsr ladstep
        bra @e
@s:     jsr sbstep
@e:     pla
        sta f:MCTLSH
        sta f:VB_MCTL
@x:     plb
        plp
        rtl
pdrst:  php
        phb
        phk
        plb
        sep #$20
        .a8
        lda #0                  ; (the lock: a count in bank 1; every VBI of the phases, never in the middle of the flight's)
        sta f:SBLK
        stz sbon                ; the window copy lists (VRAM $7A406..: the tube / doors overwrite them)
        stz sbk
        stz sbpend
        stz sbwarm
        stz palok               ; ... and the palette 2 colours (the shades, the marker, the dashboard's)
        lda #1
        sta pfirst              ; the approach's tails and TB_BUF's mark are due again (pdash)
        sta dpnd
        plb
        plp
        rtl

; plad ($07C016), from hires.s hr_fend after the saucer's call, with the frame's list in the MEMAC window: the
; two HUD ladders' BCBs (the tail's slots 5 and 6, genhr.py lad_*): their sources become the sprites of the lit
; counts the game's console shows (its lamp cells: bit 7 clear = lit): SPD = the thrust column, GND = the
; altitude column. In: A16 = the list's 4K bank, X16 = the saucer's BCB's offset in the window.
        .a16
        .i16
plad:   php
        phb
        phk
        plb
        rep #$30
        stx lax
        sep #$20
        .a8
        sta f:VB_MBANK
        lda f:$00003E           ; systems off ($3E <> 0): no HUD but the score / DCR tally: plsc (end of the file) moves their BCBs up to slots 5..8
        beq @on                 ; and ends the chain there, so the ladders, the tape and the bars never run (the landscape is redrawn
        jmp plsc                ; every frame; the buffers lose the HUD as the frames come). The 6 bytes below keep the size of the old
        .byte $EA, $EA, $EA, $EA, $EA, $EA     ; code (lda #1 / sta long,x / plb / plp / rtl): poff must stay at $07D55A
@on:    ldy #16                 ; thrust (the second column of cells)
        jsr lcount
        ldy #0
        jsr lsrc                ; Y = the sprite's address word: ladder 0, level A
        ldx lax
        rep #$20
        .a16
        tya
        sta f:WIN + PN_LADOFS,x
        sep #$20
        .a8
        ldy #0                  ; dangerous altitude (the first column)
        jsr lcount
        clc
        adc #9                  ; ladder 1
        jsr lsrc
        ldx lax
        rep #$20
        .a16
        tya
        sta f:WIN + PN_LADOFS + 21,x
        plb
        plp
        rtl
        .a8
        .i16
; Y -> the lit cells of a console column: pn_ladc0 from Y (word offset); A = their number
lcount: stz lcn
        lda #8
        sta lck
@l:     ldx pn_ladc0,y
        lda f:0,x
        bmi @d
        inc lcn
@d:     iny
        iny
        dec lck
        bne @l
        lda lcn
        rts
; A = sprite index -> Y = its address word (pn_ladlo)
lsrc:   rep #$20
        .a16
        and #$00FF
        asl a
        tax
        lda pn_ladlo,x
        tay
        sep #$20
        .a8
        rts

; the HUD ladders' sprites (build/ladder.img, PN_LADSB:0, 18 x PN_LADLEN bytes) into buffer 3's padding (pn_ladlo),
; a row at a time by MVN through the window, LADSTEP sprites a call (lsn: progress, lon: complete; once: the
; padding keeps them through the phases). From pdash (the approach, main code) or pck (a state that starts in
; flight), never from poff: that is the bay's VBI. A8, X16 in and out; MEMAC on.
LADSTEP = 2
ladstep:
        rep #$30
        .a16
        .i16
        lda #LADSTEP
        sta lcl
@s:     lda lsn
        asl a
        tax
        lda pn_ladlo,x
        sta ldd
        lda #PN_LADLEN / PN_LADW
        sta lrow
@r:     lda ldd                 ; the 4K bank of the row: bank 4 ($40) + bits 12-15
        xba
        lsr a
        lsr a
        lsr a
        lsr a
        and #$000F
        ora #$00C0
        sep #$20
        .a8
        sta f:VB_MBANK
        rep #$20
        .a16
        lda ldd
        and #$0FFF
        ora #$7000
        tay
        ldx lsx                 ; (the source runs on across the sprites: lsx kept between the calls)
        lda #PN_LADW - 1        ; a row of PN_LADW bytes (never 0 a move)
        phb
        .byte $54, $00, PN_LADSB    ; mvn: dest bank 0 (the window), source bank
        plb
        stx lsx
        lda ldd
        clc
        adc #512
        sta ldd
        dec lrow
        beq @e
        brl @r
@e:     inc lsn
        lda lsn
        cmp #PN_LADN
        bne @n
        sep #$20
        .a8
        lda #1
        sta lon
        rts
        .a16
@n:     dec lcl
        beq @x
        brl @s
@x:     sep #$20
        .a8
        rts

; pvbi ($07C013), from hook0.s's VBI while its chain is the flight's: a frame watchdog. pck clears nofr; every
; VBI counts it up to 3. With no flight frame for 3 VBIs (the game's landed / rescue loops: systems off, the pilot's
; walk, the airlock, the wait for systems on, ...) the HUD message and score (hud, at most 2 characters a VBI:
; hbud) and the dashboard readouts (hdash) are drawn here, as pck would. Only while the MEMAC window is off
; (MCTLSH = 0: no code of ours is using it; every user sets MCTLSH: hires.s memon / the frame tails, objs.s mopen,
; pilot.s pdraw and its stars, tbd.s, panel.s), and the bank register is put back. A8, X16.
        .a16
        .i16
pvbi:   php
        phb
        phk
        plb
        sep #$20
        .a8
        rep #$10
        .i16
        jsr pvfl                ; the window copy at the flip (the game's flip: hook0 @flip, right after this call)
        lda nofr
        cmp #3
        bcs @go
        inc nofr
        bra @x
@go:    lda dbon
        beq @x
        lda f:MCTLSH            ; the window must be off (nothing of ours is drawing)
        bne @x
        lda f:VB_MBANK          ; (readable)
        pha
        lda #$78                ; MEMAC A on
        sta f:MCTLSH
        sta f:VB_MCTL
        lda #2                  ; the message and the score: two characters a VBI at most
        sta hbud
        jsr hud
        jsr hdashf
        jsr pvx                 ; (was jsr dapex, the same size: pvx calls it, then the A / E tapes and the score's copy; pvx is
        lda #0                  ; in bank 7 $BC00 (segment PANELX): bank 7 ends 43 bytes after plsc, nothing here moves)
        sta f:MCTLSH
        sta f:VB_MCTL
        pla
        sta f:VB_MBANK
@x:     plb
        plp
        rtl

;--- the tube image (TB_BUF, VRAM $70000..) is overwritten by the approach's scratch and the flight's side storage; its home is
; linear RAM (build/tbimg.bin at PN_TBSB:0, PN_TBN lines of PN_TBW bytes). tbmark: it is stale. ptbup (JSL from hires.s hr_tube,
; i.e. every VBI of the bay doors and the tube): while stale, 4 lines a call (about 9k cycles) by MVN through the MEMAC window,
; only with the window free (MCTLSH = 0) and the blitter idle (the flight's last list). 24 calls in all; the bay shows the
; doors for far longer (docking: ~136 VBIs before the tube) before TB_BUF is shown.
ptbmk:  php                     ; (JSL entry: A/X sizes as the caller's)
        phb
        phk
        plb
        sep #$20
        .a8
        jsr tbmark
        plb
        plp
        rtl
        .a8
tbmark: lda #1
        sta tbst
        rep #$20
        .a16
        stz tbl
        stz tbsrc
        sep #$20
        .a8
        rts
        .a16
        .i16
ptbup:  php
        phb
        phk
        plb
        sep #$20
        .a8
        rep #$10
        .i16
        lda tbst
        beq @x
        lda f:MCTLSH
        bne @x
        lda f:VB_BLIT
        bne @x
        lda f:VB_MBANK
        pha
        lda #$78                ; MEMAC A on
        sta f:MCTLSH
        sta f:VB_MCTL
        lda #3                  ; (step 4a: 3 lines a VBI of PN_TBW bytes: the VBI's MEMAC work stays below the old tube image's 4 x 336; the
        sta tbcnt               ; game's wait for VCOUNT $30 starves when the VBI runs too long)
@l:     rep #$20
        .a16
        lda tbl
        lsr a                   ; the line's 4K bank: 8 lines of STEP 512
        lsr a
        lsr a
        ora #(PN_TBBK & $FF)
        sep #$20
        .a8
        sta f:VB_MBANK
        rep #$20
        .a16
        lda tbl
        and #7
        asl a
        xba                     ; (line & 7) * 512
        ora #$7000
        tay
        ldx tbsrc
        lda #PN_TBW - 1         ; (step 4a: W + the triangles' box width: the picture and the pad's boxes; the file's lines are that wide)
        phb
        .byte $54, $00, PN_TBSB     ; mvn: dest bank 0 (the window), source bank
        plb
        stx tbsrc
        inc tbl
        lda tbl
        cmp #PN_TBN
        sep #$20
        .a8
        bcc @n
        stz tbst                ; all there
        bra @e
@n:     dec tbcnt
        bne @l
@e:     lda #0
        sta f:MCTLSH
        sta f:VB_MCTL
        pla
        sta f:VB_MBANK
        jsr tbph                ; (step 0c-d: the last line is in: the pillars' stamp)
@x:     plb
        plp
        rtl

;--- step B1: the window triangles' copy -------------------------------------------------------------------
; sbflip (the VBI, from pvbi; A8 X16): at the game's flip (hook0 @flip: $4A and $42 set) the buffer the flip
; shows is prv[hdraw] = (hdraw + 3) & 3: its copy list starts if no main-code start sequence is running (sblk)
; and the blitter is idle, else the copy is left pending for hires.s (jobs / chunkend). Only with the lists and
; the dashboard in VRAM, and from the 8th flip of a flight on (SB[b] holds its band fill from then on).
sbflip: lda dcam
        bne @x
        lda sbon
        beq @x
        lda dbon
        beq @x
        lda f:$00004A
        beq @x
        lda f:$000042
        beq @x
        lda sbwarm
        cmp #8
        bcs @w
        inc sbwarm
        rts
@w:     lda f:$0005FF           ; hdraw
        clc
        adc #3
        and #3
        sta sbbuf
        lda f:SBLK
        bne @d
        lda f:VB_BLIT
        bne @d
        lda sbbuf
        jsr sbstart
        stz sbpend
        ldx sbvbi
        inx
        stx sbvbi
        rts
@d:     ldx sbdef
        inx
        stx sbdef
        lda sbbuf
        inc a
        sta sbpend
@x:     rts

; start the copy list of buffer A (0..3): the blitter is idle and not in use. A8; X, Y lost
sbstart:
        and #3
        sta sbbuf               ; (high byte 0)
        asl a
        clc
        adc sbbuf
        sta sbx
        ldx sbx                 ; (high byte 0) 3 * buffer
        lda pn_sbadr,x
        sta f:VB_BLADR
        lda pn_sbadr+1,x
        sta f:VB_BLADR+1
        lda pn_sbadr+2,x
        sta f:VB_BLADR+2
        lda #1
        BSTART 25
        rts
sbx:    .word 0

; sbjob / sbfend (JSL from hires.s with the lock held and the blitter idle; A8 or A16, X16: kept, C: sbjob started one)
        .a8
        .i16
sbjob:  php
        phb
        phk
        plb
        rep #$10
        sep #$20
        phx
        phy
        lda dcam                ; (the door camera is up in the window's rectangle)
        bne @no
        lda sbpend
        beq @no
        lda f:VCOUNT            ; not while the beam is in the triangle lines or just above them (the copy
        cmp #PN_SBVC0 - PN_SBGUARD  ; runs at about twice the beam's speed)
        bcc @go
        cmp #PN_SBVC1
        bcc @no
@go:    lda sbpend
        dec a
        stz sbpend
        jsr sbstart
        ldx sbjb
        inx
        stx sbjb
        ply
        plx
        plb
        plp
        sec
        rtl
@no:    ply
        plx
        plb
        plp
        clc
        rtl
sbfend: php
        phb
        phk
        plb
        rep #$10
        sep #$20
        phx
        phy
        lda dcam
        bne @x
        lda sbpend
        beq @x
:       lda f:VB_BLIT           ; (idle already: hires.s waited)
        bne :-
        lda f:VCOUNT
        cmp #PN_SBVC0
        bcc @s
        cmp #PN_SBVC1
        bcs @s
        ldx sbtri               ; (a tear risk: the beam is in the triangle lines)
        inx
        stx sbtri
@s:     lda sbpend
        dec a
        stz sbpend
        jsr sbstart
        ldx sbfe
        inx
        stx sbfe
@x:     ply
        plx
        plb
        plp
        rtl

; sbstep: build the next copy list (pn_sbt with the sources of its buffer, BCB by BCB into the VRAM address
; pn_sbadr: the 4K bank per BCB); sbon after the fourth. One list a call. MEMAC A on. A8, X16 in and out.
        .a8
        .i16
sbstep: lda sbk
        bne :+
        jsr tbmark              ; (the lists below, and the flight's side storage, overwrite TB_BUF)
:       rep #$30
        .a16
        lda sbk
        and #$00FF
        sta sbtmp
        asl a
        clc
        adc sbtmp
        tax                     ; 3 * list
        lda pn_sbadr,x
        sta sbad                ; the list's VRAM address (low word)
        lda #0
        sta sbd
        ldx sbtmp
        beq @a
@m:     lda sbd                 ; the source offset: list * PN_SBSIZE
        clc
        adc #PN_SBSIZE
        sta sbd
        dex
        bne @m
@a:     ldy #0                  ; the template's index
        lda #PN_SBN
        sta sbtmp
@c:     lda sbad                ; the BCB's 4K bank: ($70 + bits 12-15) | $80
        xba
        lsr a
        lsr a
        lsr a
        lsr a
        and #$000F
        ora #$00F0
        sep #$20
        .a8
        sta f:VB_MBANK
        rep #$20
        .a16
        lda sbad
        and #$0FFF
        ora #$7000
        tax                     ; the window address
        lda pn_sbt,y            ; source low word + the buffer's offset
        clc
        adc sbd
        sta f:0,x
        sep #$20
        .a8
        lda pn_sbt+2,y
        sta f:2,x
        inx
        inx
        inx
        iny
        iny
        iny
        lda #18
        sta sbcnt
@b:     lda pn_sbt,y
        sta f:0,x
        inx
        iny
        dec sbcnt
        bne @b
        rep #$20
        .a16
        lda sbad
        clc
        adc #21
        sta sbad
        dec sbtmp
        bne @c
        sep #$20
        .a8
        inc sbk
        lda sbk
        cmp #4
        bcc @r
        lda #1
        sta sbon
@r:     rts
sbcnt:  .byte 0
sbtmp:  .word 0

; one 4K bank of the dashboard: bank dbk (source offset dbk * $1000, VRAM bank
; PN_DBBK + dbk). The count is never 0 (dbon stops the caller). MEMAC A on.
; A8, X16 in and out.
        .a8
        .i16
dbstep: lda #PN_DBBK
        clc
        adc dbk
        sta f:VB_MBANK
        rep #$20
        .a16
        lda dbk
        asl a
        asl a
        asl a
        asl a
        xba                     ; dbk * $1000
        sta dboff
        lda #PN_DBLEN
        sec
        sbc dboff               ; bytes left (> 0)
        cmp #$1001
        bcc :+
        lda #$1000              ; (4K a bank)
:       dec a                   ; (MVN moves A + 1)
        ldx dboff               ; source: bank PN_DBSB, offset dboff
        ldy #WIN & $FFFF        ; dest: the window's start
        phb
        .byte $54, $00, PN_DBSB     ; mvn: dest bank 0 (the window), source bank
        plb
        inc dbk
        lda dbk
        asl a
        asl a
        asl a
        asl a
        xba
        cmp #PN_DBLEN
        sep #$20
        .a8
        bcc :+                  ; (the flags survive sep)
        lda #1
        sta dbon
        jsr rdsh
        lda #1                  ; the palette goes with it, but later: the approach's dpal / the flight's pck write the whole
        sta dpnd                ; palette 2 (the mirror entries 129..174 too); the phases' part is dpbay (poff: dpph)
        sta dpph
:       rts

;step 0c-a, in the phases (VBI: hr_tube / hr_door / hr_appr call poff) the dashboard's palette 2 entries (pn_p4's first PN_DASHN)
; without the VCOUNT waits of wtab (the VBI is already past the picture), and the window triangles' fill: entry PN_DTER black
; (the approach's dpal puts the terrain colour back, pdrst sets dpnd every phase VBI). A8, X16; palette 0 selected after.
dpbay:  lda #2
        sta f:PV_PSEL
        ldx #0
@e:     lda pn_p4,x
        sta f:PV_CSEL
        lda pn_p4+1,x
        sta f:PV_CR
        lda pn_p4+2,x
        sta f:PV_CG
        lda pn_p4+3,x
        jsl PV_CB
        inx
        inx
        inx
        inx
        cpx #PN_DASHN * 4
        bne @e
        lda #PN_DTER
        sta f:PV_CSEL
        lda #0
        sta f:PV_CR
        sta f:PV_CG
        jsl PV_CB
        sta f:PV_PSEL
        rts

; the bay, the tube, the approach: the VRAM blocks uploaded (once: the
; compass's data must be there when the first flight XDL shows it), the
; A / E rows forgotten (once per flight; they redraw in the next dashboard)
        .a16
        .i16
poff:   php
        phb
        phk
        plb
        sep #$20
        .a8
        rep #$10
        .i16
        lda f:MCTLSH
        sta pwin                ; (the window in use by the interrupted code: no bank step below)
        pha
        lda #$78                ; MEMAC A on
        sta f:MCTLSH
        sta f:VB_MCTL
        lda upl
        bne :+
        jsr upload              ; (CPU only: the blitter may be busy here)
        lda #1
        sta upl
:       lda pwin                ; step 0b: the HUD band, then the dashboard, a 4K bank a call (boot: the bay's closed
        bne @ns                 ; doors run for 100+ VBIs; after a flight: the tube / doors / approach before the next one)
        lda f:VB_MBANK          ; (readable; dr_run's cached bank must not be disturbed)
        pha
        lda ddirty              ; a flight drew into DB_IMG (landscape, instruments, door camera): upload it again
        beq :+
        stz ddirty
        rep #$20
        .a16
        stz dbk
        sep #$20
        .a8
        stz dbon
        lda #1                  ; (docking step 1: not black while it is uploaded again: the flight's dashboard in VRAM is a whole
        sta dpbk                ; picture, replaced bank by bank by the pristine one. Only the flight's colours go: dpblack, then the
        jsr dpblack             ; phases' dashboard entries and the black window entry at once (dpbay2, not during a fade; the black
        jsr dpbay2              ; screen at boot is the launcher's, dpbk = 0 there))
:       lda hdon
        bne :+
        jsr hdstep
        bra @sd
:       lda dbon
        bne @sd
        jsr dbstep
@sd:    pla
        sta f:VB_MBANK
@ns:    lda dbon                ; step 0c-b: the dashboard's colours stay black while its banks are uploaded (boot, after a flight)
        bne @dbd
        lda dpbk
        bne @np2
        lda #1
        sta dpbk
        jsr dpblack
        bra @np2
@dbd:   lda dpph                ; step 0c-a: the dashboard is in VRAM (the bay / doors / tube phases show it): palette 2
        beq @np2                ; entries 1..90 and the window fill (the tube's colours are 91..186 now)
        lda dbon
        beq @np2
        stz dpph
        jsr dpbay2              ; (boot fade-in: not while the screen is black / fading in)
@np2:   lda aeon                ; (the A / E channels are in the dashboard now, which the
        beq @r                  ; doors overwrite: nothing to write here, only forget the rows)
        lda #0
        sta aeon
        ldx #0
        lda #$FF
:       sta sh,x
        inx
        cpx #2 * PN_AEG
        bne :-
@r:     pla
        sta f:MCTLSH
        sta f:VB_MCTL
        plb
        plp
        rtl

; ------------------------------------------------------------ clearance bars
; In: A16/X16, X = the saucer BCB's offset in the window (the list's bank
; in it): the left bar's empty part is 84 after it, the right one's 105.
        .a16
        .i16
pbars:  php
        phb
        phk
        plb
        rep #$30
        phx
        txa
        clc
        adc #84
        tax
        lda f:G_BARL            ; left: from x0, 2 * L wide
        jsr blen
        bne :+
        jsr bnone
        bra @r
:       dec a
        sta f:WIN+12,x          ; width - 1
@r:     txa
        clc
        adc #21
        tax
        lda f:G_BARR            ; right: up to x1, 2 * R wide
        jsr blen
        bne :+
        jsr bnone
        bra @x
:       sta tmpw
        lda f:WIN+6,x
        sec
        sbc tmpw
        sta f:WIN+6,x
        lda tmpw
        dec a
        sta f:WIN+12,x
@x:     plx
        plb
        plp
        rtl
blen:   and #$00FF              ; the cut in overlay pixels (2 per game pixel)
        cmp #BARH + 1
        bcc :+
        lda #BARH
:       asl a                   ; (Z: none)
        rts
bnone:  lda #PN_ZERO            ; none: one transparent pixel
        sta f:WIN,x
        lda #0
        sta f:WIN+12,x
        rts

; ------------------------------------------------------------ data
pwin:   .byte 0                 ; poff: MEMAC A's control as found (non-zero: the window is in use)
sizw:   .word 8, 4, 4           ; overlay pixels per bit for the classes 0-2
upl:    .byte 0                 ; the blocks are in VRAM
hdoff:  .word 0                 ; hudcp: source offset, VRAM bank
hdbk:   .byte 0
hdon:   .byte 0                 ; the HUD band is in VRAM
dbk:    .word 0                 ; the dashboard: banks uploaded so far
dboff:  .word 0
dbon:   .byte 0                 ; ... complete
ddirty: .byte 0                 ; a flight has drawn into DB_IMG: poff uploads it again (step 0b)
dpnd:   .byte 0                 ; the dashboard's palette 2 colours are to be written (pdash, in the approach)
dpbk:   .byte 0                 ; step 0c-b: palette 2's dashboard entries were made black for the upload in progress (dpblack)
dpph:   .byte 0                 ; step 0c-a: palette 2's dashboard entries 1..90 (not the mirror) are to be written for the phases (poff, dpbay)
pfirst: .byte 1                 ; the approach's first pdash call is due: the tails and TB_BUF's mark (boot, after the tube)
ini:    .byte 0                 ; the screen's pristine copy taken
lastc:  .word 0                 ; the last COLPM3, COLPM0, COLPM1 (words:
lastc0: .word 0                 ; the high bytes stay 0)
lastc1: .word 0
cw:     .word 0                 ; a colour (high byte 0) for X
col:    .byte 0
tmp2:   .byte 0
aeon:   .byte 0                 ; the A / E tapes drawn
aet:    .word 0                 ; ae: the tape row
ahdef:  .byte 0                 ; ahdraw: deferrals in a row (the beam was at the AH)
ahsb:   .word $FFFF             ; ahdraw: the bank / pitch drawn ($FFFF: none)
ahsp:   .word $FFFF
ahbn:   .word 0                 ; ... the bank / pitch wanted (clamped)
ahpn:   .word 0
ahsrc:  .word 0
ahdst:  .word 0
ahri:   .word 0
ahr:    .word 0
pat:    .byte 0
pp0:    .byte 0                 ; (ae: the row above)
pm3:    .byte 0
pp1:    .byte 0
sh:     .res 112, $FF           ; the pattern shown per row (A, E; $FF: none)
mshad:  .res 20, 0              ; hud: the status line's codes shown (0: blank)
mshn:   .byte 0                 ; hmsg: the length of the message drawn (the layout), 0: the strip is blank
mn:     .byte 0                 ; ... the current one
bshl:   .byte $FF               ; ... the bars' values shown
bshr:   .byte $FF
ci:     .word 0                 ; hud scratch
cofs:   .word 0
fofs:   .word 0
sxw:    .word 0
hoff:   .word 0
gr:     .word 0
be:     .word 0
bl:     .word 0
hbk:    .byte 0
gw:     .byte 0
sy:     .byte 0
syc:    .byte 0
fgc:    .byte 0
gb:     .byte 0
gbt:    .byte 0
gcnt:   .byte 0
bside:  .byte 0
gbuf:   .res 7
wpal:   .byte 0
nofr:   .byte 0                 ; VBIs without a flight frame (pck clears it, pvbi counts it, up to 3)
lax:    .word 0                 ; plad / ladup scratch
lsx:    .word 0
lsn:    .word 0
lcl:    .word 0
lon:    .byte 0                 ; the ladders' sprites are in VRAM
ldd:    .word 0
lrow:   .word 0
lcn:    .byte 0
lck:    .byte 0
hbud:   .byte 0                 ; hud: characters it may still redraw
am:     .byte 0                 ; hscell: the amber / shadow bits of a line
sm:     .byte 0
cbl:    .byte 0                 ; compass: the game blanks it
cstx:   .byte 0                 ; ... the BCBs' source step x / y
cstp:   .word 0
hsc:    .byte 0                 ; hchar draws a score cell (1) / a message cell (0)
hbs:    .byte 0                 ; the window's bank base of the image drawn (HUD_IMG / DB_IMG)
bgc:    .byte 0
bgc2:   .byte 0                 ; hcell: the background from glyph row bg2r on (7: never)
bgr:    .byte 0                 ; ... the current row's
bg2r:   .byte 7
dv:     .byte 0
hf:     .byte 0
lc:     .byte 0
lg:     .byte 0
dshad:  .res 12, $FF            ; the live dashboard readouts shown (5 digits, 4 lamps, the LR apex glow, the throttle's min($6F, 8), the button mask)
trow:   .res 17                 ; dthr: the throttle row being drawn (PN_THRW)
thm:    .byte 0                 ; dthr: min($6F, 8) now
thn:    .byte 0                 ; thrust now / before / the range
tho:    .byte 0
thl:    .byte 0
thh:    .byte 0
thy:    .byte 0                 ; the row (local) / rows left / d = y - gy / 4 t / k
thrc:   .byte 0
thd:    .byte 0
thn4:   .byte 0
thk:    .byte 0
bm:     .byte 0                 ; dbtn: the button mask / its copy shifted / the button counter
bmk:    .byte 0
bi:     .byte 0
tsrc:   .word 0                 ; dthr / dbtn: the source offset in bank PN_DBSB
btsrc:  .word 0
btdst:  .word 0
wend:   .word 0
tmp:    .byte 0
cnt:    .byte 0
tmpw:   .word 0
li:     .word 0
lofs:   .word 0
x0:     .word 0
w2:     .word 0
yy:     .word 0
ra:     .word 0
va:     .word 0
px:     .word 0
xx:     .word 0
k:      .word 0
prev:   .byte 0
cur:    .byte 0
mask:   .byte 0
colr:   .byte 0
bnew:   .word 0                 ; the LR blip's destination (DB_IMG + ...)
        .include "build/panel.inc"
        .assert 2 * PN_AEG = 112, error, "sh's size"
        .assert PN_THRW = 17, error, "trow"

; --- step 0c-b routines (kept at the end of the file: inserting code before poff moved it to bank 7 addresses where the cart
; boots failed (bisected 2026-11-14: poff at $07D599..$07D59F hung the boot, $07D557..$07D593 and $07D5A7 did not; cause not found)
; step 0c-b: palette 2 entries PN_PHN pn_php (the flight's pillars, 118..134), for the tube image's and the doors' opening segment's
; pillars; hr_tube calls it every VBI (JSL, any A / X size, DBR as found). Palette 0 selected after.
        .a16
        .i16
pphp:   php
        phb
        phk
        plb
        sep #$20
        .a8
        rep #$10
        .i16
        lda #2                  ; palette 2, then 3 (step 0c-c: the stars' / the approach's picture is palette 3)
@p:     sta f:VB_PSEL
        pha
        ldx #0
@e:     lda pn_php,x
        sta f:VB_CSEL
        lda pn_php+1,x
        sta f:VB_CR
        lda pn_php+2,x
        sta f:VB_CG
        lda pn_php+3,x
        sta f:VB_CB
        inx
        inx
        inx
        inx
        cpx #PN_PHN * 4
        bne @e
        pla
        inc a
        cmp #4
        bne @p
        lda #0
        sta f:VB_PSEL
        plb
        plp
        rtl

; palette 2 entries 1..255 black (step 0c-b, boot / a re-upload in progress: the dashboard's banks are not all in VRAM yet and would
; show half-new, through whatever colours palette 2 holds; the tube / the phases write theirs after poff in the same VBI, dpbay once the
; dashboard is complete). A8, X16; palette 0 selected after.
        .a8
        .i16
dpblack:
        lda #2
        sta f:PV_PSEL
        ldx #1
@e:     txa
        sta f:PV_CSEL
        lda #0
        sta f:PV_CR
        sta f:PV_CG
        jsl PV_CB
        inx
        cpx #256
        bne @e
        lda #0
        sta f:PV_PSEL
        rts

; step 0c-d: the tube picture's pillars. The tube image in linear RAM (build/tbimg.bin) carries none; ptbup calls this at its end: when
; the last line is in TB_BUF (tbst just cleared) the pair at HR_TBPH (genhr.py tbd_bcbs: ph_pillars from the flight's FP_IMG, the one
; pillar picture, the cockpit asset uploaded at boot) is started. The blitter was idle at ptbup's entry and nothing started since. A8, X16.
        .a8
        .i16
tbph:   lda tbst
        bne @x                  ; (the upload goes on)
        lda #<HR_TBPH
        sta f:VB_BLADR
        lda #>HR_TBPH
        sta f:VB_BLADR+1
        lda #^HR_TBPH
        sta f:VB_BLADR+2
        lda #1
        BSTART 26
@x:     rts

; step 0d: the dashboard's live readouts in the phases (bay, doors, tube, stars, approach, docking, level change). hook0.s calls
; pvbi from the launch VBI too (outside the flight chain); pvbi's first call (jsr pvfl, was jsr sbflip, the same size: nothing above
; moves) sends the phases here. The flight's behaviour is unchanged.
; The range ($0642, rngv for hdash) is a flight value: 0 in the phases (blank digit, BEAC dark). The throttle, the L / S / A buttons,
; the lamps, the ENEMY / PILOT digits and the message show the game's cells as they are.
        .a8
        .i16
pvfl:   lda f:$000483           ; hook0.s chain: the game's current VBI routine (FLIGHT = $4FE1)
        cmp #<$4FE1
        bne @ph
        lda f:$000484
        cmp #>$4FE1
        bne @ph
        jmp sbflip              ; flight: as before (sbflip's rts returns into pvbi)
@ph:    pla                     ; the phases: drop the return into pvbi, finish here (php / phb of pvbi are on the stack)
        pla
        lda dbon                ; the dashboard in VRAM (not while it is uploaded: boot, after a flight)
        beq @x
        lda f:MCTLSH            ; the window must be off (dr_copy, ptbup, tbd, the door BCB upload ... set it)
        bne @x
        lda f:VB_MBANK
        pha
        lda #$78                ; MEMAC A on
        sta f:MCTLSH
        sta f:VB_MCTL
        lda #2                  ; the message: two characters a VBI
        sta hbud
        jsr hmsg
        jsr pscore              ; (step 1: the score cells too: the approach stamps them onto its picture)
        stz rngv
        jsr hdash               ; (the flight's frame / dapex are not drawn here)
        lda #0
        sta f:MCTLSH
        sta f:VB_MCTL
        pla
        sta f:VB_MBANK
@x:     plb
        plp
        rtl

; the flight's call: the range from the game's cell, then hdash
        .a8
        .i16
hdashf: lda f:$000642
        sta rngv
        jmp hdash
rngv:   .byte 0                 ; the LR range hdash shows (the game's $0642 in flight, 0 in the phases)

; ------------------------------------------------------------ step 0d: the marquee in the notification strip
; The game's boot credit "(c)1985 LUCASFILM LTD." (codes $20 $11 $19 $18 $15 $00 L U C A S F I L M $00 L T D $0E: 20 characters, copied
; to G_STAT from $5AAC) fills the whole status line, the score part (chars 14..19) too. Rule: the text is a marquee when one of the
; chars 14..19 is neither blank nor a digit ($10..$19); a score is only digits (and blanks). Then the whole line (chars 0..n-1, n = last
; non-blank + 1) scrolls right to left through the 14 cells, one character every 8 VBIs, after it has left on the left the strip stays blank for 100 VBIs (RTCLOK $14, so flight and phases pause alike), then it enters from the right again (mqoff = -13). The first pass starts with the first 14 characters. (RTCLOK also times the steps.) Cells
; are drawn when their code changed (mshad) within the hbud budget, as hchar; the rest follows in the next calls. Leaving the marquee
; (the game replaces the text) sets mshn = $FF: hmsg's normal path clears the field and draws the new message at once.
        .a8
        .i16
hmsq:   jsl DCR_HUD             ; (2026-11-20) the DCR tally's image, when its state changed and the VBI found the window busy (dcr.s)
        stz hsc
        ldx #14
@l:     lda f:G_STAT,x
        and #$3F
        beq @ok
        cmp #$10
        bcc @yes
        cmp #$1A
        bcs @yes
@ok:    inx
        cpx #20
        bne @l
        lda mqon                ; a normal text: the marquee was running?
        beq @n
        stz mqon
        lda #$FF                ; (never equal to a length: the field is cleared)
        sta mshn
@n:     jmp hmsg + 3
@yes:   lda mqon
        bne @r
        lda #1                  ; start: clear the field, the cells are blank
        sta mqon
        lda #$FF
        sta mshn
        stz mqoff
        stz mqph
        lda f:$000014           ; RTCLOK: a VBI each, in the phases and in flight
        sta mqlast
        lda #PN_DBBK
        sta hbs
        rep #$20
        .a16
        lda #PN_MSGOFF
        sta hoff
        sep #$20
        .a8
        lda #PN_MSGH
        sta syc
@c:     jsr hsel
        lda #PN_NBG
        ldy #PN_MSGW
        jsr hwrun
        jsr hnext
        dec syc
        bne @c
        ldx #0
        txa
:       sta mshad,x
        inx
        cpx #PN_MSGN
        bne :-
        jsr mqlat               ; this pass's text: latched
@r:     lda mqph
        beq @sc
        lda f:$000014           ; the pause: 100 VBIs (2 s) blank, then the text enters from the right
        sec
        sbc mqlast
        cmp #100
        bcc @o
        lda #$F3                ; -13: cell 13 shows the first character
        sta mqoff
        stz mqph
        jsr mqlat               ; the next pass: the text the game holds now
        bra @tk
@sc:    lda f:$000014           ; one character every 8 VBIs
        sec
        sbc mqlast
        cmp #8
        bcc @o
        inc mqoff
        lda mqoff
        bmi @tk
        cmp mqn
        bcc @tk
        lda #1                  ; scrolled out: blank, the pause starts
        sta mqph
@tk:    lda f:$000014
        sta mqlast
        lda #PN_MSGN            ; a step draws all its cells at once (a sweep of 2 a VBI shows doubled letters)
        sta hbud
@o:     lda #PN_DBBK
        sta hbs
        lda #PN_NBG
        sta bgc
        lda #PN_NAMB
        sta fgc
        lda #6
        sta gw
        lda #1
        sta sy
        rep #$20
        .a16
        lda #1
        sta sxw
        lda #0
        sta fofs
        sep #$20
        .a8
        stz mqk
@k:     lda mqoff               ; the text index of cell k, modulo the period
        clc
        adc mqk
        bmi @bl                 ; (mqoff is signed: -13 .. n)
        cmp mqn
        bcs @bl
        rep #$20
        .a16
        and #$00FF
        tax
        sep #$20
        .a8
        lda mqbuf,x
        bra @cell
@bl:    lda #0
@cell:  pha
        rep #$20
        .a16
        lda mqk
        and #$00FF
        tax
        sep #$20
        .a8
        pla
        cmp mshad,x
        beq @nx
        pha
        lda hbud
        beq @sk
        dec hbud
        pla
        sta mshad,x
        jsr hglyph
        sep #$20
        .a8
        rep #$20
        .a16
        lda mqk
        and #$00FF
        sta mqc
        asl a
        asl a
        asl a
        sec
        sbc mqc                 ; * 7 (the cell pitch)
        clc
        adc #PN_MSGOFF
        sta hoff
        sep #$20
        .a8
        jsr hcell
        bra @nx
@sk:    pla
@nx:    inc mqk
        lda mqk
        cmp #PN_MSGN
        beq @e
        jmp @k
@e:     rts
mqon:   .byte 0                 ; the marquee is running
mqph:   .byte 0                 ; 1: the pause (blank) between two passes
mqlast: .byte 0                 ; RTCLOK at the last step / the start of the pause
mqoff:  .byte 0                 ; the text index shown in cell 0 (signed)
mqn:    .byte 0                 ; text length
mqk:    .byte 0                 ; cell being drawn
mqc:    .word 0

; latch the status text (chars 0..19, codes & $3F) for one marquee pass: mqbuf, mqn = the last non-blank + 1. A8, X16.
mqlat:  ldx #0
@c:     lda f:G_STAT,x
        and #$3F
        sta mqbuf,x
        inx
        cpx #20
        bne @c
        ldx #19
@t:     lda mqbuf,x
        bne @f
        dex
        bpl @t
@f:     inx
        txa
        sta mqn
        rts
mqbuf:  .res 20, 0

; step 1 (approach, full height): the approach draws the planet's continuation into DB_IMG's window triangles. At a flight's first
; frame (pck: tlst = 0 only after an approach: pdash clears it, every flight frame sets it) the window is filled with the terrain
; index again (PN_WFIL: 80 fill BCBs, a boot block); the blitter list runs under the flight's lock. Then tlst = 1 as pck did.
; A8, X16, DBR = 7 (from pck).
wfix:   lda tlst
        bne @x
        lda f:SBLK              ; (a blitter start sequence: the VBI's window copy waits)
        inc a
        sta f:SBLK
        jsr wait_blit           ; (A16 out)
        sep #$20
        .a8
        lda #<PN_WFIL
        sta f:VB_BLADR
        lda #>PN_WFIL
        sta f:VB_BLADR+1
        lda #^PN_WFIL
        sta f:VB_BLADR+2
        lda #1
        BSTART 27
:       lda f:VB_BLIT
        bne :-
        lda f:SBLK
        dec a
        sta f:SBLK
@x:     lda #1
        sta tlst
        rts

; step 1: the score cells (HUD_IMG) in the phases (pvfl, after hmsg): as hud's score part, at most 2 cells a VBI; not while the
; status line is the marquee (its chars 14..19 are then text, not digits). A8, X16, MEMAC A on.
pscore: lda mqon
        bne @x
        lda #2
        sta hbud
        lda #1
        sta hsc
        lda #PN_HUDBK
        sta hbs
        rep #$20
        .a16
        lda #14
        sta ci
        lda #PN_SCOFF
        sta cofs
        lda #0
        sta fofs
        sep #$20
        .a8
@s:     jsr hchar
        rep #$20
        .a16
        lda cofs
        clc
        adc #PN_SCPITCH
        sta cofs
        sep #$20
        .a8
        lda ci
        cmp #20
        bne @s
        stz hsc
        lda #PN_DBBK
        sta hbs
@x:     rts

; ------------------------------------------------------------ boot fade-in (new code at the end: nothing above moves)
; The first bay after power-on stays black until every piece of it is drawn, then fades in. FDM (bank 1, $01EF30): 1 = black
; (palettes 2 and 3, the bay's, were filled with black by the launcher, nothing writes real colours: pphp2 / dpbay2 here and
; hires.s dr_pal3 are gated), 2 = fading in (every VBI pphp2 writes all the bay's palette 2 / 3 entries scaled by fds / 256,
; in 25 steps: s = 10 k + k / 5, 255 at k = 25), 0 = done (the writers behave as before; the last step is the unscaled colours). The colours come from the
; tables that the real writers use: pn_p4 (dpbay), pn_php (pphp), pn_drpal / pn_drpal2 (hires.s dr_pal3, panelfd.py).
; Ready: HUD band and dashboard in VRAM, the tube image uploaded (the bay's score stamp), the door drawn (DRSTEP >= 2: picture
; copied, pillars / score / triangles composed, palettes' turn, digits placed) for FDSETTLE VBIs in a row (the blitter lists
; of the last step have run). Failsafes: the doors opening (START early) or FDTMO VBIs: fade at once / now.
FDSETTLE  = 10
FDTMO     = 1500                ; VBIs (30 s PAL)

.macro FDTAB tbl, cnt
        .local @l
        ldx #0
@l:     lda tbl,x
        sta f:VB_CSEL
        lda tbl+1,x
        tay
        lda fdlut,y
        sta f:VB_CR
        lda tbl+2,x
        tay
        lda fdlut,y
        sta f:VB_CG
        lda tbl+3,x
        tay
        lda fdlut,y
        sta f:VB_CB
        inx
        inx
        inx
        inx
        cpx #(cnt) * 4
        bne @l
.endmacro

        .a8
        .i16
dpbay2: lda f:FDM
        bne @r
        jmp dpbay
@r:     rts

; the jump table's pphp (hires.s hr_tube, every VBI of the bay / tube): the FSM, else pphp. A16, X16 in; rtl.
        .a16
        .i16
pphp2:  php
        phb
        phk
        plb
        rep #$30
        .a16
        .i16
        lda #0                  ; B = 0 (tay below zero-extends the colour byte)
        sep #$20
        .a8
        lda fdini
        bne @i
        lda #1                  ; the first call after power-on: black until the bay is complete
        sta fdini
        sta f:FDM
@i:     lda f:FDA               ; hires.s fvbi: palettes 2 / 3 at this scale now (the fades out / black again)
        beq @j
        lda f:FDS1
        sta fds
        jsr fdapply
        lda #0
        sta f:FDA
@j:     lda f:FDM
        beq @norm
        cmp #2
        beq @fd
        cmp #1                  ; (3 / 4: hires.s fvbi drives the fade out)
        bne @out
        jsr fdwait
        bra @out
@fd:    jsr fdstep
@out:   plb
        plp
        rtl
@norm:  plb
        plp
        jmp pphp                ; (as before: the caller's A16 / X16 are back)

; FDM = 1: ready? A8, X16 in and out.
        .a8
        .i16
fdwait: lda f:H0_TBREV          ; the doors are opening already: no waiting
        bne @fin
        lda f:TB_DOOR_
        bne @fin
        rep #$20
        .a16
        inc fdt
        lda fdt
        cmp #FDTMO
        sep #$20
        .a8
        bcs @go
        lda hdon
        beq @no
        lda dbon
        beq @no
        lda tbst
        bne @no
        lda f:H0_DRSTEP
        cmp #2
        bcc @no
        inc fdr
        lda fdr
        cmp #FDSETTLE
        bcc @x
@go:    lda #2
        sta f:FDM
        stz fds
        stz fdc
@x:     rts
@no:    stz fdr
        rts
@fin:   lda #255                ; the real colours at once
        sta fds
        jsr fdapply
        lda #0
        sta f:FDM
        jsr fdxdl
        rts

; FDM = 2: one step. A8, X16.
        .a8
        .i16
fdstep: lda fds
        clc
        adc #10
        sta fds
        inc fdc
        lda fdc
        cmp #5
        bcc @a
        stz fdc
        inc fds
@a:     jsr fdapply
        lda fds
        cmp #255
        bne @r
        lda #0
        sta f:FDM
        jsr fdxdl
@r:     rts

; the XDLs the first frames with the overlay on use (the closed bay's HR_DRXDL, and the approach's HR_APXDL0 / 1, which hook0.s shows
; for the first frames until the launch VBI runs) had their ANTIC palette bits (ATT byte 1, bits 7-6) set to 3 by the launcher:
; palette 3 is black until the fade, so the game's own screen (ANTIC / P/M garbage under the overlay's holes, the lines below the
; XDL: its COLBK / playfield colours) cannot show. Back to 0 (the original bytes: 3 regions each, ATT byte 1 at +8, +$12, +$1C).
; A8, X16; MEMAC A as found.
        .a8
        .i16
.macro FDXDL xdl
        lda #(xdl >> 12) | $80
        sta f:VB_MBANK
        lda #$32                ; region 1 (the door / the view): overlay palette 3
        sta f:WIN + (xdl & $FFF) + HR_XP + 8    ; (SHIFT8: the regions follow the lead-in, HR_XP bytes)
        lda #$22                ; region 2 (the dashboard): palette 2
        sta f:WIN + (xdl & $FFF) + HR_XP + $12
        lda #$02                ; region 3 (the black band): palette 0
        sta f:WIN + (xdl & $FFF) + HR_XP + $1C
.endmacro
fdxdl:  lda f:MCTLSH
        pha
        lda f:VB_MBANK
        pha
        lda #$78
        sta f:MCTLSH
        sta f:VB_MCTL
        FDXDL HR_DRXDL
        FDXDL HR_APXDL0
        FDXDL HR_APXDL1
        pla
        sta f:VB_MBANK
        pla
        sta f:MCTLSH
        sta f:VB_MCTL
        rts

; the table of fds: fdlut[v] = v * (fds + 1) >> 8 (fds = 255: v), then the bay's palette 2 and 3 entries scaled, in the order
; of the real writers (dpbay, pphp, dr_pal3). A8, X16.
        .a8
        .i16
fdapply:
        lda fds
        clc
        adc #1
        sta fdsl
        lda #0
        rol a
        sta fdsh
        stz fdlo
        stz fdhi
        ldx #0
@l:     lda fdhi
        sta fdlut,x
        lda fdlo
        clc
        adc fdsl
        sta fdlo
        lda fdhi
        adc fdsh
        sta fdhi
        inx
        cpx #256
        bne @l
        lda #2
        sta f:VB_PSEL
        FDTAB pn_p4, PN_DASHN
        lda #PN_DTER
        sta f:VB_CSEL
        lda #0
        sta f:VB_CR
        sta f:VB_CG
        sta f:VB_CB
        FDTAB pn_php, PN_PHN
        FDTAB pn_drpal2, PN_DRN2
        lda #3
        sta f:VB_PSEL
        FDTAB pn_php, PN_PHN
        FDTAB pn_drpal, PN_DRN
        lda #0
        sta f:VB_PSEL
        rts


fdini:  .byte 0                 ; pphp2 has run once (FDM set for the boot)
fdr:    .byte 0                 ; consecutive VBIs with everything ready
fdt:    .word 0                 ; VBIs waited (the timeout)
fds:    .byte 0                 ; the fade's scale (0..255)
fdc:    .byte 0                 ; ... the step's remainder (the 1 added every 5th step)
fdsl:   .byte 0                 ; the table's step fds + 1 (9 bits)
fdsh:   .byte 0
fdlo:   .byte 0                 ; the table's accumulator
fdhi:   .byte 0
fdlut:  .res 256

; pvbi's front (jump table $07C013): hires.s fvbi (FAR, jsl $101009: the bay <-> level / score screen fades), then pvbi. A16 X16 as pvbi.
        .a16
        .i16
pvbi_f: php
        jsl $101009
        plp
        jmp pvbi

        .include "build/panelfd.inc"

; E's shades (palette 2 selected, A8, X16): the game's colour COLPM1 (lastc1) in the entries PN_CE..PN_CE + 4, then, at the game's
; NORMAL energy level, the colour $D6 ($4DD6 table index 0, energy $BD..$DC: the game sets $DE by the level, $41C0 / $4208: $D6, $E6,
; $16, $16, $26, $36, $46, and flashes $4E / $46 below 29 ($411D..$414C)), the S button's lit green instead: body #60ff80, the lit
; top row #b7ffc6 (= dash.py's lit highlight, white 55% over it). The low levels keep the game's colours.
        .a8                     ; (called from colours: A8 X16; the pvbi_f block above leaves the assembler at A16)
        .i16
cecol:  ldy #PN_CE
        lda lastc1
        jsr shades
        lda lastc1
        cmp #$D6
        bne @x
        lda #PN_CE + 2
        sta f:PV_CSEL
        lda #$60
        sta f:PV_CR
        lda #$FF
        sta f:PV_CG
        lda #$80
        jsl PV_CB
        lda #PN_CE + 4
        sta f:PV_CSEL
        lda #$B7
        sta f:PV_CR
        lda #$FF
        sta f:PV_CG
        lda #$C6
        jsl PV_CB
@x:     rts

; plad's systems-off tail (kept here: code inserted before poff moves it; see the note above pphp). The score rectangle's restore, the
; score's BCB, the DCR tally's LIVE restore and the tally (the tail's slots 8..11: sources and the buffer's destinations are fixed per
; buffer) are copied over slots 5..8 (bytes 0..82) and slot 8 ends the chain (control byte $01: mode 1, no next): the saves (slots 1, 2),
; the pillars (slots 3, 4), the restores, the score and the tally are blitted, the ladders / tape / bars are not. The tail is copied from its template every frame, so systems on restores
; the full chain. In: A8, X16 = the saucer's BCB (slot 0) offset in the window, the list's bank selected, PHP / PHB pushed by plad.
        .a8
        .i16
plsc:   ldy #83
@c:     lda f:WIN + 8 * 21,x
        sta f:WIN + 5 * 21,x
        inx
        dey
        bne @c
        lda #$01                ; (X is 83 higher: slot 8's control byte)
        sta f:WIN + 5 * 21,x
        plb
        plp
        rtl

;--- the rescue's score and E tape without flight frames (2026-11-18). pvbi's frame-less path (the landed / rescue loops: no pck)
; calls pvx in place of dapex. When a pilot boards, the game raises the energy ($062F, the E player's rows) a jiffy at a time and
; its VBI adds the pending score into G_STAT chars 14..19; pvbi's hud already redraws those cells into HUD_IMG, but HUD_IMG reaches
; the screen only through a flight frame's tail (and pilot.s phud while the pilot walks). pvx:
;  - ae: the A / E tapes follow the game's player rows as in pck (only the rows that changed are written; MEMAC A is on, pvbi
;    puts VB_MBANK back). The E tape's colour (colours -> cecol) is not done here: colours waits for VCOUNT < PALVC (the VBI runs
;    at VCOUNT >= 124: a wait of ~64 lines) and PSEL / CSEL are write-only and shared with the main code's palette writes (pilot.s).
;  - a score cell redrawn (mshad 14..19 differ from pxsc, the cells at the last copy): the copy is pending; then the shown buffer's
;    tail list from slot 3 (HR_HUD + 4 * shown, shown = (HDRAW + HR_NBUF - 1) & (HR_NBUF - 1), as phud) is started: systems off
;    the pillars and the score (plad -> plsc), systems on the whole HUD; either way the score's rectangle is first restored from the
;    frame's clean copy (genhr.py SC_FSAVE), so the new digits do not land on the old ones. Not when its bank byte is 0 (no flight frame built one).
;    No wait on the blitter in the VBI: started only when VB_BLIT reads idle and SBLK = 0 (every main-code start sequence holds
;    SBLK from before its idle check until after its start: hires.s jpump / chunkck / chunkend, pilot.s phud), and not in a VBI
;    in which pvfl's sbflip started the window copy (sbvbi moved since the last look: wait a VBI); else it stays pending.
; This code lives in bank 7 below panel.bin (build/panelx.bin at $07BC00, panel.cfg PX): the end of PANEL is 43 bytes from $07FFFF
; and nothing before the end may move (poff $07D55A). A8, X16, DBR = 7 (pvbi), MEMAC A on.
        .include "build/hrsyms.inc"     ; HR_HUD: hires.s hr_hud, per buffer the tail's slot 3 as a BLADR (bank byte 0: none yet)
        .segment "PANELX"
.ifdef DFLIP
; DF1 (hires.s's deferred flip queue): pck2 in two parts, so its list runs while the CPU goes on. $07BC00 pck2a: PN_LIST
; started (the blitter is idle; no wait); $07BC03 pck2b: the marker plotted on the restored screen (PN_LIST done: the
; blitter was seen idle after it), MEMAC A on for it and off after, as pck2. JSL, any register sizes, all kept but MEMAC A.
        jmp pck2a
        jmp pck2b
pck2a:  php
        phb
        phk
        plb
        sep #$20
        .a8
        jsr runbl0
        plb
        plp
        rtl
pck2b:  php
        phb
        phk
        plb
        rep #$30
        phx
        phy
        sep #$20
        .a8
        lda #$78
        sta f:MCTLSH
        sta f:VB_MCTL
        jsr plot
        sep #$20
        .a8
        lda #0
        sta f:MCTLSH
        sta f:VB_MCTL
        rep #$30
        ply
        plx
        plb
        plp
        rtl
runbl0: lda #<PN_LIST           ; (runbl without go's wait)
        sta f:VB_BLADR
        lda #>PN_LIST
        sta f:VB_BLADR+1
        lda #^PN_LIST
        sta f:VB_BLADR+2
        lda #1
        BSTART 28
        rts
.endif
        .a8
        .i16
pvx:    jsr dapex               ; (the call pvbi made here)
.ifdef AESKIP
        jsr aesk
.else
        jsr ae
.endif
        sep #$20
        .a8
        ldx #5                  ; a score cell redrawn since the last copy?
@c:     lda mshad + 14,x
        cmp pxsc,x
        bne @p
        dex
        bpl @c
        bra @t
@p:     lda #1
        sta pxpnd
        ldx #5
@s:     lda mshad + 14,x
        sta pxsc,x
        dex
        bpl @s
@t:     lda pxpnd
        ora f:DCR_PEND          ; (2026-11-20: or the DCR tally's image changed: dcr.s, its blink in the rescue walk)
        beq @x
        lda sbvbi               ; (low byte: sbflip counts its VBI starts)
        cmp pxsb
        sta pxsb
        bne @x                  ; the window copy started since the last look (this VBI's pvfl): the next VBI
        lda f:SBLK              ; a main-code start sequence in flight
        ora f:VB_BLIT           ; ... or the blitter busy
        bne @x
        rep #$20
        .a16
        lda f:$0005FF           ; hook0 HDRAW: the buffer being drawn
        and #$00FF
        clc
        adc #HR_NBUF - 1        ; the shown buffer: the one before it
        and #HR_NBUF - 1
        asl a
        asl a
        tax
        sep #$20
        .a8
        lda f:HR_HUD + 2,x      ; (0: no flight frame has built its list yet: nothing to copy, the next frame draws the HUD)
        beq @n
        sta f:VB_BLADR + 2
        lda f:HR_HUD + 1,x
        sta f:VB_BLADR + 1
        lda f:HR_HUD,x
        sta f:VB_BLADR
        lda #1
        BSTART 29
@n:     stz pxpnd
        lda #0
        sta f:DCR_PEND
@x:     rts
pxpnd:  .byte 0                 ; the score's copy is pending
pxsb:   .byte 0                 ; sbvbi's low byte at the last look
pxsc:   .res 6, 0               ; mshad 14..19 at the last copy request

; (2026-11-20) hdash's last call (was jsr dbtn): the buttons, then the booster indicator (dcr.s: the BST guard's tile in DB_IMG,
; mock13.py "stripes"). The button shadow before dbtn tells dcr.s that the dashboard was uploaded again ($FF: rdsh; dbtn never
; leaves $FF), so its tile shadow is the pristine one. Here in PANELX: nothing in PANEL may move (poff $07D55A). A8, X16, DBR = 7.
        .a8
        .i16
hbst:   lda dshad+11
        pha
        jsr dbtn
        sep #$20
        .a8
        pla
        jsl DCR_BST
        rts

.ifdef R4JOB
; ------------------------------------------------------------ R4 (make R4JOB=1; analysis/speed/R4-notes.md)
; The AH symbol, the LR blip and the compass lists (hires.s jobs ahp / blp / cpp) and the lamps' BCB sources (PN_LIST) were
; patched and started every flight frame. Each one's output is a function of a few game bytes (its key) only: the blip list
; restores the fan and the apex box (mode 0) and draws ring / plus (mode 1) over them, the compass's 5 BCBs (mode 0) overwrite
; their HUD_IMG box, the AH symbol (mode 1) goes over the window ahdraw drew, the lamps' words are list fields; all into single
; images (DB_IMG, HUD_IMG, PN_LIST), not per draw buffer. So a frame whose key equals the last run's writes the same bytes again:
; it is skipped, unless r4inv says the destination or the list may have been touched by something else since (pvbi's frame-less
; drawing: nofr >= 3; an upload pck still had to do: upl / hdon / dbon / lon / sbon / ini 0; boot: r4inv starts $FF). r4off
; (debugger test byte, non-zero) = every job every frame (R4JOB=0's behaviour). The job flags go to hires.s at pck's end (r4fin);
; hires.s jsetup no longer sets blp / cpp, flbgf's ah_ground still sets ahp before pck (r4fin overwrites it).
R4_AH   = 1                     ; r4inv / r4need bits
R4_BL   = 2
R4_CP   = 4
R4_LM   = 8
r4inv:  .byte $FF               ; the jobs that must run whatever their key (bit per job)
r4off:  .byte 0                 ; test switch: non-zero = no skipping
r4need: .byte 0                 ; this pck's AH / blip / compass list starts
r4t:    .res 3, 0               ; the key being built
r4bk:   .res 3, 0               ; the blip's key last run: flash bit, range (0: none), bearing offset ($FF: none)
r4lk:   .byte 0                 ; the lamps' key last run (6 lit bits)
r4cb:   .byte 0                 ; the compass's key last run: blank flag, the first BCB's source word
r4ck:   .word 0
r4as:   .word 0                 ; ahsb / ahsp before ahdraw
r4ap:   .word 0

; pck's first step (in place of its `stz nofr`): r4inv = all when pvbi may have drawn (nofr >= 3: it draws only then; its
; hud / hdash / dapex / A-E tapes write DB_IMG and HUD_IMG) or one of pck's uploads is still to do (they rewrite the lists,
; the sprites, HUD_IMG or DB_IMG), or with r4off; r4need = 0; nofr = 0. A8 X16, DBR = 7.
        .a8
        .i16
r4ent:  lda nofr
        cmp #3
        bcs @i
        lda upl
        and hdon
        and dbon
        and lon
        and sbon
        and ini
        bne @n
@i:     lda #$FF
        sta r4inv
@n:     lda r4off
        beq :+
        lda #$FF
        sta r4inv
:       stz r4need
        stz nofr
        rts

; blip's key: what it reads ($33DF bit 7, $0642 range 1..HR_BLIPN, $CE bearing HR_BCE0 .. + HR_BCEN - 1), with the values it
; ignores folded (no range: no bearing). A16 X16 in and out (as blip).
        .a16
r4blip: sep #$20
        .a8
        lda f:$0033DF
        and #$80
        sta r4t
        stz r4t+1
        lda #$FF
        sta r4t+2
        lda f:$0642
        beq @k
        cmp #HR_BLIPN + 1
        bcs @k
        sta r4t+1
        lda f:$CE
        sec
        sbc #HR_BCE0
        bcc @k
        cmp #HR_BCEN
        bcs @k
        sta r4t+2
@k:     lda r4inv
        and #R4_BL
        bne @run
        ldx #2
:       lda r4t,x
        cmp r4bk,x
        bne @run
        dex
        bpl :-
        rep #$20
        .a16
        rts
        .a8
@run:   ldx #2
:       lda r4t,x
        sta r4bk,x
        dex
        bpl :-
        lda r4inv
        and #$FF ^ R4_BL
        sta r4inv
        lda r4need
        ora #R4_BL
        sta r4need
        rep #$20
        .a16
        jmp blip

; lamps' key: bit 7 of the six cells. A8 X16 (as lamps; the window bank is set by r4cmp next either way).
        .a8
r4lamps:
        stz r4t
        ldx #5
:       lda f:G_LAMP,x
        asl a
        rol r4t
        dex
        bpl :-
        lda r4inv
        and #R4_LM
        bne @run
        lda r4t
        cmp r4lk
        bne @run
        rts
@run:   lda r4t
        sta r4lk
        lda r4inv
        and #$FF ^ R4_LM
        sta r4inv
        jmp lamps

; compass, with the key test before the BCBs are written: (cbl, tmpw) fix every field written (tmpw: the first source,
; cstp / cstx follow cbl). The window bank is set first as compass does, so MEMAC A is left as before either way. A8 X16.
r4cmp:  lda #PN_CPBANK
        sta f:VB_MBANK
        stz cbl
        lda f:G_CPS
        cmp #1
        bne @on
        lda f:G_CPS + 3
        cmp #1
        bne @on
        lda #1                  ; blank: every BCB copies the strip's last byte (0) to its whole window part
        sta cbl
        rep #$20
        .a16
        lda #PN_STRIPZ
        sta tmpw
        stz cstp
        sep #$20
        .a8
        stz cstx
        bra @put
@on:    lda f:G_HDGM
        beq @fine
        lda #$3A                ; (the game's other source: whole steps)
        sec
        sbc f:G_HDGA
        xba
        lda #$80
        rep #$20
        .a16
        bra @h
@fine:  rep #$20
        lda #$3A80              ; (+ half a step: centred on the game's)
        sec
        sbc f:G_HDG
@h:     and #$3FFF              ; hd: 0..16383, one turn
        lsr a
        lsr a
        lsr a
        lsr a                   ; n = hd >> 4 (0..1023)
        sta tmpw
        asl a
        asl a
        asl a
        asl a
        asl a
        asl a                   ; n * 64
        sec
        sbc tmpw                ; n * 63 (< 65536)
        xba
        and #$00FF              ; pos = n * 63 >> 8
        clc
        adc #PN_STRIP
        sta tmpw
        lda #PN_STRIPW
        sta cstp
        sep #$20
        .a8
        lda #1
        sta cstx
@put:   lda r4inv
        and #R4_CP
        bne @run
        lda cbl
        cmp r4cb
        bne @run
        rep #$20
        .a16
        lda tmpw
        cmp r4ck
        sep #$20
        .a8
        bne @run
        rts
@run:   lda cbl
        sta r4cb
        rep #$20
        .a16
        lda tmpw
        sta r4ck
        sep #$20
        .a8
        lda r4inv
        and #$FF ^ R4_CP
        sta r4inv
        lda r4need
        ora #R4_CP
        sta r4need
        ldx #0                  ; the 5 BCBs: source, source step y / x, then the next part's source (as compass)
        ldy #0
@k:     rep #$20
        .a16
        lda tmpw
        sta f:WIN + PN_CPOFS,x
        lda cstp
        sta f:WIN + PN_CPOFS + 3,x
        sep #$20
        .a8
        lda cstx
        sta f:WIN + PN_CPOFS + 5,x
        lda cbl
        bne :+
        rep #$20
        .a16
        lda tmpw
        clc
        adc pn_cpinc,y
        sta tmpw
        sep #$20
        .a8
:       rep #$20
        .a16
        txa
        clc
        adc #21
        tax
        iny
        iny
        cpy #10
        bne @k
        sep #$20
        .a8
        rts

; ahdraw; the AH symbol's list when it drew (ahsb / ahsp changed: it draws exactly then) or r4inv says so. A8 X16.
r4ah:   rep #$20
        .a16
        lda ahsb
        sta r4as
        lda ahsp
        sta r4ap
        sep #$20
        .a8
        jsr ahdraw
        rep #$20
        .a16
        lda ahsb
        cmp r4as
        bne @d
        lda ahsp
        cmp r4ap
        beq @n
@d:     sep #$20
        .a8
        lda #R4_AH
        tsb r4need
        bra @i
        .a16
@n:     sep #$20
        .a8
@i:     lda r4inv
        and #R4_AH
        beq :+
        trb r4inv
        tsb r4need
:       rts

; pck's last step (in place of its `jsr hdashf`): hdashf, then hires.s's job flags ahp / blp / cpp (0 / 1) from r4need.
r4fin:  jsr hdashf
        sep #$20
        .a8
        lda r4need
        and #R4_AH
        beq :+
        lda #1
:       sta f:HR_AHP
        lda r4need
        and #R4_BL
        beq :+
        lda #1
:       sta f:HR_BLP
        lda r4need
        and #R4_CP
        beq :+
        lda #1
:       sta f:HR_CPP
        rts
.endif
.ifdef AESKIP
; ------------------------------------------------------------ SPEED1 AESKIP (make AESKIP=1; analysis/speed/SPEED1-notes.md)
; ae wrote only the rows that changed, but its compare loop over the 42 tape rows (pn_aemap, the row above, two shadow compares)
; cost ~7 lines every flight frame. What ae writes is a function of two things only: its input rows (player 0, missile 3,
; player 1 at the game's rows PN_AEP0 .., read from the copy AE_CP) and the shadow sh of the rows shown (ae writes row X exactly
; when its pattern differs from sh[X], then sets sh[X]). After a call sh[X] = the pattern of every mapped row X. So when the
; game's rows still equal the copy and sh was not touched since, every pattern equals sh: a call would write nothing, change no
; variable (pp0 / pm3 / pp1 / aet / aeon end the same, pat / cnt and the MEMAC bank only change on a write): skipped. Who else
; writes sh: only the two "forget the rows" loops (pck after dbstep, the doors' pdoor path), which set all 112 entries to $FF;
; ae never stores $FF (patterns 0, 3..7) and row 0 is mapped (pn_aemap[0] = 0), so sh[0] = $FF <=> forgotten since the last call.
; aeoff (debugger test byte, non-zero) = a full call every time (AESKIP=0's behaviour, for the same-build A/B).
; aesk: in place of `jsr ae` (pck, pvx). A8 X16 in and out (as ae), DBR = 7.
aeoff:  .byte 0                 ; test switch: non-zero = no skipping
        .a8
        .i16
aesk:   lda aeoff
        bne @cp
        lda sh                  ; (row 0's A pattern: $FF = the rows were forgotten)
        cmp #$FF
        beq @cp
        rep #$20
        .a16
        ldx #PN_AEG - 2         ; the game's rows vs the copy, two at a time
@c:     lda f:G_P0 + PN_AEP0,x
        cmp f:AE_P0,x
        bne @cp
        lda f:G_P1 + PN_AEP0,x
        cmp f:AE_P1,x
        bne @cp
        lda f:G_M + PN_AEP0,x
        and #$C0C0
        cmp f:AE_M,x
        bne @cp
        dex
        dex
        bpl @c
        sep #$20
        .a8
        rts
@cp:    rep #$20                ; the copy, then ae on it
        .a16
        ldx #PN_AEG - 2
:       lda f:G_P0 + PN_AEP0,x
        sta f:AE_P0,x
        lda f:G_M + PN_AEP0,x
        and #$C0C0
        sta f:AE_M,x
        lda f:G_P1 + PN_AEP0,x
        sta f:AE_P1,x
        dex
        dex
        bpl :-
        sep #$20
        .a8
        jmp ae
        .assert (PN_AEG & 1) = 0, error, "aesk: rows in pairs"
.endif
