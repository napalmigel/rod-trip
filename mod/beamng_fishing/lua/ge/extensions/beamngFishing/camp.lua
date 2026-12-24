-- Camp gear: a bank stick with a bite bell (the rod rests in it, hands free), a storm lantern (real light at night), a
-- minnow trap (live bait: forage.lua fills it), an inflatable boat in its bag (boat.lua) and the debender (bodywork.lua). What each is and costs, owning it (profile.camp: how many are in the
-- bag; one set down in the world is on profile.dropped, kind 'camp', as dropped rods are), and the rules of the rod in
-- its rest and of the lantern's light. Pure: vector maths on the game's vec3 (and the tests' stand-in); core.lua,
-- items.lua and lanterns.lua do the rest (tests/test_camp.lua).
local M = {}

-- mass: the item's (kg; tools/assets/build_props.py builds the same parts, bfish_<id>)
M.GEAR = {
  { id = 'rest', name = 'Bank stick', price = 25, mass = 0.35,
    desc = 'Push it into the bank and set your rod in it: hands free, and the bell on the tip rings at a bite.' },
  { id = 'lantern', name = 'Storm lantern', price = 40, mass = 1.1,
    desc = 'A paraffin lantern. Light it at dusk and set it down by the water.' },
  { id = 'trap', name = 'Minnow trap', price = 20, mass = 0.9,
    desc = 'Throw it in on its cord and small fish swim in. Pull it out and take them for live bait.' },
  { id = 'boat', name = 'Inflatable boat', price = 420, mass = 28,
    desc = 'A 3.2 m dinghy and its outboard in a bag. Carry it to the water, inflate it, and the whole lake is yours.' },
  { id = 'chair', name = 'Folding chair', price = 35, mass = 2.6,
    desc = 'Set it down by the water and sit. Someone sitting still scares fewer fish: they bite sooner.' },
  { id = 'fire', name = 'Fire bowl', price = 60, mass = 7.0,
    desc = 'A steel bowl with a grate. Put firewood in, light it, and lay a fish on. Warm fingers feel a bite sooner.' },
  { id = 'wood', name = 'Firewood', price = 6, mass = 3.0,
    desc = 'A bundle of split logs: seven minutes of fire. It burns faster in the rain.' },
  { id = 'tent', name = 'Ridge tent', price = 140, mass = 4.5,
    desc = 'Canvas, two poles and a sleeping bag. Pitch it, sleep till dawn or dusk. Rested, you tire a fish out sooner.' },
  { id = 'debender', name = 'Debender', price = 90, mass = 2.4,
    desc = 'An air hammer for a bent car: it pulls the metal back, a few creases aside. Runs on beer, likes a cigar, laughs at its work.' },
  { id = 'beer', name = 'Bottle of beer', price = 4, mass = 0.6,
    desc = 'Not for you: for the debender. A bottle is half a minute of hammering.' },
  { id = 'cigar', name = 'Cigar', price = 6, mass = 0.05,
    desc = 'Light it in the debender and it hits half as hard again, for three bottles or so.' },
}
local tripgear = require('beamngFishing/tripgear')      -- (trip mode's own things: a line each there)
for _, g in ipairs(tripgear.LIST) do M.GEAR[#M.GEAR + 1] = g end
local byId = {}
for _, g in ipairs(M.GEAR) do byId[g.id] = g end
-- Is it in the shop's list? (tripOn: a trip is on. Trip mode's things are sold in a trip only.)
function M.sold(g, tripOn) return (g.price or 0) > 0 and g.shop ~= false and (not g.trip or tripOn == true) end
byId.tentup = { id = 'tentup', name = 'Tent', price = 0, mass = 4.6 }   -- (the tent pitched: not for sale, packed it's the tent)
function M.gear(id) return byId[id] end
-- Has a dropped record a state of its own (tripgear.lua's `keeps`: a can with something in it, a part off a car)? Such a thing is one of
-- its own in the backpack too (pockets.lua), not one of so many.
function M.keeps(rec)
  local g = type(rec) == 'table' and rec.kind == 'camp' and byId[rec.id]
  return g and g.keeps ~= nil and g.keeps ~= false
end

-- the rod in its rest
M.REST_LEASH_M = 30         -- m: walk farther from the rod in its rest and the line comes in (the rod stays there)
M.REST_WINDOW_X = 2.0       -- the strike window with the rod in a rest, times the difficulty's: time to get to it
M.REST_NIBBLES = 1          -- at least this many nibbles (a ting of the bell) before a bite: the warning to come
M.REST_NIBBLE_WAIT = { 1.5, 3.5 }   -- s from a nibble to what comes next, rod in the rest (in hand: 0.6 .. 2)
M.REST_PITCH = 0.5          -- rad the rod points up from the level in its rest
M.FORK_DROP = 0.03          -- m under the stick's top where the rod lies in the fork
M.BELL_EVERY_S = 0.32       -- s between the bell's rings while a fish has the bait
M.BELL_FAR_M = 45           -- m: the bell this far away is as quiet as it gets (BELL_MIN of full)
M.BELL_MIN = 0.25

-- the lantern
M.LANTERN_LM = 700          -- lm: a paraffin storm lantern's flame (the game's own lights: 50 .. 7000)
M.LANTERN_RADIUS_M = 10     -- m the light reaches
M.LANTERN_FULL_M = 2.5      -- m round it that are as light as it makes them (lights.lua: 1)
M.LANTERN_COLOR = { 1.0, 0.66, 0.34 }    -- warm, a flame's
M.FLICKER = 0.08            -- the flame's flicker: up to this share of its light, a few times a second

-- Everything in the bag: profile.camp = { id -> how many } (0 or more, known ids only).
function M.normalize(p)
  local out = {}
  for _, g in ipairs(M.GEAR) do
    local n = type(p.camp) == 'table' and tonumber(p.camp[g.id]) or 0
    out[g.id] = math.max(0, math.floor(n or 0))
  end
  p.camp = out
  return p
end

function M.count(p, id) return type(p.camp) == 'table' and tonumber(p.camp[id]) or 0 end

-- How many of it lie in the world (set down, not taken back yet).
function M.lying(p, id)
  local n = 0
  for _, rec in ipairs(p.dropped or {}) do
    if rec.kind == 'camp' and rec.id == id then n = n + 1 end
  end
  return n
end

local function record(p, id)
  return require('beamngFishing/profile').record(p, 'camp', id)
end

-- Buy one: into the bag, or (toWorld: on foot) set down in the world (its record, to spawn). Returns true (and the
-- record), or false and why.
function M.buy(p, id, toWorld)
  local g = byId[id]
  if not g then return false, 'Not for sale' end
  if (tonumber(p.money) or 0) < g.price then return false, 'Not enough money' end
  M.normalize(p)
  p.money = p.money - g.price
  if toWorld then return true, record(p, id) end
  p.camp[id] = p.camp[id] + 1
  return true
end

-- One out of the bag to be set down in the world: its record, or nil and why.
function M.setDown(p, id)
  if not byId[id] then return nil, 'No such thing' end
  M.normalize(p)
  if p.camp[id] <= 0 then return nil, 'None in your bag' end
  p.camp[id] = p.camp[id] - 1
  return record(p, id)
end

-- The time to strike a bite (s): the difficulty's, longer with the rod in a rest.
function M.strikeWindow(base, rested)
  return base * (rested and M.REST_WINDOW_X or 1)
end

-- How loud the bell is from dist m away (0..1).
function M.bellVolume(dist)
  local u = math.max(0, math.min(1, (tonumber(dist) or 0) / M.BELL_FAR_M))
  return 1 - (1 - M.BELL_MIN) * u
end

local function flat(v)
  local f = vec3(v.x, v.y, 0)
  return f:length() > 1e-4 and f:normalized() or nil
end

-- The rod in its rest: a frame to pose it from (rig.pose's camera: { pos, fwd, up, right }) and the fork it lies in.
-- top: the stick's top (world), up: its up (unit), toFloat: the way to the float (nil: the line is in), facing: the
-- stick's own forward (where the rod points with the line in).
function M.restFrame(top, up, toFloat, facing)
  local fork = top - up * M.FORK_DROP
  local fwd = (toFloat and flat(toFloat)) or (facing and flat(facing)) or vec3(0, 1, 0)
  local z = vec3(0, 0, 1)
  return { pos = fork, fwd = fwd, up = z, right = fwd:cross(z):normalized() }, fork
end

-- How light a lit lantern makes a place dist m from it (0..1): all of it close by, falling to nothing at its reach.
function M.lanternLight(dist)
  dist = tonumber(dist) or math.huge
  if dist <= M.LANTERN_FULL_M then return 1 end
  if dist >= M.LANTERN_RADIUS_M then return 0 end
  local u = (M.LANTERN_RADIUS_M - dist) / (M.LANTERN_RADIUS_M - M.LANTERN_FULL_M)
  return u * u
end

-- The flame's flicker at t s: a share of its light (1 - FLICKER .. 1), never quite steady.
function M.flicker(t)
  local w = 0.5 * math.sin(t * 7.3) + 0.3 * math.sin(t * 13.1 + 1.7) + 0.2 * math.sin(t * 23.9 + 0.4)
  return 1 - M.FLICKER * (0.5 + 0.5 * w)
end

return M
