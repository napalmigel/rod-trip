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
  -- (25 December 2026: only our own plugin was asked whether this is a server. On all the others, and before it had answered, the road began by itself and made its cars for everybody)
  for _, k in ipairs({ 'isMPSession', 'isGoingMPSession' }) do
    MPCoreNetwork = { isMPSession = function() return k == 'isMPSession' end, isGoingMPSession = function() return k == 'isGoingMPSession' end }
    h.eq(core.company.connected(), false, 'nobody of ours has answered') h.eq(career.can(), false, k) h.eq(core.uiTrip('start', 'fair'), false)
    core.setOption('road', true) run(mode.WAIT_S + mode.DARK_S + 3)
    h.eq(mode.active(), false, 'nor by itself') h.eq(core._hud().asleep, nil)
    core.setOption('road', false)
  end
  MPCoreNetwork = nil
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
  -- (25 December 2026: in the middle of its place your body broke a LeGran's windshield from inside, each time, as the car was made)
  h.eq(seat, walker) h.eq((walker.pos - at):length() > 1.2, true, 'at its door till you sit in it')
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
  local world = { stranded = { offer = function() return { name = 'Weed', m = 14000, hours = 2 } end, lift = function(to) called, been = called + 1, to return comes, 'Please wait' end } }
  rec.left = { day = state().log.days, hour = 18.67 }
  ctx.area = function(n) return n == 'world' and world or nil end
  seat, walker.pos = walker, o.pos + vec3(900, 0, 0)
  run(0.2)
  v = career.view()
  h.eq(v.help.why, 'No car nearby') h.eq(v.help.lift.to, 'Weed') h.eq(v.help.lift.d, '14.0 km') h.eq(v.car, nil)
  h.eq(v.left[1].name, (rec.name:gsub('^%S+ ', ''))) h.eq(v.left[1].d, '900 m W') assert(v.left[1].text:find('^left 18:40 · %d+ items$'), v.left[1].text)
  local money = P().money
  h.eq(v.help.lift.text, 'Price: $10')
  h.eq(core.uiTrip('lift'), true) h.eq(called, 1) h.eq(been.name, 'Weed') h.eq(P().money, money - 10)
  -- it doesn't come to it: the money is yours again; and with none, a beer, then a promise
  comes = false
  h.eq(core.uiTrip('lift'), false) h.eq(P().money, money - 10)
  P().money, comes, P().camp.beer = 0, true, 1
  h.eq(career.view().help.lift.text, 'Price: 1 bottle of beer') core.uiTrip('lift') h.eq(P().camp.beer, 0) h.eq(state().owes, nil)
  core.uiTrip('lift') h.eq(state().owes, 10) h.eq(P().money, 0)
  P().money = money
  h.eq(career.view().help.lift.text, 'Price: $20') core.uiTrip('lift') h.eq(state().owes, nil) h.eq(P().money, money - 20)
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
  h.eq(career.view().help.why, 'On its roof')
  o.getDirectionVectorUp = up
  h.eq(#errors, 0, errors[1])
end

-- Stuck, and not by your driving (trip/wayout.lua): set free for nothing where it last stood well; and with the proof that the world did it, as it was before.
function T.c_theWayOut()
  local rec, o = mine()
  local wayout = career.dev.wayout
  local still, cast, back, wall = o.getVelocity, castRayStatic, cars.back, nil
  local vel = vec3(0, 0, 0)
  o.getVelocity = function() return vec3(vel) end
  o.getDirectionVector = function() return vec3(1, 0, 0) end
  castRayStatic = function(from, d, most) if wall and d.x > 0.5 and from.x < wall and wall - from.x < most then return wall - from.x end return most end
  local function drive(v, secs)
    vel = vec3(v, 0, 0)
    for _ = 1, secs * 10 do o.pos = o.pos + vec3(v / 10, 0, 0) run(0.1) end
  end
  seat = o
  o.pos = vec3(3000, 700, 0.5)
  run(0.6) drive(8, 6)
  assert(#wayout.dev.crumbs().car >= 4, 'it was all right there')
  h.eq(career.view().help.free.car, 'the ' .. career.short(rec.name)) h.eq(career.view().help.free.why, nil)
  -- the wheels turn and that's all
  local at, purse = vec3(o.pos), P().money
  vel = vec3(0, 0, 0)
  core.tripSays('career', o.id, { way = { wheel = 6, sunk = 0 } })
  run(6) h.eq(core._hud().way, nil, 'not at once') run(3)
  local way = core._hud().way
  assert(way and way.text == 'Stuck') h.eq(way.key, 'reset_physics') h.eq(career.view().help.free.why, way.text)
  career.dev.shut('reset_physics')
  run(mode.DARK_S + mode.LIGHT_S + 0.5)
  local d = at.x - o.pos.x
  assert(d >= wayout.BACK_M[1] and d < 40, 'some way back: ' .. d) h.near(o.pos.y, 700, 0.1) h.eq(P().money, purse, 'for nothing') h.eq(seat, o, 'you in it')
  h.eq(core._hud().way, nil)
  core.tripSays('career', o.id, { way = { wheel = 0, sunk = 0 } })
  -- not stuck: the key says what it always said
  h.eq(wayout.key(), false)
  -- a wall that stood there: your driving. No offer
  wayout.force = true
  local asked
  cars.back = function(id, fluids, fn) asked = id h.eq(seat, walker, 'nobody sits in it') fn(true) return true end
  run(1) drive(14, 3)
  wall = o.pos.x + 25 drive(14, 1) wall = o.pos.x + 60 drive(14, 4) vel = vec3(0, 0, 0) run(0.3)
  h.eq(wayout.dev.offer(), nil) assert(wayout.last and not wayout.last.c.proof) h.eq(wayout.last.c.what, 'wall')
  -- one that came as you drove
  wall = nil o.pos = vec3(3000, 900, 0.5) wayout.calm() run(1) drive(14, 4)
  wall = o.pos.x + 9 drive(14, 0.5) vel = vec3(0, 0, 0) run(0.2)
  assert(wayout.last.c.proof, 'free a moment ago') h.eq(wayout.dev.offer(), nil, 'not before the car says that it remembers')
  core.tripSays('career', o.id, { kept = true }) assert(wayout.dev.offer())
  assert(table.concat(o.cmds, ' '):find('bfishShop.keep(', 1, true), 'its shape put by at once')
  way = core._hud().way h.eq(way.world, true) h.eq(career.view().help.free.before, true)
  at = vec3(o.pos)
  career.dev.shut('recover_vehicle')
  h.eq(career.dev.shut('recover_vehicle'), nil)
  run(mode.DARK_S + mode.LIGHT_S + 1)
  h.eq(asked, o.id) assert(at.x - o.pos.x >= wayout.BACK_M[1], 'on the road before it') h.eq(seat, o) h.eq(wayout.dev.offer(), nil, 'once for each blow') h.eq(P().money, purse)
  h.eq(core.uiTrip('free', 'before'), false)
  -- made anew it stands: the last word of the old one, that its wheels turned, is forgotten
  core.tripSays('career', o.id, { way = { wheel = 4, sunk = 0 } }) ctx.emit('carRebuilt', o.id, rec, {}) run(12)
  h.eq(core._hud().way, nil) h.eq(wayout.dev.feet().wheel, nil)
  -- a wheel in the ground after a dead stop, and nothing there: the ground caught it
  wall = nil drive(9, 4) vel = vec3(0, 0, 0) run(0.2)
  h.eq(wayout.dev.offer(), nil) core.tripSays('career', o.id, { kept = true }) h.eq(wayout.dev.offer(), nil)
  core.tripSays('career', o.id, { way = { wheel = 0, sunk = 0.28 } }) run(0.3)
  assert(wayout.dev.offer()) run(wayout.OFFER_S + 1) h.eq(wayout.dev.offer(), nil, 'not for ever')
  -- it has no memory of it (you just got in): nothing is offered that wouldn't work
  o.pos = vec3(3000, 1100, 0.5) wayout.calm() run(4) drive(14, 4) wall = o.pos.x + 9 drive(14, 0.5) vel = vec3(0, 0, 0) run(0.2)
  assert(wayout.last.c.proof) core.tripSays('career', o.id, { kept = false }) run(0.2) h.eq(wayout.dev.offer(), nil) wall = nil
  -- on foot: your car near by, or you
  seat = walker
  walker.pos = o.pos + vec3(0, 2, 0) run(3)
  local v = career.view().help.free
  h.eq(v.you, true) assert(v.car)
  h.eq(core.uiTrip('free', 'car'), true) run(mode.DARK_S + mode.LIGHT_S + 0.5) h.eq(seat, walker) assert((o.pos - walker.pos):length() < 4, 'beside it')
  walker.pos = walker.pos + vec3(0, 30, 0) run(2) h.eq(core.uiTrip('free', 'you'), true) run(mode.DARK_S + mode.LIGHT_S + 0.5) h.eq(seat, walker)
  -- a wall through the car you left standing: free a second ago, solid now, and it hasn't moved
  seat = o o.pos = vec3(3000, 1300, 0.5) wayout.calm() run(1) drive(9, 6) vel = vec3(0, 0, 0) run(1)
  seat = walker walker.pos = o.pos + vec3(0, 12, 0) run(3) h.eq(wayout.dev.offer(), nil)
  wall = o.pos.x + 0.4 run(1.5)
  core.tripSays('career', o.id, { kept = true })
  assert(wayout.dev.offer()) way = core._hud().way h.eq(way.world, true) h.eq(way.key, 'beamngFishing_phone', 'on foot it is the phone') h.eq(career.view().help.free.before, true)
  at = vec3(o.pos) h.eq(core.uiTrip('free', 'before'), true) run(mode.DARK_S + mode.LIGHT_S + 1)
  assert(at.x - o.pos.x >= wayout.WALL_M[1], 'away from it') h.eq(seat, walker) assert((o.pos - walker.pos):length() < 4, 'you beside it')
  -- parked at a wall that stood there, or pushed into one: no
  wayout.dev.forget() o.pos = vec3(3000, 1500, 0.5) wall = 3000.4 walker.pos = o.pos + vec3(0, 12, 0) run(4) h.eq(wayout.dev.offer(), nil)
  wall = 3020 run(2) o.pos = vec3(3019.7, 1500, 0.5) run(3) h.eq(wayout.dev.offer(), nil) wall = nil
  -- BeamNG.Earth's origin elsewhere: nothing points into the old one
  wayout.rebased(true) h.eq(#wayout.dev.crumbs().car, 0)
  wayout.force, o.getVelocity, o.getDirectionVector, castRayStatic, cars.back = false, still, nil, cast, back
  o.getDirectionVector = function(me) return vec3(me.dir) end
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
  h.eq(keys[1].key, 'E') h.eq(keys[1].text, 'Read')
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
  h.eq(core.hands.looking().name, 'Tool case')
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
  -- (24 December 2026, by Lake Tahoe: the car they had left was made anew as they drove up to it at 80 km/h, a second's freeze) You go off without the car: it sleeps where it stands, and wakes when you come back
  local seated, stood, read, was_ = seat, vec3(walker.pos), 0, cars.read
  cars.read = function(_, fn) read = read + 1 if fn then fn({}) end return true end
  seat, walker.pos = walker, o.pos + vec3(career.CAR_READ_M + 20, 0, 0)
  run(2.2) h.eq(read, 1, 'its dents are written down first') h.eq(o.awake, 1)
  -- (25 December 2026, seen in Wallerstein: awake till 900 m, it fell 450 m to the bottom of the world. BeamNG.Earth promises 250 m of ground, and we look once a second)
  h.eq(career.CAR_FAR_M + 40 <= 250, true, 'asleep while there is ground, at 140 km/h too')
  walker.pos = o.pos + vec3(career.CAR_FAR_M + 5, 0, 0)
  run(1.2) h.eq(vehicles[o.id], o, 'still there') h.eq(o.awake, 0, 'asleep') h.eq(read, 1)
  walker.pos = o.pos + vec3(career.CAR_NEAR_M - 50, 0, 0)
  run(2.2) h.eq(select(2, mine()), o, 'the same car, none is made') h.eq(o.awake, 1)
  cars.read, seat, walker.pos = was_, seated, stood
  run(1.2)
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
  h.eq(career.view().help.why, 'Out of fuel') h.eq(career.view().help.tow.to, 'Zug') h.eq(career.view().help.tow.price, 150, 'no more than that')
  h.eq(core.uiTrip('tow'), true) h.eq(P().money, 50) h.eq(went[3], 'Zug') h.eq(seat, o, 'you are inside')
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

-- On a server that keeps a road (server/RodTrip, the real one, its disk a table): yours is a file of its own, shut when the line goes and there again with everything when it's back: after a goodbye, a server
-- that was started anew, a game that was killed. Things that came meanwhile lie at your feet, once; your own road waits untouched.
function T.eb_withOthers()
  if mode.active() then core.uiTrip('end') end
  seat = mycar run(0.3)
  core.setOption('road', true) core.setOption('each', false)
  run(mode.WAIT_S + mode.DARK_S + 5)
  h.eq(mode.active(), true, 'your own road')
  P().money = 33 mode.save()

  local json = require('json')
  local encode, decode = jsonEncode, jsonDecode
  jsonEncode, jsonDecode = json.encode, json.decode
  -- (what's on a disk is a copy: a killed game's changes aren't in it)
  local read0, write0 = jsonReadFile, jsonWriteFile
  jsonReadFile = function(p) return deepcopy(read0(p)) end
  jsonWriteFile = function(p, d) return write0(p, deepcopy(d)) end
  local disk, on, mail, handlers, there, lines = {}, {}, {}, {}, false, 0
  local pid = 0
  local real_, os_, print_ = io, os, print
  local io2 = { open = function(path, m)
    if m == 'rb' then return disk[path] and { read = function() return disk[path] end, close = function() return true end } or nil end
    if m == 'wb' then disk[path] = '' end
    return { write = function(_, t) disk[path] = (disk[path] or '') .. t lines = lines + 1 return true end, close = function() return true end }
  end }
  local os2 = setmetatable({ remove = function(p) disk[p] = nil return true end, rename = function(a, b) disk[b], disk[a] = disk[a], nil return true end }, { __index = os_ })
  local function asServer(fn, ...)
    io, os, print = io2, os2, function() end
    local ok, err = pcall(fn, ...)
    io, os, print = real_, os_, print_
    assert(ok, err)
  end
  local function start()
    on = {}
    MP = { CreateTimer = function() return { GetCurrent = function() return now end } end, RegisterEvent = function(e, fn) on[e] = on[e] or {} table.insert(on[e], fn) end, GetPlayerName = function(id) return 'P' .. id end,
      TriggerClientEvent = function(id, name, text) if there and id == pid then mail[#mail + 1] = { name, text } end return true end }
    MP.TriggerClientEventJson = function(id, name, t) return MP.TriggerClientEvent(id, name, json.encode(t)) end
    Util = { JsonEncode = json.encode, JsonDecode = json.decode }
    asServer(function() for _, f in ipairs({ 'main', 'road' }) do assert(loadfile(ROOT .. '/server/RodTrip/' .. f .. '.lua'))() end end)
  end
  local function fire(event, ...) for _, fn in ipairs(on[event] or {}) do asServer(_G[fn], ...) end end
  AddEventHandler = function(name, fn) handlers[name] = fn end
  RemoveEventHandler = function(name) handlers[name] = nil end
  TriggerServerEvent = function(name, text) if there then fire(name, pid, text) end end
  MPCoreNetwork = { isMPSession = function() return there end, isGoingMPSession = function() return false end }
  local function live(seconds)
    for _ = 1, math.floor(seconds * 10 + 0.5) do
      local l = mail mail = {}
      for _, m in ipairs(l) do if handlers[m[1]] then handlers[m[1]](m[2]) end end
      run(0.1)
    end
  end
  local function join() pid, there, mail = pid + 1, true, {} end
  local function cut() there, mail = false, {} live(0.5) fire('onPlayerDisconnect', pid) end
  local function shape() return { money = P().money, chairs = (P().camp or {}).chair or 0, lying = #P().dropped, car = mine() and mine().id, at = mine() and vec3(vehicles[mine().vid].pos) } end
  local function same(a, b, what)
    for k in pairs(a) do if k == 'at' then h.near((a.at - b.at):length(), 0, 1e-6, what .. ': the car where it stood') else h.eq(b[k], a[k], what .. ': ' .. k) end end
  end
  start()

  -- nothing begins before you've said so; the server says what there is
  local shared = mode.shared
  local first = core.first
  local function go(what) live(shared.WAIT_S + 1) first.choose(what or 'continue') live(mode.DARK_S + 6) end
  if mode.active() then mode.stop(true) end
  join() live(mode.WAIT_S + 8)
  h.eq(shared.offer.road, false) h.eq(mode.active(), false) h.eq(first.view().page, 'with') h.eq(first.view().road, nil)
  first.choose('fair') live(mode.DARK_S + 6)
  h.eq(shared.state, 'on') h.eq(mode.active(), true) h.eq(P().money, 60, 'a new road, a purse of its own')
  assert(mode.path():find('_with_'), mode.path())
  h.eq(core.uiTrip('end'), false) h.eq(mode.active(), true, 'nobody ends it for you')
  local rec = mine()
  vehicles[rec.vid].pos = vehicles[rec.vid].pos + vec3(120, 0, 0)
  P().money = 41 P().camp = { chair = 1 }
  core._items.spawn('lantern', require('beamngFishing/profile').record(P(), 'camp', 'lantern'), vec3(walker.pos) + vec3(1, 1, 0.2), vec3(0, 1, 0))
  live(1.5)
  local was = shape()
  h.eq(was.money, 41) h.eq(was.lying, 1)

  -- a goodbye, or the line goes: all of it out of the world, and back
  cut()
  h.eq(mode.active(), false) h.eq(P().money, 500, 'your fishing save') h.eq(mode.with, nil)
  join() go()
  h.eq(shared.state, 'on') same(was, shape(), 'the line was cut')

  -- the server falls over and is started again: its road is on its disk
  cut() start() join() go()
  h.eq(shared.state, 'on') same(was, shape(), 'the server started anew')

  -- a killed game: what the file had
  mode.save()
  local write = jsonWriteFile
  P().money = 7
  jsonWriteFile = function() return true end
  cut()
  jsonWriteFile = write
  join() go()
  same(was, shape(), 'the game killed')

  -- somebody hands you two things while you're away (the server's book has them for you): once each at your feet, and not again
  local token
  for path, text in pairs(disk) do if path:find('%.log$') then token = text:match('"token":"(%w+)"') end end
  assert(token)
  cut()
  start()
  local path = next(disk)
  for i, x in ipairs({ { kind = 'gear', rec = { kind = 'camp', id = 'wood' } }, { kind = 'fish', c = { id = 'perch', name = 'European perch', kg = 0.5, len = 0.3, value = 1, alive = 0, fresh = 1 } } }) do
    disk[path] = disk[path] .. json.encode({ o = 'move', m = 'm9' .. i .. '.test', to = token, from = 'somebodyelse12345', id = 't' .. i, x = x }) .. '\n'
  end
  start() join() go() live(3)
  local n = 0
  for _, it in pairs(core._items.all()) do if it.data.tid then n = n + 1 end end
  h.eq(n, 2, 'both at your feet')
  live(6)
  local _, held = shared._book()
  h.eq(next(held.came), nil) h.eq(next(held.book.moves), nil, 'crossed out')
  was = shape()
  h.eq(was.lying, 2, 'the lantern and the wood')
  cut() join() go() live(3)
  same(was, shape(), 'with what came')
  n = 0
  for _, it in pairs(core._items.all()) do if it.data.tid then n = n + 1 end end
  h.eq(n, 2, 'and not twice')

  -- a friend is somewhere else on this server. Whoever comes back stands where they left, and is told where the friend is
  local function friend(t) fire('rtRoad', 50, json.encode(t)) end
  local FAR = { n = 'The old mill', x = 900, y = 700, z = 0 }
  local function toFriend(q) return math.sqrt((q.x - FAR.x) ^ 2 + (q.y - FAR.y) ^ 2) end
  friend({ o = 'look', token = ('f'):rep(20), map = 'test_level', at = FAR })
  cut() join() live(shared.WAIT_S + 5)
  h.eq(first.view().page, 'with') h.eq(first.view().road.was, true)
  h.eq(first.view().people[1].name, 'P50') assert(first.view().people[1].text:find('^The old mill · [%d%.]+ k?m$'), first.view().people[1].text)
  first.choose('continue') live(mode.DARK_S + 6)
  same(was, shape(), 'a friend elsewhere moves nobody')
  assert(toFriend(shape().at) > 200, 'not by them')
  -- the line goes and is there again: the same
  cut() join() go() same(was, shape(), 'nor does a cut line')
  -- by the friend, because you said so: your car comes along
  cut() join() live(shared.WAIT_S + 5) first.choose('friend', '50') live(mode.DARK_S + 8)
  h.eq(mode.active(), true)
  local d = toFriend(shape().at)
  assert(d < 400 and d > 13, 'by the friend, not on them: ' .. d)
  h.eq(shape().money, was.money) h.eq(shape().car, was.car, 'the same car')
  -- (and that was for once)
  local by = shape()
  cut() join() go() same(by, shape(), 'where they left, again')

  -- somebody new, the friend's road: they're asked where. Put away, nothing begins; the first and big choice is the road's own start, not the friend
  cut()
  disk = {} start()
  friend({ o = 'open', token = ('f'):rep(20), map = 'test_level', h = 1 }) friend({ o = 'begin', how = { hard = 'fair' }, n = 1 })
  friend({ o = 'look', token = ('f'):rep(20), map = 'test_level', at = FAR })
  join() live(shared.WAIT_S + 5)
  h.eq(first.view().page, 'with') h.eq(first.view().road.was, false)
  first.choose('continue') live(2)
  h.eq(first.view().page, 'where') h.eq(first.view().first, 'start') h.eq(first.view().friends[1].name, 'P50') h.eq(mode.active(), false, 'asked first')
  first.where('back') live(2)
  h.eq(first.view().page, 'with') h.eq(mode.active(), false)
  first.later() live(10)
  h.eq(mode.active(), false, 'Esc: nothing begins, nobody is moved')
  first.ask() live(1) first.choose('continue') live(1) first.where('start') live(mode.DARK_S + 8)
  h.eq(mode.active(), true) assert(toFriend(shape().at) > 200, 'at the start, not by the friend: ' .. toFriend(shape().at))
  cut()
  disk = {} start()
  friend({ o = 'open', token = ('f'):rep(20), map = 'test_level', h = 1 }) friend({ o = 'begin', how = { hard = 'fair' }, n = 1 })
  friend({ o = 'look', token = ('f'):rep(20), map = 'test_level', at = FAR })
  join() live(shared.WAIT_S + 5) first.choose('continue') live(1) first.where('friend', '50') live(mode.DARK_S + 8)
  h.eq(mode.active(), true)
  d = toFriend(shape().at)
  assert(d < 420 and d > 13, 'by the friend, as they chose: ' .. d)

  -- a file that can't be written: no road begins
  cut()
  jsonWriteFile = function() return false end
  join() go()
  h.eq(shared.state, 'broken') h.eq(mode.active(), false)
  jsonWriteFile = write
  cut()

  -- your own road again, as it was
  MPCoreNetwork, AddEventHandler, RemoveEventHandler, TriggerServerEvent, MP, Util = nil, nil, nil, nil, nil, nil
  jsonEncode, jsonDecode, jsonReadFile, jsonWriteFile = encode, decode, read0, write0
  run(mode.AGAIN_S + mode.DARK_S + 6)
  h.eq(mode.active(), true) h.eq(P().money, 33, 'your own road waited')
  core.setOption('road', false) run(mode.DARK_S + 1)
  core.uiTrip('resume') run(mode.DARK_S + 3)
  h.eq(#errors, 0, errors[1])
end

-- A save of 0.4.0-alpha.1 with a car at the bottom of the world, or caught on its way down; one in a tunnel, one on a bridge, one where the ground isn't known.
function T.eb_oneThatFell()
  local function rec(z) return { name = 'Covet', shape = 'x.json', at = { x = 1, y = 2, z = z, h = z, qx = 0.4, qy = 0.2, qz = 0.6, qw = 0.6, shaped = true } } end
  local r = rec(0.26)
  h.eq(career.risen(r, 456, 0), true) h.near(r.at.z, 456.4, 1e-9) h.eq(r.shape, nil) h.near(r.at.qz ^ 2 + r.at.qw ^ 2, 1, 1e-9) h.eq(r.at.qx, 0) h.eq(r.at.shaped, nil)
  h.eq(career.risen(rec(157), 456, 0), true, 'on its way down')
  for _, c in ipairs({ { 400, 456, 399.6 }, { 455.7, 455.2, 455.2 }, { 470, 456, 469.5 }, { 2, 2.2, 1.8 }, { 300, nil, nil } }) do
    r = rec(c[1])
    h.eq(career.risen(r, c[2], c[3]), false, c[1]) h.eq(r.at.z, c[1]) h.eq(r.shape, 'x.json')
  end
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
