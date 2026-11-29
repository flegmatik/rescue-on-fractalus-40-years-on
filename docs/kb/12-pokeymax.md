# 12 — PokeyMAX (POKEY replacement: stereo/quad POKEY, SID, PSG, Covox, sample player)

Distilled from the developers guide for core v1.31
(`../_sources/pokeymax_dev_131.txt`), the user guide 1.0
(`../_sources/pokeymax_user_guide_1_0.txt`) and the block diagram
(`../_sources/pokeymax_block.txt`). Everything below is from those sources;
anything marked **AMBIGUOUS** is not settled by them and must be checked on real
hardware (the probe cartridge `vbxe/probe3.s` does that, see the end). The
Altirra emulator does **not** emulate a PokeyMAX (no ID, no config bank, no
sample player); its Covox device is a plain DAC, see [Altirra](#altirra).

Related: [06 — POKEY](06-pokey-audio.md) (the POKEY registers themselves).

## Which chip is where

The hardware (version bought) and the **S1 switch / U1MB line** decide the map.
In **mono mode** (the default as installed in the POKEY socket, "no matter which
version you have purchased"; also S1 OFF) the chip is a single POKEY and
`$D210-$D2FF` are **shadows of POKEY 1**: writing `$D280` writes AUDF1 (offset
`$D280 and $0F` = 0), `$D284`..`$D287` write AUDF3/AUDC3/AUDF4/AUDC4, and reads
return POKEY read registers. So a write to the Covox/sample area is only safe
after the area has been proven to be real.

| Range | Full map | Stereo | Stereo + covox | Quad | Quad + covox |
|---|---|---|---|---|---|
| `$D200-$D20F` | POKEY 1 | POKEY 1 | POKEY 1 | POKEY 1 | POKEY 1 |
| `$D210-$D21F` | POKEY 2 / config | POKEY 2 / config | POKEY 2 / config | POKEY 2 / config | POKEY 2 / config |
| `$D220-$D22F` | POKEY 3 | shadows | shadows | POKEY 3 | POKEY 3 |
| `$D230-$D23F` | POKEY 4 | shadows | shadows | POKEY 4 | POKEY 4 |
| `$D240-$D25F` | SID 1 | shadows | shadows | shadows | shadows |
| `$D260-$D27F` | SID 2 | shadows | shadows | shadows | shadows |
| `$D280-$D283` | COVOX | shadows | COVOX | shadows | COVOX |
| `$D284-$D29F` | SAMPLE | shadows | COVOX/SAMPLE | shadows | COVOX/SAMPLE |
| `$D2A0-$D2AF` | PSG 1 | shadows | shadows of covox | shadows | shadows of covox |
| `$D2B0-$D2BF` | PSG 2 | shadows | | shadows | |
| `$D2C0-$D2FF` | reserved | shadows | | shadows | |

"Shadows" = repeats of POKEY 1, then POKEY 2, POKEY 1, ... (stereo) or POKEY 1-4
(quad). The "Quad with sid" model puts SID at `$D240-$D27F` and shadows
everything from `$D280`. The documented decoding is by chip configuration; the
exact map of one's own device is read from CAPABILITY / RESTRICT (below).

Audio routing: POKEY 1 and 3 to the left channel (and the internal channel that
reaches Atari pin 37), POKEY 2 and 4 to the right. IRQ is connected to POKEY 1
only unless MODE.IRQEna is set. Pots and keyboard exist on POKEY 1 only. SID 1
left, SID 2 right. The Covox / sample channels: channel 1 left, 2 right, 3
right, 4 left (the block diagram says "1 = ch1, ch4" left and "2 = ch2, ch3"
right). Mixer: L = POKEY1+POKEY3+SID1+PSG1+SAMPLE1*128,
R = POKEY2+POKEY4+SID2+PSG2+SAMPLE2*128. In mono mode CH1 and CH3 outputs carry
the left signal.

Core clock is 2 x PHI2 (about 3.6 MHz, PAL/NTSC dependent). PHI2 is the
Atari's bus clock, not the CPU speed of an accelerator: PAL 1,773,447 Hz,
NTSC 1,789,773 Hz (standard Atari values, **not** from the PokeyMAX docs).

## Detection

```
        lda $D20C           ; ID: 1 on a PokeyMAX
        cmp #1              ;   (on a stock POKEY $D20C is an unused register:
        bne nopokeymax      ;    undefined / open bus, normally $FF - AMBIGUOUS
                            ;    whether it can ever read 1 by chance)
        lda #$3F            ; CFGEN: map the configuration bank into $D210-$D21F
        sta $D20C           ;   (writes to the unused POKEY register are harmless)
        lda $D211           ; CAPABILITY
        lda $D210           ; MODE
        lda $D217           ; RESTRICT
        ldx #0              ; VERSION: 8 ASCII chars, index 0-7
:       txa
        sta $D214           ; VERSIONLOC (write)
        lda $D214           ; char (read)
        inx
        cpx #8
        bne :-
        lda #0
        sta $D20C           ; unmap - AMBIGUOUS, see below
```

The guide gives the ID at `$D20C/$D21C`; the probe reads `$D20C`. A robust test
adds a plausibility check on the mapped values (VERSION chars printable ASCII,
CAPABILITY neither 0 nor $FF), since a stray 1 would otherwise be taken for the
ID.

**Unmap (AMBIGUOUS).** The guide only says: writing `$3F` to `$D20C` "maps
configuration into the `$D210-$D21F` memory area"; "other values - `$D210-$D21F`
is unchanged". It does not say whether writing another value *unmaps* (restoring
POKEY 2) or leaves the current mapping unchanged. `probe3` writes `$00` and
shows `$D210`, `$D211` and `$D214` after the write next to the mapped values; if
they differ the area is POKEY 2 / shadows again. The game must not rely on the
unmap without that evidence from the real machine. Config registers are only
needed once at start-up, so mapping and leaving it is an alternative if the
POKEY 2 part is not used (it is not for the sample player: the sample registers
at `$D280+` do not depend on the config mapping).

### Config registers (mapped at `$D210-$D21F`)

Reserved bits must be written as 0 and read as 0.

| Addr | Name | R/W | Bits / values (value in brackets is the register value) | Default |
|---|---|---|---|---|
| `$D210` | MODE | RW | b5 PAL (1 = 5/9 PHI2 for the 1 MHz clock, 0 = NTSC 4/7); b4 MonoDet (when the right channel is silent play left on both); b3 IRQEna (1 = all POKEY IRQs enabled, 0 = POKEY 1 only); b2 ChannelMode (1 = each POKEY channel on its own output); b0 Saturate (1 = POKEY saturation curve, 0 = linear) | 49 ($31) |
| `$D211` | CAPABILITY | RO | b1-0 POKEY count (0 = 1 chip, 1 = 2, 3 = 4); b2 (4) SID (two); b3 (8) PSG (two); b4 (16) COVOX (four 8-bit registers); b5 (32) SAMPLE (block-RAM sample player, up to 64 KiB); b6 (64) FLASH; b7 (128) ROUTING | device specific |
| `$D212` | POSTDIVIDE | RW | per output channel CH0..CH3 (2 bits each from bit 0): 0 = /1, 1 = /2, 2 = /4, 3 = /8 | 160 |
| `$D213` | GTIAEN | RW | b3-b0 mix GTIA into output channel 3..0 | 12 |
| `$D214` | VERSION / VERSIONLOC | R / W | write 0-7 = index; read = that char of the 8-char version string | 0 |
| `$D215` | PSGMODE | RW | b1-0 FREQ (0 = 2 MHz, 1 = 1 MHz, 2 = 1.7 MHz PHI2); b3-2 STEREO (0 mono, 1 Polish, 2 Czech, 3 chip1 L/chip2 R); b4 ENV16; b6-5 VOLP (0 log, 3 linear) | 4 |
| `$D216` | SIDMODE | RW | b0 T1 (0 = 8580, 1 = 6581); b2-1 D1 (0 none, 1 digifix, 2 external); b4 T2; b6-5 D2 | 17 |
| `$D217` | RESTRICT | RW | b1-0 POKEY (0 mono, 1 stereo, 2 quad; unavailable area = POKEY 1); b2 (4) SID on; b3 (8) PSG on; b4 (16) COVOX/SAMPLE on (0 = that area replaced by POKEY 1) | 31 ($1F) |
| `$D218` | ROUTESEL | RW | b2-0 route A, b5-3 route B: 0 POKEY1->L/POKEY2->R, 1 POKEY3/4, 2 SAMPLE L/R, 3 SID L/R, 4 PSG L/R | 0 |
| `$D219` | CHANEN | RW | b0 internal L, b1 internal R, b2 external L, b3 external R, b4 S/PDIF | 31 |
| `$D21A` | reserved | | do not read or write | |
| `$D20C/$D21C` | ID (R) / CONFIG (W) | | read: 1 = PokeyMAX; write `$3F` = map config; other values: "unchanged" (AMBIGUOUS, above) | 1 |
| `$D21B-$D21F` | FLASHOP / FLASHADL / FLASHADH / FLASHDAT | RW | flash access for Retronics firmware updates; do not touch | 0 |

CAPABILITY says what the **device** has; RESTRICT (software, set by the U1MB
plugin) says what is **enabled**. A usable Covox/sample player needs
CAPABILITY.COVOX/SAMPLE and RESTRICT bit 4. In mono hardware mode the map is
POKEY 1 shadows whatever these say (**AMBIGUOUS** whether the config bank can
even be mapped in mono mode): hence the RAM read-back test below.

## COVOX registers `$D280-$D283` (R/W, default 0)

Four unsigned 8-bit volumes for manual (CPU-fed) sample playback: `$D280` ch 1
(left), `$D281` ch 2 (right), `$D282` ch 3 (right), `$D283` ch 4 (left). They are
also updated by DMA from the sample RAM when the sample player is on. Read-back
of a written value proves the area is Covox.

Verified on real hardware (2026-11-14, the user's PokeyMAX v2, probe cart
`vbxe/probe3.s`): read-back works as documented. A read-back of `$E4` (228) on
both test values means the read came from POKEY 1's `POT0` (no paddle connected),
i.e. the Covox area is not decoded: on that machine a wrong signal wire on the
PokeyMAX caused it; once fixed, detection, read-back, Covox and the DMA sample
player all worked.

## SAMPLE player `$D284-$D294`

Block-RAM based, played by DMA: **no CPU feeding, no interrupts needed**. The RAM
is loaded by the CPU (42 KiB or 64 KiB depending on the version); 4 channels,
sample rates up to 48 kHz. Formats: 4-bit signed, **8-bit signed**, 4-bit IMA
ADPCM (about 12-13 bit quality; the guide gives
`sox -t wav some.wav -t ima -e ima-adpcm some.ima trim 0s 16384s`). Address and
length are buffered (applied at the end of the current sample or when the DMA
state changes); period and volume apply immediately. At the end of a sample an
IRQ is raised so the next sample can be queued; **without a new one the previous
sample plays again** (it loops).

| Addr | Name | R/W | Meaning | Default |
|---|---|---|---|---|
| `$D284` | RAMADDRL | RW | sample RAM address low | 0 |
| `$D285` | RAMADDRH | RW | sample RAM address high | 0 |
| `$D286` | RAMDATA | RW | read/write the RAM byte at RAMADDR (no increment) | |
| `$D287` | RAMDATAINC | W | write the byte at RAMADDR, then RAMADDR += 1 | |
| `$D288` | CHANSEL | W | b2-0 = channel 1..4 selected for the registers below | 0 |
| `$D289/$D28A` | SAMADDRL/H | W | sample start address of the selected channel | 0 |
| `$D28B/$D28C` | SAMLENL/H | W | length in samples = L + H*256 + 1 | 0 |
| `$D28D/$D28E` | SAMPERL/H | W | period: sample rate = 2*PHI2 / (L + H*256) | 0 |
| `$D28F` | SAMVOL | W | b5-0 volume 0..63, linear | 0 |
| `$D290` | SAMDMA | W | b3-0 DMA on per channel (1 = ch1, 2 = ch2, 4 = ch3, 8 = ch4) | 0 |
| `$D291` | SAMIRQEN | RW | b3-0 IRQ enable per channel | 0 |
| `$D292` | SAMIRQACT | RW | b3-0 IRQ active per channel (read); write 0 clears | |
| `$D293` | SAMCFG | RW | b3-0 ADPCM per channel; b7-4 8-bit (1) / 4-bit (0) per channel (ch1 = b4) | $F0 |
| `$D294` | SAMREC | RW | b3-0 record mode per channel (records to sample RAM) | 0 |

Rates and periods (2*PHI2/rate, rounded): 8000 Hz = 443 (PAL) / 447 (NTSC);
11025 Hz = 322 / 325. Samples go in at `RAMADDR`; with the 8-bit signed format a
CPU Covox player needs unsigned (add $80).

Playing a sound once (8-bit, channel 1): upload via `RAMDATAINC`, then

```
        lda #1 : sta $D288          ; CHANSEL = channel 1
        lda #<start : sta $D289     ; SAMADDR
        lda #>start : sta $D28A
        lda #<(len-1) : sta $D28B   ; SAMLEN = length - 1
        lda #>(len-1) : sta $D28C
        lda #<period : sta $D28D    ; SAMPER
        lda #>period : sta $D28E
        lda #63 : sta $D28F         ; SAMVOL
        lda #$F0 : sta $D293        ; all channels 8-bit, no ADPCM
        lda #1 : sta $D291          ; (optional) IRQ at the end
        lda #1 : sta $D290          ; SAMDMA: go
        ; ... wait for $D292 bit 0 (or a frame count), then:
        lda #0 : sta $D290          ; DMA off: otherwise it loops
        sta $D291 : sta $D292       ; IRQ off / cleared
```

## Safe test sequence (what `probe3` does)

1. Read `$D20C`; 1 = candidate. Else stop: nothing else is touched.
2. Map config; read CAPABILITY, MODE, RESTRICT, VERSION; unmap; show what
   `$D210/$D211/$D214` read afterwards.
3. Only if CAPABILITY.SAMPLE and RESTRICT bit 4: write a pattern through
   `RAMADDR`/`RAMDATAINC`, read it back through `RAMADDR`/`RAMDATA`, repeat with a
   second pattern through `RAMDATA`. A match proves the sample RAM (POKEY 1
   shadows would return POT/RANDOM values); on a mismatch `$D284-$D287` are
   cleared (they would have been AUDF3/AUDC3/AUDF4/AUDC4).
4. Only if CAPABILITY.COVOX and RESTRICT bit 4 (and step 3 passed when SAMPLE
   exists): write `$55` and `$AA` to `$D280` and read them back.
5. Sounds never write `$D280-$D29F` unless step 3 / 4 passed (the force key C of
   the probe is the only exception, an explicit user action for emulators).

## Altirra

Altirra 4.40 has a "Covox" device (Add device -> Covox) with a base address of
`$D280` or `$D600` and 1 or 4 channels. It is a plain DAC: no ID at `$D20C`, no
config bank, no sample player: the PokeyMAX probe reports "not detected" and the
probe's explicit key C (CPU-fed growl to `$D280`) is the way to test a Covox
there. The portable `Altirra.ini` of this setup already lists
`{"tag":"covox","params":{"base":53888,"channels":4,"size":128}}` (base 53888 =
`$D280`).

## Open questions (to be answered on the real PokeyMAX)

- Does a write of `$00` (or any non-`$3F` value) to `$D20C` restore POKEY 2 at
  `$D210-$D21F`?
- Can a stock POKEY's unused `$D20C` read return 1? (Altirra and typical open bus
  give `$FF`.)
- Is the config bank reachable in mono mode (S1 off)? What do CAPABILITY and
  RESTRICT read there?
- Does SAMIRQACT bit 0 set at the end of a sample when SAMIRQEN is also on (the
  probe falls back to a frame timeout otherwise)?
- Sample RAM size of this device (42 vs 64 KiB): the probe's sounds use 24 KB
  plus 64 bytes of test pattern at `$5E00`.
