"""The hands you fish with: two work gloves (a knitted back, a rubber-dipped palm) and the flannel sleeves behind them. The
right one is closed round the rod's grip (its frame is the rod base's: shapes.py), the left one holds the reel's knob (its
frame's origin is the knob's middle, x along the knob). A sleeve's origin is the wrist; it runs back along -y to the elbow
(rig.lua aims it).

A glove is a solid made of round bones (tapering capsules) run together where they meet, its surface found on a grid
("surface nets"), then unrolled bone by bone for its texture: u runs round a bone, the palm's side at 0.5, v along it.

    .venv/Scripts/python.exe tools/assets/hands.py      # paints the textures; build.py writes the models
"""
import math
import os

import numpy as np

import shapes

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.normpath(os.path.join(HERE, '..', '..', 'mod', 'beamng_fishing', 'art', 'shapes', 'beamngFishing', 'hands'))
TEX = '/art/shapes/beamngFishing/hands/'
STEP = 0.0022               # m: the grid (finer: rounder, heavier)
TILE = 0.07                 # m of a bone a glove texture covers
SLEEVE = 0.34               # m from the wrist to where the sleeve ends (out of sight)

# a finger's (or the thumb's, or a palm bone's) joints, knuckle to tip, and the glove's radius at each
RIGHT = {
    # round the grip (its middle is the y axis, 15 mm thick): from the knuckles on the right, under it, up the left side
    'index': ([(0.034, 0.062, -0.016), (0.012, 0.064, -0.031), (-0.018, 0.063, -0.021), (-0.0255, 0.060, 0.002)],
              [0.0125, 0.0112, 0.0102, 0.0094]),
    'middle': ([(0.036, 0.040, -0.018), (0.012, 0.041, -0.034), (-0.020, 0.041, -0.023), (-0.027, 0.040, 0.002)],
               [0.0128, 0.0115, 0.0105, 0.0096]),
    'ring': ([(0.036, 0.003, -0.018), (0.012, 0.001, -0.034), (-0.020, 0.001, -0.023), (-0.027, 0.002, 0.001)],
             [0.0125, 0.0112, 0.0102, 0.0094]),
    'little': ([(0.034, -0.018, -0.014), (0.012, -0.020, -0.031), (-0.017, -0.019, -0.021), (-0.0245, -0.018, 0.000)],
               [0.0115, 0.0100, 0.0092, 0.0085]),
    'thumb': ([(0.034, 0.002, 0.024), (0.0225, 0.032, 0.0245), (0.0065, 0.054, 0.0262), (-0.0085, 0.073, 0.0238)],
              [0.0165, 0.0135, 0.0115, 0.0102]),
}
RIGHT_PALM = [((0.034, 0.062, -0.016), 0.0125, 0.0185), ((0.036, 0.040, -0.018), 0.0128, 0.0195),
              ((0.036, 0.022, -0.018), 0.0125, 0.0195), ((0.036, 0.003, -0.018), 0.0125, 0.0190),
              ((0.034, -0.018, -0.014), 0.0115, 0.0180)]
RIGHT_PAD = [((0.0295, 0.050, 0.000), (0.0300, -0.018, 0.006), 0.0138), ((0.0290, 0.036, 0.008), (0.0300, 0.008, 0.020), 0.0135)]
RIGHT_WRIST = (0.052, -0.026, 0.040)

LEFT = {
    # thumb and two fingers on the knob, the other two curled into the palm
    'index': ([(-0.066, 0.012, -0.012), (-0.041, 0.031, 0.006), (-0.017, 0.029, 0.008), (0.002, 0.0165, 0.001)],
              [0.0125, 0.0112, 0.0102, 0.0094]),
    'middle': ([(-0.068, 0.006, -0.032), (-0.045, 0.029, -0.017), (-0.021, 0.029, -0.014), (-0.002, 0.0155, -0.018)],
               [0.0128, 0.0115, 0.0105, 0.0096]),
    'ring': ([(-0.069, -0.003, -0.052), (-0.043, 0.017, -0.041), (-0.024, 0.004, -0.043), (-0.033, -0.012, -0.046)],
             [0.0125, 0.0112, 0.0102, 0.0094]),
    'little': ([(-0.068, -0.012, -0.069), (-0.047, 0.004, -0.060), (-0.031, -0.006, -0.061), (-0.039, -0.020, -0.062)],
               [0.0115, 0.0100, 0.0092, 0.0085]),
    'thumb': ([(-0.080, -0.032, -0.036), (-0.050, -0.035, -0.014), (-0.024, -0.027, 0.000), (-0.001, -0.0165, 0.002)],
              [0.0160, 0.0132, 0.0115, 0.0102]),
}
LEFT_PALM = [((-0.066, 0.012, -0.012), 0.0125, 0.0185), ((-0.068, 0.006, -0.032), 0.0128, 0.0195),
             ((-0.069, -0.003, -0.052), 0.0125, 0.0195), ((-0.068, -0.012, -0.069), 0.0115, 0.0180)]
LEFT_PAD = [((-0.062, -0.002, -0.022), (-0.074, -0.018, -0.052), 0.0150)]
LEFT_WRIST = (-0.122, -0.034, -0.066)


def _bones(fingers, palm, pad, wrist, inward):
    """[(a, b, radius at a, at b, group, how far along its chain a is, palm-side direction)]; inward: the palm's side at a
    point."""
    out = []
    for g, (pts, rs) in enumerate(fingers.values()):
        run = 0.0
        for k in range(len(pts) - 1):
            a, b = np.array(pts[k], float), np.array(pts[k + 1], float)
            out.append((a, b, rs[k], rs[k + 1], g, run, inward((a + b) / 2)))
            run += float(np.linalg.norm(b - a))
    w = np.array(wrist, float)
    n = len(palm)
    for k, (kn, r0, r1) in enumerate(palm):
        kn = np.array(kn, float)
        # (the palm's bones fan in to the wrist: its width there is half the knuckles')
        mid = np.mean([np.array(q[0], float) for q in palm], axis=0)
        end = w + (kn - mid) * 0.32
        out.append((kn, end, r0, r1 * 0.92, 10, 0.0, inward((kn + end) / 2)))
    for a, b, r in pad:                                     # (the cushions of the palm, against what it holds)
        a, b = np.array(a, float), np.array(b, float)
        out.append((a, b, r, r, 10, 0.0, inward((a + b) / 2)))
    return out


def _segment(p, a, b):
    """For points p: how far along a-b (0..1) the nearest place is, and the distance to it."""
    ab = b - a
    t = np.clip(((p - a) @ ab) / max(1e-12, float(ab @ ab)), 0, 1)
    d = np.linalg.norm(p - (a + t[..., None] * ab), axis=-1)
    return t, d


def _smin(a, b, k):
    h = np.clip(0.5 + 0.5 * (b - a) / k, 0, 1)
    return b * (1 - h) + a * h - k * h * (1 - h)


def _field(p, bones):
    """The glove's signed distance at p: each finger smooth in itself, the fingers close but apart, the palm run together
    with them at the knuckles."""
    groups = {}
    for a, b, r0, r1, g, _, _ in bones:
        t, d = _segment(p, a, b)
        d = d - (r0 + (r1 - r0) * t)
        groups[g] = d if g not in groups else _smin(groups[g], d, 0.012 if g == 10 else 0.004)
    out = groups.pop(10)
    for g, d in groups.items():
        out = _smin(out, d, 0.013 if g == 4 else 0.0065)
    return out


def _surface(bones):
    pts = np.array([q for b in bones for q in (b[0], b[1])])
    return surface(lambda p: _field(p, bones), pts.min(axis=0) - 0.028, pts.max(axis=0) + 0.028, STEP)


def surface(field, lo, hi, step):
    """The zero surface of field (points -> signed distances) in the box lo-hi: a vertex in every cell it passes through (the
    mean of the crossings on its edges), a quad for every grid edge it crosses. -> vertices (n, 3), quads (m, 4), turned
    outward."""
    lo, hi = np.array(lo, float), np.array(hi, float)
    n = np.ceil((hi - lo) / step).astype(int) + 1
    ax = [lo[i] + step * np.arange(n[i]) for i in range(3)]
    grid = np.stack(np.meshgrid(*ax, indexing='ij'), axis=-1)
    f = field(grid)
    inside = f < 0
    cells = n - 1
    total, count = np.zeros((*cells, 3)), np.zeros(cells)
    corner = [(i, j, k) for i in (0, 1) for j in (0, 1) for k in (0, 1)]
    for c0 in corner:
        for axis in range(3):
            if c0[axis]:
                continue
            c1 = list(c0)
            c1[axis] = 1
            s0 = tuple(slice(c0[i], c0[i] + cells[i]) for i in range(3))
            s1 = tuple(slice(c1[i], c1[i] + cells[i]) for i in range(3))
            cross = inside[s0] != inside[s1]
            t = np.where(cross, f[s0] / np.where(cross, f[s0] - f[s1], 1), 0)
            q = grid[s0] + (grid[s1] - grid[s0]) * t[..., None]
            total += np.where(cross[..., None], q, 0)
            count += cross
    used = count > 0
    index = -np.ones(cells, int)
    index[used] = np.arange(used.sum())
    verts = total[used] / count[used][:, None]
    quads = []
    for axis in range(3):
        u, w = (axis + 1) % 3, (axis + 2) % 3
        s0 = [slice(1, cells[i]) for i in range(3)]
        s0[axis] = slice(0, cells[axis])
        s1 = list(s0)
        s1[axis] = slice(1, cells[axis] + 1)
        a, b = inside[tuple(s0)], inside[tuple(s1)]
        at = np.argwhere(a != b)
        for ijk in at:
            base = ijk.copy()
            base[u] += 1
            base[w] += 1
            ring = []
            for du, dw in ((0, 0), (-1, 0), (-1, -1), (0, -1)):
                c = base.copy()
                c[u] += du
                c[w] += dw
                ring.append(index[tuple(c)])
            out = a[tuple(ijk)]
            quads.append(ring if out else ring[::-1])
    return verts, np.array(quads)


def _glove(name, fingers, palm, pad, wrist, inward, materials):
    bones = _bones(fingers, palm, pad, wrist, inward)
    verts, quads = _surface(bones)
    # each face unrolled on the bone it is nearest to; a vertex is copied for each bone (and each side of the seam) it is
    # used on, shading as one
    mid = verts[quads].mean(axis=1)
    gaps = []
    for a, b, r0, r1, _, _, _ in bones:
        t, d = _segment(mid, a, b)
        gaps.append(d - (r0 + (r1 - r0) * t))
    nearest = np.argmin(np.array(gaps), axis=0)
    m = shapes.Mesh(name)
    copies, first = {}, {}

    def around(p, bone):
        a, b, _, _, _, run, face = bone
        d = b - a
        ln = float(np.linalg.norm(d))
        d = d / ln
        n = face - d * float(face @ d)
        n = n / max(1e-9, float(np.linalg.norm(n)))
        side = np.cross(d, n)
        o = p - a
        return math.atan2(float(o @ side), float(o @ n)) / (2 * math.pi), (run + float(o @ d)) / TILE

    for q, bi in zip(quads, nearest):
        bone = bones[bi]
        uc, _ = around(verts[q].mean(axis=0), bone)
        ids = []
        for vi in q:
            u, v = around(verts[vi], bone)
            u += round(uc - u)                              # (the same side of the seam as the face's middle)
            key = (int(vi), int(bi), round(u * 64))
            if key not in copies:
                copies[key] = m.v(verts[vi], (u + 0.5, v))
                if vi in first:
                    m.alias[copies[key]] = first[vi]
                else:
                    first[vi] = copies[key]
            ids.append(copies[key])
        m.smooth.add(len(m.faces))
        m.faces.append((ids, materials['glove']))
    return m


def materials():
    out = {'glove': shapes.tex_mat('bfish_hand_glove', TEX + 'glove.color.png', 0.0, 0.8),
           'sleeve': shapes.tex_mat('bfish_hand_sleeve', TEX + 'sleeve.color.png', 0.0, 0.92),
           'inside': shapes.mat('bfish_hand_inside', '#141012', rough=1.0),
           'button': shapes.mat('bfish_hand_button', '#d8cdb0', rough=0.4)}
    shapes.NORMALS['bfish_hand_glove'] = TEX + 'glove.normal.png'
    shapes.NORMALS['bfish_hand_sleeve'] = TEX + 'sleeve.normal.png'
    return out


def sleeve(M):
    """A flannel sleeve: its buttoned cuff round the wrist, then folds up the forearm."""
    m = shapes.Mesh('sleeve')
    rings = [(0.012, 0.0335), (0.010, 0.0365), (0.002, 0.0375), (-0.040, 0.0390), (-0.046, 0.0385), (-0.048, 0.0405)]
    for k in range(1, 25):
        y = -0.048 - (SLEEVE - 0.048) * k / 24
        rings.append((y, 0.0425 + 0.016 * k / 24))
    sides = 40
    ids = []
    for j, (y, r) in enumerate(rings):
        ring = []
        for k in range(sides + 1):
            a = 2 * math.pi * (k % sides) / sides
            deep = 0.0 if y > -0.05 else min(1.0, (-0.05 - y) / 0.05)
            # the folds: creases running round it, a little askew, deeper toward the elbow's bend
            fold = (math.sin(y * 150 + 1.6 * math.sin(a + 0.6)) * 0.55 + math.sin(y * 87 - 2.1 * math.sin(a * 2 - 0.4)) * 0.45)
            rr = r + deep * (0.0030 * fold - 0.0012) + 0.0006 * math.sin(a * 5 + y * 60)
            ring.append(m.v((rr * math.cos(a), y, rr * math.sin(a)), (k / sides, y / 0.26)))
        m.alias[ring[sides]] = ring[0]
        ids.append(ring)
    for j in range(len(ids) - 1):
        c = (0, (rings[j][0] + rings[j + 1][0]) / 2, 0)
        for k in range(sides):
            m.face([ids[j][k], ids[j][k + 1], ids[j + 1][k + 1], ids[j + 1][k]], M['sleeve'], away_from=c, smooth=True)
    inner = [m.v((0.0335 * math.cos(2 * math.pi * k / sides), 0.0118, 0.0335 * math.sin(2 * math.pi * k / sides)))
             for k in range(sides)]
    back = [m.v((0.026 * math.cos(2 * math.pi * k / sides), -0.02, 0.026 * math.sin(2 * math.pi * k / sides)))
            for k in range(sides)]
    for k in range(sides):
        k2 = (k + 1) % sides
        m.face([inner[k], inner[k2], back[k2], back[k]], M['inside'], smooth=True)
        m.faces.append((list(reversed(m.faces[-1][0])), M['inside']))
    a = math.radians(62)
    shapes.sphere(m, (0.0385 * math.cos(a), -0.018, 0.0385 * math.sin(a)), 0.0058, M['button'], rings=5, segs=12,
                  squash=(0.55, 1.0, 0.55))
    return m


def meshes():
    M = materials()

    def right_in(p):                                        # (the palm faces the grip it holds)
        return np.array([0.0, p[1], 0.004]) - p

    middle = np.array([-0.036, 0.000, -0.026])

    def left_in(p):
        return middle - p
    return {'hand_right': _glove('hand_right', RIGHT, RIGHT_PALM, RIGHT_PAD, RIGHT_WRIST, right_in, M),
            'hand_left': _glove('hand_left', LEFT, LEFT_PALM, LEFT_PAD, LEFT_WRIST, left_in, M),
            'hand_sleeve': sleeve(M)}


# ---------------------------------------------------------------------------------------------------------------
# the textures

def _noise(n, cells, seed):
    """Smooth noise 0..1 on an n x n tile, cells across."""
    g = np.random.default_rng(seed).random((cells, cells))
    x = np.arange(n) * cells / n
    i, f = np.floor(x).astype(int), x - np.floor(x)
    f = f * f * (3 - 2 * f)
    i1 = (i + 1) % cells
    a = g[np.ix_(i, i)] * (1 - f)[None] + g[np.ix_(i, i1)] * f[None]
    b = g[np.ix_(i1, i)] * (1 - f)[None] + g[np.ix_(i1, i1)] * f[None]
    return a * (1 - f)[:, None] + b * f[:, None]


def _normal(height, strength):
    dx = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) * strength
    dy = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) * strength
    n = np.stack([-dx, dy, np.ones_like(height)], axis=-1)
    return n / np.linalg.norm(n, axis=-1, keepdims=True) * 0.5 + 0.5


def _col(h):
    return np.array(shapes.rgb(h))


def paint():
    from PIL import Image
    os.makedirs(OUT, exist_ok=True)

    def save(a, name):
        Image.fromarray((np.clip(a, 0, 1) * 255 + 0.5).astype('uint8')).save(os.path.join(OUT, name))
    n = 512
    y, x = np.mgrid[0:n, 0:n] / n
    # the glove: a charcoal knit, its palm dipped in rubber (worn, dirty at the edge of the dip)
    dip = 0.27 + 0.05 * (_noise(n, 5, 3) - 0.5) + 0.02 * (_noise(n, 17, 4) - 0.5)
    rubber = np.clip((dip - np.abs(x - 0.5)) / 0.012 + 0.5, 0, 1)
    ribs, rows = 34, 40
    v_stitch = np.abs(((x * ribs) % 1) - 0.5) * 2                          # (each stitch a small V)
    knit = 0.5 + 0.5 * np.cos(2 * np.pi * (y * rows + 0.55 * v_stitch))
    knit *= 0.55 + 0.45 * np.sin(np.pi * ((x * ribs) % 1))
    crinkle = np.abs(_noise(n, 48, 7) - 0.5) + 0.6 * np.abs(_noise(n, 96, 8) - 0.5)
    fibre = _noise(n, 128, 5)
    k_col = _col('#4a4e52') * (0.50 + 0.62 * knit + 0.16 * (fibre - 0.5))[..., None]
    wear = np.clip((_noise(n, 9, 11) - 0.55) * 3, 0, 1) * 0.35
    r_col = _col('#b4501c') * (0.74 + 0.95 * crinkle)[..., None]
    r_col = r_col * (1 - wear)[..., None] + _col('#5a3a28') * wear[..., None]
    edge = np.exp(-((dip - np.abs(x - 0.5)) / 0.014) ** 2)
    c = k_col * (1 - rubber)[..., None] + r_col * rubber[..., None]
    save(c * (1 - 0.35 * edge)[..., None], 'glove.color.png')
    save(_normal(knit * 0.9 * (1 - rubber) + (0.8 + crinkle * 1.1) * rubber, 1.7), 'glove.normal.png')
    # the sleeve: a buffalo-check flannel, brushed
    def band(t):                                                           # (three checks round it)
        k = (t * 3) % 1
        return np.clip((0.25 - np.abs(k - 0.5)) * 60 + 0.5, 0, 1)
    warp, weft = band(x), band(y)
    twill = 0.5 + 0.5 * np.sin(2 * np.pi * (x + y) * 96)
    soft = _noise(n, 40, 21) * 0.5 + _noise(n, 128, 22) * 0.5
    dark = (warp + weft) / 2
    c = _col('#8c2320') * (1 - dark)[..., None] + _col('#16110f') * dark[..., None]
    fine = np.clip(1 - np.abs(((x * 3 + 0.5) % 1) - 0.5) * 70, 0, 1) + np.clip(1 - np.abs(((y * 3 + 0.5) % 1) - 0.5) * 70, 0, 1)
    c = c * (0.78 + 0.22 * twill + 0.26 * (soft - 0.5))[..., None] + _col('#c9a24a') * (0.28 * np.clip(fine, 0, 1))[..., None]
    save(c, 'sleeve.color.png')
    save(_normal(twill * 0.5 + soft * 0.9, 1.1), 'sleeve.normal.png')
    print('gloves and sleeves painted ->', OUT)


if __name__ == '__main__':
    paint()
