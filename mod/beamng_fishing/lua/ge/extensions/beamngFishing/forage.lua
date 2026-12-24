-- Finding your own: digging for worms in the soft ground of a bank, sticks for a fire gathered under trees, and a minnow
-- trap left in the water that fills with live bait (gear.lua's 'minnow') as time goes by. Where the bank is, how many worms
-- a dig turns up, how a dug or cleared spot gives out for a while, how fast a trap fills. Pure: the water is asked of through a probe passed in, the
-- random source too (tests/test_forage.lua); core.lua does the looking, the digging and the trap's clock.
local M = {}

-- digging
M.DIG_S = 3.5               -- s of digging with your hands for a handful of worms (hold the left mouse)
M.DIG_RAY_M = 3.0           -- m along the view the ground can be dug at
M.DIG_REACH_M = 2.0         -- m from your feet, at most
M.DIG_BANK_M = 1.5          -- m: soft ground this close to fishable water is a bank (worms in it)
M.DIG_BANK_RISE_M = 1.5     -- m: no higher over the water than this (a cliff's top is no bank)
M.DIG_SPOT_M = 3.0          -- m round a dug spot that gives no more worms for a while
M.DIG_COOLDOWN_S = 900      -- s (game time) before a dug-out spot has worms again
M.DIG_WORMS = { 1, 3 }      -- worms a dig turns up (fewest, most), plus:
M.DIG_RAIN_BONUS = 1        -- in the rain (they come up), and
M.DIG_NIGHT_BONUS = 1       -- at night (night crawlers)
M.DIG_RAIN = 0.3            -- rain (0..1) that counts as rain
M.DIG_STEP_S = 0.45         -- s between the scrapes you hear (and the dirt thrown up)

-- sticks for the fire, gathered under trees
M.STICKS_S = 4.5            -- s for a bundle of them (hold the left mouse)
M.STICKS_TREE_M = 1.0       -- m: no further from the foot of a tree than this
M.STICKS_TALL_M = 3.5       -- m: how tall that has to be (a bush drops none)
M.STICKS_SHARE = 0.25       -- ... and only under this share of them: a find, not a prompt wherever you look (Utah: 70 % of the ground had it)
M.STICKS_SPOT_M = 5         -- m round a spot cleared of them ...
M.STICKS_COOLDOWN_S = 1500  -- ... for so long (s, game time)

-- the minnow trap
M.TRAP_SETTLE_S = 5         -- s in the water before it starts to fish
M.TRAP_MEAN_S = 150         -- s for a minnow to find its way in, on average (fresh water, by day)
M.TRAP_MAX = 8              -- minnows a trap holds
M.TRAP_SEA = 0.4            -- in the sea: fewer small fish come in
M.TRAP_TWILIGHT = 1.5       -- at dawn and dusk: more
M.TRAP_NIGHT = 0.6

------------------------------------------------------------------------------------------
-- digging

-- How many worms a dig turns up. ctx: { rain (0..1), part ('day' | 'twilight' | 'night') }.
function M.digYield(ctx, rand)
  local lo, hi = M.DIG_WORMS[1], M.DIG_WORMS[2]
  local n = lo + math.floor(rand() * (hi - lo + 1))
  if (tonumber(ctx and ctx.rain) or 0) >= M.DIG_RAIN then n = n + M.DIG_RAIN_BONUS end
  if ctx and ctx.part == 'night' then n = n + M.DIG_NIGHT_BONUS end
  return math.min(n, hi + M.DIG_RAIN_BONUS + M.DIG_NIGHT_BONUS)
end

-- Is the ground at x, y, z a bank: dry (or barely wet) itself, with fishable water within DIG_BANK_M, not far below?
-- probe(x, y): the water there ({ z, ... }) or nil, and why ('land', 'shallow': core.lua's probe).
function M.isBank(x, y, z, probe)
  local here, why = probe(x, y)
  if here then return false end                         -- (in the water: no digging there)
  if why ~= 'land' and why ~= 'shallow' then return false end
  for _, r in ipairs({ 0.5, 1.0, M.DIG_BANK_M }) do
    for k = 0, 7 do
      local a = k * math.pi / 4 + r                     -- (each ring turned a little: no blind directions)
      local w = probe(x + math.cos(a) * r, y + math.sin(a) * r)
      if w and z - w.z <= M.DIG_BANK_RISE_M then return true end
    end
  end
  return false
end

local function cooldown(kind) return kind == 'sticks' and M.STICKS_COOLDOWN_S or M.DIG_COOLDOWN_S end

-- Can x, y be dug now (now: game time, s)? true, or false and the seconds until it can. kind: 'sticks' (gathered there), nil:
-- worms.
function M.spotFree(spots, x, y, now, kind)
  local wait, r = 0, kind == 'sticks' and M.STICKS_SPOT_M or M.DIG_SPOT_M
  for _, s in ipairs(spots) do
    local left = s.t + cooldown(s.kind) - now
    if s.kind == kind and left > 0 and (s.x - x) ^ 2 + (s.y - y) ^ 2 < r ^ 2 then wait = math.max(wait, left) end
  end
  if wait > 0 then return false, wait end
  return true
end

-- A spot dug out at now (and the ones that have recovered forgotten). Returns the spot.
function M.addSpot(spots, x, y, now, kind)
  for i = #spots, 1, -1 do
    if now - spots[i].t >= cooldown(spots[i].kind) then table.remove(spots, i) end
  end
  local s = { x = x, y = y, t = now, kind = kind }
  spots[#spots + 1] = s
  return s
end

------------------------------------------------------------------------------------------
-- the minnow trap

-- How fast minnows come in (times the mean rate). ctx: { kind ('sea' | 'lake' | 'river'), part }.
function M.trapRate(ctx)
  local r = 1
  if ctx and ctx.kind == 'sea' then r = r * M.TRAP_SEA end
  if ctx and ctx.part == 'twilight' then r = r * M.TRAP_TWILIGHT
  elseif ctx and ctx.part == 'night' then r = r * M.TRAP_NIGHT end
  return r
end

-- dt s of a trap in the water (trap: its record: minnows, fill: progress to the next one, need: how much the next one
-- takes): the minnows that came in. The same total for one long step as for many short ones.
function M.trapStep(trap, dt, ctx, rand)
  trap.minnows = math.max(0, math.floor(tonumber(trap.minnows) or 0))
  if trap.minnows >= M.TRAP_MAX or dt <= 0 then return 0 end
  trap.fill = (tonumber(trap.fill) or 0) + dt * M.trapRate(ctx) / M.TRAP_MEAN_S
  trap.need = tonumber(trap.need) or (0.5 + rand())
  local added = 0
  while trap.fill >= trap.need and trap.minnows < M.TRAP_MAX do
    trap.fill = trap.fill - trap.need
    trap.need = 0.5 + rand()                            -- (each one comes in its own time: 0.5 .. 1.5 of the mean)
    trap.minnows = trap.minnows + 1
    added = added + 1
  end
  if trap.minnows >= M.TRAP_MAX then trap.fill = 0 end
  return added
end

-- The minnows taken out of the trap by hand: how many.
function M.empty(trap)
  local n = math.max(0, math.floor(tonumber(trap.minnows) or 0))
  trap.minnows = 0
  return n
end

-- Has the tree standing at x, y dropped sticks? (always the same answer for the same tree)
function M.dropsSticks(x, y)
  local h = math.sin(math.floor(x * 2 + 0.5) * 12.9898 + math.floor(y * 2 + 0.5) * 78.233) * 43758.5453
  return h - math.floor(h) < M.STICKS_SHARE
end

return M
