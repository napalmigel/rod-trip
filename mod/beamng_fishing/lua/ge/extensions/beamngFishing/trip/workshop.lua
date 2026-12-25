-- The trip's workshop (docs/trip/design.md §3): parts come off cars and go on others, by hand.
--   the unbolter   an impact gun: aimed at a car it says which unit is under it and how it is (units.lua); held there it rattles, and the unit
--                  comes off as a thing in the world (an item of kind 'part': parts.lua), beside you: carried, packed in a boot, or dragged, if it's
--                  heavy
--   a part         in your hands, near a car it fits: its place is shown, and held there it goes on
--   the jack       trip/jack.lua: what the car stands on comes off only with it up
--   the stitcher   trip/stitch.lua: torn joints whole again
-- The car itself is made anew for it, in place, all else as it was: trip/cars.lua. hands.lua passes the buttons.
local cars = require('beamngFishing/trip/cars')
local units = require('beamngFishing/trip/units')
local parts = require('beamngFishing/trip/parts')
local jack = require('beamngFishing/trip/jack')
local setin = require('beamngFishing/trip/setin')
local smalls = require('beamngFishing/trip/smalls')
local stitch = require('beamngFishing/trip/stitch')
local items = require('beamngFishing/items')
local hands = require('beamngFishing/hands')
local trunk = require('beamngFishing/trunk')
local places = require('beamngFishing/places')
local sfx = require('beamngFishing/sfx')
local grip = require('beamngFishing/grip')

local M = {}

M.REACH = 3.4               -- m from the eyes: what's farther isn't looked at
M.CAR_M = 2.6               -- m from the eyes to a car's side: near enough to work on it
M.ARM = 2.6                 -- m the unbolter reaches
M.ARMS_M = 1.0              -- m from your eyes its socket is, at most, at nuts that are out of sight
M.BEHIND_M = 0.15           -- m behind the metal you see: out of sight
M.FAR_M = 4                 -- m: a car you look at from so far says that the part goes on it ...
M.CLOSER = 'Fits this car: go closer'
M.ASK_S = 0.12              -- s between looks
M.WEAR_S = 2.5              -- s between looks at a car's damage
M.REST = { 0.26, 0.74, -0.25 }  -- m to the right, ahead, up: where a tool is held when it isn't working
M.TIP = { 0, 0.156, 0.107 } -- m from the middle of the unbolter's box to its socket's mouth
M.SHAKE_M, M.SHAKE_HZ = 0.012, 9
M.BOLT_S = 0.62             -- s a bolt takes: it runs, it catches, it drops
M.UNDER_S = 0.45            -- s before it's off the car is made anew without it: the freeze lies under the hammering (setin.lua's LAST_K)
M.SPIN_K = 0.66             -- ... of which the gun hammers this share; then the nut has given and spins off
M.COND = 0.9                -- how good a unit is that nobody has said anything of

local ctx
local bolted = nil          -- ... and what the unbolter is on: the same, or what sits behind the body there: also all = { unit ids, nearest first }
local want = nil            -- ... the one of them the wheel chose
local eye, way = nil, nil   -- where the eyes were when the car was asked
local inner = {}            -- vehicle id -> the boxes of what sits inside it
local aimed = nil           -- what the eyes rest on: { id, name, theirs, far, x, y, z, nx, ny, nz, path, wheel, unit (units.lua's) }
local askIn, asked = 0, nil
local wears = {}            -- vehicle id -> { t, wear, flat }
local lists = {}            -- vehicle id -> units.lua's list (made anew with the car)
local down = false          -- the left button is held on a tool of ours
local work = nil            -- { key, t, of, n }: how far along the bolts are
local told = nil            -- why not, told this press
local shakeT = 0
local place = nil           -- where the part in your hands goes: { vid, name, id, wheel, path, tree, pos, f } or { why }
local placeIn = 0
local busy = false

------------------------------------------------------------------------------------------
-- the rules

-- How a unit is now: what was known of it, less what a crash did to it. e: { beams, torn, bent } of its parts together.
function M.state(cond, e)
  local hurt = 0
  if e and e[1] > 0 then hurt = math.min(1, 0.7 * math.min(1, e[2] / math.max(4, 0.12 * e[1])) + 0.5 * math.min(1, e[3] / math.max(6, 0.5 * e[1]))) end
  return math.max(0, (cond or M.COND) * (1 - 0.85 * hurt)), hurt
end

------------------------------------------------------------------------------------------
-- the car's side

local function obj(id) return id and be:getObjectByID(id) end
local function say(text, sound)
  ctx.st().banner = text
  if sound then sfx.play(sound) end
  ctx.send()
end
M.say, cars.say = say, say
local function weight(kg) return (ctx.weightText(kg >= 10 and math.floor(kg + 0.5) or kg):gsub('%.0+ ', ' ')) end      -- ('119 kg', not '119.00 kg')

local function once(id, text)
  local c = ctx.area('career')
  if c and c.once then c.once(id, text) end
end

-- (a power tool drinks your charge: robot.lua. False: you have none)
function M.spend(what, dt)
  local r = ctx.area('robot')
  if r and r.spend then return r.spend(what, dt) ~= false end
  return true
end

local function listOf(id)
  if not lists[id] then lists[id] = cars.units(id) end
  return lists[id]
end
M.listOf = listOf
function M.changed(id)
  inner[id] = nil
  smalls.forget(id)
  lists[id], wears[id] = nil, nil
  for k in pairs(M.seats or {}) do if k:sub(1, #tostring(id)) == tostring(id) then M.seats[k] = nil end end
end

-- Why a unit of a car can't come off now, or nil. (What sits on what is looked up once for a car as it is.)
M.seats = {}
local seats = M.seats       -- vehicle id .. unit .. other -> true or false
function M.stuck(id, unit)
  local list = listOf(id)
  if trunk.friends(id) then return trunk.THEIRS end
  if (cars.of(id) or {}).owner == 'lent' then return "Loaner: parts can't be taken off" end
  if (cars.of(id) or {}).owner == 'sale' then return 'For sale: buy first' end
  return units.stuck(list, unit, jack.lifted(id), function(other)
    local key = id .. unit .. other
    if seats[key] == nil then seats[key] = parts.joints(core_vehicle_manager.getVehicleData(id).vdata, list[unit], list[other]) >= 2 end
    return seats[key]
  end)
end

-- What's under a lid that's shut: why it can't come off or go in, or nil. c: its place (the car's own frame; nil: where it sits now). (The lid is found by
-- where it is, not asked of the engine: with that out the car doesn't know its bay any more, and a radiator may be at the other end.)
local insides                                          -- (below: what sits behind the panels, and where)
local footprints = setmetatable({}, { __mode = 'k' })  -- a lid (lids.lua's) -> { x0, x1, y0, y1 }
function M.shut(id, unit, c)
  if unit ~= 'engine' and unit ~= 'radiator' then return nil end
  local fl = ctx.area and ctx.area('fluids')
  local lids = fl and fl.lids
  if not (lids and lids.get) then return nil end
  if not c then for _, u in ipairs(insides(id)) do if u.id == unit then c = u.at end end end
  local v = core_vehicle_manager.getVehicleData(id)
  local l = c and v and v.vdata and lids.list and setin.under(c, lids.list(id), function(o)
    if not footprints[o] then
      local b = { math.huge, -math.huge, math.huge, -math.huge }
      for _, n in ipairs(o.tris or {}) do
        local p = v.vdata.nodes[n] and v.vdata.nodes[n].pos
        if p then b = { math.min(b[1], p.x), math.max(b[2], p.x), math.min(b[3], p.y), math.max(b[4], p.y) } end
      end
      footprints[o] = b
    end
    return footprints[o]
  end)
  l = l or unit == 'engine' and lids.get(id, 'engine')
  if l and l.state == 'shut' then return 'Open the ' .. (l.name and l.name:lower() or 'lid over it') .. ' first' end
end

-- The record's word on a unit of a car.
local function condOf(id, unit)
  local rec = cars.of(id)
  local u = rec and rec.units and rec.units[unit]
  return u and u.cond or M.COND, u
end

local function hurtOf(id, u)
  local w = wears[id]
  if not (w and w.wear) then return nil end
  local e, others = { 0, 0, 0 }, units.drops(listOf(id), u.id)
  for path, d in pairs(w.wear) do
    local mine = path:sub(1, #u.path) == u.path
    for _, o in ipairs(others) do if path:sub(1, #o.path) == o.path then mine = false end end        -- (a torn exhaust is no torn engine)
    if mine then for k = 1, 3 do e[k] = e[k] + d[k] end end
  end
  return e, u.wheel and w.flat and w.flat[u.wheel]
end

-- "34 %, tired · torn": how it is, 0..1, and in words.
-- How worn a unit of a car is: 0..1; in words, for the catalogue; and what's wrong with it besides (nil: nothing), for a card, which has a bar for the rest.
function M.how(id, u)
  local e, flat = hurtOf(id, u)
  if u.wheel then e = nil end
  local cond, hurt = M.state(condOf(id, u.id), e)
  local hurts = {}
  if flat then hurts[#hurts + 1] = 'flat' end
  if e and e[2] > 3 then hurts[#hurts + 1] = 'torn' elseif hurt > 0.15 then hurts[#hurts + 1] = 'bent' end
  hurts = hurts[1] and table.concat(hurts, ' · ') or nil
  return cond, units.percent(cond) .. ', ' .. units.word(cond) .. (hurts and ' · ' .. hurts or ''), hurts
end

-- What a unit is as a thing: its record, from the car it's on.
function M.partOf(id, u, without)
  local v = core_vehicle_manager.getVehicleData(id)
  local o = obj(id)
  local cond, _, hurts = M.how(id, u)
  local _, known = condOf(id, u.id)
  local rec = parts.make(v.vdata, u, o:getJBeamFilename(), { cond = cond, km = known and known.km or (cars.of(id) or {}).km,
    from = known and known.from or trunk.car(o).name, paints = v.config.paints and deepcopy(v.config.paints) or nil,
    without = without })
  if rec then rec.how = hurts end
  return rec
end

-- Clear ground beside you for a thing so big: not in a car.
local function spot(half)
  local pos, fwd = core_camera.getPosition(), core_camera.getForward()
  local f = vec3(fwd.x, fwd.y, 0):normalized()
  local r = f:cross(vec3(0, 0, 1))
  local out = 0.45 + math.max(half[1], half[2])
  local best = pos + r * out
  for _, way in ipairs({ r + f * 0.2, r * -1 + f * 0.2, r - f * 0.6, r * -1 - f * 0.6, f * -1 }) do
    local p, clear = pos + way:normalized() * out, true
    for i = 0, be:getObjectCount() - 1 do
      local o = be:getObject(i)
      if o and trunk.usable(o) then
        local bb = o:getSpawnWorldOOBB()
        local d, h = p - bb:getCenter(), bb:getHalfExtents()
        if math.abs(d:dot(bb:getAxis(0))) < h.x + half[1] * 0.7 + 0.1 and math.abs(d:dot(bb:getAxis(1))) < h.y + half[2] * 0.7 + 0.1 then clear = false end
      end
    end
    if clear then best = p break end
  end
  local g = be:getSurfaceHeightBelow(vec3(best.x, best.y, pos.z + 0.2))
  if g and g > -1e5 then best = vec3(best.x, best.y, math.max(g + half[3] + 0.12, math.min(pos.z - 0.5, g + 0.7))) end
  return best
end

-- Where these parts of a car lie when they've come off it: beside it, where each of them sat (parts.layout), on your side of it if there's room.
-- Returns { { at, dir } or false ... }.
M.STEP_M = 0.45             -- m the ground there may be higher or lower than under the car
-- What stands and lies round there, as boxes in a frame (f: o, x, y): { { x, y, hx, hy } ... }. but: { [vehicle id] = true } not these.
function M.taken(f, but, reach)
  local out = {}
  local function stands(p, hx, hy) local d = p - f.o out[#out + 1] = { d:dot(f.x), d:dot(f.y), hx, hy } end
  for i = 0, be:getObjectCount() - 1 do
    local x = be:getObject(i)
    if x and not but[x:getId()] and trunk.usable(x) then
      local b = x:getSpawnWorldOOBB()
      local e, ax, ay = b:getHalfExtents(), vec3(b:getAxis(0)), vec3(b:getAxis(1))
      if (vec3(b:getCenter()) - f.o):length() < reach then
        stands(vec3(b:getCenter()), math.abs(ax:dot(f.x)) * e.x + math.abs(ay:dot(f.x)) * e.y, math.abs(ax:dot(f.y)) * e.x + math.abs(ay:dot(f.y)) * e.y)
      end
    end
  end
  for iid, it in pairs(items.all()) do
    local g = not but[iid] and not it.seat and iid ~= items.carried() and items.frame(iid)
    if g and (g.centre - f.o):length() < reach then
      local e = (it.data or {}).half or { 0.25, 0.25, 0.25 }
      local r = math.max(e[1], e[2])                     -- (whichever way it lies)
      stands(g.centre, r, r)
    end
  end
  return out
end

local function besides(id, list)
  local o = obj(id)
  if not (o and o.getSpawnWorldOOBB) then return {} end
  local f, bb = M.frame(o), o:getSpawnWorldOOBB()
  local c, h = places.toCar(f, vec3(bb:getCenter())), bb:getHalfExtents()
  local you = places.toCar(f, core_camera.getPosition())
  local taken = M.taken(f, { [id] = true }, 14)
  taken[#taken + 1] = { you[1], you[2], 0.4, 0.4 }
  local boxes = {}
  for i, p in ipairs(list) do boxes[i] = { p.at[1], p.at[2], p.half[1], p.half[2] } end
  local function ground(p) local g = be:getSurfaceHeightBelow(vec3(p.x, p.y, bb:getCenter().z + 0.3)) return g and g > -1e5 and g or nil end
  local mid = vec3(bb:getCenter())
  local floor = ground(mid) or mid.z - h.z
  local function world(x, y) return places.toWorld(f, { x, y, c[3] }) end
  local spots = parts.layout(boxes, { x = c[1], y = c[2], hx = h.x, hy = h.y }, taken, you[1] >= c[1] and 1 or -1, function(x, y)
    local p = world(x, y)
    local g = ground(p)
    if not g or math.abs(g - floor) > M.STEP_M then return false end
    local from, to = vec3(mid.x, mid.y, floor + 0.5), vec3(p.x, p.y, floor + 0.5)
    local d = to - from
    return not castRayStatic or castRayStatic(from, d:normalized(), d:length()) >= d:length() - 0.01        -- (no wall between)
  end)
  local out = {}
  for i, q in ipairs(spots) do
    if q then
      local p = world(q[1], q[2])
      out[i] = { vec3(p.x, p.y, (ground(p) or floor) + list[i].half[3] + 0.02), vec3(-f.y.x, -f.y.y, 0):normalized() }
    else out[i] = false end
  end
  return out
end
M.besides = besides

-- A part (its record) as a thing in the world, yours: at a point, its front the way of dir; nil: beside you. Its item id and its record. later: in a
-- moment (several at once would freeze the game for as many moments), its record is yours at once.
M.LAY_S = 0.12
M.BENCH_S = 0.25            -- s your eyes rest on a big part on the ground before it's looked into
local tolay = {}
-- (a ghost till it lies clear of everything: one of 4 kg, born a little in something, flew 125 m)
local function put(rec, at, dir)
  at = at or spot(rec.half)
  local id = items.spawn('part', rec, at, dir, true)
  if id then
    items.air(id, true)
    items.settle(id, at, vec3(-dir.x, -dir.y, 0))
  end
  return id
end
-- A big part on the ground that isn't what it was (smalls.lua's bench): its record in the same place, with its new look.
function M.relay(id, rec)
  local g = items.frame(id)
  local at = g and vec3(g.centre) or nil
  local dir = g and g.y and vec3(-g.y.x, -g.y.y, 0):normalized() or vec3(0, 1, 0)
  items.remove(id)
  if at then at.z = at.z - g.z:length() / 2 + rec.half[3] + 0.02 end
  if not put(rec, at, dir) then tolay[#tolay + 1] = { rec = rec, at = at, dir = dir, wait = M.LAY_S } end
end
-- A record of yours that has lost its place: beside you.
function M.again(rec) tolay[#tolay + 1] = { rec = rec, wait = M.LAY_S } end
local function laying(dt)
  local l = tolay[1]
  if not l then return end
  l.wait = l.wait - dt
  if l.wait > 0 or not items.canSpawn() then return end
  table.remove(tolay, 1)
  if not put(l.rec, l.at, l.dir or vec3(0, 1, 0)) then
    l.wait = 1                                           -- (it's not lost: tried again; and in the bag's keeping till then)
    tolay[#tolay + 1] = l
  end
end
function M.lay(part, at, dir, later)
  local p = ctx.P()
  local rec = require('beamngFishing/profile').record(p, 'camp', 'part')
  for k, x in pairs(part) do if k ~= 'key' and k ~= 'set' then rec[k] = x end end
  local fwd = core_camera.getForward()
  dir = dir or vec3(fwd.x, fwd.y, 0):normalized()
  local id = not later and put(rec, at, dir) or nil
  if not id then tolay[#tolay + 1] = { rec = rec, at = at, dir = dir, wait = M.LAY_S } end
  return id, rec
end

-- Something was done to a car of yours: its record knows it at once (else, with the game closed a minute later, the wheel was in your boot and on the car),
-- and its shape as soon as it has come to rest. (A wreck's: world.lua.)
M.WRITE_S = 2.5
local unwritten = {}
function M.written(id)
  local rec = cars.of(id)
  if not rec or rec.owner ~= 'you' then return end
  cars.noted(id)
  unwritten[id] = M.WRITE_S
  if ctx.touch then ctx.touch() end
end

-- A unit off a car: done(part's record, its item id) or done(nil, why).
function M.takeOff(id, unit, done)
  done = done or function() end
  local list = listOf(id)
  local u = list[unit]
  local why = M.stuck(id, unit)
  if why then done(nil, why) return false end
  if busy or cars.busy(id) then done(nil, 'Please wait') return false end
  -- (what hangs on it comes along, but for what's a thing of its own: an engine's gearbox, exhaust, radiator. One with nothing to take hold of stays on it)
  local without, more, cut = {}, {}, { path = u.path, wheel = u.wheel }
  for _, o in ipairs(units.drops(list, unit)) do
    local x = M.partOf(id, o)
    if x then
      without[o.path] = true
      more[#more + 1] = x
      cut.without, cut.more = cut.without or {}, cut.more or {}
      cut.without[#more], cut.more[#more] = o.path, { path = o.path }
    end
  end
  local part = M.partOf(id, u, without)
  if not part then done(nil, "Can't be taken off") return false end
  busy = true
  local function came(ok, a)
    busy = false
    M.changed(id)
    if not ok then done(nil, a) return end
    local all = { part }
    for i, x in ipairs(more) do x.own, all[i + 1] = a.cut and a.cut.more and a.cut.more[i], x end
    part.own, part.mark = a.cut, a.mark
    if part.own then part.own.more = nil end
    local rec = cars.of(id)
    for _, x in ipairs(all) do if rec and rec.units then rec.units[x.unit] = nil end end
    local at = besides(id, all)
    local item, r = M.lay(part, at[1] and at[1][1], at[1] and at[1][2])
    if ctx.saveProfile then ctx.saveProfile() end
    ctx.emit('unitOff', id, unit, r)
    M.written(id)
    for i, x in ipairs(more) do
      local q = at[i + 1]
      local _, y = M.lay(x, q and q[1], q and q[2], true)
      ctx.emit('unitOff', id, x.unit, y)
    end
    done(r, item, more)
  end
  if units.byId[unit].quick and #more == 0 then
    local m = parts.measure(core_vehicle_manager.getVehicleData(id).vdata, u)
    if m and #m.meshes > 0 then return cars.hide(id, u, m.meshes, came, units.byId[unit].lid) end
  end
  local change = { cut = cut, lift = jack.height(id), ease = units.byId[unit].heavy }
  if u.wheel then change.gone = { [u.wheel] = true } else change.parts = { [u.path] = '' } end
  cars.rebuild(id, change, came)
  return true
end

-- A unit gone off a car because somebody else took it, in their game (world.lua): nothing of it is yours. False: not now; done(): it's off.
function M.vanish(id, unit, done)
  if busy or cars.busy(id) then return false end
  local function came()
    busy = false
    M.changed(id)
    local rec = cars.of(id)
    if rec and rec.units then rec.units[unit] = nil end
    if done then done() end
  end
  if not units.byId[unit] then return smalls.vanish(id, unit, came) end
  local u = listOf(id)[unit]
  if not u or u.part == '' then came() return true end
  busy = true
  if units.byId[unit].quick and #units.drops(listOf(id), unit) == 0 then
    local m = parts.measure(core_vehicle_manager.getVehicleData(id).vdata, u)
    if m and #m.meshes > 0 then return cars.hide(id, u, m.meshes, came, units.byId[unit].lid) end
  end
  local change = { lift = jack.height(id), ease = units.byId[unit].heavy }
  if u.wheel then change.gone = { [u.wheel] = true } else change.parts = { [u.path] = '' } end
  return cars.rebuild(id, change, came)
end

-- One job at a time, whoever does it (smalls.lua): false: there is one. release: it's over, and the car isn't what it was.
function M.claim(id)
  if busy or cars.busy(id) then return false end
  busy = true
  return true
end
function M.release(id)
  busy = false
  M.changed(id)
end
function M.nameOf(o) return trunk.car(o).name end
-- A small part on (setin.lua asks): its thing stays where it's set in till the new car is there with it.
function M.fitSmall(id, rec, at, item, done)
  local stow = require('beamngFishing/stow')
  return smalls.fit(id, rec, at, function() if items.get(item) then items.remove(item) end end, function(ok, a, does, off)
    rec.set = nil
    stow.unlist(ctx.P(), rec)
    if not ok then M.lay(rec) done(false, a) return end          -- (there it is again, beside you)
    if ctx.saveProfile then ctx.saveProfile() end
    done(true, a, does, off)
  end)
end
-- Where a big thing of a car sits and how big it is there (the car's frame): { at, half }, or nil.
function M.boxOf(id, unit)
  local lies = items.get(id)
  if lies then return { at = lies.data.at, half = lies.data.half } end
  for _, x in ipairs(insides(id)) do if x.id == unit then return x end end
  local u, v = listOf(id)[unit], core_vehicle_manager.getVehicleData(id)
  return u and u.part ~= '' and v and v.vdata and parts.measure(v.vdata, u) or nil
end

-- What a unit brings to its new place, its names as they are there.
local function brings(part, at)
  local own = type(part.own) == 'table' and part.own or {}
  local was, now = (units.byId[part.unit] or {}).wheel, at.wheel
  local out = { path = at.path, wheel = now, nodes = {}, beams = {}, torn = {}, cond = {}, plain = own.plain, engine = part.unit == 'engine' or nil }
  local function key(k) return was and (k:gsub('([wc]:)' .. was .. ':', '%1' .. now .. ':')) or k end
  -- (an axle's arms hang when it comes off: taken for its dents, its frame stood 4 cm too high and tore its own bolts when it went on again. What's
  -- bent in it goes with it by its beams)
  if not (units.byId[part.unit] or {}).moves then for k, d in pairs(own.nodes or {}) do out.nodes[key(k)] = d end end
  for k, l in pairs(own.beams or {}) do out.beams[key(k)] = l end
  for _, k in ipairs(own.torn or {}) do out.torn[#out.torn + 1] = key(k) end
  local a, b = was and was:sub(1, 1), now and now:sub(1, 1)
  for path, c in pairs(own.cond or {}) do
    if a and a ~= b then path = path:gsub('_' .. a .. '_', '_' .. b .. '_'):gsub('_' .. a .. '/', '_' .. b .. '/'):gsub('_' .. a .. '$', '_' .. b) end
    out.cond[path] = c
  end
  return out
end
M.brings = brings

-- A part (its record; item: the thing it is) onto a car, at a place (units.place's): done(true) or done(false, why).
function M.fit(id, part, at, item, done)
  done = done or function() end
  local d = units.byId[at.id]
  if d.jack and not jack.lifted(id) then done(false, 'Jack up the car first') return false end
  if busy or cars.busy(id) then done(false, 'Please wait') return false end
  busy = true
  local change = { lift = jack.height(id), add = { brings(part, at) }, ease = d.heavy }
  if at.tree then change.parts = { [at.path] = at.tree } end
  if at.wheel then change.gone = { [at.wheel] = false } end
  -- (the thing itself stays where it's set in till the new car is there with it: it pushes nothing)
  local dir = item and items.get(item) ~= nil
  local function gone() if item and items.get(item) then items.remove(item) end end
  local function on(ok, a)
    busy = false
    M.changed(id)
    gone()
    part.set = nil
    if not ok then                                       -- (there it is again, beside you)
      if dir then
        require('beamngFishing/stow').unlist(ctx.P(), part)
        M.lay(part)
      end
      done(false, a)
      return
    end
    local rec = cars.of(id) or cars.adopt(id)
    rec.units = rec.units or {}
    rec.units[at.id] = { cond = part.cond, km = part.km, from = part.from }
    require('beamngFishing/stow').unlist(ctx.P(), part)
    if ctx.saveProfile then ctx.saveProfile() end
    ctx.emit('unitOn', id, at.id, part)
    M.written(id)
    done(true, a)
  end
  -- (the one that came off here a moment ago: it was only out of sight)
  if part.mark and cars.show(id, at.id, part.mark) then on(true, { broken = 0, torn = 0, quick = true }) return true end
  cars.rebuild(id, change, on, gone)
  return true
end

------------------------------------------------------------------------------------------
-- the eyes on a car

local function ask(camPos, camFwd)
  askIn = M.ASK_S
  local car = not (ctx.menuOpen and ctx.menuOpen()) and trunk.lookAt(camPos, camFwd, M.CAR_M)
  if not car or busy or cars.busy(car.id) then asked, aimed, bolted = nil, nil, nil return end
  asked, eye, way = car.id, vec3(camPos), vec3(camFwd)
  cars.tell(car.id, string.format('bfishShop.aim(%.4f,%.4f,%.4f,%.5f,%.5f,%.5f,%.2f)', camPos.x, camPos.y, camPos.z, camFwd.x, camFwd.y, camFwd.z, M.REACH))
  local w = wears[car.id]
  if not w or os.clockhp() - w.t > M.WEAR_S then
    wears[car.id] = { t = os.clockhp(), wear = w and w.wear, flat = w and w.flat }
    cars.tell(car.id, 'bfishShop.wear()')
  end
end

-- Asked for by whoever works on a car with the eyes (the unbolter, the stitcher), every frame.
function M.look(dt, camPos, camFwd)
  askIn = askIn - dt
  if askIn <= 0 then ask(camPos, camFwd) end
  return aimed
end

function insides(id)
  if inner[id] then return inner[id] end
  local out, list, v = {}, listOf(id), core_vehicle_manager.getVehicleData(id)
  for uid, u in pairs(list) do
    if (units.byId[uid] or {}).inner and u.part ~= '' and v and v.vdata then
      local without = {}
      for _, o in ipairs(units.drops(list, uid)) do without[o.path] = true end
      local m = parts.measure(v.vdata, u, without)
      if m then out[#out + 1] = { id = uid, at = m.at, half = m.half } end
    end
  end
  inner[id] = out
  return out
end

-- What the unbolter is on: the unit the eyes met (a), those that sit behind it, the one of them the wheel chose. (a nil: the eyes met nothing)
local function through(id, a)
  local o, all = obj(id), {}
  if not (o and eye) then return a end
  local f, list = M.frame(o), listOf(id)
  local ids, far = parts.behind(insides(id), places.toCar(f, eye), { way:dot(f.x), way:dot(f.y), way:dot(f.z) }, M.REACH)
  local seen = a and a.unit and a.unit.part ~= '' and a.unit.id or nil
  all = smalls.through(id, seen, a and a.path, a and places.toCar(f, vec3(a.x, a.y, a.z)), ids)
  if #all == 0 then return a end
  local got
  for _, x in ipairs(all) do if x == want then got = x end end
  if not got then want, got = nil, all[1] end
  local t = far[got] or a and a.far or 0
  local p = eye + way * t
  local b = a or { x = p.x, y = p.y, z = p.z, nx = -way.x, ny = -way.y, nz = -way.z }
  return { id = id, name = trunk.car(o).name, theirs = trunk.own ~= nil and not trunk.own(id), far = a and a.far or t, x = b.x, y = b.y, z = b.z, nx = b.nx, ny = b.ny, nz = b.nz,
    unit = list[got] or smalls.get(id, got), all = all }
end
-- (a small part: pieces.lua's, not one of the big ones)
local function small(u) return u ~= nil and u.paths ~= nil end
local function whyNot(id, u) if small(u) then return smalls.stuck(id, u.id) end return M.stuck(id, u.id) or M.shut(id, u.id) end

-- (the unbolter, below)
M.gun = { kinds = { unbolter = true } }
local gun = M.gun

function M.sees(id, a)
  if id ~= asked then return end
  local was, wasOn = aimed, bolted
  aimed = nil
  local o = a and obj(id)
  if o then
    a.id, a.name = id, trunk.car(o).name
    a.theirs = trunk.own ~= nil and not trunk.own(id)
    a.unit = units.at(listOf(id), a.path, a.wheel)
    aimed = a
  end
  bolted = not gun.loose and through(id, aimed) or nil
  local function key(x) return x and (x.unit and x.unit.id or 'body') .. table.concat(x.all or {}, ' ') end
  if key(was) ~= key(aimed) or key(wasOn) ~= key(bolted) then ctx.send() end
end
function M.aimed() return aimed end

function M.says(id, d)
  if cars.says(id, d) then return end
  if d.aim ~= nil then M.sees(id, d.aim or nil)
  elseif d.wear then wears[id] = { t = os.clockhp(), wear = d.wear, flat = d.flat }
  elseif d.seam ~= nil then stitch.sees(id, d.seam)
  else M.last = d end
end

------------------------------------------------------------------------------------------
-- a tool held at your side, or on the metal and shaking (as bodywork.lua's)

function M.pose(camPos, camFwd, tip, at, shaking, dt)
  local right = camFwd:cross(vec3(0, 0, 1))
  right = right:length() > 1e-3 and right:normalized() or vec3(1, 0, 0)
  local up = right:cross(camFwd)
  local pos = camPos + right * M.REST[1] + camFwd * items.drawn(M.REST[2], aimed and aimed.far) + up * M.REST[3]
  local dir = (camPos + camFwd * 2.2 - pos):normalized()
  if at then
    local q = vec3(at.x, at.y, at.z)
    dir = (vec3(at.nx, at.ny, at.nz) * -0.4 + (q - pos):normalized()):normalized()
    local x = dir:cross(vec3(0, 0, 1)):normalized()
    pos = q - dir * tip[2] - x:cross(dir) * tip[3] - x * tip[1]
    if shaking then
      shakeT = shakeT + dt
      pos = pos + dir * (M.SHAKE_M * math.sin(shakeT * M.SHAKE_HZ * 2 * math.pi)) + x * (0.5 * M.SHAKE_M * math.sin(shakeT * M.SHAKE_HZ * 7.3))
    end
  end
  items.setWork(pos, dir)
end

------------------------------------------------------------------------------------------
-- the unbolter


function gun.press() down, told = true, nil end
function gun.release() down, told, work = false, nil, nil end

-- The next (dir 1) of those that sit behind each other where the gun is aimed, or nil.
local function nextOf(dir)
  local all = bolted and not bolted.theirs and bolted.all
  if not all or #all < 2 or not bolted.unit then return nil end
  for i, x in ipairs(all) do
    if x == bolted.unit.id then
      local to = all[(i - 1 + (dir or 1)) % #all + 1]
      return listOf(bolted.id)[to] or smalls.get(bolted.id, to), i - 1 + (dir or 1) >= #all
    end
  end
end

local function reachable() return bolted ~= nil and bolted.unit ~= nil and not bolted.theirs and bolted.far <= M.ARM and bolted.unit.part ~= '' end

local function off(at)
  local u, id = at.unit, at.id
  local take = small(u) and smalls.takeOff or M.takeOff
  bolted = nil
  take(id, u.id, function(part, item, more)
    if not part then say(tostring(item), 'fail') return end
    sfx.play('clunk')
    local names = {}
    for i, x in ipairs(more or {}) do names[i] = x.name:lower() end
    say(string.format('%s off · %s, %s%s', part.name, weight(part.kg), units.word(part.cond), #names > 0 and ' · with ' .. table.concat(names, ', ') or ''))
    once('partOff', 'The part is beside the car. Click: take it. Click at its place on a car: put it in place.')
  end)
end

-- The gun at work, k: how far along this nut (0..1), n: which.
local function rattles(k, n)
  -- (it hammers till the nut gives, then spins it off its thread)
  if k < M.SPIN_K then sfx.loop('unbolter', 'impactgun', { near = true, volume = 0.62, pitch = 0.94 + 0.08 * k / M.SPIN_K + 0.03 * (n % 3 - 1) })
  else sfx.loop('unbolterSpin', 'gunspin', { near = true, volume = 0.42, pitch = 0.92 + 0.45 * (k - M.SPIN_K) / (1 - M.SPIN_K) }) end
end

function gun.update(dt, camPos, camFwd)
  if not hands.held(gun) then
    if gun.on then gun.on = false gun.forget() end
    return
  end
  gun.on = true
  -- (something set in and loose comes first: its nuts, not what sits round it)
  local was, l, far, to = gun.loose, setin.looked(camPos, camFwd, true)
  gun.loose = l
  if was ~= l then
    -- (it shows through the car while the gun is on it: where its nuts are)
    if was then setin.tint(was.item, nil) end
    ctx.send()
  end
  if l then
    M.look(dt, camPos, camFwd)                           -- (what's between your eyes and it: a door, the floor)
    work, bolted = nil, nil
    local metal = aimed and aimed.id == l.vid and aimed.far or nil
    local hidden = to ~= nil or metal ~= nil and metal < far - M.BEHIND_M
    local running = false
    if l.fitting and gun.under then                      -- (the last nut: it hammers till the new car is there)
      running = true
      rattles(0.3, l.n)
    elseif down and not l.fitting and not busy and not cars.busy(l.vid) then
      if not M.spend('gun', dt) then
        if not told then told = true say('Charge too low · put away the unbolter and bolt on by hand', 'fail') end
      else
        running = true
        local on, nut = setin.work(l, dt)
        if nut then sfx.play('bolt', 0.7, 0.9 + 0.2 * math.random()) end
        gun.under = l.fitting == true
        if nut == 'done' or l.fitting then down = false end
        rattles((l.t or 0), l.n)
      end
    end
    if not l.fitting then setin.tint(l.item, hidden and 'fits' or nil) end
    -- (behind a door or under the floor: the socket is before that metal, on the way to it, and what it's at shows through)
    local d = to or camFwd
    local p = camPos + d * math.max(0.3, hidden and math.min(far, M.ARMS_M, (metal or M.ARMS_M) - 0.04) or far)
    M.pose(camPos, camFwd, M.TIP, (down or running) and { x = p.x, y = p.y, z = p.z, nx = -d.x, ny = -d.y, nz = -d.z } or nil, running, dt)
    return
  end
  -- (one coming off: it hammers on till the car is made anew without it)
  if gun.off then
    if busy then
      rattles(0.3, 0)
      M.pose(camPos, camFwd, M.TIP, gun.off, true, dt)
      return
    end
    gun.off = nil
  end
  M.look(dt, camPos, camFwd)
  -- (a big part that lies there, nearer than any car: what's in it, on the bench)
  local lies, t = smalls.bench(camPos, camFwd, aimed and aimed.far)
  gun.bench = (lies and lies == (gun.bench or {}).id) and gun.bench or lies and { id = lies, s = 0 } or nil
  if lies then
    gun.bench.s = gun.bench.s + dt
    local had = bolted and bolted.id == lies and bolted.unit
    local all = gun.bench.s > M.BENCH_S and smalls.through(lies) or nil                    -- (not for one your eyes only pass over: it takes a moment to know what's in it)
    if all and #all > 1 then
      local got = all[1]
      for _, x in ipairs(all) do if x == want then got = x end end
      local p = camPos + camFwd * t
      bolted = { id = lies, name = items.get(lies).data.name, bench = true, far = t, x = p.x, y = p.y, z = p.z, nx = -camFwd.x, ny = -camFwd.y, nz = -camFwd.z, unit = smalls.get(lies, got), all = all }
      if had ~= bolted.unit then ctx.send() end
    end
  elseif bolted and bolted.bench then
    bolted, want = nil, nil
    ctx.send()
  end
  local at = reachable() and bolted or nil
  local running = false
  if down and at and not busy and not cars.busy(at.id) then
    local why = whyNot(at.id, at.unit)
    if why then
      if told ~= at.unit.id then told = at.unit.id say(why, 'fail') end
      work = nil
    elseif not M.spend('gun', dt) then
      if not told then told = true say('Charge too low', 'fail') end
    else
      local key = at.id .. at.unit.id
      if not work or work.key ~= key then work = { key = key, t = 0, of = small(at.unit) and at.unit.bolts or units.byId[at.unit.id].bolts } end
      work.t = work.t + dt
      running = true
      local n = math.floor(work.t / M.BOLT_S)
      if n ~= work.n then work.n = n sfx.play('bolt', 0.7, 0.9 + 0.2 * math.random()) end
      rattles((work.t % M.BOLT_S) / M.BOLT_S, n)
      if work.t >= work.of - M.UNDER_S then
        work, down = nil, false
        gun.off = at
        off(at)
      end
    end
  elseif not down then work = nil end
  M.pose(camPos, camFwd, M.TIP, down and at, running, dt)
end

-- (as it reads in the middle of a line: 'ECU' stays)
function M.lower(s) return (s:gsub('%f[%w](%u%l)', string.lower)) end

-- A card's line: what there is of n things to say.
local function line(n, ...)
  local out = {}
  for i = 1, n do out[#out + 1] = (select(i, ...)) end
  return out[1] and table.concat(out, ' · ') or nil
end

function gun.info()
  local l = gun.loose
  if l then return { name = l.rec.name, detail = l.fitting and 'Fitting...' or setin.words(l), dots = not l.fitting and setin.dots(l) or nil } end
  if not bolted then return { name = 'Unbolter', detail = busy and 'Taking off...' or 'Aim at a part' } end
  if bolted.theirs then return { name = bolted.name, detail = trunk.THEIRS } end
  local u = bolted.unit
  if not u then return { name = bolted.name, detail = 'Nothing to unbolt here' } end
  if u.lies then return { name = u.name, detail = 'Mouse wheel: parts inside' } end
  if u.part == '' then return { name = u.name, detail = 'Gone' } end
  local what, cond, _, hurts
  if small(u) then what, cond = smalls.word(bolted.id, u) else cond, _, hurts = M.how(bolted.id, u) end
  local v = parts.TELLS[u.id] and core_vehicle_manager.getVehicleData(bolted.id)
  what = v and parts.told(parts.tells(v.vdata, u)) or what
  return { name = u.name, detail = line(4, what, cond and units.scrap(cond), hurts, bolted.far > M.ARM and 'step closer' or nil), level = cond }
end

function gun.keys(id, carrying)
  local it = items.get(id)
  if not (it and it.kind == 'unbolter') then return nil end
  if not carrying then return grip.lying() end
  local keys = {}
  if gun.loose then keys[1] = { key = 'LMB', text = 'Hold: bolt on' }
  elseif reachable() then
    local why = whyNot(bolted.id, bolted.unit)
    keys[1] = why and { key = '', text = why } or { key = 'LMB', text = work and 'Keep holding' or 'Hold: take off' }
  end
  local next, first = nextOf()
  if next then keys[#keys + 1] = { key = 'MW', text = (first and '' or small(next) and 'Small part: ' or 'Behind: ') .. M.lower(next.name) } end
  local more = keys[1] ~= nil
  keys[#keys + 1] = { key = 'RMB', text = 'Put down', extra = more }
  keys[#keys + 1] = { key = 'Z', text = 'Put away', extra = more }
  return keys
end

-- The wheel: through what sits behind each other there.
function gun.resize(dir)
  local n = nextOf(dir)
  if not n or down then return end
  want = n.id
  bolted.unit = n
  sfx.play('tick', 0.4)
  ctx.send()
end

function gun.hud(s)
  local l = gun.loose
  if hands.held(gun) then s.tool = { out = l and (l.n + (l.t or 0)) / l.of or work and math.min(1, work.t / work.of) or nil } end
end

function gun.forget()
  if gun.loose then setin.tint(gun.loose.item, nil) end
  gun.loose, gun.bench, gun.off, gun.under = nil, nil, nil, nil
  items.setWork(nil)
  aimed, bolted, want, asked, askIn, down, work = nil, nil, nil, nil, 0, false, nil
end

------------------------------------------------------------------------------------------
-- a part in your hands

M.hold = { kinds = { part = true } }
local hold = M.hold

-- The car's own frame in the world (its model's axes: x left, y to its rear, z up).
local function frame(o)
  places.zones(o)
  return places.frame(o)
end
M.frame = frame
function M.frameOf(id)
  local it = items.get(id)
  if not it then local o = obj(id) return o and frame(o) end
  local g, r = items.frame(id), it.data
  if not (g and g.x and r and r.at) then return nil end
  local x, y, z = g.x:normalized(), g.y:normalized(), g.z:normalized()
  return { o = g.centre - x * r.at[1] - y * r.at[2] - z * r.at[3], x = x, y = y, z = z }
end
M.meets = setin.meets

-- The middle of where a wheel sits, in the car's own frame.
local function wheelAt(id, w)
  local d = core_vehicle_manager.getVehicleData(id).vdata
  for _, x in pairs(d.wheels or {}) do if x.name == w and x.node1 then return d.nodes[x.node1].pos end end
  for _, section in ipairs({ 'pressureWheels', 'wheels', 'hubWheels', 'hubWheelsTSV', 'hubWheelsTSI' }) do
    for _, row in pairs(type(d[section]) == 'table' and d[section] or {}) do
      if type(row) == 'table' and row.name == w and tonumber(row.node1) and d.nodes[row.node1] then return d.nodes[row.node1].pos end
    end
  end
end
M.wheelAt = wheelAt

-- ... and where the hub is now (world: it hangs on the jack), the middle of its two ends.
function M.hub(id, w)
  local d, o = core_vehicle_manager.getVehicleData(id).vdata, obj(id)
  local function mid(a, b)
    if not (d.nodes[a] and d.nodes[b]) then return nil end
    return (vec3(o:getNodePosition(a)) + vec3(o:getNodePosition(b))) / 2 + vec3(o:getPosition())
  end
  for _, x in pairs(d.wheels or {}) do if x.name == w and x.node1 and x.node2 then return mid(x.node1, x.node2) end end
  for _, section in ipairs({ 'pressureWheels', 'wheels', 'hubWheels', 'hubWheelsTSV', 'hubWheelsTSI' }) do
    for _, row in pairs(type(d[section]) == 'table' and d[section] or {}) do
      if type(row) == 'table' and row.name == w and tonumber(row.node1) and tonumber(row.node2) then return mid(row.node1, row.node2) end
    end
  end
end

local X, Y, Z = { 1, 0, 0 }, { 0, 1, 0 }, { 0, 0, 1 }
-- The meshes of a big thing on a car.
function M.boxMeshes(id, unit)
  if items.get(id) then
    local v, out = core_vehicle_manager.getVehicleData(id), {}
    for _, f in pairs(v and v.vdata and v.vdata.flexbodies or {}) do if f.mesh then out[#out + 1] = f.mesh end end
    return out
  end
  local u, v = listOf(id)[unit], core_vehicle_manager.getVehicleData(id)
  local m = u and v and v.vdata and parts.measure(v.vdata, u)
  return m and m.meshes or nil
end
-- Where the part in your hands goes on the car you look at: { vid, name, f, id (it may be set in: units.place's), pos (you're at its place), grey and why (not
-- now), why (not there) }, or nil: no car.
-- (you may stand on any side of the car: what counts is that you're at it. m from its place, it was once: a gearbox's is in the middle, and the car itself keeps you off that)
local function atCar(camPos, camFwd) return trunk.beside(camPos, camFwd, setin.NEAR_M, setin.TURN) end
local function toLoad(car, e, way, c, half, grey)
  local into = ctx.outing and ctx.outing.lookedInto
  return into ~= nil and into(car) ~= nil and setin.loaded(e, way, c, half, grey)
end
-- (the two reasons for which its place is there, only not yet)
local hangs = { ['Put in the engine first'] = true, ['Bolt on the engine first'] = true }
-- A small part's: where it belongs, or the big thing it belongs to.
local function smallPlace(rec, car, camPos, camFwd)
  local id = car.id
  local f, set = M.frameOf(id), setin.on(id)
  if not f then return nil end
  local out = { vid = id, name = car.name, f = f, bench = car.bench }
  local at, why = smalls.place(id, rec)
  if at and set[at.id] then at, why = nil, 'Another one is already in place' end
  if not at then out.why = why return out end
  local c, h = at.where, rec.half
  if not c then return out end
  local b = (at.big or at.bench) and smalls.boxed(rec) and M.boxOf(id, at.big)
  if b then c, h = b.at, b.half end
  local e, way = places.toCar(f, camPos), { camFwd:dot(f.x), camFwd:dot(f.y), camFwd:dot(f.z) }
  local grey = smalls.stuck(id, at.id)
  if car.off then out.why = M.CLOSER
  elseif car.bench or not toLoad(car, e, way, c, h, grey) then
    for k, x in pairs(at) do out[k] = x end
    out.pos, out.grey = true, grey
    out.why = out.grey
    out.light = b and M.boxMeshes(id, at.big) or nil
  end
  return out
end
local function findPlace(rec, camPos, camFwd)
  local car = atCar(camPos, camFwd)
  if not car then                                        -- (one you look at from farther off: only that it goes there)
    local c = trunk.lookAt(camPos, camFwd, M.FAR_M)
    car = c and { id = c.id, key = c.key, name = c.name, off = true } or nil
  end
  -- (a small part, and a big one on the ground it goes into)
  if rec.piece then
    local lies = smalls.bench(camPos, camFwd)
    local host = lies and items.get(lies).data
    local c = host and smalls.of(lies)
    for _, p in ipairs(c and c.list or {}) do
      if p.kind == require('beamngFishing/trip/pieces').kind(rec.piece).id then return smallPlace(rec, { id = lies, name = M.lower(host.name), bench = true }, camPos, camFwd) end
    end
  end
  if car and trunk.friends(car.id) then return { vid = car.id, name = car.name, f = frame(obj(car.id)), why = trunk.THEIRS } end
  if car and rec.piece and not cars.busy(car.id) then return smallPlace(rec, car, camPos, camFwd) end
  local d = units.byId[rec.unit]
  if not car or not d or cars.busy(car.id) then return nil end
  local id, list = car.id, listOf(car.id)
  local o = obj(id)
  local f, set = frame(o), setin.on(id)
  local out = { vid = id, name = car.name, f = f }
  local want, hub
  if d.wheel then                                        -- (the bare hub nearest to where you look)
    local best
    for w in pairs(units.WHEELS) do
      local u = list['wheel_' .. w]
      local q = u and u.part == '' and not set['wheel_' .. w] and M.hub(id, w)
      if q then
        local rel = q - camPos
        local along = rel:dot(camFwd)
        local miss = along > 0 and (rel - camFwd * along):length() or rel:length() + 1
        if not best or miss < best then best, want, hub = miss, 'wheel_' .. w, q end
      end
    end
  end
  local at, why = units.place(list, rec, want)
  local instead = setin.instead(d, set)
  if instead then at, why = nil, instead end
  -- (are you at its place, and do you look there?)
  local c = hub and places.toCar(f, hub) or rec.model == o:getJBeamFilename() and rec.at or nil
  local e, way = places.toCar(f, camPos), { camFwd:dot(f.x), camFwd:dot(f.y), camFwd:dot(f.z) }
  local grey = at and setin.wait(d, jack.lifted(id), M.shut(id, d.id, rec.at)) or not at and why or nil
  local near = c ~= nil and not car.off and not toLoad(car, e, way, c, rec.half, grey)
  if at then
    if near then
      for k, x in pairs(at) do out[k] = x end
      out.pos, out.grey = true, grey
      out.why = out.grey
    elseif car.off then out.why = M.CLOSER end
  else
    out.why = why
    if near and hangs[why or ''] then out.pos, out.grey = true, why end
  end
  return out
end

-- A click where it shows that it fits, or E: set in. It sits there loose, your hands are free.
local function setIn()
  local id, it = hands.held(hold)
  local at = place
  if not (id and at and at.id and not at.grey) then return end
  local name = it.data.name
  if not setin.set(id, at, at.vid) then return end
  hold.forget()
  sfx.play('clunk', 0.7, 0.9)
  say(name .. ' in place · not bolted on')
  once('setIn', 'Now bolt it on: use the unbolter or hold the left mouse. Not bolted on, it falls out when the car moves.')
  ctx.send()
end

-- (anywhere else the click puts it down, and the right mouse throws it, as any thing: grip.lua)
function hold.press()
  if not (place and place.id and not place.grey) then return false end
  setIn()
end
function hold.carry() return not M.atPlace() end

function M.atPlace() return place ~= nil and place.pos == true and hands.held(hold) ~= nil end

-- What there is to look at with a part in your hands: its place (setin.lua's looker asks).
function M.placing(id)
  local it = items.get(id)
  -- (the gun on a loose one: E is no way to have it in your hands by mistake, nor the gun in the car's boot)
  if it and gun.kinds[it.kind] and gun.loose then
    local i = gun.info()
    return { name = i.name, detail = i.detail, dots = i.dots, keys = {}, use = function() say('To take it out: empty hands, E') end }
  end
  if not (it and it.kind == 'part' and place and place.pos) then return nil end
  if place.grey then return { name = it.data.name, detail = place.why, keys = {} } end
  -- (a small one: which big thing it belongs to, and that another one comes out for it)
  local big = place.big and listOf(place.vid)[place.big]
  return { name = it.data.name, detail = 'Fits the ' .. (big and M.lower(big.name) .. ' of the ' or '') .. place.name .. (place.out and ' · replaces the old one' or ''), keys = { { key = 'LMB', text = 'Put in place' } }, use = setIn }
end

function hold.update(dt, camPos, camFwd)
  local id, it = hands.held(hold)
  if not id then
    if hold.on then hold.on = false hold.forget() end
    return
  end
  if hold.of ~= id then hold.forget() end                -- (another one in your hands from one frame to the next)
  hold.on, hold.of = true, id
  local rec = it.data
  rec.set = nil
  placeIn = placeIn - dt
  if placeIn <= 0 then
    placeIn = M.ASK_S
    local was = place and (tostring(place.id) .. tostring(place.why) .. tostring(place.pos))
    place = not busy and findPlace(rec, camPos, camFwd) or nil
    if was ~= (place and (tostring(place.id) .. tostring(place.why) .. tostring(place.pos))) then ctx.send() end
  end
  -- at its place it goes there by itself, see-through: orange, or grey with the reason. (One in a box stays in your hands: the big thing it goes on lights up)
  setin.light(place and place.pos and place.light and place.vid or nil, place and place.light, place and place.grey and 'no' or 'fits')
  if place and place.pos and not place.light then
    local p, x, y = setin.where(place.vid, place, rec)
    if p then
      setin.tint(id, place.grey and 'no' or 'fits')
      items.setWork(p, y, true, x)
      return
    end
  end
  setin.tint(id, nil)
  -- in both hands: turned as it sits in the car you stand at, else its long side across; low, so that you see over it
  local fwd = vec3(camFwd.x, camFwd.y, 0)
  fwd = fwd:length() > 1e-3 and fwd:normalized() or vec3(0, 1, 0)
  local y
  if place then y = vec3(place.f.y.x, place.f.y.y, 0):normalized() else y = vec3(setin.across(rec.half, fwd.x, fwd.y)) y.z = 0 end
  local x = y:cross(vec3(0, 0, 1))
  local out = setin.span(rec.half, { x.x, x.y }, { y.x, y.y }, fwd.x, fwd.y)
  local g = be:getSurfaceHeightBelow(vec3(camPos.x + fwd.x * (0.4 + out), camPos.y + fwd.y * (0.4 + out), camPos.z))
  local px, py, pz = setin.pose({ camPos.x, camPos.y, camPos.z }, fwd.x, fwd.y, out, rec.half[3], g and g > -1e5 and math.abs(g - camPos.z) < 3 and g or nil)
  -- (one in a box, at the big thing it goes on: held to your right, that's what you want to see)
  if place and place.pos and place.light then
    local by = setin.aside(setin.span(rec.half, { x.x, x.y }, { y.x, y.y }, fwd.y, -fwd.x))
    px, py = px + fwd.y * by, py - fwd.x * by
  end
  items.setWork(vec3(px, py, pz), y, false, x)
  local me = getPlayerVehicle(0)
  local v = me and me:getVelocity()
  if (rec.kg or 0) > setin.HEAVY_KG and v and v:length() > 0.35 then M.spend('jack', dt) end
end

local function offA(r)
  local n = r.from or 'car'
  return 'from ' .. (n:find('^[AEIOU]') and 'an ' or 'a ') .. n
end

function hold.info()
  local _, it = hands.held(hold)
  if not it then return nil end
  local r = it.data
  if place and place.why then return { name = r.name, detail = place.why } end
  return { name = r.name, detail = line(5, parts.told(r.what, r.hp), weight(r.kg or 0), units.scrap(r.cond or 1), r.how, offA(r)), level = r.cond or 1 }
end

-- (one lying there, looked at)
function hold.card(id)
  local it = items.get(id)
  if not (it and it.kind == 'part') then return nil end
  local r = it.data
  return { name = r.name, detail = line(4, parts.told(r.what, r.hp), weight(r.kg or 0), units.scrap(r.cond or 1), offA(r)), level = r.cond or 1 }
end

function hold.keys(id, carrying)
  local it = items.get(id)
  if not (it and it.kind == 'part') then return nil end
  if not carrying then
    local keys = grip.lying()
    if it.data.big then keys[2] = nil end
    return keys
  end
  -- (at its place: a click sets it in, that's said there, or puts it down while something is in the way)
  if M.atPlace() then
    return { { key = place.grey and 'LMB' or 'RMB', text = grip.DOWN, extra = not place.grey or nil }, not it.data.big and { key = 'Z', text = 'Put away', extra = true } or nil }
  end
  return ctx.st().lookCar and { { key = 'E', text = 'Put in car' } } or {}
end

function hold.hud(s) if hands.held(hold) then s.tool = {} end end

function hold.forget()
  items.setWork(nil)
  setin.light(nil)
  if hold.of then setin.tint(hold.of, nil) hold.of = nil end      -- (let go of at its place: itself again)
  place, placeIn = nil, 0
end

------------------------------------------------------------------------------------------
-- the area

M.loose = parts.loose                                  -- (a part for a yard or a barn: parts.lua)

function M.setup(c)
  ctx = c
  jack.setup(c, M)
  stitch.setup(c, M)
  setin.setup(c, M)
  smalls.setup(c, M)
  hands.looker(setin.looker)
  hands.looker(setin.beside)
  for _, t in ipairs({ gun, hold, jack.tool, stitch.tool }) do hands.register(t) end
  hands.looker(jack.looker)
  c.on('carOn', function(id, rec) jack.back(id, rec) end)
end

function M.start() jack.start() setin.start() end
function M.slow(dt) setin.slow(dt) end

function M.stop()
  for _, t in ipairs({ gun, hold, jack.tool, stitch.tool }) do if t.forget then t.forget() end end
  jack.stop()
  setin.stop()
  wears, lists, aimed, asked, work, place, busy = {}, {}, nil, nil, nil, nil, false
  bolted, want, inner = nil, nil, {}
  unwritten, tolay = {}, {}
  smalls.forget()
  cars.clear()
end

-- (not in the middle of a bolt: the car is asked then, and for a moment it can't be worked on)
local function writing(dt)
  for id, t in pairs(unwritten) do
    unwritten[id] = t - dt
    if not obj(id) then unwritten[id] = nil
    elseif t <= dt and not down and not cars.busy(id) then
      unwritten[id] = nil
      cars.read(id, function() if ctx.touch then ctx.touch() end end)
    end
  end
end

function M.update(dt, pl)
  cars.update(dt)
  writing(dt)
  laying(dt)
  jack.update(dt, pl)
  setin.update(dt)
end

M.onJbeamLoadingPhase1 = cars.onJbeamLoadingPhase1
M.onJbeamLoadingPhase2 = cars.onJbeamLoadingPhase2
function M.onBeamNGEarthRebased() jack.rebased() setin.rebased() cars.rebased() end
-- (into a car somebody has had apart: it says what's missing)
function M.onVehicleSwitched(_, id)
  local o = id and id ~= -1 and obj(id)
  if not o or not trunk.usable(o) or trunk.friends(id) then return end
  local s = setin.warn(id) or units.lacks(cars.units(id)) or smalls.lacks(id)
  if s then say(s) end
end
function M.onInstabilityDetected(id, ret) cars.unstable(id, ret) end
function M.onVehicleDestroyed(id)
  lists[id], wears[id] = nil, nil
  jack.gone(id)
end

M.cars, M.jack = cars, jack
M.dev = { findPlace = findPlace, cars = cars, setin = setin, smalls = smalls, units = units, jack = jack, stitch = stitch, parts = parts, takeOff = function(...) return M.takeOff(...) end, fit = function(...) return M.fit(...) end,
  aimed = function() return aimed end, bolted = function() return bolted end, through = through, last = function() return M.last end, place = function() return place end, list = listOf, lay = function(...) return M.lay(...) end,
  how = function(id, u) return M.how(id, listOf(id)[u]) end, writing = writing, ctx = function(c) ctx = c end }

return M
