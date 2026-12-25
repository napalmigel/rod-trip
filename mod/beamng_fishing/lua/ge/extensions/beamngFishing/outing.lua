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
local spill = require('beamngFishing/spill')
local ajar = require('beamngFishing/ajar')
local pockets = require('beamngFishing/pockets')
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
M.UNSEEN_M = 9               -- m: a part off a car that lies in your boot shows its own metal from nearer than this; unseen, it's packed as any other thing
M.BODY_M = 6                 -- m from it a part in your open boot has its own metal again ...
M.BODY_S = 0.6               -- s ... one after the other ...
M.BODIES = 6                 -- ... so many in a car
M.REACH_OVER_M = 0.9         -- m beside an open boot or a bed a big thing may be let go of, and it's in there
M.SLIDE_S = 0.22             -- s a thing takes from your hands, or from where it fell, to its place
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

-- What lies in a car but still has a body in the world: thing -> its item (its real meshes, a lamp that burns, a reactor that can be used). It's in the car's list
-- like any other, and not drawn as packed. Never saved: next time it's packed. (Big things only: the small ones are on the car's page of squares, grids.lua.)
local bodies = setmetatable({}, { __mode = 'k' })
local slides = setmetatable({}, { __mode = 'k' })      -- thing -> { from (places.between's), t (s) }
local LIVES = places.STANDS                            -- (these can be used where they lie: the eyes rest on them)
function M.uses(kind) return LIVES[kind] == true end

function M.setup(c)
  cx = c
  boat.setHooks({ water = c.water, probe = c.probe, quality = c.readWater, wind = c.wind })
  items.setDeck(M.onDeck)
  items.setCar(M.adopt, M.disown, function(kind) return LIVES[kind] == true end, M.land)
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

-- Something else to say as a goal reached is said: a title, the money it brought (0: none), the line over it. more: { sub (a line under it), act, keyText (a key and what it does), stays (s) }.
function M.toast(title, pay, tag, more)
  local t = { title = title, pay = pay, tag = tag }
  for k, v in pairs(more or {}) do t[k] = v end
  say(t)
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

-- kg of a thing, with what's in it.
function M.massOf(p, t)
  if t.kind ~= 'gear' then
    if t.kind == 'fish' and t.c.junk then return items.MASS['junk_' .. t.c.id] or 1 end
    return pockets.mass(p, t)
  end
  return items.gearMass(t.rec)
end
-- kg in words, no more exactly than a hand feels it: 304 kg, 2.6 kg.
function M.kgText(kg)
  local text = cx.weightText(kg)
  local n, unit = text:match('^([%d%.]+)%s*(.*)$')
  n = tonumber(n)
  if not n or not text:find('.', 1, true) then return text end
  return (n >= 10 and string.format('%d ', math.floor(n + 0.5)) or string.format('%.1f ', n)) .. unit
end
-- ... of all that's in a car.
function M.carKg(key)
  local p, kg = cx.P(), 0
  for _, t in ipairs(stow.things(p, key)) do kg = kg + M.massOf(p, t) end
  return kg
end

local function detail(p, t)
  if containers.isBox(t.kind) then
    return cx.loadText(profile.boxLoad(p, t.kind), profile.boxSpec(p, t.kind).cap)
  elseif t.kind == 'fish' then
    local g = freshness.grade(t.c)
    return cx.weightText(t.c.kg) .. (g and (', ' .. g:lower()) or '')
  end
end

-- Its body gone from the world, the thing stays where it is, packed.
local function unbody(t)
  local id = bodies[t]
  bodies[t] = nil
  local it = id and items.get(id)
  if it then it.inCar = nil items.remove(id) end
end

-- Can you reach a thing of a car's (open: M.open's)? The small ones wherever you can reach in.
function M.canReach(open, t)
  if not open then return true end
  local c = t.slot and t.slot.c ~= grids.CAR and t.slot.c or nil
  if c then return open[c] == true end
  return next(open) ~= nil
end

local function picked(car)
  local n = #stow.things(cx.P(), car.key)
  local i = math.max(1, math.min(n, pickAt[car.key] or n))
  local open = n > 0 and M.open(car) or nil
  if open then                                           -- (a trip's: only what lies where you can reach in)
    local can = {}
    for k, t in ipairs(stow.things(cx.P(), car.key)) do if M.canReach(open, t) then can[#can + 1] = k end end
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

-- Every thing in a car in its place there (places.lua).
local function arrange(key, o)
  local car = (cx.P().cars or {})[key]
  if car and o and places.arrange(car, places.zones(o), trunk.car(o).room) then cx.save() end
  return car
end

-- The lids over a car's boot (lids.lua's: not its doors, not the one over the engine). Known on the road only.
local function lidsOver(id)
  local ok, lids = pcall(require, 'beamngFishing/trip/lids')
  local out = {}
  for _, l in ipairs(ok and lids.list(id) or {}) do if l.kind ~= 'door' and not l.engine then out[#out + 1] = l end end
  return out, ok and lids or nil
end

-- A car's compartments (places.lua's), o: the vehicle. With its lid up things may stand up out of the boot.
function M.compartments(o)
  local zones, up = places.zones(o), nil
  local list = lidsOver(o:getId())
  for _, l in ipairs(list) do if l.state == 'open' or l.state == 'gone' then up = (up or '') .. l.id end end
  if not up and zones[1] and (zones[1].lidless or zones[1].bed) then up = 'none' end
  if up then
    zones = places.openZones(o, up, function()
      local n = {}
      for _, l in ipairs(list) do if l.state == 'open' or l.state == 'gone' then for _, c in ipairs(l.tris or {}) do n[c] = true end end end
      return n
    end)
  end
  return places.comps(zones, trunk.car(o).room)
end

-- What stands up out of a boot keeps its lid open (ajar.lua): the car is told how far whenever something in it, or its lid, changed. Asked now and then for every car of yours;
-- now: for this one, at once (returns the rad).
local propped, propT, metals = {}, 0, setmetatable({}, { __mode = 'k' })
local function propLid(key, own, o)
  local id, list, lids = o:getId(), lidsOver(o:getId())
  if not list[1] then return 0 end
  local sign, there = {}, {}
  for _, t in ipairs(own and own.things or {}) do
    if t.at and t.slot and t.slot.c == 'boot' then
      there[#there + 1] = t.at
      sign[#sign + 1] = string.format('%.2f,%.2f,%.2f,%.2f', t.at.x, t.at.y, t.at.z, t.at.h)
    end
  end
  for _, l in ipairs(list) do sign[#sign + 1] = l.id .. tostring(l.tris) end
  sign = table.concat(sign, ' ')
  local had = propped[id]
  if had and had.sign == sign then return had.rad end
  local most = 0
  for _, l in ipairs(list) do
    if l.state ~= 'gone' and l.tris then
      if metals[l.tris] == nil then
        local tris, a, b = places.lidMetal(o, l)
        if tris then a, b = ajar.hinge(tris, a, b) end
        metals[l.tris] = tris and a and ajar.lid(tris, a, b) or false
      end
      local rad = metals[l.tris] and ajar.need(metals[l.tris], there) or 0
      if rad > 0 or l.prop then lids.prop(id, l.id, rad) end
      most = math.max(most, rad)
    end
  end
  propped[id] = { sign = sign, rad = most }
  return most
end
-- ... and all that's in it weighs on the car, where it lies (bfishLoad.lua in the car): the big things each at its place, the rest together in the middle of the boot.
local weighed = {}          -- vehicle id -> { sign, kg }
local function weigh(key, own, o)
  local id, p, loads, rest, kg = o:getId(), cx.P(), {}, 0, 0
  for _, t in ipairs(own and own.things or {}) do
    local m = M.massOf(p, t)
    kg = kg + m
    if t.at and not t.at.long then loads[#loads + 1] = string.format('{%.2f,%.2f,%.2f,%.1f}', t.at.x, t.at.y, t.at.z + t.at.h / 2, m) else rest = rest + m end
  end
  local z = places.zones(o)[1]
  if rest > 0.05 and z then
    local r = z.rects[1]
    loads[#loads + 1] = string.format('{%.2f,%.2f,%.2f,%.1f}', (r[1] + r[2]) / 2, (r[3] + r[4]) / 2, z.floor + 0.15, rest)
  end
  local cv = rawget(_G, 'core_vehicle_manager')
  local sign = table.concat(loads, ',')
  local made = cv and cv.getVehicleData and cv.getVehicleData(id) or nil
  local had = weighed[id]
  if had and had.sign == sign and had.made[1] == made or not had and sign == '' then return end      -- (made anew under the same id: told anew)
  weighed[id] = { sign = sign, kg = kg, made = setmetatable({ made }, { __mode = 'v' }) }
  o:queueLuaCommand('if not bfishLoad then extensions.load("bfishLoad") end if bfishLoad then bfishLoad.set({' .. sign .. '}) end')
end

local function propLids(dt)
  propT = propT + dt
  if propT < 0.3 then return end
  propT = 0
  local eye = core_camera.getPosition()
  for key, own in pairs(cx.P().cars or {}) do
    local o = vehicleOf(key, eye)
    if o and #places.zones(o) > 0 then arrange(key, o) propLid(key, own, o) if not cx.yours or cx.yours(o:getId()) then weigh(key, own, o) end end
  end
  -- (its last thing out: nothing of it is in the list any more)
  for id, was in pairs(propped) do
    local o = be:getObjectByID(id)
    if not o then propped[id] = nil elseif was.rad > 0 and not (cx.P().cars or {})[trunk.keyOf(o)] then propLid(nil, nil, o) end
  end
  for id, was in pairs(weighed) do
    local o = be:getObjectByID(id)
    if not o then weighed[id] = nil elseif was.sign ~= '' and not (cx.P().cars or {})[trunk.keyOf(o)] then weigh(nil, nil, o) end
  end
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
M.SHUT = 'Closed: open a door or lid first'
M.WORKS = { unbolter = true, stitcher = true, jack = true, part = true }      -- what's held at a car to work on it, not to pack it

-- A car not to put anything in, nor to take anything out of: one that's for sale (carshop.lua's fn(id)); nil: there's none such.
M.notFor = nil
local function shutTo(id) return M.notFor ~= nil and M.notFor(id) == true end
M.shutTo = shutTo
M.shutTo = shutTo

-- Is one of your cars where you look, within reach?
function M.carAhead(camPos, camFwd) return trunk.lookAt(camPos, camFwd) ~= nil end

-- The compartments of a car (trunk.lua's), its things in their places; nil: it isn't there.
function M.compsOf(car)
  local o = be:getObjectByID(car.id)
  if not o then return nil end
  arrange(car.key, o)
  return M.compartments(o)
end

-- Why a thing finds no place in these compartments, in words a player can do something with: what is too big, or what lies in the way.
function M.noRoom(own, comps, t, want)
  local p, c, big = cx.P(), nil, nil
  for _, q in ipairs(comps) do
    if not (want and want.c) or want.c == q.id then
      local why = places.tooBig(q, t)
      if not why then c = c or q else big = big or { q, why } end
    end
  end
  local name = stow.name(p, t)
  if not c then
    if not big then return name .. ": doesn't go there" end
    return string.format('%s: too %s for the %s', name, big[2] == 'high' and 'high' or 'big', #comps == 1 and big[1].name:lower() or want and big[1].name:lower() or 'car')
  end
  local where = #comps == 1 and c.name:lower() or want and c.name:lower() or 'car'
  local function low(s) return s:sub(1, 1):lower() .. s:sub(2) end
  local way = places.inTheWay(own, c)
  if way.by and way.share >= 0.7 and where ~= 'car' then return string.format('No room: the %s fills the %s', low(stow.name(p, way.by)), where) end
  local on = {}
  for _, q in ipairs(comps) do if not (want and want.c) or want.c == q.id then on[#on + 1] = q end end
  local by = places.hinders(own, on, t)
  if by then return string.format('%s: the %s is in the way', name, low(stow.name(p, by))) end
  return string.format('%s: no room in the %s', name, where)
end

-- A big thing goes from its place in a car to another one: seen on its way.
local function moves(t, to)
  local look = t.at and to and not t.at.long and not to.long and places.look(t)
  if not look then return end
  local _, y, z = places.pose(look, t.at)
  slides[t] = { from = { x = t.at.x, y = t.at.y, z = t.at.z + t.at.h / 2, ey = y, ez = z }, t = 0 }
end

-- What E would say of a thing in your hands at a car: nil: it goes in; else why not. (Asked many times a second: known till something in it changes.)
local said = {}
function M.wont(car, id)
  local it, o = items.get(id), be:getObjectByID(car.id)
  if not (it and o) then return nil end
  local own = (cx.P().cars or {})[car.key]
  local sign = string.format('%s/%s/%d', tostring(id), car.key, own and #own.things or 0)
  if said.sign ~= sign or clock - said.at > 10 then
    local t, why = M.thingOf(it), nil
    if places.big(t) and not stow.joins(cx.P(), car.key, t) then
      local comps = M.compartments(o)
      if not places.spot(own, comps, t) and not places.repack(own, comps, t) then why = M.noRoom(own, comps, t) end
    end
    said = { sign = sign, at = clock, why = why }
  end
  return said.why
end

-- The i-th thing in a car to another place in it: a small one to other squares (want: { c = 'grid', x, y }), a big one to another compartment ({ c }). True, or false and why.
function M.shift(car, i, want)
  local o, own = be:getObjectByID(car.id), (cx.P().cars or {})[car.key]
  local t = own and own.things[tonumber(i) or 0]
  if not (o and t) then return false, 'Not there any more' end
  if not places.big(t) then
    if want.c == grids.CAR then t.slot = grids.inCar(own, t, want) end
    return true
  end
  if want.c == grids.CAR or t.slot and t.slot.c == want.c then return true end
  local comps = reachable(car, M.compartments(o))
  local at, c = places.spot(own, comps, t, { c = want.c })
  if not at then return false, M.noRoom(own, comps, t, { c = want.c }) end
  unbody(t)
  moves(t, at)
  t.at, t.slot = at, { c = c.id }
  places.stir(own)
  arrange(car.key, o)
  said = {}
  return true
end

-- A car's small things sorted: true, or false: there are none.
function M.sort(key)
  local own = (cx.P().cars or {})[key]
  if not own then return false end
  grids.sortCar(own)
  cx.save()
  return true
end

-- A thing into a car (trunk.lua's): true and the container there it went into, or false and why. want: where in it (places.spot's, or { c = 'grid', x, y }), or nil:
-- where there's room. A big one lies in there from now on; a small one gets its squares, and there's always one more.
function M.store(car, thing, want)
  local p = cx.P()
  if thing.rec then thing.rec.lit = nil end            -- (a lantern in a boot is out)
  local o = be:getObjectByID(car.id)
  if not o then return false, 'Not there any more' end
  local comps = reachable(car, M.compartments(o))
  if #comps == 0 then return false, M.SHUT end
  arrange(car.key, o)
  local own, big = (p.cars or {})[car.key], places.big(thing)
  if want and (want.c == grids.CAR) == big then want = nil end        -- (put down on the other half of the screen)
  local at, c, all
  if big then
    -- (where you want it, or anywhere, on others too; pressed in between; only then all of it put in again, the flat things under the high ones)
    at, c = places.spot(own, comps, thing, want, true)
    if not at and want then at, c = places.spot(own, comps, thing, nil, true) end
    if not at then at, c = places.spot(own, comps, thing, want) end
    if not at and want then at, c = places.spot(own, comps, thing) end
    if not at and own then all = places.repack(own, comps, thing) end
    if not at and not all then return false, M.noRoom(own, comps, thing, want) end
  end
  local n = own and #own.things or 0
  local _, box = stow.put(p, car.key, car.name, thing, math.huge, want ~= nil and want.x ~= nil)
  own = p.cars[car.key]
  if all then for _, t in ipairs(own.things) do if all[t] then unbody(t) moves(t, all[t]) t.at, t.slot = all[t], nil end end
  elseif at then thing.at, thing.slot = at, { c = c.id }
  elseif own and #own.things > n then thing.at, thing.slot = nil, nil thing.slot = grids.inCar(own, thing, want) end
  if own then places.stir(own) end
  pickAt[car.key] = nil
  carIds[car.key] = car.id
  arrange(car.key, o)
  return true, box
end

-- Where in a car you look: { c, at } for places.spot, or nil.
local function lookedInto(car)
  local o = be:getObjectByID(car.id)
  if not o then return nil end
  local comps = reachable(car, M.compartments(o))
  if not comps[1] or comps[1].blind then return nil end
  local f = places.frame(o)
  local e, d = places.toCar(f, core_camera.getPosition()), places.dirToCar(f, core_camera.getForward())
  local best, bestT
  for _, c in ipairs(comps) do
    for _, z in ipairs(c.zones) do
      local k = d[3] < -0.05 and (z.floor + 0.1 - e[3]) / d[3] or nil
      local x, y = k and e[1] + d[1] * k, k and e[2] + d[2] * k
      for _, r in ipairs(z.rects) do
        if k and k > 0 and k < M.PICK_M and (not bestT or k < bestT) and x > r[1] - 0.15 and x < r[2] + 0.15 and y > r[3] - 0.15 and y < r[4] + 0.15 then
          best, bestT = { c = c.id, at = { x = x, y = y } }, k
        end
      end
    end
  end
  return best
end

M.lookedInto = lookedInto

-- Where an item is now, in a car's frame: for its way to its place there.
local function wayFrom(id, o)
  local f = o and items.frame(id)
  if not (f and f.x) then return nil end
  local fr = places.frame(o)
  local m, y = places.toCar(fr, f.centre), places.dirToCar(fr, f.y:normalized())
  return { x = m[1], y = m[2], z = m[3], ey = y, ez = places.dirToCar(fr, f.z:normalized()) }
end

-- A thing's own item kept in its place in the car (packed things carry nothing).
local function hang(t, id, o)
  local fr, it = places.frame(o), items.get(id)
  local _, y, z = places.pose(places.look(t) or places.BARE, t.at)
  local vy, vz = places.dir(fr, y), places.dir(fr, z)
  items.hangAt(id, o, places.toWorld(fr, { t.at.x, t.at.y, t.at.z + t.at.h / 2 }), vy:cross(vz), vy)
  it.inZ = t.at.z
end

-- The thing has its place in the car (t.at): its item goes there and shows it as it is ('body': a part with its own metal, what can be used where it lies), or is gone, and its
-- packed model glides there from where the item was.
local function comesToLie(t, id, key, o)
  local it = items.get(id)
  if t.at and (it.data.look or LIVES[it.kind]) then
    bodies[t], it.inCar = id, key
    hang(t, id, o)
    return 'body'
  end
  local from = t.at and wayFrom(id, o)
  slides[t] = from and { from = from, t = 0 } or nil
  items.remove(id)
  return true
end

-- Clear ground for a thing (stow.lua's), standing as its model does, near a point (items.clearAt's).
local function clearFor(t, pos, dir, first)
  local look = places.look(t) or places.BARE
  local b, s = look.box, look.scale / 2
  return items.clearAt({ (b[4] - b[1]) * s, (b[5] - b[2]) * s, (b[6] - b[3]) * s }, pos, dir, first)
end
-- There's no room for it in the car: it lies on clear ground beside you, never in among the others. (Nowhere: where the part's own room is, a ghost till it's clear.)
local function aside(id)
  local pl, f = cx.player(), items.frame(id)
  if not (f and f.x) then return end
  local y = vec3(f.y.x, f.y.y, 0)
  y = y:length() > 0.05 and y:normalized() or M.flatFwd()
  local pos = pl and pl.pos or core_camera.getPosition()
  items.layAt(id, items.clearAt({ f.x:length() / 2, f.y:length() / 2, f.z:length() / 2 }, pos, M.flatFwd(), nil, y), y)
end

-- What's in your hands into a car, where you want it (want: places.spot's; nil: where you look): it snaps to a good place there.
local function putIn(id, car, want)
  local p, it = cx.P(), items.get(id)
  if not it then return end
  local thing = M.thingOf(it)
  local name = stow.name(p, thing)
  local ok, box = M.store(car, thing, want or lookedInto(car))
  if not ok then banner(box, 'fail') return end
  local o = be:getObjectByID(car.id)
  comesToLie(thing, id, car.key, o)
  local up = o and thing.at and propLid(car.key, p.cars[car.key], o) or 0
  cx.save()
  banner(box and string.format('%s in the %s, in the %s', name, profile.boxSpec(p, box).name:lower(), car.name)
    or string.format('%s in the %s%s', name, car.name, up > 0 and thing.slot.c == 'boot' and ' · lid stays ajar' or ''), 'thud')
  M.note(containers.isBox(thing.kind) and 'stow' or nil)
  if box == 'cooler' then M.note('cooler') end
  return true
end

-- Near which open boot, bed or seat of yours you let go of a thing: the car (trunk.lua's) and the place there (places.spot's), or nil. Where you look; else what it hangs over;
-- a big one (big) also what it's held before: nobody balances an engine over a sill.
local function over(id, big)
  local look = cx.st().lookCar
  local want = look and lookedInto(look)
  if want then return look, want end
  local f = items.frame(id)
  local o = f and (items.carUnder(f.centre) or look and be:getObjectByID(look.id))
  if not o or not trunk.usable(o) or cx.yours and not cx.yours(o:getId()) then return nil end
  local car, mid = trunk.car(o), places.toCar(places.frame(o), f.centre)
  local best, bestD = nil, big and M.REACH_OVER_M or 0.12
  for _, c in ipairs(reachable(car, M.compartments(o))) do
    for _, z in ipairs(c.blind and {} or c.zones) do
      for _, r in ipairs(z.rects) do
        local x, y = math.max(r[1], math.min(r[2], mid[1])), math.max(r[3], math.min(r[4], mid[2]))
        local d = math.sqrt((x - mid[1]) ^ 2 + (y - mid[2]) ^ 2)
        if d < bestD and mid[3] > z.floor - 0.3 then best, bestD = { c = c.id, at = { x = x, y = y } }, d end
      end
    end
  end
  if best then return car, best end
end

-- Let go of near or over an open boot, a bed, a seat of yours: it's in there, a big one at a good place, a small one among the small ones. True: it is, or there's no room (said)
-- and it lies beside the car. False: it isn't over one.
function M.letGo(id)
  local it = items.get(id)
  if not it or it.promised or it.kind == 'fire' and it.data.lit or it.kind == 'tentup' then return false end
  local t = M.thingOf(it)
  local car, want = over(id, it.air or places.big(t))
  if not car then return false end
  if not putIn(id, car, want) then aside(id) end
  return true
end

-- Dropped from the screen (what's in your hands, at an open boot): on the ground, that's what was asked for, not in there. True: it is.
function M.dropBeside(id)
  local it = items.get(id)
  if not it or not over(id, true) then return false end
  aside(id)
  return true
end

-- The name of the car a click would put it in (letGo), what's in your hands: there's an open boot, a bed, a seat of yours by it, and room (full: or not). Or nil.
function M.intoCar(id, full)
  local it = items.get(id)
  if not it or it.promised or it.kind == 'fire' and it.data.lit or it.kind == 'tentup' then return nil end
  local car = over(id, it.air or places.big(M.thingOf(it)))
  return car and (full or not M.wont(car, id)) and car.name or nil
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
  items.comes(id)
  return id
end

-- A reel in your hands (its item) onto a rod lying there (E): the rod has it now, and the one that was on it is in your hands.
-- True if it went on.
function M.fitReel(id, rodId)
  local it, on = items.get(id), items.get(rodId)
  if not (it and on and it.kind == 'reel' and on.kind == 'rod') then return false end
  local p, rod, reel = cx.P(), on.data, it.data
  local was, name = items.reelOf(rod), gear.reel(reel.id).name
  if was == reel.id then banner('Same reel already on the rod', 'fail') return true end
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
    banner('Too heavy to lift: empty first', 'fail')
    return
  end
  if not items.canSpawn() then return end
  t = stow.take(p, car.key, i)
  local id = bodies[t]
  bodies[t] = nil
  if id and items.get(id) then                         -- (it's still here: simply picked up)
    items.get(id).inCar = nil
    items.pickUp(id, core_camera.getForward())
  elseif not M.intoHands(t) then
    stow.put(p, car.key, car.name, t, math.huge)
    banner("Can't be taken out here", 'fail')
    return
  end
  pickAt[car.key] = nil
  cx.save()
  banner(stow.name(p, t) .. ' out of the ' .. car.name, 'thud')
end

-- The things packed in the cars near by, each in its place, every frame (keep: the drawn ones' keys go in).
function M.draw(keep, dt)
  local cars = cx.P().cars
  if not (cars and next(cars) and be and be.getObjectByID) then return end
  local eye = core_camera.getPosition()
  for key in pairs(cars) do
    local o = vehicleOf(key, eye)
    if o and (vec3(o:getPosition()) - eye):length() < M.PACKED_M then
      local car, f = arrange(key, o), nil
      for i, t in ipairs(car.sig and #places.zones(o) > 0 and car.things or {}) do
        local body = bodies[t] and items.get(bodies[t])
        local look = t.at and not (body and clock >= (body.shownAt or 0)) and places.look(t)
        if look then
          f = f or places.frame(o)
          local lies, s = t.at, slides[t]
          if s then
            s.t = s.t + (dt or 0)
            local u = math.min(1, s.t / M.SLIDE_S)
            if u < 1 then lies = places.between(look, s.from, t.at, 1 - (1 - u) * (1 - u)) else slides[t] = nil end
          end
          local pos, y, z = places.pose(look, lies)
          local k = 'packed_' .. key .. '_' .. i
          local at = { pos = places.toWorld(f, pos), fwd = places.dir(f, y), up = places.dir(f, z) }
          visuals.place(k, look.shape, at, look.stretch and vec3(look.stretch[1], look.stretch[2], look.stretch[3])
            or vec3(look.scale, look.scale * places.fold(look, t.at), look.scale))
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
      for i, t in ipairs(#places.zones(o) > 0 and arrange(key, o).things or {}) do
        local look = t.at and not (bodies[t] and items.get(bodies[t])) and places.look(t)      -- (one with a body is shown as the thing it is)
        if look then
          local pos, y, z = places.pose(look, t.at)
          out[#out + 1] = { car = o:getId(), n = i, kind = t.rec and items.kindOf(t.rec) or t.kind, data = t.rec or t.c or {}, pos = pos, y = y, z = z }
        end
      end
    end
  end
  return out
end

------------------------------------------------------------------------------------------
-- let go of in a car

-- An item came to rest in a car (items.lua asks, when it would tie it there; f: its frame): if it's one of yours, in its boot, on its bed or a seat, it's
-- in the car from now on: a big one at the nearest good place, a small one on its page of squares. True: gone from the world, packed; 'body': in the car, but its item stays (tied) and shows it; false: no.
function M.adopt(id, it, o, f)
  local p, st = cx.P(), cx.st()
  if not (f and f.x and f.z) or it.seat or it.down or it.promised or it.kind == 'tentup' or it.kind == 'fire' and it.data.lit or type(it.data) == 'table' and it.data.find ~= nil then return false end
  if st.rest and st.rest.id == id or st.hauling then return false end
  if not trunk.usable(o) or cx.yours and not cx.yours(o:getId()) then return false end
  local zones = places.zones(o)
  if #zones == 0 then return false end
  local car, fr = trunk.car(o), places.frame(o)
  local comps, own = M.compartments(o), arrange(car.key, o)
  local t = M.thingOf(it)
  local mid = places.toCar(fr, f.centre)
  -- (a fish over a cooler that's packed there: into it, as into one that stands on the bank)
  if it.kind == 'fish' then
    for _, q in ipairs(own and own.things or {}) do
      local a = containers.isBox(q.kind) and q.at
      if a and math.abs(mid[1] - a.x) < a.w / 2 and math.abs(mid[2] - a.y) < a.l / 2 and mid[3] < a.z + a.h + 0.4 and profile.storeCatch(p, it.data, q.kind) then
        items.remove(id)
        cx.save()
        banner(string.format('%s in the %s, in the %s', stow.name(p, t), profile.boxSpec(p, q.kind).name:lower(), car.name), 'thud')
        if q.kind == 'cooler' and not it.data.junk then M.note('cooler') end
        return true
      end
    end
  end
  local c, at = places.holds(comps, mid), nil
  if not c then return false end
  if places.big(t) then
    at = places.spot(own, { c }, t, { c = c.id, at = { x = mid[1], y = mid[2] } })
    if not at then banner(M.noRoom(own, { c }, t), 'fail') aside(id) return true end
  end
  stow.add(p, car.key, car.name, t)
  own = p.cars[car.key]
  t.at, t.slot = at, at and { c = c.id } or nil
  if not at then t.slot = grids.inCar(own, t) end
  own.sig = own.sig or places.sig(zones)
  carIds[car.key], pickAt[car.key] = o:getId(), nil
  if containers.isBox(t.kind) then M.note('stow') end
  local name = stow.name(p, t)
  cx.save()
  banner(string.format('%s in the %s', name, car.name))
  return comesToLie(t, id, car.key, o)
end

-- ... or on its way into one: it's in there before it touches anything.
function M.land(id, it, f)
  local o = items.carUnder(f.centre)
  return o and M.adopt(id, it, o, f)
end

-- An item that shows a thing in a car leaves it (it was picked up): the thing is out of the car, back among what lies in the world.
function M.disown(id, it)
  local p = cx.P()
  it.inCar = nil
  for t, body in pairs(bodies) do
    if body == id then
      bodies[t] = nil
      for key, car in pairs(p.cars or {}) do
        for i, q in ipairs(car.things) do if q == t then stow.take(p, key, i) cx.save() return end end
      end
    end
  end
end

-- A crash or a roll of the car you drive: what lies on top in an open bed, or in a boot whose lid is up or gone, goes over the side (spill.lua), onto the ground behind.
local tumble, tumbling = spill.new(), nil
local function spillStep(dt, pl)
  local o = pl and not pl.walking and pl.veh or nil
  local id = o and o.getId and o:getId()
  if id ~= tumbling then tumbling, tumble = id, spill.new() end
  if not id then return end
  local v = o:getVelocity()
  if not spill.step(tumble, dt, { v.x, v.y, v.z }, o:getDirectionVectorUp().z) then return end
  local key = trunk.keyOf(o)
  local car = (cx.P().cars or {})[key]
  if not car or #places.zones(o) == 0 then return end
  local ok, lids = pcall(require, 'beamngFishing/trip/lids')
  local function up(which) local s = ok and lids.state(id, which) return s == 'open' or s == 'gone' end
  local open = {}
  for _, c in ipairs(M.compartments(o)) do if c.id == 'boot' and (c.name == 'Load bed' or up('boot') or up('tailgate')) then open.boot = true end end
  local i = spill.top(car.things, open)
  if not i or not items.canSpawn() then return end
  local t = car.things[i]
  local f, bb = places.frame(o), o:getSpawnWorldOOBB():getHalfExtents()
  local at = vec3(o:getPosition()) + vec3(f.y.x, f.y.y, 0):normalized() * (bb.y + 0.9) + vec3(0, 0, 0.9)
  local ground = be:getSurfaceHeightBelow(vec3(at.x, at.y, at.z + 2))
  if ground and ground > -1e5 then at.z = math.max(at.z, ground + 0.5) end
  local clear = clearFor(t, at, vec3(f.y.x, f.y.y, 0):normalized(), true)      -- (not into the one that fell before it)
  if not clear then return end
  t = stow.take(cx.P(), key, i)
  unbody(t)
  local item = spawnThing(t, clear + vec3(0, 0, 0.3), f.x)
  if not item then stow.add(cx.P(), key, car.name, t) return end
  items.push(item, v * 0.5)
  cx.save()
  banner(string.format('%s fell off the %s', stow.name(cx.P(), t), car.name), 'thud')
end

-- (a car put back on its wheels, or fetched, didn't hit anything)
function M.carReset(id) if id == tumbling then tumble = spill.new() end end

-- Parts' own meshes are for your eyes only: from afar, or with your back to them, they're packed like the rest (a vehicle less to reckon with). A car that's driven has none.
local bodyT = 0
local function shedBodies(dt, pl)
  for t, id in pairs(bodies) do                         -- (what it lay on was taken away: down with it)
    local it, o = items.get(id), nil
    if it and it.inZ and t.at and math.abs(t.at.z - it.inZ) > 0.005 then
      o = it.tether and be:getObjectByID(it.tether.car)
      if o then hang(t, id, o) end
    end
  end
  bodyT = bodyT + dt
  if bodyT < 0.5 then return end
  bodyT = 0
  local eye = core_camera.getPosition()
  for t, id in pairs(bodies) do
    local it = items.get(id)
    local f = it and items.frame(id)
    if not f then bodies[t] = nil
    else
      if ((f.centre - eye):length() > M.UNSEEN_M or not (pl and pl.walking)) and not (LIVES[it.kind] and (it.data.lit or it.kind == 'reactor')) then unbody(t) end
    end
  end
end

-- ... and when you stand at the car again, looking into its open boot, they are what they are again, one after the other (each costs a moment): a radiator, not a carton.
local bodyAt = 0
local function embody(pl)
  if clock < bodyAt or not (pl and pl.walking) or not items.canSpawn() then return end
  bodyAt = clock + M.BODY_S
  local eye, fwd = core_camera.getPosition(), core_camera.getForward()
  for key, own in pairs(cx.P().cars or {}) do
    local o = vehicleOf(key, eye)
    if o and (vec3(o:getPosition()) - eye):length() < M.BODY_M and #places.zones(o) > 0 then
      local open, n, up = M.open(trunk.car(o)), 0, false
      for _, l in ipairs(lidsOver(o:getId())) do up = up or l.state ~= 'shut' or l.prop ~= nil end      -- (seen from behind, though out of reach)
      for _, t in ipairs(own.things) do if bodies[t] then n = n + 1 end end
      for _, t in ipairs(own.things) do
        if n < M.BODIES and t.at and t.rec and t.rec.look and not bodies[t] and (M.canReach(open, t) or up and t.slot and t.slot.c == 'boot') then
          local f = places.frame(o)
          local at = places.toWorld(f, { t.at.x, t.at.y, t.at.z + t.at.h / 2 })
          local d = at - eye
          if d:length() < M.BODY_M and d:dot(fwd) > 0.5 * d:length() then
            local id = spawnThing(t, at, f.y)
            local it = id and items.get(id)
            if it then
              bodies[t], it.inCar, it.shownAt = id, key, clock + 0.3      -- (it takes a moment to look like itself)
              hang(t, id, o)
            end
            return
          end
        end
      end
    end
  end
end

-- Every body gone, the things stay in their cars (the items are about to be cleared away).
function M.packAll() for t in pairs(bodies) do unbody(t) end end

-- Which of a car's things the eyes rest on (its place in the list), or nil.
local function seen(car, camPos, camFwd)
  local rec, o = (cx.P().cars or {})[car.key], vehicleOf(car.key, camPos)
  if not (rec and o) or o:getId() ~= car.id or #places.zones(o) == 0 then return nil end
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
  if car and shutTo(car.id) then return false end
  local things = car and stow.things(cx.P(), car.key) or {}
  local o = things[1] and be:getObjectByID(car.id)
  if not o then return false end
  local open, list = M.open(car), {}
  if open and not next(open) then return false end
  for _, t in ipairs(things) do
    if t.at and M.canReach(open, t) then list[#list + 1] = t.at end
  end
  for _, c in ipairs(M.compartments(o)) do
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

-- The left mouse pressed on a thing in a car: into your hands, as off the ground. Its item, or nil: there's none there.
function M.grab()
  local car = cx.st().lookCar
  if not car or items.carried() or not M.seenAt then return nil end
  takeOut(car)
  return items.carried()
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
      where = veh and (d < locate.HERE_M and 'right here' or (cx.distText(d) .. ' ' .. locate.compass(v.x, v.y)))
        or 'not on this map' }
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

-- A thing (stow.lua's) set down on clear ground near you, before you if there's room, never in a car: its item id, or nil.
function M.setDown(t, pos)
  local f = M.flatFwd()
  local at = clearFor(t, pos, f)
  if at then return spawnThing(t, at, f) end
  local id = spawnThing(t, pos + f * 1.1 + vec3(0, 0, 0.6), f)
  if id then items.layAt(id) end                         -- (nowhere: a ghost till it's clear)
  return id
end

-- The tackle box's "Set it down" for a thing in a car that isn't here: true, or false and why.
function M.carOut(key, i)
  local p, pl = cx.P(), cx.player()
  if not (pl and pl.walking and not pl.boat) then return false, 'On foot only: get out (F)' end
  if trunk.find(key, pl.pos) then return false, 'The car is on this map: take it out there' end
  local t = stow.take(p, key, i)
  if not t then return false, 'Nothing there' end
  if not M.setDown(t, pl.pos) then
    stow.put(p, key, key, t, math.huge)
    return false, "Can't be put down here"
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
  if boat.out() then banner('Boat already out', 'fail') return end
  local fwd = core_camera.getForward()
  if not boat.canLaunch(pl.pos, fwd) then
    banner('Too far from the water', 'fail')
    return
  end
  if items.carried() == id then items.drop() end
  sfx.play('cast', 0.6, M.PUMP_PITCH)
  boat.start('pump', vec3(pl.pos), function()
    local it, now = items.get(id), cx.player()
    local at = it and now and boat.canLaunch(now.pos, core_camera.getForward())
    if not at then banner('Too far from the water', 'fail') return end
    if not boat.launch(it.data, at) then banner("Can't launch the boat here", 'fail') return end
    items.remove(id)
    banner('Boat in the water · F: get in', 'splash')
    cx.hint('shownBoatHint', 'Left mouse on the boat: pull it along, click again to let go. Items you put down in it stay aboard.')
  end)
end

-- E on the boat, from the bank: let down into its bag again.
function M.packUp()
  local pl = cx.player()
  if not pl or boat.working() or not boat.out() then return end
  if cx.st().hauling then M.haul(false) end
  local _, n = aboard()
  if n > 0 then banner('Take your items out first', 'fail') return end
  sfx.play('cast', 0.6, 0.8)
  boat.start('pack', vec3(pl.pos), function()
    local rec = boat.remove()
    if rec then cx.drop(rec) end
    banner('Boat packed', 'thud')
  end)
end

-- The boat left far behind, back in its bag at your feet for a fee: true, or false and why.
function M.recoverBoat()
  local p, pl, o = cx.P(), cx.player(), boat.out()
  if not o then return false, 'Nothing to recover' end
  if not (pl and pl.walking and not pl.boat) then return false, 'On foot only: get out (F)' end
  if (vec3(o:getPosition()) - pl.pos):length() <= locate.RECOVER_M then return false, 'Boat nearby: walk to it' end
  if p.money < locate.RECOVER_PRICE then return false, 'Not enough money' end
  if select(2, aboard()) > 0 then return false, 'Items still in the boat: take them out first' end
  local rec = boat.remove()
  p.money = p.money - locate.RECOVER_PRICE
  if rec then cx.drop(rec) end
  return true
end

function M.boatView(pos)
  local o = boat.out()
  if not o then return nil end
  local v = vec3(o:getPosition()) - pos
  return { where = locate.where('Boat', v.x, v.y, cx.imperial()), recover = v:length() > locate.RECOVER_M }
end

-- The left mouse on the boat: hauled after you; the next click: let go.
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
  if not at then banner('Too deep to get out: steer to the bank', 'fail') return end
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
  cx.hint('shownHelmHint', 'Same controls as your car. Parking brake: anchor. F: get out at the bank.')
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
      if car and shutTo(car.id) then car = nil end
      if car and not items.carried() and #stow.things(cx.P(), car.key) == 0 then car = nil end
    end
  end
  if st.hauling then onBoat = true end                 -- (still in your hands, wherever you look)
  local changed = (car and car.id) ~= (st.lookCar and st.lookCar.id) or (onBoat or false) ~= (st.lookBoat or false)
  -- (the thing the eyes come to rest on is the one E takes; the wheel still goes through them all)
  local at = car and not items.carried() and seen(car, camPos, camFwd) or nil
  if at and car then                                     -- (behind a panel: not that one)
    local open, t = M.open(car), stow.things(cx.P(), car.key)[at]
    if t and not M.canReach(open, t) then at = nil end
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
  st.lookCar, st.lookBoat, M.seenAt = nil, nil, nil
end

-- A thing of a car's (its item here, if it has one, gone): it's on its way somewhere else.
function M.lift(t) unbody(t) return t end

-- Every frame: dt s of play (0: paused), the player.
function M.update(dtReal, dt, pl)
  clock = clock + (dtReal or 0)
  if toast and clock - toastAt > (waiting[1] and M.TOAST_NEXT_S or toast.stays or M.TOAST_S) then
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
  if next(bodies) then shedBodies(dt, pl) end
  if next(cx.P().cars or {}) then embody(pl) end
  spillStep(dt, pl)
  propLids(dt)
  if boat.out() then
    boat.update(dt, seated, (aboard()))
    boat.hold(seated and st.phase == 'hooked')
  end
  local w = pl and boat.stepWork(dt, pl.pos)
  if w == 'stroke' then sfx.play('cast', 0.6, M.PUMP_PITCH) elseif w == 'moved' then banner('Stopped: you walked away', 'fail') end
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
        banner('Too far: boat let go')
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
    s.target = { name = 'Inflatable boat', detail = string.format('%s %d %%', work.kind == 'pump' and 'Inflating...'
      or 'Packing...', math.floor(100 * s.dig)) }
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
        if not (it and M.WORKS[it.kind]) then table.insert(s.itemKeys, 2, { key = '', text = car.name .. ' closed: open a door or lid' }) end
      else
        local all = #stow.things(p, car.key)
        s.look, s.target, s.itemKeys = car.name, { name = car.name, detail = all > 0 and string.format('%d item%s · closed', all, all == 1 and '' or 's') or 'Closed' }, nil
      end
    elseif id then
      -- (what's in your hands: its card stays, with the car's key)
      s.itemKeys = s.itemKeys or {}
      -- (one that has something of its own for E, a book to read: that comes first, and it goes in by being let go of)
      if not (s.itemKeys[1] and s.itemKeys[1].key == 'E') then
        local why = M.wont(car, id)
        for k = #s.itemKeys, 1, -1 do if s.itemKeys[k].key == 'E' then table.remove(s.itemKeys, k) end end
        -- (the click over its open boot says so itself, and E does the same: said once)
        if why then table.insert(s.itemKeys, math.min(2, #s.itemKeys + 1), { key = '', text = why })
        elseif not ((s.itemKeys[1] or {}).key == 'LMB' and M.intoCar(id)) then table.insert(s.itemKeys, math.min(2, #s.itemKeys + 1), { key = 'E', text = 'Put in the ' .. car.name }) end
      end
    elseif n > 0 then
      local t = stow.things(p, car.key)[i]
      local d = detail(p, t)
      s.look = car.name
      -- (your eyes on a thing: that one, by its name; on the floor beside them, or the seats: all there is, and the one the wheel stands at)
      if M.seenAt == i then s.target = { name = stow.name(p, t), detail = (d and d .. ' · ' or '') .. 'in the ' .. car.name }
      else s.target = { name = car.name, detail = string.format('%d item%s · %s', n, n == 1 and '' or 's', M.kgText(M.carKg(car.key))) } end
      -- (your eyes on it: a click, as off the ground, and E does the same)
      s.itemKeys = { M.seenAt == i and { key = 'LMB', act = 'beamngFishing_grab', text = 'Take out' }
        or { key = 'E', act = 'beamngFishing_carUse', text = 'Take out: ' .. stow.name(p, t) .. (d and (' (' .. d .. ')') or '') } }
      if n > 1 then s.itemKeys[#s.itemKeys + 1] = { key = 'MW', act = 'beamngFishing_carPick', text = string.format('Choose (%d of %d)', at, n), extra = true } end
      s.itemKeys[#s.itemKeys + 1] = { key = 'I', act = 'beamngFishing_menu', text = 'Show all items', extra = true }
    end
  elseif st.lookBoat then
    local _, n = aboard()
    s.look = 'Inflatable boat'
    s.target = { name = 'Inflatable boat', detail = n > 0 and string.format('%d item%s aboard', n, n == 1 and '' or 's') or nil }
    s.itemKeys = { { key = 'LMB', text = st.hauling and 'Let go' or 'Pull' }, { key = 'F', text = 'Get in' } }
    if n == 0 and not st.hauling then s.itemKeys[3] = { key = 'E', text = 'Pack up' } end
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
