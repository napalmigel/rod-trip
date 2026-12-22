-- Where a thing of yours is, in words: how far and which way from you ("Your cooler is 230 m away, to the
-- north-east"), and when the tackle box offers to fetch the cooler you left behind. core.lua's bringCooler and
-- recoverCooler use it. The game's axes: +x east, +y north (BeamNG.Earth's frame too, to well within a compass point).
-- Pure (tests/test_balance.lua).
local M = {}

M.HERE_M = 5                -- m: nearer than this, it's "right here"
M.RECOVER_M = 150           -- m: farther than this, the tackle box offers to bring the cooler back to your feet
M.RECOVER_PRICE = 25        -- $ that costs (as career mode charges for a tow): walking back to it is free
M.POINTS = { 'north', 'north-east', 'east', 'south-east', 'south', 'south-west', 'west', 'north-west' }

-- The compass point (of 8) of the way dx (east), dy (north).
function M.compass(dx, dy)
  local bearing = math.atan2(dx, dy)                   -- (clockwise from north)
  return M.POINTS[math.floor(bearing / (math.pi / 4) + 0.5) % 8 + 1]
end

-- A distance as the player reads it: '45 m', '230 m', '1.2 km'; imperial: '150 ft', '0.4 mi'.
function M.distText(m, imperial)
  m = math.max(0, tonumber(m) or 0)
  if imperial then
    local ft = m * 3.28084
    if ft < 528 then return string.format('%d ft', math.floor(ft / 10 + 0.5) * 10) end   -- (under 0.1 mi)
    return string.format('%.1f mi', ft / 5280)
  end
  if m >= 9950 then return string.format('%d km', math.floor(m / 1000 + 0.5)) end
  if m >= 995 then return string.format('%.1f km', m / 1000) end
  if m >= 100 then return string.format('%d m', math.floor(m / 10 + 0.5) * 10) end
  return string.format('%d m', math.floor(m + 0.5))
end

-- "<what> is 230 m away, to the north-east", or "<what> is right here"; dx, dy: the way from you to it (m).
function M.where(what, dx, dy, imperial)
  local d = math.sqrt(dx * dx + dy * dy)
  if d < M.HERE_M then return what .. ' is right here' end
  return string.format('%s is %s away, to the %s', what, M.distText(d, imperial), M.compass(dx, dy))
end

-- Can the cooler, dist m away, be fetched for money? true, or false and why.
function M.canRecover(dist, money)
  if (tonumber(dist) or 0) <= M.RECOVER_M then return false, 'Your cooler is close: walk over to it' end
  if (tonumber(money) or 0) < M.RECOVER_PRICE then return false, 'Not enough money' end
  return true
end

return M
