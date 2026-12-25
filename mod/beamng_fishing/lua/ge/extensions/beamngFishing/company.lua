-- The other anglers on a server: their rods, lines and fish drawn where they are, their things lying about, and what you do
-- and own told to them. What is told is wire.lua's (pure); who carries it is whoever calls connect(): session.lua with BeamMP,
-- or echo() here, which plays you back to yourself as a second angler beside you (a test in one game).
-- Another player's thing is a picture of it, not an object: it lies where it lies on their screen. What goes from hand to hand,
-- and what you do with their camp, is sharing.lua's: it's told through here (tell, onHand) and asks here what you look at.
local wire = require('beamngFishing/wire')
local rig = require('beamngFishing/rig')
local visuals = require('beamngFishing/visuals')
local places = require('beamngFishing/places')
local props = require('beamngFishing/props')
local items = require('beamngFishing/items')
local lanterns = require('beamngFishing/lanterns')
local campsite = require('beamngFishing/campsite')
local M = {}

M.DRAW_M = 220               -- m: an angler farther than this isn't drawn ...
M.THING_M = 120              -- ... nor their things
M.GLIDE_S = 0.25             -- s a thing takes to where it was just said to be
-- Somebody else's right hand, from their eyes: to the right, ahead (level), up (m). Before your own eyes the rod is held high,
-- to be seen (rig.HAND); on another it's at the chest.
M.HAND = { 0.13, 0.48, -0.44 }
M.ARMS_DOWN = 0.34           -- m lower than before your own eyes: their elbows
M.HANGS_M = 0.5              -- m under the tip: the float with the line in
M.BODY_M = 6                 -- m: their body (BeamMP draws it) is theirs if it's this near to where they say they stand
M.EYES_UP = 0.8              -- m its eyes are over its origin (core.lua's player())
M.TALL_M = 1.45              -- m from their eyes to their feet
M.GROUND_M = 0.7             -- m: your ground differs from theirs by less than this: a thing stands on yours as it does on theirs
M.GROUND_S = 2               -- s between two looks at it (the land near you is drawn finer as it loads)
M.CAR_M = 60                 -- m: what's packed in a car farther off isn't told, and isn't drawn
M.MAX_PACKED = 40            -- ... nor more than so many things of yours
M.LIGHT_M = 60               -- m: the light of a fire or a lantern farther than this isn't made

local cx = nil               -- core.lua's: player() , earth() (BeamNG.Earth's api with 'transform', or nil)
local send = nil             -- fn(event, text): nil while alone
M.bodyOf = nil               -- fn(id): where another player's walker is (vec3), or nil (session.lua)
-- (sharing.lua's: a word from another to you; one of them gone; alone again; whether others may pick up your thing; things of yours
-- that are no items now: key -> { kind, pos (its model's origin), fwd })
M.onHand, M.onGone, M.onAlone, M.openTo, M.extra, M.onFrame = nil, nil, nil, nil, nil, nil
-- (outing.lua's: what's packed in your cars within m, each in its place there. session.lua's, of BeamMP's vehicles: the server's name
-- of one of the game's, and back; the car you sit in, and the seat)
M.packed, M.carNo, M.carObj, M.seat = nil, nil, nil, nil
M.myName = nil               -- (on this server)
M.lamps, M.fires = {}, {}    -- their lit lanterns (key -> the flame) and burning fires ({ pos, flames }) near you, as last drawn
local others = {}            -- id -> { name, track, things = { key -> thing }, taken = { key -> true: you have it now }, crank, spool }
local mine = nil             -- what draw() last showed of you
local sent, poseIn, thingsIn, saidOff = {}, 0, 0, false
local clock, nearAt = 0, 0
local last = {}              -- the handle's and the spool's angle at the last pose, and when

function M.setup(context) cx = context end

-- Where places are measured from: BeamNG.Earth's latitude and longitude, or the map's own metres.
local EARTH, FLAT = nil, {}
local function frame()
  local api = cx and cx.earth()
  if not api then return FLAT end
  if not EARTH or EARTH.api ~= api then EARTH = { api = api, geo = api.toGeo, game = api.toGame } end
  return EARTH
end

function M.connected() return send ~= nil end
function M.others() return others end

-- fn: what carries your messages; nil: alone again.
function M.connect(fn)
  if send and not fn then
    if M.onAlone then M.onAlone() end
    others, mine, M.lamps, M.fires = {}, nil, {}, {}
  end
  send = fn
  sent, poseIn, thingsIn, saidOff = {}, 0, 0, false
end

local function other(id)
  id = tostring(id)
  local o = others[id]
  if not o then
    o = { track = wire.track(), things = {}, taken = {}, crank = 0, spool = 0 }
    others[id] = o
  end
  return o
end

function M.named(id, name)
  other(id).name = type(name) == 'string' and name:sub(1, 40) or nil
  poseIn = 0                                           -- (someone new: where you are, at once)
end
function M.gone(id)
  if M.onGone then M.onGone(tostring(id)) end
  others[tostring(id)] = nil
end
function M.nameOf(id) return others[id] and others[id].name or 'The other angler' end

-- A word to one of them (sharing.lua's), and one from them.
function M.tell(id, t)
  if not (send and others[id]) then return false end
  t.to = tonumber(id) or id
  send('rtHand', t)
  return true
end
function M.hearHand(id, t) if M.onHand and others[tostring(id)] then M.onHand(tostring(id), t) end end

-- A message from the server, already a table.
function M.hearPose(id, t)
  local p = wire.readPose(t)
  if p then wire.push(other(id).track, clock, p) end
end

function M.hearThings(id, t)
  local o = other(id)
  for _, key in ipairs(type(t.gone) == 'table' and t.gone or {}) do o.things[key], o.taken[key] = nil, nil end
  local n = 0
  for _ in pairs(o.things) do n = n + 1 end
  for _, one in ipairs(type(t.add) == 'table' and t.add or {}) do
    local new = wire.readThing(one, props)
    if new and not o.taken[new.key] and (o.things[new.key] or n < wire.MAX_THINGS) then
      local old = o.things[new.key]
      if not old then n = n + 1 end
      if old and old.now then new.from, new.now, new.t0 = old.now, old.now, clock end    -- (glides on from where it's drawn)
      o.things[new.key] = new
    end
  end
end

------------------------------------------------------------------------------------------
-- you, told to them

-- What core.lua draws of you this frame: phase, cam (your eyes; rest: the bank stick's fork the rod lies in), rod, reel, pitch,
-- load, crank, spool, pull; kind, at: the line's end; fish: { id, len, gold, fwd, up }.
function M.show(v) mine = v end

local function poseNow(now)
  local p = cx.player()
  if not p then return nil end
  local v = mine
  local cam = v and v.cam
  local eye = cam and cam.pos or p.eye
  local fwd = cam and cam.fwd or core_camera.getForward()
  local at = wire.place(frame(), eye.x, eye.y, eye.z)
  if not at then return nil end
  local car, seat
  if M.seat then car, seat = M.seat() end
  local o = { time = now, phase = v and v.phase or 'off', car = car, seat = seat, at = at, yaw = math.atan2(fwd.x, fwd.y), look = math.asin(math.max(-1, math.min(1, fwd.z))) }
  if v then
    o.rod, o.reel, o.pitch, o.load, o.pull, o.fish, o.rest = v.rod, v.reel, v.pitch, v.load, v.pull, v.fish, v.rest
    if last.t and now > last.t then
      o.wind = math.min(40, math.max(0, (v.crank - last.crank) / (now - last.t)))
      o.run = math.min(40, math.max(0, (last.spool - v.spool) / (now - last.t)))
    end
    last.t, last.crank, last.spool = now, v.crank, v.spool
    if v.at then o.finish = { kind = v.kind, x = v.at.x - eye.x, y = v.at.y - eye.y, z = v.at.z - eye.z } end
  else last.t = nil end
  return wire.pose(o)
end

-- The ground under a point, looked for from up over it, or nil.
local function groundUnder(x, y, z)
  local ok, g = pcall(function() return be:getSurfaceHeightBelow(vec3(x, y, z)) end)
  return ok and type(g) == 'number' and g > -1e5 and g or nil
end

local function thingsNow()
  local out = {}
  local f0 = frame()
  for id, it in pairs(items.all()) do
    local f = items.frame(id)
    local what = f and f.y and f.z and wire.what(it.kind, it.data, it.kind == 'cooler' and cx.coolerLevel and cx.coolerLevel() or nil)
    if what and f.y:length() > 1e-3 and f.z:length() > 1e-3 then
      local at = wire.place(f0, f.centre.x, f.centre.y, f.centre.z)
      if at then
        local c = f.centre
        local g = groundUnder(c.x, c.y, c.z + 0.3)
        out[id] = wire.thing(id, what, at, f.y:normalized(), f.z:normalized(), { open = M.openTo ~= nil and M.openTo(id, it),
          held = items.carried() == id or it.hanging == true, over = g and c.z - g })
      end
    end
  end
  for key, e in pairs(M.extra and M.extra() or {}) do    -- (a chair somebody sits in)
    local b = props[e.kind]
    local up = vec3(0, 0, 1)
    local mid = e.pos + e.fwd * ((b[2] + b[5]) / 2) + up * ((b[3] + b[6]) / 2)
    local at = wire.place(f0, mid.x, mid.y, mid.z)
    if at then out[key] = wire.thing(key, wire.what(e.kind, {}), at, e.fwd, up, { used = true, over = (b[3] + b[6]) / 2 }) end
  end
  local n, names = 0, {}
  for _, e in ipairs(M.packed and M.carNo and M.packed(M.CAR_M) or {}) do
    if names[e.car] == nil then names[e.car] = M.carNo(e.car) or false end
    local what = names[e.car] and wire.what(e.kind, e.data, e.kind == 'cooler' and cx.coolerLevel and cx.coolerLevel() or nil)
    if what and n < M.MAX_PACKED then
      n = n + 1
      local key = 1e8 + e.car % 1e6 * 100 + e.n         -- (the items' keys are vehicles' numbers, all smaller)
      out[key] = wire.thing(key, what, wire.onCar(names[e.car], e.pos[1], e.pos[2], e.pos[3]), { x = e.y[1], y = e.y[2], z = e.y[3] },
        { x = e.z[1], y = e.z[2], z = e.z[3] })
    end
  end
  return out
end

-- Is somebody near enough to be handed something?
local function anyNear()
  local p = cx.player()
  for id in pairs(others) do
    local eye = p and M.eyeOf(id)
    if eye and (eye - p.eye):length() < wire.NEAR_M then return true end
  end
  return false
end

-- Every frame (dt: s, the real clock: the others go on while your game stands still).
function M.update(dt)
  clock = clock + dt
  if M.onFrame then M.onFrame(dt) end
  if not (send and cx) then return end
  poseIn, thingsIn = poseIn - dt, thingsIn - dt
  if mine then poseIn = math.min(poseIn, wire.POSE_S)                    -- (just taken out: not when the idle word was due)
  elseif poseIn > wire.NEAR_S and clock > nearAt then                    -- (or somebody came near)
    nearAt = clock + 0.25
    if anyNear() then poseIn = wire.NEAR_S end
  end
  if poseIn <= 0 then
    local out = mine ~= nil
    poseIn = out and wire.POSE_S or wire.IDLE_S
    local t = poseNow(clock)
    if t then
      saidOff = not out
      send('rtPose', t)
    end
  elseif not mine and not saidOff then poseIn = 0 end    -- (put away: said at once)
  if thingsIn <= 0 then
    thingsIn = wire.THINGS_S
    local c = wire.changes(sent, thingsNow())
    if c then send('rtThings', c) end
  end
end

-- (called by core.lua each frame before it draws: what isn't shown again is put away)
function M.begin() mine = nil end

-- Everything you have, told again (someone new, the server back).
function M.again() sent, thingsIn, poseIn = {}, 0, 0 end

------------------------------------------------------------------------------------------
-- them, drawn

local function v3(t) return vec3(t.x, t.y, t.z) end

-- How they are now, where they said their eyes are and where they are drawn: their pose, said, eye; or nil.
local function now(id, o)
  local p = wire.at(o.track, clock)
  if not p then return nil end
  local x, y, z = wire.toGame(frame(), p.at)
  if not x then return nil end
  local eye = vec3(x, y, z)
  -- (their body has a smoothing of its own: the rod goes with it, the line's end stays where it was said to be)
  local said = eye
  local body = not p.rest and M.bodyOf and M.bodyOf(id)
  if body then
    body = body + vec3(0, 0, M.EYES_UP)
    if (body - eye):length() < M.BODY_M then eye = body end
  end
  return p, said, eye
end

local function drawAngler(id, o, dt, keep, me, drawRod)
  local p, said, eye = now(id, o)
  if not p or not p.rod or (eye - me):length() > M.DRAW_M then return end
  local cl = math.cos(p.look)
  local fwd = vec3(math.sin(p.yaw) * cl, math.cos(p.yaw) * cl, math.sin(p.look))
  local up = rig.upFor(fwd, vec3(0, 0, 1))
  local cam = { pos = eye, fwd = fwd, up = up, right = fwd:cross(up):normalized() }
  o.crank, o.spool = o.crank + p.wind * dt, o.spool - p.run * dt
  local flat = vec3(math.sin(p.yaw), math.cos(p.yaw), 0)
  local hand = p.rest and eye or eye + cam.right * M.HAND[1] + flat * M.HAND[2] + vec3(0, 0, M.HAND[3])
  local pose = { pitch = p.pitch, yaw = p.rest and 0 or rig.YAW, roll = p.rest and 0 or rig.ROLL, hand = hand, model = p.rod, reel = p.reel, crank = o.crank, spool = o.spool,
    tension = p.load }
  local e = p.finish
  local at = e and said + vec3(e.x, e.y, e.z)
  if at then
    local _, tip0 = rig.pose(cam, pose)
    if (at - tip0):length() > 0.05 then pose.line = (at - tip0):normalized() end
  end
  local f, tip = rig.pose(cam, pose)
  local who = 'o' .. id .. '_'
  local winding = p.phase == 'hooked' or p.phase == 'waiting' or p.phase == 'nibble' or p.phase == 'bite'
  local arms = { pos = eye - vec3(0, 0, M.ARMS_DOWN), fwd = fwd, up = up, right = cam.right }
  drawRod(keep, p.rod, p.reel, f, tip, not p.rest, arms, who, winding and 1 or 0)
  if not at then
    if p.phase ~= 'ready' and p.phase ~= 'charging' then return end
    at = tip - vec3(0, 0, M.HANGS_M)                    -- (the line in: the float under the tip)
    e = { kind = 'bobber', pull = 0.9 }
  end
  local c = p.fish
  if c and e.kind == 'fish' then
    visuals.place(who .. 'fish', 'fish_' .. c.id .. (c.gold and '_gold' or ''), { pos = at, fwd = v3(c.fwd), up = v3(c.up) }, c.len)
    keep[who .. 'fish'] = true
  elseif e.kind == 'bobber' or e.kind == 'lure' then
    local shape = e.kind == 'lure' and visuals.shapeOr('lure', 'bobber') or 'bobber'
    visuals.place(who .. 'float', shape, { pos = at, fwd = vec3(0, 1, 0), up = vec3(0, 0, 1) }, 1)
    keep[who .. 'float'] = true
    at = at + vec3(0, 0, 0.09)
  end
  visuals.drawLine(tip, at, e.pull)
end

-- Where a thing's middle is and its axes now, gliding to the last word; in this player's world.
local function thingNow(t)
  if not t.to or t.over and clock >= t.again then
    local x, y, z = wire.toGame(frame(), t.at)
    if not x then return nil end
    local g = t.over and groundUnder(x, y, z - t.over + M.GROUND_M)
    if g and math.abs(g + t.over - z) < M.GROUND_M then z = g + t.over end
    t.to, t.again = { pos = vec3(x, y, z), fwd = v3(t.fwd), up = v3(t.up) }, clock + M.GROUND_S
  end
  local u = t.from and math.min(1, (clock - t.t0) / M.GLIDE_S) or 1
  if u >= 1 then t.now, t.from = t.to, nil return t.to end
  local a, b = t.from, t.to
  if (a.pos - b.pos):length() > 15 then t.from = nil t.now = b return b end     -- (put somewhere else altogether)
  local fwd = a.fwd + (b.fwd - a.fwd) * u
  local up = a.up + (b.up - a.up) * u
  if fwd:length() < 0.1 or up:length() < 0.1 or fwd:normalized():cross(up:normalized()):length() < 0.1 then fwd, up = b.fwd, b.up end
  t.now = { pos = a.pos + (b.pos - a.pos) * u, fwd = fwd:normalized(), up = up:normalized() }
  return t.now
end

-- (a car part: as big as it is each way)
local function stretched(look) return look.stretch and vec3(look.stretch[1], look.stretch[2], look.stretch[3]) or nil end

-- A thing packed in a car, in its place there (cars: their frames, found once a frame). It's only looked at: what's in somebody's
-- car is theirs.
local function drawPacked(who, t, keep, me, cars)
  local no = t.at[5]
  if cars[no] == nil then
    local o = M.carObj and M.carObj(no)
    if o then places.zones(o) end                      -- (read once: it knows where the car's frame begins)
    cars[no] = o and places.frame(o) or false
  end
  local f, look = cars[no], places.look(t.look)
  if not (f and look) or (f.o - me):length() > M.CAR_M then return end
  local at = { pos = places.toWorld(f, { t.at[2] / 100, t.at[3] / 100, t.at[4] / 100 }), fwd = places.dir(f, { t.fwd.x, t.fwd.y, t.fwd.z }),
    up = places.dir(f, { t.up.x, t.up.y, t.up.z }) }
  local key, s = who .. t.key, look.scale
  visuals.place(key, look.shape, at, stretched(look) or vec3(s, s * (look.fold or 1), s))
  keep[key] = true
  if look.also then
    visuals.place(key .. '_on', look.also, at, 1)
    keep[key .. '_on'] = true
  end
end

local function drawThing(who, t, keep, me, still)
  local n = thingNow(t)
  if not n or (n.pos - me):length() > M.THING_M then return end
  local look = places.look(t.look)
  if not look then return end
  local right = n.fwd:cross(n.up):normalized()
  local up = right:cross(n.fwd):normalized()
  -- (the word is where its middle is; the model's own origin is elsewhere in its box)
  local b, s = look.box, look.scale
  local at = { fwd = n.fwd, up = up, pos = n.pos - right * ((b[1] + b[4]) / 2 * s) - n.fwd * ((b[2] + b[5]) / 2 * s) - up * ((b[3] + b[6]) / 2 * s) }
  local key = who .. t.key
  visuals.place(key, look.shape, at, stretched(look) or s)
  keep[key] = true
  if look.also then
    visuals.place(key .. '_on', look.also, at, 1)
    keep[key .. '_on'] = true
  end
  local near = (n.pos - me):length() < M.LIGHT_M
  if t.lit and t.look.kind == 'lantern' then
    local flame = n.pos + up * lanterns.FLAME_UP
    visuals.place(key .. '_glow', 'lantern_glow', { pos = flame, fwd = n.fwd, up = up }, 1)
    keep[key .. '_glow'] = true
    if near then M.lamps[key] = flame end
  elseif t.look.kind == 'fire' and near then
    local r = t.more
    campsite.drawBowl(key, { pos = at.pos, fwd = n.fwd, up = up, x = right }, { logs = r.fuel, lit = t.lit, flames = r.flames or 1, hot = r.hot, fish = r.fish },
      keep, still)
    if t.lit then M.fires[#M.fires + 1] = { pos = at.pos, flames = r.flames or 1 } end
  end
end

-- drawRod: angler.lua's. keep: the drawn ones' keys go in; still: paused (nothing sounds).
function M.draw(dt, keep, drawRod, still)
  if next(M.lamps) then M.lamps = {} end
  if #M.fires > 0 then M.fires = {} end
  if not next(others) then return end
  local me, cars = core_camera.getPosition(), {}
  for id, o in pairs(others) do
    drawAngler(id, o, dt, keep, me, drawRod)
    local who = 't' .. id .. '_'
    for _, t in pairs(o.things) do
      if t.at[1] == 2 then drawPacked(who, t, keep, me, cars) else drawThing(who, t, keep, me, still) end
    end
  end
end

-- Who sits where, as they said last: id -> { car, seat } (session.lua puts them there).
function M.seats()
  local out = {}
  for id, o in pairs(others) do
    local l = o.track.list
    local p = l[#l] and clock - (o.track.heard or -1e9) < wire.LOST_S and l[#l].pose
    if p and p.car then out[id] = { car = p.car, seat = p.seat } end
  end
  return out
end
-- (yours changed: told at once)
function M.seated() poseIn = 0 end

-- (the world's origin moved: everything found again from where it was said to be)
function M.rebased()
  for _, o in pairs(others) do
    for _, t in pairs(o.things) do t.to, t.now, t.from = nil, nil, nil end
  end
end

------------------------------------------------------------------------------------------
-- what you look at, for sharing.lua

function M.thing(id, key) return others[id] and others[id].things[key] end
-- Where another angler's eyes are, or nil (not heard of lately).
function M.eyeOf(id)
  local o = others[id]
  return o and select(3, now(id, o)) or nil
end

-- Where one of them was when they last said so, however long ago: a vec3 (far ones say it every few seconds), or nil.
function M.whereIs(id)
  local o = others[id]
  local l = o and o.track.list[#o.track.list]
  local x, y, z = nil, nil, nil
  if l then x, y, z = wire.toGame(frame(), l.pose.at) end
  return x and vec3(x, y, z) or nil
end

-- The thing of another's the eyes rest on, as items.lookAt has yours: whose, its key, how far; ok(t): only such.
function M.lookAt(camPos, camFwd, ok)
  local who, key, best
  for id, o in pairs(others) do
    for k, t in pairs(o.things) do
      if t.now and (not ok or ok(t)) then
        local d = t.now.pos - camPos
        if items.TALL[t.look.kind] and props[t.look.kind] then
          local b = props[t.look.kind]
          d = items.nearestOnAxis({ centre = t.now.pos, z = t.now.up * (b[6] - b[3]) }, camPos, camFwd)
        end
        local kind = t.look.kind
        if kind == 'gear' then kind = t.look.rec.kind == 'bait' and 'pack' or t.look.rec.kind end
        local m = items.eyesOn(kind, t.look.c and t.look.c.junk, d, camFwd)
        if m and (not best or m < best) then who, key, best = id, k, m end
      end
    end
  end
  return who, key, best
end

-- The angler the eyes rest on, within m: their id.
function M.lookAtAngler(camPos, camFwd, m)
  local who, best
  for id in pairs(others) do
    local eye = M.eyeOf(id)
    if eye then
      for k = 0, 4 do                                    -- (from their eyes down to their knees)
        local d = eye - vec3(0, 0, M.TALL_M * 0.18 * k) - camPos
        local along = d:dot(camFwd)
        if along > 0.3 and along < m and (d - camFwd * along):length() < 0.32 + 0.05 * along and (not best or along < best) then
          who, best = id, along
        end
      end
    end
  end
  return who
end

-- A thing of theirs that is yours now: its picture goes at once (not when their word comes). Where it was drawn, or nil.
function M.took(id, key)
  local o = others[id]
  local t = o and o.things[key]
  if not o or key == nil then return nil end
  o.taken[key], o.things[key] = true, nil
  return t and t.now
end

-- A thing of yours that is theirs now (key: theirs for it): drawn going there from where it was (f: { pos, fwd, up }).
function M.passed(id, key, look, f)
  local o = others[id]
  if not (o and type(key) == 'number') then return end
  if o.things[key] then
    o.things[key].from, o.things[key].t0 = f, clock
    return
  end
  local at = wire.place(frame(), f.pos.x, f.pos.y, f.pos.z)
  if not at then return end
  o.things[key] = { key = key, look = look, lit = false, more = {}, at = at, fwd = f.fwd, up = f.up, to = f, now = f, held = true }
end

------------------------------------------------------------------------------------------
-- a test: you again, as another angler, dx m to the east and dy to the north, through everything a real one comes through
-- (json: there and back as text; lag: s it's late). echo(nil): off.
local late = {}
function M.echo(dx, dy, lag)
  late = {}
  if not dx then M.connect(nil) M.echoing = nil return 'alone' end
  M.connect(function(event, t)
    local copy = jsonDecode(wire.safe(jsonEncode(t)))
    local function move(p) if p[1] == 1 then
      local lat = p[2] / 1e7
      p[2], p[3] = p[2] + math.floor(dy / 111320 * 1e7), p[3] + math.floor(dx / (111320 * math.cos(math.rad(lat))) * 1e7)
    else p[2], p[3] = p[2] + dx * 100, p[3] + dy * 100 end end
    if event == 'rtPose' then move(copy.p) elseif event == 'rtThings' then for _, one in ipairs(copy.add or {}) do move(one.p) end end
    late[#late + 1] = { at = clock + (lag or 0.08) * (0.6 + 0.8 * math.random()), event = event, t = copy }
  end)
  M.echoing = true
  M.named('echo', 'Echo')
  return 'echo'
end
function M.echoed()
  while late[1] and late[1].at <= clock do
    local m = table.remove(late, 1)
    if m.event == 'rtPose' then M.hearPose('echo', m.t) elseif m.event == 'rtThings' then M.hearThings('echo', m.t) else M.hearHand('echo', m.t) end
  end
end

return M
