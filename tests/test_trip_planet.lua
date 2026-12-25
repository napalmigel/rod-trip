-- BeamNG.Earth while it's still being made (planet.lua): whose roads the map has, where a road begins well, what sleeps when the origin moves; and what is met there: newer cars, more parts, no crowds.
require('stubs')
local planet = require('beamngFishing/trip/planet')
local wrecks = require('beamngFishing/trip/wrecks')
local finds = require('beamngFishing/trip/finds')
local world = require('beamngFishing/trip/world')
local career = require('beamngFishing/trip/career')
local atlas = require('beamngFishing/trip/atlas')
local h = require('helpers')
local T = {}

-- After a Go the game's map has the old place's roads for a while; they don't count till the new ones are in.
function T.whoseRoadsTheseAre()
  local s = {}
  h.eq(planet.known(s, 0, true), true, 'nobody said anything: what is there is right') h.eq(planet.known(s, 0, false), false, 'none at all')
  planet.learn(s, 'onClientStartMission', nil, 10, false)
  h.eq(planet.known(s, 40, false), false)
  planet.learn(s, 'onNavgraphReloaded', nil, 41, false) h.eq(planet.known(s, 41, false), false, 'an empty map is none')
  planet.learn(s, 'onNavgraphReloaded', nil, 50, true) h.eq(planet.known(s, 50, true), true)
  planet.learn(s, 'onBeamNGEarthRebased', { purpose = 'teleport' }, 60, true) h.eq(planet.known(s, 95, true), false, 'the ones of the place before')
  planet.learn(s, 'onBeamNGEarthRebased', { purpose = 'rebase' }, 96, true) h.eq(planet.known(s, 200, true), false, 'and still')
  planet.learn(s, 'onNavgraphReloaded', nil, 201, true) h.eq(planet.known(s, 201, true), true)
  -- the origin moves while you drive: for a moment they are the old origin's
  planet.learn(s, 'onBeamNGEarthRebased', { purpose = 'rebase' }, 300, true) h.eq(planet.known(s, 301, true), false)
  h.eq(planet.known(s, 300 + planet.MOVED_S + 1, true), true, 'nobody said they are new: they must be by now')
end

local function graph(list)
  local n = {}
  for _, e in ipairs(list) do
    for _, k in ipairs({ e[1], e[2] }) do n[k] = n[k] or { pos = vec3(tonumber(k:match('^(-?%d+)')), tonumber(k:match(',(-?%d+)')), 0), radius = 3.5, links = {} } end
    n[e[1]].links[e[2]] = { drivability = e[3] or 1, speedLimit = e[4] or 14 }
  end
  return n
end

-- A road begins beside a street that leads somewhere: not on the car park you stand by, nor in a yard with one way out.
function T.whereARoadBegins()
  local list = { { '0,5', '30,5', 0.4, 4 }, { '30,5', '30,60', 0.4, 4 } }               -- the car park, before your feet
  for i = 0, 11 do list[#list + 1] = { (i * 100 - 500) .. ',120', (i * 100 - 400) .. ',120' } end    -- the street
  list[#list + 1] = { '-60,-40', '-20,-40' }                                            -- a lane that hangs together with nothing
  local n = graph(list)
  local all = planet.streets(n, vec3(5, 0, 0))
  h.eq(all[1].y, 120, 'the street first') assert(all[1].score < 130) h.near(math.abs(all[1].dx), 1, 1e-6)
  assert(all[#all].score > 700, 'the car park last')
  local x, y, z, dx = planet.verge(all, function() return 0 end, function() return 99 end)
  h.near(math.abs(y - 120), 3.5 + 1.9, 1e-6, 'on its verge') h.near(math.abs(dx), 1, 1e-6)
  -- (on the right of the way it faces)
  h.eq(y < 120, dx > 0)
  -- a wall before its nose one way: it stands the other way, or farther on
  local _, _, _, d2 = planet.verge(all, function() return 0 end, function(_, _, _, vx) return vx > 0 and 10 or 99 end)
  assert(d2 < 0)
  h.eq(planet.verge(all, function() return nil end, function() return 99 end), nil, 'no room anywhere')
  -- only the car park: better than nothing
  h.eq(#planet.streets(graph({ { '0,5', '30,5', 0.4, 4 } }), vec3(5, 0, 0)), 1)
  h.eq(#planet.streets({}, vec3(5, 0, 0)), 0)
end

function T.whatTheDarkSays()
  h.eq(planet.line(1, 0), nil) h.eq(planet.line(4, 0), 'GROUND') h.eq(planet.line(4, 1), nil) h.eq(planet.line(12, 1), 'ROADS') h.eq(planet.line(999, #planet.SAYS), nil)
end

-- What sleeps can't be moved by BeamNG.Earth: it's woken for a frame, put there, and sleeps on. What it did move is left alone.
function T.sleepersComeAlong()
  local level, origin = getCurrentLevelIdentifier, 0
  getCurrentLevelIdentifier = function() return 'beamng_earth' end
  beamngEarth_api = { version = function() return 1, 14 end, has = function() return true end, ready = function() return true end, toGeo = function(x, y, z) return (x + origin) / 1e5, y / 1e5, z end,
    toGame = function(lat, lon, z) return lat * 1e5 - origin, lon * 1e5, z end }
  local function car(id, x, active)
    return { p = vec3(x, 0, 0), a = active, getId = function() return id end, getActive = function(s) return s.a end, setActive = function(s, v) s.a = v == 1 end, getPosition = function(s) return s.p end,
      setMeshAlpha = function(s, v) s.alpha = v end, setClusterPosRelRot = function(s, _, x, y, z) assert(s.a, 'awake') s.p = vec3(x, y, z) end }
  end
  local cars = { car(1, 100, false), car(2, 200, true), car(3, 300, false) }
  be = { getObjectCount = function() return 3 end, getObject = function(_, i) return cars[i + 1] end, getObjectByID = function(_, id) return cars[id] end }
  planet.note()
  origin = 15000
  cars[2].p = vec3(200 - 15000, 0, 0)                    -- (BeamNG.Earth moved the one that's awake, and one of the others)
  cars[3].p = vec3(300 - 15000, 0, 0)
  planet.carry(false)
  h.near(cars[1].p.x, 100 - 15000, 1e-6) h.eq(cars[1].a, true, 'awake for this frame') h.eq(cars[3].a, false, 'it was there already') h.eq(planet.carrying(), true)
  planet.update() h.eq(cars[1].a, true) planet.update() h.eq(cars[1].a, false, 'asleep again') h.eq(planet.carrying(), false) h.eq(cars[2].a, true)
  -- somewhere else altogether: they stay behind, unseen
  planet.note() planet.carry(true)
  h.eq(cars[1].alpha, 0) h.eq(cars[2].alpha, nil) h.near(cars[1].p.x, 100 - 15000, 1e-6)
  getCurrentLevelIdentifier, beamngEarth_api = level, nil
end

-- No tree through the bonnet, nor right before it; one beside the car, or a bush, is no matter.
function T.noTreeInTheWay()
  local function one(x, y, name) return { { x = x, y = y, name = name or 'tree_oak' } } end
  h.eq(planet.inWay(one(0, 3), 0, 0, 0, 1), true) h.eq(planet.inWay(one(0, 9), 0, 0, 0, 1), false) h.eq(planet.inWay(one(0, 9), 0, 0, 0, 1, planet.CLEAR_M), true)
  h.eq(planet.inWay(one(0, -9), 0, 0, 0, 1, 12), false, 'behind it') h.eq(planet.inWay(one(2.5, 0), 0, 0, 0, 1, 12), false) h.eq(planet.inWay(one(0, 3, 'x_generibush_n'), 0, 0, 0, 1), false)
  h.eq(planet.inWay({}, 0, 0, 0, 1), false)
end

-- A house of BeamNG.Earth gets its walls when nobody stands by it: till then no car is put near it, and nobody waits long for walls that can't come.
function T.housesWithoutWalls()
  local level, clock, now = getCurrentLevelIdentifier, os.clockhp, 1000
  getCurrentLevelIdentifier = function() return 'beamng_earth' end
  os.clockhp = function() return now end
  local walls, house = false, 2                          -- (m from you to the nearest house)
  beamngEarth_api = { version = function() return 1, 14 end, has = function() return true end, ready = function() return true end, collisionReady = function() return walls end,
    loadedBuildings = function(x, _, r) return math.abs((x or 0) - house) <= r and { { dist = 1 } } or {} end }
  planet.heard('onClientStartMission')
  h.eq(planet.ground(), false) now = now + planet.LEANS_S + 0.5 h.eq(planet.ground(), true, "you stand by it: they won't come")
  planet.heard('onClientStartMission')
  house = 50
  h.eq(planet.ground(), false) now = now + planet.LEANS_S + 0.5 h.eq(planet.ground(), false) now = now + planet.GROUND_S h.eq(planet.ground(), true)
  h.eq(planet.house(47, 0), true, 'no car there') h.eq(planet.house(20, 0), false)
  walls = true
  h.eq(planet.house(47, 0), false, 'the rays see it now') h.eq(planet.ground(), true)
  getCurrentLevelIdentifier, beamngEarth_api, os.clockhp = level, nil, clock
end

------------------------------------------------------------------------------------------
-- what is met there

local function place(i, kind) return { id = kind .. i, kind = kind, x = i * 40, y = 0, z = 0, dx = 0, dy = 1, car = true } end

-- About half of what stands by the roads is of our own days; elsewhere, and in barns, it's as it was.
function T.carsOfOurOwnDays()
  for side = 1, 2 do
    local young, n = 0, 0
    for seed = 1, 600 do
      local rec = wrecks.make(seed, place(seed, 'roadside'), 'beamng_earth', nil, { side = side, plain = true })
      n = n + 1
      if rec.year >= wrecks.SINCE then young = young + 1 end
    end
    assert(young / n > 0.43 and young / n < 0.62, 'side ' .. side .. ': ' .. young / n)
  end
  local old = 0
  for seed = 1, 300 do old = old + (wrecks.make(seed, place(seed, 'roadside'), 'utah', nil, { plain = true }).year >= wrecks.SINCE and 1 or 0) end
  assert(old / 300 < 0.3, 'Utah: ' .. old / 300)
  h.eq(wrecks.side(-91.8), 1) h.eq(wrecks.side(-58), 1) h.eq(wrecks.side(6.1), 2) h.eq(wrecks.side(139), 2) h.eq(wrecks.side(-6.2), 2) h.eq(wrecks.side(174), 2)
  h.eq(wrecks.often('beamng_earth', 'dead', 2).autobello, 4) h.eq(wrecks.often('beamng_earth', 'dead', 2).pickup, 0, 'no American pickups in France')
end

-- One thing in two is a part or a tool; as many things as before.
function T.partsRatherThanMugs()
  for _, kind in ipairs({ 'station', 'yard', 'barn' }) do
    local function count(level)
      local part, all = 0, 0
      for seed = 1, 500 do
        for _, t in ipairs(finds.roll(kind, wrecks.dice(seed, 's:' .. kind), nil, 1, function() return 'covet' end, { seed = seed, key = 's', kind = kind, level = level })) do
          all = all + 1
          if t.kind == 'part' or ({ carbattery = 1, jack = 1, tyrepump = 1, unbolter = 1, stitcher = 1, kit = 1, gasket = 1, debender = 1 })[t.id or ''] then part = part + 1 end
        end
      end
      return part / all, all
    end
    local there, n = count('beamng_earth')
    local here, m = count('utah')
    assert(there > 0.47 and there < 0.75, kind .. ': ' .. there) assert(there >= here - 0.03, kind) h.near(n, m, 60, 'as many as before')
  end
end

-- A town is full of sheds: there are no more things in it than one can look at.
function T.noCrowds()
  local list, there = {}, {}
  for i = 1, 60 do list[i] = { id = 'f' .. i, x = (i % 10) * 20, y = math.floor(i / 10) * 20 } end
  list[61] = { id = 'by', x = 50, y = 50, by = 'w1' } list[62] = { id = 'heart', x = 51, y = 50, field = 'x' }
  local out = world.thin(list, there)
  local kept = {}
  for _, f in ipairs(out) do
    kept[f.id] = true
    local n = 0
    for _, g in ipairs(out) do if g ~= f and not g.by and not g.field and (g.x - f.x) ^ 2 + (g.y - f.y) ^ 2 < 250 ^ 2 then n = n + 1 end end
    assert(f.by or f.field or n < world.CROWD[2][2], n .. " of " .. #out)
  end
  assert(kept.by and kept.heart, 'what belongs to something stays') assert(#out >= 5 and #out <= 18, tostring(#out))
  -- (and beside what is there already)
  h.eq(#world.thin({ { id = 'a', x = 10, y = 0 }, { id = 'b', x = 900, y = 0 } }, out), 1)
end

-- The first car is a step kinder there: less worn, more petrol; still an old one.
function T.aKinderFirstCar()
  for _, hard in ipairs({ 'easy', 'fair', 'hard' }) do
    local a, b = career.firstCar(career.choice(hard), career.dice(7)), career.firstCar(career.choice(hard), career.dice(7), nil, true)
    h.eq(a.model, b.model) assert(b.engine.km < a.engine.km and b.engine.km == b.km and b.fluids.fuel > a.fluids.fuel and b.looks > a.looks and b.units.radiator.cond > a.units.radiator.cond, hard)
    assert(b.km >= 80000 and a.km <= 330000 and career.KINDER[hard].dent < career.DENT[hard])
  end
end

-- Going on with a road saved without your own latitude: by the car you sat in, or the last one; if nobody knows where that is, where the planet put you.
function T.byTheCarThen()
  local s = { last = 'b', mine = { a = { id = 'a', at = { x = 1, lat = 45 } }, b = { id = 'b', at = { x = 2, lat = 46 } }, c = { id = 'c', at = { x = 3 } } } }
  h.eq(career.backTo(s, { x = 0, car = 'a' }).id, 'a') h.eq(career.backTo(s, { x = 0 }).id, 'b') h.eq(career.backTo(s, { x = 0, car = 'c' }).id, 'b')
  h.eq(career.backTo({ mine = { c = s.mine.c }, last = 'c' }, { x = 0 }), nil)
end

-- Whatever lies about is a thing this game has (gear that isn't there is left out by itself; a bait wasn't).
function T.everyThingIsReal()
  local gear = require('beamngFishing/gear')
  for name, t in pairs(finds.THINGS) do if t.bait then assert(gear.bait(t.bait), name .. ': no such bait') end end
  for kind, l in pairs(finds.TABLES) do for name in pairs(l) do assert(finds.THINGS[name], kind .. ': ' .. name) end end
  for kind, l in pairs(finds.EARTH_MORE) do for name in pairs(l) do assert(finds.THINGS[name], kind .. ': ' .. name) end end
end

-- Its petrol stations and its posts for electric cars are two things; each station has its own name and its own luck with the power.
function T.pumpsAndPosts()
  local at = { p1 = vec3(1, 2, 3), p2 = vec3(4, 5, 6), e1 = vec3(7, 8, 9) }
  local had = scenetree
  scenetree = { findObject = function(n) return at[n] and { getPosition = function() return at[n] end } or nil end }
  gameplay_rawPois = { getRawPoiListByLevel = function(l)
    h.eq(l, 'beamng_earth')
    return { { id = 'spawn', data = { type = 'spawnPoint' } }, { id = 's1', data = { type = 'gasStation', facility = { name = 'GULF OIL', energyTypes = { 'gasoline', 'diesel' }, pumps = { { 'p1', 'i1' }, { 'p2', 'i2' }, { 'gone', 'i3' } } } } },
      { id = 's2', data = { type = 'gasStation', facility = { name = 'EZO', energyTypes = { 'electricEnergy' }, pumps = { { 'e1', 'i4' } } } } }, { id = 'odd' } }
  end }
  local p, e = atlas.pumps(), atlas.pumps(true)
  h.eq(#p, 2) h.eq(p[1].name, 'Gulf Oil') h.eq(p[1].key, 's1') h.eq(p[2].x, 4)
  h.eq(#e, 1) h.eq(e[1].name, 'EZO') h.eq(e[1].key, 's2')
  gameplay_rawPois, scenetree = nil, had
  h.eq(#atlas.pumps(), 0)
end

function T.aShopsName()
  h.eq(atlas.plain('EWEN MACRAE WEST END GARAGE LTD'), 'Ewen Macrae West End Garage Ltd') h.eq(atlas.plain('Portree Filling Station'), 'Portree Filling Station') h.eq(atlas.plain('BP'), 'BP')
  h.eq(atlas.plain(''), 'Gas station') h.eq(atlas.plain(nil), 'Gas station')
end

return T
