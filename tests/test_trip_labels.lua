-- What a thing of the road says about itself in the inventory (trip/labels.lua): its bar and its facts.
require('stubs')
local h = require('helpers')
local labels = require('beamngFishing/trip/labels')
local T = {}

local function of(id, r) r = r or {} r.kind, r.id = 'camp', id return labels.of(r, function(m) return 'The ' .. m end) end
local function fact(l, k) for _, f in ipairs(l.facts) do if f.k == k then return f.v end end end

function T.aBattery()
  local l = of('carbattery', { charge = 0.62, cond = 0.7 })
  h.near(l.level, 0.62, 1e-9) h.eq(l.tone, 'charge') h.eq(fact(l, 'Charge'), '62 %') h.eq(fact(l, 'Starts a car'), 'yes')
  h.eq(fact(of('carbattery', { charge = 0.02 }), 'Starts a car'), 'no, it only clicks')
  h.near(of('carbattery').level, 0.9, 1e-9, 'one from the shop')
end

function T.aCan()
  local l = of('jerrycan', { of = 'coolant', l = 2.5 })
  h.near(l.level, 0.25, 1e-9) h.eq(l.tone, 'coolant') h.eq(fact(l, 'Full'), '2.5 of 10 l')
  l = of('jerrycan')
  h.eq(l.level, 0) h.eq(fact(l, 'In it'), 'nothing')
end

function T.aPart()
  local l = of('part', { cond = 0.63, model = 'miramar', km = 182400, name = 'Wheel' })
  h.near(l.level, 0.63, 1e-9) h.eq(fact(l, 'State'), 'worn, 63 %') h.eq(fact(l, 'Fits'), 'The miramar') h.eq(fact(l, 'Has run'), '182 400 km')
  h.eq(fact(of('part', { from = 'Ibishu Miramar', model = 'miramar' }), 'Fits'), 'Ibishu Miramar')
  h.eq(of('part', {}).level, nil, 'nothing known: no bar')
end

function T.theOthers()
  h.eq(fact(of('powerbank', { charge = 0.25 }), 'Gives you'), '+5 %')
  h.eq(fact(of('reactor', { cell = 0.75, jar = 0.12, stomach = { {}, {} } }), 'Fish in it'), '2 of 4')
  h.near(of('reactor', { cell = 0.75 }).level, 0.5, 1e-9)
  h.eq(fact(of('oiler', { l = 0.18 }), 'Oil in it'), '0.18 of 0.25 l')
  h.eq(of('mug'), nil) h.eq(labels.of({ kind = 'rod', id = 'stick' }), nil) h.eq(labels.of(nil), nil)
end

return T
