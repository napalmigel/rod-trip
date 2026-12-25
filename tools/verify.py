"""Is a downloaded zip what this source makes? Compares every file in it with the source, byte for byte, and names what differs,
what is missing and what is there too many. Works on both beamng_fishing.zip and RodTrip-server.zip (comparing the client zip
inside the server zip file by file too, so different zlib versions still match). Nothing in the zip is run or unpacked.
    git checkout v0.3.0                                  (the version the zip is of)
    python tools/verify.py path/to/beamng_fishing.zip
    python tools/verify.py path/to/RodTrip-server.zip"""
import io
import pathlib
import sys
import zipfile

try:
    from build import LICENCE, MOD, ROOT
except ImportError:
    from tools.build import LICENCE, MOD, ROOT

CLIENT_NAME = 'beamng_fishing.zip'
SERVER_CLIENT = 'Resources/Client/' + CLIENT_NAME
TEXT = {'.lua', '.json', '.js', '.vue', '.jbeam', '.pc', '.tsv', '.txt', '.dae', '.md'}


def same(name, a, b):
    """(Git may have written the source's text files with Windows' line ends.)"""
    return a == b or (pathlib.PurePosixPath(name).suffix in TEXT and a.replace(b'\r\n', b'\n') == b.replace(b'\r\n', b'\n'))


def _licence(root):
    return '\n\n'.join((root / n).read_text(encoding='utf-8') for n in ('NOTICE', 'LICENSE')).encode('utf-8')


def verify_client_zip(z, root=ROOT):
    """Compare a client mod ZipFile against root/mod/beamng_fishing. Returns (file_count, errors)."""
    mod = root / 'mod' / 'beamng_fishing'
    want = {p.relative_to(mod).as_posix(): p for p in mod.rglob('*') if p.is_file()}
    lic = _licence(root)
    wrong, seen = [], set()
    for i in z.infolist():
        if i.is_dir():
            continue
        if i.filename in seen:
            wrong.append(f'twice in the zip: {i.filename}')
        seen.add(i.filename)
        if i.compress_type == zipfile.ZIP_DEFLATED and i.compress_size == i.file_size:
            wrong.append(f'deflated to same size (game cannot read): {i.filename}')
        if i.filename == LICENCE:
            if not same(i.filename, z.read(i), lic):
                wrong.append(f'differs: {i.filename}')
        elif i.filename not in want:
            wrong.append(f'not in the source: {i.filename}')
        elif not same(i.filename, z.read(i), want[i.filename].read_bytes()):
            wrong.append(f'differs: {i.filename}')
    wrong += [f'missing from the zip: {n}' for n in sorted({*want, LICENCE} - seen)]
    return len(seen), wrong


def verify_server_zip(z, root=ROOT):
    """Compare a BeamMP server ZipFile against root/server and root/mod. Returns (file_count, errors)."""
    srv = root / 'server'
    want = {'Resources/Server/' + p.relative_to(srv).as_posix(): p for p in (srv / 'RodTrip').rglob('*.lua')}
    want['RodTrip-README.md'] = srv / 'README.md'
    want['RodTrip-LICENSE.txt'] = root / 'LICENSE'
    wrong, seen = [], set()
    for i in z.infolist():
        if i.is_dir():
            continue
        if i.filename in seen:
            wrong.append(f'twice in the zip: {i.filename}')
        seen.add(i.filename)
        if i.filename == SERVER_CLIENT:
            try:
                with zipfile.ZipFile(io.BytesIO(z.read(i))) as inner:
                    _, inner_wrong = verify_client_zip(inner, root=root)
                wrong += [f'{SERVER_CLIENT}: {w}' for w in inner_wrong]
            except zipfile.BadZipFile as e:
                wrong.append(f'{SERVER_CLIENT}: bad zip ({e})')
        elif i.filename not in want:
            wrong.append(f'not in the source: {i.filename}')
        elif not same(i.filename, z.read(i), want[i.filename].read_bytes()):
            wrong.append(f'differs: {i.filename}')
    wrong += [f'missing from the zip: {n}' for n in sorted({*want, SERVER_CLIENT} - seen)]
    return len(seen), wrong


def is_server_zip(z, path=None):
    names = {i.filename for i in z.infolist() if not i.is_dir()}
    if SERVER_CLIENT in names or any(n.startswith('Resources/Server/') for n in names):
        return True
    return path is not None and pathlib.Path(path).name == 'RodTrip-server.zip'


def verify_zip(path, root=ROOT):
    """Verify a client or server zip file against root. Returns (kind, file_count, errors)."""
    with zipfile.ZipFile(path) as z:
        if is_server_zip(z, path):
            count, wrong = verify_server_zip(z, root=root)
            return 'server', count, wrong
        count, wrong = verify_client_zip(z, root=root)
        return 'client', count, wrong


def main(argv=None):
    args = sys.argv[1:] if argv is None else argv
    if not args:
        sys.exit(__doc__)
    for path in args:
        kind, count, wrong = verify_zip(path, root=ROOT)
        if wrong:
            sys.exit(f'{path}: NOT what this source makes:\n  ' + '\n  '.join(wrong))
        print(f'{path}: The same ({kind}): all {count} files in it are this source\'s, byte for byte.')


if __name__ == '__main__':
    main()
