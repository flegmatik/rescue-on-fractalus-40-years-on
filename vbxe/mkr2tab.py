"""
mkr2tab.py - (R2) the band model's tables for hires.s r2calc (bank $4B, segment R2TAB; make R2CALC=1).

    python3 -I mkr2tab.py build/coef.bin build/r2tab.bin

The old hr_calc (hires.s, R2CALC=0) computes per channel c and band b, with bs / b1 / bt = TAB[c][$DD] /
TAB[c][$DA] / TAB[c][$DC] and its 8-bit software mul (exact 8 x 8 -> 16 product), shr7 (min(255, p >> 7)) and
mix (from moved towards vs by hi(|vs - from| * k)):
    sky     vs = shr7(KS[b] * bs)
    ridge   mix(b1, HP[b])
    terrain mix(shr7(KT[b] * bt), HT[b])
Every product there has one factor that is a per-band constant (coef.bin, loaded at $018300: KS, HP, KT, HT, 16 bytes
each), so each is a table lookup by (band, the other byte). Four blocks of BANDS pages, page b = band b, byte = the
other factor (0..255):
    SK  shr7(KS[b] * v)      KT  shr7(KT[b] * v)      MP  (d * HP[b]) >> 8      MT  (d * HT[b]) >> 8
r2calc reads them with X16 = b << 8 | v (B = the band, A = the byte, tax). The values are the old routines' results
by definition (exhaustive over the whole byte domain: analysis/speed/r2/ proves it in c816 against the old code).
"""
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import layer as L                                   # noqa: E402

BANDS = L.BANDS


def tables(coef):
    ks, hp, kt, ht = (coef[i * 16:i * 16 + BANDS] for i in range(4))
    out = bytearray()
    for k in ks:
        for v in range(256):
            out.append(min(255, (k * v) >> 7))
    for k in kt:
        for v in range(256):
            out.append(min(255, (k * v) >> 7))
    for k in hp:
        for d in range(256):
            out.append((d * k) >> 8)
    for k in ht:
        for d in range(256):
            out.append((d * k) >> 8)
    assert len(out) == 4 * BANDS * 256
    return bytes(out)


def main():
    src, dst = sys.argv[1], sys.argv[2]
    coef = open(src, "rb").read()
    assert len(coef) == 64, "coef.bin: KS, HP, KT, HT, 16 bytes each"
    data = tables(coef)
    with open(dst + ".new", "wb") as f:
        f.write(data)
    os.replace(dst + ".new", dst)


if __name__ == "__main__":
    main()
