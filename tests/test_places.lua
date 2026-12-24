-- places.lua: career's storage boxes and the seats as floors to pack, things side by side, on top and on the next floor,
-- each keeping its place, how a model lies there, and picking one out with the eyes. The numbers are the Burnside's.
require('stubs')
local h = require('helpers')
local places = require('beamngFishing/places')
local T = {}

local BOXES = {
  { x = 0.63, y = 2.25, z = 0.51, size = 'M', turned = true }, { x = 0.32, y = 2.30, z = 0.51, size = 'M', turned = true },
  { x = 0.00, y = 2.30, z = 0.51, size = 'M', turned = true }, { x = -0.63, y = 2.25, z = 0.51, size = 'M', turned = true },
  { x = 0.00, y = 1.59, z = 0.63, size = 'M' },
}
local SEATS = { { id = 'FL', x = 0.469, y = 0.04, z = 0.68, driver = true }, { id = 'FR', x = -0.469, y = 0.04, z = 0.68 },
  { id = 'RL', x = 0.469, y = 0.88, z = 0.72 }, { id = 'RR', x = -0.469, y = 0.88, z = 0.72 } }

local function zones()
  local z = places.boxZones(BOXES)
  for _, s in ipairs(places.seatZones(SEATS)) do z[#z + 1] = s end
  return z
end

local function car(...)
  local c = { name = 'Burnside Special', things = {} }
  for _, k in ipairs({ ... }) do c.things[#c.things + 1] = type(k) == 'table' and k or { kind = k } end
  return c
end

local function gear(kind, id) return { kind = 'gear', rec = { kind = kind, id = id } } end

local function apart(a, b)
  return math.abs(a.x - b.x) >= (a.w + b.w) / 2 - 0.05 or math.abs(a.y - b.y) >= (a.l + b.l) / 2 - 0.05
    or a.z >= b.z + b.h - 1e-6 or b.z >= a.z + a.h - 1e-6
end

function T.theBootThenTheBench()
  local z = zones()
  h.eq(#z, 4, 'the boot, its shelf, the bench, the seat beside the driver')
  h.near(z[1].floor, 0.51, 1e-9)
  h.eq(z[3].back, true)
  h.eq(z[4].back, nil)
  h.near(z[3].rects[1][1], -0.719, 1e-6, 'one bench from door to door')
  h.near(z[4].rects[1][2], -0.219, 1e-6, "the driver's seat stays free")
end

function T.boxesOnBoxesRaiseTheRoof()
  local z = places.boxZones({ { x = 0, y = 1.6, z = 0.64, size = 'M' }, { x = 0, y = 1.6, z = 0.89, size = 'M' } })
  h.eq(#z, 1, 'one floor')
  h.near(z[1].top, 0.89 + 0.25 + places.HEAD, 1e-9, 'and room for two')
end

-- As big as it really is, not as the boxes career mode puts in it (the Covet's, the 800-Series', a pickup's: x, y as the game has them).
function T.aBootIsBiggerThanItsBoxes()
  local covet = places.boxZones({ { x = 0, y = 1.27, z = 0.44, size = 'M' }, { x = 0, y = 1.55, z = 0.44, size = 'M' } })
  local r = covet[1].rects
  local function size(z) local a, b, c, d = 9, -9, 9, -9 for _, q in ipairs(z.rects) do a, b, c, d = math.min(a, q[1]), math.max(b, q[2]), math.min(c, q[3]), math.max(d, q[4]) end return b - a, d - c end
  local w, l = size(covet[1])
  h.near(w, 0.91, 0.01) assert(l > 0.6 and l < 0.75, l)
  assert(r[1][3] < 1.0, 'toward the seats, not out of the back')
  local chair = gear('camp', 'chair')
  assert(places.fits(nil, covet, chair), 'the folded chair goes in') h.eq(places.fits(nil, covet, { kind = 'freezer' }), false)
  w = size(places.boxZones(BOXES)[1])
  h.near(w, 1.51, 0.01, 'wide enough already')
  local bed = places.boxZones({ { x = 0, y = 1.1, z = 0.77, size = 'XL' }, { x = 0, y = 2.1, z = 0.77, size = 'XL' } })
  h.near((size(bed[1])), 1.18, 0.01, 'a bed has walls')
  -- (a saloon's, the LeGran's: three boxes round the wheel arches)
  local saloon = places.boxZones({ { x = -0.33, y = 1.83, z = 0.51, size = 'M' }, { x = 0, y = 1.44, z = 0.51, size = 'M' }, { x = 0.33, y = 1.83, z = 0.51, size = 'M' } })
  assert(places.fits(nil, saloon, chair), 'the chair in a saloon') h.eq(places.fits(nil, saloon, gear('camp', 'boat')), false, 'the boat is too high')
  -- (two boxes a hand apart stand on one floor)
  local van = places.boxZones({ { x = 0, y = 0.72, z = 0.75, size = 'L' }, { x = 0, y = 1.32, z = 0.75, size = 'L' } })
  assert(places.fits(nil, van, chair))
end

-- The cooler first, then the folded chair: no floor is left for it, but there would be under the cooler.
function T.theFlatOnesUnderneath()
  local z = places.boxZones({ { x = -0.3, y = 1.67, z = 0.55, size = 'M', turned = true }, { x = 0, y = 1.67, z = 0.55, size = 'M', turned = true }, { x = 0.3, y = 1.67, z = 0.55, size = 'M', turned = true } })
  z[1].top = 1.25                                      -- (the 800-Series estate's)
  local c = car('cooler')
  places.arrange(c, z)
  local before = c.things[1].at
  c.things[2] = gear('camp', 'chair')
  h.eq(places.arrange(c, z), true)
  local cooler, chair = c.things[1].at, c.things[2].at
  h.near(chair.z, 0.55, 1e-9, 'the chair on the floor') h.near(cooler.z, 0.55 + chair.h, 1e-6, 'the cooler on it')
  h.near(before.z, 0.55, 1e-9)
  h.eq(places.arrange(c, z), false, 'and so they stay')
  -- (what finds no place either way is in the car all the same, and the others stay where they are)
  for _ = 1, 12 do c.things[#c.things + 1] = { kind = 'livewell' } end
  places.arrange(c, z)
  h.eq(c.things[14].at, false) h.near(c.things[2].at.z, 0.55, 1e-9)
  h.eq(places.arrange(c, z), false)
end

function T.packsEachWhereItFits()
  local c = car('cooler', gear('camp', 'boat'), gear('rod', 'deepsea'), gear('bait', 'worm'), 'keepnet')
  h.eq(places.arrange(c, zones()), true)
  local at = {}
  for i, t in ipairs(c.things) do at[i] = t.at assert(t.at, 'a place for thing ' .. i) end
  h.near(at[1].z, 0.51, 1e-9, 'the cooler on the floor of the boot')
  h.near(at[2].z, 0.69, 1e-9, "the boat's bag, too high for the boot, on the back seat")
  h.eq(at[3].long, true, 'the rod between the seats')
  assert(at[4].y > 1.4, 'the worms in the boot')
  assert(at[5].y > 1.4, 'the folded net beside them')
  for i = 1, #at do for j = i + 1, #at do
    assert(at[i].long or at[j].long or apart(at[i], at[j]), 'things ' .. i .. ' and ' .. j .. ' in each other')
  end end
end

-- (24 December 2026: a radiator stood on its edge in the boot, up through the lid; a bottle and a can of oil stood there as on a shelf)
function T.nothingStandsThatWouldFall()
  local function size(thing) local w, l, high = places.size(places.look(thing)) return high, w, l end
  for _, id in ipairs({ 'beer', 'oiler', 'sealant', 'lantern', 'jack', 'jerrycan', 'unbolter', 'mug', 'triangle' }) do
    local high, w, l = size(gear('camp', id))
    assert(high <= places.TIPS * math.min(w, l) + 1e-9, id .. ' stands ' .. high .. ' m high on ' .. math.min(w, l))
  end
  assert(size({ kind = 'cooler' }) > 0.29, 'a cool box stands on its foot') assert(size({ kind = 'freezer' }) > 0.8)
  local function part(x, y, z) return { kind = 'gear', rec = { kind = 'camp', id = 'part', unit = 'radiator', half = { x, y, z } } } end
  h.near(size(part(0.30, 0.05, 0.22)), 0.10, 1e-9, 'a radiator, thin from front to back: flat')
  h.near(size(part(0.10, 0.32, 0.32)), 0.20, 1e-9, 'a wheel, thin from side to side: flat')
  h.near(size(part(0.5, 0.6, 0.05)), 0.10, 1e-9, 'a bonnet: as it is')
  h.near(size(part(0.30, 0.32, 0.33)), 0.66, 1e-9, 'an engine is as broad as it is high')
  -- ... and its model lies the same way: its corners within the place it was given
  local look = places.look(part(0.30, 0.05, 0.22))
  local w, l, high = places.size(look)
  local pos, y, z = places.pose(look, { x = 0, y = 2, z = 0.5, w = w, l = l, h = high, turn = 0 })
  h.near(pos[3], 0.55, 1e-9) h.near(math.abs(y[3]), 1, 1e-9, 'its thin way is up') h.near(z[3], 0, 1e-9)
end

function T.whatIsInTheCarIsSeenInIt()
  local z = places.boxZones(BOXES)
  local c = car()
  for i = 1, 40 do
    c.things[i] = gear('camp', 'jerrycan')
    places.arrange(c, z)
    if not c.things[i].at then break end
  end
  local n = #c.things
  local loose = car()
  local squish = places.SQUISH
  places.SQUISH = {}
  for i = 1, 40 do loose.things[i] = gear('camp', 'jerrycan') places.arrange(loose, z) if not loose.things[i].at then break end end
  places.SQUISH = squish
  assert(n > #loose.things, 'squeezed in, more of them: ' .. n .. ' and ' .. #loose.things)
end

function T.aRodInAPickup()
  local z = places.boxZones({ { x = 0, y = 1.1, z = 0.77, size = 'XL', turned = true }, { x = 0.3, y = 2.1, z = 0.77, size = 'L' } })
  local c = car(gear('rod', 'deepsea'), gear('rod', 'deepsea'), 'cooler', gear('rod', 'carbon'))
  places.arrange(c, z)
  local a, b = c.things[1].at, c.things[2].at
  h.near(a.z, 0.77, 1e-9, 'its butt on the bed')
  assert(a.y - a.l / 2 > 0.4 and a.tilt > 0 and a.h > 0.5, 'leaning on the tailgate')
  assert(math.abs(a.x - b.x) > 0.05, 'the other beside it')
  h.near(c.things[3].at.z, 0.77, 1e-9, 'the cooler on the bed, not on the rods')
  h.eq(c.things[4].at.long, nil, 'the telescopic one, folded, lies on the bed')
  local o, y = places.pose(places.look(c.things[1]), a)
  assert(y[3] > 0.2 and o[3] > 0.77, 'the tip points up')
  local seat = places.seatZones({ { id = 'FL', x = 0.4, y = 0, z = 0.6, driver = true }, { id = 'FR', x = -0.4, y = 0, z = 0.6 } })
  h.eq(places.fits(nil, seat, gear('rod', 'deepsea')), false, 'a two-seater has no room for a boat rod')
  h.eq(places.fits(nil, seat, gear('rod', 'carbon')), true, 'a folded one lies on its seat')
end

function T.keepTheirPlaces()
  local c, z = car('cooler', gear('bait', 'worm'), gear('bait', 'bread')), zones()
  places.arrange(c, z)
  local worm, bread = c.things[2].at, c.things[3].at
  table.remove(c.things, 1)
  h.eq(places.arrange(c, z), false, 'nothing to do')
  h.eq(c.things[1].at, worm)
  h.eq(c.things[2].at, bread)
  h.eq(places.arrange(c, places.seatZones(SEATS)), true, 'other parts: packed anew')
  assert(c.things[1].at.y < 1.2, 'on the seats now')
end

function T.stacksAndRunsOut()
  local z = places.boxZones({ { x = 0, y = 1.6, z = 0.5, size = 'L' } })          -- (0.59 x 0.5 m, 0.6 m high)
  local c = car('cooler', 'cooler')
  places.arrange(c, z)
  h.near(c.things[2].at.z, 0.5 + c.things[1].at.h, 1e-6, 'one on the other')
  h.eq(places.fits(c, z, { kind = 'cooler' }), false, 'no third')
  h.eq(places.fits(car(gear('rod', 'carbon')), z, { kind = 'cooler' }), true, '(an empty boot)')
  local rod = car(gear('bait', 'worm'))
  rod.things[1].at = { x = 0, y = 1.6, z = 0.5, w = 0.1, l = 0.1, h = 0.1, turn = 0 }
  h.eq(places.fits(rod, z, { kind = 'cooler' }), false, 'no cooler balanced on a tub of worms')
  h.eq(places.fits(nil, z, { kind = 'freezer' }), false, 'a chest freezer in a small boot')
  h.eq(places.fits(nil, {}, { kind = 'freezer' }), true, 'nothing known of the car: the litres decide')
end

function T.nothingKnownIsNoPlace()
  local c = car('cooler')
  places.arrange(c, {})
  h.eq(c.things[1].at, false)
  h.eq(places.arrange(c, {}), false, 'and asked once')
  c.things[1].at = { x = 'junk' }
  places.arrange(c, zones())
  assert(c.things[1].at.z, 'a broken save is packed anew')
  local stow, p = require('beamngFishing/stow'), require('beamngFishing/profile').new()
  p.cars = { van = car('cooler', { kind = 'fish', c = { id = 'pike', kg = 3 } }) }
  p.cars.van.things[2].at = false
  stow.take(p, 'van', 1)
  h.eq(p.cars.van.things[1].at, nil, 'room again: it is looked for anew')
end

function T.aModelFillsItsPlace()
  -- the corners of the model's box, posed, are the place's corners
  local fish = { kind = 'fish', c = { id = 'pike', len = 0.8 } }
  for _, t in ipairs({ { kind = 'cooler' }, fish, gear('camp', 'rest'), gear('camp', 'boat') }) do
    for turn = 0, 1 do
      local look = places.look(t)
      local w, l, hi = places.size(look)
      if turn == 1 then w, l = l, w end
      local at = { x = 0.3, y = 1.9, z = 0.5, w = w, l = l, h = hi, turn = turn }
      local o, y, z = places.pose(look, at)
      local x = { y[2] * z[3] - y[3] * z[2], y[3] * z[1] - y[1] * z[3], y[1] * z[2] - y[2] * z[1] }
      local lo, up = { 9, 9, 9 }, { -9, -9, -9 }
      for _, cx in ipairs({ 1, 4 }) do for _, cy in ipairs({ 2, 5 }) do for _, cz in ipairs({ 3, 6 }) do
        for k = 1, 3 do
          local v = o[k] + (x[k] * look.box[cx] + y[k] * look.box[cy] + z[k] * look.box[cz]) * look.scale
          lo[k], up[k] = math.min(lo[k], v), math.max(up[k], v)
        end
      end end end
      h.near(lo[1], at.x - w / 2, 1e-6) h.near(up[1], at.x + w / 2, 1e-6)
      h.near(lo[2], at.y - l / 2, 1e-6) h.near(up[2], at.y + l / 2, 1e-6)
      h.near(lo[3], at.z, 1e-6, 'it stands on its floor') h.near(up[3], at.z + hi, 1e-6)
    end
  end
end

function T.theEyesPickOne()
  local c = car('cooler', gear('camp', 'boat'))
  places.arrange(c, zones())
  local a = c.things[1].at
  local list = { a, c.things[2].at }
  h.eq(places.hit(list, { a.x, a.y + 2, a.z + 0.15 }, { 0, -1, 0 }, 2.6), 1, 'from behind: the cooler')
  h.eq(places.hit(list, { a.x, a.y + 4, a.z + 0.15 }, { 0, -1, 0 }, 2.6), nil, 'too far')
  h.eq(places.hit(list, { 1.4, list[2].y, list[2].z + 0.2 }, { -1, 0, 0 }, 2.6), 2, 'through the side door: the bag')
end

return T
