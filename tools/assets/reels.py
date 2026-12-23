"""The reels: three spinning reels (they hang under the rod) and two drum reels (they sit on top of it). Each is four
models: its body, its handle (the crank), the rotor of a spinning reel, and its spool; whole() puts them together for the
reel as a thing of its own, on a packed rod and in the icons.

All are drawn in the rod base's frame (shapes.rod_base: the origin at the seat, the rod along +y), on the side the guides
are on (-z). A drum reel's rod is turned over in the hands (rig.lua), so there it is on top, and its handle, on +x here, is
on the left like a spinning reel's (on -x here): the left hand winds.

geometry() says where everything turns, for rig.lua: build.py writes it to beamngFishing/tackleshapes.lua. A handle's axle
is the end of the shaft the body is drawn with, never a number of its own.
"""
import math

from shapes import Mesh, box, lathe, mat, pipe, sphere, tex_mat, torus, ROD_TEX

FOOT = (0.0, 0.012, -0.0118)        # where a reel's foot lies on the rod's seat

# kind; paint, line: colours (rod_textures.py paints them); metal: its bright parts; gear: turns of the rotor or the drum for
# one of the handle; knob: the handle's.
#   spin: k: how big (1: a real 3000 size, drawn; scaled from its foot); long: how much longer its spool is; arms: the
#   rotor's ('round', 'frame': light and open, 'thick')
#   drum: R: its side plates' radius (m); half: from the middle to a plate's inside; plate: how thick; arm: its handle's length
REELS = {
    'penny': dict(kind='spin', k=1.2, long=1.0, arms='round', paint='#b8322a', line='#e8e4da', metal='#9aa0a6', gear=4.2,
                  knob='cork'),
    'swift': dict(kind='spin', k=1.28, long=0.9, arms='frame', paint='#c9ccd0', line='#3a6ab0', metal='#5a8ad0', gear=5.8,
                  knob='bar'),
    'ox': dict(kind='spin', k=1.55, long=1.22, arms='thick', paint='#26282c', line='#d8d49a', metal='#c8963a', gear=4.0,
               knob='ball'),
    'brass': dict(kind='drum', R=0.037, half=0.026, plate=0.006, arm=0.058, paint='#c89a3e', line='#5a6a4a', metal='#e0c060',
                  gear=3.0, knob='wood'),
    'titan': dict(kind='drum', R=0.047, half=0.033, plate=0.008, arm=0.070, paint='#d8a72c', line='#2f7f5a', metal='#c4c8cc',
                  gear=2.6, knob='grip'),
}

MID = (0.0, 0.035, -0.055)          # a spinning reel's centre, as drawn
SHAFT = (-0.032, 0.023, -0.055)     # the end of its handle's shaft, as drawn: out of the housing behind the rotor, square
#                                     across the reel's axis and level with it, long enough for the arm to clear the rotor
SPIN_ARM, SPIN_KNOB = 0.045, 0.014  # its handle, as drawn: the arm, and how far out the knob's middle is


def materials(rid):
    r, T = REELS[rid], ROD_TEX + 'reel_' + rid + '_'
    n = 'bfish_reel_' + rid + '_'
    knob = {'cork': tex_mat('bfish_rod_starter_grip', ROD_TEX + 'starter_grip.color.png', 0.0, 0.85),
            'wood': mat('bfish_reel_wood', '#6e4526', 0.0, 0.42)}.get(r['knob']) or mat('bfish_reel_knob', '#1d1e20', 0.0, 0.7)
    return {'paint': tex_mat(n + 'paint', T + 'paint.color.png', 0.75 if r['kind'] == 'drum' else 0.45, 0.32),
            'line': tex_mat(n + 'line', T + 'line.color.png', 0.0, 0.5), 'metal': mat(n + 'metal', r['metal'], 0.85, 0.28),
            'steel': mat('bfish_reel_steel', '#b4b9be', 0.85, 0.28), 'dark': mat('bfish_reel_dark', '#1a1b1d', 0.3, 0.45),
            'red': mat('bfish_reel_red', '#b3261e', 0.3, 0.4), 'knob': knob}


def _scaled(rid, p):
    """A point of a spinning reel as drawn at its real size: k times bigger from its foot."""
    k = REELS[rid]['k']
    return tuple(FOOT[i] + (p[i] - FOOT[i]) * k for i in range(3))


def _grown(rid, m):
    k = REELS[rid]['k']
    return m.transform(lambda p: tuple(c * k for c in p))


def _drum(rid):
    """A drum reel's places: its middle, a plate's outside, its handle's axle (on the gear housing), where the line leaves."""
    r = REELS[rid]
    mid = (0.0, 0.016, FOOT[2] - 0.0065 - r['R'])
    out = r['half'] + r['plate']
    axle = (out + 0.010, mid[1] - 0.10 * r['R'], mid[2] + 0.10 * r['R'])
    guide = (0.0, mid[1] + r['R'] + 0.005, mid[2] - 0.42 * r['R'])
    return mid, out, axle, guide


def geometry(rid):
    """Where it turns, in the rod base's frame (m): centre (of the rotor and the spool), axle, arm and knob (the handle's
    knob from the axle: down the arm and out along it), side (-1: the handle on -x), line (where the line leaves: off the
    rotor's axis and ahead of the centre; a drum's: a point)."""
    r = REELS[rid]
    if r['kind'] == 'spin':
        k = r['k']
        return dict(kind='spin', gear=r['gear'], side=-1, centre=_scaled(rid, MID), axle=_scaled(rid, SHAFT), arm=SPIN_ARM * k,
                    knob=SPIN_KNOB * k, line=(0.0275 * k, 0.030 * r['long'] * k))
    mid, _, axle, guide = _drum(rid)
    return dict(kind='drum', gear=r['gear'], side=1, centre=mid, axle=axle, arm=r['arm'], knob=0.021, line=guide)


# ---------------------------------------------------------------------------------------------------------------
# spinning reels

def _spin_body(rid, M):
    r = REELS[rid]
    b = Mesh('body')
    cx, cy, cz = MID
    sx, sy, sz = SHAFT
    stem = 0.0042 if r['arms'] != 'thick' else 0.0052
    pipe(b, [(0, 0.012, -0.012), (0, 0.020, -0.022), (0, 0.026, -0.036)], stem, M['paint'], 10)
    lathe(b, FOOT, [(-0.014, 0.0), (-0.011, 0.0035), (0.0, 0.0044), (0.022, 0.0040), (0.026, 0.0)], M['paint'], sides=10)
    if r['arms'] == 'frame':                                       # slim, with a bright ring
        prof = [(-0.036, 0.0), (-0.034, 0.006), (-0.027, 0.0135), (-0.015, 0.0185), (-0.005, 0.0195), (0.0, 0.0185)]
        lathe(b, MID, [(-0.0335, 0.0074), (-0.031, 0.0104)], M['metal'], sides=20)
    else:
        prof = [(-0.034, 0.0), (-0.032, 0.008), (-0.026, 0.016), (-0.016, 0.0205), (-0.006, 0.021), (0.0, 0.019)]
        if r['arms'] == 'thick':                                   # a gold band round it, and a round end cap
            lathe(b, MID, [(-0.0350, 0.0), (-0.0345, 0.0062), (-0.0318, 0.0084)], M['metal'], sides=20)
            lathe(b, MID, [(-0.0068, 0.0212), (-0.0062, 0.0218), (-0.0036, 0.0216), (-0.003, 0.0206)], M['metal'], sides=24)
    lathe(b, MID, prof, M['paint'], sides=28, vtile=0.05)
    sphere(b, (cx - 0.013, sy, sz), 0.0125, M['paint'], rings=10, segs=20, squash=(0.8, 1.0, 1.0))
    lathe(b, (0, sy, sz), [(-0.0262, 0.0), (-0.0258, 0.0068), (-0.0245, 0.0074), (-0.0190, 0.0088)], M['paint'], sides=18,
          axis='x')                                                # the shaft's collar, and the shaft out of it
    lathe(b, (0, sy, sz), [(sx, 0.0042), (-0.0255, 0.0046)], M['steel'], sides=12, axis='x')
    lathe(b, (0, sy, sz), [(0.0165, 0.0070), (0.0200, 0.0064), (0.0212, 0.0)], M['metal'], sides=16, axis='x')   # (its cap)
    return b.transform(lambda p: _scaled(rid, p))


def _spin_rotor(rid, M):
    """The rotor, its origin at the reel's centre (it turns round y): the cup, two arms, the bail and the line roller."""
    r = REELS[rid]
    L = r['long']
    m = Mesh('rotor')
    o = (0, 0, 0)
    lathe(m, o, [(0.0, 0.0165), (0.002, 0.024), (0.010, 0.0262), (0.012, 0.0255)], M['paint'], sides=28)
    if r['arms'] == 'thick':
        lathe(m, o, [(0.0098, 0.0264), (0.0122, 0.0262)], M['metal'], sides=28)
    for sx in (1, -1):                                             # the arms, forward to the bail
        path = [(sx * 0.025, 0.006, 0), (sx * 0.0285, 0.020 * L, 0), (sx * 0.0275, 0.030 * L, 0)]
        if r['arms'] == 'frame':                                   # (two thin struts and a bridge)
            for dz in (-0.0052, 0.0052):
                pipe(m, [(path[0][0] * 0.98, path[0][1], dz), (path[1][0], path[1][1] * 0.9, dz * 0.75), path[2]], 0.0015,
                     M['paint'], 8)
            pipe(m, [(sx * 0.0278, 0.014, -0.0045), (sx * 0.0278, 0.014, 0.0045)], 0.0012, M['metal'], 6)
        else:
            pipe(m, path, 0.0026 if r['arms'] == 'round' else 0.0035, M['paint'], 10)
        sphere(m, (sx * 0.0285, 0.024 * L, 0), 0.0036, M['steel'], rings=6, segs=12)
    bail = [(0.0275 * math.cos(a), 0.030 * L + 0.006 * math.sin(a), 0.0275 * math.sin(a))
            for a in [math.pi * k / 20 for k in range(21)]]
    pipe(m, bail, 0.0012 if r['arms'] != 'thick' else 0.0016, M['steel'], 7)
    sphere(m, (0.0275, 0.030 * L, 0), 0.0036, M['steel'], rings=6, segs=12)                   # the line roller
    return _grown(rid, m)


def _spin_spool(rid, M):
    """The spool of line with its drag knob, its origin at the reel's centre (it turns round y when a fish takes line):
    notches or holes in its lip and a mark on the knob, so that you see it turn."""
    r = REELS[rid]
    L = r['long']

    def y(v):                                                      # (a longer spool: from the rotor's cup on)
        return 0.011 + (v - 0.011) * L

    m = Mesh('spool')
    o = (0, 0, 0)
    lathe(m, o, [(0.011, 0.0248), (0.013, 0.0248), (0.014, 0.0212)], M['metal'], sides=28)
    lathe(m, o, [(0.014, 0.0212), (y(0.033), 0.0204)], M['line'], sides=28)
    lathe(m, o, [(y(0.033), 0.0212), (y(0.034), 0.0248), (y(0.037), 0.0248), (y(0.039), 0.0175)], M['metal'], sides=28)
    n = 10 if r['arms'] == 'frame' else 6
    for k in range(n):
        a = 2 * math.pi * k / n
        sphere(m, (0.0212 * math.cos(a), y(0.0384), 0.0212 * math.sin(a)), 0.0021 if n < 10 else 0.0025, M['dark'], rings=4,
               segs=8)
    t = y(0.039)
    lathe(m, o, [(t, 0.0175), (t + 0.0004, 0.0110)], M['paint' if r['arms'] == 'frame' else 'metal'], sides=20)
    lathe(m, o, [(t, 0.0112), (t + 0.002, 0.0118), (t + 0.010, 0.0112), (t + 0.013, 0.006), (t + 0.014, 0.0)], M['dark'], sides=16)
    box(m, (-0.0015, t + 0.0125, 0.0), (0.0015, t + 0.0145, 0.0085), M['metal'])
    return _grown(rid, m)


def _spin_crank(rid, M):
    """The handle, its origin at the axle (it turns round x), out to -x: a hub, an arm down, the knob."""
    r = REELS[rid]
    m = Mesh('crank')
    lathe(m, (0, 0, 0), [(-0.0004, 0.0), (0.0, 0.0055), (0.002, 0.0062), (0.006, 0.0058), (0.0075, 0.0)], M['paint'], sides=16,
          axis='x')
    a = SPIN_ARM
    if r['arms'] == 'frame':                                       # (a curved, machined arm: two bars)
        for dy in (-0.0016, 0.0016):
            pipe(m, [(0.0042, dy * 1.8, -0.002), (0.0044, dy * 1.5 + 0.0035, -a * 0.5), (0.005, dy * 0.6, -a)], 0.0015, M['steel'], 8)
        sphere(m, (0.0040, 0.0, 0.0085), 0.0034, M['metal'], rings=6, segs=10)
        pipe(m, [(0.0040, 0, 0), (0.0040, 0, 0.0085)], 0.0016, M['steel'], 8)
    else:
        pipe(m, [(0.004, 0, -0.002), (0.0045, 0, -a * 0.53), (0.005, 0, -a)], 0.0024 if r['arms'] == 'round' else 0.0030,
             M['paint' if r['arms'] == 'round' else 'steel'], 10)
    k = (0, 0, -a)
    lathe(m, k, [(0.0035, 0.0), (0.004, 0.0028), (0.008, 0.0028)], M['steel'], sides=12, axis='x')
    if r['knob'] == 'ball':
        lathe(m, k, [(0.0075, 0.0032), (0.009, 0.0060), (0.012, 0.0076), (0.016, 0.0076), (0.0195, 0.0058), (0.0215, 0.0)],
              M['knob'], sides=18, axis='x')
        lathe(m, k, [(0.0136, 0.00775), (0.0148, 0.00775)], M['metal'], sides=18, axis='x')
    elif r['knob'] == 'bar':
        lathe(m, k, [(0.0075, 0.0030), (0.009, 0.0052), (0.012, 0.0046), (0.018, 0.0052), (0.021, 0.0060)], M['knob'], sides=14,
              axis='x')
        lathe(m, k, [(0.021, 0.0060), (0.0225, 0.0052), (0.0228, 0.0)], M['metal'], sides=14, axis='x')
    else:
        lathe(m, k, [(0.007, 0.0028), (0.009, 0.0058), (0.016, 0.0064), (0.021, 0.0055), (0.023, 0.0)], M['knob'], sides=14,
              axis='x', vtile=0.03)
    k = r['k']
    return _mirrored(m.transform(lambda p: (-p[0] * k, p[1] * k, p[2] * k)))


def _mirrored(m):
    """The faces of a mesh whose x was turned round, the right way out again."""
    m.faces = [(list(reversed(idx)), mt) for idx, mt in m.faces]
    return m


# ---------------------------------------------------------------------------------------------------------------
# drum reels

def _drum_body(rid, M):
    r = REELS[rid]
    R, half = r['R'], r['half']
    mid, out, axle, guide = _drum(rid)
    big = rid == 'titan'
    b = Mesh('body')
    # the foot on the seat, and the saddle the frame stands on
    lathe(b, FOOT, [(-0.018, 0.0), (-0.015, 0.0036), (0.004, 0.0046), (0.024, 0.0036), (0.027, 0.0)], M['steel'], sides=10)
    box(b, (-0.012, -0.002, FOOT[2] - 0.0105), (0.012, 0.030, FOOT[2] - 0.002), M['dark' if big else 'metal'])
    # two side plates: a rim, a face stepped in from it, a boss
    for s in (-1, 1):
        prof = [(half, 0.0), (half, R * 0.985), (half + 0.0012, R), (out - 0.0014, R), (out, R * 0.955), (out + 0.0002, R * 0.86),
                (out - 0.0012, R * 0.83), (out - 0.0012, R * 0.34), (out + 0.0012, R * 0.30), (out + 0.0014, 0.0)]
        lathe(b, mid, [(s * t, q) for t, q in prof], M['paint'], sides=40, axis='x')
        lathe(b, mid, [(s * (out - 0.0004), R * 0.72), (s * (out + 0.0003), R * 0.70), (s * (out + 0.0003), R * 0.64),
                       (s * (out - 0.0004), R * 0.62)], M['metal'], sides=36, axis='x')
        for k in range(6):                                         # (the screws)
            a = 2 * math.pi * (k + 0.5) / 6
            sphere(b, (s * out, mid[1] + R * 0.90 * math.cos(a), mid[2] + R * 0.90 * math.sin(a)), 0.0016, M['steel'], rings=4, segs=8)
    # the bars between them, clear of the way the line takes (over the top: -z here, to the front: +y)
    for deg in (15, 65, 115, 170, 215, 250):
        a = math.radians(deg)
        q = (mid[1] + (R - 0.0035) * math.cos(a), mid[2] + (R - 0.0035) * math.sin(a))
        pipe(b, [(-half - 0.001, *q), (half + 0.001, *q)], 0.0024 if big else 0.0020, M['paint' if big else 'metal'], 8)
    # the line's guide in front: two rods and a ring that would travel on them (the big one's angler lays the line himself)
    if not big:
        for dz in (-0.004, 0.004):
            pipe(b, [(-half - 0.001, guide[1] - 0.001, guide[2] + 0.007 + dz), (half + 0.001, guide[1] - 0.001, guide[2] + 0.007 + dz)],
                 0.0013, M['steel'], 7)
        for s in (-1, 1):
            pipe(b, [(s * half, mid[1] + R * 0.80, guide[2] + 0.007), (s * half, guide[1] + 0.001, guide[2] + 0.007)], 0.0040, M['paint'], 8)
        box(b, (-0.0045, guide[1] - 0.004, guide[2] + 0.001), (0.0045, guide[1] + 0.002, guide[2] + 0.013), M['metal'])
        torus(b, guide, 0.0034, 0.0010, M['steel'], axis='y', seg=14, sides=6)
    else:                                                          # lugs for a harness, on the top bar
        for s in (-1, 1):
            torus(b, (s * half * 0.72, mid[1] - 0.008, mid[2] - R - 0.0050), 0.0058, 0.0014, M['steel'], axis='x', seg=16, sides=7)
        pipe(b, [(-half, mid[1] - 0.008, mid[2] - R + 0.001), (half, mid[1] - 0.008, mid[2] - R + 0.001)], 0.0026, M['paint'], 8)
    # the gears' housing on the handle's side, and the shaft out of it to the axle
    ax, ay, az = axle
    g = R * (0.46 if big else 0.52)
    lathe(b, (0, ay, az), [(out - 0.001, g), (out + 0.0040, g * 0.97), (out + 0.0055, g * 0.86), (out + 0.0060, 0.0062),
                           (out + 0.0072, 0.0060), (out + 0.0072, 0.0044), (ax, 0.0042), (ax + 0.0002, 0.0)],
          M['paint'], sides=28, axis='x')
    # the other side: the click's button; the lever drag's quadrant on the big one
    lathe(b, (0, mid[1] + R * 0.45, mid[2] + R * 0.12), [(-out - 0.0042, 0.0), (-out - 0.0040, 0.0032), (-out - 0.0005, 0.0036)],
          M['dark'], sides=12, axis='x')
    if big:
        pipe(b, [(out + 0.0030, ay, az), (out + 0.0036, mid[1] + R * 0.55, mid[2] - R * 0.72), (out + 0.0036, mid[1] + R * 0.70, mid[2] - R * 0.98)],
             0.0020, M['steel'], 8)
        sphere(b, (out + 0.0036, mid[1] + R * 0.72, mid[2] - R * 1.02), 0.0050, M['red'], rings=7, segs=14)
    return b


def _drum_spool(rid, M):
    """The drum of line, its origin at its middle (it turns round x): rims, and a hub's screws."""
    r = REELS[rid]
    R, w = r['R'], r['half'] - 0.0012
    m = Mesh('spool')
    o = (0, 0, 0)
    lathe(m, o, [(-w + 0.0016, R * 0.70), (-w * 0.5, R * 0.735), (w * 0.5, R * 0.735), (w - 0.0016, R * 0.70)], M['line'], sides=32, axis='x')
    for s in (-1, 1):
        lathe(m, o, [(s * (w - 0.0018), R * 0.60), (s * (w - 0.0018), R * 0.83), (s * w, R * 0.84), (s * w, R * 0.60)], M['metal'], sides=32,
              axis='x')
        for k in range(8):                                         # (notches in the rims: you see it turn)
            a = 2 * math.pi * k / 8
            sphere(m, (s * (w - 0.0018), R * 0.80 * math.cos(a), R * 0.80 * math.sin(a)), 0.0018, M['dark'], rings=4, segs=8)
    return m


def _drum_crank(rid, M):
    """The handle, its origin at the axle (it turns round x), out to +x: the hub, a star drag (or a two-speed button), an
    arm with its counterweight, the knob."""
    r = REELS[rid]
    a = r['arm']
    big = rid == 'titan'
    m = Mesh('crank')
    o = (0, 0, 0)
    if not big:
        for k in range(5):
            t = 2 * math.pi * k / 5 + 0.3
            c, s = math.cos(t), math.sin(t)
            pipe(m, [(0.0016, 0, 0), (0.0022, 0.012 * c, 0.012 * s), (0.0030, 0.0185 * c, 0.0185 * s)], 0.0021, M['metal'], 8)
            sphere(m, (0.0032, 0.0195 * c, 0.0195 * s), 0.0034, M['metal'], rings=6, segs=12)
    lathe(m, o, [(-0.0004, 0.0), (0.0, 0.0078), (0.0040, 0.0078), (0.0052, 0.0070), (0.0105, 0.0066), (0.0118, 0.0052), (0.0122, 0.0)],
          M['steel'], sides=18, axis='x')
    if big:
        lathe(m, o, [(0.0120, 0.0040), (0.0150, 0.0038), (0.0156, 0.0)], M['red'], sides=14, axis='x')
    x0, x1 = 0.0062, 0.0092                                        # the arm: a flat bar, wider at the hub
    pts = [(0.0072, 0.020), (0.0085, 0.0), (0.0050 if not big else 0.0060, -a)]
    for (h0, z0), (h1, z1) in zip(pts, pts[1:]):
        v = [m.v(p) for p in ((x0, -h0, z0), (x0, h0, z0), (x0, h1, z1), (x0, -h1, z1), (x1, -h0, z0), (x1, h0, z0), (x1, h1, z1), (x1, -h1, z1))]
        c = ((x0 + x1) / 2, 0, (z0 + z1) / 2)
        for f in ((0, 1, 2, 3), (4, 5, 6, 7), (0, 3, 7, 4), (1, 2, 6, 5)):
            m.face([v[i] for i in f], M['steel'], away_from=c)
    lathe(m, (0, 0, 0.020), [(x0 - 0.0008, 0.0), (x0 - 0.0006, 0.0086), (x1 + 0.0010, 0.0086), (x1 + 0.0016, 0.0)], M['metal'], sides=18,
          axis='x')                                                # (the counterweight)
    lathe(m, (0, 0, -a), [(x0 - 0.0002, 0.0), (x0, 0.0062), (x1 + 0.0004, 0.0062), (x1 + 0.0006, 0.0030), (0.0120, 0.0030)], M['steel'],
          sides=14, axis='x')
    if big:                                                        # a grip for the whole hand
        prof = [(0.0115, 0.0040), (0.0125, 0.0092), (0.0170, 0.0106), (0.0230, 0.0098), (0.0290, 0.0104), (0.0320, 0.0080), (0.0326, 0.0)]
    else:
        prof = [(0.0115, 0.0040), (0.0130, 0.0066), (0.0190, 0.0088), (0.0250, 0.0084), (0.0300, 0.0058), (0.0312, 0.0)]
    lathe(m, (0, 0, -a), prof, M['knob'], sides=18, axis='x')
    return m


# ---------------------------------------------------------------------------------------------------------------

def parts(rid):
    """{ 'body', 'crank', 'spool' and, a spinning reel's, 'rotor' }: Mesh."""
    M = materials(rid)
    if REELS[rid]['kind'] == 'spin':
        out = {'body': _spin_body(rid, M), 'crank': _spin_crank(rid, M), 'rotor': _spin_rotor(rid, M), 'spool': _spin_spool(rid, M)}
    else:
        out = {'body': _drum_body(rid, M), 'crank': _drum_crank(rid, M), 'spool': _drum_spool(rid, M)}
    for k, m in out.items():
        m.name = f'reel_{rid}_{k}'
    return out


def whole(rid):
    """The reel at rest, on the rod's seat: its handle folded back along the rod."""
    p, g = parts(rid), geometry(rid)
    m = Mesh(f'reel_{rid}')
    m.merge(p['body'])
    m.merge(p['crank'].transform(lambda q: (q[0], q[2], -q[1])), at=g['axle'])
    for k in ('rotor', 'spool'):
        if k in p:
            m.merge(p[k], at=g['centre'])
    return m


def meshes():
    return {m.name: m for rid in REELS for m in parts(rid).values()}
