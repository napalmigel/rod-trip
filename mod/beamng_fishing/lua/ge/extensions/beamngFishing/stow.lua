-- What you keep in your cars: a thing in your hands put in a car (E, looking at it), and taken out again. It leaves
-- the world and is in the car: it can't fall out on a jump, a reset or a teleport don't lose it, and it is still there
-- the next time you play. The big things lie where places.lua says, and are seen there; the small ones are on one page of squares (grids.lua).
-- Nothing in a car pushes anything else in it: a small thing has no body in the world while it's in there, a big one is a ghost at most (outing.lua).
-- The state is the profile's p.cars = { [key] = { name, things = { thing... } } }, a car known by its model. A thing:
-- { kind = <a container's: its contents are the profile's>, or 'fish' (c: the catch), or 'gear' (rec: the dropped
-- record of a rod, a reel, a bait pack, ice, camp gear) }, and at, slot: where in the car it is (places.lua, grids.lua). Pure (tests/test_stow.lua); trunk.lua is the game side.
local M = {}
local gear = require('beamngFishing/gear')
local camp = require('beamngFishing/camp')
local containers = require('beamngFishing/containers')
local freshness = require('beamngFishing/freshness')

-- litres each thing takes up (a cooler: by its level; a fish: by its weight)
M.COOLER_L = { 14, 35, 85 }
M.SIZE_L = { keepnet = 25, livewell = 90, freezer = 260, rod = 12, reel = 2, pack = 2, ice = 5, rest = 3, lantern = 8, trap = 18,
  boat = 110, tyre = 55, boot = 6, chair = 30, fire = 32, wood = 14, tent = 22, debender = 8, beer = 1.5, cigar = 0.5 }
for _, g in ipairs(require('beamngFishing/tripgear').LIST) do M.SIZE_L[g.id] = g.litres or 3 end
M.FISH_L_PER_KG = 1.6       -- (a fish loose in the boot lies flat: more than its own volume)
-- a car's room from its box (m3): what a boot is of it; a hatchback about 200 l, a saloon 450 l, a van over 1000 l
M.ROOM_PER_M3, M.ROOM_LESS = 62, 330
M.ROOM_MIN, M.ROOM_MAX = 150, 3000

-- The room (litres) in a car this long, wide and high (m).
function M.room(l, w, h)
  local v = math.max(0, (tonumber(l) or 0) * (tonumber(w) or 0) * (tonumber(h) or 0))
  local r = v * M.ROOM_PER_M3 - M.ROOM_LESS
  return math.floor(math.max(M.ROOM_MIN, math.min(M.ROOM_MAX, r)) / 10 + 0.5) * 10
end

-- How much of it a thing takes (litres).
function M.size(p, thing)
  if thing.kind == 'cooler' then return M.COOLER_L[p.coolerLevel] or M.COOLER_L[#M.COOLER_L] end
  if containers.isBox(thing.kind) then return M.SIZE_L[thing.kind] or 30 end
  if thing.kind == 'fish' then
    local c = thing.c or {}
    return M.SIZE_L[c.junk and c.id or ''] or math.max(0.3, (tonumber(c.kg) or 0.5) * M.FISH_L_PER_KG)
  end
  local rec = thing.rec or {}
  if tonumber(rec.litres) then return rec.litres end   -- (a thing of its own size: a part off a car)
  return M.SIZE_L[rec.kind == 'camp' and rec.id or rec.kind] or M.SIZE_L.pack
end

-- p.cars repaired: known things only, each container in one car at most.
function M.normalize(p)
  local out, seen = {}, {}
  for key, car in pairs(type(p.cars) == 'table' and p.cars or {}) do
    if type(key) == 'string' and type(car) == 'table' then
      local things = {}
      for _, t in ipairs(type(car.things) == 'table' and car.things or {}) do
        local ok = false
        if type(t) ~= 'table' then ok = false
        elseif containers.isBox(t.kind) then
          ok = not seen[t.kind] and (t.kind == 'cooler' or (p.boxes and p.boxes[t.kind] and p.boxes[t.kind].owned == true))
          seen[t.kind] = seen[t.kind] or ok
        elseif t.kind == 'fish' then
          ok = type(t.c) == 'table' and type(t.c.id) == 'string'
          if ok then freshness.normalize(t.c) end
        elseif t.kind == 'gear' then
          local r = t.rec
          ok = type(r) == 'table' and ((r.kind == 'rod' and gear.rod(r.id)) or (r.kind == 'reel' and gear.reel(r.id))
            or (r.kind == 'bait' and gear.bait(r.id)) or r.kind == 'ice' or (r.kind == 'camp' and camp.gear(r.id))) and true or false
        end
        if ok then things[#things + 1] = t end
      end
      if #things > 0 then
        out[key] = { name = type(car.name) == 'string' and car.name or key, things = things,
          sig = type(car.sig) == 'string' and car.sig or nil }          -- (the places they were given: places.lua)
      end
    end
  end
  p.cars = out
  return p
end

local function carOf(p, key) return type(p.cars) == 'table' and p.cars[key] or nil end

function M.things(p, key)
  local car = carOf(p, key)
  return car and car.things or {}
end

-- litres taken up in a car.
function M.load(p, key)
  local l = 0
  for _, t in ipairs(M.things(p, key)) do l = l + M.size(p, t) end
  return l
end

-- The car a container is in (its key, the thing's place in it), or nil.
function M.find(p, kind)
  for key, car in pairs(p.cars or {}) do
    for i, t in ipairs(car.things) do if t.kind == kind then return key, i end end
  end
end

-- The containers in a car that would take this fish, the coldest first, or nil.
local function boxFor(p, key, c)
  local profile = require('beamngFishing/profile')
  for _, kind in ipairs({ 'freezer', 'cooler', 'livewell' }) do
    for _, t in ipairs(M.things(p, key)) do
      if t.kind == kind and containers.fits(profile.boxSpec(p, kind), profile.contents(p, kind),
        kind == 'cooler' and p.boxes.cooler or nil, c) then return kind end
    end
  end
end

-- Does a thing go in with one that's there, taking no room of its own (a fish in the cooler, bait onto its pack)?
function M.joins(p, key, thing)
  if thing.kind == 'fish' then return boxFor(p, key, thing.c) ~= nil end
  for _, t in ipairs(thing.kind == 'gear' and thing.rec.kind == 'bait' and M.things(p, key) or {}) do
    if t.kind == 'gear' and t.rec.kind == 'bait' and t.rec.id == thing.rec.id then return true end
  end
  return false
end

-- A dropped record that lies in the world no more.
function M.unlist(p, rec)
  for i, r in ipairs(p.dropped or {}) do
    if r == rec or r.key == rec.key then table.remove(p.dropped, i) return end
  end
end

-- Put a thing in a car (key, its name, its room in litres): true (and the container it went into: a fish goes in the
-- cooler that's there, unless loose), or false and why ('full'). A rod or a pack's dropped record goes with it (it no
-- longer lies in the world).
function M.put(p, key, name, thing, room, loose)
  p.cars = type(p.cars) == 'table' and p.cars or {}
  if thing.kind == 'fish' and not loose then
    local box = boxFor(p, key, thing.c)
    if box and require('beamngFishing/profile').storeCatch(p, thing.c, box) then return true, box end
  end
  if thing.kind == 'gear' and thing.rec.kind == 'bait' then      -- (onto the pack of it that's there)
    for _, t in ipairs(M.things(p, key)) do
      if t.kind == 'gear' and t.rec.kind == 'bait' and t.rec.id == thing.rec.id then
        t.rec.count = (tonumber(t.rec.count) or 0) + (tonumber(thing.rec.count) or 0)
        M.unlist(p, thing.rec)
        return true
      end
    end
  end
  if M.load(p, key) + M.size(p, thing) > (tonumber(room) or M.ROOM_MIN) + 1e-6 then return false, 'full' end
  if thing.kind == 'gear' then M.unlist(p, thing.rec) end
  local car = p.cars[key] or { things = {} }
  p.cars[key] = car
  car.name = name or car.name or key
  car.things[#car.things + 1] = thing
  return true
end

-- A thing that came to rest in the car by itself: as it is, a pack of bait beside the one that's there. Its dropped record goes with it.
function M.add(p, key, name, thing)
  p.cars = type(p.cars) == 'table' and p.cars or {}
  if thing.kind == 'gear' then M.unlist(p, thing.rec) end
  local car = p.cars[key] or { things = {} }
  p.cars[key] = car
  car.name = name or car.name or key
  car.things[#car.things + 1] = thing
end

-- Take the i-th thing out (nil: the last put in): it, or nil. Gear is on p.dropped again (it lies in the world, or is
-- in your hands, from now on).
function M.take(p, key, i)
  local car = carOf(p, key)
  if not car then return nil end
  i = tonumber(i) or #car.things
  local t = car.things[i]
  if not t then return nil end
  table.remove(car.things, i)
  t.at, t.slot = nil, nil                              -- (its place in the car: places.lua; there's room for another)
  for _, o in ipairs(car.things) do if o.at == false then o.at = nil end end
  if #car.things == 0 then p.cars[key] = nil end
  if t.kind == 'gear' then
    p.dropSeq = (tonumber(p.dropSeq) or 0) + 1         -- (a new key: another session's may be in use)
    t.rec.key = p.dropSeq
    p.dropped[#p.dropped + 1] = t.rec
  end
  return t
end

-- A thing in words: its name and a detail (a container's load is the caller's: it knows the units).
function M.name(p, thing)
  if containers.isBox(thing.kind) then return require('beamngFishing/profile').boxSpec(p, thing.kind).name end
  if thing.kind == 'fish' then
    return ((thing.c.gold and 'Golden ' or '') .. (thing.c.name or 'Fish'))
  end
  local r = thing.rec or {}
  if r.kind == 'rod' then return gear.rod(r.id) and gear.rod(r.id).name or 'Rod' end
  if r.kind == 'reel' then return gear.reel(r.id) and gear.reel(r.id).name or 'Reel' end
  if r.kind == 'bait' then
    return (gear.bait(r.id) and gear.bait(r.id).name or 'Bait') .. (r.count and (' x' .. r.count) or '')
  end
  if r.kind == 'ice' then return gear.ICE.name end
  if type(r.name) == 'string' then return r.name end   -- (a thing with a name of its own: "Can of coolant", "Radiator")
  local g = r.kind == 'camp' and camp.gear(r.id)
  return g and g.name or 'Something'
end

-- A rod's icon, with the reel that's on it (nil: the one it comes with).
function M.rodIcon(id, reel)
  return 'rod_' .. id .. '_' .. (reel or (gear.rod(id) or gear.RODS[1]).comes)
end

-- Its icon (the HUD's icons).
function M.icon(t)
  if containers.isBox(t.kind) then return t.kind end
  if t.kind == 'fish' then return 'fish_' .. t.c.id .. (t.c.gold and '_gold' or '') end
  local r = t.rec
  return r.kind == 'rod' and M.rodIcon(r.id, r.reel) or r.kind == 'reel' and ('reel_' .. r.id) or r.kind == 'bait' and ('bait_' .. r.id) or r.kind == 'camp' and (r.icon or r.id == 'part' and require('beamngFishing/trip/parts').packOf(r) or 'camp_' .. r.id)
    or 'ice'
end

-- dt s pass at air (deg C): the fish lying loose in the cars spoil (the containers' are the profile's: profile.age).
function M.age(p, dt, air)
  for _, car in pairs(p.cars or {}) do
    for _, t in ipairs(car.things) do
      if t.kind == 'fish' then freshness.age(t.c, dt, air) end
    end
  end
end

-- Every car with something in it: { { key, name, things } ... }, by name.
function M.list(p)
  local out = {}
  for key, car in pairs(p.cars or {}) do out[#out + 1] = { key = key, name = car.name, things = car.things } end
  table.sort(out, function(a, b) return a.name < b.name end)
  return out
end

return M
