# POKEY — Sound, Keyboard & Paddles

POKEY is the Atari's I/O chip: four sound channels, keyboard scan/debounce, eight
paddle inputs, the serial bus (SIO), timers and IRQ sources, and a random-number
register. Its registers occupy `$D200–$D20F` (53760–53775) and repeat every
`$10` through `$D2FF`. Many addresses are write/read pairs. For the 6502 side of
interrupts see [01](01-6502-isa.md#reset-and-interrupts); for the PIA joystick
port see [05](05-gtia-player-missile.md#console-keys-and-triggers).

## Register map

| Address | Decimal | Write | Read |
|---|---|---|---|
| `$D200` | 53760 | `AUDF1` — channel 1 frequency divider | `POT0` — paddle 0 |
| `$D201` | 53761 | `AUDC1` — channel 1 control (distortion/volume) | `POT1` |
| `$D202` | 53762 | `AUDF2` | `POT2` |
| `$D203` | 53763 | `AUDC2` | `POT3` |
| `$D204` | 53764 | `AUDF3` | `POT4` |
| `$D205` | 53765 | `AUDC3` | `POT5` |
| `$D206` | 53766 | `AUDF4` | `POT6` |
| `$D207` | 53767 | `AUDC4` | `POT7` |
| `$D208` | 53768 | `AUDCTL` — global audio control | `ALLPOT` — all paddle valid bits |
| `$D209` | 53769 | `STIMER` — start timers | `KBCODE` — last key code |
| `$D20A` | 53770 | `SKREST` — reset serial status latches | `RANDOM` — 8-bit random |
| `$D20B` | 53771 | `POTGO` — start paddle scan | — |
| `$D20C` | 53772 | unused | — |
| `$D20D` | 53773 | `SEROUT` — serial output byte | `SERIN` — serial input byte |
| `$D20E` | 53774 | `IRQEN` — IRQ enables | `IRQST` — IRQ status (active low) |
| `$D20F` | 53775 | `SKCTL` — serial/keyboard control | `SKSTAT` — serial/keyboard status |

OS shadows: `PADDL0–7` at `$0270–$0277`, `STICK0–3` at `$0278–$027B`,
`STRIG0–3` at `$0284–$0287`, keyboard code `CH` at `$02FC`.

## Sound generation

Each channel has two registers:

- `AUDFx` — an 8-bit divider. POKEY adds 1, so the divide value is `AUDF+1`.
- `AUDCx` — bits 7–5 distortion (noise source), bits 3–0 volume (0–15), bit 4
  "volume only" (forces a DC output; used for clicks and sample playback).

For a pure tone with the standard 64 kHz clock (NTSC):

```
output frequency ≈ 63921 / (2 × (AUDF + 1))  Hz
```

so `AUDF=121` gives ≈ 262 Hz (middle C), confirming the pitch table below. A
larger `AUDF` is a lower note. `AUDCTL` can switch the clock to 15 kHz, 1.79 MHz,
or join two channels into a 16-bit divider for a much lower range.

### Distortion

| Bits 7–5 | `AUDC` high nibble | BASIC distortion | Noise source |
|---|---|---|---|
| 0 0 0 | `$00` | 0 | 5-bit poly, then 17-bit poly |
| 0 0 1 | `$20` | 2 | 5-bit poly only |
| 0 1 0 | `$40` | 4 | 5-bit poly, then 4-bit poly |
| 0 1 1 | `$60` | 6 | 5-bit poly only |
| 1 0 0 | `$80` | 8 | 17-bit poly only |
| 1 0 1 | `$A0` | 10 | pure tone (no poly) |
| 1 1 0 | `$C0` | 12 | 4-bit poly only |
| 1 1 1 | `$E0` | 14 | pure tone (no poly) |

BASIC's `SOUND` takes an even distortion 0–14, which selects these rows
(`AUDC = distortion*16 + volume`). The odd values also exist in hardware, but
BASIC does not expose them. The 4-bit poly repeats every 15 clocks and sounds tonal; the 17-bit
poly is the long "white noise" source; the 5-bit poly is a short buzzy pattern.
Set `AUDCTL` bit 7 to turn the 17-bit poly into a 9-bit one (a more obviously
repeating pattern).

### Pitch table (pure tone)

Values are `AUDF` dividers for a pure tone (`AUDC` = `$A0` + volume) on the
standard 64 kHz clock. Lower value = higher pitch. Octave 1 is the lowest octave
and octave 5 the highest; **121 = middle C** (marked `*`).

| Note | Octave 1 | Octave 2 | Octave 3 | Octave 4 | Octave 5 |
|---|---|---|---|---|---|
| C | 243 | 121* | 60 | 29 | 14 |
| B | 255 | 128 | 64 | 31 | 15 |
| A# / Bb | — | 136 | 68 | 33 | 16 |
| A | — | 144 | 72 | 35 | 17 |
| G# / Ab | — | 153 | 76 | 37 | 18 |
| G | — | 162 | 81 | 40 | 19 |
| F# / Gb | — | 173 | 85 | 42 | 21 |
| F | — | 182 | 91 | 45 | 22 |
| E | — | 193 | 96 | 47 | 23 |
| D# / Eb | — | 204 | 102 | 50 | 24 |
| D | — | 217 | 108 | 53 | 26 |
| C# / Db | — | 230 | 114 | 57 | 27 |

Transcribed from *Mapping the Atari*, Appendix Six. The source prints the
columns right-to-left (14 29 60 121 243); the table above is ordered low pitch
to high. Notes below C in octave 1 exceed 255 and are not available without
joining channels. The `*` marks middle C at 121.

Playing a note is two stores:

```asm
; channel 1: middle C, pure tone, volume 8
    lda #121
    sta $D200         ; AUDF1
    lda #$A8          ; distortion 10 (pure) + volume 8
    sta $D201         ; AUDC1
```

### AUDCTL — `$D208`

| Bit | Decimal | Meaning |
|---|---|---|
| 0 | `$01` | 15 kHz clock base instead of 64 kHz |
| 1 | `$02` | High-pass filter on channel 2, clocked by channel 4 |
| 2 | `$04` | High-pass filter on channel 1, clocked by channel 3 |
| 3 | `$08` | Join channels 3+4 into one 16-bit divider |
| 4 | `$10` | Join channels 1+2 into one 16-bit divider |
| 5 | `$20` | Clock channel 3 from 1.79 MHz |
| 6 | `$40` | Clock channel 1 from 1.79 MHz |
| 7 | `$80` | 9-bit poly instead of 17-bit |

Joining channels gives a 16-bit divider: the lower-numbered channel is the low
byte and the higher-numbered channel the high byte. The 1.79 MHz clock bits give
the highest pitches; 15 kHz gives the lowest. The high-pass filters subtract one
channel's clock from another and are mainly for effects. Initialise with
`AUDCTL=0` and `SKCTL=3` (the equivalent of BASIC `SOUND 0,0,0,0`).

```asm
; 16-bit frequency on channels 1+2: AUDF1 = low, AUDF2 = high
    lda #0
    sta $D208
    lda #$10          ; join 1+2
    sta $D208
    lda #$00
    sta $D200         ; low byte
    lda #$02
    sta $D202         ; high byte
    lda #$A8
    sta $D201         ; pure tone, volume 8
```

## Keyboard

POKEY scans the keyboard matrix and debounces it. Two registers matter:

- `KBCODE` (`$D209`, read) — the code of the last key, copied to `CH` (`$02FC`)
  by the OS. Bit 7 = CONTROL, bit 6 = SHIFT.
- `SKCTL` (`$D20F`, write) — bit 0 enables debounce, bit 1 enables scanning,
  bit 2 selects the fast paddle scan. Write `3` to enable normal keyboard
  operation.
- `SKSTAT` (`$D20F`, read) — bit 2 = last key still pressed, bit 3 = SHIFT
  pressed, bit 5 = keyboard over-run.

The standard reset sequence writes 0 then 3 to `SKCTL`. `SKREST` (`$D20A`) is a
separate register that resets the serial-status latches (bits 5–7 of `SKSTAT`),
not the keyboard debounce.

Reading a key from a game loop is normally done through the OS `CH` shadow
(`$02FC`), which the VBLANK keyboard handler updates with the ATASCII code; use
`KBCODE` only in a custom keyboard IRQ handler. The OS keyboard IRQ is enabled by
`IRQEN` bit 6 (`$40`).

## Paddles

The eight paddle inputs are read as 8-bit values:

- `POT0–7` (`$D200–$D207`, read) — paddle position, 0–228 approximately. The
  value **decreases** as the knob is turned clockwise; values below ~40 or above
  ~200 are in the edge region that some TVs hide.
- `ALLPOT` (`$D208`, read) — one bit per paddle; a **0** bit means that paddle's
  value is valid/finished.
- `POTGO` (`$D20B`, write) — writing anything starts a scan. The normal scan
  takes about one frame (228 scan lines); `SKCTL` bit 2 (`$04`) selects the fast
  two-line scan.
- OS shadows `PADDL0–7` at `$0270–$0277`.

Typical poll:

```asm
    sta $D20B         ; POTGO: start scan
wait
    lda $D208         ; ALLPOT
    and #$01          ; paddle 0 still scanning?
    bne wait          ; 1 = not valid yet
    lda $D200         ; POT0
```

Because the scan takes most of a frame, read paddles once per VBI or once per
game frame, not inside a tight loop. `POTGO` resets the POT registers to zero
before the scan, so never start a scan and read in the same instant.

## RANDOM

Reading `$D20A` returns the high 8 bits of the 17-bit polynomial counter (9 bits
if `AUDCTL` bit 7 is set). It is a true hardware noise source, not a software
LFSR:

```asm
    lda $D20A
    and #$07          ; random 0-7
```

It changes at the clock rate, so successive reads are effectively random for
game use. Do not write to `$D20A` expecting a seed — writes go to `SKREST`.

## SIO and IRQ

`IRQEN` (`$D20E`, write) enables POKEY interrupt sources; `IRQST` (`$D20E`,
read) shows them **active low** (a 0 bit = interrupt pending). The same bit
layout:

| Bit | Decimal | Source | Vector |
|---|---|---|---|
| 0 | 1 | Timer 1 | `VTIMR1` `$0210/$0211` |
| 1 | 2 | Timer 2 | `VTIMR2` `$0212/$0213` |
| 2 | 4 | Timer 4 | `VTIMR4` `$0214/$0215` (OS B only) |
| 3 | 8 | Serial output done | `VSEROC` `$020E/$020F` |
| 4 | 16 | Serial output data needed | `VSEROR` `$020C/$020D` |
| 5 | 32 | Serial input data ready | `VSERIN` `$020A/$020B` |
| 6 | 64 | Other key pressed | `VKEYBD` `$0208/$0209` |
| 7 | 128 | BREAK key | via `VBREAK`/OS |

All maskable IRQs vector through `$FFFE/$FFFF` to the OS dispatcher, which reads
`IRQST` and the PIA status to find the cause, then jumps through the RAM vector
for that source. `STIMER` (`$D209`) loads and starts the AUDF timers. The serial
bus uses `SEROUT`/`SERIN` (`$D20D`) at 19200 baud, with the baud rate generated
from `AUDF2`/`AUDF3` and `AUDCTL`; SIO is normally driven by the OS, not
reimplemented in game code.

For a game, disable the sources you do not need (`IRQEN=0`) and keep the OS
keyboard/VBI IRQs working, or take over `IRQEN` entirely and install your own
handler through `$FFFE` — but then the OS timer, keyboard and serial services
stop unless you replicate them.
