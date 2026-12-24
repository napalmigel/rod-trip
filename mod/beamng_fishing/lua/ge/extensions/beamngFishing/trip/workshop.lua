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
local stitch = require('beamngFishing/trip/stitch')
local items = require('beamngFishing/items')
local hands = require('beamngFishing/hands')
local trunk = require('beamngFishing/trunk')
local places = require('beamngFishing/places')
local sfx = require('beamngFishing/sfx')

local M = {}

M.REACH = 3.0               -- m from the eyes: what's farther isn't looked at
M.CAR_M = 2.3               -- m from the eyes to a car's side: near enough to work on it
M.ARM = 2.2                 -- m the unbolter reaches
M.FIT_M = 2.6               -- m from the eyes to a part's place: near enough to put it on
M.NEAR_K, M.OUT_M = 0.8, 0.12 -- a part near its place is held so far along the way there from your eyes, and so many m out of it
M.FIT_X = 0.7               -- putting it on takes so much of what taking it off does
M.ASK_S = 0.12              -- s between looks
M.WEAR_S = 2.5              -- s between looks at a car's damage
M.CARRY_KG = 80             -- kg: heavier, a thing isn't carried but dragged over the ground
M.DRAG_M = 1.25             -- m ahead of you a dragged thing's middle is
M.ROUND = 0.9               -- rad at a time it's pulled round you, when you turn away from it
M.REST = { 0.26, 0.74, -0.25 }  -- m to the right, ahead, up: where a tool is held when it isn't working
M.TIP = { 0, 0.156, 0.107 } -- m from the middle of the unbolter's box to its socket's mouth
M.SHAKE_M, M.SHAKE_HZ = 0.012, 9
M.BOLT_S = 0.62             -- s a bolt takes: it runs, it catches, it drops
M.STONES = '/art/sound/skid_gravel2.ogg'      -- under a part that's dragged, slowed down: the game's own ...
M.STONES_VOL = 0.09         -- ... and hardly there: louder, it's a car sliding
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
  lists[id], wears[id] = nil, nil
  for k in pairs(M.seats or {}) do if k:sub(1, #tostring(id)) == tostring(id) then M.seats[k] = nil end end
end

-- Why a unit of a car can't come off now, or nil. (What sits on what is looked up once for a car as it is.)
M.seats = {}
local seats = M.seats       -- vehicle id .. unit .. other -> true or false
function M.stuck(id, unit)
  local list = listOf(id)
  if (cars.of(id) or {}).owner == 'lent' then return "It's only lent to you: leave it whole" end
  return units.stuck(list, unit, jack.lifted(id), function(other)
    local key = id .. unit .. other
    if seats[key] == nil then seats[key] = parts.joints(core_vehicle_manager.getVehicleData(id).vdata, list[unit], list[other]) >= 2 end
    return seats[key]
  end)
end

-- What's under the bonnet, and that's shut: why it can't come off or go in, or nil.
function M.shut(id, unit)
  if unit ~= 'engine' and unit ~= 'radiator' then return nil end
  local fl = ctx.area and ctx.area('fluids')
  local l = fl and fl.lids and fl.lids.get and fl.lids.get(id, 'engine')
  if l and l.state == 'shut' then return l.id == 'bonnet' and 'Open the bonnet first' or 'Open the lid over it first' end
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
function M.how(id, u)
  local e, flat = hurtOf(id, u)
  if u.wheel then e = nil end
  local cond, hurt = M.state(condOf(id, u.id), e)
  if flat then cond = math.min(cond, 0.15) end
  local words = { units.percent(cond) .. ', ' .. units.word(cond) }
  if flat then words[#words + 1] = 'flat' end
  if e and e[2] > 3 then words[#words + 1] = 'torn' elseif hurt > 0.15 then words[#words + 1] = 'bent' end
  return cond, table.concat(words, ' · ')
end

-- What a unit is as a thing: its record, from the car it's on.
function M.partOf(id, u, without)
  local v = core_vehicle_manager.getVehicleData(id)
  local o = obj(id)
  local cond, how = M.how(id, u)
  local _, known = condOf(id, u.id)
  local rec = parts.make(v.vdata, u, o:getJBeamFilename(), { cond = cond, km = known and known.km or (cars.of(id) or {}).km,
    from = known and known.from or trunk.car(o).name, paints = v.config.paints and deepcopy(v.config.paints) or nil,
    without = without })
  if rec then rec.how = how:match('· (.+)$') end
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
local function besides(id, list)
  local o = obj(id)
  if not (o and o.getSpawnWorldOOBB) then return {} end
  local f, bb = M.frame(o), o:getSpawnWorldOOBB()
  local c, h = places.toCar(f, bb:getCenter()), bb:getHalfExtents()
  local taken = {}
  local function stands(p, hx, hy) local q = places.toCar(f, p) taken[#taken + 1] = { q[1], q[2], hx, hy } end
  stands(core_camera.getPosition(), 0.4, 0.4)
  for i = 0, be:getObjectCount() - 1 do
    local x = be:getObject(i)
    if x and x:getId() ~= id and trunk.usable(x) then
      local b = x:getSpawnWorldOOBB()
      local e, ax, ay = b:getHalfExtents(), vec3(b:getAxis(0)), vec3(b:getAxis(1))
      if (vec3(b:getCenter()) - f.o):length() < 14 then
        stands(b:getCenter(), math.abs(ax:dot(f.x)) * e.x + math.abs(ay:dot(f.x)) * e.y, math.abs(ax:dot(f.y)) * e.x + math.abs(ay:dot(f.y)) * e.y)
      end
    end
  end
  for iid in pairs(items.all()) do
    local g = items.frame(iid)
    if g and (g.centre - f.o):length() < 10 then
      local e = (items.get(iid).data or {}).half or { 0.25, 0.25, 0.25 }
      local r = math.max(e[1], e[2])                     -- (whichever way it lies)
      stands(g.centre, r, r)
    end
  end
  local boxes = {}
  for i, p in ipairs(list) do boxes[i] = { p.at[1], p.at[2], p.half[1], p.half[2] } end
  local function ground(p) local g = be:getSurfaceHeightBelow(vec3(p.x, p.y, bb:getCenter().z + 0.3)) return g and g > -1e5 and g or nil end
  local mid = vec3(bb:getCenter())
  local floor = ground(mid) or mid.z - h.z
  local function world(x, y) return places.toWorld(f, { x, y, c[3] }) end
  local spots = parts.layout(boxes, { x = c[1], y = c[2], hx = h.x, hy = h.y }, taken, taken[1][1] >= c[1] and 1 or -1, function(x, y)
    local p = world(x, y)
    local g = ground(p)
    if not g or math.abs(g - floor) > M.STEP_M then return false end
    local from, to = vec3(mid.x, mid.y, floor + 0.5), vec3(p.x, p.y, floor + 0.5)
    local d = to - from
    return not castRayStatic or castRayStatic(from, d:normalized(), d:length()) >= d:length() - 0.01        -- (no wall between)
  end)
  local out = {}
  for i, s in ipairs(spots) do
    if s then
      local p = world(s[1], s[2])
      out[i] = { vec3(p.x, p.y, (ground(p) or floor) + list[i].half[3] + 0.08), vec3(-f.y.x, -f.y.y, 0):normalized() }
    else out[i] = false end
  end
  return out
end

-- A part (its record) as a thing in the world, yours: at a point, its front the way of dir; nil: beside you. Its item id and its record. later: in a
-- moment (several at once would freeze the game for as many moments), its record is yours at once.
M.LAY_S = 0.12
local tolay = {}
local function laying(dt)
  local l = tolay[1]
  if not l then return end
  l.wait = l.wait - dt
  if l.wait > 0 or not items.canSpawn() then return end
  table.remove(tolay, 1)
  if not items.spawn('part', l.rec, l.at or spot(l.rec.half), l.dir or vec3(0, 1, 0), true) then
    l.wait = 1                                           -- (it's not lost: tried again; and in the bag's keeping till then)
    tolay[#tolay + 1] = l
  end
end
function M.lay(part, at, dir, later)
  local p = ctx.P()
  local rec = require('beamngFishing/profile').record(p, 'camp', 'part')
  for k, x in pairs(part) do if k ~= 'key' then rec[k] = x end end
  local fwd = core_camera.getForward()
  dir = dir or vec3(fwd.x, fwd.y, 0):normalized()
  local id = not later and items.spawn('part', rec, at or spot(rec.half), dir, true) or nil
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
  if busy or cars.busy(id) then done(nil, 'One thing at a time') return false end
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
  if not part then done(nil, 'There is nothing to take hold of') return false end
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
    local at = units.byId[unit].beside and besides(id, all) or {}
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
    if m and #m.meshes > 0 then return cars.hide(id, u, m.meshes, came) end
  end
  local change = { cut = cut, lift = jack.height(id), ease = units.byId[unit].heavy }
  if u.wheel then change.gone = { [u.wheel] = true } else change.parts = { [u.path] = '' } end
  cars.rebuild(id, change, came)
  return true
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
  if d.jack and not jack.lifted(id) then done(false, 'The car stands there: jack it up first') return false end
  if busy or cars.busy(id) then done(false, 'One thing at a time') return false end
  busy = true
  local change = { lift = jack.height(id), add = { brings(part, at) }, ease = d.heavy }
  if at.tree then change.parts = { [at.path] = at.tree } end
  if at.wheel then change.gone = { [at.wheel] = false } end
  -- (out of your hands now, not when it's on: the new one comes where this one is held, and they'd push each other)
  local dir = item and items.get(item) and items.frame(item)
  if dir then items.remove(item) end
  local function on(ok, a)
    busy = false
    M.changed(id)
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
  cars.rebuild(id, change, on)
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

local function insides(id)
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
  if a and a.unit and a.unit.part ~= '' then all[1] = a.unit.id end
  for _, x in ipairs(ids) do if x ~= all[1] then all[#all + 1] = x end end
  if #all == 0 then return a end
  local got
  for _, x in ipairs(all) do if x == want then got = x end end
  if not got then want, got = nil, all[1] end
  local t = far[got] or a and a.far or 0
  local p = eye + way * t
  local b = a or { x = p.x, y = p.y, z = p.z, nx = -way.x, ny = -way.y, nz = -way.z }
  return { id = id, name = trunk.car(o).name, theirs = trunk.own ~= nil and not trunk.own(id), far = a and a.far or t, x = b.x, y = b.y, z = b.z, nx = b.nx, ny = b.ny, nz = b.nz,
    unit = list[got], all = all }
end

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
  bolted = through(id, aimed)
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
  local pos = camPos + right * M.REST[1] + camFwd * M.REST[2] + up * M.REST[3]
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

M.gun = { kinds = { unbolter = true } }
local gun = M.gun

function gun.press() down, told = true, nil end
function gun.release() down, told, work = false, nil, nil end

-- The next (dir 1) of those that sit behind each other where the gun is aimed, or nil.
local function nextOf(dir)
  local all = bolted and not bolted.theirs and bolted.all
  if not all or #all < 2 or not bolted.unit then return nil end
  for i, x in ipairs(all) do
    if x == bolted.unit.id then return listOf(bolted.id)[all[(i - 1 + (dir or 1)) % #all + 1]] end
  end
end

local function reachable() return bolted ~= nil and bolted.unit ~= nil and not bolted.theirs and bolted.far <= M.ARM and bolted.unit.part ~= '' end

local function off(at)
  local u, id = at.unit, at.id
  sfx.play('clunk')
  M.takeOff(id, u.id, function(part, item, more)
    if not part then say(tostring(item), 'fail') return end
    local names = {}
    for i, x in ipairs(more or {}) do names[i] = x.name:lower() end
    say(string.format('%s off · %s, %s%s', part.name, ctx.weightText(part.kg), units.word(part.cond), #names > 0 and ' · with it: ' .. table.concat(names, ', ') or ''))
    once('partOff', part.kg > M.CARRY_KG and 'It lies beside you. Too heavy to carry: the left mouse drags it.'
      or 'It lies beside you. The left mouse picks it up, E at a boot packs it.')
  end)
end

function gun.update(dt, camPos, camFwd)
  if not hands.held(gun) then
    if gun.on then gun.on = false gun.forget() end
    return
  end
  gun.on = true
  M.look(dt, camPos, camFwd)
  local at = reachable() and bolted or nil
  local running = false
  if down and at and not busy and not cars.busy(at.id) then
    local why = M.stuck(at.id, at.unit.id) or M.shut(at.id, at.unit.id)
    if why then
      if told ~= at.unit.id then told = at.unit.id say(why, 'fail') end
      work = nil
    elseif not M.spend('gun', dt) then
      if not told then told = true say('No charge left in you for it', 'fail') end
    else
      local key = at.id .. at.unit.id
      if not work or work.key ~= key then work = { key = key, t = 0, of = units.byId[at.unit.id].bolts } end
      work.t = work.t + dt
      running = true
      local n = math.floor(work.t / M.BOLT_S)
      if n ~= work.n then work.n = n sfx.play('bolt', 0.7, 0.9 + 0.2 * math.random()) end
      local k = (work.t % M.BOLT_S) / M.BOLT_S
      -- (it hammers till the nut gives, then spins it off its thread)
      if k < M.SPIN_K then sfx.loop('unbolter', 'impactgun', { near = true, volume = 0.62, pitch = 0.94 + 0.08 * k / M.SPIN_K + 0.03 * (n % 3 - 1) })
      else sfx.loop('unbolterSpin', 'gunspin', { near = true, volume = 0.42, pitch = 0.92 + 0.45 * (k - M.SPIN_K) / (1 - M.SPIN_K) }) end
      if work.t >= work.of then
        work, down = nil, false
        off(at)
      end
    end
  elseif not down then work = nil end
  M.pose(camPos, camFwd, M.TIP, down and at, running, dt)
end

function gun.info()
  if not bolted then return { name = 'Unbolter', detail = busy and 'Off it comes...' or 'Aim it at what should come off' } end
  if bolted.theirs then return { name = bolted.name, detail = 'Not your car' } end
  local u = bolted.unit
  if not u then return { name = bolted.name, detail = 'The body: nothing to unbolt here' } end
  if u.part == '' then return { name = u.name, detail = 'Gone' } end
  local _, how = M.how(bolted.id, u)
  local v = parts.TELLS[u.id] and core_vehicle_manager.getVehicleData(bolted.id)
  local what = v and parts.told(parts.tells(v.vdata, u))
  return { name = u.name, detail = (what and what .. ' · ' or '') .. how .. (bolted.far > M.ARM and ' · step closer' or '') }
end

function gun.keys(id, carrying)
  local it = items.get(id)
  if not (it and it.kind == 'unbolter') then return nil end
  if not carrying then return { { key = 'LMB', text = 'Pick it up' }, { key = 'E', text = 'Take' } } end
  local keys = {}
  if reachable() then
    local why = M.stuck(bolted.id, bolted.unit.id) or M.shut(bolted.id, bolted.unit.id)
    keys[1] = why and { key = '', text = why } or { key = 'LMB', text = work and 'keep holding' or 'hold: take it off' }
  end
  local next = nextOf()
  if next then keys[#keys + 1] = { key = 'MW', text = 'behind it: ' .. next.name:lower() } end
  local more = keys[1] ~= nil
  keys[#keys + 1] = { key = 'RMB', text = 'Put it down', extra = more }
  keys[#keys + 1] = { key = 'Z', text = 'Put it away', extra = more }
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
  if hands.held(gun) then s.tool = { out = work and math.min(1, work.t / work.of) or nil } end
end

function gun.forget()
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

-- Where on the car looked at the part goes, or why it doesn't.
local function findPlace(rec, camPos, camFwd)
  local car = trunk.lookAt(camPos, camFwd, M.CAR_M)
  if not car or cars.busy(car.id) then return nil end
  local o, list = obj(car.id), listOf(car.id)
  local f = frame(o)
  local d = units.byId[rec.unit]
  if not d then return nil end
  local want, pos
  if d.wheel then                                      -- (the bare hub nearest to where you look)
    local best
    for w in pairs(units.WHEELS) do
      local u = list['wheel_' .. w]
      local p = u and u.part == '' and wheelAt(car.id, w)
      if p then
        local q = places.toWorld(f, { p.x, p.y, p.z })
        local rel = q - camPos
        local along = rel:dot(camFwd)
        local miss = (rel - camFwd * along):length()
        if along > 0 and (not best or miss < best) then best, want, pos = miss, 'wheel_' .. w, q end
      end
    end
  end
  local at, why = units.place(list, rec, want)
  if not at then return { why = why, vid = car.id, name = car.name } end
  pos = pos or places.toWorld(f, rec.at)
  if (pos - camPos):length() > M.FIT_M + math.max(rec.half[1], rec.half[2]) then
    return { why = 'Its place is over there: go closer', far = true, vid = car.id, name = car.name, pos = pos, f = f }
  end
  -- (out of the car, toward you, level)
  local out = vec3(camPos.x - pos.x, camPos.y - pos.y, 0)
  at.vid, at.name, at.pos, at.f, at.out = car.id, car.name, pos, f, out:length() > 1e-3 and out:normalized() or vec3(0, 0, 1)
  return at
end

local function heavy(rec) return (rec.kg or 0) > M.CARRY_KG end

-- (near its place it turns by itself, a heavy one is dragged; else as you like)
function hold.turns()
  local _, it = hands.held(hold)
  return it ~= nil and not heavy(it.data) and not (place and place.id)
end

function hold.press() down, told = true, nil end
function hold.release() down, told, work = false, nil, nil end

function hold.update(dt, camPos, camFwd)
  local id, it = hands.held(hold)
  if not id then
    if hold.on then hold.on = false hold.forget() end
    return
  end
  hold.on = true
  local rec = it.data
  placeIn = placeIn - dt
  if placeIn <= 0 then
    placeIn = M.ASK_S
    local was = place and (place.id or place.why)
    place = not busy and findPlace(rec, camPos, camFwd) or nil
    if was ~= (place and (place.id or place.why)) then ctx.send() end
  end
  -- (too heavy for your arms: over the ground, after you)
  if heavy(rec) then
    local f = vec3(camFwd.x, camFwd.y, 0):normalized()
    local fr = items.frame(id)
    -- (round you, not through you)
    local way = f
    if fr then
      local a, b = math.atan2(fr.centre.y - camPos.y, fr.centre.x - camPos.x), math.atan2(f.y, f.x)
      local d = (b - a + math.pi) % (2 * math.pi) - math.pi
      if math.abs(d) > M.ROUND then
        a = a + (d > 0 and M.ROUND or -M.ROUND)
        way = vec3(math.cos(a), math.sin(a), 0)
      end
    end
    local p = camPos + way * (M.DRAG_M + math.max(rec.half[1], rec.half[2]) * 0.5)
    local down = castRayStatic and castRayStatic(vec3(p.x, p.y, camPos.z), vec3(0, 0, -1), 6) or 6     -- (the ground's: not its own top)
    p = vec3(p.x, p.y, camPos.z - (down < 6 and down or 1.4) + rec.half[3] + 0.04)
    local v = fr and hold.last and (fr.centre - hold.last):length() / math.max(1e-3, dt) or 0
    hold.last = fr and fr.centre
    if v > 0.35 then
      sfx.loop('drag', M.STONES, { near = true, volume = math.min(M.STONES_VOL, 0.6 * M.STONES_VOL * v), pitch = 0.66 + 0.06 * math.min(2, v) })
      M.spend('jack', dt)
    end
    items.setWork(p, f, true)
  elseif place and place.id then
    -- (near its place it turns the way it goes on, and comes toward it: not into it)
    local to = place.pos - camPos
    local q = camPos + to * math.min(1, M.NEAR_K) + place.out * M.OUT_M
    items.setWork(q, place.f.y)
  else items.setWork(nil) end
  if down and place and place.id and not busy then
    local d = units.byId[place.id]
    if d.jack and not jack.lifted(place.vid) then
      if not told then told = true say('The car stands there: jack it up first', 'fail') end
      return
    end
    local key = place.vid .. place.id
    if not work or work.key ~= key then work = { key = key, t = 0, of = d.bolts * M.FIT_X } end
    work.t = work.t + dt
    local n = math.floor(work.t / 0.45)
    if n ~= work.n then work.n = n sfx.play('ratchet', 0.7, 0.9 + 0.2 * math.random()) end
    if work.t >= work.of then
      local at = place
      work, down, place = nil, false, nil
      sfx.play('clunk', 1, 0.85)
      M.fit(at.vid, rec, at, id, function(ok, why)
        if not ok then say(tostring(why), 'fail') return end
        say(string.format('%s on the %s', rec.name, at.name))
      end)
    end
  elseif down and place and place.why and told ~= place.why then
    told = place.why
    say(place.why, 'fail')
  elseif not down then work = nil end
end

-- The part's place on the car: its box there.
function hold.draw()
  local _, it = hands.held(hold)
  if not (it and place and place.pos and debugDrawer) then return end
  local h, f = it.data.half, place.f
  local ink = place.id and ColorF(1, 0.62, 0.22, 0.75) or ColorF(0.8, 0.8, 0.8, 0.35)
  local c = {}
  for i = 0, 7 do
    local x, y, z = i % 2 * 2 - 1, math.floor(i / 2) % 2 * 2 - 1, math.floor(i / 4) * 2 - 1
    c[i] = place.pos + f.x * (x * h[1]) + f.y * (y * h[2]) + f.z * (z * h[3])
  end
  for _, e in ipairs({ { 0, 1 }, { 2, 3 }, { 4, 5 }, { 6, 7 }, { 0, 2 }, { 1, 3 }, { 4, 6 }, { 5, 7 }, { 0, 4 }, { 1, 5 }, { 2, 6 }, { 3, 7 } }) do
    debugDrawer:drawCylinder(c[e[1]], c[e[2]], 0.004, ink, false)
  end
end

local function offA(r)
  local n = r.from or 'car'
  return ' · off ' .. (n:find('^[AEIOU]') and 'an ' or 'a ') .. n
end

function hold.info()
  local _, it = hands.held(hold)
  if not it then return nil end
  local r = it.data
  local what = parts.told(r.what, r.hp)
  local d = (what and what .. ' · ' or '') .. ctx.weightText(r.kg or 0) .. ' · ' .. units.word(r.cond or 1) .. (r.how and ', ' .. r.how or '')
  if place and place.id then return { name = r.name, detail = d .. ' · goes on the ' .. place.name } end
  if place and place.why then return { name = r.name, detail = place.why } end
  return { name = r.name, detail = d .. offA(r) }
end

-- (one lying there, looked at)
function hold.card(id)
  local it = items.get(id)
  if not (it and it.kind == 'part') then return nil end
  local r = it.data
  local what = parts.told(r.what, r.hp)
  return { name = r.name, detail = (what and what .. ' · ' or '') .. ctx.weightText(r.kg or 0) .. ' · ' .. units.word(r.cond or 1) .. offA(r) }
end

function hold.keys(id, carrying)
  local it = items.get(id)
  if not (it and it.kind == 'part') then return nil end
  local big = heavy(it.data)
  if not carrying then
    local keys = { { key = 'LMB', text = big and 'Drag it' or 'Pick it up' } }
    if not it.data.big then keys[2] = { key = 'E', text = 'Take' } end
    return keys
  end
  local keys = {}
  if place and place.id then keys[1] = { key = 'LMB', text = work and 'keep holding' or 'hold: fit it' } end
  local more = keys[1] ~= nil
  keys[#keys + 1] = { key = 'RMB', text = big and 'Let go' or 'Put it down', extra = more }
  if ctx.st().lookCar then keys[#keys + 1] = { key = 'E', text = 'Into the car', extra = more } end
  if not it.data.big then keys[#keys + 1] = { key = 'Z', text = 'Put it away', extra = more } end
  if hold.turns() then
    keys[#keys + 1] = { key = 'R', text = '+ mouse: turn', extra = true }
    keys[#keys + 1] = { key = 'MW', text = 'nearer / farther', extra = true }
  end
  return keys
end

function hold.hud(s)
  if hands.held(hold) and place and place.id then s.tool = { out = work and math.min(1, work.t / work.of) or nil } end
end

function hold.forget()
  items.setWork(nil)
  place, down, work, placeIn, hold.last = nil, false, nil, 0, nil
end

------------------------------------------------------------------------------------------
-- the area

M.loose = parts.loose                                  -- (a part for a yard or a barn: parts.lua)

function M.setup(c)
  ctx = c
  jack.setup(c, M)
  stitch.setup(c, M)
  for _, t in ipairs({ gun, hold, jack.tool, stitch.tool }) do hands.register(t) end
  hands.looker(jack.looker)
  c.on('carOn', function(id, rec) jack.back(id, rec) end)
end

function M.start() jack.start() end

function M.stop()
  for _, t in ipairs({ gun, hold, jack.tool, stitch.tool }) do if t.forget then t.forget() end end
  jack.stop()
  wears, lists, aimed, asked, work, place, busy = {}, {}, nil, nil, nil, nil, false
  bolted, want, inner = nil, nil, {}
  unwritten, tolay = {}, {}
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
end

M.onJbeamLoadingPhase1 = cars.onJbeamLoadingPhase1
M.onJbeamLoadingPhase2 = cars.onJbeamLoadingPhase2
function M.onBeamNGEarthRebased() jack.rebased() end
-- (into a car somebody has had apart: it says what's missing)
function M.onVehicleSwitched(_, id)
  local o = id and id ~= -1 and obj(id)
  if not o or not trunk.usable(o) then return end
  local s = units.lacks(cars.units(id))
  if s then say(s) end
end
function M.onInstabilityDetected(id, ret) cars.unstable(id, ret) end
function M.onVehicleDestroyed(id)
  lists[id], wears[id] = nil, nil
  jack.gone(id)
end

M.dev = { cars = cars, units = units, jack = jack, stitch = stitch, parts = parts, takeOff = function(...) return M.takeOff(...) end, fit = function(...) return M.fit(...) end,
  aimed = function() return aimed end, bolted = function() return bolted end, through = through, last = function() return M.last end, place = function() return place end, list = listOf, lay = function(...) return M.lay(...) end,
  how = function(id, u) return M.how(id, listOf(id)[u]) end, writing = writing, ctx = function(c) ctx = c end }

return M
