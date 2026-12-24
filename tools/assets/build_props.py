"""Builds the physical items as one BeamNG "vehicle" model (mod/beamng_fishing/vehicles/bfish_item/): a rigid node cage
per item with our mesh on it (a flexbody), so fish, the cooler and the other containers (chest freezer, keepnet,
livewell), rods, bait packs and bags of ice are things in the world that fall, slide, ride in a car's boot and can be
picked up (lua/vehicle/controller/bfishItem.lua moves them when carried, makes fish flop, makes a container as heavy
as what's in it).

The same models, one file each, are written for the things packed in a car (art/shapes/beamngFishing/stow_*.dae:
beamngFishing/outing.lua draws them in its boot and on its seats), and their sizes (beamngFishing/props.lua).

One part per item in the slot "bfish_item_body"; the game picks it at spawn (config parts) with the variables $len (a
fish's length: its mesh is 1 m long) and $mass (kg).
    python tools/assets/build_props.py
"""
import itertools
import json
import os
import sys
import uuid

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import camp_shapes  # noqa: E402
import dae  # noqa: E402
import reels  # noqa: E402
import shapes  # noqa: E402
import trip  # noqa: E402
import workshop_shapes  # noqa: E402

ROOT = os.path.normpath(os.path.join(HERE, '..', '..'))
OUT = os.path.join(ROOT, 'mod', 'beamng_fishing', 'vehicles', 'bfish_item')
STOW = os.path.join(ROOT, 'mod', 'beamng_fishing', 'art', 'shapes', 'beamngFishing')
TOOLS = os.path.join(ROOT, 'mod', 'beamng_fishing', 'lua', 'ge', 'extensions', 'beamngFishing', 'toolshapes.lua')
PROPS = os.path.join(ROOT, 'mod', 'beamng_fishing', 'lua', 'ge', 'extensions', 'beamngFishing', 'props.lua')
NS = uuid.UUID('1f0f3a1e-2b3c-4d5e-8f90-a1b2c3d4e5f6')
GROUP = 'bfish_body'

# default masses (kg) for the items that are not fish (fish get theirs at spawn)
MASS = {'cooler': 4.0, 'rod_starter': 0.49, 'rod_carbon': 0.38, 'rod_cat': 1.1, 'rod_deepsea': 1.35, 'rod_titan': 3.05,
        'reel_penny': 0.24, 'reel_swift': 0.22, 'reel_ox': 0.7, 'reel_brass': 0.8, 'reel_titan': 2.1, 'pack_worm': 0.2,
        'pack_bread': 0.4, 'pack_spinner': 0.1, 'pack_shrimp': 0.25, 'pack_sinker': 0.3, 'junk_boot': 0.7,
        'junk_tyre': 9.0, 'freezer': 45.0, 'keepnet': 1.5, 'livewell': 18.0, 'ice': 2.5, 'pack_minnow': 0.6,
        'rest': 0.35, 'lantern': 1.1, 'trap': 0.9, 'boat': 28.0, 'chair': 2.6, 'fire': 7.0, 'wood': 3.0, 'tent': 4.5,
        'tentup': 4.6, 'debender': 2.4, 'beer': 0.6, 'cigar': 0.05}


def vmesh(mesh, name):
    """The mesh under the vehicle's own material names (bfishv_...: the world models keep theirs)."""
    table = {}
    for _, m in mesh.faces:
        if m not in table:
            v = 'bfishv_' + m[len('bfish_'):] if m.startswith('bfish_') else 'bfishv_' + m
            shapes.MATERIALS[v] = shapes.MATERIALS[m]
            if m in shapes.MAPS:
                shapes.MAPS[v] = shapes.MAPS[m]
            table[m] = v
    out = mesh.remap(table)
    out.name = name
    return out


def bounds(mesh):
    return mesh.bounds()


def r4(x):
    return round(x, 4)


def expr(v, scaled):
    """A coordinate: a number, or "$=$len*v" when the item is sized at spawn."""
    return f'$={r4(v)}*$len' if scaled else r4(v)


# a fish's spine: where its four cross-sections sit (0: the nose, 1: the tail's tip), and how stiff the joints
# between them are (a share of a section's own stiffness: the tail bends most)
FISH_SECTIONS = (0.03, 0.25, 0.5, 0.75, 0.95)
FISH_JOINTS = (0.4, 0.25, 0.1, 0.04)


def cage_fish(mesh, scaled):
    """Cross-sections along the fish, nose to tail fin (nodes fs<s><t|b|l|r>: top, bottom, left (+x), right), each a stiff diamond
    the size of the body there, joined to the next by softer beams: the fish bends. (The engine numbers nodes by name:
    lua/vehicle/controller/bfishItem.lua reads the names, items.lua knows the order.)"""
    (x0, y0, z0), (x1, y1, z1) = bounds(mesh)
    length = y1 - y0                                  # (the nose at y1, the tail's tip at y0)
    pts = {}
    for si, t in enumerate(FISH_SECTIONS):
        y = y1 - t * length
        slab = sorted(mesh.verts, key=lambda v: abs(v[1] - y))[:24]      # (the nearest ring of the body)
        hx = max(max(abs(v[0]) for v in slab) * 0.92, 0.012)        # (at its outline: the mesh can't sink past it)
        zl, zh = min(v[2] for v in slab), max(v[2] for v in slab)
        zm, hz = (zl + zh) / 2, max((zh - zl) / 2 * 0.92, 0.012)
        pts[f'fs{si}t'] = (0.0, y, zm + hz)
        pts[f'fs{si}b'] = (0.0, y, zm - hz)
        pts[f'fs{si}l'] = (hx, y, zm)
        pts[f'fs{si}r'] = (-hx, y, zm)
    n = len(pts)
    stiff = f'$=$mass/{n}*300000'
    ns = len(FISH_SECTIONS)
    beams = [({'beamSpring': stiff, 'beamDamp': f'$=$mass/{n}*150'},
              [(f'fs{si}{a}', f'fs{si}{b}') for si in range(ns) for a, b in itertools.combinations('tblr', 2)])]
    for si, share in enumerate(FISH_JOINTS):
        beams.append(({'beamSpring': f'$=$mass/{n}*{int(300000 * share)}', 'beamDamp': f'$=$mass/{n}*90'},
                      [(f'fs{si}{a}', f'fs{si + 1}{b}') for a in 'tblr' for b in 'tblr']))
    # (a long, soft spine over two joints: it curls, it doesn't fold)
    beams.append(({'beamSpring': f'$=$mass/{n}*12000', 'beamDamp': f'$=$mass/{n}*30'},
                  [(f'fs{si}{k}', f'fs{si + 2}{k}') for si in range(ns - 2) for k in 'tblr']))
    refs = ['fs2b', 'fs1b', 'fs2l', 'fs2t']          # ref, back (+y: toward the head), left (+x), up (+z)
    return {'pts': pts, 'refs': refs, 'tris': [], 'scaled': scaled, 'beams': beams}


def cage_box(mesh, inset=0.0, minHalf=0.02, grid=2):
    """A box round the mesh, rigid, with outward collision triangles: nodes c<x><y><z> on a grid x grid x 2 lattice
    (2: its 8 corners; 3: the floor and the lid with middles too, so it rests on a curved roof by its middle)."""
    (x0, y0, z0), (x1, y1, z1) = bounds(mesh)
    cx, cy, cz = (x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2
    hx, hy, hz = [max(minHalf, h - inset) for h in ((x1 - x0) / 2, (y1 - y0) / 2, (z1 - z0) / 2)]
    g = grid - 1
    pts = {}
    for i, j, k in itertools.product(range(grid), range(grid), (0, 1)):
        pts[f'c{i}{j}{k}'] = (cx - hx + 2 * hx * i / g, cy - hy + 2 * hy * j / g, cz + (hz if k else -hz))
    refs = ['c000', f'c0{g}0', f'c{g}00', 'c001']   # ref, back (+y), left (+x), up (+z)
    quads = []
    for i, j in itertools.product(range(g), range(g)):            # the floor and the lid
        for k in (0, 1):
            quads.append((f'c{i}{j}{k}', f'c{i + 1}{j}{k}', f'c{i + 1}{j + 1}{k}', f'c{i}{j + 1}{k}'))
    for i in range(g):                                            # the four walls
        for j in (0, g):
            quads.append((f'c{i}{j}0', f'c{i + 1}{j}0', f'c{i + 1}{j}1', f'c{i}{j}1'))
            quads.append((f'c{j}{i}0', f'c{j}{i + 1}0', f'c{j}{i + 1}1', f'c{j}{i}1'))
    tris = []
    for a, b, c, d in quads:
        tris.append([a, b, c])
        tris.append([a, c, d])
    # rigid: every node to every other; the spring and damping follow the node's mass (light nodes: soft numbers).
    # Each node has n-1 beams, so its stiffness is that many times one beam's: 3e5 per kg keeps it well under
    # BeamNG's 2 kHz step limit (1.5e6 blew up at spawn)
    # (every node is tied to all the others, so a node's stiffness grows with their number: each beam is scaled so a
    # node's total stays the 8-corner box's, 7 x 3e5 per kg. A 3 x 3 grid at 3e5 a beam went unstable at spawn.)
    n = len(pts)
    per = 7.0 / (n - 1)
    beams = [({'beamSpring': f'$=$mass/{n}*{int(300000 * per)}', 'beamDamp': f'$=$mass/{n}*{round(150 * per, 2)}'},
              list(itertools.combinations(list(pts), 2)))]
    return {'pts': pts, 'refs': refs, 'tris': tris, 'scaled': False, 'beams': beams}


def cage_open(mesh, inset=0.0, minHalf=0.02):
    """A box round the mesh with no collision faces: only its nodes touch things. No hull to float on: a keepnet
    hangs in the water where items.lua keeps it, a minnow trap's wire sinks."""
    cage = cage_box(mesh, inset, minHalf)
    cage['tris'] = []
    return cage


def outward(pts, tris):
    """Turn each collision triangle to face out of the cage (BeamNG collides on a triangle's front)."""
    cen = shapes.centre(list(pts.values()))
    out = []
    for t in tris:
        ps = [pts[n] for n in t]
        n = shapes.normal(ps)
        c = shapes.centre(ps)
        out.append(t if shapes.dot(n, shapes.sub(c, cen)) >= 0 else [t[0], t[2], t[1]])
    return out


def on_part(title, mesh_name):
    """A mesh on another part's nodes (a reel on a rod): no nodes of its own, so it weighs in the rod's."""
    return {'information': {'authors': 'Rod Trip', 'name': title, 'value': 0}, 'slotType': 'bfish_item_reel',
            'flexbodies': [['mesh', '[group]:', 'nonFlexMaterials'], [mesh_name, [GROUP], []]]}


def part(name, title, mesh_name, cage, mass_default):
    pts, refs, tris, scaled = cage['pts'], cage['refs'], cage['tris'], cage['scaled']
    n = len(pts)
    node_mass = f'$=$mass/{n}'
    nodes = [['id', 'posX', 'posY', 'posZ'], {'collision': True}, {'selfCollision': False},
             {'frictionCoef': 0.8}, {'nodeMaterial': '|NM_PLASTIC'}, {'nodeWeight': node_mass}, {'group': GROUP}]
    for nid, (x, y, z) in pts.items():
        nodes.append([nid, expr(x, scaled), expr(y, scaled), expr(z, scaled)])
    nodes.append({'group': ''})
    beams = [['id1:', 'id2:'], {'beamDeform': 'FLT_MAX', 'beamStrength': 'FLT_MAX'}]
    for opts, pairs in cage['beams']:
        beams.append(opts)
        beams.extend([a, b] for a, b in pairs)
    flex_opts = {}
    if scaled:
        flex_opts = {'scale': {'x': '$=$len', 'y': '$=$len', 'z': '$=$len'}}
    flex = [['mesh', '[group]:', 'nonFlexMaterials'], [mesh_name, [GROUP], [], flex_opts] if flex_opts
            else [mesh_name, [GROUP], []]]
    return {
        'information': {'authors': 'Rod Trip', 'name': title, 'value': 0},
        'slotType': 'bfish_item_body',
        'refNodes': [['ref:', 'back:', 'left:', 'up:'], refs],
        'flexbodies': flex,
        'nodes': nodes,
        'beams': beams,
        'triangles': [['id1:', 'id2:', 'id3:'], {'dragCoef': 0}] + (outward(pts, tris) if tris else []),
        'bfishMass': mass_default,
    }


def sized_part():
    """A part off a car (trip/cars.lua): a box as big as the part, sized at spawn ($hx, $hy, $hz: half its sides), as rigid as cage_box's. Its
    meshes are the car's own, hung on it as the game loads it."""
    pts = {f'c{i}{j}{k}': (i * 2 - 1, j * 2 - 1, k * 2 - 1) for i, j, k in itertools.product((0, 1), repeat=3)}
    cube = shapes.Mesh('cube')
    for q in pts.values():
        cube.v(q)
    cage = cage_box(cube)
    p = part('bfish_part', 'Part off a car', 'none', cage, 5.0)
    p['nodes'] = [n if not (isinstance(n, list) and n[0] in pts) else [n[0]] + [f"$={'-' if pts[n[0]][a] < 0 else ''}$h{'xyz'[a]}" for a in range(3)]
                  for n in p['nodes']]
    for n in p['nodes']:
        if isinstance(n, dict) and 'nodeMaterial' in n:
            n['nodeMaterial'] = '|NM_METAL'
    p['flexbodies'] = [['mesh', '[group]:', 'nonFlexMaterials']]
    return p


def write_props(sizes):
    """props.lua: each item's model box, x0 y0 z0 x1 y1 z1 (m)."""
    rows = [f"  {k} = {{ {', '.join(f'{v:.3f}' for v in list(a) + list(b))} }}," for k, (a, b) in sorted(sizes.items())]
    with open(PROPS, 'w', newline='\n', encoding='utf-8') as f:
        f.write('-- The items\' models: their boxes, x0 y0 z0 x1 y1 z1 (m; a fish\'s is 1 m long). Written by\n'
                '-- tools/assets/build_props.py: change that, not this.\nreturn {\n' + '\n'.join(rows) + '\n}\n')


def write_tools(box):
    """toolshapes.lua: where on the debender the game puts what moves, from the middle of its box (items.lua's frame)."""
    mid = [(a + b) / 2 for a, b in zip(*box)]
    rows = []
    for k, p in workshop_shapes.ANCHORS.items():
        q = p if k.endswith('Way') else [a - m for a, m in zip(p, mid)]
        rows.append(f"  {k} = {{ {', '.join(f'{v:.4f}' for v in q)} }},")
    with open(TOOLS, 'w', newline='\n', encoding='utf-8') as f:
        f.write('-- The debender\'s places: x (right), y (to its bit), z (up), m from the middle of its box. Written by\n'
                '-- tools/assets/build_props.py (workshop_shapes.py\'s ANCHORS): change that, not this.\nreturn {\n' + '\n'.join(rows) + '\n}\n')


def main():
    os.makedirs(OUT, exist_ok=True)
    meshes, parts, sizes = [], {}, {}

    def add(pid, title, mesh, cage_fn, mass, *cage_args):
        vm = vmesh(mesh, 'bfishv_' + pid)
        meshes.append(vm)
        parts['bfish_' + pid] = part('bfish_' + pid, title, vm.name, cage_fn(vm, *cage_args), mass)
        sizes[pid] = vm.bounds()
        if not pid.startswith('fish_'):                             # (the fish have theirs: build.py)
            dae.write(os.path.join(STOW, f'stow_{pid}.dae'), vm)

    for fid in shapes.FISH:
        add('fish_' + fid, fid, shapes.fish(fid), cage_fish, 1.0, True)
        add('fish_' + fid + '_gold', fid + ' (golden)', shapes.fish_gold(fid), cage_fish, 1.0, True)
    add('junk_boot', 'Old boot', shapes.boot(), cage_box, MASS['junk_boot'], 0.0)
    add('junk_tyre', 'Car tyre', shapes.tyre(), cage_box, MASS['junk_tyre'], 0.0)
    # the cooler: Poly Haven's model when tools/assets/import_cooler.py has brought it in (its own cooler.dae and
    # textures), else ours
    cooler = os.path.join(ROOT, 'tools', 'assets', 'cooler_model.json')
    imported = None
    if os.path.exists(cooler):
        with open(cooler, encoding='utf-8') as f:
            imported = json.load(f)
        (x0, y0, z0), (x1, y1, z1) = sizes['cooler'] = imported['bounds']   # (packed in a car: its own cooler.dae)
        box = shapes.Mesh(imported['mesh'])
        for q in itertools.product((x0, x1), (y0, y1), (z0, z1)):
            box.v(q)
        parts['bfish_cooler'] = part('bfish_cooler', 'Cooler', imported['mesh'], cage_box(box, 0.0, grid=3),
                                     MASS['cooler'])
    else:
        add('cooler', 'Cooler', shapes.prop_cooler(), cage_box, MASS['cooler'], 0.0)
    # the reels, and the rods with a slot for one (their cages as big as with the reel they come with)
    for rid in reels.REELS:
        add('reel_' + rid, rid + ' reel', reels.whole(rid), cage_box, MASS['reel_' + rid], 0.0, 0.02)
        parts['bfish_on_' + rid] = on_part(rid + ' reel, on a rod', 'bfishv_reel_' + rid)
    for rid, r in shapes.RODS.items():
        pid = 'rod_' + rid
        add(pid, rid + ' rod', shapes.rod_folded(rid), cage_box, MASS[pid], 0.0, 0.02)
        both = shapes.Mesh(pid).merge(shapes.rod_folded(rid)).merge(reels.whole(r['comes']))
        parts['bfish_' + pid] = part('bfish_' + pid, rid + ' rod', 'bfishv_' + pid, cage_box(both, 0.0, 0.02), MASS[pid])
        parts['bfish_' + pid]['slots'] = [['type', 'default', 'description'], ['bfish_item_reel', 'bfish_on_' + r['comes'], 'Reel']]
    for bid, fn in shapes.PACKS.items():
        add('pack_' + bid, bid, fn(), cage_box, MASS['pack_' + bid], 0.0, 0.015)
    # the other containers (flat-bottomed ones on a 3 x 3 grid: they ride in a pickup's bed) and a bag of ice
    add('freezer', 'Chest freezer', shapes.prop_freezer(), cage_box, MASS['freezer'], 0.0, 0.02, 3)
    add('livewell', 'Livewell', shapes.prop_livewell(), cage_box, MASS['livewell'], 0.0, 0.02, 3)
    add('keepnet', 'Keepnet', shapes.prop_keepnet(), cage_open, MASS['keepnet'])
    add('ice', 'Bag of ice', shapes.pack_ice(), cage_box, MASS['ice'], 0.0, 0.015)
    # camp gear (beamngFishing/camp.lua): standing on their feet (the bank stick a little wider than its stake)
    add('rest', 'Bank stick', shapes.camp_rest(), cage_box, MASS['rest'], 0.0, 0.03)
    add('lantern', 'Storm lantern', shapes.camp_lantern(), cage_box, MASS['lantern'], 0.0)
    add('trap', 'Minnow trap', shapes.camp_trap(), cage_open, MASS['trap'])
    add('boat', 'Inflatable boat (packed)', shapes.camp_boat(), cage_box, MASS['boat'], 0.0, 0.02, 3)
    add('chair', 'Folding chair', camp_shapes.chair(), cage_box, MASS['chair'], 0.0)
    add('fire', 'Fire bowl', camp_shapes.fire(), cage_box, MASS['fire'], 0.0)
    add('wood', 'Firewood', camp_shapes.wood(), cage_box, MASS['wood'], 0.0)
    add('tent', 'Tent (packed)', camp_shapes.tent(), cage_box, MASS['tent'], 0.0)
    add('tentup', 'Tent', camp_shapes.tentup(), cage_open, MASS['tentup'])

    # the workshop's (beamngFishing/bodywork.lua)
    add('debender', 'Debender', workshop_shapes.debender(), cage_box, MASS['debender'], 0.0, 0.03)
    add('beer', 'Bottle of beer', workshop_shapes.beer(), cage_box, MASS['beer'], 0.0, 0.02)
    add('cigar', 'Cigar', workshop_shapes.cigar(), cage_box, MASS['cigar'], 0.0, 0.012)

    parts['bfish_part'] = sized_part()

    # trip mode's, from every trip_<area>.py
    for tid, t in trip.items().items():
        add(tid, t.get('title', tid), t['mesh'](), {'box': cage_box, 'open': cage_open}[t.get('cage', 'box')], t['mass'], *t.get('cage_args', (0.0,) if t.get('cage', 'box') == 'box' else ()))

    write_props(sizes)
    write_tools(sizes['debender'])

    main_part = {
        'information': {'authors': 'Rod Trip', 'name': 'Fishing item', 'value': 0},
        'slotType': 'main',
        'slots': [['type', 'default', 'description'], ['bfish_item_body', 'bfish_cooler', 'Item']],
        'variables': [
            ['name', 'type', 'unit', 'category', 'default', 'min', 'max', 'title', 'description'],
            ['$len', 'range', 'm', 'Item', 0.4, 0.02, 4, 'Length', 'A fish\'s length (its mesh is 1 m long)'],
            ['$mass', 'range', 'kg', 'Item', 1.0, 0.01, 900, 'Mass', 'The item\'s mass'],
            *[['$h' + a, 'range', 'm', 'Item', 0.2, 0.01, 3, 'Half ' + a, 'A part off a car: half its box'] for a in 'xyz'],
        ],
        'controller': [['fileName'], ['bfishItem']],
    }
    jb = {'bfish_item': main_part}
    for k, v in parts.items():
        v = dict(v)
        v.pop('bfishMass', None)
        jb[k] = v
    with open(os.path.join(OUT, 'bfish_item.jbeam'), 'w', newline='\n') as f:
        json.dump(jb, f, indent=1)
    used = dae.write_many(os.path.join(OUT, 'bfish_item.dae'), meshes)
    mats = {}
    for name in used:
        r, g, b, a, metal, rough = shapes.MATERIALS[name]
        from build import srgb_to_linear
        mats[name] = {'name': name, 'mapTo': name, 'class': 'Material', 'version': 1.5,
                      'persistentId': str(uuid.uuid5(NS, name)),
                      'Stages': [{'baseColorFactor': [round(srgb_to_linear(c), 4) for c in (r, g, b)] + [1.0],
                                  'metallicFactor': metal, 'roughnessFactor': rough}]}
        if name in shapes.MAPS:
            mats[name]['Stages'][0]['baseColorMap'] = shapes.MAPS[name]
        if name in shapes.NORMALS:
            mats[name]['Stages'][0]['normalMap'] = shapes.NORMALS[name]
        if a < 1:                                                   # (see-through: the keepnet's mesh)
            mats[name]['Stages'][0]['opacityFactor'] = a
            mats[name].update({'translucent': True, 'translucentZWrite': False, 'castShadows': False})
    if imported:
        stage = dict(imported['maps'])
        stage['metallicFactor'] = 0
        mats[imported['material']] = {'name': imported['material'], 'mapTo': imported['material'], 'class': 'Material',
                                      'version': 1.5, 'persistentId': str(uuid.uuid5(NS, imported['material'])),
                                      'Stages': [stage, {}, {}, {}]}
    with open(os.path.join(OUT, 'main.materials.json'), 'w', newline='\n') as f:
        json.dump(mats, f, indent=1)
    with open(os.path.join(OUT, 'info.json'), 'w', newline='\n') as f:
        json.dump({'Name': 'Fishing item', 'Author': 'Rod Trip', 'Type': 'Prop', 'default_pc': 'cooler'}, f, indent=1)
    with open(os.path.join(OUT, 'cooler.pc'), 'w', newline='\n') as f:
        json.dump({'format': 2, 'model': 'bfish_item', 'parts': {'bfish_item_body': 'bfish_cooler'},
                   'vars': {'$mass': MASS['cooler']}}, f, indent=1)
    print(f'{len(parts)} item parts, {len(mats)} materials -> {OUT}')


if __name__ == '__main__':
    main()
