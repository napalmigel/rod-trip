-- forage.lua: where a bank is, what a dig turns up, a dug spot giving out and coming back, a minnow trap filling.
local forage = require('beamngFishing/forage')
local h = require('helpers')
local T = {}

-- a lake for y >= 10 (its surface at z 0, deep enough), dry land before it
local function probe(x, y)
  if y >= 10 then return { x = x, y = y, z = 0, kind = 'lake', depth = 3 } end
  return nil, 'land'
end

function T.bankIsTheGroundByTheWater()
  h.eq(forage.isBank(0, 9.2, 0.3, probe), true, '0.8 m from the water')
  h.eq(forage.isBank(0, 10 - forage.DIG_BANK_M + 0.05, 0.3, probe), true, 'just within reach of it')
  h.eq(forage.isBank(0, 7, 0.3, probe), false, '3 m back from it')
  h.eq(forage.isBank(0, 11, -0.5, probe), false, 'in the water itself')
  h.eq(forage.isBank(0, 9.5, 5, probe), false, 'a cliff over it')
end

function T.digYield()
  local rand = h.rng(3)
  local lo, hi = math.huge, 0
  for _ = 1, 400 do
    local n = forage.digYield({ rain = 0, part = 'day' }, rand)
    lo, hi = math.min(lo, n), math.max(hi, n)
  end
  h.eq(lo, forage.DIG_WORMS[1], 'fewest')
  h.eq(hi, forage.DIG_WORMS[2], 'most')
  local dry = forage.digYield({ rain = 0, part = 'day' }, function() return 0 end)
  h.eq(forage.digYield({ rain = 0.8, part = 'day' }, function() return 0 end), dry + forage.DIG_RAIN_BONUS, 'rain')
  h.eq(forage.digYield({ rain = 0, part = 'night' }, function() return 0 end), dry + forage.DIG_NIGHT_BONUS, 'night')
end

function T.aDugSpotGivesOutForAWhile()
  local spots = {}
  h.eq(forage.spotFree(spots, 0, 0, 100), true, 'nothing dug')
  forage.addSpot(spots, 0, 0, 100)
  local ok, wait = forage.spotFree(spots, 1, 1, 160)
  h.eq(ok, false, 'dug out round it')
  h.near(wait, forage.DIG_COOLDOWN_S - 60, 1e-9, 'how long')
  h.eq(forage.spotFree(spots, forage.DIG_SPOT_M + 0.5, 0, 160), true, 'a few metres along')
  h.eq(forage.spotFree(spots, 0, 0, 100 + forage.DIG_COOLDOWN_S + 1), true, 'worms again later')
  forage.addSpot(spots, 20, 0, 100 + forage.DIG_COOLDOWN_S + 1)
  h.eq(#spots, 1, 'the old one forgotten')
end

function T.sticksAndWormsApart()
  local spots = {}
  forage.addSpot(spots, 0, 0, 100, 'sticks')
  h.eq(forage.spotFree(spots, 0, 0, 160), true, 'worms still there')
  local ok, wait = forage.spotFree(spots, 1, 1, 160, 'sticks')
  h.eq(ok, false, 'cleared of sticks')
  h.near(wait, forage.STICKS_COOLDOWN_S - 60, 1e-9, 'how long')
  forage.addSpot(spots, 9, 0, 100 + forage.DIG_COOLDOWN_S + 1)
  h.eq(#spots, 2, 'kept as long as its kind takes')
end

function T.trapFills()
  local trap = {}
  local half = function() return 0.5 end
  local added = forage.trapStep(trap, forage.TRAP_MEAN_S * 3, { kind = 'lake', part = 'day' }, half)
  h.eq(added, 3, 'about one a mean wait')
  h.eq(trap.minnows, 3, 'in it')
  forage.trapStep(trap, forage.TRAP_MEAN_S * 100, { kind = 'lake' }, function() return 0.5 end)
  h.eq(trap.minnows, forage.TRAP_MAX, 'full')
  h.eq(forage.trapStep(trap, 1000, { kind = 'lake' }, function() return 0.5 end), 0, 'no more when full')
  h.eq(forage.empty(trap), forage.TRAP_MAX, 'taken out')
  h.eq(trap.minnows, 0, 'empty')
  assert(forage.trapRate({ kind = 'sea' }) < forage.trapRate({ kind = 'lake' }), 'fewer in the sea')
  assert(forage.trapRate({ kind = 'river', part = 'twilight' }) > forage.trapRate({ kind = 'river' }), 'more at dusk')
end

-- (game time: one long step the same as many short ones, the same random draws in the same order)
function T.trapLongStepSameAsShort()
  local a, b = {}, {}
  local ra, rb = h.rng(7), h.rng(7)
  forage.trapStep(a, 900, { kind = 'river' }, ra)
  for _ = 1, 900 do forage.trapStep(b, 1, { kind = 'river' }, rb) end
  h.eq(a.minnows, b.minnows, 'the same minnows')
  assert(a.minnows > 0 and a.minnows < forage.TRAP_MAX, 'some, not full: ' .. a.minnows)
end

function T.notUnderEveryTree()
  local n = 0
  for x = 1, 60 do for y = 1, 60 do if forage.dropsSticks(x * 3.7, y * 4.1) then n = n + 1 end end end
  h.near(n / 3600, forage.STICKS_SHARE, 0.03, 'their share')
  h.eq(forage.dropsSticks(12.2, 8.1), forage.dropsSticks(12.2, 8.1), 'the same tree, the same answer')
end

return T
