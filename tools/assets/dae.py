"""A small Collada 1.4.1 writer for BeamNG shapes (Z up, metres), after BeamNG.Earth's server/dae.py: per mesh one
node and one geometry, a <triangles> list per material, the mesh's UVs (shapes.Mesh.uvs) and normals: flat (one a
face: the low-poly look) or, for the mesh's smooth faces, each vertex's (the faces round it averaged). The material
names are those of main.materials.json."""
import shapes


def _f(vals):
    return ' '.join(f'{v:.5f}' for v in vals)


def _geometry(gid, mesh):
    """A mesh's <geometry> (id gid) and the materials it uses (in their <triangles>' order)."""
    verts = mesh.verts
    uvs = mesh.uvs if len(mesh.uvs) == len(verts) else [(0.5, 0.5)] * len(verts)
    smooth = mesh.smooth
    alias = getattr(mesh, 'alias', {})              # (a seam's copy shades as its original)
    # the vertices' normals over their smooth faces (Newell normals: bigger faces count more)
    vn = [[0.0, 0.0, 0.0] for _ in verts]
    for fi in smooth:
        idx = mesh.faces[fi][0]
        n = shapes.normal([verts[i] for i in idx])
        for i in idx:
            i = alias.get(i, i)
            vn[i][0] += n[0]
            vn[i][1] += n[1]
            vn[i][2] += n[2]
    normals, vnorm = [], {}
    by_mat = {}
    for fi, (idx, material) in enumerate(mesh.faces):
        n = shapes.normal([verts[i] for i in idx])
        if n == (0.0, 0.0, 0.0):
            continue
        if fi in smooth:
            corner = []
            for i in idx:
                i = alias.get(i, i)
                if i not in vnorm:
                    a = vn[i]
                    ln = (a[0] ** 2 + a[1] ** 2 + a[2] ** 2) ** 0.5 or 1.0
                    vnorm[i] = len(normals)
                    normals.append((a[0] / ln, a[1] / ln, a[2] / ln))
                corner.append(vnorm[i])
        else:
            corner = [len(normals)] * len(idx)
            normals.append(n)
        for j in range(1, len(idx) - 1):                  # a fan: the faces are convex
            by_mat.setdefault(material, []).append(((idx[0], corner[0]), (idx[j], corner[j]),
                                                    (idx[j + 1], corner[j + 1])))
    mats = sorted(by_mat)
    tris = ''.join(
        f'<triangles material="m{k}" count="{len(by_mat[m])}">'
        f'<input semantic="VERTEX" source="#{gid}-vtx" offset="0"/>'
        f'<input semantic="NORMAL" source="#{gid}-nrm" offset="1"/>'
        f'<input semantic="TEXCOORD" source="#{gid}-uv" offset="2" set="0"/>'
        '<p>' + ' '.join(f'{v} {n} {v}' for tri in by_mat[m] for v, n in tri) + '</p></triangles>'
        for k, m in enumerate(mats))
    flat = [c for v in verts for c in v]
    nflat = [c for n in normals for c in n]
    uflat = [c for uv in uvs for c in uv]
    xml = (f'<geometry id="{gid}" name="{mesh.name}"><mesh>'
           f'<source id="{gid}-pos"><float_array id="{gid}-pos-a" count="{len(flat)}">{_f(flat)}</float_array>'
           f'<technique_common><accessor source="#{gid}-pos-a" count="{len(verts)}" stride="3"><param name="X" type="float"/><param name="Y" type="float"/><param name="Z" type="float"/></accessor></technique_common></source>'
           f'<source id="{gid}-nrm"><float_array id="{gid}-nrm-a" count="{len(nflat)}">{_f(nflat)}</float_array>'
           f'<technique_common><accessor source="#{gid}-nrm-a" count="{len(normals)}" stride="3"><param name="X" type="float"/><param name="Y" type="float"/><param name="Z" type="float"/></accessor></technique_common></source>'
           f'<source id="{gid}-uv"><float_array id="{gid}-uv-a" count="{len(uflat)}">{_f(uflat)}</float_array>'
           f'<technique_common><accessor source="#{gid}-uv-a" count="{len(uvs)}" stride="2"><param name="S" type="float"/><param name="T" type="float"/></accessor></technique_common></source>'
           f'<vertices id="{gid}-vtx"><input semantic="POSITION" source="#{gid}-pos"/></vertices>{tris}</mesh></geometry>')
    return xml, mats, sum(len(t) for t in by_mat.values())


def _document(geoms, nodes, used):
    effects = ''.join(
        f'<effect id="{m}-fx"><profile_COMMON><technique sid="common"><lambert><diffuse><color>'
        f'{_f(shapes.MATERIALS[m][:3])} 1</color></diffuse></lambert></technique></profile_COMMON></effect>'
        for m in used)
    materials = ''.join(f'<material id="{m}" name="{m}"><instance_effect url="#{m}-fx"/></material>' for m in used)
    nl = chr(10)
    return nl.join([
        '<?xml version="1.0" encoding="utf-8"?>',
        '<COLLADA xmlns="http://www.collada.org/2005/11/COLLADASchema" version="1.4.1">',
        '<asset><unit name="meter" meter="1"/><up_axis>Z_UP</up_axis></asset>',
        f'<library_effects>{effects}</library_effects>',
        f'<library_materials>{materials}</library_materials>',
        f'<library_geometries>{"".join(geoms)}</library_geometries>',
        f'<library_visual_scenes><visual_scene id="scene">{"".join(nodes)}</visual_scene></library_visual_scenes>',
        '<scene><instance_visual_scene url="#scene"/></scene>',
        '</COLLADA>', ''])


def _node(name, gid, mats):
    binds = ''.join(f'<instance_material symbol="m{k}" target="#{m}"/>' for k, m in enumerate(mats))
    return (f'<node id="{name}" name="{name}"><instance_geometry url="#{gid}"><bind_material>'
            f'<technique_common>{binds}</technique_common></bind_material></instance_geometry></node>')


def write(path, mesh):
    """One mesh in a Collada file (a TSStatic's shape). Returns its triangle count."""
    geom, mats, count = _geometry('g', mesh)
    with open(path, 'w', newline=chr(10), encoding='utf-8') as f:
        f.write(_document([geom], [_node(mesh.name, 'g', mats)], mats))
    return count


def write_many(path, meshes):
    """Several meshes in one Collada file (a vehicle's flexbodies: one node and one geometry each). Returns the
    materials they use."""
    geoms, nodes, used = [], [], []
    for gi, mesh in enumerate(meshes):
        geom, mats, _ = _geometry(f'g{gi}', mesh)
        geoms.append(geom)
        nodes.append(_node(mesh.name, f'g{gi}', mats))
        for m in mats:
            if m not in used:
                used.append(m)
    with open(path, 'w', newline=chr(10), encoding='utf-8') as f:
        f.write(_document(geoms, nodes, used))
    return used
