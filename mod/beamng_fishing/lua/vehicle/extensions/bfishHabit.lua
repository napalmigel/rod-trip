-- An old car's habit (beamngFishing/trip/habits.lua says which car has which): a harmless thing it does by itself, always at the same moment.
-- Loaded into a car you sit in on a trip. Answers the game side each time: beamngFishing_core.tripSays('career', id, { habit = id }).
--   set(id)   'honks' (its horn at a hard left turn), 'winks' (the right indicator after hard braking), 'flashes' (its lights over a bump), 'warns' (hazard
--             lights in reverse), 'greets' (its lights as the engine starts), 'bows' (its bonnet's latch lets go in reverse); nil: none
local M = {}

M.REST_S = 7                -- s it leaves you alone after each time
M.TURN, M.TURN_V = 0.55, 5  -- the wheel turned so far (0..1) at so many m/s: a hard turn
M.BRAKE = 0.7               -- the pedal so far down (at BRAKE_V m/s): hard braking
M.BRAKE_V = 7
M.BUMP = 6                  -- m/s2 up or down beyond gravity's: a bump
M.BACK_V = 0.8              -- m/s backwards ...
M.BACK_S = 1.4              -- ... for so long: reversing

local habit = nil
local rest, back = 2, 0
local after = nil           -- { t (s), fn }: what ends it again
local ran = nil             -- the engine was running

local function on(s, start, stop)
  start()
  after = { t = s, fn = stop }
  rest = M.REST_S
  obj:queueGameEngineLua(string.format("if beamngFishing_core then beamngFishing_core.tripSays('career', %d, { habit = %q }) end", obj:getId(), habit))
end

local function lights(n) electrics.setLightsState(n) end

local does = {
  honks = function(dt, e, v)
    if (e.steering_input or 0) < -M.TURN and v > M.TURN_V then on(0.22, function() electrics.horn(true) end, function() electrics.horn(false) end) end
  end,
  winks = function(dt, e, v)
    if (e.brake or 0) > M.BRAKE and v > M.BRAKE_V then on(2.6, function() electrics.set_right_signal(true) end, function() electrics.set_right_signal(false) end) end
  end,
  flashes = function(dt, e, v)
    if v > 3 and math.abs(sensors.gz + 9.81) > M.BUMP then
      local was = e.lights_state or 0
      on(0.28, function() lights(was == 2 and 1 or 2) end, function() lights(was) end)
    end
  end,
  warns = function(dt, e, v)
    if back > M.BACK_S then
      on(3.4, function() electrics.set_warn_signal(true) end, function() electrics.set_warn_signal(false) end)
    end
  end,
  greets = function(dt, e, v)
    local runs = (e.rpm or 0) > 400
    if ran == false and runs then
      local was = e.lights_state or 0
      on(0.7, function() lights(2) end, function() lights(was) end)
    end
    ran = runs
  end,
  bows = function(dt, e, v)
    if back <= M.BACK_S then return end
    for _, n in ipairs({ 'hoodLatchCoupler', 'hoodCoupler' }) do
      local c = controller.getController(n)
      if c and c.detachGroup then on(0.1, c.detachGroup, function() end) rest = 60 return end
    end
    habit = 'warns'                                    -- (no bonnet to speak of)
  end,
}

function M.set(id)
  if after then after.fn() after = nil end
  habit, rest, back, ran = does[id] and id or nil, 2, 0, nil
end

local function updateGFX(dt)
  if after then
    after.t = after.t - dt
    if after.t <= 0 then after.fn() after = nil end
  end
  if not habit or dt <= 0 then return end
  local e = electrics.values
  local way = obj:getVelocity():dot(obj:getDirectionVector())
  back = way < -M.BACK_V and back + dt or 0
  rest = rest - dt
  if rest > 0 or after then
    if habit == 'greets' then ran = (e.rpm or 0) > 400 end
    return
  end
  does[habit](dt, e, math.abs(way))
end

M.updateGFX = updateGFX
function M.onReset() after, back = nil, 0 end

return M
