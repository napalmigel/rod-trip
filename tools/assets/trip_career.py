"""What career.lua's part of a trip puts by the road. No. 7's lunchboxes (mod/.../beamngFishing/trip/tins.lua draws them: EXTRA): a clip-lock food container of today, its lid taped down and written on, a stone on it; and one opened,
the lid beside it, a page torn off a notepad in it. 23 x 16 x 9 cm, standing on z = 0. Their print: trip_career_textures.py. A unit that stopped (stopped.lua): a warehouse humanoid of
today, sun-bleached shells over black joints, a dark visor, a hi-vis vest, sitting on the ground facing +y; its head and the line of light in its visor are models of their own, stopped.lua lets
it hang or lifts it. And what one left behind: a plastic tool case, shut and open."""
import math

import numpy as np

import shapes
from ducks import _capsule
from hands import _smin, surface
from shapes import Mesh, box, glow_mat, hash01, lathe, loft, mat, pipe, rot_x, rot_z, rrect, sphere, tex_mat

TEX = '/art/shapes/beamngFishing/trip/'
LID = tex_mat('bfish_box_lid', TEX + 'box_lid.color.png', 0.0, 0.5)
SIDE = tex_mat('bfish_box_side', TEX + 'box_side.color.png', 0.0, 0.32)
PAGE = tex_mat('bfish_box_page', TEX + 'box_page.color.png', 0.0, 0.9)
BLUE = mat('bfish_box_blue', '#5d87a6', 0.0, 0.5)
MILK = mat('bfish_box_milk', '#c9ccc6', 0.0, 0.35)
SEAL = mat('bfish_box_seal', '#aeb7ba', 0.0, 0.7)
STONE = mat('bfish_box_stone', '#8a5a44', 0.0, 0.95)

AX, AY, R, K = 0.115, 0.080, 0.020, 6      # m: half its sides at the rim, its corners' radius
HB, HT = 0.072, 0.088                      # m: the body's rim, the lid's top


def _wall(m, rings, material, inward=False):
    """Rounded walls with the print round them: u once round, v up."""
    n = len(rings[0])
    way = [0.0]
    for k in range(n):
        a, b = rings[-1][k], rings[-1][(k + 1) % n]
        way.append(way[-1] + math.dist(a[:2], b[:2]))
    z0, z1 = rings[0][0][2], rings[-1][0][2]
    ids = []
    for ring in rings:
        v = (ring[0][2] - z0) / (z1 - z0) if z1 != z0 else 0
        ids.append([m.v(ring[k % n], (way[k] / way[-1], v)) for k in range(n + 1)])
    for a, b in zip(ids, ids[1:]):
        for k in range(n):
            f = [a[k], a[k + 1], b[k + 1], b[k]]
            m.smooth.add(len(m.faces))
            m.faces.append((list(reversed(f)) if inward else f, material))


def _plate(m, z, ax, ay, r, material, up=1):
    """A flat plate, its picture as it lies: u along x, v along y."""
    f = [m.v(p, ((p[0] / ax + 1) / 2, (p[1] / ay + 1) / 2)) for p in rrect(ax, ay, r, K, z)]
    m.faces.append((f if up > 0 else list(reversed(f)), material))


def _clip(m, at, along, out, h, down):
    """One of its four clips: a flap hinged on the lid's edge, over the body's rim (down) or standing off (up)."""
    c = Mesh('clip')
    box(c, (-0.026, -0.0025, -h if down else 0.0), (0.026, 0.0025, 0.004 if down else h), BLUE)
    box(c, (-0.020, 0.0022, (-h + 0.004) if down else h - 0.010), (0.020, 0.0045, (-h + 0.009) if down else h - 0.005), BLUE)
    if not down:
        c.transform(lambda p: rot_x(p, -0.9))
    a = math.atan2(out[1], out[0]) - math.pi / 2
    m.merge(c.transform(lambda p: rot_z(p, a)), at)


def _lid(shut):
    """The lid by itself, standing on z = 0 .. 0.016, its writing up."""
    m, h = Mesh('lid'), HT - HB
    ax, ay = AX + 0.004, AY + 0.004
    out = lambda b, c: (c[0], c[1], 0.5 * AX)
    loft(m, [rrect(ax, ay, R + 0.003, K, 0.0), rrect(ax, ay, R + 0.003, K, h - 0.004), rrect(ax - 0.0015, ay - 0.0015, R + 0.002, K, h - 0.001), rrect(ax - 0.005, ay - 0.005, R - 0.001, K, h),
             rrect(ax - 0.010, ay - 0.010, R - 0.004, K, h - 0.0016)], BLUE, out)
    _plate(m, h - 0.0016, ax - 0.010, ay - 0.010, R - 0.004, LID)
    _plate(m, 0.0035, ax - 0.002, ay - 0.002, R, BLUE, -1)
    _wall(m, [rrect(AX - 0.004, AY - 0.004, R - 0.003, K, -0.003), rrect(AX - 0.004, AY - 0.004, R - 0.003, K, 0.004)], SEAL)
    for x, y in ((0, 1), (0, -1), (1, 0), (-1, 0)):
        _clip(m, (x * (ax + 0.002), y * (ay + 0.002), 0.004), None, (x, y), 0.024, shut)
    return m


def _body():
    """The box without it: milky plastic, narrower at its foot, a rim."""
    m = Mesh('body')
    f = 0.012
    _wall(m, [rrect(AX - f, AY - f, R - 0.004, K, 0.003), rrect(AX, AY, R, K, HB - 0.006)], SIDE)
    loft(m, [rrect(AX - f - 0.003, AY - f - 0.003, R - 0.006, K, 0.0), rrect(AX - f, AY - f, R - 0.004, K, 0.003)], MILK, lambda b, c: (c[0], c[1], -0.05))
    _plate(m, 0.0, AX - f - 0.003, AY - f - 0.003, R - 0.006, MILK, -1)
    loft(m, [rrect(AX, AY, R, K, HB - 0.006), rrect(AX + 0.003, AY + 0.003, R + 0.002, K, HB - 0.005), rrect(AX + 0.003, AY + 0.003, R + 0.002, K, HB - 0.001), rrect(AX, AY, R, K, HB),
             rrect(AX - 0.002, AY - 0.002, R - 0.001, K, HB - 0.001)], MILK, lambda b, c: (c[0], c[1], 0.4 * AX) if b else (c[0], c[1], -0.2))
    _wall(m, [rrect(AX - f - 0.002, AY - f - 0.002, R - 0.005, K, 0.003), rrect(AX - 0.002, AY - 0.002, R - 0.001, K, HB - 0.001)], MILK, True)
    _plate(m, 0.003, AX - f - 0.002, AY - f - 0.002, R - 0.005, MILK)
    return m


def _stone(at, r=0.040):
    """A flat red stone off the ground, broken rather than round."""
    m, rings, segs = Mesh('stone'), 5, 9
    ids = []
    for i in range(rings + 1):
        t = math.pi * i / rings
        ids.append([m.v((at[0] + r * 1.25 * math.sin(t) * math.cos(2 * math.pi * k / segs) * (0.82 + 0.36 * hash01(i, k, 3)),
                         at[1] + r * math.sin(t) * math.sin(2 * math.pi * k / segs) * (0.82 + 0.36 * hash01(k, i, 5)),
                         at[2] + r * 0.62 * (math.cos(t) + 0.86) * (0.9 + 0.2 * hash01(i, k, 9)))) for k in range(segs)])
    for a, b in zip(ids, ids[1:]):
        for k in range(segs):
            m.face([a[k], a[(k + 1) % segs], b[(k + 1) % segs], b[k]], STONE, away_from=(at[0], at[1], at[2] + r * 0.5))
    return m


def lunchbox():
    m = Mesh('trip_box')
    m.merge(_body())
    m.merge(_lid(True), (0, 0, HB))
    m.merge(_stone((0.062, 0.030, HT - 0.003)))
    return m


def lunchbox_open():
    m = Mesh('trip_box_open')
    m.merge(_body())
    # the lid lying against its front, the writing up; the stone rolled off
    lid = _lid(False).transform(lambda p: rot_z(rot_x(p, math.radians(20)), 0.16))
    lo, hi = lid.bounds()
    m.merge(lid, (0.03, -AY - hi[1] + 0.012, -lo[2]))
    m.merge(_stone((-0.19, 0.03, 0.0)))
    # the word: a page off a notepad, folded once, standing open in the box
    page = Mesh('page')
    rows = [((0.050, 0.0400), 1.0), ((0.0, 0.0), 0.5), ((-0.050, 0.0230), 0.0)]
    ids = [[page.v((x, y, z), ((x / 0.048 + 1) / 2, v)) for x in (-0.048, 0.048)] for (y, z), v in rows]
    for (a, b), (c, d) in zip(ids, ids[1:]):
        page.both([c, d, b, a], PAGE)
    m.merge(page.transform(lambda p: rot_z(p, 0.2)), (0.008, 0.0, 0.012))
    return m


# ---------------------------------------------------------------------------------------------------------------
# those who stopped

SHELL = {1: mat('bfish_unit_shell1', '#b9b4a6', 0.0, 0.55), 2: mat('bfish_unit_shell2', '#8f9698', 0.0, 0.5), 3: mat('bfish_unit_shell3', '#c2b48c', 0.0, 0.55)}
VEST = {1: mat('bfish_unit_vest1', '#c96a24', 0.0, 0.9), 2: mat('bfish_unit_vest2', '#b9bf3a', 0.0, 0.9), 3: mat('bfish_unit_vest3', '#c96a24', 0.0, 0.9)}
JOINT = mat('bfish_unit_joint', '#1d1e20', 0.1, 0.6)
STRIP = mat('bfish_unit_strip', '#b7bbb8', 0.5, 0.3)
VISOR = mat('bfish_unit_visor', '#0b0c0e', 0.1, 0.12)
SCREW = mat('bfish_unit_screw', '#6d7072', 0.9, 0.4)
SOLE = mat('bfish_unit_sole', '#2a2a2b', 0.0, 0.9)
LABEL = mat('bfish_unit_label', '#ddd8c6', 0.0, 0.8)
PRINT = mat('bfish_unit_print', '#23262b', 0.0, 0.8)
LIT = glow_mat('bfish_unit_lit', '#9fd8ff', 260)

# its joints as it sits (m; x to its left when it faces +y is -x): one knee drawn up, a hand on it, the other hand open in its lap
HIP, KNEE = {1: (0.105, 0.03, 0.115), -1: (-0.105, 0.03, 0.115)}, {1: (0.185, 0.45, 0.115), -1: (-0.165, 0.36, 0.43)}
ANKLE = {1: (0.215, 0.86, 0.100), -1: (-0.190, 0.60, 0.112)}
TOE = {1: (0.255, 0.915, 0.230), -1: (-0.205, 0.790, 0.067)}
SHOULDER = {1: (0.205, -0.045, 0.590), -1: (-0.205, -0.045, 0.590)}
ELBOW = {1: (0.285, 0.060, 0.350), -1: (-0.300, 0.110, 0.440)}
WRIST = {1: (0.140, 0.250, 0.215), -1: (-0.205, 0.330, 0.500)}
FINGERS = {1: (0.060, 0.330, 0.200), -1: (-0.140, 0.420, 0.470)}
NECK = (0.0, -0.030, 0.660)
UNIT_LOW = 0.030           # m its soles are over z = 0 as reckoned here: taken off, it sits a little in the dust


def _solid(m, field, lo, hi, step, material):
    verts, quads = surface(field, lo, hi, step)
    base = len(m.verts)
    for p in verts:
        m.v(tuple(p))
    for q in quads:
        m.smooth.add(len(m.faces))
        m.faces.append(([base + i for i in q], material))


def _smax(a, b, k): return -_smin(-a, -b, k)


def _bone(m, a, b, r0, r1, material, gap=0.0, sides=14):
    """A shell along a limb, a little fuller in its middle, its ends cut flat and bevelled so that the joint shows; gap: m left out at each end."""
    a, b = np.array(a, float), np.array(b, float)
    n = np.linalg.norm(b - a)
    way = (b - a) / n
    u = np.cross(way, (0.0, 0.0, 1.0) if abs(way[2]) < 0.9 else (0.0, 1.0, 0.0))
    u /= np.linalg.norm(u)
    w = np.cross(way, u)
    t0, t1 = gap, n - gap
    rows = [(t0, r0 - 0.009), (t0 + 0.006, r0)] + [(t0 + (t1 - t0) * k, (r0 + (r1 - r0) * k) * (1 + 0.10 * math.sin(math.pi * k))) for k in (0.25, 0.5, 0.75)] + [(t1 - 0.006, r1), (t1, r1 - 0.009)]
    rings = [[m.v(tuple(a + way * t + (u * math.cos(2 * math.pi * k / sides) + w * math.sin(2 * math.pi * k / sides)) * r)) for k in range(sides)] for t, r in rows]
    for q, z in zip(rings, rings[1:]):
        for k in range(sides):
            m.smooth.add(len(m.faces))
            m.faces.append(([q[(k + 1) % sides], q[k], z[k], z[(k + 1) % sides]], material))
    for ring, t, out in ((rings[0], t0, -1), (rings[-1], t1, 1)):
        c = a + way * t
        m.face(list(ring), material, away_from=tuple(c - way * out * 0.1))


def _ball(m, c, r, material, rings=7, segs=14):
    b = Mesh('ball')
    sphere(b, tuple(c), r, material, rings, segs)
    b.smooth = set(range(len(b.faces)))
    m.merge(b)


def _torso(p):
    """Chest and belly, leaning back a little: broad at the shoulders, flat at the back."""
    q = p.copy()
    q[..., 0] *= 0.62
    q[..., 1] = (q[..., 1] + 0.02 + 0.06 * (q[..., 2] - 0.12)) * 1.12
    d = _capsule(q, (0, 0, 0.215), (0, -0.01, 0.300), 0.100, 0.100)
    return _smin(d, _capsule(q, (0, -0.005, 0.440), (0, -0.015, 0.545), 0.122, 0.105), 0.10)


def _head(m, shell):
    """Its head by itself, its neck's top at the origin, looking along +y."""
    def skull(p):
        q = p * np.array([1.12, 0.92, 0.86])
        return _smin(_capsule(q, (0, 0.005, 0.105), (0, 0.030, 0.115), 0.088, 0.082), _capsule(q, (0, 0.02, 0.045), (0, 0.045, 0.060), 0.058, 0.055), 0.04)

    def face(p):                                       # (the visor: a smooth plate set into its front)
        q = p - np.array([0, 0.012, 0.0])
        return _smax(_smax(skull(q), 0.024 - p[..., 1], 0.014), _smax(0.062 - p[..., 2] - 0.10 * np.abs(p[..., 0]), p[..., 2] - 0.180, 0.014), 0.016)
    _solid(m, lambda p: _smax(skull(p), 0.004 - face(p), 0.005), (-0.13, -0.13, -0.03), (0.13, 0.16, 0.24), 0.0112, shell)
    _solid(m, lambda p: face(p) + 0.0005, (-0.12, 0.0, 0.03), (0.12, 0.16, 0.21), 0.0098, VISOR)
    for s in (1, -1):                                  # (where ears would be: a round cover with a screw)
        lathe(m, (s * 0.078, 0.010, 0.120), [(0.0, 0.030), (s * 0.010, 0.030), (s * 0.014, 0.025)], JOINT, 16, axis='x', cap1=True)
        lathe(m, (s * 0.078, 0.010, 0.120), [(s * 0.014, 0.008), (s * 0.017, 0.007)], SCREW, 8, axis='x', cap1=True)


def unit_lit():
    """The line of light in the visor of one that's awake, in the head's own frame."""
    m = Mesh('trip_unit_lit')
    head = Mesh('h')
    _head(head, SHELL[1])
    front = [p for i, p in enumerate(head.verts) if abs(p[2] - 0.128) < 0.012]
    for x0, x1 in ((-0.050, -0.016), (0.016, 0.050)):
        pts = []
        for k in range(7):
            x = x0 + (x1 - x0) * k / 6
            pts.append((x, max(p[1] for p in front if abs(p[0] - x) < 0.012) + 0.0012, 0.128))
        pipe(m, pts, 0.0034, LIT, 6)
    return m


def unit_head(look):
    m = Mesh(f'trip_unit{look}_head')
    _head(m, SHELL[look])
    return m


def unit(look):
    """One without its head (stopped.lua puts that on, NECK: where)."""
    m = Mesh(f'trip_unit{look}')
    shell, vest = SHELL[look], VEST[look]
    # hips, belly, chest
    _solid(m, lambda p: _capsule(p * np.array([0.8, 1.0, 1.0]), (-0.050, 0.010, 0.120), (0.050, 0.010, 0.120), 0.088, 0.088), (-0.24, -0.12, 0.0), (0.24, 0.13, 0.24), 0.022, shell)
    _solid(m, _torso, (-0.30, -0.24, 0.10), (0.30, 0.20, 0.72), 0.022, shell)

    def over(p):                                       # (the vest: the torso a little bigger, open at the neck, the arms and in front, its hem at the belly)
        open_ = np.abs(p[..., 0]) - np.clip((p[..., 2] - 0.36) * 0.34, 0.006, 0.2)
        d = _smax(_smax(_torso(p) - 0.013, 0.205 - p[..., 2], 0.010), p[..., 2] - 0.655, 0.012)
        for s in (1, -1):
            c = np.array(SHOULDER[s]) + np.array([s * 0.02, 0.0, -0.035])
            d = _smax(d, 0.092 - np.linalg.norm((p - c) * np.array([0.35, 1.0, 0.85]), axis=-1), 0.012)
        return _smax(d, np.where(p[..., 1] > 0.0, -open_, -1), 0.012)
    _solid(m, over, (-0.30, -0.24, 0.18), (0.30, 0.20, 0.72), 0.0185, vest)
    for z in (0.268, 0.392):                           # (its two reflecting strips)
        _solid(m, lambda p, z=z: _smax(over(p) - 0.003, np.abs(p[..., 2] - z) - 0.021, 0.004), (-0.30, -0.24, z - 0.04), (0.30, 0.20, z + 0.04), 0.0135, STRIP)
    # the head on its neck: hanging, or up a little
    _bone(m, (0, -0.045, 0.600), NECK, 0.036, 0.034, JOINT)
    for s in (1, -1):
        # an arm: the shoulder's cap, two shells, the black elbow and wrist, a mitten of a hand
        _ball(m, SHOULDER[s], 0.058, shell)
        _bone(m, SHOULDER[s], ELBOW[s], 0.043, 0.036, shell, gap=0.045)
        _bone(m, SHOULDER[s], ELBOW[s], 0.027, 0.027, JOINT)
        _ball(m, ELBOW[s], 0.036, JOINT)
        _bone(m, ELBOW[s], WRIST[s], 0.038, 0.030, shell, gap=0.034)
        _bone(m, ELBOW[s], WRIST[s], 0.022, 0.022, JOINT)
        w, f = np.array(WRIST[s]), np.array(FINGERS[s])
        d = (f - w) / np.linalg.norm(f - w)
        side = np.cross(d, (0, 0, 1.0))
        side /= np.linalg.norm(side)

        def hand(p):
            palm = _capsule(p, tuple(w + d * 0.015), tuple(w + d * 0.055), 0.026, 0.030)
            for k in (-1.0, -0.35, 0.35, 1.0):
                a = w + d * 0.058 + side * 0.020 * k
                b = a + d * 0.030 + np.array([0, 0, -0.006])
                c = b + d * 0.018 + np.array([0, 0, -0.024])
                palm = _smin(palm, np.minimum(_capsule(p, tuple(a), tuple(b), 0.0095, 0.009), _capsule(p, tuple(b), tuple(c), 0.009, 0.0078)), 0.006)
            t = w + d * 0.030 - side * s * 0.026
            return _smin(palm, _capsule(p, tuple(t), tuple(t + d * 0.034 - side * s * 0.014 + np.array([0, 0, -0.012])), 0.011, 0.009), 0.008)
        r = 0.05
        _solid(m, hand, np.minimum(w, f) - r, np.maximum(w, f) + r, 0.0100, JOINT)
        # a leg
        _ball(m, HIP[s], 0.066, JOINT)
        _bone(m, HIP[s], KNEE[s], 0.068, 0.052, shell, gap=0.050)
        _bone(m, HIP[s], KNEE[s], 0.036, 0.036, JOINT)
        _ball(m, KNEE[s], 0.050, JOINT)
        kn = np.array(KNEE[s]) + np.array([0, 0.012, 0.022])
        _ball(m, kn, 0.044, shell)
        _bone(m, KNEE[s], ANKLE[s], 0.052, 0.036, shell, gap=0.040)
        _bone(m, KNEE[s], ANKLE[s], 0.028, 0.026, JOINT)
        a, t = np.array(ANKLE[s]), np.array(TOE[s])
        way = (t - a) / np.linalg.norm(t - a)
        shin = np.array(KNEE[s]) - a
        up = shin - way * (shin @ way)
        up /= np.linalg.norm(up)
        heel, tip = a - way * 0.050 - up * 0.030, t - up * 0.012

        def shoe(p):
            return _smin(_capsule(p, tuple(heel), tuple(tip), 0.044, 0.036), _capsule(p, tuple(a), tuple(a + way * 0.05 - up * 0.01), 0.040, 0.036), 0.03)

        def sole(p):
            return np.maximum(shoe(p) - 0.004, (p - heel) @ up + 0.022)
        lo, hi = np.minimum(heel, t) - 0.08, np.maximum(heel, t) + 0.08
        _solid(m, lambda p: np.maximum(shoe(p), -((p - heel) @ up + 0.018)), lo, hi, 0.0195, shell)
        _solid(m, sole, lo, hi, 0.0195, SOLE)
    # a label on its vest, its number too small to read from here
    lab = Mesh('label')
    box(lab, (-0.030, 0.0, -0.018), (0.030, 0.002, 0.018), LABEL)
    for i, (x, w) in enumerate(((-0.018, 0.010), (-0.004, 0.006), (0.010, 0.014))):
        box(lab, (x - w / 2, 0.002, -0.008), (x + w / 2, 0.0026, 0.008), PRINT)
    y = 0.05
    while float(_torso(np.array([[0.085, y, 0.500]]))[0]) - 0.013 < 0:
        y += 0.002
    m.merge(lab.transform(lambda p: rot_z(rot_x(p, 0.10), -0.30)), (0.085, y, 0.500))
    return m.transform(lambda p: (p[0], p[1], p[2] - UNIT_LOW))


# ---------------------------------------------------------------------------------------------------------------
# what one left behind

CASE = mat('bfish_case_body', '#c8601e', 0.0, 0.6)
TRIM = mat('bfish_case_trim', '#232528', 0.0, 0.65)
TAPE = mat('bfish_case_tape', '#cdb98a', 0.0, 0.9)
FELT = mat('bfish_case_foam', '#34373a', 0.0, 0.95)
CX, CY, CZ = 0.23, 0.17, 0.075             # m: half a case's sides lying, half its height


def _half(up):
    """One of its halves, its rim at z = 0, ribs across its face; up: the lid."""
    m = Mesh('half')
    s = 1 if up else -1
    rings = [rrect(CX, CY, 0.03, 5, 0.0), rrect(CX, CY, 0.03, 5, s * (CZ - 0.012)), rrect(CX - 0.012, CY - 0.012, 0.024, 5, s * CZ)]
    loft(m, rings, CASE, lambda b, c: (c[0], c[1], s * 0.12 * b))
    f = [m.v(p) for p in rings[-1]]
    m.faces.append((f if up else list(reversed(f)), CASE))
    for k in range(-2, 3):
        box(m, (k * 0.072 - 0.022, -CY + 0.03, min(s * (CZ - 0.002), s * (CZ + 0.005))), (k * 0.072 + 0.022, CY - 0.03, max(s * (CZ - 0.002), s * (CZ + 0.005))), CASE)
    loft(m, [rrect(CX + 0.004, CY + 0.004, 0.034, 5, 0.0), rrect(CX + 0.004, CY + 0.004, 0.034, 5, s * 0.014), rrect(CX, CY, 0.03, 5, s * 0.016)], TRIM, lambda b, c: (c[0], c[1], s * 0.1 * b))
    # inside: foam with cut-outs, as far as one sees
    inner = rrect(CX - 0.006, CY - 0.006, 0.026, 5, s * 0.020)
    f = [m.v(p) for p in inner]
    m.faces.append((list(reversed(f)) if up else f, FELT))
    loft(m, [rrect(CX + 0.002, CY + 0.002, 0.032, 5, 0.0), rrect(CX - 0.006, CY - 0.006, 0.026, 5, s * 0.020)], TRIM, lambda b, c: (-c[0], -c[1], -s * 0.02))
    return m


def _case_front(m):
    """The handle and its two latches, at its front (-y)."""
    pipe(m, [(-0.075, -CY - 0.004, -0.014), (-0.072, -CY - 0.040, -0.014), (0.072, -CY - 0.040, -0.014), (0.075, -CY - 0.004, -0.014)], 0.011, TRIM, 8)
    for x in (-0.150, 0.150):
        box(m, (x - 0.022, -CY - 0.011, -0.034), (x + 0.022, -CY - 0.002, -0.004), TRIM)


def case():
    m = Mesh('trip_case')
    m.merge(_half(False))
    m.merge(_half(True))
    _case_front(m)
    for x in (-0.150, 0.150):
        box(m, (x - 0.018, -CY - 0.013, -0.006), (x + 0.018, -CY - 0.004, 0.030), TRIM)
    box(m, (-0.085, -0.060, CZ + 0.0045), (0.065, -0.012, CZ + 0.0062), TAPE)
    for x, w in ((-0.050, 0.012), (-0.026, 0.020), (0.004, 0.010), (0.026, 0.022)):
        box(m, (x - w / 2, -0.047, CZ + 0.0060), (x + w / 2, -0.026, CZ + 0.0068), PRINT)
    return m.transform(lambda p: (p[0], p[1], p[2] + CZ + 0.005))


def case_open():
    m = Mesh('trip_case_open')
    m.merge(_half(False))
    _case_front(m)
    lid = _half(True).transform(lambda p: (p[0], p[1] - CY, p[2])).transform(lambda p: rot_x(p, -math.radians(112))).transform(lambda p: (p[0], p[1] + CY, p[2]))
    m.merge(lid)
    return m.transform(lambda p: (p[0], p[1], p[2] + CZ + 0.005))


# ---------------------------------------------------------------------------------------------------------------
# a can of tyre sealant

CAN = tex_mat('bfish_sealant_can', TEX + 'sealant.color.png', 0.25, 0.35)
STEEL = mat('bfish_sealant_steel', '#a9adb0', 0.9, 0.3)
CAPM = mat('bfish_sealant_cap', '#22252a', 0.0, 0.55)
TUBE = mat('bfish_sealant_tube', '#c9cfcb', 0.0, 0.4)


def sealant():
    """A 400 ml spray can, 20 cm, with the clear hose that goes on a valve."""
    m, o = Mesh('camp_sealant'), (0.0, 0.0, 0.0)
    lathe(m, o, [(0.0, 0.0300), (0.004, 0.0325), (0.008, 0.0322)], STEEL, 24, axis='z', cap0=True)
    lathe(m, o, [(0.008, 0.0322), (0.152, 0.0322)], CAN, 24, axis='z')
    lathe(m, o, [(0.152, 0.0322), (0.155, 0.0318), (0.166, 0.022), (0.169, 0.0145)], STEEL, 24, axis='z', cap1=True)
    lathe(m, o, [(0.169, 0.0125), (0.182, 0.0125), (0.186, 0.0095)], CAPM, 14, axis='z', cap1=True)
    pipe(m, [(0.0, 0.010, 0.180), (0.0, 0.034, 0.184), (0.0, 0.043, 0.168), (0.0, 0.0405, 0.120), (0.004, 0.0385, 0.060), (0.010, 0.0385, 0.030)], 0.0032, TUBE, 6)
    lathe(m, (0.010, 0.0385, 0.016), [(0.0, 0.0050), (0.014, 0.0050)], STEEL, 8, axis='z', cap0=True, cap1=True)
    return m


# ---------------------------------------------------------------------------------------------------------------
# a car's parts catalogue; the tarpaulin a stand's parts lie on

COVER = tex_mat('bfish_catalogue', TEX + 'catalogue.color.png', 0.0, 0.55)
LEAVES = mat('bfish_catalogue_leaves', '#cfc4a6', 0.0, 0.95)
STAPLE = mat('bfish_catalogue_staple', '#8d8f90', 0.8, 0.4)
TARP = tex_mat('bfish_tarp', TEX + 'tarp.color.png', 0.0, 0.75)
BX, BY, BT = 0.105, 0.148, 0.0085          # m: half its sides (A4 a little cut), as thick as 90 leaves


def catalogue():
    """A stapled booklet lying on its back, read so often that its covers and corners don't lie flat any more: the fold on its left, its free edge lifted."""
    m, NX, NY = Mesh('camp_catalogue'), 10, 12

    def top(u, v):
        lift = 0.010 * max(0.0, u - 0.35) ** 2 / 0.42 + 0.012 * max(0.0, u - 0.62) * max(0.0, 0.35 - v) / 0.13 * 0.35
        return BT - 0.0030 * max(0.0, 1 - u / 0.12) ** 2 + lift

    def leaf(u, v):                                    # (the leaves under the cover, less lifted)
        return BT - 0.0010 - 0.0030 * max(0.0, 1 - u / 0.12) ** 2 + 0.55 * (top(u, v) - BT + 0.0030 * max(0.0, 1 - u / 0.12) ** 2)

    def sheet(z, uv, material, up, inset=0.0):
        ids = [[m.v((-BX + 2 * BX * i / NX * (1 - inset) + inset * 0.002, (-BY + 2 * BY * j / NY) * (1 - inset), z(i / NX, j / NY)), uv(i / NX, j / NY)) for i in range(NX + 1)] for j in range(NY + 1)]
        for j in range(NY):
            for i in range(NX):
                f = [ids[j][i], ids[j][i + 1], ids[j + 1][i + 1], ids[j + 1][i]]
                m.smooth.add(len(m.faces))
                m.faces.append((f if up else list(reversed(f)), material))
        return ids

    sheet(top, lambda u, v: (0.5 * u, v), COVER, True)
    sheet(lambda u, v: top(u, v) - 0.0004, lambda u, v: (0.97, 0.03), COVER, False)
    a = sheet(leaf, lambda u, v: (0.5, 0.5), LEAVES, True, 0.012)
    sheet(lambda u, v: 0.0, lambda u, v: (0.5 + 0.5 * (1 - u), v), COVER, False)
    b = [[m.v((m.verts[i][0], m.verts[i][1], 0.0004)) for i in row] for row in (a[0], a[-1])] + [[m.v((m.verts[r[k]][0], m.verts[r[k]][1], 0.0004)) for r in a] for k in (0, -1)]
    for low, high, out in ((b[0], a[0], (0, -1)), (b[1], a[-1], (0, 1)), (b[2], [r[0] for r in a], (-1, 0)), (b[3], [r[-1] for r in a], (1, 0))):
        for k in range(len(low) - 1):
            m.face([low[k], low[k + 1], high[k + 1], high[k]], COVER if out == (-1, 0) else LEAVES, away_from=(0, 0, BT / 2))
    for y in (-0.075, 0.075):
        box(m, (-BX - 0.0006, y - 0.0065, BT * 0.42), (-BX + 0.0004, y + 0.0065, BT * 0.52), STAPLE)
    return m


CARTON = tex_mat('bfish_carton', TEX + 'carton.color.png', 0.0, 0.9)


def carton():
    """A cardboard box as car parts come in, 1 m each way about its middle (parts.lua makes it as big as it's needed): its lid's print on the right half of the picture, its sides' on the left."""
    m, h = Mesh('trip_partbox'), 0.5
    def side(pts, u0, u1):
        m.faces.append(([m.v(p, uv) for p, uv in zip(pts, ((u0, 0.0), (u1, 0.0), (u1, 1.0), (u0, 1.0)))], CARTON))
    side([(-h, -h, -h), (h, -h, -h), (h, -h, h), (-h, -h, h)], 0.0, 0.5)
    side([(h, h, -h), (-h, h, -h), (-h, h, h), (h, h, h)], 0.0, 0.5)
    side([(h, -h, -h), (h, h, -h), (h, h, h), (h, -h, h)], 0.02, 0.36)
    side([(-h, h, -h), (-h, -h, -h), (-h, -h, h), (-h, h, h)], 0.02, 0.36)
    side([(-h, -h, h), (h, -h, h), (h, h, h), (-h, h, h)], 0.5, 1.0)
    side([(-h, h, -h), (h, h, -h), (h, -h, -h), (-h, -h, -h)], 0.02, 0.2)
    return m


def tarp():
    """A tarpaulin 3.4 x 1.5 m spread on the ground, its edges and the squares it was folded in standing up a finger's width."""
    m, NX, NY = Mesh('trip_tarp'), 34, 16
    X, Y = 1.70, 0.75

    def z(u, v):
        fold = max(math.exp(-((u * 4 % 1 - 0.5) / 0.05) ** 2), math.exp(-((v * 2 % 1 - 0.5) / 0.05) ** 2))
        edge = max(abs(u - 0.5), abs(v - 0.5)) * 2
        return 0.004 + 0.007 * fold + 0.013 * hash01(int(u * NX), int(v * NY), 5) * max(0.0, edge - 0.72) / 0.28
    ids = [[m.v((-X + 2 * X * i / NX, -Y + 2 * Y * j / NY + 0.02 * math.sin(i * 0.9) * (j in (0, NY)), z(i / NX, j / NY)), (i / NX, j / NY)) for i in range(NX + 1)] for j in range(NY + 1)]
    for j in range(NY):
        for i in range(NX):
            m.smooth.add(len(m.faces))
            m.faces.append(([ids[j][i], ids[j][i + 1], ids[j + 1][i + 1], ids[j + 1][i]], TARP))
    return m


ITEMS = {'sealant': {'mesh': sealant, 'mass': 0.6, 'title': 'Tyre sealant'}, 'catalogue': {'mesh': catalogue, 'mass': 0.3, 'title': 'Parts catalogue'},
         'partbox': {'mesh': carton, 'mass': 2.0, 'title': 'A part in its box'}}
EXTRA = {'trip_tarp': tarp, 'trip_box': lunchbox, 'trip_box_open': lunchbox_open, 'trip_case': case, 'trip_case_open': case_open,
         'trip_unit_lit': unit_lit, **{f'trip_unit{k}': (lambda k=k: unit(k)) for k in SHELL}, **{f'trip_unit{k}_head': (lambda k=k: unit_head(k)) for k in SHELL}}
