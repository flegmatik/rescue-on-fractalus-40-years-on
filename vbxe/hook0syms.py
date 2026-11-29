"""hook0syms.py - export hook0 entry points from build/hook0.lbl to build/hook0syms.inc (run in vbxe/)."""
want = {"body", "hb092", "hfstart", "hfend1", "hfend2", "nmi_native", "chain", "vbi", "spin", "hsky", "hobj", "nobj", "nmit", "happr", "apon", "apshow", "apinit", "tbrev", "drstep", "dockview", "ckon", "fcnt", "objf", "hsx", "defer", "opg", "xdl_l", "xdl_m", "prv", "vbsv", "vbsx"}
out = ["; generated from hook0.lbl - do not edit"]
for line in open("build/hook0.lbl"):
    parts = line.split()
    if len(parts) >= 3 and parts[2].lstrip(".") in want:
        out.append(f"H0_{parts[2].lstrip('.').upper()} = ${int(parts[1], 16):04X}")
open("build/hook0syms.inc", "w").write("\n".join(out) + "\n")
