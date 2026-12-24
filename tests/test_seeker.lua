-- The sense for a wanted part, the game's side (trip/seeker.lua) against stand-ins: the dial's word, the ticks and their silences, a light at the part and none left
-- behind, the word on its card.
local stubs = require('stubs')
local h = require('helpers')
getmetatable(vec3()).__div = getmetatable(vec3()).__div or function(a, b) return vec3(a.x / b, a.y / b, a.z / b) end
local seeker, sense, hands = require('beamngFishing/trip/seeker'), require('beamngFishing/trip/sense'), require('beamngFishing/hands')
local T = {}

local create = createObject
function createObject(class)
  local o = create(class)
  function o:setPosition(p) self.pos = vec3(p) end
  function o:postApply() end
  return o
end
local function lights() local n, one = 0, nil for _, o in pairs(stubs.objects) do if o.class == 'PointLight' then n, one = n + 1, o end end return n, one end

local want = { model = 'pessima', place = 'exhaust', part = 'pessima_exhaust_ss', name = 'SS Exhaust', carName = 'Ibishu Pessima' }
local near, asked, st, ticks, sparks, now, ears = {}, 0, {}, 0, 0, 0, {}
local loud, busy, menu, cover, carrying = true, false, false, nil, nil
local seen, spots, unit = {}, {}, 'exhaust'
local pl = { walking = true, pos = vec3(0, 0, 0), speed = 0 }
local thing = { kind = 'part', data = { half = { 0.5, 0.2, 0.1 } } }
local at = vec3(0, 100, 0)
beamngFishing_core = { sight = { blocked = function() return cover ~= nil, cover end } }
local areas = { robot = { busy = function() return busy end },
  world = { partsNear = function(p, r)
    asked = asked + 1
    local out = {}
    for _, e in ipairs(near) do
      local d = (at - p):length()
      if d <= r then out[#out + 1] = { x = at.x, y = at.y, z = at.z, m = d, unit = unit, part = want.part, want = want, item = e.item, car = e.car, find = 'f1' } end
    end
    return out
  end } }
seeker.setup({ st = function() return st end, player = function() return pl end, menuOpen = function() return menu end, hands = hands, area = function(n) return areas[n] end,
  items = { get = function(id) return id == 7 and thing or nil end, frame = function(id) return id == 7 and { centre = vec3(at) } or nil end, carried = function() return carrying end },
  sfx = { play = function(n) h.eq(n, 'robotTick') ticks = ticks + 1 end }, motes = { steady = function(key, kind, pos) seen[kind] = (seen[kind] or 0) + 1 spots[key] = vec3(pos) if kind == 'want' then sparks = sparks + 1 end end }, clock = function() return now end, rand = function() return 0.5 end,
  on = function(e, fn) ears[e] = fn end, detector = function() return loud end })

local function play(s)
  local n = ticks
  for _ = 1, s * 20 do now = now + 0.05 seeker.update(0.05, pl) hands.draw({}, {}, 0.05) end
  return ticks - n
end
local function dial() return stubs.ui.BeamNGFishingSense end
local function card(s) seeker.hud(s) return s end

function T.a_nothingWanted()
  seeker.start()
  h.eq(play(5), 0) h.eq(dial(), nil, 'not a word') assert(asked <= 11, 'twice a second at most: ' .. asked) h.eq(lights(), 0)
end

function T.b_fromFar()
  near = { {} }                                         -- (planned, not in the world yet)
  local n = play(10)
  assert(n >= 5 and n < 20, n)
  local d = dial()
  assert(math.abs(d.mid) < d.half and d.half > 15 and d.near < 0.5, 'roughly ahead') h.eq(d.off, nil) h.eq(d.quiet, nil) h.eq(lights(), 0)
  busy = true h.eq(play(5), 0, 'shut down: silent') busy = false
  menu = true h.eq(play(5), 0, 'a screen up') menu = false
  st.phase = 'hooked' h.eq(play(5), 0, 'a fish on') st.phase = 'off'
  loud = false h.eq(play(5), 0, 'the setting') h.eq(dial().quiet, true, 'seen all the same') loud = true
  assert(play(5) > 0) play(60)
  h.eq(play(20), 0, 'after a minute only seen') assert(dial().half, 'the dial goes on')
  at = vec3(0, 200, 0) play(1)
  h.eq(dial().off, true, 'out of reach')
end

function T.c_near()
  near, at = { { item = 7 } }, vec3(0, 9, 0.3)
  play(1)
  local n, o = lights()
  h.eq(n, 1) assert(o.pos.z > 0.3 and (o.pos - at):length() < 0.7, 'over it') assert(o.intensity > 0 and o.intensity <= seeker.BRIGHT[1]) assert(sparks > 0)
  cover, sparks = 'covet_hood', 0
  play(1)
  h.eq(lights(), 1, 'in a boot: it shines there') local _, l = lights() h.near((l.pos - at):length(), 0, 1e-6) h.eq(l.fields.castShadows, '1', 'and only the gaps let it out') play(0.5)
  sparks = 0 play(1) h.eq(sparks, 0, 'and no sparks through the lid')
  cover = 'wall' play(1)
  h.eq(lights(), 0, 'not through a wall')
  cover = nil play(1) h.eq(lights(), 1)
  st.lookItem = 7
  h.eq(card({ target = { name = 'Exhaust' } }).target.wanted, 'Wanted for your Ibishu Pessima')
  st.lookItem = 8
  h.eq(card({ target = { name = 'Mug' } }).target.wanted, nil)
  st.lookItem = nil
  -- found: off the list, and nothing is left of it
  near = {}
  ears.wanted({})
  play(0.2)
  h.eq(lights(), 0) h.eq(dial().off, true)
end

-- One still in a car: the light sits where that unit is, and gets out where a car has gaps; the card says what's wanted in there.
function T.ca_inACar()
  local places, lids, parts = require('beamngFishing/places'), require('beamngFishing/trip/lids'), require('beamngFishing/trip/parts')
  local zones, frame, state, measure, find = places.zones, places.frame, lids.state, parts.measure, be.getObjectByID
  local lid = 'shut'
  local car = { getId = function() return 9 end, getPosition = function() return vec3(at) end,
    getSpawnWorldOOBB = function() return { getHalfExtents = function() return vec3(0.9, 2.1, 0.7) end } end }
  be.getObjectByID = function(_, id) return id == 9 and car or nil end
  places.zones = function() return {} end
  places.frame = function() return { o = vec3(at), x = vec3(1, 0, 0), y = vec3(0, 1, 0), z = vec3(0, 0, 1) } end
  lids.state = function(_, which) return which == 'bonnet' and lid or nil end
  local without
  parts.measure = function(_, u, w)
    if u.id == 'engine' then without = w end
    return ({ engine = { at = { 0, -1.4, 0.5 }, half = { 0.4, 0.4, 0.3 } }, exhaust = { at = { 0, 0.3, 0.3 }, half = { 0.3, 1.9, 0.1 } }, bonnet = { at = { 0, -1.45, 0.8 }, half = { 0.7, 0.6, 0.1 } } })[u.id]
  end
  extensions = { core_vehicle_manager = { getVehicleData = function() return { vdata = {} } end } }
  areas.workshop = { dev = { aimed = function() end, list = function()
    return { engine = { id = 'engine', part = 'e', path = '/e/' }, exhaust = { id = 'exhaust', part = 'x', path = '/e/x/' }, bonnet = { id = 'bonnet', part = 'b', path = '/b/' } }
  end } }
  near, at, unit, cover, seen, spots = { { car = 9 } }, vec3(0, 4, 0), 'engine', 'pessima_hood', {}, {}
  play(1)
  h.eq(without['/e/x/'], true, 'its exhaust is a thing of its own')
  local n, l = lights()
  h.eq(n, 1) assert(l.pos.z > 0.8 and l.pos.y < 3, 'on top of it, under the bonnet') h.eq(l.fields.castShadows, '1')
  assert(seen.wantGap > 0) h.eq(seen.wantHalo, nil) h.eq(seen.want, nil)
  for _, p in pairs(spots) do assert(math.abs(p.x) <= 0.7 and p.y < 4 - 0.8 and p.z > 0.6, 'round the bonnet') end
  lid, cover, seen = 'open', nil, {}
  play(1)
  assert(seen.wantHalo > 0 and seen.want > 0, 'open: all of it') h.eq(seen.wantGap, nil)
  core_camera.getForward = function() return (vec3(0, 2.6, 0.5) - core_camera.getPosition()):normalized() end
  h.eq(card({}).target.name, want.name, 'your eyes on it') h.eq(card({}).target.wanted, 'Wanted for your Ibishu Pessima')
  h.eq(card({ target = { name = 'Bonnet' } }).target.wanted, 'Wanted: SS Exhaust, for your Ibishu Pessima', 'in there')
  h.eq(card({ target = { name = 'Engine' } }).target.wanted, 'Wanted for your Ibishu Pessima')
  core_camera.getForward = function() return vec3(0, 1, 0) end
  h.eq(card({ target = { name = 'Bonnet' } }).target.wanted, nil, 'you look past it')
  unit, cover, seen, spots, lid = 'exhaust', 'pessima_body', {}, {}, 'shut'
  play(1)
  assert(seen.wantGap > 0) for k, p in pairs(spots) do assert(p.z < 0.2 and math.abs(p.x) < 0.8, 'under its sills') end
  -- a small one, in the engine bay: the light sits where it sits; the gun says when it's on it, and when it's on what holds it
  local smalls = require('beamngFishing/trip/smalls')
  local get, at_ = smalls.get, smalls.spots
  smalls.get = function(id, p) return id == 9 and p == 'ecu' and { id = 'ecu' } or nil end
  smalls.spots = function() return { { 0.4, -1.2, 0.7 } } end
  near, unit, cover, seen, spots, lid = { { car = 9 } }, nil, 'pessima_hood', {}, {}, 'shut'
  local ask = areas.world.partsNear
  areas.world.partsNear = function(...)
    local l = ask(...)
    for _, x in ipairs(l) do x.unit, x.piece, x.want = nil, 'ecu', { name = 'Race ECU', carName = 'Ibishu Pessima', piece = true, place = 'ecu', part = 'e' } end
    return l
  end
  play(1)
  assert(seen.wantGap > 0, 'out of the bonnet\'s gaps')
  lid, cover, seen, spots = 'open', nil, {}, {}
  play(1)
  assert(seen.wantHalo) for _, p in pairs(spots) do h.near((p - vec3(0.4, 4 - 1.2, 0.7)):length(), 0, 1e-6, 'where the ECU sits, not in the middle of the car') end
  local on
  areas.workshop.dev.bolted = function() return on end
  carrying = 5
  on = { id = 9, unit = { id = 'ecu' } } h.eq(card({ target = { name = 'ECU' } }).target.wanted, 'Wanted for your Ibishu Pessima')
  on = { id = 9, unit = { id = 'engine' } } h.eq(card({ target = { name = 'Engine' } }).target.wanted, 'Wanted: Race ECU, for your Ibishu Pessima', 'it hangs on that one')
  on = { id = 9, unit = { id = 'door_FL' } } h.eq(card({ target = { name = 'Door' } }).target.wanted, nil)
  carrying = nil
  areas.world.partsNear, smalls.get, smalls.spots = ask, get, at_
  near, unit, areas.workshop, extensions = {}, 'exhaust', nil, nil
  play(1) h.eq(lights(), 0)
  places.zones, places.frame, lids.state, parts.measure, be.getObjectByID = zones, frame, state, measure, find
  cover, at = nil, vec3(0, 9, 0.3)
end

function T.d_theRoadEnds()
  near = { { item = 7 } }
  play(1)
  h.eq(lights(), 1)
  seeker.stop()
  h.eq(lights(), 0) h.eq(dial().off, true)
  asked = 0
  h.eq(play(2), 0) h.eq(asked, 0) h.eq(lights(), 0)
  h.eq(card({ target = { name = 'x' } }).target.wanted, nil)
end

return T
