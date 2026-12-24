-- You in a trip, the game's side (trip/robot.lua, trip/boiler.lua) against stand-ins: the walker told to slow down and given back, a
-- shutdown and the boot after it, the cord in a car's lighter and in the reactor, a car started from your own charge, a fish let go of
-- over the reactor's hatch, nothing at all without a trip.
local stubs = require('stubs')
local h = require('helpers')
getmetatable(vec3()).__div = getmetatable(vec3()).__div or function(a, b) return vec3(a.x / b, a.y / b, a.z / b) end
local T = {}

local items = require('beamngFishing/items')
local hands = require('beamngFishing/hands')
local reactor = require('beamngFishing/trip/reactor')
local body = require('beamngFishing/trip/body')
local robot = require('beamngFishing/trip/robot')

-- the world: what lies about, a car (4 m long, at y = 6), its battery
local world, inHand, gone = {}, nil, {}
items.all = function() return world end
items.get = function(id) return world[id] end
items.carried = function() return inHand end
items.drop = function() inHand = nil end
items.remove = function(id) world[id] = nil gone[#gone + 1] = id if inHand == id then inHand = nil end end
items.spawn = function(kind, data) world[900] = { kind = kind, data = data, at = vec3(0, 0, 0) } return 900 end
items.setWork = function() end
items.frame = function(id)
  local it = world[id]
  return it and { centre = it.at, x = vec3(0.48, 0, 0), y = vec3(0, 0.5, 0), z = vec3(0, 0, 0.64) }
end
local car = { id = 77, at = vec3(0, 6, 0), said = {} }
function car:getId() return self.id end
function car:getJBeamFilename() return 'covet' end
function car:queueLuaCommand(c) self.said[#self.said + 1] = c end
function car:getPosition() return self.at end
function car:getSpawnWorldOOBB()
  local at = self.at
  return { getCenter = function() return at end, getHalfExtents = function() return vec3(0.9, 2, 0.7) end,
    getAxis = function(_, i) return ({ [0] = vec3(1, 0, 0), vec3(0, 1, 0), vec3(0, 0, 1) })[i] end }
end
be.getObjectByID = function(_, id) return id == 77 and car or id == 1 and getPlayerVehicle(0) or nil end
be.getObjectCount = function() return 1 end
be.getObject = function() return car end
getPlayerVehicle(0).getId = function() return 1 end

local battery, running, silent, rebuilding, recs = 1, false, false, false, {}
local fluids = { read = function() return { battery = battery } end, apply = function(_, r) battery = r.battery or battery end, engine = function() return { running = running } end,
  draw = function(_, rate, dt) if battery <= 0.02 or silent then return false end battery = math.max(0, battery - rate * dt) return true end }

local money = 0
local career = { pumps = function() return { { x = -20, y = 0, z = 0, name = 'North Pump' }, { x = -40, y = 0, z = 0, name = 'South Pump' } } end, price = function() return 1 end,
  pay = function(n) if money < n then return false end money = money - n return true end }
local st, events, slept, rain, now, words = {}, {}, 0, 0, 0, {}
local pl = { walking = true, pos = stubs.player.pos, speed = 0, veh = getPlayerVehicle(0) }
local ears = {}
local ctx = { st = function() return st end, send = function() end, save = function() end, rain = function() return rain end, rand = function() return 0.5 end,
  P = function() return { cooler = {}, pack = {}, boxes = {} } end, player = function() return pl end, menuOpen = function() return false end,
  hands = hands, items = items, sfx = require('beamngFishing/sfx'), visuals = require('beamngFishing/visuals'), water = { surfaceAt = function() return nil end },
  area = function(n) return n == 'fluids' and fluids or n == 'career' and career or nil end, emit = function(e, ...) events[#events + 1] = e end, on = function(e, fn) ears[e] = fn end,
  clock = function() return now end, trip = function() return { seed = 5 } end, message = function(t) words[#words + 1] = t end,
  tell = function(id, lua) local o = be:getObjectByID(id) if o then o:queueLuaCommand(lua) end return o ~= nil end,
  passTime = function(hours) slept = slept + hours ears.slept(hours) end, cars = { of = function(id) return recs[id] end, busy = function() return rebuilding end } }
local hour = 22
ctx.hour = function() return hour end
beamngFishing_core = { campsite = { seated = function() return false end, wake = function() return 6, 8 end,
  skip = function(long, to) ctx.passTime(long) hour = to or hour return false end } }

local function play(s, dt)
  dt = dt or 0.05
  for _ = 1, math.floor(s / dt + 0.5) do now = now + dt robot.update(dt, pl) end
end
local function walkerSaid() local l = stubs.walkerCmds return l[#l] or '' end
local function begin(o)
  world, inHand, gone, st, events, slept, rain, battery, now, words = {}, nil, {}, {}, {}, 0, 0, 1, 0, {}
  stubs.walkerCmds = {}
  pl = { walking = true, pos = stubs.player.pos, speed = 0, veh = getPlayerVehicle(0) }
  local s = {}
  for k, v in pairs(o or {}) do s[k] = v end
  robot.start(s, { trouble = 1 })
  return s
end

robot.setup(ctx)

function T.nothingWithoutATrip()
  stubs.walkerCmds = {}
  robot.update(0.1, pl)
  local s = { gauges = {} }
  robot.hud(s)
  h.eq(#s.gauges, 0) h.eq(robot.view(), nil) h.eq(robot.oilMe(1), 0) h.eq(robot.spend('gun', 1), true)
  h.eq(#stubs.walkerCmds, 0) h.eq(beamngFishing_core.campsite.also, nil)
end

function T.lowYouSlowDownAndItIsGivenBack()
  local s = begin({ charge = 0.6 })
  play(1)
  assert(walkerSaid():find('slow%(1.00,true%)'), walkerSaid())
  s.charge = 0.05
  play(1)
  assert(walkerSaid():find('slow%(0.6'), walkerSaid())
  local hud = { gauges = {}, walking = true }
  robot.hud(hud)
  h.eq(hud.gauges[1].id, 'charge') h.eq(hud.gauges[1].tone, 'bad') h.eq(#hud.gauges, 1, 'the oil is fine: not a word of it')
  assert(hud.robot.flicker > 0.5)
  robot.stop()
  assert(walkerSaid():find('bfishRobot.undo'), 'given back')
  h.eq(beamngFishing_core.campsite.also, nil)
end

function T.shutDownAndBootAgain()
  local s = begin({ charge = 0.00001 })
  inHand = 5 world[5] = { kind = 'fish', data = { kg = 1 }, at = vec3(0, 1, 0), mass = 1 }
  play(1)
  h.eq(robot.busy(), true) h.eq(inHand, nil, 'you drop what you hold')
  h.eq(robot.spend('gun', 0.1), false)
  local hud = { gauges = {} }
  robot.hud(hud)
  h.eq(hud.robot.dark, true)
  play(3)
  h.eq(slept, body.OUT_H, 'an hour, once')
  play(6)
  h.eq(robot.busy(), false) h.eq(slept, body.OUT_H)
  h.near(s.charge, body.BOOT, 0.002) h.eq(s.outs, 1)
  local all = table.concat(stubs.walkerCmds, '|')
  assert(all:find('setFreeze%(1%)') and all:find('setFreeze%(0%)'), 'held still, and let go')
  robot.stop()
end

function T.atTheWheelTheCarRollsOutFirst()
  local s = begin({ charge = 0.00001 })
  pl = { walking = false, pos = car.at, speed = 20, veh = car }
  car.said = {}
  play(0.5)
  h.eq(robot.busy(), true)
  assert(car.said[1]:find("'throttle','local',false"), car.said[1])
  local hud = { gauges = {} }
  robot.hud(hud) h.eq(hud.robot.dark, false, 'not yet')
  pl.speed = 0
  play(9)
  h.eq(robot.busy(), false)
  assert(car.said[#car.said]:find("'throttle','local',true"), 'its pedals are yours again')
  assert(s.charge > 0.1)
  robot.stop()
end

function T.theLighter()
  local s = begin({ charge = 0.5 })
  robot.dev.key()
  h.eq(robot.plugged(), nil, 'nothing near')
  pl.pos = vec3(1.6, 6, 0)
  robot.dev.key()
  h.eq(robot.plugged().kind, 'car')
  h.eq(st.banner, 'Plugged into the lighter: full in 6 min. Its engine is off: you empty its battery')
  play(60)
  h.near(s.charge, 0.5 + 1 / body.LIGHTER_MIN, 0.005, 'a per cent every 7 s')
  h.near(battery, 1 - body.LIGHTER_CAR / body.LIGHTER_MIN, 0.001, 'and it pays')
  ctx.passTime(8)
  h.eq(battery, 0, 'forgotten over night') h.eq(robot.plugged(), nil)
  h.near(s.charge, 0.9, 0.06)
  battery = 1
  robot.dev.key()
  pl.pos = vec3(9, 6, 0)
  play(0.2)
  h.eq(robot.plugged(), nil, 'walked off: the cord comes out')
  robot.stop()
end

-- At the wheel: the gauge goes up while you drive; the cord stays yours when the car is made anew under you, when you get out and in again, when the road is gone on with.
function T.theCordStaysInTheLighter()
  local s = begin({ charge = 0.4 })
  recs, running = { [77] = { id = 'mine1' } }, true
  pl = { walking = false, pos = car.at, speed = 15, veh = car }
  local sent, send = 0, ctx.send
  ctx.send = function() sent = sent + 1 end
  robot.key('plug', true) robot.key('plug', false)
  h.eq(robot.plugged().kind, 'car') h.eq(st.banner, 'Plugged into the lighter: full in 8 min. With its engine off you empty its battery')
  sent = 0
  play(60)
  h.near(s.charge, 0.4 + 1 / body.LIGHTER_MIN, 0.005) h.near(battery, 1 - body.LIGHTER_RUN / body.LIGHTER_MIN, 0.001, 'the engine carries the rest')
  assert(sent >= 7 and sent < 30, 'seen at every per cent: ' .. sent)
  local hud = { gauges = {} }
  robot.hud(hud) h.eq(hud.gauges[1].on, true) h.eq(hud.gauges[1].keyText, 'unplug')
  -- the workshop makes it anew: its battery isn't heard of for some seconds
  silent, rebuilding = true, true play(6) rebuilding = false play(2)
  h.eq(robot.plugged().kind, 'car', 'still in') h.eq(st.banner ~= 'Its battery is flat', true)
  silent = false local was = s.charge play(10) assert(s.charge > was + 0.01, 'and it goes on')
  silent = true play(4) h.eq(robot.plugged(), nil) h.eq(st.banner, 'There is no battery in it') silent = false
  -- out of the car and away, back in: by itself, once its engine runs
  robot.key('plug', true) robot.key('plug', false)
  pl = { walking = true, pos = vec3(12, 6, 0), speed = 0, veh = getPlayerVehicle(0) } play(1)
  h.eq(robot.plugged(), nil) h.eq(st.banner, 'Your cord came out of the lighter')
  running = false pl = { walking = false, pos = car.at, speed = 0, veh = car } play(3)
  h.eq(robot.plugged(), nil, 'its engine off: that would only empty it')
  running = true play(1.5) h.eq(robot.plugged().kind, 'car', 'again')
  -- the road left and gone on with
  robot.stop() robot.start(s, { trouble = 1 }) play(1.5)
  h.eq(robot.plugged().kind, 'car', 'gone on') was = s.charge play(20) assert(s.charge > was + 0.02)
  -- another car isn't the one; pulled out by hand it stays out
  recs[77] = { id = 'other' } robot.stop() robot.start(s, { trouble = 1 }) play(2) h.eq(robot.plugged(), nil) recs[77] = { id = 'mine1' } play(1.5) h.eq(robot.plugged().kind, 'car')
  robot.key('plug', true) robot.key('plug', false) play(3)
  h.eq(robot.plugged(), nil, 'by hand') h.eq(s.cord, nil)
  ctx.send, recs, running = send, {}, false
  robot.stop()
end

function T.aNightInTheCarOnTheLighter()
  local s = begin({ charge = 0.4 })
  hour = 22
  pl = { walking = false, pos = car.at, speed = 0, veh = car }
  robot.key('plug', true)
  h.eq(robot.plugged().kind, 'car', 'at once')
  play(1)                                                -- (and still held)
  h.eq(robot.busy(), true, 'dozing')
  robot.key('plug', false)
  play(9)
  h.eq(robot.busy(), false) h.eq(slept, 8) h.eq(hour, 6)
  assert(s.charge > 0.85, 'you are full: ' .. s.charge)
  h.eq(battery, 0, 'the car is not') h.eq(s.outs, 0, 'no shutdown') h.eq(robot.plugged(), nil)
  battery = 1
  robot.key('plug', true) robot.key('plug', false)
  play(0.2)
  h.eq(robot.plugged().kind, 'car', 'a short press only plugs in')
  robot.key('plug', true) h.eq(robot.plugged().kind, 'car') robot.key('plug', false)
  h.eq(robot.plugged(), nil, '... and out')
  robot.stop()
end

function T.aPostAtAPetrolStation()
  local director = require('beamngFishing/trip/director')
  local s = begin({ charge = 0.2 })
  hour, money = 12, 3
  local at = { ['North Pump'] = -20, ['South Pump'] = -40 }
  local works, dead = 0, 0
  for name, x in pairs(at) do
    pl.pos = vec3(x + 1, 0, 0)
    robot.dev.key()
    local lit = director.roll(5, 'power', name) < body.STATION_ALIVE
    h.eq(robot.plugged() ~= nil, lit, name)
    if lit then
      works = works + 1
      local was = s.charge
      play(60)
      h.near(s.charge, was + 60 / (60 * body.STATION_MIN), 0.01) h.eq(money, 1, 'the second tenth is being given')
      play(60)
      h.eq(money, 0) h.eq(robot.plugged(), nil, 'no coin, no charge')
      hour = 23
      robot.dev.key()
      h.eq(robot.plugged(), nil, 'no sun')
      hour, money = 12, 3
    else dead = dead + 1 end
  end
  h.eq(works + dead, 2)
  robot.stop()
end

function T.aFlatCarFromYourOwnCharge()
  local s = begin({ charge = 0.3 })
  battery, pl.pos = 0.03, vec3(1.6, 6, 0)
  robot.dev.key()
  play(1)
  h.near(battery, 0.03, 1e-6, 'you need it yourself')
  s.charge = 0.9
  robot.dev.key()
  play(body.JUMP_S + 1)
  h.near(battery, 0.03 + body.JUMP_GIVES, 1e-6) h.near(s.charge, 0.9 - body.JUMP_COST, 0.01)
  robot.stop()
end

function T.theReactorFedAndPluggedInto()
  local s = begin({ charge = 0.4 })
  world[10] = { kind = 'reactor', data = {}, at = vec3(0, 1.2, 0.32) }
  world[11] = { kind = 'fish', data = { id = 'perch', name = 'European perch', kg = 0.4, alive = 0, fresh = 1 }, at = vec3(0, 1.2, 0.8) }
  inHand = 11
  h.eq(hands.letGoOver(11, 10), true) h.eq(world[11], nil, 'gone in')
  h.eq(#world[10].data.stomach, 1)
  play(45)
  h.eq(#world[10].data.stomach, 0, 'cooked')
  local cell = world[10].data.cell
  assert(cell > 0.18, 'cell ' .. cell)
  local was = s.charge
  robot.dev.key()
  h.eq(robot.plugged().kind, 'reactor', 'the reactor before a car')
  play(30)
  h.near(s.charge, was + cell, 0.01) h.near(world[10].data.cell, 0, 1e-6)
  world[12] = { kind = 'fish', data = { id = 'boot', name = 'Old boot', kg = 0.7, junk = true }, at = vec3(0, 1, 0) }
  h.eq(hands.letGoOver(12, 10), true)
  h.eq(world[10].data.choke.id, 'boot')
  h.eq(hands.grabThing(10), false, 'cold: it can be carried')
  robot.stop()
  h.eq(hands.letGoOver(12, 10), false, 'no trip: an odd-looking pot')
end

-- Ten seconds for all of you; a cell with less in it says so, and it goes on by itself.
function T.theReactorIsQuickAndSaysWhyItStops()
  local s = begin({ charge = 0 })
  s.charge = 0.02
  world[10] = { kind = 'reactor', data = { cell = 1.4 }, at = vec3(0, 1.2, 0.32) }
  play(0.1)
  robot.dev.key()
  h.eq(robot.plugged().kind, 'reactor') h.eq(st.banner, '140 % in its cell')
  play(5) assert(s.charge > 0.48 and s.charge < 0.56, 'half way: ' .. s.charge)
  play(5.2) h.eq(robot.plugged(), nil) h.eq(st.banner, 'Full to the brim') assert(s.charge > 0.995)
  -- a third of a charge in it, and a fish on the boil
  s.charge = 0.1
  world[10].data = require('beamngFishing/trip/reactor').normalize({ cell = 0.3 })
  world[11] = { kind = 'fish', data = { id = 'perch', name = 'European perch', kg = 0.4, alive = 0, fresh = 1 }, at = vec3(0, 1.2, 0.8) }
  inHand = 11
  h.eq(hands.letGoOver(11, 10), true)
  robot.dev.key() h.eq(st.banner, '30 % in its cell')
  local function gauge() local hud = { gauges = {}, walking = true } robot.hud(hud) return hud.gauges[1] end
  play(2) h.eq(gauge().keyText, 'unplug') h.eq(gauge().on, true)
  play(3) h.near(s.charge, 0.42, 0.03) h.eq(st.banner, robot.DRY.cooks) h.eq(gauge().keyText, 'unplug · comes as it cooks') h.eq(gauge().on, true)
  local was = s.charge
  play(10) assert(s.charge > was + 0.04, 'slowly, by itself') st.banner = nil
  play(30) h.eq(st.banner, robot.DRY.empty) h.eq(gauge().keyText, 'unplug · it wants a fish') h.eq(gauge().on, nil) h.eq(robot.plugged().kind, 'reactor', 'still in')
  world[12] = { kind = 'fish', data = { id = 'perch', name = 'European perch', kg = 0.4, alive = 0, fresh = 1 }, at = vec3(0, 1.2, 0.8) }
  inHand = 12
  h.eq(hands.letGoOver(12, 10), true)
  was = s.charge play(10) assert(s.charge > was + 0.04, 'another fish: it goes on') h.eq(gauge().on, true)
  robot.stop()
end

function T.aStormOutsideAndInACar()
  local storm = require('beamngFishing/trip/storm')
  local s = begin({ charge = 0.9 })
  robot.dev.storm(storm.WARN_S - 5)
  play(1)
  h.eq(#words, 1) assert(words[1]:find('4 minutes'), words[1])
  local help = { wait = 1 }
  beamngFishing_core.campsite.also(help)
  h.eq(help.wait, storm.BITE, 'the fish know')
  now = now + storm.WARN_S - 30
  play(1)
  h.eq(#words, 2, 'again, a minute ahead')
  now = now + 60 + storm.RISE_S
  play(30)
  assert(robot.felt() > 0.9, 'in the open')
  assert(s.charge < 0.80, 'it runs out of you: ' .. s.charge)
  local hud = { gauges = {}, walking = true }
  robot.hud(hud) assert(hud.robot.storm >= 0.9)
  local was = s.charge
  pl = { walking = false, pos = car.at, speed = 0, veh = car }
  play(30)
  assert(robot.felt() < 0.06 and was - s.charge < 0.02, 'a car is a cage')
  now = now + 200
  play(1)
  h.eq(#words, 3, 'over') h.eq(robot.felt(), 0)
  robot.field(0.8)
  pl = { walking = true, pos = stubs.player.pos, speed = 0, veh = getPlayerVehicle(0) }
  play(0.3)
  assert(robot.felt() > 0.7, 'a bad place') play(1.5) h.eq(robot.felt(), 0, 'left it')
  robot.stop()
end

function T.aPowerBankIsASnack()
  local s = begin({ charge = 0.5 })
  world[20] = { kind = 'powerbank', data = { charge = 0.5 }, at = vec3(0, 1, 0) }
  h.eq(hands.useThing(20, nil), true)
  h.near(s.charge, 0.5 + 0.5 * robot.BANK, 1e-6) h.near(world[20].data.charge, 0, 1e-6)
  h.eq(hands.useThing(20, nil), false, 'empty: into the backpack, as any thing')
  world[10] = { kind = 'reactor', data = { cell = 1 }, at = vec3(0, 1.2, 0.32) }
  h.eq(hands.useThing(10, 20), true)
  h.near(world[20].data.charge, 1, 1e-6) h.near(world[10].data.cell, 1 - robot.BANK, 1e-6)
  robot.stop()
end

function T.aSqueakScaresTheFish()
  local s = begin({ oil = 0.05 })
  pl.speed = 1.5
  for i = 1, 100 do pl.pos = vec3(0, i * 0.075, 0) robot.update(0.05, pl) end
  local help = { wait = 1 }
  beamngFishing_core.campsite.also(help)
  assert(help.wait > 1.15, 'they heard you: ' .. help.wait)
  pl.speed = 0
  play(body.SCARED_S + 1)
  help.wait = 1
  beamngFishing_core.campsite.also(help)
  h.eq(help.wait, 1, 'still long enough')
  assert(s.oil < 0.05)
  robot.stop()
end

return T
