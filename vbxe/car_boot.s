; car_boot.s - AtariMax 1MB (type 75) CAR boot bank.
;
; Bank 0 is mapped at $A000-$BFFF on power-up. The OS reads the cart header
; at $BFFA-$BFFF and jumps to start. The cart is NOT a diagnostic cart
; ($BFFD = $04: start the cart, no disk boot, bit 7 clear): the XL OS enters
; a diagnostic cart at $C47C before its PBI init ($C914), and a Rapidus only
; switches to its 65C816 in that PBI init (analysis/rapidus/R1-notes.md Q1).
; So the OS initialises first, JSRs the init vector ($BFFE, cart_init: a bare
; rts), skips the disk boot and then jumps to start through $BFFA.
; start copies the bank-copy routine (which is stored at $A800 but linked to
; run at $0600) down to low RAM, then runs it.
;
; The routine switches AtariMax banks by writing $D500+bank with the bank
; number as data too, so it works with both the address-latched and the
; data-latched AtariMax implementations. Each 8KB source bank appears at
; $A000-$BFFF; the destinations are the same high-memory addresses the SIDE2
; stage uses.
        .p816
        .a8
        .i8

NMIEN   = $D40E
DMACTL  = $D400
COLBK   = $D01A
CARTREG = $D500
CARTDIS = $D580
LAUNCH  = $2E00
        .include "hw.inc"       ; HWC_*: the stop screen's colours
        .include "cpuchk.inc"

ptr     = $00                   ; 3 bytes: destination (bank, high, low)
cnt     = $03                   ; 2 bytes: bytes in this chunk
reg     = $05                   ; 2 bytes: $D500 + bank
skiplo  = $07                   ; 2 bytes: y range that lands in the I/O page
skiphi  = $09
sip     = $0B                   ; 2 bytes: source address in the $A000 window
yend    = $0D                   ; 2 bytes: LZ dest end & $FFFF / raw byte count
tix     = $0F                   ; 2 bytes: table offset
rawf    = $11                   ; table byte 3 (bit 7: raw)
tok     = $12                   ; 2 bytes: LZ token
len     = $14                   ; 2 bytes: running length
ext     = $16                   ; 2 bytes: length extension byte
moff    = $18                   ; 2 bytes: match offset

        .segment "BOOT"
start:
        sei
        lda #0
        sta NMIEN
        sta DMACTL              ; no DMA while copying (leave DLIST alone)
        .ifdef BOOTDIAG
        lda #$0E                ; white: CAR boot bank running (-D BOOTDIAG: the diagnostic border colours)
        .else
        lda #$00                ; black: the screen stays black until the bay is complete (panel.s boot fade-in)
        .endif
        sta COLBK

        CPUCHK                  ; step 3: a 6502 / 65C02 stops here (cpuchk.inc: the "needs 65C816" screen); a 65C816 goes on
        .a8
        .i8
        clc
        xce                     ; native
        rep #$30
        .a16
        .i16
        lda #0
        tcd                     ; D = 0
        sep #$20                ; A 8-bit, X/Y 16-bit
        .a8
        .i16
        lda #0
        pha
        plb                     ; DBR = 0 for the cart/$A000 reads
        ldx #0
z_c:     lda ramcode,x           ; source is in the cart bank at $A800
        sta $0600,x
        inx
        cpx #RAMCODE_LEN
        bne z_c
        jmp $0600

        CPUSTOP                 ; the stop screen for a 6502 / 65C02 (6502 code, runs in place from the cart)

cart_init:                      ; the OS JSRs $BFFE during its init (on any CPU, 6502 included):
        rts                     ; nothing to set up, the work starts at start

; --- unpack routine: stored at $A800, runs at $0600 ------------------------
; Only relative branches (brl for far ones) and fixed addresses: the segment
; is linked for $A800 but executes at $0600; RUN() gives a label's run address.
; One table entry (8 bytes, mkcar.py "Packing"): dest bank, dest low/high,
; source bank (bit 7: raw), source low/high ($A000-$BFFF), end low/high (LZ:
; dest end & $FFFF; raw: byte count).
;
; Raw units go to bank 0 with a byte loop that skips $D000-$D7FF (the I/O
; page is only in bank 0; the 65C816 linear memory at $01-$FF:$D000 is
; ordinary RAM), everything else with MVN (7 cycles a byte). LZ units are
; LZ4 blocks (no end marker): literals are MVN'd from the cart window,
; matches are MVN'd inside the destination bank (MVN is a forward byte copy,
; so an overlapping match repeats a run). A unit never straddles a cart bank
; or a 64K destination bank, so Y never wraps in the middle of a unit and
; no bank switch is needed inside a stream.
; MVN leaves DBR = the destination bank: phk/plb (PBR = 0) restores DBR 0
; for the $A000 reads and the table.
RUN     = $0600
        .macro RELATCH
        sep #$20                ; MVN touching $D500-$D5FF (writes and reads) switches the
        .a8                     ; cart bank in Altirra: select our source bank again
        lda reg
        sta (reg)
        rep #$20
        .a16
        .endmacro
        .segment "RAMCODE"
ramcode:
        rep #$20
        .a16
        stz tix
        sep #$20
        .a8
z_entry:
        ldx tix
        lda TABLE_RAM,x
        sta ptr+2               ; destination bank
        sta RUN + (mvlit - ramcode) + 1         ; MVN operands: opcode, dest, src
        sta RUN + (mvl - ramcode) + 1
        sta RUN + (mvmat - ramcode) + 1
        sta RUN + (mvmat - ramcode) + 2         ; matches read the destination bank
        lda TABLE_RAM+1,x
        sta ptr
        lda TABLE_RAM+2,x
        sta ptr+1
        lda TABLE_RAM+3,x
        sta rawf
        and #$7F
        sta reg                 ; $D500 + bank (low byte = bank)
        lda #$D5
        sta reg+1
        lda reg                 ; bank as data too
        ldy #0
        sta (reg),y             ; address-latched and data-latched
        rep #$20
        .a16
        lda TABLE_RAM+4,x
        sta sip                 ; source address in the $A000 window
        lda TABLE_RAM+6,x
        sta yend                ; LZ: end address; raw: byte count
        txa
        clc
        adc #8
        sta tix
        sep #$20
        .a8
        lda ptr+2
        beq z_bank0              ; bank 0: byte loop (I/O page)
        lda rawf
        bmi z_rawmvn
        brl z_lz

z_rawmvn:
        ldx sip
        ldy ptr
        rep #$20
        .a16
        lda yend
        sta len
        cpy #$D600              ; a dest range touching $D500-$D5FF must not go through MVN:
        bcs z_rawfast           ; Altirra switches the cart bank when MVN writes there
        tya
        clc
        adc len
        bcs z_rawslow
        cmp #$D501
        bcc z_rawfast
z_rawslow:
        txa
        clc
        adc len
        sta ext                 ; source end
        stz ptr                 ; [ptr],y with ptr = bank:0000 and Y the dest offset
        sep #$20
        .a8
z_rs1:  lda a:0,x
        sta [ptr],y
        inx
        iny
        cpx ext
        bne z_rs1
        brl z_next
z_rawfast:
        lda len
        dec
mvlit:  .byte $54, $00, $00     ; mvn: dest bank patched, source bank 0 (the cart window)
        phk
        plb
        RELATCH
        brl z_next

        ; --- raw bytes into bank 0: skip the I/O page ($D000-$D7FF) ----
        ; skiplo/skiphi = the y values inside this chunk that land there;
        ; $FFFF/$FFFF means "none".
z_bank0:
        rep #$20
        .a16
        lda yend
        sta cnt
        lda #$FFFF
        sta skiplo
        sta skiphi
        lda ptr
        cmp #$D800
        bcs z_nospan             ; starts at/after the I/O page
        clc
        adc cnt
        bcs z_span               ; runs past the bank top: it spans the page
        cmp #$D001
        bcc z_nospan             ; ends at/before $D000
z_span:  lda #$D000
        sec
        sbc ptr
        sta skiplo
        lda #$D800
        sec
        sbc ptr
        sta skiphi
z_nospan:
        sep #$20
        .a8
        ldx sip
        ldy #0
z_copy:  lda a:0,x
        cpy skiplo
        bcc z_wr
        cpy skiphi
        bcc z_nxt
z_wr:    sta [ptr],y
z_nxt:   inx
        iny
        cpy cnt
        bne z_copy
z_next:
        rep #$20
        .a16
        lda tix
        cmp #TABLE_LEN          ; table length, not the whole code block
        sep #$20
        .a8
        bne z_again
        brl z_finish
z_again: brl z_entry

        ; --- LZ4 unit: X = source, Y = destination, A 16-bit -----------
z_lz:    ldx sip
        ldy ptr
        rep #$20
        .a16
z_tok:   lda a:0,x             ; token (and the next byte, ignored)
        inx
        and #$00FF
        sta tok
        lsr
        lsr
        lsr
        lsr                     ; literal count
        cmp #15
        bne z_l1
        sta len
z_e1:    lda a:0,x
        inx
        and #$00FF
        sta ext
        clc
        adc len
        sta len
        lda ext
        cmp #255
        beq z_e1
        lda len
z_l1:    cmp #0
        beq z_match
        sta len
        cpy #$D600              ; as for raw units: no MVN into $D500-$D5FF
        bcs z_litfast
        tya
        clc
        adc len
        bcs z_litslow
        cmp #$D501
        bcc z_litfast
z_litslow:
        txa
        clc
        adc len
        sta ext                 ; source end
        stz ptr                 ; [ptr],y: bank:0000 + Y (ptr+2 = dest bank)
        sep #$20
        .a8
z_ls1:  lda a:0,x
        sta [ptr],y
        inx
        iny
        cpx ext
        bne z_ls1
        rep #$20
        .a16
        bra z_litdone
z_litfast:
        lda len
        dec
mvl:    .byte $54, $00, $00     ; mvn: literals, dest bank patched, source bank 0 (cart window)
        phk
        plb
        RELATCH
z_litdone:
        cpy yend
        beq z_lzdone
z_match: lda a:0,x             ; offset
        inx
        inx
        sta moff
        lda tok
        and #$000F
        cmp #15
        bne z_m1
        sta len
z_e2:    lda a:0,x
        inx
        and #$00FF
        sta ext
        clc
        adc len
        sta len
        lda ext
        cmp #255
        beq z_e2
        lda len
z_m1:    clc
        adc #3                  ; match length - 1 (MVN count) = nibble + 4 - 1
        stx sip                 ; keep the source pointer
        pha
        tya
        sec
        sbc moff
        tax                     ; X = Y - offset
        pla
mvmat:  .byte $54, $00, $00     ; mvn: both banks = the destination bank
        phk
        plb
        RELATCH
        ldx sip
        cpy yend
        beq z_lzdone
        brl z_tok
z_lzdone:
        sep #$20
        .a8
        brl z_next

z_finish:
        lda #$80                ; disable: address $D580, data $80
        sta CARTDIS
        .ifdef BOOTDIAG
        lda #$C4                ; green: payload copied, entering launcher
        .else
        lda #$00
        .endif
        sta COLBK
        sep #$10                ; hold it a moment at 14 MHz so it is visible
        .i8
        lda #2
        sta cnt
z_h1:    ldx #0
z_h2:    ldy #0
z_h3:    dey
        bne z_h3
        dex
        bne z_h2
        dec cnt
        bne z_h1
        rep #$10
        .i16
        sep #$30
        .a8
        .i8
        sec
        xce                     ; back to emulation
        jmp LAUNCH

table:
        .include "build/car_table.inc"
table_end:
RAMCODE_LEN = table_end - ramcode
TABLE_LEN = table_end - table
TABLE_RAM = $0600 + (table - ramcode)

        .segment "HEADER"
        .word start             ; $BFFA: start address (the OS jumps here after its init)
        .byte $00               ; $BFFC: cart present
        .byte $04               ; $BFFD: bit 2 = start the cart; bit 0 clear = no disk boot; bit 7 clear = not diagnostic
        .word cart_init         ; $BFFE: init address (JSR'd by the OS)
