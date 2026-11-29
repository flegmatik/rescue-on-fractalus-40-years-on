; vbxe.inc - the VBXE FX registers every game unit uses (docs/kb/10-vbxe.md), at one page: VBPAGE ($D6 = the standard $D640, the
; default; $D7 = a VBXE jumpered to $D740).  The Makefile assembles every unit that includes this file twice: once as it is (the
; cart's bytes) and once with `-D VBPAGE=$D7` into build/d7/; mkreloc.py diffs the two and lists every $D6 byte that must become
; $D7 (build/vbreloc.bin, incbin'd by hwd.s); hwd.s stores $D7 at those addresses at boot when it finds the VBXE at $D740.
; So: every VBXE register access must go through these names (absolute / long, indexed or not); never a literal $D6xx, never an
; address built at run time from a page byte (mkreloc.py's guard rejects literal $D640..$D67F / $D740..$D77F in the units' sources).
; hwd.s does NOT include this file: its probes read both pages literally.
        .ifndef VBPAGE
VBPAGE   = $D6
        .endif
        .ifndef VBXE_INC
VBXE_INC = 1
        .assert VBPAGE = $D6 || VBPAGE = $D7, error, "vbxe.inc: VBPAGE is $D6 or $D7"
VB_VCTL  = VBPAGE * $100 + $40  ; write: VIDEO_CONTROL; read: CORE_VERSION
VB_XDL   = VBPAGE * $100 + $41  ; XDL_ADR0..2 (+1, +2); read: MINOR_REVISION
VB_CSEL  = VBPAGE * $100 + $44  ; palette: colour index
VB_PSEL  = VBPAGE * $100 + $45  ; palette: palette number
VB_CR    = VBPAGE * $100 + $46  ; palette: R, G, B (CB advances CSEL)
VB_CG    = VBPAGE * $100 + $47
VB_CB    = VBPAGE * $100 + $48
VB_BLADR = VBPAGE * $100 + $50  ; BL_ADR0..2: the blitter list
VB_BLIT  = VBPAGE * $100 + $53  ; write: BLITTER_START, read: BLITTER_BUSY
VB_MCTL  = VBPAGE * $100 + $5E  ; MEMAC_CONTROL (readable)
VB_MBANK = VBPAGE * $100 + $5F  ; MEMAC_BANK_SEL (readable)
; Blank ANTIC step 3: the palette's one owner (snd.s, bank $12). The main thread never writes PSEL / CSEL / CR / CG / CB: its
; writers store into these virtual registers instead (same order and byte count: sta f:PV_PSEL ...) and replace sta f:VB_CB by
; jsl PV_CB (the entry is queued; the VBI writes it right after hook0's commit, snd.s pqd). The VBI's own writers keep VB_*.
; panel.s poff (its dpblack / dpbay), which the main thread (hires.s hr_appr) and the VBI (hr_tube) both call, uses PV_*: the
; VBI calls it through PV_VPOFF (VBI mode: written at once). Never call PV_CB from the VBI outside that. panel.s pphp2 stays a
; VBI writer (VB_*); hr_appr asks for it through PV_RPPHP (the next VBI runs it, before the queue).
PV_CB    = $120030              ; jsl: the CB write (A = blue); queued (main thread) or at once (VBI mode)
PV_VPOFF = $120034              ; jsl: panel.s poff in VBI mode
PV_RPPHP = $120038              ; jsl: request panel.s pphp2 (run by the next VBI just before the queue)
PV_CSEL  = $12003C              ; the virtual CSEL, PSEL, CR, CG (the hardware's order)
PV_PSEL  = $12003D
PV_CR    = $12003E
PV_CG    = $12003F
PV_CBX   = $120040              ; (the slot after CG: an indexed CR / CG / CB store's third byte lands here; PV_CB keeps the blue there)
; XDLCHK, right after an XDL_ADR write (its last byte): in the debug build (make DEBUG=1) snd.s DBG_E notes it when it landed
; late (snd.s dbg_vbi's X counter); nothing in the normal build. Any register sizes / data bank; all registers and flags kept.
DBG_E    = $12000C
.macro XDLCHK
.ifdef DEBUG
        php
        sep #$20
        pha
        .byte $A9, 0            ; lda #0 (A8 at run time): an XDL_ADR write
        jsl DBG_E
        pla
        plp
.endif
.endmacro
; BSTART id: the blitter START of start site `id` (1..DG_NSITE - 1; the site table in analysis/art1/DIAG1-notes.md). Normal build:
; `sta f:VB_BLIT` itself. Diagnostic build (make DIAG=1, test only): `jsl` to that site's stub in bank $4B (hires.s DIAG, the same 4
; bytes), which reads BLITTER_BUSY right before the same write and counts a START written while the blitter was still busy (such
; a START is ignored by the VBXE: BLITTER_START, docs/vbxe-fx1.26-en.txt / the 1.27 manual; analysis/art1/PROBE4-notes.md B).
; Any register sizes, emulation or native, any DBR / D; all registers and flags kept (as the sta). SAFESTART: see below.
.ifdef DIAG
DG_BASE  = $4B6000              ; hires.s DIAG: the stubs, DG_SSZ bytes each, stub n at DG_BASE + n * DG_SSZ
DG_SSZ   = 16
DG_NSITE = 40                   ; stubs 0..39 (site ids 1..39; 0 unused)
DG_DATA  = $4B7000              ; hires.s DIAGD: the counters (zero in the cart image: reset at every power-on unpack only)
DG_NST   = DG_DATA + $00        ; byte: starts written through the stubs (the race check's sequence)
DG_TOT   = DG_DATA + $02        ; word: starts written on a busy blitter (all sites; saturating)
DG_RTOT  = DG_DATA + $04        ; word: races (another stub's START inside a stub's read -> write window; saturating)
DG_LSITE = DG_DATA + $06        ; byte: the site of the last lost start (0: none yet)
DG_LMIN  = DG_DATA + $07        ; byte: ... the flight time (DG_TM / DG_TS) then
DG_LSEC  = DG_DATA + $08
DG_LVC   = DG_DATA + $09        ; byte: ... VCOUNT then
DG_LCALL = DG_DATA + $0A        ; word: ... the caller word then (see DG_CA)
DG_RLAST = DG_DATA + $0C        ; byte: the site of the last race
DG_TF    = DG_DATA + $0D        ; bytes: the flight time since the launch (VBIs 0..49 / 59, seconds, minutes 0..99): snd.s dg_vbi
DG_TS    = DG_DATA + $0E
DG_TM    = DG_DATA + $0F
DG_CH    = DG_DATA + $10        ; word: hook0's chain at the last VBI (snd.s dg_vbi)
DG_CNT   = DG_DATA + $40        ; words [site]: lost starts per site (saturating)
DG_MASK  = DG_DATA + $C0        ; words [site] (low byte): bit 0 a lost start with SB_LOCK = 0, bit 1 with SB_LOCK != 0
DG_RC    = DG_DATA + $140       ; words [site]: races per site (this site's START was the interrupted one)
DG_CA    = DG_DATA + $1C0       ; words [site]: caller A: the return address found above the site's routine frame (DG_OFFT)
DG_NA    = DG_DATA + $240       ; words [site]: ... its lost starts
DG_CB    = DG_DATA + $2C0       ; words [site]: caller B (a second, different one)
DG_NB    = DG_DATA + $340       ; words [site]: ... its lost starts (a third caller: only in DG_CNT)
.ifdef SAFESTART
DG_WTOT  = DG_DATA + $12        ; word: (SAFESTART) starts that found the blitter busy and waited (all sites; saturating)
DG_TTOT  = DG_DATA + $14        ; word: (SAFESTART) waits that timed out (SS_POLLS polls; the START written anyway)
DG_WT    = DG_DATA + $3C0       ; words [site]: (SAFESTART) its waits
DG_TO    = DG_DATA + $410       ; words [site]: (SAFESTART) its timeouts
DG_FTOT  = DG_DATA + $16        ; word: (SAFE2) false idles: an idle read followed by a busy read inside the SS_K-read confirmation
DG_FI    = DG_DATA + $460       ; words [site]: (SAFE2) its false idles
DG_END   = DG_DATA + $4B0
.else
DG_END   = DG_DATA + $3C0
.endif
.endif
; SAFESTART (make SAFESTART=1, the default; analysis/art1/SAFESTART-notes.md): a START is written only once BLITTER_BUSY reads 0
; (a START on a busy blitter is ignored: the 1.27 manual, BLITTER_START; real HW PROBE4-notes B), polling at most SS_POLLS times
; (65536: >= ~45 ms on the real machine, one Atari-bus read a poll; the longest list the game starts is far shorter, see the
; notes), then written anyway. Normal build: BSTART = jsl SS_BASE (hires.s SAFE, bank $4B $6000: the same 4 bytes as the sta, so
; no unit's layout moves); DIAG build: the site's stub waits the same way and counts its waits / timeouts (DG_WT / DG_TO).
; SAFE2 (analysis/art1/SAFE2-notes.md): "idle" = SS_K consecutive reads of 0, at least SS_GAP CPU cycles apart (first to last read
; >= (SS_K - 1) * SS_GAP cycles = 45 = 3.2 us at 14.18 MHz, longer on the real machine by its bus stalls): the real FX 1.27 reads 0
; for a moment inside a running list (DIAGFPS-B2C cart 245d0d96, LOST with SB_LOCK held after an idle read); one BCB load is
; 21 PCLK = 1.5 us (1.27 manual, Blitter cycle usage), <= 3.0 us when the SR overlay takes every 2nd PCLK. A busy read inside the
; window restarts it. Every START confirms (also when the first read is idle). DIAG counts the false idles (DG_FTOT / DG_FI).
.ifdef SAFESTART
SS_POLLS = 65536
SS_K     = 4                    ; idle reads in a row
SS_GAP   = 15                   ; CPU cycles between them at least (ssent's fast path: bne 2 + 4 nop 8 + lda f: 5)
.ifndef DIAG
SS_BASE  = $4B6000              ; hires.s SAFE: ssent (any sizes, emulation or native, any DBR / D; A, X, Y, P, E kept)
.endif
.endif
; (SPEED1 AESKIP, analysis/speed/SPEED1-notes.md) panel.s aesk's copy of the A / E tapes' input rows (3 x PN_AEG = 168 bytes:
; player 0, missiles AND $C0, player 1): bank $4B $7F00, beyond every RS segment (RSEG / R2TAB < $6000, SAFE $6000-$605A, DIAG
; $6000.., DIAGD $7000-$74AF; hires.s asserts DG_END <= AE_CP); not in the cart image (no initial value needed: the first call
; finds sh = $FF and copies).
AE_CP    = $4B7F00
.macro BSTART id
        .assert .asize = 8, error, "BSTART: A8 (the START value is the low byte of A)"
.ifdef DIAG
        .assert (id) > 0 && (id) < DG_NSITE, error, "BSTART: site id"
        jsl DG_BASE + (id) * DG_SSZ
.elseif .defined(SAFESTART)
        jsl SS_BASE
.else
        sta f:VB_BLIT
.endif
.endmacro
        .endif
