#!/usr/bin/env python3
# tools/mkmanual.py - the game manual as print-ready HTML (MAN1); tools/mkmanual.sh prints it to PDF.
#
#   python3 -I tools/mkmanual.py [--version VER] [--paper Letter|A4] SRC.md OUT.html
#
# Standard library only (no network, no Markdown package): a small converter for exactly the constructs
# docs/manual/forty-years-on.md uses: # / ## / ### headings, paragraphs, **bold**, *italic*, `code`, "- " and
# "1. " lists, pipe tables (an all-empty header row is dropped), "> " blockquotes, ![alt](file) images (embedded
# as data: URIs, so the HTML stands alone), HTML entities and backslash escapes. A paragraph that is only
# "[image: ...]" (written "&#91;image: ...\]" in the source) is a picture the manual does not have: it is
# shown as a small grey placeholder box with its text.
#
# The stylesheet copies the look of the first manual PDF (Chromium print, 2026-11-20): serif title and
# headings, a clean sans-serif body, the running header "Rescue on Fractalus! — Forty Years On" top left,
# "Page N of M" bottom right (CSS @page margin boxes), grey-ruled tables.

import base64
import html
import mimetypes
import os
import re
import sys

TITLE = "Rescue on Fractalus! — Forty Years On"

CSS = """
@page {
  size: %(paper)s;
  margin: 22mm 20mm 20mm 20mm;
  @top-left { content: "%(title)s"; font: 7.5pt "Noto Sans", sans-serif; color: #666; vertical-align: bottom; padding-bottom: 4mm; }
  @bottom-right { content: "Page " counter(page) " of " counter(pages); font: 7.5pt "Noto Sans", sans-serif; color: #666; vertical-align: top; padding-top: 4mm; }
}
html { -webkit-print-color-adjust: exact; print-color-adjust: exact; }
body { font-family: "Noto Sans", "Liberation Sans", sans-serif; font-size: 10pt; line-height: 1.5; color: #1a1a1a; margin: 0; background: #fff; }
h1, h2, h3 { font-family: "Noto Serif", "Liberation Serif", serif; font-weight: normal; color: #111; break-after: avoid; page-break-after: avoid; }
h1 { font-size: 22pt; margin: 0 0 2pt 0; line-height: 1.2; }
h1 + p { margin-top: 0; font-style: italic; color: #333; }
h2 { font-size: 15pt; margin: 22pt 0 6pt 0; }
h3 { font-size: 12pt; margin: 14pt 0 4pt 0; }
p { margin: 0 0 7pt 0; orphans: 3; widows: 3; }
ul, ol { margin: 0 0 8pt 0; padding-left: 20pt; }
li { margin: 0 0 3pt 0; }
blockquote { margin: 8pt 0 10pt 0; padding: 2pt 0 2pt 12pt; border-left: 3px solid #ccc; color: #333; break-inside: avoid; }
blockquote p { margin-bottom: 4pt; }
code { font-family: "Liberation Mono", monospace; font-size: 9pt; background: #f2f2f2; padding: 0 2pt; border-radius: 2pt; }
table { border-collapse: collapse; width: 100%%; margin: 4pt 0 12pt 0; font-size: 9pt; line-height: 1.4; }
th, td { border: 1px solid #d4d4d4; padding: 4pt 6pt; text-align: left; vertical-align: top; }
th { background: #f0f0f0; font-weight: 600; }
tr { break-inside: avoid; page-break-inside: avoid; }
thead { display: table-header-group; }
td:first-child { width: 27%%; }
figure { margin: 6pt 0 4pt 0; break-inside: avoid; page-break-inside: avoid; }
figure img { display: block; width: 100%%; height: auto; }
figure + p { font-size: 9pt; color: #444; }
.ph { border: 1px dashed #bbb; background: #f7f7f7; color: #777; font-size: 8.5pt; font-style: italic; padding: 10pt; margin: 6pt 0 10pt 0; text-align: center; break-inside: avoid; }
.arr { font-family: "DejaVu Sans", sans-serif; font-size: 12pt; line-height: 1; }
@page :first { margin: 0; @top-left { content: none; } @bottom-right { content: none; } }
.cover { height: %(ph)s; width: 100%%; background: #14110f; color: #f4ecdf; display: flex; flex-direction: column;
  justify-content: center; break-after: page; page-break-after: always; box-sizing: border-box; padding: 0; }
.cover h1 { color: #f6e9d2; font-size: 32pt; line-height: 1.25; text-align: center; margin: 0 14mm 4pt 14mm; }
.cover .sub { text-align: center; font-family: "Noto Serif", serif; font-style: italic; font-size: 13pt; color: #d8c8ae; margin: 12mm 0 0 0; }
.cover img { display: block; width: 100%%; height: auto; }
.cover .rel { text-align: center; font-size: 11pt; letter-spacing: 0.08em; color: #f0c070; margin: 8mm 0 3pt 0; }
.cover .hw { text-align: center; font-size: 9pt; color: #b9ab95; margin: 0; }
"""


def inline(t):
    """Inline Markdown -> HTML. Entities are kept (html.escape would double them), backslash escapes resolved."""
    keep = []

    def stash(s):
        keep.append(s)
        return "\x00%d\x00" % (len(keep) - 1)

    t = re.sub(r"`([^`]+)`", lambda m: stash("<code>" + html.escape(m.group(1), quote=False) + "</code>"), t)
    t = re.sub(r"&(#\d+|#x[0-9a-fA-F]+|[a-zA-Z]+);", lambda m: stash(m.group(0)), t)
    t = re.sub(r"\\([\\`*_{}\[\]()#+\-.!|>])", lambda m: stash(html.escape(m.group(1))), t)
    t = html.escape(t, quote=False)
    t = re.sub(r"\*\*(.+?)\*\*", r"<strong>\1</strong>", t)
    t = re.sub(r"(?<![\w*])\*(?!\s)(.+?)(?<!\s)\*(?![\w*])", r"<em>\1</em>", t)
    t = re.sub(r"\x00(\d+)\x00", lambda m: keep[int(m.group(1))], t)
    t = re.sub("([\u2190-\u2193])", r'<span class="arr">\1</span>', t)   # the arrow keys: too thin in the body font
    return t


def cells(line):
    line = line.strip()
    if line.startswith("|"):
        line = line[1:]
    if line.endswith("|"):
        line = line[:-1]
    return [c.strip() for c in line.split("|")]


def image(alt, src, base):
    path = os.path.join(base, src)
    mime = mimetypes.guess_type(path)[0] or "application/octet-stream"
    with open(path, "rb") as f:
        data = base64.b64encode(f.read()).decode("ascii")
    return '<figure><img alt="%s" src="data:%s;base64,%s"></figure>' % (html.escape(alt), mime, data)


def convert(md, base):
    lines = md.split("\n")
    out = []
    i = 0
    n = len(lines)
    while i < n:
        ln = lines[i]
        s = ln.strip()
        if not s:
            i += 1
            continue
        m = re.match(r"^(#{1,3})\s+(.*)$", s)
        if m:
            k = len(m.group(1))
            out.append("<h%d>%s</h%d>" % (k, inline(m.group(2)), k))
            i += 1
            continue
        m = re.match(r"^!\[([^\]]*)\]\(([^)]+)\)$", s)
        if m:
            out.append(image(m.group(1), m.group(2), base))
            i += 1
            continue
        if s.startswith("|"):
            rows = []
            while i < n and lines[i].strip().startswith("|"):
                rows.append(cells(lines[i]))
                i += 1
            head, body = rows[0], rows[1:]
            if body and all(re.match(r"^:?-+:?$", c) for c in body[0]):
                body = body[1:]
            t = ["<table>"]
            if any(head):
                t.append("<thead><tr>" + "".join("<th>%s</th>" % inline(c) for c in head) + "</tr></thead>")
            t.append("<tbody>")
            for r in body:
                t.append("<tr>" + "".join("<td>%s</td>" % inline(c) for c in r) + "</tr>")
            t.append("</tbody></table>")
            out.append("".join(t))
            continue
        if s.startswith(">"):
            q = []
            while i < n and lines[i].strip().startswith(">"):
                q.append(re.sub(r"^>\s?", "", lines[i].strip()))
                i += 1
            out.append("<blockquote>%s</blockquote>" % convert("\n".join(q), base))
            continue
        lm = re.match(r"^(-|\d+\.)\s+", s)
        if lm:
            ordered = lm.group(1) != "-"
            items = []
            while i < n:
                t = lines[i].strip()
                mm = re.match(r"^(-|\d+\.)\s+(.*)$", t)
                if mm and (mm.group(1) != "-") == ordered:
                    items.append(mm.group(2))
                elif t and items and lines[i].startswith((" ", "\t")):
                    items[-1] += " " + t
                else:
                    break
                i += 1
            tag = "ol" if ordered else "ul"
            out.append("<%s>%s</%s>" % (tag, "".join("<li>%s</li>" % inline(x) for x in items), tag))
            continue
        para = []
        while i < n:
            t = lines[i].strip()
            if not t or re.match(r"^(#{1,3}\s|\||>|!\[|-\s|\d+\.\s)", t):
                break
            para.append(t)
            i += 1
        text = " ".join(para)
        ph = re.match(r"^(?:&#91;|\\\[|\[)image:\s*(.*?)\\?\]$", text)
        if ph:
            out.append('<div class="ph">[image: %s]</div>' % inline(ph.group(1)))
        else:
            out.append("<p>%s</p>" % inline(text))
    return "\n".join(out)


def main(argv):
    ver = None
    paper = "Letter"
    args = []
    it = iter(argv)
    for a in it:
        if a == "--version":
            ver = next(it)
        elif a == "--paper":
            paper = next(it)
        else:
            args.append(a)
    if len(args) != 2:
        sys.exit("usage: mkmanual.py [--version VER] [--paper Letter|A4] SRC.md OUT.html")
    src, dst = args
    with open(src, encoding="utf-8") as f:
        md = f.read()
    if ver and ("v" + ver) not in md:
        print("mkmanual: WARNING: the manual text never mentions v%s (update its appendix for this release)" % ver,
              file=sys.stderr)
    base = os.path.dirname(os.path.abspath(src))
    body = convert(md, base)
    cover = os.path.join(base, "cover.jpg")
    if os.path.exists(cover):
        with open(cover, "rb") as f:
            data = base64.b64encode(f.read()).decode("ascii")
        rel = ("Release v%s" % ver) if ver else ""
        body = re.sub(r"^<h1>.*?</h1>\n<p><em>.*?</em></p>\n", "", body, count=1)  # the cover carries title + subtitle
        # the cover art carries the title itself; the page adds subtitle, release and hardware below it
        body = ('<div class="cover">'
                '<img alt="%s: a Jaggi fist cracking the Valkyrie canopy" src="data:image/jpeg;base64,%s">'
                '<p class="sub">%s</p>'
                '<p class="rel">%s</p><p class="hw">For the Atari 130XE with Antonia 2 (65C816), VBXE and PokeyMAX</p></div>\n'
                % (html.escape(TITLE), data, "A story refresh for the original Lucasfilm Games manual", html.escape(rel))) + body
    ph = "279.4mm" if paper.lower() == "letter" else "297mm"
    css = CSS % {"paper": paper, "title": TITLE, "ph": ph}
    doc = ('<!DOCTYPE html>\n<html lang="en"><head><meta charset="utf-8">\n<title>%s</title>\n<style>%s</style>\n'
           '</head><body>\n%s\n</body></html>\n') % (html.escape(TITLE), css, body)
    with open(dst, "w", encoding="utf-8") as f:
        f.write(doc)


if __name__ == "__main__":
    main(sys.argv[1:])
