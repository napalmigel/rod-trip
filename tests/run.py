"""Runs the Lua tests (tests/test_*.lua) in LuaJIT, the game's Lua, through the lupa package:
    pip install lupa
    python tests/run.py                 all of them, several files at a time
    python tests/run.py shop lids       only the files with one of these words in their names
    python tests/run.py --slow          and which files took longest
Each test file returns a table of name -> function; a function that raises fails. A file has a Lua of its own, so none can disturb another. One that takes long and whose tests don't need
each other begins with the line APART: then each of its tests is a piece of work of its own."""
import multiprocessing
import os
import pathlib
import sys
import time

from lupa import luajit21

ROOT = pathlib.Path(__file__).resolve().parent.parent
EXT = ROOT / 'mod/beamng_fishing/lua/ge/extensions'
APART = '-- run.py: each test by itself'


def load(path):
    lua = luajit21.LuaRuntime(unpack_returned_tuples=True)
    lua.execute(f"package.path = [[{EXT.as_posix()}/?.lua;{(ROOT / 'tests').as_posix()}/?.lua;{(ROOT / 'mod/beamng_fishing/lua/vehicle').as_posix()}/?.lua;]] .. package.path")
    files = '\n'.join(p.as_posix() for p in sorted((ROOT / 'mod/beamng_fishing/lua').rglob('*.lua')))
    lua.globals().ROOT, lua.globals().FILES = ROOT.as_posix(), files
    return lua, lua.execute(path.read_text(encoding='utf-8'))


def run(job):
    """One file, or one test of it: its name, how long it took, its lines, how many failed."""
    path, only = job
    began, said, failed = time.time(), [], 0
    try:
        lua, tests = load(path)
        for name in [only] if only else sorted(tests.keys()):
            res = lua.globals().pcall(tests[name])
            ok, err = (res, None) if isinstance(res, bool) else (res[0], res[1])
            said.append(f'  ok    {path.stem}.{name}' if ok else f'  FAIL  {path.stem}.{name}: {err}')
            failed += not ok
    except Exception as e:                               # (a file that doesn't even load: a failure of its own, the others go on)
        said.append(f'  FAIL  {path.stem}: {e}')
        failed += 1
    return path.stem + ('.' + only if only else ''), time.time() - began, said, failed


def spoken():
    """The one test that isn't Lua: no text a player reads has another word for a thing than BeamNG (tools/dev/words.py)."""
    sys.path.insert(0, str(ROOT / 'tools/dev'))
    import words as own
    left = own.left()
    said = ['  ok    words.beamngs_own'] if not left else ['  FAIL  words.beamngs_own (python tools/dev/words.py changes them):\n' + '\n'.join('        ' + t for t in left)]
    return 'words', 0.0, said, int(bool(left))


def main():
    words = [a for a in sys.argv[1:] if not a.startswith('-')]
    paths = [p for p in (ROOT / 'tests').glob('test_*.lua') if not words or any(w in p.stem for w in words)]
    if not paths:
        sys.exit(f'no test file with {" or ".join(words)} in its name')
    paths.sort(key=lambda p: -p.stat().st_size)          # (the long ones first, so that none is left over at the end)
    apart = [p for p in paths if p.read_text(encoding='utf-8').startswith(APART)]
    jobs = [(p, n) for p in apart for n in sorted(load(p)[1].keys())] + [(p, None) for p in paths if p not in apart]
    with multiprocessing.Pool(min(len(jobs), max(1, (os.cpu_count() or 2) - 2))) as pool:
        done = sorted(pool.imap_unordered(run, jobs))
    if not words and (ROOT / 'tools/dev/words.py').exists():
        done.append(spoken())
    for _, _, said, _ in done:
        print('\n'.join(said))
    if '--slow' in sys.argv:
        print('\n'.join(f'{took:6.1f} s  {name}' for name, took, _, _ in sorted(done, key=lambda d: -d[1])[:12]))
    total, failed = sum(len(d[2]) for d in done), sum(d[3] for d in done)
    print(f'{total - failed} / {total} passed')
    return 1 if failed else 0


if __name__ == '__main__':
    sys.exit(main())
