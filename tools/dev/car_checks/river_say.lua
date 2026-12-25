-- (what the engine of Q.id is doing, and what is written of it: call it twice, half a second between: the car answers a moment later)
local o = be:getObjectByID(Q.id)
o:queueLuaCommand([[
  local e = powertrain.getDevice('mainEngine')
  local w = 0 for i = 0, #v.data.nodes do if obj:inWater(i) then w = w + 1 end end
  obj:queueGameEngineLua(string.format('R.now = %q', string.format('rpm %.0f, flood %.2f, locked %s, broken %s, nodes in water %d, gear %s, %.0f km/h', e.outputAV1 * 9.5493, e.floodLevel or -1, tostring(e.isDisabled), tostring(e.isBroken), w, tostring(electrics.values.gear), electrics.values.wheelspeed * 3.6)))
]])
local F = beamngFishing_core.trip.area('fluids')
local e = F.engine(Q.id) or {}
local r = F.read(Q.id) or {}
return string.format('%s | drowned %s, dead %s, km %s, harm %s, oil %.2f', tostring(R.now), tostring(e.drowned), tostring(e.dead), tostring(e.km and math.floor(e.km)), e.harm and dumps(e.harm):gsub('%s+', ' ') or 'none', r.oil or -1)
