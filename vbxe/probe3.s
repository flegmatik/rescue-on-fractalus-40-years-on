; probe3.s - PokeyMAX probe cartridge (docs/kb/12-pokeymax.md).
;
; A separate cart (make probe3_car -> build/rfprobe3.car, CAR type 75 like the
; game's). Bank 0 holds this program (copied to RAM at $2000 by the stub at
; $BE00, so the cart banks can be switched under it) and banks 1.. the sounds
; (mksnd3.py, 8-bit signed, 8000 Hz): GROWL banks 1-2, SCREAM banks 3-4.
;
; The OS text screen (SAVMSC) is used; interrupts and NMI are off, the keys
; are polled from POKEY (KBCODE / SKSTAT). Plain 6502 code in emulation mode.
;
; Detection (never writes $D280-$D29F before the tests say it is Covox/sample):
;   a  read $D20C, 1 = PokeyMAX candidate (stock POKEY: unused register)
;   b  map the config bank ($3F -> $D20C), read $D211 CAPABILITY, $D210 MODE,
;      $D217 RESTRICT and the 8 VERSION chars ($D214), unmap ($00 -> $D20C)
;      and show $D210/$D211/$D214 after the unmap
;   c  if CAPABILITY.SAMPLE and RESTRICT.SAMPLE: RAMADDR/RAMDATA write/read test
;   d  if CAPABILITY.COVOX and RESTRICT.SAMPLE and (c passed or no SAMPLE):
;      $D280 read-back with $55 / $AA
; Keys: 1 growl DMA, 2 scream DMA, 3 growl CPU Covox, 4 L/R check, 5 POKEY 2
; tone, 6 POKEY 1 beep, C = FORCE Covox at $D280 (no detection) CPU growl.

        .p816
        .smart -

        .include "snd3.inc"

.macro PS lbl
        lda #<lbl
        sta sp
        lda #>lbl
        sta sp+1
        jsr pstr
.endmacro

.macro LDS lbl
        lda #<lbl
        sta sp
        lda #>lbl
        sta sp+1
        jsr status
.endmacro


; ----------------------------------------------------------------- hardware
SAVMSC  = $58
VCOUNT  = $D40B
NMIEN   = $D40E
DMACTL  = $D400
PAL     = $D014
KBCODE  = $D209
SKSTAT  = $D20F
IRQEN   = $D20E
IRQST   = $D20E
STIMER  = $D209
AUDF1   = $D200
AUDC1   = $D201
AUDCTL  = $D208
POKMSK  = $10
P1_ID   = $D20C
P2_F1   = $D210                 ; MODE when mapped
CFG_CAP = $D211
CFG_RES = $D217
CFG_VER = $D214
P2_AUDF1 = $D210
P2_AUDC1 = $D211
P2_AUDCTL = $D218
P2_SKCTL = $D21F
COVOX1  = $D280
RAMADDRL = $D284
RAMADDRH = $D285
RAMDATA = $D286
RAMDATAINC = $D287
CHANSEL = $D288
SAMADDRL = $D289
SAMADDRH = $D28A
SAMLENL = $D28B
SAMLENH = $D28C
SAMPERL = $D28D
SAMPERH = $D28E
SAMVOL  = $D28F
SAMDMA  = $D290
SAMIRQEN = $D291
SAMIRQACT = $D292
SAMCFG  = $D293
CARTREG = $D500

WAVE_ADDR = $5E00               ; sample RAM: 32-byte square wave (> both sounds)
TEST_ADDR = $5E00               ; RAM test shares it
PER_PAL = 443                   ; 2*1773447 / 8000
PER_NTSC = 447                  ; 2*1789773 / 8000

; ----------------------------------------------------------------- variables
cur     = $80                   ; screen pointer (2)
sp      = $82                   ; string / stream pointer (2)
rem     = $84                   ; stream bytes left (2)
bank    = $86
tmp     = $87
tmp2    = $88
ys      = $89
last    = $8A
isntsc  = $8B
period  = $8C                   ; 2
idv     = $8E
ispmax  = $8F
cap     = $90
mode    = $91
restr   = $92
ver     = $93                   ; 8 chars $93-$9A
hascfg  = $9B                   ; config mapping worked (cap read)
unmapok = $9C                   ; $D210/11/14 changed after the unmap
ua      = $9D                   ; after unmap: D210, D211, D214
ub      = $9E
uc      = $9F
samres  = $A0                   ; 0 skip, 1 pass, 2 fail
covres  = $A1
cov1    = $A2
cov2    = $A3
uploaded = $A4
force   = $A5
k       = $A6
cnt     = $A7

        .segment "CODE"
init:   rts

start:  sei
        cld
        ldx #$FF
        txs
        lda #0
        sta NMIEN
        ldx #$D5                ; run from RAM: switch banks freely
        stx ys
        jsr clear
        ; --- PAL / NTSC (GTIA $D014: bits 1-3 are 0 on PAL)
        lda PAL
        and #$0E
        beq @pal
        lda #1
        sta isntsc
        lda #<PER_NTSC
        sta period
        lda #>PER_NTSC
        sta period+1
        bne @pdone
@pal:   lda #0
        sta isntsc
        lda #<PER_PAL
        sta period
        lda #>PER_PAL
        sta period+1
@pdone: jsr detect
        jsr drawall
mainlp: jsr getkey
        sta k
        cmp #$1F
        bne :+
        jmp k1
:       cmp #$1E
        bne :+
        jmp k2
:       cmp #$1A
        bne :+
        jmp k3
:       cmp #$18
        bne :+
        jmp k4
:       cmp #$1D
        bne :+
        jmp k5
:       cmp #$1B
        bne :+
        jmp k6
:       cmp #$12
        bne mainlp
        jmp kc

; ================================================================= detection
detect: lda #0
        sta ispmax
        sta hascfg
        sta unmapok
        sta samres
        sta covres
        sta force
        sta uploaded
        lda P1_ID
        sta idv
        cmp #1
        beq :+
        rts                     ; not 1: no PokeyMAX, touch nothing else
:       lda #$3F                ; map the configuration bank
        sta P1_ID
        lda P2_F1
        sta mode
        lda CFG_CAP
        sta cap
        lda CFG_RES
        sta restr
        ldx #0
@v:     txa
        sta CFG_VER
        lda CFG_VER
        sta ver,x
        inx
        cpx #8
        bne @v
        lda #0                  ; unmap (assumption: any value but $3F)
        sta P1_ID
        lda P2_F1
        sta ua
        lda CFG_CAP
        sta ub
        lda #0
        sta CFG_VER
        lda CFG_VER
        sta uc
        ; changed? (the mapped reads vs the unmapped reads)
        lda ua
        cmp mode
        bne @chg
        lda ub
        cmp cap
        bne @chg
        lda uc
        cmp ver
        beq @nochg
@chg:   inc unmapok
@nochg: ; plausible PokeyMAX: version chars printable, CAPABILITY sane
        ldx #0
@pc:    lda ver,x
        cmp #$20
        bcc @no
        cmp #$7F
        bcs @no
        inx
        cpx #8
        bne @pc
        lda cap
        beq @no
        cmp #$FF
        beq @no
        inc ispmax
        inc hascfg
        bne @cont
@no:    rts
@cont:
        ; (c) sample RAM test
        lda cap
        and #$20
        beq @nosam
        lda restr
        and #$10
        beq @nosam
        jsr ramtest
        sta samres
@nosam:
        ; (d) Covox readback
        lda cap
        and #$10
        beq @done
        lda restr
        and #$10
        beq @done
        lda cap
        and #$20
        beq @doc                ; no sample player: Covox alone
        lda samres
        cmp #1
        bne @done               ; sample area not proven: leave $D280 alone
@doc:   lda COVOX1
        sta tmp
        lda #$55
        sta COVOX1
        lda COVOX1
        sta cov1
        lda #$AA
        sta COVOX1
        lda COVOX1
        sta cov2
        lda tmp
        sta COVOX1
        lda #2
        sta covres
        lda cov1
        cmp #$55
        bne @done
        lda cov2
        cmp #$AA
        bne @done
        lda #1
        sta covres
@done:  rts

; RAM test: A = 1 pass, 2 fail. In mono mode this hits shadows of POKEY 1
; (AUDF3/AUDC3/AUDF4/AUDC4): silenced afterwards.
ramtest:
        lda #<TEST_ADDR
        sta RAMADDRL
        lda #>TEST_ADDR
        sta RAMADDRH
        ldx #0
@w:     lda tpat,x
        sta RAMDATAINC
        inx
        cpx #4
        bne @w
        ldx #0
@r:     txa
        clc
        adc #<TEST_ADDR
        sta RAMADDRL
        lda #>TEST_ADDR
        sta RAMADDRH
        lda RAMDATA
        cmp tpat,x
        bne @fail
        inx
        cpx #4
        bne @r
        ; second pattern through RAMDATA (no auto-increment)
        ldx #0
@w2:    txa
        clc
        adc #<TEST_ADDR
        sta RAMADDRL
        lda #>TEST_ADDR
        sta RAMADDRH
        lda tpat2,x
        sta RAMDATA
        inx
        cpx #4
        bne @w2
        ldx #0
@r2:    txa
        clc
        adc #<TEST_ADDR
        sta RAMADDRL
        lda #>TEST_ADDR
        sta RAMADDRH
        lda RAMDATA
        cmp tpat2,x
        bne @fail
        inx
        cpx #4
        bne @r2
        lda #1
        rts
@fail:  lda #0
        sta RAMADDRL            ; silence POKEY 1 shadows AUDF3/AUDC3/AUDF4/AUDC4
        sta RAMADDRH
        sta RAMDATA
        sta RAMDATAINC
        lda #2
        rts
tpat:   .byte $A5, $5A, $3C, $C3
tpat2:  .byte $0F, $F0, $81, $7E

; ===================================================================== screen
drawall:
        jsr clear
        ldx #0
        ldy #0
        jsr locate
        PS s_title
        ldx #1
        ldy #0
        jsr locate
        PS s_sys
        lda isntsc
        beq :+
        PS s_ntsc
        jmp :++
:       PS s_pal
:       ldx #2
        ldy #0
        jsr locate
        PS s_id
        lda idv
        jsr phex
        PS s_pm
        lda ispmax
        beq :+
        PS s_yes
        jmp :++
:       PS s_no
:       lda ispmax
        bne :+
        ; --- not detected
        ldx #4
        ldy #0
        jsr locate
        PS s_nodet
        ldx #5
        ldy #0
        jsr locate
        PS s_nodet2
        jmp menu
:       ldx #3
        ldy #0
        jsr locate
        PS s_cap
        lda cap
        jsr phex
        lda #' '
        jsr pch
        lda cap
        and #3
        jsr pdig                ; POKEY count field 0/1/3 = 1/2/4 chips
        PS s_pk
        ldx #0                  ; flags bits 2..7
@fl:    lda cap
        and capbit,x
        beq @nx
        lda capl,x
        sta sp
        lda caph,x
        sta sp+1
        stx cnt
        jsr pstr
        ldx cnt
        lda #' '
        jsr pch
@nx:    inx
        cpx #6
        bne @fl
        ldx #4
        ldy #0
        jsr locate
        PS s_mode
        lda mode
        jsr phex
        PS s_res
        lda restr
        jsr phex
        ldx #5
        ldy #0
        jsr locate
        PS s_ver
        ldx #0
@vc:    lda ver,x
        stx cnt
        jsr pch
        ldx cnt
        inx
        cpx #8
        bne @vc
        ldx #6
        ldy #0
        jsr locate
        PS s_unm
        lda ua
        jsr phex
        lda #' '
        jsr pch
        lda ub
        jsr phex
        lda #' '
        jsr pch
        lda uc
        jsr phex
        PS s_chg
        lda unmapok
        beq :+
        PS s_yes
        jmp :++
:       PS s_no
:       ldx #7
        ldy #0
        jsr locate
        PS s_sam
        lda samres
        jsr pres
        ldx #8
        ldy #0
        jsr locate
        PS s_cov
        lda covres
        jsr pres
        lda covres
        beq menu
        lda #' '
        jsr pch
        lda cov1
        jsr phex
        lda #' '
        jsr pch
        lda cov2
        jsr phex
menu:   ldx #10
        ldy #0
        jsr locate
        PS s_menu
        lda ispmax
        beq @m2
        ldx #11
        ldy #0
        jsr locate
        PS s_k1
        ldx #12
        ldy #0
        jsr locate
        PS s_k2
        ldx #13
        ldy #0
        jsr locate
        PS s_k3
        ldx #14
        ldy #0
        jsr locate
        PS s_k4
        ldx #15
        ldy #0
        jsr locate
        PS s_k5
@m2:    ldx #16
        ldy #0
        jsr locate
        PS s_k6
        ldx #17
        ldy #0
        jsr locate
        PS s_kc
        rts

; status line (row 20): string at sp
status: pha
        stx ys
        ldx #20
        ldy #0
        jsr locate
        ldx #0                  ; clear the row
        lda #0
        ldy #0
:       sta (cur),y
        iny
        cpy #40
        bne :-
        ldx ys
        pla
        jmp pstr

pres:   cmp #1
        beq @p
        cmp #2
        beq @f
        PS s_skip
        rts
@p:     PS s_pass
        rts
@f:     PS s_fail
        rts

; ---------------------------------------------------------------- text
clear:  lda SAVMSC
        sta cur
        lda SAVMSC+1
        sta cur+1
        ldx #3
        lda #0
        ldy #0
@p:     sta (cur),y
        iny
        bne @p
        inc cur+1
        dex
        bne @p
        ldy #0
@q:     sta (cur),y
        iny
        cpy #192
        bne @q
        rts

; cur = SAVMSC + 40 * X + Y
locate: lda SAVMSC
        sta cur
        lda SAVMSC+1
        sta cur+1
        cpx #0
        beq @c
@r:     clc
        lda cur
        adc #40
        sta cur
        bcc :+
        inc cur+1
:       dex
        bne @r
@c:     tya
        clc
        adc cur
        sta cur
        bcc :+
        inc cur+1
:       rts

; ASCII string (0-terminated) at sp
pstr:   ldy #0
@l:     lda (sp),y
        beq @x
        sty tmp
        cmp #$60
        bcs @o
        sec
        sbc #$20
        bcs @o
        adc #$60
@o:     jsr pch
        ldy tmp
        iny
        bne @l
@x:     rts

; screen code A at cur, cur++ (preserves X)
pch:    ldy #0
        sta (cur),y
        inc cur
        bne :+
        inc cur+1
:       rts

pdig:   clc
        adc #$10
        jmp pch
phex:   pha
        lsr a
        lsr a
        lsr a
        lsr a
        jsr @h
        pla
        and #$0F
@h:     cmp #10
        bcc :+
        adc #$21 - 10 - 1 - $10
:       clc
        adc #$10
        jmp pch

; ============================================================ keys / waits
; wait for a key release, then a press; A = KBCODE & $3F
getkey:
.ifdef AUTOKEY                  ; test builds: key list (cnt2), then halt
        ldx akn
        lda akeys,x
        beq @halt
        inc akn
        rts
@halt:  jmp @halt
akn:    .byte 0
akeys:  .byte AUTOKEY, 0
.endif
@gk:    lda SKSTAT
        and #4
        beq @gk                 ; still held
@w:     lda SKSTAT
        and #4
        bne @w
        lda KBCODE
        and #$3F
        rts

; A frames (VCOUNT = $80/2 lines passes once per frame)
waitf:  tax
@a:     lda VCOUNT
        cmp #$40
        bne @a
@b:     lda VCOUNT
        cmp #$40
        beq @b
        dex
        bne @a
        rts

; ============================================================== cart streams
; sbank: A = cart bank, rem = length. Y stays 0 / the stream index.
sbank:  sta bank
sbsw:   tax
        sta CARTREG,x
        lda #0
        sta sp
        lda #$A0
        sta sp+1
        ldy #0
        rts
; next byte of the stream in A (Y, X preserved except at a bank change)
strm:   lda (sp),y
        sta tmp
        iny
        bne @ok
        inc sp+1
        lda sp+1
        cmp #$C0
        bne @ok
        inc bank
        lda bank
        stx ys
        jsr sbsw
        ldx ys
@ok:    lda rem
        bne :+
        dec rem+1
:       dec rem
        lda tmp
        rts
cart0:  lda #0
        tax
        sta CARTREG
        rts

; ============================================================ sample player
; upload both sounds (and the square wave) to sample RAM, once
upload: lda uploaded
        bne @x
        lda #0
        sta RAMADDRL
        sta RAMADDRH
        lda #<GROWL_LEN
        sta rem
        lda #>GROWL_LEN
        sta rem+1
        lda #GROWL_BANK
        jsr sbank
@g:     jsr strm
        sta RAMDATAINC
        lda rem
        ora rem+1
        bne @g
        lda #<SCREAM_LEN
        sta rem
        lda #>SCREAM_LEN
        sta rem+1
        lda #SCREAM_BANK
        jsr sbank
@s:     jsr strm
        sta RAMDATAINC
        lda rem
        ora rem+1
        bne @s
        jsr cart0
        lda #<WAVE_ADDR
        sta RAMADDRL
        lda #>WAVE_ADDR
        sta RAMADDRH
        ldx #0
@w:     lda #$7F
        cpx #16
        bcc :+
        lda #$81                ; -127
:       sta RAMDATAINC
        inx
        cpx #32
        bne @w
        inc uploaded
@x:     rts

; start channel k (A = 1..4) at sample address (tmp,tmp2 = lo,hi), length
; (rem,rem+1 = length-1), the chosen period, volume 63, 8-bit, DMA bit mask
; in cnt is written by the caller after this returns
splay:  sta CHANSEL
        lda tmp
        sta SAMADDRL
        lda tmp2
        sta SAMADDRH
        lda rem
        sta SAMLENL
        lda rem+1
        sta SAMLENH
        lda period
        sta SAMPERL
        lda period+1
        sta SAMPERH
        lda #63
        sta SAMVOL
        lda #$F0                ; all channels 8-bit, no ADPCM
        sta SAMCFG
        rts

; leave the player sane: DMA off, IRQ off, volumes 0, Covox regs 0
sstop:  lda #0
        sta SAMDMA
        sta SAMIRQEN
        sta SAMIRQACT
        ldx #1
@c:     stx CHANSEL
        lda #0
        sta SAMVOL
        inx
        cpx #5
        bne @c
        lda #0
        sta COVOX1
        sta COVOX1+1
        sta COVOX1+2
        sta COVOX1+3
        rts

; play sound: tmp/tmp2 = RAM address, rem = length-1; waits for the end
dosnd:  jsr upload
        lda #1
        jsr splay
        lda #0
        sta SAMIRQACT
        lda #1
        sta SAMIRQEN
        sta SAMDMA
        ldy #130                ; timeout in frames
        lda VCOUNT
        sta last
@l:     lda SAMIRQACT
        and #1
        bne @d
        lda VCOUNT
        cmp last
        sta last
        bcs @l
        dey
        bne @l
@d:     jsr sstop
        rts

needsam:
        lda samres
        cmp #1
        beq @ok
        LDS s_needs
        pla
        pla
        jmp mainlp
@ok:    rts

k1:     jsr needsam
        LDS s_play1
        lda #0
        sta tmp
        sta tmp2
        lda #<(GROWL_LEN-1)
        sta rem
        lda #>(GROWL_LEN-1)
        sta rem+1
        jsr dosnd
        LDS s_done
        jmp mainlp
k2:     jsr needsam
        LDS s_play2
        lda #<GROWL_LEN
        sta tmp
        lda #>GROWL_LEN
        sta tmp2
        lda #<(SCREAM_LEN-1)
        sta rem
        lda #>(SCREAM_LEN-1)
        sta rem+1
        jsr dosnd
        LDS s_done
        jmp mainlp

; L/R: square wave ~250 Hz: channel 1 (left), then channel 2 (right)
k4:     jsr needsam
        jsr upload
        LDS s_lr1
        lda #<WAVE_ADDR
        sta tmp
        lda #>WAVE_ADDR
        sta tmp2
        lda #31
        sta rem
        lda #0
        sta rem+1
        lda #1
        jsr splay
        lda #1
        sta SAMDMA
        lda #40
        jsr waitf
        lda #0
        sta SAMDMA
        lda #1
        sta CHANSEL
        lda #0
        sta SAMVOL
        LDS s_lr2
        lda #2
        jsr splay
        lda #2
        sta SAMDMA
        lda #40
        jsr waitf
        jsr sstop
        LDS s_done
        jmp mainlp

; ============================================================ CPU Covox play
; growl via $D280 from POKEY timer 1 (64 kHz / 8 = 7.9 kHz, polled)
k3:     lda covres
        cmp #1
        beq cpu
        LDS s_needc
        jmp mainlp
kc:     LDS s_force
        lda #1
        sta force
cpu:    LDS s_play3
        lda #<GROWL_LEN
        sta rem
        lda #>GROWL_LEN
        sta rem+1
        lda #GROWL_BANK
        jsr sbank
        lda #0
        sta AUDCTL              ; 64 kHz base
        sta AUDC1               ; silent
        lda #7                  ; (7+1) * 28 = 224 cycles
        sta AUDF1
        lda #1
        sta IRQEN               ; timer 1 status visible in IRQST (I flag set)
        sta STIMER
@n:     jsr strm
        eor #$80                ; signed -> unsigned
        sta tmp2
@w:     lda IRQST
        and #1
        bne @w
        lda #0
        sta IRQEN               ; clear and re-arm
        lda #1
        sta IRQEN
        lda tmp2
        sta COVOX1
        lda rem
        ora rem+1
        bne @n
        lda #0
        sta COVOX1
        lda POKMSK
        sta IRQEN
        lda #0
        sta AUDF1
        jsr cart0
        LDS s_done
        jmp mainlp

; ============================================================ tones
k5:     lda ispmax
        beq @no
        lda unmapok
        beq @no
        lda cap
        and #3
        beq @no
        LDS s_play5
        lda #0
        sta P2_AUDCTL
        lda #3
        sta P2_SKCTL
        lda #$3F
        sta P2_AUDF1
        lda #$AF
        sta P2_AUDC1
        lda #50
        jsr waitf
        lda #0
        sta P2_AUDC1
        sta P2_AUDF1
        LDS s_done
        jmp mainlp
@no:    LDS s_no5
        jmp mainlp
k6:     LDS s_play6
        lda #$50
        sta AUDF1
        lda #$AF
        sta AUDC1
        lda #40
        jsr waitf
        lda #0
        sta AUDC1
        LDS s_done
        jmp mainlp

; ============================================================== strings
s_title: .byte "POKEYMAX PROBE  (probe3)", 0
s_sys:  .byte "SYSTEM: ", 0
s_pal:  .byte "PAL  period 443 for 8000 Hz", 0
s_ntsc: .byte "NTSC period 447 for 8000 Hz", 0
s_id:   .byte "D20C ID = ", 0
s_pm:   .byte "  POKEYMAX: ", 0
s_yes:  .byte "YES", 0
s_no:   .byte "NO", 0
s_nodet: .byte "NO POKEYMAX DETECTED (ID is not 1 or", 0
s_nodet2: .byte "version string implausible).", 0
s_cap:  .byte "CAP D211=", 0
s_pk:   .byte " POKEY-1 ", 0
s_mode: .byte "MODE D210=", 0
s_res:  .byte "  RESTRICT D217=", 0
s_ver:  .byte "VERSION: ", 0
s_unm:  .byte "UNMAP D210/11/14: ", 0
s_chg:  .byte "  CHANGED: ", 0
s_sam:  .byte "SAMPLE RAM TEST:  ", 0
s_cov:  .byte "COVOX D280 READBACK: ", 0
s_skip: .byte "SKIPPED", 0
s_pass: .byte "PASS", 0
s_fail: .byte "FAIL", 0
s_menu: .byte "KEYS", 0
s_k1:   .byte "1 growl, sample player DMA", 0
s_k2:   .byte "2 scream, sample player DMA", 0
s_k3:   .byte "3 growl, CPU writes to Covox $D280", 0
s_k4:   .byte "4 left/right: ch1 L then ch2 R", 0
s_k5:   .byte "5 POKEY 2 test tone (stereo)", 0
s_k6:   .byte "6 POKEY 1 beep", 0
s_kc:   .byte "C FORCE Covox $D280 (no detection):", 0
s_play1: .byte "playing growl (DMA)...", 0
s_play2: .byte "playing scream (DMA)...", 0
s_play3: .byte "playing growl (CPU -> $D280)...", 0
s_play5: .byte "POKEY 2 tone...", 0
s_play6: .byte "POKEY 1 beep...", 0
s_lr1:  .byte "left (ch1)...", 0
s_lr2:  .byte "right (ch2)...", 0
s_done: .byte "done", 0
s_needs: .byte "needs SAMPLE RAM TEST = PASS", 0
s_needc: .byte "needs COVOX PASS (or press C)", 0
s_force: .byte "FORCED Covox: CPU growl...", 0
s_no5:  .byte "needs stereo + confirmed unmap", 0

; names for CAPABILITY bits 2..7
capbit: .byte $04, $08, $10, $20, $40, $80
capl:   .byte <n_sid, <n_psg, <n_cov, <n_sam, <n_fls, <n_rte
caph:   .byte >n_sid, >n_psg, >n_cov, >n_sam, >n_fls, >n_rte
n_sid:  .byte "SID", 0
n_psg:  .byte "PSG", 0
n_cov:  .byte "COVOX", 0
n_sam:  .byte "SAMPLE", 0
n_fls:  .byte "FLASH", 0
n_rte:  .byte "ROUTE", 0

; ============================================================ boot stub
        .import __CODE_LOAD__, __CODE_RUN__, __CODE_SIZE__
        .segment "STUB"
stub:   sei
        clc
        xce                     ; native
        rep #$30
        .a16
        .i16
        ldx #__CODE_LOAD__
        ldy #__CODE_RUN__
        lda #__CODE_SIZE__ - 1
        mvn 0, 0
        sec
        xce                     ; back to emulation mode
        .a8
        .i8
        jmp start

        .segment "HEADER"
        .word stub              ; $BFFA
        .byte 0                 ; $BFFC: a cartridge
        .byte $04               ; $BFFD: run it
        .word init              ; $BFFE
