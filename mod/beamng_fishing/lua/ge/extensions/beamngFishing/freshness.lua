-- A catch out of the water: alive a while (weaker as it goes), then dead and spoiling, faster the warmer it is. On the
-- catch record c: c.alive (s it still has to live), c.fresh (1 just died .. 0 spoiled). Time only passes in the game.
-- Pure (tests/test_freshness.lua).
local M = {}

M.ALIVE_S = { 120, 360 }    -- s a fish lives out of the water: small .. big (by weight, up to 10 kg)
M.SHELF_S = 3600            -- s a dead fish keeps at 20 °C (fresh 1 -> 0)
M.Q10 = 3                   -- every 10 °C cooler: this many times longer (fish spoil about so)
M.FREEZE_C = -2             -- at or under it (a freezer): no spoiling at all
M.AIR_C = 18                -- the air's temperature when the game can't tell
-- grades by freshness (over this much: this grade, the price paid as this share)
M.GRADES = { { 0.6, 'Fresh', 1.0 }, { 0.3, 'Good', 0.85 }, { 0.1, 'Stale', 0.5 }, { -1, 'Spoiled', 0.1 } }
M.ALIVE_SHARE = 1.25        -- the price share of a fish still alive: a live one fetches more at the market

function M.lifetime(kg)
  return M.ALIVE_S[1] + (M.ALIVE_S[2] - M.ALIVE_S[1]) * math.min(1, math.max(0, tonumber(kg) or 0.5) / 10)
end

-- A fresh catch: alive, its whole life ahead of it out of the water. Older records (none of it): dead, fresh.
function M.start(c)
  c.alive = c.alive or M.lifetime(c.kg)
  c.fresh = c.fresh or 1
  return c
end

function M.normalize(c)
  c.alive = tonumber(c.alive) or 0
  c.fresh = math.max(0, math.min(1, tonumber(c.fresh) or 1))
  return c
end

-- How fast a dead fish spoils at temp (°C): freshness lost a second.
function M.rate(temp)
  temp = tonumber(temp) or M.AIR_C
  if temp <= M.FREEZE_C then return 0 end
  return M.Q10 ^ ((temp - 20) / 10) / M.SHELF_S
end

-- dt seconds pass for a catch kept at temp: it lives on, or (dead) spoils. Junk doesn't.
function M.age(c, dt, temp)
  if c.junk or dt <= 0 then return end
  if (c.alive or 0) > 0 then                           -- (the rest of the time, once it died, it spoils)
    local lived = math.min(c.alive, dt)
    c.alive, dt = c.alive - lived, dt - lived
    if dt <= 0 then return end
  end
  c.fresh = math.max(0, (c.fresh or 1) - dt * M.rate(temp))
end

-- How hard it still fights: 1 just caught .. 0.25 nearly gone; 0 dead.
function M.vigour(c)
  if c.junk or (c.alive or 0) <= 0 then return 0 end
  return 0.25 + 0.75 * math.min(1, c.alive / M.lifetime(c.kg))
end

-- Its grade (nil for junk) and the share of its price it still fetches.
function M.grade(c)
  if c.junk then return nil, 1 end
  if (c.alive or 0) > 0 then return 'Alive', M.ALIVE_SHARE end
  local f = c.fresh or 1
  for _, g in ipairs(M.GRADES) do
    if f > g[1] then return g[2], g[3] end
  end
end

function M.price(c)
  local _, share = M.grade(c)
  return math.floor((tonumber(c.value) or 0) * share + 0.5)
end

return M
