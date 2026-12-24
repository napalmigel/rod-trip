-- Where a thing packed in a car (stow.lua) stands in it, so you see your cooler in the boot and the rods between the
-- seats, not a list. The places are the game's own: career mode's storage boxes are parts of each car, made to stand in
-- its boot, its bed or its load bay, and their parts say where (nothing is fitted: that would respawn the car); the
-- seats are its occupants'. A thing goes in the boot first, then on the back seat, then beside the driver: on the
-- floor there, or on top of what stands there, as long as there is room over it.
-- Everything is in the car's own frame, the jbeam's: x to its left, y to its rear, z up (m). The packing is pure
-- (tests/test_places.lua); zones(o) and frame(o) read the car.
local M = {}
local gear = require('beamngFishing/gear')
local props = require('beamngFishing/props')
local tripgear = require('beamngFishing/tripgear')

M.CELL = 0.05               -- m: the grid a floor is packed on
M.BOX = { S = { 0.24, 0.30, 0.12 }, M = { 0.59, 0.25, 0.25 }, L = { 0.59, 0.50, 0.50 }, XL = { 1.18, 1.00, 1.00 } }
                            -- m: career's boxes, across, along and high (a "_90deg" one stands turned)
M.HEAD = 0.20               -- m over the boxes there is still room for a thing
M.FLOOR_M = 0.10            -- m: boxes this level with each other stand on one floor
M.INSET = 0.06              -- m: a boot narrows to the rear: so much of its last box is no floor
M.EASE = 0.16               -- m: ... and so much more floor there is round the boxes: they stand clear of the boot's walls ...
M.BOOT_W, M.BOOT_L = 1.15, 1.0 -- ... up to a boot this wide and long (a bigger one is as big as its boxes say)
M.STEADY = 0.6              -- of its foot a thing needs to stand on: no cooler on top of a rod
M.GAP = 0.18                -- m between two boxes that is floor too
M.SEAT_W, M.SEAT_L = 0.5, 0.5 -- m: a seat to put things on ...
M.SEAT_FWD, M.SEAT_DOWN = 0.12, 0.03 -- ... this much ahead of, and under, where its occupant sits
M.SEAT_OVER = 0.2           -- m: a thing on a seat may stick out over its edge
M.SEAT_HEAD = 0.62          -- m: as high as things on a seat reach
M.BENCH_M = 1.1             -- m: rear seats no farther apart are one bench
M.LONG_M = 1.5              -- m: a thing this long (a rod) that has no floor long enough lies between the seats ...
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
M.SQUISH = { 0.88, 0.75, 0.6 }   -- no place for it, though there are cells: so much smaller it's looked for once more: squeezed in between the others, a little into them
M.PACKING = 4               -- (another number when things take other places than before: cars packed by an older version are packed anew)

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

-- its size as it lies: across, along, high.
function M.size(look)
  local b, s = look.box, look.scale
  local x, y, z = (b[4] - b[1]) * s, (b[5] - b[2]) * s * (look.fold or 1), (b[6] - b[3]) * s
  if look.pose == 'side' then return z, y, x end
  if look.pose == 'lay' then return x, z, y end
  return x, y, z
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
-- packing

-- a zone as a grid: its cells ([ix][iy] = the height things there reach, its floor when bare; nil: no floor)
local function grid(z)
  local g = { x0 = math.huge, y0 = math.huge, h = {} }
  local x1, y1 = -math.huge, -math.huge
  for _, r in ipairs(z.rects) do
    g.x0, x1, g.y0, y1 = math.min(g.x0, r[1]), math.max(x1, r[2]), math.min(g.y0, r[3]), math.max(y1, r[4])
  end
  g.nx, g.ny = math.floor((x1 - g.x0) / M.CELL + 0.5), math.floor((y1 - g.y0) / M.CELL + 0.5)
  for i = 1, g.nx do
    g.h[i] = {}
    for j = 1, g.ny do
      local x, y = g.x0 + (i - 0.5) * M.CELL, g.y0 + (j - 0.5) * M.CELL
      for _, r in ipairs(z.rects) do
        if x > r[1] - M.GAP / 2 and x < r[2] + M.GAP / 2 and y > r[3] - M.GAP / 2 and y < r[4] + M.GAP / 2 then
          g.h[i][j] = z.floor
          break
        end
      end
    end
  end
  return g
end

local function cells(m) return math.max(1, math.ceil((m - 0.02) / M.CELL)) end

-- the height a w x l cells footprint at (i, j) stands at, or nil (no floor under some of it, or it would tip over).
local function under(g, i, j, w, l)
  local top, on = -math.huge, 0
  for a = i, i + w - 1 do
    for b = j, j + l - 1 do
      local h = g.h[a] and g.h[a][b]
      if not h then return nil end
      if h > top + 0.02 then on = 0 end
      if h > top - 0.02 then on = on + 1 end
      if h > top then top = h end
    end
  end
  return on >= M.STEADY * w * l and top or nil
end

-- mark a place taken (at: { x, y, z (its middle, its foot), w, l, h }, as it lies)
local function fill(g, at)
  for a = 1, g.nx do
    for b = 1, g.ny do
      local x, y = g.x0 + (a - 0.5) * M.CELL, g.y0 + (b - 0.5) * M.CELL
      if g.h[a][b] and math.abs(x - at.x) < at.w / 2 and math.abs(y - at.y) < at.l / 2 then
        g.h[a][b] = math.max(g.h[a][b], at.z + at.h)
      end
    end
  end
end

-- A place for a thing w x l x h (m) with others there already (taken: places): { x, y, z, w, l, h, turn }, or nil: no
-- room. The first zone it fits; there the lowest it can stand, then the farthest back.
function M.find(zones, taken, w, l, h)
  for _, z in ipairs(zones) do
    if h <= z.top - z.floor + 1e-6 then
      local g = grid(z)
      for _, at in ipairs(taken) do
        if not at.long and at.z < z.top and at.z + at.h > z.floor - 0.05 then fill(g, at) end
      end
      local best
      for turn = 0, 1 do
        local a, b = w, l
        if turn == 1 then a, b = l, w end
        local ca, cb = cells(a), cells(b)
        for j = g.ny - cb + 1, 1, -1 do
          for i = 1, g.nx - ca + 1 do
            local base = under(g, i, j, ca, cb)
            if base and base + h <= z.top + 1e-6 then
              local y = g.y0 + (j - 1 + cb / 2) * M.CELL
              if not best or base < best.z - 0.005 or (base < best.z + 0.005 and y > best.y + 1e-6) then
                best = { x = g.x0 + (i - 1 + ca / 2) * M.CELL, y = y, z = base, w = a, l = b, h = h, turn = turn }
              end
            end
          end
        end
      end
      if best then return best end
    end
  end
  if l >= M.LONG_M then                                 -- a rod
    local n, bench = 0, nil
    for _, at in ipairs(taken) do if at.long then n = n + 1 end end
    if n >= M.LONG_MAX then return nil end
    for _, z in ipairs(zones) do
      bench = bench or (z.back and z)
      local y0, y1, x1 = math.huge, -math.huge, -math.huge
      for _, r in ipairs(z.rects) do y0, y1, x1 = math.min(y0, r[3]), math.max(y1, r[4]), math.max(x1, r[2]) end
      if y1 - y0 >= M.BED_M then                        -- along the bed's side, its tip up over the tailgate
        local s, c = math.sin(M.BED_UP), math.cos(M.BED_UP)
        return { x = x1 - 0.05 - n * M.LONG_STEP, y = y0 + l * c / 2, z = z.floor, w = w, l = l * c, h = h + l * s, turn = 0,
          long = true, tilt = M.BED_UP }
      end
    end
    if bench then                                       -- between the seats, over the back one
      local r = bench.rects[1]
      return { x = (n % 2 == 0 and 1 or -1) * math.floor((n + 1) / 2) * M.LONG_STEP, y = r[4] + M.LONG_BACK - l / 2,
        z = bench.floor + M.LONG_UP, w = w, l = l, h = h, turn = 0, long = true }
    end
  end
  return nil
end

local function goodPlace(at)
  if type(at) ~= 'table' then return false end
  for _, k in ipairs({ 'x', 'y', 'z', 'w', 'l', 'h', 'turn' }) do
    if type(at[k]) ~= 'number' or at[k] ~= at[k] or math.abs(at[k]) > 30 then return false end
  end
  return at.tilt == nil or type(at.tilt) == 'number'
end

-- A name for a set of zones: a car changed to other parts packs its things anew.
function M.sig(zones)
  local s = { tostring(M.PACKING) }
  for _, z in ipairs(zones) do
    s[#s + 1] = string.format('%.2f', z.floor)
    for _, r in ipairs(z.rects) do s[#s + 1] = string.format('%.2f,%.2f,%.2f,%.2f', r[1], r[2], r[3], r[4]) end
  end
  return table.concat(s, ' ')
end

-- All of a car's things put in again, the broad ones first (the folded chair under the cooler, as anybody would): { thing -> its
-- place }, or nil: they don't all find one that way either.
local function again(car, zones, zonesOf)
  local list, taken, out = {}, {}, {}
  for i, t in ipairs(car.things) do
    local look = M.look(t)
    if look then
      local w, l, h = M.size(look)
      list[#list + 1] = { t = t, i = i, w = w, l = l, h = h, foot = l >= M.LONG_M and 0 or w * l }
    end
  end
  table.sort(list, function(a, b) if a.foot ~= b.foot then return a.foot > b.foot end return a.i < b.i end)
  for _, e in ipairs(list) do
    local at = M.find(zonesOf and zonesOf(e.t) or zones, taken, e.w, e.l, e.h)
    if not at then return nil end
    taken[#taken + 1], out[e.t] = at, at
  end
  return out
end

-- Give every thing in a car (p.cars[key]) that has none a place (t.at); the others keep theirs. True when one changed.
-- zonesOf(t): the zones it may stand in (its compartment's: grids.lua), when not all of them.
function M.arrange(car, zones, zonesOf)
  local sig, changed = M.sig(zones), false
  if car.sig ~= sig then
    for _, t in ipairs(car.things) do t.at = nil end
    car.sig, changed = sig, true
  end
  local taken = {}
  for _, t in ipairs(car.things) do
    if t.at ~= nil and t.at ~= false and not goodPlace(t.at) then t.at = nil end
    if t.at then taken[#taken + 1] = t.at end
  end
  for _, t in ipairs(car.things) do
    if t.at == nil then
      local look = M.look(t)
      local at
      if look then at = M.find(zonesOf and zonesOf(t) or zones, taken, M.size(look)) end
      local all = look and not at and again(car, zones, zonesOf)
      if all then
        for _, o in ipairs(car.things) do o.at = all[o] or false end
        return true
      end
      if look and not at then
        local w, l, h = M.size(look)
        for _, k in ipairs(M.SQUISH) do
          at = at or M.find(zonesOf and zonesOf(t) or zones, taken, w * k, l * k, h * k)
        end
      end
      t.at, changed = at or false, true                 -- (false: nowhere it can be seen: it is in the car all the same)
      if at then taken[#taken + 1] = at end
    end
  end
  return changed
end

-- Would this thing find a place beside what's in the car (car: p.cars[key], or nil: empty)? With no zones known: yes.
function M.fits(car, zones, thing)
  if #zones == 0 then return true end
  local look = M.look(thing)
  if not look then return true end
  local taken = {}
  for _, t in ipairs(car and car.things or {}) do if t.at then taken[#taken + 1] = t.at end end
  return M.find(zones, taken, M.size(look)) ~= nil
end

-- A placed thing's model in the car's frame: where its origin is and its y and z axes ({ x, y, z } each).
function M.pose(look, at)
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

-- Which of the places a ray from o along d ({ x, y, z }, the car's frame) meets first within reach (m), and how far off; or nil.
function M.hit(places, o, d, reach)
  local best, bestT
  for i, at in pairs(places) do
    if at then
      local lo = { at.x - at.w / 2 - 0.03, at.y - at.l / 2 - 0.03, at.z - 0.03 }
      local hi = { at.x + at.w / 2 + 0.03, at.y + at.l / 2 + 0.03, at.z + at.h + 0.03 }
      local t0, t1 = 0, reach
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

-- The places a car has: its zones (empty: none known), read once from its parts.
function M.zones(o)
  local d = vehicleData(o)
  if not (d and d.vdata) then return {} end
  local c = cache[o:getId()]
  if c and c.data[1] == d then return c.zones end
  local ok, boxes = pcall(carBoxes, d)
  if not ok and log then log('W', 'beamngFishing', 'the car\'s load places: ' .. tostring(boxes)) end
  local zones = M.boxZones(ok and boxes or {})
  local seats = {}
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
  local ref = d.vdata.refNodes and d.vdata.refNodes[0]
  local node = ref and d.vdata.nodes and d.vdata.nodes[ref.ref]
  local p = node and (node.pos or node)
  -- (the car's data held weakly, and cars that are gone dropped: it's megabytes a car, and kept here they stayed for good)
  for id in pairs(cache) do if not be:getObjectByID(id) then cache[id] = nil end end
  cache[o:getId()] = { data = setmetatable({ d }, { __mode = 'v' }), zones = zones, ref = p and vec3(p.x or 0, p.y or 0, p.z or 0) or vec3(0, 0, 0) }
  return zones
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
