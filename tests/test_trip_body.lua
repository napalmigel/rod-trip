-- Your own needs in a trip (trip/body.lua): what charge lasts, when you feel it, oil, rust, the lighter, a shutdown.
require('stubs')
local body = require('beamngFishing/trip/body')
local h = require('helpers')
local T = {}

local function new(o) local s = body.normalize({}) for k, v in pairs(o or {}) do s[k] = v end return s end
local function lasts(a)                                  -- (h a full one lasts, doing that)
  local s, t = new({ charge = 1 }), 0
  while s.charge > 0 do body.live(s, 60, a) t = t + 60 end
  return t / 3600
end

function T.whatAFullOneLasts()
  h.near(lasts({ seated = true }), body.SIT_H, 0.1)
  h.near(lasts({ speed = 0 }), body.STAND_H, 0.1)
  local walk, run, load, gun = lasts({ speed = 1.5 }), lasts({ speed = 4.7 }), lasts({ speed = 1.5, kg = 18 }), lasts({ speed = 0, tool = true })
  assert(walk > 1.1 and walk < 1.4, 'over an hour on foot: ' .. walk)
  assert(run > 0.5 and run < 0.65, 'half an hour of running: ' .. run)
  assert(load < walk * 0.65, 'a load costs')
  assert(gun > 0.45 and gun < 0.55, 'the gun')
  assert(lasts({ asleep = true }) > 48, 'asleep it hardly counts')
  -- the design's "45 min of work": carrying, walking, a tool now and then
  local s, t = new({ charge = 1 }), 0
  while s.charge > 0 do
    local k = t % 600
    body.live(s, 5, { speed = k < 240 and 1.5 or (k < 330 and 4.7 or 0), kg = k < 120 and 15 or 0, tool = k > 420 })
    t = t + 5
  end
  assert(t / 60 > 40 and t / 60 < 65, 'work: ' .. t / 60 .. ' min')
end

function T.bigStepsAreManySmallOnes()
  local a, b = new(), new()
  local act = { speed = 1.5, kg = 6, wet = 'rain' }
  for _ = 1, 600 do body.live(a, 1, act) end
  body.live(b, 600, act)
  h.near(a.charge, b.charge, 1e-6) h.near(a.oil, b.oil, 0.004) h.near(a.rust, b.rust, 0.004)
end

function T.youFeelItBeforeItEnds()
  local s = new({ charge = 0.6 })
  h.eq((body.pace(s)), 1, 'nothing yet') h.eq(body.flicker(s), 0)
  s.charge = 0.12
  local k = body.pace(s)
  assert(k > 0.6 and k < 0.8, 'slower') assert(body.flicker(s) > 0 and body.flicker(s) < 0.3, 'a little')
  s.charge = 0
  h.near((body.pace(s)), body.LOW_PACE, 1e-6) h.eq(body.flicker(s), 1)
  s = new({ charge = 0.26 })
  h.eq(body.live(s, 60, { speed = 4.7 })[1], 'low')
  h.eq(#body.live(s, 1, { speed = 4.7 }), 0, 'said once')
  s = new({ charge = 0.0001 })
  h.eq(body.live(s, 60, { speed = 4.7 })[1], 'out')
end

function T.aShutdownIsNoEnd()
  local s = new({ charge = 0 })
  local lines = body.bootLines(s)
  h.eq(#lines, 4)
  body.boot(s)
  h.eq(s.charge, body.BOOT) h.eq(s.outs, 1)
  -- what you boot with is enough to catch something
  local t = 0
  while s.charge > 0 do body.live(s, 10, { speed = t % 60 < 15 and 1.2 or 0 }) t = t + 10 end
  assert(t / 60 > 12, 'only ' .. t / 60 .. ' min on it')
  for n = 0, 9 do s.outs = n for _, l in ipairs(n % 2 == 1 and body.wakeLines(s, 6.5, n / 10, n / 10) or body.bootLines(s)) do assert(type(l[1]) == 'string' and type(l[2]) == 'string') end end
end

function T.oilAndSqueaks()
  local s, km = new({ oil = 1 }), 0
  while s.oil > body.SQUEAK do body.live(s, 60, { speed = 1.5 }) km = km + 0.09 end
  assert(km > 7 and km < 10, 'km to the first squeak: ' .. km)
  local wet = new({ oil = 1 })
  local far = 0
  while wet.oil > body.SQUEAK do body.live(wet, 60, { speed = 1.5, wet = 'water' }) far = far + 0.09 end
  assert(far < km / 1.9, 'wet, much sooner: ' .. far)
  s.oil, s.charge = 0, 1
  local k, jump = body.pace(s)
  h.near(k, body.DRY_PACE, 1e-6) h.eq(jump, false)
  h.eq(body.squeak(s), 1) h.eq(body.squeak(new({ oil = 0.5 })), 0)
  h.near(body.lubricate(s, 0.1), 0.1, 1e-9) h.near(s.oil, 0.4, 1e-6)
  h.near(body.lubricate(s, 5), 0.15, 1e-6, 'no more than fits') h.eq(s.oil, 1)
end

function T.rustComesWithWater()
  local bare, oiled, dry = new({ oil = 0 }), new({ oil = 1 }), new({ oil = 0 })
  for _ = 1, 20 do
    body.live(bare, 60, { wet = 'rain' })
    oiled.oil = 1 body.live(oiled, 60, { wet = 'rain' })
    body.live(dry, 60, {})
  end
  h.eq(dry.rust, 0)
  h.near(bare.rust, 20 / body.RAIN_MIN, 0.01) assert(oiled.rust < bare.rust / 3, 'oil keeps it off')
  bare.rust = 1 bare.charge, bare.oil = 1, 1
  h.near((body.pace(bare)), body.RUST_PACE, 1e-6)
  h.eq(body.word('rust', 1), 'Rusted through') h.eq(body.word('rust', 0), 'Shiny') h.eq(body.word('oil', 0.05), 'Bone dry')
end

function T.theLighterIsSeenToWorkAndForgottenItEmptiesTheCar()
  local s, car, t = new({ charge = 0 }), 1, 0
  while s.charge < 0.999 do
    local give, draw = body.lighter(s)
    body.live(s, 30, { seated = true, plugged = give })
    car, t = car - draw * 30, t + 30
  end
  assert(t / 60 > 12 and t / 60 < 14, 'min for a full one: ' .. t / 60)
  assert(car > 0.1 and car < 0.3, 'what is left of its battery: ' .. car)
  assert(body.LIGHTER_CAR * body.JUMP_COST > body.JUMP_GIVES, 'no charge out of nothing: out of its lighter and back into it, there is less')
  for _ = 1, 8 * 60 do local _, draw = body.lighter(s) car = car - draw * 60 end
  assert(car < 0, 'and a night later it is flat')
end

function T.oldStatesAreMended()
  local s = body.normalize({ charge = 'x', oil = 7, rust = -2, wet = 'a', outs = 2.7 })
  h.eq(s.charge, body.START.charge) h.eq(s.oil, 1) h.eq(s.rust, 0) h.eq(s.wet, 0) h.eq(s.outs, 2)
end

return T
