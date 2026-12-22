-- How the place and the conditions tilt the fishing, on top of species.lua's water, depth, hour and bait: the climate
-- (cold water favours trout, salmon and cod, warm water carp, wels and mullet: from the latitude and the air's
-- temperature, BeamNG.Earth's), how good the water is where the float lies (scout.lua reads it: a deeper pocket, near
-- the bank or structure) and light on the water at night (lights.lua: night fish come to it). Pure: species.lua
-- applies it (tests/test_habitat.lua). Unknown conditions (a stock map: no latitude, no real temperature) are neutral.
local M = {}

-- the climate bands: which fish like it cold, which warm
M.COLD = { rtrout = true, btrout = true, salmon = true, grayling = true, cod = true, pollock = true }
M.WARM = { carp = true, wels = true, bream_s = true, mullet = true, tench = true }
M.COLD_C = 12           -- °C of air: colder than this the cold-water fish start to take over ...
M.WARM_C = 22           -- ... warmer than this the warm-water ones
M.BAND_C = 8            -- °C past either edge to the band's fullest (4 °C: all cold; 30 °C: all warm)
M.COLD_LAT = 50         -- ° of latitude (either hemisphere): north of this the water runs cold (Hamburg, Calgary) ...
M.WARM_LAT = 38         -- ... south of this warm (Sicily, Lisbon, San Francisco)
M.BAND_LAT = 14         -- ° past either edge to the band's fullest (64°: Iceland; 24°: the Red Sea)
M.TEMP_SHARE = 0.6      -- of the climate's say, the air today; the rest is the latitude (the climate over a year)
M.FAVOUR = 1.5          -- in its band at its fullest a species bites up to 1 + FAVOUR times as often ...
M.SHUN = 0.6            -- ... and out of it as little as 1 - SHUN times

-- the water read where the float lies (ctx.quality 0..1, scout.quality): bites come slower in the poorest water and
-- faster in the best (1: the water unread)
M.SPOT_MIN, M.SPOT_MAX = 0.75, 1.5

-- light on the water by night (ctx.light 0..1, lights.at)
M.LIGHT_NIGHT = 2.0     -- night fish under full light: up to 1 + LIGHT_NIGHT times as likely to be the one that bites
M.LIGHT_ACTIVITY = 0.6  -- and every bite comes up to 1 + LIGHT_ACTIVITY times sooner

local function clamp(x, a, b) return math.max(a, math.min(b, x)) end

-- How cold (-1) or warm (1) the band is from the air (°C), or nil when unknown.
function M.tempScore(tempC)
  local t = tonumber(tempC)
  if not t then return nil end
  if t < M.COLD_C then return -clamp((M.COLD_C - t) / M.BAND_C, 0, 1) end
  if t > M.WARM_C then return clamp((t - M.WARM_C) / M.BAND_C, 0, 1) end
  return 0
end

-- The same from the latitude (°), or nil when unknown.
function M.latScore(lat)
  local a = tonumber(lat)
  if not a then return nil end
  a = math.abs(a)
  if a > M.COLD_LAT then return -clamp((a - M.COLD_LAT) / M.BAND_LAT, 0, 1) end
  if a < M.WARM_LAT then return clamp((M.WARM_LAT - a) / M.BAND_LAT, 0, 1) end
  return 0
end

-- The climate here: -1 (cold water) .. 1 (warm), 0 when neither is known. ctx: { lat, tempC }.
function M.climate(ctx)
  local t, l = M.tempScore(ctx.tempC), M.latScore(ctx.lat)
  if t and l then return M.TEMP_SHARE * t + (1 - M.TEMP_SHARE) * l end
  return t or l or 0
end

-- A species' weight multiplier for the conditions (part: species.dayPart of the hour).
function M.weight(s, ctx, part)
  local w = 1
  local c = M.climate(ctx)
  local cold, warm = math.max(0, -c), math.max(0, c)
  if M.COLD[s.id] then w = w * (1 + M.FAVOUR * cold) * (1 - M.SHUN * warm)
  elseif M.WARM[s.id] then w = w * (1 + M.FAVOUR * warm) * (1 - M.SHUN * cold) end
  if part == 'night' and s.hours == 'night' then
    w = w * (1 + M.LIGHT_NIGHT * clamp(tonumber(ctx.light) or 0, 0, 1))
  end
  return w
end

-- How much keener the fish are for the conditions (species.activity multiplies by it).
function M.activity(ctx, part)
  local a = 1
  local q = tonumber(ctx.quality)
  if q then a = a * (M.SPOT_MIN + (M.SPOT_MAX - M.SPOT_MIN) * clamp(q, 0, 1)) end
  if part == 'night' then a = a * (1 + M.LIGHT_ACTIVITY * clamp(tonumber(ctx.light) or 0, 0, 1)) end
  return a
end

return M
