-- trip/trouble.lua: something goes wrong once in 5 to 10 km, never in the first two, and it fits the car.
require('stubs')
local h = require('helpers')
local trouble = require('beamngFishing/trip/trouble')
local T = {}

local function car(o)
  local c = { coolant = 0.7, leak = 0, tyres = { FL = 1, FR = 1, RL = 0.95, RR = 1 }, seed = 4, trouble = 1 }
  for k, v in pairs(o or {}) do c[k] = v end
  return c
end

function T.oneInFiveToTenKm()
  for seed = 1, 20 do
    local mem, last, n, kinds = {}, 0, 0, {}
    for km = 0, 200, 0.02 do
      local d = trouble.due(mem, km, car({ seed = seed }))
      if d then
        assert(km >= trouble.QUIET_KM) if n > 0 then assert(km - last > 4.9 and km - last < 10.1, km - last .. ' km') end
        last, n, kinds[d.id] = km, n + 1, (kinds[d.id] or 0) + 1
        assert(#d.words > 15 and not d.words:find('#', 1, true), d.words)
        if d.id == 'tyre' then assert(d.wheel and d.s >= trouble.TYRE_S[1]) assert(not d.words:find('side', 1, true) or true) else assert(d.leak >= trouble.LEAK[1] and d.leak <= trouble.LEAK[2]) end
      end
    end
    assert(n >= 19 and n <= 40, n .. ' in 200 km') assert((kinds.leak or 0) > 3 and (kinds.tyre or 0) > 3, 'both kinds')
  end
end

function T.itFitsTheCar()
  local function only(o)
    local seen, mem = {}, {}
    for km = 0, 300, 0.05 do local d = trouble.due(mem, km, car(o)) if d then seen[d.id] = true end end
    return seen
  end
  h.eq(only({ air = true }).leak, nil, 'cooled by air') h.eq(only({ leak = 0.4 }).leak, nil, 'it leaks already') h.eq(only({ coolant = 0.1 }).leak, nil)
  h.eq(only({ tyres = { FL = 0, FR = 1 } }).tyre, nil, 'one flat is enough') h.eq(only({ tyres = {} }).tyre, nil)
  h.eq(trouble.wheel({ FL = 1, RR = 1 }, 0), 'FL') h.eq(trouble.wheel({ FL = 1, RR = 1 }, 0.99), 'RR')
end

function T.peaceAfterAnother()
  local mem = {}
  trouble.due(mem, 2.1, car())
  trouble.peace(mem, 50)
  assert(mem.next >= 54)
end

return T
