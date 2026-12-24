-- What you carry in your backpack that isn't tackle: fish, the cooler and the other containers (a number key, or E, with
-- one in your hands; dragged there in the inventory). Rods, baits, camp gear and ice are the profile's own counts; a
-- fish or a container is an entry of p.pack = { { id, t } ... } (t: a thing, as stow.lua has them; id: a container's
-- kind, a fish's own name). The hotbar points at any of them ({ kind = 'packed', id }), so a slot emptied loses nothing.
-- You carry so many kg, and a fish goes on spoiling in there. Pure (tests/test_pockets.lua); bag.lua and core.lua do
-- the hands and the screen.
local M = {}
local freshness = require('beamngFishing/freshness')
local containers = require('beamngFishing/containers')

M.CARRY_KG = 60             -- kg: what you carry on you (tackle too) and don't feel; more slows you ...
M.MOST_KG = 130             -- ... down to SLOWEST at this, and more doesn't go on your back
M.SLOWEST = 0.35            -- of your pace
M.ARMS_KG = 25              -- kg in your hands you don't feel; more slows you by ARMS_K a kilo ...
M.ARMS_K = 0.01
M.ARMS_MIN = 0.28           -- ... down to this (an engine, dragged)

-- What's left of your pace with so many kg on you, and with so many in your hands.
function M.pace(kg)
  return 1 - (1 - M.SLOWEST) * math.max(0, math.min(1, ((tonumber(kg) or 0) - M.CARRY_KG) / (M.MOST_KG - M.CARRY_KG)))
end
function M.arms(kg) return math.max(M.ARMS_MIN, 1 - M.ARMS_K * math.max(0, (tonumber(kg) or 0) - M.ARMS_KG)) end

-- Do kg more go on your back, with all kg there? nil, or why not (a kilo always does).
function M.full(all, kg)
  if all + kg > M.MOST_KG + 1e-6 and kg > 1 then return string.format('Your back takes no more: %d of %d kg', math.floor(all + 0.5), M.MOST_KG) end
end

local function profile() return require('beamngFishing/profile') end

-- An entry and its place in the list, or nil.
function M.get(p, id)
  for i, e in ipairs(p.pack or {}) do if e.id == id then return e, i end end
end

local function camp() return require('beamngFishing/camp') end
local function keeps(t) return t.kind == 'gear' and camp().keeps(t.rec) end

-- kg of a fish or a container (with what's in it), or of a thing with a state of its own (camp.keeps).
function M.mass(p, t)
  if t.kind == 'fish' then return tonumber(t.c and t.c.kg) or 0.5 end
  if t.kind == 'gear' then return tonumber(t.rec.kg) or (camp().gear(t.rec.id) or {}).mass or 1 end
  return containers.isBox(t.kind) and profile().boxMass(p, t.kind) or 0
end

function M.load(p)
  local kg = 0
  for _, e in ipairs(p.pack or {}) do kg = kg + M.mass(p, e.t) end
  return kg
end

-- A thing into the backpack, on slot n of the hotbar (nil: the first empty one, if there is one): its id, and the slot
-- it's on or nil; or false and why. other: kg of the tackle you have on you.
function M.put(p, n, thing, other)
  if thing.kind ~= 'fish' and not containers.isBox(thing.kind) and not keeps(thing) then return false, 'It does not go in there' end
  if keeps(thing) and thing.rec.big then return false, 'Too big for your backpack' end
  if containers.isBox(thing.kind) and M.get(p, thing.kind) then return false, 'It is in your backpack already' end
  local kg = M.load(p) + (tonumber(other) or 0)
  local no = M.full(kg, M.mass(p, thing))
  if no then return false, no end
  local id = thing.kind
  if thing.kind == 'fish' or thing.kind == 'gear' then
    p.packSeq = (tonumber(p.packSeq) or 0) + 1
    id = (thing.kind == 'fish' and 'f' or 'k') .. p.packSeq
    if thing.rec then
      thing.rec.lit = nil
      require('beamngFishing/stow').unlist(p, thing.rec)           -- (it lies in the world no more)
    end
  end
  p.pack = type(p.pack) == 'table' and p.pack or {}
  p.pack[#p.pack + 1] = { id = id, t = thing }
  local P = profile()
  P.syncHotbar(p)                                      -- (new in the bag: the first empty slot)
  if tonumber(n) then P.setSlot(p, n, 'packed', id) end
  return id, P.slotOf(p, 'packed', id)
end

-- A thing with a state of its own, back from where it lay (profile.take, the end of a game): into the backpack whatever it weighs.
function M.keep(p, rec)
  p.packSeq = (tonumber(p.packSeq) or 0) + 1
  p.pack = type(p.pack) == 'table' and p.pack or {}
  p.pack[#p.pack + 1] = { id = 'k' .. p.packSeq, t = { kind = 'gear', rec = rec } }
end

-- One out of the backpack (and off the hotbar): the thing, or nil. (One with a state of its own lies in the world from now on: p.dropped)
function M.take(p, id)
  local e, i = M.get(p, id)
  if not e then return nil end
  table.remove(p.pack, i)
  if e.t.kind == 'gear' then
    p.dropSeq = (tonumber(p.dropSeq) or 0) + 1
    e.t.rec.key = p.dropSeq
    p.dropped[#p.dropped + 1] = e.t.rec
  end
  profile().syncHotbar(p)
  return e.t
end

-- The fish in it: its entries.
function M.fish(p)
  local out = {}
  for _, e in ipairs(p.pack or {}) do if e.t.kind == 'fish' then out[#out + 1] = e end end
  return out
end

-- The containers you own that are nowhere (kinds; out(kind): it's in the world or in a car) are in the backpack: the
-- first cooler, one bought, one that lay about when the game ended. One too heavy to lift isn't. True if any went in.
function M.gather(p, out)
  local any = false
  for _, kind in ipairs(containers.KINDS) do
    if profile().owns(p, kind) and not M.get(p, kind) and not out(kind)
      and containers.liftable(profile().boxMass(p, kind)) and kind ~= 'freezer' then
      p.pack = type(p.pack) == 'table' and p.pack or {}
      p.pack[#p.pack + 1] = { id = kind, t = { kind = kind } }
      any = true
    end
  end
  return any
end

-- dt s pass at air (deg C). True when there was a fish.
function M.age(p, dt, air)
  local list = M.fish(p)
  for _, e in ipairs(list) do freshness.age(e.t.c, dt, air) end
  return #list > 0
end

-- p.pack repaired: fish, and containers that are yours, each in one place only (not in a car as well).
function M.normalize(p)
  local out, seen = {}, {}
  for _, e in ipairs(type(p.pack) == 'table' and p.pack or {}) do
    local t = type(e) == 'table' and e.t
    if type(t) == 'table' and type(e.id) == 'string' and not seen[e.id] then
      if t.kind == 'fish' then
        if type(t.c) == 'table' and type(t.c.id) == 'string' then
          freshness.normalize(t.c)
          out[#out + 1] = { id = e.id, t = t }
        end
      elseif containers.isBox(t.kind) and e.id == t.kind and profile().owns(p, t.kind)
        and not require('beamngFishing/stow').find(p, t.kind) then
        out[#out + 1] = { id = e.id, t = { kind = t.kind } }
      elseif keeps(t) then
        out[#out + 1] = { id = e.id, t = { kind = 'gear', rec = t.rec } }
      end
      seen[e.id] = true
    end
  end
  p.pack = out
  return p
end

return M
