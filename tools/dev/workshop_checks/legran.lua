local cars = beamngFishing_core.trip.dev.workshop.cars
for id in pairs(beamngFishing_core._items.all()) do beamngFishing_core._items.remove(id) end
if wsRec and wsRec.vid then cars.remove(wsRec) end
wsRec = { id = 'mineL', model = 'legran', owner = 'you', at = { x = 785.1, y = -144.26, z = 144.7 }, km = 218000, looks = 0.6, name = 'Bruckell LeGran' }
beamngFishing_core.trip.current().areas.career.mine[wsRec.id] = wsRec
wsCar = cars.spawn(wsRec) return tostring(wsCar)
