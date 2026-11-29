"""shift8.py - SHIFT8 (analysis/ntsc/SHIFT8-notes.md): the overlay picture 8 scan lines lower on every machine.

Every XDL used to start at scan line 8 (the overlay's first line) and cover lines 8..223; NTSC shows only 16..239, so the top 8
lines were cut. With SHIFT8 every XDL starts with LEAD, one entry XDLC_OVOFF | XDLC_MAPOFF | XDLC_RPTL 7 = the overlay off for
lines 8..15 (docs/kb/10-vbxe.md "XDL control word": RPTL repeats for x more lines; genhr.py's old tb_xdl_band used the same
first entry), so the picture lies on lines 16..231. XDL addresses stay; the bytes after the lead-in move by XP. The setting comes
from build/shift8.sel (the Makefile's SHIFT8, default 1; SHIFT8=0 = the old layout, byte for byte).
"""
import os

_SEL = os.path.join(os.path.dirname(os.path.abspath(__file__)), "build", "shift8.sel")


def _on():
    with open(_SEL) as f:                       # (written by the Makefile before any generator runs: a missing file is an error)
        return "SHIFT8=1" in f.read().split()


ON = _on()
LEAD = bytes([0x34, 0x00, 7]) if ON else b""    # OVOFF | MAPOFF | RPTL, (byte 2: 0), 7 more lines = lines 8..15 off
XP = len(LEAD)                                  # bytes before an XDL's first picture entry
OV0 = 16 if ON else 8                           # the picture's first scan line (VCOUNT = line / 2)
