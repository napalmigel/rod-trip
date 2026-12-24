"""The workshop's things, built in code as shapes.py's are: the debender (an air hammer that pulls bent metal straight), and
what it runs on: a bottle of beer, screwed in under its grip, and a cigar, stuck in its side. Metres, Z up; the debender's
bit is at +y, its grip's end at z = 0. Its textures: workshop_textures.py. ANCHORS: where on it the game puts what moves
(build_props.py writes them to toolshapes.lua, for beamngFishing/bodywork.lua)."""
import math

import shapes
from shapes import (Mesh, add, box, cap, glow_mat, lathe, loft, mat, pipe, rrect, sphere, tex_mat, tube)

TEX = '/art/shapes/beamngFishing/workshop/'


def _tex(name, file, metallic, rough, bump=False):
    if bump:
        shapes.NORMALS[name] = f'{TEX}{file}.normal.png'
    return tex_mat(name, f'{TEX}{file}.color.png', metallic, rough)


BARREL = _tex('bfish_debender_barrel', 'barrel', 0.85, 0.36, True)
PAINT = _tex('bfish_debender_paint', 'paint', 0.25, 0.5, True)
GRIP = _tex('bfish_debender_grip', 'grip', 0.0, 0.85, True)
BIT = _tex('bfish_debender_bit', 'bit', 0.85, 0.32)
DIAL_BEER = _tex('bfish_debender_dial_beer', 'dial_beer', 0.0, 0.25)
DIAL_SMOKE = _tex('bfish_debender_dial_cigar', 'dial_cigar', 0.0, 0.25)
SILVER = mat('bfish_debender_silver', '#b4b9bd', 0.92, 0.28)
DARK = mat('bfish_debender_dark', '#232528', 0.55, 0.42)
BLACK = mat('bfish_debender_black', '#0e0f10', 0.0, 0.7)
RED = mat('bfish_debender_red', '#ad2a2c', 0.2, 0.4)
SPRING = mat('bfish_debender_spring', '#8c9196', 0.95, 0.25)
BRASS = mat('bfish_debender_brass', '#b98f38', 0.95, 0.3)
HOSE = mat('bfish_debender_hose', '#c07a14', 0.0, 0.12)
SCREW = mat('bfish_debender_screw', '#5d6166', 0.9, 0.38)
GLASS = mat('bfish_beer_glass', '#43230d', 0.0, 0.1)
LABEL = _tex('bfish_beer_label', 'label', 0.0, 0.75)
CROWN = mat('bfish_beer_crown', '#b99a45', 0.9, 0.3)
LEAF = _tex('bfish_cigar_leaf', 'cigar', 0.0, 0.8, True)
BAND = _tex('bfish_cigar_band', 'band', 0.35, 0.4)
ASH = mat('bfish_cigar_ash', '#8d8a86', 0.0, 0.95)
TIP = glow_mat('bfish_cigar_tip', '#ff5a1e', 180)

# the bit and the chuck glowing, step by step: (colour, nits, how much of the metal under it still shows)
HOT = [glow_mat(f'bfish_debender_hot{i + 1}', c, n, a) for i, (c, n, a) in enumerate((
    ('#7a1206', 35, 0.45), ('#c22408', 130, 0.65), ('#ff4a10', 420, 0.82), ('#ff9a3c', 1100, 0.92)))]

AXIS = 0.20                    # m: the barrel's height over the grip's end
DIAL_AT = (0.0205, -0.149, AXIS + 0.010)      # a gauge's face (the other at -x)
DIAL_R = 0.0165
SPRING_L = 0.0395              # m: the open spring's length at rest
ANCHORS = {
    'origin': (0.0, 0.0, 0.0),                          # the model's own origin (its parts' too)
    'spring': (0.0, 0.1105, AXIS),                      # the spring's foot
    'tip': (0.0, 0.337, AXIS + 0.007),                  # the bit's end
    'beer': (0.0, -0.094, -0.174),                      # the bottle's foot, its neck in the fitting
    'cigar': (-0.093, 0.016, AXIS + 0.052),             # the cigar's middle
    'cigarWay': (-0.80, 0.50, 0.33),                    # ... and which way it points
    'cigarBurnWay': (-0.018, 0.074, 0.0),               # ... from where along it it burns, and how much (CIGAR_BAND, CIGAR_BURNS)
    'dialBeer': (-DIAL_AT[0], DIAL_AT[1] - 0.0008, DIAL_AT[2]),
    'dialSmoke': (DIAL_AT[0], DIAL_AT[1] - 0.0008, DIAL_AT[2]),
}


def curve(pts, n=8):
    """A smooth line through pts (Catmull-Rom)."""
    out = []
    p = [pts[0]] + list(pts) + [pts[-1]]
    for i in range(1, len(p) - 2):
        for k in range(n):
            t = k / n
            out.append(tuple(0.5 * (2 * p[i][j] + (p[i + 1][j] - p[i - 1][j]) * t
                                    + (2 * p[i - 1][j] - 5 * p[i][j] + 4 * p[i + 1][j] - p[i + 2][j]) * t * t
                                    + (3 * p[i][j] - p[i - 1][j] - 3 * p[i + 1][j] + p[i + 2][j]) * t ** 3) for j in range(3)))
    return out + [tuple(pts[-1])]


def round_axis(m, part, ang, r, y=0.0):
    """part (made at the origin, its outside +z) put on the barrel: at angle ang round it (0: up, + to the right), r out."""
    s, c = math.sin(ang), math.cos(ang)
    m.merge(part.transform(lambda p: (p[0] * c + (p[2] + r) * s, p[1] + y, -p[0] * s + (p[2] + r) * c + AXIS)))


def screw(r, h=0.0016):
    """A cap screw's head, its hex socket, +z out."""
    s = Mesh('screw')
    lathe(s, (0, 0, 0), [(-0.002, r), (h * 0.7, r), (h, r * 0.86)], SCREW, 14, axis='z', cap1=True)
    lathe(s, (0, 0, 0), [(h, r * 0.5), (h + 0.0001, r * 0.5)], BLACK, 6, axis='z', cap1=True, smooth=False)
    return s


def knurl(m, at, y0, y1, r, material, n=46, rows=9, d=0.0013):
    """A diamond-cut band round y: every other point stands out."""
    ids = []
    for j in range(rows + 1):
        y = y0 + (y1 - y0) * j / rows
        ids.append([m.v((at[0] + math.cos(2 * math.pi * (k + 0.5 * (j % 2)) / n) * (r + (d if (k + j) % 2 else 0)), at[1] + y,
                         at[2] + math.sin(2 * math.pi * (k + 0.5 * (j % 2)) / n) * (r + (d if (k + j) % 2 else 0)))) for k in range(n)])
    for j in range(rows):
        mid = (at[0], at[1] + (y0 + y1) / 2, at[2])
        for k in range(n):
            k2 = (k + 1) % n
            a, b, c, e = ids[j][k], ids[j][k2], ids[j + 1][k2], ids[j + 1][k]
            for f in (((a, b, e), (b, c, e)) if j % 2 == 0 else ((a, b, c), (a, c, e))):
                m.face(list(f), material, away_from=mid)


def slab(m, rings, material, inside):
    """A bar through outlines of the same count, closed at both ends."""
    ids = [[m.v(q, uv) for q, uv in ring] for ring in rings]
    n = len(ids[0])
    for a, b in zip(ids, ids[1:]):
        c = tuple(sum(m.verts[i][j] for i in a + b) / (2 * n) for j in range(3))
        for k in range(n):
            m.face([a[k], a[(k + 1) % n], b[(k + 1) % n], b[k]], material, away_from=c)
    m.face(ids[0], material, away_from=inside)
    m.face(ids[-1], material, away_from=inside)


def dial(m, x, material):
    """A gauge on the back: a knurled bezel, its face, turned to who holds it."""
    c = (x, DIAL_AT[1], DIAL_AT[2])
    lathe(m, c, [(0.0004, DIAL_R + 0.0012), (0.018, DIAL_R - 0.001)], DARK, 28)
    lathe(m, c, [(-0.0042, DIAL_R - 0.0008), (-0.0042, DIAL_R + 0.0016), (-0.0026, DIAL_R + 0.0028)], SILVER, 40)
    knurl(m, c, -0.0026, 0.0018, DIAL_R + 0.0024, SILVER, 40, 2, 0.0008)
    lathe(m, c, [(-0.0042, DIAL_R - 0.0008), (0.0, DIAL_R - 0.0012)], BLACK, 28)
    n = 36
    ids = [m.v((c[0] + DIAL_R * math.cos(2 * math.pi * k / n), c[1], c[2] + DIAL_R * math.sin(2 * math.pi * k / n)),
               (0.5 + 0.5 * math.cos(2 * math.pi * k / n), 0.5 + 0.5 * math.sin(2 * math.pi * k / n))) for k in range(n)]
    m.face(ids, material, away_from=(c[0], c[1] + 0.01, c[2]))


def handle(m):
    """The pistol grip: leaning back, grooved for the fingers, stippled rubber with raised blocks; trigger and guard."""
    keys = [(AXIS - 0.022, -0.050, 0.043, 0.0215), (AXIS - 0.045, -0.057, 0.0325, 0.0200), (0.118, -0.066, 0.0280, 0.0192),
            (0.066, -0.079, 0.0270, 0.0192), (0.030, -0.088, 0.0300, 0.0205), (0.014, -0.0925, 0.0325, 0.0215), (0.009, -0.0935, 0.0305, 0.0200)]
    rings, zs = [], [AXIS - 0.022 - (AXIS - 0.031) * i / 26 for i in range(27)]
    for z in zs:
        for (z0, y0, hy0, hx0), (z1, y1, hy1, hx1) in zip(keys, keys[1:]):
            if z1 <= z <= z0:
                t = (z0 - z) / (z0 - z1)
                t = t * t * (3 - 2 * t)
                y, hy, hx = y0 + (y1 - y0) * t, hy0 + (hy1 - hy0) * t, hx0 + (hx1 - hx0) * t
                break
        groove = 0.0034 * math.sin((z - 0.034) / 0.0235 * 2 * math.pi) if 0.034 < z < 0.128 else 0.0
        ring = []
        for px, py, pz in rrect(hx, hy, min(hx, hy) * 0.72, 6, z):
            f = max(0.0, py / hy) ** 2
            ring.append((px * (1 - 0.10 * f), py + y + groove * f, pz))
        rings.append(ring)
    ids, n = [], len(rings[0])
    for i, ring in enumerate(rings):
        row = [m.v(q, (3.0 * k / n, 4.0 * i / len(rings))) for k, q in enumerate(ring + ring[:1])]
        m.alias[row[n]] = row[0]
        ids.append(row)
    for a, b, ra, rb in zip(ids, ids[1:], rings, rings[1:]):
        c = tuple(sum(q[j] for q in ra + rb) / (2 * n) for j in range(3))
        for k in range(n):
            m.face([a[k], a[k + 1], b[k + 1], b[k]], GRIP, away_from=c, smooth=True)
    m.face(ids[-1][:n], DARK, away_from=(0, -0.09, 0.05))
    # the blocks on its sides, little Ls
    for s in (-1, 1):
        for i in range(6):
            z = 0.128 - i * 0.0172
            y = -0.0635 - i * 0.0043
            hx = 0.0189 + (0.0012 if i > 4 else 0) + 0.0002 * i
            for q, turn in ((-0.0105, 1), (0.0065, -1)):
                x0, x1 = sorted((s * (hx - 0.002), s * (hx + 0.0014)))
                box(m, (x0, y + q - 0.0062, z - 0.0052 * turn - 0.0015), (x1, y + q + 0.0062, z - 0.0052 * turn + 0.0015), DARK)
                x = q + 0.0047 * turn
                box(m, (x0, y + x - 0.0015, z - 0.0052), (x1, y + x + 0.0015, z + 0.0052), DARK)
    # the trigger's housing, the trigger (a curved blade), its guard
    box(m, (-0.0135, -0.030, AXIS - 0.064), (0.0135, 0.016, AXIS - 0.034), PAINT)
    for s in (-1, 1):
        lathe(m, (s * 0.0135, -0.004, AXIS - 0.050), [(-0.0012, 0.0042), (0.0012, 0.0042)], SCREW, 12, axis='x', cap0=True, cap1=True)
    rows = []
    for t in (0.0, 0.2, 0.4, 0.6, 0.8, 1.0):
        z, y = AXIS - 0.058 - 0.046 * t, -0.008 - 0.013 * math.sin(math.pi * (0.08 + 0.84 * t)) + 0.006 * t
        rows.append([((-0.0062, y - 0.005, z), (0.5, 0.5)), ((0.0062, y - 0.005, z), (0.5, 0.5)), ((0.0072, y + 0.0035, z), (0.5, 0.5)),
                     ((0.0, y + 0.0062, z), (0.5, 0.5)), ((-0.0072, y + 0.0035, z), (0.5, 0.5))])
    slab(m, rows, RED, (0, -0.015, AXIS - 0.08))
    pipe(m, curve([(0, 0.013, AXIS - 0.060), (0, 0.017, AXIS - 0.084), (0, 0.009, AXIS - 0.108), (0, -0.014, AXIS - 0.119),
                   (0, -0.043, AXIS - 0.113)], 7), 0.0034, DARK, 9)


def debender_body():
    """All of it that doesn't hammer. From the back: two gauges side by side under a brow, a chipped grey-blue housing with
    cooling slots, a turned aluminium barrel with the maker's print and a rail on top, a red ring, an eight-sided collar and
    its neck; a pistol grip; a brass fitting under it for the bottle, and a hose of beer from there up into the housing; a
    brass clip in the side for the cigar; an aerial."""
    m = Mesh('debender_body')
    at = (0.0, 0.0, AXIS)
    # the housing, its slots, its screws
    lathe(m, at, [(-0.140, 0.030), (-0.137, 0.038), (-0.130, 0.0435), (-0.120, 0.0465), (-0.092, 0.0475), (-0.089, 0.0465)], PAINT, 36, cap0=True, cap1=True)
    for k in range(7):
        a = math.radians(-105 + 35 * k)
        if abs(k - 3) < 1:
            continue
        slot = Mesh('slot')
        box(slot, (-0.0022, -0.0125, -0.004), (0.0022, 0.0125, 0.0004), BLACK)
        box(slot, (-0.0040, -0.0145, -0.004), (-0.0024, 0.0145, 0.0008), DARK)
        box(slot, (0.0024, -0.0145, -0.004), (0.0040, 0.0145, 0.0008), DARK)
        round_axis(m, slot, a, 0.0470, -0.107)
    # the barrel: a groove at each end, the print between
    lathe(m, at, [(-0.089, 0.0425), (-0.086, 0.0425)], BLACK, 40)
    lathe(m, at, [(-0.086, 0.0436), (-0.0845, 0.0446), (0.0465, 0.0436), (0.048, 0.0426)], BARREL, 44)
    lathe(m, at, [(0.048, 0.0415), (0.051, 0.0415)], BLACK, 40)
    lathe(m, at, [(0.051, 0.0440), (0.0520, 0.0455), (0.0565, 0.0455), (0.0575, 0.0440)], RED, 44, cap0=True, cap1=True)
    # the rail on top
    top = Mesh('rail')
    box(top, (-0.0085, -0.066, -0.004), (0.0085, 0.036, 0.0030), DARK)
    for i in range(9):
        y = -0.062 + i * 0.0112
        box(top, (-0.0100, y, 0.0026), (0.0100, y + 0.0064, 0.0064), DARK)
    box(top, (-0.0016, 0.0285, 0.0060), (0.0016, 0.0330, 0.0135), RED)                      # (a sight, for dents)
    round_axis(m, top, 0.0, 0.0440)
    # the collar: eight sides, a screw in every other one; the neck in its open spring
    lathe(m, at, [(0.0575, 0.0445), (0.0610, 0.0475), (0.0800, 0.0475), (0.0860, 0.0450), (0.1060, 0.0340), (0.1090, 0.0310)], DARK, 8, cap0=True,
          cap1=True, smooth=False)
    for k in range(4):
        round_axis(m, screw(0.0052), math.radians(22.5 + 90 * k), 0.0438, 0.0705)
    lathe(m, at, [(0.108, 0.0215), (0.158, 0.0215)], SILVER, 24)
    handle(m)
    # the fitting for the bottle, the hose of beer from it up into the housing
    f = (0.0, -0.094, 0.0)
    lathe(m, f, [(0.0040, 0.0235), (0.0100, 0.0235)], DARK, 28, axis='z', cap0=True, cap1=True)
    lathe(m, f, [(-0.0080, 0.0205), (-0.0070, 0.0215), (0.0030, 0.0215), (0.0040, 0.0205)], BRASS, 6, axis='z', cap0=True, cap1=True, smooth=False)
    lathe(m, f, [(-0.0125, 0.0175), (-0.0120, 0.0185), (-0.0080, 0.0185)], BRASS, 28, axis='z', cap0=True)
    lathe(m, (-0.019, -0.094, -0.002), [(-0.0100, 0.0052), (0.0, 0.0052)], BRASS, 6, axis='x', cap0=True, smooth=False)
    pipe(m, [(-0.027, -0.094, -0.002), (-0.0325, -0.0945, -0.0005), (-0.0355, -0.0955, 0.0045), (-0.0365, -0.097, 0.0110)], 0.0046, BRASS, 12)
    pipe(m, curve([(-0.0365, -0.0965, 0.0080), (-0.0395, -0.1010, 0.0300), (-0.0430, -0.1060, 0.0700), (-0.0480, -0.1050, 0.1150),
                   (-0.0560, -0.0980, 0.1560), (-0.0585, -0.0930, 0.1830), (-0.0520, -0.0915, 0.1990)], 7), 0.0040, HOSE, 12)
    pipe(m, [(-0.0575, -0.0925, 0.1900), (-0.0530, -0.0915, 0.1978), (-0.0440, -0.0915, 0.2010)], 0.0056, BRASS, 12)
    for z, y, x in ((0.0135, -0.0975, -0.0370), (0.1835, -0.0930, -0.0585)):
        lathe(m, (x, y, z), [(-0.0020, 0.0060), (0.0020, 0.0060)], SCREW, 14, axis='z', cap0=True, cap1=True)
    # the cigar's clip: a flange with two screws, a socket
    way = ANCHORS['cigarWay']
    c = ANCHORS['cigar']
    foot = tuple(c[i] - way[i] * 0.060 for i in range(3))
    for d, r in ((-0.012, 0.0145), (0.000, 0.0125)):
        a = tuple(foot[i] + way[i] * d for i in range(3))
        b = tuple(foot[i] + way[i] * (d + 0.013) for i in range(3))
        pipe(m, [a, b], r, BRASS if r < 0.014 else DARK, 18)
    # the gauges under their brow, the aerial on its spring
    dial(m, -DIAL_AT[0], DIAL_BEER)
    dial(m, DIAL_AT[0], DIAL_SMOKE)
    brow = []
    for i in range(15):
        a = math.radians(-62 + 124 * i / 14)
        y0, r = -0.1575 + 0.0035 * abs(math.sin(a)), 0.0
        x, z = 0.0455 * math.sin(a), DIAL_AT[2] - 0.004 + 0.0265 * math.cos(a)
        brow.append([((x, y0, z), (i / 14, 0.1)), ((x, -0.126, z + 0.002), (i / 14, 0.6)), ((x * 1.05, -0.126, z + 0.0055), (i / 14, 0.9)),
                     ((x * 1.05, y0, z + 0.0032), (i / 14, 0.3))])
    slab(m, brow, PAINT, (0, -0.14, DIAL_AT[2]))
    tube(m, (0.0, -0.113, AXIS + 0.044), (0.0, -0.113, AXIS + 0.0525), 0.0115, 0.0085, 18, DARK, axis='z')
    pipe(m, [(0.0042 * math.cos(2 * math.pi * i / 12), -0.113 + 0.0042 * math.sin(2 * math.pi * i / 12), AXIS + 0.052 + 0.016 * i / 60)
             for i in range(61)], 0.0013, SPRING, 6)
    tube(m, (0.0, -0.113, AXIS + 0.052), (0.0, -0.113, AXIS + 0.112), 0.0022, 0.0014, 8, SILVER, axis='z')
    sphere(m, (0.0, -0.113, AXIS + 0.1155), 0.0064, SILVER, 9, 16)
    return m


def debender_spring():
    """The open spring round its neck, from y = 0: the game squeezes it as the head hammers."""
    m = Mesh('debender_spring')
    turns, seg = 5.5, 22
    pipe(m, [(0.0268 * math.cos(2 * math.pi * i / seg), SPRING_L * i / (turns * seg), 0.0268 * math.sin(2 * math.pi * i / seg))
             for i in range(int(turns * seg) + 1)], 0.0026, SPRING, 8)
    return m


def debender_head():
    """What hammers: the retainer, a knurled chuck, a forked bit blued by the heat."""
    m = Mesh('debender_head')
    at = (0.0, 0.0, AXIS)
    # the retainer, the chuck, its lip
    lathe(m, at, [(0.1510, 0.0270), (0.1525, 0.0318), (0.1770, 0.0318), (0.1785, 0.0300)], SILVER, 36, cap0=True, cap1=True)
    lathe(m, at, [(0.1620, 0.0322), (0.1635, 0.0322)], BLACK, 36)
    round_axis(m, screw(0.0045), math.radians(-58), 0.0316, 0.1705)
    round_axis(m, screw(0.0045), math.radians(122), 0.0316, 0.1705)
    for y in (0.1815, 0.1860):
        lathe(m, at, [(y - 0.0024, 0.0250), (y, 0.0282), (y + 0.0024, 0.0250)], DARK, 28)
    lathe(m, at, [(0.1890, 0.0295), (0.1905, 0.0322), (0.1925, 0.0322)], DARK, 36, cap0=True)
    knurl(m, at, 0.1925, 0.2225, 0.0318, DARK, 48, 10, 0.0014)
    lathe(m, at, [(0.2225, 0.0322), (0.2240, 0.0322), (0.2255, 0.0305)], DARK, 36)
    lathe(m, at, [(0.2255, 0.0312), (0.2350, 0.0300), (0.2375, 0.0270), (0.2378, 0.0150), (0.2330, 0.0140)], SILVER, 36)
    lathe(m, at, [(0.2330, 0.0142), (0.2335, 0.0080)], BLACK, 20)
    # the bit: shank, collar, a fork that curls up
    lathe(m, at, [(0.2300, 0.0090), (0.2560, 0.0090)], BIT, 18, vtile=0.12)
    lathe(m, at, [(0.2560, 0.0120), (0.2580, 0.0138), (0.2640, 0.0138), (0.2660, 0.0120)], SILVER, 18, cap0=True, cap1=True)
    lathe(m, at, [(0.2660, 0.0088), (0.2860, 0.0080)], BIT, 18, vtile=0.12)

    def section(y, x0, x1, t, up):
        v = max(0.0, min(1.0, (y - 0.262) / 0.078))
        z = AXIS + up
        return [((x0, y, z - t), (0.2, v)), ((x1, y, z - t), (0.8, v)), ((x1, y, z + t), (0.8, v)), ((x0, y, z + t), (0.2, v))]
    slab(m, [section(0.2800, -0.0078, 0.0078, 0.0074, 0.0), section(0.2920, -0.0125, 0.0125, 0.0056, 0.0002),
             section(0.3060, -0.0205, 0.0205, 0.0040, 0.0010)], BIT, (0, 0.293, AXIS))
    for s in (-1, 1):
        prong = [section(0.3055, *sorted((s * 0.0010, s * 0.0205)), 0.0040, 0.0010), section(0.3160, *sorted((s * 0.0052, s * 0.0222)), 0.0033, 0.0024),
                 section(0.3270, *sorted((s * 0.0074, s * 0.0222)), 0.0024, 0.0046), section(0.3370, *sorted((s * 0.0096, s * 0.0200)), 0.0008, 0.0076)]
        slab(m, prong, BIT, (s * 0.013, 0.32, AXIS + 0.003))
    return m


def debender():
    """49 cm with its bit: the three together (lying about; in the hands the game moves them)."""
    return Mesh('camp_debender').merge(debender_body()).merge(debender_spring(), ANCHORS['spring']).merge(debender_head())


def debender_hot(step):
    """A skin of light over the bit, and from step 2 on over the chuck's lip too: laid over the head."""
    m, mt, at, g = Mesh(f'debender_hot{step}'), HOT[step - 1], (0.0, 0.0, AXIS), 0.0005
    lathe(m, at, [(0.2385, 0.0090 + g), (0.2555, 0.0090 + g)], mt, 18)
    lathe(m, at, [(0.2555, 0.0120 + g), (0.2580, 0.0138 + g), (0.2640, 0.0138 + g), (0.2665, 0.0120 + g)], mt, 18, cap0=True, cap1=True)
    lathe(m, at, [(0.2665, 0.0088 + g), (0.2860, 0.0080 + g)], mt, 18)
    for a, b in (((0.2795, 0.0, 0.0078, 0.0074, 0.0), (0.2925, 0.0, 0.0125, 0.0056, 0.0002)), ((0.2925, 0.0, 0.0125, 0.0056, 0.0002), (0.3065, 0.0, 0.0205, 0.0040, 0.0010))):
        slab(m, [[((-w - g, y, AXIS + up - t - g), (0.5, 0.5)), ((w + g, y, AXIS + up - t - g), (0.5, 0.5)), ((w + g, y, AXIS + up + t + g), (0.5, 0.5)),
                  ((-w - g, y, AXIS + up + t + g), (0.5, 0.5))] for y, _, w, t, up in (a, b)], mt, (0, (a[0] + b[0]) / 2, AXIS))
    for s in (-1, 1):
        rows = []
        for y, x0, x1, t, up in ((0.3060, 0.0010, 0.0205, 0.0040, 0.0010), (0.3160, 0.0052, 0.0222, 0.0033, 0.0024), (0.3270, 0.0074, 0.0222, 0.0024, 0.0046),
                                 (0.3375, 0.0096, 0.0200, 0.0008, 0.0076)):
            lo, hi = sorted((s * (x0 - g), s * (x1 + g)))
            rows.append([((lo, y, AXIS + up - t - g), (0.5, 0.5)), ((hi, y, AXIS + up - t - g), (0.5, 0.5)), ((hi, y, AXIS + up + t + g), (0.5, 0.5)),
                         ((lo, y, AXIS + up + t + g), (0.5, 0.5))])
        slab(m, rows, mt, (s * 0.013, 0.32, AXIS + 0.003))
    if step > 1:
        lathe(m, at, [(0.2255, 0.0312 + g), (0.2350, 0.0300 + g), (0.2375, 0.0270 + g), (0.2380, 0.0150)], HOT[step - 2], 30)
    if step > 2:
        lathe(m, at, [(0.1915, 0.0322 + 0.002), (0.2235, 0.0322 + 0.002)], HOT[step - 3], 30)
    return m


def needle():
    """A gauge's needle, on its hub, pointing up; seen from -y."""
    m = Mesh('debender_needle')
    r = DIAL_R
    slab(m, [[((-0.0013, -0.0006, -r * 0.28), (0.5, 0.5)), ((0.0013, -0.0006, -r * 0.28), (0.5, 0.5)), ((0.0013, 0.0, -r * 0.28), (0.5, 0.5)), ((-0.0013, 0.0, -r * 0.28), (0.5, 0.5))],
             [((-0.0004, -0.0006, r * 0.80), (0.5, 0.5)), ((0.0004, -0.0006, r * 0.80), (0.5, 0.5)), ((0.0004, 0.0, r * 0.80), (0.5, 0.5)), ((-0.0004, 0.0, r * 0.80), (0.5, 0.5))]], RED, (0, -0.0003, 0.001))
    lathe(m, (0, 0, 0), [(-0.0016, 0.0024), (-0.0012, 0.0030), (0.0004, 0.0030)], DARK, 14, cap0=True)
    return m


def beer():
    """A stubby bottle, 19 cm: brown glass, its paper label, a crown cap."""
    m = Mesh('camp_beer')
    o = (0.0, 0.0, 0.0)
    lathe(m, o, [(0.0, 0.026), (0.004, 0.0305), (0.104, 0.0305), (0.118, 0.028), (0.136, 0.018), (0.152, 0.0135), (0.176, 0.0125),
                 (0.178, 0.0145), (0.184, 0.0145)], GLASS, 40, axis='z', cap0=True, cap1=True)
    lathe(m, o, [(0.024, 0.0309), (0.080, 0.0309)], LABEL, 40, axis='z')
    crown = [(0.1815, 0.0172), (0.1840, 0.0158), (0.1895, 0.0154), (0.1910, 0.0125)]
    ids = [[m.v((math.cos(2 * math.pi * k / 42) * (r + (0.0011 if j == 0 and k % 2 else 0)), math.sin(2 * math.pi * k / 42) * (r + (0.0011 if j == 0 and k % 2 else 0)), z))
            for k in range(42)] for j, (z, r) in enumerate(crown)]
    for a, b in zip(ids, ids[1:]):
        for k in range(42):
            m.face([a[k], a[(k + 1) % 42], b[(k + 1) % 42], b[k]], CROWN, away_from=(0, 0, 0.18))
    m.face(ids[-1], CROWN, away_from=(0, 0, 0.18))
    return m


CIGAR_BAND = -0.018            # m: where, from its middle, the part that burns begins (behind it: the mouth end, the band) ...
CIGAR_BURNS = 0.074            # m: ... and how much there is of it


def cigar():
    """A cigar, 12 cm, lying along y, its mouth end at -y."""
    m = cigar_stub()
    m.name = 'camp_cigar'
    m.merge(cigar_leaf(), (0.0, CIGAR_BAND, 0.0))
    lathe(m, (0.0, 0.0, 0.0095), [(CIGAR_BAND + CIGAR_BURNS - 0.0005, 0.0092), (CIGAR_BAND + CIGAR_BURNS, 0.0091)], LEAF, 24, cap1=True)
    return m


def cigar_stub():
    """What doesn't burn: the mouth end and the band."""
    m, at = Mesh('cigar_stub'), (0.0, 0.0, 0.0095)
    lathe(m, at, [(-0.062, 0.005), (-0.058, 0.0082), (-0.04, 0.0092), (CIGAR_BAND, 0.0093)], LEAF, 24, vtile=0.06, cap0=True)
    lathe(m, at, [(-0.036, 0.0097), (-0.022, 0.0098)], BAND, 24)
    return m


def cigar_leaf():
    """What does, from y = 0: the game shortens it as it's smoked."""
    m = Mesh('cigar_leaf')
    lathe(m, (0.0, 0.0, 0.0095), [(0.0, 0.0093), (CIGAR_BURNS * 0.8, 0.0095), (CIGAR_BURNS, 0.0092)], LEAF, 24, vtile=0.06)
    return m


def cigar_ember():
    """The burning end, from y = 0: a glowing ring, the ash."""
    m, at = Mesh('cigar_ember'), (0.0, 0.0, 0.0095)
    lathe(m, at, [(-0.0005, 0.0095), (0.0025, 0.0095)], TIP, 24)
    lathe(m, at, [(0.0025, 0.0092), (0.0100, 0.0082), (0.0120, 0.0060)], ASH, 14, cap1=True, smooth=False)
    return m


ITEMS = {'debender': debender, 'beer': beer, 'cigar': cigar}
EXTRA = {'cigar_stub': cigar_stub, 'cigar_leaf': cigar_leaf, 'cigar_ember': cigar_ember, 'debender_needle': needle, 'debender_body': debender_body, 'debender_spring': debender_spring,
         'debender_head': debender_head, **{f'debender_hot{i}': (lambda i=i: debender_hot(i)) for i in (1, 2, 3, 4)}}
