# OS Vectors, VBLANK & CIO

The Atari OS owns a block of page 2 for its **shadow registers** and **RAM
vectors**, runs a two-stage VBLANK handler, and provides **CIO** (Central
Input/Output) for device-independent I/O. Game code touches all three: it reads
the shadows instead of the hardware, hooks the VBI for per-frame work, and uses
CIO for disk, screen and printer access. The hardware side of the shadows is in
[07 — Input](07-input-pia.md) and [04 — ANTIC](04-antic-graphics.md); this file
covers the OS side.

Addresses below are hexadecimal with decimal in parentheses where useful. A RAM
vector is two bytes, **low byte first**; `$0200/01` means `$0200` (LSB) and
`$0201` (MSB).

## Page-2 shadows and variables

The OS keeps a RAM copy of most write-only hardware registers and refreshes the
hardware from them during VBLANK. Writing the shadow is safe at any time but
does not take effect until the next frame. The important locations for a game:

| Address | Decimal | Name | Hardware / meaning |
|---|---|---|---|
| `$0008` | 8 | `WARMST` | 0 = powerup in progress; `$FF` after the first RESET |
| `$0012–$0014` | 18–20 | `RTCLOK` | 24-bit frame counter, incremented every VBI (stage 1) |
| `$004D` | 77 | `ATTRACT` | Attract-mode flag, updated every VBI (stage 1) |
| `$022F` | 559 | `SDMCTL` | Shadow of `DMACTL` `$D400` |
| `$0230/31` | 560/561 | `SDLSTL/H` | Shadow of `DLISTL/H` `$D402/03` |
| `$026F` | 623 | `GPRIOR` | Shadow of `PRIOR` `$D01B` |
| `$0270–$0277` | 624–631 | `PADDL0–7` | Shadows of `POT0–7` `$D200–$D207` |
| `$0278–$027B` | 632–635 | `STICK0–3` | `PORTA`/`PORTB` nibbles (see [07](07-input-pia.md#joysticks-stick)) |
| `$027C–$0283` | 636–643 | `PTRIG0–7` | Paddle triggers from `PORTA`/`PORTB` |
| `$0284–$0287` | 644–647 | `STRIG0–3` | Shadows of `TRIG0–3` `$D010–$D013` |
| `$02C0–$02C3` | 704–707 | `PCOLR0–3` | Shadows of `COLPM0–3` `$D012–$D015` |
| `$02C4–$02C8` | 708–712 | `COLOR0–4` | Shadows of `COLPF0–3` `$D016–$D019` and `COLBK` `$D01A` |
| `$02F3` | 755 | `CHACT` | Shadow of `CHACTL` `$D401` |
| `$02F4` | 756 | `CHBAS` | Shadow of `CHBASE` `$D409` |
| `$02FC` | 764 | `CH` | ATASCII code of the last key (see [06](06-pokey-audio.md#keyboard)) |

`COLOR0–3` map to `COLPF0–3`; `COLOR4` maps to `COLBK` (the background). The
player/missile colours (`PCOLR0–3`) and the playfield colours are both copied in
stage 2, so a DLI that wants a per-line colour should write the hardware
register (`$D016` etc.) directly rather than the shadow.

Two page-zero locations matter for the VBI:

- **`RTCLOK` (`$0012–$0014`)** is the only clock that keeps running when the OS
  cuts VBLANK short for a time-critical section (`CRITIC` `$0042` non-zero).
  Count frames here, not in a `VVBLKD` routine, if you need an exact clock.
- **`ATTRACT` (`$004D`)** is likewise updated in stage 1. It is the OS's
  screensaver timer; write it to zero to postpone attract mode, or leave it
  alone and let the OS blank the screen after about nine minutes of no input.

There is **no RAM shadow** for the console keys (`CONSOL` `$D01F`), for the
paddle scan registers (`POTGO`/`ALLPOT`), or for `HSCROL`/`VSCROL`. Poll or
write those directly. The console keys are covered in
[07](07-input-pia.md#console-keys).

## Interrupt vectors

All of these live in page 2 and are ordinary RAM vectors; the OS jumps through
them, so a user routine must preserve the OS return path (see below).

| Vector | Address | Decimal | Type | Default / purpose |
|---|---|---|---|---|
| `VDSLST` | `$0200/01` | 512/513 | NMI | DLI; initialised to an `RTI` |
| `VPRCED` | `$0202/03` | 514/515 | IRQ | Serial-bus PROCEED line (PIA) |
| `VINTER` | `$0204/05` | 516/517 | IRQ | Serial-bus INTERRUPT line (PIA) |
| `VBREAK` | `$0206/07` | 518/519 | IRQ | 6502 `BRK` instruction (not the BREAK key) |
| `VKEYBD` | `$0208/09` | 520/521 | IRQ | POKEY "other key pressed" |
| `VSERIN` | `$020A/0B` | 522/523 | IRQ | Serial input data ready |
| `VSEROR` | `$020C/0D` | 524/525 | IRQ | Serial output data needed |
| `VSEROC` | `$020E/0F` | 526/527 | IRQ | Serial output complete |
| `VTIMR1` | `$0210/11` | 528/529 | IRQ | POKEY timer 1 |
| `VTIMR2` | `$0212/13` | 530/531 | IRQ | POKEY timer 2 |
| `VTIMR4` | `$0214/15` | 532/533 | IRQ | POKEY timer 4 ("B" ROMs only) |
| `VIMIRQ` | `$0216/17` | 534/535 | IRQ | General IRQ dispatcher |
| `CDTMV1` | `$0218/19` | 536/537 | timer | System timer 1 value |
| `CDTMV2` | `$021A/1B` | 538/539 | timer | System timer 2 value |
| `CDTMV3` | `$021C/1D` | 540/541 | timer | System timer 3 value |
| `CDTMV4` | `$021E/1F` | 542/543 | timer | System timer 4 value |
| `CDTMV5` | `$0220/21` | 544/545 | timer | System timer 5 value |
| `VVBLKI` | `$0222/23` | 546/547 | NMI | Immediate VBI |
| `VVBLKD` | `$0224/25` | 548/549 | NMI | Deferred VBI |
| `CDTMA1` | `$0226/27` | 550/551 | timer | Timer-1 `JSR` target |
| `CDTMA2` | `$0228/29` | 552/553 | timer | Timer-2 `JSR` target |
| `CDTMF3` | `$022A` | 554 | flag | Timer 3 expired |
| `SRTIMR` | `$022B` | 555 | — | Keyboard repeat delay counter |
| `CDTMF4` | `$022C` | 556 | flag | Timer 4 expired |
| `INTEMP` | `$022D` | 557 | — | `SETVBV` scratch |
| `CDTMF5` | `$022E` | 558 | flag | Timer 5 expired |

Two clarifications that trip up transcription:

- There is **no `VTIMR3` vector at `$0216`**. POKEY's timer 3 has no separate
  IRQ vector; IRQEN bit 2 is timer 4, and `$0216/17` is `VIMIRQ`, the general
  dispatcher. Only timers 1, 2 and 4 are vectored.
- `VBREAK` is the `BRK` **instruction** vector, not the BREAK **key**. On "B"
  ROMs the BREAK key has its own vector at `$0236/37` (566/567), initialised to
  `$E754`.

The OS "B" ROMs move several defaults; the addresses above are the RAM vectors,
so user code does not need to know the ROM revision. `VKEYBD` is initialised to
the OS keyboard IRQ at `$FFBE`, and `VVBLKI`/`VVBLKD` to the OS stage-1/stage-2
code.

## VBLANK processing

VBLANK is split into two stages. Both are entered from the NMI dispatcher at
`$FFFA` after it has tested `NMIST` (`$D40F`) for a DLI; a VBI is an NMI, so
`NMIEN` (`$D40E`) bit 6 (`$40`) must be set. The OS leaves VBI enabled and DLI
disabled at powerup.

### Stage 1 — every VBI

1. Increment `RTCLOK` (`$0012–$0014`).
2. Process the attract-mode variables (`ATTRACT` `$004D`).
3. Decrement system timer 1 (`CDTMV1` `$0218/19`); if it reaches zero, `JSR`
   through `CDTMA1` (`$0226/27`).

Stage 1 runs even when a time-critical section has been interrupted. That is why
`RTCLOK`, attract mode and timer 1 are the only updates you can rely on every
frame.

### Stage 2 — only when not in a critical section

1. Copy the shadows to hardware:

   | Shadow | Hardware | Purpose |
   |---|---|---|
   | `SDLSTL/H` `$0230/31` | `DLISTL/H` `$D402/03` | display list |
   | `SDMCTL` `$022F` | `DMACTL` `$D400` | DMA / playfield |
   | `CHBAS` `$02F4` | `CHBASE` `$D409` | character set |
   | `CHACT` `$02F3` | `CHACTL` `$D401` | character control |
   | `GPRIOR` `$026F` | `PRIOR` `$D01B` | priority |
   | `COLOR0–3` `$02C4–$02C7` | `COLPF0–3` `$D016–$D019` | playfield colours |
   | `COLOR4` `$02C8` | `COLBK` `$D01A` | background |
   | `PCOLR0–3` `$02C0–$02C3` | `COLPM0–3` `$D012–$D015` | player/missile colours |
   | `LPENH/V` `$0234/35` | `PENH/V` `$D40C/0D` | light pen |
   | `STICK0–3` / `PTRIG` | `PORTA` / `PORTB` | controller reads |
   | `PADDL0–7` `$0270–$0277` | `POT0–7` `$D200–$D207` | paddles |
   | `STRIG0–3` `$0284–$0287` | `TRIG0–3` `$D010–$D013` | joystick triggers |
   | — | `CONSOL` `$D01F` | write to silence console speaker |

2. Decrement system timers 2–5 (`CDTMV2` `$021A`, `CDTMV3` `$021C`, `CDTMV4`
   `$021E`, `CDTMV5` `$0220`) and set the corresponding flags; `JSR` through
   `CDTMA2` (`$0228/29`) when timer 2 reaches zero.
3. Read a character from POKEY's `KBCODE` (`$D209`) into `CH` (`$02FC`) when
   auto-repeat is active.
4. Decrement the keyboard debounce counter if no key is pressed.
5. Run the auto-repeat logic.
6. Exit through `XITVBV` (`$E462`).

If `CRITIC` (`$0042`) is non-zero the OS skips stage 2 and exits through
`SYSVBV` (`$E45F`) instead. Timers 2–5 and the shadow copies then miss a frame,
so do not use them for precise timing.

The practical consequence: **write the shadow for a persistent change, write the
hardware for a raster-timed change**. A VBI that runs in the deferred slot may
already be too late to change the current frame's display.

## Writing a VBI

There are two hooks, both entered by a **jump** from the OS NMI handler (not a
`JSR`), so a user routine must return through the OS:

| Hook | Address | Entry | Return |
|---|---|---|---|
| Immediate | `VVBLKI` `$0222/23` | start of VBLANK, before stage 2 | `JMP SYSVBV` (`$E45F`) |
| Deferred | `VVBLKD` `$0224/25` | after stage 2 | `JMP XITVBV` (`$E462`) |

An immediate VBI has roughly **3,800 machine cycles** before the display starts;
a deferred VBI has roughly **20,000 cycles** but runs after the OS has done its
work and may overlap the visible display. Use immediate for short register
updates, deferred for calculations and game logic. Do not run long graphics
updates in a deferred VBI on PAL without checking where the beam is.

Install with the raw vector for a quick test:

```asm
; deferred VBI: increment a frame counter, do per-frame work
    lda #<vbi
    sta $0224
    lda #>vbi
    sta $0225
    lda #$40            ; VBI enable; add $80 for DLI
    sta $D40E

vbi
    inc frame_lo
    bne no_carry
    inc frame_hi
no_carry
    ; ... read shadows, update game state ...
    jmp $E462           ; XITVBV: OS restore + RTI
```

To change a vector while VBLANK is running, call `SETVBV` (`$E45C`) instead of
poking the two bytes separately. It updates both bytes atomically with VBI
enabled. The convention is `A` = 6 for the immediate vector, 7 for the deferred,
`X` = high byte, `Y` = low byte:

```asm
; SETVBV: install vbi as the deferred VBI
    lda #<vbi
    tay
    lda #>vbi
    tax
    lda #7              ; 6 = VVBLKI, 7 = VVBLKD
    jsr $E45C
```

If you install your own immediate VBI and want to skip the OS stage-2 work
entirely, terminate it with `JMP XITVBV` (`$E462`) instead of `JMP SYSVBV`
(`$E45F`). That bypasses the shadow copies, keyboard handling and timers 2–5 —
useful for a demo that owns the whole machine, fatal for a game that still needs
the keyboard.

### DLI in one paragraph

A DLI is the other NMI source: a display-list line with bit 7 set fires it, and
the OS dispatcher jumps through `VDSLST` (`$0200/01`). Enable with `NMIEN` bit 7
(`$80`), end the handler with `RTI`, and preserve `A`/`X`/`Y`. There is only one
vector, so a multi-DLI display must chain stubs or dispatch on `VCOUNT`. Full
detail, timing and a colour-split example are in
[04 — ANTIC](04-antic-graphics.md#dli-display-list-interrupt).

## CIO — Central I/O

CIO is the OS's device-independent I/O layer. You fill in a 16-byte **IOCB**
(I/O Control Block), load `X` with the block's offset from `$0340`, and call
`CIOV` (`$E456`). The handler named in the block does the work. Eight IOCBs live
at `$0340–$03BF` (832–959):

| IOCB | Address | Typical use |
|---|---|---|
| 0 | `$0340–$034F` | `E:` screen editor (the text window) |
| 1 | `$0350–$035F` | free |
| 2 | `$0360–$036F` | free |
| 3 | `$0370–$037F` | free |
| 4 | `$0380–$038F` | free |
| 5 | `$0390–$039F` | free |
| 6 | `$03A0–$03AF` | `S:` graphics screen (`GRAPHICS` opens it) |
| 7 | `$03B0–$03BF` | `P:` printer (`LPRINT` uses it) |

`X` is the **byte offset**, not the channel number: channel 0 → `X=0`, channel 1
→ `X=$10`, channel 2 → `X=$20`, and so on.

### IOCB fields

| Offset | Name | Bytes | Meaning |
|---|---|---|---|
| +0 | `ICHID` | 1 | Handler index; `$FF` = not open (set by OS) |
| +1 | `ICDNO` | 1 | Device number (1 for `D1:`, 2 for `D2:`) |
| +2 | `ICCOM` | 1 | **Command** (see below), set by user |
| +3 | `ICSTA` | 1 | Last status, set by OS |
| +4/+5 | `ICBAL/H` | 2 | Buffer address, or filename/device name for OPEN |
| +6/+7 | `ICPTL/H` | 2 | Handler's put-byte routine minus one (set by OS) |
| +8/+9 | `ICBLL/H` | 2 | Buffer length; decremented as bytes move |
| +10 | `ICAX1` | 1 | Auxiliary 1: OPEN mode / device parameter |
| +11 | `ICAX2` | 1 | Auxiliary 2: device parameter |
| +12/+13 | `ICAX3/4` | 2 | Auxiliary 3–4 (disk sector for NOTE/POINT) |
| +14 | `ICAX5` | 1 | Auxiliary 5 (byte within sector for NOTE/POINT) |
| +15 | `ICAX6` | 1 | Auxiliary 6, spare |

### CIO commands (`ICCOM`)

| Decimal | Hex | Command | BASIC equivalent |
|---|---|---|---|
| 3 | `$03` | OPEN | `OPEN #n,...` |
| 5 | `$05` | GET text record (line) | `INPUT #n,A` |
| 7 | `$07` | GET binary record / character | `GET #n,A` |
| 9 | `$09` | PUT text record (line) | `PRINT #n,A` |
| 11 | `$0B` | PUT binary record / character | `PUT #n,A` |
| 12 | `$0C` | CLOSE | `CLOSE #n` |
| 13 | `$0D` | STATUS | `STATUS #n,A` |

Values above 13 are XIO commands (`$20` rename, `$21` erase, `$23` protect,
`$24` unprotect, `$25` point, `$26` note, `$FE` format, plus display-handler
`$11` draw and `$12` fill). The command goes in **`ICCOM`**; it does **not** go
in the accumulator. The common `LDA #cmd / STA ICCOM,X` sequence is what puts
it there — `A`, `X` and `Y` are otherwise available to the handler.

For OPEN, `ICAX1` selects the access mode: 4 = read, 8 = write, 12 = read/write
(update), 9 = write-append. For `E:`, 12 is keyboard input + screen output and
13 is the "forced read" screen-input mode. For `S:`, `ICAX1` selects the
screen-clear/text-window options (8, 12, 24, 28, 40, 44, 56, 60) and `ICAX2`
selects the graphics mode. See the source map for the full table.

### Opening and writing a channel

```asm
ICCOM  = 2
ICBAL  = 4
ICBLL  = 8
ICAX1  = 10
ICAX2  = 11

; OPEN E: for keyboard input + screen output on channel 0
open_e
    ldx #0
    lda #$03            ; OPEN
    sta $0340+ICCOM
    lda #<edev          ; "E:"
    sta $0340+ICBAL
    lda #>edev
    sta $0340+ICBAL+1
    lda #0
    sta $0340+ICBLL
    sta $0340+ICBLL+1
    lda #12             ; read + write
    sta $0340+ICAX1
    lda #0
    sta $0340+ICAX2
    jsr $E456           ; CIOV
    rts

edev
    .byte "E:"

; PUT a line on channel 0
put_line
    ldx #0
    lda #$09            ; PUT RECORD
    sta $0340+ICCOM
    lda #<msg
    sta $0340+ICBAL
    lda #>msg
    sta $0340+ICBAL+1
    lda #msg_len
    sta $0340+ICBLL
    lda #0
    sta $0340+ICBLL+1
    jsr $E456
    rts

msg
    .byte "HELLO",$9B
msg_len = *-msg
```

`CIOV` returns the status in `ICSTA` and `Y`; test `ICSTA` (or the sign of `Y`)
before assuming success. `ICBLL/H` is updated to the number of bytes actually
transferred, so it is also the way to find a short read. A `CLOSE` (`$0C`) is
polite but not mandatory for the screen; it is mandatory before reusing a
channel for a different device.

### HATABS — the handler table

`HATABS` is at `$031A–$033F` (794–831): **38 bytes**, up to **12 entries of
three bytes** (ATASCII device letter, handler address LSB, MSB), with the last
two bytes zero. On powerup it is copied from ROM with the resident handlers:

| Address | Device | Handler |
|---|---|---|
| `$031A` | `P:` printer | `$E430` |
| `$031D` | `C:` cassette | `$E440` |
| `$0320` | `E:` editor | `$E400` |
| `$0323` | `S:` screen | `$E410` |
| `$0326` | `K:` keyboard | `$E420` |

DOS adds a `D:` entry (pointing at `$07CB`) at `$0329` when it boots. CIO
searches HATABS from the **bottom up**, so a later entry takes precedence; the
disk file management system searches from the top for `D:`. Pressing RESET
clears every entry except the resident ones, which is why a booted DOS handler
disappears after a warm start.

To add a handler: load it above `MEMLO` (`$02E7/8`), raise `MEMLO` by its size,
store the letter and address in the next free HATABS slot, and patch the
reset-persistence vectors (`DOSVEC` `$000A/B`, `DOSINI` `$000C/D`) if it must
survive RESET.

## Boot and reset

The 6502 vectors at the top of memory are the hardware entry points:

| Vector | Address | Target | Meaning |
|---|---|---|---|
| NMI | `$FFFA/FFFB` | `$E7B4` | DLI/VBI/RESET NMI dispatcher |
| RESET | `$FFFC/FFFD` | `$E477` | `COLDSV`, cold start |
| IRQ/BRK | `$FFFE/FFFF` | `$E6F3` | IRQ/BRK dispatcher |

`COLDSV` (`$E477`) is the **cold-start** entry: it initialises the OS and user
RAM and wipes any program in memory. The **warm-start** entry is `WARMSV`
(`$E474`), reached when the RESET key produces an NMI; it re-initialises the OS
RAM region but preserves programs and DOS handlers. The two are easily swapped
in secondary sources — `$E477` is cold, `$E474` is warm.

Two page-zero flags decide what RESET does:

- **`WARMST` (`$0008`)** is 0 during powerup and `$FF` after the first RESET.
  The NMI status register checks it to choose cold or warm start.
- **`COLDST` (`$0244`)** is the cold-start flag: 0 is normal; a non-zero value
  means a powerup is in progress and makes RESET reboot the machine.

On a cold start the OS initialises the hardware, clears RAM, then checks for a
cartridge. A cartridge's init code runs **before** the disk boot and can take
over the machine; with no cartridge the OS attempts a cassette boot and then a
disk boot. `BOOT?` (`$0009`) records the result: 0 = neither, 1 = disk,
2 = cassette. A successfully booted DOS sets `DOSVEC` (`$000A/B`) and jumps to
it.

Binary load files use two more vectors in page 2: `INITAD` (`$02E2/03`) is
called as each segment loads, and `RUNAD` (`$02E0/01`) is called once loading
finishes. An `AUTORUN.SYS` file relies on this; if it does not end in `RTS`, set
`COLDST` to zero and `BOOT?` to one so RESET does not reboot.

## OS quick reference

| Task | Call / vector | Notes |
|---|---|---|
| Character output | `CIOV` `$E456`, `ICCOM=$0B` | one byte via `ICBAL` |
| Line output | `CIOV` `$E456`, `ICCOM=$09` | `ICBLL` = length |
| Disk access | `CIOV` `$E456`, `ICCOM=$03/$07/$0B/$0C` | open, get, put, close |
| Serial bus | `SIOV` `$E459` | DCB-based; see [06](06-pokey-audio.md#sio-and-irq) |
| Install VBI | `SETVBV` `$E45C` | `A`=6/7, `X`=MSB, `Y`=LSB |
| Continue immediate VBI | `SYSVBV` `$E45F` | run OS stage 2 |
| Exit VBI / skip stage 2 | `XITVBV` `$E462` | OS restore + `RTI` |
| Cold start | `COLDSV` `$E477` | wipes memory |
| Warm start | `WARMSV` `$E474` | keeps memory |

Related: interrupts and display lists in
[04](04-antic-graphics.md#dli-display-list-interrupt), VBI hook details in
[04](04-antic-graphics.md#vbi-vertical-blank-interrupt), input shadows in
[07](07-input-pia.md), keyboard scan in [06](06-pokey-audio.md#keyboard), and
the memory map / `PORTB` banking in
[03](03-atari-hardware.md#hardware-register-blocks).
