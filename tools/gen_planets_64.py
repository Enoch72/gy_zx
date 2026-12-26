"""Genera i 6 minipianeti 8x8 (src/planets_sm.bin, 48 B) e i 6 pianeti 64x64
(Saturno 80x64) multicolor reali ZX Spectrum (8x8 INK+PAPER+BRIGHT, Atkinson
stile Img2Spec, zero flicker) compressi con tiny-LZ77 (src/pl64_*.lz).

Formato tiny-LZ77 (decoder ~35 B in src/cold.asm):
  ctrl = 0          -> fine flusso
  ctrl = 1..127     -> copia 'ctrl' byte letterali
  ctrl = 128..255   -> copia (ctrl - 128) + 3 byte (3..130) da dist = (next + 1) (1..256)
"""
import math
import os

SRC_DIR = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "src")

# Palette reali ZX Spectrum (BRIGHT=1 e BRIGHT=0)
PAL_B = {0:(0,0,0), 1:(0,0,220), 2:(220,0,0), 3:(220,0,220), 4:(0,220,0), 5:(0,220,220), 6:(220,220,0), 7:(250,250,250)}
PAL_N = {0:(0,0,0), 1:(0,0,170), 2:(170,0,0), 3:(170,0,170), 4:(0,170,0), 5:(0,170,170), 6:(170,170,0), 7:(170,170,170)}

ORDER = ("neptune", "uranus", "saturn", "jupiter", "mars", "earth")

# 6 minipianeti 8x8 nitidi (48 B totali; rimossi i vecchi 16x16 da 192 B)
PLANETS_8 = {
    "neptune": [
        "..####..",
        ".######.",
        "###..###",
        "########",
        "##.##.##",
        "########",
        ".######.",
        "..####..",
    ],
    "uranus": [
        ".....###",
        "..####.#",
        ".#####.#",
        "####..#.",
        ".#..####",
        ".#.#####",
        "#.####..",
        "###.....",
    ],
    "saturn": [
        "......##",
        "..####.#",
        ".######.",
        "#####.#.",
        ".#.#####",
        ".######.",
        "#.####..",
        "##......",
    ],
    "jupiter": [
        "..####..",
        ".######.",
        "##....##",
        "########",
        "#.####.#",
        "########",
        ".######.",
        "..####..",
    ],
    "mars": [
        "..####..",
        ".##..##.",
        "###..###",
        "########",
        "##.#####",
        "####.###",
        ".######.",
        "..####..",
    ],
    "earth": [
        "..####..",
        ".##..##.",
        "#.#.##.#",
        "#.##..##",
        "##..##.#",
        "#.##.#.#",
        ".##..##.",
        "..####..",
    ],
}

# Poligoni geografici reali semplificati per la Terra (lon, lat in gradi)
CONTINENTS = {
    "north_america": [
        (-168,66),(-160,70),(-140,70),(-125,70),(-110,68),(-95,69),(-82,66),(-78,56),
        (-65,59),(-55,52),(-60,46),(-66,44),(-70,42),(-75,35),(-81,30),(-80,25),
        (-82,25),(-84,30),(-90,29),(-97,26),(-97,21),(-92,18),(-87,21),(-88,16),
        (-83,14),(-83,9),(-78,8),(-82,7),(-86,11),(-92,15),(-105,19),(-110,24),
        (-114,31),(-117,32),(-122,37),(-124,42),(-124,48),(-130,54),(-138,59),(-150,61),
        (-162,55),(-166,60),
    ],
    "south_america": [
        (-78,9),(-72,12),(-62,10),(-51,2),(-42,-3),(-35,-6),(-35,-12),(-39,-15),
        (-40,-21),(-48,-26),(-53,-34),(-60,-39),(-65,-43),(-67,-50),(-66,-55),(-73,-53),
        (-74,-46),(-72,-35),(-71,-23),(-76,-14),(-81,-5),(-80,2),
    ],
    "greenland": [
        (-45,60),(-33,66),(-22,70),(-18,77),(-28,82),(-48,83),(-62,79),(-72,76),(-55,70),(-52,64),
    ],
    "cuba": [(-85,22),(-79,23),(-74,20),(-79,20),(-83,21)],
    "europe": [
        (-9,37),(-9,43),(-2,43),(-4,48),(2,51),(8,54),(10,58),(5,61),(11,64),(16,68),
        (26,71),(34,69),(42,67),(55,68),(60,55),(45,50),(39,46),(32,46),(29,41),
        (24,40),(23,37),(20,40),(18,40),(16,38),(12,42),(9,44),(5,43),(3,42),(0,39),(-5,36),
    ],
    "uk": [(-6,50),(2,51),(1,53),(-2,58),(-6,58),(-5,54)],
    "ireland": [(-10,52),(-6,52),(-6,55),(-9,55)],
    "iceland": [(-24,64),(-18,64),(-14,65),(-18,66),(-23,66)],
    "africa": [
        (-17,15),(-16,21),(-13,28),(-10,31),(-6,36),(0,36),(10,37),(11,33),(16,31),
        (21,32),(25,31),(32,31),(35,28),(39,20),(43,12),(51,11),(48,4),(41,-2),
        (40,-10),(40,-18),(35,-24),(32,-29),(28,-33),(20,-35),(18,-33),(15,-26),
        (12,-17),(12,-6),(9,-1),(9,4),(2,6),(-4,5),(-8,5),(-13,9),(-17,14),
    ],
    "madagascar": [(44,-25),(47,-25),(50,-14),(49,-12),(46,-16),(44,-20)],
    "arabia": [(35,29),(39,28),(44,32),(48,30),(50,26),(59,23),(56,18),(48,14),(43,13),(39,21)],
    "west_asia": [(26,40),(35,42),(42,42),(52,44),(62,48),(62,25),(54,26),(48,30),(44,33),(36,36),(34,33),(36,30),(32,31)],
}

def point_in_poly(x, y, poly):
    inside = False
    n = len(poly)
    j = n - 1
    for i in range(n):
        xi, yi = poly[i]
        xj, yj = poly[j]
        if ((yi > y) != (yj > y)) and (x < (xj - xi) * (y - yi) / (yj - yi + 1e-12) + xi):
            inside = not inside
        j = i
    return inside

def is_land_geo(lon, lat):
    for poly in CONTINENTS.values():
        if point_in_poly(lon, lat, poly):
            return True
    return False

def hash2(ix, iy, seed):
    n = ix * 374761393 + iy * 668265263 + seed * 1442695041
    n = (n ^ (n >> 13)) * 1274126177
    n = n ^ (n >> 16)
    return (n & 0xFFFF) / 65535.0

def vnoise(x, y, seed=0):
    ix, iy = math.floor(x), math.floor(y)
    fx, fy = x - ix, y - iy
    ux = fx * fx * (3.0 - 2.0 * fx)
    uy = fy * fy * (3.0 - 2.0 * fy)
    a = hash2(ix, iy, seed)
    b = hash2(ix + 1, iy, seed)
    c = hash2(ix, iy + 1, seed)
    d = hash2(ix + 1, iy + 1, seed)
    return a + (b - a) * ux + (c - a) * uy + (a - b - c + d) * ux * uy

def fbm(x, y, octaves=4, seed=0):
    val = 0.0; amp = 0.5; freq = 1.0
    for i in range(octaves):
        val += amp * vnoise(x * freq, y * freq, seed + i * 31)
        freq *= 2.05; amp *= 0.5
    return val

def clamp01(v):
    return 0.0 if v < 0.0 else (1.0 if v > 1.0 else v)

def clamp255(v):
    return 0.0 if v < 0.0 else (255.0 if v > 255.0 else v)

def dist2(a, b):
    dr = a[0] - b[0]; dg = a[1] - b[1]; db = a[2] - b[2]
    return dr*dr*0.299 + dg*dg*0.587 + db*db*0.114

def render_earth():
    W, H = 64, 64
    CX, CY = (W - 1) / 2.0, (H - 1) / 2.0
    RAD = 30.2
    clon, clat, tilt = math.radians(-22), math.radians(12), math.radians(10)
    cos_t, sin_t = math.cos(tilt), math.sin(tilt)
    cos_p, sin_p = math.cos(clat), math.sin(clat)
    lx, ly, lz = -0.34, -0.26, 0.90
    ln = math.sqrt(lx*lx + ly*ly + lz*lz)
    lx, ly, lz = lx/ln, ly/ln, lz/ln
    rgb = [[(0,0,0) for _ in range(W)] for _ in range(H)]
    for y in range(H):
        for x in range(W):
            dx = (x - CX) / RAD; dy = (y - CY) / RAD
            r2 = dx*dx + dy*dy
            if r2 > 1.0: continue
            dz = math.sqrt(max(0.0, 1.0 - r2))
            rx = dx*cos_t - dy*sin_t; ry = dx*sin_t + dy*cos_t; rz = dz
            y_n = -ry
            lat = math.asin(max(-1.0, min(1.0, y_n*cos_p + rz*sin_p)))
            x_e = rx; z_e = rz*cos_p - y_n*sin_p
            lon = clon + math.atan2(x_e, z_e)
            lon_d = ((math.degrees(lon) + 180.0) % 360.0) - 180.0
            lat_d = math.degrees(lat)
            ndotl = dx*lx + dy*ly + dz*lz
            light = clamp01((ndotl + 0.16) / 1.04)
            land = is_land_geo(lon_d, lat_d)
            if lat_d < -68.0 or lat_d > 75.0:
                rgb[y][x] = (int(245*light), int(248*light), int(255*light))
            elif land:
                if (16.0 < lat_d < 32.0) and (-14.0 < lon_d < 56.0):
                    rgb[y][x] = (int(225*light), int(195*light), int(65*light))
                else:
                    rgb[y][x] = (int(15*light), int(225*light), int(30*light))
            else:
                rgb[y][x] = (0, int(15*light), int(225*light))
    return rgb

def render_planet(name):
    if name == "earth":
        return render_earth()
    W = 80 if name == "saturn" else 64
    H = 64
    CX, CY = (W - 1) / 2.0, (H - 1) / 2.0
    RAD = 21.5 if name == "saturn" else (21.0 if name == "uranus" else 29.8)
    lx, ly, lz = -0.45, -0.35, 0.82
    ln = math.sqrt(lx*lx + ly*ly + lz*lz)
    lx, ly, lz = lx/ln, ly/ln, lz/ln
    rgb = [[(0,0,0) for _ in range(W)] for _ in range(H)]

    def ring_sample(x, y):
        if name == "saturn":
            ang = math.radians(-20)
            dx, dy = x - CX, y - CY
            rx = dx*math.cos(ang) - dy*math.sin(ang)
            ry = dx*math.sin(ang) + dy*math.cos(ang)
            ell = (rx/38.0)**2 + (ry/10.6)**2
            if 0.42 <= ell <= 1.0:
                if 0.72 <= ell <= 0.79: return (None, ry)
                rf = math.sqrt(ell); rl = 0.85 + 0.15*math.sin(rf*55.0)
                if ell < 0.50: return ((int(120*rl), int(125*rl), int(145*rl)), ry)
                elif ell < 0.72: return ((int(240*rl), int(225*rl), int(150*rl)), ry)
                else: return ((int(180*rl), int(215*rl), int(215*rl)), ry)
        elif name == "uranus":
            ang = math.radians(-50)
            dx, dy = x - CX, y - CY
            rx = dx*math.cos(ang) - dy*math.sin(ang)
            ry = dx*math.sin(ang) + dy*math.cos(ang)
            ell = (rx/30.2)**2 + (ry/8.0)**2
            if 0.84 <= ell <= 1.0: return ((200, 235, 245), ry)
        return (None, 0.0)

    for y in range(H):
        for x in range(W):
            dx = (x - CX)/RAD; dy = (y - CY)/RAD; r2 = dx*dx + dy*dy
            rcol, rry = ring_sample(x, y)
            if r2 <= 1.0:
                if rcol is not None and rry > 0:
                    rgb[y][x] = rcol; continue
                dz = math.sqrt(max(0.0, 1.0 - r2))
                ndotl = dx*lx + dy*ly + dz*lz
                light = clamp01((ndotl + 0.14)/1.02) ** 0.88
                rim = (1.0 - dz)**3.0 * 0.25 * clamp01(ndotl + 0.35)
                lon = math.atan2(dx, dz)
                lat = math.asin(clamp01((dy + 1.0)*0.5)*2.0 - 1.0)
                if name == "saturn":
                    ang = math.radians(-20)
                    by = dx*math.sin(ang) + dy*math.cos(ang)
                    rshadow = 0.25 if (0.04 < by < 0.16 and ndotl > 0.1) else 1.0
                    turb = fbm(lon*3.0, by*8.0, 3, seed=7)*0.15
                    band = math.sin((by + turb)*14.0)
                    br, bg, bb = 225+25*band, 195+35*band, 90+35*band
                    if abs(by) > 0.65: br, bg, bb = 170, 175, 110
                    cr, cg, cb = br*light*rshadow, bg*light*rshadow, bb*light*rshadow
                elif name == "jupiter":
                    turb = fbm(lon*4.5, lat*6.0, 4, seed=19)*0.22
                    s = math.sin((lat + turb*0.45)*11.5)
                    if s > 0.35: br, bg, bb = 245, 240, 215
                    elif s > -0.25: br, bg, bb = 235, 185, 65
                    else: br, bg, bb = 195, 45, 25
                    gx, gy = (dx+0.20)/0.28, (dy-0.22)/0.16
                    if gx*gx + gy*gy < 1.0:
                        sw = fbm(gx*4.0, gy*4.0, 3, seed=91)
                        br, bg, bb = 235, 30+60*sw, 20
                    cr, cg, cb = br*light, bg*light, bb*light
                elif name == "mars":
                    n = fbm(lon*3.2+2.0, lat*3.2+1.0, 4, seed=42)
                    if lat < -1.08 + n*0.12: br, bg, bb = 245, 245, 250
                    elif n < 0.45: br, bg, bb = 135, 25, 15
                    else: br, bg, bb = 240, 65+90*(n-0.45), 20
                    cr, cg, cb = br*light, bg*light, bb*light
                elif name == "neptune":
                    n = fbm(lon*3.5, lat*7.0, 4, seed=63)
                    band = math.sin(lat*9.0 + n*1.5)
                    gx, gy = (dx-0.14)/0.22, (dy-0.14)/0.14
                    if gx*gx + gy*gy < 1.0: br, bg, bb = 0, 15, 110
                    elif n > 0.68 and abs(dy) < 0.55: br, bg, bb = 230, 245, 255
                    elif band > 0.3: br, bg, bb = 0, 175, 235
                    else: br, bg, bb = 0, 35, 215
                    cr, cg, cb = br*light+rim*60, bg*light+rim*160, bb*light+rim*240
                else:  # uranus
                    n = fbm(lon*2.5, lat*4.5, 3, seed=55)
                    if dy < -0.45: br, bg, bb = 175, 240, 245
                    else: br, bg, bb = 10+30*n, 200+35*n, 215+30*n
                    cr, cg, cb = br*light+rim*70, bg*light+rim*190, bb*light+rim*220
                rgb[y][x] = (int(clamp01(cr/255)*255), int(clamp01(cg/255)*255), int(clamp01(cb/255)*255))
            elif rcol is not None:
                rgb[y][x] = rcol
    return rgb

def best_pair_for_cell(cell_rgb, has_black):
    best_err = 1e18; best = (1, 0, 7)
    for bright, pal in ((1, PAL_B), (0, PAL_N)):
        if has_black:
            for ink in range(1, 8):
                c0, c1 = pal[0], pal[ink]
                err = sum(min(dist2(p, c0), dist2(p, c1)) for p in cell_rgb if p != (0,0,0))
                if err < best_err:
                    best_err = err; best = (bright, 0, ink)
        else:
            for paper in range(8):
                c0 = pal[paper]
                for ink in range(paper + 1, 8):
                    c1 = pal[ink]
                    err = sum(min(dist2(p, c0), dist2(p, c1)) for p in cell_rgb)
                    if err < best_err:
                        best_err = err; best = (bright, paper, ink)
    return best

def quantize_atkinson_bytes(rgb):
    H, W = len(rgb), len(rgb[0])
    ROWS, COLS = H // 8, W // 8
    info = [[None]*COLS for _ in range(ROWS)]
    for r in range(ROWS):
        for c in range(COLS):
            cpx = [rgb[r*8+dy][c*8+dx] for dy in range(8) for dx in range(8)]
            info[r][c] = best_pair_for_cell(cpx, any(p == (0,0,0) for p in cpx))

    buf = [[list(map(float, rgb[y][x])) for x in range(W)] for y in range(H)]
    bits = [[0]*W for _ in range(H)]
    k = [(1,0,1/8), (2,0,1/8), (-1,1,1/8), (0,1,1/8), (1,1,1/8), (0,2,1/8)]
    for y in range(H):
        for x in range(W):
            if rgb[y][x] == (0,0,0):
                continue
            bright, paper, ink = info[y//8][x//8]
            pal = PAL_B if bright else PAL_N
            c0, c1 = pal[paper], pal[ink]
            p = (clamp255(buf[y][x][0]), clamp255(buf[y][x][1]), clamp255(buf[y][x][2]))
            if dist2(p, c1) <= dist2(p, c0):
                bits[y][x] = 1; ch = c1
            else:
                bits[y][x] = 0; ch = c0
            er = (p[0]-ch[0])*0.85; eg = (p[1]-ch[1])*0.85; eb = (p[2]-ch[2])*0.85
            for dx, dy, w in k:
                nx, ny = x+dx, y+dy
                if 0 <= nx < W and 0 <= ny < H and rgb[ny][nx] != (0,0,0):
                    buf[ny][nx][0] += er*w; buf[ny][nx][1] += eg*w; buf[ny][nx][2] += eb*w

    px = bytearray()
    for y in range(H):
        for c in range(COLS):
            v = 0
            for i in range(8): v = (v << 1) | bits[y][c*8+i]
            px.append(v)
    at = bytearray()
    for r in range(ROWS):
        for c in range(COLS):
            bright, paper, ink = info[r][c]
            at.append((bright << 6) | (paper << 3) | ink)
    return bytes(px) + bytes(at)

def compress_lz77(data):
    out = bytearray(); i = 0; n = len(data); lits = bytearray()
    def flush():
        nonlocal lits
        p = 0
        while p < len(lits):
            c = min(127, len(lits) - p)
            out.append(c); out.extend(lits[p:p+c]); p += c
        lits = bytearray()
    while i < n:
        bl = 0; bd = 0
        st = max(0, i - 256); ml = min(130, n - i)
        if ml >= 3:
            for j in range(st, i):
                l = 0
                while l < ml and data[j+l] == data[i+l]: l += 1
                if l >= 3 and l > bl:
                    bl = l; bd = i - j
        if bl >= 3:
            flush(); out.append(128 + (bl - 3)); out.append(bd - 1); i += bl
        else:
            lits.append(data[i]); i += 1
    flush()
    out.append(0)
    return bytes(out)

def main():
    # 1. planets_sm.bin: solo i 6 minipianeti 8x8 (48 B)
    sm = bytearray()
    for name in ORDER:
        for row in PLANETS_8[name]:
            v = 0
            for ch in row: v = (v << 1) | (1 if ch == "#" else 0)
            sm.append(v)
    assert len(sm) == 48
    open(os.path.join(SRC_DIR, "planets_sm.bin"), "wb").write(sm)
    print(f"planets_sm.bin: {len(sm)} B (6 x 8x8)")

    # 2. pl64_0.lz .. pl64_5.lz (64x64, Saturno 80x64)
    tot = 0
    for i, name in enumerate(ORDER):
        raw = quantize_atkinson_bytes(render_planet(name))
        lz = compress_lz77(raw)
        fn = f"pl64_{i}.lz"
        open(os.path.join(SRC_DIR, fn), "wb").write(lz)
        tot += len(lz)
        print(f"{fn} ({name:7s}): raw {len(raw):3d} B -> lz {len(lz):3d} B")
    print(f"TOTALE pl64_*.lz: {tot} B")

if __name__ == "__main__":
    main()
