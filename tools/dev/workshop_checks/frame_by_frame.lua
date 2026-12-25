wsPlay(function()
  local cars = R.W.dev.cars
  wsT = {}
  wsHooks.trc = function() local o = be:getObjectByID(wsCar) if o and wsTr then o:queueLuaCommand([[
    if not WSB then WSB = {} for _, b in pairs(v.data.beams) do if b.partOrigin == 'pickup_enginemounts' and v.data.nodes[b.id1].name == 'em1r' then WSB[#WSB + 1] = b.cid end end WSF = 0 end
    WSF = WSF + 1
    if WSF < 90 then
      local n, l = 0, {} for _, c in ipairs(WSB) do if obj:beamIsBroken(c) then n = n + 1 end l[#l + 1] = string.format('%.3f', obj:getBeamLength(c) / obj:getBeamRefLength(c)) end
      local p, e = obj:getPosition(), nil for _, x in pairs(v.data.nodes) do if x.name == 'e1r' then e = obj:getNodePosition(x.cid) end end
      local vel = obj:getVelocity()
      obj:queueGameEngineLua(string.format('wsT[#wsT + 1] = %q', string.format('%d: broken %d, %s, e1r z %.3f, car z %.3f v %.2f, held %s', WSF, n, table.concat(l, ' '), e.z, p.z, vel.z, tostring(bfishShop and bfishShop.lift and bfishShop.lift())))) end]]) end end
  wsTr = true
  cars.rebuild(wsCar, {}, function(ok, a) R.log('made anew: broken %s', tostring(a and a.broken)) end)
  R.wait(6) wsTr = nil wsHooks.trc = nil
end)
return 'on'
