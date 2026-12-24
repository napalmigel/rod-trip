"""Packs the mod into dist/beamng_fishing.zip, the game's folders (lua/, scripts/, settings/, ui/) at the zip's top,
paths with forward slashes (PowerShell 5's Compress-Archive writes backslashes, which the game can't read). The licence goes
in too (NOTICE and LICENSE in one file, in the mod's own folder): who has the zip has its terms.
Beside it dist/RodTrip-server.zip, for a BeamMP server: the plugin (server/RodTrip) and that same zip, in the server's folders.
    python tools/build.py"""
import os
import pathlib
import subprocess
import time
import zipfile
import zlib

ROOT = pathlib.Path(__file__).resolve().parent.parent
MOD = ROOT / 'mod' / 'beamng_fishing'
OUT = ROOT / 'dist' / 'beamng_fishing.zip'
SERVER = ROOT / 'dist' / 'RodTrip-server.zip'
LICENCE = 'lua/ge/extensions/beamngFishing/LICENSE.txt'


def licence():
    return '\n\n'.join((ROOT / n).read_text(encoding='utf-8') for n in ('NOTICE', 'LICENSE'))


def built():
    """The date every file in the zips bears: the commit's, so that the same commit makes the same zip anywhere (tools/verify.py
    compares the files themselves)."""
    at = os.environ.get('SOURCE_DATE_EPOCH')
    if not at:
        r = subprocess.run(['git', 'log', '-1', '--format=%ct'], cwd=ROOT, capture_output=True, text=True)
        at = r.stdout.strip() if r.returncode == 0 else ''
    return time.gmtime(int(at) if at.isdigit() else time.time())[:6]


def add(z, name, data, date):
    """A file into the zip, packed only if that makes it smaller. (The game takes one whose packed size equals its real size for an
    unpacked one and reads rubbish: the perch had IMPORT FAILED on its fins in 0.1.1.)"""
    i = zipfile.ZipInfo(name, date)
    pack = zlib.compressobj(6, zlib.DEFLATED, -15)
    smaller = len(pack.compress(data) + pack.flush()) < len(data)
    z.writestr(i, data, zipfile.ZIP_DEFLATED if smaller else zipfile.ZIP_STORED, 6)
    i = z.getinfo(name)
    assert i.compress_type == zipfile.ZIP_STORED or i.compress_size < i.file_size, name


def main():
    OUT.parent.mkdir(exist_ok=True)
    files, date = sorted((p for p in MOD.rglob('*') if p.is_file()), key=lambda p: p.relative_to(MOD).as_posix()), built()
    with zipfile.ZipFile(OUT, 'w', zipfile.ZIP_DEFLATED) as z:
        for p in files:
            add(z, p.relative_to(MOD).as_posix(), p.read_bytes(), date)
        add(z, LICENCE, licence().encode('utf-8'), date)
    print(f'{OUT} ({len(files) + 1} files, {OUT.stat().st_size // 1024} KB)')
    with zipfile.ZipFile(SERVER, 'w', zipfile.ZIP_DEFLATED) as z:
        for p in sorted((ROOT / 'server' / 'RodTrip').rglob('*.lua')):
            add(z, 'Resources/Server/' + p.relative_to(ROOT / 'server').as_posix(), p.read_bytes(), date)
        z.writestr(zipfile.ZipInfo('Resources/Client/' + OUT.name, date), OUT.read_bytes(), zipfile.ZIP_STORED)
        add(z, 'RodTrip-README.md', (ROOT / 'server' / 'README.md').read_bytes(), date)
        add(z, 'RodTrip-LICENSE.txt', (ROOT / 'LICENSE').read_bytes(), date)
    print(f'{SERVER} ({SERVER.stat().st_size // 1024} KB)')


if __name__ == '__main__':
    main()
