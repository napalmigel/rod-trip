"""The cooler, from Poly Haven's "Plastic Container" (CC0, by PierreB3D: https://polyhaven.com/a/plastic_container):
downloaded (glTF, 1k textures), laid along x at a cooler's size, repainted (a blue tub, a white lid), and written to
mod/beamng_fishing/vehicles/bfish_item/: cooler.dae (the mesh bfishv_cooler) and its textures (cooler_*.png, named as
BeamNG reads them: .color, .normal, .data). tools/assets/cooler_model.json gets its bounds and material, for
build_props.py: the cage, main.materials.json.
    blender -b --factory-startup --python tools/assets/import_cooler.py
    python tools/assets/build_props.py
"""
import json
import os
import urllib.request

import bpy
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.normpath(os.path.join(HERE, '..', '..'))
OUT = os.path.join(ROOT, 'mod', 'beamng_fishing', 'vehicles', 'bfish_item')
CACHE = os.path.join(HERE, 'out', 'polyhaven', 'plastic_container')
ASSET = 'plastic_container'
LENGTH = 0.62                       # m: the cooler's length (the box is 0.9 m)
NAME = 'bfishv_cooler'
MATERIAL = 'bfishv_cooler_ph'
VFS = '/vehicles/bfish_item/'       # (where the game finds the textures)


def get(url, path):
    if not os.path.exists(path):
        os.makedirs(os.path.dirname(path), exist_ok=True)
        req = urllib.request.Request(url, headers={'User-Agent': 'beamng-fishing-build'})
        with urllib.request.urlopen(req, timeout=120) as r, open(path, 'wb') as f:
            f.write(r.read())
    return path


def fetch():
    """The glTF (1k) with its buffer and textures, and the DirectX normal map, cached under tools/assets/out/."""
    with urllib.request.urlopen(urllib.request.Request(f'https://api.polyhaven.com/files/{ASSET}',
                                                       headers={'User-Agent': 'beamng-fishing-build'}), timeout=60) as r:
        files = json.loads(r.read().decode('utf-8'))
    gl = files['gltf']['1k']['gltf']
    gltf = get(gl['url'], os.path.join(CACHE, os.path.basename(gl['url'])))
    for rel, inc in gl['include'].items():
        get(inc['url'], os.path.join(CACHE, rel))
    nor = get(files['nor_dx']['1k']['jpg']['url'], os.path.join(CACHE, 'nor_dx_1k.jpg'))
    arm = os.path.join(CACHE, 'textures', f'{ASSET}_arm_1k.jpg')
    diff = os.path.join(CACHE, 'textures', f'{ASSET}_diff_1k.jpg')
    return gltf, diff, arm, nor


def pixels(path):
    img = bpy.data.images.load(path)
    w, h = img.size
    a = np.array(img.pixels[:], dtype=np.float32).reshape(h, w, 4)
    return img, a


def save(a, w, h, path, name):
    img = bpy.data.images.new(name, w, h, alpha=True)
    img.pixels[:] = a.reshape(-1)
    img.filepath_raw = path
    img.file_format = 'PNG'
    img.save()


def repaint(src, path):
    """The red lid white, the black tub a cooler's blue; the clips and the label as they are."""
    img, a = pixels(src)
    h, w = a.shape[:2]
    r, g, b = a[..., 0], a[..., 1], a[..., 2]
    lum = 0.299 * r + 0.587 * g + 0.114 * b
    lid = (r > 0.12) & (r > g * 1.6) & (r > b * 1.6)
    tub = ~lid & (np.maximum(np.maximum(r, g), b) - np.minimum(np.minimum(r, g), b) < 0.12) & (lum < 0.35)
    out = a.copy()
    white = np.clip(0.56 + lum * 0.9, 0, 0.93)
    for c, k in enumerate((1.0, 0.99, 0.96)):
        out[..., c] = np.where(lid, white * k, out[..., c])
    shade = np.clip(0.55 + lum * 2.6, 0, 1.4)
    for c, k in enumerate((0.10, 0.27, 0.56)):
        out[..., c] = np.where(tub, np.clip(k * shade, 0, 1), out[..., c])
    save(out, w, h, path, 'cooler_d')


def channel(src, c, path, name):
    img, a = pixels(src)
    h, w = a.shape[:2]
    out = np.repeat(a[..., c:c + 1], 4, axis=2)
    out[..., 3] = 1.0
    save(out, w, h, path, name)


def write_dae(path, ob):
    """The mesh as Collada (Blender 5 no longer exports it): its triangles with each corner's normal and UV, one
    material, one node named as the mesh (BeamNG's flexbody finds it by that name). Z up, metres."""
    me = ob.data
    me.calc_loop_triangles()
    uv = me.uv_layers.active.data
    normals = me.corner_normals
    pos, nrm, tex, idx = [], [], [], []
    for v in me.vertices:
        pos.extend(v.co[:])
    for tri in me.loop_triangles:
        for li, vi in zip(tri.loops, tri.vertices):
            idx.extend((vi, len(nrm) // 3, len(tex) // 2))
            nrm.extend(normals[li].vector[:])
            tex.extend(uv[li].uv[:])
    f = lambda xs: ' '.join(f'{x:.5f}' for x in xs)
    nl = chr(10)
    xml = nl.join([
        '<?xml version="1.0" encoding="utf-8"?>',
        '<COLLADA xmlns="http://www.collada.org/2005/11/COLLADASchema" version="1.4.1">',
        '<asset><unit name="meter" meter="1"/><up_axis>Z_UP</up_axis></asset>',
        f'<library_effects><effect id="{MATERIAL}-fx"><profile_COMMON><technique sid="common"><lambert><diffuse>'
        f'<color>1 1 1 1</color></diffuse></lambert></technique></profile_COMMON></effect></library_effects>',
        f'<library_materials><material id="{MATERIAL}" name="{MATERIAL}"><instance_effect url="#{MATERIAL}-fx"/>'
        f'</material></library_materials>',
        f'<library_geometries><geometry id="g" name="{NAME}"><mesh>',
        f'<source id="g-pos"><float_array id="g-pos-a" count="{len(pos)}">{f(pos)}</float_array><technique_common>'
        f'<accessor source="#g-pos-a" count="{len(pos) // 3}" stride="3"><param name="X" type="float"/>'
        f'<param name="Y" type="float"/><param name="Z" type="float"/></accessor></technique_common></source>',
        f'<source id="g-nrm"><float_array id="g-nrm-a" count="{len(nrm)}">{f(nrm)}</float_array><technique_common>'
        f'<accessor source="#g-nrm-a" count="{len(nrm) // 3}" stride="3"><param name="X" type="float"/>'
        f'<param name="Y" type="float"/><param name="Z" type="float"/></accessor></technique_common></source>',
        f'<source id="g-uv"><float_array id="g-uv-a" count="{len(tex)}">{f(tex)}</float_array><technique_common>'
        f'<accessor source="#g-uv-a" count="{len(tex) // 2}" stride="2"><param name="S" type="float"/>'
        f'<param name="T" type="float"/></accessor></technique_common></source>',
        '<vertices id="g-vtx"><input semantic="POSITION" source="#g-pos"/></vertices>',
        f'<triangles material="m0" count="{len(idx) // 9}"><input semantic="VERTEX" source="#g-vtx" offset="0"/>'
        '<input semantic="NORMAL" source="#g-nrm" offset="1"/><input semantic="TEXCOORD" source="#g-uv" offset="2" set="0"/>'
        f'<p>{" ".join(str(i) for i in idx)}</p></triangles>',
        '</mesh></geometry></library_geometries>',
        f'<library_visual_scenes><visual_scene id="scene"><node id="{NAME}" name="{NAME}"><instance_geometry url="#g">'
        f'<bind_material><technique_common><instance_material symbol="m0" target="#{MATERIAL}"/></technique_common>'
        '</bind_material></instance_geometry></node></visual_scene></library_visual_scenes>',
        '<scene><instance_visual_scene url="#scene"/></scene>',
        '</COLLADA>', ''])
    with open(path, 'w', newline=nl, encoding='utf-8') as fh:
        fh.write(xml)
    return len(idx) // 9


def main():
    gltf, diff, arm, nor = fetch()
    for ob in list(bpy.data.objects):
        bpy.data.objects.remove(ob)
    bpy.ops.import_scene.gltf(filepath=gltf)
    meshes = [ob for ob in bpy.context.scene.objects if ob.type == 'MESH']
    bpy.ops.object.select_all(action='DESELECT')
    for ob in meshes:
        ob.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    if len(meshes) > 1:
        bpy.ops.object.join()
    ob = bpy.context.view_layer.objects.active
    bpy.ops.object.parent_clear(type='CLEAR_KEEP_TRANSFORM')
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    # laid along x, scaled to LENGTH, centred on x and y, standing on z = 0
    vs = np.array([v.co[:] for v in ob.data.vertices])
    lo, hi = vs.min(axis=0), vs.max(axis=0)
    if hi[1] - lo[1] > hi[0] - lo[0]:
        ob.rotation_euler = (0, 0, np.pi / 2)
        bpy.ops.object.transform_apply(rotation=True)
        vs = np.array([v.co[:] for v in ob.data.vertices])
        lo, hi = vs.min(axis=0), vs.max(axis=0)
    k = LENGTH / (hi[0] - lo[0])
    ob.location = (-(lo[0] + hi[0]) / 2 * k, -(lo[1] + hi[1]) / 2 * k, -lo[2] * k)
    ob.scale = (k, k, k)
    bpy.ops.object.transform_apply(location=True, scale=True)
    vs = np.array([v.co[:] for v in ob.data.vertices])
    lo, hi = vs.min(axis=0), vs.max(axis=0)
    ob.name = ob.data.name = NAME
    for slot in ob.material_slots:
        if slot.material:
            slot.material.name = MATERIAL
    # the textures, repainted and split (the game reads plain maps)
    repaint(diff, os.path.join(OUT, 'cooler_d.color.png'))
    channel(arm, 0, os.path.join(OUT, 'cooler_ao.data.png'), 'cooler_ao')
    channel(arm, 1, os.path.join(OUT, 'cooler_r.data.png'), 'cooler_r')
    _, n = pixels(nor)
    save(n, n.shape[1], n.shape[0], os.path.join(OUT, 'cooler_n.normal.png'), 'cooler_n')
    tris = write_dae(os.path.join(OUT, 'cooler.dae'), ob)
    with open(os.path.join(ROOT, 'tools', 'assets', 'cooler_model.json'), 'w', newline='\n') as f:
        json.dump({'source': 'Poly Haven "Plastic Container" (CC0, PierreB3D): https://polyhaven.com/a/plastic_container',
                   'mesh': NAME, 'material': MATERIAL,
                   'bounds': [[round(float(x), 4) for x in lo], [round(float(x), 4) for x in hi]],
                   'maps': {'baseColorMap': VFS + 'cooler_d.color.png', 'normalMap': VFS + 'cooler_n.normal.png',
                            'roughnessMap': VFS + 'cooler_r.data.png', 'ambientOcclusionMap': VFS + 'cooler_ao.data.png'}},
                  f, indent=1)
    print(f'cooler: {tris} triangles, {hi - lo} m -> {OUT}')


main()
