; objs.s - the game's landscape objects at 2x (bank $11, $110000; art:
; objs.py). SPEED-PLAN phase 5: the downed ships, the turrets' domes, the
; explosions, the laser beams, the far turrets' dots and the ships' markers
; (odot: small sprites, clipped and kept as orec's). With them all at 2x
; the game's 1x playfield holds only what falls back to 1x, so its full
; clear is replaced by clearing the bytes drawn (oflush, oclr).
;
; The game draws them with one plotter ($A8EB, from $A5FD and $A6B3, while
; the landscape is drawn front to back in $A06F): a 32 x 12 one-bit shape
; ($28DC/$28DD) scaled by the step $51:$50 (8.8 source pixels per screen
; pixel; $51 = 0 counts as $0100), first column x - (4096 / step + 1) ($4F
; = x), first row $4E (rows go down), mirrored when $28DF != 0, colour $58;
; each pixel through $A41C, which hides it unless it is above the horizon
; $260E of its column at that moment (the terrain drawn so far is nearer).
; mkpatch.py points both calls at a stub at $9F00 that calls orec: it
; draws the object's 2x image (objs.py) with the same step into a sprite in
; VRAM, each 2x column clipped by the 2x horizon at that moment (column 2x:
; the game's $260E as a line; 2x + 1: hires.s HZO, or $260E before the
; frame's first hr_seg), and keeps it for the frame's list; then the stub
; returns (DONE = 1) without the 1x pixels. Anything it does not take (an
; unknown shape, no slot or sprite rows left) the game draws at 1x as
; before (DONE = 0).
; hires.s hr_fend calls ofill at the frame end: it writes transparent copies
; (mode 1) of the frame's sprites into the list's tail (after the sky runs
; and the background copy, before the saucer and the pillars); the palette
; entries follow the game's colours.
;
; The laser beams ($A6ED: a turret's shot, the shot that hits the player)
; are drawn by $A825 (one run of pixels per row, rows going down, x and the
; width growing by 8.8 steps) or $A878 (one run per column, downwards, the
; row and the height by 8.8 steps), each pixel by $A424 (no horizon test).
; mkpatch.py points their calls ($A781 jsr $A820, $A7B6 jsr $A825) at stubs
; that call brec first: it keeps the beam's state and measures its box
; (cheap: it runs at the frame's start, just before the VBI) and sets BON;
; the game's routine then runs as before (its state stays exact) with its
; pixel calls ($A848, $A890) skipped. At the frame's end ofill (bdraw)
; draws the same beam at 2x (the 8.8 steps taken per half row / half
; column) as a sprite of its box (at most BM_SLOT bytes; a bigger one stays
; 1x) into one of two slots in VRAM (genhr.py BM_LAY; by HDRAW parity) and
; adds two BCBs: the sprite copied into the frame (transparent), then the
; slot cleared. The slot is drawn again two frames later, after hr_fend
; has waited for that list. After a gap in the frames (the approach uses
; that memory) the next beam stays 1x and ofill clears both slots.
;
; 2x geometry (genhr.py): column X = 2x, line (from the view's top) =
; 302 - 2 * y for the upper half of 1x row y; visible lines 2..93 (the game
; draws rows below $97 only), columns HR_XLO..HR_XHI - 1.
        .p816
        .smart -
        .include "build/hr.inc"
        .include "build/hrsyms.inc"
        .include "build/hook0syms.inc"

        .include "vbxe.inc"             ; VB_* at VBPAGE (assembled for $D6 and $D7: mkreloc.py)
VCOUNT    = $00D40B
MCTLSH    = $0005FE             ; copy of VB_MCTL (nmi816.inc)
HDRAW     = $0005FF             ; the overlay buffer being drawn (hook0.s)
WIN       = $007000             ; MEMAC A window (4K)
TAB       = $018000             ; Atari colour -> R, G, B [256] (hires.s)
GHZ       = $00260E             ; the game's horizon (heights, $FF = top)
HZO       = $01D000 - $2B       ; hires.s: 2x horizon of the odd columns (v' = v + HR_SBN; packed by column, hires.s)
DONE      = $009F1F             ; the stub's flag (mkpatch.py)
BON       = $009F2A             ; beam: $80 = drawn at 2x (the 1x pixels skipped)
BMODE     = $009F2B             ; ... bit 7: the column routine $A878
OX        = $009F2C             ; dot / marker: the game's X (column), Y (row),
OY        = $009F2D
OKIND     = $009F2E             ; ... 0: the turret's dot, 1: the ship's marker
ODONE     = $009F2F             ; ... 1: drawn at 2x (else the game's 1x pixels)
RTCLOK    = $000014
CFULL     = $009F20             ; oclr's answer to the clear stub: 1 = the game's full clear
VB_MCTLR  = VB_MCTL             ; (MEMAC control and bank are readable too)
G_COLS    = $0000DA             ; the landscape colours: $DA, $DC, $DD (hook0 compared
                                ; them in the VBI: hires.s hr_calc)
HR_CALC   = $01A009
OBJV      = $01DC00             ; object pixels recorded by hook0 hobj: bits,
OBJY      = $01DD00             ; ... byte, row address low / high
OBJL      = $01DE00
OBJH      = $01DF00
PTR       = $FB                 ; (D = $0500, as hires.s hr_flush)
FLIGHT    = $4FE1               ; the game's VBI routine in flight (hook0 chain)
DL_N      = 255                 ; bytes noted per 1x buffer (more: a full clear)
CLRGAP    = 6                   ; more frames (RTCLOK) since the last clear: full clears
G_XA      = $0028EF             ; beam: x 8.8 ($28F0.$28EF)
G_YA      = $0028F1             ; ... row 8.8 ($28F2.$28F1)
G_WA      = $0028F3             ; ... width 8.8 ($28F4.$28F3)
G_DY      = $0028F7             ; ... $A878: row step 8.8 ($28F8.$28F7)
G_G       = $0028F9             ; ... width step (fraction)
G_SL      = $00005B             ; ... x step 8.8 ($5C.$5B; $A825 takes $40 off first)
BM_CORE   = OB_PAL + 16         ; palette 1: the beam ($DB), its edges
BM_EDGE   = OB_PAL + 17
LT_W      = OB_PAL + 18         ; palette 1: the ship's signal light: core,
LT_C      = OB_PAL + 19         ; ... ring, glow, outer glow (fixed greens)
LT_G      = OB_PAL + 20
LT_O      = OB_PAL + 21
BM_BANK   = $80 | (HR_BMLAY >> 12)  ; MEMAC value of the layer's first 4K
BM_Y0     = $6C                 ; the game's routines draw rows >= this (a shot starts at or above it)
BM_YE     = $5B                 ; ... and the 2x beam goes on down to this row (overlay line 162: the window triangles' last
                                ; line; the game stops at BM_Y0 = landscape line 87, the view's old bottom)
BM_BOT    = HR_NV               ; (was HR_LINES: the beams stay out of the triangles) lines below this are not drawn: rows < $6C (the routines stop at landscape line 88),
                                ; and the main buffer's lines end at HR_LINES (line 130 > 127 wrote past the draw
                                ; buffer: draw buffer 3's overflow hit the fill lists, BGL); the beams are not drawn
                                ; into the window triangles (SB). All lines in this file are OVERLAY lines now
                                ; (landscape line + HR_FOFF; 0 = the screen's top), since the top band (step 3).
BM_TOP    = 0                   ; the beams' first line (was the landscape's line 2)
BM_OLDTOP = 2 + HR_FOFF         ; ... and the old one: a box too big for a slot is cut there
HR_LOFF   = 302 + HR_FOFF       ; line of the 1x row y: HR_LOFF - 2 * y (the upper half of the row)
BM_SLOT   = $4000               ; two slots (by HDRAW parity) in HR_BMLAY's 32K

G_SHP     = $0028DC             ; shape pointer
G_MIR     = $0028DF             ; mirrored
G_Y       = $4E                 ; first row (zero page; D = 0 in orec)
G_X       = $4F                 ; centre column
G_STEP    = $50                 ; step, 16 bits
G_COL     = $58                 ; colour mask ($AA: colour 2)
G_PF1     = $0000DA             ; colour 2 (the landscape DLI $4A0B: COLPF1)
G_PF2     = $0000DB             ; colour 3 (COLPF2)

N         = HR_FVIEW            ; the landscape's lines (flight; drawn from buffer line HR_FOFF)
TOPL      = 0                   ; first line an object may use (the screen's top: the top band, step 3)
PHZ       = $01D152 - $2C       ; hires.s: the private horizon by game column (h, $FF = top; bank 1)

SETROWS   = HR_OBSET / 64       ; sprite rows per set
PALVC     = 112                 ; palette writes only below this VCOUNT (the
                                ; VBI writes palette 1 too)

; ---- TRIP (debug build, -D TRIP): tchk compares VRAM $000-$0FFF's static bytes
; (flight XDLs, sky strip) with the launcher's copy and freezes on a mismatch.
; Site ids: 1 orec entry, 2 brec entry, 3 odot entry, 4 ofill entry,
; 5 oflush entry, 6 oflush exit, 7 oclr entry, 8 ovbi entry, 9 ovbi exit.
; Without TRIP, CHK assembles to nothing.
; TRIP also checks hires.s's v' lookups (ptrip, record 'P' at $01EF20): see
; the tripwire block at the end.
        .macro CHK n
        .ifdef TRIP
        php
        sep #$20
        pha
        .byte $A9, n            ; lda #n (A8 at run time)
        jsr tchk
        pla
        plp
        .endif
        .endmacro

; FBCHK flag, at orec / brec / odot's common exit: in the debug build (make DEBUG=1, snd.s dbg_vbi's F counter) the object is
; counted when the game draws it at 1x (flag = 0) and the call came from the game's stub (dbgo: ohid's own calls of orec2 / odot
; are declined objects, never 1x; it clears dbgo, every exit sets it again). Any register sizes; all registers and flags kept.
        .macro FBCHK flag
        .ifdef DEBUG
        php
        sep #$20
        pha
        lda dbgo                ; (DBR = this bank)
        beq :+
        lda f:flag
        bne :+
        .byte $A9, 1            ; lda #1 (A8 at run time): a 1x fallback
        jsl DBG_E
:       .byte $A9, 1
        sta dbgo
        pla
        plp
        .endif
        .endmacro

        .segment "ART"          ; (after the code: objs.cfg)
        .include "build/objs.inc"

        .segment "OBJS"
        jmp orec                ; $110000: from the stub (A16 X16, DBR = 0, D = 0)
        jmp ofill               ; $110003: from hr_fend
        jmp brec                ; $110006: from the beam stubs (A16 X16, DBR = 0)
        jmp odot                ; $110009: from the dot / marker stubs (A16 X16, DBR = 0)
        jmp oflush              ; $11000C: from hires.s hr_flush (hsky) and hr_fend
        jmp oclr                ; $11000F: from the clear stub $9FBE (A16 X16)
        jmp ohid                ; $110012: from the hidden turret / ship stubs (A16 X16, DBR = 0, D = 0)
        jmp ovbi                ; $110015: from hook0's VBI (A16 X16; MEMAC A off)
        jmp gsfill              ; $110018: from hr_fend (B4: the gunsight and the torpedo after the tail)
        .ifdef TRIP
        jsr ptrip               ; $11001B + 3 * (site - 1): hires.s plot sites 1..6 (jsl); the jsr's
        jsr ptrip               ; return address tells the site
        jsr ptrip
        jsr ptrip
        jsr ptrip
        jsr ptrip
        .endif

; ------------------------------------------------------------ orec
orec:   CHK 1
        php
        phb
        phk
        plb
        sep #$20
        .a8
        rep #$10
        .i16
        lda f:G_COL             ; the game's colour and mirror (ohid sets its own: the hidden branch's state is stale)
        sta ocol
        lda f:G_MIR
        sta omir
orec2:  lda #0
        sta f:DONE
        xba                     ; B = 0 (tax / tay below take 16 bits)
        lda #0
        xba
        rep #$20
        .a16
        lda f:G_SHP             ; which image
        ldx #0
        cmp #$A542
        beq @art
        inx
        cmp #$A44A
        beq @art
        ldx #2
        cmp #$A47A
        beq @expl
        inx
        cmp #$A4AA
        beq @expl
        inx
        cmp #$A4DA
        beq @expl
        inx
        cmp #$A50A
        beq @expl
        jmp @no
@expl:  sep #$20                ; colour 3 ($FF): frames 6-9
        .a8
        lda ocol
        cmp #$AA
        beq @art
        inx
        inx
        inx
        inx
@art:   sep #$20
        .a8
        stx art
        lda f:HDRAW             ; this frame's set (a stale one is dropped)
        cmp set
        beq :+
        sta set
        stz count
        stz used
:       lda count
        cmp #HR_NOBJ
        bcc :+
        jmp @no
:       rep #$20
        .a16
        lda G_STEP              ; step ($51 = 0: $0100, as $A8EB)
        cmp #$0100
        bcs :+
        lda #$0100
:       sta step
        lda #$1000              ; first column x - n, n = 4096 / step + 1
        ldx #0                  ; ($A8F5)
:       inx
        sec
        sbc step
        bcs :-
        stx tmp
        lda G_X
        and #$00FF
        sec
        sbc tmp
        asl a
        sta x0                  ; 2x column of image column 0 (signed)
        lda G_Y
        and #$00FF
        asl a
        sta tmp
        lda #HR_LOFF
        sec
        sbc tmp
        sta l0                  ; line of image row 0 (signed)

; the visible columns: source column (mirrored), line limit (horizon)
        stz w
        stz acc
        lda #0                  ; i = 0
        sta ci
        stz cmaxm               ; the lowest line any column shows + 1
@col:   lda acc
        xba
        and #$00FF
        cmp #OB_W
        bcc :+
        jmp @cdone
:       sta tmp                 ; source column
        lda x0
        clc
        adc ci
        bmi @cskip              ; left of the view
        cmp #HR_XLO
        bcs :+
@cskip: jmp @cnext
:
        cmp #HR_XHI
        bcc :+
        jmp @cdone
:       sta cx
        ldx w
        bne :+
        sta dx0                 ; the sprite's first column
:       sep #$20
        .a8
        lda omir
        beq :+
        lda #OB_W - 1
        sec
        sbc tmp
        sta tmp
:       lda tmp
        sta csrc,x
        rep #$20
        .a16
        lda cx                  ; the column's line limit
        jsr hzlim
        ldx w
        sta cmax,x
        cmp cmaxm
        bcc :+
        sta cmaxm
:       inc w
        rep #$20
        .a16
@cnext: lda acc
        clc
        adc step
        sta acc
        inc ci
        jmp @col
@cdone: lda w
        bne :+
        jmp @yes                ; off the view: nothing to draw
:
; the rows: from TOPL (or image row 0) to the last line any column shows
        stz acc
        stz rj                  ; image row index j
        stz h
        lda l0                  ; first visible j: TOPL - l0 when l0 < TOPL
        sta ln
        lda cmaxm
        and #$00FF
        sta lim
@rskip: lda ln
        bpl :+
        jmp @rnext0
:       cmp #TOPL
        bcs @rfirst
@rnext0:
        lda acc
        clc
        adc step
        sta acc
        xba
        and #$00FF
        cmp #OB_H
        bcc :+
        jmp @yes                ; all above the view
:       inc ln
        bra @rskip
@rfirst:
        lda ln                  ; the sprite's first line
        sta dl0
        sep #$20
        .a8
        lda used                ; rows left in the set?
        clc
        adc #OB_H
        bcs @full2
        cmp #SETROWS + 1
        bcc :+
@full2: jmp @no
:       rep #$20
        .a16
        lda set                 ; sprite address (bank ^HR_OBSPR): set *
        and #$00FF              ; OB_SET + used * 64
        tax
        lda #.loword(HR_OBSPR)
:       dex
        bmi :+
        clc
        adc #HR_OBSET
        bra :-
:       sta tmp
        lda used
        and #$00FF
        asl a
        asl a
        asl a
        asl a
        asl a
        asl a
        clc
        adc tmp
        sta va
        sta sva
        lda art                 ; image base
        and #$00FF
        asl a
        tax
        lda artofs,x
        sta abase
        sep #$20
        .a8
        lda #$78                ; MEMAC A on (the copy first: nmi816.inc)
        sta f:MCTLSH
        sta f:VB_MCTL
        lda #$FF
        sta curbk
        rep #$20
        .a16
@row:   lda ln                  ; this line shows nowhere: done
        cmp lim
        bcs @rend
        cmp #HR_NV              ; (the window triangles' lines too: ofill splits the sprite at HR_LINES)
        bcs @rend
        lda acc                 ; source row
        xba
        and #$00FF
        cmp #OB_H
        bcc :+
@rend:  jmp @rdone
:
        asl a
        asl a
        asl a
        asl a
        asl a
        asl a
        clc
        adc abase
        sta @ld+1               ; the image row (bank $11)
        lda va                  ; the sprite row in the window
        and #$0FFF
        ora #.loword(WIN)
        sta @st+1
        lda va
        xba
        lsr a
        lsr a
        lsr a
        lsr a
        and #$000F
        ora #(^HR_OBSPR << 4) | $80
        sep #$20
        .a8
        cmp curbk
        beq :+
        sta curbk
        sta f:VB_MBANK
:       lda ln
        sta lnb
        ldx #0                  ; (B = 0 here: tay takes 16 bits)
@px:    lda lnb
        cmp cmax,x
        bcs @z
        lda csrc,x
        tay
@ld:    lda a:$0000,y           ; (the image row)
        bra @st
@z:     lda #0
@st:    sta f:WIN,x             ; (the sprite row)
        inx
        cpx w
        bcc @px
        rep #$20
        .a16
        inc h
        lda va
        clc
        adc #64
        sta va
        inc ln
        lda acc
        clc
        adc step
        sta acc
        brl @row
@rdone: sep #$20
        .a8
        lda #0                  ; MEMAC off again
        sta f:MCTLSH
        sta f:VB_MCTL
        lda h
        beq @yes
        rep #$20                ; keep it for ofill
        .a16
        lda count
        and #$00FF
        tax
        sep #$20
        .a8
        lda h
        sta s_h,x
        clc
        adc used
        sta used
        lda w
        sta s_w,x
        txa
        asl a
        tax
        rep #$20
        .a16
        lda sva
        sta s_src,x
        lda dl0                 ; dest offset = line * 512 + column - XLO
        xba
        asl a
        sta tmp
        lda dx0
        sec
        sbc #HR_XLO
        clc
        adc tmp
        sta s_dst,x
        lda dx0                 ; ... and the first line / column apart (ofill's SB parts)
        sec
        sbc #HR_XLO
        sta s_c,x
        lda dl0
        sta s_k,x
        sep #$20
        .a8
        inc count
@yes:   sep #$20
        .a8
        lda #1
        sta f:DONE
@no:
        FBCHK DONE                ; (debug build: the game draws it at 1x)
        plb
        plp
        rtl

; ------------------------------------------------------------ ohid
; A turret or ship the game hides: its base ($4F column, $4E row) is not above the game's horizon $260E, which with
; nothing in front is the floor $6B (landscape line 88: below the view), so the game never calls the plotter for it. From
; the stubs at $9FD6 / $9FE0 (mkpatch.py, in place of the base test's cmp): drawn only when the base is above the private
; horizon PHZ (floor $5A = line 162): the object's body then shows in the view's bottom and in the window triangles
; (SB). OKIND ($9F2E): 0 turret, 1 ship. As the game's visible path: a step $51 below $0D is the full 2x object (orec: the
; shape pointer and step as the game has them here, colour $FF / $AA, the turret's mirror 0), the turret's far dot (odot,
; at X - 1, Y) otherwise, nothing for a ship (its marker is drawn by the game's own path after this). No state is
; written (no target lock, no shooting setup, no 1x pixels, no 1x fallback: a declined object is not drawn), the stub
; keeps A X Y and the carry. A16 X16 in, DBR = 0, D = 0.
ohid:   php
        phb
        phk
        plb
        sep #$20
        .a8
.ifdef DEBUG
        stz dbgo                ; (debug build: orec2 / odot from here are no 1x fallbacks: FBCHK)
.endif
        rep #$10
        .i16
        lda #0                  ; B = 0
        xba
        lda #0
        xba
        rep #$20
        .a16
        lda f:G_X               ; the base's column, into the view's columns
        and #$00FF
        cmp #$2C
        bcs :+
        lda #$2C
:       cmp #$D4
        bcc :+
        lda #$D3
:       tax
        sep #$20
        .a8
        lda f:HR_FIRST          ; before the frame's first hr_seg PHZ is stale: the floor
        beq :+
        lda #HR_PHZ0
        bra :++
:       lda f:PHZ,x
:       sta tmp
        lda f:G_Y               ; hidden for the private horizon too (h <= PHZ, as hires.s pt)
        cmp tmp
        beq @out
        bcc @out
        lda f:OKIND
        bne @ship
        lda f:G_STEP + 1        ; the turret: far = the dot only (as $A5F4)
        cmp #$0D
        bcs @dot
        lda #$FF                ; colour 3, never mirrored ($A589, $A5F8)
        sta ocol
        stz omir
        jmp orec2               ; (the frame is orec's: it ends with plb / plp / rtl)
@ship:  lda f:G_STEP + 1        ; the ship: far = its marker only ($A6AD)
        cmp #$0D
        bcs @out
        lda #$AA                ; ($A6A9)
        sta ocol
        lda f:G_MIR             ; ($A677)
        sta omir
        jmp orec2
@dot:   lda f:G_X               ; ($A5C2: dex)
        dec a
        sta f:OX
        lda f:G_Y
        sta f:OY
        lda #0
        sta f:OKIND
        plb
        plp
        jmp odot                ; (A16 X16 again: its own frame)
@out:
.ifdef DEBUG
        php                     ; (debug build: nothing drawn here, the next game call counts again: FBCHK)
        sep #$20
        .byte $A9, 1            ; lda #1 (A8 at run time)
        sta dbgo
        plp
.endif
        plb
        plp
        rtl

; ------------------------------------------------------------ brec
; At the game's call (A16 X16 in, DBR = 0, D = 0): a beam (BMODE: which
; routine) is taken if this frame has none yet and the layer is clean: its
; state is kept (the game's routine then advances it) and its box measured
; (bbox, per 1x step only: this runs at the frame's start, just before the
; VBI, whose deferred stage the OS skips while native code runs); BON = $80.
; ofill draws it at the frame's end. A box bigger than a slot: the game's
; 1x beam.
brec:   CHK 2
        php
        phb
        phk
        plb
        sep #$20
        .a8
        rep #$10
        .i16
        lda #0
        sta f:BON
        xba                     ; B = 0
        lda #0
        xba
        jsr bgap
        lda f:HDRAW             ; one beam per frame
        cmp bset
        beq :+
        sta bset
        stz bn
        bra :++
:       lda bn
        beq :+
        jmp @no
:       lda bdirty            ; the slots may hold other data: this beam
        beq :+                  ; 1x, ofill clears them
        sta bclrq
        jmp @no
:       rep #$20
        .a16
        lda f:G_WA              ; the state, before the routine runs
        sta s_wa
        lda f:G_G
        and #$00FF
        sta s_g
        lda f:BMODE - 1         ; (bit 15: BMODE bit 7)
        and #$8000
        sta s_mode
        lda f:G_SL
        sta s_sl
        lda f:G_XA
        sta s_xa
        lda f:G_YA
        sta s_ya
        lda f:G_DY
        sta s_dy
        jsr bbox
        bcs @yes                ; nothing to draw
        lda bmaxc               ; width, height, area
        sec
        sbc bminc
        inc a
        sta bsw
@size:  lda bmaxl
        sec
        sbc bminl
        inc a
        sta bsh
        sta mq
        lda bsw
        sta mp
        jsr mul
        cmp #BM_SLOT + 1
        bcs @big
        bit s_mode              ; a column slot ($A878): bsh is the BCBs' source / dest x step, signed 8 bits (-128..127);
        bpl :+++                ; 128.. stepped backwards out of the slot: the copy drew the sky lists ($5C000..) into the
        lda bsh                 ; frame, the slot's clear zeroed them (buffers 2 / 3: no sky runs / tail, XDL 0's first
        cmp #128                ; byte 0 = overlay off; 2026-11-20). Taller: cut like a box too big for a slot
        bcc :+++
@big:   lda bmaxl               ; too big for a slot: first without the triangles' lines (as before them) ...
        cmp #HR_LINES
        bcc :+
        lda #HR_LINES - 1
        sta bmaxl
        cmp bminl
        bcs @size
        bra @yes                ; (a beam wholly in the triangles: not drawn)
:       lda bminl               ; ... then the top band: cut at the old top (landscape line 2) once
        cmp #BM_OLDTOP
        bcs :+
        lda #BM_OLDTOP
        sta bminl
        lda bmaxl
        cmp bminl
        bcs @size
        bra @yes                ; (nothing below the old top: not drawn, as before)
:       jmp @no                 ; too big for a slot: the game's 1x beam
:       sep #$20
        .a8
        lda #1
        sta bn
@yes:   sep #$20
        .a8
        lda #$80
        sta f:BON
@no:
        FBCHK BON                ; (debug build: the game draws it at 1x)
        plb
        plp
        rtl

; The beam's box (bminl..bmaxl, bminc..bmaxc, inside lines 2..BM_BOT - 1
; and the view's columns) from its first and last runs; C set: empty. A16
; X16. $A825 (rows): line 302 - 2y of the first row to 2 lines per row down
; to row $6C; columns at the ends (x and the width are linear). $A878
; (columns): the steps until x leaves $2C..$D3 or the row drops below $6C;
; the first run is the highest, the last the lowest (the row goes down, the
; height grows), the columns run from the first to the last.
        .a16
bbox:   lda s_wa
        asl a
        sta bw                  ; W2
        lda s_mode
        bpl :+
        jmp @col
:       lda s_ya                ; rows: y0 >= $6C
        xba
        and #$00FF
        cmp #$6C
        bcs :+
        sec
        rts
:       sta by
        asl a                   ; first line 302 - 2 * y0
        eor #$FFFF
        sec
        adc #HR_LOFF
        sta bl
        lda by                  ; R = y0 - (BM_YE - 1) rows, last line + 2R - 1
        sec
        sbc #BM_YE - 1
        sta bcnt
        asl a
        clc
        adc bl
        dec a
        cmp #BM_BOT
        bcc :+
        lda #BM_BOT - 1
:       sta bmaxl
        lda bl
        bmi :+
        cmp #BM_TOP
        bcs :++
:       lda #BM_TOP
:       sta bminl
        lda bmaxl
        bmi @emp
        cmp bminl
        bcs :+
@emp:   sec
        rts
:       lda s_sl                ; x step - $40 ($A825)
        sec
        sbc #$40
        sta bs
        cmp #$8000
        ror a
        sta bs2
        lda s_xa                ; the first line: column, width
        jsr bcol
        sta bminc
        sta bmaxc
        lda bw
        xba
        and #$00FE
        clc
        adc bminc
        dec a
        sta tmp2                ; its last column
        lda s_xa                ; the last line: row R - 1, second half
        sta bx
        lda bw
        sta tmp3
        ldx bcnt
        dex
        beq @r2
@rl:    lda bx
        clc
        adc bs
        sta bx
        lda tmp3
        clc
        adc s_g
        clc
        adc s_g
        sta tmp3
        dex
        bne @rl
@r2:    lda tmp3
        clc
        adc s_g
        xba
        and #$00FE
        sta tmp3                ; its width
        lda bx
        clc
        adc bs2
        jsr bcol
        jsr bminmc              ; its first column
        clc
        adc tmp3
        dec a
        jsr bminmc              ; its last
        lda tmp2
        jsr bminmc
        jmp bclipc
; columns
@col:   lda s_xa
        xba
        and #$00FF
        sta bx
        lda s_ya
        sta by
        xba                     ; the game draws nothing from a row below BM_Y0
        and #$00FF
        cmp #BM_Y0
        bcs :+
        sec
        rts
:       lda s_dy
        sta bs
        cmp #$8000
        ror a
        sta bs2
        lda s_sl
        and #$8000
        sta bdir
        jsr cvalid
        bcc :+
        rts                     ; (C set: empty)
:       lda #0                  ; the first run: column 2x (+ 1 to the left), top
        bit bdir
        bpl :+
        lda #1
:       clc
        adc bx
        adc bx
        sta bminc
        sta bmaxc
        lda by
        jsr btop
        sta tmp2                ; its top line
@cs:    lda bx                  ; the last valid step
        sta tmp3
        lda by
        sta tmp4
        lda bw
        sta tmp5
        clc                     ; next step
        adc s_g
        clc
        adc s_g
        sta bw
        lda by
        clc
        adc bs
        sta by
        lda bx
        bit bdir
        bmi :+
        inc a
        bra :++
:       dec a
:       and #$00FF
        sta bx
        jsr cvalid
        bcc @cs
        lda #1                  ; the last run: its second half
        bit bdir
        bpl :+
        lda #0
:       clc
        adc tmp3
        adc tmp3
        jsr bminmc
        lda tmp4                ; its bottom: top + height - 1
        clc
        adc bs2
        jsr btop
        sta tmp4
        lda tmp5
        clc
        adc s_g
        xba
        and #$00FE
        clc
        adc tmp4
        dec a
        cmp #BM_BOT
        bcc :+
        lda #BM_BOT - 1
:       sta bmaxl
        lda tmp2
        bmi :+
        cmp #BM_TOP
        bcs :++
:       lda #BM_TOP
:       sta bminl
        lda bmaxl
        bmi :+
        cmp bminl
        bcs bclipc
:       sec
        rts
; the columns into the view's; C set: none left
bclipc: lda bminc
        bmi :+
        cmp #HR_XLO
        bcs :++
:       lda #HR_XLO
        sta bminc
:       lda bmaxc
        bmi @e
        cmp #HR_XLO + HR_W
        bcc :+
        lda #HR_XLO + HR_W - 1
        sta bmaxc
:       cmp bminc
        bcc @e
        clc
        rts
@e:     sec
        rts
; A (signed column) into bminc..bmaxc; A kept
bminmc: pha
        sec
        sbc bminc
        bvc :+
        eor #$8000
:       bpl :+
        pla
        sta bminc
        pha
:       pla
        pha
        sec
        sbc bmaxc
        bvc :+
        eor #$8000
:       bmi :+
        pla
        sta bmaxc
        rts
:       pla
        rts
; C clear: the step (bx, by) is drawn ($A87E: x in $2C..$D3, row >= $6C)
cvalid: lda bx
        cmp #$2C
        bcc @n
        cmp #$D4
        bcs @n
        lda by
        xba
        and #$00FF
        cmp #BM_YE
        bcc @n
        clc
        rts
@n:     sec
        rts

; ------------------------------------------------------------ bdraw
; The kept beam drawn into the slot (bslot; the box's lines and columns
; only): $A825 row-major (line step bsw), $A878 column-major (column step
; bsh), so every run is contiguous. MEMAC on (any bank), A16 X16.
bdraw:  lda s_wa
        asl a
        sta bw
        lda s_mode
        bpl :+
        jmp @col
; $A825: per row y (from $28F2 down to $6C) a run at x of the width; per
; 2x line (j = 2r + h) column 2 * x - 1 + (fraction >= 1/2), width W2 & ~1
:       lda s_sl
        sec
        sbc #$40
        sta bs                  ; x step
        cmp #$8000              ; half of it (arithmetic)
        ror a
        sta bs2
        lda s_xa
        sta bx
        lda s_ya
        xba
        and #$00FF
        sta by                  ; row
        asl a                   ; line = 302 - 2y
        eor #$FFFF
        sec
        adc #HR_LOFF
        sta bl
        stz boff                ; (line - bminl) * bsw
@row:   lda by
        cmp #BM_YE
        bcs :+
        rts
:       stz bh
@half:  lda bl                  ; the line: in the box?
        clc
        adc bh
        bmi @hn
        cmp bminl
        bcc @hn
        cmp bmaxl
        beq :+
        bcc :+
        rts                     ; below it: done
:       lda bh                  ; x and W2 half a row on
        beq :+
        lda bs2
:       clc
        adc bx
        jsr bcol                ; A = column
        sta rc
        lda bh
        beq :+
        lda s_g
:       clc
        adc bw
        xba
        and #$00FE
        beq @hadv
        sta rn
        lda bminc
        ldx bmaxc
        jsr clipr               ; rc, rn into the box's columns
        bcs @hadv
        lda rc
        sec
        sbc bminc
        clc
        adc boff
        jsr wrun
@hadv:  lda boff
        clc
        adc bsw
        sta boff
@hn:    inc bh
        lda bh
        cmp #2
        bcc @half
        lda bw                  ; next row
        clc
        adc s_g
        clc
        adc s_g
        sta bw
        lda bx
        clc
        adc bs
        sta bx
        dec by
        inc bl
        inc bl
        jmp @row
; $A878: per column x (until it leaves $2C..$D3 or the row is below $6C) a
; run down from the row of the height; per 2x column (2 per x, in the
; direction of $5C) top line 303 - ceil(2 * row 8.8), height W2 & ~1
@col:   lda s_dy
        sta bs                  ; row step
        cmp #$8000
        ror a
        sta bs2
        lda s_ya
        sta by                  ; row 8.8
        lda s_xa
        xba
        and #$00FF
        sta bx                  ; x
        lda s_sl
        and #$8000
        sta bdir                ; $8000: to the left
        stz boff                ; (column - bminc) * bsh: the first column is
        bit bdir                ; the box's left (right: its right) one
        bpl @cstep
        lda bsw
        dec a
        sta mq
        lda bsh
        sta mp
        jsr mul
        sta boff
@cstep: jsr cvalid
        bcc :+
        rts
:       stz bh
@chalf: lda bh                  ; row half a column on
        beq :+
        lda bs2
:       clc
        adc by
        jsr btop                ; A = top line (signed)
        sta rc
        lda bh
        beq :+
        lda s_g
:       clc
        adc bw
        xba
        and #$00FE
        beq @cadv
        sta rn
        lda bminl
        ldx bmaxl
        jsr clipr               ; (rc = the line) into the box's lines
        bcs @cadv
        lda rc
        sec
        sbc bminl
        clc
        adc boff
        jsr wrun
@cadv:  lda boff                ; the next column
        bit bdir
        bmi :+
        clc
        adc bsh
        bra :++
:       sec
        sbc bsh
:       sta boff
        inc bh
        lda bh
        cmp #2
        bcc @chalf
        lda bw                  ; next step
        clc
        adc s_g
        clc
        adc s_g
        sta bw
        lda by
        clc
        adc bs
        sta by
        lda bx
        bit bdir
        bmi :+
        inc a
        bra :++
:       dec a
:       and #$00FF
        sta bx
        jmp @cstep

; A16 helpers (X16)
; x 8.8 (A) -> 2x column 2x - 1 + (fraction >= 1/2)
bcol:   pha
        xba
        and #$00FF
        asl a
        dec a
        sta tmp
        pla
        and #$0080
        beq :+
        inc tmp
:       lda tmp
        rts
; row 8.8 (A) -> top line 303 - 2 * row - ceil(fraction / 128) (signed)
btop:   pha
        xba
        and #$00FF
        asl a
        sta tmp
        lda #HR_LOFF + 1
        sec
        sbc tmp
        sta tmp
        pla
        and #$00FF
        beq @r
        dec tmp
        cmp #$81
        bcc @r
        dec tmp
@r:     lda tmp
        rts
; the run rc (signed start), rn into A..X (inclusive, A >= 0); C set: nothing
clipr:  sta clo
        stx chi
        inc chi                 ; (exclusive)
        lda rc
        bmi @l
        cmp clo
        bcs @r
@l:     lda rc                  ; cut at the start
        clc
        adc rn
        bmi @no
        cmp clo
        beq @no
        bcc @no
        sec
        sbc clo
        sta rn
        lda clo
        sta rc
@r:     cmp chi
        bcs @no
        clc
        adc rn
        cmp chi
        bcc @ok
        beq @ok
        lda chi                 ; cut at the end
        sec
        sbc rc
        sta rn
@ok:    clc
        rts
@no:    sec
        rts
; A = mq * mp (mq, mp lost; the product < 64K). X lost.
mul:    lda #0
@m:     lsr mq
        bcc :+
        clc
        adc mp
:       asl mp
        ldx mq
        bne @m
        rts

; rn pixels from offset A in the slot (contiguous): the beam's colour, its
; ends darker from 4 pixels on. MEMAC on, A16 X16; X, Y lost.
wrun:   clc
        adc bslot
        sta tmp
        and #$0FFF
        tax
        lda tmp
        xba
        lsr a
        lsr a
        lsr a
        lsr a
        and #$000F
        clc
        adc #BM_BANK
        sep #$20
        .a8
        cmp curbk
        beq :+
        sta curbk
        sta f:VB_MBANK
:       lda #BM_EDGE
        ldy rn
        cpy #4
        bcs :+
        lda #BM_CORE
:       sta bedge
        jsr put1                ; the first
        dey
        beq @d
        dey
        beq @l
        lda #BM_CORE            ; the middle
@m:     sta f:WIN,x
        inx
        cpx #$1000
        bcc :+
        jsr wrap
:       dey
        bne @m
@l:     lda bedge               ; the last
        jsr put1
@d:     rep #$20
        .a16
        rts
        .a8
put1:   sta f:WIN,x
        inx
        cpx #$1000
        bcc :+
        jsr wrap
:       rts
wrap:   pha                     ; into the next 4K; A kept
        rep #$20
        .a16
        txa
        sec
        sbc #$1000
        tax
        sep #$20
        .a8
        inc curbk
        lda curbk
        sta f:VB_MBANK
        pla
        rts

; a gap in the frames (RTCLOK): the approach may have used the layer's
; memory, so it is dirty (ofill clears it). A8.
        .a8
bgap:   lda f:RTCLOK
        sec
        sbc lastclk
        cmp #9
        bcc :+
        lda #1
        sta bdirty
:       lda f:RTCLOK
        sta lastclk
        rts

; ------------------------------------------------------------ 1x clear
; In flight the game's 1x playfield holds only the pixels that fell back to
; 1x (hook0 hobj, from $A41C). hobj records them while defer has bit 7:
; from the frame start (hfstart) to its end, as oflush sets it again after
; each flush (the VBI clears it outside flight). oflush plots them (at hsky,
; after the clear, and at the frame end, before the flip) and notes each
; byte in the list of the buffer drawn (hsx: $03 or $33). oclr, at the frame
; start after the flip wait (hook0 hwclr -> the stub $9FBE), clears only
; the bytes of that buffer's list (CFULL = 0); the game's full clear $AAB0
; (CFULL = 1) still runs outside flight, then in both buffers' next frames,
; after a frame gap (RTCLOK) and when a list was full.

; the recorded pixels into the buffer; defer = $80 in flight, else 0.
; A16 X16 in.
oflush: CHK 5
        php
        phb
        phd
        phk
        plb
        rep #$30
        .a16
        .i16
        pea $0500
        pld
        lda #$FFFF
        sta flast
        sep #$20
        .a8
        stz PTR+2
        lda f:H0_HSX
        and #$30
        beq :+
        lda #2
:       sta fb2
        lda f:H0_NOBJ
        sta fn
        rep #$20
        .a16
        lda fn
        and #$00FF
        sta fn
        ldx #0
@o:     cpx fn
        bcs @od
        sep #$20
        .a8
        lda f:OBJL,x
        sta PTR
        lda f:OBJH,x
        sta PTR+1
        lda f:OBJY,x
        rep #$20
        .a16
        and #$00FF
        tay
        sep #$20
        .a8
        lda [PTR],y
        ora f:OBJV,x
        sta [PTR],y
        rep #$20
        .a16
        tya                     ; the byte's address
        clc
        adc PTR
        cmp flast
        beq @n
        sta flast
        phx
        ldx fb2
        ldy dn,x
        cpy #DL_N
        bcs @ovf
        iny
        tya
        sta dn,x
        dey
        tya
        asl a
        clc
        adc dlb,x
        tay
        lda flast
        sta a:0,y
        plx
        bra @n
@ovf:   lda #1                  ; full: the next clear of this buffer is
        sta need,x              ; the game's
        plx
@n:     inx
        bra @o
@od:    sep #$20
        .a8
        lda #0
        sta f:H0_NOBJ
        stz PTR
        rep #$20
        .a16
        lda f:H0_CHAIN
        ldy #0
        cmp #FLIGHT
        bne :+
        ldy #$80
:       tya
        sep #$20
        .a8
        sta f:H0_DEFER
        CHK 6
        pld
        plb
        plp
        rtl

; the frame start's clear of buffer X ($03 / $33, the game's $AAB0 input),
; after the flip wait; CFULL = 1: the stub runs $AAB0. A16 X16 in.
        .a16
        .i16
oclr:   CHK 7
        php
        phb
        phk
        plb
        phx
        sep #$20
        .a8
        lda #1
        sta f:CFULL
        txa
        and #$30
        beq :+
        lda #2
:       sta fb2
        lda f:RTCLOK            ; a gap since the last clear?
        sec
        sbc lclr
        cmp #CLRGAP + 1
        lda f:RTCLOK
        sta lclr
        bcs @all
        rep #$20
        .a16
        lda f:H0_CHAIN
        cmp #FLIGHT
        beq :+
@all:   rep #$20
        .a16
        lda #1                  ; not in flight: full clears for both
        sta need
        sta need + 2
:       ldx fb2
        lda need,x
        beq @list
        stz need,x              ; this one now: the game's
        stz dn,x
        bra @r
@list:  lda dn,x                ; the list's bytes
        asl a
        clc
        adc dlb,x
        sta fe
        lda dlb,x
        tay
        stz dn,x
@c:     cpy fe
        bcs @cd
        ldx a:0,y
        sep #$20
        .a8
        lda #0
        sta f:$000000,x
        rep #$20
        .a16
        iny
        iny
        bra @c
@cd:    lda 1,s                 ; X in $94, as $AAB0
        sep #$20
        .a8
        sta f:$000094
        lda #0
        sta f:CFULL
        rep #$20
        .a16
@r:     plx
        plb
        plp
        rtl
; ------------------------------------------------------------ ovbi
; ovbi, from hook0's VBI (every phase): in flight the landscape colours
; (hr_calc when one of $DA, $DC, $DD changed). (The top area and its LCD characters, the old cockpit's status line drawn into the
; top image from build/topbar.img, are retired: step 0c-d; no XDL has shown them since 2026-11-10.)
        .a16
        .i16
ovbi:   CHK 8
        php
        phb
        phd
        phk
        plb
        rep #$30
        pea $9F00
        pld
        lda f:H0_CHAIN
        cmp #FLIGHT
        sep #$20
        .a8
        bne @nfl
        lda f:G_COLS + 3
        cmp lcol + 2
        bne @calc
        lda f:G_COLS
        cmp lcol
        bne @calc
        lda f:G_COLS + 2
        cmp lcol + 1
        beq @gs
@calc:  lda f:G_COLS + 3
        sta lcol + 2
        lda f:G_COLS
        sta lcol
        lda f:G_COLS + 2
        sta lcol + 1
        rep #$30
        pea $0000               ; hr_calc reads $DA, $DC, $DD on the direct page
        pld
        jsl HR_CALC
        pea $9F00
        pld
        sep #$20
        .a8
@gs:    jsr gsvbi               ; (B4) the torpedo's colours, after hr_calc's palette writes
        bra @x
@nfl:   lda #$FF                ; not in flight: other phases' pages may rewrite palette 1, so the torpedo's entries are
        sta tcw                 ; written afresh in the next flight (gsvbi: $FF never equals a colour & $FE)
        sta tcw + 1
        sta tcw + 2
        sta tcw + 3
@x:     CHK 9
        pld
        plb
        plp
        rtl

; ------------------------------------------------------------ gsfill / gsvbi (B4, 2026-11-22)
; With no P/M DMA in any phase (blank ANTIC B4: hires.s hr_flvbi, the flight XDL's PRIO $FF) the flight's two GTIA objects are
; drawn here, into the draw buffer, as BCBs chained after the frame tail's last one (the bars), so they are in front of the
; landscape, the objects, the saucer and the HUD, as the game's P/M were over the whole overlay in the view's lines (PRIO $83);
; the lines outside the view (the HUD band 0..HR_FOFF - 1, the dashboard) never show them, as before.
; - The gunsight (the game: missiles M1..M3 as the fifth player, a crosshair centred on M2's column HPOSM2 = [$2840] + $0C
;   ($504A..$505D) and P/M row $5F, shown while [$2840] != 0, i.e. $28FC set: $A1EB): one transparent copy (mode 1) of the
;   pre-staged picture GS_IMG (gunsight.py: the user's "refit" design in the HUD's amber family, genhr.py HR_GSIMG / W / H,
;   uploaded with the HUD image), its aim point HR_GSCX / HR_GSCY on that centre. Not clipped (the game's centre is fixed: $74):
;   a picture that would leave the view is not drawn.
; - The torpedo (the game: player 2, $8A18.. draws it into P2's rows $0E32 + y, HPOSP2 = $CB, SIZEP2 = $CD, COLPM2 = $37, the
;   flight VBI copies them every frame): its view rows ($32..$81 = lines HR_FOFF..HR_LINES - 1) read from P2's memory each
;   frame, as GTIA would show them: per run of equal rows and per run of set bits one fill BCB (AND 0: constant colour) of
;   (bits x size) colour clocks x 2 pixels at x = 2 * (HPOS + bit x size) - HR_XLO, clipped to the view's columns. Colour:
;   palette 1 entry HR_TPPAL + buffer, written by gsvbi from the game's colour table (TAB) for the colour this buffer drew with.
; Systems off ($3E != 0): neither (the game hid the gunsight then, B1..B3 had no P/M at all; panel.s plsc also ends the list
; before the tail's end). At most HR_GSN BCBs (ofill keeps their room, genhr.py PER_LIST a full list 0's).
; In: A16 X16, A = the list's 4K bank (VB_MBANK value, in the window, MEMAC on), X = the tail's slot 0 offset in the window.
; Out: A = BCBs added (hires.s adds them to hr_tln: the next frame puts sky templates back over them). DBR, D, P kept.
GS_ROW0   = $32                 ; P/M row of view line HR_FOFF
GS_ROWS   = HR_LINES - HR_FOFF  ; the view's lines (P/M rows $32..$81)
GS_CROW   = $5F                 ; the game's gunsight centre row (M1 / M3's row; M2's gap is centred on it)
G_SYSOFF  = $00003E             ; systems off (not 0)
G_GSH     = $002840             ; HPOSM3 (0: the gunsight off the screen)
G_P2      = $000E00             ; player 2's rows
G_TPH     = $0000CB             ; HPOSP2
G_TPS     = $0000CD             ; SIZEP2
G_TPC     = $000037             ; COLPM2
        .a16
        .i16
gsfill: php
        phb
        phk
        plb
        stx gfirst
        sep #$20
        .a8
        sta f:VB_MBANK          ; (already there: hr_fend's list bank)
        rep #$20
        .a16
        txa
        clc
        adc #HR_TAILN * 21      ; the first BCB after the tail's last
        sta goff
        stz gn
        lda #4096               ; room (whole BCBs left in the 4K list), at most HR_GSN
        sec
        sbc goff
        ldx #0
:       cmp #21
        bcc :+
        sbc #21
        inx
        cpx #HR_GSN
        bcc :-
:       stx gmax
        lda f:HDRAW
        and #$00FF
        sta gbuf
        sep #$20
        .a8
        lda f:G_SYSOFF
        beq :+
        jmp @end
:       jsr gsight
        jsr gtorp
@end:   rep #$20
        .a16
        lda gn
        beq @r
        sep #$20                ; chain: the tail's last BCB (the bars, mode 1) goes on to ours; the last of ours ends the list
        .a8
        ldx goff
        lda f:WIN - 21 + 20,x   ; (X = past our last: its control byte)
        and #$F7
        sta f:WIN - 21 + 20,x
        ldx #HR_TAILN * 21 - 1  ; (the bars' control byte: from the tail's start)
        rep #$20
        .a16
        txa
        clc
        adc gfirst
        tax
        sep #$20
        .a8
        lda f:WIN,x
        ora #$08
        sta f:WIN,x
        rep #$20
        .a16
@r:     lda gn
        plb
        plp
        rtl

; the gunsight (A8 X16)
        .a8
gsight: lda f:G_GSH
        bne :+
        rts
:       clc                     ; M2's column, as the game's VBI: [$2840] + $0C (8 bits)
        adc #$0C
        rep #$20
        .a16
        and #$00FF
        asl a
        sec
        sbc #HR_XLO + HR_GSCX   ; the picture's left column
        bmi @no
        cmp #HR_W - HR_GSW + 1
        bcs @no
        sta gx
        lda #HR_FOFF + GS_CROW - GS_ROW0 - HR_GSCY
        sta gl
        jsr gdest
        sep #$20
        .a8
        lda #<HR_GSIMG          ; source: the picture, step its width, 1
        sta gb + 0
        lda #>HR_GSIMG
        sta gb + 1
        lda #^HR_GSIMG
        sta gb + 2
        lda #<HR_GSW
        sta gb + 3
        lda #>HR_GSW
        sta gb + 4
        lda #1
        sta gb + 5
        lda #<(HR_GSW - 1)
        sta gb + 12
        lda #>(HR_GSW - 1)
        sta gb + 13
        lda #HR_GSH - 1
        sta gb + 14
        lda #$FF                ; AND $FF, XOR 0
        sta gb + 15
        stz gb + 16
        lda #$09                ; mode 1 (index 0 transparent), chained
        sta gb + 20
        jmp gput
        .a16
@no:    sep #$20
        .a8
        rts

; the torpedo (A8 X16)
gtorp:  stz gtn
        rep #$20                ; (A16 for the tax: B would come along)
        .a16
        lda f:G_TPS             ; SIZEP2: 0 / 2 normal (1 colour clock a bit), 1 double, 3 quadruple
        and #$0003
        tax
        sep #$20
        .a8
        lda gszs,x
        sta gsh
        lda f:G_TPH
        sta gh
        ldx #GS_ROWS - 1        ; P2's view rows
:       lda f:G_P2 + GS_ROW0,x
        sta grow,x
        dex
        bpl :-
        ldx #0
@run:   cpx #GS_ROWS
        bcs @done
        lda grow,x
        bne :+
        inx
        bra @run
:       sta gv
        stx gr0
@ext:   inx
        cpx #GS_ROWS
        bcs :+
        lda grow,x
        cmp gv
        beq @ext
:       stx gr1
        jsr gtrun
        ldx gr1
        bra @run
@done:  lda gtn                 ; drawn: this buffer's colour is the game's now (gsvbi writes it)
        beq :+
        lda f:G_TPC
        and #$FE                ; (GTIA has no colour bit 0)
        ldx gbuf
        sta tcol,x
:       rts

; one run of rows gr0..gr1 - 1 with byte gv: a fill per run of set bits (from bit 7 = the left)
gtrun:  stz gt
        lda gv
@b:     beq @x
        bmi @set
        inc gt
        asl a                   ; (last: @b tests its Z)
        bra @b
@set:   ldx gt
        stx gs0
@s2:    asl a
        inc gt
        bit #$80
        bne @s2
        pha
        rep #$20
        .a16
        lda gs0                 ; x = 2 * (HPOS + start << size) - HR_XLO
        and #$00FF
        ldx gsh
        beq :++
:       asl a
        dex
        bne :-
:       clc
        adc gh
        asl a
        sec
        sbc #HR_XLO
        sta gx
        lda gt                  ; w = 2 * (bits << size)
        sec
        sbc gs0
        and #$00FF
        ldx gsh
        beq :++
:       asl a
        dex
        bne :-
:       asl a
        sta gw
        jsr gclip
        bcs :+
        jsr gfill
:       sep #$20
        .a8
        pla
        bra @b
@x:     rts

; clip [gx, gx + gw) to the view's columns: C set = nothing left (A16)
        .a16
gclip:  lda gx
        bpl :+
        clc
        adc gw
        bmi @no
        beq @no
        sta gw
        stz gx
:       lda gx
        cmp #HR_W
        bcs @no
        clc
        adc gw
        cmp #HR_W + 1
        bcc :+
        lda #HR_W
        sec
        sbc gx
        sta gw
:       clc
        rts
@no:    sec
        rts

; a fill BCB: gx, gw, lines HR_FOFF + gr0 .. HR_FOFF + gr1 - 1, colour HR_TPPAL + gbuf (A16 in, A8 out)
gfill:  lda gr0
        and #$00FF
        clc
        adc #HR_FOFF
        sta gl
        jsr gdest
        sep #$20
        .a8
        stz gb + 0
        stz gb + 1
        stz gb + 2
        stz gb + 3
        stz gb + 4
        stz gb + 5
        lda gw
        dec a
        sta gb + 12
        lda gw + 1              ; (gw >= 2: no borrow)
        sta gb + 13
        lda gr1
        sec
        sbc gr0
        dec a
        sta gb + 14
        stz gb + 15             ; AND 0: constant source = XOR
        lda gbuf
        clc
        adc #HR_TPPAL
        sta gb + 16
        lda #$08                ; mode 0, chained
        sta gb + 20
        lda #1
        sta gtn
        jmp gput

; the destination: draw buffer gbuf + line gl * HR_STEP + gx (A16; the buffers start at a bank: genhr HB)
        .a16
gdest:  lda gl
        xba
        asl a                   ; (* 512: gl < 128)
        clc
        adc gx
        sta gb + 6
        ldx gbuf
        sep #$20
        .a8
        lda gbnk,x
        sta gb + 8
        lda #<HR_STEP
        sta gb + 9
        lda #>HR_STEP
        sta gb + 10
        lda #1
        sta gb + 11
        stz gb + 17
        stz gb + 18
        stz gb + 19
        rep #$20
        .a16
        rts

; gb into the list (when there is room). A8 X16.
        .a8
gput:   ldx gn
        cpx gmax
        bcs @r
        ldx goff
        ldy #0
:       lda gb,y
        sta f:WIN,x
        inx
        iny
        cpy #21
        bne :-
        stx goff
        rep #$20
        .a16
        inc gn
        sep #$20
        .a8
@r:     rts

; VBI (flight; after hr_calc): the torpedo's palette 1 entries HR_TPPAL + b = TAB[tcol[b]] when changed. A8 X16, DBR = this bank.
gsvbi:  ldy #0
@b:     lda tcol,y
        cmp tcw,y
        beq @n
        sta tcw,y
        lda #1
        sta f:VB_PSEL
        tya
        clc
        adc #HR_TPPAL
        sta f:VB_CSEL
        rep #$20
        .a16
        lda tcol,y
        and #$00FF
        tax
        sep #$20
        .a8
        lda f:TAB,x
        sta f:VB_CR
        lda f:TAB + 256,x
        sta f:VB_CG
        lda f:TAB + 512,x
        sta f:VB_CB
@n:     iny
        cpy #HR_NBUF
        bne @b
        rts

gszs:   .byte 0, 1, 0, 2        ; SIZEP2 & 3 -> shift (1, 2, 1, 4 colour clocks a bit)
gbnk:   .repeat HR_NBUF, i
        .byte ^(HR_HB0 + i * HR_HBSTEP)
        .endrepeat
.assert .loword(HR_HB0) = 0 && .loword(HR_HBSTEP) = 0, error, "gdest: the buffers start at a bank"
tcol:   .res HR_NBUF, $78       ; per buffer: the torpedo colour its last frame drew with
tcw:    .res HR_NBUF, $FF       ; ... the one written into its palette entry ($FF: none)
goff:   .word 0                 ; the offset of the next BCB in the window
gfirst: .word 0                 ; the tail's slot 0
gn:     .word 0                 ; BCBs written
gmax:   .word 0                 ; room
gbuf:   .word 0                 ; the draw buffer
gx:     .word 0
gw:     .word 0
gl:     .word 0
gh:     .word 0                 ; HPOSP2 (word: the high byte stays 0)
gsh:    .word 0                 ; size shift (word: used as X)
gv:     .byte 0
gt:     .word 0                 ; bit index (word: the high byte stays 0)
gs0:    .word 0
gr0:    .word 0                 ; run rows (words: used as X)
gr1:    .word 0
gtn:    .byte 0
gb:     .res 21
grow:   .res GS_ROWS

; ------------------------------------------------------------ odot
; The small 1x shapes, from the stubs (mkpatch.py) with the game's X and Y:
; the far turret's dot ($A5C3: one pixel at X, Y; colour 3) as a 2 x 2
; shaded dot, the ship's marker ($A6D7: the 4 pixels around X - 1, Y; colour
; 3, every frame while the ship waits) as a blinking green signal light
; (6 x 6; RTCLOK & $1F: 0-3 lit, 4-7 dim, else dark and nothing drawn,
; ODONE = 1); each 2x column clipped by the horizon as orec's, kept as a
; sprite of the set (ODONE = 1). Not taken (no slot or rows left): the
; game's 1x pixels (ODONE = 0). A16 X16 in, DBR = 0, D = 0.
odot:   CHK 3
        php
        phb
        phk
        plb
        sep #$20
        .a8
        rep #$10
        .i16
        lda #0
        sta f:ODONE
        xba                     ; B = 0
        lda #0
        xba
        lda f:HDRAW             ; this frame's set (as orec)
        cmp set
        beq :+
        sta set
        stz count
        stz used
:       lda count
        cmp #HR_NOBJ
        bcc :+
        jmp @no
:       rep #$20
        .a16
        lda f:OX
        and #$00FF
        sta sx0
        lda f:OY
        and #$00FF
        sta sl0
        lda f:OKIND
        and #$00FF
        bne @mk
        lda sx0                 ; the dot: column 2X, line 302 - 2Y, 2 x 2
        asl a
        sta sx0
        lda sl0
        asl a
        eor #$FFFF
        sec
        adc #HR_LOFF
        sta sl0
        lda #2
        sta sw
        sta sh
        lda #dotart
        bra @go
@mk:    sep #$20                ; the marker: its blink phase
        .a8
        lda f:RTCLOK
        and #$1F
        cmp #8
        bcc :+
        lda #1                  ; dark: done, nothing drawn
        sta f:ODONE
        jmp @no
:       cmp #4
        rep #$20
        .a16
        lda #mkart
        bcc :+
        lda #mkdim
:       sta sart
        lda sx0                 ; columns 2(X - 2).., lines
        dec a                   ; 302 - 2(Y + 1).., 6 x 6
        dec a
        asl a
        sta sx0
        lda sl0
        inc a
        asl a
        eor #$FFFF
        sec
        adc #HR_LOFF
        sta sl0
        lda #6
        sta sw
        sta sh
        lda sart
@go:    sta sart
        jsr srec
        bcs @no
        sep #$20
        .a8
        lda #1
        sta f:ODONE
@no:
        FBCHK ODONE                ; (debug build: the game draws it at 1x)
        plb
        plp
        rtl

; the sw x sh image sart at column sx0, line sl0 (signed) into the set,
; each column's lines from its horizon down hidden; C set: no rows left.
; A16 X16.
        .a16
srec:   stz w
        stz cmaxm
        stz ci
@c:     lda ci                  ; the columns in the view
        cmp sw
        bcs @cd
        clc
        adc sx0
        sta cx
        bmi @cn
        cmp #HR_XLO
        bcc @cn
        cmp #HR_XHI
        bcs @cd
        ldx w
        bne :+
        sta dx0                 ; the sprite's first column, its image column
        lda ci
        sta ilo
        lda cx
:       jsr hzsel               ; (A8 out: the dot by hzlim, the marker by hzmk)
        ldx w
        sta cmax,x
        cmp cmaxm
        bcc :+
        sta cmaxm
:       rep #$20
        .a16
        inc w
@cn:    inc ci
        bra @c
@cd:    lda w
        bne :+
@none:  clc                     ; nothing to show: taken
        rts
:       lda sl0                 ; lines max(sl0, TOPL) .. min(sl0 + sh, cmaxm) - 1
        bmi :+
        cmp #TOPL
        bcs :++
:       lda #TOPL
:       sta ln
        lda sl0
        clc
        adc sh
        bmi @none               ; all above the view (signed: cmaxm is not)
        cmp cmaxm
        bcc :+
        lda cmaxm
:       sec
        sbc ln
        beq @none
        bmi @none
        sta h
        sep #$20
        .a8
        lda used                ; rows left in the set?
        clc
        adc h
        bcs :+
        cmp #SETROWS + 1
        bcc :++
:       sec
        rts
:       rep #$20
        .a16
        lda set                 ; sprite address (as orec)
        and #$00FF
        tax
        lda #.loword(HR_OBSPR)
:       dex
        bmi :+
        clc
        adc #HR_OBSET
        bra :-
:       sta tmp
        lda used
        and #$00FF
        asl a
        asl a
        asl a
        asl a
        asl a
        asl a
        clc
        adc tmp
        sta va
        sta sva
        lda ln                  ; the image row of the first line, its column ilo
        sec
        sbc sl0
        tax
        lda sart
        clc
        adc ilo
:       dex
        bmi :+
        clc
        adc sw
        bra :-
:       sta abase
        lda ln
        sta dl0
        lda h
        sta rj                  ; rows to do
        sep #$20
        .a8
        lda #$78                ; MEMAC A on (the copy first: nmi816.inc)
        sta f:MCTLSH
        sta f:VB_MCTL
        lda #$FF
        sta curbk
        rep #$20
        .a16
@row:   lda abase
        sta @ld+1
        lda va
        and #$0FFF
        ora #.loword(WIN)
        sta @st+1
        lda va
        xba
        lsr a
        lsr a
        lsr a
        lsr a
        and #$000F
        ora #(^HR_OBSPR << 4) | $80
        sep #$20
        .a8
        cmp curbk
        beq :+
        sta curbk
        sta f:VB_MBANK
:       lda ln
        sta lnb
        ldx #0
@px:    lda lnb
        cmp cmax,x
        bcs @z
@ld:    lda a:$0000,x           ; (the image row)
        bra @st
@z:     lda #0
@st:    sta f:WIN,x             ; (the sprite row)
        inx
        cpx w
        bcc @px
        rep #$20
        .a16
        lda va
        clc
        adc #64
        sta va
        lda abase
        clc
        adc sw
        sta abase
        inc ln
        dec rj
        bne @row
        sep #$20
        .a8
        lda #0                  ; MEMAC off again
        sta f:MCTLSH
        sta f:VB_MCTL
        rep #$20
        .a16
        lda count               ; keep it for ofill (as orec)
        and #$00FF
        tax
        sep #$20
        .a8
        lda h
        sta s_h,x
        clc
        adc used
        sta used
        lda w
        sta s_w,x
        txa
        asl a
        tax
        rep #$20
        .a16
        lda sva
        sta s_src,x
        lda dl0                 ; dest offset = line * 512 + column - XLO
        xba
        asl a
        sta tmp
        lda dx0
        sec
        sbc #HR_XLO
        clc
        adc tmp
        sta s_dst,x
        lda dx0                 ; ... and the first line / column apart (ofill's SB parts)
        sec
        sbc #HR_XLO
        sta s_c,x
        lda dl0
        sta s_k,x
        sep #$20
        .a8
        inc count
        rep #$20
        .a16
        clc
        rts

; 2x column (A16) -> A8 = its line limit (overlay lines above it show; 0 .. HR_NV, hidden from there down; the
; ridge's own line and the window triangles' lines (HR_LINES..HR_NV - 1) count): column 2x from the private horizon PHZ
; (h, = the game's $260E above its floor $6B, but it goes on down to $5A; the top band: h up to HR_HTOP - 1, $FF above
; that) as v' = 2h - 181 (hr_iv), line HR_NV - v' = 344 - 2h; 2x + 1 from hires.s HZO (v' itself: HR_NV - v'). Before the
; frame's first hr_seg (HR_FIRST) HZO and PHZ are stale and nothing is drawn yet: no limit (HR_NV). X, Y lost.
hzlim:  lsr a
        tay                     ; Y = game column
        bcc @even
        sep #$20
        .a8
        lda f:HR_FIRST
        bne @full
        tyx
        lda #HR_NV
        sec
        sbc f:HZO,x             ; (v' <= HR_NV)
        bcs @r
        lda #0
@r:     rts
@even:  sep #$20
        lda f:HR_FIRST
        bne @full
        tyx
        lda f:PHZ,x
        rep #$20
        .a16
        and #$00FF
        asl a
        eor #$FFFF
        sec
        adc #HR_LOFF            ; 344 - 2h
        bmi @zero
        cmp #HR_NV + 1
        bcc @e8
        lda #HR_NV
@e8:    sep #$20
        .a8
        rts
@zero:  sep #$20
        lda #0
        rts
@full:  lda #HR_NV
        rts

; srec's limit (A16 = 2x column -> A8): the turret's dot (OKIND 0) by hzlim as before, the ship's marker (OKIND 1) by
; hzmk. X, Y lost.
        .a16
        .i16
hzsel:  tax
        lda f:OKIND
        and #$00FF
        bne :+
        txa
        jmp hzlim
:       txa                     ; (on into hzmk)

; The marker's limit as the terrain is filled at the frame's end (hr_fend's sky runs): column 2x down to
; max(E[x], min(HZO[x - 1], HZO[x])), column 2x + 1 down to max(HZO[x], min(E[x], E[x + 1])) (E = v' of the private
; horizon PHZ, hr_iv; HZO[$2B] = HR_NV left of the first column, init_hz; E[$D4] = HR_NV right of the last). hzlim
; takes a column's own horizon only: an odd column no ridge segment crossed (two ridges meeting there: HZO still 0, no
; limit) is filled as terrain by its even neighbours, and the 6 x 6 light showed through the hill in it. The same terms
; at plot time hold only the terrain drawn so far (in front: the landscape is drawn front to back), and every term
; only rises, so nothing that the frame's own fill shows is hidden. A16 in (2x column), A8 out = line limit
; (HR_NV - v'), as hzlim; before the frame's first hr_seg no limit (HR_NV). X, Y lost.
hzmk:   lsr a
        tax                     ; X = game column (C = odd, kept by tax)
        sep #$20
        .a8
        bcs @odd
        lda f:HR_FIRST
        bne @full
        lda f:HZO-1,x           ; column 2x: min(HZO[x - 1], HZO[x]) ...
        cmp f:HZO,x
        bcc :+
        lda f:HZO,x
:       sta hzv
        jsr hzev                ; ... or E[x], the higher
        cmp hzv
        bcs @lim
        lda hzv
        bra @lim
@odd:   lda f:HR_FIRST
        bne @full
        lda #HR_NV              ; column 2x + 1: min(E[x], E[x + 1]) (E[$D4]: HR_NV) ...
        cpx #$D3
        beq :+
        inx
        jsr hzev
        dex
:       sta hzv
        jsr hzev
        cmp hzv
        bcc :+
        lda hzv
:       cmp f:HZO,x             ; ... or HZO[x], the higher
        bcs @lim
        lda f:HZO,x
@lim:   sta hzv                 ; A = v' (0 .. HR_NV): limit HR_NV - v'
        lda #HR_NV
        sec
        sbc hzv
        bcs :+
        lda #0
:       rts
@full:  lda #HR_NV
        rts

; E[x] (X = game column) -> A8 = v' of PHZ[x] as hr_iv: 2h - 181 in 0 .. HR_NV ($FF: HR_NV). X, Y kept. A8 in and out.
        .a8
hzev:   lda f:PHZ,x
        rep #$20
        .a16
        and #$00FF
        asl a
        sec
        sbc #181
        bpl :+
        lda #0
:       cmp #HR_NV + 1
        bcc :+
        lda #HR_NV
:       sep #$20
        .a8
        rts
        .a16

; the shapes (palette 1: objs.py entries)
dotart: .byte OB_PAL + 10, OB_PAL + 9   ; turret shades +3, 0, -3
        .byte OB_PAL + 9, OB_PAL + 8
mkart:  .byte 0, LT_O, LT_G, LT_G, LT_O, 0   ; the signal light, lit
        .byte LT_O, LT_G, LT_C, LT_C, LT_G, LT_O
        .byte LT_G, LT_C, LT_W, LT_W, LT_C, LT_G
        .byte LT_G, LT_C, LT_W, LT_W, LT_C, LT_G
        .byte LT_O, LT_G, LT_C, LT_C, LT_G, LT_O
        .byte 0, LT_O, LT_G, LT_G, LT_O, 0
mkdim:  .byte 0, 0, 0, 0, 0, 0                  ; ... fading
        .byte 0, 0, LT_O, LT_O, 0, 0
        .byte 0, LT_O, LT_G, LT_G, LT_O, 0
        .byte 0, LT_O, LT_G, LT_G, LT_O, 0
        .byte 0, 0, LT_O, LT_O, 0, 0
        .byte 0, 0, 0, 0, 0, 0

; ------------------------------------------------------------ ofill
; In: A16/X16, A = the list's 4K bank (VB_MBANK value, in the window), X =
; the offset in the window after the sky runs, MEMAC on. Writes one
; BCB per kept sprite there (transparent copy, chained), then the beam's two
; (its box from the layer, transparent; the box cleared) or one clearing the
; whole layer when it is dirty; as many as the 4K list has room for (the
; tail's HR_TAILN BCBs follow; the beam first). Out: X = past them, A = how
; many. DBR, D, P kept.
        .a16
        .i16
ofill:  CHK 4
        php
        phb
        phk
        plb
        sta lbk
        stx bofs
        sep #$20
        .a8
        jsr pal
        jsr bgap
        stz nout
        jsr sbinit
        rep #$20
        .a16
        lda #4096               ; room: whole BCBs left in the 4K list - the tail
        sec
        sbc bofs
        ldx #0
:       cmp #21
        bcc :+
        sbc #21
        inx
        bra :-
:       txa
        sec
        sbc #HR_TAILN + HR_GSN  ; (B4: gsfill's BCBs follow the tail)
        bcs :+
        lda #0
:       sta room
        lda f:HDRAW             ; the draw buffer's address
        and #$00FF
        asl a
        tax
        lda hb_lo,x             ; (the dests below are offsets from line 0 of the screen: overlay lines)
        sta hbl
        lda hb_hi,x
        sta hbh
        sep #$20
        .a8
        stz pc_rsv              ; the last beam's slot clear (emitpend): one BCB reserved
        lda pc_on
        beq :+
        lda room
        beq :+
        dec room
        lda #1
        sta pc_rsv
:       stz bneed               ; the beam's BCBs
        lda bclrq
        beq :+
        lda #1                  ; the whole layer cleared
        bra @bres
:       lda bn
        beq @bend
        lda f:HDRAW
        cmp bset
        bne @blost              ; (not this frame's)
        lda #2
@bres:  cmp room
        beq :+
        bcs @blost
:       sta bneed
        lda room
        sec
        sbc bneed
        sta room
        bra @bend
@blost: stz bneed                ; no room (or not this frame's): not drawn
@bend:  lda count
        bne :+
        jmp @beam
:       lda f:HDRAW
        cmp set
        beq :+
        jmp @x0
:       ldy #0                  ; Y = slot
@lp:    tya
        cmp count
        bcc :+
        jmp @done
:       cmp room
        bcc :+
        jmp @done
:       rep #$20
        .a16
        tya
        asl a
        tax
        lda s_k,x               ; wholly below the main buffer (the window triangles only): no BCB here
        cmp #HR_LINES
        bcc :+
        sep #$20
        .a8
        iny
        jmp @lp
        .a16
:       ldx bofs
        tya
        asl a
        phy
        tay
        lda s_src,y             ; source (bank ^HR_OBSPR), step y 64, x 1
        sta f:WIN+0,x
        lda #64
        sta f:WIN+3,x
        lda s_dst,y             ; dest = the buffer + offset, step y STEP, x 1
        clc
        adc hbl
        sta f:WIN+6,x
        sep #$20
        .a8
        lda hbh
        adc #0
        sta f:WIN+8,x
        lda #^HR_OBSPR
        sta f:WIN+2,x
        lda #1
        sta f:WIN+5,x
        sta f:WIN+11,x
        lda #<HR_STEP
        sta f:WIN+9,x
        lda #>HR_STEP
        sta f:WIN+10,x
        ply
        lda s_w,y               ; width - 1, height - 1
        dec a
        sta f:WIN+12,x
        lda #0
        sta f:WIN+13,x
        sta f:WIN+16,x          ; XOR, collision, zoom, pattern: 0
        sta f:WIN+17,x
        sta f:WIN+18,x
        sta f:WIN+19,x
        rep #$20                ; the lines left in the main buffer (HR_LINES - first line) at most
        .a16
        tya
        asl a
        tax
        lda #HR_LINES
        sec
        sbc s_k,x
        sep #$20
        .a8
        ldx bofs
        cmp s_h,y
        bcc :+
        lda s_h,y
:       dec a
        sta f:WIN+14,x
        lda #$FF                ; AND
        sta f:WIN+15,x
        lda #$09                ; mode 1 (transparent), chained
        sta f:WIN+20,x
        rep #$21
        .a16
        lda bofs
        adc #21
        sta bofs
        sep #$20
        .a8
        iny
        inc nout                ; (BCBs written: sprites wholly in SB write none)
        jmp @lp
@done:  jsr osb                 ; the parts in the window triangles (SB)
@x0:    stz count
        stz used
@beam:  jsr emitpend            ; the last beam's slot clear (its copies are done), before this frame's beam is recorded
        lda bneed
        bne :+
        jmp @x
:       rep #$20
        .a16
        and #$00FF
        cmp #2
        beq @bbox
        lda #.loword(HR_BMLAY)  ; dirty: both slots cleared (256 x 128)
        sta src_lo
        lda #^HR_BMLAY
        sta src_bk
        lda #256
        sta ssy
        lda #1
        sta ssx
        lda #255
        sta wm1
        lda #2 * BM_SLOT / 256 - 1
        sta hm1
        jsr bclr
        sep #$20
        .a8
        stz bdirty
        stz bclrq
        jmp @x
        .a16
@bbox:  lda bset                ; the beam into the frame's slot
        and #$0001
        beq :+
        lda #BM_SLOT
:       sta bslot
        sep #$20                ; the slot's clear (in the list of the frame after its beam) must be done: the blitter idle
        .a8
        ldx #0
:       lda f:VB_BLIT
        beq :+
        dex
        bne :-
:       rep #$20
        .a16
        sep #$20
        .a8
        lda #$FF
        sta curbk
        rep #$20
        .a16
        jsr bdraw
        sep #$20                ; the window back on the list
        .a8
        lda lbk
        sta f:VB_MBANK
        rep #$20
        .a16
        lda bslot               ; the slot: rows (line step bsw) or columns
        clc                     ; (column step bsh)
        adc #.loword(HR_BMLAY)
        sta src_lo
        lda #^HR_BMLAY
        adc #0
        sta src_bk
        lda bsw
        sta ssy
        lda #1
        sta ssx
        bit s_mode
        bpl :+
        sta ssy
        lda bsh
        sta ssx
:       lda bminl               ; the part in the frame (lines below HR_LINES are SB's: beamsb)
        cmp #HR_LINES
        bcs @nomain
        lda bmaxc
        sec
        sbc bminc
        sta wm1
        lda bmaxl
        cmp #HR_LINES
        bcc :+
        lda #HR_LINES - 1
:       sec
        sbc bminl
        sta hm1
        lda bminl               ; in the frame: line * STEP + column - XLO
        xba
        asl a
        clc
        adc bminc
        sec
        sbc #HR_XLO
        clc
        adc hbl
        sta dst_lo
        lda hbh
        adc #0
        sta dst_bk
        jsr bcopy
@nomain:
        lda bmaxc               ; its clear, in the list of the next frame (emitpend): the SB job (and the frame's own list)
        sec                     ; have read the slot by then
        sbc bminc
        sta pc_wm1
        lda bmaxl
        sec
        sbc bminl
        sta pc_hm1
        lda ssy
        sta pc_ssy
        lda ssx
        sta pc_ssx
        lda src_lo
        sta pc_lo
        lda src_bk
        sta pc_bk
        lda #1
        sta pc_on
        lda bmaxl
        cmp #HR_LINES
        bcs @sbpart
        jmp @x                  ; (no triangle lines)
@sbpart:
        jsr beamsb              ; the triangles' part in the SB list (after the sky)
        jmp @x
@x:     sep #$20
        .a8
        jsr sbfin
        stz bn
        rep #$30
        .a16
        lda nout
        and #$00FF
        ldx bofs
        plb
        plp
        rtl

; The parts of the kept sprites below the main buffer (overlay lines HR_LINES .. HR_NV - 1: the dashboard's window
; triangles) as transparent copies into SB of this draw buffer (genhr.py: 41 lines of 256 bytes, the left part at its
; column x < HR_SBXL, the right one from HR_SBXR at x - HR_SBXSH; the dashboard's middle is not drawn): BCBs appended to
; the SB sky list (hires.s sbsky, VRAM HR_SBSKYL, offset sbo), which the job sbp starts after the frame end, so the sprites
; come after the sky and the horizon-clipped ridge pixels (the CPU's) are under them. Each sprite makes up to two (the left
; and the right part). A8 X16 in and out; the window's bank is put back (lbk).
        .a8
osb:    rep #$20
        .a16
        lda #^HR_OBSPR          ; the sprites' source: the object set, 64 a line, 1 a column
        sta q_sb
        lda #64
        sta q_sy
        lda #$0100
        sta q_sxw
        sep #$20
        .a8
        ldy #0                  ; Y = slot
@s:     tya
        cmp count
        bcc :+
        jmp @end
:       rep #$20
        .a16
        tya
        asl a
        tax                     ; X = 2 * slot
        lda s_h,y
        and #$00FF
        sta q_h
        lda s_k,x
        sta q_k
        clc
        adc q_h
        sta q_e                 ; the last line + 1
        cmp #HR_LINES + 1
        bcs :+
        jmp @next               ; (all in the main buffer)
:       lda q_k
        cmp #HR_LINES
        bcs :+
        lda #HR_LINES
:       sta q_r0                ; the first line of the part
        sec
        sbc q_k
        xba                     ; (< 256) * 256 / 4 = rows skipped * 64
        and #$FF00
        lsr a
        lsr a
        clc
        adc s_src,x
        sta q_src
        lda q_e
        sec
        sbc q_r0
        sta q_rows
        lda q_r0
        sec
        sbc #HR_LINES
        xba
        and #$FF00              ; its line in SB * 256
        phx
        pha
        lda f:HDRAW
        and #$00FF
        asl a
        tax
        pla
        clc
        adc sbtab,x
        sta q_dst
        plx
        lda s_c,x
        sta q_c0
        lda s_w,y
        and #$00FF
        clc
        adc q_c0
        sta q_c1                ; the end column (exclusive)
        lda q_c0                ; the left part: [c0, min(c1, HR_SBXL))
        cmp #HR_SBXL
        bcs @right
        lda q_c1
        cmp #HR_SBXL
        bcc :+
        lda #HR_SBXL
:       sec
        sbc q_c0
        sta q_w
        lda q_src
        sta q_s
        lda q_dst
        clc
        adc q_c0
        sta q_d
        jsr sbbcb
@right: lda q_c1                ; the right part: [max(c0, HR_SBXR), c1) at x - HR_SBXSH
        cmp #HR_SBXR + 1
        bcc @next
        lda q_c0
        cmp #HR_SBXR
        bcs :+
        lda #HR_SBXR
:       sta q_cs
        lda q_c1
        sec
        sbc q_cs
        sta q_w
        lda q_cs
        sec
        sbc q_c0
        clc
        adc q_src
        sta q_s
        lda q_dst
        clc
        adc q_cs
        sec
        sbc #HR_SBXSH
        sta q_d
        jsr sbbcb
@next:  sep #$20
        .a8
        iny
        jmp @s
@end:   rts

; the SB list's start (ofill, A8 X16 in and out): our BCBs go after the sky's (sbo) ...
sbinit: stz sbn
        rep #$20
        .a16
        lda f:HR_SBO
        sta sbx
        sep #$20
        .a8
        rts

; ... and their end (A8 X16 in and out): the sky list's last BCB chains on to the first of ours, ours ends the list, the
; job sbp starts it (hires.s jobs).
sbfin:  lda sbn
        bne :+
        rts
:       lda #HR_SBSKYBK
        sta f:VB_MBANK
        rep #$20
        .a16
        lda f:HR_SBO
        beq :+
        tax
        sep #$20
        .a8
        lda #$08
        sta f:WIN - 1,x
        rep #$20
        .a16
:       ldx sbx
        sep #$20
        .a8
        lda f:WIN - 1,x         ; (the last BCB: not chained)
        and #$F7
        sta f:WIN - 1,x
        rep #$20
        .a16
        txa
        sta f:HR_SBO
        sep #$20
        .a8
        lda #1
        sta f:HR_SBP
        lda lbk
        sta f:VB_MBANK
        rts

; one BCB of the SB list: the sprite q_s (q_w columns, q_rows lines, step 64) copied (transparent) to SB offset q_d (step
; 256) at sbx; the list holds 4K. A16 X16.
        .a16
sbbcb:  ldx sbx
        cpx #4096 - 20
        bcc :+
        rts
:       sep #$20
        .a8
        lda #HR_SBSKYBK
        sta f:VB_MBANK
        rep #$20
        .a16
        lda q_s
        sta f:WIN + 0,x
        lda q_sy                ; the source bank, its line step (low byte; the high byte is the next store's)
        xba
        and #$FF00
        ora q_sb
        sta f:WIN + 2,x
        lda q_sy                ; (+ 4: high byte of the step) the source x step
        xba
        and #$00FF
        ora q_sxw
        sta f:WIN + 4,x
        lda q_d
        sta f:WIN + 6,x
        lda #HR_SBHI            ; the dest bank, step 256: (+ 9 = 0) + 10 = 1, x step 1
        sta f:WIN + 8,x
        lda #$0101
        sta f:WIN + 10,x
        lda q_w
        dec a
        sta f:WIN + 12,x        ; width - 1 (9 bits)
        lda q_rows
        dec a
        and #$00FF
        ora #$FF00              ; height - 1, AND $FF
        sta f:WIN + 14,x
        lda #0                  ; XOR, collision, zoom, pattern
        sta f:WIN + 16,x
        sta f:WIN + 18,x
        sep #$20
        .a8
        lda #$09                ; mode 1 (transparent), chained
        sta f:WIN + 20,x
        rep #$20
        .a16
        txa
        clc
        adc #21
        sta sbx
        inc sbn
        sep #$20
        .a8
        lda lbk                 ; the main list's window back
        sta f:VB_MBANK
        rep #$20
        .a16
        rts

sbtab:  .repeat HR_NBUF, i      ; SB of each draw buffer: the offset in bank HR_SBHI
        .word i * HR_SBSIZE
        .endrepeat

; The clear of the last beam's slot (pc_*, recorded when it was drawn), as a BCB at bofs of this frame's list: the frame's list
; and the SB job that read the slot ran before it. A8 X16 in and out.
        .a8
emitpend:
        lda pc_rsv
        bne :+
        rts
:       stz pc_rsv
        rep #$20
        .a16
        lda pc_lo
        sta src_lo
        lda pc_bk
        sta src_bk
        lda pc_ssy
        sta ssy
        lda pc_ssx
        sta ssx
        lda pc_wm1
        sta wm1
        lda pc_hm1
        sta hm1
        jsr bclr
        sep #$20
        .a8
        stz pc_on
        rts

; The beam's part in the window triangles (lines HR_LINES .. bmaxl of the box): transparent copies of the slot's rows
; into SB[HDRAW] (left part at x < HR_SBXL, right part from HR_SBXR at x - HR_SBXSH), then the clear of the slot, all in
; the SB list (sbx). The slot is not cleared by a list (the SB job and the frame's list run in no fixed order): the
; next use of its parity, two frames later, clears it (slotclr). The slot's source steps are ssy / ssx as for the
; frame's copy (set by the caller together with src_lo / src_bk). A16 X16.
        .a16
beamsb: lda sbx                 ; room for two BCBs and the clear
        cmp #4096 - 20 - 3 * 21
        bcc :+
        lda #1                  ; no room: not drawn, the slots cleared with the next frame's
        sta bdirty
        rts
:       lda bminl
        cmp #HR_LINES
        bcs :+
        lda #HR_LINES
:       sta q_r0                ; the first line of the part
        lda bmaxl
        sec
        sbc q_r0
        inc a
        sta q_rows
        lda q_r0
        sec
        sbc #HR_LINES
        xba
        and #$FF00              ; its line in SB * 256
        pha
        lda f:HDRAW
        and #$00FF
        asl a
        tax
        pla
        clc
        adc sbtab,x
        sta q_dst
        lda bminc
        sec
        sbc #HR_XLO
        sta q_c0
        lda bmaxc
        sec
        sbc #HR_XLO
        inc a
        sta q_c1                ; the end column (exclusive)
        lda ssy                 ; the slot's steps
        sta q_sy
        lda ssx
        xba
        and #$FF00
        sta q_sxw
        lda #^HR_BMLAY
        sta q_sb
        lda q_r0                ; the source of (line r0, the box's first column): (r0 - bminl) lines down the slot
        sec
        sbc bminl
        sta mq
        lda ssy                 ; (a row slot: bsw a line; a column slot: 1)
        sta mp
        jsr mul
        clc
        adc src_lo
        sta q_src
        lda q_c0                ; the left part: [c0, min(c1, HR_SBXL))
        cmp #HR_SBXL
        bcs @right
        lda q_c1
        cmp #HR_SBXL
        bcc :+
        lda #HR_SBXL
:       sec
        sbc q_c0
        sta q_w
        lda q_src
        sta q_s
        lda q_dst
        clc
        adc q_c0
        sta q_d
        jsr sbbcb
@right: lda q_c1                ; the right part: [max(c0, HR_SBXR), c1) at x - HR_SBXSH
        cmp #HR_SBXR + 1
        bcc @clr
        lda q_c0
        cmp #HR_SBXR
        bcs :+
        lda #HR_SBXR
:       sta q_cs
        lda q_c1
        sec
        sbc q_cs
        sta q_w
        lda q_cs                ; (a column slot: bsh a column; a row slot: 1)
        sec
        sbc q_c0
        sta mq
        lda ssx
        and #$00FF
        sta mp
        jsr mul
        clc
        adc q_src
        sta q_s
        lda q_dst
        clc
        adc q_cs
        sec
        sbc #HR_SBXSH
        sta q_d
        jsr sbbcb
@clr:   rts

; the beam's BCBs at bofs (then bofs + 21, nout + 1): the slot (src_lo,
; src_bk, steps ssy, ssx) copied into the frame (transparent), or cleared
; (AND 0, mode 0). A16 X16.
        .a16
bcopy:  ldx bofs
        lda src_lo
        sta f:WIN+0,x
        lda ssy
        sta f:WIN+3,x
        lda dst_lo
        sta f:WIN+6,x
        lda #HR_STEP
        sta f:WIN+9,x
        sep #$20
        .a8
        lda dst_bk
        sta f:WIN+8,x
        lda #1
        sta f:WIN+11,x
        lda #$FF                ; AND $FF, mode 1 (transparent), chained
        sta f:WIN+15,x
        lda #$09
        bra bfin
        .a16
bclr:   ldx bofs
        lda src_lo
        sta f:WIN+0,x
        sta f:WIN+6,x
        lda ssy
        sta f:WIN+3,x
        sta f:WIN+9,x
        sep #$20
        .a8
        lda src_bk
        sta f:WIN+8,x
        lda ssx
        sta f:WIN+11,x
        lda #0
        sta f:WIN+15,x
        lda #$08                ; mode 0, chained
bfin:   sta f:WIN+20,x
        lda src_bk
        sta f:WIN+2,x
        lda ssx
        sta f:WIN+5,x
        lda wm1                 ; width - 1 (9 bits), height - 1
        sta f:WIN+12,x
        lda wm1+1
        sta f:WIN+13,x
        lda hm1
        sta f:WIN+14,x
        lda #0                  ; XOR, collision, zoom, pattern
        sta f:WIN+16,x
        sta f:WIN+17,x
        sta f:WIN+18,x
        sta f:WIN+19,x
        rep #$21
        .a16
        lda bofs
        adc #21
        sta bofs
        inc nout
        rts

hb_lo:  .repeat HR_NBUF, i
        .word .loword(HR_HB0 + i * HR_HBSTEP)
        .endrepeat
hb_hi:  .repeat HR_NBUF, i
        .word ^(HR_HB0 + i * HR_HBSTEP)
        .endrepeat

; ------------------------------------------------------------ palette
; palette 1 entries OB_PAL + 0..21 (objs.py; 16, 17: the beam; 18-21: the light) from $DA / $DB, when they
; changed (and not near the VBI). A8, X16.
        .a8
pal:    lda f:G_PF1
        cmp lpf1
        bne :+
        lda f:G_PF2
        cmp lpf2
        bne :+
        lda palok
        beq :+
        rts
:       lda f:VCOUNT
        cmp #PALVC
        bcc :+
        rts
:
.ifdef FLASHQ
; (SPEED1 FLASHQ, analysis/speed/SPEED1-notes.md) palette 1's 22 entries first, then their palette-2 mirrors (before: both per
; entry), so snd.s pqd writes each run with one PSEL and one CSEL (CSEL advances by itself): 137 register writes instead of
; 221, pqd ~7.2 lines instead of ~8.9 in a flash VBI. The same values in the same entries, still all 44 in one queue fill
; (one VBI drains them: PQ_BUDGET 256), queued at the same moment as before. (Putting the fill off while hr_calc is pending
; was tried and dropped: this routine is not called every frame, so the objects' colours waited up to ~115 frames.)
        ldx #0                  ; the 22 colours (as below)
@fe:    lda psrc,x
        beq @f1
        cmp #1
        beq @f2
        bra @fc
@f1:    lda f:G_PF1
        bra @fl
@f2:    lda f:G_PF2
@fl:    pha
        and #$0F
        clc
        adc pdel,x
        bpl :+
        lda #0
:       cmp #$10
        bcc :+
        lda #$0F
:       sta tmp
        pla
        and #$F0
        ora tmp
@fc:    sta pcol,x
        inx
        cpx #22
        bne @fe
        lda #1                  ; palette 1 from OB_PAL, then palette 2 from OB_PAL + 128 (PV_CB advances PV_CSEL)
        sta f:PV_PSEL
        lda #OB_PAL
        jsr @fw
        lda #2
        sta f:PV_PSEL
        lda #OB_PAL + 128
        jsr @fw
        lda #1
        sta f:PV_PSEL
        bra @fd
@fw:    sta f:PV_CSEL
        ldx #0
:       phx
        lda pcol,x
        rep #$20
        .a16
        and #$00FF
        tax
        sep #$20
        .a8
        lda f:TAB,x
        sta f:PV_CR
        lda f:TAB+256,x
        sta f:PV_CG
        lda f:TAB+512,x
        jsl PV_CB
        plx
        inx
        cpx #22
        bne :-
        rts
@fd:    lda f:G_PF1
        sta lpf1
        lda f:G_PF2
        sta lpf2
        lda #1
        sta palok
        rts
pcol:   .res 22                 ; the entries' colours
.else
        lda #1
        sta f:PV_PSEL
        ldx #0
@e:     txa
        clc
        adc #OB_PAL
        sta f:PV_CSEL
        lda psrc,x              ; 0: $DA, 1: $DB, else the colour itself
        beq @p1
        cmp #1
        beq @p2
        bra @c
@p1:    lda f:G_PF1
        bra @l
@p2:    lda f:G_PF2
@l:     pha                     ; luminance + pdel (signed), 0..15
        and #$0F
        clc
        adc pdel,x
        bpl :+
        lda #0
:       cmp #$10
        bcc :+
        lda #$0F
:       sta tmp
        pla
        and #$F0
        ora tmp
@c:     phx
        rep #$20
        .a16
        and #$00FF
        tax
        sep #$20
        .a8
        lda f:TAB,x
        sta f:PV_CR
        lda f:TAB+256,x
        sta f:PV_CG
        lda f:TAB+512,x
        jsl PV_CB
        lda #2                  ; the same colour in palette 2 at + 128: the window triangles (SB is copied into
        sta f:PV_PSEL           ; the dashboard through XOR $80, so index i shows as palette 2's entry i + 128;
        lda 1,s                 ; the objects drawn into SB, osb). Palette 2's 224..245 are free in flight (HUD_AMBER 232 /
        clc                     ; HUD_SHADOW 236 are rewritten by every tube / bay VBI, panel.s pphp)
        adc #OB_PAL + 128
        sta f:PV_CSEL
        lda f:TAB,x
        sta f:PV_CR
        lda f:TAB+256,x
        sta f:PV_CG
        lda f:TAB+512,x
        jsl PV_CB
        lda #1
        sta f:PV_PSEL
        plx
        inx
        cpx #22
        beq :+
        jmp @e
:
        lda f:G_PF1
        sta lpf1
        lda f:G_PF2
        sta lpf2
        lda #1
        sta palok
@r:     rts
.endif

; per entry (objs.py): source and luminance change
psrc:   .byte 0, 0, 0, 0, 0, $84, $8C           ; ship
        .byte 1, 1, 1, 1, 1                     ; turret
        .byte 0, 0, 1, 1                        ; explosions
        .byte 1, 1                              ; beam, its edges
        .byte $AE, $BA, $B6, $B2                ; signal light
pdel:   .byte 2, 0, 4, 6, <-2, 0, 0
        .byte <-6, <-3, 0, 3, 6
        .byte 2, 8, 2, 8
        .byte 0, <-4
        .byte 0, 0, 0, 0

artofs: .repeat OB_NART, i
        .word ob_art + i * OB_W * OB_H
        .endrepeat

; ------------------------------------------------------------ variables
lcol:   .byte $FF, $FF, $FF         ; ovbi: the landscape colours $DA, $DC, $DD seen
fn:     .word 0                 ; oflush: pixels recorded
fb2:    .word 0                 ; the 1x buffer (0, 2: hsx / X $03, $33)
flast:  .word 0                 ; the last byte noted
fe:     .word 0                 ; oclr: the list's end
dn:     .word 0, 0              ; bytes noted per buffer
need:   .word 1, 1              ; per buffer: its next clear is the game's
lclr:   .byte 0                 ; RTCLOK at the last clear
dlb:    .word clst0, clst1
clst0:  .res DL_N * 2           ; the bytes' addresses per buffer
clst1:  .res DL_N * 2
set:    .byte $FF               ; the draw buffer of the kept sprites
count:  .byte 0                 ; sprites kept this frame
used:   .word 0                 ; sprite rows used in the set (high byte 0)
art:    .word 0
step:   .word 0
tmp:    .word 0
x0:     .word 0
l0:     .word 0
ci:     .word 0
cx:     .word 0
acc:    .word 0
w:      .word 0
h:      .word 0
rj:     .word 0
ln:     .word 0
lnb:    .byte 0
lim:    .word 0
cmaxm:  .word 0
dx0:    .word 0
dl0:    .word 0
va:     .word 0
sva:    .word 0
abase:  .word 0
curbk:  .byte 0
bofs:   .word 0
sbx:    .word 0                 ; osb: the offset of the next BCB in the SB list
pc_rsv: .byte 0                 ; ... its BCB is reserved in this frame's list
pc_on:  .word 0                 ; the last beam's slot clear is still to be listed (emitpend) ...
pc_lo:  .word 0                 ; ... the slot, its steps, the box
pc_bk:  .word 0
pc_ssy: .word 0
pc_ssx: .word 0
pc_wm1: .word 0
pc_hm1: .word 0
q_sb:   .word 0                 ; sbbcb: the source bank, line step, column step * 256
q_sy:   .word 0
q_sxw:  .word 0
sbn:    .word 0                 ; ... BCBs written
q_h:    .word 0                 ; ... the sprite's rows, first line, end line, the part's first line
q_k:    .word 0
q_e:    .word 0
q_r0:   .word 0
q_src:  .word 0                 ; ... source / dest of its first line, rows, first / end column
q_dst:  .word 0
q_rows: .word 0
q_c0:   .word 0
q_c1:   .word 0
q_cs:   .word 0
q_w:    .word 0                 ; ... a part's width, source, dest
q_s:    .word 0
q_d:    .word 0
ocol:   .byte 0                 ; orec: the colour and mirror (the game's, or ohid's)
omir:   .byte 0
hzv:    .byte 0                 ; hzmk: a v' kept
nout:   .word 0                 ; BCBs written by ofill
room:   .word 0
hbl:    .word 0                 ; the draw buffer's address
hbh:    .word 0
sx0:    .word 0                 ; srec: column, line, size, image, its first column
sl0:    .word 0
sw:     .word 0
sh:     .word 0
sart:   .word 0
ilo:    .word 0
lpf1:   .byte 0
lpf2:   .byte 0
palok:  .byte 0
csrc:   .res 72                 ; per sprite column: source column
cmax:   .res 72                 ; ... first line hidden by the horizon
s_src:  .res 2 * HR_NOBJ        ; per kept sprite: VRAM address (low 16)
s_dst:  .res 2 * HR_NOBJ        ; ... offset in the buffer
s_c:    .res 2 * HR_NOBJ        ; ... first column (from HR_XLO)
s_k:    .res 2 * HR_NOBJ        ; ... first line (overlay line, 0..HR_NV - 1)
s_w:    .res HR_NOBJ
s_h:    .res HR_NOBJ
; beam (brec, bbox, bdraw, ofill)
bset:   .byte $FF               ; the draw buffer of the kept beam
bn:     .byte 0                 ; a beam kept for it (ofill draws it)
bdirty: .byte 1                 ; the slots may hold other data (bgap) ...
bclrq:  .byte 0                 ; ... and a beam came: ofill clears them
lastclk: .byte 0                ; RTCLOK at the last brec / ofill
bneed:  .word 0                 ; ofill: the beam's BCBs this frame
bedge:  .byte 0
s_wa:   .word 0                 ; the game's beam state at the call
s_g:    .word 0
s_mode: .word 0                 ; bit 15: $A878
s_sl:   .word 0
s_xa:   .word 0
s_ya:   .word 0
s_dy:   .word 0
bminl:  .word 0                 ; the box (lines, columns; inclusive)
bmaxl:  .word 0
bminc:  .word 0
bmaxc:  .word 0
bsw:    .word 0                 ; ... width, height
bsh:    .word 0
bslot:  .word 0                 ; the slot's offset from HR_BMLAY
boff:   .word 0                 ; bdraw: the line's / column's offset in the slot
bw:     .word 0                 ; 2 x width 8.8
bs:     .word 0                 ; x step ($A825) / row step ($A878), 8.8
bs2:    .word 0                 ; ... half of it
bx:     .word 0
by:     .word 0
bl:     .word 0
bh:     .word 0                 ; half 0 / 1
bdir:   .word 0                 ; $8000: $A878 to the left
bcnt:   .word 0
tmp2:   .word 0
tmp3:   .word 0
tmp4:   .word 0
tmp5:   .word 0
rc:     .word 0                 ; a run: start (column or line), count
rn:     .word 0
clo:    .word 0                 ; clipr
chi:    .word 0
mq:     .word 0                 ; mul
mp:     .word 0
lbk:    .word 0                 ; ofill: the list's MEMAC bank
src_lo: .word 0                 ; ofill: the beam's BCB fields
src_bk: .word 0
ssy:    .word 0
ssx:    .word 0
dst_lo: .word 0
dst_bk: .word 0
wm1:    .word 0
hm1:    .word 0

        .ifdef TRIP
; ------------------------------------------------------------ tripwire
; TRIP record at $01EF10 (bank 1; the kit uses $01EF00-0F):
;  +0 'T' ($54)  +1 site id  +2 RTCLOK low  +3,+4 VRAM offset (word)
;  +5 byte found  +6 byte expected  +7 MEMAC control, +8 MCTLSH, +9 bank
;  (all three as found at tchk entry)  +10,+11 hook0 chain ($0483/4)
; In: A8 = site id (CHK). Out: everything kept (CHK saves P and A). No D,
; no statics (the VBI may nest into a main-code check): locals on the stack.
TRECORD = $01EF10
        .macro TBLK lo, n
        .local lp, ok
        ldx #lo+n-1
lp:     lda f:WIN,x
        cmp tref,x
        beq ok
        jmp tmis
ok:     dex
        cpx #(lo-1) & $FFFF
        bne lp
        .endmacro

        .a8
        .i16
tchk:   sei
        pha                     ; id            (s+10 below)
        rep #$10
        phx                     ; +8,+9
        phy                     ; +6,+7
        phb                     ; +5
        phk
        plb
        lda f:MCTLSH
        pha                     ; +4
        lda f:VB_MCTLR
        pha                     ; +3
        lda f:VB_MBANK
        pha                     ; +2
        lda #0
        pha                     ; +1 retries
tset:   lda #$78
        sta f:MCTLSH
        sta f:VB_MCTL
        lda #$80
        sta f:VB_MBANK
tcmp:   TBLK $000, 42
        TBLK $040, 42
        TBLK $080, 42
        TBLK $0C0, 42
        TBLK $100, 122
        lda 2,s                 ; MEMAC as found
        sta f:VB_MBANK
        lda 4,s
        sta f:MCTLSH
        lda 3,s
        sta f:VB_MCTL
        pla
        pla
        pla
        pla
        plb
        ply
        plx
        pla
        rts

; X = offset, A = byte found: look again with the bank re-selected (an
; interrupt may have moved it under a main-code check)
tmis:   lda #$78
        sta f:MCTLSH
        sta f:VB_MCTL
        lda #$80
        sta f:VB_MBANK
        lda f:WIN,x
        cmp tref,x
        bne trip
        lda 1,s                 ; a flicker: again, a few times, then trip
        inc a
        sta 1,s
        cmp #4
        bcs trip
        jmp tcmp
trip:   sta f:TRECORD + 5
        lda tref,x
        sta f:TRECORD + 6
        lda #$54
        sta f:TRECORD
        lda 10,s
        sta f:TRECORD + 1
        lda f:RTCLOK
        sta f:TRECORD + 2
        rep #$20
        txa
        sta f:TRECORD + 3
        sep #$20
        lda 3,s
        sta f:TRECORD + 7
        lda 4,s
        sta f:TRECORD + 8
        lda 2,s
        sta f:TRECORD + 9
        lda f:H0_CHAIN
        sta f:TRECORD + 10
        lda f:H0_CHAIN + 1
        sta f:TRECORD + 11
tfreeze:
        lda #0
        sta f:$00D40E           ; NMIEN off
        sei
        lda #$44                ; red
@f:     sta f:$00D01A           ; COLBK
        bra @f

; ptrip: the terrain plot's v' lookup (hires.s `plot` x5 = sites 1..5 in source order, the
; hand-written same-line lookup in hr_seg = site 6), just before `lda vbankf,y`.
; Entered by jsl to $11001B + 3 * (site - 1) (jsr ptrip), so the stack is: jsr return
; (entry + 2), jsl return. In: A8 X8, Y = v'. Out: A, X, Y, P kept (rtl). No D / DBR use.
; Trips when Y = 0, Y > HR_NV, or the vbankf byte ($01D200 + Y) is <= $80 (bank 0 / window
; off / stray; $FF = SB marker and the real banks $81.. pass). P record at $01EF20:
;  +0 'P' ($50)  +1 site id (1..6)  +2 RTCLOK low  +3 Y (v')  +4 vbankf byte
;  +5 X (game column)  +6 curbank ($05E5)  +7 $0483  +8 $0484  +9 MEMAC bank ($D65F)
; then the same freeze as trip (NMIEN 0, SEI, red COLBK forever).
PRECORD = $01EF20
        .a8
        .i8
ptrip:  php
        sep #$30
        pha                     ; 1,s A  2,s P  3,4,s jsr return  5..7,s jsl return
        cpy #0
        beq @bad
        cpy #HR_NV + 1
        bcs @bad
        phx                     ; (no long,y: the byte via X)
        tyx
        lda f:$01D200,x
        plx
        cmp #$81
        bcc @bad
        lda 2,s                 ; drop the jsr return: A and P go into its place
        sta 4,s
        lda 1,s
        sta 3,s
        pla
        pla
        pla
        plp
        rtl
@bad:   tya
        sta f:PRECORD + 3
        txa
        sta f:PRECORD + 5       ; (X is lost from here: it is a freeze)
        tyx
        lda f:$01D200,x
        sta f:PRECORD + 4
        lda f:$0005E5
        sta f:PRECORD + 6
        lda f:$000483
        sta f:PRECORD + 7
        lda f:$000484
        sta f:PRECORD + 8
        lda f:VB_MBANK
        sta f:PRECORD + 9
        lda f:RTCLOK
        sta f:PRECORD + 2
        lda 3,s                 ; entry + 2 = $1D + 3 * (site - 1)
        sec
        sbc #$1D
        ldx #1
@d:     cmp #3
        bcc @e
        sbc #3
        inx
        bra @d
@e:     txa
        sta f:PRECORD + 1
        lda #$50
        sta f:PRECORD
        jmp tfreeze

; reference bytes (launcher blocks, hrvram.bin offset 0), laid out at their
; VRAM offsets so the loop index is the offset
tref:   .incbin "build/hrvram.bin", 0, 42
        .res $40 - 42
        .incbin "build/hrvram.bin", 42, 42
        .res $40 - 42
        .incbin "build/hrvram.bin", 84, 42
        .res $40 - 42
        .incbin "build/hrvram.bin", 126, 42
        .res $40 - 42
        .incbin "build/hrvram.bin", 168, 122
        .endif

.ifdef DEBUG
        .segment "OBJS"
dbgo:   .byte 1                 ; FBCHK: 0 while ohid calls orec2 / odot
.endif
