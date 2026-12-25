-- something at its left front door. L.what: 'engine', 'you', 'car', 'wall', 'wheel'
local o = be:getObjectByID(L.id)
local items, parts = require('beamngFishing/items'), require('beamngFishing/trip/parts')
local f, u = vec3(o:getDirectionVector()):normalized(), vec3(o:getDirectionVectorUp()):normalized()
local left = u:cross(f)
-- where the door's far edge is when it stands open: from the triangles' middle, outwards
local d = core_vehicle_manager.getVehicleData(L.id).vdata
local c, n = vec3(0, 0, 0), 0
for _, x in pairs(d.nodes) do if (x.partOrigin or ''):find('door_?F?L') then c = c + vec3(o:getPosition()) + o:getNodePosition(x.cid) n = n + 1 end end
c = c / math.max(1, n)
local out = L.dist or 0.55
local p = c + left * out - f * (L.back or 0.25)
local g = be:getSurfaceHeightBelow(vec3(p.x, p.y, p.z + 0.5))
p.z = g
if L.what == 'engine' or L.what == 'wheel' then
  local rec = parts.loose(L.what == 'wheel' and 'wheel_FL' or 'engine', 'pessima', 0.6, {})
  L.item = items.spawn('part', rec, p + vec3(0, 0, 0.45), f, true)
  return 'thing ' .. tostring(L.item) .. ' ' .. tostring(rec and rec.name) .. ' ' .. tostring(rec and rec.kg)
elseif L.what == 'car' then
  local v = core_vehicles.spawnNewVehicle('covet', { config = 'DXi_M', pos = c + left * (L.dist or 1.45) + vec3(0, 0, 0.2), rot = quatFromDir(-f, u), autoEnterVehicle = false })
  L.other = v:getId() return 'car ' .. L.other
elseif L.what == 'wall' then
  local w = createObject('TSStatic')
  w:setField('shapeName', 0, L.shape or '/art/shapes/objects/barrier_concrete.dae')
  w:setField('collisionType', 0, 'Visible Mesh')
  w:registerObject('dipWall' .. tostring(math.random(1e6)))
  w:setPosRot(p.x, p.y, p.z, 0, 0, 0, 1)
  L.wall = w
  return 'wall ' .. tostring(w:getField('shapeName', 0))
elseif L.what == 'you' then
  local me = getPlayerVehicle(0)
  spawn.safeTeleport(me, p + vec3(0, 0, 0.1), quatFromDir(-left, vec3(0, 0, 1)), nil, nil, nil, true)
  return 'you'
end
