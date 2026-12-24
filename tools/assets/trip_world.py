"""What people left by the road (mod/.../beamngFishing/trip/gear_world.lua): a warning triangle, a wheel cover, a car radio, a cable's
copper, a power bank, a mug, a hi-vis vest, a car's dust cover, a child seat, a stop sign, a catalytic converter, a charging cable; and the crows that sit on wrecks (EXTRA: trip/crows.lua draws them). Metres, Z up, standing on z = 0, facing +y.
Round things of bone and feather are solids of capsules run together, as the ducks are (ducks.py)."""
import math

import numpy as np

import shapes
from ducks import _capsule, _flat
from hands import _smin, surface
from shapes import Mesh, add, box, cap, glow_mat, lathe, loft, mat, pipe, rrect, sphere, tex_mat, tube

TEX = '/art/shapes/beamngFishing/trip/'
RED = mat('bfish_tri_red', '#c8180f', 0.0, 0.28)
ORANGE = mat('bfish_tri_orange', '#ff5a1e', 0.0, 0.5)
ZINC = mat('bfish_tri_foot', '#7d8286', 0.85, 0.45)
COVER = mat('bfish_cap_silver', '#a4a8ab', 0.45, 0.38)
CAPDARK = mat('bfish_cap_dark', '#1b1c1e', 0.1, 0.65)
TIEW = mat('bfish_cap_tie', '#e8e6df', 0.0, 0.5)
TIN = mat('bfish_radio_case', '#8b8f92', 0.8, 0.42)
FACE = mat('bfish_radio_face', '#101113', 0.05, 0.32)
LCD = mat('bfish_radio_lcd', '#1d3a4a', 0.0, 0.12)
KNOB = mat('bfish_radio_knob', '#2a2c2f', 0.3, 0.35)
WIRES = [mat(f'bfish_radio_wire{i}', c, 0.0, 0.55) for i, c in enumerate(('#b3201a', '#e3c11f', '#1e1f21', '#2c5a9c'))]
COPPER = mat('bfish_copper', '#b0602f', 1.0, 0.34)
VERDIGRIS = mat('bfish_copper_dull', '#6e4a33', 0.7, 0.6)
TIE = mat('bfish_copper_tie', '#1d1e1f', 0.0, 0.7)
PB_CASE = mat('bfish_pb_case', '#26282b', 0.05, 0.55)
PB_SIDE = mat('bfish_pb_side', '#ff7a1a', 0.0, 0.5)
PB_LED = glow_mat('bfish_pb_led', '#58c8ff', 60)
PB_OFF = mat('bfish_pb_led_off', '#3b3f44', 0.0, 0.4)
PORT = mat('bfish_pb_port', '#0c0d0e', 0.3, 0.5)
STEEL = mat('bfish_mug_steel', '#a9adb0', 0.9, 0.3)
MUGC = mat('bfish_mug_coat', '#2f5d62', 0.1, 0.55)
RUBBER = mat('bfish_mug_lid', '#17181a', 0.0, 0.6)
VIS = mat('bfish_vest_yellow', '#c8e017', 0.0, 0.85)
SHEET = mat('bfish_cover_cloth', '#8d9297', 0.0, 0.92)
HEM = mat('bfish_cover_hem', '#3a3d41', 0.0, 0.9)
STRIP = mat('bfish_vest_strip', '#b9bdc0', 0.35, 0.32)
SEATP = mat('bfish_cs_shell', '#2b2d31', 0.0, 0.55)
SEATC = mat('bfish_cs_cloth', '#5d6670', 0.0, 0.95)
SEATR = mat('bfish_cs_red', '#9c2b2b', 0.0, 0.8)
STRAP = mat('bfish_cs_strap', '#1b1c1f', 0.0, 0.85)
SIGNR = mat('bfish_sign_red', '#a3161a', 0.1, 0.42)
SIGNW = mat('bfish_sign_white', '#dcdad2', 0.1, 0.45)
SIGNB = mat('bfish_sign_back', '#8f9496', 0.85, 0.5)
STAIN = mat('bfish_cat_steel', '#8d8678', 0.9, 0.42)
BLUED = mat('bfish_cat_blued', '#5b5148', 0.85, 0.45)
CUTM = mat('bfish_cat_cut', '#c6c8ca', 1.0, 0.25)
COMB = mat('bfish_cat_comb', '#5e574c', 0.0, 0.95)
EVC = mat('bfish_ev_cable', '#e8671b', 0.0, 0.5)
EVB = mat('bfish_ev_plug', '#1a1b1d', 0.0, 0.5)
EVG = mat('bfish_ev_grip', '#3a3d41', 0.0, 0.7)
CASE = mat('bfish_cell_case', '#9a9fa3', 0.75, 0.42)
CASED = mat('bfish_cell_end', '#2b2d30', 0.2, 0.55)
HVO = mat('bfish_cell_orange', '#f06a12', 0.0, 0.45)
CELL_L = tex_mat('bfish_cell_label', TEX + 'cell_label.color.png', 0.0, 0.6)
LEDR = glow_mat('bfish_cell_led', '#ff2a14', 420)
BURNT = mat('bfish_cell_burnt', '#1a1512', 0.1, 0.95)
SCRAP = tex_mat('bfish_scrap', TEX + 'scrap.color.png', 0.0, 0.9)
SIGNF = tex_mat('bfish_field_sign', TEX + 'field_sign.color.png', 0.1, 0.6)
POST = mat('bfish_field_post', '#7f8386', 0.8, 0.55)
FEATHER = mat('bfish_crow_feather', '#131418', 0.15, 0.42)
WINGM = mat('bfish_crow_wing', '#1a1b20', 0.1, 0.55)
BEAK = mat('bfish_crow_beak', '#26272a', 0.1, 0.4)


def _solid(m, field, lo, hi, step, material):
    verts, quads = surface(field, lo, hi, step)
    base = len(m.verts)
    for p in verts:
        m.v(tuple(p))
    for q in quads:
        m.smooth.add(len(m.faces))
        m.faces.append(([base + i for i in q], material))


def triangle():
    m = Mesh('triangle')
    s, w, t, z0 = 0.44, 0.052, 0.007, 0.055
    h = s * math.sqrt(3) / 2

    def tri(k, y):                                              # (the outline k m inside the outer one)
        a = s / 2 - k * math.sqrt(3)
        return [(-a, y, z0 + k), (a, y, z0 + k), (0, y, z0 + h - 2 * k)]
    for k0, k1, mt in ((0.0, w * 0.55, RED), (w * 0.55, w, ORANGE)):
        for y in (t, -t):
            o, i = tri(k0, y), tri(k1, y)
            for a in range(3):
                b = (a + 1) % 3
                idx = [m.v(o[a]), m.v(o[b]), m.v(i[b]), m.v(i[a])]
                m.face(idx, mt, away_from=(0, 0, z0 + h / 3) if y == 0 else (m.verts[idx[0]][0], 0, m.verts[idx[0]][2]))
        for k, inner in ((k0, False), (k1, True)):
            o, i = tri(k, t), tri(k, -t)
            for a in range(3):
                b = (a + 1) % 3
                m.both([m.v(o[a]), m.v(o[b]), m.v(i[b]), m.v(i[a])], mt)
    # its wire feet, folded out fore and aft
    for x in (-0.15, 0.15):
        pipe(m, [(x, -0.13, 0.005), (x * 0.96, 0, z0 + 0.012), (x, 0.13, 0.005)], 0.004, ZINC, 6)
    pipe(m, [(-0.15, -0.13, 0.005), (0.15, -0.13, 0.005)], 0.004, ZINC, 6)
    pipe(m, [(-0.15, 0.13, 0.005), (0.15, 0.13, 0.005)], 0.004, ZINC, 6)
    return m


def hubcap():
    """A plastic wheel cover: seven spokes, silver paint, two cable ties that didn't hold."""
    m = Mesh('hubcap')
    n, sp = 84, 7

    def z(r, a):                                                # (a dish, its spokes raised)
        k = 0.5 + 0.5 * math.cos(a * sp)
        body = 0.030 - 0.016 * ((r - 0.03) / 0.15) ** 2
        return body + (0.012 * min(1, max(0, (k - 0.45) * 5)) if 0.055 < r < 0.160 else 0.012 if r <= 0.055 else 0.010)
    rs = [0.0, 0.030, 0.052, 0.058, 0.090, 0.125, 0.155, 0.163, 0.176, 0.186, 0.189]
    rings = []
    for r in rs:
        rings.append([m.v((r * math.cos(2 * math.pi * k / n), r * math.sin(2 * math.pi * k / n),
                           z(r, 2 * math.pi * k / n) if r < 0.187 else 0.004)) for k in range(n)])
    for i in range(1, len(rs) - 1):
        for k in range(n):
            a = 2 * math.pi * (k + 0.5) / n
            hole = 0.057 < rs[i] < 0.150 and 0.5 + 0.5 * math.cos(a * sp) < 0.42
            m.face([rings[i][k], rings[i][(k + 1) % n], rings[i + 1][(k + 1) % n], rings[i + 1][k]], CAPDARK if hole else COVER,
                   away_from=(0, 0, -1), smooth=not hole)
    for k in range(n):
        m.face([rings[0][0], rings[1][k], rings[1][(k + 1) % n]], COVER, away_from=(0, 0, -1), smooth=True)
    back = [m.v((0.187 * math.cos(2 * math.pi * k / 40), 0.187 * math.sin(2 * math.pi * k / 40), 0.003)) for k in range(40)]
    m.face(back, CAPDARK, away_from=(0, 0, 1))
    tube(m, (0, 0, 0.040), (0, 0, 0.045), 0.026, 0.024, 24, KNOB, axis='z')
    for a in (0.9, 3.6):
        c, s = math.cos(a), math.sin(a)
        pts = [((0.170 + 0.020 * math.cos(t)) * c, (0.170 + 0.020 * math.cos(t)) * s, 0.016 + 0.017 * math.sin(t))
               for t in (2 * math.pi * i / 12 for i in range(12))]
        pipe(m, pts, 0.0018, TIEW, 5, closed=True)
        pipe(m, [(0.190 * c, 0.190 * s, 0.020), (0.215 * c - 0.02 * s, 0.215 * s + 0.02 * c, 0.034),
                 (0.235 * c - 0.05 * s, 0.235 * s + 0.05 * c, 0.020)], 0.0014, TIEW, 5)
    return m


def radio():
    """A car's head unit pulled out with its wires."""
    m = Mesh('radio')
    box(m, (-0.089, -0.078, 0.004), (0.089, 0.070, 0.052), TIN)
    box(m, (-0.093, 0.070, 0.000), (0.093, 0.081, 0.056), FACE)
    box(m, (-0.036, 0.081, 0.027), (0.082, 0.0818, 0.050), LCD)
    for i in range(6):
        x = -0.034 + 0.0205 * i
        box(m, (x, 0.081, 0.007), (x + 0.017, 0.0835, 0.019), KNOB)
    tube(m, (-0.064, 0.081, 0.030), (-0.064, 0.099, 0.030), 0.0185, 0.0170, 28, KNOB)
    box(m, (-0.0655, 0.099, 0.038), (-0.0625, 0.0995, 0.046), TIEW)
    box(m, (-0.086, 0.081, 0.006), (-0.070, 0.0815, 0.011), PORT)
    box(m, (-0.030, 0.081, 0.0525), (0.078, 0.0815, 0.0545), PORT)
    for i in range(6):
        box(m, (-0.080 + 0.028 * i, -0.079, 0.012), (-0.066 + 0.028 * i, -0.078, 0.046), CAPDARK)
    for i, w in enumerate(WIRES):
        x = -0.03 + 0.012 * i
        pipe(m, [(x, -0.078, 0.03), (x * 1.2, -0.105, 0.028 + 0.004 * i), (0.012 + 0.004 * i, -0.135, 0.016), (0.014 + 0.005 * i, -0.156, 0.011)], 0.0019, w, 6)
    box(m, (0.006, -0.182, 0.001), (0.040, -0.154, 0.018), CAPDARK)
    return m


def copper():
    """A cable's copper, pulled out of its jacket and coiled."""
    m = Mesh('copper')
    for k, (r, z, a) in enumerate(((0.140, 0.009, 0.0), (0.128, 0.011, 0.6), (0.150, 0.012, 1.4), (0.139, 0.025, 2.0), (0.126, 0.027, 2.9),
                                   (0.148, 0.028, 0.4), (0.135, 0.041, 1.1), (0.146, 0.043, 2.2), (0.140, 0.055, 0.8))):
        n = 34
        pts = [((r + 0.004 * math.sin(3 * t + a)) * math.cos(t), (r + 0.004 * math.sin(3 * t + a)) * math.sin(t), z + 0.004 * math.sin(2 * t + a))
               for t in (2 * math.pi * i / n for i in range(n))]
        pipe(m, pts, 0.0078, VERDIGRIS if k in (2, 7) else COPPER, 8, closed=True)
    pipe(m, [(0.140, 0.0, 0.062), (0.165, 0.05, 0.055), (0.20, 0.09, 0.030), (0.215, 0.096, 0.020)], 0.0078, COPPER, 8)
    pipe(m, [(0.205, 0.092, 0.025), (0.235, 0.10, 0.011), (0.262, 0.098, 0.010)], 0.0105, TIE, 8)
    for a in (0.3, 2.4, 4.4):
        c, s = math.cos(a), math.sin(a)
        pts = [((0.138 + 0.024 * math.cos(t)) * c, (0.138 + 0.024 * math.cos(t)) * s, 0.032 + 0.034 * math.sin(t))
               for t in (2 * math.pi * i / 12 for i in range(12))]
        pipe(m, pts, 0.0024, TIEW, 6, closed=True)
    return m


def _slab(m, hx, hy, r, z0, z1, mt, e=0.004, k=5):
    """A flat box with round corners and a small bevel."""
    rings = [[(x, y, z0) for x, y, _ in rrect(hx - e, hy - e, r, k, 0)], [(x, y, z0 + e) for x, y, _ in rrect(hx, hy, r, k, 0)],
             [(x, y, z1 - e) for x, y, _ in rrect(hx, hy, r, k, 0)], [(x, y, z1) for x, y, _ in rrect(hx - e, hy - e, r, k, 0)]]
    ids = loft(m, rings, mt, lambda b, p: (p[0], p[1], (p[2] - (z0 + z1) / 2) * 3))
    cap(m, ids[0], mt, -1)
    cap(m, ids[-1], mt, 1)


def powerbank():
    m = Mesh('powerbank')
    _slab(m, 0.038, 0.076, 0.012, 0.0, 0.0225, PB_CASE)
    _slab(m, 0.0385, 0.0765, 0.0125, 0.0095, 0.013, PB_SIDE, 0.0005)
    for i in range(4):
        x = -0.012 + 0.008 * i
        box(m, (x - 0.0018, 0.050, 0.0224), (x + 0.0018, 0.054, 0.0229), PB_LED if i == 0 else PB_OFF)
    for x, w in ((-0.017, 0.0065), (0.004, 0.0065), (0.020, 0.0045)):
        box(m, (x - w, 0.0755, 0.008), (x + w, 0.0766, 0.0145), PORT)
    pipe(m, [(0.004, 0.076, 0.011), (0.006, 0.105, 0.010), (0.030, 0.125, 0.006), (0.055, 0.105, 0.004), (0.052, 0.040, 0.004), (0.050, 0.010, 0.004)],
         0.0019, TIEW, 6)
    box(m, (0.0465, -0.012, 0.001), (0.0535, 0.012, 0.0065), TIEW)
    return m


def mug():
    m = Mesh('mug')
    lathe(m, (0, 0, 0), [(0.0, 0.0), (0.0005, 0.030), (0.004, 0.0325), (0.030, 0.0335), (0.032, 0.0345), (0.150, 0.0405), (0.152, 0.0395), (0.158, 0.0395)],
          MUGC, sides=32, axis='z')
    lathe(m, (0, 0, 0), [(0.002, 0.0329), (0.026, 0.0341), (0.027, 0.0335)], STEEL, sides=32, axis='z')
    lathe(m, (0, 0, 0), [(0.150, 0.0410), (0.158, 0.0412), (0.170, 0.0405), (0.174, 0.0360), (0.170, 0.0330), (0.1701, 0.0)], RUBBER, sides=32, axis='z')
    box(m, (-0.008, 0.010, 0.170), (0.008, 0.030, 0.179), RUBBER)
    pipe(m, [(0, -0.036, 0.135), (0, -0.062, 0.132), (0, -0.072, 0.105), (0, -0.064, 0.072), (0, -0.036, 0.062)], 0.0062, RUBBER, 10)
    return m


def vest():
    """A hi-vis vest, folded in a hurry."""
    m = Mesh('vest')
    from camp_shapes import sheet

    def layer(z, w, d, seed, over):
        def f(u, v):
            x, y = (u - 0.5) * w, (v - 0.5) * d
            wave = 0.006 * math.sin(u * 7 + seed) * math.cos(v * 5 + seed * 2) + 0.004 * math.sin(u * 13 + v * 9 + seed)
            edge = min(u, 1 - u, v, 1 - v)
            return (x + 0.006 * math.sin(v * 8 + seed), y + 0.005 * math.sin(u * 6 + seed), max(0.002, z + wave - over * max(0, 0.10 - edge) * 1.6))
        return f
    for z, w, d, s, o in ((0.010, 0.34, 0.27, 0.0, 0.12), (0.021, 0.325, 0.255, 1.7, 0.14), (0.032, 0.315, 0.25, 3.1, 0.18), (0.043, 0.30, 0.235, 4.4, 0.26)):
        sheet(m, layer(z, w, d, s, o), 22, 18, VIS, 0.3, 0.006)
    top = layer(0.0475, 0.30, 0.235, 4.4, 0.26)
    for u0, u1 in ((0.20, 0.36), (0.62, 0.78)):
        sheet(m, lambda u, v, u0=u0, u1=u1: top(u0 + (u1 - u0) * u, 0.03 + 0.94 * v), 5, 18, STRIP, 0.3, 0.002)
    sheet(m, lambda u, v: top(0.03 + 0.94 * u, 0.30 + 0.17 * v), 22, 4, STRIP, 0.3, 0.002)
    return m


def carcover():
    """A car's dust cover, pulled off and let fall: a slumped heap of thin cloth, folds running down it, its elastic hem coming out on one side."""
    m = Mesh('carcover')
    from camp_shapes import sheet

    def heap(u, v):
        a, r = u * 2 * math.pi, v
        out = 0.40 * r * (1 + 0.16 * math.sin(2 * a + 0.6) + 0.09 * math.sin(5 * a + 1.9) + 0.045 * math.sin(11 * a))
        fold = 0.5 + 0.5 * math.sin(9 * a + 5 * r + 1.4 * math.sin(3 * a))
        lump = 0.5 + 0.5 * math.sin(2.2 * a + 7 * r)
        z = 0.20 * (1 - r ** 1.7) * (0.80 + 0.20 * lump) + 0.050 * fold * r * (1 - r) * 3.2 + 0.020 * math.sin(4 * a + 9 * r) * (1 - r)
        return (out * math.cos(a) * 1.18, out * math.sin(a) * 0.92, max(0.004, z + 0.004))
    sheet(m, heap, 72, 16, SHEET, 0.3, 0.004)
    # the hem: a rope of gathered cloth that slid out of the heap
    pts = [(0.30 + 0.17 * math.sin(t * 2.6), -0.34 + 0.62 * t, 0.022 + 0.010 * math.sin(t * 17)) for t in [i / 26 for i in range(27)]]
    pipe(m, pts, 0.0165, HEM, 7)
    return m


def childseat():
    m = Mesh('childseat')

    def shell(p):
        q = _flat(p, (0.12, 0.60), 1.30)
        d = _capsule(q, (0, -0.06, 0.115), (0, 0.17, 0.105), 0.135, 0.120)                       # the base
        b = p.copy()
        b[..., 0] = b[..., 0] / 1.35
        d = _smin(d, _capsule(b, (0, -0.125, 0.16), (0, -0.215, 0.56), 0.125, 0.112), 0.05)       # the back
        for s in (1, -1):
            d = _smin(d, _capsule(p, (s * 0.175, -0.12, 0.27), (s * 0.165, 0.125, 0.200), 0.036, 0.034), 0.06)    # its arms
            d = _smin(d, _capsule(_flat(p, (0.52, 1.9), 0.75), (s * 0.205, -0.20, 0.52), (s * 0.225, -0.125, 0.52), 0.050, 0.040), 0.05)    # beside the head
        hollow = _capsule(_flat(p, (0.27, 1.0), 1.15), (0, 0.06, 0.30), (0, -0.075, 0.60), 0.115, 0.105)
        return np.maximum(d, -hollow)
    _solid(m, shell, (-0.27, -0.40, 0.0), (0.27, 0.34, 0.74), 0.0170, SEATP)

    def pad(p):
        d = _capsule(_flat(p, (0.185, 0.32), 1.25), (0, -0.03, 0.185), (0, 0.155, 0.185), 0.108, 0.100)
        b = p.copy()
        b[..., 0] = b[..., 0] / 1.25
        return _smin(d, _capsule(b, (0, -0.105, 0.24), (0, -0.182, 0.56), 0.088, 0.082), 0.03)
    _solid(m, pad, (-0.20, -0.32, 0.10), (0.20, 0.30, 0.68), 0.0150, SEATC)
    _solid(m, lambda p: _capsule(_flat(p, (0.565, 1.0), 1.5), (0, -0.105, 0.545), (0, -0.118, 0.590), 0.050, 0.050),
           (-0.14, -0.22, 0.46), (0.14, -0.02, 0.68), 0.010, SEATR)
    for s in (1, -1):                                           # the harness, and its buckle
        pipe(m, [(s * 0.055, -0.095, 0.47), (s * 0.052, -0.005, 0.36), (s * 0.035, 0.030, 0.27), (s * 0.006, 0.070, 0.230)], 0.0095, STRAP, 6)
        pipe(m, [(s * 0.115, 0.015, 0.205), (s * 0.060, 0.050, 0.222), (s * 0.006, 0.072, 0.228)], 0.0085, STRAP, 6)
    box(m, (-0.018, 0.058, 0.215), (0.018, 0.088, 0.245), SEATR)
    return m


def roadsign():
    """A stop sign, off its post."""
    m = Mesh('roadsign')
    r = 0.30 / math.cos(math.pi / 8)

    def octo(k, z):
        return [(k * r * math.cos(math.pi / 8 + math.pi / 4 * i), k * r * math.sin(math.pi / 8 + math.pi / 4 * i), z) for i in range(8)]
    o, t0, t1 = octo(1, 0.012), octo(1, 0.0165), octo(0.94, 0.0166)
    m.face([m.v(p) for p in o], SIGNB, away_from=(0, 0, 1))
    m.face([m.v(p) for p in t1], SIGNR, away_from=(0, 0, -1))
    for i in range(8):
        j = (i + 1) % 8
        m.face([m.v(t0[i]), m.v(t0[j]), m.v(t1[j]), m.v(t1[i])], SIGNW, away_from=(0, 0, -1))
        m.face([m.v(o[i]), m.v(o[j]), m.v(t0[j]), m.v(t0[i])], SIGNB, away_from=(0, 0, 0.014))
    # its word: strokes (x0, y0, x1, y1) on a letter 0.6 wide, 1 high
    w = 0.17
    strokes = {'S': ((0, 0.83, 0.6, 1), (0, 0.5, w, 0.83), (0, 0.42, 0.6, 0.59), (0.6 - w, 0.17, 0.6, 0.5), (0, 0, 0.6, 0.17)),
               'T': ((0, 0.83, 0.6, 1), (0.3 - w / 2, 0, 0.3 + w / 2, 0.83)),
               'O': ((0, 0, w, 1), (0.6 - w, 0, 0.6, 1), (w, 0, 0.6 - w, 0.17), (w, 0.83, 0.6 - w, 1)),
               'P': ((0, 0, w, 1), (w, 0.83, 0.6, 1), (w, 0.42, 0.6, 0.59), (0.6 - w, 0.5, 0.6, 0.92))}
    h, step = 0.195, 0.128
    for i, c in enumerate('STOP'):
        x0 = -2 * step + 0.0055 + i * step
        for a, b, cc, d in strokes[c]:
            box(m, (x0 + a * h, -h / 2 + b * h, 0.0165), (x0 + cc * h, -h / 2 + d * h, 0.0172), SIGNW)
    # the bracket behind it, its bolts still in it
    box(m, (-0.022, -0.21, 0.0), (0.022, 0.21, 0.012), SIGNB)
    for y in (-0.15, 0.15):
        tube(m, (0, y, 0.0165), (0, y, 0.021), 0.010, 0.010, 6, ZINC, axis='z')
    return m


def catalyst():
    """A catalytic converter: somebody sawed it off, then didn't take it."""
    m = Mesh('catalyst')
    prof = [(-0.215, 0.027), (-0.150, 0.027), (-0.135, 0.030), (-0.105, 0.052), (-0.095, 0.058), (0.095, 0.058), (0.105, 0.052), (0.135, 0.030),
            (0.150, 0.027), (0.190, 0.027)]
    lathe(m, (0, 0, 0.0), prof, STAIN, sides=28, axis='y')
    m.transform(lambda p: (p[0] * 1.42, p[1], p[2] * 0.92 + 0.054))

    def ring(r, y, slant=0.0, n=24):
        return [(1.42 * r * math.cos(t), y + slant * math.cos(t), 0.054 + 0.92 * r * math.sin(t)) for t in (2 * math.pi * i / n for i in range(n))]
    for y in (-0.090, 0.090, -0.030, 0.030):
        pipe(m, ring(0.0592, y, 0.0, 28), 0.0024, BLUED, 6, closed=True)
    for y0, s in ((-0.215, -1), (0.190, 1)):                    # the saw's bright cuts, not quite square
        e, i_ = [m.v(p) for p in ring(0.0272, y0 + s * 0.007, 0.006)], [m.v(p) for p in ring(0.0240, y0 + s * 0.007, 0.006)]
        b = [m.v(p) for p in ring(0.0270, y0)]
        for k in range(24):
            j = (k + 1) % 24
            m.both([e[k], e[j], i_[j], i_[k]], CUTM)
            m.both([b[k], b[j], e[j], e[k]], STAIN)
        m.both([m.v(p) for p in ring(0.0240, y0 - s * 0.004)], COMB)
    box(m, (-0.045, -0.040, 0.1060), (0.045, 0.040, 0.1085), BLUED)
    tube(m, (0.0, 0.150, 0.075), (0.0, 0.150, 0.098), 0.011, 0.011, 6, ZINC, axis='z')
    return m


def evcable():
    """An electric car's charging cable, coiled, both its plugs."""
    m = Mesh('evcable')
    pts = []
    for i in range(150):
        t = 2 * math.pi * i / 38
        r = 0.150 + 0.010 * math.sin(2.3 * t) - 0.006 * (i % 38) / 38
        pts.append((r * math.cos(t), r * math.sin(t), 0.012 + 0.0185 * (i / 38) + 0.004 * math.sin(3 * t)))
    pipe(m, pts, 0.0090, EVC, 9)
    x, y, z = pts[-1]
    pipe(m, [pts[-1], (x + 0.02, y - 0.035, z + 0.004), (0.02, -0.075, z - 0.004), (0.02, -0.040, z + 0.004)], 0.0090, EVC, 9)

    def plug(at, a, zz):
        q = Mesh('plug')

        def grip(p):
            return _smin(_capsule(p, (0, -0.075, 0), (0, 0.010, 0.006), 0.0165, 0.0215), _capsule(p, (0, 0.015, 0.008), (0, 0.055, 0.010), 0.026, 0.0275), 0.012)
        _solid(q, grip, (-0.05, -0.11, -0.05), (0.05, 0.10, 0.06), 0.0065, EVB)
        tube(q, (0, 0.070, 0.010), (0, 0.094, 0.010), 0.0265, 0.0265, 24, EVG)
        for px, pz in ((0, 0), (-0.010, 0.004), (0.010, 0.004), (-0.007, -0.010), (0.007, -0.010), (-0.005, 0.013), (0.005, 0.013)):
            tube(q, (px, 0.0935, 0.010 + pz), (px, 0.0945, 0.010 + pz), 0.0034, 0.0034, 8, COMB)
        box(q, (-0.006, 0.005, 0.026), (0.006, 0.062, 0.042), EVG)
        q.transform(lambda p: add(shapes.rot_z(p, a), (at[0], at[1], zz)))
        m.merge(q)
    plug((0.02, 0.035), 0.25, pts[-1][2] - 0.01)
    x, y, z = pts[0]
    plug((x + 0.030, y - 0.075), math.pi + 0.2, 0.030)
    return m


# ---------------------------------------------------------------------------------------------------------------
# the crows: sitting (its feet at z = 0), and flying (a body, and two wings that turn at the shoulder: crows.lua beats them)

def _crow_body(p, tilt):
    a, b = (0, -0.10, 0.115 - 0.05 * tilt), (0, 0.055, 0.150 + 0.02 * tilt)
    d = _capsule(p, a, b, 0.040, 0.054)
    d = _smin(d, _capsule(p, (0, 0.060, 0.160 + 0.03 * tilt), (0, 0.105, 0.205 + 0.03 * tilt), 0.040, 0.032), 0.03)
    d = _smin(d, _capsule(p, (0, 0.108, 0.212 + 0.03 * tilt), (0, 0.128, 0.212 + 0.03 * tilt), 0.032, 0.026), 0.02)
    return _smin(d, _capsule(_flat(p, (0.10, 0.35), 1.5), (0, -0.12, 0.105 - 0.05 * tilt), (0, -0.255, 0.085 - 0.10 * tilt), 0.036, 0.030), 0.03)


def crow_sit():
    m = Mesh('crow_sit')

    def body(p):
        d = _crow_body(p, 1.0)
        for s in (1, -1):
            w = _capsule(_flat(p, (0.12, 1.5), 0.55), (s * 0.085, 0.045, 0.150), (s * 0.035, -0.200, 0.045), 0.048, 0.013)
            d = _smin(d, w, 0.012)
        return d
    _solid(m, body, (-0.12, -0.32, -0.02), (0.12, 0.20, 0.31), 0.0105, FEATHER)
    beak = lambda p: _capsule(_flat(p, (0.236, 1.25), 0.8), (0, 0.140, 0.238), (0, 0.205, 0.228), 0.0150, 0.0045)
    _solid(m, beak, (-0.03, 0.11, 0.20), (0.03, 0.23, 0.27), 0.005, BEAK)
    for s in (1, -1):
        sphere(m, (s * 0.024, 0.138, 0.250), 0.0050, shapes.EYE_BLACK, rings=5, segs=8)
        pipe(m, [(s * 0.022, -0.005, 0.085), (s * 0.026, 0.004, 0.045), (s * 0.026, 0.000, 0.004)], 0.0042, BEAK, 6)
        for a in (-0.45, 0, 0.45, math.pi):
            pipe(m, [(s * 0.026, 0.0, 0.004), (s * 0.026 + 0.034 * math.sin(a), 0.034 * math.cos(a), 0.002)], 0.0028, BEAK, 5)
    return m


def crow_fly():
    m = Mesh('crow_fly')
    _solid(m, lambda p: _crow_body(p + np.array((0, 0, 0.14)), 0.0), (-0.10, -0.32, -0.14), (0.10, 0.20, 0.13), 0.0105, FEATHER)
    beak = lambda p: _capsule(_flat(p, (0.068, 1.2), 0.8), (0, 0.140, 0.068), (0, 0.205, 0.062), 0.0145, 0.0045)
    _solid(m, beak, (-0.03, 0.11, 0.03), (0.03, 0.23, 0.10), 0.005, BEAK)
    return m


def _wing(s):
    """One wing, spread: its shoulder at the origin, out along x; the fingers at its end."""
    m = Mesh('crow_wing')
    lead = [(0.0, 0.055, 0.0), (0.14, 0.085, 0.016), (0.27, 0.070, 0.010), (0.38, 0.020, 0.0)]
    trail = [(0.0, -0.085, 0.0), (0.14, -0.100, 0.006), (0.25, -0.100, 0.0), (0.33, -0.085, -0.004)]
    for z in (0.0, -0.006):
        for i in range(3):
            q = [m.v((s * p[0], p[1], p[2] + z)) for p in (lead[i], lead[i + 1], trail[i + 1], trail[i])]
            up = 1 if z == 0 else -1
            f = q if shapes.normal([m.verts[j] for j in q])[2] * up > 0 else q[::-1]
            m.smooth.add(len(m.faces))
            m.faces.append((f, WINGM))
    for k in range(5):                                          # the fingers
        u = k / 4
        x0, y0 = 0.38 - 0.055 * u, 0.018 - 0.100 * u
        a = 0.10 - 1.05 * u
        c, sn = math.cos(a), math.sin(a)
        ln = 0.145 - 0.030 * u
        pts = [(x0, y0 + 0.012, 0.0), (x0 + ln * c, y0 + ln * sn + 0.004, 0.010), (x0 + ln * c * 0.98, y0 + ln * sn - 0.006, 0.010), (x0, y0 - 0.014, 0.0)]
        m.both([m.v((s * p[0], p[1], p[2])) for p in pts], WINGM)
    return m


def crow_wing_l():
    return _wing(1)


def crow_wing_r():
    return _wing(-1)


def cell():
    """A battery module out of an electric bus: a ribbed aluminium case, orange plugs, a label nobody read, one corner burst, a red light that blinks at nothing."""
    m = Mesh('cell')
    x1, y1, z1 = 0.265, 0.150, 0.150
    box(m, (-x1, -y1, 0.010), (x1, y1, z1 - 0.012), CASE)
    for i in range(17):                                         # its ribs, round both long sides
        x = -x1 + 0.028 + i * 0.0296
        for s in (1, -1):
            box(m, (x - 0.0055, min(s * y1, s * (y1 + 0.009)), 0.016), (x + 0.0055, max(s * y1, s * (y1 + 0.009)), z1 - 0.020), CASE)
    box(m, (-x1 - 0.004, -y1 - 0.004, z1 - 0.014), (x1 + 0.004, y1 + 0.004, z1), CASED)
    box(m, (-x1 - 0.004, -y1 - 0.004, 0.0), (x1 + 0.004, y1 + 0.004, 0.012), CASED)
    q = [m.v(p, uv) for p, uv in (((-0.150, -0.110, z1 + 0.0008), (0, 0)), ((0.150, -0.110, z1 + 0.0008), (1, 0)), ((0.150, 0.040, z1 + 0.0008), (1, 1)), ((-0.150, 0.040, z1 + 0.0008), (0, 1)))]
    m.faces.append((q, CELL_L))
    for s, y in ((-1, 0.095), (1, 0.095)):                      # the high-voltage plugs, one with its lead cut
        tube(m, (s * 0.205, y, z1), (s * 0.205, y, z1 + 0.030), 0.026, 0.024, 20, HVO, axis='z')
        tube(m, (s * 0.205, y, z1 + 0.030), (s * 0.205, y, z1 + 0.034), 0.017, 0.017, 16, CASED, axis='z')
    pipe(m, [(0.205, 0.095, z1 + 0.030), (0.205, 0.100, z1 + 0.062), (0.215, 0.150, z1 + 0.060), (0.225, 0.190, z1 + 0.010), (0.232, 0.205, 0.050)], 0.0085, HVO, 8)
    tube(m, (0.232, 0.205, 0.050), (0.232, 0.205, 0.044), 0.006, 0.006, 8, COPPER, axis='z')
    for s in (1, -1):                                           # two straps to carry it by
        pipe(m, [(s * (x1 + 0.002), -0.060, 0.105), (s * (x1 + 0.032), -0.050, 0.112), (s * (x1 + 0.038), 0.0, 0.114), (s * (x1 + 0.032), 0.050, 0.112), (s * (x1 + 0.002), 0.060, 0.105)], 0.0075, STRAP, 8)
    # the corner that burst
    for i in range(9):
        a = i * 0.7
        sphere(m, (-x1 + 0.030 + 0.030 * math.cos(a) * (i % 3) / 2, -y1 + 0.022 + 0.022 * math.sin(a), z1 - 0.004 + 0.004 * (i % 2)), 0.016 + 0.004 * (i % 3), BURNT, rings=4, segs=8,
               squash=(1.2, 1, 0.45))
    sphere(m, (0.205, -0.105, z1 + 0.002), 0.0065, LEDR, rings=5, segs=10)
    box(m, (0.190, -0.120, z1), (0.220, -0.090, z1 + 0.0015), CASED)
    return m


def scrap():
    """A sheet of paper, folded once and flattened again: under a wiper (its top to +y, lying in the xy plane)."""
    m = Mesh('scrap')
    w, h = 0.074, 0.105
    rows = [(-1.0, 0.004), (-0.5, 0.001), (0.0, 0.006), (0.5, 0.0015), (1.0, 0.007)]
    ids = [[m.v((s * w, k * h, z + (0.002 if s > 0 else 0)), ((s + 1) / 2, (k + 1) / 2)) for s in (-1, 1)] for k, z in rows]
    for a, b in zip(ids, ids[1:]):
        m.both([a[0], a[1], b[1], b[0]], SCRAP)
    return m


def field_sign():
    """A warning on a post, bolted through; the post's foot at z = 0, its face to +y."""
    m = Mesh('field_sign')
    tube(m, (0, 0, -0.35), (0, 0, 1.92), 0.024, 0.024, 12, POST, axis='z')
    s, z0, y = 0.27, 1.38, 0.030
    q = [m.v(p, uv) for p, uv in (((s, y, z0), (0, 0)), ((-s, y, z0), (1, 0)), ((-s, y, z0 + 2 * s), (1, 1)), ((s, y, z0 + 2 * s), (0, 1)))]
    m.faces.append((q if shapes.normal([m.verts[i] for i in q])[1] > 0 else q[::-1], SIGNF))
    b = [m.v(p) for p in ((s, y - 0.003, z0), (-s, y - 0.003, z0), (-s, y - 0.003, z0 + 2 * s), (s, y - 0.003, z0 + 2 * s))]
    m.faces.append((b if shapes.normal([m.verts[i] for i in b])[1] < 0 else b[::-1], SIGNB))
    for z in (z0 + 0.030, z0 + 2 * s - 0.030):
        tube(m, (0, y, z), (0, y + 0.007, z), 0.010, 0.010, 6, ZINC)
        box(m, (-0.032, -0.030, z - 0.012), (0.032, -0.024, z + 0.012), POST)
    return m


ITEMS = {
    'cell': {'mesh': cell, 'mass': 14.0, 'title': 'Battery module'},
    'triangle': {'mesh': triangle, 'mass': 0.9, 'title': 'Warning triangle', 'cage_args': (0.0, 0.03)},
    'hubcap': {'mesh': hubcap, 'mass': 0.5, 'title': 'Wheel cover', 'cage_args': (0.0, 0.03)},
    'radio': {'mesh': radio, 'mass': 1.3, 'title': 'Car radio', 'cage_args': (0.0, 0.03)},
    'copper': {'mesh': copper, 'mass': 5.5, 'title': 'Copper cable', 'cage_args': (0.0, 0.03)},
    'powerbank': {'mesh': powerbank, 'mass': 0.4, 'title': 'Power bank', 'cage_args': (0.0, 0.025)},
    'mug': {'mesh': mug, 'mass': 0.35, 'title': 'Travel mug', 'cage_args': (0.0, 0.03)},
    'vest': {'mesh': vest, 'mass': 0.3, 'title': 'Hi-vis vest', 'cage_args': (0.0, 0.03)},
    'carcover': {'mesh': carcover, 'mass': 3.1, 'title': 'Car cover', 'cage_args': (0.0, 0.03)},
    'childseat': {'mesh': childseat, 'mass': 5.2, 'title': 'Child seat'},
    'roadsign': {'mesh': roadsign, 'mass': 3.4, 'title': 'Stop sign', 'cage_args': (0.0, 0.03)},
    'catalyst': {'mesh': catalyst, 'mass': 4.6, 'title': 'Catalytic converter', 'cage_args': (0.0, 0.03)},
    'evcable': {'mesh': evcable, 'mass': 3.8, 'title': 'Charging cable', 'cage_args': (0.0, 0.03)},
}
EXTRA = {'field_sign': field_sign, 'scrap': scrap, 'crow_sit': crow_sit, 'crow_fly': crow_fly, 'crow_wing_l': crow_wing_l, 'crow_wing_r': crow_wing_r}
