#!/usr/bin/env python3
"""Genera grafica, tabelle e traiettorie del prototipo (solo libreria standard).
Le sagome sono in shapes.py.

  sprites_raw.bin  navicelle grezze, non spostate: per ogni tipo 5 pose (0-90 gradi)
                   nelle dimensioni 7, 11 e 15; le altre pose si ricavano a run time
  ship.bin         nave del giocatore, gia' ruotata e spostata per ogni posto sull'anello
  objects.bin      satellite e asteroide, grezzi
  tables.asm       posti della nave, stelle, raggio x seno, schermo
  paths.asm        traiettorie dei nemici
"""
import math, os, sys
from shapes import ASTEROID, BARRIER_POD, SATELLITE_FRAMES, SHAPES, SHIP, bitmap
from planets import gen_planets_and_logo
from font import gen_font_bytes

SRC = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'src')
CX, CY = 128, 96
SHIP_POS, SHIP_R = 128, 84      # posti sull'anello e suo raggio
SIZES = (7, 11, 15)
SUB = 8                         # sottocampioni per lato
SHARPEN = .75                   # quanto accentuare fessure e linee sottili
MIN_FIT = .88                   # rimpicciolimento massimo perche' gli angoli restino nel quadrato


def rotate(b, deg):
    """Ruota in senso orario un'immagine di 0/1. Per ogni pixel calcola la copertura, la confronta
    con quella dei vicini (o le fessure si chiuderebbero) e accende i pixel piu' coperti, tanti
    quanti erano accesi nell'originale. Restituisce una lista di interi, uno per riga."""
    n, h = len(b), len(b) / 2
    if deg % 360 == 0:
        return [int(''.join(map(str, r)), 2) for r in b]
    a = math.radians(deg)
    ca, sa = math.cos(a), math.sin(a)
    if abs(ca) < 1e-9 or abs(sa) < 1e-9:
        fit = 1
    else:
        ext = max(max(abs((x + .5 - h) * ca - (y + .5 - h) * sa), abs((x + .5 - h) * sa + (y + .5 - h) * ca))
                  for y in range(n) for x in range(n) if b[y][x])
        fit = max(MIN_FIT, min(1, (h - .4) / ext))
    cov = [[0.0] * (n + 2) for _ in range(n + 2)]
    for py in range(n):
        for px in range(n):
            c = 0
            for sy in range(SUB):
                y = (py + (sy + .5) / SUB - h) / fit
                for sx in range(SUB):
                    x = (px + (sx + .5) / SUB - h) / fit
                    u, w = math.floor(x * ca + y * sa + h), math.floor(-x * sa + y * ca + h)
                    if 0 <= u < n and 0 <= w < n:
                        c += b[w][u]
            cov[py + 1][px + 1] = c / SUB / SUB
    val = {}
    for y in range(1, n + 1):
        for x in range(1, n + 1):
            near = (cov[y - 1][x] + cov[y + 1][x] + cov[y][x - 1] + cov[y][x + 1]) / 4
            val[y, x] = round(cov[y][x] + SHARPEN * (cov[y][x] - near), 6)
    want = round(sum(map(sum, b)) * fit * fit)
    level = max(.3, sorted(val.values(), reverse=True)[want - 1])
    on = {k for k, v in val.items() if v >= level}
    on = {(y, x) for y, x in on             # via i pixel isolati
          if any((y + j, x + i) in on for j in (-1, 0, 1) for i in (-1, 0, 1) if i or j)}
    return [sum(((y, x) in on) << (n - x) for x in range(1, n + 1)) for y in range(1, n + 1)]


def flip_diagonal(rows):
    """Specchia sulla diagonale secondaria: da una posa a N gradi a quella a 90 - N."""
    n = len(rows)
    return [sum((rows[n - 1 - x] >> y & 1) << (n - 1 - x) for x in range(n)) for y in range(n)]


def poses(art):
    """0, 22.5, 45, 67.5, 90 gradi. Le ultime due sono speculari alle prime: identiche per qualita'."""
    b = bitmap(art)
    p0, p1, p2 = [rotate(b, d) for d in (0, 22.5, 45)]
    return [p0, p1, p2, flip_diagonal(p1), flip_diagonal(p0)]


def words(vals, per=12):
    vals = list(vals)
    return ''.join('        dw ' + ', '.join('$%04X' % (v & 0xFFFF) for v in vals[i:i + per]) + '\n'
                   for i in range(0, len(vals), per))


def bytes_(vals, per=16):
    vals = list(vals)
    return ''.join('        db ' + ', '.join('$%02X' % (v & 0xFF) for v in vals[i:i + per]) + '\n'
                   for i in range(0, len(vals), per))


def vram(x, y):
    return 0x4000 | (y & 0xC0) << 5 | (y & 7) << 8 | (y & 0x38) << 2 | x >> 3


# --- Navicelle grezze -------------------------------------------------------------------
def gen_sprites():
    out, sheet = bytearray(), []
    for arts in SHAPES.values():
        line = []
        for size, art in zip(SIZES, sorted(arts, key=len)):
            for rows in poses(art):
                assert len(rows) == size
                line.append((size, rows))
                for r in rows:
                    if size == 7:
                        out.append(r << 1)
                    else:
                        out += (r << (16 - size)).to_bytes(2, 'big')
        sheet.append(line)
    open(os.path.join(SRC, 'sprites_raw.bin'), 'wb').write(out)
    return sheet


# --- Nave -------------------------------------------------------------------------------
def gen_objects():
    """Asteroide (7, 11, 15) e barriera (7, 7): righe di 2 byte. I satelliti stanno in sats_raw.bin."""
    out = bytearray()
    parse = lambda s: [[list(map(int, r.translate({46: '0', 35: '1'}))) for r in s.split()]]
    objs = []
    for a in ASTEROID:
        objs += parse(a)
    for b in BARRIER_POD:
        objs += parse(b)
    for rows in objs:
        assert all(len(r) == len(rows) for r in rows)
        for r in rows:
            out += (int(''.join(map(str, r)), 2) << (16 - len(r))).to_bytes(2, 'big')
    open(os.path.join(SRC, 'objects.bin'), 'wb').write(out)


def gen_sats_raw():
    """7 fotogrammi 15x15 dei satelliti (210 B totali):
    - 0..3: 3 sfere esterne con rilievo 3D (passo +30° orario, ciclo 120°)
    - 4..6: palla interna con spuntoni controrotanti (passo -30° antiorario, ciclo 90°)
    Alternando esterno ($43) e interno ($45/$46) si elimina ogni color clash."""
    out = bytearray()
    # 0..3: 3 palle esterne con pixel di luce/incavo interno (niente cerchi piatti)
    orb_pts = ((-1, -1), (0, -1), (-1, 0), (1, 0), (-1, 1), (0, 1), (1, 1))
    for f in range(4):
        g = [[0] * 15 for _ in range(15)]
        base = f * 30 - 90
        for k in range(3):
            a = math.radians(base + k * 120)
            cx = round(7 + 5.2 * math.cos(a))
            cy = round(7 + 5.2 * math.sin(a))
            for dx, dy in orb_pts:
                x, y = cx + dx, cy + dy
                if 0 <= x < 15 and 0 <= y < 15:
                    g[y][x] = 1
        for row in g:
            v = int(''.join(map(str, row)), 2) << 1
            out += v.to_bytes(2, 'big')
    # 4..6: palla interna (anello con occhio vuoto) + 4 spuntoni controrotanti (-30°/step)
    for f in range(3):
        g = [[0] * 15 for _ in range(15)]
        for dy, span in ((-2, 1), (-1, 2), (0, 2), (1, 2), (2, 1)):
            for dx in range(-span, span + 1):
                g[7 + dy][7 + dx] = 1
        g[7][7] = 0             # occhio centrale vuoto (effetto 3D)
        g[6][6] = 0             # riflesso in alto a sinistra
        base = -f * 30
        for k in range(4):
            a = math.radians(base + k * 90)
            for rr in (3.2, 4.4):
                x = round(7 + rr * math.cos(a))
                y = round(7 + rr * math.sin(a))
                if 0 <= x < 15 and 0 <= y < 15:
                    g[y][x] = 1
        for row in g:
            v = int(''.join(map(str, row)), 2) << 1
            out += v.to_bytes(2, 'big')
    open(os.path.join(SRC, 'sats_raw.bin'), 'wb').write(out)
    return len(out)


def gen_ship():
    """Posti in senso orario da 0 = alto. Salva solo le 17 rotazioni uniche grezze (15x2 B = 30 B
    ciascuna, pixel 0 al bit 15) in ship_dedup.bin; lo shift 0..7 avviene nei registri a runtime."""
    data, where, pos = bytearray(), {}, []
    half = SHIP_POS // 2
    ship = bitmap(SHIP)
    for i in range(SHIP_POS):
        up = not (SHIP_POS // 4 < i < SHIP_POS * 3 // 4)
        j = i if up else (half - i) % SHIP_POS
        t = 2 * math.pi * j / SHIP_POS
        x, y = round(CX + SHIP_R * math.sin(t)) - 7, round(CY - SHIP_R * math.cos(t)) - 7
        # l'immagine cambia ogni 11.25 gradi: angoli troppo vicini farebbero solo tremare i bordi
        deg = (round(j * 32 / SHIP_POS) * 11.25 + 180) % 360
        if deg not in where:
            where[deg] = len(data)
            for r in rotate(ship, deg):
                data += (r << 1).to_bytes(2, 'big')
        enc = (x >> 3) | ((x & 7) << 5)
        pos.append((where[deg], enc, y if up else 2 * CY - y - 14))
    open(os.path.join(SRC, 'ship_dedup.bin'), 'wb').write(data)
    return pos, len(data)


# --- Traiettorie ------------------------------------------------------------------------
# (fotogrammi, raggio finale, angolo percorso in 256esimi di giro). Alla fine di ogni
# traiettoria la navicella torna da sola al suo posto a riposo.
ENTRY = [                       # ingresso, da sopra o sotto lo schermo fino al centro
    [(34, 80, 50), (60, 74, 150), (50, 28, 90)],
    [(30, 78, -40), (36, 70, -80), (34, 52, -60), (36, 28, -50)],
    [(36, 78, 64), (90, 58, 230), (50, 26, 110)],
    [(30, 76, 40), (32, 68, 80), (34, 54, 70), (40, 28, 50)],
]
SLOW = 1.45                     # allunga tutti i tratti: navicelle piu' lente in attacco ed entrata
ENTRY_R = 116                   # raggio iniziale: gia' tutto fuori
ATTACK = [                      # attacco, dal posto a riposo
    [(26, 48, 30), (24, 78, 40), (30, 78, 70), (24, 50, 30), (36, 30, 40)],
    [(26, 48, 40), (22, 74, 50), (30, 78, 80), (26, 52, 50), (34, 34, 30)],
    [(26, 54, -30), (22, 78, -40), (24, 62, -60), (24, 78, -50), (40, 24, -60)],
    [(24, 44, 20), (46, 74, 180), (24, 78, 50), (38, 28, 40)],
]
REST_R = (12, 20)               # raggi dei posti a riposo
R_MIN = 42                      # primo raggio in POLAR_TAB (metà tabella: 10.5 pagine)
R_MAX = 83                      # ultimo raggio della tabella polare


def check_entry(name, path, sign):
    """In ingresso si ritaglia solo in alto e in basso: la navicella non deve toccare i lati
    ne' le scritte negli angoli in alto."""
    for start in (0, 128):
        r, a = ENTRY_R, start
        for f, r1, da in path:
            r0, a0 = r, a
            for i in range(f + 1):
                r, a = r0 + (r1 - r0) * i / f, a0 + sign * da * i / f
                x, y = r * math.sin(a * math.pi / 128), CY - r * math.cos(a * math.pi / 128)
                assert abs(x) < 112 and (abs(x) < 84 or y > 34 or y < -9), (name, start, r, a)
                assert i or f != path[0][0] or r != ENTRY_R or not -8 < y < 200, name


def gen_paths():
    txt = ['; Generato da tools/gen_data.py: non modificare\n'
           '; Tratto: fotogrammi, dr, dang (8.8, per fotogramma), direzione rispetto al raggio\n'
           '; (256 = giro completo). Fotogrammi 0 = fine\n']
    for kind, paths, r0 in (('entry', ENTRY, ENTRY_R), ('attack', ATTACK, 16)):
        names = []
        for n, path in enumerate(paths):
            for sign, suf in ((1, 'a'), (-1, 'b')):
                name = '%s%d%s' % (kind, n, suf)
                names.append(name)
                txt.append(name + ':\n')
                r = r0 * 256
                if kind == 'entry':
                    check_entry(name, path, sign)
                for f, r1, da in path:
                    f = max(4, round(f * SLOW * (0.95 if kind == 'entry' else 1.0)))
                    # gli attacchi partono da posti a riposo che distano da r0 fino a slack pixel
                    slack = max(abs(x - r0) for x in REST_R) if kind == 'attack' else 0
                    assert r1 + slack + 1 <= R_MAX, 'raggio fuori dalla tabella polare'
                    dr, dang = round((r1 * 256 - r) / f), round(sign * da * 256 / f)
                    rm = r / 256 + dr * f / 512
                    head = math.atan2(rm * dang / 256 * 2 * math.pi / 256, dr / 256)
                    txt.append('        db %d\n        dw $%04X, $%04X\n        db $%02X\n'
                               % (f, dr & 0xFFFF, dang & 0xFFFF, round(head * 128 / math.pi) & 255))
                    r += dr * f
                txt.append('        db 0\n')
        txt.append('%s_list:\n        dw %s\n' % (kind, ', '.join(names)))
    open(os.path.join(SRC, 'paths.asm'), 'w', newline='\n').write(''.join(txt))


# --- Tabelle ----------------------------------------------------------------------------
def gen_tables(pos):
    t = ['; Generato da tools/gen_data.py: non modificare\n']
    t.append('; Nave: per ogni posto immagine, colonna, riga in alto\n        org SHIP_TAB\nship_tab:\n')
    for o, col, y in pos:
        t.append('        dw ship_sprites + %d\n        db %d, %d\n' % (o, col, y))
    t.append('; Direzioni di stelle e scintille (velocita\' 8.8 iniziale, 64 direzioni)\n'
             '        org STAR_DIR\nstar_dir:\n')
    for i in range(64):
        a = 2 * math.pi * (i + .5) / 64
        t.append(words([round(1536 * math.sin(a)), round(-1536 * math.cos(a))]))
    t.append('; raggio * seno (r = 42..83): pagina (r-42) / 4, posto ((r-42) mod 4) * 64 + angolo.\n'
             '; Gli angoli sono a meta\' passo, cosi\' il coseno e\' il posto speculare (xor 63)\n'
             '        org POLAR_TAB\n')
    t.append(bytes_(round(r * math.sin((q + .5) * math.pi / 128)) for r in range(R_MIN, R_MAX + 1) for q in range(64)))
    t.append('; Schermo: indirizzo di riga (basso, alto), colonna, maschera del pixel\n        org Y_LO\n')
    # righe fuori schermo: indirizzo 0, nella ROM (vedi clip.asm)
    t.append(bytes_(vram(0, y) & 255 if y < 192 else 0 for y in range(256)))
    t.append(bytes_(vram(0, y) >> 8 if y < 192 else 0 for y in range(256)))
    t.append(bytes_(x >> 3 for x in range(256)))
    t.append(bytes_(128 >> (x & 7) for x in range(256)))
    open(os.path.join(SRC, 'tables.asm'), 'w', newline='\n').write(''.join(t))


def preview(sheet, path):
    from PIL import Image
    im = Image.new('1', (5 * (8 + 12 + 16) + 6, len(sheet) * 17 + 2))
    for j, line in enumerate(sheet):
        x = 2
        for size, rows in line:
            for y, r in enumerate(rows):
                for i in range(size):
                    im.putpixel((x + i, 2 + j * 17 + y), r >> (size - 1 - i) & 1)
            x += size + 1
    im.resize((im.width * 5, im.height * 5)).save(path)


def gen_planets():
    logo, sm, lg = gen_planets_and_logo()
    sm = sm[:48]                # solo le 6 icone mini 8x8 (get_pl_mini)
    open(os.path.join(SRC, 'logo.bin'), 'wb').write(logo)
    open(os.path.join(SRC, 'planets_sm.bin'), 'wb').write(sm)
    open(os.path.join(SRC, 'planets_lg.bin'), 'wb').write(lg)
    return len(logo), len(sm), len(lg)


def gen_font():
    data = gen_font_bytes()
    open(os.path.join(SRC, 'font.bin'), 'wb').write(data)
    return len(data)


def gen_exp_raw():
    """4 stadi x 2 layer disgiunti (A=$46 giallo, B=$42 rosso): 6 particelle (dy<<4|dx) per layer.
    Totale 8 x 6 = 48 B (OR / AND~ pixel a pixel: zero cancellazione sprite vicini)."""
    # Ogni stadio: (lista 6 px Y, lista 6 px R) come coordinate (dx, dy) in 0..14 intorno a (7,7)
    stages = [
        ([(6, 5), (8, 5), (6, 7), (8, 7), (6, 8), (9, 9)],       # stadio 0: nucleo stretto
         [(6, 4), (10, 5), (5, 6), (9, 7), (4, 8), (6, 9)]),
        ([(4, 3), (10, 4), (6, 5), (11, 6), (3, 7), (9, 8)],     # stadio 1: espansione media
         [(7, 2), (10, 3), (2, 5), (8, 6), (11, 7), (4, 9)]),
        ([(2, 2), (6, 3), (12, 4), (2, 6), (14, 8), (4, 10)],    # stadio 2: anello ampio
         [(8, 1), (11, 2), (1, 4), (12, 5), (0, 7), (14, 7)]),
        ([(1, 1), (14, 4), (0, 8), (13, 11), (10, 13), (3, 12)], # stadio 3: frammenti esterni
         [(8, 0), (12, 1), (0, 4), (14, 8), (1, 12), (6, 13)]),
    ]
    out = bytearray()
    for ys, rs in stages:
        for pts in (ys, rs):
            assert len(pts) == 6
            for dx, dy in pts:
                assert 0 <= dx <= 14 and 0 <= dy <= 14
                out.append((dy << 4) | dx)
    open(os.path.join(SRC, 'exp_raw.bin'), 'wb').write(out)
    return len(out)


sheet = gen_sprites()
gen_objects()
nsat = gen_sats_raw()
nexp = gen_exp_raw()
pos, n = gen_ship()
gen_paths()
gen_tables(pos)
nl, ns, nlg = gen_planets()
nf = gen_font()
print('%d navicelle grezze: %d byte; nave: %d byte; satelliti: %d byte; esplosioni: %d byte; logo/pianeti/font: %d/%d/%d/%d byte' % (
    len(SHAPES), len(SHAPES) * 295, n, nsat, nexp, nl, ns, nlg, nf))
if len(sys.argv) > 1:
    preview(sheet, sys.argv[1])
