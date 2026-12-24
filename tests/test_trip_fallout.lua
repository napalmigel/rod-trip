-- The dust round a burst battery pack: spots, not a disc; clean ways through it; thick in ditches and hollows and under eaves, thin on a rise, none on a road or indoors;
-- the same for a seed.
require('stubs')
local fallout = require('beamngFishing/trip/fallout')
local h = require('helpers')
local T = {}

local function flat() return 0 end
-- The map of a trace on a ground: look as fallout.survey asks it.
local function map(id, look)
  local f = fallout.lay(7, id, 100, 50, 0)
  local m = fallout.begin(f)
  local n = 0
  while not fallout.survey(m, look or flat, 200) do n = n + 1 assert(n < 100) end
  return fallout.paint(m), f
end
-- Its points in the trace: fn(s, t, k).
local function each(m, f, fn)
  for s = -fallout.BACK, f.long, 1 do
    for t = -fallout.WIDE[2], fallout.WIDE[2], 1 do
      if math.abs(t) <= fallout.wide(f, s) then local x, y = fallout.toWorld(f, s, t) fn(s, t, fallout.at(m, x, y), x, y) end
    end
  end
end
local function mean(id, look, pick)
  local sum, n = 0, 0
  for i = 1, 12 do
    local m, f = map(id .. i, function(x, y, z) return look(fallout.toTrace(fallout.lay(7, id .. i, 100, 50, 0), x, y)) end)
    each(m, f, function(s, t, k) if pick(s, t) then sum, n = sum + k, n + 1 end end)
  end
  return sum / n
end

function T.thereAndBackAgain()
  local f = fallout.lay(7, 'a', 100, 50, 0)
  local s, t = fallout.toTrace(f, fallout.toWorld(f, 12, -5))
  assert(math.abs(s - 12) < 1e-9 and math.abs(t + 5) < 1e-9)
  assert(f.long >= fallout.LONG[1] and f.long <= fallout.LONG[2])
end

-- (it was a disc of 34 to 50 m round, 3 600 to 7 900 m2, all of it bad)
function T.spotsAndNoDisc()
  local bad, very, all, unlike, pairs_, area = 0, 0, 0, 0, 0, 0
  for i = 1, 30 do
    local m, f = map('p' .. i)
    local here = 0
    each(m, f, function(s, t, k, x, y)
      all = all + 1
      if k > 0.1 then bad, here = bad + 1, here + 1 end
      if k > 0.5 then very = very + 1 end
      if k > 0.25 then                                   -- (four metres from a bad one: is it as bad?)
        pairs_ = pairs_ + 1
        local x2, y2 = fallout.toWorld(f, s + 4, t)
        if fallout.at(m, x2, y2) < 0.5 * k then unlike = unlike + 1 end
      end
    end)
    area = area + here
    assert(#m.hot <= fallout.HOTS[2])
  end
  local share = bad / all
  assert(share > 0.15 and share < 0.3, 'most of it is clean: ' .. share)
  assert(very / all > 0.02 and very / all < 0.1, 'a little is really bad: ' .. very / all)
  assert(area / 30 < 320, 'm2 that are bad: ' .. area / 30)
  assert(unlike / pairs_ > 0.4, 'four steps on it is another thing: ' .. unlike / pairs_)
end

-- somebody who looks where to step gets through it for next to nothing
function T.aWayThrough()
  local ways, blind = 0, 0
  for i = 1, 30 do
    local m, f = map('w' .. i)
    -- (the cheapest way across, a step a metre, straight on or one to the side)
    local best, half = {}, 12
    for t = -half, half do best[t] = 0 end
    for s = 2, f.long - 2 do
      local nxt = {}
      for t = -half, half do
        local x, y = fallout.toWorld(f, s, t)
        local b = math.min(best[t], best[t - 1] or 1e9, best[t + 1] or 1e9)
        nxt[t] = b + fallout.at(m, x, y)
      end
      best = nxt
    end
    local least = 1e9
    for t = -6, 6 do least = math.min(least, best[t]) end
    ways = ways + least
    for s = 2, f.long - 2 do local x, y = fallout.toWorld(f, s, 0) blind = blind + fallout.at(m, x, y) end
  end
  assert(blind / 30 > 3, 'straight through costs: ' .. blind / 30)
  assert(ways < 0.12 * blind, 'and with your eyes open hardly anything: ' .. ways / 30 .. ' of ' .. blind / 30)
end

function T.whereTheWaterTookIt()
  local mid = function(s, t) return s > 6 and s < 26 and math.abs(t) < 4 end
  local plain = mean('g', function() return 0 end, mid)
  -- a ditch along the trace, half a metre deep, two wide
  local ditch = function(_, t) return -0.5 * math.exp(-(t / 1.4) ^ 2) end
  local low = mean('g', ditch, function(s, t) return s > 6 and s < 26 and math.abs(t) < 1 end)
  local rim = mean('g', ditch, function(s, t) return s > 6 and s < 26 and math.abs(t) > 4 and math.abs(t) < 6 end)
  assert(low > 1.8 * plain and low > 3 * rim, ('ditch %.2f, flat %.2f, its rim %.2f'):format(low, plain, rim))
  local rise = mean('g', function(_, t) return 0.6 * math.exp(-(t / 2) ^ 2) end, function(s, t) return s > 6 and s < 26 and math.abs(t) < 1 end)
  assert(rise < 0.4 * plain, 'a rise is washed off: ' .. rise)
  -- a plain slope is neither
  local slope = mean('g', function(s) return 0.1 * s end, mid)
  assert(math.abs(slope - plain) < 0.02, 'a slope: ' .. slope .. ', flat ' .. plain)
end

function T.roadsAndRoofs()
  local on = function(s, t) return s > 6 and s < 26 and math.abs(t) < 2 end
  local plain = mean('r', function() return 0 end, on)
  local road = mean('r', function(_, t) return 0, false, math.abs(t) - 3 end, on)
  assert(road < 0.15 * plain, 'the road is washed clean: ' .. road)
  local verge = function(s, t) return s > 6 and s < 26 and math.abs(t) > 3.2 and math.abs(t) < 5 end
  assert(mean('r', function(_, t) return 0, false, math.abs(t) - 3 end, verge) > 1.3 * mean('r', function() return 0 end, verge), 'into its verge')
  local house = function(s, t) return 0, s > 8 and s < 18 and math.abs(t) < 4 end
  local inside = mean('r', house, function(s, t) return s > 10 and s < 16 and math.abs(t) < 2 end)
  assert(inside < 0.01, 'none ever fell indoors: ' .. inside)
  local eaves = function(s, t) return s > 9 and s < 17 and math.abs(t) > 4 and math.abs(t) < 5.2 end
  assert(mean('r', house, eaves) > 1.4 * mean('r', function() return 0 end, eaves), 'and twice as much where the roof drips')
end

function T.heardBeforeItIsFelt()
  local m, f = map('h')
  local c = m.hot[1]
  assert(c, 'a hot grain')
  h.eq(fallout.at(m, c.x, c.y) > 0.95, true)
  each(m, f, function(_, _, k, x, y) assert(fallout.near(m, x, y) >= k) end)
  local x, y = fallout.toWorld(f, c.s, c.t + 3.5)
  assert(fallout.near(m, x, y) > 0.7, 'three steps off you hear it')
  local far = { fallout.toWorld(f, -fallout.BACK - fallout.FAR_M - 1, 0) }
  h.eq(fallout.far(f, far[1], far[2]), 0) h.eq(fallout.far(f, f.x, f.y), 1)
end

function T.notOverACliff()
  local f = fallout.lay(7, 'c', 0, 0, 0)
  local own = f.wind
  h.eq(fallout.way(f, flat), own, 'nothing in its way')
  -- a cliff 10 m down its own way: another way, and there's ground there
  local function cliff(x, y) local s = x * math.cos(own) + y * math.sin(own) return s < 10 and 0 or nil end
  local way, share = fallout.way(f, cliff)
  assert(way ~= own and share >= fallout.GROUND, share) h.eq(f.wind, own, 'only asked')
  -- a ledge: nowhere is good, the best it can be
  local _, least = fallout.way(f, function(x, y) return x * x + y * y < 64 and 0 or nil end)
  assert(least < 0.6)
end

function T.theSameForASeed()
  local a, f = map('s')
  local b = map('s')
  each(a, f, function(_, _, k, x, y) h.eq(fallout.at(b, x, y), k) end)
end

function T.signsStandRoundIt()
  local f = fallout.lay(7, 'n', 100, 50, 0)
  for n = 3, 5 do
    local list = fallout.signs(f, n)
    h.eq(#list, n)
    for _, g in ipairs(list) do
      local s, t = fallout.toTrace(f, g.x, g.y)
      assert(fallout.wind(f, s, t) < 0.35, 'at its edge')
      local s2, t2 = fallout.toTrace(f, g.x + math.cos(f.wind + g.turn), g.y + math.sin(f.wind + g.turn))
      assert(fallout.wind(f, s2, t2) <= fallout.wind(f, s, t), 'looking outward')
    end
  end
end

return T
