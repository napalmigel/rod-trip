-- The camp in the world: a folding chair you sit down in (and fish from), a fire bowl you feed, light and cook on, a tent
-- you pitch and sleep in. Its rules are hearth.lua's, its gear camp.lua's (each an item like any other: carried, packed in
-- the car); core.lua asks here first what E and the left mouse do with it, and has it drawn. (As in Red Dead Redemption 2
-- and The Long Dark: a place to come back to, never a chore: nothing here is needed to fish.)
local hearth = require('beamngFishing/hearth')
local forage = require('beamngFishing/forage')
local camp = require('beamngFishing/camp')
local items = require('beamngFishing/items')
local visuals = require('beamngFishing/visuals')
local sfx = require('beamngFishing/sfx')
local grip = require('beamngFishing/grip')
local M = {}
local motes = visuals.motes

M.BOWL_MID = 0.1775          -- m: the fire bowl's box's middle over its feet (tools/assets/camp_shapes.py)
M.GRATE_UP = 0.358           -- m: the grate over them
M.FIRE_UP = 0.21             -- m: where the flames start
M.LIGHT_LM = 2600            -- lm: a good fire's light ...
M.LIGHT_M = 15               -- m: ... as far as it reaches
M.LIGHT_COLOR = { 1.0, 0.56, 0.22 }
M.LIGHT_HZ = 14              -- its flicker, times a second
M.SEAT_EYE_S = 0.45          -- s the sitting down takes (then you're held still)
M.TENT_AHEAD = 2.4           -- m ahead of you the tent is pitched
M.DAWN, M.DUSK = 6.0, 19.5   -- h you wake at
M.SLEEP_S = 2.6              -- s it stays dark

local cx                     -- core.lua's: { P, save, st, send, player, setDown, note, passTime, hour, setHour, clockIsReal, rain }
local seat = nil             -- { rec, pos, fwd, t, key }: sitting (the chair's drawn, no item meanwhile: you'd be inside it), or in
                             -- another angler's (theirs: sharing.lua's word for it; they have it drawn)
local asleep = nil           -- { t, to, done }
local lights = {}            -- item id (or another angler's fire's key) -> { id, at, seen }
local clock, frames = 0, 0
local wearAt, burnSaveAt = 0, 0

function M.setup(c) cx = c end

local function say(text, sound, volume, pitch)
  cx.st().banner = text
  if sound then sfx.play(sound, volume, pitch) end
  cx.send()
end

local function walker(cmd)
  local v = getPlayerVehicle and getPlayerVehicle(0)
  if v and v:getJBeamFilename() == 'unicycle' then
    v:queueLuaCommand("local c = controller.getControllerSafe('playerController') " .. cmd)
    return v
  end
end

------------------------------------------------------------------------------------------
-- the chair

function M.seated() return seat ~= nil end

local function flat(v)
  local f = vec3(v.x, v.y, 0)
  return f:length() > 1e-3 and f:normalized() or vec3(0, 1, 0)
end

local function groundAt(p)
  local z = be and be.getSurfaceHeightBelow and be:getSurfaceHeightBelow(vec3(p.x, p.y, p.z + 0.6))
  return z and z > -1e5 and z or p.z
end

-- Can you sit in it: on your own feet, the chair on the ground (in a boat or a car you'd be put under it).
local function canSit(it, id)
  local v = getPlayerVehicle and getPlayerVehicle(0)
  if not (v and v:getJBeamFilename() == 'unicycle') or it.tether then return false end
  local f = items.frame(id)
  return f ~= nil and f.y ~= nil and not items.carUnder(f.centre)
end

local function sit(id, it)
  if seat then M.stand() end                             -- (from one chair to another)
  local f = items.frame(id)
  local v = getPlayerVehicle and getPlayerVehicle(0)
  if not (f and f.y and v) then return end
  items.remove(id)
  cx.st().lookItem = nil
  M.sitAt(f.centre, f.y, it.data, nil, id)
end

-- Down in a chair (centre: its middle, y: the way it faces): yours (rec, its id before) or somebody else's (theirs).
function M.sitAt(centre, y, rec, theirs, key)
  local v = getPlayerVehicle and getPlayerVehicle(0)
  if not (v and v:getJBeamFilename() == 'unicycle') then return false end
  if seat then M.stand() end
  local at = vec3(centre.x, centre.y, centre.z - 0.45)
  at.z = groundAt(vec3(at.x, at.y, at.z))
  seat = { rec = rec, pos = at, fwd = flat(y), t = 0, theirs = theirs, key = key }
  v:setPositionRotation(at.x, at.y, at.z + 0.62, 0, 0, 0, 1)
  if rawget(_G, 'gameplay_walk') and gameplay_walk.setRot then pcall(gameplay_walk.setRot, seat.fwd, vec3(0, 0, 1)) end
  walker('c.crouch(-1)')
  cx.note('sit')
  say(nil, 'creak')
  return true
end

-- Whose chair you sit in (sharing.lua's word), or nil: your own, or none.
function M.guestOf() return seat and seat.theirs end
-- Your own you sit in, for the others to see: { key, pos (on the ground), fwd }, or nil.
function M.seatThing() return seat and seat.rec and { key = seat.key, pos = seat.pos, fwd = seat.fwd } or nil end

function M.stand()
  if not seat then return end
  local s = seat
  seat = nil
  local v = walker('c.setFreeze(0) c.crouch(1)')
  if v then
    -- up, and a step ahead: clear of the chair
    local p = s.pos + s.fwd * 0.75
    v:setPositionRotation(p.x, p.y, groundAt(vec3(p.x, p.y, s.pos.z)) + 0.65, 0, 0, 0, 1)
    walker('c.crouch(1)')
  end
  if s.theirs then cx.leftSeat(s.theirs) else cx.setDown(s.rec, s.pos + vec3(0, 0, 0.02), s.fwd * -1) end   -- (facing as it did)
  sfx.play('creak', 0.6, 1.15)
  cx.send()
end

------------------------------------------------------------------------------------------
-- the fire bowl

local function woodInBag() return camp.count(cx.P(), 'wood') end

local function catchText(g)
  local u, what = hearth.food(g)
  local name = g.c.name or 'Fish'
  if what == 'raw' then return string.format('%s · %d %%%s', name, math.floor(100 * math.min(1, u / hearth.DONE)),
    not g.turned and u >= hearth.TURN_AT[1] and ' · turn it!' or '') end
  return name .. ' · ' .. (({ burnt = 'burnt', uneven = 'burnt on one side', good = 'done', perfect = 'perfect' })[what])
end

-- Wood on it: a bundle from your hands (from: its item), or out of the backpack.
local function feed(rec, from)
  local ok, why = hearth.addWood(rec)
  if not ok then return say(why, 'fail') end
  if from then
    local it = items.get(from)
    cx.take(it.data)
    items.remove(from)
  else
    cx.P().camp.wood = woodInBag() - 1
  end
  cx.save()
  say(rec.lit and 'Wood added' or 'Wood added · light the fire', 'thud', 0.8, 1.2)
end

local function toGrill(rec, id)
  local it = items.get(id)
  local ok, why = hearth.grill(rec, it.data)
  if not ok then return say(why, 'fail') end
  items.remove(id)
  cx.save()
  say((it.data.name or 'Fish') .. ' on the grate · turn it halfway', 'flap', 0.5)
end

local function eat(rec)
  local g = rec.grill
  rec.grill = nil
  M.eaten(g)
end

-- A fish off a grate (g: hearth.lua's; yours or somebody else's), eaten by you.
function M.eaten(g)
  local s, what = hearth.eat(cx.P(), g)
  cx.save()
  if what == 'raw' then return say('Still raw', 'fail') end
  sfx.play('munch')
  cx.note('cook')
  local min = math.floor(s / 60 + 0.5)
  say(({ burnt = 'Burnt meal', uneven = 'Half-burnt meal', good = 'Good meal', perfect = 'Perfect meal' })[what]
    .. string.format(' · steadier hands for %d min', min))
end

-- What E does at the bowl now, and its prompt.
local function fireAct(rec)
  local g = rec.grill
  if g then
    local _, what = hearth.food(g)
    if what ~= 'raw' then return 'Eat', function() eat(rec) end end
    if hearth.hot(rec) then
      if g.turned then return nil end
      return 'Turn over', function() hearth.turn(rec) cx.save() say(nil, 'flap', 0.4, 0.8) end
    end
    -- (raw, and the fire too low or out: wood on it, lit again, as without a fish)
    if rec.lit and woodInBag() <= 0 then return nil end
  end
  if not rec.fuel then
    if woodInBag() > 0 then return string.format('Add wood (%d)', woodInBag()), function() feed(rec) end end
    return nil
  end
  if not rec.lit then
    return 'Light', function()
      hearth.light(rec)
      cx.save()
      cx.note('fire')
      say(nil, 'match')
    end
  end
  if woodInBag() > 0 and rec.fuel < hearth.FUEL_MAX - hearth.LOG_S * 0.6 then
    return string.format('Add wood (%d)', woodInBag()), function() feed(rec) end
  end
  return 'Put out', function() hearth.putOut(rec) cx.save() say('Fire put out', 'splash', 0.35, 1.4) end
end

------------------------------------------------------------------------------------------
-- sticks for it, lying under the trees (core.lua: the left mouse held, as for worms)

local forests, forestsAt = nil, -99                      -- (their names: an object kept could be gone the next frame)

-- A tree or a bush within m of pos? (The game's forests, BeamNG.Earth's trees among them: tallM high at least.)
function M.treeNear(pos, m, tallM)
  if not (scenetree and scenetree.findClassObjects) then return false end
  if not forests or clock - forestsAt > 5 or clock < forestsAt then
    forests, forestsAt = scenetree.findClassObjects('Forest') or {}, clock
  end
  local ok, found = pcall(function()
    for _, n in ipairs(forests) do
      local f = scenetree.findObject(n)
      local d = f and f:getData()
      for _, it in ipairs(d and d:getItemsCircle(pos, m) or {}) do
        local b = it:getWorldBox()
        local at = b.maxExtents.z - b.minExtents.z >= tallM and it:getPosition()
        if at and forage.dropsSticks(at.x, at.y) then return true end
      end
    end
    return false
  end)
  if not ok then forests = nil end                       -- (a forest gone meanwhile: looked for again)
  return ok and found
end

-- A bundle of them gathered at a point on the ground: it lies there, tied up.
function M.gathered(at)
  local p = cx.P()
  p.camp.wood = woodInBag() + 1
  local rec = camp.setDown(p, 'wood')
  local fwd = flat(core_camera.getForward())
  if rec then cx.setDown(rec, vec3(at.x, at.y, at.z + 0.12), fwd:cross(vec3(0, 0, 1))) end
  cx.save()
  say('Firewood gathered', 'thud', 0.6, 1.3)
end

------------------------------------------------------------------------------------------
-- the tent

local function pitch(id, it)
  local p = cx.player()
  local fwd = flat(core_camera.getForward())
  local at = p.pos + fwd * M.TENT_AHEAD
  local z = groundAt(vec3(at.x, at.y, p.pos.z))
  if math.abs(z - groundAt(p.pos)) > 0.7 then return say('Too steep here', 'fail') end
  if cx.wet(at.x, at.y) then return say('Not in the water', 'fail') end
  local rec = it.data
  rec.up = true
  items.remove(id)
  -- (its door to you: a thing spawned along dir has its own front, +y, the other way, as the game's cars have)
  local new = items.spawn('tentup', rec, vec3(at.x, at.y, z + 0.02), fwd)
  if not new then rec.up = nil cx.setDown(rec) return end
  cx.st().lookItem = nil
  cx.save()
  cx.note('tent')
  say('Tent pitched', 'zip')
end

local function strike(id, it)
  local f = items.frame(id)
  local rec = it.data
  rec.up = nil
  items.remove(id)
  cx.st().lookItem = nil
  cx.setDown(rec, f and vec3(f.centre.x, f.centre.y, groundAt(f.centre) + 0.05) or nil)
  cx.save()
  say('Tent packed', 'zip', 0.9, 1.2)
end

-- When you'd wake: the hour, and how long that is.
function M.wake(h)
  h = tonumber(h) or 12
  local to = (h >= M.DUSK - 2.5 or h < M.DAWN - 0.5) and M.DAWN or M.DUSK
  local long = (to - h) % 24
  return to, long
end

function M.sleep()
  if asleep then return end
  local to, long = M.wake(cx.hour())
  local function dark()
    asleep = { t = 0, to = to, long = long }
    sfx.play('zip')
    cx.send()                                            -- (the HUD goes dark: its own, the game's fade shows a car)
  end
  -- (on a road with others: when everybody lies down)
  local all = cx.night
  if all and all.on() then
    if all.lying() then all.up() say('Up again', 'zip', 0.9) return end
    all.lie(dark, long)
    local up = all.awake()
    if #up > 0 then say('Waiting for ' .. table.concat(up, ', '), 'zip', 0.9) end
    return
  end
  dark()
end

-- Hours gone by at once (a night in the tent; trip mode's shutdown): what ages does, the fires burn down, the clock moves on (to: the
-- hour it is then). Nothing where the clock is the real one: returns that ('together', true) then.
function M.skip(long, to)
  local real = cx.clockIsReal()
  local all = cx.night and cx.night.on()
  if real and not all then return real end
  cx.passTime(long)
  local h = tonumber(cx.hour())
  if (to or h) and not all then cx.setHour(to or (h + long) % 24) end      -- (with others the road's own clock goes on: commons.lua)
  for _, it in pairs(items.all()) do                     -- (the fires burnt down meanwhile, what lay on them with them)
    if it.kind == 'fire' and it.data.lit then
      hearth.burn(it.data, long * 3600)
      it.data.grill = nil
    end
  end
  return false
end

local function updateSleep(dt)
  if not asleep then return end
  local a = asleep
  a.t = a.t + dt
  if a.t > 1.2 and not a.done then
    a.done = true
    local real = M.skip(a.long, a.to)
    hearth.sleep(cx.P())
    cx.save()
    cx.note('sleep')
    a.text = real == 'together' and 'Rested · no time passed on the server'
      or real and 'Rested · no time passed (real-time clock)'
      or (a.to == M.DAWN and 'Dawn · rested' or 'Evening · rested')
  end
  if a.t > M.SLEEP_S then
    asleep = nil
    say(a.text, 'zip', 0.7, 1.1)
  end
end

------------------------------------------------------------------------------------------
-- what core.lua asks

-- E: on the item id (looked at, or carried; under: the one looked at while carrying). True: done here.
function M.use(id, carrying, under)
  local it = items.get(id)
  if not it then return false end
  local on = carrying and under and items.get(under)
  if on and on.kind == 'fire' and (it.kind == 'fish' or it.kind == 'wood') then
    if it.kind == 'fish' then toGrill(on.data, id) else feed(on.data, id) end
    return true
  end
  if carrying then return false end
  if it.kind == 'chair' then
    if not canSit(it, id) then return false end          -- (into the backpack, as any thing)
    sit(id, it)
    return true
  end
  if it.kind == 'tent' then pitch(id, it) return true end
  if it.kind == 'tentup' then M.sleep() return true end
  if it.kind == 'fire' then
    local _, act = fireAct(it.data)
    if act then act() return true end
    if it.data.grill then say(hearth.hot(it.data) and 'Not done yet' or 'Fire too low: add wood', 'fail') return true end
    return false                                         -- (empty, and no wood: into the backpack)
  end
  return false
end

-- The left mouse pressed on it: true if that isn't picking it up.
function M.grab(id)
  local it = items.get(id)
  if not it then return false end
  if it.kind == 'tentup' then strike(id, it) return true end
  if it.kind == 'fire' and (it.data.lit or it.data.grill) then
    say(it.data.lit and 'Too hot to carry: put out the fire first' or 'Take the fish off first', 'fail')
    return true
  end
  return false
end

-- A carried thing let go over the bowl: a fish onto the grate, wood into the fire. True: it went there.
function M.letGo(id, under)
  local it, on = items.get(id), under and items.get(under)
  if not (it and on and on.kind == 'fire' and (it.kind == 'wood' or (it.kind == 'fish' and hearth.hot(on.data)))) then return false end
  if it.kind == 'fish' then
    if on.data.grill or it.data.junk or (it.data.kg or 0) > hearth.GRILL_KG then return false end
    toGrill(on.data, id)
  else
    feed(on.data, id)
  end
  return items.get(id) == nil
end

-- The keys at the crosshair, for the camp's things; nil: not one of them (or nothing special).
function M.keys(id, carrying, under)
  local it = items.get(id)
  if not it then return nil end
  local on = carrying and under and items.get(under)
  if on and on.kind == 'fire' then
    if it.kind == 'fish' and hearth.hot(on.data) and not on.data.grill then return { { key = 'LMB', text = grip.put('on the grate') } } end
    if it.kind == 'wood' then return { { key = 'LMB', text = grip.put(on.data.lit and 'on the fire' or 'in the bowl') } } end
  end
  if carrying then return nil end
  local carry = { key = 'LMB', text = grip.TAKE }
  if it.kind == 'chair' then return { { key = 'E', text = canSit(it, id) and 'Sit down' or grip.PACK }, carry } end
  if it.kind == 'wood' then return grip.lying() end
  if it.kind == 'tent' then return { { key = 'E', text = 'Pitch tent' }, carry } end
  if it.kind == 'tentup' then
    local to, long = M.wake(cx.hour())
    return { { key = 'E', text = cx.clockIsReal() and 'Rest'
      or string.format('Sleep until %s (%d h)', to == M.DAWN and 'dawn' or 'evening', math.max(1, math.floor(long + 0.5))) },
      { key = 'LMB', text = 'Pack up' } }
  end
  if it.kind == 'fire' then
    local text = fireAct(it.data)
    local out = {}
    if text then out[1] = { key = 'E', text = text }
    elseif not it.data.grill then out[1] = { key = 'E', text = grip.PACK } end
    if not (it.data.lit or it.data.grill) then out[#out + 1] = carry end
    return out
  end
end

-- The line under its name.
function M.detail(id)
  local it = items.get(id)
  if not it then return nil end
  if it.kind == 'fire' then
    local r = it.data
    if r.grill then return catchText(r.grill) .. (not hearth.hot(r) and ' · fire too low' or '') end
    if r.lit then
      local min = math.max(1, math.floor((r.fuel or 0) / 60 + 0.5))
      return (hearth.hot(r) and 'Burning' or 'Embers') .. string.format(' · %d min of wood', min)
    end
    return r.fuel and 'Not lit' or (woodInBag() > 0 and 'Empty' or 'Empty · needs firewood')
  elseif it.kind == 'tentup' then return 'Sleeping bag inside'
  elseif it.kind == 'chair' then return 'Sitting: fish bite sooner'
  end
end

-- Do you sit in your chair, or by a fire that burns? (Somebody is there, though no key is pressed: trip/rest.lua.)
function M.watched(p)
  if seat then return true end
  for id, it in pairs(items.all()) do
    local f = it.kind == 'fire' and it.data.lit and p and items.frame(id)
    if f and (f.centre - p.pos):length() < hearth.WARM_M then return true end
  end
  return false
end

-- What the camp does for you now (hearth.helps). also(helps): what a trip makes of it (trip/robot.lua: a squeaky one scares the fish).
M.also = nil
function M.helps()
  local h = hearth.helps(cx.P(), seat ~= nil)
  if M.also then M.also(h) end
  return h
end

function M.hud(s)
  s.seated, s.asleep = seat ~= nil or nil, asleep ~= nil or nil
  local c, out = cx.P().comfort or {}, {}
  for _, k in ipairs({ 'warm', 'fed', 'rested' }) do
    if c[k] then out[#out + 1] = { id = k, min = math.max(1, math.ceil(c[k] / 60)) } end
  end
  if #out > 0 then s.comfort = out end
end

------------------------------------------------------------------------------------------
-- every frame

-- A bowl's frame: where it stands, its axes.
local function bowl(id)
  local f = items.frame(id)
  if not (f and f.x and f.z) then return nil end
  local z, y = f.z:normalized(), f.y:normalized()
  return { pos = f.centre - z * M.BOWL_MID, fwd = y, up = z, x = f.x:normalized() }
end

-- p: the player (nil: none), dt: the game's seconds.
function M.update(dt, p)
  clock = clock + dt
  updateSleep(dt)
  if seat then
    seat.t = seat.t + dt
    if not (p and p.walking) or p.boat then M.stand()
    elseif seat.t > M.SEAT_EYE_S and not seat.held then
      seat.held = true
      walker('c.setFreeze(1)')
      seat.off = seat.pos - vec3(p.veh:getPosition())
      seat.again = 1
    elseif seat.off then
      seat.again = seat.again - dt
      if seat.again <= 0 then seat.again = 1 walker('c.setFreeze(1)') end   -- (a reset lets the walker go)
      seat.pos = vec3(p.veh:getPosition()) + seat.off   -- (BeamNG.Earth's origin moves under you both)
    end
  end
  local byFire, burning = false, false
  for id, it in pairs(items.all()) do
    if it.kind == 'fire' then
      local r = it.data
      if r.lit then
        burning = true
        local f = bowl(id)
        if f and (f.up.z < 0.6 or cx.wet(f.pos.x, f.pos.y, f.pos.z)) then
          hearth.putOut(r)
          r.grill = nil
          say(f.up.z < 0.6 and 'Fire bowl fell over' or 'Water put the fire out', 'splash', 0.5)
        elseif hearth.burn(r, dt, cx.rain()) then
          say('Fire burned out')
          cx.save()
        end
        local e = hearth.cook(r, dt)
        if e then
          say(({ turn = 'Turn the fish!', done = 'Fish done', burnt = 'Fish burning!' })[e], e == 'burnt' and 'fail' or 'biteCue', 0.6)
        end
        if p and f and (p.pos - f.pos):length() < hearth.WARM_M then byFire = true end
      end
    end
  end
  for _, f in ipairs(cx.fires and cx.fires() or {}) do   -- (another angler's warms you as well)
    if p and (p.pos - f.pos):length() < hearth.WARM_M then byFire = true end
  end
  if burning then                                        -- (the wood burnt so far, kept now and then)
    burnSaveAt = burnSaveAt + dt
    if burnSaveAt > 60 then burnSaveAt = 0 cx.save() end
  end
  wearAt = wearAt + dt
  if wearAt > 1 then
    hearth.wear(cx.P(), wearAt, byFire)
    wearAt = 0
  end
end

local function lightOf(id, pos, flames)
  local l = lights[id]
  local o = l and scenetree.findObjectById and scenetree.findObjectById(l.id)
  if not o then
    if not createObject then return end
    o = createObject('PointLight')
    if not o then return end
    local c = M.LIGHT_COLOR
    pcall(function()
      o.canSave = false
      o:setField('color', 0, string.format('%.3f %.3f %.3f 1', c[1], c[2], c[3]))
      o:setField('castShadows', 0, '1')                  -- (one fire: the camp's long shadows are worth it)
      o.radius = M.LIGHT_M
      o.isEnabled = true
    end)
    o:registerObject('')
    if scenetree.MissionGroup then pcall(function() scenetree.MissionGroup:addObject(o) end) end
    l = { id = o:getId(), at = -1 }
    lights[id] = l
  end
  l.seen = frames
  if clock >= l.at then
    l.at = clock + 1 / M.LIGHT_HZ
    local t = clock
    local w = 0.80 + 0.10 * math.sin(t * 9.1) + 0.07 * math.sin(t * 17.3 + 1) + 0.05 * math.sin(t * 31.7 + 2)
    pcall(function()
      o:setPosition(pos + vec3(0.03 * math.sin(t * 7.7), 0.03 * math.sin(t * 6.1 + 1), 0.02 * math.sin(t * 11)))
      o.intensity = M.LIGHT_LM * flames * w
      o:postApply()
    end)
  end
end

local function dark(id)
  local l = lights[id]
  if not l then return end
  local o = scenetree.findObjectById and scenetree.findObjectById(l.id)
  if o then o:delete() end
  lights[id] = nil
end

-- A fire bowl (id: its key; f: its frame): the logs, the flames, the light, the fish on the grate. r: { logs, lit, flames (0..1),
-- hot, fish = { id, gold, len, u, turned } }. Yours, and another angler's (company.lua).
function M.drawBowl(id, f, r, keep, still)
  local up = vec3(0, 0, 1)
  if r.logs or r.lit then
    visuals.place('logs' .. id, 'fire_logs', f, 1)
    keep['logs' .. id] = true
  end
  if r.lit then
    local at = f.pos + f.up * M.FIRE_UP
    visuals.place('embers' .. id, 'fire_embers', f, 1)
    keep['embers' .. id] = true
    -- (low while something lies on the grate: it's cooked over the embers, and you see it)
    local high = r.flames > 0.4 and not r.fish
    motes.steady('fire' .. id, high and 'flame' or 'flameLow', at, up)
    if r.flames > 0.4 then motes.steady('fire2' .. id, 'flameLow', at + f.x * 0.08, up) end
    motes.steady('smoke' .. id, 'smoke', at + up * 0.45, up)
    motes.steady('sparks' .. id, 'embers', at + up * 0.05, up)
    lightOf(id, at + up * 0.32, r.flames)
    if not still then sfx.loop('fire' .. id, 'fire', { pos = at, volume = 0.55 + 0.45 * r.flames, pitch = 1, ref = 4, max = 60 }) end
  end
  local g = r.fish
  if g then
    -- the fish on the grate, on its side, turned over once; steam and spatter while it cooks
    local len = math.min(0.75, g.len or 0.35)
    local top = f.pos + f.up * (M.GRATE_UP + 0.045 * len + 0.004)
    local shape = g.u > 0.45 and 'fish_grilled' or ('fish_' .. tostring(g.id) .. (g.gold and '_gold' or ''))
    visuals.place('grill' .. id, shape, { pos = top + f.x * (len * 0.5), fwd = f.x, up = f.fwd * (g.turned and -1 or 1) }, len)
    keep['grill' .. id] = true
    if r.hot then
      motes.steady('steam' .. id, 'steam', top, up)
      if not still then sfx.loop('grill' .. id, 'sizzle', { pos = top, volume = 0.6 + 0.4 * math.min(1, g.u), pitch = 0.95 + 0.1 * math.min(1.5, g.u), ref = 2.5, max = 25 }) end
    end
  end
end

-- keep: the models drawn this frame (a set, filled in); still: paused (nothing sounds).
function M.draw(keep, still)
  frames = frames + 1
  if seat and not seat.theirs then
    visuals.place('seat', 'stow_chair', { pos = seat.pos, fwd = seat.fwd, up = vec3(0, 0, 1) }, 1)
    keep.seat = true
  end
  for id, it in pairs(items.all()) do
    if it.kind == 'fire' then
      local r, f = it.data, bowl(id)
      local g = r.grill
      if f then
        M.drawBowl(id, f, { logs = r.fuel ~= nil, lit = r.lit, flames = hearth.flames(r), hot = hearth.hot(r),
          fish = g and { id = g.c.id, gold = g.c.gold, len = g.c.len, u = hearth.food(g), turned = g.turned } }, keep, still)
      end
    end
  end
end

-- (after all the fires were drawn, the others' too: the light of one that wasn't goes out)
function M.drawn()
  for id, l in pairs(lights) do if l.seen ~= frames then dark(id) end end
end

-- How light the fires make a place (0..1), for the fish at night (lights.lua).
function M.lightAt(pos)
  local best = 0
  for id, it in pairs(items.all()) do
    if it.kind == 'fire' and it.data.lit then
      local f = items.frame(id)
      local d = f and (f.centre - pos):length() or math.huge
      best = math.max(best, hearth.flames(it.data) * math.max(0, math.min(1, (M.LIGHT_M - d) / (M.LIGHT_M - 4))))
    end
  end
  for _, f in ipairs(cx and cx.fires and cx.fires() or {}) do
    best = math.max(best, f.flames * math.max(0, math.min(1, (M.LIGHT_M - (f.pos - pos):length()) / (M.LIGHT_M - 4))))
  end
  return best
end

-- The mod going, or the level: up from the chair, the lights out (gone: the level took everything).
function M.leave(gone)
  if gone then seat, asleep, lights = nil, nil, {} return end
  if seat then
    seat = nil
    walker('c.setFreeze(0) c.crouch(1)')
  end
  asleep = nil
  for id in pairs(lights) do dark(id) end
end

return M
