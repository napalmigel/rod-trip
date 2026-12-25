-- the joints that are torn now in this car (vlua.py weak_list.lua car): which part, what kind, what each bears, how long it is and was meant to be
local out = {}
for _, b in pairs(v.data.beams) do
  if obj:beamIsBroken(b.cid) then
    local p, q = obj:getNodePosition(b.id1), obj:getNodePosition(b.id2)
    local a, c = v.data.nodes[b.id1], v.data.nodes[b.id2]
    out[#out + 1] = string.format('%d %s %s-%s type %s bears %s spring %s, %.3f long, made %.3f, short %s long %s group %s', b.cid, tostring(b.partOrigin), tostring(a.name), tostring(c.name), tostring(b.beamType), tostring(b.beamStrength),
      tostring(b.beamSpring), (vec3(p) - vec3(q)):length(), (vec3(a.pos) - vec3(c.pos)):length(), tostring(b.beamShortBound), tostring(b.beamLongBound), tostring(b.breakGroup))
  end
end
return #out .. '\n' .. table.concat(out, '\n')
