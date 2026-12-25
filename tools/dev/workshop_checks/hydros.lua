local o = {}
for _, h in ipairs(hydros.hydros) do o[#o + 1] = string.format('%s %s in %s out %s state %.3f cmd %.3f %s', tostring(h.inputSource), h.beamCID and 'beam ' .. h.beamCID or 'torsion ' .. tostring(h.cid), tostring(h.inLimit), tostring(h.outLimit), h.state, h.cmd or 0, tostring(h.partOrigin)) end
return table.concat(o, ' | ')
