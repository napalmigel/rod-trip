-- Turns the walker's view to a fishing thing, for tests of what's looked at: the first item of _G.bfKind ('cooler',
-- 'rod', 'boat' its bag ...), the pumped-up boat ('hull'), your car ('car'), or a point (_G.bfAt = vec3).
local I, kind, at = beamngFishing_core._items, _G.bfKind or 'cooler', _G.bfAt
if not at and kind == 'hull' then local b = require('beamngFishing/boat').out() at = b and vec3(b:getPosition()) + vec3(0, 0, 0.3) end
if not at and kind == 'car' then
  for i = 0, be:getObjectCount() - 1 do
    local o = be:getObject(i)
    local f = o:getJBeamFilename()
    if f ~= 'unicycle' and not f:find('bfish') then at = o:getSpawnWorldOOBB():getCenter() at = vec3(at) end
  end
end
if not at then for id, it in pairs(I.all()) do if it.kind == kind then at = I.frame(id).centre end end end
if not at then return 'no ' .. kind end
local u = getPlayerVehicle(0)
local cam = core_camera.getCameraDataById(u:getId())
local d = (at - core_camera.getPosition())
local n = d:normalized()
gameplay_walk.setRot(vec3(n.x, n.y, 0):normalized(), vec3(0, 0, 1))
cam.unicycle.rotVec.y = 180 + math.deg(math.asin(n.z))
return string.format('%s: %.2f m away', kind, d:length())
