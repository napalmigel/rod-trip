-- A car's fluids and its engine's health in a trip (any car: the game side, beamngFishing/trip/fluids.lua, loads this extension into it
-- and unloads it when the trip ends). The game itself simulates fuel, oil and coolant (powertrain/combustionEngineThermals.lua: how
-- much there is, temperatures, leaks, a blown head gasket): this reads and fills them through that module's own tables, which are
-- local to it (debug.getupvalue, as the game's own ai.lua does). What it adds: the 12 V battery (the starter, the lights and whoever
-- plugs in drain it, the alternator fills it: low, it cranks slowly and the lights go dim), water as a coolant that boils sooner, an
-- engine that wears without oil and then drinks it, trouble slow enough to be driven home with, and signs of it.
--   set({ fuel, oil, coolant, water, battery (0..1; false: there is none), cells, leak (l a minute), engine = { gasket, rings, bearings, wear,
--         dead, tempC }, off, trouble })   what's given is set, the rest stays. off: its ignition is switched off
--   add(what, litres, waterShare)   poured in; litres < 0: taken out. coolant: how much of it is water (1: all)
--   draw(rate, s)           rate (share of a full battery a second; < 0: into it) for s seconds
--   push(x, y, n, top)      somebody leans on it: n newtons that way (level), less the nearer it is to top m/s; asked for again every 0.1 s
--   mend(what)              'gasket', 'rings', 'bearings', 'pan' (the oil pan) whole again; 'leak': the radiator holds
--   spit()                  steam out of a hot radiator that's opened
--   watch(on)               somebody looks at it: it tells more often
-- It answers beamngFishing_core.tripSays('fluids', id, { ... }) (tell).
local M = {}

M.TELL_S = 1.0          -- s between reports
M.WATCH_S = 0.2         -- ... while somebody looks at it
-- the battery: a full one's worth of ...
M.CRANK_S = 45          -- s of cranking
M.ON_S = 10800          -- s of ignition with the engine off (a key forgotten over a meal is no flat battery)
M.LOW_S = 1500          -- s of low beams
M.HIGH_S = 900          -- s of high beams
M.BLINK_S = 3600        -- s of hazards, fog lights: each
M.CHARGE_S = 900        -- s the alternator needs from flat to full, engine at CHARGE_RPM or more (a third of that at idle)
M.CHARGE_RPM = 1800
M.WEAK, M.FLAT = 0.30, 0.06    -- charge: under WEAK it cranks slowly, under FLAT the starter only clicks
M.CRANK_MIN = 0.42      -- the starter's strength just over FLAT, against a full battery's
M.SLOW_S = 3.0          -- s longer it cranks before it catches, just over FLAT (measured on a covet: from 0.12 down it doesn't catch at all)
M.BUMP_MS, M.BUMP_S = 1.8, 1.0      -- m/s: rolling this fast, the ignition on, it starts without the starter; s it tries
M.DIM, M.DARK = 0.25, 0.03     -- charge: under DIM the lights fade, at DARK they're out (engine off)
-- the fuel
M.THIRST = 2            -- times more than it burns goes besides, at trouble 1: maps are small, and a tank would outlast the road (measured on a covet: 11.5 l on 100 km)
-- the coolant
M.WATER_C = 14          -- deg C sooner that pure water boils than coolant
M.SPITS_C = 103         -- deg C: hotter, an opened radiator spits
M.GASKET_KGS = 0.012    -- kg/s a blown head gasket loses, running (the game's 0.1 has it dry before the next bend)
M.OPEN_COOL_S = 200     -- s an engine standing with its lid open takes to lose two thirds of its heat (shut: 5 times that)
M.LEAN = 0.35           -- level: under this it runs hot (the game's own engine hardly minds: 93 deg C after 2 minutes at 60 km/h with none)
M.HOT_KS = 0.75         -- deg C a second the block gains with no coolant at all, pulling at 3000 rpm
M.GASKET_C, M.GASKET_S = 138, 30    -- deg C, s: hotter than this the head gasket goes, in so many s at 12 deg C more
M.COOKS_C, M.COOK_S = 150, 420      -- deg C: hotter than this it wears, in so many s from new to seized at 50 deg C more
-- the oil
M.RINGS_KGS = 0.0022    -- kg/s worn-out rings burn at 3000 rpm (the game's 0.01: an engine's fill in five minutes)
M.BURN_KGS = 0.0009     -- kg/s a completely worn engine burns at 3000 rpm (an engine like new: next to nothing)
M.OIL_LOW = 0.30        -- level: under this it wears, the lamp comes on
M.OIL_KNOCK = 0.12      -- level: under this it knocks
M.DRY_S = 260           -- s at 3000 rpm without any oil from new to seized
M.PAN_LMIN = 0.35       -- l/min the worst hit oil pan drips, running (the game's: up to 60); a fifth of that while it stands
M.BEARING_S = 700       -- s at 3000 rpm with its bearings gone to seized
-- what a worn engine (1: about to seize) is like
M.WEAR_FRICTION, M.WEAR_DRAG, M.WEAR_ROUGH, M.WEAR_MISS = 0.5, 0.7, 14, 0.14   -- more friction, drag, uneven idle, misfires

local AV2RPM = 9.549296596425384

local eng, th = nil, nil        -- the engine, its thermals
local res, leaks, consts, puffs = nil, nil, nil, nil   -- the thermals' own tables: what's in it, the leaks, its limits, when it steams next
local base = nil                -- the engine as it was made: { torque, boils, most (deg C) }
local places = nil              -- where things are: node ids and points
local tellIn, told = 0, nil
local watched = false
local drawn = 0                 -- share of the battery taken by draw() since the last frame
local knockT, clickT, steamT = 0, 0, 0
local shove = nil               -- it's leaned on: { way, n, top, left (s) }
local bump, bumpWait = nil, 0   -- s left of a bump start; s till the next try
local mass = nil                -- kg, all of it
local cooked = 0                -- s the head gasket has been too hot (GASKET_S: it goes)
local was = {}                  -- what a frame before was like: { cranking, boiling, dead }

-- What's this car's and not the game's: it stays through a reset.
local st = { battery = 1, cells = 1, water = 0, wear = 0, pan = 0 }      -- (pan: l/min its oil pan drips)
local panSet = 0                -- kg/s we gave the game's oil pan last
local forgiven = 0              -- s in which an oil pan said to be hit is whole: the hit was the car's own shape put back (M.forgive)
local trouble = 1               -- everything that wears, burns and drains, times this
local keep = nil                -- the levels a moment ago, put back after the game has reset the car

------------------------------------------------------------------------------------------
-- the rules (pure)

-- The starter's strength, 0..1, by the battery's charge.
function M.crank(charge)
  if charge <= M.FLAT then return 0 end
  if charge >= M.WEAK then return 1 end
  return M.CRANK_MIN + (1 - M.CRANK_MIN) * (charge - M.FLAT) / (M.WEAK - M.FLAT)
end

-- How bright the lights are, 0..1.
function M.bright(charge)
  return math.max(0, math.min(1, (charge - M.DARK) / (M.DIM - M.DARK)))
end

-- What the battery loses (> 0) or gains in a second: e: { cranking, on (ignition), rpm (0: not running), lights (0, 1, 2), extra (how many more) }.
function M.drain(e)
  local out = 0
  if e.cranking then out = out + 1 / M.CRANK_S end
  if e.on then out = out + 1 / M.ON_S end
  if e.lights == 1 then out = out + 1 / M.LOW_S elseif e.lights == 2 then out = out + 1 / M.HIGH_S end
  out = out + (e.extra or 0) / M.BLINK_S
  if (e.rpm or 0) > 0 then out = out - math.min(1, 0.33 + 0.67 * math.max(0, e.rpm - 800) / (M.CHARGE_RPM - 800)) / M.CHARGE_S end
  return out
end

-- How fast it wears (share of an engine a second) at that oil level and rpm; bearings: they're gone; block: deg C.
function M.wears(oil, rpm, bearings, block)
  local k = rpm / 3000
  local dry = oil < M.OIL_LOW and ((M.OIL_LOW - oil) / M.OIL_LOW) ^ 2 / M.DRY_S or 0
  return k * (dry + (bearings and 1 / M.BEARING_S or 0) + math.max(0, (block or 0) - M.COOKS_C) / 50 / M.COOK_S)
end

-- What too little coolant does: deg C a second into the block. coolant: its level; load: how hard it pulls (0..1).
function M.heats(coolant, rpm, load)
  if coolant >= M.LEAN then return 0 end
  return M.HOT_KS * (M.LEAN - coolant) / M.LEAN * rpm / 3000 * (0.45 + 0.55 * math.max(0, math.min(1, load)))
end

-- kg/s of oil it burns.
function M.burns(wear, rpm, rings)
  return rpm / 3000 * (M.BURN_KGS * wear ^ 2 + (rings and M.RINGS_KGS or 0))
end

------------------------------------------------------------------------------------------
-- the car

-- The local tables a function of the game's uses, by their names.
local function inside(fn, names)
  local out = {}
  if not (debug and debug.getupvalue and fn) then return out end
  for i = 1, 80 do
    local n, val = debug.getupvalue(fn, i)
    if not n then break end
    if names[n] then out[n] = val end
  end
  return out
end

local function mean(ids)
  local s, n = vec3(0, 0, 0), 0
  for _, c in ipairs(ids) do
    s = s + obj:getOriginalNodePositionRelative(c)
    n = n + 1
  end
  return n > 0 and s / n or nil
end

-- Where the engine and the filler are (points from the reference node, the model's axes: left +x, back +y, up +z).
local function findPlaces()
  places = {}
  if not eng then return end
  local block = {}
  for _, n in ipairs(eng.engineBlockNodes or {}) do block[#block + 1] = n end
  if #block == 0 and eng.engineNodeID then block[1] = eng.engineNodeID end
  local e = mean(block)
  if e then
    local top = e.z
    for _, n in ipairs(block) do top = math.max(top, obj:getOriginalNodePositionRelative(n).z) end
    places.engine = vec3(e.x, e.y, top)
  end
  -- the wheels: where the middle and the back of the car are
  local front, back, half, high = math.huge, -math.huge, 0, 0
  for _, w in pairs(wheels and wheels.wheels or {}) do
    local p, q = w.node1 and obj:getOriginalNodePositionRelative(w.node1), w.node2 and obj:getOriginalNodePositionRelative(w.node2)
    if p and q then
      front, back, half = math.min(front, p.y), math.max(back, p.y), math.max(half, math.abs(p.x), math.abs(q.x))
      high = math.max(high, p.z + (tonumber(w.radius) or 0.3))
    end
  end
  -- the filler: on either flank, over the wheels the tank is nearer to, or on the tank itself where that hangs at the side (a lorry)
  local tank = {}
  for _, s in pairs(energyStorage.getStorages()) do
    for c in pairs(s.fuelNodes or {}) do tank[#tank + 1] = c end
  end
  local t = mean(tank)
  if t then
    local out, inner = 0, math.huge
    for _, c in ipairs(tank) do
      local x = math.abs(obj:getOriginalNodePositionRelative(c).x)
      out, inner = out + x / #tank, math.min(inner, x)
    end
    if (inner > 0.5 and out > 0.95) or half == 0 then places.filler = vec3(math.max(out, 0.3), t.y, t.z)
    else
      local axle = math.abs(t.y - front) < math.abs(t.y - back) and front or back
      places.filler = vec3(half + 0.04, (t.y + axle) / 2 + 0.1, high + 0.16)
    end
  end
end

local function learn()
  eng = powertrain.getDevice('mainEngine')
  if not eng then
    for _, d in pairs(powertrain.getDevicesByCategory and powertrain.getDevicesByCategory('engine') or {}) do eng = eng or d end
  end
  th, res, leaks, consts = nil, nil, nil, nil
  base = eng and eng.starterTorque and { torque = eng.starterTorque } or nil
  if eng and eng.thermals and eng.thermals.getPartConditionRadiator then
    th = eng.thermals
    local t = inside(th.reset, { fluidReservoirs = true, fluidLeakRates = true, constants = true, particleTicks = true })
    res, leaks, consts, puffs = t.fluidReservoirs, t.fluidLeakRates, t.constants, t.particleTicks
    if consts then
      base = base or { torque = 0 }
      base.boils, base.most = consts.coolantTemperatureDamageThreshold, consts.maxCoolantTemperature
    end
  end
  findPlaces()
  was = {}
end

local function electric() return eng ~= nil and eng.type == 'electricMotor' end
local function made() return eng and (eng.jbeamData or v.data[eng.name]) or {} end      -- (the engine as its jbeam has it)
local function airCooled() return made().isAirCooledOnly == true end

-- kg at 0 and at 1.
local function span(what)
  if not (res and consts) then return nil end
  if what == 'oil' then return consts.minimumOilMass, res.oil.initialMass end
  if airCooled() or res.coolant.initialMass <= consts.minimumCoolantMass * 1.02 then return nil end      -- (no radiator)
  return consts.minimumCoolantMass, res.coolant.initialMass
end
M.KGL = { oil = 0.87, coolant = 1 }                   -- kg a litre, as the game has it

local function level(what)
  local lo, hi = span(what)
  if not lo then return nil end
  return math.max(0, math.min(1, (res[what].currentMass - lo) / (hi - lo)))
end

local function setLevel(what, x)
  local lo, hi = span(what)
  if not lo then return end
  -- (a hair under full: the game works its heat capacity out anew only when there's less than at the start)
  res[what].currentMass = lo + (hi - lo) * math.max(0, math.min(0.999, x))
end

-- Litres that fit in from empty to full.
local function holds(what)
  if what == 'fuel' then
    local cap = 0
    for _, s in pairs(energyStorage.getStorages()) do if s.type == 'fuelTank' then cap = cap + (s.capacity or 0) end end
    return cap > 0 and cap or nil
  end
  local lo, hi = span(what)
  return lo and (hi - lo) / M.KGL[what] or nil
end

local function fuel()
  local cap, now, kind = 0, 0, nil
  for _, s in pairs(energyStorage.getStorages()) do
    if s.type == 'fuelTank' and (s.capacity or 0) > 0 then cap, now, kind = cap + s.capacity, now + s.storedEnergy / s.energyCapacity * s.capacity, kind or s.energyType end
  end
  if cap > 0 then return now / cap, kind end
  for _, s in pairs(energyStorage.getStorages()) do if s.type == 'electricBattery' then return s.remainingRatio, 'electricity' end end
end

local function running()
  return eng ~= nil and not electric() and not eng.isDisabled and (eng.ignitionCoef or 0) > 0 and (eng.outputAV1 or 0) > (eng.starterMaxAV or 50) * 0.8
end
local function rpm() return math.abs(eng and eng.outputAV1 or 0) * AV2RPM end

-- The wear, felt: more of it, never less than a crash has done.
local function wearTo(x)
  x = math.max(0, math.min(1, x))
  local d = x - (st.felt or 0)
  st.wear = x
  if not eng or eng.damageFrictionCoef == nil or (math.abs(d) < 0.004 and x < 1 and x > 0) then return end
  st.felt = x
  eng.damageFrictionCoef = math.max(1, eng.damageFrictionCoef + M.WEAR_FRICTION * d)
  eng.damageDynamicFrictionCoef = math.max(1, (eng.damageDynamicFrictionCoef or 1) + M.WEAR_DRAG * d)
  eng.damageIdleAVReadErrorRangeCoef = math.max(1, (eng.damageIdleAVReadErrorRangeCoef or 1) + M.WEAR_ROUGH * d)
  eng.fastIgnitionErrorChance = math.max(0, (eng.fastIgnitionErrorChance or 0) + M.WEAR_MISS * d)
end

-- What fn gives with the wear taken out of the engine for that moment: its parts' condition is written down so (bfishShop.lua). The wear is a number of its own and is felt again in the next car made; with it in the
-- condition too it was felt once more each time (24 December 2026: 1.25 of friction, 1.5, 1.75).
local FELT = { damageFrictionCoef = 'WEAR_FRICTION', damageDynamicFrictionCoef = 'WEAR_DRAG', damageIdleAVReadErrorRangeCoef = 'WEAR_ROUGH', fastIgnitionErrorChance = 'WEAR_MISS' }
-- (e: an engine, x: the wear that's felt in it: what of its numbers is left without it)
function M.less(e, x)
  local out = {}
  for k, by in pairs(FELT) do if e[k] then out[k] = math.max(k == 'fastIgnitionErrorChance' and 0 or 1, e[k] - M[by] * x) end end
  return out
end
function M.unfelt(fn)
  local x, was = st.felt or 0, {}
  if eng and x > 0 and eng.damageFrictionCoef then for k, y in pairs(M.less(eng, x)) do was[k], eng[k] = eng[k], y end end
  local ok, a = pcall(fn)
  for k, y in pairs(was) do eng[k] = y end
  return ok and a or nil
end

local FAULTS = { gasket = { 'headGasketBlown', 'headGasketDamaged', 'coolant', 'headGasket', 'engineBlockOverheatDamage' },
  rings = { 'pistonRingsDamaged', 'pistonRingsDamaged', 'oil', 'pistonRingDamage', 'cylinderWallOverheatDamage' },
  bearings = { 'connectingRodBearingsDamaged', 'rodBearingsDamaged', nil, nil, 'oilOverheatDamage' } }

local function fault(what, on)
  local f = FAULTS[what]
  if not (th and f) or th[f[1]] == on then return end
  if on then
    th.setPartConditionThermals(0, { [f[1]] = true })
  else
    th[f[1]], th[f[5]] = false, 0
    damageTracker.setDamage('engine', f[2], false)
    if f[3] and leaks then leaks[f[3]][f[4]] = 0 end
    if what ~= 'bearings' and eng.outputTorqueState then
      eng.outputTorqueState = math.min(1, eng.outputTorqueState / 0.8)
      damageTracker.setDamage('engine', 'engineReducedTorque', eng.outputTorqueState < 0.999)
    end
  end
end

local function heatTo(c)
  if not th then return end
  local t = math.max(obj:getEnvTemperature() - 273.15, c)
  th.engineBlockTemperature, th.cylinderWallTemperature, th.oilTemperature, th.exhaustTemperature = t, t, t, t
  if th.coolantTemperature then th.coolantTemperature = t end
end

-- How far over what it stands the radiator is damaged, as litres lost a minute.
local function leakTo(lmin)
  if not (th and res and th.setPartConditionRadiator) then return end
  local mass = res.coolant.currentMass
  local bend = tonumber(made().radiatorDeformThreshold) or 0.015
  th.setPartConditionRadiator(0, { radiatorDamage = lmin > 0 and bend + lmin / 60 / 10 or 0, coolantMass = mass })
  if lmin <= 0 then damageTracker.setDamage('engine', 'radiatorLeak', false) end
end
local function leakNow()
  if not (th and span('coolant')) then return 0 end
  local _, s = th.getPartConditionRadiator()
  local bend = tonumber(made().radiatorDeformThreshold) or 0.015
  return math.max(0, (s.radiatorDamage or 0) - bend) * 10 * 60
end

-- What the oil pan loses: lmin litres a minute; hits (the game adds to its own number) only as far as is still a drive home.
local function panTo(lmin)
  st.pan = math.max(0, math.min(M.PAN_LMIN, tonumber(lmin) or 0))
  if leaks then
    leaks.oil.oilpan, leaks.oil.radiator, panSet = 0, 0, 0
    if st.pan <= 0 then damageTracker.setDamage('engine', 'oilpanLeak', false) end
  end
end
-- What it is after a hit: st: l/min before, more: kg/s the game has put on top.
function M.drips(before, more) return math.min(M.PAN_LMIN, before + math.max(0, more) * 60 / M.KGL.oil) end
local function pan(run)
  local more = (leaks.oil.oilpan or 0) + (leaks.oil.radiator or 0) - panSet
  if more > 1e-7 then st.pan = M.drips(st.pan, more) end
  panSet = st.pan / 60 * M.KGL.oil * (run and 1 or 0.2)
  leaks.oil.oilpan, leaks.oil.radiator = panSet, 0
end

local function boilsAt()
  if not (consts and base and base.boils) then return end
  consts.coolantTemperatureDamageThreshold = base.boils - M.WATER_C * st.water
  consts.maxCoolantTemperature = base.most - M.WATER_C * 0.5 * st.water
end

function M.set(t)
  if not eng then learn() end
  if t.trouble then trouble = t.trouble end
  if t.fuel then for _, s in pairs(energyStorage.getStorages()) do if s.type == 'fuelTank' or s.type == 'electricBattery' then s:setRemainingRatio(t.fuel) end end end
  if t.oil then setLevel('oil', t.oil) end
  if t.coolant then setLevel('coolant', t.coolant) end
  if t.water then st.water = math.max(0, math.min(1, t.water)) boilsAt() end
  if t.battery ~= nil then st.battery = t.battery and math.max(0, math.min(1, t.battery)) or false end
  if t.cells then st.cells = math.max(0.15, math.min(1, t.cells)) end
  if t.leak then leakTo(t.leak) end
  local e = t.engine
  if e then
    for what in pairs(FAULTS) do if e[what] ~= nil then fault(what, e[what] == true) end end
    if e.wear then wearTo(e.wear) end
    if e.pan then panTo(forgiven > 0 and 0 or e.pan) end
    if e.tempC then heatTo(e.tempC) end
    if e.dead and eng and eng.lockUp and not eng.isDisabled then eng:lockUp() end
  end
  if t.off then electrics.setIgnitionLevel(0) end
  tellIn = 0
end

function M.add(what, litres, water)
  if not eng then learn() end
  if what == 'fuel' then
    for _, s in pairs(energyStorage.getStorages()) do
      if s.type == 'fuelTank' and math.abs(litres) > 1e-6 then
        local now = s.storedEnergy / s.energyCapacity * s.capacity
        local to = math.max(0, math.min(s.capacity, now + litres))
        s:setRemainingVolume(to)
        litres = litres - (to - now)
      end
    end
  elseif span(what) then
    local lo, hi = span(what)
    local r = res[what]
    local before = r.currentMass
    local kg = litres * M.KGL[what]
    if what == 'coolant' and kg > 0 then
      local mine = before - lo * 0.5                   -- (what's left in the block's own corners hardly mixes)
      st.water = math.max(0, math.min(1, (st.water * mine + (water or 0) * kg) / (mine + kg)))
      boilsAt()
      local env = obj:getEnvTemperature() - 273.15
      if th.coolantTemperature then th.coolantTemperature = (th.coolantTemperature * before + env * kg) / (before + kg) end
    end
    r.currentMass = math.max(lo, math.min(lo + (hi - lo) * 0.999, before + kg))
  end
  if not watched then tellIn = 0 end
end

function M.push(x, y, n, top)
  if not shove then                                    -- (first of all: handbrake off, out of gear)
    input.event('parkingbrake', 0, 1)
    if controller.mainController.shiftToGearIndex then controller.mainController.shiftToGearIndex(0) end
  end
  shove = { vec3(x, y, 0), n, top, 0.25 }
end

-- (on every node by its mass, for the length of the frame: obj:applyClusterLinearAngularAccel lasts one step of the physics, a thirtieth of that)
local function accelerate(way, a, dt)
  for _, n in pairs(v.data.nodes) do obj:applyForceVectorTime(n.cid, way * (a * obj:getNodeMass(n.cid)), dt) end
end

local function lean(dt)
  if not mass then
    mass = 0
    for _, n in pairs(v.data.nodes) do mass = mass + obj:getNodeMass(n.cid) end
  end
  local speed = obj:getVelocity():dot(shove[1])
  accelerate(shove[1], shove[2] / mass * math.max(0, math.min(1, 1.4 * (1 - speed / shove[3]))), dt)
  shove[4] = shove[4] - dt
  if shove[4] <= 0 then shove = nil end
end

function M.draw(rate, s) drawn = drawn + rate * s end

-- A car from a road that began before its own dents stopped counting as blows (bfishShop.lua, which has just made the engine as good as new): what
-- they did to its oil pan is taken back as well, whether its levels come before that or after, and its honest wear is felt again.
function M.forgive()
  forgiven = 5
  panTo(0)
  st.felt = 0
  wearTo(st.wear)
end

function M.mend(what)
  if what == 'leak' then leakTo(0) elseif what == 'pan' then panTo(0) else fault(what, false) end
  tellIn = 0
end

local function steam(n, strong)
  local a = eng and eng.engineBlockNodes or {}
  if #a < 2 then return end
  for i = 1, n do obj:addParticleByNodesRelative(a[2], a[1], (i % 2 == 0 and 1 or -1) * math.random() * (strong or 1), 35, 0, 1) end
end
function M.spit() steam(8, 3) end

-- The lid over the engine: 'shut', 'open', 'gone', or nil: it has none (bfishLids.lua knows).
local function lid() return bfishLids and bfishLids.engine and bfishLids.engine() or nil end

function M.watch(on)
  if watched ~= on then watched, tellIn = on, 0 end
end

------------------------------------------------------------------------------------------
-- the frame

local LIGHTS = { 'lowhighbeam', 'lowbeam', 'highbeam', 'fog', 'brakelights', 'reverse', 'signal_L', 'signal_R', 'hazard', 'lowhighbeam_signal_R', 'lowhighbeam_signal_L',
  'brakelight_signal_R', 'brakelight_signal_L', 'highbeam_wigwag_R', 'highbeam_wigwag_L', 'reverse_wigwag_R', 'reverse_wigwag_L', 'parkingbrakelight', 'lightbar' }

local function battery(dt, run)
  local val = electrics.values
  local on = (val.ignitionLevel or 0) > 0
  local cranking = (eng.starterEngagedCoef or 0) > 0
  local rate = M.drain({ cranking = cranking and not bump, on = on, rpm = run and rpm() or 0, lights = val.lights_state or 0,
    extra = ((val.hazard_enabled or 0) == 1 and 1 or 0) + ((val.fog or 0) > 0 and 1 or 0) })
  local charge = st.battery or 0
  if st.battery then st.battery = math.max(0, math.min(1, st.battery - ((rate > 0 and rate * trouble or rate) * dt + drawn) / st.cells)) end
  drawn = 0
  -- the starter
  local k = M.crank(charge)
  -- (rolling, the wheels turn it: as good as a new battery's starter for a second, but you feel it)
  local speed = obj:getGroundSpeed()
  bumpWait = math.max(0, bumpWait - dt)
  if not bump and k < 1 and not run and not eng.isDisabled and (val.ignitionLevel or 0) >= 2 and speed > M.BUMP_MS and bumpWait <= 0 and (fuel() or 0) > 0 then
    bump, bumpWait = M.BUMP_S, M.BUMP_S + 1.5
    eng.starterTorque, eng.starterDisabled = base.torque, false
    eng:activateStarter()
    if eng.engineMiscSounds and eng.engineMiscSounds.starterSoundEngine then obj:cutSFX(eng.engineMiscSounds.starterSoundEngine) end
    cranking = true
  end
  if bump then
    bump = bump - dt
    accelerate(obj:getVelocity():normalized(), -math.min(1.2, speed), dt)
    if run or bump <= 0 then
      bump = nil
      if not run then eng:deactivateStarter() end
    else k = 1 end
  end
  if not eng.isDisabled then
    eng.starterTorque = base.torque * k
    eng.starterDisabled = k == 0 and not run
  end
  if cranking and k == 0 then
    eng:deactivateStarter()
    electrics.setIgnitionLevel(2)
    if clickT <= 0 then clickT = 0.7 obj:playSFXOnceCT('event:>Vehicle>Interior>Ignition>Key_On', eng.engineNodeID or 0, 1, 1, 0, 0) end
  elseif cranking and k < 1 and eng.engineMiscSounds and eng.engineMiscSounds.starterSoundEngine then
    obj:setVolumePitch(eng.engineMiscSounds.starterSoundEngine, eng.engineMiscSounds.starterVolume or 1, 0.55 + 0.45 * k)
  end
  if cranking and not was.cranking and k > 0 and k < 1 then
    eng.starterThrottleKillTimer = (eng.starterThrottleKillTimer or 0) + M.SLOW_S * (1 - k) / (1 - M.CRANK_MIN)
  end
  was.cranking = cranking
  clickT = math.max(0, clickT - dt)
  -- the lights: the alternator carries them while it runs
  local b = M.bright(charge) * (cranking and 0.35 + 0.4 * k or 1)
  if run then b = math.max(b, 0.75) end
  if b < 1 then for _, name in ipairs(LIGHTS) do local x = val[name] if type(x) == 'number' and x > 0 then val[name] = x * b end end end
end

local function engine(dt, run)
  pan(run)
  local oil, r = level('oil'), rpm()
  -- a slower loss than the game's, and only while it runs
  if th.headGasketBlown then
    leaks.coolant.headGasket = run and M.GASKET_KGS or 0
    -- (the game's steams for ever, cold and dry as well: only while there's something hot to steam)
    if puffs and ((level('coolant') or 0) < 0.02 or (th.coolantTemperature or 0) < 75) then puffs.engineSteamParticleTick = 0 end
  end
  leaks.oil.pistonRingDamage = th.pistonRingsDamaged and run and 1e-5 or 0       -- (a trace: it's what makes the game's blue smoke)
  if run and not airCooled() then                      -- (no radiator at all: as with an empty one)
    th.engineBlockTemperature = th.engineBlockTemperature + M.heats(level('coolant') or 0, r, eng.engineLoad or 0) * dt
  end
  if run and not th.headGasketBlown then
    local over = (th.engineBlockTemperature or 0) - M.GASKET_C
    cooked = over > 0 and cooked + dt * over / 12 or math.max(0, cooked - dt / 4)
    if cooked > M.GASKET_S then cooked = 0 fault('gasket', true) steam(12, 3) end
  end
  if run and oil then
    local lo = consts.minimumOilMass
    res.oil.currentMass = math.max(lo, res.oil.currentMass - M.burns(st.wear, r, th.pistonRingsDamaged) * trouble * dt)
    local w = M.wears(oil, r, th.connectingRodBearingsDamaged, th.engineBlockTemperature)
    if w > 0 then wearTo(st.wear + w * trouble * dt) end
    if st.wear >= 1 and eng.lockUp and not eng.isDisabled then
      eng:lockUp()
      sounds.playSoundOnceFollowNode('event:>Vehicle>Failures>engine_explode', eng.engineNodeID or 0, 0.5)
      steam(10, 2)
    end
    if (oil < M.OIL_KNOCK or st.wear > 0.8) and not th.connectingRodBearingsDamaged then
      knockT = knockT + dt * r / 120 * 0.5
      if knockT > 1 then
        knockT = 0
        sounds.playSoundOnceFollowNode('event:>Vehicle>Failures>failure_engine_knock', eng.engineNodeID or 0, 0.35 + 0.5 * math.max(0, 1 - oil / M.OIL_KNOCK))
      end
    end
  end
  if oil and oil < M.OIL_LOW and (electrics.values.ignitionLevel or 0) > 0 then electrics.values.oil = 1 end
  -- cooling down, faster with the lid open; a hot radiator goes on steaming a while
  if not run then
    local env = obj:getEnvTemperature() - 273.15
    local k = dt / (M.OPEN_COOL_S * (lid() == 'shut' and 5 or 1))
    for _, name in ipairs({ 'engineBlockTemperature', 'cylinderWallTemperature', 'coolantTemperature', 'oilTemperature' }) do
      if th[name] then th[name] = th[name] + (env - th[name]) * k end
    end
  end
  local boiling = th.coolantTemperature ~= nil and th.coolantTemperature > consts.coolantTemperatureDamageThreshold and span('coolant') ~= nil
  -- (without coolant the game has no steam of its own, and the needle would tell nothing: hot metal smokes)
  local dry = not boiling and (th.engineBlockTemperature or 0) > 118
  if dry then
    steamT = steamT + dt * 3
    if steamT > 1 then steamT = 0 steam(1, 0.6) end
  end
  was.hot = boiling or dry
end

-- What the engine drank since the last frame, and the road's thirst on top. (A tank filled or tapped meanwhile is no thirst.)
local drank = {}
function M.thirsty(was, now, capacity, trouble)
  local gone = was - now
  if gone <= 0 or gone > 0.001 * capacity then return now end
  return math.max(0, now - gone * M.THIRST * trouble)
end
local function thirst(run)
  for name, s in pairs(energyStorage.getStorages()) do
    if s.type == 'fuelTank' and s.storedEnergy then
      if run and drank[name] then s.storedEnergy = M.thirsty(drank[name], s.storedEnergy, s.energyCapacity, trouble) end
      drank[name] = s.storedEnergy
    end
  end
end

local function num(x) return x == nil and 'nil' or string.format('%.4f', x) end
local function point(p) return p and string.format('{x=%.3f,y=%.3f,z=%.3f}', p.x, p.y, p.z) or 'nil' end

local function tell()
  local f, kind = fuel()
  local s = string.format("{fuel=%s,oil=%s,coolant=%s,water=%s,battery=%s,cells=%.2f,cap={fuel=%s,oil=%s,coolant=%s},runs=%s,electric=%s,air=%s,",
    num(f), num(level('oil')), num(level('coolant')), num(st.water), st.battery and num(st.battery) or 'false', st.cells, num(holds('fuel')), num(holds('oil')), num(holds('coolant')),
    kind and string.format('%q', kind) or 'nil', tostring(electric()), tostring(airCooled()))
    .. string.format("engine={gasket=%s,rings=%s,bearings=%s,pan=%.3f,wear=%.4f,dead=%s,running=%s,tempC=%.1f,blockC=%.1f,hot=%s,rpm=%.0f},leak=%.3f,at={engine=%s,filler=%s}}",
    tostring(th ~= nil and th.headGasketBlown == true), tostring(th ~= nil and th.pistonRingsDamaged == true), tostring(th ~= nil and th.connectingRodBearingsDamaged == true),
    st.pan, st.wear, tostring(eng ~= nil and eng.isDisabled == true), tostring(running()), th and (th.coolantTemperature or th.oilTemperature) or 0, th and th.engineBlockTemperature or 0,
    tostring(was.hot == true), rpm(), leakNow(), point(places.engine), point(places.filler))
  obj:queueGameEngineLua(string.format("if beamngFishing_core and beamngFishing_core.tripSays then beamngFishing_core.tripSays('fluids',%d,%s) end", obj:getId(), s))
end

-- How it stands, for set().
local function levels()
  return { fuel = fuel(), oil = level('oil'), coolant = level('coolant'), leak = leakNow(),
    engine = th and { gasket = th.headGasketBlown, rings = th.pistonRingsDamaged, bearings = th.connectingRodBearingsDamaged, pan = st.pan, wear = st.wear, dead = eng.isDisabled,
      tempC = th.engineBlockTemperature } or nil }
end

local again = nil              -- { s, levels }: what a reset by the game is to be given back, once the game is done with it

function M.updateGFX(dt)
  if forgiven > 0 then forgiven = forgiven - dt end
  if dt <= 0 then return end
  if again then
    again[1] = again[1] - dt
    if again[1] > 0 then return end
    local k = again[2]
    again = nil
    M.set(k)
  end
  if not eng and not told then learn() told = true end
  if shove then lean(dt) end
  local run = running()
  if eng and base and eng.starterMaxAV then battery(dt, run) end
  if eng and th and res and consts and leaks then engine(dt, run) end
  thirst(run)
  tellIn = tellIn - dt
  if tellIn <= 0 then
    tellIn = watched and M.WATCH_S or M.TELL_S
    keep = levels()
    tell()
  end
end

-- The game made the car anew (a reset): what was in it is in it again, nothing more.
function M.onReset()
  local k = again and again[2] or keep
  drank = {}
  eng, told, st.felt, tellIn = nil, nil, nil, 0
  learn()
  told = true
  -- (its tank and its engine's fluids are filled after this: put back a moment later)
  if k and k.engine then again = { 0.15, k } end
end

-- An old car's odometer and paint are put on it through the game's part conditions, and those fill it up and make its engine good again: not these.
local conditions = nil
local function guard()
  if conditions or not (partCondition and partCondition.initConditions) then return end
  conditions = partCondition.initConditions
  partCondition.initConditions = function(...)
    local was = levels()
    local a, b = conditions(...)
    st.felt = nil
    M.set(was)
    return a, b
  end
end

function M.onExtensionLoaded()
  learn()
  told = true
  guard()
end

-- The trip is over: the car is the game's again (its levels stay as they are).
function M.onExtensionUnloaded()
  if conditions then partCondition.initConditions, conditions = conditions, nil end
  if eng and base and not eng.isDisabled then eng.starterTorque, eng.starterDisabled = base.torque, false end
  if consts and base and base.boils then consts.coolantTemperatureDamageThreshold, consts.maxCoolantTemperature = base.boils, base.most end
end

M._st = st                                            -- (tests)
return M
