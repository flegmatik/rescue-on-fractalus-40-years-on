import colorsys as c
def _hsv(q): return c.rgb_to_hsv(*[v/255 for v in q])
def eyes_y(w, h, img):
    """the angry alien's yellow eyes: yellow blobs in the upper head, surrounded by green skin; merged per eye;
    the pair = the two highest clusters 40..95 px apart. -> ((x,y),(x,y)) or ()"""
    m = [[False]*w for _ in range(h)]
    for y in range(0, int(h*0.45)):
        for x in range(w):
            hh, s, v = _hsv(img[y][x]); m[y][x] = 0.09 < hh < 0.17 and s > 0.62 and v > 0.70
    seen = [[False]*w for _ in range(h)]; bl = []
    for y0 in range(h):
        for x0 in range(w):
            if m[y0][x0] and not seen[y0][x0]:
                st = [(x0, y0)]; seen[y0][x0] = True; pts = []
                while st:
                    x, y = st.pop(); pts.append((x, y))
                    for dx, dy in ((1,0),(-1,0),(0,1),(0,-1),(1,1),(-1,-1),(1,-1),(-1,1)):
                        qx, qy = x+dx, y+dy
                        if 0 <= qx < w and 0 <= qy < h and m[qy][qx] and not seen[qy][qx]: seen[qy][qx] = True; st.append((qx, qy))
                if len(pts) >= 6:
                    cx = sum(p[0] for p in pts)/len(pts); cy = sum(p[1] for p in pts)/len(pts)
                    g = t = 0
                    for yy in range(int(cy)-14, int(cy)+15, 2):
                        for xx in range(int(cx)-14, int(cx)+15, 2):
                            if 0 <= xx < w and 0 <= yy < h:
                                t += 1; hh, s, v = _hsv(img[yy][xx])
                                if 0.18 < hh < 0.45 and s > 0.3: g += 1
                    if g / max(1, t) > 0.30: bl.append([cx, cy, len(pts)])
    cl = []
    for b in sorted(bl, key=lambda b: -b[2]):
        for k in cl:
            if abs(k[0]-b[0]) < 16 and abs(k[1]-b[1]) < 14:
                n = k[2]+b[2]; k[0] = (k[0]*k[2]+b[0]*b[2])/n; k[1] = (k[1]*k[2]+b[1]*b[2])/n; k[2] = n; break
        else: cl.append(b[:])
    cl = [k for k in cl if k[2] >= 20]
    best = None
    for i in range(len(cl)):
        for j in range(i+1, len(cl)):
            a, b = cl[i], cl[j]
            if 40 <= abs(a[0]-b[0]) <= 95 and abs(a[1]-b[1]) <= 16:
                sc = (a[1]+b[1])/2
                if best is None or sc < best[0]: best = (sc, (a[0], a[1]), (b[0], b[1]))
    return best[1:] if best else ()
