"""A few of the UI's icons, instead of all of them (build.py takes minutes for the lot):
    blender -b --factory-startup --python tools/assets/icons_only.py -- camp_reactor camp_oiler ...
The names are build.py's (icon_meshes): 'camp_' + the thing's id for what lies about."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy  # noqa: E402
import build  # noqa: E402

want = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
meshes = {k: v for k, v in build.icon_meshes().items() if k in want}
missing = [w for w in want if w not in meshes]
for ob in list(bpy.data.objects):                      # (the factory scene's cube)
    bpy.data.objects.remove(ob)
build.render_icons(bpy, meshes)
print(f'icons: {len(meshes)}' + (f'; no such: {missing}' if missing else ''))
