-- core.lua's fishing events end to end against the stubs, on a pretend BeamNG.Earth: the phone's page begins them, they
-- are held at the waters of a small table (a marina found for one), saved places come and go on the map, the GPS and a
-- booked trip, checking in at the stand, a contest won and paid, a tag, the bites there; then a level without Earth.
local stubs = require('stubs')
local h = require('helpers')
local events = require('beamngFishing/events')

local K = 111200                                        -- (m a degree here, on both axes: near enough for the test)
stubs.groundAt = function() return 0 end
local nodes = {}
local function road(name, x, y)                         -- (a kilometre of road, along x, through a place)
  for i = -10, 10 do nodes[name .. i] = { pos = vec3(x + i * 50, y, 0), radius = 4, normal = vec3(0, 0, 1), links = {} } end
  for i = -10, 9 do
    local e = { drivability = 1 }
    nodes[name .. i].links[name .. (i + 1)], nodes[name .. (i + 1)].links[name .. i] = e, e
  end
end
road('home', 0, 0)
map = {
  getMap = function() return { nodes = nodes } end,
  findClosestRoad = function(p, lim)
    local best, a, b
    for name, i in pairs(nodes) do
      local d = math.abs(i.pos.y - p.y)
      local x = i.pos.x - p.x
      if d <= (lim or 200) and x <= 0 and x > -50 and next(i.links) and (not best or d < best) then
        local base, k = name:match('^(%a+)(%-?%d+)$')
        if nodes[base .. (k + 1)] then best, a, b = d, name, base .. (k + 1) end
      end
    end
    return a, b, best
  end,
}

-- the waters: one in each ring, each by itself (0.0001 degrees; the file runs from the south)
local WATERS = table.concat({
  '500000\t103000\tl\t1\tEast Lake Marina\tEastham', '500000\t115000\tl\t1\tFar Lake\tFarley',
  '505000\t100000\tr\t0\tTest River\tUpton', '508000\t100000\ts\t1\tNorth Pier\t', '514000\t100000\tl\t0\tHigh Lake\tHill',
}, '\n') .. '\n'
local realReadFile = readFile
function readFile(path) return path:find('waters.tsv', 1, true) and WATERS or (realReadFile and realReadFile(path)) end

local pins, pinId, writes = {}, 40, 0                   -- (BeamNG.Earth's saved places: two of the player's)
pins[1], pins[2] = { id = 3, name = 'Home', lat = 1, lon = 2 }, { id = 9, name = 'Fishing: mine', lat = 3, lon = 4 }
beamngEarth_settings = {
  uiPlaces = function() return { ok = true, places = pins } end,
  uiPlaceAdd = function(name, at)
    local lat, lon = at:match('^(%-?[%d.]+), (%-?[%d.]+)$')
    pinId, writes = pinId + 1, writes + 1
    pins[#pins + 1] = { id = pinId, name = name, lat = tonumber(lat), lon = tonumber(lon) }
    return { ok = true, places = pins }
  end,
  uiPlaceDelete = function(id)
    writes = writes + 1
    for i, q in ipairs(pins) do if q.id == id then table.remove(pins, i) break end end
    return { ok = true, places = pins }
  end,
}
local calls = {}
beamngEarth_api = {
  version = function() return 1 end,
  addonOptions = function() return {} end,
  has = function() return true end,
  rebasing = function() return false end,
  ready = function() return true end,
  inWorld = function() return true end,
  connected = function() return true end,
  toGeo = function(x, y, z) return 50 + y / K, 10 + x / K, z end,
  toGame = function(lat, lon, hh) return (lon - 10) * K, (lat - 50) * K, hh or 0 end,
  place = function() return { place = 'Testville' } end,
  weather = function() return { rain = 0 } end,
  places = function(lat, lon, opts, cb)
    calls.places = (calls.places or 0) + 1
    local list = {}
    if math.abs(lat - 50.5) < 0.01 then list[1] = { name = 'Upton Marina', category = 'marina', lat = 50.503, lon = 10.002 } end
    cb({ places = list })
    return 1
  end,
  buildings = function(_, _, _, cb) cb({ buildings = {} }) return 2 end,
  gpsSet = function(lat, lon, name) calls.gps = { lat, lon, name } return true end,
  teleport = function(lat, lon, name) calls.teleport = { lat, lon, name } return true end,
}
getCurrentLevelIdentifier = function() return 'beamng_earth' end

local core = require('beamngFishing/core')
core.onExtensionLoaded()
core.setOption('road', false)                          -- (the events by themselves)
h.goalsMet(select(3, core.state()))
core.onClientStartMission()
stubs.player.pos = vec3(0, 0, 0)
local T = {}

local function run(seconds, dt)
  dt = dt or 1 / 30
  for _ = 1, math.floor(seconds / dt) do
    core.onUpdate(dt, dt)
    core.onPreRender(dt)
  end
end
local function P() return select(3, core.state()) end
local function view() core.requestProfile() return stubs.ui.BeamNGFishingProfile end
local function near() local out = {} for _, e in ipairs(P().events.list) do if not e.world then out[#out + 1] = e end end return out end
local function go(e) stubs.player.pos = vec3((e.lon - 10) * K, (e.lat - 50) * K, 0) end
local function mine()                                   -- (the events' places on the map)
  local n = 0
  for _, q in ipairs(pins) do if q.id > 40 then n = n + 1 end end
  return n
end

function T.a_theyBeginWithTheFirstLook()
  run(2)
  h.eq(#P().events.list, 0, 'none before the page was ever opened')
  h.eq(writes, 0, 'and nothing on the map')
  core.phoneOpened(true)
  core.uiEvents()
  local v = view().phone.events
  h.eq(v.on, true, 'on')
  h.eq(#near(), 5, 'one at each water, in its ring')
  h.eq(#P().events.list, 8, 'and three round the world')
  assert(v.list[1].km < v.list[8].km, 'the nearest first')
  run(12)                                               -- (the venues asked, one a second)
  local moved
  for _, e in ipairs(near()) do
    assert(e.venue ~= nil, 'each venue settled: ' .. e.place)
    if e.venue then moved = e end
  end
  h.eq(moved and moved.venue, 'Upton Marina', 'the marina there')
  h.near(moved.lat, 50.503, 1e-9, 'and it is held at it')
  h.eq(mine(), 8, 'all of them on the map')
  assert(pins[3].name:find('Fishing: ', 1, true) == 1, 'by name')
end

function T.b_theMapsSwitch()
  core.uiEventMap(false)
  h.eq(#pins, 2, 'off: ours gone, the player\'s two left')
  h.eq(pins[2].name, 'Fishing: mine', 'also the one named like ours')
  core.uiEventMap(true)
  h.eq(mine(), 8, 'on again')
  local gone = table.remove(pins, 3)                    -- (one deleted by hand on the map)
  core.uiEventMap(false)
  h.eq(#pins, 2, 'the rest taken out')
  core.uiEventMap(true)
  assert(mine() >= 7, 'and back: ' .. gone.name)
  local before = writes
  run(5)
  h.eq(writes, before, 'nothing written while nothing changes')
end

function T.c_theWayThere()
  local e = near()[1]
  core.uiEventGps(e.id)
  h.eq(calls.gps[3], e.place, 'the GPS set')
  local w
  for _, v in ipairs(P().events.list) do if v.world then w = v end end
  core.uiEventTravel(w.id)
  h.eq(view().phone.events.trip, w.id, 'a trip booked')
  run(2)
  h.eq(calls.teleport, nil, 'not on foot')
  core.uiEventTravel(w.id)
  h.eq(view().phone.events.trip, nil, 'called off')
  core.uiEventTravel(w.id)
  stubs.player.jbeam = 'pickup'
  run(1.5)
  h.eq(calls.teleport and calls.teleport[3], w.place, 'in the car: off')
  stubs.player.jbeam = 'unicycle'
end

function T.d_aContest()
  local p = P()
  -- one of ours made a derby (which are contests is drawn)
  local e = near()[1]
  e.type, e.species, e.tags, e.prize, e.kind = 'derby', 'perch', nil, nil, 'lake'
  e.prizes, e.fee = events.purse(e)
  p.money = 1000
  core.uiEventJoin(e.id)
  assert(stubs.ui.BeamNGFishingProfile.error:find('Too far: check in at the event', 1, true), 'not from here')
  h.eq(p.money, 1000, 'nothing paid')
  local x, y = (e.lon - 10) * K, (e.lat - 50) * K
  road('venue', x, y + 12)
  go(e)
  run(2.5)
  h.eq(core.events.atId, e.id, 'there')
  h.eq(core.events.effect({ lat = e.lat, lon = e.lon }).share.perch, events.TYPES.derby.share, 'perch in its water')
  h.eq(core.events.effect({ lat = 50, lon = 10 }), nil, 'not at home')
  h.eq(stubs.visible('umbrella'), 1, 'its stand by the road')
  h.eq(view().phone.events.list[1].join, true, 'the phone can check you in')
  core.uiEventJoin(e.id)
  assert(stubs.ui.BeamNGFishingProfile.error:find('No water here yet', 1, true), 'its lake not in the world: no entry taken')
  h.eq(p.money, 1000, 'nothing paid')
  stubs.waterBlock('pond', vec3(0, -500, 0), vec3(40, 40, 20))
  core.uiEventJoin(e.id)
  h.eq(p.money, 1000 - e.fee, 'the entry paid')
  run(1.5)
  local c = stubs.ui.BeamNGFishingHud.contest
  assert(c and c.left:find('^19:5') and c.of == 10, 'the time and the field on the HUD: ' .. tostring(c and c.left))
  core.events.caught({ id = 'pike', name = 'Pike', kg = 9 }, { lat = e.lat, lon = e.lon })
  h.eq(#e.heat.mine, 0, 'a pike is no perch')
  core.events.caught({ id = 'perch', name = 'Perch', kg = 2.9 }, { lat = 50, lon = 10 })
  h.eq(#e.heat.mine, 0, 'nor does one from elsewhere count')
  core.events.caught({ id = 'perch', name = 'Perch', kg = 2.9 }, { lat = e.lat, lon = e.lon })
  h.eq(#e.heat.mine, 1, 'this one does')
  p.goals.done.podium = nil                             -- (the goal it meets, said after the result, not over it)
  local money = p.money
  run(events.HEAT_S - 30, 0.5)
  for _ = 1, 80 do if e.heat then run(0.5, 0.5) end end
  assert(e.done and not e.heat, 'over after twenty minutes')
  run(0.5)
  local g = stubs.ui.BeamNGFishingHud.goal
  assert(g and g.title == '1st of 10' and g.tag:find('finished', 1, true), 'how it ended: ' .. tostring(g and g.title))
  run(3.5)
  g = stubs.ui.BeamNGFishingHud.goal
  assert(g and not g.tag, 'then the goal it met: ' .. tostring(g and g.title))
  run(7)
  h.eq(stubs.ui.BeamNGFishingHud.goal, nil, 'then nothing')
  p.money = money + e.done.prize
  h.eq(e.done.place, 1, 'a record perch wins')
  h.eq(p.money, 1000 - e.fee + e.prizes[1], 'and is paid')
  h.eq(#p.events.results, 1, 'kept')
  h.eq(view().phone.events.results[1].place, '1st', 'and shown')
  core.uiEventJoin(e.id)
  assert(stubs.ui.BeamNGFishingProfile.error:find('Already fished', 1, true), 'once each')
end

function T.e_checkInAtTheStand()
  local e = near()[2]
  e.type, e.species, e.tags, e.prize, e.done = 'count', 'roach', nil, nil, nil
  e.prizes, e.fee = events.purse(e)
  P().money = 500
  h.eq(core.events.take({ id = 'm1' }), false, 'a market: its own screen')
  h.eq(core.events.take(e.site), false, 'too far from it')
  go(e)
  run(1.2)
  -- come by a trip: the car stands on the very spot, its roads not loaded
  local car = vec3(stubs.player.pos.x + 1, stubs.player.pos.y, 0)
  be.getObjectCount = function() return 1 end
  be.getObject = function() return { getPosition = function() return car end } end
  local stalls = select(2, core._market())
  run(4)
  h.eq(stalls.stallOf(e.site), nil, 'no stand yet: a road may still load')
  run(12)
  local st = stalls.stallOf(e.site)
  assert(st, 'no road at all: the stand by the place')
  assert((st.pos - car):length() >= stalls.CLEAR_M, 'clear of the car')
  be.getObjectCount, be.getObject = nil, nil
  h.eq(core.events.take(e.site), true, 'E at its stand')
  h.eq(P().money, 500 - e.fee, 'paid')
  h.eq(core.events.take(e.site), false, 'then it buys your fish')
  e.heat = nil
end

function T.f_aTag()
  local e = near()[3]
  e.type, e.species, e.prize, e.tags, e.done = 'tagged', 'roach', 150, 2, nil
  P().money = 0
  local random = math.random
  math.random = function(...) return select('#', ...) > 0 and random(...) or 0 end
  core.events.caught({ id = 'roach', name = 'Roach', kg = 0.2 }, { lat = e.lat, lon = e.lon })
  math.random = random
  h.eq(P().money, 150, 'paid for the tag')
  h.eq(e.tags, 1, 'one left')
  assert(core._hud().goal and core._hud().goal.tag == 'Tag prize', 'and said')
end

function T.g_theyEnd()
  local p = P()
  local e = near()[4]
  e.stop = os.time() - 5
  local id = e.id
  run(2)
  h.eq(events.find(p.events, id), nil, 'gone')
  h.eq(p.events.pins[id], nil, 'and off the map')
  h.eq(mine(), #p.events.list, 'the map and the list agree')
  core.phoneOpened(false)
end

function T.h_withoutEarth()
  local p = P()
  beamngEarth_api, beamngEarth_settings = nil, nil
  getCurrentLevelIdentifier = function() return 'test_level' end
  core.onClientStartMission()
  p.events.list, p.events.pins = {}, {}
  stubs.player.pos = vec3(0, 0, 0)
  core.phoneOpened(true)
  core.uiEvents()
  local v = view().phone.events
  h.eq(#v.list, 2, 'a contest and a clean-up, anywhere on the level')
  h.eq(v.onMap, false, 'no map to put them on')
  h.eq(v.list[1].where, 'On this map', 'where')
  p.money = 1000
  local e = p.events.list[1]
  core.uiEventJoin(e.id)
  h.eq(p.money, 1000 - e.fee, 'checked in')
  core.uiEventGps(e.id)
  assert(stubs.ui.BeamNGFishingProfile.error:find('GPS works only on BeamNG.Earth', 1, true), 'no GPS here')
  core.phoneOpened(false)
  readFile = realReadFile
end

return T
