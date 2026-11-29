# Atari 8-bit Assembly & Game Design — Knowledge Base

A reference knowledge base for programming the Atari 8-bit family (400/800/XL/XE)
in 6502 assembly, covering the CPU, the custom chips, and the idioms used to drive
them. It is organized as a lookup companion to the PDFs and OCR text in `docs/`,
not as a tutorial: each file aims to be dense, accurate, and directly usable while
writing or debugging code.

## Contents

- [00 — Index](00-index.md) *(this file)*
- [01 — 6502 Instruction Set Reference](01-6502-isa.md) — registers, flags, addressing
  modes, the complete legal opcode table with cycle counts.
- [02 — 6502 Assembly Techniques & Idioms](02-assembly-idioms.md) — 16-bit maths,
  loops, indirection, multiplication, bit twiddling, assembler differences.
- [03 — Atari Hardware & Memory Map](03-atari-hardware.md) — chip roles, the address
  map, hardware register blocks, ANTIC's HALT/DMA behavior.
- [04 — ANTIC & Display Lists](04-antic-graphics.md) — ANTIC registers, display list
  instruction set, graphics modes, DLIs, VBIs, scrolling.
- [05 — GTIA / CTIA, Color & Player-Missile Graphics](05-gtia-player-missile.md) —
  colour encoding, PRIOR, P/M layout and DMA, collisions, console keys.
- [06 — POKEY: Sound, Keyboard & Paddles](06-pokey-audio.md) — audio registers and
  distortion/pitch tables, keyboard scan, paddle scanning, RANDOM, SIO/IRQ.
- [07 — PIA, Joysticks, Paddles & Console Keys](07-input-pia.md) — controller
  jacks, STICK/STRIG shadows, trigger latching, paddles, console keys.
- [08 — OS Vectors, VBLANK & CIO](08-os-vectors-cio.md) — page-2 shadows, the
  interrupt vector table, VBI stages, CIO/IOCB commands, HATABS, boot/reset.
- [09 — Game Design](09-game-design.md) — Crawford's four factors, game taxonomy,
  the design sequence, balancing techniques, the seven precepts.
- [10 — VBXE: FX Core](10-vbxe.md) — XDL, overlay modes, attribute map, RGB
  palette, MEMAC windows, blitter, core registers; real-hardware blitter start
  rules (a START while busy is lost; BUSY can read 0 mid-list).
- [11 — Antonia 2](11-antonia2.md) — CONF0/CONF1, linear and banked memory,
  turbo and ROM slots, flash/I2C, hardware DIV/MUL, auxiliary outputs.
- [12 — PokeyMAX](12-pokeymax.md) — stereo/quad POKEY, Covox `$D280`, the DMA
  sample player `$D284`, configuration bank, detection and safe test sequence.
- [13 — FujiNet](13-fujinet.md) — the WiFi SIO peripheral: bus ids, the DCB and
  handshake, the Network (`$71`) and Fuji control (`$70`) command bytes, app keys,
  the clock, error codes.
- [14 — Rapidus](14-rapidus.md) — the 65C816 accelerator card: boot and CPU
  modes, RAM speed modes, the memory model, `$D1FF`, and drac030's 65C816 OS
  (native interrupts, `COP` calls, kmem, extended SIO, `@:SYSDEF`), known issues.
- [18 — W65C816](18-65816.md) — registers and widths, emulation vs native mode
  (`XCE`), `REP`/`SEP`, every addressing mode with its bank rules, the new
  instructions with opcodes and cycles, block moves, native/emulation interrupt
  vectors, errata, lessons from this project (register-size directives,
  emulation-mode `BRK`, branch dummy reads).

### Other Atari platforms (68000 / 68030 / Jaguar)

These files cover Atari's 16/32-bit machines, not the 8-bit line. They were
compiled separately from web and SDK sources and keep their own conventions:
68k big-endian byte order, their own section numbering (`§`), and their own
confidence tags (`[SRC]`/`[KNOWN]`/`[UNVERIFIED]`, `[CONFIRMED]`/`[SINGLE-SOURCE]`,
`[SRM]`/`[JINC]`/`[inference]`). Check the tag before relying on any value.

- [15 — Atari Falcon030](15-falcon030.md) — 68030 + DSP56001 + VIDEL + SDMA
  crossbar, TOS 4.0x: cookies, XBIOS video/sound/DSP calls, register map,
  toolchains, Hatari testing, C skeleton.
- [16 — Atari Mega STE / STE](16-mega-ste.md) — 8/16 MHz switching and cache,
  STE shifter scrolling, Blitter, DMA sound, Microwire/LMC1992, `_MCH`
  detection, compatibility matrix, open questions.
- [17 — Atari Jaguar](17-jaguar.md) — Tom & Jerry memory map, boot/startup,
  VMODE, Object Processor lists, GPU/DSP JRISC instruction set and hazards,
  Blitter, toolchain (jaguar-sdk), known hardware bugs.

Game designers should read [09](09-game-design.md) first; hardware programmers
will spend most of their time in [01](01-6502-isa.md)–[08](08-os-vectors-cio.md)
and [10](10-vbxe.md)–[14](14-rapidus.md); 65816 code also needs [18](18-65816.md).

## Sources

Reference material lives in `docs/`; searchable text extractions live in
`docs/_sources/`.

| File | Topic |
|---|---|
| [`../6502-Codes.pdf`](../6502-Codes.pdf) | Single-page 6502 opcode/cycle chart (transcribed in [01](01-6502-isa.md)) |
| [`../Mapping_the_Atari_text.pdf`](../Mapping_the_Atari_text.pdf) | *Mapping the Atari* — OS/register map, POKEY pitch table |
| [`../AdvancedProgrammingTechniquesForTheAtari.pdf`](../AdvancedProgrammingTechniquesForTheAtari.pdf) | Display lists, P/M graphics, sound, game loops |
| [`../Advanced_6502_Programming.pdf`](../Advanced_6502_Programming.pdf) | 6502 programming techniques |
| [`../artofcomputergam00chri_hocr_searchtext.txt`](../artofcomputergam00chri_hocr_searchtext.txt) | *The Art of Computer Game Design* — game design theory |
| [`../vbxe-fx1.26-en.pdf`](../vbxe-fx1.26-en.pdf) | VBXE FX core programmer's guide |
| [`../VBXE_FX_and_GTIA_cores_v1.27_Programmers_Manual.md`](../VBXE_FX_and_GTIA_cores_v1.27_Programmers_Manual.md) | VBXE FX / GTIA cores 1.27 programmer's manual (Markdown; changes in [10](10-vbxe.md#core-127-differences)) |
| [`../Antonia2 1.4en.pdf`](../Antonia2%201.4en.pdf) | Antonia 2 turbo/RAM expansion registers |
| [`../fujinet-programmers-guide-atari.pdf`](../fujinet-programmers-guide-atari.pdf) | FujiNet Programmer's Guide (Atari): N: handler, SIO devices `$70`/`$71`/`$45` |
| [`../Programming the 65816.epub`](../Programming%20the%2065816.epub) | *Programming the 65816* (Eyes & Lichty, WDC): 6502/65C02/65802/65816 reference and the W65C816 data sheet (scanned epub, kept locally; summarised in [18](18-65816.md)) |
| [`../rapidus-knowledge.md`](../rapidus-knowledge.md) | Rapidus accelerator and drac030's 65C816 OS, compiled from web sources with confidence tags (summarised in [14](14-rapidus.md)) |

Extracted text used for verification:

- [`../_sources/6502-Codes.txt`](../_sources/6502-Codes.txt)
- [`../_sources/Mapping_the_Atari_text.txt`](../_sources/Mapping_the_Atari_text.txt)
- [`../_sources/AdvancedProgrammingTechniquesForTheAtari.txt`](../_sources/AdvancedProgrammingTechniquesForTheAtari.txt)
- [`../_sources/vbxe-fx1.26-en.txt`](../_sources/vbxe-fx1.26-en.txt)
- [`../_sources/Antonia2.txt`](../_sources/Antonia2.txt)
- [`../_sources/fujinet-programmers-guide-atari.txt`](../_sources/fujinet-programmers-guide-atari.txt)
- [`../_sources/Programming_the_65816.txt`](../_sources/Programming_the_65816.txt)
  (OCR, local only; `=== page N ===` = printed page + 26)

## Conventions

- Hexadecimal is written with a leading `$`: `$4C`, `$D400`. Decimal is plain:
  `53248`.
- 6502 multi-byte values are **little-endian**: low byte at the lower address
  (e.g. the vector `$E477` is stored as `$77 $E4`).
- Addresses are given in hex, with decimal in parentheses where it helps
  (`$D400` (54272)).
- In register tables, a bit is referred to by number (bit 0 = least significant)
  and by its decimal mask (`4`, `$04`) where useful.
- Code blocks use `;` comments and are written in a MADS-like syntax that is easy
  to translate to ca65 or ATASM (see [02](02-assembly-idioms.md#assembler-conventions)).
- `M` = a memory operand, `A` = the accumulator, `[ST]` = the stack.
