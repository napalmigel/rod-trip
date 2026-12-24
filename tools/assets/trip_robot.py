"""Your own things in a trip (beamngFishing/trip/boiler.lua, trip/joints.lua), built in code as workshop_shapes.py's are, out of today's things
(docs/trip/design.md, 'The look and the feel'): the bioreactor, a 30 l beer keg in a bakery's crate with a pressure cooker's lid clamped on, a washing machine's
porthole for a mouth, a pressure gauge for an eye, a yellow ball valve, a relief valve, a PET bottle under a jerrycan's tap, an outdoor socket, an
e-bike's battery with its light bar, and a cheap red display cable-tied to the crate; a diner's ketchup bottle full of oil; a wire brush. Metres, Z up; the
reactor's face is at +y (it's set down looking at you). Its textures: robot_textures.py. The moving parts are models of their own, each made about the
point it turns or grows from; ANCHORS says where those points are:
    <python> tools/assets/trip_robot.py            writes trip/robotshapes.lua (after a change here; then tools/dev/rebuild_assets.sh)"""
import math
import os

import shapes
from shapes import Mesh, box, glow_mat, lathe, mat, pipe, rot_x, rot_z, sphere, tex_mat, torus, tube
from workshop_shapes import curve, slab

TEX = '/art/shapes/beamngFishing/robot/'


def _tex(name, file, metallic, rough, bump=False):
    if bump:
        shapes.NORMALS[name] = f'{TEX}{file}.normal.png'
    return tex_mat(name, f'{TEX}{file}.color.png', metallic, rough)


KEG = _tex('bfish_reactor_keg', 'keg', 0.55, 0.42, True)
GAUGE = _tex('bfish_reactor_gauge', 'gauge', 0.0, 0.3)
TAPE = _tex('bfish_reactor_tape', 'tape', 0.0, 0.85)
PACK = _tex('bfish_reactor_pack', 'pack', 0.0, 0.5)
BOTTLE = _tex('bfish_oiler_bottle', 'bottle', 0.0, 0.45)
STEEL = mat('bfish_reactor_steel', '#c2c6c8', 0.6, 0.34)
CLAMP = mat('bfish_reactor_clamp', '#8d9194', 0.7, 0.36)
CRATE = mat('bfish_reactor_crate', '#a3b9ca', 0.0, 0.72)
GREY = mat('bfish_reactor_grey', '#b4b9b7', 0.0, 0.6)
PVC = mat('bfish_reactor_pvc', '#a9aeae', 0.0, 0.55)
WHITE = mat('bfish_reactor_white', '#dcdfda', 0.0, 0.5)
BLACK = mat('bfish_reactor_black', '#17181a', 0.0, 0.55)
RUBBER = mat('bfish_reactor_rubber', '#26282a', 0.0, 0.85)
YELLOW = mat('bfish_reactor_yellow', '#f2c52a', 0.0, 0.42)
RED = mat('bfish_reactor_red', '#b8261e', 0.0, 0.42)
ORANGE = mat('bfish_reactor_orange', '#f08a2c', 0.0, 0.55)
HOSE = mat('bfish_reactor_hose', '#7cbf58', 0.0, 0.5)
STRIPE = mat('bfish_reactor_stripe', '#d8c33a', 0.0, 0.5)
TIE = mat('bfish_reactor_tie', '#1d1e20', 0.0, 0.5)
BRASS = mat('bfish_reactor_brass', '#b59a52', 0.55, 0.38)
GLASS = mat('bfish_reactor_glass', '#d4e0de', 0.0, 0.05, 0.20)
PET = mat('bfish_reactor_pet', '#d7e6ea', 0.0, 0.08, 0.24)
OIL = mat('bfish_reactor_oil', '#dcae3e', 0.0, 0.1)
MAW = mat('bfish_reactor_maw', '#0b0c0b', 0.0, 0.8)
LCD = mat('bfish_reactor_lcd', '#160707', 0.0, 0.65)
WIRE = mat('bfish_brush_steel', '#a3a5a8', 0.7, 0.35)
RUSTY = mat('bfish_brush_rusty', '#8a5533', 0.3, 0.8)
WOOD = mat('bfish_brush_wood', '#b98a55', 0.0, 0.7)
BROTH = glow_mat('bfish_reactor_broth', '#e59a35', 420)
LIGHT = glow_mat('bfish_reactor_light', '#58e070', 700)
LAMP = glow_mat('bfish_reactor_lamp', '#58ff70', 900)
DIGIT = glow_mat('bfish_reactor_digit', '#ff3a22', 2600)

R = 0.172                       # m: the keg's radius
EYE_TILT = math.radians(30)     # how far the gauge looks up at you
EYE_R = 0.050
MOUTH = (0.0, R + 0.032, 0.290)  # the hatch's middle, at the front of its ring
MOUTH_R = 0.074                 # the opening's
SIDE_TAP, SIDE_SOCKET = math.radians(76), math.radians(56)    # how far round from its face they are (the tap on its left)
TAP_OUT = 0.092                 # m: how far out of the keg its tap reaches (the bottle hangs outside the crate)
CRATE_X, CRATE_Y, CRATE_Z = 0.205, 0.205, 0.165               # half its width and depth, its height
SHOW_TILT = math.radians(42)    # the display's


def around(ang, r, z):
    """A point round the keg: ang from the face (+y) toward +x."""
    return (math.sin(ang) * r, math.cos(ang) * r, z)


EYE = (0.0, 0.112, 0.536)
TAP = around(SIDE_TAP, R + TAP_OUT, 0.250)
SOCKET = around(-SIDE_SOCKET, R + 0.052, 0.300)
CELL = (-R - 0.046, 0.0, 0.0)
VALVE = (-0.088, 0.010, 0.540)
SPOUT = (-0.152, 0.052, 0.560)
WHISTLE = (0.086, -0.004, 0.532)
SHOW = (0.0, CRATE_Y + 0.034, 0.098)
CELL_Z, CELL_L = 0.205, 0.160   # m: the light bar stands from here, so high when the cell is full
JAR_Z, JAR_L = 0.030, 0.128     # ... the oil in the bottle

ANCHORS = {
    'origin': (0.0, 0.0, 0.0),
    'eye': (EYE[0], EYE[1] + 0.0030 * math.cos(EYE_TILT), EYE[2] + 0.0030 * math.sin(EYE_TILT)),
    'eyeWay': (0.0, math.cos(EYE_TILT), math.sin(EYE_TILT)),
    'lid': (0.0, 0.0, 0.436),
    'hinge': (MOUTH[0] + MOUTH_R + 0.026, MOUTH[1] - 0.004, MOUTH[2]),
    'mouth': MOUTH,
    'lever': VALVE,
    'spout': SPOUT, 'spoutWay': (-0.45, 0.35, 0.82),
    'whistle': WHISTLE,
    'socket': SOCKET,
    'cell': (CELL[0], CELL[1] + 0.0515, CELL_Z),
    'tap': TAP,
    'jar': (TAP[0], TAP[1], JAR_Z),
    'fire': (MOUTH[0], MOUTH[1] - 0.0265, MOUTH[2]),
    'chimney': (0.060, -0.246, 0.572),
    'display': (SHOW[0], SHOW[1] + 0.0165 * math.cos(SHOW_TILT), SHOW[2] + 0.0165 * math.sin(SHOW_TILT)),
    'displayWay': (0.0, math.cos(SHOW_TILT), math.sin(SHOW_TILT)),
}


def turned(part, ang):
    """part made against the keg's face (+y), put round it by ang (toward +x)."""
    return part.transform(lambda p: rot_z(p, -ang))


def tilted(part, at, ang):
    """part made at the origin facing +y, tilted up by ang and set at at."""
    return part.transform(lambda p: shapes.add(rot_x(p, ang), at))


def hexnut(m, at, z0, z1, r, material, axis='z'):
    lathe(m, at, [(z0, r), (z1, r)], material, 6, axis=axis, cap0=True, cap1=True, smooth=False)


def donut(m, at, profile, inside, material, sides=48, axis='y'):
    """A ring turned round an axis whose skin goes round itself (a bezel, a door's frame): profile [(t, r)] as lathe's, inside: a (t, r) within
    the ring's own thickness, which the faces look away from (lathe looks away from the axis, and a flat or inner face doesn't)."""
    a, u, w = shapes._axis_frame(axis)

    def at_(t, r, ang):
        return tuple(at[i] + a[i] * t + u[i] * math.cos(ang) * r + w[i] * math.sin(ang) * r for i in range(3))
    rings = [[m.v(at_(t, r, 2 * math.pi * k / sides)) for k in range(sides)] for t, r in profile]
    for g, h in zip(rings, rings[1:]):
        for k in range(sides):
            k2 = (k + 1) % sides
            m.face([g[k], g[k2], h[k2], h[k]], material, away_from=at_(*inside, 2 * math.pi * (k + 0.5) / sides), smooth=True)


def rounded_box(m, lo, hi, material, c=0.004):
    """A box with its upright edges cut."""
    (x0, y0, z0), (x1, y1, z1) = lo, hi
    ring = [(x0 + c, y0), (x1 - c, y0), (x1, y0 + c), (x1, y1 - c), (x1 - c, y1), (x0 + c, y1), (x0, y1 - c), (x0, y0 + c)]
    slab(m, [[((x, y, z), (0.5, 0.5)) for x, y in ring] for z in (z0, z1)], material, ((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2))


def hose_clamp(m, c, r, axis='z', ang=0.0):
    """A jubilee clip round a pipe at c."""
    lathe(m, c, [(-0.0045, r), (0.0045, r)], CLAMP, 20, axis=axis, cap0=True, cap1=True)
    d = {'z': (math.cos(ang), math.sin(ang), 0), 'y': (math.cos(ang), 0, math.sin(ang))}[axis]
    b = tuple(c[i] + d[i] * (r + 0.002) for i in range(3))
    box(m, tuple(v - 0.0055 for v in b), tuple(v + 0.0055 for v in b), CLAMP)


def crate(m):
    """A bakery's: faded blue plastic, a rim, ribs, windows in its walls, a floor of bars."""
    X, Y, Z, t = CRATE_X, CRATE_Y, CRATE_Z, 0.005
    for sy in (-1, 1):
        for a, b in (((-X, 0.0), (X, 0.034)), ((-X, Z - 0.040), (X, Z))):
            box(m, (a[0], min(sy * Y, sy * (Y - t)), a[1]), (b[0], max(sy * Y, sy * (Y - t)), b[1]), CRATE)
        for i in range(9):
            x = -X + 2 * X * i / 8
            w = 0.016 if i in (0, 4, 8) else 0.006
            box(m, (max(-X, x - w), min(sy * Y, sy * (Y - t)), 0.034), (min(X, x + w), max(sy * Y, sy * (Y - t)), Z - 0.040), CRATE)
    for sx in (-1, 1):
        for a, b in ((0.0, 0.034), (Z - 0.040, Z)):
            box(m, (min(sx * X, sx * (X - t)), -Y + t, a), (max(sx * X, sx * (X - t)), Y - t, b), CRATE)
        for i in range(9):
            y = -Y + 2 * Y * i / 8
            w = 0.016 if i in (0, 4, 8) else 0.006
            box(m, (min(sx * X, sx * (X - t)), max(-Y + t, y - w), 0.034), (max(sx * X, sx * (X - t)), min(Y - t, y + w), Z - 0.040), CRATE)
    # the rim, turned out
    r = 0.009
    for lo, hi in (((-X - r, Y, Z - 0.011), (X + r, Y + r, Z)), ((-X - r, -Y - r, Z - 0.011), (X + r, -Y, Z)),
                   ((X, -Y, Z - 0.011), (X + r, Y, Z)), ((-X - r, -Y, Z - 0.011), (-X, Y, Z))):
        box(m, lo, hi, CRATE)
    for i in range(9):
        x = -X + 0.02 + (2 * X - 0.04) * i / 8
        box(m, (x - 0.006, -Y + t, 0.004), (x + 0.006, Y - t, 0.012), CRATE)


def tape(m, at, w, h, half, tilt=0.0):
    """A strip of written tape on a wall facing +y; half: 0 the upper writing, 1 the lower."""
    c, s = math.cos(tilt), math.sin(tilt)
    q = []
    for u, v in ((0, 0), (1, 0), (1, 1), (0, 1)):
        x, z = (0.5 - u) * w, (v - 0.5) * h
        q.append(m.v((at[0] + x * c - z * s, at[1], at[2] + x * s + z * c), (u, (0.5 if half == 0 else 0.0) + 0.5 * v)))
    m.face(q, TAPE, away_from=(at[0], at[1] - 0.01, at[2]))


def reactor_body():
    """All that stands still: the crate, the keg, the porthole's ring and what's behind it, the display's box, the socket, the battery, the tap, the
    exhaust pipe, the strap."""
    m, o = Mesh('reactor_body'), (0.0, 0.0, 0.0)
    crate(m)
    # the keg: its foot, two rolling hoops, the shoulder; a clamp ring where its top was cut off
    lathe(m, o, [(0.014, 0.146), (0.018, 0.160), (0.046, 0.160), (0.054, 0.150)], STEEL, 48, axis='z', cap0=True)
    prof = [(0.050, 0.148), (0.062, 0.166), (0.076, R), (0.168, R), (0.174, R + 0.007), (0.186, R + 0.007), (0.192, R), (0.384, R), (0.390, R + 0.007), (0.402, R + 0.007), (0.408, R),
            (0.418, 0.166), (0.426, 0.156)]
    lathe(m, o, prof, KEG, 72, axis='z')
    lathe(m, o, [(0.422, 0.158), (0.424, 0.171), (0.434, 0.172), (0.436, 0.168)], STEEL, 56, axis='z', cap0=True, cap1=True)
    # the porthole: a sleeve welded in, a grey plastic ring, a rubber gasket, the dark behind
    x, y, z = MOUTH
    lathe(m, (x, 0, z), [(y - 0.060, MOUTH_R + 0.014), (y - 0.014, MOUTH_R + 0.014)], STEEL, 48)
    donut(m, (x, 0, z), [(y - 0.016, MOUTH_R + 0.012), (y - 0.016, MOUTH_R + 0.024), (y - 0.012, MOUTH_R + 0.026), (y - 0.004, MOUTH_R + 0.026), (y, MOUTH_R + 0.022), (y, MOUTH_R + 0.002), (y - 0.010, MOUTH_R)],
          (y - 0.008, MOUTH_R + 0.014), WHITE, 56)
    for d, r in ((0.000, 0.004), (-0.007, -0.001), (-0.013, 0.003), (-0.019, -0.002)):
        torus(m, (x, y + d - 0.004, z), MOUTH_R + r, 0.0050, RUBBER, 'y', 44, 7)
    lathe(m, (x, 0, z), [(y - 0.0290, MOUTH_R + 0.002), (y - 0.0280, MOUTH_R + 0.002)], MAW, 44, cap1=True)
    for k in range(3):                                   # (the drum's paddles)
        a = 2 * math.pi * k / 3 + 0.5
        c, s = math.cos(a), math.sin(a)
        pipe(m, [(x + c * 0.030, y - 0.0245, z + s * 0.030), (x + c * (MOUTH_R - 0.006), y - 0.0205, z + s * (MOUTH_R - 0.006))], 0.0050, STEEL, 8)
    hx, hy, hz = ANCHORS['hinge']
    for s in (-1, 1):
        rounded_box(m, (hx - 0.010, hy - 0.016, hz + s * 0.022 - 0.007), (hx + 0.008, hy + 0.006, hz + s * 0.022 + 0.007), GREY, 0.003)
    # what's written on it
    tape(m, (0.137, CRATE_Y + 0.0012, 0.092), 0.128, 0.050, 0, math.radians(-3))
    tape(m, (-0.136, CRATE_Y + 0.0012, 0.086), 0.128, 0.050, 1, math.radians(4))
    # the display: a black project box, tilted up at you, two cable ties, its wire up to the keg
    b = Mesh('box')
    rounded_box(b, (-0.052, -0.022, -0.027), (0.052, 0.014, 0.027), BLACK, 0.004)
    box(b, (-0.041, 0.0135, -0.018), (0.041, 0.0150, 0.018), LCD)
    for sx in (-1, 1):
        lathe(b, (sx * 0.0465, 0, 0.0215), [(0.0135, 0.0022), (0.0148, 0.0022)], CLAMP, 8, cap1=True)
        lathe(b, (sx * 0.0465, 0, -0.0215), [(0.0135, 0.0022), (0.0148, 0.0022)], CLAMP, 8, cap1=True)
    m.merge(tilted(b, SHOW, SHOW_TILT))
    for sx in (-1, 1):
        px = sx * 0.0470
        pipe(m, [(px, CRATE_Y - 0.004, 0.128), (px, CRATE_Y + 0.012, 0.133), (px, CRATE_Y + 0.034, 0.128), (px, CRATE_Y + 0.052, 0.110), (px, CRATE_Y + 0.044, 0.078), (px, CRATE_Y - 0.004, 0.068)], 0.0022, TIE, 6)
        pipe(m, [(px, CRATE_Y + 0.012, 0.133), (px + 0.004, CRATE_Y + 0.018, 0.150)], 0.0014, TIE, 5)
    pipe(m, curve([(0.030, CRATE_Y + 0.010, 0.110), (0.034, CRATE_Y + 0.016, 0.150), (0.044, CRATE_Y - 0.004, 0.176), (0.060, 0.156, 0.180)], 7), 0.0026, BLACK, 7)
    # the socket: a grey box for outdoors, its flap up, a round recess with two holes; under it the cable in a coil, orange
    sock = Mesh('sock')
    q = R + 0.052
    box(sock, (-0.030, R - 0.014, -0.030), (0.030, R + 0.010, 0.030), STEEL)
    rounded_box(sock, (-0.041, R + 0.006, -0.043), (0.041, q - 0.004, 0.043), GREY, 0.006)
    donut(sock, (0, q, -0.004), [(-0.006, 0.0325), (0.000, 0.0310), (0.000, 0.0235), (-0.012, 0.0225)], (-0.004, 0.0275), GREY, 36)
    lathe(sock, (0, q, -0.004), [(-0.0125, 0.0230), (-0.0120, 0.0230)], BLACK, 32, cap1=True)
    for s in (-1, 1):
        lathe(sock, (s * 0.0095, q, -0.004), [(-0.0122, 0.0032), (-0.0116, 0.0032)], MAW, 10, cap1=True)
        box(sock, (s * 0.0215 - 0.0014, q - 0.012, -0.0075), (s * 0.0215 + 0.0014, q - 0.002, -0.0005), CLAMP)
    slab(sock, [[((dx, q - 0.006 + dy, 0.040 + dz), (0.5, 0.5)) for dx in (-0.034, 0.034) for dy, dz in (((0.0, 0.004), (0.004, 0.0)) if dx < 0 else ((0.004, 0.0), (0.0, 0.004)))]
                for dy, dz in ((0.0, 0.0),)] + [[((dx, q + 0.036 + dy, 0.078 + dz), (0.5, 0.5)) for dx in (-0.034, 0.034) for dy, dz in (((0.0, 0.004), (0.004, 0.0)) if dx < 0 else ((0.004, 0.0), (0.0, 0.004)))]],
         GREY, (0, q + 0.016, 0.060))
    lathe(sock, (0.030, q, -0.036), [(-0.006, 0.0040), (-0.0028, 0.0040)], BLACK, 12, cap1=True)
    m.merge(turned(sock.transform(lambda p: (p[0], p[1], p[2] + SOCKET[2])), -SIDE_SOCKET))
    for i in range(4):
        coil = Mesh('coil')
        rr, sides = 0.046 - 0.002 * (i % 2), 28
        pipe(coil, [(math.cos(2 * math.pi * k / sides) * rr, R + 0.016 + 0.0088 * i, 0.206 + math.sin(2 * math.pi * k / sides) * rr * 1.05) for k in range(sides)], 0.0046, ORANGE, 8, closed=True)
        m.merge(turned(coil, -SIDE_SOCKET))
    # the battery: an e-bike's, standing against the keg, its light bar to the front, a strap round both
    cx, cy, _ = CELL
    px0, px1, py0, py1, pz0, pz1 = cx - 0.032, cx + 0.036, cy - 0.050, cy + 0.050, 0.180, 0.398
    rounded_box(m, (px0, py0, pz0), (px1, py1, pz1), BLACK, 0.012)
    rounded_box(m, (px0 + 0.006, py0 + 0.010, pz1), (px1 - 0.010, py1 - 0.010, pz1 + 0.014), GREY, 0.006)
    ids = [m.v((px0 - 0.0006, yy, zz), (u, v)) for yy, zz, u, v in ((py1 - 0.014, pz0 + 0.012, 0, 0), (py0 + 0.014, pz0 + 0.012, 1, 0), (py0 + 0.014, pz1 - 0.012, 1, 1), (py1 - 0.014, pz1 - 0.012, 0, 1))]
    m.face(ids, PACK, away_from=(cx, cy, 0.3))
    box(m, (cx - 0.0095, py1 - 0.001, CELL_Z - 0.007), (cx + 0.0095, py1 + 0.0008, CELL_Z + CELL_L + 0.007), MAW)
    for i in range(1, 5):
        z = CELL_Z + CELL_L * i / 5
        box(m, (cx - 0.0085, py1, z - 0.0012), (cx + 0.0085, py1 + 0.0032, z + 0.0012), BLACK)
    for z in (0.232, 0.362):
        lathe(m, o, [(z - 0.011, R + 0.0014), (z + 0.011, R + 0.0014)], ORANGE, 64, axis='z')
        box(m, (px0 - 0.0016, py0 + 0.008, z - 0.011), (px0 + 0.001, py1 - 0.008, z + 0.011), ORANGE)
        for s in (-1, 1):
            a, b = (px0 + 0.006, cy + s * 0.0512), (px1 + 0.012, cy + s * 0.062)
            slab(m, [[((p[0], p[1] + dy * s, zz), (0.5, 0.5)) for dy, zz in ((-0.001, z - 0.011), (0.001, z - 0.011), (0.001, z + 0.011), (-0.001, z + 0.011))] for p in (a, b)], ORANGE, (cx, cy + s * 0.055, z))
    rounded_box(m, (px0 - 0.012, cy - 0.020, 0.346), (px0 - 0.001, cy + 0.020, 0.378), CLAMP, 0.003)
    pipe(m, curve([(cx, cy + 0.020, pz1 + 0.012), (cx - 0.006, cy + 0.050, pz1 + 0.044), around(-math.radians(76), R + 0.050, 0.424), around(-SIDE_SOCKET, R + 0.030, 0.360), around(-SIDE_SOCKET, R + 0.030, 0.342)], 7), 0.0040, ORANGE, 8)
    # the tap: a jerrycan's, black plastic with a red key; a PET bottle hung under it in wire
    tx, ty, tz = TAP
    lathe_at = around(SIDE_TAP, 0, tz + 0.008)
    t = Mesh('tap')
    lathe(t, (0, 0, tz + 0.008), [(R - 0.004, 0.0190), (R + 0.004, 0.0190)], GREY, 6, cap1=True, smooth=False)
    lathe(t, (0, 0, tz + 0.008), [(R + 0.004, 0.0105), (R + TAP_OUT - 0.014, 0.0105), (R + TAP_OUT - 0.010, 0.0125), (R + TAP_OUT + 0.010, 0.0125), (R + TAP_OUT + 0.012, 0.0110)], BLACK, 20, cap1=True)
    lathe(t, (0, R + TAP_OUT, 0), [(tz - 0.034, 0.0095), (tz - 0.030, 0.0105), (tz + 0.008, 0.0105)], BLACK, 18, axis='z', cap0=True)
    lathe(t, (0, R + TAP_OUT, 0), [(tz + 0.018, 0.0085), (tz + 0.030, 0.0080)], BLACK, 14, axis='z', cap1=True)
    rounded_box(t, (-0.0235, R + TAP_OUT - 0.0045, tz + 0.028), (0.0235, R + TAP_OUT + 0.0045, tz + 0.041), RED, 0.003)
    m.merge(turned(t, SIDE_TAP))
    lathe(m, (tx, ty, 0), [(JAR_Z + 0.166, 0.0150), (JAR_Z + 0.168, 0.0165), (JAR_Z + 0.176, 0.0165), (JAR_Z + 0.178, 0.0150)], WHITE, 22, axis='z')
    pipe(m, [(tx + 0.030 * math.cos(2 * math.pi * k / 20), ty + 0.030 * math.sin(2 * math.pi * k / 20), JAR_Z + 0.120) for k in range(20)], 0.0016, CLAMP, 5, closed=True)
    away = around(SIDE_TAP, R, 0.0)
    pipe(m, [(tx - math.sin(SIDE_TAP) * 0.030, ty - math.cos(SIDE_TAP) * 0.030, JAR_Z + 0.120), (away[0], away[1], 0.196)], 0.0016, CLAMP, 5)
    # the exhaust at its back: grey drain pipe, an elbow, its rubber collars
    ex, ey, ez = ANCHORS['chimney']
    pipe(m, curve([(0.045, -0.150, 0.350), (0.052, -0.190, 0.352), (ex, ey, 0.384), (ex, ey, 0.440), (ex, ey, 0.511)], 6), 0.0205, PVC, 18)
    for z in (0.420, 0.511):
        lathe(m, (ex, ey, 0), [(z - 0.002, 0.0235), (z + 0.004, 0.0255), (z + 0.022, 0.0255), (z + 0.026, 0.0235)], PVC, 22, axis='z', cap0=True, cap1=True)
    pipe(m, curve([(ex, ey, 0.526), (ex, ey, 0.546), (ex, ey - 0.010, 0.562), (ex, ey - 0.026, 0.572)], 5), 0.0205, PVC, 18)
    lathe(m, (ex, ey - 0.026, 0.572), [(-0.0012, 0.0175), (-0.0010, 0.0175)], MAW, 16, cap0=True)
    hose_clamp(m, (ex, ey, 0.480), 0.0216, 'z', math.radians(90))
    pipe(m, [(ex, ey + 0.020, 0.480), (ex * 0.8, -R + 0.002, 0.398)], 0.0030, TIE, 6)
    return m


def reactor_lid():
    """What jumps about when it's angry, from its rim up (made about ANCHORS['lid']): a pressure cooker's lid with its black grips, the gauge on
    its elbow, the ball valve's body and a bit of garden hose for a spout, the relief valve."""
    m, o, L = Mesh('reactor_lid'), (0.0, 0.0, 0.0), ANCHORS['lid'][2]
    lathe(m, o, [(0.0, 0.172), (0.002, 0.176), (0.012, 0.176), (0.016, 0.170), (0.021, 0.152), (0.032, 0.128), (0.040, 0.092), (0.044, 0.050), (0.045, 0.0)], STEEL, 60, axis='z', cap0=True)
    lathe(m, o, [(0.0255, 0.1440), (0.0275, 0.1415), (0.0290, 0.1370)], CLAMP, 60, axis='z')
    for k in range(6):                                   # (the lugs of the clamp band)
        a = math.radians(30 + 60 * k)
        lug = Mesh('lug')
        rounded_box(lug, (-0.017, 0.166, -0.014), (0.017, 0.184, 0.017), CLAMP, 0.004)
        lathe(lug, (0, 0.184, 0.001), [(0.0, 0.0070), (0.006, 0.0070)], CLAMP, 6, cap1=True, smooth=False)
        m.merge(turned(lug, a))
    # the grips: one long, back over the exhaust's side, one short in front of it
    g = Mesh('grip')
    slab(g, [[((x * f, yy, zz + hh), (0.5, 0.5)) for x, hh in ((-0.016, 0.0), (0.016, 0.0), (0.016, 0.017), (-0.016, 0.017))] for yy, zz, f in ((0.120, 0.032, 0.9), (0.160, 0.030, 1.0), (0.215, 0.030, 1.1), (0.275, 0.026, 1.0), (0.290, 0.026, 0.7))],
         BLACK, (0, 0.2, 0.038))
    m.merge(turned(g, math.radians(214)))
    g = Mesh('grip2')
    slab(g, [[((x * f, yy, zz + hh), (0.5, 0.5)) for x, hh in ((-0.020, 0.0), (0.020, 0.0), (0.020, 0.016), (-0.020, 0.016))] for yy, zz, f in ((0.122, 0.032, 0.9), (0.168, 0.029, 1.0), (0.206, 0.028, 0.8))], BLACK, (0, 0.17, 0.037))
    m.merge(turned(g, math.radians(38)))
    # the gauge: a hex nipple, an elbow, a steel case with a rubber boot round it (which gives it its brow)
    ex, ey, ez = EYE[0], EYE[1], EYE[2] - L
    hexnut(m, (0, 0.050, 0), 0.040, 0.054, 0.0160, CLAMP)
    pipe(m, curve([(0, 0.050, 0.050), (0, 0.051, 0.078), (0, 0.066, 0.092), (0, 0.092, ez - 0.010)], 6), 0.0090, STEEL, 12)
    g = Mesh('gauge')
    lathe(g, o, [(-0.030, 0.022), (-0.028, EYE_R * 0.90), (-0.006, EYE_R + 0.0010)], STEEL, 48, cap0=True)
    donut(g, o, [(-0.006, EYE_R + 0.0010), (0.0070, EYE_R + 0.0030), (0.0085, EYE_R + 0.0020), (0.0085, EYE_R - 0.0012), (0.0002, EYE_R - 0.0014)], (0.002, EYE_R + 0.0005), STEEL, 48)
    n = 44
    ids = [g.v((-EYE_R * math.cos(2 * math.pi * k / n), 0.0, EYE_R * math.sin(2 * math.pi * k / n)),
               (0.5 + 0.5 * math.cos(2 * math.pi * k / n), 0.5 + 0.5 * math.sin(2 * math.pi * k / n))) for k in range(n)]
    g.face(ids, GAUGE, away_from=(0, -0.02, 0))
    donut(g, o, [(-0.022, EYE_R + 0.0005), (-0.020, EYE_R + 0.0065), (0.0020, EYE_R + 0.0085), (0.0060, EYE_R + 0.0060), (0.0062, EYE_R + 0.0025)], (-0.004, EYE_R + 0.0040), RUBBER, 48)
    boot, steps = [], 16
    for i in range(steps + 1):
        a = math.radians(-66 + 132 * i / steps)
        out = 0.034 - 0.022 * abs(math.sin(a))
        r0, r1 = EYE_R + 0.0034, EYE_R + 0.0085
        boot.append([((r0 * math.sin(a), -0.004, r0 * math.cos(a)), (0.5, 0.5)), ((r0 * math.sin(a) * 1.02, out, r0 * math.cos(a) * 0.98), (0.5, 0.5)),
                     ((r1 * math.sin(a) * 1.02, out, r1 * math.cos(a) * 0.98), (0.5, 0.5)), ((r1 * math.sin(a), -0.004, r1 * math.cos(a)), (0.5, 0.5))])
    slab(g, boot, RUBBER, (0, 0.01, 0))
    m.merge(tilted(g, (ex, ey, ez), EYE_TILT))
    # the ball valve, standing: nut, ball body, stem; a hose on its side with a clip, bent up
    vx, vy, vz = VALVE[0], VALVE[1], VALVE[2] - L
    hexnut(m, (vx, vy, 0), 0.030, 0.046, 0.0165, CLAMP)
    lathe(m, (vx, vy, 0), [(0.046, 0.0120), (0.056, 0.0170), (0.080, 0.0170), (0.090, 0.0125)], STEEL, 22, axis='z', cap1=True)
    lathe(m, (vx, vy, 0), [(0.088, 0.0060), (vz - 0.001, 0.0060)], CLAMP, 12, axis='z', cap1=True)
    sx, sy, sz = SPOUT[0], SPOUT[1], SPOUT[2] - L
    way = ANCHORS['spoutWay']
    pts = curve([(vx, vy, 0.068), (vx - 0.026, vy + 0.012, 0.068), (vx - 0.050, vy + 0.026, 0.080), (sx, sy, sz)], 7)
    pipe(m, pts, 0.0092, HOSE, 14)
    pipe(m, [(p[0], p[1] + 0.0002, p[2] + 0.0088) for p in pts[3:-1]], 0.0016, STRIPE, 5)
    pipe(m, [tuple((sx, sy, sz)[i] - way[i] * 0.004 for i in range(3)), tuple((sx, sy, sz)[i] + way[i] * 0.001 for i in range(3))], 0.0098, HOSE, 14)
    lathe(m, (vx - 0.022, vy + 0.010, 0.068), [(-0.0045, 0.0112), (0.0045, 0.0112)], CLAMP, 18, axis='x', cap0=True, cap1=True)
    box(m, (vx - 0.028, vy + 0.004, 0.078), (vx - 0.016, vy + 0.016, 0.085), CLAMP)
    # the relief valve: brass, a red cap, a pull ring
    wx, wy = WHISTLE[0], WHISTLE[1]
    hexnut(m, (wx, wy, 0), 0.030, 0.044, 0.0145, BRASS)
    lathe(m, (wx, wy, 0), [(0.044, 0.0095), (0.052, 0.0125), (0.074, 0.0125), (0.078, 0.0100)], BRASS, 20, axis='z', cap1=True)
    lathe(m, (wx, wy, 0), [(0.078, 0.0115), (0.080, 0.0130), (0.090, 0.0125), (0.093, 0.0090)], RED, 20, axis='z', cap0=True, cap1=True)
    torus(m, (wx, wy, 0.104), 0.0095, 0.0013, CLAMP, 'y', 18, 5)
    return m


def reactor_door():
    """The porthole's door, about its hinge (it swings round z there, out and to the hinge's side): a white ring, a bowl of glass, a handle."""
    m = Mesh('reactor_door')
    hx, hy, hz = ANCHORS['hinge']
    at = (MOUTH[0] - hx, 0, MOUTH[2] - hz)
    y0 = MOUTH[1] - hy
    donut(m, at, [(y0 + 0.0010, MOUTH_R - 0.012), (y0 + 0.0010, MOUTH_R + 0.012), (y0 + 0.0040, MOUTH_R + 0.016), (y0 + 0.0100, MOUTH_R + 0.015), (y0 + 0.0135, MOUTH_R + 0.011), (y0 + 0.0140, MOUTH_R + 0.002),
                  (y0 + 0.0120, MOUTH_R - 0.008), (y0 + 0.0080, MOUTH_R - 0.012), (y0 + 0.0010, MOUTH_R - 0.012)], (y0 + 0.0065, MOUTH_R + 0.002), WHITE, 56)
    donut(m, at, [(y0 + 0.0137, MOUTH_R + 0.0035), (y0 + 0.0146, MOUTH_R + 0.0005), (y0 + 0.0138, MOUTH_R - 0.0025)], (y0 + 0.0120, MOUTH_R + 0.0005), CLAMP, 48)
    rounded_box(m, (at[0] - MOUTH_R - 0.020, y0 + 0.004, -0.024), (at[0] - MOUTH_R + 0.004, y0 + 0.0180, 0.024), GREY, 0.005)
    lathe(m, at, [(y0 + 0.0082, MOUTH_R - 0.0115), (y0 + 0.0040, MOUTH_R - 0.016), (y0 - 0.0060, MOUTH_R * 0.62), (y0 - 0.0100, MOUTH_R * 0.30), (y0 - 0.0105, 0.0)], GLASS, 40)
    rounded_box(m, (at[0] + MOUTH_R + 0.004, y0 + 0.001, -0.014), (0.004, y0 + 0.010, 0.014), GREY, 0.003)
    lathe(m, (0, 0.002, 0), [(-0.014, 0.0060), (0.014, 0.0060)], GREY, 14, axis='z', cap0=True, cap1=True)
    return m


def reactor_needle():
    """The gauge's, about its middle, pointing up, seen from +y."""
    m = Mesh('reactor_needle')
    slab(m, [[((-w, 0.0, z), (0.5, 0.5)), ((w, 0.0, z), (0.5, 0.5)), ((w, 0.0010, z), (0.5, 0.5)), ((-w, 0.0010, z), (0.5, 0.5))]
             for w, z in ((0.0022, -EYE_R * 0.28), (0.0014, 0.0), (0.0005, EYE_R * 0.76))], BLACK, (0, 0.0005, 0.004))
    lathe(m, (0, 0, 0), [(-0.0005, 0.0050), (0.0024, 0.0050), (0.0030, 0.0038)], BLACK, 18, cap1=True)
    return m


def reactor_lever():
    """The ball valve's yellow lever, about its stem's top, lying along -y (open); shut it's turned to -x."""
    m = Mesh('reactor_lever')
    hexnut(m, (0, 0, 0), 0.0030, 0.0085, 0.0068, CLAMP)
    slab(m, [[((x * f, y, z + dz), (0.5, 0.5)) for x, dz in ((-0.0095, -0.0014), (0.0095, -0.0014), (0.0095, 0.0014), (-0.0095, 0.0014))]
             for y, z, f in ((0.011, 0.0015, 0.9), (-0.012, 0.0015, 1.0), (-0.024, 0.0075, 0.9), (-0.040, 0.0100, 0.9))], CLAMP, (0, -0.01, 0.002))
    slab(m, [[((x * f, y, z + dz * f), (0.5, 0.5)) for x, dz in ((-0.0110, -0.0045), (0.0110, -0.0045), (0.0125, 0.0), (0.0110, 0.0045), (-0.0110, 0.0045), (-0.0125, 0.0))]
             for y, z, f in ((-0.034, 0.0095, 0.86), (-0.040, 0.0100, 1.0), (-0.088, 0.0125, 1.0), (-0.094, 0.0128, 0.84))], YELLOW, (0, -0.06, 0.011))
    return m


def reactor_fire():
    """The light in the porthole while it cooks: broth, lit from behind."""
    m = Mesh('reactor_fire')
    lathe(m, (0, 0, 0), [(-0.0010, MOUTH_R - 0.010), (0.0, MOUTH_R - 0.010)], BROTH, 40, cap1=True)
    return m


def reactor_cell():
    """The battery's light bar, 1 full (the game makes it shorter: z)."""
    m = Mesh('reactor_cell')
    box(m, (-0.0075, 0.0, 0.0), (0.0075, 0.0020, CELL_L), LIGHT)
    return m


def reactor_glass():
    """What's see-through: the bottle."""
    m = Mesh('reactor_glass')
    lathe(m, (TAP[0], TAP[1], 0), [(JAR_Z - 0.004, 0.0240), (JAR_Z + 0.004, 0.0325), (JAR_Z + 0.040, 0.0325), (JAR_Z + 0.050, 0.0300), (JAR_Z + 0.060, 0.0325), (JAR_Z + 0.118, 0.0325), (JAR_Z + 0.146, 0.0190),
                                   (JAR_Z + 0.160, 0.0135), (JAR_Z + 0.176, 0.0135)], PET, 30, axis='z', cap0=True)
    return m


def reactor_oil():
    """The oil in the bottle, 1 full (z)."""
    m = Mesh('reactor_oil')
    lathe(m, (0, 0, 0), [(0.0, 0.0280), (JAR_L, 0.0280)], OIL, 28, axis='z', cap0=True, cap1=True)
    return m


def reactor_lamp():
    """The socket's little lamp (about the socket's middle)."""
    m, p = Mesh('reactor_lamp'), Mesh('p')
    sphere(p, (0.030, R + 0.050, -0.036), 0.0036, LAMP, 6, 10)
    return m.merge(turned(p, -SIDE_SOCKET).transform(lambda q: (q[0] - SOCKET[0], q[1] - SOCKET[1], q[2])))


# the display's digits: seven segments each, about their middle, facing +y (a: top, b, c: the right ones, d: bottom, e, f: the left, g: middle)
SEGMENTS = {'0': 'abcdef', '1': 'bc', '2': 'abged', '3': 'abgcd', '4': 'fgbc', '5': 'afgcd', '6': 'afgedc', '7': 'abc', '8': 'abcdefg', '9': 'abfgcd', 'e': 'afged', 'dash': 'g',
            'h': 'fgebc', 'o': 'gcde', 't': 'fged'}
DIGIT_W, DIGIT_H, DIGIT_T = 0.0072, 0.0125, 0.0016      # m: half its width and height, half a segment's thickness


def digit(name):
    m = Mesh('reactor_d' + name)
    w, h, t = DIGIT_W, DIGIT_H, DIGIT_T
    bars = {'a': (-w, h - t, w, h + t), 'g': (-w, -t, w, t), 'd': (-w, -h - t, w, -h + t), 'b': (w - t, t * 1.4, w + t, h - t * 1.4), 'c': (w - t, -h + t * 1.4, w + t, -t * 1.4),
            'f': (-w - t, t * 1.4, -w + t, h - t * 1.4), 'e': (-w - t, -h + t * 1.4, -w + t, -t * 1.4)}
    for s in SEGMENTS[name]:
        x0, z0, x1, z1 = bars[s]
        # (seen from +y its right is -x; a little lean, as they have)
        ids = [m.v((-(x + 0.10 * z), 0.0, z)) for x, z in ((x0, z0), (x1, z0), (x1, z1), (x0, z1))]
        m.face(ids, DIGIT, away_from=(0, -0.01, 0))
    return m


def reactor():
    """55 cm wide, 60 high (as high as things on a back seat may be): all of it, as it's carried and packed (standing there, the game draws it in its parts)."""
    m = Mesh('camp_reactor').merge(reactor_body())
    m.merge(reactor_lid(), ANCHORS['lid']).merge(reactor_door(), ANCHORS['hinge'])
    m.merge(reactor_lever(), ANCHORS['lever'])
    m.merge(tilted(reactor_needle().transform(lambda p: shapes.rot_y(p, math.radians(120))), ANCHORS['eye'], EYE_TILT))
    return m.merge(reactor_glass())


# ---------------------------------------------------------------------------------------------------------------
# the oil bottle, the brush

def oiler():
    """A diner's ketchup bottle, 22 cm with its nozzle: red squeeze plastic, tape on it, a ribbed collar, a long tip (at +y as it's held: it leans)."""
    m, o = Mesh('camp_oiler'), (0.0, 0.0, 0.0)
    lathe(m, o, [(0.0, 0.0270), (0.003, 0.0305), (0.008, 0.0318)], RED, 40, axis='z', cap0=True)
    lathe(m, o, [(0.008, 0.0318), (0.060, 0.0306), (0.080, 0.0306), (0.128, 0.0318)], BOTTLE, 40, axis='z')
    lathe(m, o, [(0.128, 0.0318), (0.138, 0.0290), (0.144, 0.0220)], RED, 40, axis='z')
    for k in range(3):
        lathe(m, o, [(0.0045 + 0.0028 * k, 0.0322), (0.0058 + 0.0028 * k, 0.0322)], RED, 40, axis='z')
    n = 30
    ids = [[m.v((math.cos(2 * math.pi * k / n) * (0.0245 + (0.0010 if k % 2 else 0)), math.sin(2 * math.pi * k / n) * (0.0245 + (0.0010 if k % 2 else 0)), z)) for k in range(n)] for z in (0.143, 0.160)]
    for k in range(n):
        m.face([ids[0][k], ids[0][(k + 1) % n], ids[1][(k + 1) % n], ids[1][k]], RED, away_from=(0, 0, 0.15))
    m.face(ids[1], RED, away_from=(0, 0, 0.15))
    lathe(m, o, [(0.160, 0.0200), (0.166, 0.0125), (0.186, 0.0070), (0.214, 0.0034), (0.216, 0.0026)], RED, 24, axis='z', cap1=True)
    lathe(m, o, [(0.2155, 0.0020), (0.2163, 0.0020)], OIL, 10, axis='z', cap1=True)
    return m


def brush():
    """A wire brush: a worn wooden back, rows of steel tufts, the first ones rusty. 25 cm along y, bristles down."""
    m = Mesh('camp_brush')
    rows = []
    for y, w, z0, z1 in ((-0.125, 0.0090, 0.026, 0.036), (-0.118, 0.0125, 0.022, 0.039), (-0.080, 0.0130, 0.022, 0.041), (-0.030, 0.0115, 0.022, 0.040),
                         (0.000, 0.0155, 0.020, 0.039), (0.020, 0.0175, 0.019, 0.038), (0.110, 0.0175, 0.019, 0.037), (0.122, 0.0140, 0.021, 0.034)):
        c = 0.35 * w
        rows.append([((x, y, z), (0.5, 0.5)) for x, z in ((-w, z0 + c), (-w + c, z0), (w - c, z0), (w, z0 + c), (w, z1 - c), (w - c, z1), (-w + c, z1), (-w, z1 - c))])
    slab(m, rows, WOOD, (0, 0, 0.03))
    for j in range(9):
        for i in range(4):
            x, y = (i - 1.5) * 0.0088, 0.012 + j * 0.0122
            lean = 0.0045 * (shapes.hash01(i, j) - 0.5) * 2
            tube(m, (x, y, 0.020), (x + lean, y + 0.6 * lean, 0.0), 0.0026, 0.0040, 6, RUSTY if j > 6 or shapes.hash01(i, j, 3) > 0.8 else WIRE, axis='z')
    torus(m, (0, -0.108, 0.031), 0.0052, 0.0012, CLAMP, 'x', 14, 5)
    return m


ITEMS = {
    'reactor': {'mesh': reactor, 'mass': 14.0, 'title': 'Bioreactor', 'cage_args': (0.0, 0.02, 3)},
    'oiler': {'mesh': oiler, 'mass': 0.4, 'title': 'Oil bottle', 'cage_args': (0.0, 0.03)},
    'brush': {'mesh': brush, 'mass': 0.25, 'title': 'Wire brush', 'cage_args': (0.0, 0.02)},
}
EXTRA = {**{f.__name__: f for f in (reactor_body, reactor_lid, reactor_door, reactor_needle, reactor_lever, reactor_fire, reactor_cell, reactor_glass, reactor_oil, reactor_lamp)},
         **{'reactor_d' + k: (lambda k=k: digit(k)) for k in SEGMENTS}}


def main():
    root = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', 'mod', 'beamng_fishing', 'lua', 'ge', 'extensions', 'beamngFishing', 'trip')
    lo, hi = reactor().bounds()
    mid = [(a + b) / 2 for a, b in zip(lo, hi)]
    rows = [f"  {k} = {{ {', '.join(f'{v:.4f}' for v in (p if k.endswith('Way') else [a - c for a, c in zip(p, mid)]))} }}," for k, p in ANCHORS.items()]
    with open(os.path.join(root, 'robotshapes.lua'), 'w', newline='\n', encoding='utf-8') as f:
        f.write('-- The bioreactor\'s places: x (to its left), y (its face), z (up), m from the middle of its box. Written by\n'
                '-- tools/assets/trip_robot.py (its ANCHORS): change that, not this.\nreturn {\n' + '\n'.join(rows) + '\n}\n')
    print(f'reactor: {len(reactor().faces)} faces, {[round(b - a, 3) for a, b in zip(lo, hi)]} m')


if __name__ == '__main__':
    main()
