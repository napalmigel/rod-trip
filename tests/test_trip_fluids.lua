-- What a car runs on: the can, what may be poured where, the list under a bonnet, the signs (trip/fluidrules.lua); the car's own rules
-- (bfishFluids.lua): the battery, an engine's age and harm; and the game's side (trip/fluids.lua) with a stand-in car.
require('stubs')
local h = require('helpers')
local R = require('beamngFishing/trip/fluidrules')
local T = {}

local function car(o)
  local d = { fuel = 0.25, oil = 0.5, coolant = 0.1, water = 0, battery = 0.7, cells = 1, leak = 0, cap = { fuel = 40, oil = 3.25, coolant = 4 },
    engine = { gasket = false, rings = false, bearings = false, km = 171000, dead = false, running = false, tempC = 60, blockC = 60 }, lid = 'open' }
  for k, v in pairs(o or {}) do d[k] = v end
  return d
end

function T.aCanHoldsOneThing()
  local can = R.can('water', 4)
  h.eq(can.id, 'jerrycan') h.near(can.kg, R.CAN_KG + 4, 1e-9)
  local j, why = R.job(can, 'pump', nil, nil, 1.6)
  h.eq(j, nil) h.eq(why, 'Can already holds water')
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
  h.eq(why, 'Coolant full') h.near(d.coolant, 1, 0.01) h.near(can.l, R.CAN_L - 3.6, 0.05)
  assert(d.water > 0.7 and d.water < 1, 'mostly water now: ' .. d.water)
  assert(s > 2 and s < 8, 'it takes seconds: ' .. s)
end

-- What leaves the car is in the can, at any frame rate (24 December 2026: over 30 frames a second each frame's drops were less than 'dregs' and gone: a can could never be filled from empty, and a radiator ran out into nowhere).
function T.nothingIsLostAtAnyFrameRate()
  for _, fps in ipairs({ 20, 30, 60, 100, 240 }) do
    local can, d = R.can(), car({ coolant = 0.5 })
    local had = d.coolant * d.cap.coolant
    for _ = 1, fps * 2 do local j = R.job(can, 'bay', d, 'out') if not j then break end R.go(can, j, d, 1 / fps) end
    h.near(can.l or 0, had - d.coolant * d.cap.coolant, 1e-6, 'drained at ' .. fps) h.near(can.l, 2 * R.SUCK, 0.03, 'as much at ' .. fps)
    -- the thinnest of all, oil, in and out again; petrol by a hose; the can tipped out
    can, d = R.can('oil', 1), car({ oil = 0 })
    for _ = 1, fps * 2 do local j = R.job(can, 'bay', d, 'in') if j then R.go(can, j, d, 1 / fps) end end
    h.near(d.oil * d.cap.oil, 2 * R.OILY, 0.03, 'oil at ' .. fps) h.near(d.oil * d.cap.oil + can.l, 1, 1e-6)
    can, had = R.can(), d.oil * d.cap.oil
    for _ = 1, fps do local j = R.job(can, 'bay', d, 'out', 'oil') if j then R.go(can, j, d, 1 / fps) end end
    h.near(can.l, R.SUCK, 0.03, 'oil out at ' .. fps) h.near(can.l + d.oil * d.cap.oil, had, 1e-6)
    can, d = R.can(), car({ fuel = 0.25 })
    for _ = 1, fps do local j = R.job(can, 'filler', d, 'out') if j then R.go(can, j, d, 1 / fps) end end
    h.near(can.l + d.fuel * 40, 10, 1e-6, 'siphoned at ' .. fps) h.near(can.l, R.SUCK, 0.03)
    can = R.can('water', 9)
    for _ = 1, fps do R.change(can, 'water', -R.TIP / fps) end
    h.near(can.l, 9 - R.TIP, 1e-6)
    can = R.can()
    for _ = 1, fps do local j = R.job(can, 'pond') if j then R.go(can, j, nil, 1 / fps) end end
    assert((can.l or 0) > 0.5, 'dipped at ' .. fps .. ': ' .. tostring(can.l))
  end
end

function T.whatGoesWhere()
  local d = car()
  local function why(can, spot, dd, c) local j, w = R.job(can, spot, dd or d, c) h.eq(j, nil) return w end
  h.eq(why(R.can('oil', 2), 'filler'), 'Only for fuel')
  h.eq(why(R.can('fuel', 2), 'bay'), 'Fuel goes in at the back')
  h.eq(why(R.can('water', 2), 'bay', car({ engine = { tempC = 118 } })), 'Too hot: let it cool first')
  h.eq(why(R.can('water', 2), 'bay', { air = true, cap = { oil = 3 }, oil = 1, engine = {} }), 'Air-cooled: no radiator')
  h.eq(why(R.can('water', 2), 'bay', { cap = { oil = 3 }, oil = 1, engine = {} }), 'No radiator')
  h.eq(why(R.can('oil', 2), 'bay', { electric = true, cap = {}, engine = {} }), 'Electric car: nothing to fill here')
  h.eq(why(R.can('fuel', 2), 'filler', { electric = true, cap = {}, engine = {} }), 'Electric car: no fuel tank')
  h.eq(R.job(R.can('oil', 2), 'bay', d).what, 'oil')
  h.eq(R.job(R.can('coolant', 2), 'bay', d).what, 'coolant')
end

function T.takenOutOfACar()
  local can, d = R.can(), car({ water = 0.8 })
  local j, no = R.job(can, 'filler', d, 'in')
  h.eq(j, nil) h.eq(no, 'Can empty', 'it never turns over by itself')
  j = R.job(can, 'filler', d, 'out')
  h.eq(j.way, 'out') h.eq(j.of, 'fuel')
  for _ = 1, 100 do R.go(can, R.job(can, 'filler', d, 'out'), d, 0.05) end
  h.near(d.fuel * 40 + can.l, 10, 0.01, 'no litre lost')
  h.eq(R.job(can, 'filler', d, 'in').way, 'in') h.eq(R.job(can, 'filler', d, 'out').way, 'out')
  h.eq(R.job(R.can(), 'bay', d, 'out').of, 'water', 'what was in the radiator was mostly water')
  h.eq(R.job(R.can(), 'bay', d, 'out', 'oil').of, 'oil') h.eq(select(2, R.job(R.can(), 'bay', d, 'in', 'oil')), 'Can empty')
  h.eq(select(2, R.job(R.can('fuel', 1), 'bay', d, 'out')), 'Can already holds fuel')
  -- a choice of the two only while it's empty and takes out; what its card is about, can or can't
  h.eq(R.either(R.can(), 'bay', d, 'out'), true) h.eq(R.either(R.can(), 'bay', d, 'in'), false) h.eq(R.either(R.can('oil', 1), 'bay', d, 'out'), false) h.eq(R.either(R.can(), 'filler', d, 'out'), false)
  local function about(...) return table.concat({ R.about(...) }, ' ') end
  h.eq(about(R.can('water', 1), 'bay', d, 'in'), 'coolant water') h.eq(about(R.can(), 'bay', d, 'out', 'oil'), 'oil oil') h.eq(about(R.can(), 'bay', d, 'out'), 'coolant water') h.eq(about(R.can(), 'filler', d, 'in'), 'fuel fuel')
  -- its badge on the bar
  h.eq(R.badge(R.can('oil', 4)).liquid, 'oil') h.near(R.badge(R.can('oil', 4)).level, 0.4, 1e-9) h.eq(R.badge(R.can()).liquid, nil) h.eq(R.badge({ id = 'mug' }), nil)
  local dry = car({ fuel = 0 })
  local _, why = R.job(R.can(), 'filler', dry, 'out')
  h.eq(why, 'Fuel tank empty')
end

function T.mending()
  local e = { gasket = true, rings = true, bearings = false, km = 265000, tempC = 20 }
  h.eq(R.fixes(e), 'gasket') e.gasket = false h.eq(R.fixes(e), 'rings') e.rings = false h.eq(R.fixes(e), 'wear')
  e.km = 77000
  local f, why = R.fixes(e)
  h.eq(f, nil) h.eq(why, 'Nothing to repair')
  e.harm = { damageFrictionCoef = 2 } h.eq(R.fixes(e), 'wear', 'it ran dry once')
  f, why = R.fixes({ gasket = true, tempC = 95 })
  h.eq(f, nil) assert(why:find('cool'), why)
  f, why = R.fixes({ gasket = true, running = true })
  h.eq(why, 'Switch the engine off first')
  f, why = R.fixes({ dead = true })
  assert(why:find('seized'), why)
  h.eq(R.fixes({ rings = true, pan = 0.2, tempC = 20 }), 'pan', 'what runs out first') h.eq(R.fixes({ rings = true, pan = 0.002, tempC = 20 }), 'rings')
  h.eq(R.stops(car({ leak = 0.2 })), true)
  local _, no = R.stops(car({ leak = 12 }))
  assert(no:find('another radiator'), no)
  _, no = R.stops(car())
  h.eq(no, 'No leak')
  h.eq(R.leakOf(0.9), 0) h.eq(R.leakOf(nil), 0) assert(R.leakOf(0.1) > R.leakOf(0.4) and R.leakOf(0.4) > 0)
end

function T.theListUnderTheBonnet()
  local rows = R.rows(car({ water = 0.5 }), { what = 'oil', way = 'in', from = 0.2 })
  local byName = {}
  for _, r in ipairs(rows) do byName[r.name] = r end
  h.eq(#rows, 5) h.eq(byName['Half water'].tone, 'bad') h.eq(byName.Oil.detail, '1.6 of 3.2 l') h.eq(byName.Oil.sel, true)
  h.eq(byName.Oil.way, 'in') h.eq(byName.Oil.from, 0.2) h.eq(byName.Fuel.way, nil) h.eq(byName['Half water'].say, 'top it up before you drive') h.eq(byName['Half water'].icon, 'coolant') h.eq(byName.Fuel.say, 'low')
  h.eq(R.rows(car({ water = 0.9 }))[3].icon, 'water')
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
  h.eq(R.lua(x.engine), '{gasket=true,km=265000}', 'an old road: as many km as its wear was')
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
  -- somebody at its lighter: driving it fills all the same, by night too, and at idle it lasts; with the engine off it's flat within half an hour
  local body = require('beamngFishing/trip/body')
  local _, run = body.lighter({ charge = 0.5 }, true)
  local _, off = body.lighter({ charge = 0.5 }, false)
  assert(V.drain({ on = true, rpm = 1800, lights = 0 }) + run < -0.0007, 'driving') assert(V.drain({ on = true, rpm = 1800, lights = 1 }) + run < 0, 'by night')
  assert(V.drain({ on = true, rpm = 750, lights = 0 }) + run <= 0, 'at idle') assert(1 / (V.drain({ on = true, rpm = 750, lights = 1 }) + run) > 25 * 60, 'at idle with the lights on')
  local s = 1 / (V.drain({}) + off) assert(s > 10 * 60 and s < 30 * 60, 'the engine off: ' .. s / 60 .. ' min')
  h.eq(V.FLAT, R.FLAT)
end

-- How worn an engine is, is the game's to say: its own odometer and its own damage numbers, one state of the two for everybody who asks.
function T.howOldAnEngineIs()
  local V = carLua()
  for _, km in ipairs({ 0, 30000, 86000, 218000, 312000, 500000, 900000 }) do h.near(R.age(km), V.age(km), 1e-12) end
  h.eq(R.age(nil), 0) h.eq(R.age(20000), 0) h.eq(R.age(600000), 1)
  h.near(R.life({ km = 200000 }), 0.64, 0.005) h.near(R.life({ km = 200000 }), V.life(200000, 1), 1e-12)
  h.near(R.life({ km = 30000, harm = { damageFrictionCoef = 3 } }), 0.5, 1e-9) h.near(R.life({ harm = { fastIgnitionErrorChance = 0.1, damageFrictionCoef = 1 } }), 0.75, 1e-9)
  h.near(R.life({ gasket = true }), 0.3, 1e-9) h.eq(R.life({ km = 1, dead = true }), 0) h.eq(R.life({ harm = { damageFrictionCoef = 10000 } }), 0)
  for _, c in ipairs({ 0.2, 0.6, 0.9 }) do h.near(R.life({ km = R.kmFor(c) }), c, 1e-9, 'a loose one: its card and it say the same') end
  h.eq(R.kmFor(1), 0)
  -- an old road's: once, never fewer km than its car had
  local e = R.engineOf({ gasket = false, wear = 0.4 }, 160000)
  h.near(e.km, 218000, 1e-6) h.eq(e.wear, nil) h.eq(R.engineOf({ wear = 0.4 }, 249000).km, 249000) h.eq(R.engineOf({ wear = 1 }).dead, true)
  h.near(R.engineOf(e, 400000).km, 218000, 1e-6, 'and not again') h.eq(R.engineOf({ km = 5, wear = 0.9 }).km, 5) h.eq(next(R.engineOf(nil)), nil)
  -- an old one drinks: a litre in an hour or two at 220 000 km, one like new nothing
  assert(V.burns(1, 3000) > 20 * V.burns(0.2, 3000)) h.eq(V.burns(V.age(20000), 3000), 0) assert(V.burns(0, 3000, true) > 0)
  local s = 0.87 / V.burns(V.age(312000), 2500)
  assert(s > 1800 and s < 6000, 's a litre: ' .. s)
end

-- A car round an engine that keeps its state as the game's does (combustionEngine.lua, partCondition.lua): what's written down of it, and its friction all in all.
local function engineCar()
  local fluidReservoirs = { oil = { currentMass = 3, initialMass = 3 }, coolant = { currentMass = 5, initialMass = 5 } }
  local fluidLeakRates, constants, particleTicks = { oil = {}, coolant = {} }, { minimumOilMass = 0.2, minimumCoolantMass = 1.5, coolantTemperatureDamageThreshold = 120, maxCoolantTemperature = 130 }, {}
  local missingOilDamage, now = 0, 0
  local partOdometerAbsoluteBaseValues, partOdometerRelativeStartingValues = {}, {}
  local e = { name = 'mainEngine', type = 'combustionEngine', friction = 12, initialFriction = 12, starterTorque = 100, starterMaxAV = 50, outputAV1 = 0, ignitionCoef = 0,
    damageFrictionCoef = 1, damageDynamicFrictionCoef = 1, damageIdleAVReadErrorRangeCoef = 1, fastIgnitionErrorChance = 0, slowIgnitionErrorChance = 0, wearIdle = 1 }
  e.thermals = { engineBlockTemperature = 20, reset = function() return fluidReservoirs, fluidLeakRates, constants, particleTicks, missingOilDamage end, getPartConditionRadiator = function() return 1, {} end,
    setPartConditionRadiator = function() end, setPartConditionThermals = function() end }
  local KEYS = { 'damageFrictionCoef', 'damageDynamicFrictionCoef', 'damageIdleAVReadErrorRangeCoef', 'fastIgnitionErrorChance', 'slowIgnitionErrorChance' }
  function e.setPartCondition(_, _, m, is) e.wearIdle = 1 + 9 * R.age(m / 1000) for i, k in ipairs(KEYS) do e[k] = type(is) == 'table' and is[k] or i < 4 and 1 or 0 end if type(is) == 'table' and is.isBroken then e.lockUp() end end
  function e.getPartCondition() local is = { isBroken = e.isBroken } for _, k in ipairs(KEYS) do is[k] = e[k] end return R.life({ harm = is }), is end
  -- (combustionEngine.lua's lockUp and enable, and its flood)
  e.waterDamageNodes, e.floodLevel, e.outputTorqueState, e.outputAVState, e.isDisabled, e.isBroken, e.starterDisabled = { 1 }, 0, 1, 1, false, false, false
  function e.lockUp() e.outputTorqueState, e.outputAVState, e.isDisabled, e.isBroken, e.starterDisabled = 0, 0, true, true, true end
  function e.enable() e.outputTorqueState, e.isDisabled, e.starterDisabled = 1, false, false end
  function e.scaleFriction(d, k) d.friction = d.friction * k end
  function e.scaleFrictionInitial(d, k) d.friction = d.initialFriction * k end
  local was = {}
  local G = { powertrain = { getDevice = function() return e end }, damageTracker = { setDamage = function() end }, energyStorage = { getStorages = function() return {} end },
    v = { data = { powertrain = { { name = 'mainEngine', partPath = '/e/v6' } }, nodes = {} } }, electrics = { values = {}, setIgnitionLevel = function() end },
    extensions = { odometer = { getRelativeRecording = function() return now end } }, obj = { getEnvTemperature = function() return 293 end, queueGameEngineLua = function(_, s) was.said = s end, getId = function() return 1 end,
      getGroundSpeed = function() return 0 end, getOriginalNodePositionRelative = function() return vec3(0, 0, 0) end, inWater = function() return e.sunk == true end },
    partCondition = { getRootPartOdometerValue = function() return (partOdometerAbsoluteBaseValues['/e/v6'] or 0) + (partOdometerRelativeStartingValues['/e/v6'] or 0) end,
      initConditions = function(all, m) local c = all and all['/e/v6'] or { odometer = m }
        partOdometerAbsoluteBaseValues['/e/v6'], partOdometerRelativeStartingValues['/e/v6'] = c.odometer, now
        e:setPartCondition(nil, c.odometer, c.is or 1) end } }
  local had = {}
  for k, x in pairs(G) do had[k] = { rawget(_G, k) } rawset(_G, k, x) end
  local V = carLua()
  V.onExtensionLoaded()
  local car = { e = e, V = V, off = function() for k in pairs(G) do rawset(_G, k, had[k][1]) end end,
    dry = function(m) missingOilDamage = missingOilDamage + m e:scaleFrictionInitial(1 + missingOilDamage) end, hot = function(k) e:scaleFriction(k) end, drive = function(m) now = now + m end,
    run = function(s) for _ = 1, s * 10 do V.updateGFX(0.1) end end, all = function() return e.friction * e.damageFrictionCoef end,
    told = function() V.watch(true) V.watch(false) V.updateGFX(0.1) return assert(loadstring('return ' .. was.said:match("%d,(%b{})%)")))() end,
    save = function() local _, is = e:getPartCondition() return { ['/e/v6'] = { odometer = partOdometerAbsoluteBaseValues['/e/v6'] + now - partOdometerRelativeStartingValues['/e/v6'], is = is } } end }
  return car
end

-- (each time a car was made anew its engine had the wear in its condition and got it once more: 1.25 of friction, 1.5, 1.75. Seen in the game, 24 December 2026. The same with what it has suffered now)
function T.nothingCountsTwice()
  local c = engineCar()
  local ok, err = pcall(function()
    c.V.set({ engine = { km = 218000 } })                          -- (told before its parts have a condition)
    partCondition.initConditions(nil, 170000 * 1000)                -- (dressed as old as its car)
    c.run(4)
    h.near(c.told().engine.km, 218000, 0.6, 'its engine is another age than the car') h.near(c.e.wearIdle, 1 + 9 * 0.4, 1e-6) h.eq(c.e.damageFrictionCoef, 1)
    h.near(c.told().engine.life, 0.6, 0.001) h.eq(c.told().engine.harm, nil)
    c.drive(12000) c.run(1)
    h.near(c.told().engine.km, 218012, 0.6, 'and gets older on the road')
    -- it runs dry: stiffer, and that's written down in the game's own number, the same friction all in all
    for _ = 1, 20 do c.dry(0.05) c.run(1) end
    h.near(c.all(), 24, 1e-6) h.near(c.e.damageFrictionCoef, 2, 1e-6) h.eq(c.e.friction, 12)
    c.hot(1.1) h.near(c.all(), 26.4, 1e-6, 'the heat multiplies') c.dry(0.05) h.near(c.all(), 27, 1e-6, 'and the oil it lacks adds up')
    c.run(1)
    local f, km, d = c.all(), c.told().engine.km, c.told().engine
    h.near(d.harm.damageFrictionCoef, f / 12, 0.001) h.near(d.life, 0.6 * (1 - (f / 12 - 1) / 4), 0.002)
    -- gone on with four times: the car is made, given its parts' conditions, told its record, in either order
    for i = 1, 4 do
      local s, rec = c.save(), { gasket = false, km = d.km, harm = d.harm }
      c.off() c = engineCar()
      if i % 2 == 0 then c.V.set({ engine = rec }) partCondition.initConditions(s) else partCondition.initConditions(s) c.V.set({ engine = rec }) end
      c.dry(0.04) c.run(1)                                          -- (it drops on its wheels)
      c.run(5)
      d = c.told().engine
      h.near(c.all(), f, 0.02, 'time ' .. i) h.near(d.km, km, 0.6)
    end
    -- another engine in its place: its own km, nothing of the old one's harm
    c.V.set({ engine = { km = 90000 } })
    h.eq(c.e.damageFrictionCoef, 1) h.near(c.told().engine.km, 90000, 0.6)
    -- a kit: what it has suffered is gone, and some of its km
    c.V.set({ engine = { km = 218000, harm = { damageFrictionCoef = 2.5, fastIgnitionErrorChance = 0.1 } } })
    h.eq(c.e.damageFrictionCoef, 2.5) h.eq(c.e.fastIgnitionErrorChance, 0.1)
    c.V.mend('wear')
    h.near(c.all(), 12, 1e-6) h.eq(c.e.fastIgnitionErrorChance, 0) h.near(c.told().engine.km, 118000, 0.6)
    c.V.mend('wear') h.near(c.told().engine.km, c.V.KIT_LEAST, 0.6) c.V.mend('wear') h.near(c.told().engine.km, c.V.KIT_LEAST, 0.6, 'as good as it gets by a road')
  end)
  c.V.onExtensionUnloaded()
  c.off()
  assert(ok, err)
  c.e.damageFrictionCoef = 1 c.e:scaleFriction(2) h.eq(c.e.friction, 24, 'its own functions are its own again') h.eq(c.e.damageFrictionCoef, 1)
  local V = carLua()
  h.near(V.stiffer(1, 1.5, 1), 1.5, 1e-9) h.near(V.stiffer(1.5, 1.6, 1.5), 1.6, 1e-9, 'only what is new') h.near(V.stiffer(2, 1.1, 1.6), 2.1, 1e-9, 'it began again') h.eq(V.stiffer(2, 1, 1), 2)
end

-- An engine that swallowed water isn't one that seized (a Moonhawk that slid into a lake on its first day, 'it needs another engine'): out of the water a kit and fresh oil save it.
function T.oneThatDrownedCanBeSaved()
  local c = engineCar()
  local ok, err = pcall(function()
    c.V.set({ oil = 0.8, engine = { km = 218000 } })
    partCondition.initConditions(nil, 218000 * 1000) c.run(4)
    -- the game floods it and locks it up, as one that seized; its flood level tells the two apart
    c.e.sunk, c.e.floodLevel = true, 0.95
    c.e.lockUp()
    local d = c.told()
    h.eq(d.engine.drowned, true) h.eq(d.engine.dead, false) h.eq(d.engine.wet, true)
    h.eq(select(2, R.fixes(d.engine)), 'Get the car out of the water first')
    c.e.sunk = false
    d = c.told() h.eq(R.fixes(d.engine), 'water', 'cold or not')
    h.eq((R.engineWords(d.engine)), 'water in it') h.near(R.life(d.engine), 0.6 * 0.4, 1e-9)
    -- gone on with: broken is all the game writes down of it, the rest is the record's
    local s, rec = c.save(), { km = 218000, drowned = 33 }
    c.off() c = engineCar()
    c.V.set({ oil = 0.8, engine = rec }) partCondition.initConditions(s) c.run(4)
    d = c.told() h.eq(d.engine.drowned, true) h.eq(d.engine.dead, false) h.eq(c.e.isDisabled, true)
    -- the kit, a day and a half later
    c.V.dry(R.soaked(36), R.DRAINED)
    d = c.told()
    h.eq(d.engine.drowned, false) h.eq(d.engine.dead, false) h.eq(c.e.isDisabled, false) h.eq(c.e.isBroken, false) h.eq(c.e.outputAVState, 1) h.eq(c.e.floodLevel, 0)
    h.near(c.e.damageFrictionCoef, 1 + R.SOAK + 1.5 * R.SOAK_DAY, 1e-9) h.near(d.oil, R.DRAINED, 1e-3) h.near(d.engine.km, 218000, 1)
    c.run(5) h.eq(c.told().engine.drowned, false, 'and it stays dry')
    -- another engine in a car whose own had drowned is no drowned one
    c.e.floodLevel = 0.95 c.e.lockUp() h.eq(c.told().engine.drowned, true)
    c.e.floodLevel = 0 c.e.enable() c.e.isBroken, c.e.outputAVState = false, 1
    c.V.set({ engine = { km = 90000 } }) h.eq(c.told().engine.drowned, false) h.eq(c.e.isDisabled, false)
    -- one that seized stays so
    c.e.lockUp() d = c.told() h.eq(d.engine.dead, true) h.eq(d.engine.drowned, false)
    c.V.dry(R.soaked(0), 0.05) h.eq(c.e.isDisabled, true) h.eq(select(2, R.fixes(d.engine)), 'Engine seized: needs another engine')
  end)
  c.V.onExtensionUnloaded() c.off()
  assert(ok, err)
  -- how much stays: next to nothing at once, more for each day, not hopeless
  h.near(R.life({ harm = { damageFrictionCoef = 1 + R.soaked(0).damageFrictionCoef } }), 0.98, 1e-9) assert(R.soaked(24).damageFrictionCoef > R.soaked(1).damageFrictionCoef) h.eq(R.soaked(nil).damageFrictionCoef, R.SOAK_MOST) h.eq(R.soaked(1e5).damageFrictionCoef, R.SOAK_MOST)
  assert(R.life({ harm = { damageFrictionCoef = 1 + R.SOAK_MOST } }) >= 0.8)
  -- old roads: what hasn't suffered by heat or without oil hasn't seized
  h.eq(R.maybeDrowned({ dead = true, km = 5 }), true) h.eq(R.maybeDrowned({ dead = true, harm = { damageFrictionCoef = 9 } }), false) h.eq(R.maybeDrowned({ dead = true, bearings = true }), false) h.eq(R.maybeDrowned({}), false)
  -- the words: once when it happens, on the list what helps
  local now, was = car({ engine = { drowned = true } }), car({ engine = {} })
  h.eq(R.news(now, was)[1], 'drowned') assert(R.LINES.drowned:find('engine kit')) h.eq(#R.signs(now), 0)
  local rows = R.rows(now)
  h.eq(rows[#rows].name .. ': ' .. rows[#rows].detail .. ', ' .. rows[#rows].say, 'Engine: water in it, an engine kit, then fresh oil')
end

function T.aHitOilPanIsADriveHome()
  local V = carLua()
  -- (a tree at walking pace: the game would have it empty in three minutes)
  h.near(V.drips(0, 0.02), V.PAN_LMIN, 1e-9) assert(V.drips(0, 0.001) < 0.1) h.eq(V.drips(0.1, 0), 0.1)
  assert(3.25 * 0.7 / V.PAN_LMIN > 6, 'minutes till the lamp comes on, from full')
  local rows = R.rows(car({ engine = { pan = 0.3, km = 77000, tempC = 60 } }))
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
  -- (on BeamNG.Earth, whose ways are as long as they are: what the game burns, however hard the road)
  h.eq(V.thirsty(12, 11.99, 40, 1.5, 0), 11.99) h.near(V.thirsty(12, 11.99, 40, 1.5, 1), 11.99 - 0.01 * V.THIRST * 1.5, 1e-9)
end

------------------------------------------------------------------------------------------
-- the game's side

function T.whatOthersAskAndTell()
  local F = require('beamngFishing/trip/fluids')
  local cmds, ears, emitted, active = {}, {}, {}, true
  local area, shore = {}, nil
  local objs = { [7] = { queueLuaCommand = function(_, s) cmds[#cmds + 1] = s end, getPosition = function() return vec3(0, 0, 0) end } }
  be.getObjectByID = function(_, id) return objs[id] end
  local hands = { register = function() end, looker = function() end, looking = function() end }
  F.setup({ hands = hands, on = function(e, f) ears[e] = f end, emit = function(...) emitted[#emitted + 1] = { ... } end, active = function() return active end,
    area = function() end, state = function(n) return n == 'career' and area or {} end, hour = function() return 15 end,
    water = { surfaceAt = function(p) return shore and p.x > shore and { z = -1 } or nil end }, player = function() return { walking = true } end, banner = function() end, message = function() end })
  F.start({}, { trouble = 1.5 })
  h.eq(F.read(7), nil) h.eq(F.draw(7, 0.01, 1), false, 'not known yet')
  local rec = { id = 'c1', model = 'covet', fluids = { fuel = 0.2, coolant = 0.1, battery = 0.5 }, engine = { wear = 0.4 }, km = 170000, units = {} }
  ears.carOn(7, rec)
  assert(cmds[#cmds]:find('fuel=0.2') and cmds[#cmds]:find('trouble=1.50') and cmds[#cmds]:find('km=218000') and not cmds[#cmds]:find('wear'), cmds[#cmds])
  assert(cmds[#cmds]:find('thirst=1'), 'a small map: thirstier') h.eq(#cmds, 2) assert(cmds[1]:find('trouble=1.50,thirst=1'))
  local level = rawget(_G, 'getCurrentLevelIdentifier')
  rawset(_G, 'getCurrentLevelIdentifier', function() return 'beamng_earth' end)
  F.apply(7, rec.fluids)                               -- (made anew, gone on with, bought: all come by here)
  assert(cmds[#cmds]:find('trouble=1.50,thirst=0'), 'the planet: as the game burns it')
  ears.how({ trouble = 0.6 })
  assert(cmds[#cmds]:find('trouble=0.60,thirst=0')) ears.how({ trouble = 1.5 })
  rawset(_G, 'getCurrentLevelIdentifier', level)
  h.eq(F.read(7).fuel, 0.2, 'what it was told, till it answers')
  F.says(7, car({ fuel = 0.19 }))
  h.eq(F.read(7).fuel, 0.19) h.eq(F.engine(7).km, 171000)
  h.eq(F.draw(7, 0.01, 1), true)
  F.says(7, car({ fuel = 0.18, engine = { hot = true, tempC = 121, blockC = 125, km = 171000 } }))
  h.eq(emitted[1][1], 'boil')
  h.eq(F.snapshot(7).engine.tempC, 125)
  -- an engine that comes off: the car has told by then that there's none in it. What the game wrote down of it says what it is, and its card says the same
  rec.units.engine = nil
  F.says(7, { fuel = 0.18, cap = { fuel = 40 }, engine = { gasket = false } })
  F.save() h.eq(rec.units.engine, nil, 'none in it: no word on it')
  local off = { unit = 'engine', cond = 0.9, km = 170000, own = { cond = { ['v6/block'] = { odometer = 5 }, v6 = { odometer = 218000000, integrityState = { powertrain = { mainEngine = { damageFrictionCoef = 3,
    damageDynamicFrictionCoef = 1, fastIgnitionErrorChance = 0, thermals = { pistonRingsDamaged = false } } } } } } } }
  ears.unitOff(7, 'engine', off)
  h.eq(off.engine.km, 218000) h.eq(off.engine.harm.damageFrictionCoef, 3) h.eq(off.engine.harm.fastIgnitionErrorChance, nil) h.near(off.cond, 0.6 * 0.5, 1e-9) h.eq(off.km, 218000) h.near(off.oil, 0.5, 1e-9)
  ears.unitOn(7, 'engine', off)
  assert(cmds[#cmds]:find('damageFrictionCoef=3') and cmds[#cmds]:find('km=218000'), cmds[#cmds])
  ears.unitOn(7, 'engine', { cond = 0.6 }) assert(cmds[#cmds]:find('km=218000') and not cmds[#cmds]:find('damageFriction'), 'one that was found: as old as its card says')
  -- one that drowned: the hour it did is kept, in the car, with the engine, in the record
  area.log = { days = 3 }
  F.says(7, car({ engine = { drowned = true, km = 171000 } }))
  h.eq(F.engine(7).drowned, 2 * 24 + 15) area.log.days = 5 F.says(7, car({ engine = { drowned = true, km = 171000 } })) h.eq(F.engine(7).drowned, 63, 'when it happened, not now')
  F.save() h.eq(rec.engine.drowned, 63) assert(not rec.engine.dead)
  off = { unit = 'engine', cond = 0.9, own = { cond = { v6 = { odometer = 171000000, integrityState = { powertrain = { mainEngine = { damageFrictionCoef = 1, isBroken = true } } } } } } }
  ears.unitOff(7, 'engine', off) h.eq(off.engine.drowned, 63) h.eq(off.engine.dead, false) assert(off.cond > 0.2)
  ears.unitOn(7, 'engine', off) assert(cmds[#cmds]:find('drowned=63') and cmds[#cmds]:find('dead=false'), cmds[#cmds])
  F.says(7, car({ engine = { km = 171000 } })) h.eq(F.engine(7).drowned, nil)
  -- an old road's: 'dead', nothing else wrong with it, and water by it
  F.says(7, car({ engine = { dead = true, km = 171000 } }))
  F.slow(0.5, nil) h.eq(F.engine(7).dead, true, 'no water anywhere near')
  shore = 15 F.slow(0.5, nil) h.eq(F.engine(7).dead, false) h.eq(F.engine(7).drowned, 4 * 24 + 15) assert(cmds[#cmds]:find('drowned=true'), cmds[#cmds])
  F.says(7, car({ fuel = 0.18, engine = { hot = true, tempC = 121, blockC = 125, km = 171000 } }))
  ears.unitOff(7, 'radiator', {})
  h.eq(F.read(7).coolant, 0, 'the coolant went with it')
  ears.carOff(7, rec)
  h.eq(rec.fluids.fuel, 0.18) h.eq(rec.engine.tempC, nil, 'cold when you come back')
  h.eq(F.read(7), nil)
  F.stop()
end

-- A can at a car as it goes in play, frame by frame: which way is yours to choose, and it stays so whatever the can has in it (24 December 2026: the can ran empty while it poured, and the next press drained the
-- car again, over and over).
function T.theWayIsYoursToChoose()
  local F = require('beamngFishing/trip/fluids')
  local items, lids, sight = require('beamngFishing/items'), F.lids, nil
  local ears, tool, looker, cmds, banners, area = {}, nil, nil, {}, {}, {}
  be.getObjectByID = function(_, id) return id == 7 and { getId = function() return 7 end, getJBeamFilename = function() return 'covet' end, queueLuaCommand = function(_, s) cmds[#cmds + 1] = s end, getPosition = function() return vec3(0, 0, 0) end,
    getDirectionVector = function() return vec3(0, 1, 0) end, getDirectionVectorUp = function() return vec3(0, 0, 1) end } or nil end
  local rec = { kind = 'camp', id = 'jerrycan' }
  local carried = 1
  local was = { items.carried, items.get, items.setWork, items.setMass, lids.state, lids.handle, items.all }
  items.carried = function() return carried end
  items.get = function(id) return id == 1 and { kind = F.CAN, data = rec } or nil end
  items.setWork, items.setMass = function() end, function() end
  items.all = function() return {} end
  lids.state, lids.handle = function() return 'open' end, function() end
  local purse = { money = 50 }
  local ok, err = pcall(function()
    F.setup({ hands = { register = function(x) tool = tool or x end, looker = function(x) looker = looker or x end, looking = function() end }, on = function(e, f) ears[e] = f end, emit = function() end,
      active = function() return true end, area = function(n) return area[n] end, state = function() return {} end, water = {}, player = function() return { walking = true } end, menuOpen = function() return false end,
      banner = function(w) banners[#banners + 1] = w end, message = function() end, sfx = { loop = function() end, play = function() end, SOUNDS = {} }, send = function() end, saveProfile = function() end,
      P = function() return purse end })
    F.start({}, {})
    local eyes, ahead, down = vec3(0, -1.5, 1.2), vec3(0, 1, 0), nil
    local function said() local n = 0 for _, c in ipairs(cmds) do for l in c:gmatch('bfishFluids%.add%("coolant",([%-%d%.]+)') do n = n + tonumber(l) end end cmds = {} return n end
    local function run(s, fps) for _ = 1, math.floor(s * fps + 0.5) do tool.update(1 / fps, eyes, ahead) end end
    local function hud() local s = { gauges = {}, itemKeys = { { key = 'LMB', text = 'x' }, { key = '', text = 'The car is shut' } } } tool.hud(s) h.eq(#s.itemKeys, 1, 'no word on its doors') return s end
    local function words() local out = {} for _, k in ipairs(tool.keys(1, true)) do out[#out + 1] = k.key .. ' ' .. k.text end return table.concat(out, ', ') end
    for _, fps in ipairs({ 20, 30, 60, 100, 240 }) do
      ears.carOn(7, { id = 'c1', name = 'Ibishu Covet', model = 'covet', fluids = {}, units = {} })
      F.says(7, car({ at = { engine = { x = 0, y = 0, z = 1.2 }, filler = { x = 3, y = 3, z = 1 } } }))
      R.change(rec, 'coolant', 1 - (rec.l or 0)) said() banners = {}
      run(0.3, fps)
      local s = hud()
      h.eq(s.tool.flow.way, 'in') h.eq(s.tool.flow.ok, true) h.eq(s.tool.flow.liquid, 'coolant') h.eq(s.panel.car, true) assert(words():find('R Drain instead') and not words():find('MW'), words())
      tool.press() run(0.8, fps)
      s = hud() h.eq(s.tool.flow.busy, true)
      for _, r in ipairs(s.panel.rows) do if r.sel then down = r end end
      h.eq(down.id, 'coolant') h.near(down.from, 0.1, 1e-9) assert(down.value > 0.15, 'it rises: ' .. down.value)
      -- held on and on: the can runs dry, and that's that
      run(3, fps)
      h.eq(table.concat(banners, '|'), 'Can empty') h.near(said(), 1, R.DREGS + 1e-3, 'all of it in the car, at ' .. fps) h.eq(rec.l, 0)
      s = hud() h.eq(s.tool.flow.way, 'in', 'it did not turn round') h.eq(s.tool.flow.ok, false) h.eq(s.tool.flow.why, 'Can empty')
      tool.release() tool.press() run(2, fps) tool.release()
      h.near(said(), 0, 1e-9, 'pressed again: nothing is drained, at ' .. fps) h.eq(rec.l, 0) h.eq(#banners, 2)
      -- R: out of the car; and round again
      tool.reload()
      s = hud() h.eq(s.tool.flow.way, 'out') h.eq(s.tool.flow.ok, true) assert(words():find('R Pour in instead') and words():find('MW Switch to oil'), words())
      tool.press() run(1.25, fps) tool.release()
      h.near(rec.l, R.SUCK, 0.05, 'in the can at ' .. fps) h.near(said(), -rec.l, 1e-3, 'and out of the car')
      h.eq(hud().tool.flow.way, 'out', 'with something in it, still out')
      tool.reload() h.eq(hud().tool.flow.way, 'in')
      -- out of the hands and in again: begun anew
      tool.reload() carried = nil run(0.2, fps) carried = 1 run(0.2, fps) h.eq(hud().tool.flow.way, 'in')
      -- the wheel: only what an empty can takes out
      tool.resize(1) R.change(rec, 'coolant', -5) tool.reload() h.eq(hud().tool.flow.liquid, 'coolant') tool.resize(1) h.eq(hud().tool.flow.liquid, 'oil')
      tool.press() run(1, fps) tool.release() h.eq(rec.of, 'oil') tool.reload() R.change(rec, 'oil', -5) carried = nil run(0.2, fps) carried = 1
    end
    -- one that's for sale: nothing in, nothing out, its battery stays
    local outing = require('beamngFishing/outing')
    outing.notFor = function(id) return id == 7 end
    said() run(0.3, 60)
    h.eq(hud().tool.flow.ok, false) h.eq(hud().tool.flow.why, 'For sale: buy first')
    tool.press() run(1, 60) tool.release() h.eq(said(), 0)
    carried = nil
    local card = looker.look(eyes, ahead, nil)
    assert(card.detail:find('for sale', 1, true), card.detail) h.eq(card.grab, nil) for _, k in ipairs(card.keys) do h.eq(k.key, 'E') end
    outing.notFor = nil
    assert(looker.look(eyes, ahead, nil).grab, 'yours: it comes out')
    -- the pump, no can: litres and dollars, at any frame rate
    carried = nil
    for _, fps in ipairs({ 20, 30, 60, 100, 240 }) do
      local paid = 0
      area.career = { pumps = function() return { vec3(0, 1, 0) } end, price = function() return 1.5 end, pay = function(n) paid = paid + n end }
      F.says(7, car({ fuel = 0.25, at = { engine = { x = 0, y = 0, z = 1.2 } } })) cmds = {}
      local at = vec3(0, 0, 1.2)
      local s = looker.look(at, vec3(0, 1, -0.35):normalized(), nil)
      h.eq(s.name, 'Gas pump') s.grab(true)
      for _ = 1, fps * 2 do tool.update(1 / fps, at, ahead) end
      s.grab(false)
      local l = 0
      for _, c in ipairs(cmds) do for x in c:gmatch('bfishFluids%.add%("fuel",([%-%d%.]+)') do l = l + tonumber(x) end end
      h.near(l, 2 * R.PUMP, 0.01, 'litres at ' .. fps) h.eq(paid, math.ceil(2 * R.PUMP * 1.5 - 0.005), 'dollars at ' .. fps)
    end
    carried = 1
  end)
  ears.carOff(7, { id = 'c1' }) F.stop()
  items.carried, items.get, items.setWork, items.setMass, lids.state, lids.handle, items.all = unpack(was, 1, 7)
  assert(ok, err)
end

return T
