# Atari Mega STE / STE — Developer Knowledge File

> Purpose: reference for an AI coding assistant writing 68000 assembly / C for the Atari Mega STE (and STE).
> Compiled 2026-11-23 from public secondary sources (listed at the end). Atari's original *STE Developer
> Information Addendum* was **not** available in full; contents below come from community transcriptions
> of it and from reverse-engineering notes.
>
> **Confidence tags used throughout**
> - **[CONFIRMED]** = two or more independent sources agree.
> - **[SINGLE-SOURCE]** = only one source states it; verify on hardware or in an emulator such as Hatari.
> - **[CONFLICT]** = sources disagree. Both versions are given.
> - **[INFERRED]** = the compiler's reasoning, not stated by any source. Treat it as a guess.

---

## 0. Rules for the AI coder (read first)

1. **Detect the machine before touching any STE or Mega STE register.** Use the `_MCH` cookie (§2). Writing Mega STE-only registers on other machines will likely crash them.
2. **Supervisor mode is required** for hardware registers at `$FFFF8000+`. Use `Super()` or `Supexec()`.
3. **Byte registers sit at ODD addresses.** The hardware is 16-bit with 8-bit peripherals on the low byte. Some docs give the word address (`$FFFF8900`) and others the byte address (`$FFFF8901`). Use `move.b` with the odd address. See §1.1.
4. **Use read-modify-write (`and`/`or`)** on shared control registers such as DMA sound control and mode, never a blind `move`. This keeps code forward-compatible with the TT and Falcon.
5. **Multi-byte address registers:** write the high and mid bytes first and the **low byte last**. Writing high or mid clears low (video), and the wrong order gives no sound (DMA).
6. **All DMA-visible addresses are 24-bit and must be even.** DMA sound, video and the Blitter can only see ST-RAM.
7. **Mega STE cache:** hardware-register accesses bypass the cache. RAM, including screen RAM and buffers written by DMA, **is cached**. Turn the cache off for cycle-exact or DMA-coherency-critical code (§3).
8. Do not rely on any TOS routine not documented for TOS 2.05/2.06. Prefer documented TOS/XBIOS calls over raw hardware access in applications. Use raw hardware for demos and games.

---

## 1. Machine overview

| Item | Mega STE | 1040 STE |
|---|---|---|
| CPU | MC68000, switchable 8 / 16 MHz | MC68000, 8 MHz |
| Cache | 16 KB, in front of the 8 MHz bus | none |
| Bus / RAM / video | 8 MHz (same as STE) | 8 MHz |
| TOS | 2.05 or 2.06 | 1.06, 1.62 (2.06 upgrade possible) |
| Blitter | yes | yes |
| DMA sound + LMC1992 | yes | yes |
| Enhanced joystick / paddle / lightgun ports | **no** | yes |
| FPU | socket for a 16 MHz MC68881 (68882 should also work) | none |
| Hard disk | internal "SCSI" drive sits behind an internal ACSI host adapter, so it appears as **ACSI** | ACSI external |
| Extra serial | Zilog SCC (Z8530 family) | none |
| Real-time clock | yes (`MSTE_RTC`, §8) | none |
| Expansion | one VME slot (3U, single height) | cartridge only |
| Case | TT-style chassis | all-in-one |

Sources: Paranoid / Alive 6 (machine definitions, FPU, SCSI/ACSI, compatibility table), TOS versions (Alive 6 ch. 8), Linux `atarihw.h` (SCC, RTC).
The VME slot is from the Wikipedia citation of Atari's 1991 "VME Expansion for TT030 and Mega STE" document. **[SINGLE-SOURCE]**

### 1.1 Odd/even address convention **[CONFIRMED]**
The Linux `atarihw.h` structs place every byte register at an odd offset with a `pad`/`dummy` byte before it. For example, DMA sound `ctrl` is at `$FFFF8901` and `mode` is at `$FFFF8921`. The Alive 6 text gives the even word addresses (`$FFFF8900`, `$FFFF8920`). The DOIT STE spec gives the odd byte addresses. **These all describe the same registers.** This file always gives the address to use with `move.b`.

### 1.2 Performance reality (CoreMark, czietz) **[SINGLE-SOURCE]**
| Config | CoreMark |
|---|---|
| ST / Mega ST / Mega STE @ 8 MHz | 1.92 |
| Mega STE @ 16 MHz, cache **off** | 2.12 |
| Mega STE @ 16 MHz, cache **on** | 3.62 |

At 16 MHz without the cache, the CPU is barely faster, because every bus access waits on the 8 MHz bus.

---

## 2. Machine detection — Cookie Jar

- The Cookie Jar pointer is the longword at **`$000005A0`** (system variable `_p_cookies`). Read it in supervisor mode. **[CONFIRMED]**
- If the pointer is 0, there is no jar, and the machine is a plain ST with older TOS.
- Entries are 8 bytes: 4-byte ID, then 4-byte value. The list ends with ID `0`, whose value is the jar's capacity in slots.
- **Search by ID.** Never assume the order of entries.
- A non-zero `$5A0` does **not** prove an STE, because AUTO programs can install a jar on an ST. Also, `$5A0` is not cleared on reset on TOS versions without a jar, so it can hold garbage there. [SINGLE-SOURCE, Alive 6]

### `_MCH` values **[CONFIRMED: Alive 9 cookie list + Linux kernel]**
| Value | Machine |
|---|---|
| `$00000000` | ST / Mega ST |
| `$00010000` | STE |
| `$00010008` | ST Book |
| `$00010010` | **Mega STE** |
| `$00020000` | TT |
| `$00030000` | Falcon030 |

The Linux kernel defines `MACH_IS_MSTE` as `(mch >> 16) == 1 && (mch & 0xFFFF) == 0x10`.
**[CONFLICT]** Alive 6 ch. 8 says "bit 5" for the Mega STE. The actual value `$0010` is bit **4**. Use `$0010`.
Some STE IDE add-ons set extra low-word bits. Test the high word for "STE-class" and compare the low word exactly for Mega STE.

### Other useful cookies (TOS-installed) [SINGLE-SOURCE, Alive 6/9]
| Cookie | Meaning |
|---|---|
| `_CPU` | 0/10/20/30/40 (decimal) = 68000…68040 |
| `_VDO` | high word: 0 = ST, 1 = STE, 2 = TT, 3 = Falcon video |
| `_SND` | bit0 YM2149, bit1 8-bit stereo DMA, bit2 16-bit DMA, bit3 DSP, bit4 matrix, bit5 CODEC. A typical STE value is `$00000003`. |
| `_FPU` | high word: `$0002` = 68881 or 68882, `$0004` = 68881, `$0006` = 68882. Low/other bits indicate an SFP004 card. |
| `_SWI` | DIP-switch settings (Mega STE / TT) |

```asm
; find_cookie: d0.l = ID  ->  d0.l = value, Z clear if found; must run in supervisor
find_cookie:
        move.l  $5a0.w,d1
        beq.s   .none
        move.l  d1,a0
.loop:  move.l  (a0)+,d1        ; ID
        beq.s   .none
        cmp.l   d0,d1
        beq.s   .hit
        addq.l  #4,a0
        bra.s   .loop
.hit:   move.l  (a0),d0
        andi    #$fb,ccr        ; clear Z = found
        rts
.none:  moveq   #0,d0           ; Z set = not found
        rts
```
*(Example code written by the compiler, not taken from a source.)*

---

## 3. Mega STE CPU speed / cache control

| Address | Size | Bits | Meaning |
|---|---|---|---|
| `$FFFF8E21` | byte | `------CS` | **S** (bit 0): 0 = 8 MHz, 1 = 16 MHz. **C** (bit 1): 0 = cache off, 1 = cache on. |

- Address **[CONFIRMED]**: Alive 6 gives `$FFFF8E21`. ST-News gives `$FFFF8E20`, which is the containing word address.
- Bit assignment: **[SINGLE-SOURCE, Alive 6]**. The text states bit 0 = speed and "the upper of the two bits" = cache. Verify in Hatari or on hardware.
- **Mega STE only.** Writing it on other machines "will most probably lead to a crash". Gate the write on `_MCH == $00010010`.
- Valid modes: 16 MHz + cache, 16 MHz without cache, and 8 MHz without cache. 8 MHz + cache is pointless, so the control panel does not offer it.
- The machine **boots at 8 MHz with the cache off**. The CPX/control panel setting is applied by TOS from the boot disk, so self-booting software starts at 8 MHz. [SINGLE-SOURCE, AtariAge user report]
- Cache coherency: hardware registers are not cached, but RAM is. Screen RAM, DMA sound buffers and Blitter targets are cached. **[INFERRED]** After the Blitter or DMA writes RAM that the CPU will read, or when exact timing matters (raster effects, sync scrolling), disable the cache.

```asm
; set Mega STE to 16 MHz + cache (supervisor, after _MCH check)
        move.b  $ffff8e21.w,d0
        or.b    #%00000011,d0
        move.b  d0,$ffff8e21.w
```

---

## 4. Video (STE shifter) — scrolling, base, palette

| Address | Name | Bits | ST | STE/MSTE | Notes |
|---|---|---|---|---|---|
| `$FFFF8201` | Video base high | `--xxxxxx` | RW | RW | |
| `$FFFF8203` | Video base mid | `xxxxxxxx` | RW | RW | |
| `$FFFF820D` | Video base low | `xxxxxxx0` | — | RW | **STE only.** Bit 0 is always 0, so the base must be even. |
| `$FFFF8205` | Video counter high | `--xxxxxx` | RO | **RW** | |
| `$FFFF8207` | Video counter mid | `xxxxxxxx` | RO | **RW** | |
| `$FFFF8209` | Video counter low | `xxxxxxx0` | RO | **RW** | |
| `$FFFF820A` | Sync mode | bit 0 = external sync, bit 1 = 50/60 Hz | RW | RW | |
| `$FFFF820F` | Line offset (LINEWID) | `xxxxxxxx` | — | RW | **Words** (not bytes) added after each line |
| `$FFFF8265` | Pixel offset (HSCROLL) | `----xxxx` | — | RW | 0–15 px fine scroll |
| `$FFFF8264` | HSCROLL (undocumented variant) | `----xxxx` | — | RW | Same scroll, but without the extra prefetch [SINGLE-SOURCE, DOIT] |
| `$FFFF8240`–`$FFFF825E` | Palette 0–15 | `----RRRR GGGG BBBB` | RW | RW | 12-bit colour, see below |
| `$FFFF8260` | Shift mode | 0 = 320×200×16, 1 = 640×200×4, 2 = 640×400×2 | RW | RW | |

Rules **[CONFIRMED: Alive 6 ch. 1 + DOIT]**:
- **Video base** (`8201/8203/820D`) is latched into the counter at the **next VBL**. To change the address mid-frame, write the **video counter** (`8205/8207/8209`) instead. This takes effect immediately, so do it during blanking.
- Write order: high and mid first, **low last**, because writing high or mid zeroes the low byte.
- **Line offset with HSCROLL ≠ 0:** the shifter fetches one extra 16-pixel chunk per line. In low resolution that is 4 words (one per bitplane), so the line offset must be reduced by that amount. DOIT: "line width minus one data fetch". In low resolution the line offset must be a multiple of 4 words, or the bitplanes misalign.
- **HSCROLL bug:** changing HSCROLL from a non-zero value to 0 can show a wrong screen address. Atari advises **not** setting it in the VBL handler. Set the video registers in the first HBL (Timer B) after the VBL instead.
- For mid-frame raster changes on an 8 MHz STE, precompute values and write them as fast as possible.

**Palette (4096 colours):** in each 4-bit channel nibble, bits 2–0 hold the top 3 bits of the intensity (as on the ST), and **bit 3 holds the new LSB**. DOIT writes this as `0321`. Old ST values `0–7` therefore keep their meaning.
Convert a linear 4-bit value `v` (0–15) to a hardware nibble with `((v >> 1) | ((v & 1) << 3))`.

```c
static inline unsigned short ste_rgb(unsigned r, unsigned g, unsigned b) /* 0..15 each */
{
#define N(v) ((((v) >> 1) & 7) | (((v) & 1) << 3))
    return (N(r) << 8) | (N(g) << 4) | N(b);
#undef N
}
```

Platform notes: the TT needs the base and counter to be multiples of 8, and the Falcon multiples of 4. Fine scroll is impossible in TT medium/high and in Falcon 640×400.

---

## 5. Blitter (`$FFFF8A00`)

Same programming model as the Mega ST Blitter. **[CONFIRMED: Alive 6 ch. 3 + Linux struct base]**

| Address | Size | Register | Notes |
|---|---|---|---|
| `$FFFF8A00`–`$8A1E` | 16 × word | Halftone RAM | 16×16 pattern |
| `$FFFF8A20` | word | Source X increment | signed, even |
| `$FFFF8A22` | word | Source Y increment | signed, even; added **instead of** the X increment after the last word of a line |
| `$FFFF8A24` | long | Source address | even |
| `$FFFF8A28` | word | Endmask 1 | first word of a line |
| `$FFFF8A2A` | word | Endmask 2 | middle words |
| `$FFFF8A2C` | word | Endmask 3 | last word |
| `$FFFF8A2E` | word | Dest X increment | signed |
| `$FFFF8A30` | word | Dest Y increment | signed |
| `$FFFF8A32` | long | Dest address | even |
| `$FFFF8A36` | word | X count | words per line |
| `$FFFF8A38` | word | Y count | lines; counts down |
| `$FFFF8A3A` | byte | HOP | bits 0–1: 00 all ones, 01 halftone, 10 source, 11 source AND halftone |
| `$FFFF8A3B` | byte | OP | bits 0–3, logic op (below) |
| `$FFFF8A3C` | byte | Control | b7 BUSY/start, b6 HOG, b5 SMUDGE, b3–0 halftone line number |
| `$FFFF8A3D` | byte | Skew | b7 FXSR, b6 NFSR, b3–0 skew (shift right) |

Alive 6 prints `$FFFF82AA` and `$FFFF82AC` for endmasks 2 and 3. These are typos for `$8A2A` and `$8A2C`.

**OP codes** (D = destination, S = source):
`0` 0 · `1` S&D · `2` S&~D · `3` S · `4` ~S&D · `5` D · `6` S^D · `7` S|D · `8` ~S&~D · `9` ~S^D · `A` ~D · `B` S|~D · `C` ~S · `D` ~S|D · `E` ~S|~D · `F` 1
(Codes 0, 1, 2, 3, 5, 6, 7, C and F are stated in Alive 6. The rest follow the standard pattern, where the 4-bit OP is the truth table of the operation. **[INFERRED]**)

**Endmask application:** for 1 word per line, only EM1. For 2 words, EM1 then EM3. For 3 or more, EM1, EM2 … EM2, EM3.

**Programming sequence:**
1. Program **every** register at least once. There are no defaults.
2. Before each blit, reload the source and destination addresses and the X/Y counts, because the Blitter modifies them.
3. Wait for BUSY to clear before reprogramming.
4. Start by setting bit 7 of `$FFFF8A3C`.

**Blit mode vs HOG mode:**
- In blit mode (HOG = 0), the CPU and Blitter share the bus in 64-cycle slices.
- In HOG mode (HOG = 1), the Blitter keeps the bus until it is done. **No interrupts are serviced** during that time, which breaks music and raster code. Avoid HOG mode for large blits.

Recommended restart loop (blit mode, ~90 % of HOG speed, interrupts still serviced):
```asm
        bset.b  #7,$ffff8a3c.w     ; start (BUSY|start)
.wait:  bset.b  #7,$ffff8a3c.w     ; re-trigger: lets blitter resume after CPU/IRQ slice
        nop
        bne.s   .wait              ; BUSY was still set -> loop
```
**[CONFLICT]** The Alive 6 transcription of the Profibook loop shows `$FFFF8A3B` (OP). That would corrupt the OP register. The control/BUSY register is `$FFFF8A3C`, so this is almost certainly a typo.

Pitfalls (Alive 6):
- Shift one bitplane at a time. Blitting all 4 interleaved planes with skew moves bits across planes.
- A right shift of a 16-px-wide object needs 2 destination words, so use 32-px-wide sources or FXSR/NFSR tuning.
- For left shifts, copy right-to-left with negative increments.
- For blocks of about 32×16 px or smaller, the CPU is about as fast.
- Software sprite approach: build a 1-plane mask (OR of the planes). For each plane, `D = ~mask & D`, then `D = sprite | D`.

---

## 6. DMA sound (8-bit PCM)

| Address | Size | Name | Bits / notes |
|---|---|---|---|
| `$FFFF8901` | byte | Control | b0 play, b1 loop. `00` = stop (takes effect immediately), `01` = play once, `11` = loop |
| `$FFFF8903` | byte | Frame start high | `--xxxxxx` |
| `$FFFF8905` | byte | Frame start mid | |
| `$FFFF8907` | byte | Frame start low | `xxxxxxx0` (even) |
| `$FFFF8909`/`890B`/`890D` | byte | Frame counter H/M/L | **read-only** current position |
| `$FFFF890F` | byte | Frame end high | |
| `$FFFF8911` | byte | Frame end mid | |
| `$FFFF8913` | byte | Frame end low | even; **first byte after** the sample |
| `$FFFF8921` | byte | Mode | b7: 0 = stereo, 1 = mono. b1–0 rate: `00` 6258 Hz, `01` 12517 Hz, `10` 25033 Hz, `11` 50066 Hz |

**[CONFIRMED: DOIT + Alive 6 ch. 4 + Linux `TT_DMASND` layout]**

- **Data format: signed 8-bit** (−128…+127). Convert unsigned WAV data with `eor.b #$80`.
- Stereo: one word per sample pair, **high byte = left, low byte = right**.
- Mono is fetched one word at a time, so the frame length must be **even**.
- Start and end are **double-buffered**. In loop mode, new values take effect at the end of the current frame. This is the standard double-buffer streaming technique.
- Write order: high and mid first, then low. Wrong order gives no sound.
- **End-of-frame notification:** MFP **Timer A** in event-count mode counts frame ends. Alternatively, use GPIP7 (mono-detect XOR DMA-active). Its active edge depends on the monitor type. [DOIT]
- After starting DMA sound, wait **one VBL** before writing shifter registers, or the screen can be corrupted. [SINGLE-SOURCE, Alive 6]
- No reverse playback, because the counter only increments.
- TT: compatible. Falcon: no 6258 Hz (`00` means off), and mode/control writes must use AND/OR to preserve Falcon bits.
- `$FFFF8900` (byte) is the TT/Falcon interrupt control register. Leave it alone on the STE. [Linux struct]
- TOS 1.06/1.62/2.05/2.06 provide **no** XBIOS DMA-sound calls, so program the hardware directly. [SINGLE-SOURCE, Alive 6 ch. 8]

```asm
; play signed 8-bit stereo buffer [a0, a1) looping at 25 kHz (supervisor)
        move.l  a0,d0
        swap    d0
        move.b  d0,$ffff8903.w       ; high
        move.l  a0,d0
        lsr.w   #8,d0
        move.b  d0,$ffff8905.w       ; mid
        move.l  a0,d0
        move.b  d0,$ffff8907.w       ; low LAST
        move.l  a1,d0
        swap    d0
        move.b  d0,$ffff890f.w
        move.l  a1,d0
        lsr.w   #8,d0
        move.b  d0,$ffff8911.w
        move.l  a1,d0
        move.b  d0,$ffff8913.w
        and.b   #%01111100,$ffff8921.w   ; stereo, clear rate
        or.b    #%00000010,$ffff8921.w   ; 25033 Hz
        or.b    #%00000011,$ffff8901.w   ; play + loop
```
*(Example code written by the compiler, not taken from a source.)*

---

## 7. Microwire / LMC1992 (volume and tone)

| Address | Size | Name |
|---|---|---|
| `$FFFF8922` | word | Data (address + command) |
| `$FFFF8924` | word | Mask |

Protocol **[CONFIRMED: Alive 6 ch. 5 + DOIT]**:
1. Save both registers at program start and restore them on exit.
2. Write the **mask first**, then the data. Writing the data starts the transfer.
3. 16 bits are shifted out MSB-first, and only the bits where mask = 1 are sent. The standard mask is **`$07FF`** (11 bits).
4. The transfer takes about 16 µs. Wait until reading `$8922` returns the value written before sending the next command.
5. The current settings cannot be read back.

**11-bit command:** `10` (device address = LMC1992) + `fff` (function) + `dddddd` (data).

| Function `fff` | Meaning | Data |
|---|---|---|
| `011` | Master volume | 6 bits: 0 = −80 dB … 40 = 0 dB (2 dB steps; `101xxx` = 0 dB) |
| `101` | Left volume | 5 bits: 0 = −40 dB … 20 = 0 dB |
| `100` | Right volume | 5 bits: 0 = −40 dB … 20 = 0 dB |
| `010` | Treble | 4 bits: 0 = −12 dB, 6 = 0 dB (flat), 12 = +12 dB |
| `001` | Bass | 4 bits: same scale as treble |
| `000` | Mix | 2 bits: `00` DMA + YM at −12 dB, `01` DMA + YM, `10` DMA only, `11` reserved |

**[CONFLICT]** The DOIT page lists master volume as `001` and bass as `001`. That is self-contradictory. Alive 6's table, used above, is consistent with the LMC1992 datasheet layout. If in doubt, check the National LMC1992 datasheet.

```c
/* value = 0x400 | (func << 6) | data   (11 bits, top two bits '10') */
#define MW_MASTER(v)  (0x4C0 | ((v) & 0x3F))   /* v 0..40  */
#define MW_LEFT(v)    (0x540 | ((v) & 0x1F))   /* v 0..20  */
#define MW_RIGHT(v)   (0x500 | ((v) & 0x1F))
#define MW_TREBLE(v)  (0x480 | ((v) & 0x0F))   /* v 0..12, 6 = flat */
#define MW_BASS(v)    (0x440 | ((v) & 0x0F))
#define MW_MIX(v)     (0x400 | ((v) & 0x03))

static void mw_send(unsigned short cmd)   /* supervisor */
{
    volatile unsigned short *data = (unsigned short *)0xFFFF8922;
    volatile unsigned short *mask = (unsigned short *)0xFFFF8924;
    *mask = 0x07FF;
    *data = cmd;
    while (*data != cmd) ;                /* wait until shift completes */
}
```
**[INFERRED]** The 6-bit data field puts the data in bits 5–0. For 5-bit and 4-bit commands, Alive 6 says the *first* bit is ignored (L/R) or the *last two* bits are ignored (tone). The macros above place treble and bass in the low 4 bits. If the hardware ignores the low 2 bits instead, shift the value left by 2: `0x480 | (v << 2)`. **Verify this on hardware.** Call `mw_send` only after the previous command has finished. It waits for that itself, so back-to-back calls are safe.

If the mixer includes the YM2149, the bass and treble settings also affect YM output.

---

## 8. Other Mega STE hardware (addresses only — sparse documentation)

| Block | Base | Layout | Source |
|---|---|---|---|
| SCC (Z8530 family) | `$FFFF8C81` | ch A ctrl `+0`, ch A data `+2`, ch B ctrl `+4`, ch B data `+6` (odd bytes) | Linux `atarihw.h` [SINGLE-SOURCE for Mega STE applicability] |
| Real-time clock | `$FFFFFC21` | 16 registers at base + 2n: sec1, sec10, min1, min10, hr1, hr10, weekday, day1, day10, mon1, mon10, yr1, yr10, mode, test, reset | Linux `MSTE_RTC` (the same chip as the Mega ST clock) |
| FPU (MC68881, peripheral interface) | `$FFFFFA40`–`$FFFFFA5C` | CIR, CTL `$A42`, SAV `$A44`, REST `$A46`, OPR `$A48`, CMD `$A4A`, CCR `$A4E` … Requires the 68881 coprocessor protocol. Same as the Mega ST SFP004. | Compendium ch. 5 + Alive 6 |
| MFP 68901 | `$FFFFFA01` | register n at base + 2n | Linux |
| ACIA (IKBD/MIDI) | `$FFFFFC00` | key ctrl, key data `+2`, MIDI ctrl `+4`, MIDI data `+6` | Linux |
| YM2149 | `$FFFF8800` (select/read), `$FFFF8802` (write) | | Linux |
| FDC/ACSI DMA | `$FFFF8604` | | Linux |
| VME | — | **Not documented in any source found.** The TT's SCU is at `$FFFF8E01`. Whether the Mega STE has the same VME interrupt registers is **unknown**. | — |

**Not on the Mega STE:** enhanced joystick, paddle and lightgun ports (`$FFFF9200`–`$9222`). These exist on the STE and Falcon only. Code that reads them on a Mega STE gets undefined data or a bus error. [Alive 6 compatibility table]

### STE-only extended controller ports (for STE builds)
| Address | R/W | Function |
|---|---|---|
| `$FFFF9201` | RO | Fire buttons `----3120` |
| `$FFFF9202` | RW | Directions: joy3, 2, 1, 0 as `UDLR` nibbles. Paddle triggers are bits 1–2. |
| `$FFFF9211` / `9213` | RO | Paddle 0 X / Y |
| `$FFFF9215` / `9217` | RO | Paddle 1 X / Y |
| `$FFFF9220` / `9222` | RO | Light gun X / Y (10-bit). X is in 320-px units; shift left 1 for 640×200 or 2 for 640×400. |

---

## 9. Cross-machine compatibility matrix (Alive 6)

| Feature | ST | Mega ST | STE | **Mega STE** | TT | Falcon |
|---|---|---|---|---|---|---|
| 4096 colours | – | – | ✓ | ✓ | ✓ | ✓ (ST modes) |
| Blitter | – | ✓ | ✓ | ✓ | **–** | ✓ |
| HW scroll / video counter write | – | – | ✓ | ✓ | ✓ (×8 alignment) | ✓ (×4 alignment) |
| DMA sound | – | – | ✓ | ✓ | ✓ | ✓ (no 6 kHz) |
| LMC1992 / Microwire | – | – | ✓ | ✓ | ✓ | – (writes ignored) |
| Enhanced joystick ports | – | – | ✓ | **–** | – | ✓ |

---

## 10. OS notes

- Mega STE TOS: **2.05** (early, Mega STE only) or **2.06**. Neither adds any BIOS, XBIOS or GEMDOS calls over 1.06/1.62 for STE hardware. [SINGLE-SOURCE, Alive 6]
- The Cookie Jar is standard from TOS 1.06 onward.
- The CPX control panel sets CPU speed, cache and Blitter. These **default to off and 8 MHz** at power-on until TOS loads the saved setting.
- For full TOS/GEM/AES/VDI documentation, use the **Atari Compendium** (1994) or **tos.hyp** (freemint.github.io/tos.hyp). These were not transcribed here.

---

## 11. Open questions — what is still unknown or unverified

1. Exact bit order of `$FFFF8E21` (speed vs cache). One source only.
2. Placement of the 4-bit treble/bass data inside the 6-bit field. Check against the LMC1992 datasheet.
3. Mega STE VME interrupt and control registers.
4. Mega STE SCC channel mapping (which channel is LAN and which is Serial 2) and its clock source. Not found.
5. Cache behaviour on bus-master writes (Blitter or DMA into a cached region). Whether the cache snoops or must be flushed is not documented in any source found. **Assume no snooping and disable the cache**, or avoid CPU reads of freshly blitted data while the cache is on.

---

## Sources
- The Paranoid, "STE" tutorial, *Alive* diskmag #6 — https://alive.atari.org/alive6/ste.php (ch. 1–9: ste1…ste9.php)
- *Alive* #9, "Cookies" — https://alive.atari.org/alive9/cookies.php
- DOIT archive, "Spezifikation Atari STe" (STE spec derived from Atari developer info) — https://mikrosk.github.io/doitarchive/doit_st/0309.htm
- STE Developer Information Addendum, DMA-sound excerpt (comp.sys.atari.st.tech, Feb 1991) — https://discmaster.textfiles.com/view/22208/VECTRONIX2.iso/FILES_01/STE_ADRE.LZH/STEPROGR.DOC
- Linux kernel `asm-m68k/atarihw.h` (v2.6.15) — https://googlers.googlesource.com/maze/linux/+/v2.6.15/include/asm-m68k/atarihw.h
- The Atari Compendium (1994), ch. 5 Hardware — https://discmaster.textfiles.com/file/5622/The%20Atari%20Compendium%20(Toad%20Computers)%20(1994).iso/book/pdf/chap5.pdf
- ST-News Vol. 7 Iss. 1, "The Mega STE" review — https://st-news.com/issues/st-news-volume-7-issue-1/reviews/the-mega-ste
- CoreMark results (czietz) — https://github.com/czietz/coremark/wiki/Results
- Atari TT030 Hardware Reference Manual (June 1990) — https://archive.org/download/tos306uk/Atari-TT030-Hardware-Reference-Manual_text.pdf
- Atari ST Engineering Hardware Specification (1986) — https://www.cpcwiki.eu/imgs/b/b1/Atari_ST_-_Hardware_Specification.pdf
