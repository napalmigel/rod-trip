-- How many squares a thing takes on a page of squares (Tarkov's way): the backpack's, the tackle tray's (tray.lua), and the page every car has for the small
-- things in it (the big ones lie in its boot: places.lua says which are which).
-- A thing keeps its squares: t.slot = { c = <the compartment's id>, x, y } (its top left one, from 1).
-- Pure (tests/test_grids.lua).
local M = {}

-- the cells each thing takes (wide, high), in the backpack and in a tray
M.CELLS = { rod = { 3, 2 }, worm = { 1, 2 }, spinner = { 1, 2 }, sinker = { 1, 2 }, ice = { 2, 1 }, rest = { 1, 2 }, lantern = { 1, 2 }, trap = { 2, 2 },
  chair = { 2, 3 }, fire = { 2, 2 }, wood = { 2, 1 }, tent = { 3, 1 }, debender = { 2, 2 },
  boat = { 3, 2 }, cooler = { 2, 2 }, keepnet = { 2, 1 }, livewell = { 2, 2 }, freezer = { 3, 3 }, boot = { 1, 1 },
  tyre = { 2, 2 } }
for _, g in ipairs(require('beamngFishing/tripgear').LIST) do M.CELLS[g.id] = g.cells or { 1, 1 } end
M.FISH_CELLS = { { 1.5, 2, 1 }, { 6, 3, 2 }, { math.huge, 4, 2 } }    -- (a fish: up to so many kg, wide, high)

function M.cells(t)
  if t.kind == 'fish' and not t.c.junk then
    for _, f in ipairs(M.FISH_CELLS) do if (t.c.kg or 0) <= f[1] then return f[2], f[3] end end
  end
  local r = t.rec
  if r and type(r.cells) == 'table' then return r.cells[1], r.cells[2] end   -- (a thing of its own size)
  local c = M.CELLS[t.kind == 'fish' and t.c.id or r and ((r.kind == 'camp' or r.kind == 'bait') and r.id or r.kind) or t.kind]
    or { 1, 1 }
  return c[1], c[2]
end

local function free(box, c, x, y, w, h, but)
  if x < 1 or y < 1 or x + w - 1 > c.cols or y + h - 1 > c.rows then return false end
  for _, t in ipairs(box and box.things or {}) do
    local s = t ~= but and t.slot
    if s and s.c == c.id and s.x then
      local a, b = M.cells(t)
      if x < s.x + a and s.x < x + w and y < s.y + b and s.y < y + h then return false end
    end
  end
  return true
end

-- Free squares for a thing in a box ({ things }): { c, x, y }, or nil: none. comps: { { id, cols, rows } ... }; want: { c, x, y }: there if it can be, else the
-- first free ones of that compartment; nil: of any.
function M.find(box, comps, t, want)
  local w, h = M.cells(t)
  for _, c in ipairs(comps) do
    if (not want or want.c == c.id) and w <= c.cols and h <= c.rows then
      if want and want.x and want.y then
        local x = math.max(1, math.min(c.cols - w + 1, math.floor(want.x)))
        local y = math.max(1, math.min(c.rows - h + 1, math.floor(want.y)))
        if free(box, c, x, y, w, h, t) then return { c = c.id, x = x, y = y } end
      end
      for y = 1, c.rows - h + 1 do
        for x = 1, c.cols - w + 1 do
          if free(box, c, x, y, w, h, t) then return { c = c.id, x = x, y = y } end
        end
      end
    end
  end
end

-- The page of a car's small things: as wide as the backpack's, and as many rows as they take (CAR_ROWS at least): it's never full.
M.CAR, M.CAR_COLS, M.CAR_ROWS = 'grid', 13, 3
local function onPage(car)
  local out, last = {}, 0
  for _, t in ipairs(car and car.things or {}) do
    if t.slot and t.slot.c == M.CAR then
      out[#out + 1] = t
      if t.slot.y then last = math.max(last, t.slot.y + select(2, M.cells(t)) - 1) end
    end
  end
  return out, last
end
function M.carPage(car)
  local _, last = onPage(car)
  return { id = M.CAR, name = 'Small things', cols = M.CAR_COLS, rows = math.max(M.CAR_ROWS, last) }
end

-- Squares on it for a small thing: want ({ x, y }) if they're free, else the first free ones.
function M.inCar(car, t, want)
  local list, last = onPage(car)
  local page = { { id = M.CAR, cols = M.CAR_COLS, rows = math.max(M.CAR_ROWS, last) + select(2, M.cells(t)) } }
  return M.find({ things = list }, page, t, want and want.x and want.y and { c = M.CAR, x = want.x, y = want.y } or nil)
end

-- All of them put in again, the big ones first and what's alike side by side.
function M.sortCar(car)
  local list, key = onPage(car), {}
  for i, t in ipairs(list) do
    local w, h = M.cells(t)
    local r = t.rec
    key[t] = { -h, -w, (r and tostring(r.kind) .. ':' .. tostring(r.id) or t.kind .. ':' .. tostring(t.c and t.c.id)), i }
  end
  table.sort(list, function(a, b)
    for k = 1, 4 do if key[a][k] ~= key[b][k] then return key[a][k] < key[b][k] end end
    return false
  end)
  local now = { things = {} }
  for _, t in ipairs(list) do
    t.slot = M.inCar(now, t)
    now.things[#now.things + 1] = t
  end
end

local function whole(v) return type(v) == 'number' and v == math.floor(v) end

-- Squares for every thing that has none, or none that are there (a smaller tray, an older save): true when one changed. One with no room left stays
-- without: it is in it all the same, and can be taken out.
function M.settle(box, comps)
  local byId, changed, kept = {}, false, { things = {} }
  for _, c in ipairs(comps) do byId[c.id] = c end
  for _, t in ipairs(box.things) do
    local s = t.slot
    if s ~= nil then
      local c = type(s) == 'table' and byId[s.c]
      local w, h = M.cells(t)
      if c and whole(s.x) and whole(s.y) and free(kept, c, s.x, s.y, w, h) then kept.things[#kept.things + 1] = t
      else t.slot, changed = nil, true end
    end
  end
  for _, t in ipairs(box.things) do
    if not t.slot then
      t.slot = M.find(box, comps, t)
      changed = changed or t.slot ~= nil
    end
  end
  return changed
end

-- ... for a car's small things (a list).
function M.settleCar(small)
  local rows = M.CAR_ROWS
  for _, t in ipairs(small) do rows = rows + select(2, M.cells(t)) + (t.slot and whole(t.slot.y) and math.min(100, t.slot.y) or 0) end
  return M.settle({ things = small }, { { id = M.CAR, cols = M.CAR_COLS, rows = rows } })
end

return M
