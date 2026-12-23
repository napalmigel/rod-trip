-- The ducks: they keep together, on the water, out of each other's way; they flee, they sleep at night.
require('stubs')
local ducks = require('beamngFishing/ducks')
local h = require('helpers')
local T = {}

-- a pond of 25 m round 0, 0, its surface at z 5
local function wet(x, y) if x * x + y * y < 625 then return 5 end end
local function run(f, seconds, c, rand, each)
  c.wet = wet
  for _ = 1, seconds * 30 do
    ducks.step(f, 1 / 30, c, rand)
    if each then each() end
  end
end

function T.theyStayOnTheWaterTogether()
  local rand = h.rng(5)
  local f = ducks.new(12, 0, 5, rand)
  assert(#f.birds >= ducks.FLOCK[1] and #f.birds <= ducks.FLOCK[2])
  local moved, sx = 0, f.birds[1].x
  run(f, 300, {}, rand, function()
    for _, b in ipairs(f.birds) do
      assert(wet(b.x, b.y), string.format('a duck on land at %.1f, %.1f', b.x, b.y))
      assert(b.v < ducks.HURRY, 'no hurry: ' .. b.v)
    end
    moved = math.max(moved, math.abs(f.birds[1].x - sx))
  end)
  assert(moved > 2, 'they get about: ' .. moved)
  local mx, my = 0, 0
  for _, b in ipairs(f.birds) do mx, my = mx + b.x / #f.birds, my + b.y / #f.birds end
  for i, b in ipairs(f.birds) do
    assert(math.sqrt((b.x - mx) ^ 2 + (b.y - my) ^ 2) < 8, 'in company')
    for k = i + 1, #f.birds do
      local o = f.birds[k]
      assert(math.sqrt((b.x - o.x) ^ 2 + (b.y - o.y) ^ 2) > 0.3, 'not through each other')
    end
  end
end

function T.youWorryThem()
  local rand = h.rng(9)
  local f = ducks.new(0, 0, 5, rand)
  run(f, 10, { px = 40, py = 0 }, rand)
  h.eq(f.alarm, 0, 'far off: nothing')
  ducks.takeEvents(f)
  local b = f.birds[1]
  run(f, 6, { px = b.x + 4, py = b.y }, rand)
  local e = ducks.takeEvents(f)
  h.eq(e[1] and e[1].kind, 'quack', 'a quack')
  for _, d in ipairs(f.birds) do assert(d.x < b.x + 4 + 0.5, 'away from you') end
  local near = math.huge
  for _, d in ipairs(f.birds) do near = math.min(near, math.sqrt((d.x - f.fromX) ^ 2 + (d.y - f.fromY) ^ 2)) end
  assert(near > 5, 'they put some water between: ' .. near)
end

function T.aSplashNearThem()
  local rand = h.rng(2)
  local f = ducks.new(0, 0, 5, rand)
  h.eq(ducks.startle(f, 30, 0, ducks.SPLASH_M, rand), false, 'far off')
  h.eq(ducks.startle(f, 5, 0, ducks.SPLASH_M, rand), true, 'near')
  run(f, 2, {}, rand)
  local fast = 0
  for _, b in ipairs(f.birds) do fast = math.max(fast, b.v) end
  assert(fast > 1, 'off in a hurry: ' .. fast)
  run(f, 20, {}, rand)
  h.eq(f.alarm, 0, 'calm again')
end

function T.asleepAtNight()
  local rand = h.rng(4)
  local f = ducks.new(0, 0, 5, rand)
  run(f, 30, { night = true }, rand)
  for _, b in ipairs(f.birds) do
    assert(b.tuck > 0.95, 'its head tucked away')
    assert(b.v < 0.2, 'drifting')
  end
  run(f, 20, {}, rand)
  assert(f.birds[1].tuck < 0.1, 'awake by day')
end

function T.theyFeedNowAndThen()
  local rand = h.rng(7)
  local f = ducks.new(0, 0, 5, rand)
  local tipped, dips = 0, 0
  run(f, 120, {}, rand, function()
    for _, b in ipairs(f.birds) do tipped = math.max(tipped, b.tip) end
    for _, e in ipairs(ducks.takeEvents(f)) do if e.kind == 'dip' then dips = dips + 1 end end
  end)
  assert(tipped > 0.9 and dips > 2, 'tails up: ' .. dips)
end

return T
