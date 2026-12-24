-- The outing round the fishing: the car you pack (stow.lua, trunk.lua), the boat you fish from (boat.lua) and the goals
-- you meet on the way (goals.lua). core.lua hands over what it knows of the player (setup's cx) and calls in here from
-- its look, its keys, its frame and its HUD; what's written on st (core's state) here: lookCar, lookBoat, hauling.
local M = {}
local gear = require('beamngFishing/gear')
local items = require('beamngFishing/items')
local boat = require('beamngFishing/boat')
local trunk = require('beamngFishing/trunk')
local sight = require('beamngFishing/sight')
local places = require('beamngFishing/places')
local grids = require('beamngFishing/grids')
local visuals = require('beamngFishing/visuals')
local stow = require('beamngFishing/stow')
local goals = require('beamngFishing/goals')
local profile = require('beamngFishing/profile')
local containers = require('beamngFishing/containers')
local camp = require('beamngFishing/camp')
local locate = require('beamngFishing/locate')
local freshness = require('beamngFishing/freshness')
local sfx = require('beamngFishing/sfx')
local rig = require('beamngFishing/rig')

M.HAUL_M = 1.4              -- m in front of you your hands are when you drag the boat ...
M.HAUL_Z = 0.75             -- ... and how high
M.TOAST_S = 6               -- s a goal reached stays on screen ...
M.TOAST_NEXT_S = 3.5        -- ... or so many with another waiting behind it (a contest won, the goal that meets)
M.PUMP_PITCH = 0.55         -- the pump's strokes: the cast's whoosh, this much lower
M.PACKED_M = 60              -- m: things packed in a car this near are drawn in it
M.PICK_M = 2.6               -- m: ... and picked out with the eyes from this near
M.STEP_OUT_SPEED = 1.8      -- m/s: faster, you don't step out of the boat
M.BOAT_MAP = 'BeamNGFishingBoat'
M.CAR_MAP = 'BeamNGFishingCar'
-- (F's own action, off while seated in the boat: getting out the game's way puts you in the water beside it)
M.EXIT_GROUP = 'beamngFishingBoatExit'

local cx                    -- core.lua's: { P, save, st (a function), send, player, probe, readWater, water, wind, setMap,
                            --   weightText, loadText, drop (sets gear down), distText, hint, seen (once-only hints) }
local pickAt = {}           -- car key -> which of its things the wheel stands at
local carIds = {}           -- car key -> the vehicle its things are in (of several of a model, the one used last)
local toast, toastAt = nil, 0
local waiting = {}          -- the toasts behind it, in turn
local clock = 0
local exitBlocked = nil     -- (nil: not told the game yet)

function M.setup(c)
  cx = c
  boat.setHooks({ water = c.water, probe = c.probe, quality = c.readWater, wind = c.wind })
  items.setDeck(M.onDeck)
end

local function banner(text, sound)
  cx.st().banner = text
  if sound then sfx.play(sound) end
  cx.send()
end

------------------------------------------------------------------------------------------
-- goals

local function say(t)
  if toast then waiting[#waiting + 1] = t return end
  toast, toastAt = t, clock
end

local function reached(list, sum)
  if #list == 0 then return end
  local titles = {}
  for _, g in ipairs(list) do titles[#titles + 1] = g.title end
  say({ title = #list > 3 and string.format('%d goals', #list) or table.concat(titles, ' · '), pay = sum })
  cx.save()
  sfx.play('goal')
  cx.send()
end

-- Something else to say as a goal reached is said: a title, the money it brought (0: none), the line over it.
function M.toast(title, pay, tag)
  say({ title = title, pay = pay, tag = tag })
  cx.send()
end

-- Something a goal may be about happened (goals.lua's events), or the totals changed (no name).
function M.note(event)
  if event then reached(goals.note(cx.P(), event)) else reached(goals.settle(cx.P())) end
end

-- What a catch was made with, for the goals: how = { afloat, troll, lure, rest, night }.
function M.caught(how)
  for _, k in ipairs({ 'afloat', 'troll', 'lure', 'rest', 'night' }) do if how and how[k] then M.note(k) end end
  M.note()
end

-- A catch sold (c: its record, q: market.quote's).
function M.sold(c, q)
  M.note('sold')
  if q and q.order then M.note('order') end
  if q and q.away then M.note('far') end
  if (c.alive or 0) > 0 and not c.junk then M.note('alive') end
end

function M.goalsView()
  local p = cx.P()
  local list, done, all = goals.next(p)
  local out = { done = done, all = all, next = {} }
  for i, g in ipairs(list) do
    local n, of = goals.progress(p, g)
    out.next[i] = { title = g.title, text = g.text, pay = goals.pay(cx.P(), g), n = math.floor(n * 10 + 0.5) / 10, of = of }
  end
  return out
end

------------------------------------------------------------------------------------------
-- the car

-- An item of the world as stow.lua keeps it.
function M.thingOf(it)
  if containers.isBox(it.kind) then return { kind = it.kind } end
  if it.kind == 'fish' then return { kind = 'fish', c = it.data } end
  return { kind = 'gear', rec = it.data }
end

local function detail(p, t)
  if containers.isBox(t.kind) then
    return cx.loadText(profile.boxLoad(p, t.kind), profile.boxSpec(p, t.kind).cap)
  elseif t.kind == 'fish' then
    local g = freshness.grade(t.c)
    return cx.weightText(t.c.kg) .. (g and (', ' .. g:lower()) or '')
  end
end

local function picked(car)
  local n = #stow.things(cx.P(), car.key)
  local i = math.max(1, math.min(n, pickAt[car.key] or n))
  local open = n > 0 and M.open(car) or nil
  if open then                                           -- (a trip's: only what lies where you can reach in)
    local can = {}
    for k, t in ipairs(stow.things(cx.P(), car.key)) do if (t.slot and open[t.slot.c]) or (not t.slot and next(open)) then can[#can + 1] = k end end
    local at = #can
    for k, idx in ipairs(can) do if idx == i then at = k end end
    return can[at] or 0, #can, at, can
  end
  return i, n, i
end

-- The vehicle a car's things (key) are in, or nil: not in the world.
local function vehicleOf(key, pos)
  local o = carIds[key] and be:getObjectByID(carIds[key])
  if o and o.getJBeamFilename and trunk.keyOf(o) == key then return o end
  o = trunk.find(key, pos)
  carIds[key] = o and o:getId() or nil
  return o
end

-- Every thing in a car in its place there (its zones: places.lua).
local function arrange(key, o)
  local car = (cx.P().cars or {})[key]
  if car and o then
    local comps = M.compartments(o)
    local settled = grids.settle(car, comps)
    if places.arrange(car, places.zones(o), function(t) return grids.zonesOf(comps, t) end) or settled then cx.save() end
  end
  return car
end

-- A car's compartments (grids.lua), o: the vehicle.
function M.compartments(o)
  return grids.compartments(places.zones(o), trunk.car(o).room)
end

-- Which of a car's compartments you can reach into now ({ boot = true, ... }; nil: all: sight.lua, in a trip).
function M.open(car)
  if not sight.on() then return nil end
  local o = be:getObjectByID(car.id)
  return o and sight.open(car, M.compartments(o), stow.things(cx.P(), car.key)) or nil
end
-- (those of them you can, of a list)
local function reachable(car, comps)
  local open = M.open(car)
  if not open then return comps end
  local out = {}
  for _, c in ipairs(comps) do if open[c.id] then out[#out + 1] = c end end
  return out
end
M.SHUT = 'It is shut: open a door or a lid first'
M.WORKS = { unbolter = true, stitcher = true, jack = true, part = true }      -- what's held at a car to work on it, not to pack it

-- Is one of your cars where you look, within reach?
function M.carAhead(camPos, camFwd) return trunk.lookAt(camPos, camFwd) ~= nil end

-- The compartments of a car (trunk.lua's), its things settled in them; nil: it isn't there.
function M.gridsOf(car)
  local o = be:getObjectByID(car.id)
  if not o then return nil end
  arrange(car.key, o)
  return M.compartments(o)
end

-- How full it is, in per cent of its cells.
function M.fullness(car)
  local o = be:getObjectByID(car.id)
  return o and math.floor(100 * grids.full((cx.P().cars or {})[car.key], M.compartments(o)) + 0.5) or 0
end

-- The i-th thing in a car to other cells of it (want: grids.find's): true, or false and why.
function M.shift(car, i, want)
  local o, own = be:getObjectByID(car.id), (cx.P().cars or {})[car.key]
  local t = own and own.things[tonumber(i) or 0]
  if not (o and t) then return false, 'It is not there any more' end
  local slot, why = grids.find(own, M.compartments(o), t, want)
  if not slot and want and t.slot and t.slot.c ~= want.c then slot = grids.squeeze(own, M.compartments(o), t, want) end
  if not slot then return false, stow.name(cx.P(), t) .. ': ' .. why end
  if not (t.slot and t.slot.c == slot.c) then t.at = nil end
  t.slot = slot
  arrange(car.key, o)
  return true
end

-- A thing into a car (trunk.lua's): true and the container there it went into, or false and why. want: the compartment
-- and the cells it should go in (grids.find's), or nil: where it fits.
function M.store(car, thing, want)
  local p = cx.P()
  local name = stow.name(p, thing)
  if thing.rec then thing.rec.lit = nil end            -- (a lantern in a boot is out)
  local o = be:getObjectByID(car.id)
  if not o then return false, 'It is not there any more' end
  local comps = reachable(car, M.compartments(o))
  if #comps == 0 then return false, M.SHUT end
  local slot, why = grids.find((p.cars or {})[car.key], comps, thing, want)
  local joins = stow.joins(p, car.key, thing) and not (want and thing.kind == 'fish')
  slot = slot or not joins and grids.squeeze((p.cars or {})[car.key], comps, thing, want) or nil
  if not (slot or joins) then return false, name .. ': ' .. why end
  local _, box = stow.put(p, car.key, car.name, thing, math.huge, want ~= nil)
  thing.slot = not joins and slot or nil
  pickAt[car.key] = nil
  carIds[car.key] = car.id
  arrange(car.key, o)
  return true, box
end

-- What's in your hands into the car looked at.
local function putIn(id, car)
  local p, it = cx.P(), items.get(id)
  if not it then return end
  local thing = M.thingOf(it)
  local name = stow.name(p, thing)
  local ok, box = M.store(car, thing)
  if not ok then banner(box, 'fail') return end
  items.remove(id)
  cx.st().unhookHeld = false
  cx.save()
  banner(box and string.format('%s in the %s, in the %s', name, profile.boxSpec(p, box).name:lower(), car.name)
    or string.format('%s in the %s', name, car.name), 'thud')
  M.note(containers.isBox(thing.kind) and 'stow' or nil)
  if box == 'cooler' then M.note('cooler') end
end

-- A thing (stow.lua's) in the world again, at a point; its item id, or nil.
local function spawnThing(t, at, dir)
  local p = cx.P()
  if containers.isBox(t.kind) then return items.spawn(t.kind, { mass = profile.boxMass(p, t.kind) }, at, dir, true) end
  if t.kind == 'fish' then return items.spawn('fish', t.c, at, dir, true) end
  return items.spawn(items.kindOf(t.rec), t.rec, at, dir, true)
end

-- A thing (stow.lua's) into your hands: spawned at your side (straight ahead it could start inside a car) and picked up.
-- Its item id, or nil.
function M.intoHands(t)
  local fwd, pos = core_camera.getForward(), core_camera.getPosition()
  local f = vec3(fwd.x, fwd.y, 0)
  f = f:length() > 1e-3 and f:normalized() or vec3(0, 1, 0)
  local side = f:cross(vec3(0, 0, 1))
  return M.thingAt(t, pos + side * 0.75 - f * 0.1 - vec3(0, 0, 0.45), f, true)
end

-- ... or at a point, its front along f; hands: picked up from there.
function M.thingAt(t, at, f, hands)
  if not items.canSpawn() then return nil end
  local id = spawnThing(t, at, f)
  if not (id and hands) then return id end
  local fwd = core_camera.getForward()
  if t.kind == 'fish' then items.pickUp(id, fwd, { x = vec3(0, 1, 0), y = vec3(-1, 0, 0), z = vec3(0, 0, 1) })
  else
    local g = t.rec and t.rec.kind == 'reel' and gear.reel(t.rec.id)
    local k = g and g.kind == 'drum' and -1 or 1        -- (a drum reel stands on its foot)
    items.pickUp(id, fwd, { x = vec3(k, 0, 0), y = vec3(0, 1, 0), z = vec3(0, 0, k) })
  end
  return id
end

-- A reel in your hands (its item) onto a rod lying there (E): the rod has it now, and the one that was on it is in your hands.
-- True if it went on.
function M.fitReel(id, rodId)
  local it, on = items.get(id), items.get(rodId)
  if not (it and on and it.kind == 'reel' and on.kind == 'rod') then return false end
  local p, rod, reel = cx.P(), on.data, it.data
  local was, name = items.reelOf(rod), gear.reel(reel.id).name
  if was == reel.id then banner('It has one like it already', 'fail') return true end
  local f = items.frame(rodId)
  local dir = f.y and vec3(f.y.x, f.y.y, 0) or vec3(0, 1, 0)
  p.mounted[rod.id], rod.reel, reel.id = reel.id, reel.id, was
  items.remove(id)
  items.remove(rodId)
  items.spawn('rod', rod, f.centre + vec3(0, 0, 0.12), dir:length() > 1e-3 and dir:normalized() or vec3(0, 1, 0), true)
  M.intoHands({ kind = 'gear', rec = reel })
  cx.save()
  banner(name .. ' on the ' .. gear.rod(rod.id).name, 'click')
  return true
end

-- The one the wheel stands at out of the car, into your hands.
local function takeOut(car)
  local p = cx.P()
  local i, n = picked(car)
  if n == 0 then return end
  local t = stow.things(p, car.key)[i]
  if containers.isBox(t.kind) and not containers.liftable(profile.boxMass(p, t.kind)) then
    banner('Too heavy to lift: empty it first', 'fail')
    return
  end
  if not items.canSpawn() then return end
  t = stow.take(p, car.key, i)
  if not M.intoHands(t) then
    stow.put(p, car.key, car.name, t, math.huge)
    banner('It can not be taken out here', 'fail')
    return
  end
  pickAt[car.key] = nil
  cx.save()
  banner(stow.name(p, t) .. ' out of the ' .. car.name, 'thud')
end

-- The things packed in the cars near by, each in its place, every frame (keep: the drawn ones' keys go in).
function M.draw(keep)
  local cars = cx.P().cars
  if not (cars and next(cars) and be and be.getObjectByID) then return end
  local eye = core_camera.getPosition()
  for key in pairs(cars) do
    local o = vehicleOf(key, eye)
    if o and (vec3(o:getPosition()) - eye):length() < M.PACKED_M then
      local car, f = arrange(key, o), nil
      for i, t in ipairs(car.things) do
        local look = t.at and places.look(t)
        if look then
          f = f or places.frame(o)
          local pos, y, z = places.pose(look, t.at)
          local k = 'packed_' .. key .. '_' .. i
          local at = { pos = places.toWorld(f, pos), fwd = places.dir(f, y), up = places.dir(f, z) }
          visuals.place(k, look.shape, at, look.stretch and vec3(look.stretch[1], look.stretch[2], look.stretch[3])
            or vec3(look.scale, look.scale * (look.fold or 1), look.scale))
          keep[k] = true
          if look.also then
            visuals.place(k .. '_on', look.also, at, 1)
            keep[k .. '_on'] = true
          end
        end
      end
    end
  end
end

-- ... and for the other anglers on a server (company.lua): each thing in your cars within so many m, { car (the vehicle's id), n (its
-- place in the list), kind, data (items.lua's), pos, y, z (places.pose's, in the car's frame) }.
function M.packedFor(within)
  local out, cars = {}, cx.P().cars
  if not (cars and next(cars) and be and be.getObjectByID) then return out end
  local eye = core_camera.getPosition()
  for key in pairs(cars) do
    local o = vehicleOf(key, eye)
    if o and (vec3(o:getPosition()) - eye):length() < within then
      for i, t in ipairs(arrange(key, o).things) do
        local look = t.at and places.look(t)
        if look then
          local pos, y, z = places.pose(look, t.at)
          out[#out + 1] = { car = o:getId(), n = i, kind = t.rec and items.kindOf(t.rec) or t.kind, data = t.rec or t.c or {}, pos = pos, y = y, z = z }
        end
      end
    end
  end
  return out
end

-- Which of a car's things the eyes rest on (its place in the list), or nil.
local function seen(car, camPos, camFwd)
  local rec, o = (cx.P().cars or {})[car.key], vehicleOf(car.key, camPos)
  if not (rec and o) or o:getId() ~= car.id then return nil end
  local list = {}
  for i, t in ipairs(rec.things) do list[i] = t.at or false end
  local f = places.frame(o)
  return places.hit(list, places.toCar(f, camPos), places.dirToCar(f, camFwd), M.PICK_M)
end

-- Do your eyes, hands empty, rest in an open boot (or on a seat) where something of yours lies, no panel between? Then the car's own cards (its end to be
-- pushed, a flap, a hook) wait: E takes out what you see. (At a player's own car 'hold: push it' stood there in place of it, 24 December 2026.)
function M.sees(camPos, camFwd)
  if items.carried() then return false end
  local car = trunk.lookAt(camPos, camFwd)
  local things = car and stow.things(cx.P(), car.key) or {}
  local o = things[1] and be:getObjectByID(car.id)
  if not o then return false end
  local open, list = M.open(car), {}
  if open and not next(open) then return false end
  for _, t in ipairs(things) do
    if t.at and (not open or t.slot and open[t.slot.c]) then list[#list + 1] = t.at end
  end
  for _, c in ipairs(list[1] and M.compartments(o) or {}) do
    if not open or open[c.id] then
      for _, z in ipairs(c.zones) do
        for _, r in ipairs(z.rects) do
          list[#list + 1] = { x = (r[1] + r[2]) / 2, y = (r[3] + r[4]) / 2, z = z.floor, w = r[2] - r[1], l = r[4] - r[3], h = z.top - z.floor }
        end
      end
    end
  end
  local f = places.frame(o)
  local i, far = places.hit(list, places.toCar(f, camPos), places.dirToCar(f, camFwd), M.PICK_M)
  return i ~= nil and not sight.blocked(camPos, camPos + camFwd * (far + 0.05))
end

-- E while a car is looked at: true if it was the car's.
function M.carUse()
  local car = cx.st().lookCar
  if not car then return false end
  local id = items.carried()
  if id then putIn(id, car) else takeOut(car) end
  return true
end

-- The wheel while a car is looked at, hands empty: the next of its things.
function M.carPick(v)
  local car = cx.st().lookCar
  v = tonumber(v) or 0
  if not car or v == 0 or items.carried() then return end
  local _, n, at, can = picked(car)
  if n < 2 then return end
  local to = (at - 1 + (v < 0 and 1 or -1)) % n + 1
  pickAt[car.key] = can and can[to] or to
  sfx.play('tick', 0.4)
  cx.send()
end

-- Where a container packed in a car is: { key, name, i (its place there), veh, dist, v (the way), usable = that car is in
-- the world }, or nil when it's in none.
function M.boxInCar(kind, pos)
  local p = cx.P()
  local key, i = stow.find(p, kind)
  if not key then return nil end
  local veh, d, v = trunk.find(key, pos)
  return { key = key, i = i, name = p.cars[key].name, veh = veh, dist = d, v = v }
end

-- The cars parked at a market's stall: { { key, name, things } ... } whose things can be sold from the boot.
-- distTo(pos): m from the stall.
function M.carsAt(distTo)
  local out = {}
  for _, car in ipairs(stow.list(cx.P())) do
    for i = 0, be:getObjectCount() - 1 do
      local o = be:getObject(i)
      if o and o.getJBeamFilename and trunk.keyOf(o) == car.key and trunk.usable(o)
        and distTo(vec3(o:getPosition())) <= trunk.SELL_M then
        out[#out + 1] = car
        break
      end
    end
  end
  return out
end

-- Is a container of yours (kind) in a car parked within SELL_M by distTo?
function M.boxParked(kind, distTo)
  local key = stow.find(cx.P(), kind)
  if not key then return false end
  for _, car in ipairs(M.carsAt(distTo)) do if car.key == key then return true end end
  return false
end

-- The fish lying loose in the cars parked there, as core.lua's sellables has them.
function M.fishParked(distTo)
  local out = {}
  for _, car in ipairs(M.carsAt(distTo)) do
    for i, t in ipairs(car.things) do
      if t.kind == 'fish' then
        out[#out + 1] = { src = 'car', id = 'car:' .. car.key .. ':' .. i, key = car.key, index = i, c = t.c, carName = car.name }
      end
    end
  end
  return out
end

-- One of them gone (sold): true if it was still that fish.
function M.takeFish(key, i, c)
  local t = stow.things(cx.P(), key)[i]
  if not (t and t.kind == 'fish' and t.c == c) then return false end
  stow.take(cx.P(), key, i)
  return true
end

-- A container out of the car it's in (boxInCar's): it's somewhere else now.
function M.takeBox(c) return stow.take(cx.P(), c.key, c.i) end

-- Time passing for what's in the cars; true when there is anything.
function M.age(dt, air)
  stow.age(cx.P(), dt, air)
  return next(cx.P().cars or {}) ~= nil
end

-- The tackle box's list of what's in the cars; a car that isn't in the world gives its things back (out: true).
function M.carsView(pos)
  local p, out = cx.P(), {}
  for _, car in ipairs(stow.list(p)) do
    local veh, d, v = trunk.find(car.key, pos)
    local e = { key = car.key, name = car.name, things = {}, out = veh == nil,
      where = veh and (d < locate.HERE_M and 'right here' or (cx.distText(d) .. ' away, to the ' .. locate.compass(v.x, v.y)))
        or 'not on this map now' }
    for i, t in ipairs(car.things) do
      e.things[i] = { index = i, name = stow.name(p, t), detail = detail(p, t),
        icon = stow.icon(t) }
    end
    out[#out + 1] = e
  end
  return out
end

-- (the phone) The fish loose in the cars.
function M.fishInCars()
  local out = {}
  for _, car in ipairs(stow.list(cx.P())) do
    for _, t in ipairs(car.things) do if t.kind == 'fish' then out[#out + 1] = t.c end end
  end
  return out
end

-- A thing (stow.lua's) set down in front of you: its item id, or nil.
function M.setDown(t, pos)
  local f = core_camera.getForward()
  f = vec3(f.x, f.y, 0)
  f = f:length() > 1e-3 and f:normalized() or vec3(0, 1, 0)
  return spawnThing(t, pos + f * 1.1 + vec3(0, 0, 0.6), f)
end

-- The tackle box's "Set it down" for a thing in a car that isn't here: true, or false and why.
function M.carOut(key, i)
  local p, pl = cx.P(), cx.player()
  if not (pl and pl.walking and not pl.boat) then return false, 'Walk first (F) to set it down' end
  if trunk.find(key, pl.pos) then return false, 'That car is on this map: take it out there' end
  local t = stow.take(p, key, i)
  if not t then return false, 'Nothing there' end
  if not M.setDown(t, pl.pos) then
    stow.put(p, key, key, t, math.huge)
    return false, 'It can not be set down here'
  end
  return true
end

------------------------------------------------------------------------------------------
-- the boat

M.SQUARE_R = 0.17            -- m: things on the deck this big (half their size) stand square with the boat

-- items.lua asks where on the deck a thing let go of over the boat goes: its tether (deck = true), or nil.
function M.onDeck(id, it, f)
  if not (f and f.x) or not boat.out() then return nil end
  local h, r = f.z:length() / 2, math.min(0.32, (f.x:length() + f.y:length()) / 4)
  if not boat.nearDeck(f.centre) then return nil end
  local taken = {}
  for other, o in pairs(items.all()) do
    if other ~= id and o.tether and o.tether.deck then taken[#taken + 1] = { x = o.tether.at.x, y = o.tether.at.y, r = o.tether.r } end
  end
  -- upright, its heading as it was; a box squared up with the boat, so it stands clear of the tubes
  local _, rt, fw = boat.frame()
  local y = vec3(f.y:dot(rt), f.y:dot(fw), 0)
  if y:length() < 0.3 * f.y:length() then y = vec3(f.z:dot(rt), f.z:dot(fw), 0) end
  y = y:length() > 1e-4 and y:normalized() or vec3(0, 1, 0)
  local across = r
  if r >= M.SQUARE_R then
    local along = math.abs(y.y) >= math.abs(y.x)
    y = along and vec3(0, y.y < 0 and -1 or 1, 0) or vec3(y.x < 0 and -1 or 1, 0, 0)
    across = (along and f.x or f.y):length() / 2
  end
  local at = boat.deckAt(f.centre, r, h, taken, across)
  if not at then return nil end
  return { car = boat.id(), at = at, x = y:cross(vec3(0, 0, 1)), y = y, r = r, deck = true }
end

local function aboard()                                -- (kg and how many things on its deck)
  local kg, n = 0, 0
  for _, it in pairs(items.all()) do
    if it.tether and it.tether.deck then kg, n = kg + (it.mass or 0), n + 1 end
  end
  return kg, n
end

-- Could the boat in its bag be pumped up here (its key's word)? Asked again only after a step or a second: it feels for
-- the water all round.
local canAt = { t = -10 }
function M.canInflate(pl)
  if not pl or pl.boat or boat.out() then return false end
  if clock - canAt.t > 1 or not canAt.pos or (canAt.pos - pl.pos):length() > 0.7 then
    canAt = { t = clock, pos = vec3(pl.pos), yes = boat.canLaunch(pl.pos, core_camera.getForward()) ~= nil }
  end
  return canAt.yes
end

-- E on the boat's bag (item id): pumped up where you stand by the water, then in it.
function M.inflate(id)
  local pl = cx.player()
  if not pl or boat.working() then return end
  if boat.out() then banner('Your boat is out already', 'fail') return end
  local fwd = core_camera.getForward()
  if not boat.canLaunch(pl.pos, fwd) then
    banner('Carry it to the water first: within a few steps', 'fail')
    return
  end
  if items.carried() == id then items.drop() end
  sfx.play('cast', 0.6, M.PUMP_PITCH)
  boat.start('pump', vec3(pl.pos), function()
    local it, now = items.get(id), cx.player()
    local at = it and now and boat.canLaunch(now.pos, core_camera.getForward())
    if not at then banner('Carry it to the water first: within a few steps', 'fail') return end
    if not boat.launch(it.data, at) then banner('It can not be put in here', 'fail') return end
    items.remove(id)
    banner('Your boat is in the water: F to get in', 'splash')
    cx.hint('shownBoatHint', 'Hold the left mouse on the boat to pull it about. Anything you let go of over it stays aboard.')
  end)
end

-- E on the boat, from the bank: let down into its bag again.
function M.packUp()
  local pl = cx.player()
  if not pl or boat.working() or not boat.out() then return end
  local _, n = aboard()
  if n > 0 then banner('Take your things out of it first', 'fail') return end
  sfx.play('cast', 0.6, 0.8)
  boat.start('pack', vec3(pl.pos), function()
    local rec = boat.remove()
    if rec then cx.drop(rec) end
    banner('Your boat is in its bag', 'thud')
  end)
end

-- The boat left far behind, back in its bag at your feet for a fee: true, or false and why.
function M.recoverBoat()
  local p, pl, o = cx.P(), cx.player(), boat.out()
  if not o then return false, 'It is not out' end
  if not (pl and pl.walking and not pl.boat) then return false, 'Walk first (F) to set it down' end
  if (vec3(o:getPosition()) - pl.pos):length() <= locate.RECOVER_M then return false, 'Your boat is close: walk over to it' end
  if p.money < locate.RECOVER_PRICE then return false, 'Not enough money' end
  if select(2, aboard()) > 0 then return false, 'Your things are still in it: go and fetch them' end
  local rec = boat.remove()
  p.money = p.money - locate.RECOVER_PRICE
  if rec then cx.drop(rec) end
  return true
end

function M.boatView(pos)
  local o = boat.out()
  if not o then return nil end
  local v = vec3(o:getPosition()) - pos
  return { where = locate.where('Your boat', v.x, v.y, cx.imperial()), recover = v:length() > locate.RECOVER_M }
end

-- The left mouse on the boat, held: hauled after you; let go.
function M.haul(on)
  local st = cx.st()
  if on and not (st.lookBoat and boat.out()) then return false end
  st.hauling = on or nil
  if not on then boat.drag(nil) end
  return true
end

-- F in the boat: out onto the bank, or word that it's too deep here.
function M.stepOut()
  local pl = cx.player()
  if not (pl and pl.boat) then return end
  if pl.speed > M.STEP_OUT_SPEED then banner('Slow down first', 'fail') return end
  local f = core_camera.getForward()
  local at = boat.exitPoint(f)
  if not at then banner('Too deep to step out: steer for the bank', 'fail') return end
  if items.carried() then items.drop() end
  local flat = vec3(f.x, f.y, 0)
  gameplay_walk.setWalkingMode(true, at, quatFromDir(flat:length() > 1e-3 and flat:normalized() or vec3(0, 1, 0), vec3(0, 0, 1)), true)
end

-- (getting out the game's own way off while you sit in it, on again after)
local function blockExit(on)
  if exitBlocked == on then return end
  local f = rawget(_G, 'core_input_actionFilter')
  if not (f and f.addAction and f.setGroup) then return end
  if exitBlocked == nil then pcall(f.setGroup, M.EXIT_GROUP, { 'toggleWalkingMode' }) end
  exitBlocked = on
  pcall(f.addAction, 0, M.EXIT_GROUP, on)
end

-- You sat down in it (or got up): the eyes at the seat, a word on its keys once.
function M.seated(on)
  blockExit(on)
  cx.setMap(M.BOAT_MAP, on)
  if not on then return end
  if core_camera.setByName then pcall(core_camera.setByName, 0, 'onboard.driver') end
  M.hush = 0.1                                         -- (the game says which camera that is, a frame later, by a
                                                       -- name it has no words for: that message is cleared)
  cx.hint('shownHelmHint', 'Drive it as you drive your car. The parking brake is the anchor. F steps out at the bank.')
end

-- A session starts: what an older save has done already is paid for, and a boat left in the world by a Lua reload is
-- yours again (its record went back in your bag).
function M.begin()
  M.note()
  local id = boat.stray()
  if id and not boat.out() and camp.count(cx.P(), 'boat') > 0 then
    boat.adopt(id, (camp.setDown(cx.P(), 'boat')))
    cx.save()
  end
end

-- The mod unloads: the boat goes with it, unless you sit in it.
function M.leave(pl)
  if boat.out() and not (pl and pl.boat) then boat.remove() end
  M.forget()
end

------------------------------------------------------------------------------------------
-- the look, the frame, the HUD

-- What the eyes rest on when it is no item and no stall (free), or with something in your hands (laden): the boat, or a
-- car (in reach, with something to put in it or something of yours in it). True when it changed.
function M.look(pl, camPos, camFwd, free, laden)
  local st = cx.st()
  local car, onBoat = nil, nil
  if (free or laden) and not (pl and pl.boat) then
    onBoat = not items.carried() and boat.out() and boat.lookAt(camPos, camFwd) or nil
    if not onBoat then
      car = trunk.lookAt(camPos, camFwd)
      if car and not items.carried() and #stow.things(cx.P(), car.key) == 0 then car = nil end
    end
  end
  if st.hauling then onBoat = true end                 -- (the button down: still in your hands)
  local changed = (car and car.id) ~= (st.lookCar and st.lookCar.id) or (onBoat or false) ~= (st.lookBoat or false)
  -- (the thing the eyes come to rest on is the one E takes; the wheel still goes through them all)
  local at = car and not items.carried() and seen(car, camPos, camFwd) or nil
  if at and car then                                     -- (behind a panel: not that one)
    local open, t = M.open(car), stow.things(cx.P(), car.key)[at]
    if open and t and not (t.slot and open[t.slot.c] or not t.slot and next(open)) then at = nil end
  end
  if at ~= M.seenAt then
    M.seenAt = at
    if at then pickAt[car.key], changed = at, true end
  end
  st.lookCar, st.lookBoat = car, onBoat
  return changed
end

function M.unlook()
  local st = cx.st()
  if st.hauling then M.haul(false) end
  st.lookCar, st.lookBoat = nil, nil
end

-- Every frame: dt s of play (0: paused), the player.
function M.update(dtReal, dt, pl)
  clock = clock + (dtReal or 0)
  if toast and clock - toastAt > (waiting[1] and M.TOAST_NEXT_S or M.TOAST_S) then
    toast, toastAt = table.remove(waiting, 1), clock
    cx.send()
  end
  local st = cx.st()
  local seated = pl ~= nil and pl.boat == true
  if seated and not boat.out() then boat.adopt(pl.veh:getId(), nil) end   -- (one from the game's vehicle list: it floats too)
  if seated ~= (M.wasSeated or false) then M.wasSeated = seated M.seated(seated) end
  if M.hush then
    M.hush = M.hush - (dtReal or 0)
    if M.hush <= 0 then
      M.hush = nil
      if guihooks then guihooks.trigger('Message', { category = 'cameramode', clear = true }) end
    end
  end
  if dt <= 0 then return end
  if boat.out() then
    boat.update(dt, seated, (aboard()))
    boat.hold(seated and st.phase == 'hooked')
  end
  local w = pl and boat.stepWork(dt, pl.pos)
  if w == 'stroke' then sfx.play('cast', 0.6, M.PUMP_PITCH) elseif w == 'moved' then banner('You walked off: it lies there half done', 'fail') end
  if w or boat.working() then cx.send() end
  if st.hauling then
    if not (pl and pl.walking and not seated and boat.out()) then M.haul(false)
    else
      local f = core_camera.getForward()
      local flat = vec3(f.x, f.y, 0)
      flat = flat:length() > 1e-3 and flat:normalized() or vec3(0, 1, 0)
      local p = pl.pos + flat * M.HAUL_M + vec3(0, 0, M.HAUL_Z)
      if (vec3(boat.out():getPosition()) - p):length() > boat.DRAG_M then
        M.haul(false)
        banner('It slipped out of your hands')
      else boat.drag(p) end
    end
  end
end

-- The card at the crosshair and the rest of it, into the HUD's state s.
function M.hud(s, pl)
  local st, p = cx.st(), cx.P()
  if toast then s.goal = toast end
  local work = boat.working()
  if work then
    s.dig = math.min(1, work.t / work.of)
    s.look = 'Inflatable boat'
    s.target = { name = 'Inflatable boat', detail = string.format('%s %d %%', work.kind == 'pump' and 'Pumping it up...'
      or 'Letting it down...', math.floor(100 * s.dig)) }
    s.itemKeys = nil                                   -- (an empty table would reach the HUD as an object)
    return
  end
  if pl and pl.boat then s.boat = boat.dials() end
  local car = st.lookCar
  if car then
    local id = items.carried()
    local i, n, at = picked(car)
    local open = M.open(car)
    if open and not next(open) then
      -- (shut: what could be done, and nothing taken through a panel)
      if id then
        s.itemKeys = s.itemKeys or {}
        for k = #s.itemKeys, 1, -1 do if s.itemKeys[k].key == 'E' then table.remove(s.itemKeys, k) end end
        -- (not with a tool for the car's outside in hand: it has something to say of its own)
        local it = items.get(id)
        if not (it and M.WORKS[it.kind]) then table.insert(s.itemKeys, 2, { key = '', text = 'The ' .. car.name .. ' is shut: open a door or a lid' }) end
      else
        local all = #stow.things(p, car.key)
        s.look, s.target, s.itemKeys = car.name, { name = car.name, detail = all > 0 and string.format('%d thing%s in it · shut', all, all == 1 and '' or 's') or 'Shut' }, nil
      end
    elseif id then
      -- (what's in your hands: its card stays, with the car's key)
      s.itemKeys = s.itemKeys or {}
      table.insert(s.itemKeys, 2, { key = 'E', text = 'Into the ' .. car.name })
      for k = #s.itemKeys, 3, -1 do if s.itemKeys[k].key == 'E' then table.remove(s.itemKeys, k) end end
    elseif n > 0 then
      local t = stow.things(p, car.key)[i]
      local d = detail(p, t)
      s.look = car.name
      s.target = { name = car.name, detail = string.format('%d thing%s · %d %% full', n, n == 1 and '' or 's', M.fullness(car)) }
      s.itemKeys = { { key = 'E', act = 'beamngFishing_carUse', text = 'Take out: ' .. stow.name(p, t) .. (d and (' (' .. d .. ')') or '') } }
      if n > 1 then s.itemKeys[2] = { key = 'MW', act = 'beamngFishing_carPick', text = string.format('choose (%d of %d)', at, n), extra = true } end
    end
  elseif st.lookBoat then
    local _, n = aboard()
    s.look = 'Inflatable boat'
    s.target = { name = 'Inflatable boat', detail = n > 0 and string.format('%d thing%s aboard', n, n == 1 and '' or 's') or nil }
    s.itemKeys = { { key = 'LMB', text = st.hauling and 'Let go' or 'Hold: haul it' }, { key = 'F', text = 'Get in' } }
    if n == 0 and not st.hauling then s.itemKeys[3] = { key = 'E', text = 'Pack it up' } end
  end
end

-- (the camera's way, level: for what is set down)
function M.flatFwd()
  local cam = rig.cameraFrame(core_camera.getPosition(), core_camera.getQuat())
  local f = vec3(cam.fwd.x, cam.fwd.y, 0)
  return f:length() > 1e-3 and f:normalized() or vec3(0, 1, 0)
end

-- The level went, or the mod unloads.
function M.forget()
  boat.forget()
  trunk.forget()
  places.forget()
  pickAt, carIds, M.seenAt = {}, {}, nil
  blockExit(false)
  M.wasSeated = false
end

return M
