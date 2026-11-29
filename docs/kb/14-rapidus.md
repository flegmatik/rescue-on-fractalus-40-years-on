# Rapidus — 65C816 Accelerator & drac030's 65C816 OS

**Rapidus** is an internal 65C816 turbo card for the XL/XE (designer Michał
Pasiecznik / pasiu; firmware and OS by Konrad Kokoszkiewicz / drac030; sold by
Lotharek). It plugs into the 6502 socket and keeps the original 6502 on board.
It needs an XL/XE OS: it is a PBI device and does not boot under the 400/800 OS.

Source: [`../rapidus-knowledge.md`](../rapidus-knowledge.md), compiled 2026-11-23
from the official documents and AtariAge posts listed at its end (no PDF in
`docs/`). Each fact is tagged:

| Tag | Meaning |
|---|---|
| **[DOC]** | official document (Lotharek manual, drac030's OS reference, the known-issues PDF, the SDX manual) |
| **[FORUM]** | stated on AtariAge by the designer, the firmware author or the Altirra author |
| **[SPEC]** | inference; verify before relying on it |

> **No public register map.** Apart from the standard PBI select `$D1FF`, the
> Rapidus control registers (mode bits, U1MB-compatibility bits) are **not
> documented**. Do not invent addresses; use the OS APIs below
> ([§ 65C816 OS](#drac030s-65c816-os)). [DOC][FORUM]

The 65C816 OS described below is drac030's and also runs on Antonia boards
([11](11-antonia2.md)). Its native-mode rules apply on either board.

## Hardware

| Item | Value | Src |
|---|---|---|
| CPU | WDC 65C816 | [DOC] |
| Clock | 20 MHz (manual v1.2, 2016); first announced as 16 MHz; tools measure ~21 MHz | [DOC][FORUM] |
| Logic | Xilinx Spartan-6 FPGA + XC95xxXL CPLD | [DOC] |
| Fast RAM (SRAM, 0 wait states) | 512 KB (manual v1.2; the announcement said 512 KB or 1 MB); full speed in `$000000–$0FFFFF` | [DOC][FORUM] |
| SDRAM ("storage RAM") | up to 30.5 MB; clock 128 MHz (announcement) / 160 MHz (manual v1.2) | [DOC] |
| Flash | 512 KB: 256 KB FPGA cores + 256 KB OS and PBI ("New Device") handler | [DOC] |
| EEPROM | 256 bytes, the configuration | [DOC][FORUM] |
| Expansion | high-speed bus connector for external I/O, with DMA | [DOC] |
| Bus identity | **PBI device ID #0**, hard-wired in the CPLD/FPGA | [DOC][FORUM] |

The sources disagree on clock, SRAM size and SDRAM clock: size memory at run
time ([`@:SYSDEF`](#capability-detection--sysdef), kmem) and never hard-code it.

## Boot and CPU modes

Boot order [FORUM]:

1. Power-on: the stock OS ROM and MMU run on the **6502**.
2. The 6502 loads the FPGA core over the three-wire cable (GND / EXTSEL / MPD).
   The core decompressor uses pages `$8000`, `$8100`, `$8200` (possibly more).
3. The 65C816 starts; the Rapidus OS ROM becomes usable.
4. The BIOS sizes memory: High RAM, banked SDRAM, the Fast RAM part, PORTB
   extended RAM, VBXE presence and location.
5. The BIOS looks for a U1MB PBI BIOS at PBI IDs 2, 4, 6 and, if found, sets
   (undocumented) U1MB-compatibility bits.

With the cable disconnected the FPGA is not programmed, and Fast RAM, SDRAM and
Fast ROM are unavailable. Only **GND** may be disconnected safely: pulling the
whole cable causes ROM collisions at pages `$D8–$DF` after RESET in 6502 mode. [DOC]

| Mode | CPU | Rapidus ROM / RAM | Notes [FORUM] |
|---|---|---|---|
| Classic (6502) | the original 6502; the 65C816 is stopped (`STP`) with its buses tristated | not visible | use for illegal 6502 opcodes and code relying on `$FFFF → $0000` wrap with linear memory on (Rapidus can optionally patch the segment wrap in hardware) |
| Sweet16 | menu preset, undocumented | — | [SPEC] likely 65C816 at stock speed |
| Rapidus (turbo) | 65C816 at full clock | visible | — |

Classic mode is the real 6502, **not** 65C816 emulation mode.

### Configuration menu [FORUM]

- Open it with **RESET + Inverse** (the Atari-logo key). Settings are stored in the
  EEPROM and validated on exit (an invalid set reverts to Classic).
- Exit with the 6502 in charge: the cartridge CRC is recomputed and stored at
  `$03EB`, the 65C816's IRQ lines are cut, the 6502 is sequenced through
  HALT / RDY / RESET.
- Exit with the 65C816 in charge: the PBI #0 code returns normally or jumps to
  the coldstart vector `$E477`.
- "U1MB Expansion" must be **off** without an Ultimate 1MB.
- The OS ROM is flashable and can be switched off. The accelerated OS ROM runs at
  ~10 MHz; the OS shadowed in RAM runs at full speed (helps BASIC floating point).

### RAM #0–#3 speed modes [FORUM]

The first 64 KB of Fast RAM is a cache in front of the motherboard RAM, set per
16 KB block (#0 = `$0000–$3FFF` … #3 = `$C000–$FFFF`; [SPEC] numbering-to-range
mapping inferred):

| Menu label | Cache | Writes go to | Reads come from |
|---|---|---|---|
| No Speed-up | none | Atari RAM + Fast RAM | Atari RAM (1.79 MHz) |
| Fast Reads | write-through | Atari RAM + Fast RAM (1.79 MHz bus) | Fast RAM |
| Fast rd/wr | cache only | Fast RAM only | Fast RAM |

ANTIC and GTIA always read motherboard RAM, so display lists, screen memory,
character sets and P/M data ([04](04-antic-graphics.md),
[05](05-gtia-player-missile.md)) must sit in a **No Speed-up** or **Fast Reads**
block, never **Fast rd/wr**, or the screen stops updating. [SPEC: follows from
the documented model]

## Memory model and speed [FORUM]

- Shadowed model: ANTIC fetches motherboard RAM; CPU writes there go through
  (write-through), so ANTIC DMA steals no CPU cycles, but writes to that 64 KB
  are bound by the 1.79 MHz bus.
- **Not accelerated:** the hardware registers `$D000–$D4FF`
  ([03](03-atari-hardware.md)), cartridge ROM, VBXE MEMAC windows
  ([10](10-vbxe.md)), PORTB-banked RAM: all 1.79 MHz.
- Linear Fast RAM `$010000–$0FFFFF` runs at full speed; SDRAM above it is slower
  ([SPEC] exact speed).
- Cartridge-resident or VBI-bound code gains little.
- Posted writes to hardware registers are unconfirmed (the FPGA source is not public).

| Range | What | Speed | Src |
|---|---|---|---|
| `$000000–$00FFFF` | Atari 64 KB, shadowed per RAM #0–#3 | per setting | [FORUM] |
| `$00D000–$00D7FF` | hardware I/O, incl. the PBI area `$D100–$D1FF` | 1.79 MHz | [DOC] |
| `$00D800–$00DFFF` | PBI ROM window (the Rapidus PBI #0 ROM when selected) | — | [DOC] |
| `$010000–$0FFFFF` | linear Fast RAM (size per board) | full | [FORUM] |
| above Fast RAM | SDRAM (High RAM / RAM disk) | slower | [FORUM][SPEC] |

The SDX driver RAPIDRD uses "the extra 16 MiB" of SDRAM, separate from the
16 MiB linear 65C816 space; the physical layout is undocumented. [DOC]

Coding rules (derived):

1. Hot code and data in linear Fast RAM (banks `$01–$0F`) or in a Fast rd/wr
   block ANTIC does not use.
2. Batch hardware register writes; avoid register reads in tight loops.
3. Build graphics in fast RAM, then copy to the screen (`MVN` / `MVP`, see
   [01](01-6502-isa.md)); the copy is bound by the slow writes.
4. Copy cartridge code to RAM before running it when speed matters.
5. Never time with loops: sync to `VCOUNT` / `WSYNC` / `RTCLOK`.

## Registers

| Address | Function | Src |
|---|---|---|
| `$D1FF` | standard XL PBI device select: write `$01` = PBI #0 (the Rapidus ROM) into `$D800–$DFFF`, `$00` = deselect. **BASIC hangs while it is nonzero** (the math pack at `$D800` is gone). | [DOC] (`mrom12` `update.txt`) |

The control registers exist (readable, mode and U1MB bits) but addresses and
bits are unpublished. [FORUM] [SPEC] They are probably in the PBI I/O page
`$D100–$D1FE` while PBI #0 is selected; the open-source Altirra Rapidus device
code or a disassembly of the BIOS / menu ROM (`mrom12.arc`) could show them.

The XL OS PBI shadows `$0248` SHPDVS (shadow of `$D1FF`) and `$0249` PDVMSK
(device mask) are general XL OS knowledge, **not verified** against `docs/`
(*Mapping the Atari* here is the 400/800 edition and lists `$D100–$D1FF` as unused).

## drac030's 65C816 OS

The board ships with drac030's 65C816 XL OS. XL OS rev. B has no valid
native-mode interrupt vectors, so enabling IRQs in native mode under the stock OS
crashes: use this OS for native-mode code. [DOC]

### Interrupt conventions [DOC]

All interrupts run in bank 0, on the user stack, with the real zero page; the OS
resets and restores DBR and D, and never switches emulation / native mode.

| Interrupt | Native entry state | Saved by the OS | End with |
|---|---|---|---|
| DLI | PBR = DBR = 0, A 8-bit, X / Y width unknown | nothing | `RTI` |
| VBI / IRQ | D = DBR = PBR = 0 | all registers except the **high byte of A** (push the full 16-bit A if you use 16-bit A or `XBA`) | VBI: `XITVBV` `$E462` ([08](08-os-vectors-cio.md)) |

Stack top on entry: VBI = Y, X, A, P, 16-bit return; IRQ = P, 16-bit return.

```asm
; native-safe DLI using A, X, Y and zero page
dli     pha                 ; A is 8-bit on entry
        rep #$10            ; X / Y 16-bit: save their full width
        phx
        phy
        sep #$10            ; X / Y 8-bit for the body
        phd
        pea $0000
        pld                 ; D = 0
        ; ... body ...
        pld
        rep #$10
        ply
        plx
        pla
        rti                 ; restores P, so the M / X widths too
```

A native-only variant (`rep #$20 / pha / phd / lda #$0000 / tcd … pld / pla / rti`)
is ~5 cycles faster.

Interrupt overhead, entry / exit cycles:

| | XL OS | 816 OS, emulation | 816 OS, native |
|---|---|---|---|
| DLI | 18 / 0 | 18 / 0 | 48 / 12 |
| VBI | 38 / 0 | 32 / 0 | 98 / 30 |
| IRQ | 14 / 0 | 12 / 0 | 63 / 30 |

### New vectors and variables (bank 0) [DOC]

| Address | Size | Name | Use |
|---|---|---|---|
| `$0018` | long | `VTEMP` | points to the caller's COP operand byte |
| `$024D` | byte | `LOSEGM` | high byte of the 24-bit address of the first RAM segment above 64 KB |
| `$024E` | byte | `HISEGM` | number of extra 64 KB segments (0 = none, `$FF` = 16 MB) |
| `$024F` | word | `VABTE` | ABORT, emulation (→ `RTI`) |
| `$0251` | word | `VCOPE` | COP, emulation (→ `RTI`, unused) |
| `$0253` | long | `VABTN` | ABORT, native (→ `RTI`) |
| `$0256` | long | `VCOPN` | COP, native → the ROM dispatcher |
| `$0259` | long | `VNMIN` | master NMI, native (VBI + DLI) |
| `$025C` | long | `VIRQN` | master IRQ, native |
| `$025F` | long | `VBRKN` | master BRK, native (→ `RTI`) |
| `$0262` | long | `VCOP0` | secondary: `COP #$00` (`JSL`ed, return with `RTL`) |
| `$0265` | long | `VCOPU` | secondary: `COP #$01–#$7F` |
| `$0268` | long | `VCOPC` | secondary: `COP #$80–#$FF` (WDC reserved) |
| `$029F` | byte | `XMS` | additional 16 KB banks at `$4000–$7FFF` (PORTB) |
| `$03ED` | byte | `NEWINI` | warm-reset entry for a PBI-loaded handler |
| varies | struct | `MEMTAB` | High-RAM allocation table (format varies; don't touch) |

One table of the OS page gives `VCOPU` as `$0262`; `$0265` fits the layout.
Secondary COP vectors are entered native with D = PBR = DBR = 0 and 16-bit
registers. A hook on `VCOPN` must chain to the original (`JMP`) or `RTI`.

### `COP #$00`: OS calls from native mode / any bank [DOC]

`JSR $E456` from bank 1 would reach `$01E456`. `COP #$00` calls a bank-0 address
taken from the stack and returns the OS results in the registers, with M / X
restored to their widths before the call. It is the only safe way to call the
OS or DOS in native mode; plain `JSR` into the OS only in emulation mode.

```asm
; CIO CLOSE from native mode, code in any bank
        sep #$30            ; A, X, Y 8-bit
        ldx #$10            ; IOCB #1
        lda #$0C            ; CLOSE
        sta ICCOM,x         ; ICCOM = $0342 in bank 0: DBR = 0 or a long store
        pea $E456           ; CIOV
        cop #$00
        pla                 ; drop the argument
        pla
        ; Y = status
```

### `COP #$01`: kmem, the High-RAM allocator [DOC]

- Native mode only, memory above `$FFFF` only (emulation mode returns an error).
- 16-bit arguments on the stack, the function code pushed last ([SPEC] order:
  check the OS docs' example); the caller pops them after the return.
- Return: `Y` = status (negative = error); if positive, `A` = the page number
  (the top 16 bits of the 24-bit address).
- 64 allocation slots, up to 255 bytes lost per allocation: allocate large blocks once.

| Code | Function |
|---|---|
| `$0000` | `kpsize()` → the page size (256) |
| `$0001` | `kmalloc(size_in_pages, mode)`; size `$FFFF` returns the free page count |
| `$0002` | `kfree(page)` |
| other | error −110 |

`kmalloc` mode bits (others must be 0):

| Bit | Name | Meaning |
|---|---|---|
| 0 | `KM_RES` | resident, freed at warm reset |
| 1 | `KM_RPR` | RESET-proof (needs `KM_RES`), freed only at cold boot |
| 2 | `KM_A64` | 64 KB-aligned |
| 3 | `KM_EXE` | code: a block < 64 KB does not cross a bank, larger ones are 64 KB-aligned |
| 7 | `KM_CLR` | zero-filled |

### Extended SIO (OS BB 02.08+) [DOC]

24-bit buffers and 32-bit sectors with a 16-byte DCB:

| Address | Name | Use |
|---|---|---|
| `$030C` / `$030D` | `DAUX3` / `DAUX4` | high word of the 32-bit sector number |
| `$030E` | `DBFX1` | bank byte of the buffer |
| `$030F` | `DBFX2` | 0 (reserved) |

24-bit addressing is enabled by a virtual device code in `DDEVIC` (the real code
+ `$80`): `$B1` disk, `$C0` printer, `$D0` RS-232; SIO translates back before
sending. SIO does not check that the memory exists: verify it with kmem or
`@:SYSDEF`.

### CIO extensions and devices [DOC]

- Unit 0 names (`D0:`) are valid (BB 02.03).
- Free-IOCB search (BB 02.05): `LDX #$FF`, then `JSR JCIOMAIN` → `Y` = 1 ok,
  `X` = channel × 16. The address of `JCIOMAIN` is not given; do **not** assume
  it is `CIOV` `$E456`.
- `K:`: XIO 16 with aux2 = 0 / 1 / 255 = keyclick off / on / query (`ICAX3`);
  XIO 19 = one click. Opened with `ICAX2` bit 0 set (scan mode), `GET` returns
  `Y` = 1, `A` = the key, or `Y` = −78 (`$B2`) with none.
- `N:` / `N1:` = /dev/null (EOF on read), `N2:` = /dev/zero, `N3:` = /dev/random;
  writes are discarded. (Not the FujiNet `N:` device of [13](13-fujinet.md).)

## Capability detection — `@:SYSDEF` [DOC]

Open `@:SYSDEF` for reading; XIO 37 (set position) is mandatory. If it is
missing (error 138, 170, …), treat bytes 10–127 as 0.

| Byte | Meaning |
|---|---|
| 0–2 | revision date D, M, YY (BCD) |
| 4–9 | version |
| 10 | CPU: 0 = 6502, 1 = 65C02, 2 = 65C816 |
| 12 | additional 64 KB banks |
| 13 | bit 0: native interrupt services. **Byte 10 = 2 and bit 0 = 0 → native mode with IRQs on is unsafe** |
| 14 | bit 0: kmem available |
| 15 | bit 0: 16-byte DCB; bit 1: SIO High-RAM read / write |
| 16 | bit 0: US Doubler; bit 1: XF551 / Indus GT |
| 17 | bit 0: CIO channel lookup |
| 18 | highest IOCB × 16 |
| 19–30 | XIO bitmaps for `E:`, `S:`, `K:`, `P:`, `N:`, `@:` (bit 0 = XIO 16 … bit 15 = XIO 31) |

Start-up check for a Rapidus-aware program:

1. Detect the 65C816 (a `XBA` / `REP` test, or byte 10).
2. Require byte 13 bit 0 before enabling native-mode interrupts.
3. Require byte 14 bit 0, then take High RAM from `kmalloc`; never assume addresses.

## SpartaDOS X [DOC]

| Driver | Function |
|---|---|
| `DEVICE RAPIDUS.SYS` (SDX 4.47+, SDXTK `TURBOBRD`) | MMU driver: `$8000–$BFFF` slow while a cartridge ROM (SDX, BASIC) is on, fast when none is (programs run via `X.COM`); installs the extended 65C816 IRQ / NMI vectors under the ROM after each program; kernel patch for file I/O straight to High RAM (`$010000+`); man page in `65816.ARC` |
| `DEVICE RAPIDRD [d]` | 16 MiB RAM disk in the extra SDRAM; leaves the 16 MiB linear space alone |
| `RAPIDISK` (in the U1MB firmware) | ~2× HDD throughput by running from linear fast RAM [FORUM] |

## Known issues [DOC unless noted]

| Issue | Workaround |
|---|---|
| FPGA core 6S9054E: SDRAM cache bit flips | SDRAM cache off in the menu |
| 054E: double NMIs (`RTCLOK` jumps by > 1) with RAM #0 = Fast rd/wr | no Fast rd/wr on RAM #0; don't rely on `RTCLOK` stepping by exactly 1 |
| 054E: VBXE MEMAC A and B windows must not overlap (MMU bug; `S_VBXE.SYS` crashes) | RAM #1 = No Speed-up |
| 16 KB cartridge present → the core boot hangs (the booter assumed RAM at `$8000–$9FFF`) | update the booter `FLND6502` |
| UFlash crashes | RAM #3 = No Speed-up [FORUM] |
| U1MB + Rapidus unstable (bus capacitance) | precision sockets, or remove one board |
| temperature-dependent turbo instability | faulty 6502 (esp. "Mexico" parts); use an NCR one |
| PBI ID conflict | no other PBI device on ID #0 (e.g. reconfigure IDE+) |
| power supply | ≥ 5 V / 2 A with extra devices |

## Tooling and firmware

- Assemblers: any 65C816-capable one (MADS, ca65, MAE; drac030 uses MAE).
- **Altirra** emulates Rapidus, imperfectly; test on hardware. Its separate
  "21 MHz" 65C816 mode has a different, VBXE-like unified memory model: don't
  judge Rapidus performance with it.
- SysInfo (`si226.arc`) shows CPU, clock and memory. Example code: the 3D
  Starfield (`stars.tar.gz`, with source) and a rotozoomer demo.

Firmware files (drac030.krap.pl):

| File | Content |
|---|---|
| `flnd6502.arc` | core booter v1.2 (2024-07-03) |
| `mrom12.arc` | BIOS + menu v1.2 (2020-02-29), with `update.txt` (the `$D1FF` / `PBI0.ROM` notes) |
| `xlos-YYYYMMDD.arc` | the 65C816 XL OS |
| `Rapidus_known_issues.pdf` | known issues, rev. 2021 |
| `si226.arc` | SysInfo |

`PBI0.ROM` is programmed into the FPGA and is not easily updated; check it
before flashing other ROMs.

## Rapidus vs Antonia 2

| | Rapidus | Antonia 2 ([11](11-antonia2.md)) |
|---|---|---|
| Register map | unpublished (only `$D1FF`) | documented, `$FF:F000–$FF:F00F` |
| Turbo detection | no documented bit: measure the clock against the frame | `CONF1` bit 7 |
| Linear fast RAM | `$010000–$0FFFFF` (+ slower SDRAM) | up to 16 MB |
| 65C816 OS | drac030's, shipped | drac030's runs on it too |

Rules for code that must run on a Rapidus:

1. Never invent Rapidus register addresses; only `$D1FF` is documented.
2. Detect at run time (`@:SYSDEF`, kmem); never hard-code RAM sizes or the clock.
3. Native code calls the OS via `COP #$00` and allocates High RAM via `COP #$01`.
4. Follow the interrupt save rules above exactly.
5. ANTIC-visible data in motherboard-backed RAM; hot code and data in linear Fast RAM.
6. Hardware I/O is always 1.79 MHz: time with `VCOUNT` / `WSYNC`, not loops.
7. Still work (or fail gracefully) on a stock 6502 machine unless Rapidus-only.
