-- carsale.lua: what stands for sale where and when, what it's like, what it costs and what yours brings. The game's own prices of some cars are in it, as its cards have them.
require('stubs')
local h = require('helpers')
local sale = require('beamngFishing/trip/carsale')
local wrecks = require('beamngFishing/trip/wrecks')
local T = {}

local VALUE = { covet = 18200, pessima = 24300, legran = 36900, fullsize = 39900, moonhawk = 36000, barstow = 38000, bluebuck = 42000, burnside = 44000, miramar = 25500, pickup = 39000, roamer = 54900, van = 38000,
  pigeon = 12000, midsize = 26000, sunburst2 = 28000, lansdale = 32000, wendover = 38000, bastion = 34500, vivace = 25700, etk800 = 35000, autobello = 17000 }
local often = wrecks.often('utah')

local function some(n)
  local out = {}
  for i = 1, n do out[i] = sale.used(7, 'x' .. i, wrecks.MODELS, often) end
  return out
end

-- An old runner is a few hours' work, none a fortune, none a present; the better the dearer.
function T.whatTheyCost()
  local all, kinds = {}, { good = {}, fair = {}, tired = {} }
  for _, rec in ipairs(some(400)) do
    local p = sale.round(sale.worth(rec, VALUE[rec.model]))
    all[#all + 1] = p
    if rec.model == 'covet' or rec.model == 'moonhawk' then table.insert(kinds[rec.kind], p / (rec.model == 'covet' and 1 or 1.9)) end
  end
  table.sort(all)
  local low, mid, high = all[20], all[200], all[380]
  assert(low >= 220 and low <= 450, 'the cheap ones: ' .. low) assert(mid >= 550 and mid <= 1000, 'the middle: ' .. mid) assert(high >= 1300 and high <= 2600, 'the dear ones: ' .. high)
  local function mean(l) local s = 0 for _, x in ipairs(l) do s = s + x end return s / #l end
  assert(mean(kinds.good) > 1.15 * mean(kinds.fair) and mean(kinds.fair) > 1.15 * mean(kinds.tired), mean(kinds.good) .. ' ' .. mean(kinds.fair) .. ' ' .. mean(kinds.tired))
  -- a new one: days
  assert(sale.priceNew(25500) >= 3500 and sale.priceNew(25500) <= 4500, sale.priceNew(25500)) assert(sale.priceNew(240000) > 15000)
  h.eq(sale.round(643), 640) h.eq(sale.round(1149), 1140) h.eq(sale.round(4649), 4600) h.eq(sale.round(2), 10)
end

-- Every one on offer drives, and its bars say what it's like: what is far worse than the rest is seen in them.
function T.whatTheyAreLike()
  local low = {}
  for _, rec in ipairs(some(400)) do
    assert(sale.runs(rec), rec.id) h.eq(rec.owner, 'sale') assert(rec.km > 5000 and rec.km < 500000, rec.km) assert(rec.id:match('^sale%d+$'), rec.id)
    local whole, bars = sale.whole(rec)
    h.eq(#bars, 4) assert(whole > 0.1 and whole < 1, whole)
    for _, b in ipairs(bars) do assert(b.v >= 0 and b.v <= 1 and #b.k > 3) if b.v < 0.35 then low[b.k] = (low[b.k] or 0) + 1 end end
    if rec.dress then assert(not wrecks.UNDENTED[rec.model]) end
  end
  for _, b in ipairs(sale.BARS) do assert((low[b.name] or 0) > 8 and low[b.name] < 160, b.name .. ' ' .. tostring(low[b.name])) end
  local a, b = sale.used(7, 'x3', wrecks.MODELS, often), sale.used(7, 'x3', wrecks.MODELS, often)
  h.eq(a.config, b.config) h.eq(a.km, b.km) h.eq(a.model, b.model, 'the same, asked again')
end

-- What a bar is taken from: the engine's and the gearbox's own state, the softest tyre, what's left of the body.
function T.theBars()
  local function car(more) local r = { year = 1989, km = 0, looks = 1, units = {}, off = {}, engine = { km = 0 } } for _, u in ipairs(wrecks.UNITS) do r.units[u] = { cond = 1 } end for k, v in pairs(more or {}) do r[k] = v end return r end
  local s = sale.states(car())
  for _, b in ipairs(sale.BARS) do h.near(s[b.id], 1, 1e-9, b.id) end
  h.near((sale.whole(car())), 1, 1e-9)
  h.eq(sale.states(car({ off = { 'engine' } })).engine, 0) assert(sale.states(car({ engine = { km = 265000 } })).engine < 0.55) h.eq(sale.states(car({ engine = { dead = true, km = 1 } })).engine, 0)
  h.near(sale.states(car({ tyres = { FL = 1, RR = 0.3 } })).tyres, 0.3, 1e-9) h.eq(sale.states(car({ off = { 'wheel_FL' } })).tyres, 0) h.eq(sale.states(car({ dress = { flat = { 'FR' }, hits = {} } })).tyres, 0)
  h.near(sale.states(car({ gearbox = { km = 30000, harm = 4.5 } })).gearbox, 0.5, 1e-9) h.eq(sale.states(car({ gearbox = { km = 1, harm = 1, broken = true } })).gearbox, 0) h.near(sale.states(car({ km = 515000 })).gearbox, 0.5, 1e-9, 'nobody asked it yet: by the car\'s km')
  h.eq(sale.states(car({ off = { 'gearbox' } })).gearbox, 0)
  assert(sale.states(car({ off = { 'bonnet', 'headlight_L' } })).body < 0.85) assert(sale.states(car({ looks = 0.3 })).body < 0.5) assert(sale.states(car({ dress = { hits = { { dx = 0.2, dy = 0.3 } } } })).body < 0.65)
end

-- They stand for some days, then others do; the same day says the same.
function T.theListGoesByTheDays()
  for _, x in ipairs({ { 200, 0.35, 0.65 }, { 6, 1.4, 1.95 }, { 2, 1.9, 2.5 } }) do      -- (many places: at each now and then one; few: they're never empty)
    local n, stays = 0, 0
    for p = 1, 300 do
      local l = sale.at(3, 'place' .. p, 4, x[1])
      n = n + #l
      for i, e in ipairs(l) do
        assert(e.from <= 4 and e.till > 4 and e.till - e.from >= sale.DAYS[1] and e.till - e.from <= sale.DAYS[2]) h.eq(sale.at(3, 'place' .. p, 4, x[1])[i].key, e.key)
        local function there(day) for _, o in ipairs(sale.at(3, 'place' .. p, day, x[1])) do if o.key == e.key then return true end end return false end
        h.eq(there(e.till - 1), true) h.eq(there(e.from), true) h.eq(there(e.till), false, 'another one then')
        stays = stays + 1
      end
    end
    assert(n / 300 > x[2] and n / 300 < x[3], x[1] .. ' places: ' .. n / 300 .. ' at each')
  end
  local n = 0
  for p = 1, 300 do n = n + #sale.at(3, 'dealer' .. p, 4, 200, true) end
  assert(n / 300 > 1.5 and n / 300 < 1.9, 'a dealer: ' .. n / 300)
end

function T.newOnes()
  local cars = {}
  for i, m in ipairs({ 'vivace', 'bastion', 'etk800', 'sunburst2', 'sbr', 'covet', 'scintilla' }) do
    for k = 1, 4 do cars[#cars + 1] = { model = m, config = 'c' .. k, value = 20000 + 1000 * i + 100 * k, since = m == 'covet' and 1992 or 2018, n = k * 1000 } end
  end
  local l = sale.new(5, 1, cars)
  h.eq(#l, sale.NEWS)
  local models = {}
  for i, c in ipairs(l) do assert(c.model ~= 'covet', 'nobody makes it any more') h.eq(models[c.model], nil) models[c.model] = true if i > 1 then assert(l[i - 1].value <= c.value) end end
  h.eq(sale.new(5, 2, cars)[1], l[1]) h.eq(#sale.new(5, 9, {}), 0)
  local other = false
  for d = 3, 12, 3 do for i, c in ipairs(sale.new(5, d, cars)) do other = other or c ~= l[i] end end
  h.eq(other, true)
end

-- Yours: less than you'd pay for the same one, far less for a wreck; buying to sell never pays.
function T.whatYoursBrings()
  for _, rec in ipairs(some(100)) do
    local cost = sale.round(sale.worth(rec, VALUE[rec.model]))
    local ask, now = sale.yours(rec, VALUE[rec.model])
    assert(ask < cost and now < 0.4 * cost + 10, cost .. ' ' .. ask .. ' ' .. now)
    local o = sale.answer(1, rec.id, 1000, ask)
    assert(o.price < ask and o.price >= now, o.price .. ' of ' .. ask) assert(o.at >= 1000 + sale.OFFER_S[1] and o.at <= 1000 + sale.OFFER_S[2]) assert(#o.from > 3)
  end
  local seen = {}
  for i = 1, 60 do
    local w = wrecks.make(11, { id = 'p' .. i, kind = ({ 'yard', 'roadside', 'barn', 'end' })[i % 4 + 1], x = 0, y = 0, z = 0 }, 'utah', 'w' .. i, { rare = false })
    local ask = sale.yours(w, VALUE[w.model])
    seen[w.state] = seen[w.state] or {}
    table.insert(seen[w.state], ask or 0)
    assert((ask or 0) < 1500, w.state .. ' ' .. tostring(ask))
  end
  local function mean(l) local s = 0 for _, x in ipairs(l) do s = s + x end return s / #l end
  assert(mean(seen.stripped) < 260, 'a stripped one: ' .. mean(seen.stripped)) assert(mean(seen.abandoned) > 1.5 * mean(seen.stripped) and mean(seen.abandoned) < 650, mean(seen.abandoned))
  -- dear times: less for yours, more for theirs
  local rec = some(1)[1]
  assert(sale.yours(rec, 30000, 1.25) < sale.yours(rec, 30000, 1)) assert(sale.worth(rec, 30000, 1.25) > sale.worth(rec, 30000, 1))
  -- bought and sold again: never a gain, on no road (career.lua's prices: 0.8, 1, 1.25)
  for _, p in ipairs({ 0.6, 0.8, 1, 1.25 }) do
    for _, one in ipairs(some(100)) do
      local cost, ask = sale.round(sale.worth(one, VALUE[one.model], p)), sale.yours(one, VALUE[one.model], p) or 0
      assert(sale.round(ask * sale.LATER[2]) <= cost, p .. ': ' .. cost .. ' ' .. ask)
    end
  end
  h.eq(sale.yours({ year = 1986, km = 480000, off = wrecks.UNITS, units = {}, engine = { dead = true, km = 480000 }, looks = 0 }, 3000), nil, 'nobody wants that')
end

-- (they stood side by side in one greenish white once: the game's ageing on top of a wreck's bleached paint)
function T.coloursToChooseFrom()
  local seen, n = {}, 0
  for i = 1, 200 do
    local r = wrecks.dice(3, 'colour' .. i)
    local looks = 0.3 + 0.6 * (i % 10) / 9
    local p = sale.colour(1970 + i % 50, looks, r)
    local c = p.baseColor
    for k = 1, 3 do assert(c[k] >= 0.01 and c[k] <= 1) end
    for _, k in ipairs({ 'metallic', 'roughness', 'clearcoat', 'clearcoatRoughness' }) do assert(p[k] >= 0 and p[k] <= 1, k .. ' ' .. p[k]) end
    local key = string.format('%.0f %.0f %.0f', c[1] * 5, c[2] * 5, c[3] * 5)
    if not seen[key] then seen[key], n = true, n + 1 end
  end
  assert(n >= 12, 'only ' .. n .. ' colours')
  local function shine(looks) return sale.colour(2005, looks, wrecks.dice(1, 'x')).clearcoat end
  assert(shine(0.9) > shine(0.6) and shine(0.6) > shine(0.4), 'the better kept, the more it shines')
end

return T
