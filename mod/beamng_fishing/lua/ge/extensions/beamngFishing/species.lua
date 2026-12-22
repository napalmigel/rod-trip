-- What lives in the water and how a bite picks one: by the water's kind (sea, lake, river), its depth, the hour and
-- the weather; the climate, the water read and light at night through habitat.lua. Pure: no game globals, the random
-- source is passed in (tests/test_species.lua).
local M = {}
local habitat = require('beamngFishing/habitat')

-- kinds: where it lives ('sea', 'lake', 'river'); kg: { min, typical, max } (pick's draw); power: how hard it
-- pulls for its weight (fight.lua); hours: 'night' | 'twilight' (dawn and dusk) | 'day' | nil (any time); depth: the
-- least water (m) it is found in; weight: how common it is against the others in the same water; len: its length (m) at
-- the typical weight (the model's scale; junk's models are built at their own size: 1); price: $ a kg at the market, minPrice: the least it fetches; jumps: it leaps
-- out of the water on its runs.
M.LIST = {
  -- fresh water
  { id = 'roach',   name = 'Roach',           kinds = { lake = true, river = true }, kg = { 0.05, 0.2, 1.2 },  power = 0.8, depth = 0.4, weight = 34 , len = 0.22, price = 6, minPrice = 5 },
  { id = 'perch',   name = 'European perch',  kinds = { lake = true, river = true }, kg = { 0.08, 0.3, 2.0 },  power = 1.0, depth = 0.5, weight = 30, hours = 'day' , len = 0.25, price = 12, minPrice = 6 },
  { id = 'bream',   name = 'Common bream',    kinds = { lake = true, river = true }, kg = { 0.3, 1.2, 6.0 },   power = 0.8, depth = 1.0, weight = 20, hours = 'twilight' , len = 0.4, price = 5, minPrice = 7 },
  { id = 'tench',   name = 'Tench',           kinds = { lake = true },               kg = { 0.3, 1.5, 6.0 },   power = 1.1, depth = 0.8, weight = 10, hours = 'twilight' , len = 0.4, price = 10, minPrice = 8 },
  { id = 'carp',    name = 'Common carp',     kinds = { lake = true, river = true }, kg = { 1.0, 4.0, 25.0 },  power = 1.3, depth = 1.0, weight = 12, hours = 'twilight' , len = 0.55, price = 7, minPrice = 12 },
  { id = 'pike',    name = 'Northern pike',   kinds = { lake = true, river = true }, kg = { 0.8, 3.5, 20.0 },  power = 1.4, depth = 1.0, weight = 9,  hours = 'day' , len = 0.7, price = 11, minPrice = 14, jumps = true },
  { id = 'zander',  name = 'Zander',          kinds = { lake = true, river = true }, kg = { 0.5, 2.0, 12.0 },  power = 1.2, depth = 2.0, weight = 7,  hours = 'night' , len = 0.55, price = 18, minPrice = 14 },
  { id = 'rtrout',  name = 'Rainbow trout',   kinds = { lake = true, river = true }, kg = { 0.3, 1.2, 8.0 },   power = 1.5, depth = 0.5, weight = 8,  hours = 'twilight' , len = 0.4, price = 16, minPrice = 9, jumps = true },
  { id = 'btrout',  name = 'Brown trout',     kinds = { river = true },              kg = { 0.2, 0.8, 10.0 },  power = 1.5, depth = 0.4, weight = 10, hours = 'twilight' , len = 0.35, price = 20, minPrice = 9, jumps = true },
  { id = 'chub',    name = 'Chub',            kinds = { river = true },              kg = { 0.2, 1.0, 4.0 },   power = 1.1, depth = 0.4, weight = 16 , len = 0.4, price = 6, minPrice = 7 },
  { id = 'grayling',name = 'Grayling',        kinds = { river = true },              kg = { 0.2, 0.6, 2.5 },   power = 1.2, depth = 0.4, weight = 8,  hours = 'day' , len = 0.35, price = 24, minPrice = 10, jumps = true },
  { id = 'salmon',  name = 'Atlantic salmon', kinds = { river = true },              kg = { 2.0, 5.0, 20.0 },  power = 1.8, depth = 1.0, weight = 2,  hours = 'twilight' , len = 0.75, price = 28, minPrice = 40, jumps = true },
  { id = 'wels',    name = 'Wels catfish',    kinds = { lake = true, river = true }, kg = { 3.0, 12.0, 80.0 }, power = 1.2, depth = 2.5, weight = 2,  hours = 'night' , len = 1.3, price = 6, minPrice = 30 },
  -- salt water
  { id = 'mackerel',name = 'Atlantic mackerel', kinds = { sea = true }, kg = { 0.2, 0.5, 1.8 },   power = 1.4, depth = 1.5, weight = 30, hours = 'day' , len = 0.32, price = 12, minPrice = 6, jumps = true },
  { id = 'garfish', name = 'Garfish',         kinds = { sea = true }, kg = { 0.2, 0.5, 1.4 },     power = 1.3, depth = 1.0, weight = 14, hours = 'day' , len = 0.65, price = 14, minPrice = 7, jumps = true },
  { id = 'mullet',  name = 'Thick-lipped mullet', kinds = { sea = true }, kg = { 0.4, 1.5, 6.0 }, power = 1.2, depth = 0.6, weight = 16 , len = 0.45, price = 10, minPrice = 8, jumps = true },
  { id = 'flounder',name = 'European flounder', kinds = { sea = true }, kg = { 0.2, 0.6, 2.5 },   power = 0.8, depth = 0.6, weight = 18 , len = 0.3, price = 16, minPrice = 7 },
  { id = 'bass',    name = 'European sea bass', kinds = { sea = true }, kg = { 0.5, 1.8, 9.0 },   power = 1.5, depth = 0.8, weight = 12, hours = 'twilight' , len = 0.45, price = 30, minPrice = 12, jumps = true },
  { id = 'bream_s', name = 'Gilthead seabream', kinds = { sea = true }, kg = { 0.3, 1.0, 5.0 },   power = 1.4, depth = 1.0, weight = 10 , len = 0.35, price = 26, minPrice = 10 },
  { id = 'pollock', name = 'Pollock',         kinds = { sea = true }, kg = { 0.5, 2.0, 12.0 },    power = 1.4, depth = 3.0, weight = 9 , len = 0.55, price = 10, minPrice = 10 },
  { id = 'cod',     name = 'Atlantic cod',    kinds = { sea = true }, kg = { 1.0, 3.0, 30.0 },    power = 1.1, depth = 4.0, weight = 7 , len = 0.65, price = 14, minPrice = 15 },
  { id = 'conger',  name = 'Conger eel',      kinds = { sea = true }, kg = { 2.0, 8.0, 50.0 },    power = 1.3, depth = 2.0, weight = 3,  hours = 'night' , len = 1.4, price = 9, minPrice = 25 },
  -- what else comes up on a hook (anywhere, any time; it barely pulls)
  { id = 'boot',    name = 'Old boot',        kinds = { sea = true, lake = true, river = true }, kg = { 0.4, 0.7, 1.2 }, power = 0.3, depth = 0, weight = 2, junk = true, len = 1, price = 0, minPrice = 1 },
  { id = 'tyre',    name = 'Car tyre',        kinds = { sea = true, lake = true, river = true }, kg = { 6.0, 9.0, 14.0 }, power = 0.25, depth = 0, weight = 1, junk = true, len = 1, price = 0, minPrice = 3 },
}
M.byId = {}
for _, s in ipairs(M.LIST) do M.byId[s.id] = s end

-- The part of the day for an hour (0..24): 'twilight' round sunrise and sunset, 'night', 'day'.
function M.dayPart(hour)
  if hour == nil then return 'day' end
  hour = hour % 24
  if (hour >= 4.5 and hour < 8) or (hour >= 18 and hour < 21.5) then return 'twilight' end
  if hour >= 21.5 or hour < 4.5 then return 'night' end
  return 'day'
end

-- How keen the fish are, relative to an ordinary day (the bite wait is divided by it). ctx: { hour, rain (0..1),
-- depth (m), quality (0..1: the water read, optional), light (0..1, optional) }.
function M.activity(ctx)
  local part = M.dayPart(ctx.hour)
  local a = 1.0
  if part == 'twilight' then a = 1.7
  elseif part == 'night' then a = 0.8
  elseif ctx.hour and ctx.hour % 24 >= 11 and ctx.hour % 24 < 15 then a = 0.8 end      -- the midday lull
  a = a * (1 + 0.3 * math.max(0, math.min(1, tonumber(ctx.rain) or 0)))
  -- a little more life in deeper water, up to 6 m
  local d = math.max(0, math.min(6, tonumber(ctx.depth) or 1))
  return a * (0.85 + 0.05 * d) * habitat.activity(ctx, part) * (ctx.event and ctx.event.rate or 1)
end

local function hourFactor(s, part)
  if not s.hours or s.hours == part then return s.hours and (part == 'night' and 3 or 1.8) or 1 end
  if s.hours == 'night' then return 0.15 end          -- night fish by day: rare
  if part == 'night' then return 0.5 end              -- day and twilight fish at night
  return 0.8
end

-- A fishing event's fish (ctx.event.share) given their share of the bites, whatever the water, the depth and the hour.
local function eventful(out, total, ctx)
  local share = ctx.event and ctx.event.share
  if not share or not next(share) then return out, total end
  local keep, rest, sum = {}, 0, 0
  for _, e in ipairs(out) do if not share[e[1].id] then keep[#keep + 1] = e rest = rest + e[2] end end
  for _, v in pairs(share) do sum = sum + v end
  if rest <= 0 then rest = 1 end
  local all = rest
  for _, s in ipairs(M.LIST) do
    if share[s.id] then
      local w = rest * share[s.id] / math.max(0.05, 1 - sum)
      local b = ctx.bait
      if b and not s.junk then w = w * math.max(0.5, math.min(1.5, b.likes[s.id] or b.others or 1)) end
      keep[#keep + 1] = { s, w }
      all = all + w
    end
  end
  return keep, all
end

-- The species that can bite in this water now, with their weights: { { s, w }, ... }, total.
-- ctx: { kind = 'sea' | 'lake' | 'river', depth, hour, bait (gear.BAITS entry, optional), lat, tempC, light
-- (optional: habitat.lua), event (optional: a fishing event's effect here, { share = { [id] = of the bites }, rate } from
-- events.lua: its fish bite that often whatever the water, the depth and the hour; the right bait still helps) }.
function M.candidates(ctx)
  local kind = ctx.kind or 'lake'
  local part = M.dayPart(ctx.hour)
  local bait = ctx.bait
  local out, total = {}, 0
  for _, s in ipairs(M.LIST) do
    if s.kinds[kind] and (tonumber(ctx.depth) or 0) >= s.depth then
      local w = s.weight * hourFactor(s, part) * habitat.weight(s, ctx, part)
      if bait and not s.junk then w = w * (bait.likes[s.id] or bait.others or 1) end
      out[#out + 1] = { s, w }
      total = total + w
    end
  end
  return eventful(out, total, ctx)
end

-- How rare a species is: 'common', 'uncommon', 'rare', 'legendary' (by how often it bites), or 'junk'.
function M.tier(s)
  if s.junk then return 'junk' end
  if s.weight >= 15 then return 'common' end
  if s.weight >= 8 then return 'uncommon' end
  if s.weight >= 4 then return 'rare' end
  return 'legendary'
end

M.GOLD_CHANCE = 0.03        -- a golden one: rarer than any species, worth GOLD_VALUE times as much
M.GOLD_VALUE = 2.5
-- A trophy: one in the top TROPHY_TOP of its species' weight range, worth TROPHY_VALUE times as much (a golden trophy
-- both). The range is taken as the draw makes it (pick: in log space), so about 1 catch in 230 of a species is one;
-- in plain kilograms it would be 1 in 2500.
M.TROPHY_TOP = 0.05
M.TROPHY_VALUE = 2

-- The least a species' trophy weighs (kg; rounded up to 3 figures, as the journal shows it), or nil for junk.
function M.trophyKg(s)
  if s.junk then return nil end
  local lo, hi = math.log(s.kg[1]), math.log(s.kg[3])
  local kg = math.exp(hi - M.TROPHY_TOP * (hi - lo))
  local k = 10 ^ (2 - math.floor(math.log10(kg)))
  return math.ceil(kg * k) / k
end

function M.isTrophy(s, kg)
  local t = M.trophyKg(s)
  return t ~= nil and (tonumber(kg) or 0) >= t
end

-- What a catch fetches at the market ($, whole).
function M.value(s, kg, gold)
  local v = math.max(s.minPrice or 1, (s.price or 0) * kg)
  if gold then v = v * M.GOLD_VALUE end
  if M.isTrophy(s, kg) then v = v * M.TROPHY_VALUE end
  return math.floor(v + 0.5)
end

-- The model's length (m) for a fish of kg (weight grows with the cube of length).
function M.lengthOf(s, kg)
  return (s.len or 0.3) * (kg / s.kg[2]) ^ (1 / 3)
end

-- A triangular draw between a and c peaking at b, from u in [0, 1).
function M.triangular(a, b, c, u)
  if c <= a then return a end
  local f = (b - a) / (c - a)
  if u < f then return a + math.sqrt(u * (c - a) * (b - a)) end
  return c - math.sqrt((1 - u) * (c - a) * (c - b))
end

-- The fish on the hook: { id, name, kg, power, junk, gold, trophy, value, tier, len, jumps }, or nil when nothing
-- lives here.
-- rand(): uniform [0, 1).
function M.pick(ctx, rand)
  local list, total = M.candidates(ctx)
  if total <= 0 then return nil end
  local r, chosen = rand() * total, list[#list][1]
  for _, c in ipairs(list) do
    if r < c[2] then chosen = c[1]; break end
    r = r - c[2]
  end
  -- drawn in log space: most near the typical weight, now and then a big one (a plain triangle's mean sits far
  -- above the typical weight for a fish like the wels)
  local kg = math.exp(M.triangular(math.log(chosen.kg[1]), math.log(chosen.kg[2]), math.log(chosen.kg[3]), rand()))
  kg = math.floor(kg * 1000 + 0.5) / 1000
  local gold = not chosen.junk and rand() < M.GOLD_CHANCE
  return { id = chosen.id, name = chosen.name, kg = kg, power = chosen.power, junk = chosen.junk == true,
    gold = gold, trophy = M.isTrophy(chosen, kg), value = M.value(chosen, kg, gold), tier = M.tier(chosen),
    len = M.lengthOf(chosen, kg), jumps = chosen.jumps == true }
end

-- Seconds until the next bite: about meanS / activity, kept between MIN_WAIT and MAX_WAIT (no dead minutes).
M.MIN_WAIT, M.MAX_WAIT = 3, 18
function M.biteWait(ctx, meanS, rand)
  local mean = (meanS or 9) / math.max(0.1, M.activity(ctx) * (ctx.bait and ctx.bait.rate or 1))
  local w = M.MIN_WAIT + -math.log(1 - rand()) * math.max(0.5, mean - M.MIN_WAIT)
  return math.min(M.MAX_WAIT, w)
end

return M
