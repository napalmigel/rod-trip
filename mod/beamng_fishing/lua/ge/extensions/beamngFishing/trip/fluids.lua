-- What a car runs on (docs/trip/design.md §4): fuel, oil, coolant and a 12 V battery, each seen under the bonnet or at the filler, each with a can, a sign
-- and a consequence. The work inside the car is the car's (lua/vehicle/extensions/bfishFluids.lua: it tells once a second how it stands), the rules are
-- fluidrules.lua's; here: what is known of every car, the can (filled at a pond, at a pump, out of another car), pouring, the look under an open bonnet,
-- the battery out and in, an engine kit, a jar of mustard for a leak, and what's written in a car's record.
-- For the others (ctx.area('fluids')):
--   read(vid)      -> { fuel, oil, coolant, water, battery, cells, leak }: 0..1 (water: how much of the coolant is; battery false: there is none; cells: how good the
--                     battery is; leak: l a minute); nil: the car hasn't answered yet
--   engine(vid)    -> { gasket, rings, bearings, dead (true: gone), pan (l a minute its oil pan drips), km (its own odometer), harm (the game's damage numbers, nil: none), running, tempC }
--   apply(vid, { any of read's, engine = { any of engine's }, off = true (the ignition) }), snapshot(vid) -> all of it, for apply
--   draw(vid, rate, dt)   a share of a full battery a second (< 0: into it), asked for every frame -> false: it's flat, or there is none
--   can(of, l)     -> the record of a can with that in it
local items = require('beamngFishing/items')
local trunk = require('beamngFishing/trunk')
local rules = require('beamngFishing/trip/fluidrules')
local lids = require('beamngFishing/trip/lids')
local push = require('beamngFishing/trip/push')
local rope = require('beamngFishing/trip/rope')

local M = {}
M.lids, M.rope = lids, rope

M.CAN, M.BATTERY, M.KIT, M.MUSTARD = 'jerrycan', 'carbattery', 'gasket', 'mustard'
M.KIT_S = 14                -- s of work with an engine kit
M.JAR_S = 3                 -- s to empty a jar of mustard
M.PULL_S = 0.8              -- s to lift a battery out
M.CAP_S = 0.25              -- s for the cap to come off, before anything runs
-- how near, how exactly you look at a place: m
M.REACH = 2.5
M.R = { lid = 0.8, bay = 0.72, filler = 0.45 }
M.POND_M = 2.6              -- m along the eyes' ray to water a can can be dipped in
M.PUMP_M, M.PUMP_CAR_M = 2.0, 6.5    -- m from the eyes to a pump; from a pump to the car it fills
M.LOOK_S = 0.08             -- s between looks
M.TELL_S = 0.1              -- s between the words to the car while it's poured
M.SETTLE_S = 3              -- s after a car came till its leak is what its record says
M.CAR_M = 9                 -- m: cars this near tell how they stand (yours always)
M.SPOUT = { 0, 0.105, 0.195 }        -- m from the can's middle to its spout, and down to its foot (tools/assets/trip_fluids.py)
M.FOOT = 0.203
M.SOUNDS = { spit = { file = 'spit', volume = 0.9 }, glugOnce = { file = 'glug_once', volume = 0.8, takes = 3 } }      -- (sfx.lua's)
-- what runs out of a can, by eye: r, g, b, a
M.BOWL_M = 0.75             -- m from a burning bowl's middle: tipped into it
M.FLARE_S = 40              -- s a litre of fuel burns
M.BACK_L = 2.2              -- l on a fire in one go, and it's in the can
M.FLAME = { tex = 'afterfire_orange_flame.dds', add = true, size = { 0.25, 0.95, 0.8, 0.1 }, alpha = { 0.0, 0.9, 0.5, 0.0 }, colour = { 1, 0.80, 0.55 }, life = 620, vary = 240,
  gravity = -0.35, drag = 0.8, speed = 1.7, dv = 0.7, spread = 22, every = 22, spin = 60, offset = 0.10, wind = 0.12 }      -- (motes.lua's: the fire leaping up)
M.INK = { fuel = { 0.80, 0.62, 0.25, 0.75 }, oil = { 0.10, 0.06, 0.02, 1 }, coolant = { 0.25, 0.80, 0.42, 0.85 }, water = { 0.72, 0.82, 0.90, 0.6 } }

local cx = nil
local cars = {}             -- vehicle id -> what it last said (bfishFluids.lua's tell), + rec (its record, if it has one)
local on = {}               -- vehicle id -> our extension is in it
local ran = {}              -- vehicle id -> { oil, engine } as last told with an engine in it
local soaked = {}           -- vehicle id -> the hour of the road its engine swallowed water (true: longer ago than anybody knows)
local sent = {}             -- vehicle id -> what it was last told to be, until it answers
local settling = {}         -- vehicle id -> { s, leak }: its dents, put back a moment after it came, would spring its radiator a second time
local trouble = 1           -- how.trouble: all that wears, leaks and drains, times this
local aim = nil             -- what the thing in your hands is at: { spot = 'lid', 'bay', 'filler', 'pond', 'pump', car = id, p = where }
local down, work = false, nil     -- the button is held; the job at hand (rules.job's answer, or { kit, secs, text })
local t = 0                 -- s at it
local way = 'in'            -- which way it goes: 'in' to the car, 'out' of it. Yours to turn (R), and it stays as it is while the can is in your hands
local which = 'coolant'     -- what an empty can takes out from under a bonnet (the wheel): 'coolant', 'oil'
local tip = false           -- the can is being tipped out
local began = nil           -- the car's level when the button went down: what has come since is lit in the list
local fed = 0               -- l of fuel tipped on a fire in one go
local askIn = 0             -- s to the next look
local pend = { l = 0, s = 0 }     -- poured and not told yet: { car, what, of, l, s }
local owed = 0              -- $ of fuel not paid yet
local said = nil            -- the card as last sent
local flow = nil            -- drawn: { from, to, of, way }; hose: a siphon's, from the car to the can
local HOSE = { 0.05, 0.05, 0.05, 1 }
local pull = nil            -- a battery being lifted out: { id, s }
local pumping = nil         -- a car being filled at a pump: { car, p, from = its level before }
local watching = nil        -- the car looked into
local wasAt = nil           -- where you stood last, on foot

local function profile() return require('beamngFishing/profile') end
local function career() return cx.area('career') end

------------------------------------------------------------------------------------------
-- the cars

local function tell(id, s)
  local o = be:getObjectByID(id)
  if o then o:queueLuaCommand('if not bfishFluids then extensions.load("bfishFluids") end if bfishFluids then ' .. s .. ' end') end
  return o ~= nil
end

-- What a car is told of the road it's on. On BeamNG.Earth it burns what the game says and no more, however hard the road: the ways are as long as they are. A map is small, there it's thirstier.
local function roads() return string.format('bfishFluids.set({trouble=%.2f,thirst=%d})', trouble, require('beamngFishing/trip/planet').here() and 0 or 1) end

local function attach(id)
  if on[id] or trunk.friends(id) then return end         -- (a friend's car: its own game keeps its fluids)
  on[id] = 0
  tell(id, roads() .. (' if not bfishLids then extensions.load("bfishLids") end if bfishLids then bfishLids.watch(true) end'))
end

local function recOf(id) return cx.cars and cx.cars.of and cx.cars.of(id) or cars[id] and cars[id].rec or nil end

local LEVELS = { 'fuel', 'oil', 'coolant', 'water', 'battery', 'cells', 'leak' }
function M.read(id)
  local d = cars[id] and cars[id].cap and cars[id] or sent[id]
  if not d then return nil end
  local out = {}
  for _, k in ipairs(LEVELS) do out[k] = d[k] end
  return out
end

function M.engine(id)
  local e = cars[id] and cars[id].engine
  if not e then return sent[id] and sent[id].engine or nil end
  return { drowned = e.drowned and (soaked[id] or true) or nil, gasket = e.gasket, rings = e.rings, bearings = e.bearings, pan = e.pan, km = e.km, harm = e.harm, dead = e.dead, running = e.running, tempC = e.tempC }
end

function M.snapshot(id)
  local s = M.read(id)
  if s then
    s.engine = M.engine(id)
    if s.engine and cars[id].engine then s.engine.tempC = cars[id].engine.blockC end
  end
  return s
end

function M.apply(id, levels)
  if type(levels) ~= 'table' then return false end
  attach(id)
  sent[id] = levels
  local d = cars[id]
  if d and d.cap then for _, k in ipairs(LEVELS) do if levels[k] ~= nil then d[k] = levels[k] end end end
  return tell(id, roads() .. ' bfishFluids.set(' .. rules.lua(levels) .. ')')
end

function M.draw(id, rate, dt)
  attach(id)
  local d = cars[id]
  if d and d.electric then return true end
  if not (d and d.battery) or (rate > 0 and d.battery <= 0.02) then return false end
  tell(id, string.format('bfishFluids.draw(%.7f,%.4f)', rate, dt or M.dt or 0.016))
  return true
end

-- The road's hours, day by day.
local function hours()
  local log = (cx.state and cx.state('career') or {}).log
  return ((log and log.days or 1) - 1) * 24 + (cx.hour and cx.hour() or 12)
end
-- Is there water within so many m of a car?
M.SHORE_M = 25
local function byWater(id)
  local o = be:getObjectByID(id)
  if not (o and cx.water and cx.water.surfaceAt) then return false end
  local p = vec3(o:getPosition())
  for _, r in ipairs({ 0, 5, 10, 17, M.SHORE_M }) do
    for i = 1, r == 0 and 1 or 8 do
      local a = i * math.pi / 4
      local w = cx.water.surfaceAt(vec3(p.x + math.cos(a) * r, p.y + math.sin(a) * r, p.z))
      if w and w.z and math.abs(w.z - p.z) < 4 then return true end
    end
  end
  return false
end

M.can = rules.can

local function write(id)
  local rec, d = recOf(id), cars[id]
  if not (rec and d and d.cap) then return end
  rec.fluids, rec.engine = M.read(id), M.engine(id)
  rec.engine.running, rec.engine.tempC = nil, nil
  -- (one state for it, whoever asks: the unbolter, the workbench, a card)
  if rec.units and d.oil ~= nil then rec.units.engine = rec.units.engine or {} rec.units.engine.cond, rec.units.engine.km = rules.life(rec.engine), rec.engine.km end
end

function M.once(key, text)
  local c = career()
  if c and c.once then c.once('fluids_' .. key, text) return end
  local s = cx.state('fluids')
  s.said = s.said or {}
  if s.said[key] then return end
  s.said[key] = true
  if cx.message then cx.message(text, 9) end
end

-- A car's answer (mode.lua passes it on).
function M.says(id, d)
  if type(d) ~= 'table' or not on[id] then return end
  if d.lids then
    lids.says(id, d.lids)
    if d.held then lids.heldUp(id, d.held) end
    return
  end
  if d.tow then rope.says(id, d.tow) return end
  local b = cars[id]
  d.rec = b and b.rec
  cars[id], sent[id] = d, nil
  if d.engine and d.engine.drowned then soaked[id] = soaked[id] or hours() elseif d.engine then soaked[id] = nil end
  if d.oil ~= nil then ran[id] = { oil = d.oil, engine = M.engine(id) } end
  if not (b and b.cap) then return end
  local pl = cx.player()
  local mine = pl and not pl.walking and pl.veh and pl.veh:getId() == id
  for _, k in ipairs(rules.news(d, b)) do
    if k == 'boil' then cx.emit('boil', id) end
    if mine then M.once(k, rules.LINES[k]) end
  end
  for _, k in ipairs({ 'fuel', 'oil', 'coolant', 'battery' }) do
    if d[k] and b[k] and (d[k] < rules.LOW) ~= (b[k] < rules.LOW) then cx.emit('fluid', id, k, d[k]) end
  end
end

local function carName(id)
  local rec = recOf(id)
  if rec and rec.name then return rec.name end
  local o = be:getObjectByID(id)
  return o and trunk.car(o).name or 'Car'
end

------------------------------------------------------------------------------------------
-- what you look at

local function spotAt(o, p)                            -- (a point of the car's own: left +x, back +y, up +z)
  local f, u = o:getDirectionVector():normalized(), o:getDirectionVectorUp():normalized()
  return vec3(o:getPosition()) + u:cross(f) * p.x - f * p.y + u * p.z
end

-- m along the eyes' ray to a point within reach that it passes nearer than r, or nil.
local function ray(camPos, camFwd, p, r, reach)
  local d = p - camPos
  local along = d:dot(camFwd)
  if along < 0.15 or d:length() > (reach or M.REACH) then return nil end
  return (d - camFwd * along):length() < r and along or nil
end

-- The place on a car you look at: { spot, car, p }. what: { lid = true, bay = true, filler = true }: which count.
local function lookCar(camPos, camFwd, what)
  local best, bestT
  for id, d in pairs(cars) do
    local o = d.at and be:getObjectByID(id)
    if o and (vec3(o:getPosition()) - camPos):length() < 7 and not (trunk.own and not trunk.own(id)) then
      local function try(spot, p, r)
        if not (p and what[spot]) then return end
        local w = spotAt(o, p)
        local along = ray(camPos, camFwd, w, r)
        if along and (not bestT or along < bestT) then best, bestT = { spot = spot, car = id, p = w }, along end
      end
      if lids.state(id, 'engine') == 'shut' then try('lid', d.at.engine, M.R.lid) else try('bay', d.at.engine, M.R.bay) end
      local f = d.at.filler
      if f then
        try('filler', f, M.R.filler)
        try('filler', { x = -f.x, y = f.y, z = f.z }, M.R.filler)
      end
    end
  end
  return best
end

-- Water under the eyes near enough to dip a can in: where, or nil.
local function lookPond(camPos, camFwd)
  if camFwd.z > -0.1 or not (cx.water and cx.water.surfaceAt) then return nil end
  for d = 0.6, M.POND_M, 0.2 do
    local p = camPos + camFwd * d
    local w = cx.water.surfaceAt(p)
    if w and w.z >= p.z - 0.02 then
      local g = be:getSurfaceHeightBelow(vec3(p.x, p.y, camPos.z + 0.3))
      return (not g or g < w.z - 0.02) and vec3(p.x, p.y, w.z) or nil
    end
  end
end

-- The pump you look at, or nil: where your hand is on it.
local function lookPump(camPos, camFwd)
  local c = career()
  for _, q in ipairs(c and c.pumps and c.pumps() or {}) do
    local p = vec3(q.x, q.y, camPos.z - 0.35)
    if math.abs(q.z - camPos.z) < 4 and vec3(q.x - camPos.x, q.y - camPos.y, 0):length() < M.PUMP_M and ray(camPos, camFwd, p, 0.7, M.PUMP_M + 0.6) then return p end
  end
end

local function carAt(p)                                -- (the car that stands at a pump)
  local best, bestD
  for id, d in pairs(cars) do
    local o = d.cap and d.cap.fuel and be:getObjectByID(id)
    local dist = o and (vec3(o:getPosition()) - p):length()
    if dist and dist < M.PUMP_CAR_M and (not bestD or dist < bestD) then best, bestD = id, dist end
  end
  return best
end

local function watch(id)                               -- (it tells more often how it stands)
  if watching == id then return end
  if watching and on[watching] then tell(watching, 'bfishFluids.watch(false)') end
  watching = id
  if id then tell(id, 'bfishFluids.watch(true)') end
end

------------------------------------------------------------------------------------------
-- money, words to the car

local function settle()                                -- (the fuel pumped, paid in whole dollars)
  local c = career()
  if owed > 0.005 and c and c.pay then c.pay(math.ceil(owed - 0.005), 'Fuel') end
  owed = 0
end

local function price()
  local c = career()
  return c and c.price and c.price('fuel') or 0
end

local function charge(l)                               -- (l litres more on the bill; false: the purse is empty)
  local sum = owed + l * price()
  if (tonumber(cx.P().money) or 0) < sum then return false end
  owed = sum
  return true
end

local function flush()
  if pend.car and math.abs(pend.l) > 0 then tell(pend.car, string.format('bfishFluids.add(%q,%.5f,%d)', pend.what, pend.l, pend.of == 'water' and 1 or 0)) end
  pend = { l = 0, s = 0 }
end

local function pour(car, what, of, l, dt)
  pend.car, pend.what, pend.of, pend.l, pend.s = car, what, of, pend.l + l, pend.s + dt
  if pend.s >= M.TELL_S then flush() return true end
end

------------------------------------------------------------------------------------------
-- the battery, out and in

-- The car's own battery to be seen only while it's in (a thing is never there twice). Asked for again and again: whatever makes the car's picture anew (the
-- workshop, a reset, a wreck shown after it has settled) shows it again.
local meshes = {}           -- vehicle id -> { its data, the names }
local function showBattery(id)
  local d, o = cars[id], be:getObjectByID(id)
  if not (d and d.cap and o and o.setMeshAlpha) or d.electric then return end
  local v = core_vehicle_manager.getVehicleData(id)
  v = v and v.vdata
  if not v then return end
  if not meshes[id] or meshes[id][1] ~= v then meshes[id] = { v, rules.batteryMeshes(v.flexbodies) } end
  local want = d.battery == false and 0 or 1
  for _, name in ipairs(meshes[id][2]) do
    local now = o.getMeshAlpha and o:getMeshAlpha(name)
    if want == 0 and now ~= 0 then o:setMeshAlpha(0, name, false) meshes[id].hidden = true
    elseif want == 1 and meshes[id].hidden then o:setMeshAlpha(1, name, false) end
  end
  if want == 1 then meshes[id].hidden = nil end
end

local function intoHands(id, fields)
  local rec = profile().record(cx.P(), 'camp', id)
  for k, x in pairs(fields or {}) do rec[k] = x end
  if require('beamngFishing/outing').intoHands({ kind = 'gear', rec = rec }) then return rec end
  profile().forget(cx.P(), rec.key)
end

local function takeBattery(id)
  local d = cars[id]
  if not (d and d.battery) or not intoHands(M.BATTERY, { charge = math.floor(d.battery * 1000 + 0.5) / 1000, cond = d.cells or 1 }) then return end
  M.apply(id, { battery = false })
  showBattery(id)
  cx.saveProfile()
  cx.sfx.play('thud', 0.8)
  cx.banner("Battery out · the car won't start without one")
  cx.emit('fluid', id, 'battery', 0)
end

local function putBattery(id)
  local bid = items.carried()
  local it, d = bid and items.get(bid), cars[id]
  if not (it and it.kind == M.BATTERY and d) then return end
  if d.battery then cx.banner('Take out the old battery first', 'fail') return end
  M.apply(id, { battery = tonumber(it.data.charge) or 0.9, cells = tonumber(it.data.cond) or 1 })
  showBattery(id)
  profile().forget(cx.P(), it.data.key)
  items.remove(bid)
  cx.saveProfile()
  cx.sfx.play('thud', 0.9)
  cx.banner('Battery in')
  cx.emit('fluid', id, 'battery', d.battery or 0)
end

------------------------------------------------------------------------------------------
-- looked at without a tool: the bonnet, what's under it, a pump with your car at it

local looker = { order = 30 }
-- (nothing comes out of one that's for sale, and nothing goes in: carshop.lua)
local function forSale(id) return id ~= nil and require('beamngFishing/outing').shutTo(id) end

local function pumpCard(at)
  local id = carAt(at)
  local d = id and cars[id]
  watch(id)
  local full = d and (d.fuel or 0) > 0.995
  local keys = id and not full and { { key = 'LMB', text = string.format('Hold: refuel · $%.2f/l', price()) } } or {}
  local r = cx.area('robot')
  keys[#keys + 1] = r and r.postKey and r.postKey() or nil      -- (its post charges you)
  return { name = 'Gas pump', panel = id, keys = keys, now = id and { what = 'fuel', way = 'in', idle = full or nil } or nil,
    detail = not id and 'Park a car here or bring a can' or full and carName(id) .. ' · tank full' or string.format('%s · %.0f of %.0f l', carName(id), d.fuel * d.cap.fuel, d.cap.fuel),
    grab = id and not full and function(is)
      pumping = is and { car = id, p = at, from = d.fuel } or nil
      if not is then flush() settle() end
    end or nil }
end

function looker.look(camPos, camFwd, carrying)
  if not (cx and cx.active()) then return nil end
  if not carrying and lids.handle() then return nil end      -- (one of the game's own handles: its turn)
  local it = carrying and items.get(carrying)
  local battery = it and it.kind == M.BATTERY
  if it and not battery and not M.tool.kinds[it.kind] then watch(nil) return nil end
  if not carrying then
    local at = lookPump(camPos, camFwd)
    if at then return pumpCard(at) end
  end
  local a = lookCar(camPos, camFwd, { bay = true })     -- (a shut bonnet: lids.lua's)
  if not a then
    if not (it and aim and aim.car) then watch(nil) end
    return nil
  end
  watch(a.car)
  local d = cars[a.car]
  if forSale(a.car) then                               -- (looked at, that's all)
    local open = lids.state(a.car, 'engine') == 'open'
    return { name = not carrying and 'Under the hood' or nil, detail = carName(a.car) .. ' · for sale', keys = open and { { key = 'E', text = 'Close hood', extra = true } } or {}, panel = a.car,
      use = open and function() lids.use(a.car, 'engine', false) end or nil }
  end
  local bare = not carrying                            -- (with a tool in hand its own card stays, only E is ours)
  local s = { name = bare and 'Under the hood' or nil, detail = carName(a.car), keys = {}, panel = a.car }
  if battery then
    -- (the click that lets go of it does it, and E)
    if d.battery then s.keys[1] = { key = '', text = 'Already has a battery' } return s end
    s.keys[1], s.place = { key = 'LMB', text = 'Put in battery' }, true
    s.use = function() putBattery(a.car) end
    return s
  end
  if bare and d.battery and not d.electric then
    s.keys[1] = { key = 'LMB', text = pull and 'Keep holding' or 'Hold: take out battery' }
    s.grab = function(is) pull = is and { id = a.car, s = 0 } or nil end
  end
  local r = bare and cx.area('robot')
  s.keys[#s.keys + 1] = r and r.bonnetKey and r.bonnetKey(a.car) or nil       -- (your own charge into it, or its last into you)
  if lids.state(a.car, 'engine') == 'open' then
    s.keys[#s.keys + 1] = { key = 'E', text = 'Close hood', extra = true }
    s.use = function() lids.use(a.car, 'engine', false) end
  end
  return s
end

------------------------------------------------------------------------------------------
-- the tools: a can, an engine kit, a jar of mustard

local tool = { kinds = { [M.CAN] = true, [M.KIT] = true, [M.MUSTARD] = true } }
M.tool = tool

local function held()
  local id = items.carried()
  local it = id and items.get(id)
  if it and tool.kinds[it.kind] then return id, it end
end

local function jobNow(it)                              -- (what a press would do now; or nil and why not)
  if not aim then return nil end
  if aim.spot == 'lid' then return nil, 'Open the hood first' end
  local d = aim.car and cars[aim.car]
  if forSale(aim.car) then return nil, 'For sale: buy first' end
  if it.kind == M.CAN then
    return rules.job(it.data, aim.spot, d, way, which, aim.spot == 'pump' and price() or 0)
  end
  if not d or aim.spot ~= 'bay' then return nil end
  if it.kind == M.KIT then
    local f, why = rules.fixes(d.oil and d.engine or nil)
    return f and { kit = f, secs = M.KIT_S, text = f == 'water' and 'Hold: remove water' or 'Hold: repair ' .. rules.FAULTS[f] } or nil, why
  end
  local ok, why = rules.stops(d)
  return ok and { kit = 'leak', secs = M.JAR_S, text = 'Hold: seal radiator' } or nil, why
end

local function stop(why, sound)
  flush()
  settle()
  down, work, t, flow = false, nil, 0, nil
  if why then cx.banner(why, sound) end
end

function tool.press()
  local _, it = held()
  if not it then return false end
  tip = false
  local j, why = jobNow(it)
  if j then
    down, work, t = true, j, 0
    began = aim.car and cars[aim.car] and cars[aim.car][j.what] or nil
    return true
  end
  if why and why:find('spits') then                    -- (you had to try)
    tell(aim.car, 'bfishFluids.spit()')
    cx.sfx.play('spit')
    if it.kind == M.CAN then rules.change(it.data, it.data.of, -0.2) end
  end
  if why then cx.banner(why, 'fail') end
  return true
end

function tool.release()
  if down then stop() cx.saveProfile() end
  return held() ~= nil
end

-- At a car, a can: which of the two ways.
local function atCar(it) return it.kind == M.CAN and aim ~= nil and aim.car ~= nil and (aim.spot == 'bay' or aim.spot == 'filler') end

-- R: at a car it turns the way round, into the car or out of it. Else the can is tipped out (again: stopped), or its oil goes on your own joints.
function tool.reload()
  local _, it = held()
  if not it or it.kind ~= M.CAN then return end
  if atCar(it) then
    if down then stop() cx.saveProfile() end
    way = way == 'in' and 'out' or 'in'
    cx.sfx.play('tick', 0.6)
    cx.send()
    return
  end
  local of, l = rules.inside(it.data)
  if not of then cx.banner('Can empty', 'fail') return end
  local robot = cx.area('robot')
  if of == 'oil' and robot and robot.oilMe then
    local took = tonumber(robot.oilMe(math.min(l, 0.3))) or 0
    if took > 0 then
      rules.change(it.data, of, -took)
      cx.sfx.play('glugOnce')
      cx.saveProfile()
    end
    return
  end
  tip = not tip
  cx.send()
end

function tool.resize(dir)
  local _, it = held()
  if not it or down or not atCar(it) or not rules.either(it.data, aim.spot, cars[aim.car], way) then return end
  which = which == 'oil' and 'coolant' or 'oil'
  cx.sfx.play('tick', 0.5)
  cx.send()
end

local function finishKit(id, it)
  local car, f = aim.car, work.kit
  if f == 'water' then
    local at = soaked[car]
    tell(car, string.format('bfishFluids.dry(%s,%.3f)', rules.lua(rules.soaked(type(at) == 'number' and hours() - at or nil)), rules.DRAINED))
    cx.banner('Water removed · add fresh oil before you start the engine')
  elseif f == 'leak' then
    tell(car, "bfishFluids.mend('leak')")
    cx.banner('Radiator sealed')
  else
    if f ~= 'wear' then tell(car, string.format('bfishFluids.mend(%q)', f)) end
    tell(car, "bfishFluids.mend('wear')")                -- (what it has suffered, and some of its km)
    cx.banner('Repaired: ' .. rules.FAULTS[f])
  end
  cx.sfx.play('thud', 0.6)
  stop()
  items.setWork(nil)
  profile().forget(cx.P(), it.data.key)
  items.remove(id)
  cx.saveProfile()
end

-- A frame of work, the button held.
local function labour(dt, id, it, camPos)
  if not aim or (aim.p - camPos):length() > M.REACH + 0.7 then stop('Too far', 'fail') return end
  t = t + dt
  if work.kit then
    cx.sfx.loop('fluidsKit', work.kit == 'leak' and 'glug' or 'spanner', { near = true, volume = 0.6, pitch = work.kit == 'leak' and 0.7 or 1 })
    if t >= work.secs then finishKit(id, it) end
    return
  end
  if t < M.CAP_S then return end
  -- (what can go now: the can and the car change as it runs)
  local j, why = jobNow(it)
  if not j or j.way ~= work.way or j.what ~= work.what then
    stop(work.way == 'in' and not rules.inside(it.data) and 'Can empty' or why, 'tick')
    cx.saveProfile()
    return
  end
  if aim.spot == 'pump' and not charge(math.min(j.rate * dt, j.most)) then stop('Out of money', 'fail') cx.saveProfile() return end
  local l = rules.go(it.data, j, aim.car and cars[aim.car], dt)
  if aim.car then pour(aim.car, j.what, j.of, j.way == 'in' and l or -l, dt) end
  local _, have = rules.inside(it.data)
  local fill = have / rules.CAN_L
  cx.sfx.loop('fluidsGlug', 'glug', { near = true, volume = 0.75, pitch = (work.way == 'in' and 1.12 - 0.3 * fill or 0.82 + 0.5 * fill) * (j.of == 'oil' and 0.8 or 1) })
end

-- The button held at a pump, no can: into the tank of the car that stands there.
local function pumpCar(dt, camPos)
  local d = cars[pumping.car]
  local cap = d and d.cap and d.cap.fuel
  local l = cap and math.min(rules.PUMP * dt, cap * (0.999 - d.fuel)) or 0
  local why = (not cap or (camPos - pumping.p):length() > M.PUMP_M + 1.5) and '' or l <= 1e-4 and 'Tank full' or not charge(l) and 'Out of money'
  if why then
    pumping = nil
    flush()
    settle()
    if why ~= '' then cx.banner(why, 'tick') end
    return
  end
  d.fuel = d.fuel + l / cap
  if pour(pumping.car, 'fuel', 'fuel', l, dt) then cx.send() end
  cx.sfx.loop('fluidsGlug', 'glug', { near = true, volume = 0.5, pitch = 1.25 })
end

-- The game's own card at a gas station, sat in the car: it fills the tank at once, for nothing. On the road that's paid like the hand pump's (doors.lua). True: ours, done or refused.
function M.refuel(id)
  local d = cars[id]
  if not (d and d.cap and d.cap.fuel) then watch(id) return true end
  if pumping or forSale(id) then return true end
  local l, p, money = d.cap.fuel * (0.999 - d.fuel), price(), tonumber(cx.P().money) or 0
  if l < 0.05 then cx.banner('Tank full', 'tick') return true end
  if p > 0 then l = math.min(l, money / p) end
  if l < 0.05 or not charge(l * 0.9999) then cx.banner('Out of money', 'fail') return true end
  local cost = math.ceil(owed - 0.005)
  d.fuel = d.fuel + l / d.cap.fuel
  pour(id, 'fuel', 'fuel', l, 0)
  flush()
  settle()
  cx.saveProfile()
  cx.banner(string.format('Refueled · %.0f l · $%d', l, cost), 'sell')
  cx.send()
  return true
end

local function lookAgain(it, camPos, camFwd)
  local before = aim and aim.spot .. tostring(aim.car)
  aim = nil
  if not cx.menuOpen() then
    if it.kind == M.CAN then
      local p = lookPump(camPos, camFwd)
      aim = p and { spot = 'pump', p = p } or lookCar(camPos, camFwd, { lid = true, bay = true, filler = true })
      p = not aim and lookPond(camPos, camFwd)
      if p then aim = { spot = 'pond', p = p } end
    else aim = lookCar(camPos, camFwd, { lid = true, bay = true }) end
  end
  if aim and aim.car then watch(aim.car) end
  if before ~= (aim and aim.spot .. tostring(aim.car)) then cx.send() end
end

-- How the thing is held: at your right side, a can with its broad side to you (what's in it is written there); at work its spout comes from the right to
-- where it's poured, or it goes into the water.
local function pose(it, camPos, camFwd)
  local right = camFwd:cross(vec3(0, 0, 1))
  right = right:length() > 1e-3 and right:normalized() or vec3(1, 0, 0)
  local level = vec3(0, 0, 1):cross(right)
  local up = vec3(0, 0, 1)
  local pos, dir = camPos + right * 0.34 + camFwd * 0.78 - up * 0.36, level
  if it.kind == M.CAN then dir = (level * 0.35 - right):normalized() end
  flow = nil
  if it.kind == M.CAN and (tip or (down and work and aim)) then
    local out = tip or work.way == 'in'
    local to = tip and camPos + level * 0.95 + right * 0.2 - up * 1.4 or aim.p
    if out then
      dir = (level * 0.15 - right * 0.62 - up * 0.78):normalized()
      local z = dir:cross(up):normalized():cross(dir)
      local mouth = to + up * (tip and 0.75 or 0.20) + right * 0.05
      pos = mouth - dir * M.SPOUT[2] - z * M.SPOUT[3]
      flow = { from = mouth, to = to, of = rules.inside(it.data), way = right * -1 }
    elseif aim.spot == 'pond' then pos = to + up * 0.04
    else
      pos = to + up * 0.02 - level * 0.38 + right * 0.20
      flow = { from = to, to = pos + dir * M.SPOUT[2] + up * M.SPOUT[3], of = 'hose', way = vec3(0, 0, -3) }
    end
    pos = pos + up * (0.006 * math.sin(t * 9))
  elseif down and work and aim then pos = aim.p + up * (0.12 + 0.012 * math.sin(t * 14)) - level * 0.12 end
  return pos, dir
end

-- A can tipped out over a burning bowl: water puts it out; fuel makes it leap up, and a little later it climbs into the can. True: that was the can.
local function onFire(id, of, l, camPos, camFwd)
  if of ~= 'fuel' and of ~= 'water' then return false end
  local to = camPos + vec3(camFwd.x, camFwd.y, 0):normalized() * 0.95 - vec3(0, 0, 1.2)
  for fid, it in pairs(items.all()) do
    local f = it.kind == 'fire' and it.data.lit and items.frame(fid)
    if f and vec3(f.centre.x - to.x, f.centre.y - to.y, 0):length() < M.BOWL_M then
      local top = f.centre + vec3(0, 0, 0.15)
      if of == 'water' then
        require('beamngFishing/hearth').putOut(it.data)
        cx.motes.burst('steam', top, 0.9)
        cx.sfx.play('spit', 0.7, 0.8)
        cx.banner('Fire put out')
        return false
      end
      fed = fed + l
      it.data.fuel = (tonumber(it.data.fuel) or 0) + l * M.FLARE_S
      cx.motes.steady('flare', 'flare', top)
      if fed - l <= 0 then cx.sfx.play('match', 1.0, 0.6) end
      if fed < M.BACK_L then return false end
      cx.motes.burst('blast', top + vec3(0, 0, 0.4), 0.15)
      cx.motes.burst('flare', top + vec3(0, 0, 0.4), 0.35)
      cx.sfx.play('bang')
      tip, fed, flow = false, 0, nil
      items.setWork(nil)
      profile().forget(cx.P(), items.get(id).data.key)
      items.remove(id)
      cx.saveProfile()
      cx.banner('Fuel caught fire · can lost')
      cx.emit('flash', top)
      return true
    end
  end
  return false
end

-- Every frame of play on foot, before the items' own.
function tool.update(dt, camPos, camFwd)
  if not (cx and cx.active()) then return end
  M.dt = dt
  if pull then
    pull.s = pull.s + dt
    local at = cx.hands.looking()
    if items.carried() or not cars[pull.id] or not at or at.panel ~= pull.id then pull = nil      -- (looked away: left where it is)
    elseif pull.s >= M.PULL_S then
      local id = pull.id
      pull = nil
      takeBattery(id)
    end
  end
  if pumping then pumpCar(dt, camPos) end
  push.update(dt, camPos)
  lids.update(dt)
  local id, it = held()
  if not id then
    if down then stop() end
    if said then aim, said, way, which, tip, flow = nil, nil, 'in', 'coolant', false, nil items.setWork(nil) end
    return
  end
  askIn = askIn - dt
  if askIn <= 0 and not (down and work) then askIn = M.LOOK_S lookAgain(it, camPos, camFwd) end
  if down and work then labour(dt, id, it, camPos) end
  if not items.get(id) then return end                 -- (used up)
  if tip then
    local of, l = rules.inside(it.data)
    if not of then tip = false cx.saveProfile() cx.send()
    else
      t = t + dt
      rules.change(it.data, of, -rules.TIP * dt)
      cx.sfx.loop('fluidsGlug', 'glug', { near = true, volume = 0.6, pitch = 1.15 })
      if onFire(id, of, math.min(l, rules.TIP * dt), camPos, camFwd) then return end
    end
  else fed = 0 end
  if it.kind == M.CAN then items.setMass(id, it.data.kg or rules.CAN_KG) end
  items.setWork(pose(it, camPos, camFwd))
  local card = tool.info()
  local now = card.name .. tostring(card.detail) .. tostring(down) .. tostring(tip) .. (down and math.floor(t * 8) or '') .. (aim and aim.spot or '')
  if now ~= said then said = now cx.send() end
end

-- Every drawn frame: the band round each can that says what's in it, and what runs out of the one in your hands.
function tool.draw(keep, all)
  for id, it in pairs(all) do
    local of = it.kind == M.CAN and rules.inside(it.data)
    local f = of and items.frame(id)
    if f and f.z then
      local z = f.z:normalized()
      keep['canBand' .. id] = true
      cx.visuals.place('canBand' .. id, 'can_band_' .. of, { pos = f.centre - z * M.FOOT, fwd = f.y:normalized(), up = z }, 1)
    end
  end
  if not (flow and flow.of and debugDrawer and (tip or t > M.CAP_S)) then return end
  local c = flow.of == 'hose' and HOSE or M.INK[flow.of]
  local ink, prev = ColorF(c[1], c[2], c[3], c[4]), flow.from
  for i = 1, 7 do
    local k = i / 7
    local q = flow.from + (flow.to - flow.from) * k + flow.way * (0.07 * math.sin(k * math.pi)) + vec3(0, 0, 0.05 * k * (1 - k))
    debugDrawer:drawCylinder(prev, q, flow.of == 'hose' and 0.0085 or (flow.of == 'oil' and 0.005 or 0.008) * (1 - 0.35 * k) * (1 + 0.12 * math.sin(t * 40 + i * 2.1)), ink, false)
    prev = q
  end
end

------------------------------------------------------------------------------------------
-- cards, keys, the HUD

function tool.info()
  local id, it = held()
  if not id then return nil end
  local j, why = work, nil
  if not (down and work) then j, why = jobNow(it) end
  if it.kind == M.CAN then
    return { name = 'Jerry can', detail = rules.canWords(it.data) .. (tip and ' · pouring out' or not j and why and (' · ' .. why) or '') }
  end
  return { name = require('beamngFishing/tripgear').byId[it.kind].name, detail = why or (not j and (it.kind == M.KIT and 'For an engine: open a hood' or 'For a leaking radiator')) or nil }
end

-- (what's said of one that lies there, or of a battery)
function tool.card(id)
  local it = items.get(id)
  if it and it.kind == M.CAN and items.carried() ~= id then return { name = 'Jerry can', detail = rules.canWords(it.data) } end
  if it and it.kind == M.BATTERY then
    local c = tonumber(it.data.charge) or 0.9
    return { name = 'Car battery', detail = (c < rules.FLAT and 'Flat' or string.format('%d %%', math.floor(c * 100 + 0.5))) .. ((tonumber(it.data.cond) or 1) < 0.5 and ' · old' or '') }
  end
end

function tool.keys(id, carrying)
  local it = items.get(id)
  if not (it and tool.kinds[it.kind]) then return nil end
  if not carrying then return require('beamngFishing/grip').lying() end
  local keys = {}
  local busy = down and work
  local j = busy or jobNow(it)
  if j then keys[1] = { key = 'LMB', text = busy and 'Keep holding' or j.text } end
  -- (E is the car's boot when a car is under your eyes, or what a looker says)
  if it.kind == M.CAN and not busy then
    local of = rules.inside(it.data)
    local robot = cx.area('robot')
    if atCar(it) then
      keys[#keys + 1] = { key = 'R', text = way == 'in' and 'Drain instead' or 'Pour in instead' }
      if rules.either(it.data, aim.spot, cars[aim.car], way) then keys[#keys + 1] = { key = 'MW', text = which == 'oil' and 'Switch to coolant' or 'Switch to oil' } end
    elseif of then keys[#keys + 1] = { key = 'R', text = tip and 'Stop' or of == 'oil' and robot and robot.oilMe and 'Oil joints' or 'Pour out', extra = true } end
  end
  keys[#keys + 1] = { key = 'RMB', text = 'Put down', extra = j ~= nil }
  keys[#keys + 1] = { key = 'Z', text = 'Put away', extra = j ~= nil }
  return keys
end

-- (car: the HUD draws it as a car's list, not as any list of words)
local function panel(s, id, now)
  local d = cars[id]
  if d and d.cap then s.panel = { title = carName(id), car = true, rows = rules.rows(d, now) } end
end

local FROM = { pond = 'Water', pump = 'Pump' }
function tool.hud(s)
  if not (cx and cx.active()) then return end
  local id, it = held()
  if not id then return end
  s.tool = s.tool or {}
  local busy = down and work
  if busy and busy.kit then s.tool.out = math.min(1, t / busy.secs) end
  local now
  if it.kind == M.CAN then
    -- its card: what's in it, and, at a car, a pond, a pump, which way it goes: between the can and that
    local of, l = rules.inside(it.data)
    s.tool.can = { liquid = of, name = of and rules.WORDS[of] or 'Empty', l = l, level = l / rules.CAN_L, words = string.format('%.1f of %d l', l, rules.CAN_L), tips = tip or nil }
    if aim and aim.spot ~= 'lid' then
      local d = aim.car and cars[aim.car]
      local j, why = jobNow(it)
      local flows = { ok = j ~= nil or busy ~= false and busy ~= nil, busy = busy and true or nil, why = not busy and not j and why or nil }
      if d then
        local what, liquid = rules.about(it.data, aim.spot, d, way, which)
        flows.way, flows.liquid, flows.name, flows.of = way, liquid, rules.WORDS[liquid], carName(aim.car)
        flows.level = d[what]
        now = { what = what, way = way, from = busy and began or nil, idle = not flows.ok or nil }
      else flows.way, flows.liquid, flows.name, flows.of = 'out', aim.spot == 'pump' and 'fuel' or 'water', FROM[aim.spot], aim.spot == 'pump' and string.format('$%.2f/l', price()) or nil end
      s.tool.flow = flows
      -- (at a filler you pour, you don't pack: that the car is shut is no matter, and made the row of keys too long)
      for k = #(s.itemKeys or {}), 1, -1 do if s.itemKeys[k].key == '' then table.remove(s.itemKeys, k) end end
    end
  elseif busy then now = { what = busy.kit == 'leak' and 'leak' or 'engine' } end
  if aim and aim.car and aim.spot ~= 'lid' then panel(s, aim.car, now) end
end

function tool.forget()
  aim, down, work, tip, flow, said, pull, pumping = nil, false, nil, false, nil, nil, nil, nil
  way, which, began = 'in', 'coolant', nil
  push.forget()
  t, owed, pend = 0, 0, { l = 0, s = 0 }
end

-- (mode.lua's: the bars while something is wrong with the car you're in, the list of the one you look into)
function M.hud(s)
  local seen = cx.hands.looking()
  if seen and seen.panel and not held() then panel(s, seen.panel, pumping and { what = 'fuel', way = 'in', from = pumping.from } or pull and { what = 'battery' } or seen.now) end
  local pl = cx.player()
  local d = pl and not pl.walking and pl.veh and cars[pl.veh:getId()]
  for _, g in ipairs(d and rules.signs(d) or {}) do s.gauges[#s.gauges + 1] = g end
end

------------------------------------------------------------------------------------------
-- the area (mode.lua)

function M.setup(c)
  cx = c
  if c.motes and c.motes.KINDS then c.motes.KINDS.flare = M.FLAME end
  if c.sfx then for k, e in pairs(M.SOUNDS) do c.sfx.SOUNDS[k] = e end end
  c.hands.register(tool)
  c.hands.looker(looker)
  lids.setup(c, function(id, s)                         -- (a car made anew has none of ours in it: loaded again)
    local o = be:getObjectByID(id)
    if o then o:queueLuaCommand('if not bfishLids then extensions.load("bfishLids") if bfishLids then bfishLids.watch(true) end end if bfishLids then ' .. s .. ' end') end
  end, carName)
  c.hands.looker(lids.looker)
  lids.push, lids.blocked = push, require('beamngFishing/sight').blocked
  push.setup(c, tell, carName, M)
  c.hands.looker(push.looker)
  rope.setup(c, tell, carName, M)
  c.hands.register(rope.tool)
  c.hands.looker(rope.looker)
  c.on('how', function(how)                            -- (harder or easier from now on)
    trouble = tonumber(how and how.trouble) or 1
    for id in pairs(on) do tell(id, roads()) end
  end)
  c.on('rest', function(is) for id in pairs(on) do tell(id, string.format('bfishFluids.rest(%s)', tostring(is == true))) end end)      -- (nobody at the keys: rest.lua)
  c.on('carOn', function(id, rec)
    cars[id], soaked[id] = { rec = rec }, rec.engine and rec.engine.drowned or nil
    M.apply(id, rules.fromRec(rec))
    if rec.fluids and rec.fluids.leak then settling[id] = { M.SETTLE_S, rec.fluids.leak } end
  end)
  c.on('carOff', function(id, rec)
    if cars[id] then
      cars[id].rec = rec or cars[id].rec
      write(id)
    end
    cars[id], on[id], sent[id], ran[id], soaked[id] = nil, nil, nil, nil, nil
    lids.drop(id)
    rope.drop(id)
    if watching == id then watching = nil end
  end)
  -- (made anew, the car was told its fluids by the workshop: snapshot, apply. A radiator that comes off takes the coolant with it, an engine its oil and
  -- its health, a tank its fuel)
  c.on('carRebuilt', function(id)
    lids.drop(id)
    rope.drop(id)
    if on[id] then on[id] = nil attach(id) end
  end)
  c.on('unitOff', function(id, unit, part)
    if not (cars[id] and part) then return end
    if unit == 'radiator' then
      part.leak = cars[id].leak
      M.apply(id, { coolant = 0 })
    elseif unit == 'engine' then
      -- (the car has told since that there's none in it: as it was, and what the game wrote down of it)
      local was = ran[id] or {}
      part.oil, part.engine = was.oil, rules.engineIn(part.own and part.own.cond) or was.engine
      if part.engine and was.engine and was.engine.drowned then part.engine.drowned, part.engine.dead = was.engine.drowned, false end
      if part.engine then
        part.engine.running, part.engine.tempC, part.engine.pan = nil, nil, was.engine and was.engine.pan
        part.cond, part.km = rules.life(part.engine), part.engine.km or part.km
      end
    elseif unit == 'fueltank' then part.fuel = cars[id].fuel end
  end)
  c.on('unitOn', function(id, unit, part)
    if not part then return end
    if unit == 'radiator' then M.apply(id, { coolant = 0, water = 0, leak = part.leak or rules.leakOf(part.cond) })
    elseif unit == 'engine' then
      soaked[id] = part.engine and part.engine.drowned or nil
      M.apply(id, { oil = part.oil or 0.3, coolant = 0, engine = part.engine and rules.engineOf(part.engine, part.km) or { gasket = false, rings = false, bearings = false, km = rules.kmFor(part.cond or 0.6) } })
    elseif unit == 'fueltank' then M.apply(id, { fuel = part.fuel or 0 }) end
  end)
end

function M.start(_, how)
  trouble = tonumber(how and how.trouble) or 1
  rope.start()
end

function M.update(dt, pl) rope.update(dt, pl) end

function M.stop()
  stop()
  rope.stop()
  if held() then items.setWork(nil) end
  tool.forget()
  for id in pairs(on) do
    local o = be:getObjectByID(id)
    if o then o:queueLuaCommand("if bfishFluids then extensions.unload('bfishFluids') end if bfishLids then extensions.unload('bfishLids') end") end
  end
  for id, e in pairs(meshes) do                        -- (a car that stays is whole to look at again)
    local o = e.hidden and be:getObjectByID(id)
    if o then for _, name in ipairs(e[2]) do pcall(o.setMeshAlpha, o, 1, name, false) end end
  end
  meshes = {}
  lids.clear()
  cars, on, sent, ran, soaked, settling, watching = {}, {}, {}, {}, {}, {}, nil
end

function M.save() for id in pairs(cars) do write(id) end end

-- (the car you're in, and those round you on foot, tell how they stand)
function M.slow(dt, pl)
  if pl and not pl.walking and pl.veh then
    if trunk.usable(pl.veh) then attach(pl.veh:getId()) end
  else
    for _, c in ipairs(trunk.near(vec3(core_camera.getPosition()), M.CAR_M)) do attach(c.id) end
  end
  for id in pairs(cars) do showBattery(id) end
  -- (an old road's car by the water, its engine 'dead' and nothing else wrong with it: it drowned)
  for id, d in pairs(cars) do
    if d.cap and d.engine and rules.maybeDrowned(d.engine) and byWater(id) then
      soaked[id] = hours()
      tell(id, 'bfishFluids.set({engine={drowned=true}})')
      d.engine.dead, d.engine.drowned = false, true
    end
  end
  for id in pairs(meshes) do if not cars[id] then meshes[id] = nil end end
  for id, e in pairs(settling) do
    e[1] = e[1] - dt
    if e[1] <= 0 then settling[id] = nil M.apply(id, { leak = e[2] }) end
  end
  -- (a car with nothing known of its lids a while after it was told to say so: made anew behind our back)
  for id, s in pairs(on) do
    if be:getObjectByID(id) and not lids.known(id) and type(s) == 'number' then
      on[id] = s + dt
      if on[id] > 3 then on[id] = nil attach(id) end
    end
  end
  for id in pairs(on) do if not be:getObjectByID(id) then cars[id], on[id], sent[id], ran[id], soaked[id] = nil, nil, nil, nil, nil lids.drop(id) end end
  wasAt = pl and pl.walking and vec3(pl.pos) or wasAt
end

-- (you got in: the door shuts behind you. A car made anew by the workshop: its lids are learned again)
function M.onVehicleSwitched(_, id) if on[id] and wasAt then lids.entered(id, wasAt) end end
function M.onVehicleTriggersExecuteLink(lnk, value, id) lids.handled(lnk, value, id) end

-- Y in a seat: the door beside you (from in there the game's own handle is a fiddle).
function M.key(what)
  local pl = cx.player()
  if what ~= 'door' or not pl or pl.walking or not pl.veh then return end
  local id = pl.veh:getId()
  -- (the seat you're in, or the driver's, is named as its door is; a car without such names: the door nearest to its driver's place, a guess)
  local so, seat = rawget(_G, 'gameplay_seatOccupants'), nil
  local ok, there = pcall(function() return so.getPlayerPresence(0) end)
  if ok and type(there) == 'table' then seat = there.seatId or there.slotId or there.seat or there.id end
  local d = core_vehicle_manager.getVehicleData(id)
  for _, o in pairs(d and d.vdata and d.vdata.occupantSlots or {}) do
    if type(o) == 'table' and not seat and o.defaultPermissionMode == 'driver' then seat = o.id end
  end
  local l = lids.get(id, 'door_' .. tostring(seat)) or lids.door(id, vec3(pl.veh:getSpawnWorldOOBB():getCenter()), 4)
  if l then lids.use(id, l.id) else cx.banner('No door here', 'fail') end
end

M.dev = {
  cars = function() return cars end,
  apply = function(id, levels) return M.apply(id, levels) end,
  aim = function() return aim, work, down end,
  can = function(of, l) local r = rules.can(of, l) return intoHands(M.CAN, { of = r.of, l = r.l, kg = r.kg }) end,      -- (a can into your hands)
  give = function(id, fields) return intoHands(id, fields) end,
}

return M
