-- goals.lua: what is next, each paid once, an older save's own past counted, and how soon the first rod comes.
require('stubs')
local goals = require('beamngFishing/goals')
local profile = require('beamngFishing/profile')
local species = require('beamngFishing/species')
local gear = require('beamngFishing/gear')
local h = require('helpers')
local T = {}

function T.nextAndPaidOnce()
  local p = profile.new()
  local list, done, all = goals.next(p)
  h.eq(#list, goals.SHOW, 'the next few')
  h.eq(list[1].id, 'first', 'the first fish first')
  h.eq(done, 0, 'none done')
  h.eq(all, #goals.LIST, 'of all')
  local got, sum = goals.note(p, 'stow')
  h.eq(#got, 1, 'one reached')
  h.eq(sum, goals.goal('stow').pay, 'paid')
  h.eq(p.money, gear.START_MONEY + sum, 'into your pocket')
  got, sum = goals.note(p, 'stow')
  h.eq(#got, 0, 'only once')
  h.eq(sum, 0, 'and paid once')
  got = goals.note(p, 'no such thing')
  h.eq(#got, 0, 'nothing for nothing')
end

function T.countsWhatYouHaveDone()
  local p = profile.new()
  p.journal = { roach = { count = 9, bestKg = 0.3 }, pike = { count = 1, bestKg = 5.2 }, boot = { count = 3, bestKg = 9 } }
  p.totals.fish = 10
  local got, sum = goals.settle(p)
  local ids = {}
  for _, g in ipairs(got) do ids[g.id] = true end
  assert(ids.first and ids.five_kg, 'the fish and the 5 kg pike count')
  h.eq(#got, 2, 'and nothing else: a boot is no species')
  assert(sum > 0, 'paid')
  local n, of = goals.progress(p, goals.goal('five'))
  h.eq(n, 2, 'two species')
  h.eq(of, 5, 'of five')
end

function T.keptAndRepaired()
  local p = profile.new()
  goals.note(p, 'sold')
  p.goals.done.nonsense = true
  p = profile.normalize(p)
  h.eq(p.goals.done.sell, true, 'kept')
  h.eq(p.goals.done.nonsense, nil, 'an unknown one dropped')
  p.goals = nil
  goals.normalize(p)
  h.eq(next(p.goals.done), nil, 'none: a fresh start')
end

function T.wellFormed()
  local seen = {}
  for _, g in ipairs(goals.LIST) do
    assert(not seen[g.id], g.id .. ' twice')
    seen[g.id] = true
    assert(g.pay > 0 and g.title and g.text and (g.count or g.event), g.id .. ' is whole')
    assert(#g.text < 90, g.id .. ' fits its line')
  end
end

-- The point of the prices: with worms and the starter rod, the Carbon Pro comes after 8 to 16 fish, sold fresh, with the
-- goals a first trip reaches anyway (fish, cooler, car, market, worms, a few species).
function T.theFirstRodComesOnTheFirstDays()
  local need = {}
  for seed = 1, 60 do
    local rand = h.rng(seed)
    local p = profile.new()
    local n = 0
    for _, e in ipairs({ 'cooler', 'stow', 'sold', 'dug' }) do goals.note(p, e) end
    while p.money < gear.rod('carbon').price and n < 60 do
      local f = species.pick({ kind = seed % 2 == 0 and 'lake' or 'river', depth = 2, hour = seed % 3 == 0 and 19 or 13,
        bait = gear.bait('worm') }, rand)
      n = n + 1
      profile.recordCatch(p, { id = f.id, kg = f.kg, gold = f.gold, trophy = f.trophy, junk = f.junk, time = 0 })
      p.money = p.money + f.value
      goals.settle(p)
    end
    need[#need + 1] = n
  end
  table.sort(need)
  local mid = need[30]
  assert(mid >= 6 and mid <= 14, 'the median player needs ' .. mid .. ' fish')
  assert(need[54] <= 24, 'nine in ten need at most ' .. need[54])
end

return T
