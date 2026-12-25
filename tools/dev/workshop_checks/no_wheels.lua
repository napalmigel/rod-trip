local cars = beamngFishing_core.trip.dev.workshop.cars
if wsRec and wsRec.vid then cars.remove(wsRec) end
wsRec = { id = 'mineX', model = 'covet', owner = 'you', gone = { FL = true, FR = true, RL = true, RR = true }, at = { x = 785.1, y = -144.26, z = 144.7 }, km = 90000, looks = 0.6, name = 'Ibishu Covet' }
beamngFishing_core.trip.current().areas.career.mine[wsRec.id] = wsRec
wsCar = cars.spawn(wsRec) return tostring(wsCar)
