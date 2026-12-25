-- You, in a trip (docs/trip/design.md §5): a machine that likes fishing. What you do drinks your charge and wears your joints, water
-- rusts them (the rules: trip/body.lua). The body tells you first: you slow down, squeak, your sight flickers; the chips by the
-- hotbar second. Empty, you shut down where you are and boot again an hour later. Charge comes from the bioreactor (trip/boiler.lua)
-- and from a car's cigarette lighter: U plugs you in and out, seated in a car or standing by it; a car whose battery is flat you
-- can start with your own charge, a wreck's you can lick clean. Every other petrol station has a charging post that still works by day, for money.
-- A solar storm comes over now and then (trip/storm.lua), and some places are bad for a machine: static, a crackle, your sight goes, your charge
-- with it; a car keeps it out.
-- For the others: spend(what, dt) a power tool at work (false: you're out), oilMe(litres) -> what went in, busy() -> shut down now,
-- field(k) you're in a place that's bad for electronics, 0..1 (asked for anew at least twice a second), felt() -> what reaches you of it now.
local body = require('beamngFishing/trip/body')
local burden = require('beamngFishing/burden')
local pockets = require('beamngFishing/pockets')
local storm = require('beamngFishing/trip/storm')
local director = require('beamngFishing/trip/director')
local M = {}

M.ACT_S = 0.25              -- s between looks at what you're doing
M.STEP_M = 0.8              -- m: a squeak a step
M.FADE_S = 1.6              -- s your sight takes to go
M.DARK_S = 3.2              -- s it stays dark before you boot ...
M.LINE_S = 0.75             -- s ... a line of the self-test
M.HOLD_S = 0.7              -- s U is held, sitting in a car that stands, before you doze off
M.LIMP_S = 9                -- s a car you drive rolls to a stop under your dead hands, at most
M.CORD_M = 3.4              -- m your cord reaches
M.CAR_M = 1.5               -- m from a car's side you can plug in
M.HINT = 0.7                -- your charge, sitting in a car: under it the gauge names the key
M.DRY = { cooks = 'No charge stored: you charge as the fish cooks', empty = 'No charge stored: put in a fish' }
M.DRY_SHORT = { cooks = 'cooking', empty = 'needs fish' }
M.FLAT = 0.15               -- a car's battery: under this it needs you (jump-start)
M.LICK_MIN = 0.03           -- ... over this there's something to lick
M.KEEP = 0.12               -- of your charge: less than this left over and you won't jump-start anything
M.SHOW_S = 8                -- s a chip that isn't always there stays after it changed
M.FIELD_X = 0.8            -- so much of what a storm takes, a place takes at its worst (a full charge in 260 s)
M.FIELD_LOW = 0.15          -- a place takes the charge below this ever slower
M.FIELD_S = 0.8             -- s a place's field lasts after it was last asked for
M.LIGHTS_M = 70             -- m round you the cars' lights go mad in a storm
M.BANK = 0.2                -- what a full power bank is to you

local cx                    -- trip/mode.lua's ctx
local s = nil               -- the state (body.lua), nil: no trip
local trouble = 1           -- the difficulty: how much more or less all of it drains (it may be changed on the way: 'how')
local since = 0             -- s since the last look at what you do
local act = {}              -- what you were doing then (body.costs')
local tools = {}            -- what -> s left of being at work
local fine = 0              -- s still
local stepM = 0             -- m since the last squeak
local last = nil            -- where you were (vec3)
local out = nil             -- shut down: { t, limp, dark, lines, done, veh }
local plug = nil            -- { kind = 'car' | 'reactor', id } or { kind = 'station', id = its name, at = vec3, paid }: your cord's other end
local jump = nil            -- { id, t }: giving a car yours
local press = nil           -- U is down: { t (s), did = something came of the press }
local walkerId, told = nil, nil   -- the walker bfishRobot.lua is in, and the pace it was last told
local shown = {}            -- 'oil' | 'rust' -> s its chip is still up
local wasLow = false
local w = nil               -- the storm's state (storm.lua)
local bad = { k = 0, t = 0 }   -- a place's field, s till it's forgotten
local air = 0               -- how strong the storm or the place is
local felt = 0              -- what reaches you of the storm and the place, 0..1
local wild = {}             -- cars whose lights go mad: id -> true
local lightsT = 0

local function pct(v) return math.max(v > 0 and 1 or 0, math.floor(100 * v + 0.5)) end

function M.state() return s end
function M.busy() return out ~= nil end
function M.plugged() return plug end

local function hud() cx.send() end
local function say(text, sound, volume, pitch)
  if text then cx.st().banner = text end
  if sound then cx.sfx.play(sound, volume, pitch) end
  hud()
end
-- (a word on something new, once a trip: career's, else as a banner)
local function once(id, text)
  s.told = type(s.told) == 'table' and s.told or {}
  if s.told[id] then return end
  s.told[id] = true
  local c = cx.area('career')
  if c and c.once then c.once('robot_' .. id, text) else cx.st().banner = text hud() end
end

------------------------------------------------------------------------------------------
-- the walker: slower, or as it was

local EXT = "if not bfishRobot then extensions.load('bfishRobot') end if bfishRobot then "

local function walker()
  local v = getPlayerVehicle and getPlayerVehicle(0)
  return v and v:getJBeamFilename() == 'unicycle' and v or nil
end

local function pace()
  local v = walker()
  if not v then return end
  local k, hop = body.pace(s)
  local load = burden.k(cx.P())                         -- (what's on you and in your hands)
  k, hop = k * load, hop and load > burden.HOP_K
  k = math.floor(k * 20 + 0.5) / 20
  local now = v:getId() .. ' ' .. k .. tostring(hop)
  if now == told then return end
  walkerId, told = v:getId(), now
  v:queueLuaCommand(EXT .. string.format('bfishRobot.slow(%.2f,%s) end', k, tostring(hop)))
end

local function freeWalker()
  local o = walkerId and be:getObjectByID(walkerId)
  if o then o:queueLuaCommand('if bfishRobot then bfishRobot.undo() end') end
  walkerId, told = nil, nil
end

local function body_(cmd)                                -- (the walker's own controller: crouch, freeze)
  local v = walker()
  if v then v:queueLuaCommand("local c = controller.getControllerSafe('playerController') " .. cmd) end
end

------------------------------------------------------------------------------------------
-- what you're doing

local function underRoof(p)
  if not castRayStatic then return false end
  local ok, d = pcall(castRayStatic, vec3(p.x, p.y, p.z + 1.6), vec3(0, 0, 1), 12)
  return ok and tonumber(d) ~= nil and d < 12
end

local function wetNow(pl)
  if not pl.walking then return nil end
  if pl.boat then return cx.rain() > 0.15 and 'rain' or nil end
  local w = cx.water.surfaceAt({ x = pl.pos.x, y = pl.pos.y })
  if w and w.z > pl.pos.z - 0.45 then return 'water' end    -- (over the ankles)
  if cx.rain() > 0.15 and not underRoof(pl.pos) then return 'rain' end
end

-- (a speed no legs make: put somewhere else, a tow, a trip begun)
local function pace_(pl) local v = tonumber(pl.speed) or 0 return v < 9 and v or 0 end

local function doing(pl)
  local carried = cx.items.get(cx.items.carried() or -1)
  local camp = beamngFishing_core and beamngFishing_core.campsite
  local seated = not pl.walking or pl.boat or (camp and camp.seated()) or false
  return { seated = seated, speed = seated and 0 or pace_(pl), kg = (carried and carried.mass or 0) + math.max(0, burden.total(cx.P()) - pockets.CARRY_KG), fight = cx.st().phase == 'hooked',
    wet = wetNow(pl), trouble = trouble }
end

-- A power tool rattled for dt s (the gun, the welder ...). False: you have nothing left for it.
function M.spend(what, dt)
  if not s then return true end
  tools[what or 'tool'] = 0.3
  return s.charge > 0.02 and not out
end

-- A place that's bad for electronics, as strong as k (0..1) where you are. felt(): what gets to you.
function M.field(k) bad.k, bad.t = math.max(0, math.min(1, tonumber(k) or 0)), M.FIELD_S end
function M.felt() return felt end
function M.air() return air end                          -- (how strong it is there, whether it reaches you or not)

-- A power bank (its item id) emptied into you, or filled from the reactor's cell (r: its state).
function M.drink(id)
  local it = cx.items.get(id)
  local c = it and tonumber(it.data.charge) or 0
  if not s or c <= 0.01 then say('Power bank empty', 'fail') return end
  local got = math.min(1 - s.charge, c * M.BANK)
  if got < 0.005 then say('Already fully charged', 'fail') return end
  s.charge, it.data.charge = s.charge + got, math.max(0, c - got / M.BANK)
  cx.save()
  say(string.format('Charge +%d %%', math.floor(100 * got + 0.5)), 'plug', 0.6, 1.3)
end
function M.bankWhy(d, r2)                               -- (why nothing goes into it; nil: something does)
  local c = tonumber(d.charge) or 0
  if math.min(1 - c, (r2.cell or 0) / M.BANK) < 0.01 then return c > 0.98 and 'Power bank full' or 'No charge stored' end
end
function M.fillBank(id, r2)
  local it = cx.items.get(id)
  local c = tonumber(it.data.charge) or 0
  local x = math.min(1 - c, (r2.cell or 0) / M.BANK)
  local why = M.bankWhy(it.data, r2)
  if why then say(why, 'fail') return end
  it.data.charge, r2.cell = c + x, r2.cell - x * M.BANK
  cx.save()
  say(string.format('Power bank %d %%', math.floor(100 * (c + x) + 0.5)), 'plug', 0.6, 1.1)
end

-- Oil for you (l): what went in.
function M.oilMe(l)
  if not s then return 0 end
  shown.oil = M.SHOW_S
  return body.lubricate(s, l)
end

function M.brushed(k)                                    -- (rust off you, 0..1 of it all)
  if not s then return 0 end
  shown.rust = M.SHOW_S
  s.rust = math.max(0, s.rust - k)
  return s.rust
end

------------------------------------------------------------------------------------------
-- the cord: a car's cigarette lighter, the reactor's socket

local function carName(id)
  local o = be:getObjectByID(id)
  local ok, t = pcall(function() return require('beamngFishing/trunk').car(o).name end)
  return ok and t or 'the car'
end

-- How far p is from a car's body (m; 0 in it).
local function farFrom(o, p)
  local bb = o and o.getSpawnWorldOOBB and o:getSpawnWorldOOBB()
  if not bb then return math.huge end
  local d, h = p - bb:getCenter(), bb:getHalfExtents()
  local x = math.max(0, math.abs(d:dot(bb:getAxis(0))) - h.x)
  local y = math.max(0, math.abs(d:dot(bb:getAxis(1))) - h.y)
  local z = math.max(0, math.abs(d:dot(bb:getAxis(2))) - h.z)
  return math.sqrt(x * x + y * y + z * z)
end

local NOT_CARS = { unicycle = true, bfish_item = true, bfish_boat = true }
-- (a car that's really there: a wreck put away, traffic's spare ones aren't)
local function isCar(o)
  local model = o and o:getJBeamFilename()
  return model ~= nil and not NOT_CARS[model] and not (o.getActive and not o:getActive())
end
local function nearestCar(p, m)
  local best, bestD = nil, m
  for i = 0, be:getObjectCount() - 1 do
    local o = be:getObject(i)
    if isCar(o) then
      local d = farFrom(o, p)
      if d <= bestD then best, bestD = o, d end
    end
  end
  return best and best:getId(), bestD
end

local function battery(id)
  local f = cx.area('fluids')
  local r = f and f.read and f.read(id)
  return r and tonumber(r.battery) or nil
end

-- rate a second for dt s out of its battery: true: it gave it, false: it's flat, nil: it hasn't said yet whether it has one.
local function draw(id, rate, dt)
  local f = cx.area('fluids')
  if not (f and f.draw) then return true end             -- (nobody keeps its battery: it's a good one)
  local ok = f.draw(id, rate, dt) ~= false
  if not ok and battery(id) == nil then return nil end
  return ok
end

-- keep: only the cord came out (you walked off): it goes back in when you sit in that car again (record).
function M.unplug(why, quiet, keep)
  if not plug then return end
  if s and plug.kind == 'car' and not keep then s.cord = nil end
  plug = nil
  cx.sfx.play('unplug', quiet and 0.4 or 0.7)
  if why then cx.st().banner = why end
  hud()
end

local function carRec(id) return cx.cars and cx.cars.of and cx.cars.of(id) or nil end
-- (as the car itself tells once a second)
local function runs(id)
  local f = cx.area('fluids')
  local e = f and f.engine and f.engine(id)
  return e ~= nil and e.running == true
end

-- Your cord is one that stays in the lighter: back at the wheel of the car you were plugged into, its engine running, you're plugged in again; so you are when the road is gone on with.
local function record(pl)
  if plug or jump or not s.cord or pl.walking or pl.boat then return end
  local id = pl.veh:getId()
  local rec = carRec(id)
  if not (rec and rec.id == s.cord and runs(id)) then return end
  plug = { kind = 'car', id = id, t = 0 }
  cx.sfx.play('plug', 0.5)
  hud()
end

function M.plugInto(kind, id)
  if out or not s then return false end
  if plug and plug.kind == kind and plug.id == id then M.unplug('Unplugged') return true end
  plug = { kind = kind, id = id, t = 0 }
  cx.sfx.play('plug', 0.8)
  if kind == 'car' then
    local b = battery(id)
    if b and b < 0.02 then plug = nil say('Car battery flat', 'fail') return true end
    s.cord = (carRec(id) or {}).id
    say(string.format('Plugged in: full in %d min · %s', math.ceil(body.LIGHTER_MIN * (1 - s.charge)), runs(id) and 'keep the engine on, or the car battery drains' or 'engine off: the car battery drains'))
  else
    local r = M.boiler.get(id)
    say(r and (r.cell or 0) >= 0.01 and string.format('%d %% charge stored', math.floor(100 * r.cell + 0.5)) or nil)
  end
  return true
end

-- The petrol station's post within your cord's reach of p: { name, at, far }, or nil.
local function post(p)
  local c = cx.area('career')
  local best
  local posts = c and (c.posts or c.pumps)
  for _, q in ipairs(posts and posts() or {}) do
    local at = vec3(q.x, q.y, q.z + 0.9)
    local d = (at - p):length()
    if d < M.CORD_M and (not best or d < best.far) then best = { name = tostring(q.name), key = q.key, at = at, far = d } end
  end
  return best
end

-- Has it power now? (The same station has it, or not, for the whole of a road; the sun on its roof.)
local function alive(q)
  local t = cx.trip and cx.trip()
  if director.roll(t and t.seed or 1, 'power', q.key or q.name) >= body.STATION_ALIVE then return false, 'Charging post has no power' end
  local h = tonumber(cx.hour())
  if h and (h < body.STATION_H[1] or h > body.STATION_H[2]) then return false, 'Charging post works only by day (solar)' end
  return true
end

-- A wreck's battery with something left in it that you haven't had: its record, or nil.
local function leftover(id)
  local rec, b = cx.cars and cx.cars.of and cx.cars.of(id), battery(id)
  if rec and rec.owner == 'world' and b and b > M.LICK_MIN and not (s.licked and s.licked[rec.id]) then return rec end
end

-- Do you stand at its nose, the bonnet up (or gone)?
local function atBonnet(id)
  local o, pl = be:getObjectByID(id), cx.player()
  return o ~= nil and pl ~= nil and pl.pos ~= nil and o:getDirectionVector():dot(pl.pos - o:getPosition()) > 0
    and require('beamngFishing/trip/lids').state(id, 'engine') ~= 'shut'
end

-- What the card of an open bonnet says for you: the last of a wreck's charge, or yours into your flat battery. A key, or nil.
function M.bonnetKey(id)
  if not s or out then return nil end
  local b = battery(id)
  if not b then return nil end
  if leftover(id) then return { key = 'U', act = 'beamngFishing_plug', text = 'Charge from this battery' } end
  local rec = cx.cars and cx.cars.of and cx.cars.of(id)
  if b < M.FLAT and not (rec and rec.owner == 'world') then
    return { key = 'U', act = 'beamngFishing_plug', text = string.format('Jump-start: %d %% of your charge', 100 * body.JUMP_COST) }
  end
end

-- The key a petrol pump's card says for you too, where the station's post has power and your cord reaches it: { key, act, text }, or nil.
function M.postKey()
  local pl = s and not out and cx.player()
  local q = pl and pl.walking and post(pl.pos)
  if not q or not alive(q) then return nil end
  local on = plug and plug.kind == 'station'
  if not on and s.charge > 0.98 then return nil end
  return { key = 'U', act = 'beamngFishing_plug', text = on and 'Unplug'
    or string.format('Charge %d %% · $%d', math.floor(100 * body.STATION_PART + 0.5), M.postPrice()) }
end

-- (sitting in a car that stands)
local function standing(pl) return pl ~= nil and not pl.walking and not pl.boat and (tonumber(pl.speed) or 0) < 0.5 end

-- U: your cord into what's there (the reactor by you, the car you sit in or stand by), or out of it.
-- Held, at the wheel of a car that stands: you doze till dawn or dusk. on: pressed, false: let go of.
function M.key(_, on)
  if not s then return end
  if on == false then
    local p = press
    press = nil
    if p and not p.did and plug and not out then M.unplug('Unplugged') end
    return
  end
  if out then return end
  press = { t = 0, did = plug == nil }
  if plug and standing(cx.player()) then return end      -- (a doze, or out of it: known when it's let go of)
  press.did = true
  if plug then M.unplug('Unplugged') return end
  if jump then jump = nil hud() return end
  local pl = cx.player()
  if not pl then return end
  if pl.boat then say('No socket here', 'fail') return end
  local trunk = require('beamngFishing/trunk')
  if not pl.walking then
    if trunk.friends(pl.veh:getId()) then say(trunk.THEIRS, 'fail') return end
    M.plugInto('car', pl.veh:getId())
    return
  end
  local r = M.boiler.near(pl.pos, M.CORD_M)
  if r then M.plugInto('reactor', r) return end
  local id, d = nearestCar(pl.pos, M.CAR_M)
  local q = post(pl.pos)
  if q and not (id and d < q.far - 0.8) then
    local ok, why = alive(q)
    if not ok then say(why, 'fail') return end
    plug = { kind = 'station', id = q.name, at = q.at, t = 0, paid = 0 }
    say(string.format('%s · %d %% charge for $%d', q.name, 100 * body.STATION_PART, M.postPrice()), 'plug', 0.9)
    return
  end
  if not id then say('Nothing to plug into here', 'fail') return end
  if trunk.friends(id) then say(trunk.THEIRS, 'fail') return end
  local b = battery(id)
  local rec = leftover(id)
  if rec and atBonnet(id) then M.lick(id, rec, b) return end
  if b and b < M.FLAT then M.jumpStart(id, b) return end
  M.plugInto('car', id)
end

-- Your own charge into a car's flat battery: enough to turn its engine over once or twice.
function M.cut() press = nil end                       -- (U was held: let go of, unheard)
function M.watched(pl) return plug ~= nil or jump ~= nil or M.boiler.cooksNear(pl) end      -- (one sits and looks at that: rest.lua)
function M.jumpStart(id, b)
  if s.charge < body.JUMP_COST + M.KEEP then say('Charge too low: ' .. math.floor(100 * (body.JUMP_COST + M.KEEP)) .. ' % needed', 'fail') return end
  jump = { id = id, t = 0, from = b, had = s.charge }
  cx.sfx.play('plug', 0.9, 0.8)
  say('Jump-starting: ' .. math.floor(100 * body.JUMP_COST) .. ' % of your charge · stay close')
end

local function updateJump(dt, pl)
  if not jump then return end
  local o = be:getObjectByID(jump.id)
  if not (o and pl and pl.walking and farFrom(o, pl.pos) < M.CORD_M) then jump = nil say('Too far: unplugged', 'unplug') return end
  jump.t = jump.t + dt
  local k = math.min(1, jump.t / body.JUMP_S)
  s.charge = math.max(0.01, jump.had - body.JUMP_COST * k)
  cx.sfx.loop('robotJump', 'hum', { near = true, volume = 0.5, pitch = 1.5 - 0.6 * k })
  if k >= 1 then
    local f = cx.area('fluids')
    if f and f.apply then f.apply(jump.id, { battery = math.min(1, jump.from + body.JUMP_GIVES) }) end
    jump = nil
    say('Now start the engine', 'goal', 0.6)
  end
end

function M.postPrice()
  local c = cx.area('career')
  return math.max(1, math.floor((c and c.price and c.price('charge') or 1) + 0.5))
end

local function updatePost(dt, pl)
  if not pl or not pl.walking or (plug.at - pl.pos):length() > M.CORD_M + 0.4 then M.unplug('Too far: unplugged') return end
  if s.charge >= 0.999 then M.unplug('Fully charged', true) cx.sfx.play('robotFull', 0.7) return end
  local give = 1 / (60 * body.STATION_MIN)
  plug.paid = plug.paid - give * dt
  if plug.paid <= 0 then
    local c = cx.area('career')
    if c and c.pay and not c.pay(M.postPrice()) then M.unplug('Out of money: unplugged') return end
    plug.paid = plug.paid + body.STATION_PART
  end
  act.plugged = give
  cx.sfx.loop('robotHum', 'hum', { near = true, volume = 0.22, pitch = 1 })
end

local function updatePlug(dt, pl)
  act.plugged = nil
  if not plug then return end
  if plug.kind == 'station' then updatePost(dt, pl) return end
  if plug.kind == 'car' then
    local o = be:getObjectByID(plug.id)
    local inIt = pl and pl.veh and pl.veh:getId() == plug.id
    if not o then plug = nil return end
    if not inIt and (not pl or farFrom(o, pl.pos) > M.CORD_M) then M.unplug('Too far: unplugged', nil, true) return end
    local give, ask = body.lighter(s, runs(plug.id))
    local ok = draw(plug.id, ask, dt)
    if not ok then
      local b = battery(plug.id)
      if b and b <= 0.02 then M.unplug('Car battery flat') return end
      -- (the car hasn't said yet what's in it: just sat in, or made anew by the workshop)
      if not (cx.cars and cx.cars.busy and cx.cars.busy(plug.id)) then plug.t = plug.t + dt end
      if plug.t >= 3 then M.unplug('No battery in the car') end
      return
    end
    plug.t = 0
    act.plugged = give
    cx.sfx.loop('robotHum', 'hum', { near = true, volume = s.charge < 0.999 and 0.10 or 0.04, pitch = 0.8 })
  else
    local r, at = M.boiler.get(plug.id)
    if not r or not pl or not pl.walking or (at - pl.pos):length() > M.CORD_M then M.unplug('Too far: unplugged') return end
    local rules = require('beamngFishing/trip/reactor')
    local got = rules.give(r, dt, s.charge)
    s.charge = math.min(1, s.charge + got)
    if s.charge >= 0.999 then M.unplug('Fully charged', true) cx.sfx.play('robotFull', 0.7) return end
    -- (its cell has more; or that's all, and it comes as it cooks; or nothing's on the boil. You stay plugged in, and it goes on by itself)
    local dry = r.cell <= 0 and (rules.cooking(r) and 'cooks' or 'empty') or nil
    if got > 0 then cx.sfx.loop('robotHum', 'hum', dry and { near = true, volume = 0.16, pitch = 0.75 } or { near = true, volume = 0.45, pitch = 0.9 + 0.5 * s.charge }) end
    if dry ~= plug.dry then
      plug.dry = dry
      if dry then say(M.DRY[dry]) else hud() end
    end
  end
end

------------------------------------------------------------------------------------------
-- the storm, and places that are bad for you

local function madLights(k, pl, dt)
  lightsT = lightsT - dt
  if k > 0.45 and pl then
    if lightsT > 0 then return end
    lightsT = 0.12 + 0.5 * cx.rand()
    for i = 0, be:getObjectCount() - 1 do
      local o = be:getObject(i)
      if isCar(o) and (o:getPosition() - pl.pos):length() < M.LIGHTS_M and cx.rand() < 0.6 then
        wild[o:getId()] = true
        o:queueLuaCommand(string.format('if electrics.values.bfishLights == nil then electrics.values.bfishLights = electrics.values.lights_state or 0 end electrics.setLightsState(%d)', math.min(2, math.floor(cx.rand() * 2.99 + 0.3))))
      end
    end
  elseif next(wild) then
    for id in pairs(wild) do
      local o = be:getObjectByID(id)
      if o then o:queueLuaCommand('if electrics.values.bfishLights ~= nil then electrics.setLightsState(electrics.values.bfishLights) electrics.values.bfishLights = nil end') end
    end
    wild = {}
  end
end

local SAYS = {
  warn = function(seed)
    cx.sfx.play('radioWarn', 0.9)
    cx.message(storm.say('warn', w, seed), 11)
  end,
  soon = function(seed)
    cx.sfx.play('radioWarn', 1, 1.1)
    cx.message(storm.say('soon', w, seed), 8)
  end,
  breaks = function() once('storm', 'Solar storm: it drains your charge. Get into a car.') end,
  over = function(seed) cx.message(storm.say('over', w, seed), 7) end,
}

local function updateStorm(dt, pl)
  local t = cx.trip and cx.trip()
  local seed = t and t.seed or 1
  local e = storm.step(w, cx.clock(), seed, trouble)
  if e then
    SAYS[e](seed)
    cx.emit('storm', e)
    if e == 'warn' or e == 'over' then cx.save() end
  end
  bad.t = bad.t - dt
  local sky = storm.level(w, cx.clock())
  local k = math.max(sky, bad.t > 0 and bad.k or 0)
  air = k
  madLights(sky, pl, dt)
  local was = felt
  if k <= 0 or not pl then felt = 0
  else
    local inCar = not pl.walking and not pl.boat
    felt = storm.reaches(k, { car = inCar, roof = act.roof, cord = plug ~= nil })
    -- (a place makes its own noise: field.lua)
    if sky > 0 then cx.sfx.loop('stormStatic', 'static', { near = true, volume = inCar and 0.12 * k or 0.10 + 0.5 * felt, pitch = 0.9 + 0.2 * felt }) end
    if sky > 0.2 then cx.sfx.loop('stormCrackle', 'crackle', { near = true, volume = 0.15 * k + 0.6 * felt ^ 1.5, pitch = 0.8 + 0.5 * felt }) end
    -- (a place takes a little less than the sky does: something is fetched out of it, on foot, with both hands full)
    -- (... and less and less of the last of it: there's time to walk out)
    if felt > 0.02 then s.charge = math.max(0, s.charge - felt * (sky > 0 and 1 or M.FIELD_X * math.max(0.1, math.min(1, s.charge / M.FIELD_LOW))) * dt / storm.DRAIN_S) end
  end
  if (was > 0.03) ~= (felt > 0.03) then hud() end
end

------------------------------------------------------------------------------------------
-- shut down, boot

local function inputs(veh, on)
  local lock = on and 'true' or 'false'
  veh:queueLuaCommand(string.format("input.setAllowedInputSource('throttle','local',%s) input.setAllowedInputSource('brake','local',%s) "
    .. "input.event('throttle',0,1) input.event('brake',%s,1)", lock, lock, on and '0' or '0.45'))
end

local function shutDown(pl)
  if out then return end
  local onFoot = pl ~= nil and pl.walking
  if onFoot then                                       -- (first: shut down, no key does anything)
    if cx.st().phase ~= 'off' and not cx.st().rest and beamngFishing_core.toggleRod then pcall(beamngFishing_core.toggleRod) end
    if cx.items.carried() then cx.items.drop() end
  end
  out = { t = 0, lines = body.bootLines(s) }
  if plug then M.unplug(nil, true, true) end
  jump = nil
  cx.sfx.play('robotOff', 0.9)
  if onFoot then
    body_('c.crouch(-1)')
  elseif pl and pl.veh then
    out.veh = pl.veh:getId()
    if pl.speed > 0.8 then out.limp = M.LIMP_S inputs(pl.veh, false) cx.st().banner = 'Shutting down' end
  end
  hud()
end

-- Dozing off in a car: till dawn or dusk, plugged in or not.
function M.doze(now)
  local pl = cx.player()
  local camp = beamngFishing_core and beamngFishing_core.campsite
  if out or not s or not standing(pl) or not (camp and camp.skip) then return end
  if storm.level(w, cx.clock()) > 0 then say('Not during a solar storm', 'fail') return end
  local to, long = camp.wake(cx.hour())
  -- (on a road with others: when everybody lies down)
  local all = cx.commons
  if all and all.on() and not now then
    if all.lying() then all.up() say('Up again') return end
    all.lie(function() M.doze(true) end, long)
    local up = all.awake()
    if #up > 0 then say('Waiting for ' .. table.concat(up, ', ')) end
    return
  end
  out = { t = 0, nap = { to = to, long = long, car = pl.veh:getId() }, lines = {} }
  -- (you turn the key before you shut your eyes)
  cx.tell(out.nap.car, 'if controller.mainController and controller.mainController.setEngineIgnition then controller.mainController.setEngineIgnition(false) end')
  cx.sfx.play('robotOff', 0.35, 0.8)
  hud()
end

local function woken()
  local nap = out.nap
  out = nil
  told = nil
  cx.sfx.play('robotOn', 0.6, 1.1)
  if nap.real then cx.st().banner = 'Rested · no time passed (real-time clock)' end
  if nap.flat then once('flat', 'Car battery flat: you slept plugged in. Push the car or jump-start it (U).') end
  cx.save()
  hud()
end

local function boot(pl)
  body.boot(s)
  body.live(s, body.OUT_H * 3600, { asleep = true })
  s.charge = body.BOOT
  local v = out.veh and be:getObjectByID(out.veh)
  if v then inputs(v, true) end
  body_('c.setFreeze(0) c.crouch(1)')
  out = nil
  told = nil
  cx.sfx.play('robotOn', 0.9)
  once('out', 'Out of charge for an hour. Charge soon: fish in the reactor, or a car\'s lighter.')
  cx.emit('needs', 'out', s.outs)
  cx.save()
  hud()
end

-- dt: s of play, real: s.
local function updateOut(dt, pl)
  local o = out
  if o.limp then
    o.limp = o.limp - dt
    if (pl and pl.speed or 0) > 0.6 and o.limp > 0 then return end
    o.limp = nil
  end
  o.t = o.t + dt
  if o.t > 0.7 and not o.frozen and not o.nap then o.frozen = true body_('c.setFreeze(1)') end
  if o.t > M.FADE_S + 0.3 and not o.past then
    o.past = true
    local camp = beamngFishing_core and beamngFishing_core.campsite
    if o.nap then
      local had = battery(o.nap.car)
      o.nap.real = camp.skip(o.nap.long, o.nap.to)
      local b = battery(o.nap.car)
      o.nap.flat = had ~= nil and had >= 0.06 and b ~= nil and b < 0.06
      o.lines = body.wakeLines(s, tonumber(cx.hour()), b, cx.rand())
    else
      if camp and camp.skip then camp.skip(body.OUT_H) else cx.passTime(body.OUT_H) end
      body_('c.setFreeze(1)')
    end
    hud()
  end
  local n = math.max(0, math.min(#o.lines, math.floor((o.t - M.FADE_S - 1) / M.LINE_S)))
  if n ~= (o.n or 0) then
    o.n = n
    cx.sfx.play('robotTick', 0.5, 0.9 + 0.1 * n)
    hud()
  end
  if o.t > M.FADE_S + M.DARK_S + M.LINE_S * 2 then if o.nap then woken() else boot(pl) end end
end

------------------------------------------------------------------------------------------
-- every frame

local NEWS = {
  low = function() cx.sfx.play('robotLow', 0.7) once('low', 'Low charge: you move slower. Charge with fish in the reactor or, slowly, from a car\'s lighter.') end,
  squeak = function() once('squeak', 'Your joints squeak and scare fish. Oil them: engine oil, or fish oil from the reactor.') end,
  dry = function() cx.st().banner = 'Joints dry: oil them' end,
  rust = function() once('rust', 'You are getting rusty. Use a wire brush. Oil prevents rust.') end,
}

local function heard(list, pl)
  for _, e in ipairs(list) do
    if e == 'out' then shutDown(pl) elseif NEWS[e] then NEWS[e]() end
    if e == 'squeak' or e == 'dry' then shown.oil = M.SHOW_S end
    if e == 'rust' then shown.rust = M.SHOW_S end
    cx.emit('needs', e, e == 'rust' and s.rust or (e == 'low' or e == 'out') and s.charge or s.oil)
  end
end

-- A squeak a step, when you're dry; a creak of rust under it.
local function steps(pl)
  local p = pl and pl.walking and not pl.boat and pl.pos or nil
  local moved = p and last and (p - last):length() or 0
  last = p and vec3(p) or nil
  if moved <= 0 or moved > 1 then return end             -- (still, or put somewhere else)
  local loud = body.squeak(s)
  if s.rust > 0.5 then loud = math.max(loud, 0.5 * s.rust) end
  if loud <= 0.02 then return end
  fine = 0
  stepM = stepM + moved
  if stepM >= M.STEP_M * (pl.speed > 2.5 and 1.6 or 1) then
    stepM = 0
    M.left = not M.left
    cx.sfx.play('joint', 0.10 + 0.55 * loud, (M.left and 0.94 or 1.03) + 0.08 * cx.rand())
  end
end

function M.update(dt, pl)
  if not s then return end
  if dt > 0 and M.boiler then M.boiler.tick(dt, pl) end
  if M.seeker then M.seeker.update(dt, pl) end
  if out then
    if dt > 0 then updateOut(dt, pl) end
    return
  end
  if dt <= 0 or not pl then return end
  if press then
    press.t = press.t + dt
    if press.t > M.HOLD_S and standing(pl) then
      press = nil
      M.doze()
      return
    end
  end
  updateStorm(dt, pl)
  if s.charge <= 0 then heard({ 'out' }, pl) return end
  fine = fine + dt
  steps(pl)
  since = since + dt
  updateJump(dt, pl)
  if since >= M.ACT_S or plug then
    local keep = act
    if since >= M.ACT_S then
      act = doing(pl)
      record(pl)
      act.roof = (w and storm.level(w, cx.clock()) > 0 or bad.t > 0) and pl.walking and underRoof(pl.pos) or nil
    end
    act.plugged = keep.plugged
    updatePlug(dt, pl)
    act.tool = nil
    for k, left in pairs(tools) do
      act.tool = true
      tools[k] = left > since and left - since or nil
    end
    local news = body.live(s, since, act)
    since = 0
    -- (what goes into you is seen going in: the gauge at every per cent)
    if plug and pct(s.charge) ~= plug.pct then plug.pct = pct(s.charge) hud() end
    heard(news, pl)
    if not out then pace() end
    local low = s.charge < body.LOW
    if low ~= wasLow then wasLow = low hud() end
  end
  for k, left in pairs(shown) do shown[k] = left > dt and left - dt or nil end
end

-- Hours slept through (the tent, a doze): you hardly notice, but what you were plugged into does.
local function slept(hours)
  if not s or (out and not out.nap) then return end
  local t = hours * 3600
  if plug and plug.kind == 'car' then
    local id, b = plug.id, battery(plug.id)
    for _ = 1, math.min(24 * 60, math.floor(hours * 60)) do
      local give, ask = body.lighter(s)
      if plug and b then
        b = math.max(0, b - ask * 60)
        if b <= 0 then M.unplug('Car battery flat: you slept plugged in') end
      end
      body.live(s, 60, { asleep = true, plugged = plug and give or nil })
    end
    local f = cx.area('fluids')
    if b and f and f.apply then f.apply(id, { battery = b }) end
  else
    body.live(s, t, { asleep = true, trouble = trouble })
  end
end

------------------------------------------------------------------------------------------
-- the HUD, the phone

function M.hud(st)
  if not s then return end
  if M.seeker then M.seeker.hud(st) end
  local g = st.gauges
  local c = s.charge
  g[#g + 1] = { id = 'charge', icon = 'charge', label = 'Charge', value = c, text = pct(c) .. '', tone = c < body.FLICKER and 'bad' or c < body.LOW and 'low' or nil,
    on = (plug ~= nil and (act.plugged or 0) > 0 or plug and plug.kind == 'reactor' and plug.dry ~= 'empty') or nil,
    key = (plug or (not st.walking and c < M.HINT)) and 'beamngFishing_plug' or nil,
    keyText = plug and ('unplug' .. (plug.dry and ' · ' .. M.DRY_SHORT[plug.dry] or not st.walking and standing(cx.player()) and ' · hold: sleep' or '')) or 'lighter' }
  if s.oil <= body.SQUEAK or shown.oil then
    g[#g + 1] = { id = 'oil', icon = 'oil', label = 'Joints', value = s.oil, text = pct(s.oil) .. '', tone = s.oil <= body.DRY and 'bad' or s.oil <= body.SQUEAK and 'low' or nil }
  end
  if s.rust >= body.RUST_SHOW or shown.rust then
    g[#g + 1] = { id = 'rust', icon = 'rust', label = 'Rust', value = s.rust, text = pct(s.rust) .. '', tone = s.rust > 0.7 and 'bad' or s.rust >= body.RUST_SHOW and 'low' or nil }
  end
  local flicker = math.max(body.flicker(s), 0.9 * felt)
  if out then
    local lines = {}
    for i = 1, out.n or 0 do lines[i] = { what = out.lines[i][1], says = out.lines[i][2] } end
    st.robot = { dark = not out.limp, lines = #lines > 0 and lines or nil, flicker = 1 }
  elseif flicker > 0.04 then st.robot = { flicker = math.max(0.1, math.floor(flicker * 10 + 0.5) / 10), storm = felt > 0.03 and math.floor(felt * 10 + 0.5) / 10 or nil } end
  if jump then
    g[#g + 1] = { id = 'jump', label = 'Jump-start', value = jump.t / body.JUMP_S, tone = 'low' }
  end
end

function M.view()
  if not s then return nil end
  return { charge = s.charge, oil = s.oil, rust = s.rust, outs = s.outs, charging = plug and plug.kind or nil,
    storm = w and storm.coming(w, cx.clock()) and math.ceil((w.at - cx.clock()) / 60) or nil,
    words = { charge = body.word('charge', s.charge), oil = body.word('oil', s.oil), rust = body.word('rust', s.rust) } }
end

------------------------------------------------------------------------------------------
-- on, off

-- A car's flat battery you look at (its nose, on foot): what you could do about it.
local looker = { order = 70, look = function(camPos, camFwd, carrying)
  if not s or out or carrying then return nil end
  local hit = require('beamngFishing/trunk').lookAt(camPos, camFwd)
  if not hit then return nil end
  local id = hit.id
  local o = be:getObjectByID(id)
  if not o or farFrom(o, cx.player().pos) > M.CAR_M then return nil end
  local b = battery(id)
  if not b then return nil end
  local nose = o:getDirectionVector():dot(camPos - o:getPosition()) > 0
  if not nose then return nil end
  local key = M.bonnetKey(id)
  if not key then return nil end
  return { name = b < M.FLAT and 'Battery flat' or 'Battery', detail = jump and 'Jump-starting' or b >= M.FLAT and string.format('%d %%', pct(b)) or nil,
    keys = { key } }
end }

function M.lick(id, rec, b)
  local got = math.min(1 - s.charge, b * body.LICK * body.JUMP_COST / body.JUMP_GIVES * 0.35)
  s.charge = s.charge + got
  s.licked = type(s.licked) == 'table' and s.licked or {}
  s.licked[rec.id] = true
  local f = cx.area('fluids')
  if f and f.apply then f.apply(id, { battery = 0 }) end
  cx.sfx.play('lick', 0.9)
  say(string.format('Charge +%d %%', pct(got)))
end

function M.setup(ctx)
  cx = ctx
  M.boiler, M.joints = require('beamngFishing/trip/boiler'), require('beamngFishing/trip/joints')
  M.seeker = require('beamngFishing/trip/seeker')
  M.boiler.setup(ctx, M)
  M.joints.setup(ctx, M)
  M.seeker.setup(ctx)
  cx.hands.looker(looker)
  cx.on('how', function(how) trouble = tonumber(how and how.trouble) or 1 end)
  cx.on('slept', function(hours)
    if not s then return end
    storm.slept(w, cx.clock(), hours)
    M.boiler.slept(hours)
    slept(hours)
  end)
end

function M.start(state, how)
  s = body.normalize(state)
  s.storm = type(s.storm) == 'table' and s.storm or {}
  w, bad, felt, air, wild = s.storm, { k = 0, t = 0 }, 0, 0, {}
  trouble = tonumber(how and how.trouble) or 1
  out, plug, jump, tools, shown, last, act, since, told, press = nil, nil, nil, {}, {}, nil, {}, 0, nil, nil
  local camp = beamngFishing_core and beamngFishing_core.campsite
  if camp then
    camp.also = function(h)                              -- (the fish hear you coming: outside the camp's comforts)
      if w and storm.coming(w, cx.clock()) then h.wait = h.wait * storm.BITE end      -- (they feel it before the radio does)
      if s and body.squeak(s) > 0 and fine < body.SCARED_S then h.wait = h.wait * (1 + (body.SCARED - 1) * body.squeak(s)) end
    end
  end
  M.boiler.start()
  M.joints.start()
  M.seeker.start()
end

function M.stop()
  if not s then return end
  if out and not out.nap then
    body_('c.setFreeze(0) c.crouch(1)')
    local v = out.veh and be:getObjectByID(out.veh)
    if v then inputs(v, true) end
  end
  freeWalker()
  madLights(0, nil, 0)
  local camp = beamngFishing_core and beamngFishing_core.campsite
  if camp then camp.also = nil end
  M.boiler.stop()
  M.joints.stop()
  M.seeker.stop()
  s, out, plug, jump, act = nil, nil, nil, nil, {}
end

-- (into a car, out of it: the walker's told again, it may be another one)
function M.onVehicleSwitched() told = nil end

-- What's drawn: your cord. at: where its other end is.
function M.drawCord(pl)
  if not (plug or jump) or not debugDrawer or not pl or not pl.walking then return end
  local to
  if plug and plug.kind == 'reactor' then to = M.boiler.socket(plug.id)
  elseif plug and plug.kind == 'station' then to = plug.at
  else
    local o = be:getObjectByID(plug and plug.id or jump.id)
    local bb = o and o:getSpawnWorldOOBB()
    if bb then
      -- (in at the nearer door's window)
      local c, h = bb:getCenter(), bb:getHalfExtents()
      local side = bb:getAxis(0) * ((pl.pos - c):dot(bb:getAxis(0)) > 0 and 1 or -1)
      to = c + side * (h.x * 0.8) + bb:getAxis(2) * (h.z * 0.35)
    end
  end
  if not to then return end
  local cam, fwd = core_camera.getPosition(), core_camera.getForward()
  local right = fwd:cross(vec3(0, 0, 1)):normalized()
  local from = cam + right * 0.16 + vec3(0, 0, -0.62) + vec3(fwd.x, fwd.y, 0):normalized() * 0.18
  local sag = math.max(0.05, 0.5 * (1 - (to - from):length() / (M.CORD_M + 0.6)))
  local prev = from
  for i = 1, 18 do
    local u = i / 18
    local q = from + (to - from) * u - vec3(0, 0, sag * 4 * u * (1 - u))
    debugDrawer:drawCylinder(prev, q, 0.0065, ColorF(0.78, 0.27, 0.05, 1), true)
    prev = q
  end
end

M.dev = {
  set = function(o) for k, v in pairs(o) do s[k] = v end told = nil since = M.ACT_S hud() end,
  state = function() return s end,
  act = function() return act end,
  out = function() return out end,
  plug = function(kind, id) return M.plugInto(kind, id) end,
  key = function() M.key('plug', true) M.key('plug', false) end,
  doze = function() M.doze() end,
  reactor = function() return M.boiler end,
  seeker = function() return M.seeker.dev end,
  storm = function(inS) if inS then w.at, w.told = cx.clock() + inS, nil end return w, storm.level(w, cx.clock()) end,      -- (a storm so many s from now)
}

return M
