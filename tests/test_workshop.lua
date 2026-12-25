-- The workshop's rules (trip/parts.lua, workshop.lua, stitch.lua): what a unit is as a thing, how it is, what it brings to its new place.
require('stubs')
local h = require('helpers')
local parts = require('beamngFishing/trip/parts')
local units = require('beamngFishing/trip/units')
local shop = require('beamngFishing/trip/workshop')
local stitch = require('beamngFishing/trip/stitch')
local T = {}

local E = '/car_body/car_engine/'
-- a car's data as the game has it, in small: an engine of three nodes with its exhaust, the axle it's bolted to, a door
local function data()
  local function n(cid, x, y, z, kg, path) return { cid = cid, pos = { x = x, y = y, z = z }, nodeWeight = kg, partPath = path } end
  return {
    nodes = { [0] = n(0, -0.3, -1.5, 0.4, 60, E .. 'engine_a'), [1] = n(1, 0.3, -1.5, 0.4, 60, E .. 'engine_a'), [2] = n(2, 0, -1.2, 0.9, 20, E .. 'car_intake/intake_a'),
      [3] = n(3, 0, 2, 0.2, 15, E .. 'car_exhaust/exhaust_a'), [4] = n(4, -0.4, -1.4, 0.2, 40, '/car_body/car_suspension_F/susp_a'),
      [5] = n(5, 0.4, -1.4, 0.2, 40, '/car_body/car_suspension_F/susp_a'), [6] = n(6, 0.7, 0, 0.8, 25, '/car_body/car_door_L/door_a') },
    wheels = {},
    beams = { { id1 = 0, id2 = 4, beamSpring = 5e6 }, { id1 = 5, id2 = 1, beamSpring = 5e6 }, { id1 = 1, id2 = 4, beamSpring = 9e6, beamType = 2 }, { id1 = 6, id2 = 4, beamSpring = 10 } },
    flexbodies = { [0] = { mesh = 'block', partPath = E .. 'engine_a', _group_nodes = { 0, 1 }, pos = { x = 0, y = 0, z = 0 } },
      [1] = { mesh = 'pipe', partPath = E .. 'car_exhaust/exhaust_a', _group_nodes = { 3 } }, [2] = { mesh = 'empty', partPath = E .. 'engine_a', _group_nodes = {} } },
    activeParts = { [E .. 'engine_a'] = 'engine_a', [E .. 'car_exhaust/exhaust_a'] = 'exhaust_a' },
    activePartsData = { engine_a = { information = { value = 1000 } }, exhaust_a = { information = { value = 300 } } } }
end

function T.an_engine_is_measured_without_its_exhaust()
  local u = { id = 'engine', path = E }
  local whole = parts.measure(data(), u)
  h.eq(whole.kg, 155) h.near(whole.half[2], 1.75, 1e-9, 'three and a half metres of it')
  local m = parts.measure(data(), u, { [E .. 'car_exhaust/'] = true })
  h.eq(m.kg, 140) h.eq(#m.look, 1) h.eq(m.look[1].mesh, 'block') h.eq(m.value, 1000)
  h.near(m.at[2], -1.35, 1e-9)
  h.near(m.look[1].p[2], 1.35, 1e-9, 'its mesh about its own middle')
  assert(parts.measure(data(), { id = 'radiator', path = '/car_body/car_radiator/' }) == nil)
end

function T.what_is_bolted_to_the_axle_comes_out_first()
  local d = data()
  h.eq(parts.joints(d, { path = '/car_body/car_suspension_F/' }, { path = E }), 2, 'a stop is no joint')
  h.eq(parts.joints(d, { path = '/car_body/car_suspension_F/' }, { path = '/car_body/car_door_L/' }), 0)
  local list = { susp_F = { id = 'susp_F', part = 'a', name = 'Front axle' }, engine = { id = 'engine', part = 'b', name = 'Engine' } }
  assert(units.stuck(list, 'susp_F', true, function() return true end):find('Take out the engine'))
  assert(units.stuck(list, 'susp_F', true, function() return false end) == nil)
  list.engine.part = ''
  assert(units.stuck(list, 'susp_F', true, function() return true end) == nil)
end

function T.big_things_take_room_and_small_ones_fit_a_backpack()
  local cells, litres, big = parts.bulk({ 0.47, 0.26, 0.25 }, 148)
  h.eq(cells[1], 3) h.eq(cells[2], 2) assert(big and litres > 100 and litres < 250, litres)
  cells, litres, big = parts.bulk({ 0.21, 0.08, 0.06 }, 1.5)
  h.eq(cells[1] * cells[2] <= 2, true) assert(not big and litres < 10)
end

function T.prices_are_of_this_world()
  local engine, wheel, door = parts.worth(8400, 0.9), parts.worth(87, 0.9), parts.worth(770, 0.9)
  assert(engine > 90 and engine < 160, engine)
  assert(wheel >= 7 and wheel <= 14, wheel)
  assert(door > wheel and door < engine)
  assert(parts.worth(8400, 0.1) < 0.25 * engine, 'scrap')
end

function T.a_crash_shows_in_how_a_part_is()
  h.near(shop.state(0.8, nil), 0.8, 1e-9)
  h.near(shop.state(nil, { 100, 0, 0 }), shop.COND, 1e-9, 'nobody said anything of it')
  local c1 = shop.state(0.8, { 100, 6, 0 })
  local c2 = shop.state(0.8, { 100, 40, 60 })
  assert(c1 < 0.8 and c2 < c1 and c2 >= 0.05, c1 .. ' ' .. c2)
end

function T.a_wheel_brings_its_flat_tyre_to_the_other_corner()
  local out = shop.brings({ unit = 'wheel_FL', own = { nodes = {}, beams = { ['w:FL:3|w:FL:9'] = 0.2 }, torn = { 'w:FL:1|w:FL:2' }, cond = { ['tire_F_13x5/tire_F_175'] = { odometer = 5 } } } },
    { id = 'wheel_RR', wheel = 'RR', path = '/x/wheel_R_4/' })
  h.eq(out.torn[1], 'w:RR:1|w:RR:2') h.eq(out.beams['w:RR:3|w:RR:9'], 0.2)
  h.eq(out.cond['tire_R_13x5/tire_R_175'].odometer, 5)
  h.eq(out.path, '/x/wheel_R_4/')
  h.eq(#shop.brings({ unit = 'radiator' }, { path = '/r/' }).torn, 0, 'one off a shelf has nothing of its own')
end

function T.how_an_axle_hung_is_no_dent()
  local own = { nodes = { fx5l = { 0, 0, 0.044 } }, beams = { ['fx1l|fx2l'] = 0.3 } }
  local out = shop.brings({ unit = 'susp_F', own = own }, { path = '/s/' })
  h.eq(next(out.nodes), nil) h.eq(out.beams['fx1l|fx2l'], 0.3, 'what is bent in it goes with it')
  h.eq(shop.brings({ unit = 'bonnet', own = own }, { path = '/s/' }).nodes.fx5l[3], 0.044)
end

function T.welding_takes_its_time()
  h.eq(stitch.takes(1), stitch.MIN_S) h.eq(stitch.takes(500), stitch.MAX_S)
  assert(stitch.takes(30) > stitch.MIN_S and stitch.takes(30) < stitch.MAX_S)
end

-- (24 December 2026, from playing: the one jack could not be taken away from a car without wheels)
function T.a_car_without_wheels_comes_down_onto_blocks()
  local jack, cars = require('beamngFishing/trip/jack'), require('beamngFishing/trip/cars')
  local to, on = jack.downTo({ z = 0.28 }, false) h.eq(to, 0) h.eq(on, false)
  to, on = jack.downTo({ z = 0.28 }, true) h.near(to, jack.ON, 1e-9) h.eq(on, true)
  to, on = jack.downTo({ z = 0.1, base = 0.2 }, true) h.eq(to, 0) h.eq(on, false, 'not yet as high as it would stand: back on its belly')
  to, on = jack.downTo({ z = 0.4, base = 0.2 }, true) h.near(to, 0.2 + jack.ON, 1e-9) h.eq(on, true)
  h.near(jack.downTo({ z = 0.4, base = 0.2 }, false), 0.2, 1e-9, 'its wheels are on by now')
  h.near(jack.most({ base = 0.2 }), jack.UP + 0.2, 1e-9)
  -- all of it: down, the jack taken, the car stays, the jack under it again, up, wheels on, down
  local told, list, rec, said, busy = {}, { wheel_FL = { id = 'wheel_FL', name = 'Front left wheel', part = '' }, susp_F = { part = 'x' }, susp_R = { part = 'x' } }, { id = 'mine1' }, {}, false
  local of, tell, isBusy, byID, height = cars.of, cars.tell, cars.busy, be.getObjectByID, be.getSurfaceHeightBelow
  local frame = { o = vec3(0, 0, 0), x = vec3(1, 0, 0), y = vec3(0, 1, 0), z = vec3(0, 0, 1) }
  cars.of, cars.tell, cars.busy = function() return rec end, function(_, c) told[#told + 1] = c end, function() return busy end
  local box = { getCenter = function() return vec3(0, 0, 0.7) end, getHalfExtents = function() return vec3(0.9, 2, 0.7) end }
  local o = { getVelocity = function() return vec3(0, 0, 0) end, getDirectionVectorUp = function() return vec3(0, 0, 1) end, getSpawnWorldOOBB = function() return box end }
  be.getObjectByID = function() return o end
  be.getSurfaceHeightBelow = function() return 0 end
  local cam = core_camera
  core_camera = { getPosition = function() return vec3(2, 0, 1.6) end, getForward = function() return vec3(-1, 0, 0) end }
  jack.start()
  jack.setup({ send = function() end, touch = function() end }, { frame = function() return frame end, listOf = function() return list end, say = function(t) said[#said + 1] = t end, spend = function() return true end, dev = { setin = { on = function() return {} end } } })
  local function run(s) for _ = 1, math.ceil(s / 0.05) do jack.update(0.05) end end
  h.eq(jack.set(7, { key = 'j' }), true) jack.pumpBy(7, 0.28) run(4) h.eq(jack.lifted(7), true)
  busy = true jack.letDown(7) run(1) h.eq(jack.lifted(7), true, 'it is being read just then') busy = false run(5)
  h.eq(jack.lifted(7), false) h.eq(#said, 0) h.near(jack.height(7), jack.ON, 1e-6) h.eq(told[#told], string.format('bfishShop.jack(%.3f,%.3f)', jack.ON, jack.DOWN_V), 'held, not let go of')
  h.eq(rec.jack.blocks, true) h.eq(rec.jack.bare, nil)
  local n = #told
  h.eq(jack.at(7).rec.key, 'j') h.eq(jack.take(7).key, 'j') h.eq(rec.jack.bare, true) h.eq(#told, n, 'the car is told nothing') h.eq(jack.take(7), nil)
  h.eq(jack.set(7, { key = 'k' }), true) h.eq(select(2, jack.set(7, { key = 'l' })), 'Already on a jack')
  jack.pumpBy(7, 0.28) run(4) h.eq(jack.lifted(7), true) h.eq(rec.jack.blocks, nil)
  list.wheel_FL.part = 'steel' jack.letDown(7) run(6) h.eq(told[#told], 'bfishShop.jack()', 'on its wheels: free') h.eq(jack.take(7).key, 'k') h.eq(jack.at(7), nil) h.eq(rec.jack, nil)
  jack.stop()
  cars.of, cars.tell, cars.busy, be.getObjectByID, be.getSurfaceHeightBelow, core_camera = of, tell, isBusy, byID, height, cam
end

-- What it's stood on is under its frame or its sills, not beside its mirrors.
function T.where_a_car_is_stood_on()
  local jack = require('beamngFishing/trip/jack')
  local nodes, c, h = {}, { 0, 0 }, { 1.15, 2.6 }
  for y = -2.4, 2.4, 0.4 do for _, x in ipairs({ -0.42, 0.42 }) do nodes[#nodes + 1] = { x, y, 0.45 } end end      -- (a pickup's rails)
  nodes[#nodes + 1] = { 0.42, -1.5, 0.38 } nodes[#nodes + 1] = { 0.1, 0.9, 0.1 }                     -- (one hangs lower; something low in the middle)
  local k = jack.corners(nodes, c, h)
  h_ = require('helpers')
  h_.near(k[1][1], 0.42, 1e-9) h_.near(k[1][2], -1.5, 1e-9) h_.near(k[1][3], 0.38, 1e-9) h_.near(k[2][1], -0.42, 1e-9) h_.near(k[4][3], 0.45, 1e-9) h_.eq(k[4][2] > 0, true)
  local x, z = jack.sill(nodes, c, h, -1, 0.1) h_.near(x, -0.38, 1e-9) h_.near(z, 0.45, 1e-9)
  h_.near(jack.corners({}, c, h)[1][3], jack.SILL, 1e-9, 'nothing known: as wide as it is')
  local n, m = jack.stack(0.45) h_.eq(n, 2) h_.near(m, 0.225, 1e-9) n, m = jack.stack(0.19) h_.eq(n, 1) h_.near(m, 0.19, 1e-9)
  h_ = nil
end

function T.a_car_drives_off_its_jack()
  local jack = require('beamngFishing/trip/jack')
  local j, gone, was = { x = 0.8, y = -0.4, cx = 0, cy = 0, hx = 0.9, hy = 2 }, 0, jack.gone
  jack.gone = function() gone = gone + 1 end
  jack.astray(1, j, { 0.8, -0.35 })
  h.eq(j.stray, false, 'still under the sill')
  jack.astray(1, j, { 0.8, 1.2 })
  h.eq(j.stray, true) h.eq(gone, 0, 'not while the car is over it')
  jack.astray(1, j, { 0.8, 2.6 })
  h.eq(gone, 1, 'there it lies')
  jack.gone = was
end

function T.a_lent_car_stays_whole()
  local cars, list = require('beamngFishing/trip/cars'), shop.listOf
  local of = cars.of
  cars.of = function() return { owner = 'lent' } end
  core_vehicle_manager = core_vehicle_manager or { getVehicleData = function() return nil end }
  local ok, why = pcall(shop.stuck, 1, 'bonnet')
  cars.of = of
  assert(ok and why and why:find('Loaner'), tostring(why))
end

function T.an_engine_says_what_it_is_and_gives()
  local d = { mainEngine = { maxRPM = 6000, friction = 10, dynamicFriction = 0, torque = { { 'rpm', 'torque' }, { 0, 0 }, { 1000, 110 }, { 6000, 110 }, { 7000, 0 } } },
    activePartsData = { e = { information = { name = '1.5L DOHC I4 Engine' } }, g = { information = { name = '5-Speed Manual Transmission' } } } }
  local what, hp = parts.tells(d, { id = 'engine', part = 'e' })
  h.eq(what, '1.5L DOHC I4') h.eq(hp, 84, '100 Nm at 6000')
  h.eq(parts.told(what, hp), '1.5L DOHC I4, 84 hp')
  what, hp = parts.tells(d, { id = 'gearbox', part = 'g' })
  h.eq(what, '5-Speed Manual') h.eq(hp, nil)
  h.eq(parts.tells(d, { id = 'bonnet', part = 'e' }), nil)
  -- (boost where its wastegate holds it; what's bolted on adds)
  d.mainEngine.turbocharger = 'turbo'
  d.turbo = { wastegateStart = 10, engineDef = { { 'rpm', 'efficiency', 'exhaustFactor' }, { 0, 1, 1 }, { 7000, 1, 1 } } }
  assert(parts.power(d) > 130 and parts.power(d) < 145, parts.power(d))
  d.mainEngine.torqueModIntake = { { 'rpm', 'torque' }, { 0, 0 }, { 6000, 20 } }
  assert(parts.power(d) > 150, parts.power(d))
  d.mainEngine.supercharger, d.sc = 'sc', {}
  what, hp = parts.tells(d, { id = 'engine', part = 'e' })
  h.eq(what, '1.5L DOHC I4, supercharged') h.eq(hp, nil, 'no number rather than one too low')
  h.eq(parts.power({}), nil, 'an electric one') h.eq(parts.told(nil, nil), nil)
end

function T.a_found_engine_is_mostly_a_common_one()
  local list, n = { plain = { Population = 5000 }, sport = { Population = 500 }, race = { Population = 20 }, joke = { Population = 0 }, none = {} }, {}
  local r = h.rng(7)
  for _ = 1, 4000 do local k = parts.pick(list, r()) n[k] = (n[k] or 0) + 1 end
  assert(n.plain > 2500 and n.sport > 500 and n.race > 60 and n.race < 300, string.format('%d %d %d', n.plain, n.sport, n.race))
  h.eq(n.joke, nil) h.eq(n.none, nil) h.eq(parts.pick({}, 0.5), nil)
end

function T.a_car_saved_on_its_stands_hangs_there_again()
  local jack, cars, items, profile = require('beamngFishing/trip/jack'), require('beamngFishing/trip/cars'), require('beamngFishing/items'), require('beamngFishing/profile')
  local was = { all = items.all, frame = items.frame, remove = items.remove, carried = items.carried, lift = cars.lift, of = cars.of, tell = cars.tell }
  local p = profile.new and profile.new() or profile.sanitize({})
  p.camp = { jack = 1 }
  local lying, lifted, removed = {}, nil, nil
  items.all, items.carried = function() return lying end, function() return nil end
  items.frame = function() return { centre = vec3(102, 50, 3) } end
  items.remove = function(id) removed = id lying[id] = nil end
  cars.lift, cars.tell = function(_, h1) lifted = h1 end, function() end
  local rec = { owner = 'you', at = { x = 100, y = 50, z = 3 }, jack = { side = 1, x = 0.7, y = 0, h = 0.28 } }
  cars.of = function() return rec end
  jack.setup({ P = function() return p end, touch = function() end }, shop)
  jack.start()
  -- out of the bag
  h.eq(jack.back(5, rec), true) h.eq(lifted, 0.28) h.near(jack.height(5), 0.28, 1e-9) h.eq(p.camp.jack or 0, 0, 'not in the bag as well')
  -- the car was put away far off, and its jack lies there
  jack.start()
  lying[77], lifted = { kind = 'jack', data = { kind = 'camp', id = 'jack', key = 'k1' } }, nil
  h.eq(jack.back(5, rec), true) h.eq(removed, 77) h.eq(lifted, 0.28)
  -- let down: a car on its wheels, and nothing to remember
  jack.pumpBy(5, -1)
  h.eq(rec.jack, nil)
  -- no jack anywhere: it sits down
  jack.start()
  rec.jack, lifted = { h = 0.28 }, nil
  h.eq(jack.back(5, rec), false) h.eq(rec.jack, nil) h.eq(lifted, nil)
  for k, f in pairs(was) do if k == 'lift' or k == 'of' or k == 'tell' then cars[k] = f else items[k] = f end end
end

function T.what_came_off_lies_beside_the_car_each_by_itself()
  local car = { x = 0, y = 0, hx = 0.95, hy = 2.4 }
  -- engine, gearbox and exhaust of a car with its engine lengthways; you stand at its left front
  local list = { { 0, -1.6, 0.35, 0.4 }, { 0, -0.7, 0.16, 0.8 }, { 0, 0.9, 0.7, 1.8 } }
  local you = { 1.6, -2.7, 0.4, 0.4 }
  local out = parts.layout(list, car, { you }, 1)
  for i, a in ipairs(list) do
    assert(out[i] and out[i][1] - a[3] >= 0.95, i .. ' is beside the car, on your side')
    assert(math.abs(out[i][2] - a[2]) < 1.7, i .. ' lies about where it sat')
    assert(math.abs(out[i][1] - you[1]) > a[3] + 0.4 or math.abs(out[i][2] - you[2]) > a[4] + 0.4, 'not on your feet')
    for k = 1, i - 1 do
      local b = list[k]
      assert(math.abs(out[i][1] - out[k][1]) > a[3] + b[3] or math.abs(out[i][2] - out[k][2]) > a[4] + b[4], i .. ' lies in ' .. k)
    end
  end
  -- a wall on that side: the other
  out = parts.layout(list, car, {}, 1, function(x) return x < 0 end)
  for i in ipairs(list) do assert(out[i][1] < -0.95) end
  -- nowhere: beside you, as ever
  h.eq(parts.layout(list, car, {}, 1, function() return false end)[1], false)
end

function T.an_engine_is_not_torn_by_its_exhaust()
  local cars = require('beamngFishing/trip/cars')
  local was = cars.units
  cars.units = function() return { engine = { id = 'engine', path = '/e/', part = 'v6' }, exhaust = { id = 'exhaust', path = '/e/x/', part = 'pipes' } } end
  shop.changed(77)
  shop.dev.ctx({ send = function() end, st = function() return {} end })
  shop.says(77, { wear = { ['/e/v6'] = { 100, 0, 0 }, ['/e/x/pipes'] = { 40, 30, 0 } } })
  local cond, words, hurts = shop.how(77, cars.units().engine)
  assert(cond > 0.8 and not words:find('torn'), words) h.eq(hurts, nil, 'nothing but its bar on the card')
  cond, words, hurts = shop.how(77, cars.units().exhaust)
  assert(cond < 0.8 and words:find('torn'), words) h.eq(hurts, 'torn')
  h.eq(units.scrap(0.5), nil) h.eq(units.scrap(0.05), 'scrap')
  -- (its card, the unbolter on it: how worn is the bar's to say)
  local function at(e)
    for i = 1, 60 do local n = debug.getupvalue(shop.gun.info, i) if n == 'bolted' then debug.setupvalue(shop.gun.info, i, e) return end end
    error('nothing is aimed at')
  end
  at({ id = 77, name = 'Covet', far = 9, unit = { id = 'exhaust', name = 'Exhaust', path = '/e/x/', part = 'pipes' } })
  local c = shop.gun.info()
  h.eq(c.name, 'Exhaust') h.eq(c.detail, 'torn · step closer') h.eq(c.level, cond)
  at({ id = 77, name = 'Covet', far = 0.5, unit = { id = 'exhaust', name = 'Exhaust', path = '/e/x2/', part = 'pipes2' } })
  c = shop.gun.info()
  h.eq(c.detail, nil, 'nothing to say but the bar') assert(c.level > 0.8)
  at(nil)
  -- (... and a part that lies there)
  shop.dev.ctx({ send = function() end, st = function() return {} end, weightText = function(kg) return string.format('%.2f kg', kg) end })
  local items = require('beamngFishing/items')
  local get, box = items.get, { kind = 'part', data = { name = 'Transmission', kg = 42, cond = 0.08, from = 'Ibishu Covet' } }
  items.get = function() return box end
  c = shop.hold.card(1)
  h.eq(c.detail, '42 kg · scrap · from an Ibishu Covet') h.eq(c.level, 0.08)
  box.data.cond = 0.4
  h.eq(shop.hold.card(1).detail, '42 kg · from an Ibishu Covet')
  items.get = get
  cars.units = was
  shop.changed(77)
end

function T.what_sits_behind_the_panels_is_found_the_nearest_first()
  -- (a car with its engine lengthways, in its own frame: x left, y to the rear, z up)
  local boxes = { { id = 'engine', at = { 0, -1.6, 0.55 }, half = { 0.35, 0.4, 0.36 } }, { id = 'gearbox', at = { 0, -0.7, 0.3 }, half = { 0.16, 0.5, 0.17 } },
    { id = 'exhaust', at = { 0, 0.9, 0.15 }, half = { 0.7, 1.8, 0.12 } }, { id = 'radiator', at = { 0, -2.1, 0.5 }, half = { 0.3, 0.05, 0.2 } } }
  local function look(o, to)
    local d = { to[1] - o[1], to[2] - o[2], to[3] - o[3] }
    local l = math.sqrt(d[1] ^ 2 + d[2] ^ 2 + d[3] ^ 2)
    return parts.behind(boxes, o, { d[1] / l, d[2] / l, d[3] / l }, 2.6)
  end
  h.eq(look({ 0, -3.1, 1.55 }, { 0, -1.6, 0.5 })[1], 'engine', 'past the radiator, over it')
  local before = look({ 0, -3.1, 1.55 }, { 0, -2.1, 0.55 })
  h.eq(before[1], 'radiator', 'over the grille') h.eq(before[2], 'engine')
  local over = look({ 0.9, -2.0, 1.55 }, { 0, -1.0, 0.4 })
  h.eq(over[1], 'engine') h.eq(over[2], 'gearbox', 'and what hangs on it')
  h.eq(look({ 0, 3.4, 1.55 }, { 0.3, 2.4, 0.3 })[1], 'exhaust', 'from behind, standing')
  local side, far = look({ 1.7, 0.9, 1.55 }, { 0.6, 0.9, 0.3 })
  h.eq(side[1], 'exhaust', 'and over the sill') assert(far.exhaust > 0.5 and far.exhaust < 2)
  h.eq(#look({ 3, 0, 1.55 }, { 6, 0, 1.55 }), 0, 'looking away')
end

return T
