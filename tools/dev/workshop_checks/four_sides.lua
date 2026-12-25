W_, I_ = require("beamngFishing/trip/workshop"), beamngFishing_core._items
-- each of wsUnits off, then in from each of the car's four sides (its box, 0.45 m off, looking at its middle), then bolted on from the last one
wsPlay(function()
  if wsJack then R.jackUp() end
  local function side(i)                                  -- a place beside the car: { x, y } in the car's frame, and its middle
    local v = core_vehicle_manager.getVehicleData(wsCar).vdata
    local lo, hi = { 1e9, 1e9 }, { -1e9, -1e9 }
    for _, n in pairs(v.nodes) do for k, q in ipairs({ n.pos.x, n.pos.y }) do lo[k], hi[k] = math.min(lo[k], q), math.max(hi[k], q) end end
    local m = { (lo[1] + hi[1]) / 2, (lo[2] + hi[2]) / 2 }
    local p = ({ { hi[1] + 0.5, m[2] }, { lo[1] - 0.5, m[2] }, { m[1], hi[2] + 0.5 }, { m[1], lo[2] - 0.5 } })[i]
    return { p[1], p[2], 0 }, { m[1], m[2], 0.5 }
  end
  local names = { 'left', 'right', 'rear', 'front' }
  for _, u in ipairs(wsUnits) do
    if wsLidFor and wsLidFor[u] then R.lid(true) end
    R.off(u)
    local yes, id = {}, nil
    for i = 1, 4 do
      local p, m = side(i)
      id = R.pick(u)
      if not id then break end
      R.stand(p, m) R.wait(1.0)
      local pl = W_.dev.place()
      local at = pl and pl.pos and not pl.grey
      yes[#yes + 1] = names[i] .. (at and ' yes' or ' NO ' .. tostring(pl and (pl.why or pl.grey) or 'no car') .. ' / ' .. R.hud())
      if at and i < 4 then
        R.E() local n = R.set()[1]
        if not n then yes[#yes] = yes[#yes] .. ' but E did not' end
        if n then W_.dev.setin.out(n.l) R.wait(0.6) end
      elseif at then
        R.E()
        local p0 = R.pos()
        R.hand('unbolter') R.wait(0.5)
        local h, l = R.hud(), W_.dev.setin.dev.loose()
        local _, x = next(l)
        yes[#yes] = yes[#yes] .. ' | gun: ' .. h .. ', shows through: ' .. tostring(x and I_.get(x.item) and I_.get(x.item).tint)
        if wsPause then wsLog.go = 1 R.till(function() return wsShot == 1 end, 20) end
        local s, w = R.hold(18)
        R.till(function() return not next(W_.dev.setin.dev.loose()) end, 8) R.wait(1.5)
        yes[#yes] = yes[#yes] .. string.format(' | %.1f s, broken %s, moved %.3f, %s', s, tostring(R.brk()), R.moved(p0), R.sets())
        local g = I_.carried() if g then I_.drop() R.wait(2.2) local f = I_.frame(g) yes[#yes] = yes[#yes] .. string.format(' | gun put down: ghost %s, in something %s', tostring(I_.get(g) and I_.get(g).air), tostring(f and I_.inIt(g, f))) I_.remove(g) end
      end
    end
    R.log('%s: %s', u, table.concat(yes, '; '))
  end
end)
return 'on'
