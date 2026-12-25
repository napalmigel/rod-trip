-- the pickup: on its blocks (a picture), up again, its four wheels set in and bolted on, let down, driven off
wsPlay(function()
  local J, cars, W = R.W.dev.jack, R.W.dev.cars, R.W
  local free = function() R.till(function() return not cars.busy(wsCar) end, 10) R.wait(0.4) end
  J.set(wsCar, require('beamngFishing/profile').record(beamngFishing_core._profile(), 'camp', 'jack')) J.pumpBy(wsCar, 1) R.wait(4)
  for _, w in ipairs({ 'FL', 'FR', 'RL', 'RR' }) do free() R.off('wheel_' .. w) end
  free() J.letDown(wsCar) R.wait(6) local jack = J.take(wsCar) R.empty()
  R.stand({ 3.3, -3.4, 0 }, { 0, -0.4, 0.4 }) R.wait(1)
  wsLog.go = 1 R.till(function() return wsShot == 1 end, 60)
  J.set(wsCar, jack) J.pumpBy(wsCar, 1) R.wait(4)
  for _, w in ipairs({ 'FL', 'FR', 'RL', 'RR' }) do
    free()
    local id = R.pick('wheel_' .. w)
    local hub = W.hub(wsCar, w)
    local c = require('beamngFishing/places').toCar(R.frame(), hub)
    R.stand({ c[1] + (c[1] > 0 and 1.1 or -1.1), c[2], 0 }, c) R.wait(1)
    R.E() local n = R.set()[1]
    if n then W.dev.setin.finish(n.l) R.wait(1.5) else R.log('%s: not set in (%s)', w, R.hud()) end
  end
  free() R.log('broken %s, missing: %s', tostring(R.brk()), table.concat(require('beamngFishing/trip/units').feet(cars.units(wsCar)), ', '))
  J.letDown(wsCar) R.wait(6)
  local j = J.at(wsCar) R.log('down: up %.3f blocks %s; the jack back %s; broken %s; speed %.3f', J.height(wsCar), tostring(j and j.blocks), tostring(J.take(wsCar) ~= nil), tostring(R.brk()), R.car():getVelocity():length())
  local p = R.pos()
  R.car():queueLuaCommand("electrics.setIgnitionLevel(3) controller.mainController.setGearboxMode('arcade') input.event('parkingbrake', 0, 1)") R.wait(3)
  R.car():queueLuaCommand("input.event('throttle', 0.5, 1)") R.wait(4) R.car():queueLuaCommand("input.event('throttle', 0, 1) input.event('brake', 1, 1)") R.wait(2)
  R.log('driven off: %.1f m, broken %s', R.moved(p), tostring(R.brk()))
end)
return 'on'
