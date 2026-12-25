"""What keeps a car going (mod/.../beamngFishing/trip/gear_fluids.lua): a ten-litre jerry can and the bands that say what is in it (EXTRA: trip/fluids.lua puts
the right one round it), a car battery, a tin with an engine's gaskets, rings and bearings, a jar of mustard. Metres, Z up, standing on z = 0, facing +y (the
can's spout). Its textures, all painted here:
    .venv/Scripts/python.exe tools/assets/trip_fluids.py        (needs: pip install pillow numpy)"""
import math
import pathlib
import re

import shapes
import svgpath
from shapes import Mesh, box, cap, lathe, loft, mat, pipe, rrect, tex_mat, tube

TEX = '/art/shapes/beamngFishing/trip/'
OUT = pathlib.Path(__file__).resolve().parents[2] / 'mod/beamng_fishing' / TEX.strip('/')


def _tex(name, file, metallic, rough, bump=False):
    if bump:
        shapes.NORMALS[name] = f'{TEX}{file}.normal.png'
    return tex_mat(name, f'{TEX}{file}.color.png', metallic, rough)


PAINT = _tex('bfish_can_paint', 'can', 0.25, 0.55, True)
BANDS = _tex('bfish_can_band', 'can_bands', 0.0, 0.6)
STEEL = mat('bfish_can_steel', '#8d9092', 0.9, 0.35)
SEAM = mat('bfish_can_seam', '#3c4230', 0.3, 0.5)
RUBBER = mat('bfish_can_rubber', '#141414', 0.0, 0.8)
CASE = _tex('bfish_battery_case', 'battery', 0.0, 0.5)
CASEDARK = mat('bfish_battery_dark', '#17181a', 0.0, 0.5)
LID = mat('bfish_battery_lid', '#26282b', 0.0, 0.42)
POST = mat('bfish_battery_post', '#a3a5a4', 0.85, 0.4)
PLUS = mat('bfish_battery_plus', '#b3201a', 0.0, 0.45)
KIT = _tex('bfish_enginekit', 'enginekit', 0.35, 0.45)
KITSIDE = mat('bfish_enginekit_side', '#a8752a', 0.4, 0.45)
KITTAPE = mat('bfish_enginekit_edge', '#8d9092', 0.9, 0.35)
JAR = mat('bfish_mustard_jar', '#b98516', 0.0, 0.12)
JARLID = mat('bfish_mustard_lid', '#8e1b14', 0.35, 0.35)
JARLABEL = _tex('bfish_mustard_label', 'mustard', 0.0, 0.75)
WEBBING = _tex('bfish_webbing', 'webbing', 0.0, 0.9, True)
HOOK = mat('bfish_hook', '#6f7072', 0.85, 0.45)
PUMPRED = mat('bfish_pump_red', '#a8231c', 0.35, 0.42)
PUMPROD = mat('bfish_pump_rod', '#c3c7ca', 0.95, 0.2)
DIAL = mat('bfish_pump_dial', '#efece2', 0.0, 0.5)
NEEDLE = mat('bfish_pump_needle', '#d8481c', 0.0, 0.5)

# the can: half its thickness (x), half its width (y), its body's height, the corners' radius
CX, CY, CH, CR = 0.066, 0.135, 0.315, 0.026
BAND_Z = (0.105, 0.185)             # m: where the band sits
BAND = ('fuel', 'oil', 'coolant', 'water')
MOUTH = (0.0, 0.105, 0.388)         # its spout's end


def _wrap(m, rings, material, u0, v0):
    """Bands round an outline (rings: [(points, v)]), a texture laid round it: u0 textures a metre along, v as given."""
    n = len(rings[0][0])
    ids = []
    for ring, v in rings:
        row, s = [], 0.0
        for k in range(n + 1):
            p, q = ring[k % n], ring[(k - 1) % n]
            if k:
                s += math.dist(p, q)
            row.append(m.v(p, (s * u0 if callable(v0) is False else v0(s), v)))
        ids.append(row)
    for a, b in zip(ids, ids[1:]):
        for k in range(n):
            mid = (0, m.verts[a[k]][1] * 0.6, (m.verts[a[k]][2] + m.verts[b[k]][2]) / 2)
            m.face([a[k], a[k + 1], b[k + 1], b[k]], material, away_from=mid)
    return ids


def jerrycan():
    m = Mesh('jerrycan')
    r = lambda ax, ay, rr, z: rrect(ax, ay, rr, 4, z)  # noqa: E731
    # the body: a foot, straight sides with a rib over and under the band, shoulders drawn in
    prof = [(CX - 0.010, CY - 0.010, 0.000), (CX - 0.002, CY - 0.002, 0.006), (CX, CY, 0.016), (CX, CY, 0.086), (CX + 0.004, CY + 0.004, 0.092), (CX + 0.004, CY + 0.004, 0.097),
            (CX - 0.001, CY - 0.001, 0.102), (CX - 0.001, CY - 0.001, 0.188), (CX + 0.004, CY + 0.004, 0.193), (CX + 0.004, CY + 0.004, 0.198), (CX, CY, 0.204),
            (CX, CY, CH - 0.040), (CX - 0.006, CY - 0.006, CH - 0.014), (CX - 0.022, CY - 0.018, CH)]
    rings = [(r(a, b, CR if a > 0.05 else CR - 0.008, z), z / 0.40) for a, b, z in prof]
    ids = _wrap(m, rings, PAINT, 1 / 0.40, 0)
    cap(m, [m.v(m.verts[i], (0.5 + m.verts[i][0] * 2.5, m.verts[i][1] * 2.5)) for i in ids[0][:-1]], PAINT, -1)
    cap(m, [m.v(m.verts[i], (0.5 + m.verts[i][0] * 2.5, m.verts[i][1] * 2.5)) for i in ids[-1][:-1]], PAINT, 1)
    # the weld round its middle, seen on the narrow sides and over the top
    for y in (-CY - 0.0012, CY + 0.0012):
        box(m, (-0.004, y - 0.0016, 0.012), (0.004, y + 0.0016, CH - 0.03), SEAM)
    box(m, (-0.004, -CY + 0.02, CH - 0.002), (0.004, 0.045, CH + 0.003), SEAM)
    # three bars to carry it by
    for x in (-0.034, 0.0, 0.034):
        pipe(m, [(x, -0.100, CH - 0.006), (x, -0.096, CH + 0.030), (x, -0.082, CH + 0.040), (x, 0.018, CH + 0.040), (x, 0.032, CH + 0.030), (x, 0.036, CH - 0.006)], 0.0068, PAINT, 8)
    # the spout: a neck leaning forward, its clamped cap
    n0, n1 = (0.0, 0.078, CH - 0.012), MOUTH
    pipe(m, [n0, (0.0, 0.090, CH + 0.030), n1], 0.021, PAINT, 16)
    d = [b - a for a, b in zip((0.0, 0.090, CH + 0.030), n1)]
    ln = math.sqrt(sum(c * c for c in d))
    d = [c / ln for c in d]
    at = lambda k: tuple(n1[i] + d[i] * k for i in range(3))  # noqa: E731
    pipe(m, [at(-0.010), at(-0.002)], 0.0245, RUBBER, 16)
    pipe(m, [at(-0.002), at(0.010)], 0.0255, STEEL, 18)
    lid = [at(0.010)[i] for i in range(3)]
    ring = [m.v((0.0255 * math.cos(2 * math.pi * k / 18), lid[1] - d[2] * 0.0255 * math.sin(2 * math.pi * k / 18), lid[2] + d[1] * 0.0255 * math.sin(2 * math.pi * k / 18))) for k in range(18)]
    m.face(ring, STEEL, away_from=at(0))
    pipe(m, [(-0.030, 0.082, CH + 0.012), (-0.030, at(0.004)[1], at(0.004)[2]), (-0.018, at(0.016)[1], at(0.016)[2]), (0.018, at(0.016)[1], at(0.016)[2]),
             (0.030, at(0.004)[1], at(0.004)[2]), (0.030, 0.082, CH + 0.012)], 0.0032, STEEL, 6)
    return m


def band(i):
    """What's in it: a painted band with its name on both broad sides."""
    m = Mesh(f'can_band_{BAND[i]}')
    k = 0.0008
    size = (BAND_Z[1] - BAND_Z[0])
    around = 4 * (CX + CY) - 8 * CR + 2 * math.pi * CR
    v0, v1 = 1 - (i + 1) / 4 + 0.004, 1 - i / 4 - 0.004
    _wrap(m, [(rrect(CX + k, CY + k, CR, 6, BAND_Z[0]), v0), (rrect(CX + k, CY + k, CR, 6, BAND_Z[0] + size / 2), (v0 + v1) / 2), (rrect(CX + k, CY + k, CR, 6, BAND_Z[1]), v1)],
          BANDS, 1 / around, 0)
    return m


def carbattery():
    """24 x 17 cm and 19 high: its case, a lid with a carrying strap, two posts, the red one in a cap."""
    m = Mesh('carbattery')
    ax, ay, h = 0.120, 0.086, 0.165
    _wrap(m, [(rrect(ax - 0.003, ay - 0.003, 0.010, 3, 0.0), 0.0), (rrect(ax, ay, 0.010, 3, 0.012), 0.08), (rrect(ax, ay, 0.010, 3, h), 1.0)], CASE, 1 / (2 * (ax + ay)), 0)
    cap(m, [m.v(p) for p in rrect(ax - 0.003, ay - 0.003, 0.010, 3, 0.0)], CASEDARK, -1)
    rings = [rrect(ax + 0.003, ay + 0.003, 0.011, 3, h), rrect(ax + 0.003, ay + 0.003, 0.011, 3, h + 0.014), rrect(ax - 0.004, ay - 0.004, 0.009, 3, h + 0.020)]
    ids = loft(m, rings, LID, lambda b, c: (c[0], c[1], 0.02))
    cap(m, ids[-1], LID, 1)
    cap(m, ids[0], LID, -1)
    for i in range(6):                                          # the cells' plugs
        tube(m, (-0.075 + 0.03 * i, 0.012, h + 0.019), (-0.075 + 0.03 * i, 0.012, h + 0.025), 0.0095, 0.0085, 12, CASEDARK, axis='z')
    for x, mt in ((-0.085, POST), (0.085, PLUS)):
        tube(m, (x, -0.052, h + 0.018), (x, -0.052, h + 0.026), 0.016, 0.015, 14, CASEDARK if mt == POST else PLUS, axis='z')
        tube(m, (x, -0.052, h + 0.026), (x, -0.052, h + 0.043), 0.0092, 0.0084, 14, POST, axis='z')
    pipe(m, [(-0.123, 0.03, h + 0.004), (-0.112, 0.03, h + 0.040), (-0.05, 0.03, h + 0.054), (0.05, 0.03, h + 0.054), (0.112, 0.03, h + 0.040), (0.123, 0.03, h + 0.004)], 0.0055, CASEDARK, 8)
    return m


def gasket():
    """A flat tin, 22 x 14 cm, its lid printed: what's in it is drawn on it."""
    m = Mesh('gasket')
    ax, ay, h = 0.110, 0.070, 0.045
    ids = loft(m, [rrect(ax, ay, 0.014, 4, 0.0), rrect(ax, ay, 0.014, 4, h - 0.016)], KITSIDE, lambda b, c: (c[0], c[1], 0))
    cap(m, ids[0], KITTAPE, -1)
    ids = loft(m, [rrect(ax + 0.002, ay + 0.002, 0.015, 4, h - 0.016), rrect(ax + 0.002, ay + 0.002, 0.015, 4, h - 0.003), rrect(ax - 0.001, ay - 0.001, 0.013, 4, h)], KITSIDE,
               lambda b, c: (c[0], c[1], 0.01))
    top = rrect(ax - 0.001, ay - 0.001, 0.013, 4, h)
    cap(m, [m.v(p, (0.5 - p[0] / (2 * ax), 0.5 - p[1] / (2 * ay))) for p in top], KIT, 1)
    return m


def mustard():
    """A jar, 11 cm, its lid and its paper label."""
    m, o = Mesh('mustard'), (0.0, 0.0, 0.0)
    lathe(m, o, [(0.0, 0.030), (0.004, 0.0345), (0.078, 0.0345), (0.088, 0.029), (0.092, 0.029)], JAR, 32, axis='z', cap0=True)
    lathe(m, o, [(0.016, 0.0350), (0.068, 0.0350)], JARLABEL, 32, axis='z')
    lathe(m, o, [(0.090, 0.0320), (0.092, 0.0330), (0.106, 0.0330), (0.109, 0.0310)], JARLID, 32, axis='z', cap1=True)
    return m


def _strap(m, pts, wide, thick, flat=True, u0=0.0):
    """A strap along pts, `wide` across and `thick`: flat, it lies like a ribbon; else it stands on its edge (a coil)."""
    rows, s = [], u0
    for i, p in enumerate(pts):
        a, b = pts[max(0, i - 1)], pts[min(len(pts) - 1, i + 1)]
        t = [b[k] - a[k] for k in range(3)]
        ln = math.sqrt(sum(x * x for x in t)) or 1.0
        side = (t[1] / ln, -t[0] / ln, 0.0)
        w, h = (side, (0.0, 0.0, 1.0)) if flat else ((0.0, 0.0, 1.0), side)
        if i:
            s += math.dist(p, pts[i - 1])
        corner = [(-1, -1), (1, -1), (1, 1), (-1, 1)]
        rows.append([[tuple(p[k] + w[k] * cx * wide / 2 + h[k] * cz * thick / 2 for k in range(3)) for cx, cz in corner], s / 0.20])
    for (r0, u_0), (r1, u_1) in zip(rows, rows[1:]):
        mid = tuple(sum(q[k] for q in r0 + r1) / 8 for k in range(3))
        for k in range(4):
            j = (k + 1) % 4
            va, vb = (0.0, 1.0) if k % 2 == 0 else (0.0, 0.05)
            m.face([m.v(r0[k], (u_0, va)), m.v(r0[j], (u_0, vb)), m.v(r1[j], (u_1, vb)), m.v(r1[k], (u_1, va))], WEBBING, away_from=mid)
    for r, z in ((rows[0], rows[1]), (rows[-1], rows[-2])):
        mid = tuple(sum(q[k] for q in z[0]) / 4 for k in range(3))
        m.face([m.v(q, (r[1], 0.5)) for q in r[0]], WEBBING, away_from=mid)


def _hook(m, at, way):
    """A forged hook, 11 cm: its eye at `at`, its mouth `way` (level) from there."""
    x, y = way
    pts = []
    for along, out in ((0.0, 0.0), (0.020, 0.0), (0.045, 0.003), (0.066, 0.012), (0.084, 0.010), (0.094, -0.006), (0.090, -0.024), (0.076, -0.034), (0.060, -0.032)):
        pts.append((at[0] + x * along - y * out, at[1] + y * along + x * out, at[2]))
    pipe(m, pts, 0.0062, HOOK, 8)
    eye = [(at[0] - x * 0.012 + 0.013 * (x * math.cos(a) - y * math.sin(a)), at[1] - y * 0.012 + 0.013 * (y * math.cos(a) + x * math.sin(a)), at[2]) for a in [k * math.pi / 5 for k in range(10)]]
    pipe(m, eye, 0.0045, HOOK, 6, closed=True)


def towrope():
    """Five metres of yellow webbing rolled up, lying flat, its two hooks beside it."""
    m = Mesh('towrope')
    wide, thick = 0.046, 0.0034
    pts, turns = [], 7.0
    n = int(turns * 26)
    for i in range(n + 1):
        a = 2 * math.pi * turns * i / n
        r = 0.030 + 0.0072 * a / (2 * math.pi) + 0.0011 * math.sin(3.1 * a) + 0.0006 * math.sin(7.7 * a)
        pts.append((1.22 * r * math.cos(a), r * math.sin(a), wide / 2 + 0.0015 + 0.0010 * math.sin(2.3 * a)))
    _strap(m, pts, wide, thick, flat=False)
    # the tails: one from the roll's outside, one across its top, each to its hook
    e = pts[-1]
    _strap(m, [(e[0], e[1], e[2]), (e[0] + 0.004, e[1] + 0.030, 0.022), (e[0] - 0.006, e[1] + 0.062, 0.020), (e[0] - 0.020, e[1] + 0.085, 0.020)], 0.036, thick, flat=False)
    _hook(m, (e[0] - 0.026, e[1] + 0.100, 0.018), (-0.95, 0.31))
    top = wide + 0.006
    _strap(m, [(0.020, 0.010, top - 0.006), (0.0, -0.035, top), (-0.012, -0.075, top - 0.001), (-0.018, -0.098, top - 0.016), (-0.022, -0.112, 0.024)], 0.040, thick)
    _hook(m, (-0.024, -0.122, 0.014), (0.93, -0.37))
    return m


def strap_piece():
    """A metre of the strap along +y, its middle on the origin's line: trip/rope.lua lays them end to end (scaled)."""
    m = Mesh('rope_strap')
    _strap(m, [(0.0, 0.25 * i, 0.0) for i in range(5)], 0.046, 0.004)
    return m


def hook_piece():
    """A hook, its eye at the origin, reaching out along +y."""
    m = Mesh('rope_hook')
    _hook(m, (0.0, 0.0, 0.0), (0.0, 1.0))
    return m


# the foot pump: its base lies along +y; the pedal is hinged at its back, the barrel at its front (trip/tyres.lua's M.draw has the same numbers)
HINGE, FOOT = (0.0, -0.125, 0.030), (0.0, 0.105, 0.045)
ROD_AT, BARREL, ROD = 0.150, 0.078, 0.080         # m along the pedal to the rod's pin; the barrel's length, the rod's
FOLDED = 0.16                                     # rad the pedal stands up, strapped down


def pump_base():
    """A frame of pressed steel on two feet, the bearings of its pedal and its barrel, the gauge at its front."""
    m = Mesh('pump_base')
    for s in (-1, 1):
        box(m, (s * 0.052 - 0.004, -0.150, 0.006), (s * 0.052 + 0.004, 0.128, 0.024), PUMPRED)
        lip = sorted((s * 0.056, s * 0.040))
        box(m, (lip[0], -0.150, 0.006), (lip[1], 0.128, 0.0095), PUMPRED)
        box(m, (s * 0.044 - 0.004, -0.142, 0.010), (s * 0.044 + 0.004, -0.108, 0.044), PUMPRED)      # the pedal's bearings
        box(m, (s * 0.032 - 0.004, 0.088, 0.010), (s * 0.032 + 0.004, 0.122, 0.060), PUMPRED)        # the barrel's
    for y0, y1, wide in ((-0.150, -0.118, 0.074), (0.092, 0.128, 0.074)):                            # the two feet, wider than the frame, rubber under them
        box(m, (-wide, y0, 0.0065), (wide, y1, 0.0100), PUMPRED)
        for s in (-1, 1):
            e = sorted((s * (wide + 0.002), s * (wide - 0.020)))
            box(m, (e[0], y0 - 0.002, 0.0), (e[1], y1 + 0.002, 0.0110), RUBBER)
    pipe(m, [(-0.050, HINGE[1], HINGE[2]), (0.050, HINGE[1], HINGE[2])], 0.0052, STEEL, 10)
    pipe(m, [(-0.040, FOOT[1], FOOT[2]), (0.040, FOOT[1], FOOT[2])], 0.0052, STEEL, 10)
    # the gauge on its stalk, leaning back to be read from above
    pipe(m, [(0.0, 0.112, 0.030), (0.0, 0.140, 0.034), (0.0, 0.150, 0.052)], 0.0055, STEEL, 8)
    tilt = 0.5
    turn = lambda p: (p[0], 0.150 + p[1] * math.cos(tilt) - p[2] * math.sin(tilt), 0.062 + p[1] * math.sin(tilt) + p[2] * math.cos(tilt))  # noqa: E731
    g = Mesh('gauge')
    lathe(g, (0.0, 0.0, 0.0), [(-0.010, 0.0200), (-0.007, 0.0240), (0.006, 0.0240), (0.008, 0.0225)], RUBBER, 26, axis='z', cap0=True)
    lathe(g, (0.0, 0.0, 0.0), [(0.0062, 0.0222), (0.0064, 0.0220)], DIAL, 26, axis='z', cap1=True)
    for k in range(9):
        a = math.radians(225 - 270 * k / 8)
        c, s = math.cos(a), math.sin(a)
        q = [(0.0150 * c - 0.0007 * s, 0.0150 * s + 0.0007 * c), (0.0150 * c + 0.0007 * s, 0.0150 * s - 0.0007 * c), (0.0200 * c + 0.0007 * s, 0.0200 * s - 0.0007 * c), (0.0200 * c - 0.0007 * s, 0.0200 * s + 0.0007 * c)]
        g.face([g.v((x, y, 0.0068)) for x, y in q], NEEDLE if k == 5 else RUBBER, away_from=(0, 0, 0))
    a = math.radians(140)
    g.face([g.v((x * math.cos(a) - y * math.sin(a), x * math.sin(a) + y * math.cos(a), 0.0072)) for x, y in ((-0.004, -0.0012), (0.0165, -0.0004), (0.0165, 0.0004), (-0.004, 0.0012))], NEEDLE, away_from=(0, 0, 0))
    m.merge(g.transform(turn))
    return m


def pump_pedal():
    """The pedal from its hinge along +y, 21 cm: a channel open below, the barrel folds up into it; its tread on top."""
    m = Mesh('pump_pedal')
    top = 0.0275
    box(m, (-0.035, 0.020, top), (0.035, 0.210, top + 0.0032), PUMPRED)
    for s in (-1, 1):
        ring = [(-0.011, -0.010), (0.200, -0.006), (0.210, 0.004), (0.210, top + 0.0032), (0.020, top + 0.0032), (-0.011, 0.010)]
        inner, outer = [m.v((s * 0.0312, y, z)) for y, z in ring], [m.v((s * 0.0350, y, z)) for y, z in ring]
        mid = (s * 0.0331, 0.10, 0.012)
        m.face(list(inner), PUMPRED, away_from=mid)
        m.face(list(outer), PUMPRED, away_from=mid)
        for k in range(6):
            m.face([inner[k], inner[(k + 1) % 6], outer[(k + 1) % 6], outer[k]], PUMPRED, away_from=mid)
    pipe(m, [(-0.038, 0.0, 0.0), (0.038, 0.0, 0.0)], 0.0080, STEEL, 10)
    pipe(m, [(-0.038, ROD_AT, 0.0), (0.038, ROD_AT, 0.0)], 0.0045, STEEL, 8)
    box(m, (-0.037, 0.112, top + 0.0032), (0.037, 0.214, top + 0.0078), RUBBER)
    for k in range(6):
        y = 0.118 + 0.0162 * k
        box(m, (-0.035, y, top + 0.0078), (0.035, y + 0.0075, top + 0.0102), RUBBER)
    return m


def pump_barrel():
    """The barrel from its bearing along +y."""
    m, o = Mesh('pump_barrel'), (0.0, 0.0, 0.0)
    pipe(m, [(-0.028, 0.0, 0.0), (0.028, 0.0, 0.0)], 0.0095, STEEL, 12)
    lathe(m, o, [(-0.006, 0.0180), (0.004, 0.0240), (0.010, 0.0255), (BARREL - 0.012, 0.0255)], PUMPROD, 26, axis='y', cap0=True)
    lathe(m, o, [(BARREL - 0.012, 0.0255), (BARREL - 0.011, 0.0275), (BARREL - 0.002, 0.0275), (BARREL, 0.0255), (BARREL, 0.0070)], RUBBER, 26, axis='y')
    return m


def pump_rod():
    """The rod from its pin on the pedal along +y, into the barrel."""
    m = Mesh('pump_rod')
    pipe(m, [(-0.012, 0.0, 0.0), (0.012, 0.0, 0.0)], 0.0085, STEEL, 12)
    pipe(m, [(0.0, 0.0, 0.0), (0.0, ROD, 0.0)], 0.0055, PUMPROD, 12)
    return m


def tyrepump():
    """All of it as one carries it: the pedal strapped down, the hose laid round it."""
    m = pump_base()
    m.name = 'tyrepump'

    def along(at, a, back=False):
        s, c = math.sin(a), math.cos(a)
        return lambda p: (at[0] + (-p[0] if back else p[0]), at[1] + (-p[1] if back else p[1]) * c - p[2] * s, at[2] + (-p[1] if back else p[1]) * s + p[2] * c)
    m.merge(pump_pedal().transform(along(HINGE, FOLDED)))
    head = (0.0, HINGE[1] + ROD_AT * math.cos(FOLDED), HINGE[2] + ROD_AT * math.sin(FOLDED))
    d = (head[1] - FOOT[1], head[2] - FOOT[2])
    a = math.atan2(d[1], -d[0])                      # (the barrel leans back over the frame)
    m.merge(pump_barrel().transform(lambda p: (-p[0], FOOT[1] - p[1] * math.cos(a) + p[2] * math.sin(a), FOOT[2] + p[1] * math.sin(a) + p[2] * math.cos(a))))
    m.merge(pump_rod().transform(lambda p: (p[0], head[1] + p[1] * math.cos(a) + p[2] * math.sin(a), head[2] - p[1] * math.sin(a) + p[2] * math.cos(a))))
    # the hose: out of the front, twice round, its brass end stuck under
    pts = [(0.012, 0.126, 0.020), (0.050, 0.136, 0.020)]
    for k in range(1, 25):
        t = 2 * math.pi * k / 12
        pts.append((0.071 * math.cos(math.pi / 2 - t) * (1.0 if k < 13 else 1.06), -0.010 + 0.150 * math.sin(math.pi / 2 - t) * (1.0 if k < 13 else 1.05), 0.021 + 0.0006 * k))
    pipe(m, pts, 0.0052, RUBBER, 8)
    e = pts[-1]
    pipe(m, [e, (e[0] - 0.010, e[1] + 0.001, e[2]), (e[0] - 0.040, e[1] + 0.002, e[2] + 0.001)], 0.0068, HOOK, 10)
    return m


ITEMS = {
    'jerrycan': {'mesh': jerrycan, 'mass': 1.6, 'title': 'Jerry can', 'cage_args': (0.0, 0.03)},
    'carbattery': {'mesh': carbattery, 'mass': 13.0, 'title': 'Car battery'},
    'gasket': {'mesh': gasket, 'mass': 1.8, 'title': 'Engine kit', 'cage_args': (0.0, 0.02)},
    'mustard': {'mesh': mustard, 'mass': 0.4, 'title': 'Jar of mustard', 'cage_args': (0.0, 0.03)},
    'towrope': {'mesh': towrope, 'mass': 1.2, 'title': 'Tow rope', 'cage_args': (0.0, 0.02)},
    'tyrepump': {'mesh': tyrepump, 'mass': 2.0, 'title': 'Tyre pump', 'cage_args': (0.0, 0.02)},
}
EXTRA = {f'can_band_{b}': (lambda i=i: band(i)) for i, b in enumerate(BAND)}
EXTRA['rope_strap'], EXTRA['rope_hook'] = strap_piece, hook_piece
EXTRA.update(pump_base=pump_base, pump_pedal=pump_pedal, pump_barrel=pump_barrel, pump_rod=pump_rod)


# ----------------------------------------------------------------------------------------------------------------------
# the textures

def _paint():
    import numpy as np
    from PIL import Image, ImageDraw, ImageFilter
    from hands import _noise as noise, _normal as normal
    from workshop_textures import fit, font, rgb, scratches, text

    def save(a, name):
        OUT.mkdir(parents=True, exist_ok=True)
        Image.fromarray((np.clip(a, 0, 1) * 255 + 0.5).astype('uint8')).save(OUT / name, optimize=True)

    # the can: olive paint, scuffed to primer and steel, dirt low down (a tile of 0.4 m)
    N = 1024
    n1, n2, n3 = fit((N, N), 61, 5), fit((N, N), 62, 24), fit((N, N), 63, 70)
    fine = scratches(N, N, 420, 64, 120, 0.3)
    y = np.linspace(1, 0, N)[:, None]
    chip = np.clip((0.55 * n2 + 0.45 * n3 - 1.12) * 9, 0, 1)
    ring = np.clip(np.asarray(Image.fromarray((chip * 255).astype('uint8')).filter(ImageFilter.GaussianBlur(4))).astype(float) / 255 * 2.4, 0, 1) - chip
    c = rgb('#4f5a38') * (0.94 + 0.16 * (n1 - 0.8) + 0.06 * (n3 - 0.8))[..., None]
    c = c * (1 - 0.35 * np.clip(ring, 0, 1))[..., None] + rgb('#6b3d22') * (0.35 * np.clip(ring, 0, 1))[..., None]
    c = c * (1 - chip)[..., None] + rgb('#8b8a84') * (chip * (0.75 + 0.3 * n3))[..., None]
    c = c * (1 - 0.16 * fine)[..., None] + 0.08 * fine[..., None]
    dirt = np.clip(1 - y / 0.30, 0, 1) ** 1.6 * (0.35 + 0.55 * n2) * 0.7
    c = c * (1 - dirt)[..., None] + rgb('#7d6a4d') * dirt[..., None]
    save(c, 'can.color.png')
    save(normal(1 - 0.5 * chip - 0.25 * fine + 0.05 * n3, 1.6), 'can.normal.png')

    # the bands: each liquid's own colour and picture, the same as on the screen (app.vue's LIQUID, TackleBox.vue's FILL); its name beside it, on both broad sides (u: from the +x, +y corner round)
    W, H, h = 2048, 1024, 256
    around = 4 * (CX + CY) - 8 * CR + 2 * math.pi * CR
    im = Image.new('RGB', (W, H))
    d = ImageDraw.Draw(im)
    # (rrect goes round from the +x side's end over +y, -x, -y: a broad side's middle, as metres along it)
    broad, corner, narrow = 2 * (CY - CR), math.pi * CR / 2, 2 * (CX - CR)
    mids = [corner + narrow + corner + broad / 2, 2 * (corner + narrow) + corner * 2 + broad * 1.5]
    ui = OUT.parents[3] / 'ui'
    pictures = dict(re.findall(r'^  (\w+): "(M[^"]+)",$', (ui / 'modules/apps/BeamNGFishingHud/app.vue').read_text(encoding='utf-8').split('const LIQUID = {')[1].split('}')[0], re.M))
    colours = dict(re.findall(r'(\w+): "(#\w+)"', re.search(r'const FILL = \{(.*?)\}', (ui / 'ui-vue/mods/beamngFishing/TackleBox.vue').read_text(encoding='utf-8'))[1]))
    for i, what in enumerate(BAND):
        y0, base, ink = i * h, colours[what], '#fff3e2' if what == 'oil' else '#14181b'
        d.rectangle([0, y0, W, y0 + h], fill=base)
        d.rectangle([0, y0 + 14, W, y0 + 22], fill=ink)
        d.rectangle([0, y0 + h - 22, W, y0 + h - 14], fill=ink)
        face = font('impact.ttf', 150 if len(what) < 6 else 122)
        wide, tall = d.textlength(what.upper(), face) + 10 * len(what), 168
        side = int(tall * W / around / (h / (BAND_Z[1] - BAND_Z[0])))      # (a metre round the can and one up it have not the same pixels)
        picture = svgpath.mask(pictures[what], side, tall)
        for x in [int(mid / around * W % W - (side + 18 + wide) / 2) + k for mid in mids for k in (0, -W)]:      # (it goes round: what runs over one edge comes in at the other)
            im.paste(Image.new('RGB', (side, tall), ink), (x, y0 + (h - tall) // 2), picture)
            text(d, (x + side + 18 + wide / 2, y0 + h / 2 + 4), what.upper(), face, ink, 10)
    a = np.asarray(im).astype(float) / 255
    worn = np.clip((fit((W, H), 71, 40) * 0.6 + fit((W, H), 72, 110) * 0.4 - 1.02) * 8, 0, 1)
    f2 = scratches(W, H, 500, 73, 160, 0.4)
    a = a * (0.93 + 0.12 * (fit((W, H), 74, 8) - 0.8))[..., None]
    a = a * (1 - 0.8 * worn)[..., None] + rgb('#5a6243') * (0.8 * worn)[..., None]
    a = a * (1 - 0.2 * f2)[..., None] + 0.07 * f2[..., None]
    save(a, 'can_bands.color.png')

    # the battery's case: black, a yellow label on its broad sides
    W, H = 1024, 256
    im = Image.new('RGB', (W, H), (27, 28, 31))
    d = ImageDraw.Draw(im)
    for mid in (0.09, 0.59):
        x = mid * W + W * 0.18
        d.rectangle([x - 150, 62, x + 150, 214], fill=(206, 164, 44))
        d.rectangle([x - 150, 62, x + 150, 96], fill=(166, 34, 28))
        text(d, (x, 80), 'KICKSTART', font('impact.ttf', 30), (240, 232, 214), 3)
        text(d, (x, 135), '12 V  45 Ah', font('impact.ttf', 50), (24, 24, 24), 2)
        text(d, (x, 186), 'NOT FOR ROBOTS', font('bahnschrift.ttf', 26), (24, 24, 24), 2)
    a = np.asarray(im).astype(float) / 255 * (0.92 + 0.14 * (fit((W, H), 81, 12) - 0.8))[..., None]
    dust = np.clip(fit((W, H), 82, 6) - 0.55, 0, 1) * 0.35
    a = a * (1 - dust)[..., None] + rgb('#8f8570') * dust[..., None]
    a = a * (1 - 0.2 * scratches(W, H, 160, 83, 80, 0.4))[..., None]
    save(a, 'battery.color.png')

    # the engine kit's lid: a gasket, three rings, two bearing shells
    W, H = 1024, 512
    im = Image.new('RGB', (W, H), (199, 142, 52))
    d = ImageDraw.Draw(im)
    d.rectangle([18, 18, W - 18, H - 18], outline=(60, 38, 18), width=6)
    d.rectangle([18, 18, W - 18, 116], fill=(60, 38, 18))
    text(d, (W / 2, 68), 'ONE MORE TIME', font('impact.ttf', 78), (238, 214, 160), 8)
    ink = (52, 33, 16)
    d.rounded_rectangle([60, 170, 520, 350], 24, outline=ink, width=12)
    for i in range(4):
        d.ellipse([82 + 108 * i, 210, 176 + 108 * i, 304], outline=ink, width=10)
    for i in range(3):
        d.arc([570 + 34 * i, 176 + 20 * i, 730 + 34 * i, 336 + 20 * i], 300, 262, fill=ink, width=9)
    for i in range(2):
        d.arc([850, 176 + 92 * i, 970, 296 + 92 * i], 182, 358, fill=ink, width=22)
    text(d, (W / 2, 420), 'ENGINE KIT  ·  GASKET, RINGS, SHELLS', font('bahnschrift.ttf', 40), ink, 2)
    text(d, (W / 2, 464), 'LET IT GET COLD FIRST', font('bahnschrift.ttf', 28), ink, 6)
    a = np.asarray(im).astype(float) / 255 * (0.94 + 0.14 * (fit((W, H), 91, 7) - 0.8))[..., None]
    rust = np.clip((fit((W, H), 92, 30) - 0.98) * 5, 0, 1) * 0.7
    a = a * (1 - rust)[..., None] + rgb('#6d4326') * rust[..., None]
    a = a * (1 - 0.18 * scratches(W, H, 200, 93, 110))[..., None]
    save(a, 'enginekit.color.png')

    # the mustard's label (round the jar)
    W, H = 1024, 256
    im = Image.new('RGB', (W, H), (232, 219, 184))
    d = ImageDraw.Draw(im)
    d.rectangle([0, 0, W, 26], fill=(142, 27, 20))
    d.rectangle([0, H - 26, W, H], fill=(142, 27, 20))
    for x in (W * 0.25, W * 0.75):
        text(d, (x, 104), 'MUSTARD', font('impact.ttf', 96), (142, 27, 20), 5)
        text(d, (x, 178), 'STRONG. HOLDS WATER.', font('bahnschrift.ttf', 32), (60, 44, 24), 2)
    a = np.asarray(im).astype(float) / 255 * (0.95 + 0.10 * (noise(512, 9, 95)[:256].repeat(2, 1) - 0.8))[..., None]
    save(a, 'mustard.color.png')

    # the tow rope's webbing (u: 20 cm along it, v: across): yellow, woven, a darker line near each edge; sun, oil and dust
    W, H = 512, 128
    u, v = np.meshgrid(np.arange(W) / W, np.arange(H) / H)
    weave = 0.5 + 0.5 * np.sin(2 * np.pi * (u * 40 + np.abs(((v * 5) % 1) - 0.5) * 3))
    rib = 0.5 + 0.5 * np.cos(2 * np.pi * v * 15)
    c = rgb('#c39a1e') * (0.80 + 0.16 * weave + 0.10 * rib)[..., None]
    edge = ((np.abs(v - 0.14) < 0.035) | (np.abs(v - 0.86) < 0.035)).astype(float)
    c = c * (1 - 0.65 * edge)[..., None] + rgb('#2b2a26') * (0.65 * edge)[..., None]
    n1, n2 = fit((W, H), 101, 6), fit((W, H), 102, 26)
    dirt = np.clip(0.55 * n1 + 0.45 * n2 - 0.62, 0, 1) * 1.1
    c = c * (1 - dirt)[..., None] + rgb('#5d4c36') * dirt[..., None]
    save(c, 'webbing.color.png')
    save(normal(0.6 * weave + 0.4 * rib, 1.8), 'webbing.normal.png')
    print(f'textures -> {OUT}')


if __name__ == '__main__':
    _paint()
