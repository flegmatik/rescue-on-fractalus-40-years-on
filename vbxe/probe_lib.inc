; probe_lib.inc - text output for the probe cartridges (probe.s, probe2.s):
; the OS text screen at SAVMSC, 40 x 24. The including file defines row,
; col, num (words) and p (a scratch word) in bank 0; DBR = 0, D = 0.
; ------------------------------------------------------------------- screen
        .a8
clear:  rep #$20
        .a16
        ldy #0
        lda #0
:       sta (SAVMSC),y
        iny
        iny
        cpy #960
        bne :-
        sep #$20
        .a8
        rts
; string X at (row, 0)
puts:   stz col
; string X at (row, col): ASCII, 0-terminated
pstr:   rep #$20
        .a16
        lda row
        asl a
        asl a
        asl a                   ; * 8
        sta p
        asl a
        asl a                   ; * 32
        clc
        adc p                   ; * 40
        adc col
        tay
        sep #$20
        .a8
:       lda a:0,x
        beq @x
        cmp #$60
        bcs :+
        sec
        sbc #$20
        bcs :+
        adc #$60                ; (< $20: + $40)
:       sta (SAVMSC),y
        iny
        inx
        inc col
        bra :--
@x:     rts
; num as 5 digits at (row, col)
pdec:   ldx #0
        bra pdgo
pdec1:  ldx #8                  ; num as 1 digit
pdgo:   rep #$20
        .a16
@d:     ldy #0
@s:     lda num
        cmp pw10,x
        bcc @o
        sbc pw10,x
        sta num
        iny
        bra @s
@o:     tya
        clc
        adc #$10                ; screen code of '0'
        sep #$20
        .a8
        jsr pch
        rep #$20
        .a16
        inx
        inx
        cpx #10
        bne @d
        sep #$20
        .a8
        rts
; A as 2 hex digits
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
        adc #$21 - 10 - 1 - $10 ; 'A'.. screen code $21
:       clc
        adc #$10
; one screen code at (row, col)
pch:    pha
        rep #$20
        .a16
        lda row
        asl a
        asl a
        asl a
        sta p
        asl a
        asl a
        clc
        adc p
        adc col
        tay
        sep #$20
        .a8
        pla
        sta (SAVMSC),y
        inc col
        rts

pw10:   .word 10000, 1000, 100, 10, 1
