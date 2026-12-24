-- The crows on a wreck: they sit still while nobody comes, go up one after another, circle over it, come down on their own seats when you've gone, and leave for good
-- when they've had enough.
require('stubs')
local crows = require('beamngFishing/trip/crows')
local h = require('helpers')
local T = {}

local SEATS = { { x = 0, y = 0.3, z = 1.4 }, { x = 0.3, y = -0.4, z = 1.45 }, { x = 0, y = 1.6, z = 1.9 }, { x = 2.4, y = 0, z = 0 }, { x = -2.2, y = 1, z = 0 } }

local function run(f, secs, c, rand, each)
  for _ = 1, secs * 30 do
    crows.step(f, 1 / 30, c, rand)
    if each then each() end
  end
end

function T.theySitTillYouCome()
  local rand = h.rng(3)
  local f = crows.new(SEATS, { x = 0, y = 0, z = 0 }, rand)
  assert(#f.birds >= crows.MANY[1] and #f.birds <= crows.MANY[2])
  run(f, 60, { x = 60, y = 0 }, rand)
  for _, b in ipairs(f.birds) do h.eq(b.doing, 'sit') h.eq(b.x, b.seat.x) end
end

-- (a player, 24 December 2026: "crow less often and in different patterns, because right now it's too easy to find them")
function T.mostlyQuietAndNeverLikeClockwork()
  local silent, heard, gaps, voices = 0, 0, {}, {}
  for seed = 1, 60 do
    local rand = h.rng(seed * 7)
    local f = crows.new(SEATS, { x = 0, y = 0, z = 0 }, rand)
    local t, last, n = 0, nil, 0
    run(f, 300, { x = 60, y = 0 }, rand, function()
      t = t + 1 / 30
      for _, e in ipairs(crows.takeEvents(f)) do
        n = n + 1
        voices[math.floor(e.voice * 100)] = true
        if last then gaps[math.floor((t - last) * 5)] = true end
        last = t
      end
    end)
    if n == 0 then silent = silent + 1 end
    heard = heard + n
  end
  assert(silent > 12 and silent < 40, 'some say nothing at all: ' .. silent .. ' of 60')
  assert(heard / 60 < 9, 'fewer than two a minute, all told: ' .. heard / 60 / 5 .. ' a minute')
  local g, v = 0, 0
  for _ in pairs(gaps) do g = g + 1 end
  for _ in pairs(voices) do v = v + 1 end
  assert(g > 40, 'no two pauses alike: ' .. g) assert(v > 10, 'each its own voice: ' .. v)
  -- (put up, they all have something to say)
  local rand = h.rng(5)
  local f = crows.new(SEATS, { x = 0, y = 0, z = 0 }, rand)
  f.quiet, f.callIn = nil, math.huge
  run(f, 25, { x = 6, y = 0 }, rand)
  local n = 0
  for _, e in ipairs(crows.takeEvents(f)) do if e.kind == 'caw' then n = n + 1 end end
  assert(n >= 4, 'over you they call: ' .. n)
end

function T.upRoundAndDownAgain()
  for seed = 1, 12 do
    local rand = h.rng(seed)
    local f = crows.new(SEATS, { x = 0, y = 0, z = 0 }, rand)
    local top, far = 0, 0
    run(f, 14, { x = 6, y = 0 }, rand, function()
      for _, b in ipairs(f.birds) do
        assert(b.z > -0.2, 'not through the ground: ' .. b.z)
        top, far = math.max(top, b.z), math.max(far, math.sqrt(b.x * b.x + b.y * b.y))
      end
    end)
    assert(top > 5 and top < 18, 'high enough: ' .. top) assert(far < 45, 'over the wreck, not over the next county: ' .. far)
    for _, b in ipairs(f.birds) do h.eq(b.doing, 'fly', 'while you stand there') end
    run(f, 60, { x = 80, y = 0 }, rand)
    for _, b in ipairs(f.birds) do h.eq(b.doing, 'sit', 'back on its seat, seed ' .. seed) h.near(b.z, b.seat.z, 1e-6) end
  end
end

function T.aCarIsHeardFartherAndEnoughIsEnough()
  local rand = h.rng(9)
  local f = crows.new(SEATS, { x = 0, y = 0, z = 0 }, rand)
  run(f, 3, { x = 20, y = 0 }, rand)
  h.eq(f.birds[1].doing, 'sit', 'you, on foot, 20 m off')
  run(f, 3, { x = 20, y = 0, car = true }, rand)
  h.eq(f.birds[1].doing, 'fly', 'a car')
  for _ = 1, 3 do run(f, 60, { x = 90, y = 0 }, rand) run(f, 3, { x = 5, y = 0 }, rand) end
  run(f, 60, { x = 5, y = 0 }, rand)
  assert(crows.gone(f), 'off for good')
end

return T
