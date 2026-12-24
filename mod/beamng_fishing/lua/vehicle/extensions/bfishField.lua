-- A place bad for electronics, felt by the car you're in (beamngFishing/trip/field.lua loads this into it and says how bad it is, five times a second): its ignition
-- drops out for a blink, its lights with it, more often the nearer you are. Let go of, all is as it was; silent for a second, it lets go by itself.
local M = {}

M.CUT_S = { 0.12, 0.45 }   -- s a drop-out lasts
M.CUTS = 1.6               -- a second, in the worst of it
M.HOLD_S = 1.2             -- s without a word from the game's side: over

local k, quiet, dark, lights = 0, 0, 0, nil

function M.set(x)
  k, quiet = math.max(0, math.min(1, tonumber(x) or 0)), 0
end

local function light(on)
  if on then
    if lights then electrics.setLightsState(lights) end
    lights = nil
  elseif not lights and (electrics.values.lights_state or 0) > 0 then
    lights = electrics.values.lights_state
    electrics.setLightsState(0)
  end
end

local function updateGFX(dt)
  if dt <= 0 then return end
  quiet = quiet + dt
  if quiet > M.HOLD_S then k = 0 end
  if dark > 0 then
    dark = dark - dt
    if dark <= 0 then light(true) end
  end
  if k <= 0.02 or dark > 0 then return end
  if math.random() < M.CUTS * k * dt then
    dark = M.CUT_S[1] + (M.CUT_S[2] - M.CUT_S[1]) * math.random() * (0.4 + 0.6 * k)
    for _, e in ipairs(powertrain.getDevicesByCategory('engine') or {}) do
      if e.cutIgnition then e:cutIgnition(dark) end
    end
    if math.random() < 0.6 then light(false) end
  end
end

M.updateGFX = updateGFX
M.onReset = function() k, dark, lights = 0, 0, nil end

return M
