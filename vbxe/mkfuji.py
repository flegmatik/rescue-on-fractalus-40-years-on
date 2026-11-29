#!/usr/bin/env python3
"""mkfuji.py PAYLOAD S1 S2 TABLE OUT - the FujiNet loader ATR (fuji.s F3; `make fuji` -> build/rffuji.atr).

PAYLOAD = build/fuji_pay.bin (the cart ROM's banks 1.., mkcar.py --fuji), S1 = fuji.s's OS-booted part (384 bytes, $0700),
S2 = its loader (at $2000, with the unpacker), TABLE = build/car_table.inc (only checked here: S2 includes it).  Double-density ATR:

  header (16 bytes, as mkatr.py): $96 $02, size / 16 (low word), sector size $0100, size / 16 (high byte), zeros
  sectors 1-3: 128 bytes each (S1; the usual DD ATR convention: the boot sectors are stored short, so the image is
                16 + 3 x 128 + (n - 3) x 256 bytes)
  sectors 4 .. 3 + n2: S2 (256 bytes each, n2 <= 25: fuji.cfg's S2, $2000-$38FF)
  sectors 4 + n2 ..:   the payload, 256 bytes a sector, the last one padded with zeros

Patched: S1 +9 = n2 (after the marker check at +10); S2 $2003 marker "RFPOC1", then $2009 payload length (4),
$200D CRC-32 (zlib, 4), $2011 first payload sector (2), $2013 payload sectors (2); little-endian.  Read: $2015 PAYBANK,
$2016 UNPBANK (fuji.s): every unit's destination bank (the table) must be below PAYBANK, the payload must end below UNPBANK, and
every unit's source (cart bank, window address) must lie inside the payload.
Not game-derived itself; the output carries the game payload (build/, untracked).
"""
import struct
import sys
import zlib

MARK = b"RFPOC1"


def main():
    payload_p, s1_p, s2_p, table_p, out = sys.argv[1:6]
    pay = open(payload_p, "rb").read()
    s1 = bytearray(open(s1_p, "rb").read())
    s2 = bytearray(open(s2_p, "rb").read())
    assert len(s1) == 384, len(s1)
    assert s1[0:2] == b"\x00\x03" and s1[6] == 0x4C and s1[10:16] == MARK, "S1 header / marker"
    n2 = (len(s2) + 255) // 256
    assert 1 <= n2 <= 25, n2
    assert s2[0] == 0x4C and s2[3:9] == MARK, "S2 marker"
    paybank, unpbank = s2[0x15], s2[0x16]
    tab = [[int(x.strip()[1:], 16) for x in l.split(".byte")[1].split(",")]
           for l in open(table_p).read().split("\n") if l.strip()]
    for t in tab:
        assert t[0] < paybank, "a destination bank $%02X >= PAYBANK $%02X" % (t[0], paybank)
        c, a = t[3] & 0x7F, t[4] | t[5] << 8
        assert 1 <= c and 0xA000 <= a < 0xC000, t
        assert (c - 1) * 8192 + a - 0xA000 < len(pay), "a unit's source lies outside the payload"
    assert unpbank > paybank + (len(pay) - 1) // 0x10000, "the payload reaches UNPBANK"
    assert unpbank < 0xFF
    psec = 4 + n2
    pcnt = (len(pay) + 255) // 256
    crc = zlib.crc32(pay) & 0xFFFFFFFF
    s1[9] = n2
    s2[9:21] = struct.pack("<IIHH", len(pay), crc, psec, pcnt)
    s2 += bytes(n2 * 256 - len(s2))
    body = bytes(s1) + bytes(s2) + pay + bytes(pcnt * 256 - len(pay))
    nsec = 3 + n2 + pcnt
    assert len(body) == 3 * 128 + (nsec - 3) * 256
    para = len(body) // 16
    assert len(body) % 16 == 0
    hdr = struct.pack("<HHHB", 0x0296, para & 0xFFFF, 256, para >> 16) + bytes(9)
    with open(out, "wb") as f:
        f.write(hdr + body)
    print("%s: %d sectors (S2 %d, payload %d from sector %d), payload %d bytes at $%02X0000-$%06X, CRC-32 %08X, %d bytes;"
          " %d units, destinations up to bank $%02X, unpacker in bank $%02X"
          % (out, nsec, n2, pcnt, psec, len(pay), paybank, paybank * 0x10000 + len(pay) - 1, crc, 16 + len(body),
             len(tab), max(t[0] for t in tab), unpbank))


if __name__ == "__main__":
    main()
