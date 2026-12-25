"""python vlua.py FILE.lua [vehid]  : run Lua text in a vehicle's VM of my slot, and print what it returns (via GE global)."""
import os, sys, time, json, pathlib
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parents[1]))
import slot as S, two_games as tg
sl = S.mine(os.environ.get('RT_NAME', 'Workshop'))
S.hands_off(sl)
code = pathlib.Path(sys.argv[1]).read_text(encoding='utf-8')
vid = sys.argv[2] if len(sys.argv) > 2 else '(getPlayerVehicle(0):getId())'
if vid == 'car': vid = '(wsCar)'
q = json.dumps(code)
def lua(s): return tg.lua(sl, s)
key = str(time.time())
wrapped = 'local function f() ' + code + '\nend local ok, r = pcall(f) obj:queueGameEngineLua("wsOut = wsOut or {} wsOut[%s] = " .. string.format("%%q", (ok and "" or "ERR ") .. tostring(type(r) == "table" and serialize(r) or r)))' % ('\\"' + key + '\\"')
eq = '=' * 6
r = lua('local o = be:getObjectByID(%s) if not o then return "no car" end o:queueLuaCommand([%s[%s]%s]) return "ok"' % (vid, eq, wrapped, eq))
if 'ok' not in r: print(r); sys.exit(1)
for _ in range(60):
    time.sleep(0.1)
    r = lua('return wsOut and wsOut[%s] or "..."' % json.dumps(key))
    if r.strip('"') != '...':
        try: r = json.loads(r)
        except Exception: pass
        print(r); break
else: print('no answer')
