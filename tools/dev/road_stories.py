"""The road's notebook, broken in every way at once, many times over: three players take things off a road and hand them on while games die, lines are cut, files can't be written and the server
falls over; then each thing must be there once (tests/test_server_road.lua's story). The test does 40 of them:
    .venv/Scripts/python.exe tools/dev/road_stories.py [2000]"""
import pathlib
import sys
import time

from lupa import luajit21

R = pathlib.Path(__file__).resolve().parents[2]
n = int(sys.argv[1]) if len(sys.argv) > 1 else 2000
lua = luajit21.LuaRuntime(unpack_returned_tuples=True)
lua.execute(f"package.path = [[{(R / 'mod/beamng_fishing/lua/ge/extensions').as_posix()}/?.lua;{(R / 'tests').as_posix()}/?.lua;]] .. package.path")
g = lua.globals()
g.ROOT, g.SEEDS = R.as_posix(), n
t = time.time()
lua.execute((R / 'tests/test_server_road.lua').read_text(encoding='utf-8')).nothingIsLostAndNothingIsThereTwice()
print(f'{n} stories, 24 things each: none lost, none twice ({time.time() - t:.0f} s)')
