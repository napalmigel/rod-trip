-- What wreck stands at a place (docs/trip/design.md §6): which car, how old, what happened to it, what is gone, what is still worth having. Pure and seeded
-- (tests/test_trip_world.lua): the same seed and place give the same wreck. A wreck is a car's record (design.md §8), and with it
--   state, how (in words), dress (bfishWreck.lua's: dents, flat tyres, a raised bonnet), good (the unit worth coming for). fluids.battery = false: none in it.
-- Every wreck has at least one unit in good order that others often lack. The units' names are the workshop's (units.lua).
local spots = require('beamngFishing/trip/spots')
local director = require('beamngFishing/trip/director')

local M = {}

M.GOOD = 0.72              -- a unit this well is worth taking
M.LAST_YEAR = 2026         -- the last anybody drove (design.md, the look: our own time, some while after)

-- model, its name, its ordinary configurations (.pc), when it was made, its paint gone old (the game's own skin), how often it is met: { usa, europe }
M.MODELS = {
  { model = 'covet', name = 'Ibishu Covet', configs = { 'DXi_M', 'DX_M', 'LXi_M', 'type_L_M', '15se_M' }, years = { 1986, 1992 }, skin = 'covet_skin_old', often = { 4, 5 }, kg = 900 },
  { model = 'pessima', name = 'Ibishu Pessima', configs = { 'LX_M', 'DX_M', 'DX_A' }, years = { 1988, 1991 }, skin = 'pessima_skin_old', often = { 3, 4 }, kg = 1200 },
  { model = 'legran', name = 'Bruckell LeGran', configs = { 's_v6_A', 's_i4_A', 'base_i4_M' }, years = { 1984, 1988 }, skin = 'legran_skin_old', often = { 3, 0 }, kg = 1250 },
  { model = 'fullsize', name = 'Gavril Grand Marshal', configs = { 'stock', 'fleet', 'luxe' }, years = { 1990, 1997 }, skin = 'fullsize_skin_rusty', often = { 3, 0 }, kg = 1750 },
  { model = 'moonhawk', name = 'Bruckell Moonhawk', configs = { 'i6a', 'v8a', 'i6m' }, years = { 1973, 1977 }, skin = 'moonhawk_skin_oldpaint', often = { 3, 0 }, kg = 1650 },
  { model = 'barstow', name = 'Gavril Barstow', configs = { 'i6a', 'i6m', '291a' }, years = { 1969, 1971 }, skin = 'barstow_skin_oldpaint', often = { 2, 0 }, kg = 1550 },
  { model = 'bluebuck', name = 'Gavril Bluebuck', configs = { 'i6a_4door', 'i6m_2door', '291a_4door' }, years = { 1962, 1963 }, skin = 'bluebuck_skin_old', often = { 2, 0 }, kg = 1600 },
  { model = 'burnside', name = 'Burnside Special', configs = { '4door_early_3M', '2door_late_i6_3M', '4door_late_i6_2A' }, years = { 1952, 1954 }, skin = 'burnside_skin_rust', often = { 2, 1 }, kg = 1650, laid = 3 },
  { model = 'miramar', name = 'Ibishu Miramar', configs = { 'base_M', 'base_facelift_M', 'luxe_A' }, years = { 1963, 1968 }, skin = 'miramar_skin_rust', often = { 2, 3 }, kg = 950, laid = 2 },
  { model = 'pickup', name = 'Gavril D-Series', configs = { 'd15_M', 'd15_A', 'd15_4wd_M', 'd15_farmhand_M' }, years = { 1988, 1996 }, skin = 'pickup_skin_old', often = { 4, 0 }, kg = 1900 },
  { model = 'roamer', name = 'Gavril Roamer', configs = { 'v8_4wd', 'i6_m', 'v8' }, years = { 1988, 1995 }, skin = 'roamer_skin_old', often = { 2, 0 }, kg = 2100 },
  { model = 'van', name = 'Gavril H-Series', configs = { 'h15_vanster', 'h15_passenger', 'h25_vanster' }, years = { 1988, 1996 }, skin = 'van_skin_old', often = { 2, 1 }, kg = 2100 },
  { model = 'pigeon', name = 'Ibishu Pigeon', configs = { 'base', 'van' }, years = { 1980, 1989 }, skin = 'pigeon_skin_old', often = { 1, 3 }, kg = 700 },
  { model = 'midsize', name = 'Ibishu Pessima', configs = { 'DX_M', 'LX_A', 'DX_A' }, years = { 1996, 1998 }, skin = 'midsize_skin_old', often = { 1, 2 }, kg = 1300 },
  { model = 'sunburst2', name = 'Hirochi Sunburst', configs = { 'base_CVT', 'comfort_CVT', 'base_wagon_CVT', 'comfort_M' }, years = { 2009, 2014 }, skin = 'sunburst2_skin_beater', often = { 4, 3 },
    kg = 1400, laid = 0.1 },
  { model = 'lansdale', name = 'Soliad Lansdale', configs = { '25_base_A', '33_S_A', '25_base_late_A', '22_cargo_A' }, years = { 1996, 2007 }, often = { 3, 0 }, kg = 1700, laid = 0.1 },
  { model = 'wendover', name = 'Soliad Wendover', configs = { 'base_v6_A', 's_v6_A', 'se_v6_A_facelift' }, years = { 1987, 1991 }, often = { 2, 0 }, kg = 1500 },
  { model = 'bastion', name = 'Bruckell Bastion', configs = { 'base_v6_A', 'base_v6_awd_A', 'taxi' }, years = { 2016, 2022 }, often = { 2.5, 0 }, kg = 1800, laid = 0 },
  { model = 'vivace', name = 'Cherrier Vivace', configs = { 'vivace_110_M', 'tograc_110_M', 'vivace_110d_M' }, years = { 2020, 2024 }, often = { 1, 4 }, kg = 1300, laid = 0 },
  { model = 'etk800', name = 'ETK 800-Series', configs = { '844_150_A', '854_150d_A', '854_190_M' }, years = { 2013, 2018 }, often = { 1, 4 }, kg = 1600, laid = 0 },
  { model = 'autobello', name = 'Autobello Piccolina', configs = nil, years = { 1957, 1968 }, skin = 'autobello_skin_old', often = { 0, 4 }, kg = 560, laid = 2 },
}
M.EUROPE = { italy = true, driver_training = true }

-- Colours a car of those years came in, before the sun had them (r, g, b).
M.PAINTS = { { 0.45, 0.05, 0.04 }, { 0.05, 0.11, 0.25 }, { 0.62, 0.58, 0.47 }, { 0.09, 0.19, 0.13 }, { 0.36, 0.38, 0.40 }, { 0.55, 0.36, 0.10 }, { 0.70, 0.69, 0.65 },
  { 0.18, 0.31, 0.36 }, { 0.28, 0.17, 0.10 }, { 0.12, 0.12, 0.13 } }
M.PAINTS_NEW = { { 0.70, 0.70, 0.69 }, { 0.33, 0.35, 0.37 }, { 0.10, 0.10, 0.11 }, { 0.50, 0.52, 0.53 }, { 0.42, 0.05, 0.05 }, { 0.06, 0.13, 0.27 }, { 0.52, 0.50, 0.44 } }     -- ... since 1996

-- Where which state is met (weights).
M.WHERE = {
  roadside = { crashed = 3, dead = 4, abandoned = 3, stripped = 2 },
  ['end'] = { abandoned = 3, stripped = 5, crashed = 1 },
  lot = { abandoned = 5, dead = 2, stripped = 1 },
  station = { dead = 4, abandoned = 2 },
  yard = { stripped = 5, crashed = 4, dead = 3 },
  barn = { laidup = 6, stripped = 1 },
  camp = { abandoned = 3, dead = 3 },
  water = { drowned = 1 },
}

-- What each state is called, in the phone and under your eyes.
M.WORDS = { stripped = 'stripped', crashed = 'crashed', dead = 'broken down', abandoned = 'left behind', laidup = 'laid up for years', drowned = 'drowned' }

M.UNITS = { 'engine', 'gearbox', 'radiator', 'exhaust', 'fueltank', 'wheel_FL', 'wheel_FR', 'wheel_RL', 'wheel_RR', 'susp_F', 'susp_R', 'bonnet', 'boot', 'door_FL', 'door_FR',
  'bumper_F', 'bumper_R', 'wing_L', 'wing_R', 'seat_FL', 'seat_FR', 'headlight_L', 'headlight_R', 'windscreen' }
M.WORTH = { 'engine', 'radiator', 'gearbox', 'wheel_FL', 'wheel_RR', 'exhaust', 'fueltank', 'susp_F' }        -- (what a trip is short of)

-- A source of numbers of its own for a seed and a name: r() 0..1, r(a, b) between.
function M.dice(seed, name)
  local n = 0
  return function(a, b)
    n = n + 1
    local u = spots.hash(seed, name .. '#' .. n)
    return a and a + (b - a) * u or u
  end
end

-- One of a table of weights { [name] = weight } (in the order of its names: pairs() has none of its own).
function M.pick(weights, u)
  local names, sum = {}, 0
  for k, w in pairs(weights) do if w > 0 then names[#names + 1] = k sum = sum + w end end
  table.sort(names)
  local at = u * sum
  for _, k in ipairs(names) do
    at = at - weights[k]
    if at < 0 then return k end
  end
  return names[#names]
end

-- One of a table of weights through the director (director.lua: the one door for what could go one way or another): question, what is known of the case.
function M.ask(question, weights, context)
  local options = {}
  for id, w in pairs(weights) do if w > 0 then options[#options + 1] = { id = id, w = w } end end
  table.sort(options, function(a, b) return a.id < b.id end)
  local got = director.pick(question, options, context)
  return got and got.id or nil
end

local function has(list, x) for _, v in ipairs(list) do if v == x then return true end end return false end
local function add(list, ...) for _, x in ipairs({ ... }) do if not has(list, x) then list[#list + 1] = x end end end

-- The way a corner, a side, the tail looks after a hit (h: how hard, 0..1): bfishWreck.lua's hits.
function M.hit(where, h, r)
  local d = 0.22 + 0.42 * h
  if where == 'front' then
    local x = 0.35 + 0.3 * r()
    return { { x = x, y = 0.0, z = 0.5, r = 1.25 + 0.35 * h, dx = 0, dy = d, dz = -0.02 }, { x = x, y = 0.16, z = 0.85, r = 0.85, dx = 0, dy = 0.10 * h, dz = 0.12 + 0.12 * h } }
  elseif where == 'FL' or where == 'FR' then
    local s = where == 'FL' and -1 or 1
    return { { x = where == 'FL' and 0.06 or 0.94, y = 0.02, z = 0.45, r = 1.1 + 0.3 * h, dx = s * 0.35 * d, dy = d, dz = 0 },
      { x = where == 'FL' and 0.2 or 0.8, y = 0.14, z = 0.85, r = 0.7, dx = 0, dy = 0.05, dz = 0.10 + 0.08 * h } }
  elseif where == 'left' or where == 'right' then
    local s = where == 'left' and -1 or 1
    return { { x = where == 'left' and 0 or 1, y = 0.4 + 0.25 * r(), z = 0.45, r = 1.0 + 0.3 * h, dx = s * (0.14 + 0.2 * h), dy = 0.03, dz = 0 } }
  elseif where == 'rear' then
    return { { x = 0.3 + 0.4 * r(), y = 1.0, z = 0.5, r = 1.1 + 0.3 * h, dx = 0, dy = -d * 0.85, dz = 0.03 } }
  end
  -- the roof: it lay on it
  return { { x = 0.45 + 0.1 * r(), y = 0.42, z = 1.0, r = 1.15, dx = 0.05, dy = 0.02, dz = -(0.10 + 0.14 * h) } }
end

-- The wreck at a place (spots.lua's), or nil (nothing fits). level: its name; id: the record's; known: { from (m from where the road began), mem (a table: what was picked before is less
-- likely again) }.
function M.make(seed, place, level, id, known)
  local r = M.dice(seed, place.id .. ':wreck')
  -- (what the director is told: the place, the map, how far from the beginning)
  local about = { seed = seed, key = place.id, kind = place.kind, level = level, inside = place.inside == true, main = place.main == true, from = known and known.from or nil, mem = known and known.mem or nil }
  local state = M.ask('wreck_state', M.WHERE[place.kind] or M.WHERE.roadside, about)
  about.state = state
  local side, often, byModel = M.EUROPE[level or ''] and 2 or 1, {}, {}
  for _, m in ipairs(M.MODELS) do
    byModel[m.model] = m
    often[m.model] = m.often[side] * (state == 'laidup' and (m.laid or (m.years[2] < 1980 and 1.5 or 0.4)) or 1) end
  local m = byModel[M.ask('wreck_model', often, about)]
  local year = math.floor(r(m.years[1], m.years[2] + 0.999))
  local age = math.min(24, M.LAST_YEAR - year)          -- (years it was driven)
  local rec = { id = id or ('w' .. place.id), model = m.model, config = m.configs and m.configs[1 + math.floor(r() * #m.configs)] or nil, owner = 'world', name = m.name, year = year,
    state = state, how = M.WORDS[state], off = {}, units = {}, km = math.floor(25 + age * r(7, 14)) * 1000 + math.floor(r() * 1000), skin = r() < 0.75 and m.skin or nil,
    fluids = { fuel = r(0, 0.12), oil = r(0.25, 0.8), coolant = r(0.1, 0.7), water = r(0.2, 0.9), battery = r() < 0.75 and 0.02 or r(0.05, 0.4) }, looks = r(0.35, 0.8),
    engine = { gasket = false, rings = false, bearings = false, wear = r(0.25, 0.6) },
    seed = math.floor(r() * 1e6), place = { id = place.id, kind = place.kind, site = place.site } }
  local paints = year < 1996 and M.PAINTS or M.PAINTS_NEW
  local c = paints[1 + math.floor(r() * #paints)]
  local fade = r(0.25, 0.6) * (year < 1996 and 1 or 0.6)                             -- (the sun: toward a chalky, dusty grey of itself)
  rec.paint = { baseColor = { c[1] + (0.62 - c[1]) * fade * 0.6, c[2] + (0.59 - c[2]) * fade * 0.6, c[3] + (0.55 - c[3]) * fade * 0.6, 1 }, metallic = 0, roughness = 0.85, clearcoat = 0, clearcoatRoughness = 1 }
  local dress = { hits = {}, flat = {}, open = {} }
  rec.dress = dress
  for _, u in ipairs(M.UNITS) do rec.units[u] = { cond = r(0.35, 0.85), km = rec.km } end
  local function cond(u, a, b) if rec.units[u] then rec.units[u].cond = r(a, b) end end
  local corners = { 'FL', 'FR', 'RL', 'RR' }
  local function flat(n) for _ = 1, n do add(dress.flat, corners[1 + math.floor(r() * 4)]) end end

  if state == 'stripped' then
    local w = r()
    if w < 0.45 then add(rec.off, 'wheel_FL', 'wheel_FR', 'wheel_RL', 'wheel_RR')
    elseif w < 0.75 then add(rec.off, 'wheel_FL', 'wheel_FR') else add(rec.off, 'wheel_RL', 'wheel_RR') end
    if r() < 0.6 then add(rec.off, 'bonnet') end
    if r() < 0.45 then add(rec.off, 'seat_FL', 'seat_FR') end
    if r() < 0.4 then add(rec.off, 'headlight_L') end
    if r() < 0.4 then add(rec.off, 'headlight_R') end
    if r() < 0.35 then add(rec.off, 'radiator') end
    if r() < 0.25 then add(rec.off, 'engine') end
    if r() < 0.3 then add(rec.off, r() < 0.5 and 'door_FL' or 'door_FR') end
    if r() < 0.3 then add(rec.off, 'bumper_F') end
    rec.fluids.fuel, rec.fluids.battery = 0, r() < 0.85 and false or 0.02
    if has(rec.off, 'engine') or has(rec.off, 'radiator') then rec.fluids.coolant = 0 end
    if r() < 0.5 and not has(rec.off, 'bonnet') then add(dress.open, 'bonnet') end
    if r() < 0.5 then add(dress.open, 'boot') end
  elseif state == 'crashed' then
    local where = ({ 'front', 'FL', 'FR', 'FL', 'FR', 'left', 'right', 'rear', 'roof' })[1 + math.floor(r() * 9)]
    local hard = r(0.35, 1)
    dress.hits, dress.where = M.hit(where, hard, r), where
    if where == 'front' or where == 'FL' or where == 'FR' then
      cond('radiator', 0, 0.12)
      cond('bonnet', 0.1, 0.35) cond('bumper_F', 0.05, 0.3) cond('susp_F', 0.2, 0.5)
      rec.fluids.coolant = 0
      add(dress.flat, where == 'front' and (r() < 0.5 and 'FL' or 'FR') or where)
    elseif where == 'rear' then
      cond('boot', 0.1, 0.35) cond('bumper_R', 0.05, 0.3) cond('fueltank', 0.1, 0.5)
      rec.fluids.fuel = 0
    end
    if where ~= 'rear' and r() < 0.3 then add(dress.open, 'boot') end
    if r() < 0.5 then rec.fluids.battery = r(0.05, 0.5) end
  elseif state == 'dead' then
    -- the engine gave up, the rest was fine: the bonnet still stands open
    local w = r()
    if w < 0.4 then rec.engine.gasket = true elseif w < 0.75 then rec.engine.bearings = true else rec.engine.rings = true end
    rec.engine.wear = r(0.85, 1)
    cond('engine', 0.02, 0.15)
    rec.fluids.oil, rec.fluids.coolant = rec.engine.bearings and 0 or r(0.1, 0.5), rec.engine.gasket and 0 or r(0.1, 0.5)
    rec.fluids.fuel, rec.fluids.battery = r(0.05, 0.3), r(0, 0.6)
    rec.looks = r(0.55, 0.9)
    add(dress.open, 'bonnet')
    if r() < 0.4 then flat(1) end
  elseif state == 'laidup' then
    -- somebody meant to come back for it
    for _, u in ipairs(M.UNITS) do cond(u, 0.6, 0.95) end
    rec.engine.wear, rec.fluids.oil, rec.fluids.battery, rec.fluids.fuel = r(0.1, 0.35), r(0.6, 0.9), 0.01, r(0, 0.05)
    dress.flat = { 'FL', 'FR', 'RL', 'RR' }
    rec.looks = r(0.45, 0.8)
    local w = r()                                       -- (what it was waiting for)
    if w < 0.35 then add(rec.off, 'radiator') rec.fluids.coolant = 0 elseif w < 0.65 then rec.fluids.battery = false else rec.engine.gasket = true rec.fluids.coolant = 0 end
    if r() < 0.4 then add(dress.open, 'bonnet') end
  elseif state == 'drowned' then
    for _, u in ipairs({ 'engine', 'exhaust', 'seat_FL', 'seat_FR' }) do cond(u, 0, 0.2) end
    rec.engine.bearings, rec.engine.wear = true, 1
    rec.fluids = { fuel = 0, oil = 0.1, coolant = 0.5, water = 1, battery = 0.01 }
    rec.looks = r(0.2, 0.5)
    flat(2)
    if r() < 0.6 then add(dress.open, 'boot') end
    if r() < 0.5 then add(dress.open, 'door_FL') end
  else
    -- left behind: all of it there, tired
    flat(1 + math.floor(r() * 3))
    rec.fluids.battery = r() < 0.3 and false or 0.02
    if r() < 0.25 then add(dress.open, 'boot') end
  end
  -- what is gone is gone; and something is always worth the stop
  for _, u in ipairs(rec.off) do rec.units[u] = { cond = 0, km = rec.km, gone = true } end
  local open = {}
  for _, u in ipairs(M.WORTH) do if not has(rec.off, u) and not (state == 'drowned' and (u == 'engine' or u == 'exhaust')) and not (state == 'dead' and u == 'engine')
    and not (dress.where and dress.where ~= 'rear' and (u == 'radiator' or u == 'susp_F')) and not (u:find('wheel_', 1, true) and has(dress.flat, u:sub(7))) then open[#open + 1] = u end end
  rec.good = open[1 + math.floor(r() * #open)] or 'gearbox'
  rec.units[rec.good].cond = r(M.GOOD, 0.95)
  rec.full = string.format("%s '%02d", rec.name, year % 100)
  -- (the game's ageing makes a paint lighter, green and blue by half as much again as red: every old car would be mint. So much is taken off first)
  local b = rec.paint.baseColor
  b[2], b[3] = math.max(0.02, b[2] - 0.11 * (1 - rec.looks)), math.max(0.02, b[3] - 0.12 * (1 - rec.looks))
  return rec
end

return M
