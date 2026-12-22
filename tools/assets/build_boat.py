"""Builds the inflatable boat (mod/beamng_fishing/vehicles/bfish_boat/): a 3.2 m dinghy with a small outboard, a real
vehicle you sit in and drive (lua/vehicle/controller/bfishBoat.lua is its engine, its rudder and its manners on the
water; beamngFishing/boat.lua the game's side).

The hull is a rigid cage of nodes with no collision faces: they rest on the ground and bump into things, and the
controller floats it (the engine would float faces on its own water, which on BeamNG.Earth isn't quite where the drawn
water is). As every BeamNG vehicle, its bow points along -Y, its left is +X.
    python tools/assets/build_boat.py
"""
import itertools
import json
import math
import os
import sys
import uuid

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import dae  # noqa: E402
import shapes  # noqa: E402
from build_props import r4, vmesh  # noqa: E402

ROOT = os.path.normpath(os.path.join(HERE, '..', '..'))
OUT = os.path.join(ROOT, 'mod', 'beamng_fishing', 'vehicles', 'bfish_boat')
NS = uuid.UUID('2a6d1c58-7e41-4f0b-9c33-5d1e8f7a9b20')

TUBE = 0.21                 # m: the tubes' radius
DECK = 0.12                 # m: the deck over the keel
SEAT = (0.0, 0.62)          # x, y: where you sit (in front of the outboard, a hand on its tiller)
MOTOR = (0.0, 1.30, 0.44)   # the outboard's pivot (the transom's top)

# the hull's stations, stern to bow: y, half the width at the tubes' middle line, how far the bow rises there
STATIONS = [(1.55, 0.58, 0.02), (1.00, 0.58, 0.0), (0.20, 0.58, 0.0), (-0.60, 0.56, 0.0), (-1.15, 0.42, 0.06),
            (-1.52, 0.20, 0.13)]


# ---------------------------------------------------------------------------------------------------------------
# the models


def tube_line():
    """The tubes' middle line, one side's stern round the bow to the other's: [(x, y, z)]."""
    left = []
    for i in range(7):                                       # the straight side
        left.append((0.58, 1.62 - i * 0.36, TUBE))
    for i in range(1, 9):                                    # round the bow, rising
        a = math.pi / 2 * i / 8
        left.append((0.58 * math.cos(a), -0.54 - 0.92 * math.sin(a), TUBE + 0.15 * math.sin(a) ** 2))
    return left + [(-x, y, z) for x, y, z in reversed(left[:-1])]


def swept(m, line, radii, material, sides=14, stripe=None):
    """A round tube along a line (radii: at each point), smooth; stripe: (material, from, to) for the band of sides
    from .. to."""
    n = len(line)
    rings = []
    for i, p in enumerate(line):
        a, b = line[max(0, i - 1)], line[min(n - 1, i + 1)]
        t = shapes.sub(b, a)
        ln = math.sqrt(shapes.dot(t, t)) or 1.0
        t = tuple(c / ln for c in t)
        u = (-t[1], t[0], 0.0)                               # across, level
        lu = math.sqrt(shapes.dot(u, u)) or 1.0
        u = tuple(c / lu for c in u)
        w = (t[1] * u[2] - t[2] * u[1], t[2] * u[0] - t[0] * u[2], t[0] * u[1] - t[1] * u[0])
        ring = []
        for k in range(sides):
            c, s = math.cos(2 * math.pi * k / sides) * radii[i], math.sin(2 * math.pi * k / sides) * radii[i]
            ring.append(m.v(tuple(p[j] + u[j] * c + w[j] * s for j in range(3))))
        rings.append(ring)
    for i in range(n - 1):
        mid = shapes.centre([line[i], line[i + 1]])
        for k in range(sides):
            mt = material
            if stripe and stripe[1] <= k < stripe[2]:
                mt = stripe[0]
            m.face([rings[i][k], rings[i][(k + 1) % sides], rings[i + 1][(k + 1) % sides], rings[i + 1][k]], mt,
                   away_from=mid, smooth=True)
    return rings


def hull():
    """The boat without its motor: grey tubes with a darker rubbing strake, cones at the stern, a slatted plywood
    deck, a plank to sit on, a transom board, a grab line round the outside and a pair of oars clipped along the
    tubes."""
    m = shapes.Mesh('boat_hull')
    grey = shapes.mat('bfish_boat_grey', '#8f979c', 0.0, 0.62)
    dark = shapes.mat('bfish_boat_dark', '#2b3034', 0.0, 0.7)
    wood = shapes.mat('bfish_boat_wood', '#8a6a45', 0.0, 0.75)
    pale = shapes.mat('bfish_boat_plank', '#b08d60', 0.0, 0.7)
    rope = shapes.mat('bfish_boat_rope', '#d8cfb6', 0.0, 0.9)
    metal = shapes.mat('bfish_boat_metal', '#9aa0a4', 0.8, 0.35)
    line = tube_line()
    radii = [TUBE] * len(line)
    # the stern cones: the tubes' ends drawn in
    line = [(line[0][0], line[0][1] + 0.26, TUBE + 0.02), (line[0][0], line[0][1] + 0.12, TUBE + 0.005)] + line
    line = line + [(line[-1][0], line[-1][1] + 0.12, TUBE + 0.005), (line[-1][0], line[-1][1] + 0.26, TUBE + 0.02)]
    radii = [0.05, 0.16] + radii + [0.16, 0.05]
    rings = swept(m, line, radii, grey)
    for ring, at in ((rings[0], line[0]), (rings[-1], line[-1])):
        m.face(ring, dark, away_from=(at[0], at[1] - 0.05, at[2]))
    # the rubbing strake: a flat dark band standing proud round the outside, at the tubes' middle
    side = tube_line()
    outer = []
    for i, p in enumerate(side):
        a, b = side[max(0, i - 1)], side[min(len(side) - 1, i + 1)]
        t = shapes.sub(b, a)
        ln = math.hypot(t[0], t[1]) or 1.0
        nx, ny = -t[1] / ln, t[0] / ln
        if nx * p[0] + ny * (p[1] - 0.3) < 0:
            nx, ny = -nx, -ny
        outer.append((p, (nx, ny)))
    for (p, n), (q, k) in zip(outer, outer[1:]):
        ids = []
        for (c, d) in ((p, n), (q, k)):
            for z in (-0.035, 0.035):
                ids.append(m.v((c[0] + d[0] * (TUBE + 0.012), c[1] + d[1] * (TUBE + 0.012), c[2] + z)))
        m.face([ids[0], ids[1], ids[3], ids[2]], dark, away_from=(p[0], p[1], p[2]))
        for lo, z in ((0, -0.035), (1, 0.035)):              # (its edges)
            a2 = m.v((p[0] + n[0] * (TUBE - 0.02), p[1] + n[1] * (TUBE - 0.02), p[2] + z))
            b2 = m.v((q[0] + k[0] * (TUBE - 0.02), q[1] + k[1] * (TUBE - 0.02), q[2] + z))
            m.face([ids[lo], ids[lo + 2], b2, a2], dark, away_from=(p[0], p[1], p[2]))
    # the grab line, looped between patches on the outside
    for s in (1, -1):
        for i in range(4):
            y0 = 1.15 - i * 0.5
            pts = []
            for j in range(7):
                u = j / 6
                pts.append((s * (0.58 + TUBE * 0.93), y0 - 0.5 * u, TUBE + 0.10 - 0.07 * math.sin(math.pi * u)))
            shapes.pipe(m, pts, 0.008, rope, sides=5)
            shapes.box(m, (s * (0.58 + TUBE * 0.86) - 0.012, y0 - 0.035, TUBE + 0.07),
                       (s * (0.58 + TUBE * 0.86) + 0.03, y0 + 0.035, TUBE + 0.135), dark)
    # the bottom, under the deck, and the slatted deck
    bot = [m.v((x, y, 0.03 + dz)) for x, y, dz in ((0.46, 1.32, 0), (0.46, -0.55, 0), (0.30, -1.05, 0.05),
                                                  (0.0, -1.26, 0.09), (-0.30, -1.05, 0.05), (-0.46, -0.55, 0),
                                                  (-0.46, 1.32, 0))]
    m.both(bot, dark)
    y = 1.22
    while y > -1.18:
        half = 0.46 if y > -0.55 else 0.46 - (-0.55 - y) * 0.42
        shapes.box(m, (-half, y - 0.115, DECK - 0.02), (half, y, DECK), pale)
        y -= 0.13
    shapes.box(m, (-0.03, -0.95, DECK - 0.045), (0.03, 1.22, DECK - 0.02), wood)
    # the plank to sit on, its ends on the tubes, and the transom with its clamp plate
    sx, sy = SEAT
    shapes.box(m, (-0.52, sy - 0.13, 0.385), (0.52, sy + 0.13, 0.415), wood)
    shapes.box(m, (-0.47, 1.28, 0.05), (0.47, 1.33, 0.44), wood)
    shapes.box(m, (-0.11, 1.27, 0.30), (0.11, 1.34, 0.455), metal)
    # an oar along each tube: a shaft, a blade forward
    for s in (1, -1):
        x = s * 0.50
        shapes.pipe(m, [(x, 1.0, 0.43), (x, -0.45, 0.43)], 0.017, pale, sides=7)
        shapes.box(m, (x - 0.055, -0.86, 0.422), (x + 0.055, -0.44, 0.438), pale)
        for yy in (0.75, -0.2):
            shapes.box(m, (x - 0.028, yy - 0.025, 0.40), (x + 0.028, yy + 0.025, 0.455), dark)
    # a tow ring at the bow
    shapes.torus(m, (0.0, -1.70, TUBE + 0.10), 0.035, 0.008, metal, axis='x', seg=12, sides=6)
    return m


def motor():
    """The outboard, about its pivot (0, 0, 0: it turns round z there): cowl, leg, the plate over the propeller and the
    tiller toward you (-y)."""
    m = shapes.Mesh('boat_motor')
    cowl = shapes.mat('bfish_motor_cowl', '#23415c', 0.1, 0.35)
    band = shapes.mat('bfish_motor_band', '#e6e3da', 0.0, 0.4)
    black = shapes.mat('bfish_motor_black', '#1b1d1f', 0.1, 0.5)
    leg = shapes.mat('bfish_motor_leg', '#4c5358', 0.6, 0.4)
    # the cowl: a rounded box, lofted
    levels = [(0.02, 0.085, 0.115), (0.05, 0.10, 0.14), (0.16, 0.105, 0.15), (0.24, 0.095, 0.14), (0.29, 0.07, 0.105)]
    rings = []
    for z, ax, ay in levels:
        rings.append([(x, yy + 0.09, z) for x, yy, _ in shapes.rrect(ax, ay, min(ax, ay) * 0.45, 3, z)])
    ids = shapes.loft(m, rings, cowl, lambda b, c: (c[0], c[1] - 0.09, 0.0))
    shapes.cap(m, ids[-1], cowl, 1)
    shapes.cap(m, ids[0], black, -1)
    # (the band's round the cowl, a hair proud of it)
    b0 = [(x * 1.02, (yy - 0.09) * 1.02 + 0.09, 0.115) for x, yy, _ in rings[2]]
    b1 = [(x * 1.02, (yy - 0.09) * 1.02 + 0.09, 0.145) for x, yy, _ in rings[2]]
    shapes.loft(m, [b0, b1], band, lambda b, c: (c[0], c[1] - 0.09, 0.0))
    # the leg down into the water, the plate, the gearcase, the skeg
    shapes.box(m, (-0.035, 0.05, -0.50), (0.035, 0.13, 0.02), leg)
    shapes.box(m, (-0.07, 0.03, -0.45), (0.07, 0.23, -0.44), leg)
    shapes.lathe(m, (0.0, 0.02, -0.56), [(0.0, 0.0), (0.03, 0.028), (0.10, 0.034), (0.17, 0.028)], leg, sides=10)
    shapes.box(m, (-0.006, 0.05, -0.68), (0.006, 0.14, -0.55), leg)
    # the clamp and the tiller, a twist grip at its end
    shapes.box(m, (-0.06, -0.05, -0.10), (0.06, 0.05, 0.02), black)
    shapes.tube(m, (0, -0.02, 0.05), (0, -0.40, 0.05), 0.016, 0.014, 8, black)
    shapes.tube(m, (0, -0.40, 0.05), (0, -0.53, 0.05), 0.02, 0.02, 8, black)
    propeller(m, PROP_AT)
    return m


PROP_AT = (0.0, 0.20, -0.56)         # the propeller's hub from the motor's pivot


def propeller(m, at):
    """Three blades and a hub at the end of the gearcase, facing y."""
    metal = shapes.mat('bfish_motor_prop', '#b9bdc0', 0.9, 0.3)
    shapes.lathe(m, at, [(-0.03, 0.026), (0.0, 0.026), (0.035, 0.018), (0.05, 0.0)], metal, sides=10, cap0=True)
    for i in range(3):
        a = 2 * math.pi * i / 3
        pts = []
        for r, w, tw in ((0.02, 0.018, 0.9), (0.06, 0.036, 0.7), (0.09, 0.03, 0.5), (0.105, 0.012, 0.4)):
            for s in (-1, 1):
                pts.append(shapes.add(at, shapes.rot_y((r, s * w * math.sin(tw), s * w * math.cos(tw)), a)))
        ids = [m.v(p) for p in pts]
        for j in range(3):
            m.both([ids[2 * j], ids[2 * j + 1], ids[2 * j + 3], ids[2 * j + 2]], metal)


# ---------------------------------------------------------------------------------------------------------------
# the vehicle


def cage():
    """The hull's nodes and their masses. At each station: the keel's edge (b), the tubes' top (t) and the deck's
    edge (d), left (l) and right (r)."""
    pts, mass = {}, {}
    for i, (y, half, rise) in enumerate(STATIONS):
        for s, k in ((1, 'l'), (-1, 'r')):
            pts[f'b{i}{k}'] = (s * (half - 0.02), y, 0.02 + rise)
            pts[f't{i}{k}'] = (s * (half + 0.03), y, 2 * TUBE + rise)
            pts[f'd{i}{k}'] = (s * max(0.06, half - 0.20), y, DECK + rise)
            # (the weight low: the tubes are air; you are a weight the controller adds)
            mass[f'b{i}{k}'], mass[f't{i}{k}'], mass[f'd{i}{k}'] = 2.6, 1.2, 1.6
    return pts, mass


def main():
    os.makedirs(OUT, exist_ok=True)
    pts, mass = cage()
    nodes = [['id', 'posX', 'posY', 'posZ'], {'collision': True}, {'selfCollision': False}, {'frictionCoef': 0.35},
             {'nodeMaterial': '|NM_RUBBER'}, {'group': 'bfish_boat'}]
    for nid, (x, y, z) in pts.items():
        nodes.append([nid, r4(x), r4(y), r4(z), {'nodeWeight': mass[nid]}])
    # the motor's own nodes (its props turn about them): light, no collision
    mx, my, mz = MOTOR
    nodes.append({'group': 'bfish_boat_motor'})
    nodes.append({'collision': False})
    for nid, p in (('m0', (mx, my, mz)), ('mx', (mx - 0.25, my, mz)), ('my', (mx, my + 0.25, mz)),
                   ('mz', (mx, my, mz + 0.25))):
        nodes.append([nid, r4(p[0]), r4(p[1]), r4(p[2]), {'nodeWeight': 2.0}])
        pts[nid], mass[nid] = p, 2.0
    # (the driver's eyes, and the boat's own frame, its middle on the deck: nodes of their own, tied to the hull)
    nodes.append({'group': ''})
    for nid, p in (('c0', (0.0, 0.2, DECK)), ('cb', (0.0, 0.7, DECK)), ('cl', (0.3, 0.2, DECK)),
                   ('cu', (0.0, 0.2, DECK + 0.3))):
        nodes.append([nid, r4(p[0]), r4(p[1]), r4(p[2]), {'nodeWeight': 1.5}])
        pts[nid], mass[nid] = p, 1.5
    nodes.append(['eye', SEAT[0], r4(SEAT[1] - 0.02), 1.12, {'nodeWeight': 2.0}])
    pts['eye'], mass['eye'] = (SEAT[0], SEAT[1] - 0.02, 1.12), 2.0
    n = len(pts)
    light = min(mass.values())
    k = int(light * 300000 * 7.0 / (n - 1))
    beams = [['id1:', 'id2:'], {'beamDeform': 'FLT_MAX', 'beamStrength': 'FLT_MAX'},
             {'beamSpring': k, 'beamDamp': round(light * 150 * 7.0 / (n - 1), 1)}]
    beams.extend([a, b] for a, b in itertools.combinations(list(pts), 2))
    up = {'x': 0, 'y': 0, 'z': 0}
    total = round(sum(mass.values()), 1)
    boat = {
        'information': {'authors': 'Rod Trip', 'name': 'Inflatable boat', 'value': 1100},
        'slotType': 'main',
        'refNodes': [['ref:', 'back:', 'left:', 'up:'], ['c0', 'cb', 'cl', 'cu']],
        # (a tiller, not a car's wheel: hard over at 120 deg of a real steering wheel)
        'input': {'steeringWheelLock': 200},
        'cameraExternal': {'distance': 6.0, 'distanceMin': 3, 'offset': {'x': 0.4, 'y': 0.1, 'z': 0.6}, 'fov': 65},
        'cameraChase': {'distance': 6.0, 'distanceMin': 3, 'defaultRotation': {'x': 0, 'y': -14, 'z': 0},
                        'offset': {'x': 0.4, 'y': 0.1, 'z': 0.6}, 'fov': 65},
        'camerasInternal': [
            ['type', 'x', 'y', 'z', 'fov', 'id1:', 'id2:', 'id3:', 'id4:', 'id5:', 'id6:'],
            {'nodeWeight': 0.5},
            {'beamSpring': 9000, 'beamDamp': 90},
            ['driver', SEAT[0], r4(SEAT[1] - 0.05), 1.12, 65, 'd0l', 'd0r', 'd2l', 'd2r', 't1l', 't1r']],
        'flexbodies': [['mesh', '[group]:', 'nonFlexMaterials'], ['bfishv_boat_hull', ['bfish_boat'], []]],
        'props': [
            ['func', 'mesh', 'idRef:', 'idX:', 'idY:', 'baseRotation', 'rotation', 'translation', 'min', 'max',
             'offset', 'multiplier'],
            ['bfishTiller', 'bfishv_boat_motor', 'm0', 'mx', 'my', up, {'x': 0, 'y': 0, 'z': 1}, up, -45, 45, 0, 1,
             {'baseTranslationGlobal': {'x': mx, 'y': my, 'z': mz}}],
        ],
        'nodes': nodes,
        'beams': beams,
        'controller': [['fileName'], ['bfishBoat']],
    }
    with open(os.path.join(OUT, 'bfish_boat.jbeam'), 'w', newline='\n') as f:
        json.dump({'bfish_boat': boat}, f, indent=1)
    meshes = [vmesh(hull(), 'bfishv_boat_hull'), vmesh(motor(), 'bfishv_boat_motor')]
    used = dae.write_many(os.path.join(OUT, 'bfish_boat.dae'), meshes)
    from build import srgb_to_linear
    mats = {}
    for name in used:
        r, g, b, _, metal, rough = shapes.MATERIALS[name]
        mats[name] = {'name': name, 'mapTo': name, 'class': 'Material', 'version': 1.5,
                      'persistentId': str(uuid.uuid5(NS, name)),
                      'Stages': [{'baseColorFactor': [round(srgb_to_linear(c), 4) for c in (r, g, b)] + [1.0],
                                  'metallicFactor': metal, 'roughnessFactor': rough}]}
    with open(os.path.join(OUT, 'main.materials.json'), 'w', newline='\n') as f:
        json.dump(mats, f, indent=1)
    with open(os.path.join(OUT, 'info.json'), 'w', newline='\n') as f:
        json.dump({'Name': 'Inflatable boat', 'Author': 'Rod Trip', 'Type': 'Prop', 'isAuxiliary': True},
                  f, indent=1)
    print(f'{n} nodes, {total} kg, {len(mats)} materials -> {OUT}')


if __name__ == '__main__':
    main()
