"""A road gone on with is the road that was left: everything of yours is listed before and after, and the two lists are compared, in your slot's game (slot.py), a road going on in it.
    python tools/dev/goes_on.py NAME [--how pause|level|kill] [--rounds 1] [--cm 1.5]
pause: the switch off and on; level: the map loaded anew; kill: saved, then the game's process ended as in a crash, and started again.
The list: money, everything in the backpack, the boots, the cool box, what lies about and what's in your hands; each car: where it stands, what it's made of, its joints torn, every point of its metal
(its wheels left out: they turn), its liquids; where you are, the hour, the road and how far on it you are. A car that sleeps far off is compared by its record.
Prints what's not the same, and ends with the number of those: 0 is right. Run it with something in your hands, a part set in loose, a car on its side: that's where it was wrong before."""
import argparse
import json
import pathlib
import subprocess
import sys
import time

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import slot as sl  # noqa: E402
import two_games as tg  # noqa: E402

ASK = r"""
local C = beamngFishing_core
rawset(_G, 'bfTorn', {})
for id, r in pairs(C.trip.dev.career.state().mine) do
  local o = r.vid and be:getObjectByID(r.vid)
  if o then o:queueLuaCommand(string.format([[local n = 0 for _, b in pairs(v.data.beams) do if obj:beamIsBroken(b.cid) then n = n + 1 end end obj:queueGameEngineLua("bfTorn[%d]=" .. n)]], r.vid)) end
end
return 1
"""
LIST = r"""
local C, I = beamngFishing_core, beamngFishing_core._items
local cs, trip, P = C.trip.dev.career.state(), C.trip.current(), C._profile()
local api = rawget(_G, 'beamngEarth_api')
local earth = api and getCurrentLevelIdentifier() == 'beamng_earth' and api
-- (on BeamNG.Earth the origin moves: latitude and longitude, in m)
local function at(p)
  if earth then local la, lo, z = earth.toGeo(p.x, p.y, p.z) return { la * 111320, lo * 111320 * math.cos(math.rad(la)), z } end
  return { p.x, p.y, p.z }
end
local out = { cars = {}, goods = {}, lying = {} }
local g = out.goods
local function add(k, n) g[k] = (g[k] or 0) + (tonumber(n) or 1) end
local function thing(t, where)
  if t.kind == 'fish' then add(string.format('%s: fish %s %.3f kg', where, t.c.id, t.c.kg or 0))
  elseif t.rec then add(string.format('%s: %s %s %s', where, t.rec.kind, t.rec.id, t.rec.kg and string.format('%.1f kg', t.rec.kg) or ''), t.rec.count)
  else add(where .. ': ' .. tostring(t.kind)) end
end
for id, v in pairs(P.rods or {}) do if v then add('bag: rod ' .. id) end end
for _, what in ipairs({ 'reels', 'baits', 'camp' }) do for id, n in pairs(P[what] or {}) do if tonumber(n) and tonumber(n) ~= 0 then add('bag: ' .. what .. ' ' .. id, n) end end end
for _, e in ipairs(P.pack or {}) do thing(e.t, 'backpack') end
for _, box in ipairs({ 'cooler', 'keepnet', 'livewell', 'freezer' }) do for _, c in ipairs(P[box] or {}) do add(string.format('%s: fish %s %.3f kg', box, c.id, c.kg or 0)) end end
for key, car in pairs(P.cars or {}) do for _, t in ipairs(car.things or {}) do thing(t, 'boot of ' .. key) end end
local held = I.carried()
for id, it in pairs(I.all()) do
  local f = I.frame(id)
  if f and not (type(it.data) == 'table' and it.data.find) then
    out.lying[#out.lying + 1] = { what = it.kind .. ' ' .. tostring(it.data.id or it.data.name), at = id ~= held and at(f.centre) or nil, held = id == held }
  end
end
local fl = C.trip.area('fluids')
for id, r in pairs(cs.mine) do
  local o = r.vid and be:getObjectByID(r.vid)
  local c = { name = r.name, model = r.model, awake = o ~= nil, gone = {}, parts = {} }
  for k in pairs(r.gone or {}) do c.gone[#c.gone + 1] = tostring(k) end
  table.sort(c.gone)
  if o then
    c.at, c.torn = at(o:getPosition()), bfTorn[r.vid]
    local u, d = o:getDirectionVectorUp(), o:getDirectionVector()
    c.stands = { u.x, u.y, u.z, d.x, d.y, d.z }
    local data = core_vehicle_manager.getVehicleData(r.vid)
    local names = {}
    -- (what's truly on it: a part taken off a moment ago is only out of sight, and the car was built with it)
    local cars = require('beamngFishing/trip/cars')
    for path, part in pairs(data and data.config and data.config.partsTree and cars.flat((cars.truly(r.vid, data.config))) or {}) do if part ~= '' then names[#names + 1] = path .. part end end
    table.sort(names)
    c.parts = names
    -- (every point of it: how far from two others, so that it doesn't matter how the car stands)
    local nodes, a, b = {}, nil, nil
    for _, n in pairs(data and data.vdata and data.vdata.nodes or {}) do if n.cid and not n.wheelID then nodes[#nodes + 1] = n.cid end end
    table.sort(nodes)
    a, b = nodes[1], nodes[math.floor(#nodes / 2)]
    c.shape = {}
    if a and b then
      local pa, pb = vec3(o:getNodePosition(a)), vec3(o:getNodePosition(b))
      for _, n in ipairs(nodes) do
        local p = vec3(o:getNodePosition(n))
        c.shape[#c.shape + 1] = math.floor((p - pa):length() * 10000 + 0.5) / 10
        c.shape[#c.shape + 1] = math.floor((p - pb):length() * 10000 + 0.5) / 10
      end
    end
    local ok, lv = pcall(function() return fl.read(r.vid) end)
    c.levels = ok and type(lv) == 'table' and { fuel = tonumber(lv.fuel), oil = tonumber(lv.oil), coolant = tonumber(lv.coolant), battery = tonumber(lv.battery) } or nil
  elseif r.at then
    c.at = r.at.lat and { r.at.lat * 111320, r.at.lon * 111320 * math.cos(math.rad(r.at.lat)), r.at.z } or { r.at.x, r.at.y, r.at.z }
  end
  out.cars[tostring(id)] = c
end
local v = getPlayerVehicle(0)
out.me, out.walking = at(v:getPosition()), gameplay_walk.isWalking()
out.money, out.km, out.leg, out.played = P.money, cs.log and cs.log.km, cs.leg, trip.played
out.stops = {}
for i, s in ipairs(cs.road and cs.road.stops or {}) do out.stops[i] = tostring(s.name) end
local ws, n, m = C.trip.dev.world.state(), 0, 0
for _ in pairs(ws and ws.wrecks or {}) do n = n + 1 end
for _ in pairs(ws and ws.finds or {}) do m = m + 1 end
out.wrecks, out.finds = n, m
return jsonEncode(out)
"""


def lua(slot, code):
    return tg.lua(slot, code)


def listing(slot):
    lua(slot, ASK)
    time.sleep(0.8)
    text = lua(slot, LIST)
    try:
        return json.loads(text[text.index('{'):text.rindex('}') + 1])
    except ValueError:
        sys.exit('no list: ' + text[:400])


def on(slot):
    try:
        return 'true' in lua(slot, 'return tostring(beamngFishing_core.trip.active() and not beamngFishing_core.trip.blind())')
    except OSError:
        return False


def wait(slot, want, s):
    end = time.time() + s
    while time.time() < end:
        if on(slot) == want:
            return True
        time.sleep(1)
    return False


def again(slot, how):
    if how == 'pause':
        lua(slot, "beamngFishing_core.setOption('road', false) return 1")
        if not wait(slot, False, 40):
            sys.exit('it did not end')
        time.sleep(3)
        lua(slot, "beamngFishing_core.setOption('road', true) return 1")
    elif how == 'level':
        level = lua(slot, 'return getCurrentLevelIdentifier()').strip('"')
        lua(slot, f"beamngFishing_core.setOption('road', true) freeroam_freeroam.startFreeroamByName('{level}') return 1")
        time.sleep(10)
    else:
        level = lua(slot, 'return getCurrentLevelIdentifier()').strip('"')
        lua(slot, "beamngFishing_core.setOption('road', true) beamngFishing_core.trip.save() return 1")
        time.sleep(1)
        subprocess.run(['taskkill', '/F', '/PID', str(sl.pid(slot))], capture_output=True)
        time.sleep(4)
        sl.start(slot, level)
    if not wait(slot, True, 240):
        sys.exit('the road did not go on')
    time.sleep(8)                                       # (what has just come settles)


def far(a, b):
    return sum((x - y) ** 2 for x, y in zip(a, b)) ** .5


def compare(a, b, cm):
    bad = []

    def differ(what, x, y):
        bad.append(f'{what}: {x} before, {y} after')
    for k in ('money', 'leg', 'stops', 'walking', 'wrecks', 'finds'):
        if a.get(k) != b.get(k):
            differ(k, a.get(k), b.get(k))
    if abs((a['km'] or 0) - (b['km'] or 0)) > 0.02:
        differ('km driven', a['km'], b['km'])
    if far(a['me'], b['me']) > 1.5:
        differ('you, m apart', 0, round(far(a['me'], b['me']), 2))
    for k in sorted({*a['goods'], *b['goods']}):
        if a['goods'].get(k, 0) != b['goods'].get(k, 0):
            differ(k, a['goods'].get(k, 0), b['goods'].get(k, 0))
    left = list(b['lying'])
    for t in a['lying']:
        same = [u for u in left if u['what'] == t['what']]
        if not same:
            differ('lying about', t['what'] + (' in your hands' if t.get('held') else ''), 'nothing')
            continue
        u = min(same, key=lambda u: far(t['at'], u['at']) if t.get('at') and u.get('at') else 0)
        left.remove(u)
        if t.get('at') and u.get('at') and far(t['at'], u['at']) > 0.5:
            differ(t['what'] + ' lies elsewhere, m', 0, round(far(t['at'], u['at']), 2))
        if bool(t.get('held')) != bool(u.get('held')):
            differ(t['what'], 'in your hands' if t.get('held') else 'on the ground', 'in your hands' if u.get('held') else 'on the ground')
    for u in left:
        differ('lying about', 'nothing', u['what'])
    for i in sorted({*a['cars'], *b['cars']}):
        x, y = a['cars'].get(i), b['cars'].get(i)
        if not (x and y):
            differ('car ' + i, x and x['name'], y and y['name'])
            continue
        n = x['name']
        if x.get('at') and y.get('at') and far(x['at'], y['at']) * 100 > max(cm, 3):
            differ(f'{n}: cm from where it stood', 0, round(far(x['at'], y['at']) * 100, 1))
        for k in ('gone', 'model'):
            if x[k] != y[k]:
                differ(f'{n}: {k}', x[k], y[k])
        if not (x['awake'] and y['awake']):
            continue
        if x['parts'] != y['parts']:
            differ(f'{n}: parts', sorted({*x['parts']} - {*y['parts']}), sorted({*y['parts']} - {*x['parts']}))
        if x.get('torn') != y.get('torn'):
            differ(f'{n}: joints torn', x.get('torn'), y.get('torn'))
        if far(x['stands'][:3], y['stands'][:3]) > 0.02 or far(x['stands'][3:], y['stands'][3:]) > 0.02:
            differ(f'{n}: stands (up, ahead)', [round(q, 3) for q in x['stands']], [round(q, 3) for q in y['stands']])
        if len(x['shape']) == len(y['shape']):
            off = sorted(abs(p - q) / 10 for p, q in zip(x['shape'], y['shape']))
            if off and off[int(len(off) * .99)] > cm:
                differ(f'{n}: its metal, cm (99 of 100 points within, the worst)', 0, [round(off[int(len(off) * .99)], 2), round(off[-1], 2)])
        elif x['parts'] == y['parts']:
            differ(f'{n}: points of metal', len(x['shape']), len(y['shape']))
        for k in {*(x.get('levels') or {}), *(y.get('levels') or {})}:
            p, q = (x.get('levels') or {}).get(k), (y.get('levels') or {}).get(k)
            if p is None or q is None or abs(p - q) > 0.02 * max(1, abs(p)):
                differ(f'{n}: {k}', p, q)
    return bad


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('name')
    ap.add_argument('--how', default='pause', choices=['pause', 'level', 'kill'])
    ap.add_argument('--rounds', type=int, default=1)
    ap.add_argument('--cm', type=float, default=1.5)
    o = ap.parse_args()
    sys.stdout.reconfigure(encoding='utf-8')
    slot, total = sl.mine(o.name), 0
    sl.hands_off(slot)
    if not on(slot):
        sys.exit('no road goes on in it')
    first = listing(slot)
    print(f"{len(first['cars'])} cars, {sum(first['goods'].values()):.0f} things, {len(first['lying'])} lying about, ${first['money']}")
    for r in range(o.rounds):
        sl.hands_off(slot)
        again(slot, o.how)
        bad = compare(first, listing(slot), o.cm)       # (always with the first: small steps add up)
        total += len(bad)
        print(f"{o.how} {r + 1}: {'the same' if not bad else str(len(bad)) + ' not the same'}")
        for x in bad:
            print('  ' + x)
    sys.exit(min(total, 100))


if __name__ == '__main__':
    main()
