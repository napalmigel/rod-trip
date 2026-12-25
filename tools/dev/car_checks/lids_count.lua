-- our lids into it; what's touched is counted
be:getObjectByID(L.id):queueLuaCommand([[
  if not bfishLids then extensions.load('bfishLids') end
  bfishLids.watch(false)
  input.event('parkingbrake', 1, 1) electrics.setIgnitionLevel(0)
  dipBase = {}
  for _, b in pairs(v.data.beams) do if not b.wheelID and (b.beamType or 0) == 0 then dipBase[b.cid] = { obj:beamIsBroken(b.cid), obj:getBeamRestLength(b.cid) } end end
  function dipCount()
    local broken, bent, worst = 0, 0, 0
    for c, was in pairs(dipBase) do
      if obj:beamIsBroken(c) and not was[1] then broken = broken + 1
      else local x = math.abs(obj:getBeamRestLength(c) / math.max(0.01, was[2]) - 1) worst = math.max(worst, x) if x > 0.002 then bent = bent + 1 end end
    end
    return string.format('%d broken, %d bent (worst %.1f %%)', broken, bent, worst * 100)
  end
]])
return 1
