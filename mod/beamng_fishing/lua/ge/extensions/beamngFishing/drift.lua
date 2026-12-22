-- A float drifting on a river: while it waits for a bite the current carries it downstream, as a trotted float runs
-- (cast upstream and across, and let it run down past you). How fast (the river's flow, slower toward the banks), how
-- far (DRIFT_MAX_M, and no further than the line reaches) and what holds it. Pure: core.lua moves the float, reads the
-- current (water.flowAt) and checks the water ahead for shallows and land (tests/test_drift.lua).
local M = {}

M.SPEED_SCALE = 0.6     -- m/s of drift for each m/s the river flows (slower than the surface: the line drags it)
M.MIN_SPEED = 0.2       -- m/s: the slowest drift mid-channel on running water (a lazy river still carries it)
M.MAX_SPEED = 1.8       -- m/s: the fastest (a mountain stream: quick, but the eye can still follow it)
M.STILL_FLOW = 0.05     -- m/s of flow: slower water counts as still (a canal, a weir pool): no drift
M.BANK_SLOW = 0.5       -- at the bank the float drifts this much slower than mid-channel (the current is slower there)
M.DRIFT_MAX_M = 35      -- m a float drifts from where it landed, at most: then it holds (the line checks it)
M.LINE_SLACK_M = 5      -- m past the rod's longest cast the line lets the float run: then it holds, out on a tight line
M.WAKE_M = 4            -- m of drift between the small rings the float leaves behind (the cue that it's moving)

function M.new() return { travelled = 0, on = false, speed = 0, sinceWake = 0 } end

-- The drift's speed (m/s) on a river flowing at flow m/s, at cross (0 mid-channel .. 1 at the bank).
function M.speed(flow, cross)
  local f = math.abs(tonumber(flow) or 0)
  if f < M.STILL_FLOW then return 0 end
  local v = math.max(M.MIN_SPEED, math.min(M.MAX_SPEED, f * M.SPEED_SCALE))
  local c = math.max(0, math.min(1, tonumber(cross) or 0))
  return v * (1 - M.BANK_SLOW * c * c)
end

local function hold(d, why)
  d.on, d.speed, d.held = false, 0, why
  return nil, why
end

-- One step of dt s. d: M.new(); flow: water.flowAt's { x, y, speed, cross } (nil: no river there); off: { x, y }, the
-- float from the player (flat); reach: m the line reaches (the rod's cast + LINE_SLACK_M; nil: no limit). Returns the
-- float's move dx, dy (and true when it's time for a ring behind it), or nil and why it holds: 'still' (no current
-- there), 'line' (out to the line's end: it runs on if the current brings it back), 'far' (DRIFT_MAX_M drifted) or
-- 'bank' (M.ground: shallows or land ahead). 'far' and 'bank' hold it for good.
function M.step(d, dt, flow, off, reach)
  if d.held == 'far' or d.held == 'bank' then return hold(d, d.held) end
  local v = flow and M.speed(flow.speed, flow.cross) or 0
  if v <= 0 then return hold(d, 'still') end
  if d.travelled >= M.DRIFT_MAX_M then return hold(d, 'far') end
  local step = math.min(v * (dt or 0), M.DRIFT_MAX_M - d.travelled)
  local dx, dy = flow.x * step, flow.y * step
  if reach and off then
    local now = math.sqrt(off.x * off.x + off.y * off.y)
    local after = math.sqrt((off.x + dx) ^ 2 + (off.y + dy) ^ 2)
    if after > reach and after > now then return hold(d, 'line') end
  end
  d.travelled = d.travelled + step
  d.on, d.speed, d.held = true, v, nil
  d.sinceWake = d.sinceWake + step
  local wake = d.sinceWake >= M.WAKE_M
  if wake then d.sinceWake = 0 end
  return dx, dy, wake
end

-- The water ahead is shallow or dry (core.lua's probe): the float is held there for good.
function M.ground(d) hold(d, 'bank') end

return M
