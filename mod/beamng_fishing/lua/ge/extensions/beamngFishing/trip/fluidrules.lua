-- The rules of a car's fluids, without the game (tests/test_trip_fluids.lua): what a can holds and may be poured into, how fast, what is seen under a
-- bonnet, the signs of trouble and the words for them, what an engine kit mends. trip/fluids.lua does the rest; the car's own side is
-- lua/vehicle/extensions/bfishFluids.lua. d: a car as it last told how it stands: { fuel, oil, coolant, water, battery (0..1; false: none; nil: it has no such
-- thing), cells, leak (l a minute), cap = { fuel, oil, coolant } (l), electric, air (cooled by it), engine = { gasket, rings, bearings, km, harm, dead, drowned, wet, running,
-- tempC, blockC, hot, rpm }, lid ('shut', 'open', nil: none) }.
local M = {}

-- the can
M.CAN_L = 10                -- l it holds
M.CAN_KG = 1.6              -- kg, empty
M.KGL = { fuel = 0.75, oil = 0.87, coolant = 1.07, water = 1.0 }      -- kg a litre
M.WORDS = { fuel = 'Fuel', oil = 'Engine oil', coolant = 'Coolant', water = 'Water' }
M.DREGS = 0.02              -- l: less than this is nothing
-- l a second ...
M.POUR, M.OILY = 0.9, 0.45  -- ... poured in; oil (it's thick)
M.SUCK = 0.6                -- ... out of a car, into the can
M.DIP = 1.7                 -- ... at a pond
M.PUMP = 1.6                -- ... out of a pump
M.TIP = 2.5                 -- ... tipped out on the ground
-- under the bonnet
M.SPITS_C = 103             -- deg C: hotter, the radiator spits it back
M.COLD_C = 60               -- deg C: colder than this an engine can be taken apart
M.LOW, M.BAD = 0.30, 0.15   -- levels: amber, red
M.FLAT = 0.06               -- a battery's charge: the starter only clicks (bfishFluids.lua's)

------------------------------------------------------------------------------------------
-- the can

-- A can's content put right: what (nil: empty), litres.
function M.inside(can)
  local l = math.max(0, math.min(M.CAN_L, tonumber(can.l) or 0))
  local of = M.WORDS[can.of] and can.of or nil
  if l < M.DREGS or not of then return nil, 0 end
  return of, l
end

-- l more (or less) of what in the can.
-- (what comes in stays, however little: a frame's drops are less than dregs at any decent frame rate, and were thrown away one by one. Poured out, the last of it is nothing)
function M.change(can, what, l)
  local have = can.of == what and tonumber(can.l) or 0
  have = math.max(0, math.min(M.CAN_L, have + l))
  if l <= 0 and have < M.DREGS then have = 0 end
  can.of, can.l = have > 0 and what or nil, have
  can.kg = M.CAN_KG + can.l * (M.KGL[what] or 1)
  return have
end

function M.can(of, l)
  local rec = { kind = 'camp', id = 'jerrycan' }
  if of and (l or 0) > 0 then M.change(rec, of, l) end
  return rec
end

function M.canWords(can)
  local of, l = M.inside(can)
  return of and string.format('%s · %.1f of %d l', M.WORDS[of], l, M.CAN_L) or 'Empty'
end

-- Which of the two under the bonnet a can's content goes to.
local GOES = { oil = 'oil', coolant = 'coolant', water = 'coolant' }

-- What a can can do at a spot ('pond', 'pump', 'filler', 'bay'). way: 'in' (out of the can into the car) or 'out' (out of the car into the can): the one you chose, it never turns over by itself. which: 'coolant'
-- or 'oil', what an empty can takes out from under a bonnet. price: $ a litre.
-- -> { way, what (the car's), of (the can's), rate, most (l), text }, or nil and why not. (A pond and a pump only give.)
function M.job(can, spot, d, way, which, price)
  local of, l = M.inside(can)
  local room = M.CAN_L - l
  local function into(what, content, rate, have, text, no)
    if of and of ~= content then return nil, 'There is ' .. M.WORDS[of]:lower() .. ' in the can' end
    if room < M.DREGS then return nil, 'The can is full' end
    if have < 0.05 then return nil, no end
    return { way = 'out', what = what, of = content, rate = rate, most = math.min(room, have), text = text }
  end
  if spot == 'pond' then return into('water', 'water', M.DIP, math.huge, 'hold: fill it with water') end
  if spot == 'pump' then return into('pump', 'fuel', M.PUMP, math.huge, string.format('hold: fill it · $%.2f a litre', price or 0)) end
  if not d then return nil, nil end
  if spot == 'filler' then
    local cap = d.cap and d.cap.fuel
    if not cap then return nil, d.electric and 'It runs on electricity' or 'No tank in it' end
    if way == 'out' then return into('fuel', 'fuel', M.SUCK, (d.fuel or 0) * cap, 'hold: siphon fuel out', 'Its tank is dry') end
    if not of then return nil, 'The can is empty' end
    if of ~= 'fuel' then return nil, 'Only fuel goes in here' end
    local space = cap * (1 - (d.fuel or 0))
    if space < 0.05 then return nil, 'Its tank is full' end
    return { way = 'in', what = 'fuel', of = of, rate = M.POUR, most = math.min(l, space), text = 'hold: pour the fuel in' }
  elseif spot == 'bay' then
    if d.electric then return nil, 'It runs on electricity: nothing to pour in' end
    if way ~= 'out' and not of then return nil, 'The can is empty' end
    local what = GOES[of or ''] or (not of and (which == 'oil' and 'oil' or 'coolant'))
    if not what then return nil, way == 'out' and 'There is fuel in the can' or 'Fuel goes in at the back' end
    if what == 'coolant' and d.air then return nil, 'Cooled by air: it has no radiator' end
    local cap, level = d.cap and d.cap[what], d[what]
    if not (cap and level) then return nil, what == 'coolant' and 'There is no radiator in it' or 'No engine in it' end
    if what == 'coolant' and (d.engine.tempC or 0) > M.SPITS_C then return nil, 'Too hot: it spits. Let it cool' end
    if way == 'out' then
      local content = what == 'oil' and 'oil' or ((d.water or 0) > 0.5 and 'water' or 'coolant')
      return into(what, content, M.SUCK, level * cap, 'hold: drain the ' .. (what == 'oil' and 'oil' or 'coolant'), 'Nothing left in there')
    end
    local space = cap * (1 - level)
    if space < 0.03 then return nil, what == 'oil' and 'It has oil enough' or 'It is full' end
    return { way = 'in', what = what, of = of, rate = of == 'oil' and M.OILY or M.POUR, most = math.min(l, space), text = 'hold: pour the ' .. M.WORDS[of]:lower() .. ' in' }
  end
  return nil, nil
end

-- What it's about at a car's spot, whether it can be done now or not: the car's ('fuel', 'oil', 'coolant'), the liquid itself (for its icon: water in a radiator is water).
function M.about(can, spot, d, way, which)
  local of = M.inside(can)
  if spot == 'filler' then return 'fuel', way ~= 'out' and of or 'fuel' end
  local what = GOES[of or ''] or (which == 'oil' and 'oil' or 'coolant')
  if way ~= 'out' and of then return what, of end
  return what, what == 'oil' and 'oil' or ((d and d.water or 0) > 0.5 and 'water' or 'coolant')
end

-- Is there a choice between the two under the bonnet? (Taking out, with nothing in the can yet.)
function M.either(can, spot, d, way) return spot == 'bay' and way == 'out' and not M.inside(can) and d ~= nil and d.oil ~= nil and d.coolant ~= nil end

-- dt s of a job: litres that go; the can and what is known of the car change.
function M.go(can, j, d, dt)
  local l = math.min(j.rate * dt, j.most)
  if l <= 0 then return 0 end
  M.change(can, j.of, j.way == 'in' and -l or l)
  local cap = d and d.cap and d.cap[j.what]
  if cap then
    local sign = j.way == 'in' and 1 or -1
    if j.what == 'coolant' and sign > 0 then
      local mine = (d.coolant or 0) * cap + 0.75
      d.water = ((d.water or 0) * mine + (j.of == 'water' and l or 0)) / (mine + l)
    end
    d[j.what] = math.max(0, math.min(1, (d[j.what] or 0) + sign * l / cap))
  end
  return l
end

------------------------------------------------------------------------------------------
-- the engine: how old it is (km, its own odometer) and what it has suffered (harm: the game's damage numbers), as the game has it. Nothing of ours lies on top

-- As the game reckons it (combustionEngine.lua): from the first km to the last it idles more and more unevenly; each number from whole to done for.
M.AGE_FROM, M.AGE_TO = 30000, 500000
M.HARM = { damageFrictionCoef = { 1, 5 }, damageDynamicFrictionCoef = { 1, 5 }, damageIdleAVReadErrorRangeCoef = { 1, 50 }, fastIgnitionErrorChance = { 0, 0.4 }, slowIgnitionErrorChance = { 0, 0.4 } }
function M.age(km) return math.max(0, math.min(1, ((tonumber(km) or 0) - M.AGE_FROM) / (M.AGE_TO - M.AGE_FROM))) end

-- How whole it is, 1 .. 0, its age aside: the worst of what it has suffered.
function M.whole(e)
  if e.dead then return 0 end
  local whole = e.bearings and 0.1 or e.rings and 0.2 or e.gasket and 0.3 or e.drowned and 0.4 or 1
  for k, r in pairs(M.HARM) do
    local x = tonumber((e.harm or {})[k])
    if x then whole = math.min(whole, 1 - (x - r[1]) / (r[2] - r[1])) end
  end
  return math.max(0, math.min(1, whole))
end
-- The state of one engine, 1 .. 0, whatever is asked about it: the list under the bonnet, a card, what it's worth. e: { km, harm, gasket, rings, bearings, dead }
function M.life(e) return (1 - M.age(e.km)) * M.whole(e) end

-- The km of an engine in that state, if age is all that ails it (cond: 0..1; as good as new: none).
function M.kmFor(cond)
  cond = math.max(0, math.min(1, tonumber(cond) or 1))
  return cond > 0.95 and 0 or M.AGE_TO - (M.AGE_TO - M.AGE_FROM) * cond
end

-- The engine in its parts' conditions as the game writes them down (a car's shape, a part's own: bfishShop.lua's cond): as above, or nil: there's none in them. (Not whether its oil pan drips.)
function M.engineIn(cond)
  for _, c in pairs(type(cond) == 'table' and cond or {}) do
    for _, e in pairs(type(c) == 'table' and type(c.integrityState) == 'table' and type(c.integrityState.powertrain) == 'table' and c.integrityState.powertrain or {}) do
      if type(e) == 'table' and e.damageFrictionCoef then
        local t, harm = type(e.thermals) == 'table' and e.thermals or {}, nil
        for k, r in pairs(M.HARM) do
          local x = tonumber(e[k])
          if x and math.abs(x - r[1]) > 0.002 then harm = harm or {} harm[k] = x end
        end
        return { km = (tonumber(c.odometer) or 0) / 1000, harm = harm, gasket = t.headGasketBlown == true, rings = t.pistonRingsDamaged == true, bearings = t.connectingRodBearingsDamaged == true,
          dead = e.isBroken == true or t.engineBlockMelted == true or t.cylinderWallsMelted == true }
      end
    end
  end
end

-- An engine written down before 24 December 2026 has a wear of ours (0..1) instead of km: it gets as many as that was, never fewer than its car had, once.
function M.engineOf(e, km)
  local out = {}
  for k, x in pairs(e or {}) do out[k] = x end
  if out.wear and not out.km then
    out.km = math.max(tonumber(km) or 0, M.kmFor(1 - out.wear))
    out.dead = out.dead or out.wear >= 1 or nil
  end
  out.wear = nil
  return out
end

-- One that swallowed water isn't one that seized: a kit (plugs out, water out) and fresh oil save it. What stays is harm of the game's own kind, more of it the longer it stood: h hours (nil: longer than anybody
-- knows; a wreck in a pond).
M.SOAK, M.SOAK_DAY, M.SOAK_MOST = 0.08, 0.12, 0.8   -- friction it keeps, of what it was made with: at once, for each day more, at most
M.DRAINED = 0.05            -- of its oil is left when the water is out
function M.soaked(h) return { damageFrictionCoef = math.min(M.SOAK_MOST, M.SOAK + M.SOAK_DAY * math.max(0, tonumber(h) or 1e9) / 24) } end
-- A road from before that was so says 'dead' of both: one that has suffered nothing by heat or without oil hasn't seized. (Whether there's water by it, the game's side asks.)
function M.maybeDrowned(e)
  return e.dead == true and not (e.gasket or e.rings or e.bearings) and ((e.harm or {}).damageFrictionCoef or 1) < 2
end

-- What an engine kit would mend, the worst first: 'water' (one that drowned), 'gasket', 'bearings', 'pan', 'rings', 'wear', or nil and why not.
M.DRIPS = 0.01              -- l a minute out of its oil pan: from here on it's worth a word
M.FAULTS = { water = 'the water in it', gasket = 'the head gasket', rings = 'the piston rings', bearings = 'the bearings', pan = 'the oil pan', wear = 'the worst of the wear' }
M.WORN_KM = 130000          -- an engine with fewer that has suffered nothing has nothing to mend
function M.fixes(e)
  if not e then return nil, 'No engine in it' end
  if e.dead then return nil, 'It seized: it needs another engine' end
  if e.drowned then if e.wet then return nil, 'It still stands in the water: get it out first' end return 'water' end
  if e.running then return nil, 'Switch the engine off first' end
  if (e.tempC or 0) > M.COLD_C then return nil, string.format('Still %d °C: let it cool to %d', math.floor(e.tempC + 0.5), M.COLD_C) end
  for _, f in ipairs({ 'gasket', 'bearings', 'pan', 'rings' }) do if e[f] and (f ~= 'pan' or e.pan > M.DRIPS) then return f end end
  if M.whole(e) < 0.95 or (e.km or 0) > M.WORN_KM then return 'wear' end
  return nil, 'There is nothing to mend'
end

-- Would a jar of mustard stop that leak (l a minute)? True, or false and why.
M.HOLE = 4                  -- l a minute: more than this is no leak any more, it's a hole
function M.stops(d)
  if not d.coolant then return false, d.air and 'Cooled by air: it has no radiator' or 'There is no radiator in it' end
  if (d.engine.tempC or 0) > M.SPITS_C then return false, 'Too hot: it spits. Let it cool' end
  if (d.leak or 0) < 0.005 then return false, 'It does not leak' end
  if d.leak > M.HOLE then return false, 'That is a hole, not a leak: it needs another radiator' end
  return true
end

-- l a minute a radiator in that condition loses (cond: 0..1; half good is good enough).
function M.leakOf(cond)
  cond = tonumber(cond) or 1
  return cond >= 0.5 and 0 or math.max(0.03, 0.45 * ((0.5 - cond) / 0.5) ^ 1.5)
end

local function tone(x) return x < M.BAD and 'bad' or x < M.LOW and 'low' or nil end
local function litres(level, cap) return string.format('%.1f of %.1f l', level * cap, cap) end
local function percent(x) return string.format('%d %%', math.floor(x * 100 + 0.5)) end

-- An engine in words, how good it is (0..1), and the row's tone.
function M.engineWords(e)
  if e.dead then return 'seized', 0, 'bad' end
  local x = M.life(e)
  if e.drowned then return 'water in it', x, 'bad' end
  if e.gasket then return 'gasket blown', x, 'bad' end
  if e.bearings then return 'bearings gone', x, 'bad' end
  if e.rings then return 'rings worn out', x, 'low' end
  return x > 0.85 and 'like new' or x > 0.6 and 'runs well' or x > 0.35 and 'tired' or x > 0.15 and 'worn out' or 'nearly done', x, tone(x)
end

-- What to do about a level that's low: a word at LOW, what helps at BAD.
M.HELPS = { fuel = 'nearly dry: fill it up', oil = 'top it up before you drive', coolant = 'top it up before you drive', battery = 'hardly turns the engine: drive, or charge it' }

-- The list under the bonnet, a row for each: { id, icon ('fuel', 'oil', 'coolant', 'water', 'battery', 'engine', 'pan', 'radiator'), name, value (0..1), detail (how much), say (a word, or what to do), tone ('low',
-- 'bad') }. now: what the hand is at: { what = a row's id, way = 'in' or 'out' (a can's), from = its level when the button went down (nil: it isn't), idle = true: it can't be done now }: that row is sel, and has these.
function M.rows(d, now)
  local rows = {}
  local function row(id, icon, name, value, detail, tn, say)
    local at = now ~= nil and now.what == id
    rows[#rows + 1] = { id = id, icon = icon, name = name, value = value, detail = detail, tone = tn, say = say, sel = at or nil, way = at and now.way or nil, from = at and now.from or nil, idle = at and now.idle or nil }
  end
  local function level(id, icon, name, x, detail)
    local tn = tone(x)
    row(id, icon, name, x, detail, tn, tn == 'bad' and M.HELPS[id] or tn == 'low' and 'low' or nil)
  end
  local e, cap = d.engine or {}, d.cap or {}
  if d.battery == false and not d.electric then row('battery', 'battery', 'Battery', nil, 'out', 'bad', "it won't start without one") end      -- (first of all: many cars have one drawn that stays)
  if d.electric then row('fuel', 'battery', 'Charge', d.fuel or 0, percent(d.fuel or 0), tone(d.fuel or 0)) return rows end
  if cap.fuel and d.fuel then level('fuel', 'fuel', 'Fuel', d.fuel, string.format('%.0f of %.0f l', d.fuel * cap.fuel, cap.fuel))
  else row('fuel', 'fuel', 'Fuel', nil, 'no tank', 'bad') end
  if not (d.oil and cap.oil) then row('engine', 'engine', 'Engine', nil, 'none in it', 'bad')
  else
    level('oil', 'oil', 'Oil', d.oil, litres(d.oil, cap.oil))
    if d.coolant and cap.coolant then
      local w = d.coolant < 0.02 and 0 or d.water or 0
      level('coolant', w > 0.5 and 'water' or 'coolant', w > 0.75 and 'Water' or w > 0.3 and 'Half water' or 'Coolant', d.coolant, litres(d.coolant, cap.coolant))
    elseif d.air then row('coolant', 'coolant', 'Coolant', nil, 'cooled by air')
    else row('coolant', 'coolant', 'Coolant', nil, 'no radiator', 'bad', 'it will run hot') end
  end
  if d.battery then
    local old = (d.cells or 1) < 0.5
    if d.battery < M.FLAT then row('battery', 'battery', 'Battery', d.battery, 'flat', 'bad', 'charge it, or put another one in')
    else level('battery', 'battery', 'Battery', d.battery, percent(d.battery)) if old and not rows[#rows].say then rows[#rows].say = 'old: it holds little' end end
  end
  if d.oil and cap.oil then
    local words, x, tn = M.engineWords(e)
    local hot = (e.tempC or 0) > M.SPITS_C and tn ~= 'bad'
    local help = e.dead and 'it needs another engine' or e.drowned and (e.wet and 'out of the water first' or 'an engine kit, then fresh oil') or (e.gasket or e.bearings or e.rings) and 'an engine kit mends it' or nil
    if hot then row('engine', 'engine', 'Engine', x, string.format('%d °C', math.floor(e.tempC + 0.5)), 'bad', 'hot: let it cool') else row('engine', 'engine', 'Engine', x, words, tn, help) end
    if (e.pan or 0) > M.DRIPS then row('pan', 'pan', 'Oil pan', nil, e.pan > 0.15 and 'hit, it runs out' or 'hit, it drips', e.pan > 0.15 and 'bad' or 'low', 'an engine kit mends it') end
    if (d.leak or 0) > 0.01 and not e.dead then
      row('leak', 'radiator', 'Radiator', nil, d.leak > M.HOLE and 'a hole in it' or 'it leaks', d.leak > M.HOLE and 'bad' or 'low', d.leak > M.HOLE and 'it needs another one' or 'a jar of mustard stops it')
    end
  end
  return rows
end

-- What's in a can, for its badge: { liquid (nil: empty), level = 0..1 }. rec: a jerry can's record, or nil for any other thing.
function M.badge(rec)
  if type(rec) ~= 'table' or rec.id ~= 'jerrycan' then return nil end
  local of, l = M.inside(rec)
  return { liquid = of, level = l / M.CAN_L }
end

-- What a driver sees on the small bars, only while something is wrong: { { id, label, value, text, tone } ... }.
M.HOT_C, M.BOILS_C = 108, 118        -- deg C the needle's bar comes on, goes red
function M.signs(d)
  local out = {}
  local e = d.engine or {}
  if d.electric or e.dead or e.drowned or not d.cap then return out end
  local c = e.tempC or 0
  if c > M.HOT_C then
    out[#out + 1] = { id = 'temp', label = 'Engine', value = (c - 60) / 70, text = string.format('%d °C', math.floor(c + 0.5)), tone = c > M.BOILS_C and 'bad' or 'low' }
  end
  if d.oil and d.oil < M.LOW and d.cap.oil then out[#out + 1] = { id = 'oil', label = 'Oil', value = d.oil, tone = tone(d.oil) } end
  if d.fuel and d.fuel < 0.1 then out[#out + 1] = { id = 'fuel', label = 'Fuel', value = d.fuel, tone = d.fuel < 0.04 and 'bad' or 'low' } end
  if d.battery and d.battery < 0.2 then out[#out + 1] = { id = 'battery', label = 'Battery', value = d.battery, tone = d.battery < M.FLAT and 'bad' or 'low' } end
  return out
end

-- The first words on a trouble (once a trip), and which are due: d now, b before.
M.LINES = {
  boil = 'Steam: it is boiling. Stop, open the bonnet, let it cool a minute, fill it up. Water from a pond will do.',
  oil = 'The oil lamp. An engine without oil lasts about five minutes.',
  gasket = 'That was the head gasket. It drinks its coolant now: water gets you home, an engine kit mends it.',
  rings = 'Blue smoke: the rings are gone. It burns oil now. Keep a can at hand.',
  pan = 'That one caught the oil pan: it drips. Keep an eye on the lamp and a can at hand; an engine kit mends it.',
  bearings = 'Hear it knocking? The bearings. Drive gently, or not far.',
  drowned = 'It has swallowed water and stands still. It can be saved: pull it out, an engine kit gets the water out, then fresh oil.',
  dead = 'It has seized. This engine is done: another one, or another car.',
  battery = 'The battery is nearly flat. Lights and lighters drink it, driving fills it.',
}
function M.news(d, b)
  local out, e, f = {}, d.engine or {}, b and b.engine or {}
  if e.hot and not f.hot then out[#out + 1] = 'boil' end
  if e.running and d.oil and d.oil < M.LOW and not (b and b.oil and b.oil < M.LOW) then out[#out + 1] = 'oil' end
  for _, k in ipairs({ 'gasket', 'rings', 'bearings', 'drowned', 'dead' }) do if e[k] and b and not f[k] then out[#out + 1] = k end end
  if (e.pan or 0) > M.DRIPS and b and (f.pan or 0) <= M.DRIPS then out[#out + 1] = 'pan' end
  if d.battery and d.battery < 0.2 and not (b and b.battery and b.battery < 0.2) then out[#out + 1] = 'battery' end
  return out
end

------------------------------------------------------------------------------------------
-- a car's record

-- What a record says of its fluids, as the car takes it (bfishFluids.lua's set).
function M.fromRec(rec)
  local f, u = rec.fluids or {}, rec.units or {}
  local out = { fuel = f.fuel, oil = f.oil, coolant = f.coolant, water = f.water, battery = f.battery, cells = f.cells or (u.battery and u.battery.cond) or nil,
    leak = f.leak or (u.radiator and u.radiator.cond and M.leakOf(u.radiator.cond)) or nil, engine = M.engineOf(rec.engine, rec.km) }
  out.engine.tempC = out.engine.tempC or 0             -- (it has stood: as cold as the air)
  for _, x in ipairs(type(rec.off) == 'table' and rec.off or {}) do if x == 'battery' then out.battery = false end end
  return out
end

-- The meshes of a car that are its 12 V battery by itself (flexbodies: its data's, each with its mesh's name): hidden while it's out. Not what it stands
-- in, nor its wires, nor an electric car's.
local NOT = { 'tray', 'wir', 'box', 'cool', 'badge', 'battlehawk', 'electric', 'lock', 'placeholder', 'door', 'pack', 'support' }
function M.batteryMeshes(flexbodies)
  local out, had = {}, {}
  for _, f in pairs(flexbodies or {}) do
    local name = type(f) == 'table' and type(f.mesh) == 'string' and f.mesh or ''
    local s = name:lower()
    local ok = s:find('battery', 1, true) ~= nil and not had[name]
    for _, w in ipairs(NOT) do ok = ok and not s:find(w, 1, true) end
    if ok then out[#out + 1], had[name] = name, true end
  end
  table.sort(out)
  return out
end

-- A table of numbers, booleans and tables, as Lua.
function M.lua(x)
  if type(x) == 'table' then
    local keys, out = {}, {}
    for k in pairs(x) do if type(k) == 'string' then keys[#keys + 1] = k end end
    table.sort(keys)
    for _, k in ipairs(keys) do
      local s = M.lua(x[k])
      if s then out[#out + 1] = k .. '=' .. s end
    end
    return '{' .. table.concat(out, ',') .. '}'
  end
  if type(x) == 'number' then return x == x and math.abs(x) < 1e6 and string.format('%.8g', x) or nil end
  if type(x) == 'boolean' then return tostring(x) end
end

return M
