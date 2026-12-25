-- the jack under it again, pumped up, then you before it: the real E does the rest
wsPlay(function()
  local J = R.W.dev.jack
  R.empty()
  J.set(wsCar, require('beamngFishing/profile').record(beamngFishing_core._profile(), 'camp', 'jack')) J.pumpBy(wsCar, 2) R.wait(5)
  local j = J.at(wsCar)
  R.stand({ j.x + j.side * 1.5, j.y + 0.3, 0 }, { j.x + j.side * 0.35, j.y, 0.2 }) R.wait(1)
  R.log('up %.2f: %s', J.height(wsCar), R.hud())
  wsLog.go = 1 R.till(function() return wsShot == 1 end, 60)
  R.log('after E: up %.2f: %s', J.height(wsCar), R.hud())
  wsLog.go = 2 R.till(function() return wsShot == 2 end, 60)
  j = J.at(wsCar)
  R.log('after E again: blocks %s, the jack there %s, %d jacks in the bag; %s', tostring(j and j.blocks), tostring(j and j.rec ~= nil), beamngFishing_core._profile().camp.jack or 0, R.hud())
  R.stand({ 3.0, -3.1, 0 }, { 0, -0.4, 0.4 }) R.wait(1)
  wsLog.go = 3 R.till(function() return wsShot == 3 end, 60)
end)
return 'on'
