-- The market's balance: a live fish fetches more, golden ones less than before, trophies (the heaviest of a species)
-- double; the journal counts trophies; where the cooler is, in words, and when it can be fetched (locate.lua).
local species = require('beamngFishing/species')
local fresh = require('beamngFishing/freshness')
local profile = require('beamngFishing/profile')
local locate = require('beamngFishing/locate')
local h = require('helpers')
local T = {}

function T.aLiveFishPaysMore()
  local c = fresh.start({ id = 'perch', kg = 0.7, value = 10 })
  local grade, share = fresh.grade(c)
  h.eq(grade, 'Alive', 'just caught')
  h.eq(share, fresh.ALIVE_SHARE, 'a live one')
  h.eq(fresh.price(c), 13, 'a quarter more (12.5, rounded)')
  fresh.age(c, fresh.lifetime(0.7) + 1, 20)
  h.eq(fresh.grade(c), 'Fresh', 'dead now')
  h.eq(fresh.price(c), 10, 'the plain price')
end

function T.goldenAndTrophyValues()
  local carp = species.byId.carp
  h.eq(species.value(carp, 4), 28, 'carp 4 kg')
  h.eq(species.value(carp, 4, true), 70, 'golden: 2.5 times')
  h.eq(species.value(carp, 21), 147, 'heavy, but no trophy')
  h.eq(species.value(carp, 22), 308, 'a trophy: twice')
  h.eq(species.value(carp, 22, true), 770, 'a golden trophy: both')
end

function T.trophyWeights()
  for _, s in ipairs(species.LIST) do
    if s.junk then
      h.eq(species.trophyKg(s), nil, s.id .. ': junk has no trophy weight')
      h.eq(species.isTrophy(s, s.kg[3]), false, s.id .. ': junk is never a trophy')
    else
      local t = species.trophyKg(s)
      assert(t > s.kg[2] and t < s.kg[3], s.id .. ': trophy from ' .. t)
      h.eq(species.isTrophy(s, s.kg[3]), true, s.id .. ': the heaviest')
      h.eq(species.isTrophy(s, t), true, s.id .. ': the trophy weight itself, as the journal shows it')
      h.eq(species.isTrophy(s, s.kg[2]), false, s.id .. ': a typical one')
    end
  end
  h.near(species.trophyKg(species.byId.carp), 21.3, 1e-9, 'carp: 3 figures, rounded up')
  h.near(species.trophyKg(species.byId.roach), 1.03, 1e-9, 'roach: 1.0237 kg, rounded up')
end

-- About 1 catch in 230 of a species is a trophy (the top 5 % of its range in the log space the weights are drawn in).
function T.trophiesAreRare()
  local rand = h.rng(11)
  local n, trophies = 0, 0
  for _, kind in ipairs({ 'lake', 'sea', 'river' }) do
    for _ = 1, 10000 do
      local f = species.pick({ kind = kind, depth = 5, hour = 12 }, rand)
      local s = species.byId[f.id]
      h.eq(f.trophy, species.isTrophy(s, f.kg), f.id .. ' marked as its weight says')
      if f.junk then h.eq(f.trophy, false, 'junk is never a trophy') end
      if not f.junk then n = n + 1 end
      if f.trophy then trophies = trophies + 1 end
    end
  end
  local share = trophies / n
  assert(share > 0.002 and share < 0.008, string.format('%.2f %% trophies', share * 100))
end

function T.theJournalCountsTrophies()
  local p = profile.normalize({ totals = { fish = 2 } })            -- (an old save: no trophies yet)
  h.eq(p.totals.trophy, 0, 'old saves start at none')
  profile.recordCatch(p, { id = 'carp', kg = 22, value = 308, trophy = true, time = 0 })
  profile.recordCatch(p, { id = 'carp', kg = 4, value = 28, time = 0 })
  profile.recordCatch(p, { id = 'boot', kg = 1.2, value = 1, junk = true, trophy = true, time = 0 })
  h.eq(p.journal.carp.trophies, 1, 'one carp trophy')
  h.eq(p.journal.boot.trophies, nil, 'junk is never one')
  h.eq(p.totals.trophy, 1, 'counted once')
end

function T.compassPoints()
  h.eq(locate.compass(0, 10), 'north', 'north')
  h.eq(locate.compass(7, 7), 'north-east', 'north-east')
  h.eq(locate.compass(10, 1), 'east', 'east')
  h.eq(locate.compass(5, -5), 'south-east', 'south-east')
  h.eq(locate.compass(0.5, -10), 'south', 'south')
  h.eq(locate.compass(-6, -6), 'south-west', 'south-west')
  h.eq(locate.compass(-10, 2), 'west', 'west')
  h.eq(locate.compass(-4, 9), 'north-west', 'north-west (24 deg west of north)')
  h.eq(locate.compass(-3, 9), 'north', 'north (18 deg west of north)')
end

function T.distancesInWords()
  h.eq(locate.distText(45.4), '45 m', 'short')
  h.eq(locate.distText(233), '230 m', 'to 10 m over 100 m')
  h.eq(locate.distText(1234), '1.2 km', 'km')
  h.eq(locate.distText(15400), '15 km', 'far')
  h.eq(locate.distText(100, true), '330 ft', 'imperial: feet')
  h.eq(locate.distText(1000, true), '0.6 mi', 'imperial: miles')
  h.eq(locate.where('Your cooler', 162.6, 162.6), 'Your cooler is 230 m away, to the north-east', 'the sentence')
  h.eq(locate.where('Your cooler', 1, -2), 'Your cooler is right here', 'at your feet')
end

function T.recoveryOnlyWhenFar()
  h.eq(locate.canRecover(100, 1000), false, 'near: walk over')
  h.eq(locate.canRecover(locate.RECOVER_M + 1, locate.RECOVER_PRICE - 1), false, 'too dear')
  h.eq(select(2, locate.canRecover(400, 0)), 'Not enough money', 'why')
  h.eq(locate.canRecover(locate.RECOVER_M + 1, locate.RECOVER_PRICE), true, 'far, and the money for it')
end

return T
