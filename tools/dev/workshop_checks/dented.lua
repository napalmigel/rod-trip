-- a road begun with a first car of a kind (wsModel), its old dent on it: wsCar is it then (dented.lua again, till it says so)
local C = beamngFishing_core
local career = C.trip.area('career')
if not C.trip.active() then
  local c = require('beamngFishing/trip/career')
  if c.dev and c.dev.only then c.dev.only(wsModel or 'covet') end
  local ok, why = C.trip.start(c.choice(wsHard or 'fair'))
  return 'begun: ' .. tostring(ok) .. ' ' .. tostring(why)
end
for _, r in pairs(career.mine()) do if r.vid and be:getObjectByID(r.vid) then wsRec, wsCar = r, r.vid end end
return wsCar and wsRec.model .. ' ' .. wsCar .. ' busy ' .. tostring(C.trip.dev.workshop.cars.busy(wsCar)) or 'not there yet'
