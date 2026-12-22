local fight = require('beamngFishing/fight')
local h = require('helpers')
local T = {}

local DT = 1 / 30

-- Play a fight to its end with a strategy(f) -> reeling; returns the result and the seconds it took.
local function play(fish, dist, strategy, seed, opts)
  local rand = h.rng(seed or 1)
  local f = fight.new(fish, dist, rand, opts)
  for _ = 1, 30 * 600 do
    local r = fight.step(f, DT, strategy(f), rand)
    if r then return r, f.t end
  end
  return 'timeout', f.t
end

-- Reel while the fish rests, let it run.
local function smart(f) return not f.running and f.tension < 0.75 end
local function always() return true end
local function never() return false end

local roach = { id = 'roach', kg = 0.25, power = 0.8 }
local carp = { id = 'carp', kg = 5, power = 1.3 }
local wels = { id = 'wels', kg = 30, power = 1.2 }

function T.smallFishLandsByJustReeling()
  local r, t = play(roach, 20, always)
  h.eq(r, 'landed', 'roach')
  assert(t < 30, 'a roach took ' .. t .. ' s')
end

function T.bigFishSnapsWhenCrankedThroughItsRuns()
  local snapped = 0
  for seed = 1, 10 do if play(carp, 25, always, seed) == 'snapped' then snapped = snapped + 1 end end
  assert(snapped >= 8, 'snapped ' .. snapped .. ' of 10')
end

function T.bigFishLandsWhenPlayedWell()
  local landed = 0
  for seed = 1, 10 do if play(carp, 25, smart, seed) == 'landed' then landed = landed + 1 end end
  assert(landed >= 8, 'landed ' .. landed .. ' of 10')
end

function T.slackLineLosesTheFish()
  local r = play(roach, 20, never)
  h.eq(r, 'escaped', 'never reeling a roach')
end

function T.allLineOutBreaksIt()
  local r = play({ id = 'wels', kg = 60, power = 1.2 }, 30, never)
  assert(r == 'spooled' or r == 'escaped', 'a 60 kg wels left alone: ' .. r)
end

function T.junkIsDeadWeight()
  local r, t = play({ id = 'tyre', kg = 9, power = 0.25, junk = true }, 20, always)
  h.eq(r, 'landed', 'a tyre comes in')
  local r2 = play({ id = 'boot', kg = 0.7, power = 0.3, junk = true }, 20, never)
  h.eq(r2, 'timeout', 'and never gets away on its own')
end

-- The deep sea rod lands a 30 kg wels whatever its drag; the starter only with the drag just right (loose, the fish
-- strips its short spool; tight, the light line goes).
function T.aBigCatfishNeedsABigRod()
  local landedStarter, landedDeep = 0, 0
  for _, drag in ipairs({ 0.4, 0.6, 0.8, 0.9, 0.95 }) do
    for seed = 1, 10 do
      if play(wels, 25, smart, seed, { strength = 1.0, reelSpeed = 2.2, lineMax = 50, drag = drag }) == 'landed' then
        landedStarter = landedStarter + 1
      end
      if play(wels, 25, smart, seed, { strength = 2.1, reelSpeed = 2.5, lineMax = 150, drag = drag }) == 'landed' then
        landedDeep = landedDeep + 1
      end
    end
  end
  assert(landedDeep >= 45, 'deep sea rod landed ' .. landedDeep .. ' of 50')
  assert(landedStarter <= 30, 'starter landed ' .. landedStarter .. ' of 50')
end

function T.jumpersJump()
  local rand = h.rng(2)
  local jumps = 0
  for _ = 1, 40 do
    local f = fight.new({ id = 'salmon', kg = 5, power = 1.8, jumps = true }, 25, rand)
    for _ = 1, 30 * 20 do
      fight.step(f, DT, false, rand)
      for _, e in ipairs(fight.takeEvents(f)) do if e == 'jump' then jumps = jumps + 1 end end
      if f.result then break end
    end
  end
  assert(jumps > 10, jumps .. ' jumps')
end

function T.tensionStaysInRange()
  local rand = h.rng(5)
  local f = fight.new(carp, 25, rand)
  for i = 1, 30 * 20 do
    fight.step(f, DT, i % 60 < 30, rand)
    assert(f.tension >= 0 and f.tension < 3, 'tension ' .. f.tension)
    if f.result then break end
  end
end

return T
