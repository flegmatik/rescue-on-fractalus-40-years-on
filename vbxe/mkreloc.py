"""
mkreloc.py - the VBXE page relocation list (hardware detection step 2, PROJECT.md "Hardware detection").

Every unit that addresses the VBXE includes vbxe.inc and is assembled twice (Makefile): build/<unit> with VBPAGE = $D6 (the cart's
bytes) and build/d7/<unit> with VBPAGE = $D7.  This script diffs each pair and writes the list of every byte that must become $D7 when
hwd.s finds the VBXE at $D740 (hwd.s incbin's the list and STORES $D7 at each address at boot, before any of those bytes run).

    mkreloc.py build/vbreloc.bin

Asserts (the build stops otherwise):
  - the pairs have equal sizes; every differing byte is $D6 -> $D7 and the byte before it is in $40..$7F (a VBXE register's low byte:
    the high byte of an absolute / long operand); at least one difference per source (else it need not be assembled twice);
  - every unit listed here is a FILES unit of mkcar.py (the destinations come from there);
  - the guard: the set of sources that include vbxe.inc is exactly VBX_SOURCES (a new VBXE-using source must be added here and get
    its $D7 assembly in the Makefile); no source but the allowed ones has a literal VBXE register address ($D640..$D67F,
    $D740..$D77F) or defines a VB_* register itself.

List format (build/vbreloc.bin), per destination bank in ascending order:
    bank, count (16-bit), then count entries: a byte d = 1..255 (offset += d) or 0 + a 16-bit offset (offset = it; the first entry
    of a bank and gaps > 255); offsets ascending.  The list ends with a bank byte $FF.
"""
import os
import re
import struct
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import mkcar  # noqa: E402  (FILES: the units' destinations)

# the units assembled twice: FILES path -> the source that makes it.  The launcher (side_launch.bin) also carries hook0.bin /
# hook0.bin.hi / tbd.bin (incbin'd: its $D7 assembly incbin's their $D7 assemblies), which it copies to bank 1 after hwd ran.
UNITS = {
    "build/side_launch.bin": "launch_side.s",
    "build/hires.bin": "hires.s",
    "build/hires.bin.2": "hires.s",
    "build/hires.bin.3": "hires.s",
    "build/hires.bin.4": "hires.s",
    "build/hires.bin.5": "hires.s",
    "build/pilot.bin": "pilot.s",
    "build/pilotf.bin": "pilot.s",
    "build/pilotb.bin": "pilot.s",
    "build/pilotx.bin": "pilot.s",
    "build/pilota.bin": "pilot.s",
    "build/alien.bin": "pilot.s",
    "build/saucer.bin": "saucer.s",
    "build/panel.bin": "panel.s",
    "build/panelx.bin": "panel.s",
    "build/objs.bin": "objs.s",
    "build/opt.bin": "opt.s",
    "build/ttl.bin": "ttl.s",
    "build/intro.bin": "intro.s",
    "build/brf.bin": "brf.s",
    "build/dcr.bin": "dcr.s",
    "build/ms.bin": "ms.s",
    "build/snd.bin": "snd.s",          # blank ANTIC step 3: the palette owner (pqd / pv_cb)
}
# every source that includes vbxe.inc (hook0.s / nmi816.inc / tbd.s reach the cart inside the launcher)
VBX_SOURCES = set(UNITS.values()) | {"hook0.s", "nmi816.inc", "tbd.s"}
# sources allowed to name VBXE registers literally: hwd.s probes both pages; the rest are not in the cart (probe carts, the
# save-state test bench's hook.s / init.s)
LITERAL_OK = {"hwd.s", "probe.s", "probe2.s", "probe3.s", "probe4.s", "probe5.s", "hook.s", "init.s", "vbxe.inc"}

LIT = re.compile(r"\$(?:00)?D[67][4-7][0-9A-Fa-f]\b")
DEF = re.compile(r"^\s*VB_[A-Za-z0-9_]+\s*(?:=|:=)\s*\$")
INC = re.compile(r'^\s*\.include\s+"vbxe\.inc"', re.M)


def code_part(line):
    """The line without its comment (no ';' inside the strings these checks care about)."""
    q = False
    for i, c in enumerate(line):
        if c == '"':
            q = not q
        elif c == ";" and not q:
            return line[:i]
    return line


def guard():
    srcs = sorted(f for f in os.listdir(HERE) if f.endswith((".s", ".inc")))
    inc = {f for f in srcs if f != "vbxe.inc" and INC.search(open(os.path.join(HERE, f)).read())}
    if inc != VBX_SOURCES:
        raise SystemExit(f"mkreloc: the sources including vbxe.inc {sorted(inc)} are not VBX_SOURCES {sorted(VBX_SOURCES)}: "
                         "a new / removed VBXE user needs its $D7 assembly (Makefile) and an entry here")
    bad = []
    for f in srcs:
        if f in LITERAL_OK:
            continue
        for n, line in enumerate(open(os.path.join(HERE, f)), 1):
            c = code_part(line)
            if LIT.search(c) or DEF.match(c):
                bad.append(f"{f}:{n}: {line.rstrip()}")
    if bad:
        raise SystemExit("mkreloc: literal VBXE register addresses / own VB_* equates (use vbxe.inc):\n  " + "\n  ".join(bad))


def main():
    if len(sys.argv) != 2:
        raise SystemExit("usage: mkreloc.py build/vbreloc.bin")
    guard()
    dest = {p: (b, o) for p, b, o in mkcar.FILES}
    for p in UNITS:
        if p not in dest:
            raise SystemExit(f"mkreloc: {p} is not a FILES unit of mkcar.py")
    byb = {}
    total = 0
    persrc = {}
    for p, (bank, off) in dest.items():
        if p not in UNITS:
            continue
        a = open(p, "rb").read()
        d7 = os.path.join("build", "d7", os.path.relpath(p, "build"))
        c = open(d7, "rb").read()
        if len(a) != len(c):
            raise SystemExit(f"mkreloc: {p} {len(a)} bytes, {d7} {len(c)}")
        diffs = [i for i in range(len(a)) if a[i] != c[i]]
        for i in diffs:
            if (a[i], c[i]) != (0xD6, 0xD7):
                raise SystemExit(f"mkreloc: {p} +${i:04X}: ${a[i]:02X} -> ${c[i]:02X} (only $D6 -> $D7 allowed)")
            if i == 0 or not 0x40 <= a[i - 1] <= 0x7F:
                raise SystemExit(f"mkreloc: {p} +${i:04X}: the byte before the $D6 is not a VBXE register's low byte")
        persrc[UNITS[p]] = persrc.get(UNITS[p], 0) + len(diffs)
        if off + len(a) > 0x10000:
            raise SystemExit(f"mkreloc: {p} crosses its bank")
        print(f"  {p:24s} bank ${bank:02X} ${off:04X}: {len(diffs):4d}")
        total += len(diffs)
        if diffs:
            byb.setdefault(bank, []).extend(off + i for i in diffs)
    for src, n in persrc.items():
        if not n:
            raise SystemExit(f"mkreloc: {src}: no VBXE address in its units (drop its $D7 assembly)")
    out = bytearray()
    for bank in sorted(byb):
        offs = sorted(byb[bank])
        assert len(set(offs)) == len(offs) and 0 < len(offs) < 0x10000 and bank != 0xFF
        out += struct.pack("<BH", bank, len(offs))
        prev = None
        for o in offs:
            if prev is not None and 0 < o - prev < 256:
                out.append(o - prev)
            else:
                out += struct.pack("<BH", 0, o)
            prev = o
    out.append(0xFF)
    open(sys.argv[1], "wb").write(out)
    print(f"vbreloc: {total} bytes $D6 -> $D7 in {len(byb)} banks "
          f"({' '.join(f'${b:02X}' for b in sorted(byb))}), list {len(out)} bytes")


if __name__ == "__main__":
    main()
