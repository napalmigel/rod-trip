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
local function part(id, x, y, z) return { kind = 'gear', rec = { kind = 'camp', id = 'part', unit = id, big = true, half = { x, y, z } } } end
local function axle() return part('susp_R', 0.8, 0.1, 0.1) end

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

-- The big ones lie in the car, the small ones have squares: by their size, and what no backpack takes is big.
function T.bigAndSmall()
  for _, t in ipairs({ { kind = 'cooler' }, { kind = 'freezer' }, gear('camp', 'jack'), gear('camp', 'reactor'), gear('camp', 'boat'), gear('camp', 'childseat'), gear('camp', 'lantern'), axle(),
    part('engine', 0.3, 0.32, 0.33), part('tyre', 0.1, 0.32, 0.32) }) do h.eq(places.big(t), true, t.rec and (t.rec.unit or t.rec.id) or t.kind) end
  for _, t in ipairs({ gear('rod', 'deepsea'), gear('reel', 'spin'), gear('bait', 'worm'), gear('camp', 'jerrycan'), gear('camp', 'mug'), gear('camp', 'rest'), gear('camp', 'towrope'),
    { kind = 'fish', c = { id = 'wels', kg = 60, len = 2 } }, { kind = 'gear', rec = { kind = 'camp', id = 'part', unit = 'plug', half = { 0.02, 0.02, 0.05 } } } }) do
    h.eq(places.big(t), false, t.rec and (t.rec.unit or t.rec.id) or t.kind)
  end
  -- (each kind to its own half, whatever an older save says)
  local c = car('cooler', gear('bait', 'worm'), gear('rod', 'deepsea'), gear('camp', 'jack'))
  c.things[2].at, c.things[2].slot = { x = 0, y = 1.6, z = 0.9, w = 0.1, l = 0.1, h = 0.1, turn = 0 }, { c = 'boot' }
  c.things[4].slot = { c = 'grid', x = 1, y = 1 }
  c.sig = 'older'
  h.eq(places.arrange(c, zones()), true)
  for i, big in ipairs({ true, false, false, true }) do
    local t = c.things[i]
    h.eq(t.at ~= nil, big, i) h.eq(t.slot.c == 'grid', not big, i)
    if not big then assert(t.slot.x >= 1 and t.slot.y >= 1) end
  end
  assert(c.things[2].slot.x ~= c.things[3].slot.x or c.things[2].slot.y ~= c.things[3].slot.y)
  h.eq(places.arrange(c, zones()), false, 'and so they stay')
end

function T.packsEachWhereItFits()
  local c = car('cooler', gear('camp', 'boat'), axle(), gear('camp', 'chair'), 'keepnet')
  h.eq(places.arrange(c, zones()), true)
  local at = {}
  for i, t in ipairs(c.things) do at[i] = t.at assert(t.at, 'a place for thing ' .. i) end
  h.near(at[1].z, 0.51, 1e-9, 'the cooler on the floor of the boot')
  h.near(at[2].z, 0.69, 1e-9, "the boat's bag, too high for the boot, on the back seat")
  h.eq(at[3].long, true, 'the axle between the seats') h.eq(at[3].turn, 1, 'turned lengthwise') h.near(at[3].l, 1.6, 1e-9)
  assert(at[4].y > 1.4, 'the folded chair in the boot')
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

-- Soft things press into each other, boxes hardly: more of them go in than side by side, and what doesn't go in finds no place.
function T.pressedTogether()
  local z = places.boxZones(BOXES)
  local comps = places.comps(z)
  local function many(make, hard)
    local c, n = car(), 0
    for i = 1, 80 do
      local t = make()
      local at = places.spot(c, comps, t, nil, hard)
      if not at then break end
      t.at, c.things[i], n = at, t, i
    end
    return n, c
  end
  local function net() return { kind = 'keepnet' } end
  local beside, pressed = many(net, true), many(net)
  assert(pressed > beside, 'folded nets: ' .. beside .. ' beside each other, ' .. pressed .. ' pressed')
  local function freezer() return { kind = 'freezer' } end
  h.eq(many(freezer), many(freezer, true), 'a freezer does not give')
  -- (never through the lid)
  local _, c = many(net)
  for _, t in ipairs(c.things) do assert(t.at.z + t.at.h <= z[1].top + 1e-6 or t.at.z + t.at.h <= z[2].top + 1e-6) end
end

function T.putWhereYouPointed()
  local comps = places.comps(places.boxZones({ { x = 0, y = 1.6, z = 0.5, size = 'XL' } }))
  local b = comps[1]
  h.eq(b.id, 'boot') h.near(b.x1 - b.x0, b.nx * places.CELL, 1e-9)
  local c, t = car(), { kind = 'cooler' }
  t.at = places.spot(c, comps, t, { c = 'boot', at = { x = 0.2, y = 1.5 } })
  h.near(t.at.x, 0.2, 0.06) h.near(t.at.y, 1.5, 0.06)
  c.things[1] = t
  h.near(places.spot(c, comps, t, { c = 'boot', at = { x = 0.2, y = 1.5 } }).x, t.at.x, 1e-9, 'a thing is not in its own way')
  local at = places.spot(c, comps, { kind = 'livewell' }, { c = 'boot', at = { x = 0.2, y = 1.5 } })
  assert(apart(at, t.at), 'no room just there: beside it, as near as it goes')
  at = places.spot(c, comps, gear('camp', 'jack'), { c = 'boot', at = { x = -9, y = 1.6 } })
  h.near(at.x - at.w / 2, b.x0, 0.05, 'over the edge: pushed in')
  h.eq(places.spot(c, comps, t, { c = 'back' }), nil, 'no such seat')
end

-- What lay on something that's gone comes down, and what's in the way of a thing has a name.
function T.nothingHangsInTheAir()
  local z = places.boxZones({ { x = 0, y = 1.6, z = 0.5, size = 'XL' } })
  local c = car('cooler', gear('camp', 'chair'))
  places.arrange(c, z)
  local cooler, worm = c.things[1], c.things[2]
  worm.at = { x = cooler.at.x, y = cooler.at.y, z = cooler.at.z + cooler.at.h, w = worm.at.w, l = worm.at.l, h = worm.at.h, turn = 0 }
  places.stir(c)
  h.eq(places.arrange(c, z), false, 'it lies well there') h.near(worm.at.z, cooler.at.z + cooler.at.h, 1e-9)
  table.remove(c.things, 1)
  h.eq(places.arrange(c, z), true) h.near(worm.at.z, 0.5, 1e-9, 'down on the floor')
  h.eq(places.arrange(c, z), false)
  local radiator = part('bonnet', 0.55, 0.45, 0.05)
  c = car(radiator, gear('camp', 'triangle'))
  places.arrange(c, z)
  local way = places.inTheWay(c, places.comps(z)[1])
  h.eq(way.by, radiator) assert(way.share > 0.7, way.share) h.eq(way.n, 2)
end

-- A thing that came to rest at a point: in the boot, or on the roof, on the shut lid, on the road.
function T.whereItCameToRest()
  local z = places.boxZones({ { x = 0, y = 1.6, z = 0.5, size = 'XL' } })
  local comps = places.comps(z)
  h.eq(places.holds(comps, { 0, 1.6, 0.7 }), comps[1]) h.eq(places.holds(comps, { 0, 1.6, z[1].top + 0.05 }), nil, 'on the lid')
  h.eq(places.holds(comps, { 0, 1.6, 2.6 }), nil, 'on the roof') h.eq(places.holds(comps, { 0, 4.5, 0.7 }), nil, 'on the road')
  h.eq(places.holds(places.comps({}, 300), { 0, 0.5, 0.5 }), nil, 'nothing known of the car')
end

-- It gets to its place from where it was, no jump: at first where it was, at last where it will be, its axes square to each other all along.
function T.onItsWay()
  local function unit(v) local d = math.sqrt(v[1] ^ 2 + v[2] ^ 2 + v[3] ^ 2) return { v[1] / d, v[2] / d, v[3] / d } end
  local function cross(p, q) return { p[2] * q[3] - p[3] * q[2], p[3] * q[1] - p[1] * q[3], p[1] * q[2] - p[2] * q[1] } end
  local function dot(p, q) return p[1] * q[1] + p[2] * q[2] + p[3] * q[3] end
  for _, t in ipairs({ { kind = 'cooler' }, gear('camp', 'jack'), part('shock', 0.06, 0.06, 0.3) }) do
    local look = places.look(t)
    local to = { x = 0.1, y = 1.5, z = 0.5, w = 0.3, l = 0.3, h = 0.2, turn = 0 }
    for _, e in ipairs({ { { 1, 0.1, 0.2 }, { 0, 1, 0.3 } }, { { 0.1, 0.2, 1 }, { 1, 0, 0 } }, { { 0.3, 1, 0 }, { 0.1, 0.1, -1 } }, { { 1, 0, 0 }, { 0, 0.05, 1 } } }) do
      local ex = unit(e[1])
      local k = dot(ex, e[2])
      local ey = unit({ e[2][1] - ex[1] * k, e[2][2] - ex[2] * k, e[2][3] - ex[3] * k })
      local from = { x = 0.5, y = 2.5, z = 1.4, ey = ey, ez = cross(ex, ey) }
      local p0, y0 = places.pose(look, places.between(look, from, to, 0))
      local q0 = places.pose(look, { x = 0.5, y = 2.5, z = 1.4, h = 0, ex = ex, ey = ey, ez = from.ez })
      for i = 1, 3 do h.near(p0[i], q0[i], 1e-6) h.near(y0[i], ey[i], 1e-6) end
      local p1, q1 = places.pose(look, places.between(look, from, to, 1)), places.pose(look, to)
      for i = 1, 3 do h.near(p1[i], q1[i], 1e-6) end
      local m = places.between(look, from, to, 0.4)
      h.near(dot(m.ey, m.ez), 0, 1e-6) h.near(dot(m.ex, m.ex), 1, 1e-6)
    end
  end
end

-- An older save: whatever it was, everything is still in the car.
function T.nothingIsLost()
  local z = zones()
  local c = car('cooler', gear('camp', 'jerrycan'), gear('camp', 'jack'), 'keepnet', gear('rod', 'deepsea'))
  c.things[1].slot, c.things[2].slot = { c = 'boot', x = 3, y = 2 }, { c = 'boot', loose = true }
  c.things[3].slot, c.things[4].slot = { c = 'attic', x = 1, y = 1 }, 'junk'
  c.things[2].at = false
  c.sig = 'older'
  h.eq(places.arrange(c, z), true) h.eq(#c.things, 5)
  for _, i in ipairs({ 1, 3, 4 }) do local t = c.things[i] assert(t.at, i) h.eq(t.slot.x, nil) h.eq(t.slot.loose, nil) assert(t.slot.c == 'boot' or t.slot.c == 'back', t.slot.c) end
  for _, i in ipairs({ 2, 5 }) do h.eq(c.things[i].slot.c, 'grid') h.eq(c.things[i].at, nil) end
  local function many(litres)
    local v = car()
    for i = 1, 60 do v.things[i] = gear('camp', 'jack') end
    places.arrange(v, {}, litres)
    local n = 0
    for _, t in ipairs(v.things) do if t.at then n = n + 1 end h.eq(t.slot.c, 'boot') end
    return n
  end
  assert(many(200) < many(1200), 'nothing known of the car: its litres are its room') h.eq(places.comps({}, 300)[1].blind, true)
end

-- (an exhaust, a bumper, an axle: longer than a small bed is wide)
function T.aLongOneInAPickup()
  local z = places.boxZones({ { x = 0, y = 1.1, z = 0.77, size = 'XL', turned = true }, { x = 0.3, y = 2.1, z = 0.77, size = 'L' } })
  local function pipe() return part('exhaust', 0.06, 1.05, 0.06) end
  local c = car(pipe(), pipe(), 'cooler')
  places.arrange(c, z)
  local a, b = c.things[1].at, c.things[2].at
  h.near(a.z, 0.77, 1e-9, 'its end on the bed')
  assert(a.y - a.l / 2 > 0.4 and a.tilt > 0 and a.h > 0.5, 'leaning on the tailgate')
  assert(math.abs(a.x - b.x) > 0.05, 'the other beside it')
  h.near(c.things[3].at.z, 0.77, 1e-9, 'the cooler on the bed, not on the pipes')
  local o, y = places.pose(places.look(c.things[1]), a)
  assert(math.abs(y[3]) > 0.2 and o[3] > 0.77, 'its far end points up')
  local seat = places.seatZones({ { id = 'FL', x = 0.4, y = 0, z = 0.6, driver = true }, { id = 'FR', x = -0.4, y = 0, z = 0.6 } })
  h.eq(places.fits(nil, seat, pipe()), false, 'a two-seater has no room for it')
end

function T.keepTheirPlaces()
  local c, z = car('cooler', gear('camp', 'triangle'), gear('camp', 'jack')), zones()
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
  h.eq(places.fits(car(gear('rod', 'carbon')), z, { kind = 'cooler' }), true, '(an empty boot: a rod takes no room in it)')
  local low = car(part('shock', 0.05, 0.05, 0.05))
  low.things[1].at = { x = 0, y = 1.6, z = 0.5, w = 0.1, l = 0.1, h = 0.1, turn = 0 }
  h.eq(places.fits(low, z, { kind = 'cooler' }), false, 'no cooler balanced on a small thing')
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
