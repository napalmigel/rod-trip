-- a sound car, and something in the way of its left front door: { model, config, what }
L = L or {}
local c = beamngFishing_core
local W, parts, items = require('beamngFishing/trip/workshop'), require('beamngFishing/trip/parts'), require('beamngFishing/items')
if L.id and be:getObjectByID(L.id) then be:getObjectByID(L.id):delete() end
if L.other and be:getObjectByID(L.other) then be:getObjectByID(L.other):delete() end
if L.item and items.get(L.item) then items.remove(L.item) end
if L.wall then L.wall:delete() end
L.other, L.item, L.wall, L.out = nil, nil, nil, nil
L.at = L.at or vec3(getPlayerVehicle(0):getPosition()) + vec3(6, 0, 0)
local v = core_vehicles.spawnNewVehicle(L.model, { config = L.config, pos = L.at + vec3(0, 0, 0.4), rot = quat(0, 0, 0, 1), autoEnterVehicle = false })
L.id = v:getId()
return tostring(L.id)
