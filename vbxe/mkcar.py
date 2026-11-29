"""
mkcar.py - build the cartridge image (MaxFlash 8Mbit / AtariMax 1MB, CAR
type 75, 128 x 8KB banks, bank 0 mapped at $A000-$BFFF after power-up).

The image holds everything the diskless build needs, so no SIDE2, disk or
D1: is used: the launcher, the 64K game handover image, the RAM disk,
hires.bin and pilot.bin (bank 5). car_boot.s unpacks the payloads to the
same high-memory destinations the SIDE2 stage used and then starts the
launcher at $2E00.

Two passes, because the boot routine needs the unit table before it is
assembled:

  mkcar.py --table build/car_table.inc     (also writes build/car_pack.bin)
  mkcar.py --rom   build/rfgame.car
  mkcar.py --fuji  build/fuji_pay.bin      (the FujiNet loader's payload: ROM banks 1..)

The payloads are stored LZ4-compressed where that saves space (see
"Packing" below); --rom decodes the finished image with a reference decoder
that mirrors car_boot.s and compares every file with its source before it
writes the .car.
"""
import os
import pickle
import struct
import sys

BANK = 8192
ROM_BANKS = 128                    # AtariMax 1MB
CAR_TYPE = 75                      # AtariMax 1MB (new), bank 0 at power-up

FILES = [                          # path, dest bank, dest offset
    ("build/side_launch.bin",  0, 0x2E00),   # launcher runs at $2E00 in bank 0
    ("build/side/rfgame.64k",  2, 0x0000),   # the game at the loader handover
    ("build/side/rfdisk.bin",  3, 0x0000),   # RAM disk, sectors 1-512
    ("build/side/rfdisk2.bin", 4, 0x0000),   # RAM disk, sectors 513-720
    ("build/hires.bin",        1, 0xA000),   # 2x renderer, bank 1
    ("build/hires.bin.3",      1, 0xD700),   # ... ap_copy and its table (CODE3)
    ("build/hires.bin.2",      1, 0xD800),   # ... its second part (CODE2)
    ("build/bgl.bin",          1, 0xF000),   # ... the background fill lists (copied to VRAM)
    ("build/pilot.bin",        5, 0x0000),   # rescue scene / stars / close-up, bank 5
    ("build/pilotf.bin",       5, 0xB600),   # ... the door camera's frames
    ("build/pilotb.bin",       5, 0xF000),   # ... and scene
    ("build/pilotx.bin",       5, 0xC900),   # ... the pilot thrown on his walk
    ("build/pilota.bin",       5, 0x6000),   # ... the alien attack's glass: the canopy's web and break (pilot.s ACODE, canopy.py)
    ("build/alien.bin",        6, 0xA000),   # the door camera's two endings (pilot.py XFR), bank 6 $A000
    ("build/saucer.bin",       7, 0x0000),   # the saucer at 2x (saucer.s, saucer.py)
    ("build/panel.bin",        7, 0xC000),   # the 2x instruments (panel.s)
    ("build/panelx.bin",       7, 0xBC00),   # ... its code past the end of bank 7 (panel.cfg PX: pvx)
    ("build/proj.bin",      0x10, 0x0000),   # the projection $9E70, native (proj.s)
    ("build/hires.bin.4",   0x10, 0x1000),   # the bay-door code (hires.s FAR), bank $10 after proj's $1000
    ("build/scene.bin",     0x10, 0x4000),   # the scene setup $9BA5, native (scene.s; after FAR's $1000-$3FFF)
    ("build/proj.bin.2",    0x10, 0xC000),   # proj.s PROJT: the quotient tree + result tables (C2a; after scene.bin)
    ("build/hires.bin.5",   0x4B, 0x0000),   # hires.s RSEG (RS1): hr_seg's subdivision and points, linear $4B0000 (a free bank: dkship ends in $4A, FujiNet's image is at $50..)
    ("build/hwd.bin",       0x30, 0x0000),   # the hardware detection (hwd.s: VBXE / POKEYs / Covox / high RAM, the boot summary and stop screens); linear $300000 (launch_side.s calls it first; its result block hw.inc)
    ("build/snd.bin",       0x12, 0x0000),   # the sound driver (snd.s: second-POKEY detection, OPTION, the music tick): jump table at $120000 (hook0.s PNL_VBI, launch_side.s)
    ("build/opt.bin",       0x24, 0x0000),   # the options page (opt.s: code, tables, the packed picture; mkopt.py); linear $240000 (snd.s calls it; its shadow picture is RAM bank $25; bank $23 is music.s's unpacked streams)
    ("build/ttl.bin",       0x2A, 0x0000),   # the title screen (ttl.s: its picture, the values' drawing, the VRAM borrow; mkttl.py); linear $2A0000 (the game's text VBI calls it through a stub at $9B5C, mkpatch.py; the shadow picture is bank $2A $4000.., the borrowed VRAM is saved in bank $2B)
    ("build/ttlh.bin",      0x2C, 0x0000),   # the Hall of Fame picture (mkttl.py: RLE of the stored rows + XDL, then the clean footer band); linear $2C0000, read by ttl.s with long addressing; RAM bank $2C stays this data
    ("build/music.bin",     0x22, 0x0000),   # the title music (music.s): player, packed POKEY streams (mkmusic.py); linear $220000 (hook: snd.s vbi_entry)
    ("build/cvx.bin",       0x26, 0x0000),   # the creature sounds (cvx.s: the CPU-fed Covox driver, mksnd.py's samples); linear $260000 (pilot.s calls it by long address; snd.s calls the sample clock from the VBI)
    ("build/intro.bin",     0x2D, 0x0000),   # the boot intro (intro.s: code, the RLE picture, the briefing drums; mkintro.py / mkmusic.py); linear $2D0000 (launch_side.s calls it once at boot; dead afterwards)
    ("build/sio.bin",       0x29, 0x0000),   # the scores disk (sio.s: polled SIO to D1:, the options record, the Hall of Fame table + its built-in seed; mkhof.py); linear $290000 (launch_side.s calls HOF_LOAD at boot, opt.s SAVE calls HOF_SAVE)
    ("build/brf.bin",       0x2E, 0x0000),   # the pilot brief over the first hangar after power-on (brf.s, mkbrf.py); linear $2E0000 (hires.s FAR calls it by jsl; its flag bst is 1 in this image: every power-on unpack sets it)
    ("build/dcr.bin",       0x2F, 0x0000),   # the DCR-8 recorder's tally (dcr.s, mkdcr.py): writes its image in VRAM; linear $2F0000 (hires.s fv_main and panel.s hmsq call it by jsl)
    ("build/objs.bin",      0x11, 0x0000),   # the landscape objects at 2x (objs.s, objs.py)
    ("build/hud.img",       0x13, 0x0000),   # the flight's HUD band and pillar strip (panel.s hudcp uploads it)
    ("build/dash.img",      0x14, 0x0000),   # the flight's dashboard (panel.s pdash uploads it, 4K a call)
    ("build/tail.bin",      0x16, 0x0000),   # the flight frame tail templates (hires.s cptail moves them)
    ("build/tbimg.bin",     0x17, 0x0000),   # the 2x tube image (panel.s ptbup uploads it into TB_BUF before each tube)
    ("build/ahbank.img",    0x18, 0x0000),   # the 11 baked AH images (ahbake.py; panel.s ahdraw copies rows of one into the dashboard)
    ("build/alien2.bin",    0x19, 0x0000),   # the alien's attack animation (alien2.py; pilot.s reads it with long addressing, banks $19-$1E)
    ("build/aptail.bin",    0x20, 0x4B91),   # the approach lists' tails (genhr.py ap_tail; hires.s ap_copy: source offsets HR_APTO0 / HR_APTO1 + $4000)
    ("build/drimg.bin",     0x40, 0x0000),   # the door picture, then its extension (genhr.py dr_base + dr_ext_data; linear $400000 = DR_BASE: hires.s dr_copy uploads it, launch_side.s drfill shows it at boot)
    ("build/drnew.bin",     0x42, 0x0000),   # the whole door, 164 lines (genhr.py dr_new_data; hires.s dr_copy's second pass uploads it into draw buffer 0 for the level scroll)
    ("build/drdk.bin",      0x43, 0x0000),   # the docking door's pre-scaled images and digit blocks (genhr.py dk_store; uploaded at the docking tube's start)
    ("build/dkgrow.bin",    0x45, 0x0000),   # docking step 4: the growing tunnel's tables, lists and shrunken copies (genhr.py gw_blob; hires.s gwupl uploads them during the stars)
    ("build/ms.bin",        0x46, 0x0000),   # the mothership docking: ms.s (uploads the ship's data, runs its steps; hires.s stsafe / tbsafe call it)
    ("build/dkship.bin",    0x47, 0x0000),   # ... its data (mship.py: the resident masks / XDLs / tiles, per step its list and blocks), banks $47..
    ("build/ladder.img",    0x15, 0x0000),   # the HUD ladders' sprites (panel.s ladup uploads them once)
]


def _credits():
    """CRED1: build/credits.sel (the Makefile's CREDITS switch) says CREDITS=1: the credits page's picture goes in"""
    try:
        return open("build/credits.sel").read().strip() == "CREDITS=1"
    except OSError:
        return False


if _credits():                     # (right after ttlh.bin: same bank; CREDITS=0 leaves the list, and so the image, as it was)
    FILES.insert([f[0] for f in FILES].index("build/ttlh.bin") + 1,
                 ("build/ttlc.bin", 0x2C, 0x4000))   # the credits page's picture (mkttl.py build_credits: RLE of the stored rows + XDL); linear $2C4000 (ttl.s CRB_OFF), read by ttl.s st12 with long addressing

# ---------------------------------------------------------------------------
# Packing. Every FILES entry is cut into "units". A unit lies inside one
# 64K destination bank and is stored either raw (<= 8K) or as an LZ4 block
# (<= 8K stored). Units never straddle a cart bank, so car_boot.s needs no
# bank switch inside a stream. Units are placed first-fit (largest first)
# into cart banks 1..127; the table lists them in file order, which is the
# decode order (a unit's matches may point at the earlier output of the same
# file in the same destination bank, never at other files).
#
# LZ4 block format (standard sequences: token = lit<<4 | (match-4), 255
# length extensions, 16-bit little-endian offset) with two relaxations the
# decoder relies on: there is no end-of-block marker and no last-5-literals
# rule; the decoder stops when the output reaches the unit's end address,
# after the literals or after a match.
#
# Table entry (8 bytes): dest bank, dest low, dest high, source bank (bit 7:
# raw), source low, source high ($A000-$BFFF window address), end low,
# end high (LZ: dest end address & $FFFF; raw: byte count).
# Bank 0 (the launcher at $2E00) is always raw: the boot copies it with a
# byte loop that skips the I/O page $D000-$D7FF.
# ---------------------------------------------------------------------------
LIMIT = BANK                       # max stored bytes of one unit
LITCAP = 7000                      # max literals of one sequence
DEPTH = 1024                        # hash chain depth
MINM = 4


def _mlen(d, a, b, mx):
    """Length of the common run d[a:] / d[b:] (a < b), up to mx; may overlap."""
    n = 0
    while n < mx:
        k = min(64, mx - n)
        if d[a + n:a + n + k] == d[b + n:b + n + k]:
            n += k
        else:
            while d[a + n] == d[b + n]:
                n += 1
            return n
    return n


def _ext(n):
    out = bytearray()
    n -= 15
    while n >= 255:
        out.append(255)
        n -= 255
    out.append(n)
    return out


def _seq(lits, mlen=None, off=0):
    nl = len(lits)
    tok = min(nl, 15) << 4
    if mlen is not None:
        tok |= min(mlen - MINM, 15)
    out = bytearray([tok])
    if nl >= 15:
        out += _ext(nl)
    out += lits
    if mlen is not None:
        out += struct.pack("<H", off)
        if mlen - MINM >= 15:
            out += _ext(mlen - MINM)
    return out


def compress_file(d, va0):
    """d: file bytes; va0: its linear dest address. Returns the unit list
    [(file_start, file_end, kind, stored)], kind 'lz' or 'raw'."""
    n = len(d)
    heads = {}                     # 4-byte key -> list of positions
    ins = [0]

    def insert_upto(p):
        while ins[0] < p:
            i = ins[0]
            if i + MINM <= n:
                heads.setdefault(d[i:i + MINM], []).append(i)
            ins[0] += 1

    def find(p, e, winlo):
        """best (len, off) at p, match len limited to e - p; None if < MINM"""
        if p + MINM > e:
            return None
        insert_upto(p)
        lst = heads.get(d[p:p + MINM])
        if not lst:
            return None
        best, boff = 0, 0
        mx = e - p
        c = 0
        for q in reversed(lst):
            if q < winlo or p - q > 65535:
                break
            c += 1
            if c > DEPTH:
                break
            if best < mx and d[q + best] != d[p + best]:
                continue
            m = _mlen(d, q, p, mx)
            if m > best:
                best, boff = m, p - q
                if best == mx:
                    break
        if best < MINM:
            return None
        return best, boff

    units = []

    def close(us, ue, cur):
        raw = ue - us
        if len(cur) >= raw and raw <= BANK:
            units.append((us, ue, "raw", bytes(d[us:ue])))
        else:
            units.append((us, ue, "lz", bytes(cur)))

    s = 0
    while s < n:
        e = min(n, s + (0x10000 - ((va0 + s) & 0xFFFF)))   # end of this dest bank
        winlo = s                  # matches stay inside this dest bank and file
        p = s
        ustart = s
        cur = bytearray()
        while p < e:
            ls = p
            q = p
            m = None
            while q < e and q - ls < LITCAP:
                m = find(q, e, winlo)
                if m:
                    m2 = find(q + 1, e, winlo) if q + 1 < e else None
                    if m2 and m2[0] > m[0] + 1:     # lazy: a longer match one byte later
                        m = None
                    else:
                        break
                q += 1
            if not m:                              # literals only: bank end or LITCAP
                sq = _seq(d[ls:q])
                if cur and len(cur) + len(sq) > LIMIT:
                    close(ustart, ls, cur)
                    ustart, cur = ls, bytearray()
                cur += sq
                p = q
                if p < e:                          # LITCAP: lits-only ends the unit
                    close(ustart, p, cur)
                    ustart, cur = p, bytearray()
                continue
            sq = _seq(d[ls:q], m[0], m[1])
            if cur and len(cur) + len(sq) > LIMIT:
                close(ustart, ls, cur)
                ustart, cur = ls, bytearray()
            cur += sq
            p = q + m[0]
        if p > ustart:
            close(ustart, p, cur)
        s = e
    return units


def lz_decode(stream, base, dst, yend):
    """Reference decoder for one unit: dst is the bank image (bytearray,
    written in place), base the unit's start offset in it; mirrors
    car_boot.s. Returns the end offset."""
    ip = 0
    op = base
    while True:
        tok = stream[ip]
        ip += 1
        nl = tok >> 4
        if nl == 15:
            while True:
                b = stream[ip]
                ip += 1
                nl += b
                if b != 255:
                    break
        if nl:
            dst[op:op + nl] = stream[ip:ip + nl]
            ip += nl
            op += nl
            if (op & 0xFFFF) == yend:
                return op
        off = stream[ip] | (stream[ip + 1] << 8)
        ip += 2
        ml = tok & 15
        if ml == 15:
            while True:
                b = stream[ip]
                ip += 1
                ml += b
                if b != 255:
                    break
        ml += MINM
        for k in range(ml):                    # forward byte copy (overlap = run)
            dst[op + k] = dst[op + k - off]
        op += ml
        if (op & 0xFFFF) == yend:
            return op


def plan():
    """Compress and place everything. Returns (entries, stats, fill):
    entries = [dict(path, dbank, doff, kind, stored, outlen, src, soff)] in
    decode order."""
    entries = []
    stats = []
    for path, dbank, doff in FILES:
        d = open(path, "rb").read()
        va0 = dbank * 0x10000 + doff
        if dbank == 0:
            p = 0
            while p < len(d):
                n = min(BANK, len(d) - p, 0x10000 - doff)
                # car_boot.s skips the I/O page by y range inside a chunk; it
                # cannot handle a bank-0 chunk that starts inside $D000-$D7FF.
                # ($01:$D000 is ordinary RAM: hires.bin.3 goes there.)
                if 0xD000 <= doff < 0xD800:
                    raise SystemExit(f"{path}: chunk starts inside the I/O page "
                                     f"(${doff:04X})")
                entries.append(dict(path=path, dbank=0, doff=doff, kind="raw",
                                    stored=d[p:p + n], outlen=n))
                p += n
                doff += n
            stats.append((path, len(d), len(d)))
            continue
        tot = 0
        for us, ue, kind, st in compress_file(d, va0):
            a = va0 + us
            entries.append(dict(path=path, dbank=a >> 16, doff=a & 0xFFFF, kind=kind,
                                stored=st, outlen=ue - us))
            tot += len(st)
        stats.append((path, len(d), tot))
    # first-fit decreasing into cart banks 1..127 (bank 0 is the boot bank)
    free = {b: BANK for b in range(1, ROM_BANKS)}
    fill = {b: 0 for b in range(1, ROM_BANKS)}
    for i in sorted(range(len(entries)), key=lambda i: -len(entries[i]["stored"])):
        e = entries[i]
        for b in range(1, ROM_BANKS):
            if free[b] >= len(e["stored"]):
                e["src"], e["soff"] = b, fill[b]
                fill[b] += len(e["stored"])
                free[b] -= len(e["stored"])
                break
        else:
            raise SystemExit("payload does not fit in the cart")
    return entries, stats, fill


def table_bytes(e):
    a = 0xA000 + e["soff"]
    if e["kind"] == "raw":
        end = e["outlen"]
    else:
        end = (e["doff"] + e["outlen"]) & 0xFFFF
    return bytes([e["dbank"], e["doff"] & 255, e["doff"] >> 8,
                  e["src"] | (0x80 if e["kind"] == "raw" else 0),
                  a & 255, a >> 8, end & 255, end >> 8])


def table_line(e):
    return "        .byte " + ", ".join(f"${b:02X}" for b in table_bytes(e))


def report(entries, stats, fill):
    tr = ts = 0
    for path, raw, st in stats:
        print(f"  {os.path.basename(path):16s} {raw:7d} -> {st:7d}")
        tr += raw
        ts += st
    used = sum(1 for b in fill if fill[b])
    nlz = sum(1 for e in entries if e["kind"] == "lz")
    print(f"  total {tr} -> {ts} bytes in {len(entries)} units ({nlz} LZ4); "
          f"cart banks used {used} of {ROM_BANKS - 1} (+ boot bank 0), "
          f"free {ROM_BANKS - 1 - used}; fill {sum(fill.values()) * 100 // (used * BANK)}%")


def write_table(path):
    entries, stats, fill = plan()
    open(path, "w").write("\n".join(table_line(e) for e in entries) + "\n")
    pk = os.path.join(os.path.dirname(path) or ".", "car_pack.bin")
    with open(pk, "wb") as f:
        pickle.dump((entries, stats, fill), f)
    report(entries, stats, fill)
    print(f"car table: {len(entries)} units -> {path}")


def verify(rom, entries):
    """Simulate the boot's unpacking from the ROM image and compare every
    file with its source."""
    mem = {}                                   # dest bank -> bytearray(65536)
    for e in entries:
        img = mem.setdefault(e["dbank"], bytearray(65536))
        off = e["src"] * BANK + e["soff"]
        st = rom[off:off + len(e["stored"])]
        assert st == e["stored"]
        if e["kind"] == "raw":
            img[e["doff"]:e["doff"] + e["outlen"]] = st
        else:
            end = lz_decode(st, e["doff"], img, (e["doff"] + e["outlen"]) & 0xFFFF)
            assert end == e["doff"] + e["outlen"], (e["path"], hex(e["doff"]))
    for path, dbank, doff in FILES:
        d = open(path, "rb").read()
        a = dbank * 0x10000 + doff
        for i in range(0, len(d), 0x10000):
            part = d[i:i + 0x10000]
            bk, lo = (a + i) >> 16, (a + i) & 0xFFFF
            m = min(len(part), 0x10000 - lo)
            assert mem[bk][lo:lo + m] == part[:m], f"{path}: bank {bk:02X} differs"
            if m < len(part):
                assert mem[bk + 1][0:len(part) - m] == part[m:], f"{path}: wrap differs"
    print("verify: every file reproduced byte-identically from the packed ROM")


def write_rom(path):
    boot = open("build/car_boot.bin", "rb").read()
    if len(boot) != BANK:
        raise SystemExit(f"build/car_boot.bin is {len(boot)} bytes, expected {BANK}")
    pk = os.path.join(os.path.dirname(path) or ".", "car_pack.bin")
    entries, stats, fill = pickle.load(open(pk, "rb"))
    tbl = [l for l in open("build/car_table.inc").read().split("\n") if l.strip()]
    if tbl != [table_line(e) for e in entries]:
        raise SystemExit("car_table.inc and car_pack.bin disagree: run mkcar.py --table again")
    rom = bytearray(b"\xff" * (ROM_BANKS * BANK))
    rom[0:BANK] = boot
    for e in entries:
        off = e["src"] * BANK + e["soff"]
        rom[off:off + len(e["stored"])] = e["stored"]
    verify(rom, entries)
    report(entries, stats, fill)
    hdr = b"CART" + struct.pack(">I", CAR_TYPE)
    hdr += struct.pack(">I", sum(rom) & 0xFFFFFFFF)
    hdr += b"\0\0\0\0"
    open(path, "wb").write(hdr + rom)
    print(f"CAR: {path} ({len(hdr) + len(rom)} bytes, type {CAR_TYPE})")


def write_fuji(path):
    """The FujiNet loader's payload (fuji.s F3, mkfuji.py): the cart ROM's banks 1.. up to the last byte any unit uses, built
    exactly as --rom builds them (bank 0, the boot bank, is left out: fuji.s carries its own unpacker and the table).  A unit's
    bytes are at payload offset (src - 1) x 8192 + (window address - $A000); the gaps between units are $FF as in the ROM."""
    pk = os.path.join(os.path.dirname(path) or ".", "car_pack.bin")
    entries, stats, fill = pickle.load(open(pk, "rb"))
    tbl = [l for l in open("build/car_table.inc").read().split("\n") if l.strip()]
    if tbl != [table_line(e) for e in entries]:
        raise SystemExit("car_table.inc and car_pack.bin disagree: run mkcar.py --table again")
    rom = bytearray(b"\xff" * (ROM_BANKS * BANK))
    for e in entries:
        off = e["src"] * BANK + e["soff"]
        rom[off:off + len(e["stored"])] = e["stored"]
    verify(rom, entries)
    end = max(e["src"] * BANK + e["soff"] + len(e["stored"]) for e in entries)
    open(path, "wb").write(rom[BANK:end])
    print(f"FujiNet payload: {path} ({end - BANK} bytes = cart banks 1..{(end - 1) // BANK})")


def main():
    if len(sys.argv) != 3 or sys.argv[1] not in ("--table", "--rom", "--fuji"):
        raise SystemExit("usage: mkcar.py --table OUT | --rom OUT | --fuji OUT")
    if sys.argv[1] == "--table":
        write_table(sys.argv[2])
    elif sys.argv[1] == "--fuji":
        write_fuji(sys.argv[2])
    else:
        write_rom(sys.argv[2])


if __name__ == "__main__":
    main()
