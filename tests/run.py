"""Runs the Lua tests (tests/test_*.lua) in LuaJIT, the game's Lua, through the lupa package:
    pip install lupa
    python tests/run.py
Each test file returns a table of name -> function; a function that raises fails."""
import pathlib
import sys

from lupa import luajit21

ROOT = pathlib.Path(__file__).resolve().parent.parent
EXT = ROOT / 'mod/beamng_fishing/lua/ge/extensions'


def main():
    failed = total = 0
    files = '\n'.join(p.as_posix() for p in sorted((ROOT / 'mod/beamng_fishing/lua').rglob('*.lua')))
    for path in sorted((ROOT / 'tests').glob('test_*.lua')):
        lua = luajit21.LuaRuntime(unpack_returned_tuples=True)
        lua.execute(f"package.path = [[{EXT.as_posix()}/?.lua;{(ROOT / 'tests').as_posix()}/?.lua;]] .. package.path")
        lua.globals().ROOT, lua.globals().FILES = ROOT.as_posix(), files
        tests = lua.execute(path.read_text(encoding='utf-8'))
        for name in sorted(tests.keys()):
            total += 1
            res = lua.globals().pcall(tests[name])
            ok, err = (res, None) if isinstance(res, bool) else (res[0], res[1])
            if ok:
                print(f'  ok    {path.stem}.{name}')
            else:
                failed += 1
                print(f'  FAIL  {path.stem}.{name}: {err}')
    print(f'{total - failed} / {total} passed')
    return 1 if failed else 0


if __name__ == '__main__':
    sys.exit(main())
