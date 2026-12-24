-- The road rests while nobody is there (mode.lua asks it every frame). Nobody touched a key, a mouse or a wheel for AFTER_S and nothing moved:
-- then every clock of the road stands still, as in a paused game, but the game itself goes on. The first touch, and it all goes on where it was:
-- nothing lost, and nothing given either (no storm waited out, no engine cooled for nothing, no ice kept, no night slept through).
-- Where something is watched (a line out, a fire, the reactor on the boil, your cord in something, you in your chair) it takes WATCH_S: sitting
-- there and looking is a way to play.
-- The rule is pure (step, far); the signs are gathered in look().
local M = {}

M.AFTER_S = 300             -- s without a sign of anybody ...
M.WATCH_S = 900             -- ... and with something on that one watches
M.MOVES_MS = 0.3            -- m/s: you, or the car you're in: slower is standing
M.TURN = 0.02               -- how far the view must turn to be somebody's doing (the length between the two ways, about 1.2 deg: an idling engine shakes it less)
M.ASK_S = 2                 -- s between questions to the car you sit in what its controls do ...
M.ASK_FROM = 20             -- ... asked only once it has been quiet this long
M.WHEEL = 0.04              -- of its way: what a wheel or a pedal must move (a wheel's sensor is never quite still)

function M.new() return { idle = 0, on = false } end

-- dt: s, real. o: { touched, moving, hold (it's dark, a menu of the game: not now), watched }. Returns 'rest', 'wake' or nil.
function M.step(r, dt, o)
  if o.touched or o.moving then r.idle = 0
  elseif not o.hold then r.idle = r.idle + dt end
  local on = r.idle > 0 and (r.on or not o.hold and r.idle >= (o.watched and M.WATCH_S or M.AFTER_S))
  if on == r.on then return nil end
  r.on = on
  return on and 'rest' or 'wake'
end

-- Are two lists of numbers farther apart than eps, anywhere?
function M.far(a, b, eps)
  if not a or not b or #a ~= #b then return true end
  for i = 1, #a do if math.abs(a[i] - b[i]) > eps then return true end end
  return false
end

------------------------------------------------------------------------------------------
-- the signs

local touched = false
local way = nil             -- where you looked when you were last heard of
local wheel = nil           -- { car, the numbers of its controls } then
local askIn, asked = 0, nil

function M.touched() touched = true end

-- The controls of the car asked, as it answers (mode.lua's says): numbers with commas between them.
function M.controls(id, s)
  if id ~= asked then return end
  local n = {}
  for x in tostring(s):gmatch('[^,]+') do n[#n + 1] = tonumber(x) or 0 end
  if not wheel or wheel.car ~= id then wheel = { car = id, at = n }
  elseif M.far(wheel.at, n, M.WHEEL) then wheel.at, touched = n, true end
end

local ASK = "local e = electrics.values local function v(x) return type(x) == 'number' and x or x and 1 or 0 end "
  .. "obj:queueGameEngineLua(string.format(\"if beamngFishing_core then beamngFishing_core.trip.controls(%d,'%.3f,%.3f,%.3f,%.3f,%.3f,%d,%d,%d,%d') end\", obj:getId(), "
  .. "v(e.steering_input), v(e.throttle_input), v(e.brake_input), v(e.clutch_input), v(e.parkingbrake_input), v(e.gearIndex), v(e.ignitionLevel), v(e.lights_state), v(e.signal_left_input) - v(e.signal_right_input)))"

-- What there is to see of somebody. pl: core.lua's player; tell(id, lua).
function M.look(r, dt, pl, tell)
  local o = { touched = touched, moving = pl ~= nil and (pl.speed or 0) > M.MOVES_MS }
  touched = false
  local f = core_camera and core_camera.getForward and core_camera.getForward()
  if f then
    local now = { f.x, f.y, f.z }
    if not way or M.far(way, now, M.TURN) then
      if way then o.touched = true end
      way = now
    end
  end
  askIn = askIn - dt
  if pl and not pl.walking and pl.veh and r.idle >= M.ASK_FROM then
    if askIn <= 0 then
      askIn, asked = M.ASK_S, pl.veh:getId()
      tell(asked, ASK)
    end
  elseif wheel then wheel, asked = nil, nil end
  return o
end

function M.forget() touched, way, wheel, asked, askIn = false, nil, nil, nil, 0 end

return M
