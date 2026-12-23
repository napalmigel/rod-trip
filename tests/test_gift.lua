-- What goes from hand to hand (gift.lua): every kind there and back, what others may take, and nothing believed that can't be.
require('stubs')
local h = require('helpers')
local json = require('json')
local gift = require('beamngFishing/gift')
local species = require('beamngFishing/species')
local freshness = require('beamngFishing/freshness')
local gear = require('beamngFishing/gear')
local camp = require('beamngFishing/camp')
local T = {}

local function over(kind, d, by) return gift.read(json.decode(json.encode(gift.write(kind, d, by)))) end

function T.aFish()
  for _, s in ipairs(species.LIST) do
    for _, kg in ipairs(s.kg) do
      local c = { id = s.id, name = s.name, kg = kg, gold = not s.junk and kg == s.kg[2], junk = s.junk == true, value = 1, time = 1766500000, water = 'lake',
        place = 'Annecy, France', level = 'beamng_earth', at = { x = 5, y = 6, lat = 45.89912, lon = 6.12921 } }
      freshness.start(c)
      c.alive, c.fresh = 40, 0.83
      local kind, r = over('fish', c, 'Ann')
      h.eq(kind, 'fish') h.eq(r.id, s.id) h.eq(r.name, s.name) h.near(r.kg, kg, 1e-3) h.eq(r.gold, c.gold) h.eq(r.junk, c.junk)
      h.eq(r.value, species.value(s, r.kg, c.gold), 'worth what it is') h.eq(r.trophy, species.isTrophy(s, r.kg)) h.near(r.fresh, 0.83, 1e-3)
      h.eq(r.alive, s.junk and 0 or 40) h.eq(r.by, 'Ann') h.eq(r.place, 'Annecy, France') h.eq(r.time, 1766500000) h.eq(r.water, 'lake')
      h.near(r.at.lat, 45.89912, 1e-5) h.near(r.at.lon, 6.12921, 1e-5)
    end
  end
  local _, r = over('fish', { id = 'pike', kg = 3, by = 'Cy', at = { x = 120.4, y = -7 } }, 'Ann')
  h.eq(r.by, 'Cy', 'still whose catch it was') h.eq(r.at.x, 120) h.eq(r.at.lat, nil)
end

function T.gearAndCamp()
  local function same(kind, d, want)
    local k, r = over(kind, d)
    h.eq(k, 'gear', kind)
    for key, v in pairs(want) do h.eq(r[key], v, kind .. '.' .. key) end
  end
  for _, r in ipairs(gear.RODS) do same('rod', { id = r.id }, { kind = 'rod', id = r.id, reel = r.comes }) end
  same('rod', { id = 'cat', reel = 'penny', key = 4 }, { kind = 'rod', id = 'cat', reel = 'penny' })
  for _, r in ipairs(gear.REELS) do same('reel', { id = r.id }, { kind = 'reel', id = r.id }) end
  same('pack', { id = 'worm', count = 7 }, { kind = 'bait', id = 'worm', count = 7 })
  same('ice', { key = 3 }, { kind = 'ice', count = 1 })
  for _, g in ipairs(camp.GEAR) do same(g.id, {}, { kind = 'camp', id = g.id }) end
  same('trap', { minnows = 4 }, { id = 'trap', minnows = 4 })
  same('fire', { fuel = 500.7 }, { id = 'fire', fuel = 501 })
  same('lantern', { lit = true }, { id = 'lantern', lit = true })
end

function T.whatStays()
  for _, kind in ipairs({ 'cooler', 'keepnet', 'livewell', 'freezer', 'tentup' }) do
    h.eq(gift.handable(kind, {}), false, kind) h.eq(gift.write(kind, {}), nil, kind)
  end
  h.eq(gift.handable('fire', { lit = true }), false) h.eq(gift.handable('fire', { grill = {} }), false) h.eq(gift.handable('fire', { fuel = 60 }), true)
end

function T.whoMayTakeWhat()
  local L = gift.LEVELS
  local fish, rod = { id = 'pike', kg = 2 }, { id = 'cat' }
  h.eq(gift.open(L[1], 'fish', fish), false)
  h.eq(gift.open(L[2], 'fish', fish), true) h.eq(gift.open(L[2], 'wood', {}), true) h.eq(gift.open(L[2], 'rod', rod), false) h.eq(gift.open(L[2], 'chair', {}), false)
  h.eq(gift.open(L[2], 'fish', fish, true), false, 'in your car')
  h.eq(gift.open(L[3], 'rod', rod), true) h.eq(gift.open(L[3], 'cooler', {}), false, 'never the cooler') h.eq(gift.open(L[3], 'fire', { lit = true }), false)
  h.eq(gift.shared(L[1]), false) h.eq(gift.shared(L[2]), true)
  h.eq(gift.level('nonsense'), 'fish and camp') h.eq(gift.level('everything'), 'everything')
end

function T.nothingUnbelievable()
  local bad = { 5, 'x', {}, { k = 'fish' }, { k = 'fish', i = 'pike' }, { k = 'fish', i = 'pike', g = 9e6 }, { k = 'fish', i = 'pike', g = 60000 }, { k = 'fish', i = 'pike', g = 1 },
    { k = 'fish', i = 'pike', g = 0 / 0 }, { k = 'fish', i = 'kraken', g = 5000 }, { k = 'rod', i = 'cat' }, { k = 'rod', i = 'laser', r = 'ox' }, { k = 'reel', i = '../x' },
    { k = 'bait', i = 'worm', n = 1e9 }, { k = 'bait', i = 'none', n = 1 }, { k = 'bait', i = 'worm' }, { k = 'camp', i = 'tentup' }, { k = 'camp', i = 'cooler' }, { k = 'money', i = 'x' } }
  for i, t in ipairs(bad) do h.eq(gift.read(t), nil, 'case ' .. i) end
  local _, c = gift.read({ k = 'fish', i = 'pike', g = 5000, a = 1e6, f = 5000, p = ('x'):rep(500) .. '\n', w = 'lava', b = '<b>\1Bo</b>', e = { 1e12, 5 }, t = 'x' })
  h.near(c.alive, freshness.lifetime(5), 1e-6, 'no longer than it could') h.eq(c.fresh, 1) h.eq(#c.place, 80) h.eq(c.water, nil) h.eq(c.by, 'bBo/b') h.eq(c.at, nil) h.eq(c.time, nil)
end

function T.words()
  for code in pairs(gift.WHY) do assert(not gift.why(code, 'Bo%s'):find('%%s$') or code) end
  h.eq(gift.why('has', 'Bo'), 'Bo has one already') h.eq(gift.why('x', 'Bo'), 'That did not work') h.eq(gift.why(nil, 'Bo'), 'That did not work')
end

return T
