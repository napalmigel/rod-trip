-- A car's room as Tarkov draws it: the boot, the back seat and the seat beside the driver are a grid of cells each, as
-- big as that place really is, and every thing takes its own cells in one of them. The grid is the rule: what finds no
-- free cells doesn't go in, unless there is room to be seen (squeeze), and a thing goes only where it would fit if the place were empty (no chest freezer on the
-- front seat). places.lua gives the places and stands the things in them, to be seen; bag.lua shows the grids.
-- A thing in a car keeps its cells: t.slot = { c = <the compartment's id>, x, y } (its top left cell, from 1).
-- Pure (tests/test_grids.lua).
local M = {}
local places = require('beamngFishing/places')

M.COL_M = 0.19              -- m of a place's width a column stands for
M.CELL_L = 14               -- litres of the place's air a cell stands for (things never pack without gaps)
M.LOOSE_L = 9               -- ... of a car's litres (stow.room), when nothing is known of its places
M.COLS_MIN, M.COLS_MAX, M.ROWS_MAX = 3, 13, 14
M.TALL = 8                  -- rows: a place higher than this on the screen is drawn at its widest instead

-- the cells each thing takes (wide, high), in a car as in the backpack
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

local function shape(litres, cellL, width)
  local n = math.max(1, litres / cellL)
  local cols = math.floor(width / M.COL_M + 0.5)
  if n / cols > M.TALL then cols = M.COLS_MAX end
  cols = math.max(M.COLS_MIN, math.min(M.COLS_MAX, cols))
  return cols, math.max(2, math.min(M.ROWS_MAX, math.floor(n / cols + 0.5)))
end

-- The compartments of a car: { { id, name, cols, rows, zones } ... }, from its zones (places.lua's), or, with none
-- known, one of its litres.
function M.compartments(zones, litres)
  if #zones == 0 then
    local cols, rows = shape(litres, M.LOOSE_L, math.huge)
    return { { id = 'boot', name = 'Boot', cols = cols, rows = rows, zones = {} } }
  end
  local out, byId = {}, {}
  for _, z in ipairs(zones) do
    local id = z.back and 'back' or z.seat and 'front' or 'boot'
    local c = byId[id]
    if not c then
      c = { id = id, zones = {}, litres = 0, x0 = math.huge, x1 = -math.huge, y0 = math.huge, y1 = -math.huge }
      byId[id], out[#out + 1] = c, c
    end
    c.zones[#c.zones + 1] = z
    local x0, x1, y0, y1 = math.huge, -math.huge, math.huge, -math.huge
    for _, r in ipairs(z.rects) do
      x0, x1, y0, y1 = math.min(x0, r[1]), math.max(x1, r[2]), math.min(y0, r[3]), math.max(y1, r[4])
    end
    c.litres = c.litres + 1000 * (x1 - x0) * (y1 - y0) * (z.top - z.floor)
    c.x0, c.x1, c.y0, c.y1 = math.min(c.x0, x0), math.max(c.x1, x1), math.min(c.y0, y0), math.max(c.y1, y1)
  end
  for _, c in ipairs(out) do
    c.cols, c.rows = shape(c.litres, M.CELL_L, c.x1 - c.x0)
    c.name = c.id == 'back' and 'Back seat' or c.id == 'front' and 'Front seat' or c.y1 - c.y0 >= places.BED_M and 'Load bed' or 'Boot'
  end
  return out
end

local function free(car, c, x, y, w, h, but)
  if x < 1 or y < 1 or x + w - 1 > c.cols or y + h - 1 > c.rows then return false end
  for _, t in ipairs(car and car.things or {}) do
    local s = t ~= but and t.slot
    if s and s.c == c.id and s.x then
      local a, b = M.cells(t)
      if x < s.x + a and s.x < x + w and y < s.y + b and s.y < y + h then return false end
    end
  end
  return true
end

local function firstFree(car, c, w, h, but)
  for y = 1, c.rows - h + 1 do
    for x = 1, c.cols - w + 1 do
      if free(car, c, x, y, w, h, but) then return { c = c.id, x = x, y = y } end
    end
  end
end

-- Is a compartment too small for a thing, even empty? (Its cells, and how high and long it really is: known once for each size.)
local known, many = {}, 0
function M.never(c, t)
  local w, h = M.cells(t)
  if w > c.cols or h > c.rows then return true end
  local look = places.look(t)
  if #c.zones == 0 or not look then return false end
  local key = string.format('%s|%.2f,%.2f,%.2f', places.sig(c.zones), places.size(look))
  if known[key] == nil then
    if many > 400 then known, many = {}, 0 end
    known[key], many = not places.fits(nil, c.zones, t), many + 1
  end
  return known[key]
end

-- Free cells for a thing in a car (p.cars[key], or nil: empty): { c, x, y }, or nil and why. want: { c, x, y }: there
-- if it can be, else elsewhere in that compartment; nil: the first compartment it goes in.
function M.find(car, comps, t, want)
  local w, h = M.cells(t)
  local why
  for _, c in ipairs(comps) do
    if not want or want.c == c.id then
      if M.never(c, t) then
        why = why or 'too big for the ' .. c.name:lower()
      else
        if want and want.x and want.y then
          local x = math.max(1, math.min(c.cols - w + 1, math.floor(want.x)))
          local y = math.max(1, math.min(c.rows - h + 1, math.floor(want.y)))
          if free(car, c, x, y, w, h, t) then return { c = c.id, x = x, y = y } end
        end
        local s = firstFree(car, c, w, h, t)
        if s then return s end
        why = 'no room for it in the ' .. (want and c.name:lower() or 'car')
      end
    end
  end
  return nil, why or 'it does not go there'
end

-- No cells free, but there is room in it to be seen (places.lua): squeezed in between the others: { c, loose = true }, or nil. want: that compartment only.
function M.squeeze(car, comps, t, want)
  for _, c in ipairs(comps) do
    if (not want or want.c == c.id) and #c.zones > 0 and not M.never(c, t) and places.fits(car, c.zones, t) then return { c = c.id, loose = true } end
  end
end

local function whole(v) return type(v) == 'number' and v == math.floor(v) end

-- Cells for every thing in a car that has none, or none that are there (another boot, an older save): true when one
-- changed. One with no room left stays without: it is in the car all the same, and can be taken out.
function M.settle(car, comps)
  local byId, changed = {}, false
  for _, c in ipairs(comps) do byId[c.id] = c end
  local kept = { things = {} }
  for _, t in ipairs(car.things) do
    local s = t.slot
    if s ~= nil then
      local c = type(s) == 'table' and byId[s.c]
      local w, h = M.cells(t)
      if c and s.loose == true then kept.things[#kept.things + 1] = t      -- (squeezed in: below)
      elseif c and whole(s.x) and whole(s.y) and free(kept, c, s.x, s.y, w, h) then kept.things[#kept.things + 1] = t
      else t.slot, t.at, changed = nil, nil, true end
    end
  end
  for _, t in ipairs(car.things) do
    if not t.slot then
      t.slot = M.find(car, comps, t) or M.squeeze(car, comps, t)
      changed = changed or t.slot ~= nil
    elseif t.slot.loose then                             -- (something came out: it has cells of its own again)
      local s = M.find(car, comps, t, { c = t.slot.c })
      if s then t.slot, changed = s, true end
    end
  end
  return changed
end

-- How full a car is, 0 .. 1: of its cells.
function M.full(car, comps)
  local n, all = 0, 0
  for _, c in ipairs(comps) do all = all + c.cols * c.rows end
  for _, t in ipairs(car and car.things or {}) do
    local w, h = M.cells(t)
    n = n + w * h
  end
  return math.min(1, n / math.max(1, all))
end

-- The zones of the compartment a thing is in (places.arrange's), or nil: in none.
function M.zonesOf(comps, t)
  for _, c in ipairs(comps) do if t.slot and t.slot.c == c.id then return c.zones end end
end

return M
