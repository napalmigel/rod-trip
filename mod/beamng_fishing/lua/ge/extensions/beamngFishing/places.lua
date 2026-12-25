-- Where a thing in a car (stow.lua) is. The big ones (M.big: a part off a car, a box, a jack, a wheel, and what's used where it stands) really lie in its boot, on its bed
-- or on a seat: t.at is where, t.slot = { c = the compartment's id } follows from it. They snap to a good place there and stay; nobody lays them out (no ghost, no plan).
-- The small ones have squares on one page for the whole car (grids.lua: t.slot = { c = 'grid', x, y }), and aren't seen in it.
-- The floors are the game's own: career mode's storage boxes are parts of each car, made to stand in its boot, its bed or its load
-- bay, and their parts say where (nothing is fitted: that would respawn the car); the seats are its occupants'. Unasked, a thing
-- goes in the boot first, then on the back seat, then beside the driver: as low as it can, on the floor there or on what lies there.
-- A place: { x, y, z (its middle, its foot), w, l, h (how much it takes there), turn = 0 or 1 }; with yaw, ex, ey, ez as
-- well (rad; its model's axes) one that stands on another of its sides. long: one between the seats or over a bed's end. over: one too big for the boot, lying on its edge and
-- out over the bumper, the lid up over it (a door, a bonnet, an axle). false: nowhere it
-- can be seen (it's in the car all the same).
-- Everything is in the car's own frame, the jbeam's: x to its left, y to its rear, z up (m). The packing is pure
-- (tests/test_places.lua); zones(o) and frame(o) read the car.
local M = {}
local gear = require('beamngFishing/gear')
local props = require('beamngFishing/props')
local tripgear = require('beamngFishing/tripgear')
local floors = require('beamngFishing/floors')
local grids = require('beamngFishing/grids')
local containers = require('beamngFishing/containers')

M.BIG_M3 = 0.025            -- m3: a thing bigger than this is one of the big ones, and whatever no backpack takes ...
M.STANDS = { reactor = true, lantern = true } -- ... and so are these: they're used where they stand
M.CELL = 0.05               -- m: the grid a floor is packed on
M.BOX = { S = { 0.24, 0.30, 0.12 }, M = { 0.59, 0.25, 0.25 }, L = { 0.59, 0.50, 0.50 }, XL = { 1.18, 1.00, 1.00 } }
                            -- m: career's boxes, across, along and high (a "_90deg" one stands turned)
M.HEAD = 0.20               -- m over the boxes there is still room for a thing
M.FLOOR_M = 0.10            -- m: boxes this level with each other stand on one floor
M.INSET = 0.06              -- m: a boot narrows to the rear: so much of its last box is no floor
M.EASE = 0.16               -- m: ... and so much more floor there is round the boxes: they stand clear of the boot's walls ...
M.BOOT_W, M.BOOT_L = 1.15, 1.0 -- ... up to a boot this wide and long (a bigger one is as big as its boxes say)
M.STEADY = 0.6              -- of its foot a thing needs to stand on: no cooler on top of a rod ...
M.UNEVEN = 0.08             -- m: ... but a car's floor is a little hollow and slopes: so much lower under it, it carries all the same
M.GAP = 0.18                -- m between two boxes that is floor too
M.SEAT_W, M.SEAT_L = 0.5, 0.5 -- m: a seat to put things on ...
M.SEAT_FWD, M.SEAT_DOWN = 0.12, 0.03 -- ... this much ahead of, and under, where its occupant sits
M.SEAT_OVER = 0.2           -- m: a thing on a seat may stick out over its edge
M.SEAT_HEAD = 0.62          -- m: as high as things on a seat reach
M.BENCH_M = 1.1             -- m: rear seats no farther apart are one bench
M.LONG_M, M.THIN_M = 1.5, 0.3 -- m: a thing this long, and no wider (an exhaust, a bumper), that has no floor long enough lies between the seats ...
M.BED_M = 1.4               -- m: ... or, in a bed or a bay this long, leans on its rear end ...
M.BED_UP = 0.24             -- (radians) ... so steep
M.LONG_UP, M.LONG_BACK, M.LONG_STEP = 0.36, 0.50, 0.07 -- ... this much over the back seat, its butt this far behind it,
                            -- the next one beside it
M.LONG_MAX = 5              -- as many
M.ON_SIDE = { rod_starter = true, rod_carbon = true, rod_cat = true, unbolter = true, stitcher = true, debender = true } -- (folded rods, their reels flat; the guns: standing they'd stick out through a low boot's lid)
M.FOLD = { keepnet = 0.2, chair = 0.2 } -- of its length: how short a thing folds up
M.LAID = { rest = true, chair = true }  -- (on their backs: a bank stick; a folding chair, folded)
M.TIPS = 1.45               -- a thing this many times as high as it is wide falls over in a car that moves: it lies on its flattest side from the start ...
M.UPRIGHT = { freezer = true, livewell = true, cooler = true, reactor = true, childseat = true }   -- ... but not these: they'd spill, or stand on a broad foot
M.PART_TIPS = 1.2           -- (a part off a car: laid flat a little sooner)
-- how much a thing gives (of its size) when it's pressed in between others: soft ones much, a box or an engine hardly
M.SOFT = { tent = 0.25, keepnet = 0.35, chair = 0.10, boat = 0.15, childseat = 0.12, freezer = 0, livewell = 0.02, cooler = 0.03, part = 0.04, reactor = 0.03 }
M.GIVE = 0.05               -- ... all the others
M.EDGE_M = 0.04             -- m: ... and no more than this on each side
M.NEAR_M = 0.12             -- m: beside a floor's edge, a thing that came to rest there is still in it
M.OVER_X = 0.25             -- m: what's too big for a boot lies over its edge, so far off its middle at most ...
M.OVER_UP = 0.45            -- m: ... and so much over that edge, on what stands up out of the boot
M.OVER_OUT = 0.2            -- m: ... its middle no farther behind the floor's end than this: over the sill, tied there
M.OVER_FLAT = 0.4           -- m: ... and only what's as flat as this on another that lies there
M.BARE = { shape = nil, scale = 1, box = { -0.12, -0.12, -0.08, 0.12, 0.12, 0.08 }, pose = 'up' }      -- a thing without a model: it takes room all the same
M.PACKING = 6               -- (another number when things take other places than before: cars packed by an older version are packed anew)

------------------------------------------------------------------------------------------
-- the things' models

-- How a thing lies that would stand like this box (b) but fall over: 'side' (its left side down), 'lay' (its back), or 'up': it stands well.
function M.lies(b, tips)
  local x, y, z = b[4] - b[1], b[5] - b[2], b[6] - b[3]
  if z <= (tips or M.TIPS) * math.min(x, y) then return 'up' end
  return x <= y and 'side' or 'lay'
end

-- What a thing (stow.lua's) looks like packed: { shape, scale, fold (its length's), box = its model's (props.lua),
-- pose = 'up' (as it stands), 'side' (on its side: a fish, a tyre, a folded rod) or 'lay' (a bank stick), also = a second
-- model in the same place (a rod's reel) }, or nil: it has no model.
function M.look(t)
  local r = t.rec or {}
  if t.kind == 'fish' then
    local c = t.c or {}
    if c.junk then
      local id = 'junk_' .. tostring(c.id)
      return props[id] and { shape = 'stow_' .. id, scale = 1, box = props[id], pose = M.lies(props[id]) }
    end
    local id = 'fish_' .. tostring(c.id) .. (c.gold and '_gold' or '')
    return props[id] and { shape = id, scale = tonumber(c.len) or 0.4, box = props[id], pose = 'side' }
  end
  local id = t.kind
  if t.kind == 'gear' then
    id = (r.kind == 'rod' or r.kind == 'reel') and (r.kind .. '_' .. tostring(r.id)) or r.kind == 'bait' and ('pack_' .. tostring(r.id))
      or r.kind == 'camp' and r.id or r.kind
  end
  if r.half and r.id == 'part' then                    -- (a part off a car: as big as it is, on its flattest side)
    local h = r.half
    return { shape = require('beamngFishing/trip/parts').packOf(r), scale = 1, stretch = { 2 * h[1], 2 * h[2], 2 * h[3] }, box = { -h[1], -h[2], -h[3], h[1], h[2], h[3] },
      pose = M.lies({ -h[1], -h[2], -h[3], h[1], h[2], h[3] }, M.PART_TIPS) }
  end
  if not props[id] then return nil end
  local reel = r.kind == 'rod' and t.kind == 'gear' and gear.rod(r.id) and 'reel_' .. (r.reel or gear.rod(r.id).comes)
  if reel and props[reel] then                          -- (as big as the two of them)
    local a, b, box = props[id], props[reel], {}
    for k = 1, 3 do box[k], box[k + 3] = math.min(a[k], b[k]), math.max(a[k + 3], b[k + 3]) end
    return { shape = 'stow_' .. id, also = 'stow_' .. reel, scale = 1, box = box, pose = M.ON_SIDE[id] and 'side' or 'up' }
  end
  local g = r.kind == 'camp' and tripgear.byId[id] or {}
  return { shape = id == 'cooler' and '/vehicles/bfish_item/cooler.dae' or ('stow_' .. id), scale = 1, fold = M.FOLD[id], also = g.also and g.also(r) or nil,
    box = props[id], pose = M.LAID[id] and 'lay' or M.ON_SIDE[id] and 'side' or g.pose or M.UPRIGHT[id] and 'up' or M.lies(props[id]) }
end

-- How much it gives, pressed in between others: 0 .. 1, of its size.
function M.give(t)
  local r = t.rec
  local g = M.SOFT[t.kind == 'gear' and r and (r.kind == 'camp' and r.id or r.kind) or t.kind]
  return g or M.GIVE
end

-- its size as it lies: across, along, high.
function M.size(look)
  local b, s = look.box, look.scale
  local x, y, z = (b[4] - b[1]) * s, (b[5] - b[2]) * s * (look.fold or 1), (b[6] - b[3]) * s
  if look.pose == 'side' then return z, y, x end
  if look.pose == 'lay' then return x, z, y end
  return x, y, z
end

-- A big thing, one that lies in the car and is seen there? (Tackle and fish, whatever their size, are small.)
function M.big(t)
  if containers.isBox(t.kind) then return true end
  local r = t.rec
  if t.kind == 'fish' or r and (r.kind == 'rod' or r.kind == 'reel') then return false end
  if r and (M.STANDS[r.id] or r.big) then return true end
  local look = M.look(t)
  if not look then return false end
  local w, l, h = M.size(look)
  return w * l * h > M.BIG_M3
end

------------------------------------------------------------------------------------------
-- the floors

local function overlap(r, x0, x1, y0, y1)
  return r[1] < x1 - 0.02 and r[2] > x0 + 0.02 and r[3] < y1 - 0.02 and r[4] > y0 + 0.02
end

-- A boot (not a bed, which its boxes fill) reaches farther than career's boxes in it: a hatchback's took two of them, 59 x 47 cm, and
-- so no folded chair.
local function ease(z)
  local x0, x1, y0, y1 = math.huge, -math.huge, math.huge, -math.huge
  for _, r in ipairs(z.rects) do x0, x1, y0, y1 = math.min(x0, r[1]), math.max(x1, r[2]), math.min(y0, r[3]), math.max(y1, r[4]) end
  if y1 - y0 >= M.BED_M then return end
  local side = math.max(0, math.min(M.EASE, (M.BOOT_W - (x1 - x0)) / 2))
  local front = math.max(0, math.min(M.EASE, M.BOOT_L - (y1 - y0)))
  -- (each part of it by itself: between the wheel arches a saloon's is narrower, but not as narrow as the one box there)
  for _, r in ipairs(z.rects) do
    r[1], r[2] = math.max(x0 - side, r[1] - M.EASE), math.min(x1 + side, r[2] + M.EASE)
    r[3], r[4] = math.max(y0 - front, r[3] - M.EASE), math.min(y1, r[4] + M.EASE)
  end
end

-- Zones to pack: { { floor, top, rects = { { x0, x1, y0, y1 } ... } } ... } from career's boxes ({ x, y, z, size = 'M',
-- turned }): boxes on one level are one floor, a box over another only says how high things may stand there.
function M.boxZones(boxes)
  local list = {}
  for _, b in ipairs(boxes) do
    local d = M.BOX[b.size] or M.BOX.M
    local w, l = d[1], d[2]
    if b.turned then w, l = l, w end
    list[#list + 1] = { b.x - w / 2, b.x + w / 2, b.y - l / 2, b.y + l / 2 - M.INSET, z = b.z, h = d[3] }
  end
  table.sort(list, function(a, b) if a.z ~= b.z then return a.z < b.z end if a[1] ~= b[1] then return a[1] < b[1] end return a[3] < b[3] end)
  local zones = {}
  for _, r in ipairs(list) do
    local on
    for _, z in ipairs(zones) do
      for _, q in ipairs(z.rects) do
        if r.z > z.floor + M.FLOOR_M and overlap(q, r[1], r[2], r[3], r[4]) then
          on = z
          z.top = math.max(z.top, r.z + r.h + M.HEAD)
          break
        end
      end
      if on then break end
    end
    if not on then
      for _, z in ipairs(zones) do
        if math.abs(r.z - z.floor) <= M.FLOOR_M then
          on = z
          z.floor = math.max(z.floor, r.z)
          z.top = math.max(z.top, r.z + r.h + M.HEAD)
          z.rects[#z.rects + 1] = { r[1], r[2], r[3], r[4] }
          break
        end
      end
    end
    if not on then zones[#zones + 1] = { floor = r.z, top = r.z + r.h + M.HEAD, rects = { { r[1], r[2], r[3], r[4] } } } end
  end
  for _, z in ipairs(zones) do ease(z) end
  return zones
end

-- The seats to put things on: seats = { { id = 'RL', x, y, z, driver } ... }: the back ones (one bench when they are
-- near each other), then the one beside the driver.
function M.seatZones(seats)
  local back, front = {}, {}
  for _, s in ipairs(seats) do
    if not s.driver then
      local list = tostring(s.id):sub(1, 1) == 'F' and front or back
      list[#list + 1] = s
    end
  end
  local out = {}
  local function zone(x0, x1, y, z, isBack)            -- (back: a rear bench; seat: any of them)
    local cy = y - M.SEAT_FWD
    out[#out + 1] = { floor = z - M.SEAT_DOWN, top = z - M.SEAT_DOWN + M.SEAT_HEAD, back = isBack, seat = true,
      rects = { { x0 - M.SEAT_W / 2, x1 + M.SEAT_W / 2, cy - M.SEAT_L / 2 - M.SEAT_OVER, cy + M.SEAT_L / 2 } } }
  end
  table.sort(back, function(a, b) if a.y ~= b.y then return a.y < b.y end return a.x < b.x end)
  local i = 1
  while i <= #back do
    local j = i
    while back[j + 1] and math.abs(back[j + 1].y - back[i].y) < 0.15 and back[j + 1].x - back[j].x <= M.BENCH_M do j = j + 1 end
    zone(back[i].x, back[j].x, back[i].y, back[i].z, true)
    i = j + 1
  end
  for _, s in ipairs(front) do zone(s.x, s.x, s.y, s.z) end
  return out
end

------------------------------------------------------------------------------------------
-- compartments: the boot (or the bed), the back seat, the seat beside the driver, each with all its floors

M.ORDER = { 'boot', 'back', 'front' }
M.LOOSE = { 1.2, 0.95, 0.9 } -- m: of a car nothing is known of, its litres are a floor so wide with so much air over it, so long at least

local function idOf(z) return z.back and 'back' or z.seat and 'front' or 'boot' end

-- { { id, name, zones, x0, x1, y0, y1 (its floors' bounds), nx, ny (in steps of CELL) } ... } in the order they're filled. litres: a car nothing is
-- known of (no zones) has one room of that size, which can't be drawn (blind = true).
local built = setmetatable({}, { __mode = 'k' })        -- zones -> its compartments (asked for many times a second)
function M.comps(zones, litres)
  local had = built[zones]
  if had and had.litres == litres and had.n == #zones then return had.out end
  local key = zones
  local blind = #zones == 0
  if blind then
    if not litres then return {} end
    local w, h = M.LOOSE[1], M.LOOSE[2]
    zones = { { floor = 0, top = h, rects = { { -w / 2, w / 2, 0, math.max(M.LOOSE[3], litres / 1000 / w / 0.6) } } } }
  end
  local byId, out = {}, {}
  for _, z in ipairs(zones) do
    local id = idOf(z)
    local c = byId[id]
    if not c then
      c = { id = id, zones = {}, x0 = math.huge, x1 = -math.huge, y0 = math.huge, y1 = -math.huge, blind = blind or nil }
      byId[id] = c
    end
    c.zones[#c.zones + 1] = z
    for _, r in ipairs(z.rects) do
      c.x0, c.x1, c.y0, c.y1 = math.min(c.x0, r[1]), math.max(c.x1, r[2]), math.min(c.y0, r[3]), math.max(c.y1, r[4])
    end
    local g = z.grid                                    -- (measured, floors.lua: it's the whole compartment)
    if g then c.grid, c.bed, c.x0, c.x1, c.y0, c.y1 = g, z.bed, g.x0, g.x0 + g.nx * M.CELL, g.y0, g.y0 + g.ny * M.CELL end
  end
  for _, id in ipairs(M.ORDER) do
    local c = byId[id]
    if c then
      c.nx, c.ny = math.floor((c.x1 - c.x0) / M.CELL + 0.5), math.floor((c.y1 - c.y0) / M.CELL + 0.5)
      c.x1, c.y1 = c.x0 + c.nx * M.CELL, c.y0 + c.ny * M.CELL
      if c.bed == nil then c.bed = id == 'boot' and not blind and c.y1 - c.y0 >= M.BED_M end
      c.low = math.huge
      for _, z in ipairs(c.zones) do c.low = math.min(c.low, z.low or z.floor) end
      c.name = id == 'back' and 'Back seat' or id == 'front' and 'Front seat' or c.bed and 'Load bed' or 'Trunk'
      out[#out + 1] = c
    end
  end
  built[key] = { litres = litres, n = #key, out = out }
  return out
end

-- A compartment's floor as a field: [i][j] (from its right front corner, CELL m each) = { how high it is there, how high things may reach }; nil: no floor.
-- bare: the floor itself, for whoever puts things on it (h).
local function field(c)
  if c.base then
    local g = { x0 = c.x0, y0 = c.y0, nx = c.nx, ny = c.ny, h = {}, top = {}, bare = c.base.bare }
    for i = 1, g.nx do
      local from, to, high, roof = g.bare[i], {}, c.base.top[i], {}
      for j = 1, g.ny do to[j], roof[j] = from[j], high[j] end
      g.h[i], g.top[i] = to, roof
    end
    return g
  end
  local g = { x0 = c.x0, y0 = c.y0, nx = c.nx, ny = c.ny, h = {}, top = {} }
  if c.grid then
    c.base = { bare = c.grid.h, top = c.grid.top }
    return field(c)
  end
  for i = 1, g.nx do
    g.h[i], g.top[i] = {}, {}
    for j = 1, g.ny do
      local x, y = g.x0 + (i - 0.5) * M.CELL, g.y0 + (j - 0.5) * M.CELL
      for _, z in ipairs(c.zones) do
        for _, r in ipairs(z.rects) do
          if x > r[1] - M.GAP / 2 and x < r[2] + M.GAP / 2 and y > r[3] - M.GAP / 2 and y < r[4] + M.GAP / 2 and z.floor > (g.h[i][j] or -math.huge) then
            g.h[i][j], g.top[i][j] = z.floor, z.top
          end
        end
      end
    end
  end
  c.base = { bare = g.h, top = g.top }
  return field(c)
end

local function cells(m) return math.max(1, math.ceil((m - 0.02) / M.CELL)) end

-- fn(i, j) for each step of the field a place covers. k: so much of its width and length only.
local function covered(g, at, k, fn)
  local w, l = at.w * (k or 1), at.l * (k or 1)
  local c, s = 1, 0
  if at.yaw then c, s = math.cos(at.yaw), math.sin(at.yaw) end
  local rx, ry = (math.abs(c) * w + math.abs(s) * l) / 2, (math.abs(s) * w + math.abs(c) * l) / 2
  local i0, i1 = math.max(1, math.floor((at.x - rx - g.x0) / M.CELL)), math.min(g.nx, math.ceil((at.x + rx - g.x0) / M.CELL) + 1)
  local j0, j1 = math.max(1, math.floor((at.y - ry - g.y0) / M.CELL)), math.min(g.ny, math.ceil((at.y + ry - g.y0) / M.CELL) + 1)
  for i = i0, i1 do
    for j = j0, j1 do
      local dx, dy = g.x0 + (i - 0.5) * M.CELL - at.x, g.y0 + (j - 0.5) * M.CELL - at.y
      if math.abs(dx * c + dy * s) < w / 2 and math.abs(dy * c - dx * s) < l / 2 then fn(i, j) end
    end
  end
end

-- A place taken: the field is as high as it there. give: how much of it the others may press in.
local function fill(g, at, give)
  local k = 1 - (give or 0)
  covered(g, at, k, function(i, j)
    local h = g.h[i][j]
    if h and at.z < g.top[i][j] and at.z + at.h > h - 0.05 then g.h[i][j] = math.max(h, at.z + at.h * k) end
  end)
end

-- the field with a car's things in it (but: not that one). squash: pressed together as far as they give.
local function filled(c, car, but, squash)
  local g = field(c)
  for _, t in ipairs(car and car.things or {}) do
    if t ~= but and t.at and not t.at.long then
      if t.at.over then                                 -- (under it there's room yet)
        covered(g, t.at, 1, function(i, j) if g.h[i][j] then g.top[i][j] = math.min(g.top[i][j], t.at.z) end end)
      else fill(g, t.at, squash and M.give(t) or 0) end
    end
  end
  return g
end

-- the height a footprint of w x l steps at (i, j) stands at, or nil: no floor under some of it, it would tip over, or reach too high (h: m). most: higher than
-- this isn't wanted.
local function under(g, i, j, w, l, h, most)
  local a1, b1 = i + w - 1, j + l - 1
  if not (g.h[i][j] and g.h[a1][b1] and g.h[i][b1] and g.h[a1][j]) then return nil end
  local top, roof, on = -math.huge, math.huge, 0
  for a = i, a1 do
    local hs, tops = g.h[a], g.top[a]
    for b = j, b1 do
      local q = hs[b]
      if not q then return nil end
      if q > top then
        top = q
        if most and top > most then return nil end
      end
      if tops[b] < roof then roof = tops[b] end
      if top + h > roof + 1e-6 then return nil end
    end
  end
  for a = i, a1 do
    local hs, bare = g.h[a], g.bare[a]
    for b = j, b1 do
      local q = hs[b]
      if q > top - 0.02 or q == bare[b] and q > top - M.UNEVEN then on = on + 1 end
    end
  end
  return on >= M.STEADY * w * l and top + h <= roof + 1e-6 and top or nil
end

-- The best spot in a field for a thing w x l x h (m): the lowest, there the farthest back; or, with near ({ i, j }: steps), the nearest to that. Returns { i, j, turn, base, a, b (its steps) } or nil.
local function search(g, w, l, h, near)
  local best, bestD
  local low = near and near.low or 0
  for turn = 0, 1 do
    local a, b = cells(turn == 1 and l or w), cells(turn == 1 and w or l)
    for j = g.ny - b + 1, 1, -1 do
      for i = 1, g.nx - a + 1 do
        local d = near and (i + a / 2 - near.i) ^ 2 + (j + b / 2 - near.j) ^ 2 or 0
        if not near or not best or d < bestD - 1e-9 then
          local base = under(g, i, j, a, b, h, not near and best and best.base + 0.005 or nil)
          if base and low > 0 then d = d + low * ((base - near.floor) / M.CELL) ^ 2 end
          local better = base and not best
          if base and best then
            if near then better = d < bestD - 1e-9
            else better = base < best.base - 0.005 or (base < best.base + 0.005 and j + b > best.j + best.b) end
          end
          if better then best, bestD = { i = i, j = j, turn = turn, base = base, a = a, b = b }, d end
        end
      end
    end
  end
  return best
end

local function placeOf(g, s, w, l, h)
  if s.turn == 1 then w, l = l, w end
  return { x = g.x0 + (s.i - 1 + s.a / 2) * M.CELL, y = g.y0 + (s.j - 1 + s.b / 2) * M.CELL, z = s.base, w = w, l = l, h = h, turn = s.turn }
end

-- A thing as long as a rod that lies on no floor: over a bed's end, or between the seats. comps: where it may.
local function longPlace(car, comps, w, l, h, but)
  local n, bench = 0, nil
  for _, t in ipairs(car and car.things or {}) do if t ~= but and t.at and t.at.long then n = n + 1 end end
  if n >= M.LONG_MAX then return nil end
  for _, c in ipairs(comps) do
    for _, z in ipairs(c.zones) do
      bench = bench or (z.back and z) or nil
      local y0, y1, x1 = math.huge, -math.huge, -math.huge
      for _, r in ipairs(z.rects) do y0, y1, x1 = math.min(y0, r[3]), math.max(y1, r[4]), math.max(x1, r[2]) end
      if c.bed then                                     -- along the bed's side, its tip up over the tailgate
        local s, k = math.sin(M.BED_UP), math.cos(M.BED_UP)
        return { x = x1 - 0.05 - n * M.LONG_STEP, y = y0 + l * k / 2, z = z.floor, w = w, l = l * k, h = h + l * s, turn = 0,
          long = true, tilt = M.BED_UP }
      end
    end
  end
  if bench then                                         -- between the seats, over the back one
    local r = bench.rects[1]
    return { x = (n % 2 == 0 and 1 or -1) * math.floor((n + 1) / 2) * M.LONG_STEP, y = r[4] + M.LONG_BACK - l / 2,
      z = bench.floor + M.LONG_UP, w = w, l = l, h = h, turn = 0, long = true }
  end
end

local function lookOf(t) return M.look(t) or M.BARE end

-- A place for a thing in a car (p.cars[key], or nil: empty), or nil. want: { c = a compartment's id, at = { x, y } }: round that point of the car's frame, low
-- rather than on others; only c: anywhere in it; nil: the first compartment it goes in.
-- hard: nothing is pressed together.
local function spotAs(look, car, comps, t, want, hard)
  local w, l, h = M.size(look)
  for pass = 1, hard and 1 or 2 do
    -- (pressed in it takes less of the floor, by EDGE_M a side at most: a boot's walls and its lid don't give)
    local k = pass == 2 and 1 - M.give(t) or 1
    local kw, kl = math.max(w * k, w - 2 * M.EDGE_M), math.max(l * k, l - 2 * M.EDGE_M)
    for _, c in ipairs(comps) do
      if not (want and want.c) or want.c == c.id then
        local g, near = filled(c, car, t, pass == 2), nil
        if want and want.at then                   -- (where you look: beside what lies there rather than on it)
          near = { i = (want.at.x - c.x0) / M.CELL + 1, j = (want.at.y - c.y0) / M.CELL + 1, low = 4, floor = c.zones[1].floor }
        end
        local s = search(g, kw, kl, h, near)
        if s then return placeOf(g, s, w, l, h), c end
      end
    end
    if pass == 1 and math.max(w, l) >= M.LONG_M and math.min(w, l) <= M.THIN_M then      -- (an axle, an exhaust: no floor is long enough)
      local on = {}
      for _, c in ipairs(comps) do if not (want and want.c) or want.c == c.id then on[#on + 1] = c end end
      local at = longPlace(car, on, math.min(w, l), math.max(w, l), h, t)
      if at then at.turn = w > l and 1 or 0 return at, comps[1] end
    end
  end
end

-- Over the edge of an open boot (or a bed): flat on what's highest there, the car's own metal or what lies in it, its middle still over the car, low rather than far in.
local function overEdge(look, car, c, t)
  local r = c.zones[1].rim
  if not r then return nil end
  local w, l, h = M.size(look)
  local g, edge, best, cost = filled(c, car, t), -math.huge, nil, nil
  for i = 1, r.nx do                                    -- (the edge behind it)
    local x = r.x0 + (i - 0.5) * M.CELL
    if x > c.x0 and x < c.x1 then for j = c.ny - 2, c.ny + 4 do local z = r.h[i][j] if z and z < c.zones[1].floor + 0.8 then edge = math.max(edge, z) end end end
  end
  for _, q in ipairs(car and car.things or {}) do
    if q ~= t and q.at and q.at.over then
      if h > M.OVER_FLAT then return nil end            -- (no engine balanced on a bonnet)
      edge = math.max(edge, q.at.z + q.at.h)
    end
  end
  local di = math.floor((r.x0 - g.x0) / M.CELL + 0.5)
  -- (how high it comes to lie over these steps, a thing at that height: in the boot's air where there's enough of it, else over the metal round it)
  local function lies(i, j, a, b, at)
    local base = at
    for k = i, i + a - 1 do
      local hs, tops = g.h[k + di], g.top[k + di]
      for n = j, j + b - 1 do
        local top = tops and tops[n]
        local z = top and at + h <= top + 1e-6 and hs[n] or math.max(r.h[k][n] or -math.huge, top and hs[n] or -math.huge)
        if z > base then base = z end
      end
    end
    return base
  end
  for turn = 0, 1 do
    local a, b = cells(turn == 1 and l or w), cells(turn == 1 and w or l)
    for j = 1, r.ny - b + 1 do
      local y = r.y0 + (j - 1 + b / 2) * M.CELL
      if y < c.y1 + M.OVER_OUT then
        for i = 1, r.nx - a + 1 do
          local x = r.x0 + (i - 1 + a / 2) * M.CELL
          if math.abs(x - (c.x0 + c.x1) / 2) <= M.OVER_X then
            local base = edge
            for _ = 1, 3 do base = lies(i, j, a, b, base) end
            local on = lies(i, j, a, b, base) == base
            local much = 3 * (base - edge) + math.max(0, y + b * M.CELL / 2 - c.y1) + 0.3 * math.abs(x - (c.x0 + c.x1) / 2)
            if on and base <= edge + M.OVER_UP and (not cost or much < cost - 1e-6) then
              best, cost = { x = x, y = y, z = base, w = turn == 1 and l or w, l = turn == 1 and w or l, h = h, turn = turn, over = true }, much
            end
          end
        end
      end
    end
  end
  return best
end

-- (a model's axes in the car's frame: it stands, lies on its side, on its back)
local WAYS = { up = { { 1, 0, 0 }, { 0, 1, 0 }, { 0, 0, 1 } }, side = { { 0, 0, 1 }, { 0, 1, 0 }, { -1, 0, 0 } }, lay = { { -1, 0, 0 }, { 0, 0, 1 }, { 0, 1, 0 } } }
local function turned(v, turn) return turn == 1 and { -v[2], v[1], v[3] } or v end

-- A part off a car lies its lowest way; where its floor is too small for that, it may stand on another side, the lower one first (a door on its edge, an engine on its end).
function M.spot(car, comps, t, want, hard)
  local look = lookOf(t)
  local at, c = spotAs(look, car, comps, t, want, hard)
  if at or not (t.rec and t.rec.half and t.rec.id == 'part') then return at, c end
  local other = {}
  for pose in pairs(WAYS) do
    if pose ~= look.pose then
      local p = {}
      for k, v in pairs(look) do p[k] = v end
      p.pose = pose
      other[#other + 1] = { p, (select(3, M.size(p))) }
    end
  end
  table.sort(other, function(a, b) if math.abs(a[2] - b[2]) > 1e-6 then return a[2] < b[2] end return a[1].pose < b[1].pose end)
  for _, o in ipairs(other) do
    at, c = spotAs(o[1], car, comps, t, want, hard)
    if at then
      local w = WAYS[o[1].pose]
      at.yaw, at.ex, at.ey, at.ez = 0, turned(w[1], at.turn), turned(w[2], at.turn), turned(w[3], at.turn)
      return at, c
    end
  end
  for _, q in ipairs(comps) do
    if not (want and want.c) or want.c == q.id then
      at = overEdge(look, car, q, t)
      if at then return at, q end
    end
  end
end

-- The same compartments, their lids open and nothing known of what's over them.
function M.sky(comps)
  local out = {}
  for i, c in ipairs(comps) do
    local g, n = field(c), {}
    for k, v in pairs(c) do n[k] = v end
    n.base = { bare = g.bare, top = {} }
    for a = 1, g.nx do n.base.top[a] = {} for b = 1, g.ny do local z = g.bare[a][b] if z then n.base.top[a][b] = math.max(g.top[a][b], z + floors.SKY_M) end end end
    out[i] = c.id == 'boot' and not c.blind and n or c
  end
  return out
end

-- Is a compartment too small for a thing, even empty? nil: no; 'high': too high for it, 'big'. (Known once for each size.)
local known, many = {}, 0
function M.tooBig(c, t)
  local w, l, h = M.size(lookOf(t))
  local z = c.zones[1]
  local key = string.format('%s|%s|%s|%s|%.2f,%.2f,%.2f', M.sig(c.zones), tostring(z.area), tostring(z.sky), tostring(z.rim ~= nil), w, l, h)
  if known[key] == nil then
    if many > 400 then known, many = {}, 0 end
    local why = false
    if not M.spot(nil, { c }, t, nil, true) then why = search(field(c), w, l, 0.01) and 'high' or 'big' end
    known[key], many = why, many + 1
  end
  return known[key] or nil
end

-- What's in the way of a thing that found no place in c: { by = the thing that takes the most of its floor, share (0 .. 1), n (how many there are) }.
function M.inTheWay(car, c)
  local g = field(c)
  local all, by, most, n = 0, nil, 0, 0
  for i = 1, g.nx do for j = 1, g.ny do if g.h[i][j] then all = all + 1 end end end
  for _, t in ipairs(car and car.things or {}) do
    if t.at and not t.at.long then
      local k = 0
      covered(g, t.at, 1, function(i, j) if g.h[i][j] and t.at.z < g.top[i][j] then k = k + 1 end end)
      if k > 0 then n = n + 1 end
      if k > most then by, most = t, k end
    end
  end
  return { by = by, share = most / math.max(1, all), n = n }
end

-- The one thing that keeps another from going in: with it gone there would be room (of several, the one that takes the most floor), or nil: it isn't
-- one alone. Only the HINDER_N that take the most are tried: each is a search through the whole car.
M.HINDER_N = 8
function M.hinders(car, comps, t)
  local by = {}
  for _, q in ipairs(car and car.things or {}) do if q ~= t and q.at then by[#by + 1] = q end end
  table.sort(by, function(a, b) return a.at.w * a.at.l > b.at.w * b.at.l end)
  for n = 1, math.min(#by, M.HINDER_N) do
    local rest = {}
    for _, o in ipairs(car.things) do if o ~= by[n] then rest[#rest + 1] = o end end
    if M.spot({ things = rest }, comps, t) then return by[n] end
  end
end

-- The compartment a place (or a point) is in, or nil. slack: m beside its floors that count as well.
function M.compAt(comps, at, slack)
  slack = slack or M.NEAR_M
  for _, c in ipairs(comps) do
    for _, z in ipairs(c.zones) do
      for _, r in ipairs(z.rects) do
        if at.x > r[1] - slack and at.x < r[2] + slack and at.y > r[3] - slack and at.y < r[4] + slack and at.z > z.floor - 0.2 and at.z < z.top + 0.3 then return c, z end
      end
    end
  end
end

local function goodPlace(at)
  if type(at) ~= 'table' then return false end
  for _, k in ipairs({ 'x', 'y', 'z', 'w', 'l', 'h', 'turn' }) do
    if type(at[k]) ~= 'number' or at[k] ~= at[k] or math.abs(at[k]) > 30 then return false end
  end
  local function way(v) return type(v) == 'table' and type(v[1]) == 'number' and type(v[2]) == 'number' and type(v[3]) == 'number' end
  if at.yaw ~= nil and not (type(at.yaw) == 'number' and way(at.ex) and way(at.ey) and way(at.ez)) then return false end
  return at.tilt == nil or type(at.tilt) == 'number'
end

-- A name for a set of zones: a car changed to other parts packs its things anew.
function M.sig(zones)
  local s = { tostring(M.PACKING) }
  for _, z in ipairs(zones.boxes or zones) do           -- (career's own: a floor measured without its lid is a little another one, and nobody's things jump about for that)
    s[#s + 1] = string.format('%.2f', z.floor)
    for _, r in ipairs(z.rects) do s[#s + 1] = string.format('%.2f,%.2f,%.2f,%.2f', r[1], r[2], r[3], r[4]) end
  end
  return table.concat(s, ' ')
end

-- All of a car's big things put in again, the broad ones first (the axle under the box, as anybody would): { thing -> its
-- place }, or nil: they don't all find one that way either. more: one that is to go in with them.
function M.repack(car, comps, more)
  local list, out, things = {}, {}, {}
  for _, t in ipairs(car and car.things or {}) do if not (t.slot and t.slot.c == grids.CAR) then things[#things + 1] = t end end
  things[#things + 1] = more
  for i, t in ipairs(things) do
    local w, l = M.size(lookOf(t))
    list[#list + 1] = { t = t, i = i, foot = l >= M.LONG_M and 0 or w * l }
  end
  table.sort(list, function(a, b) if a.foot ~= b.foot then return a.foot > b.foot end return a.i < b.i end)
  local now = { things = {} }
  for _, e in ipairs(list) do
    local s = e.t.slot
    local at = M.spot({ things = now.things }, comps, e.t, s and s.c and { c = s.c } or nil, true)
    if not at then return nil end
    now.things[#now.things + 1], out[e.t] = { kind = e.t.kind, rec = e.t.rec, c = e.t.c, at = at }, at
  end
  return out
end

-- What lay on something that's gone comes down. True when something did.
function M.settle(car, comps)
  local list, moved = {}, false
  for _, t in ipairs(car.things) do if t.at and not t.at.long and not t.at.over then list[#list + 1] = t end end
  table.sort(list, function(a, b) return a.at.z < b.at.z end)
  for _, c in ipairs(comps) do
    local g
    for _, t in ipairs(list) do
      if t.slot and t.slot.c == c.id then
        g = g or field(c)
        local base
        covered(g, t.at, 1 - math.max(0.1, M.give(t)), function(i, j) local h = g.h[i][j] if h and t.at.z < g.top[i][j] then base = math.max(base or h, h) end end)
        if base and t.at.z > base + 0.015 and not t.at.rests then t.at.z, moved = base, true end
        fill(g, t.at, M.give(t))
      end
    end
  end
  return moved
end

-- Give every thing in a car (p.cars[key]) that has none a place: a big one t.at and its compartment (t.slot), a small one its squares; the others keep theirs. True when one
-- changed. (Asked every frame: with nothing to do it only counts.) litres: of a car nothing is known of.
local seen = setmetatable({}, { __mode = 'k' })
function M.arrange(car, zones, litres)
  local was, bare = seen[car], false
  for _, t in ipairs(car.things) do bare = bare or type(t.slot) ~= 'table' or t.at == nil and t.slot.c ~= grids.CAR end
  if was and was.zones == zones and was.n == #car.things and not bare then return false end
  local comps = M.comps(zones, litres)
  local sig, changed = M.sig(zones), false
  if car.sig ~= sig then
    for _, t in ipairs(car.sig and car.things or {}) do t.at = nil end      -- (none yet: what lies in it was laid down just now)
    car.sig, changed = sig, true
  end
  local big, small = {}, {}
  for _, t in ipairs(car.things) do
    if M.big(t) then big[#big + 1] = t if type(t.slot) == 'table' and t.slot.c == grids.CAR then t.slot, t.at = nil, nil end
    else
      small[#small + 1] = t
      if t.at ~= nil then t.at, changed = nil, true end
    end
  end
  changed = grids.settleCar(small) or changed
  if #comps == 0 then
    for _, t in ipairs(big) do if t.at == nil then t.at, changed = false, true end end
    seen[car] = { zones = zones, n = #car.things }
    return changed
  end
  local ids, sky = {}, nil
  for _, c in ipairs(comps) do ids[c.id] = true end
  for _, t in ipairs(big) do
    if t.at and not goodPlace(t.at) then t.at = nil end
    local s = type(t.slot) == 'table' and ids[t.slot.c] and t.slot.c or nil
    if t.at then s = t.at.long and (s or comps[1].id) or (M.compAt(comps, t.at) or {}).id or s or comps[1].id end
    if not s then t.slot = nil elseif not t.slot or t.slot.c ~= s or t.slot.x or t.slot.loose then t.slot = { c = s } end
  end
  for _, t in ipairs(big) do
    if t.at == nil then
      changed = true
      local want = t.slot and { c = t.slot.c } or nil
      local at, c = M.spot(car, comps, t, want, true)
      if not at then at, c = M.spot(car, comps, t, nil, true) end
      if not at then
        local all = M.repack(car, comps)
        if all then
          for _, o in ipairs(big) do o.at = all[o] end
          at, c = t.at, M.compAt(comps, t.at) or comps[1]
        end
      end
      if not at then at, c = M.spot(car, comps, t) end
      if not at then sky = sky or M.sky(comps) at, c = M.spot(car, sky, t) end      -- (it went in with the lid open, and stands up out of it)
      t.at = at or false                               -- (false: nowhere it can be seen: it is in the car all the same)
      t.slot = { c = c and c.id or t.slot and t.slot.c or comps[1].id }
    end
  end
  changed = M.settle(car, comps) or changed
  seen[car] = { zones = zones, n = #car.things }
  return changed
end
-- (something in it was moved or taken by hand: looked over anew)
function M.stir(car) if car then seen[car] = nil end end

-- Would this thing find a place beside what's in the car (car: p.cars[key], or nil: empty)? With no zones known: yes.
function M.fits(car, zones, thing)
  if #zones == 0 then return true end
  return M.spot(car, M.comps(zones), thing) ~= nil
end

-- The compartment a thing that came to rest at p ({ x, y, z }: its middle) lies in, or nil: it isn't in one (on the roof, on the shut lid).
function M.holds(comps, p)
  local c, z = M.compAt(comps, { x = p[1], y = p[2], z = p[3] })
  if not c or c.blind then return nil end
  local g = field(c)
  local i = math.max(1, math.min(g.nx, math.floor((p[1] - g.x0) / M.CELL) + 1))
  local j = math.max(1, math.min(g.ny, math.floor((p[2] - g.y0) / M.CELL) + 1))
  return p[3] <= (g.top[i][j] or z.top) and c or nil
end

------------------------------------------------------------------------------------------
-- as it's seen there

-- A thing on its way to its place (at): from = { x, y, z (its middle), ey, ez }, u: 0 .. 1. For M.pose.
function M.between(look, from, at, u)
  local _, y, z = M.pose(look, at)
  local function mix(p, q) return { p[1] + (q[1] - p[1]) * u, p[2] + (q[2] - p[2]) * u, p[3] + (q[3] - p[3]) * u } end
  local function unit(v) local d = math.sqrt(v[1] ^ 2 + v[2] ^ 2 + v[3] ^ 2) return d > 0.05 and { v[1] / d, v[2] / d, v[3] / d } or nil end
  local ey, ez = unit(mix(from.ey, y)), mix(from.ez, z)
  local k = ey and ez[1] * ey[1] + ez[2] * ey[2] + ez[3] * ey[3]
  ez = ey and unit({ ez[1] - ey[1] * k, ez[2] - ey[2] * k, ez[3] - ey[3] * k })
  if not ez then ey, ez = y, z end                      -- (turned right round: no way in between)
  local mid = mix({ from.x, from.y, from.z }, { at.x, at.y, at.z + at.h / 2 })
  return { x = mid[1], y = mid[2], z = mid[3], h = 0, ey = ey, ez = ez,
    ex = { ey[2] * ez[3] - ey[3] * ez[2], ey[3] * ez[1] - ey[1] * ez[3], ey[1] * ez[2] - ey[2] * ez[1] } }
end

-- A placed thing's model in the car's frame: where its origin is and its y and z axes ({ x, y, z } each).
function M.pose(look, at)
  if at.ey then                                         -- (as it fell: unfolded, its axes its own)
    local b, s, pos = look.box, look.scale, {}
    local mid = { at.x, at.y, at.z + at.h / 2 }
    for k = 1, 3 do pos[k] = mid[k] - at.ex[k] * (b[1] + b[4]) / 2 * s - at.ey[k] * (b[2] + b[5]) / 2 * s - at.ez[k] * (b[3] + b[6]) / 2 * s end
    return pos, at.ey, at.ez
  end
  local ex, ey, ez = { 1, 0, 0 }, { 0, 1, 0 }, { 0, 0, 1 }
  if look.pose == 'side' then ex, ez = { 0, 0, 1 }, { -1, 0, 0 }
  elseif look.pose == 'lay' then ex, ey, ez = { -1, 0, 0 }, { 0, 0, 1 }, { 0, 1, 0 } end
  if at.turn == 1 then
    local function r(v) return { -v[2], v[1], v[3] } end
    ex, ey, ez = r(ex), r(ey), r(ez)
  end
  if at.tilt then                                       -- (its rear end up)
    local s, c = math.sin(at.tilt), math.cos(at.tilt)
    local function r(v) return { v[1], v[2] * c - v[3] * s, v[2] * s + v[3] * c } end
    ex, ey, ez = r(ex), r(ey), r(ez)
  end
  local b, s = look.box, look.scale
  local mx, my, mz = (b[1] + b[4]) / 2 * s, (b[2] + b[5]) / 2 * s * (look.fold or 1), (b[3] + b[6]) / 2 * s
  local mid = { at.x, at.y, at.z + at.h / 2 }
  local pos = {}
  for k = 1, 3 do pos[k] = mid[k] - ex[k] * mx - ey[k] * my - ez[k] * mz end
  return pos, ey, ez
end

-- ... and how long its model is to be drawn along its y axis (a folded chair; one that fell there isn't folded).
function M.fold(look, at) return not at.ey and look.fold or 1 end

-- Which of the places a ray from o along d ({ x, y, z }, the car's frame) meets first within reach (m), and how far off; or nil.
function M.hit(places, o, d, reach)
  local best, bestT
  for i, at in pairs(places) do
    if at then
      local lo = { at.x - at.w / 2 - 0.03, at.y - at.l / 2 - 0.03, at.z - 0.03 }
      local hi = { at.x + at.w / 2 + 0.03, at.y + at.l / 2 + 0.03, at.z + at.h + 0.03 }
      local t0, t1 = 0, reach
      local o, d = o, d
      if at.yaw then                                    -- (the ray turned the other way about its middle)
        local c, s = math.cos(at.yaw), math.sin(at.yaw)
        local x, y = o[1] - at.x, o[2] - at.y
        o, d = { at.x + x * c + y * s, at.y + y * c - x * s, o[3] }, { d[1] * c + d[2] * s, d[2] * c - d[1] * s, d[3] }
      end
      for k = 1, 3 do
        if math.abs(d[k]) < 1e-6 then
          if o[k] < lo[k] or o[k] > hi[k] then t1 = -1 end
        else
          local a, b = (lo[k] - o[k]) / d[k], (hi[k] - o[k]) / d[k]
          if a > b then a, b = b, a end
          t0, t1 = math.max(t0, a), math.min(t1, b)
        end
      end
      if t0 <= t1 and (not bestT or t0 < bestT) then best, bestT = i, t0 end
    end
  end
  return best, bestT
end

------------------------------------------------------------------------------------------
-- the car (game side)

local cache = {}            -- vehicle id -> { data (the game's record it was read from), zones, ref }

local function vehicleData(o)
  local cvm = rawget(_G, 'core_vehicle_manager')
  return cvm and cvm.getVehicleData and cvm.getVehicleData(o:getId()) or nil
end

M.NOT_LOAD = { 'seat', 'roof', 'interior', 'sparetire', 'frunk', 'hood' }   -- slots that are no boot, bed or bay

local function loadSlot(id)
  id = tostring(id):lower()
  for _, w in ipairs(M.NOT_LOAD) do if id:find(w, 1, true) then return false end end
  return true
end

-- career's boxes that would go in the car's empty load slots: for each slot, the part with the most of them.
local function carBoxes(d)
  local ok, io = pcall(require, 'jbeam/io')
  if not (ok and io and io.getAvailableSlotNameMap and d.ioCtx and d.config and d.config.partsTree) then return {} end
  local map = io.getAvailableSlotNameMap(d.ioCtx) or {}
  local out = {}
  local function vec(v) return type(v) == 'table' and v or {} end
  local function boxesOf(name)
    local part, list = io.getPart(d.ioCtx, name), {}
    for _, s in ipairs(part and part.slots2 or {}) do
      local size = tostring(s.name):match('^cargo_load_box_(%u+)_')
      local at = s.nodeMove or s.nodeOffset
      if size and M.BOX[size] and at then
        local z = tonumber(at.z) or 0
        if tostring(s.name):find('_L_seats') then z = z - 0.22 end      -- (this box's origin is its middle)
        list[#list + 1] = { x = tonumber(at.x) or 0, y = tonumber(at.y) or 0, z = z, size = size,
          turned = tostring(s.name):find('90deg', 1, true) ~= nil }
      end
    end
    return list
  end
  local function walk(node, x, y, z)
    local part = node.chosenPartName and node.chosenPartName ~= '' and io.getPart(d.ioCtx, node.chosenPartName) or nil
    local moved = {}
    for _, s in ipairs(part and part.slots2 or {}) do                   -- (an older slot has a type and no name)
      local n = s.name or s.type
      if n then moved[n] = vec(s.nodeOffset or s.nodeMove) end
    end
    for id, c in pairs(node.children or {}) do
      local m = moved[c.id or id] or {}
      local cx, cy, cz = x + (tonumber(m.x) or 0), y + (tonumber(m.y) or 0), z + (tonumber(m.z) or 0)
      if (c.chosenPartName or '') == '' then
        if loadSlot(c.id or id) then
          local best, names = {}, {}
          for _, n in ipairs(map[c.id or id] or {}) do names[#names + 1] = n end
          table.sort(names)
          for _, n in ipairs(names) do
            local list = boxesOf(n)
            if #list > #best then best = list end
          end
          for _, b in ipairs(best) do out[#out + 1] = { x = b.x + cx, y = b.y + cy, z = b.z + cz, size = b.size, turned = b.turned } end
        end
      else walk(c, cx, cy, cz) end
    end
  end
  walk(d.config.partsTree, 0, 0, 0)
  return out
end

-- A car's triangles as it was built: { ax, ay ... cz, its part's name, its three nodes }. but: { [node] = true }: not those that are all of these.
local function trisOf(d, but)
  local out, nodes = {}, d.vdata.nodes
  for _, k in pairs(d.vdata.triangles) do
    if type(k) == 'table' and k.id1 and not k.wheelID and not (but and but[k.id1] and but[k.id2] and but[k.id3]) then
      local a, b, c = nodes[k.id1], nodes[k.id2], nodes[k.id3]
      a, b, c = a and a.pos, b and b.pos, c and c.pos
      if a and b and c then out[#out + 1] = { a.x, a.y, a.z, b.x, b.y, b.z, c.x, c.y, c.z, k.partOrigin or '' } end
    end
  end
  return out
end

-- The boot as it really is (floors.lua) in place of career's boxes, the first n of the zones. Known once for a car's version: a lid that's gone later leaves it as it was.
local real_ = {}
local function real(d, zones, n)
  if n == 0 or not d.vdata.triangles or not d.vdata.nodes then return zones end
  local boxes, front, y0, y1, tris = {}, nil, math.huge, -math.huge, nil
  for i = 1, n do
    boxes[i] = zones[i]
    for _, r in ipairs(zones[i].rects) do y0, y1 = math.min(y0, r[3]), math.max(y1, r[4]) end
  end
  for i = n + 1, #zones do for _, r in ipairs(zones[i].rects) do front = math.max(front or -math.huge, r[4]) end end
  local out = { boxes = zones }
  local key = tostring(d.vehicleDirectory or d.config and d.config.model) .. M.sig(boxes)
  local z = real_[key]
  if z == nil then
    tris = trisOf(d)
    local bed = y1 - y0 >= M.BED_M
    local ok, got = pcall(floors.measure, boxes, tris, bed, front)
    if ok and not got and not bed then                  -- (its lid is gone: with nothing asked for over it)
      ok, got = pcall(floors.measure, boxes, tris, true, front)
      if ok and got then got.bed, got.lidless = false, true end
    end
    if not ok and log then log('W', 'beamngFishing', 'the boot\'s floor: ' .. tostring(got)) end
    z = ok and got or false
    real_[key] = z
  end
  if not z then return zones end
  out[1] = z
  for i = n + 1, #zones do out[#out + 1] = zones[i] end
  return out
end

-- The places a car has: its zones (empty: none known), read once from its parts.
function M.zones(o)
  local d = vehicleData(o)
  if not (d and d.vdata) then return {} end
  local c = cache[o:getId()]
  if c and c.data[1] == d then return c.zones end
  local ok, boxes = pcall(carBoxes, d)
  if not ok and log then log('W', 'beamngFishing', 'the car\'s load places: ' .. tostring(boxes)) end
  local zones = M.boxZones(ok and boxes or {})
  local boot, seats = #zones, {}
  for _, s in pairs(d.vdata.occupantSlotsById or d.vdata.occupantSlots or {}) do
    if type(s) == 'table' and s.id and type(s.nodeMove) == 'table' then
      seats[#seats + 1] = { id = s.id, x = s.nodeMove.x or 0, y = s.nodeMove.y or 0, z = s.nodeMove.z or 0,
        driver = s.defaultPermissionMode == 'driver' or s.id == 'FL' }
    end
  end
  table.sort(seats, function(a, b) return tostring(a.id) < tostring(b.id) end)
  -- (sat on the right: the seat beside the driver is the left one)
  for _, s in ipairs(seats) do
    if s.id == 'FR' and s.driver then
      for _, q in ipairs(seats) do if q.id == 'FL' then q.driver = false end end
    end
  end
  for _, z in ipairs(M.seatZones(seats)) do zones[#zones + 1] = z end
  zones = real(d, zones, boot)
  local ref = d.vdata.refNodes and d.vdata.refNodes[0]
  local node = ref and d.vdata.nodes and d.vdata.nodes[ref.ref]
  local p = node and (node.pos or node)
  -- (the car's data held weakly, and cars that are gone dropped: it's megabytes a car, and kept here they stayed for good)
  for id in pairs(cache) do if not be:getObjectByID(id) then cache[id] = nil end end
  cache[o:getId()] = { data = setmetatable({ d }, { __mode = 'v' }), zones = zones, ref = p and vec3(p.x or 0, p.y or 0, p.z or 0) or vec3(0, 0, 0) }
  return zones
end

-- The same with a lid of its boot open or gone (key: which, nodes: fn() -> { [node] = true } of its metal): no roof there but what's really the body's, or a shelf.
function M.openZones(o, key, nodes)
  local zones, d, c = M.zones(o), vehicleData(o), cache[o:getId()]
  local z = zones[1]
  if not (z and d and c) or z.seat then return zones end
  c.open = c.open or {}
  if not c.open[key] then
    local n = {}
    for k, v in pairs(z) do n[k] = v end
    n.sky = key
    local tris = trisOf(d, nodes())
    if z.grid then
      local ok, rim = pcall(floors.rim, z.grid, tris)
      n.rim = ok and rim or nil
    end
    if z.bed then n.sky = nil
    elseif z.grid then
      n.grid = { x0 = z.grid.x0, y0 = z.grid.y0, nx = z.grid.nx, ny = z.grid.ny, h = z.grid.h }
      local ok, top, high = pcall(floors.sky, z.grid, tris)
      n.grid.top, n.top = ok and top or z.grid.top, ok and high or z.top
    else n.top = z.floor + floors.SKY_M end
    local out = { boxes = zones.boxes or zones, n }
    for i = 2, #zones do out[i] = zones[i] end
    c.open[key] = out
  end
  return c.open[key]
end
-- Its lid as ajar.lua wants it: tris as it is shut, its hinge. l: lids.lua's ({ tris, hinge }).
function M.lidMetal(o, l)
  local d = vehicleData(o)
  local nodes = d and d.vdata and d.vdata.nodes
  if not (nodes and l.tris and l.hinge) then return nil end
  local function p(n) local q = nodes[n] and nodes[n].pos return q and { q.x, q.y, q.z } or nil end
  local a, b, tris = p(l.hinge[1]), p(l.hinge[2]), {}
  for i = 1, #l.tris - 2, 3 do
    local x, y, z = p(l.tris[i]), p(l.tris[i + 1]), p(l.tris[i + 2])
    if x and y and z then tris[#tris + 1] = { x[1], x[2], x[3], y[1], y[2], y[3], z[1], z[2], z[3] } end
  end
  return a and b and tris[1] and tris or nil, a, b
end

-- The car's frame now: its origin (the jbeam's 0, 0, 0) in the world and the ways of x (left), y (rear) and z (up).
function M.frame(o)
  local c = cache[o:getId()]
  local ref = c and c.ref or vec3(0, 0, 0)
  local fwd, up = vec3(o:getDirectionVector()):normalized(), vec3(o:getDirectionVectorUp()):normalized()
  local y = fwd * -1
  local x = y:cross(up):normalized()                    -- (rear x up = left)
  local z = x:cross(y):normalized()
  return { o = vec3(o:getPosition()) - x * ref.x - y * ref.y - z * ref.z, x = x, y = y, z = z }
end

function M.toWorld(f, v) return f.o + f.x * v[1] + f.y * v[2] + f.z * v[3] end
function M.dir(f, v) return f.x * v[1] + f.y * v[2] + f.z * v[3] end
function M.toCar(f, p)
  local d = p - f.o
  return { d:dot(f.x), d:dot(f.y), d:dot(f.z) }
end
function M.dirToCar(f, v) return { v:dot(f.x), v:dot(f.y), v:dot(f.z) } end

function M.forget() cache = {} end

return M
