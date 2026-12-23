-- The tackle tray in your bucket or cooler: small things (bait packs, a reel, a lantern, a rod rest) in cells of their own over
-- the fish, so one container that takes 2 x 2 cells in a car (grids.lua) carries what would fill twelve and more. The
-- tray goes where the container goes, and you reach into it when you reach the container (bag.lua).
-- The state is the profile's p.tray = { things = { stow.lua's gear things, each with its cells t.slot and its kg } }.
-- Pure (tests/test_tray.lua).
local M = {}
local grids = require('beamngFishing/grids')
local stow = require('beamngFishing/stow')
local gear = require('beamngFishing/gear')
local camp = require('beamngFishing/camp')

M.COLS = { 6, 7, 8 }        -- cells across, by the cooler's level: the bucket, the cool box, the big cooler
M.ROWS = 2                  -- cells high
M.SMALL = 2                 -- cells: nothing bigger goes in a tray

function M.comps(p)
  return { { id = 'tray', name = 'Tackle tray', cols = M.COLS[p.coolerLevel] or M.COLS[#M.COLS], rows = M.ROWS, zones = {} } }
end

function M.things(p) return type(p.tray) == 'table' and p.tray.things or {} end

-- Is it a thing for the tray?
function M.takes(t)
  local r = t.kind == 'gear' and t.rec
  if not (r and (r.kind == 'bait' or r.kind == 'camp' or r.kind == 'reel')) then return false end
  local w, h = grids.cells(t)
  return w * h <= M.SMALL
end

-- kg of it all.
function M.kg(p)
  local kg = 0
  for _, t in ipairs(M.things(p)) do kg = kg + (tonumber(t.kg) or 0.2) end
  return kg
end

-- A thing (kg heavy) into the tray, at want ({ c, x, y }) or anywhere: true, or false and why.
function M.put(p, t, kg, want)
  if not M.takes(t) then return false, 'only small tackle goes in the tray' end
  p.tray = type(p.tray) == 'table' and p.tray or { things = {} }
  for _, o in ipairs(t.rec.kind == 'bait' and p.tray.things or {}) do
    if o.rec.kind == 'bait' and o.rec.id == t.rec.id then
      o.rec.count = (tonumber(o.rec.count) or 0) + (tonumber(t.rec.count) or 0)
      stow.unlist(p, t.rec)
      return true
    end
  end
  local slot = grids.find(p.tray, M.comps(p), t, want and want.x and { c = 'tray', x = want.x, y = want.y } or nil)
  if not slot then return false, 'the tackle tray is full' end
  stow.unlist(p, t.rec)
  t.slot, t.kg, t.rec.lit = slot, kg, nil
  p.tray.things[#p.tray.things + 1] = t
  return true
end

-- The i-th thing out: it, on p.dropped again as stow.take has it, or nil.
function M.take(p, i)
  local t = table.remove(M.things(p), tonumber(i) or 0)
  if not t then return nil end
  t.slot = nil
  p.dropSeq = (tonumber(p.dropSeq) or 0) + 1
  t.rec.key = p.dropSeq
  p.dropped[#p.dropped + 1] = t.rec
  return t
end

-- The i-th thing to other cells: true, or false and why.
function M.shift(p, i, want)
  local t = M.things(p)[tonumber(i) or 0]
  local slot = t and grids.find(p.tray, M.comps(p), t, { c = 'tray', x = want.x, y = want.y })
  if not slot then return false, 'It is not there any more' end
  t.slot = slot
  return true
end

-- p.tray repaired: known small things only, each in cells of its own.
function M.normalize(p)
  local out = { things = {} }
  for _, t in ipairs(type(M.things(p)) == 'table' and M.things(p) or {}) do
    local r = type(t) == 'table' and t.kind == 'gear' and type(t.rec) == 'table' and t.rec
    if r and ((r.kind == 'bait' and gear.bait(r.id)) or (r.kind == 'reel' and gear.reel(r.id)) or (r.kind == 'camp' and camp.gear(r.id))) and M.takes(t) then
      out.things[#out.things + 1] = t
    end
  end
  p.tray = out
  grids.settle(out, M.comps(p))
  return p
end

return M
