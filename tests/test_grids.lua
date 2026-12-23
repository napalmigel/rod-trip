-- grids.lua: a car's compartments at their real size, things in cells of their own, big ones only where they fit, a
-- thing moved, and what an older save or another boot leaves without cells. The numbers are the Burnside's.
require('stubs')
local h = require('helpers')
local places = require('beamngFishing/places')
local grids = require('beamngFishing/grids')
local T = {}

local function zones()
  local z = places.boxZones({
    { x = 0.63, y = 2.25, z = 0.51, size = 'M', turned = true }, { x = 0.32, y = 2.30, z = 0.51, size = 'M', turned = true },
    { x = 0.00, y = 2.30, z = 0.51, size = 'M', turned = true }, { x = -0.63, y = 2.25, z = 0.51, size = 'M', turned = true },
    { x = 0.00, y = 1.59, z = 0.63, size = 'M' } })
  for _, s in ipairs(places.seatZones({ { id = 'FL', x = 0.469, y = 0.04, z = 0.68, driver = true },
    { id = 'FR', x = -0.469, y = 0.04, z = 0.68 }, { id = 'RL', x = 0.469, y = 0.88, z = 0.72 },
    { id = 'RR', x = -0.469, y = 0.88, z = 0.72 } })) do z[#z + 1] = s end
  return z
end

local function gear(kind, id) return { kind = 'gear', rec = { kind = kind, id = id } } end
local function fish(kg) return { kind = 'fish', c = { id = 'perch', kg = kg, len = 0.3 } } end

function T.eachPlaceAtItsSize()
  local c = grids.compartments(zones(), 730)
  h.eq(#c, 3, 'boot, back seat, front seat')
  h.eq(c[1].name, 'Boot') h.eq(c[2].name, 'Back seat') h.eq(c[3].name, 'Front seat')
  h.eq(#c[1].zones, 2, 'the boot and its shelf are one')
  h.eq(c[1].cols, 8, 'as wide as the car')
  assert(c[2].cols * c[2].rows > c[3].cols * c[3].rows, 'a bench holds more than a seat')
  local n = 0
  for _, q in ipairs(c) do n = n + q.cols * q.rows end
  assert(n > 60 and n < 130, 'cells in all: ' .. n)
end

function T.nothingKnownOfTheCar()
  local small, big = grids.compartments({}, 200), grids.compartments({}, 1200)
  h.eq(#small, 1)
  assert(big[1].cols * big[1].rows > small[1].cols * small[1].rows, 'by its litres')
end

function T.aLoadBedIsNoBoot()
  local z = places.boxZones({ { x = 0, y = 1.5, z = 0.6, size = 'XL' }, { x = 0, y = 2.6, z = 0.6, size = 'XL' } })
  h.eq(grids.compartments(z, 1500)[1].name, 'Load bed')
end

function T.bigThingsNeedABigPlace()
  local c = grids.compartments(zones(), 730)
  local s, why = grids.find(nil, c, gear('camp', 'boat'), { c = 'boot' })
  h.eq(s, nil, "the boat's bag is too high for the boot")
  h.eq(why, 'too big for the boot')
  h.eq(grids.find(nil, c, gear('camp', 'boat')).c, 'back', 'it goes on the back seat')
end

-- A folding chair goes folded: flat in a boot, across the back seat. (It counted as standing open, 90 cm high: into nothing but a load bed.)
function T.theChairIsFolded()
  local chair = { kind = 'gear', rec = { kind = 'camp', id = 'chair' } }
  local w, l, high = places.size(places.look(chair))
  assert(high < 0.15 and w < 0.7 and l < 0.95, string.format('%.2f %.2f %.2f', w, l, high))
  local boot = { { floor = 0.4, top = 0.95, rects = { { -0.6, 0.6, 1.2, 2.0 } } } }
  local seats = places.seatZones({ { id = 'RL', x = -0.35, y = 0.6, z = 0.5 }, { id = 'RR', x = 0.35, y = 0.6, z = 0.5 }, { id = 'FR', x = -0.35, y = -0.3, z = 0.5 } })
  for _, z in ipairs(seats) do boot[#boot + 1] = z end
  local comps, says = grids.compartments(boot, 500), {}
  for _, c in ipairs(comps) do says[c.id] = grids.never(c, chair) end
  h.eq(says.boot, false) h.eq(says.back, false) h.eq(says.front, true, 'not on the front seat')
  local freezer = { kind = 'freezer' }
  for _, c in ipairs(comps) do h.eq(grids.never(c, freezer), true, 'a chest freezer in the ' .. c.name) end
  h.eq(select(2, grids.find(nil, comps, freezer, { c = 'boot', x = 1, y = 1 })), 'too big for the boot', 'the same said when it is let go')
end

function T.whereYouPutIt()
  local c = grids.compartments(zones(), 730)
  local car = { things = {} }
  local a, b = { kind = 'cooler' }, fish(0.4)
  a.slot = grids.find(car, c, a, { c = 'boot', x = 4, y = 2 })
  car.things[1] = a
  h.eq(a.slot.x, 4) h.eq(a.slot.y, 2)
  local s = grids.find(car, c, b, { c = 'boot', x = 5, y = 3 })
  h.eq(s.x .. '.' .. s.y, '1.1', 'taken: the first free cells there')
  s = grids.find(car, c, b, { c = 'boot', x = 99, y = 99 })
  h.eq(s.x, c[1].cols - 1, 'over the edge: pushed in')
  s = grids.find(car, c, a, { c = 'boot', x = 5, y = 2 })
  h.eq(s.x, 5, 'a thing is not in its own way')
end

function T.fullIsFull()
  local c = grids.compartments(zones(), 730)
  local car, n = { things = {} }, 0
  while n < 500 do
    local t = fish(0.4)
    t.slot = grids.find(car, c, t, { c = 'front' })
    if not t.slot then break end
    car.things[#car.things + 1] = t
    n = n + 1
  end
  assert(n >= 4 and 2 * n <= c[3].cols * c[3].rows, 'as many as there are cells: ' .. n)
  h.eq(select(2, grids.find(car, c, fish(0.4), { c = 'front' })), 'no room for it in the front seat')
  assert(grids.find(car, c, fish(0.4)), 'the boot has room')
  assert(grids.full(car, c) > 0 and grids.full(car, c) < 1)
end

function T.settlesWhatHasNoCells()
  local c = grids.compartments(zones(), 730)
  local car = { things = { { kind = 'cooler' }, fish(1), { kind = 'keepnet', slot = { c = 'attic', x = 1, y = 1 } },
    { kind = 'livewell', slot = { c = 'boot', x = 1, y = 1 } }, { kind = 'freezer' } } }
  h.eq(grids.settle(car, c), true)
  h.eq(car.things[4].slot.x, 1, 'one that has its cells keeps them')
  for i = 1, 4 do assert(car.things[i].slot, 'cells for thing ' .. i) end
  h.eq(car.things[3].slot.c ~= 'attic', true, 'no such place here')
  h.eq(grids.settle(car, c), false, 'settled')
  h.eq(grids.zonesOf(c, car.things[4]), c[1].zones)
end

return T
