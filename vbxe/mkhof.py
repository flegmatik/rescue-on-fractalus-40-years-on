#!/usr/bin/env python3
"""mkhof.py [OUT] - the built-in Hall of Fame table (O5 + H3), build/hof.bin (160 bytes = 10 entries x 16).

Only the community records of the Atari 8-bit scene (the archive's score.txt: McKong 213,829 from level 16 to 28; jblenkle 129,153
from level 1; jblenkle 101,237; adam242 99,714; adam242 72,307 reaching level 12); nothing is invented, unknown levels are 0.
Entry (16 bytes): +0..+7 name (ASCII upper case, space padded), +8..+10 score = 6 BCD digits, high byte first, +11 start level
(0 unknown), +12 level reached (0 unknown), +13 flags (0 empty slot, bit 0 community seed, bit 1 local score), +14..+15 0.
sio.s (bank $29) includes the file as the in-RAM table; the same 160 bytes are the table part of the scores file RFSCORES.DAT.

mkhof.py --disk OUT.atr            a fresh single-density DOS 2 data disk (no DOS files) holding only RFSCORES.DAT (default options, the seed)
mkhof.py --convert OLD.atr OUT.atr the same with the record + table of an old raw-sector scores disk (format 1: sectors 1-3)
mkhof.py --check ATR...            parse SD DOS 2 disks: every file's chain (file numbers, counts), and RFSCORES.DAT's content

RFSCORES.DAT (format 2, 187 bytes): +0..+7 "RFSCORES", +8 version 2, +9 0, +10..+25 the options record (settings.inc SET_SAVE_LEN bytes from
SET_BASE), +26..+185 the table, +186 checksum over +0..+185 (8-bit sum with end-around carry, seeded $A5: sio.s's).  Written by DOS 2 rules:
125 data bytes a sector, +125 = file number << 2 | next sector >> 8, +126 = next sector low, +127 = the sector's data bytes.
DOS 2 layout (Mapping the Atari; checked against Altirra's Additions.atr): VTOC sector 360 (+0 2, +1/+2 total 707, +3/+4 free, +10.. bitmap,
bit set = free, MSB first = sector 0), directory 361-368 (8 x 16-byte entries: flag, count, start, name 8, ext 3).
"""
import os
import re
import struct
import sys

SEED = [  # name, score, start, reached
    ("MCKONG", 213829, 16, 28),
    ("JBLENKLE", 129153, 1, 0),
    ("JBLENKLE", 101237, 0, 0),
    ("ADAM242", 99714, 0, 0),
    ("ADAM242", 72307, 0, 12),
]


def bcd3(n):
    s = "%06d" % n
    return bytes((int(s[i]) << 4) | int(s[i + 1]) for i in (0, 2, 4))


def entry(name, score, start, reached, flags):
    assert len(name) <= 8 and name == name.upper() and name.isascii()
    return name.ljust(8).encode("ascii") + bcd3(score) + bytes((start, reached, flags, 0, 0))


def build():
    t = b"".join(entry(n, s, a, r, 1) for n, s, a, r in SEED)
    t += bytes(16 * (10 - len(SEED)))
    assert len(t) == 160
    return t


# ---------------------------------------------------------------- the scores file and the DOS 2 disk
SECS, SSIZE, DATA = 720, 128, 125
VTOC, DIR0, DIRN = 360, 361, 8
CSSEED = 0xA5
MAGIC = b"RFSCORES"
FVER = 2
FLEN = 187
NAME, EXT = b"RFSCORES", b"DAT"
SAVE_LEN = 16


def csum(data, seed=CSSEED):
    a = seed
    for b in data:
        a += b
        if a > 255:
            a = (a & 255) + 1  # end-around carry (sio.s sumr: adc, adc #0)
    return a


def settings_consts():
    """SET_MAGIC_V / SET_VER_V / MUS_AUTO from settings.inc (the values snd_init writes)."""
    txt = open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "settings.inc")).read()
    c = {}
    for k in ("SET_MAGIC_V", "SET_VER_V", "MUS_AUTO", "SET_SAVE_LEN"):
        m = re.search(r"^%s\s*=\s*(\$[0-9A-Fa-f]+|\d+)" % k, txt, re.M)
        assert m, k
        v = m.group(1)
        c[k] = int(v[1:], 16) if v.startswith("$") else int(v)
    assert c["SET_SAVE_LEN"] == SAVE_LEN
    return c


def default_record():
    """The settings block's saved part as snd.s snd_init sets it: magic, version, MUSIC AUTO, POKEY volume 15, Covox volume 15,
    COVOX AUTO (0), 10 reserved zeros.  applyrec (sio.s) accepts it, so a fresh disk loads the defaults."""
    c = settings_consts()
    rec = bytes((c["SET_MAGIC_V"], c["SET_VER_V"], c["MUS_AUTO"], 15, 15, 0)) + bytes(10)
    assert len(rec) == SAVE_LEN
    return rec


def mkfile(rec, table):
    assert len(rec) == SAVE_LEN and len(table) == 160
    f = MAGIC + bytes((FVER, 0)) + rec + table
    f += bytes((csum(f),))
    assert len(f) == FLEN
    return f


def sec(img, n):
    o = 16 + (n - 1) * SSIZE
    return img[o:o + SSIZE]


def putsec(img, n, data):
    assert len(data) == SSIZE and 1 <= n <= SECS
    o = 16 + (n - 1) * SSIZE
    img[o:o + SSIZE] = data


def mkdisk(filedata):
    """A fresh SD DOS 2 data disk: sectors 1-3 zero (no DOS), the file at sectors 4.. (where DOS 2 puts a disk's first file), entry 0."""
    size = SECS * SSIZE
    para = size // 16
    img = bytearray(struct.pack("<HHHB", 0x0296, para & 0xFFFF, SSIZE, para >> 16) + bytes(9) + bytes(size))
    chunks = [filedata[i:i + DATA] for i in range(0, len(filedata), DATA)]
    first = 4
    fno = 0
    for k, ch in enumerate(chunks):
        n = first + k
        nxt = n + 1 if k + 1 < len(chunks) else 0
        putsec(img, n, ch.ljust(DATA, b"\0") + bytes(((fno << 2) | (nxt >> 8), nxt & 255, len(ch))))
    used = set(range(0, 4)) | set(range(VTOC, DIR0 + DIRN)) | set(range(first, first + len(chunks)))
    bm = bytearray(90)
    for s_ in range(0, SECS):  # sector 720 is not mapped (DOS 2: sectors 1..719)
        if s_ not in used:
            bm[s_ >> 3] |= 0x80 >> (s_ & 7)
    free = sum(bin(b).count("1") for b in bm)
    vt = bytearray(SSIZE)
    vt[0] = 2
    vt[1:3] = struct.pack("<H", 707)
    vt[3:5] = struct.pack("<H", free)
    vt[10:100] = bm
    putsec(img, VTOC, bytes(vt))
    d = bytearray(SSIZE)
    d[0:16] = bytes((0x42,)) + struct.pack("<HH", len(chunks), first) + NAME.ljust(8) + EXT.ljust(3)
    putsec(img, DIR0, bytes(d))
    return img, free


def chain(img, start, fno, maxs=SECS):
    """Follows a DOS 2 file's chain: [(sector, count, data)], checks the file number and the counts; raises on a bad chain."""
    out = []
    n = start
    seen = set()
    while n:
        if n < 1 or n > SECS or n in seen or len(out) > maxs:
            raise ValueError("bad chain sector %d" % n)
        seen.add(n)
        b = sec(img, n)
        if (b[125] >> 2) != fno:
            raise ValueError("sector %d: file number %d, expected %d" % (n, b[125] >> 2, fno))
        cnt = b[127]
        if cnt > DATA:
            raise ValueError("sector %d: count %d" % (n, cnt))
        out.append((n, cnt, bytes(b[:cnt])))
        n = ((b[125] & 3) << 8) | b[126]
    return out


def directory(img):
    """[(fno, flag, count, start, name)] of the in-use entries (stops at a never-used one)."""
    hdr = img[:16]
    if hdr[0:2] != b"\x96\x02" or struct.unpack("<H", hdr[4:6])[0] != SSIZE:
        raise ValueError("not a single-density ATR")
    out = []
    for i in range(DIRN * 8):
        b = sec(img, DIR0 + i // 8)
        e = b[(i % 8) * 16:(i % 8) * 16 + 16]
        if e[0] == 0:
            break
        if e[0] & 0x80 or not e[0] & 0x40:
            continue
        cnt, start = struct.unpack("<HH", e[1:5])
        out.append((i, e[0], cnt, start, (e[5:13].rstrip() + b"." + e[13:16].rstrip()).decode("ascii", "replace")))
    return out


def checkdisk(img, verbose=True):
    """Every file's chain against its directory entry, then RFSCORES.DAT: (rec, table) or None."""
    found = None
    for fno, flag, cnt, start, name in directory(img):
        ch = chain(img, start, fno)
        if len(ch) != cnt:
            raise ValueError("%s: chain %d sectors, directory %d" % (name, len(ch), cnt))
        if verbose:
            print("  %-12s file %2d  %3d sectors from %3d  %6d bytes  chain ok" % (name, fno, cnt, start, sum(c for _, c, _ in ch)))
        if name == "RFSCORES.DAT" and found is None:
            data = b"".join(d for _, _, d in ch)
            if len(data) < FLEN:
                raise ValueError("RFSCORES.DAT: %d bytes" % len(data))
            f = data[:FLEN]
            if f[:8] != MAGIC or f[8] != FVER:
                raise ValueError("RFSCORES.DAT: magic / version")
            if csum(f[:FLEN - 1]) != f[FLEN - 1]:
                raise ValueError("RFSCORES.DAT: checksum")
            found = (f[10:26], f[26:186], [s_ for s_, _, _ in ch])
    vt = sec(img, VTOC)
    free = sum(bin(b).count("1") for b in vt[10:100])
    if verbose:
        print("  VTOC: total %d, free %d (bitmap %d)" % (struct.unpack("<H", vt[1:3])[0], struct.unpack("<H", vt[3:5])[0], free))
    if struct.unpack("<H", vt[3:5])[0] != free:
        raise ValueError("VTOC free count %d, bitmap %d" % (struct.unpack("<H", vt[3:5])[0], free))
    return found


def readold(path):
    """An old raw scores disk (format 1, sio.s before item 9): sector 1 +$10 magic, +$18 version 1, +$20 record, +$7F checksum
    over +$10..+$7E; sectors 2-3 the table, sector 3 +$7F the checksum of the 160 bytes."""
    img = open(path, "rb").read()
    if img[0:2] != b"\x96\x02":
        raise SystemExit("%s: not an ATR" % path)
    s1 = sec(img, 1)
    if s1[0x10:0x18] != MAGIC:
        raise SystemExit("%s: sector 1 has no RFSCORES magic: not an old scores disk" % path)
    if s1[0x18] != 1:
        raise SystemExit("%s: format version %d, expected 1" % (path, s1[0x18]))
    if csum(s1[0x10:0x7F]) != s1[0x7F]:
        raise SystemExit("%s: sector 1 checksum bad" % path)
    rec = bytes(s1[0x20:0x20 + SAVE_LEN])
    t = sec(img, 2) + sec(img, 3)
    if csum(t[:160]) != t[0xFF]:
        raise SystemExit("%s: table checksum bad (sectors 2-3)" % path)
    c = settings_consts()
    if rec[0] != c["SET_MAGIC_V"] or rec[1] != c["SET_VER_V"]:
        print("warning: %s: the options record has magic/version %02X/%02X: the game will use its defaults" % (path, rec[0], rec[1]))
    return rec, bytes(t[:160])


def writedisk(out, rec, table):
    img, free = mkdisk(mkfile(rec, table))
    got = checkdisk(img, verbose=False)
    assert got and got[0] == rec and got[1] == table and got[2] == [4, 5] and free == 705
    os.makedirs(os.path.dirname(out) or ".", exist_ok=True)
    with open(out, "wb") as f:
        f.write(img)
    print(out, len(img), "bytes: RFSCORES.DAT at sectors 4-5, free", free)
    checkdisk(img)


if __name__ == "__main__":
    a = sys.argv[1:]
    if a and a[0] == "--disk":
        writedisk(a[1], default_record(), build())
    elif a and a[0] == "--convert":
        rec, table = readold(a[1])
        writedisk(a[2], rec, table)
    elif a and a[0] == "--check":
        bad = 0
        for p in a[1:]:
            print(p)
            try:
                got = checkdisk(open(p, "rb").read())
                print("  RFSCORES.DAT:", "record %s, table ok, sectors %s" % (got[0].hex(), got[2]) if got else "none")
            except ValueError as e:
                print("  BAD:", e)
                bad = 1
        sys.exit(bad)
    else:
        out = a[0] if a else "build/hof.bin"
        os.makedirs(os.path.dirname(out) or ".", exist_ok=True)
        with open(out, "wb") as f:
            f.write(build())
        print(out, 160, "bytes")
