-- A trip from its first minute to its last through core.lua, against stand-ins for the vehicles: begun, parked, gone on with, towed, a stop reached, its level gone, ended; and each
-- time everything of yours given back: the purse, your car awake where it stood, you in it, the hour, the game's keys and teleport.
local stubs = require('stubs')
local h = require('helpers')
getmetatable(vec3()).__div = getmetatable(vec3()).__div or function(a, b) return vec3(a.x / b, a.y / b, a.z / b) end
local now, errors = 100, {}
os.clockhp = function() return now end
log = function(l, _, m) if l == 'E' or (l == 'W' and m:find('trip')) then errors[#errors + 1] = m end end
serialize = function() return '{}' end
deepcopy = function(t)
  if type(t) ~= 'table' then return t end
  local o = {}
  for k, v in pairs(t) do o[k] = deepcopy(v) end
  return setmetatable(o, getmetatable(t))
end

------------------------------------------------------------------------------------------
-- the stand-ins

local vehicles, nextVid, seat = {}, 5000, nil
local function vlist()
  local l = {}
  for _, o in pairs(vehicles) do l[#l + 1] = o end
  table.sort(l, function(a, b) return a.id < b.id end)
  return l
end
local function makeVehicle(model, pos)
  nextVid = nextVid + 1
  local size = model == 'bfish_item' and vec3(0.3, 0.3, 0.3) or vec3(1.8, 4.2, 1.4)
  local o = { id = nextVid, model = model, pos = vec3(pos), dir = vec3(0, 1, 0), awake = 1, cmds = {} }
  function o:getId() return self.id end
  o.getID = o.getId
  function o:getPosition() return vec3(self.pos) end
  function o:getVelocity() return vec3(0, 0, 0) end
  function o:getDirectionVector() return vec3(self.dir) end
  function o:getDirectionVectorUp() return vec3(0, 0, 1) end
  function o:getJBeamFilename() return self.model end
  function o:getActive() return self.awake == 1 end
  function o:setActive(a) self.awake = a end
  function o:getNodeCount() return 8 end
  function o:getNodePosition(i) return vec3((math.floor(i / 4) % 2 - 0.5) * size.x, (math.floor(i / 2) % 2 - 0.5) * size.y, (i % 2 - 0.5) * size.z) end
  function o:queueLuaCommand(s) self.cmds[#self.cmds + 1] = s end
  function o:getRefNodeId() return 0 end
  function o:setClusterPosRelRot(_, x, y, z) self.pos = vec3(x, y, z) end
  function o:applyClusterVelocityScaleAdd() end
  function o:setMeshAlpha() end
  function o:delete() vehicles[self.id] = nil if seat == self then seat = nil end end
  function o:getSpawnWorldOOBB()
    local me = self
    return { getCenter = function() return vec3(me.pos) end, getHalfExtents = function() return size * 0.5 end,
      getAxis = function(_, i) return vec3(i == 0 and 1 or 0, i == 1 and 1 or 0, i == 2 and 1 or 0) end }
  end
  vehicles[o.id] = o
  return o
end
be.getObjectByID = function(_, id) return vehicles[id] end
be.getObjectCount = function() return #vlist() end
be.getObject = function(_, i) return vlist()[i + 1] end
be.enterVehicle = function(_, _, o) seat = o end
core_vehicles = { spawnNewVehicle = function(model, o) return makeVehicle(model, o.pos) end,
  getVehicleDetails = function() return { model = { Brand = 'Ibishu', Name = 'Covet' } } end }
local walker = makeVehicle('unicycle', vec3(0, 0, 0))
local mycar = makeVehicle('pickup', vec3(50, 50, 0))
function getPlayerVehicle() return seat end
gameplay_walk = { isWalking = function() return seat == walker end, setRot = function() end, getInVehicle = function(o) seat = o end,
  setWalkingMode = function(on, pos) if on then seat = walker spawn.safeTeleport(walker, pos, nil, nil, nil, false) end return true end }
local real = function(o, pos) o.pos = vec3(pos) end
spawn = { safeTeleport = real }
local tod = { time = 0.15, play = false, dayLength = 1800 }
core_environment = { getTimeOfDay = function() return { time = tod.time, play = tod.play, dayLength = tod.dayLength } end,
  setTimeOfDay = function(t) for k, v in pairs(t) do tod[k] = v end end }
getObjectByClass = function() return tod end
core_camera.getPosition = function() return vec3((seat or walker).pos) + vec3(0, 0, 1.6) end
local spheres = { s1 = vec3(0, 0, 0), s2 = vec3(2000, 0, 0), s3 = vec3(4000, 0, 0), s4 = vec3(6000, 0, 0) }
local find = scenetree.findObject
scenetree.findObject = function(n)
  return spheres[n] and { getPosition = function() return vec3(spheres[n]) end, getRotation = function() return quat() end } or find(n)
end
core_levels = { getLevelByName = function() return { spawnPoints = { { objectname = 's1' }, { objectname = 's2' }, { objectname = 's3' }, { objectname = 's4' } } } end }
local nodes = {}
for i = 0, 12 do nodes['n' .. i] = { pos = vec3(i * 500, 0, 0), radius = 4, links = { ['n' .. (i + 1)] = { drivability = 1 } } } end
map = { getMap = function() return { nodes = nodes } end }
castRayStatic = castRayStatic or function(_, _, most) return most end      -- (an open plain)

local mode = require('beamngFishing/trip/mode')
mode.AREAS = { 'career' }
local cars = require('beamngFishing/trip/cars')
local ctx
cars.setup = function(c) ctx = c end
cars.spawn = function(rec)
  local o = makeVehicle(rec.model, vec3(rec.at.x, rec.at.y, rec.at.z))
  rec.vid = o.id
  ctx.emit('carOn', o.id, rec)
  return o.id
end
cars.remove = function(rec)
  if vehicles[rec.vid] then vehicles[rec.vid]:delete() end
  ctx.emit('carOff', rec.vid, rec)
  rec.vid = nil
end
cars.where = function(o) return { x = o.pos.x, y = o.pos.y, z = o.pos.z, qx = 0, qy = 0, qz = 0, qw = 1 } end
cars.read = function(_, fn) if fn then fn({}) end return true end
cars.busy = function() return false end

local core = require('beamngFishing/core')
beamngFishing_core = core
core.onExtensionLoaded()
local career = require('beamngFishing/trip/career')
local country = require('beamngFishing/trip/spots')
local stopped = require('beamngFishing/trip/stopped')
country.done = function() return true end                -- (nothing to look at: a flat plain)
local T = {}

local function run(seconds)
  for _ = 1, math.floor(seconds * 10 + 0.5) do
    now = now + 0.1
    core.onUpdate(0.1, 0.1)
    core.onPreRender(0.1)
  end
end
local function P() return select(3, core.state()) end
local function state() return (career.dev.state()) end
local function mine() for _, r in pairs(state().mine) do return r, vehicles[r.vid] end end
local function count(model) local n = 0 for _, o in pairs(vehicles) do if o.model == model then n = n + 1 end end return n end

-- nothing of the trip's left, everything of yours as it was
local function givenBack(what)
  h.eq(mode.active(), false, what) h.eq(core.purse, nil, what .. ': your own purse') h.eq(P().money, 500, what) h.eq(P().camp.chair, 1, what .. ': your chair in your bag')
  h.eq(spawn.safeTeleport, real, what .. ': the teleport') h.eq(stubs.blocked.beamngFishingTrip, false, what .. ': the keys')
  h.eq(stubs.maps.BeamNGFishingShut, nil, what) h.eq(stubs.maps.BeamNGFishingShutCar, nil, what) h.eq(require('beamngFishing/trunk').keys, nil, what)
  h.eq(#errors, 0, errors[1])
end
local function asBefore(what)
  givenBack(what)
  h.eq(count('covet') + count('pessima') + count('miramar') + count('legran') + count('moonhawk'), 0, what .. ': the trip\'s car is gone') h.eq(count('bfish_item'), 0, what)
  h.eq(mycar.awake, 1, what .. ': your car awake') h.near((mycar.pos - vec3(50, 50, 0)):length(), 0, 1e-6, what) h.eq(seat, mycar, what .. ': and you in it')
  h.eq(tod.time, 0.15, what) h.eq(tod.play, false, what) h.eq(tod.dayLength, 1800, what)
end

function T.a_begins()
  seat = mycar
  local p = P()
  h.goalsMet(p)
  p.money, p.camp = 500, { chair = 1 }
  run(0.2)
  h.eq(career.can(), true)
  h.eq(core.uiTrip('start', 'fair'), true)
  -- (it gets dark first: nobody sees one car turn into another)
  h.eq(core._hud().asleep, true) h.eq(mycar.awake, 1) h.eq(seat, mycar) h.eq(core.uiTrip('start', 'fair'), false, 'once is enough')
  run(mode.DARK_S + 0.2)
  h.eq(mode.active(), true) h.eq(P().money, 60, 'the trip\'s purse') h.eq((P().camp or {}).chair or 0, 0)
  h.eq(core._hud().asleep, true) h.eq(mycar.awake, 0, 'your car sleeps') h.eq(seat, walker, 'on foot')
  local rec, o = mine()
  assert(o, 'a car') assert((o.pos - walker.pos):length() < 4.5, 'some steps from it') h.eq(o:getActive(), true)
  h.eq(tod.play, true) h.near(((tod.time + 0.5) % 1) * 24, career.BEGIN_H, 1e-6)
  assert(P().cars[rec.id], 'a boot of its own')
  h.eq(#state().road.stops, 3) h.eq(career.can(), false, 'one at a time')
  h.eq(stubs.blocked.beamngFishingTrip, true)
  spawn.safeTeleport(o, vec3(9, 9, 9), nil, nil, nil, nil, nil, true) assert((o.pos - vec3(9, 9, 9)):length() > 1, 'no repair')
  run(2)
  h.eq(core._hud().asleep, nil, 'and light')
  h.eq(#errors, 0, errors[1])
end

function T.b_parkedAndGoneOnWith()
  local rec, o = mine()
  local id = rec.id
  seat = o
  run(1.2)
  o.pos = o.pos + vec3(60, 0, 0)
  run(1.2)
  h.near(state().log.km, 0.06, 1e-6, 'driven') h.eq(career.view().car.name, rec.name)
  local at = vec3(o.pos)
  P().money = 47
  local chair = require('beamngFishing/profile').record(P(), 'camp', 'chair')
  core._items.spawn('chair', chair, at + vec3(3, 0, 0), vec3(0, 1, 0))
  run(1.2)
  mode.switched(false)
  h.eq(core._hud().asleep, true)
  run(mode.DARK_S + 0.3)
  asBefore('parked')
  h.eq(career.view().saved.km, 0.1) h.eq(career.view().on, nil)
  -- and on again: the car where it stood, you in it a moment later, the chair where it lay
  h.eq(core.uiTrip('resume'), true)
  run(mode.DARK_S + 0.2)
  h.eq(P().money, 47) h.eq(mycar.awake, 0)
  rec, o = mine()
  h.eq(rec.id, id) h.near((o.pos - at):length(), 0, 1e-6)
  h.eq(#P().dropped, 1) h.eq((P().camp or {}).chair or 0, 0, 'not in the bag as well') h.eq(count('bfish_item'), 1)
  run(2.5)
  h.eq(seat, o, 'in it again')
  h.near(state().log.km, 0.06, 1e-6)
  -- (24 December 2026: the car was made once more, for what it had torn, with you in it already: you were left in nothing at all, no car, no feet)
  local busy = true
  cars.busy = function() return busy end
  mode.switched(false) run(mode.DARK_S + 0.3)
  h.eq(core.uiTrip('resume'), true)
  run(mode.DARK_S + 6)
  rec, o = mine()
  assert(seat ~= o, 'not while it is still being put right') h.eq(core._hud().asleep, true, 'and dark till then')
  busy = false
  run(0.5)
  h.eq(seat, o, 'then you sit in it')
  run(3)
  seat = nil
  run(career.LOST_S + 0.5)
  h.eq(seat, o, 'whatever took it from under you: back in it')
  cars.busy = function() return false end
end

function T.c_aStopAndATow()
  local rec, o = mine()
  local g = state().road.stops[1]
  o.pos = vec3(g.x + 10, g.y, 0)
  run(2.2)
  h.eq(state().leg, 2) h.eq(P().money, 47 + career.LEG_PAY) h.eq(#state().log.legs, 1) assert(state().road.stops[1].tin, 'its tin')
  local box = career.view().box
  assert(box and box.d:find('^%d+ m$') and #box.dir > 4, 'the phone knows where')
  h.eq(career.toward(0, 5, vec3(0, 1, 0)), 'ahead') h.eq(career.toward(5, 0, vec3(0, 1, 0)), 'to the right') h.eq(career.toward(-5, 1, vec3(0, 1, 0)), 'to the left') h.eq(career.toward(1, -9, vec3(0, 1, 0)), 'behind you')
  h.near(state().log.km, 0.06, 0.05, 'a jump is no drive')
  o.pos = vec3(g.x + 400, 300, 0)
  run(1.2)
  local was = P().money
  h.eq(core.uiTrip('tow'), true)
  assert(P().money < was) h.eq(seat, walker) assert((o.pos - walker.pos):length() < 3, 'you go with it') h.near(o.pos.y, 0, 1e-6, 'at a place with a name')
  h.eq(#errors, 0, errors[1])
end

function T.c_needHelp()
  local rec, o = mine()
  seat = o
  run(1.2)
  local v = career.view()
  h.eq(v.help.why, nil, 'nothing is wrong') assert(v.help.tow and v.help.tow.price > 0, 'the tow is there all the same') h.eq(v.help.lift, nil)
  -- far from the car, somebody still drives by; the car left behind is told of
  local areas, called = mode.area, 0
  local comes, been = true, nil
  local world = { stranded = { offer = function() return { name = 'Weed', m = 14000, hours = 2 } end, lift = function(to) called, been = called + 1, to return comes, 'A moment' end } }
  rec.left = { day = state().log.days, hour = 18.67 }
  ctx.area = function(n) return n == 'world' and world or nil end
  seat, walker.pos = walker, o.pos + vec3(900, 0, 0)
  run(0.2)
  v = career.view()
  h.eq(v.help.why, 'No car of yours is here') h.eq(v.help.lift.to, 'Weed') h.eq(v.help.lift.d, '14.0 km') h.eq(v.car, nil)
  h.eq(v.left[1].name, 'Your ' .. rec.name:gsub('^%S+ ', '')) h.eq(v.left[1].d, '900 m W') assert(v.left[1].text:find('^left 18:40 · %d+ things in it$'), v.left[1].text)
  local money = P().money
  h.eq(v.help.lift.text, 'He takes $10')
  h.eq(core.uiTrip('lift'), true) h.eq(called, 1) h.eq(been.name, 'Weed') h.eq(P().money, money - 10)
  -- it doesn't come to it: the money is yours again; and with none, a beer, then a promise
  comes = false
  h.eq(core.uiTrip('lift'), false) h.eq(P().money, money - 10)
  P().money, comes, P().camp.beer = 0, true, 1
  h.eq(career.view().help.lift.text, 'He takes your bottle of beer') core.uiTrip('lift') h.eq(P().camp.beer, 0) h.eq(state().owes, nil)
  core.uiTrip('lift') h.eq(state().owes, 10) h.eq(P().money, 0)
  P().money = money
  h.eq(career.view().help.lift.text, 'He takes $20') core.uiTrip('lift') h.eq(state().owes, nil) h.eq(P().money, money - 20)
  P().money = money
  local to
  core_groundMarkers = { setPath = function(at) to = at end }
  h.eq(core.uiTrip('car', rec.id), true) h.near(to.x, o.pos.x, 0.01) h.eq(core.uiTrip('car', 'nobody'), false)
  core_groundMarkers = nil
  -- whatever breaks in it, the way out is there
  world.stranded.loan = function() error('broken') end
  v = career.view()
  h.eq(v.help.lift.to, 'Weed') assert(v.log, 'and the rest')
  assert(errors[1] and errors[1]:find('broken')) errors[1] = nil
  -- on its roof, beside you
  ctx.area = areas
  walker.pos = o.pos + vec3(2, 0, 0)
  local up = o.getDirectionVectorUp
  o.getDirectionVectorUp = function() return vec3(0, 0, -0.9) end
  h.eq(career.view().help.why, 'It lies on its roof')
  o.getDirectionVectorUp = up
  h.eq(#errors, 0, errors[1])
end

function T.c_theBook()
  -- the catalogue in the first car's boot, read with E, shut with the E that would open it again
  local rec = mine()
  local own
  for _, t in ipairs(P().cars[rec.id].things) do if t.rec and t.rec.id == 'catalogue' then own = t.rec end end
  assert(own, 'none in the boot') h.eq(own.model, rec.model)
  seat = walker
  run(1.2)
  local gone, old = {}, ui_router.navigate
  ui_router.navigate = function(r) gone[#gone + 1] = r return old and old(r) end
  local cat, was, cars = require('beamngFishing/trip/catalogue'), nil, require('beamngFishing/trip/cars')
  was = { cat.there, cars.configOf }
  cat.there, cars.configOf = function() return true end, function() return nil end
  local thing = require('beamngFishing/profile').record(P(), 'camp', 'catalogue')
  thing.model = rec.model
  local id = core._items.spawn('catalogue', thing, walker.pos + vec3(0, 1, 1), vec3(0, 1, 0))
  core._items.pickUp(id, vec3(0, 1, 0))
  h.eq(core._items.carried(), id)
  run(0.3)
  local keys = core.itemKeys(id, true)
  h.eq(keys[1].key, 'E') h.eq(keys[1].text, 'Read it')
  core.take()
  h.eq(gone[#gone], core.BOOK_ROUTE)
  core.bookOpened(true)
  run(0.5)
  local n = #gone
  core.bookOpened(false)
  core.take()
  h.eq(#gone, n, 'the same E opened it again')
  run(1)
  core.take()
  h.eq(#gone, n + 1)
  core.bookOpened(false)
  ui_router.navigate, cat.there, cars.configOf = old, was[1], was[2]
  core._items.remove(id)
  require('beamngFishing/profile').forget(P(), thing.key)
  run(1)
  h.eq(#errors, 0, errors[1])
end

-- A wreck you had looked into and walked away from: what lies in it is there, not in the inventory's list for ever ('not on this map: take your things out' is for your own cars, without a road).
function T.c_farCarsAreNotInTheList()
  local bag = require('beamngFishing/bag')
  P().cars.wfar = { name = 'Bruckell Moonhawk', things = { { kind = 'gear', rec = { kind = 'camp', id = 'catalogue', model = 'moonhawk' } } } }
  local v = bag.view()
  for _, s in ipairs(v.sides) do assert(s.id ~= 'car:wfar', 'it is far off') end
  P().cars.wfar = nil
end

function T.ca_oneWhoStopped()
  local spots = require('beamngFishing/trip/spots')
  local near = spots.near
  map.findClosestRoad = function() return 'n0', 'n12' end
  local rec, o = mine()
  seat = o
  o.pos = vec3(1000, 0, 0)
  spots.near = function(p)
    return { { id = 'v', kind = 'roadside', car = true, sees = true, x = p.x + 220, y = 6, z = 0, dx = 1, dy = 0 }, { id = 'b', kind = 'barn', inside = true, x = p.x + 700, y = 300, z = 0, dx = 1, dy = 0 } }
  end
  state().unitKm = state().log.km + 0.1
  for _ = 1, 12 do o.pos = o.pos + vec3(15, 0, 0) run(1.05) end
  local u = state().units[1]
  assert(u, 'one sits there') h.near(u.fx, 0, 1e-6) h.near(u.fy, -1, 1e-6, 'facing the road') h.eq(u.case.kind, 'barn') assert(state().unitKm > state().log.km + 2)
  h.eq(#state().units, 1) h.eq(stopped.near(state(), vec3(u.x + 90, u.y, 0), career.UNIT_M), u) h.eq(stopped.near(state(), vec3(u.x + 190, u.y, 0), career.UNIT_M), nil)
  -- up to it, its card, a little charge, its case
  seat = walker
  walker.pos = vec3(u.x, u.y - 1.6, 0)
  core_camera.getForward = function() return (vec3(u.x, u.y, 0.45) - core_camera.getPosition()):normalized() end
  run(0.5)
  local seen = core.hands.looking()
  assert(seen and seen.name == 'Unit ' .. u.n, 'looked at') h.eq(seen.keys[1].key, 'E') h.eq(seen.keys[2].key, 'LMB')
  core.take()
  assert(u.card and #u.card > 25) h.eq(core._hud().panel.rows[1].name, u.card)
  h.eq(career.view().cards[1].n, u.n) h.eq(career.view().cards[1].open, nil)
  career.dev.robot = nil
  local areas = mode.area
  local s = { charge = 0.5 }
  ctx.area = function(n) return n == 'robot' and { state = function() return s end } or nil end
  run(0.3)
  core.grabDown()
  run(3)
  core.grabUp()
  h.eq(u.woken, true, 'awake') h.near(s.charge, 0.45, 1e-9) assert(core._hud().panel.title == 'Unit ' .. u.n)
  run(25)
  walker.pos = vec3(u.case.x, u.case.y - 1.6, 0)
  core_camera.getForward = function() return (vec3(u.case.x, u.case.y, 0.12) - core_camera.getPosition()):normalized() end
  run(0.5)
  h.eq(core.hands.looking().name, 'A tool case')
  local n, money = count('bfish_item'), P().money
  core.take()
  run(0.3)
  h.eq(u.case.open, true) assert(P().money > money) assert(count('bfish_item') >= n + 2, 'its things lie there')
  h.eq(career.view().cards[1].open, true)
  ctx.area, spots.near = areas, near
  core_camera.getForward = function() return vec3(0, 1, 0) end
  h.eq(#errors, 0, errors[1])
end

function T.d_theLevelGoes()
  -- (the game deletes them all first)
  local items = core._items.all()
  for id, v in pairs(vehicles) do if v ~= walker and v ~= mycar then vehicles[id] = nil end end
  seat = nil
  core.onClientEndMission()
  givenBack('the level gone')
  h.eq(next(core._items.all()), nil) h.eq(items == nil, false)
  seat, mycar.awake = mycar, 1                          -- (a new level, your car in it)
  tod.time, tod.play, tod.dayLength = 0.15, false, 1800
  run(0.3)
  h.eq(core.uiTrip('resume'), true)
  run(mode.DARK_S + 0.2)
  assert(select(2, mine()), 'its car') assert(#P().dropped >= 1, 'and the chair')
  run(2)
end

function T.e_startedOver()
  local was = mine()
  seat = walker
  local to = 'nowhere'
  core_groundMarkers = { setPath = function(at) to = at end }
  core.uiTrip('gps')
  assert(to and to.x, 'the arrows lead to the stop')
  h.eq(core.uiTrip('over'), true)
  run(0.5)
  h.eq(mine(), was, 'still there while it gets dark')
  run(mode.DARK_S + 0.3)
  h.eq(core._hud().asleep, true) h.eq(P().money, 60) h.eq(state().log.km, 0) h.eq(#P().dropped, 0, 'nothing lies about')
  h.eq(to, nil, 'the old road\'s arrows are gone')
  core_groundMarkers = nil
  assert(mine() ~= was, 'another car') h.eq(mycar.awake, 0) h.eq(count('bfish_item'), 0)
  local n = 0
  for _, m in ipairs({ 'covet', 'pessima', 'miramar', 'legran', 'moonhawk' }) do n = n + count(m) end
  h.eq(n, 1, 'one car')
  run(3)
  h.eq(core._hud().asleep, nil)
  h.eq(#errors, 0, errors[1])
end

function T.ea_onThePlanet()
  h.eq(core.uiTrip('end'), true)
  local level, M_LAT, origin = getCurrentLevelIdentifier, 111320, { 41, -122 }
  local old
  local function toGame(o, lat, lon, hh) return (lon - o[2]) * M_LAT, (lat - o[1]) * M_LAT, hh or 0 end
  getCurrentLevelIdentifier = function() return 'beamng_earth' end
  local towns = {}
  beamngEarth_api = { version = function() return 1 end, has = function(n) return n == 'towns' or n == 'transform' or n == 'place' or n == 'gps' end, weather = function() end, ready = function() return true end, place = function() return { place = 'Weed' } end,
    pose = function() local p = seat.pos return { lat = origin[1] + p.y / M_LAT, lon = origin[2] + p.x / M_LAT, alt = p.z, x = p.x, y = p.y, z = p.z } end,
    toGeo = function(x, y, z) return origin[1] + y / M_LAT, origin[2] + x / M_LAT, z end, toGame = function(lat, lon, z) return toGame(origin, lat, lon, z) end,
    fromOldFrame = function(x, y, z) return toGame(origin, old[1] + y / M_LAT, old[2] + x / M_LAT, z) end, gpsSet = function() return true end, groundHeight = function() return 0 end,
    towns = function(lat, lon, _, cb) cb({ towns = towns }) return true end }
  local names = spheres
  spheres, seat = {}, mycar
  h.eq(core.uiTrip('start', 'fair'), true)
  run(mode.DARK_S + 0.3)
  -- no town is known yet: it begins all the same, and a road comes later
  local rec, o = mine()
  assert(o, 'a car') h.eq(state().road, nil) h.eq(career.view().looking, true)
  for i = 1, 6 do towns[i] = { name = 'Town ' .. i, lat = 41 + i * 0.05, lon = -122, class = 'town', population = 900 } end
  run(career.ASK_S + 2)
  assert(state().road and #state().road.stops == 4, 'a road from here') h.eq(career.view().looking, nil)
  -- the map's Go, far away: the world has another origin, and the game's teleport sets you down
  run(1.2)
  old, origin = origin, { 47, 8 }
  core.onBeamNGEarthRebased({ purpose = 'teleport' })
  h.eq(vehicles[o.id], nil, 'what stood round you does not stand there')
  local tb = debug.traceback
  debug.traceback = function() return 'lua/ge/extensions/beamngEarth/core.lua:1257' end
  spawn.safeTeleport(walker, vec3(12, 700, 3), nil, nil, nil, false, nil, true)
  debug.traceback = tb
  h.near((walker.pos - vec3(12, 700, 3)):length(), 0, 1e-6, 'BeamNG.Earth sets you down')
  towns = {}
  core.onBeamNGEarthTeleported({ lat = 47, lon = 8 })
  run(0.5)
  h.eq(select(2, mine()), nil, 'the roads here are not made yet: it waits')
  h.eq(mode.blind(), true, 'and you see nothing of it')
  core.onNavgraphReloaded()
  run(0.2)
  o = select(2, mine())
  assert(o and (o.pos - walker.pos):length() < 4, 'the car came along') h.eq(state().road, nil)
  for i = 1, 6 do towns[i] = { name = 'Dorf ' .. i, lat = 47 + i * 0.05, lon = 8, class = 'village', population = 900 } end
  run(career.ASK_S + 2)
  h.eq(state().road.stops[1].name:sub(1, 4), 'Dorf')
  -- no petrol, on a far road: the tow goes where help is, over the planet, dents and all; the road stays
  run(1.2)
  local areas, went = mode.area, nil
  ctx.area = function(n) return n == 'fluids' and { read = function() return { fuel = 0, battery = 0.8 } end, engine = function() return {} end }
    or n == 'world' and { stranded = { offer = function() return { name = 'Zug', lat = 47.3, lon = 8.4, m = 40000, hours = 2 } end } } or nil end
  beamngEarth_api.teleport = function(lat, lon, name) went = { lat, lon, name } return true end
  local has = beamngEarth_api.has
  beamngEarth_api.has = function(n) return n == 'teleport' or has(n) end
  P().money = 200
  h.eq(career.view().help.why, 'It has no petrol left') h.eq(career.view().help.tow.to, 'Zug') h.eq(career.view().help.tow.price, 150, 'no more than that')
  h.eq(core.uiTrip('tow'), true) h.eq(P().money, 50) h.eq(went[3], 'Zug') h.eq(seat, o, 'you sit in it')
  old, origin = origin, { 47.3, 8.4 }
  core.onBeamNGEarthRebased({ purpose = 'teleport' })
  assert(vehicles[o.id], 'it comes with you') o.pos = vec3(3, 4, 0)
  core.onBeamNGEarthTeleported({ lat = 47.3, lon = 8.4 })
  assert(state().road, 'the road stays') h.eq(select(2, mine()), o)
  ctx.area = areas
  -- left behind, 3 km off: with a Go on foot it stays where it is, and the road stays the same

  run(1.2)
  seat = walker
  walker.pos = o.pos + vec3(3000, 0, 0)
  run(1.2)
  local kept, was = state().road, state().mine[state().last].at
  local lat = origin[1] + was.y / M_LAT
  old, origin = origin, { 47.2, 8.1 }
  core.onBeamNGEarthRebased({ purpose = 'teleport' })
  walker.pos = vec3(0, 0, 0)
  core.onBeamNGEarthTeleported({ lat = 47.2, lon = 8.1 })
  h.eq(state().road, kept) h.eq(select(2, mine()), nil, 'not here') h.near(origin[1] + state().mine[state().last].at.y / M_LAT, lat, 1e-6, 'but where it was')
  h.eq(career.view().left[1].id, state().last)
  -- (and back to it)
  walker.pos = vec3(state().mine[state().last].at.x + 5, state().mine[state().last].at.y, 0)
  run(1.2)
  o = select(2, mine())
  assert(o, 'there again when you come') run(1.2)
  -- parked, and gone on with from another place: the same again
  core.uiTrip('pause') run(mode.DARK_S + 0.4)
  h.eq(mode.active(), false)
  origin = { 10, 20 }
  h.eq(core.uiTrip('resume'), true)
  run(mode.DARK_S + 0.3)
  o = select(2, mine())
  assert(o and (o.pos - seat.pos):length() < 6, 'there, where you are') h.eq(seat, walker)
  -- it ends far from where it began: your own car, that waited there, stands beside you
  local at = vec3(walker.pos)
  core.uiTrip('end')
  h.eq(seat, mycar) assert((mycar.pos - at):length() < 8, 'your own car is with you: ' .. tostring(mycar.pos))
  mycar.pos = vec3(50, 50, 0)
  getCurrentLevelIdentifier, beamngEarth_api, spheres = level, nil, names
  h.eq(#errors, 0, errors[1])
end

function T.f_unloadedInTheMiddleAndEnded()
  if mode.active() then core.uiTrip('end') end
  asBefore('ended')
  h.eq(career.view().saved, nil, 'nothing left to go on with')
  h.eq(core.uiTrip('start', 'hard'), true)
  run(2)
  h.eq(P().money, 20)
  core.onExtensionUnloaded()
  asBefore('the mod unloaded')
end

return T
