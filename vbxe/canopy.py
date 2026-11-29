#!/usr/bin/env python3
"""canopy.py - the round canopy cracking under the alien's blows, and the fist punching through on the last one (2026-11-22;
replaces shatter.py: no shatter any more).  Approved mockup: analysis/alien-redesign/mock_canopy_break.py (canopy-break-notes.md).

The web geometry is the mockup's build_web(), ported verbatim (the same random streams, so the same web): the canopy is the
bubble whose rim the reflection arcs trace (arcs.py: ellipse centre (168, 128), radii 160 x 132 view pixels); cracks are walked on
that dome (u = (x - 168) / 160, v = (y - 128) / 132, z = sqrt(1 - u^2 - v^2)) and projected back, so the rays are geodesics that
bend with the bubble and the rings are foreshortened toward the rim.

Every web pixel carries a damage threshold th (0..1, stored as th6 = 0..63): it shows once the growth front F >= th.  Blow k of N
sets the target damage D(k, N) (damage(): 0.15 on blow 1, 1.0 on blow N, linear between, 0.85 on blow N - 1); the front runs from
D(k - 1) toward D(k) at 4 px / VBI = 0.08 / VBI (5 th6 steps a VBI).  The run-time (pilot.s ACODE) draws the entries in th order.

Data (alien2.py puts the blob into alien2.bin's first bank, bank $19; pilot.s reads it with long addressing; the offsets are in
alien2.inc):
  web entries   4 bytes, sorted by th6:  word x | th6 << 9 | shadow << 15;  byte y | frost << 7;  byte d (1..255, the distance
                from the impact: the kill's repair).  kind: crack (CRACK 94), shadow (CRACK_SH 95, the 1-px shadow below a main
                crack), frost (the strong tint table of the pixel under it; T50 / T25 dither by x, y parity as in the mock).
  glint arcs    11 arcs (radius 4..24 px), points as words x | y << 9; a2_gli: their offsets (12 words); gsel[th6]: the arc for
                a damage level (radius 4 + 22 D).
  dtab          [N][k] (24 x 24 bytes): D(k, N) as th6.
  the break     the jagged hole (~35 x 27 px, a polygon on the dome at the impact): a byte map over the break's box (flags: 1 =
                no web entry drawn after the break (hole, rim, tinted band), 2 = the "through" region (the hole dilated by 4 / 3 px:
                the arm in front while it pushes), 4 = hole); per box row the span cleaned at the break (x0, x1); the rim and the
                crushed band as a list of 4-byte entries (word x | grow << 15, byte y, byte colour: a palette entry, or 0 = the
                strong tint of the pixel under it); the 5 chips: per break callback 0..21 a list of pixels (word x, byte y, colour).
  tint tables   512 bytes: [strength][index] -> the palette index of index seen through glass (as shatter.py made them; the
                landscape's entries 1..46 are filled at run time by pilot.s attbuild from hires.s OUT): a2_tt in pilot.s ACODE
                (bank 5, alien2.inc), not in alien2.bin.
The run-time's memos and the break box's copy are in bank 5 (pilot.s AWORK); RAM bank $21 (the shatter's) is no longer used.
No game material: pure geometry.
"""
import math
import random
import struct

import alien2
import alien2pal
from alien2 import W, H, AS

DCX, DCY, DRX, DRY = 168.0, 128.0, 160.0, 132.0        # the dome = the arcs' ellipse
PILL = alien2.PILL                                      # the canopy arcs' pixels per line: never written (they are in front)


# ---------------------------------------------------------------- the dome (mock_canopy_break.py, verbatim)
def to3(x, y):
    u, v = (x - DCX) / DRX, (y - DCY) / DRY
    return (u, v, math.sqrt(max(0.0, 1 - u * u - v * v)))


def to2(p):
    return (DCX + p[0] * DRX, DCY + p[1] * DRY)


def norm(a):
    n = math.sqrt(sum(c * c for c in a))
    return tuple(c / n for c in a)


def add(a, b, s=1.0):
    return tuple(a[i] + b[i] * s for i in range(3))


def dot(a, b):
    return sum(a[i] * b[i] for i in range(3))


def cross(a, b):
    return (a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0])


def tangent(p, ang):
    d = (math.cos(ang) / DRX, math.sin(ang) / AS / DRY, 0.0)
    d = add(d, p, -dot(d, p))
    return norm(d)


STEP = 0.0015


def walk(p, t, length, rnd, wig):
    out = []
    q, d = p, t
    s = 0.0
    x0, y0 = to2(q)
    while s < length:
        d = norm(add(d, cross(q, d), rnd.uniform(-wig, wig)))
        q = norm(add(q, d, STEP))
        d = norm(add(d, q, -dot(d, q)))
        x, y = to2(q)
        s += math.hypot(x - x0, (y - y0) * AS)
        x0, y0 = x, y
        out.append((x, y, s))
    return out


def seg(a, b):
    pa, pb = to3(*a), to3(*b)
    n = max(2, int(math.hypot(a[0] - b[0], (a[1] - b[1]) * AS) * 4))
    out = []
    for i in range(n + 1):
        t = i / n
        q = norm(tuple(pa[k] * (1 - t) + pb[k] * t for k in range(3)))
        out.append(to2(q))
    return out


def damage(N):
    """D[k - 1] for blows k = 1..N (the k / N rule)"""
    D = []
    for k in range(1, N + 1):
        if k == N:
            D.append(1.0)
        elif k == 1:
            D.append(0.15)
        else:
            D.append(0.15 + 0.70 * (k - 1) / (N - 2))
    return D


SHARD, SHARD_DK = "SHARD", "SHARD_DK"
CRACK_SH = "CRACK_SH"


class Web:
    def __init__(self):
        self.px = {}
        self.frost = {}
        self.glint = []
        self.hole = None
        self.rimfrost = {}
        self.chips = []

    def put(self, x, y, th, kind=0):
        p = (int(round(x)), int(round(y)))
        if not (0 <= p[1] < H and 0 <= p[0] < W):
            return
        o = self.px.get(p)
        if o is None or th < o[0]:
            self.px[p] = (min(1.0, th), kind)


IMPACT = (128, 70)                                      # alien2.PUNCH: the fist's centroid on the glass
SPEED = 4.0                                             # crack growth px / VBI after a blow
LSC = 50.0                                              # px of crack per unit of damage
FROST_R = 16.0                                          # the crazed zone's radius at D = 1 (px)


def build_web():
    """the mockup's build_web(), verbatim (colours as names)"""
    rnd = random.Random(11)
    web = Web()
    p = to3(*IMPACT)
    NR = 9
    angs = [2 * math.pi * k / NR + rnd.uniform(-0.25, 0.25) for k in range(NR)]
    lmax = [rnd.uniform(44, 66) for _ in range(NR)]
    rays = [walk(p, tangent(p, a), lmax[k] + 1, random.Random(100 + k), 0.010) for k, a in enumerate(angs)]

    def at(r, L):
        for q in r:
            if q[2] >= L:
                return q[:2]
        return r[-1][:2]

    for k, r in enumerate(rays):
        for (x, y, s) in r:
            web.put(x, y, s / lmax[k] * 0.98, 0)
    for k, r in enumerate(rays):
        for b in range(2):
            if rnd.random() < 0.75:
                L0 = rnd.uniform(0.25, 0.8) * lmax[k]
                pp = to3(*at(r, L0))
                br = walk(pp, tangent(pp, angs[k] + rnd.choice((-1, 1)) * rnd.uniform(0.5, 0.9)), rnd.uniform(5, 12),
                          random.Random(300 + 10 * k + b), 0.02)
                for (x, y, s) in br:
                    web.put(x, y, L0 / lmax[k] + 0.05 + s / LSC, 1)

    def ring(radius, th0, th1, gaps, sag=1.0, kind=1):
        rr = [radius * rnd.uniform(0.85, 1.15) for _ in range(NR)]
        for k in range(NR):
            if k in gaps:
                continue
            k2 = (k + 1) % NR
            a, b = at(rays[k], rr[k]), at(rays[k2], rr[k2])
            th = max(rnd.uniform(th0, th1), rr[k] / lmax[k], rr[k2] / lmax[k2])
            pts = seg(a, b)
            if sag != 1.0:
                m = ((a[0] + b[0]) / 2, (a[1] + b[1]) / 2)
                m = (IMPACT[0] + (m[0] - IMPACT[0]) * sag, IMPACT[1] + (m[1] - IMPACT[1]) * sag)
                pts = seg(a, m) + seg(m, b)
            for (x, y) in pts:
                web.put(x, y, th, kind)
    ring(4.0, 0.12, 0.15, ())
    ring(13.0, 0.40, 0.70, (4,), 0.86, 0)
    ring(24.0, 0.70, 0.95, (1, 6), 0.92, 1)
    ring(36.0, 0.98, 1.00, (0, 3, 5, 7), 1.0, 1)
    for i in range(70):
        a = rnd.uniform(0, 2 * math.pi)
        rad = rnd.uniform(3, FROST_R)
        q0 = walk(p, tangent(p, a), rad, random.Random(500 + i), 0.0)[-1]
        pp = to3(q0[0], q0[1])
        st = walk(pp, tangent(pp, a + math.pi / 2 + rnd.uniform(-0.5, 0.5)), rnd.uniform(2, 4), random.Random(600 + i), 0.05)
        for (x, y, s) in st:
            web.put(x, y, 0.15 + 0.85 * rad / FROST_R, 1)
    for y in range(IMPACT[1] - 14, IMPACT[1] + 15):
        for x in range(IMPACT[0] - 20, IMPACT[0] + 21):
            d = math.hypot(x - IMPACT[0], (y - IMPACT[1]) * AS)
            if d < FROST_R:
                web.frost[(x, y)] = d
    for rr in range(4, 26, 2):
        pts = []
        for i in range(10 + rr):
            a = math.radians(198 + i * 70.0 / (10 + rr))
            q = walk(p, tangent(p, a), rr, random.Random(1), 0.0)[-1]
            pts.append((int(round(q[0])), int(round(q[1]))))
        web.glint.append((rr, pts))

    verts = []
    for k in range(NR):
        rr = 19 * rnd.uniform(0.9, 1.15)
        verts.append(at(rays[k], rr))
        a = angs[k] + (angs[(k + 1) % NR] - angs[k]) % (2 * math.pi) / 2
        q = walk(p, tangent(p, a), rr * rnd.uniform(0.7, 1.0), random.Random(400 + k), 0.0)[-1]
        verts.append(q[:2])
    mask = set()
    ys = [v[1] for v in verts]
    n = len(verts)
    for y in range(int(min(ys)) - 1, int(max(ys)) + 2):
        xs = []
        for i in range(n):
            (xa, ya), (xb, yb) = verts[i], verts[(i + 1) % n]
            if (ya <= y + 0.5 < yb) or (yb <= y + 0.5 < ya):
                xs.append(xa + (y + 0.5 - ya) * (xb - xa) / (yb - ya))
        xs.sort()
        for i in range(0, len(xs) - 1, 2):
            for x in range(int(math.ceil(xs[i] - 0.5)), int(math.floor(xs[i + 1] - 0.5)) + 1):
                if 0 <= x < W and 0 <= y < H:
                    mask.add((x, y))
    rim = {}
    for (x, y) in mask:
        for dx, dy in ((0, -1), (-1, 0), (1, 0), (0, 1), (-1, -1), (1, 1), (1, -1), (-1, 1)):
            q = (x + dx, y + dy)
            if q not in mask and 0 <= q[0] < W and 0 <= q[1] < H:
                lit = (q[1] - IMPACT[1]) * AS + (q[0] - IMPACT[0]) * 0.6 < 0
                rim[q] = SHARD if lit else SHARD_DK
    for (x, y), c in list(rim.items()):
        if c == SHARD_DK and (x, y - 1) in mask:
            rim[(x, y - 1)] = CRACK_SH
    web.hole = (mask, rim)
    for y in range(IMPACT[1] - 30, IMPACT[1] + 31):
        for x in range(IMPACT[0] - 44, IMPACT[0] + 45):
            if (x, y) in mask or (x, y) in rim or not (0 <= x < W and 0 <= y < H):
                continue
            d = min(math.hypot(x - mx, (y - my) * AS) for (mx, my) in rim)
            if d < 6:
                web.rimfrost[(x, y)] = 2 if d < 3.5 else 1
    low = sorted(rim, key=lambda q: -q[1])[:40]
    for i in range(5):
        x, y = low[rnd.randrange(len(low))]
        web.chips.append((rnd.uniform(0, 3), x, y, rnd.uniform(-0.4, 0.4), rnd.uniform(0.3, 0.8), rnd.choice((2, 3))))
    m = web.hole[0]
    web.grow = {(x + dx, y + dy) for (x, y) in m for dy in range(-3, 4) for dx in range(-4, 5)
                if 0 <= x + dx < W and 0 <= y + dy < H}
    return web


# ---------------------------------------------------------------- the run-time data
NMAX = 24                       # dtab rows (N = 0..23; the game's N is 2..18)
NCB = 22                        # the break's callbacks (the game's glass noise, $7F88)


def th6(th):
    return max(0, min(63, int(round(th * 63))))


def free(x, y):
    """a pixel the glass layer may write: in the view, not an arc pixel (the arcs stay in front, as the mock draws them)"""
    return 0 <= x < W and 0 <= y < H and x not in PILL[y]


def tint_here(lv, x, y):
    """the mock's dither: level 2 = T50 checker, level 1 = T25 (odd x and odd y)"""
    return ((x + y) & 1) == 0 if lv == 2 else (x & 1) == 1 and (y & 1) == 1


def entries(web):
    """-> [(th6, order, x, y, shadow, frost)] sorted, d per entry computed by the caller"""
    ent = {}

    def put(x, y, t, sh, fr):
        if not free(x, y):
            return
        o = ent.get((x, y))
        if o is None or t < o[0]:
            ent[(x, y)] = (t, sh, fr)
    for (x, y), (th, kind) in web.px.items():                   # the cracks
        put(x, y, th6(th), 0, 0)
    sh = {}
    for (x, y), (th, kind) in web.px.items():                   # the 1-px shadow below a main crack, while the pixel itself is not
        if kind != 0 or y + 1 >= H:                             # cracked yet (the mock: below a visible main crack, not visible)
            continue
        q = (x, y + 1)
        t = th6(th)
        b = web.px.get(q)
        if b is not None and th6(b[0]) <= t:
            continue
        if q not in sh or t < sh[q]:
            sh[q] = t
    out = []
    for (x, y), (t, s_, f_) in ent.items():
        out.append((t, 1, x, y, 0, 0))
    for (x, y), t in sh.items():
        if free(x, y):
            out.append((t, 0, x, y, 1, 0))                      # (a shadow before a crack of the same step: the crack wins)
    taken = set(ent) | set(sh)
    for (x, y), d in web.frost.items():                         # the crazed zone: T25 pixels (odd, odd) appear at d < R,
        if (x, y) in taken or not free(x, y):                   # T50-only pixels (even, even) at d < 0.45 R  (R = 16 F)
            continue
        if (x & 1) and (y & 1):
            t = d / FROST_R
        elif ((x + y) & 1) == 0:
            t = d / (0.45 * FROST_R)
        else:
            continue
        if t <= 1.0:
            out.append((th6(t), 0, x, y, 0, 1))
    out.sort(key=lambda e: (e[0], e[1], e[3], e[2]))
    return out


def tint_tables():
    """512 bytes: [strength][index] (shatter.py's tables: the nearest fixed colour to the blend toward the glass tint that is
    nearer to the tint than the colour itself; identity if none).  The smash's colours (+ the arcs, the crack colours) and the
    kill's colours (+ the crack colours) are two groups: a colour maps only into its own group (the other group's entries hold
    other colours while it is not on the screen).  The landscape's entries are identity here (pilot.s attbuild fills them)."""
    sp = alien2.convert("smash")[0]
    kp = alien2.convert("kill")[0]
    import arcs
    smash = {}
    pal = list(sp) + [(0, 0, 0)] * (32 - len(sp)) + alien2.EYE_RAMP + [alien2.STAR]
    for e, c in zip(alien2pal.SMASH, pal):
        smash[e] = c
    for k, c in enumerate(arcs.rgb()):
        smash[118 + k] = c
    glass = {alien2pal.CRACK: alien2.CRACK, alien2pal.CRACK_SH: alien2.CRACK_SH}
    smash.update(glass)
    kill = {}
    kpal = list(kp) + [(0, 0, 0)] * (32 - len(kp)) + alien2.EYE_RAMP
    for e, c in zip(alien2pal.KILL, kpal):
        kill[e] = c
    kill.update(glass)
    TINT_RGB = (200, 226, 244)
    TINT_A = (9 / 32, 14 / 32)
    dist = lambda a, b: sum(abs(x - y) for x, y in zip(a, b))          # noqa: E731
    tab = bytearray(range(256)) * 2
    for s, a in enumerate(TINT_A):
        for grp in (smash, kill):
            for i, c in grp.items():
                tgt = tuple(c[k] + (TINT_RGB[k] - c[k]) * a for k in range(3))
                di = dist(c, TINT_RGB)
                best = None
                for j, cj in grp.items():
                    if j != i and dist(cj, TINT_RGB) < di:
                        d = dist(cj, tgt)
                        if best is None or d < best[0]:
                            best = (d, j)
                if best:
                    tab[s * 256 + i] = best[1]
    return bytes(tab)


def break_frames():
    """-> [punch][callback 0..21]: the loop frame (index into alien2.LOOP_SEL) to show at each of the break's callbacks.
    0..11 the push: the frame after the impact (the impact frame has the knock star baked in, so it is not held), the fist
    through the glass; 12..21 the pull back (the mock's BACK video frames, each mapped to the last loop frame at or before it)"""
    LS, NL = alien2.LOOP_SEL, alien2.SMASH_N
    BACK = {0: list(range(12, 25)), 1: [35, 36, 37, 38, 0, 1, 2, 3, 4]}
    out = []
    for pn in range(alien2.NCYC):
        i0 = alien2.IMP[pn]
        v0 = LS[i0]

        def lf(v):
            best = i0
            dv = (v - v0) % alien2.VFRAMES
            for j in range(NL):
                li = (i0 + j) % NL
                if (LS[li] - v0) % alien2.VFRAMES <= dv:
                    best = li
                else:
                    break
            return best
        row = [(i0 + 1) % NL] * 12
        bk = BACK[pn]
        for j in range(10):
            row.append(lf(bk[j * len(bk) // 10]))
        out.append(row)
    return out


def build_data(org=0):
    """-> (blob, symbols, info, break frames, tint tables): the canopy's data placed at offset org from A2_BASE (the symbols and
    the pointer tables in it are offsets from A2_BASE)"""
    web = build_web()
    ents = entries(web)
    far = max(math.hypot(x - IMPACT[0], (y - IMPACT[1]) * AS) for (_t, _o, x, y, _s, _f) in ents)
    blob = bytearray()
    sym = {}

    def align(n=2):
        while len(blob) % n:
            blob.append(0)
    # web entries
    sym["W"] = len(blob)
    nfrost = 0
    for (t, _o, x, y, s, f) in ents:
        d = min(255, 1 + int(254 * math.hypot(x - IMPACT[0], (y - IMPACT[1]) * AS) / far))
        blob += struct.pack("<HBB", x | (t << 9) | (s << 15), y | (f << 7), d)
        nfrost += f
    sym["WN"] = len(ents)
    rowl, rowi = [], [0]                                         # per view line y: its entries (offsets, in th order)
    for y in range(H):
        rowl += [4 * i for i, e in enumerate(ents) if e[3] == y]
        rowi.append(len(rowl))
    # glint arcs
    gl = []
    for rr, pts in web.glint:
        seen, q = set(), []
        for (x, y) in pts:
            if free(x, y) and (x, y) not in seen:
                seen.add((x, y))
                q.append((x, y))
        gl.append((rr, q))
    sym["GLI"] = len(blob)
    gofs = []
    p = org + len(blob) + 2 * (len(gl) + 1)
    for rr, q in gl:
        gofs.append(p)
        p += 2 * len(q)
    gofs.append(p)
    for o in gofs:
        blob += struct.pack("<H", o)
    for rr, q in gl:
        for (x, y) in q:
            blob += struct.pack("<H", x | (y << 9))
    sym["GLMAX"] = max(len(q) for rr, q in gl)
    sym["GSEL"] = len(blob)
    for t in range(64):
        rr = 4 + 22 * (t / 63)
        blob.append(min(range(len(gl)), key=lambda i: abs(gl[i][0] - rr)))
    # dtab [N][k]
    sym["DTAB"] = len(blob)
    for N in range(NMAX):
        row = [0] * NMAX
        if N >= 1:
            D = damage(N)
            for k in range(1, min(N, NMAX - 1) + 1):
                row[k] = th6(D[k - 1])
            for k in range(N + 1, NMAX):                          # (blows past N that are not the last: as blow N - 1)
                row[k] = th6(D[-2]) if N >= 2 else 63
        blob += bytes(row)
    sym["NMAX"] = NMAX
    # the break: map, spans, rim + band, chips
    mask, rim = web.hole
    band = {q for q, lv in web.rimfrost.items() if tint_here(lv, *q)}
    sup = set(mask) | set(rim) | band
    reg = sup | web.grow
    reg = {q for q in reg if 0 <= q[0] < W and 0 <= q[1] < H}
    xs = [q[0] for q in reg]
    ys = [q[1] for q in reg]
    bx0, bx1 = max(0, min(xs) - 2), min(W - 1, max(xs) + 2)
    by0, by1 = max(0, min(ys) - 1), min(H - 1, max(ys) + 1)
    bw, bh = bx1 - bx0 + 1, by1 - by0 + 1
    sym.update(BX0=bx0, BY0=by0, BW=bw, BH=bh)
    sym["MAP"] = len(blob)
    for y in range(by0, by0 + bh):
        for x in range(bx0, bx0 + bw):
            f = (1 if (x, y) in sup else 0) | (2 if (x, y) in web.grow else 0) | (4 if (x, y) in mask else 0)
            blob.append(f)
    align()
    sym["SPAN"] = len(blob)                                       # per box row: x0, x1 (x1 < x0: none) of the cleaned span
    for y in range(by0, by0 + bh):
        r = [x for (x, yy) in reg if yy == y]
        if r:
            blob += struct.pack("<HH", min(r), max(r))
        else:
            blob += struct.pack("<HH", 1, 0)
    pal = {SHARD: alien2pal.SHARD, SHARD_DK: alien2pal.SHARD_DK, CRACK_SH: alien2pal.CRACK_SH}
    brk = []                                                     # the band and the rim, by line (pilot.s crow redraws a line's)
    for (x, y) in band:
        if free(x, y):
            brk.append((x, y, 0))
    for (x, y), c in rim.items():
        if free(x, y):
            brk.append((x, y, pal[c]))
    brk.sort(key=lambda e: (e[1], e[0]))
    sym["BRK"] = len(blob)
    for (x, y, c) in brk:
        blob += struct.pack("<HBB", x | ((1 if (x, y) in web.grow else 0) << 15), y, c)
    bri = [0]                                                    # per box row r: its entries brk[bri[r] .. bri[r + 1] - 1]
    for r in range(bh):
        bri.append(bri[-1] + sum(1 for e in brk if e[1] == by0 + r))
    assert bri[-1] == len(brk)
    sym["BRKN"] = len(brk)
    chips = []
    for c in range(NCB):
        px = []
        for (t0, x, y, vx, vy, nn) in web.chips:
            u = c - t0
            if 0 <= u < 12:
                cx, cy = x + vx * u, y + vy * u + 0.12 * u * u
                for j in range(nn):
                    X, Y = int(cx) + (j % 2), int(cy) + (j // 2)
                    if free(X, Y):
                        px.append((X, Y, alien2pal.SHARD if j == 0 else alien2pal.SHARD_DK))
        chips.append(px)
    sym["CHI"] = len(blob)
    p = org + len(blob) + 2 * (NCB + 1)
    for px in chips:
        blob += struct.pack("<H", p)
        p += 4 * len(px)
    blob += struct.pack("<H", p)
    for px in chips:
        for (x, y, col) in px:
            blob += struct.pack("<HBB", x, y, col)
    sym["CHMAX"] = max(len(px) for px in chips)
    align()
    info = dict(entries=len(ents), frost=nfrost, shadow=sum(e[4] for e in ents), glint=[len(q) for rr, q in gl],
                hole=len(mask), rim=len(rim), band=len(band), grow=len(web.grow), box=(bx0, by0, bw, bh), brk=len(brk),
                chips=sum(len(c) for c in chips), bytes=len(blob),
                hole_bbox=(min(q[0] for q in mask), min(q[1] for q in mask), max(q[0] for q in mask), max(q[1] for q in mask)))
    for k in ("W", "GLI", "GSEL", "DTAB", "MAP", "SPAN", "BRK", "CHI"):
        sym[k] += org
    tabs = dict(rowl=[org + v for v in rowl], rowi=[2 * v for v in rowi], bri=[2 * v for v in bri])
    info["tabs"] = tabs
    return bytes(blob), sym, info, break_frames(), tint_tables()


if __name__ == "__main__":
    blob, sym, info, bf, tt = build_data()
    print(info)
    print(sym)
    print(bf)
