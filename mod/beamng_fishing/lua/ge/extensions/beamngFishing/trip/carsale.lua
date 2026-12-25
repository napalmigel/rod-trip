-- Cars for money, the rules (docs/trip/design.md, "A car dealer"): which used ones stand where on which day, what each is like and what it costs; the new
-- ones that are ordered; what yours brings, and who offers for it. The price is the career's own (its rule for years and km, given by the game's side: M.calc) weighed down to this world, where $1000 are two
-- good hours: as the parts' prices are (parts.lua), and then by what is wrong with the very car.
-- A used one is a record as every car of the road has (cars.lua, wrecks.lua), owner = 'sale' till it's paid for. Nothing is stored of the list itself: the seed, the place and the day say what stands there.
-- Pure (tests/test_carsale.lua); carshop.lua is the game's side.
local wrecks = require('beamngFishing/trip/wrecks')
local fluidrules = require('beamngFishing/trip/fluidrules')
local M = {}

M.TO, M.POWER = 2.3, 0.73    -- $ here = TO x (the game's $) ^ POWER: an old Covet that goes about 400, a sound Moonhawk about 1200
M.NEW = 1.0                  -- a new one costs so many times what its worth would be here: from about 3800, a goal for days
M.LEAST = 0.22               -- of that is left of a car with everything wrong with it: it's still a car
M.WORST = 0.55               -- ... and what's worst on it takes so much off, when it's at nothing: a crushed body, an engine that's done
M.SCRAP = 60                 -- $: less than this nobody offers, or asks
M.ASK, M.ASK_MOST = 0.75, 0.92 -- of what one like it is worth, you may ask for yours; and never more than this of what one like it costs you here, or cars would be a way to print money
M.NOW, M.LATER = 0.5, { 0.65, 0.95 }  -- of that: what a place that sells cars gives at once; what somebody offers after a while
M.STOPS = 0.45               -- of its price brings one that doesn't run
M.WANT = 10                  -- so many there should be in all, if there are places for them ...
M.EACH = { 0.5, 2.2 }        -- ... but at one place so many on average, at least and at most; at one that lives of it, MORE besides
M.SLOTS, M.MORE = 3, 1.2     -- never more at one place than SLOTS
M.DAYS = { 2, 5 }            -- days one stands there before it's another
M.MOST = 12                  -- used ones on the list, the nearest
M.NEWS = 5                   -- new ones on it
M.NEW_DAYS = 3               -- days till they're others
M.NEW_SINCE = 2013           -- (made in this year or later: what is still sold new)
M.OFFER_S = { 1800, 6300 }   -- s of play till somebody answers: half an hour to an hour and three quarters
M.STANDS_DAYS = 1            -- days an offer stands
M.YEAR = 2023                -- the year the career reckons a car's age from

-- How a used one is, as a class: how far its km are off what its years say, its parts' states, how it looks, how many things are far worse than the rest; and how often.
M.KINDS = { { id = 'good', w = 0.32, km = { 0.45, 0.8 }, cond = { 0.72, 0.95 }, looks = { 0.7, 0.92 }, wrong = 0.1 },
  { id = 'fair', w = 0.43, km = { 0.8, 1.25 }, cond = { 0.5, 0.8 }, looks = { 0.5, 0.75 }, wrong = 0.8 },
  { id = 'tired', w = 0.25, km = { 1.2, 1.8 }, cond = { 0.3, 0.62 }, looks = { 0.3, 0.55 }, wrong = 1.6 } }
-- What a buyer is shown of a car, a bar each, and its share of what it's worth. Each is what you get: the engine's and the gearbox's own km and harm, as the game has them (fluidrules.life; bfishGearbox.lua), the
-- air in its softest tyre, and its body: dents, paint, what is missing. (No bar for its brakes: the game knows no worn ones.)
M.BARS = { { id = 'engine', name = 'Engine', share = 0.40 }, { id = 'gearbox', name = 'Transmission', share = 0.16 }, { id = 'tyres', name = 'Tires', share = 0.10 }, { id = 'body', name = 'Body', share = 0.34 } }
M.GEARS_FROM, M.GEARS_TO = 30000, 1000000 -- km: from the first to the last a gearbox drags more and more (the game's: manualGearbox.lua)
M.GEARS_HARM = 8             -- times the drag of a sound one: done for
M.BODY = { 'bonnet', 'boot', 'door_FL', 'door_FR', 'bumper_F', 'bumper_R', 'wing_L', 'wing_R', 'headlight_L', 'headlight_R', 'windscreen', 'seat_FL', 'seat_FR' }
M.BUYERS = { 'mechanic', 'farmer', 'commuter', 'collector', 'family', 'scrapyard' }

-- What a car of that price new is worth at that age: the career's rule (carshop.lua puts the game's own in its place). at: { mileage (m), age (years) }.
function M.calc(value, at)
  local v = value * 0.85 ^ math.min(4, at.age) * 0.95 ^ math.max(0, math.min(10, at.age - 4))
  return v * (1 - math.min(0.7, at.mileage / 1000 * 0.0000025)) + v * 0.05
end

local function clamp(x) return math.max(0, math.min(1, x)) end
local function has(l, x) for _, y in ipairs(l or {}) do if y == x then return true end end return false end

-- $ said as somebody would: to the ten, from a thousand on to the twenty, from three thousand on to the hundred.
function M.round(x)
  local step = x >= 3000 and 100 or x >= 1000 and 20 or 10
  return math.max(step, math.floor(x / step + 0.5) * step)
end
function M.weigh(value) return M.TO * math.max(1, tonumber(value) or 1) ^ M.POWER end

local function cond(rec, u)
  local x = (rec.units or {})[u]
  if has(rec.off, u) or x and x.gone then return 0 end
  return clamp(tonumber(x and x.cond) or 0.7)
end
-- The state of a gearbox, 1 .. 0. g: { km, harm (the game's damageFrictionCoef), broken }.
function M.gears(g)
  if g.broken then return 0 end
  return (1 - clamp(((tonumber(g.km) or 0) - M.GEARS_FROM) / (M.GEARS_TO - M.GEARS_FROM))) * (1 - clamp(((tonumber(g.harm) or 1) - 1) / (M.GEARS_HARM - 1)))
end

-- The state of each of BARS: { engine = 0 .. 1, ... }.
function M.states(rec)
  local out = { engine = has(rec.off, 'engine') and 0 or clamp(fluidrules.life(fluidrules.engineOf(rec.engine, rec.km))), gearbox = has(rec.off, 'gearbox') and 0 or M.gears(rec.gearbox or { km = rec.km }) }
  out.tyres = 1
  for _, w in ipairs({ 'FL', 'FR', 'RL', 'RR' }) do
    out.tyres = math.min(out.tyres, has(rec.off, 'wheel_' .. w) and 0 or tonumber((rec.tyres or {})[w]) or has((rec.dress or {}).flat, w) and 0 or 1)
  end
  local lost, dent = 0, 0
  for _, x in ipairs(M.BODY) do if cond(rec, x) == 0 then lost = lost + 1 end end
  for _, x in ipairs(rec.dress and rec.dress.hits or {}) do dent = math.max(dent, math.abs(x.dy or 0) + math.abs(x.dx or 0)) end
  out.body = clamp((0.25 + 0.75 * clamp(tonumber(rec.looks) or 0.6)) * (1 - 0.09 * lost) - 0.8 * dent)
  return out
end

-- Would it drive off? (An engine that turns, a gearbox, its wheels.)
function M.runs(rec)
  local e = fluidrules.engineOf(rec.engine, rec.km)
  if e.dead or e.drowned or e.bearings then return false end
  for _, u in ipairs({ 'engine', 'gearbox', 'wheel_FL', 'wheel_FR', 'wheel_RL', 'wheel_RR', 'susp_F', 'susp_R', 'fueltank' }) do if has(rec.off, u) then return false end end
  return true
end

-- How whole a car is, 1 .. 0; the bars: { { k, v (0 .. 1) } ... }; and its worst one.
function M.whole(rec)
  local s, sum, bars = M.states(rec), 0, {}
  for i, b in ipairs(M.BARS) do sum = sum + b.share * s[b.id] bars[i] = { k = b.name, v = math.floor(s[b.id] * 100 + 0.5) / 100 } end
  return clamp(sum), bars, math.min(s.engine, s.gearbox, s.tyres, s.body)
end

-- What a car is worth here, $: value: what one cost new (the game's); prices: the road's (career.lua).
function M.worth(rec, value, prices)
  local v = M.calc(tonumber(value) or 20000, { mileage = (tonumber(rec.km) or 0) * 1000, age = math.max(0, M.YEAR - (tonumber(rec.year) or 1990)) })
  local whole, _, worst = M.whole(rec)
  local w = M.weigh(v) * (M.LEAST + (1 - M.LEAST) * whole) * (1 - M.WORST * (1 - worst)) * (M.runs(rec) and 1 or M.STOPS)
  return w * (prices or 1)
end

------------------------------------------------------------------------------------------
-- used ones

-- A colour a car of that year came in, washed for the sale: the sun has had less of it than of a wreck's, and the better it's kept, the more it shines. looks: 0 .. 1.
function M.colour(year, looks, r)
  local paints = year < 1996 and wrecks.PAINTS or wrecks.PAINTS_NEW
  local c = paints[1 + math.floor(r() * #paints)]
  local tired = 1 - looks
  local fade = tired * r(0.15, 0.45)
  -- (the game's ageing makes a paint lighter, green and blue more than red: so much is taken off first, as wrecks.lua does; else every one of them is mint)
  return { baseColor = { c[1] + (0.6 - c[1]) * fade, math.max(0.01, c[2] + (0.58 - c[2]) * fade - 0.11 * tired), math.max(0.01, c[3] + (0.55 - c[3]) * fade - 0.12 * tired), 1 },
    metallic = year < 1985 and 0 or r(0, 0.45), roughness = 0.3 + 0.5 * tired, clearcoat = math.max(0, 0.9 - 1.6 * tired), clearcoatRoughness = 0.1 + 0.8 * tired }
end

-- One of these: { model's line (wrecks.lua's MODELS) }, a sound car or not so, but one that drives: its record without a place. key: names it; often: { [model] = weight }.
function M.used(seed, key, models, often)
  local r = wrecks.dice(seed, 'sale:' .. key)
  local by, w = {}, {}
  for _, m in ipairs(models) do by[m.model], w[m.model] = m, (often or {})[m.model] or 1 end
  local m = by[wrecks.pick(w, r()) or '']
  if not m then return nil end
  local u, k = r(), M.KINDS[#M.KINDS]
  for _, x in ipairs(M.KINDS) do if u < x.w then k = x break end u = u - x.w end
  local year = math.floor(r(m.years[1], m.years[2] + 0.999))
  local km = math.floor((12 + math.min(22, math.max(1, wrecks.LAST_YEAR - year)) * 10.5) * r(k.km[1], k.km[2])) * 1000 + math.floor(r() * 1000)
  local rec = { id = 'sale' .. math.floor(wrecks.dice(seed, 'id:' .. key)() * 1e9), model = m.model, config = m.configs and m.configs[1 + math.floor(r() * #m.configs)] or nil, name = m.name, year = year, owner = 'sale', km = km, other = m.other,
    looks = r(k.looks[1], k.looks[2]), units = {}, off = {}, seed = math.floor(r() * 1e6), engine = { gasket = false, rings = false, bearings = false, km = km },
    fluids = { fuel = r(0.18, 0.32), oil = r(0.55, 0.9), coolant = r(0.7, 1), water = r(0.2, 0.6), battery = r(0.75, 0.95) }, kind = k.id }
  for _, x in ipairs(wrecks.UNITS) do rec.units[x] = { cond = r(k.cond[1], k.cond[2]), km = km } end
  rec.gearbox = { km = km, harm = 1 + r(0, 0.5) }
  rec.tyres = {}
  for _, x in ipairs({ 'FL', 'FR', 'RL', 'RR' }) do rec.tyres[x] = r(0.86, 1) end
  -- (and something is far worse with most of them; its bar says so)
  local wrong = { 'gearbox', 'tyres', 'light', 'dent', 'dent', 'engine' }
  for _ = 1, math.floor(k.wrong + r()) do
    local x = table.remove(wrong, 1 + math.floor(r() * #wrong))
    if x == 'light' then local l = r() < 0.5 and 'headlight_L' or 'headlight_R' rec.off[#rec.off + 1], rec.units[l] = l, { cond = 0, km = km, gone = true }
    elseif x == 'engine' then rec.engine.harm = { damageFrictionCoef = 1 + r(0.6, 1.4) }
    elseif x == 'gearbox' then rec.gearbox.harm = r(4.5, 6.5)
    elseif x == 'tyres' then rec.tyres[({ 'FL', 'FR', 'RL', 'RR' })[1 + math.floor(r() * 4)]] = r(0.25, 0.5)
    elseif not rec.dress and not wrecks.UNDENTED[m.model] then
      local at = ({ 'FL', 'FR', 'rear', 'left', 'right' })[1 + math.floor(r() * 5)]
      rec.dress = { hits = wrecks.hit(at, r(0.02, 0.22), r), where = at, flat = {}, open = {} }
    end
  end
  rec.paint = M.colour(year, rec.looks, r)
  rec.full = string.format("%s '%02d", rec.name, rec.year % 100)
  return rec
end

-- Which stand at a place on a day: their keys ({ key, from, till (days) } ... ). Each stands there for some days, then another does, or none. places: how many such places there are; dealer: it lives of it.
function M.at(seed, place, day, places, dealer)
  local each = math.max(M.EACH[1], math.min(M.EACH[2], M.WANT / math.max(1, places or 1))) + (dealer and M.MORE or 0)
  local out = {}
  for slot = 1, M.SLOTS do
    local name = place .. ':' .. slot
    local r = wrecks.dice(seed, 'cars:' .. name)
    local long, off = math.floor(r(M.DAYS[1], M.DAYS[2] + 0.999)), math.floor(r() * 5)
    local g = math.floor((day + off) / long)
    if wrecks.dice(seed, 'there:' .. name .. '.' .. g)() < each / M.SLOTS then out[#out + 1] = { key = name .. '.' .. g, from = g * long - off, till = (g + 1) * long - off } end
  end
  return out
end

------------------------------------------------------------------------------------------
-- new ones

-- The new ones on offer now: { { model, config, value } ... }, the cheapest first. cars: all there are: { { model, config, value, since (the last year it was made), n (how many were) } ... }.
function M.new(seed, day, cars)
  local r = wrecks.dice(seed, 'new:' .. math.floor(day / M.NEW_DAYS))
  local by, names, out = {}, {}, {}
  for _, c in ipairs(cars) do
    if (c.since or 0) >= M.NEW_SINCE and (c.value or 0) > 0 then
      if not by[c.model] then by[c.model], names[#names + 1] = {}, c.model end
      table.insert(by[c.model], c)
    end
  end
  table.sort(names)
  for _ = 1, math.min(M.NEWS, #names) do
    local l = by[table.remove(names, 1 + math.floor(r() * #names))]
    table.sort(l, function(a, b) return a.config < b.config end)
    local w = {}
    for i, c in ipairs(l) do w[string.format('%04d', i)] = math.sqrt(c.n or 100) end
    out[#out + 1] = l[tonumber(wrecks.pick(w, r()))]
  end
  table.sort(out, function(a, b) if a.value ~= b.value then return a.value < b.value end return a.model < b.model end)
  return out
end
function M.priceNew(value, prices) return M.round(M.weigh(value) * M.NEW * (prices or 1)) end

------------------------------------------------------------------------------------------
-- yours

-- What you'd ask for it, and what a place that sells cars gives at once: $, $; nil: it brings nothing.
function M.yours(rec, value, prices)
  local p = prices or 1
  local w = M.worth(rec, value, 1) * math.min(M.ASK / p, M.ASK_MOST * p)      -- (things are dear where you're poor: you get less for yours)
  local ask, now = M.round(w), M.round(w * M.NOW)
  if ask < M.SCRAP then return nil end
  return ask, now
end

-- It's put up for sale at s (seconds of play): when somebody answers, and what they say: { at, price, from }.
function M.answer(seed, id, s, ask)
  local r = wrecks.dice(seed, 'offer:' .. id .. ':' .. math.floor(s))
  return { at = s + r(M.OFFER_S[1], M.OFFER_S[2]), price = M.round(ask * r(M.LATER[1], M.LATER[2])), from = M.BUYERS[1 + math.floor(r() * #M.BUYERS)] }
end

return M
