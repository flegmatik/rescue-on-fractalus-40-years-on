; fuji.s - F1 of the FujiNet release: a proof-of-concept loader ATR (build/rffuji-poc.atr, mkfuji.py, `make fuji-poc`).
;
; Question it answers on the real FujiNet: does our polled SIO (sio.s's variant B, the timing the SUBCART accepted at 14 MHz) read the
; whole cart payload (build/car_pack.bin, ~580 KB) reliably, and how fast?  No game is started.
;
; ATR (mkfuji.py): double density; sectors 1-3 are 128 bytes (S1, booted by the OS), sectors 4.. are 256 bytes: S2 (this loader),
; then the payload, the last sector padded with zeros.
;
; S1 ($0700, OS boot, 6502 emulation mode, any CPU speed): the OS loads sectors 1-3 and JSRs $0706; S1 reads S2 with the OS's SIOV
;    (device $31, 'R', 256 bytes a sector) to $2000 and jumps there.  On a read error: red border, halt.
; S2 ($2000): NMIs off, I set, native mode; measures the frame length (VCOUNT) and the CPU speed, sets the Antonia turbo (CONF1 bit 7,
;    only ever set: the CPU speed is never lowered; never on a Rapidus: hw.inc RAPIDCHK), then reads every payload sector with the
;    polled SIO ported from sio.s (device $31, 'R', 256-byte data frames, 19200 baud), keeps a CRC-32 of the stream and stores the payload in high RAM at $010000; afterwards it
;    re-reads that RAM copy for a second CRC-32 and shows: bytes, time, speed, retries by error type, the CRCs, CHECKSUM OK / BAD.
;
; F2 (HSIO): S1 also asks the drive's HSIO index (`$3F`, through the OS) and times the OS's S2 read (RTCLOK); S2 runs its SIO at
;    that divisor (19200 = divisor 40 when $3F fails), and after a silent / garbled answer switches between it and 40 (swspd); the
;    FujiNet itself toggles its speed after 2 bad command frames (docs/kb/13-fujinet.md "HSIO").
;
; F3 (the loader, build/rffuji.atr, `make fuji`): the payload is the cart ROM's banks 1..71 (mkcar.py --fuji: build/fuji_pay.bin),
;    loaded to PAYBANK:0000 (8 cart banks a 64K bank).  On CHECKSUM OK the result screen stays ~2 s, the screen goes black, the unpacker
;    (segment UNP: car_boot.s's routine reading RAM instead of the cart window, with car_table.inc) is copied to UNPBANK:$8000 and run
;    there; it unpacks every unit to the cart boot's destinations and starts the launcher at $2E00 in emulation mode, as car_boot.s
;    z_finish does.  On a failure the red result screen stays.
;
; F4 (the title screen): two prebuilt screens, each with its own display list: the title (TSCR / TDL, black, the default; ANTIC modes
;    7 / 6 in the ROM font after analysis/cockpit-redesign/mock14.py `loading()`, four flat colours: no DLI, NMIs are off) and the SIO
;    test / diagnostic screen (SCR / DLIST), whose fields are always written, shown or not.  The title has a load bar (BARCOLS
;    mode-6 cells x 8 steps = sectors read / payload sectors, redrawn between sectors when the step changes) drawn with glyphs
;    redefined in a RAM copy of the ROM font's 64 characters (TFONT); CHBASE goes with the display list.  ESC flips between them (keychk: polled
;    only between sectors and in the OK hold, never inside an SIO transaction; a new press = SKSTAT bit 2 low with KBCODE ESC after a
;    check without it, so a held key flips once).  The switch (setscr) loads DLISTL / DLISTH and the background colours in the
;    vertical blank.  A failure shows the diagnostic screen and stays; on CHECKSUM OK the shown screen stays for the hold.
;
; Time = VCOUNT ticks (2 scan lines).  NMIs are disabled for the whole load, so nothing interrupts the polling: every wait loop reads
; VCOUNT continuously (tick) and adds the difference to a 32-bit counter (modulo the measured frame length); the work between reads
; (CRC / copy of one sector, a number on the screen) stays far below one frame, so no wrap can be missed.  RTCLOK would need the VBI.
        .p816
        .smart -

; ----------------------------------------------------------------- hardware / OS (docs/kb)
DMACTL   = $D400
CHACTL   = $D401
DLISTL   = $D402
DLISTH   = $D403
CHBASE   = $D409
VCOUNT   = $D40B
NMIEN    = $D40E
COLPF0   = $D016
COLPF1   = $D017
COLPF2   = $D018
COLPF3   = $D019
COLBK    = $D01A
PALREG   = $D014                ; read: bits 1-3 = 0 PAL, 7 ($0E) NTSC (Mapping the Atari, 53268)
SKCTLW   = $D20F
SKSTAT   = $D20F                ; read: latches active low: bit 7 frame error, 6 serial over-run, 5 key over-run (SKREST resets
                                ; 5-7), bit 4 = the serial-in line read directly, bit 1 0 = shift register busy (Mapping the Atari)
SKREST   = $D20A
SEROUT   = $D20D
SERIN    = $D20D
IRQEN    = $D20E
IRQST    = $D20E
STIMER   = $D209
KBCODE   = $D209                ; read: the last key's code (bits 0-5; bit 6 SHIFT, bit 7 CONTROL); ESC = $1C (docs/kb/07)
AUDF2    = $D202
AUDC2    = $D203
AUDF3    = $D204
AUDC3    = $D205
AUDF4    = $D206
AUDC4    = $D207
AUDCTLW  = $D208
PBCTL    = $D303
CONF1    = $FFF001              ; Antonia 2: bit 7 TURBO (docs/kb/11-antonia2.md)
SIOV     = $E459
DDEVIC   = $0300
DUNIT    = $0301
DCOMND   = $0302
DSTATS   = $0303
DBUFLO   = $0304
DBUFHI   = $0305
DTIMLO   = $0306
DBYTLO   = $0308
DBYTHI   = $0309
DAUX1    = $030A
DAUX2    = $030B
COLOR2   = $02C6
COLOR4   = $02C8

        .include "hw.inc"               ; HWC_*: the CPU stop screen's colours
        .include "cpuchk.inc"           ; step 3: CPUCHK / CPUSTOP

; ----------------------------------------------------------------- memory
DLIST    = $1000                ; ANTIC display list
SCR      = $1040                ; 24 x 40 mode-2 screen ($1040-$13FF): the SIO test / diagnostic screen
TSCR     = $1400                ; F4: the title screen, 6 x 20 bytes (one mode-7 + five mode-6 lines, $1400-$1477)
TDL      = $14A0                ; F4: its display list
TFONT    = $1C00                ; F4: the title screen's 64-character font (512 bytes, $1C00-$1DFF, 512-aligned for CHBASE): the
                                ; ROM font's first 64 glyphs + the load bar's (BARG0..)
        .assert (TFONT & $01FF) = 0 && TFONT >= T3 + $100 && TFONT + $200 <= $2000, error, "TFONT: 512-aligned, free RAM"
BARG0    = 3                    ; F4: the bar's glyphs: BARG0 + n = n of 8 columns filled (0 = the track only, 8 = full); codes
                                ; 3..11 = '#' .. '+', which no title text uses
BARCOLS  = 18                   ; F4: the bar's cells (mode 6), 8 steps each
SBUF     = $1600                ; one sector
T0       = $1800                ; CRC-32 table, byte 0..3 of each entry
T1       = $1900
T2       = $1A00
T3       = $1B00
PORTB    = $D301                ; XL/XE: bit 0 OS ROM on, bit 1 BASIC off, bits 2-5 bank select, bit 7 self-test off (docs/kb/03)
; F3: PAYBANK = where the payload goes: above every destination of mkcar.py FILES (the highest is bank $45, dkgrow.bin; mkfuji.py
; asserts it from car_table.inc), up to 12 banks ($50-$5B: 575 KB in F3, 609 KB with the boot intro, bank $2D); UNPBANK = the
; unpacker's bank right above.  Both far below the Antonia 2's 15 MB linear minimum (docs/kb/11) and the 255 high banks of the
; Altirra profile.  mkfuji.py reads both bytes from the info block ($2015 / $2016).
PAYBANK  = $50
UNPBANK  = $5C
UNPRUN   = $8000                ; the unpacker's address in UNPBANK (fuji.cfg UNPR)
LAUNCH   = $2E00                ; launch_side.s
HOF_DIV  = $290027              ; sio.inc (item 9 step 3): the HSIO divisor, $80 + d (0 = none)
HOF_CDIV = $290028              ; sio.inc: the divisor the drive last answered at, $80 + d
HOLD     = 15600                ; ~2 s of ticks (PAL 156 x 50, NTSC 131 x 60 = 7,800 / 7,860 a second): the OK screen stays
DEST     = PAYBANK << 16        ; the payload's copy in high RAM (banks PAYBANK..)

; direct page (D = 0; the OS is not used after S1)
ptr      = $80                  ; 3: the CRC's source
dptr     = $83                  ; 3: the copy's destination
c0       = $86                  ; CRC-32 (c0 = low byte)
c1       = $87
c2       = $88
c3       = $89
sv       = $8A                  ; speed: last VCOUNT

CSSEED   = 0
ACKTMO   = 1000                 ; ticks (as sio.s)
CMPTMO   = 15000
BYTETMO  = 2000
MAXTRY   = 10                   ; attempts a sector before the load gives up
FGAP     = 400                  ; F1b: ticks (~51 ms PAL) of receive-mode listening between sio_begin and the first command
.ifndef FJFAULT
FJFAULT  = 0                    ; F1b test: > 0 = the first FJFAULT command frames go out with a wrong checksum (make FJFAULT=n)
.endif
; FJDIV (make FJDIV=n, test builds only): when defined, the HSIO divisor is forced to it instead of the $3F answer
SPDTICKS = 1600                 ; speed measurement window (~0.2 s)
SPDCYC   = 5058                 ; cycles of one speed-loop iteration (see speed)

.macro SETTMO n
        lda #<(n)
        sta tmo
        lda #>(n)
        sta tmo+1
.endmacro
; screen offset of row r, column c
.define SP(r, c) (SCR + (r) * 40 + (c))

; ================================================================== S1: sectors 1-3, the OS boot
        .segment "S1"
        .a8
        .i8
s1:     .byte $00, 3                    ; flags, boot sectors
        .word s1                        ; load address
        .word s1rts                     ; init address (never used: the continuation does not return)
        jmp s1go                        ; +6: boot continuation (the OS JSRs here)
s2cnt:  .byte 0                         ; +9: S2's sector count (mkfuji.py)
        .byte "RFPOC1"                  ; +10: marker for mkfuji.py
s1go:   lda s2cnt                       ; F2: S2's sector count for the screen (s2cnt counts down)
        sta s1n
        ldx #0                          ; F2: RTCLOK before the first S2 read
        jsr s1rt
        lda #4                          ; S2 = sectors 4 .. 3 + s2cnt, to $2000.. (the OS's SIO, 256 bytes a sector)
        sta s1sec
        lda #$20
        sta s1buf
@sec:   lda #4
        sta s1try
@try:   lda #$31
        sta DDEVIC
        lda #1
        sta DUNIT
        lda #$52
        sta DCOMND
        lda #$40
        sta DSTATS
        lda #0
        sta DBUFLO
        lda s1buf
        sta DBUFHI
        lda #$1F                        ; seconds (the FujiNet guide's value)
        sta DTIMLO
        lda #0
        sta DBYTLO
        lda #1
        sta DBYTHI
        lda s1sec
        sta DAUX1
        lda #0
        sta DAUX2
        jsr SIOV
        lda DSTATS
        cmp #1
        beq @ok
        dec s1try
        bne @try
        lda #$44                        ; red: S2 could not be read
        sta COLOR4
        sta COLOR2
@hang:  jmp @hang
@ok:    inc s1buf
        inc s1sec
        dec s2cnt
        bne @sec
        ldx #2                          ; F2: RTCLOK after the last S2 read
        jsr s1rt
        lda s1t+2                       ; s1t = after - before (jiffies)
        sec
        sbc s1t
        sta s1t
        lda s1t+3
        sbc s1t+1
        sta s1t+1
        ; F2: ask the drive for its HSIO index ($3F, 1 byte) while the OS's SIO still runs (at whatever speed the OS uses);
        ; S2 starts its own SIO at that divisor.  No retry loop and no failure path: S2 falls back to 40 on any error.
        lda #$31
        sta DDEVIC
        lda #1
        sta DUNIT
        sta DBYTLO                      ; 1 byte
        lda #$3F
        sta DCOMND
        lda #$40
        sta DSTATS
        lda #<s1hix
        sta DBUFLO
        lda #>s1hix
        sta DBUFHI
        lda #3                          ; seconds
        sta DTIMLO
        lda #0
        sta DBYTHI
        sta DAUX1
        sta DAUX2
        jsr SIOV
        lda DSTATS
        sta s1hst
        jmp s2
; RTCLOK's low 16 bits ($13 high, $14 low: $14 counts the frames, Mapping the Atari) to s1t+X, read again until $14 is stable
s1rt:   lda $14
        ldy $13
        cmp $14
        bne s1rt
        sta s1t,x
        tya
        sta s1t+1,x
s1rts:  rts
s1sec:  .byte 0
s1buf:  .byte 0
s1try:  .byte 0
s1n:    .byte 0                         ; F2: S2's sector count
s1t:    .word 0, 0                      ; F2: RTCLOK low 16 bits before / after the S2 read; then s1t = the difference
s1hst:  .byte 0                         ; F2: DSTATS of the $3F command (1 = OK)
s1hix:  .byte 0                         ; F2: the byte $3F returned (the HSIO index = the POKEY divisor)

; ================================================================== variables ($0600; the first bytes = the result block for test scripts)
        .segment "VARS"
rmagic: .res 2                          ; $0600 'F' 'J'
rstat:  .res 1                          ; $0602 0 loading, 1 OK, 2 checksum bad, 3 gave up
fl:     .res 1                          ; $0603 frame length in VCOUNT ticks (156 PAL, 131 NTSC)
now:    .res 4                          ; $0604 the load's time, VCOUNT ticks
csec:   .res 4                          ; $0608 the time in 1/100 s
crcs:   .res 4                          ; $060C CRC-32 of the stream
crcr:   .res 4                          ; $0610 CRC-32 of the RAM copy
ecnt:   .res 12                         ; $0614 failed attempts: no ACK, NAK, no COMPLETE, ERROR, data timeout, checksum
firste: .res 2                          ; $0620 first sector with an error ($FFFF none)
abort:  .res 2                          ; $0622 sector given up on ($FFFF none)
kbs:    .res 4                          ; $0624 KB/s x 100
bps:    .res 4                          ; $0628 bytes/s
spd0:   .res 2                          ; $062C CPU at S2's start, MHz x 10
spd1:   .res 2                          ; $062E after the turbo write
conf0:  .res 1                          ; $0630 CONF1 as found
conf1v: .res 1                          ; $0631 CONF1 read back after setting TURBO
palr:   .res 1                          ; $0632 PAL register bits 1-3
done:   .res 2                          ; $0633 payload sectors read
gapt:   .res 2                          ; $0635 F1b: the gap before the first command, ticks (FGAP)
gaplow: .res 2                          ; $0637 gap: SKSTAT samples with the serial-in line low (bit 4 = 0), saturating
gapnb:  .res 1                          ; $0639 gap: bytes received (saturating at 255)
gapb1:  .res 1                          ; $063A gap: the first byte received
gapsk:  .res 1                          ; $063B gap: all SKSTAT samples ANDed ($FF at the start)
nlog:   .res 1                          ; $063C failure log entries (0..8)
flog:   .res 64                         ; $063D failure log, 8 x 8 bytes: sector (2), error 1..6 (1), the byte received instead
                                        ;       of the expected one (1, errors 2 / 4, else 0), wsk (1), wlow (2), the divisor (1)
hsst:   .res 1                          ; $067D F2: DSTATS of S1's $3F command (1 = OK)
hsidx:  .res 1                          ; $067E F2: the byte $3F returned (the drive's HSIO index)
s1jif:  .res 2                          ; $067F F2: the OS's S2 read, jiffies (RTCLOK)
hsdiv:  .res 1                          ; $0681 F2: the HSIO divisor used (hsidx if valid, else 40; FJDIV forces it)
curdiv: .res 1                          ; $0682 F2: the divisor in use (at the end: the last one)
nsw:    .res 2                          ; $0683 F2: speed switches (fallbacks)
baud:   .res 4                          ; $0685 F2: hsdiv's baud rate (clock / (2 x (hsdiv + 7)))
        .assert gapt = $0635, error, "fujirun.py expects gapt at $0635"
        .assert flog = $063D, error, "fujirun.py expects flog at $063D"
        .assert hsst = $067D, error, "fujirun.py expects hsst at $067D"
VARS0 = rmagic
; work
wsk:    .res 1                          ; this transaction (from the command frame on): SKSTAT samples in wait, ANDed
wlow:   .res 2                          ; ... and the samples with the serial-in line low (saturating)
nrd:    .res 4                          ; bytes actually read (plen when every sector came in, else done x 256)
lgi:    .res 1                          ; showres: log entry index
lgb:    .res 2                          ; showres: the entry's screen address
.if FJFAULT > 0
fjf:    .res 2                          ; command frames sent with a corrupted checksum so far
.endif
tmo:    .res 2
vc:     .res 1
txn:    .res 1
txtail: .res 1
rxcnt:  .res 1
rxn:    .res 1
cs:     .res 1
wm:     .res 1
expb:   .res 1
ebase:  .res 1
lastb:  .res 1
lasterr: .res 1
tn:     .res 1
cf:     .res 4
dst:    .res 2
cursec: .res 2
ncnt:   .res 1
vmax:   .res 1
vprev:  .res 1
wraps:  .res 1
el:     .res 2
iters:  .res 2
m32:    .res 4                          ; mul: m32 x k16 -> p48
k16:    .res 2
p48:    .res 6
num:    .res 4                          ; div: num / den -> num, remainder rem
den:    .res 4
rem:    .res 4
dpt:    .res 1                          ; pdec: decimals
wid:    .res 1                          ; pdec: field width
dcnt:   .res 1
scrn:   .res 1                          ; F4: the screen shown: 0 the title, 1 the diagnostic screen
kdown:  .res 1                          ; F4: 1 = ESC was down at the last keychk
dcol:   .res 1                          ; F4: the diagnostic screen's background (blue while loading, then green / red)
ndot:   .res 1                          ; F4: the title's LOADING dots (0..3)
tcol:   .res 1                          ; F4: scrinit: the colour bits ($00 / $40 / $80 / $C0) of a title line
bstep:  .res 1                          ; F4: the load bar's step on the screen (0..BARCOLS x 8)
brem:   .res 1                          ; F4: barset: the steps left for the next cells
bn:     .res 1                          ; F4: barset: this cell's filled columns
VARSEND:
        .assert VARSEND <= $0700, error, "VARS must stay below $0700 (S1)"

; ================================================================== S2
        .segment "S2"
        .a8
        .i8
s2:     jmp start                       ; $2000 (emulation mode)
        .byte "RFPOC1"                  ; $2003: marker; mkfuji.py fills the four fields after it
plen:   .dword 0                        ; $2009 payload length
pcrc:   .dword 0                        ; $200D its CRC-32 (zlib)
psec:   .word 0                         ; $2011 first payload sector
pcnt:   .word 0                         ; $2013 payload sectors
        .byte PAYBANK                   ; $2015 F3: for mkfuji.py's asserts
        .byte UNPBANK                   ; $2016
        .assert plen = $2009, error, "mkfuji.py expects the info block at $2009"
        .assert UNPBANK > PAYBANK && UNPBANK < $FF, error, "UNPBANK: above the payload, below the Antonia register bank $FF"
        .assert UNPRUN = __UNPR_START__, error, "UNPRUN must be fuji.cfg's UNPR start"

start:  sei
        cld
        lda #0
        sta NMIEN                       ; no VBI / DLI from here on: nothing interrupts the polled SIO
        sta DMACTL                      ; screen off while the speed is measured
        CPUCHK                          ; step 3: a 6502 / 65C02 stops here (cpuchk.inc, `cpustop` at the end of S2); a 65C816 goes on
        .a8
        .i8
        clc
        xce                             ; native
        rep #$30
        .a16
        .i16
        lda #0
        tcd
        ldx #$01FF
        txs
        sep #$20
        .a8
        phk
        plb                             ; DBR = 0
        ldx #0
@z:     stz VARS0,x
        inx
        cpx #VARSEND - VARS0
        bne @z
        lda #'F'
        sta rmagic
        lda #'J'
        sta rmagic+1
        rep #$20
        .a16
        lda #$FFFF
        sta firste
        sta abort
        sep #$20
        .a8
        lda PALREG
        and #$0E
        sta palr

        ; the frame length: the largest VCOUNT over two frames + 1
        lda VCOUNT
        sta vprev
        lda #3
        sta wraps
@fm:    lda VCOUNT
        cmp vprev
        beq @fm
        bcs @fn
        dec wraps                       ; wrapped
        beq @fd
@fn:    sta vprev
        cmp vmax
        bcc @fm
        sta vmax
        bra @fm
@fd:    lda vmax
        inc a
        sta fl

        ; F2: S1's results; the start divisor = the drive's HSIO index when $3F answered OK with a usable one (<= 40), else 40
        lda s1hst
        sta hsst
        lda s1hix
        sta hsidx
        rep #$20
        .a16
        lda s1t
        sta s1jif
        sep #$20
        .a8
.ifdef FJDIV
        lda #FJDIV                      ; test build: forced
.else
        lda hsst
        dec a                           ; 1 = OK
        bne @d40
        lda hsidx
        cmp #41
        bcc @dv
@d40:   lda #40
.endif
@dv:    sta hsdiv
        sta curdiv
        ; baud = clock / (2 x (hsdiv + 7)), truncated; clock 1773447 Hz PAL, 1789773 NTSC (docs/kb/03)
        rep #$20
        .a16
        and #$00FF
        clc
        adc #7
        asl a
        sta den
        stz den+2
        lda fl
        and #$00FF
        cmp #145                        ; PAL: 156 ticks a frame, NTSC 131
        bcc @bn
        lda #.loword(1773447)
        sta num
        lda #.hiword(1773447)
        bra @bd
@bn:    lda #.loword(1789773)
        sta num
        lda #.hiword(1789773)
@bd:    sta num+2
        jsr udiv
        lda num
        sta baud
        lda num+2
        sta baud+2
        sep #$20
        .a8

        jsr speed                       ; the speed the machine booted with
        rep #$20
        .a16
        lda p48
        sta spd0
        sep #$20
        .a8
        RAPIDCHK @anton                 ; a Rapidus (hw.inc: its core ID, reads only): CONF1 never touched (bank $FF is the
        bra @spd1                       ; Rapidus's own register space there); conf0 / conf1v stay 0
@anton: lda f:CONF1                     ; Antonia 2: TURBO on (only set, never cleared: the CPU speed is never lowered)
        sta conf0
        ora #$80
        sta f:CONF1
        lda f:CONF1
        sta conf1v
@spd1:  jsr speed
        rep #$20
        .a16
        lda p48
        sta spd1
        sep #$20
        .a8

        jsr crcgen
        jsr scrinit
        jsr sio_begin

        ; ---- F1b: the gap before the first command: receive mode, FGAP ticks of listening to the serial-in line / POKEY
        jsr rxon
        lda #$FF
        sta gapsk
        rep #$20
        .a16
        lda #FGAP
        sta gapt
        sta tmo
        sep #$20
        .a8
@gl:    lda SKSTAT
        bit #$10                        ; the serial-in line, read directly
        bne @gh
        rep #$20
        .a16
        inc gaplow
        bne :+
        dec gaplow                      ; saturating at $FFFF
:       sep #$20
        .a8
@gh:    and gapsk
        sta gapsk
        lda IRQST
        and #$20                        ; serial input data ready (active low)
        bne @gn
        lda SERIN
        xba
        lda gapnb
        bne :+
        xba
        sta gapb1                       ; the first byte
:       lda gapnb
        inc a
        beq :+                          ; saturating at 255
        sta gapnb
:       jsr rxre
@gn:    jsr tick
        bcc @gl
        jsr showgap

        ; ---- the load
        lda #$FF
        sta c0
        sta c1
        sta c2
        sta c3
        stz dptr
        stz dptr+1
        lda #^DEST
        sta dptr+2
        rep #$20                        ; the clock starts (from 0: the gap / the screen set-up are not in the load time)
        .a16
        stz now
        stz now+2
        sep #$20
        .a8
        lda VCOUNT
        sta vc
ld_next:
        rep #$20
        .a16
        lda done
        cmp pcnt
        sep #$20
        .a8
        bcc :+
        jmp ld_end
:       rep #$20
        .a16
        lda done
        clc
        adc psec
        tax
        sep #$20
        .a8
        jsr rdsec
        beq @ok
        stx abort                       ; given up (rdsec keeps X = the sector)
        jmp ld_end
@ok:    stz ncnt                        ; bytes of this sector in the payload (0 = 256)
        rep #$20
        .a16
        lda done
        inc a
        cmp pcnt
        sep #$20
        .a8
        bne @full
        lda plen
        sta ncnt
@full:  ldx #SBUF                       ; CRC over the received bytes
        stx ptr
        stz ptr+2
        jsr crcupd
        sep #$10                        ; the sector to high RAM
        .i8
        ldy #0
@cp:    lda SBUF,y
        sta [dptr],y
        iny
        bne @cp
        rep #$10
        .i16
        inc dptr+1
        bne :+
        inc dptr+2
:       rep #$20
        .a16
        inc done
        sep #$20
        .a8
        jsr tick
        rep #$20
        .a16
        lda done
        jsr setnum16
        sep #$20
        .a8
        lda #5
        sta wid
        stz dpt
        ldy #SP(8, 13)
        jsr pdec
        ; F4: the title's LOADING dots (0..3, one more every 8 sectors) and ESC, between two sectors (the drive waits for our command)
        lda done
        lsr a
        lsr a
        lsr a
        and #3
        sta ndot
        sep #$10
        .i8
        ldx #0
@dt:    lda #0                          ; space
        cpx ndot
        bcs :+
        lda #$CE                        ; '.' in COLPF3
:       sta TDOTS,x
        inx
        cpx #3
        bne @dt
        rep #$10
        .i16
        jsr barupd
        jsr keychk
        jmp ld_next

ld_end: jsr sio_end
        ldx #0                          ; the stream's CRC
@c1:    lda c0,x
        eor #$FF
        sta crcs,x
        inx
        cpx #4
        bne @c1

        ; ---- results
        ; time: csec = ticks x K >> 20, K = 2 lines in 1/100 s x 2^20: PAL 128.563 us -> 13481, NTSC 127.391 us -> 13358
        ;       (114 cycles a line at 1.773447 / 1.7897725 MHz, docs/kb/03)
        rep #$20
        .a16
        lda now
        sta m32
        lda now+2
        sta m32+2
        lda fl
        and #$00FF
        cmp #145                        ; PAL: 156 ticks a frame, NTSC 131
        lda #13358
        bcc :+
        lda #13481
:       sta k16
        jsr mul
        ldx #4                          ; p48 >> 20 = (p48 + 2) >> 4
@sh:    lsr p48+4
        ror p48+2
        dex
        bne @sh
        lda p48+2
        sta csec
        lda p48+4
        sta csec+2
        lda plen                        ; bytes read: the payload length when every sector came in, else done x 256
        sta nrd
        lda plen+2
        sta nrd+2
        lda done
        cmp pcnt
        beq @nall
        xba
        and #$FF00
        sta nrd
        lda done
        xba
        and #$00FF
        sta nrd+2
@nall:  ; bytes/s = nrd x 100 / csec; KB/s x 100 = (nrd x 625 >> 6) / csec (KB = 1024 bytes)
        lda csec
        ora csec+2
        beq @nos
        lda nrd
        sta m32
        lda nrd+2
        sta m32+2
        lda #100
        sta k16
        jsr mul
        jsr p2num
        jsr divcs
        lda num
        sta bps
        lda num+2
        sta bps+2
        lda nrd
        sta m32
        lda nrd+2
        sta m32+2
        lda #625
        sta k16
        jsr mul
        ldx #6
@s6:    lsr p48+2
        ror p48
        dex
        bne @s6
        jsr p2num
        jsr divcs
        lda num
        sta kbs
        lda num+2
        sta kbs+2
@nos:   sep #$20
        .a8

        ; the RAM copy's CRC (after the clock: not part of the load time)
        lda #$FF
        sta c0
        sta c1
        sta c2
        sta c3
        ldx #0
        stx ptr
        lda #^DEST
        sta ptr+2
        rep #$20
        .a16
        lda done
        sta iters                       ; sectors to check (all of them unless the load gave up)
        sep #$20
        .a8
@rs:    rep #$20
        .a16
        lda iters
        sep #$20
        .a8
        beq @rd
        stz ncnt
        rep #$20
        .a16
        dec iters
        bne @rf
        lda done                        ; the last one: its payload bytes only when it is the payload's last
        cmp pcnt
        bne @rf
        sep #$20
        .a8
        lda plen
        sta ncnt
@rf:    sep #$20
        .a8
        jsr crcupd
        inc ptr+1
        bne @rs
        inc ptr+2
        bra @rs
@rd:    ldx #0
@c2:    lda c0,x
        eor #$FF
        sta crcr,x
        inx
        cpx #4
        bne @c2

        ; verdict: all sectors read, both CRCs = the image's
        lda #3
        sta rstat
        rep #$20
        .a16
        lda abort
        cmp #$FFFF
        bne @vd
        dec rstat
        lda crcs
        cmp pcrc
        bne @vd
        lda crcs+2
        cmp pcrc+2
        bne @vd
        lda crcr
        cmp pcrc
        bne @vd
        lda crcr+2
        cmp pcrc+2
        bne @vd
        dec rstat
@vd:    sep #$20
        .a8
        jsr showres
        SETTMO 500                      ; ~64 ms: the results are on the screen for a few whole frames before `fin`
        jsr dlyt
fin:    nop                             ; the results are final (test scripts break here)
        lda rstat
        cmp #1
        bne fin                         ; a failure: the red result screen stays

        ; ---- F3: CHECKSUM OK: hold the screen ~2 s (F4: the full bar; ESC still flips the screens), black, then the unpacker in UNPBANK
        lda #BARCOLS * 8
        jsr barset
        SETTMO HOLD
@hold:  jsr keychk
        jsr tick
        bcc @hold
        lda #0
        sta NMIEN                       ; (off since start)
        sta DMACTL
        sta COLBK
        ; the memory map the launcher gets from the cart boot: OS ROM on, BASIC off (a disk boot may have it on at $A000), self-test
        ; off (its ROM would sit over the launcher's $5000-$57FF), the main 16K bank at $4000; PBCTL is $3C (ORB) since sio_end
        lda #$FF
        sta PORTB
        rep #$30                        ; the unpacker (code + table) to UNPBANK:UNPRUN; nothing writes that bank during the unpack
        .a16
        .i16
        ldx #__UNP_LOAD__
        ldy #UNPRUN
        lda #__UNP_SIZE__ - 1
        .byte $54, UNPBANK, $00         ; mvn: destination UNPBANK, source bank 0
        sep #$20
        .a8
        phk
        plb
        ; item 9 step 3, the HSIO hand-over: the divisors go with the unpacker (its own data in UNPBANK, written right after the MVN:
        ; the payload is read, the FujiNet sits at curdiv now).  sio.bin's unit would overwrite HOF_DIV / HOF_CDIV, so u_finish stores
        ; them only after the last unit.  $80 + d (sio.inc: 0 = none).
        lda hsdiv
        ora #$80
        sta f:UNPBANK * $10000 + u_hdiv
        lda curdiv
        ora #$80
        sta f:UNPBANK * $10000 + u_cdiv
        jml UNPBANK * $10000 + unp

; ================================================================== CPU speed
; MHz x 10 in p48 (16 bits).  Screen DMA is off (DMACTL 0), interrupts are off; the RAM refresh still takes its cycles (at the stock
; clock the result is ~8% below the clock).  An iteration: ldx # 3 + 1000 x (dex 2 + bne 3) - 1 + iny 2 + lda abs 4 + cmp dp 3 +
; beq 2 + the update below 45 = 5058 cycles (every iteration sees a new VCOUNT at any speed above ~0.7 MHz; the I/O read may be
; stretched on a turbo board: "~").  MHz x 10 = iters x 5058 x 100 / (ticks x 2 lines x 10 us/100): 1286 PAL, 1274 NTSC.
        .a8
        .i16
speed:  rep #$20
        .a16
        stz el
        sep #$20
        .a8
        ldy #0
        lda VCOUNT
@w:     cmp VCOUNT
        beq @w
        lda VCOUNT
        sta sv
@o:     ldx #1000
@i:     dex
        bne @i
        iny
        lda VCOUNT
        cmp sv
        beq @o
        pha
        sec
        sbc sv
        bcs @p
        clc
        adc fl
@p:     rep #$20
        .a16
        and #$00FF
        clc
        adc el
        sta el
        cmp #SPDTICKS
        sep #$20
        .a8
        pla
        sta sv
        bcc @o
        rep #$20
        .a16
        sty m32
        stz m32+2
        lda #SPDCYC
        sta k16
        jsr mul
        lda p48
        sta m32
        lda p48+2
        sta m32+2
        lda #100
        sta k16
        jsr mul
        jsr p2num
        lda el
        sta m32
        stz m32+2
        lda fl
        and #$00FF
        cmp #145
        lda #1274
        bcc :+
        lda #1286
:       sta k16
        jsr mul
        lda p48
        sta den
        lda p48+2
        sta den+2
        jsr udiv
        lda num
        sta p48
        sep #$20
        .a8
        rts

; ================================================================== arithmetic (A16)
; p48 = m32 x k16 (k16 is consumed)
        .a16
        .i16
mul:    stz p48
        stz p48+2
        stz p48+4
        ldx #16
@l:     asl p48
        rol p48+2
        rol p48+4
        asl k16
        bcc @n
        clc
        lda p48
        adc m32
        sta p48
        lda p48+2
        adc m32+2
        sta p48+2
        lda p48+4
        adc #0
        sta p48+4
@n:     dex
        bne @l
        rts

p2num:  lda p48
        sta num
        lda p48+2
        sta num+2
        rts

; num = num / csec
divcs:  lda csec
        sta den
        lda csec+2
        sta den+2
; num = num / den, rem = the remainder (shift-subtract)
udiv:   stz rem
        stz rem+2
        ldx #32
@l:     asl num
        rol num+2
        rol rem
        rol rem+2
        lda rem
        sec
        sbc den
        tay
        lda rem+2
        sbc den+2
        bcc @s
        sta rem+2
        sty rem
        inc num
@s:     dex
        bne @l
        rts

; A = a 16-bit value -> num
setnum16:
        sta num
        stz num+2
        rts

; ================================================================== CRC-32 (zlib: reflected, polynomial $EDB88320)
        .a8
        .i16
crcgen: ldx #0
@e:     rep #$20
        .a16
        txa
        sta m32                         ; the entry, low word
        stz m32+2
        ldy #8
@b:     lsr m32+2
        ror m32
        bcc @n
        lda m32+2
        eor #$EDB8
        sta m32+2
        lda m32
        eor #$8320
        sta m32
@n:     dey
        bne @b
        sep #$20
        .a8
        lda m32
        sta T0,x
        lda m32+1
        sta T1,x
        lda m32+2
        sta T2,x
        lda m32+3
        sta T3,x
        inx
        cpx #256
        bne @e
        rts

; ncnt bytes (0 = 256) from [ptr] into c0..c3
crcupd: sep #$10
        .i8
        ldy #0
@l:     lda [ptr],y
        eor c0
        tax
        lda c1
        eor T0,x
        sta c0
        lda c2
        eor T1,x
        sta c1
        lda c3
        eor T2,x
        sta c2
        lda T3,x
        sta c3
        iny
        cpy ncnt
        bne @l
        rep #$10
        .i16
        rts

; ================================================================== screen
        .a8
        .i16
scrinit:
        ldx #0
@d:     lda dltab,x
        sta DLIST,x
        inx
        cpx #dltab_end - dltab
        bne @d
        ldx #0                          ; blank screen (internal code 0 = space)
@c:     stz SCR,x
        inx
        cpx #960
        bne @c
        ldx #txts                       ; the static texts
        jsr prtab
        ; F4: the title screen and its display list
        ldx #0
@td:    lda tdltab,x
        sta TDL,x
        inx
        cpx #tdltab_end - tdltab
        bne @td
        ldx #0
@tc:    stz TSCR,x
        inx
        cpx #6 * 20
        bne @tc
        ldx #0                          ; the font: the ROM's first 64 glyphs (OS ROM on: S1 ran through SIOV)
@tf:    lda $E000,x
        sta TFONT,x
        inx
        cpx #$200
        bne @tf
        ldx #0                          ; the bar's glyphs, n = 0..8 (Y): rows 1-2 / 5-6 the left n columns (filled), rows 3-4 the full
        txy                             ; width (filled + the track on the right: one colour a cell, so a partial cell's track
@tg:    lda bmask,y                     ; shows in the fill colour), rows 0 / 7 empty
        sta TFONT + BARG0 * 8 + 1,x
        sta TFONT + BARG0 * 8 + 2,x
        sta TFONT + BARG0 * 8 + 5,x
        sta TFONT + BARG0 * 8 + 6,x
        lda #$FF
        sta TFONT + BARG0 * 8 + 3,x
        sta TFONT + BARG0 * 8 + 4,x
        stz TFONT + BARG0 * 8 + 0,x
        stz TFONT + BARG0 * 8 + 7,x
        rep #$20
        .a16
        txa
        clc
        adc #8
        tax
        sep #$20
        .a8
        iny
        cpy #9
        bne @tg
        lda #$FF                        ; the empty bar (the track)
        sta bstep
        lda #0
        jsr barset
        ldx #ttxts                      ; screen address (word), colour bits, string, 0; address 0 ends
@tt:    rep #$20
        .a16
        lda a:0,x
        beq @tx
        tay
        inx
        inx
        sep #$20
        .a8
        lda a:0,x
        sta tcol
        inx
@tch:   lda a:0,x
        beq @tz
        sec
        sbc #$20                        ; ASCII $20-$5F -> internal 0-63 (modes 6 / 7: 64 characters)
        ora tcol                        ; bits 7-6: COLPF0..3
        sta a:0,y
        inx
        iny
        bra @tch
@tz:    inx
        bra @tt
@tx:    sep #$20
        .a8
        ; the values known before the load
        lda palr
        bne :+
        ldx #s_pal
        bra :++
:       ldx #s_ntsc
:       ldy #SP(3, 8)
        jsr prt
        lda fl
        rep #$20
        .a16
        and #$00FF
        asl a                           ; lines = 2 x ticks
        jsr setnum16
        sep #$20
        .a8
        lda #3
        sta wid
        stz dpt
        ldy #SP(3, 21)
        jsr pdec
        rep #$20
        .a16
        lda spd0
        jsr setnum16
        sep #$20
        .a8
        lda #5
        sta wid
        lda #1
        sta dpt
        ldy #SP(4, 16)
        jsr pdec
        rep #$20
        .a16
        lda spd1
        jsr setnum16
        sep #$20
        .a8
        ldy #SP(4, 30)
        jsr pdec
        lda conf0
        ldy #SP(5, 8)
        jsr phex8
        lda conf1v
        ldy #SP(5, 15)
        jsr phex8
        ldx #s_off
        lda conf1v
        bpl :+
        ldx #s_on
:       ldy #SP(5, 26)
        jsr prt
        rep #$20
        .a16
        lda pcnt
        jsr setnum16
        sep #$20
        .a8
        lda #5
        sta wid
        stz dpt
        ldy #SP(8, 21)
        jsr pdec
        ldy #SP(8, 13)
        lda #$10                        ; '0'
        sta a:0,y
        ldx #pcrc
        ldy #SP(17, 13)
        jsr phex32
        ; F2: row 2, the OS's S2 read (S1); row 6, the $3F answer and the divisor / baud
        lda s1n
        ldy #SP(2, 9)
        jsr pdec8
        rep #$20
        .a16
        lda s1jif
        jsr setnum16
        sep #$20
        .a8
        lda #5
        sta wid
        ldy #SP(2, 23)
        jsr pdec
        lda hsst
        ldy #SP(6, 10)
        jsr pdec3
        lda hsidx
        ldy #SP(6, 18)
        jsr pdec3
        lda hsdiv
        ldy #SP(6, 25)
        jsr pdec8
        ldx #baud
        jsr ld32
        lda #6
        sta wid
        ldy #SP(6, 33)
        jsr pdec
        ; colours, then the display: F4: the title screen first
        lda #$94                        ; the diagnostic screen: dark blue (hue 9) while loading
        sta dcol
        stz scrn
        stz kdown
        jsr setscr
        lda #2
        sta CHACTL
        lda #$22                        ; standard playfield + display-list DMA
        sta DMACTL
        rts

; the text table at X (screen address (word), string, 0; address 0 ends) to the screen
prtab:  rep #$20
        .a16
        lda a:0,x
        beq @te
        tay
        inx
        inx
        sep #$20
        .a8
        jsr prt
        bra prtab
@te:    sep #$20
        .a8
        rts

; F4: ESC, polled between sectors / in the hold (never inside an SIO transaction).  SKSTAT bit 2 = 0 while a key is held (POKEY's
; debounced scan, SKCTL bits 0-1 stay set through the SIO's SKCTL writes $13 / $23), KBCODE = its code: no IRQEN bit needed (the SIO
; rewrites IRQEN).  A new press (ESC down, not down at the last check) flips the screen; a held ESC flips once.
keychk:
.ifdef FJESC
        jsr fjesc                       ; test build: C = a scripted ESC held (instead of the keyboard)
        bcc @up
        bra @esc
.endif
        lda SKSTAT
        and #4
        bne @up                         ; no key held
        lda KBCODE
        and #$3F                        ; with or without SHIFT / CONTROL
        cmp #$1C                        ; ESC
        bne @up
@esc:   lda kdown
        bne @x                          ; still the same press
        inc kdown
        lda scrn
        eor #1
        sta scrn
        bra setscr
@up:    stz kdown
@x:     rts

; F4: the load bar from done: step = done x BARCOLS x 8 / pcnt (mul / udiv: their work variables are free between sectors)
        .a8
        .i16
barupd: rep #$20
        .a16
        lda done
        sta m32
        stz m32+2
        lda #BARCOLS * 8
        sta k16
        jsr mul
        jsr p2num
        lda pcnt
        sta den
        stz den+2
        jsr udiv
        lda num                         ; 0..BARCOLS x 8
        sep #$20
        .a8
; A = the step: the bar's cells, only when it changed (bstep)
barset: cmp bstep
        beq @x
        sta bstep
        sta brem
        sep #$10
        .i8
        ldx #0
@c:     lda brem
        beq @t                          ; nothing left: the track (COLPF2)
        cmp #8
        bcc :+
        lda #8
:       sta bn
        lda brem
        sec
        sbc bn
        sta brem
        lda bn
        clc
        adc #BARG0 | $C0                ; n filled columns, COLPF3
        bra @s
@t:     lda #BARG0 | $80
@s:     sta TBAR,x
        inx
        cpx #BARCOLS
        bne @c
        rep #$10
        .i16
@x:     rts

; F4: show screen scrn (0 the title, 1 the diagnostic screen): its display list and background, written in the vertical blank (ANTIC
; sits on the JVB there, so the new list starts cleanly with the next frame).  VCOUNT 124..127 = lines 248..255: in the blank on PAL
; (to 311) and NTSC (to 261); the wait (< 1 frame) runs on tick, so the clock goes on.
setscr: jsr tick
        lda VCOUNT
        cmp #124
        bcc setscr
        cmp #128
        bcs setscr
        lda scrn
        beq @t
        lda #<DLIST
        sta DLISTL
        lda #>DLIST
        sta DLISTH
        lda #$E0                        ; the ROM character set
        sta CHBASE
        lda #$0E                        ; mode 2: the text's luminance
        sta COLPF1
        lda dcol
        sta COLPF2
        sta COLBK
        rts
@t:     lda #<TDL
        sta DLISTL
        lda #>TDL
        sta DLISTH
        lda #>TFONT
        sta CHBASE
        phx
        ldx #0                          ; COLPF0..3: PAL / NTSC (the hues sit one step apart, as the failure red's)
        lda fl
        cmp #145
        bcs :+
        ldx #4
:       lda tcols,x
        sta COLPF0
        lda tcols+1,x
        sta COLPF1
        lda tcols+2,x
        sta COLPF2
        lda tcols+3,x
        sta COLPF3
        plx
        stz COLBK                       ; black
        rts

.ifdef FJESC
; test build (ca65 -D FJESC=1, by hand; never in the release ATR): ESC is "held" while done is in [40, 48), [80, 140) (a long hold:
; one flip) and [180, 184): title -> diagnostic -> title -> diagnostic.  C set = held.
fjesc:  rep #$20
        .a16
        lda done
        cmp #40
        bcc @n
        cmp #48
        bcc @y
        cmp #80
        bcc @n
        cmp #140
        bcc @y
        cmp #180
        bcc @n
        cmp #184
        bcc @y
@n:     sep #$20
        .a8
        clc
        rts
@y:     sep #$20
        .a8
        sec
        rts
.endif

; the counters / results after the load
showres:
        ldx #0                          ; the six error counters
@e:     phx
        rep #$20
        .a16
        lda ecnt,x
        jsr setnum16
        lda ecpos,x
        tay
        sep #$20
        .a8
        lda #5
        sta wid
        stz dpt
        jsr pdec
        plx
        inx
        inx
        cpx #12
        bne @e
        ldx #firste
        ldy #SP(16, 19)
        jsr psec16
        ldx #abort
        ldy #SP(16, 36)
        jsr psec16
        ldx #nrd                        ; bytes read
        jsr ld32
        lda #8
        sta wid
        stz dpt
        ldy #SP(10, 15)
        jsr pdec
        ldx #csec
        jsr ld32
        lda #2
        sta dpt
        ldy #SP(11, 15)
        jsr pdec
        ldx #kbs
        jsr ld32
        ldy #SP(12, 15)
        jsr pdec
        ldx #bps
        jsr ld32
        stz dpt
        ldy #SP(12, 31)
        jsr pdec
        ldx #crcs
        ldy #SP(18, 13)
        jsr phex32
        ldx #crcr
        ldy #SP(19, 13)
        jsr phex32
        lda rstat
        cmp #1
        bne @bad
        ldx #s_ok
        lda #$C4                        ; green (hue 12)
        bra @col
@bad:   ldx #s_bad
        cmp #3
        bne :+
        ldx #s_fail
:       lda fl                          ; red: hue 4 on NTSC, hue 3 on PAL ($44 shows purple there)
        cmp #145
        lda #$44
        bcc @col
        lda #$34
@col:   sta dcol                        ; F4: the diagnostic screen's colour; a failure shows that screen (and it stays)
        lda rstat
        cmp #1
        beq :+
        lda #1
        sta scrn
:       jsr setscr
        ldy #SP(21, 1)
        jsr prt
        ; F1b: the failure log: the count, the first 4 entries (rows 22-23, 20 columns each; F2: SSSS E BB SS DD LLL)
        rep #$20
        .a16
        lda nlog
        and #$00FF
        jsr setnum16
        sep #$20
        .a8
        lda #2
        sta wid
        stz dpt
        ldy #SP(20, 31)
        jsr pdec
        rep #$20                        ; F2: the speed switches
        .a16
        lda nsw
        jsr setnum16
        sep #$20
        .a8
        lda #5
        sta wid
        ldy #SP(20, 39)
        jsr pdec
        stz lgi
@lg:    lda lgi
        cmp nlog
        bcs @lx
        cmp #4
        bcs @lx
        rep #$20
        .a16
        and #$00FF
        asl a
        tax
        lda lgpos,x
        sta lgb
        txa
        asl a
        asl a
        tax                             ; X = the entry's offset in flog (8 x index)
        lda flog,x                      ; the sector
        jsr setnum16
        sep #$20
        .a8
        lda #4
        sta wid
        lda #3
        jsr lgy
        jsr pdec
        lda #5                          ; the error
        jsr lgy
        lda flog+2,x
        ora #$10                        ; internal '0'
        sta a:0,y
        lda #7                          ; the byte received
        jsr lgy
        lda flog+3,x
        jsr phex8
        lda #10                         ; wsk
        jsr lgy
        lda flog+4,x
        jsr phex8
        lda #13                         ; F2: the divisor
        jsr lgy
        lda flog+7,x
        jsr phex8
        rep #$20                        ; wlow, the display saturating at 999
        .a16
        lda flog+5,x
        cmp #1000
        bcc :+
        lda #999
:       jsr setnum16
        sep #$20
        .a8
        lda #3
        sta wid
        lda #18
        jsr lgy
        jsr pdec
        inc lgi
        jmp @lg
@lx:    rts

; Y = lgb + A (the column in the log entry)
lgy:    rep #$20
        .a16
        and #$00FF
        clc
        adc lgb
        tay
        sep #$20
        .a8
        rts

; F1b: the gap's results on row 9
showgap:
        rep #$20
        .a16
        lda gapt
        jsr setnum16
        sep #$20
        .a8
        lda #4
        sta wid
        stz dpt
        ldy #SP(9, 7)
        jsr pdec
        rep #$20
        .a16
        lda gaplow
        jsr setnum16
        sep #$20
        .a8
        lda #6
        sta wid
        ldy #SP(9, 18)
        jsr pdec
        rep #$20
        .a16
        lda gapnb
        and #$00FF
        jsr setnum16
        sep #$20
        .a8
        lda #4
        sta wid
        ldy #SP(9, 25)
        jsr pdec
        lda gapb1
        ldy #SP(9, 28)
        jsr phex8
        lda gapsk
        ldy #SP(9, 35)
        jmp phex8

; F2: the byte in A as a decimal, last digit at Y: pdec8 2 characters, pdec3 3 (dpt 0)
pdec3:  pha
        lda #3
        bra :+
pdec8:  pha
        lda #2
:       sta wid
        stz dpt
        pla
        rep #$20
        .a16
        and #$00FF
        jsr setnum16
        sep #$20
        .a8
        jmp pdec

; the sector number at (X) or "-" for $FFFF; Y = the field's last column
psec16: rep #$20
        .a16
        lda a:0,x
        cmp #$FFFF
        bne @n
        sep #$20
        .a8
        lda #$0D                        ; '-'
        sta a:0,y
        rts
        .a16
@n:     jsr setnum16
        sep #$20
        .a8
        lda #5
        sta wid
        stz dpt
        jmp pdec

; num = the 32-bit value at (X)
ld32:   rep #$20
        .a16
        lda a:0,x
        sta num
        lda a:2,x
        sta num+2
        sep #$20
        .a8
        rts

; the string at X (ASCII $20-$5F, 0-terminated) to the screen at Y
prt:    lda a:0,x
        beq @x
        sec
        sbc #$20
        sta a:0,y
        inx
        iny
        bra prt
@x:     inx
        rts

; num as a decimal, right-aligned with its last digit at Y, wid characters (blanked first), dpt decimals
pdec:   phy
        lda wid
        sta dcnt
@b:     lda #0
        sta a:0,y
        dey
        dec dcnt
        bne @b
        ply
        stz dcnt
@d:     jsr div10
        ora #$10                        ; internal '0'
        sta a:0,y
        dey
        inc dcnt
        lda dcnt
        cmp dpt
        bne @nd
        lda #$0E                        ; '.'
        sta a:0,y
        dey
@nd:    jsr tick                        ; (the clock: a gap below one frame even at 1.79 MHz)
        lda num
        ora num+1
        ora num+2
        ora num+3
        bne @d
        lda dpt                         ; at least one digit before the point
        cmp dcnt
        bcs @d
        rts

; num = num / 10, A = the remainder
div10:  phx
        ldx #32
        lda #0
@l:     asl num
        rol num+1
        rol num+2
        rol num+3
        rol a
        cmp #10
        bcc @s
        sbc #10
        inc num
@s:     dex
        bne @l
        plx
        rts

; A as two hex digits at Y (moves Y on by 2)
phex8:  pha
        lsr a
        lsr a
        lsr a
        lsr a
        jsr @h
        pla
        and #$0F
@h:     cmp #10
        bcc :+
        adc #$21 - 10 - 1 - $10         ; 'A'-$20 = $21 (C set)
:       clc
        adc #$10
        sta a:0,y
        iny
        rts

; the 32-bit value at X as 8 hex digits at Y
phex32: lda a:3,x
        jsr phex8
        lda a:2,x
        jsr phex8
        lda a:1,x
        jsr phex8
        lda a:0,x
        jmp phex8

; ================================================================== POKEY / PIA (sio.s sio_begin / sio_end, boot variant)
sio_begin:
        lda #0
        sta AUDC2                       ; channel 2 = the 15.6 us timer of t64
        sta AUDF2
        sta AUDC3
        sta AUDC4
        sta STIMER
        lda #$28
        sta AUDCTLW
        jsr setdiv                      ; F2: the divisor in curdiv (was the fixed $28)
        lda #$3C
        sta PBCTL
        rts

; F2: the serial speed = curdiv: AUDF3 = curdiv, AUDF4 = 0 (channels 3+4 joined, 1.79 MHz: AUDCTL $28 stays), STIMER restarts the
; counters.  Channel 2 (t64's timer, AUDF2 = 0) free-runs and t64 clears / re-enables its IRQ bit itself, so the restart is harmless.
setdiv: lda curdiv
        sta AUDF3
        stz AUDF4
        sta STIMER
        rts

sio_end:
        lda #0
        sta AUDF2
        sta AUDC3
        sta AUDC4
        sta AUDF3
        sta AUDF4
        sta AUDCTLW
        lda #3
        sta SKCTLW
        lda #$FF
        sta SKREST
        lda #$3C
        sta PBCTL
        lda #0
        sta IRQEN
        rts

; ================================================================== the polled SIO (ported from sio.s: same code, same timing)
; one count per new VCOUNT value (tmo, C set when it ran out); every new value also moves the clock `now` on by the difference
tick:   lda VCOUNT
        cmp vc
        beq @no
        pha                             ; the clock: now += (new - old) mod fl
        sec
        sbc vc
        bcs :+
        clc
        adc fl
:       clc
        adc now
        sta now
        bcc :+
        inc now+1
        bne :+
        inc now+2
        bne :+
        inc now+3
:       pla
        sta vc
        lda tmo
        ora tmo+1
        beq @expb
        lda tmo
        bne @d
        dec tmo+1
@d:     dec tmo
@no:    clc
        rts
@expb:  sec
        rts

; wait A ticks / tmo ticks
dly:    sta tmo
        stz tmo+1
dlyt:   jsr tick
        bcc dlyt
        rts

; wait until IRQST bit(s) in A read 0 (pending), timeout in tmo; C = timeout
wait:   sta wm
@l:     lda IRQST
        and wm
        beq @ok
        lda SKSTAT                      ; F1b: the line monitor (wsk / wlow, reset in frame)
        bit #$10
        bne @h
        inc wlow
        bne @h
        inc wlow+1
        bne @h
        dec wlow                        ; saturating at $FFFF
        dec wlow+1
@h:     and wsk
        sta wsk
        jsr tick
        bcc @l
        rts
@ok:    clc
        rts

; send txn bytes from a:0,x plus the checksum, paced by 10 ticks (sio.s tx); F2: 4 ticks (>= 3 x 128.6 us) when curdiv < 26
; (a byte at divisor 25 takes ~361 us)
tx:     lda #$23
        sta SKCTLW
        sta SKREST
        stz cs
@b:     lda a:0,x
        sta SEROUT
        clc
        adc cs
        adc #0                          ; end-around carry
        sta cs
        lda curdiv
        cmp #26
        lda #10
        bcs :+
        lda #4
:       jsr dly
        inx
        dec txn
        bne @b
.if FJFAULT > 0
        lda txtail                      ; test build: the first FJFAULT command frames get a wrong checksum
        bne @nf
        ldy fjf
        cpy #FJFAULT
        bcs @nf
        inc fjf
        lda cs
        eor #$FF
        sta cs
@nf:
.endif
        lda cs
        sta SEROUT
        lda txtail
        bne @dt
        ldx #81                         ; a command frame: 81 x 15.6 us = 1.27 ms after the checksum's SEROUT write (variant B)
        jmp t64
@dt:    jsr dly
        rts

; X x 15.6 us: POKEY channel 2 (AUDF2 = 0) polled through IRQST bit 1 / IRQEN bit 1 (sio.s t64)
t64:    lda #0
        sta IRQEN
        lda #2
        sta IRQEN
        ldy #256
@p:     lda IRQST
        and #2
        beq @g
        dey
        bne @p
@g:     dex
        bne t64
        rts

rxon:   lda #$13
        sta SKCTLW
        sta SKREST
rxre:   lda #0
        sta IRQEN
        lda #$20
        sta IRQEN                       ; serial input ready
        rts

; one byte, timeout in tmo; C set = timeout, else A = the byte
rx:     lda #$20
        jsr wait
        bcs @r
        lda SERIN
        pha
        jsr rxre
        pla
        clc
@r:     rts

; a one-byte answer: A = the expected byte, ebase = the error when none arrives (+1 when it differs); A = error (0 ok)
ans:    sta expb
        jsr rx
        bcc @g
        lda ebase
        rts
@g:     sta lastb
        cmp expb
        beq @ok
        lda ebase
        inc a
        rts
@ok:    lda #0
        rts

; the command frame + the drive's ACK; A = error
frame:  lda #$34
        sta PBCTL                       ; command line asserted
        lda #16
        jsr dly
        stz txtail
        lda #4
        sta txn
        ldx #cf
        jsr tx                          ; (returns 0.75 ms after the checksum's stop bit)
        jsr rxon
        lda #$3C
        sta PBCTL                       ; command line released
        lda #$FF                        ; F1b: the line monitor's window starts (after the release: its timing unchanged)
        sta wsk
        stz wlow
        stz wlow+1
        SETTMO ACKTMO
        lda #1
        sta ebase
        lda #$41
        jmp ans

; one 'R' transaction: cf set, rxcnt bytes (0 = 256) to (dst); A = error (0 ok): 1 no ACK, 2 NAK, 3 no COMPLETE, 4 not 'C'
; (ERROR 'E'), 5 data timeout, 6 checksum
rdone:  jsr frame
        bne @r
        SETTMO CMPTMO
        lda #3
        sta ebase
        lda #$43
        jsr ans
        bne @r
        stz cs
        ldx dst
        lda rxcnt
        sta rxn
@d:     SETTMO BYTETMO
        jsr rx
        bcs @to
        sta a:0,x
        clc
        adc cs
        adc #0
        sta cs
        inx
        dec rxn
        bne @d
        SETTMO BYTETMO
        jsr rx
        bcs @to
        cmp cs
        beq @r0
        lda #6
        rts
@to:    lda #5
        rts
@r0:    lda #0
@r:     rts

; sector X (256 bytes) to SBUF, up to MAXTRY attempts; every failed one is counted by type.  A = 0 ok / the last error,
; flags set, X = the sector
rdsec:  stx cursec
        lda #MAXTRY
        sta tn
@try:   ldx cursec
        stx cf+2                        ; aux1 / aux2
        lda #$31
        sta cf
        lda #$52
        sta cf+1
        ldx #SBUF
        stx dst
        stz rxcnt
        jsr rdone
        beq @ok
        sta lasterr
        jsr counterr
        jsr logerr
        jsr swspd
        dec tn
        beq @fail
        lda lasterr                     ; the line goes idle: after ERROR the drive still sends its data frame (~135 ms)
        cmp #4
        bne @s
        SETTMO 1200
        jsr dlyt
        bra @try
@s:     lda #100
        jsr dly
        bra @try
@fail:  ldx cursec
        lda lasterr
        rts
@ok:    ldx cursec
        lda #0
        rts

; F2: after a failed attempt: a silent drive (no ACK) or a wrong byte that is not a real NAK ('N') means it may listen at the
; other speed: switch hsdiv <-> 40 (nothing to switch when hsdiv is 40).  Any other error keeps the speed.
swspd:  lda lasterr
        cmp #1
        beq @sw
        cmp #2
        bne @x
        lda lastb
        cmp #$4E
        beq @x
@sw:    lda hsdiv
        cmp #40
        beq @x
        cmp curdiv
        bne @h                          ; at 40: back to hsdiv
        lda #40
@h:     sta curdiv
        jsr setdiv
        rep #$20
        .a16
        inc nsw
        sep #$20
        .a8
@x:     rts

; lasterr (1..6): its counter + 1, the first error's sector, the counter on the screen
counterr:
        rep #$20
        .a16
        lda lasterr
        and #$00FF
        dec a
        asl a
        tax
        inc ecnt,x
        lda ecnt,x
        jsr setnum16
        lda ecpos,x
        tay
        lda firste
        cmp #$FFFF
        bne :+
        lda cursec
        sta firste
:       sep #$20
        .a8
        lda #5
        sta wid
        stz dpt
        jmp pdec

; F1b: a failed attempt into the log (nlog < 8): sector, lasterr, the byte received instead (errors 2 / 4), wsk, wlow, the divisor
; it was sent at (F2; called before swspd)
logerr: lda nlog
        cmp #8
        bcs @x
        rep #$20
        .a16
        and #$00FF
        asl a
        asl a
        asl a
        tax
        lda cursec
        sta flog,x
        lda wlow
        sta flog+5,x
        sep #$20
        .a8
        lda lasterr
        sta flog+2,x
        cmp #2
        beq @b
        cmp #4
        beq @b
        lda #0
        bra @s
@b:     lda lastb
@s:     sta flog+3,x
        lda wsk
        sta flog+4,x
        lda curdiv
        sta flog+7,x
        inc nlog
@x:     rts

; ================================================================== data
dltab:  .byte $70, $70, $70, $42
        .word SCR
        .res 23, $02
        .byte $41
        .word DLIST
dltab_end:

; F4: the title screen's display list (mock14.py `loading()`, y = the 192-line screen's scan line): 56 blank, mode 7 (16 lines) at
; 56, 8 blank, mode 6 at 80, 16 blank, 104, 20 blank, LOADING at 132, 8 blank, the bar at 148, 26 blank, 182; one LMS, the lines
; follow in TSCR at 20 bytes each
tdltab: .byte $70, $70, $70, $70, $70, $70, $70, $47
        .word TSCR
        .byte $70, $06, $70, $70, $06, $70, $70, $30, $06, $70, $06, $70, $70, $70, $10, $06, $41
        .word TDL
tdltab_end:
; COLPF0 orange (the title; mock #ffb04a), COLPF1 pink (#d070b0), COLPF2 lavender (#a88cff; also the ESC line: no 5th colour
; without a DLI), COLPF3 amber (LOADING, one luminance step below the title's orange).  PAL: the nearest measured in Altirra's default
; PAL palette (window grabs: $1C #FFC05F, $38 #D25798, $6A #B784FF, $1A #E19C3D; $2A is salmon #F38F65, $58 / $48 violet, $78
; blue).  NTSC: the same with hue + 1 (as the failure red, $34 PAL / $44 NTSC; not measured)
tcols:  .byte $1C, $38, $6A, $1A
        .byte $2C, $48, $7A, $2A
TDOTS   = TSCR + 3 * 20 + 12            ; LOADING's three dots
TBAR    = TSCR + 4 * 20 + 1             ; the bar: BARCOLS cells from column 1
bmask:  .byte $00, $80, $C0, $E0, $F0, $F8, $FC, $FE, $FF       ; the left n of 8 columns
ttxts:  .word TSCR                      ; mode 7, exactly 20 characters
        .byte $00, "RESCUE ON FRACTALUS!", 0
        .word TSCR + 20 + 3             ; mode 6, centred as mock14.py's centre()
        .byte $40, "FORTY YEARS ON", 0
        .word TSCR + 2 * 20 + 1
        .byte $80, "FOR 65816 AND VBXE", 0
        .word TSCR + 3 * 20 + 5
        .byte $C0, "LOADING...", 0
        .word TSCR + 5 * 20 + 2
        .byte $80, "ESC: SIO DETAILS", 0
        .word 0

lgpos:  .word SP(22, 0), SP(22, 20), SP(23, 0), SP(23, 20)
ecpos:  .word SP(13, 13), SP(13, 35), SP(14, 13), SP(14, 35), SP(15, 13), SP(15, 35)

; rows 13..15: the counters (ecpos), row 16: the first error's sector / the sector the load gave up on
txts:   .word SP(0, 1)
        .byte "RESCUE ON FRACTALUS - FUJINET SIO TEST", 0
        .word SP(1, 1)
        .byte "F3: FUJINET LOADER, HSIO + FALLBACK", 0
        .word SP(2, 1)
        .byte "OS: S2", 0
        .word SP(2, 11)
        .byte "SECT IN", 0
        .word SP(2, 25)
        .byte "JIF", 0
        .word SP(6, 1)
        .byte "$3F ST", 0
        .word SP(6, 12)
        .byte "IDX", 0
        .word SP(6, 20)
        .byte "DIV", 0
        .word SP(6, 35)
        .byte "BAUD", 0
        .word SP(9, 1)
        .byte "GAP", 0
        .word SP(9, 8)
        .byte "T LOW", 0
        .word SP(9, 20)
        .byte "RX", 0
        .word SP(9, 27)
        .byte "$", 0
        .word SP(9, 31)
        .byte "SK $", 0
        .word SP(20, 1)
        .byte "FAILS (SECT E BY SK DV LOW):", 0
        .word SP(20, 33)
        .byte "SW", 0
        .word SP(3, 1)
        .byte "VIDEO", 0
        .word SP(3, 13)
        .byte "FRAME", 0
        .word SP(3, 23)
        .byte "LINES", 0
        .word SP(4, 1)
        .byte "CPU AT BOOT", 0
        .word SP(4, 17)
        .byte " MHZ, NOW", 0
        .word SP(4, 31)
        .byte " MHZ", 0
        .word SP(5, 1)
        .byte "CONF1 $", 0
        .word SP(5, 10)
        .byte " -> $", 0
        .word SP(5, 20)
        .byte "TURBO", 0
        .word SP(7, 1)
        .byte "READING D1: 256-BYTE SECTORS TO $500000", 0
        .assert PAYBANK = $50, error, "the READING text names PAYBANK"
        .word SP(8, 1)
        .byte "SECTOR", 0
        .word SP(8, 15)
        .byte "/", 0
        .word SP(10, 1)
        .byte "BYTES", 0
        .word SP(11, 1)
        .byte "TIME", 0
        .word SP(11, 17)
        .byte "S", 0
        .word SP(12, 1)
        .byte "SPEED", 0
        .word SP(12, 17)
        .byte "KB/S", 0
        .word SP(12, 33)
        .byte "BYTES/S", 0
        .word SP(13, 1)
        .byte "NO ACK", 0
        .word SP(13, 21)
        .byte "NAK", 0
        .word SP(14, 1)
        .byte "NO COMPL", 0
        .word SP(14, 21)
        .byte "ERROR 'E'", 0
        .word SP(15, 1)
        .byte "DATA TMO", 0
        .word SP(15, 21)
        .byte "CHECKSUM", 0
        .word SP(16, 1)
        .byte "FIRST ERROR AT", 0
        .word SP(16, 21)
        .byte "GAVE UP AT", 0
        .word SP(17, 1)
        .byte "CRC32 ATR  $", 0
        .word SP(18, 1)
        .byte "CRC32 READ $", 0
        .word SP(19, 1)
        .byte "CRC32 RAM  $", 0
        .word 0

s_pal:  .byte "PAL", 0
s_ntsc: .byte "NTSC", 0
s_on:   .byte "ON", 0
s_off:  .byte "OFF", 0
s_ok:   .byte "CHECKSUM OK", 0
s_bad:  .byte "CHECKSUM BAD", 0
s_fail: .byte "CHECKSUM BAD - LOAD GAVE UP", 0

; ================================================================== step 3: the "needs 65C816" stop screen (6502 code, cpuchk.inc)
        .a8
        .i8
        CPUSTOP

; ================================================================== F3: the unpacker (segment UNP: stored in S2, runs at UNPBANK:UNPRUN)
; car_boot.s's routine, the same algorithm and table (build/car_table.inc, 8 bytes a unit: dest bank, dest low / high, cart bank (bit 7:
; raw), window address low / high ($A000-$BFFF), end low / high (LZ: dest end & $FFFF; raw: byte count)), reading the payload in RAM
; instead of the cart window: cart bank c, window address a -> PAYBANK + (c - 1) >> 3 : ((c - 1) & 7) x $2000 + a - $A000 (8 cart banks
; a 64K bank, so no unit straddles a source bank).  Raw units into bank 0 (only the launcher at $2E00) go through the byte loop that
; skips $D000-$D7FF, every other raw unit / literal run through MVN except where the destination touches $D500-$D5FF (the long-store
; byte loop, as in the cart boot; no cart here, so no re-latch after an MVN).  Byte loops / token reads use `a:0,x` with DBR = the
; source bank; MVN leaves DBR = the destination bank, SRCDBR sets the source bank again; the table and the patched MVN operands are
; read / written with DBR = UNPBANK (phk / plb).  Direct page as car_boot.s ($00-$1D, D = 0; the OS is not used any more).
; Nothing writes UNPBANK or the payload banks during the unpack (every destination is below bank $46), and the S2 code that may be
; overwritten at $2E00.. is not running any more.
u_ptr    = $00                  ; 3: destination (low, high, bank)
u_cnt    = $03                  ; 2: bytes in this chunk
u_skiplo = $07                  ; 2: y range that lands in the I/O page
u_skiphi = $09
u_sip    = $0B                  ; 2: source address in the source bank
u_yend   = $0D                  ; 2: LZ dest end & $FFFF / raw byte count
u_tix    = $0F                  ; 2: table offset
u_rawf   = $11                  ; table byte 3 (bit 7: raw)
u_tok    = $12                  ; 2: LZ token
u_len    = $14                  ; 2: running length
u_ext    = $16                  ; 2: length extension byte / source end
u_moff   = $18                  ; 2: match offset
u_sbank  = $1A                  ; the unit's source bank
u_soff   = $1B                  ; 2: the 8K piece's offset in the source bank

        .import __UNP_LOAD__, __UNP_SIZE__, __UNPR_START__

; MVN left DBR = the destination bank: the source bank again (A16 in and out)
        .macro SRCDBR
        sep #$20
        .a8
        lda u_sbank
        pha
        plb
        rep #$20
        .a16
        .endmacro

        .segment "UNP"
        .a8
        .i16
unp:    rep #$20                        ; entered with A8 X16, native, D = 0, I set
        .a16
        stz u_tix
        sep #$20
        .a8
u_entry:
        phk
        plb                             ; DBR = UNPBANK: the table, the MVN operands
        ldx u_tix
        lda a:u_table,x
        sta u_ptr+2                     ; destination bank
        sta a:mvlit+1                   ; MVN operands: opcode, dest, src
        sta a:mvl+1
        sta a:mvmat+1
        sta a:mvmat+2                   ; matches read the destination bank
        lda a:u_table+1,x
        sta u_ptr
        lda a:u_table+2,x
        sta u_ptr+1
        lda a:u_table+3,x
        sta u_rawf
        and #$7F
        dec a                           ; cart bank 1.. -> payload piece 0..
        pha
        lsr a
        lsr a
        lsr a
        clc
        adc #PAYBANK
        sta u_sbank
        sta a:mvlit+2                   ; literals / raw units read the source bank
        sta a:mvl+2
        pla
        and #7
        asl a
        asl a
        asl a
        asl a
        asl a                           ; (piece & 7) x $20 = the high byte of x $2000
        sta u_soff+1
        stz u_soff
        rep #$20
        .a16
        lda a:u_table+4,x
        sec
        sbc #$A000
        clc
        adc u_soff
        sta u_sip                       ; source address in the source bank
        lda a:u_table+6,x
        sta u_yend                      ; LZ: end address; raw: byte count
        txa
        clc
        adc #8
        sta u_tix
        sep #$20
        .a8
        lda u_sbank
        pha
        plb                             ; DBR = the source bank for the `a:0,x` reads
        lda u_ptr+2
        beq u_bank0                     ; bank 0: byte loop (I/O page)
        lda u_rawf
        bmi u_rawmvn
        brl u_lz

u_rawmvn:
        ldx u_sip
        ldy u_ptr
        rep #$20
        .a16
        lda u_yend
        sta u_len
        cpy #$D600                      ; a dest range touching $D500-$D5FF does not go through MVN (as car_boot.s)
        bcs u_rawfast
        tya
        clc
        adc u_len
        bcs u_rawslow
        cmp #$D501
        bcc u_rawfast
u_rawslow:
        txa
        clc
        adc u_len
        sta u_ext                       ; source end
        stz u_ptr                       ; [u_ptr],y with u_ptr = bank:0000 and Y the dest offset
        sep #$20
        .a8
u_rs1:  lda a:0,x
        sta [u_ptr],y
        inx
        iny
        cpx u_ext
        bne u_rs1
        brl u_next
        .a16
u_rawfast:
        lda u_len
        dec a
mvlit:  .byte $54, $00, $00             ; mvn: dest bank, source bank patched
        SRCDBR
        brl u_next

        ; --- raw bytes into bank 0: skip the I/O page ($D000-$D7FF) ----
        ; u_skiplo / u_skiphi = the y values inside this chunk that land there; $FFFF / $FFFF means "none".
        .a8
u_bank0:
        rep #$20
        .a16
        lda u_yend
        sta u_cnt
        lda #$FFFF
        sta u_skiplo
        sta u_skiphi
        lda u_ptr
        cmp #$D800
        bcs u_nospan                    ; starts at/after the I/O page
        clc
        adc u_cnt
        bcs u_span                      ; runs past the bank top: it spans the page
        cmp #$D001
        bcc u_nospan                    ; ends at/before $D000
u_span: lda #$D000
        sec
        sbc u_ptr
        sta u_skiplo
        lda #$D800
        sec
        sbc u_ptr
        sta u_skiphi
u_nospan:
        sep #$20
        .a8
        ldx u_sip
        ldy #0
u_copy: lda a:0,x
        cpy u_skiplo
        bcc u_wr
        cpy u_skiphi
        bcc u_nxt
u_wr:   sta [u_ptr],y
u_nxt:  inx
        iny
        cpy u_cnt
        bne u_copy
u_next:
        rep #$20
        .a16
        lda u_tix
        cmp #U_TABLE_LEN
        sep #$20
        .a8
        bne u_again
        brl u_finish
u_again:
        brl u_entry

        ; --- LZ4 unit: X = source, Y = destination, A 16-bit -----------
u_lz:   ldx u_sip
        ldy u_ptr
        rep #$20
        .a16
u_tok1: lda a:0,x                       ; token (and the next byte, ignored)
        inx
        and #$00FF
        sta u_tok
        lsr a
        lsr a
        lsr a
        lsr a                           ; literal count
        cmp #15
        bne u_l1
        sta u_len
u_e1:   lda a:0,x
        inx
        and #$00FF
        sta u_ext
        clc
        adc u_len
        sta u_len
        lda u_ext
        cmp #255
        beq u_e1
        lda u_len
u_l1:   cmp #0
        beq u_match
        sta u_len
        cpy #$D600                      ; as for raw units: no MVN into $D500-$D5FF
        bcs u_litfast
        tya
        clc
        adc u_len
        bcs u_litslow
        cmp #$D501
        bcc u_litfast
u_litslow:
        txa
        clc
        adc u_len
        sta u_ext                       ; source end
        stz u_ptr                       ; [u_ptr],y: bank:0000 + Y (u_ptr+2 = dest bank)
        sep #$20
        .a8
u_ls1:  lda a:0,x
        sta [u_ptr],y
        inx
        iny
        cpx u_ext
        bne u_ls1
        rep #$20
        .a16
        bra u_litdone
u_litfast:
        lda u_len
        dec a
mvl:    .byte $54, $00, $00             ; mvn: literals, dest bank, source bank patched
        SRCDBR
u_litdone:
        cpy u_yend
        beq u_lzdone
u_match:
        lda a:0,x                       ; offset
        inx
        inx
        sta u_moff
        lda u_tok
        and #$000F
        cmp #15
        bne u_m1
        sta u_len
u_e2:   lda a:0,x
        inx
        and #$00FF
        sta u_ext
        clc
        adc u_len
        sta u_len
        lda u_ext
        cmp #255
        beq u_e2
        lda u_len
u_m1:   clc
        adc #3                          ; match length - 1 (MVN count) = nibble + 4 - 1
        stx u_sip                       ; keep the source pointer
        pha
        tya
        sec
        sbc u_moff
        tax                             ; X = Y - offset
        pla
mvmat:  .byte $54, $00, $00             ; mvn: both banks = the destination bank
        SRCDBR
        ldx u_sip
        cpy u_yend
        beq u_lzdone
        brl u_tok1
u_lzdone:
        sep #$20
        .a8
        brl u_next

        ; --- the end: as car_boot.s z_finish, without the cart's CARTDIS
u_finish:
        lda f:UNPBANK * $10000 + u_hdiv ; item 9 step 3: the loader's divisors to sio.s (bank $29 is unpacked by now)
        sta f:HOF_DIV
        lda f:UNPBANK * $10000 + u_cdiv
        sta f:HOF_CDIV
        lda #0
        pha
        plb                             ; DBR = 0 (the cart boot ends with DBR 0 too)
        sta COLBK
        sep #$10                        ; hold it a moment (car_boot.s's loop)
        .i8
        lda #2
        sta u_cnt
u_h1:   ldx #0
u_h2:   ldy #0
u_h3:   dey
        bne u_h3
        dex
        bne u_h2
        dec u_cnt
        bne u_h1
        rep #$10
        .i16
        sep #$30
        .a8
        .i8
        sec
        xce                             ; back to emulation
        jml LAUNCH                      ; (long: PBR = UNPBANK here)

u_hdiv: .byte 0                         ; item 9 step 3: hsdiv / curdiv ($80 + d), written by S2 after the MVN
u_cdiv: .byte 0
u_table:
        .include "build/car_table.inc"
u_table_end:
U_TABLE_LEN = u_table_end - u_table
