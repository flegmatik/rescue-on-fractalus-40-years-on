#!/bin/sh
# tools/mkmanual.sh - render the game manual to PDF (MAN1).
#
# Usage:
#   tools/mkmanual.sh [VERSION] --out FILE [--paper Letter|A4] [--html FILE]
#
#   VERSION     optional (e.g. 0.2): only checked against the text (a warning when the manual never
#               mentions v<VERSION>, i.e. its appendix was not updated for this release).
#   --out FILE  the PDF to write.
#   --paper     page size, default Letter (as the first manual PDF).
#   --html FILE also keep the intermediate HTML there.
#
# Source: docs/manual/forty-years-on.md and the pictures it names (docs/manual/cockpit-numbered.png,
# made by docs/manual/mkfigure.py). tools/mkmanual.py turns it into one self-contained HTML page
# (standard-library Python, no network); headless Chromium prints it. The running header and the
# "Page N of M" footer are CSS @page margin boxes, so Chromium's own header / footer is switched off.
#
# Repeatable: the PDF's CreationDate / ModDate (Info dictionary and XMP) are overwritten with a fixed
# date of the same length (SOURCE_DATE_EPOCH if set, else the last git commit time of docs/manual/,
# else of HEAD), so the
# same source and the same Chromium give the same bytes as far as Chromium allows.
#
# Needs: python3, chromium (CHROMIUM=... to use another binary). Never touches vbxe/.

set -eu

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
SRC=$ROOT/docs/manual/forty-years-on.md
OUT=
VER=
PAPER=Letter
KEEPHTML=
CHROMIUM=${CHROMIUM:-chromium}

while [ $# -gt 0 ]; do
    case $1 in
        --out)    [ $# -ge 2 ] || { echo "mkmanual: --out needs a file" >&2; exit 2; }; OUT=$2; shift 2 ;;
        --out=*)  OUT=${1#--out=}; shift ;;
        --paper)  [ $# -ge 2 ] || { echo "mkmanual: --paper needs a size" >&2; exit 2; }; PAPER=$2; shift 2 ;;
        --html)   [ $# -ge 2 ] || { echo "mkmanual: --html needs a file" >&2; exit 2; }; KEEPHTML=$2; shift 2 ;;
        -h|--help) sed -n '2,/^$/p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        -*)       echo "mkmanual: unknown option $1" >&2; exit 2 ;;
        *)        [ -z "$VER" ] || { echo "mkmanual: one VERSION only" >&2; exit 2; }; VER=${1#v}; shift ;;
    esac
done
[ -n "$OUT" ] || { echo "usage: $0 [VERSION] --out FILE [--paper Letter|A4] [--html FILE]" >&2; exit 2; }
command -v "$CHROMIUM" >/dev/null || { echo "mkmanual: $CHROMIUM not found" >&2; exit 1; }

TMP=$(mktemp -d "${TMPDIR:-/tmp}/mkmanual.XXXXXX")
trap 'rm -rf "$TMP"' EXIT INT TERM

if [ -n "$VER" ]; then
    python3 -I "$ROOT/tools/mkmanual.py" --version "$VER" --paper "$PAPER" "$SRC" "$TMP/manual.html"
else
    python3 -I "$ROOT/tools/mkmanual.py" --paper "$PAPER" "$SRC" "$TMP/manual.html"
fi
[ -z "$KEEPHTML" ] || cp "$TMP/manual.html" "$KEEPHTML"

# a private profile: no user data, no first-run, no network fetches (the page is self-contained)
"$CHROMIUM" --headless --disable-gpu --no-sandbox --no-first-run --no-default-browser-check \
    --user-data-dir="$TMP/profile" --disable-extensions --disable-background-networking \
    --no-pdf-header-footer --print-to-pdf="$TMP/manual.pdf" "file://$TMP/manual.html" >"$TMP/chromium.log" 2>&1 || {
    cat "$TMP/chromium.log" >&2; echo "mkmanual: chromium failed" >&2; exit 1; }
[ -s "$TMP/manual.pdf" ] || { cat "$TMP/chromium.log" >&2; echo "mkmanual: no PDF written" >&2; exit 1; }

# fixed dates (same byte length, so the xref offsets stay valid)
EPOCH=${SOURCE_DATE_EPOCH:-$(git -C "$ROOT" log -1 --format=%ct -- docs/manual 2>/dev/null || true)}
[ -n "$EPOCH" ] || EPOCH=$(git -C "$ROOT" log -1 --format=%ct 2>/dev/null || echo 0)
python3 -I - "$TMP/manual.pdf" "$EPOCH" <<'EOF'
import re, sys, time
path, epoch = sys.argv[1], int(sys.argv[2])
b = open(path, "rb").read()
t = time.gmtime(epoch)
def info(m):                       # D:YYYYMMDDHHmmSS+hh'mm' (Chromium's form); kept when the length differs
    old = m.group(1)
    new = time.strftime("D:%Y%m%d%H%M%S", t).encode() + b"+00'00'"
    return b"(" + new if len(new) == len(old) else m.group(0)
b = re.sub(rb"\((D:\d{14}[^)]*)", info, b)
def xmp(m):                        # 2026-11-20T13:59:30+01:00 style
    old = m.group(0)
    new = time.strftime("%Y-%m-%dT%H:%M:%S", t).encode() + b"Z"
    return (new + b" " * len(old))[:len(old)] if len(new) <= len(old) else old
b = re.sub(rb"\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d(?:\.\d+)?(?:Z|[+-]\d\d:\d\d)", xmp, b)
open(path, "wb").write(b)
EOF

mkdir -p "$(dirname -- "$OUT")"
cp "$TMP/manual.pdf" "$OUT"
echo "mkmanual: wrote $OUT"
