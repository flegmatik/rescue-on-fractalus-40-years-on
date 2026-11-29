# Rescue on Fractalus with VBXE, cartridge build (personal use; see ../PROJECT.md)
# Needs GNU make 4.3+ (grouped targets: hires.bin/hires.lbl).
CA65   ?= ca65 --cpu 65816
LD65   ?= ld65
STATE  ?= ../analysis/flying.altstat2
ATX    ?= ../Rescue on Fractalus! (1985)(Activision)(GB).atx

all: car

build/layer.inc build/tab.bin build/coef.bin build/slots.bin build/xdl.bin: layer.py gen.py
	python3 -I gen.py $(STATE)

build/hook.lo build/hook.hi: hook.s raw.cfg
	$(CA65) -o build/hook.o hook.s
	$(LD65) -C raw.cfg -o build/hook build/hook.o

build/init.bin: init.s patch.inc init.cfg
	$(CA65) -o build/init.o init.s
	$(LD65) -C init.cfg -o $@ build/init.o

# save-state test bench: the flying snapshot with the layer added
test.altstat2: mkstate.py layer.py build/hook.lo build/init.bin
	python3 -I mkstate.py $(STATE) $@

# 2x landscape renderer, save-state test bench (see ../analysis/NOTES.md).
# HRFLAGS: ca65 defines, e.g. "-D FPS" (frame rate marker), "-D FPS -D PROF"
# (time per frame in hr_ridge / hr_fend and idle time, as swatches)
HRFLAGS ?=
SNDFLAGS ?=
# make DEBUG=1: the debug build (blank ANTIC step 0): snd.s dbg_vbi's on-screen counters below the overlay (late XDL_ADR writes,
# the latest VBI end, skipped VBIs, 1x fallback objects), the hooks they read (vbxe.inc XDLCHK: hook0.s commit, ttl.s;
# objs.s FBCHK) and the DMACTL playfield width for its text line (hires.s, mkpatch.py's VSTUB). The normal build has
# none of it. build/debug.sel holds the setting and changes only when it does (the units that read it rebuild).
DBG = $(if $(filter 1,$(DEBUG)),-D DEBUG=1) $(F50)
# make FPS50=1: the MEASUREMENT cart (test only, never for release; FPS3, analysis/50hz/FPS3-notes.md): the 25 Hz gate off (gate.s
# hgon = 0, as the release's UNLOCK=1), hook0.s fcnt counts the shown flips, snd.s f50_vbi's flips-per-second line (FPS / LO / HI) below the overlay (not with
# DEBUG=1). With DIAG=1 too (DIAGFPS, analysis/art1/DIAGFPS-notes.md): no f50_vbi, dg_vbi's second line shows FPS / LO / the last
# lost START's site instead. Rides on DBG and build/debug.sel (which names it only when set, so the normal build is unchanged).
F50 = $(if $(filter 1,$(FPS50)),-D FPS50=1)
# DF1 / R1, the deferred flip (hires.s dfend / dfvbi, hook0.s, mkpatch.py's VBI trampoline, panel.s pck2a / pck2b, proj.s
# dfproj): DFLIP=1 (default) the CPU no longer waits for the blitter at a flight frame's end, the VBI flips once the frame's
# lists are done; DFLIP=0 = chunkend as before (byte-identical cart). build/dflip.sel holds the setting (as debug.sel).
DFLIP ?= 1
DFL = $(if $(filter 1,$(DFLIP)),-D DFLIP=1)
# R2 (analysis/speed/R2-notes.md): hires.s hr_calc by tables (r2calc in RSEG, mkr2tab.py's R2TAB): R2CALC=1 (default) the
# landscape colours' VBI call takes ~10 lines instead of ~75; R2CALC=0 = the old computation (byte-identical cart).
# build/r2calc.sel holds the setting (as dflip.sel).
R2CALC ?= 1
R2C = $(if $(filter 1,$(R2CALC)),-D R2CALC=1)
# R5 (analysis/speed/R5-notes.md): hr_seg's ridge drawing trimmed (hires.s RSEG, mkrs.py's leaves), the same picture:
# R5SEG=1 (default); R5SEG=0 = the R2 code (byte-identical cart). build/r5seg.sel holds the setting (as dflip.sel).
R5SEG ?= 1
R5S = $(if $(filter 1,$(R5SEG)),-D R5SEG=1)
# R3 (analysis/speed/R3-notes.md): hr_fend's column loop, inline paths for the common changes (peak -> peak, low <-> sky,
# low -> low), the same list contents: R3FEND=1 (default); R3FEND=0 = the R5 code (byte-identical cart).
# build/r3fend.sel holds the setting (as dflip.sel).
R3FEND ?= 1
R3F = $(if $(filter 1,$(R3FEND)),-D R3FEND=1)
# R4 (analysis/speed/R4-notes.md): the AH symbol, LR blip, compass lists and the lamps' list fields (panel.s pck, hires.s jobs) only
# when their inputs changed (the same bytes otherwise): R4JOB=1 (default); B2C=1 (default): hr_fend keeps each list set's tail
# (cptail writes slot 0 and the last control byte when the tail did not move, the whole template otherwise). R4JOB=0 B2C=0 = the
# R3 code (byte-identical cart). build/r4job.sel / build/b2c.sel hold the settings (as dflip.sel).
# B2C default OFF since 2026-11-28: on real HW the R4 cart with B2C=1 showed one-frame HUD-tail dropouts and missing
# sky-column chunks after ~5 min of flight; B2C=0 (cart 1832fe38) flew clean (analysis/art1/ART1-notes.md).
R4JOB ?= 1
R4J = $(if $(filter 1,$(R4JOB)),-D R4JOB=1)
# B2C default ON again since REL1 (2026-11-28): those real-HW faults were lost blitter STARTs (a START written while the
# blitter still ran, analysis/art1/DIAG1-notes.md), fixed by SAFE2 (analysis/art1/SAFE2-notes.md); the SAFE2 DIAG cart with
# B2C=1 flew ~21 min with no lost START and no glitch.
B2C ?= 1
B2CF = $(if $(filter 1,$(B2C)),-D B2C=1)
# DIAG1 (analysis/art1/DIAG1-notes.md; test carts only, never for release): DIAG=1 turns every blitter START (vbxe.inc BSTART) into a
# jsl to a per-site stub (hires.s DIAG, bank $4B $6000) that counts STARTs written while the blitter is still busy (ignored by the
# VBXE), shows LOST / site / flight time below the overlay (snd.s dg_vbi; playfield width 2: hires.s HR_DMW, mkpatch.py) and the
# per-site table on the options page (opt.s; OPTION, SELECT + OPTION = the normal page). DIAGTEST=1 (with DIAG=1): dcr.s vblit
# starts twice (the forced-loss proof, site 35). DIAG=0 (default): byte-identical cart. build/diag.sel holds the setting.
DIAG ?= 0
# SAFESTART (analysis/art1/SAFESTART-notes.md): SAFESTART=1 (default) every blitter START (vbxe.inc BSTART) waits until BLITTER_BUSY
# reads 0 (bounded: SS_POLLS polls, then written anyway): a jsl to hires.s ssent (bank $4B $6000), or with DIAG=1 inside the site's
# stub, which also counts per site the starts that waited and the timeouts. SAFESTART=0: the old plain sta (1832fe38 / a3f7dfbf).
# Rides on DGF and build/diag.sel (every unit with a BSTART assembles with DGF).
SAFESTART ?= 1
DGF = $(if $(filter 1,$(DIAG)),-D DIAG=1 $(if $(filter 1,$(DIAGTEST)),-D DIAGTEST=1)) $(if $(filter 1,$(SAFESTART)),-D SAFESTART=1)
# REL1 (analysis/art1/REL1-notes.md): UNLOCK=1 (default) = unlocked frames, the release mode: gate.s hgon = 0 (the 25 Hz gate off,
# frames rendered as fast as possible; the world still ticks at 25 Hz in the VBI), with no readout (FPS50=1 adds its readout and
# implies the gate off as before). UNLOCK=0: the gate on (UNLOCK=0 B2C=0 = 26b1aea3, byte for byte). build/unlock.sel holds the
# setting (as dflip.sel); only gate.bin reads it.
UNLOCK ?= 1
ULK = $(if $(filter 1,$(UNLOCK)),-D UNLOCK=1)
# SPEED1 (analysis/speed/SPEED1-notes.md), each the same picture: AESKIP=1 (panel.s pck / pvx: the A / E tapes only when their
# input rows or the shown rows' shadow changed), SKYTOP=1 (hires.s hr_fend: a drawn peak's sky column BCB starts at the fixed
# line HR_FOFF - 1 and runs upwards, so a peak -> peak change writes only the height), FLASHQ=1 (objs.s pal queues palette 1's
# object entries before their palette-2 mirrors, so snd.s pqd writes each run with one PSEL / CSEL). All three 0 = the SAFE2
# code (byte-identical cart). build/speed1.sel holds the settings (as dflip.sel).
AESKIP ?= 1
SKYTOP ?= 1
FLASHQ ?= 1
SP1F = $(if $(filter 1,$(AESKIP)),-D AESKIP=1) $(if $(filter 1,$(SKYTOP)),-D SKYTOP=1) $(if $(filter 1,$(FLASHQ)),-D FLASHQ=1)
# SND2 (analysis/sound/SND2-notes.md): CVXREST=1 (default) = the Covox registers rest at $00 outside Covox sounds / songs (cvx.s: a
# ramp $80 -> $00 in the VBI after a sound or song, snd.s vbi_entry; a ramp $00 -> $80 paced by the sample clock before one, music.s
# holds the song's ticks meanwhile), so the PokeyMAX's left mix gets no half-scale offset in flight. CVXREST=0: the old $80 rest
# level (7c19e540, byte for byte). build/cvxrest.sel holds the setting (as dflip.sel).
CVXREST ?= 1
CVR = $(if $(filter 1,$(CVXREST)),-D CVXREST=1)
# SHIFT8 (analysis/ntsc/SHIFT8-notes.md): SHIFT8=1 (default) = every overlay picture 8 scan lines lower (lines 16..231 instead of
# 8..223: NTSC shows 16..239): every XDL starts with an overlay-off entry for lines 8..15 (shift8.py LEAD; the generators read
# build/shift8.sel, opt.s / ttl.s / snd.s get -D SHIFT8), the beam waits tied to the picture follow (genhr.py S8.OV0).
# NTFIX=1 (default: as SHIFT8): hires.s dfvbi does no pre-commit drain on NTSC (VCOUNT never reaches DF_VCMAX there), hwd.s's
# colours get hue + 1 on NTSC. SHIFT8=0 (NTFIX follows) = cf8b3f49, byte for byte. build/shift8.sel holds both settings.
SHIFT8 ?= 1
NTFIX ?= $(SHIFT8)
SH8 = $(if $(filter 1,$(SHIFT8)),-D SHIFT8=1)
NTF = $(if $(filter 1,$(NTFIX)),-D NTFIX=1)
# CRED1 (analysis/credits/CRED1-notes.md): CREDITS=1 (default) = a credits page after the Hall of Fame in the idle title rotation
# (mkttl.py build_credits from analysis/credits/mock_credits.py: build/ttlc.bin in RAM bank $2C at $4000, ttl.s -D CREDITS).
# CREDITS=0: no credits page (0b60375d, byte for byte). build/credits.sel holds the setting (as dflip.sel); ttl.bin and mkcar.py read it.
CREDITS ?= 1
CRF = $(if $(filter 1,$(CREDITS)),-D CREDITS=1)
# FREEZE=1: no simulation tick, the same view every frame (repeatable benchmark)
HRSTATE = FPS=$(if $(findstring FPS,$(HRFLAGS)),1,) PROF=$(if $(findstring PROF,$(HRFLAGS)),1,) FREEZE=$(FREEZE)

build/cockpit.bin build/ckpal.bin build/ckspr.bin build/ckae.bin build/topbar.bin build/lcdfont.bin &: cockpit.py
	python3 -I cockpit.py $(STATE)

build/hr.inc build/hrpl.inc build/ahbank.img build/hrtab.inc build/hrsc.inc build/hrdk.inc build/hrst.inc build/drdk.bin build/dkgrow.bin build/hrvram.bin build/hrvram.inc build/hrlaunch.inc build/panel.inc build/hud.img build/bgl.bin build/dash.img build/dashpal.bin build/dash_preview.ppm build/ladder.img build/tail.bin build/tbimg.bin build/drimg.bin build/drnew.bin build/aptail.bin &: genhr.py arcs.py gunsight.py dash.py ../analysis/cockpit-redesign/mock12.py ../analysis/cockpit-redesign/mock4.py ../analysis/cockpit-redesign/mock4_title.py ahbake.py font67.py layer.py shift8.py build/shift8.sel build/tab.bin build/cockpit.bin build/ckspr.bin build/ckae.bin
	python3 -I genhr.py

build/hook0.bin build/hook0.lbl: hook0.s hook0.cfg nmi816.inc vbxe.inc build/hr.inc build/debug.sel build/dflip.sel
	$(CA65) -g $(HRFLAGS) $(DBG) $(DFL) -o build/hook0.o hook0.s
	$(LD65) -C hook0.cfg -Ln build/hook0.lbl -o build/hook0.bin build/hook0.o

build/hook0syms.inc: build/hook0.lbl hook0syms.py
	python3 -I hook0syms.py

build/hrpatch.json build/hrpatch.inc: build/hook0syms.inc build/hires.lbl build/gate.bin mkpatch.py build/debug.sel build/dflip.sel build/diag.sel
	DEBUG=$(filter 1,$(DEBUG)) DFLIP=$(filter 1,$(DFLIP)) DIAG=$(filter 1,$(DIAG)) FPS50=$(filter 1,$(FPS50)) python3 -I mkpatch.py

# (RS1) hr_seg's width-specialised subdivision code (hires.s RSEG; widths 1..RS_WMAX, Ex(w) from hires.s hr_ext)
build/hrrs.inc: mkrs.py hires.s build/r5seg.sel | build
	python3 -I mkrs.py hires.s $@ $(if $(filter 1,$(R5SEG)),--r5)

# (R2) the band model's tables (hires.s R2TAB, R2CALC=1)
build/r2tab.bin: mkr2tab.py layer.py build/coef.bin | build
	python3 -I mkr2tab.py build/coef.bin $@

build/hires.bin build/hires.bin.2 build/hires.bin.3 build/hires.bin.4 build/hires.bin.5 build/hires.lbl &: hires.s hires.cfg vbxe.inc build/hr.inc build/hrtab.inc build/hrrs.inc build/hrsc.inc build/hrdk.inc build/hrst.inc build/hook0syms.inc build/dflip.sel build/r2calc.sel build/r5seg.sel build/r3fend.sel build/r4job.sel build/b2c.sel build/speed1.sel build/shift8.sel build/r2tab.bin
	$(CA65) -g $(HRFLAGS) $(DBG) $(DFL) $(R2C) $(R5S) $(R3F) $(R4J) $(B2CF) $(DGF) $(SP1F) $(NTF) -o build/hires.o hires.s
	$(LD65) -C hires.cfg -Ln build/hires.lbl -o build/hires.bin build/hires.o

build/installer_hr.bin: installer_hr.s patch.inc build/hrpatch.inc build/hook0syms.inc build/hr.inc init.cfg
	$(CA65) -o build/installer_hr.o installer_hr.s
	$(LD65) -C init.cfg -o $@ build/installer_hr.o

build/tbd.bin: tbd.s tbd.cfg vbxe.inc build/hr.inc build/tbdt.inc
	$(CA65) -o build/tbd.o tbd.s
	$(LD65) -C tbd.cfg -o $@ build/tbd.o

build/pilot.inc: pilot.py
	python3 -I pilot.py $@

build/alien2.bin build/alien2.inc &: alien2.py alien2pal.py canopy.py arcs.py ../analysis/alien-redesign/src/angry_alien_right_strike_loop_faster_320x240.mp4 ../analysis/alien-redesign/src/shocked_alien_blasted_away_faster.mp4 | build
	python3 -I alien2.py build/alien2.bin build/alien2.inc

# RC1 (the VBXE 1.27 blitter experiment): make PILOTBLT=auto (default: the walking pilot's figure by the raycasting blitter when
# the core's revision is >= $27, else by the CPU), =force (always the blitter path: carts for a 1.27 core), =off (always the CPU).
# build/pilotblt.sel holds the setting and changes only when it does (pilot.bin rebuilds then).
PILOTBLT ?= auto
PBLT_N = $(if $(filter force,$(PILOTBLT)),1,$(if $(filter off,$(PILOTBLT)),2,$(if $(filter auto,$(PILOTBLT)),0,$(error PILOTBLT must be auto, force or off))))
build/pilotblt.sel: FORCE | build
	@echo "PILOTBLT=$(PBLT_N)" > $@.new
	@if cmp -s $@.new $@; then rm -f $@.new; else mv $@.new $@; fi

build/pilot.bin build/pilotf.bin build/pilotb.bin build/pilotx.bin build/pilota.bin build/alien.bin &: pilot.s pilot.cfg vbxe.inc hw.inc build/hr.inc build/hook0syms.inc build/pilot.inc build/alien2.inc build/hrpl.inc build/hrsyms.inc build/pilotblt.sel
	$(CA65) -D PILOTBLT=$(PBLT_N) $(DGF) -o build/pilot.o pilot.s
	$(LD65) -C pilot.cfg -o build/pilot.bin build/pilot.o

build/saucer.inc: saucer.py genhr.py arcs.py gunsight.py layer.py build/side/rfgame.64k
	python3 -I saucer.py build/side/rfgame.64k $@

build/saucer.bin: saucer.s saucer.cfg vbxe.inc build/hr.inc build/saucer.inc
	$(CA65) -o build/saucer.o saucer.s
	$(LD65) -C saucer.cfg -o $@ build/saucer.o

build/panelfd.inc: panelfd.py build/hrtab.inc
	python3 -I panelfd.py

build/panel.bin build/panelx.bin &: panel.s panel.cfg vbxe.inc build/panel.inc build/panelfd.inc build/hook0syms.inc build/hrsyms.inc build/dflip.sel build/r4job.sel build/speed1.sel
	$(CA65) $(DFL) $(R4J) $(DGF) $(SP1F) -o build/panel.o panel.s
	$(LD65) -C panel.cfg -o build/panel.bin build/panel.o

build/hwd.bin: hwd.s hwd.cfg hw.inc settings.inc build/vbreloc.bin build/shift8.sel | build
	$(CA65) -g -I . $(NTF) -o build/hwd.o hwd.s
	$(LD65) -C hwd.cfg -Ln build/hwd.lbl -o $@ build/hwd.o

build/snd.bin: snd.s snd.cfg settings.inc hw.inc vbxe.inc build/hook0syms.inc build/cvxrest.sel build/shift8.sel | build
	$(CA65) -I . $(SNDFLAGS) $(DBG) $(DGF) $(CVR) $(SH8) -o build/snd.o snd.s
	$(LD65) -C snd.cfg -o $@ build/snd.o

# the options page (O4a): its static picture and tables (mkopt.py, from the approved mockup's drawing code), the page code (bank $24)
build/optimg.bin build/optpg.inc build/optdat.inc &: mkopt.py font67.py ../analysis/cockpit-redesign/mock4.py ../analysis/cockpit-redesign/mock4_title.py | build
	python3 -I mkopt.py

build/opt.bin: opt.s opt.cfg vbxe.inc settings.inc sio.inc build/hook0syms.inc build/optpg.inc build/optdat.inc build/optimg.bin build/shift8.sel | build
	$(CA65) -g -I . $(SNDFLAGS) $(DBG) $(DGF) $(SH8) -o build/opt.o opt.s
	$(LD65) -C opt.cfg -Ln build/opt.lbl -o $@ build/opt.o

# the title screen (step 5): its static picture and tables (mkttl.py, from the agreed mockup's drawing code), the module (bank $2A)
# VER1: the release version (../VERSION, e.g. 0.1 or 0.2-dev) ends the title's credits line. build/version.sel is its copy and changes
# only when VERSION does, so exactly the title picture (mkttl.py -> ttl.bin) rebuilds. No dates or hashes: the image stays deterministic.
build/version.sel: FORCE | build
	@tr -d ' \t\r' < ../VERSION | head -n 1 > $@.new
	@if cmp -s $@.new $@; then rm -f $@.new; else mv $@.new $@; fi
build/ttlimg.bin build/ttlxdl.bin build/ttlpg.inc build/ttldat.inc build/ttlh.bin build/ttlc.bin build/ttlcpg.inc build/ttlcdat.inc &: mkttl.py font67.py shift8.py ../analysis/cockpit-redesign/mock4.py ../analysis/cockpit-redesign/mock4_title.py ../analysis/credits/mock_credits.py build/version.sel build/shift8.sel | build
	python3 -I mkttl.py build/version.sel

build/ttl.bin: ttl.s ttl.cfg vbxe.inc settings.inc sio.inc build/hook0syms.inc build/hrsyms.inc build/ttlpg.inc build/ttldat.inc build/ttlimg.bin build/ttlxdl.bin build/ttlcpg.inc build/ttlcdat.inc build/shift8.sel build/credits.sel | build
	$(CA65) -g -I . $(DBG) $(SH8) $(CRF) -o build/ttl.o ttl.s
	$(LD65) -C ttl.cfg -Ln build/ttl.lbl -o $@ build/ttl.o

# the pilot brief over the first hangar after power-on (mock9.py brief()): its layout / lists / font (mkbrf.py), the module (bank $2E)
build/brfdat.inc: mkbrf.py genhr.py shift8.py build/shift8.sel arcs.py gunsight.py font67.py ../analysis/story/pilot-brief.txt ../analysis/cockpit-redesign/mock4.py ../analysis/cockpit-redesign/mock4_title.py build/tab.bin | build
	python3 -I mkbrf.py

build/brf.bin: brf.s brf.cfg vbxe.inc build/hook0syms.inc build/brfdat.inc | build
	$(CA65) -g $(DBG) $(DGF) -o build/brf.o brf.s
	$(LD65) -C brf.cfg -Ln build/brf.lbl -o $@ build/brf.o

# the mothership docking (2026-11-22, M2; ST1 2026-11-23: the v11 space station): mship.py renders the 24-step approach (the far
# steps: mshipfar.py, the mockup's own images; the near steps simplified, the hybrid ones with the mock's side columns) into one
# blitter list per step + its data (build/dkship.bin, linear $470000) and ms.s's tables; ms.s (bank $46) uploads them during the
# docking's stars and runs the steps (hires.s stsafe / tbsafe). MSMEAS=1: the measurement build (ms.s waits for each ship list and
# notes when it ended; rm build/ms.bin build/d7/ms.bin when changing it)
MSFLAGS = $(if $(MSMEAS),-D MSMEAS=1,)
build/hrms.inc build/dkship.bin &: mship.py mshipfar.py genhr.py shift8.py build/shift8.sel build/hr.inc build/tab.bin | build
	python3 -I mship.py

build/ms.bin: ms.s ms.cfg vbxe.inc build/hr.inc build/hrms.inc build/hook0syms.inc | build
	$(CA65) -g -I . $(MSFLAGS) $(DBG) $(DGF) -o build/ms.o ms.s
	$(LD65) -C ms.cfg -Ln build/ms.lbl -o $@ build/ms.o

# the DCR-8 recorder's tally in the view's corner (mock12.py "medium"): its image (mkdcr.py), the module (bank $2F)
build/dcrdat.inc: mkdcr.py genhr.py dash.py arcs.py ../analysis/cockpit-redesign/mock12.py ../analysis/cockpit-redesign/mock4.py ../analysis/cockpit-redesign/mock4_title.py | build
	python3 -I mkdcr.py

build/dcr.bin: dcr.s dcr.cfg vbxe.inc settings.inc build/hook0syms.inc build/dcrdat.inc | build
	$(CA65) -g -I . $(DGF) -o build/dcr.o dcr.s
	$(LD65) -C dcr.cfg -Ln build/dcr.lbl -o $@ build/dcr.o

# the title music (step 2): two MODs of the drop folder (untracked, analysis/music/user) -> event streams (mkmusic.py), the player.
# No fixed names: SINGLE = a 4-channel MOD, STEREO = an 8-channel MOD (the newest valid ones; mkmusic.py has the rules);
# COVOX = a 12-channel MOD (4 Covox drums + 2 x 4 POKEY voices; its drums go to build/cvm.pcm for cvx.s).
# override: make MONO_MOD=<file> STEREO_MOD=<file> COVOX_MOD=<file>  (MOD_DIR=<folder> for another folder).  build/music.sel is the stamp
# (slot, file, sha1 of the chosen MODs; rewritten only when it changes): a new, removed or edited MOD rebuilds the music.
# The boot intro's briefing (intro.s): two 4-channel MODs only from $(BRIEF_DIR) (BRIEF_PK: "PK ..." POKEY drums, BRIEF_CX: "CVX ..."
# Covox drums; make BRIEF_PK_MOD=<file> BRIEF_CX_MOD=<file> name them); their lines are in the same stamp.
MOD_DIR ?= ../analysis/music/user
BRIEF_DIR ?= $(MOD_DIR)/briefing
# The game-over tune (music.s mus_dgo): two "PK ..." MODs named explicitly, never a folder's choice (DEATH_PK: 4 channels, POKEY 1;
# DEATH_ST: 8 channels, POKEY 1 + 2); both play once and stop (one-shot).  Their lines are in the same stamp.
DEATH_PK_MOD ?= ../analysis/music/death/death_single_pokey.mod
DEATH_ST_MOD ?= ../analysis/music/death/death_stereo_pokey.mod
MUSIC_ARGS = --dir $(MOD_DIR) $(if $(MONO_MOD),--mono $(MONO_MOD)) $(if $(STEREO_MOD),--stereo $(STEREO_MOD)) $(if $(COVOX_MOD),--covox $(COVOX_MOD)) \
             --brief-dir $(BRIEF_DIR) $(if $(BRIEF_PK_MOD),--brief-pokey $(BRIEF_PK_MOD)) $(if $(BRIEF_CX_MOD),--brief-covox $(BRIEF_CX_MOD)) \
             --death-pokey $(DEATH_PK_MOD) --death-stereo $(DEATH_ST_MOD)
build/debug.sel: FORCE | build
	@echo "DEBUG=$(filter 1,$(DEBUG))$(if $(filter 1,$(FPS50)), FPS50=1)" > $@.new
	@if cmp -s $@.new $@; then rm -f $@.new; else mv $@.new $@; fi
build/hires.bin build/snd.bin build/opt.bin build/ttl.bin build/brf.bin build/objs.bin build/ms.bin: build/debug.sel
build/dflip.sel: FORCE | build
	@echo "DFLIP=$(filter 1,$(DFLIP))" > $@.new
	@if cmp -s $@.new $@; then rm -f $@.new; else mv $@.new $@; fi
build/r2calc.sel: FORCE | build
	@echo "R2CALC=$(filter 1,$(R2CALC))" > $@.new
	@if cmp -s $@.new $@; then rm -f $@.new; else mv $@.new $@; fi
build/r5seg.sel: FORCE | build
	@echo "R5SEG=$(filter 1,$(R5SEG))" > $@.new
	@if cmp -s $@.new $@; then rm -f $@.new; else mv $@.new $@; fi
build/r3fend.sel: FORCE | build
	@echo "R3FEND=$(filter 1,$(R3FEND))" > $@.new
	@if cmp -s $@.new $@; then rm -f $@.new; else mv $@.new $@; fi
build/r4job.sel: FORCE | build
	@echo "R4JOB=$(filter 1,$(R4JOB))" > $@.new
	@if cmp -s $@.new $@; then rm -f $@.new; else mv $@.new $@; fi
build/b2c.sel: FORCE | build
	@echo "B2C=$(filter 1,$(B2C))" > $@.new
	@if cmp -s $@.new $@; then rm -f $@.new; else mv $@.new $@; fi
build/unlock.sel: FORCE | build
	@echo "UNLOCK=$(filter 1,$(UNLOCK))" > $@.new
	@if cmp -s $@.new $@; then rm -f $@.new; else mv $@.new $@; fi
build/cvxrest.sel: FORCE | build
	@echo "CVXREST=$(filter 1,$(CVXREST))" > $@.new
	@if cmp -s $@.new $@; then rm -f $@.new; else mv $@.new $@; fi
build/shift8.sel: FORCE | build
	@echo "SHIFT8=$(filter 1,$(SHIFT8)) NTFIX=$(filter 1,$(NTFIX))" > $@.new
	@if cmp -s $@.new $@; then rm -f $@.new; else mv $@.new $@; fi
build/credits.sel: FORCE | build
	@echo "CREDITS=$(filter 1,$(CREDITS))" > $@.new
	@if cmp -s $@.new $@; then rm -f $@.new; else mv $@.new $@; fi
build/speed1.sel: FORCE | build
	@echo "AESKIP=$(filter 1,$(AESKIP)) SKYTOP=$(filter 1,$(SKYTOP)) FLASHQ=$(filter 1,$(FLASHQ))" > $@.new
	@if cmp -s $@.new $@; then rm -f $@.new; else mv $@.new $@; fi
build/diag.sel: FORCE | build
	@echo "DIAG=$(filter 1,$(DIAG)) DIAGTEST=$(if $(filter 1,$(DIAG)),$(filter 1,$(DIAGTEST))) SAFESTART=$(filter 1,$(SAFESTART))" > $@.new
	@if cmp -s $@.new $@; then rm -f $@.new; else mv $@.new $@; fi
build/hires.bin build/pilot.bin build/panel.bin build/snd.bin build/opt.bin build/brf.bin build/ms.bin build/dcr.bin build/intro.bin: build/diag.sel

build/music.sel: FORCE | build
	python3 -I mkmusic.py --select $@.new $(MUSIC_ARGS)
	@if cmp -s $@.new $@; then rm -f $@.new; else mv $@.new $@; fi
build/music.dat build/music.inc build/cvm.pcm build/cvm.inc build/brief.pcm build/brief.inc &: mkmusic.py build/music.sel build/cvx.pcm ../analysis/music/pokey_render.py ../player/mkplayer.py ../player/modplay.py ../player/pkinst.py ../player/pkmodel.py | build
	python3 -I mkmusic.py build/music.dat build/music.inc build/cvm.pcm build/cvm.inc build/brief.pcm build/brief.inc $(MUSIC_ARGS)

# the scores disk (O5 + H3): the built-in Hall of Fame seed (mkhof.py) and the SIO / record module (sio.s, bank $29)
build/hof.bin: mkhof.py | build
	python3 -I mkhof.py $@

# item 9: a fresh scores data disk (SD DOS 2, only RFSCORES.DAT: default options + the seed table); `make scores`
build/rfscores.atr: mkhof.py settings.inc | build
	python3 -I mkhof.py --disk $@

scores: build/rfscores.atr

build/sio.bin: sio.s sio.cfg sio.inc settings.inc build/hof.bin | build
	$(CA65) -g -I . -o build/sio.o sio.s
	$(LD65) -C sio.cfg -Ln build/sio.lbl -o $@ build/sio.o

# the creature sounds (Covox, cvx.s): the growl / scream samples (mksnd.py; the processing is player/sndproc.py, shared with the player)
build/cvx.pcm build/cvx.inc &: mksnd.py ../player/sndproc.py ../analysis/alien-redesign/src/angry_alien_right_strike_loop_faster_320x240.mp4 ../analysis/alien-redesign/src/shocked_alien_blasted_away_faster.mp4 | build
	python3 -I mksnd.py build/cvx.pcm build/cvx.inc

build/cvx.bin build/cvx.lbl &: cvx.s cvx.cfg settings.inc build/cvx.inc build/cvx.pcm build/cvm.inc build/cvm.pcm build/cvxrest.sel | build
	$(CA65) -g -I . $(CVR) -o build/cvx.o cvx.s
	$(LD65) -C cvx.cfg -Ln build/cvx.lbl -o build/cvx.bin build/cvx.o

# cvx.s's sample table (bank $26) for intro.s: the briefing drums' places
build/cvxsyms.inc: build/cvx.lbl
	awk '$$3 == ".cvm_sid" { printf "CVX_SIDTAB = $$26%s\n", substr($$2, 3) }' build/cvx.lbl > $@

# the boot intro (intro.s, bank $2D): its picture (mkintro.py, from the approved mockup mock9.py's drawing) and the module, with the
# briefing drums (mkmusic.py brief.pcm) it swaps into bank $26 for the Covox briefing
build/introimg.bin build/intro.inc build/introdat.inc &: mkintro.py mkttl.py font67.py shift8.py build/shift8.sel ../analysis/cockpit-redesign/mock4.py ../analysis/cockpit-redesign/mock4_title.py ../analysis/story/intro.txt | build
	python3 -I mkintro.py

build/intro.bin: intro.s intro.cfg vbxe.inc settings.inc build/intro.inc build/introdat.inc build/introimg.bin build/brief.inc build/brief.pcm build/cvxsyms.inc | build
	$(CA65) -g -I . $(DGF) -o build/intro.o intro.s
	$(LD65) -C intro.cfg -Ln build/intro.lbl -o $@ build/intro.o

build/music.bin: music.s music.cfg settings.inc build/music.dat build/music.inc build/cvxrest.sel | build
	$(CA65) --cpu 65816 -I build $(CVR) -o build/music.o music.s
	$(LD65) -C music.cfg -m build/music.map -o $@ build/music.o

build/gate.bin build/gate.lbl &: gate.s gate.cfg build/debug.sel build/unlock.sel | build
	$(CA65) -g $(F50) $(ULK) -o build/gate.o gate.s
	$(LD65) -C gate.cfg -Ln build/gate.lbl -o build/gate.bin build/gate.o

build/hrsyms.inc: build/hires.lbl
	awk '$$3 == ".first" { printf "HR_FIRST = $$01%s\n", substr($$2, 3) } $$3 == ".sbp" { printf "HR_SBP = $$01%s\n", substr($$2, 3) } $$3 == ".sbo" { printf "HR_SBO = $$01%s\n", substr($$2, 3) } $$3 == ".hr_hud" { printf "HR_HUD = $$01%s\n", substr($$2, 3) } $$3 == ".slvl" { printf "HR_SLVL = $$01%s\n", substr($$2, 3) } $$3 == ".dfq" { printf "HR_DFQ = $$01%s\n", substr($$2, 3) } $$3 == ".dfpp" { printf "HR_DFPP = $$01%s\n", substr($$2, 3) } $$3 == ".ahp" { printf "HR_AHP = $$01%s\n", substr($$2, 3) } $$3 == ".blp" { printf "HR_BLP = $$01%s\n", substr($$2, 3) } $$3 == ".cpp" { printf "HR_CPP = $$01%s\n", substr($$2, 3) }' build/hires.lbl > $@

build/objs.inc: objs.py pilot.py build/side/rfgame.64k
	python3 -I objs.py build/side/rfgame.64k $@

build/objs.bin: objs.s objs.cfg vbxe.inc build/hr.inc build/hrsyms.inc build/hook0syms.inc build/objs.inc build/speed1.sel
	$(CA65) $(HRFLAGS) $(DBG) $(SP1F) -o build/objs.o objs.s
	$(LD65) -C objs.cfg -Ln build/objs.lbl -o $@ build/objs.o

# (proj.bin.2: C2a's quotient tree, generated by mkproj.py, and the result tables at bank $10 $C000)
build/projt.inc: mkproj.py | build
	python3 -I mkproj.py $@

build/proj.bin build/proj.bin.2 &: proj.s proj.cfg build/projt.inc build/hrsyms.inc build/dflip.sel | build
	$(CA65) $(DFL) -o build/proj.o proj.s
	$(LD65) -C proj.cfg -Ln build/proj.lbl -o $@ build/proj.o

# the scene setup $9BA5 (the frame's terrain decode) in native code, bank $10 offset $4000 (scene.s; the grid, the
# post-pass and the tables generated by mkscene.py from the game image)
build/scene.inc: mkscene.py build/side/rfgame.64k
	python3 -I mkscene.py build/side/rfgame.64k $@

build/scene.bin: scene.s scene.cfg build/scene.inc
	$(CA65) -o build/scene.o scene.s
	$(LD65) -C scene.cfg -Ln build/scene.lbl -o $@ build/scene.o

# --- the VBXE at $D740 (hardware detection step 2): every unit that includes vbxe.inc is assembled a second time with VBPAGE = $D7
# into build/d7/ (same flags, the linker configs' fixed "build/..." output names rewritten to build/d7/); mkreloc.py diffs the pairs
# (asserting every difference is a VBXE register's $D6 -> $D7) into build/vbreloc.bin, which hwd.s carries and applies at boot when
# the VBXE answers at $D740.  Each $D7 rule depends on its $D6 twin (so it follows every generated input of that one).
VB7    = -D VBPAGE='$$D7'
D7CFG  = sed 's|"build/|"build/d7/|g'

build/d7:
	mkdir -p build/d7

build/d7/hook0.bin build/d7/hook0.bin.hi &: build/hook0.bin hook0.s hook0.cfg nmi816.inc vbxe.inc | build/d7
	$(CA65) -g $(HRFLAGS) $(DBG) $(DFL) $(VB7) -o build/d7/hook0.o hook0.s
	$(D7CFG) hook0.cfg > build/d7/hook0.cfg
	$(LD65) -C build/d7/hook0.cfg -o build/d7/hook0.bin build/d7/hook0.o

build/d7/tbd.bin: build/tbd.bin tbd.s tbd.cfg vbxe.inc | build/d7
	$(CA65) $(VB7) -o build/d7/tbd.o tbd.s
	$(D7CFG) tbd.cfg > build/d7/tbd.cfg
	$(LD65) -C build/d7/tbd.cfg -o $@ build/d7/tbd.o

build/d7/hires.bin build/d7/hires.bin.2 build/d7/hires.bin.3 build/d7/hires.bin.4 build/d7/hires.bin.5 &: build/hires.bin hires.s hires.cfg vbxe.inc build/hrrs.inc | build/d7
	$(CA65) -g $(HRFLAGS) $(DBG) $(DFL) $(R2C) $(R5S) $(R3F) $(R4J) $(B2CF) $(DGF) $(SP1F) $(NTF) $(VB7) -o build/d7/hires.o hires.s
	$(D7CFG) hires.cfg > build/d7/hires.cfg
	$(LD65) -C build/d7/hires.cfg -o build/d7/hires.bin build/d7/hires.o

build/d7/pilot.bin build/d7/pilotf.bin build/d7/pilotb.bin build/d7/pilotx.bin build/d7/pilota.bin build/d7/alien.bin &: build/pilot.bin pilot.s pilot.cfg vbxe.inc | build/d7
	$(CA65) -D PILOTBLT=$(PBLT_N) $(DGF) $(VB7) -o build/d7/pilot.o pilot.s
	$(D7CFG) pilot.cfg > build/d7/pilot.cfg
	$(LD65) -C build/d7/pilot.cfg -o build/d7/pilot.bin build/d7/pilot.o

build/d7/saucer.bin: build/saucer.bin saucer.s saucer.cfg vbxe.inc | build/d7
	$(CA65) $(VB7) -o build/d7/saucer.o saucer.s
	$(D7CFG) saucer.cfg > build/d7/saucer.cfg
	$(LD65) -C build/d7/saucer.cfg -o $@ build/d7/saucer.o

build/d7/panel.bin build/d7/panelx.bin &: build/panel.bin panel.s panel.cfg vbxe.inc | build/d7
	$(CA65) $(DFL) $(R4J) $(DGF) $(SP1F) $(VB7) -o build/d7/panel.o panel.s
	$(D7CFG) panel.cfg > build/d7/panel.cfg
	$(LD65) -C build/d7/panel.cfg -o build/d7/panel.bin build/d7/panel.o

build/d7/objs.bin: build/objs.bin objs.s objs.cfg vbxe.inc | build/d7
	$(CA65) $(HRFLAGS) $(DBG) $(SP1F) $(VB7) -o build/d7/objs.o objs.s
	$(D7CFG) objs.cfg > build/d7/objs.cfg
	$(LD65) -C build/d7/objs.cfg -o $@ build/d7/objs.o

build/d7/opt.bin: build/opt.bin opt.s opt.cfg vbxe.inc | build/d7
	$(CA65) -g -I . $(SNDFLAGS) $(DBG) $(DGF) $(SH8) $(VB7) -o build/d7/opt.o opt.s
	$(D7CFG) opt.cfg > build/d7/opt.cfg
	$(LD65) -C build/d7/opt.cfg -o $@ build/d7/opt.o

build/d7/ttl.bin: build/ttl.bin ttl.s ttl.cfg vbxe.inc | build/d7
	$(CA65) -g -I . $(DBG) $(SH8) $(CRF) $(VB7) -o build/d7/ttl.o ttl.s
	$(D7CFG) ttl.cfg > build/d7/ttl.cfg
	$(LD65) -C build/d7/ttl.cfg -o $@ build/d7/ttl.o

build/d7/brf.bin: build/brf.bin brf.s brf.cfg vbxe.inc | build/d7
	$(CA65) -g $(DBG) $(DGF) $(VB7) -o build/d7/brf.o brf.s
	$(D7CFG) brf.cfg > build/d7/brf.cfg
	$(LD65) -C build/d7/brf.cfg -o $@ build/d7/brf.o

build/d7/dcr.bin: build/dcr.bin dcr.s dcr.cfg vbxe.inc | build/d7
	$(CA65) -g -I . $(DGF) $(VB7) -o build/d7/dcr.o dcr.s
	$(D7CFG) dcr.cfg > build/d7/dcr.cfg
	$(LD65) -C build/d7/dcr.cfg -o $@ build/d7/dcr.o

build/d7/ms.bin: build/ms.bin ms.s ms.cfg vbxe.inc | build/d7
	$(CA65) -g -I . $(MSFLAGS) $(DBG) $(DGF) $(VB7) -o build/d7/ms.o ms.s
	$(D7CFG) ms.cfg > build/d7/ms.cfg
	$(LD65) -C build/d7/ms.cfg -o $@ build/d7/ms.o

build/d7/snd.bin: build/snd.bin snd.s snd.cfg settings.inc hw.inc vbxe.inc build/hook0syms.inc build/cvxrest.sel | build/d7
	$(CA65) -I . $(SNDFLAGS) $(DBG) $(DGF) $(CVR) $(SH8) $(VB7) -o build/d7/snd.o snd.s
	$(D7CFG) snd.cfg > build/d7/snd.cfg
	$(LD65) -C build/d7/snd.cfg -o $@ build/d7/snd.o

build/d7/intro.bin: build/intro.bin intro.s intro.cfg vbxe.inc | build/d7
	$(CA65) -g -I . $(DGF) $(VB7) -o build/d7/intro.o intro.s
	$(D7CFG) intro.cfg > build/d7/intro.cfg
	$(LD65) -C build/d7/intro.cfg -o $@ build/d7/intro.o

build/d7/side_launch.bin: build/side_launch.bin launch_side.s launch.cfg vbxe.inc build/d7/hook0.bin build/d7/hook0.bin.hi build/d7/tbd.bin | build/d7
	$(CA65) $(LSFLAGS) $(VB7) -o build/d7/side_launch.o launch_side.s
	$(D7CFG) launch.cfg > build/d7/launch.cfg
	$(LD65) -C build/d7/launch.cfg -o $@ build/d7/side_launch.o

VB_UNITS = side_launch.bin hires.bin hires.bin.2 hires.bin.3 hires.bin.4 hires.bin.5 pilot.bin pilotf.bin pilotb.bin pilotx.bin pilota.bin alien.bin \
           saucer.bin panel.bin panelx.bin objs.bin opt.bin ttl.bin brf.bin dcr.bin intro.bin ms.bin snd.bin
build/vbreloc.bin: mkreloc.py mkcar.py $(wildcard *.s *.inc) $(addprefix build/,$(VB_UNITS)) $(addprefix build/d7/,$(VB_UNITS))
	python3 -I mkreloc.py $@

# --- the game payload (the 64K handover image and the RAM disk) ---
SIDE_STATE ?= ../analysis/handover.altstate2
# The RAM disk is built from the ATX, not analysis/disk.bin: the game reads
# the ATX's own sector payloads (that body is byte-identical to the loader's
# copy of boot sector 8 at $0400), while disk.bin is the Epyx (US) release
# and makes the game show the wrong level/demo texts. Fall back to disk.bin
# only when the ATX is not on this machine (wildcard cannot see the spaces
# in $(ATX), so test the pattern).
ifneq ($(wildcard ../Rescue*.atx),)
RAMDISK = build/disk_atx.bin
else
RAMDISK = ../analysis/disk.bin
endif

build:
	mkdir -p build

# diskless sector reader: both copies of the game's $0406/$BB86 loop JML here
build/disk_side.bin build/disk_side.lbl &: disk_side.s disk_side.cfg | build
	$(CA65) -g -o build/disk_side.o disk_side.s
	$(LD65) -C disk_side.cfg -Ln build/disk_side.lbl -o build/disk_side.bin build/disk_side.o

# DISKTEST=1|2: disk feasibility test in the launcher (see launch_side.s);
# not tracked by make: rm build/side_launch.bin before changing it.
LSFLAGS = $(if $(DISKTEST),-D DISKTEST=$(DISKTEST),)

build/scores.atr: mkatr.py | build
	python3 -I mkatr.py $@

build/side_launch.bin: launch_side.s launch.cfg vbxe.inc build/hr.inc build/hrvram.bin build/tab.bin build/coef.bin build/hires.bin build/installer_hr.bin build/hook0.bin build/disk_side.bin build/tbd.bin | build
	$(CA65) $(LSFLAGS) -o build/side_launch.o launch_side.s
	$(LD65) -C launch.cfg -m build/side_launch.map -o $@ build/side_launch.o

# The payload comes from a save state at the loader handover (gitignored, like
# the ATX). When the state is not on this machine, the existing build/side
# files are used as they are (they are not regenerable without the game).
build/disk_atx.bin: mkatxdisk.py ../analysis/atx.py | build
	python3 -I mkatxdisk.py "$(ATX)" $@

ifneq ($(wildcard $(SIDE_STATE)),)
build/side/rfgame.64k build/side/rfdisk.bin build/side/rfdisk2.bin &: mk_side.py $(SIDE_STATE) $(RAMDISK) build/disk_side.lbl | build
	DISK=$(RAMDISK) python3 -I mk_side.py $(SIDE_STATE) build/side
endif

# --- cartridge launcher (MaxFlash 8Mbit / AtariMax 1MB, CAR type 75) ---
# Everything the build needs is inside the cart image: the launcher, the 64K
# game handover image, the RAM disk, hires.bin. car_boot.s copies the chunks
# into their high-memory destinations, then starts the
# launcher at $2E00. Two passes: the boot code assembles with the chunk table.
build/car_table.inc: mkcar.py build/side_launch.bin build/side/rfgame.64k build/side/rfdisk.bin build/side/rfdisk2.bin build/hires.bin build/hires.bin.3 build/hires.bin.4 build/hires.bin.5 build/bgl.bin build/pilot.bin build/pilotf.bin build/pilotb.bin build/pilotx.bin build/pilota.bin build/alien.bin build/alien2.bin build/saucer.bin build/panel.bin build/panelx.bin build/proj.bin build/proj.bin.2 build/scene.bin build/objs.bin build/hwd.bin build/snd.bin build/opt.bin build/ttl.bin build/ttlh.bin build/ttlc.bin build/credits.sel build/music.bin build/cvx.bin build/sio.bin build/intro.bin build/brf.bin build/dcr.bin build/hud.img build/dash.img build/ahbank.img build/ladder.img build/tail.bin build/tbimg.bin build/drimg.bin build/drnew.bin build/drdk.bin build/dkgrow.bin build/aptail.bin build/ms.bin build/dkship.bin | build
	python3 -I mkcar.py --table $@

build/car_boot.bin: car_boot.s car.cfg cpuchk.inc hw.inc build/car_table.inc | build
	$(CA65) -o build/car_boot.o car_boot.s
	$(LD65) -C car.cfg -o $@ build/car_boot.o

build/rfgame.car: mkcar.py build/car_boot.bin build/car_table.inc
	python3 -I mkcar.py --rom $@

car: build/rfgame.car
	@echo "cartridge image: build/rfgame.car"

# FujiNet release, F3: the loader ATR (fuji.s: OS boot -> polled SIO with HSIO reads the payload, CRC-32, results on screen; on
# CHECKSUM OK it unpacks the units like car_boot.s and starts the launcher).  The payload is the cart ROM's banks 1.. (mkcar.py --fuji,
# from the same plan as build/rfgame.car); fuji.s includes the unit table.
build/fuji_pay.bin: mkcar.py build/car_table.inc
	python3 -I mkcar.py --fuji $@

build/fuji1.bin build/fuji2.bin build/fuji.lbl &: fuji.s fuji.cfg cpuchk.inc hw.inc build/car_table.inc | build
	$(CA65) -g $(if $(FJFAULT),-D FJFAULT=$(FJFAULT)) $(if $(FJDIV),-D FJDIV=$(FJDIV)) -o build/fuji.o fuji.s
	$(LD65) -C fuji.cfg -Ln build/fuji.lbl -o build/fuji1.bin build/fuji.o

build/rffuji.atr: mkfuji.py build/fuji1.bin build/fuji2.bin build/fuji_pay.bin build/car_table.inc
	python3 -I mkfuji.py build/fuji_pay.bin build/fuji1.bin build/fuji2.bin build/car_table.inc $@

fuji: build/rffuji.atr
	@echo "FujiNet loader ATR: build/rffuji.atr"

run_car: build/rfgame.car
	altirra /nosingleinstance /cart "Z:$(CURDIR)/build/rfgame.car"

# the Antonia 2 / VBXE probe cartridge (SPEED-PLAN 0.3), separate from the game
probe_car: build/probe.car
	@echo "probe cartridge: build/probe.car"

build/probe.car: probe.s probe.cfg probe_lib.inc mkprobe.py | build
	$(CA65) -o build/probe.o probe.s
	$(LD65) -C probe.cfg -o build/probe.bin build/probe.o
	python3 -I mkprobe.py build/probe.bin $@

run_probe: build/probe.car
	altirra /nosingleinstance /cart "Z:$(CURDIR)/build/probe.car"

# the divide probe cartridge (SPEED-PLAN 1.1): 6502 / native / HW MUL-DIV
probe2_car: build/probe2.car
	@echo "probe cartridge: build/probe2.car"

build/probe2.car: probe2.s probe2.cfg probe_lib.inc mkprobe.py | build
	$(CA65) -o build/probe2.o probe2.s
	$(LD65) -C probe2.cfg -o build/probe2.bin build/probe2.o
	python3 -I mkprobe.py build/probe2.bin $@

run_probe2: build/probe2.car
	altirra /nosingleinstance /cart "Z:$(CURDIR)/build/probe2.car"

# the PokeyMAX probe cartridge (docs/kb/12-pokeymax.md): detection + sample tests
probe3_car: build/rfprobe3.car
	@echo "probe cartridge: build/rfprobe3.car"

build/snd3.bin build/snd3.inc: mksnd3.py | build
	python3 -I mksnd3.py build/snd3.bin build/snd3.inc

build/rfprobe3.car: probe3.s probe3.cfg mkprobe3.py build/snd3.bin build/snd3.inc | build
	$(CA65) -I build -o build/probe3.o probe3.s
	$(LD65) -C probe3.cfg -o build/probe3.bin build/probe3.o
	python3 -I mkprobe3.py build/probe3.bin build/snd3.bin $@

run_probe3: build/rfprobe3.car
	altirra /nosingleinstance /cart "Z:$(CURDIR)/build/rfprobe3.car"

# the blitter BUSY probe cartridge (analysis/art1/PROBE4-notes.md): BUSY right after START, a start while busy
probe4_car: build/probe4.car
	@echo "probe cartridge: build/probe4.car"

build/probe4.car: probe4.s probe4.cfg mkprobe.py | build
	$(CA65) -o build/probe4.o probe4.s
	$(LD65) -C probe4.cfg -m build/probe4.map -o build/probe4.bin build/probe4.o
	python3 -I mkprobe.py build/probe4.bin $@

# the blitter START-after-list probe cartridge (analysis/art1/PROBE5-notes.md): a START right after a chained list
probe5_car: build/probe5.car
	@echo "probe cartridge: build/probe5.car"

build/probe5.car: probe5.s probe5.cfg mkprobe.py | build
	$(CA65) -o build/probe5.o probe5.s
	$(LD65) -C probe5.cfg -m build/probe5.map -o build/probe5.bin build/probe5.o
	python3 -I mkprobe.py build/probe5.bin $@

test_hr.altstat2: mkstate_hr.py build/hrvram.bin build/bgl.bin build/hook0.bin build/hires.bin build/hires.bin.3 build/hires.bin.4 build/hires.bin.5 build/hrpatch.json build/tab.bin build/tbd.bin build/pilot.bin build/saucer.bin build/panel.bin build/panelx.bin build/proj.bin build/proj.bin.2 build/scene.bin build/objs.bin build/hud.img build/dash.img build/ahbank.img build/ladder.img build/tail.bin build/tbimg.bin build/drimg.bin build/drnew.bin
	$(HRSTATE) python3 -I mkstate_hr.py $(STATE) $@

run_hr: test_hr.altstat2
	altirra "Z:$(CURDIR)/test_hr.altstat2"

# frame rate / profile readings over 10 s (build with HRFLAGS="-D FPS -D PROF")
measure_hr: test_hr.altstat2
	sh measure.sh test_hr.altstat2

clean:
	rm -rf build test.altstat2 test_hr.altstat2

.PHONY: FORCE all fuji scores run_hr measure_hr car run_car probe_car run_probe probe2_car run_probe2 probe3_car run_probe3 probe4_car probe5_car clean
