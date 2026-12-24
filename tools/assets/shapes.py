"""The mod's low-poly models, built in code: fish (one generator, a parameter set per species), the rods (base with the
reel, three blank segments, the crank), the float, the splash, junk, props for the UI icons (baits, cooler), and the
fish buyer's stall the markets stand at (market_stall).

Plain Python (no Blender): build.py writes them as Collada for the game and, inside Blender, renders the icons.
Conventions: metres, Z up. A fish points along +Y with its mouth at the origin (it hangs from the hook there) and is
1 m long (the game scales it to the fish's length). A rod part's origin is where it joins the part before it: the
base's at the reel seat (the hand), a segment's at its butt, the crank's at its axle; the rod points along +Y.
"""
import math

# ---------------------------------------------------------------------------------------------------------------
# materials: name -> (r, g, b, a) in sRGB 0..1, metallic, roughness


def rgb(h):
    h = h.lstrip('#')
    return tuple(int(h[i:i + 2], 16) / 255 for i in (0, 2, 4))


MATERIALS = {}
MAPS = {}                   # material -> its colour texture (a game path): painted skins (fish_textures.py, rod_textures.py)
NORMALS = {}                # material -> its normal map (the gloves, the sleeves: hands.py)
FISH_TEX = '/art/shapes/beamngFishing/fish/'
ROD_TEX = '/art/shapes/beamngFishing/rod/'


def mat(name, color, metallic=0.0, rough=0.7, alpha=1.0):
    c = rgb(color) if isinstance(color, str) else color
    MATERIALS[name] = (c[0], c[1], c[2], alpha, metallic, rough)
    return name


def tex_mat(name, path, metallic=0.0, rough=0.5):
    """A material coloured by a texture (white otherwise)."""
    MATERIALS[name] = (1.0, 1.0, 1.0, 1.0, metallic, rough)
    MAPS[name] = path
    return name


EYE_WHITE = mat('bfish_eye_white', '#f4f1e8', rough=0.3)
EYE_BLACK = mat('bfish_eye_black', '#111114', rough=0.15)
EYE_IRIS = mat('bfish_eye_iris', '#c9ab62', 0.3, 0.25)
GOLD = {'back': mat('bfish_gold_back', '#c98a12', 1.0, 0.25), 'side': mat('bfish_gold_side', '#f2c230', 1.0, 0.2),
        'belly': mat('bfish_gold_belly', '#ffe27a', 1.0, 0.2), 'fin': mat('bfish_gold_fin', '#e0a020', 1.0, 0.3),
        'pattern': mat('bfish_gold_pattern', '#a86a08', 1.0, 0.3)}
FOAM = mat('bfish_foam', '#cfe3ea', rough=1.0, alpha=0.32)   # (bright white glowed under the game's sun)


class Mesh:
    """Vertices [(x, y, z)] with their UVs (uvs, the same order: (0.5, 0.5) where nothing is painted), faces
    [([i, ...], material)] (convex polygons, counter-clockwise seen from outside); smooth: the faces shaded smooth (by
    index; the rest flat: the low-poly look)."""

    def __init__(self, name):
        self.name, self.verts, self.faces, self.uvs, self.smooth = name, [], [], [], set()
        self.alias = {}             # vertex -> the vertex it shades as (a seam's copy: smooth across it)

    def v(self, p, uv=(0.5, 0.5)):
        self.verts.append(tuple(float(c) for c in p))
        self.uvs.append((float(uv[0]), float(uv[1])))
        return len(self.verts) - 1

    def face(self, idx, material, away_from=None, smooth=False):
        """A face; with away_from (a point inside the solid), turned so its normal points away from it."""
        if away_from is not None:
            n = normal([self.verts[i] for i in idx])
            c = centre([self.verts[i] for i in idx])
            if dot(n, sub(c, away_from)) < 0:
                idx = list(reversed(idx))
        if smooth:
            self.smooth.add(len(self.faces))
        self.faces.append((list(idx), material))

    def both(self, idx, material):
        """A flat face seen from both sides (fins, blades)."""
        self.faces.append((list(idx), material))
        self.faces.append((list(reversed(idx)), material))

    def merge(self, other, at=(0, 0, 0)):
        base, fbase = len(self.verts), len(self.faces)
        for p in other.verts:
            self.verts.append(add(p, at))
        self.uvs.extend(other.uvs or [(0.5, 0.5)] * len(other.verts))
        for idx, m in other.faces:
            self.faces.append(([i + base for i in idx], m))
        self.smooth.update(fbase + i for i in other.smooth)
        self.alias.update({base + a: base + b for a, b in other.alias.items()})
        return self

    def transform(self, fn):
        self.verts = [fn(p) for p in self.verts]
        return self

    def remap(self, table):
        out = Mesh(self.name)
        out.verts = list(self.verts)
        out.uvs = list(self.uvs)
        out.smooth = set(self.smooth)
        out.alias = dict(self.alias)
        out.faces = [(idx, table.get(m, m)) for idx, m in self.faces]
        return out

    def bounds(self):
        xs, ys, zs = zip(*self.verts)
        return (min(xs), min(ys), min(zs)), (max(xs), max(ys), max(zs))


def add(a, b): return (a[0] + b[0], a[1] + b[1], a[2] + b[2])
def sub(a, b): return (a[0] - b[0], a[1] - b[1], a[2] - b[2])
def dot(a, b): return a[0] * b[0] + a[1] * b[1] + a[2] * b[2]


def normal(ps):
    """Newell's normal of a polygon (unit, or zero)."""
    nx = ny = nz = 0.0
    for i, a in enumerate(ps):
        b = ps[(i + 1) % len(ps)]
        nx += (a[1] - b[1]) * (a[2] + b[2])
        ny += (a[2] - b[2]) * (a[0] + b[0])
        nz += (a[0] - b[0]) * (a[1] + b[1])
    ln = math.sqrt(nx * nx + ny * ny + nz * nz)
    return (nx / ln, ny / ln, nz / ln) if ln > 1e-12 else (0.0, 0.0, 0.0)


def centre(ps):
    n = len(ps)
    return (sum(p[0] for p in ps) / n, sum(p[1] for p in ps) / n, sum(p[2] for p in ps) / n)


def rot_y(p, a):
    c, s = math.cos(a), math.sin(a)
    return (p[0] * c + p[2] * s, p[1], -p[0] * s + p[2] * c)


def rot_x(p, a):
    c, s = math.cos(a), math.sin(a)
    return (p[0], p[1] * c - p[2] * s, p[1] * s + p[2] * c)


def rot_z(p, a):
    c, s = math.cos(a), math.sin(a)
    return (p[0] * c - p[1] * s, p[0] * s + p[1] * c, p[2])


def hash01(*k):
    """A stable pseudo-random number in [0, 1) for integer keys (patterns that look the same every build)."""
    h = 2166136261
    for x in k:
        h = ((h ^ (int(x) & 0xffffffff)) * 16777619) & 0xffffffff
    h ^= h >> 13
    h = (h * 1274126177) & 0xffffffff
    return (h & 0xffffff) / float(0x1000000)


# ---------------------------------------------------------------------------------------------------------------
# solids


def _axis_frame(axis):
    """(along, u, w): the axis and two directions across it, for 'x', 'y' or 'z'."""
    return {'y': ((0, 1, 0), (1, 0, 0), (0, 0, 1)), 'x': ((1, 0, 0), (0, 1, 0), (0, 0, 1)),
            'z': ((0, 0, 1), (1, 0, 0), (0, 1, 0))}[axis]


def lathe(m, at, profile, material, sides=16, axis='y', vtile=None, cap0=False, cap1=False, smooth=True):
    """A solid of revolution round an axis through at: profile [(t, r)] (t along the axis, r its radius there), smooth;
    UVs u round it, v along it (vtile: metres a texture repeat; None: 0 .. 1 over its length)."""
    a, u, w = _axis_frame(axis)
    t0, t1 = profile[0][0], profile[-1][0]
    rings = []
    for t, r in profile:
        v = (t - t0) / vtile if vtile else ((t - t0) / (t1 - t0) if t1 != t0 else 0)
        ring = []
        for k in range(sides + 1):
            ang = 2 * math.pi * k / sides
            c, s_ = math.cos(ang) * r, math.sin(ang) * r
            p = tuple(at[i] + a[i] * t + u[i] * c + w[i] * s_ for i in range(3))
            ring.append(m.v(p, (k / sides, v)))
        m.alias[ring[sides]] = ring[0]
        rings.append(ring)
    for j in range(len(rings) - 1):
        tm = (profile[j][0] + profile[j + 1][0]) / 2
        mid = tuple(at[i] + a[i] * tm for i in range(3))
        for k in range(sides):
            f = [rings[j][k], rings[j][k + 1], rings[j + 1][k + 1], rings[j + 1][k]]
            if profile[j][1] < 1e-9:
                f = [rings[j][k], rings[j + 1][k + 1], rings[j + 1][k]]
            elif profile[j + 1][1] < 1e-9:
                f = [rings[j][k], rings[j][k + 1], rings[j + 1][k]]
            m.face(f, material, away_from=mid, smooth=smooth)
    for end, ring, (t, r) in ((cap0, rings[0], profile[0]), (cap1, rings[-1], profile[-1])):
        if end and r > 1e-9:
            inner = tuple(at[i] + a[i] * (t + (0.001 if ring is rings[0] else -0.001)) for i in range(3))
            m.face(list(ring[:sides]), material, away_from=inner)


def pipe(m, pts, r, material, sides=8, closed=False):
    """A round wire along a polyline (pts), smooth: a bail, a guide's legs, its ring (closed)."""
    n = len(pts)

    def norm(v):
        ln = math.sqrt(dot(v, v)) or 1.0
        return (v[0] / ln, v[1] / ln, v[2] / ln)

    def cross(a, b):
        return (a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0])

    rings = []
    for i, p in enumerate(pts):
        prev = pts[i - 1] if (i > 0 or closed) else p
        nxt = pts[(i + 1) % n] if (i < n - 1 or closed) else p
        t = norm(sub(nxt, prev))
        ref = (0, 0, 1) if abs(t[2]) < 0.9 else (1, 0, 0)
        e1 = norm(cross(t, ref))
        e2 = cross(t, e1)
        ring = []
        for k in range(sides):
            ang = 2 * math.pi * k / sides
            ring.append(m.v(tuple(p[j] + r * (math.cos(ang) * e1[j] + math.sin(ang) * e2[j]) for j in range(3))))
        rings.append(ring)
    segs = n if closed else n - 1
    for i in range(segs):
        a_, b_ = rings[i], rings[(i + 1) % n]
        mid = centre([pts[i], pts[(i + 1) % n]])
        for k in range(sides):
            k2 = (k + 1) % sides
            m.face([a_[k], a_[k2], b_[k2], b_[k]], material, away_from=mid, smooth=True)


def torus(m, c, R, r, material, axis='y', seg=14, sides=6):
    """A ring of wire round an axis through c (a rod's guide, facing along the line)."""
    a, u, w = _axis_frame(axis)
    pts = [tuple(c[i] + R * (math.cos(2 * math.pi * k / seg) * u[i] + math.sin(2 * math.pi * k / seg) * w[i])
                 for i in range(3)) for k in range(seg)]
    pipe(m, pts, r, material, sides, closed=True)


def sphere(m, c, r, material, rings=5, segs=10, squash=(1.0, 1.0, 1.0)):
    """A smooth ball at c (radius r; squash: per axis)."""
    top = m.v(add(c, (0, 0, r * squash[2])))
    bot = m.v(add(c, (0, 0, -r * squash[2])))
    ids = []
    for i in range(1, rings):
        a = math.pi * i / rings
        ring = []
        for k in range(segs):
            b = 2 * math.pi * k / segs
            ring.append(m.v(add(c, (r * math.sin(a) * math.cos(b) * squash[0], r * math.sin(a) * math.sin(b) * squash[1],
                                    r * math.cos(a) * squash[2]))))
        ids.append(ring)
    for k in range(segs):
        k2 = (k + 1) % segs
        m.face([top, ids[0][k], ids[0][k2]], material, away_from=c, smooth=True)
        m.face([bot, ids[-1][k2], ids[-1][k]], material, away_from=c, smooth=True)
        for i in range(len(ids) - 1):
            m.face([ids[i][k], ids[i + 1][k], ids[i + 1][k2], ids[i][k2]], material, away_from=c, smooth=True)


def octa(m, c, r, material, squash=1.0):
    """A low-poly bead (octahedron) at c."""
    pts = [m.v(add(c, d)) for d in ((r, 0, 0), (-r, 0, 0), (0, r, 0), (0, -r, 0), (0, 0, r * squash), (0, 0, -r * squash))]
    for a in (0, 1):
        for b in (2, 3):
            for z in (4, 5):
                m.face([pts[a], pts[b], pts[z]], material, away_from=c)


def tube(m, p0, p1, r0, r1, sides, material, cap0=True, cap1=True, axis='y'):
    """A tapered prism from p0 to p1 along one axis ('x', 'y' or 'z')."""
    rings = []
    for p, r in ((p0, r0), (p1, r1)):
        ring = []
        for k in range(sides):
            a = 2 * math.pi * (k + 0.5) / sides
            u, w = r * math.cos(a), r * math.sin(a)
            off = {'y': (u, 0, w), 'x': (0, u, w), 'z': (u, w, 0)}[axis]
            ring.append(m.v(add(p, off)))
        rings.append(ring)
    mid = centre([p0, p1])
    for k in range(sides):
        k2 = (k + 1) % sides
        m.face([rings[0][k], rings[0][k2], rings[1][k2], rings[1][k]], material, away_from=mid)
    if cap0:
        m.face(list(rings[0]), material, away_from=mid)
    if cap1:
        m.face(list(rings[1]), material, away_from=mid)
    return rings


def box(m, lo, hi, material):
    x0, y0, z0 = lo
    x1, y1, z1 = hi
    p = [m.v(q) for q in ((x0, y0, z0), (x1, y0, z0), (x1, y1, z0), (x0, y1, z0),
                          (x0, y0, z1), (x1, y0, z1), (x1, y1, z1), (x0, y1, z1))]
    c = centre([lo, hi])
    for f in ((0, 1, 2, 3), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)):
        m.face([p[i] for i in f], material, away_from=c)


def ring(m, c, r_in, r_out, sides, material, z=0.0, plane='xy'):
    """A flat annulus (the ripple), seen from both sides."""
    for k in range(sides):
        a0, a1 = 2 * math.pi * k / sides, 2 * math.pi * (k + 1) / sides
        pts = []
        for r, a in ((r_in, a0), (r_out, a0), (r_out, a1), (r_in, a1)):
            u, w = r * math.cos(a), r * math.sin(a)
            pts.append(m.v(add(c, {'xy': (u, w, z), 'xz': (u, z, w), 'yz': (z, u, w)}[plane])))
        m.both(pts, material)


# ---------------------------------------------------------------------------------------------------------------
# fish

# Per species: length (m at the typical weight: the game's scale), shape and colours.
#   H, W: the body's height and width (fractions of the length); tp: where it is deepest (0 nose .. 1 tail);
#   snout: 0.5 blunt .. 1.4 pointed; ped: the tail stalk's height (fraction of the deepest); hump: the back's arch;
#   tail: 'fork' | 'round' | 'square' | 'none'; tailH: the tail fin's half height (fraction of the length);
#   dorsal / anal: [(t0, t1, height)], spiky: the first dorsal in spines; eye: the eye's radius;
#   colors: back, side, belly, fin, pattern; pattern: 'bars' | 'spots' | 'stripe' | 'mottled' | 'waves' |
#   'band' | 'lines'; flat: a flatfish (lies on its side, both eyes up); barbels: n; beak: a long thin jaw.
FISH = {
    'roach':    dict(L=0.22, H=0.27, W=0.11, colors=('#4c5a48', '#c9ced0', '#f2f0ea', '#d8432c', '#4c5a48'),
                     dorsal=[(0.38, 0.55, 0.11)], anal=[(0.62, 0.74, 0.07)]),
    'perch':    dict(L=0.25, H=0.30, W=0.13, colors=('#3f5a2a', '#8fae4a', '#e8e6c8', '#e2531f', '#2b3820'),
                     pattern='bars', spiky=True, dorsal=[(0.25, 0.48, 0.13), (0.52, 0.66, 0.09)],
                     anal=[(0.64, 0.74, 0.07)], eye=0.032),
    'bream':    dict(L=0.40, H=0.42, W=0.10, colors=('#3e3a26', '#a8894a', '#d9c99a', '#4a4232', '#3e3a26'),
                     tp=0.42, dorsal=[(0.42, 0.55, 0.12)], anal=[(0.50, 0.80, 0.08)], hump=0.08),
    'tench':    dict(L=0.40, H=0.26, W=0.15, colors=('#2b3a1e', '#5c7a34', '#b9b46a', '#2f3d22', '#2b3a1e'),
                     tail='square', snout=0.6, dorsal=[(0.42, 0.56, 0.10)], anal=[(0.62, 0.74, 0.07)],
                     eye=0.018),
    'carp':     dict(L=0.55, H=0.33, W=0.15, colors=('#5a4a22', '#c4972f', '#efd98a', '#8c5a2a', '#7a5f22'),
                     pattern='lines', dorsal=[(0.30, 0.66, 0.10)], anal=[(0.66, 0.76, 0.07)], barbels=2,
                     hump=0.06),
    'pike':     dict(L=0.70, H=0.17, W=0.11, colors=('#2f4422', '#6f8a3a', '#e6e1bf', '#7a6a2a', '#d7d79a'),
                     pattern='spots', snout=1.4, tp=0.55, dorsal=[(0.70, 0.80, 0.08)], anal=[(0.70, 0.80, 0.07)],
                     eye=0.022, beak=0.05),
    'zander':   dict(L=0.55, H=0.20, W=0.11, colors=('#4a5a50', '#a9b3a2', '#eceee4', '#6a7262', '#3a443c'),
                     pattern='bars', spiky=True, snout=1.1, dorsal=[(0.25, 0.45, 0.10), (0.48, 0.66, 0.08)],
                     anal=[(0.64, 0.75, 0.06)], eye=0.03),
    'rtrout':   dict(L=0.40, H=0.25, W=0.12, colors=('#4a5a32', '#b9bdb0', '#f1ece6', '#8a8a70', '#d9607a'),
                     pattern='stripe', dorsal=[(0.38, 0.52, 0.09)], anal=[(0.64, 0.74, 0.07)]),
    'btrout':   dict(L=0.35, H=0.25, W=0.12, colors=('#4a3a1e', '#a8873e', '#f0d880', '#7a5a2a', '#b2301e'),
                     pattern='spots', dorsal=[(0.38, 0.52, 0.09)], anal=[(0.64, 0.74, 0.07)]),
    'chub':     dict(L=0.40, H=0.25, W=0.16, colors=('#3b3f30', '#b8b49a', '#ecebdf', '#b55a3a', '#5b5a48'),
                     pattern='lines', snout=0.7, dorsal=[(0.42, 0.54, 0.10)], anal=[(0.64, 0.74, 0.08)]),
    'grayling': dict(L=0.35, H=0.25, W=0.11, colors=('#3e4550', '#9aa3ad', '#e4e6ea', '#7a3a6a', '#3e4550'),
                     pattern='spots', dorsal=[(0.25, 0.58, 0.20)], anal=[(0.64, 0.74, 0.07)]),
    'salmon':   dict(L=0.75, H=0.24, W=0.12, colors=('#3a4f66', '#c9d1d6', '#f4f4f2', '#55606a', '#1e2228'),
                     pattern='spots', dorsal=[(0.38, 0.50, 0.08)], anal=[(0.66, 0.76, 0.06)], tail='square'),
    'wels':     dict(L=1.30, H=0.16, W=0.17, colors=('#2a2a24', '#5a5646', '#c8c4b0', '#3a382e', '#1c1c18'),
                     pattern='mottled', tail='round', snout=0.5, tp=0.2, ped=0.45, dorsal=[(0.30, 0.36, 0.04)],
                     anal=[(0.40, 0.92, 0.06)], barbels=2, eye=0.010),
    'mackerel': dict(L=0.32, H=0.20, W=0.12, colors=('#1f6b6b', '#c4d3d8', '#f6f6f2', '#5a6a70', '#10282c'),
                     pattern='waves', snout=1.1, dorsal=[(0.30, 0.42, 0.08), (0.55, 0.62, 0.05)],
                     anal=[(0.58, 0.66, 0.05)], tailH=0.13),
    'garfish':  dict(L=0.65, H=0.08, W=0.07, colors=('#1f5a4a', '#b8cfc8', '#eef3ef', '#3a5a50', '#1f5a4a'),
                     snout=1.4, tp=0.5, ped=0.4, dorsal=[(0.74, 0.84, 0.04)], anal=[(0.70, 0.82, 0.04)],
                     beak=0.18, eye=0.014, tailH=0.07),
    'mullet':   dict(L=0.45, H=0.24, W=0.14, colors=('#3c4a58', '#a6b0b8', '#eef0f0', '#5a6670', '#5a6670'),
                     pattern='lines', snout=0.55, dorsal=[(0.32, 0.40, 0.08), (0.56, 0.64, 0.07)],
                     anal=[(0.60, 0.70, 0.06)]),
    'flounder': dict(L=0.30, H=0.48, W=0.06, colors=('#6a5032', '#8a6a42', '#efe8d8', '#7a5a38', '#d8762a'),
                     pattern='spots', flat=True, tp=0.45, tail='round', ped=0.3, dorsal=[(0.10, 0.84, 0.07)],
                     anal=[(0.28, 0.84, 0.07)], eye=0.022),
    'bass':     dict(L=0.45, H=0.27, W=0.13, colors=('#3e4a56', '#b6bec6', '#f0f2f2', '#6a7480', '#3e4a56'),
                     spiky=True, dorsal=[(0.28, 0.44, 0.10), (0.48, 0.64, 0.08)], anal=[(0.62, 0.74, 0.07)]),
    'bream_s':  dict(L=0.35, H=0.38, W=0.11, colors=('#5a6a78', '#c6ced6', '#f4f4f4', '#6a7480', '#e2b43a'),
                     pattern='band', tp=0.4, snout=0.6, dorsal=[(0.30, 0.70, 0.08)], anal=[(0.56, 0.78, 0.06)]),
    'pollock':  dict(L=0.55, H=0.23, W=0.12, colors=('#3e4628', '#a6905a', '#e6dcc0', '#5a5432', '#2a301a'),
                     pattern='lines', snout=1.1, dorsal=[(0.25, 0.36, 0.08), (0.40, 0.55, 0.07), (0.58, 0.70, 0.06)],
                     anal=[(0.42, 0.58, 0.06), (0.62, 0.72, 0.05)], tail='square'),
    'cod':      dict(L=0.65, H=0.25, W=0.15, colors=('#4a4a2a', '#9a9056', '#e8e2c8', '#6a6438', '#3a3a1e'),
                     pattern='mottled', snout=0.8, tp=0.3, dorsal=[(0.25, 0.36, 0.08), (0.40, 0.55, 0.07),
                                                                    (0.58, 0.70, 0.06)],
                     anal=[(0.42, 0.58, 0.06), (0.62, 0.72, 0.05)], tail='square', barbels=1),
    'conger':   dict(L=1.40, H=0.09, W=0.08, colors=('#2a2e32', '#5a6066', '#b8bcbe', '#3a3e42', '#2a2e32'),
                     tail='none', snout=1.0, tp=0.15, ped=0.25, dorsal=[(0.25, 1.0, 0.04)], anal=[(0.45, 1.0, 0.04)],
                     eye=0.010),
}

FISH_DEFAULTS = dict(H=0.25, W=0.12, tp=0.33, snout=0.9, ped=0.22, hump=0.03, tail='fork', tailH=None, dorsal=[],
                     anal=[], spiky=False, eye=0.022, pattern=None, flat=False, barbels=0, beak=0.0)

N_RING = 26      # rings along the body
N_ROUND = 16     # vertices round a ring
BODY = 0.80      # the body's share of the length (the tail fin the rest)
# eyes: the iris's colour where it isn't the usual gold
IRIS = {'roach': '#c4352a', 'rtrout': '#c9ab62', 'zander': '#d8d4c0', 'wels': '#6a6a5a', 'conger': '#8a8a88'}


def fish_materials(fid, gold=False):
    """The body's painted skin and the fins' (tools/assets/fish_textures.py paints them)."""
    tag = f'{fid}_gold' if gold else fid
    metal, rough = (0.55, 0.22) if gold else (0.0, 0.32)
    return {'body': tex_mat(f'bfish_{tag}_body', FISH_TEX + f'{tag}_body.color.png', metal, rough),
            'fin': tex_mat(f'bfish_{tag}_fin', FISH_TEX + f'{tag}_fin.color.png', metal, 0.45)}


def fish_profile(fid):
    """The shape functions of a species: prof(t) (the body's size along it, 0..1), zc(t) (its middle line)."""
    p = dict(FISH_DEFAULTS)
    p.update(FISH[fid])
    H, tp = p['H'], p['tp']
    snout_exp = 1.6 - p['snout']          # blunt: rises fast; pointed: slowly

    def prof(t):
        if t < tp:
            return max(0.02, math.sin(math.pi / 2 * t / tp) ** max(0.25, snout_exp))
        u = (t - tp) / (1 - tp)
        return p['ped'] + (1 - p['ped']) * math.cos(math.pi / 2 * u) ** 1.3

    def zc(t):
        return H * p['hump'] * math.sin(math.pi * t) - H * 0.04 * prof(t)

    return p, prof, zc


def fish(fid, gold=False):
    """A fish: a smooth body with a painted skin (UVs: u along it, nose 0 .. tail stalk 1; v round it, belly 0 .. back
    1, both sides alike), fins with painted rays, round eyes; mouth at the origin, pointing along +y, 1 m long."""
    p, prof, zc = fish_profile(fid)
    M = fish_materials(fid, gold)
    m = Mesh(f'fish_{fid}_gold' if gold else f'fish_{fid}')
    H, W = p['H'], p['W']

    def width(t):                         # (a little fuller over the gill covers)
        return W / 2 * prof(t) ** 0.9 * (1 + 0.06 * math.exp(-((t - 0.15) / 0.05) ** 2))

    ts = [0.012 + (1 - 0.012) * (i / (N_RING - 1)) ** 1.15 for i in range(N_RING)]
    rings = []
    for t in ts:
        hh, ww = H / 2 * prof(t), width(t)
        ring = []
        for k in range(N_ROUND):
            a = 2 * math.pi * k / N_ROUND                # 0: the back's top, pi: the belly
            ca = math.cos(a)
            z = hh * ca * (0.9 if ca < 0 else 1.0)       # (the belly a little flatter)
            x = ww * math.sin(a) * (1 - 0.08 * ca * ca)
            v = 1 - min(a, 2 * math.pi - a) / math.pi
            ring.append(m.v((x, -t * BODY, zc(t) + z), (t, v)))
        rings.append(ring)
    nose = m.v((0, 0.0, zc(0) - H * 0.02), (0.0, 0.5))

    centre_line = lambda t: (0, -t * BODY, zc(t))
    for k in range(N_ROUND):
        k2 = (k + 1) % N_ROUND
        m.face([nose, rings[0][k], rings[0][k2]], M['body'], away_from=centre_line(0.02), smooth=True)
        for i in range(N_RING - 1):
            m.face([rings[i][k], rings[i][k2], rings[i + 1][k2], rings[i + 1][k]], M['body'],
                   away_from=centre_line((ts[i] + ts[i + 1]) / 2), smooth=True)
    m.face(list(rings[-1]), M['body'], away_from=centre_line(0.9))

    top = lambda t: zc(t) + H / 2 * prof(t)
    bot = lambda t: zc(t) - H / 2 * prof(t)

    def fin_fan(c, outline, uv_c, uvs):
        """A flat fin both ways: a fan from c (its root) over an outline (star-shaped about c)."""
        ci = m.v(c, uv_c)
        ids = [m.v(q, uv) for q, uv in zip(outline, uvs)]
        for j in range(len(ids) - 1):
            m.both([ci, ids[j], ids[j + 1]], M['fin'])

    # the tail fin: lobes and a notch (fork), or rounded, or square, fanned from the stalk; uv: u up it, v out
    ph = H / 2 * prof(1.0)
    th = p['tailH'] if p['tailH'] is not None else max(ph * 1.6, H * 0.45)
    y0, y1, zt = -BODY + 0.01, -1.0, zc(1.0)
    tails = {
        'fork':   [(y0, ph), (y0 - 0.06, th * 0.75), (y1, th), (y1 + 0.03, th * 0.55), (y1 + 0.085, 0.0),
                   (y1 + 0.03, -th * 0.55), (y1, -th), (y0 - 0.06, -th * 0.75), (y0, -ph)],
        'round':  [(y0, ph), (y1 + 0.08, th * 0.85), (y1 + 0.02, th * 0.5), (y1, 0.0), (y1 + 0.02, -th * 0.5),
                   (y1 + 0.08, -th * 0.85), (y0, -ph)],
        'square': [(y0, ph), (y0 - 0.05, th * 0.8), (y1, th), (y1 + 0.015, 0.0), (y1, -th), (y0 - 0.05, -th * 0.8),
                   (y0, -ph)],
    }
    if p['tail'] in tails:
        pts = tails[p['tail']]
        fin_fan((0, y0, zt), [(0, y, zt + z) for y, z in pts], (0.5, 0.0),
                [(0.5 + z / (2 * th), (y0 - y) / (y0 - y1)) for y, z in pts])

    # the dorsal and anal fins: a rounded soft fin, or a spiny one; uv: u along the base, v out
    def fin_along(t0, t1, h, line, sign, spiky):
        d = t1 - t0
        if spiky:
            # each spine its own triangle over a low web: convex pieces (a fan would bridge the notches)
            n = 6
            base = [t0 + d * j / n for j in range(n + 1)]
            for j in range(n):
                tm = (base[j] + base[j + 1]) / 2
                hj = h * (0.75 + 0.25 * math.sin(math.pi * (j + 0.5) / n))
                b0 = m.v((0, -base[j] * BODY, line(base[j])), (j / n, 0.0))
                b1 = m.v((0, -base[j + 1] * BODY, line(base[j + 1])), ((j + 1) / n, 0.0))
                w0 = m.v((0, -base[j] * BODY, line(base[j]) + sign * hj * 0.35), (j / n, 0.35))
                w1 = m.v((0, -base[j + 1] * BODY, line(base[j + 1]) + sign * hj * 0.35), ((j + 1) / n, 0.35))
                tip = m.v((0, -tm * BODY + 0.008, line(tm) + sign * hj), ((j + 0.5) / n, 1.0))
                m.both([b0, b1, w1, w0], M['fin'])
                m.both([w0, w1, tip], M['fin'])
            return
        shape = [(0.0, 0.0), (0.06, 0.7), (0.22, 1.0), (0.5, 0.86), (0.85, 0.5), (1.08, 0.22), (1.0, 0.0)]
        c = (0, -(t0 + d * 0.5) * BODY, line(t0 + d * 0.5))
        outline = [(0, -(t0 + d * a) * BODY, line(min(t0 + d * a, 0.99)) + sign * h * b) for a, b in shape]
        fin_fan(c, outline, (0.5, 0.0), [(min(a, 1.0), b) for a, b in shape])

    for j, (t0, t1, h) in enumerate(p['dorsal']):
        fin_along(t0, min(t1, 0.99), h, top, 1, p['spiky'] and j == 0)
    for t0, t1, h in p['anal']:
        fin_along(t0, min(t1, 0.99), h, bot, -1, False)

    # pectoral fins behind the gills, pelvic fins under the belly: both sides, rounded paddles
    for side in (1, -1):
        t = 0.23
        ww = width(t)
        root = (side * ww * 0.9, -t * BODY, zc(t) - H * 0.14)
        pts = [(side * ww * 0.92, -(t - 0.005) * BODY, zc(t) - H * 0.10),
               (side * (ww + 0.035), -(t + 0.06) * BODY, zc(t) - H * 0.13),
               (side * (ww + 0.05), -(t + 0.12) * BODY, zc(t) - H * 0.2),
               (side * (ww + 0.03), -(t + 0.12) * BODY, zc(t) - H * 0.26),
               (side * ww * 0.92, -(t + 0.05) * BODY, zc(t) - H * 0.2)]
        fin_fan(root, pts, (0.5, 0.0), [(0.1, 0.4), (0.4, 0.8), (0.6, 1.0), (0.85, 0.9), (0.95, 0.3)])
        t = 0.44
        ww = width(t)
        root = (side * ww * 0.45, -t * BODY, bot(t) + 0.006)
        pts = [(side * ww * 0.45, -(t - 0.01) * BODY, bot(t) + 0.004),
               (side * (ww * 0.55 + 0.015), -(t + 0.05) * BODY, bot(t) - 0.03),
               (side * (ww * 0.6 + 0.02), -(t + 0.1) * BODY, bot(t) - 0.04),
               (side * ww * 0.45, -(t + 0.08) * BODY, bot(t) + 0.002)]
        fin_fan(root, pts, (0.5, 0.0), [(0.1, 0.3), (0.45, 0.85), (0.8, 1.0), (0.95, 0.3)])

    # eyes: an iris and a pupil, round, set into the head (a flatfish: both on top)
    iris = mat(f'bfish_eye_iris_{fid}', IRIS[fid], 0.3, 0.25) if fid in IRIS else EYE_IRIS
    te = 0.075 if not p['beak'] else 0.055
    for side in (1, -1):
        ww = width(te)
        ex = side * ww * 0.82
        ez = zc(te) + H / 2 * prof(te) * 0.3
        if p['flat']:
            ex, ez = W / 2 * 0.9, zc(te) + side * H * 0.08
        r = p['eye']
        sx = 1 if (p['flat'] or side > 0) else -1
        sphere(m, (ex, -te * BODY, ez), r, iris, squash=(0.6, 1.0, 1.0))
        sphere(m, (ex + sx * r * 0.45, -te * BODY + r * 0.1, ez), r * 0.58, EYE_BLACK, rings=4, segs=8,
               squash=(0.5, 1.0, 1.0))

    # a beak (pike's duckbill, garfish's needle) and barbels
    if p['beak']:
        b = p['beak']
        tube(m, (0, 0.0, zc(0) - H * 0.03), (0, b, zc(0) - H * 0.03), H * 0.08, H * 0.02, 6, M['body'])
    for j in range(p['barbels']):
        side = 1 if j % 2 == 0 else -1
        a = m.v((side * 0.004, -0.01, bot(0.04)))
        b = m.v((side * 0.03, -0.06, bot(0.04) - 0.05))
        c = m.v((side * 0.002, -0.02, bot(0.04)))
        m.both([a, b, c], M['fin'])

    if p['flat']:
        m.transform(lambda q: rot_y(q, -math.pi / 2))   # on its side: the eyes up
    return m


def fish_gold(fid):
    return fish(fid, gold=True)


# ---------------------------------------------------------------------------------------------------------------
# junk

def boot():
    m = Mesh('fish_boot')
    leather, sole = mat('bfish_boot_leather', '#5a3a22'), mat('bfish_boot_sole', '#2a2420')
    # standing on its heel when it hangs: built lying along -Y like a fish, the hook at the toe (origin)
    box(m, (-0.05, -0.28, -0.02), (0.05, 0.0, 0.0), sole)
    box(m, (-0.045, -0.27, 0.0), (0.045, -0.02, 0.07), leather)
    box(m, (-0.045, -0.27, 0.07), (0.045, -0.14, 0.24), leather)
    return m


def tyre():
    m = Mesh('fish_tyre')
    rubber, rim = mat('bfish_tyre_rubber', '#1d1d1f', rough=0.9), mat('bfish_tyre_rim', '#8a8e92', 0.8, 0.35)
    R, r, n, k = 0.30, 0.10, 14, 6
    # hangs from its top: the origin on the tread, the tyre below it (the hook through the hole's top)
    pts = [[m.v((r * math.cos(b) * 1.0, (R + r * math.sin(b)) * math.cos(a) - R - r,
                 (R + r * math.sin(b)) * math.sin(a)))
            for b in [2 * math.pi * j / k for j in range(k)]]
           for a in [2 * math.pi * i / n for i in range(n)]]
    for i in range(n):
        for j in range(k):
            i2, j2 = (i + 1) % n, (j + 1) % k
            a = 2 * math.pi * (i + 0.5) / n
            c = (0, R * math.cos(a) - R - r, R * math.sin(a))
            m.face([pts[i][j], pts[i2][j], pts[i2][j2], pts[i][j2]], rubber, away_from=c)
    ring(m, (0, -R - r, 0), 0.0, R - r * 0.6, 10, rim, plane='yz')
    return m


# ---------------------------------------------------------------------------------------------------------------
# rods: base (handle and reel seat), the blank in three segments; what's on the seat is reels.py's

# comes: the reel it's sold with (gear.lua's), for the packed rod's shape
RODS = {
    'starter': dict(blank='#d8b35a', wrap='#7a2a1e', trim='#d6c27a', metal='#9aa0a6', comes='penny',
                    segs=[(0.62, 0.0085, 0.0065), (0.6, 0.0065, 0.0045), (0.55, 0.0045, 0.0022)]),
    'carbon':  dict(blank='#1e2a44', wrap='#c8a040', trim='#d6c27a', metal='#d0d4d8', comes='swift',
                    segs=[(0.72, 0.0085, 0.0062), (0.7, 0.0062, 0.0042), (0.66, 0.0042, 0.0018)]),
    'cat':     dict(blank='#7d8432', wrap='#1f2022', trim='#e07a20', metal='#8a8f94', comes='ox',
                    segs=[(0.66, 0.0110, 0.0088), (0.64, 0.0088, 0.0062), (0.60, 0.0062, 0.0032)]),
    'deepsea': dict(blank='#f0f0ec', wrap='#2a5aa8', trim='#e8e8ea', metal='#e0c060', comes='brass',
                    segs=[(0.55, 0.013, 0.010), (0.52, 0.010, 0.0075), (0.48, 0.0075, 0.004)]),
    'titan':   dict(blank='#1b1c20', wrap='#b8902e', trim='#f0dc9a', metal='#c4c8cc', comes='titan',
                    segs=[(0.46, 0.0145, 0.0122), (0.44, 0.0122, 0.0094), (0.42, 0.0094, 0.0056)]),
}
# per rod: what its grip is (cork, or EVA foam), its blank's finish, and how glossy its paint is
ROD_LOOK = {'starter': dict(grip='cork', blank='glass'), 'carbon': dict(grip='eva', blank='carbon'),
            'cat': dict(grip='cork', blank='glass'), 'deepsea': dict(grip='eva_ribbed', blank='glass'),
            'titan': dict(grip='eva', blank='carbon', gimbal=True, rollers=True)}


def rod_materials(rid):
    """Painted (rod_textures.py): the blank, the grips, the thread wraps; the metal plain."""
    r = RODS[rid]
    T = ROD_TEX + rid + '_'
    return {
        'blank': tex_mat(f'bfish_rod_{rid}_blank', T + 'blank.color.png', 0.0, 0.32),
        'grip': tex_mat(f'bfish_rod_{rid}_grip', T + 'grip.color.png', 0.0, 0.85),
        'wrap': tex_mat(f'bfish_rod_{rid}_wrap', T + 'wrap.color.png', 0.0, 0.4),
        'metal': mat(f'bfish_rod_{rid}_metal', r['metal'], 0.85, 0.28),
        'dark': mat(f'bfish_rod_{rid}_dark', '#1a1b1d', 0.3, 0.45),
    }


def rod_base(rid):
    """The handle: its origin at the reel seat (the hand), the rod along +y; the blank stub up to where
    the first segment starts (rig.BLANK_START)."""
    M = rod_materials(rid)
    m = Mesh(f'rod_{rid}_base')
    o = (0, 0, 0)
    # the butt cap, the rear grip (swelling where the hand holds it), the reel seat with its hood and nut, the fore
    # grip, the winding check and the blank's stub
    lathe(m, o, [(-0.408, 0.0), (-0.407, 0.009), (-0.404, 0.0155), (-0.398, 0.0185), (-0.390, 0.019), (-0.380, 0.019)],
          M['metal' if ROD_LOOK[rid].get('gimbal') else 'dark'], sides=18)
    lathe(m, o, [(-0.380, 0.0172), (-0.340, 0.0186), (-0.270, 0.0186), (-0.150, 0.0170), (-0.060, 0.0158),
                 (-0.032, 0.0155)], M['grip'], sides=18, vtile=0.06)
    lathe(m, o, [(-0.032, 0.0148), (-0.028, 0.0150), (-0.012, 0.0144), (-0.008, 0.0128)], M['metal'], sides=16)
    lathe(m, o, [(-0.008, 0.0122), (0.044, 0.0122)], M['dark'], sides=16)
    lathe(m, o, [(0.044, 0.0128), (0.048, 0.0146), (0.060, 0.0146), (0.063, 0.0132)], M['metal'], sides=16)
    lathe(m, o, [(0.063, 0.0146), (0.090, 0.0150), (0.130, 0.0132), (0.150, 0.0118)], M['grip'], sides=18, vtile=0.06)
    lathe(m, o, [(0.150, 0.0112), (0.154, 0.0108), (0.160, 0.0098)], M['metal'], sides=14)
    lathe(m, o, [(0.160, 0.0094), (0.200, 0.0088)], M['blank'], sides=12, vtile=0.12)
    lathe(m, o, [(0.166, 0.0100), (0.176, 0.0100)], M['wrap'], sides=12)
    pipe(m, [(0, 0.170, -0.0095), (0, 0.172, -0.016), (0, 0.178, -0.016), (0, 0.180, -0.0095)], 0.0008, M['metal'], 6)

    return m


def _guide(m, M, gy, r, size, roller=False):
    """A guide on the blank's underside at gy (blank radius r there): thread-wrapped feet, a frame and its ring (roller: a
    little wheel the line runs over, between two cheeks)."""
    lathe(m, (0, 0, 0), [(gy - 0.011, r * 1.25), (gy - 0.004, r * 1.25)], M['wrap'], sides=10)
    lathe(m, (0, 0, 0), [(gy + 0.004, r * 1.25), (gy + 0.011, r * 1.25)], M['wrap'], sides=10)
    h = size * 1.6
    ring_z = -r - h - size
    pipe(m, [(0, gy - 0.008, -r * 1.1), (0, gy - 0.003, -r - h * 0.6), (0, gy, ring_z + size)], 0.0007, M['metal'], 5)
    pipe(m, [(0, gy + 0.008, -r * 1.1), (0, gy + 0.003, -r - h * 0.6), (0, gy, ring_z + size)], 0.0007, M['metal'], 5)
    if roller:
        for sx in (-1, 1):
            lathe(m, (0, gy, ring_z + size * 0.2), [(sx * size * 0.62, 0.0), (sx * size * 0.62, size * 1.05), (sx * size * 0.86, size * 1.0),
                                                    (sx * size * 0.88, 0.0)], M['metal'], sides=14, axis='x')
        lathe(m, (0, gy, ring_z + size * 0.35), [(-size * 0.62, size * 0.66), (0.0, size * 0.44), (size * 0.62, size * 0.66)], M['dark'],
              sides=12, axis='x')
        return
    torus(m, (0, gy, ring_z), size, 0.0011, M['metal'], axis='y', seg=14, sides=5)


def rod_seg(rid, i):
    """A blank's segment, its origin at its butt, along +y: a smooth taper, a ferrule wrap at the joint, guides
    (more and smaller toward the tip), and on the last the tip top."""
    M = rod_materials(rid)
    length, r0, r1 = RODS[rid]['segs'][i]
    m = Mesh(f'rod_{rid}_seg{i + 1}')
    lathe(m, (0, 0, 0), [(0.0, r0), (length, r1)], M['blank'], sides=12, vtile=0.12)
    lathe(m, (0, 0, 0), [(0.0, r0 * 1.22), (0.022, r0 * 1.18)], M['wrap'], sides=12)
    rad = lambda t: r0 + (r1 - r0) * t / length
    places = {0: [0.82], 1: [0.38, 0.86], 2: [0.30, 0.66, 0.92]}[i]
    for j, f in enumerate(places):
        gy = length * f
        size = (0.0105, 0.0075, 0.0052)[i] * (1 - 0.15 * j)
        _guide(m, M, gy, rad(gy), size, ROD_LOOK[rid].get('rollers'))
    if i == 2:                                         # the tip top: a small ring on a tube at the very end
        lathe(m, (0, 0, 0), [(length - 0.006, r1 * 1.3), (length, r1 * 1.3)], M['metal'], sides=10)
        torus(m, (0, length + 0.001, -r1 - 0.0028), 0.0026, 0.0008, M['metal'], axis='y', seg=12, sides=5)
    return m


PIECES = 9                 # the blank as drawn in the hand: nine short pieces, so that it bends in a curve (rig.lua)
GUIDES = {0: [0.82], 1: [0.38, 0.86], 2: [0.30, 0.62, 0.92]}   # where the guides are along each of the three segments


def rod_piece(rid, k):
    """The k-th (0..8) ninth of the blank, its origin at its butt, along +y: a third of a segment, a hair longer than its
    length (the next one starts inside it: no gap where it bends), with the guides that are on it."""
    M = rod_materials(rid)
    i, part = k // 3, k % 3
    length, r0, r1 = RODS[rid]['segs'][i]
    a, b = r0 + (r1 - r0) * part / 3, r0 + (r1 - r0) * (part + 1) / 3
    n = length / 3
    m = Mesh(f'rod_{rid}_piece{k + 1}')
    last = k == PIECES - 1
    lathe(m, (0, 0, 0), [(0.0, a), (n + (0 if last else 0.004), b)], M['blank'], sides=14, vtile=0.12)
    if part == 0:
        lathe(m, (0, 0, 0), [(0.0, a * 1.22), (0.022, a * 1.18)], M['wrap'], sides=14)
    for j, f in enumerate(GUIDES[i]):
        if int(f * 3) == part:
            gy = f * length - part * n
            _guide(m, M, gy, a + (b - a) * gy / n, (0.0105, 0.0075, 0.0052)[i] * (1 - 0.15 * j), ROD_LOOK[rid].get('rollers'))
    if last:                                           # the tip top
        lathe(m, (0, 0, 0), [(n - 0.006, b * 1.3), (n, b * 1.3)], M['metal'], sides=10)
        torus(m, (0, n + 0.001, -b - 0.0028), 0.0026, 0.0008, M['metal'], axis='y', seg=12, sides=5)
    return m


def rod_guides(rid):
    """Where the line runs under the blank: per guide its piece (1..9), how far along it and how far under its middle its
    ring is (m), for rig.lua."""
    out = []
    for i in range(3):
        length, r0, r1 = RODS[rid]['segs'][i]
        for j, f in enumerate(GUIDES[i]):
            part = int(f * 3)
            size = (0.0105, 0.0075, 0.0052)[i] * (1 - 0.15 * j)
            out.append((i * 3 + part + 1, f * length - part * length / 3, r0 + (r1 - r0) * f + size * 2.6))
    return out


# ---------------------------------------------------------------------------------------------------------------
# the float, the splash, and props for the icons

def bobber():
    m = Mesh('bobber')
    red, white, stick = mat('bfish_bobber_red', '#e8321e', rough=0.35), mat('bfish_bobber_white', '#f6f4ee', rough=0.35), \
        mat('bfish_bobber_stick', '#ffb020', rough=0.4)
    n, R = 8, 0.028
    top, bottom = m.v((0, 0, 0.045)), m.v((0, 0, -0.04))
    eq = [m.v((R * math.cos(2 * math.pi * k / n), R * math.sin(2 * math.pi * k / n), 0.0)) for k in range(n)]
    for k in range(n):
        k2 = (k + 1) % n
        m.face([top, eq[k], eq[k2]], red, away_from=(0, 0, 0))
        m.face([bottom, eq[k2], eq[k]], white, away_from=(0, 0, 0))
    tube(m, (0, 0, 0.04), (0, 0, 0.10), 0.0035, 0.0035, 4, stick, axis='z')
    tube(m, (0, 0, -0.04), (0, 0, -0.07), 0.002, 0.002, 4, white, axis='z')
    return m


def ripple():
    m = Mesh('ripple')
    ring(m, (0, 0, 0), 0.86, 1.0, 20, FOAM, z=0.0)
    return m


def _streak(m, pts, material):
    """A flat ribbon of foam on the water along pts [(x, y, half width)], seen from above and below."""
    ids = []
    for i, (x, y, w) in enumerate(pts):
        a = pts[max(0, i - 1)]
        b = pts[min(len(pts) - 1, i + 1)]
        dx, dy = b[0] - a[0], b[1] - a[1]
        n = math.hypot(dx, dy) or 1.0
        ids.append((m.v((x - dy / n * w, y + dx / n * w, 0)), m.v((x + dy / n * w, y - dx / n * w, 0))))
    for (a, b), (c, d) in zip(ids, ids[1:]):
        m.both([a, b, d, c], material)


def wake():
    """The V a moving line cuts on the water, its point at the origin, going along +y (1 m long, scaled by the speed)."""
    m = Mesh('wake')
    for sx in (1, -1):
        for start, wide, thick in ((0.0, 0.30, 0.020), (0.22, 0.20, 0.014)):
            _streak(m, [(sx * (0.01 + wide * t ** 0.85), -start - (1.0 - start) * t, thick * math.sin(math.pi * min(1, t * 1.15 + 0.08)) + 0.001)
                        for t in [k / 10 for k in range(11)]], FOAM)
    return m


def boil():
    """The swirl on the surface where a fish turned under it: three broken arms of foam winding out (1 m across)."""
    m = Mesh('boil')
    for arm in range(3):
        a0 = 2 * math.pi * arm / 3
        _streak(m, [((0.22 + 0.72 * t) * math.cos(a0 + 2.0 * t), (0.22 + 0.72 * t) * math.sin(a0 + 2.0 * t),
                     0.055 * math.sin(math.pi * (0.06 + 0.9 * t)) * (0.75 + 0.5 * hash01(arm, k)))
                    for k, t in enumerate(q / 9 for q in range(10))], FOAM)
    return m


def splash():
    m = Mesh('splash')
    n = 9
    for k in range(n):
        a = 2 * math.pi * k / n + hash01(k) * 0.3
        h = 0.6 + 0.4 * hash01(k, 3)
        r0 = 0.12
        c0 = (r0 * math.cos(a), r0 * math.sin(a), 0)
        c1 = ((r0 + 0.12) * math.cos(a), (r0 + 0.12) * math.sin(a), h * 0.45)
        tip = ((r0 + 0.28) * math.cos(a), (r0 + 0.28) * math.sin(a), h)
        side = (-math.sin(a) * 0.035, math.cos(a) * 0.035, 0)
        p = [m.v(add(c0, side)), m.v(sub(c0, side)), m.v(c1), m.v(tip)]
        m.both([p[0], p[1], p[2]], FOAM)
        m.both([p[2], p[1], p[3]], FOAM)
        m.both([p[0], p[2], p[3]], FOAM)
    octa(m, (0, 0, 0.18), 0.05, FOAM)
    return m


def prop_worm():
    m = Mesh('icon_worm')
    pink = mat('bfish_worm', '#e07a8a', rough=0.5)
    for j in range(9):
        t = j / 8
        octa(m, (0.12 * math.sin(t * 5), 0, -0.25 + 0.5 * t), 0.045, pink, squash=0.9)
    return m


def prop_bread():
    m = Mesh('icon_bread')
    crumb, crust = mat('bfish_bread_crumb', '#f0dca0'), mat('bfish_bread_crust', '#b0702a')
    box(m, (-0.2, -0.03, -0.2), (0.2, 0.03, 0.14), crumb)
    tube(m, (-0.2, 0, 0.14), (0.2, 0, 0.14), 0.035, 0.035, 6, crust, axis='x')
    for x in (-0.2, 0.2):
        box(m, (x - 0.02 if x > 0 else x, -0.035, -0.2), (x if x > 0 else x + 0.02, 0.035, 0.14), crust)
    return m


def prop_spinner():
    m = Mesh('icon_spinner')
    blade, body, hook = mat('bfish_spinner_blade', '#e8e8ea', 1.0, 0.2), mat('bfish_spinner_body', '#e8321e'), \
        mat('bfish_spinner_hook', '#3a3a3e', 1.0, 0.3)
    tube(m, (0, 0, 0.3), (0, 0, -0.25), 0.008, 0.008, 4, hook, axis='z')
    n = 10
    c = m.v((0.06, 0, 0.12))
    pts = [m.v((0.06 + 0.1 * math.cos(2 * math.pi * k / n), 0.012 * math.sin(2 * math.pi * k / n),
                0.12 + 0.16 * math.sin(2 * math.pi * k / n))) for k in range(n)]
    for k in range(n):
        m.both([c, pts[k], pts[(k + 1) % n]], blade)
    for j, z in enumerate((0.02, -0.06, -0.14)):
        octa(m, (0, 0, z), 0.05 - 0.01 * j, body)
    tube(m, (0, 0, -0.25), (0.08, 0, -0.32), 0.008, 0.008, 4, hook)
    return m


def prop_shrimp():
    m = Mesh('icon_shrimp')
    shell = mat('bfish_shrimp', '#f08a4a', rough=0.4)
    for j in range(8):
        a = math.pi * 1.1 * j / 7
        octa(m, (0.18 * math.cos(a), 0, 0.18 * math.sin(a)), 0.07 - 0.006 * j, shell)
    octa(m, (0.23, 0.04, -0.02), 0.02, EYE_BLACK)
    return m


def rrect(ax, ay, r, k, z):
    """A rounded rectangle's outline at height z: half sizes ax, ay, corner radius r, k steps a corner (CCW from +x)."""
    pts = []
    for cx, cy, a0 in ((ax - r, ay - r, 0), (-ax + r, ay - r, 90), (-ax + r, -ay + r, 180), (ax - r, -ay + r, 270)):
        for i in range(k + 1):
            a = math.radians(a0 + 90 * i / k)
            pts.append((cx + r * math.cos(a), cy + r * math.sin(a), z))
    return pts


def loft(m, rings, material, facing):
    """Bands between outlines of the same count; facing(band index, a point on it) -> the way its normal should go."""
    ids = [[m.v(q) for q in ring] for ring in rings]
    n = len(rings[0])
    for b in range(len(rings) - 1):
        for k in range(n):
            k2 = (k + 1) % n
            f = [ids[b][k], ids[b][k2], ids[b + 1][k2], ids[b + 1][k]]
            ps = [m.verts[i] for i in f]
            if dot(normal(ps), facing(b, centre(ps))) < 0:
                f = list(reversed(f))
            m.faces.append((f, material))
    return ids


def cap(m, ids, material, up):
    """Close an outline (convex) with one face, its normal up (+1) or down (-1)."""
    f = list(ids)
    if normal([m.verts[i] for i in f])[2] * up < 0:
        f = list(reversed(f))
    m.faces.append((f, material))


def prop_cooler():
    """A cooler box, real size (62 x 40 x 42 cm): a blue tub, rounded and a little narrower at the foot, a white lid with
    a lip over the tub and a sunken top, swing handles on the ends, hinges at the back and a latch at the front."""
    m = Mesh('icon_cooler')
    blue = mat('bfish_cooler', '#2b6cc4', 0.0, 0.55)
    white = mat('bfish_cooler_lid', '#f2f1ec', 0.0, 0.5)
    grey = mat('bfish_cooler_handle', '#4d5258', 0.2, 0.6)
    seam = mat('bfish_cooler_seam', '#1d2a3a', 0.0, 0.8)
    AX, AY, R, K = 0.31, 0.20, 0.045, 4
    hb, ht = 0.33, 0.42                           # the tub's top, the lid's top

    def side(b, c):                               # (a band of the walls: out from the middle)
        return (c[0], c[1], 0.0)

    # the tub: a foot band, then walls flaring out a little, a dark seam under the lid
    tub = [rrect(AX - 0.018, AY - 0.018, R - 0.01, K, 0.0), rrect(AX - 0.01, AY - 0.01, R - 0.005, K, 0.015),
           rrect(AX - 0.012, AY - 0.012, R - 0.006, K, 0.03), rrect(AX, AY, R, K, hb - 0.012)]
    ids = loft(m, tub, blue, side)
    cap(m, ids[0], blue, -1)
    loft(m, [rrect(AX, AY, R, K, hb - 0.012), rrect(AX - 0.004, AY - 0.004, R, K, hb)], seam, side)
    # the lid: a lip a little wider than the tub, a rounded top edge, a sunken panel
    lid = [rrect(AX + 0.006, AY + 0.006, R + 0.004, K, hb), rrect(AX + 0.008, AY + 0.008, R + 0.005, K, hb + 0.045),
           rrect(AX - 0.004, AY - 0.004, R, K, ht - 0.004), rrect(AX - 0.02, AY - 0.02, R - 0.012, K, ht)]
    ids = loft(m, lid, white, lambda b, c: (c[0], c[1], 0.0) if b < 2 else (c[0] * 0.3, c[1] * 0.3, 1.0))
    cap(m, ids[0], white, -1)
    rim = [rrect(AX - 0.02, AY - 0.02, R - 0.012, K, ht), rrect(AX - 0.05, AY - 0.05, R - 0.03, K, ht)]
    loft(m, rim, white, lambda b, c: (0.0, 0.0, 1.0))
    well = [rrect(AX - 0.05, AY - 0.05, R - 0.03, K, ht), rrect(AX - 0.055, AY - 0.055, R - 0.032, K, ht - 0.008)]
    ids = loft(m, well, white, lambda b, c: (-c[0], -c[1], 0.0))
    cap(m, ids[-1], white, 1)
    # swing handles on the ends: pivots on the tub, a bar across, lying down along the wall
    for sx in (-1, 1):
        x = sx * (AX + 0.012)
        for sy in (-1, 1):
            tube(m, (x - sx * 0.012, sy * 0.085, hb - 0.06), (x + sx * 0.004, sy * 0.085, hb - 0.06), 0.014, 0.014, 8, grey, axis='x')
            tube(m, (x + sx * 0.004, sy * 0.085, hb - 0.06), (x + sx * 0.004, sy * 0.085, hb - 0.16), 0.008, 0.008, 6, grey, axis='z')
        tube(m, (x + sx * 0.004, -0.085, hb - 0.16), (x + sx * 0.004, 0.085, hb - 0.16), 0.011, 0.011, 8, grey)
    # hinges at the back, the latch at the front
    for hx in (-0.17, 0.17):
        tube(m, (hx - 0.035, AY + 0.012, hb + 0.004), (hx + 0.035, AY + 0.012, hb + 0.004), 0.012, 0.012, 8, grey, axis='x')
    box(m, (-0.035, -AY - 0.016, hb - 0.035), (0.035, -AY + 0.002, hb + 0.03), white)
    box(m, (-0.02, -AY - 0.02, hb - 0.03), (0.02, -AY - 0.014, hb + 0.0), grey)
    return m


def prop_sinker():
    """The bottom rig: a pear of lead on a swivel, the hook link under it with a strip of fish on the hook."""
    m = Mesh('icon_sinker')
    lead, wire = mat('bfish_sinker_lead', '#6c7076', 0.6, 0.45), mat('bfish_spinner_hook', '#3a3a3e', 1.0, 0.3)
    strip = mat('bfish_sinker_bait', '#d9c2b0', rough=0.5)
    octa(m, (0, 0, 0.28), 0.03, wire)                                            # the swivel (the line ties on)
    tube(m, (0, 0, 0.28), (0, 0, 0.14), 0.01, 0.01, 4, wire, axis='z')
    sphere(m, (0, 0, 0.03), 0.1, lead, rings=5, segs=8, squash=(1.0, 1.0, 1.3))
    tube(m, (0, 0, -0.1), (0, 0, -0.26), 0.008, 0.008, 4, wire, axis='z')       # the hook link
    box(m, (-0.025, -0.012, -0.33), (0.025, 0.012, -0.22), strip)
    octa(m, (0, 0, -0.33), 0.02, wire)
    return m


def lure():
    """The spinner on the line, at its real size (7 cm): its eye, where the line ties on, at the top (z = 0.035)."""
    k = 0.035 / 0.3
    m = prop_spinner().transform(lambda p: (p[0] * k, p[1] * k, p[2] * k))
    m.name = 'lure'
    return m


def sinker():
    """The bottom rig on the line, at its real size (6 cm): its swivel at the top (z = 0.028)."""
    m = prop_sinker().transform(lambda p: (p[0] * 0.1, p[1] * 0.1, p[2] * 0.1))
    m.name = 'sinker'
    return m


BAIT_PROPS = {'worm': prop_worm, 'bread': prop_bread, 'spinner': prop_spinner, 'shrimp': prop_shrimp,
              'sinker': prop_sinker}


def market_stall():
    """A fish buyer's stall, real size (2.4 m counter, 2.4 m to the awning): a wooden counter with a tray of ice and a
    few fish on it, four posts, a red and white striped awning sloping to the front, a green board over the back with
    a white fish on it, a crate beside it. Its origin on the ground at the middle, the customer's side (the road) +Y.
    The game shows it as a TSStatic that collides (stalls.lua): things set on the counter stay there."""
    m = Mesh('market_stall')
    wood, dark = mat('bfish_stall_wood', '#9a6a3c', rough=0.8), mat('bfish_stall_wood_dark', '#6b472a', rough=0.85)
    red, white = mat('bfish_stall_red', '#b8322a', rough=0.75), mat('bfish_stall_white', '#efe9dc', rough=0.75)
    ice = mat('bfish_stall_ice', '#d4e8ee', rough=0.25)
    silver = mat('bfish_stall_fish', '#9fb0b8', 0.35, 0.35)
    board, paint = mat('bfish_stall_board', '#24463a', rough=0.7), mat('bfish_stall_paint', '#f2efe6', rough=0.6)
    post = mat('bfish_stall_post', '#5b5f63', 0.6, 0.45)
    CW, CD, CH = 1.2, 0.45, 0.9                   # the counter's half width, half depth, height
    # the counter: its top, the front of planks, the sides, the legs at the back
    box(m, (-CW, -CD, CH - 0.06), (CW, CD, CH), wood)
    box(m, (-CW + 0.05, CD - 0.07, 0.08), (CW - 0.05, CD - 0.01, CH - 0.06), dark)
    for i in range(1, 6):                         # (the planks' seams)
        z = 0.08 + i * (CH - 0.14) / 6
        box(m, (-CW + 0.05, CD - 0.012, z - 0.006), (CW - 0.05, CD, z + 0.006), wood)
    for sx in (-1, 1):
        x0, x1 = (CW - 0.05, CW) if sx > 0 else (-CW, -CW + 0.05)
        box(m, (x0, -CD + 0.05, 0.08), (x1, CD - 0.07, CH - 0.06), dark)
        box(m, (sx * (CW - 0.05) - 0.03, -CD + 0.02, 0.0), (sx * (CW - 0.05) + 0.03, -CD + 0.08, CH - 0.06), dark)
        box(m, (sx * (CW - 0.05) - 0.03, CD - 0.08, 0.0), (sx * (CW - 0.05) + 0.03, CD - 0.02, 0.08), dark)
    # the tray of ice on top, and the fish lying on it (long low beads, nose to tail along the counter)
    box(m, (-1.0, -0.3, CH), (1.0, 0.32, CH + 0.06), ice)
    for x, y, a in ((-0.7, -0.08, 0.2), (-0.25, 0.1, -0.15), (0.2, -0.1, 0.1), (0.62, 0.12, -0.25)):
        c = (x, y, CH + 0.085)
        n0 = len(m.verts)
        octa(m, (0, 0, 0), 0.06, silver, squash=0.55)
        for i in range(n0, len(m.verts)):         # (stretched to a fish: 43 cm long, turned a little)
            p = m.verts[i]
            m.verts[i] = add(rot_z((p[0] * 3.6, p[1] * 0.9, p[2]), a), c)
        tx = add(c, rot_z((-0.22, 0, 0), a))
        t0, t1, t2 = m.v(add(tx, rot_z((0.03, 0, 0), a))), m.v(add(tx, rot_z((-0.07, 0.06, 0), a))), \
            m.v(add(tx, rot_z((-0.07, -0.06, 0), a)))
        m.both([t0, t1, t2], silver)
    # the posts: the back ones taller (the awning slopes to the front)
    PX, PY = 1.25, 0.55
    BACK, FRONT = 2.36, 2.12
    for sx in (-1, 1):
        box(m, (sx * PX - 0.03, -PY - 0.03, 0.0), (sx * PX + 0.03, -PY + 0.03, BACK), post)
        box(m, (sx * PX - 0.03, PY - 0.03, 0.0), (sx * PX + 0.03, PY + 0.03, FRONT), post)
    # the awning: stripes from the back to the front, a hanging strip at the front
    AX, AY0, AY1 = 1.42, -0.75, 0.95
    z0, z1 = 2.42, FRONT - 0.04
    n = 8
    for i in range(n):
        x0, x1 = -AX + 2 * AX * i / n, -AX + 2 * AX * (i + 1) / n
        col = red if i % 2 == 0 else white
        q = [m.v((x0, AY0, z0)), m.v((x1, AY0, z0)), m.v((x1, AY1, z1)), m.v((x0, AY1, z1))]
        m.both(q, col)
        h = 0.2
        q = [m.v((x0, AY1, z1)), m.v((x1, AY1, z1)), m.v((x1, AY1 + 0.01, z1 - h)), m.v((x0, AY1 + 0.01, z1 - h))]
        m.both(q, col)
    # the board over the back, facing the road: a white fish on green
    BY = AY0 + 0.06
    box(m, (-0.95, BY - 0.04, BACK + 0.05), (0.95, BY, BACK + 0.5), board)
    for sx in (-1, 1):
        box(m, (sx * 0.8 - 0.02, BY - 0.04, BACK - 0.02), (sx * 0.8 + 0.02, BY, BACK + 0.06), post)
    fy, fz = BY + 0.004, BACK + 0.275
    body = [m.v((0.3 * math.cos(2 * math.pi * k / 12) + 0.06, fy, fz + 0.12 * math.sin(2 * math.pi * k / 12)))
            for k in range(12)]
    m.face(body, paint, away_from=(0.06, fy - 1, fz))
    tail = [m.v((-0.22, fy, fz)), m.v((-0.42, fy, fz + 0.14)), m.v((-0.42, fy, fz - 0.14))]
    m.face(tail, paint, away_from=(-0.35, fy - 1, fz))
    eye = [m.v((0.26 + 0.025 * math.cos(2 * math.pi * k / 6), fy + 0.002, fz + 0.03 + 0.025 * math.sin(2 * math.pi * k / 6)))
           for k in range(6)]
    m.face(eye, board, away_from=(0.26, fy - 1, fz + 0.03))
    # a crate beside it, a few fish boxes' worth of ice in it
    box(m, (-1.75, -0.2, 0.0), (-1.3, 0.2, 0.32), wood)
    box(m, (-1.72, -0.17, 0.32), (-1.33, 0.17, 0.34), ice)
    return m


def game_meshes():
    """Everything the game loads: name -> Mesh."""
    out = {}
    for fid in FISH:
        out[f'fish_{fid}'] = fish(fid)
        out[f'fish_{fid}_gold'] = fish_gold(fid)
    out['fish_boot'] = boot()
    out['fish_tyre'] = tyre()
    for rid in RODS:
        out[f'rod_{rid}_base'] = rod_base(rid)
        for k in range(PIECES):
            out[f'rod_{rid}_piece{k + 1}'] = rod_piece(rid, k)
    import reels
    out.update(reels.meshes())
    import camp_shapes
    import hands                                       # (needs numpy)
    import trip
    import workshop_shapes
    out.update({k: fn() for k, fn in {**camp_shapes.EXTRA, **workshop_shapes.EXTRA, **trip.extra()}.items()})
    import ducks
    out.update(hands.meshes())
    out.update(ducks.meshes())
    out['bobber'] = bobber()
    out['lure'] = lure()
    out['sinker'] = sinker()
    out['ripple'] = ripple()
    out['splash'] = splash()
    out['wake'] = wake()
    out['boil'] = boil()
    out.update(camp_meshes())
    out['market_stall'] = market_stall()
    return out


def rod_assembled(rid, reel=None):
    """The whole rod straight, with a reel on it or without."""
    m = Mesh(f'icon_rod_{rid}')
    m.merge(rod_base(rid))
    y = 0.20
    for i in range(3):
        m.merge(rod_seg(rid, i), at=(0, y, 0))
        y += RODS[rid]['segs'][i][0]
    if reel:
        import reels
        m.merge(reels.whole(reel))
    return m


def rod_folded(rid):
    """The rod as it is carried, set down or packed in a car, without its reel. The carbon one is telescopic: its blank slides
    down into the handle, its guides close up at the end (68 cm). The bamboo and the fibreglass ones come apart: their three
    pieces strapped to the handle (64 cm). A boat rod is one piece: whole."""
    if rid in ('deepsea', 'titan'):
        return rod_assembled(rid)
    M = rod_materials(rid)
    m = Mesh(f'rod_{rid}_folded')
    m.merge(rod_base(rid))
    segs = RODS[rid]['segs']
    if rid == 'carbon':
        y, sizes = 0.200, (0.0105, 0.0090, 0.0075, 0.0064, 0.0052, 0.0044)
        for k, size in enumerate(sizes):                       # each section's end out of the one before, and its guide
            r = segs[0][1] + (segs[2][2] - segs[0][1]) * k / (len(sizes) - 1)
            lathe(m, (0, 0, 0), [(y, r), (y + 0.012, r)], M['blank'], sides=12)
            lathe(m, (0, 0, 0), [(y + 0.003, r * 1.3), (y + 0.009, r * 1.3)], M['wrap'], sides=10)
            ring_z = -r - size * 1.9
            pipe(m, [(0, y + 0.006, -r), (0, y + 0.006, ring_z + size)], 0.0008, M['metal'], 5)
            torus(m, (0, y + 0.006, ring_z), size, 0.0011, M['metal'], axis='y', seg=14, sides=5)
            y += 0.012
        torus(m, (0, y, -0.0045), 0.0026, 0.0008, M['metal'], axis='y', seg=12, sides=5)
        return m
    far = 0.0195 + segs[0][1]                                  # (thicker pieces lie farther off the grip)
    for i, (x, z) in enumerate(((far, 0.006), (-far, 0.006), (0.0, far + 0.003))):   # (their guides up, off the reel)
        seg = rod_seg(rid, i).transform(lambda p: (-p[0], p[1], -p[2]))
        m.merge(seg, at=(x, -0.398, z))
    for y in (-0.33, 0.13):                                    # two straps round them all
        loop = [((far + 0.011) * math.cos(a), y, 0.012 + (far + 0.001) * math.sin(a)) for a in [2 * math.pi * k / 20 for k in range(21)]]
        for dy in (-0.008, 0.0, 0.008):
            pipe(m, [(p[0], p[1] + dy, p[2]) for p in loop], 0.0042, M['dark'], 6)
    return m


# ---------------------------------------------------------------------------------------------------------------
# bait packs at their real size (the physical items you carry, drop and store; the icons use the props above)

def can(m, r, h, side, lid, sides=12):
    """A tin: a cylinder standing on z = 0, its lid on top."""
    tube(m, (0, 0, 0), (0, 0, h * 0.85), r, r, sides, side, axis='z')
    tube(m, (0, 0, h * 0.85), (0, 0, h), r * 1.03, r * 1.03, sides, lid, axis='z')


def pack_worm():
    m = Mesh('pack_worm')
    can(m, 0.05, 0.075, mat('bfish_pack_worm', '#6b4a2b', rough=0.8), mat('bfish_pack_worm_lid', '#3f6b3a', 0.4, 0.4))
    return m


def pack_bread():
    m = Mesh('pack_bread')
    crust, bag = mat('bfish_bread_crust', '#b0702a'), mat('bfish_pack_bread_bag', '#d9d2c0', rough=0.3)
    box(m, (-0.06, -0.13, 0.0), (0.06, 0.13, 0.09), bag)
    tube(m, (0, -0.13, 0.09), (0, 0.13, 0.09), 0.055, 0.055, 8, crust, axis='y')
    return m


def pack_spinner():
    m = Mesh('pack_spinner')
    box(m, (-0.06, -0.035, 0.0), (0.06, 0.035, 0.022), mat('bfish_pack_spinner', '#2b3138', 0.2, 0.5))
    box(m, (-0.05, -0.028, 0.022), (0.05, 0.028, 0.026), mat('bfish_spinner_body', '#e8321e'))
    return m


def pack_shrimp():
    m = Mesh('pack_shrimp')
    can(m, 0.055, 0.06, mat('bfish_pack_shrimp', '#e6eef0', rough=0.3), mat('bfish_pack_shrimp_lid', '#e06a3a', 0.0, 0.4))
    return m


def pack_sinker():
    m = Mesh('pack_sinker')
    can(m, 0.045, 0.05, mat('bfish_pack_sinker', '#3c5a78', rough=0.5), mat('bfish_sinker_lead', '#6c7076', 0.6, 0.45))
    return m


PACKS = {'worm': pack_worm, 'bread': pack_bread, 'spinner': pack_spinner, 'shrimp': pack_shrimp, 'sinker': pack_sinker}


# ---------------------------------------------------------------------------------------------------------------
# the other containers and a bag of ice, at their real size (physical items, and their icons)

def prop_freezer():
    """A chest freezer (95 x 62 x 86 cm): a white cabinet on a dark plinth, its lid a little over it on a grey seal, a
    handle in the lid's front edge (-y), a vent grille on one end and a blue thermostat dial."""
    m = Mesh('prop_freezer')
    white = mat('bfish_freezer', '#e8eae6', 0.0, 0.35)
    grey = mat('bfish_freezer_trim', '#5a6066', 0.2, 0.5)
    dark = mat('bfish_freezer_plinth', '#25292d', 0.0, 0.8)
    blue = mat('bfish_freezer_dial', '#3a6fb0', 0.1, 0.4)
    AX, AY, H = 0.475, 0.31, 0.86
    box(m, (-AX + 0.02, -AY + 0.02, 0.0), (AX - 0.02, AY - 0.02, 0.06), dark)
    box(m, (-AX, -AY, 0.06), (AX, AY, H - 0.07), white)
    box(m, (-AX + 0.006, -AY + 0.006, H - 0.07), (AX - 0.006, AY - 0.006, H - 0.06), grey)
    box(m, (-AX - 0.008, -AY - 0.008, H - 0.06), (AX + 0.008, AY + 0.008, H), white)
    box(m, (-0.14, -AY - 0.024, H - 0.05), (0.14, -AY - 0.008, H - 0.02), grey)
    for i in range(5):
        z = 0.14 + i * 0.035
        box(m, (AX, -0.16, z), (AX + 0.006, 0.16, z + 0.016), dark)
    tube(m, (0.33, -AY, 0.72), (0.33, -AY - 0.012, 0.72), 0.022, 0.022, 10, blue)
    return m


def hoop(m, y, zc, r, t, sides, material):
    """A hoop of square section t standing across +y at y, its middle at height zc (a keepnet's rings)."""
    pts = []
    for k in range(sides):
        a = 2 * math.pi * k / sides
        c, s = math.cos(a), math.sin(a)
        pts.append([m.v((rr * c, y + dy, zc + rr * s)) for rr, dy in ((r - t / 2, -t / 2), (r + t / 2, -t / 2),
                                                                       (r + t / 2, t / 2), (r - t / 2, t / 2))])
    for k in range(sides):
        a, b = pts[k], pts[(k + 1) % sides]
        mid = ((math.cos(2 * math.pi * (k + 0.5) / sides) * r), y, zc + math.sin(2 * math.pi * (k + 0.5) / sides) * r)
        for i in range(4):
            j = (i + 1) % 4
            m.face([a[i], a[j], b[j], b[i]], material, away_from=mid)


def prop_keepnet():
    """A keepnet, 2 m long along y, lying on the ground: black hoops (42 cm, smaller toward the closed end at -y) with
    the green mesh between them, see-through; at the open end (+y) the bank stick's metal bracket."""
    m = Mesh('prop_keepnet')
    black = mat('bfish_keepnet_hoop', '#1c1f1d', 0.1, 0.5)
    net = mat('bfish_keepnet_net', '#2f5a3c', 0.0, 0.9, alpha=0.55)
    metal = mat('bfish_keepnet_metal', '#8c9096', 0.8, 0.35)
    L, n, sides = 2.0, 7, 14
    ys = [L / 2 - L * i / (n - 1) for i in range(n)]
    rs = [0.21 - 0.04 * i / (n - 1) for i in range(n)]
    zc = rs[0] + 0.006                                 # (the mouth's hoop on the ground)
    rings = []
    for y, r in zip(ys, rs):
        hoop(m, y, zc - (rs[0] - r), r, 0.012, sides, black)
        rings.append([m.v((r * 0.97 * math.cos(2 * math.pi * k / sides), y,
                           zc - (rs[0] - r) + r * 0.97 * math.sin(2 * math.pi * k / sides))) for k in range(sides)])
    for i in range(n - 1):                             # the mesh, sagging a little between the hoops
        mid = []
        for k in range(sides):
            a = 2 * math.pi * k / sides
            r, y = (rs[i] + rs[i + 1]) / 2 * 0.9, (ys[i] + ys[i + 1]) / 2
            mid.append(m.v((r * math.cos(a), y, zc - (rs[0] - (rs[i] + rs[i + 1]) / 2) + r * math.sin(a))))
        for k in range(sides):
            k2 = (k + 1) % sides
            m.both([rings[i][k], rings[i][k2], mid[k2], mid[k]], net)
            m.both([mid[k], mid[k2], rings[i + 1][k2], rings[i + 1][k]], net)
    m.both(list(reversed(rings[-1])), net)             # the closed end
    tube(m, (0, ys[0], zc + rs[0]), (0, ys[0] + 0.12, zc + rs[0]), 0.012, 0.012, 6, metal)
    box(m, (-0.02, ys[0] + 0.1, zc + rs[0] - 0.02), (0.02, ys[0] + 0.14, zc + rs[0] + 0.02), metal)
    return m


def prop_livewell():
    """A livewell (70 x 45 x 48 cm): a pale blue tank, a white lid over its back half (+y) and the water showing in the
    front half, the aerator pump on the lid with its air hose going down into the water, grips on the ends."""
    m = Mesh('prop_livewell')
    tank = mat('bfish_livewell', '#7fa6bf', 0.0, 0.5)
    lid = mat('bfish_livewell_lid', '#eef0ec', 0.0, 0.45)
    water = mat('bfish_livewell_water', '#2e6f8e', 0.0, 0.1)
    dark = mat('bfish_livewell_pump', '#202326', 0.1, 0.6)
    AX, AY, R, K, H = 0.35, 0.225, 0.04, 4, 0.48
    walls = [rrect(AX - 0.015, AY - 0.015, R - 0.01, K, 0.0), rrect(AX, AY, R, K, 0.03), rrect(AX, AY, R, K, H)]
    ids = loft(m, walls, tank, lambda b, c: (c[0], c[1], 0.0))
    cap(m, ids[0], tank, -1)
    rim = rrect(AX - 0.025, AY - 0.025, R - 0.015, K, H)
    loft(m, [rrect(AX, AY, R, K, H), rim], tank, lambda b, c: (0.0, 0.0, 1.0))
    inner = loft(m, [rim, rrect(AX - 0.025, AY - 0.025, R - 0.015, K, H - 0.07)], tank, lambda b, c: (-c[0], -c[1], 0.0))
    cap(m, inner[-1], water, 1)
    box(m, (-AX - 0.006, 0.0, H), (AX + 0.006, AY + 0.006, H + 0.03), lid)
    box(m, (-0.09, 0.05, H + 0.03), (0.09, 0.17, H + 0.11), dark)
    tube(m, (0.04, 0.05, H + 0.07), (0.04, -0.08, H + 0.07), 0.008, 0.008, 6, dark)
    tube(m, (0.04, -0.08, H + 0.078), (0.04, -0.08, H - 0.12), 0.008, 0.008, 6, dark, axis='z')
    for x0 in (-AX - 0.025, AX):
        box(m, (x0, -0.07, H - 0.12), (x0 + 0.025, 0.07, H - 0.09), dark)
    return m


def pack_ice():
    """A bag of ice (2.5 kg, 32 x 22 x 10 cm): a frosted bag, fuller in the middle, tied off at one end (+x), with a
    blue band printed round it."""
    m = Mesh('pack_ice')
    bag = mat('bfish_pack_ice', '#dcecf4', 0.0, 0.25)
    band = mat('bfish_pack_ice_band', '#2d6fb7', 0.0, 0.5)
    rings = [rrect(0.14, 0.09, 0.04, 3, 0.0), rrect(0.16, 0.11, 0.05, 3, 0.03), rrect(0.16, 0.11, 0.05, 3, 0.07),
             rrect(0.13, 0.085, 0.04, 3, 0.10)]
    ids = loft(m, rings, bag, lambda b, c: (c[0], c[1], 0.0))
    cap(m, ids[0], bag, -1)
    cap(m, ids[-1], bag, 1)
    box(m, (-0.045, -0.086, 0.1), (0.045, 0.086, 0.104), band)
    for sy in (-1, 1):
        box(m, (-0.045, sy * 0.11 - 0.003, 0.03), (0.045, sy * 0.11 + 0.003, 0.07), band)
    tube(m, (0.155, 0, 0.05), (0.205, 0, 0.05), 0.022, 0.008, 6, bag, axis='x')
    return m


BOXES = {'freezer': prop_freezer, 'keepnet': prop_keepnet, 'livewell': prop_livewell}


# ---------------------------------------------------------------------------------------------------------------
# camp gear (lua/ge/extensions/beamngFishing/camp.lua): a bank stick, a storm lantern and a minnow trap as items
# (build_props.py), each standing on z = 0; live minnows' bait bucket and icon; and the game's models core.lua places
# by them: the bite bell on a rod's tip, a lit lantern's glowing globe, the soil a dig throws up.

EMISSIVE = {}               # material -> how bright it glows (nits: build.py's emissiveIntensityNits)
LANTERN_GLOBE = 0.165       # m: the lantern's globe's middle over its foot (its box's middle: lanterns.lua FLAME_UP)


def glow_mat(name, color, nits, alpha=1.0):
    """A material that gives light of its own (emissive), as the game's screens and lamps."""
    mat(name, color, 0.0, 0.5, alpha)
    EMISSIVE[name] = nits
    return name


def strut(m, p0, p1, r, sides, material):
    """A thin round bar from p0 to p1 in any direction (tube() runs along an axis)."""
    d = sub(p1, p0)
    ln = math.sqrt(dot(d, d))
    d = (d[0] / ln, d[1] / ln, d[2] / ln)
    a = (1.0, 0.0, 0.0) if abs(d[0]) < 0.9 else (0.0, 1.0, 0.0)
    u = (d[1] * a[2] - d[2] * a[1], d[2] * a[0] - d[0] * a[2], d[0] * a[1] - d[1] * a[0])
    lu = math.sqrt(dot(u, u))
    u = (u[0] / lu, u[1] / lu, u[2] / lu)
    w = (d[1] * u[2] - d[2] * u[1], d[2] * u[0] - d[0] * u[2], d[0] * u[1] - d[1] * u[0])
    rings = []
    for p in (p0, p1):
        ring_ids = []
        for k in range(sides):
            t = 2 * math.pi * (k + 0.5) / sides
            off = tuple(r * (math.cos(t) * u[i] + math.sin(t) * w[i]) for i in range(3))
            ring_ids.append(m.v(add(p, off)))
        rings.append(ring_ids)
    mid = centre([p0, p1])
    for k in range(sides):
        k2 = (k + 1) % sides
        m.face([rings[0][k], rings[0][k2], rings[1][k2], rings[1][k]], material, away_from=mid)


def arc(m, c, rx, rz, a0, a1, n, r, material):
    """A wire bent on an arc in the xz plane round c (a lantern's bail, a bucket's handle)."""
    angles = [a0 + (a1 - a0) * k / n for k in range(n + 1)]
    pts = [add(c, (rx * math.cos(a), 0, rz * math.sin(a))) for a in angles]
    for p, q in zip(pts, pts[1:]):
        strut(m, p, q, r, 4, material)


def camp_rest():
    """A bank stick, 90 cm: a pointed stake, a brass collar, a rubber V the rod lies in (its tips the top: camp.lua's
    FORK_DROP under them)."""
    m = Mesh('camp_rest')
    stick = mat('bfish_rest_stick', '#3a4434', 0.6, 0.4)
    brass = mat('bfish_brass', '#c9a23a', 1.0, 0.3)
    rubber = mat('bfish_rest_fork', '#1c1c1e', 0.0, 0.8)
    tube(m, (0, 0, 0.0), (0, 0, 0.09), 0.002, 0.011, 6, stick, cap0=False, axis='z')     # the point
    tube(m, (0, 0, 0.09), (0, 0, 0.79), 0.011, 0.011, 6, stick, axis='z')
    tube(m, (0, 0, 0.79), (0, 0, 0.815), 0.015, 0.015, 8, brass, axis='z')
    for s in (-1, 1):
        strut(m, (0, 0, 0.812), (s * 0.045, 0, 0.9), 0.007, 6, rubber)                   # the V's arms
    return m


def camp_lantern():
    """A storm lantern, 33 cm: a red tank, side tubes up to a top plate, a smoky glass globe (lit: lantern_glow over
    it), a cap and a wire bail."""
    m = Mesh('camp_lantern')
    red = mat('bfish_lantern_red', '#a3261c', 0.5, 0.45)
    wire = mat('bfish_lantern_wire', '#5a5e62', 0.9, 0.4)
    glass = mat('bfish_lantern_glass', '#bfb38e', 0.0, 0.15)
    g = LANTERN_GLOBE
    tube(m, (0, 0, 0), (0, 0, 0.012), 0.072, 0.075, 12, red, axis='z')                  # the foot's rim
    tube(m, (0, 0, 0.012), (0, 0, 0.07), 0.075, 0.066, 12, red, axis='z')               # the tank
    tube(m, (0, 0, 0.07), (0, 0, 0.09), 0.045, 0.045, 10, wire, axis='z')               # the burner's collar
    sphere(m, (0, 0, g), 0.058, glass, rings=6, segs=12, squash=(1.0, 1.0, 1.2))
    for s in (-1, 1):
        tube(m, (s * 0.068, 0, 0.06), (s * 0.068, 0, 0.25), 0.006, 0.006, 6, red, axis='z')
    tube(m, (0, 0, 0.235), (0, 0, 0.252), 0.072, 0.072, 12, red, axis='z')              # the top plate
    tube(m, (0, 0, 0.252), (0, 0, 0.285), 0.05, 0.022, 10, red, axis='z')               # the cap
    arc(m, (0, 0, 0.25), 0.068, 0.075, 0.0, math.pi, 8, 0.0028, wire)                   # the bail
    return m


def camp_trap():
    """A minnow trap, 42 cm, lying along y: a galvanised wire cylinder, a funnel at each end, dark seams, a ring on top
    for its cord."""
    m = Mesh('camp_trap')
    zinc = mat('bfish_trap', '#8b9196', 0.8, 0.45)
    dark = mat('bfish_trap_dark', '#3d4246', 0.6, 0.6)
    R, L, F = 0.11, 0.15, 0.06
    tube(m, (0, -L, R), (0, L, R), R, R, 12, zinc, cap0=False, cap1=False)
    for s in (-1, 1):
        tube(m, (0, s * L, R), (0, s * (L + F), R), R, 0.03, 12, zinc, cap0=False, cap1=True)   # the funnels
        tube(m, (0, s * 0.075 - 0.004, R), (0, s * 0.075 + 0.004, R), R * 1.02, R * 1.02, 12, dark, cap0=False,
             cap1=False)
    tube(m, (0, -0.005, R), (0, 0.005, R), R * 1.035, R * 1.035, 12, dark, cap0=False, cap1=False)     # the clip
    ring(m, (0, 0, 2 * R + 0.014), 0.008, 0.013, 8, dark, plane='xz')
    return m


def camp_boat():
    """The inflatable boat packed away: a fat grey duffel, 95 cm, its ends gathered, two dark straps with carrying loops,
    the oars' blades and the outboard's cowl out of its top."""
    m = Mesh('camp_boat')
    cloth = mat('bfish_boat_bag', '#59636a', 0.0, 0.85)
    strap = mat('bfish_boat_strap', '#22262a', 0.0, 0.8)
    cowl = mat('bfish_motor_cowl', '#23415c', 0.1, 0.35)
    band = mat('bfish_motor_band', '#e6e3da', 0.0, 0.4)
    wood = mat('bfish_boat_plank', '#b08d60', 0.0, 0.7)
    rings = []
    for y, r, sag in ((-0.475, 0.09, 0.03), (-0.44, 0.165, 0.01), (-0.36, 0.195, 0.0), (-0.12, 0.205, 0.0),
                      (0.12, 0.205, 0.0), (0.36, 0.195, 0.0), (0.44, 0.165, 0.01), (0.475, 0.09, 0.03)):
        ring_ = []
        for k in range(16):                                  # (flat where it lies on the ground)
            a = 2 * math.pi * k / 16
            wob = 1.0 + 0.035 * math.sin(3 * a + y * 9)
            ring_.append((r * wob * math.cos(a) * 1.12, y, max(0.0, 0.185 - sag + r * wob * math.sin(a) * 0.95)))
        rings.append([m.v(p) for p in ring_])
    for i in range(len(rings) - 1):
        for k in range(16):
            m.face([rings[i][k], rings[i][(k + 1) % 16], rings[i + 1][(k + 1) % 16], rings[i + 1][k]], cloth,
                   away_from=(0.0, 0.0, 0.18), smooth=True)
    for ring_ in (rings[0], rings[-1]):
        m.face(ring_, strap, away_from=(0.0, 0.0, 0.18))
    for y in (-0.22, 0.22):                                   # the straps round it, each with a loop to carry it by
        pts = []
        for k in range(17):
            a = 2 * math.pi * k / 16
            pts.append((0.235 * math.cos(a), y, max(0.004, 0.185 + 0.202 * math.sin(a))))
        for p, q in zip(pts, pts[1:]):
            strut(m, p, q, 0.011, 5, strap)
        arc(m, (0.0, y, 0.375), 0.075, 0.085, 0.0, math.pi, 8, 0.011, strap)
    box(m, (-0.17, -0.10, 0.34), (-0.115, 0.10, 0.40), cowl)
    box(m, (-0.172, -0.10, 0.362), (-0.113, 0.10, 0.374), band)
    for x in (0.115, 0.165):                                  # the oars, strapped along it
        tube(m, (x, -0.52, 0.355), (x, 0.38, 0.355), 0.014, 0.014, 7, wood)
        box(m, (x - 0.02, -0.60, 0.346), (x + 0.02, -0.40, 0.364), wood)
    return m


def pack_minnow():
    m = Mesh('pack_minnow')
    can(m, 0.065, 0.13, mat('bfish_pack_minnow', '#3d7a5c', 0.0, 0.45),
        mat('bfish_pack_minnow_lid', '#e8e4da', 0.0, 0.5))
    arc(m, (0, 0, 0.12), 0.066, 0.06, 0.0, math.pi, 6, 0.0025, mat('bfish_lantern_wire', '#5a5e62', 0.9, 0.4))
    return m


def prop_minnow():
    """Live minnows, for the icon: three small roach."""
    m = Mesh('icon_minnow')
    for dx, dz, a in ((0.0, 0.0, 0.0), (0.2, 0.14, 0.3), (-0.16, 0.24, -0.25)):
        f = fish('roach')
        f.transform(lambda p, dx=dx, dz=dz, a=a: add(rot_y((p[0] * 0.5, p[1] * 0.5, p[2] * 0.5), a), (dx, 0.0, dz)))
        m.merge(f)
    return m


def bite_bell():
    """The bite bell clipped under a rod's tip (its origin, where it hangs): a little brass bell and its clapper."""
    m = Mesh('bell')
    brass = mat('bfish_brass', '#c9a23a', 1.0, 0.3)
    dark = mat('bfish_trap_dark', '#3d4246', 0.6, 0.6)
    tube(m, (0, 0, 0.0), (0, 0, -0.012), 0.0018, 0.0018, 4, brass, axis='z')               # the clip
    tube(m, (0, 0, -0.012), (0, 0, -0.032), 0.006, 0.014, 10, brass, cap0=True, cap1=False, axis='z')
    octa(m, (0, 0, -0.034), 0.004, dark)                                                  # the clapper
    return m


def lantern_glow():
    """A lit lantern's globe (its origin the globe's middle: placed over the item's own), glowing, the flame in it."""
    m = Mesh('lantern_glow')
    sphere(m, (0, 0, 0), 0.061, glow_mat('bfish_lantern_lit', '#ffc874', 450, alpha=0.6), rings=6, segs=12,
           squash=(1.0, 1.0, 1.2))
    octa(m, (0, 0, -0.012), 0.011, glow_mat('bfish_lantern_flame', '#fff0b8', 3000), squash=2.2)
    return m


def dirt():
    """Soil thrown up by a dig (an effect, as the splash: clods flung out and up)."""
    m = Mesh('dirt')
    soil = mat('bfish_soil', '#4a3524', 0.0, 0.95)
    for k in range(9):
        a = 2 * math.pi * k / 9 + hash01(k, 5) * 0.5
        r = 0.08 + 0.18 * hash01(k, 6)
        octa(m, (r * math.cos(a), r * math.sin(a), 0.05 + 0.25 * hash01(k, 7)), 0.02 + 0.02 * hash01(k, 8), soil)
    return m


CAMP = {'rest': camp_rest, 'lantern': camp_lantern, 'trap': camp_trap, 'boat': camp_boat}
PACKS['minnow'] = pack_minnow
BAIT_PROPS['minnow'] = prop_minnow


def camp_meshes():
    """The game's models for the camp gear (game_meshes)."""
    return {'bell': bite_bell(), 'lantern_glow': lantern_glow(), 'dirt': dirt()}
