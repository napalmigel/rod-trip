-- The world of a trip on BeamNG.Earth, on a stand-in planet: a road with a petrol station, a barn and nothing else known beforehand. Sites come as you
-- go, are kept by latitude and longitude, stay where they are when the origin moves, and come back from a saved trip; and world.lua's own round: made
-- unseen, out when near, never more than so many, away when far, all gone when the trip stops.
require('stubs')
local spots = require('beamngFishing/trip/spots')
local earth = require('beamngFishing/trip/spots_earth')
local world = require('beamngFishing/trip/world')
local profile = require('beamngFishing/profile')
local h = require('helpers')
local T = {}

-- (the look round has some ms a frame: by a clock of its own, or a PC with much to do sees less of the country)
local clock = 0
os.clockhp = function() clock = clock + 2e-6 return clock end
-- (the spares' names, and so what they are, go by the hour: the same one here each time)
local hour = 1766600000
os.time = function() return hour end
deepcopy = deepcopy or function(t) if type(t) ~= 'table' then return t end local o = {} for k, v in pairs(t) do o[k] = deepcopy(v) end return o end

function T.whatAPlaceIs()
  local k = earth.kindOf
  h.eq(k('gas_station', 'Shell'), 'station') h.eq(k('automotive_repair', "Joe's Garage"), 'yard') h.eq(k('automotive_services', 'Chevron'), 'station')
  h.eq(k('car_wash', 'Sparkle'), nil) h.eq(k('car_dealer', 'Honda of Reno'), 'yard') h.eq(k('farm', 'Miller Farm'), 'barn') h.eq(k('farm', 'Farm Stand'), nil)
  h.eq(k('campground', 'KOA'), 'camp') h.eq(k('restaurant', 'Diner'), nil) h.eq(k(nil, nil), nil)
end

function T.cellsOfThePlanet()
  local a, la, lo = earth.cellOf(41.31, -122.31)
  local b = earth.cellOf(la, lo)
  h.eq(a, b, 'its middle is in it')
  assert(math.abs(la - 41.31) * earth.LAT_M <= spots.CELL / 2 + 1)
  assert(earth.cellOf(41.31 + 0.01, -122.31) ~= a and earth.cellOf(70, 20) and earth.cellOf(-33.9, 151.2))
end

------------------------------------------------------------------------------------------
-- the planet: flat enough, lat/lon to metres round an origin

local ORIGIN = { 41, -122 }
local function api(planet)
  local kx = earth.LAT_M * math.cos(math.rad(41))
  return { has = function() return true end,
    toGame = function(la, lo, z) return (lo - ORIGIN[2]) * kx, (la - ORIGIN[1]) * earth.LAT_M, z or 0 end,
    toGeo = function(x, y, z) return ORIGIN[1] + y / earth.LAT_M, ORIGIN[2] + x / kx, z or 0 end,
    places = function(la, lo, o, cb) planet.asked = (planet.asked or 0) + 1 cb({ places = planet.places }) return 1 end,
    buildings = function(la, lo, o, cb) cb({ buildings = planet.buildings(la, lo, o.radius) }) return 1 end }
end

-- a building with a wall on each side (rays stop at it): its middle in lat, lon
local function setup(home)
  ORIGIN = { 41, -122 }
  local planet = {}
  local A = api(planet)
  local function at(x, y) return A.toGeo(x, y, 0) end               -- (places are laid out in the first origin's metres)
  local list = {}
  for _, b in ipairs({ { x = 600, y = 40, name = 'Shell', category = 'gas_station', hx = 8, hy = 6 }, { x = 1500, y = -60, class = 'barn', hx = 7, hy = 10 } }) do
    b.lat, b.lon = at(b.x, b.y)
    local out = {}
    for _, e in ipairs({ { -1, -1 }, { 1, -1 }, { 1, 1 }, { -1, 1 } }) do out[#out + 1] = { at(b.x + e[1] * b.hx, b.y + e[2] * b.hy) } end
    b.outline, b.height = out, 5
    list[#list + 1] = b
  end
  planet.places = { { name = 'Shell', category = 'gas_station', lat = list[1].lat, lon = list[1].lon }, { name = 'Diner', category = 'restaurant', lat = list[1].lat, lon = list[1].lon } }
  planet.buildings = function(la, lo, r)
    local x, y = A.toGame(la, lo)
    local res = {}
    for _, b in ipairs(list) do
      local bx, by = A.toGame(b.lat, b.lon)
      if (bx - x) ^ 2 + (by - y) ^ 2 < (r + 20) ^ 2 then res[#res + 1] = { outline = b.outline, height = 5, class = b.class } end
    end
    return res
  end
  local vehicles, nextId = {}, 100
  local me = { getId = function() return 1 end }
  getPlayerVehicle = function() return me end
  be = { getSurfaceHeightBelow = function(_, p) return p.z >= 0 and 0 or -1e20 end, getObjectByID = function(_, id) return vehicles[id] end, enterVehicle = function() end,
    getObjectCount = function() local n = 0 for _ in pairs(vehicles) do n = n + 1 end return n end,
    getObject = function(_, i) local k = 0 for _, o in pairs(vehicles) do if k == i then return o end k = k + 1 end end }
  -- (somebody's car, standing there)
  planet.park = function(x, y)
    nextId = nextId + 1
    local id = nextId
    local axes = { [0] = vec3(1, 0, 0), vec3(0, 1, 0), vec3(0, 0, 1) }
    vehicles[id] = { getId = function() return id end, getJBeamFilename = function() return 'pessima' end, getActive = function() return true end,
      getSpawnWorldOOBB = function() return { getCenter = function() return vec3(x, y, 0.7) end, getHalfExtents = function() return vec3(0.9, 2.2, 0.7) end, getAxis = function(_, a) return axes[a] end } end }
    return id
  end
  castRayStatic = function(p, d, most)
    local best = most
    for _, b in ipairs(list) do
      local bx, by = A.toGame(b.lat, b.lon)
      for _, w in ipairs({ { 'x', bx - b.hx, by, b.hy, 'y' }, { 'x', bx + b.hx, by, b.hy, 'y' }, { 'y', by - b.hy, bx, b.hx, 'x' }, { 'y', by + b.hy, bx, b.hx, 'x' } }) do
        if math.abs(d[w[1]]) > 1e-6 then
          local t = (w[2] - p[w[1]]) / d[w[1]]
          local z = p.z + d.z * t
          if t > 0 and t < best and math.abs(p[w[5]] + d[w[5]] * t - w[3]) < w[4] and z < 5 then best = t end
        end
      end
    end
    return best
  end
  -- the road graph round you, as BeamNG.Earth has it: 450 m each way, along y = 0, a node every 90 m
  local you = { pos = vec3(home or 0, 0, 0) }
  map = { getMap = function()
    local n = {}
    local _, lon0 = A.toGeo(0, 0, 0)
    local shift = (lon0 + 122) * earth.LAT_M * math.cos(math.rad(41))      -- (this origin's x, from the first one's)
    for i = math.ceil((you.pos.x + shift - 450) / 90), math.floor((you.pos.x + shift + 450) / 90) do
      n['r' .. i] = { pos = vec3(i * 90 - shift, 0, 0), radius = 4, links = { ['r' .. (i + 1)] = { drivability = planet.back and 0.5 or 1 } } }
    end
    return { nodes = n }
  end, findClosestRoad = function(p)
    local best, bd, second
    for id, n in pairs(map.getMap().nodes) do local d = math.abs(n.pos.x - p.x) if not bd or d < bd then best, bd = id, d end end
    local i = tonumber(best:sub(2))
    second = map.getMap().nodes['r' .. (i + 1)] and 'r' .. (i + 1) or 'r' .. (i - 1)
    return best, second, math.abs(p.y)
  end }
  local pr = profile.normalize({})
  local listed = {}
  local cx = { rain = function() return 0 end, tell = function() end, sfx = { loop = function() end, call = function() end }, earth = function() return not planet.none and A or nil end, water = { surfaceAt = function() return nil end, scan = function() end }, on = function() end, emit = function(...) planet.events = planet.events or {} table.insert(planet.events, { ... }) end,
    state = function() return planet.career or {} end, area = function() return nil end, clock = function() return 10 end, trip = function() return { seed = planet.seed or 11 } end, P = function() return pr end, player = function() return you end,
    cars = { spawn = function(rec)
      nextId = nextId + 1
      local id, p = nextId, vec3(rec.at.x, rec.at.y, rec.at.z)
      vehicles[id] = { active = true, getId = function() return id end, getJBeamFilename = function() return rec.model end, getActive = function(s) return s.active end,
        getSpawnWorldOOBB = function() return { getCenter = function() return p end, getHalfExtents = function() return vec3(0.9, 2.2, 0.7) end, getAxis = function(_, a) return a == 0 and vec3(1, 0, 0) or a == 1 and vec3(0, 1, 0) or vec3(0, 0, 1) end } end, getPosition = function() return p end, setActive = function(s, v) s.active = v == 1 end, setMeshAlpha = function(s, a) s.alpha = a end,
        queueLuaCommand = function() end, getNodeCount = function() return 12 end, getNodePosition = function(_, i) return vec3(i % 3 - 1, i / 4 - 1.5, 1.2) end, getDirectionVector = function() return vec3(0, 1, 0) end, getDirectionVectorUp = function() return vec3(0, 0, planet.falls and planet.falls[rec.model] and -1 or 1) end, move = function(d) p = p + d end,
        setClusterPosRelRot = function(s, _, x, y, z) assert(s.active, 'only one that is awake can be moved') p = vec3(x, y, z) end, applyClusterVelocityScaleAdd = function() end }
      rec.vid = id
      return id
    end, remove = function(rec) vehicles[rec.vid] = nil rec.vid = nil end, configOf = function() return { partsTree = {} } end, busy = function() return false end, read = function(id, fn) planet.read = (planet.read or 0) + 1 fn(nil) end },
    items = { all = function() return listed end, canSpawn = function() return true end, carried = function() return nil end, get = function(id) return listed[id] end, kindOf = function(rec) return rec.id end,
      spawn = function(kind, data, p) nextId = nextId + 1 listed[nextId] = { kind = kind, data = data, p = p } return nextId end, remove = function(id) listed[id] = nil end,
      frame = function(id) return { centre = listed[id].p } end } }
  world.setup(cx)
  return { planet = planet, api = A, you = you, vehicles = vehicles, items = listed, p = pr, cx = cx }
end

local function go(w, secs, v, each)
  for _ = 1, secs * 10 do
    w.you.pos = w.you.pos + vec3((v or 0) * 0.1, 0, 0)
    world.update(0.1, w.you)
    if each then each() end
  end
end

local function count(t) local n = 0 for _ in pairs(t) do n = n + 1 end return n end

-- As every road begins: some seconds in the dark, in which the first cars are made.
local function inTheDark(w)
  w.cx.black = function() return true end
  go(w, 14, 0)
  w.cx.black = function() return false end
end

-- The houses there have no walls yet: nothing is put by them till they have (or for ever, if they never get any).
function T.nothingIsPutWhereWallsAreMissing()
  local w = setup()
  local bare, s = true, {}
  w.api.collisionReady = function() return not bare end
  world.start(s, { finds = 1.4 })
  go(w, 6)
  h.eq(count(s.known or {}), 0, 'it waits')
  bare = false
  for _ = 1, 3 do clock = clock + earth.AGAIN_S go(w, 1) end
  assert(count(s.known) >= 1, 'looked at as soon as they stand')
  world.stop()
  w, s = setup(), {}
  w.api.collisionReady = function() return false end
  world.start(s, { finds = 1.4 })
  go(w, 1)
  for _ = 1, 12 do clock = clock + earth.AGAIN_S go(w, 1) end
  assert(count(s.known) >= 1, 'not for ever')
  world.stop()
end

function T.sitesComeAsYouGo()
  local w = setup()
  local s = {}
  world.start(s, { finds = 1.4 })
  go(w, 3)
  local first = count(s.known)
  assert(first >= 1, 'the cells round you: ' .. first)
  go(w, 160, 10)
  assert(count(s.known) >= first + 5, 'more of them after 1600 m: ' .. count(s.known))
  assert(count(s.wrecks) >= 1, 'one at least near where it began')
  local station, barn = false, false
  for _, f in pairs(s.finds) do
    assert(f.geo and f.x, 'kept by lat, lon')
    if math.abs(f.y - 40) < 12 then station = true elseif math.abs(f.y + 60) < 14 then barn = true end
  end
  assert(station and barn, 'the station (a named place) and the barn (a building with a class) both have something')
  for _, r in pairs(s.wrecks) do assert(r.place.geo and math.abs(r.place.y) > 5, 'beside the road, not on it') end
  world.stop()
end

function T.theOriginMovesNothingElseDoes()
  local w = setup()
  local s = {}
  world.start(s, {})
  go(w, 60, 10)
  local id, rec = next(s.wrecks)
  local was = { x = rec.place.x, y = rec.place.y }
  -- (the places that came in sight answer spots.near too, for those who sit by the road, their cases, a tow)
  local spots = require('beamngFishing/trip/spots')
  local near = spots.near(w.you.pos, 400, { roadside = true })[1]
  assert(near and near.x, 'places near you')
  local nx = near.x
  ORIGIN = { 41 + 300 / earth.LAT_M, -122 + 500 / (earth.LAT_M * math.cos(math.rad(41))) }      -- (300 m north, 500 m east)
  w.you.pos = w.you.pos - vec3(500, 300, 0)
  world.onBeamNGEarthRebased()
  h.near(rec.place.x, was.x - 500, 0.01) h.near(rec.place.y, was.y - 300, 0.01) h.near(near.x, nx - 500, 0.01)
  go(w, 5)
  local all = {}
  for _, list in ipairs({ s.wrecks, s.finds }) do for _, o in pairs(list) do all[#all + 1] = o.place or o end end
  for i, a in ipairs(all) do for k = i + 1, #all do
    assert((a.x - all[k].x) ^ 2 + (a.y - all[k].y) ^ 2 > 0.25, 'nothing planned twice, in the same place')
  end end
  -- saved, and gone on with under another origin (it may have changed places with another meanwhile)
  local last = rec.place.x
  local saved = { known = s.known, wrecks = { [id] = { place = { geo = rec.place.geo, x = 0, y = 0, z = 0, dx = 1, dy = 0 }, id = id, model = 'covet', off = {}, state = 'dead' } }, finds = {}, seen = {} }
  world.stop()
  world.start(saved, {})
  h.near(saved.wrecks[id].place.x, last, 0.01, 'found again by lat, lon')
  world.stop()
end

-- (24 December 2026, a road somebody played: they had stopped by a wreck, and it wasn't there when they went on)
function T.theWreckYouStoodByIsThere()
  local w = setup()
  local s = {}
  world.start(s, {})
  inTheDark(w)
  local look = core_camera.getForward
  core_camera.getForward = function() return vec3(1, 0, 0) end
  go(w, 110, 14)
  core_camera.getForward = look
  local rec
  for id, r in pairs(s.wrecks) do if s.seen[id] and not (rec and rec.id < id) then rec = r end end
  assert(rec, 'one was seen')
  world.stop()
  w.you.pos = vec3(rec.place.x, rec.place.y + 3.6, 0)    -- (beside it, whichever way the stand-in turns it)
  world.start(s, {})
  w.cx.black = function() return true end
  h.eq(world.settling(), true, 'the light waits for it')
  go(w, 14, 0)
  local m = world.dev.made()[rec.id]
  assert(m and m.step == 'out', 'it stands beside you: ' .. tostring(m and m.step))
  world.stop()
  -- (you stand on its very place: it waits till you're gone, and so does nothing else)
  w.you.pos = vec3(rec.place.x + 0.3, rec.place.y, 0)
  world.start(s, {})
  go(w, 8, 0)
  h.eq((world.dev.made()[rec.id] or {}).step, nil) h.eq(world.settling(), false, 'light')
  w.cx.black = function() return false end
  world.stop()
end

-- (24 December 2026, from playing: somebody went on, walked up to a wreck they knew, and it was made as they came: a second's freeze) Those you know are made in the dark; standing there makes none.
function T.thoseYouKnowComeInTheDark()
  local w = setup()
  local s = {}
  world.start(s, {})
  inTheDark(w)
  local look = core_camera.getForward
  core_camera.getForward = function() return vec3(1, 0, 0) end
  go(w, 110, 14)
  core_camera.getForward = look
  world.stop()
  -- (you stand where the most of them are near)
  local near = {}
  for _, at in pairs(s.wrecks) do
    local x, l = at.place.x + 60, {}
    for id, r in pairs(s.wrecks) do
      local d = math.abs(r.place.x - x)
      if (s.seen[id] or r.met) and d < world.KNOWN_M - 20 and d > world.NEVER_M + 5 then l[#l + 1] = id end
    end
    if #l > #near or #l == #near and x < w.you.pos.x then near, w.you.pos = l, vec3(x, 0, 0) end
  end
  assert(#near >= 2, 'some you know near by: ' .. #near)
  world.start(s, {})
  inTheDark(w)
  for _, id in ipairs(near) do assert(world.dev.made()[id], id .. ' is there') end
  assert(world.dev.made().depot >= 2, 'and spares: ' .. world.dev.made().depot)
  local n = #world.dev.made().log
  go(w, 60, 0)
  for i, e in ipairs(world.dev.made().log) do assert(i <= n or e.what ~= 'make', 'none is made in the light: ' .. tostring(e.id)) end
  world.stop()
  h.eq(world.spares(0), world.SPARES) h.eq(world.spares(world.SEEN_FIRST), world.SPARES) h.eq(world.spares(world.SEEN_FIRST + 2), world.SPARES - 2) h.eq(world.spares(99), 2)
end

-- With the map's own Go you're somewhere else: what stood round you there isn't here, and waits there for you.
function T.goneSomewhereElse()
  local w = setup()
  local s = {}
  world.start(s, {})
  inTheDark(w)
  go(w, 90, 10)
  assert(count(world.dev.made()) > 1 and count(w.vehicles) > 0, 'some are made')
  local wrecks, finds = count(s.wrecks), count(s.finds)
  local id, rec = next(s.wrecks)
  local geo = { rec.place.geo[1], rec.place.geo[2] }
  local cars = count(w.vehicles)
  ORIGIN = { 41.5, -121 }
  world.onBeamNGEarthRebased({ purpose = 'teleport' })
  local awake = 0
  for _, o in pairs(w.vehicles) do if o:getActive() then awake = awake + 1 end end
  h.eq(awake, 0, 'none of them stands round you here') h.eq(count(w.vehicles), world.dev.made().depot, 'only the spares are left, asleep') h.eq(count(w.items), 0)
  assert(world.dev.made().depot >= math.min(cars - 1, 4), 'the cars come along: ' .. world.dev.made().depot .. ' of ' .. cars)
  world.onBeamNGEarthTeleported()
  rec = s.wrecks[id]
  h.eq(count(s.wrecks), wrecks) h.eq(count(s.finds), finds) h.near(rec.place.geo[1], geo[1], 1e-9) h.near(rec.place.geo[2], geo[2], 1e-9)
  assert(math.abs(rec.place.x) > 20000, 'they are far off now')
  for _, f in pairs(s.finds) do h.eq(f.out, nil) end
  ORIGIN = { 41, -122 }
  world.onBeamNGEarthRebased({ purpose = 'teleport' }) world.onBeamNGEarthTeleported()
  local before = #world.dev.made().log
  go(w, 30)
  assert(count(w.vehicles) > 0, 'and there again when you come back')
  local got = 0
  for i, e in ipairs(world.dev.made().log) do if i > before then assert(e.what ~= 'make' or s.seen[e.id], 'none is made before your eyes: ' .. tostring(e.id)) got = got + ((e.what == 'depot' or e.what == 'hand') and 1 or 0) end end
  world.stop()
end

-- (24 December 2026: a player parked on a car park, came back, and a wreck stood on the car)
function T.neverOnTopOfACar()
  local w = setup()
  local s = {}
  world.start(s, {})
  go(w, 60, 12)                                        -- (down the road, so that there are a few)
  -- the first by name of those not seen, and of those seen (in: may one that is out be it)
  local function one(seen)
    local ids = {}
    for id in pairs(s.wrecks) do
      local m = world.dev.made()[id]
      if (s.seen[id] ~= nil) == seen and not (m and m.step == 'out') and (s.wrecks[id].place.x - w.you.pos.x) ^ 2 < 900 ^ 2 then ids[#ids + 1] = id end
    end
    table.sort(ids)
    return ids[1], s.wrecks[ids[1]]
  end
  local id, rec = one(false)
  if not id then id, rec = one(true) s.seen[id] = nil end
  assert(id, 'there is one')
  local parked = w.planet.park(rec.place.x, rec.place.y)
  go(w, 4)
  h.eq(s.wrecks[id], nil, 'the place is taken: no wreck comes up there')
  -- one that was seen, and put away while you were gone, waits till the car has left
  local id2, rec2 = one(true)
  if not id2 then id2, rec2 = one(false) end
  assert(id2, 'and another')
  s.seen[id2] = 1
  w.planet.park(rec2.place.x + 1, rec2.place.y)
  w.you.pos = vec3(rec2.place.x - 120, 0, 0)
  go(w, 14, 0, function()
    local m = world.dev.made()[id2]
    assert(not m or m.step ~= 'out', 'it stays away')
  end)
  w.vehicles[parked] = nil
  world.stop()
end

-- What nobody has met may be somewhere else: one that sleeps far behind takes the place of the next one on the way, instead of a new one being made at 70 km/h.
function T.theyChangePlaces()
  local w = setup()
  local s = {}
  world.start(s, {})
  inTheDark(w)
  go(w, 260, 14)                                       -- (3.6 km down the road)
  local makes, trades = 0, 0
  for _, e in ipairs(world.dev.made().log) do if e.what == 'make' then makes = makes + 1 elseif e.what == 'trade' or e.what == 'ahead' or e.what == 'depot' or e.what == 'hand' then trades = trades + 1 end end
  assert(trades >= 1, 'some did: ' .. trades .. ' of ' .. makes)
  for id, m in pairs(world.dev.made()) do
    if type(m) == 'table' and (m.step == 'ready' or m.step == 'out') then
      local at = w.vehicles[m.vid]:getPosition()
      local p = s.wrecks[id].place
      assert((at.x - p.x) ^ 2 + (at.y - p.y) ^ 2 < 4, id .. ' stands where its record says')
    end
  end
  for _, f in pairs(s.finds) do
    local r = f.by and s.wrecks[f.by]
    if r then assert((f.x - r.place.x) ^ 2 + (f.y - r.place.y) ^ 2 < 25 ^ 2, 'what lies by it came along') h.near(f.geo[1], (select(1, w.api.toGeo(f.x, f.y, 0))), 1e-7) end
  end
  world.stop()
end

-- (seen in the game, 24 December 2026: 3 km through a town, the wrecks all in other streets)
function T.oneComesToYourRoad()
  local w = setup()
  local s = {}
  local look = core_camera.getForward
  core_camera.getForward = function() return vec3(1, 0, 0) end          -- (you look where you drive)
  world.start(s, {})
  inTheDark(w)
  go(w, 90, 10)
  local empty = w.you.pos.x + 60
  for _, r in pairs(s.wrecks) do r.met = r.met or r.place.x < empty or nil end
  -- (from here on none stands by the road by itself: only what's in reserve is left, wherever it is)
  local came, met
  go(w, 200, 14, function()
    for id, r in pairs(s.wrecks) do
      if r.place.x > empty and not world.dev.made()[id] then s.wrecks[id] = nil
      elseif r.met and r.place.x > empty and not met then met = r.place.x end
    end
    for _, e in ipairs(world.dev.made().log) do if e.what == 'ahead' and not came then came = { id = e.id, x = w.you.pos.x, m = e.d } end end
  end)
  core_camera.getForward = look
  assert(met or came, 'one came: ' .. tostring(world.dev.made().pace) .. ', ' .. math.floor(world.dev.made().dry) .. ' m without')
  if came then
    assert(came.m >= world.AHEAD[1] and came.m <= world.AHEAD[2] and came.x > empty)
    local p = s.wrecks[came.id] and s.wrecks[came.id].place
    if p and not s.wrecks[came.id].met then assert(p.x > came.x and math.abs(p.y) < 9, 'by the road, before you') end
  end
  world.stop()
end

-- A few are made in the dark at the beginning that have no place yet: what stands by the road ahead is one of them, and nothing has to be made while you drive.
function T.sparesFromTheDark()
  local w = setup()
  local dark, s = true, {}
  w.cx.black = function() return dark end
  world.start(s, {})
  h.eq(world.settling(), true)
  go(w, 14, 0)
  local n = 0
  for _, e in ipairs(world.dev.made().log) do if e.what == 'make' then n = n + 1 end end
  assert(n <= world.SPARES + world.SEEN_FIRST + 1, 'no more than that is made in the dark: ' .. n)
  h.eq(world.dev.made().depot, world.SPARES, 'they wait') h.eq(world.settling(), false, 'light again')
  for _, r in pairs(s.wrecks) do assert(not tostring(r.id):find('^wd'), 'and are nowhere on the map') end
  local cars = count(w.vehicles)
  dark = false
  local look = core_camera.getForward
  core_camera.getForward = function() return vec3(1, 0, 0) end
  go(w, 110, 14)
  core_camera.getForward = look
  local used, made = 0, 0
  for _, e in ipairs(world.dev.made().log) do
    if e.what == 'depot' then used = used + 1 end
    if e.what == 'make' and (e.v or 0) > world.SLOW and used < world.SPARES then made = made + 1 end
  end
  assert(used >= 2, 'used: ' .. used) h.eq(made, 0, 'none made on the move while there are some') assert(cars >= world.SPARES)
  local by, n = {}, 0
  for id, r in pairs(s.wrecks) do if tostring(id):find('^wd') then n = n + 1 by[id] = r assert(r.place.geo and math.abs(r.place.y) < 60, 'by the road') end end
  assert(n >= 2, 'they have their places') 
  for _, f in pairs(s.finds) do assert(not f.by or s.wrecks[f.by], 'nothing lies by a wreck that is gone') assert(f.geo) end
  world.stop()
  h.eq(count(w.vehicles), 0, 'all gone')
end

-- And on a long way: the ones you've gone by come again farther on, as other wrecks; those you saw stay written down where they stand.
function T.theyComeAgainFartherOn()
  local w = setup()
  w.cx.clock = function() return w.you.pos.x / 14 + 100 end
  local dark, s, log = true, {}, {}
  w.cx.black = function() return dark end
  world.start(s, {})
  go(w, 14, 0)
  dark = false
  local look = core_camera.getForward
  core_camera.getForward = function() return vec3(1, 0, 0) end
  local cars, told, order = {}, {}, {}
  go(w, 750, 14, function()
    for id, r in pairs(s.wrecks) do
      if s.seen[id] and not told[id] then
        told[id] = { x = r.place.x, model = r.model }
        order[#order + 1] = r.vid
      end
    end
    for _, e in ipairs(world.dev.made().log) do log[e] = true end
  end)
  core_camera.getForward = look
  local onTheMove, used = 0, 0
  for e in pairs(log) do
    if e.what == 'make' and (e.v or 0) > world.SLOW then onTheMove = onTheMove + 1 elseif e.what == 'depot' then used = used + 1 end
  end
  assert(#order >= 7, #order .. ' seen') assert(used > world.SPARES, 'some came again: ' .. used) assert(onTheMove <= 2, onTheMove .. ' made on the move')       -- (one in a barn can't be another)
  -- the same car never stands there again before some others did
  for i = 1, #order do for k = 1, 3 do assert(order[i] == nil or order[i] ~= order[i + k], 'the same car ' .. k .. ' wrecks later') end end
  for id, t in pairs(told) do assert(s.wrecks[id] and s.wrecks[id].model == t.model, 'still known') h.near(s.wrecks[id].place.x, t.x, 1, 'where you saw it') end
  world.stop()
  h.eq(count(w.vehicles), 0)
end

-- The planet has no end, a save has: what nobody saw is forgotten far behind, and planned again if you come back; what you saw, took or had your hands on isn't.
function T.farBehindIsForgotten()
  local function wreck(id, x, site) return { id = id, place = { kind = 'roadside', site = site, x = x, y = 0, z = 0 }, state = 'dead' } end
  local function find(id, x, site, by) return { id = id, x = x, y = 0, z = 0, site = site, by = by, thing = { kind = 'camp', id = 'mug' } } end
  local s = { seen = { w2 = 5 }, heard = {}, had = { s4 = true }, known = { s1 = true, s2 = true, s3 = true, s4 = true, s5 = true },
    wrecks = { w1 = wreck('w1', 0, 's1'), w2 = wreck('w2', 100, 's2'), w5 = wreck('w5', 19000, 's5') },
    finds = { a = find('a', 5, 's1', 'w1'), b = find('b', 105, 's2', 'w2'), c = find('c', 300, 's3'), d = find('d', 400, 's4'), e = find('e', 19000, 's5') } }
  s.finds.o = find('o', 310, 's3b') s.finds.o.out = true s.known.s3b = true
  local went, sites = world.tidy(s, { x = 20000, y = 0 })
  h.eq(table.concat(went, ' '), 'w1') h.eq(table.concat(sites, ' '), 's1 s3')
  h.eq(s.wrecks.w1, nil) assert(s.wrecks.w2 and s.wrecks.w5 and s.finds.b and s.finds.e and s.finds.o) h.eq(s.finds.a, nil) h.eq(s.finds.c, nil) h.eq(s.finds.d, nil)
  h.eq(s.known.s1, nil) h.eq(s.known.s4, true, 'something was taken there: it stays as it is') h.eq(s.known.s2, true)
  -- of the ones you saw the last so many
  for i = 1, 60 do local id = 'wx' .. i s.wrecks[id], s.seen[id] = wreck(id, i, 'q' .. i), 100 + i s.known['q' .. i] = true end
  s.wrecks.wx1.touched = true
  world.tidy(s, { x = 20000, y = 0 })
  local n = 0
  for _ in pairs(s.wrecks) do n = n + 1 end
  h.eq(n, world.SEEN_MOST + 2, 'and the one you had your hands on') assert(s.wrecks.wx60 and s.wrecks.wx1 and not s.wrecks.wx2 and not s.seen.wx2) h.eq(s.known.q2, true)
end

-- A hundred kilometres: no more to remember than after fifty.
function T.aLongWay()
  local w = setup()
  w.cx.clock = function() return w.you.pos.x / 14 + 100 end
  local s = {}
  world.start(s, {})
  local function all() return count(s.wrecks) + count(s.finds) end
  go(w, 3600, 14)
  local fifty = all()
  go(w, 3600, 14)
  assert(all() < fifty * 1.25 and all() < 300, 'after fifty km ' .. fifty .. ', after a hundred ' .. all())
  assert(count(w.vehicles) <= 14, count(w.vehicles) .. ' cars there')
  world.stop()
  h.eq(count(w.vehicles), 0)
end

function T.whichOneComesAgain()
  local s = { seen = {}, wrecks = {}, finds = {} }
  local list = {}
  for i = 1, 6 do
    local r = { id = 'w' .. i, place = { kind = 'roadside' }, boot = {}, state = 'dead' }
    s.wrecks[r.id], s.seen[r.id] = r, i * 100
    list[i] = { rec = r, m = 5000 - 700 * i, at = i * 100 }
  end
  h.eq(world.past(list, s).rec.id, 'w1', 'the one longest ago')
  list[1].rec.touched = true
  h.eq(world.past(list, s).rec.id, 'w2', 'not one you had your hands on')
  list[2].rec.shape = 'x.json'
  list[3].rec.shape = 'y.json'
  h.eq(world.past(list, s), nil, 'three are too few: you would know it again')
  list[3].rec.shape = nil
  list[2].rec.shape, list[1].rec.touched, s.wrecks.w5.note = nil, nil, { about = 'w1' }
  h.eq(world.past(list, s).rec.id, 'w2', 'nor one a note tells of')
  s.finds.x = { by = 'w2', out = true }
  h.eq(world.past(list, s).rec.id, 'w3', 'nor one with its things still there')
end

-- A part you look for turns up on ground you haven't trodden, once; what was planned before stays as it is; and it's told of only if it's there.
function T.whatYouLookForTurnsUp()
  local want = { model = 'pessima', place = 'exhaust', part = 'pessima_exhaust_ss', name = 'Exhaust', km = 0, config = 'LX_M', put = { ['/a/exhaust/'] = { chosenPartName = 'pessima_exhaust_ss' } } }
  local list = {}
  package.loaded['beamngFishing/trip/wanted'] = { list = function() return list end, match = function(r) if list[1] and r.part == want.part then return want, false end end,
    inCar = function(r) return list[1] and r.parts and r.parts['/a/exhaust/'] and { { want = want, place = 'exhaust', path = '/a/exhaust/' } } or {} end }
  local forms = {}
  for seed = 1, 14 do
    local w = setup()
    w.planet.career = { log = { km = 0 } }
    w.planet.seed = seed
    local s = {}
    world.start(s, {})
    go(w, 20, 10)
    list[1] = nil
    local function key() local o = {} for id, r in pairs(s.wrecks) do o[#o + 1] = id .. r.model .. tostring(r.config) .. math.floor(r.place.x) end for id, f in pairs(s.finds) do o[#o + 1] = id .. tostring(f.thing.id or f.thing.unit) end table.sort(o) return table.concat(o, ' ') end
    h.eq(#world.partsNear(w.you.pos, 5000), 0, 'nothing is looked for')
    list[1] = want
    local before, mine = key(), nil
    -- (you stand about, the road's km go by: nothing new is known here, nothing else changes)
    for km = 0, 40, 0.5 do
      w.planet.career.log.km = km
      go(w, 1, 3)
      for _, e in ipairs(world.dev.made().log) do if e.what == 'provide' then mine = e end end
      if mine then break end
    end
    if mine then
      forms[mine.form] = (forms[mine.form] or 0) + 1
      assert(mine.d > 350, 'not round the next corner: ' .. mine.d)
      local hits
      for _ = 1, 12 do hits = world.partsNear(w.you.pos, 5000) end      -- (it reads one car's tree a call)
      h.eq(#hits, 1) h.eq(hits[1].want, want) h.eq(hits[1].unit, 'exhaust') h.eq(hits[1].item, nil) h.eq(hits[1].car, nil, 'not in the world yet')
      if mine.form == 'wreck' then
        local r = s.wrecks[hits[1].wreck]
        h.eq(r.model, 'pessima') h.eq(#r.off, 0) assert(r.parts['/a/exhaust/'] and r.units.exhaust.cond > 0.7 and not world.unmet(r, s), 'it stays where it is') assert(r.place.geo)
      else local f = s.finds[hits[1].find] h.eq(f.thing.part, want.part) h.eq(f.thing.model, 'pessima') assert(f.geo) end
      local a = world.wantedAhead(w.you.pos, 5000)
      h.eq(a.name, 'Exhaust') assert(a.far:find('m'))
      for id, r in pairs(s.wrecks) do if r.wanted then s.wrecks[id] = nil for k, f in pairs(s.finds) do if f.by == id then s.finds[k] = nil end end end end
      for id, f in pairs(s.finds) do if f.wanted then s.finds[id] = nil end end
      local now = key()
      for word in before:gmatch('%S+') do assert(now:find(word, 1, true), 'as it was: ' .. word) end
    end
    world.stop()
  end
  package.loaded['beamngFishing/trip/wanted'] = nil
  assert((forms.loose or 0) + (forms.wreck or 0) >= 7, 'it came on most roads: ' .. (forms.loose or 0) .. ' loose, ' .. (forms.wreck or 0) .. ' on a car')
end

-- (seen in the game, 24 December 2026: a name used twice in world.lua, and no level had a plan any more; every test here was on the planet)
function T.aLevelIsPlannedAtOnce()
  local w = setup()
  w.planet.none = true
  scenetree = { findClassObjects = function() return {} end, findObject = function() end, findObjectById = function() end }
  spots.forget()
  local s = {}
  world.start(s, {})
  go(w, 5)
  h.eq(s.planned, getCurrentLevelIdentifier()) assert(count(s.wrecks) >= 1, 'its wrecks: ' .. count(s.wrecks))
  world.stop()
  spots.forget()
end

-- A game with a mod in it: a car of the mod stands about now and then, tried unseen the first time; one that falls over is never seen, an ordinary one stands there; and when the mod is taken out again the road goes on.
function T.carsOfMods()
  local ver, wrecks = require('beamngFishing/trip/versions'), require('beamngFishing/trip/wrecks')
  local slots = { engine = 'e', transmission = 'g', wheel_F_4 = 'w', wheel_R_4 = 'w' }
  local function tree() local c = {} for id, p in pairs(slots) do c[id] = { chosenPartName = p, path = '/' .. id .. '/' } end return { chosenPartName = 'm', path = '/', children = c } end
  local saved
  local function game(with)
    local models = {}
    for _, m in ipairs(wrecks.MODELS) do models[m.model] = { model = { Type = 'Car', Source = ver.OFFICIAL }, configs = { a = { ['Config Type'] = 'Factory', Population = 100 } } } end
    if with then models.modcar = { model = { Type = 'Car', Name = 'Modcar', Source = 'A mod' }, configs = { base = {} } } end
    ver.forget()
    ver.stock = nil
    ver.game = { version = function() return '1' end, models = function() return models end, model = function(m) return models[m] end, tree = tree, part = function() end, load = function() return saved end, save = function(t) saved = t end }
  end
  local others = wrecks.OTHERS
  wrecks.OTHERS = 0.6
  for _, falls in ipairs({ false, true }) do
    saved = nil
    game(true)
    local w = setup()
    w.planet.falls = { modcar = falls }
    local s = {}
    world.start(s, {})
    local seen, met = {}, false
    inTheDark(w)
    go(w, 260, 12, function()
      for id, m in pairs(world.dev.made()) do
        if type(m) == 'table' and m.step == 'out' then
          local v = w.vehicles[m.vid]
          if v:getJBeamFilename() == 'modcar' then met = true end
        end
      end
      for id, r in pairs(s.wrecks) do if r.model == 'modcar' then seen[id] = true end end
    end)
    assert(next(seen) or falls, 'some are planned')
    if falls then
      h.eq(met, false, 'never seen') h.eq(ver.verdict('modcar'), false)
    else assert(met, 'one is met') h.eq(ver.verdict('modcar'), true) end
    for _, m in pairs(world.dev.made()) do if type(m) == 'table' and m.vid then assert(w.vehicles[m.vid]) end end
    world.stop()
    if not falls then
      -- (the mod is taken out, the road gone on with)
      local n = count(s.wrecks)
      game(false)
      world.start(s, {})
      for id, r in pairs(s.wrecks) do assert(r.model ~= 'modcar', id) end
      assert(count(s.wrecks) <= n and count(s.wrecks) > 0, count(s.wrecks) .. ' of ' .. n)
      for _, f in pairs(s.finds) do assert(not f.by or s.wrecks[f.by], 'what lay by it is gone too') end
      go(w, 20, 10)
      world.stop()
    end
  end
  wrecks.OTHERS, wrecks.more, ver.game = others, {}, nil
  ver.forget()
end

-- What's special on the rare ones isn't known when they're planned: it's looked up while you stand, bit by bit, and kept; before one is made, at the latest.
function T.lookedUpWhileYouStand()
  local ver, wrecks = require('beamngFishing/trip/versions'), require('beamngFishing/trip/wrecks')
  local saved, reads, models = nil, 0, {}
  local parts = { a = { engine = 'e', transmission = 'g', exhaust = 'x', hood = 'h', wheel_F_4 = 'w', wheel_R_4 = 'w' }, r = { engine = 'e2', transmission = 'g2', exhaust = 'x2', hood = 'h2', wheel_F_4 = 'w', wheel_R_4 = 'w' } }
  for _, m in ipairs(wrecks.MODELS) do models[m.model] = { model = { Type = 'Car', Source = ver.OFFICIAL }, configs = { a = { ['Config Type'] = 'Factory', Population = 100, Power = 90 }, r = { ['Config Type'] = 'Rally', Population = 20, Power = 200 } } } end
  ver.forget()
  ver.stock = nil
  ver.game = { version = function() return '1' end, models = function() return models end, model = function(m) return models[m] end, load = function() return saved end, save = function(x) saved = x end,
    tree = function(_, c) reads = reads + 1 local l = {} for id, x in pairs(parts[c] or parts.a) do l[id] = { chosenPartName = x, path = '/' .. id .. '/', suitablePartNames = { parts.a[id], parts.r[id] } } end return { chosenPartName = 'm', path = '/', children = l } end,
    part = function(_, n) return { information = { value = n:find('2') and 900 or 100, name = n:find('x') and 'Rally Exhaust' or 'Thing' } } end }
  local RARE = wrecks.RARE
  wrecks.RARE = { barn = 0.9, ['end'] = 0.9, roadside = 0.9, yard = 0.9 }
  local w, spares = setup(), world.SPARES
  world.SPARES = 0
  w.planet.back = true                                   -- (a back road)
  local s = {}
  world.start(s, {})
  go(w, 40, 12)
  h.eq(reads, 0, 'nothing is read while you drive')
  local open = 0
  for _, r in pairs(s.wrecks) do if r.rare and not r.prize then open = open + 1 end end
  assert(open >= 2, 'planned, not known: ' .. open)
  go(w, 60)
  for _, r in pairs(s.wrecks) do if r.rare then assert(r.prize, r.id) if next(r.prize) then assert(r.units[r.good].cond >= wrecks.GOOD) end end end
  for _, f in pairs(s.finds) do h.eq(f.thing.better, nil) end
  assert(saved and saved.cars, 'written down')
  local n = reads
  go(w, 30) h.eq(reads, n, 'once')
  world.stop()
  world.SPARES = spares
  wrecks.RARE, ver.game = RARE, nil
  ver.forget()
end

function T.madeUnseenShownNearPutAwayFar()
  local w = setup()
  local s = {}
  world.start(s, {})
  go(w, 8)
  local most, out, bad = 0, 0, nil
  for step = 1, 140 do
    go(w, 1, step % 12 < 6 and 0 or 14, function()
      local n = 0
      for _, m in pairs(world.dev.made()) do
        if type(m) == 'table' and m.step == 'out' then
          n = n + 1
          local v = w.vehicles[m.vid]
          if not v.active then bad = 'one that is out sleeps' end
        elseif type(m) == 'table' and m.step == 'ready' and w.vehicles[m.vid].active then bad = 'one put away is awake' end
      end
      most, out = math.max(most, n), out + n
    end)
  end
  assert(not bad, bad)
  assert(out > 0, 'some were met') assert(most <= world.OUT, 'never more than ' .. world.OUT)
  for _, e in ipairs(world.dev.made().log) do
    if e.what == 'show' then assert(e.d > world.NEVER_M and (not e.seen or e.d > world.FAR_M), 'not before your eyes: ' .. e.d) end
  end
  world.stop()
  h.eq(count(w.vehicles), 0, 'every car gone with the trip') h.eq(count(w.items), 0, 'every find too') h.eq(count(profile.finds), 0)
end

return T
