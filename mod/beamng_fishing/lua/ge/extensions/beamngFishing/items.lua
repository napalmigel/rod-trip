-- The physical items: fish on the bank, the cooler and the other containers (keepnet, livewell, chest freezer), rods,
-- bait packs, bags of ice and camp gear (camp.lua: a bank stick, a lantern, a minnow trap) as things in the world
-- (vehicles/bfish_item, one part each; lua/vehicle/controller/bfishItem.lua is their own side). Spawning and
-- forgetting them, what the player looks at, carrying, dropping and throwing, a landed fish flopping back toward the
-- water (and getting away if it makes it), a fish or a bag of ice put on a container going into it, a container's
-- weight following what's in it, the keepnet staying where it was set in the water, camp gear standing up where it's
-- set down.
local gear = require('beamngFishing/gear')
local freshness = require('beamngFishing/freshness')
local containers = require('beamngFishing/containers')
local grip = require('beamngFishing/grip')

local M = {}

M.MODEL = 'bfish_item'
M.REACH = 2.6               -- m: how far away an item can be picked up
M.HOLD_DIST = 1.15          -- m in front of the eyes where a carried item floats (the wheel: HOLD_MIN .. HOLD_MAX)
M.HOLD_MIN, M.HOLD_MAX = 0.6, 2.0
M.WALKERS = { unicycle = true, bfish_boat = true }     -- what you are on foot, and in the boat: a carried thing moves with it
M.HOLD_CLEAR = 0.15         -- m a held item is kept above the ground (looking down, the point is in it)
M.FLOP_EVERY_S = 0.8        -- s between updates of a fish's flopping (its strength, the way to the water)
M.STUN_S = 2.5              -- s a fish lies still when set down or dropped, before it starts for the water
M.CAUGHT_S = 0.6            -- s a carried item can lag far behind the hands (caught on a boot's lip, a wall) before it's
                            -- simply put in them

M.COMES_S = 0.8             -- s a thing may take from your hands to its place in a car; then it's simply there
M.FALL_S = 4                -- s after it was let go: it may still be on its way into a car
M.SETTLE_S = 0.6            -- s an item lies still in a car before it's tied to its place there
M.TETHER_BREAK = 1.2        -- m from that place and the rope lets go (it fell out, the car drove off)
M.CAR_JUMP_M = 0.8          -- m a frame more than the car's speed explains: it was reset, recovered or teleported, not
                            -- driven there: what's tied in it goes along (less than TETHER_BREAK, or it'd be left behind)
M.THROWN_S = 0.6            -- s after a throw before the boat's deck can take a thing (thrown over the side, it goes over)
M.MOOR_DEPTH = 0.0          -- m under the surface a keepnet set in the water is held at (staked at the bank; it hangs
                            -- about 12 cm lower on its rope)
M.MOOR_BREAK = 3            -- m from there and it lets go (the world moved under it)
M.LIGHT_KG = 12             -- kg: heavier, a carried thing lags behind the hands (bfishItem.lua's LIGHT_KG), and is
                            -- put in them only when it's that much farther behind and longer
M.MASS_STEP = 0.1           -- kg: a container's weight is sent to its thing when it changed by more

-- default masses (kg) of the items that are not fish (tools/assets/build_props.py builds the same parts)
M.MASS = { cooler = 4.0, rod_starter = 0.25, rod_carbon = 0.16, rod_cat = 0.4, rod_deepsea = 0.55, rod_titan = 0.95,
  reel_penny = 0.24, reel_swift = 0.22, reel_ox = 0.7, reel_brass = 0.8, reel_titan = 2.1, pack_worm = 0.2, pack_bread = 0.4,
  pack_spinner = 0.1, pack_shrimp = 0.25, pack_sinker = 0.3, junk_boot = 0.7, junk_tyre = 9.0, freezer = 45,
  keepnet = 1.5, livewell = 18, ice = 2.5, pack_minnow = 0.6, rest = 0.35, lantern = 1.1, trap = 0.9, boat = 28,
  chair = 2.6, fire = 7.0, wood = 3.0, tent = 4.5, tentup = 4.6, debender = 2.4,
  beer = 0.6, cigar = 0.05 }
M.CAMP = { rest = true, lantern = true, trap = true, boat = true, chair = true, fire = true, wood = true, tent = true, tentup = true,
  debender = true, beer = true, cigar = true }
-- rough sizes (m) for picking an item out with the eyes' ray (a flopping fish: easy to grab)
M.RADIUS = { fish = 0.32, cooler = 0.4, rod = 0.25, reel = 0.15, pack = 0.15, junk = 0.3, freezer = 0.6, keepnet = 0.6,
  livewell = 0.45, ice = 0.16, rest = 0.16, lantern = 0.2, trap = 0.3, boat = 0.45, chair = 0.34, fire = 0.32,
  wood = 0.22, tent = 0.3, tentup = 0.75, debender = 0.24,
  beer = 0.13, cigar = 0.11 }
-- m a container is held farther out than the rest (its size)
M.HOLD_EXTRA = { cooler = 0.35, freezer = 0.75, livewell = 0.45, keepnet = 0.6, boat = 0.4, chair = 0.35, fire = 0.35,
  wood = 0.1, tent = 0.25 }
-- camp gear (camp.lua): tall things are looked at along their height, not only at their middle; a trap in the water
-- is reached on its cord from farther away (pulled in); what's set down on the ground stands up on it (pushed into the
-- soil: no fiddling it upright), and is knocked over by a hit faster than STAND_KNOCK
M.TALL = { rest = true, lantern = true, chair = true }
M.REACH_KIND = { trap = 6.0, tentup = 3.4, fire = 3.0 }
M.STANDS = { rest = true, lantern = true, chair = true, fire = true, tentup = true }
M.STAND_KNOCK = 3.0         -- m/s
M.STAND_GRACE_S = 1.2       -- s it takes to stand up (it swings up fast: no knock counted meanwhile)

for _, g in ipairs(require('beamngFishing/tripgear').LIST) do     -- (trip mode's)
  M.MASS[g.id], M.CAMP[g.id], M.RADIUS[g.id], M.HOLD_EXTRA[g.id] = g.mass, true, g.radius or 0.25, g.out
  M.TALL[g.id], M.STANDS[g.id], M.REACH_KIND[g.id] = g.tall, g.stands, g.reach
end

local list = {}             -- vehicle id -> { kind, part, data, born, ... }
local carried = nil         -- the id being carried
-- the carried item's pose: its model's x, y and z axes in the view's yawed frame ({ right, forward, up } parts), so it
-- turns with you as you look round (as held things do in Half-Life 2); and its distance
local hold = { axes = nil, dist = M.HOLD_DIST }
local work = nil             -- a tool at work (bodywork.lua): { pos, dir }: its middle there, its y axis that way
local probeWater = nil      -- (x, y) -> the water there or nil (core.lua's probe)
local onEvent = nil         -- fn(name, item, ...) back to core.lua: 'escaped', 'stored'
local onDeck = nil          -- (id, item, its frame) -> its tether on the boat's deck, or nil (outing.lua)
local NOT_CARS = { [M.MODEL] = true, unicycle = true, bfish_boat = true }

function M.setHooks(probe, event)
  probeWater, onEvent = probe, event
end

function M.setDeck(fn) onDeck = fn end

-- adopt(id, item, car, frame): a thing came to rest in a car: true: it's packed there now, gone from the world; 'body': it's in the car, and stays here to show it; else it's only
-- tied to its place. disown(id, item): one that's here to show it leaves the car by itself. uses(kind): one that can be used where it lies (outing.lua).
-- land(id, item, frame): asked every frame while it falls or flies: true, 'body' as above when it came into a car, before it hits anything in there.
local adopt, disown, usable, land = nil, nil, function() return false end, nil
function M.setCar(a, d, u, l) adopt, disown, usable, land = a, d, u or usable, l end
local function leaves(id, it) if it and it.inCar and disown then disown(id, it) end end

-- fn(from, to): is something between the eyes and a thing, so that it can't be had (sight.lua: a car's panels, in a trip)?
local veiled = nil
function M.setVeil(fn) veiled = fn end

local function obj(id) return be:getObjectByID(id) end

local function cmd(id, s)
  local o = obj(id)
  if o then o:queueLuaCommand(s) end
end

M.FISH_NODES = 20           -- a soft-body fish: five cross-sections of four (top, bottom, left, right), nose to tail

-- The item's centre and its axes (x, y, z: the model's, as long as the item). The engine numbers the nodes by name: a
-- box's corners c000 c001 c010 c011 c100 ...; a fish's sections fs0b fs0l fs0r fs0t fs1b ... (head .. tail; bottom,
-- left, right, top).
function M.frame(id)
  local o = obj(id)
  if not o then return nil end
  local base = o:getPosition()
  local n = o:getNodeCount()
  if n == M.FISH_NODES then
    local p, c = {}, vec3()
    for i = 0, n - 1 do
      p[i] = o:getNodePosition(i) + base
      c = c + p[i]
    end
    local function avg(...) local a = vec3() local k = 0 for _, i in ipairs({ ... }) do a = a + p[i] k = k + 1 end return a / k end
    local head, tail = avg(0, 1, 2, 3), avg(16, 17, 18, 19)
    return { centre = c / n, x = avg(5, 9, 13) - avg(6, 10, 14), y = head - tail, z = avg(7, 11, 15) - avg(4, 8, 12),
      head = head, mouth = head + (head - avg(4, 5, 6, 7)) * 0.12 }
  end
  -- a box: its corners c000, c<g>00 (x), c0<g>0 (y), c001 (z), by name order: 8 nodes (the corners) or a 3 x 3 x 2 grid
  local corner = ({ [8] = { 0, 4, 2, 1 }, [18] = { 0, 12, 4, 1 } })[n]
  if not corner then return { centre = base } end
  local p, c = {}, vec3()
  for i = 0, n - 1 do
    p[i] = o:getNodePosition(i) + base
    c = c + p[i]
  end
  local o0 = p[corner[1]]
  return { centre = c / n, x = p[corner[2]] - o0, y = p[corner[3]] - o0, z = p[corner[4]] - o0 }
end

-- A fish on the line: its head held at point (the hook), thrashing as hard as energy (0..1). It's left out of the
-- eyes' items and the flopping until let go (pickUp, or letGo).
function M.hang(id, point, energy)
  local it = list[id]
  if not it then return end
  it.hanging = true
  cmd(id, string.format("controller.getControllerSafe('bfishItem').hang(%.3f,%.3f,%.3f,%.2f)", point.x, point.y,
    point.z, energy or 0))
end

-- Off the line (or out of the hands): falls, and flops if it's a fish.
function M.letGo(id)
  local it = list[id]
  if not it then return end
  it.hanging = nil
  if carried == id then carried = nil end
  cmd(id, "controller.getControllerSafe('bfishItem').release(0,0,0)")
end

-- Where a fish's mouth is (the line's end), or nil.
function M.mouth(id)
  local f = M.frame(id)
  return f and (f.mouth or f.centre)
end

-- Can items be put in the world (the game's vehicles are there)?
function M.canSpawn()
  local cv = rawget(_G, 'core_vehicles')
  return cv ~= nil and cv.spawnNewVehicle ~= nil
end

-- pos lifted out of any car it is inside (a thing spawned inside a car is thrown out and can smash it): over the
-- car's box, to fall onto its roof or into its bed.
local function clearOfCars(pos)
  for i = 0, be:getObjectCount() - 1 do
    local o = be:getObject(i)
    local model = o and o:getJBeamFilename()
    if model and not NOT_CARS[model] and o.getSpawnWorldOOBB then
      local bb = o:getSpawnWorldOOBB()
      local d, h = pos - bb:getCenter(), bb:getHalfExtents()
      if math.abs(d:dot(bb:getAxis(0))) < h.x + 0.3 and math.abs(d:dot(bb:getAxis(1))) < h.y + 0.3
        and math.abs(d:dot(bb:getAxis(2))) < h.z + 0.3 then
        pos = vec3(pos.x, pos.y, bb:getCenter().z + h.z + 0.4)
      end
    end
  end
  return pos
end

-- What a dropped record (profile.lua's) is as an item: its kind.
function M.kindOf(rec)
  if rec.kind == 'rod' or rec.kind == 'reel' or rec.kind == 'ice' then return rec.kind end
  return rec.kind == 'camp' and rec.id or 'pack'
end

-- The reel on a rod's record: the one named in it, else the one it came with.
function M.reelOf(rec)
  return rec.reel or (gear.rod(rec.id) or gear.RODS[1]).comes
end

-- kg of a piece of gear (a dropped record, or { kind, id }): a rod with its reel.
function M.gearMass(rec)
  if rec.kind == 'camp' then return tonumber(rec.kg) or M.MASS[rec.id] or 0.2 end      -- (kg: a thing of its own weight)
  if rec.kind == 'ice' then return M.MASS.ice end
  if rec.kind == 'reel' then return M.MASS['reel_' .. rec.id] or 0.5 end
  if rec.kind == 'rod' then return (M.MASS['rod_' .. rec.id] or 0.4) + (M.MASS['reel_' .. M.reelOf(rec)] or 0.3) end
  return M.MASS['pack_' .. rec.id] or 0.2
end

-- Spawn an item: kind 'fish' (data: the catch: id, kg, len, gold, junk, name...), a container ('cooler', 'keepnet',
-- 'livewell', 'freezer'; data.mass: what it weighs with what's in it), 'rod' (data.id, data.reel: the reel on it), 'reel'
-- (data.id), 'pack' (data.id, data.count),
-- 'ice' (a bag: data.key, its p.dropped record). inCar: pos may be inside a car (put in its boot on purpose). Returns
-- its id.
function M.spawn(kind, data, pos, dir, inCar)
  local part, vars, on, look = nil, {}, nil, nil
  data = data or {}
  if kind == 'fish' then
    if data.junk then
      part = 'bfish_junk_' .. data.id
      vars['$mass'] = M.MASS['junk_' .. data.id] or 1
    else
      part = 'bfish_fish_' .. data.id .. (data.gold and '_gold' or '')
      vars['$len'] = data.len or 0.4
      vars['$mass'] = math.max(0.05, data.kg or 0.5)
    end
  elseif containers.isBox(kind) then
    part, vars['$mass'] = 'bfish_' .. kind, math.max(0.5, tonumber(data.mass) or M.MASS[kind] or 1)
  elseif kind == 'ice' then
    part, vars['$mass'] = 'bfish_ice', M.MASS.ice
  elseif kind == 'rod' then
    local reel = M.reelOf(data)
    part, vars['$mass'] = 'bfish_rod_' .. data.id, M.gearMass(data)
    on = 'bfish_on_' .. reel                           -- (its reel: a part on the rod's, build_props.py)
  elseif kind == 'reel' then
    part, vars['$mass'] = 'bfish_reel_' .. data.id, M.gearMass(data)
  elseif kind == 'pack' then
    part, vars['$mass'] = 'bfish_pack_' .. data.id, M.MASS['pack_' .. data.id] or 0.2
  elseif M.CAMP[kind] then
    part, vars['$mass'] = 'bfish_' .. kind, tonumber(data.kg) or M.MASS[kind]          -- (camp gear: data is its dropped record)
    if data.half then vars['$hx'], vars['$hy'], vars['$hz'] = data.half[1], data.half[2], data.half[3] end   -- (a part off a car: its box)
  else
    return nil
  end
  if not M.canSpawn() then return nil end
  if data.look then look = { model = data.model, look = data.look } end      -- (trip/cars.lua hangs the car's own meshes on it)
  local player = getPlayerVehicle(0)
  dir = dir or vec3(1, 0, 0)
  if not inCar then pos = clearOfCars(pos) end
  -- (the game tells of a new vehicle with a "switch to next vehicle" hint unless switching is blocked: blocked for
  -- the spawn, an item is no vehicle to switch to)
  local af = rawget(_G, 'core_input_actionFilter')
  if af then
    af.setGroup('beamngFishingSpawn', { 'switch_next_vehicle', 'switch_previous_vehicle' })
    af.addAction(0, 'beamngFishingSpawn', true)
  end
  -- safeSpawn off: the game would move an item that overlaps a car (one put in its boot) out beside it
  local ok, v = pcall(core_vehicles.spawnNewVehicle, M.MODEL, {
    config = { parts = { bfish_item_body = part, bfish_item_reel = on }, vars = vars, bfish = look, paints = look and data.paints },
    pos = pos, rot = quatFromDir(vec3(dir.x, dir.y, 0):normalized(), vec3(0, 0, 1)),
    autoEnterVehicle = false, cling = false, safeSpawn = false })
  if af then af.addAction(0, 'beamngFishingSpawn', false) end
  if not ok or not v then
    if log then log('W', 'beamngFishing', 'could not spawn ' .. tostring(part) .. ': ' .. tostring(v)) end
    return nil
  end
  if player and getPlayerVehicle(0) ~= player then be:enterVehicle(0, player) end   -- (stay on foot)
  v.playerUsable = false                  -- (not a vehicle to switch to or get into)
  if rawget(_G, 'gameplay_walk') and gameplay_walk.addVehicleToBlacklist then pcall(gameplay_walk.addVehicleToBlacklist, v:getId()) end
  local id = v:getId()
  local now = os.clockhp()
  list[id] = { kind = kind, part = part, data = data, born = now, flopAt = now + (kind == 'fish' and M.STUN_S or 0),
    mass = vars['$mass'], plant = M.STANDS[kind] }
  if kind == 'fish' then freshness.start(data) end
  return id
end

function M.remove(id)
  local o = obj(id)
  if o then o:delete() end
  list[id] = nil
  if carried == id then carried = nil end
end

-- An item sent off at this velocity (it was thrown out of something that moves).
function M.push(id, v)
  local o = obj(id)
  if o then o:applyClusterVelocityScaleAdd(o:getRefNodeId(), 0, v.x, v.y, v.z) end
end

-- A container's weight now (kg: empty, plus what's in it), sent to its thing (bfishItem.lua's setMass): it's heavier
-- in the hands and in a car.
function M.setMass(id, kg)
  local it = list[id]
  kg = tonumber(kg)
  if not (it and kg) or math.abs((it.mass or 0) - kg) < M.MASS_STEP then return end
  it.mass = kg
  cmd(id, string.format("controller.getControllerSafe('bfishItem').setMass(%.3f)", kg))
end

-- (how heavy it is to carry: 1 up to LIGHT_KG, then as many times heavier)
local function heft(it) return math.max(1, (it and it.mass or 1) / M.LIGHT_KG) end

function M.get(id) return list[id] end
function M.all() return list end
function M.carried() return carried end

-- Forget them (the level went: its vehicles with it).
function M.forget()
  list, carried = {}, nil
end

-- Delete the items in the world this session doesn't know (left by a Lua reload: their gear is back in the bag,
-- their fish gone). Returns how many.
function M.clearOrphans()
  if not (be and be.getObjectCount) then return 0 end
  local n = 0
  for i = be:getObjectCount() - 1, 0, -1 do
    local o = be:getObject(i)
    if o and o:getJBeamFilename() == M.MODEL and not list[o:getId()] then
      o:delete()
      n = n + 1
    end
  end
  return n
end

-- The point of a tall item nearest the view's ray (on its axis, from its foot to its top), as a vector from camPos.
local function nearestOnAxis(f, camPos, camFwd)
  local d = f.centre - camPos
  if not f.z then return d end
  local z = f.z * 0.5
  local best, bestOff = d, math.huge
  for k = -2, 2 do
    local q = d + z * (k / 2)
    local t = q:dot(camFwd)
    local off = (q - camFwd * t):length()
    if off < bestOff then best, bestOff = q, off end
  end
  return best
end

-- Do the eyes rest on a thing of this kind (d: from them to it): how far it is, or nil. (Another angler's too: company.lua.)
function M.eyesOn(kind, junk, d, camFwd)
  local t = d:dot(camFwd)
  if t <= 0.2 or t >= (M.REACH_KIND[kind] or M.REACH) then return nil end
  local r = M.RADIUS[junk and 'junk' or kind] or 0.25
  return (d - camFwd * t):length() < r + 0.08 * t and t or nil
end
M.nearestOnAxis = nearestOnAxis

-- The item the eyes rest on (nearest along the view within REACH and its size), and its distance; nil if none.
-- (it.lookPos, when set: where it is looked at instead, a trap's float on the water over it)
M.before = nil               -- set by setin.lua: before(camPos, camFwd) -> how far on something is in the way that is no item to look at, or nil
function M.lookAt(camPos, camFwd)
  if carried and work and work.low then return nil end   -- (a part at its place on a car: that is what you look at)
  local best, bestT = nil, nil
  local far = M.before and M.before(camPos, camFwd)
  for id, it in pairs(list) do
    if id ~= carried and not it.hanging and not it.seat and not (it.inCar and not usable(it.kind)) then      -- (what lies in a car is the car's: outing.lua)
      local f = M.frame(id)
      if f then
        local d = it.lookPos and (it.lookPos - camPos) or (M.TALL[it.kind] and nearestOnAxis(f, camPos, camFwd))
          or (f.centre - camPos)
        local t = M.eyesOn(it.kind, it.data.junk, d, camFwd)
        -- (asked only of what would be it: the ray costs something)
        if t and (not bestT or t < bestT) and not (far and t > far + 0.15) and not (veiled and veiled(camPos, camPos + d)) then best, bestT = id, t end
      end
    end
  end
  return best, bestT
end

-- The view's yawed frame: right, forward (level), up.
local function yawFrame(camFwd)
  local f = vec3(camFwd.x, camFwd.y, 0)
  f = f:length() > 1e-3 and f:normalized() or vec3(0, 1, 0)
  local up = vec3(0, 0, 1)
  return f:cross(up), f, up
end

local function toYaw(v, r, f, u) return vec3(v:dot(r), v:dot(f), v:dot(u)) end
local function fromYaw(c, r, f, u) return r * c.x + f * c.y + u * c.z end

-- Pick an item up. pose (optional): its model's axes { x, y, z } in the view's yawed frame (a fish off the hook: held
-- across the view); else as it lies now.
function M.pickUp(id, camFwd, pose)
  if not list[id] then return false end
  local inside = list[id].inCar ~= nil
  leaves(id, list[id])
  carried = id
  list[id].hanging = nil
  list[id].tether, list[id].still, list[id].moor, list[id].refusedBy = nil, nil, nil, nil
  list[id].standing, list[id].plant, list[id].lookPos, list[id].from = nil, nil, nil, nil
  list[id].seat, list[id].down, list[id].lower = nil, nil, nil
  M.air(id, M.AIR[list[id].kind] == true or inside)    -- (what lay in a car as a ghost is a thing again in your hands ...)
  list[id].coming = inside and not M.AIR[list[id].kind] or nil      -- (... once it's clear of the car)
  hold.dist = M.HOLD_DIST + (M.HOLD_EXTRA[list[id].kind] or 0)
  hold.axes = pose
  camFwd = camFwd or (core_camera and core_camera.getForward())
  if not pose and camFwd then
    local fr = M.frame(id)
    if fr and fr.x then
      local r, f, u = yawFrame(camFwd)
      hold.axes = { x = toYaw(fr.x:normalized(), r, f, u), y = toYaw(fr.y:normalized(), r, f, u),
        z = toYaw(fr.z:normalized(), r, f, u) }
    end
  end
  cmd(id, "controller.getControllerSafe('bfishItem').flop(0)")
  return true
end

local function rotAbout(v, axis, a)                 -- (axis: 'x' or 'z' of the yawed frame)
  local c, s = math.cos(a), math.sin(a)
  if axis == 'z' then return vec3(v.x * c - v.y * s, v.x * s + v.y * c, v.z) end
  return vec3(v.x, v.y * c - v.z * s, v.y * s + v.z * c)
end

-- What's in your hands came out of a car: it goes through its metal, and is a thing again when it's clear of it.
function M.comes(id)
  local it = list[id]
  if not it or it.air then return end
  it.coming = true
  M.air(id, true)
end

-- Turn the carried item: yaw (rad) about the up axis, pitch (rad) about the view's right (R + the mouse).
function M.turn(yaw, pitch)
  if not (carried and hold.axes) then return end
  for _, k in ipairs({ 'x', 'y', 'z' }) do
    hold.axes[k] = rotAbout(rotAbout(hold.axes[k], 'z', yaw), 'x', pitch)
  end
  -- (kept square: the errors of many small turns would skew it)
  local x = hold.axes.x:normalized()
  local z = x:cross(hold.axes.y):normalized()
  hold.axes = { x = x, y = z:cross(x), z = z }
end

-- Things that push nothing while you hold them, a car's parts: an engine swung about at the end of your arms threw cars. air(id, true): it's a ghost to the
-- physics (every other vehicle goes through it, you too; it looks as ever), false: a thing again. Let go of, it stays one till it's on the ground and
-- clear of everything (settle): never born inside something.
-- The tools too, while they're in your hands (hands.lua puts their kinds in here): an unbolter bumped into the car it worked on.
M.AIR = { part = true }
M.LAND_S = 1.6              -- s it may take to get to where it's put down
M.CLEAR_S = 0.25            -- s between two looks whether it's clear
function M.air(id, on)
  local it = list[id]
  if not it or (it.air == true) == (on == true) then return end
  it.air = on == true or nil
  cmd(id, 'obj:setGhostEnabled(' .. tostring(on == true) .. ')')
end
-- Where one of them goes when it's let go of: fn(id, it, frame) -> pos, or nil: straight down (trip/setin.lua's, set there).
M.roomFor = nil
-- Kept somewhere, not lying about: fn() -> pos, x axis, y axis, velocity (all vec3); nil from it: let go of. It isn't looked at as a thing that lies there.
function M.seat(id, fn)
  local it = list[id]
  if not it then return end
  it.seat, it.down = fn, nil
  if fn then
    if carried == id then carried = nil end
    it.tether, it.still, it.standing, it.plant = nil, nil, nil, nil
    M.air(id, true)
  end
end

-- A tool in the hands held at pos, its y axis (its tip) along dir (unit vectors, world), not at the crosshair; nil: as
-- any other thing. Asked for anew every frame. low: held low (it isn't lifted over what's in its way); x: its x axis (nil: level).
function M.setWork(pos, dir, low, x) work = pos and { pos = pos, dir = dir, low = low, x = x } or nil end

-- How far ahead a tool is held at your side (ahead: m) before something far m away: drawn back, so that it doesn't stick in there. (It would go through: it's a ghost.) Pure.
M.DRAWN_M, M.DRAWN_LEAST = 0.34, 0.34
function M.drawn(ahead, far) return far and math.max(M.DRAWN_LEAST, math.min(ahead, far - M.DRAWN_M)) or ahead end

-- Hold it nearer (step < 0) or farther (the wheel).
function M.reach(step)
  if not carried then return end
  hold.dist = math.max(M.HOLD_MIN, math.min(M.HOLD_MAX, hold.dist + step))
end

-- Where a held item is: at the crosshair, dist out along the view (the current distance if nil), never in the ground.
function M.holdPoint(camPos, camFwd, dist)
  local p = camPos + camFwd * (dist or hold.dist)
  local g = be and be.getSurfaceHeightBelow and be:getSurfaceHeightBelow(vec3(p.x, p.y, camPos.z + 0.3))
  if g and g > -1e5 and p.z < g + M.HOLD_CLEAR then p = vec3(p.x, p.y, g + M.HOLD_CLEAR) end
  return p
end

-- Let go of the carried item: put down, it goes down from where you held it till something holds it up (steerLower); throwDir (vec3): thrown that way, by its
-- weight (grip.lua).
function M.drop(throwDir)
  local id = carried
  if not id then return end
  carried = nil
  if list[id].air then
    -- (a ghost: laid down where there's room, and a thing again when it lies there; over the boat's deck, there. Thrown, it's a thing at once, if it's clear of everything: never through a car)
    local f = M.frame(id)
    f = f and f.x and f or nil
    if not (throwDir and f and not M.inIt(id, f)) then
      local deck = f and onDeck and onDeck(id, list[id], f)
      if deck then list[id].tether = deck M.air(id, false) else M.settle(id) end
      return
    end
    M.air(id, false)
  end
  list[id].flopAt = os.clockhp() + M.STUN_S                         -- (it lies stunned a moment: grab it again)
  list[id].plant = M.STANDS[list[id].kind] and not throwDir or nil   -- (set down, not thrown: it stands where it lands)
  list[id].thrownAt = throwDir and os.clockhp() or nil
  list[id].letGo = os.clockhp()
  local f = not throwDir and M.frame(id) or nil
  if f and f.x then
    list[id].lower = { at = vec3(f.centre), x = f.x:normalized(), y = f.y:normalized(), t = 0, still = 0 }
    return
  end
  local ms, up = grip.speed(list[id].mass)
  local v = throwDir and throwDir * ms + vec3(0, 0, up) or vec3()
  cmd(id, string.format("controller.getControllerSafe('bfishItem').release(%.3f,%.3f,%.3f)", v.x, v.y, v.z))
end

-- The way from p to the nearest water (x, y unit), or nil: a few probes round it, near first.
local function waterDir(p)
  if not probeWater then return nil end
  for _, r in ipairs({ 1.5, 3, 5, 8 }) do
    local best
    for k = 0, 7 do
      local a = k * math.pi / 4
      local x, y = p.x + math.cos(a) * r, p.y + math.sin(a) * r
      if probeWater(x, y) then best = vec3(math.cos(a), math.sin(a), 0) break end
    end
    if best then return best end
  end
end

-- Is p in the water (under a surface deep enough to swim off in)?
local function inWater(p)
  local w = probeWater and probeWater(p.x, p.y)
  return w and p.z < w.z + 0.08
end

-- A fish (or a bag of ice) lying on (or dropped on) a container: its centre over the lid (not beside the box, not
-- just hopping past).
local function onBox(p)
  for id, it in pairs(list) do
    if containers.isBox(it.kind) and id ~= carried then
      local f = M.frame(id)
      if f and f.x then
        local d = p - f.centre
        local hx, hy, hz = f.x:length() / 2, f.y:length() / 2, f.z:length() / 2
        local lx, ly, lz = d:dot(f.x:normalized()), d:dot(f.y:normalized()), d:dot(f.z:normalized())
        if math.abs(lx) < hx and math.abs(ly) < hy and lz > hz - 0.02 and lz < hz + 0.4 then return id end
      end
    end
  end
end

-- A car's frame: its position, and its right, forward and up.
local function carFrame(car)
  local fwd, up = car:getDirectionVector():normalized(), car:getDirectionVectorUp():normalized()
  return car:getPosition(), fwd:cross(up), fwd, up
end

local function toCar(v, r, f, u) return vec3(v:dot(r), v:dot(f), v:dot(u)) end
local function fromCar(c, r, f, u) return r * c.x + f * c.y + u * c.z end

-- The car an item lies in or on (inside its box, or a little over it: its roof, its bed), or nil.
local function carUnder(p)
  for i = 0, be:getObjectCount() - 1 do
    local o = be:getObject(i)
    local model = o and o:getJBeamFilename()
    if model and not NOT_CARS[model] and o.getSpawnWorldOOBB then
      local bb = o:getSpawnWorldOOBB()
      local d, h = p - bb:getCenter(), bb:getHalfExtents()
      local z = d:dot(bb:getAxis(2))
      if math.abs(d:dot(bb:getAxis(0))) < h.x + 0.1 and math.abs(d:dot(bb:getAxis(1))) < h.y + 0.1
        and z > -h.z and z < h.z + 0.6 then
        return o
      end
    end
  end
end

M.carUnder = carUnder

-- Tie an item (it, at frame f) to its place in a car: its centre and pose kept in the car's frame.
local function tie(it, car, f)
  local pos, r, fw, u = carFrame(car)
  it.tether = { car = car:getId(), carAt = vec3(pos), at = toCar(f.centre - pos, r, fw, u),
    x = toCar(f.x:normalized(), r, fw, u), y = toCar(f.y:normalized(), r, fw, u) }
end

-- An item moved by d at once (as it is; v: at that velocity, nil: still).
-- An item kept at a place in a car (from your hands, if it's there): its middle, its x and y axes (the world's). A ghost while it lies there: it pushes neither the car nor
-- what falls in beside it.
function M.hangAt(id, car, centre, x, y)
  local it = list[id]
  if not it then return end
  tie(it, car, { centre = centre, x = x, y = y })
  if carried == id then carried = nil end
  it.tether.lift, it.tether.till, it.still, it.standing, it.plant, it.lower = true, os.clockhp() + M.COMES_S, nil, nil, nil, nil
  M.air(id, true)
end
-- Let go of a moment ago, and in a car by now: true when it's packed there (or hangs there as what it is). (Thrown, it's clear of where you stand first.)
local function lands(id, it, now)
  if not land or now - math.max(it.born or 0, it.letGo or 0) > M.FALL_S or (it.thrownAt and now - it.thrownAt < 0.2) then return false end
  local f = M.frame(id)
  return f and f.x and land(id, it, f) and true or false
end
local function moveBy(id, d, v)
  local o = obj(id)
  local ref = o:getRefNodeId()
  local rp = o:getPosition()
  o:setClusterPosRelRot(ref, rp.x + d.x, rp.y + d.y, rp.z + d.z, 0, 0, 0, 1)
  o:applyClusterVelocityScaleAdd(ref, 0, v and v.x or 0, v and v.y or 0, v and v.z or 0)
end

-- Each frame, a tied item kept to its place in its car; untied if it's far from it (fell out) or the car's gone.
local function steerTether(id, it, dt)
  local t = it.tether
  local car = be:getObjectByID(t.car)
  local f = car and M.frame(id)
  if not (car and f and f.x) then
    it.tether = nil
    if it.inCar then it.inCar = nil M.remove(id) end   -- (the car's gone, and what's in it with it: the thing itself is in its list)
    return
  end
  local pos, r, fw, u = carFrame(car)
  local at = pos + fromCar(t.at, r, fw, u)
  -- (the car reset or teleported, not driven there: what's tied in it goes along)
  local v = car:getVelocity()
  local speed = v:length()
  -- (the faster of now and the frame before: a crash stops it within a frame, and that's no jump)
  local jumped = t.carAt and (pos - t.carAt):length() > M.CAR_JUMP_M + 1.5 * math.max(speed, t.carSpeed or 0) * dt
  t.carAt, t.carSpeed = vec3(pos), speed
  local off = (f.centre - at):length()
  -- (BeamNG.Earth moving its origin moves both: the item is in its place already, and keeps its speed)
  if jumped and off > 0.5 * M.TETHER_BREAK then moveBy(id, at - f.centre, v) return end
  if t.till then                                       -- (on its way there from your hands: that may be farther than the rope holds)
    if off < 0.1 then t.till = nil
    elseif os.clockhp() > t.till then t.till = nil moveBy(id, at - f.centre, v) return end
  elseif off > M.TETHER_BREAK then
    if t.lift then moveBy(id, at - f.centre, v) return end      -- (what's packed there is held, whatever hit the car: it never comes loose among the others)
    it.tether = nil
    leaves(id, it)                                     -- (it fell out)
    if it.air then M.settle(id, vec3(f.centre)) else cmd(id, "controller.getControllerSafe('bfishItem').release(0,0,0)") end
    return
  end
  local a, b = fromCar(t.x, r, fw, u), fromCar(t.y, r, fw, u)
  cmd(id, string.format("controller.getControllerSafe('bfishItem').tether(%.3f,%.3f,%.3f,%.3f,%.3f,%.3f,%.4f,%.4f,%.4f,%.4f,%.4f,%.4f,%d)",
    at.x, at.y, at.z, v.x, v.y, v.z, a.x, a.y, a.z, b.x, b.y, b.z, (t.deck or t.lift) and 1 or 0))
end

-- A keepnet in the water: kept where it was set, floating just under the surface, level (staked at the bank, as
-- real ones are), until it's picked up. Far from that place (the world's origin moved, something knocked it away): let
-- go, and set again wherever it is if that's in the water.
local function steerMoor(id, it)
  local m = it.moor
  local f = M.frame(id)
  if not f or (f.centre - m.at):length() > M.MOOR_BREAK then
    it.moor = nil
    cmd(id, "controller.getControllerSafe('bfishItem').release(0,0,0)")
    return
  end
  cmd(id, string.format(
    "controller.getControllerSafe('bfishItem').tether(%.3f,%.3f,%.3f,0,0,0,%.4f,%.4f,%.4f,%.4f,%.4f,%.4f)",
    m.at.x, m.at.y, m.at.z, m.x.x, m.x.y, m.x.z, m.y.x, m.y.y, m.y.z))
end

-- Where a keepnet (at frame f) is kept in the water, or nil: it's not in the water.
local function mooring(f)
  local w = probeWater and probeWater(f.centre.x, f.centre.y)
  if not (w and f.centre.z < w.z + 0.3) then return nil end
  local y = vec3(f.y.x, f.y.y, 0)
  y = y:length() > 1e-3 and y:normalized() or vec3(0, 1, 0)
  return { at = vec3(f.centre.x, f.centre.y, w.z - M.MOOR_DEPTH), x = y:cross(vec3(0, 0, 1)), y = y }
end

-- Is it in the water (a keepnet set there)?
function M.wet(id) return list[id] ~= nil and list[id].moor ~= nil end

-- An item under the ground (fallen through it, pushed into it): lifted back onto it, still. True if it was.
local function rescue(id, p)
  local g = be and be.getSurfaceHeightBelow and be:getSurfaceHeightBelow(vec3(p.x, p.y, p.z + 2))
  if not g or g < -1e5 or p.z > g - 0.12 then return false end
  moveBy(id, vec3(0, 0, g + 0.2 - p.z))
  return true
end

-- The ground's top under a thing near it, told to its controller (floor): soft snow and sand carry it. Only when it's another
-- place than last time.
local function firmGround(id, it, f)
  local c = f.centre
  local below = be and be.getSurfaceHeightBelow
  local function at(x, y)
    local g = below and be:getSurfaceHeightBelow(vec3(x, y, c.z + 0.5))
    return g and g > -1e5 and g or nil
  end
  local g = at(c.x, c.y)
  if not g or c.z - g > 1.5 then
    if it.floorAt then it.floorAt = nil cmd(id, "controller.getControllerSafe('bfishItem').floor()") end
    return
  end
  if it.floorAt and (it.floorAt - vec3(c.x, c.y, g)):length() < 0.03 then return end
  it.floorAt = vec3(c.x, c.y, g)
  local gx, gy = at(c.x + 0.3, c.y), at(c.x, c.y + 0.3)
  gx, gy = gx and (gx - g) / 0.3 or 0, gy and (gy - g) / 0.3 or 0
  if math.abs(gx) > 1.2 or math.abs(gy) > 1.2 then gx, gy = 0, 0 end      -- (an edge, a wall: no slope)
  cmd(id, string.format("controller.getControllerSafe('bfishItem').floor(%.3f,%.4f,%.4f,%.3f,%.3f)", g, gx, gy, c.x, c.y))
end

-- Camp gear on the ground (M.STANDS, at frame f): set down by the player and lying still, it's stood up where it is
-- (its heading kept: the controller's stand); standing, a hard knock (a car) lays it over for good, until picked up.
local function standUp(id, it, f)
  local speed = obj(id):getVelocity():length()
  if it.standing then
    if speed > M.STAND_KNOCK and os.clockhp() - (it.standAt or 0) > M.STAND_GRACE_S then
      it.standing, it.plant = nil, nil
      cmd(id, "controller.getControllerSafe('bfishItem').release(0,0,0)")
      if onEvent then onEvent('knocked', it) end
    end
    return
  end
  if not (it.plant and f.z and speed < 0.3) then return end
  local up = vec3(0, 0, 1)
  local y = vec3(f.y.x, f.y.y, 0)
  if y:length() < 0.3 * f.y:length() then y = vec3(f.z.x, f.z.y, 0) end      -- (lying on its back: the top's way)
  y = y:length() > 1e-4 and y:normalized() or vec3(0, 1, 0)
  local x = y:cross(up)
  it.standing, it.standAt = true, os.clockhp()
  cmd(id, string.format("controller.getControllerSafe('bfishItem').stand(%.4f,%.4f,%.4f,%.4f,%.4f,%.4f)", x.x, x.y,
    x.z, y.x, y.y, y.z))
end

-- Put down: lower and lower, as it was held, till the ground or anything else holds it up; then it's its own again. (Dropped from the hands it fell from as high as your eyes.)
local function steerLower(id, it, dt)
  local l, f = it.lower, M.frame(id)
  if not (f and f.x) or it.tether or it.moor then it.lower = nil return end
  local half = (math.abs(f.x.z) + math.abs(f.y.z) + math.abs(f.z.z)) / 2
  local g = be.getSurfaceHeightBelow and be:getSurfaceHeightBelow(vec3(f.centre.x, f.centre.y, f.centre.z))
  local gap = g and g > -1e5 and f.centre.z - half - g or nil
  local v = grip.sinks(gap)
  if l.z and dt > 0 and l.t > grip.START_S and (l.z - f.centre.z) / dt < 0.25 * v then l.still = l.still + dt else l.still = 0 end
  l.t, l.z = l.t + dt, f.centre.z
  if gap and gap < 0.03 or l.still > grip.HELD_S or l.t > grip.LOWER_S then
    it.lower, it.letGo = nil, os.clockhp()
    cmd(id, "controller.getControllerSafe('bfishItem').release(0,0,0)")
    return
  end
  -- (never far ahead of it: what a lid or a wall holds up isn't pressed through)
  l.at.z = math.max(math.min(l.at.z, f.centre.z + 0.05) - v * dt, f.centre.z - 0.1)
  cmd(id, string.format("controller.getControllerSafe('bfishItem').hold(%.3f,%.3f,%.3f,%.4f,%.4f,%.4f,%.4f,%.4f,%.4f,0,0,0,%.2f,0)", l.at.x, l.at.y, l.at.z,
    l.x.x, l.x.y, l.x.z, l.y.x, l.y.y, l.y.z, -v))
end

-- A ghost goes to where there's room for it on the ground (at, y: there, turned so; nil: roomFor's), and is a thing again once nothing is in it.
function M.settle(id, at, y)
  local it, f = list[id], M.frame(id)
  if not (it and f and f.x) then return end
  local pos = at or M.roomFor and M.roomFor(id, it, f) or vec3(f.centre.x, f.centre.y, f.centre.z)
  -- (never through a car: over one, or with one in its way, it's simply there. A ghost that sank through a boot looked like a hole in it, 24 December 2026)
  for k = 0, 6 do
    if carUnder(f.centre + (pos - f.centre) * (k / 6)) then moveBy(id, pos - f.centre) break end
  end
  it.seat, it.down = nil, { pos = pos, y = y or vec3(f.y.x, f.y.y, 0):normalized(), t = 0, look = 0 }
end

-- Is something else in its box (at frame f), or it in that? A vehicle's box is what counts, a little smaller than it is (they're round at the corners). hands: not you.
function M.inIt(id, f, hands)
  local pts = {}
  for x = -1, 1 do for y = -1, 1 do for z = -1, 1 do pts[#pts + 1] = f.centre + f.x * (x * 0.5) + f.y * (y * 0.5) + f.z * (z * 0.5) end end end
  local lx, ly, lz = f.x:length() / 2, f.y:length() / 2, f.z:length() / 2
  local ux, uy, uz = f.x / (2 * lx), f.y / (2 * ly), f.z / (2 * lz)
  for i = 0, be:getObjectCount() - 1 do
    local o = be:getObject(i)
    local oid = o and o:getId()
    if o and oid ~= id and o.getSpawnWorldOOBB and not (list[oid] and list[oid].air) and not (hands and M.WALKERS[o:getJBeamFilename()]) then
      local bb = o:getSpawnWorldOOBB()
      local c, h = bb:getCenter(), bb:getHalfExtents()
      local ax, ay, az = bb:getAxis(0), bb:getAxis(1), bb:getAxis(2)
      for _, p in ipairs(pts) do
        local d = p - c
        if math.abs(d:dot(ax)) < h.x and math.abs(d:dot(ay)) < h.y and math.abs(d:dot(az)) < h.z then return true end
      end
      local d = vec3(c) - f.centre
      if math.abs(d:dot(ux)) < lx + 0.05 and math.abs(d:dot(uy)) < ly + 0.05 and math.abs(d:dot(uz)) < lz + 0.05 then return true end
    end
  end
  return false
end

-- Clear ground for a box (half: { x, y, z }, m) near a point: nothing in it, no wall on the way there, no car over it. dir: ahead (level, unit); first: that very point is as
-- good as any other; heading: the way its y axis points (nil: dir). The point its middle comes to, or nil.
M.CLEAR_R = { 0.9, 1.3, 1.8, 2.4, 3.1, 4.0 } -- m from there, one after the other ...
M.CLEAR_A = { 0, 40, -40, 80, -80, 120, -120, 160, -160 } -- ... and which way, in degrees from ahead
function M.clearAt(half, pos, dir, first, heading)
  local low = be.getSurfaceHeightBelow and be:getSurfaceHeightBelow(vec3(pos.x, pos.y, pos.z + 0.5))
  if not low or low < -1e5 then low = pos.z end
  local side = dir:cross(vec3(0, 0, 1))
  heading = heading or dir
  local x, y = heading:cross(vec3(0, 0, 1)) * (2 * half[1] + 0.1), heading * (2 * half[2] + 0.1)
  local out = math.sqrt(half[1] ^ 2 + half[2] ^ 2)
  local function good(p)
    local g = be.getSurfaceHeightBelow and be:getSurfaceHeightBelow(vec3(p.x, p.y, low + 0.9)) or low
    if not g or math.abs(g - low) > 0.6 then return nil end
    local from, to = vec3(pos.x, pos.y, low + 0.6), vec3(p.x - pos.x, p.y - pos.y, 0)
    if castRayStatic and to:length() > 0.05 and castRayStatic(from, to:normalized(), to:length()) < to:length() - 0.01 then return nil end
    local at = vec3(p.x, p.y, g + half[3] + 0.04)
    return not M.inIt(nil, { centre = at, x = x, y = y, z = vec3(0, 0, 2 * half[3]) }) and at or nil
  end
  local at = first and good(pos)
  for _, r in ipairs(at and {} or M.CLEAR_R) do
    for _, a in ipairs(M.CLEAR_A) do
      local c, s = math.cos(math.rad(a)), math.sin(math.rad(a))
      at = good(pos + dir * (c * (r + out)) + side * (s * (r + out)))
      if at then return at end
    end
  end
  return at
end

-- A thing (in your hands, or anywhere) goes to a point as a ghost, and is a thing again when nothing's in it there.
function M.layAt(id, at, y)
  if not list[id] then return end
  if carried == id then carried = nil end
  list[id].tether, list[id].coming, list[id].still = nil, nil, nil
  M.air(id, true)
  M.settle(id, at, y)
end

local function steerDown(id, it, dt)
  local d, f = it.down, M.frame(id)
  if not (f and f.x) then it.down = nil return end
  d.t = d.t + dt
  local x = d.y:cross(vec3(0, 0, 1)):normalized()
  cmd(id, string.format("controller.getControllerSafe('bfishItem').hold(%.3f,%.3f,%.3f,%.4f,%.4f,%.4f,%.4f,%.4f,%.4f,0,0,0,0,1)", d.pos.x, d.pos.y, d.pos.z, x.x, x.y, x.z,
    d.y.x, d.y.y, d.y.z))
  if (f.centre - d.pos):length() > 0.06 and d.t < M.LAND_S then return end
  d.look = d.look - dt
  if d.look > 0 then return end
  d.look = M.CLEAR_S
  if M.inIt(id, f) then
    -- (somebody stands there by now: elsewhere, or it waits)
    d.tries = (d.tries or 0) + 1
    if d.tries % 6 == 0 and M.roomFor then d.pos, d.t = M.roomFor(id, it, f) or d.pos, 0 end
    return
  end
  it.down = nil
  M.air(id, false)
  cmd(id, "controller.getControllerSafe('bfishItem').release(0,0,0)")
  it.flopAt = os.clockhp() + M.STUN_S
end

local function steerSeat(id, it)
  local p, x, y, v = it.seat()
  if not p then M.settle(id) return end
  v = v or vec3(0, 0, 0)
  cmd(id, string.format("controller.getControllerSafe('bfishItem').tether(%.3f,%.3f,%.3f,%.3f,%.3f,%.3f,%.4f,%.4f,%.4f,%.4f,%.4f,%.4f,1)", p.x, p.y, p.z, v.x, v.y, v.z,
    x.x, x.y, x.z, y.x, y.y, y.z))
end

-- A thing on its way from one side of you to another (from where it is, a, to where it should be, b: both from you, level) goes round you: where to
-- aim at now, no more than SWING rad on, at the distance it's held; nil: straight there. Pure.
M.SWING = 0.8
function M.round(ax, ay, bx, by)
  local a, b = math.sqrt(ax * ax + ay * ay), math.sqrt(bx * bx + by * by)
  if a < 0.05 or b < 0.05 then return nil end
  local turn = math.atan2(ax * by - ay * bx, ax * bx + ay * by)
  if math.abs(turn) <= M.SWING then return nil end
  local to = math.atan2(ay, ax) + (turn > 0 and M.SWING or -M.SWING)
  local out = b / math.cos(M.SWING)                      -- (so far out that it doesn't cut the corner: the way there leads round, not in)
  return math.cos(to) * out, math.sin(to) * out
end

-- Every frame: the carried item held in front of the eyes; landed fish flop toward the water, get away in it, go
-- into a cooler they lie on; anything that sank into the ground lifted out.
function M.update(dt, camPos, camFwd)
  if carried then
    if not obj(carried) then carried = nil
    else
      local it = list[carried]
      local target = work and work.pos or M.holdPoint(camPos, camFwd)
      if it.coming then
        local at = M.frame(carried)
        if at and at.x and not M.inIt(carried, at, true) then it.coming = nil M.air(carried, false) end
      end
      -- lagging behind (caught on an edge): pulled up as well as toward the hands, so it climbs over it
      local f = M.frame(carried)
      local lag = f and (f.centre - target):length() or 0
      local aim = target + vec3(0, 0, (it.air or work and work.low) and 0 or math.min(0.8, math.max(0, lag - 0.3) * 0.7))        -- (a ghost climbs over nothing)
      if f then                                          -- (round you, not through you: you turned about faster than it can follow)
        local ax, ay = M.round(f.centre.x - camPos.x, f.centre.y - camPos.y, aim.x - camPos.x, aim.y - camPos.y)
        if ax then aim = vec3(camPos.x + ax, camPos.y + ay, aim.z) end
      end
      local turn = ''
      if work then
        local a, b = work.x or work.dir:cross(vec3(0, 0, 1)):normalized(), work.dir
        turn = string.format(',%.4f,%.4f,%.4f,%.4f,%.4f,%.4f', a.x, a.y, a.z, b.x, b.y, b.z)
      elseif hold.axes then
        local r, f, u = yawFrame(camFwd)
        local a, b = fromYaw(hold.axes.x, r, f, u), fromYaw(hold.axes.y, r, f, u)
        turn = string.format(',%.4f,%.4f,%.4f,%.4f,%.4f,%.4f', a.x, a.y, a.z, b.x, b.y, b.z)
      else
        turn = ',nil,nil,nil,nil,nil,nil'
      end
      local wriggle = it.kind == 'fish' and freshness.vigour(it.data) or 0                  -- (a live fish)
      -- (it goes with you: braked against the world it hung 0.7 m back at a run, into your own body. What's dragged over the ground isn't)
      local you = not (work and work.low) and getPlayerVehicle and getPlayerVehicle(0)
      local v = you and M.WALKERS[you:getJBeamFilename()] and you.getVelocity and you:getVelocity() or vec3(0, 0, 0)
      cmd(carried, string.format("controller.getControllerSafe('bfishItem').hold(%.3f,%.3f,%.3f%s,%.2f,%.2f,%.2f,%.2f,%d)", aim.x,
        aim.y, aim.z, turn, wriggle, v.x, v.y, v.z, it.air and 1 or 0))
      -- still stuck a moment later (a boot's wall, a wall between): it's simply put in the hands (a heavy thing lags
      -- of itself: only when it's much farther behind, and longer)
      local k = heft(it)
      if f and lag > 0.5 * (it.air and 1.5 or k) then it.farFor = (it.farFor or 0) + dt else it.farFor = 0 end
      if it.farFor > M.CAUGHT_S * k then
        it.farFor = 0
        moveBy(carried, target - f.centre)
      end
    end
  end
  local now = os.clockhp()
  for id, it in pairs(list) do
    if obj(id) and id ~= carried and (it.seat or it.down) then
      if it.seat then steerSeat(id, it) else steerDown(id, it, dt) end
    elseif obj(id) and id ~= carried and not it.hanging then
      -- over the boat's deck: it is set down there at once (the boat has no floor to fall on). A fish or a bag of ice
      -- over a container lands on that.
      if onDeck and not it.tether and not it.moor and not it.released and not (it.thrownAt and now - it.thrownAt < M.THROWN_S) then
        local f = M.frame(id)
        if f and not ((it.kind == 'fish' or it.kind == 'ice') and onBox(f.centre)) then it.tether = onDeck(id, it, f) end
        if it.tether then it.standing, it.plant, it.still = nil, nil, nil end
      end
      if it.lower then steerLower(id, it, dt) end
      if not it.tether and not it.moor and lands(id, it, now) then it.askedAt = now
      elseif it.tether then
        steerTether(id, it, dt)
        -- (tied only, a fish that hopped about yet, a boot that was full: asked again now and then)
        if adopt and it.tether and not it.tether.deck and not it.inCar and now - (it.askedAt or 0) > 1 then
          it.askedAt = now
          local car, f = obj(it.tether.car), M.frame(id)
          if car and f then adopt(id, it, car, f) end
        end
      elseif it.moor then
        steerMoor(id, it)
      elseif now - (it.groundAt or 0) > 0.3 then
        local f = M.frame(id)
        -- (its speed from where its nodes were last time: a vehicle's getVelocity reads nonsense for some items)
        local vel = f and it.groundP and (f.centre - it.groundP) / math.max(1e-3, now - it.groundAt) or vec3(0, 0, 0)
        it.groundAt, it.groundP = now, f and f.centre
        if f and rescue(id, f.centre) then it.born = now end          -- (not counted as back in the water)
        if f then firmGround(id, it, f) end
        -- a keepnet let go in the water: it stays there
        if it.kind == 'keepnet' and f and f.x then it.moor = mooring(f) end
        -- lying still in (or on) a car a moment: tied to its place there, so it rides along
        local car = not it.moor and f and f.x and carUnder(f.centre)
        if car and (vel - car:getVelocity()):length() < 0.4 then
          it.still = (it.still or 0) + 0.3
          if it.still >= M.SETTLE_S then
            it.standing, it.askedAt = nil, now
            if (not adopt or adopt(id, it, car, f) ~= true) and not it.tether then tie(it, car, f) end
          end
        else
          it.still = nil
        end
        if f and list[id] and not it.tether and not it.lower and M.STANDS[it.kind] then standUp(id, it, f) end
      end
    end
    if not obj(id) then
      list[id] = nil
    elseif (it.kind == 'fish' or it.kind == 'ice') and id ~= carried and not it.hanging then
      local f = M.frame(id)
      local p = f and f.centre
      local speed = (p and it.lastP and dt > 0) and (p - it.lastP):length() / dt or 0
      it.lastP = p
      if p and now - it.born > 0.8 then
        -- (on a container first: a keepnet floats in the water)
        local box = speed < 1.2 and onBox(p)
        if box and box ~= it.refusedBy then
          -- (the game may refuse it, a full cooler, a fish too big: it stays where it is, and that container isn't
          -- asked again until it's picked up)
          if not onEvent or onEvent('stored', it, box) ~= false then M.remove(id) else it.refusedBy = box end
        elseif it.kind == 'fish' and not it.data.junk and not (it.tether and it.tether.deck) and inWater(p) then
          M.remove(id)
          if onEvent then onEvent('escaped', it, p) end
        elseif it.kind == 'fish' then
          if now - it.flopAt > M.FLOP_EVERY_S and not it.dead then
            -- as hard as it still has life in it (freshness: weaker out of the water, then dead and still)
            it.flopAt = now
            local s = freshness.vigour(it.data)
            local d = waterDir(p)
            cmd(id, string.format("controller.getControllerSafe('bfishItem').flop(%.2f,%s,%s)", s,
              d and string.format('%.3f', d.x) or 'nil', d and string.format('%.3f', d.y) or 'nil'))
            if s <= 0 then it.dead = true end
          end
        end
      end
    end
  end
end

return M
