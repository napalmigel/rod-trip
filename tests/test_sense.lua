-- The robot's sense for a wanted part (trip/sense.lua): the sector always holds the part and never gives it away, the ticks come faster and stop after a minute, the glow.
require('stubs')
local h = require('helpers')
local sense = require('beamngFishing/trip/sense')
local T = {}
local me, ahead = { x = 0, y = 0, z = 0 }, { x = 0, y = 1 }
local function at(d, deg, key) local a = math.rad(deg or 0) return { key = key or 'a', x = d * math.sin(a), y = d * math.cos(a), z = 0 } end

function T.theSectorHoldsThePart()
  for _, d in ipairs({ 6, 20, 60, 149 }) do
    for _, deg in ipairs({ 0, 45, 90, 179, -120 }) do
      for t = 0, 30, 0.7 do
        for _, car in ipairs({ false, true }) do
          local s = sense.sector(at(d, deg), d, me, ahead, t, car)
          local off = math.abs((s.mid - deg + 180) % 360 - 180)
          assert(off < s.half, string.format('%d m, %d deg: %.1f off, %.1f wide', d, deg, off, s.half))
        end
      end
    end
  end
  -- (and its middle is no arrow: it's off by a third of the width now and then)
  local most = 0
  for t = 0, sense.WANDER_S, 0.2 do most = math.max(most, math.abs(sense.sector(at(80), 80, me, ahead, t).mid)) end
  assert(most > 0.4 * sense.half(80), most)
end

function T.nearerIsNarrower()
  local last = 999
  for _, d in ipairs({ 150, 100, 60, 30, 15, 6 }) do
    local w = sense.half(d)
    assert(w < last, d) last = w
    assert(sense.half(d, true) >= w and sense.half(d, true) >= sense.CAR[2], 'at the wheel never so fine')
  end
  h.near(sense.half(sense.FAR_M), sense.WIDE[1], 1e-6) assert(sense.half(6) < 16)
  h.eq(sense.sector(at(3, 90), 3, me, ahead, 0).here, true, 'on top of it: here, no way to go') h.eq(sense.sector(at(3, 90), 3, me, ahead, 0, true).here, nil)
  -- to the right of where you look is to the right on the dial
  h.near(sense.sector(at(50, 90), 50, me, { x = 1, y = 0 }, 0).mid, sense.sector(at(50, 0), 50, me, ahead, 0).mid, 1e-6)
  assert(sense.sector(at(50, 90), 50, me, ahead, 0).mid > 40)
end

function T.whichOne()
  h.eq(sense.pick({}, me), nil) h.eq(sense.pick({ at(151) }, me), nil, 'too far')
  local a, b = at(50, 0, 'a'), at(47, 90, 'b')
  h.eq(sense.pick({ a, b }, me).key, 'b') h.eq(sense.pick({ a, b }, me, 'a').key, 'a', 'it stays with one, two as far')
  h.eq(sense.pick({ a, at(30, 90, 'b') }, me, 'a').key, 'b', 'much nearer') h.eq(sense.pick({ b }, me, 'a').key, 'b', 'the other is gone')
end

local function ticks(d, secs, st, o, key)
  local n, r = 0, h.rng(3)
  for _ = 1, secs * 30 do if sense.tick(st, 1 / 30, key or 'a', d, r(), o) then n = n + 1 end end
  return n
end

function T.fasterAsYouComeCloser()
  local last = 0
  for _, d in ipairs({ 150, 80, 30, 10, 3 }) do
    local n = ticks(d, 20, sense.new())
    assert(n > last, d .. ' m: ' .. n) last = n
  end
  local slow, fast = ticks(150, 20, sense.new()), ticks(3, 20, sense.new())
  assert(slow >= 7 and slow <= 11, slow) assert(fast > 120, fast)
end

function T.aMinuteAndThenOnlySeen()
  local st = sense.new()
  assert(ticks(30, sense.HEAR_S, st) > 20)
  h.eq(ticks(30, 600, st), 0, 'heard enough of it')
  assert(ticks(30, 10, st, nil, 'b') > 3, 'another part is news')
  h.eq(sense.audible(st, 'a', {}), false) h.eq(sense.audible(st, 'c', { silent = true }), false) h.eq(sense.audible(st, 'c', { hush = true }), false)
  h.eq(ticks(30, 30, st, { silent = true }, 'c'), 0) h.eq(st.heard.c, nil, 'silent, its minute isn\'t used up')
  assert(ticks(30, 10, st, {}, 'c') > 3)
end

function T.theGlow()
  h.eq(sense.glow(20.1, 0), 0) h.eq(sense.glow(150, 1), 0)
  local lo, hi = 9, 0
  for t = 0, sense.PULSE_S, 0.05 do local g = sense.glow(8, t, 'x') lo, hi = math.min(lo, g), math.max(hi, g) end
  assert(lo > 0.1 and lo < 0.25, lo) assert(hi > 0.97 and hi <= 1, hi)
  assert(sense.glow(17, 1) < sense.glow(12, 1), 'fainter from far')
end

return T
