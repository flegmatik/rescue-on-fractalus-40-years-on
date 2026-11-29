; disk_side.s - diskless SIDE2 build: the game's sector loop reads the RAM
; disk image at $03:0000 instead of doing SIO.
;
; The game keeps two copies of this loop:
;   - $BB86 in the resident boot loader (its boot block is boot sector 8),
;   - $0406 in the low-memory copy at $0400, which the launch sequence loads
;     from boot sector 8 (exactly the disk sector, not the live $BB80 block:
;     the two VBI bytes at +$3D are zero in the sector).
; mk_side.py patches sector 8 of RFDISK.BIN to JML here, and the stub calls
; disk_install after copying the 64K game to patch both $0406 and $BB86.
;
; The interface is the original $BB86 loop: DBUF $0304/5, DAUX $030A/B
; (1-based sector), last sector in $FB/$FC, DCOMND $0303. A sector is at
; (sector-1)*128 in bank 3 ($03:0000); sector 513 starts bank 4. The loop
; returns with A=$FC and Z set when DAUX == $FC:$FB, like the original.
;
; Runs in emulation mode (JML from the game). Absolute accesses use DBR=0
; (the game's bank); the code and its patched operands are in bank 1, so
; those stores use explicit long addresses.
        .p816
        .a8
        .i8

DBUF    = $0304
DSTATS  = $0303
DCOMND  = $0303
DAUX    = $030A
ENDLO   = $FB
ENDHI   = $FC
SIO_SITE = $5DCC                ; JSR DSKINV in the launch sequence
SIO_BACK = $5DDA                ; the game's RTS after the read

        .segment "CODE"
; patch both copies of the loop with JML diskread (bank 1), and the launch
; sequence's direct DSKINV read with JML disk_sio
disk_install:
        lda #$5C
        sta f:$000406
        sta f:$00BB86
        lda #<diskread
        sta f:$000407
        sta f:$00BB87
        lda #>diskread
        sta f:$000408
        sta f:$00BB88
        lda #$01
        sta f:$000409
        sta f:$00BB89
        lda f:SIO_SITE          ; only if the site still holds JSR DSKINV
        cmp #$20
        bne :+
        lda #$5C                ; JML disk_sio (4 bytes: the LDA DSTATS is
        sta f:SIO_SITE          ; part of it and is not needed any more)
        lda #<disk_sio
        sta f:SIO_SITE+1
        lda #>disk_sio
        sta f:SIO_SITE+2
        lda #$01
        sta f:SIO_SITE+3
:       rtl

; --- launch sequence read: DSKINV with DCB ($0300): DCOMND, DBUF, DAUX ---
; One 128-byte sector into DBUF from the RAM disk, DSTATS = 1 (success), then
; back to the game's RTS. JML'd to from the patched site, so the JSR return
; address is still on the stack.
disk_sio:
        lda DAUX
        sec
        sbc #1
        tax                     ; sector-1, low
        lda DAUX+1
        sbc #0
        tay                     ; sector-1, high
        lsr a                   ; bank = 3 + (n >> 9)
        clc
        adc #3
        sta f:$010000 + sio_src+3
        tya
        and #1
        beq :+
        lda #$80
        bne :++
:       lda #0
:       sta f:$010000 + sio_src+2
        txa
        lsr a
        ora f:$010000 + sio_src+2
        sta f:$010000 + sio_src+2
        txa
        and #1
        beq :+
        lda #$80
        bne :++
:       lda #0
:       sta f:$010000 + sio_src+1
        lda DBUF
        sta f:$010000 + sio_dst+1
        lda DBUF+1
        sta f:$010000 + sio_dst+2
        ldx #0
:
sio_src:
        lda f:$030000,x         ; patched: bank 3/4 + offset
sio_dst:
        sta a:$0000,x           ; patched: DBUF
        inx
        cpx #$80
        bne :-
        lda #1
        sta DSTATS
        jml SIO_BACK

diskread:
        phx
        phy
dnext:
        ; n = DAUX - 1 (16-bit); X = n low, Y = n high
        lda DAUX
        sec
        sbc #1
        tax
        lda DAUX+1
        sbc #0
        tay
        ; operand bank = 3 + (n >> 9); n <= 719, so this is 3 or 4
        lsr a
        clc
        adc #3
        sta f:$010000 + srcins+3
        ; operand high byte = low8(n >> 1)
        tya
        and #1
        beq :+
        lda #$80
        bne :++
:       lda #0
:       sta f:$010000 + srcins+2
        txa
        lsr a
        ora f:$010000 + srcins+2
        sta f:$010000 + srcins+2
        ; operand low byte = (n & 1) << 7
        txa
        and #1
        beq :+
        lda #$80
        bne :++
:       lda #0
:       sta f:$010000 + srcins+1
        ; destination = DBUF
        lda DBUF
        sta f:$010000 + dstins+1
        lda DBUF+1
        sta f:$010000 + dstins+2
        ldx #0
dloop:
srcins: lda f:$030000,x
dstins: sta a:$0000,x
        inx
        cpx #$80
        bne dloop
        ; the original loop's tail
        lda DBUF
        clc
        adc #$80
        sta DBUF
        bcc :+
        inc DBUF+1
:       inc DAUX
        bne :+
        inc DAUX+1
:       lda #$40
        sta DCOMND
        lda ENDLO
        cmp DAUX
        beq :+
        jmp dnext
:       lda ENDHI
        cmp DAUX+1
        beq :+
        jmp dnext
:       ply
        plx
        rts

