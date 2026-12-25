-- the pump in your hands, you beside tyre P.n of your car, looking at it
P = P or {}
local c = beamngFishing_core
local T = c.trip.dev.career.tyres or require('beamngFishing/trip/tyres')
if P.give then
  local it = c._items.get(c._items.carried())
  if not (it and it.kind == P.give) then
    if it then c._items.drop() end
    c.trip.area('fluids').dev.give(P.give, {})
  end
  P.give = nil
end
local o = be:getObjectByID(Q.id)
local v = core_vehicle_manager.getVehicleData(Q.id).vdata
for _, w in pairs(v.wheels) do if w.name == P.n then P.c = vec3(o:getPosition()) + (o:getNodePosition(w.node1) + o:getNodePosition(w.node2)) * 0.5 end end
local f, u = vec3(o:getDirectionVector()):normalized(), vec3(0, 0, 1)
local left = u:cross(f)
local side = P.n:sub(2, 2) == 'L' and 1 or -1
local foot = P.c + left * side * 1.25 + f * (P.along or 0.1)
local g = be:getSurfaceHeightBelow(foot + vec3(0, 0, 1.5))
getPlayerVehicle(0):setPositionRotation(foot.x, foot.y, g + 0.65, 0, 0, 0, 1)
_G.bfAt = P.c + vec3(0, 0, P.up or 0)
return tostring(P.c) .. ' ' .. tostring(c._items.carried())
