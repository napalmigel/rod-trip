-- the road put away and gone on with, and the first 120 frames of a car of yours in it (wsMine: its key in 'mine'; wsPart: whose joints), as its own Lua sees them: wsT
wsT, wsSeen = {}, {}
wsMine, wsPart = wsMine or 'mineL', wsPart or 'legran_windshield'
_G.beamngFishingProbe = _G.beamngFishingProbe or {}
local n = 0
_G.beamngFishingProbe.tick = function()
  local t = beamngFishing_core.trip.current()
  local r = t and t.areas.career.mine[wsMine]
  local o = r and r.vid and be:getObjectByID(r.vid)
  if not o then return end
  if wsSeen[r.vid] == nil then wsSeen[r.vid] = 0 end
  wsSeen[r.vid] = wsSeen[r.vid] + 1
  if wsSeen[r.vid] > 160 then return end
  o:queueLuaCommand(string.format([[
    if not WSB then WSB, WSF, WST = {}, 0, 0 for _, b in pairs(v.data.beams) do if b.partOrigin == %q and type(b.beamStrength) == 'number' and b.beamStrength < 1e5 then WSB[#WSB + 1] = b end end end
    WSF = WSF + 1
    local broke, top, which, bent = 0, 0, '', 0
    for _, b in ipairs(WSB) do
      if obj:beamIsBroken(b.cid) then broke = broke + 1 else
        local s = math.abs(obj:getBeamStress(b.cid)) if s > top then top, which = s, tostring(v.data.nodes[b.id1].name) .. '-' .. tostring(v.data.nodes[b.id2].name) end
        bent = math.max(bent, obj:getBeamDeformation(b.cid)) end
    end
    local p, w = obj:getPosition(), obj:getVelocity()
    obj:queueGameEngineLua(string.format('wsT[#wsT + 1] = %%q', string.format('%d %%3d broke %%d top %%.0f %%s bent %%.0f z %%.3f vz %%.2f v %%.2f lift %%s', WSF, broke, top, which, bent, p.z, w.z, w:length(), tostring(bfishShop and bfishShop.lift and bfishShop.lift()))))]], wsPart, r.vid))
end
return 'on'
