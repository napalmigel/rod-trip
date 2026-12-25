-- Handing things over and sharing a camp on a server (pure rules; sharing.lua does it in the game, wire.lua is the rest of what
-- anglers tell each other): what can go from hand to hand, what others may take of what you put down, a thing written as it's
-- sent, and what is believed of one that comes in: a fish weighs what its species can and is worth what that makes, a piece of
-- gear is one there is. As in Sea of Thieves and Valheim a thing is one physical object with one owner: it's in your game until
-- the other's says that it has it, and only then goes from yours. So none is lost on the way and none is there twice.
local gear = require('beamngFishing/gear')
local species = require('beamngFishing/species')
local containers = require('beamngFishing/containers')
local freshness = require('beamngFishing/freshness')
local camp = require('beamngFishing/camp')
local M = {}

-- What others may do with what you put down (the player's setting): nothing but take what you hand them; pick up fish and
-- firewood, use your fire, your chair, your lantern, put fish in your cooler; or pick up your gear as well.
M.LEVELS = { 'nothing', 'fish and camp', 'everything' }
M.DEFAULT = 'fish and camp'
M.PACK_MAX = 200            -- baits in a pack: more isn't one
M.TEXT_MAX = 80             -- letters of a place's or a player's name
M.KG_SLACK = 1.02           -- x a species' heaviest: rounding, no more

local function int(v) return math.floor(v + 0.5) end
local function num(v, lo, hi)
  if type(v) ~= 'number' or v ~= v or v < lo or v > hi then return nil end
  return v
end
local function text(v)
  if type(v) ~= 'string' then return nil end
  v = v:gsub('[%c<>]', ''):sub(1, M.TEXT_MAX)
  return v ~= '' and v or nil
end

function M.level(v)
  for _, l in ipairs(M.LEVELS) do if l == v then return l end end
  return M.DEFAULT
end

-- Can it go from hand to hand? (Not a container: it's one a player, with all that's in it. Not what burns or stands pitched.)
function M.handable(kind, d)
  d = d or {}
  if containers.isBox(kind) or kind == 'tentup' then return false end
  if kind == 'fire' then return not (d.lit or d.grill) end
  return true
end

-- May others pick it up where it lies? tied: it lies in a car or a boat, which is not lying about.
function M.open(level, kind, d, tied)
  if level == 'nothing' or not M.handable(kind, d) then return false end
  return level == 'everything' or (not tied and (kind == 'fish' or kind == 'wood'))
end

-- May others use it (sit in it, cook on it, put a fish in it)?
function M.shared(level) return level ~= 'nothing' end

------------------------------------------------------------------------------------------
-- a thing as it's sent

-- What else there is to say of a thing of the road's (what's in a can, a battery's charge; which part of which car, as worn as it is): all of its record but what only one game needs.
local OWN = { kind = true, id = true, key = true, find = true, tid = true, set = true, mark = true, own = true, count = true, minnows = true, lit = true, by = true }
local function more(d)
  local out = {}
  for k, v in pairs(d) do if not OWN[k] and type(v) ~= 'function' and type(v) ~= 'userdata' then out[k] = v end end
  if not next(out) then return nil end
  return require('beamngFishing/trip/commons').slim(out, function(t) return #jsonEncode(t) end)
end

-- kind, d: items.lua's; by: whose catch it is, if the record doesn't say. nil: not to be sent.
function M.write(kind, d, by)
  if not M.handable(kind, d) then return nil end
  if kind == 'fish' then
    local t = { k = 'fish', i = d.id, g = int((d.kg or 0.5) * 1000), o = d.gold and 1 or nil, a = int(d.alive or 0), f = int((d.fresh or 1) * 1000),
      t = tonumber(d.time), w = d.water, p = text(d.place), l = d.level, b = text(d.by) or text(by) }
    local at = type(d.at) == 'table' and d.at
    if at and tonumber(at.lat) and tonumber(at.lon) then t.e = { int(at.lat * 1e5), int(at.lon * 1e5) }
    elseif at and tonumber(at.x) and tonumber(at.y) then t.m = { int(at.x), int(at.y) } end
    return t
  end
  if kind == 'rod' then return { k = 'rod', i = d.id, r = d.reel or (gear.rod(d.id) or {}).comes } end
  if kind == 'reel' then return { k = 'reel', i = d.id } end
  if kind == 'pack' then return { k = 'bait', i = d.id, n = int(d.count or 1) } end
  if kind == 'ice' then return { k = 'ice', i = 'ice' } end
  if camp.gear(kind) then
    return { k = 'camp', i = kind, x = kind ~= 'fire' and kind ~= 'trap' and more(d) or nil, n = kind == 'trap' and int(tonumber(d.minnows) or 0) or nil,
      u = kind == 'fire' and tonumber(d.fuel) and int(d.fuel) or nil, o = kind == 'lantern' and d.lit and 1 or nil }
  end
end

local WATERS = { sea = true, lake = true, river = true }

-- What came in: 'fish' and a catch's record, or 'gear' and { kind, id, count, reel, minnows, fuel, lit } to make a record of
-- yours of; nil: nothing we know.
function M.read(t)
  if type(t) ~= 'table' or type(t.i) ~= 'string' then return nil end
  if t.k == 'fish' then
    local s = species.byId[t.i]
    local kg = num(t.g, 1, 1e6)
    if not (s and kg) then return nil end
    kg = kg / 1000
    if kg > s.kg[3] * M.KG_SLACK or kg < s.kg[1] / M.KG_SLACK then return nil end
    local junk, gold = s.junk == true, t.o == 1 and not s.junk
    local c = { id = s.id, name = s.name, kg = kg, gold = gold, junk = junk, trophy = species.isTrophy(s, kg),
      value = species.value(s, kg, gold), tier = species.tier(s), len = species.lengthOf(s, kg), time = num(t.t, 0, 1e11),
      water = WATERS[t.w] and t.w or nil, place = text(t.p), level = text(t.l), by = text(t.b) }
    c.alive = junk and 0 or math.min(freshness.lifetime(kg), num(t.a, 0, 1e6) or 0)
    c.fresh = math.min(1, (num(t.f, 0, 1000) or 1000) / 1000)
    local e, m = type(t.e) == 'table' and t.e, type(t.m) == 'table' and t.m
    if e and num(e[1], -9e6, 9e6) and num(e[2], -1.8e7, 1.8e7) then
      c.at = { lat = e[1] / 1e5, lon = e[2] / 1e5 }
      c.lat, c.lon = c.at.lat, c.at.lon
    elseif m and num(m[1], -1e6, 1e6) and num(m[2], -1e6, 1e6) then
      c.at = { x = m[1], y = m[2] }
      c.x, c.y = m[1], m[2]
    end
    return 'fish', c
  end
  if t.k == 'rod' then
    local rod, reel = gear.rod(t.i), gear.reel(t.r)
    return rod and reel and 'gear' or nil, rod and reel and { kind = 'rod', id = rod.id, reel = reel.id } or nil
  elseif t.k == 'reel' then
    if gear.reel(t.i) then return 'gear', { kind = 'reel', id = t.i } end
  elseif t.k == 'bait' then
    local n = num(t.n, 1, M.PACK_MAX)
    if gear.bait(t.i) and t.i ~= 'none' and n then return 'gear', { kind = 'bait', id = t.i, count = int(n) } end
  elseif t.k == 'ice' then
    return 'gear', { kind = 'ice', id = 'ice', count = 1 }
  elseif t.k == 'camp' and camp.gear(t.i) and t.i ~= 'tentup' then
    local fuel = t.i == 'fire' and num(t.u, 1, 3600) or nil
    return 'gear', { kind = 'camp', id = t.i, minnows = t.i == 'trap' and int(num(t.n, 0, 50) or 0) or nil, fuel = fuel,
      lit = t.i == 'lantern' and t.o == 1 or nil, more = type(t.x) == 'table' and t.x or nil }
  end
end

------------------------------------------------------------------------------------------
-- why not: told in a word, said here (a text of somebody else's is never shown)

M.WHY = {
  busy = '%s: hands full', has = '%s has one already', enough = 'Too many items there already', far = '%s is too far away',
  gone = 'Not there any more', private = "Belongs to %s: they can hand it to you", held = '%s is holding it',
  full = 'No room', big = 'Too big', noice = "Can't hold ice", junk = 'Only for fish and ice',
  taken = 'Already a fish on the fire', cold = 'Fire too low: add wood', wood = 'No room for more wood', raw = 'Not done yet',
  used = 'Seat taken', quiet = 'No answer from %s', left = '%s has left' }
function M.why(code, name)
  local f = M.WHY[code] or "Didn't work"
  return (f:gsub('%%s', function() return name end))
end

return M
