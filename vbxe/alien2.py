#!/usr/bin/env python3
"""alien2.py - the alien's attack animation (two videos -> overlay palette-index frames).

Build step (see the Makefile).  Reproduces analysis/alien-redesign/vidconv3.py (PX = 1) frame by frame, as palette
codes instead of RGB: the same colour key / speed-line removal / area sampling / dark outline / 32-colour palette /
eyes, the canopy arcs' pixels (arcs.py, the stamp; the window struts until 2026-11-20) masked.  Needs ffmpeg and magick (ImageMagick); the extracted frames and
the converted frames are cached in build/alien2/.

  smash: analysis/alien-redesign/src/angry_alien_right_strike_loop_faster_320x240.mp4 (39 frames, a seamless LOOP with
         2 punches: impact frames 10, 33), the glowing eyes baked in
  kill:  analysis/alien-redesign/src/shocked_alien_blasted_away_faster.mp4 (frames 1..37)
(analysis/alien-redesign/vidconv6.py + eyesy.py are the reference: crop 320x212+0+12, 336 x 224.  Since 2026-11-16 the frames
are at the overlay's own resolution, 1 x 1 pixels (336 x 122; they were 2 x 2 blocks, 168 x 61, before).)

The glass is a run-time layer: canopy.py's crack web (it grows blow by blow and the last blow punches a hole through; the data
goes into this file's first bank); the impact star is baked into the impact frame of each punch cycle.

usage: alien2.py --stats      sizes of the delta coding for every frame
"""
import colorsys, hashlib, math, os, pickle, random, subprocess, sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(HERE, "..", "analysis", "alien-redesign"))
import eyesy                        # the angry alien's yellow eyes (vidconv6)
SRC = os.path.join(HERE, "..", "analysis", "alien-redesign", "src")
CACHE = os.path.join(HERE, "build", "alien2")

W, H = 336, 122                     # the overlay's view (flight: buffer lines 0..121)
AS = 1.3                            # overlay pixel aspect (tall)
SRC_W, SRC_H = 336, 224
K = 122 * AS / SRC_H                # source px -> overlay px (x); the whole frame height -> 122 lines
OUTLINE = (10, 12, 6)
CRACK, CRACK_SH, STAR = (230, 238, 246), (106, 118, 130), (255, 255, 236)

VIDEOS = {"smash": ("angry_alien_right_strike_loop_faster_320x240.mp4", "vid11", 39),
          "kill": ("shocked_alien_blasted_away_faster.mp4", "vid12", 40)}
PX = PY = 1                         # overlay pixels per cell: 1 x 1 (it was 2 x 2)
BW, BH = W // PX, H // PY           # the grid: 336 x 122
CXS = 186                           # source x centred in the view (the head)

# ---------------------------------------------------------------- the stamp's pixels (2026-11-20: the canopy arcs, arcs.py; the struts before)
import arcs                         # noqa: E402  (the one definition genhr.py stamps from)
PILL = [set(r) for r in arcs.rows()]    # per view line: the x the alien never writes (the arcs stay in front of it)
assert len(PILL) == H


def clear(y):
    """the windshield's clear part of view line y (first, last x): since the struts are gone (2026-11-20) the whole line"""
    return 0, W - 1


# ---------------------------------------------------------------- source frames
def extract(mode):
    """-> list of the 320 x 240 saturation-boosted frames as [[(r,g,b)]], cached as pickle"""
    mp4, d, n = VIDEOS[mode]
    os.makedirs(CACHE, exist_ok=True)
    pk = os.path.join(CACHE, "%s_src.pkl" % d)
    mp = os.path.join(SRC, mp4)
    key = hashlib.md5(open(mp, "rb").read()).hexdigest() + "-%dx%d-crop212" % (SRC_W, SRC_H)
    if os.path.exists(pk):
        k2, fr = pickle.load(open(pk, "rb"))
        if k2 == key:
            return fr
    dd = os.path.join(CACHE, d)
    os.makedirs(dd, exist_ok=True)
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", mp, os.path.join(dd, "f%03d.png")], check=True)
    fr = []
    for i in range(1, n + 1):
        t = os.path.join(dd, "t.ppm")
        subprocess.run(["magick", os.path.join(dd, "f%03d.png" % i), "-crop", "320x212+0+12", "+repage", "-filter", "box", "-resize", "%dx%d!" % (SRC_W, SRC_H),
                        "-modulate", "100,150", "-compress", "none", "-depth", "8", t], check=True)
        tk = open(t).read().split()
        w, h = int(tk[1]), int(tk[2])
        v = list(map(int, tk[4:]))
        fr.append([[tuple(v[(y * w + x) * 3:(y * w + x) * 3 + 3]) for x in range(w)] for y in range(h)])
    pickle.dump((key, fr), open(pk, "wb"))
    return fr


# ---------------------------------------------------------------- vidconv3.cut (verbatim logic)
def cut(w, h, img):
    hsv = lambda c: colorsys.rgb_to_hsv(c[0] / 255, c[1] / 255, c[2] / 255)
    fire = [[False] * w for _ in range(h)]
    fig = [[False] * w for _ in range(h)]
    for y in range(h):
        for x in range(w):
            c = img[y][x]
            hh, s, v = hsv(c)
            if (hh < 0.18 or hh > 0.95) and s > 0.40 and v > 0.55:
                fire[y][x] = True
            if not (v > 0.60 and s < 0.13):
                fig[y][x] = True

    def er(m):
        return [[m[y][x] and all(0 <= y + dy < h and 0 <= x + dx < w and m[y + dy][x + dx]
                                 for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))) for x in range(w)] for y in range(h)]

    def di(m):
        return [[m[y][x] or any(0 <= y + dy < h and 0 <= x + dx < w and m[y + dy][x + dx]
                                for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))) for x in range(w)] for y in range(h)]

    core = di(er(fig))
    M = [[core[y][x] or fire[y][x] for x in range(w)] for y in range(h)]
    lab = [[0] * w for _ in range(h)]
    keep = set()
    k = 0
    comps = []
    for y0 in range(h):
        for x0 in range(w):
            if M[y0][x0] and not lab[y0][x0]:
                k += 1
                st = [(x0, y0)]
                lab[y0][x0] = k
                n = 0
                vs = 0.0
                x1 = x2 = x0
                y1 = y2 = y0
                while st:
                    x, y = st.pop()
                    n += 1
                    vs += max(img[y][x]) / 255
                    x1, x2, y1, y2 = min(x1, x), max(x2, x), min(y1, y), max(y2, y)
                    for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1), (1, 1), (-1, -1), (1, -1), (-1, 1)):
                        qx, qy = x + dx, y + dy
                        if 0 <= qx < w and 0 <= qy < h and M[qy][qx] and not lab[qy][qx]:
                            lab[qy][qx] = k
                            st.append((qx, qy))
                width = n / max(x2 - x1 + 1, y2 - y1 + 1)
                comps.append((n, vs / n, width, k, y1, y2))
    comps.sort(reverse=True)
    for i, (n, mv, wd, k, _a, _b) in enumerate(comps):
        if i == 0 or n >= 300 or (n >= 40 and wd >= 3.5 and mv > 0.60):
            keep.add(k)
    out = [[img[y][x] if (lab[y][x] in keep and (fig[y][x] or fire[y][x])) else None for x in range(w)] for y in range(h)]
    eye = [[False] * w for _ in range(h)]
    for y in range(h):
        for x in range(w):
            c = img[y][x]
            hh, s_, v = hsv(c)
            if lab[y][x] == comps[0][3] and (hh < 0.12 or hh > 0.95) and s_ > 0.55 and v > 0.55:
                eye[y][x] = True
    blobs = []
    seen = [[False] * w for _ in range(h)]
    for y0 in range(h):
        for x0 in range(w):
            if eye[y0][x0] and not seen[y0][x0]:
                st = [(x0, y0)]
                seen[y0][x0] = True
                pts = []
                while st:
                    x, y = st.pop()
                    pts.append((x, y))
                    for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1), (1, 1), (-1, -1), (1, -1), (-1, 1)):
                        qx, qy = x + dx, y + dy
                        if 0 <= qx < w and 0 <= qy < h and eye[qy][qx] and not seen[qy][qx]:
                            seen[qy][qx] = True
                            st.append((qx, qy))
                if 3 <= len(pts) <= 300:
                    blobs.append((sum(p[0] for p in pts) / len(pts), sum(p[1] for p in pts) / len(pts), len(pts)))
    fy1, fy2 = comps[0][4], comps[0][5]
    nfire = sum(1 for y in range(h) for x in range(w) if fire[y][x] and lab[y][x] == comps[0][3])
    if nfire > 0.40 * comps[0][0]:
        return out, ()

    def greenish(cx, cy):
        g = t = 0
        for y in range(int(cy) - 5, int(cy) + 6):
            for x in range(int(cx) - 6, int(cx) + 7):
                if 0 <= x < w and 0 <= y < h and not eye[y][x]:
                    t += 1
                    hh = hsv(img[y][x])[0]
                    if 0.15 < hh < 0.45:
                        g += 1
        return g / max(1, t)

    blobs = [b for b in blobs if b[1] < fy1 + 0.38 * (fy2 - fy1) and greenish(b[0], b[1]) > 0.30]
    best = None
    for i in range(len(blobs)):
        for j in range(i + 1, len(blobs)):
            (xa, ya, na), (xb, yb, nb) = blobs[i], blobs[j]
            if abs(ya - yb) <= 6 and 26 <= abs(xa - xb) <= 40 and 0.4 < na / nb < 2.5:
                score = (ya + yb) / 2
                if best is None or score < best[0]:
                    best = (score, (xa, ya), (xb, yb))
    return out, (best[1:] if best else ())


def fade_edges(lay, w, h, seed):
    r = random.Random(seed)
    for y in range(h):
        a, b = 36 + r.randint(0, 10), 36 + r.randint(0, 10)
        for x in range(a):
            lay[y][x] = None
        for x in range(w - b, w):
            lay[y][x] = None


def blocks(lay, w, h, cx_src=CXS):
    """the source into the 168 x 61 block grid (area sampling, 3 x 3), then a 1-block dark outline (vidconv5.blocks)"""
    g = [[None] * BW for _ in range(BH)]
    for by in range(BH):
        for bx in range(BW):
            acc, n, tot = [0, 0, 0], 0, 0
            for fy in (0.17, 0.5, 0.83):
                for fx in (0.17, 0.5, 0.83):
                    sx = cx_src + (bx + fx - BW / 2) * PX / K
                    sy = (by + fy) * PY * AS / K
                    ix, iy = int(sx), int(sy)
                    tot += 1
                    if 0 <= ix < w and 0 <= iy < h and lay[iy][ix]:
                        c = lay[iy][ix]
                        acc[0] += c[0]; acc[1] += c[1]; acc[2] += c[2]; n += 1
            if n * 2 > tot:
                g[by][bx] = (acc[0] // n, acc[1] // n, acc[2] // n)
    o = [r[:] for r in g]
    for by in range(BH):
        for bx in range(BW):
            if g[by][bx] and any(not (0 <= by + dy < BH and 0 <= bx + dx < BW) or g[by + dy][bx + dx] is None
                                 for dx, dy in ((1, 0), (-1, 0), (0, 1))):
                o[by][bx] = OUTLINE
    return o


def quantise_setup(frame_rgb, n=32):
    pts = sorted({c for r in frame_rgb for c in r if c})
    q = os.path.join(CACHE, "qsrc.ppm")
    with open(q, "wb") as f:
        f.write(b"P6 %d 1 255\n" % len(pts))
        f.write(bytes(v for c in pts for v in c))
    qp = os.path.join(CACHE, "qpal.ppm")
    subprocess.run(["magick", q, "+dither", "-colors", str(n), "-unique-colors", "-compress", "none", qp], check=True)
    t = open(qp).read().split()
    v = list(map(int, t[4:]))
    return [tuple(v[i:i + 3]) for i in range(0, len(v), 3)]


_nc = {}


def nearest_i(pal, c):
    key = (id(pal), c)
    r = _nc.get(key)
    if r is None:
        r = min(range(len(pal)), key=lambda i: (pal[i][0] - c[0]) ** 2 * 3 + (pal[i][1] - c[1]) ** 2 * 4 + (pal[i][2] - c[2]) ** 2 * 2)
        _nc[key] = r
    return r


# the eye ramp: extra codes after the 32 (anim.eyes' colours, quantised): glint, bright core, core, ring, halo, slit
EYE_RAMP = [(255, 255, 235), (255, 245, 150), (255, 205, 60), (255, 160, 30), (210, 120, 25), (60, 10, 0)]


def eyes(img, pal, pos, glow):
    """anim.eyes on an index image (codes 1..): img[y][x] code or 0; pal = list of RGB for codes (1-based)"""
    def rgb(code):
        return pal[code - 1]

    for ex, ey in pos:
        for y in range(int(ey) - 5, int(ey) + 6):
            for x in range(int(ex) - 7, int(ex) + 8):
                if not (0 <= y < H and 0 <= x < W and img[y][x]):
                    continue
                d = math.hypot((x + .5 - ex) / 3.2, (y + .5 - ey) / 1.9)
                c = None
                if d < 1.0:
                    k = 1 - d
                    c = (255, round(150 + 100 * k * glow + 5), round(30 + 150 * k * k * glow))
                    if abs(x + .5 - ex) < 0.6 and abs(y + .5 - ey) < 1.6:
                        c = (60, 10, 0)
                elif d < 2.4:
                    a = (0.15 + 0.4 * glow) * (2.4 - d) / 1.4
                    o = rgb(img[y][x])
                    c = tuple(round(o[i] * (1 - a) + (255, 160, 30)[i] * a) for i in range(3))
                if c is not None:
                    full = pal + EYE_RAMP
                    img[y][x] = nearest_i(full, c) + 1
        gx, gy = int(ex - 1.5), int(ey - 1)
        if 0 <= gy < H and img[gy][gx]:
            img[gy][gx] = len(pal) + 1     # the glint (EYE_RAMP[0])


def star(img, cx, cy, r, code):
    """the impact star on the frame (cx, cy in cells; r = 2 at 2 x 2 blocks).  At 1 x 1 the arms are 2 pixels thick and
    2 x as long in pixels, so the star looks as it did with 2 x 2 blocks."""
    S = 2 // PX                                 # pixels per old block
    for k in range(8):
        a = k * math.pi / 4
        for i in range((r + (1 if k % 2 == 0 else 0)) * S):
            x, y = round(cx + math.cos(a) * i), round(cy + math.sin(a) * i / AS)
            for oy in range(S):
                for ox in range(S):
                    if 0 <= y + oy < BH and 0 <= x + ox < BW:
                        img[y + oy][x + ox] = code


# ---------------------------------------------------------------- one animation -> block code frames
STAR_CODE = 39                              # the impact star (white): code 39 = SMASH[38]
KILL_N = 37                                 # video frames 1..37, 2 VBIs each (+ 1 hold = 75: the game's kill)
VFRAMES = 39                                # the video's frames (a seamless loop)

# the smash is a 39-frame LOOP (2 punches, the fist at full size at video frames 10 and 33).  PUNCH = (video frame of the
# impact (1-based), overlay (x, y) of the impact = where the crack set starts: the fist's centroid as vidconv6 measures it);
# the run-time lands bang k on punch k mod 2.
PUNCH = [(10, (128, 70)), (33, (128, 67))]
NCYC = 2
VIMP = [p[0] - 1 for p in PUNCH]            # 0-based video frames
# The loop frames actually played (0-based video frames, in loop order from video frame 0).  A frame + the cracks costs
# ~2.2 VBIs at the run-time and a bang comes every 20, so all 39 frames stretch an attack 2.5x (measured: 14 blows 750
# frames, a bang every 37 / 51 VBIs instead of 20): every 2nd frame is played, the parity switching at the impact frames
# (9 odd, 32 even) -> 21 frames, 12 from punch 0 to punch 1 and 9 back.  A2_FULL=1: all 39 (the bangs lag).
if os.environ.get("A2_FULL"):
    LOOP_SEL = list(range(VFRAMES))
else:
    LOOP_SEL = list(range(0, VIMP[0], 2)) + list(range(VIMP[0], VIMP[1], 2)) + list(range(VIMP[1], VFRAMES, 2))
SMASH_N = len(LOOP_SEL)
IMP = [LOOP_SEL.index(v) for v in VIMP]     # the impact frames in the loop
BANGVBI = 20                                # the game's bang interval


def eyes_big(base, pos, glow):
    """vidconv6.eyes_big (angry glowing eyes: white-yellow core, amber ring, orange halo, slit pupil, glint) on the block image
    `base` (block RGB / None) at pixel resolution -> {(Y, X): rgb} of the painted pixels"""
    P = {}

    def get(y, x):
        return P.get((y, x), base[y // PY][x // PX])

    for ex, ey in pos:
        for y in range(int(ey) - 9, int(ey) + 10):
            for x in range(int(ex) - 12, int(ex) + 13):
                if not (0 <= y < H and 0 <= x < W):
                    continue
                c = get(y, x)
                if c is None:
                    continue
                d = math.hypot((x + .5 - ex) / 5.0, (y + .5 - ey) / 3.0)
                if d < 1.0:
                    k = 1 - d
                    P[(y, x)] = (255, round(170 + 85 * k), round(40 + 200 * k * k * glow))
                    if abs(x + .5 - ex) < 0.9 and abs(y + .5 - ey) < 2.2:
                        P[(y, x)] = (90, 20, 0)                  # slit pupil
                elif d < 2.6:
                    a = (0.25 + 0.45 * glow) * (2.6 - d) / 1.6
                    P[(y, x)] = tuple(round(c[i] * (1 - a) + (255, 150, 20)[i] * a) for i in range(3))
        gx, gy = int(ex - 2), int(ey - 1)
        if 0 <= gy < H and get(gy, gx) is not None:
            P[(gy, gx)] = (255, 255, 240)
    return P


def paint_eyes(g, pos, glow):
    """-> {(by, bx): rgb}: the blocks the eyes change (the painted pixels averaged per 2 x 2 block, unpainted ones as the block)"""
    P = eyes_big(g, pos, glow)
    out = {}
    for by, bx in {(y // PY, x // PX) for (y, x) in P}:
        base = g[by][bx]
        acc = [0, 0, 0]
        for dy in range(PY):
            for dx in range(PX):
                c = P.get((by * PY + dy, bx * PX + dx), base)
                for i in range(3):
                    acc[i] += c[i]
        n = PX * PY
        out[(by, bx)] = (acc[0] // n, acc[1] // n, acc[2] // n)
    return out


def convert(mode):
    """-> (pal, frames): pal = 32 RGB (codes 1..32) (smash: + 6 eye colours, codes 33..38), frames = [122][336] codes (0 = none).
    smash: the 39 video frames (the palette is made from them, like vidconv6), the eyes baked in; kill: frames 1..37"""
    pk = os.path.join(CACHE, "%s_conv.pkl" % mode)
    h = "conv6-eyes-1x1"       # (bump when cut / blocks / palette / eyes change; extract() keys on the video)
    if os.path.exists(pk):
        h2, r = pickle.load(open(pk, "rb"))
        if h2 == h:
            return r
    src = extract(mode)
    n = len(src)
    idx = list(range(1, n + 1)) if mode == "smash" else list(range(1, KILL_N + 1))
    G = []
    E = []
    for i in idx:
        lay, _ey = cut(SRC_W, SRC_H, src[i - 1])
        ey = eyesy.eyes_y(SRC_W, SRC_H, src[i - 1]) if mode == "smash" else ()   # (no interpolation: none found = no glow)
        if mode == "kill":
            fade_edges(lay, SRC_W, SRC_H, i)
        G.append(blocks(lay, SRC_W, SRC_H))
        E.append([(168 + (ex - CXS) * K, y * K / AS) for ex, y in ey])
        print(mode, i, end=" ", flush=True)
    print()
    n = len(G)
    sample = [r for i in range(0, n, max(1, n // 8)) for r in G[i]]
    pal = quantise_setup(sample, 32)
    assert len(pal) == 32, len(pal)
    ramp = []
    eyed = []
    if mode == "smash":
        for j, i in enumerate(idx):
            eyed.append(paint_eyes(G[j], E[j], 1.0 if i in (p[0] for p in PUNCH) else 0.75) if E[j] else {})
        cols = sorted({c for d in eyed for c in d.values()})
        q = os.path.join(CACHE, "eyesrc.ppm")
        with open(q, "wb") as f:
            f.write(b"P6 %d 1 255\n" % len(cols))
            f.write(bytes(v for c in cols for v in c))
        qp = os.path.join(CACHE, "eyepal.ppm")
        subprocess.run(["magick", q, "+dither", "-colors", "6", "-unique-colors", "-compress", "none", qp], check=True)
        t = open(qp).read().split()
        v = list(map(int, t[4:]))
        ramp = [tuple(v[k:k + 3]) for k in range(0, len(v), 3)]
        ramp += [ramp[-1]] * (6 - len(ramp))
    full = list(pal) + ramp
    frames = []
    for j, g in enumerate(G):
        img = [[0] * BW for _ in range(BH)]
        for Y in range(BH):
            for X in range(BW):
                c = g[Y][X]
                if c:
                    img[Y][X] = nearest_i(pal, c) + 1
        if mode == "smash":
            for (Y, X), c in eyed[j].items():
                img[Y][X] = nearest_i(full, c) + 1
        frames.append(img)
    r = (full, frames)
    pickle.dump((h, r), open(pk, "wb"))
    return r


# ---------------------------------------------------------------- delta coding (pixel resolution)
# A frame = 122 pixel rows (one overlay line each).  Per row a token stream against the previous frame (the screen); codes
# are final palette entries:
#   $00..$3F   skip n+1 unchanged pixels
#   $40..$7F   fill: n+1 pixels of the colour byte that follows
#   $80..$BF   literal: n+1 colour bytes follow
#   $C0        end of row;  $C1..$FF: end of row and skip (n) more whole rows (also usable on its own for empty rows)
# colour 0 = "no alien here": the run-time restores the saved background.
# Stamp pixels (the canopy arcs since 2026-11-20, the struts before: PILL) are never written (never inside a run, a span stops at one): there are no patch entries
# any more (at 2 x 2 a block touching a pillar needed one) and no terminator after the last row (a frame ends with its
# 122nd row).  The tokens are the 2 x 2 format's, unchanged: a fill is n + 1 pixels now, a literal is a straight copy of
# its bytes to the screen (the run-time moves it with one MVN).
MASK = [[0 if x in PILL[y] else 15 for x in range(BW)] for y in range(BH)]


def encode_frame(prev, cur, gap=3):
    """prev, cur: [122][336] final colours (prev None = nothing drawn yet: all 0 = background); returns bytes"""
    out = bytearray()
    skiplines = 0

    def skips(n):
        while n:
            k = min(n, 64)
            out.append(0xC0 + k - 1)
            n -= k

    for Y in range(BH):
        a = prev[Y] if prev else [0] * BW
        b = cur[Y]
        mk = MASK[Y]
        spans = []
        x = 0
        while x < BW:
            if a[x] != b[x] and mk[x] == 15:
                s = x
                e = x
                x += 1
                while x < BW:
                    if a[x] != b[x] and mk[x] == 15:
                        e = x
                        x += 1
                    else:
                        j = x
                        while j < BW and j - x < gap and a[j] == b[j] and mk[j] == 15:
                            j += 1
                        if j < BW and j - x < gap and a[j] != b[j] and mk[j] == 15:
                            x = j
                        else:
                            break
                spans.append((s, e + 1))
            else:
                x += 1
        if not spans:
            skiplines += 1
            continue
        skips(skiplines)
        skiplines = 0
        pos = 0
        for s, e in spans:
            d = s - pos
            while d > 0:
                n = min(d, 64)
                out.append(n - 1)
                d -= n
            # runs inside the span: fills (zeros always: they restore the background; others from len 3) and
            # literals (never containing a 0: the run-time expands them in one loop)
            seg = b[s:e]
            i = 0
            lit = bytearray()

            def flush():
                nonlocal lit
                while lit:
                    n = min(len(lit), 64)
                    out.append(0x80 + n - 1)
                    out.extend(lit[:n])
                    lit = lit[n:]
            while i < len(seg):
                j = i
                while j < len(seg) and seg[j] == seg[i]:
                    j += 1
                if j - i >= 3 or seg[i] == 0:
                    flush()
                    k = i
                    while k < j:
                        n = min(j - k, 64)
                        out.append(0x40 + n - 1)
                        out.append(seg[i])
                        k += n
                    i = j
                else:
                    lit.extend(seg[i:j])
                    i = j
            flush()
            pos = e
        out.append(0xC0)
    skips(skiplines)                       # trailing unchanged rows: the stream covers its rows exactly
    return bytes(out)


def decode_frame(prev, data, scr=None):
    """reference decoder (pixel screen [122][336], the run-time's semantics: pillar pixels never written)"""
    if scr is None:
        scr = [r[:] for r in prev] if prev else [[0] * W for _ in range(H)]
    p = 0
    Y = 0
    while Y < H:
        x = 0
        while True:
            t = data[p]
            p += 1
            if t < 0x40:
                x += t + 1
            elif t < 0x80:
                n = t - 0x40 + 1
                c = data[p]
                p += 1
                for _ in range(n):
                    put(scr, Y, x, c)
                    x += 1
            elif t < 0xC0:
                n = t - 0x80 + 1
                for _ in range(n):
                    put(scr, Y, x, data[p])
                    p += 1
                    x += 1
            else:
                Y += 1 + (t - 0xC0)
                break
    assert p == len(data), (p, len(data))
    return scr


def put(scr, y, x, c):
    assert x not in PILL[y], (y, x)           # (the encoder guarantees it)
    scr[y][x] = c


def expected(img):
    """frame -> pixel screen, pillar pixels None"""
    return [[None if x in PILL[y] else img[y][x] for x in range(W)] for y in range(H)]


# ---------------------------------------------------------------- the stored frame set
BASE = 0x190000                                   # linear RAM bank $19: car_boot copies build/alien2.bin there
LIM = 6 * 0x10000                                 # banks $19-$1E (bank $1F is the clean view)
SENT = -1
KHOLD = 1                                         # VBIs the last kill frame stays (37 x 2 + 1 = 75: the game's $78E5 window)


def final(frame, ents):
    """code frame -> final palette entries (0 stays 0)"""
    lut = [0] + ents
    return [[lut[c] for c in r] for r in frame]


def loop_frames(sf):
    """the loop frames (LOOP_SEL) as code block images, the star on the 2 impact frames"""
    out = []
    for i, f in enumerate(sf[v] for v in LOOP_SEL):
        f = [r[:] for r in f]
        if i in IMP:
            hx, hy = PUNCH[IMP.index(i)][1]
            star(f, hx / PX, hy / PY, 2, STAR_CODE)
        out.append(f)
    return out


def schedule():
    """-> (sched, first): the loop frame shown at each VBI (0..19 after a bang) of the cycle of punch p (bang on the impact
    frame, then the frames to the next impact spread over the 20 VBIs, $FF = hold); first = the 5 VBIs before the first bang
    (the rise showed frame 0: frames 1..4 at VBI 1..4, the impact frame follows at the bang)"""
    sched = []
    for p in range(NCYC):
        a, b = IMP[p], IMP[(p + 1) % NCYC]
        d = (b - a) % SMASH_N
        row = [0xFF] * BANGVBI
        for j in range(d):
            # d <= 20: one frame per VBI; d > 20: the impact frame has its own VBI (the bang), the rest are spread over
            # the others and several share one (the run-time draws them in turn: aplay catches up)
            slot = j * BANGVBI // d if d <= BANGVBI else (0 if j == 0 else 1 + (j - 1) * (BANGVBI - 1) // (d - 1))
            row[slot] = (a + j) % SMASH_N
        sched.append(row)
    n0 = IMP[0] - 1                       # frames 1 .. IMP[0] - 1 before the first impact, in the VBIs 1..4
    first = [0xFF] * 5
    for j in range(1, n0 + 1):
        first[1 + (j - 1) * 4 // n0] = j        # (several frames in a VBI: caught up in turn)
    return sched, first


def frame_set():
    """-> list of (name, block-row bytes, prev, cur) in the stored order.  Ids: 0..63 = loop frame i from frame i - 1 (0 from
    63: the loop's seam), 64 = the rise (frame 0, a full redraw: the shifted copies leave nothing behind), 65.. = the kill (frame 0 from everything, then the chain)"""
    from alien2pal import SMASH, KILL
    sp, sf = convert("smash")
    kp, kf = convert("kill")
    assert len(sf) == VFRAMES and len(kf) == KILL_N, (len(sf), len(kf))
    L = [final(f, SMASH) for f in loop_frames(sf)]
    K = [final(f, KILL) for f in kf]
    full = [[SENT] * BW for _ in range(BH)]
    recs = [("l%d" % i, L[i - 1], L[i]) for i in range(SMASH_N)]
    recs += [("rise", full, L[0])]
    recs += [("k0", full, K[0])] + [("k%d" % i, K[i - 1], K[i]) for i in range(1, len(K))]
    return [(name, encode_frame(prev, cur), prev, cur) for name, prev, cur in recs]


def laddr(p):
    return BASE + p


def build(outbin, outinc):
    import struct
    import alien2pal
    recs = frame_set()
    NF = len(recs)
    import canopy
    cv_off = (NF * 4 + 15) & ~15                  # the canopy's data (canopy.py) right after the frame table
    cblob, csym, cinfo, cbrk, ctt = canopy.build_data(cv_off)
    # the break box of the frame after each punch's impact (what the push holds), final palette entries, 0 = the landscape: the
    # break (pilot.s cprep) writes the hole's spans from it (the view behind the glass exactly, no inpaint)
    cln = bytearray()
    bx0, by0, bw, bh = csym["BX0"], csym["BY0"], csym["BW"], csym["BH"]
    for i in IMP:
        cur = recs[(i + 1) % SMASH_N][3]
        assert recs[(i + 1) % SMASH_N][0] == "l%d" % ((i + 1) % SMASH_N)
        for y in range(by0, by0 + bh):
            for x in range(bx0, bx0 + bw):
                assert x not in PILL[y], "an arc pixel in the break box"
                cln.append(cur[y][x])
    cl_off = cv_off + len(cblob)
    data_off = (cl_off + len(cln) + 15) & ~15
    blob = bytearray(data_off)
    blob[cv_off:cv_off + len(cblob)] = cblob
    blob[cl_off:cl_off + len(cln)] = cln
    assert data_off <= 0x10000
    sizes = {}
    # a stream never crosses a 64K bank: the frames are packed into the banks first-fit, largest first (2026-11-20: the alien is
    # coded where the struts hid it, ~6 KB more; in stored order the bank ends wasted more than that). The frame table holds
    # each frame's address, so the order in the banks is free.
    banks = [bytearray(blob)]
    place = {}
    for fi in sorted(range(NF), key=lambda i: (-len(recs[i][1]), i)):
        d = recs[fi][1]
        assert len(d) <= 0x10000
        for bi, bk in enumerate(banks):
            if len(bk) + len(d) <= 0x10000:
                break
        else:
            banks.append(bytearray())
            bi, bk = len(banks) - 1, banks[-1]
        place[fi] = bi * 0x10000 + len(bk)
        bk += d
    blob = bytearray(b"".join(bytes(bk) + bytes(0x10000 - len(bk)) for bk in banks[:-1]) + bytes(banks[-1]))
    for fi, (name, d, prev, cur) in enumerate(recs):
        addr = laddr(place[fi])
        blob[fi * 4:fi * 4 + 4] = bytes([addr & 255, (addr >> 8) & 255, addr >> 16, 0])
        assert blob[place[fi]:place[fi] + len(d)] == d and place[fi] >> 16 == (place[fi] + len(d) - 1) >> 16
        sizes[name] = len(d)
    print("alien2.bin: %d bytes in %d banks (limit %d), bank fill %s" % (len(blob), len(banks), LIM,
                                                                       [len(bk) for bk in banks]))
    assert len(blob) <= LIM, "alien2: more than banks $19-$1E"
    open(outbin, "wb").write(blob)
    names = [r[0] for r in recs]
    with open(outinc, "w") as f:
        f.write("; generated by alien2.py - do not edit\n")
        f.write("A2_BASE = $%06X\nA2_NF = %d\n" % (BASE, NF))
        f.write("A2_NCYC = %d\nA2_NLOOP = %d\nA2_RISE = %d\nA2_KILL = %d\nA2_NKILL = %d\nA2_KHOLD = %d\n" % (NCYC, SMASH_N, names.index("rise"), names.index("k0"), NF - names.index("k0"), KHOLD))
        sched, first = schedule()
        f.write("; the loop frame to show at each VBI (0..19) after a bang, per punch ($FF: hold); the 5 VBIs before the first bang\na2_sched:\n")
        for row in sched:
            f.write("        .byte " + ", ".join(str(v) for v in row) + "\n")
        f.write("a2_first:\n        .byte " + ", ".join(str(v) for v in first) + "\n")
        f.write("A2_PCRACK = %d\nA2_PCRACKSH = %d\nA2_PSHARD = %d\nA2_PSHARDDK = %d\nA2_PFLASH = %d\n"
                % (alien2pal.CRACK, alien2pal.CRACK_SH, alien2pal.SHARD, alien2pal.SHARD_DK, alien2pal.FLASH))
        for tag, ents, pal in (("S", alien2pal.SMASH, convert("smash")[0]), ("K", alien2pal.KILL, convert("kill")[0])):
            f.write("; palette 1 entries of animation %s: entry, R, G, B (32 colours, 6 eye colours (smash: painted eyes; kill: unused)%s)\n" % (tag, ", star" if tag == "S" else ""))
            f.write("a2pal_%s:\n" % tag)
            rgb = list(pal[:32]) + (list(pal[32:]) if tag == "S" else EYE_RAMP) + ([STAR] if tag == "S" else [])
            for e, c in zip(ents, rgb):
                f.write("        .byte %d, %d, %d, %d\n" % (e, c[0], c[1], c[2]))
        # the canopy arcs' pixels per view line (pilot.s arest puts them back during the rise): line y's x are a2_ax[a2_ai[y] ..
        # a2_ai[y + 1] - 1]
        ai, ax = [0], []
        for y in range(H):
            ax += sorted(PILL[y])
            ai.append(len(ax))
        assert ai[-1] < 256
        f.write("; the canopy arcs per view line (arcs.py): line y's pixels are a2_ax[a2_ai[y] .. a2_ai[y + 1] - 1] (x, words)\n")
        f.write("a2_ai:\n")
        for i in range(0, H + 1, 16):
            f.write("        .byte " + ", ".join(str(v) for v in ai[i:i + 16]) + "\n")
        f.write("a2_ax:\n")
        for i in range(0, len(ax), 16):
            f.write("        .word " + ", ".join(str(v) for v in ax[i:i + 16]) + "\n")
        nk = len(convert("kill")[1])
        f.write("; the kill's autorepair: crack pixels with d >= threshold are gone (last 10 frames)\na2_thr:\n")
        thr = [255 if i + 1 <= nk - 10 else int(255 * max(0.0, 1 - (i + 1 - (nk - 10)) / 9)) for i in range(nk)]
        f.write("        .byte " + ", ".join(str(v) for v in thr) + "\n")
        f.write("A2_NKF = %d\n" % nk)
        f.write("a2pal_G:                         ; the glass layer (canopy.py: CRACK / CRACK_SH the web, SHARD = the hole's lit rim / chips, SHARD_DK = its dark edge)\n")
        for e, c in ((alien2pal.CRACK, CRACK), (alien2pal.CRACK_SH, CRACK_SH), (alien2pal.SHARD, (242, 249, 255)),
                     (alien2pal.SHARD_DK, (70, 92, 112)), (alien2pal.FLASH, (242, 249, 255))):
            f.write("        .byte %d, %d, %d, %d\n" % (e, *c))
        # canopy.py: the crack web, the glint, the break (offsets from A2_BASE, long addressing); the break's frame tables and the
        # tint tables in pilot.s ACODE (bank 5)
        f.write("; canopy.py: the glass (data in bank $%02X from A2_BASE)\n" % (BASE >> 16))
        for k, v in csym.items():
            f.write("A2C_%s = $%04X\n" % (k, v))
        f.write("A2_IMPX = %d\nA2_IMPY = %d\nA2C_CLN = $%04X\n" % (canopy.IMPACT + (cl_off,)))
        f.write("        .segment \"ACODE\"\n")
        f.write("; the break's 22 callbacks: the loop frame to show, per punch (canopy.break_frames: 0..11 the push, 12..21 the pull back)\na2_brk:\n")
        for row in cbrk:
            f.write("        .byte " + ", ".join(str(v) for v in row) + "\n")
        f.write("; the loop frame after each punch's impact (the last blow holds it: the impact frame has the knock star)\na2_imp1:\n")
        f.write("        .byte " + ", ".join(str((i + 1) % SMASH_N) for i in IMP) + "\n")
        f.write("; the break box's rows: offset of row r in the map / the work copy (r * A2C_BW)\na2_mrow:\n")
        mr = [r * csym["BW"] for r in range(csym["BH"])]
        for i in range(0, len(mr), 16):
            f.write("        .word " + ", ".join(str(v) for v in mr[i:i + 16]) + "\n")
        tb = cinfo.pop("tabs")
        for nm, cm in (("a2_rowi", "per view line y: its web entries are a2_rowl[a2_rowi[y] / 2 ..] (byte offsets into a2_rowl)"),
                       ("a2_rowl", "the web entries of each line (offsets from A2_BASE, in th order)"),
                       ("a2_bri", "per break box row: its rim / band entries (2 * index)")):
            f.write("; %s\n%s:\n" % (cm, nm))
            v = tb[nm[3:]]
            for i in range(0, len(v), 16):
                f.write("        .word " + ", ".join(str(x) for x in v[i:i + 16]) + "\n")
        f.write("; the tint tables: [strength][palette index] -> the index seen through the glass (weak, strong; canopy.tint_tables;\n"
                "; entries 1..46, the landscape, are written by attbuild at the attack's start)\na2_tt:\n")
        for i in range(0, 512, 16):
            f.write("        .byte " + ", ".join(str(v) for v in ctt[i:i + 16]) + "\n")
        f.write("        .segment \"PILOT\"\n")
    print("canopy: %s" % cinfo)
    kill = sum(v for k, v in sizes.items() if k.startswith("k"))
    loop = sum(v for k, v in sizes.items() if k.startswith("l"))
    print("alien2: %d frames, loop %d B, rise %d B, kill %d B, canopy %d B, total %d B"
          % (NF, loop, sizes["rise"], kill, len(cblob), len(blob)))
    return recs, sizes


if __name__ == "__main__":
    if len(sys.argv) == 3 and not sys.argv[1].startswith("-"):
        build(sys.argv[1], sys.argv[2])
    elif "--stats" in sys.argv:
        recs = frame_set()
        scr = decode_frame(None, encode_frame(None, recs[SMASH_N - 1][3]))       # the loop's frame 63 on the screen
        tot = {}
        for name, d, prev, cur in recs:
            if prev is None or (prev and prev[0][0] == SENT):
                scr = [[0] * W for _ in range(H)] if prev is None else scr
            scr = decode_frame(None, d, scr)
            ex = expected(cur)
            bad = sum(1 for y in range(H) for x in range(W) if ex[y][x] is not None and ex[y][x] != scr[y][x])
            assert bad == 0, (name, bad)
            tot.setdefault(name[0], []).append(len(d))
        for k, v in tot.items():
            print(k, len(v), "frames", sum(v), "bytes", "max", max(v), "avg", sum(v) // len(v))
        print("(chain decoded and compared with the expanded frames, pillar pixels excluded)")
