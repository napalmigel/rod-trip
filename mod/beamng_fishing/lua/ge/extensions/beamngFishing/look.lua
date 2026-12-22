-- The mouse's look round on foot, made true again. With the mouse locked (the mod's look and the right button's
-- alike) the engine reports each mouse event as the cursor's distance from where it last put it back (the screen's
-- middle), and it puts it back now and then: at a frame, and a few times within one. A fast-polling mouse sends many
-- events between, so moves of 3 arrive as runs 3, 6, 9, 12 (measured on a 4 kHz mouse: a swing summed to
-- 73 times its real turn; tools/dev/mouseburst.ps1, mouseprobe3.lua). Each value's own move is its difference from the
-- one before in the same run. A run starts after a pause (a frame), where the value drops back to about one event's
-- move (the cursor put back: the hand doesn't turn back that fast), with the same small value again, or across the
-- middle; a value falling back slowly while still far out is the hand turning back. core.lua feeds the mouse's axes
-- through here (its BeamNGFishingLook map: on foot, only while it holds the mouse) to the game's camera. Pure
-- (tests/test_look.lua).
local M = {}

M.BATCH_GAP_S = 0.002       -- s: a pause longer than this (a frame: 4 ms or more) starts a run
M.SMALL = 4                 -- units: a value dropping back to this (or the same small value again) starts a run ...
M.STEP_X = 2.5              -- ... or to this many times a recent event's move: the cursor put back
M.STEP_EASE = 0.2           -- how fast "a recent event's move" follows the hand
M.JUMP = 300                -- units (about 26°): a run's first value bigger than this is the cursor put back in the
                            -- middle (the window focused again), not a move

-- One axis's state: the last value, when it came, and a recent event's move (units).
function M.new() return { last = nil, at = -math.huge, step = 2 } end

-- The move in an event's value v (the engine's units) that came at t (s), for one axis.
function M.step(s, v, t)
  local last = s.last
  local fresh
  if last == nil or t - s.at > M.BATCH_GAP_S or v == 0 or last == 0 or (v > 0) ~= (last > 0) then
    fresh = true                                       -- (a pause, nothing, or across the middle)
  elseif math.abs(v) > math.abs(last) then
    fresh = false                                      -- (further out the same way: the run going on)
  elseif v == last then
    fresh = math.abs(v) <= M.SMALL                     -- (a slow hand's 1, 1, 1; a run's repeat 27, 27, 42)
  else                                                 -- (fallen back: the cursor put back, or the hand turning)
    fresh = math.abs(v) <= math.max(M.SMALL, M.STEP_X * s.step)
  end
  local move
  if fresh then
    move = math.abs(v) > M.JUMP and 0 or v
  else
    move = v - last
  end
  if not fresh or math.abs(v) <= M.SMALL then          -- (a run's first value can be many events' moves)
    s.step = s.step + (math.abs(move) - s.step) * M.STEP_EASE
  end
  s.last, s.at = v, t
  return move
end

return M
