-- The outing end to end against the stubs, with stand-in vehicles (items, a car, the boat): the cooler carried to the
-- car and out again, a fish put in the car's cooler, selling from a parked car, a car gone from the map; the boat
-- pumped up, sat in, things on its deck, a lure towed behind it, stepping out, packed up; the goals met and paid.
local stubs = require('stubs')
local h = require('helpers')

-- a lake from y = 10 on (its surface at z 0, 3 m deep past a shelf), dry land before it 0.2 m up
stubs.waterBlock('pond', vec3(0, 60, 0), vec3(200, 100, 20))
stubs.groundAt = function(_, y) return y >= 12 and -3 or (y >= 10 and -0.45 or 0.2) end
getmetatable(vec3()).__div = getmetatable(vec3()).__div or function(a, b) return vec3(a.x / b, a.y / b, a.z / b) end
local now = 100
os.clockhp = function() return now end

local vehicles, nextVid = {}, 5000
local function vlist()
  local l = {}
  for _, o in pairs(vehicles) do l[#l + 1] = o end
  table.sort(l, function(a, b) return a.id < b.id end)
  return l
end
local function makeVehicle(model, pos, size, dir)
  nextVid = nextVid + 1
  local o = { id = nextVid, model = model, pos = vec3(pos), vel = vec3(0, 0, 0), cmds = {}, size = size,
    dir = dir or vec3(0, 1, 0) }
  function o:getId() return self.id end
  function o:getPosition() return vec3(self.pos) end
  function o:getVelocity() return vec3(self.vel) end
  function o:getDirectionVector() return vec3(self.dir) end
  function o:getDirectionVectorUp() return vec3(0, 0, 1) end
  function o:getJBeamFilename() return self.model end
  function o:getNodeCount() return 8 end
  function o:getNodePosition(i)
    local x, y, z = math.floor(i / 4) % 2, math.floor(i / 2) % 2, i % 2
    return vec3((x - 0.5) * self.size.x, (y - 0.5) * self.size.y, (z - 0.5) * self.size.z)
  end
  function o:queueLuaCommand(s)
    self.cmds[#self.cmds + 1] = s
    local x, y, z = s:match('%.hold%(([-%d.]+),([-%d.]+),([-%d.]+)')
    if not x then x, y, z = s:match('%.tether%(([-%d.]+),([-%d.]+),([-%d.]+)') end
    if x then self.pos = vec3(tonumber(x), tonumber(y), tonumber(z)) end
  end
  function o:getRefNodeId() return 0 end
  function o:setClusterPosRelRot(_, x, y, z) self.pos = vec3(x, y, z) end
  function o:applyClusterVelocityScaleAdd(_, _, x, y, z) self.pushed = vec3(x, y, z) end
  function o:delete() vehicles[self.id] = nil end
  function o:getSpawnWorldOOBB()
    local me = self
    return { getCenter = function() return vec3(me.pos) end, getHalfExtents = function() return me.size * 0.5 end,
      getAxis = function(_, i) return vec3(i == 0 and 1 or 0, i == 1 and 1 or 0, i == 2 and 1 or 0) end }
  end
  vehicles[o.id] = o
  return o
end
be.getObjectByID = function(_, id) return vehicles[id] end
be.getObjectCount = function() return #vlist() end
be.getObject = function(_, i) return vlist()[i + 1] end
be.enterVehicle = function() end
core_vehicles = {
  spawnNewVehicle = function(model, opts)
    if model == 'bfish_boat' then
      -- (its model's bow is its -Y: spawned turned round)
      return makeVehicle(model, opts.pos, vec3(1.7, 3.4, 0.5), opts.rot.fwd * -1)
    end
    return makeVehicle(model, opts.pos, vec3(0.3, 0.3, 0.3))
  end,
  getVehicleDetails = function() return { model = { Brand = 'Burnside', Name = 'Special' } } end,
}
local walkedTo
gameplay_walk = { setWalkingMode = function(_, pos) walkedTo = pos end }
local stubCreate = createObject
function createObject(class)
  local o = stubCreate(class)
  function o:setPosition(p) self.pos = vec3(p) end
  function o:postApply() end
  return o
end

local core = require('beamngFishing/core')
local boat = require('beamngFishing/boat')
local stow = require('beamngFishing/stow')
core.onExtensionLoaded()
local T = {}

local fwd = vec3(0, 1, 0)
core_camera.getForward = function() return vec3(fwd) end
local walkerVeh = getPlayerVehicle()
local seat                                              -- the boat's vehicle while sat in it
function getPlayerVehicle() return seat or walkerVeh end
local eyes = core_camera.getPosition
core_camera.getPosition = function() return seat and boat.eye(seat) or eyes() end

local function run(seconds, each)
  local dt = 1 / 30
  for _ = 1, math.floor(seconds / dt + 0.5) do
    if each and each() then return true end
    now = now + dt
    core.onUpdate(dt, dt)
    core.onPreRender(dt)
  end
  return false
end
local function lookAt(p) fwd = (p - core_camera.getPosition()):normalized() run(0.2) end
local function st() return (core.state()) end
local function P() return select(3, core.state()) end
local function I() return core._items end
local function itemOf(kind) for id, it in pairs(I().all()) do if it.kind == kind then return id, it end end end
local function hud() core.requestHud() return stubs.ui.BeamNGFishingHud end
local function view() core.requestProfile() return stubs.ui.BeamNGFishingProfile end
local function key(k) for _, e in ipairs(hud().itemKeys or {}) do if e.key == k then return e.text end end end
local function catch(id, value)
  return { id = id, name = id, kg = 0.4, value = value, tier = 'common', alive = 0, fresh = 1, time = 0 }
end
-- take hold of an item: the eyes on it, the button down
local function grab(id)
  lookAt(I().frame(id).centre)
  h.eq(st().lookItem, id, 'the item looked at')
  core.grabDown()
  h.eq(I().carried(), id, 'in the hands')
end

local car
function T.a_theCoolerIntoTheCar()
  stubs.player.pos = vec3(0, 0, 0)
  run(0.1)
  car = makeVehicle('burnside', vec3(4, 0, 1), vec3(2, 5.2, 1.6))
  core.uiBringCooler()
  local id = itemOf('cooler')
  assert(id, 'the cooler at your feet')
  grab(id)
  stubs.player.pos = vec3(1.6, -0.2, 0)               -- (carried over to the car)
  run(0.3)
  lookAt(car.pos)
  h.eq(key('E'), 'Put in the Burnside Special', 'the card says where it goes')
  local money = P().money
  core.take()
  h.eq(itemOf('cooler'), nil, 'no longer in the hands')
  h.eq(stow.find(P(), 'cooler'), 'burnside', 'in the car')
  h.eq(P().money, money + 15, 'the goal paid')
  h.eq(hud().goal.title, 'Pack the car', 'and shown')
  h.eq(st().drawErrors, nil, 'draw errors')
  -- (what the others on a server are told of it: what is drawn here, in the car's own frame)
  local outing, n = require('beamngFishing/outing'), 0
  if #require('beamngFishing/places').zones(car) > 0 then for _, t in ipairs(P().cars.burnside.things) do if t.at then n = n + 1 end end end
  local l = outing.packedFor(60)
  h.eq(#l, n)
  for _, e in ipairs(l) do h.eq(e.car, car.id) assert(e.kind and #e.pos == 3 and #e.y == 3 and #e.z == 3) end
  h.eq(#outing.packedFor(1), 0, 'too far off')
end

function T.b_aFishIntoItsCooler()
  local id = I().spawn('fish', catch('perch', 20), vec3(1.7, 0.6, 1.0), vec3(1, 0, 0))
  grab(id)
  lookAt(car.pos)
  core.take()
  h.eq(#P().cooler, 1, 'the fish in the cooler that is in the car')
  h.eq(itemOf('fish'), nil, 'out of the hands')
end

function T.c_whereItIsAndOutAgain()
  local v = view()
  assert(v.boxes[1].where:find('Burnside Special', 1, true), 'the tackle box says which car: ' .. tostring(v.boxes[1].where))
  h.eq(v.boxes[1].out, true, 'out, in the car')
  h.eq(v.cars[1].name, 'Burnside Special') h.eq(#v.cars[1].things, 1)
  run(0.2)
  h.eq(stubs.maps.BeamNGFishingCar, true, 'E and the wheel are the car\'s, hands empty')
  h.eq(stubs.maps.BeamNGFishingGrab, nil, 'the left mouse stays the game\'s: the doors')
  core.carUse()
  local id = itemOf('cooler')
  assert(id and I().carried() == id, 'the cooler in your hands')
  h.eq(next(P().cars), nil, 'the car empty')
  run(0.1)
  h.eq(stubs.maps.BeamNGFishingThrow, 'top', 'the right button throws: over the 3D view, which keeps it otherwise')
  h.eq(key('RMB'), 'Throw', 'and the card says so')
  core.take()
  h.eq(stow.find(P(), 'cooler'), 'burnside', 'and in again')
  run(0.1)
  h.eq(stubs.maps.BeamNGFishingThrow, nil, 'hands empty: the button is the view\'s again')
end

function T.d_aCarGoneFromTheMapGivesThingsBack()
  vehicles[car.id] = nil
  run(0.2)
  local v = view()
  assert(v.boxes[1].where:find('not on this map', 1, true), 'said so')
  h.eq(v.boxes[1].out, false, 'so it can be set down')
  core.uiBringBox('cooler')
  local id = itemOf('cooler')
  assert(id, 'the cooler at your feet')
  grab(id)
  core.throw()
  h.eq(I().carried(), nil, 'thrown')
  local x, y, z = vehicles[id].cmds[#vehicles[id].cmds]:match('release%(([-%d.]+),([-%d.]+),([-%d.]+)%)')
  assert(x and vec3(tonumber(x), tonumber(y), tonumber(z)):length() > 5, 'with some speed')
  h.eq(#P().cooler, 1, 'with the fish in it')
  h.eq(next(P().cars), nil, 'no longer in that car')
end

function T.e_theBoatPumpedUp()
  stubs.player.pos = vec3(0, 0, 0)
  P().money = 500
  core.uiBuy('camp', 'boat')
  local id = itemOf('boat')
  assert(id, 'its bag set down')
  lookAt(I().frame(id).centre)
  h.eq(key('E'), 'Put away', 'no water near: nothing to pump it up for')
  stubs.player.pos = vec3(0, 8, 0)
  vehicles[id].pos = vec3(0.6, 8.8, 0.35)
  run(1.2)
  lookAt(I().frame(id).centre)
  h.eq(key('E'), 'Inflate', 'by the water')
  core.take()
  run(1)
  assert(hud().dig and hud().dig > 0, 'the pumping shown')
  run(boat.PUMP_S + 0.5)
  assert(boat.out(), 'the boat in the world')
  h.eq(itemOf('boat'), nil, 'its bag gone')
  assert(boat.out():getPosition().y > 10, 'on the water')
  assert(#boat.out().cmds > 0 and boat.out().cmds[#boat.out().cmds]:find('c.water', 1, true), 'told where the water is')
end

function T.f_satInItThingsGoOnItsDeck()
  local o = boat.out()
  o.pos = vec3(0, 40, 0)
  o.dir = vec3(0, 1, 0)
  seat, fwd = o, vec3(0, 1, 0)
  run(0.3)
  h.eq(stubs.maps.BeamNGFishingBoat, true, 'F is the boat\'s')
  h.eq(stubs.blocked.beamngFishingBoatExit, true, 'the game\'s own way out off')
  h.eq(stubs.canvas.locked, true, 'looking round with the mouse')
  h.eq(hud().boat.depth, 3, 'the sounder: the depth')
  local id = I().spawn('fish', catch('pike', 30), vec3(0.1, 40.6, 0.5), vec3(0, 1, 0))
  run(0.4)
  local it = I().get(id)
  assert(it and it.tether and it.tether.deck, 'let go of over the deck: aboard')
  local place = I().frame(id).centre - o.pos            -- (its place on the deck: kept wherever the boat goes)
  local function kept(what) h.near((I().frame(id).centre - o.pos - place):length(), 0, 0.05, what) end
  o.vel = vec3(0, 5, 0)
  run(1, function() o.pos = o.pos + vec3(0, 5 / 30, 0) end)
  kept('it rides along at speed')
  o.vel = vec3(0, 0, 0)
  o.pos = vec3(0, 42, 0)
  run(0.3)
  kept('recovered a few metres off: along with it')
  assert(I().get(id), 'and did not swim off')
  o.pos = vec3(0, 60, 0)                                -- (put somewhere else at once: a reset, a teleport)
  run(0.2)
  kept('teleported: along with it')
  local item = vehicles[id]                             -- (BeamNG.Earth moves its origin: both at once, at speed)
  o.vel, item.pushed = vec3(0, 5, 0), nil
  o.pos, item.pos = o.pos + vec3(0, -15, 0), item.pos + vec3(0, -15, 0)
  run(0.1)
  h.eq(item.pushed, nil, 'the origin moved: nothing to put back, its speed kept')
  h.eq(I().get(id).tether.deck, true, 'still tied')
  o.vel = vec3(0, 0, 0)
  h.eq(I().get(id).tether.deck, true, 'still tied')
  o.pos = vec3(0, 42, 0)
  run(0.2)
  core.boatOut()
  h.eq(walkedTo, nil, 'too deep to step out')
end

function T.g_aLureTowedBehind()
  P().baits.spinner, P().bait = 3, 'spinner'
  core.toggleRod()
  core.actionDown() run(0.6) core.actionUp()
  run(2.5, function() return st().phase == 'waiting' end)
  h.eq(st().phase, 'waiting', 'the line out')
  local o, y0 = boat.out(), st().spot.y
  st().wait = 1e6
  o.vel = vec3(0, -1.2, 0)
  -- (the boat runs back away from it)
  local dt = 1 / 30
  run(3, function() o.pos = o.pos + vec3(0, -1.2 * dt, 0) end)
  h.eq(st().trolling, true, 'it fishes on the move')
  assert(st().spot.y < y0 - 2, 'towed along: ' .. st().spot.y .. ' from ' .. y0)
  h.eq(hud().trolling, true, 'the HUD knows')
  o.vel = vec3(0, -5, 0)
  run(2)
  h.eq(st().phase, 'ready', 'too fast: the line comes in')
  o.vel = vec3(0, 0, 0)
  core.toggleRod()
  h.eq(st().drawErrors, nil, 'draw errors')
end

function T.h_outOfItAndPackedUp()
  local o = boat.out()
  o.pos = vec3(0, 13.5, 0)
  fwd = vec3(0, -1, 0)
  run(0.2)
  core.boatOut()
  assert(walkedTo and walkedTo.y < 12, 'onto the shelf')
  seat = nil
  stubs.player.pos = vec3(0, 10.6, 0)
  run(0.3)
  h.eq(stubs.maps.BeamNGFishingBoat, nil, 'F the game\'s again')
  h.eq(stubs.blocked.beamngFishingBoatExit, false)
  lookAt(o.pos)
  h.eq(st().lookBoat, true, 'the boat looked at')
  h.eq(key('E'), nil, 'a fish still in it: not packed up')
  core.take()
  assert(boat.out() and not boat.working(), 'things in it: it stays')
  local fish = itemOf('fish')
  I().remove(fish)
  -- hauled about: a click takes hold of it, wherever you look then, and the next lets go
  lookAt(o.pos)
  h.eq(key('LMB'), 'Pull')
  core.grabDown() core.grabUp()
  h.eq(st().hauling, true) h.eq(key('LMB'), 'Let go') h.eq(key('E'), nil)
  local at = fwd
  fwd = vec3(at.x + 0.7 * at.y, at.y - 0.7 * at.x, 0.2):normalized() run(0.1)
  h.eq(st().lookBoat, true, 'still yours') h.eq(stubs.maps.BeamNGFishingGrab, true, 'the button heard')
  core.grabDown() core.grabUp()
  h.eq(st().hauling, nil)
  fwd = at
  lookAt(o.pos)
  h.eq(key('E'), 'Pack up')
  core.take()
  run(boat.PACK_S + 0.5)
  h.eq(boat.out(), nil, 'the boat gone')
  assert(itemOf('boat'), 'its bag set down')
end

function T.i_soldFromAParkedCar()
  local p = P()
  p.cars = {}
  stow.put(p, 'burnside', 'Burnside Special', { kind = 'fish', c = catch('carp', 40) }, 500)
  car = makeVehicle('burnside', vec3(4, 0, 1), vec3(2, 5.2, 1.6))
  local outing = require('beamngFishing/outing')
  local function dist(at) return (at - vec3(0, 0, 0)):length() end
  local list = outing.fishParked(dist)
  h.eq(#list, 1, 'the fish in the boot counts at the stall')
  h.eq(outing.takeFish(list[1].key, list[1].index, {}), false, 'only that very fish')
  h.eq(outing.takeFish(list[1].key, list[1].index, list[1].c), true)
  h.eq(next(p.cars), nil, 'gone from the car')
  car.pos = vec3(60, 0, 1)
  stow.put(p, 'burnside', 'Burnside Special', { kind = 'cooler' }, 500)
  h.eq(outing.boxParked('cooler', dist), false, 'parked too far off')
end

function T.j_goalsFollowTheEvents()
  local p = P()
  h.eq(view().goals.all, #require('beamngFishing/goals').LIST)
  assert(view().goals.done >= 1, 'some met on the way')
  local money = p.money
  require('beamngFishing/outing').caught({ afloat = true, troll = true })
  h.eq(p.money, money + 120, 'from the boat and trolling: both paid')
  require('beamngFishing/outing').caught({ afloat = true })
  h.eq(p.money, money + 120, 'once')
end

function T.k_theLevelEnds()
  core.onClientEndMission()
  h.eq(stubs.blocked.beamngFishingBoatExit, false, 'nothing left blocked')
  h.eq(P().camp.boat, 1, 'the boat back in the bag')
end

-- The inventory (bag.lua): what it shows, and a thing moved between the backpack, the ground, the cooler and the car.
local bag = require('beamngFishing/bag')
local pockets = require('beamngFishing/pockets')
local profile = require('beamngFishing/profile')
local function side(id) for _, s in ipairs(view().inv.sides) do if s.id == id then return s end end end
local function inPack(kind) for _, e in ipairs(view().inv.pack) do if e.kind == kind then return e end end end

function T.l_theInventoryShowsWhatIsThere()
  I().clearOrphans()
  for id in pairs(I().all()) do I().remove(id) end
  stubs.player.pos = vec3(0, 0, 0)
  local p = P()
  p.cars, p.pack, p.cooler, p.dropped, p.camp, p.boxes.freezer.owned = {}, {}, {}, {}, { lantern = 1 }, true
  run(0.3)
  core.menuOpened(true)
  local v = view()
  assert(v.inv, 'the inventory with the menu open')
  h.eq(inPack('cooler') ~= nil, true, 'the cooler is on your back')
  h.eq(inPack('lantern'), nil)
  h.eq(inPack('camp').name, 'Storm lantern')
  h.eq(v.inv.hand.ref, p.rod, 'the rod')
  h.eq(side('box:cooler').note:find('in the backpack', 1, true), 1)
  h.eq(v.inv.far[1], 'freezer', 'nobody carries the freezer')
  h.eq(side('car:burnside'), nil, 'no car near')
end

function T.m_movedAboutNothingIsLost()
  local p = P()
  car = makeVehicle('burnside', vec3(2.6, 0, 1), vec3(2, 5.2, 1.6))
  run(0.2)
  h.eq(side('car:burnside').name, 'Burnside Special', 'the car you stand at')
  local c = catch('perch', 20)
  pockets.put(p, nil, { kind = 'fish', c = c })
  h.eq(core.uiMove('bag', inPack('fish').id, 'box:cooler'), true)
  h.eq(p.cooler[1], c, 'in the cooler on your back')
  h.eq(core.uiMove('box:cooler', '1', 'ground'), true)
  h.eq(#p.cooler, 0)
  local id = itemOf('fish')
  h.eq(I().get(id).data, c, 'the same fish on the ground')
  h.eq(core.uiMove('ground', tostring(id), 'car:burnside'), true)
  h.eq(itemOf('fish'), nil)
  h.eq(stow.things(p, 'burnside')[1].c, c, 'in the car')
  h.eq(core.uiMove('car:burnside', '1', 'bag'), true)
  h.eq(#pockets.fish(p), 1, 'and back')
  h.eq(core.uiMove('bag', 'packed:cooler', 'car:burnside'), true)
  h.eq(stow.find(p, 'cooler'), 'burnside')
  h.eq(inPack('cooler'), nil)
  assert(side('box:cooler').note:find('in the Burnside', 1, true), 'its fish still within reach')
  -- tackle, camp gear
  h.eq(core.uiMove('bag', 'bait:worm', 'car:burnside'), true)
  h.eq(p.baits.worm, 0)
  h.eq(#p.dropped, 0, 'it does not lie about as well')
  h.eq(core.uiMove('car:burnside', '2', 'bag'), true)
  assert(p.baits.worm > 0, 'the worms back')
  h.eq(core.uiMove('bag', 'camp:lantern', 'ground'), true)
  assert(itemOf('lantern'), 'set down')
  h.eq(core.uiMove('ground', tostring((itemOf('lantern'))), 'bag'), true)
  h.eq(p.camp.lantern, 1)
end

-- From the driver's seat: your backpack, and the boot and the seats of that car; not the ground, nor another car.
function T.mab_fromTheSeat()
  local other = makeVehicle('pickup', vec3(0, 2.5, 1), vec3(2, 5, 1.6))
  local ground = I().spawn('fish', catch('perch', 5), vec3(0.5, 0.5, 0.2), vec3(0, 1, 0))
  run(0.2)
  assert(side('ground') and side('car:pickup'), 'on foot: both')
  seat = car
  run(0.2)
  h.eq(side('car:burnside').note, 'you are inside') h.eq(side('car:pickup'), nil) h.eq(side('ground'), nil)
  h.eq(core.uiMove('bag', 'camp:lantern', 'car:burnside'), true, 'out of the backpack onto a seat')
  local n
  for i, t in ipairs(stow.things(P(), 'burnside')) do if t.rec and t.rec.id == 'lantern' then n = i end end
  h.eq(core.uiMove('car:burnside', tostring(n), 'bag'), true, 'and back') h.eq(P().camp.lantern, 1)
  local ok = core.uiMove('bag', 'camp:lantern', 'ground')
  h.eq(ok ~= true, true, 'nothing out of the window') h.eq(P().camp.lantern, 1, 'still there')
  h.eq(core.uiMove('ground', tostring(ground), 'bag') ~= true, true, 'nor anything in through it')
  seat = nil
  I().remove(ground)
  other:delete()
  run(0.2)
end

-- A car on the screen: the big things under where they lie, the small ones on one page of squares, sorted when you ask.
function T.ma_twoHalvesOfACar()
  local p = P()
  p.camp.chair, p.camp.mug, p.camp.oiler = 1, 2, 1
  h.eq(core.uiMove('bag', 'camp:chair', 'car:burnside#grid.1.1'), true, 'a big one put down on the squares: it lies in the car all the same')
  h.eq(core.uiMove('bag', 'camp:mug', 'car:burnside#grid.6.2'), true) h.eq(core.uiMove('bag', 'camp:mug', 'car:burnside#boot'), true) h.eq(core.uiMove('bag', 'camp:oiler', 'car:burnside'), true)
  local function find(list, name) for _, e in ipairs(list) do if e.name == name then return e end end end
  local s = side('car:burnside')
  h.eq(s.comps[1].id, 'grid') h.eq(#s.comps, 1) h.eq(s.comps[1].cols, 13)
  local chair = find(s.big[1].items, 'Folding chair')
  assert(chair, 'a card for the chair') h.eq(chair.x, nil, 'no place told') assert(find(s.big[1].items, 'Bucket') or stow.find(p, 'cooler') == nil)
  h.eq(find(s.items, 'Folding chair'), nil)
  local mugs = {}
  for _, e in ipairs(s.items) do h.eq(e.comp, 'grid') if e.name == 'Travel mug' then mugs[#mugs + 1] = e end end
  h.eq(#mugs, 2) h.eq(mugs[1].x .. '.' .. mugs[1].y, '6.2', 'where it was put') assert(mugs[2].x ~= 6 or mugs[2].y ~= 2)
  local kg = 0
  for _, t in ipairs(stow.things(p, 'burnside')) do kg = kg + require('beamngFishing/outing').massOf(p, t) end
  h.eq(s.load, string.format('%.1f kg loaded', kg)) h.eq(require('beamngFishing/outing').kgText(303.96), '304 kg')
  -- to other squares, to taken ones, and sorted
  h.eq(core.uiMove('car:burnside', mugs[1].id, 'car:burnside#grid.10.5'), true)
  local again = side('car:burnside')
  h.eq(again.comps[1].rows, 4, 'one row more, no hole of rows') h.eq(core.uiSort('car:burnside'), true) h.eq(side('car:burnside').comps[1].rows, 3)
  h.eq(core.uiSort('car:nothere'), false)
  -- a big one dragged onto the squares of its own car stays where it is
  local at = nil
  for _, t in ipairs(stow.things(p, 'burnside')) do if t.rec and t.rec.id == 'chair' then at = t.at end end
  h.eq(core.uiMove('car:burnside', chair.id, 'car:burnside#grid.3.3'), true)
  for _, t in ipairs(stow.things(p, 'burnside')) do if t.rec and t.rec.id == 'chair' then h.eq(t.at, at) end end
  -- back into the backpack, the last ones first
  for i = #stow.things(p, 'burnside'), 1, -1 do
    local r = stow.things(p, 'burnside')[i].rec
    if r and r.kind == 'camp' then h.eq(core.uiMove('car:burnside', tostring(i), 'bag'), true) end
  end
  h.eq(p.camp.chair, 1) h.eq(p.camp.mug, 2) assert(inPack('oiler') or p.camp.oiler == 1 or #p.pack > 0)
  p.camp.chair, p.camp.mug, p.camp.oiler = nil, nil, nil
end

function T.ma_partOfAPack()
  local p = P()
  p.baits.worm = 12
  h.eq(core.uiMove('bag', 'bait:worm', 'ground', 5), true)
  h.eq(p.baits.worm, 7, 'the rest stays with you')
  local id, it = itemOf('pack')
  h.eq(it.data.count, 5)
  h.eq(core.uiMove('ground', tostring(id), 'car:burnside', 2), true)
  h.eq(it.data.count, 3, 'part of what lies there')
  h.eq(core.uiMove('ground', tostring(id), 'car:burnside'), true, 'the rest onto it')
  local things = stow.things(p, 'burnside')
  h.eq(things[#things].rec.count, 5, 'one pack in the car')
  h.eq(#p.dropped, 0)
  h.eq(core.uiMove('car:burnside', tostring(#things), 'car:nothere', 2), false)
  local e
  for _, i in ipairs(side('car:burnside').items) do if i.id == tostring(#things) then e = i end end
  h.eq(e.comp, 'grid') assert(e.x >= 1 and e.y >= 1)
  h.eq(things[#things].rec.count, 5, 'refused: whole again')
  h.eq(#p.dropped, 0)
  h.eq(core.uiMove('car:burnside', tostring(#things), 'bag'), true)
  h.eq(p.baits.worm, 12, 'none lost')
  p.ice = 3
  h.eq(core.uiMove('bag', 'ice:ice', 'ground', 2), true)
  h.eq(p.ice, 1)
  h.eq(#p.dropped, 2, 'two bags on the ground')
  for i in pairs(I().all()) do local d = I().get(i) if d.kind == 'ice' then core.uiMove('ground', tostring(i), 'bag') end end
  h.eq(p.ice, 3)
end

function T.n_whatCannotGoStays()
  local p = P()
  h.eq(core.uiMove('bag', 'rod:' .. p.rod, 'ground'), false, 'the last rod stays with you')
  assert(p.rods[p.rod])
  local worms = p.baits.worm
  p.camp.boat = 1
  h.eq(core.uiMove('bag', 'camp:boat', 'box:cooler'), false, 'no boat in the cooler')
  h.eq(p.camp.boat, 1)
  p.camp.boat = nil
  h.eq(core.uiMove('bag', 'bait:worm', 'box:cooler#tray.3.1', 2), true, 'worms in its tackle tray')
  h.eq(p.baits.worm, worms - 2)
  h.eq(p.tray.things[1].slot.x, 3, 'where they were dropped')
  h.eq(core.uiMove('box:cooler', 't1', 'box:cooler#tray.5.1'), true)
  h.eq(p.tray.things[1].slot.x, 5, 'and moved')
  local e
  for _, i in ipairs(side('box:cooler').items) do if i.id == 't1' then e = i end end
  h.eq(e.comp, 'tray') h.eq(e.count, 2)
  h.eq(core.uiMove('box:cooler', 't1', 'car:nothere'), false)
  h.eq(#p.tray.things, 1, 'back in the tray')
  h.eq(core.uiMove('box:cooler', 't1', 'bag'), true)
  h.eq(p.baits.worm, worms)
  h.eq(#p.dropped, 0)
  local big = catch('wels', 90)
  big.kg = 50
  I().spawn('fish', big, vec3(0.5, 0.8, 1), vec3(1, 0, 0))
  run(0.1)
  local id = itemOf('fish')
  h.eq(core.uiMove('ground', tostring(id), 'box:cooler'), false, 'too big for it')
  h.eq(I().get(id).data, big, 'still lying there')
  p.pack[#p.pack + 1] = { id = 'f999', t = { kind = 'fish', c = catch('carp', 5) } }
  p.pack[#p.pack].t.c.kg = 100
  h.eq(core.uiMove('ground', tostring(id), 'bag'), false, 'too heavy with the rest')
  assert(view().error == nil, 'the word on it is said once')
  h.eq(core.uiMove('car:nothere', '1', 'bag'), false)
  local money = p.money
  h.eq(core.uiMove('ground', tostring(id), 'shop'), true, 'a map that can have no market: sold where you are')
  assert(p.money > money) h.eq(I().get(id), nil)
end

-- A reel: bought, put on the rod you use, the other one back in the backpack; and by hand, onto a rod lying there.
function T.na_aReelOntoTheRod()
  local p = P()
  p.reels, p.mounted, p.rods.carbon = { swift = 1 }, {}, true
  h.eq(view().inv.reel.ref, nil)
  h.eq(view().inv.reel.name, 'Penny 2000', 'the one on the rod in use')
  h.eq(view().inv.hand.icon, 'rod_starter_penny')
  h.eq(core.uiMove('bag', 'bait:worm', 'reel'), false, 'only a reel goes there')
  h.eq(core.uiMove('bag', 'reel:swift', 'reel'), true)
  h.eq(view().inv.reel.name, 'Swift 3000')
  h.eq(view().inv.hand.icon, 'rod_starter_swift')
  h.eq(view().inv.holds, '3 kg', 'the rod is the weaker one')
  h.eq(p.reels.penny, 1)
  h.eq(inPack('reel').name, 'Penny 2000', 'the old one in the backpack')
  h.eq(core.uiMove('bag', 'reel:penny', 'ground'), true)
  local id = itemOf('reel')
  h.eq(I().get(id).data.id, 'penny', 'a thing on the ground')
  h.eq(core.uiMove('ground', tostring(id), 'reel'), true, 'from there onto the rod')
  h.eq(profile.reelOn(p), 'penny')
  h.eq(p.reels.swift, 1)
  h.eq(core.uiMove('bag', 'reel:swift', 'box:cooler'), true, 'small enough for the tackle tray')
  h.eq(core.uiMove('box:cooler', 't1', 'bag'), true)
  h.eq(p.reels.swift, 1)
  -- by hand
  core.menuOpened(false)
  h.eq(core.uiMove('bag', 'rod:carbon', 'ground'), true)
  local rod = itemOf('rod')
  h.eq(I().get(rod).data.reel, 'swift', 'lying there with its own')
  p.reels.ox = 1
  h.eq(core.uiHold('bag', 'reel:ox'), true)
  local reel = I().carried()
  h.eq(I().get(reel).data.id, 'ox')
  st().lookItem = rod
  h.eq(key('E'), 'Put on Carbon Pro')
  core.take()
  h.eq(profile.reelOn(p, 'carbon'), 'ox', 'on it')
  h.eq(I().get((itemOf('rod'))).data.reel, 'ox', 'and to be seen')
  h.eq(I().get(I().carried()).data.id, 'swift', 'the other one in your hands')
  core.putAway()
  h.eq(p.reels.swift, 2, 'Z: in the backpack')
  h.eq(core.uiMove('ground', tostring((itemOf('rod'))), 'bag'), true)
  h.eq(profile.reelOn(p, 'carbon'), 'ox', 'it stays on')
  h.eq(#p.dropped, 0, 'nothing left behind')
  p.reels, p.mounted, p.rods.carbon = {}, {}, nil
  core.menuOpened(true)
end

function T.o_intoTheHands()
  local p = P()
  local n = #p.pack
  h.eq(core.uiHold('bag', 'packed:f999'), true)
  h.eq(#p.pack, n - 1)
  h.eq(I().carried(), (itemOf('fish')), 'in your hands')
  core.menuOpened(false)
  core.take()
  h.eq(#p.pack, n - 1, 'E puts nothing away')
  core.putAway()
  h.eq(#p.pack, n, 'Z: in the backpack again')
  h.eq(itemOf('fish'), nil)
  core.menuOpened(false)
end

local function slotOf(kind, id) return profile.slotOf(P(), kind, id) end

-- (a jack or a lantern off the ground is on the hotbar, and in your hands it keeps its slot there)
function T.p_theHotbarAndTheHands()
  local p = P()
  if I().carried() then core.dropHeld() end
  for id in pairs(I().all()) do I().remove(id) end
  p.pack, p.camp, p.hotbar, p.had, p.places = {}, {}, { { kind = 'rod', id = 'starter' }, false, false, false, false, false, false, false }, { camp = true, ['rod:starter'] = true }, {}
  p.baits, p.ice = {}, 0
  profile.syncHotbar(p)
  p.camp.lantern, p.camp.chair = 1, 1
  core.uiSetDownCamp('lantern')
  local id = itemOf('lantern')
  profile.syncHotbar(p)
  local chair = slotOf('camp', 'chair')
  assert(chair, 'the chair, new in the bag, has a slot')
  I().pickUp(id)
  h.eq(core.home(), nil, 'off the ground: no slot of its own')
  core.putAway()
  h.eq(st().banner:match('^[^:]+: slot (%d)$'), tostring(slotOf('camp', 'lantern')), 'the word says which slot')
  local n = slotOf('camp', 'lantern')
  core.slot(n)
  h.eq(I().get(I().carried()).kind, 'lantern', 'in your hands')
  local bar = core.hotbar()
  h.eq(bar[n].held, true, 'its slot is kept') h.eq(bar[n].name, require('beamngFishing/camp').gear('lantern').name) h.eq(bar[n].icon, 'camp_lantern')
  p.camp.wood = 1
  bar = core.hotbar()
  h.eq(bar[n].held, true, 'nothing else goes there') assert(slotOf('camp', 'wood') and slotOf('camp', 'wood') ~= n)
  core.take()
  h.eq(I().get(I().carried()).data.lit, true, 'E lights it in your hands')
  core.slot(n)
  h.eq(I().carried(), nil, 'its own number again: away') h.eq(slotOf('camp', 'lantern'), n)
  -- another number: that one instead
  core.slot(n)
  core.slot(chair)
  h.eq(I().get(I().carried()).kind, 'chair', 'the chair instead') h.eq(slotOf('camp', 'lantern'), n, 'the lantern back in its place')
  -- an empty number: it lives there from now on
  local free
  for i = 1, 8 do if core.hotbar()[i].empty then free = i end end
  core.slot(free)
  h.eq(slotOf('camp', 'chair'), free) h.eq(core.hotbar()[chair].empty, true)
  -- set down, it's gone from the bar; taken again, it's where it was
  core.slot(n)
  core.grabDown() core.grabUp()
  h.eq(I().carried(), nil, 'let go') h.eq(core.hotbar()[n].empty, true, 'its slot empty')
  p.camp.wood = 2
  st().lookItem = itemOf('lantern')
  I().get(itemOf('lantern')).data.lit = nil
  I().pickUp(itemOf('lantern'))
  core.putAway()
  h.eq(slotOf('camp', 'lantern'), n, 'the slot it had')
  -- the rod: Z as well
  core.toggleRod()
  h.eq(st().phase, 'ready')
  core.putAway()
  h.eq(st().phase, 'off')
end

function T.q_theHandsInTheInventory()
  local p = P()
  local n = slotOf('camp', 'lantern')
  core.slot(n)
  local id = I().carried()
  core.menuOpened(true)
  local inv = view().inv
  h.eq(inv.held.id, tostring(id)) h.eq(inv.held.src, 'held')
  for _, s in ipairs(inv.sides) do for _, it in ipairs(s.items) do assert(not (s.id == 'ground' and it.id == tostring(id)), 'not on the ground as well') end end
  h.eq(core.uiMove('held', tostring(id), 'bag'), true)
  h.eq(I().carried(), nil) h.eq(slotOf('camp', 'lantern'), n, 'back on its slot')
  h.eq(core.uiHold('bag', 'camp:lantern'), true)
  h.eq(core.home(), n, 'out of the bag: its slot kept too')
  core.menuOpened(true)
  h.eq(core.uiHold('bag', 'camp:chair'), true, 'hands full: changed over')
  h.eq(I().get(I().carried()).kind, 'chair') h.eq(p.camp.lantern, 1)
  core.menuOpened(true)
  local free
  for i = 1, 8 do if core.hotbar()[i].empty then free = i end end
  h.eq(core.uiStow(free), true) h.eq(slotOf('camp', 'chair'), free)
  core.uiHold('bag', 'camp:chair')
  core.menuOpened(true)
  h.eq(core.uiMove('held', tostring(I().carried()), 'ground'), true)
  h.eq(I().carried(), nil) assert(itemOf('chair'), 'let go of, on the ground')
  core.menuOpened(false)
end

-- (24 December 2026: a wheel in a player's hands, R pressed once: the mouse went on turning it till it was dropped)
function T.r_letGoOfRItStopsTurning()
  local maps = require('stubs').maps
  core.uiSetDownCamp('chair')
  I().pickUp(itemOf('chair'))
  core.rotateMode(true)
  h.eq(maps.BeamNGFishingRotate ~= nil, true, 'any thing') core.rotateMode(false) h.eq(maps.BeamNGFishingRotate, nil)
  local turns, wheel = true, 0
  local tool = { kinds = { chair = true }, turns = function() return turns end, resize = function() wheel = wheel + 1 end }
  core.hands.register(tool)
  core.rotateMode(true)
  h.eq(maps.BeamNGFishingRotate ~= nil, true, 'a part off a car: a tool that turns')
  core.rotateMode(false)
  h.eq(maps.BeamNGFishingRotate, nil, 'and stops when R is let go')
  core.holdReach(1) h.eq(wheel, 0, 'the wheel holds it farther')
  turns = false
  core.rotateMode(true)
  h.eq(maps.BeamNGFishingRotate, nil, 'one held to its work stays as it is')
  core.holdReach(1) h.eq(wheel, 1)
  core.hands.unregister(tool)
  I().drop()
end

-- One truth: what comes to rest in the boot is in the car, just there; what's in the car is there to see, and nowhere twice.
core_vehicle_manager = core_vehicle_manager or { getVehicleData = function() end }        -- (a part in the hands asks what is on the cars near by)
local van
local function shown(id) core.menuOpened(true) local s = side(id) core.menuOpened(false) return s end
local function bootOf(o)
  local places = require('beamngFishing/places')
  local zones, z = places.zones, places.boxZones({ { x = 0, y = 1.5, z = -0.3, size = 'XL' } })
  places.zones = function(q) if q == o then return z end return zones(q) end
  return places, z
end
local function settle(id, at) vehicles[id].pos = vec3(at) run(2.5) end

function T.s_letGoOfInTheBoot()
  local p = P()
  if I().carried() then core.dropHeld() end
  for id in pairs(I().all()) do I().remove(id) end
  p.pack, p.cars, p.dropped = {}, {}, {}
  stubs.player.pos = vec3(0, 0, 0)
  van = makeVehicle('van', vec3(0, 3.4, 0.9), vec3(2, 4.4, 1.6), vec3(0, 1, 0))
  local places = bootOf(van)
  p.camp.jerrycan = nil
  local rec = profile.record(p, 'camp', 'chair')
  h.eq(#p.dropped, 1)
  local id = I().spawn('chair', rec, vec3(0.1, 2.0, 1.0), vec3(1, 0, 0))
  settle(id, vec3(0.1, 1.9, 0.75))
  h.eq(#stow.things(p, 'van'), 1, 'in the car') h.eq(I().get(id), nil, 'and no longer a thing beside it') h.eq(#p.dropped, 0)
  local t = stow.things(p, 'van')[1]
  h.eq(t.rec, rec) h.near(t.at.x, 0.1 * -1, 0.1) h.near(t.at.z, -0.3, 1e-6, 'on the floor') h.eq(t.slot.c, 'boot')
  h.eq(st().banner, 'Folding chair in the Burnside Special')
  local f = places.frame(van)
  local look = places.look(t)
  local pos = places.toWorld(f, (places.pose(look, t.at)))
  local b = look.box
  assert((pos - vec3(0.1, 1.9, 0.75)):length() < 0.6, 'seen where it lay: ' .. tostring(pos.x) .. ' ' .. tostring(pos.y) .. ' ' .. tostring(pos.z) .. ' ' .. b[6])
  local s = shown('car:van')
  h.eq(s.big[1].name, 'In the trunk') h.eq(s.big[1].items[1].name, 'Folding chair') h.eq(#s.items, 0) h.eq(#shown('ground').items, 0, 'the inventory has it once')
  -- on the roof it's only tied, on the road it lies there
  local roof = I().spawn('lantern', profile.record(p, 'camp', 'lantern'), vec3(0, 3.0, 2.4), vec3(1, 0, 0))
  settle(roof, vec3(0, 3.0, 1.95))
  assert(I().get(roof) and I().get(roof).tether, 'on the roof: tied, and free to fall') h.eq(#stow.things(p, 'van'), 1)
  I().remove(roof)
  -- a fish, alive or not: gone from sight at once, among the small things; nothing of it lies between the big ones
  local c = catch('perch', 5)
  c.alive = 9999
  local fish = I().spawn('fish', c, vec3(-0.3, 2.0, 0.9), vec3(1, 0, 0))
  vehicles[fish].pos = vec3(-0.3, 2.0, 0.85)
  run(0.05)
  h.eq(I().get(fish), nil) h.eq(#stow.things(p, 'van'), 2) h.eq(stow.things(p, 'van')[2].c, c) h.eq(stow.things(p, 'van')[2].at, nil) h.eq(stow.things(p, 'van')[2].slot.c, 'grid')
  -- out again, by hand as off the ground
  lookAt(places.toWorld(places.frame(van), { t.at.x, t.at.y, t.at.z + t.at.h / 2 }))
  s = core._hud()
  h.eq(s.target.name, 'Folding chair', 'the thing itself has the card') h.eq(s.target.detail, 'in the Burnside Special') h.eq(s.itemKeys[1].text, 'Take out')
  h.eq(s.itemKeys[#s.itemKeys].key, 'I', 'and the way to see it all')
  core.grabDown()
  h.eq(I().get(I().carried()).data, rec, 'the left mouse: in your hands') h.eq(#stow.things(p, 'van'), 1)
  core.grabUp()
  h.eq(I().get(I().carried()).data, rec, 'and they stay there')
  -- the next click, your eyes in the boot still: back in it
  run(0.5)
  h.eq(key('LMB'), 'Put in the Burnside Special')
  core.grabDown() core.grabUp()
  h.eq(I().carried(), nil) h.eq(#stow.things(p, 'van'), 2)
  for i in pairs(I().all()) do I().remove(i) end
end

-- A part off a car shows its own metal while you look at it: a thing of the car's all the same, once in the inventory, once in the save.
function T.sa_aPartWithABody()
  local p = P()
  p.cars, p.dropped = {}, {}
  local rec = profile.record(p, 'camp', 'part')
  rec.unit, rec.name, rec.kg, rec.half, rec.look, rec.model = 'radiator', 'Radiator', 6, { 0.3, 0.05, 0.22 }, { { mesh = 'x' } }, 'covet'
  local id = I().spawn('part', rec, vec3(0, 2.0, 1.0), vec3(1, 0, 0))
  settle(id, vec3(0, 1.9, 0.75))
  local t = stow.things(p, 'van')[1]
  assert(t and t.rec == rec, 'in the car') assert(I().get(id) and I().get(id).inCar == 'van', 'and still seen as it is') h.eq(#p.dropped, 0)
  h.eq(#require('beamngFishing/outing').packedFor(60), 0, 'not shown twice to the others')
  h.eq(#shown('ground').items, 0) h.eq(shown('car:van').big[1].items[1].name, 'Radiator')
  -- picked up it's out of the car, let go of on the road it stays there
  lookAt(I().frame(id).centre)
  h.eq(st().lookItem, nil, 'the car\'s, not a thing beside it')
  core.carUse()
  h.eq(I().carried(), id, 'the very same') h.eq(#stow.things(p, 'van'), 0) h.eq(#p.dropped, 1)
  -- (put down, the right mouse, where you look: in the boot, the very same thing, though its middle is out here with you; a ghost, it pushes nothing)
  lookAt(vec3(0.2, 1.9, 0.62))
  core.throw()
  h.eq(I().carried(), nil) h.eq(#stow.things(p, 'van'), 1, 'back in') h.eq(#p.dropped, 0)
  local it, q = I().get(id), stow.things(p, 'van')[1]
  h.eq(it.inCar, 'van') h.eq(it.air, true) assert(it.tether.lift) h.eq(q.rec, rec)
  local lies = require('beamngFishing/places').toWorld(require('beamngFishing/places').frame(van), { q.at.x, q.at.y, q.at.z })
  assert(math.abs(lies.x - 0.2) < 0.25 and math.abs(lies.y - 1.9) < 0.25, 'where you looked: ' .. lies.x .. ' ' .. lies.y)
  local function lookAtIt()
    local u = stow.things(p, 'van')[1].at
    lookAt(require('beamngFishing/places').toWorld(require('beamngFishing/places').frame(van), { u.x, u.y, u.z + u.h / 2 }))
  end
  -- E does the same; let go of over the road it lies on the road
  lookAtIt() core.carUse() h.eq(I().carried(), id) h.eq(#stow.things(p, 'van'), 0)
  lookAt(vec3(0.2, 1.9, 0.62)) core.carUse()
  h.eq(I().carried(), nil) h.eq(I().get(id).inCar, 'van') h.eq(#stow.things(p, 'van'), 1)
  lookAtIt() core.carUse() h.eq(I().carried(), id)
  fwd = vec3(-1, 0, -1):normalized() run(0.2)
  h.eq(key('LMB'), 'Put down') h.eq(key('RMB'), 'Throw') h.eq(key('Z'), 'Put away')
  core.grabDown() core.grabUp()
  h.eq(#stow.things(p, 'van'), 0) h.eq(#p.dropped, 1) assert(I().get(id).down, 'on its way to the ground')
  I().pickUp(id, fwd) lookAt(vec3(0.2, 1.9, 0.62)) core.throw() h.eq(#stow.things(p, 'van'), 1)
  run(1.2) h.eq(#stow.things(p, 'van'), 1, 'it stays') q = stow.things(p, 'van')[1] assert((I().frame(id).centre - require('beamngFishing/places').toWorld(require('beamngFishing/places').frame(van),
    { q.at.x, q.at.y, q.at.z })):length() < 0.3, 'and is really there')
  -- whatever hits the car, it's held: never loose among the others
  vehicles[id].pos = vec3(6, 6, 0.3)
  run(0.2)
  h.eq(#stow.things(p, 'van'), 1) h.eq(I().get(id).air, true) h.eq(#p.dropped, 0)
  q = stow.things(p, 'van')[1]
  assert((I().frame(id).centre - require('beamngFishing/places').toWorld(require('beamngFishing/places').frame(van), { q.at.x, q.at.y, q.at.z })):length() < 0.3, 'back in its place')
  I().remove(id)
  p.dropped, p.cars = {}, {}
  -- you turn away: packed like the rest
  id = I().spawn('part', profile.record(p, 'camp', 'part'), vec3(0, 2.0, 1.0), vec3(1, 0, 0))
  local r = I().get(id).data
  r.unit, r.name, r.kg, r.half, r.look = 'radiator', 'Radiator', 6, { 0.3, 0.05, 0.22 }, { { mesh = 'x' } }
  settle(id, vec3(0, 1.9, 0.75))
  assert(I().get(id), 'you look at it')
  fwd = vec3(0, -1, 0) run(1)
  assert(I().get(id), 'you only looked round')
  stubs.player.pos = vec3(0, -12, 0) run(1)
  h.eq(I().get(id), nil) h.eq(#stow.things(p, 'van'), 1)
  -- ... and is itself again when you come back to it, once, and still in the car
  stubs.player.pos = vec3(0, 0, 0) lookAt(vec3(0, 1.9, 0.7)) run(3)
  local n, body = 0, nil
  for q, it in pairs(I().all()) do if it.kind == 'part' then n, body = n + 1, it end end
  h.eq(n, 1) h.eq(body.inCar, 'van') h.eq(body.data, r) h.eq(body.air, true) h.eq(#stow.things(p, 'van'), 1) h.eq(#shown('ground').items, 0)
  -- a tool put down goes where you look as well
  local gun = I().spawn('unbolter', profile.record(p, 'camp', 'unbolter'), vec3(0.4, 0.6, 1.0), vec3(0, 1, 0))
  I().pickUp(gun, fwd) lookAt(vec3(0.3, 1.9, 0.62)) core.throw()
  h.eq(I().carried(), nil) h.eq(I().get(gun), nil) h.eq(#stow.things(p, 'van'), 2, 'into the boot') h.eq(#p.dropped, 0) h.eq(stow.things(p, 'van')[2].slot.c, 'grid')
  -- the purse changed, the mod gone: nothing is lost from the boot
  h.eq(#p.dropped, 0)
end

-- A fish let go of over the cooler that's packed there goes in it; a wall throws what lies on top off an open bed, and it lies on the road.
function T.saa_overTheCoolerAndOffTheBed()
  local p, outing = P(), require('beamngFishing/outing')
  p.cars, p.dropped, p.cooler, p.pack = {}, {}, {}, {}
  local van_, places = require('beamngFishing/trunk').car(van), require('beamngFishing/places')
  fwd = vec3(0, 1, 0)
  h.eq(outing.store(van_, { kind = 'cooler' }), true)
  local a = stow.things(p, 'van')[1].at
  local at = places.toWorld(places.frame(van), { a.x, a.y, a.z + a.h / 2 })
  local c = catch('perch', 5)
  c.alive = 9999
  settle(I().spawn('fish', c, at + vec3(0, 0, 0.3), vec3(1, 0, 0)), at)
  h.eq(#p.cooler, 1) h.eq(p.cooler[1], c) h.eq(#stow.things(p, 'van'), 1) h.eq(itemOf('fish'), nil)
  -- the bed: open by its nature
  outing.store(van_, { kind = 'gear', rec = profile.record(p, 'camp', 'jack') })
  local lids = require('beamngFishing/trip/lids')
  local state = lids.state
  lids.state = function(_, which) return which == 'boot' and 'open' or nil end
  van.vel = vec3(0, 20, 0)
  seat = van
  run(1)
  h.eq(#stow.things(p, 'van'), 2, 'driving') van.vel = vec3(0, 2, 0) run(1)
  h.eq(#stow.things(p, 'van'), 1, 'one thing') h.eq(#p.dropped + (itemOf('cooler') and 1 or 0), 1, 'and it is in the world')
  assert(st().banner:find('fell off the Burnside Special', 1, true), st().banner)
  lids.state = function() return 'shut' end
  outing.carReset(van.id) van.vel = vec3(0, 20, 0) run(0.5) van.vel = vec3(0, 2, 0) run(1)
  h.eq(#stow.things(p, 'van'), 1, 'the lid shut: nothing')
  lids.state, seat, van.vel = state, nil, vec3(0, 0, 0)
  for i in pairs(I().all()) do I().remove(i) end
  p.cooler = {}
end

-- What flies or falls into a car is in it before it touches anything there: a small one gone from sight, a big one at a place of its own.
function T.sab_nothingLiesAboutInThere()
  local p, outing, places = P(), require('beamngFishing/outing'), require('beamngFishing/places')
  p.cars, p.dropped, p.cooler = {}, {}, {}
  local van_ = require('beamngFishing/trunk').car(van)
  h.eq(outing.store(van_, { kind = 'cooler' }), true)
  local a, f = stow.things(p, 'van')[1].at, places.frame(van)
  local function fall(id)                              -- (from 40 cm over the lid, 3 m/s)
    for k = 0, 12 do
      if not I().get(id) or I().get(id).inCar then return k end
      vehicles[id].pos = places.toWorld(f, { a.x, a.y, a.z + a.h + 0.45 - 0.05 * k })
      run(1 / 60)
    end
  end
  local rec = profile.record(p, 'camp', 'jerrycan')
  local id = I().spawn('jerrycan', rec, places.toWorld(f, { a.x, a.y, a.z + a.h + 0.5 }), vec3(1, 0, 0))
  local n = fall(id)
  assert(n and n < 10, 'caught on its way: ' .. tostring(n))
  local t = stow.things(p, 'van')[2]
  h.eq(t.rec, rec) h.eq(t.at, nil) h.eq(t.slot.c, 'grid') h.eq(I().get(id), nil, 'no body') h.eq(st().banner, 'Jerry can in the Burnside Special')
  -- a part: the thing itself stays, a ghost, beside the cooler, not in it
  rec = profile.record(p, 'camp', 'part')
  rec.unit, rec.name, rec.kg, rec.half, rec.look, rec.model, rec.big = 'radiator', 'Radiator', 6, { 0.15, 0.05, 0.12 }, { { mesh = 'x' } }, 'covet', true
  id = I().spawn('part', rec, places.toWorld(f, { a.x, a.y, a.z + a.h + 0.5 }), vec3(1, 0, 0))
  assert(fall(id), 'caught')
  t = stow.things(p, 'van')[3]
  h.eq(t.rec, rec) h.eq(I().get(id).inCar, 'van') h.eq(I().get(id).air, true) assert(I().get(id).tether.lift, 'held')
  assert(math.abs(t.at.x - a.x) >= (t.at.w + a.w) / 2 - 0.05 or math.abs(t.at.y - a.y) >= (t.at.l + a.l) / 2 - 0.05 or t.at.z >= a.z + a.h - 0.01, 'not in each other')
  for i in pairs(I().all()) do I().remove(i) end
  p.cars, p.dropped = {}, {}
end

-- (asked on 24 December 2026: can a small thing put into a boot full of engine collide with it?) Nothing in a car ever pushes anything else in it:
-- an engine, a jack, a radiator, a wheel, forty small things and one that finds no room any more.
function T.saba_nothingPushesAnything()
  local p, outing, places, trunk = P(), require('beamngFishing/outing'), require('beamngFishing/places'), require('beamngFishing/trunk')
  p.cars, p.dropped, p.cooler, p.camp = {}, {}, {}, {}
  local van_, f = trunk.car(van), places.frame(van)
  local function part(unit, kg, x, y, z)
    local r = profile.record(p, 'camp', 'part')
    r.unit, r.name, r.kg, r.half, r.look, r.model, r.big = unit, unit, kg, { x, y, z }, { { mesh = 'x' } }, 'moonhawk', true
    return { kind = 'gear', rec = r }
  end
  local big = { part('Engine', 253, 0.35, 0.33, 0.21), part('Radiator', 5, 0.30, 0.05, 0.22), part('Wheel', 18, 0.1, 0.3, 0.3) }
  for _, t in ipairs(big) do h.eq(outing.store(van_, t), true, t.rec.name) end
  -- (each has its metal while you look at it, all of them ghosts, none in another)
  lookAt(places.toWorld(f, { 0, 1.5, 0 })) run(4)
  local bodies = 0
  for _, it in pairs(I().all()) do if it.inCar then bodies = bodies + 1 h.eq(it.air, true) assert(it.tether.lift) end end
  h.eq(bodies, 3)
  for i, x in ipairs(big) do for k = i + 1, #big do
    local a, b = x.at, big[k].at
    assert(math.abs(a.x - b.x) >= (a.w + b.w) / 2 - 0.09 or math.abs(a.y - b.y) >= (a.l + b.l) / 2 - 0.09 or a.z >= b.z + b.h - 0.03 or b.z >= a.z + a.h - 0.03, i .. ' in ' .. k)
  end end
  local was = {}
  for i, t in ipairs(big) do was[i] = { t.at.x, t.at.y, t.at.z } end
  -- thirty by the screen, ten by hand: never a body more in the world
  local count = 0
  for _ in pairs(I().all()) do count = count + 1 end
  for i = 1, 30 do h.eq(outing.store(van_, { kind = 'gear', rec = profile.record(p, 'camp', ({ 'mug', 'oiler', 'jerrycan' })[i % 3 + 1]) }), true) end
  for i = 1, 10 do
    local id = I().spawn('mug', profile.record(p, 'camp', 'mug'), places.toWorld(f, { 0.3, 3.0, 1.0 }), vec3(1, 0, 0))
    I().pickUp(id, fwd) lookAt(places.toWorld(f, { 0.3, 1.5, -0.2 }))
    if i % 2 == 0 then core.grabDown() core.grabUp() if I().carried() then outing.letGo(id) end else I().drop(vec3(0, 1, 0)) run(0.25) vehicles[id].pos = places.toWorld(f, { 0.2, 1.6, 0 }) run(0.05) end
    h.eq(I().get(id), nil, 'hand ' .. i)
  end
  run(1)
  local now = 0
  for _ in pairs(I().all()) do now = now + 1 end
  h.eq(now, count, 'nothing small lies about') h.eq(#stow.things(p, 'van'), 43) h.eq(#p.dropped, 0)
  for i, t in ipairs(big) do h.eq(t.at.x, was[i][1]) h.eq(t.at.y, was[i][2]) h.eq(t.at.z, was[i][3]) end
  -- a boot with no room left: beside the car, not among them, and why in one line
  local box = part('Fridge', 60, 0.55, 0.45, 0.4)
  local id = I().spawn('part', box.rec, places.toWorld(f, { 0, 3.0, 1.0 }), vec3(1, 0, 0))
  I().pickUp(id, fwd) lookAt(places.toWorld(f, { 0.3, 1.5, -0.2 })) core.throw()
  h.eq(#stow.things(p, 'van'), 43) h.eq(I().carried(), nil) h.eq(#p.dropped, 1)
  assert(st().banner:find('Fridge', 1, true) and #st().banner < 60, st().banner)
  run(0.5)
  h.eq(I().carUnder(I().frame(id).centre), nil, 'on clear ground')
  -- set down from the screen while you stand at the boot: not in it
  local mug
  for i, t in ipairs(stow.things(p, 'van')) do if t.rec.id == 'mug' then mug = i end end
  h.eq(core.uiMove('car:van', tostring(mug), 'ground'), true)
  h.eq(#stow.things(p, 'van'), 42) run(1) h.eq(#stow.things(p, 'van'), 42, 'and it does not go back in')
  local _, it = itemOf('mug')
  assert(it) for q, x in pairs(I().all()) do if x == it then h.eq(I().carUnder(I().frame(q).centre), nil, 'on the road') end end
  -- (what's in your hands dropped from the screen: beside it, too)
  id = I().spawn('mug', profile.record(p, 'camp', 'mug'), places.toWorld(f, { 0.3, 3.0, 1.0 }), vec3(1, 0, 0))
  I().pickUp(id, fwd) lookAt(places.toWorld(f, { 0.3, 1.5, -0.2 })) core.menuOpened(true)
  h.eq(core.uiMove('held', tostring(id), 'ground'), true) h.eq(I().carried(), nil) h.eq(#stow.things(p, 'van'), 42) core.menuOpened(false)
  run(1) h.eq(#stow.things(p, 'van'), 42) h.eq(I().carUnder(I().frame(id).centre), nil)
  -- the car is gone: its ghosts with it, the things in the list
  local n = #stow.things(p, 'van')
  outing.packAll()
  for _, x in pairs(I().all()) do h.eq(x.inCar, nil) end h.eq(#stow.things(p, 'van'), n)
  for i in pairs(I().all()) do I().remove(i) end
  p.cars, p.dropped = {}, {}
end

-- (24 December 2026, played: a V8 in both hands over an open boot, the eyes on its lid. 'Too high for the car', and put down it fell through the car.)
function T.sac_anEngineLetGoAtTheBoot()
  local p, places, lids = P(), require('beamngFishing/places'), require('beamngFishing/trip/lids')
  p.cars, p.dropped = {}, {}
  local list, prop, state = lids.list, lids.prop, 'open'
  local propped = {}
  local boot = { id = 'boot', kind = 'boot', name = 'Trunk', state = 'open', tris = { 1, 2, 3 }, hinge = { 1, 2 } }
  lids.list = function(id) boot.state = state return id == van.id and { boot } or {} end
  lids.prop = function(_, which, rad) propped[which] = rad boot.prop = rad > 0 and rad or nil end
  local zones, open, metal = places.zones, places.openZones, places.lidMetal
  local z = { { floor = -0.3, top = 0.15, rects = { { -0.7, 0.7, 1.0, 2.0 } } } }
  local up = { { floor = z[1].floor, top = z[1].floor + 1.1, rects = z[1].rects, sky = 'boot' } }
  places.zones = function(o) if o == van then return z end return zones(o) end
  places.openZones = function(o) return o == van and up or open(o) end
  places.lidMetal = function() return { { -0.7, 0.9, z[1].top, 0.7, 0.9, z[1].top, 0.7, 2.0, z[1].top }, { -0.7, 0.9, z[1].top, 0.7, 2.0, z[1].top, -0.7, 2.0, z[1].top } }, { -0.5, 0.9, z[1].top }, { 0.5, 0.9, z[1].top } end
  local rec = profile.record(p, 'camp', 'part')
  rec.unit, rec.name, rec.kg, rec.half, rec.look, rec.model, rec.big = 'engine', 'V8 Engine', 253, { 0.35, 0.33, 0.34 }, { { mesh = 'x' } }, 'moonhawk', true
  local f = places.frame(van)
  local id = I().spawn('part', rec, places.toWorld(f, { 0.1, 2.3, 0.5 }), vec3(1, 0, 0))
  I().pickUp(id, fwd)
  vehicles[id].pos = places.toWorld(f, { 0.1, 2.3, 0.5 })                 -- (held behind the sill, over it)
  local at = places.toWorld(f, { 0, 1.0, 1.4 })
  fwd = (at - core_camera.getPosition()):normalized()                    -- (the eyes on the lid)
  core.throw()
  h.eq(I().carried(), nil) h.eq(#stow.things(p, 'van'), 1, 'it is in the boot: ' .. tostring(st().banner)) h.eq(#p.dropped, 0)
  local thing = stow.things(p, 'van')[1]
  h.eq(thing.rec, rec) h.near(thing.at.z, z[1].floor, 1e-6) assert(thing.at.z + thing.at.h > z[1].top, 'it stands up out of it')
  assert(propped.boot and propped.boot > 0.1, 'its lid stays ajar') assert(st().banner:find('lid stays ajar', 1, true), st().banner)
  h.eq(I().get(id).inCar, 'van', 'the very thing, seen there')
  run(1.5) h.eq(#stow.things(p, 'van'), 1)
  -- the lid down over it: gone on with, it's in there just so
  state = 'shut' run(1) h.eq(#stow.things(p, 'van'), 1) assert(stow.things(p, 'van')[1].at.h > 0.6)
  -- out again: the lid shuts
  state = 'open' run(0.5)
  lookAt(places.toWorld(f, { thing.at.x, thing.at.y, thing.at.z + thing.at.h / 2 })) core.carUse()
  h.eq(I().carried(), id) run(0.5) h.eq(propped.boot, 0)
  -- one that truly has no room: on clear ground beside the car, at once, never on its way through it; and why
  rec.half = { 1.4, 0.9, 0.7 }
  vehicles[id].pos = places.toWorld(f, { 0.1, 1.9, 0.6 })
  fwd = (at - core_camera.getPosition()):normalized()
  core.throw()
  h.eq(#stow.things(p, 'van'), 0) assert(st().banner:find('too big', 1, true), st().banner)
  h.eq(I().carUnder(I().frame(id).centre), nil, 'there at once') assert(I().get(id).down and I().get(id).air, 'a ghost till it is clear')
  lids.list, lids.prop, places.zones, places.openZones, places.lidMetal = list, prop, zones, open, metal
  for i in pairs(I().all()) do I().remove(i) end
  p.cars, p.dropped = {}, {}
end

-- Full is full, and it says what's in the way.
function T.sb_whatIsInTheWay()
  local p, outing = P(), require('beamngFishing/outing')
  p.cars, p.dropped = {}, {}
  for i in pairs(I().all()) do I().remove(i) end
  local function part(name, x, y, z) local r = profile.record(p, 'camp', 'part') r.unit, r.name, r.kg, r.half = 'bonnet', name, 9, { x, y, z } return { kind = 'gear', rec = r } end
  local van_ = require('beamngFishing/trunk').car(van)
  h.eq(outing.store(van_, part('Hood', 0.58, 0.45, 0.45)), true)
  local ok, why = outing.store(van_, part('Engine', 0.4, 0.4, 0.4))
  h.eq(ok, false) h.eq(why, 'No room: the hood fills the trunk')
  -- (half a floor taken in the middle: that one is in the way, though there's room for a lot)
  p.cars = {}
  local t = part('Fuel tank', 0.2, 0.2, 0.2)
  h.eq(outing.store(van_, t, { c = 'boot', at = { x = 0, y = 1.5 } }), true)
  ok, why = outing.store(van_, part('Trunk lid', 0.55, 0.42, 0.45))
  h.eq(ok, false) h.eq(why, 'Trunk lid: the fuel tank is in the way')
  ok, why = outing.store(van_, part('Axle', 1.4, 0.2, 0.2))
  h.eq(ok, false) h.eq(why, 'Axle: too big for the trunk')
  h.eq(#stow.things(p, 'van'), 1) h.eq(#p.dropped, 3, 'what did not go in is not lost')
  van:delete() van = nil
  p.cars, p.dropped = {}, {}
end

-- (nothing could be taken out of a player's own car's open boot by looking at it: 'hold: push it' stood there instead)
function T.s_whatLiesInAnOpenBootComesFirst()
  local outing, trunk, places, stow, sight = require('beamngFishing/outing'), require('beamngFishing/trunk'), require('beamngFishing/places'), require('beamngFishing/stow'), require('beamngFishing/sight')
  local was = { trunk.lookAt, places.frame, places.zones, stow.things, sight.blocked, outing.open, outing.compartments, be.getObjectByID }
  local zone = { floor = 0.5, top = 1.1, rects = { { -0.5, 0.5, 1, 2 } } }
  local open, wall, things = { boot = true }, false, { { kind = 'cooler', slot = { c = 'boot' }, at = { x = 0, y = 1.5, z = 0.5, w = 0.6, l = 0.4, h = 0.3, turn = 0 } } }
  trunk.lookAt = function() return { id = 77, key = 'k', name = 'Covet' } end
  be.getObjectByID = function(_, id) return id == 77 and {} or was[8](be, id) end
  places.frame = function() return { o = vec3(0, 0, 0), x = vec3(1, 0, 0), y = vec3(0, 1, 0), z = vec3(0, 0, 1) } end
  stow.things = function() return things end
  sight.blocked = function() return wall end
  outing.open, outing.compartments = function() return open end, function() return { { id = 'boot', zones = { zone } } } end
  local eyes, down = vec3(0, 2.6, 1.4), vec3(0, -1.1, -0.75):normalized()
  h.eq(outing.sees(eyes, down), true, 'the cool box in it')
  h.eq(outing.sees(eyes, vec3(0.38, -0.9, -0.65):normalized()), true, 'the floor beside it')
  h.eq(outing.sees(eyes, vec3(0, -0.1, -1):normalized()), false, 'the bumper')
  wall = true h.eq(outing.sees(eyes, down), false, 'a panel between') wall = false
  open = {} h.eq(outing.sees(eyes, down), false, 'shut') open = { boot = true }
  things = {} h.eq(outing.sees(eyes, down), false, 'empty: the car is what you look at')
  trunk.lookAt, places.frame, places.zones, stow.things, sight.blocked, outing.open, outing.compartments, be.getObjectByID = unpack(was)
end

return T
