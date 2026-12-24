-- The solar storm (trip/storm.lua): when it comes, what's said and when, what reaches you where, its words.
require('stubs')
local storm = require('beamngFishing/trip/storm')
local h = require('helpers')
local T = {}

local function play(w, from, to, seed, trouble)
  local said = {}
  for t = from, to do local e = storm.step(w, t, seed, trouble) if e then said[#said + 1] = { e, t } end end
  return said
end

function T.oneInAnHourOrTwoAndTheSameForASeed()
  for seed = 1, 40 do
    local w = storm.plan({}, 0, seed, 1)
    assert(w.at >= storm.FIRST_MIN[1] * 60 and w.at <= storm.FIRST_MIN[2] * 60, w.at)
    h.eq(storm.plan({}, 0, seed, 1).at, w.at)
  end
  assert(storm.plan({}, 0, 7, 2).at < storm.plan({}, 0, 7, 1).at, 'harder: sooner')
end

function T.whatIsSaidOfIt()
  local w = {}
  local said = play(w, 0, 4 * 3600, 3, 1)
  h.eq(said[1][1], 'warn') h.eq(said[2][1], 'soon') h.eq(said[3][1], 'breaks') h.eq(said[4][1], 'over')
  h.near(said[3][2] - said[1][2], storm.WARN_S, 2)
  assert(#said >= 8 and #said <= 16, 'two to four in four hours: ' .. #said / 4)
  h.eq(#said % 4 == 0 or w.told ~= nil, true)
end

function T.howStrongItIs()
  local w = { at = 1000, n = 0 }
  h.eq((storm.level(w, 900)), 0)
  assert(storm.level(w, 1010) > 0.2 and storm.level(w, 1010) < 0.4)
  h.eq((storm.level(w, 1000 + storm.RISE_S + 5)), 1)
  h.eq((storm.level(w, 1000 + storm.RISE_S + storm.PEAK_S + storm.FALL_S)), 0)
  h.eq(storm.coming(w, 900), true) h.eq(storm.coming(w, 1010), false) h.eq(storm.coming(w, 100), false)
end

function T.aCarIsACage()
  h.near(storm.reaches(1, { car = true }), storm.IN_CAR, 1e-9)
  h.eq(storm.reaches(1, {}), 1)
  h.eq(storm.reaches(1, { roof = true }), storm.ROOF)
  h.eq(storm.reaches(1, { car = true, cord = true }), storm.CORD, 'a cord is an aerial')
end

function T.notOverSomebodyAsleep()
  local w = storm.plan({}, 0, 5, 1)
  storm.slept(w, 600, 9)
  assert(w.at - 600 >= storm.WARN_S * 2, 'time to be told of it')
  h.eq(play(w, 600, math.ceil(w.at) + 1, 5, 1)[1][1], 'warn')
  -- one that went by while nobody was there isn't told of
  w = { at = 100, n = 2 }
  h.eq(storm.step(w, 5000, 5, 1), nil) h.eq(w.n, 3)
end

function T.manyWords()
  local seen, n = {}, 0
  for seed = 1, 300 do
    for _, what in ipairs({ 'warn', 'soon', 'over' }) do
      local s = storm.say(what, { n = seed % 5 }, seed)
      assert(#s > 10 and not s:find('#'), s)
      assert(what ~= 'warn' or s:find('4 minutes'), s)
      if not seen[s] then seen[s] = true n = n + 1 end
    end
  end
  assert(n > 400, 'different ones: ' .. n)
end

return T
