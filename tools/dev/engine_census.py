"""Every engine of every stock car, as the workshop takes it out (trip/units.lua, parts.lua): what comes off with it, what is still on it that shouldn't
be, how long its box is. Runs in a test window: python tools/dev/slot.py take NAME; python tools/dev/engine_census.py NAME [out.json]
Reads each version's parts from the game's files, no car is spawned; about four minutes."""
import collections
import json
import pathlib
import re
import sys

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import slot as S  # noqa: E402
import two_games as tg  # noqa: E402

NAME = sys.argv[1] if len(sys.argv) > 1 else 'Workshop'
sl = S.mine(NAME)


def lua(code):
    S.hands_off(sl)
    r = tg.lua(sl, code)
    for _ in range(2):
        try:
            r = json.loads(r)
        except Exception:
            break
        if not isinstance(r, str):
            break
    return r


MODELS = '''local o = {} for _, x in pairs(core_vehicles.getModelList(true).models) do
  if x.Type == 'Car' or x.Type == 'Truck' then o[#o + 1] = x.key end end table.sort(o) return jsonEncode(o)'''
CONFIGS = '''local o = {} for k in pairs(core_vehicles.getModel(%s).configs) do o[#o + 1] = k end table.sort(o) return jsonEncode(o)'''
# an engine is looked at once for each different set of parts in it
ONE = '''
local U, P = require('beamngFishing/trip/units'), require('beamngFishing/trip/parts')
census = census or { seen = {} }
local m, k = %s, %s
local dir = '/vehicles/' .. m .. '/'
local L = require('jbeam/loader')
local b = core_vehicle_partmgmt.buildConfigFromString(dir, dir .. k .. '.pc')
local c = L.loadJbeamOnlyConfig({ dir, '/vehicles/common/' }, b)
local l = U.list(c.partsTree, m)
local e = l.engine
if not e or e.part == '' then return jsonEncode({ none = true }) end
local sig = {}
local function walk(n) for id, ch in pairs(n.children or {}) do sig[#sig + 1] = id .. '=' .. (ch.chosenPartName or '') walk(ch) end end
walk(e.slot) table.sort(sig)
local key = m .. e.part .. table.concat(sig, ';')
if census.seen[key] then return jsonEncode({ same = true }) end
census.seen[key] = true
local v = L.loadJbeam(0, nil, { dir, '/vehicles/common/' }, core_vehicle_partmgmt.buildConfigFromString(dir, dir .. k .. '.pc'))
l = U.list(v.config.partsTree, m) e = l.engine
local d, without, off = v.vdata, {}, {}
for _, o in ipairs(U.drops(l, 'engine')) do
  local x = P.measure(d, o)
  if x then without[o.path] = true off[#off + 1] = { o.id, x.kg, x.half[1] * 2, x.half[2] * 2, x.half[3] * 2 } else off[#off + 1] = { o.id .. ' (nothing to hold)' } end
end
local ex = {}                                              -- (before 24 December only the exhaust came off by itself, and not on every car)
for _, o in ipairs(U.drops(l, 'engine')) do if o.id == 'exhaust' and m ~= 'utv' and m ~= 'nine' and m ~= 'racetruck' then ex[o.path] = true end end
local whole, now = P.measure(d, e, ex), P.measure(d, e, without)
if not now then return jsonEncode({ bad = 'no nodes of its own' }) end
return jsonEncode({ part = e.part, kg = now.kg, box = { now.half[1] * 2, now.half[2] * 2, now.half[3] * 2 }, was = { whole.half[1] * 2, whole.half[2] * 2, whole.half[3] * 2 },
  waskg = whole.kg, meshes = now.meshes, off = off })'''


def main():
    out, rows = {}, []
    for m in lua(MODELS):
        for k in lua(CONFIGS % json.dumps(m)):
            r = lua(ONE % (json.dumps(m), json.dumps(k)))
            if not isinstance(r, dict):
                r = {'bad': str(r)[:300]}
            out[m + '/' + k] = r
            if 'box' in r:
                rows.append((m + '/' + k, r))
    if len(sys.argv) > 2:
        json.dump(out, open(sys.argv[2], 'w'))
    kinds = collections.Counter(k for r in out.values() for k in ('none', 'same', 'bad', 'box') if k in r)
    print(len(out), 'versions:', dict(kinds))
    odd = re.compile('exhaust|muffler|transmission|gearbox|transaxle|driveshaft|radiator', re.I)
    keep = re.compile('manifold|header|exhaust_(l|r)$', re.I)
    print('longer than 1.4 m: before', sum(max(r['was']) > 1.4 for _, r in rows), ', now', sum(max(r['box']) > 1.4 for _, r in rows), 'of', len(rows), 'engines')
    for n, r in rows:
        left = [x for x in r['meshes'] if odd.search(x) and not keep.search(x)]
        if max(r['box']) > 1.4 or left:
            print(' ', n, r['part'], 'box %.2f x %.2f x %.2f' % tuple(r['box']), 'still on it:', ' '.join(left)[:160])
    for n, r in out.items():
        if 'bad' in r:
            print('  bad', n, r['bad'][:200])


if __name__ == '__main__':
    main()
