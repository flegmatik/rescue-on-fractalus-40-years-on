; settings.inc - the game's settings block (O3): one block in bank $12 (snd.s) that the sound code reads, the options page (O4a) edits
; and the scores disk (O5) saves.  Included by snd.s / music.s; any module may include it for the addresses (linear, use long
; addressing: lda f:SET_MUSIC).
;
; Why bank $12: snd.s owns it (8 KB since blank ANTIC step 3, copied by the cart boot, RAM at run time), the block sits in its first
; bytes, behind the jump table ($120000..$07) and the old state bytes; nothing else uses linear $120000..$121FFF (mkcar.py:
; build/snd.bin -> $12:0000).
; snd_init writes the defaults at every cart boot (before the music starts; O5 then loads a saved record over them); hwd.s (bank $30,
; the launcher's first call) writes the detection results just before (more facts: hw.inc).
;
; The saved part (O5) is SET_MAGIC .. SET_RESV+9 (16 bytes: SET_SAVE_LEN); the detection results below it are read-only and
; always rebuilt at boot (never saved).

SND_BUSY   = $120008            ; snd.s: the VBI guard byte (non-zero: nested NMIs return at once while H0_OPG is set; opt.s's page and ttl.s's disk write)
SET_BASE   = $120010            ; linear address of the block (32 bytes, $120010..$12002F)

; ---- the availability masks (hardware detection step 4): built once by snd_init from the detection results (hwd.s ran just before),
; read-only afterwards, never saved; in snd.s's free bytes in front of the block ($120009..$12000B, asserted there).  Bit n = choice n
; can be used on this machine: the options page offers only those (opt.s wrapm), a loaded record's other choices count as AUTO /
; MONO in RAM (sio.s applyrec; the disk keeps them until a SAVE).  Bit 0 (AUTO) is always set: a setting never gets stuck.
SET_AVCOV  = $120009            ; SET_COVOX: AUTO, OFF always; D280 only with a PokeyMAX Covox proven (SET_HW_COVOX = 1 and the
                                ; read-back HW_CVXRB = 1) or when $D280 is no POKEY 1 mirror (HW_MIRR = 0: a separate device decodes
                                ; it; else the writes land on POKEY 1's AUDF1); D600 / D700 (a standalone Covox: write-only, not
                                ; detectable) unless it is the VBXE's page (SET_HW_VBX)
SET_AVMUS  = $12000A            ; SET_MUSIC: STEREO only with a proven second POKEY (SET_HW_P2); AUTO, COVOX (a manual D600 / D700 is
                                ; always possible), MONO, ORIGINAL, OFF always
SET_CVAUTO = $12000B            ; the Covox that COVOX AUTO plays on: SET_HW_COVOX when SET_AVCOV allows it, else 0 (none); every
                                ; reader's AUTO path uses it, so AUTO never writes where the options page would not let a choice go

; ---- the saved settings (16 bytes)
SET_MAGIC  = SET_BASE+$00       ; SET_MAGIC_V: the block was initialised / loaded (O5: a disk record without it is rejected)
SET_VER    = SET_BASE+$01       ; layout version (SET_VER_V)
SET_MUSIC  = SET_BASE+$02       ; 0 AUTO, 1 COVOX, 2 STEREO, 3 MONO, 4 ORIGINAL, 5 OFF   default AUTO (version 2: COVOX added)
SET_PVOL   = SET_BASE+$03       ; POKEY volume 0..15 (title music AUDC nibbles, 15 = as recorded)   default 15
SET_CVOL   = SET_BASE+$04       ; Covox volume 0..15 (cvx.s scales the creature sounds: 16 steps of 3 dB, 15 = full, 0 = silent)  default 15
SET_COVOX  = SET_BASE+$05       ; 0 AUTO, 1 D280, 2 D600, 3 D700, 4 OFF                  default AUTO
SET_RESV   = SET_BASE+$06       ; 10 reserved bytes (0)
SET_SAVE_LEN = 16

; ---- read-only detection results (hwd.s, moved from snd_init 2026-11-20, same values; one place for the options page's SOUND HW line)
SET_HW_ID  = SET_BASE+$10       ; $D20C as read (1 = PokeyMAX candidate)
SET_HW_MAX = SET_BASE+$11       ; 0 no PokeyMAX, 1 PokeyMAX proven (version string plausible), 2 candidate but implausible
SET_HW_CAP = SET_BASE+$12       ; PokeyMAX CAPABILITY ($D211 mapped), 0 if not read
SET_HW_RES = SET_BASE+$13       ; PokeyMAX RESTRICT ($D217 mapped), 0 if not read
SET_HW_P2  = SET_BASE+$14       ; 1 a second POKEY is proven
SET_HW_NTSC = SET_BASE+$15      ; 1 NTSC, 0 PAL
SET_HW_COVOX = SET_BASE+$16     ; Covox found: 0 none / not probed, 1 D280 (hwd.s: PokeyMAX proven with a second POKEY and CAPABILITY / RESTRICT bit $10), 2 D600, 3 D700 (never detected)
SET_HW_VBX = SET_BASE+$17       ; the SET_COVOX value that is the VBXE's page (2 = D600, 3 = D700), 0 = none found (hwd.s vbxprobe: CORE_VERSION $1x / $2x at $D640 / $D740);
                                ; the options page skips it, cvx.s / music.s never write a Covox there, a choice equal to it counts as AUTO at boot
SET_HW_VER = SET_BASE+$18       ; the PokeyMAX version string, 8 ASCII bytes ($D214 mapped), zeros if not read

SET_MAGIC_V = $A5
SET_VER_V   = 2                 ; 2: MUSIC has the COVOX choice (1) and STEREO..OFF moved up by one (no records on disk before this)

MUS_AUTO    = 0                 ; the Covox song when a Covox is available, else stereo / single POKEY
MUS_COVOX   = 1                 ; the same, and the options page says so when no Covox is found
MUS_STEREO  = 2
MUS_MONO    = 3
MUS_ORIG    = 4
MUS_OFF     = 5
