"""The camp's furniture, built in code as shapes.py's things are: a folding chair, a fire bowl with its grate, a bundle of
firewood, a canvas ridge tent (rolled in its bag, and pitched, a sleeping bag in it), and what shows only while a fire
burns: its logs, its embers, a fish on the grate. Metres, Z up, standing on z = 0; the chair faces +y, the tent's door
too. Its cloth, bark and steel are photographs (camp_textures.py)."""
import math

from shapes import (Mesh, add, glow_mat, hash01, lathe, mat, pipe, sphere, tex_mat, torus)
import shapes

TEX = '/art/shapes/beamngFishing/camp/'
CANVAS = tex_mat('bfish_camp_canvas', TEX + 'canvas.color.png', rough=0.95)
SEAT = tex_mat('bfish_camp_seat', TEX + 'seat.color.png', rough=0.92)
BARK = tex_mat('bfish_camp_bark', TEX + 'bark.color.png', rough=0.95)
CUT = tex_mat('bfish_camp_cut', TEX + 'cut.color.png', rough=0.85)
CHAR = tex_mat('bfish_camp_char', TEX + 'char.color.png', rough=0.98)
STEEL = tex_mat('bfish_camp_steel', TEX + 'steel.color.png', metallic=0.55, rough=0.62)
QUILT = tex_mat('bfish_camp_quilt', TEX + 'quilt.color.png', rough=0.8)
GRILLED = tex_mat('bfish_camp_grilled', TEX + 'grilled.color.png', rough=0.45)
TUBE = mat('bfish_camp_tube', '#2c2f31', 0.7, 0.38)
RUBBER = mat('bfish_camp_rubber', '#17181a', rough=0.8)
ROPE = mat('bfish_camp_rope', '#b9a67a', rough=0.95)
POLE = tex_mat('bfish_camp_pole', TEX + 'cut.color.png', rough=0.7)
SHEET = mat('bfish_camp_groundsheet', '#23272a', rough=0.6)
PILLOW = mat('bfish_camp_pillow', '#a9a596', rough=0.95)
EMBER = glow_mat('bfish_camp_ember', '#ff5a14', 260)
for _name in ('canvas', 'seat', 'bark', 'char', 'steel', 'quilt'):
    shapes.NORMALS['bfish_camp_' + _name] = f'{TEX}{_name}.normal.png'


def sheet(m, fn, nu, nv, material, tile=0.5, thick=0.003, back=None):
    """Cloth: fn(u, v) -> a point, u and v 0..1; both sides, a hair apart, shaded smooth. tile: m a texture repeat."""
    pts = [[fn(i / nu, j / nv) for j in range(nv + 1)] for i in range(nu + 1)]

    def dist(a, b):
        return math.sqrt(sum((a[k] - b[k]) ** 2 for k in range(3)))
    # UVs along the cloth itself, so that the weave isn't stretched
    us = [0.0]
    for i in range(nu):
        us.append(us[-1] + dist(pts[i][nv // 2], pts[i + 1][nv // 2]))
    vs = [0.0]
    for j in range(nv):
        vs.append(vs[-1] + dist(pts[nu // 2][j], pts[nu // 2][j + 1]))
    for side in (1, -1):
        ids = []
        for i in range(nu + 1):
            row = []
            for j in range(nv + 1):
                a, b = pts[max(0, i - 1)][j], pts[min(nu, i + 1)][j]
                c, d = pts[i][max(0, j - 1)], pts[i][min(nv, j + 1)]
                e, f = shapes.sub(b, a), shapes.sub(d, c)
                n = (e[1] * f[2] - e[2] * f[1], e[2] * f[0] - e[0] * f[2], e[0] * f[1] - e[1] * f[0])
                ln = math.sqrt(shapes.dot(n, n)) or 1.0
                p = tuple(pts[i][j][k] + side * n[k] / ln * thick / 2 for k in range(3))
                row.append(m.v(p, (us[i] / tile, vs[j] / tile)))
            ids.append(row)
        for i in range(nu):
            for j in range(nv):
                q = [ids[i][j], ids[i + 1][j], ids[i + 1][j + 1], ids[i][j + 1]]
                m.smooth.add(len(m.faces))
                m.faces.append((q if side > 0 else q[::-1], material if side > 0 or not back else back))


def chair():
    """A folding camp chair: steel tube, a sagging canvas seat and back, cloth armrests."""
    m = Mesh('camp_chair')
    r = 0.0105
    for sx in (-1, 1):
        x = 0.285 * sx
        pipe(m, [(x, 0.27, 0.012), (x, 0.02, 0.215), (x * 0.97, -0.21, 0.405), (x * 0.95, -0.30, 0.66), (x * 0.95, -0.365, 0.885)],
             r, TUBE, 10)
        pipe(m, [(x * 1.02, -0.29, 0.012), (x * 1.02, 0.02, 0.225), (x * 1.0, 0.255, 0.425)], r, TUBE, 10)
        pipe(m, [(x * 1.0, 0.255, 0.425), (x * 1.03, 0.262, 0.52), (x * 1.03, 0.255, 0.625)], r, TUBE, 10)
        for p in ((x, 0.27, 0.014), (x * 1.02, -0.29, 0.014)):
            sphere(m, p, 0.017, RUBBER, rings=5, segs=10, squash=(1, 1, 0.8))
        sphere(m, (x * 0.95, -0.365, 0.887), 0.0135, RUBBER, rings=5, segs=10)
        sphere(m, (x * 1.01, 0.02, 0.22), 0.0125, TUBE, rings=5, segs=10)
        # the armrest: a strap of cloth from the front post to the back one
        sheet(m, lambda u, v, sx=sx: ((0.293 + 0.055 * (v - 0.5)) * sx, 0.262 - 0.575 * u,
                                      0.628 - 0.030 * math.sin(math.pi * u) + 0.030 * u), 10, 3, SEAT, 0.35)
    # crossed under the seat, front and back
    for y, z in ((0.262, 0.42), (-0.26, 0.36)):
        pipe(m, [(-0.285, y, 0.02), (0.285, y - 0.02, z)], r * 0.9, TUBE, 8)
        pipe(m, [(0.285, y + 0.012, 0.02), (-0.285, y - 0.008, z)], r * 0.9, TUBE, 8)

    def seat(u, v):
        x = (u - 0.5) * 0.55
        sag = 0.075 * (1 - (2 * u - 1) ** 2) * (0.55 + 0.45 * math.sin(math.pi * min(1, v * 1.15)))
        return (x, 0.255 - 0.47 * v, 0.432 - 0.026 * v - sag)

    def back(u, v):
        x = (u - 0.5) * (0.545 - 0.01 * v)
        y0, z0 = -0.215 - 0.155 * v ** 0.9, 0.405 + 0.475 * v
        return (x, y0 - 0.055 * (1 - (2 * u - 1) ** 2) * math.sin(math.pi * (0.12 + 0.8 * v)), z0)
    sheet(m, seat, 14, 12, SEAT, 0.35, 0.004)
    sheet(m, back, 14, 12, SEAT, 0.35, 0.004)
    # the hems
    pipe(m, [seat(k / 12, 0) for k in range(13)], 0.006, SEAT, 6)
    pipe(m, [back(k / 12, 1) for k in range(13)], 0.006, SEAT, 6)
    return m


def fire():
    """A fire bowl on three legs, its grate on top: rusted steel."""
    m = Mesh('camp_fire')
    outer = [(0.115, 0.0), (0.116, 0.09), (0.135, 0.165), (0.180, 0.235), (0.245, 0.279), (0.300, 0.294), (0.303, 0.300)]
    inner = [(0.303, 0.300), (0.299, 0.286), (0.248, 0.270), (0.186, 0.226), (0.144, 0.158), (0.126, 0.085), (0.125, 0.0)]
    lathe(m, (0, 0, 0), outer, STEEL, sides=32, axis='z', vtile=0.3)
    # (the inside faces in: the profile's faces turned over)
    before = len(m.faces)
    lathe(m, (0, 0, 0), inner, STEEL, sides=32, axis='z', vtile=0.3)
    m.faces[before:] = [(list(reversed(idx)), mt) for idx, mt in m.faces[before:]]
    for k in range(3):
        a = 2 * math.pi * k / 3 + 0.5
        c, s = math.cos(a), math.sin(a)
        pipe(m, [(0.17 * c, 0.17 * s, 0.165), (0.225 * c, 0.225 * s, 0.09), (0.265 * c, 0.265 * s, 0.006)], 0.0125, STEEL, 10)
        sphere(m, (0.265 * c, 0.265 * s, 0.008), 0.018, STEEL, rings=5, segs=10, squash=(1, 1, 0.45))
    for sx in (-1, 1):                                          # two handles on the rim
        pipe(m, [(sx * 0.292, -0.055, 0.293), (sx * 0.338, -0.045, 0.300), (sx * 0.338, 0.045, 0.300), (sx * 0.292, 0.055, 0.293)],
             0.0065, STEEL, 8)
    # the grate, on four pegs
    torus(m, (0, 0, 0.350), 0.255, 0.0055, TUBE, axis='z', seg=36, sides=8)
    for k in range(4):
        a = math.pi / 4 + math.pi / 2 * k
        pipe(m, [(0.262 * math.cos(a), 0.262 * math.sin(a), 0.292), (0.255 * math.cos(a), 0.255 * math.sin(a), 0.350)], 0.005, TUBE, 6)
    for k in range(-6, 7):
        x = k * 0.037
        y = math.sqrt(max(0.0, 0.253 ** 2 - x * x))
        pipe(m, [(x, -y, 0.352), (x, y, 0.352)], 0.0032, TUBE, 6)
    return m


def _split_log(m, at, length, r, turn, seed):
    """A quarter of a round log along x: bark on its arc, clean wood on its two split faces, rings on its ends."""
    n = 6
    arcs = [turn + math.pi / 2 * k / n for k in range(n + 1)]
    ring = [(0.0, 0.0)] + [((r * (1 + 0.05 * (hash01(seed, k) - 0.5))) * math.cos(a), r * (1 + 0.05 * (hash01(seed, k) - 0.5)) * math.sin(a))
                           for k, a in enumerate(arcs)]
    x0, x1 = -length / 2, length / 2
    skew = 0.006 * (hash01(seed, 99) - 0.5)

    def p(x, q):
        return add(at, (x, q[0] + skew * x * 8, q[1]))
    mid = p(0, (r * 0.45 * math.cos(turn + math.pi / 4), r * 0.45 * math.sin(turn + math.pi / 4)))
    for k in range(1, n + 1):                                   # the bark
        u0, u1 = (k - 1) / n * 0.5, k / n * 0.5
        m.face([m.v(p(x0, ring[k]), (u0, 0)), m.v(p(x1, ring[k]), (u0, length / 0.22)), m.v(p(x1, ring[k + 1]), (u1, length / 0.22)),
                m.v(p(x0, ring[k + 1]), (u1, 0))], BARK, away_from=mid)
    for a, b in ((0, 1), (n + 1, 0)):                           # the split faces: along the grain
        m.face([m.v(p(x0, ring[a]), (0.02, 0.1 + 0.3 * hash01(seed, a))), m.v(p(x1, ring[a]), (0.98, 0.1 + 0.3 * hash01(seed, a))),
                m.v(p(x1, ring[b]), (0.98, 0.42)), m.v(p(x0, ring[b]), (0.02, 0.42))], CUT, away_from=mid)
    for x in (x0, x1):                                          # the ends: the rings are in the texture's upper half
        ids = [m.v(p(x, q), (0.25 + 0.24 * q[0] / r, 0.75 + 0.24 * q[1] / r)) for q in ring]
        m.face(ids, CUT, away_from=mid)


def wood():
    """A bundle of split logs, tied with two turns of rope."""
    m = Mesh('camp_wood')
    k = 0
    for row, count in enumerate((3, 3, 2)):
        for i in range(count):
            y = (i - (count - 1) / 2) * 0.078
            z = 0.012 + row * 0.056
            turn = [0.15, 1.65, 0.05][i % 3] if row % 2 == 0 else [1.5, 0.1, 1.7][i % 3]
            dy = -0.030 if math.cos(turn + 0.78) > 0 else 0.030
            _split_log(m, (0.010 * (hash01(row, i) - 0.5), y + dy, z), 0.36 + 0.03 * (hash01(i, row) - 0.5), 0.064, turn, 7 * row + i)
            k += 1
    for x in (-0.095, 0.095):
        for dx in (0.0, 0.008):
            pts = [(x + dx, 0.128 * math.cos(a) * (1.0 if math.sin(a) < 0.2 else 0.86), 0.098 + 0.100 * math.sin(a) * (1.0 if math.sin(a) > 0 else 0.93))
                   for a in [2 * math.pi * q / 24 for q in range(24)]]
            pipe(m, pts, 0.0042, ROPE, 6, closed=True)
        sphere(m, (x + 0.004, 0.0, 0.200), 0.010, ROPE, rings=4, segs=8)
    return m


def tent():
    """The tent rolled in its bag, its poles beside it."""
    m = Mesh('camp_tent')
    r = 0.105
    prof = [(-0.36, 0.0), (-0.358, 0.05), (-0.345, 0.082), (-0.32, r)] + \
           [(-0.30 + 0.60 * k / 10, r * (1 + 0.035 * math.sin(k * 2.1))) for k in range(11)] + \
           [(0.32, r), (0.345, 0.075), (0.36, 0.035), (0.365, 0.0)]
    lathe(m, (0, 0, r), prof, CANVAS, sides=24, axis='x', vtile=0.5)
    for x in (-0.19, 0.0, 0.19):                                # straps
        torus(m, (x, 0, r), r + 0.006, 0.007, SEAT, axis='x', seg=24, sides=6)
        lathe(m, (x, 0, r), [(-0.014, r + 0.004), (0.014, r + 0.004)], SEAT, sides=24, axis='x')
    pipe(m, [(-0.19, 0, 2 * r + 0.004), (-0.10, 0, 2 * r + 0.045), (0.10, 0, 2 * r + 0.045), (0.19, 0, 2 * r + 0.004)], 0.010, SEAT, 8)
    for k, (y, z) in enumerate(((0.112, 0.020), (0.138, 0.020), (0.125, 0.043))):   # the poles
        lathe(m, (0.02 * (k - 1), y, z), [(-0.40, 0.0), (-0.40, 0.0125), (0.40, 0.0125), (0.40, 0.0)], POLE, sides=10, axis='x')
    return m


TENT_W, TENT_L, TENT_H = 0.80, 2.15, 1.28                       # m: half the width, the length, the ridge's height


def tentup():
    """The tent pitched: a canvas ridge tent, its door flaps tied back, a sleeping bag on the groundsheet."""
    m = Mesh('camp_tentup')
    W, L, H = TENT_W, TENT_L, TENT_H
    y0, y1 = -L / 2, L / 2

    def wall(sx):
        def f(u, v):
            y = y0 + L * u
            # it hangs between its ridge and its pegs: in a little, more between the pegs; the ridge sags in the middle
            ridge = H - 0.035 * math.sin(math.pi * u)
            sag = 0.055 * math.sin(math.pi * v) * (1 + 0.35 * math.sin(math.pi * u))
            hem = 0.020 * (0.5 - 0.5 * math.cos(2 * math.pi * u * 4)) * v ** 6
            x = W * v - sag * 0.85 - hem
            return (sx * x, y, ridge * (1 - v) + 0.03 * v - sag * 0.35 + hem * 0.6)
        return f
    sheet(m, wall(1), 28, 12, CANVAS, 0.55, 0.004)
    sheet(m, wall(-1), 28, 12, CANVAS, 0.55, 0.004)

    def rear(u, v):                                             # (the closed end: a triangle, u across, v down)
        x = (2 * u - 1) * W * v
        return (x * 0.985, y0 + 0.012 + 0.05 * math.sin(math.pi * v) * (1 - (2 * u - 1) ** 2), (H - 0.01) * (1 - v) + 0.03 * v)
    sheet(m, rear, 14, 12, CANVAS, 0.55, 0.004)
    for sx in (-1, 1):                                          # the door's flaps, gathered to the sides
        def flap(u, v, sx=sx):
            # u: from the wall's edge to the flap's own edge, drawn aside; v: down
            edge = W * v
            open_ = edge - (0.10 + 0.24 * v) * (1 - 0.35 * math.sin(math.pi * min(1, v * 1.1)))
            open_ = max(0.0, open_)
            x = edge + (open_ - edge) * u
            fold = 0.035 * math.sin(u * math.pi * 3.0) * v ** 0.7
            return (sx * x * 0.985, y1 - 0.01 + fold + 0.02 * u * v, (H - 0.01) * (1 - v) + 0.03 * v)
        sheet(m, flap, 10, 12, CANVAS, 0.55, 0.004)
        pipe(m, [(sx * W * 0.62, y1 + 0.03, 0.47), (sx * W * 0.50, y1 + 0.05, 0.46), (sx * W * 0.42, y1 + 0.03, 0.48)], 0.006, ROPE, 6)
    for y in (y0 - 0.005, y1 + 0.012):                          # the poles, and the ropes to their pegs
        lathe(m, (0, y, 0), [(0.0, 0.0), (0.0, 0.016), (H + 0.05, 0.016), (H + 0.055, 0.0)], POLE, sides=10, axis='z')
        out = 0.34 if y > 0 else -0.34
        for sx in (-1, 1):
            pipe(m, [(0, y, H + 0.02), (sx * 0.30, y + out * 0.36, H * 0.64), (sx * 0.86, y + out, 0.03)], 0.0032, ROPE, 5)
            pipe(m, [(sx * 0.86, y + out, 0.0), (sx * 0.885, y + out * 1.06, 0.085)], 0.007, POLE, 6)
    lathe(m, (0, 0, H - 0.012), [(y0, 0.0), (y0, 0.013), (y1, 0.013), (y1, 0.0)], POLE, sides=8, axis='y')
    for k in range(5):                                          # the pegs along the walls
        y = y0 + L * k / 4
        for sx in (-1, 1):
            pipe(m, [(sx * (W + 0.005), y, 0.0), (sx * (W + 0.035), y, 0.07)], 0.006, POLE, 6)
    sheet(m, lambda u, v: ((2 * u - 1) * W * 0.96, y0 + 0.02 + (L - 0.06) * v, 0.014 + 0.004 * math.sin(u * 17) * math.sin(v * 23)),
          8, 14, SHEET, 0.6, 0.003)
    # the sleeping bag and the pillow
    prof = [(-0.86, 0.0), (-0.85, 0.12), (-0.78, 0.20), (-0.55, 0.245), (0.10, 0.275), (0.45, 0.285), (0.62, 0.26), (0.70, 0.19), (0.73, 0.0)]
    bag = Mesh('bag')
    lathe(bag, (0, 0, 0), prof, QUILT, sides=28, axis='y', vtile=0.5)
    bag.transform(lambda p: (p[0] - 0.12, -p[1] - 0.10, max(0.022, 0.105 + p[2] * 0.36 + 0.008 * math.sin(p[1] * 42))))
    # (lying the other way round, its head at the back: turned over by that mirror)
    bag.faces = [(list(reversed(i)), mt) for i, mt in bag.faces]
    m.merge(bag)
    sphere(m, (-0.12, y0 + 0.24, 0.095), 0.20, PILLOW, rings=8, segs=18, squash=(1.05, 0.62, 0.36))
    return m


def fire_logs():
    """The logs in the bowl while there's wood in it: crossed, charred where they meet."""
    m = Mesh('fire_logs')
    for k, (a, r, z, tilt) in enumerate(((0.3, 0.030, 0.205, 0.10), (1.42, 0.027, 0.222, -0.14), (2.35, 0.031, 0.238, 0.18), (2.9, 0.024, 0.262, -0.10))):
        n = Mesh('log')
        ln = 0.36 - 0.02 * k
        lathe(n, (0, 0, 0), [(-ln / 2, 0.0), (-ln / 2, r * 0.92)] + [(-ln / 2 + ln * q / 7, r * (1 + 0.08 * (hash01(k, q) - 0.5))) for q in range(1, 7)]
              + [(ln / 2, r * 0.9), (ln / 2, 0.0)], CHAR, sides=12, axis='x', vtile=0.22)
        c, s, ct, st = math.cos(a), math.sin(a), math.cos(tilt), math.sin(tilt)

        def turn(p, c=c, s=s, ct=ct, st=st, z=z):
            x, y, w = p[0] * ct - p[2] * st, p[1], p[0] * st + p[2] * ct
            return (x * c - y * s, x * s + y * c, w + z)
        m.merge(n.transform(turn))
    return m


def fire_embers():
    """The bed of embers under the logs, glowing."""
    m = Mesh('fire_embers')
    n = 26
    top = m.v((0, 0, 0.185))
    ring = []
    for k in range(n):
        a = 2 * math.pi * k / n
        r = 0.185 * (0.86 + 0.28 * hash01(k, 3))
        ring.append(m.v((r * math.cos(a), r * math.sin(a), 0.168 + 0.018 * hash01(k, 8))))
    for k in range(n):
        m.face([top, ring[k], ring[(k + 1) % n]], EMBER, away_from=(0, 0, -1), smooth=True)
    for k in range(34):                                         # lumps
        a, d = 2 * math.pi * hash01(k, 1), 0.150 * math.sqrt(hash01(k, 2))
        sphere(m, (d * math.cos(a), d * math.sin(a), 0.184), 0.010 + 0.012 * hash01(k, 5), EMBER, rings=3, segs=6, squash=(1, 1, 0.7))
    return m


def grilled_fish():
    """A fish as it comes off the grate: browned, the bars' marks across it (1 m long, as the raw ones)."""
    f = shapes.fish('rtrout')
    return f.remap({mt: GRILLED for _, mt in f.faces if 'eye' not in mt})


ITEMS = {'chair': chair, 'fire': fire, 'wood': wood, 'tent': tent}
EXTRA = {'fire_logs': fire_logs, 'fire_embers': fire_embers, 'fish_grilled': grilled_fish}
