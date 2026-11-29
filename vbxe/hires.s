; hires.s - 2x landscape renderer for Rescue on Fractalus on VBXE, 65C816
; native mode, runs from high memory ($01A000). Called with JSL (A/X/Y 16-bit,
; DBR = 0, IRQs masked) from the bank-0 stubs in hook0.s; NMIs during this
; code go through nmi816.inc. Returns with RTL.
;
;   hr_seg     replaces the game's ridge routine $B092 (one segment): its
;              midpoint subdivision and floating horizon, ported from the
;              verified model analysis/b092.py, drawing at 2x into the
;              overlay buffer as the points come (left to right)
;   hr_flush   the 1x pixels hook0 hobj (objects) recorded, into the game's
;              buffer (after its clear: the landscape stage runs before the
;              game waits for the flip)
;   hr_fend    frame end: sky above each column's horizon, by blitter, then
;              the terrain background copied into the overlay buffer two
;              ahead (of four); one chained blitter list, not waited for
;   hr_calc    landscape colours changed: rebuild overlay palette 1
;              (terrain, sky, ridge gradients; model in layer.py)
;   hr_appr    after each call of the game's planet approach effect $68F9:
;              the limb at 2x (smooth, VBXE colours; genhr.py AP_*)
;   hr_tube    in the VBI while the launch bay / tube is shown: the XDL
;              (doors opening: doors and tunnel), palette 2 of the 3D tunnel
;              image from the game's ring position (genhr.py TB_*)
;   hr_door    in the VBI while the bay doors are closed: palette 3, the
;              door image, the game's text redrawn in amber (genhr.py DR_*);
;              the pristine door image while the work image is being copied
        .p816
        .include "build/hr.inc"

        .include "vbxe.inc"             ; VB_* at VBPAGE (assembled for $D6 and $D7: mkreloc.py)
VB_CR_   = VB_CR
TB_POS   = $0000A3              ; the game's tube position: rings $A4, fraction $A3
TB_CNT   = $000088              ; ... its tube effect (counts down from 19 at the end)
TB_DOOR  = $00008A              ; ... the bay doors opening: 43 frames, counts down
TB_IMG   = $001000              ; ... its GTIA-10 ring image, 46 bytes per line
TB_IMGN  = 46 * HR_PLINES       ; (the lines under the overlay)
DR_PIC   = $002000              ; the game's door picture (GTIA 10, 46 bytes per line)
DR_TROW  = 38                   ; ... its text rows 38-57 (upper door 38-45, lower 46-57)
DR_TN    = 20 * 46
DR_CPYN  = 3                    ; the pristine image (HR_DRBASE, linear RAM) copied a
DR_CPYL  = HR_DRLINES + HR_DRTLN  ; few lines a VBI: the work image (step 4a: 122 lines), then the window triangles' boxes (HR_DRTLN lines)
AP_CPYN  = $1000                ; the approach's strips and lists (HR_APLIN) copied a 4K
                                ; bank a call (ap_copy's table, CODE3)
DRT      = $E200                ; its text rows, saved
DRC      = $E600                ; ... and as hidden (7 -> 1), to see changes
VB_BLADR_ = VB_BLADR
TRIK     = $01EF20              ; step 4a: tbtri's list: 1 = the doors' triangles, 0 = the tube's (bank 1's free scratch $E4C0-$EFFF)
FDM      = $01EF30              ; boot fade-in (panel.s pphp2): non-zero = the bay's palettes 2 / 3 are black or fading in, panel.s writes them
FDA      = $01EF31              ; fade service (panel.s pphp2): non-zero = write palettes 2 / 3 scaled by FDS1 this VBI, then cleared
FDS1     = $01EF32              ; ... the scale (0..255)
FPM      = $01EF33              ; the level / score screen's fade: 1 = its colours held black (the hangar faded out), 2 = fading in
G_E2     = $0000E2              ; the game's idle timer (VBI: +1 every 256 VBIs, 0 on any input / at the bay's start; $80 + tune over: its attract switch)
G_E7     = $0000E7              ; ... its tune is playing
G_91     = $000091
G_062D   = $00062D              ; ... the 256-VBI counter
G_SDMA   = $00022F              ; ... SDMCTL (0: its screen is off)
G_COLOR  = $0002C4              ; ... COLOR0..4 (the shadows its VBI copies to COLPF0..3 / COLBK; the level / score screen is plain GTIA, no overlay)
CH_LAUNCH = $52D0               ; H0_CHAIN: the launch / bay VBI, the title / score screen VBI
CH_TEXT   = $53C5
CH_FLIGHT = $4FE1               ; hook0.s FLIGHT: also the VBI chain of the idle bay before the first launch (the restart installs it; $52D0 only after START)
BRF_WATCH = $2E0000             ; brf.s (bank $2E): the pilot brief over the first bay after power-on (every VBI, fv_main)
DCR_VBI   = $2F0000             ; dcr.s (bank $2F): the DCR tally's on / off and blink (every VBI, fv_main; it writes the image's content)
MS_UPL    = $460000             ; ms.s (bank $46, the mothership docking): one VBI's upload of the ship's data (the tube image is in)
MS_DOT    = $460003             ; ... the docking's stars / dot VBI: C set = a ship step is shown (no stars picture, dot or score tail)
MS_GROW   = $460006             ; ... the growth VBI: the ship's XDL and palette, the next step's list
MS_RST    = $460009             ; ... all afresh
MS_PND    = $46000C             ; ... C set: a step's list was started and is not shown yet
BRF_DOOR  = $2E0003             ; ... hr_door's @show (C set: its band's list is running)
BRF_XDL   = $2E0006             ; ... hr_door's end: its XDL and colours while it shows
BAYLIVE   = $009B1F             ; mkpatch.py BAYSTUB: the bay's idle loop ($605A) sets it every pass; cleared here every VBI (fvlive = was set)
G_0626    = $000626             ; the game's level at the last START (zeroed by its game over)
G_0201    = $000201             ; the game's phase byte ($69 the bay, $6A the stars / approach; fv_main: the restart's end)
TTL_ST    = $009B59             ; ttl.s (the title screen's overlay): its state (7 = shown; mkpatch.py TTLSTUB keeps the bytes in the game's bank 0)
TTL_LATCH = $009B5B             ; ... set by the title's exit, cleared here in every VBI of another chain
SET_HW_NTSC = $120025           ; settings.inc: 1 NTSC, 0 PAL (the bay's idle time counts VBIs)
MCTLSH   = $0005FE              ; copy of VB_MCTL in bank 0 (hook0 nmi816.inc)
WINDOW   = $007000              ; MEMAC A window, 4K
HR_SAUCER_INV = $070003         ; saucer.s inval: the sprites in VRAM are stale (re-uploaded on the next flight frame)
HR_SAUCER = $070000             ; saucer.s: the saucer's BCB in the frame's list
HR_OBFILL = $110003             ; objs.s: the objects' BCBs in the frame's list
HR_OFLUSH = $11000C             ; objs.s: the recorded 1x object pixels
HR_GSFILL = $110018             ; objs.s: the gunsight and the torpedo after the tail (B4)
.ifdef TRIP
HR_PTRIP  = $11001B             ; objs.s (TRIP): 6 entries a 3 bytes (jsr ptrip), one per plot site 1..6 (RS1: the plots in RSEG
                                ; have no PTSITE: the per-v' bank list it checked is gone)
PTN       .set 0
.macro PTSITE n                 ; debug check of v' (Y) before the vbankf read; n = 0: the next macro site id
.if n = 0
PTN       .set PTN + 1
        jsl HR_PTRIP + 3 * (PTN - 1)
.else
        jsl HR_PTRIP + 3 * (n - 1)
.endif
.endmacro
.else
.macro PTSITE n
.endmacro
.endif
HR_PANEL  = $07C000             ; panel.s: the targeting screen and the lamps
SB_JOB    = HR_PANEL + $19      ; panel.s sbjob / sbfend: the window copy (step B1)
SB_FEND   = HR_PANEL + $1C
SB_LOCK   = $D2FF               ; (bank 1, DBR = 1) a count: main-code blitter start sequences in flight (jpump,
                                ; chunkck, chunkend); panel.s reads it as SBLK = $01D2FF. Free bytes: $D2C0..$D2FE
                                ; (the AH clip table is gone), tbd.bin starts at $D300. Byte increments only (A8)!
PS_FRM    = $D2FE               ; (bank 1) RC2: hr_fend sets it non-zero at every flight frame's end (the overlay buffers are
                                ; redrawn / flipped); pilot.s pdraw / pclr then drop the walking pilot's saves (svalid, tsvalid)
HDRAW    = $000000 + hdraw_addr ; bank-0 variable in hook0.s (overlay draw buffer)
GHZ      = $00260E              ; the game's horizon table
hdraw_addr = $05FF

TAB      = $8000                ; bank 1 (DBR = 1): Atari colour -> R, G, B [256]
KS       = $8300                ; band coefficients (layer.py)
HP       = $8310
KT       = $8320
HT       = $8330
OUT      = $8400                ; channel * 64 + role * 16 + band
; the work arrays are packed by game column x = $2C..$D3 (the base symbols are offset): HZO $2B..$D3 at $D000-$D0A8,
; E $2C..$D4 at $D0A9-$D151, PHZ $2C..$D4 at $D152-$D1FA (the launcher's STUBFLAG at $D100 is read at boot only; PHZ's
; column $D4: hr_seg plots it from a two-wide step at $D3, the game's own $260E there stays $FF; $D1FB = PHZ[$D5] = 0,
; the skip scan's sentinel, RS1 G)
HZO      = $D000 - $2B          ; 2x horizon of the odd columns, by game column (v': lines from the bottom of the
                                ; HR_NV lines, v' = v + HR_SBN; the main buffer's old v is v' - HR_SBN)
E        = $D0A9 - $2C          ; at frame end: v' of the even columns
PHZ      = $D152 - $2C          ; the private horizon (h, $FF = top): the game's $260E, but from the floor HR_PHZ0 up
VBANKF   = $D200                ; (RS1: no longer written: the plots' banks are relative, static tables hr_rbv / hr_rbe;
                                ; $D200-$D2A3 is free now; the TRIP build's ptrip still reads it and has no plot sites left)
SX       = $E400                ; subdivision stack: right end points x, h, r
SH       = $E440                ; (not $D300:$D3BF: tbd.bin, the tunnel door,
SR       = $E480                ; is linked there)
OBJV     = $DC00                ; object pixels recorded by hook0 hobj: bits,
OBJY     = $DD00                ; byte, row address low / high; count
OBJL     = $DE00
OBJH     = $DF00
HC       = $E000                ; approach: height per byte column (2 bytes, 2..45)
APTL     = $E100                ; approach (step 1): per column, the strip line byte (source bits 0-7) of the main BCB ...
APTM     = $E250                ; ... and its source bits 8-15: the window triangles' BCBs (the tail) take them (pass 2 of hr_appr)
AP_TAB   = $0008A4              ; the game's approach heights (22, 8.8 rows)
AP_SPEED = $0008D3              ; ... speed, high byte
AP_BODY  = $006A62              ; ... colours: immediates in its DLI ($6A5F):
AP_BAND  = $006A6D              ; body (PF2), band (PF1), rim (PF0)
AP_RIM   = $006A72
AP_BAK   = $0000DC              ; ... background (COLBAK in that DLI)
vbankf   = VBANKF
; (B1) hr_fend's column lists: per buffer and overlay column the c whose fields are in its BCB (4 x HR_W, the even
; columns' 168 then the odd ones', by game column), the fields by c (skinit): in bank 1's free scratch $E4C0-$EEFF
SK_SH    = $E4C0
SK_R     = $EA00                ; the line (source bits 0-7; dest bits 8-15 = 2 * line + column bit 8)
SK_H     = $EB00                ; height - 1
SK_A     = $EC00                ; AND: $FF draws, 0 = a no-op
SK_K     = $ED00                ; (B2a) the class: 0 = sky with c >= HR_SBN (the loop's inline case), 1 = c < HR_SBN, $80 else ($82: a drawn peak, R3FEND)
.assert SK_SH + 4 * 336 <= SK_R .and SK_K + 256 <= $EF00, error, "B1 tables: bank 1 $E4C0-$EEFF"
.ifndef HR_CHKC
HR_CHKC  = 8                    ; (B2) game columns (2 column BCBs each) between two chunk checks of hr_fend's column loop
.endif
.assert $D4 + HR_CHKC <= $FF, error, "HR_CHKC: the loop's stops are 8-bit"
; direct page $0500 during hr_seg: $05E0-$05FD (hook0.cfg)
PTR      = $FB                  ; plot pointer (24 bits)
hraw     = $E0                  ; hot variables of hr_seg
hprev    = $E1
pvis     = $E2
sy       = $E3
curbank  = $E5
xend     = $E4
stmp     = $E6
cx       = $E7
hc       = $E8
cr       = $E9
firstx   = $EA
; (RS1) the generated subdivision (bank $4B, RSEG): per level L = ceil(log2 w) of a width-specialised node S_w
; (w = 3..RS_WMAX) its right end point while its left child runs (a node's descendants have smaller levels)
hs2      = $EB
rs2      = $EC
hs3      = $ED
rs3      = $EE
hs4      = $EF
rs4      = $F0
hs5      = $F9                  ; (widths 17..32)
rs5      = $FA
t2       = $F1                  ; a two-wide leaf: its right point's h
cw       = $F2                  ; G: the node's width
gh       = $F3                  ; G: its right point's h
gu       = $F4                  ; G: floor(w/2) >> 1 (the up move)
gd       = $F5                  ; G: (floor(w/2) - 1) >> 1 (the down move)
savs     = $F6                  ; rs_main: S at entry (2 bytes; the right edge's abort)
hbk80    = $F8                  ; $80 | hb_bk: a plot's MEMAC value = its relative bank | hbk80
RS_WMAX  = 32                   ; widths with their own code (build/hrrs.inc, mkrs.py); wider nodes: G
RS_BANK  = $4B                  ; RSEG: bank $4B $0000.. (hires.cfg; mkcar.py: no unit goes there, no code uses the bank)
RS_BASE  = RS_BANK << 16

; PROF: time spent (VCOUNT units = 2 lines, per frame, averaged over 32
; frames) shown as overlay palette 1 entries 254 (hr_ridge), 253 (hr_fend),
; 252 (idle: hook0 waiting for the flip); mkstate_hr.py FPS=1 puts swatches
; of them on screen.
VCOUNT   = $00D40B
        .include "build/hook0syms.inc"
.macro tstart
.ifdef PROF
        sep #$20
        .a8
        lda f:VCOUNT
        pha
        rep #$20
        .a16
.endif
.endmacro
.macro tstop acc                ; A16; the start time is on the stack
.ifdef PROF
        sep #$20
        .a8
        lda f:VCOUNT
        sec
        sbc 1,s
        bcs :+
        adc #156
:       sta tdel
        pla
        rep #$20
        .a16
        lda tdel
        and #$00FF
        clc
        adc acc
        sta acc
.endif
.endmacro

; (RS1) plot (A8, X8): pixel at line v' = A (> 0), column X of the game (2x with hr_cml; odd = 1 for column 2x + 1):
; in the buffer at line * 512 + column - XLO, 8 lines per 4K bank, through the pointer PTR (direct page $0500
; during hr_seg: $7000 + high byte, bank 0). The 4K bank is hr_rbv[v'], RELATIVE to the buffer's first one
; (MEMAC value = rel | hbk80; static table, genhr.py); curbank holds the relative bank (or sbpl's absolute $F0..
; value: never a relative one). X kept, Y lost.
.macro plotv odd
        tay
        lda hr_rbv,y
        cmp curbank
        beq :++
        cmp #$FF                ; the lines of the dashboard's side storage SB (v' <= HR_SBN, step B2)
        bne :+
        tya
.if odd
        jsr sbpl_o
.else
        jsr sbpl_e
.endif
        bra :+++
:       sta curbank
        ora hbk80
        sta f:VB_MBANK
:       lda hr_vrhi,y
        ora hr_cmh,x
        sta PTR+1
        lda hr_vcol,y
        ldy hr_cml,x
.if odd
        iny                     ; odd columns: hr_cml + 1
.endif
.ifndef NOPLOT
        sta [PTR],y
.endif
:
.endmacro

; (RS1) the even column 2x of a point by its h (Y = h): v' = hr_ve[h]; its relative bank, line address and colour
; straight from per-h tables (hr_rbe $FE: v' = 0, nothing; $FF: a line of SB). X kept, Y lost.
.macro plote
        lda hr_rbe,y
        cmp curbank
        beq :++
        cmp #$FE
        beq :+++                ; v' = 0: nothing
        bcc :+
        lda hr_ve,y             ; a line of SB
        jsr sbpl_e
        bra :+++
:       sta curbank
        ora hbk80
        sta f:VB_MBANK
:       lda hr_vrhe,y
        ora hr_cmh,x
        sta PTR+1
        lda hr_vcle,y
        ldy hr_cml,x
.ifndef NOPLOT
        sta [PTR],y
.endif
:
.endmacro

.ifdef R5SEG
; (R5) plotv 1 without the dex / inx around it: X = the game column x of the point, the pixel is the odd column 2x - 1
; (game column x - 1's column 2(x - 1) + 1: the column tables at - 1, sbpl_o5's at - 1). Same addresses, values and
; MEMAC writes as `dex / plotv 1 / inx`. X kept, Y lost.
.macro plotv5
        tay
        lda hr_rbv,y
        cmp curbank
        beq :++
        cmp #$FF                ; a line of SB
        bne :+
        tya
        jsr sbpl_o5
        bra :+++
:       sta curbank
        ora hbk80
        sta f:VB_MBANK
:       lda hr_vrhi,y
        ora hr_cmh-1,x
        sta PTR+1
        lda hr_vcol,y
        ldy hr_cml-1,x
        iny                     ; odd columns: hr_cml + 1
.ifndef NOPLOT
        sta [PTR],y
.endif
:
.endmacro
.endif

; the SB lines (step B2): plot (A8, X8): A = v' (1 .. HR_SBN), the game column X; the line of v' is
; SB line HR_SBN - v' (buffer line HR_LINES + that, step 256: a part of the high byte of the address in the
; window, not a table: this is the rare path). The overlay columns of the dashboard's middle (106..229) are
; skipped. Y lost, X kept.
; (a subroutine, not a macro: sbpl_e / sbpl_o, below)

.macro secb n                   ; PROF SEC=n: time a section into acc_w
.if .defined(SEC)
.if SEC = n
        tstart
.endif
.endif
.endmacro
.macro sece n
.if .defined(SEC)
.if SEC = n
        tstop acc_w
.endif
.endif
.endmacro

; the game's point at column X, height A (hr_seg): visible to the game (above $260E) -> ptvis; hidden for the
; game but above the private horizon PHZ (the floor lowered to line 162: only the lines of SB are drawn) -> ptpriv;
; hidden -> only the odd column to a visible previous point (podd). (RS1: Y lost.)
.macro pt
        cmp f:GHZ,x
        beq :+
        bcc :+
.ifdef NOVIS
        sta f:GHZ,x
        sta hprev
.else
        jsr ptvis
.endif
        bra :++++
:       cmp #$6C                ; hidden: above the private horizon only below the game's floor ($6B at most)
        bcs :+
        cmp PHZ,x
        beq :+
        bcc :+
        jsr ptpriv
        bra :+++
:       bit pvis                ; hidden
        bpl :+
        jsr podd
:       sta hprev
:
.endmacro

; FAR: the bay-door code (hr_door and its helpers) runs in bank $10 at offset $1000
; (hires.bin.4; proj.bin owns $100000-$100FFF), reached by hr_door's jml stub. DBR stays 1.
FAR_BANK = $10
FAR_BASE = FAR_BANK << 16
.macro dbr1                     ; DBR = 1 (old DBR pushed)
        phb
        pea $0101
        plb
        plb
.endmacro

        .segment "CODE"
        .a16
        .i16
        jmp hr_seg              ; $01A000
        jmp hr_flush            ; $01A003
        jmp hr_fend             ; $01A006
        jmp hr_calc             ; $01A009
        jmp hr_appr             ; $01A00C
        jmp hr_tube             ; $01A00F
        jmp hr_door             ; $01A012
        jmp hr_ckp              ; $01A015
.ifdef DFLIP
        jmp dfw                 ; $01A018 (DF1) hook0 hwclr: the last frame's blitter starts finished, its flip waited for
        jmp dfpn                ; $01A01B (DF1) hook0 vbipn (after the commit): the frame's starts left, then panel.s pvbi
.else
        jmp hr_none             ; $01A018 (retired: the first DLI's hook hr_dlia, blank ANTIC; the slot keeps the table's layout)
        jmp hr_none             ; $01A01B (retired: hr_dlib)
.endif
        jmp hr_stars            ; $01A01E

;  ---------------------------------------------------------------- ridge
; hr_seg: the game's $B092 for one ridge segment, called from hook0.s hb092
; (the game's X is saved there). Input in the game's zero page (D = 0): left
; point x, h, r at $82, $84, $86, right end point at $95, $EA, $F4. The
; subdivision runs on SX/SH/SR; points come strictly left to right, one per
; column ("point"). Nothing else of the game's zero page is left changed
; that its caller ($AFFC) reads.
;
; Heights at 2x are v = line counted from the bottom of the overlay
; (1..HR_FVIEW visible, 0 = below it; line FOFF + HR_FVIEW - v of the buffer): hr_ve[h] for column 2x,
; hr_vs[hr_u[h] + hr_u[h']] for column 2x + 1 between two columns. Column
; 2x is visible exactly when the game's point is (same horizon, doubled);
; the odd columns have their own horizon HZO[x] (column 2x + 1), drawn when
; one of their two neighbours is visible.
hr_seg:
.ifdef R5SEG
        phb                     ; (R5) DBR = 1 by the program bank (dbr1's pea / plb / plb: 6 cycles more)
        phk
        plb
        tstart
        sep #$20                ; (R5) first by an 8-bit test
        .a8
        lda first
        beq @nofirst
        stz first
        rep #$20
        .a16
.else
        dbr1
        tstart
        lda first
        and #$00FF
        beq @nofirst
        sep #$20
        .a8
        stz first
        rep #$20
        .a16
.endif
        secb 7
        jsr jsetup              ; (CODE2) the AH, blip, compass lists patched:
        sep #$20                ; started while the projection runs
        .a8
        inc jset
        rep #$20
        .a16
        jsr hbase               ; (its background fills, started two frames ago,
                                ; were done long before: bgp, the frame's start)
        jsl RS_BASE + rs_inithz ; (RS1: unrolled, in RSEG; no per-frame vbankf any more)
        sece 7
.ifdef R5SEG
        sep #$20                ; (A8 at @nofirst)
        .a8
.endif
@nofirst:
.if .defined(R5SEG) .and .defined(DFLIP)
        lda jpnd                ; (R5, A8) jpump's fast path inline: the blitter busy and no jsetup pending -> nothing to do
        bne @jp
        lda f:VB_BLIT
        bne @njp
@jp:    rep #$20
        .a16
        jsr dfjp                ; (as jpump: A16, X / Y as they came)
@njp:   sep #$30                ; 8-bit registers, as the game's code
        .a8
        .i8
.else
.ifdef R5SEG
        rep #$20                ; (R5 without DFLIP: A16 for jpump as before)
        .a16
.endif
        jsr jpump               ; (CODE2) a pending job if the blitter is idle
        sep #$30                ; 8-bit registers, as the game's code
        .a8
        .i8
.endif
.ifdef R5SEG
        phd                     ; own direct page $0500 (DPV, PTR; bank 0, so
        pea $0500               ; NMIs can't change it: nmi816 sets D = 0)
        pld
        lda #$78                ; MEMAC A on: CPU, $7000, 4K
        sta MCTLSH & $FF        ; (copy for nmi816.inc; R5: by the direct page $0500, before the register as before)
        sta f:VB_MCTL
.else
        lda #$78                ; MEMAC A on: CPU, $7000, 4K
        sta f:MCTLSH            ; (copy for nmi816.inc)
        sta f:VB_MCTL
        phd                     ; own direct page $0500 (DPV, PTR; bank 0, so
        pea $0500               ; NMIs can't change it: nmi816 sets D = 0)
        pld
.endif
        lda #$FD                ; (RS1: no bank: relative banks are 0..15, SB's absolute ones $F0..$FA, markers $FE / $FF)
        sta curbank
        lda hb_bk               ; (RS1) the draw buffer's first 4K bank | $80: a plot's MEMAC value = relative bank | this
        ora #$80
        sta hbk80
        stz pvis
        stz PTR
        stz PTR+2
        lda f:$000082           ; the game's zero page: the segment
        sta cx
        lda f:$000095
        sta SX
        lda f:$0000EA
        sta SH
        lda f:$0000F4
        sta SR
        lda f:$000084
        sta hc
        lda f:$000086
        sta cr
        lda SX                  ; $B092: right end point left of the start
        cmp #$2D                ; or of the drawable columns: nothing
        bcc @out
        cmp cx
        bcc @out
        bne @sub
        tax                     ; a single point
        stx firstx
        lda SH
        jsl RS_BASE + rs_pt1    ; (RS1: pt in RSEG)
@out:   jmp @done
@sub:   ldy #0                  ; $B0D5
@clip:  lda cx                  ; $B0D7: walk the left point to x >= $2C
        cmp #$2C
        bcc :+
        jmp @main
:       clc
        adc SX,y
        ror a
        cmp #$2C
        bcc @move
        bne @cpush
@move:  sta cx                  ; $B0EC
        lda cr
        sec
        adc SR,y
        sta cr
        bmi :+
        clc
        lda hc
        adc SH,y
        ror a
        sta hc
        bra @clip
:       bcs :+
        lda SX,y                ; $B106
        sec
        sbc cx
        lsr a
        sta stmp
        clc
        lda hc
        adc SH,y
        ror a
        sec
        sbc stmp
        bcs :++
        lda #0
        bra :++
:       lda SX,y                ; $B122
        sec
        sbc cx
        lsr a
        sta stmp
        clc
        lda hc
        adc SH,y
        ror a
        clc
        adc stmp
        bcc :+
        lda #$FF
:       sta hc
        bra @clip
@cpush: sta SX+1,y              ; $B13E
        lda cr
        sec
        adc SR,y
        sta SR+1,y
        bmi :+
        clc
        lda hc
        adc SH,y
        ror a
        sta SH+1,y
        iny
        jmp @clip
:       bcs :+
        lda SX+1,y              ; $B15C
        sec
        sbc cx
        lsr a
        sta stmp
        clc
        lda hc
        adc SH,y
        ror a
        sec
        sbc stmp
        bcs :++
        lda #0
        bra :++
:       lda SX+1,y              ; $B17A
        sec
        sbc cx
        lsr a
        sta stmp
        clc
        lda hc
        adc SH,y
        ror a
        clc
        adc stmp
        bcc :+
        lda #$FF
:       sta SH+1,y
        iny
        jmp @clip
@main:  tax                     ; $B19B, X = column
        stx firstx
        jsl RS_BASE + rs_main   ; (RS1) the main loop: the generated subdivision in bank $4B (RSEG), Y = the stack top
.ifdef R5SEG
@done:  lda #0
        sta MCTLSH & $FF        ; (copy for nmi816.inc; R5: still on the direct page $0500, as at the entry)
        sta f:VB_MCTL
        pld
.else
@done:  pld
        lda #0
        sta f:MCTLSH            ; (copy for nmi816.inc)
        sta f:VB_MCTL
.endif
        rep #$30
        .a16
        .i16
        tstop acc_r
        plb
        rtl
        .a8


; (hr_seg records no 1x pixels: the game's outer columns at rows 44-47 are
; under the view's last lines now - hook0.s hsky; only the objects that the
; game plots itself go through hook0 hobj and hr_flush.)
        .a16
        .i16

; draw buffer address: hb_lo bits 0-15, hb_hi bits 16-23, hb_bk 4K bank
hbase:  lda f:HDRAW
        and #$00FF
        asl a
        tax
        lda hr_buflo,x
        sta hb_lo
        lda hr_bufhi,x
        sta hb_hi
        lda hr_bufbk,x
        sta hb_bk
        rts

wait_blit:
        sep #$20
        .a8
:       lda f:VB_BLIT
        bne :-
        rep #$20
        .a16
        rts

; --- AH (cockpit v4, C3): the window is drawn by the CPU, on a change of the game's bank / pitch, from the baked images
; (panel.s ahdraw, called by pck); only the fixed overlay (the aircraft symbol and the pitch marks, a one-BCB list at
; HR_AHBCB, mode 1) is blitted: every frame, so it is redrawn after every change. A16, DBR = 1.
ah_ground:
        sep #$20
        .a8
        lda #1
        sta f:$010000 + ahp
        rep #$20
        .a16
        rts

; The object pixels recorded by hook0 hobj into the game's buffer, and the
; bytes noted for its next clear: objs.s oflush (also from hr_fend).
hr_flush:
        jml HR_OFLUSH

; (C2 / C3, 2026-11-22) The first two flight frames' background fills (genhr BGL, bgfill).  A flight frame's background is
; filled by the frame two before it (jsetup: HDRAW + 2), so the first two flight frames (HDRAW and HDRAW + 1 of the first
; jsetup) drew their ridges over whatever the tube / stars left there: two frames of black with ridge lines and stripes at the
; switch from the approach (video 132.8 s).  C2 filled all four buffers at the approach's START (hr_appr): but every BGL list
; ends with the dashboard side storage's fill (SB[d], $70000-$7A3FF), and the approach's strips (AP_STRIPS $76000.., uploaded
; just before by ap_copy, the source of every column copy) lie in that range: the whole approach became flat fills with the
; limb's straight band (real HW and Altirra).  C3: hr_appr only sets flbg; the flight's first jsetup (its first hr_seg, or
; hr_fend's jfend) fills the two buffers' views then (HB[d] only, $10000-$4FFFF), waiting for each.  The side storage's fill
; (the list's last BCB) is left out here: SB[0] / SB[1] ($70000-$751FF) alias approach buffer 1's lines 61..121 ($6B000-
; $7501F), still shown until the first flight flip (hook0); its NEXT bit is cleared for the run (in VRAM, and in the linear
; source $01F000 for bgfill's first-call upload) and put back after.  Called by jsetup in place of ah_ground and ends in it
; (CODE2 is full: the same 3 bytes there): A16 X16 in and out, DBR = 1, X / Y kept; MEMAC A as found.
        .a16
        .i16
flbgf:  sep #$20
        .a8
        lda flbg
        beq @x
        stz flbg
        jsr memon
        lda f:HDRAW             ; the buffer this frame draws ...
        jsr @one
        lda f:HDRAW             ; ... and the next frame's (jsetup's bgp fills HDRAW + 2, the next one HDRAW + 3)
        inc a
        and #$03
        jsr @one
        jsr memoff
@x:     rep #$20
        .a16
        jmp ah_ground
        .a8
@one:   sta bgtgt               ; (jsetup sets bgtgt again after this)
        phx
        xba                     ; X = d (B = 0: tax moves B:A into the 16-bit X)
        lda #0
        xba
        tax
        lda #0                  ; list d: its last view BCB ends the list
        jsr @nxt
:       lda f:VB_BLIT           ; (a job of the last frame, or the approach's last list)
        bne :-
        jsr bgfill
:       lda f:VB_BLIT
        bne :-
        lda #$08                ; (NEXT again: the SB fill is in the list for the frames' own bgp fills)
        jsr @nxt
        plx
        rts
@nxt:   pha                     ; X = d in: X = the byte's offset in the BGL block (kept), A -> it in VRAM and in the source
        phx
        rep #$21
        .a16
        txa                     ; d * HR_BGN * 21 + (HR_BGN - 2) * 21 + 20
        tax
        lda #(HR_BGN - 2) * 21 + 20
:       dex
        bmi :+
        adc #HR_BGN * 21        ; (carry clear: no overflow below 4K)
        bra :-
:       tax
        sep #$20
        .a8
        lda #HR_BGLBK           ; (the lists' 4K bank in the window; bgfill sets the window's bank before each use)
        sta f:VB_MBANK
        lda 3,s                 ; (the pushed A, under the pushed X)
        sta f:WINDOW,x          ; (before bgfill's first call: overwritten by its upload, from the source below)
        sta f:$01F000,x
        plx
        pla
        rts
flbg:   .byte 0                 ; set by hr_appr at each approach's start, cleared by flbgf
        .a16
        .i16

; ------------------------------------------------------------------ approach
; hr_appr: after each call of the game's $68F9 (planet approach, every 2nd
; frame; the game still draws its 1x planet, the overlay covers it). One
; blitter command per overlay column copies a column strip (glow, limb,
; body; palette 3) aligned to the column's limb line; only the source
; address is written. Two buffers: the list of the last call is done (or
; waited for here) and its buffer is shown from the next VBI (hook0 apon,
; apshow); this call's list goes into the other one. First: the strips and
; both lists uploaded from linear RAM (ap_copy, a 4K bank a call), then
; palette 3.
hr_appr:
        jsl HR_SAUCER_INV       ; (the saucer's sprites in the draw buffers' padding: the phases' data overwrites them)
        jsl HR_PANEL + 6        ; (panel.s poff, as hr_tube)
        jsl HR_PANEL + 13       ; (panel.s pdash: the approach tails, ladders, window copy lists; DB_IMG is poff's now: permanent,
                                ; the doors' work buffer is DR_BUF in scratch)
        dbr1
        sep #$30
        .a8
        .i8
        lda f:H0_APINIT
        bne @go
        jsr ap_copy             ; the strips and lists, a 4K bank a call
        bcc @wait               ; (still being copied)
        jsl PV_RPPHP            ; (panel.s pphp, step 0c-c: the flight's pillar entries 118..134 in palette 3 too: the approach's pillars;
                                ; approach stars: before ap_pal, whose palette 2 entries 129..134 (the triangles' glow 1..6, XOR $80)
                                ; it overwrote: the striped band in the window triangles. DB_IMG uses none of 118..134. Blank ANTIC
                                ; step 3: requested from the main thread, run by the next VBI just before its palette queue: still first)
        jsr ap_pal
        lda #0                  ; (palette 0 selected after, as pphp left it)
        sta f:PV_PSEL
        lda #1
        sta f:H0_APINIT
        inc SB_LOCK             ; (blank ANTIC step 4: a main-code start sequence: dcr.s vblit starts nothing in the VBI meanwhile)
:       lda f:VB_BLIT           ; approach stars: buffer 1 = buffer 0, the stars picture shown now (its stars, pillars, score;
        bne :-                  ; genhr.py AP_CPY), before the first list: the column copies (mode 1) and the triangles' (from the
        lda #<HR_APCPY          ; fade's top down) leave the sky above the planet as it is, so both buffers carry the same stars
        sta f:VB_BLADR
        lda #>HR_APCPY
        sta f:VB_BLADR+1
        lda #^HR_APCPY
        sta f:VB_BLADR+2
        lda #1
        BSTART 1
        dec SB_LOCK
:       lda f:VB_BLIT           ; (once per approach: 41 KB, done long before the list starts below the view)
        bne :-
        lda #1                  ; (C3) the first flight frame fills its own and the next frame's backgrounds (flbgf; not now:
        sta flbg                ; the BGL lists' side-storage fill would overwrite the strips just uploaded)
        bra @build
@wait:  plb                     ; (H0_APINIT stays 0: no list until all is there;
        rtl                     ; ap_copy leaves A8 X8, the entry sizes)
@go:
:       lda f:VB_BLIT           ; the last list (normally long done)
        bne :-
        lda apcur               ; ... its buffer: show it
        eor #1
        sta f:H0_APSHOW
        lda #1
        sta f:H0_APON
        stz stf                 ; (docking step 1: buffer 0 is the approach's now: the next stars picture (the docking's) is drawn afresh;
                                ; after H0_APON, so hook0 calls hr_stars no more)
        stz stln                ; (docking step 3: ... and it is the docking's: the sky fade, the stars go out)
@build: rep #$30
        .a16
        .i16
        ldx #0                  ; heights per byte column: 2..23 and the mirror
        ldy #90                 ; 45..24
@hk:    lda f:AP_TAB,x          ; the game's limb row (8.8; 66 at the start of the approach .. 0 at its end)
        sta tmp                 ; (bug fix, the planet popped in covering a third of the view: the game's start is below its view, we show
        lsr a                   ; a taller one) x 1.5: the start lands below the window triangles' lines (>= 162: not shown), the planet rises
        clc                     ; from below, the end (row 0) = line 0 = the full view as the game's own planet. The clamp = the strips'
        adc tmp                 ; limb line (genhr.py AP_LIMB: s0 = limb line - limb line >= 0)
        bcs @hcl
        cmp #HR_APCLP
        bcc :+
@hcl:   lda #HR_APCLP
:       sta HC+4,x
        sta HC,y
        inx
        inx
        dey
        dey
        cpx #44
        bne @hk
        lda f:AP_SPEED          ; strip set by speed: source bits 8-15 base
        and #$00FF
        sec
        sbc #HR_APSH0
        bcs :+
        lda #0
:       lsr a                   ; (step 1 fix: 7 strip sets of 512 lines, 2 speeds per set)
        cmp #HR_APNT
        bcc :+
        lda #HR_APNT - 1
:       asl a
        asl a
        asl a
        adc #HR_APMID           ; (carry clear)
        sta apmid
        sep #$20
        .a8
        jsr memon               ; MEMAC A on
        lda apcur
        beq :+
        lda #HR_APBK1 - HR_APBK0
:       clc
        adc #HR_APBK0
        sta apbk
        sta f:VB_MBANK
        rep #$30
        .a16
        ldy #4                  ; column 0 is half way between bytes 2 and 3
        jsr apstep
        lda apst
        asl a
        asl a
        clc
        adc HC,y
        sta apy
        sty apby                ; (step 1: Y is the stash index below; apby = the byte column's index into HC)
        ldy #0
        lda #4
        sta apph
        lda #HR_W
        sta apn
        ldx #1                  ; BCB 0 in the window
@px:    lda apy                 ; limb line, 8.8
        asl a
        sta tmp
        sep #$20
        .a8
        lda #HR_APLIMB          ; source bits 0-7: strip line of overlay line 0
        sec
        sbc tmp+1
        sta f:WINDOW,x
        sta APTL,y              ; (stashed for the triangle BCBs of the tail)
        lda tmp                 ; bits 8-15: strip of the quarter-line phase (2 pages a strip: 2 * phase)
        lsr a
        lsr a
        lsr a
        lsr a
        lsr a
        and #6
        clc
        adc apmid
        sta f:WINDOW+1,x
        sta APTM,y
        iny
        rep #$21
        .a16
        txa
        adc #21
        tax
        cpx #4096               ; BCB 195 starts in the list's next 4K
        bne :+
        ldx #0
        sep #$20
        .a8
        lda apbk
        inc a
        sta f:VB_MBANK
        rep #$20
        .a16
:       dec apn
        beq @end
        lda apy                 ; next column
        clc
        adc apst
        sta apy
        lda apph
        inc a
        and #7
        sta apph
        bne @px
        sty apsy                ; next byte column
        ldy apby
        iny
        iny
        sty apby
        lda HC,y
        sta apy
        jsr apstep
        ldy apsy
        bra @px
@end:   sep #$20                ; step 1, pass 2: the window triangles' BCBs in the tail (the window is at the list's second 4K bank,
        .a8                     ; X at the tail's first BCB): the same strip and phase, the strip lines from AP_LINES on (the main
        ldy #0                  ; column's line + 122: up to HR_APLIMB + 162 < 512)
        sty apn                 ; (approach stars: the triangle BCB's number, aptri's index into hr_aprow)
        ldx #HR_APTL0
@t:     cpy #HR_APTLN           ; the left columns 0.., then the right ones HR_APTR0..
        bne :+
        ldy #HR_APTR0
:       cpy #HR_W
        beq @td
        jsr aptri               ; (approach stars: source, start row, height, masks)
        inc apn
        iny
        rep #$21
        .a16
        txa
        adc #21
        tax
        sep #$20
        .a8
        cpx #HR_APDUM           ; the no-op BCB that would cross the 4K boundary: skipped, the third bank
        bne @t
        ldx #21 - 1             ; (HR_APDUM + 21 - 4096 = 20)
        lda apbk
        inc a
        inc a
        sta f:VB_MBANK
        bra @t
@td:    jsr memoff              ; MEMAC A back
:       lda f:VCOUNT            ; the buffer is shown until the next VBI: start
        cmp #HR_APVC            ; below the view, so that the columns (which
        bcc :-                  ; wipe the pillars until the list's end) never show
        inc SB_LOCK             ; (blank ANTIC step 4: the two starts below are one main-code start sequence for dcr.s vblit)
        lda apcur               ; the DCR tally: this buffer's LIVE rectangle filled with the space index first (genhr.py AP_LVF: the
        beq :+                  ; columns below write the planet's pixels again, the sky keeps the fill; the tail stamps the tally)
        lda #21
:       clc
        adc #<HR_APLVF
        sta f:VB_BLADR
        lda #>HR_APLVF
        sta f:VB_BLADR+1
        lda #^HR_APLVF
        sta f:VB_BLADR+2
        lda #1
        BSTART 2
:       lda f:VB_BLIT           ; (75 bytes)
        bne :-
        lda #<HR_APL0           ; start this list
        sta f:VB_BLADR
        lda apcur
        beq :+
        lda #>HR_APL1 - >HR_APL0
:       clc
        adc #>HR_APL0
        sta f:VB_BLADR+1
        lda #^HR_APL0
        sta f:VB_BLADR+2
        lda #1
        BSTART 3
        dec SB_LOCK
        lda apcur
        eor #1
        sta apcur
        rep #$30
        plb
        rtl

; approach stars: the window triangle BCB at WINDOW + X for window column Y (A8 X16 in and out, X and Y kept; apn = its number in
; AP_TRI's order). Its copy starts at the strip's first non-zero line (hr_apg: the fade's top; genhr.py ap_glow_top), so the
; triangle rows above the glow keep the stars picture's stars; a column wholly above it gets AND = XOR = 0 (the BCB is mode 1:
; a constant 0, nothing written). r0 = the rows skipped: source + r0, destination DB_IMG + column + r0 * 336, height rows - r0.
        .a8
        .i16
aptri:  rep #$20
        .a16
        lda APTL,y              ; the strip line of the triangle's row 0: the column's line 0 + HR_APLN (> 255: the strip's
        and #$00FF              ; second page, all of it below the fade's top)
        clc
        adc #HR_APLN
        sta apst
        phx
        lda APTM,y              ; the strip: (source bits 8-15 - HR_APMID) / 2 = set * 4 + phase
        and #$00FF
        sec
        sbc #HR_APMID
        lsr a
        tax
        lda hr_apg,x
        and #$00FF
        sec
        sbc apst                ; r0 = the fade's top - the row 0's line, if > 0
        bcs :+
        lda #0
:       sta apph
        ldx apn
        lda hr_aprow,x          ; the column's window rows
        and #$00FF
        plx
        sec
        sbc apph
        beq @none               ; (rows - r0 <= 0: all of them above the fade's top)
        bcc @none
        dec a
        sep #$20
        .a8
        sta f:WINDOW+14,x       ; height - 1
        lda #$FF
        sta f:WINDOW+15,x       ; AND $FF, XOR $80: the palette 3 index i as palette 2 entry i + 128 (ap_pal)
        lda #$80
        sta f:WINDOW+16,x
        rep #$20
        .a16
        lda APTM,y              ; source bits 0-15: the strip line of row r0
        and #$00FF
        xba
        clc
        adc apst
        adc apph                ; (no carry: the strips end below $7A000)
        sta f:WINDOW,x
        lda apph                ; destination bits 0-15: DB_IMG + column + r0 * 336 (336 = 256 + 64 + 16; bits 16-23 = 0, asserted)
        asl a
        asl a
        asl a
        asl a
        sta tmp
        asl a
        asl a
        clc
        adc tmp
        sta tmp
        lda apph
        xba
        clc
        adc tmp
        adc #HR_DBIMG & $FFFF
        sta tmp
        tya
        clc
        adc tmp
        sta f:WINDOW+6,x
        sep #$20
        .a8
        rts
        .a16
@none:  sep #$20
        .a8
        lda #0
        sta f:WINDOW+15,x
        sta f:WINDOW+16,x
        rts

; A16, X16, Y = 2 * byte column: apst = (HC[c + 1] - HC[c]) / 8 (signed)
        .a16
        .i16
apstep: lda HC+2,y
        sec
        sbc HC,y
        cmp #$8000
        ror a
        cmp #$8000
        ror a
        cmp #$8000
        ror a
        sta apst
        rts

; palette 3 from the game's approach colours: each entry a weighted sum
; (x128) of body, band, rim and background (genhr.py ap_weights)
.macro apterm wtab, base
        ldx ape
        lda wtab,x
        beq :++
        ldy base
        jsr mul
        lda ml
        clc
        adc s0
        sta s0
        lda mh
        adc s1
        sta s1
        bcc :+
        inc s2
:
:
.endmacro
        .a8
        .i8
ap_pal: lda #3
        sta f:PV_PSEL
        ldx #0
@e:     stx ape
        lda hr_apwi,x
        sta f:PV_CSEL
        lda #0
        sta apch
@ch:    lda apch                ; this channel's base colours
        clc
        adc #>TAB
        sta @l1+2
        sta @l2+2
        sta @l3+2
        sta @l4+2
        lda f:AP_BODY
        tax
@l1:    lda TAB,x
        sta apb
        lda f:AP_BAND
        tax
@l2:    lda TAB,x
        sta apb+1
        lda f:AP_RIM
        tax
@l3:    lda TAB,x
        sta apb+2
        lda f:AP_BAK
        tax
@l4:    lda TAB,x
        sta apb+3
        lda #0
        sta s0
        sta s1
        sta s2
        apterm hr_apwb, apb
        apterm hr_apwn, apb+1
        apterm hr_apwr, apb+2
        apterm hr_apws, apb+3
        lda s2                  ; / 128, at most 255
        bne @sat
        lda s0
        asl a
        lda s1
        rol a
        bcc @put
@sat:   lda #$FF
@put:   ldx apch
        sta f:PV_CR,x           ; R, G into the virtual registers (blank ANTIC step 3; X = 2: PV_CBX, queued below)
        sta apv,x
        inc apch
        lda apch
        cmp #3
        beq @chd
        jmp @ch
@chd:   lda apv+2               ; (step 3) the palette 3 entry, queued with its blue (the hardware's CB write)
        jsl PV_CB
        lda #2                  ; step 1: the same colour in palette 2 at entry + 128 (the window triangles show the approach picture
        sta f:PV_PSEL           ; through the blitter's XOR $80; palette 2's entries 129.. belong to the tube / the flight's dpal otherwise)
        ldx ape
        lda hr_apwi,x
        eor #$80
        sta f:PV_CSEL
        lda apv
        sta f:PV_CR
        lda apv+1
        sta f:PV_CG
        lda apv+2
        jsl PV_CB
        lda #3
        sta f:PV_PSEL
        ldx ape
        inx
        cpx #HR_APNW
        beq @ed
        jmp @e
@ed:    lda #3                  ; step 1: the score's colours (the HUD's amber and shadow, palette 1 entries HR_SCE0 / HR_SCE1) in palette 3
        sta f:PV_PSEL
        lda #HR_SCE0
        sta f:PV_CSEL
        lda #HR_SCR0
        sta f:PV_CR
        lda #HR_SCG0
        sta f:PV_CG
        lda #HR_SCB0
        jsl PV_CB
        lda #HR_SCE1
        sta f:PV_CSEL
        lda #HR_SCR1
        sta f:PV_CR
        lda #HR_SCG1
        sta f:PV_CG
        lda #HR_SCB1
        jsl PV_CB
        rts
        .a16
        .i16

; ------------------------------------------------------------------ tube
; hr_tube (VBI, while the game's tube effect runs): the tunnel image (static,
; generated by the launcher) shows wall / lamp lane groups x 8 phases along
; a segment; entry HR_TBBASE + group * 8 + phase gets the group's colour at sub-step
; (phase * 4 + the ring fraction / 8) & 31. While the bay doors are still
; closed (hook0 tbrev = 0) it is hr_door instead. At the end of the tube (ring
; $90 on, the game counts $88 down) the far fog levels turn into the opening
; (black space), which grows towards the viewer.
; The game's ring image under the overlay is cleared (index 0, under the
; overlay; index 6 = PF2 would be above it, as the pillars).
hr_tube:
        jsl HR_SAUCER_INV       ; (as hr_appr)
        jsl PV_VPOFF            ; (panel.s poff: the A / E rows forgotten; step 3: in the VBI mode of snd.s, as the VBI)
        jsl HR_PANEL + 16       ; (panel.s pdrst: the tube / doors overwrite the window copy lists and palette 2)
        jsl HR_PANEL + $1F      ; (panel.s ptbup: TB_BUF stale after an approach / flight: its image again, 4 lines a VBI,
                                ; long before the tube shows it: the closed doors / the docking door run for 100+ VBIs)
        jsl HR_PANEL + $3A      ; (panel.s pphp, step 0c-b: palette 2's entries 118..134, the pillars in the tube image / the opening)
        sep #$20                ; (A16, X16)
        .a8
.ifdef H0_DOCKVIEW
        lda f:$00008A           ; the bay doors opening: a new launch, so the
        beq :+                  ; 2x door/tunnel animation runs (the level
        lda #0                  ; complete latch is cleared)
        sta f:H0_DOCKVIEW
        lda #1
        sta f:H0_TBREV
:
.endif
        jsr tbgap               ; (docking step 1: between the flight and the docking tube the safe picture, not the stale TB_BUF;
        bcc :+                  ; else the next stars phase starts afresh: stf = 0, as this code did every call before)
        jmp tbsafe
:       rep #$20
        .a16
        lda f:H0_TBREV          ; doors closed: hr_door
        and #$00FF
        bne :+
        jmp hr_door
:       dbr1
        lda f:$001000 + 43 * 46 + 23    ; the game loaded its bay door
        and #$00F0                      ; image: the tube image's centre
        cmp #$0080                      ; is the door block (nibble 8)
        sep #$30
        .a8
        .i8
        beq :+
        lda #0
        bra :++
:       lda #1
:       jsl HR_TBD              ; the 2x door grows at the tunnel end
        lda f:TB_DOOR           ; bay doors opening: XDL k = 43 - $8A (doors
        beq @full               ; moved apart, the tunnel between them)
        cmp #43                 ; 43: not moved yet (k = 0), the closed doors
        bcs @shut
        pha
        eor #$FF
        sec
        adc #43                 ; k
        pha
        lda tbkx                ; (2026-11-26) the work image follows the XDL by one VBI: this VBI's commit has just put the
        beq :+                  ; previous VBI's XDL (k' = tbkx) on screen for the next frame, so tb_open draws k' now; drawn
        jsr tb_open             ; with k in this VBI it showed a frame before k's XDL (the canopy arcs jerked at every step)
:       pla
        ldx #0                  ; tbkx for the next VBI: k, 0 from HR_DRKF on
        cmp #HR_DRKF            ; (step 4b: from k = HR_DRKF the upper door has left the view: no pillars to redraw)
        bcs @nod
        tax
        cmp #HR_DRKT            ; the doors' triangles (the lower door still passes through the window triangles) until k = HR_DRKT
        lda #1
        bcc :+
@nod:   lda #0                  ; the tube's triangles
:       sta f:TRIK
        stx tbkx
        pla
        eor #$FF
        sec
        adc #42                 ; k - 1 = 42 - $8A
        rep #$20
        .a16
        and #$00FF
        asl a
        asl a
        asl a                   ; * 8
        pha
        asl a
        asl a
        asl a                   ; * 64
        adc 1,s                 ; * 72 (genhr.py DR_XDLN; carry clear)
        sta 1,s
        pla
        adc #HR_DRXDLS          ; (carry clear)
        bra @xdl
        .a8                     ; (the assembler's state here is .a16 from the block above; the CPU's is A8)
@shut:  lda #1                  ; (step 4a: the closed doors: their triangles)
        sta f:TRIK
        stz tbkx                ; (no door XDL shown: nothing for tb_open in the next VBI)
        rep #$20
        .a16
        lda #HR_DRXDL
        bra @xdl
        .a8
@full:  lda #0
        sta f:TRIK              ; (the tube: its triangles)
        stz tbkx
        rep #$20
        .a16
        lda #HR_TBXDL
@xdl:   sta f:H0_VBSX           ; bits 0-15 (blank ANTIC step 2: into hook0's shadow, committed at the next VBI's start)
        sep #$20
        .a8
        lda #0
        sta f:H0_VBSX+2
        jsr tbtri               ; (step 4a: the window triangles' list, when the blitter is idle)
        lda #2
        sta f:VB_PSEL
        lda f:TB_POS            ; fraction of the ring, 32 sub-steps
        lsr a
        lsr a
        lsr a
        sta tbc
        lda #0
        sta tblit
        lda f:TB_POS+1
        cmp #$90
        bcc :+
        lda #20
        sec
        sbc f:TB_CNT
        lsr a
        lsr a                   ; (3 fog levels instead of 6: the exit's light creeps in at half the rate, 0..5)
        sta tblit
:
tbpal:  lda #HR_TBBASE          ; (step 0c-a: 91.., clear of the dashboard's palette 2 entries 1..90; docking step 4: tbsafe's growth
        sta tbi                 ; picture enters here, A8, DBR = 1 pushed, VB_PSEL = 2, tbc set, tblit = 0)
        rep #$10
        .i16
        ldy #0                  ; group
@g:     lda tb_gfog,y
        clc
        adc tblit
        cmp #HR_TBNFOG
        bcc @norm
        ldx #8                  ; lit by the exit
@lit:   lda tbi
        sta f:VB_CSEL
        lda tb_glow+12
        sta f:VB_CR
        lda tb_glow+13
        sta f:VB_CG
        lda tb_glow+14
        sta f:VB_CB
        inc tbi
        dex
        bne @lit
        bra @ng
@norm:  rep #$20
        .a16
        tya
        asl a
        tax
        lda tb_gbase,x
        sta tbb
        sep #$20
        .a8
        lda #0
        sta tbp
@p:     lda tbi
        sta f:VB_CSEL
        lda tbp
        clc
        adc tbc
        and #31
        sta tbq
        asl a
        adc tbq                 ; (carry clear) sub-step * 3
        rep #$21
        .a16
        and #$00FF
        adc tbb
        tax
        sep #$20
        .a8
        lda tb_pal,x
        sta f:VB_CR
        lda tb_pal+1,x
        sta f:VB_CG
        lda tb_pal+2,x
        sta f:VB_CB
        inc tbi
        lda tbp
        clc
        adc #4
        sta tbp
        cmp #32
        bne @p
@ng:    iny
        cpy #HR_TBNG
        beq @gd
        jmp @g
@gd:    ldx #0                  ; the glow levels and the exit
@gl:    lda tbi
        cmp #HR_TBGLOW
        bcs :+
        lda #HR_TBGLOW
        sta tbi
:       sta f:VB_CSEL
        lda tblit
        beq :+
        ldx #12                 ; lit: all the exit colour
:       lda tb_glow,x
        sta f:VB_CR
        lda tb_glow+1,x
        sta f:VB_CG
        lda tb_glow+2,x
        sta f:VB_CB
        inx
        inx
        inx
        inc tbi
        bne @gl
        rep #$30
        .a16
        plb
        rtl

; ------------------------------------------------------------------ doors
; hr_door (VBI, the bay doors closed), one step per call: 0 the door's picture (linear RAM, genhr.py dr_base + dr_ext_data) copied into the
; work image DR_BUF and the extension (the lower door's boxes, the digit blocks) into draw buffer 1's region a few lines a VBI, then the
; pillars and the score over it (blitter, genhr dr_bcbs), the triangles' composition set to k = 0 (tri0), the game's text rows saved and its
; text pixels (index 7, above the overlay) set to 1 (under it, still text); 1 (the blitter idle) the palettes 3 and 2, the level number's two digit
; blocks placed on the lower door (dr_digits: the game's level $6D); then every call compares the text rows with their hidden copy:
; changed (the game writes another text: a new level, a docking) -> step 0 again. The XDL is the doors' from step 0 on (the work
; image, filled as it is copied).
hr_door:
        jml FAR_BASE + f_hr_doorw ; the door code runs from bank $10 (FAR segment, end of this file; its
                                ; f_hr_doorw ends in rtl, so the caller's jsl / jmp from hr_tube returns as before;
                                ; f_hr_doorw: f_hr_door with the MEMAC bank put back)

        .a8
        .i8
; MEMAC A on for a copy (dr_copy, ap_copy): the control as found (drmcs,
; drmcr), CPU access, 4K at $7000 ($78). A8 in and out, DBR = 1. The bank
; selector is set before each use of the window, so it is not kept.
memon:  lda f:MCTLSH
        sta drmcs
        lda f:VB_MCTL
        sta drmcr
        lda #$78
        sta f:MCTLSH            ; (copy for nmi816.inc)
        sta f:VB_MCTL
        rts

; MEMAC A back as found (off between the calls). A8 in and out.
memoff: sep #$20
        .a8
        lda drmcs
        sta f:MCTLSH
        lda drmcr
        sta f:VB_MCTL
        rts

        .a16
        .i16
; Sky above each column's horizon (at least the lower neighbour's: closes
; one-column holes no ridge point reached), by blitter (B1, 2026-11-26): one
; static BCB per overlay column in this buffer's list set (genhr.py col_bcb,
; uploaded at boot: column k at set offset HR_COL0 + 21 k, mode 1, chained).
; Per frame only its source line (+0), dest bits 8-15 (+7), height - 1 (+14)
; and AND (+15: $FF draws, 0 = no-op) follow the column's final horizon c (v'),
; as chg painted the runs before (tables SK_R / SK_H / SK_A by c, skinit). A
; shadow per buffer and column (SK_SH) keeps the c whose fields are in VRAM:
; only changed columns are written, and of them only the bytes that differ.
; The tail (objects, saucer, HUD, gsfill) always follows column HR_W - 1 at
; the set offset HR_TAILS. SB's sky (v' < HR_SBN): a second pass over the
; frame's c (= the shadow) when any column has one (the counts sbce / sbco).
; The background under it is a fill list of its own for the buffer two ahead
; (genhr.py BGL; started at the frame start, hires.s bgp). Every 8 game
; columns the written part is started as a chunk if the blitter is idle.
hr_fend:
.ifdef DFLIP
        sta f:$010000 + dfa     ; (DF1) A = the game's $42 value for this frame's flip (hook0 fend no longer stores it)
.endif
        jsl HR_OFLUSH           ; the 1x pixels recorded since hsky
        dbr1
        tstart
        secb 1
        jsr jfend               ; (CODE2) the AH, blip, compass lists, if the
                                ; frame had no hr_seg call to do it
        jsr hbase
        lda f:HDRAW             ; this buffer's list set
        and #$00FF
        sta cur
        asl a
        sta cur2
        tax                     ; this buffer's shadows into the loops' operands
        lda sk_shb,x            ; (the even columns' - $2C; the odd ones' 168 bytes on)
        sta sme1+1
        sta sme2+1
        sta sme3+1
        sta sme4+1
        sta sme5+1
        sta sme6+1
.ifdef R3FEND
        sta sme7+1              ; (R3) the inline paths' shadow stores
        sta sme8+1
        sta sme9+1
        sta sme10+1
.endif
        clc
        adc #168
        sta smo1+1
        sta smo2+1
        sta smo3+1
        sta smo4+1
        sta smo5+1
        sta smo6+1
.ifdef R3FEND
        sta smo7+1
        sta smo8+1
        sta smo9+1
        sta smo10+1
.endif
        stz xb
        sep #$20
        .a8
        lda skok                ; the first call: the tables and the shadows
        bne :+
        jsr skinit
:       lda #$78
        sta f:MCTLSH            ; (copy for nmi816.inc)
        sta f:VB_MCTL
        ldx cur
        lda hr_lmb1,x
        sta lb1
        lda hr_lmid0,x
        sta lm0
        lda sbce_a,x            ; this buffer's SB column counts
        sta sbce
        lda sbco_a,x
        sta sbco
        lda hr_lmb0,x
        sta lb0
        sta f:VB_MBANK
        sta lbank
        rep #$20
        .a16
        lda sbo                 ; (B3) last frame's list end (objs.s sbfin: past the objects' BCBs) beyond its sky part:
        cmp sbsk                ; the objects overwrote the slots from sbsk on, so they are no longer templates
        beq :+
        lda sbsk
        cmp sbcln
        bcs :+
        sta sbcln
:       stz sbo                 ; (the SB sky list is empty)
        jsr chunkini            ; (CODE2) last time's chunk ends chained again
        sece 1
        secb 2
        lda #0                  ; B = 0
        sep #$20
        .a8
        ldx #$2C                ; E[x] = v' of the final (private) horizon
:       lda PHZ,x
        tay
        lda hr_iv,y
.ifdef TESTSB
        txa                     ; (test switch HRFLAGS="-D TESTSB": every column's horizon v' = 5 .. 36, to see SB's sky runs)
        and #$1F
        clc
        adc #5
        sta HZO,x
.endif
        sta E,x
        inx
        cpx #$D4
        bne :-
        lda #HR_NV              ; right of the last column
        sta E+$D4
        sece 2
        secb 3
;
; (B2a) the loop runs A8 I8 with D = WINDOW + the window offset of column 2x's BCB (dp stores into the BCB, X free for
; the tables by c: X = the new c, the old one in the shadow). The common case, sky to sky (both c in
; HR_SBN .. HR_FVIEW + HR_SBN - 1), is inline: the shadow and the height byte; every other change: upd_ge / upd_go.
; The caller's D stays on the stack (the chunk checks and the SB pass run with it).
        phd
        rep #$20
        .a16
        lda #WINDOW + HR_COL0
        tcd
        sep #$30
        .a8
        .i8
        ldy #$2C                ; Y = x
.ifdef R3FEND
; (R3) the common changes besides sky -> sky, inline (upd_ge / upd_go's ~110 cycles were most of hr_fend's time in motion):
; the same bytes in VRAM as updg leaves there. A8 I8, X = the new c, Y = x, A as noted; D = column 2x's BCB.
; - old c a drawn peak (R3PK .. $FE) -> new c a drawn peak (SK_K $82): SK_A is $FF in both, so the source line (+0),
;   dest bits 8-15 (+7) and the height (+14) by c; written even when equal (the same value: both c at or above HR_NV - 1
;   have the same fields), the SB counts stay (neither c < HR_SBN). Dest bits 8-15 = 2 * line + column bit 8, by
;   `cpy #$AC / rol a` (overlay column >= 256 from game column $AC on; the line is < $80, so rol's carry in is the bit).
; - old c < HR_SBN (low) -> new low: no field differs (every c below HR_SBN has HR_SBN's), only the shadow;
;   -> new sky (SK_K 0): the height (written even when equal: new c = HR_SBN), the SB count - 1.
; - old sky -> new low (SK_K 1): the height (even when equal: old c = HR_SBN), the SB count + 1.
; Everything else (to / from the top c HR_FVIEW + HR_SBN, the no-op peaks, $FF, sky <-> peak): upd_ge / upd_go.
R3PK = HR_NV + 2 - HR_FOFF      ; the first drawn peak (skinit ski_p: line (HR_NV - c, 0 if negative) + 1 < HR_FOFF)
.assert R3PK > HR_FVIEW + HR_SBN .and R3PK < $FF, error, "R3PK: the drawn peaks lie above the top c"
.macro r3inl ph, el, es, gen, ret, s7, s8, s9, s10, cnt, o, far
.local pg, ls, lk, ek
ph:     cmp #R3PK               ; A = the old c (>= HR_FVIEW + HR_SBN)
        bcc pg                  ; (the top c, the no-op peaks)
        inc a
        beq pg                  ; ($FF: no run)
        lda SK_K,x
        cmp #$82
        bne pg                  ; (the new c not a drawn peak)
        txa
s7:     sta SK_SH,y             ; (patched) the shadow
.ifndef SKYTOP
        lda SK_R,x
        sta z:o + 0             ; source bits 0-7: the line
        cpy #$AC
        rol a
        sta z:o + 7             ; dest bits 8-15
.endif                          ; (SKYTOP: every drawn peak starts at line HR_FOFF - 1 going up: only the height differs)
        lda SK_H,x
        sta z:o + 14            ; height - 1
        jmp ret
pg:     jmp gen
el:     lda SK_K,x              ; A = the old c (< HR_SBN)
        beq ls                  ; (the new c sky)
        lsr a
.if far
        bcs lk
        jmp gen                 ; (the new c neither low nor sky)
.else
        bcc gen
.endif
lk:     txa
s8:     sta SK_SH,y             ; low -> low: the shadow only
        jmp ret
ls:     dec cnt                 ; low -> sky
        txa
s9:     sta SK_SH,y
        lda SK_H,x
        sta z:o + 14
        jmp ret
es:     lsr a                   ; A = SK_K of the new c (not 0; the old c sky)
.if far
        bcs ek
        jmp gen                 ; (not low)
.else
        bcc gen
.endif
ek:     inc cnt                 ; sky -> low
        txa
s10:    sta SK_SH,y
        lda SK_H,x
        sta z:o + 14
        jmp ret
.endmacro
.endif
skstp:
.if HR_CHKC > 0
        tya                     ; the next stop: HR_CHKC game columns on (a chunk check), the
        clc                     ; set's second 4K (HR_YSW) or the end
        adc #HR_CHKC
        cpy #HR_YSW
        bcs :+
        cmp #HR_YSW
        bcc :++
        lda #HR_YSW
        bra :++
:       cmp #$D4
        bcc :+
        lda #$D4
:       sta ystop
.else
        lda #HR_YSW             ; (HR_CHKC 0: no chunk checks, stops at the set's second 4K and the end only)
        cpy #HR_YSW
        bcc :+
        lda #$D4
:       sta ystop
.endif
.ifdef R3FEND
        bra skl                 ; (R3) column 2x's inline paths here: in reach of the loop's short branches
        r3inl skph, skel, skes, skeg, sko, sme7, sme8, sme9, sme10, sbce, 0, 1
.endif
skl:    lda HZO-1,y             ; column 2x: E[x] or both odd neighbours
        cmp HZO,y
        bcc :+
        lda HZO,y
:       cmp E,y
        bcs :+
        lda E,y
sme1:
:       cmp SK_SH,y             ; (patched: this buffer's shadow) changed?
        beq sko
        tax                     ; X = the new c
sme2:   lda SK_SH,y             ; the old c: sky (c >= HR_SBN) both?
        cmp #HR_FVIEW + HR_SBN
.ifdef R3FEND
        bcs skph                ; (R3) old c >= HR_FVIEW + HR_SBN: peak -> peak inline, else upd_ge
        cmp #HR_SBN
        bcc skel                ; (R3) old c < HR_SBN: low -> low / sky inline, else upd_ge
        lda SK_K,x
        bne skes                ; (R3) sky -> low inline, else upd_ge
.else
        bcs skeg
        cmp #HR_SBN
        bcc skeg
        lda SK_K,x
        bne skeg
.endif
        txa
sme3:   sta SK_SH,y
        lda SK_H,x              ; only the height differs
        sta z:14
sko:    lda E,y                 ; column 2x + 1: HZO[x] or both even ones
        cmp E+1,y
        bcc :+
        lda E+1,y
:       cmp HZO,y
        bcs :+
        lda HZO,y
smo1:
:       cmp SK_SH,y
        beq sknx
        tax
smo2:   lda SK_SH,y
        cmp #HR_FVIEW + HR_SBN
.ifdef R3FEND
        bcs soph
        cmp #HR_SBN
        bcc soel
        lda SK_K,x
        bne soes
.else
        bcs skog
        cmp #HR_SBN
        bcc skog
        lda SK_K,x
        bne skog
.endif
        txa
smo3:   sta SK_SH,y
        lda SK_H,x
        sta z:21 + 14
sknx:   rep #$21                ; the next game column's BCBs
        .a16
        tdc
        adc #42
        tcd
        sep #$20
        .a8
        iny
        cpy ystop
        bcc skl
.ifdef R3FEND
        bra skst2               ; (R3) column 2x + 1's inline paths here
        r3inl soph, soel, soes, skog, sknx, smo7, smo8, smo9, smo10, sbco, 21, 1
skst2:
.endif
        cpy #$D4
        bcs skdn0
        cpy #HR_YSW
        bne skck
        lda lb1                 ; column 2 * (HR_YSW - $2C) on: the set's second 4K
        sta lbank
        sta f:VB_MBANK
        rep #$20
        .a16
        lda #WINDOW
        tcd
        sep #$20
        .a8
        lda #$10                ; (xb = $1000: window offset -> set offset)
        sta xb+1
        brl skstp
skeg:   jsr upd_ge              ; the general cases (X = the new c)
.ifdef R3FEND
        jmp sko                 ; (R3: out of a short branch's reach)
skog:   jsr upd_go
        jmp sknx
.else
        bra sko
skog:   jsr upd_go
        bra sknx
.endif
skck:   rep #$30                ; start what is written if the blitter is idle (CODE2)
        .a16
        .i16
        tdc
        sec
        sbc #WINDOW
        tax                     ; X = the next column's window offset
        phd
        lda 3,s                 ; (the caller's D)
        tcd
        sep #$20
        .a8
        jsr chunkck
        pld
        sep #$10
        .i8
        brl skstp
skdn0:  pld                     ; the caller's D
skdn:   stz sbsk                ; (B3) SB's sky part of the list: none yet
        stz sbsk+1
        lda sbce                ; SB's sky: only if a column's v' is below HR_SBN
        ora sbco
        beq sknsb
        jsr sbpass              ; (A8 I8) the runs into the SB sky list
        lda sbo                 ; SB's sky BCBs written: the job starts them (jobs, CODE2)
        ora sbo+1
        beq sknsb
        lda #1
        sta sbp
sknsb:  rep #$10
        .i16
        ldx cur
        lda sbce
        sta sbce_a,x
        lda sbco
        sta sbco_a,x
        rep #$20
        .a16
        sece 3
        secb 4
        lda f:HDRAW             ; this buffer's tail template
        and #$00FF
        asl a
        tax
        lda hr_bgnext,x
        tay
        ldx #HR_TAILW           ; (the last column's control is $09: chained on to it)
        stx bofs
        jsr cptail              ; the objects, the saucer, the pillars, the cockpit's top and
                                ; the clearance bars' empty parts into this buffer
.ifndef NOSAUCER
        ldx sauofs              ; the saucer's BCB (saucer.s, bank 7): X = its offset
                                ; in the window, A = the list's 4K bank
        lda lbank
        and #$00FF
        jsl HR_SAUCER
.endif
        ldx sauofs              ; the HUD ladders' BCBs (the tail's slots 5, 6: panel.s plad): their sources
        lda lbank
        and #$00FF
        jsl HR_PANEL + 22
.ifdef B2C
        jsr b2cdy               ; (B2c) plad's systems-off variant: this set's tail is copied whole the next time
.endif
        ldx sauofs              ; (B4) the gunsight and the torpedo (objs.s gsfill: no P/M DMA any more): chained after
        lda lbank               ; the tail's last BCB, in front of everything in the view's lines as the game's P/M were
        and #$00FF              ; (B1: the tail's place is fixed, nothing to put back next time)
        jsl HR_GSFILL
        ; the HUD part of this buffer's tail (the pillars, ladders, tape, score restore + score, LIVE restore + DCR tally, bars: slots
        ; 3..12, the list's end or, with the systems off, the pillars, the score restore + score and the LIVE restore + tally (plad:
        ; slots 8..11 moved to 5..8)) as a blitter address, from slot 3: slots 1 / 2 save the frame's clean score / LIVE rectangles,
        ; which the re-runs must not do; for the walking pilot (pilot.s phud: it re-runs them
        ; over the figure, so the HUD stays in front): hr_hud + 4 * buffer = VRAM address low word, bits 16-23 (0: none yet)
        rep #$20
        .a16
        lda lbank
        and #$000F
        xba
        asl a
        asl a
        asl a
        asl a                   ; (the bank's low nibble << 12)
        clc
        adc sauofs
        adc #63                 ; slot 3 (past the score / LIVE rectangles' saves, slots 1 / 2)
        pha
        lda cur
        asl a
        asl a
        tax
        pla
        sta hr_hud,x
        sep #$20
        .a8
        lda lbank               ; (bits 4-6 of the MBANK value: VRAM bits 16-18)
        lsr a
        lsr a
        lsr a
        lsr a
        and #$07
        sta hr_hud+2,x
        ldx cur
        lda #0
        sta f:MCTLSH            ; (copy for nmi816.inc)
        sta f:VB_MCTL
.ifdef DBG
        jsr dbgrec
.endif
        lda #1
        sta first
        sta f:$010000 + PS_FRM  ; (RC2: the walking pilot's saved rectangles are stale from now on)
        lda f:HDRAW             ; draw the next buffer (the VBI shows this one
        inc a                   ; at the flip; the next frame may start before)
        cmp #HR_NBUF
        bcc :+
        lda #0
:       sta f:HDRAW
        rep #$20
        .a16
.ifdef DFLIP
        jsr dfend               ; (DF1) the rest of the lists started when the blitter is free, the flip left to the VBI
.else
        jsr chunkend            ; the rest of the lists (CODE2)
.endif
        jsr pl_clear
        sece 4
        tstop acc_f
.ifdef PROF
.ifdef NMIT
        lda f:H0_NMIT           ; NMIT: VCOUNT units in interrupts during native code
        clc
        adc acc_w
        sta acc_w
        lda #0
        sta f:H0_NMIT
.else
        lda f:H0_SPIN           ; idle loops in hook0 hfstart (~1 us) -> acc_w
        lsr a
        lsr a
        lsr a
        lsr a
        lsr a
        lsr a
        lsr a
        clc
        adc acc_w
        sta acc_w
        lda #0
        sta f:H0_SPIN
.endif
        jsr publish
.endif
.ifdef FPS
        jsr fps
.endif
        plb
        rtl

; (B3) The sky in SB's lines (step B2): every run of equal c (the frame's, from the shadow) whose horizon v' is below the
; main buffer gets a fill BCB (the sky colour, constant source) in the SB sky list (VRAM HR_SBSKYL, its own 4K bank;
; chained; started as a job at the frame end), HR_SBN - v' lines from SB's top line. Only the dashboard's two side parts
; are scanned (overlay columns < HR_SBXL at SB offset x, >= HR_SBXR at x - HR_SBXSH), each on its own, so a run ends at a
; part's end: the same BCBs, in the same order, as B2's run pass over all columns cut into the two parts. The list's
; slots hold the template (sbtpl) between frames: a run writes only dest bits 0-15 (+6), width - 1 (+12) and height - 1
; (+14); a slot at or past sbcln (the objects' BCBs went there, objs.s ofill, or never used) gets the whole template
; first. The last BCB's control is 0 (the list's end); last frame's end (sbel) is chained again first. One MEMAC bank
; switch for the pass, the list's bank put back at the end. The BCBs are written by dp stores, D = the slot's window
; address. A8 I8 in and out, D = the caller's; X, Y not kept.
        .a8
        .i8
sbpass: lda #HR_SBSKYBK
        sta f:VB_MBANK
        rep #$30
        .a16
        .i16
        ldx sbel                ; last frame's end BCB: chained again (if its slot still holds the template)
        beq :+
        lda sbcln
        cmp sbel
        bcc :+
        sep #$20
        .a8
        lda #$08
        sta f:WINDOW - 1,x
        rep #$20
        .a16
:       ldx cur2                ; dest bits 0-15 of SB's top line in this buffer
        lda hr_sbb,x
        sta sbbc
        lda sbcln
        clc
        adc #WINDOW
        sta sbcw
        phd
        lda #WINDOW             ; D = the first slot
        tcd
        sep #$30
        .a8
        .i8
        lda #$FF                ; no run yet
        sta runv
        ldx #0                  ; X = the column's SB offset, Y = the game column
        stx rs
        ldy #$2C
.assert HR_SBXL .mod 2 = 0 .and HR_SBXR .mod 2 = 0 .and HR_W .mod 2 = 0, error, "SB parts: whole game columns"
.assert HR_SBXR - HR_SBXSH + HR_W - HR_SBXR <= 256, error, "SB offsets: 8 bits"
sme4:
sbl:    lda SK_SH,y             ; (patched) column 2x's c
        cmp runv
        beq :+
        jsr sbrun
:       inx
smo4:   lda SK_SH,y             ; (patched) column 2x + 1's
        cmp runv
        beq :+
        jsr sbrun
:       inx
        iny
        cpy #$2C + HR_SBXL / 2
        bne :+
        lda #$FF                ; the left part's end: its last run
        jsr sbrun
        ldx #HR_SBXR - HR_SBXSH ; the right part
        stx rs
        ldy #$2C + HR_SBXR / 2
:       cpy #$2C + HR_W / 2
        bne sbl
        lda #$FF                ; the right part's end
        jsr sbrun
        rep #$30
        .a16
        .i16
        tdc
        sec
        sbc #WINDOW
        sta sbo                 ; the sky part's end: the objects' BCBs follow (objs.s sbinit)
        sta sbsk
        beq :+                  ; (no run: sbel stays last pass's, whose slot still ends the list (control 0) until the
        sta sbel                ; next pass with runs chains it again)
        tax
        sep #$20
        .a8
        lda #0                  ; the last one ends the list
        sta f:WINDOW - 1,x
        rep #$20
        .a16
:       lda sbcw
        sec
        sbc #WINDOW
        sta sbcln
        pld
        sep #$30
        .a8
        .i8
        lda lbank               ; the main list's window back
        sta f:VB_MBANK
        rts

; the run of runv from SB offset rs ends at X (A = the next run's c, X = its SB offset): its BCB at D if runv < HR_SBN and the
; list has room. A8 I8; X, Y kept.
sbrun:  pha
        lda runv
        cmp #HR_SBN
        bcs @new                ; (not in SB)
        rep #$20
        .a16
        tdc
        cmp #WINDOW + HR_SBSKYMAX * 21
        bcs @full               ; the list is full: no more
        cmp sbcw
        bcc :+
        jsr sbtplw              ; (not a template now) the whole template first
:       lda rs
        and #$00FF
        clc
        adc sbbc
        sta z:6                 ; dest bits 0-15 (SB's top line + the offset)
        sep #$20
        .a8
        txa
        clc
        sbc rs                  ; width - 1 = X - rs - 1 (< 256)
        sta z:12
        lda #HR_SBN - 1
        sec
        sbc runv
        sta z:14                ; height - 1 = HR_SBN - 1 - v'
        rep #$21
        .a16
        tdc
        adc #21                 ; the next slot
        tcd
@full:  sep #$20
        .a8
@new:   stx rs
        pla
        sta runv
        rts

; the template into the slot at D (= sbcw: the slots before it hold it), sbcw past it. A16 in and out, I8; X kept.
        .a16
sbtplw: phx
        sep #$20
        .a8
        ldx #20
:       lda sbtpl,x
        sta z:0,x
        dex
        bpl :-
        rep #$21
        .a16
        lda sbcw
        adc #21
        sta sbcw
        plx
        rts
        .a8
sbtpl:  .byte 0, 0, 0, 0, 0, 0                  ; source (not read: AND 0), steps
        .byte 0, 0, HR_SBHI                     ; dest (per run), bank
        .byte 0, 1, 1                           ; dest step 256, x step 1
        .byte 0, 0, 0                           ; width - 1, height - 1 (per run)
        .byte 0, HR_SBSKYC                      ; AND 0, XOR the sky colour
        .byte 0, 0, 0, $08                      ; (collisions, pattern), control: chained (sbpass: 0 = the list's end)

;
; (B2a) column 2x (upd_ge) / 2x + 1 (upd_go) changed to c = X, unless sky to sky (inline in the loop): the shadow = c,
; the SB counts, and of the column's BCB (dp, D = column 2x's) only the bytes in which the old c's fields (SK_R / SK_H /
; SK_A) differ from c's. Y = x kept. A8 I8.
.macro updg shl, shs, cnt, o
.local nk, dn, s10
shl:    lda SK_SH,y             ; (patched) the old c
        pha
        txa
shs:    sta SK_SH,y
        lda #0                  ; overlay columns >= 256 (x >= $AC): dest bit 16 ... bits 8-15 + 1
        cpy #$AC
        rol a
        sta skdh
        sty ysv
        ply                     ; Y = the old c, X = the new one
        lda SK_H,x
        cmp SK_H,y
        beq :+
        sta z:o + 14
:       lda SK_A,x
        cmp SK_A,y
        beq :+
        sta z:o + 15
:       lda SK_R,x              ; source bits 0-7: the sky strip's line (SKY is page aligned)
        cmp SK_R,y
        beq nk
        sta z:o + 0
        asl a                   ; dest bits 8-15: line * 2 (HR_STEP 512, the buffer 64K aligned) + column bit 8
        ora skdh
        sta z:o + 7
.ifdef SKYTOP
        lda SK_R,x              ; (SKYTOP) the line is HR_FOFF - 1 for every peak c (upwards) and HR_FOFF for all others
        cmp #HR_FOFF            ; (downwards), so it differs exactly when the direction does: source step y (+3 / +4) and
        bcs dn                  ; dest step y bits 8-15 (+10; bits 0-7, +9, are 0 both ways). Up: -1 / -512 as $FF $FF / $FE
        lda #$FF                ; (the sign bits set above bit 11 too), down: +1 / +512 = the boot template's $01 $00 / $02
        sta z:o + 3
        sta z:o + 4
        lda #$FE
        bra s10
dn:     lda #$01
        sta z:o + 3
        lda #0
        sta z:o + 4
        lda #$02
s10:    sta z:o + 10
.endif
nk:     lda SK_K,x              ; c < HR_SBN (SK_K bit 0) changed: the SB count
        eor SK_K,y
        lsr a
        bcc :++
        lda SK_K,x
        lsr a
        bcc :+
        inc cnt                 ; (the column's sky goes on in SB's lines)
        bra :++
:       dec cnt
:       ldy ysv
        rts
.endmacro
        .a8
        .i8
upd_ge: updg sme5, sme6, sbce, 0
upd_go: updg smo5, smo6, sbco, 21
        .i16

; (B1) once, at the first hr_fend: the fields by c (SK_R the line, SK_H height - 1, SK_A the AND) as chg painted a run of
; horizon c: c = HR_FVIEW + HR_SBN (the ridge at line HR_FOFF) and c = $FF (chg's "no run yet") nothing (a no-op: line
; HR_FOFF, height 1, AND 0 = the boot template's fields); c below: sky from line HR_FOFF, height - 1 = HR_FVIEW + HR_SBN - 1 -
; max(c, HR_SBN) (v' < HR_SBN: down to the buffer's bottom line); c above (a peak): terrain from line tl = (HR_NV - c, 0 if
; negative) + 1 down to line HR_FOFF - 1 (the sky strip's first HR_FOFF bytes are the terrain colour), nothing if tl >= HR_FOFF.
; The shadows: the boot template's c for every column. (B3) The SB sky list's slots: none holds the template yet (the
; next pass writes it whole into each slot it uses), no end BCB to chain again. A8 X16, DBR = 1.
skinit: inc skok
        ldx #0
        stx sbcln
        stx sbel
ski_c:  lda #HR_FOFF
        sta SK_R,x
        lda #0
        sta SK_H,x
        sta SK_A,x
        lda #$80                ; (SK_K: not sky)
        sta SK_K,x
        stx skc
        lda skc
        cmp #HR_FVIEW + HR_SBN
        beq ski_n
        bcs ski_p
        lda #0                  ; (SK_K: sky, c >= HR_SBN)
        sta SK_K,x
        lda skc
        cmp #HR_SBN
        bcs :+
        lda #1                  ; (SK_K: c < HR_SBN)
        sta SK_K,x
        lda #HR_SBN
:       eor #$FF
        sec
        adc #HR_FVIEW + HR_SBN - 1
        sta SK_H,x
        lda #$FF
        sta SK_A,x
        bra ski_n
ski_p:
.ifndef NOPEAK                  ; (bisect: no terrain under peaks above the view's origin)
        cmp #$FF
        beq ski_n
.ifdef SKYTOP
; (SPEED1 SKYTOP) every peak c (also the no-op c = HR_NV + 1 - HR_FOFF): the BCB starts at line HR_FOFF - 1 and runs up (source
; step -1, dest step -512) for height lines, i.e. lines tl .. HR_FOFF - 1 with the strip byte of each line as before (source =
; SKY + line, the same pixels); so between two drawn peaks only the height differs (one field write, hr_fend's inline path).
; The line tells the direction (updg): HR_FOFF - 1 = up (peaks), HR_FOFF = down (every other c, as the boot template).
        lda #HR_FOFF - 1
        sta SK_R,x
.endif
        lda #HR_NV
        sec
        sbc skc
        bcs :+
        lda #0                  ; (at or above the buffer's top line)
:       inc a                   ; below the ridge's own pixel (plotted at line HR_NV - v')
        cmp #HR_FOFF
        bcs ski_n
.ifndef SKYTOP
        sta SK_R,x
.endif
        eor #$FF
        sec
        adc #HR_FOFF - 1
        sta SK_H,x
        lda #$FF
        sta SK_A,x
.ifdef R3FEND
        lda #$82                ; (R3: SK_K a drawn peak, hr_fend's inline peak -> peak; bit 0 clear: not c < HR_SBN)
        sta SK_K,x
.endif
.endif
ski_n:  inx
        cpx #256
        bne ski_c
.ifdef B2C
        lda #$FF                ; (B2c) the list sets' tails: copied whole next time
        ldx #7
:       sta tlofs,x
        dex
        bpl :-
.endif
        ldx #0
        lda #HR_FVIEW + HR_SBN
:       sta SK_SH,x
        inx
        cpx #HR_NBUF * HR_W
        bne :-
        rts

.ifdef FPS
; once a second (RTCLOK): palette 1 entry 255 = the flips counted by hook0
; (fcnt) * 5
        .a16
fps:    sep #$20
        .a8
        lda f:$000014
        sec
        sbc fpst
        cmp #50
        bcc @r
        lda fpst
        clc
        adc #50
        sta fpst
:       lda f:VCOUNT            ; not while the VBI could write the palette
        cmp #100
        bcs :-
        lda #1
        sta f:PV_PSEL
        lda #255
        sta f:PV_CSEL
        lda f:H0_FCNT
        asl a
        asl a
        clc
        adc f:H0_FCNT
        sta f:PV_CR
        sta f:PV_CG
        jsl PV_CB
        lda #0
        sta f:H0_FCNT
@r:     rep #$20
        .a16
        rts
fpst:   .byte 0
.endif

.ifdef PROF
; every 32 frames: palette 1 entries 254, 253, 252 = average per frame
publish:
        inc nfr
        lda nfr
        cmp #32
        bcs :+
        rts
:       stz nfr
        sep #$20
        .a8
:       lda f:VCOUNT            ; not while the VBI could write the palette
        cmp #100
        bcs :-
        lda #1
        sta f:PV_PSEL
        rep #$20
        .a16
        ldx #254
        lda acc_r
        jsr pubv
        ldx #253
        lda acc_f
        jsr pubv
        ldx #252
        lda acc_w
        jsr pubv
        stz acc_r
        stz acc_f
        stz acc_w
        rts
pubv:   lsr a                   ; entry X = A / 32, at most 255
        lsr a
        lsr a
        lsr a
        lsr a
        cmp #256
        bcc :+
        lda #255
:       sep #$20
        .a8
        pha
        txa
        sta f:PV_CSEL
        pla
        sta f:PV_CR
        sta f:PV_CG
        jsl PV_CB
        rep #$20
        .a16
        rts
.endif

; The frame's background fill list (genhr BGL): started at the frame start,
; it fills the draw buffer two ahead (never shown or being drawn then). The
; lists come from the cart chunk at $01F000 (mkstate: the state) and are
; copied into VRAM on the first call (the launcher cannot: it runs in
; emulation mode, 8-bit index). A8, X and Y kept (jobs' callers need them),
; DBR = 1.
bgfill: phx
        phy
        lda bginit
        bne @go
        inc bginit
        lda #$78                ; MEMAC A on (hr_fend turns it off)
        sta f:MCTLSH
        sta f:VB_MCTL
        lda #HR_BGLBK           ; (the lists' 4K bank in the window)
        sta f:VB_MBANK
        ldx #0
@up:    lda f:$01F000,x
        sta f:WINDOW,x
        inx
        cpx #HR_NBUF * HR_BGN * 21
        bne @up
        lda lbank               ; (the list bank the caller was writing with)
        sta f:VB_MBANK
@go:    lda bgtgt               ; the buffer jsetup fixed (HDRAW + 2 at the frame's start, not at this start:
        asl a                   ; after hr_fend's hdraw step that was the buffer on screen)
        asl a                   ; (4 bytes per entry: bank, address, 0)
        xba                     ; tax copies B:A into the 16-bit X and the caller's
        lda #0                  ; B is not 0 (jpump / chunkend0 come from A16): a stale
        xba                     ; B read the wrong table entry = a garbage BCB address
        tax
        lda hr_bgl,x            ; the list's 4K bank
        sta f:VB_BLADR+2
        lda hr_bgl+1,x          ; ... its address
        sta f:VB_BLADR
        lda hr_bgl+2,x
        sta f:VB_BLADR+1
        lda #1
        BSTART 4
        ply
        plx
        rts

; the tail: the objects' BCBs (objs.s, bank $11: X past them), then the tail
; template (Y: its address in bank HR_TAILBANK) after them; sauofs = its
; first BCB's offset. A16 X16 (X = the tail's window offset).
        .a16
.ifdef B2C
; (B2c) The list set keeps its tail: when it starts at the same offset as the last time this set was written (tlofs) and
; plad did not cut it then (tldy: systems off, panel.s plsc moved slots 8..11 over 5..8), only what the frame patches in it
; non-idempotently is put back from the template: slot 0 (saucer.s's read-modify-write of its dest) and the last slot's
; control byte (objs.s gsfill ORs NEXT into it). plad's ladder sources (slots 5, 6) are whole words every frame; nothing
; else writes the tail (R4-notes: the write watch). skinit sets every tlofs to $FFFF (a re-init: whole templates again).
cptail: phy
        lda lbank
        and #$00FF
        jsl HR_OBFILL
        stx sauofs
        lda cur
        asl a
        tax
        lda sauofs
        cmp tlofs,x             ; (the same place as last time?)
        sta tlofs,x
        bne @full
        lda tldy,x
        bne @full
        ply                     ; the template
        phy
        lda #21 - 1             ; slot 0
        jsr tmove
        ply
        tyx
        sep #$20
        .a8
        lda f:HR_TAILBANK * $10000 + HR_TAILN * 21 - 1,x       ; the last slot's control byte
        ldx sauofs
        sta f:WINDOW + HR_TAILN * 21 - 1,x
        rep #$20
        .a16
        rts
@full:  ply
        lda #HR_TAILN * 21 - 1  ; the whole template
; A16: A + 1 bytes of the template (Y: its address in bank HR_TAILBANK) into the list at sauofs: one move
tmove:  pha
        tyx
        lda sauofs
        clc
        adc #WINDOW
        tay
        pla
        phb
        .byte $54, $00, HR_TAILBANK     ; mvn: dest bank 0 (the window), source bank
        plb
        rts
; (B2c) after plad: tldy[cur] = 1 when slot 8's control byte is $01 (plsc's end; never $01 in a template), else 0. A16 X16.
b2cdy:  lda cur
        asl a
        tax
        stz tldy,x
        ldy sauofs
        sep #$20
        .a8
        tyx
        lda f:WINDOW + 8 * 21 + 20,x
        cmp #$01
        bne :+
        lda cur
        asl a
        tax
        lda #1
        sta tldy,x
:       rep #$20
        .a16
        rts
.else
cptail: phy
        lda lbank
        and #$00FF
        jsl HR_OBFILL
        ply
        stx sauofs
        tyx                     ; the tail template (cart chunk, bank HR_TAILBANK) into the list: one move
        lda sauofs
        clc
        adc #WINDOW
        tay
        lda #HR_TAILN * 21 - 1
        phb
        .byte $54, $00, HR_TAILBANK     ; mvn: dest bank 0 (the window), source bank
        plb
        rts
.endif

; ------------------------------------------------------------------ palette
.ifdef R2CALC
; (R2) hr_calc (objs.s ovbi, in the VBI, when $DA, $DC or $DD changed): the band model by table lookups, r2calc in RSEG
; (bank $4B, end of this file). Same OUT, same palette 1 / 2 entries, same PSEL / CSEL left as the code below (R2CALC=0);
; ~10 lines instead of ~75. (The rtl stays right before pl_clear: bench.py's hr_calc end event.)
        .a16
        .i16
hr_calc:
        jsl RS_BASE + r2calc
        rtl
        .a8
        .i8
.else
; 8-bit port of the band model (layer.py): writes overlay palette 1 entries
; HR_TER+b (terrain), HR_SKYC+b (sky), HR_RIDGE+b (ridges).
hr_calc:
        dbr1

        sep #$30
        .a8
        .i8
        lda #0
        sta ch
chloop: lda ch                  ; table loads for this channel
        clc
        adc #>TAB
        sta ld1+2
        sta ld2+2
        sta ld4+2
        ldx $DD
ld1:    lda TAB,x
        sta bs
        ldx $DA
ld2:    lda TAB,x
        sta b1
        ldx $DC
ld4:    lda TAB,x
        sta bt
        lda ch
        asl a
        asl a
        asl a
        asl a
        asl a
        asl a
        sta off
        ldx #0
bloop:  stx band
        lda KS,x                ; sky
        ldy bs
        jsr mul
        jsr shr7
        sta vs
        ldy #0
        jsr putout
        ldx band
        lda HP,x                ; ridge (PF1) towards the sky
        sta mk
        lda b1
        jsr mix
        ldy #16
        jsr putout
        ldx band
        lda KT,x                ; terrain
        ldy bt
        jsr mul
        jsr shr7
        pha
        ldx band
        lda HT,x
        sta mk
        pla
        jsr mix
        ldy #48
        jsr putout
        ldx band
        inx
        cpx #HR_BANDS
        bne bloop
        inc ch
        lda ch
        cmp #3
        beq :+
        jmp chloop
:

        lda #1                  ; write palette 1
        sta f:VB_PSEL
        ldx #0
wloop:  stx band
        lda #48                 ; terrain
        ldy #HR_TER
        jsr palent
        lda #0                  ; sky
        ldy #HR_SKYC
        jsr palent
        lda #16                 ; ridge
        ldy #HR_RIDGE
        jsr palent
        ldx band
        inx
        cpx #HR_BANDS
        bne wloop
        rep #$30
        .a16
        .i16
        plb
        rtl
        .a8
        .i8
.endif

; the game's pixels under the stamp (2026-11-20: the canopy arcs; the struts before) cleared in rows 1-43 of both its
; 1x buffers (objects are playfield, above the overlay: they would show in
; front of the arcs), when it drew any (hook0 hobj); A16, X16, DBR 1
        .a16
        .i16
pl_clear:
        lda f:H0_OBJF
        and #$00FF
        beq @r
        ldy #0
:       ldx pl_mask,y
        lda f:0,x               ; buffer A
        and pl_mask+2,y
        sta f:0,x
        lda f:$30,x             ; buffer B
        and pl_mask+2,y
        sta f:$30,x
        iny
        iny
        iny
        iny
        cpy #PL_MASKN * 4        ; (genhr.py pl_masks: the stamp's runs)
        bne :-
        sep #$20
        .a8
        lda #0
        sta f:H0_OBJF
        rep #$20
        .a16
@r:     rts
        .a8
        .i8

; doors opened by k (A, 1..HR_DRKF - 1; A8, I8): the work image's rows under the canopy arcs restored and the arcs redrawn into
; the lines that show (genhr.py pl_open_bcbs, the same formulas: step 4b, the whole view: the upper door's rows 2k.. at the lines 0..,
; the lower door's rows HR_DRSEAM.. at the lines HR_DRSEAM + 2k..), so they stay in place while the doors slide; the score's rectangle
; is restored (BCB 2: the live score is not stamped while the doors move; the tube image carries one). The list's BCBs (2026-11-20, the
; arcs; the struts had 13): 0 / 1 the clean rows (DR_COL, 128-byte rows: both boxes) upper / lower into the scratch DR_PS, 2 score,
; 3 / 4 the arcs L / R over the upper door's rows, 5 the left arcs over the lower door's rows, 6 / 7 the scratch into the work image
; upper L / R, 8 lower L, then (tri_k, k < HR_DRKT) the window triangles' composition (the same list, chained on). 1 and 8 are static.
; A stamp with no line to draw reads the zero bytes HR_ARZ for 1 line (nothing written). Started when k changed and the blitter is
; idle (else the next VBI: tbk keeps the old k, the XDL already shows k). hr_tube passes the k of the XDL its previous VBI wrote
; into the shadow (committed at this VBI's start, on screen from the next frame): the list's work-image part ends in the vertical
; blank (Altirra: lines 259..308), so the arcs and the XDL change in the same frame.
tb_open:
        cmp tbk
        bne :+
        rts
:       pha
        lda f:VB_BLIT
        beq :+
        pla
        rts
:       pla
        sta tbk
        lda #$78
        sta f:MCTLSH
        sta f:VB_MCTL
        lda #$80 | (HR_DROBCB >> 12)
        sta f:VB_MBANK
        rep #$30
        .a16
        .i16
        lda tbk
        and #$00FF
        sta tbt                 ; k (tri_k reads it)
.if HR_DRTS <> 2 .or HR_DRBS <> 2
        .error "tb_open: the opening moves each door 2 lines per k"
.endif
.if HR_CLP <> 128
        .error "tb_open: the clean store's rows are 128 bytes (row t at t << 7)"
.endif
        asl a
        sta tbt2                ; t = 2k: the upper door's first row that shows; the lower door's shift (b = t)
        xba
        lsr a
        sta tb94                ; t * 128: row t of the clean store and of the scratch
        lda tbt2
        xba
        sta tbw                 ; t * 256
        lda tbt2
        asl a
        asl a
        asl a
        asl a
        sta tbh2                ; t * 16
        asl a
        asl a
        clc
        adc tbh2                ; t * 80
        clc
        adc tbw
        sta tbw                 ; t * 336: row t of the work image (a line is HR_W bytes)
        lda #HR_DRSEAM - 1      ; the upper door's rows t..HR_DRSEAM - 1: lines - 1 (with the AND mask $FF)
        sec
        sbc tbt2
        ora #$FF00
        sta f:WINDOW + (HR_DROBCB & $FFF) + 0 * 21 + 14
        sta f:WINDOW + (HR_DROBCB & $FFF) + 6 * 21 + 14
        sta f:WINDOW + (HR_DROBCB & $FFF) + 7 * 21 + 14
        lda tb94
        clc
        adc #HR_DRCOL & $FFFF
        sta f:WINDOW + (HR_DROBCB & $FFF) + 0 * 21         ; 0: the clean store's row t ->
        lda tb94
        clc
        adc #HR_DRPS & $FFFF
        sta f:WINDOW + (HR_DROBCB & $FFF) + 0 * 21 + 6     ; ... the scratch's row t
        sta f:WINDOW + (HR_DROBCB & $FFF) + 6 * 21         ; 6: the scratch's left box ->
        clc
        adc #HR_CLW0
        sta f:WINDOW + (HR_DROBCB & $FFF) + 7 * 21         ; 7: ... the right box (HR_CLW0 further in the row) ->
        lda tbw
        clc
        adc #(HR_DRBUF & $FFFF) + HR_CLX0
        sta f:WINDOW + (HR_DROBCB & $FFF) + 6 * 21 + 6     ; ... the work image's row t, the boxes' columns
        clc
        adc #HR_CLX1 - HR_CLX0
        sta f:WINDOW + (HR_DROBCB & $FFF) + 7 * 21 + 6
        ; 3 / 4: a box's line 0 onto the scratch's row y0 + t (its first column), min(HR_DRSEAM - y0 - t, lines) lines
        lda tb94
        clc
        adc #(HR_DRPS & $FFFF) + HR_ALY0 * HR_CLP + HR_ALU
        sta f:WINDOW + (HR_DROBCB & $FFF) + 3 * 21 + 6
        lda #HR_DRSEAM - HR_ALY0
        sec
        sbc tbt2
        ldx #HR_ALH
        ldy #HR_ARL & $FFFF
        jsr tbarc
        sta f:WINDOW + (HR_DROBCB & $FFF) + 3 * 21 + 14
        lda tbh1
        sta f:WINDOW + (HR_DROBCB & $FFF) + 3 * 21
        lda tb94
        clc
        adc #(HR_DRPS & $FFFF) + HR_ARY0 * HR_CLP + HR_ARU
        sta f:WINDOW + (HR_DROBCB & $FFF) + 4 * 21 + 6
        lda #HR_DRSEAM - HR_ARY0
        sec
        sbc tbt2
        ldx #HR_ARH
        ldy #HR_ARR & $FFFF
        jsr tbarc
        sta f:WINDOW + (HR_DROBCB & $FFF) + 4 * 21 + 14
        lda tbh1
        sta f:WINDOW + (HR_DROBCB & $FFF) + 4 * 21
        ; 5: the left box's lines from HR_DRSEAM + b - y0 on (the view lines HR_DRSEAM + b..) onto the scratch's row HR_DRSEAM; the box is
        ; sheared by 1 (genhr.py asserts it): its first column is b further left
        lda #HR_ALLD & $FFFF
        sec
        sbc tbt2
        sta f:WINDOW + (HR_DROBCB & $FFF) + 5 * 21 + 6
        ldx tbt2                ; the source: b box lines further (b >= 2)
        lda #HR_ALLS & $FFFF
:       clc
        adc #HR_ALW
        dex
        bne :-
        tay
        lda #HR_ALLN
        sec
        sbc tbt2
        ldx #HR_ALH
        jsr tbarc
        sta f:WINDOW + (HR_DROBCB & $FFF) + 5 * 21 + 14
        lda tbh1
        sta f:WINDOW + (HR_DROBCB & $FFF) + 5 * 21
        lda tbt
        cmp #HR_DRKT            ; the window triangles' composition for k (the doors' pieces; none from HR_DRKT on: the tube's list)
        bcs :+
        jsr tri_k
:       sep #$30
        .a8
        .i8
        lda #0
        sta f:MCTLSH
        sta f:VB_MCTL
        lda #<HR_DROBCB
        sta f:VB_BLADR
        lda #>HR_DROBCB
        sta f:VB_BLADR+1
        lda #^HR_DROBCB
        sta f:VB_BLADR+2
        lda #1
        BSTART 5
        rts

; tb_open: a stamp's height and source (A16 X16; DBR = 1): A = the lines it may draw (signed), X = the box's lines, Y = the box's
; source (low word). Out: A = min(A, X) - 1 with the AND mask $FF in the high byte, tbh1 = Y; none (A <= 0): 1 line from the zero
; bytes HR_ARZ (nothing written).
        .a16
        .i16
tbarc:  sty tbh1
        dec a
        bmi @z
        stx tbh2
        cmp tbh2
        bcc :+
        txa
        dec a
:       ora #$FF00
        rts
@z:     lda #HR_ARZ & $FFFF
        sta tbh1
        lda #$FF00
        rts
        .a8
        .i8

; the window triangles' composition patched for k = tbt (word, A16 X16 in and out; MEMAC window on, bank of the list HR_DROBCB: set here): the BCBs
; HR_DRNOB + 0 / 1 (the tube's rows: lines - 1), + 2 / 3 (the lower door's rows: lines - 1, source, destination: genhr.py dr_trk, 6 bytes a k)
        .a16
        .i16
tri_k:  lda tbt
        asl a
        sta tbt2
        asl a
        clc
        adc tbt2                ; 6k
        tax
        sep #$20
        .a8
        lda #$78
        sta f:MCTLSH
        sta f:VB_MCTL
        lda #$80 | (HR_DROBCB >> 12)
        sta f:VB_MBANK
        lda dr_trk,x            ; the tube's lines - 1 (both boxes)
        sta f:WINDOW + (HR_DROBCB & $FFF) + (HR_DRNOB + 0) * 21 + 14
        sta f:WINDOW + (HR_DROBCB & $FFF) + (HR_DRNOB + 1) * 21 + 14
        lda dr_trk+1,x          ; the door's lines - 1
        sta f:WINDOW + (HR_DROBCB & $FFF) + (HR_DRNOB + 2) * 21 + 14
        sta f:WINDOW + (HR_DROBCB & $FFF) + (HR_DRNOB + 3) * 21 + 14
        rep #$21
        .a16
        lda dr_trk+2,x          ; source (low word), the right box's is HR_TRRS further
        sta f:WINDOW + (HR_DROBCB & $FFF) + (HR_DRNOB + 2) * 21
        adc #HR_TRRS
        sta f:WINDOW + (HR_DROBCB & $FFF) + (HR_DRNOB + 3) * 21
        lda dr_trk+4,x          ; destination (the work box), the right box's is HR_TRWR further
        sta f:WINDOW + (HR_DROBCB & $FFF) + (HR_DRNOB + 2) * 21 + 6
        clc
        adc #HR_TRWR
        sta f:WINDOW + (HR_DROBCB & $FFF) + (HR_DRNOB + 3) * 21 + 6
        rts

; k = 0: the closed bay's composition (dr_init, FAR: by jsl; A8 X8 in and out, MEMAC off again)
        .a8
        .i8
tri0:   rep #$30
        .a16
        .i16
        stz tbt
        jsr tri_k
        sep #$30
        .a8
        .i8
        lda #0
        sta f:MCTLSH
        sta f:VB_MCTL
        rts
        .a8
        .i8

; step 4a: the dashboard's window triangles in the tube phases (TRIK = 1: the doors' boxes, hires.s dr_copy uploaded them to DR_TRIBOX; 0: the
; tube's, in the pad of TB_BUF's lines; not while panel.s ptbup is still uploading the image: tbst = $07C031 != 0), every fourth VBI (the same list
; again repairs DB_IMG after a dashboard upload); in the VBIs between, the tube picture's live score (TB_SCB). Only with an idle blitter. A8, X8 or X16.
        .a8
        .i8
tbtri:  lda f:$000014           ; RTCLOK: one VBI in four each
        lsr a
        bcc @x
        lsr a                   ; (carry: bit 1: the tube picture's score, else the triangles)
        lda f:VB_BLIT
        bne @x
        bcs @sc
        lda f:TRIK
        beq @tb
        lda #<HR_DRTRIB
        sta f:VB_BLADR
        lda #>HR_DRTRIB
        bra @go
@tb:    lda f:$07C031           ; panel.s tbst
        bne @x
        lda #<HR_TBTRIB
        sta f:VB_BLADR
        lda #>HR_TBTRIB
        bra @go
@sc:    lda f:$07C031           ; (the clean rectangle: saved by the list panel.s tbph starts after the upload)
        bne @x
        lda #<HR_TBSCB
        sta f:VB_BLADR
        lda #>HR_TBSCB
@go:    sta f:VB_BLADR+1
        lda #^HR_DRTRIB         ; (the lists are in bank 0)
        sta f:VB_BLADR+2
        lda #1
        BSTART 6
@x:     rts

; Blank ANTIC (2026-11-22, analysis/blank-antic/plan.md step 1): ANTIC runs only the JVB-only display list at $9ADB (mkpatch.py
; BLANKDL; the game's DLIST stores go to a sink), so no game DLI ever runs: the DLI hooks hr_dlia / hr_dlib / hr_dlap / hr_dlbay /
; hr_dl134 are retired. Only the VBIs write DMACTL (the RAM shadow SDMCTL $022F keeps the game's values: ttl.s, G_SDMA read it).
; Entered by jml from the game's VBIs, in emulation mode (DBR 0, D 0).
        .a8
        .i8
.if .defined(DEBUG) .or .defined(DIAG) .or .defined(FPS50)
HR_DMW    = 2                   ; the debug build (make DEBUG=1) / DIAG1 (make DIAG=1) / the FPS50 cart: playfield width 2 for snd.s's line(s) below the overlay
.else
HR_DMW    = 0
.endif
; the launch VBI ($52D0 `lda $022F / sta $D400`: bay, doors, tube, stars, approach, docking, the brief)
hr_lvbi:
        lda #$20 | HR_DMW       ; DMACTL: display list DMA only (no playfield, no P/M DMA: docs/kb/04)
        sta $D400
        lda #0                  ; GRACTL 0: no P/M data to GTIA (B4: none in flight either, hr_flvbi; with the DMA off
        sta $D01D               ; a latch left on would take whatever is on the bus), GRAFP0..3 / GRAFM
        jsr hr_grclr            ; cleared (with no DMA and GRACTL 0 a latch shows on every line: docs/kb/05)
        jml $0052D6             ; the VBI's next instruction (lda #0 / sta $C7)
; the flight VBI ($4FF0 `lda $D4 / sta $D01A`): its COLBK write is HITCLR instead (no collision reads in the game; COLBK stays
; black). B4 (2026-11-22): no P/M DMA in flight either, so ANTIC fetches nothing but the JVB list in every phase. The game's
; two GTIA objects there are drawn into the overlay by objs.s gsfill (hr_fend): the gunsight (was missiles M1..M3 as the fifth
; player in COLPF3, now the HUD-coloured picture GS_IMG at its centre) and the torpedo (player 2's view rows, HPOSP2 $CB,
; SIZEP2 $CD, COLPM2 $37: the same shapes as fills); the flight XDL's PRIO is $FF (genhr.py PRIO) like every other phase.
; The game still writes its P/M memory with the CPU and its VBI still writes the GTIA P/M registers (harmless with GRACTL 0
; and the latches clear): the panel's readers of P/M memory (A / E tapes, scope, AH from P2, pilot.s stars) are unaffected.
; Every VBI: DMACTL list DMA only, GRACTL 0, GRAFP0..3 / GRAFM cleared (a latch would show on every line).
hr_flvbi:
        lda $D4
        sta $D01E               ; HITCLR
        pha
        lda #$20 | HR_DMW       ; DMACTL: list DMA only
        sta $D400
        lda #0
        sta $D01D               ; GRACTL 0
        jsr hr_grclr            ; GRAFP0..3 / GRAFM cleared
        pla                     ; A = [$D4] again for the game's `sta $D012`
        jml $004FF5
hr_grclr:                       ; A = 0: GRAFP0..3 ($D00D..$D010) and GRAFM ($D011) cleared (the latches a P/M DMA left)
        sta $D00D
        sta $D00E
        sta $D00F
        sta $D010
        sta $D011
        rts
hr_none:                        ; the retired jump table slots ($01A018 / $01A01B): nothing calls them
        rtl

; hr_stars (hook0.s stars: launch, stars phase, before the approach shows its
; buffer; the docking's first frames): the stars picture (stsafe, end of this file: approach buffer 0 cleared, the pillars and the
; score drawn into it once, its XDL once that is done)
        .a16
        .i16
hr_stars:
        dbr1
        sep #$20
        .a8
        jsr stsafe
        rep #$20
        .a16
        plb
        rtl
        .a8
        .i8
stf:    .byte 0                 ; the stars picture: 0 to be drawn, 1 drawn and shown (stsafe)
dkg:    .byte 0                 ; a stars picture since the last doors / tube picture: hr_tube's docking gap (tbgap) may show it
stln:   .byte 1                 ; docking step 3: the next stars picture is the launch's (tbgap's doors / tube; hr_appr clears it)
sfdk:   .byte 0                 ; ... the stars picture up is the docking's (FAR f_sfdraw / f_sfstep / f_sfwipe)
sfgo:   .byte 0                 ; ... its go-out has started
sfwo:   .byte 0                 ; ... sferase: only the triangle stars
sfci:   .byte 0                 ; ... a star's flags
sfcol:  .byte 0                 ; ... its colour
sfms:   .byte 0                 ; ... MEMAC A as found: MCTLSH, VB_MCTL, VB_MBANK
sfmr:   .byte 0
sfmb:   .byte 0
sfk:    .word 0                 ; ... stars erased (the table's order)
sftg:   .word 0                 ; ... the go-out's target
sfvc:   .word 0                 ; ... VBIs since its start
sfac:   .word 0                 ; ... its accumulator (+ HR_SFN a VBI, - HR_SFT a star)
sfcap:  .word 0                 ; ... erased a VBI at most
sflim:  .word 0                 ; ... erase up to here

; hr_ckp (hook0.s ckset): palette 0's odd entries, the cockpit's colours
; while it is shown (H0_CKON = 1), else the standard ones: the Lucasfilm
; logo is GTIA 9, 16 luminances, odd ones included
hr_ckp:
        dbr1
        sep #$30
        lda #0
        sta f:VB_PSEL
        rep #$10
        .i16
        ldx #0
        lda #1
        sta cki
        lda f:H0_CKON
        bne @pl
        ldx #1                  ; the standard colours (TAB)
@sd:    txa
        sta f:VB_CSEL
        lda TAB,x
        sta f:VB_CR
        lda TAB+256,x
        sta f:VB_CG
        lda TAB+512,x
        sta f:VB_CB
        inx
        inx
        cpx #255                ; entries 1 .. 253
        bne @sd
        brl @end
@pl:    lda #1                  ; step 0c-d: palette 1 only, the four metal entries (genhr.py PL_PAL_USED: index, R, G, B) the
        sta f:VB_PSEL           ; flight's clearance channels (PN_PAD) use; the other 200..247 entries are retired
        ldx #0
@pe:    lda pl_pal,x
        sta f:VB_CSEL
        lda pl_pal+1,x
        sta f:VB_CR
        lda pl_pal+2,x
        sta f:VB_CG
        lda pl_pal+3,x
        sta f:VB_CB
        inx
        inx
        inx
        inx
        cpx #4 * 4
        bne @pe
        lda #0
        sta f:VB_PSEL
        lda #1
        sta cki
        ldx #0
@ck:    lda cki
        sta f:VB_CSEL
        lda ck_pal,x
        sta f:VB_CR
        lda ck_pal+1,x
        sta f:VB_CG
        lda ck_pal+2,x
        sta f:VB_CB
        inx
        inx
        inx
        inc cki
        inc cki
        lda cki
        cmp #255                ; entries 1 .. 253
        bne @ck
        lda #255                ; the LR blip (cockpit.py, entry 255)
        sta f:VB_CSEL
        lda ck_pal,x
        sta f:VB_CR
        lda ck_pal+1,x
        sta f:VB_CG
        lda ck_pal+2,x
        sta f:VB_CB
@end:   lda #0                  ; panel.s palok: its entries are to be set again
        sta f:HR_PANEL + 9
        rep #$30
        .a16
        plb
        rtl
        .a8
        .i8

.ifndef R2CALC
; palette entry Y + band = OUT[ch * 64 + A + band]
palent: sta role
        tya
        clc
        adc band
        sta f:VB_CSEL
        lda role
        clc
        adc band
        tax
        lda OUT,x
        sta f:VB_CR
        lda OUT+64,x
        sta f:VB_CG
        lda OUT+128,x
        sta f:VB_CB
        lda #2                  ; palette 2: the dashboard's window triangles (step B1) show the landscape through the
        sta f:VB_PSEL           ; copy's XOR $80: palette-1 entry e is mirrored into palette-2 entry e + 128 (panel.s
        tya                     ; dpal writes them too, from OUT)
        clc
        adc band
        pha
        ora #$80
        sta f:VB_CSEL
        lda OUT,x
        sta f:VB_CR
        lda OUT+64,x
        sta f:VB_CG
        lda OUT+128,x
        sta f:VB_CB
        pla                     ; the terrain band the window triangles show before the first copy: palette 2's
        cmp #HR_DASHTER         ; entry HR_DASHTER is the same colour
        bne @n
        sta f:VB_CSEL
        lda OUT,x
        sta f:VB_CR
        lda OUT+64,x
        sta f:VB_CG
        lda OUT+128,x
        sta f:VB_CB
@n:     lda #1                  ; (palette 1 selected, as wloop)
        sta f:VB_PSEL
        rts
.endif

; the blitter start sequences of the flight's main code run with SB_LOCK != 0: the VBI's window copy
; (panel.s sbflip) is only started when it is clear. chunkck / chunkend: A8 / A16 in and out (the byte
; increments are explicit: SB_LOCK + 1 is tbd.bin's first byte).
chunkck:
        inc SB_LOCK
        jsr chunkck0
        dec SB_LOCK
        rts
chunkend:
        sep #$20
        .a8
        inc SB_LOCK
        rep #$20
        .a16
        jsr chunkend0
        sep #$20
        .a8
        dec SB_LOCK
        rep #$20
        .a16
        rts
        .a8                     ; (putout, mix, mul: 8-bit code again; the assembler's idea must follow, or their
        .i8                     ; immediates are 3 bytes wide)

.ifndef R2CALC
putout: sta tmp
        tya
        clc
        adc off
        adc band
        tax
        lda tmp
        sta OUT,x
        rts

mix:    sta mfrom
        sec
        lda vs
        sbc mfrom
        bcs @up
        eor #$FF
        adc #1
        ldy mk
        jsr mul
        lda mfrom
        sec
        sbc mh
        rts
@up:    ldy mk
        jsr mul
        lda mfrom
        clc
        adc mh
        rts
.endif

mul:    sta m1
        sty m2
        lda #0
        sta ml
        ldy #8
@l:     lsr m1
        bcc @s
        clc
        adc m2
@s:     ror a
        ror ml
        dey
        bne @l
        sta mh
        rts

.ifndef R2CALC
shr7:   lda mh
        cmp #$80
        bcs @sat
        lda ml
        asl a
        lda mh
        rol a
        rts
@sat:   lda #$FF
        rts
.endif

        .include "build/hrtab.inc"

; ------------------------------------------------------------------ data
first:  .word 1
apcur:  .byte 0                 ; approach: buffer / list being drawn
cki:    .byte 0                 ; hr_calc: cockpit palette index
drbk:   .byte 0                 ; doors: MEMAC bank, source row, halo pass,
drrow:  .byte 0                 ; temporary, target line, line, lines left,
drhalo: .byte 0                 ; colour; source offset, x0, x, address,
drtmp:  .byte 0                 ; pixels per run
drdg:   .byte 0, 0              ; the level number's digits (tens, units)
drlvl:  .byte 0                 ; the level number the door shows (the game's $6D, at most 99)
drpass: .word 0                 ; dr_copy: 0 the picture and its extension, 1 the second pass (the next door into draw buffer 0)
drlim:  .byte HR_DRL1           ; ... the lines of the pass
scst:   .byte 0                 ; the level scroll: 0 idle, 1 running, 2 the last picture is being copied into the work image
scpend: .byte 0                 ; ... a compose list is running (its buffer is shown when it is done)
scbuf:  .byte 0                 ; ... the buffer the next update composes into, the one the running list composes into
scpb:   .byte 0
scn:    .word 0                 ; ... the updates started
scnew:  .byte 0                 ; 1: the next door image (draw buffer 0) is uploaded
scxdl:  .word HR_DRXDL          ; the XDL the door screens show (the work image's, or a scroll buffer's)
dkst:   .byte 0                 ; the docking door: 0 not started, 1 the store is uploaded (1 KB a VBI), 2 the work image's picture is copied, 3 ready
dkoff:  .word 0                 ; ... the store's bytes uploaded (bits 0-15, bit 16)
dkoffb: .byte 0
dkdone: .word 0                 ; ... the same / 256
dklast: .byte $FF               ; ... the image drawn last
dkpend: .byte 0                 ; ... the tube picture's tail is to be started when the blitter is idle
dkt:    .word 0
dkj:    .word 0
dkk:    .byte 0
drpre:  .byte 0                 ; the work image holds the picture's first lines (the docking door): the bay's copy goes on from there
drdock: .byte 0                 ; ... and the tube picture still shows the door until the bay's picture is ready
drline: .byte 0                 ; the copy: lines done (0..DR_CPYL), lines left
drnl:   .byte 0                 ; this VBI, its MEMAC bank, MEMAC A's control
drbnk:  .byte 0                 ; as found
drmcs:  .byte 0
drmcr:  .byte 0
apcs:   .word 0                 ; the approach copy: source offset, its bank
apcbk:  .byte 0
dry0:   .byte 0
drl:    .byte 0, 0
drln:   .byte 0
drval:  .byte 0
drso:   .word 0
drx0:   .word 0
drx:    .word 0
draddr: .word 0
drcnt:  .word 0
drofs:  .word 0                 ; the copy: the line's source offset and end,
drend2: .word 0                 ; its destination address, the base's bank bits
drda:   .word 0
drbse:  .word 0
drn0:   .word 0
drw:    .word 0
drsrc:  .byte 0, 0              ; per text block: first saved row, rows, first line,
drnr:   .byte 0, 0              ; most rows
drty0:  .byte 0, 0
drend:  .word 0

tbc:    .byte 0                 ; tube: sub-step, lit fog levels, palette index,
tblit:  .byte 0                 ; phase * 4, sub-step, group offset
tbi:    .byte 0
tbp:    .byte 0
tbq:    .byte 0
tbb:    .word 0
apbk:   .byte 0
apmid:  .word 0
apy:    .word 0
apst:   .word 0
apph:   .word 0
apn:    .word 0
apv:    .res 3                  ; step 1: ap_pal's colour (R, G, B) of the entry
apby:   .word 0                 ; step 1: hr_appr's byte column index into HC
apsy:   .word 0                 ; ... and the stash index while apstep runs
ape:    .byte 0
apch:   .byte 0
apb:    .byte 0, 0, 0, 0
s0:     .byte 0
s1:     .byte 0
s2:     .byte 0
ptr:    .word 0
boff:   .word 0
nv:     .byte 0
runv:   .byte 0                 ; sbpass: the run's c, its first column's SB offset (high byte 0: read A16)
rs:     .word 0
hb_mid: .byte 0                 ; (DBG only)
ch:     .word 0
tmp:    .word 0
hb_lo:  .word 0
hb_hi:  .word 0
hb_bk:  .word 0
cur:    .word 0
cur2:   .word 0
xb:     .word 0                 ; hr_fend: window offset -> set offset ($1000 in the set's second 4K)
ystop:  .word 0                 ; ... the column loop's next stop (high byte 0)
skdh:   .byte 0                 ; upd_ge / upd_go: column >= 256, the game column
ysv:    .byte 0
skc:    .word 0                 ; skinit: c
skok:   .byte 0                 ; skinit done
sbce:   .byte 0                 ; this buffer's columns (even, odd) whose shadow c < HR_SBN (SB's sky pass if any)
sbco:   .byte 0
sbce_a: .byte 0, 0, 0, 0        ; ... per buffer
sbco_a: .byte 0, 0, 0, 0
sk_shb: .word SK_SH - $2C, SK_SH - $2C + HR_W, SK_SH - $2C + 2 * HR_W, SK_SH - $2C + 3 * HR_W   ; per buffer: its even shadow - $2C
.assert HR_NBUF = 4 .and HR_W = 2 * ($D4 - $2C), error, "sk_shb"
sauofs: .word 0                 ; ... the saucer's BCB (after the objects')
.ifdef B2C
tlofs:  .word $FFFF, $FFFF, $FFFF, $FFFF  ; (B2c) per list set: sauofs when its tail was written last ($FFFF: never / re-init)
tldy:   .word 0, 0, 0, 0        ; ... non-zero: plad cut it then (systems off): copy the whole template next time
.endif
hr_hud: .res 16                 ; per buffer 4 bytes: the tail's slot 3 (the HUD part) as a BLADR (hr_fend; pilot.s phud)
tbk:    .byte 0                 ; hr_tube: doors opened by k (pillars drawn for it)
tbkx:   .byte 0                 ; hr_tube: the door XDL's k written into hook0's shadow last VBI (0: none / k >= HR_DRKF)
tbt:    .word 0
tbt2:   .word 0
tbw:    .word 0                 ; tb_open: 672k, 94k, the heights - 1 of the upper / lower door's rows
tb94:   .word 0
tbh1:   .word 0
tbh2:   .word 0
lb0:    .byte 0
lb1:    .byte 0
lm0:    .byte 0
lst:    .word 0                 ; (DBG only)
sbo:    .word 0                 ; sbpass: the end of the SB sky list's sky part (objs.s sbfin: then of the objects' BCBs)
sbsk:   .word 0                 ; (B3) ... the sky part's end of this frame (0: no pass)
sbel:   .word 0                 ; ... the end of the BCB that ended the list at the last pass with runs (0: none since skinit)
sbcln:  .word 0                 ; ... the slots below this offset hold the template (but for the per-run fields, sbel's control)
sbcw:   .word 0                 ; ... sbcln + WINDOW during the pass
sbbc:   .word 0                 ; ... this buffer's SB top line, bits 0-15 (hr_sbb)
sbt:    .byte 0                 ; sbpl: SB's offset of the column
gvp:    .byte 0                 ; podd / ptpriv: bit 6 = the previous point was visible to the game
sbh41:  .byte 0                 ; high byte of the address of SB's line HR_SBN - 1 ... (v' = HR_SBN) in this frame's buffer
bofs:   .word 0
band:   .word 0
role:   .byte 0
cnt:    .byte 0
lbank:  .byte 0
off:    .byte 0
bs:     .byte 0
b1:     .byte 0
bt:     .byte 0
vs:     .byte 0
mk:     .byte 0
mfrom:  .byte 0
m1:     .byte 0
m2:     .byte 0
ml:     .byte 0
mh:     .byte 0
.ifdef PROF
tdel:   .byte 0
nfr:    .word 0
acc_r:  .word 0
acc_f:  .word 0
acc_w:  .word 0
.endif

.ifdef DBG
; debug: per frame end 8 bytes at $F000 (ring of 256): HDRAW, bofs, lst,
; lbank, hb_mid, VB_BLIT; after DBG frame ends jsr dbgtrap (a breakpoint)
        .a8
        .i16
dbgrec: ldx dbgn
        lda f:HDRAW
        sta $F000,x
        lda bofs
        sta $F001,x
        lda bofs+1
        sta $F002,x
        lda lst
        sta $F003,x
        lda lbank
        sta $F004,x
        lda hb_mid
        sta $F005,x
        lda f:VB_BLIT
        sta $F006,x
        rep #$21
        .a16
        txa
        adc #8
        and #$07FF
        sta dbgn
        inc dbgc
        lda dbgc
        cmp #DBG
        bne :+
        jsr dbgtrap
:       sep #$20
        .a8
        rts
dbgtrap:
        rts
dbgn:   .word 0
dbgc:   .word 0
.endif

; ------------------------------------------------- CODE2: bank 1 $D800-$DBFF
; Sky lists in chunks (SPEED-PLAN 3.0; B1: the static column lists). Every
; 8 game columns (16 column BCBs) hr_fend checks the blitter once (chunkck):
; if idle, the BCBs since the last start are started as a chunk, ended at the
; last one (control $01: mode 1 without NEXT, recorded in CEND and chained
; again, $09, when this list set is used next: chunkini). The CPU only starts
; the blitter when it reads idle, so no chunk can be missed or cut. chunkend
; starts what is left (the rest of the columns and the tail).
        .segment "CODE2"
CEND_N  = 21                    ; chunk ends recorded per list set
.if HR_CHKC > 0
.assert ((HR_YSW - $2C + HR_CHKC - 1) / HR_CHKC) + (($D4 - HR_YSW + HR_CHKC - 1) / HR_CHKC) - 1 <= CEND_N, error, "CEND_N: a chunk check every HR_CHKC game columns"
.endif
; per list set (cur): count, then CEND_N x (MEMAC bank, offset of the BCB)
cend:   .res 4 * 64, 0
qs:     .word 0                 ; offset of the first BCB not started yet
jset:   .byte 0                 ; jsetup done this frame (hr_seg)
ahp:    .byte 0                 ; jobs pending: the AH list (ah_ground),
blp:    .byte 0                 ; the LR blip and the compass (panel.s pck)
cpp:    .byte 0
bgp:    .byte 0                 ; the background fills (genhr BGL: into HB[bgtgt])
bgtgt:  .byte 0                 ; ... their buffer: HDRAW + 2 at the frame's start (jsetup)
sbp:    .byte 0                 ; the SB sky list (hr_fend sbpass, objs.s sbfin)
bginit: .byte 0                 ; ... uploaded to VRAM by the first bgfill
cp:     .word 0                 ; this set's CEND block
ce:     .word 0                 ; ... its next entry
cnt2:   .word 0
tq:     .word 0
.assert CEND_N * 3 + 1 <= 64, error, "CEND block"

; A16 X16: from hr_fend (window on); the window bank lb0 after it
        .a16
        .i16
chunkini:
        lda cur
        asl a
        asl a
        asl a
        asl a
        asl a
        asl a
        clc
        adc #cend
        sta cp
        tay
        lda a:0,y
        and #$00FF
        beq @done
        sta cnt2
        iny
@lp:    sep #$20
        .a8
        lda a:0,y
        sta f:VB_MBANK
        rep #$20
        .a16
        lda a:1,y
        tax
        sep #$20
        .a8
        lda #$09                ; chained again (mode 1)
        sta f:WINDOW+20,x
        rep #$20
        .a16
        iny
        iny
        iny
        dec cnt2
        bne @lp
@done:  ldy cp
        sep #$20
        .a8
        lda #0
        sta a:0,y
        lda lb0
        sta f:VB_MBANK
        rep #$20
        .a16
        iny
        sty ce
        lda #HR_COL0            ; column 0's BCB: the first chunk's start
        sta qs
        rts

; The AH, blip and compass jobs: patched at the frame's first hr_seg call
; (jsetup, jset), started by jpump at each hr_seg call and chunkck when the
; blitter is idle, so the blitter does them while the projection runs; the
; rest at chunkend. No wait needed: the last frame's chunkend drained them.
; bgp is the background reset (fills into the buffer two ahead) of that frame:
; it goes last (it is not shown), so it costs the frame nothing.
; A16 X16, DBR = 1.
        .a16
.ifdef DFLIP
; (R1b) lazy: the last frame's queue still at steps 1-3 (its jobs, PN_LIST, the marker plot; dfq 1..3): only marked
; (jpnd), not waited for. dfjp runs it at a later hr_seg call once dfq is 0 or >= 4, jfend (hr_fend) forces it, waiting.
; (dfq only moves on from here, the VBI's pumps included: 0 / >= 4 read once stays past step 3.)
jsetup: sep #$20
        .a8
        lda dfq
        beq @now
        cmp #4
        bcs @now
        lda #1
        sta jpnd
        rep #$20
        .a16
        rts
@now:   rep #$20
        .a16
jsetf:  jsr dfjs                ; (DF1) the last frame's starts and pck2 finished first (pck patches their lists), then flbgf
.else
jsetup: jsr flbgf               ; (ahp: ah_ground; C3: the first flight frame's background fills first)
.endif
        jsl HR_PANEL            ; (pck: blip, lamps, compass patched)
        sep #$20
        .a8
.ifndef R4JOB
        lda #1
        sta blp
        lda #1                  ; the compass (into HUD_IMG's centre box, always there)
        sta cpp
.endif                          ; (R4: pck sets ahp / blp / cpp itself: panel.s r4fin, only the lists whose inputs changed)
        lda f:HDRAW             ; the background fills' buffer, fixed here: two ahead of the one this frame
        inc a                   ; draws (bgfill used HDRAW + 2 of its start: started after hr_fend's hdraw
        inc a                   ; step it was the buffer on screen)
        and #$03
        sta bgtgt
        lda #1                  ; the background fills (jobs: @g)
        sta bgp
        rep #$20
        .a16
        rts
.ifdef DFLIP
jfend:  sep #$20                ; (R1b) no hr_seg call this frame, or its jsetup still pending (jpnd): now, waiting
        .a8                     ; for the last frame's queue up to step 4 (dfjs)
        lda jset
        stz jset
        beq :+
        lda jpnd
        beq @x
:       stz jpnd
        rep #$20
        .a16
        jmp jsetf
        .a8
@x:     rep #$20
        .a16
        rts
; (R1b) every hr_seg call: the blitter busy and no jsetup pending -> nothing dfjp could start (dfpump and jobs start
; only on an idle blitter), so no call.
jpump:  sep #$20
        .a8
        lda jpnd
        bne :+
        lda f:VB_BLIT
        beq :+
        rep #$20
        .a16
        rts
        .a8
:       rep #$20
        .a16
        jmp dfjp                ; (DF1) the last frame's starts left first, then the jobs as below (hires.s end)
.else
jfend:  sep #$20
        .a8
        lda jset
        stz jset
        rep #$20
        .a16
        bne :+
        jmp jsetup
:       rts
jpump:  sep #$20
        .a8
        inc SB_LOCK           ; (a blitter start sequence: the VBI's window copy waits, panel.s sbflip)
        lda ahp
        ora blp
        ora cpp
        ora bgp
        beq :+
        lda f:VB_BLIT
        bne :+
        jsr jobs
:       dec SB_LOCK
        rep #$20
        .a16
        rts
.endif

; Blitter idle: start one pending job, C set; C clear when none can start
; (the AH's list needs no beam guard any more: it only draws the symbol over the window). A8, X and Y kept.
        .a8
.macro bstart addr, id
        lda #<(addr)
        sta f:VB_BLADR
        lda #>(addr)
        sta f:VB_BLADR+1
        lda #^(addr)
        sta f:VB_BLADR+2
        lda #1
        BSTART id               ; (vbxe.inc: sta f:VB_BLIT; make DIAG=1: start site `id`)
.endmacro
jobs:   jsl SB_JOB              ; the window copy first, if one is pending (panel.s sbjob: C set = started)
        bcc :+
        rts
:       lda ahp
        beq @b
        stz ahp
        bstart HR_AHBCB, 7
        sec
        rts
@b:     lda blp
        beq @c
        stz blp
        bstart HR_BLLST, 8
        sec
        rts
@c:     lda cpp
        beq @s
        stz cpp
        bstart HR_CPBCB, 9
        sec
        rts
@s:     lda sbp
        beq @g
        stz sbp
        bstart HR_SBSKYL, 10
        sec
        rts
@g:     lda bgp
        beq @n
.ifdef DFLIP
        jsr dfbg                ; (DF1) the game's $42 or the previous frame's deferred flip (dfn) still pending
.else
        lda f:$000042           ; the game's flip still pending (the previous frame's $42 not yet cleared by the
.endif
        bne @n                  ; VBI): bgtgt is the buffer on screen until then (the one-frame blink): later
        stz bgp
        jsr bgfill
        sec
        rts
@n:     clc
        rts
        .a16

; A16 in: an offset in this buffer's list set -> started there. A16 out, X, Y kept.
lstartx:
        sta tq
        sep #$20
        .a8
        lda tq
        sta f:VB_BLADR
        lda lm0
        clc
        adc tq+1
        sta f:VB_BLADR+1
        lda #HR_LISTHI
        sta f:VB_BLADR+2
        lda #1
        BSTART 11
        rep #$20
        .a16
        rts

; from hr_fend's column loop: A8 X16, X = the window offset of the next column's BCB (the last one written ends at
; X - 1), Y kept. A8 out, X kept.
        .a8
chunkck0:
        lda f:VB_BLIT
        bne @r
        jsr jobs                ; the AH, blip, compass lists first
        bcs @r
        phy
        rep #$21
        .a16
        ldy ce
        lda cp
        adc #1 + CEND_N * 3
        sta cnt2
        cpy cnt2
        bcs @nofit              ; no entry left: the next check, or chunkend
        txa
        sbc #21 - 1             ; (C clear: - 21) the chunk's last BCB
        sta a:1,y
        sep #$20
        .a8
        lda lbank
        sta a:0,y
        lda #$01                ; the chunk ends at its last BCB (mode 1, no NEXT)
        sta f:WINDOW-1,x        ; (its control byte, just before X)
        iny
        iny
        iny
        sty ce
        ldy cp
        lda a:0,y
        inc a
        sta a:0,y
        rep #$21
        .a16
        txa
        adc xb                  ; the next column's set offset: the next chunk's start
        pha
        lda qs
        jsr lstartx
        pla
        sta qs
@nofit: sep #$20
        .a8
        ply
@r:     rts

; frame end, A16 X16: the jobs, then the list set from qs (its last chunk, the tail).
        .a16
chunkend0:
@j:     jsr wait_blit           ; the jobs still pending (the AH waits for
        sep #$20                ; the beam to pass)
        .a8
        jsr jobs
        lda ahp
        ora blp
        ora cpp
        ora bgp
        ora sbp
        rep #$20
        .a16
        bne @j
        jsr wait_blit
        jsl HR_PANEL + 10       ; pck2: targeting screen + marker (waits)
        jsl SB_FEND             ; a pending window copy now (panel.s sbfend: the frame's list follows it)
        jsr wait_blit
        lda qs
        jmp lstartx

; dr_init (the VBI): start the door start's list (genhr dr_bcbs: the pillars
; and the cockpit's top over DR_TRI's last CK_TRI lines). A8 in and out.
        .a8
drbcomp:
        bstart HR_DRBCB, 12
        rts

; data, here: the CODE segment (HI, below) is full. Read and written by plain
; absolute addressing, so anywhere in bank 1 does.
        .segment "CODE"         ; (CODE2 is full: these tables are read by plain absolute addressing, anywhere in bank 1 does)
drbcomp_l:                      ; (FAR dr_init calls it by jsl: jsr drbcomp, rtl)
        jsr drbcomp
        rtl
tri0_l: jsr tri0                ; (FAR dr_init: the opening list's composition at k = 0)
        rtl

        .segment "CODE3"
; ------------------------------------------------- CODE3: bank 1 $D700-$D7FF
; ap_copy: hr_appr's first step. The strips, list 0's body and list 1's body
; (their homes in linear RAM, HR_APLIN) go into the approach's VRAM scratch
; (dest = source - $3A4000, the same offset). They are NOT one run: the VRAM
; between them holds list 0's tail ($75B91, the pillar and cockpit-top BCBs
; put there at boot), which must not be overwritten, and its linear RAM
; counterpart is garbage. The table below has the ranges, each inside one 4K
; MEMAC window bank: HR_APLIN offset, byte count, window bank. ap_copy copies
; the next range (4K at most) on each call; apcbk = its entry, apcs = bytes
; done in it. A8 X8, DBR = 1 in and out; C set: all copied (hr_appr keeps
; H0_APINIT 0 until then). Both are 0 again when done: the next approach
; copies afresh.
AP_NCH  = 12                    ; (step 1: strips 4, list 0 body 2 + tail 2, list 1 body 2 + tail 2)
ap_copy:
        jsr memon               ; MEMAC A on (put back as found)
        lda #^HR_APLIN          ; wmove's source bank
        sta wmvb
        rep #$30
        .a16
        .i16
        lda apcbk
        and #$00FF
        tax
        cpx #AP_NCH
        bcc :+                  ; (the fix's apsav store pushed @done out of range)
        sep #$20
        .a8
        jmp @done
        .a16
:       txa
        asl a
        asl a
        asl a                   ; the entry (8 bytes)
        tay
        lda ap_ctab+2,y         ; its bytes left
        sec
        sbc apcs
        cmp #AP_CPYN            ; a 4K bank a call
        bcc :+
        lda #AP_CPYN
:       sta apcnt
        sta apsav
        sep #$20
        .a8
        lda ap_ctab+4,y         ; its window bank (step 1: the full MBANK value: the lists are in $0A000..)
        sta f:VB_MBANK
        lda ap_ctab+5,y         ; its source bank (linear RAM HR_APLIN's, or the tails' cart bank)
        sta wmvb
        rep #$20
        .a16
        lda ap_ctab,y           ; its source offset in HR_APLIN (and, bits
        clc                     ; 0-11, its offset in the window)
        adc apcs
        adc #(HR_APLIN & $FFFF) ; (the offset in its bank: wmove's X)
        tax
        lda ap_ctab,y
        and #$0FFF
        clc
        adc apcs
        tay
        lda apsav
        jsr wmove               ; (A16 X16)
        rep #$20
        .a16
        lda apcs
        clc
        adc apsav
        sta apcs
        lda apcbk
        and #$00FF
        asl a
        asl a
        asl a
        tay
        lda ap_ctab+2,y
        cmp apcs
        bne @x                  ; this entry's rest: the next call
        stz apcs                ; entry done: the next one from its start
        sep #$20                ; (without this the next entry's count was
        .a8                     ; 0 -> wmove's MVN moved 64K over bank 0)
        inc apcbk
        lda apcbk
        cmp #AP_NCH
        bne @x
@done:  stz apcbk               ; (0 again: the next approach copies afresh)
        stz apcs
        stz apcs+1
        jsr memoff
        sep #$10
        .i8
        sec
        rts
@x:     jsr memoff
        sep #$10
        .i8
        clc
        rts

apcnt:  .word 0
apsav:  .word 0                 ; apcnt's value before the loop counts it down

; wmove: A16 bytes (1..$1000) from wmvb:X (linear RAM) into the MEMAC A window
; at offset Y (bank 0, $7000 + Y; the window bank already selected). MVN
; leaves X past the source run. A16 X16 in; DBR kept (MVN sets it to 0).
        .a16
        .i16
wmove:  pha
        tya
        clc
        adc #<WINDOW + (>WINDOW << 8)
        tay
        pla
        dec a                   ; (MVN moves A + 1 bytes)
        phb
        .byte $54, $00          ; mvn: dest bank 0 (the window), source bank:
wmvb:   .byte $40               ; (set by dr_copy / ap_copy)
        plb
        rts

        .segment "CODE"

; ap_ctab (step 1; in CODE: CODE3 is full): HR_APLIN offset (bits 0-11 = the dest offset in the window), bytes, window bank
; (MBANK value), source bank. The strips (VRAM HR_APSTR), list 0's 336 column BCBs and its tail, list 1's the same. A tail comes
; from the cart bank HR_APTAILB (build/aptail.bin at $4000 + HR_APTO0 / HR_APTO1: the same offsets in the window).
ap_ctab:
        .word $0000, $1000
        .byte (HR_APSTR >> 12) | $80, ^HR_APLIN, 0, 0
        .word $1000, $1000
        .byte ((HR_APSTR >> 12) + 1) | $80, ^HR_APLIN, 0, 0
        .word $2000, $1000
        .byte ((HR_APSTR >> 12) + 2) | $80, ^HR_APLIN, 0, 0
        .word $3000, $0800
        .byte ((HR_APSTR >> 12) + 3) | $80, ^HR_APLIN, 0, 0
        .word $4001, $0FFF
        .byte HR_APBK0, ^HR_APLIN, 0, 0
        .word $5000, $0B91
        .byte HR_APBK0 + 1, ^HR_APLIN, 0, 0
        .word HR_APTO0, $1000 - (HR_APTO0 & $FFF)
        .byte HR_APBK0 + 1, HR_APTAILB, 0, 0
        .word HR_APTO0 + $1000 - (HR_APTO0 & $FFF), HR_APTLEN - ($1000 - (HR_APTO0 & $FFF))
        .byte HR_APBK0 + 2, HR_APTAILB, 0, 0
        .word $6001, $0FFF
        .byte HR_APBK1, ^HR_APLIN, 0, 0
        .word $7000, $0B91
        .byte HR_APBK1 + 1, ^HR_APLIN, 0, 0
        .word HR_APTO1, $1000 - (HR_APTO1 & $FFF)
        .byte HR_APBK1 + 1, HR_APTAILB, 0, 0
        .word HR_APTO1 + $1000 - (HR_APTO1 & $FFF), HR_APTLEN - ($1000 - (HR_APTO1 & $FFF))
        .byte HR_APBK1 + 2, HR_APTAILB, 0, 0

; ------------------------------------------------- FAR: bank $10 $1000 (hires.bin.4)
; The bay-door code: runs only outside flight. PBR = $10, DBR = 1 (hr_door's dbr1; its
; data and variables are bank 1, absolute), labels 16-bit ($1000 +). Entry: f_hr_door
; (hr_door's jml stub); it ends in rtl. memon / memoff / wmove are private copies
; (jsr cannot reach bank 1); wmove's operand fwmvb is the far copy's own (ap_copy
; keeps wmvb); drbcomp (CODE2) by jsl through drbcomp_l.
        .segment "FAR"
        .a16
        .i16
        jmp dkup                ; $1000 .. (tbd.s: TBD_FAR + 0 / 3 / 6)
        jmp dkstep
        jmp dkreset
        jmp fvbi                ; $1009 (panel.s pvbi_f: jsl $101009)
        jmp fvpopen             ; $100C (opt.s: jsl $10100C) the options page opens: the fades' side
        jmp fvpclose            ; $100F (opt.s: jsl $10100F) the options page closes
f_hr_door:
        dbr1
        sep #$30
        .a8
        .i8
        lda drpre               ; the docking door was shown: the bay's door starts afresh (the flight and the docking used its VRAM; the old
        beq :+                  ; text-change restart is gone), whatever step the door screen was left at
        lda #0
        sta f:H0_DRSTEP
:       lda f:H0_DRSTEP
        bne @st
        lda drpass              ; the door starts afresh (a flight, a docking): the next door's upload and a scroll are void; a stale
        ora scnew               ; second pass would otherwise go on with the old line counters
        ora scst
        beq :+
        lda #0
        sta drpass
        sta drpass+1
        sta scnew
        sta scst
        sta scpend
        sta drline
        sta drofs
        sta drofs+1
        lda #HR_DRL1
        sta drlim
        rep #$20
        .a16
        lda #HR_DRXDL
        sta scxdl
        sep #$20
        .a8
:       lda drpre               ; the docking door was shown: the bay's picture copy goes on after its first lines; the tube picture
        beq :+                  ; keeps showing the door (and is not marked stale) until the bay is drawn
        lda #0
        sta drpre
        lda #1
        sta drdock
        lda #HR_DRLINES
        sta drline
        rep #$20
        .a16
        lda #HR_DRLINES * HR_W
        sta drofs
        lda #HR_TBXDL
        sta scxdl
        sep #$20
        .a8
:       lda drdock
        bne @nrst
        jsl HR_TBDRST           ; the tunnel door's restore first
        cmp #1
        bne @nrst
        jmp @show
@nrst:
        jsr dr_copy             ; the copy, DR_CPYN lines a VBI
        bcc @show               ; (still being filled: keep showing it)
        jsr dr_init             ; the pillars and the score stamped, k = 0's composition, the game's text saved and hidden
        lda #1
        sta f:H0_DRSTEP
        bra @show
@st:    cmp #1
        bne @idle
        lda f:VB_BLIT           ; 1: once the blitter is idle (the pillar list) the palettes and the level number's digits
        bne @show
        jsr dr_pal3
        jsr dr_digits
        lda #2
        sta f:H0_DRSTEP
        lda drdock              ; the bay's picture is ready: the tube picture may go stale, the work image shows
        beq @show
        lda #0
        sta drdock
        rep #$20
        .a16
        lda #HR_DRXDL
        sta scxdl
        sep #$20
        .a8
        jsl HR_TBDRST
        bra @show
@idle:  lda scst                ; drawn: a scroll running? the game's level changed (the scroll), its text (hide it again)? the next door's upload
        beq :+
        jsr sc_run
        bra @show
:       jsr dr_cmp
        lda scst
        bne @show
        jsr sc_up
@show:  jsl BRF_DOOR              ; the pilot brief (brf.s, the first bay after power-on): C set = its band's list runs, the lists below wait
        bcs @nb
        lda f:H0_DRSTEP         ; step 4a: the image is there (the copy is done): the window triangles' composition (one VBI) and the live score
        beq @nb                 ; (the next: the rectangle restored, the cells stamped again; panel.s pscore keeps them current), each only
        lda scst                ; with an idle blitter (not while a scroll composes: its list does both)
        bne @nb
        lda f:VB_BLIT
        bne @nb
        lda f:$000014           ; RTCLOK parity
        lsr a
        bcs @sc
        lda #<HR_DRTRIB
        sta f:VB_BLADR
        lda #>HR_DRTRIB
        sta f:VB_BLADR+1
        bra @bl
@sc:    lda f:$07C031           ; panel.s tbst: the tube image's clean score rectangle (the list also restamps the tube's score) is saved once the
        bne @nb                 ; upload is complete
        lda #<HR_DRSCB
        sta f:VB_BLADR
        lda #>HR_DRSCB
        sta f:VB_BLADR+1
@bl:    lda #0                  ; (both lists are in bank 0)
        sta f:VB_BLADR+2
        lda #1
        BSTART 13
@nb:    rep #$20                ; the work image (dr_copy fills it, the game's
        .a16                    ; own screen never), or a scroll buffer
        lda scxdl
        sta f:H0_VBSX           ; (blank ANTIC step 2: into hook0's shadow, committed at the next VBI's start)
        sep #$20
        .a8
        ldx #0                  ; (the scroll's XDLs are in draw-buffer-free permanent VRAM, bank ^HR_SCXDL0; the others in bank 0)
        rep #$20
        .a16
        lda scxdl
        cmp #HR_SCXDL0 & $FFFF
        beq :+
        cmp #HR_SCXDL1 & $FFFF
        bne :++
:       ldx #^HR_SCXDL0
:       sep #$20
        .a8
        txa
        sta f:H0_VBSX+2
        jsl BRF_XDL             ; the pilot brief: its XDL (the band) and colours instead, while it shows
        rep #$30
        plb
        rtl

        .a8
        .i8
; step 1: palette 3
dr_pal3:
        lda f:FDM               ; boot fade-in: panel.s writes these colours (scaled) until the screen is complete
        beq :+
        rts
:       lda #3
        sta f:VB_PSEL
        rep #$10
        .i16
        ldx #0
@pal:   lda dr_pal,x
        sta f:VB_CSEL
        lda dr_pal+1,x
        sta f:VB_CR
        lda dr_pal+2,x
        sta f:VB_CG
        lda dr_pal+3,x
        sta f:VB_CB
        inx
        inx
        inx
        inx
        cpx #HR_DRNPAL * 4
        bne @pal
        lda #2                  ; step 4a: palette 2 too: the doors' colours in the dashboard's window triangles (the boxes: entries 91..)
        sta f:VB_PSEL
        ldx #0
@pl2:   lda dr_pal2,x
        sta f:VB_CSEL
        lda dr_pal2+1,x
        sta f:VB_CR
        lda dr_pal2+2,x
        sta f:VB_CG
        lda dr_pal2+3,x
        sta f:VB_CB
        inx
        inx
        inx
        inx
        cpx #HR_DRNPAL2 * 4
        bne @pl2
        lda #3                  ; (palette 3 selected after, as it was)
        sta f:VB_PSEL
        sep #$10
        .i8
        rts

; step 0: the door's pristine image (linear RAM, HR_DRBASE) into the work
; image, DR_CPYN lines a VBI (MEMAC A on while copying, put back as found):
; lines 0..HR_DRLINES - 1, then the window triangles' boxes (HR_DRTLN more lines, from
; linear RAM HR_DRBASE + HR_DRLINES * HR_W: the cart's drtri.bin), into DR_BUF.. (step 4a). A8 X8 in and out; C set: all
; copied.
dr_copy:
        jsr fmemon
        lda drpass
        beq :+
        lda #^HR_SCLIN          ; the second pass: the next door's cart home
        bra :++
:       lda #^HR_DRBASE         ; wmove's source bank
:       sta f:FAR_BASE + fwmvb  ; (the far copy of wmove's operand)
        lda #DR_CPYN
        sta drnl
@line:  lda drline
        cmp drlim
        bcc :+
        jmp @x
:       rep #$30                ; the work image (step 4a: the 122 lines, then the triangles' boxes, one run): DR_BUF + the image's offset
        .a16
        .i16
        lda drpass
        beq @p1
        lda #(HR_SCNEW & $FFFF) ; step 5a, the second pass: the next door's lines into draw buffer 0 (the offset in the cart's bank $42: drofs)
        sta drda
        lda #$0080 | (^HR_SCNEW << 4)
        sta drbse
        lda drofs
        bra @sel
@p1:    lda #(HR_DRBUF & $FFFF)
        sta drda
        lda #$0080 | (^HR_DRBUF << 4)
        sta drbse
        lda drofs
        cmp #HR_DRLINES * HR_W
        bcc @sel
        sbc #HR_DRLINES * HR_W  ; (carry set) step 4b: the extension (the lower door's boxes, the digit blocks) goes to HR_DRTRB
        pha
        lda #(HR_DRTRB & $FFFF)
        sta drda
        lda #$0080 | (^HR_DRTRB << 4)
        sta drbse
        pla
@sel:   clc                     ; A = the offset within the region
        adc drda
        sta drda                ; the line's first byte in VRAM
        and #$F000              ; 4K bank: its bits 16-19 + the base's
        xba
        lsr a
        lsr a
        lsr a
        lsr a
        ora drbse
        sep #$20
        .a8
        sta drbnk
        sta f:VB_MBANK
        rep #$20
        .a16
        lda drda
        and #$0FFF
        sta drda                ; the window offset
        lda #$1000
        sec
        sbc drda                ; room left in this 4K bank
        cmp #HR_W
        bcc :+
        lda #HR_W
:       sta drend2              ; the first run's length
        ldx drofs
        ldy drda
        jsr fwmove              ; (X: the next source byte)
        lda #HR_W
        sec
        sbc drend2
        beq :+                  ; all of the line in this bank
        sta drend2
        sep #$20
        .a8
        inc drbnk               ; the rest from the next bank's start
        lda drbnk
        sta f:VB_MBANK
        rep #$20
        .a16
        ldy #0
        lda drend2
        jsr fwmove
:
        lda drofs
        clc
        adc #HR_W
        sta drofs
        sep #$20
        .a8
        inc drline
        dec drnl
        beq :+
        jmp @line
:
@x:     jsr fmemoff              ; MEMAC A back
        sep #$10
        .i8
        lda drline
        cmp drlim
        bcs @done
        clc
        rts
@done:  lda #0                  ; (the next door screen copies afresh)
        sta drline
        sta drofs
        sta drofs+1
        sec
        rts

; step 0, once the copy is done: the pillars and the score over the picture (drbcomp), the triangles' composition for k = 0 (tri0), then the game's
; text saved and hidden
dr_init:
        jsl $010000 + drbcomp_l ; (bank 1: jsr drbcomp, rtl) the door's pillars and score stamped
        jsl $010000 + tri0_l    ; (bank 1: jsr tri0, rtl) the opening list's composition at k = 0
; the game's text rows saved, its text pixels hidden (7 -> 1): ours replaces them
dr_hide:
        rep #$10
        .i16
        ldx #0                  ; the text rows: save, hide (7 -> 1), keep
@tx:    lda f:DR_PIC + DR_TROW * 46,x
        sta DRT,x
        cmp #$88                ; (background: as it is)
        beq @keep
        sta drtmp
        and #$F0
        cmp #$70
        bne :+
        lda drtmp
        and #$0F
        ora #$10
        sta drtmp
:       lda drtmp
        and #$0F
        cmp #$07
        bne :+
        lda drtmp
        and #$F0
        ora #$01
        sta drtmp
:       lda drtmp
        sta f:DR_PIC + DR_TROW * 46,x
@keep:  sta DRC,x
        inx
        cpx #DR_TN
        bne @tx
        sep #$10
        .i8
        rts

; the level number: the game's level $6D (at most 99) as two digits, the digit blocks (21 x 22, on the plate's flat fill; VRAM at HR_DRDIG) placed
; onto the work image by the 2 BCBs at HR_DRDBCB (their sources patched here). A8 X8; the blitter idle (else: C clear, nothing done).
dr_digits:
        lda f:VB_BLIT
        beq :+
        clc
        rts
:       lda f:$00006D
        cmp #100
        bcc :+
        lda #99
:       sta drlvl               ; (step 5a: what the door shows now)
        ldx #0
:       cmp #10
        bcc :+
        sbc #10                 ; (carry set)
        inx
        bra :-
:       sta drdg+1              ; units, tens
        stx drdg
        jsr fmemon
        lda #$80 | (HR_DRDBCB >> 12)
        sta f:VB_MBANK
        rep #$30
        .a16
        .i16
        lda drdg
        and #$00FF
        asl a
        tax
        lda dr_dsrc,x
        sta f:WINDOW + (HR_DRDBCB & $FFF)
        lda drdg+1
        and #$00FF
        asl a
        tax
        lda dr_dsrc,x
        sta f:WINDOW + (HR_DRDBCB & $FFF) + 21
        sep #$30
        .a8
        .i8
        jsr fmemoff
        lda #<HR_DRDBCB
        sta f:VB_BLADR
        lda #>HR_DRDBCB
        sta f:VB_BLADR+1
        lda #^HR_DRDBCB
        sta f:VB_BLADR+2
        lda #1
        BSTART 14
        sec
        rts

; (step 5a) idle, nothing scrolling: the game's level $6D (at most 99) changed from the one the door shows (drlvl)? then the level scroll when the
; next door image is uploaded (scnew), else the door starts afresh (the old restart: the new digits are placed by step 1). The game's text rows
; no longer restart the door (the game rewrites them while it changes the level: they are only hidden again, 7 -> 1).
dr_cmp: lda f:$00006D
        cmp #100
        bcc :+
        lda #99
:       cmp drlvl
        beq @text
        lda scnew
        bne sc_start
        lda #0                  ; (no next door yet: the old way)
        sta f:H0_DRSTEP
        rts
@text:  rep #$30
        .a16
        .i16
        ldx #DR_TN - 2
:       lda f:DR_PIC + DR_TROW * 46,x
        cmp DRC,x
        bne @chg
        dex
        dex
        bpl :-
        sep #$30
        .a8
        .i8
        rts
        .a16
        .i16
@chg:   sep #$30                ; the game wrote another text: hide it (and keep what is there to see changes)
        .a8
        .i8
        jmp dr_hide

; the scroll starts: the new level's digit blocks onto the next door image (list SC_PRE, sources patched here; the blitter idle, else the
; next VBI), then sc_run composes. A8 X8.
sc_start:
        lda f:VB_BLIT
        beq :+
        rts
:       lda f:$00006D
        cmp #100
        bcc :+
        lda #99
:       sta drlvl
        ldx #0
:       cmp #10
        bcc :+
        sbc #10                 ; (carry set)
        inx
        bra :-
:       sta drdg+1              ; units, tens
        stx drdg
        jsr fmemon
        lda #$80 | (HR_SCPRE >> 12)
        sta f:VB_MBANK
        rep #$30
        .a16
        .i16
        lda drdg
        and #$00FF
        asl a
        tax
        lda dr_dsrc,x
        sta f:WINDOW + (HR_SCPRE & $FFF)
        lda drdg+1
        and #$00FF
        asl a
        tax
        lda dr_dsrc,x
        sta f:WINDOW + (HR_SCPRE & $FFF) + 21
        sep #$30
        .a8
        .i8
        jsr fmemoff
        lda #<HR_SCPRE
        sta f:VB_BLADR
        lda #>HR_SCPRE
        sta f:VB_BLADR+1
        lda #^HR_SCPRE
        sta f:VB_BLADR+2
        lda #1
        BSTART 15
        sta scst
        lda #0
        sta scn
        sta scn+1
        sta scpend
        sta scbuf
        rts

; the scroll, one call a VBI (A8 X8): a finished compose list's buffer is shown (its XDL), then every 2nd VBI the next update is composed into the
; other buffer (sc_patch); after the last update's picture is shown it is copied into the work image (list SC_END), and then the door is as
; before (the game's text hidden again, the work image's XDL).
sc_run: lda f:VB_BLIT
        beq :+
        rts
:       lda scst
        cmp #2
        bne @run
        rep #$20                ; the copy into the work image is done: back to the work image
        .a16
        lda #HR_DRXDL
        sta scxdl
        sep #$20
        .a8
        lda #0
        sta scst
        jmp dr_hide
@run:   lda scpend
        beq @upd
        lda #0
        sta scpend
        rep #$20
        .a16
        lda scpb                ; (the byte after it: scbuf, ignored below)
        and #$00FF
        beq :+
        lda #HR_SCXDL1 & $FFFF
        bra :++
:       lda #HR_SCXDL0 & $FFFF
:       sta scxdl
        lda scn
        cmp #HR_SCU + 1
        sep #$20
        .a8
        bcc @upd
        jmp sc_finish           ; (the last update's picture is on screen)
@upd:   lda f:$000014           ; every 2nd VBI
        lsr a
        bcs @r
        jsr sc_patch
        lda scbuf
        sta scpb
        eor #1
        sta scbuf
        lda #1
        sta scpend
        rep #$20
        .a16
        inc scn
        sep #$20
        .a8
@r:     rts

; update scn: its fields (hires.s's sc_tab, genhr.py sc_fields) into the compose list's BCBs, the destination buffer's bank, the list started.
        .macro SCW src, dst
        lda f:FAR_BASE + sc_tab + src,x
        sta f:WINDOW + (HR_SCLIST & $FFF) + dst
        .endmacro
sc_patch:
        jsr fmemon
        lda #$80 | (HR_SCLIST >> 12)
        sta f:VB_MBANK
        rep #$30
        .a16
        .i16
        lda scn
        asl a
        asl a
        asl a
        asl a
        asl a
        tax                     ; the table's row: 32 bytes an update
        SCW 0, 0 * 21 + 0       ; P1: the next door's rows -> the buffer's first lines
        SCW 2, 0 * 21 + 6
        SCW 4, 0 * 21 + 14
        SCW 8, 1 * 21 + 0       ; P2: the work image's (or the next door's last line) -> the rest
        SCW 6, 1 * 21 + 2
        SCW 10, 1 * 21 + 6
        SCW 12, 1 * 21 + 14
        SCW 14, 8 * 21 + 0      ; the window triangles' pieces: the next door's rows (left, then right: + the box offsets)
        clc
        adc #HR_APTR0
        sta f:WINDOW + (HR_SCLIST & $FFF) + 9 * 21 + 0
        lda f:FAR_BASE + sc_tab + 16,x
        sta f:WINDOW + (HR_SCLIST & $FFF) + 8 * 21 + 6
        clc
        adc #HR_TRWR
        sta f:WINDOW + (HR_SCLIST & $FFF) + 9 * 21 + 6
        lda f:FAR_BASE + sc_tab + 18,x
        sta f:WINDOW + (HR_SCLIST & $FFF) + 8 * 21 + 14
        sta f:WINDOW + (HR_SCLIST & $FFF) + 9 * 21 + 14
        lda f:FAR_BASE + sc_tab + 20,x      ; ... the work image's rows
        sta f:WINDOW + (HR_SCLIST & $FFF) + 10 * 21 + 0
        clc
        adc #HR_APTR0
        sta f:WINDOW + (HR_SCLIST & $FFF) + 11 * 21 + 0
        lda f:FAR_BASE + sc_tab + 22,x
        sta f:WINDOW + (HR_SCLIST & $FFF) + 10 * 21 + 6
        clc
        adc #HR_TRWR
        sta f:WINDOW + (HR_SCLIST & $FFF) + 11 * 21 + 6
        lda f:FAR_BASE + sc_tab + 24,x
        sta f:WINDOW + (HR_SCLIST & $FFF) + 10 * 21 + 14
        sta f:WINDOW + (HR_SCLIST & $FFF) + 11 * 21 + 14
        lda f:FAR_BASE + sc_tab + 26,x      ; ... the lower door's rows below the view (DR_TRB)
        sta f:WINDOW + (HR_SCLIST & $FFF) + 12 * 21 + 0
        clc
        adc #HR_TRRS
        sta f:WINDOW + (HR_SCLIST & $FFF) + 13 * 21 + 0
        lda f:FAR_BASE + sc_tab + 28,x
        sta f:WINDOW + (HR_SCLIST & $FFF) + 12 * 21 + 6
        clc
        adc #HR_TRWR
        sta f:WINDOW + (HR_SCLIST & $FFF) + 13 * 21 + 6
        lda f:FAR_BASE + sc_tab + 30,x
        sta f:WINDOW + (HR_SCLIST & $FFF) + 12 * 21 + 14
        sta f:WINDOW + (HR_SCLIST & $FFF) + 13 * 21 + 14
        lda scbuf               ; the destination buffer's bank (draw buffer 2 / 3): word (bank, step low 0)
        and #$00FF
        clc
        adc #HR_SCV0 >> 16
        sta f:WINDOW + (HR_SCLIST & $FFF) + 0 * 21 + 8
        sta f:WINDOW + (HR_SCLIST & $FFF) + 1 * 21 + 8
        sta f:WINDOW + (HR_SCLIST & $FFF) + 7 * 21 + 8
        sep #$20                ; 5 / 6, the arcs (2026-11-20): the bank byte only, their destination steps are sheared (STEP -+ 1)
        .a8
        sta f:WINDOW + (HR_SCLIST & $FFF) + 5 * 21 + 8
        sta f:WINDOW + (HR_SCLIST & $FFF) + 6 * 21 + 8
        sep #$30
        .a8
        .i8
        jsr fmemoff
        lda #<HR_SCLIST
        sta f:VB_BLADR
        lda #>HR_SCLIST
        sta f:VB_BLADR+1
        lda #^HR_SCLIST
        sta f:VB_BLADR+2
        lda #1
        BSTART 16
        rts

; the last picture (buffer scpb) is on screen: the list SC_END copies it into the work image (its source bank patched), scst = 2 while it runs
sc_finish:
        jsr fmemon
        lda #$80 | (HR_SCEND >> 12)
        sta f:VB_MBANK
        lda scpb
        clc
        adc #HR_SCV0 >> 16
        sta f:WINDOW + (HR_SCEND & $FFF) + 2
        jsr fmemoff
        lda #<HR_SCEND
        sta f:VB_BLADR
        lda #>HR_SCEND
        sta f:VB_BLADR+1
        lda #^HR_SCEND
        sta f:VB_BLADR+2
        lda #1
        BSTART 17
        lda #2
        sta scst
        rts

; the next door image's background upload (scnew = 0, the door drawn: DRSTEP 2): dr_copy's second pass, DR_CPYN lines a VBI; A8 X8
sc_up:  lda scnew
        bne @r
        lda f:H0_DRSTEP         ; (only with the door drawn)
        cmp #2
        bne @r
        lda drpass
        bne @go
        lda #1                  ; start the pass: the cart's bank $42 from line 0, into draw buffer 0
        sta drpass
        lda #0
        sta drline
        sta drofs
        sta drofs+1
        lda #HR_SCNL
        sta drlim
@go:    jsr dr_copy
        bcc @r
        lda #0                  ; done (dr_copy reset the counters)
        sta drpass
        lda #HR_DRL1
        sta drlim
        lda #1
        sta scnew
@r:     rts

; the far copies of memon / memoff / wmove (see the CODE ones)
        .a8
        .i8
; MEMAC A on for a copy (far copy of memon for dr_copy): the control as found (drmcs,
; drmcr), CPU access, 4K at $7000 ($78). A8 in and out, DBR = 1. The bank
; selector is set before each use of the window, so it is not kept.
fmemon:  lda f:MCTLSH
        sta drmcs
        lda f:VB_MCTL
        sta drmcr
        lda #$78
        sta f:MCTLSH            ; (copy for nmi816.inc)
        sta f:VB_MCTL
        rts

; MEMAC A back as found (off between the calls). A8 in and out.
fmemoff: sep #$20
        .a8
        lda drmcs
        sta f:MCTLSH
        lda drmcr
        sta f:VB_MCTL
        rts


        .a16
        .i16
fwmove: pha
        tya
        clc
        adc #<WINDOW + (>WINDOW << 8)
        tay
        pla
        dec a                   ; (MVN moves A + 1 bytes)
        phb
        .byte $54, $00          ; mvn: dest bank 0 (the window), source bank:
fwmvb:  .byte $40               ; (set by dr_copy)
        plb
        rts

; ---- step 5b: the docking door (tbd.s calls these by jsl; A8 X8, DBR = 1) ----
        .a8
        .i8
dkreset:
        lda #0
        sta dkst
        sta dkoff
        sta dkoff+1
        sta dkoffb
        sta dkdone
        sta dkdone+1
        sta dkpend
        sta drpre
        lda #$FF
        sta dklast
        rtl

; every VBI of the docking tube: the tube picture's tail (score, pillars) after a door list; the store (1 KB a VBI), then the work image's picture
dkup:   lda dkpend
        beq @u
        lda f:VB_BLIT
        bne @u
        lda #0
        sta dkpend
        lda #<HR_TBPH
        sta f:VB_BLADR
        lda #>HR_TBPH
        sta f:VB_BLADR+1
        lda #0
        sta f:VB_BLADR+2
        lda #1
        BSTART 18
@u:     lda dkst
        beq @begin
        cmp #1
        bne :+
        jmp @store
:       cmp #2
        bne :+
        jmp @full
:       rtl
@begin: lda #1
        sta dkst
        rtl
@store: jsr fmemon
        lda dkoffb
        clc
        adc #^HR_DKLIN
        sta f:FAR_BASE + fwmvb
        rep #$30
        .a16
        .i16
        lda dkoff               ; the VRAM window's 4K bank: $80 | (HR_DKBASE + offset) >> 12
        and #$F000
        xba
        lsr a
        lsr a
        lsr a
        lsr a
        sta dkt
        lda dkoffb
        and #$00FF
        asl a
        asl a
        asl a
        asl a
        clc
        adc dkt
        clc
        adc #$80 | (HR_DKBASE >> 12)
        sep #$20
        .a8
        sta f:VB_MBANK
        rep #$20
        .a16
        lda dkoff
        and #$0FFF
        tay                     ; the window offset (4K steps are 4K-bank aligned)
        ldx dkoff               ; the source offset in its bank
        lda #4096
        jsr fwmove
        lda dkdone
        clc
        adc #16
        sta dkdone
        lda dkoff
        clc
        adc #4096
        sta dkoff
        sep #$30
        .a8
        .i8
        bcc :+                  ; (carry: the offset passed 64K)
        inc dkoffb
:       jsr fmemoff
        rep #$20
        .a16
        lda dkdone
        cmp #HR_DKLEN / 256
        sep #$20
        .a8
        bcc @r
        lda #0                  ; the store is there: the work image's picture next (dr_copy, the first HR_DRLINES lines only)
        sta drpass
        sta drpass+1
        sta drline
        sta drofs
        sta drofs+1
        lda #HR_DRLINES
        sta drlim
        lda #2
        sta dkst
@r:     rtl
@full:  jsr dr_copy
        bcc @r
        lda #HR_DRL1
        sta drlim
        lda #1
        sta drpre
        lda #3
        sta dkst
        rtl

; the door of step A (0..HR_DKN - 1): its image, if uploaded (else the largest smaller one that is): palette, frame and rim, scaled door, level digits
; ($6D, the completed level), the list started (the tail follows from dkup when it is done). C set: drawn.
dkstep: sta dkk
        rep #$30
        .a16
        .i16
        lda dkk
        and #$00FF
        tax
        lda f:FAR_BASE + dk_map,x
        and #$00FF
        sta dkj
@try:   lda dkj
        cmp #HR_DKN - 1
        bne @img
        lda dkst                ; the last step: the work image's picture
        cmp #3
        beq @ok
        bra @dec
@img:   asl a
        tax
        lda f:FAR_BASE + dk_end,x
        cmp dkdone
        beq @ok
        bcc @ok
@dec:   lda dkj
        beq @none
        dec a
        sta dkj
        bra @try
@none:  sep #$30
        .a8
        .i8
        clc
        rtl
        .a16
        .i16
@ok:    sep #$30
        .a8
        .i8
        lda dkj
        cmp dklast
        bne :+
        sec                     ; (already there)
        rtl
:       sta dklast
        lda #2                  ; palette 2: the door's faded colours, the frame, the rim
        sta f:VB_PSEL
        rep #$30
        .a16
        .i16
        lda dkj
        and #$00FF
        xba
        lsr a
        lsr a                   ; * 64
        tax
        sep #$20
        .a8
@pal:   lda f:FAR_BASE + dk_pal,x
        sta f:VB_CSEL
        lda f:FAR_BASE + dk_pal+1,x
        sta f:VB_CR
        lda f:FAR_BASE + dk_pal+2,x
        sta f:VB_CG
        lda f:FAR_BASE + dk_pal+3,x
        sta f:VB_CB
        inx
        inx
        inx
        inx
        txa
        and #$3F
        bne @pal
        jsr fmemon
        lda #$80 | (HR_DKLIST >> 12)
        sta f:VB_MBANK
        rep #$30
        .a16
        .i16
        lda dkj                 ; the list: j * 126 = j * 128 - j * 2
        and #$00FF
        asl a
        sta dkt
        asl a
        asl a
        asl a
        asl a
        asl a
        asl a
        sec
        sbc dkt
        clc
        adc #dk_list
        tax                     ; the source: bank $10
        sep #$20
        .a8
        lda #^FAR_BASE
        sta f:FAR_BASE + fwmvb
        rep #$20
        .a16
        ldy #HR_DKLIST & $FFF
        lda #6 * 21
        jsr fwmove
        lda dkj                 ; docking step 2: the last step's list goes on (genhr dk_ext): the work image copied over the tube picture
        and #$00FF              ; in bands, each with its pillars (the first with the score), then the window triangles: no bare door frame
        cmp #HR_DKN - 1
        bne @noext
        ldx #dk_ext             ; (bank $10, as dk_list)
        ldy #(HR_DKLIST & $FFF) + 6 * 21
        lda #HR_DKNEXT * 21
        jsr fwmove
@noext:
        lda dkj                 ; the digits' sources (steps that have them: the first block's bank byte is not 0): j * 30
        and #$00FF
        asl a
        sta dkt
        asl a
        asl a
        asl a
        asl a
        sec
        sbc dkt
        sta dkj                 ; (the table row; dkj is not needed any more)
        tax
        sep #$20
        .a8
        lda f:FAR_BASE + dk_dsrc + 2,x
        beq @nodig
        lda f:$00006D           ; the completed level (the game's pass increments it later), at most 99
        cmp #100
        bcc :+
        lda #99
:       ldy #0
:       cmp #10
        bcc :+
        sbc #10
        iny
        bra :-
:       sta dkk                 ; units
        sty dkt                 ; tens
        rep #$20
        .a16
        lda dkt                 ; (the tens in the low byte)
        and #$00FF
        sta dkt
        asl a
        clc
        adc dkt                 ; * 3
        clc
        adc dkj
        tax
        lda f:FAR_BASE + dk_dsrc,x
        sta f:WINDOW + (HR_DKLIST & $FFF) + 4 * 21
        lda f:FAR_BASE + dk_dsrc + 1,x
        sta f:WINDOW + (HR_DKLIST & $FFF) + 4 * 21 + 1
        lda dkk
        and #$00FF
        sta dkt
        asl a
        clc
        adc dkt
        clc
        adc dkj
        tax
        lda f:FAR_BASE + dk_dsrc,x
        sta f:WINDOW + (HR_DKLIST & $FFF) + 5 * 21
        lda f:FAR_BASE + dk_dsrc + 1,x
        sta f:WINDOW + (HR_DKLIST & $FFF) + 5 * 21 + 1
@nodig: sep #$30
        .a8
        .i8
        jsr fmemoff
        lda #<HR_DKLIST
        sta f:VB_BLADR
        lda #>HR_DKLIST
        sta f:VB_BLADR+1
        lda #^HR_DKLIST
        sta f:VB_BLADR+2
        lda #1
        BSTART 19
        sta dkpend
        lda dklast              ; (the last step's list ran the tail itself: again it would save the stamped score rectangle as the clean one)
        cmp #HR_DKN - 1
        bne @tl
        stz dkpend
@tl:    sec
        rtl

; ---- the attract switch's fades: the bay <-> the game's level / score screen ----
; The game's own attract (E2 reaches $80 with the tune over, $605A: its restart $6062 / $3D31 shows the title / score screen) is
; faded: panel.s pvbi_f calls fvbi every VBI (jsl $101009; the VBI before hr_tube). The bay is held (E2 parked at $7F) while its
; palettes 2 / 3 fade out (FDS1 / FDA: panel.s pphp2 writes them, FDM = 3), palette 0 goes black (FPM = 1), the timer is released
; ($80), the game switches (chain = the text VBI): its colour shadows COLOR0..4 (luminance nibbles) are held black and fade in (25 VBIs; the
; text screen is plain GTIA, the overlay is off there, so the VBXE palettes do not reach it). Back in the bay (START at the
; screen) the boot's black-until-ready + fade-in is armed again (FDM = 1: the door is redrawn unseen). START (the doors opening)
; or any input stops the fade-out at once. SELECT / START elsewhere: no fade except the bay's own fade-in after a text screen.
        .a16
        .i16
fvbi:   php
        dbr1
        sep #$30
        .a8
        .i8
        jsr fv_main
        plb
        plp
        rtl

fv_main:
        jsl BRF_WATCH           ; the pilot brief: gone for good once the first bay is left or its level changes
        jsl DCR_VBI             ; the DCR tally: on from a launch to the docking, LIVE's blink (A8 X8, DBR 1 kept)
        lda fvtn                ; a text VBI before: armed (stsafe: no stars picture)
        bne @tp
        lda fvtp                ; armed: stays armed through the whole restart (the launch chain, $0201 not yet $69): the game's
        beq @tp                 ; bank-0 code may need several $6A VBIs for it (1 at 14 MHz, 6 on a Rapidus with bank 0 at 1.79 MHz);
        lda f:G_0201            ; a later one ran stsafe's @prep on the power-on VRAM (analysis/rapidus/R3b-notes.md)
        cmp #$69
        beq @tc                 ; (the bay: the restart is over)
        lda f:H0_CHAIN+1
        cmp #>CH_LAUNCH
        bne @tc
        lda f:H0_CHAIN
        cmp #<CH_LAUNCH
        beq @tk                 ; (still the restart: fvtp kept)
@tc:    lda #0
@tp:    sta fvtp
@tk:    stz fvtn
        lda f:G_0626            ; H2: the start level for the Hall of Fame entry (ttl.s go_probe reads HR_SLVL).  The game writes $0626 = $6D at EVERY
        beq @sv                 ; launch of a real game ($60CC, not the demo's) and zeroes it at its game over / BREAK ($3D21).  $60D2 compares the new
        ldx s626                ; level with the old: equal = the same level again, higher = the next level (both keep the score), lower = the score is
        beq @sl                 ; zeroed (a new game).  So slvl is taken only when a game starts: 0 -> n (after the boot / a game over), or n -> lower.
        cmp s626                ; (Every VBI of every chain: the zero between two games is always seen.)
        bcs @sv
@sl:    sta slvl
@sv:    sta s626
        lda f:BAYLIVE           ; (the idle bay: its loop ran since the last VBI)
        sta fvlive
        lda #0
        sta f:BAYLIVE
        lda f:H0_CHAIN+1
        cmp #>CH_TEXT
        bne @nt
        lda f:H0_CHAIN
        cmp #<CH_TEXT
        beq @text
@nt:    lda #0
        sta f:TTL_LATCH         ; (another chain: the title overlay may start afresh at the next title)
        lda f:TTL_ST            ; H2: a title session that never came to show is dropped: the boot's cold start runs the text VBI once (ttl.s state 1, 4: it waits
        cmp #4                  ; for a title screen the bay replaces), and the next title (a game over, after a whole flight) must start afresh: state 1 (the
        beq @tq                 ; black screen, ttl.s go_probe).  States from 2 on hold borrowed VRAM and leave through XSTUB (state 8) only.
        cmp #1
        bne @tx
@tq:    lda #0
        sta f:TTL_ST
@tx:    lda fvs
        cmp #2
        beq @nr                 ; (the hold: the game's switch is coming, palette 0 stays black)
        lda f:FPM
        beq @nr
        jsr fv_text_restore
@nr:    lda f:H0_CHAIN+1
        cmp #>CH_LAUNCH
        bne @fl
        lda f:H0_CHAIN
        cmp #<CH_LAUNCH
        bne @fl
        jmp @bay
@fl:    lda fvlive              ; H1: the idle bay with the flight VBI chain (the first bay, and every bay after a title screen)
        beq @x
        lda f:H0_CHAIN+1
        cmp #>CH_FLIGHT
        bne @x
        lda f:H0_CHAIN
        cmp #<CH_FLIGHT
        bne @x
        jmp @bay
@x:     rts


@text:  lda #0                  ; (C3) the approach's state back to "none" (as hook0 leaves it at the first flight flip): a game quit
        sta f:H0_APON           ; during the approach (BREAK -> the title) left apon / apinit set, and the next game's stars phase showed
        sta f:H0_APINIT         ; nothing (hook0 stars), its approach skipped the strips' upload, palette and APCPY: black, the tube's
        stz apcbk               ; bars and stripes until its flight.  apcbk: a quit during ap_copy (the next approach copies afresh)
        lda #1
        sta fvtx
        sta fvtn
        lda fvs
        beq @t0
        lda f:FPM               ; the game has switched (a hold, or before the fade-out was done): the bay's colours are no longer held (the bay
        bne :+                  ; redraws on its return); the screen's colours are held black from here
        lda #1
        sta f:FPM
        lda #0
        sta fvinit
:       lda #0
        sta fvs
        sta f:FDM
@t0:    lda f:FPM
        bne @t1
        rts
@t1:    ldx fvinit
        bne @t2
        ldx #4                  ; the first text VBI: the colours as the game has them now
:       lda f:G_COLOR,x
        sta fvor,x
        sta fvlw,x
        dex
        bpl :-
        inc fvinit
@t2:    cmp #2
        beq @tf
        lda #0                  ; black until the game's screen is on (SDMCTL; at most 200 VBIs)
        jsr fv_text
        lda f:G_SDMA
        bne @tgo
        inc fvt
        lda fvt
        cmp #200
        bcs @tgo
        rts
@tgo:   lda #2
        sta f:FPM
        lda #0
        sta fvp
        rts
@tf:    inc fvp
        ldx fvp
        lda fv_tab,x
        jsr fv_text
        lda fvp
        cmp #25
        bcs @t3
        rts
@t3:    lda #0
        sta f:FPM
        rts

@bay:   lda fvtx
        beq @nrx
        lda #0
        sta fvtx
        lda f:FDM
        bne @nrx
        jsr fv_arm              ; back from a text screen: black until the bay is drawn, then the fade-in
@nrx:   lda fvs
        bne @nw
        jmp @watch
@nw:    cmp #1
        bne @hd
        jmp @fo
@hd:    lda f:G_E2              ; 2: held black, waiting for the game's switch (input in the meantime: the bay comes back at once)
        cmp #$7F
        bcs @hk
        lda #0
        sta f:FPM
        jmp @ab
@hk:    inc fvt
        lda fvt
        cmp #150
        bcs @s4
        rts
@s4:
        lda #0                  ; (it did not switch: the bay comes back)
        sta fvs
        lda f:FPM
        beq :+
        jsr fv_text_restore
:       jsr fv_arm
        rts

@watch: lda f:FDM               ; H1: the bay's idle time is counted here (VBIs, PAL 15 s = 750, NTSC 900), not by the game's E2 / tune
        beq @s5
        jmp @rst
@s5:
        lda scst
        beq @s6
        jmp @rst
@s6:
        lda f:H0_CHAIN          ; the bay is drawn, idle: doors closed, no tube / stars / approach / docking (the flight chain's bay has no hr_door step)
        cmp #<CH_FLIGHT
        beq @s7
        lda f:H0_DRSTEP
        cmp #2
        bcs @s7
        jmp @rst
@s7:
        lda f:H0_TBREV
        ora f:TB_DOOR
        ora f:$000088
        ora f:$000089
        ora f:$00008D
        beq @s8
        jmp @rst
@s8:
        lda f:$00D01F           ; any input (console keys, trigger, stick, a key down) restarts the count
        and #7
        cmp #7
        bne @rst
        lda f:$00D010
        beq @rst
        lda f:$00D20F
        and #4
        beq @rst
        lda f:$00D300
        and #$0F
        cmp #$0F
        bne @rst
        inc fvi
        bne @s9
        inc fvi+1
@s9:    lda f:SET_HW_NTSC
        bne @ntsc
        lda fvi+1
        cmp #>750
        bcc @wx
        bne @st
        lda fvi
        cmp #<750
        bcc @wx
        bra @st
@ntsc:  lda fvi+1
        cmp #>900
        bcc @wx
        bne @st
        lda fvi
        cmp #<900
        bcc @wx
@st:    lda #0
        sta fvi
        sta fvi+1
        lda #$7F                ; the fade-out: E2 parked at $7F while it runs (input resets it to $69: the fade is undone)
        sta f:G_E2
        lda #$E0                ; 32 VBIs to the next step: the fade (25) is done before the timer could release the switch
        sta f:G_062D
        lda #25
        sta fvk
        lda #1
        sta fvs
        lda #3
        sta f:FDM
@wx:    rts
@rst:   lda #0
        sta fvi
        sta fvi+1
        rts

@fo:    lda f:H0_TBREV          ; the fade-out: one step a VBI
        ora f:TB_DOOR
        bne @ab
        lda f:G_E2
        cmp #$7F
        bcc @ab                 ; any input restarted the idle timer
        lda #$7F
        sta f:G_E2
        dec fvk
        ldx fvk
        lda fv_tab,x
        sta f:FDS1
        lda #1
        sta f:FDA
        lda fvk
        beq @s12
        rts
@s12:
        lda #2                  ; black: palette 0 too, then the game may switch
        sta fvs
        lda #0
        sta fvt
        lda #1
        sta f:FPM
        lda #0
        sta fvinit
        lda #4
        sta f:FDM
        lda #$80
        sta f:G_E2
        rts
@ab:    lda #255                ; (the doors open / input: the real colours at once)
        sta f:FDS1
        lda #1
        sta f:FDA
        lda #0
        sta f:FDM
        sta fvs
        rts

; the bay black again (palettes 2 / 3 by FDA, the game's screen under the overlay's holes: ANTIC palette bits 3, as the launcher set them)
fv_arm: lda #1
        sta f:FDM
        lda #0
        sta f:FDS1
        lda #1
        sta f:FDA
        lda f:MCTLSH
        pha
        lda f:VB_MBANK
        pha
        lda #$78
        sta f:MCTLSH
        sta f:VB_MCTL
        lda #(HR_DRXDL >> 12) | $80
        sta f:VB_MBANK
        lda #$F2
        sta f:WINDOW + (HR_DRXDL & $FFF) + HR_XP + 8    ; (SHIFT8: the regions follow the lead-in, HR_XP bytes)
        lda #$E2
        sta f:WINDOW + (HR_DRXDL & $FFF) + HR_XP + $12
        lda #$C2
        sta f:WINDOW + (HR_DRXDL & $FFF) + HR_XP + $1C
        pla
        sta f:VB_MBANK
        pla
        sta f:MCTLSH
        sta f:VB_MCTL
        rts

; the text screen's colours back as the game wrote them (it was left before the fade was done)
fv_text_restore:
        lda fvinit
        beq @n
        ldx #4
:       lda fvor,x
        sta f:G_COLOR,x
        dex
        bpl :-
@n:     lda #0
        sta f:FPM
        rts

; ---- the options page (O4a, opt.s): the fades' side of its two ends. Both are JSL entries (any register sizes, A8 result in A, DBR / flags kept).
; fvpopen: A = 1 the page may open (the title / score screen, or the bay idle: the doors closed and drawn, no fade of the boot running),
; 0 not now. A fade-out of the attract (fvs) is cancelled, the title's colours are the game's again (fv_text_restore) and the game's idle
; timer E2 is 0 (the game's own input would do that), so that the attract does not start on the return.
fvpopen: php
        dbr1
        sep #$30
        .a8
        .i8
        jsr fvp_o
        plb
        plp
        rtl
fvp_o:  lda f:H0_CHAIN+1
        cmp #>CH_TEXT
        bne @nt
        lda f:H0_CHAIN
        cmp #<CH_TEXT
        bne @nt
        lda f:TTL_ST            ; the title: the options page opens only over the finished overlay picture (ttl.s state 7, or 15 = the Hall of Fame)
        cmp #7
        beq @tok
        cmp #15
        bne @no
@tok:
        lda f:FPM               ; the title: a fade in progress is undone (the colours the game wrote)
        beq @ok
        jsr fv_text_restore
        bra @ok
@nt:    lda f:H0_CHAIN+1
        cmp #>CH_LAUNCH
        bne @no
        lda f:H0_CHAIN
        cmp #<CH_LAUNCH
        bne @no
        lda scst                ; the bay idle (fv_main @watch's conditions)
        bne @no
        lda f:H0_DRSTEP
        cmp #2
        bcc @no
        lda f:H0_TBREV
        ora f:TB_DOOR
        ora f:$000088
        ora f:$000089
        ora f:$00008D
        bne @no
        lda fvs
        bne @cnl
        lda f:FDM               ; the boot's black / fade-in still running: not now
        bne @no
        bra @ok
@cnl:   lda #255                ; the attract's fade-out (or its hold): the real colours at once
        sta f:FDS1
        lda #1
        sta f:FDA
        lda #0
        sta f:FDM
        sta fvs
        lda f:FPM
        beq @ok
        jsr fv_text_restore
@ok:    lda #0
        sta f:G_E2
        lda #1
        rts
@no:    lda #0
        rts

; fvpclose: the page is gone, the game's VBI runs again from the next VBI on. The title: black, then the 0.5 s fade-in of the text screen
; (FPM = 1 as at the attract's return). The bay: its door starts afresh (the page overwrote TB_BUF and the door's VRAM is reused as on the
; return from a text screen: H0_DRSTEP = 0, the tube image stale), black until drawn, then the boot's fade-in (fv_arm).
fvpclose: php
        dbr1
        sep #$30
        .a8
        .i8
        jsr fvp_c
        plb
        plp
        rtl
fvp_c:  lda #0
        sta f:G_E2
        sta fvs
        lda f:H0_CHAIN+1
        cmp #>CH_TEXT
        bne @bay
        lda f:H0_CHAIN
        cmp #<CH_TEXT
        bne @bay
        lda #0
        sta fvinit              ; the colours are taken afresh
        lda f:TTL_ST            ; the overlay title: the page restored its VRAM, its palette entries are black: ttl.s fades it in again
        cmp #7
        bne :+
        lda #10
        sta f:TTL_ST
        bra :++
:       cmp #15                 ; (the Hall of Fame: state 18)
        bne :+
        lda #18
        sta f:TTL_ST
:       lda #1
        sta f:FPM               ; held black, then fading in (fv_main @text)
        rts
@bay:   lda #0
        sta f:H0_DRSTEP
        sta f:H0_TBREV
        rep #$30
        .a16
        .i16
        jsl $07C037             ; panel.s ptbmk: the tube image in TB_BUF is stale
        sep #$30
        .a8
        .i8
        jmp fv_arm

; COLOR0..4 = the game's values with the luminance nibble scaled by (A + 1) / 256 (A = 255: as the game wrote them). A game rewrite
; (a value other than the one written here last) becomes the new original. A8 X8, DBR = 1.
fv_text:
        clc
        adc #1
        sta fvsl
        lda #0
        rol a
        sta fvsh
        stz fvlo
        stz fvhi
        ldx #0
:       lda fvhi
        sta fvlut,x
        lda fvlo
        clc
        adc fvsl
        sta fvlo
        lda fvhi
        adc fvsh
        sta fvhi
        inx
        bne :-
        ldx #4
@n:     lda f:G_COLOR,x
        cmp fvlw,x
        beq :+
        sta fvor,x
:       lda fvor,x
        and #$0F
        tay
        lda fvlut,y
        sta fvlo
        lda fvor,x
        and #$F0
        ora fvlo
        sta f:G_COLOR,x
        sta fvlw,x
        dex
        bpl @n
        rts

; hr_door's entry (jml from the stub): f_hr_door with the MEMAC A bank selector put back as found. The door code sets
; VB_MBANK all over (its memon / memoff keep only the control) and runs in the VBI: a main-code user of the window it
; interrupted went on in the door's bank (panel.s hdstep's 4K MVN of the compass strip: its last 67 bytes went to
; VRAM $60FBD.. instead of $51FBD..: the garbage right of the compass's N, seen with the heading between N and W).
; Any register sizes in; the caller (hook0 tube, native_call) uses no register or flag after it.
f_hr_doorw:
        php                     ; the caller's P (register sizes)
        sep #$20
        .a8
        lda f:VB_MBANK          ; (readable)
        pha
        lda 2,s                 ; P back as found for the door code
        pha
        plp
        jsl FAR_BASE + f_hr_door        ; (ends in rtl)
        sep #$20
        .a8
        pla
        sta f:VB_MBANK
        plp
        rtl

; ------------------------------------------------------------------ docking step 3: the star field (FAR)
; genhr.py sf_stars: HR_SFN stars (build/hrst.inc, in the go-out order) in approach buffer 0 (the stars picture) and in the
; dashboard's window triangles (DB_IMG), off the pillars and the score. stsafe's preparation draws them all (f_sfdraw); in the
; docking (sfdk) every gap VBI f_sfstep sets the sky (palette 3 HR_APSP, palette 2 HR_DASHTER) to the game's sky colour $71 and
; erases a few stars towards a target that falls linearly over HR_SFT VBIs from the first $CA = 0 with $71 = 0 (the game's
; stars phase, $CA 0..5), from its 16th VBI at least HR_SFN * $CA / 8 and all once $CA >= $80 (the dot); f_sfwipe (tbgap, the gap's end) erases what is
; left of the triangle stars (DB_IMG stays; approach buffer 0 is overwritten by the next approach / not shown). Entries: jsl,
; any register sizes, DBR any; P and DBR come back as found. The MEMAC A control and bank are put back (VBI code).
G_SKY    = $000071              ; the game's sky colour (docking: $2A, luminance -1 every 2 frames, 0)
G_STARS  = $0000CA              ; its stars phase counter (docking: $2C, $FF, $2A, $00..$05, $90..$9A the dot): the main thread's Y, hook0 body

f_sfdraw:
        dbr1
        php
        sep #$20
        .a8
        rep #$10
        .i16
        lda #3                  ; the star colours, palette 3 (the stars picture) and 2 (the triangles): the same entries
        jsr sfpal
        lda #2
        jsr sfpal
        lda #0
        sta f:VB_PSEL
        jsr sfon
        ldy #0
@l:     tyx
        lda f:FAR_BASE + sf_fl,x
        sta sfci
        rep #$20
        .a16
        and #$0003
        tax
        sep #$20
        .a8
        lda f:FAR_BASE + sf_idx,x
        sta sfcol
        jsr sfat
        lda sfcol
        sta f:WINDOW,x
        bit sfci                ; (bit 7: 2 pixels wide)
        bpl :+
        sta f:WINDOW+1,x
:       iny
        cpy #HR_SFN
        bne @l
        jsr sfoff
        rep #$20
        .a16
        stz sfk                 ; nothing erased, the go-out not started
        stz sftg
        stz sfac
        stz sfvc
        sep #$20
        .a8
        stz sfgo
        lda stln                ; the docking's picture (not the launch's): the sky fade, the stars go out
        eor #1
        sta sfdk
        beq :+
        jsr sfsky               ; (its first frame already in the game's sky colour)
:       plp
        plb
        rtl

; every VBI of the docking's stars picture (stsafe, sfdk != 0): the sky colour, the go-out
f_sfstep:
        dbr1
        php
        sep #$20
        .a8
        rep #$10
        .i16
        jsr sfsky
        lda sfgo
        bne @run
        jsr sftri               ; (before the go-out: poff's re-upload of the dashboard after the flight, a 4K bank a VBI from
                                ; hr_tube's entry, rewrites the triangles: their stars again, after it in the same VBI)
        lda f:G_SKY             ; the go-out starts with the game's stars phase: the sky black, $CA = 0 (transients before it:
        bne @x0                 ; $07 / $2C, $FF, $04, $1C / $2A seen)
        lda f:G_STARS
        beq :+
@x0:    jmp @x
:       inc sfgo
@run:   rep #$20
        .a16
        inc sfvc                ; (VBIs since the start)
        lda sfac                ; the target: + HR_SFN / HR_SFT a VBI
        clc
        adc #HR_SFN
        sta sfac
@acc:   lda sfac
        cmp #HR_SFT
        bcc @bnd
        sbc #HR_SFT
        sta sfac
        inc sftg
        bra @acc
@bnd:   lda #HR_SFCAP
        sta sfcap
        lda sfvc                ; ($CA as a bound only once the go-out is well under way: early values are transients)
        cmp #16
        bcc @lim
        lda f:G_STARS
        and #$00FF
        cmp #$0080
        bcc :+
        lda #HR_SFCAPF          ; the dot: all of them now (a few VBIs)
        sta sfcap
        lda #HR_SFN
        sta sftg
        bra @lim
:       cmp #$0010
        bcs @lim
        asl a                   ; at least HR_SFN * $CA / 8
        tax
        lda f:FAR_BASE + sf_ca,x
        cmp sftg
        bcc @lim
        sta sftg
@lim:   lda sftg
        cmp #HR_SFN
        bcc :+
        lda #HR_SFN
        sta sftg
:       lda sfk
        clc
        adc sfcap
        cmp sftg
        bcc :+
        lda sftg
:       sta sflim
        cmp sfk
        sep #$20
        .a8
        beq @x
        bcc @x
        stz sfwo
        jsr sfon
        jsr sferase
        jsr sfoff
@x:     plp
        plb
        rtl

; the gap is over (tbgap: the tube / the doors show): the triangle stars still there erased at once (DB_IMG is the dashboard's,
; the tube's / the doors' triangle copies need not cover every pixel); approach buffer 0 is left (not shown, the next picture's)
f_sfwipe:
        dbr1
        php
        sep #$20
        .a8
        rep #$10
        .i16
        rep #$20
        .a16
        lda #HR_SFN
        sta sflim
        sep #$20
        .a8
        lda #1
        sta sfwo
        jsr sfon
        jsr sferase
        jsr sfoff
        stz sfwo
        stz sfdk
        plp
        plb
        rtl

; stars sfk .. sflim - 1 erased (sfwo != 0: only the triangle stars), sfk = sflim. A8 X16, MEMAC A on.
sferase:
        ldy sfk
@l:     cpy sflim
        bcs @d
        tyx
        lda f:FAR_BASE + sf_fl,x
        sta sfci
        bit sfci                ; (V: a triangle star)
        bvs :+
        lda sfwo
        bne @n
:       jsr sfat
        bit sfci
        lda #HR_APSP            ; the sky index under it: the stars picture's opaque space, the triangles' window index
        bvc :+
        lda #HR_DASHTER
:       sta f:WINDOW,x
        bit sfci
        bpl @n
        sta f:WINDOW+1,x
@n:     iny
        bra @l
@d:     sty sfk
        rts

; the triangle stars (sf_ti) drawn again (none is erased yet). A8 X16, DBR = 1.
sftri:  jsr sfon
        ldx #0
@l:     phx
        rep #$20
        .a16
        lda f:FAR_BASE + sf_ti,x
        tay
        tax
        sep #$20
        .a8
        lda f:FAR_BASE + sf_fl,x
        sta sfci
        rep #$20
        .a16
        and #$0003
        tax
        sep #$20
        .a8
        lda f:FAR_BASE + sf_idx,x
        sta sfcol
        jsr sfat
        lda sfcol
        sta f:WINDOW,x
        bit sfci
        bpl :+
        sta f:WINDOW+1,x
:       plx
        inx
        inx
        cpx #2 * SF_NT
        bne @l
        jmp sfoff

; star Y: its 4K bank selected (MEMAC A), X = its offset in the window. A8 X16; A lost.
sfat:   tyx
        lda f:FAR_BASE + sf_hi,x
        pha
        lsr a
        lsr a
        lsr a
        lsr a
        rep #$20
        .a16
        and #$000F
        tax
        sep #$20
        .a8
        lda f:FAR_BASE + sf_bk,x
        sta f:VB_MBANK
        pla
        and #$0F
        xba
        tyx
        lda f:FAR_BASE + sf_lo,x
        rep #$20
        .a16
        tax
        sep #$20
        .a8
        rts

; MEMAC A on (CPU, 4K at $7000), the control and the bank as found saved (sfms, sfmr, sfmb: own copies, not memon's drmcs /
; drmcr: main code may be inside memon / memoff). A8.
sfon:   lda f:MCTLSH
        sta sfms
        lda f:VB_MCTL
        sta sfmr
        lda f:VB_MBANK
        sta sfmb
        lda #$78
        sta f:MCTLSH            ; (copy for nmi816.inc)
        sta f:VB_MCTL
        rts
sfoff:  lda sfmb
        sta f:VB_MBANK
        lda sfms
        sta f:MCTLSH
        lda sfmr
        sta f:VB_MCTL
        rts

; palette A's star entries (sf_pe: entry, R, G, B). A8 X16.
sfpal:  sta f:VB_PSEL
        ldx #0
:       lda f:FAR_BASE + sf_pe,x
        sta f:VB_CSEL
        lda f:FAR_BASE + sf_pe + 1,x
        sta f:VB_CR
        lda f:FAR_BASE + sf_pe + 2,x
        sta f:VB_CG
        lda f:FAR_BASE + sf_pe + 3,x
        sta f:VB_CB
        inx
        inx
        inx
        inx
        cpx #3 * 4
        bne :-
        rts

; the docking's sky: palette 3 HR_APSP (the stars picture) and palette 2 HR_DASHTER (the window triangles) = the game's $71 (TAB,
; as hr_ckp; 0 = black). A8 X16, DBR = 1; VB_PSEL left 0.
sfsky:  lda f:G_SKY
        rep #$20
        .a16
        and #$00FF
        tax
        sep #$20
        .a8
        lda #3
        sta f:VB_PSEL
        lda #HR_APSP
        jsr @rgb
        lda #2
        sta f:VB_PSEL
        lda #HR_DASHTER
        jsr @rgb
        lda #0
        sta f:VB_PSEL
        rts
@rgb:   sta f:VB_CSEL
        lda TAB,x
        sta f:VB_CR
        lda TAB+256,x
        sta f:VB_CG
        lda TAB+512,x
        sta f:VB_CB
        rts
        .i8                             ; (the state the code after the includes was assembled in)

        .include "build/hrst.inc"       ; the star table (FAR)
        .include "build/hrdk.inc"       ; the docking door's tables (FAR)
        .include "build/hrsc.inc"       ; sc_tab (FAR: bank 1's code segment is full)

; the fades' variables and tables (bank 1: FAR's code addresses them with DBR = 1)
        .segment "CODE"
slvl:   .byte 0                 ; H2: the start level of the game in progress (ttl.s reads it: build/hrsyms.inc HR_SLVL)
s626:   .byte 0                 ; H2: $0626 as seen in the last VBI (fv_main: slvl is taken when a game starts)
fvlive: .byte 0                 ; BAYLIVE as read in this VBI
fvi:    .word 0                 ; the bay's idle time in VBIs (H1)
fvs:    .byte 0                 ; 0 idle, 1 the bay fading out, 2 held black (the game's switch is due)
fvk:    .byte 0                 ; the fade-out's step (25 .. 0)
fvt:    .byte 0                 ; VBI counter (the hold's timeout; the text screen's wait for its display)
fvp:    .byte 0                 ; the level / score screen's fade-in step (1 .. 25)
fvtx:   .byte 0                 ; a text screen has been shown since the bay
fvtn:   .byte 0                 ; this VBI's chain is the text one (set by @text)
fvtp:   .byte 0                 ; ... the previous VBI's (stsafe: the game's (re)start, no stars picture)
fvsl:   .byte 0
fvsh:   .byte 0
fvlo:   .byte 0
fvhi:   .byte 0
fvinit: .byte 0                 ; the text screen's original colours are taken (fvor / fvlw)
fvor:   .res 5                  ; COLOR0..4 as the game wrote them
fvlw:   .res 5                  ; ... as written here last
fv_tab: .repeat 26, k
        .byte 10 * k + k / 5    ; the scale of step k (255 at 25): panel.s fdstep's
        .endrepeat
fvlut:  .res 256

; ------------------------------------------------------------------ docking step 1: the safe picture
; From the flight's last frame until the game's docking tube runs, every frame shows a clean cockpit: the stars picture (approach
; buffer 0 = the opaque space index, the pillars, the score; through HR_APXDL0, with the dashboard). The docking's first frames
; ($0201 = $6A) draw it through hr_stars, the launch's stars phase too; hr_tube then keeps it on screen (tbgap) while TB_BUF is
; still being uploaded again (panel.s ptbup, tbst) and until the game's docking tube starts ($8D != 0). (New code at the end of
; CODE: the hr_* entries and the symbols other files use do not move for it.)
        .segment "CODE"
        .a8
; hr_tube's test (A8 in and out, DBR as found): C set = the docking gap: the tunnel would show (doors open: H0_TBREV != 0, not opening:
; TB_DOOR = 0), a stars picture came after the last doors / tube picture (dkg: the launch's tube is always preceded by the closed
; doors, hr_door), and the docking tube has not started ($8D = 0) or the tube image is still being uploaded (tbst). C clear: the
; doors / the tube show; the next stars picture is drawn afresh (stf = 0) and the gap is over (dkg = 0).
tbgap:  lda f:H0_TBREV
        beq @no
        lda f:TB_DOOR
        bne @no
        lda f:$010000 + dkg
        beq @no
        lda f:$00008D           ; the game's docking tube effect
        beq @yes
        lda f:$07C031           ; panel.s tbst: TB_BUF still stale
        bne @yes
        jsr gwgo                ; (docking step 4: the game's dot grows into the tunnel: our growth picture until the full width)
        bcs @yes
@no:    lda f:$010000 + gcur    ; (docking step 4: the growth was shown: the tube's own triangles at once, not up to 4 VBIs later
        beq :+                  ; (tbtri); the last copy's triangles are there meanwhile)
        lda #0
        sta f:$010000 + gcur
        lda f:VB_BLIT
        bne :+
        lda #<HR_TBTRIB
        sta f:VB_BLADR
        lda #>HR_TBTRIB
        sta f:VB_BLADR+1
        lda #^HR_TBTRIB
        sta f:VB_BLADR+2
        lda #1
        BSTART 20
:       lda f:$010000 + sfdk    ; (docking step 3: the docking's stars picture was up: the triangle stars left go now)
        beq :+
        jsl FAR_BASE + f_sfwipe
:       lda #1                  ; (docking step 3: the next stars picture is the launch's: black sky, the stars stay)
        sta f:$010000 + stln
        lda #0
        sta f:$010000 + stf
        sta f:$010000 + dkg
        clc
        rts
@yes:   sec
        rts

; hr_tube in the docking gap (its entry calls poff, pdrst, ptbup, pphp2 done; A8, X16, nothing pushed): the safe picture, no tube XDL,
; no tube palette, no triangles' list; returns as hr_tube does
tbsafe: dbr1
        lda f:$00008D           ; (docking step 4: the game's growth has begun ($8D != 0; tbgap's gwgo held the gap): the growth
        beq @st                 ; picture, with the tube's palette; else (the launch, the copies not all uploaded) the stars picture)
        lda sfdk
        beq @st
        lda gwup
        cmp #HR_GWNCH
        bne @st
        jsl MS_GROW             ; (the mothership: the ship's steps 11..23, ms.s)
        lda #1                  ; (tbgap: the growth was shown: the tube's own triangles at the hand-over)
        sta gcur
        lda f:$07C031           ; (panel.s tbst: the tube image is in) the ship's data, a VBI's share
        bne :+
        jsl MS_UPL
:       lda #2
        sta f:VB_PSEL
        lda f:TB_POS            ; (as hr_tube: the ring's fraction, 32 sub-steps)
        lsr a
        lsr a
        lsr a
        sta tbc
        stz tblit               ; (never lit by the exit: the game's rings are still >= $90 at the growth's start)
        jmp tbpal               ; (ends in plb / rtl)
@st:    jsr stsafe
        rep #$30
        .a16
        .i16
        plb
        rtl

; the stars picture (A8, DBR = 1, X any). stf = 0: drawn (HR_STBCB: approach buffer 0 filled with the opaque space index, the pillars,
; the score), waited for here in the VBI (the clear is one 336 x 122 fill; the previous picture can not stay up meanwhile: after a flight
; it is the flight's XDL, whose view lies under the playfield, and the game's docking display shows through it), then shown (HR_APXDL0);
; stf = 1: shown, and the score's tail (HR_STSCB: its rectangle filled, HUD_IMG's cells stamped again; panel.s pscore keeps them
; current) restarted whenever the blitter is idle, as the closed bay's live score (DR_SCB). Not once the approach has begun
; (H0_APINIT: its lists start from the main code without an idle test).
; Right after a text-chain VBI (fvtp, fv_main) nothing is drawn or shown: the game's (re)start (the boot's cold start, the restart
; after the title / Hall of Fame, a game started from the title) runs launch-chain VBIs with $0201 = $6A before the bay's $69 (one at
; 14 MHz; several when bank 0 is slow, e.g. a Rapidus with RAM #0-#3 at No Speed-up: analysis/rapidus/R3b-notes.md; fv_main keeps
; fvtp armed through all of them, until the first $69 or another chain), and
; approach buffer 0 is the closed bay's picture too (HR_DRXDL shows it): the star field drawn there (f_sfdraw; palette 3 entries
; 246 / 247 / 250 lit while the rest of the bay's palette is black for its fade-in) stayed visible on the bay's XDL until hr_door had
; redrawn the doors over it (~1 s of stars before the bay). The black screen stays up. A launch's stars follow the tube, a docking's
; the flight: never a text VBI.
        .a8
stsafe: lda fvtp
        beq :+
        rts
:       lda #1
        sta dkg
        lda stf
        beq @prep
        lda sfdk                ; (the docking: from $CA = $92 the mothership's steps, ms.s: then not the stars picture)
        beq :+
        jsl MS_DOT
        bcs @ms
:       jsr stxdl
        lda sfdk                ; (docking step 3: the docking's picture: the sky follows the game's $71, the stars go out)
        beq :+
        jsl FAR_BASE + f_sfstep
        jsr gwdot               ; (docking step 4: the dot at the vanishing point while the game shows its dot)
        lda f:$07C031           ; (panel.s tbst: the tube image is in) the ship's data, a VBI's share
        bne :+
        jsl MS_UPL
:       lda f:H0_APINIT
        bne @r
        lda f:VB_BLIT
        bne @r
        lda #<HR_STSCB
        sta f:VB_BLADR
        lda #>HR_STSCB
        sta f:VB_BLADR+1
        lda #^HR_STSCB
        sta f:VB_BLADR+2
        lda #1
        BSTART 21
@r:     rts
@ms:    jsl FAR_BASE + f_sfstep ; (the mothership shows: its XDL is written; no dot, no score tail into the stars picture: its VRAM
        lda f:$07C031           ; may hold the ship's data from step 3 on)
        bne @r
        jsl MS_UPL
        rts
@prep:  inc stf
        lda #HR_GWNCH           ; (the mothership: the growth's shrunken copies are not uploaded, their VRAM holds the ship's data;
        sta gwup                ; gwgo / tbsafe still read gwup)
        jsl MS_RST              ; (the mothership's upload and steps afresh)
        stz gcur
        jsl HR_TBDNEW           ; the approach will overwrite the door tile
        jsl HR_PANEL + $3A      ; (panel.s pphp, step 0c-c: the pillar entries 118..134 of palettes 2 and 3: the stars' pillars; the score's
                                ; amber and shadow)
        lda #3                  ; palette 3's space entry black: the stars' sky is opaque (the approach's ap_pal sets it from the game's
        sta f:VB_PSEL           ; background later)
        lda #HR_APSP
        sta f:VB_CSEL
        lda #0
        sta f:VB_CR
        sta f:VB_CG
        sta f:VB_CB
        lda #2                  ; (docking step 1: palette 2's window entry black, as the phases' dpbay: after a flight it is still the
        sta f:VB_PSEL           ; terrain's colour, and the restore list below fills the window triangles with it)
        lda #HR_DASHTER
        sta f:VB_CSEL
        lda #0
        sta f:VB_CR
        sta f:VB_CG
        sta f:VB_CB
        sta f:VB_PSEL
:       lda f:VB_BLIT
        bne :-
        lda #<HR_WFIL           ; (step 2: the dashboard's window triangles back to the terrain index (a stale planet from an approach;
        sta f:VB_BLADR          ; the dots of the star field draw into them): the restore list panel.s wfix uses. Never at boot: the
                                ; boot's call returned above, before this list (a panel.s boot block, the first poff uploads it) is in
                                ; VRAM; on the power-on garbage the blitter would wreck the VRAM)
        lda #>HR_WFIL
        sta f:VB_BLADR+1
        lda #^HR_WFIL
        sta f:VB_BLADR+2
        lda #1
        BSTART 22
:       lda f:VB_BLIT
        bne :-
        lda #<HR_STBCB
        sta f:VB_BLADR
        lda #>HR_STBCB
        sta f:VB_BLADR+1
        lda #^HR_STBCB
        sta f:VB_BLADR+2
        lda #1
        BSTART 23
:       lda f:VB_BLIT           ; (docking step 1: shown only once it is all there)
        bne :-
        jsl FAR_BASE + f_sfdraw ; (docking step 3: the star field onto the cleared picture and the triangles; the docking's sky colour)
stxdl:  lda #<HR_APXDL0           ; (blank ANTIC step 2: into hook0's shadow, committed at the next VBI's start)
        sta f:H0_VBSX
        lda #>HR_APXDL0
        sta f:H0_VBSX+1
        lda #^HR_APXDL0
        sta f:H0_VBSX+2
        rts

; ------------------------------------------------------------------ docking step 4: the dot and the growing tunnel
; genhr.py gw_blob (build/dkgrow.bin, linear HR_GWLIN, cart bank $45): the game's dot phase ($CA $90..$9A) shows a steady dot at the
; tunnel's vanishing point on the stars picture (gwdot); its growth ($8D != 0, the rectangle $9C..$9D 2..66 units wide, $B9 != $FF)
; showed per step a shrunken copy of our 2x tube picture. The mothership (2026-11-22, ms.s / mship.py) replaces those pictures: from
; $CA = $92 (stsafe: MS_DOT) and through the growth (tbsafe: MS_GROW) its 22 steps in their own double buffer; the copies are no longer
; uploaded (gwup = HR_GWNCH from the stars' preparation; their VRAM holds the ship's data), genhr's tables (the width map) stay. From the
; full width (66) on, hr_tube's own tube (tbgap's gwgo).
        .a8
gwup:   .byte 0                 ; HR_GWNCH: the growth may run (the copies' upload is retired: set at once)
gcur:   .byte 0                 ; a growth VBI ran (tbgap: the tube's triangles at the hand-over)
gms:    .byte 0                 ; the MEMAC A control and bank as found (gmon / gmoff; own copies: the main code may be inside
gmr:    .byte 0                 ; memon / memoff, a VBI f_sfstep's sfon its own)
gmb:    .byte 0

; tbgap's test (A8, DBR any): C set = the docking's growth goes on: the docking's stars picture is up (sfdk), the copies are all in
; VRAM, and a drawn step waits to be shown (ms.s), or the game's rectangle grows ($B9 != $FF) and is not yet the full entrance
gwgo:   lda f:$010000 + sfdk
        beq @n
        lda f:$010000 + gwup
        cmp #HR_GWNCH
        bne @n
        jsl MS_PND
        bcs @y
        lda f:$0000B9
        cmp #$FF
        beq @n
        jsr gwu
        bcs @n
@y:     sec
        rts
@n:     clc
        rts

; A = the game's rectangle width $9D - $9C; C set: the full entrance (HR_GWFULL) or more (or $9D < $9C: wraps above). A8.
gwu:    lda f:$00009D
        sec
        sbc f:$00009C
        cmp #HR_GWFULL
        rts

; MEMAC A on (CPU, 4K at $7000); the bank is the caller's to set. A8.
gmon:   lda f:MCTLSH
        sta gms
        lda f:VB_MCTL
        sta gmr
        lda f:VB_MBANK
        sta gmb
        lda #$78
        sta f:MCTLSH            ; (copy for nmi816.inc)
        sta f:VB_MCTL
        rts
gmoff:  lda gmb
        sta f:VB_MBANK
        lda gms
        sta f:MCTLSH
        lda gmr
        sta f:VB_MCTL
        rts

; the stars picture (the docking's): while the game shows its dot ($CA $90..$9A) our dot: 2 x 2 pixels at the vanishing point in
; approach buffer 0, palette 3 entry HR_GWDOTI (the white star's: every star is out by now) in the tube's brightest colour. A8, DBR = 1.
gwdot:  lda f:G_STARS
        cmp #$90
        bcc @r
        cmp #$9B
        bcs @r
        lda #3
        sta f:VB_PSEL
        lda #HR_GWDOTI
        sta f:VB_CSEL
        lda #HR_GWDR
        sta f:VB_CR
        lda #HR_GWDG
        sta f:VB_CG
        lda #HR_GWDB
        sta f:VB_CB
        lda #0
        sta f:VB_PSEL
        jsr gmon
        lda #HR_GWDBK
        sta f:VB_MBANK
        lda #HR_GWDOTI
        sta f:HR_GWD0
        sta f:HR_GWD1
        sta f:HR_GWD2
        sta f:HR_GWD3
        jsr gmoff
@r:     rts

; hr_seg @push: the hidden-subtree bound by width (EX1 / EX2). Ex(w) = the exact maximum excursion of a sub-segment of width w
; above max(h, h') over every endpoint pair and random state (dynamic programming over all 256 x 256 endpoint pairs;
; equal to Rescue-on-Fractalus-Optimization's exhaustive Ex(w) for w = 4 .. 64: nosty3 / Solo / ilmenit; w = 3 is 0 here:
; our midpoint rounds to ceil((a + b) / 2) + w / 4). Data at the end of CODE.
        .segment "CODE"
hr_ext:                         ; Ex(w) - 1 for w = 3 .. $FF - $2C (analysis/50hz/exgen.py; w = 3: Ex = 0, stored 0)
        .byte 0,0,0,0,1,1,1,1,1,2,2,3,4,4,4,4
        .byte 4,5,5,5,6,6,6,7,7,8,8,8,9,9,9,9
        .byte 9,10,10,10,11,11,11,11,11,12,12,13,14,14,14,14
        .byte 14,15,15,16,17,17,17,18,18,19,19,19,20,20,20,20
        .byte 20,21,21,21,22,22,22,22,22,23,23,24,25,25,25,25
        .byte 25,26,26,26,27,27,27,28,28,29,29,29,30,30,30,30
        .byte 30,31,31,32,33,33,33,33,33,34,34,35,36,36,36,36
        .byte 36,37,37,37,38,38,38,39,39,40,40,40,41,41,41,41
        .byte 41,42,42,42,43,43,43,43,43,44,44,45,46,46,46,46
        .byte 46,47,47,47,48,48,48,49,49,50,50,50,51,51,51,51
        .byte 51,52,52,52,53,53,53,53,53,54,54,55,56,56,56,56
        .byte 56,57,57,58,59,59,59,60,60,61,61,61,62,62,62,62
        .byte 62,63,63,63,64,64,64,64,64,65,65,66,67,67,67,67
        .byte 67
.assert * - hr_ext = $FF - $2C - 2, error, "hr_ext: one byte per width 3 .. $FF - $2C"

; ---------------------------------------------------------------- ridge core (RS1, bank $4B)
; RSEG (hires.cfg RS: bank $4B $0000.., build/hires.bin.5): hr_seg's main loop and its points, called by jsl
; from hr_seg (bank 1) with A8 / I8, D = $0500, DBR = 1 (the work arrays and tables are bank 1's, absolute; only
; GHZ, hr_ext and VB_MBANK are long). The subdivision is the same as hr_seg's old loop (the game's $B092,
; analysis/b092.py): a sub-segment from the left point (column X, hc, cr) to its right end point (h, r) of width
; w = 1 (plot h at X), 2 (plot ceil((hc + h) / 2) at X, then h at X + 1) or >= 3: the midpoint at X + floor(w/2),
; r' = cr + r + 1; bit 7 clear: h' = floor((hc + h) / 2); set, no carry: h' = max(0, floor(s/2) - d - (1 - s & 1)),
; d = (floor(w/2) - 1) >> 1; set, carry: min(255, floor(s/2) + u + (s & 1)), u = floor(w/2) >> 1 (s = hc + h); then
; the left half, then the right one. After a sub-segment: X = its right column, hc = h, cr = r, hprev = h.
; Instead of the old explicit stack (SX / SH / SR) with a width test and a loop per step, every width 1..RS_WMAX has
; its own code (S_w, build/hrrs.inc, mkrs.py): the midpoint's d / u, Ex(w) and the children are constants, the
; right point comes in A (h) and Y (r), a node keeps it in its level's direct page slot while its left child runs,
; widths 1 and 2 are inline leaves. Wider nodes run G (the same steps with the width in cw, the right point on
; the hardware stack), which also takes the right edge: the old loop stopped at column $D4 (a two-wide step from
; $D3 still plots $D4), so a node that could reach a column >= $D4 runs in G, which checks X < $D4 at each node
; and abandons the rest of the call there (rs_abort: S back to rs_main's entry). A node whose columns are all
; < $D4 (X + w <= $D4) runs its S_w, which never checks.
; The hidden-subtree skip (EX2) is unchanged: if the previous point is hidden (pvis bit 7 clear) and no point of
; the sub-segment can rise above the private horizon (max(hc, h) + Ex(w) - 1 < PHZ in every column X .. X + w - 1),
; it is skipped (as after a hidden right point). S_w scans its w columns (unrolled up to w = 16; all are < $D4, so
; their order does not matter); G scans as the old loop did, up to the sentinel PHZ[$D5] = 0 (found there = every
; column to $D4 hidden: a skip, X = $D5). The leaves' points run pt with ptvis inline (ptl / ptv: no jsr / rts for
; a visible point). Plots: 4K banks relative to the draw buffer (static tables, no per-frame vbankf), the even
; column straight from per-h tables (hr_rbe / hr_vrhe / hr_vcle), SB's column offsets from sbc_e / sbc_o.
; Bank $4B, not bank $10's free $C000+ (proj.bin.2 / C2 and the IP work claim it). Keep RSEG below $D000 in its
; bank: a taken branch from page $D5 into another page (any bank, native mode) makes Altirra do a dummy read at the
; uncorrected address $D5xx on the Atari bus, a CCTL access that switches the cartridge bank in (the $A000-$BFFF
; game code turns into cart ROM; RS1b-notes.md).
        .segment "RSEG"
        .a8
        .i8
; rs_main: X = the left column, firstx set, Y = the top of the SX / SH / SR stack hr_seg's clipping left (the
; pending right end points, the nearest at Y); hc, cr = the left point. Per stack entry, nearest first: its S_w if
; w <= RS_WMAX and X + w <= $D4, else G.
rs_main:
.ifdef R5SEG
        lda HZO-1,x             ; (R5) the segment's first point (column firstx) has no left neighbour in this call: instead
        pha                     ; of a `cpx firstx` in every point, HZO[firstx - 1] is $FF while the call runs (no odd
        lda #$FF                ; column v' is above it: the old skip), restored at the end. Points come strictly left
        sta HZO-1,x             ; to right, so no other point of the call reads or writes HZO[firstx - 1].
.endif
        rep #$20
        .a16
        tsc
        sta savs                ; (rs_abort)
        sep #$20
        .a8
@lp:    cpx #$D4
        bcs @dn
        sty sy
        stx cx
        lda SX,y
        sec
        sbc cx
        sta cw                  ; w = 1 .. $FF - $2C
        cmp #RS_WMAX + 1
        bcs @g
        adc cx                  ; (C clear) X + w: all its columns < $D4?
        cmp #$D5
        bcs @g
        pea @rt - 1             ; yes: its S_w directly (as G's dispatch: S_w_d pulls X), back to @rt
        phx
        lda cw
        asl a
        tax
        lda SR,y
        pha
        lda SH,y
        ply
        jmp (rs_tab - 2,x)
@g:     lda SR,y
        pha
        lda SH,y
        ply
        jsr G
@rt:    ldy sy
        dey
        bpl @lp
@dn:
.ifdef R5SEG
        ldx firstx              ; (R5) HZO[firstx - 1] back
        pla
        sta HZO-1,x
.endif
        rtl

; the old loop's stop at column $D4: the rest of the call is dropped (S back to rs_main's, its jsl return on top)
rs_abort:
        rep #$20
        .a16
        lda savs
        tcs
        sep #$20
        .a8
.ifdef R5SEG
        ldx firstx              ; (R5) HZO[firstx - 1] back (pushed before savs was taken)
        pla
        sta HZO-1,x
.endif
        rtl

; hr_seg's single point (A = h, X = x)
.ifndef R5SEG
rs_pt1: pt
        rtl
.endif

; G: a sub-segment of any width w = cw (>= 1), right point A = h, Y = r, left point X / hc / cr: checks the right
; edge (X >= $D4: abort), runs S_w when w <= RS_WMAX and X + w <= $D4, else the node here (the skip test with the
; old scan, the midpoint, the left child by G, the right child by G).
G:      cpx #$D4
        bcs rs_abort
        sta gh
        lda cw
        cmp #RS_WMAX + 1
        bcs @gen
        stx cx
        adc cx                  ; (C clear) X + w: all its columns < $D4?
        cmp #$D5
        bcs @gen
        phx                     ; S_w's entry from here (rs_tab: S_w_d) pulls X
        lda cw
        asl a
        tax
        lda gh
        jmp (rs_tab - 2,x)
@gen:   lda cw
        cmp #3
        bcs @node
        lsr a                   ; w = 1: C set (a leaf: no check inside, as the old loop's step)
        lda gh
        bcc :+
        jmp S_1
:       jmp S_2
@node:  bit pvis
        bmi @mid
        stx cx                  ; the skip test (hr_seg's old @push / @scan)
        txa
        clc
        adc cw
        sta xend                ; (X + w = the right point's column <= $FF)
        lda gh
        cmp hc
        bcs :+
        lda hc
:       ldx cw
        clc
        adc f:$010000 + hr_ext - 3,x    ; max + Ex(w) - 1 (the bound - 1)
        ldx cx
        bcs @mid
@scan:  cmp PHZ,x               ; hidden while bound - 1 < the private horizon
        bcs @fnd
        inx
        cpx xend
        bne @scan
@skp:   lda gh                  ; skipped: as after a hidden right point (X = xend, or $D5: the loop ends)
        sta hc
        sta hprev
        sty cr
        rts
@fnd:   cpx #$D5                ; the sentinel: x .. $D4 all hidden
        beq @skp
        ldx cx
@mid:   lda gh
        pha                     ; the right point (h, r) and w, for the right child
        phy
        lda cw
        pha
        lsr a
        sta cw                  ; the left child's width floor(w/2)
        dec a
        lsr a
        sta gd                  ; (floor(w/2) - 1) >> 1: the down move
        lda cw
        lsr a
        sta gu                  ; floor(w/2) >> 1: the up move
        tya
        sec
        adc cr
        tay                     ; the midpoint's r = cr + r + 1
        bmi @sp
        lda hc
        clc
        adc gh
        ror a                   ; floor((hc + h) / 2)
@go:    jsr G                   ; the left half
        pla
        inc a
        lsr a
        sta cw                  ; the right child's width ceil(w/2)
        ply
        pla
        jmp G                   ; the right half
@sp:    bcs @up
        lda hc                  ; bit 7, no carry ($B285): down
        adc gh                  ; (C clear)
        ror a
        sbc gd                  ; (C = bit 0 of the sum)
        bcs @go
        lda #0
        bra @go
@up:    lda hc                  ; bit 7, carry ($B2A1): up
        clc
        adc gh
        ror a
        adc gu
        bcc @go
        lda #$FF
        bra @go

; A visible point (A = h, X = x): new horizon (heights from $97 up: $FF,
; drawn at $97) at 2x column 2x, and column 2x - 1 to the previous point
; (above HZO[x - 1]). When both are on the same line, one 16-bit store
; writes the pair. X kept, A / Y lost; hprev = h. (No 1x pixel: the landscape under the
; overlay's last lines, rows 44-47, is covered there; hook0.s hsky.)
; (RS1) a macro: the subroutine ptvis (hr_seg's single point) and inline in the leaves of build/hrrs.inc (ptl)
.ifndef R5SEG
.macro ptv
        .local clip, odd, even, done, pbk, nsb
        sta hraw
        sta f:GHZ,x
        sta PHZ,x               ; (h > GHZ >= PHZ: both horizons move up)
        cmp #HR_HTOP
        bcc clip
        lda #$FF                ; h >= HR_HTOP: both horizons at the top
        sta f:GHZ,x
        sta PHZ,x
        lda hraw
clip:   ldy #$C0                ; bit 7: visible (private horizon), bit 6: to the game too
        sty pvis
        tay                     ; (A = h)
        cpx firstx              ; the first point of the segment: no left one
        beq even
        lda hr_u,y              ; column 2x - 1: v between hprev and h
        ldy hprev
        clc
        adc hr_u,y
        tay
        lda hr_vs,y
        beq even
        cmp HZO-1,x
        bcc even
        beq even
        sta HZO-1,x
        ldy hraw
        cmp hr_ve,y
        bne odd
        tay                     ; same line: column 2x - 1 and 2x at once
        lda hr_rbv,y
        cmp curbank
        beq pbk
        cmp #$FF
        bne nsb
        tya                     ; a line of SB: two plots
        bra odd
nsb:    sta curbank
        ora hbk80
        sta f:VB_MBANK
pbk:    lda hr_vrhi,y
        ora hr_cmh-1,x
        sta PTR+1
        lda hr_vcol,y
        xba
        lda hr_vcol,y
        ldy hr_cml-1,x
        iny
.ifndef NOPLOT
        rep #$20
        .a16
        sta [PTR],y
        sep #$20
        .a8
.endif
        bra done
odd:    dex
        plotv 1
        inx
even:   ldy hraw
        plote
done:   lda hraw
        sta hprev
.endmacro

; (RS1) pt inline with ptvis inline (the leaves of build/hrrs.inc): a visible point costs no jsr / rts
.macro ptl
        .local vis, hid, hid2, done
        cmp f:GHZ,x
        beq hid
        bcs vis
hid:    cmp #$6C                ; hidden: above the private horizon only below the game's floor ($6B at most)
        bcs hid2
        cmp PHZ,x
        beq hid2
        bcc hid2
        jsr ptpriv
        jmp done
hid2:   bit pvis                ; hidden
        bpl :+
        jsr podd
:       sta hprev
        jmp done
vis:
.ifdef NOVIS
        sta f:GHZ,x
        sta hprev
.else
        ptv
.endif
done:
.endmacro

ptvis:  ptv
        rts
.else
; (R5) ptl: pt with the visible point inline, as above, except: no `cpx firstx` (rs_main / rs_pt1 hold HZO[firstx - 1]
; at $FF instead: the first point's odd column is then never above it, the old skip), the rare h >= HR_HTOP case out of
; line (before vis), hprev stored once where Y = h anyway (nothing in the plots reads it), the odd plot without dex / inx
; (plotv5). The same stores, plots and MEMAC writes in the same order; hraw, pvis, hprev end as before. (No ptvis
; subroutine: rs_pt1 uses ptl.)
.macro ptl
        .local vis, hid, hid2, done, top, clip, odd, even, pbk, nsb
        cmp f:GHZ,x
        beq hid
        bcs vis
hid:    cmp #$6C                ; hidden: above the private horizon only below the game's floor ($6B at most)
        bcs hid2
        cmp PHZ,x
        beq hid2
        bcc hid2
        jsr ptpriv
        jmp done
hid2:   bit pvis                ; hidden
        bpl :+
        jsr podd
:       sta hprev
        jmp done
.ifndef NOVIS
top:    lda #$FF                ; h >= HR_HTOP: both horizons at the top
        sta f:GHZ,x
        sta PHZ,x
        lda hraw
        bra clip
.endif
vis:
.ifdef NOVIS
        sta f:GHZ,x
        sta hprev
.else
        sta hraw
        sta f:GHZ,x
        sta PHZ,x               ; (h > GHZ >= PHZ: both horizons move up)
        cmp #HR_HTOP
        bcs top
clip:   ldy #$C0                ; bit 7: visible (private horizon), bit 6: to the game too
        sty pvis
        tay                     ; (A = h)
        lda hr_u,y              ; column 2x - 1: v between hprev and h (the first point: HZO[x - 1] = $FF, not above)
        ldy hprev
        clc
        adc hr_u,y
        tay
        lda hr_vs,y
        beq even
        cmp HZO-1,x
        bcc even
        beq even
        sta HZO-1,x
        ldy hraw
        cmp hr_ve,y
        bne odd
        sty hprev
        tay                     ; same line: column 2x - 1 and 2x at once
        lda hr_rbv,y
        cmp curbank
        beq pbk
        cmp #$FF
        bne nsb
        tya                     ; a line of SB: two plots
        bra odd
nsb:    sta curbank
        ora hbk80
        sta f:VB_MBANK
pbk:    lda hr_vrhi,y
        ora hr_cmh-1,x
        sta PTR+1
        lda hr_vcol,y
        xba
        lda hr_vcol,y
        ldy hr_cml-1,x
        iny
.ifndef NOPLOT
        rep #$20
        .a16
        sta [PTR],y
        sep #$20
        .a8
.endif
        bra done
odd:    plotv5
even:   ldy hraw
        sty hprev
        plote
.endif
done:
.endmacro
.endif

.ifdef R5SEG
; hr_seg's single point (A = h, X = x). (R5) as rs_main: HZO[firstx - 1] = $FF around the point (ptpriv and the
; visible point have no firstx test), and pt with its visible point inline (ptl: the same flow as pt / ptvis)
rs_pt1: tay
        lda HZO-1,x
        pha
        lda #$FF
        sta HZO-1,x
        tya
        ptl
        pla
        sta HZO-1,x             ; (X kept by ptl)
        rtl
.endif

; a hidden point after a visible one (A = h, X = x): column 2x - 1 between
; hprev and h if above HZO[x - 1]. A, X kept, Y lost; pvis cleared.
.ifndef R5SEG
podd:   sta hraw
        lda pvis
        and #$40                ; the previous point was visible to the game too?
        sta gvp
        stz pvis
        ldy hraw
        lda hr_u,y
        ldy hprev
        clc
        adc hr_u,y
        tay
        lda hr_vs,y
        beq @r
        cmp HZO-1,x
        bcc @r
        beq @r
        cmp #HR_SBN + 1
        bcc @ok
        ldy gvp                 ; above the SB lines: only between points the game sees (as it was)
        beq @r
@ok:    sta HZO-1,x
        dex
        plotv 1
        inx
@r:     lda hraw
        rts

; a point the game hides (A = h <= $260E, X = x) that is above the private horizon PHZ: its pixels count only
; in the lines of SB (the game's own floor is above them): the column 2x - 1 up to the previous point when
; that one is in SB, or the game's own, and the column 2x (h <= $6B: always in SB). The same flow as ptvis,
; for a hidden-to-the-game point (pvis bit 7 only). X kept, A / Y lost; hprev = h.
ptpriv: sta hraw
        sta PHZ,x               ; (h <= the game's floor $6B: below HR_HTOP)
        lda pvis
        and #$40
        sta gvp
        lda #$80
        sta pvis
        cpx firstx
        beq @even
        ldy hraw
        lda hr_u,y
        ldy hprev
        clc
        adc hr_u,y
        tay
        lda hr_vs,y
        beq @even
        cmp HZO-1,x
        bcc @even
        beq @even
        cmp #HR_SBN + 1
        bcc @ok
        ldy gvp
        beq @even
@ok:    sta HZO-1,x
        dex
        plotv 1
        inx
@even:  ldy hraw
        plote
        lda hraw
        sta hprev
        rts

sbpl_o: tay                     ; column 2x + 1 (A = v')
        lda f:RS_BASE + sbc_o - $2B,x
        bra sbpl
sbpl_e: tay                     ; column 2x
        lda f:RS_BASE + sbc_e - $2B,x
sbpl:
.ifdef NOSB                     ; (bisect switch: no pixel into SB's lines at all, HRFLAGS="-D NOSB")
        rts
.endif
        cmp #$FF                ; (RS1: the column's SB offset by table, sbc_e / sbc_o; $FF = the dashboard's middle)
        beq @skip
        sta sbt
        tya
        eor #$FF
        sec
        adc sbh41               ; H = high byte of SB's line address = hi(SB) + HR_SBN - v'
        tay
        lsr a
        lsr a
        lsr a
        lsr a
        ora #$F0                ; the 4K bank of $70000 + H * 256 (MEMAC value, absolute: never a relative one)
        cmp curbank
        beq :+
        sta curbank
        sta f:VB_MBANK
:       tya
        and #$0F
        ora #$70                ; the window's high byte
        sta PTR+1
        lda #HR_SBRIDGE
        ldy sbt
.ifndef NOPLOT
        sta [PTR],y
.endif
@skip:  rts
.else
podd:   sta hraw
        tay                     ; (R5: Y = h from here)
        lda pvis
        and #$40                ; the previous point was visible to the game too?
        sta gvp
        stz pvis
        lda hr_u,y
        ldy hprev
        clc
        adc hr_u,y
        tay
        lda hr_vs,y
        beq @r
        cmp HZO-1,x
        bcc @r
        beq @r
        cmp #HR_SBN + 1
        bcc @ok
        ldy gvp                 ; above the SB lines: only between points the game sees (as it was)
        beq @r
@ok:    sta HZO-1,x
        plotv5
@r:     lda hraw
        rts

; a point the game hides (A = h <= $260E, X = x) that is above the private horizon PHZ: its pixels count only
; in the lines of SB (the game's own floor is above them): the column 2x - 1 up to the previous point when
; that one is in SB, or the game's own, and the column 2x (h <= $6B: always in SB). The same flow as ptvis,
; for a hidden-to-the-game point (pvis bit 7 only). X kept, A / Y lost; hprev = h.
; (R5) no `cpx firstx` (rs_main / rs_pt1: HZO[firstx - 1] = $FF), the odd plot by plotv5, the even one straight to SB:
; h <= $6B, so hr_rbe[h] is $FE (v' = 0) or $FF (SB; genhr.py asserts it), and curbank never holds either (relative
; 0..15, SB's $F0..$FA, $FD): plote's tests reduce to the $FE one. A is not used after the call (ptl: jmp done).
ptpriv: sta hraw
        sta PHZ,x               ; (h <= the game's floor $6B: below HR_HTOP)
        tay
        lda pvis
        and #$40
        sta gvp
        lda #$80
        sta pvis
        lda hr_u,y
        ldy hprev
        clc
        adc hr_u,y
        tay
        lda hr_vs,y
        beq @even
        cmp HZO-1,x
        bcc @even
        beq @even
        cmp #HR_SBN + 1
        bcc @ok
        ldy gvp
        beq @even
@ok:    sta HZO-1,x
        plotv5
@even:  ldy hraw
        sty hprev
        lda hr_rbe,y
        cmp #$FE
        beq @r                  ; v' = 0: nothing
        lda hr_ve,y
        jmp sbpl_e              ; (its rts returns from here)
@r:     rts

; (R5) the SB plot (sbpl below) with its column lookup, one copy per column parity (no bra): sbpl_e column 2x of game
; column X, sbpl_o5 column 2x - 1 (game column X - 1's odd one: sbc_o at - 1, as plotv5)
sbpl_o5: tay
        lda f:RS_BASE + sbc_o - $2C,x
.ifdef NOSB                     ; (bisect switch: no pixel into SB's lines at all, HRFLAGS="-D NOSB")
        rts
.endif
        cmp #$FF                ; (RS1: the column's SB offset by table, sbc_e / sbc_o; $FF = the dashboard's middle)
        beq @sko
        sta sbt
        tya
        eor #$FF
        sec
        adc sbh41               ; H = high byte of SB's line address = hi(SB) + HR_SBN - v'
        tay
        lsr a
        lsr a
        lsr a
        lsr a
        ora #$F0                ; the 4K bank of $70000 + H * 256 (MEMAC value, absolute: never a relative one)
        cmp curbank
        beq :+
        sta curbank
        sta f:VB_MBANK
:       tya
        and #$0F
        ora #$70                ; the window's high byte
        sta PTR+1
        lda #HR_SBRIDGE
        ldy sbt
.ifndef NOPLOT
        sta [PTR],y
.endif
@sko:  rts
sbpl_e: tay                     ; column 2x
        lda f:RS_BASE + sbc_e - $2B,x
.ifdef NOSB                     ; (bisect switch: no pixel into SB's lines at all, HRFLAGS="-D NOSB")
        rts
.endif
        cmp #$FF                ; (RS1: the column's SB offset by table, sbc_e / sbc_o; $FF = the dashboard's middle)
        beq @skip
        sta sbt
        tya
        eor #$FF
        sec
        adc sbh41               ; H = high byte of SB's line address = hi(SB) + HR_SBN - v'
        tay
        lsr a
        lsr a
        lsr a
        lsr a
        ora #$F0                ; the 4K bank of $70000 + H * 256 (MEMAC value, absolute: never a relative one)
        cmp curbank
        beq :+
        sta curbank
        sta f:VB_MBANK
:       tya
        and #$0F
        ora #$70                ; the window's high byte
        sta PTR+1
        lda #HR_SBRIDGE
        ldy sbt
.ifndef NOPLOT
        sta [PTR],y
.endif
@skip:  rts
.endif

; (RS1) SB's offset of the overlay column 2x (sbc_e) / 2x + 1 (sbc_o) of game column x = $2B..$D4 (c = max(0, 2x -
; XLO) + odd, as hr_cml / hr_cmh give it): c < SB_XL: c; c < SB_XR: $FF (the dashboard's middle, not drawn); else
; c - SB_XSH (the old sbpl's arithmetic, 8-bit)
.macro sbcol odd
        .repeat $D4 - $2B + 1, i
        .if 2 * ($2B + i) - HR_XLO < 0
        .byte odd
        .elseif 2 * ($2B + i) - HR_XLO + odd >= 256
        .byte (2 * ($2B + i) - HR_XLO + odd - HR_SBXSH) & $FF
        .elseif 2 * ($2B + i) - HR_XLO + odd < HR_SBXL
        .byte 2 * ($2B + i) - HR_XLO + odd
        .elseif 2 * ($2B + i) - HR_XLO + odd < HR_SBXR
        .byte $FF
        .else
        .byte 2 * ($2B + i) - HR_XLO + odd - HR_SBXSH
        .endif
        .endrepeat
.endmacro
sbc_e:  sbcol 0
sbc_o:  sbcol 1

; at the start of a frame (A16, I16; jsl from hr_seg): PHZ from its floor HR_PHZ0 and HZO (v' of the odd
; columns' horizon) at 0, columns $2C..$D3, two a store (unrolled); PHZ[$D4] = HR_PHZ0 too and PHZ[$D5] = 0, the
; skip scan's sentinel (G); HZO[$2B] (left of the first column, read by hr_fend); SB's line address base. (The
; per-frame MEMAC bank list vbankf is gone: the plots' banks are relative, hr_rbv / hr_rbe.)
        .a16
        .i16
rs_inithz:
        lda #HR_PHZ0 * 257
        .repeat ($D4 - $2C) / 2, i
        sta PHZ + $2C + 2 * i
        .endrepeat
        .repeat ($D4 - $2C) / 2, i
        stz HZO + $2C + 2 * i
        .endrepeat
        and #$00FF              ; column $D4 too, and PHZ[$D5] ($D1FB) = 0
        sta PHZ + $D4
.ifdef RSTEST                   ; (the Altirra switch test build: the old code's per-frame bank list, as 17411a0's init_hz)
        lda #$FFFF
        ldx #1
:       sta vbankf,x
        inx
        inx
        cpx #HR_SBN + 2
        bne :-
        sep #$20
        .a8
        ldy #HR_SBN + 1
:       tya
        eor #$FF
        sec
        adc #HR_LTOP + HR_NV
        lsr a
        lsr a
        lsr a
        clc
        adc hb_bk
        ora #$80
        sta vbankf,y
        iny
        cpy #HR_NV + 1
        bne :-
        rep #$20
        .a16
        lda #0                  ; (B = 0 below)
.endif
        sep #$20                ; (B = 0)
        .a8
        lda #HR_NV              ; left of the first column (read by hr_fend)
        sta HZO+$2B
        lda f:HDRAW             ; SB's lines: the high byte of the address of v' = HR_SBN (sbpl subtracts v')
        asl a
        tax                     ; (B = 0)
        lda hr_sbb+1,x
        clc
        adc #HR_SBN
        sta sbh41
        rep #$20
        .a16
        rtl

        .a8
        .i8
        .include "build/hrrs.inc"       ; S_1 .. S_RS_WMAX and rs_tab (mkrs.py)
.ifdef RSTEST
        .include "build/rstest.inc"     ; (the switch test: 17411a0's main loop and points, analysis/speed/mkrstest.py)
.endif

        .segment "CODE"

.ifdef DFLIP
; ------------------------------------------------- DF1 / R1: the deferred flip (make DFLIP=1, the default; DFLIP=0 = chunkend)
; hr_fend no longer waits at the frame's end for the blitter to take the frame's last starts (chunkend0's wait_blit loops and
; pck2's wait). dfend leaves them in a queue (dfq) and the flip to the VBI: the game's $42 is not written by hook0 fend any
; more; dfn holds its value until the frame's lists are done, then dfvbi (the VBI's first code, a trampoline at $9F6A before
; hook0 body) writes $42 = dfn and body / the game's VBI routine flip as before (commit first).
;   the queue (dfq), in chunkend0's order, one step each time the blitter is idle: 1 the frame's jobs (window copy, AH, blip,
;   compass, SB sky: chunkend0's loop, one start a call), 2 pck2's list PN_LIST (the targeting screen restored, the lamps:
;   panel.s pck2a, no wait), 3 (idle again: PN_LIST done) pck2's marker plot (pck2b, CPU), 4 a pending window copy (panel.s
;   sbfend), 5 the last chunk (qs: the sky's end and the tail; B1: one list per set, DF1's "list 0's rest" step is gone);
;   6 (idle again: the frame's lists are done, dfd) the frame's background fills if they were still pending at dfend (for the
;   buffer two ahead, not shown by this flip; dfbgp / dfbgt keep them apart from the next frame's bgp / bgtgt). dfq moves to
;   6 only after the last chunk's start, so dfq = 6 / 0 with the blitter idle means every list of the frame has run (a start
;   only happens when the list before is done: no gap between chunks can look like the end).
; Done test (dfdone): dfd (set at step 6, or when a pump saw dfq = 0 and the blitter idle) or dfq = 6 / 0 and BLITTER_BUSY
; = 0. Nothing else starts the blitter while dfq != 0: the next frame's jobs wait (dfjp), every main-code start runs with
; SB_LOCK held, and the VBI's starters (sbflip, pvx) need SB_LOCK = 0 and an idle blitter.
; Who pumps the queue (dfpump, no wait): dfend (once), proj.s (every point the game projects: dfpp), the next frame's jpump
; (every hr_seg call: dfjp); with waits: its jsetup (dfjs: up to step 4 only, as chunkend left it: pck patches the jobs' lists
; and PN_LIST, so those must have run and pck2's plot be done), hook0 hwclr (dfw: all of it, then the release waited for,
; before the game's $42 wait); the VBI: dfvbi before the commit (only up to VCOUNT DF_VCMAX) and dfpn after the commit (the
; rest, waiting: a flight that ended right after its frame end gets its lists finished).
; At most one flip is pending: the next frame's hwclr (hsky, before its clear and before hr_fend) waits for the release.
; The 25 Hz gate on and no tick since the frame's start: the main code would wait in hgate anyway, so dfend runs chunkend as
; DFLIP=0 does and the flip is released by the next VBI once the last chunk is done (dfq = 6). The byte dfoff
; (debugger) forces that path for every frame.
; (R1: this block lives in CODE, $A000-$CFFF: no high-bank code in $D000-$D7FF, RS1b.)
DF_VCMAX = 132                  ; dfvbi: drain before the commit only to VCOUNT 132 (line 264; the VBI starts at 124 = line 248)
G_FLIP   = $000042              ; the game's frame done / flip flag
G_HTC    = $009EBA              ; gate.s htc (ticks; mkpatch.py asserts the three addresses)
G_HLAST  = $009EBB              ; ... hlast (htc at the frame's start)
G_HGON   = $009EBC              ; ... hgon (the gate on)
PNL_VBI_ = $120000              ; hook0 vbipn's target before DF1 (snd.s snd_vbi, then panel.s pvbi)
PN_P2A   = HR_PANEL - $400      ; panel.s PANELX $07BC00: pck2a (PN_LIST started), $07BC03 pck2b (the marker plot)
PN_P2B   = HR_PANEL - $400 + 3
PJ_ARM   = $100001              ; proj.s: the operand of its first jmp (proj / $0003 = dfproj; proj.s disarms it)
dfa:    .word 0                 ; hr_fend's A at entry: the low byte is the game's $42 value (1 / 2) for this frame
dfn:    .byte 0                 ; the flip pending: its $42 value (0: none)
dfq:    .byte 0                 ; the queue's next step: 0 none, 1 jobs, 2 PN_LIST, 3 the marker plot, 4 window copy,
                                ; 5 the last chunk, 6 the fills
dfd:    .byte 0                 ; the frame's lists are done (step 6, or dfq = 0 and the blitter seen idle)
dfp2:   .byte 0                 ; pck2 wanted (the VBI drops it when the flight has ended)
dfbgp:  .byte 0                 ; the frame's background fills still to start (bgp at dfend)
dfbgt:  .byte 0                 ; ... their buffer (bgtgt at dfend)
dfsv:   .byte 0, 0, 0           ; the VBI's pumps: MCTLSH, VB_MCTL, VB_MBANK as found (pck2b, bgfill's first call)
dfdl:   .byte 0                 ; dfdr: dfq at or past this one ends the drain ($FF: only the empty queue)
dfoff:  .byte 0                 ; test switch (debugger): non-zero = dfend runs chunkend (no deferral; A/B runs)
jpnd:   .byte 0                 ; (R1b) this frame's jsetup still to do (hr_seg's first call found dfq at steps 1-3)

; dfpump: start what the queue has while the blitter is idle (no wait); dfq = 0: dfd when the blitter is idle.
; A8 X16, DBR = 1; the main code holds SB_LOCK (the VBI calls it only with SB_LOCK = 0). X, Y lost.
        .a8
        .i16
dfpump:
@lp:    lda dfq
        bne :+
        jmp @e
:       lda f:VB_BLIT
        bne @r
        lda dfq
        cmp #1
        bne @s2
        jsr jobs                ; 1: the frame's jobs (chunkend0's loop; its fills were moved to dfbgp), one a call
        bcs @r
        inc dfq
        bra @lp
@s2:    cmp #2
        bne @s3
        inc dfq
        lda dfp2                ; 2: pck2's list (the targeting screen restored, the lamps)
        beq :+
        jsl PN_P2A
        rts
:       inc dfq                 ; (no pck2: no plot either)
        bra @lp
@s3:    cmp #3
        bne @s4
        inc dfq
        lda dfp2                ; 3: PN_LIST done: the marker plotted on it (CPU)
        beq @lp
        stz dfp2
        jsl PN_P2B
        bra @lp
@s4:    cmp #4
        bne @s5
        inc dfq
        jsl SB_FEND             ; 4: a pending window copy (panel.s sbfend: the blitter is idle)
        bra @lp
@s5:    cmp #5
        bne @s6
        rep #$20
        .a16
        lda qs                  ; 5: the list set from qs (its last chunk, the tail)
        jsr lstartx
        sep #$20
        .a8
        inc dfq                 ; (after the start: the VBI must not see step 6 before it)
@r:     rts
@s6:    stz dfq
        lda dfn                 ; 6: idle after the last chunk: the frame's lists are done
        beq :+
        lda #1
        sta dfd
:       lda dfbgp               ; then the frame's fills, if still pending, into their buffer (bgtgt may be the next
        beq @r                  ; frame's by now)
        stz dfbgp
        lda bgtgt
        pha
        lda dfbgt
        sta bgtgt
        jsr bgfill
        pla
        sta bgtgt
        rts
@e:     lda f:VB_BLIT
        bne @r
        lda dfn
        beq @r
        lda #1                  ; the frame's lists are done (seen idle with nothing left to start)
        sta dfd
        rts

; dfdrain: the queue to the end, waiting for the blitter. dfdr4: only until pck2 is done (steps 1-3: what chunkend left
; finished before the next frame's pck). A8 X16, DBR = 1, SB_LOCK held (or the VBI with SB_LOCK = 0). X, Y lost.
dfdrain:
        lda #$FF
        bra dfdr
dfdr4:  lda #4
dfdr:   sta dfdl
@l:     jsr dfpump
        lda dfq
        beq @x
        cmp dfdl
        bcs @x
:       lda f:VB_BLIT
        bne :-
        bra @l
@x:     rts

; dfinfl: Z set = the game's VBI routine is the flight one (hook0 chain). A8.
dfinfl: lda f:H0_CHAIN
        cmp #<CH_FLIGHT
        bne :+
        lda f:H0_CHAIN + 1
        cmp #>CH_FLIGHT
:       rts

; dfmsv / dfmrs: MEMAC A as the interrupted code had it (the VBI's pumps). A8, DBR = 1.
dfmsv:  lda f:MCTLSH
        sta dfsv
        lda f:VB_MCTL
        sta dfsv + 1
        lda f:VB_MBANK
        sta dfsv + 2
        rts
dfmrs:  lda dfsv + 2
        sta f:VB_MBANK
        lda dfsv
        sta f:MCTLSH
        lda dfsv + 1
        sta f:VB_MCTL
        rts

; dfjp (jpump): the queue first; then (R1b) the frame's jsetup if it is pending (jpnd) and the queue is past step 3
; (or empty); the frame's own jobs only when the queue is empty. A16 X16 in and out, X and Y kept.
dfjp:   phx
        phy
        sep #$20
        .a8
        inc SB_LOCK             ; (a blitter start sequence: the VBI's window copy waits, panel.s sbflip)
        jsr dfpump
        lda jpnd
        beq @j
        lda dfq
        beq :+
        cmp #4
        bcc @x                  ; (steps 1-3 still: the next hr_seg call, or jfend)
:       stz jpnd
        rep #$20
        .a16
        jsr jsetf               ; (no wait in its dfjs now: dfq is 0 or >= 4)
        sep #$20
        .a8
@j:     lda dfq
        bne @x
        lda ahp
        ora blp
        ora cpp
        ora bgp
        beq @x
        lda f:VB_BLIT
        bne @x
        jsr jobs
@x:     dec SB_LOCK
        rep #$20
        .a16
        ply
        plx
        rts

; dfpp (proj.s, the game's per-point projection, every call while the queue is not empty: hrsyms.inc HR_DFQ / HR_DFPP):
; one pump, no wait. The projection stage's first points come before its first hr_seg call (jpump), right after the
; decode (scene.s), in which nothing pumps. JSL, A16 X16 in (proj.s), all registers, DBR and D kept.
        .a16
        .i16
dfpp:   php
        sep #$20                ; (R1b) the blitter busy: dfpump could start nothing, so no pump (A is not an input)
        .a8
        lda f:VB_BLIT
        beq :+
        plp
        rtl
:       phb
        phx
        phy
        pea $0101
        plb
        plb
        sep #$20
        .a8
        lda SB_LOCK             ; (not from inside a start sequence: proj.s runs between the game's own steps)
        bne :+
        inc SB_LOCK
        jsr dfmsv               ; (MEMAC A as found: off in the game's code)
        jsr dfpump
        jsr dfmrs
        dec SB_LOCK
:       rep #$30
        .a16
        ply
        plx
        plb
        plp
        rtl

; (R1) long entries for the code in RSEG (dfw_r, dfpn_r, dfvbi: bank $4B, CODE is full). RTS / RTL keep the flags (dfdone,
; dfinfl: Z). The jump table's slots $01A018 / $01A01B land on dfw / dfpn here.
dfw:    jml RS_BASE + dfw_r
dfpn:   jml RS_BASE + dfpn_r
dfpump_l:
        jsr dfpump
        rtl
dfdrain_l:
        jsr dfdrain
        rtl
dfdone_l:
        jsr dfdone
        rtl
dfinfl_l:
        jsr dfinfl
        rtl
dfmsv_l:
        jsr dfmsv
        rtl
dfmrs_l:
        jsr dfmrs
        rtl

; (R1) in CODE2 (CODE is full): dfend, dfjs, dfbg.
        .segment "CODE2"
; dfend (hr_fend, in chunkend's place): the queue set up, the flip handed to the VBI, what can start now started.
; The 25 Hz gate on and no tick since this frame's start (hgate will wait for the tick anyway), or the test switch dfoff:
; chunkend as with DFLIP=0 (the CPU waits for the starts; pck2 and the fills in its order) and the flip released by the
; next VBI once the last chunk has finished (dfq = 6; R1: DF1 released at once, dfd). A16 X16 in and out, DBR = 1.
        .a16
dfend:  sep #$20
        .a8
        lda dfoff
        bne @c
        lda f:G_HGON
        beq @d
        lda f:G_HTC
        cmp f:G_HLAST
        bne @d
@c:     rep #$20
        .a16
        jsr chunkend            ; (A16 in and out)
        sep #$20
        .a8
        stz dfp2                ; (R1) chunkend started the last chunk but does not wait for it: the queue's step 6
        stz dfd                 ; (dfbgp is 0: chunkend ran the fills), so the release still needs the blitter idle
        lda #6                  ; (dfdone: dfq = 6 and BUSY = 0; DF1 set dfd here and released at the next VBI even
        sta dfq                 ; with the last chunk still running, as DFLIP=0's $42 does)
        lda dfa
        sta dfn
        bra @x
@d:     inc SB_LOCK
        lda bgp                 ; the frame's fills, if not started yet: the queue's step 6 (into this frame's bgtgt)
        sta dfbgp
        stz bgp
        lda bgtgt
        sta dfbgt
        lda #1
        sta dfq
        sta dfp2
        stz dfd
        lda dfa                 ; the flip is pending from here (dfq first: the VBI must not see an empty queue)
        sta dfn
        rep #$20
        .a16
        lda #$0003              ; proj.s armed: its $100000 jmp to $100003 (dfproj: a pump a point while dfq != 0)
        sta f:PJ_ARM
        sep #$20
        .a8
        jsr dfmsv               ; (MEMAC A as hr_fend left it, off, for the game's code: a first bgfill turns it on)
        jsr dfpump
        jsr dfmrs
        dec SB_LOCK
@x:     rep #$20
        .a16
        rts

; dfjs (jsetup's first call): the last frame's queue up to pck2's plot (pck patches the jobs' lists and PN_LIST: as
; chunkend left them, those lists have run and the marker is plotted; the rest goes on through the pumps), then flbgf.
; A16 X16 in and out, X and Y kept.
dfjs:   phx
        phy
        sep #$20
        .a8
        inc SB_LOCK
        jsr dfdr4
        dec SB_LOCK
        rep #$20
        .a16
        ply
        plx
        jmp flbgf

; dfdone: A != 0 (Z clear) when the frame's lists are done. A8, DBR = 1. (R1b: in CODE2, CODE is full.)
        .a8
dfdone: lda dfd
        bne @r
        lda dfq
        beq :+
        cmp #6                  ; (6: the last chunk started, the fills not yet)
        bne @no
:       lda f:VB_BLIT
        bne @no
        inc a                   ; (A = 1: done)
        rts
@no:    lda #0
@r:     rts

; dfbg (jobs, the background fills): Z clear = not yet. The game's $42, or the previous frame's deferred flip (dfn): bgtgt
; is the buffer on screen until it is done. (A frame's fills still pending at its end go at the queue's step 6, not here:
; dfend hides bgp from jobs.) A8, DBR = 1.
        .a8
dfbg:   lda f:G_FLIP
        ora dfn
        rts


; (R1) in RSEG, bank $4B $0000-$3FFF (CODE is full; entered only by long jumps: the jump table's stubs, mkpatch.py's VBI
; trampoline jml $4B:dfvbi). DBR = 1 inside, so the bank-1 variables are plain absolute; bank-1 code through the _l
; wrappers above. (Not $D000-$D7FF: RS1b.)
        .segment "RSEG"
; dfw (hook0 hwclr, before the game's $42 wait): the queue drained, then the VBI's release waited for (dfn = 0; the same
; VBI's game routine flips and clears $42). From the bank-0 stub php / sei / clc / xce / jsl: native, A8 X8, DBR = 0,
; D = 0; X and Y kept (hwclr's X is the buffer offset for the clear).
        .i8
dfw_r:  phx
        phy
        phb
        pea $0101
        plb
        plb
        rep #$10
        .i16
        inc SB_LOCK
        jsl $010000 + dfmsv_l   ; (the game's code runs with MEMAC A off: as found after pck2b / a first bgfill)
        jsl $010000 + dfdrain_l
        jsl $010000 + dfmrs_l
        dec SB_LOCK
:       lda dfn
        bne :-
        sep #$10
        .i8
        plb
        ply
        plx
        rtl

; dfpn (hook0 vbipn, after the commit): the queue's starts to the end, waiting (not with the options page open: the main
; code drains it; not with SB_LOCK held: the main code is in a start sequence and goes on). Not in flight: pck2 dropped.
; Then snd.s snd_vbi as before. A16 X16 in (vbipn), kept; DBR = 0.
        .a16
        .i16
dfpn_r: php
        phb
        pha
        phx
        phy
        pea $0101
        plb
        plb
        sep #$20
        .a8
        lda f:H0_OPG
        bne @x
        jsl $010000 + dfinfl_l
        beq :+
        stz dfp2                ; (the flight has ended: its pck2 is not wanted)
:       lda dfq
        beq @x
        lda SB_LOCK
        bne @x
        jsl $010000 + dfmsv_l
@l:     jsl $010000 + dfpump_l
        lda dfq
        beq @d
:       lda f:VB_BLIT
        bne :-
        bra @l
@d:     jsl $010000 + dfmrs_l
@x:     rep #$30
        .a16
        ply
        plx
        pla
        plb
        plp
        jml PNL_VBI_

; dfvbi: the VBI's first code (mkpatch.py's trampoline at $9F6A: jml here; hook0 vbi jumps to it), before hook0 body's
; commit. With a flip pending: done -> the game's $42 = dfn (in flight; out of it the flip is dropped: no flight VBI to
; flip it, as the game's own $42 would have stayed), dfn = 0; else, with SB_LOCK = 0, in flight and the options page closed,
; the queue pumped until done or VCOUNT DF_VCMAX (then done -> released now). Emulation mode in (the OS's VBI: I set, A X Y
; saved; Y is body's, kept); native inside (no NMI can come: no DLIs since blank ANTIC); jml body out.
        .a8
        .i8
dfvbi:  lda f:$010000 + dfn
        beq @out
        clc
        xce
        phy
        phb
        pea $0101
        plb
        plb
        rep #$10
        .i16
        jsl $010000 + dfdone_l
        bne @rel
        lda SB_LOCK
        bne @n
        lda f:H0_OPG
        bne @n
        jsl $010000 + dfinfl_l
        bne @n
        jsl $010000 + dfmsv_l
@l:     jsl $010000 + dfpump_l
        jsl $010000 + dfdone_l
        bne @rs
.ifdef NTFIX
        lda f:SET_HW_NTSC       ; (NTFIX, analysis/ntsc/SHIFT8-notes.md) NTSC: VCOUNT never reaches DF_VCMAX (its frame ends at
        bne @rs                 ; VCOUNT 130), the loop ran on to the wrap and the commit slipped into the next frame: one pump only
.endif
        lda f:VCOUNT
        sec
        sbc #124
        cmp #DF_VCMAX - 124
        bcc @l
@rs:    jsl $010000 + dfmrs_l
        jsl $010000 + dfdone_l
        beq @n
@rel:   jsl $010000 + dfinfl_l
        bne @drop
        lda dfn
        sta f:G_FLIP            ; the game's frame done: body flips the overlay (shxdl), the game's VBI routine its own
@drop:  stz dfn
        stz dfd
@n:     sep #$10
        .i8
        plb
        ply
        sec
        xce
@out:   jml H0_BODY
        .segment "CODE"

.endif

; ---------------------------------------------------------------- (R2) hr_calc by tables (RSEG, bank $4B)
.ifdef R2CALC
        .segment "RSEG"
; r2calc (hr_calc's stub in CODE, jsl; objs.s ovbi in the VBI when $DA, $DC or $DD changed): A16 X16 in, D = 0 (the game's
; $DA, $DC, $DD on the direct page, bank 0), any DBR; A16 X16 out, DBR kept. The old hr_calc (R2CALC=0) per channel c
; (TAB[c] = R, G, B) and band b, with bs / b1 / bt = TAB[c][$DD] / TAB[c][$DA] / TAB[c][$DC], its software mul, shr7, mix:
;   sky     s = shr7(KS[b] * bs)                                           -> OUT[c * 64 + b]
;   ridge   mix(b1, HP[b]):  b1 + hi((s - b1) * HP[b]) if s >= b1, else b1 - hi((b1 - s) * HP[b])  -> OUT[c * 64 + 16 + b]
;   terrain t = shr7(KT[b] * bt), mix(t, HT[b]) the same way               -> OUT[c * 64 + 48 + b]
; Every product has a per-band constant factor (coef.bin), so each is one lookup in R2TAB (mkr2tab.py: page b = band b,
; byte = the other factor): X16 = b << 8 | byte (B = the band, A = the byte, tax). Then the entries palent wrote, each once:
; palette 1 HR_TER.. (terrain), HR_SKYC.. (sky), HR_RIDGE.. (ridges), palette 2 the same + 128 and HR_DASHTER (= its terrain
; band), streamed: a CB write advances CSEL (VBXE FX 1.26 manual p. 26, "Write to CB (but not to CR nor CG) will automatically
; increase CSEL", and p. 42, CSEL). Left as palent left them: PSEL = 1, CSEL = HR_RIDGE + 128 + HR_BANDS. OUT is the same
; (panel.s dpal reads it). DBR = 1 inside: TAB, OUT and the scratch bytes (the old hr_calc's bs, b1, bt, vs, mfrom) absolute.
.assert HR_SKYC = HR_TER + HR_BANDS, error, "r2calc: terrain and sky entries are one run"
.assert HR_DASHTER >= HR_TER .and HR_DASHTER < HR_TER + HR_BANDS, error, "r2calc: HR_DASHTER is a terrain band"
.assert HR_RIDGE >= HR_SKYC + HR_BANDS .and HR_RIDGE + HR_BANDS <= 128, error, "r2calc: palette 2 mirror = entry + 128"
.assert HR_BANDS <= 16, error, "r2calc: OUT roles are 16 apart"

; one channel c: A8 X16 in and out, DBR = 1, D = 0
.macro R2CH c
        .local bl, rn, rs, tn, ts
        lda #0
        xba                     ; B = 0: tax gives X16 = the colour
        lda $DD
        tax
        lda TAB + c * 256,x
        sta bs
        lda $DA
        tax
        lda TAB + c * 256,x
        sta b1
        lda $DC
        tax
        lda TAB + c * 256,x
        sta bt
        ldy #0                  ; Y = the band (OUT offset), B = the band (the tables' page)
bl:     lda bs
        tax
        lda f:RS_BASE + R2SK,x  ; sky
        sta vs
        sta OUT + c * 64,y
        sec
        sbc b1
        bcc rn
        tax                     ; s >= b1: b1 + hi((s - b1) * HP[b])
        lda f:RS_BASE + R2MP,x
        clc
        adc b1
        bra rs
rn:     eor #$FF                ; s < b1: b1 - hi((b1 - s) * HP[b])
        inc a
        tax
        lda b1
        sec
        sbc f:RS_BASE + R2MP,x
rs:     sta OUT + c * 64 + 16,y ; ridge
        lda bt
        tax
        lda f:RS_BASE + R2KT,x
        sta mfrom               ; t
        lda vs
        sec
        sbc mfrom
        bcc tn
        tax                     ; s >= t: t + hi((s - t) * HT[b])
        lda f:RS_BASE + R2MT,x
        clc
        adc mfrom
        bra ts
tn:     eor #$FF                ; s < t: t - hi((t - s) * HT[b])
        inc a
        tax
        lda mfrom
        sec
        sbc f:RS_BASE + R2MT,x
ts:     sta OUT + c * 64 + 48,y ; terrain
        xba                     ; the next band
        inc a
        xba
        iny
        cpy #HR_BANDS
        bne bl
.endmacro

        .a16
        .i16
r2calc: phb
        pea $0101
        plb
        plb
        sep #$20
        .a8
        R2CH 0
        R2CH 1
        R2CH 2
        lda #1                  ; palette 1
        sta f:VB_PSEL
        ldy #$00
        jsr r2wr
        lda #2                  ; palette 2: HR_DASHTER (the window triangles' terrain before the first copy), the mirror
        sta f:VB_PSEL
        lda #HR_DASHTER
        sta f:VB_CSEL
        lda OUT + 48 + HR_DASHTER - HR_TER
        sta f:VB_CR
        lda OUT + 64 + 48 + HR_DASHTER - HR_TER
        sta f:VB_CG
        lda OUT + 128 + 48 + HR_DASHTER - HR_TER
        sta f:VB_CB
        ldy #$80
        jsr r2wr
        lda #1                  ; (palette 1 selected, as palent)
        sta f:VB_PSEL
        rep #$30
        .a16
        .i16
        plb
        rtl

; r2wr: Y = $00 (palette 1) / $80 (palette 2's mirror): terrain + sky as one run from HR_TER, the ridges from HR_RIDGE.
; A8 X16, DBR = 1.
        .a8
        .i16
r2wr:   tya
        ora #HR_TER
        sta f:VB_CSEL
        ldx #0
:       lda OUT + 48,x          ; terrain
        sta f:VB_CR
        lda OUT + 64 + 48,x
        sta f:VB_CG
        lda OUT + 128 + 48,x
        sta f:VB_CB             ; (CSEL + 1)
        inx
        cpx #HR_BANDS
        bne :-
        ldx #0
:       lda OUT,x               ; sky (CSEL = HR_SKYC here)
        sta f:VB_CR
        lda OUT + 64,x
        sta f:VB_CG
        lda OUT + 128,x
        sta f:VB_CB
        inx
        cpx #HR_BANDS
        bne :-
        tya
        ora #HR_RIDGE
        sta f:VB_CSEL
        ldx #0
:       lda OUT + 16,x          ; ridges
        sta f:VB_CR
        lda OUT + 64 + 16,x
        sta f:VB_CG
        lda OUT + 128 + 16,x
        sta f:VB_CB
        inx
        cpx #HR_BANDS
        bne :-
        rts
        .a8
        .i8

; the tables (mkr2tab.py from coef.bin): 4 blocks of HR_BANDS pages, page-aligned (hires.cfg R2TAB align $100)
        .segment "R2TAB"
R2SK:   .incbin "build/r2tab.bin", 0, HR_BANDS * 256                     ; shr7(KS[b] * v)
R2KT:   .incbin "build/r2tab.bin", HR_BANDS * 256, HR_BANDS * 256        ; shr7(KT[b] * v)
R2MP:   .incbin "build/r2tab.bin", 2 * HR_BANDS * 256, HR_BANDS * 256    ; hi(d * HP[b])
R2MT:   .incbin "build/r2tab.bin", 3 * HR_BANDS * 256, HR_BANDS * 256    ; hi(d * HT[b])
.assert <R2SK = 0, error, "R2TAB: page-aligned"
        .segment "CODE"
.endif

; ---------------------------------------------------------------- SAFESTART (make SAFESTART=1, default): the START only on an idle blitter
; Every blitter START of the game units is vbxe.inc's BSTART: with SAFESTART and DIAG=0 a jsl here (bank $4B $6000, SS_BASE: the
; same 4 bytes as the sta, so no unit moves). A START written while the blitter still runs is ignored by the VBXE (BLITTER_START,
; VBXE FX 1.27 manual: "writing 1 while the Blitter is working is ignored"; real HW: PROBE4-notes B, DIAG1 / DIAGFPS carts), so
; ssent writes it only once BLITTER_BUSY ($D653 read: BCB_LOAD | BUSY, 0 = idle) is idle for sure, polling at most SS_POLLS times
; (the timeout: the START written anyway, as before).
; SAFE2: "idle for sure" = SS_K reads of 0 in a row, SS_GAP+ CPU cycles apart (vbxe.inc; analysis/art1/SAFE2-notes.md): the real
; FX 1.27 reads 0 for a moment while a game list still runs (the SAFESTART DIAG cart: STARTs lost right after an idle read, with
; SB_LOCK held and no race), so a single idle read is not enough; a busy read restarts the window. Every START confirms, also when
; the first read is idle (a caller's own idle read may have been such a moment just as well).
; Fast path (SS_K idle reads at once, any mode): the last read -> write gap is bne / pla / sta f: (~10 cycles). Busy: native mode
; for X16 poll / Y16 window counts, then the write right after the last idle read (beq / lda d,s / sta f:, ~13 cycles).
; Entered by jsl with any sizes, emulation (hires.s tbtri, the game's VBI: no NMI there, blank ANTIC has no DLIs) or native, any
; DBR / D; A, X, Y, P and E returned unchanged (A: its low byte is the START value, B untouched). Long addressing only.
; Interrupt starters: analysis/art1/SAFESTART-notes.md (a VBI starter cannot run inside a main-code start sequence: SB_LOCK).
.if .defined(SAFESTART) .and .not .defined(DIAG)
        .segment "SAFE"
        .a8
        .i8
ssent:  php                     ; the caller's flags, M / X
        sep #$20
        .a8
        pha                     ; the START value
        lda f:VB_BLIT           ; BLITTER_BUSY, read 1 of SS_K
        bne @busy
.repeat SS_K - 1
        nop                     ; (SS_GAP: bne 2 + 4 nop 8 + lda f: 5 = 15 cycles from read to read)
        nop
        nop
        nop
        lda f:VB_BLIT           ; reads 2 .. SS_K: all idle, or the wait below
        bne @busy
.endrep
        pla
        sta f:VB_BLIT           ; the START (idle for sure)
        plp
        rtl
@busy:  clc
        xce                     ; native (C = the caller's E; M = 1 here)
        php                     ; (C = E, X as it was: 1 in emulation)
        rep #$10
        .i16
        phx
        phy
        ldx #0                  ; SS_POLLS = 65536 polls (dex from 0, one a read)
@rs:    ldy #SS_K               ; a new window: SS_K idle reads in a row needed
@w:     lda f:VB_BLIT
        bne @bz
        dey
        beq @go                 ; SS_K in a row: idle for sure
        dex                     ; (read to read: lda f: 5 + bne 2 + dey 2 + beq 2 + dex 2 + bne 3 = 16 >= SS_GAP)
        bne @w
        bra @go                 ; (the timeout)
@bz:    dex                     ; busy: the window restarts
        bne @rs
@go:    lda 6,s                 ; the START value (S: 1,2 Y | 3,4 X | 5 P | 6 A | 7 the caller's P | 8..10 the jsl return)
        sta f:VB_BLIT           ; the START (idle for sure, or the timeout)
        ply
        plx
        plp                     ; (X size; C = the caller's E)
        xce
        pla                     ; (A as it came: the START value)
        plp                     ; the caller's flags and sizes
        rtl
.assert SS_GAP <= 2 + 4 * 2 + 5, error, "ssent: the fast path's read spacing"
.assert SS_K >= 2, error, "ssent: SS_K"
.assert SS_POLLS = 65536, error, "ssent: ldx #0 / dex counts 65536"
.assert ssent = SS_BASE & $FFFF, error, "SAFE: ssent at SS_BASE (hires.cfg SAFE)"
.assert RS_BANK = SS_BASE >> 16, error, "SAFE: bank $4B"
        .segment "CODE"
        .a8
        .i8
.endif

.ifdef DIAG
; ---------------------------------------------------------------- DIAG1 (make DIAG=1, test only): starts on a busy blitter
; Every blitter START of the game units is vbxe.inc's BSTART id: in this build a jsl to stub `id` here (bank $4B $6000, DG_BASE;
; 16 bytes each, so every unit computes the address from the id alone). A START written while the blitter still runs is ignored
; by the VBXE (BLITTER_START: "writing 1 while the Blitter is working is ignored", VBXE FX 1.27 manual; real HW: PROBE4-notes B,
; 10000 / 10000), so each such write is a lost list. The stub reads BLITTER_BUSY ($D653 read) right before its own write (the
; gap: lda f: / xba / sta f:, ~11 cycles) and counts per site (vbxe.inc DG_*: count, SB_LOCK state, two callers) and in total.
; Race: a START of another stub (a VBI starter interrupting a main-code stub) between this stub's DG_NST snapshot and its write
; is counted separately (DG_RTOT / DG_RC): there the BUSY read may have seen an idle blitter and the write still landed on the
; other list. Starts outside the stubs do not exist in the game units (all 37 sites converted; DIAG1-notes.md).
; Entered by jsl with any sizes, emulation or native, any DBR / D; switches to native itself (the stack stays where it is: page 1
; in emulation) and returns the caller's E, P, A, X, Y unchanged (rtl). Only long addressing: DBR / D unused.
        .segment "DIAG"
dgstub:
.repeat DG_NSITE, n
        php                     ; the caller's flags and sizes
        clc
        xce                     ; native (C = the caller's E)
        php                     ; (C = E, M / X as they were)
        rep #$30
        .a16
        .i16
        pha
        phx
        phy
        ldx #n * 2
        jmp dgcom
        .byte 0                 ; (DG_SSZ)
.endrep
.assert * - dgstub = DG_NSITE * DG_SSZ, error, "DIAG: stub size"

; stack here: 1,2 Y | 3,4 X | 5,6 A | 7 P (C = the caller's E) | 8 the caller's P | 9..11 the jsl return | 12.. the caller's frame
; X = 2 * site
        .a16
        .i16
dgcom:  sep #$20
        .a8
.ifdef SAFESTART
; (SAFESTART) wait until idle for sure (SAFE2: SS_K idle reads in a row, as ssent; at most SS_POLLS polls), counted per site:
; a wait = busy at the first read (as the SAFESTART cart counted it), a false idle = a busy read after an idle one inside the
; window (every one, also in a START whose first read was idle), a timeout. 1,s here: the idle reads still needed.
        lda #SS_K
        pha                     ; (the caller's frame one byte deeper until @rdy)
        ldy #0                  ; SS_POLLS = 65536 polls (dey from 0, one a read)
        lda f:VB_BLIT           ; the first read
        beq @z
        rep #$20                ; busy: a wait
        .a16
        lda f:DG_WT,x
        inc a
        beq :+
        sta f:DG_WT,x
:       lda f:DG_WTOT
        inc a
        beq :+
        sta f:DG_WTOT
:       sep #$20
        .a8
        bra @nx
@rs:    lda #SS_K               ; a new window
        sta 1,s
@wt:    lda f:VB_BLIT
        bne @bz
@z:     lda 1,s                 ; idle: one more in a row (read to read >= 24 cycles >= SS_GAP)
        dec a
        sta 1,s
        beq @rdy                ; SS_K in a row: idle for sure
        dey
        bne @wt
        bra @to
@bz:    lda 1,s                 ; busy
        cmp #SS_K
        beq @nx                 ; no idle read before it in this window
        rep #$20                ; an idle read, then busy: a false idle
        .a16
        lda f:DG_FI,x
        inc a
        beq :+
        sta f:DG_FI,x
:       lda f:DG_FTOT
        inc a
        beq :+
        sta f:DG_FTOT
:       sep #$20
        .a8
@nx:    dey
        bne @rs
@to:    rep #$20                ; the timeout: counted; the START written anyway (and counted as lost below: still busy)
        .a16
        lda f:DG_TO,x
        inc a
        beq :+
        sta f:DG_TO,x
:       lda f:DG_TTOT
        inc a
        beq :+
        sta f:DG_TTOT
:       sep #$20
        .a8
@rdy:   pla                     ; (the window count: the frame as at dgcom again)
.endif
        lda f:DG_NST            ; the stub starts so far (one more by the time of the write below: a race)
        tay
        lda 5,s                 ; the caller's A (low byte): what its sta f:VB_BLIT wrote
        xba
        lda f:VB_BLIT           ; BLITTER_BUSY right before the write
        xba                     ; A = the value, B = BUSY
        sta f:VB_BLIT           ; the START (the site's own write)
        tya
        eor f:DG_NST            ; 0: no other stub started since the snapshot
        pha                     ; (the race flag; the caller's frame at S + 13 from here)
        lda f:DG_NST
        inc a
        sta f:DG_NST
        xba                     ; A = BUSY (flags)
        bne :+
        jmp @nl                 ; idle: the START took
:       rep #$20                ; lost: the counts (saturating)
        .a16
        lda f:DG_CNT,x
        inc a
        beq :+
        sta f:DG_CNT,x
:       lda f:DG_TOT
        inc a
        beq :+
        sta f:DG_TOT
:       txy                     ; the caller: the word above the site routine's frame (dgofft: what it pushed before the site)
        tsc
        clc
        adc #13
        adc f:RS_BASE + dgofft,x
        tax
        lda f:$000000,x         ; (the stack is in bank 0) a jsr / jsl return address - 1
        inc a
        tyx
        sta f:DG_LCALL
        cmp f:DG_CA,x           ; caller A, else caller B, else only the site's count
        beq @a
        pha
        lda f:DG_NA,x
        bne @b
        pla
        sta f:DG_CA,x
@a:     lda f:DG_NA,x
        inc a
        beq @m
        sta f:DG_NA,x
        bra @m
@b:     pla
        cmp f:DG_CB,x
        beq @bb
        pha
        lda f:DG_NB,x
        bne @o
        pla
        sta f:DG_CB,x
@bb:    lda f:DG_NB,x
        inc a
        beq @m
        sta f:DG_NB,x
        bra @m
@o:     pla
@m:     sep #$20
        .a8
        txa                     ; (A8: X's low byte, 2 * site)
        lsr a
        sta f:DG_LSITE
        lda f:DG_TM             ; the flight time, VCOUNT, the lock
        sta f:DG_LMIN
        lda f:DG_TS
        sta f:DG_LSEC
        lda f:VCOUNT
        sta f:DG_LVC
        lda f:$010000 + SB_LOCK
        beq :+
        lda #2                  ; (a main-code start sequence holds SB_LOCK)
        bra :++
:       lda #1
:       ora f:DG_MASK,x
        sta f:DG_MASK,x
@nl:    pla                     ; the race flag
        beq @x
        rep #$20
        .a16
        lda f:DG_RTOT
        inc a
        beq :+
        sta f:DG_RTOT
:       lda f:DG_RC,x
        inc a
        beq :+
        sta f:DG_RC,x
:       sep #$20
        .a8
        txa
        lsr a
        sta f:DG_RLAST
@x:     rep #$30
        .a16
        .i16
        ply
        plx
        pla
        plp                     ; (M / X; C = the caller's E)
        xce
        plp                     ; the caller's flags (and M / X)
        rtl
; per site: the bytes its routine pushed between its entry and the site (the caller word's offset); 0 where nothing (or unknown:
; the word is then whatever lies there, DIAG1-notes.md)
dgofft: .word 0                 ; (0 unused)
        .word 0, 0, 0           ; 1-3 hr_appr
        .word 4                 ; 4 bgfill (phx / phy, X16)
        .repeat DG_NSITE - 5
        .word 0
        .endrep
.assert * - dgofft = DG_NSITE * 2, error, "DIAG: dgofft"

        .segment "DIAGD"
dgdata: .res DG_END - DG_DATA, 0
.assert dgstub = DG_BASE & $FFFF, error, "DIAG: the stubs at DG_BASE (hires.cfg DIAG)"
.assert dgdata = DG_DATA & $FFFF, error, "DIAG: the counters at DG_DATA (hires.cfg DIAGD)"
.assert RS_BANK = DG_BASE >> 16 && RS_BANK = DG_DATA >> 16, error, "DIAG: bank $4B"
.ifdef AESKIP
.assert DG_END <= AE_CP, error, "DIAG: the counters below panel.s aesk's copy AE_CP (vbxe.inc)"
.endif
        .segment "CODE"
        .a8
        .i8
.endif
