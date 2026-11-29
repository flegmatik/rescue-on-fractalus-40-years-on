# PIA, Joysticks, Paddles & Console Keys

Player input reaches the Atari through three different chips: the **6520 PIA**
reads the four controller jacks, **GTIA** reads the joystick triggers and the
console keys, and **POKEY** reads the eight paddles. The OS normally copies the
raw hardware into page-2 shadows once per frame, so game code can read the
shadows instead of the hardware. The PIA's registers are at `$D300–$D303`
(54016–54019); the chip itself is introduced in
[03 — Hardware](03-atari-hardware.md#pia-6520).

## PIA registers

The 6520 has two 8-bit ports, each with a data register and a control register.
The four registers repeat through the `$D3xx` block; use the canonical
addresses.

| Address | Decimal | Name | Direction | Function |
|---|---|---|---|---|
| `$D300` | 54016 | `PORTA` | R/W | Port 1: jacks 1 and 2 data (or direction register) |
| `$D301` | 54017 | `PORTB` | R/W | Port 2: jacks 3 and 4 data — **memory/bank control on XL/XE** |
| `$D302` | 54018 | `PACTL` | R/W | Port A control: data/direction select, cassette motor, IRQ |
| `$D303` | 54019 | `PBCTL` | R/W | Port B control (same layout as `PACTL`) |

Port assignment:

| Port | Low nibble (bits 0–3) | High nibble (bits 4–7) |
|---|---|---|
| `PORTA` | jack 1 | jack 2 |
| `PORTB` | jack 3 | jack 4 (400/800 only) |

Each nibble is four active-low direction lines: bit 0 = forward/up, bit 1 =
back/ down, bit 2 = left, bit 3 = right. A **0 means the switch is closed**
(direction pressed); a released direction reads 1. A centred stick therefore
reads `$0F` in its nibble.

`PACTL` bit 2 selects what `PORTA` means: 1 = data register (normal), 0 =
direction register (DDR). The OS keeps bit 2 set and uses `$34` (52) with the
cassette motor on and `$3C` (60) with it off, so do not clear bit 2 unless you
intend to reprogram the port. Bits 5 and 4 are kept at 1 and bit 6 at 0. Bit 3
drives the cassette motor (0 = on).

On the **400/800**, `PORTB` is simply the second controller port, and the OS
copies it into `STICK2/STICK3`. On the **XL/XE**, `PORTB` is the memory and bank
control register: bit 0 enables the OS ROM, bit 1 disables BASIC, bits 2–3
select an extended-RAM bank, bits 4–5 map that bank over `$4000–$7FFF` for CPU
and ANTIC, and bit 7 maps RAM over the self-test. Writing controller data there
would swap out the running code — see
[03 — Hardware](03-atari-hardware.md#hardware-register-blocks). Jacks 3 and 4
therefore have no useful `PORTB` data path on an XL/XE.

## Joysticks (STICK)

The OS shadows are at `$0278–$027B` (632–635):

| Shadow | Address | Source |
|---|---|---|
| `STICK0` | `$0278` | `PORTA` bits 0–3 (jack 1) |
| `STICK1` | `$0279` | `PORTA` bits 4–7 (jack 2) |
| `STICK2` | `$027A` | `PORTB` bits 0–3 (jack 3, 400/800) |
| `STICK3` | `$027B` | `PORTB` bits 4–7 (jack 4, 400/800) |

The nibble is **active low**. All sixteen values, with bit 0 = up, bit 1 =
down, bit 2 = left, bit 3 = right:

| Value | Binary (RLDU) | Direction |
|---|---|---|
| 15 | `1111` | centred / nothing pressed |
| 14 | `1110` | up |
| 13 | `1101` | down |
| 12 | `1100` | up + down (not physically reachable) |
| 11 | `1011` | left |
| 10 | `1010` | up + left |
| 9 | `1001` | down + left |
| 8 | `1000` | up + down + left (not reachable) |
| 7 | `0111` | right |
| 6 | `0110` | up + right |
| 5 | `0101` | down + right |
| 4 | `0100` | up + down + right (not reachable) |
| 3 | `0011` | left + right (not reachable) |
| 2 | `0010` | up + left + right (not reachable) |
| 1 | `0001` | down + left + right (not reachable) |
| 0 | `0000` | all four (not reachable) |

Only nine values occur on real hardware: the centre, the four cardinals and the
four diagonals. The impossible combinations appear when a switch or a cable
fails, so treat them as "no input" rather than as a direction.

A table decode is the cheapest way to turn the nibble into a direction code,
and it also gives you a natural place to fold diagonals into a single axis
decision:

```asm
; direction codes returned in A:
;   0 = none, 1 = up, 2 = down, 3 = left, 4 = right,
;   5 = up-left, 6 = up-right, 7 = down-left, 8 = down-right
;   $FF = impossible combination
stick_dir
    .byte 0, $FF, $FF, $FF     ; 0-3
    .byte $FF, 8, 6, $FF       ; 4-7   down-right, up-right
    .byte $FF, 7, 5, $FF       ; 8-B   down-left, up-left
    .byte $FF, 2, 1, 0         ; C-F   down, up, centre

read_stick
    lda $0278                  ; STICK0
    and #$0F
    tax
    lda stick_dir,x
    cmp #$FF
    bne have_input
    lda #0                     ; bad combination: ignore
have_input
    rts
```

Many games decode the two axes independently instead of using the nine-value
nibble, because that lets a player slide along a wall while holding a diagonal
and avoids "sticky" diagonals. Test bits 0/1 for vertical and 2/3 for
horizontal, then move each axis separately. Crawford singles out exactly this
problem — the ambiguous diagonal in *Jawbreaker* and *Mouskattack* — as a way
to make players believe the joystick is broken (see
[09 — Game Design](09-game-design.md#design-techniques-and-ideals)).

Read the stick once per frame, normally in the VBI or at the top of the game
loop, and keep a `last_stick` byte if you need edge-triggered actions. A tight
poll of `$0278` inside a raster routine is pointless: the shadow only changes
when the OS refreshes it during VBLANK.

## Triggers (STRIG)

The four joystick fire buttons are read by GTIA at `$D010–$D013` and copied by
the OS to `STRIG0–STRIG3` at `$0284–$0287` (644–647). They are **active low**:
0 = pressed, 1 = released.

| Shadow | Address | Hardware | Jack |
|---|---|---|---|
| `STRIG0` | `$0284` | `TRIG0` `$D010` | 1 |
| `STRIG1` | `$0285` | `TRIG1` `$D011` | 2 |
| `STRIG2` | `$0286` | `TRIG2` `$D012` | 3 |
| `STRIG3` | `$0287` | `TRIG3` `$D013` | 4 |

`$D010/$D011` are write-only `GRAFP3`/`GRAFM` registers; only the read
direction is the trigger. `GRACTL` (`$D01D`) bit 2 (`$04`) latches the trigger
inputs: while it is set a short press is remembered until you clear the bit.
Writing `GRACTL` with the bit clear re-arms the latch and discards any stored
press. See [05 — GTIA](05-gtia-player-missile.md#console-keys-and-triggers).

A per-frame, edge-triggered check with simple debounce:

```asm
; fire0 = 1 on the frame the button goes down, else 0
check_fire
    lda #0
    sta fire0
    lda $0284           ; STRIG0: 0 = pressed
    and #$01
    bne released        ; 1 = not pressed
    lda fire_held
    bne done            ; already down last frame: no repeat
    lda #1
    sta fire0           ; new press
    sta fire_held
    rts

released
    sta fire_held       ; A = 0 here
done
    rts
```

Because the shadow is refreshed once per frame, this naturally debounces at 50
or 60 Hz. If you use the latch in `GRACTL`, read the latch before clearing it,
and remember that a latched press survives until you clear the bit — useful for
"fire was pressed since the last check" logic, dangerous if you forget to
re-arm.

Paddle buttons (`PTRIG`) share the same physical lines as the joystick
left/right switches. Do not read `STRIG` and `PTRIG` on the same jack and expect
two independent buttons.

## Paddles

Paddles are potentiometers, not switches, so they are read by POKEY's
successive-approximation scan. The full register description, timing and
`POTGO`/`ALLPOT` protocol are in
[06 — POKEY](06-pokey-audio.md#paddles); this section only covers the shadow
and trigger side.

| Item | Address | Notes |
|---|---|---|
| `PADDL0–7` | `$0270–$0277` | OS shadows of `POT0–7`, 8-bit 0–228 |
| `POT0–7` | `$D200–$D207` | POKEY, read; value falls as the knob turns clockwise |
| `ALLPOT` | `$D208` | read; 0 bit = that pot's value is valid |
| `POTGO` | `$D20B` | write anything to start a scan |
| `PTRIG0–3` | `$027C–$027F` | paddle triggers, jacks 1–2, from `PORTA` |
| `PTRIG4–7` | `$0280–$0283` | paddle triggers, jacks 3–4, from `PORTB` |

The paddles are paired: `PADDL0/PADDL1` are the two pots on jack 1,
`PADDL2/PADDL3` on jack 2, and so on. `PTRIG` is active low (0 = pressed). On a
400/800 the `PTRIG` lines are the same pins as the joystick left/right
directions, so `PTRIG(n+1) - PTRIG(n)` reads −1, 0 or +1 for left, centre,
right — a cheap way to use a paddle jack as a three-position switch.

The OS refresh of `PADDL0–7` during VBLANK means a game can read the shadows
once per frame and never touch POKEY. Only start a `POTGO` scan yourself if you
need a fresh value inside a frame; the normal scan takes about one frame.

## Console keys

The three console keys are read directly from `CONSOL` (`$D01F`, 53279). There
is **no RAM shadow** for them.

| Bit | Decimal | Key | Pressed value |
|---|---|---|---|
| 0 | 1 | START | 0 |
| 1 | 2 | SELECT | 0 |
| 2 | 4 | OPTION | 0 |

With nothing pressed `CONSOL` reads `$07`; START alone reads `$06`, OPTION alone
`$03`. The write side of the same address is different: writing `$08` clears the
register, and writing 0–8 produces a click on the console speaker (a cheap
sound effect). The OS reads `CONSOL` during VBLANK and also writes it to silence
the speaker. For the GTIA register context see
[05 — GTIA](05-gtia-player-missile.md#console-keys-and-triggers).

```asm
; wait for START, ignoring SELECT/OPTION
wait_start
    lda $D01F
    and #$01
    bne wait_start     ; 1 = START not pressed
```

Console keys generate **no interrupt**; you must poll. Read the register twice
with a delay, or require the same value on two consecutive frames, because a
mechanical press bounces. Also note that pressing RESET is not a console key —
it is an NMI and a chip reset (see [08](08-os-vectors-cio.md#boot-and-reset)).

## Keyboard (brief)

The keyboard is POKEY's job; the scan, debounce and `SKCTL`/`SKSTAT` details are
in [06 — POKEY](06-pokey-audio.md#keyboard). For game input the relevant facts
are:

- `CH` (`$02FC`) holds the ATASCII code of the last key, updated by the OS
  VBLANK handler. This is the usual "read a key" location.
- `KBCODE` (`$D209`) is the raw key code, with bit 7 = CONTROL and bit 6 =
  SHIFT; it is intended for a custom `VKEYBD` handler, not for polling.
- The OS also keeps the raw key code at `$02F2` before conversion.
- `SKCTL` (`$D20F`) must be `3` for normal scan/debounce.
- **HELP** (XL/XE only; the 400/800 have no HELP key) is a normal keyboard IRQ
  with `KBCODE & $3F` = `$11` (`$51` with SHIFT, `$91` with CONTROL). The XL OS
  does not pass it to `CH`: its keyboard IRQ stores the raw code in `HELPFG`
  (`$02DC`) instead. Source: the XL OS ROM's `VKEYBD` handler at `$FC5E`
  (`and #$3F / cmp #$11 / bne / stx $02DC`), not in the PDFs under `docs/`;
  cc65's `atari.h` agrees (`KEY_HELP` = `$11`).

### Keyboard code table (`KBCODE & $3F`, unshifted)

`KBCODE` bits 0-5 identify the key (bit 6 = SHIFT, bit 7 = CONTROL are added to the same code). The keys' codes (the matrix is not alphabetical):

| Code | Key | Code | Key | Code | Key | Code | Key |
|---|---|---|---|---|---|---|---|
| `$00` | L | `$10` | V | `$20` | , | `$30` | 9 |
| `$01` | J | `$11` | HELP | `$21` | SPACE | `$32` | 0 |
| `$02` | ; | `$12` | C | `$22` | . | `$33` | 7 |
| `$05` | K | `$15` | B | `$23` | N | `$34` | DELETE BACK S |
| `$06` | + | `$16` | X | `$25` | M | `$35` | 8 |
| `$07` | * | `$17` | Z | `$26` | / | `$36` | < |
| `$08` | O | `$18` | 4 | `$27` | INVERSE | `$37` | > |
| `$0A` | P | `$1A` | 3 | `$28` | R | `$38` | F |
| `$0B` | U | `$1B` | 6 | `$2A` | E | `$39` | H |
| `$0C` | RETURN | `$1C` | ESC | `$2B` | Y | `$3A` | D |
| `$0D` | I | `$1D` | 5 | `$2C` | TAB | `$3C` | CAPS |
| `$0E` | - | `$1E` | 2 | `$2D` | T | `$3D` | G |
| `$0F` | = | `$1F` | 1 | `$2E` / `$2F` | W / Q | `$3E` / `$3F` | S / A |

Source: the OS ROM's code-to-ATASCII tables (unshifted, SHIFT, CONTROL, 64 bytes each; the unshifted one starts with `6C 6A 3B 80 80 6B 2B 2A ...` =
L J ; - - K + * ..., RETURN = `$9B`, DELETE BACK S = `$7E`; Advanced Programming Techniques ch. 11 puts the tables at `$FEFE`, in Altirra's ATOS/816 ROM the
unshifted one is at `$FF10`; `$80` = no character). Every code above was compared with that table, with the rescue port's game (`$4802`: B = `$15`, S = `$3E`,
A = `$3F`, HELP `$11`) and read back from `KBCODE` in Altirra for typed A, B, C (`$3F`, `$15`, `$12`; PROJECT.md "Step H2").
BREAK is not a key code: it is bit 7 of `IRQST` (0 = a BREAK interrupt is pending; IRQEN bit 7 enables it).

**Taking a key without the OS:** with the keyboard IRQ enabled (`IRQEN` bit 6) a key press latches `IRQST` bit 6 = 0 (`KBCODE` then holds the code); the interrupt
is acknowledged by writing `IRQEN` with the bit clear and then set again (`lda #0 / sta $D20E / lda #$C0 / sta $D20E` keeps keyboard + BREAK on). The IRQ is
raised once per press (there is no hardware auto-repeat); polling `IRQST` with the I flag set is enough (no handler runs).

A game should either poll `CH` once per frame (clearing it after use) or take
over the keyboard IRQ through `VKEYBD` (`$0208`). Reading individual keys with
`KBCODE` is possible but bypasses auto-repeat and the ATASCII conversion. For
line input, `CIO` with `GET` is easier than reimplementing the editor — see
[08 — OS & CIO](08-os-vectors-cio.md#cio--central-io).

## Input quick reference

| What | Shadow | Hardware | Active level |
|---|---|---|---|
| Stick 1–4 | `$0278–$027B` | `PORTA`/`PORTB` nibbles | 0 = pressed |
| Stick fire 1–4 | `$0284–$0287` | `TRIG0–3` `$D010–$D013` | 0 = pressed |
| Paddles 0–7 | `$0270–$0277` | `POT0–7` `$D200–$D207` | 0–228 value |
| Paddle fire 0–7 | `$027C–$0283` | `PORTA`/`PORTB` bits | 0 = pressed |
| Console keys | — | `CONSOL` `$D01F` | 0 = pressed |
| Last key | `CH` `$02FC` | `KBCODE` `$D209` | ATASCII |

Related: bus timing and DMA in [03](03-atari-hardware.md#dma-and-halt), player/
missile objects in [05](05-gtia-player-missile.md#playermissile-graphics),
sound and paddle timing in [06](06-pokey-audio.md#paddles).
