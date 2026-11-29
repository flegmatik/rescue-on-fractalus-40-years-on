; launch_side.s - the cartridge's launcher: the cart boot (car_boot.s) has
; copied the 64K game to $02:0000 and the rest to high memory; this launcher
; sets up VBXE/VRAM and a bank-1 stub enters the installer, which patches the
; game and jumps to $3CDD.
;
; 1. VRAM (layout: genhr.py): XDLs, sky strip, the sky BCB lists (templates),
;    terrain background and the three draw buffers; XDL -> buffer 2, overlay
;    off (hook0 switches it on in flight).
; 2. High memory: colour tables, installer_hr, hook0 copies (hires.bin is
;    copied by the cart boot).
; 3. Diskless: the game is already in bank 2; the stub copies it to bank 0.
        .p816
        .a8
        .i8
        .include "build/hr.inc"
        .include "hw.inc"               ; HWD_RUN / HWD_SIG (hwd.s, bank $30)

        .include "vbxe.inc"             ; VB_* (VBPAGE: this launcher is assembled for $D6 and $D7, mkreloc.py)

NMIEN    = $D40E
WINDOW   = $7000                ; MEMAC A, 4K, CPU access

DOSINI   = $0C
BOOTQ    = $09
DUNIT    = $0301
DCOMND   = $0302
DBUF     = $0304
DAUX     = $030A
DSKINV   = $E453

TAB      = $018000
COEF     = $018300
INSTALL  = $019000
SRC_LO   = $019C00
SRC_HI   = $019E00
GAMESTUB = $01D000
TBD      = $01D300
PILOT    = $050000              ; pilot.s (the 2x rescued pilot)
SND_INIT = $120004              ; snd.s snd_init
HOF_LOAD = $29000C              ; sio.s (bank $29): the scores disk at boot (sio.inc)
INTRO    = $2D0000              ; intro.s (bank $2D): the boot intro screen
DISKRD   = $01E000
STUBFLAG = $01D100              ; 1 = installer/2x, 0 = plain 1x
FADEV    = $01EF30              ; hires.s / panel.s / opt.s / brf.s: FDM, FDA, FDS1, FPM (the fades' state, bank 1 scratch)

ptr      = $CB                  ; 3 bytes, 24-bit pointer
src      = $CE                  ; 2 bytes
cnt      = $D0                  ; 2 bytes
vbank    = $D2                  ; VRAM 4K bank
voff     = $D3                  ; 2 bytes: write position in the window
va       = $D5                  ; 3 bytes: VRAM address for vaddr
lines    = $D8
reps     = $D9
tpl      = $DA                  ; 2 bytes
vsave    = $DC
apn      = $DE                  ; apstrips: a run's byte count
apli     = $DF                  ; approach lists: hrl_aplists entry (0, 6)

        .segment "CODE"
start:
        ; Rapidus R3: the running OS's vectors (hw.inc OSV), before anything here can change page 2.  The cart boot and the FujiNet
        ; loader both enter here with the OS's page 2 intact; gamestub writes these over the snapshot's after its copy.  Emulation
        ; mode: the long stores work there too (the CPU is a 65C816: car_boot.s / fuji.s stop on any other).
        ldx #OSV_N1-1
@ov1:   lda OSV_A1,x
        sta f:OSV,x
        dex
        bpl @ov1
        ldx #OSV_N2-1
@ov2:   lda OSV_A2,x
        sta f:OSV+OSV_N1,x
        dex
        bpl @ov2
        ldx #OSV_N3-1
@ov3:   lda OSV_A3,x
        sta f:OSV+OSV_N1+OSV_N2,x
        dex
        bpl @ov3
        ; The cartridge boot path never runs the OS's hardware init: the
        ; keyboard/console scan is dead and the joystick register reads 0, so
        ; every console key and the stick look permanently "pressed" (that is
        ; why the mission used to launch by itself and why a key wait in the
        ; launcher never saw a fresh press). Bring the I/O up the way the OS
        ; does before the game starts.
        lda #$3C                ; CRA: ORA selected
        sta $D302
        lda #$3C                ; CRB: ORB selected (loader's own state)
        sta $D303
        lda #0
        sta $D302               ; CRA bit 2 = 0: the next $D300 write is DDRA
        sta $D300               ; port A: all inputs (joystick, triggers)
        lda #$3C
        sta $D302               ; CRA: ORA selected again
        lda #$08                ; CONSOL: speaker bit, console outputs 0 (as
        sta $D01F               ; the OS; a set output bit 0-2 pulls START/
                                ; SELECT/OPTION low = "pressed": the cart
                                ; is a diagnostic cart, GTIA is never cleared)
        lda #$03                ; SKCTL: keyboard debounce + scan on (as
        sta $D20F               ; the OS; the game writes $03 too, $3D78)
        lda #0
        sta $D208               ; AUDCTL: plain 64 kHz channels (as the OS)
        lda #$FF
        sta $D20A               ; SKREST: clear the serial/keyboard status
        sta $D20B               ; POTGO: start a pot scan
        ldx #4                  ; let a few frames pass so it settles
@iw:    lda $D40B
@iwv:   cmp $D40B
        beq @iwv
        dex
        bne @iw

        ; the hardware detection (hwd.s, bank $30, copied by the cart boot / the FujiNet loader): VBXE page and core, Antonia high RAM, PokeyMAX /
        ; second POKEY / Covox / PAL; the results (settings.inc SET_HW_*, hw.inc), then ~3 s of summary screen.  It returns only when the game can
        ; run: no VBXE (FX core 1.2x at $D640), no high RAM: its stop screen stays.  Its signature first: without high RAM it is not there
        ; (nohw: a stop screen from here).  Native for the call (M/X 16, as SND_INIT).
        php
        sei
        clc
        xce
        ldx #3
@sg:    lda f:HWD_SIG,x
        cmp hwdsig,x
        beq :+
        jmp nohw
:       dex
        bpl @sg
        rep #$30
        jsl HWD_RUN
        sep #$30
        sec
        xce
        plp

        ; the sound driver (snd.s, bank $12, copied by the cart boot): the settings' defaults, then the title music streams unpacked. Native
        ; for the call (the driver needs M/X 16); a stock POKEY / no PokeyMAX: it touches nothing.
        php
        sei
        clc
        xce
        rep #$30
        jsl SND_INIT
        sep #$30
        sec
        xce
        plp

        .ifdef DISKTEST
        .if DISKTEST = 3
        jsr disktest3           ; on-screen SIO diagnostic (read-only, repeats ~30 s, see disktest3)
        .else
        jsr disktest            ; feasibility test of the scores floppy (disktest below)
        .endif
        .endif

        ; the scores disk (O5 + H3, sio.s in bank $29): D1: sectors 1-3: a scores disk's options record replaces the settings block's saved part
        ; (defaults stay when there is none / it does not match), its table the built-in one.  No drive: one ~130 ms ACK wait.  Native for the
        ; call as SND_INIT (A8 X16 here; sio.s keeps the I flag set and puts POKEY / PIA back).
        php
        sei
        clc
        xce
        rep #$10
        sep #$20
        jsl HOF_LOAD
        sep #$30
        sec
        xce
        plp

        ; common: the disk reader and the game-copy stub go to bank 1 in both
        ; paths (the no-VBXE fallback also needs them)
        lda #<diskr
        ldx #>diskr
        jsr setsrc
        lda #<diskr_n
        ldx #>diskr_n
        jsr hcopy_to
        .faraddr DISKRD
        lda #<gamestub
        ldx #>gamestub
        jsr setsrc
        lda #<gamestub_n
        ldx #>gamestub_n
        jsr hcopy_to
        .faraddr GAMESTUB
        lda #1
        jsr mark

        lda VB_VCTL             ; read: core version ($1x or $2x; a plain
        and #$F0                ; Atari reads $FF)
        cmp #$10
        beq :+
        cmp #$20
        beq :+
        jmp plain
:       ; The CPU stays at 14 MHz: no clock switching here.
        lda #2
        jsr mark
        ; the boot intro (intro.s, bank $2D): the news screen with the briefing music, once per boot, before any VRAM upload (it uses
        ; VRAM / overlay palette 3 / MEMAC on its own and clears / restores them; the settings HOF_LOAD loaded choose its music)
        php
        sei
        clc
        xce
        jsl INTRO
        sec
        xce
        plp
        lda #0
        sta VB_VCTL
        ; boot fade-in (panel.s pphp2): palettes 2 and 3, the bay's, black from the start: whatever the power-on palette
        ; holds, the half-drawn bay (garbage VRAM, the pieces uploaded one by one) cannot show; panel.s writes them
        ; (scaled) once the bay is complete.
        ldy #2
@pb:    sty VB_PSEL
        ldx #0
        stx VB_CSEL
        txa
@pc:    sta VB_CR
        sta VB_CG
        sta VB_CB               ; (advances CSEL)
        inx
        bne @pc
        iny
        cpy #4
        bne @pb
        lda #0
        sta VB_PSEL
        lda #<HR_DRXDL          ; shown first: the closed bay's (boot fade-in: the first frame with the overlay on is the bay's,
        sta VB_XDL              ; its ANTIC palette is black (see fdxdl); this was HR_XDLS, the last flight buffer (hdraw = 0),
        lda #>HR_DRXDL          ; until hr_door's first VBI wrote the bay's)
        sta VB_XDL+1
        lda #^HR_DRXDL
        sta VB_XDL+2
        lda #$78                ; MEMAC A: window $7000, CPU, 4K
        sta VB_MCTL
        lda #3
        jsr mark

        ; --- small blocks: XDLs, sky strip (hrvram.inc directory)
        lda #<hrvram
        sta src
        lda #>hrvram
        sta src+1
        ldx #0
@blk:   lda hrvram_dir+3,x      ; length
        sta cnt
        lda hrvram_dir+4,x
        sta cnt+1
        ora cnt
        beq @blkend
        lda hrvram_dir,x
        sta va
        lda hrvram_dir+1,x
        sta va+1
        lda hrvram_dir+2,x
        sta va+2
        jsr vaddr
        ldy #0
@bb:    lda (src),y
        jsr vput
        inc src
        bne :+
        inc src+1
:       lda cnt
        bne :+
        dec cnt+1
:       dec cnt
        lda cnt
        ora cnt+1
        bne @bb
        txa
        clc
        adc #5
        tax
        bra @blk
@blkend:
        lda #4
        jsr mark

        ; boot fade-in (panel.s fdxdl): the XDLs of the first frames with the overlay on (the closed bay's, and the approach's two: hook0.s
        ; shows those until the launch VBI runs) with the ANTIC palette bits (ATT byte 1, bits 7-6) set to 3, the black palette: the
        ; game's own screen cannot show (holes of the overlay, the lines below it). panel.s sets the original bytes back when the fade is done.
        ldx #0
@xb:    ldy #0
@xo:    lda xdlo,x
        clc
        adc xdoff,y
        sta va
        lda xdhi,x
        sta va+1
        lda #0
        sta va+2
        jsr vaddr
        lda xdval,y
        jsr vput
        iny
        cpy #3
        bne @xo
        inx
        cpx #3
        bne @xb

        ; --- planet approach strips (genhr.py ap_compact): zeros, explicit
        ; bytes, then the body ramp up to HR_APBODYEND; 512 lines each (the first 256 are compacted). The
        ; strips' persistent home is linear RAM, so the stores are native-mode
        ; long stores (f:) with X counting the byte offset.
        lda #<hrl_apstrips
        sta src
        lda #>hrl_apstrips
        sta src+1
        lda #HR_APNS
        sta reps
        clc
        xce                     ; native
        rep #$10                ; X/Y 16-bit, A 8-bit
        .a8
        .i16
        ldx #0
@aps:   lda #0
        sta lines               ; lines written (256: wraps to 0)
        jsr getl
        sta apn                 ; (Z from getl: 0 = no zeros)
        beq @apx0
@apz:   lda #0                  ; (approach stars: the strips' sky above the fade is 0 again: the column copies are mode 1 over
                                ; the stars picture's opaque sky, so the stars stay until the planet reaches them; genhr.py ap_list)
        sta f:HR_APSTRIPS_LIN,x
        inx
        inc lines
        dec apn
        bne @apz
@apx0:  jsr getl
        sta apn
        beq @apbd
@apx:   jsr getl
        sta f:HR_APSTRIPS_LIN,x
        inx
        inc lines
        dec apn
        bne @apx
@apbd:  jsr getl
@apb:   sta f:HR_APSTRIPS_LIN,x
        inx
        cmp #HR_APBODYEND
        bcs @apb1
        adc #1                  ; (carry clear)
@apb1:  inc lines
        bne @apb
@apq:   sta f:HR_APSTRIPS_LIN,x ; (the strip's second page: the ramp goes on, 512 lines in all; lines wrapped to 0 above)
        inx
        cmp #HR_APBODYEND
        bcs @apq1
        adc #1
@apq1:  inc lines
        bne @apq
        dec reps
        bne @aps
        sep #$10
        .i8
        sec
        xce                     ; back to emulation
        lda #5
        jsr mark

        ; (step 3: no jsr tbgen: the tube image has 122 lines now, panel.s ptbup uploads it from build/tbimg.bin before every tube,
        ; the first time at boot: tbst = 1)
        jsr drfill              ; (step 4b: the door picture is cart data: build/drimg.bin at HR_DRBASE)
        jsr hudfill             ; (the HUD band image, arcs and score cells included: the door stamps them, see hudfill)
        lda #0                  ; the fades' state (bank 1 scratch FDM / FDA / FDS1 / FPM, in no cart unit: power-on garbage on the real
        ldx #3                  ; machine): FDA / FPM are read before anything writes them (FDA set: the boot's black bay lit at a random
:       sta f:FADEV,x           ; scale by panel.s pphp2; FPM set: hires.s fv_main's text-screen fade restores at boot)
        dex
        bpl :-
        jsr drxgen
        jsr topblk              ; (step 0c-d: no ckgen: the old cockpit image CK_A / CK_B is retired)

        ; --- planet approach command lists: the template with the dest
        ; column per BCB (chained on into the pillars after the list). The
        ; lists' persistent home is linear RAM (hrl_aplists): the store's
        ; 24-bit operand is set per list and X counts the byte offset.
        lda #0
        sta apli                ; hrl_aplists entry: 0, then 6
        clc
        xce                     ; native
        rep #$10                ; X/Y 16-bit, A 8-bit
        .a8
        .i16
@apl:   rep #$20                ; Y = apli (1 byte; a 16-bit ldy would read $E0 too)
        .a16
        lda apli
        and #$00FF
        tay
        sep #$20
        .a8
        lda hrl_aplists,y
        sta @apw+1
        lda hrl_aplists+1,y
        sta @apw+2
        lda hrl_aplists+2,y
        sta @apw+3
        lda hrl_aplists+3,y
        sta ptr
        lda hrl_aplists+4,y
        sta ptr+1
        lda hrl_aplists+5,y
        sta ptr+2
        lda #<HR_APW
        sta cnt
        lda #>HR_APW
        sta cnt+1
        ldx #0
@apc:   ldy #0
@apt:   lda hrl_aptpl,y
        cpy #6
        bne @apt7
        lda ptr
@apt7:  cpy #7
        bne @apt8
        lda ptr+1
@apt8:  cpy #8
        bne @apt20
        lda ptr+2
@apt20:
@apw:   sta f:$000000,x
        inx
        iny
        cpy #21
        bne @apt
        inc ptr
        bne @apc1
        inc ptr+1
@apc1:  lda cnt
        bne @apc2
        dec cnt+1
@apc2:  dec cnt
        lda cnt
        ora cnt+1
        bne @apc
        lda apli
        clc
        adc #6
        sta apli
        cmp #12
        bne @apl
        sep #$10
        .i8
        sec
        xce                     ; back to emulation

        ; --- (B1) sky column lists: per list set HR_COLN BCBs, one per overlay column (genhr.py col_bcb):
        ; hrl_ctpl with bytes 6 / 7 + the column (bits 0-7 / bit 8) and byte 8 = the set's buffer bank
        ldx #0
@set:   lda hrl_sets,x
        sta va
        lda hrl_sets+1,x
        sta va+1
        lda hrl_sets+2,x
        sta va+2
        lda hrl_sets+3,x
        sta tpl                 ; (dest bits 16-23)
        stx vsave
        jsr vaddr
        lda #0
        sta cnt                 ; cnt = the column
        sta cnt+1
@col:   ldy #0
@cb:    lda hrl_ctpl,y
        cpy #6
        bne @cb7
        lda cnt
@cb7:   cpy #7
        bne @cb8
        clc
        adc cnt+1
@cb8:   cpy #8
        bne @cbp
        lda tpl
@cbp:   jsr vput
        iny
        cpy #21
        bne @cb
        inc cnt
        bne :+
        inc cnt+1
:       lda cnt
        cmp #<HR_COLN
        bne @col
        lda cnt+1
        cmp #>HR_COLN
        bne @col
        ldx vsave
        inx
        inx
        inx
        inx
        cpx #HR_NSETS4
        bne @set

        ; --- the draw buffers (step HR_STEP), each line in its band's colour
        ldx #0
@buf:   lda hrl_bufs,x
        sta va
        lda hrl_bufs+1,x
        sta va+1
        lda hrl_bufs+2,x
        sta va+2
        stx vsave
        ldx #0
@bl:    jsr vaddr
        lda hrl_bgline,x
        jsr vline
        lda va+1                ; next line: + HR_STEP
        clc
        adc #>HR_STEP
        sta va+1
        bcc :+
        inc va+2
:       inx
        cpx #HR_LINES
        bne @bl
        ldx vsave
        inx
        inx
        inx
        cpx #HR_NBUFS3
        bne @buf
        jsr ahgen               ; the AH symbol's one-BCB list
        lda #6
        jsr mark
        lda #0
        sta VB_MBANK
        sta VB_MCTL

        ; --- high memory (hires.bin is at $01A000, from the cart boot)
        lda #<tab
        ldx #>tab
        jsr setsrc
        lda #<768
        ldx #>768
        jsr hcopy_to
        .faraddr TAB
        lda #<coef
        ldx #>coef
        jsr setsrc
        lda #64
        ldx #0
        jsr hcopy_to
        .faraddr COEF
        lda #<install
        ldx #>install
        jsr setsrc
        lda #<INSTALL_N
        ldx #>INSTALL_N
        jsr hcopy_to
        .faraddr INSTALL
        lda #<hook0
        ldx #>hook0
        jsr setsrc
        lda #<HOOK0_N
        ldx #>HOOK0_N
        jsr hcopy_to
        .faraddr SRC_LO
        lda #<hook0hi
        ldx #>hook0hi
        jsr setsrc
        lda #<HOOK0HI_N
        ldx #>HOOK0HI_N
        jsr hcopy_to
        .faraddr SRC_HI
        lda #<tbd
        ldx #>tbd
        jsr setsrc
        lda #<TBD_N
        ldx #>TBD_N
        ldy #^TBD
        jsr hcopy_to
        .faraddr TBD
        ; (pilot.s, the 2x rescued pilot, is a cartridge chunk of its own:
        ; car_boot.s copies it to bank 5, mkcar.py)

        ; --- VBXE path: the installer patches the game for the 2x layer
        lda #7
        jsr mark
        lda #1
        sta f:STUBFLAG
        jml GAMESTUB

; --- no VBXE: boot the plain 1x game. The stub copies the game from bank 2,
; patches the sector loops, and jumps to $3CDD. The CPU speed is not changed.
plain:
        lda #0
        sta VB_VCTL             ; overlay off if a VBXE is present but unusable
        lda #11
        jsr mark
        lda #0
        sta f:STUBFLAG
        jml GAMESTUB

; --- no hwd.s in bank $30 (its signature missing): no Antonia high linear RAM, so no unit was unpacked and the game cannot run.  hwd.s's
; stop screen in short (the mockup analysis/cockpit-redesign/mock14.py; the same display list at $0B00, screen at $0C00, the ROM font,
; hw.inc's colours, the same polled colour program): the title with its gradient, CPU 65C816 CHECK, RAM NONE MISSING / NO HIGH RAM in
; red, GAME CANNOT START; the other devices are not detected here (no hwd.s), so their rows stay empty.  Then halt (the colour program
; keeps running).  Native, M/X 8, DBR 0.
nohw:   lda #0
        sta $D400               ; DMACTL off while building
        tax
@c:     sta $0C00,x             ; the 15 x 20 screen ($0C00..$0D2B): spaces
        sta $0D00,x
        inx
        bne @c
@d:     lda nhdl,x              ; (X = 0)
        sta $0B00,x
        inx
        cpx #nhdl_n
        bne @d
        ldx #0
@t:     lda nhimg,x             ; lines 0..5: the title, the copyright, CPU, RAM
        sta $0C00,x
        inx
        cpx #6 * 20
        bne @t
        ldx #0
@f:     lda nhftr,x             ; line 14: the footer
        sta $0C00+14*20,x
        inx
        cpx #20
        bne @f
        lda #0
        ldx #$11
@g:     sta $D000,x             ; HPOSP0..GRAFM: no players / missiles
        dex
        bpl @g
        sta $D01B               ; PRIOR
        sta $D01D               ; GRACTL
        ldx #4
@k:     sta $D016,x             ; COLPF0..3, COLBK: black (the program sets the playfield colours every frame)
        dex
        bpl @k
        lda #$00
        sta $D402               ; DLISTL / DLISTH
        lda #$0B
        sta $D403
        lda #$E0
        sta $D409               ; CHBASE: the ROM font
        lda #$22
        sta $D400               ; normal playfield + display list DMA
; the colour program (as hwd.s prog): per frame, from the frame's top (VCOUNT < 17): nhev's first part (line 36), the title's
; gradient (one WSYNC + store per line 41..55), the rest; each nhev entry stored once VCOUNT reaches its (even) line / 2
@fr:    lda $D40B
        cmp #17
        bcs @fr
        ldy #0
        jsr nhrun
        lda #40 / 2
@gw:    cmp $D40B
        beq :+
        bcs @gw
:       ldx #1
:       lda nhgrad,x
        sta $D40A               ; WSYNC
        sta $D016               ; COLPF0: title line 40 + x
        inx
        cpx #16
        bne :-
        jsr nhrun
        bra @fr
nhrun:  lda nhev,y              ; the line; $FF = the end
        cmp #$FF
        beq @x
        lsr a
@w:     cmp $D40B
        beq :+
        bcs @w
:       ldx nhev+2,y            ; the register ($D0xx)
        lda nhev+1,y
        sta $D000,x
        iny
        iny
        iny
        bra nhrun
@x:     iny
        rts
nhev:   .byte 36, HWC_GR0, $16, 36, HWC_VAL, $17, 36, HWC_CHK, $18, 36, HWC_PINK, $19, $FF
        .byte 58, HWC_LAB, $16                                          ; the labels
        .byte 78, HWC_CHK, $18, 78, HWC_DET, $19, 88, HWC_DET, $19      ; CPU (lines 80 / 90)
        .byte 100, HWC_RED, $18, 100, HWC_DET, $19, 110, HWC_RED, $19   ; RAM (102 / 112): MISSING, the reason
        .byte 210, HWC_RED, $19, $FF                                    ; the footer (214)
nhgrad: .byte HWC_GR0, HWC_GR1, HWC_GR2, HWC_GR3, HWC_GR4, HWC_GR5, HWC_GR6, HWC_GR7
        .byte HWC_GR8, HWC_GR9, HWC_GR10, HWC_GR11, HWC_GR12, HWC_GR13, HWC_GR14, HWC_GR15
; ANTIC: hwd.s's dltab (4 x 8 blank, mode 7 title at line 40, mode 6 rows 22 lines apart, the footer at 214)
nhdl:   .byte $70, $70, $70, $70, $47, $00, $0C
        .byte $50, $06, $70, $10
        .repeat 5
        .byte $06, $10, $06, $30
        .endrepeat
        .byte $06, $10, $06, $50
        .byte $06
        .byte $41, $00, $0B
nhdl_n = * - nhdl
; mode 6 / 7 screen codes: ASCII $20..$5F - $20, the colour register (0..3) in bits 7-6
.macro NH6 str, col
        .repeat .strlen(str), i
        .byte (.strat(str, i) - $20) | ((col) << 6)
        .endrepeat
.endmacro
nhimg:  NH6 "RESCUE ON FRACTALUS!", 0
        NH6 " (C) 1985 LUCASFILM ", 3
        NH6 "CPU    ", 0
        NH6 "65C816  ", 1
        NH6 "CHECK", 2
        .res 20, 0
        NH6 "RAM    ", 0
        NH6 "NONE  ", 1
        NH6 "MISSING", 2
        NH6 "       NO HIGH RAM  ", 3
        .assert * - nhimg = 6 * 20, error, "nohw: 6 lines of 20"
nhftr:  NH6 " GAME CANNOT START  ", 3
        .assert * - nhftr = 20, error, "nohw: the footer: 20"
hwdsig: .byte "HWD1"

; --- numbered progress: flash the border A times (A = 1..). Only with
; -D MARKS: the flashes cost about 0.35 s each, ten seconds in all.
mark:   .ifdef MARKS
        sta mcnt
@f:     lda #$0E
        sta $D01A
        jsr dly
        lda #0
        sta $D01A
        jsr dly
        dec mcnt
        bne @f
        .endif
        rts
dly:    lda #8
@a:     ldx #0
@b:     ldy #0
@c:     dey
        bne @c
        dex
        bne @b
        dec a
        bne @a
        rts
mcnt:   .byte 0
xdlo:   .byte <(HR_DRXDL + HR_XP + 8), <(HR_APXDL0 + HR_XP + 8), <(HR_APXDL1 + HR_XP + 8)   ; the XDLs' ATT byte 1 of region 1
xdhi:   .byte >(HR_DRXDL + HR_XP + 8), >(HR_APXDL0 + HR_XP + 8), >(HR_APXDL1 + HR_XP + 8)  ; (SHIFT8: after the lead-in, HR_XP bytes)
xdoff:  .byte 0, $0A, $14       ; ... of regions 1..3 (the regions are $0A bytes apart)
xdval:  .byte $F2, $E2, $C2     ; ... with the ANTIC palette bits set to 3

; --- VRAM writer: vaddr (position from va, 24 bits), vput(A), vline(A):
; HR_W bytes of A. vput keeps A, X, Y.
vaddr:  lda va+1                ; 4K bank = address bits 12-19
        lsr a
        lsr a
        lsr a
        lsr a
        sta vbank
        lda va+2
        asl a
        asl a
        asl a
        asl a
        ora vbank
        sta vbank
        ora #$80
        sta VB_MBANK
        lda va
        sta voff
        lda va+1
        and #$0F
        ora #>WINDOW
        sta voff+1
        rts
vline:  ldy #<HR_W
        sty cnt
        ldy #>HR_W
        sty cnt+1
:       jsr vput
        dec cnt
        bne :-
        dec cnt+1
        bpl :-
        rts
vput:   sty vsave+1
        ldy #0
        sta (voff),y
        ldy vsave+1
        inc voff
        bne @r
        pha
        inc voff+1
        lda voff+1
        cmp #>WINDOW + $10
        bne @p
        lda #>WINDOW
        sta voff+1
        inc vbank
        lda vbank
        ora #$80
        sta VB_MBANK
@p:     pla
@r:     rts

; --- launch tube image (genhr.py tb_image): per line ky = |2y - 85| >> 1,
; per pixel kx = |2x - 335| >> 1 (left half kx 167..0, right half 0..167):
; side wall if kx >= smin[ky], else ceiling (top half) or floor; depth
; keys and lamp lanes from the tables; fog / glow dithered (Bayer 4x4).
tbgen:  lda #0
        sta tby
@line:  lda #<HR_TBBUF          ; va = buffer + line * 512
        sta va
        lda tby
        asl a
        clc
        adc #>HR_TBBUF
        sta va+1
        lda #^HR_TBBUF
        adc #0
        sta va+2
        jsr vaddr
        lda tby                 ; ky, top half
        sec
        sbc #43
        bcs @lo
        eor #$FF                ; -1 - (y - 43) = 42 - y
        ldx #1
        bne @k
@lo:    ldx #0
@k:     sta tbky
        stx tbtop
        tay
        lda tbl_smin,y
        sta tbsm
        lda tbl_ck,y
        sta tbck
        lda tbl_cf,y
        sta tbcf
        lda tbl_cp,y
        sta tbcp
        lda tbl_lc,y
        sta tblc
        lda tbl_lf0,y
        sta tblf0
        lda tbl_lf1,y
        sta tblf1
        lda tby
        and #3
        asl a
        asl a
        sta tbrow
        lda #1
        sta tbhalf
        ldx #167                ; left half
@left:  jsr tbpix
        dex
        cpx #$FF
        bne @left
        lda #0
        sta tbhalf
        ldx #0                  ; right half
@right: jsr tbpix
        inx
        cpx #168
        bne @right
        inc tby
        lda tby
        cmp #HR_PLINES               ; (as the flight view)
        beq :+
        jmp @line
:       rts

; one pixel at X = kx (tbhalf: left, x = 167 - kx; else x = 168 + kx):
; its palette index to VRAM (vput)
tbpix:  txa                     ; Bayer column: x & 3
        ldy tbhalf
        beq :+
        eor #$FF                ; left: x = 167 - kx -> x & 3 = (3 - kx) & 3
        clc
        adc #4
:       and #3
        ora tbrow
        tay
        lda tbl_bay,y
        sta tbb
        cpx tbsm
        bcc @cf
        lda tbl_ls,x            ; side wall
        cmp tbky
        beq @nol
        bcc @nol
        lda #1
        bne @sl
@nol:   lda #0
@sl:    sta tbln
        lda #2
        sta tbw
        lda tbl_sk,x
        sta tbkd
        lda tbl_sf,x
        sta tbf
        lda tbl_sp,x
        sta tbph
        jmp @idx
@cf:    lda tbck                ; ceiling / floor
        sta tbkd
        lda tbcf
        sta tbf
        lda tbcp
        sta tbph
        lda tbtop
        beq @fl
        lda #0
        sta tbw
        cpx tblc
        bcc @ln
        bcs @nl
@fl:    lda #1
        sta tbw
        cpx tblf0
        bcc @nl
        cpx tblf1
        bcs @nl
@ln:    lda #1
        bne @lns
@nl:    lda #0
@lns:   sta tbln
@idx:   lda tbkd
        cmp #2
        bne :+
        lda #255                ; the exit
        jmp vput
:       lda tbf                 ; f16 + b - 8
        clc
        adc tbb
        sec
        sbc #8
        bcs @pos
        lda #0                  ; negative: fog 0, or no glow
        ldy tbkd
        beq @fog
        lda #HR_TBNFOG - 1
        bne @grp
@pos:   lsr a
        lsr a
        lsr a
        lsr a
        ldy tbkd
        beq @fog
        cmp #4                  ; glow level
        bcc :+
        lda #3
:       clc
        adc #HR_TBGLOW
        jmp vput
@fog:   cmp #HR_TBNFOG
        bcc @grp
        lda #HR_TBNFOG - 1
@grp:   sta tbfog               ; group: lane 3 * HR_TBNFOG + fog, else wall * HR_TBNFOG + fog
        ldy tbln
        beq :+
        lda #3 * HR_TBNFOG
        bne @gadd
:       lda tbw
.if HR_TBNFOG <> 3
        .error "launcher: wall * HR_TBNFOG is written for 3 fog levels"
.endif
        sta tbtmp
        asl a
        clc
        adc tbtmp               ; wall * 3
@gadd:  clc
        adc tbfog
        asl a                   ; HR_TBBASE + group * 8 + phase
        asl a
        asl a
        clc
        adc tbph
        adc #HR_TBBASE
        jmp vput

; --- AH (cockpit v4, C3): the one-BCB list at HR_AHBCB that draws the aircraft symbol and the pitch marks (mode 1) over
; the window panel.s ahdraw copies from the baked images. hires.s starts it every frame (ah_ground sets ahp).
ahgen:
        lda #<HR_AHBCB
        sta va
        lda #>HR_AHBCB
        sta va+1
        lda #^HR_AHBCB
        sta va+2
        jsr vaddr
        ldx #0
@ay:    lda ah_symb,x
        jsr vput
        inx
        cpx #21
        bne @ay
        rts

ah_symb:
        .byte <HR_AHSYM, >HR_AHSYM, ^HR_AHSYM
        .byte <HR_STEP, >HR_STEP, 1
        .byte <(HR_DBIMG + HR_AHSYMY0 * HR_W + HR_AHSYMX0), >(HR_DBIMG + HR_AHSYMY0 * HR_W + HR_AHSYMX0), ^(HR_DBIMG + HR_AHSYMY0 * HR_W + HR_AHSYMX0)
        .byte <HR_W, >HR_W, 1
        .byte HR_AHSYMW - 1, 0, HR_AHSYMH - 1, $FF, 0, 0, 0, 0, $01

; --- bay doors opening: the XDLs k = 1..HR_DRKF - 1 from two templates by steps, then the tube-only ones (k = HR_DRKF..HR_DRNK) (genhr.py
; drx_check; step 4b, the whole view): k = 1 .. HR_DRKB - 1 from k = 1's (hrl_drx): per k the top door HR_DRTS (2) lines less from HR_DRTS rows
; lower, the tube HR_DRTS + HR_DRBS (4) lines more from HR_DRTS lines higher, the bottom door HR_DRBS (2) lines less; k = HR_DRKB ..
; HR_DRKF - 1 from k = HR_DRKB's (hrl_drx2, no bottom door): the top door as before, the tube HR_DRTS (2) lines more, from HR_DRTS lines higher
drxgen: lda #<HR_DRXDLS
        sta va
        lda #>HR_DRXDLS
        sta va+1
        lda #^HR_DRXDLS
        sta va+2
        lda #HR_DRKB - 1        ; k = 1 .. HR_DRKB - 1
        sta reps
        .if HR_DRTS <> 2 .or HR_DRBS <> 2
        .error "drxgen: written for the opening's steps 2 lines per k (both doors)"
        .endif
@x:     jsr drxput              ; XDL k from hrl_drx
        jsr drxtop
        clc                     ; the tube: + HR_DRTS + HR_DRBS = 4 lines
        lda hrl_drx+HR_DRXTUBE
        adc #4
        sta hrl_drx+HR_DRXTUBE
        jsr drxtub
        dec hrl_drx+HR_DRXBOT
        dec hrl_drx+HR_DRXBOT
        dec reps
        bne @x
        ; (the template array hrl_drx2 is copied to the working copy: its steps are applied in place)
        lda #HR_DRKF - HR_DRKB  ; k = HR_DRKB .. HR_DRKF - 1
        sta reps
@y:     jsr drxput2             ; XDL k from hrl_drx2
        jsr drxtop2
        clc
        lda hrl_drx2+HR_DRXTUBE
        adc #2
        sta hrl_drx2+HR_DRXTUBE
        jsr drxtub2
        dec reps
        bne @y
        lda #HR_DRNK - HR_DRKF + 1      ; the tube-only XDL (hrl_drxf), for k = HR_DRKF .. HR_DRNK
        sta reps
@f:     jsr vaddr
        ldx #0
:       lda hrl_drxf,x
        jsr vput
        inx
        cpx #72                 ; (genhr.py DR_XDLN)
        bne :-
        clc
        lda va
        adc #72
        sta va
        bcc :+
        inc va+1
:       dec reps
        bne @f
        rts

drxput: jsr vaddr
        ldx #0
:       lda hrl_drx,x
        jsr vput
        inx
        cpx #72                 ; (genhr.py DR_XDLN)
        bne :-
        clc                     ; the next one: + 72 (in one 64K bank)
        lda va
        adc #72
        sta va
        bcc :+
        inc va+1
:       rts

drxput2:
        jsr vaddr
        ldx #0
:       lda hrl_drx2,x
        jsr vput
        inx
        cpx #72
        bne :-
        clc
        lda va
        adc #72
        sta va
        bcc :+
        inc va+1
:       rts

; the top door: 2 lines less (the lines byte), its address + 2 * HR_W
drxtop: dec hrl_drx+HR_DRXTOP
        dec hrl_drx+HR_DRXTOP
        clc
        lda hrl_drx+HR_DRXTOP+1
        adc #<(2 * HR_W)
        sta hrl_drx+HR_DRXTOP+1
        lda hrl_drx+HR_DRXTOP+2
        adc #>(2 * HR_W)
        sta hrl_drx+HR_DRXTOP+2
        bcc :+
        inc hrl_drx+HR_DRXTOP+3
:       rts

; the tube's address - 2 * HR_STEP (a multiple of 256)
drxtub: sec
        lda hrl_drx+HR_DRXTUBE+2
        sbc #>(2 * HR_STEP)
        sta hrl_drx+HR_DRXTUBE+2
        bcs :+
        dec hrl_drx+HR_DRXTUBE+3
:       rts

drxtop2:
        dec hrl_drx2+HR_DRXTOP
        dec hrl_drx2+HR_DRXTOP
        clc
        lda hrl_drx2+HR_DRXTOP+1
        adc #<(2 * HR_W)
        sta hrl_drx2+HR_DRXTOP+1
        lda hrl_drx2+HR_DRXTOP+2
        adc #>(2 * HR_W)
        sta hrl_drx2+HR_DRXTOP+2
        bcc :+
        inc hrl_drx2+HR_DRXTOP+3
:       rts

drxtub2:
        sec
        lda hrl_drx2+HR_DRXTUBE+2
        sbc #>(2 * HR_STEP)
        sta hrl_drx2+HR_DRXTUBE+2
        bcs :+
        dec hrl_drx2+HR_DRXTUBE+3
:       rts

; --- the phase XDLs' black band over the old top area (genhr.py TOP_BLK):
; one line of HR_TOPBLKI, shown with step 0
topblk: lda #<HR_TOPBLK
        sta va
        lda #>HR_TOPBLK
        sta va+1
        lda #^HR_TOPBLK
        sta va+2
        jsr vaddr
        lda #<HR_W
        sta cnt
        lda #>HR_W
        sta cnt+1
@l:     lda #HR_TOPBLKI
        jsr vput
        lda cnt
        bne :+
        dec cnt+1
:       dec cnt
        lda cnt
        ora cnt+1
        bne @l
        rts

; --- the door work image (DR_BUF) prefilled with the pristine image (DR_BASE,
; linear RAM): its XDL shows the work image while the door phase slowly copies
; the image into it (hires.s dr_copy), so uninitialized VRAM would show. Boot
; only, so blocking (byte by byte through the MEMAC window).
drfill: lda #<HR_DRBUF
        sta va
        lda #>HR_DRBUF
        sta va+1
        lda #^HR_DRBUF
        sta va+2
        jsr vaddr
        lda #<HR_DRBASE
        sta ptr
        lda #>HR_DRBASE
        sta ptr+1
        lda #^HR_DRBASE
        sta ptr+2
        lda #<(HR_DRLINES * HR_W)
        sta cnt
        lda #>(HR_DRLINES * HR_W)
        sta cnt+1
        ldy #0
@l:     lda [ptr],y             ; (vput keeps Y = 0)
        jsr vput
        inc ptr
        bne :+
        inc ptr+1
        bne :+
        inc ptr+2
:       lda cnt
        bne :+
        dec cnt+1
:       dec cnt
        lda cnt
        ora cnt+1
        bne @l
        rts

; the HUD band image (build/hud.img: the compass strip, HUD_IMG with the score cells, the arcs' image FP_IMG, the blank DCR tally)
; from its linear home into VRAM. panel.s hdstep uploads it too (a 4K bank a VBI, only when the interrupted code has MEMAC A off),
; but hr_door stamps the arcs and the score from it onto the first bay's door (dr_bcbs) as soon as the door picture is copied,
; and the pilot brief copies that door once: if the upload came late, the power-on VRAM was stamped (garbage on the real machine
; at the left arc and the score's corner). Boot only, blocking, as drfill; hdstep later writes the same bytes again.
hudfill:
        lda #<HR_HUDVR
        sta va
        lda #>HR_HUDVR
        sta va+1
        lda #^HR_HUDVR
        sta va+2
        jsr vaddr
        lda #<HR_HUDSRC
        sta ptr
        lda #>HR_HUDSRC
        sta ptr+1
        lda #^HR_HUDSRC
        sta ptr+2
        lda #<HR_HUDLEN
        sta cnt
        lda #>HR_HUDLEN
        sta cnt+1
        ldy #0
@l:     lda [ptr],y             ; (vput keeps Y = 0)
        jsr vput
        inc ptr
        bne :+
        inc ptr+1
        bne :+
        inc ptr+2
:       lda cnt
        bne :+
        dec cnt+1
:       dec cnt
        lda cnt
        ora cnt+1
        bne @l
        rts

tby:    .byte 0                 ; tbgen: line, ky, top half, smin, ceiling /
tbky:   .byte 0                 ; floor keys and lanes, Bayer row, left half
tbtop:  .byte 0
tbsm:   .byte 0
tbck:   .byte 0
tbcf:   .byte 0
tbcp:   .byte 0
tblc:   .byte 0
tblf0:  .byte 0
tblf1:  .byte 0
tbrow:  .byte 0
tbhalf: .byte 0
tbb:    .byte 0                 ; tbpix: Bayer value, lane, wall, kind, f16,
tbln:   .byte 0                 ; phase, fog, temporary
tbw:    .byte 0
tbkd:   .byte 0
tbf:    .byte 0
tbph:   .byte 0
tbfog:  .byte 0
tbtmp:  .byte 0

getb:   ldy #0                  ; A = next byte at src
        lda (src),y
        inc src
        bne :+
        inc src+1
:       rts

; getl: as getb, safe with 16-bit index registers (no Y), flags from the byte
getl:   lda (src)
        inc src
        bne :+
        inc src+1
:       ora #0
        rts

; --- copy to high memory: setsrc (A/X = source), hcopy_to (A/X = length,
; followed by the 24-bit destination after the jsr)
setsrc: sta src
        stx src+1
        rts
hcopy_to:
        sta cnt
        stx cnt+1
        pla                     ; return address -> the destination
        sta tpl
        pla
        sta tpl+1
        ldy #1
        lda (tpl),y
        sta ptr
        iny
        lda (tpl),y
        sta ptr+1
        iny
        lda (tpl),y
        sta ptr+2
        lda tpl                 ; return after the 3 bytes
        clc
        adc #3
        sta tpl
        bcc :+
        inc tpl+1
:       lda tpl+1
        pha
        lda tpl
        pha
        ldy #0
@l:     lda cnt
        ora cnt+1
        beq @r
        lda (src),y
        sta [ptr],y
        iny
        bne :+
        inc src+1
        inc ptr+1
:       lda cnt
        bne :+
        dec cnt+1
:       dec cnt
        bra @l
@r:     rts

; --- diskless game copy: runs from bank 1, copies $02:0000 to $0000-$FFFF
; and enters the installer with the loader's stack/flags. The copy overwrites
; page 1, so it uses no stack after switching to native mode.
; Entered from the launcher in emulation mode with 8-bit registers.
        .a8
        .i8
gamestub:
        sei
        ; the game's own loader sequence ($BB70): PIA control + PORTB = $FF.
        ; The handover image is a game state with the OS/BASIC ROMs banked
        ; out; without this the under-ROM RAM ($C000-$FFFF) and the RAM at
        ; $A000-$BFFF are shadowed by ROM, and the $D301 byte in the image
        ; would re-enable BASIC in the middle of the copy.
        lda #$38
        sta $D303
        lda #$FF
        sta $D301
        lda #$3C
        sta $D303
        lda #$FF
        sta $D301
        clc
        xce
        rep #$10                ; X/Y 16-bit, A 8-bit (one byte per store)
        .a8
        .i16
        ldx #0
@c1:    lda f:$020000,x
        sta f:$000000,x
        inx
        cpx #$D000
        bne @c1
        ldx #$D800              ; skip the hardware page $D000-$D7FF
@c2:    lda f:$020000,x
        sta f:$000000,x
        inx
        bne @c2                 ; through $FFFF, then wraps to 0
        sep #$10
        .i8
        sec
        xce
        ; the OS's own VBI vectors (SYSVBV $E45F, XITVBV $E462: the same in
        ; every XL OS): the image holds those of the OS it was captured
        ; under ($C0CE / $C10B), which point into the middle of other code
        ; in other OS builds (AltirraOS 4.40, XLOS816A). A VBI before the
        ; game installs its own ran there (hook0 chains to VVBLKI): a hang
        ; that depended on the boot's timing.
        lda #$5F
        sta f:$000222
        lda #$E4
        sta f:$000223
        lda #$62
        sta f:$000224
        lda #$E4
        sta f:$000225
        ; Rapidus R3: the other OS vectors the image holds (IRQ / BRK / serial / timer / the 65C816 OS's native and COP ones, hw.inc
        ; OSV) are XLOS816A's too: the running OS's, saved by the launcher at boot, go over them, still with I set (sei above),
        ; before the installer / the plain path below clear I and the game first takes an IRQ.  Under XLOS816A: the same bytes.
        ldx #OSV_N1-1
@ov1:   lda f:OSV,x
        sta f:OSV_A1,x
        dex
        bpl @ov1
        ldx #OSV_N2-1
@ov2:   lda f:OSV+OSV_N1,x
        sta f:OSV_A2,x
        dex
        bpl @ov2
        ldx #OSV_N3-1
@ov3:   lda f:OSV+OSV_N1+OSV_N2,x
        sta f:OSV_A3,x
        dex
        bpl @ov3
        lda #$80                ; SIDE2: keep the cartridge ROM off
        sta $D5E4
        .ifdef MARKS
        lda #8
        jsl GAMESTUB + (gflash - gamestub)
        .endif
        ldx #$F9
        txs
        jsl DISKRD             ; patch the game's $0406/$BB86 sector loops
        .ifdef MARKS
        lda #9
        jsl GAMESTUB + (gflash - gamestub)
        .endif
        lda f:STUBFLAG
        bne @vbxe
        .ifdef MARKS
        lda #11
        jsl GAMESTUB + (gflash - gamestub)
        .endif
        lda #0                 ; plain 1x: the loader's RTI frame had P = 0
        pha
        plp
        ldx #0
        jml $003CDD
@vbxe:
        .ifdef BOOTDIAG
        lda #$4A                ; pink: entering the installer
        .else
        lda #$00
        .endif
        sta $D01A
        lda #$36                ; installer entry (it sets P = 0 itself)
        pha
        plp
        jml $019000

; gamestub's own flash routine: position independent (relative BSR only)
gflash: pha
@gf:    lda #$0E
        sta $D01A
        jsl GAMESTUB + (gdly - gamestub)
        lda #0
        sta $D01A
        jsl GAMESTUB + (gdly - gamestub)
        pla
        dec a
        pha
        bne @gf
        pla
        rtl
gdly:   lda #8
@ga:    ldx #0
@gb:    ldy #0
@gc:    dey
        bne @gc
        dex
        bne @gb
        dec a
        bne @ga
        rtl
gamestub_n = * - gamestub
        .assert gamestub_n <= STUBFLAG - GAMESTUB, error, "gamestub reaches STUBFLAG"

        .include "build/hrvram.inc"
        .include "build/hrlaunch.inc"
hrvram: .incbin "build/hrvram.bin"
        ; read while the MEMAC window at $7000 is on: must stay below it; the
        ; rest is only copied with the window off
        .assert * <= $7000, error, "launcher code and VRAM data reach $7000"
tab:    .incbin "build/tab.bin"
coef:   .incbin "build/coef.bin"
install: .incbin "build/installer_hr.bin"
INSTALL_N = * - install
; hook0 and tbd address the VBXE: the $D7 launcher (build/d7/) carries their $D7 assemblies, so mkreloc.py's diff of the two
; launchers lists their bytes here; hwd.s patches these copies before the launcher copies them to bank 1 (below)
        .if VBPAGE = $D7
hook0:  .incbin "build/d7/hook0.bin"
HOOK0_N = * - hook0
hook0hi: .incbin "build/d7/hook0.bin.hi"
HOOK0HI_N = * - hook0hi
        .else
hook0:  .incbin "build/hook0.bin"
HOOK0_N = * - hook0
hook0hi: .incbin "build/hook0.bin.hi"
HOOK0HI_N = * - hook0hi
        .endif
diskr:  .incbin "build/disk_side.bin"
diskr_n = * - diskr
        .if VBPAGE = $D7
tbd:    .incbin "build/d7/tbd.bin"
        .else
tbd:    .incbin "build/tbd.bin"
        .endif
TBD_N = * - tbd

        .ifdef DISKTEST
; ---------------------------------------------------------------------------
; Disk feasibility test (build with -D DISKTEST=1: status + read sector 1;
; -D DISKTEST=2: also write a pattern to sector 720, read it back, compare;
; only ever use a scratch image/disk for =2).
;
; Self-contained polled SIO at the POKEY/PIA hardware (the OS' SIOV/DSKINV is
; not used: the diagnostic cart is entered before the OS init, so VSERIN/
; VSEROR/VSEROC, the VBI and its timeout timers (CDTMV) are not set up).
; 19200 baud, serial clock = AUDCTL $28 (ch3 1.79 MHz, ch3+4 joined), AUDF3/4 =
; $28/$00 (the OS' standard-speed values); SKCTL $23 transmit / $13 receive;
; the command line is PIA CB2 (PBCTL $D303: $34 low = asserted, $3C high).
; IRQST is polled with the matching IRQEN bit set while the CPU's I flag
; stays set (no IRQ is ever taken); POKEY is put back at the end.
;
; Result block at $01:EF00 (bank 1 free area, nothing of the game writes it):
;   +0,+1 'D','T'   +2 DISKTEST value   +3 colour: 0 green, 1 yellow, 2 red
;   +4 status cmd error   +5 read s1 error   +6 write s720 error ($FF = n/a)
;   +7 read-back error ($FF n/a)   +8 compare: 0 same, 1 differ, $FF n/a
;   +9 last ACK byte seen ($41 ACK, $4E NAK, 0 none)   +10 last COMPLETE byte ($43 C)
;   +$10..$13 drive status bytes (S)   +$18..$1F first 8 bytes of sector 1
; error codes: 0 ok, 1 no ACK (timeout), 2 ACK was not $41, 3 no COMPLETE,
; 4 COMPLETE was not 'C', 5 data timeout, 6 checksum, 7 transmit timeout.
; Bank 1 $EF00 survives the game's 64K copy to bank 0 (the RAM disk is in
; banks 3/4, hires.bin is at $A000-$CFFF, the bg lists at $F000).
; ---------------------------------------------------------------------------
SKCTLW   = $D20F
SKREST   = $D20A
SEROUT   = $D20D
SERIN    = $D20D
IRQEN    = $D20E
IRQST    = $D20E
STIMER   = $D209
AUDF3    = $D204
AUDF4    = $D206
AUDC3    = $D205
AUDC4    = $D207
AUDCTLW  = $D208
PBCTL    = $D303
COLBK    = $D01A
VCOUNT   = $D40B

DT_RES   = $01EF00
dt_rd    = $0800                ; 128-byte read buffer (scratch RAM, the game overwrites it later)
dt_wr    = $0880                ; 128-byte test pattern
dt_r     = $0900                ; local result block, copied to DT_RES at the end
AUDF2    = $D202
AUDC2    = $D203
dt_var   = $0A00                ; command-frame timing: 1 = B (the default of DISKTEST=1/2); DISKTEST=3 rotates 0 A (the old timing), 1 B, 2 C
dt_tmo   = $E0                  ; 2: timeout in scanlines
dt_vc    = $E2                  ; last VCOUNT
dt_bp    = $E3                  ; 2: tx / rx buffer pointer
dt_bn    = $E5                  ; byte count
dt_cs    = $E6                  ; checksum
dt_wm    = $E7                  ; IRQST mask to wait for
dt_cf    = $E8                  ; 4: command frame dev, cmd, aux1, aux2
dt_try   = $EC                  ; 4: try count, scratch for dt_ans
dt_sv    = $F0                  ; 2: saved destination pointer

; one-tick-per-15.6 us loop: X x (clear the timer 2 latch, wait for the next underflow of channel 2); timer 2 is started once (STIMER at the start of disktest / disktest3)
dt_t64:
        lda #0
        sta IRQEN
        lda #2
        sta IRQEN
        ldy #0
@p:     lda IRQST
        and #2
        beq @g
        dey
        bne @p
@g:     dex
        bne dt_t64
        rts

disktest:
        php
        sei
        lda #$28                ; 19200 baud serial clock
        sta AUDCTLW
        sta AUDF3
        lda #0
        sta AUDF4
        sta AUDC3               ; volume 0: silent
        sta AUDC4
        sta AUDF2               ; channel 2 = the 15.6 us timer of dt_t64
        sta AUDC2
        sta STIMER
        lda #1
        sta dt_var              ; variant B timing
        lda #$3C
        sta PBCTL               ; command line deasserted
        ; clear the local result block
        ldx #$3F
        lda #0
@z:     sta dt_r,x
        dex
        bpl @z
        lda #'D'
        sta dt_r
        lda #'T'
        sta dt_r+1
        lda #DISKTEST
        sta dt_r+2
        lda #$FF
        sta dt_r+6
        sta dt_r+7
        sta dt_r+8
        lda #2                  ; assume red until the status command works
        sta dt_r+3

        ; 1. status
        lda #$53
        ldx #0
        ldy #0
        jsr dt_setcf
        lda #4
        sta dt_bn
        lda #<(dt_r+$10)
        sta dt_bp
        lda #>(dt_r+$10)
        sta dt_bp+1
        jsr dt_rdcmd
        sta dt_r+4
        beq @st_ok
        cmp #3                  ; ACK seen but no/odd completion: a device is there
        bcc @red
        jmp @yellow
@red:   jmp @done               ; no ACK / NAK: no drive or no disk -> red
@st_ok: lda #1
        sta dt_r+3              ; yellow until the read works

        ; 2. read sector 1
        lda #$52
        ldx #1
        ldy #0
        jsr dt_setcf
        lda #128
        sta dt_bn
        lda #<dt_rd
        sta dt_bp
        lda #>dt_rd
        sta dt_bp+1
        jsr dt_rdcmd
        sta dt_r+5
        beq :+
        jmp @yellow
:
        ldx #7
@c1:    lda dt_rd,x
        sta dt_r+$18,x
        dex
        bpl @c1
        .if DISKTEST = 2
        ; 3. write the pattern to sector 720, read it back, compare
        ldy #0
@pt:    tya
        eor #$A5
        sta dt_wr,y
        iny
        cpy #128
        bne @pt
        lda #$57                ; 'W': write with verify
        ldx #<720
        ldy #>720
        jsr dt_setcf
        jsr dt_wrcmd
        sta dt_r+6
        beq :+
        jmp @yellow
:
        lda #$52
        ldx #<720
        ldy #>720
        jsr dt_setcf
        lda #128
        sta dt_bn
        lda #<dt_rd
        sta dt_bp
        lda #>dt_rd
        sta dt_bp+1
        jsr dt_rdcmd
        sta dt_r+7
        beq :+
        jmp @yellow
:
        lda #0
        sta dt_r+8
        ldy #127
@cp:    lda dt_rd,y
        cmp dt_wr,y
        beq :+
        lda #1
        sta dt_r+8
:       dey
        bpl @cp
        lda dt_r+8
        beq :+
        jmp @yellow
:
        .endif
        lda #0                  ; everything worked: green
        sta dt_r+3
        beq @done
@yellow:
        lda #1
        sta dt_r+3
@done:
        ; copy the result block to bank 1
        ldx #$3F
@cr:    lda dt_r,x
        sta f:DT_RES,x
        dex
        bpl @cr
        ; show it: background colour for ~2 s
        ldx dt_r+3
        lda dt_cols,x
        sta COLBK
        lda #<31500
        sta dt_tmo
        lda #>31500
        sta dt_tmo+1
@hold:  jsr dt_tick
        bcc @hold
        lda #0
        sta COLBK
        ; POKEY / PIA back as the launcher had them
        sta IRQEN
        sta AUDCTLW
        sta AUDF2
        sta AUDF3
        sta AUDF4
        lda #$03
        sta SKCTLW
        lda #$FF
        sta SKREST
        plp
        rts
dt_cols: .byte $C6, $1E, $34    ; green, yellow, red

; set the command frame: device $31, A = command, X/Y = aux1/aux2
dt_setcf:
        sta dt_cf+1
        stx dt_cf+2
        sty dt_cf+3
        lda #$31
        sta dt_cf
        rts

; scanline timer: decrement dt_tmo once per new VCOUNT; C set when it ran out
dt_tick:
        lda VCOUNT
        cmp dt_vc
        beq @no
        sta dt_vc
        lda dt_tmo
        ora dt_tmo+1
        beq @exp
        lda dt_tmo
        bne @d
        dec dt_tmo+1
@d:     dec dt_tmo
@no:    clc
        rts
@exp:   sec
        rts

; wait A scanlines
dt_dly: sta dt_tmo
        lda #0
        sta dt_tmo+1
@l:     jsr dt_tick
        bcc @l
        rts

; wait until IRQST bit(s) in A read 0 (pending), timeout in dt_tmo; C = timeout
dt_wait:
        sta dt_wm
@l:     lda IRQST
        and dt_wm
        beq @ok
        jsr dt_tick
        bcc @l
        rts                     ; C set
@ok:    clc
        rts

; same, with the short per-byte timeout (64 lines = 4 ms, a byte is 0.5 ms)
dt_waitq:
        pha
        lda #64
        sta dt_tmo
        lda #0
        sta dt_tmo+1
        pla
        bra dt_wait

; transmit dt_bn bytes from (dt_bp) plus the checksum; C set = error (never
; here: kept for the callers). One byte at a time, paced by the scanline
; counter: a byte is 10 bits = 525 us at 19040 baud, so 10 lines (>= 635 us)
; after the write it is certainly out. The IRQST flags are not used for the
; transmit side: Altirra keeps "output needed" set after a SEROUT write (the
; bytes after the first were overrun) and shows "output complete" at once
; after an IRQEN reset, so neither can be trusted across emulator and hardware.
dt_tx:
        lda #$23
        sta SKCTLW
        sta SKREST
        lda #0
        sta dt_cs
        tay
        .if DISKTEST = 3
        lda dt_var
        cmp #2
        bne @b
        jmp dt_txc              ; variant C: IRQST bit 4 paces every byte
        .endif
@b:     lda (dt_bp),y
        sta SEROUT
        clc
        adc dt_cs
        adc #0                  ; end-around carry
        sta dt_cs
        lda #10
        jsr dt_dly
        iny
        cpy dt_bn
        bne @b
        lda dt_cs
        sta SEROUT
        lda dt_var
        beq @a
        ldx #81                 ; variant B (the SUBCART answered ACK only with this timing, DISKTEST=3 on the real machine): 81 x 15.6 us =
        jsr dt_t64              ; 1.27 ms after the write = the checksum's own 0.52 ms + 0.75 ms (SIO t1 650 - 950 us after the stop bit)
        clc
        rts
@a:     lda #10
        jsr dt_dly
        clc
        rts

; arm the receiver
dt_rxon:
        lda #$13
        sta SKCTLW
        sta SKREST
dt_rxre:
        lda #0
        sta IRQEN
        lda #$20
        sta IRQEN               ; serial input ready
        rts

; receive one byte, timeout in dt_tmo; C set = timeout, else A = byte
dt_rx:  lda #$20
        jsr dt_wait
        bcs @r
        lda SERIN
        pha
        jsr dt_rxre             ; reset the latch
        pla
        clc
@r:     rts

; wait for a one-byte answer: A = timeout hi, X = timeout lo...
; dt_ans: dt_tmo set by the caller, A = expected byte, X = error if absent,
; Y = error if different; stores the byte in dt_r+9 (ACK) / +10 (COMPLETE)
; returns A = error (0 ok)
dt_ans:
        pha
        stx dt_try+1            ; (dt_try+1/+2 scratch: the two error codes)
        sty dt_try+2
        jsr dt_rx
        bcc @g
        pla
        lda dt_try+1
        rts
@g:     ldx dt_try+3            ; where to log the byte (0 = ACK, 1 = COMPLETE)
        sta dt_r+9,x
        sta dt_tmo              ; (clobbered anyway) keep the byte
        pla
        cmp dt_tmo
        beq @ok
        lda dt_try+2
        rts
@ok:    lda #0
        rts

; command frame + ACK. returns A = error
dt_frame:
        lda #$34
        sta PBCTL               ; command line asserted
        lda #16
        jsr dt_dly              ; ~1 ms before the first byte
        lda dt_bn               ; the callers' data count and buffer pointer
        pha                     ; survive the command frame
        lda dt_bp
        pha
        lda dt_bp+1
        pha
        lda #<dt_cf
        sta dt_bp
        lda #>dt_cf
        sta dt_bp+1
        lda #4
        sta dt_bn
        jsr dt_tx
        pla
        sta dt_bp+1
        pla
        sta dt_bp
        pla
        sta dt_bn
        bcs @txe
        lda dt_var
        bne @nodly              ; variants B / C: dt_tx already waited 0.75 ms after the checksum's stop bit
        lda #16
        jsr dt_dly              ; ~1 ms before releasing the line (nominal; really 16 ticks = 2 ms)
@nodly: jsr dt_rxon
        .if DISKTEST = 3
        lda SKSTAT
        sta dt3_sk0             ; SKSTAT at the release
        .endif
        lda #$3C
        sta PBCTL               ; command line released
        lda #<2000              ; ACK within ~127 ms (real: 16 ms max)
        sta dt_tmo
        lda #>2000
        sta dt_tmo+1
        lda #0
        sta dt_try+3
        lda #$41
        ldx #1
        ldy #2
        .if DISKTEST = 3
        jsr dt_ans
        sta dt3_t
        lda IRQST
        sta dt3_irq             ; raw IRQST / SKSTAT after the ACK stage (also when nothing came)
        lda SKSTAT
        sta dt3_sk
        lda dt3_t
        rts
        .else
        jmp dt_ans
        .endif
@txe:   lda #$3C
        sta PBCTL
        lda #7
        rts

; read-type command (status 'S' 4 bytes, read 'R' 128 bytes): dt_cf set,
; dt_bn = data bytes, (dt_bp) = destination. A = error (0 ok); 2 tries
dt_rdcmd:
        lda dt_bp
        sta dt_sv
        lda dt_bp+1
        sta dt_sv+1
        lda #2
        sta dt_try
@try:   lda dt_sv
        sta dt_bp
        lda dt_sv+1
        sta dt_bp+1
        jsr dt_rdone
        beq @out
        dec dt_try              ; (dec leaves A: the error)
        bne @try
        ora #0                  ; error from the last try, flags set
@out:   rts

dt_rdone:
        jsr dt_frame
        bne @r
        lda #<30000             ; COMPLETE within ~1.9 s (spin-up on a real drive)
        sta dt_tmo
        lda #>30000
        sta dt_tmo+1
        lda #1
        sta dt_try+3
        lda #$43
        ldx #3
        ldy #4
        jsr dt_ans
        bne @r
        lda #0
        sta dt_cs
        tay
@d:     lda #<2000
        sta dt_tmo
        lda #>2000
        sta dt_tmo+1
        jsr dt_rx
        bcs @to
        sta (dt_bp),y
        clc
        adc dt_cs
        adc #0
        sta dt_cs
        iny
        cpy dt_bn
        bne @d
        lda #<2000
        sta dt_tmo
        lda #>2000
        sta dt_tmo+1
        jsr dt_rx
        bcs @to
        cmp dt_cs
        beq @r0
        lda #6
        rts
@to:    lda #5
        rts
@r0:    lda #0
@r:     rts

; write command 'W': dt_cf set, data = dt_wr (128). A = error (0 ok); 2 tries
dt_wrcmd:
        lda #2
        sta dt_try
@try:   jsr dt_wrone
        beq @out
        dec dt_try
        bne @try
        ora #0
@out:   rts

dt_wrone:
        lda #128
        sta dt_bn
        jsr dt_frame
        bne @r
        lda #16
        jsr dt_dly
        lda #<dt_wr
        sta dt_bp
        lda #>dt_wr
        sta dt_bp+1
        lda #128
        sta dt_bn
        jsr dt_tx
        bcc @t
        lda #7
        rts
@t:     jsr dt_rxon             ; ACK of the data frame
        lda #<6000
        sta dt_tmo
        lda #>6000
        sta dt_tmo+1
        lda #0
        sta dt_try+3
        lda #$41
        ldx #1
        ldy #2
        jsr dt_ans
        bne @r
        lda #<30000             ; COMPLETE (write + verify)
        sta dt_tmo
        lda #>30000
        sta dt_tmo+1
        lda #1
        sta dt_try+3
        lda #$43
        ldx #3
        ldy #4
        jmp dt_ans
@r:     rts
        

        .if DISKTEST = 3
; ---------------------------------------------------------------------------
; DISKTEST=3: on-screen SIO diagnostic (read-only: only 'S' and 'R' sector 1 are ever sent).
;
; Why: on the real machine (SUBCART SIO emulator, an empty DOS 2.0 ATR as D1:) disktest1 / 2 showed red, which lumps "no ACK" (error 1: the
; bus is silent) with "NAK" (error 2: the device rejects our frame).  This build shows every number as text and repeats the test ~30 times
; (about one a second, 3 timing variants in rotation), so the SUBCART settings can be changed while it runs; at the end the last screen
; stays until a key / fire / START is pressed, then the boot goes on.
;
; Screen: ANTIC mode 2 (40 x 24, ROM character set).  Facts (docs/kb/04-antic-graphics.md): display list = 3 x $70 (24 blank lines), $42 + screen
; address (mode 2 with LMS), 23 x $02, $41 + list address (JVB); DMACTL $D400 = $22 (standard playfield + list DMA); CHBASE $D409 = $E0 (the ROM
; set at $E000: the launcher runs with the OS ROM mapped, PORTB is only written at the end of the launcher, $D301); mode 2 uses screen codes:
; ASCII $20..$5F minus $20.  COLPF2 = background, COLPF1 = text luminance, same hue (GTIA text modes).
; DL at $0B00, screen at $0C00 (inside one 4K block); the SIO buffers $0800..$09FF (above) and the state block $0A00.
;
; Timing variants (dt_var), shown on screen:
;   A  the current disktest timing: bytes of the command frame 10 VCOUNT ticks (1.29 ms) apart, ~2 ms (16 ticks) + 1.29 ms after the checksum
;      before the line goes high (the SIO standard is 650 - 950 us after the checksum's stop bit: t1 of the SIO timing table; that table is
;      NOT in docs/kb or docs/_sources: the value is from the coordinator's brief)
;   B  the line is released ~0.75 ms after the checksum's stop bit: after the SEROUT write of the checksum the CPU waits 81 x 15.6 us (POKEY
;      channel 2, AUDF2 = 0, 64 kHz clock: one underflow = (AUDF2 + 1) / 63921 s = 15.6 us, polled through IRQST bit 1 with IRQEN bit 1: kb/06
;      "SIO and IRQ"; 63921 Hz is the 64 kHz clock, kb/06) = 1.27 ms = the byte's own 10 bits at 19200 baud (0.52 ms) + 0.75 ms.  STIMER is
;      NOT written during the frame: it would restart the baud-rate counters of channels 3 + 4 mid-byte.  (Receiver armed first, as in A.)
;   C  as B, and every byte of the command frame waits for IRQST bit 4 "serial output data needed" (kb/06) instead of the 10-tick delay: the
;      bytes go out back to back, as the OS does; after the checksum the output-complete bit 3 is awaited (timeout 2.6 ms), then 48 x 15.6 us = 0.75 ms.
; The receiver (SKCTL $13, IRQEN $20) is armed before the command line goes high in all three variants.  SKCTL values: $23 transmit, $13 receive
; are the OS's (Mapping the Atari: SSKCTL $0232 is initialised to $13; bits 4-6 = serial mode).  Setup here: SKCTL 0 then 3 (kb/06: the reset
; sequence; the launcher wrote 3 already), PBCTL = $3C (CB2 high = command line idle; PIA CRB, the launcher set it), VCOUNT is checked to tick.
; ---------------------------------------------------------------------------
SKSTAT   = $D20F
DMACTL   = $D400
DLISTL   = $D402
CHBASE   = $D409
COLPF1   = $D017
COLPF2   = $D018
TRIG0    = $D010
CONSOLR  = $D01F
D3_DL    = $0B00
D3_SCR   = $0C00
d3_att   = $0A01                ; attempt number 1..D3_RUNS
d3_s_st  = $0A02                ; status 'S': +0 error, +1 first byte after the frame, +2 COMPLETE byte, +3 IRQST, +4 SKSTAT, +5 SKSTAT at release
d3_stat  = $0A08                ; its 4 bytes
d3_s_rd  = $0A0C                ; read 'R' sector 1, same layout
d3_data  = $0A12                ; its first 8 bytes
d3_sum   = $0A20                ; per variant (A, B, C) x (S, R): the last error + 1 (0 = not run yet)
d3_vc0   = $0A28                ; VCOUNT sample 1 / 2 / ticks seen
d3_vc1   = $0A29
d3_pb    = $0A2A
d3_none  = $0A2B                ; attempts without any byte at all
dt3_sk0  = $0A30
dt3_irq  = $0A31
dt3_sk   = $0A32
dt3_t    = $0A33
d3_p     = $F4                  ; 2: screen cursor
d3_ra    = $F6                  ; 2: inline string pointer
d3_bp    = $FA                  ; 2: a result block
d3_tx    = $F8
d3_tmp   = $F9
D3_RUNS  = 30

; variant C's transmit: bit 4 (output needed) paces the bytes
dt_txc:
        lda #$10
        sta IRQEN               ; IRQST bit 4 visible
@b:     lda #10
        sta dt_tmo
        lda #0
        sta dt_tmo+1
        lda #$10
        jsr dt_wait             ; (a timeout lets the byte go anyway)
        lda (dt_bp),y
        sta SEROUT
        clc
        adc dt_cs
        adc #0
        sta dt_cs
        iny
        cpy dt_bn
        bne @b
        lda #0
        sta IRQEN
        lda #$18
        sta IRQEN               ; a fresh output-complete latch
        lda #10
        sta dt_tmo
        lda #0
        sta dt_tmo+1
        lda #$10
        jsr dt_wait
        lda dt_cs
        sta SEROUT
        lda #20
        sta dt_tmo
        lda #0
        sta dt_tmo+1
        lda #$08
        jsr dt_wait             ; bit 3: the checksum is out (timeout 2.6 ms)
        ldx #48                 ; + 0.75 ms
        jsr dt_t64
        clc
        rts

; ---- text output (inline strings: jsr d3_s / .byte "TEXT", 0)
d3_ch:  stx d3_tx
        sec
        sbc #$20                ; ASCII $20..$5F -> screen code
        ldx #0
        sta (d3_p,x)
        ldx d3_tx
        inc d3_p
        bne :+
        inc d3_p+1
:       rts

d3_s:   pla
        sta d3_ra
        pla
        sta d3_ra+1
        ldy #1
@l:     lda (d3_ra),y
        beq @e
        jsr d3_ch
        iny
        bne @l
@e:     tya
        clc
        adc d3_ra
        sta d3_ra
        bcc :+
        inc d3_ra+1
:       lda d3_ra+1
        pha
        lda d3_ra
        pha
        rts

d3_nib: and #$0F
        cmp #10
        bcc :+
        adc #6                  ; (carry set: +7)
:       adc #'0'
        jmp d3_ch
d3_hex: pha                     ; A as two hex digits
        lsr a
        lsr a
        lsr a
        lsr a
        jsr d3_nib
        pla
        jmp d3_nib
d3_hexs: lda #'$'               ; "$xx"
        jsr d3_ch
        lda d3_tmp
        jmp d3_hex
d3_dec: ldx #'0'                ; A (0..99) as two digits
@t:     cmp #10
        bcc @o
        sbc #10                 ; (carry set from cmp)
        inx
        bne @t
@o:     pha
        txa
        jsr d3_ch
        pla
        clc
        adc #'0'
        jmp d3_ch

; cursor to row X, column Y
d3_at:  lda d3_rl,x
        sta d3_p
        lda d3_rh,x
        sta d3_p+1
        tya
        clc
        adc d3_p
        sta d3_p
        bcc :+
        inc d3_p+1
:       rts
d3_rl:  .repeat 24, r
        .byte <(D3_SCR + 40 * r)
        .endrepeat
d3_rh:  .repeat 24, r
        .byte >(D3_SCR + 40 * r)
        .endrepeat
; clear row X
d3_clr: ldy #0
        jsr d3_at
        ldy #0
        lda #0
@l:     sta (d3_p),y
        iny
        cpy #40
        bne @l
        rts

; ---- the screen
d3_init:
        lda #0
        sta DMACTL
        ldx #0                  ; clear the screen (24 x 40 = 960 bytes, from D3_SCR)
        lda #0
@c:     sta D3_SCR,x
        sta D3_SCR+$100,x
        sta D3_SCR+$200,x
        sta D3_SCR+$300,x
        inx
        bne @c
        ldx #0                  ; the display list
        lda #$70
        sta D3_DL
        sta D3_DL+1
        sta D3_DL+2
        lda #$42
        sta D3_DL+3
        lda #<D3_SCR
        sta D3_DL+4
        lda #>D3_SCR
        sta D3_DL+5
        lda #$02
        ldx #23
@d:     sta D3_DL+5,x
        dex
        bne @d                  ; (D3_DL+6 .. +28: 23 x $02)
        lda #$41
        sta D3_DL+29
        lda #<D3_DL
        sta D3_DL+30
        lda #>D3_DL
        sta D3_DL+31
        lda #<D3_DL
        sta DLISTL
        lda #>D3_DL
        sta DLISTL+1
        lda #$E0
        sta CHBASE
        lda #0
        sta $D01B               ; PRIOR
        sta $D01D               ; GRACTL
        lda #$0E
        sta COLPF1
        lda #$84
        sta COLPF2
        sta COLBK
        lda #$22
        sta DMACTL
        rts

disktest3:
        php
        sei
        jsr d3_init
        lda #0                  ; POKEY: the reset sequence (kb/06), the 19200 baud clock, channel 2 as the 15.6 us timer
        sta SKCTLW
        lda #$03
        sta SKCTLW
        lda #$28
        sta AUDCTLW
        sta AUDF3
        lda #0
        sta AUDF4
        sta AUDF2               ; underflow every 15.6 us (64 kHz clock)
        sta AUDC2
        sta AUDC3
        sta AUDC4
        sta STIMER
        lda #$3C
        sta PBCTL               ; command line deasserted
        lda #$FF
        sta SKREST
        lda PBCTL
        sta d3_pb               ; (PIA CRB as read)
        lda VCOUNT              ; does VCOUNT tick (before the OS init)?
        sta d3_vc0
        ldx #0
        ldy #0
@v:     dey
        bne @v
        dex
        bne @v
        lda VCOUNT
        sta d3_vc1
        ldx #5
        lda #0
@z:     sta d3_sum,x
        dex
        bpl @z
        sta d3_none
        sta d3_att
@run:   inc d3_att
        lda d3_att              ; variant = (attempt - 1) mod 3
        sec
        sbc #1
@m:     cmp #3
        bcc @mv
        sbc #3
        bne @m
@mv:    sta dt_var
        jsr d3_show             ; (shows RUNNING: the previous results stay until the attempt is done)
        jsr d3_attempt
        jsr d3_show
        lda #<5500              ; ~0.7 s of looking time
        sta dt_tmo
        lda #>5500
        sta dt_tmo+1
@w:     jsr dt_tick
        bcc @w
        lda d3_att
        cmp #D3_RUNS
        bcc @run
        ; done: the last screen stays until a key / fire / START
        ldx #22
        jsr d3_clr
        ldx #22
        ldy #0
        jsr d3_at
        jsr d3_s
        .byte "DONE. PRESS A KEY / FIRE / START", 0
@k:     lda SKSTAT
        and #$04
        beq @go                 ; key down (bit 2 = 0)
        lda TRIG0
        beq @go
        lda CONSOLR
        and #1
        beq @go
        bne @k
@go:    lda #0
        sta DMACTL
        sta COLBK
        sta COLPF2
        sta IRQEN
        sta AUDCTLW
        sta AUDF2
        sta AUDF3
        sta AUDF4
        lda #$03
        sta SKCTLW
        lda #$FF
        sta SKREST
        plp
        rts

; one attempt: status 'S', then read sector 1 'R' (single try each, no retries)
d3_attempt:
        ldx #5
        lda #0
@c:     sta d3_s_st,x
        sta d3_s_rd,x
        dex
        bpl @c
        ldx #3
@c2:    sta d3_stat,x
        dex
        bpl @c2
        ldx #7
@c3:    sta d3_data,x
        sta dt_rd,x
        dex
        bpl @c3
        sta dt_r+9
        sta dt_r+10
        ; status
        lda #$53
        ldx #0
        ldy #0
        jsr dt_setcf
        lda #4
        sta dt_bn
        lda #<d3_stat
        sta dt_bp
        lda #>d3_stat
        sta dt_bp+1
        jsr dt_rdone
        sta d3_s_st
        lda dt_r+9
        sta d3_s_st+1
        lda dt_r+10
        sta d3_s_st+2
        lda dt3_irq
        sta d3_s_st+3
        lda dt3_sk
        sta d3_s_st+4
        lda dt3_sk0
        sta d3_s_st+5
        ; read sector 1
        lda #0
        sta dt_r+9
        sta dt_r+10
        lda #$52
        ldx #1
        ldy #0
        jsr dt_setcf
        lda #128
        sta dt_bn
        lda #<dt_rd
        sta dt_bp
        lda #>dt_rd
        sta dt_bp+1
        jsr dt_rdone
        sta d3_s_rd
        lda dt_r+9
        sta d3_s_rd+1
        lda dt_r+10
        sta d3_s_rd+2
        lda dt3_irq
        sta d3_s_rd+3
        lda dt3_sk
        sta d3_s_rd+4
        lda dt3_sk0
        sta d3_s_rd+5
        ldx #7
@d:     lda dt_rd,x
        sta d3_data,x
        dex
        bpl @d
        ; the per-variant summary (error + 1)
        lda dt_var
        asl a
        tax
        lda d3_s_st
        clc
        adc #1
        sta d3_sum,x
        lda d3_s_rd
        clc
        adc #1
        sta d3_sum+1,x
        lda d3_s_st+1
        ora d3_s_rd+1
        bne :+
        inc d3_none
:       ldx #$3F                ; the state block to bank 1 $EF00 for the debugger
@r:     lda $0A00,x
        sta f:DT_RES,x
        dex
        bpl @r
        rts

; the whole screen from the state block
d3_show:
        ldx #0
        jsr d3_clr
        ldx #0
        ldy #0
        jsr d3_at
        jsr d3_s
        .byte "DISKTEST3 READ-ONLY   RUN ", 0
        lda d3_att
        jsr d3_dec
        jsr d3_s
        .byte "/", 0
        lda #D3_RUNS
        jsr d3_dec
        ldx #1
        jsr d3_clr
        ldx #1
        ldy #0
        jsr d3_at
        jsr d3_s
        .byte "VARIANT ", 0
        lda dt_var
        bne @vb
        jsr d3_s
        .byte "A: CURRENT (1.3 MS BYTE GAPS)", 0
        jmp @v1
@vb:    cmp #1
        bne @vc
        jsr d3_s
        .byte "B: LINE HIGH 0.75 MS AFTER CHK", 0
        jmp @v1
@vc:    jsr d3_s
        .byte "C: B + IRQST4 PACED BYTES", 0
@v1:    ; status block
        ldx #3
        jsr d3_clr
        ldx #3
        ldy #0
        jsr d3_at
        jsr d3_s
        .byte "STATUS S  ERR ", 0
        lda d3_s_st
        ora #'0'
        jsr d3_ch
        lda #<d3_s_st
        ldx #>d3_s_st
        jsr d3_line
        ldx #4
        jsr d3_clr
        ldx #4
        ldy #0
        jsr d3_at
        lda #<d3_s_st
        ldx #>d3_s_st
        jsr d3_irq
        jsr d3_s
        .byte "  DRV ", 0
        ldx #0
@sb:    lda d3_stat,x
        stx d3_tx
        jsr d3_hex
        lda #' '
        jsr d3_ch
        ldx d3_tx
        inx
        cpx #4
        bne @sb
        ; read block
        ldx #6
        jsr d3_clr
        ldx #6
        ldy #0
        jsr d3_at
        jsr d3_s
        .byte "READ 1    ERR ", 0
        lda d3_s_rd
        ora #'0'
        jsr d3_ch
        lda #<d3_s_rd
        ldx #>d3_s_rd
        jsr d3_line
        ldx #7
        jsr d3_clr
        ldx #7
        ldy #0
        jsr d3_at
        lda #<d3_s_rd
        ldx #>d3_s_rd
        jsr d3_irq
        ldx #8
        jsr d3_clr
        ldx #8
        ldy #0
        jsr d3_at
        jsr d3_s
        .byte "  DATA ", 0
        ldx #0
@db:    lda d3_data,x
        stx d3_tx
        jsr d3_hex
        lda #' '
        jsr d3_ch
        ldx d3_tx
        inx
        cpx #8
        bne @db
        ; per-variant last results
        ldx #10
        ldy #0
        jsr d3_at
        jsr d3_s
        .byte "LAST ERR  (S,R)  - = NOT RUN", 0
        ldx #0
@vr:    stx d3_tmp
        txa
        clc
        adc #11
        tax
        jsr d3_clr
        ldx d3_tmp
        txa
        clc
        adc #11
        tax
        ldy #0
        jsr d3_at
        lda d3_tmp
        clc
        adc #'A'
        jsr d3_ch
        jsr d3_s
        .byte "  S ", 0
        lda d3_tmp
        asl a
        tax
        lda d3_sum,x
        jsr d3_sumc
        jsr d3_s
        .byte "  R ", 0
        lda d3_tmp
        asl a
        tax
        lda d3_sum+1,x
        jsr d3_sumc
        ldx d3_tmp
        inx
        cpx #3
        bne @vr
        ; legend and setup
        ldx #15
        ldy #0
        jsr d3_at
        jsr d3_s
        .byte "ERR 0 OK 1 NO ACK 2 NAK 3 NO CMPL 4 CMPL", 0
        ldx #16
        ldy #0
        jsr d3_at
        jsr d3_s
        .byte "NOT C  5 DATA TMO 6 CHKSUM 7 TX", 0
        ldx #17
        ldy #0
        jsr d3_at
        jsr d3_s
        .byte "ACK/CMPL BYTE: 41=A 4E=N 43=C 00=NONE", 0
        ldx #19
        ldy #0
        jsr d3_at
        jsr d3_s
        .byte "PBCTL ", 0
        lda d3_pb
        sta d3_tmp
        jsr d3_hexs
        jsr d3_s
        .byte "  VCOUNT ", 0
        lda d3_vc0
        jsr d3_hex
        lda #'>'
        jsr d3_ch
        lda d3_vc1
        jsr d3_hex
        lda d3_vc0
        cmp d3_vc1
        beq :+
        jsr d3_s
        .byte " TICKS", 0
        jmp :++
:       jsr d3_s
        .byte " STUCK", 0
:       ldx #20
        ldy #0
        jsr d3_at
        jsr d3_s
        .byte "ATTEMPTS WITH NO BYTE AT ALL ", 0
        lda d3_none
        jsr d3_dec
        rts

; "  ACK $xx CMPL $xx" of the 6-byte block at A/X
d3_line:
        sta d3_bp
        stx d3_bp+1
        jsr d3_s
        .byte "  ACK ", 0
        ldy #1
        lda (d3_bp),y
        sta d3_tmp
        jsr d3_hexs
        jsr d3_s
        .byte " CMPL ", 0
        ldy #2
        lda (d3_bp),y
        sta d3_tmp
        jmp d3_hexs

; "  IRQ xx SK xx/xx": IRQST and SKSTAT after the frame / SKSTAT at the line release, of the block at A/X
d3_irq: sta d3_bp
        stx d3_bp+1
        jsr d3_s
        .byte "  IRQ ", 0
        ldy #3
        lda (d3_bp),y
        jsr d3_hex
        jsr d3_s
        .byte " SK ", 0
        ldy #4
        lda (d3_bp),y
        jsr d3_hex
        lda #'/'
        jsr d3_ch
        ldy #5
        lda (d3_bp),y
        jmp d3_hex

; summary byte (error + 1, 0 = not run) as "-" or the digit
d3_sumc:
        bne :+
        lda #'-'
        jmp d3_ch
:       sec
        sbc #1
        ora #'0'
        jmp d3_ch
        .endif

        .endif
