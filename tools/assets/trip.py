"""Trip mode's models, gathered: every trip_<area>.py beside this file has
    ITEMS = {'jerrycan': {'mesh': jerrycan, 'mass': 1.6, 'title': 'Jerry can'}, ...}     things that lie about (part bfish_<id>, stow_<id>.dae, its icon
                                                          camp_<id>.png); also 'cage': 'box' (or 'open': light, see-through ones), 'cage_args'
    EXTRA = {'jack_arm': jack_arm, ...}                    models the game draws itself (visuals.place(key, 'jack_arm', ...))
The meshes are built as workshop_shapes.py's are; their materials' names begin with bfish_. The gear's own line is in
mod/.../beamngFishing/trip/gear_<area>.lua."""
import importlib
import pathlib


def _all():
    for f in sorted(pathlib.Path(__file__).resolve().parent.glob('trip_*.py')):
        if f.stem.endswith('_textures'):                 # (painters: they need pillow, which Blender's Python hasn't got)
            continue
        yield importlib.import_module(f.stem)


def items():
    return {k: v for m in _all() for k, v in getattr(m, 'ITEMS', {}).items()}


def extra():
    return {k: v for m in _all() for k, v in getattr(m, 'EXTRA', {}).items()}


def icons():
    """Pictures of what is no item by itself: { icon's name: its mesh's function }."""
    return {k: v for m in _all() for k, v in getattr(m, 'ICONS', {}).items()}
