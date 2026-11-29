# Atari Jaguar Hardware & Development — Knowledge File for AI Coding Assistants

> **Purpose.** Dense, citation-backed reference for writing Atari Jaguar code (68000 C/asm, GPU/DSP "JRISC" asm, Object Processor lists, Blitter setup). Load this file into context before generating Jaguar code.
>
> **Source tags** (every fact below was taken from one of these; paths are inside `atari-jaguar-dev-docs.zip`):
> - **[SRM]** Software Reference Manual — Tom & Jerry, V10 (S. Moss, 2021, revised from Atari 1995): `02_official_v10_updated_docs/SoftRef_V10.pdf`
> - **[TRM]** Technical Reference Manual V10: `02_official_v10_updated_docs/TechRef_V10.pdf`
> - **[TRM8]** Technical Reference V8 (text): `02_official_v10_updated_docs/Other Documents/TechRef V8/TechRef V8.txt`
> - **[JINC]** Atari `jaguar.inc` equates (1992–95, restored private regs 2020): `04_header_equates/jaguar.inc`
> - **[SDK]** cubanismo/jaguar-sdk: `startup.s`, sample sources, `tools/build/jagdefs.mk`, `madmac.txt`
> - **[inference]** = my own reasoning, not stated in a source. Treat as unverified.
>
> **Conflict rule:** [JINC] equate values > [SRM] prose > anything else. Where sources disagree it is noted inline.

---

## 0. Rules an AI coder must follow (summary of everything below)

1. **Big-endian everything.** Startup writes `$00070007` to `G_END` and `D_END`. [SDK startup.s]
2. **Never touch** MEMCON1/2, CLK1-3, HP, HBB, HBE, HS, HVS, HEQ, VP, VBB, VBE, VS, VEB, VEE. Never write 0 to VMODE. [TRM]
3. **Use Atari's `startup.s` first**, then jump to `_start`. Don't do your own init before it. [SDK startup/readme.txt]
4. **VDE must be `$FFFF`** (hardware bug). **VI must be odd** for non-interlaced. [SRM] [SDK]
5. **CPU ISRs must write INT2** at exit (restores GPU/Blitter bus priority). [SRM]
6. **The Object Processor overwrites object headers** while displaying. **Rebuild/refresh the object list every vertical blank.** [SRM, SDK startup.s `UpdateList`]
7. **OLP is word-swapped** and should be written by the GPU, not the 68000. [SRM]
8. **GPU/DSP `jump`/`jr` only work reliably from internal RAM.** The instruction after a jump always executes (delay slot). [SRM]
9. **Never set** `DMAEN` (G_FLAGS/D_FLAGS bit 15), `BUSHI` (B_CMD bit 29), `BUS_HOG` (G_CTRL/D_CTRL bit 11). Console bugs. [SRM]
10. **68000: never use `clr.l <mem>` or `move.l x,-(An)`** on $F02000–$F07FFF or $F1A000–$F1F000 (word order reverses). [SRM]
11. **Only the GPU stops the GPU; only the DSP stops the DSP.** Ask via semaphore + interrupt. [SRM]
12. **Audio is muted after power-on.** Set bit 8 of `JOYSTICK` ($F14000) to unmute. [TRM]
13. **Do not access $F14800–$F15FFF** (GPIO0/1): it breaks cartridge EEPROM access. [TRM]
14. **DSP external writes must be preceded by a completed external read** (DSP write bug). [SRM]
15. Hazards listed in §11 (divide, write-only destinations, indexed stores, MAC sequences) must be respected in generated JRISC code.

---

## 1. System overview

| Part | Detail | Source |
|---|---|---|
| CPU | Motorola 68000 at ½ the system clock: 13.295453 MHz NTSC / 13.296695 MHz PAL | [TRM] |
| System/video clock | 26.590906 MHz NTSC / 26.593900 MHz PAL. GPU, DSP, OP, Blitter run at this clock. | [TRM] |
| Tom | GPU (32-bit RISC, 4 KB local RAM), Object Processor, Blitter, video timing, memory controller, CLUT, line buffers | [SRM] |
| Jerry | DSP (32-bit RISC, 8 KB local RAM, 2 KB wave ROM), I2S/DACs, two timers, UART, joystick ports, clock dividers | [SRM] |
| Main RAM | 2 MB DRAM, $000000–$1FFFFF (`DRAM`..`ENDRAM`) | [JINC] |
| Bus | 64-bit data / 24-bit address multi-master co-processor bus; 16-bit IO bus for internal registers | [SRM] |
| DRAM page | 2 KB; page-mode access = 2 clocks, RAS (page change) costs 3–7 extra | [SRM] |
| Endianness | Selectable; Jaguar console software uses big-endian (startup sets BIG_IO/BIG_PIX/BIG_INST) | [SRM] [SDK] |

**Bus priority, highest to lowest** [SRM]: 1. daisy-chained external master, 2. refresh, 3. DSP at DMA priority, 4. GPU at DMA priority, 5. Blitter at high priority, 6. **Object Processor**, 7. DSP normal, 8. CPU under interrupt, 9. GPU normal, 10. Blitter normal, 11. CPU.
- No master may run above the OP while it is running. If another master takes the bus between the OP's 2nd and 3rd header phrases, you get horizontal black stripes. That is why DMAEN/BUSHI must stay 0. [SRM]

Terminology: **phrase** = 64 bits (8 bytes), **double-phrase** = 16 bytes, **long** = 32 bits.

---

## 2. Memory map (ROMHI=1, i.e. console configuration) [SRM] [JINC] [TRM]

| Range | Contents |
|---|---|
| $000000–$003FFF | Reserved low DRAM (vectors etc.). `USERRAM` = $4000 |
| $004000–$1FFFFF | User DRAM. `INITSTACK` = $1FFFFC |
| $200000–$7FFFFF | Rest of the DRAM0 ($000000–$3FFFFF) / DRAM1 ($400000–$7FFFFF) decode windows. Console populates only 2 MB (`ENDRAM`=$200000) |
| $800000–$DFFFFF | Cartridge ROM (ROM1), up to 6 MB. **Code starts at $802000**; $800000–$801FFF = $FF in a non-encrypted test cart |
| $E00000–$EFFFFF | Boot ROM (ROM0) |
| $F00000–$F0FFFF | Tom internal registers and RAM |
| $F10000–$F1FFFF | Jerry |

### Tom ($F00000) [JINC] [SRM]
| Address | Name | R/W | Notes |
|---|---|---|---|
| F00000 | MEMCON1 | RW | **DO NOT MODIFY** |
| F00002 | MEMCON2 | RW | **DO NOT MODIFY** |
| F00004 | HC | RW | Horizontal count (test only) |
| F00006 | VC | RW | Vertical count, in half-lines; bit 11 = field. Read for beam sync |
| F00008/0A | LPH/LPV | RO | Light pen |
| F00010–16 | OB0–OB3 | RO | Current object phrase (for GPU-object ISR) |
| F00020 | OLP | WO | Object List Pointer, **word-swapped**, phrase-aligned. Write from GPU |
| F00024 | ODP | | Object data pointer (private) |
| F00026 | OBF | WO | OP flag; any write restarts OP after a GPU object |
| F00028 | VMODE | WO | Video mode (§4) |
| F0002A/2C | BORD1/BORD2 | WO | Border colour (R+G / B) |
| F0002E–36 | HP, HBB, HBE, HS, HVS | WO | **DO NOT MODIFY** |
| F00038/3A | HDB1/HDB2 | WO | Horizontal display begin (OP start, line-buffer swap) |
| F0003C | HDE | WO | Horizontal display end |
| F0003E–44 | VP, VBB, VBE, VS | WO | **DO NOT MODIFY** |
| F00046 | VDB | WO | Vertical display begin (half-line) |
| F00048 | VDE | WO | **Set to $FFFF** (bug) |
| F0004A/4C | VEB/VEE | WO | **DO NOT MODIFY** |
| F0004E | VI | WO | Vertical interrupt half-line (odd when non-interlaced) |
| F00050/52 | PIT0/PIT1 | WO | Tom timer: clk/(PIT0+1)/(PIT1+1); PIT0=0 disables |
| F00054 | HEQ | WO | **DO NOT MODIFY** |
| F00058 | BG | WO | Background CRY colour for line-buffer clear |
| F000E0 | INT1 | RW | CPU interrupt control (§5) |
| F000E2 | INT2 | WO | CPU interrupt resume: write anything at the end of every ISR |
| F00400–7FE | CLUT | RW | 256×16-bit; F00400–5FE reads table A, F00600–7FE table B; writes go to both |
| F00800–D9E | LBUFA | RW | Line buffer A (test) |
| F01000–59E | LBUFB | RW | Line buffer B (test) |
| F01800–D9E | LBUFC | RW | Line buffer currently being written |
| F02100–F0211C | GPU control regs | | §7 |
| F02200–F02298 | Blitter regs | | §9 |
| F03000–F03FFF | G_RAM | RW | GPU local RAM, 4 KB (1K longs) |

**+$8000 alias:** GPU regs/RAM, Blitter regs and line buffers are also at address+$8000 as **32-bit write-only** (fast writes for Blitter/32-bit masters). The 68000 cannot use this alias. The GPU addresses everything directly and cannot use the alias either. [SRM]

**16-bit access to 32-bit internal regs** ($F02000–$F07FFF, $F1A000–$F1F000) goes through a latch. Reading the aligned address returns the high word and latches the low; writing the aligned address latches, and writing +2 commits all 32 bits. **Always access low address then high address.** [SRM]

### Jerry ($F10000) [JINC] [SRM]
| Address | Name | Notes |
|---|---|---|
| F10000/02 | JPIT1/JPIT2 | Timer 1 prescaler/divider (sample rate). Write addresses ≠ read addresses |
| F10004/06 | JPIT3/JPIT4 | Timer 2 prescaler/divider (tempo) |
| F10010–14 | CLK1–CLK3 | **DO NOT MODIFY** |
| F10020 | J_INT (JINTCTRL) | Jerry→CPU interrupt control (§10) |
| F10030 | ASIDATA | UART data |
| F10032 | ASICTRL (W) / ASISTAT (R) | UART control/status |
| F10034 | ASICLK | UART clock divider |
| F14000 | JOYSTICK | RW. Bit 15 = joystick output enable; **bit 8 = audio unmute**; read bit 0 = EEPROM data (random otherwise) |
| F14002 | JOYBUTS / CONFIG | Buttons; `CONFIG & VIDTYPE($10)`: set = NTSC, clear = PAL |
| F14800–F15FFF | GPIO0/1 | EEPROM. **Don't touch** |
| F1A100–F1A120 | DSP control regs | §8 |
| F1A148/4C | L_I2S/R_I2S = LTXD/RTXD = LRXD/RRXD | I2S data |
| F1A148 | **R_DAC** | Right DAC. Swapped on purpose: R_DAC=$F1A148, L_DAC=$F1A14C |
| F1A14C | **L_DAC** | Left DAC |
| F1A150 | SCLK (W) / SSTAT (R) | Serial clock: f = sysclk / (2·(N+1)) |
| F1A154 | SMODE | Serial mode |
| F1B000–F1CFFF | D_RAM | DSP local RAM, 8 KB |
| F1D000–F1DFFF | Wave ROM | 8 tables × 128 entries, signed 16-bit sign-extended to 32 |

Wave ROM tables [JINC]: `ROM_TRI` F1D000, `ROM_SINE` F1D200, `ROM_AMSINE` F1D400, `ROM_12W` F1D600, `ROM_CHIRP16` F1D800, `ROM_NTRI` F1DA00, `ROM_DELTA` F1DC00, `ROM_NOISE` F1DE00.

---

## 3. Boot & startup sequence

The boot ROM initialises VMODE and starts the OP with a list holding only a STOP object, so the PLL can settle (about 1 s). [TRM]

Atari's mandatory `startup.s` (link it **first**; it jumps to `_start`) [SDK]:
```asm
    move.l  #$70007,G_END       ; big-endian GPU
    move.l  #$70007,D_END       ; big-endian DSP
    move.w  #$FFFF,VI           ; disable video ints for now
    move.l  #INITSTACK,a7       ; stack at top of DRAM
    jsr InitVideo               ; compute HDB/HDE/VDB from PAL/NTSC constants, VDE=$FFFF, BG=0, BORD1=0
    jsr InitLister              ; build object list: BRANCH, BRANCH, BITMAP(logo), STOP
    jsr InitVBint               ; LEVEL0($100)=handler; VI=a_vde|1; INT1=C_VIDENA; lower 68k IPL (and.w #$F8FF,sr)
    ; GPU sets OLP (68000 must not): put swapped OLP in olp2set, G_PC=gSetOLP, G_CTRL=RISCGO, wait for GPUGO bit to clear
    move.w  #$6C7,VMODE         ; = PWIDTH4|BGEN|CSYNC|RGB16|VIDEN
    jmp _start
```
Video timing math in `InitVideo` (constants from [JINC]):
```
NTSC: WIDTH=1409 HMID=823 HEIGHT=241 VMID=266     PAL: WIDTH=1381 HMID=843 HEIGHT=287 VMID=322
HDB1 = HDB2 = HMID - WIDTH/2 + 4
HDE  = (WIDTH/2 - 1) | $400
VDB  = VMID - HEIGHT        ; a_vde = VMID + HEIGHT (used for VI and the branch objects)
VDE  = $FFFF
```
With PWIDTH4 (4 video clocks per pixel), the visible width ≈ WIDTH/4 pixels [inference, consistent with startup, which computes the x-centre as `(width/4 - BMP_WIDTH)/2` [SDK]].

Standard VBL handler pattern (from startup `UpdateList`) [SDK]:
```asm
UpdateList:
    move.l a0,-(sp)
    ; ...restore object-list phrases the OP destroyed (DATA/HEIGHT fields)...
    addq.l #1,ticks
    move.w #$101,INT1      ; C_VIDENA | C_VIDCLR: keep enabled, clear pending
    move.w #$0,INT2        ; REQUIRED: restore bus priorities
    move.l (sp)+,a0
    rte
```
To switch to your own display, wait for `ticks` to change (VBL), then replace the handler at `LEVEL0` ($100) and set a new OLP via the GPU. [SDK startup/readme.txt]

---

## 4. Video: VMODE and pixel formats [SRM] [JINC]

| Bit(s) | Equate | Meaning |
|---|---|---|
| 0 | VIDEN | Enable timebase. **Never clear on a console** |
| 1–2 | CRY16=$0, RGB24=$2, DIRECT16=$4, RGB16=$6 | Line-buffer → output mode |
| 3 | GENLOCK | Not supported, write 0 |
| 4 | INCEN | Encrustation (LSB switches external video) |
| 5 | BINC | Local border colour with encrustation |
| 6 | CSYNC | Composite sync |
| 7 | BGEN | Clear line buffer to BG after display (CRY/RGB16 only) |
| 8 | VARMOD | Per-pixel mode: LSB=0 → CRY, LSB=1 → RGB (15-bit) |
| 9–11 | PWIDTH1..8 ($000..$E00) | Pixel width = field+1 video clocks |

Pixel formats (bit 15 → bit 0):
- **CRY16:** `CCCC RRRR YYYYYYYY`. 4-bit "cyan", 4-bit "red" colour coordinates + 8-bit intensity (Y). Converted to RGB by ROM lookup × intensity. Gouraud shading only needs to interpolate Y.
- **RGB16:** `RRRRR BBBBB GGGGGG`. Red 5 bits (15–11), Blue 5 bits (10–6), Green 6 bits (5–0). **Not RGB565 order: blue is in the middle.**
- **RGB24 (line buffer, 32 bits/pixel):** bits 31–24 = Green, 23–16 = Red, 15–8 = unused, 7–0 = Blue. (Object data for 24-bit is DEPTH 5 = 32 bpp.)
- With VARMOD: CRY pixels have LSB=0 (7-bit intensity); RGB pixels have LSB=1 (5-bit green). [SRM]

Line buffers hold 360 × 32 bits each (720 16-bit pixels or 360 24-bit). HDB1/HDB2 let the OP run twice per line for wide modes. [SRM]

---

## 5. 68000 interrupts (INT1/INT2) [SRM] [JINC]

All Tom interrupt sources share the 68000 **level-0 autovector at $100** (`LEVEL0`/`USER0`). INT1 (F000E0):

| Bit | Enable equate | Clear equate | Source |
|---|---|---|---|
| 0 | C_VIDENA $0001 | C_VIDCLR $0100 | Video (line VI) |
| 1 | C_GPUENA $0002 | C_GPUCLR $0200 | GPU (writes CPUINT) |
| 2 | C_OPENA $0004 | C_OPCLR $0400 | OP STOP object (with INT flag) |
| 3 | C_PITENA $0008 | C_PITCLR $0800 | Tom PIT |
| 4 | C_JERENA $0010 | C_JERCLR $1000 | Jerry (edge-triggered; first int on first rising edge after enable) |

Reading INT1 bits 0–4 tells you which are pending. Writing sets enables (bits 0–4) and clears pending (bits 8–12) in one go. **[inference]** The write therefore carries the enables you want to keep, as in Atari's `move.w #$101,INT1` (keep C_VIDENA, clear video). During a CPU interrupt the GPU and Blitter bus priorities drop. **Write INT2 at the end of every ISR.** After that write, no further CPU instructions run until the next interrupt or until the GPU/Blitter operation completes. [SRM]

---

## 6. Object Processor [SRM] [JINC]

The OP walks a linked list of phrase-aligned objects from OLP on every display line between VDB and VDE, rendering into the line buffer. Objects are 2 phrases (bitmap), 3 phrases (scaled bitmap) or 1 phrase (others). **The OP writes back DATA, HEIGHT (and REMAINDER for scaled) as it displays, so the list must be restored each frame.** [SRM]

Alignment: BITOBJ must be on a **16-byte** boundary; SCBITOBJ on a **32-byte** boundary. [SRM]

Object types (bits 0–2): `BITOBJ=0, SCBITOBJ=1, GPUOBJ=2, BRANCHOBJ=3, STOPOBJ=4`. [JINC]

### 6.1 Bitmap object (BITOBJ), phrase 0
| Bits | Field | Notes |
|---|---|---|
| 0–2 | TYPE | 0 |
| 3–13 | YPOS | Top line in **half-lines** (VC units). Even when non-interlaced |
| 14–23 | HEIGHT | Data lines. Decremented and written back. (Scaled objects: use height−1) |
| 24–42 | LINK | Next object address bits 3–21 (phrase address) |
| 43–63 | DATA | Pixel data address bits 3–23 (phrase-aligned). Written back |

### 6.2 Bitmap object, phrase 1
| Bits | Field | Notes |
|---|---|---|
| 0–11 | XPOS | Signed, −2048..2047, in pixels (line-buffer units) |
| 12–14 | DEPTH | 0=1bpp, 1=2, 2=4, 3=8 (CLUT), 4=16 (direct), 5=32 (RGB24 mode only). `O_DEPTHn` = n<<12 |
| 15–17 | PITCH | Phrase step between data phrases; 1 = contiguous; 0 repeats the same phrase. `O_NOGAP`=1<<15 |
| 18–27 | DWIDTH | Data width (line stride) in phrases |
| 28–37 | IWIDTH | Image width in phrases (non-zero; can be used to clip) |
| 38–44 | INDEX | CLUT high bits for 1–4 bpp |
| 45 | REFLECT | Draw right-to-left (`O_REFLECT` = $2000 in the high long) |
| 46 | RMW | Add to line buffer (signed offsets) (`O_RMW` $4000) |
| 47 | TRANS | Colour 0 transparent (`O_TRANS` $8000) |
| 48 | RELEASE | Release the bus between fetches; set for 1–8 bpp (`O_RELEASE` $10000) |
| 49–54 | FIRSTPIX | First pixel to display (clipping) |
| 55–63 | — | 0 |

### 6.3 Scaled bitmap (SCBITOBJ): phrases 0–1 as above with TYPE=1, plus phrase 2
| Bits | Field | Notes |
|---|---|---|
| 0–7 | HSCALE | 3.5 fixed point (pixels written per source pixel) |
| 8–15 | VSCALE | 3.5 fixed point. **> 7.0 fails** |
| 16–23 | REMAINDER | 3.5; initialise = VSCALE |
Scaled objects don't display properly in 24-bit mode, and 24-bit scaled objects distort unless HSCALE = 1.0. [SRM]

### 6.4 Other objects
- **GPUOBJ (2):** bits 3–63 are data, readable via OB0–OB3. Interrupts the GPU (GPU int 3). The OP resumes when someone writes OBF. [SRM]
- **BRANCHOBJ (3):** YPOS bits 3–13, CC bits 14–16, LINK bits 24–42. CC: 0 = branch if YPOS==VC (or YPOS==$7FF), 1 = YPOS > VC (`O_BRGT`), 2 = YPOS < VC (`O_BRLT`), 3 = OP flag set (`O_BROP`), 4 = second half of line (`O_BRHALF`). Not taken → continue at the next phrase. [SRM] [JINC]
- **STOPOBJ (4):** bit 3 = raise CPU interrupt (`O_STOPINTS`), bits 4–63 data. Ends processing for this line. [SRM]

Atari's standard list head: BRANCH(YPOS=vde, CC=BRLT) → STOP and BRANCH(YPOS=vdb, CC=BRGT) → STOP, so nothing is processed outside the display, then the bitmaps, then STOP. [SDK startup.s]

### 6.5 Verified C helpers for building objects
A phrase is stored as two 32-bit longs, **high long first** (big-endian 68k). Checked: these produce bit-identical output to `startup.s` `InitLister` for several test addresses (host compile test).
```c
#include <stdint.h>
typedef struct { uint32_t hi, lo; } jag_phrase;   /* store hi at addr, lo at addr+4 */

/* Bitmap object phrase 0. link/data are byte addresses (phrase-aligned). */
static inline jag_phrase op_bitmap_p0(uint32_t type, uint32_t ypos, uint32_t height,
                                      uint32_t link, uint32_t data) {
    uint32_t l = link >> 3, d = data >> 3; jag_phrase p;
    p.lo = (type & 7) | ((ypos & 0x7FF) << 3) | ((height & 0x3FF) << 14) | ((l & 0xFF) << 24);
    p.hi = ((l >> 8) & 0x7FF) | ((d & 0x1FFFFF) << 11);
    return p;
}
/* Bitmap object phrase 1. flags_hi: OR of O_REFLECT/O_RMW/O_TRANS/O_RELEASE ($2000/$4000/$8000/$10000). */
static inline jag_phrase op_bitmap_p1(int32_t xpos, uint32_t depth, uint32_t pitch,
                                      uint32_t dwidth, uint32_t iwidth, uint32_t index,
                                      uint32_t flags_hi, uint32_t firstpix) {
    jag_phrase p;
    p.lo = ((uint32_t)xpos & 0xFFF) | ((depth & 7) << 12) | ((pitch & 7) << 15)
         | ((dwidth & 0x3FF) << 18) | ((iwidth & 0xF) << 28);
    p.hi = ((iwidth >> 4) & 0x3F) | ((index & 0x7F) << 6) | flags_hi | ((firstpix & 0x3F) << 17);
    return p;
}
/* Scaled object phrase 2 (3.5 fixed point; 1.0 = 0x20). */
static inline jag_phrase op_scaled_p2(uint32_t hscale, uint32_t vscale, uint32_t remainder) {
    jag_phrase p; p.hi = 0;
    p.lo = (hscale & 0xFF) | ((vscale & 0xFF) << 8) | ((remainder & 0xFF) << 16);
    return p;
}
static inline jag_phrase op_branch(uint32_t ypos, uint32_t cc, uint32_t link) {
    uint32_t l = link >> 3; jag_phrase p;
    p.lo = 3 | ((ypos & 0x7FF) << 3) | ((cc & 7) << 14) | ((l & 0xFF) << 24);
    p.hi = (l >> 8) & 0x7FF;
    return p;
}
static inline jag_phrase op_stop(int raise_cpu_int) {
    jag_phrase p = { 0, 4u | (raise_cpu_int ? 8u : 0u) }; return p;
}
/* OLP value must be word-swapped: */
static inline uint32_t olp_value(uint32_t list_addr) { return (list_addr << 16) | (list_addr >> 16); }
```
Line arithmetic for 16 bpp: 4 pixels per phrase, so `iwidth = dwidth = width_px / 4`. 8 bpp: 8 per phrase. 32 bpp: 2 per phrase. [SRM: phrase holds 64/32/16/8/4/2 pixels for 1/2/4/8/16/32 bpp]

### 6.6 OP caveats [SRM]
- **RMW objects:** the last column can be corrupted if another bitmap object follows on the same lines. Workarounds: pad the data with transparent pixels, keep the next object off those lines, or put an always-false branch object after it.
- CLUT writes may be unreliable while an object with RELEASE is in the current list.
- OP throughput: 2 pixels/clock for unscaled ≤16 bpp; 1 pixel/clock for 24 bpp and scaled objects; halved for RMW.

---

## 7. GPU (Tom) [SRM] [JINC]

### 7.1 Control registers
| Addr | Name | R/W | Notes |
|---|---|---|---|
| F02100 | G_FLAGS | RW | Bits 0 Z, 1 C, 2 N, 3 IMASK (write 0 to clear; writing 1 has no effect), 4–8 int enables (`G_CPUENA $10, G_DSPENA $20, G_PITENA $40, G_OPENA $80, G_BLITENA $100`), 9–13 latch clears (`G_CPUCLR $200 … G_BLITCLR $2000`), 14 REGPAGE (bank 1; IMASK forces bank 0), 15 DMAEN (**must be 0**) |
| F02104 | G_MTXC | WO | MMULT width 3–15 (bits 0–3); bit 4 MATCOL |
| F02108 | G_MTXA | WO | Matrix address in local RAM (bits 2–11) |
| F0210C | G_END | WO | BIG_IO/BIG_PIX/BIG_INST; write the same value to both halves → `$00070007` |
| F02110 | G_PC | RW | Write only while stopped; **always write PC before setting GPUGO**. Clearing GPUGO corrupts PC |
| F02114 | G_CTRL | RW | 0 GPUGO, 1 CPUINT (interrupt the 68k), 2 FORCEINT0, 3 SINGLE_STEP (read: SINGLE_STOP), 4 SINGLE_GO, 6–10 int latches (read), 11 BUS_HOG (**0**), 12–15 version |
| F02118 | G_HIDATA | RW | High 32 bits for LOADP/STOREP. **Changed by any external load**, so ISRs doing external loads break LOADP in the main code |
| F0211C | G_REMAIN (R) / G_DIVCTRL (W) | | Divide remainder / bit 0 DIV_OFFSET (16.16 divide) |

GPU interrupts: 0 CPU, 1 Jerry/DSP, 2 timing generator (PIT/video), 3 Object Processor (GPUOBJ), 4 Blitter. [SRM]

### 7.2 Starting GPU code
1. Copy code into G_RAM ($F03000). The Blitter (phrase mode, write to the +$8000 32-bit alias) is fastest. A 68000 `move.l (a0)+,(a1)+` loop also works (Atari samples do it), but **not `clr.l` or `move.l x,-(An)`**. [SRM] [SDK qsound/demo.s]
2. `G_PC = entry`; then `G_CTRL = RISCGO` ($1).
3. To stop: the GPU writes 0 to G_CTRL itself, followed by `nop`s ("two feet on the brake"). External code must not clear GPUGO; signal the GPU instead. [SRM] [SDK]

Assembler: in MadMac/rmac, use `.gpu`/`.dsp` … `.68000`; `.org $F03000` to assemble for the run address; align the section with `.long`/`.phrase` before and after the code. Symbols defined **before** the `.org` give the load address, symbols **after** it give the run address. [SDK madmac.txt]

---

## 8. DSP (Jerry) differences from the GPU [SRM] [TRM8] [JINC]

| Addr | Name | Notes |
|---|---|---|
| F1A100 | D_FLAGS | As G_FLAGS; enables bits 4–8 = CPU, I2S, TIM1, TIM2, EXT0 (`D_CPUENA $10 … D_EXT0ENA $100`); clears 9–13; **bit 16 D_EXT1ENA, bit 17 D_EXT1CLR**; bit 15 DMAEN = 0 |
| F1A104/08 | D_MTXC/D_MTXA | MMULT. **DSP matrix must be in the first 4 KB of DSP RAM** (address lines 2–11 only) |
| F1A10C | D_END | BIG_IO (bit 0), BIG_INST (bit 2) |
| F1A110 | D_PC | Same rules as G_PC |
| F1A114 | D_CTRL | As G_CTRL; latch bits 6–10 + bit 16 (EXT1) |
| F1A118 | D_MOD | Modulo mask for ADDQMOD/SUBQMOD (1 = bit unaffected). `MODMASKn` equates |
| F1A11C | D_REMAIN/D_DIVCTRL | As GPU |
| F1A120 | D_MACHI | Top 8 bits of the 40-bit MAC accumulator after RESMAC (sign-extended) |

- DSP interrupts: 0 CPU, 1 I2S, 2 Timer 1, 3 Timer 2, 4 EXT0, 5 EXT1. [SRM]
- The DSP has a **16-bit external bus** (lower external bandwidth than the GPU). [SRM]
- The DSP instruction set lacks LOADP, STOREP, SAT8, SAT16, SAT24, PACK, UNPACK, and adds SAT16S, SAT32S, ADDQMOD, SUBQMOD, MIRROR. [TRM8]
- DSP RAM is accessible to others only as 16-bit (low address then high), with no +$8000 alias. [SRM]
- **DSP external write bug:** a DSP external store must be preceded by an external load that **completes before** the write starts (make the result of the load used, e.g. `or r2,r2`). The failure is intermittent. [SRM]
```asm
    load  (r1),r2      ; external read
    or    r2,r2        ; force the load to complete
    or    r10,r11
    store r11,(r3)     ; now safe
```

---

## 9. Blitter [SRM] [JINC]

### 9.1 Registers (write B_CMD **last**; data registers only while idle)
| Addr | Name | Notes |
|---|---|---|
| F02200 | A1_BASE | Phrase-aligned window base (A1 = destination by default) |
| F02204 | A1_FLAGS | Pitch 0–1, pixel size 3–5, Z offset 6–8, width 9–14, X add 16–17, Y add 18, X sign 19, Y sign 20 |
| F02208 | A1_CLIP | Height (high word), width (low word), 15-bit each |
| F0220C | A1_PIXEL | Y (high) : X (low), signed 16-bit. Valid X 0–32767, Y 0–4095 |
| F02210/14 | A1_STEP / A1_FSTEP | Outer-loop step (Y:X) int/frac |
| F02218 | A1_FPIXEL | Fractional pointer |
| F0221C/20 | A1_INC / A1_FINC | Inner-loop increment (XADDINC mode) |
| F02224 | A2_BASE | Source by default |
| F02228 | A2_FLAGS | As A1 + bit 15 BLITMASK (AND pointer with A2_MASK) |
| F0222C | A2_MASK | Pattern wrap mask |
| F02230/34 | A2_PIXEL / A2_STEP | |
| F02238 | B_CMD (W) / status (R) | Read bit 0 = **IDLE**, bit 1 = STOPPED (collision) |
| F0223C | B_COUNT | High word = outer (rows), low word = inner (pixels). Atari samples write the literal counts, e.g. `$00C80140` = 200×320. [SDK] The SRM says the range is 1–65536 |
| F02240 | B_SRCD | 64-bit source data / Gouraud intensity fractions |
| F02248 | B_DSTD | 64-bit dest data / background |
| F02250 | B_DSTZ | |
| F02258/60 | B_SRCZ1/B_SRCZ2 | Source Z / computed Z int / frac |
| F02268 | B_PATD | Pattern / computed intensity integer parts |
| F02270/74 | B_IINC / B_ZINC | Gouraud intensity / Z increments |
| F02278 | B_STOP | Collision control: bit 0 RESUME, 1 ABORT, 2 STOPEN |
| F0227C–88 | B_I3..B_I0 | 8.16 intensity per pixel lane |
| F0228C–98 | B_Z3..B_Z0 | 16.16 Z per lane |

### 9.2 Flag equates [JINC]
- Pitch: `PITCH1=0` (contiguous), `PITCH2=1`, `PITCH4=2`, `PITCH3=3` (sic: value 2 → every 4th phrase, 3 → every 3rd).
- Pixel: `PIXEL1 0, PIXEL2 $08, PIXEL4 $10, PIXEL8 $18, PIXEL16 $20, PIXEL32 $28`.
- Width: `WIDn` equates (WID2…WID3584). A 6-bit float: 4-bit exponent + 2-bit mantissa with an implied leading 1. Must be a whole number of phrases. E.g. WID320=$4200, WID256=$4000, WID640=$4A00.
- X add: `XADDPHR 0` (phrase mode), `XADDPIX $10000`, `XADD0 $20000`, `XADDINC $30000`. Y: `YADD0 0`, `YADD1 $40000`. Signs: `XSIGNSUB $80000`, `YSIGNSUB $100000`.

### 9.3 B_CMD bits [JINC] [SRM]
`SRCEN $1, SRCENZ $2, SRCENX $4, DSTEN $8, DSTENZ $10, DSTWRZ $20, CLIP_A1 $40, UPDA1F $100, UPDA1 $200, UPDA2 $400, DSTA2 $800, GOURD $1000, ZBUFF $2000, TOPBEN $4000, TOPNEN $8000, PATDSEL $10000, ADDDSEL $20000, ZMODELT $40000, ZMODEEQ $80000, ZMODEGT $100000, LFU bits 21–24, CMPDST $2000000, BCOMPEN $4000000, DCOMPEN $8000000, BKGWREN $10000000, BUSHI $20000000 (never), SRCSHADE $40000000`.

LFU (bits 21–24): `LFU_CLEAR 0, LFU_REPLACE/LFU_S $01800000 (=$C<<21), LFU_XOR $00C00000, LFU_D $01400000, LFU_ONE $01E00000, LFU_SORD $01C00000, LFU_SAD $01000000, LFU_NOTS $00600000, LFU_NOTD $00A00000`, etc.

Rules [SRM]:
- DSTEN (read destination) is required for pixel sizes < 8 bits and whenever writes may be inhibited (Z buffer, bit-to-pixel expansion).
- In phrase mode the source is auto-aligned to the destination only for ≥ 8 bpp. Set **SRCENX** when the source isn't phrase-aligned to the destination.
- After a phrase-mode inner loop, X points at the start of the first phrase *not* written, so compute STEP accordingly.
- Z-buffer and Gouraud only work in 16 bpp. ADDDSEL only works at 16 bpp. Data comparator only at 8/16 bpp.

### 9.4 Recipe: rectangle copy, 16 bpp, pixel mode (verbatim Atari sample) [SDK qsound/demo.s]
```asm
    move.l  #PITCH1|PIXEL16|WID320|XADDPIX,d0
    move.l  d0,A1_FLAGS
    move.l  d0,A2_FLAGS
    move.l  #dest,A1_BASE
    move.l  #src,A2_BASE
    move.l  #0,A1_PIXEL
    move.l  #0,A2_PIXEL
    move.l  #$0001fec0,A1_STEP      ; y=+1, x=-320
    move.l  #$0001fec0,A2_STEP
    move.l  #0,A1_FSTEP
    move.l  #0,A1_FPIXEL
    move.l  #0,A1_CLIP
    move.l  #$00c80140,B_COUNT      ; 200 rows x 320 px
    move.l  #SRCEN|UPDA1|UPDA2|LFU_REPLACE,B_CMD   ; LFU_REPLACE = $c<<21
```
Before the next blit, wait until `B_CMD & 1` (IDLE) is set. [SRM: bit 0 = idle and last bus transaction complete]

Block move (1-D) [SRM]: A2_BASE = source, A1_BASE = destination (round down to a phrase and put the offset in X), Y = 0, inner count = length in pixels, outer = 1, both flags XADDPHR (phrase mode), `B_CMD = SRCEN|LFU_REPLACE` (+ SRCENX if the source isn't phrase-aligned).

### 9.5 Blitter bugs [SRM]
- **Unaligned 2 bpp blits are unreliable.** Use 1 bpp instead.
- **Y add bits:** A2's Y-add bit is ignored and A1's affects both. Use the same Y mode on both or don't use it.
- **A1_CLIP:** if the clip X isn't on a phrase boundary, right-side clipping happens even without CLIP_A1. Set A1_CLIP = 0 when not clipping; with DSTA2 use an even-phrase-width source.
- **SRCSHADE only works with GOURZ set** (GOURZ appears in the SRM text but has **no equate in jaguar.inc**; the SRM lists bit 13 as ZBUFF). **[inference]** GOURZ probably = ZBUFF ($2000); verify before relying on it.
- BUSHI must be 0.

---

## 10. Jerry peripherals [SRM] [JINC] [TRM]

**Timers:** f = sysclk / (prescaler+1) / (divider+1). Timer 1 is meant for the sample rate, Timer 2 for tempo. Writing presets the counters. They can interrupt the DSP (D_TIM1ENA/D_TIM2ENA) or the CPU via J_INT.

**J_INT ($F10020)**, Jerry → 68k (through Tom C_JERENA): enables `J_EXTENA 1, J_DSPENA 2, J_TIM1ENA 4, J_TIM2ENA 8, J_ASYNENA $10, J_SYNENA $20`; clears = enable<<8.

**I2S / DACs:** SCLK sets the serial clock; SMODE bits: 0 INTERNAL (drive clock/word strobe), 2 WSEN, 3 RISING int, 4 FALLING int, 5 EVERYWORD. Write samples to `L_DAC` ($F1A14C) / `R_DAC` ($F1A148), 16-bit (note the swap). Unmute with JOYSTICK bit 8.

**UART** (ComLynx/MIDI): baud = sysclk / (ASICLK+1) / 16. Status bits: 7 RBF, 8 TBE, 9 PE, 10 FE, 11 OE, 13 SERIN, 15 ERR. Use U_CLRERR only when the input is idle, or the UART locks up. [JINC]
**UART bug:** a start bit at a certain phase can shift the data left. Precede packets with a dummy byte with the MSB set (e.g. $80) and discard it on receive; keep bytes back-to-back (re-send the dummy after gaps > 2 bit times). [SRM]

**Joypad** (read via JOYSTICK/JOYBUTS, longword format `xxApxxBx RLDU147* xxCxxxox 2580369#`) bit numbers [JINC]: `JOY_UP 20, JOY_DOWN 21, JOY_LEFT 22, JOY_RIGHT 23, FIRE_A 29, FIRE_B 25, FIRE_C 13, OPTION 9, PAUSE 28, KEY_STAR 16, KEY_7 17, KEY_4 18, KEY_1 19, KEY_0 4, KEY_8 5, KEY_5 6, KEY_2 7, KEY_HASH 0, KEY_9 1, KEY_6 2, KEY_3 3`; ProController `SHIFT_L 18, SHIFT_R 2, FIRE_Z 17, FIRE_Y 5, FIRE_X 1`. Masks `ANY_JOY $00F00000, ANY_FIRE $32002200, ANY_KEY $000F00FF`. The row-scanning read routine itself is in the SDK samples (`joypad.inc`, sample sources). It isn't reproduced here; copy it from the SDK rather than guessing. Per [JINC], these bit numbers apply to the longword *as assembled by Atari's read loop* (`JOYTEST\JT_LOOP.S`), not to a single raw register read.

**EEPROM (cart save, 128 bytes typical):** use only Atari's routines (SDK EEPROM source). Read bit 0 of JOYSTICK = EEPROM data. Never touch $F14800–$F15FFF otherwise. [TRM]

---

## 11. JRISC (GPU/DSP) instruction set [SRM] [TRM8]

Format: 16-bit `opcode(6) | reg1/src(5) | reg2/dst(5)`. Syntax `OP src,dst`. 32 registers visible (two banks of 32). **MOVEI** is followed by a 32-bit immediate (low word first in the stream; the assembler handles this).

| Op | Mnemonic | Notes / flags |
|---|---|---|
| 0 | ADD Rs,Rd | ZNC |
| 1 | ADDC Rs,Rd | +carry |
| 2 | ADDQ #1..32,Rd | |
| 3 | ADDQT #1..32,Rd | flags unaffected |
| 4 | SUB Rs,Rd | Rd−Rs; C = borrow |
| 5 | SUBC | |
| 6 | SUBQ #1..32,Rd | |
| 7 | SUBQT | flags unaffected |
| 8 | NEG Rd | $80000000 can't be negated |
| 9 | AND | C undefined |
| 10 | OR | |
| 11 | XOR | |
| 12 | NOT Rd | (V10 text misprints it as "NOR") |
| 13 | BTST #0..31,Rd | Z = bit clear |
| 14 | BSET #n,Rd | |
| 15 | BCLR #n,Rd | |
| 16 | MULT Rs,Rd | unsigned 16×16 → 32 |
| 17 | IMULT | signed 16×16 |
| 18 | IMULTN | no write-back; starts a MAC group |
| 19 | RESMAC Rd | write the MAC result |
| 20 | IMACN | multiply-accumulate, no write-back |
| 21 | DIV Rs,Rd | Rd = Rd/Rs unsigned; 16 ticks (result at cycle 18); flags unaffected |
| 22 | ABS Rd | $80000000 is left unchanged |
| 23 | SH Rs,Rd | positive = right; ±32+ → 0 |
| 24 | SHLQ #1..32,Rd | |
| 25 | SHRQ #1..32,Rd | |
| 26 | SHA Rs,Rd | arithmetic |
| 27 | SHARQ #n,Rd | |
| 28 | ROR Rs,Rd | |
| 29 | RORQ #1..32,Rd | |
| 30 | CMP Rs,Rd | flags of Rd−Rs |
| 31 | CMPQ #−16..15,Rd | |
| 32 | GPU: SAT8 Rd / DSP: SUBQMOD #n,Rd | |
| 33 | GPU: SAT16 Rd / DSP: SAT16S Rd | (V10 SRM wrongly labels SAT16S "GPU only"; [TRM8] says DSP) |
| 34 | MOVE Rs,Rd | |
| 35 | MOVEQ #0..31,Rd | |
| 36 | MOVETA Rs,Rd | to the alternate bank |
| 37 | MOVEFA Rs,Rd | from the alternate bank |
| 38 | MOVEI #imm32,Rd | atomic; **never in a jump delay slot** |
| 39 | LOADB (Rs),Rd | external only; internal RAM does 32-bit |
| 40 | LOADW (Rs),Rd | external only |
| 41 | LOAD (Rs),Rd | long-aligned |
| 42 | GPU: LOADP (Rs),Rd / DSP: SAT32S Rd | LOADP high half → G_HIDATA |
| 43 | LOAD (R14+n),Rd | n = 1..32 **long words** |
| 44 | LOAD (R15+n),Rd | |
| 45 | STOREB Rd,(Rs) | external only |
| 46 | STOREW Rd,(Rs) | |
| 47 | STORE Rd,(Rs) | |
| 48 | GPU: STOREP Rd,(Rs) / DSP: MIRROR Rd | |
| 49 | STORE Rd,(R14+n) | |
| 50 | STORE Rd,(R15+n) | |
| 51 | MOVE PC,Rd | |
| 52 | JUMP cc,(Rs) | delay slot |
| 53 | JR cc,±disp | disp −16..+15 words from the next instruction; delay slot |
| 54 | MMULT Rs,Rd | systolic matrix multiply |
| 55 | MTOI Rs,Rd | IEEE mantissa → integer |
| 56 | NORMI Rs,Rd | normalisation shift count |
| 57 | NOP | |
| 58 | LOAD (R14+Rs),Rd | byte offset in a register |
| 59 | LOAD (R15+Rs),Rd | |
| 60 | STORE Rd,(R14+Rs) | |
| 61 | STORE Rd,(R15+Rs) | |
| 62 | GPU: SAT24 Rd | |
| 63 | GPU: PACK/UNPACK Rd (reg1 field 0/1) / DSP: ADDQMOD #n,Rd | |

**Indexed offset caveat:** the SRM says the `(R14+n)` immediate is in **long words** ("divide label arithmetic by four"). How rmac/MadMac expect the source operand written (bytes vs longs) is **not verified here**. Check the assembler docs or disassemble before relying on it.

**Condition codes** (5-bit field; all set conditions are ANDed) [SRM] [SDK madmac]: bit 0 = Z clear, bit 1 = Z set, bit 2 = selected flag clear, bit 3 = selected flag set, bit 4 = select N (1) or C (0).
MadMac built-ins: `T %00000, NE %00001, EQ %00010, CC %00100, HI %00101 (C clear & Z clear), CS %01000, PL %10100, MI %11000`. `%11111` = never. Define more with `.CCDEF`.

### 11.1 Pipeline rules & hardware bugs (must be encoded in generated code) [SRM]
1. **Delay slot:** the instruction after JUMP/JR always executes. Use `nop` or a useful instruction. MadMac `.jpad` auto-inserts NOPs.
2. **Illegal combos:** MOVEI after a jump; two jumps in a row; `MOVE PC,Rn` right after a jump; IMULTN followed by anything but IMACN; IMACN followed by anything but IMACN/RESMAC; LOAD/STORE immediately before MMULT.
3. **Jumps only from internal RAM** (code in DRAM must contain no JUMP/JR, like startup's `gSetOLP`).
4. **Scoreboard doesn't protect indexed-store data.** After a long-latency op (DIV, external LOAD) whose result is stored with `store Rn,(R14/R15+…)`, insert a read of it first:
   ```asm
   div   r0,r3
   or    r3,r3          ; force completion  (SRM example writes "or r0,r3"; intent is to read r3)
   store r3,(r14+6)
   ```
   [inference] The SRM's literal fix `or r0,r3` would *modify* r3. `or r3,r3` reads r3 without changing it, which is the documented intent.
5. **Write-only destinations aren't scoreboarded** (MOVE, MOVEQ, MOVEI, MOVEFA/TA, LOAD*, MTOI, NORMI, RESMAC). If a DIV/LOAD or any ALU op targets Rn and a later write-only op targets the same Rn with no read of Rn in between, Rn can be corrupted. Insert `or Rn,Rn` before the write-only instruction.
6. **Back-to-back divides:** if a second DIV within 16 cycles uses the first quotient, the result is wrong. Read the quotient first (`or r1,r1`) or space them > 16 cycles.
7. **Flags register writes** (STORE to G_FLAGS/D_FLAGS) take effect after 2 instructions (4 after an indexed store). Don't depend on them immediately.
8. MAC groups (IMULTN … IMACN … RESMAC) are atomic with the following instruction. Don't break them up.
9. **No DMA:** DMAEN = 0 always.

### 11.2 Interrupt service on GPU/DSP [SRM]
- Vector = local RAM base + **16 bytes × interrupt number** (GPU: $F03000 + $10·n; DSP: $F1B000 + $10·n).
- On entry IMASK is set and bank 0 is forced. **R31 = interrupt stack pointer; R30 is corrupted by the hardware.** Don't use R30/R31 for anything else while interrupts are enabled. The word at (R31) is the address of the last executed instruction; **add 2** to return.
- The cause must be determined from the vector used, not the flags.
- Canonical ISR (GPU int 2), verbatim [SRM]:
```asm
int_serv:
    movei  #G_FLAGS,r30
    load   (r30),r29
    bclr   #3,r29          ; clear IMASK
    bset   #11,r29         ; clear int-2 latch (latch clears are bits 9+n)
    load   (r31),r28       ; return address - 2
    addq   #2,r28
    addq   #4,r31          ; pop
    jump   (r28)
    store  r29,(r30)       ; delay slot: restore flags -> ints re-enabled after the jump
```
Reserve R28/R29 (or any two bank-0 registers) for ISRs. For an OP (GPUOBJ) interrupt: read OB0–OB3 if needed, then write OBF as soon as possible to restart the OP.

### 11.3 Performance rules [SRM]
- Peak 1 instruction/clock. Reading the previous instruction's result costs 1 wait state, so **interleave independent computations** (an SRM example drops 10 ticks to 6).
- Up to 1 internal or 2 external loads/stores can be pending without stalling. A jump costs 3 ticks from internal RAM.
- Phrase LOADP/STOREP (GPU) is the fastest block transfer for the GPU. For bulk moves use the Blitter.

---

## 12. Toolchain (cubanismo/jaguar-sdk) [SDK]

- Assembler/linker: **rmac / rln** (modern replacements for Atari's MadMac `mac` / `aln`). Flags from `jagdefs.mk`: `rmac -fb -g2 -rd +o0 +o1 +o2`; `rln -e -l -g2 -rd -a 4000 x x` (text at $4000, data/BSS follow). Output: **.cof** (COFF, `-e`).
- **Always assemble with `-fb`** (BSD objects). They support MOVEI relocation, which DRI format doesn't. [madmac.txt]
- 68000 C: `m68k-aout-gcc -O2 -DJAGUAR -I$(JAGSDK)/jaguar/include`.
- GPU/DSP C (legacy): Atari/Brainstorm gcc 2.6.3 `gcc263 -b agpu -O2 -fomit-frame-pointer` (+`-mDSP`). Most real code uses hand-written asm.
- Project Makefile skeleton:
```make
include $(JAGSDK)/tools/build/jagdefs.mk
OBJS = startup.o main.o
PROGS = game.cof
game.cof: $(OBJS)
	$(LINK) $(LINKFLAGS) -o $@ $(OBJS)
include $(JAGSDK)/tools/build/jagrules.mk
```
- Setup: `git clone --recurse-submodules https://github.com/cubanismo/jaguar-sdk && ./maketools.sh && . env.sh`, or `docker pull cubanismo/jaguar-sdk`.
- Run: `virtual-jaguar game.cof` (emulator), `jcp game.cof` (Skunkboard), `lo_inp -8 game.cof` (BJL). Note: Atari's 3D demo doesn't run on Virtual Jaguar. [SDK, sjc/jag3d README]
- MadMac/rmac GPU/DSP directives: `.gpu`, `.dsp`, `.68000`, `.org`, `.long`/`.phrase`/`.dphrase` (align the current section), `.jpad`/`.nojpad`, `.equr` (name a register: `ClipW .equr r18`), `.equrundef`, `.ccdef`/`.ccundef`, `.incbin`, `.dc.i` (word-swapped long, like MOVEI), `.noclear` (forbid `clr.l mem`, **recommended**). In 68000 mode, use D0–D7/A0–A7 (not R0–R15). `.text/.data/.bss` are forbidden inside `.gpu/.dsp`.

---

## 13. Cartridge [TRM]
- ROM1 at $800000, up to 6 MB, 8/16/32-bit wide. **Program code starts at $802000** in both encrypted and non-encrypted carts. In a non-encrypted test cart, $800000–$801FFF = $FF. **[inference]** A retail console expects the encrypted form, so unencrypted homebrew runs via a dev console, flash cart or BJL/Skunkboard. The encryption check isn't documented in these files.
- Atari 4-chip 32-bit EPROM blanks: U4 = d24–31 at $800000, U3 = d16–23 at +1, U2 = d8–15 at +2, U1 = d0–7 at +3 (stride 4).

---

## 14. Where to look for more (paths in the archive)
| Topic | File |
|---|---|
| Everything Tom/Jerry (text-searchable) | `02_official_v10_updated_docs/SoftRef_V10.pdf` |
| Console notes, clocks, connectors, controllers, cartridges | `02_.../TechRef_V10.pdf`, `01_.../04 - Technical Reference.pdf` |
| Atari's original bug list (scanned) | `01_official_atari_devkit_manual_scanned/05 - Hardware Bugs & Warnings.pdf` |
| CD-ROM BIOS & format | `02_.../CD-ROM.pdf`, `01_.../06 - Jaguar CD-ROM.pdf`, `04_header_equates/cd.inc` |
| Equates | `04_header_equates/jaguar.inc`, `jaguar.h` (C), `blit.inc`, `gpu.inc`, `dsp.inc`, `joypad.inc` |
| Assembler / linker / debugger | `03_sdk_text_docs_technotes_devnews/madmac.txt`, `aln.txt`, `db.txt`, `rdbjag.txt` |
| Tech notes & 1995 DevNews | `03_.../technote.s/jdev000*.txt`, `03_.../devnews/*.txt` |
| Libraries (sound, 3D, Cinepak, JPEG) | `01_.../10 - Libraries.pdf`, `11 - QSound`, `12 - Cinepak` |
| Sample code | github.com/cubanismo/jaguar-sdk (`jaguar/source/*`, `jaguar/examples/jaghello`), github.com/jaguar64/samples |

## 15. Known gaps in this file (don't fabricate these. Look them up.)
- CD-ROM BIOS API and Jaguar CD boot specifics (see the CD-ROM PDFs).
- The exact joypad row-scan read routine (copy from the SDK).
- EEPROM protocol (use Atari's routines).
- Cartridge header/encryption details and boot ROM behaviour beyond what's above.
- The full list from the scanned "05 - Hardware Bugs & Warnings.pdf" (most of its items were merged into SRM V10 and are reflected above, but it wasn't machine-readable here).
- How rmac encodes `(R14+n)` offsets (bytes vs longs).
