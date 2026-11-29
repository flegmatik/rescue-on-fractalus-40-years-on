# Antonia 2 — RAM, Turbo & Flash Registers

**Antonia 2** is an FPGA CPU/RAM accelerator for the XL/XE. It provides up to
16 MB of linear RAM, standard banked expansions (64 KB–1 MB and Axlon), several
OS and BASIC ROM slots, flash and serial-EEPROM storage, VBXE glue, hardware
16-bit multiply/divide, and a colour-cycle synchroniser. This file transcribes
the register set from the Rev. 1.4 (08.2026) manual.

The manual writes the registers as 24-bit `bank:offset` addresses such as
`$FF:F000`, i.e. `$FFF000` in linear notation. That notation is preserved here.
These are not ordinary 16-bit 6502 addresses, and the extracted manual does not
describe the CPU-side mapping; consult the installation documentation for how
the register page is reached.

## Register map

| Address | Name | Access | Function |
|---|---|---|---|
| `$FF:F000` | `CONF0` | R/W | OS slot, HIRAM, banked-memory size |
| `$FF:F001` | `CONF1` | R/W | turbo, Axlon size, BASIC slot, flash, VBXE |
| `$FF:F002` | `I2C` | R/W | flash write enable and serial EEPROM |
| `$FF:F003` | `BRST` | W | disable the reset-time BIOS ROM |
| `$FF:F003` | `NMIEN` | R | shadow of ANTIC's `NMIEN` |
| `$FF:F004` | `ANTBN` | R/W | ANTIC linear-memory bank |
| `$FF:F005` | `WCYCLE` | W | stop the CPU until a colour cycle |
| `$FF:F008–$FF:F00B` | `DIV` | R/W | 16/16-bit hardware divider |
| `$FF:F00C–$FF:F00F` | `MUL` | R/W | 16×16-bit hardware multiplier |

`$FF:F006` and `$FF:F007` are not documented. `BRST` and `NMIEN` share an
address because one is the write side and the other the read side.

## CONF0 — `$FF:F000`

Default: **`%00001100`** (OS slot 0, HIRAM on, EXP = `100` = 1024 KB).

| Bit | 7 | 6 | 5 | 4 | 3 | 2 | 1 | 0 |
|---|---|---|---|---|---|---|---|---|
| Name | `OS3` | `OS2` | `OS1` | `OS0` | `HIRAM` | `EXP2` | `EXP1` | `EXP0` |
| Default | 0 | 0 | 0 | 0 | 1 | 1 | 0 | 0 |

- **`OS3:0`** (bits 7–4) select the OS ROM slot (up to sixteen slots; the
  manual does not enumerate their contents).
- **`HIRAM`** (bit 3) enables linear memory above `$00:FFFF`.
- **`EXP2:0`** (bits 2–0) select the banked-memory size:

| `EXP2` | `EXP1` | `EXP0` | Size | `ANTIC`/CPU separation | Linear memory available |
|---|---|---|---|---|---|
| 0 | 0 | 0 | 0 | − | 16 MB |
| 0 | 0 | 1 | 64 KB | + | 15 MB |
| 0 | 1 | 0 | 128 KB | + | 15 MB |
| 0 | 1 | 1 | 512 KB | + | 15 MB |
| 1 | 0 | 0 | 1024 KB | − | 15 MB |
| 1 | 0 | 1 | 192 KB | − | 15 MB |
| 1 | 1 | 0 | 256 KB | − | 15 MB |
| 1 | 1 | 1 | Axlon | − | 12 MB or 14 MB |

In the "separation" column, `+` is the manual's notation for separate
ANTIC/CPU access and `−` for no separation. `EXP = 111` selects Axlon mode; the
2 MB/4 MB choice and the resulting linear size come from `AXSIZE` in `CONF1`.

## CONF1 — `$FF:F001`

Default: **`%00000100`** (turbo off, Axlon 2 MB, BASIC slot 0, `HIROM` on,
`VBADR` = `$D6xx`, VBXE disabled).

| Bit | 7 | 6 | 5 | 4 | 3 | 2 | 1 | 0 |
|---|---|---|---|---|---|---|---|---|
| Name | `TURBO` | `AXSIZE` | `BAS2` | `BAS1` | `BAS0` | `HIROM` | `VBADR` | `VBENA` |
| Default | 0 | 0 | 0 | 0 | 0 | 1 | 0 | 0 |

- **`TURBO`** (bit 7) switches the system clock to 14 MHz (the auxiliary-output
  description gives 14.19 MHz PAL / 14.32 MHz NTSC, against 1.77/1.79 MHz
  normal). It only works when the ROM jumper is closed; with the jumper open
  the motherboard OS is active and turbo is disabled.
- **`AXSIZE`** (bit 6) selects the Axlon expansion size when `EXP = 111`:

| `AXSIZE` | Axlon size | Linear memory available |
|---|---|---|
| 0 | 2 MB | 14 MB |
| 1 | 4 MB | 12 MB |

- **`BAS2:0`** (bits 5–3) select the BASIC ROM slot (up to eight slots; the
  manual does not enumerate them).
- **`HIROM`** (bit 2) enables flash mapping in `$F0:0000–$F7:FFFF` — the
  manual calls it "HIgh ROm Mirror".
- **`VBADR`** (bit 1) selects the VBXE I/O page: 0 = `$D6xx`, 1 = `$D7xx`.
  See [10 — VBXE](10-vbxe.md#core-registers).
- **`VBENA`** (bit 0) enables hardware support for the installed VBXE.

### ROM jumper

The board's 1–2 jumper controls which OS is used:

| Jumper 1–2 | Effect |
|---|---|
| Open | motherboard OS ROM active; TURBO mode disabled |
| Closed | OS ROM slot selected by `CONF0` active |

Pin 3 of the same header is `CASINH`. The jumper is a hardware precondition,
not a software setting: clearing `TURBO` is always safe, but setting it does
nothing while the jumper is open.

## I2C — `$FF:F002`

| Bit | 7 | 6 | 5 | 4 | 3 | 2 | 1 | 0 |
|---|---|---|---|---|---|---|---|---|
| Name | — | — | — | — | — | `FWEN` | `SCL` | `SDA` |

- **`FWEN`** (bit 2) enables writes to the flash memory. With it clear, flash
  writes are disabled.
- **`SCL`** (bit 1) and **`SDA`** (bit 0) give access to the serial EEPROM that
  stores the board's settings.

Bits 7–3 are unused. The manual does not specify the electrical protocol beyond
the two clock/data lines; use the board's documented bit-bang sequence.

## BRST — `$FF:F003` (write)

Writing **any** value disables the BIOS ROM that the board substitutes for the
OS ROM during a hardware reset. It affects only that reset-time substitution,
not the normal OS slot selected by `CONF0`.

## NMIEN — `$FF:F003` (read)

| Bit | 7 | 6 | 5–0 |
|---|---|---|---|
| Name | `DLI` | `VBL` | 0 |

A read-only shadow of ANTIC's `NMIEN` (`$D40E`): bit 7 is the DLI enable and
bit 6 the VBI enable. The remaining bits read 0. This lets software see ANTIC's
interrupt enables without touching the ANTIC register. For the interrupt
vectors themselves see [08 — OS](08-os-vectors-cio.md#interrupt-vectors).

## ANTBN — `$FF:F004`

Linear-memory bank number for ANTIC. The register is **cleared by a hardware
reset**. It selects the linear-memory bank that ANTIC sees; pair it with
`HIRAM`/`EXP` in `CONF0` when setting up linear memory.

## WCYCLE — `$FF:F005` (write)

Writing a value in the range **0–227** stops the CPU until the next colour
cycle with that number. Values **228–255 are ignored**. The usable range matches
the 228 colour cycles of a scan line; cycle 227 is the last one.

```asm
; halt the CPU until colour cycle 100 of the next line
    lda #100
    sta $FFF005            ; WCYCLE
```

This is a raster-synchronisation aid, not a timer: the CPU is stopped, so it
costs exactly the cycles you asked to skip.

## DIV — `$FF:F008–$FF:F00B`

A 16/16-bit divider. On a write, the low two bytes are the dividend and the
high two bytes the divisor; on a read, the low two bytes are the quotient and
the high two bytes the remainder. On the little-endian 6502 that gives:

| Address | Write | Read |
|---|---|---|
| `$FF:F008` | dividend low | quotient low |
| `$FF:F009` | dividend high | quotient high |
| `$FF:F00A` | divisor low | remainder low |
| `$FF:F00B` | divisor high | remainder high |

```asm
; 16-bit divide: $1000 / $0010 -> quotient $0100, remainder 0
    lda #$00
    sta $FFF008            ; dividend low
    lda #$10
    sta $FFF009            ; dividend high
    lda #$10
    sta $FFF00A            ; divisor low
    lda #$00
    sta $FFF00B            ; divisor high

    lda $FFF008            ; quotient low
    sta quotient
    lda $FFF009            ; quotient high
    sta quotient+1
    lda $FFF00A            ; remainder low
    sta remainder
    lda $FFF00B            ; remainder high
    sta remainder+1
```

The manual does not define the result of division by zero; check the divisor in
software before starting the operation.

## MUL — `$FF:F00C–$FF:F00F`

A 16×16-bit multiplier. On a write, the low two bytes are one factor and the
high two bytes the other; on a read, all four bytes are the 32-bit product:

| Address | Write | Read |
|---|---|---|
| `$FF:F00C` | factor 1 low | product byte 0 (least significant) |
| `$FF:F00D` | factor 1 high | product byte 1 |
| `$FF:F00E` | factor 2 low | product byte 2 |
| `$FF:F00F` | factor 2 high | product byte 3 (most significant) |

```asm
; $1234 * $0010 = $00012340
    lda #$34
    sta $FFF00C            ; factor 1 low
    lda #$12
    sta $FFF00D            ; factor 1 high
    lda #$10
    sta $FFF00E            ; factor 2 low
    lda #$00
    sta $FFF00F            ; factor 2 high

    lda $FFF00C            ; product bytes, little-endian
    sta product
    lda $FFF00D
    sta product+1
    lda $FFF00E
    sta product+2
    lda $FFF00F
    sta product+3
```

Both operations run in hardware; they are much faster than the shift-add and
restoring-division routines in
[02 — Assembly](02-assembly-idioms.md#multiplication-and-division).

## Auxiliary outputs

The board exposes six named auxiliary signals:

| Output | Signal | Meaning |
|---|---|---|
| 1 | `$00:D6xx` / `$00:D7xx` | I/O page decoder for VBXE |
| 2 | `SHALT` | synchronised `HALT`: 0 = ANTIC cycle, 1 = CPU cycle |
| 3 | `BANK0` | bank address: 0 = bank `$00`, 1 = bank `$01`–`$FF` |
| 4 | `SYNC` | program-instruction fetch: 0 = other, 1 = fetch |
| 5 | `EMU` | emulation mode: 0 = native, 1 = emulation (the source labels this item `5-E`) |
| 6 | `TURBO` | system clock: 0 = 1.77/1.79 MHz, 1 = 14.19/14.32 MHz |

The source labels item 5 `5-E`; the table reads `E` as the signal name, with
the two functions (emulation mode and turbo clock) kept distinct as described.

**Electrical warning:** all signals are 3.3 V LVTTL **without any protection**.
Applying more than **4.12 V**, or a load exceeding **25 mA**, may permanently
damage the board.

## Programming notes

- **Turbo changes CPU timing.** `TURBO` raises the 6502 clock to
  14.19/14.32 MHz. Re-time delay loops and cycle-counted raster code rather
  than assuming that a loop calibrated for 1.77/1.79 MHz still takes the same
  wall-clock time.
- **Turbo needs the ROM jumper.** With the 1–2 jumper open the motherboard OS
  is active and turbo is disabled regardless of `CONF1` bit 7.
- **VBXE must be enabled explicitly.** `VBENA` powers up clear, and `VBADR`
  powers up selecting `$D6xx`. Set both before touching `Dx40`–`Dx5F`; see
  [10 — VBXE](10-vbxe.md#core-registers).
- **`HIRAM` and expansion size interact.** `HIRAM` enables memory above
  `$00:FFFF`; `EXP2:0` reserves 0–1 MB for a standard banked expansion and
  leaves 15 MB linear (or 12/14 MB in Axlon mode). Set `ANTBN` so ANTIC sees the
  intended bank.
- **The register page has read/write aliases.** `$FF:F003` is `BRST` on write
  and `NMIEN` on read. Do not read `BRST` expecting the last value written.
- **Flash writes are gated.** Set `FWEN` only for the duration of a flash
  update, and clear it afterwards. `HIROM` controls whether the flash appears
  at `$F0:0000–$F7:FFFF`.
- **`WCYCLE` stops the CPU.** It is useful for exact raster alignment but
  dangerous in a VBI or DLI where the CPU must return promptly; values outside
  0–227 are silently ignored, so a bad value does not hang the machine.

Related hardware: the PIA and `PORTB` banking in
[03 — Hardware](03-atari-hardware.md#hardware-register-blocks), the ANTIC
registers and DMA in [04 — ANTIC](04-antic-graphics.md#antic-registers), and
the VBXE register page in [10 — VBXE](10-vbxe.md#core-registers).
