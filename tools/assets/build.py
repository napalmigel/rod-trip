"""Builds the mod's art from shapes.py:
  mod/beamng_fishing/art/shapes/beamngFishing/*.dae and main.materials.json (the game's models)
  mod/beamng_fishing/ui/modules/apps/BeamNGFishingHud/icons/*.png (the UI's icons, rendered in Blender)
  tools/assets/out/beamngFishing.blend (every model laid out, for looking at or editing by hand)

    blender -b --factory-startup --python tools/assets/build.py            # all of it
    python tools/assets/build.py --no-render                                # the models only (no Blender; needs numpy)
"""
import json
import math
import os
import sys
import uuid

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import camp_shapes  # noqa: E402
import trip  # noqa: E402
import workshop_shapes  # noqa: E402
import dae  # noqa: E402
import reels  # noqa: E402
import shapes  # noqa: E402

ROOT = os.path.normpath(os.path.join(HERE, '..', '..'))
MOD = os.path.join(ROOT, 'mod', 'beamng_fishing')
SHAPES_DIR = os.path.join(MOD, 'art', 'shapes', 'beamngFishing')
RIG = os.path.join(MOD, 'lua', 'ge', 'extensions', 'beamngFishing', 'tackleshapes.lua')
ICONS_DIR = os.path.join(MOD, 'ui', 'modules', 'apps', 'BeamNGFishingHud', 'icons')
BLEND = os.path.join(HERE, 'out', 'beamngFishing.blend')
ICON_PX = 192
NS = uuid.UUID('6b7c1d2e-0f3a-4c5b-9d8e-7f6a5b4c3d2e')


def write_rig():
    """tackleshapes.lua: the rods' and the reels' measures as they're built, for rig.lua: it puts the parts there every frame."""
    n = lambda v: f'{v:.4f}'.rstrip('0').rstrip('.')
    row = lambda q: '{ ' + ', '.join(n(c) for c in q) + ' }'
    out = ["-- The rods' and the reels' measures (m), for rig.lua. Written by tools/assets/build.py from shapes.py and reels.py: change",
           '-- those, not this.', 'return {', "  -- the blank's three segments' lengths; the guides: the piece they're on, how far along it, how far",
           '  -- under its middle the ring is', '  RODS = {']
    for rid, r in shapes.RODS.items():
        out.append(f"    {rid} = {{ segs = {row([s[0] for s in r['segs']])}, guides = {{ {', '.join(row(g) for g in shapes.rod_guides(rid))} }} }},")
    out += ['  },', "  -- centre: what the rotor and the spool turn round; axle: the handle's; arm, knob: its knob from there; side: which way out;",
            "  -- line: where the line leaves (spin: off the rotor's axis, ahead of the centre; drum: a point)", '  REELS = {']
    for rid in reels.REELS:
        g = reels.geometry(rid)
        out.append(f"    {rid} = {{ kind = '{g['kind']}', gear = {n(g['gear'])}, side = {g['side']}, centre = {row(g['centre'])}, axle = {row(g['axle'])}, "
                   f"arm = {n(g['arm'])}, knob = {n(g['knob'])},\n      line = {row(g['line'])} }},")
    out += ['  },', '}', '']
    with open(RIG, 'w', newline='\n', encoding='utf-8') as f:
        f.write('\n'.join(out))


def write_models():
    write_rig()
    os.makedirs(SHAPES_DIR, exist_ok=True)
    meshes = shapes.game_meshes()
    used = set()
    tris = 0
    for name, m in meshes.items():
        tris += dae.write(os.path.join(SHAPES_DIR, name + '.dae'), m)
        used.update(mt for _, mt in m.faces)
    mats = {}
    for name in sorted(used):
        r, g, b, a, metal, rough = shapes.MATERIALS[name]
        # linear values (BeamNG's baseColorFactor, as BeamNG.Earth's tools note): shapes.py's colours are sRGB
        lin = [round(srgb_to_linear(c), 4) for c in (r, g, b)]
        stage = {'baseColorFactor': lin + [1.0],
                 'metallicFactor': metal, 'roughnessFactor': rough}
        if name in shapes.MAPS:
            stage['baseColorMap'] = shapes.MAPS[name]           # (a painted skin: fish_textures.py)
        if name in shapes.NORMALS:
            stage['normalMap'] = shapes.NORMALS[name]
        if name in shapes.EMISSIVE:                             # (its own light: a lit lantern's globe)
            stage.update({'emissive': True, 'emissiveFactor': lin, 'emissiveIntensityNits': shapes.EMISSIVE[name]})
        m = {'name': name, 'mapTo': name, 'class': 'Material', 'version': 1.5,
             'persistentId': str(uuid.uuid5(NS, name)), 'Stages': [stage], 'doubleSided': False}
        if a < 1:
            stage['opacityFactor'] = a
            m.update({'translucent': True, 'translucentZWrite': False, 'castShadows': False})   # (both faces built)
        mats[name] = m
    with open(os.path.join(SHAPES_DIR, 'main.materials.json'), 'w', newline='\n') as f:
        json.dump(mats, f, indent=1)
    print(f'{len(meshes)} models, {tris} triangles, {len(mats)} materials -> {SHAPES_DIR}')
    return meshes


# ---------------------------------------------------------------------------------------------------------------
# Blender: the icons and the .blend

def srgb_to_linear(c):
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def blender_material(bpy, name, cache):
    if name in cache:
        return cache[name]
    r, g, b, a, metal, rough = shapes.MATERIALS[name]
    m = bpy.data.materials.new(name)
    lin = (srgb_to_linear(r), srgb_to_linear(g), srgb_to_linear(b), a)
    m.diffuse_color = lin
    metal = metal * 0.45                      # (Workbench lights a full metal from a black world: dark)
    m.metallic, m.roughness = metal, rough
    m.use_nodes = True
    bsdf = m.node_tree.nodes.get('Principled BSDF')
    if bsdf:
        bsdf.inputs['Base Color'].default_value = lin
        bsdf.inputs['Metallic'].default_value = metal
        bsdf.inputs['Roughness'].default_value = rough
        bsdf.inputs['Alpha'].default_value = a
    if name in shapes.MAPS:                       # a painted skin: an image texture (Workbench shows it in TEXTURE mode)
        tex = m.node_tree.nodes.new('ShaderNodeTexImage')
        tex.image = bpy.data.images.load(os.path.join(MOD, shapes.MAPS[name].lstrip('/')), check_existing=True)
        if bsdf:
            m.node_tree.links.new(tex.outputs['Color'], bsdf.inputs['Base Color'])
        m.node_tree.nodes.active = tex
    cache[name] = m
    return m


def blender_object(bpy, mesh, cache, collection):
    me = bpy.data.meshes.new(mesh.name)
    me.from_pydata(mesh.verts, [], [f for f, _ in mesh.faces])
    names = []
    for _, mt in mesh.faces:
        if mt not in names:
            names.append(mt)
    for n in names:
        me.materials.append(blender_material(bpy, n, cache))
    for fi, (poly, (_, mt)) in enumerate(zip(me.polygons, mesh.faces)):
        poly.material_index = names.index(mt)
        poly.use_smooth = fi in mesh.smooth
    if len(mesh.uvs) == len(mesh.verts):
        uv = me.uv_layers.new(name='UVMap')
        for loop in me.loops:
            uv.data[loop.index].uv = mesh.uvs[loop.vertex_index]
    me.update()
    ob = bpy.data.objects.new(mesh.name, me)
    collection.objects.link(ob)
    return ob


def as_held(m, reel):
    """The way up it's held: a drum reel on top of the rod (its handle on -x then, like a spinning reel's)."""
    return m.transform(lambda p: (-p[0], p[1], -p[2])) if reels.REELS[reel]['kind'] == 'drum' else m


def icon_meshes():
    out = {}
    for fid in shapes.FISH:
        out[f'fish_{fid}'] = shapes.fish(fid)
        out[f'fish_{fid}_gold'] = shapes.fish_gold(fid)
    out['fish_boot'] = shapes.boot()
    out['fish_tyre'] = shapes.tyre()
    for rid in shapes.RODS:
        for reel in reels.REELS:                              # (each with each reel: what's on it is seen)
            out[f'rod_{rid}_{reel}'] = as_held(shapes.rod_assembled(rid, reel), reel)
    for reel in reels.REELS:
        out[f'reel_{reel}'] = as_held(reels.whole(reel), reel)
    for bid, fn in shapes.BAIT_PROPS.items():
        out[f'bait_{bid}'] = fn()
    out['cooler'] = shapes.prop_cooler()
    for kind, fn in shapes.BOXES.items():
        out[kind] = fn()
    out['ice'] = shapes.pack_ice()
    out['bobber'] = shapes.bobber()
    for cid, fn in {**shapes.CAMP, **camp_shapes.ITEMS, **workshop_shapes.ITEMS, **{k: t['mesh'] for k, t in trip.items().items()}}.items():
        out[f'camp_{cid}'] = fn()
    out.update({k: fn() for k, fn in trip.icons().items()})
    return out


# Things that fill an oblong cell of the inventory (grids.lua's CELLS): the icon's width over its height, and what of the
# thing is in the picture (None: all of it; 'top': the upper half, for a stick)
OBLONG = {'camp_rest': (0.5, 'top'), 'camp_lantern': (0.5, None), 'camp_tent': (3.0, None), 'camp_wood': (2.0, None)}


def render_icons(bpy, meshes):
    from mathutils import Vector
    os.makedirs(ICONS_DIR, exist_ok=True)
    scene = bpy.context.scene
    scene.render.engine = 'BLENDER_WORKBENCH'
    scene.display.shading.light = 'STUDIO'
    scene.display.shading.color_type = 'MATERIAL'
    scene.display.shading.show_cavity = True
    scene.display.shading.cavity_type = 'WORLD'
    scene.display.shading.show_object_outline = True
    scene.display.shading.object_outline_color = (0.05, 0.05, 0.07)
    scene.render.film_transparent = True
    scene.render.resolution_x = scene.render.resolution_y = ICON_PX
    scene.render.image_settings.file_format = 'PNG'
    scene.render.image_settings.color_mode = 'RGBA'
    scene.view_settings.view_transform = 'Standard'

    work = bpy.data.collections.new('icon_work')
    scene.collection.children.link(work)
    cam_data = bpy.data.cameras.new('icon_cam')
    cam_data.type = 'ORTHO'
    cam = bpy.data.objects.new('icon_cam', cam_data)
    scene.collection.objects.link(cam)
    scene.camera = cam
    cache = {}
    for name, mesh in meshes.items():
        ob = blender_object(bpy, mesh, cache, work)
        lo, hi = mesh.bounds()
        c = Vector(((lo[0] + hi[0]) / 2, (lo[1] + hi[1]) / 2, (lo[2] + hi[2]) / 2))
        size = max(hi[0] - lo[0], hi[1] - lo[1], hi[2] - lo[2])
        if name.startswith('rod_'):
            d = Vector((-1.0, 0.45, 0.40)).normalized()      # the rod lies diagonally across the icon, its handle's side to us
            c = Vector((0, 0.045, -0.015 if hi[2] < 0.06 else 0.025))   # framed on the reel
            size = 0.40
        elif name.startswith('reel_'):
            d = Vector((-1.0, 0.75, 0.42)).normalized()      # the handle's side and the spool
            size *= 1.24
        elif name.startswith('fish_flounder'):
            d = Vector((0.25, 0.1, 1.0)).normalized()        # a flatfish from above
        elif name == 'bait_bread':
            d = Vector((0.35, -1.0, 0.45)).normalized()
        elif name == 'camp_catalogue':
            d = Vector((0.16, -0.5, 1.0)).normalized()       # its cover, the right way up
        elif name.startswith('fish_'):
            d = Vector((1.0, 0.18, 0.32)).normalized()       # the fish's side, a little from the front and above
        else:
            d = Vector((1.0, 0.6, 0.55)).normalized()
        textured = any(mt in shapes.MAPS for _, mt in mesh.faces)
        scene.display.shading.color_type = 'TEXTURE' if textured else 'MATERIAL'
        cam.location = c + d * (size * 4 + 1)
        cam.rotation_euler = (-d).to_track_quat('-Z', 'Y').to_euler()
        cam_data.ortho_scale = size * 1.12
        # a fish is long: a wide icon (2:1) it fills, framed on its length or twice its height (or width, a flatfish)
        wide = name.startswith('fish_') and name not in ('fish_boot', 'fish_tyre')
        scene.render.resolution_x = ICON_PX * 2 if wide else ICON_PX
        if wide:
            depth = (hi[0] - lo[0]) if name.startswith('fish_flounder') else (hi[2] - lo[2])
            cam_data.ortho_scale = max(hi[1] - lo[1], 2 * depth) * 1.06
        if name in OBLONG:
            aspect, part = OBLONG[name]
            sx, sy, sz = (hi[i] - lo[i] for i in range(3))
            if aspect > 1:                                   # lying down: seen across its length, a little from above
                d = Vector((0.18, -1.0, 0.42) if sx > sy else (1.0, 0.18, 0.42)).normalized()
                across, tall = max(sx, sy) * 1.04, sz * 0.92 + min(sx, sy) * 0.42
            else:                                            # standing: upright
                d = Vector((1.0, 0.35, 0.22)).normalized()
                across, tall = max(sx, sy) * 1.06, sz
                if part == 'top':
                    tall = sz * 0.42
                    c.z = hi[2] - tall / 2
            cam.location = c + d * (size * 4 + 1)
            cam.rotation_euler = (-d).to_track_quat('-Z', 'Y').to_euler()
            scene.render.resolution_x = int(ICON_PX * max(1, aspect))
            scene.render.resolution_y = int(ICON_PX * max(1, 1 / aspect))
            # (the scale is the longer side's)
            cam_data.ortho_scale = max(across, tall * aspect) * 1.06 if aspect > 1 else max(tall, across / aspect) * 1.06
        else:
            scene.render.resolution_y = ICON_PX
        if name.startswith('rod_'):
            cam.rotation_euler.rotate_axis('Z', math.radians(30))
        scene.render.filepath = os.path.join(ICONS_DIR, name + '.png')
        bpy.ops.render.render(write_still=True)
        work.objects.unlink(ob)
        bpy.data.objects.remove(ob)
    bpy.data.collections.remove(work)
    bpy.data.objects.remove(cam)
    print(f'{len(meshes)} icons -> {ICONS_DIR}')


def save_blend(bpy, meshes):
    for ob in list(bpy.data.objects):
        bpy.data.objects.remove(ob)
    cache = {}
    groups = {}
    x = {}
    for name, mesh in meshes.items():
        group = name.split('_')[0]
        if group not in groups:
            groups[group] = bpy.data.collections.new(group)
            bpy.context.scene.collection.children.link(groups[group])
            x[group] = 0.0
        ob = blender_object(bpy, mesh, cache, groups[group])
        lo, hi = mesh.bounds()
        ob.location = (x[group] - lo[0], {'fish': 0, 'rod': 3, 'bobber': 6, 'ripple': 6, 'splash': 6}.get(group, 6), 0)
        x[group] += (hi[0] - lo[0]) + 0.4 if group != 'fish' else 0.0
        if group == 'fish':
            ob.location = (x[group], 0, 0)
            x[group] += 0.6
    os.makedirs(os.path.dirname(BLEND), exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=BLEND)
    print(f'saved {BLEND}')


def main():
    write_models()
    try:
        import bpy
    except ImportError:
        if '--no-render' not in sys.argv:
            print('(not in Blender: icons not rendered)')
        return
    if '--no-render' in sys.argv:
        return
    for ob in list(bpy.data.objects):
        bpy.data.objects.remove(ob)
    only = [a[7:].split(',') for a in sys.argv if a.startswith('--only=')]
    if only:                                                 # (after "--": --only=camp_tent,camp_wood)
        render_icons(bpy, {k: m for k, m in icon_meshes().items() if k in only[0]})
        return
    render_icons(bpy, icon_meshes())
    game = shapes.game_meshes()
    save_blend(bpy, game)


if __name__ == '__main__':
    main()
