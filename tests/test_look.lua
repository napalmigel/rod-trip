-- look.lua: the mouse's events as the engine reports them in a batch (each the distance from the middle so far) back
-- to each one's own move. The series are the ones measured in the game (tools/dev/mouseburst.ps1, mouseprobe3.lua).
local look = require('beamngFishing/look')
local h = require('helpers')
local T = {}

-- (the moves for values arriving at times, summed)
local function total(values, times)
  local s, sum = look.new(), 0
  for i, v in ipairs(values) do sum = sum + look.step(s, v, times[i]) end
  return sum
end

-- (one batch: every event 10 µs after the one before)
local function batch(values, t0)
  local times = {}
  for i = 1, #values do times[i] = t0 + (i - 1) * 1e-5 end
  return times
end

function T.aBatchCountsItsLastValueOnce()
  local v = { 3, 6, 9, 12, 15, 18, 21, 24 }
  h.eq(total(v, batch(v, 0)), 24, 'eight moves of 3, not their running total (108)')
end

function T.slowMovesEachCount()
  -- one event a frame (1-2 an event batch at a low polling rate): 3 each, all of them
  h.eq(total({ 3, 3, 3, 3 }, { 0, 0.016, 0.032, 0.048 }), 12, 'four moves of 3 in four frames')
  h.eq(total({ -2, -2, -2 }, { 0, 0.01, 0.02 }), -6, 'the other way too')
end

function T.aBatchStartsWhereTheValueFallsBack()
  -- measured: two batches 0.3 ms apart within one frame (49 then 3, 6, ...)
  local v = { 40, 43, 46, 49, 3, 6, 9, 12 }
  local t = batch(v, 0)
  for i = 5, 8 do t[i] = t[i] + 3e-4 end
  h.eq(total(v, t), 49 + 12, 'each batch its last value')
end

function T.theRightButtonsMergedValues()
  -- measured with the right button held: a value repeated at a batch's start, then the series
  local v, t = { 27, 27, 42 }, batch({ 27, 27, 42 }, 0)
  h.eq(total(v, t), 42, 'the batch ends 42 from the middle')
end

function T.theCursorPutBackIsNoMove()
  h.eq(total({ -1280, 3, 6 }, { 0, 0.2, 0.2 + 1e-5 }), 6, 'focused again: the jump to the middle dropped')
  local s = look.new()
  look.step(s, 100, 0)
  h.eq(look.step(s, 400, 1e-5), 300, 'a fast flick within a batch still counts')
end

function T.aSlowHandOneEventABatch()
  -- measured: 1(+1.5ms) 1(+2.4ms) 1(+0.4ms) 1(+0.6ms): each a batch of its own, each a move of 1
  h.eq(total({ 1, 1, 1, 1, 1 }, { 0, 0.0015, 0.0039, 0.0043, 0.0049 }), 5, 'five moves of 1')
  -- a slow hand going back: 2 then -1 half a millisecond later, each its own batch
  h.eq(total({ 2, -1 }, { 0, 0.0005 }), 1, 'two then one back')
end

function T.aHandTurningBackWithinARun()
  -- a hand slows and turns back (3, 3, 2, 1, 0, -1, -2 an event): the run 3, 6, 8, 9, 9, 8, 6 is 6 in all
  local v = { 3, 6, 8, 9, 9, 8, 6 }
  h.eq(total(v, batch(v, 0)), 6, 'the turn back counted as such')
end

-- A hand on a 4 kHz mouse as the engine reported it: about 20 events a 5 ms frame; the frame's first value
-- is the moves made while the game was busy, merged; then the rest one by one, in runs that start again from the
-- middle every 1 to 4 events (each value the distance so far). The hand sweeps back and forth with a 10 Hz tremor.
-- Each frame's turn should come out as the hand's, near enough, never the wrong way.
function T.aShakyHandOnAFastMouse()
  local rnd = h.rng(7)
  local s, t, err2, n, rawErr2, flips, carry, k = look.new(), 0, 0, 0, 0, 0, 0, 0
  for _ = 1, 400 do
    local truth, got, raw, merged = 0, 0, 0, 0
    local mergeN = 6 + math.floor(rnd() * 10)
    local run, runLeft = 0, 0
    for e = 1, 20 do
      k = k + 1
      local speed = 3 * math.sin(k / 900) + 0.6 * math.sin(k / 16)    -- (units an event: a sweep, and the tremor)
      carry = carry + speed
      local d = carry >= 0 and math.floor(carry) or -math.floor(-carry)
      carry = carry - d
      truth = truth + d
      if e <= mergeN then
        merged = merged + d                                           -- (while the game was busy)
        if e == mergeN and merged ~= 0 then
          t = t + 1e-5
          got, raw = got + look.step(s, merged, t), raw + merged
        end
      elseif d ~= 0 then
        if runLeft <= 0 then run, runLeft = 0, 1 + math.floor(rnd() * 4) end   -- (the cursor put back)
        run, runLeft = run + d, runLeft - 1
        t = t + 2.5e-4
        got, raw = got + look.step(s, run, t), raw + run
      end
    end
    t = t + 0.004                                                     -- (the rest of the frame)
    err2, rawErr2, n = err2 + (got - truth) ^ 2, rawErr2 + (raw - truth) ^ 2, n + 1
    if truth * got < 0 and math.abs(truth) > 3 then flips = flips + 1 end
  end
  local rms, rawRms = math.sqrt(err2 / n), math.sqrt(rawErr2 / n)
  assert(rms < 3, 'a frame within a few units of the hand: ' .. rms)
  assert(rawRms > 3 * rms, 'the engine\'s own sum far off: ' .. rawRms .. ' against ' .. rms)
  h.eq(flips, 0, 'never the wrong way')
end

function T.aMeasuredBurst()
  -- 40 moves of 4 sent in 12 ms (Windows made them 3 each), as the game reported them without a button
  local v = { 22, 22, 28, 3, 3, 6, 9, 12, 15, 18, 21, 24, 27, 30, 30, 36, 39, 42, 45, 48, 51, 54 }
  local t = batch(v, 0)
  for i = 4, #v do t[i] = t[i] + 0.0084 end
  local raw = 0
  for _, x in ipairs(v) do raw = raw + x end
  local fixed = total(v, t)
  -- (about 120 moved: 82 if "3, 3" is a repeat, 85 if it starts a run again, as a real one showed it does)
  assert(fixed >= 80 and fixed <= 125, 'what the cursor really moved: ' .. fixed)
  assert(raw > 6 * fixed, 'the engine\'s sum was over six times as much: ' .. raw)
end

return T
