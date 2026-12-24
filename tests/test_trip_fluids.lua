-- What a car runs on: the can, what may be poured where, the list under a bonnet, the signs (trip/fluidrules.lua); the car's own rules
-- (bfishFluids.lua): the battery, wear, heat; and the game's side (trip/fluids.lua) with a stand-in car.
require('stubs')
local h = require('helpers')
local R = require('beamngFishing/trip/fluidrules')
local T = {}

local function car(o)
  local d = { fuel = 0.25, oil = 0.5, coolant = 0.1, water = 0, battery = 0.7, cells = 1, leak = 0, cap = { fuel = 40, oil = 3.25, coolant = 4 },
    engine = { gasket = false, rings = false, bearings = false, wear = 0.3, dead = false, running = false, tempC = 60, blockC = 60 }, lid = 'open' }
  for k, v in pairs(o or {}) do d[k] = v end
  return d
end

function T.aCanHoldsOneThing()
  local can = R.can('water', 4)
  h.eq(can.id, 'jerrycan') h.near(can.kg, R.CAN_KG + 4, 1e-9)
  local j, why = R.job(can, 'pump', nil, nil, 1.6)
  h.eq(j, nil) h.eq(why, 'There is water in the can')
  h.eq(R.inside({ of = 'beer', l = 3 }), nil, 'nothing it knows')
  h.eq(R.inside({ of = 'oil', l = 0.001 }), nil, 'dregs')
  local _, l = R.inside({ of = 'fuel', l = 25 })
  h.eq(l, R.CAN_L, 'no more than fits')
end

function T.filledAtAPondAndPouredIn()
  local can, d, s = R.can(), car(), 0
  local j = R.job(can, 'pond')
  h.eq(j.way, 'out') h.eq(j.of, 'water')
  while R.job(can, 'pond') do R.go(can, R.job(can, 'pond'), nil, 0.02) s = s + 0.02 end
  h.near(can.l, R.CAN_L, 0.03) assert(s > 4 and s < 8, 'a few seconds: ' .. s)
  s = 0
  while R.job(can, 'bay', d) do R.go(can, R.job(can, 'bay', d), d, 0.02) s = s + 0.02 end
  local _, why = R.job(can, 'bay', d)
  h.eq(why, 'It is full') h.near(d.coolant, 1, 0.01) h.near(can.l, R.CAN_L - 3.6, 0.05)
  assert(d.water > 0.7 and d.water < 1, 'mostly water now: ' .. d.water)
  assert(s > 2 and s < 8, 'it takes seconds: ' .. s)
end

function T.whatGoesWhere()
  local d = car()
  local function why(can, spot, dd, c) local j, w = R.job(can, spot, dd or d, c) h.eq(j, nil) return w end
  h.eq(why(R.can('oil', 2), 'filler'), 'Only fuel goes in here')
  h.eq(why(R.can('fuel', 2), 'bay'), 'Fuel goes in at the back')
  h.eq(why(R.can('water', 2), 'bay', car({ engine = { tempC = 118 } })), 'Too hot: it spits. Let it cool')
  h.eq(why(R.can('water', 2), 'bay', { air = true, cap = { oil = 3 }, oil = 1, engine = {} }), 'Cooled by air: it has no radiator')
  h.eq(why(R.can('water', 2), 'bay', { cap = { oil = 3 }, oil = 1, engine = {} }), 'There is no radiator in it')
  h.eq(why(R.can('oil', 2), 'bay', { electric = true, cap = {}, engine = {} }), 'It runs on electricity: nothing to pour in')
  h.eq(why(R.can('fuel', 2), 'filler', { electric = true, cap = {}, engine = {} }), 'It runs on electricity')
  h.eq(R.job(R.can('oil', 2), 'bay', d).what, 'oil')
  h.eq(R.job(R.can('coolant', 2), 'bay', d).what, 'coolant')
end

function T.takenOutOfACar()
  local can, d = R.can(), car({ water = 0.8 })
  local j = R.job(can, 'filler', d)
  h.eq(j.way, 'out') h.eq(j.of, 'fuel')
  for _ = 1, 100 do R.go(can, R.job(can, 'filler', d, 'out'), d, 0.05) end
  h.near(d.fuel * 40 + can.l, 10, 0.01, 'no litre lost')
  h.eq(R.job(can, 'filler', d).way, 'in', 'with fuel in it, it pours')
  h.eq(R.job(can, 'filler', d, 'out').way, 'out', 'the wheel turns that round')
  h.eq(R.job(R.can(), 'bay', d).of, 'water', 'what was in the radiator was mostly water')
  h.eq(R.job(R.can(), 'bay', d, 'oil').of, 'oil')
  h.eq(table.concat(R.choices(R.can(), 'bay'), ' '), 'coolant oil')
  h.eq(R.choices(R.can('water', 1), 'pond'), nil)
  local dry = car({ fuel = 0 })
  local _, why = R.job(R.can(), 'filler', dry)
  h.eq(why, 'Its tank is dry')
end

function T.mending()
  local e = { gasket = true, rings = true, bearings = false, wear = 0.5, tempC = 20 }
  h.eq(R.fixes(e), 'gasket') e.gasket = false h.eq(R.fixes(e), 'rings') e.rings = false h.eq(R.fixes(e), 'wear')
  e.wear = 0.1
  local f, why = R.fixes(e)
  h.eq(f, nil) h.eq(why, 'There is nothing to mend')
  f, why = R.fixes({ gasket = true, tempC = 95 })
  h.eq(f, nil) assert(why:find('cool'), why)
  f, why = R.fixes({ gasket = true, running = true })
  h.eq(why, 'Switch the engine off first')
  f, why = R.fixes({ dead = true })
  assert(why:find('seized'), why)
  h.eq(R.fixes({ rings = true, pan = 0.2, tempC = 20 }), 'pan', 'what runs out first') h.eq(R.fixes({ rings = true, pan = 0.002, tempC = 20 }), 'rings')
  h.eq(R.stops(car({ leak = 0.2 })), true)
  local _, no = R.stops(car({ leak = 12 }))
  assert(no:find('hole'), no)
  _, no = R.stops(car())
  h.eq(no, 'It does not leak')
  h.eq(R.leakOf(0.9), 0) h.eq(R.leakOf(nil), 0) assert(R.leakOf(0.1) > R.leakOf(0.4) and R.leakOf(0.4) > 0)
end

function T.theListUnderTheBonnet()
  local rows = R.rows(car({ water = 0.5 }), 'oil')
  local byName = {}
  for _, r in ipairs(rows) do byName[r.name] = r end
  h.eq(#rows, 5) h.eq(byName['Half water'].tone, 'bad') h.eq(byName.Oil.detail, '1.6 of 3.2 l') h.eq(byName.Oil.sel, true)
  h.eq(byName.Fuel.detail, '10 of 40 l') h.eq(byName.Battery.detail, '70 %') h.eq(byName.Engine.detail, 'runs well')
  rows = R.rows(car({ battery = false }))
  h.eq(rows[1].name .. rows[1].detail, 'Batteryout', 'the first line while it is out') h.eq(#rows, 5)
  h.eq(R.rows({ electric = true, fuel = 0.5, cap = {}, engine = {} })[1].name, 'Charge')
  rows = R.rows({ fuel = 0.5, cap = { fuel = 40 }, battery = 0.03, engine = {} })     -- (its engine out)
  h.eq(rows[2].detail, 'none in it') h.eq(rows[3].detail, 'flat')
end

function T.theBatteryDrawnInTheCar()
  local function names(...) local f = {} for _, n in ipairs({ ... }) do f[#f + 1] = { mesh = n } end return table.concat(R.batteryMeshes(f), ' ') end
  h.eq(names('miramar_body', 'miramar_battery', 'miramar_hood'), 'miramar_battery')
  h.eq(names('nine_battery', 'nine_battery_tray', 'nine_battery_wiring', 'nine_battery'), 'nine_battery')
  h.eq(names('schoolbus_batterybox', 'battlehawk_badge', 'sbr_battery_coolinglines_a', 'sbr_wiring_battery_F'), '')
  h.eq(#R.batteryMeshes(nil), 0)
end

function T.signsOnlyInTrouble()
  h.eq(#R.signs(car({ fuel = 0.5 })), 0)
  local s = R.signs(car({ fuel = 0.02, oil = 0.1, battery = 0.05, engine = { tempC = 125 } }))
  h.eq(#s, 4) for _, g in ipairs(s) do h.eq(g.tone, 'bad', g.id) end
  h.eq(#R.signs({ electric = true, fuel = 0.01, engine = {}, cap = {} }), 0)
  local before, now = car(), car({ oil = 0.2, engine = { running = true, hot = true, gasket = true, tempC = 125 } })
  local n = table.concat(R.news(now, before), ' ')
  h.eq(n, 'boil oil gasket') h.eq(#R.news(now, now), 0)
  for _, k in ipairs(R.news(now, before)) do assert(R.LINES[k]) end
end

function T.aRecordForTheCar()
  local x = R.fromRec({ fluids = { fuel = 0.1, battery = 0 }, off = { 'battery', 'wheel_FL' }, units = { radiator = { cond = 0.2 } }, engine = { gasket = true, wear = 0.5 } })
  h.eq(x.battery, false) assert(x.leak > 0 and R.leakOf(0) <= R.HOLE)
  h.eq(x.engine.tempC, 0, 'cold') x.engine.tempC = nil
  h.eq(R.lua(x.engine), '{gasket=true,wear=0.5}')
  assert(load == nil or loadstring('return ' .. R.lua(x))().engine.gasket == true)
  h.eq(R.lua({ a = 0 / 0, b = 'x"y', c = 1 / 0 }), '{}', 'no nonsense, no text')
end

------------------------------------------------------------------------------------------
-- the car's own

local function carLua()
  local f = assert(loadfile(ROOT .. '/mod/beamng_fishing/lua/vehicle/extensions/bfishFluids.lua'))
  return f()
end

function T.theBatteryCarriesSoMuch()
  local V = carLua()
  h.eq(V.crank(1), 1) h.eq(V.crank(0.05), 0) assert(V.crank(0.1) < 0.6 and V.crank(0.1) > 0.4)
  h.eq(V.bright(0.5), 1) h.eq(V.bright(0.02), 0)
  local function lasts(e) local c, s = 1, 0 while c > V.FLAT and s < 1e5 do c = c - V.drain(e) s = s + 1 end return s end
  h.near(lasts({ cranking = true, on = true }), 42, 3, 'cranking')
  assert(lasts({ lights = 2, on = true }) > 600 and lasts({ lights = 2, on = true }) < 1000, 'high beams forgotten')
  assert(V.drain({ on = true, rpm = 2000, lights = 2 }) <= 0.0004, 'driving with the lights on, it holds or fills')
  assert(V.drain({ on = true, rpm = 2500, lights = 0 }) < 0, 'driving fills it')
  h.eq(V.FLAT, R.FLAT)
end

function T.withoutOilItWears()
  local V = carLua()
  h.eq(V.wears(0.5, 3000), 0)
  h.near(1 / V.wears(0, 3000), V.DRY_S, 1e-6)
  assert(V.wears(0.15, 3000) < V.wears(0, 3000) * 0.3, 'a little oil goes a long way')
  assert(V.burns(1, 3000) > 20 * V.burns(0.2, 3000))
  assert(V.burns(0, 3000, true) > 0)
  -- a tired engine (0.6) drinks a litre in about 45 minutes, not in five
  local s = 0.87 / V.burns(0.6, 2500)
  assert(s > 1800 and s < 6000, 's a litre: ' .. s)
end

-- (each time a car was made anew its engine had the wear in its condition and got it once more: 1.25 of friction, 1.5, 1.75. Seen in the game, 24 December 2026)
function T.theWearIsNoPartOfItsCondition()
  local V = carLua()
  local e = { damageFrictionCoef = 1.1 + V.WEAR_FRICTION * 0.5, damageDynamicFrictionCoef = 1 + V.WEAR_DRAG * 0.5, damageIdleAVReadErrorRangeCoef = 1 + V.WEAR_ROUGH * 0.5, fastIgnitionErrorChance = V.WEAR_MISS * 0.5 }
  local l = V.less(e, 0.5)
  h.near(l.damageFrictionCoef, 1.1, 1e-9, 'what a crash did stays') h.near(l.damageDynamicFrictionCoef, 1, 1e-9) h.near(l.damageIdleAVReadErrorRangeCoef, 1, 1e-9) h.near(l.fastIgnitionErrorChance, 0, 1e-9)
  h.eq(V.less(e, 9).damageFrictionCoef, 1, 'never better than new') h.eq(V.less({}, 0.5).damageFrictionCoef, nil, 'an electric one has none')
  V.forgive()                                          -- (one without an engine: nothing to take back, and no error)
  h.eq(V.unfelt(function() return 'its condition' end), 'its condition') h.eq(V.unfelt(function() error('no') end), nil)
end

function T.aHitOilPanIsADriveHome()
  local V = carLua()
  -- (a tree at walking pace: the game would have it empty in three minutes)
  h.near(V.drips(0, 0.02), V.PAN_LMIN, 1e-9) assert(V.drips(0, 0.001) < 0.1) h.eq(V.drips(0.1, 0), 0.1)
  assert(3.25 * 0.7 / V.PAN_LMIN > 6, 'minutes till the lamp comes on, from full')
  local rows = R.rows(car({ engine = { pan = 0.3, wear = 0.1, tempC = 60 } }))
  h.eq(rows[#rows].name .. ': ' .. rows[#rows].detail, 'Oil pan: hit, it runs out')
  local now, was = car({ engine = { pan = 0.2 } }), car({ engine = { pan = 0 } })
  h.eq(R.news(now, was)[1], 'pan') h.eq(#R.news(now, now), 0) assert(R.LINES.pan)
end

function T.aTankIsForAFewRoads()
  local V = carLua()
  -- (12 l in it, a covet's 0.115 l a km)
  local l, km = 12, 0
  while l > 0 and km < 200 do l = V.thirsty(l, l - 0.0115, 40, 1) km = km + 0.1 end
  assert(km > 28 and km < 42, 'km: ' .. km)
  h.eq(V.thirsty(12, 10, 40, 1), 10, 'taken out with a can') h.eq(V.thirsty(10, 20, 40, 1), 20, 'filled up')
end

function T.withoutCoolantItCooks()
  local V = carLua()
  h.eq(V.heats(0.4, 3000, 1), 0) h.near(V.heats(0, 3000, 1), V.HOT_KS, 1e-9)
  assert(V.heats(0.2, 3000, 1) < V.heats(0, 3000, 1) * 0.5)
end

------------------------------------------------------------------------------------------
-- the game's side

function T.whatOthersAskAndTell()
  local F = require('beamngFishing/trip/fluids')
  local cmds, ears, emitted, active = {}, {}, {}, true
  local objs = { [7] = { queueLuaCommand = function(_, s) cmds[#cmds + 1] = s end } }
  be.getObjectByID = function(_, id) return objs[id] end
  local hands = { register = function() end, looker = function() end, looking = function() end }
  F.setup({ hands = hands, on = function(e, f) ears[e] = f end, emit = function(...) emitted[#emitted + 1] = { ... } end, active = function() return active end,
    area = function() end, state = function() return {} end, player = function() return { walking = true } end, banner = function() end, message = function() end })
  F.start({}, { trouble = 1.5 })
  h.eq(F.read(7), nil) h.eq(F.draw(7, 0.01, 1), false, 'not known yet')
  local rec = { id = 'c1', model = 'covet', fluids = { fuel = 0.2, coolant = 0.1, battery = 0.5 }, engine = { wear = 0.4 } }
  ears.carOn(7, rec)
  assert(cmds[#cmds]:find('fuel=0.2') and cmds[#cmds]:find('trouble=1.50') and cmds[#cmds]:find('wear=0.4'), cmds[#cmds])
  h.eq(F.read(7).fuel, 0.2, 'what it was told, till it answers')
  F.says(7, car({ fuel = 0.19 }))
  h.eq(F.read(7).fuel, 0.19) h.eq(F.engine(7).wear, 0.3)
  h.eq(F.draw(7, 0.01, 1), true)
  F.says(7, car({ fuel = 0.18, engine = { hot = true, tempC = 121, blockC = 125, wear = 0.3 } }))
  h.eq(emitted[1][1], 'boil')
  h.eq(F.snapshot(7).engine.tempC, 125)
  ears.unitOff(7, 'radiator', {})
  h.eq(F.read(7).coolant, 0, 'the coolant went with it')
  ears.carOff(7, rec)
  h.eq(rec.fluids.fuel, 0.18) h.eq(rec.engine.tempC, nil, 'cold when you come back')
  h.eq(F.read(7), nil)
  F.stop()
end

return T
