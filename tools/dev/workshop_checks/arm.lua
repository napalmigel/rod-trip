-- the joints the game draws to a length in a car's first half second (beamPrecompressionTime): how far each is from the length the game would give it, in mm; the bent ones only
local out = {}
for _, b in pairs(v.data.beams) do
  if type(b.beamPrecompressionTime) == 'number' and b.beamPrecompressionTime > 0 then
    local d = (obj:getBeamRestLength(b.cid) - obj:getBeamRefLength(b.cid) * b.beamPrecompression) * 1000
    if obj:beamIsBroken(b.cid) then out[#out + 1] = b.cid .. ' TORN' elseif math.abs(d) > 0.2 then out[#out + 1] = string.format('%d %.1f', b.cid, d) end
  end
end
return #out .. ' ' .. table.concat(out, ', ')
