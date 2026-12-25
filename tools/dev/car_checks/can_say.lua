-- what the card, the list, the can and the car say now
local s = beamngFishing_core._hud()
local F = beamngFishing_core.trip.area('fluids')
local d = F.read(Q.id) or {}
local out = {}
local t = s.tool
if t and t.can then out[#out + 1] = 'can ' .. tostring(t.can.liquid) .. ' ' .. t.can.words end
if t and t.flow then out[#out + 1] = string.format('%s %s %s%s%s', t.flow.way, tostring(t.flow.liquid), tostring(t.flow.name), t.flow.busy and ' BUSY' or '', t.flow.ok and '' or ' (' .. tostring(t.flow.why) .. ')') end
local k = {} for _, x in ipairs(s.itemKeys or {}) do k[#k + 1] = x.key .. ' ' .. x.text end
out[#out + 1] = 'keys: ' .. table.concat(k, ', ')
for _, r in ipairs(s.panel and s.panel.rows or {}) do if r.sel then out[#out + 1] = 'row ' .. r.id .. ' ' .. tostring(r.detail) .. ' ' .. tostring(r.way) .. ' from ' .. tostring(r.from) end end
out[#out + 1] = string.format('car oil %.3f coolant %.3f water %.2f', d.oil or -1, d.coolant or -1, d.water or -1)
out[#out + 1] = 'banner ' .. tostring(s.banner)
return table.concat(out, ' | ')
