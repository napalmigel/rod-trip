-- stow.lua: things packed in the cars: the room by a car's size, what a thing takes, in and out, a fish going into the
-- cooler that's there, gear leaving the world's list and coming back to it, saves repaired; market sales from a car.
require('stubs')
local stow = require('beamngFishing/stow')
local profile = require('beamngFishing/profile')
local freshness = require('beamngFishing/freshness')
local gear = require('beamngFishing/gear')
local h = require('helpers')
local T = {}

local function fish(id, kg) return freshness.start({ id = id or 'perch', name = 'Perch', kg = kg or 1, value = 10 }) end

function T.roomGoesWithTheCar()
  local hatch, saloon, van = stow.room(3.7, 1.6, 1.4), stow.room(5.2, 2.0, 1.64), stow.room(5.6, 2.0, 2.4)
  assert(hatch >= 150 and hatch < 250, 'a hatchback: ' .. hatch)
  assert(saloon > 550 and saloon < 850, 'a big saloon: ' .. saloon)
  assert(van > 1200, 'a van: ' .. van)
  h.eq(stow.room(0, 0, 0), stow.ROOM_MIN, 'never less than the least')
  h.eq(stow.room(18, 3, 4), stow.ROOM_MAX, 'nor more than the most')
end

function T.coolerInAndOut()
  local p = profile.new()
  h.eq(stow.put(p, 'burnside', 'Burnside Special', { kind = 'cooler' }, 400), true, 'in')
  h.eq(stow.find(p, 'cooler'), 'burnside', 'found there')
  h.eq(stow.load(p, 'burnside'), stow.COOLER_L[1], 'a bucket\'s worth')
  local t = stow.take(p, 'burnside')
  h.eq(t.kind, 'cooler', 'out again')
  h.eq(stow.find(p, 'cooler'), nil, 'in no car')
  h.eq(p.cars.burnside, nil, 'an empty car is forgotten')
  h.eq(stow.take(p, 'burnside'), nil, 'nothing left')
end

function T.aFishGoesInTheCoolerThere()
  local p = profile.new()
  stow.put(p, 'van', 'Van', { kind = 'cooler' }, 400)
  local ok, box = stow.put(p, 'van', 'Van', { kind = 'fish', c = fish('perch', 1) }, 400)
  h.eq(ok, true, 'in')
  h.eq(box, 'cooler', 'the bucket took it')
  h.eq(#p.cooler, 1, 'one in the cooler')
  h.eq(#stow.things(p, 'van'), 1, 'only the bucket in the car')
  ok, box = stow.put(p, 'van', 'Van', { kind = 'fish', c = fish('carp', 9) }, 400)
  h.eq(ok, true, 'the big one too')
  h.eq(box, nil, 'loose in the boot: too big for a bucket')
  h.eq(#stow.things(p, 'van'), 2, 'beside it')
end

function T.fullIsFull()
  local p = profile.new()
  p.boxes.freezer.owned = true
  local ok, why = stow.put(p, 'covet', 'Covet', { kind = 'freezer' }, 200)
  h.eq(ok, false, 'a freezer in a hatchback')
  h.eq(why, 'full', 'why')
  h.eq(p.cars.covet, nil, 'no car made for it')
  h.eq(stow.put(p, 'covet', 'Covet', { kind = 'freezer' }, 300), true, 'with room it goes')
end

function T.gearLeavesTheWorldAndComesBack()
  local p = profile.new()
  p.camp = { lantern = 1 }
  local rec = require('beamngFishing/camp').setDown(p, 'lantern')
  h.eq(#p.dropped, 1, 'set down')
  h.eq(stow.put(p, 'van', 'Van', { kind = 'gear', rec = rec }, 400), true, 'in the van')
  h.eq(#p.dropped, 0, 'no longer lying about')
  profile.returnDropped(p)
  h.eq(p.camp.lantern, 0, 'a new session does not bring it back to the bag')
  local key = rec.key
  local t = stow.take(p, 'van')
  h.eq(t.rec, rec, 'the same lantern')
  assert(t.rec.key ~= key, 'a new key')
  h.eq(p.dropped[1], rec, 'in the world again')
  profile.take(p, t.rec.key)
  h.eq(p.camp.lantern, 1, 'and into the bag')
end

function T.savedAndRepaired()
  local p = profile.new()
  p.cars = { van = { name = 'Van', things = { { kind = 'cooler' }, { kind = 'freezer' }, { kind = 'fish', c = fish() },
    { kind = 'gear', rec = { kind = 'rod', id = 'nonsense', key = 1 } }, { kind = 'gear', rec = { kind = 'ice', count = 1 } },
    'rubbish' } }, bus = { name = 'Bus', things = { { kind = 'cooler' } } }, x = 5 }
  p = profile.normalize(p)
  local coolers, n = 0, 0
  for _, car in ipairs(stow.list(p)) do
    for _, t in ipairs(car.things) do
      n = n + 1
      if t.kind == 'cooler' then coolers = coolers + 1 end
      assert(t.kind ~= 'freezer', 'a freezer you never bought is dropped')
      assert(stow.name(p, t) ~= 'Something', 'every thing has a name')
    end
  end
  h.eq(coolers, 1, 'one cooler, in one car')
  h.eq(n, 3, 'the cooler, the fish, the ice')
  h.eq(p.cars.x, nil, 'nonsense gone')
end

function T.looseFishSpoilThere()
  local p = profile.new()
  local c = fish('perch', 1)
  stow.put(p, 'van', 'Van', { kind = 'fish', c = c }, 400)
  stow.age(p, 3000, 25)
  h.eq(c.alive, 0, 'dead by now')
  assert(c.fresh < 0.6, 'and not fresh: ' .. c.fresh)
end

function T.everythingHasASize()
  local p = profile.new()
  for _, g in ipairs(require('beamngFishing/camp').GEAR) do
    local l = stow.size(p, { kind = 'gear', rec = { kind = 'camp', id = g.id } })
    assert(stow.SIZE_L[g.id] and l == stow.SIZE_L[g.id], g.id .. ' takes its own room: ' .. l)
  end
  for _, b in ipairs(gear.BOXES) do assert(stow.SIZE_L[b.id], b.id .. ' has a size') end
  h.near(stow.size(p, { kind = 'fish', c = { kg = 10 } }), 16, 1e-9, 'a 10 kg fish')
end

-- Everything that can be carried has its picture in the HUD's icons.
function T.nothingWithoutAPicture()
  local function there(name)
    local f = io.open(ROOT .. '/mod/beamng_fishing/ui/modules/apps/BeamNGFishingHud/icons/' .. name .. '.png', 'rb')
    if f then f:close() end
    return f ~= nil
  end
  local n = 0
  for _, g in ipairs(require('beamngFishing/tripgear').LIST) do
    if g.id ~= 'part' then n = n + 1 h.eq(there('camp_' .. g.id), true, g.id) end
  end
  h.eq(n > 10, true, "the road's things")
  local seen = { part_box = true, part_wheel = true }
  for _, pack in pairs(require('beamngFishing/trip/parts').PACK) do seen[pack] = true end
  for pack in pairs(seen) do h.eq(there(pack), true, pack) end
end

-- A part packed before parts had pictures (an older save) shows what it is.
function T.anOldPartHasItsPicture()
  local function icon(r) r.kind, r.id = 'camp', 'part' return stow.icon({ kind = 'gear', rec = r }) end
  h.eq(icon({ name = 'Wheel', unit = 'wheel_RR' }), 'part_wheel')
  h.eq(icon({ name = 'Front bumper', unit = 'bumper_F' }), 'part_panel')
  h.eq(icon({ name = 'Radiator', unit = 'radiator' }), 'part_box')
  h.eq(icon({ name = 'Wheel', unit = 'wheel_RR', icon = 'part_wheel' }), 'part_wheel')
end

return T
