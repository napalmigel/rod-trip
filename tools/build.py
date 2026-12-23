"""Packs the mod into dist/beamng_fishing.zip, the game's folders (lua/, scripts/, settings/, ui/) at the zip's top,
paths with forward slashes (PowerShell 5's Compress-Archive writes backslashes, which the game can't read). The licence goes
in too (NOTICE and LICENSE in one file, in the mod's own folder): the GPL asks for a copy with every copy.
Beside it dist/RodTrip-server.zip, for a BeamMP server: the plugin (server/RodTrip) and that same zip, in the server's folders.
    python tools/build.py"""
import pathlib
import time
import zipfile
import zlib

ROOT = pathlib.Path(__file__).resolve().parent.parent
MOD = ROOT / 'mod' / 'beamng_fishing'
OUT = ROOT / 'dist' / 'beamng_fishing.zip'
SERVER = ROOT / 'dist' / 'RodTrip-server.zip'
LICENCE = 'lua/ge/extensions/beamngFishing/LICENSE.txt'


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
    files = sorted(p for p in MOD.rglob('*') if p.is_file())
    with zipfile.ZipFile(OUT, 'w', zipfile.ZIP_DEFLATED) as z:
        for p in files:
            add(z, p.relative_to(MOD).as_posix(), p.read_bytes(), time.localtime(p.stat().st_mtime)[:6])
        z.writestr(LICENCE, '\n\n'.join((ROOT / n).read_text(encoding='utf-8') for n in ('NOTICE', 'LICENSE')),
                   zipfile.ZIP_DEFLATED)
    print(f'{OUT} ({len(files) + 1} files, {OUT.stat().st_size // 1024} KB)')
    with zipfile.ZipFile(SERVER, 'w', zipfile.ZIP_DEFLATED) as z:
        for p in sorted((ROOT / 'server' / 'RodTrip').rglob('*.lua')):
            z.write(p, 'Resources/Server/' + p.relative_to(ROOT / 'server').as_posix())
        z.write(OUT, 'Resources/Client/' + OUT.name, zipfile.ZIP_STORED)
        z.write(ROOT / 'server' / 'README.md', 'RodTrip-README.md')
        z.write(ROOT / 'LICENSE', 'RodTrip-LICENSE.txt')
    print(f'{SERVER} ({SERVER.stat().st_size // 1024} KB)')


if __name__ == '__main__':
    main()
