-- A float on a river: which way the river runs (water.riverFlow) and how the float drifts on it (drift.lua).
local water = require('beamngFishing/water')
local drift = require('beamngFishing/drift')
local h = require('helpers')
local T = {}

-- a river running east, 20 m wide, then bending north at x = 100
local BEND = { { 0, 0, 10, 20, 2 }, { 100, 0, 9, 20, 2 }, { 100, 100, 8, 20, 2 } }

function T.downstreamAlongTheNodes()
  local f = water.riverFlow(BEND, 1.5, { x = 30, y = 2 })
  h.near(f.x, 1, 1e-9, 'east')
  h.near(f.y, 0, 1e-9, 'not across')
  h.near(f.speed, 1.5, 1e-9, 'its flow')
  h.near(f.cross, 0.2, 1e-9, '2 m off the centreline of a 20 m river')
  local up = water.riverFlow(BEND, -1.5, { x = 30, y = 2 })
  h.near(up.x, -1, 1e-9, 'a negative flow runs the other way')
  h.near(up.speed, 1.5, 1e-9, 'as fast')
  assert(water.riverFlow(BEND, 1, { x = 30, y = 11 }) == nil, 'past the bank')
  local w = water.riverFlow(BEND, nil, { x = 30, y = 0 })
  h.eq(w.speed, 0, 'no flow known: still')
end

function T.roundsTheBendSmoothly()
  local mid = water.riverFlow(BEND, 1, { x = 50, y = 3 })
  h.near(mid.x, 1, 1e-9, 'straight down a long reach')
  local a = water.riverFlow(BEND, 1, { x = 95, y = 0 })
  local b = water.riverFlow(BEND, 1, { x = 98, y = 1 })
  local c = water.riverFlow(BEND, 1, { x = 100, y = 3 })
  local after = water.riverFlow(BEND, 1, { x = 100, y = 40 })
  assert(a.y > 0 and a.y < b.y, 'turning toward north before the bend: ' .. a.y .. ', ' .. b.y)
  assert(b.x > 0.3 and b.y > 0.3, 'at the bend, half way round')
  assert(c.x > 0 and c.y > b.y, 'still coming round after it')
  h.near(after.y, 1, 1e-9, 'north after the bend')
  for _, f in ipairs({ a, b, c }) do h.near(f.x * f.x + f.y * f.y, 1, 1e-9, 'a unit direction') end
  -- no jump at the node itself, from either side
  local l, r = water.riverFlow(BEND, 1, { x = 99.9, y = 0 }), water.riverFlow(BEND, 1, { x = 100, y = 0.1 })
  assert(math.abs(l.x - r.x) < 0.03 and math.abs(l.y - r.y) < 0.03, 'continuous through the node')
end

function T.speedFromTheFlow()
  h.near(drift.speed(1, 0), 0.6, 1e-9, '1 m/s river: 0.6 m/s mid-channel')
  h.near(drift.speed(0.1, 0), drift.MIN_SPEED, 1e-9, 'a lazy river still carries it')
  h.near(drift.speed(8, 0), drift.MAX_SPEED, 1e-9, 'a torrent: no faster than the eye can follow')
  h.eq(drift.speed(0.01, 0), 0, 'still water')
  h.near(drift.speed(1, 1), 0.6 * (1 - drift.BANK_SLOW), 1e-9, 'slower at the bank')
  h.near(drift.speed(-1, 0), 0.6, 1e-9, 'either way')
end

local function run(d, flow, off, reach, seconds)
  local x, y, dt = off.x, off.y, 0.1
  local why
  for _ = 1, math.floor(seconds / dt + 0.5) do
    local dx, dy, wake = drift.step(d, dt, flow, { x = x, y = y }, reach)
    if dx then x, y = x + dx, y + dy else why = dy end
  end
  return x, y, why
end

function T.driftsDownstreamUpToItsMost()
  local d = drift.new()
  local flow = { x = 1, y = 0, speed = 1, cross = 0 }
  local x, y = run(d, flow, { x = -10, y = 15 }, nil, 10)
  h.near(x, -10 + 6, 1e-6, '10 s at 0.6 m/s')
  h.near(y, 15, 1e-9, 'straight down the river')
  h.eq(d.on, true, 'drifting')
  h.near(d.speed, 0.6, 1e-9, 'its speed')
  local _, _, why = run(d, flow, { x = x, y = y }, nil, 120)
  h.eq(why, 'far', 'held after DRIFT_MAX_M')
  h.near(d.travelled, drift.DRIFT_MAX_M, 1e-6, 'exactly that far')
  h.eq(d.on, false, 'not drifting')
  h.eq(select(2, drift.step(d, 0.1, flow, { x = 0, y = 15 }, nil)), 'far', 'and stays held')
end

function T.theLineHoldsItAtItsEnd()
  local d = drift.new()
  local flow = { x = 1, y = 0, speed = 3, cross = 0 }
  -- cast 20 m straight out, the line reaches 25 m: it runs down until it's 25 m off, then holds
  local x, y, why = run(d, flow, { x = 0, y = 20 }, 25, 30)
  h.eq(why, 'line', 'held by the line')
  h.near(math.sqrt(x * x + y * y), 25, 0.2, 'at the line\'s end')
  -- cast upstream of the player: it runs past them first (coming nearer is never held)
  d = drift.new()
  x, y, why = run(d, flow, { x = -15, y = 10 }, 25, 10)
  h.eq(why, nil, 'not held coming past')
  assert(x > 0, 'it went past: ' .. x)
end

function T.stillWaterAndTheBank()
  local d = drift.new()
  local canal = { x = 1, y = 0, speed = 0, cross = 0 }
  h.eq(select(2, drift.step(d, 0.1, canal, { x = 0, y = 10 }, nil)), 'still', 'a canal')
  h.eq(select(2, drift.step(d, 0.1, nil, { x = 0, y = 10 }, nil)), 'still', 'no river there')
  assert(drift.step(d, 0.1, { x = 1, y = 0, speed = 1, cross = 0 }, { x = 0, y = 10 }, nil), 'running water again')
  drift.ground(d)
  h.eq(select(2, drift.step(d, 0.1, { x = 1, y = 0, speed = 1, cross = 0 }, { x = 0, y = 10 }, nil)), 'bank',
    'held at the bank for good')
end

function T.ringsBehindIt()
  local d, rings = drift.new(), 0
  for _ = 1, 210 do
    local dx, _, wake = drift.step(d, 0.1, { x = 0, y = 1, speed = 2, cross = 0 }, { x = 0, y = 10 }, nil)
    if dx and wake then rings = rings + 1 end
  end
  -- 21 s at 1.2 m/s: 25.2 m, a ring every WAKE_M
  h.eq(rings, math.floor(25.2 / drift.WAKE_M), 'rings')
end

return T
