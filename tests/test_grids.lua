-- grids.lua: the squares of a tray (and how many a thing takes in the backpack): a thing where it's put, or in the first free squares, and what an older save leaves
-- without any; and the page of a car's small things, which is never full.
require('stubs')
local h = require('helpers')
local grids = require('beamngFishing/grids')
local T = {}

local COMPS = { { id = 'tray', cols = 6, rows = 3 } }
local function fish(kg) return { kind = 'fish', c = { id = 'perch', kg = kg, len = 0.3 } } end
local function gear(kind, id) return { kind = 'gear', rec = { kind = kind, id = id } } end

function T.howMany()
  local function n(t) local w, hh = grids.cells(t) return w .. 'x' .. hh end
  h.eq(n(fish(0.4)), '2x1') h.eq(n(fish(4)), '3x2') h.eq(n(fish(20)), '4x2') h.eq(n(gear('camp', 'jerrycan')), '2x2') h.eq(n(gear('camp', 'nobody knows')), '1x1')
  h.eq(n({ kind = 'gear', rec = { kind = 'camp', id = 'part', cells = { 3, 1 } } }), '3x1', 'a thing of its own size')
end

function T.whereYouPutIt()
  local box = { things = {} }
  local a, b = fish(0.4), fish(0.5)
  a.slot = grids.find(box, COMPS, a, { c = 'tray', x = 4, y = 2 })
  box.things[1] = a
  h.eq(a.slot.x, 4) h.eq(a.slot.y, 2)
  local s = grids.find(box, COMPS, b, { c = 'tray', x = 5, y = 2 })
  h.eq(s.x .. '.' .. s.y, '1.1', 'taken: the first free ones')
  h.eq(grids.find(box, COMPS, b, { c = 'tray', x = 99, y = 99 }).x, 5, 'over the edge: pushed in')
  h.eq(grids.find(box, COMPS, a, { c = 'tray', x = 5, y = 2 }).x, 5, 'a thing is not in its own way')
  h.eq(grids.find(box, COMPS, { kind = 'freezer' }) ~= nil, true) h.eq(grids.find(box, COMPS, a, { c = 'attic' }), nil)
end

function T.fullIsFull()
  local box, n = { things = {} }, 0
  while n < 50 do
    local t = fish(0.4)
    t.slot = grids.find(box, COMPS, t)
    if not t.slot then break end
    n = n + 1
    box.things[n] = t
  end
  h.eq(n, 9)
end

function T.settlesWhatHasNone()
  local box = { things = { fish(0.4), fish(1), { kind = 'keepnet', slot = { c = 'attic', x = 1, y = 1 } }, { kind = 'livewell', slot = { c = 'tray', x = 1, y = 1 } }, fish(20) } }
  h.eq(grids.settle(box, COMPS), true)
  h.eq(box.things[4].slot.x, 1, 'one that has its squares keeps them') for i = 1, 4 do h.eq(box.things[i].slot.c, 'tray', i) end
  h.eq(box.things[5].slot, nil, 'no room: it is in there all the same') h.eq(#box.things, 5)
  h.eq(grids.settle(box, COMPS), false, 'settled')
end

-- A car's small things: one page, as many rows as they take.
function T.aCarsPage()
  local car = { things = { { kind = 'cooler', at = {}, slot = { c = 'boot' } } } }
  h.eq(grids.carPage(nil).rows, 3) h.eq(grids.carPage(car).rows, 3)
  for i = 1, 60 do
    local t = i % 3 == 0 and gear('camp', 'jerrycan') or i % 3 == 1 and gear('bait', 'worm') or fish(3)
    t.slot = grids.inCar(car, t)
    car.things[#car.things + 1] = t
  end
  local function each()
    local seen = {}
    for i, t in ipairs(car.things) do
      if t.slot.c == 'grid' then
        local w, hh = grids.cells(t)
        assert(t.slot.x >= 1 and t.slot.x + w - 1 <= grids.CAR_COLS, i)
        for x = t.slot.x, t.slot.x + w - 1 do for y = t.slot.y, t.slot.y + hh - 1 do
          assert(not seen[x .. '.' .. y], 'one thing in each square') seen[x .. '.' .. y] = true
          assert(y <= grids.carPage(car).rows)
        end end
      end
    end
  end
  each()
  h.eq(car.things[1].slot.c, 'boot')
  -- (where you put it, also under the last row; taken squares: the first free ones)
  local mug, rows = gear('camp', 'mug'), grids.carPage(car).rows
  mug.slot = grids.inCar(car, mug, { x = 7, y = rows + 1 })
  h.eq(mug.slot.y, rows + 1) h.eq(mug.slot.x, 7)
  car.things[#car.things + 1] = mug
  h.eq(grids.carPage(car).rows, rows + 1)
  local other = gear('camp', 'mug')
  other.slot = grids.inCar(car, other, { x = 7, y = rows + 1 })
  assert(other.slot.x ~= 7 or other.slot.y ~= rows + 1)
  -- (taken out of the middle: the others keep their squares)
  local was = car.things[20].slot
  table.remove(car.things, 5)
  local small = {}
  for _, t in ipairs(car.things) do if t.slot.c == 'grid' then small[#small + 1] = t end end
  h.eq(grids.settleCar(small), false) h.eq(car.things[19].slot, was)
  -- sorted: nothing lost, no more rows than before, the same twice
  grids.sortCar(car)
  each()
  assert(grids.carPage(car).rows <= rows + 1)
  local a = {}
  for i, t in ipairs(car.things) do a[i] = t.slot.x and t.slot.x .. '.' .. t.slot.y end
  grids.sortCar(car)
  for i, t in ipairs(car.things) do h.eq(t.slot.x and t.slot.x .. '.' .. t.slot.y, a[i]) end
  h.eq(car.things[1].slot.c, 'boot')
  -- a save with nonsense in it
  small[1].slot, small[2].slot, small[3].slot = { c = 'grid', x = 0, y = 1e9 }, { c = 'grid', x = 'a' }, nil
  h.eq(grids.settleCar(small), true)
  each()
  assert(grids.carPage(car).rows < 60)
end

return T
