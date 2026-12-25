-- A car's gearbox as the game itself has it worn and harmed (powertrain/manualGearbox.lua and the others: getPartCondition, setPartCondition), for the car shop's bar (trip/carsale.lua): nothing of ours lies
-- on top of it. Its km come with the car's own (partCondition); what it has suffered is the game's damageFrictionCoef: 1 sound, and more with each gear crunched.
--   set(harm, km)   a used car comes with one that has suffered so much: written the way the game writes it
--   tell()          answers beamngFishing_core.tripSays('career', id, { gearbox = { km, harm, broken } })
local M = {}

local function box()
  if not (powertrain and powertrain.getDevice) then return nil end
  for _, n in ipairs({ 'gearbox', 'transmission' }) do
    local d = powertrain.getDevice(n)
    if d and d.setPartCondition and d.getPartCondition then return d end
  end
end

function M.set(harm, km)
  local g = box()
  if not g then return end
  local _, now = g:getPartCondition()
  local s = {}
  for k, x in pairs(type(now) == 'table' and now or {}) do s[k] = x end
  s.damageFrictionCoef = math.max(tonumber(s.damageFrictionCoef) or 1, tonumber(harm) or 1)
  g:setPartCondition(nil, (tonumber(km) or 0) * 1000, s, 1)
end

function M.tell()
  local g = box()
  if not g then return end
  local _, s = g:getPartCondition()
  if type(s) ~= 'table' then return end
  -- (the km of the part it's in, as the game counts them; a car that never was given any: what its clock says)
  local km = (electrics and electrics.values and tonumber(electrics.values.odometer) or 0) / 1000
  obj:queueGameEngineLua(string.format("if beamngFishing_core and beamngFishing_core.tripSays then beamngFishing_core.tripSays('career',%d,{gearbox={km=%.1f,harm=%.3f,broken=%s}}) end", obj:getId(), km,
    tonumber(s.damageFrictionCoef) or 1, tostring(s.isBroken == true)))
end

return M
