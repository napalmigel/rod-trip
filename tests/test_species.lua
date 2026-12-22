local species = require('beamngFishing/species')
local h = require('helpers')
local T = {}

function T.dayParts()
  h.eq(species.dayPart(6), 'twilight', '6:00')
  h.eq(species.dayPart(12), 'day', 'noon')
  h.eq(species.dayPart(19), 'twilight', '19:00')
  h.eq(species.dayPart(23), 'night', '23:00')
  h.eq(species.dayPart(2), 'night', '2:00')
  h.eq(species.dayPart(nil), 'day', 'no clock')
end

function T.onlyTheWatersOwnFish()
  for _, kind in ipairs({ 'sea', 'lake', 'river' }) do
    local list = species.candidates({ kind = kind, depth = 10, hour = 12 })
    assert(#list > 3, kind .. ': too few species')
    for _, c in ipairs(list) do assert(c[1].kinds[kind], c[1].id .. ' in ' .. kind) end
  end
end

function T.shallowWaterHoldsNoCod()
  for _, c in ipairs(species.candidates({ kind = 'sea', depth = 1, hour = 12 })) do
    assert(c[1].id ~= 'cod', 'cod in 1 m')
  end
end

function T.nightFishAtNight()
  local function share(hour)
    local list, total = species.candidates({ kind = 'lake', depth = 5, hour = hour })
    for _, c in ipairs(list) do if c[1].id == 'zander' then return c[2] / total end end
    return 0
  end
  assert(share(1) > 3 * share(13), 'zander should bite far more at night')
end

function T.weightsWithinRange()
  local rand = h.rng(7)
  local sum, n = 0, 0
  for _ = 1, 2000 do
    local f = species.pick({ kind = 'lake', depth = 5, hour = 12 }, rand)
    local s = species.byId[f.id]
    assert(f.kg >= s.kg[1] - 1e-3 and f.kg <= s.kg[3] + 1e-3, f.id .. ' weighs ' .. f.kg)
    if f.id == 'perch' then sum, n = sum + f.kg, n + 1 end
  end
  assert(n > 50, 'perch drawn ' .. n .. ' times')
  -- most fish near the typical weight: the mean well under the midpoint of the range
  assert(sum / n < 0.6, 'perch mean ' .. sum / n)
end

function T.triangularEnds()
  h.near(species.triangular(1, 2, 4, 0), 1, 1e-9, 'u = 0')
  h.near(species.triangular(1, 2, 4, 1), 4, 1e-9, 'u = 1')
  h.near(species.triangular(1, 2, 4, 1 / 3), 2, 1e-9, 'the mode')
end

function T.twilightBitesSooner()
  local dawn = species.activity({ hour = 6, depth = 3 })
  local noon = species.activity({ hour = 13, depth = 3 })
  assert(dawn > 1.5 * noon, 'dawn ' .. dawn .. ' noon ' .. noon)
  assert(species.activity({ hour = 13, depth = 3, rain = 1 }) > noon, 'rain helps')
end

function T.biteWaitBounded()
  local rand = h.rng(3)
  local lo, hi, sum = 1e9, 0, 0
  for _ = 1, 4000 do
    local w = species.biteWait({ hour = 13, depth = 3 }, 9, rand)
    lo, hi, sum = math.min(lo, w), math.max(hi, w), sum + w
  end
  assert(lo >= species.MIN_WAIT and hi <= species.MAX_WAIT, 'waits from ' .. lo .. ' to ' .. hi)
  local mean = sum / 4000
  assert(mean > 5 and mean < 14, 'mean wait ' .. mean)
end

function T.baitChangesWhatBites()
  local gear = require('beamngFishing/gear')
  local function share(baitId, id)
    local list, total = species.candidates({ kind = 'lake', depth = 5, hour = 12, bait = gear.bait(baitId) })
    for _, c in ipairs(list) do if c[1].id == id then return c[2] / total end end
    return 0
  end
  assert(share('bread', 'carp') > 2 * share('worm', 'carp'), 'carp like bread')
  assert(share('spinner', 'pike') > 3 * share('bread', 'pike'), 'pike take a spinner')
end

function T.valuesAndTiers()
  local carp = species.byId.carp
  h.eq(species.value(carp, 4), 28, 'carp 4 kg')
  h.eq(species.value(carp, 0.1), carp.minPrice, 'never less than the least')
  h.eq(species.value(carp, 4, true), 70, 'golden: 2.5 times')
  h.eq(species.tier(species.byId.roach), 'common')
  h.eq(species.tier(species.byId.wels), 'legendary')
  h.eq(species.tier(species.byId.boot), 'junk')
  h.near(species.lengthOf(carp, carp.kg[2]), carp.len, 1e-9, 'typical length')
  assert(species.lengthOf(carp, carp.kg[2] * 8) > carp.len * 1.9, 'eight times heavier: twice as long')
end

function T.goldenIsRare()
  local rand = h.rng(9)
  local gold = 0
  for _ = 1, 5000 do if species.pick({ kind = 'sea', depth = 5, hour = 12 }, rand).gold then gold = gold + 1 end end
  assert(gold > 50 and gold < 300, gold .. ' golden in 5000')
end

return T
