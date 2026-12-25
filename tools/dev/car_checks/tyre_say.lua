-- (how a tyre stands, and what the pump says of it: P.n, P.car; the car is Q.id)
local s = beamngFishing_core._hud()
local T = require('beamngFishing/trip/tyres')
local o = {}
local t = s.tool
if t and t.can then o[#o + 1] = tostring(t.can.name) .. ' ' .. tostring(t.can.words) end
if t and t.flow then o[#o + 1] = t.flow.way .. ' ' .. t.flow.name .. (t.flow.busy and ' BUSY' or '') .. (t.flow.why and ' (' .. t.flow.why .. ')' or '') end
local k = {} for _, x in ipairs(s.itemKeys or {}) do k[#k + 1] = x.key .. ' ' .. x.text end
o[#o + 1] = table.concat(k, ', ')
for _, r in ipairs(s.panel and s.panel.rows or {}) do o[#o + 1] = r.id .. ' ' .. tostring(r.detail) .. (r.sel and '*' or '') .. (r.say and ' (' .. r.say .. ')' or '') end
o[#o + 1] = 'target ' .. tostring(s.target and s.target.name) .. ' ' .. tostring(s.target and s.target.detail)
o[#o + 1] = 'banner ' .. tostring(s.banner)
be:getObjectByID(Q.id):queueLuaCommand([[ local s = {} for i, w in pairs(wheels.wheels) do local d = v.data.wheels[i] s[#s + 1] = string.format('%s %.0f kPa of %s psi', w.name, (obj:getGroupPressure(v.data.pressureGroups[d.pressureGroup]) - 101325) / 1000, tostring(d.pressurePSI)) end table.sort(s) obj:queueGameEngineLua(string.format('P.car = %q', table.concat(s, ', '))) ]])
return table.concat(o, ' | ') .. ' || ' .. tostring(P.car)
