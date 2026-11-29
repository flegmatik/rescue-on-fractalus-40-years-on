# Rescue on Fractalus! — Forty Years On

A fan enhancement of the Atari 8-bit game *Rescue on Fractalus!* (Lucasfilm
Games, 1985) for one specific upgraded machine: an **Atari 130XE** with an
**Antonia 2** (W65C816 at 14 MHz) and a **VBXE FX 1.27** video board, with an
optional **PokeyMAX**. It runs from a cartridge device or boots from a
**FujiNet**.

The original game's code still runs the simulation; this project adds a 2x
renderer, a new cockpit, new screens, music, sound and saving around it, and
speeds the game up with native 65C816 code.

This is an unofficial, non-commercial project. It is not affiliated with or
endorsed by the rights holders of *Rescue on Fractalus!*. **No file of the
original game is in this repository**, and none is distributed by this
project (see [Building](#building) and [NOTICE](NOTICE)).

## Screenshots

Screenshots of this enhancement of the Lucasfilm game, captured in Altirra
(PAL, VBXE, 65C816 at 14 MHz). They are included for illustration only; this
project's licenses cover only its own parts (see [Licenses](#licenses)).

![The launch bay](docs/screenshots/hangar.png)

*The launch bay before take-off: the 2x bay door with the level number, the
canopy arcs and the redesigned cockpit with its dashboard.*

![In flight](docs/screenshots/flight.png)

*In flight: the 2x landscape with the sky gradient and distance haze, the HUD
(compass, SPD / GND, score), a pilot's green light on the terrain, and the
live instruments (AH, A / E tapes, LR scope with the pilot at range 3).*

![The alien attack](docs/screenshots/alien.png)

*The alien attack at 1x1 pixels, its eyes glowing, its fist cracking the
glass; the cockpit lamps, AH and tapes stay live.*

## What has changed compared with the original

**Speed**
- Runs on the 65C816 at 14 MHz. The game's simulation stays in its VBI and
  ticks at 25 Hz, so the game plays at its original speed.
- The renderer draws frames as fast as they finish (unlocked frame rate):
  about 41-50 frames per second in flight on the real machine, 48-50 most of
  the time. `make car UNLOCK=0` builds the steady 25 Hz version instead.
- Speed-ups: native 65C816 code for the game's scene setup and projection
  divide, generated ridge-drawing code, landscape colours from tables, the
  sky drawn by the VBXE blitter one column at a time, and a deferred flip
  (the VBI shows the finished frame).

**Graphics (VBXE overlay)**
- 2x landscape renderer (336 pixels wide, 8 bpp) using the game's own terrain,
  plus a sky gradient and distance haze.
- A new cockpit in every phase:
  - a dashboard with a notification monitor and a targeting monitor
    (A/E tapes, scope, turret lock meter);
  - a rounded artificial horizon, a long-range scanner fan, a throttle stick
    and L / S / A buttons;
  - an energy bar;
  - a boxless HUD with a heading tape, the score as overlay text, and the
    speed and altitude ladders.
- Full-height view up to the top of the screen, canopy arcs instead of the
  window pillars, and window triangles that show the ridges, sky and objects.
- 2x launch bay with the full-height hangar door and its opening, the launch
  tube, the star field, the planet approach, docking, and the level change on
  the door.
- 2x rescue scene:
  - the walking pilot with a close-up window, and the door camera (knocking,
    and the pilot's fate if the door stays shut or the systems come on);
  - the alien's attack at 1x1 pixels with glowing eyes and shattering glass;
  - the saucer.
- The score stays visible on the HUD with the systems off.

**New screens**
- A hardware check at boot: a short summary of what was found (VBXE core,
  Antonia, POKEYs, PokeyMAX / Covox) and a stop screen that names anything
  missing.
- A boot intro: the "EtherCorps Home Front Network" briefing, revealed line by
  line like a teletype, with its own drum music; it waits for START, fire or
  a key.
- A redrawn title screen in the bold cockpit font, with live values (starting
  and ranking level, last and high score) and the version number.
- A Hall of Fame (top 10) seeded with the community records.
- A credits page.
- An idle rotation: hangar 15 s, title 10 s, Hall of Fame 10 s, credits 10 s,
  with fades.
- Name entry for a new high score after a game over.
- An options page on OPTION, from every phase of the game:
  - music mode: AUTO / COVOX / STEREO / MONO / ORIGINAL / OFF;
  - POKEY and Covox volume, and the Covox address;
  - the sound hardware found;
  - SAVE to the scores disk.
- HELP starts the demo droid; any key ends it.

**Sound**
- New title music converted from MOD files: single POKEY, stereo POKEY, or
  POKEY plus Covox drums on a PokeyMAX. It plays through the idle rotation.
- Briefing music for the boot intro (POKEY or Covox drums) and a new game-over
  tune (single or stereo POKEY).
- Covox creature sounds in the rescue scene. Between Covox sounds the Covox
  channels rest at 0 (on a PokeyMAX a resting midpoint clipped the game's
  POKEY sound).
- The game's own sound effects are unchanged.

**Saving (scores file)**
- The options and the Hall of Fame are kept in one file, `RFSCORES.DAT`
  (187 bytes), on a single-density DOS 2 disk in **D1:** or **D2:** (the
  FujiNet boot uses D2: as its data disk). The cart finds the file at boot
  and loads the saved options and table.
- A new high score is written to the file right after its name is entered
  (RETURN); the options are written with SAVE on the options page.
- Only that file's own sectors are rewritten. The directory and the VTOC are
  never touched, a disk without the file is never written ("NO SCORES FILE"),
  and a damaged file is rewritten whole.
- The disk is reached with the project's own SIO code, which also works with
  the game running. See [Creating a scores disk](#creating-a-scores-disk).

**Delivery**
- One self-contained 1 MB cartridge image (AtariMax 1 MB, CAR type 75) with
  LZ4-packed payloads; it unpacks in about 1.1 s.
- Or a FujiNet loader disk (double density): booted from a FujiNet as D1:, it
  loads the same game at high SIO speed, no cartridge needed.

## Hardware

The game is built for one machine only:

- an **Atari 130XE** with an **Antonia 2** accelerator (XLOS816A firmware,
  W65C816 at 14 MHz, 1088K RAMBO banked memory, 16 MB linear memory);
- a **VBXE** (VideoBoard XE) with the **FX core 1.27** at `$D600`;
- a cartridge device that runs AtariMax 1 MB `.car` images, **or** a
  **FujiNet** that boots the loader disk;
- optional: a **PokeyMAX** (stereo POKEY, Covox), and a scores disk in D1: or
  D2: (a mounted ATR on the SIO bus, the FujiNet, or a real drive).

The boot screen checks the hardware and stops with a message if the VBXE FX
core or the high RAM is missing.

**Tested setups**

- The real machine above (PAL), with a SUBCART and its SIO cable as the
  cartridge device, a PokeyMAX, and a FujiNet (HSIO index 6 and 9 work; 3
  does not).
- Altirra 4.40 (VBXE FX 1.26, 65C816 at 14 MHz, PAL and NTSC). NTSC was
  tested in Altirra only; a real NTSC machine has not been tried yet.

Never change the emulated CPU speed: the game is built for 14 MHz.

## Building

### What the build needs from you

This repository holds only this project's own files. The build also reads
four files derived from the original game, which are **not included and not
distributed** by this project:

| File | What it is |
|---|---|
| `analysis/flying.altstat2` | an Altirra save state of the game in flight |
| `vbxe/build/side/rfgame.64k` | the game's program image |
| `vbxe/build/side/rfdisk.bin` | the game's RAM disk (part 1) |
| `vbxe/build/side/rfdisk2.bin` | the game's RAM disk (part 2) |

This repository has **no tool that makes them** from a disk image of the
original game. Without them `make car` and `make fuji` stop at the first step
(`FileNotFoundError: ... '../analysis/flying.altstat2'`) and build nothing.
`make scores` (a fresh scores disk) needs no game data.

### Why there are no ready-made cartridge images here

The cartridge image and the FujiNet loader disk contain the original game's
program and data. They are therefore not published in this repository.

### Tools

| Tool | Used for | Tested version |
|---|---|---|
| GNU make 4.3+, a POSIX shell | the build | – |
| cc65 (`ca65`, `ld65`) | 65816 assembly (`--cpu 65816`) | V2.19 |
| Python 3 | every generator script (standard library only) | 3.14 |
| ffmpeg | decoding the alien's source videos | n9.0.2 |
| ImageMagick (`magick`) | palette quantisation of the alien frames | 7.1.2 |
| Chromium (headless) | the manual PDF only (`tools/mkmanual.sh`) | – |
| Altirra (optional, under Wine) | running and testing the cart | 4.40 |

### Build

With the four game-data files in place:

```sh
cd vbxe
make car                         # -> build/rfgame.car (1 MB, CAR type 75, AtariMax 1 MB)
make fuji                        # -> build/rffuji.atr (the FujiNet loader disk, optional)
make scores                      # -> build/rfscores.atr (a fresh scores disk, no game data needed)
```

The first build takes a few minutes (it converts the alien videos and the
music). The title shows the version from the file [`VERSION`](VERSION).

The music comes from the MOD files in `analysis/music/user/` (title: 4
channels = single POKEY, 8 = stereo, 12 = POKEY + Covox), the briefing drums
in `analysis/music/user/briefing/` and the game-over tune in
`analysis/music/death/`. `make MONO_MOD= STEREO_MOD= COVOX_MOD=` and `make
BRIEF_PK_MOD= BRIEF_CX_MOD=` name them explicitly.

**Bit-identical builds:** a fresh build reproduces the release images
exactly; compare your `build/rfgame.car` and `build/rffuji.atr` with the md5s
in [Releases](#releases). For v0.4 the fresh scores disk
`build/rfscores.atr` is `c285d2da6d5cf2a025a518ac6a52e98a`.

Never run `make clean` or `make -B`: `vbxe/build/side/` holds the game
payload, and `make clean` deletes it. Do not pass `STATE=...` either.

### Running

- **Real machine:** put `vbxe/build/rfgame.car` on the cartridge device and
  start it. Optionally mount a scores disk as D1: (on a SUBCART: with the SIO
  cable and the SIO ATR method).
- **FujiNet:** mount `vbxe/build/rffuji.atr` as D1: and boot without a
  cartridge; the scores disk goes in D2:. HSIO index 6 and 9 were tested; 3
  does not work.
- **Altirra:** `make run_car` (expects `altirra` on the path), with a profile
  that has a 65C816 at 14 MHz, VBXE and enough memory. Never change the CPU
  speed.

### Creating a scores disk

A scores disk is a single-density (90K, 720 x 128-byte sectors) **DOS 2** disk
that holds the file `RFSCORES.DAT`. A blank or freshly formatted disk is not
enough: the cart never creates the file, it only rewrites it.

1. **Make the image** (no game files needed):

   ```sh
   cd vbxe
   make scores                    # -> build/rfscores.atr
   ```

   The disk holds only `RFSCORES.DAT`, with the default options and the
   Hall of Fame seeded with the community records. Make one disk per player /
   machine; copy the ATR before the first use if you want a clean spare.
2. **Check it** (optional): `python3 -I mkhof.py --check build/rfscores.atr`
   lists the disk's files and decodes the scores file.
3. **Mount it:**
   - SUBCART + SIO cable or another SIO2PC / ATR server: as **D1:**.
   - FujiNet: the FujiNet loader disk boots from D1:; mount the scores disk
     as **D2:**.
   - Real drive: write the ATR to a single-density disk with any ATR tool,
     then put it in drive 1.
4. **Start the cart.** The options page (OPTION) shows `SCORES FILE ON D1:`
   (or D2:). `NO SCORES FILE` means a disk answered but has no valid
   `RFSCORES.DAT`; `NO DISK DRIVE` means nothing answered on D1: / D2:. A
   write-protected disk shows `NOT SAVED: CHECK DISK / WRITE PROTECT` on SAVE.

The file can also live on any other single-density DOS 2 disk: copy
`RFSCORES.DAT` onto it with DOS 2 (or 2.5) `C` (copy), or with an ATR tool.
Double-density disks are not read. An old scores disk from before the file
format (raw sectors 1-3) is converted with
`python3 -I mkhof.py --convert OLD.atr NEW.atr`, which keeps its options and
table.

## The manual

The game manual *Rescue on Fractalus! — Forty Years On* — the story, the
numbered cockpit, the controls, and an appendix on the version, the tested
hardware, starting the game, the options page and the scores disk — is in
[`docs/manual/`](docs/manual/forty-years-on.md). Render it to PDF with
headless Chromium:

```sh
tools/mkmanual.sh 0.4 --out rf-manual-v0.4.pdf     # [--paper Letter|A4]
```

## Releases

Versions are numbered v0.1, v0.2, ... up to v1.0 for the finished game. The
number is in the file [`VERSION`](VERSION) (between releases for example
`0.5-dev`) and at the end of the bottom credits line on the title screen.
Owners of the original game can check their own build against these md5s:

| Version | Date | Cart md5 (`rfgame.car`) | FujiNet disk md5 (`rffuji.atr`) | Summary |
|---|---|---|---|---|
| v0.4 | 2026-11-29 | `d46caeb6970998c2c4508e860a0bff28` | `49f877a954d2ff2a912d6f377c4b4796` | Credits page in the idle rotation after the Hall of Fame (10 s; fire / START start the game): the original authors, special thanks to the optimization project (nosty, Solo, ilmenit), design and testing by Nolium, coding by Claude. |
| v0.3 | 2026-11-29 | `2bcc767d3cad240524e686a0c9a89c9f` | `9adddacb8731f48009d3789516e4c548` | Picture moved 8 scan lines down (lines 16-231) for every machine: fully visible on NTSC, better centred on PAL. NTSC fixes: the deferred flip no longer waits for a line NTSC never reaches; hardware-check screen colours corrected on NTSC. Manual with cover page. Title credits now read "VBXE/65C816 VERSION". |
| v0.2 | 2026-11-28 | `b8ede81f5fb830aef2bdf771d4c417e3` | `85defaea34b389b41bc2f7ac05385a03` | In-flight sound distortion fixed: the Covox channels rest at 0 instead of the midpoint outside Covox sounds (on a PokeyMAX the midpoint added a half-scale offset that clipped loud POKEY sound); fades in / out without clicks. |
| v0.1 | 2026-11-28 | `355419e1ff75d6873a8a0d472f01723d` | `f707352e9c04ca3a9bc2cf93171d97ae` | Unlocked frame rate, faster renderer, blitter-start fix for the real VBXE, A / E tapes redrawn only on change, upward sky columns, hit-flash palette runs. |

This repository starts at v0.4 (developed before in a private repository);
the v0.1-v0.3 lines are listed for reference.

## Repository layout

- `vbxe/` – the enhancement and the cartridge build: renderer (`hires.s`),
  cockpit (`panel.s`), rescue scene (`pilot.s`), options page (`opt.s`),
  title, Hall of Fame and credits (`ttl.s`), scores disk and SIO (`sio.s`),
  music (`music.s`, `mkmusic.py`), Covox (`cvx.s`), cart packer
  (`mkcar.py`), boot (`car_boot.s`), launcher (`launch_side.s`), FujiNet
  loader (`fuji.s`), and the Python generators.
- `analysis/` – the build's design sources: cockpit, title and credits
  mockups (`cockpit-redesign/`, `credits/`), the alien's source videos
  (`alien-redesign/`), the music (`music/`) and the story texts (`story/`).
- `player/` – the MOD-to-POKEY music converter and player.
- `docs/kb/` – the project's own distilled knowledge base
  ([`docs/kb/00-index.md`](docs/kb/00-index.md)): 6502, ANTIC, GTIA, POKEY,
  OS, VBXE, Antonia 2, PokeyMAX, FujiNet. Its links to the source manuals
  point to documents that are not part of this repository.
- `docs/manual/` – the game manual; `docs/screenshots/` – the screenshots
  above.
- `tools/` – `mkmanual.sh` / `mkmanual.py`, the manual renderer.

## Credits

- **Original game:** *Rescue on Fractalus!* by Lucasfilm Games (1985): David
  Fox, Loren Carpenter, Charlie Kellner, Peter Langston, Gary Winnick (the
  names on the game's own title screen). This project only adds to the
  original's code; no game files are distributed.
- **Speed-up ideas** from the Rescue-on-Fractalus-Optimization project by
  **nosty, Solo and ilmenit** (stock XL/XE cartridge version, about +74 %
  PAL / +77 % NTSC frame rate). Their code patches the cartridge binary; here
  each idea was re-implemented independently in 65C816 code for the disk
  version and checked bit-exact against the original. No code or tables of
  theirs are copied. Used here:
  - the exact hidden-subtree bound Ex(w) for the ridge subdivision (nosty3's
    bound, Solo's hidden-subtree rejection, ilmenit's exact Ex(w));
  - the unrolled scene setup per heading quadrant with table interpolation
    (their v14 `scene_grid` / `scene_pre` / `scene_post2`);
  - the projection divide without the dead normalisation work and the scale
    table (their v14 projection, round 2);
  - width-specialised ridge subdivision code with short leaves (their v14
    rasteriser).
- **Hardware documentation:** VBXE FX manuals (core 1.26 / 1.27), Antonia 2,
  PokeyMAX, FujiNet; *Mapping the Atari* and *Advanced Programming Techniques
  for the Atari* for the machine itself (not included here).
- **Tools:** Altirra (emulation and debugging), cc65 (ca65 / ld65).
- **Design and testing:** Nolium; **coding:** Claude (Anthropic).

## Licenses

- **Code** – the [MIT license](LICENSE): the assembly sources, build files,
  generators and tools, the knowledge base (`docs/kb/`) and the other text
  files, except the files listed next.
- **Manual, artwork and music** – [CC BY 4.0](LICENSE-CC-BY-4.0)
  (Creative Commons Attribution 4.0 International):
  - `docs/manual/forty-years-on.md`, `docs/manual/cover.jpg`,
    `docs/manual/cockpit-numbered.png` (the manual);
  - `analysis/story/intro.txt`, `analysis/story/pilot-brief.txt` (the story
    texts shown in the game);
  - `analysis/alien-redesign/src/angry_alien_right_strike_loop_faster_320x240.mp4`,
    `analysis/alien-redesign/src/shocked_alien_blasted_away_faster.mp4`
    (the alien's source videos);
  - `analysis/music/user/new_title_tune_single_pokey.mod`,
    `analysis/music/user/new_title_tune_stereo_pokey.mod`,
    `analysis/music/user/volume_new_title_tune_pokey_covox.mod`,
    `analysis/music/user/briefing/briefing_drums_pokey.mod`,
    `analysis/music/user/briefing/briefing_drums_covox.mod`,
    `analysis/music/death/death_single_pokey.mod`,
    `analysis/music/death/death_stereo_pokey.mod` (the music).
- **Screenshots** – `docs/screenshots/*.png` are screenshots of this
  enhancement of a Lucasfilm game and are included for illustration only;
  they are not licensed by this project.

These licenses cover only this project's own parts. They do not cover
*Rescue on Fractalus!* itself or any file derived from the original game.
Details: [NOTICE](NOTICE).
