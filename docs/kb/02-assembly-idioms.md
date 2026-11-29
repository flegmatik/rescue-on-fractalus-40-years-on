# 6502 Assembly Techniques & Idioms

Practical patterns for the 6502 as used on the Atari. Everything here assumes the
instruction set in [01 — 6502 ISA](01-6502-isa.md) and the memory map in
[03 — Hardware](03-atari-hardware.md). Zero-page (`zp`) pairs are shown as `lo`/`hi`;
multi-byte values are little-endian.

## 16-bit arithmetic

### Addition

`dst = dst + src`, where each is a 2-byte little-endian value:

```asm
    clc
    lda dst
    adc src
    sta dst
    lda dst+1
    adc src+1
    sta dst+1
```

To add an immediate 16-bit constant, add the low byte with `ADC #<const` and the
high byte with `ADC #>const` (the carry propagates). For a 24-bit add, repeat the
`lda/adc/sta` over three bytes.

### Subtraction

`dst = dst - src`:

```asm
    sec
    lda dst
    sbc src
    sta dst
    lda dst+1
    sbc src+1
    sta dst+1
```

Borrow propagates through `SBC` because `SBC` subtracts `M + (1-C)`. If the
result goes negative, `C=0` at the end.

### Increment / decrement

16-bit increment by one:

```asm
    inc lo
    bne done
    inc hi
done
```

16-bit decrement by one:

```asm
    lda lo
    bne dec_lo
    dec hi
dec_lo
    dec lo
```

The `lda lo / bne` test avoids the classic bug of testing flags *after* `dec lo`
has already wrapped. A 24-bit pointer increment is the same idea with a third
byte:

```asm
    inc ptr
    bne done
    inc ptr+1
    bne done
    inc ptr+2
done
```

### Compare

Unsigned 16-bit compare, `a < b`:

```asm
    lda a_lo
    cmp b_lo
    lda a_hi
    sbc b_hi
    bcc a_less      ; C=0 -> a < b
```

`CMP` low sets C for the borrow into the high-byte `SBC`, so this is a true
16-bit subtract with the result discarded. After it, `C=1` means `a >= b`,
`Z=1` (and C=1) means equal. A cheaper equality-only test:

```asm
    lda a_lo
    cmp b_lo
    bne not_equal
    lda a_hi
    cmp b_hi
    bne not_equal
```

## Block memory operations

### Copy 256 bytes

Forward copy of one page; `X` wraps from `$FF` to `$00` and terminates:

```asm
    ldx #0
copy
    lda src,x
    sta dst,x
    inx
    bne copy
```

This works only when source and destination have the same page offset. For
arbitrary ranges, use a zero-page pointer pair and a page counter:

```asm
    ldy #0
    ldx #pages
page_loop
    lda (src),y
    sta (dst),y
    iny
    bne page_loop
    inc src+1
    inc dst+1
    dex
    bne page_loop
```

If the ranges overlap and the destination is above the source, copy **backwards**
(high address to low) or the source will be overwritten before it is read.

### Fill memory

```asm
    lda #0
    ldx #0
fill
    sta $0400,x
    inx
    bne fill
```

For a non-page-sized block use a 16-bit pointer plus a count, or unroll by
storing a whole page with `STX`/`STA` and adjusting the base with self-modifying
code (see [below](#timing-and-optimisation)).

## Indexed table lookup

Byte table:

```asm
    ldx #index
    lda table,x
```

Word (pointer) table, 2 bytes per entry:

```asm
    txa
    asl             ; index * 2
    tay
    lda table,y
    sta ptr
    lda table+1,y
    sta ptr+1
```

`ASL` sets C if the index exceeds 127 — for more than 128 entries use a table of
page-aligned high bytes, or split the table, or use `(zp),Y` with a precomputed
base. A 6502 `JMP (ptr)` cannot cross a page boundary in the vector: a vector at
`$xxFF` fetches its high byte from `$xx00` instead of `$xx+1:00`. Keep indirect
vectors away from page ends (or use the `RTS` trick below).

Character/colour lookup tables are the standard way to avoid branches:

```asm
    ldx colour
    lda palette,x
    sta colpf0
```

## Indirect jumps and calls

### JMP (addr)

```asm
    jmp (vector)     ; vector = 2-byte address in RAM
```

Useful for hooks and dispatch tables. Remember the `$xxFF` page-wrap bug.

### Dispatch table

```asm
dispatch
    asl             ; A = routine number
    tay
    lda jump_table,y
    sta vector
    lda jump_table+1,y
    sta vector+1
    jmp (vector)
```

### JSR through a pointer (RTS trick)

The 6502 has no `JSR (addr)`. Push the target address minus one, then `RTS`; the
`RTS` increments the pulled address and jumps to the target:

```asm
    lda #>(target-1)
    pha
    lda #<(target-1)
    pha
    rts             ; jumps to target
```

To call a routine and return to the caller, push `routine-1`; the routine's own
`RTS` then uses the original return address, which is still on the stack below
the pushed target:

```asm
    lda #>(routine-1)
    pha
    lda #<(routine-1)
    pha
    rts             ; jumps to routine; its RTS returns to caller
```

The same trick implements a computed `JMP`: push `target-1`, `RTS`, and the
"return" simply continues at the target. A plain `JMP` is cheaper where the
address is known.

## Loop counting

### DEY / BNE

The fastest 8-bit countdown; runs 256 times when `Y` starts at 0:

```asm
    ldy #count
loop
    ; body
    dey
    bne loop
```

`DEY`/`BNE` is 5 cycles per taken iteration (2 for `DEY` plus 3 for the taken
`BNE`) plus the body; prefer `Y` when the body does not need it.

### CPX / CPY loops

When the body needs `Y`, count with `X` (or vice versa):

```asm
    ldx #0
loop
    lda (src),y
    sta (dst),y
    iny
    inx
    cpx #length
    bne loop
```

### Nested loops

Use two registers, or a memory counter if the body clobbers both:

```asm
    ldy #rows
outer
    ldx #cols
inner
    ; body using X
    dex
    bne inner
    dey
    bne outer
```

If the inner body destroys `Y`, save it (`tya`/`pha` … `pla`/`tay`) or keep the
outer counter in a zero-page byte and `dec`/`bne` it. A `DEC`/`BNE` loop is the
only option when all registers are busy, and it is slower (5+3 cycles).

## Signed vs unsigned compares

After `CMP`, the flags describe `reg - M`:

| Test (unsigned) | Branch | Meaning |
|---|---|---|
| equal | `BEQ` | `reg == M` |
| not equal | `BNE` | `reg != M` |
| `reg < M` | `BCC` | borrow, C=0 |
| `reg >= M` | `BCS` | no borrow, C=1 |
| `reg > M` | `BEQ`/`BCS` pair | `BCS` then `BNE` |
| `reg <= M` | `BCC`/`BEQ` pair | `BCC` then `BEQ` |

For **signed** values, `BCC`/`BCS` are wrong because negative numbers look like
large unsigned values. The sign of the difference is in `N`, but `N` is only
valid when `V=0`; if the subtraction overflows, the sign is inverted. Robust
8-bit signed compare:

```asm
    cmp #bound
    bvc no_overflow
    eor #$80        ; correct N when V=1
no_overflow
    bmi less        ; signed A < bound
```

When the operands are known to be within ±127 of each other, the short form
`cmp #bound / bmi less` is valid (no overflow possible).

For 16-bit signed compare, compare high bytes first; if they differ, the sign of
the high-byte difference is the sign of the whole difference:

```asm
    lda a_hi
    cmp b_hi
    bne high_differs
    lda a_lo
    cmp b_lo
    bcc a_less      ; low bytes decide
    ; ... equal or greater
high_differs
    bmi a_less      ; a_hi < b_hi (signed) -> a < b
```

This `BPL`/`BMI`-after-high-byte idiom is the usual way to range-check a signed
16-bit coordinate against a signed limit. It assumes the difference fits in
signed 16 bits (no overflow); across the full `$8000–$7FFF` range the sign of the
high-byte difference can be inverted by overflow, so add the `BVC`/`EOR #$80`
correction if the operands can straddle the extremes.

The 6502 has no signed branch instructions; `BPL`/`BMI` test `N`, not a signed
comparison result.

## Stack usage

### Saving and restoring registers

```asm
    pha
    txa
    pha
    tya
    pha
    ; ... body ...
    pla
    tay
    pla
    tax
    pla
```

Order must be symmetric. Inside an interrupt handler this is mandatory before
calling any OS routine; `P` is saved separately with `PHP`/`PLP` if the handler
changes flags:

```asm
    php
    pha
    ; ...
    pla
    plp
    rti
```

### Passing parameters on the stack

Push arguments before `JSR`; inside, `TSX` and address them above the return
address. At entry `S` points at the next free byte, just below the pushed return
address, so the return low byte is at `$0101+S` and the first argument above it
at `$0103+S`:

```asm
    lda #arg
    pha
    jsr routine
    pla             ; caller removes the argument (or routine does)
    ...

routine
    tsx
    lda $0103,x     ; $0101+S = ret lo, $0102+S = ret hi, $0103+S = arg
    sta temp
    rts
```

This is position-dependent: if the routine pushes anything before reading, the
offset changes. For more than a couple of parameters, a zero-page block or a
fixed parameter page is faster and less error-prone.

The stack is only 256 bytes and shares page `$0100` with the OS; deep recursion
or large `PHA` loops can silently wrap and corrupt the return chain.

## Multiplication and division

### Powers of two

`ASL` multiplies by 2, `LSR` divides by 2 (unsigned). For 16-bit values, shift
through the carry (the two blocks below are independent alternatives, not a
sequence):

```asm
    asl lo
    rol hi          ; *2

    lsr hi
    ror lo          ; /2 (unsigned)
```

Signed division by two needs the sign preserved — arithmetic shift right is a
`CMP #$80` / `ROR` sequence or a sign-fixup after `LSR`:

```asm
    lda hi
    cmp #$80
    ror hi
    ror lo
```

`ASL`/`LSR` also set `C` to the bit shifted out, which is useful for serialising
bits or testing bit 7 / bit 0.

### Shift-add multiply (8×8 → 16)

```asm
; product = multiplicand * multiplier
; multiplicand, multiplier: 8-bit; product: 16-bit
    lda #0
    sta product
    sta product+1
    sta multiplicand+1
    ldx #8
mul_loop
    lsr multiplier
    bcc mul_skip
    clc
    lda product
    adc multiplicand
    sta product
    lda product+1
    adc #0
    sta product+1
mul_skip
    asl multiplicand
    rol multiplicand+1
    dex
    bne mul_loop
```

Eight iterations, roughly 180–330 cycles depending on the number of set bits
(about 23 cycles for a clear bit and 41 for a set one, including loop overhead).
For a fixed multiplier, replace the loop with shifts and adds (`x*3 = x*2 + x`,
`x*5 = x*4 + x`, `x*10 = (x*2 + x)*2`, etc.). Table-driven multiplication
(256-byte squares table, `ab = (a²+b²-(a-b)²)/2`) is faster but needs a 512-byte
table and 16-bit subtracts.

### Division

Repeated subtraction is simple but slow. Shift-subtract long division is the
general method; for games, restrict divisors to constants and use reciprocal
multiply tables, or keep positions in units that make division a shift.

## Bit manipulation

```asm
    lda flags
    ora #%00000100     ; set bit 2
    sta flags

    lda flags
    and #%11111011     ; clear bit 2
    sta flags

    lda flags
    eor #%00000100     ; toggle bit 2
    sta flags
```

On the NMOS 6502 there is no instruction that sets, clears, or toggles an
arbitrary bit of memory in place; you must load, modify, and store (`LDA` /
`ORA` / `STA`) as above. The read-modify-write shifts (`ASL`, `LSR`, `ROL`,
`ROR`) act on a whole byte and cannot target one bit, but they do avoid a
separate `STA`. `BIT` tests without modifying `A`, yet it cannot change memory.

### BIT

`BIT` sets `Z` from `A & M`, `N` from bit 7 of `M`, and `V` from bit 6 of `M`.
It does not modify `A`:

```asm
    lda #%00000001
    bit flags          ; Z=1 if bit 0 clear; N/V from bits 7/6 of flags
    beq bit_clear
```

`BIT` is the cheapest way to test a mask without destroying `A`, and the only
instruction that reads bits 6/7 of memory into flags without a load. On the
6502 there is no `BIT #immediate` (the 65C02 adds one).

`TRB`/`TSB` (65C02 only) clear/set memory bits using `A` as the mask without
changing `A`; on NMOS use `LDA`/`AND`/`STA`.

## Assembler conventions

The three assemblers most used for Atari code differ mainly in directives and
label syntax; the instruction mnemonics are the same.

### MADS (Mad Assembler)

- Origin: `*=$2000` or `ORG $2000`.
- Data: `.byte`/`.by`, `.word`/`.wo`, `.dta` for mixed byte/string data.
- Local labels: `?loop` or `.local`; anonymous labels `@`/`@+`.
- Segments and banks with `OPT`; `RUN`, `INI`, `PROC` for relocatable blocks.
- Includes: `ICL "file.asm"`; macros with `.macro`/`.endm`.

```asm
        *=$2000
start   lda #$00
        sta $D40A
        rts
```

### ca65

- Segments: `.segment "CODE"`, `.segment "DATA"`; linker config decides the
  address. `.org $2000` only inside a segment for absolute placement.
- Data: `.byte`, `.word`, `.res`, `.asciiz`.
- Cheap locals: `@loop`; scoped labels use `.proc`/`.endproc`.
- Expressions: `<label` / `>label` for low/high bytes, `#<label`.
- Macros: `.macro name ... .endmacro`; `.include "file.inc"`.

```asm
        .segment "CODE"
start:  lda #$00
        sta $D40A
        rts
```

### ATASM

- Origin: `ORG $2000` or `*= $2000`.
- Data: `.byte`, `.word`, `.dbyt` (big-endian word).
- Labels at column 1, no colon required; `:` also accepted.
- Local labels: `.local`/`.endlocal`; no cheap-local `@` convention.
- Includes: `.include "file.asm"`.

For all three: `#$xx` is an immediate, `$xxxx` an address, `<`/`>` extract
low/high bytes, and `*` is the current PC in expressions.

## Timing and optimisation

- **Zero page first.** `LDA $80` is 3 cycles / 2 bytes; `LDA $0080` is
  4 cycles / 3 bytes. Inner-loop pointers, counters and temporaries belong in
  page zero.
- **Avoid page crossings.** `LDA addr,X` costs +1 cycle when `addr+X` crosses a
  page. Align hot tables and screen buffers to `$xx00`, or keep the index range
  within one page. Branches also cost +1 when taken across a page.
- **Unroll small loops.** Removing `DEY/BNE` from a 4-instruction loop saves
  5 cycles per iteration at the cost of code size. Unroll 4× or 8× for blitters.
- **Use `ASL`/`LSR` for ×2/÷2** rather than a multiply routine; use
  `ASL`/`ROL` chains for constant multiples.
- **Prefer `INX`/`DEX` over `INC zp`/`DEC zp`** when the value can live in a
  register: 2 cycles vs 5.
- **Self-modifying code** (patching the operand byte of a `LDA abs,X` or the
  address of a `JMP`) saves an index or a pointer load, but:
  - it must run from RAM (not ROM/cartridge);
  - it breaks re-entrancy, banked code and ROM-resident routines;
  - it is invisible to the assembler's relocation and to debuggers;
  - it fails on write-protected memory and confuses ANTIC if the patched bytes
    are also screen data.
  Use it in inner loops where the cycle count matters, and document it.
- **ANTIC steals cycles.** When display DMA is on, the CPU is halted for many
  cycles per line; a routine timed with the screen off runs ~30% faster than
  with it on. Time-critical code (DLIs, raster effects) must budget for DMA
  and use `WSYNC` ([03](03-atari-hardware.md#dma-and-halt)).
- **`WSYNC` is a bus wait, not a delay loop.** `STA WSYNC` halts the CPU until
  the start of the next scan line; use it to align raster writes instead of
  cycle-counting `NOP`s.
- **Cycle counting:** the table in [01](01-6502-isa.md#full-opcode-table) gives
  base cycles; add the page-cross and branch penalties listed there. A `NOP` is
  the standard 2-cycle filler; `BIT $xxxx` is a 4-cycle filler that does not
  touch registers.
