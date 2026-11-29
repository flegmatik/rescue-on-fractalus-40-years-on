# GTIA / CTIA, Color & Player-Missile Graphics

GTIA converts ANTIC's playfield/player data into colours and the video signal. It
also owns collision detection, the console keys, and the trigger/paddle inputs.
CTIA is the 400/800 predecessor: it lacks the three GTIA colour modes (9/10/11)
and has slightly different colour timing. This file covers `$D000–$D01F`; the
display list that feeds it is in [04 — ANTIC](04-antic-graphics.md).

## Register map

GTIA registers occupy `$D000–$D01F` (53248–53279) and repeat through `$D0FF`.
Many addresses are write/read pairs: writing sets an object, reading returns a
collision or trigger.

| Address | Decimal | Write | Read |
|---|---|---|---|
| `$D000` | 53248 | `HPOSP0` — player 0 horizontal position | `M0PF` — missile 0 vs playfield |
| `$D001` | 53249 | `HPOSP1` | `M1PF` |
| `$D002` | 53250 | `HPOSP2` | `M2PF` |
| `$D003` | 53251 | `HPOSP3` | `M3PF` |
| `$D004` | 53252 | `HPOSM0` — missile 0 horizontal position | `P0PF` — player 0 vs playfield |
| `$D005` | 53253 | `HPOSM1` | `P1PF` |
| `$D006` | 53254 | `HPOSM2` | `P2PF` |
| `$D007` | 53255 | `HPOSM3` | `P3PF` |
| `$D008` | 53256 | `SIZEP0` — player 0 width | `M0PL` — missile 0 vs players |
| `$D009` | 53257 | `SIZEP1` | `M1PL` |
| `$D00A` | 53258 | `SIZEP2` | `M2PL` |
| `$D00B` | 53259 | `SIZEP3` | `M3PL` |
| `$D00C` | 53260 | `SIZEM` — all missile widths | `P0PL` — player 0 vs players |
| `$D00D` | 53261 | `GRAFP0` | `P1PL` |
| `$D00E` | 53262 | `GRAFP1` | `P2PL` |
| `$D00F` | 53263 | `GRAFP2` | `P3PL` |
| `$D010` | 53264 | `GRAFP3` | `TRIG0` |
| `$D011` | 53265 | `GRAFM` | `TRIG1` |
| `$D012` | 53266 | `COLPM0` — player/missile 0 colour | `TRIG2` |
| `$D013` | 53267 | `COLPM1` | `TRIG3` |
| `$D014` | 53268 | `COLPM2` | — |
| `$D015` | 53269 | `COLPM3` | — |
| `$D016` | 53270 | `COLPF0` — playfield 0 colour | — |
| `$D017` | 53271 | `COLPF1` | — |
| `$D018` | 53272 | `COLPF2` | — |
| `$D019` | 53273 | `COLPF3` | — |
| `$D01A` | 53274 | `COLBK` — background/border colour | — |
| `$D01B` | 53275 | `PRIOR` — priority and GTIA mode | — |
| `$D01C` | 53276 | `VDELAY` — vertical delay per object | — |
| `$D01D` | 53277 | `GRACTL` — P/M DMA and trigger latch | — |
| `$D01E` | 53278 | `HITCLR` — write anything to clear collisions | — |
| `$D01F` | 53279 | `CONSOL` — console speaker/clear | `CONSOL` — console keys |

RAM shadows used by the OS:

| Shadow | Address | Mirrors |
|---|---|---|
| `PCOLR0–3` | `$02C0–$02C3` | `COLPM0–3` `$D012–$D015` |
| `COLOR0–3` | `$02C4–$02C7` | `COLPF0–3` `$D016–$D019` |
| `COLOR4` | `$02C8` | `COLBK` `$D01A` |
| `GPRIOR` | `$026F` | `PRIOR` `$D01B` |
| `STRIG0–3` | `$0284–$0287` | `TRIG0–3` `$D010–$D013` |
| `PADDL0–7` | `$0270–$0277` | POKEY `POT0–7` |

## Colour

GTIA has a fixed palette of **16 hues × 16 luminances = 256 colours**. A colour
register value is:

```
value = hue * 16 + luminance
```

Hue is the high nibble (0–15), luminance the low nibble. The low luminance bit
makes only a slight difference, so the even values 0, 2, 4 … 14 are the practical
steps (`$1E` and `$1F` are nearly identical). Luminance 0 is black for every hue;
14 is the brightest.

| Hue | Colour | Hue | Colour |
|---|---|---|---|
| 0 | grey / white | 8 | medium blue |
| 1 | gold / rust | 9 | dark blue |
| 2 | red-orange | 10 | blue-grey |
| 3 | dark orange | 11 | olive green |
| 4 | red | 12 | medium green |
| 5 | dark lavender / purple | 13 | dark green |
| 6 | cobalt blue | 14 | orange-green |
| 7 | ultramarine | 15 | orange |

The OS sets per-mode defaults: `GRAPHICS 0` uses a medium-blue `COLBK` with a
near-white `COLPF2` (the classic blue screen). `COLOR0`–`COLOR4` in BASIC map to
`COLPF0`–`COLPF3` and `COLBK`; `SETCOLOR 2,hue,lum` writes `COLPF2`.

For a given hue, a luminance ramp is a clean way to shade an object without
changing hue:

```asm
; fade player 0 from dark to bright red (hue 4)
    lda #4*16+2
    sta $02C0         ; PCOLR0 shadow
```

### GTIA colour modes

`PRIOR` bits 6–7 reinterpret the playfield (normally ANTIC mode F) in three
special ways:

| `PRIOR` bits 7:6 | Value | Mode | Colours |
|---|---|---|---|
| 0 1 | `$40` (64) | 9 | 16 luminances of the `COLBK` hue |
| 1 0 | `$80` (128) | 10 | 9 colours: `PCOLR0–3` + `COLPF0–3` + `COLBK` |
| 1 1 | `$C0` (192) | 11 | 16 hues at the `COLBK` luminance |

In mode 9, set the hue with `COLBK` and use the pixel value as luminance. In mode
10 every pixel value 0–8 selects one of the nine colour registers, so the
"playfield" is an index into the palette. Mode 11 uses the pixel value as a hue
and the background as a common luminance. Modes 9 and 11 have no usable
player/playfield collision detection; mode 10 collides only for the playfield
colours that correspond to the normal registers. On CTIA machines, `PRIOR`
modes 6/7 are ignored and the screen displays as mode 8.

## PRIOR register

`PRIOR` (`$D01B`, shadow `GPRIOR` `$026F`) controls the priority of players vs
playfields, the fifth player, multicolour players, and the GTIA mode.

| Bit | Decimal | Meaning |
|---|---|---|
| 0–3 | `$01`,`$02`,`$04`,`$08` | Priority select (choose one) |
| 4 | `$10` (16) | Fifth player: combine M0–M3 into an 8-bit player |
| 5 | `$20` (32) | Multicolour players: OR overlapping P0/P1 and P2/P3 |
| 6–7 | `$40`/`$80`/`$C0` | GTIA mode 9 / 10 / 11 |

The four priority selections (the value is one of 1, 2, 4, 8):

| Value | Front → back |
|---|---|
| 1 | P0–P3 → PF0–PF3 → background |
| 2 | P0–P1 → PF0–PF3 → P2–P3 → background |
| 4 | PF0–PF3 → P0–P3 → background |
| 8 | PF0–PF1 → P0–P3 → PF2–PF3 → background |

Value 0 behaves like all players in front. The ordering is per *object group*:
all four players are ordered together against all four playfields; it is not a
per-player ordering. Overlaps that the priority logic cannot resolve (e.g. P1
over P3 with multicolour off) display as black.

Multicolour players (bit 5) OR the colours of P0/P1 and P2/P3 in their overlap
areas, producing a third colour per pair. It works only for the 0/1 and 2/3
pairs; P1 over P3 stays black. The fifth player (bit 4) makes the four 2-bit
missiles behave as one 8-bit player, useful for a wide sprite or a software
"fifth" object.

## Player/missile graphics

P/M graphics are ANTIC-fetched strips of 8-bit (players) or 2-bit (missiles)
data, overlaid by GTIA. `PMBASE` (`$D407`) holds the high byte of the base; the
area must be aligned:

- **single-line** P/M: 2 KB boundary, 256 bytes per object;
- **double-line** P/M: 1 KB boundary, 128 bytes per object.

Layout (single-line, 2 KB):

| Offset | Object |
|---|---|
| `PMBASE+$000–$2FF` | unused |
| `PMBASE+$300–$3FF` | missiles 0–3 (two bits each, all in one byte) |
| `PMBASE+$400–$4FF` | player 0 |
| `PMBASE+$500–$5FF` | player 1 |
| `PMBASE+$600–$6FF` | player 2 |
| `PMBASE+$700–$7FF` | player 3 |

Double-line halves the object sizes and moves the block down: `$000–$17F` is
unused, missiles occupy `+$180–$1FF`, then players at `+$200–$27F`,
`+$280–$2FF`, `+$300–$37F` and `+$380–$3FF`.

Each player byte is 8 pixels wide, MSB = leftmost pixel. Each byte of the
missile area holds all four missiles, two bits each (M0 bits 1:0, M1 bits 3:2,
M2 bits 5:4, M3 bits 7:6), so a missile is 2 pixels wide; `SIZEM` can double or
quadruple that. In fifth-player mode the four 2-bit missiles are concatenated
into one 8-bit player.

### Enabling

1. Set `PMBASE`.
2. Set `DMACTL` (`$D400`/`SDMCTL`) bits 2/3 for missile/player DMA and bit 4 for
   single-line (clear it for double-line).
3. Set `GRACTL` (`$D01D`) bit 0 for missiles and bit 1 for players. Both
   `DMACTL` and `GRACTL` must agree or nothing displays.
4. Clear the P/M memory (zero bytes) and set colours/positions.
5. Clear collisions with `HITCLR` before testing.

```asm
; single-line P/M area at $2000, player 0 visible
    lda #$20
    sta $D407         ; PMBASE = $20 -> $2000
    lda #$3E          ; std playfield + missile + player DMA + 1-line + DL DMA
    sta $D400
    sta $022F         ; keep SDMCTL shadow in sync
    lda #$03          ; GRACTL: enable missiles + players
    sta $D01D
    lda #0
    sta $D01E         ; clear collisions

    ldx #0
clear_p0
    sta $2400,x       ; player 0 shape
    inx
    bne clear_p0

    lda #$50
    sta $D000         ; HPOSP0
    lda #$2A
    sta $02C0         ; PCOLR0 = orange, luminance 10
    lda #$18
    sta $2400         ; a simple 8-pixel-wide shape on the first line
```

### Moving objects

| Axis | Method |
|---|---|
| Horizontal | Write `HPOSP0–3` / `HPOSM0–3` (0–227; visible range ≈ 48–208 for a standard playfield) |
| Vertical (coarse) | Copy the shape bytes up/down in the P/M area |
| Vertical (fine) | Set `VDELAY` (`$D01C`) bit for the object to shift it one scan line down; works with double-line resolution |
| Size | `SIZEPx`: 0/2 = normal (8 cc), 1 = double (16 cc), 3 = quadruple (32 cc); `SIZEM` two bits per missile (M0 bits 1:0 … M3 bits 7:6) |
| Shape | Write the P/M memory (DMA on) or `GRAFPx`/`GRAFM` directly (DMA off) |

`VDELAY` bits: 7 = P3, 6 = P2, 5 = P1, 4 = P0, 3 = M3, 2 = M2, 1 = M1,
0 = M0. It delays the corresponding object by one line; moving more than one
line means moving bytes in memory.

Single-line vs double-line: with double-line, each byte is two scan lines tall
and the object is half as high in memory for the same screen height; with
single-line, each byte is one line and you get full vertical resolution. Most
games use double-line for the extra range/speed and single-line when smooth
vertical motion is essential. `DMACTL` bit 4 selects single-line.

### Direct GRAF writes

With DMA disabled (`DMACTL` bits 2/3 clear, `GRACTL=0`), writing `GRAFP0–3`
(`$D00D–$D010`) and `GRAFM` (`$D011`) displays the byte directly for the whole
screen height. This is useful for solid bars, borders and simple test patterns,
but there is no per-line shape.

## Collisions

GTIA records overlaps in 16 read registers at `$D000–$D00F`. Each is a bit mask
of the objects that collided; a set bit means a collision occurred. Write
anything to `HITCLR` (`$D01E`) to clear all of them.

| Address | Register | Bits 0–3 mean |
|---|---|---|
| `$D000` | `M0PF` | playfield 0–3 |
| `$D001` | `M1PF` | playfield 0–3 |
| `$D002` | `M2PF` | playfield 0–3 |
| `$D003` | `M3PF` | playfield 0–3 |
| `$D004` | `P0PF` | playfield 0–3 |
| `$D005` | `P1PF` | playfield 0–3 |
| `$D006` | `P2PF` | playfield 0–3 |
| `$D007` | `P3PF` | playfield 0–3 |
| `$D008` | `M0PL` | player 0–3 |
| `$D009` | `M1PL` | player 0–3 |
| `$D00A` | `M2PL` | player 0–3 |
| `$D00B` | `M3PL` | player 0–3 |
| `$D00C` | `P0PL` | player 0–3 |
| `$D00D` | `P1PL` | player 0–3 |
| `$D00E` | `P2PL` | player 0–3 |
| `$D00F` | `P3PL` | player 0–3 |

(References often say "15 collision registers"; there are 16 read addresses, but
`$D00F` shares its address with `GRAFP2` and is the one most often omitted. Read
all 16 if you need P3-vs-player detection.)

Notes:

- The collision registers accumulate: a second collision ORs another bit into
  the same register. Clear `HITCLR` *before* the event you care about, then read
  immediately after.
- Missile–missile collisions are not recorded; use a player or software check.
- Player/missile vs playfield works only where the playfield is enabled and the
  object is DMA-enabled. GTIA modes 9/11 have no reliable playfield collision;
  mode 10 collides only with the registers that map to normal playfield colours.
- The usual game loop is: `sta HITCLR` → move objects → read `$D000–$D00F` →
  react. Reading a collision register does not clear it.

## Console keys and triggers

`CONSOL` (`$D01F`) reads the three console keys, **active low**:

| Bit | Decimal | Key |
|---|---|---|
| 0 | 1 | START |
| 1 | 2 | SELECT |
| 2 | 4 | OPTION |

No key pressed reads `$07`; START alone reads `$06`, OPTION alone `$03`. Writing
`$08` clears the register and writing 0–8 produces a click on the console
speaker (useful for simple sound effects). The OS refreshes `CONSOL` during
VBLANK.

Joystick/paddle triggers appear in `TRIG0–3` (`$D010–$D013`, read) and are copied
to `STRIG0–3` (`$0284–$0287`) by the OS. **0 = pressed**, 1 = released. The
`GRACTL` bit 2 (`$04`) latches the triggers so a short press is remembered until
the bit is cleared.

Joystick directions and the fire button are read from PIA `PORTA` (`$D300`) and
the `STICK0–3`/`STRIG0–3` shadows; paddles are read through POKEY (see
[06 — POKEY](06-pokey-audio.md#paddles)).
