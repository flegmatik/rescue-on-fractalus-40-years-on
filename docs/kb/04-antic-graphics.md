# ANTIC & Display Lists

ANTIC generates the display autonomously from a **display list** in RAM. The CPU
only sets up the list and the registers; ANTIC then fetches screen memory by DMA
and feeds GTIA. This file covers the registers, the display-list instruction set,
the graphics modes, and the two raster interrupts (DLI/VBI). Bus/DMA behaviour is
in [03 — Hardware](03-atari-hardware.md#dma-and-halt); colours and P/M overlays in
[05 — GTIA](05-gtia-player-missile.md).

## ANTIC registers

All registers are at `$D4xx` (mirrored through `$D4FF`). Writes go to the hardware
register; the OS copies the RAM shadow to the hardware during VBLANK, so a shadow
write is safe at any time but does not take effect until the next frame.

| Address | Decimal | Name | R/W | Shadow | Function |
|---|---|---|---|---|---|
| `$D400` | 54272 | `DMACTL` | W | `SDMCTL` `$022F` | DMA control, playfield width, P/M enable |
| `$D401` | 54273 | `CHACTL` | W | `CHART` `$02F3` | Character blank/inverse/reflect |
| `$D402` | 54274 | `DLISTL` | W | `SDLSTL` `$0230` | Display list address, low |
| `$D403` | 54275 | `DLISTH` | W | `SDLSTH` `$0231` | Display list address, high |
| `$D404` | 54276 | `HSCROL` | W | — | Horizontal fine scroll, 0–15 colour clocks |
| `$D405` | 54277 | `VSCROL` | W | — | Vertical fine scroll, 0–15 scan lines |
| `$D407` | 54279 | `PMBASE` | W | — | Player/missile base page (high byte of address) |
| `$D409` | 54281 | `CHBASE` | W | `CHBAS` `$02F4` | Character set base page |
| `$D40A` | 54282 | `WSYNC` | W | — | Write anything: wait for horizontal sync |
| `$D40B` | 54283 | `VCOUNT` | R | — | Current scan line ÷ 2 |
| `$D40C` | 54284 | `PENH` | R | `LPENH` `$0234` | Light pen horizontal position |
| `$D40D` | 54285 | `PENV` | R | `LPENV` `$0235` | Light pen vertical position (VCOUNT) |
| `$D40E` | 54286 | `NMIEN` | W | — | NMI enables: DLI/VBI/RESET |
| `$D40F` | 54287 | `NMIRES` / `NMIST` | W / R | — | Clear NMI status / read NMI cause |

### DMACTL — `$D400`

| Bits | Decimal | Meaning |
|---|---|---|
| 0–1 | `$01` / `$02` / `$03` | Playfield width: 0 = blank, 1 = narrow (128 cc), 2 = standard (160 cc), 3 = wide (192 cc) |
| 2 | `$04` | Missile DMA enable |
| 3 | `$08` | Player DMA enable |
| 4 | `$10` | 1 = single-line P/M resolution; 0 = double-line (default) |
| 5 | `$20` | Display list DMA enable — **required** for any display |
| 6–7 | — | Unused, write 0 |

`SDMCTL` default after the OS sets a graphics mode is `$22` (34) = standard
playfield + display-list DMA. A typical P/M setup is `$3E` (62) = standard
playfield + missile DMA + player DMA + single-line + list DMA; double-line P/M
uses `$2E` (46). Writing 0 blanks the screen and frees the CPU from DMA (see
[03](03-atari-hardware.md#dma-and-halt)).

### CHACTL — `$D401`

| Bit | Decimal | Meaning |
|---|---|---|
| 0 | `$01` | Inverse-video characters (`$80–$FF`) display as blanks |
| 1 | `$02` | Inverse video enabled (default) |
| 2 | `$04` | Reflect all characters vertically |

Bits 0–1 only affect ANTIC modes 2 and 3. `CHART` normally holds `$02`; the OS
writes it back each VBLANK.

### Other register details

- `HSCROL`/`VSCROL` use only the low 4 bits; values above 15 wrap.
- `PMBASE` holds the **high byte** of the P/M base. Single-line P/M needs a 2 KB
  boundary, double-line a 1 KB boundary.
- `CHBASE` holds the high byte of the character set: `$E0` for the ROM set at
  `$E000`. Modes 2–5 need a 1 KB boundary (128 chars); modes 6–7 a 512-byte
  boundary (64 chars).
- `VCOUNT` is the scan line divided by two (0–130 NTSC visible range, 0–155 PAL).
  Use it to identify the current raster position inside a DLI.
- `NMIEN` bits: 7 = DLI enable (`$80`), 6 = VBI enable (`$40`), 5 = RESET-key
  interrupt (`$20`). The OS enables VBI only (`$40`) at boot.
- A write to `NMIRES` (`$D40F`) clears the `NMIST` cause bits (7 = DLI, 6 = VBI,
  5 = RESET). The OS NMI dispatcher usually does this for you.

## Display list instruction set

The display list is a byte stream executed top-to-bottom. Each mode instruction
covers one horizontal band; the next instruction follows immediately. A list ends
with `JVB` back to its start (or to the next frame's list).

### Blank lines

| Opcode | Decimal | Lines |
|---|---|---|
| `$00` | 0 | 1 |
| `$10` | 16 | 2 |
| `$20` | 32 | 3 |
| `$30` | 48 | 4 |
| `$40` | 64 | 5 |
| `$50` | 80 | 6 |
| `$60` | 96 | 7 |
| `$70` | 112 | 8 |

The upper bits of a blank-line opcode are not modifiers — they *are* the line
count. You cannot put an LMS, scroll or DLI bit on a blank line.

### Jumps

| Opcode | Decimal | Name | Bytes | Meaning |
|---|---|---|---|---|
| `$01` | 1 | `JMP` | 3 | Next 2 bytes = new display-list address (LSB first) |
| `$41` | 65 | `JVB` | 3 | Jump and wait for vertical blank; ends the frame |

`JVB` is `JMP` with the LMS bit set. Its target is normally the start of the same
list. If the OS VBI is enabled it rewrites `DLISTL/H` from `SDLSTL/H` every
frame, so a `JVB` to a different list only works with the OS VBI disabled/patched.

### Mode lines

Opcode = mode number in the low nibble, plus modifiers. `Bytes/line` is for the
**standard** playfield; narrow uses 80% and wide 120% (e.g. mode 2: 32/40/48).

| Opcode | ANTIC mode | Scan lines | Bytes/line | Pixels/line | BASIC | Notes |
|---|---|---|---|---|---|---|
| `$02` | 2 | 8 | 40 | 320 | 0 | 40×24 text, 2 colours, 1 bpp |
| `$03` | 3 | 10 | 40 | 320 | — | 40×19 text, 2 colours, descenders |
| `$04` | 4 | 8 | 40 | 160 | 12* | Multicolour text, 4+1 colours, 2 bpp |
| `$05` | 5 | 16 | 40 | 160 | 13* | Multicolour text, double height |
| `$06` | 6 | 8 | 20 | 160 | 1 | 20×24 text, 4 colours, 1 bpp |
| `$07` | 7 | 16 | 20 | 160 | 2 | 20×12 text, 4 colours, double height |
| `$08` | 8 | 8 | 10 | 40 | 3 | 40×24 blocks, 4 colours, 2 bpp |
| `$09` | 9 | 4 | 10 | 80 | 4 | 80×48, 2 colours, 1 bpp |
| `$0A` | A | 4 | 20 | 80 | 5 | 80×48, 4 colours, 2 bpp |
| `$0B` | B | 2 | 20 | 160 | 6 | 160×96, 2 colours, 1 bpp |
| `$0C` | C | 1 | 20 | 160 | 14* | 160×192, 2 colours, 1 bpp |
| `$0D` | D | 2 | 40 | 160 | 7 | 160×96, 4 colours, 2 bpp (2 cc pixels) |
| `$0E` | E | 1 | 40 | 160 | 15* | 160×192, 4 colours, 2 cc pixels |
| `$0F` | F | 1 | 40 | 320 | 8 | 320×192, 1 bpp, 2 luminances |

\* Modes 4, 5, C and E are not reachable from BASIC's `GRAPHICS` on the original
OS; XL/XE OS additions expose 12/13/14/15 as modes 12–15. GTIA modes 9/10/11 are
ANTIC mode F with `PRIOR` colour interpretation bits set — see
[05 — GTIA](05-gtia-player-missile.md#prior-register).

### Modifier bits

Add these to a mode opcode (`$02–$0F`). They are ignored on blank lines and
jumps (except that `$41` is "jump with LMS").

| Bit | Decimal | Name | Effect |
|---|---|---|---|
| 4 | `$10` | HS | Horizontal fine scroll enable (`HSCROL`) |
| 5 | `$20` | VS | Vertical fine scroll enable (`VSCROL`) |
| 6 | `$40` | LMS | Load memory scan: next 2 bytes are the screen address (LSB first) |
| 7 | `$80` | DLI | Display list interrupt at the end of this mode line |

`LMS` makes a mode instruction **3 bytes** instead of 1:

```asm
; mode 2 line with LMS pointing at screen memory
    .byte $02+$40
    .word screen
```

Because ANTIC auto-increments the screen pointer after each mode line, only the
first playfield line normally needs LMS. A new LMS is required when the screen
data crosses a 4 KB boundary, or whenever you want a non-contiguous line.

## Graphics modes

The table above is the ANTIC view. From BASIC, the mode numbers and resolutions
are:

| BASIC mode | ANTIC | Resolution (normal) | Colours | Mode-line height |
|---|---|---|---|---|
| 0 | 2 | 320×192 (40×24 chars) | 2 | 8 |
| 1 | 6 | 160×192 (20×24 chars) | 4 | 8 |
| 2 | 7 | 160×192 (20×12 chars) | 4 | 16 |
| 3 | 8 | 40×24 blocks (each 4 cc × 8 lines) | 4 | 8 |
| 4 | 9 | 80×48 | 2 | 4 |
| 5 | A | 80×48 | 4 | 4 |
| 6 | B | 160×96 | 2 | 2 |
| 7 | D | 160×96 | 4 | 2 |
| 8 | F | 320×192 | 2 (luminance) | 1 |
| 9 | F + `PRIOR` 64 | 80×192 | 16 luminances of one hue | 1 |
| 10 | F + `PRIOR` 128 | 80×192 | 9 (all colour registers) | 1 |
| 11 | F + `PRIOR` 192 | 80×192 | 16 hues, fixed luminance | 1 |

Mode 8 is 1 bit per pixel: the "off" colour is `COLBK`, the "on" colour is
`COLPF1`'s luminance at the background hue. Modes 9–11 are GTIA-only; on a CTIA
machine they display as mode 8.

Character modes use `CHBASE` for the glyph set. Modes 2–5 use 128 characters
(1 KB); modes 6–7 use 64 characters (512 bytes) and take the character colour
from bits 7–6 of the screen byte. Multicolour modes 4/5 take 2 bits per pixel
and add `COLPF3` for inverse characters.

## DLI (display list interrupt)

A DLI fires when ANTIC finishes a mode line whose opcode has bit 7 set. It is an
**NMI**, so it pre-empts everything and runs through the `$FFFA` vector to the OS
NMI dispatcher, which jumps through `VDSLST` (`$0200/$0201`) if `NMIST` says DLI.
Enable it with `NMIEN` bit 7 (`$80`).

A DLI normally changes one or more GTIA colour/position registers for the next
band of scan lines, then returns. Because the registers are written mid-frame,
the effect is per-scan-line colour.

Rules:

- Save/restore `A`, `X`, `Y`; the NMI does not preserve them.
- Write `WSYNC` (`$D40A`) before changing colour registers so the change lands at
  the start of the next line rather than mid-line.
- End with `RTI` — the DLI is entered by a jump, with the NMI return frame on the
  stack.
- Budget for DMA: a DLI has roughly the horizontal-blank + overscan cycles of
  one line, not a whole frame.

Minimal colour-split DLI:

```asm
; install: VDSLST -> dli, NMIEN bit 7 set, DL line opcode |= $80
setup_dli
    lda #<dli
    sta $0200
    lda #>dli
    sta $0201
    lda #$C0          ; enable DLI + VBI
    sta $D40E
    rts

dli
    pha
    txa
    pha
    tya
    pha
    sta $D40A         ; WSYNC: start of next line
    lda #$1E          ; new COLPF0
    sta $D016
    lda #$D6          ; new COLBK
    sta $D01A
    pla
    tay
    pla
    tax
    pla
    rti
```

For multiple DLIs, either give each its own stub and chain `VDSLST` from one stub
to the next, or test `VCOUNT` in a single stub and dispatch. Always reset
`VDSLST` to the first stub during VBLANK so the chain stays in sync with the
frame.

## VBI (vertical blank interrupt)

The VBI is the other NMI source. `NMIEN` bit 6 (`$40`) enables it; it fires at the
end of the display list's `JVB`. The OS uses it for timers, shadow-register
copies, controller reads and the cursor. There are two hooks:

| Vector | Address | When it runs |
|---|---|---|
| `VVBLKI` (immediate) | `$0222/$0223` | At the start of VBLANK, before the OS stage-2 work |
| `VVBLKD` (deferred) | `$0224/$0225` | After the OS stage-2 work, at the end of VBLANK |

Both are reached by a **jump**, not a `JSR`, from the OS NMI handler. A user
routine must therefore end with a jump back into the OS:

- immediate VBI: `jmp SYSVBV` (`$E45F`) to continue to the deferred phase;
- deferred VBI: `jmp XITVBV` (`$E462`) to exit through the OS `RTI`.

The OS's `SETVBV` (`$E45C`) installs a vector safely: `A` = 6 (immediate) or
7 (deferred), `X` = high byte, `Y` = low byte of the routine.

An immediate VBI has roughly 3,800 cycles before the visible display starts; a
deferred VBI has the whole vertical blank (~20,000 cycles) but runs after the OS
has already done its work. Do not run long playfield updates in a deferred VBI on
a PAL machine without checking the timing — the display may already have started.

```asm
; install a deferred VBI
    lda #<vbi
    sta $0224
    lda #>vbi
    sta $0225
    lda #$40
    sta $D40E

vbi
    inc frame_counter
    ; ... per-frame work ...
    jmp $E462         ; XITVBV
```

## Scrolling

### Horizontal

1. Set the HS modifier (`+$10`) on every mode line that scrolls.
2. Use `LMS` on those lines and point it **16 bytes before** the visible data
   (the HSCROL buffer).
3. Write `HSCROL` 0–15 for fine movement. The screen shifts right as the value
   increases.
4. When `HSCROL` passes 15, reset it to 0 and increment every LMS pointer by 1
   (coarse scroll), wrapping at the end of the line buffer.

Classic wide-playfield technique: set `DMACTL` width to wide (3) and use a
buffer 48 bytes wide per line, displaying 40. The extra 8 bytes are the scroll
margin; scrolling `HSCROL` 0–15 and then advancing the LMS by one byte gives
smooth motion without garbage at the edges.

```asm
; one scrolling mode-2 line. screen_buf is 48 bytes/line.
scroll_line
    .byte $02+$10+$40     ; mode 2, HS, LMS
    .word screen_buf-16   ; 16-byte pre-roll
```

In mode F (GR.8), HSCROL moves in 2-pixel steps because the pixels are half a
colour clock wide. In GTIA modes 9–11, use even HSCROL values only.

### Vertical

1. Set the VS modifier (`+$20`) on the block of mode lines that forms the
   scrolling region.
2. The first line **without** VS after the region is the "buffer" line that
   supplies the new data at the bottom.
3. Write `VSCROL` 0 to (mode height − 1). At the wrap, reset `VSCROL` and move the
   screen pointer by one mode line (coarse scroll).

Vertical scroll works per scan line, so mixed-height mode lines in one region
need their heights accounted for. Blank lines cannot carry VS.

### Coarse scrolling without the scroll registers

Move the LMS pointer (or `SDLSTL/H`) by one line's byte count each step. This is
one byte per step in text modes and is cheaper than fine scrolling when you do
not need sub-character smoothness; it does produce a one-line jump instead of a
smooth pixel scroll.
