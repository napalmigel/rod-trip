local out, n = {}, 0
for _, b in pairs(v.data.beams) do if obj:beamIsBroken(b.cid) then n = n + 1 local a, c = v.data.nodes[b.id1], v.data.nodes[b.id2] local k = tostring(b.partOrigin) .. ': ' .. tostring(a.name or a.cid) .. '-' .. tostring(c.name or c.cid) .. ' (' .. tostring(a.partOrigin) .. ' / ' .. tostring(c.partOrigin) .. ')' if #out < 14 then out[#out + 1] = k end end end
local e = {}
local f = obj:getDirectionVectorUp()
for _, x in pairs(v.data.nodes) do if type(x.name) == 'string' and x.name:match('^e%d') then e[#e + 1] = x.name .. ' ' .. string.format('%.2f', vec3(obj:getNodePosition(x.cid)):dot(vec3(f)) ) end end
table.sort(e)
return n .. ' torn: ' .. table.concat(out, '; ') .. '\n' .. table.concat(e, ' ')
