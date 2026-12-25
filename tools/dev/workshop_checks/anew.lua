local cars = beamngFishing_core.trip.dev.workshop.cars
wsRes = 'pending'
cars.rebuild(wsCar, wsChange or {}, function(ok, a) wsRes = { ok = ok, a = a } end)
return 'asked'
