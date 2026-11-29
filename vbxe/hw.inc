; hw.inc - the hardware detection's result block (hwd.s, RAM bank $30): the facts the settings block's SET_HW_* bytes (settings.inc,
; bank $12) do not hold.  hwd.s fills both at every boot (the launcher's first native call, before snd_init); read-only afterwards,
; never saved.  Any module may include it for the addresses (linear, use long addressing: lda f:HW_VPAGE).
;
; Why bank $30: hwd.s owns it (copied by the cart boot / the FujiNet loader like every unit, RAM at run time); the block sits behind
; hwd's jump table and signature ($300000..$30000F); nothing else uses linear $300000..$30FFFF.

HWD_RUN    = $300000            ; hwd.s: jml hwd_run (detection + summary / stop screen; returns only when the game can start)
HWD_SIG    = $300004            ; "HWD1": the launcher checks it before the jsl (no high RAM: the bytes are not there)
HW_BASE    = $300010            ; 16 bytes, $300010..$30001F

HW_CPU     = HW_BASE+$00        ; 1 = 65C816 (the only CPU this code can run on; step 3 adds the 6502-safe check in car_boot.s)
HW_VPAGE   = HW_BASE+$01        ; the page of the VBXE found: $D6 / $D7 (an FX or GTIA core seen there), 0 = none; the game runs at it
HW_VCORE   = HW_BASE+$02        ; CORE_VERSION as read at HW_VPAGE ($10 FX, $11 GTIA emu; docs/kb/10-vbxe.md); $D640's value when none
HW_VMINOR  = HW_BASE+$03        ; MINOR_REVISION as read (bit 7 = 'r' core, bits 6-0 BCD: $26 = 1.26); $D641's value when none
HW_VSTAT   = HW_BASE+$04        ; HWV_* below
HW_HIRAM   = HW_BASE+$05        ; 1 = the Antonia high linear RAM answered (write / read-back / restore at HW_HITEST)
HW_MIRR    = HW_BASE+$06        ; 1 = $D280 is a POKEY 1 shadow ($D28A reads like RANDOM: changing), 0 = not
HW_CVXRB   = HW_BASE+$07        ; the PokeyMAX Covox read-back ($55 / $AA at $D280, docs/kb/12-pokeymax.md step 4): 0 not tried, 1 ok, 2 failed
HW_CONF1   = HW_BASE+$08        ; Antonia CONF1 ($FFF001) as read before the detection (cross-check only: VBADR bit 1, VBENA bit 0)
HW_STOP    = HW_BASE+$09        ; HWS_* below: why the boot stops (0 = it goes on)
HW_PMODE   = HW_BASE+$0A        ; the PokeyMAX MODE register ($D210 mapped) as read, 0 if not read
HW_ACCEL   = HW_BASE+$0B        ; the accelerator: 0 = an Antonia / none recognised, 1 = a Rapidus (RAPID_ID matched: CONF1 untouched,
                                ; HW_CONF1 = 0)
HW_RESV    = HW_BASE+$0C        ; 4 reserved bytes (0)
HW_LEN     = 16

; The running OS's interrupt vectors (Rapidus R3, analysis/rapidus/R3-notes.md).  The game's bank 0 is a snapshot taken under
; XLOS816A (build/side/rfgame.64k): its page 2 holds that OS build's ROM addresses (VKEYBD $C9C2, VIMIRQ $C02E, VNMIN $00CA98 ...),
; which land in other code under any other OS build (AltirraOS 816, a Rapidus OS).  launch_side.s saves the live values of exactly
; these OS-owned vectors at its first instruction (page 2 is still the OS's there: the cart boot uses only $0600 and zero page
; $00-$1F, the FujiNet loader only its own areas and the OS's SIO); gamestub writes them over the snapshot's right after its copy,
; before the installer / the game first enable interrupts.  Vectors the game or the installer set afterwards (VDSLST $0200,
; VIMIRQ $0216, VVBLKI $0222, VNMIN $0259) are simply overwritten again, as they were over the snapshot's.  Left as they are:
; VVBLKI / VVBLKD (gamestub writes the jump table's SYSVBV / XITVBV), CDTMA1 $0226 (the SIO's timer callback: 0 after a cart boot;
; its timer only runs in SYSVBV's stage 1, which no game VBI reaches: they all end with JMP XITVBV), $028C (the OS IRQ dispatcher's
; scratch).  Linear $30FF00: the last page of bank $30, far behind hwd.bin (hwd.s asserts it); bank $30 is RAM from the cart boot on.
OSV        = $30FF00            ; OSV_LEN bytes: the three ranges below, in this order
OSV_A1     = $0200              ; VDSLST VPRCED VINTER VBREAK VKEYBD VSERIN VSEROR VSEROC VTIMR1 VTIMR2 VTIMR4 VIMIRQ
OSV_N1     = 24
OSV_A2     = $0236              ; BRKKY, $0238 (XL OS: the PBI IRQ vector; XLOS816A $C655)
OSV_N2     = 4
OSV_A3     = $024F              ; the 65C816 OS's vectors (docs/kb/14-rapidus.md): VABTE VCOPE (words), VABTN VCOPN VNMIN VIRQN VBRKN
OSV_N3     = 28                 ; VCOP0 VCOPU VCOPC (longs), $024F..$026A
OSV_LEN    = OSV_N1 + OSV_N2 + OSV_N3

; The Rapidus: identified by READS only, before anything writes to bank $FF (hwd.s, fuji.s).  On Altirra's Rapidus the whole bank $FF
; is the board's register space and $FF0000..$FF0007 holds the FPGA core's ID "6S9038E " (ASCII; analysis/rapidus/R1-notes.md Q3);
; there the Antonia's CONF1 ($FFF001) reads $FF and a write would land in undocumented space (docs/kb/14-rapidus.md: no public
; register map).  The match is "6S90", two ASCII digits (the core: 38, the known-issues list's 54), "E ": other cores' IDs are
; assumed to follow Altirra's format [SPEC].  On an Antonia its registers are only $FFF000..$FFF00F (docs/kb/11-antonia2.md);
; what $FF0000 reads there (linear RAM or open bus) is not documented: reading it is harmless, a chance match is not expected [SPEC].
RAPID_ID   = $FF0000

; RAPIDCHK no: A 8-bit; falls through on a Rapidus, branches to `no` otherwise.  Only A and the flags change; 8 long reads.
.macro RAPIDCHK no
        lda f:RAPID_ID+0
        cmp #$36                ; '6'
        bne no
        lda f:RAPID_ID+1
        cmp #$53                ; 'S'
        bne no
        lda f:RAPID_ID+2
        cmp #$39                ; '9'
        bne no
        lda f:RAPID_ID+3
        cmp #$30                ; '0'
        bne no
        lda f:RAPID_ID+4        ; the core's two digits: '0'..'9'
        cmp #$30
        bcc no
        cmp #$3A
        bcs no
        lda f:RAPID_ID+5
        cmp #$30
        bcc no
        cmp #$3A
        bcs no
        lda f:RAPID_ID+6
        cmp #$45                ; 'E'
        bne no
        lda f:RAPID_ID+7
        cmp #$20                ; ' '
        bne no
.endmacro

HW_HITEST  = $5FFFF0            ; the high-RAM test byte: bank $5F is no unit's destination (mkcar.py) and above the FujiNet loader's
                                ; payload / unpacker banks ($50..$5C, fuji.s PAYBANK / UNPBANK); restored after the test

; HW_VSTAT
HWV_OK     = 0                  ; FX core 1.2x ($10, MINOR & $70 = $20) and MEMAC_BANK_SEL read back
HWV_NONE   = 1                  ; no core version at $D640 / $D740
HWV_GTIA   = 2                  ; the GTIA emulation core ($11): no overlay, no blitter
HWV_REV    = 3                  ; an FX core of another family than 1.2x
HWV_MEMAC  = 4                  ; FX 1.2x, but MEMAC_BANK_SEL did not read back

; HW_STOP
HWS_GO     = 0
HWS_NOVBXE = 1
HWS_GTIA   = 2
HWS_REV    = 3
HWS_D7     = 4                  ; (no longer set: since step 2 hwd.s relocates the units to a VBXE at $D740 and the boot goes on)
HWS_MEMAC  = 5
HWS_HIRAM  = 6

; the boot screen's colours (hwd.s summary / stop screens and launch_side.s nohw: the mockup analysis/cockpit-redesign/mock14.py);
; GTIA hue * 16 + luminance, picked from Altirra's PAL palette as the nearest to the mockup's; the red is the hue the user's PAL TV
; showed red (fuji.s's failure colour $34; Altirra's nearest to the mockup's red would be an orange)
HWC_GR0   = $1E                 ; the title's gradient #ffe6a8 -> #ffb04a -> #e8582a, one value per scan line
HWC_GR1   = $1E
HWC_GR2   = $1E
HWC_GR3   = $1E
HWC_GR4   = $1C
HWC_GR5   = $1C
HWC_GR6   = $1C
HWC_GR7   = $1C
HWC_GR8   = $1A
HWC_GR9   = $1A
HWC_GR10  = $1A
HWC_GR11  = $2A
HWC_GR12  = $2A
HWC_GR13  = $28
HWC_GR14  = $28
HWC_GR15  = $28
HWC_LAB   = $6A                 ; labels: lavender (#a88cff)
HWC_VAL   = $1C                 ; values: amber (#ffb04a)
HWC_CHK   = $AC                 ; CHECK: green (#7fe07a)
HWC_PINK  = $38                 ; the copyright: pink (#d070b0)
HWC_DET   = $64                 ; details: dim lavender (#7a6ab0)
HWC_DIM   = $62                 ; the footer: dim (#5a4a88)
HWC_RED   = $34                 ; a stop's MISSING / reason / footer (#ff4a3a)
