"""Packs the mod into dist/beamng_fishing.zip, the game's folders (lua/, scripts/, settings/, ui/) at the zip's top,
paths with forward slashes (PowerShell 5's Compress-Archive writes backslashes, which the game can't read). The licence goes
in too (NOTICE and LICENSE in one file, in the mod's own folder): the GPL asks for a copy with every copy.
    python tools/build.py"""
import pathlib
import zipfile

ROOT = pathlib.Path(__file__).resolve().parent.parent
MOD = ROOT / 'mod' / 'beamng_fishing'
OUT = ROOT / 'dist' / 'beamng_fishing.zip'
LICENCE = 'lua/ge/extensions/beamngFishing/LICENSE.txt'


def main():
    OUT.parent.mkdir(exist_ok=True)
    files = sorted(p for p in MOD.rglob('*') if p.is_file())
    with zipfile.ZipFile(OUT, 'w', zipfile.ZIP_DEFLATED) as z:
        for p in files:
            z.write(p, p.relative_to(MOD).as_posix())
        z.writestr(LICENCE, '\n\n'.join((ROOT / n).read_text(encoding='utf-8') for n in ('NOTICE', 'LICENSE')),
                   zipfile.ZIP_DEFLATED)
    print(f'{OUT} ({len(files) + 1} files, {OUT.stat().st_size // 1024} KB)')


if __name__ == '__main__':
    main()
