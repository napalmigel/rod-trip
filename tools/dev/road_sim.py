"""A drive on a real map, outside the game: 20 km of Utah's roads at 58 km/h, a stop of 25 s every 2.5 km, through world.lua with stand-in cars. How many wrecks are there when you pass their place, how many are missing,
and how many had to be made while you drove (each stops the game for most of a second).
    python tools/dev/road_sim.py [--seeds 12] [--gb 9] [--places tests/data/places_utah.json] [--trace]
--gb: memory free, which says how many cars are kept. BASE=folder: another checkout's code (git archive), to compare. The places and the way were written down in the game (spots.lua's, x, y, z rounded)."""
import argparse
import json
import os
import pathlib
import statistics as st
import sys

from lupa import luajit21

HERE = pathlib.Path(__file__).resolve().parents[2]
R = pathlib.Path(os.environ.get('BASE', HERE)).resolve()
EXT = R/'mod/beamng_fishing/lua/ge/extensions'
sys.stdout.reconfigure(encoding='utf-8')
ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
ap.add_argument('--seeds', type=int, default=12)
ap.add_argument('--gb', type=float, default=9)
ap.add_argument('--places', default=str(HERE / 'tests/data/places_utah.json'))
ap.add_argument('--trace', action='store_true')
a = ap.parse_args()
d = json.loads(pathlib.Path(a.places).read_text(encoding='utf-8'))
SIM = r'''
require('stubs')
local world, spots, wrecks = require('beamngFishing/trip/world'), require('beamngFishing/trip/spots'), require('beamngFishing/trip/wrecks')
local clock = 0
os.clockhp = function() clock = clock + 2e-6 return clock end
deepcopy = function(t) if type(t) ~= 'table' then return t end local o = {} for k, v in pairs(t) do o[k] = deepcopy(v) end return o end
return function(d, seed, GB)
  getCurrentLevelIdentifier = function() return d.level end
  Engine = { Platform = { getMemoryInfo = function() return { availableBytes = GB * 2 ^ 30 } end } }
  local places = {}
  for i, p in ipairs(d.places) do places[i] = { id = p[1], kind = p[2], x = p[3], y = p[4], z = p[5], car = p[6] == 1 or nil, main = p[7] == 1 or nil, edge = p[8] == 1 or nil, inside = p[9] == 1 or nil, site = p[10], dx = p[11], dy = p[12], ux = 0, uy = 0, uz = 1 } end
  spots.work = function() return true end
  spots.done = function() return true end
  spots.near = function(pos, r, kinds) local o = {} for _, p in ipairs(places) do local e = (p.x - pos.x) ^ 2 + (p.y - pos.y) ^ 2 if e < r * r and (not kinds or kinds[p.kind]) then o[#o + 1] = { e, p } end end table.sort(o, function(a, b) return a[1] < b[1] end) for i, e in ipairs(o) do o[i] = e[2] end return o end
  spots.ray = function(_, _, _, _, _, _, l) return l end
  spots.ground = function(x, y, z) return z end
  spots.level = function(x, y, z) return z end
  spots.roadAt = function() return 5 end
  local you, fwd = { pos = vec3(d.from[1], d.from[2], 0) }, vec3(0, 1, 0)
  core_camera = { getPosition = function() return you.pos end, getForward = function() return fwd end }
  local vehicles, nextId, black, made = {}, 100, true, 0
  local me = { getId = function() return 1 end }
  getPlayerVehicle = function() return me end
  be = { getSurfaceHeightBelow = function(_, p) return p.z end, getObjectByID = function(_, id) return vehicles[id] end, enterVehicle = function() end, getObjectCount = function() return 0 end, getObject = function() end }
  castRayStatic = function(_, _, l) return l end
  map = nil
  local pr = require('beamngFishing/profile').normalize({})
  local X = { [0] = vec3(1, 0, 0), vec3(0, 1, 0), vec3(0, 0, 1) }
  local by = {}
  local cx = { rain = function() return 0 end, tell = function() end, sfx = { loop = function() end, call = function() end }, earth = function() return nil end, water = { surfaceAt = function() end, scan = function() end }, on = function() end, emit = function() end,
    state = function() return {} end, area = function() return nil end, clock = function() return clockS or 0 end, trip = function() return { seed = seed } end, P = function() return pr end, player = function() return you end, black = function() return black end,
    cars = { spawn = function(rec)
      nextId = nextId + 1
      local id, p = nextId, vec3(rec.at.x, rec.at.y, rec.at.z)
      vehicles[id] = { active = true, getId = function() return id end, getJBeamFilename = function() return rec.model end, getActive = function(s) return s.active end, getSpawnWorldOOBB = function() return { getCenter = function() return p end, getHalfExtents = function() return vec3(0.9, 2.2, 0.7) end, getAxis = function(_, a) return X[a] end } end,
        getPosition = function() return p end, setActive = function(s, v) s.active = v == 1 end, setMeshAlpha = function() end, queueLuaCommand = function() end, getNodeCount = function() return 0 end, getDirectionVector = function() return vec3(0, 1, 0) end, getDirectionVectorUp = function() return vec3(0, 0, 1) end,
        setClusterPosRelRot = function(s, _, x, y, z) p = vec3(x, y, z) end, applyClusterVelocityScaleAdd = function() end }
      rec.vid = id by[id] = rec
      return id
    end, remove = function(rec) if rec.vid then vehicles[rec.vid] = nil by[rec.vid] = nil end rec.vid = nil end, hand = function(id, rec) if by[id] then by[id].vid = nil end by[id] = rec rec.vid = id return true end,
      configOf = function() return { partsTree = {} } end, busy = function() return false end, read = function(_, fn) fn(nil) end },
    items = { all = function() return {} end, canSpawn = function() return false end, carried = function() return nil end, get = function() end } }
  do local b for _, p in ipairs(places) do local e = (p.x - you.pos.x) ^ 2 + (p.y - you.pos.y) ^ 2 if not b or e < b then b, zNow = e, p.z end end you.pos.z = zNow end
  world.setup(cx)
  local s = {}
  world.start(s, {})
  local t = 0
  local function go(secs, each) for _ = 1, secs * 10 do t = t + 0.1 clockS = t if each then each() end world.update(0.1, you) end end
  go(12)
  black = false
  local dark = 0
  for _ in pairs(vehicles) do dark = dark + 1 end
  go(20)
  local log, passed, missing, seenN, how = {}, {}, 0, 0, {}
  local way, i, x, y, m, stop, still = d.way, 1, d.from[1], d.from[2], 0, 2500, 0
  local function step()
    if still > 0 then still = still - 0.1 else
      local left = 1.6
      while left > 0 and way[i] do
        local dx, dy = way[i][1] - x, way[i][2] - y
        local l = math.sqrt(dx * dx + dy * dy)
        if l <= left then x, y, left, m, i = way[i][1], way[i][2], left - l, m + l, i + 1 else fwd = vec3(dx / l, dy / l, 0) x, y, m, left = x + dx / l * left, y + dy / l * left, m + left, 0 end
      end
      if m > stop then stop, still = stop + 2500, 25 end
    end
    zT = (zT or 0) + 1
    if zT % 10 == 1 then local b for _, p in ipairs(places) do local e = (p.x - x) ^ 2 + (p.y - y) ^ 2 if not b or e < b then b, zNow = e, p.z end end end
    you.pos = vec3(x, y, zNow or 0)
    -- (places have heights, the way none: flat here)
    local mk = world.dev.made()
    for _, e in ipairs(mk.log) do log[e] = true end
    for id, w in pairs(s.wrecks) do
      if (w.place.x - x) ^ 2 + (w.place.y - y) ^ 2 < 45 ^ 2 and w.place.kind ~= 'water' then
        local st = mk[id] and mk[id].step
        if not passed[id] then passedAt = passedAt or {} local L = {} for k, m2 in pairs(mk) do if type(m2) == 'table' and m2.step == 'out' then local w2 = s.wrecks[k] L[#L + 1] = string.format('%.0f', math.sqrt((w2.place.x - x) ^ 2 + (w2.place.y - y) ^ 2)) end end passedAt[id] = string.format('%.0f s, out: %s', t, table.concat(L, ' ')) end if not passed[id] or passed[id] ~= 'out' then passed[id] = st or 'none' end
      end
    end
  end
  for _ = 1, 20 do go(80, step) if m > 19500 or not way[i] then break end end
  local move, stand, kinds = 0, 0, {}
  for e in pairs(log) do
    if e.what == 'make' then if (e.v or 0) > 2.2 then move = move + 1 else stand = stand + 1 end end
    kinds[e.what] = (kinds[e.what] or 0) + 1
  end
  local there, away, awayWhat = 0, 0, {}
  for id, st in pairs(passed) do if st == 'out' then there = there + 1 else away = away + 1 local w = s.wrecks[id] if w then awayWhat[#awayWhat + 1] = st .. ' ' .. w.place.kind .. (w.rare and ' rare' or '') .. (w.other and ' other' or '') .. (w.body == id and ' template' or w.body and ' mate' or ' alone') .. (s.seen[id] and ' seen' or '')
    if TRACE then local L = {} for e in pairs(log) do if e.id == id or e.was == id then L[#L + 1] = e end end table.sort(L, function(a, b) return a.at < b.at end) local o = {} for _, e in ipairs(L) do o[#o + 1] = string.format('%.0f s %s%s %.0f m', e.at, e.what, e.was == id and ' away' or '', e.d or 0) end print(id, st, passedAt[id], table.concat(o, ' | ')) end end end end
  local n, bodies = 0, {}
  for id, w in pairs(s.wrecks) do n = n + 1 bodies[w.body or id] = true end
  local b = 0 for _ in pairs(bodies) do b = b + 1 end
  world.stop()
  return n, b, dark, there, away, move, stand, kinds.hand or 0, kinds.trade or 0, table.concat(awayWhat, '; '), m
end
'''
def conv(lua, o):
    if isinstance(o, dict): return lua.table_from({k: conv(lua, v) for k, v in o.items()})
    if isinstance(o, list): return lua.table_from([conv(lua, x) for x in o])
    return o
rows, why = [], {}
for seed in range(1, a.seeds + 1):
    lua = luajit21.LuaRuntime(unpack_returned_tuples=True)
    lua.execute(f"package.path=[[{EXT.as_posix()}/?.lua;{(R/'tests').as_posix()}/?.lua;]]..package.path")
    lua.globals().ROOT = R.as_posix()
    lua.globals().TRACE = a.trace
    r = lua.execute(SIM)(conv(lua, d), seed * 7919, a.gb)
    rows.append(r[:9]); 
    for w in filter(None, r[9].split('; ')): why[w] = why.get(w, 0) + 1
names = ['wrecks', 'bodies', 'in the dark', 'passed, there', 'passed, missing', 'made on the move', 'made standing', 'handed on', 'traded']
for k, n in enumerate(names): v = [r[k] for r in rows]; print(f'{n:18s} mean {st.mean(v):5.1f}  most {max(v)}')
print('way', round(r[10]), {k: v for k, v in sorted(why.items(), key=lambda x: -x[1])})
