-- on foot, a trip on, a covet on flat ground 4 m ahead; the world's own things out of the way of the test
local T = beamngFishing_core.trip
if gameplay_walk and not gameplay_walk.isWalking() then gameplay_walk.setWalkingMode(true, nil, nil, true) end
if not T.active() then T.start({}) end
commands.setGameCamera()
local cars = T.dev.workshop.cars for id, it in pairs(beamngFishing_core._items.all()) do if it.kind == "part" then beamngFishing_core._items.remove(id) end end
if wsRec and wsRec.vid then cars.remove(wsRec) end
local me = getPlayerVehicle(0)
local p = wsAt or me:getPosition() wsAt = wsAt or vec3(p)
local g = be:getSurfaceHeightBelow(vec3(p.x + 4, p.y + 3, p.z + 5))
wsRec = { id = 'wtest', model = wsModel or 'covet', config = wsConfig, owner = 'you', at = { x = p.x + 4, y = p.y + 3, z = g + 0.3 }, km = 90000, looks = 0.6 }
wsCar = cars.spawn(wsRec)
return string.format('%s car %s walking %s at %s', tostring(T.active()), tostring(wsCar), tostring(gameplay_walk.isWalking()), tostring(p))
