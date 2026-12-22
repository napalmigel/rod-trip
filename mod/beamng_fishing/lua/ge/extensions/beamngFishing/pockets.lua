-- What you carry in your backpack that isn't tackle: fish, the cooler and the other containers (a number key, or E, with
-- one in your hands; dragged there in the inventory). Rods, baits, camp gear and ice are the profile's own counts; a
-- fish or a container is an entry of p.pack = { { id, t } ... } (t: a thing, as stow.lua has them; id: a container's
-- kind, a fish's own name). The hotbar points at any of them ({ kind = 'packed', id }), so a slot emptied loses nothing.
-- You carry so many kg, and a fish goes on spoiling in there. Pure (tests/test_pockets.lua); bag.lua and core.lua do
-- the hands and the screen.
local M = {}
local freshness = require('beamngFishing/freshness')
local containers = require('beamngFishing/containers')

M.CARRY_KG = 60             -- kg: all you carry on you, tackle too; more and nothing else goes in

local function profile() return require('beamngFishing/profile') end

-- An entry and its place in the list, or nil.
function M.get(p, id)
  for i, e in ipairs(p.pack or {}) do if e.id == id then return e, i end end
end

-- kg of a fish or a container (with what's in it).
function M.mass(p, t)
  if t.kind == 'fish' then return tonumber(t.c and t.c.kg) or 0.5 end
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
  if thing.kind ~= 'fish' and not containers.isBox(thing.kind) then return false, 'It does not go in there' end
  if containers.isBox(thing.kind) and M.get(p, thing.kind) then return false, 'It is in your backpack already' end
  local kg = M.load(p) + (tonumber(other) or 0)
  if kg + M.mass(p, thing) > M.CARRY_KG + 1e-6 then
    return false, string.format('Too heavy: you carry %d of %d kg', math.floor(kg + 0.5), M.CARRY_KG)
  end
  local id = thing.kind
  if thing.kind == 'fish' then
    p.packSeq = (tonumber(p.packSeq) or 0) + 1
    id = 'f' .. p.packSeq
  end
  p.pack = type(p.pack) == 'table' and p.pack or {}
  p.pack[#p.pack + 1] = { id = id, t = thing }
  local P = profile()
  P.syncHotbar(p)                                      -- (new in the bag: the first empty slot)
  if tonumber(n) then P.setSlot(p, n, 'packed', id) end
  return id, P.slotOf(p, 'packed', id)
end

-- One out of the backpack (and off the hotbar): the thing, or nil.
function M.take(p, id)
  local e, i = M.get(p, id)
  if not e then return nil end
  table.remove(p.pack, i)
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
      end
      seen[e.id] = true
    end
  end
  p.pack = out
  return p
end

return M
