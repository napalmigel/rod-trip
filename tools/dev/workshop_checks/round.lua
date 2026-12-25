-- a round on the planet, how it stands: the car, its tank, where the road goes, gas stations and cars for sale near
local C = beamngFishing_core
local career = C.trip.area('career')
local s = C.trip.current().areas.career
local u = getPlayerVehicle(0)
local p = vec3(u:getPosition())
local out = { me = string.format('%.1f %.1f %.1f', p.x, p.y, p.z), money = C._profile().money, walking = gameplay_walk.isWalking(), stops = {}, leg = s.leg }
local v = career.view and career.view() or {}
out.car = v.car and { name = v.car.name, fuel = v.car.fuel, d = v.car.d }
for i, x in ipairs(s.road and s.road.stops or {}) do out.stops[i] = string.format('%s %.1f km', x.name, (x.m or 0) / 1000) end
out.keys = {}
for k, x in pairs(v) do if type(x) ~= 'table' then out.keys[k] = x else out.keys[k] = '{}' end end
local ok, S = pcall(require, 'beamngFishing/trip/carshop')
if ok and S.dev and S.dev.offers then local o = {} for i, e in ipairs(S.dev.offers(p) or {}) do if i < 6 then o[i] = tostring(e.name or e.model) .. ' ' .. tostring(e.price) .. ' ' .. tostring(e.d) end end out.offers = o end
return jsonEncode(out)
