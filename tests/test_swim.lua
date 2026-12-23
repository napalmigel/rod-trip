-- The hooked fish's swimming (swim.lua): it follows the fight without jumping about, dives and comes up, shakes its head,
-- thrashes near the bank, lies over when it's beaten; where the line cuts the water.
require('stubs')
local swim = require('beamngFishing/swim')
local h = require('helpers')
local T = {}

local function rng(seed)
  local x = seed or 7
  return function() x = (x * 16807) % 2147483647 return x / 2147483647 end
end
-- a fish dist m out along y from an angler at 0, 0
local function at(dist, o)
  local c = { x = 0, y = dist, ax = 0, ay = 1, dist = dist, running = false, runSide = 0, fresh = 1, z = 10, bottom = 4,
    tension = 0.4 }
  for k, v in pairs(o or {}) do c[k] = v end
  return c
end
local function run(s, c, seconds, rand, each)
  local dt = 1 / 60
  for _ = 1, math.floor(seconds / dt + 0.5) do
    swim.step(s, dt, c, rand)
    if each then each(s, dt) end
  end
end

function T.itHasWeight()
  local s = swim.new({ x = 0, y = 12 }, 10)
  local top, last = 0, { s.x, s.y }
  -- the fight puts it 6 m to the side at once: it swims there
  run(s, at(12, { x = 6, running = true }), 2, rng(), function(f, dt)
    local v = math.sqrt((f.x - last[1]) ^ 2 + (f.y - last[2]) ^ 2) / dt
    top, last = math.max(top, v), { f.x, f.y }
  end)
  assert(top < 12 and top > 2, 'fast, but no jump: ' .. top)
  h.near(s.x, 6, 1.6, 'and it gets there')
end

function T.divesOnARunComesUpTired()
  local s = swim.new({ x = 0, y = 14 }, 10)
  run(s, at(14, { running = true }), 3, rng())
  assert(s.depth > 1.2, 'down on a run: ' .. s.depth)
  run(s, at(14, { fresh = 0 }), 3, rng())
  assert(s.depth < 0.2, 'up when beaten: ' .. s.depth)
  assert(s.roll > 0.9, 'and over on its side: ' .. s.roll)
  run(s, at(14, { running = true, bottom = 0.6 }), 3, rng())
  assert(s.depth <= 0.451, 'never through the bottom: ' .. s.depth)
end

function T.pointsTheWayItGoes()
  local s = swim.new({ x = 0, y = 14 }, 10)
  run(s, at(14, { running = true }), 1.5, rng())
  assert(s.hy > 0.6, 'away on a run: ' .. s.hy)
  run(s, at(14, { fresh = 0.5 }), 2, rng())
  assert(s.hy < -0.6, 'its mouth to the rod, wound in: ' .. s.hy)
  run(s, at(14, { running = true, runSide = 1 }), 2, rng())
  assert(s.hx > 0.4, 'to the right on a run to the right: ' .. s.hx)
end

function T.drawnUpOnTheBankItLiesOnItsSide()
  local s = swim.new({ x = 0, y = 3 }, 10)
  run(s, at(3, { fresh = 0.6 }), 1, rng())
  swim.takeEvents(s)
  run(s, at(2.5, { fresh = 0.6, aground = true, z = 10.3 }), 1.5, rng())
  h.near(s.z - s.depth, 10.3, 0.01, 'on the ground')
  assert(s.roll > 0.8, 'on its side: ' .. s.roll)
  h.eq(#swim.takeEvents(s), 0, 'no splashes on land')
end

function T.shakesItsHeadBetweenRuns()
  local s, r = swim.new({ x = 0, y = 14 }, 10), rng(3)
  local shaking, dt = 0, 1 / 60
  run(s, at(14), 12, r, function(f) if math.abs(f.shake) > 0.2 then shaking = shaking + dt end end)
  assert(shaking > 0.5 and shaking < 6, 'now and then: ' .. shaking)
  local any = false
  run(s, at(14, { running = true }), 1.5, r, function() end)
  run(s, at(14, { running = true }), 6, r, function(f) any = any or math.abs(f.shake) > 0.01 end)
  h.eq(any, false, 'not while it runs')
end

function T.thrashesNearTheBank()
  local s, r = swim.new({ x = 0, y = 14 }, 10), rng(5)
  local n = { boil = 0, thrash = 0 }
  local function count() for _, e in ipairs(swim.takeEvents(s)) do n[e.kind] = n[e.kind] + 1 end end
  run(s, at(14), 5, r, count)
  h.eq(n.thrash, 0, 'quiet far out')
  run(s, at(4), 5, r, count)
  assert(n.thrash >= 4, 'splashing near the bank: ' .. n.thrash)
  assert(s.depth < 0.3, 'at the surface')
end

function T.junkJustHangsThere()
  local s, r = swim.new({ x = 0, y = 14 }, 10), rng(5)
  run(s, at(14, { junk = true, fresh = 0 }), 4, r)
  h.near(s.x, 0, 0.05, 'no weaving')
  h.eq(#swim.takeEvents(s), 0, 'nothing on the water')
  h.near(s.roll, 0, 1e-6, 'a boot is a boot')
end

function T.whereTheLineCutsTheWater()
  local s = swim.new({ x = 0, y = 10 }, 10)
  s.depth = 1
  local x, y = swim.entry(s, 0, 0, 13)
  h.near(x, 0, 1e-9) h.near(y, 7.5, 1e-9, 'three quarters of the way out')
  h.eq(swim.entry(s, 0, 0, 9), nil, 'the tip under the water: nowhere')
end

return T
