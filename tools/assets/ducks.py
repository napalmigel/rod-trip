"""The ducks on the water: a mallard drake and hen, afloat (the waterline at z = 0, their way +y), each a body and a head of
its own (ducks.lua turns the head, tucks it away to sleep, and tips the whole bird up to feed). Solids of round bones run
together, as the gloves are (hands.py), painted from the side.

    .venv/Scripts/python.exe tools/assets/ducks.py      # paints the textures; build.py writes the models
"""
import os

import numpy as np

import shapes
from hands import _noise, _segment, _smin, surface

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.normpath(os.path.join(HERE, '..', '..', 'mod', 'beamng_fishing', 'art', 'shapes', 'beamngFishing', 'ducks'))
TEX = '/art/shapes/beamngFishing/ducks/'
STEP = 0.0085                                       # m: the grid (they're seen from metres away)
NECK = (0.0, 0.140, 0.065)                          # where the head turns (ducks.lua's HEAD_AT)
BODY_Y, BODY_Z = (-0.290, 0.240), (-0.080, 0.170)   # what the body's texture spans, seen from the side
HEAD_Y, HEAD_Z = (0.100, 0.310), (0.040, 0.260)     # ... and the head's


def _capsule(p, a, b, r0, r1):
    t, d = _segment(p, np.array(a, float), np.array(b, float))
    return d - (r0 + (r1 - r0) * t)


def _flat(p, z, x):
    """Points squeezed for a capsule wider (x) or flatter (z) than round, about height z0."""
    q = p.copy()
    q[..., 0] = q[..., 0] / x
    q[..., 2] = z[0] + (q[..., 2] - z[0]) / z[1]
    return q


def _body(p):
    d = _capsule(_flat(p, (0.03, 0.92), 1.0), (0, -0.115, 0.040), (0, 0.075, 0.030), 0.070, 0.086)
    d = _smin(d, _capsule(p, (0, 0.080, 0.035), (0, 0.140, 0.050), 0.078, 0.058), 0.03)            # the breast
    d = _smin(d, _capsule(_flat(p, (0.075, 0.5), 1.5), (0, -0.150, 0.065), (0, -0.262, 0.105), 0.040, 0.010), 0.03)   # the tail
    d = _smin(d, _capsule(p, (0, 0.050, 0.062), (0, -0.170, 0.080), 0.060, 0.034), 0.02)           # the back
    for s in (1, -1):                                                                              # the folded wings
        w = _capsule(_flat(p, (0.075, 1.25), 0.75), (s * 0.085, 0.050, 0.064), (s * 0.026, -0.205, 0.094), 0.042, 0.012)
        d = _smin(d, w, 0.014)
    return d


def _head(p):
    d = _capsule(p, (0, 0.135, 0.055), (0, 0.166, 0.150), 0.041, 0.027)
    d = _smin(d, _capsule(p, (0, 0.166, 0.150), (0, 0.178, 0.196), 0.027, 0.033), 0.02)
    d = _smin(d, _capsule(p, (0, 0.176, 0.203), (0, 0.205, 0.198), 0.035, 0.026), 0.015)
    return d


def _bill(p):
    q = _flat(p, (0.187, 0.62), 1.25)
    return _capsule(q, (0, 0.215, 0.191), (0, 0.284, 0.182), 0.0150, 0.0135)


def _skin(name, field, lo, hi, material, span_y, span_z, step=STEP):
    verts, quads = surface(field, lo, hi, step)
    m = shapes.Mesh(name)
    for x, y, z in verts:
        m.v((x, y, z), ((y - span_y[0]) / (span_y[1] - span_y[0]), (z - span_z[0]) / (span_z[1] - span_z[0])))
    for q in quads:
        m.smooth.add(len(m.faces))
        m.faces.append((list(q), material))
    return m


def meshes():
    out = {}
    for who, bill in (('drake', '#a8983c'), ('hen', '#9a5a26')):
        body = shapes.tex_mat(f'bfish_duck_{who}', TEX + f'{who}.color.png', 0.0, 0.75)
        head = shapes.tex_mat(f'bfish_duck_{who}_head', TEX + f'{who}_head.color.png', 0.0, 0.38 if who == 'drake' else 0.75)
        beak = shapes.mat(f'bfish_duck_{who}_bill', bill, rough=0.45)
        out[f'duck_{who}'] = _skin(f'duck_{who}', _body, (-0.13, -0.30, -0.08), (0.13, 0.23, 0.17), body, BODY_Y, BODY_Z)
        h = _skin(f'duck_{who}_head', _head, (-0.06, 0.08, 0.0), (0.06, 0.25, 0.26), head, HEAD_Y, HEAD_Z, 0.006)
        h.merge(_skin('bill', _bill, (-0.04, 0.18, 0.15), (0.04, 0.31, 0.22), beak, HEAD_Y, HEAD_Z, 0.005))
        for s in (1, -1):
            shapes.sphere(h, (s * 0.0268, 0.196, 0.2095), 0.0058, shapes.EYE_BLACK, rings=5, segs=8)
        h.transform(lambda p: tuple(p[i] - NECK[i] for i in range(3)))     # (its origin is where it turns)
        out[f'duck_{who}_head'] = h
    return out


# ---------------------------------------------------------------------------------------------------------------
# the plumage

def _col(h):
    return np.array(shapes.rgb(h))


def _mix(a, b, t):
    t = np.clip(t, 0, 1)[..., None]
    return a * (1 - t) + b * t


def _scallops(y, z, w, h, seed):
    """Feathers in rows like roof tiles, their round ends to the tail: 0 at a feather's middle, 1 at its edge."""
    row = np.floor(z / h)
    u = ((y / w + 0.5 * (row % 2)) % 1) - 0.5
    v = (z / h) % 1
    return np.clip(np.sqrt((u * 1.7) ** 2 + ((v - 0.15) * 1.0) ** 2) * 1.25, 0, 1)


def paint():
    from PIL import Image
    os.makedirs(OUT, exist_ok=True)

    def grid(sy, sz, w, h):
        v, u = np.mgrid[0:h, 0:w]
        return sy[0] + (u + 0.5) / w * (sy[1] - sy[0]), sz[1] - (v + 0.5) / h * (sz[1] - sz[0])

    def save(c, name):
        Image.fromarray((np.clip(c, 0, 1) * 255 + 0.5).astype('uint8')).save(os.path.join(OUT, name))

    def noise(shape, cells, seed):
        n = 1024
        return _noise(n, cells, seed)[:shape[0], :shape[1]]

    y, z = grid(BODY_Y, BODY_Z, 1024, 512)
    wob = (noise(y.shape, 24, 3) - 0.5) * 0.016
    fine = noise(y.shape, 256, 4) - 0.5
    soft = lambda x, w=0.006: np.clip(x / w + 0.5, 0, 1)
    wing = soft(z - (0.056 + 0.10 * (0.0 - y) * 0.35) + wob * 0.5) * soft(0.095 - y + wob)          # over the flank
    sy, sz = y + 0.4 * (z - 0.066), z + 0.22 * (y + 0.1) + 0.3 * wob       # (the blue in the wing: a slanting patch)
    spec = soft(sz - 0.061, 0.004) * soft(0.075 - sz, 0.004) * soft(sy + 0.128, 0.004) * soft(-0.078 - sy, 0.004)
    edge = soft(sz - 0.058, 0.004) * soft(0.078 - sz, 0.004) * soft(sy + 0.136, 0.004) * soft(-0.070 - sy, 0.004) * 0.85
    # the drake: a chestnut breast, grey flanks finely barred, a brown back, a black stern, a white tail
    bars = 0.5 + 0.5 * np.sin((y + 0.35 * z + wob) * 900 + 5 * noise(y.shape, 40, 6))
    c = _mix(_col('#b9b6b0') * np.ones((*y.shape, 1)), _col('#8f8b85'), bars * 0.7)
    c = _mix(c, _col('#6b6058') * (0.85 + 0.35 * _scallops(y, z, 0.034, 0.020, 1))[..., None], wing)
    c = _mix(c, _col('#4a261a') * (0.9 + 0.5 * fine)[..., None], soft(y - (0.098 - 0.25 * (z - 0.02)) + wob, 0.012))
    c = _mix(c, _col('#14151a') * np.ones((*y.shape, 1)), soft(-0.158 - y + 0.25 * (0.06 - z) * (z < 0.06) + wob, 0.006) * (1 - wing * 0.6))
    c = _mix(c, _col('#e8e4da') * np.ones((*y.shape, 1)), soft(-0.222 - y + wob, 0.008))
    c = _mix(c, _col('#f0ece2') * np.ones((*y.shape, 1)), edge)
    c = _mix(c, _col('#27409a') * np.ones((*y.shape, 1)), spec)
    save(c * (0.94 + 0.25 * fine)[..., None], 'drake.color.png')
    # the hen: brown all over, every feather dark in its middle and pale at its edge
    f = _scallops(y + wob * 1.4, z + wob * 0.7, 0.021, 0.0115, 2)
    c = _mix(_col('#4a3521') * np.ones((*y.shape, 1)), _col('#94744a'), (f - 0.25) * 1.5 + 0.8 * fine)
    c = _mix(c, _col('#4d3a27') * np.ones((*y.shape, 1)), wing * 0.45)
    c = _mix(c, _col('#b89a6c') * np.ones((*y.shape, 1)), soft(-0.012 - z + wob, 0.03) * 0.6)
    c = _mix(c, _col('#c9b48c') * np.ones((*y.shape, 1)), soft(-0.232 - y + wob, 0.012) * 0.7)
    c = _mix(c, _col('#f0ece2') * np.ones((*y.shape, 1)), edge)
    c = _mix(c, _col('#27409a') * np.ones((*y.shape, 1)), spec)
    save(c * (0.94 + 0.3 * fine)[..., None], 'hen.color.png')

    y, z = grid(HEAD_Y, HEAD_Z, 512, 512)
    wob = (noise(y.shape, 24, 13) - 0.5) * 0.004
    fine = noise(y.shape, 256, 14) - 0.5
    sheen = noise(y.shape, 9, 15)
    up = z - 0.35 * (y - 0.15)                                             # (the collar lies a little askew)
    c = _mix(_col('#0d3b26') * np.ones((*y.shape, 1)), _col('#1f7a4a'), sheen * 0.9 + 0.3 * fine)
    c = _mix(c, _col('#1b2a5e') * np.ones((*y.shape, 1)), soft(0.150 - z, 0.05) * 0.35)
    c = _mix(c, _col('#ece8de') * np.ones((*y.shape, 1)), soft(0.112 - up + wob, 0.003))
    c = _mix(c, _col('#4a261a') * (0.9 + 0.5 * fine)[..., None], soft(0.101 - up + wob, 0.003))
    save(c, 'drake_head.color.png')
    streak = 0.5 + 0.5 * np.sin((z + 0.6 * y) * 1500 + 8 * noise(y.shape, 30, 16))
    c = _mix(_col('#a98a5c') * np.ones((*y.shape, 1)), _col('#5a4128'), streak * 0.75)
    c = _mix(c, _col('#33241a') * np.ones((*y.shape, 1)), soft(z - 0.222 + wob, 0.008))              # the crown ...
    c = _mix(c, _col('#33241a') * np.ones((*y.shape, 1)), np.exp(-((z - 0.206 + 0.15 * (y - 0.2)) / 0.0042) ** 2))   # ... the eye's stripe
    save(c * (0.95 + 0.3 * fine)[..., None], 'hen_head.color.png')
    print('ducks painted ->', OUT)


if __name__ == '__main__':
    paint()
