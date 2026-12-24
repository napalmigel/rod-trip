"""Is a downloaded zip what this source makes? Compares every file in it with the source, byte for byte, and names what differs,
what is missing and what is there too many. It only reads the zip: nothing in it is run or unpacked.
    git checkout v0.3.0                                  (the version the zip is of)
    python tools/verify.py path/to/beamng_fishing.zip"""
import pathlib
import sys
import zipfile

from build import LICENCE, MOD, licence

TEXT = {'.lua', '.json', '.js', '.vue', '.jbeam', '.pc', '.tsv', '.txt', '.dae', '.md'}


def same(name, a, b):
    """(Git may have written the source's text files with Windows' line ends.)"""
    return a == b or (pathlib.PurePosixPath(name).suffix in TEXT and a.replace(b'\r\n', b'\n') == b.replace(b'\r\n', b'\n'))


def main():
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    want = {p.relative_to(MOD).as_posix(): p for p in MOD.rglob('*') if p.is_file()}
    wrong, seen = [], set()
    with zipfile.ZipFile(sys.argv[1]) as z:
        for i in z.infolist():
            if i.is_dir():
                continue
            if i.filename in seen:
                wrong.append(f'twice in the zip: {i.filename}')
            seen.add(i.filename)
            if i.filename == LICENCE:
                if not same(i.filename, z.read(i), licence().encode('utf-8')):
                    wrong.append(f'differs: {i.filename}')
            elif i.filename not in want:
                wrong.append(f'not in the source: {i.filename}')
            elif not same(i.filename, z.read(i), want[i.filename].read_bytes()):
                wrong.append(f'differs: {i.filename}')
    wrong += [f'missing from the zip: {n}' for n in sorted({*want, LICENCE} - seen)]
    if wrong:
        sys.exit('NOT what this source makes:\n  ' + '\n  '.join(wrong))
    print(f'The same: all {len(seen)} files in it are this source\'s, byte for byte.')


if __name__ == '__main__':
    main()
