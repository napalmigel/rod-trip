-- Where a catch is kept: the cooler (one of gear.COOLERS, by the player's level), the keepnet, the livewell and the
-- chest freezer (gear.BOXES). Each holds so many kg, fish and ice together, and fish up to a size. A cooler stays at
-- its temperature while it has ice in it and warms toward the air without; ice melts faster the warmer the air. The
-- freezer keeps everything frozen; live fish stay alive in the livewell, and in the keepnet while it's in the water.
-- A box's state: { ice = kg of ice in it, temp = °C inside (nil: the air's) }; its contents (catch records) are kept
-- beside it (profile.lua: p.cooler for the cooler, p.boxes[kind].items for the rest). Pure
-- (tests/test_containers.lua); items.lua has their physical things.
local M = {}
local gear = require('beamngFishing/gear')
local freshness = require('beamngFishing/freshness')

M.KINDS = { 'cooler', 'keepnet', 'livewell', 'freezer' }   -- (the order the tackle box lists them in)
M.ICE_HOURS = 8             -- h a bag of ice lasts in a cooler at 20 °C (twice that at 10 °C; at 0 °C it keeps)
M.ICE_C = 0                 -- °C ice melts above
M.CHILL_S = 600             -- s for ice to bring a warm cooler two thirds of the way down to its temperature
M.LIFT_KG = 80              -- kg: the heaviest thing the player picks up (a full freezer stays where it stands)
M.STEP_S = 120              -- s: a long wait is followed in steps this long while the temperature still changes

local isKind = {}
for _, k in ipairs(M.KINDS) do isKind[k] = true end

function M.isBox(kind) return isKind[kind] == true end

-- The rules for a kind of box: a cooler's by its level, the rest from gear.BOXES.
function M.spec(kind, level)
  if kind == 'cooler' then
    local n = math.max(1, math.min(#gear.COOLERS, math.floor(tonumber(level) or 1)))
    return gear.COOLERS[n]
  end
  return gear.box(kind)
end

function M.normalize(state)
  state = type(state) == 'table' and state or {}
  state.ice = math.max(0, tonumber(state.ice) or 0)
  state.temp = tonumber(state.temp)
  return state
end

-- kg in it: its catch and its ice.
function M.load(items, state)
  local kg = state and tonumber(state.ice) or 0
  for _, c in ipairs(items or {}) do kg = kg + (tonumber(c.kg) or 0) end
  return kg
end

-- What it weighs as a thing in the world: empty, plus what's in it (kg).
function M.mass(spec, items, state)
  return (spec.mass or 1) + M.load(items, state)
end

-- Does catch c go in? true, or false and why: 'big' (bigger than its largest fish: carried loose), 'full'.
function M.fits(spec, items, state, c)
  local kg = tonumber(c.kg) or 0
  if spec.maxFish and kg > spec.maxFish then return false, 'big' end
  if M.load(items, state) + kg > spec.cap + 1e-9 then return false, 'full' end
  return true
end

-- Can it take ice (a cooler that keeps cold, not the bucket, the nets or the freezer)?
function M.takesIce(spec)
  return spec.temp ~= nil and spec.temp > freshness.FREEZE_C and spec.alive == nil
end

-- kg of ice put in: true, or false and why ('noice': it can't take ice, 'full').
function M.addIce(spec, items, state, kg)
  if not M.takesIce(spec) then return false, 'noice' end
  if M.load(items, state) + kg > spec.cap + 1e-9 then return false, 'full' end
  state.ice = (state.ice or 0) + kg
  return true
end

-- How fast its ice melts at air (°C): kg a second.
function M.meltRate(air)
  return gear.ICE.kg / (M.ICE_HOURS * 3600) * math.max(0, (tonumber(air) or freshness.AIR_C) - M.ICE_C) / 20
end

-- s its ice lasts at air (nil: no ice, math.huge: it doesn't melt).
function M.iceLeft(state, air)
  local ice = state and state.ice or 0
  if ice <= 0 then return nil end
  local r = M.meltRate(air)
  return r > 0 and ice / r or math.huge
end

-- °C inside it now (air: the air's temperature).
function M.temp(spec, state, air)
  if spec.alive or not spec.temp then return air end           -- (the bucket, the nets: as warm as the air)
  if spec.temp <= freshness.FREEZE_C then return spec.temp end -- (the freezer: plugged in)
  return state and state.temp or air
end

-- Does a live fish stay alive in it (wet: it's in the water)?
function M.keepsAlive(spec, wet)
  return spec.alive == true or (spec.alive == 'wet' and wet == true)
end

-- (h s pass with the inside going from t0 toward target with time constant tau: where it ends, and its mean)
local function settle(t0, target, tau, h)
  local k = math.exp(-h / tau)
  return target + (t0 - target) * k, target + (t0 - target) * tau / h * (1 - k)
end

-- dt seconds pass for a box (spec, its state, its contents) with the air at air (°C); wet: it's in the water (a
-- keepnet). The ice melts and the inside chills or warms (a cooler); its catch lives on or spoils at that temperature
-- (freshness.lua), or stays alive. A long wait gives the same as many short ones.
function M.age(spec, state, items, dt, air, wet)
  if dt <= 0 then return end
  air = tonumber(air) or freshness.AIR_C
  local keep = M.keepsAlive(spec, wet)
  local function ageAll(h, temp)
    for _, c in ipairs(items or {}) do
      if not (keep and (c.alive or 0) > 0) then freshness.age(c, h, temp) end
    end
  end
  if not M.takesIce(spec) then                                  -- (no temperature of its own to follow)
    if state then state.temp = nil end
    return ageAll(dt, M.temp(spec, state, air))
  end
  local left = dt
  while left > 1e-9 do
    local rate = M.meltRate(air)
    local iced = (state.ice or 0) > 0
    -- (with ice: down to its temperature, or the air's if that's colder; without: the air's)
    local target, tau = iced and math.min(spec.temp, air) or air, iced and M.CHILL_S or (spec.warmS or 3600)
    local t0 = state.temp or air
    -- a step: until the ice is gone, at most STEP_S while it's still changing (else all of it)
    local h = math.abs(t0 - target) > 0.01 and math.min(left, M.STEP_S) or left
    if iced and rate > 0 then h = math.min(h, state.ice / rate) end
    h = math.max(h, 1e-6)
    local t1, mean = settle(t0, target, tau, h)
    ageAll(h, mean)
    state.temp = t1
    if iced then
      state.ice = state.ice - rate * h
      if state.ice < 1e-6 then state.ice = 0 end
    end
    left = left - h
  end
end

-- Can the player lift it (kg: what it weighs now)?
function M.liftable(kg) return (tonumber(kg) or 0) <= M.LIFT_KG end

return M
