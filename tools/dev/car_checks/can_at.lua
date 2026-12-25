-- your car's bonnet open, its coolant low, a can of Q.of, Q.l in your hands, you before it
Q = Q or {}
local c = beamngFishing_core
local F = c.trip.area('fluids')
local st = c.trip.dev.career.state()
local rec
for _, r in pairs(st.mine) do if r.vid and be:getObjectByID(r.vid) then rec = r end end
if not rec then return 'no car' end
Q.id = rec.vid
_G._scar = Q.id
if Q.set then F.apply(Q.id, Q.set) end
F.lids.use(Q.id, 'engine', true)
local it = c._items.get(c._items.carried())
if Q.of ~= nil then
  local R = require('beamngFishing/trip/fluidrules')
  if it and it.kind == 'jerrycan' then R.change(it.data, it.data.of or 'water', -20) if Q.of ~= '' then R.change(it.data, Q.of, Q.l) end
  elseif not F.dev.can(Q.of ~= '' and Q.of or nil, Q.l) then return 'hands not free' end
end
return rec.id .. ' ' .. rec.model .. ' ' .. tostring(Q.id) .. ' ' .. tostring(F.lids.state(Q.id, 'engine'))
