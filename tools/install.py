"""Puts the mod in the game's mods folder.
    python tools/install.py          copies dist/beamng_fishing.zip there (run tools/build.py first)
    python tools/install.py --link   links mods/unpacked/beamng_fishing to this repo's mod folder: edits show up
                                     after a Lua reload (Ctrl+L) in the game, no packing
    python tools/install.py --remove takes both out again
The user folder is the one in %LOCALAPPDATA%/BeamNG/BeamNG.drive.ini (userFolder = ...), else the default
%LOCALAPPDATA%/BeamNG/BeamNG.drive; the mods are in its 'current' folder. --user-folder overrides it."""
import argparse
import os
import pathlib
import shutil
import subprocess
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
MOD = ROOT / 'mod' / 'beamng_fishing'
ZIP = ROOT / 'dist' / 'beamng_fishing.zip'
NAME = 'beamng_fishing'


def user_folder(override):
    if override:
        return pathlib.Path(override)
    local = pathlib.Path(os.environ.get('LOCALAPPDATA', pathlib.Path.home() / 'AppData/Local'))
    ini = local / 'BeamNG' / 'BeamNG.drive.ini'
    if ini.is_file():
        for line in ini.read_text(encoding='utf-8-sig', errors='replace').splitlines():
            key, _, value = line.partition('=')
            if key.strip() == 'userFolder' and value.strip():
                return pathlib.Path(value.strip())
    return local / 'BeamNG' / 'BeamNG.drive'


def is_link(p):
    if p.is_symlink():
        return True
    is_junction = getattr(p, 'is_junction', None)       # (Python 3.12+)
    return bool(is_junction and is_junction())


def remove(mods):
    link = mods / 'unpacked' / NAME
    if is_link(link):
        if os.name == 'nt':
            os.rmdir(link)                              # removes the junction, not what it points at
        else:
            link.unlink()
    elif link.exists():
        print(f'{link} is a real folder, not a link: left alone')
    if (mods / ZIP.name).exists():
        (mods / ZIP.name).unlink()


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--link', action='store_true')
    ap.add_argument('--remove', action='store_true')
    ap.add_argument('--user-folder')
    a = ap.parse_args()
    mods = user_folder(a.user_folder) / 'current' / 'mods'
    if not mods.is_dir():
        sys.exit(f'No mods folder at {mods}: start the game once, or pass --user-folder')
    remove(mods)
    if a.remove:
        print('removed')
        return
    if a.link:
        target = mods / 'unpacked' / NAME
        target.parent.mkdir(exist_ok=True)
        if os.name == 'nt':
            subprocess.run(['cmd', '/c', 'mklink', '/J', str(target), str(MOD)], check=True)
        else:
            target.symlink_to(MOD, target_is_directory=True)
        print(f'linked {target} -> {MOD}')
    else:
        if not ZIP.is_file():
            sys.exit('No dist/beamng_fishing.zip: run python tools/build.py first')
        shutil.copy2(ZIP, mods / ZIP.name)
        print(f'copied to {mods / ZIP.name}')


if __name__ == '__main__':
    main()
