; hook.s - VBXE landscape colour layer, run in every VBI.
;
; VVBLKI points at vbi; the game's own VBI routine is kept in chain (its
; stores to VVBLKI are redirected there, see patch.inc) and is jumped to at
; the end. The layer is on only while the flight VBI ($4FE1) is active.
; When the landscape colours ($DD sky, $DA PF1, $DB PF2, $DC COLBAK) change
; it rebuilds the per-band gradient (model and coefficients: layer.py) and
; writes palette 2 (attribute-map slots) and palette 1 (terrain overlay).
; Tables live in 65C816 high memory and are read with long addressing.
        .p816
        .a8
        .i8

VB_VCTL  = $D640
VB_CSEL  = $D644
VB_PSEL  = $D645
VB_CR    = $D646
VB_CG    = $D647
VB_CB    = $D648

TAB      = $018000      ; Atari colour -> R[256], G[256], B[256]
KS       = $018300      ; per band: sky brightness x128
HP       = $018310      ;           edge haze x256
KT       = $018320      ;           terrain brightness x128
HT       = $018330      ;           terrain haze x256
SLOT     = $018340      ; palette 2 slots: sky[16], pf1[16], pf2[16]
OUT      = $018400      ; results: channel * 64 + role * 16 + band
BANDS    = 15
INIT     = $019000      ; init.s
FLIGHT   = $4FE1        ; the game's VBI during flight

        .segment "CODE"
vbi:    jmp body                ; $0480
chain:  .word FLIGHT            ; $0483: the game's current VBI routine
body:   lda chain+1
        cmp #>FLIGHT
        bne @off
        lda chain
        cmp #<FLIGHT
        bne @off
        lda #1
        sta VB_VCTL
        jsr hook
        jmp (chain)
@off:   lda #0
        sta VB_VCTL
        jmp (chain)

hook:   lda $DD
        cmp csky
        bne calc
        lda $DA
        cmp cpf1
        bne calc
        lda $DB
        cmp cpf2
        bne calc
        lda $DC
        cmp cter
        bne calc
done:   rts

calc:   lda $DD
        sta csky
        lda $DA
        sta cpf1
        lda $DB
        sta cpf2
        lda $DC
        sta cter
        lda #0
        sta ch
chloop: lda ch                  ; point the table loads at this channel
        clc
        adc #>(TAB & $FFFF)
        sta ld1+2
        sta ld2+2
        sta ld3+2
        sta ld4+2
        ldx csky
ld1:    lda f:TAB,x
        sta bs
        ldx cpf1
ld2:    lda f:TAB,x
        sta b1
        ldx cpf2
ld3:    lda f:TAB,x
        sta b2
        ldx cter
ld4:    lda f:TAB,x
        sta bt
        lda ch                  ; output offset = channel * 64
        asl a
        asl a
        asl a
        asl a
        asl a
        asl a
        sta off
        ldx #0
bloop:  stx band
        lda f:KS,x              ; sky = min(255, base * KS >> 7)
        ldy bs
        jsr mul
        jsr shr7
        sta vs
        ldy #0
        jsr put
        ldx band
        lda f:HP,x              ; edges: base moved towards the sky
        sta mk
        lda b1
        jsr mix
        ldy #16
        jsr put
        lda b2
        jsr mix
        ldy #32
        jsr put
        ldx band
        lda f:KT,x              ; terrain: brightness, then haze
        ldy bt
        jsr mul
        jsr shr7
        pha
        ldx band
        lda f:HT,x
        sta mk
        pla
        jsr mix
        ldy #48
        jsr put
        ldx band
        inx
        cpx #BANDS
        bne bloop
        inc ch
        lda ch
        cmp #3
        beq :+
        jmp chloop
:

        ldx #0                  ; write the palettes
wloop:  stx band
        lda #2
        sta VB_PSEL
        ldy #0
@role:  sty role
        tya
        clc
        adc band
        tax
        lda f:SLOT,x
        sta VB_CSEL
        jsr rgbout
        ldy role
        tya
        clc
        adc #16
        tay
        cpy #48
        bne @role
        lda #1                  ; terrain: overlay palette 1, entry band + 1
        sta VB_PSEL
        ldx band
        inx
        stx VB_CSEL
        ldy #48
        sty role
        jsr rgbout
        ldx band
        inx
        cpx #BANDS
        bne wloop
        jmp done

        .segment "CODE2"

; VVBLKI points here once (save-state tests): run init.s in high memory
initstub:
        jml INIT

; write OUT[ch * 64 + role + band] for ch = 0..2 to CR, CG, CB
rgbout: lda role
        clc
        adc band
        tax
        lda f:OUT,x
        sta VB_CR
        lda f:OUT+64,x
        sta VB_CG
        lda f:OUT+128,x
        sta VB_CB
        rts

; OUT[off + Y + band] = A
put:    sta tmp
        tya
        clc
        adc off
        adc band
        tax
        lda tmp
        sta f:OUT,x
        rts

; A = A moved towards vs by mk/256
mix:    sta mfrom
        sec
        lda vs
        sbc mfrom
        bcs @up
        eor #$FF                ; carry clear: negate the difference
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

; mh:ml = A * Y (unsigned); X preserved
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

; A = min(255, mh:ml >> 7)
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

csky:   .byte $FF               ; cached game colours ($FF: recompute)
cpf1:   .byte $FF
cpf2:   .byte $FF
cter:   .byte $FF
ch:     .res 1
band:   .res 1
role:   .res 1
off:    .res 1
bs:     .res 1
b1:     .res 1
b2:     .res 1
bt:     .res 1
vs:     .res 1
mk:     .res 1
mfrom:  .res 1
tmp:    .res 1
m1:     .res 1
m2:     .res 1
ml:     .res 1
mh:     .res 1
