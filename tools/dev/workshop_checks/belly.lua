-- wsPart 1: a car that never had wheels, on its belly: jacked, let down, the jack taken, made anew. 2: the road put away and gone on with
wsPlay(function()
  local J, cars, T = R.W.dev.jack, R.W.dev.cars, beamngFishing_core.trip
  local function at(what)
    wsJ = nil
    R.car():queueLuaCommand([[local n, b = 0, 0 for _, x in pairs(v.data.beams) do if obj:beamIsBroken(x.cid) then n = n + 1 elseif obj:getBeamDeformation(x.cid) > 0 then b = b + 1 end end local l = 1e9 for _, x in pairs(v.data.nodes) do l = math.min(l, obj:getNodePosition(x.cid).z) end obj:queueGameEngineLua(string.format('wsJ = { %d, %d, %.3f }', n, b, l + obj:getPosition().z))]])
    R.till(function() return wsJ end, 3)
    local p, j = R.pos(), J.at(wsCar)
    local g = be:getSurfaceHeightBelow(vec3(p.x, p.y, p.z + 1))
    R.log('%s: up %.3f base %s blocks %s, broken %s bent %s, lowest node %.3f over the ground, ref %.3f, speed %.3f', what, J.height(wsCar), tostring(j and j.base), tostring(j and j.blocks), tostring(wsJ and wsJ[1]), tostring(wsJ and wsJ[2]), wsJ and wsJ[3] - g or -1, p.z - g, R.car():getVelocity():length())
  end
  at('on its belly')
  J.set(wsCar, require('beamngFishing/profile').record(beamngFishing_core._profile(), 'camp', 'jack')) J.pumpBy(wsCar, 2) R.wait(6) at('jacked')
  J.letDown(wsCar) R.wait(6) at('let down') R.log('the jack: %s', tostring(J.take(wsCar) ~= nil)) R.wait(1) at('without it')
  R.till(function() return not cars.busy(wsCar) end, 10)
  cars.rebuild(wsCar, { lift = J.height(wsCar) }, function(ok, a) R.log('made anew: %s torn %s broken %s', tostring(ok), tostring(a and a.torn), tostring(a and a.broken)) end)
  R.wait(5) at('after it')
end)
return 'on'
