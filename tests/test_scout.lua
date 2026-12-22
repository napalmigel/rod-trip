-- Reading the water (scout.lua): how good a point is, the spots remembered and the signs they show.
local scout = require('beamngFishing/scout')
local h = require('helpers')
local T = {}

function T.pocketsAndEdgesBeatOpenWater()
  local open = scout.quality(3, { 3, 3, 3, 3 })
  local deepOpen = scout.quality(8, { 8, 8, 8, 8 })
  local pocket = scout.quality(4, { 2, 2.5, 2, 2 })
  local edge = scout.quality(3.5, { 3.5, false, 3.5, 3.5 })
  local pocketByTheBank = scout.quality(4, { 2, false, 2.5, 2 })
  local shallowFlat = scout.quality(0.6, { 0.6, 0.6, 0.6, 0.6 })
  assert(open < scout.MIN_Q and deepOpen < scout.MIN_Q, 'open water of one depth shows nothing: ' .. open .. ', '
    .. deepOpen)
  assert(shallowFlat < 0.1, 'a shallow flat: ' .. shallowFlat)
  assert(pocket > scout.MIN_Q and edge >= scout.MIN_Q, 'a pocket ' .. pocket .. ', an edge ' .. edge)
  assert(pocketByTheBank > pocket and pocketByTheBank > edge, 'both: the best ' .. pocketByTheBank)
  assert(pocketByTheBank <= 1, 'at most 1')
  assert(scout.quality(3, { false, false, false, false }) < pocketByTheBank, 'hemmed in on every side: a puddle')
end

function T.candidatesInView()
  local rand = h.rng(4)
  for _ = 1, 500 do
    local x, y = scout.candidate(rand, 10, 20, 0, 1, 6, 30)
    local dx, dy = x - 10, y - 20
    local r = math.sqrt(dx * dx + dy * dy)
    assert(r >= 6 - 1e-9 and r <= 30 + 1e-9, 'range ' .. r)
    assert(math.abs(math.atan2(dx, dy)) <= scout.VIEW_HALF + 1e-9, 'in view')
  end
end

function T.spotsMergeKeepTheBestAndFade()
  local sc = scout.new()
  h.eq(scout.offer(sc, 0, 0, 0, 0.2, 0), nil, 'poor water is not remembered')
  scout.offer(sc, 0, 0, 0, 0.5, 0)
  scout.offer(sc, 3, 0, 0, 0.7, 1)                     -- the same spot, read better a little off
  h.eq(#sc.spots, 1, 'one spot')
  h.near(sc.spots[1].q, 0.7, 1e-9, 'the better reading')
  h.near(sc.spots[1].x, 3, 1e-9, 'where it was read better')
  for i = 1, 6 do scout.offer(sc, i * 20, 0, 0, 0.4 + i * 0.05, 2) end
  h.eq(#sc.spots, scout.KEEP, 'only the best kept')
  for i = 2, #sc.spots do assert(sc.spots[i - 1].q >= sc.spots[i].q, 'best first') end
  scout.due(sc, 2 + scout.LIFE_S + 1, h.rng(1))
  h.eq(#sc.spots, 0, 'forgotten when not read again')
end

function T.betterWaterShowsMoreOften()
  local sc, rand = scout.new(), h.rng(11)
  scout.offer(sc, 0, 0, 0, 0.95, 0)
  scout.offer(sc, 50, 0, 0, 0.45, 0)
  local shown, jumps, t = { [0] = 0, [50] = 0 }, 0, 0
  while t < 600 do
    for _, s in ipairs(sc.spots) do s.seen = t end    -- (read again and again: still there)
    local s, kind = scout.due(sc, t, rand)
    if s then
      shown[s.x] = shown[s.x] + 1
      if kind == 'jump' then jumps = jumps + 1 end
    end
    t = t + 0.5
  end
  local n = shown[0] + shown[50]
  -- about every 3..10 s: some 60..200 signs in ten minutes, most over the better water, a few jumps
  assert(n > 60 and n < 200, n .. ' signs')
  assert(shown[0] > 3 * shown[50], 'the best water ' .. shown[0] .. ', the middling ' .. shown[50])
  assert(jumps > 0 and jumps < n / 2, jumps .. ' jumps')
end

function T.neverAtTheFloat()
  local sc, rand = scout.new(), h.rng(2)
  scout.offer(sc, 0, 0, 0, 0.9, 0)
  for t = 0, 100, 0.5 do
    assert(scout.due(sc, t, rand, { x = 1, y = 1 }) == nil, 'a sign by the float')
  end
  scout.forget(sc)
  h.eq(#sc.spots, 0, 'forgotten')
end

return T
