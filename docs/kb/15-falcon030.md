# Atari Falcon030 — Developer Knowledge File (for AI coding assistants)

> Purpose: give an AI coder enough grounded context to write correct code for the Atari Falcon030
> (TOS 4.0x, 68030 + DSP56001 + VIDEL + SDMA/crossbar).
>
> **Confidence tags** — every hardware fact carries one:
> - `[SRC]` confirmed against a source listed in §12 during research (2026-11-23).
> - `[KNOWN]` widely documented, recalled from training knowledge, not re-checked today.
> - `[UNVERIFIED]` best recollection; **verify before relying on it** (see §12 for where).
>
> When code depends on an `[UNVERIFIED]` value, emit a comment saying so.

---

## 0. Rules for the AI coder

1. **Prefer OS calls over hardware banging.** Use XBIOS (`trap #14`) for video, sound and DSP unless the task is explicitly a demo/game that takes over the machine. Atari's own docs say: if an OS call exists for the hardware, use it. `[SRC]`
2. **Detect, don't assume.** Check cookies (`_MCH`, `_VDO`, `_SND`, `_CPU`, `_FPU`) before using Falcon-only features. Sound XBIOS is only valid if `_SND` says so. `[SRC]`
3. **Hardware registers need supervisor mode.** Wrap access in `Supexec()` (XBIOS 38) or `Super()` (GEMDOS 0x20). `[KNOWN]`
4. **Lock shared resources.** Call `Locksnd()` before using sound XBIOS and `Unlocksnd()` after; likewise `Dsp_Lock()`/`Dsp_Unlock()` for the DSP. Restore video mode, palette, crossbar and interrupt vectors on exit. `[SRC]` (lock rule) / `[KNOWN]` (restore)
5. **Memory:** stock Falcon has only ST-RAM (1, 4 or 14 MB usable). Screen and DMA buffers must be in ST-RAM; on accelerated machines (CT60 etc.) use `Mxalloc(size, 0)` to force ST-RAM. `[SRC]` (RAM sizes) / `[KNOWN]` (Mxalloc)
6. **68030 caches:** after generating or modifying code at runtime, flush/invalidate the instruction cache (CACR). DMA buffers read by the CPU may need the data cache handled. `[KNOWN]`
7. **Alignment:** keep word/long data even-aligned; the 68030 tolerates misalignment but it is slow, and code may also run on 68000 machines. `[KNOWN]`
8. **Target real TOS 4.0x and EmuTOS**, test in Hatari with `--machine falcon --dsp emu`. `[SRC]`

---

## 1. System overview

| Item | Value | Tag |
|---|---|---|
| CPU | Motorola 68030 @ 16 MHz | `[SRC]` |
| FPU | Optional 68881/68882 socket @ 16 MHz | `[SRC]` |
| DSP | Motorola 56001 @ 32 MHz, 32K × 24-bit words zero-wait SRAM | `[SRC]` |
| RAM | 1 / 4 / 14 MB (16 MB module, 14 usable), 32-bit wide, all ST-RAM | `[SRC]` |
| ROM | 512 KB, TOS 4.00–4.04 (4.04 the common shipping version) | `[SRC]` |
| Video | VIDEL, programmable, up to 16-bit true colour | `[SRC]` |
| Sound | SDMA + connection matrix (crossbar), 16-bit stereo, up to 50 kHz, up to 8 stereo tracks; YM2149-compatible PSG | `[SRC]` |
| Custom chips | VIDEL (video), COMBEL (system control + built-in BLiTTER), SDMA (sound DMA/matrix) | `[SRC]` |
| Bus | 16-bit external data bus to RAM/peripherals (major performance limiter) | `[KNOWN]` |

FPU registers (peripheral-mode access, no supervisor needed): `$FFFFFA40` FPCIR, `$FFFFFA42` FPCTL, `$FFFFFA44` FPSAV, `$FFFFFA46` FPREST, `$FFFFFA48` FPOPR, `$FFFFFA4A` FPCMD, `$FFFFFA4E` FPCCR, `$FFFFFA50` FPOP. `[SRC]` (On the Falcon the 68030 normally talks to the FPU as a true coprocessor; the peripheral registers are for 68000 machines.)

---

## 2. Cookies (detection)

Read the cookie jar via system variable `_p_cookies` at `$5A0` (supervisor) or `Getcookie` helpers. `[KNOWN]`

| Cookie | Falcon value | Meaning | Tag |
|---|---|---|---|
| `_MCH` | `0x00030000` | Machine type: Falcon030 | `[KNOWN]` |
| `_VDO` | `0x00030000` | Video hardware: VIDEL | `[KNOWN]` |
| `_CPU` | `30` | 68030 | `[KNOWN]` |
| `_SND` | bitfield | bit0 PSG, bit1 STE DMA, bit2 Falcon CODEC/sound XBIOS, bit3 DSP, bit4 connection matrix | `[UNVERIFIED]` bit layout; Compendium says sound XBIOS availability is tied to `_SND` bit 2 ("third bit") `[SRC]` |
| `_FPU` | bitfield | FPU presence | `[KNOWN]` |

---

## 3. XBIOS reference (trap #14)

Calling convention: push args right-to-left, push opcode word, `trap #14`, pop. Return in `d0`. Clobbers `d0-d2/a0-a2`. `[KNOWN]`

```asm
; example: Dsp_Available(&xavail, &yavail) - opcode 106
    pea     yavail
    pea     xavail
    move.w  #106,-(sp)
    trap    #14
    lea     10(sp),sp
```

### 3.1 Video (Falcon)

| Op | Function | Notes | Tag |
|---|---|---|---|
| 5 | `Setscreen(log, phys, rez, mode)` | On Falcon: `rez = 3` → use `mode` (Vsetmode word) | `[KNOWN]` |
| 88 | `VsetMode(mode)` | `mode = -1` queries current | `[KNOWN]` |
| 89 | `VgetMonitor()` / `mon_type()` | 0 = mono SM124, 1 = RGB/colour, 2 = VGA, 3 = TV | `[KNOWN]` |
| 90 | `VsetSync(flags)` | external sync | `[KNOWN]` |
| 91 | `VgetSize(mode)` | bytes needed for screen in `mode` | `[KNOWN]` |
| 93 | `VsetRGB(index, count, array)` | palette, longs `0x00RRGGBB` | `[KNOWN]` |
| 94 | `VgetRGB(index, count, array)` | | `[KNOWN]` |
| 150 | `VsetMask(or, and, overlay)` | true-colour overlay masks | `[KNOWN]` |

**VsetMode mode word** `[KNOWN]`:

| Bits / flag | Value | Meaning |
|---|---|---|
| bits 0–2 (`NUMCOLS`) | 0=1bpp, 1=2bpp, 2=4bpp, 3=8bpp, 4=16bpp | bits per pixel |
| `COL80` | `0x0008` | 640 px wide (else 320) |
| `VGA` | `0x0010` | VGA timing (else TV/RGB) |
| `PAL` | `0x0020` | PAL (else NTSC); ignored on VGA |
| `OVERSCAN` | `0x0040` | ×1.2 overscan (not VGA) |
| `STMODES` | `0x0080` | ST-compatible mode |
| `VERTFLAG` | `0x0100` | interlace on RGB/TV, line-doubling on VGA |

Rules: 16bpp + COL80 is not available on VGA; 1bpp is only valid with COL80. Always check `VgetMonitor()` first — SM124 mono only supports ST-high. `[KNOWN]`

True-colour pixel format: 16-bit `RRRRRGGGGGxBBBBB` style 5-6-5; the bit between green and blue can act as the overlay/genlock bit when overlay is enabled. `[SRC]` (Wikipedia talk citing Atari dev docs) — exact naming of bit 5 `[UNVERIFIED]`.

### 3.2 Sound (Falcon) — opcodes `[SRC]`

| Op | Function |
|---|---|
| 128 | `Locksnd()` |
| 129 | `Unlocksnd()` |
| 130 | `Soundcmd(mode, data)` — attenuation, gain, ADC input, ADDER input, prescaler |
| 131 | `Setbuffer(reg, begaddr, endaddr)` — reg 0 = playback, 1 = record |
| 132 | `Setmode(mode)` — 0 = 8-bit stereo, 1 = 16-bit stereo, 2 = 8-bit mono |
| 133 | `Settracks(playtracks, rectracks)` |
| 134 | `Setmontracks(track)` |
| 135 | `Setinterrupt(src_inter, cause)` |
| 136 | `Buffoper(mode)` — flags: `PLAY_ENABLE 0x01`, `PLAY_REPEAT 0x02`, `RECORD_ENABLE 0x04`, `RECORD_REPEAT 0x08`; `-1` queries |
| 137 | `Dsptristate(dspxmit, dsprec)` |
| 138 | `Gpio(mode, data)` — DSP-port general purpose pins |
| 139 | `Devconnect(source, dest, clk, prescale, protocol)` — crossbar routing |
| 140 | `Sndstatus(reset)` |
| 141 | `Buffptr(ptr)` — current play/record pointers |

`Setmode` values: `[KNOWN]`. Buffoper flag values: `[SRC]`.

**Crossbar / Devconnect** `[KNOWN]`:
- Sources: `DMAPLAY 0`, `DSPXMIT 1`, `EXTINP 2`, `ADC 3`.
- Destinations (bitmask): `DMAREC 1`, `DSPRECV 2`, `EXTOUT 4`, `DAC 8`.
- Clocks: `CLK_25M 0` (internal 25.175 MHz), `CLK_EXT 1`, `CLK_32M 2`.
- Prescale with `CLK_25M` (CODEC rates): 1 ≈ 49170 Hz, 2 ≈ 32780, 3 ≈ 24585, 4 ≈ 19668, 5 ≈ 16390, 7 ≈ 12292, 9 ≈ 9834, 11 ≈ 8195 Hz. Prescale `0` = STE-compatible mode, rate then set by `Soundcmd(SETPRESCALE, …)` (6258/12517/25033/50066 Hz). `[UNVERIFIED]` exact Hz table — compute as 25.175 MHz / 256 / (prescale+1) and verify.
- `protocol`: 0 = handshake on, 1 = handshake off.

Typical playback sequence:
```c
Locksnd();
Sndstatus(1);                               /* reset */
Settracks(0, 0);
Setmode(1);                                 /* 16-bit stereo */
Devconnect(0 /*DMAPLAY*/, 8 /*DAC*/, 0 /*CLK_25M*/, 1 /*~49 kHz*/, 1);
Setbuffer(0, start, end);                   /* ST-RAM buffer */
Buffoper(0x01 | 0x02);                      /* play, loop */
/* ... */
Buffoper(0);
Unlocksnd();
```

### 3.3 DSP — opcodes 96–127 `[SRC]` (106 and 124 confirmed; rest consistent with standard list `[KNOWN]`)

| Op | Function | Op | Function |
|---|---|---|---|
| 96 | `Dsp_DoBlock` | 112 | `Dsp_TriggerHC` |
| 97 | `Dsp_BlkHandShake` | 113 | `Dsp_RequestUniqueAbility` |
| 98 | `Dsp_BlkUnpacked` | 114 | `Dsp_GetProgAbility` |
| 99 | `Dsp_InStream` | 115 | `Dsp_FlushSubroutines` |
| 100 | `Dsp_OutStream` | 116 | `Dsp_LoadSubroutine` |
| 101 | `Dsp_IOStream` | 117 | `Dsp_InqSubrAbility` |
| 102 | `Dsp_RemoveInterrupts` | 118 | `Dsp_RunSubroutine` |
| 103 | `Dsp_GetWordSize` | 119–122 | `Dsp_Hf0`…`Dsp_Hf3` (host flags) |
| 104 | `Dsp_Lock` | 123 | `Dsp_BlkWords` |
| 105 | `Dsp_Unlock` | 124 | `Dsp_BlkBytes` |
| 106 | `Dsp_Available` | 125 | `Dsp_HStat` |
| 107 | `Dsp_Reserve` | 126 | `Dsp_SetVectors` |
| 108 | `Dsp_LoadProg` (loads `.LOD` file) | 127 | `Dsp_MultBlocks` |
| 109 | `Dsp_ExecProg` (binary image) | | |
| 110 | `Dsp_ExecBoot` (bootstrap, max 512 words) | | |
| 111 | `Dsp_LodToBinary` | | |

Typical flow: `Dsp_Lock()` → `Dsp_Available(&x,&y)` → `Dsp_Reserve(x,y)` → `Dsp_LoadProg("FILE.LOD", ability, buf)` or `Dsp_ExecProg(bin, words, ability)` → exchange data → `Dsp_Unlock()`. `[KNOWN]`

---

## 4. Hardware register map (selected)

All addresses are 32-bit (`$FFFFxxxx`); `$FF8xxx` short form = same register. Supervisor mode required. Byte registers on odd addresses where noted.

### 4.1 VIDEL / Shifter `$FFFF8200` `[KNOWN]` unless tagged

| Addr | Size | Name / use |
|---|---|---|
| `$FFFF8201` | B | Screen base high |
| `$FFFF8203` | B | Screen base mid |
| `$FFFF820D` | B | Screen base low |
| `$FFFF8205/07/09` | B | Video address counter (read) |
| `$FFFF820E` | W | Line offset (extra words to skip per line) |
| `$FFFF8210` | W | Line width (VWRAP, words per line) |
| `$FFFF8240–825E` | W×16 | ST-compatible palette |
| `$FFFF8260` | B | ST shift mode (ST resolution) |
| `$FFFF8265` | B | Horizontal fine scroll |
| `$FFFF8266` | W | Falcon shift mode (SPSHIFT): bpp/true-colour select |
| `$FFFF8282` | W | HHT – horizontal half-line total |
| `$FFFF8284` | W | HBB – horizontal blank begin |
| `$FFFF8286` | W | HBE – horizontal blank end |
| `$FFFF8288` | W | HDB – horizontal display begin |
| `$FFFF828A` | W | HDE – horizontal display end |
| `$FFFF828C` | W | HSS – horizontal sync start |
| `$FFFF82A2` | W | VFT – vertical frequency timer (half-lines) |
| `$FFFF82A4` | W | VBB – vertical blank begin |
| `$FFFF82A6` | W | VBE – vertical blank end |
| `$FFFF82A8` | W | VDB – vertical display begin |
| `$FFFF82AA` | W | VDE – vertical display end |
| `$FFFF82AC` | W | VSS – vertical sync start |
| `$FFFF82C0` | W | VCO – video clock / monitor control |
| `$FFFF82C2` | W | VMODE – line doubling / interlace / pixel width |
| `$FFFF9800–$FFFF9BFF` | L×256 | VIDEL palette `[SRC]` (Linux atarihw.h: `FPL_BAS 0xffff9800`, 256 longs). Format `RRRRRRxx GGGGGGxx xxxxxxxx BBBBBBxx` `[UNVERIFIED]` |

Register names HHT/HBB/HBE/HDB/HDE/HSS, VFT/VBB/VBE/VDB/VDE/VSS and a `control`/`mode` pair appear in the Linux `struct VIDEL` `[SRC]`; exact offsets above `[UNVERIFIED]` — cross-check `atarihw.h` and Hatari `videl.c`.

**Practical advice:** to set a custom video mode, set a stock mode with `VsetMode()`, then save/patch the VIDEL timing registers. Writing the registers in the wrong order or with invalid timings can produce no picture; always restore the saved values on exit. `[KNOWN]`

### 4.2 Sound DMA & crossbar `$FFFF8900` `[UNVERIFIED]` — verify against Hatari `crossbar.c`

| Addr | Size | Use |
|---|---|---|
| `$FFFF8900` | B | Buffer interrupts |
| `$FFFF8901` | B | DMA control (play/record enable, repeat, select record regs) |
| `$FFFF8903/05/07` | B | Frame start address hi/mid/lo |
| `$FFFF8909/0B/0D` | B | Frame address counter |
| `$FFFF890F/11/13` | B | Frame end address |
| `$FFFF8920` | B | Track control |
| `$FFFF8921` | B | Sound mode (rate STE-compat, 8/16 bit, mono/stereo) |
| `$FFFF8930` | W | Crossbar source controller |
| `$FFFF8932` | W | Crossbar destination controller |
| `$FFFF8934` | B | External clock prescaler |
| `$FFFF8935` | B | Internal (25.175 MHz) prescaler |
| `$FFFF8936` | B | Record tracks select |
| `$FFFF8937` | B | CODEC input source |
| `$FFFF8938` | B | ADC input (mic / PSG) |
| `$FFFF8939` | B | Input gain |
| `$FFFF893A` | W | Output attenuation |

### 4.3 DSP host interface `$FFFFA200` `[KNOWN]` (Linux atarihw.h defines a Falcon DSP host-interface struct `[SRC]`)

| Addr | Name | Notes |
|---|---|---|
| `$FFFFA200` | ICR | Interrupt control (RREQ, TREQ, HF0, HF1, INIT) |
| `$FFFFA201` | CVR | Command vector (host command: bit7 HC + vector) |
| `$FFFFA202` | ISR | Status: bit0 RXDF (data ready from DSP), bit1 TXDE (can send), bit3 HF2, bit4 HF3 |
| `$FFFFA203` | IVR | Interrupt vector |
| `$FFFFA205/06/07` | RXH/RXM/RXL / TXH/TXM/TXL | 24-bit data word, high/mid/low bytes |

Polling transfer idioms:
```asm
; send 24-bit word in d0 to DSP
.wait:  btst    #1,$FFFFA202.w      ; TXDE?
        beq.s   .wait
        move.l  d0,$FFFFA204.w      ; writes A205-A207 (top byte at A204 ignored)
; receive
.wr:    btst    #0,$FFFFA202.w      ; RXDF?
        beq.s   .wr
        move.l  $FFFFA204.w,d0
        and.l   #$00FFFFFF,d0
```
Writing a word to `$FFFFA206` transfers 16 bits (mid+low). Host flags: host writes HF0/HF1, DSP writes HF2/HF3. `[SRC]` (host-flag semantics, Linux dsp56k(4))

### 4.4 Other

| Addr | Use | Tag |
|---|---|---|
| `$FFFF8A00` | BLiTTER base (halftone RAM 16 words at start) | `[SRC]` |
| `$FFFFFA01…` | MFP 68901 (odd bytes) | `[KNOWN]` |
| `$FFFFFC00` | IKBD ACIA | `[KNOWN]` |
| `$FFFF8800` | YM2149 PSG select/read, `$FFFF8802` write | `[KNOWN]` |
| `$FFFF8007` | Falcon bus control (CPU/blitter clock, STE bus emulation bits) | `[UNVERIFIED]` |

---

## 5. DSP56001 programming notes

- 24-bit fixed-point DSP, separate P (program), X and Y data spaces; 32K words of external SRAM on the Falcon shared among them. `[SRC]` (32K words) — exact P/X/Y overlap mapping on Falcon `[UNVERIFIED]`, read the 1992 Falcon spec §6 / Atari `DSP.DOC` (TECHPUBS).
- Data to/from the 68030 moves through the host port (§4.3) or via the SSI through the crossbar (DSPXMIT/DSPRECV) for audio streams. `[SRC]`
- Bootstrap: `Dsp_ExecBoot` uploads up to 512 words via the 56001 bootstrap ROM. `[KNOWN]`
- Assemblers: Motorola-syntax `asm56000` (original Atari tool, slow, produces `.CLD` needing conversion to `.LOD`/`.P56`), `QDSP_ASM` (Atari-native, faster), `a56` (portable C), `asm56k` (Falcon-oriented). `[SRC]`
- Output formats: `.LOD` (ASCII, used by `Dsp_LoadProg`), `.P56` (binary words, for `Dsp_ExecProg`). `[SRC]` (P56/CLD mention) / `[KNOWN]` (usage)

---

## 6. Toolchains

| Toolchain | Notes | Tag |
|---|---|---|
| `m68k-atari-mint` (FreeMiNT) | gcc 7.5.0, binutils 2.30, a.out; native builds for 68000/68020-60/ColdFire | `[SRC]` |
| `m68k-atari-mintelf` (FreeMiNT) | gcc 13.4.0, binutils 2.42, ELF → modern gdb support | `[SRC]` |
| Vincent Rivière gcc 4.6.4 | historic reference toolchain, still used by e.g. AGT | `[SRC]` |
| vbcc + vasm + vlink | DHS package for Atari TOS targets; vasm also used by Free Pascal | `[SRC]` |
| Devpac 3 (native) | classic 68k assembler; Falcon assembler libraries target it | `[SRC]` |
| Pure C / AHCC (native) | common native C compilers | `[KNOWN]` |

Compiler flags for Falcon-only code: `-m68030` (and `-m68881` only if an FPU is guaranteed). Link with MiNTLib or libcmini; GEM bindings from gemlib. `[KNOWN]`

Executable: TOS `.PRG`/`.TOS`/`.TTP`; header magic `0x601A`. Set the program-header flags to allow loading into Fast/TT-RAM only if all buffers needing ST-RAM are explicitly allocated with `Mxalloc(…,0)`. `[KNOWN]`

---

## 7. Testing / emulation

- **Hatari**: `hatari --machine falcon --dsp emu --tos tos404.img` (EmuTOS bundled). Falcon mic: `--mic`. Integrated CPU+DSP debugger (`history` shows last CPU/DSP PCs). `[SRC]`
- **EmuTOS** is free but not 100 % TOS 4.0x compatible; test on real TOS 4.04 when possible. `[SRC]`
- Known TOS bug: Falcon TOS 4.00–4.04 contain a BIOS bug that prevents access to extra devices; a patch program exists. `[SRC]` (Compendium)

---

## 8. Common pitfalls

- Using the STE DMA-sound registers on a Falcon without first resetting the crossbar to STE-compatible routing → silence. (`SND2STE.PRG` exists precisely to fix this.) `[SRC]`
- Forgetting `Locksnd`/`Dsp_Lock` → conflicts with other GEM apps under MultiTOS/MiNT. `[SRC]`
- Hard-coding RGB timings and running on VGA (or vice versa) → no sync. Branch on `VgetMonitor()`. `[KNOWN]`
- Screen memory not 4-byte (preferably 256-byte for ST modes) aligned or not in ST-RAM. `[KNOWN]`
- Assuming a 68030 FPU exists (it is optional). `[SRC]`
- Accelerated Falcons (CT60/CT63, 68060) — no 68030 MMU/CACR semantics, different cache behaviour; check `_CPU`. `[KNOWN]`

---

## 9. Minimal C skeleton (TOS, gcc + MiNTLib/libcmini)

```c
#include <osbind.h>
#include <falcon.h>      /* VsetMode, VgetMonitor, sound/DSP bindings (gemlib/mintlib headers) */

int main(void)
{
    long  mch;
    short oldmode, newmode;
    void *oldphys = Physbase(), *oldlog = Logbase();

    /* TODO: read _MCH cookie; abort unless Falcon (0x00030000) */

    oldmode = VsetMode(-1);
    newmode = (VgetMonitor() == 2 /*VGA*/) ? (0x0004 /*16bpp*/ | 0x0010 /*VGA*/ | 0x0100 /*VERTFLAG*/)
                                          : (0x0004 /*16bpp*/ | 0x0020 /*PAL*/);
    long size = VgetSize(newmode);
    char *raw = (char *)Mxalloc(size + 256, 0);     /* ST-RAM */
    char *scr = (char *)(((long)raw + 255) & ~255L);

    VsetScreen(scr, scr, 3, newmode);               /* = Setscreen(...,3,mode) */
    /* ... draw 16-bit pixels into scr ... */
    Cconin();

    VsetScreen(oldlog, oldphys, 3, oldmode);
    Mfree(raw);
    return 0;
}
```
Header and binding names (`falcon.h`, `VsetScreen`) vary between MiNTLib/gemlib/Pure C — `[UNVERIFIED]` for your toolchain; check its `osbind.h`/`falcon.h`.

---

## 10. Glossary

COMBEL – system control chip incl. blitter · VIDEL – video controller · SDMA – sound DMA + crossbar · CODEC – 16-bit ADC/DAC · Crossbar/connection matrix – routes DMA/DSP/ADC/external sources to DMA-record/DSP/DAC/external destinations · SSI – DSP synchronous serial interface · Host port – 68030↔DSP parallel interface · LOD/P56 – DSP program formats · TOS 4.0x – Falcon OS · MultiTOS/MiNT – multitasking kernel.

---

## 11. What is NOT in this file (look elsewhere)

- Full VIDEL timing tables for every monitor/mode → 1992 Falcon spec §4, Hatari `videl.c`, NetBSD `grfabs_fal.c`.
- DSP instruction set → Motorola DSP56000/DSP56001 User's Manual.
- AES/VDI/GEMDOS → tos.hyp / Atari Compendium.

---

## 12. Sources

- tos.hyp (FreeMiNT) — https://freemint.github.io/tos.hyp/en/index.html · XBIOS DSP: https://freemint.github.io/tos.hyp/en/xbios_dsp56001.html · Sound: https://freemint.github.io/tos.hyp/en/xbios_sound.html
- The Atari Compendium (1994, Toad CD image) — https://discmaster.textfiles.com/file/5622/The%20Atari%20Compendium%20(Toad%20Computers)%20(1994).iso/book/html/toc.htm · XBIOS PDF: …/book/pdf/xbios.pdf · Hardware: …/book/pdf/chap5.pdf
- Falcon specification 1992-08-26 — https://mikrosk.github.io/sparrow/falcon_specification_19920826.html · 1991-12-03 PDF: https://mikrosk.github.io/sparrow/falcon_specification_19911203.pdf
- Atari TECHPUBS archive (DSP.DOC, VIDEO.DOC, HWREF.DOC, SDMA.TXT …) — https://mikrosk.github.io/sparrow/techpubs/
- Falcon spec sheet + chip overview — https://mikrosk.github.io/doitarchive/doitf030/0301.htm · DSP & audio system overview — https://mikrosk.github.io/doitarchive/doitf030/090c.htm
- GSXB sound XBIOS docs — https://assemsoft.atari.org/gsxb/gsxbios.txt
- Linux m68k `atarihw.h` (VIDEL struct, palette, blitter, DSP host) — https://mirrors.kernel.org/pub/linux/kernel/people/marcelo/linux-2.4/include/asm-m68k/atarihw.h
- Linux `dsp56k(4)` — https://man7.org/linux/man-pages/man4/dsp56k.4.html
- NetBSD Falcon video — https://ftp.kaist.ac.kr/NetBSD/NetBSD-release-11/src/sys/arch/atari/dev/grfabs_fal.c
- Motorola DSP56000/56001 User's Manual — https://www.nxp.com/docs/en/user-guide/DSP56001UMC.pdf
- Hatari — https://github.com/hatari/hatari · Debugger: https://sources.debian.org/data/main/h/hatari/2.4.1%2Bdfsg-2/doc/debugger.html
- Toolchains — https://www.atari-wiki.com/index.php?title=GCC · https://github.com/freemint/m68k-atari-mint-gcc · https://dhs.nu/vbcc
- DSP assemblers — https://github.com/mikrosk/qdsp · https://github.com/xboxdev/a56
