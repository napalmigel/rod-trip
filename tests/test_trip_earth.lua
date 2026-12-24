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
      n['r' .. i] = { pos = vec3(i * 90 - shift, 0, 0), radius = 4, links = { ['r' .. (i + 1)] = { drivability = 1 } } }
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
  local cx = { rain = function() return 0 end, tell = function() end, sfx = { loop = function() end, call = function() end }, earth = function() return A end, water = { surfaceAt = function() return nil end, scan = function() end }, on = function() end, emit = function(...) planet.events = planet.events or {} table.insert(planet.events, { ... }) end,
    area = function() return nil end, clock = function() return 10 end, trip = function() return { seed = 11 } end, P = function() return pr end, player = function() return you end,
    cars = { spawn = function(rec)
      nextId = nextId + 1
      local id, p = nextId, vec3(rec.at.x, rec.at.y, rec.at.z)
      vehicles[id] = { active = true, getId = function() return id end, getJBeamFilename = function() return rec.model end, getActive = function(s) return s.active end,
        getSpawnWorldOOBB = function() return { getCenter = function() return p end, getHalfExtents = function() return vec3(0.9, 2.2, 0.7) end, getAxis = function(_, a) return a == 0 and vec3(1, 0, 0) or a == 1 and vec3(0, 1, 0) or vec3(0, 0, 1) end } end, getPosition = function() return p end, setActive = function(s, v) s.active = v == 1 end, setMeshAlpha = function(s, a) s.alpha = a end,
        queueLuaCommand = function() end, getNodeCount = function() return 12 end, getNodePosition = function(_, i) return vec3(i % 3 - 1, i / 4 - 1.5, 1.2) end, getDirectionVector = function() return vec3(0, 1, 0) end, getDirectionVectorUp = function() return vec3(0, 0, 1) end, move = function(d) p = p + d end,
        setClusterPosRelRot = function(s, _, x, y, z) assert(s.active, 'only one that is awake can be moved') p = vec3(x, y, z) end, applyClusterVelocityScaleAdd = function() end }
      rec.vid = id
      return id
    end, remove = function(rec) vehicles[rec.vid] = nil rec.vid = nil end, configOf = function() return { partsTree = {} } end, busy = function() return false end, read = function(id, fn) planet.read = (planet.read or 0) + 1 fn(nil) end },
    items = { all = function() return listed end, canSpawn = function() return true end, carried = function() return nil end, get = function(id) return listed[id] end, kindOf = function(rec) return rec.id end,
      spawn = function(kind, data, p) nextId = nextId + 1 listed[nextId] = { kind = kind, data = data, p = p } return nextId end, remove = function(id) listed[id] = nil end,
      frame = function(id) return { centre = listed[id].p } end } }
  world.setup(cx)
  return { planet = planet, api = A, you = you, vehicles = vehicles, items = listed, p = pr }
end

local function go(w, secs, v, each)
  for _ = 1, secs * 10 do
    w.you.pos = w.you.pos + vec3((v or 0) * 0.1, 0, 0)
    world.update(0.1, w.you)
    if each then each() end
  end
end

local function count(t) local n = 0 for _ in pairs(t) do n = n + 1 end return n end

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

-- With the map's own Go you're somewhere else: what stood round you there isn't here, and waits there for you.
function T.goneSomewhereElse()
  local w = setup()
  local s = {}
  world.start(s, {})
  go(w, 90, 10)
  assert(count(world.dev.made()) > 1 and count(w.vehicles) > 0, 'some are made')
  local wrecks, finds = count(s.wrecks), count(s.finds)
  local id, rec = next(s.wrecks)
  local geo = { rec.place.geo[1], rec.place.geo[2] }
  ORIGIN = { 41.5, -121 }
  world.onBeamNGEarthRebased({ purpose = 'teleport' })
  h.eq(count(w.vehicles), 0, 'none of them stands round you here') h.eq(count(w.items), 0)
  world.onBeamNGEarthTeleported()
  h.eq(count(s.wrecks), wrecks) h.eq(count(s.finds), finds) h.near(rec.place.geo[1], geo[1], 1e-9) h.near(rec.place.geo[2], geo[2], 1e-9)
  assert(math.abs(rec.place.x) > 20000, 'they are far off now')
  for _, f in pairs(s.finds) do h.eq(f.out, nil) end
  ORIGIN = { 41, -122 }
  world.onBeamNGEarthRebased({ purpose = 'teleport' }) world.onBeamNGEarthTeleported()
  go(w, 30)
  assert(count(w.vehicles) > 0, 'and there again when you come back')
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
  go(w, 260, 14)                                       -- (3.6 km down the road)
  local makes, trades = 0, 0
  for _, e in ipairs(world.dev.made().log) do if e.what == 'make' then makes = makes + 1 elseif e.what == 'trade' or e.what == 'ahead' then trades = trades + 1 end end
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
  world.start(s, {})
  go(w, 90, 10)
  local empty = w.you.pos.x + 60
  -- (from here on none stands by the road by itself)
  local came
  go(w, 170, 14, function()
    for id, r in pairs(s.wrecks) do if r.place.x > empty and not came and not world.dev.made()[id] then s.wrecks[id] = nil end end
    if not came then for _, e in ipairs(world.dev.made().log) do if e.what == 'ahead' then came = { id = e.id, x = w.you.pos.x, m = e.d } end end end
  end)
  assert(came, 'one came: ' .. tostring(world.dev.made().pace) .. ', ' .. math.floor(world.dev.made().dry) .. ' m without')
  assert(came.m >= world.AHEAD[1] and came.m <= world.AHEAD[2] and came.x > empty)
  local p = s.wrecks[came.id].place
  assert(p.x > came.x and math.abs(p.y) < 9, 'by the road, before you')
  world.stop()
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
