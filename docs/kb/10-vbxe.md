# VBXE — FX Core

The **VideoBoard XE** (VBXE) is an FPGA video board that sits on the Atari bus and
adds its own 512 KB of VRAM, RGB output, a byte-per-pixel overlay, a colour
attribute map, a 1024-colour palette and a blitter. It is not a drop-in GTIA
replacement: the board can run an **FX core** with all of those features, or a
**GTIA emulation core** that only replaces GTIA and adds palette control. This
file documents the FX core (manual v1.26); the GTIA core differences are noted
where they matter.

The core registers are decoded in one 256-byte page, either `$D6xx` or `$D7xx`.
Throughout this file `x` means **6 or 7**, so `Dx40` is `$D640` or `$D740`.
Which page is live is selected by the Antonia 2 `VBADR` bit and enabled by
`VBENA` — see [11 — Antonia 2](11-antonia2.md#conf1--fff001). With no Antonia, the
installation wiring fixes the page.

VBXE VRAM is 512 KB, addressed by 19 bits. Addresses written to XDL and blitter
registers are **offsets into VBXE VRAM**, not 6502 addresses. The CPU reaches
VRAM only through the MEMAC windows. The board's own registers are ordinary
memory-mapped I/O, one byte wide.

## Core detection

Two read-only registers identify the loaded core:

| Register | Address | Meaning |
|---|---|---|
| `CORE_VERSION` | `Dx40` read | `$10` = FX core, `$11` = GTIA emu core; other values reserved |
| `MINOR_REVISION` | `Dx41` read | bit 7 = `r` core, bits 6–0 = BCD revision |

`MINOR_REVISION` bit 7 distinguishes an **`a` core** (bit clear, no RAMBO
emulation) from an **`r` core** (bit set, emulates a RAMBO 256 KB expansion).
Mask with `$7F` to get the BCD revision: `$26` = v1.26, `$06` = v1.06. Cores
whose nibble 6–4 is equal are compatible (bug-fix-only differences); a different
X digit is a functional change and the program should abort.

```asm
; identify the board and the core family
check_vbxe
    lda $D640              ; CORE_VERSION
    cmp #$10
    beq core_fx
    cmp #$11
    beq core_gtia
    jmp no_vbxe            ; absent or unknown core

core_fx
    lda $D641              ; MINOR_REVISION
    and #$7F               ; strip the RAMBO/'r' bit
    sta exact_core         ; $26 = FX v1.26
    and #$70
    cmp #$20               ; $20-$2F = compatible FX v1.2x
    bne incompatible
```

The FX core's RAMBO emulation (`r` suffix) maps the upper half of VBXE VRAM as
extended RAM. That memory is **shared with VRAM** and can be overwritten by a
VBXE-aware program; use an `a` core when a separate RAM expansion is installed.
Core names ending in `g` are the Atari 5200 variants.

## The XDL

The **XDL** (eXtended Display List) controls the overlay and the attribute map.
It lives in VBXE VRAM at a 19-bit address held in `XDL_ADR0/1/2` and is enabled
by `VIDEO_CONTROL` bit 0 (`xdl_enabled`). Like an ANTIC display list it is
vertical: processing starts at the top of the display, and each XDLC word is
processed **before** the scan line it affects.

```text
XDLC (2 bytes)
additional data (0-20 bytes)
XDLC (2 bytes)
additional data (0-20 bytes)
...
XDLC with XDLC_END set
additional data (0-20 bytes)
```

An XDLC with `XDLC_END` set makes the controller wait for VSYNC and restart the
list. There is no length limit and no requirement that the XDL start on a
boundary. Additional data is present only for the bits that are set; the order
is fixed (see [fetch order](#fetch-order)), and there can be at most **20 data
bytes** after a control word.

### XDL control word

The manual numbers the two bytes `1.x` and `2.x`; in assembler terms byte 1 is
the low byte of the `.word` and byte 2 the high byte. Both are shown below.

| Byte.bit | Bit | Label | Meaning | Additional data |
|---|---|---|---|---|
| 1.0 | 0 | `XDLC_TMON` | enable overlay text mode | — |
| 1.1 | 1 | `XDLC_GMON` | enable overlay graphics mode | — |
| 1.2 | 2 | `XDLC_OVOFF` | disable overlay | — |
| 1.3 | 3 | `XDLC_MAPON` | enable colour attributes | — |
| 1.4 | 4 | `XDLC_MAPOFF` | disable colour attributes | — |
| 1.5 | 5 | `XDLC_RPTL` | repeat the settings for x more scan lines | 1 byte: x |
| 1.6 | 6 | `XDLC_OVADR` | overlay display address and line step | 5 bytes |
| 1.7 | 7 | `XDLC_OVSCRL` | text-mode scroll values | 2 bytes |
| 2.0 | 8 | `XDLC_CHBASE` | character set base | 1 byte |
| 2.1 | 9 | `XDLC_MAPADR` | attribute-map address and field step | 5 bytes |
| 2.2 | 10 | `XDLC_MAPPAR` | attribute-map scroll, width and height | 4 bytes |
| 2.3 | 11 | `XDLC_ATT` | overlay width, palettes and priority | 2 bytes |
| 2.4 | 12 | `XDLC_HR` | hires pixel mode | — |
| 2.5 | 13 | `XDLC_LR` | low-resolution pixel mode | — |
| 2.6 | 14 | — | reserved, must be 0 | — |
| 2.7 | 15 | `XDLC_END` | end of XDL; wait for VSYNC | — |

Mode and map bits are **mutually exclusive groups**:

- Setting more than one of `TMON`, `GMON` and `OVOFF` switches the overlay off.
- Setting both `MAPON` and `MAPOFF` disables the attribute map.
- Leaving a group all zero **preserves the current state**, which is how an XDL
  changes only the font or the scroll values without restarting the mode.
- Both the overlay and the attribute map start disabled at the top of the
  screen.

The `XDLC_ATT` first byte is laid out as:

| Bits | Field | Meaning |
|---|---|---|
| `b7:b6` | PF palette | playfield/PMG palette, 0–3 |
| `b5:b4` | OV palette | overlay palette, 0–3 |
| `b3:b2` | — | unused |
| `b1:b0` | `OV_WIDTH` | 0 = narrow (256 px), 1 = normal (320 px), 2 = wide (336 px) |

Normal width is the default; at the top of the screen the playfield palette is 0
and the overlay palette is 1. The second byte is the **main priority** byte
(see [priority](#priority)); its default is `255`.

Assembler constants for a `.word` XDLC are convenient:

```asm
XDLC_TMON   = $0001
XDLC_GMON   = $0002
XDLC_OVOFF  = $0004
XDLC_MAPON  = $0008
XDLC_MAPOFF = $0010
XDLC_RPTL   = $0020
XDLC_OVADR  = $0040
XDLC_OVSCRL = $0080
XDLC_CHBASE = $0100
XDLC_MAPADR = $0200
XDLC_MAPPAR = $0400
XDLC_ATT    = $0800
XDLC_HR     = $1000
XDLC_LR     = $2000
XDLC_END    = $8000

; 16 scan lines of a text line, then restart at VSYNC
xdl
    .word XDLC_TMON + XDLC_RPTL + XDLC_OVADR + XDLC_CHBASE + XDLC_ATT + XDLC_END
    .byte 15              ; RPTL: 15 extra lines, 16 total
    .byte <screen         ; OVADR bits 0-7
    .byte >screen         ; OVADR bits 8-15
    .byte ^screen         ; OVADR bits 16-18
    .word 160             ; OVSTEP: bytes per text line
    .byte $20             ; CHBASE: font at $20 * $800
    .byte 0               ; ATT byte 1: narrow, PF palette 0, OV palette 0
    .byte 255             ; ATT byte 2: overlay above everything
```

`OVADR` is a 19-bit address plus a 12-bit step (0–4095), stored little-endian as
address low/mid/high then step low/high. In a pixel mode the step is added after
every scan line; in text mode it is added after the eight scan lines of a
character row. `CHBASE` is a **1-byte font number**, not an address: every font
is 2 KB (256 chars × 8×8) and must start on a 2 KB boundary, so `$20` selects
`$20 * $800`.

### Fetch order

Data follows the XDLC in this order, regardless of how the bits are combined:

1. `XDLC_RPTL` — 1 byte
2. `XDLC_OVADR` — 5 bytes
3. `XDLC_OVSCRL` — 2 bytes
4. `XDLC_CHBASE` — 1 byte
5. `XDLC_MAPADR` — 5 bytes
6. `XDLC_MAPPAR` — 4 bytes
7. `XDLC_ATT` — 2 bytes

The sum is exactly the 20-byte maximum. `XDLC_MAPPAR` carries hscroll, vscroll,
width and height: hscroll/vscroll are 0–31 pixels, width is 7–31 meaning 8–32
pixels, and height is 0–31 meaning 1–32 lines. The defaults at the top of the
screen are hscroll = vscroll = 0 and width = height = 7 (an 8×8 field).

`XDLC_OVSCRL` is text-mode-only: hscroll and vscroll are each 0–7, measured in
VBXE hires pixels (half a GR.8 pixel). Scrolling is always active; the bits only
load new values.

## Overlay modes

The overlay mode is the combination of `TMON`, `GMON`, `HR` and `LR`:

| `TMON` | `GMON` | `HR` | `LR` | Mode |
|---|---|---|---|---|
| 0 | 1 | 0 | 0 | pixel SR (normal 320 px, 256 colours) |
| 0 | 1 | 1 | 0 | pixel HR (normal 640 px, 16 colours) |
| 0 | 1 | 0 | 1 | pixel LR (normal 160 px, 256 colours) |
| 0 | 1 | 1 | 1 | forbidden |
| 1 | 0 | X | X | 80-column text mode |
| 1 | 1 | X | X | forbidden; behaves as `XDLC_OVOFF` |

`HR`/`LR` are only consulted when `GMON` is set. All three pixel modes scale
with the `OV_WIDTH` field:

| Mode | Narrow (256) | Normal (320) | Wide (336) | Colours |
|---|---|---|---|---|
| SR | 256 px | 320 px | 336 px | 256 |
| LR | 128 px | 160 px | 168 px | 256 |
| HR | 512 px | 640 px | 672 px | 16 |

### Pixel modes

- **SR** — one byte per pixel, colour number 0–255 in the current overlay
  palette. A zero byte is transparent unless `no_trans` is set. The XDL step is
  added after every line.
- **LR** — identical to SR but half the horizontal resolution.
- **HR** — one byte holds two pixels: `b7:b4` is the left pixel, `b3:b0` the
  right. Each nibble is a colour 0–15 in the current overlay palette; nibble
  zero is transparent. Step is added after every line.

### Text mode

Text mode stores an interleaved pair per character:

```text
char, attribute, char, attribute, ...
```

The manual gives the width as 64/80/84 characters for narrow/normal/wide. The
same widths are 256/320/336 pixels, which does not match the 8×8 font; see
[manual ambiguities](#manual-ambiguities). The character selects one of 256
glyphs in the current 2 KB font. The attribute byte controls colour and
background:

| Attribute bit | Effect |
|---|---|
| `b7` | 0 = background may be transparent; 1 = background is opaque |
| `b6:b0` | foreground colour 0–127 (`attr & $7F`) |

- `b7 = 0`: foreground is `attr & $7F`; background is **transparent** when
  `no_trans = 0`, or colour **128** when `no_trans = 1`.
- `b7 = 1`: foreground is `attr & $7F`; background is `(attr & $7F) + 128`,
  i.e. 128–255. It is never transparent.

A full text line occupies `2 × characters` bytes, plus one extra byte if the
horizontal scroll is non-zero. Vertical scrolling is done by changing `OVSCRL`;
the eight scan lines of a row normally come from `XDLC_RPTL = 7`.

## Transparency

`VIDEO_CONTROL` has two transparency controls: `no_trans` (bit 2) and `trans15`
(bit 3). `trans15` is ignored when `no_trans = 1`.

| `no_trans` | `trans15` | Transparent pixels |
|---|---|---|
| 1 | X | none at all |
| 0 | 0 | SR/LR colour 0; HR nibble 0; text background when `attr b7 = 0` |
| 0 | 1 | the above, plus every palette index `$HF` in SR/LR and text, and HR index `$F` |

The `$HF` rule means `$0F`, `$1F`, `$2F` … `$FF` are all transparent. It is
useful for invisible collision fields; the blitter's own transparency handling
is separate and is not affected by `no_trans`.

## Priority

The main priority byte from `XDLC_ATT` decides whether an opaque overlay pixel
wins over each playfield/player colour:

| Bit | Set (1) means |
|---|---|
| 0 | overlay over PM0 |
| 1 | overlay over PM1 |
| 2 | overlay over PM2 |
| 3 | overlay over PM3 |
| 4 | overlay over PF0 |
| 5 | overlay over PF1 |
| 6 | overlay over PF2 and PF3 |
| 7 | overlay over `COLBK` |

The default is `255`: the overlay is on top of everything. When the attribute
map is enabled the main byte is **not used**; instead the map cell selects one
of four priority registers `P0`–`P3` (`Dx55`–`Dx58`), each with the same bit
layout. In GTIA modes 9 and 11 all ANTIC/GTIA pixels are treated as `COLBK`,
so without players/missiles only bit 7 decides whether the overlay is visible.

## Raster collisions

The FX core can detect collisions between opaque overlay pixels and
playfield/player colours while the display is being generated. This is not the
same as the blitter's collision detection, which compares source and destination
inside VRAM.

`COLMASK` (`Dx49`) selects which 32-colour palette segments are sensitive:

| `COLMASK` bit | Overlay colour range |
|---|---|
| 0 | 0–31 |
| 1 | 32–63 |
| 2 | 64–95 |
| 3 | 96–127 |
| 4 | 128–159 |
| 5 | 160–191 |
| 6 | 192–223 |
| 7 | 224–255 |

Any combination of mask bits is allowed. `COLDETECT` (`Dx4A` read) latches the
result:

| Bit | Collision with |
|---|---|
| 0 | PM0 colour |
| 1 | PM1 colour |
| 2 | PM2 colour |
| 3 | PM3 colour |
| 4 | PF0 colour |
| 5 | PF1 colour |
| 6 | PF2 or PF3 colour |
| 7 | attribute-map field with `CATT` set |

Writing **any** value to `COLCLR` (`Dx4A` write) clears `COLDETECT`. Only
non-transparent overlay colours collide, and display priority does not affect
detection.

```asm
; read and clear the overlay collision latch
    lda $D649              ; COLMASK: all eight palette segments
    sta $D64A              ; COLCLR (write any value)
    lda $D64A              ; COLDETECT
    sta collisions
    sta $D64A              ; clear for the next frame
```

## The colour attribute map

The attribute map divides the ANTIC/GTIA display into fields of 8×1 up to
32×32 GR.8 pixels and replaces `COLPF0/1/2`, the overlay priority and the local
palettes per field. It also lets a cell flip ANTIC hires (GR.8) to CCR (GR.15)
or vice versa. It works even with the overlay switched off.

The map address, step, scrolling and field size are all set by the XDL:
`XDLC_MAPADR` supplies a 19-bit address and a 12-bit step, and `XDLC_MAPPAR`
supplies hscroll, vscroll, width and height. Each cell is **four consecutive
bytes** in VRAM:

| Byte | CCR mode | ANTIC hires mode |
|---|---|---|
| 1 | local `COLPF0` | 1-bit background overlay (see below) |
| 2 | local `COLPF1` | colour of lit pixels |
| 3 | local `COLPF2` | local `COLPF2` |
| 4 | palette / priority / `CATT` / `RES` | same |

Byte 4 is the control byte:

| Bits | Field | Meaning |
|---|---|---|
| `b7:b6` | PF palette | local playfield/PMG palette, 0–3 |
| `b5:b4` | OV palette | local overlay palette, 0–3 |
| `b3` | `CATT` | include this cell in raster collision detection |
| `b2` | `RES` | reverse hires/CCR resolution locally |
| `b1:b0` | `PS` | select priority register (see below) |

| `PS` | Register |
|---|---|
| 0 | `P0` |
| 1 | `P1` |
| 2 | `P2` |
| 3 | `P3` |

When the map is disabled, playfield/PMG always uses palette 0 and the overlay
always uses palette 1. When the map is enabled these local palette bits take
priority over the palettes selected by `XDLC_ATT`. `COLPF3` has no cell field
and keeps the global GTIA value.

### Resolution conversion

The `RES` bit reverses the mode ANTIC selected for the field. The manual gives
the two conversion tables explicitly.

CCR pixel → two hires pixels:

| CCR pixel | Hires left | Hires right |
|---|---|---|
| background | hires background | hires background |
| `COLPF0` | hires background | PF1 (cell byte 2) |
| `COLPF1` | PF1 (cell byte 2) | hires background |
| `COLPF2` | PF1 (cell byte 2) | PF1 (cell byte 2) |
| `COLPF3` | PF1 (cell byte 2) | PF1 (cell byte 2) |

Here "hires background" is PF2 (cell byte 3) or `COLPF3`, selected per pixel by
the bits of cell byte 1. In hires mode byte 1 is a 1-bit-deep overlay: a 0 bit
uses PF2, a 1 bit uses `COLPF3`. An 8-pixel cell uses one bit per pixel; for
cells 9–16 pixels wide each bit covers two adjacent pixels, and above 16 pixels
each bit covers four.

Hires pair → CCR pixel:

| Hires left | Hires right | Result |
|---|---|---|
| 0 | 0 | PF0 (cell byte 1) |
| 0 | 1 | PF1 (cell byte 2) |
| 1 | 0 | PF2 (cell byte 3) |
| 1 | 1 | `COLPF3` |

In hires mode cell byte 2 is the lit-pixel colour. If `VIDEO_CONTROL` bit 1
(`xcolor`) is clear, the top four bits of that colour are replaced from
`COLBK`; if it is set, foreground and background colours are fully independent
(16 shades instead of 8).

## RGB palette

VBXE displays 1024 colours at once: **4 palettes × 256 entries**. The hardware
palette is 21 bits (2 097 152 colours), but the least significant bit of each
component is discarded, so each component is 7 bits.

Update one entry with this sequence:

1. Write the palette number (0–3) to `PSEL` (`Dx45`).
2. Write the colour number (0–255) to `CSEL` (`Dx44`).
3. Write the 7-bit red value to `CR` (`Dx46`).
4. Write the 7-bit green value to `CG` (`Dx47`).
5. Write the 7-bit blue value to `CB` (`Dx48`).

```asm
; set palette 2, colour 10 to orange
    lda #2
    sta $D645              ; PSEL
    lda #10
    sta $D644              ; CSEL
    lda #$7F
    sta $D646              ; CR
    lda #$40
    sta $D647              ; CG
    lda #$00
    sta $D648              ; CB; increments CSEL to 11
```

Two behaviours matter:

- A write to **`CB`** (not `CR` or `CG`) automatically increments `CSEL`, so a
  palette can be streamed without rewriting `CSEL`.
- If `CSEL` overflows from 255 to 0, `PSEL` does **not** change. Write `PSEL`
  again to move to another palette.

Component writes are not buffered: the screen changes immediately if that entry
is being displayed. Palette 0 powers up with the `laoo.act`-derived playfield/
PMG colours; palettes 1–3 power up black. A program that changes palette 0 is
responsible for restoring it on exit. The palette registers read as `255`.
The GTIA emu core has no `PSEL` and only palette 0, but uses the same
`CSEL`/`CR`/`CG`/`CB` mechanism.

## MEMAC

The **MEMAC** lets the 6502 and ANTIC see VBXE VRAM. Each byte access costs the
VBXE one PCLK cycle (14.18/14.31 MHz); from the CPU or ANTIC it looks like any
other memory access. There are two independent windows:

| Window | Base | Size | Control |
|---|---|---|---|
| MEMAC-A | any `$Y000` | 4, 8, 16 or 32 KB | `MEMAC_CONTROL` + `MEMAC_BANK_SEL` |
| MEMAC-B | fixed `$4000` | 16 KB | `MEMAC_B_CONTROL` |

If the windows overlap, MEMAC-A wins. If one window is CPU-accessible and the
other ANTIC-accessible, they may overlap freely. Either window can be off, CPU
only, ANTIC only, or both. Within MEMAC-A the CPU and ANTIC always see the
**same** bank.

### MEMAC-A

`MEMAC_CONTROL` (`MEMC`, `Dx5E`, read/write):

| Bits | Field | Meaning |
|---|---|---|
| `b7:b4` | base | window base address in 4 KB units: 4 → `$4000`, 7 → `$7000` |
| `b3` | `MCE` | 1 = 6502 can access the window (reset to 0) |
| `b2` | `MAE` | 1 = ANTIC can access the window (reset to 0) |
| `b1:b0` | size | 0 = 4 KB, 1 = 8 KB, 2 = 16 KB, 3 = 32 KB |

`MEMAC_BANK_SEL` (`MEMS`, `Dx5F`, read/write):

| Bits | Field | Meaning |
|---|---|---|
| `b7` | `MGE` | global enable for MEMAC-A (reset to 0) |
| `b6:b0` | bank | VRAM bank: 0–127 (4 KB), 0–63 (8 KB), 0–31 (16 KB), 0–15 (32 KB) |

`MGE` must be set or the window stays disabled even when `MCE`/`MAE` are set.
Because `MEMAC_CONTROL` can be treated as configuration, a program can set the
base and size once and switch banks by writing only `MEMAC_BANK_SEL`.

Two warnings: a window at `$F000` larger than 4 KB is truncated to 4 KB (no
wrap), and ROM or hardware registers inside the window take priority, so that
part of VRAM is not reachable through it.

### MEMAC-B

`MEMAC_B_CONTROL` (`MEMB`, `Dx5D`, **write-only**):

| Bits | Field | Meaning |
|---|---|---|
| `b7` | `MBCE` | 1 = 6502 can access the window |
| `b6` | `MBAE` | 1 = ANTIC can access the window |
| `b5` | — | unused |
| `b4:b0` | bank | 0–31, each bank 16 KB; covers all 512 KB |

Before using MEMAC-B at `$4000–$7FFF`, write `$FF` or `$FE` to `PORTB`
(`$D301`) to disable any standard extended-memory mapping. Some expansions
assert `EXTSEL` with higher priority than VBXE, and the data intended for VRAM
would land in extended RAM instead. See
[03 — Hardware](03-atari-hardware.md#hardware-register-blocks).

## Blitter

The blitter copies and fills arbitrary VRAM rectangles. It is driven by a
**BlitterList** in VRAM: one or more 21-byte **BCBs** (Blitter Command Blocks).
The list address (19 bits) is loaded into `BL_ADR0/1/2` (`Dx50`–`Dx52`) and the
blitter is started by writing bit 0 of `BLITTER_START` (`Dx53`).

| Byte | Field | Meaning |
|---|---|---|
| 1 | `source_adr0` | source address bits 0–7 |
| 2 | `source_adr1` | source address bits 8–15 |
| 3 | `source_adr2` | source address bits 16–18 |
| 4 | `source_step_y_0` | source Y step bits 0–7 (signed) |
| 5 | `source_step_y_1` | source Y step bits 8–11 (signed) |
| 6 | `source_step_x` | source X step (signed) |
| 7 | `dest_adr0` | destination address bits 0–7 |
| 8 | `dest_adr1` | destination address bits 8–15 |
| 9 | `dest_adr2` | destination address bits 16–18 |
| 10 | `dest_step_y_0` | destination Y step bits 0–7 (signed) |
| 11 | `dest_step_y_1` | destination Y step bits 8–11 (signed) |
| 12 | `dest_step_x` | destination X step (signed) |
| 13 | `blt_width0` | width in bytes, bits 0–7 |
| 14 | `blt_width1` | width bit 8 |
| 15 | `blt_height` | height in lines |
| 16 | `blt_and_mask` | AND mask applied to source |
| 17 | `blt_xor_mask` | XOR mask applied after the AND |
| 18 | `blt_collision_mask` | collision-detection mask |
| 19 | `blt_zoom` | X/Y zoom |
| 20 | `pattern_feature` | pattern fill |
| 21 | `blt_control` | mode and `NEXT` |

Field ranges:

- `source_adr` / `dest_adr`: any 19-bit VRAM offset.
- `source_step_y` / `dest_step_y`: −4096 … 4095, signed.
- `source_step_x` / `dest_step_x`: −128 … 127, signed.
- `blt_width`: 0–511 meaning **1–512 bytes**; in SR/LR that is 1–512 pixels,
  in HR 2–1024 pixels.
- `blt_height`: 0–255 meaning 1–256 lines.
- `blt_zoom`: `b6:b4` = Y zoom, `b2:b0` = X zoom; the multiplier is value + 1
  (1–8). The source size is unchanged and the destination is enlarged.
- `pattern_feature`: `b7` = `IN_USE`, `b5:b0` = pattern width; the source data
  is repeated every `PATTERN_WIDTH + 1` bytes (1–64). `blt_width` has priority,
  so an incomplete final repeat is aborted.
- `blt_and_mask` / `blt_xor_mask`: every source byte is transformed as
  `source' = source AND blt_and_mask` then `source'' = source' XOR blt_xor_mask`.

If `blt_and_mask = 0` the source is **constant** and equal to `blt_xor_mask`;
the blitter skips the source fetch entirely, making a fill roughly twice as
fast as a copy.

### Blitter modes

`blt_control` uses `b3` = `NEXT` and `b2:b0` = `MODE`; `b7:b4` are unused.
`NEXT = 0` ends the list (the blitter clears `BUSY` and may raise an IRQ).
`NEXT = 1` makes the blitter clear `BUSY`, set `BCB_LOAD`, fetch the next BCB,
set `BUSY` again and continue.

| Mode | Operation |
|---|---|
| 0 | copy: write every transformed source byte, including zero, no collision check |
| 1 | copy only non-zero source bytes; optional collision check |
| 2 | `dest = dest + source''` on non-zero source |
| 3 | `dest = dest OR source''` on non-zero source |
| 4 | `dest = dest AND source''` (collision check requires non-zero source) |
| 5 | `dest = dest XOR source''` on non-zero source |
| 6 | hires mode 1: transparency and collision are tested per nibble |
| 7 | reserved |

Modes 1–6 also load `BLT_COLLISION_CODE` (`Dx50` read) with the destination
byte that collided when `blt_collision_mask` selects its palette segment. In
modes 1–5 each mask bit covers a 32-colour palette segment (`b0` = 0–31 …
`b7` = 224–255); colour 0 is transparent and not a collision target. In mode 6
each bit covers two consecutive of the 16 hires colours. A non-zero collision
code means a collision occurred.

```asm
; fill 40 x 25 bytes at VRAM $1000 with colour $2A
; (BCB must already be in VRAM; this only starts it)
    lda #<bcb
    sta $D650              ; BL_ADR0
    lda #>bcb
    sta $D651              ; BL_ADR1
    lda #^bcb
    sta $D652              ; BL_ADR2
    lda #1
    sta $D653              ; BLITTER_START
wait
    lda $D653              ; BLITTER_BUSY
    bne wait
```

## Core registers

`x` is 6 or 7. Reads of unused addresses return `255`.

| Address | Write | Read |
|---|---|---|
| `Dx40` | `VIDEO_CONTROL` | `CORE_VERSION` |
| `Dx41` | `XDL_ADR0` bits 0–7 | `MINOR_REVISION` |
| `Dx42` | `XDL_ADR1` bits 8–15 | `255` |
| `Dx43` | `XDL_ADR2` bits 16–18 | `255` |
| `Dx44` | `CSEL` | `255` |
| `Dx45` | `PSEL` | `255` |
| `Dx46` | `CR` | `255` |
| `Dx47` | `CG` | `255` |
| `Dx48` | `CB` | `255` |
| `Dx49` | `COLMASK` | `255` |
| `Dx4A` | `COLCLR` | `COLDETECT` |
| `Dx4B`–`Dx4F` | — | `255` |
| `Dx50` | `BL_ADR0` bits 0–7 | `BLT_COLLISION_CODE` |
| `Dx51` | `BL_ADR1` bits 8–15 | `255` |
| `Dx52` | `BL_ADR2` bits 16–18 | `255` |
| `Dx53` | `BLITTER_START` | `BLITTER_BUSY` |
| `Dx54` | `IRQ_CONTROL` | `IRQ_STATUS` |
| `Dx55` | `P0` | `255` |
| `Dx56` | `P1` | `255` |
| `Dx57` | `P2` | `255` |
| `Dx58` | `P3` | `255` |
| `Dx59`–`Dx5C` | — | `255` |
| `Dx5D` | `MEMAC_B_CONTROL` | `255` |
| `Dx5E` | `MEMAC_CONTROL` | `MEMAC_CONTROL` |
| `Dx5F` | `MEMAC_BANK_SEL` | `MEMAC_BANK_SEL` |

### Register descriptions

`VIDEO_CONTROL` (`Dx40`, write-only, all bits reset to 0):

| Bit | Name | Meaning |
|---|---|---|
| 0 | `xdl_enabled` | 1 = start XDL processing after the next VBL pulse |
| 1 | `xcolor` | 1 = 16 shades and independent hires fg/bg; 0 = GTIA-compatible 8 shades |
| 2 | `no_trans` | 1 = no overlay colour is transparent |
| 3 | `trans15` | 1 = also make palette indices `$HF`/`$F` transparent (only when `no_trans = 0`) |
| 4–7 | — | unused |

`XDL_ADR0/1/2` are the low, middle and high bytes of the 19-bit XDL address.
Write them **before** setting `xdl_enabled`. `XDL_ADR2` uses only bits 0–2.

`BLITTER_START` uses only bit 0: 1 starts, 0 stops immediately. Writing 0 while
the blitter is running aborts it; this is the escape from a list that loops
forever because VRAM is full of `$FF`.

`BLITTER_BUSY`:

| Bit | Name | Meaning |
|---|---|---|
| 0 | `BCB_LOAD` | blitter is fetching a BCB |
| 1 | `BUSY` | blitter is executing an operation |

A non-zero value means the blitter is running. `IRQ_CONTROL` bit 0 (`IRQE`)
enables the blitter-done IRQ; `IRQ_STATUS` bit 0 (`IRQF`) is the request flag.
Writing any value to `IRQ_CONTROL` acknowledges and disables the IRQ.

`CORE_VERSION` and `MINOR_REVISION` are described in
[core detection](#core-detection). `COLMASK`, `COLCLR` and `COLDETECT` are
described in [raster collisions](#raster-collisions). `P0`–`P3` are the
attribute-map priority registers described in [priority](#priority).

### GTIA emu core

The GTIA core exposes only `CORE_VERSION`, `MINOR_REVISION`, `CSEL`, `CR`, `CG`
and `CB`; every other address reads `255`. There is no `PSEL` and only palette
0. `CORE_VERSION` is `$11`, and `MINOR_REVISION` is `$06` for v1.06a or `$86`
for v1.06r.

## Programming notes

- **Enable at VBLANK.** `xdl_enabled` takes effect after the nearest VBL pulse,
  so set the XDL address first, then enable, then wait for the next frame.
- **Write-only registers do not read back.** `VIDEO_CONTROL`, `XDL_ADR*` and
  the palette registers return the values in the read column, not what was
  written. Keep your own copies.
- **Restore shared state.** The palette, MEMAC configuration and current bank
  are global. A program that changes them should restore them on exit; MEMAC
  `MCE`/`MAE`/`MGE` and the blitter IRQ are reset by the RESET button, but VRAM
  contents and palette 0 are not.
- **Software reset.** Writing any value to `$D080–$D0FF` (the GTIA mirror)
  performs a VBXE software reset: XDL processing stops, the overlay and
  attribute map become unavailable and some control bits return to defaults.
  It does **not** restore the palette.
- **`PORTB` and MEMAC-B.** Disable standard extended memory before mapping
  `$4000–$7FFF`, as described under [MEMAC-B](#memac-b).
- **`r` cores share VRAM with RAMBO.** Extended RAM is the upper half of the
  same 512 KB; VBXE writes can corrupt it and RAMBO writes can corrupt VRAM.
- **`OV_WIDTH` value 3 is undefined.** The field is two bits but the manual
  defines only 0, 1 and 2. Do not emit 3.

### Blitter start and BUSY on real hardware

Measured on a real VBXE FX **1.27** (Antonia 2 at 14 MHz, PokeyMAX, VBXE at
`$D600`) in the *Rescue on Fractalus* VBXE project, 2026-11-28
(`analysis/art1/PROBE4-notes.md`, `PROBE5-notes.md`, `DIAG1-notes.md`,
`SAFE2-notes.md`). Altirra 4.40 (core 1.26) shows **none** of the problems
below: its blitter sets `BUSY` at once and is faster, so code that works in
Altirra can lose lists on the real machine.

| Fact | Evidence |
|---|---|
| A `START` written while the blitter is busy is **ignored**; nothing is queued and nothing reports the loss. | 1.27 manual, `BLITTER_START`: "writing 1 while the Blitter is working is ignored". Probe: a second list started at once, 20 µs or 100 µs into a 4 KB fill never ran (0 of 10 000 each); the first fill always finished. |
| Right after `START` the register is never 0, but the first read usually shows only `BCB_LOAD` (value `$01`), not `BUSY` (`$02`). | Probe, 10 000 trials: whole-register 0 after `START` at reads 1–8 and after 2–16 extra cycles: 0 times. `BUSY` bit alone 0 at the first read in 9 392 (XDL on) / 8 420 (XDL off), at the second in 2 001. Altirra reads `$02` at once. So never test bit 1 alone. |
| **While a real list is running, `BLITTER_BUSY` can read 0 for a moment** ("false idle"). A loop that starts the next list after **one** idle read then writes `START` into a busy blitter, and the list is lost. | Game diagnostic carts (every `START` site counted): with a single idle read, lists were lost after a few minutes of play (≈0.4 per second at worst): missing sky columns, a missing HUD tail, an unrun docking clear list. With four idle reads in a row, 108 false idles were caught in 21 minutes and **no** list was lost. The cause is unknown; the probe's simple chained fills (1–80 BCBs) never showed it, and the manuals are silent (1.26: `BUSY` clears and `BCB_LOAD` sets "at the same time" between BCBs). |
| One BCB load takes 21 PCLK (1.48 µs at 14.18 MHz), up to about twice that while the overlay fetches. | 1.27 manual, "Blitter cycle usage". |

**Rule: before every `START`, confirm idle on several consecutive reads that
span longer than one BCB load; any non-zero read restarts the count.** Four
reads at least 15 CPU cycles apart (≥ 3.2 µs at 14 MHz) made the lost starts
disappear on the real machine. Bound the wait (a timeout) so a stuck blitter
cannot hang the program, and keep interrupt code from starting its own list
between your idle check and your `START` (a lock flag that the interrupt
starters respect).

```asm
; safe blitter start: wait until BLITTER_BUSY reads 0 four times in a row,
; each read >= 15 cycles apart, then START (VBXE at $D600; the list address
; BL_ADR0..2 must already be written; A is lost, X counts confirmations)
start_safe
    ldx #4                 ; idle reads still needed
chk lda $D653              ; BLITTER_BUSY
    bne start_safe         ; busy: restart the count (add a timeout in real code)
    nop                    ; spread the reads: 4 x nop = 8 cycles
    nop
    nop
    nop
    dex
    bne chk                ; 19 cycles per loop: lda 4 + bne 2 + nop 8 + dex 2 + bne 3
    lda #1
    sta $D653              ; BLITTER_START
    rts
```

The usual "start, then wait for idle" sequence in the example above is safe for
its own list (the register is non-zero right after `START`); the danger is the
**next** `START` that trusts a single idle read.

### Core 1.27 differences

From [`../VBXE_FX_and_GTIA_cores_v1.27_Programmers_Manual.md`](../VBXE_FX_and_GTIA_cores_v1.27_Programmers_Manual.md)
(its HISTORY section). The register map is unchanged except for `$Dx4B`.

| Item | 1.26 | 1.27 |
|---|---|---|
| `$Dx40` read / `$Dx41` read | `CORE_VERSION` / `MINOR_REVISION` | renamed `CORE_TYPE` ($10 FX, $11 GTIA) / `CORE_REVISION` (bit 7 RAMBO `r`, VERSION = $27) |
| `$Dx4B` | unused | `FEATURE_CONTROL` (RW): bit 7 `PXGF` (keep the other fields through RESET), bit 6 `BLEND` (GTIA cores), bit 5 `CLIP`, bits 4:3 `XCOLOR`, bits 1:0 `GTIA_PALETTE` |
| `VIDEO_CONTROL` bit 1 | `XCOLOR` | drives `XCOLOR[1]`; every write clears `XCOLOR[0]` |
| `CLIP` | — | hard clip of the ANTIC/GTIA layer to 336 hires pixels (an always-on 360-pixel clip exists too) |
| `blt_control` bits 7, 6:4 | unused (write 0) | bit 7 `EXTENDED` (jump / raycasting containers follow the BCB), bits 6:4 `AUX_CONTROL` (mode 2 carry / saturation sub-functions, mode 7) |
| Blitter modes | 0–6 | + mode 7 (source table lookup) |
| Soft reset (`$D080–$D0FF` write) | "some bits" reset | every register with a defined reset state is reset; the blitter stops |
| Other | — | GTIA rewritten (PMG locking), AVG / SUBcart PMG glitches fixed, NTSC vertical alignment fixed, bus sync after RESET improved |

Compatibility rule (manual §2): cores with equal `CORE_REVISION` bits 6:4 are
compatible upward, so 1.20-era software runs on 1.27. A program that uses a
1.27 feature (`$Dx4B`, extended BCBs, mode 7) must check `VERSION >= $27`
itself; on 1.26 `$Dx4B` is an unused register and writing it is forbidden.

### Manual ambiguities

These are places where the v1.26 text is internally inconsistent; the
transcription above follows the explicit bit tables, not the prose:

- `XDLC_ATT` is called `XDLC_OVATT` in the fetch-order list and in the example.
  Both names refer to the same two-byte field.
- The text-mode introduction says "128 or 16+8 colours", but the attribute bit
  layout yields 128 foreground colours plus either a transparent/128 background
  or a 128–255 background. The bit-level description is authoritative.
- Text mode is described as 64/80/84 characters for narrow/normal/wide, while
  the same widths are 256/320/336 pixels. That implies four pixels per
  character even though the font is 8×8; the manual does not reconcile this.
- `BL_ADR2` is described as "bits 16 … 19" but the register table and the
  19-bit address space make it bits **16–18**.
- Blitter mode 6 tests the high nibble against `blt_collision_mask[3:0]`
  (rather than `[7:4]`); this appears to be a transcription error in the
  pseudo-code, since the prose says each mask bit controls two hires colours.
  The pseudo-code also makes bit 0 match colour 1 only, never colour 0.
- The manual spells the GTIA background register `COLBAK` in the priority
  tables and `COLBGK` in the xcolor paragraph; both mean `COLBK` (`$D01A`).

Related: the GTIA side of the display in
[05 — GTIA](05-gtia-player-missile.md#register-map), ANTIC modes and display
lists in [04 — ANTIC](04-antic-graphics.md#antic-registers), and the Antonia
registers that select the `$D6xx`/`$D7xx` page in
[11 — Antonia 2](11-antonia2.md#conf1--fff001).
