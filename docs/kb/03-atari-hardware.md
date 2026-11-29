# Atari Hardware & Memory Map

The Atari 8-bit is a 6502 system surrounded by four custom chips. Understanding
which chip owns which address range — and that ANTIC, not the CPU, controls the
bus — is the basis for every raster and sound effect. Register-level detail is in
[ANTIC](04-antic-graphics.md), [GTIA/P/M](05-gtia-player-missile.md) and
[POKEY](06-pokey-audio.md).

## Chip layout

### 6502 CPU

The main processor runs at **1.7897725 MHz (NTSC)** or **1.773447 MHz (PAL)** —
one machine cycle per colour clock pair, 114 cycles per scan line (NTSC). It has
the full 64 KB address space, but large parts are ROM or hardware registers. It
also has a `HALT` input which lets ANTIC stop it cycle by cycle.

### ANTIC

ANTIC ("Alphanumeric Television Interface Controller") is the display processor
and the **bus master**. It reads the display list, fetches playfield and
player/missile data by DMA, generates the address/refresh signals for the DRAM,
and drives the video timing. It has its own small instruction set (the display
list) that runs continuously, independent of the 6502. Its registers are at
`$D400–$D40F`.

### GTIA / CTIA

GTIA ("George's Television Interface Adapter") is the video output chip: it
turns the playfield and player/missile data from ANTIC into colours and the
final composite/luma signal, and it contains the collision detection, the
console-key inputs and the potentiometer/trigger inputs. CTIA is the earlier
version without the three GTIA-only graphics modes (9/10/11). Registers at
`$D000–$D01F`.

### POKEY

POKEY handles sound (four channels), the keyboard scan and debounce, the eight
paddle inputs, the serial I/O bus (SIO), and several timers/IRQ sources. It also
contains the polynomial noise generators and the `RANDOM` register. Registers at
`$D200–$D20F` (mirrored through `$D2FF`).

### PIA (6520)

The Peripheral Interface Adapter drives the controller jacks (joysticks, paddles
via POKEY), the cassette motor and audio, and on XL/XE the `PORTB` memory/bank
control that maps OS, BASIC and cartridges. Registers at `$D300–$D303`.

## Memory map

The map below is the 6502's view. "Program RAM" size and top depend on the
machine and DOS: a stock 48K Atari has RAM to `$BFFF` minus whatever the OS
reserves; a 16K 400/600 stops around `$3FFF`. `RAMTOP` (`$006A`) and `MEMTOP`
(`$02E5/$02E6`) hold the current top.

| Range | Decimal | Contents |
|---|---|---|
| `$0000–$00FF` | 0–255 | Page zero: OS variables, zero-page registers, fast scratch RAM |
| `$0100–$01FF` | 256–511 | 6502 stack (fixed page) |
| `$0200–$02FF` | 512–767 | OS shadow registers, RAM vectors, IOCBs, DLI/VBI vectors |
| `$0300–$03FF` | 768–1023 | OS variables, buffers, cassette/disk workspace |
| `$0400–$7FFF` | 1024–32767 | User/program RAM (actual top varies) |
| `$8000–$9FFF` | 32768–40959 | Left cartridge (16 KB carts) or RAM |
| `$A000–$BFFF` | 40960–49151 | BASIC ROM (when enabled), left cartridge (8 KB), or RAM |
| `$C000–$CFFF` | 49152–53247 | OS ROM (XL/XE 16 KB OS); unused/RAM on 400/800 |
| `$D000–$D7FF` | 53248–55295 | Hardware registers (GTIA, POKEY, PIA, ANTIC, cart, VBXE) |
| `$D800–$DFFF` | 55296–57343 | Floating-point ROM / OS ROM (400/800 and XL OS) |
| `$E000–$FFFF` | 57344–65535 | OS ROM: character set at `$E000`, vectors at `$FFFA–$FFFF` |

The 400/800 OS occupies `$D800–$FFFF` (10 KB); the XL/XE OS occupies
`$C000–$FFFF` (16 KB) with the hardware window at `$D000–$D7FF` overlaid. A
cartridge at `$A000` (BASIC) or `$8000` is banked out via `PORTB` (`$D301`).

### Hardware register blocks

| Range | Decimal | Chip / area |
|---|---|---|
| `$D000–$D01F` | 53248–53279 | GTIA/CTIA (mirrored through `$D0FF`) |
| `$D100–$D1FF` | 53504–53759 | Unused / not user-alterable |
| `$D200–$D20F` | 53760–53775 | POKEY (mirrored through `$D2FF`) |
| `$D300–$D30F` | 54016–54031 | PIA (`PORTA`/`PORTB`/`PACTL`/`PBCTL` at `$D300–$D303`; mirrors through `$D30F`) |
| `$D400–$D40F` | 54272–54287 | ANTIC (mirrored through `$D4FF`) |
| `$D500–$D5FF` | 54528–54783 | Cartridge bank-select (left cart `$D500`, right cart `$D580`) |
| `$D600–$D6FF` | 54784–55039 | PBI / VBXE I/O window (VBXE can be `$D6xx` or `$D7xx`) |
| `$D700–$D7FF` | 55040–55295 | PBI / VBXE I/O window |

The custom chips decode only a few low address bits, so each block repeats every
`$100` bytes (and some every `$10`). Use the lowest, canonical address; writes to
the mirrors usually work but are not guaranteed across upgrades.

`PORTB` (`$D301`) is special on XL/XE. Bit 0 enables the OS ROM (1 = on), bit 1
disables BASIC (1 = off), bits 2–3 select one of four 16 KB extended-RAM banks,
and bits 4–5 switch the CPU and ANTIC respectively into that bank at
`$4000–$7FFF`. Bit 7 maps RAM over the self-test ROM at `$5000–$57FF` when set.
Changing `PORTB` without care can swap out the code that is running.

Detailed maps: [ANTIC `$D4xx`](04-antic-graphics.md#antic-registers),
[GTIA `$D0xx`](05-gtia-player-missile.md#register-map),
[POKEY `$D2xx`](06-pokey-audio.md#register-map).

## DMA and HALT

ANTIC and the 6502 share the same memory bus. Whenever ANTIC needs memory it
asserts `HALT`; the CPU stops at the end of its current cycle and the bus is
given to ANTIC for one or more cycles. The CPU then resumes where it left off.
The halt is **per cycle**, not per instruction or per line, but the net effect is
that the CPU sees fewer than 114 cycles per scan line.

ANTIC steals cycles for:

| DMA source | Controlled by | Typical cost |
|---|---|---|
| DRAM refresh | always on | 5 cycles per line |
| Display list fetch | `DMACTL` bit 5 (`$20`) | 1–3 bytes per line/instruction |
| Playfield fetch | `DMACTL` bits 0–1 | 10–48 bytes per line, depending on mode/width |
| Player/missile fetch | `DMACTL` bits 2–3 + `GRACTL` | 1 byte per player/missile per line |

Consequences:

- **Cycles are not free.** A routine timed with `DMACTL=0` (screen off) runs
  roughly 30% faster than with a standard 40-column display enabled. The
  `WSYNC`-based raster code in DLIs must budget for the DMA slots, not just the
  instruction cycle counts in [01](01-6502-isa.md).
- **Instruction fetch can be delayed.** The CPU's `HALT` response stretches the
  current bus cycle; an instruction that normally takes 4 cycles can occupy more
  wall-clock time. This matters for tight raster loops but not for the logical
  cycle counts used in most code.
- **Page crossings cost more in wall time.** The +1 cycle for a page-crossing
  `abs,X` access is still +1 CPU cycle, but that cycle may itself be delayed by
  DMA, so effects stack.
- **Screen-off windows.** Setting `DMACTL=0` gives the CPU the full 114
  cycles/line; the OS uses this for fast loads and computations. Restore the
  saved `SDMCTL` value afterwards.
- **`WSYNC` (`$D40A`)** stalls the CPU until the start of horizontal blank, which
  is how code synchronises to the raster despite variable DMA. See
  [ANTIC](04-antic-graphics.md#dli-display-list-interrupt).

## Display and interrupt cross-links

- Display list, scrolling, DLI/VBI: [04 — ANTIC & Display Lists](04-antic-graphics.md)
- Colours, players/missiles, collisions, console keys: [05 — GTIA](05-gtia-player-missile.md)
- Sound, keyboard, paddles, serial: [06 — POKEY](06-pokey-audio.md)
- CPU instructions and cycle counts: [01 — 6502 ISA](01-6502-isa.md)
- Code patterns for MMIO and raster work: [02 — Idioms](02-assembly-idioms.md)
