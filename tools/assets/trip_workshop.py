"""The trip's workshop kit (beamngFishing/trip/workshop.lua, jack.lua, stitch.lua), built in code as workshop_shapes.py's things are, all of it what
stands in a garage today, worn: the unbolter, a cordless impact gun with its battery for a foot; the jack, a low trolley jack with its handle
off, two pairs of axle stands strapped on; the stitcher, a hand-held wire welder with its spool on its back. Metres, Z up; a tool's working
end is at +y. The jack that stands under a car is drawn in its parts (EXTRA): jack_body (its saddle over the origin, its handle's end at +y),
jack_arm (from its hinge along +y, 0.36 long), jack_head (its top at the origin), jack_handle (from its socket along +y); stand_base (0.20
high), stand_post (its top at the origin); stand_blocks (0.20 high, what a car without wheels stands on when the jack is gone). Its textures: trip_workshop_textures.py."""
import math

import shapes
from shapes import Mesh, box, glow_mat, lathe, mat, pipe, rrect, tex_mat, tube
from camp_shapes import CUT
from workshop_shapes import AXIS, BLACK, DARK, GRIP, RED, SCREW, SILVER, curve, handle, screw, slab

TEX = '/art/shapes/beamngFishing/workshop/'


def _tex(name, file, metallic, rough, bump=False):
    if bump:
        shapes.NORMALS[name] = f'{TEX}{file}.normal.png'
    return tex_mat(name, f'{TEX}{file}.color.png', metallic, rough)


ORANGE = _tex('bfish_shop_orange', 'orange', 0.0, 0.55, True)
COAT = _tex('bfish_shop_coat', 'coat', 0.35, 0.5, True)          # (powder coat, red, chipped to the steel)
YELLOW = _tex('bfish_shop_yellow', 'yellow', 0.3, 0.55, True)
CASE = mat('bfish_shop_case', '#9aa0a3', 0.9, 0.42)              # (die-cast aluminium)
STEEL = mat('bfish_shop_steel', '#74797c', 0.9, 0.38)
DULL = mat('bfish_shop_dull', '#3a3d40', 0.7, 0.55)
PLASTIC = mat('bfish_shop_plastic', '#1f2224', 0.0, 0.6)
RUBBER = mat('bfish_shop_rubber', '#141414', 0.0, 0.92)
COPPER = mat('bfish_shop_copper', '#b06a3e', 0.9, 0.35)
CLEAR = mat('bfish_shop_clear', '#5d6d74', 0.0, 0.08, 0.45)
WIRE = mat('bfish_shop_wire', '#a67c52', 0.9, 0.3)
STRAP = mat('bfish_shop_strap', '#2f4a6b', 0.0, 0.9)
LABEL_GUN = _tex('bfish_shop_label_gun', 'label_gun', 0.0, 0.5)
LABEL_PACK = _tex('bfish_shop_label_pack', 'label_pack', 0.0, 0.5)
LABEL_WELD = _tex('bfish_shop_label_weld', 'label_weld', 0.0, 0.5)
LABEL_JACK = _tex('bfish_shop_label_jack', 'label_jack', 0.0, 0.5)
LED = glow_mat('bfish_shop_led', '#dff2ff', 260)
SCREEN = _tex('bfish_shop_screen', 'screen', 0.0, 0.2)
CARD = mat('bfish_shop_card', '#a98458', 0.0, 0.95)
TAPE = mat('bfish_shop_tape', '#8a6d45', 0.0, 0.35)
CLOTH = mat('bfish_shop_cloth', '#55585c', 0.0, 0.95)


def decal(m, corners, material):
    """A label: four corners (its foot's left, right, its top's right, left, seen from outside), a hair over what it's on."""
    ids = [m.v(p, uv) for p, uv in zip(corners, ((0, 0), (1, 0), (1, 1), (0, 1)))]
    c = [sum(p[i] for p in corners) / 4 for i in range(3)]
    side = abs(corners[0][0] - corners[1][0]) < 1e-9                       # (on a side: out is away from the middle; else on its back)
    m.face(ids, material, away_from=(c[0] * 0.5, c[1], c[2]) if side else (c[0], c[1] + 0.05, c[2]))


def rounded(m, c, half, r, z0, z1, material, k=4, taper=0.0):
    """An upright block with round corners, z0 .. z1, its top drawn in by taper."""
    x, y = c
    h = z1 - z0
    rows = []
    for z, s in ((z0, -0.004), (z0 + 0.004, 0.0), (z1 - 0.004, -taper), (z1, -taper - 0.004)):
        rows.append([((p[0] + x, p[1] + y, z), (0.5 + 0.5 * p[0] / half[0], (z - z0) / h)) for p in rrect(half[0] + s, half[1] + s, r, k, z)])
    slab(m, rows, material, (x, y, (z0 + z1) / 2))


def battery(m, y, label):
    """A drill's battery on the foot of the grip: its rail, its body, a coloured band, its latch, its charge in four lights."""
    rounded(m, (0, y), (0.030, 0.043), 0.008, -0.004, 0.012, PLASTIC)
    rounded(m, (0, y + 0.006), (0.0375, 0.060), 0.011, -0.058, -0.004, PLASTIC, taper=0.002)
    rounded(m, (0, y + 0.006), (0.0385, 0.061), 0.011, -0.040, -0.030, ORANGE)
    for s in (-1, 1):
        box(m, (s * 0.0375 - 0.003, y - 0.016, -0.022), (s * 0.0375 + 0.003, y + 0.016, -0.008), RED)
        x = s * 0.0382
        a, b = (y - 0.045, y + 0.055) if s > 0 else (y + 0.055, y - 0.045)
        decal(m, [(x, a, -0.0555), (x, b, -0.0555), (x, b, -0.0405), (x, a, -0.0405)], label)
    for i in range(4):
        box(m, (-0.014 + i * 0.008, y - 0.0555, -0.020), (-0.009 + i * 0.008, y - 0.0535, -0.016), LED if i < 2 else DARK)


def unbolter():
    """27 cm: housing and vents, a die-cast nose with its rubber ring and a light, a deep socket; the grip, the battery."""
    m = Mesh('camp_unbolter')
    at = (0.0, 0.0, AXIS)
    lathe(m, at, [(-0.118, 0.022), (-0.116, 0.030), (-0.108, 0.036), (-0.100, 0.0375)], PLASTIC, 32, cap0=True)
    lathe(m, at, [(-0.100, 0.0385), (-0.060, 0.0405), (0.010, 0.0405), (0.030, 0.0395)], ORANGE, 36, cap0=True, cap1=True)
    for k in range(8):                                                                       # (vents)
        a = math.radians(-70 + 20 * k)
        for y in (-0.090, -0.078):
            c = (0.0395 * math.sin(a), y, AXIS + 0.0395 * math.cos(a))
            lathe(m, c, [(-0.0045, 0.0028), (0.0045, 0.0028)], BLACK, 8, cap0=True, cap1=True)
    lathe(m, at, [(0.030, 0.0425), (0.032, 0.0440), (0.044, 0.0440), (0.046, 0.0425)], RUBBER, 36, cap0=True, cap1=True)
    lathe(m, at, [(0.046, 0.0400), (0.070, 0.0385), (0.092, 0.0310), (0.104, 0.0235), (0.107, 0.0210)], CASE, 36, cap1=True)
    for k in range(4):
        a = math.radians(45 + 90 * k)
        s = screw(0.0036)
        m.merge(s.transform(lambda p, a=a: (0.0365 * math.sin(a) + p[0], 0.0465 + p[2] * 1.0, AXIS + 0.0365 * math.cos(a) + p[1])))
    lathe(m, at, [(0.107, 0.0120), (0.113, 0.0120)], STEEL, 20)
    # the socket, deep, burnt dark; its hexagon
    lathe(m, at, [(0.112, 0.0150), (0.1135, 0.0168), (0.126, 0.0168), (0.129, 0.0185), (0.166, 0.0185), (0.168, 0.0170)], DULL, 28, cap0=True)
    lathe(m, at, [(0.168, 0.0170), (0.1682, 0.0118)], STEEL, 28)
    lathe(m, at, [(0.1682, 0.0118), (0.150, 0.0115)], BLACK, 6, smooth=False, cap1=True)
    lathe(m, at, [(0.120, 0.0172), (0.1225, 0.0172)], RED, 28)
    # the light under its nose
    box(m, (-0.010, 0.026, AXIS - 0.052), (0.010, 0.052, AXIS - 0.040), PLASTIC)
    box(m, (-0.006, 0.0515, AXIS - 0.0495), (0.006, 0.0530, AXIS - 0.0425), LED)
    # its name along both sides, the speed on a little screen at the back
    for s in (-1, 1):
        x = s * 0.0412
        a, b = (-0.055, 0.026) if s > 0 else (0.026, -0.055)
        decal(m, [(x, a, AXIS - 0.012), (x, b, AXIS - 0.012), (x, b, AXIS + 0.012), (x, a, AXIS + 0.012)], LABEL_GUN)
    handle(m)
    battery(m, -0.088, LABEL_PACK)
    return m


def stitcher():
    """36 cm: a wire welder in one hand. The motor and its screen, the spool under a clear lid on its back, a swan neck with its copper
    nozzle, the earth clamp on its lead."""
    m = Mesh('camp_stitcher')
    at = (0.0, 0.0, AXIS)
    rings = []
    for y, hx, hz in ((-0.120, 0.024, 0.026), (-0.112, 0.030, 0.033), (0.030, 0.031, 0.034), (0.052, 0.024, 0.027), (0.060, 0.018, 0.020)):
        rings.append([((p[0], y, AXIS + p[1]), (0.5 + 0.5 * p[0] / 0.034, (y + 0.12) / 0.18)) for p in rrect(hx, hz, 0.010, 4, 0)])
    slab(m, rings, YELLOW, (0, -0.03, AXIS))
    for s in (-1, 1):
        x = s * 0.0315
        a, b = (-0.100, 0.022) if s > 0 else (0.022, -0.100)
        decal(m, [(x, a, AXIS - 0.022), (x, b, AXIS - 0.022), (x, b, AXIS + 0.010), (x, a, AXIS + 0.010)], LABEL_WELD)
    decal(m, [(-0.020, -0.1205, AXIS - 0.012), (0.020, -0.1205, AXIS - 0.012), (0.020, -0.1205, AXIS + 0.014), (-0.020, -0.1205, AXIS + 0.014)], SCREEN)
    # the spool: wire on a hub, a clear drum round it, a thumb nut
    c = (0.0, -0.045, AXIS + 0.082)
    lathe(m, c, [(-0.022, 0.050), (-0.020, 0.052), (0.020, 0.052), (0.022, 0.050)], CLEAR, 32, axis='x', cap0=True, cap1=True)
    lathe(m, c, [(-0.015, 0.034), (0.015, 0.034)], WIRE, 28, axis='x', cap0=True, cap1=True)
    for x in (-0.017, 0.015):
        lathe(m, c, [(x, 0.044), (x + 0.002, 0.044)], PLASTIC, 28, axis='x', cap0=True, cap1=True)
    lathe(m, c, [(0.022, 0.010), (0.032, 0.009)], DARK, 8, axis='x', cap0=True, cap1=True, smooth=False)
    box(m, (-0.016, -0.085, AXIS + 0.030), (0.016, 0.000, AXIS + 0.046), PLASTIC)
    # the neck, the nozzle, the wire's end
    pipe(m, curve([(0, 0.055, AXIS), (0, 0.090, AXIS + 0.004), (0, 0.120, AXIS + 0.006), (0, 0.150, AXIS - 0.004)], 6), 0.0085, DARK, 14)
    way = (0.0, 0.94, -0.34)
    p = (0.0, 0.146, AXIS - 0.002)
    pipe(m, [p, tuple(p[i] + way[i] * 0.050 for i in range(3))], 0.0125, COPPER, 20)
    pipe(m, [tuple(p[i] + way[i] * 0.049 for i in range(3)), tuple(p[i] + way[i] * 0.0505 for i in range(3))], 0.0095, BLACK, 16)
    pipe(m, [tuple(p[i] + way[i] * 0.040 for i in range(3)), tuple(p[i] + way[i] * 0.064 for i in range(3))], 0.0010, WIRE, 6)
    handle(m)
    battery(m, -0.088, LABEL_PACK)
    # the earth lead round its foot, its clamp
    pipe(m, curve([(0.030, -0.060, -0.040), (0.052, -0.050, -0.052), (0.066, -0.080, -0.055), (0.060, -0.125, -0.054), (0.020, -0.155, -0.050),
                   (-0.035, -0.150, -0.050), (-0.060, -0.110, -0.052)], 7), 0.0042, RUBBER, 9)
    for z in (-0.056, -0.044):
        box(m, (-0.070, -0.112, z), (-0.052, -0.040, z + 0.005), COPPER)
    return m


def plate(m, x0, x1, pts, material):
    """A flat plate across x: an outline (y, z) from x0 to x1."""
    n = len(pts)
    cy, cz = sum(p[0] for p in pts) / n, sum(p[1] for p in pts) / n
    rows = [[((x, y, z), (y * 2, z * 2 + 0.3)) for y, z in pts] for x in (x0, x1)]
    slab(m, rows, material, ((x0 + x1) / 2, cy, cz))


def jack_body():
    m = Mesh('jack_body')
    for s in (-1, 1):
        plate(m, *sorted((s * 0.078, s * 0.084)), [(-0.085, 0.028), (-0.085, 0.052), (-0.030, 0.070), (0.200, 0.092), (0.330, 0.150), (0.440, 0.150), (0.460, 0.060),
                                                 (0.420, 0.045)], COAT)
        lathe(m, (s * 0.096, -0.060, 0.038), [(-0.012, 0.036), (-0.010, 0.038), (0.010, 0.038), (0.012, 0.036)], DULL, 24, axis='x', cap0=True, cap1=True)
        lathe(m, (s * 0.110, -0.060, 0.038), [(-0.004, 0.009), (0.004, 0.009)], SCREW, 12, axis='x', cap0=True, cap1=True)
        lathe(m, (s * 0.070, 0.425, 0.024), [(-0.009, 0.022), (-0.007, 0.024), (0.007, 0.024), (0.009, 0.022)], DULL, 20, axis='x', cap0=True, cap1=True)
        box(m, (s * 0.070 - 0.012, 0.412, 0.026), (s * 0.070 + 0.012, 0.438, 0.050), STEEL)
        x = s * 0.0846
        a, b = (0.215, 0.425) if s > 0 else (0.425, 0.215)
        decal(m, [(x, a, 0.078), (x, b, 0.078), (x, b, 0.128), (x, a, 0.128)], LABEL_JACK)
    for y, r in ((-0.060, 0.009), (0.080, 0.008), (0.345, 0.010)):
        lathe(m, (0, y, 0.045 if y < 0 else 0.075), [(-0.090, r), (0.090, r)], STEEL, 12, axis='x', cap0=True, cap1=True)
    # the pump: a cast block, its ram toward the arm, the release, the socket for the handle
    box(m, (-0.045, 0.300, 0.040), (0.045, 0.430, 0.112), DULL)
    lathe(m, (0, 0.0, 0.086), [(0.120, 0.016), (0.300, 0.016)], STEEL, 18)
    lathe(m, (0, 0.0, 0.086), [(0.230, 0.026), (0.302, 0.026)], DULL, 22, cap0=True)
    box(m, (-0.030, 0.385, 0.112), (0.030, 0.425, 0.150), COAT)
    return m


def jack_arm():
    m = Mesh('jack_arm')
    for s in (-1, 1):
        plate(m, *sorted((s * 0.040, s * 0.047)), [(-0.020, -0.030), (-0.020, 0.022), (0.120, 0.030), (0.360, 0.012), (0.372, -0.004), (0.360, -0.020), (0.120, -0.038)], COAT)
    lathe(m, (0, 0, 0), [(-0.076, 0.011), (0.076, 0.011)], STEEL, 14, axis='x', cap0=True, cap1=True)
    lathe(m, (0, 0.352, -0.004), [(-0.050, 0.009), (0.050, 0.009)], STEEL, 14, axis='x', cap0=True, cap1=True)
    box(m, (-0.041, 0.060, -0.020), (0.041, 0.200, -0.012), COAT)
    return m


def jack_head():
    m = Mesh('jack_head')
    lathe(m, (0, 0, 0), [(-0.045, 0.024), (-0.026, 0.024), (-0.024, 0.052), (-0.014, 0.056)], STEEL, 28, axis='z', cap0=True)
    lathe(m, (0, 0, 0), [(-0.016, 0.050), (0.0, 0.050), (0.001, 0.046)], RUBBER, 28, axis='z', cap0=True, cap1=True)
    return m


def jack_handle(long=0.78):
    m = Mesh('jack_handle')
    lathe(m, (0, 0, 0), [(-0.030, 0.020), (0.070, 0.020)], DULL, 18, cap0=True, cap1=True)
    lathe(m, (0, 0, 0), [(0.060, 0.0125), (long - 0.13, 0.0125)], COAT, 16)
    lathe(m, (0, 0, 0), [(long - 0.14, 0.0155), (long - 0.135, 0.0172), (long - 0.010, 0.0172), (long, 0.013)], RUBBER, 18, cap0=True, cap1=True)
    return m


def stand_base():
    m = Mesh('stand_base')
    h, w = 0.200, 0.088
    for a, b in ((1, 1), (-1, 1), (-1, -1), (1, -1)):
        foot = [(a * w, b * w), (a * w, b * (w - 0.034)), (a * (w - 0.034), b * w)]
        top = [(a * 0.020, b * 0.020), (a * 0.020, b * 0.006), (a * 0.006, b * 0.020)]
        slab(m, [[((x, y, 0.0), (0.2 + x, 0.0)) for x, y in foot], [((x, y, h - 0.020), (0.2 + x, 1.0)) for x, y in top]], YELLOW, (a * 0.05, b * 0.05, h / 2))
        box(m, tuple(min(p, q) for p, q in zip((a * w, b * w, 0), (a * (w - 0.036), b * (w - 0.036), 0.004))),
            tuple(max(p, q) for p, q in zip((a * w, b * w, 0), (a * (w - 0.036), b * (w - 0.036), 0.004))), DULL)
    z = 0.075
    k = 1 - z / h * 0.80
    for a in range(4):                                                                       # (its braces)
        c, s = math.cos(a * math.pi / 2), math.sin(a * math.pi / 2)
        p, q = (w * k - 0.006, w * k - 0.006, z), (w * k - 0.006, -w * k + 0.006, z)
        pipe(m, [(p[0] * c - p[1] * s, p[0] * s + p[1] * c, z), (q[0] * c - q[1] * s, q[0] * s + q[1] * c, z)], 0.0045, STEEL, 8)
    lathe(m, (0, 0, 0), [(h - 0.095, 0.020), (h, 0.020)], YELLOW, 18, axis='z', cap0=True, cap1=True)
    lathe(m, (0, 0, 0), [(h - 0.004, 0.024), (h + 0.004, 0.024)], STEEL, 18, axis='z', cap0=True, cap1=True)
    pipe(m, [(0.018, 0, h - 0.020), (0.052, 0, h - 0.012), (0.090, 0, h - 0.040)], 0.0050, STEEL, 8)
    return m


def stand_post():
    m = Mesh('stand_post')
    box(m, (-0.0105, -0.0140, -0.300), (0.0105, 0.0140, -0.020), STEEL)
    for i in range(14):                                                                      # (its teeth)
        z = -0.290 + i * 0.019
        box(m, (-0.0080, 0.0135, z), (0.0080, 0.0180, z + 0.010), STEEL)
    box(m, (-0.045, -0.018, -0.024), (0.045, 0.018, -0.010), STEEL)
    for s in (-1, 1):
        box(m, tuple(min(p, q) for p, q in zip((s * 0.045, -0.018, -0.012), (s * 0.034, 0.018, 0.0))),
            tuple(max(p, q) for p, q in zip((s * 0.045, -0.018, -0.012), (s * 0.034, 0.018, 0.0))), STEEL)
    box(m, (-0.033, -0.017, -0.011), (0.033, 0.017, -0.003), RUBBER)
    return m


def _timber(m, at, half, along, seed):
    """A sawn block of wood, its grain along x or y ('x', 'y'), a little out of true: camp_shapes' cut wood (its lower half: along the grain; its upper left: the rings of an end)."""
    hx, hy, hz = half
    skew = 0.05 * (shapes.hash01(seed, 3) - 0.5)
    c = 0.004

    def p(u, v, z):
        x, y = (u, v) if along == 'x' else (-v, u)
        return (at[0] + x - skew * y, at[1] + y + skew * x, at[2] + z)
    sides = [((-hy + c, -hz), (hy - c, -hz)), ((hy, -hz + c), (hy, hz - c)), ((hy - c, hz), (-hy + c, hz)), ((-hy, hz - c), (-hy, -hz + c))]
    v0 = 0.45 * shapes.hash01(seed, 7)
    for k, (a, b) in enumerate(sides):                                                       # (its four sides, and the broken edge after each)
        nxt = sides[(k + 1) % 4][0]
        for (q, w), t in (((a, b), 0.20), ((b, nxt), 0.02)):
            lo = (v0 + 0.11 * k) % 0.28
            m.face([m.v(p(-hx, *q), (0.03, lo)), m.v(p(hx, *q), (0.97, lo)), m.v(p(hx, *w), (0.97, lo + t)), m.v(p(-hx, *w), (0.03, lo + t))], CUT, away_from=at)
    rim = [q for a, b in sides for q in (a, b)]
    for u in (-hx, hx):
        m.face([m.v(p(u, *q), (0.25 + 0.15 * q[0] / hy, 0.75 + 0.15 * q[1] / hz)) for q in rim], CUT, away_from=at)


def stand_blocks():
    """What a car without wheels stands on when the jack is gone: two layers of timber, crossed, 0.20 high."""
    m = Mesh('stand_blocks')
    for i, y in enumerate((-0.115, 0.110)):
        _timber(m, (0.012 * (i - 0.5), y, 0.050), (0.205, 0.062, 0.0495), 'x', 11 + i)
    for i, x in enumerate((-0.100, 0.095)):
        _timber(m, (x, 0.010 * (0.5 - i), 0.1495), (0.190, 0.060, 0.0500), 'y', 21 + i)
    return m


def jack():
    """Packed to carry, 58 cm: the jack with its arm down and its handle in two along it, the stands in pairs over it, a strap round the lot."""
    m = Mesh('camp_jack')
    o = (0.0, -0.19, 0.0)
    m.merge(jack_body(), o)
    arm = jack_arm().transform(lambda p: (p[0], -p[1] * 0.985 + 0.36, 0.098 - 0.12 * p[1] + p[2]))
    m.merge(arm, o)
    m.merge(jack_head(), (o[0], o[1], 0.110))
    half = jack_handle(0.50)
    for x in (-0.104, 0.104):
        m.merge(half.transform(lambda p: (p[0], p[1] * 1.0, p[2])), (x, -0.22, 0.118))
    for k, (y, turn) in enumerate(((-0.150, 1), (0.120, 1))):
        for i in range(2):
            s = Mesh('s').merge(stand_base()).merge(stand_post(), (0, 0, 0.262))
            z = 0.150 + 0.050 * i
            m.merge(s.transform(lambda p: (p[0], p[1], p[2] * 1.0)), (0.0, y, z))
    for y in (-0.150, 0.120):
        pts = [(-0.122, 0.020), (-0.122, 0.135), (-0.096, 0.210), (0.096, 0.210), (0.122, 0.135), (0.122, 0.020)]
        for (x0, z0), (x1, z1) in zip(pts, pts[1:]):
            slab(m, [[((x0, y - 0.013, z0), (0, 0)), ((x0, y + 0.013, z0), (1, 0)), ((x0 * 1.02, y + 0.013, z0 + 0.002), (1, 1)), ((x0 * 1.02, y - 0.013, z0 + 0.002), (0, 1))],
                     [((x1, y - 0.013, z1), (0, 0)), ((x1, y + 0.013, z1), (1, 0)), ((x1 * 1.02, y + 0.013, z1 + 0.002), (1, 1)), ((x1 * 1.02, y - 0.013, z1 + 0.002), (0, 1))]],
                 STRAP, ((x0 + x1) / 2 * 0.99, y, (z0 + z1) / 2))
    return m


def _unit(m):
    """A model made to fill the cube of 1 m about the origin: the game stretches it to a part's box."""
    (x0, y0, z0), (x1, y1, z1) = m.bounds()
    return m.transform(lambda p: ((p[0] - (x0 + x1) / 2) / (x1 - x0), (p[1] - (y0 + y1) / 2) / (y1 - y0), (p[2] - (z0 + z1) / 2) / (z1 - z0)))


def part_lump():
    """Something cast and greasy (an engine, a gearbox, an axle) as it lies in a boot: a block, its head, pulleys, a sump."""
    m = Mesh('part_lump')
    rounded(m, (0, 0), (0.20, 0.27), 0.03, 0.10, 0.36, DULL)
    rounded(m, (0, 0), (0.17, 0.25), 0.03, 0.0, 0.11, STEEL)
    rounded(m, (0, 0), (0.15, 0.26), 0.02, 0.36, 0.46, CASE)
    rounded(m, (0, 0), (0.09, 0.24), 0.02, 0.46, 0.52, DARK)
    for z, x, r in ((0.12, 0.0, 0.085), (0.30, 0.09, 0.050), (0.38, -0.08, 0.055)):
        lathe(m, (x, 0, z), [(-0.31, r * 0.8), (-0.30, r), (-0.275, r), (-0.265, r * 0.8)], STEEL, 22, cap0=True, cap1=True)
    lathe(m, (0, 0, 0.20), [(0.26, 0.15), (0.32, 0.15), (0.33, 0.13)], CASE, 24, cap1=True)
    for i in range(4):
        y = -0.18 + 0.12 * i
        pipe(m, curve([(0.18, y, 0.38), (0.26, y, 0.36), (0.27, y * 0.8, 0.26), (0.24, y * 0.6, 0.16)], 5), 0.020, COAT, 10)
    return _unit(m)


def part_wheel():
    """A wheel, its axle along x: tyre, rim, five spokes, its nuts."""
    m = Mesh('part_wheel')
    lathe(m, (0, 0, 0), [(-0.080, 0.205), (-0.092, 0.225), (-0.098, 0.262), (-0.086, 0.292), (-0.060, 0.302), (0.060, 0.302), (0.086, 0.292), (0.098, 0.262),
                         (0.092, 0.225), (0.080, 0.205)], RUBBER, 40, axis='x')
    lathe(m, (0, 0, 0), [(0.082, 0.206), (0.086, 0.196), (0.020, 0.186), (-0.070, 0.190), (-0.082, 0.206)], CASE, 36, axis='x')
    lathe(m, (0, 0, 0), [(0.010, 0.186), (0.046, 0.150), (0.052, 0.060), (0.040, 0.046), (0.040, 0.0)], CASE, 30, axis='x')
    lathe(m, (0, 0, 0), [(-0.060, 0.186), (-0.050, 0.0)], BLACK, 24, axis='x')
    for k in range(4):
        a = math.radians(45 + 90 * k)
        lathe(m, (0, 0.036 * math.cos(a), 0.036 * math.sin(a)), [(0.040, 0.009), (0.056, 0.009)], SCREW, 6, axis='x', cap1=True, smooth=False)
    return _unit(m)


def part_panel():
    """Sheet metal (a door, a bonnet, a bumper) with an old blanket round its edge, tied: flat, its face up."""
    m = Mesh('part_panel')
    rows = []
    for z, s in ((0.0, 0.94), (0.020, 0.98), (0.055, 1.0), (0.075, 0.90)):
        rows.append([((p[0] * s, p[1] * s, z + 0.02 * math.cos(2.2 * p[0]) * (z > 0.03)), (0.5 + p[0], 0.5 + p[1])) for p in rrect(0.50, 0.50, 0.12, 5, 0)])
    slab(m, rows, COAT, (0, 0, 0.04))
    for y in (-0.22, 0.24):
        pipe(m, curve([(-0.505, y, 0.0), (-0.51, y, 0.05), (-0.42, y, 0.098), (0.0, y + 0.01, 0.112), (0.42, y, 0.098), (0.51, y, 0.05), (0.505, y, 0.0)], 5), 0.007, STRAP, 8)
    return _unit(m)


def part_box():
    """Whatever is small enough: a cardboard box, taped, what it is written on it."""
    m = Mesh('part_box')
    rounded(m, (0, 0), (0.5, 0.5), 0.012, 0.0, 0.80, CARD, k=1)
    for s in (-1, 1):
        slab(m, [[((s * 0.01, -0.5, 0.80), (0, 0)), ((s * 0.01, 0.5, 0.80), (0, 1)), ((s * 0.01, 0.5, 0.812), (0, 1)), ((s * 0.01, -0.5, 0.812), (0, 0))],
                 [((s * 0.49, -0.5, 0.86), (1, 0)), ((s * 0.49, 0.5, 0.86), (1, 1)), ((s * 0.49, 0.5, 0.872), (1, 1)), ((s * 0.49, -0.5, 0.872), (1, 0))]], CARD, (s * 0.25, 0, 0.83))
    box(m, (-0.05, -0.505, 0.0), (0.05, 0.505, 0.803), TAPE)
    box(m, (-0.30, -0.30, 0.76), (0.30, 0.30, 0.90), DULL)
    return _unit(m)


def part_seat():
    m = Mesh('part_seat')
    rounded(m, (0, -0.05), (0.24, 0.26), 0.05, 0.05, 0.20, CLOTH, taper=0.02)
    back = Mesh('b')
    rounded(back, (0, 0), (0.23, 0.06), 0.04, 0.0, 0.58, CLOTH, taper=0.03)
    rounded(back, (0, 0), (0.11, 0.045), 0.03, 0.60, 0.74, CLOTH, taper=0.02)
    m.merge(back.transform(lambda p: (p[0], p[1] + 0.20 + 0.25 * p[2], p[2] * 0.97 + 0.14)))
    for s in (-1, 1):
        box(m, (s * 0.18 - 0.015, -0.28, 0.0), (s * 0.18 + 0.015, 0.22, 0.05), DULL)
    return _unit(m)


ITEMS = {
    'unbolter': {'mesh': unbolter, 'mass': 2.9, 'title': 'Unbolter', 'cage_args': (0.0, 0.03)},
    'stitcher': {'mesh': stitcher, 'mass': 6.5, 'title': 'Stitcher', 'cage_args': (0.0, 0.03)},
    'jack': {'mesh': jack, 'mass': 14.0, 'title': 'Jack and stands', 'cage_args': (0.0,)},
}
EXTRA = {'jack_body': jack_body, 'jack_arm': jack_arm, 'jack_head': jack_head, 'jack_handle': jack_handle, 'stand_base': stand_base, 'stand_post': stand_post, 'stand_blocks': stand_blocks,
         'part_lump': part_lump, 'part_wheel': part_wheel, 'part_panel': part_panel, 'part_box': part_box, 'part_seat': part_seat}
# (a part off a car is drawn with the car's own meshes; packed in a boot, and in the inventory, by one of these)
SIZES = {'part_lump': (0.42, 0.62, 0.54), 'part_wheel': (0.20, 0.60, 0.60), 'part_panel': (1.0, 0.9, 0.14), 'part_box': (0.5, 0.42, 0.36), 'part_seat': (0.52, 0.72, 0.92)}
ICONS = {k: (lambda k=k, s=s: EXTRA[k]().transform(lambda p: tuple(p[i] * s[i] for i in range(3)))) for k, s in SIZES.items()}
