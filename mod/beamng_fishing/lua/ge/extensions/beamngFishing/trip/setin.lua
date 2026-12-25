-- A part carried with both hands, set into its place on a car, loose, and bolted on (docs/trip/design.md §3; My Summer Car's way): a big, heavy
-- part is hard to turn and push into a car. So in the hands it's no physical thing: it pushes nothing, it's turned the way it sits in the car you stand
-- at, and near its place it goes there by itself and shows whether it fits, see-through: orange, or grey with the reason in a line. E sets it in, loose,
-- your hands are free; the unbolter does its nuts up, or your hand and a ratchet, slower; with the last of them the car is made anew with it (workshop.lua's
-- fit). Till then it's this thing still, at its place in the car's frame, and if the car is moved it falls out and lies beside it.
-- One thing the whole time, never a copy: what you see in the car is what you carried. Its record is on the profile's `dropped` as any thing's that lies
-- about, with rec.set = { car = the car's record's id, unit, n = nuts done }: with the game closed, or the car put away, it's set in again when that car is
-- there again (M.back).
-- The rules at the top are pure (tests/test_setin.lua).
local items = require('beamngFishing/items')
local units = require('beamngFishing/trip/units')
local smalls = require('beamngFishing/trip/smalls')
local places = require('beamngFishing/places')
local trunk = require('beamngFishing/trunk')
local sfx = require('beamngFishing/sfx')

local M = {}

M.NUT_S = 0.62              -- s a nut takes with the gun
M.HAND_X = 3                -- ... and so many times that by hand
M.LOW_M = 0.32              -- m its top is under your eyes: you see the car over it
M.REACH_M = 0.38            -- m from you to its near side ...
M.SMALL_M = 0.30            -- ... and so much farther off, a little thing: a box at arm's length, not under your nose
M.CLEAR_M = 0.04            -- m it's held over the ground at least
M.SEE_M = 2.3               -- m you see (and reach) a loose one from
M.AIM_M = 0.05              -- m the eyes may miss it by
M.NEAR_M = 1.5              -- m from a car's outside, any side of it, and a part goes to its place on it (a gearbox's is in the middle, under the floor: nobody gets near that) ...
M.TURN = 0.35               -- ... if you look its way, roughly (trunk.stand: 1 straight at it, 0 along it)
M.BY_M, M.MISS_M = 2.6, 1.2 -- m from its very place, and past it, you may be and look when it could as well be put into an open boot you look into: a van's bed is over its gearbox
M.NUTS_M = 0.6              -- m past a loose one you may look, standing at the car, and the unbolter is on its nuts all the same
M.SHIFT_M = 0.35            -- m the car has moved: it has fallen out
M.SPEED = 1.2               -- m/s it goes: the same
M.FAR_M = 45                -- m you are from a wreck with a loose part in it: it's put beside it (a wreck may be put away)
M.LID_M = 0.12              -- m past a lid's edge a part's middle may be, and it's under it
M.HEAVY_KG = 60             -- kg: heavier, and carrying it takes charge as the jack does

------------------------------------------------------------------------------------------
-- the rules

-- Where it's held. eye: { x, y, z }; fx, fy: the way you look (level, a unit); out, up: half its size toward you and upward as it's turned now (m); floor:
-- the ground's height there. As low as leaves the car in sight, never in the ground.
function M.pose(eye, fx, fy, out, up, floor)
  local far = M.REACH_M + out + math.max(0, M.SMALL_M - out)
  local z = eye[3] - M.LOW_M - up
  if floor and z < floor + up + M.CLEAR_M then z = floor + up + M.CLEAR_M end
  return eye[1] + fx * far, eye[2] + fy * far, z
end

-- How far to the side a box is held, half as wide as wide (m), so that the middle of your view is free.
M.ASIDE_M = 0.12
function M.aside(wide) return wide + M.ASIDE_M end

-- You look into an open boot of the car, or onto a seat, with a part of it in your hands: is it to go in there, or to its place? To its place if that's ready for it (grey: why not) and near
-- before you: at the tail the engine's is far, beside a van its bed lies over the gearbox's. e, way: your eyes, your look; c, half: its place (the car's own frame). Pure.
function M.loaded(e, way, c, half, grey)
  if grey then return true end
  local s2 = 0
  for k = 1, 3 do s2 = s2 + math.max(0, math.abs(e[k] - c[k]) - half[k]) ^ 2 end
  return s2 > M.BY_M ^ 2 or not M.meets(e, way, c, { 1, 0, 0 }, { 0, 1, 0 }, { 0, 0, 1 }, half, M.MISS_M)
end

-- Half the size of a box (half: x, y, z), turned (x, y: its axes, level, { x, y }), along a level way (ux, uy).
function M.span(half, x, y, ux, uy)
  return math.abs(x[1] * ux + x[2] * uy) * half[1] + math.abs(y[1] * ux + y[2] * uy) * half[2]
end

-- How it's turned where there's no car to go by: its long side across your view. Returns its y axis (level).
function M.across(half, fx, fy)
  if half[2] > half[1] then return fy, -fx end          -- (y to your right)
  return -fx, -fy                                       -- (as it sits in a car you stand before)
end

-- Does a ray (from o, unit d: { x, y, z }) meet a box (centre c, axes ax, ay, az: units, half h)? How far on, or nil. slack: m it may miss it by.
function M.meets(o, d, c, ax, ay, az, h, slack)
  local t0, t1 = 0, math.huge
  for i, a in ipairs({ ax, ay, az }) do
    local e = (c[1] - o[1]) * a[1] + (c[2] - o[2]) * a[2] + (c[3] - o[3]) * a[3]
    local f = d[1] * a[1] + d[2] * a[2] + d[3] * a[3]
    local w = h[i] + (slack or 0)
    if math.abs(f) < 1e-9 then
      if math.abs(e) > w then return nil end
    else
      local p, q = (e - w) / f, (e + w) / f
      if p > q then p, q = q, p end
      t0, t1 = math.max(t0, p), math.min(t1, q)
      if t0 > t1 then return nil end
    end
  end
  return t0
end

-- dt s of work on a loose one's nuts. l: { n (done), of, t }; byHand. Returns 'nut' when one is done, 'done' with the last; else nil. What's done stays done.
function M.turn(l, dt, byHand)
  if l.n >= l.of then return 'done' end
  l.t = (l.t or 0) + dt / (M.NUT_S * (byHand and M.HAND_X or 1))
  if l.t < 1 then return nil end
  l.t = 0
  l.n = l.n + 1
  return l.n >= l.of and 'done' or 'nut'
end

-- (out: a small part that goes in where another one is)
-- The car is made anew under the last nut, not after it: the game stands still for it (0.6 to 0.9 s, the game's own meshes, nothing to be split), and hammering is what one hears then anyway.
M.LAST_K = 0.12             -- so far into the last one
function M.last(l) return l.n == l.of - 1 and (l.t or 0) >= M.LAST_K end

-- Its card: a word, and a dot a bolt (app.vue), the tight ones lit.
function M.words(l) return 'loose' .. (l.at and l.at.out and ' · replaces the old one' or '') end
function M.dots(l) return { n = l.n, of = l.of } end

-- Has the car gone from under it? home, at: { x, y } then and now; speed: m/s, level.
function M.gone(home, at, speed)
  return speed > M.SPEED or (at[1] - home[1]) ^ 2 + (at[2] - home[2]) ^ 2 > M.SHIFT_M ^ 2
end

-- Why it can't be set in now though it has its place there (grey), or nil. d: the unit (units.lua); lifted: the car hangs on the jack; shut: what's to be said
-- of a lid that's shut over it, or nil (workshop.lua's shut).
function M.wait(d, lifted, shut)
  if d.jack and not lifted then return 'Jack up the car first' end
  return shut
end
-- ... and what's to be said instead of units.place's word while something is only set in. loose: { [unit] = anything } set in there and not bolted.
function M.instead(d, loose)
  if loose[d.id] then return 'Another one is already in place' end
  for _, x in ipairs(units.byId.engine.drops) do if x == d.id and loose.engine then return 'Bolt on the engine first' end end
end

-- The lid over a place, or nil. c: { x, y, z } or a vec3 (the car's own frame); lids: lids.lua's list; box(lid): { x0, x1, y0, y1 } it covers.
function M.under(c, lids, box)
  local x, y = c.x or c[1], c.y or c[2]
  local best, bestD
  for _, l in ipairs(lids) do
    if l.kind ~= 'door' and l.state ~= 'gone' then
      local b = box(l)
      if x > b[1] - M.LID_M and x < b[2] + M.LID_M and y > b[3] - M.LID_M and y < b[4] + M.LID_M then
        local d = math.abs(y - (b[3] + b[4]) / 2)
        if not bestD or d < bestD then best, bestD = l, d end
      end
    end
  end
  return best
end

-- Room for it on the ground before you. half: { across, along } (m, as it's turned); taken: { { x, y, hx, hy } ... } in your frame (x to your right, y ahead;
-- you stand at 0, 0); ok(x, y). Returns x, y of its middle, or nil: nowhere.
function M.room(half, taken, ok)
  local best, bestC
  for i = 0, 8 do
    for k = 0, 10 do
      local y = 0.55 + half[2] + i * 0.3
      local x = math.ceil(k / 2) * 0.35 * (k % 2 == 0 and 1 or -1)
      local cost = i * 0.3 + 0.8 * math.abs(x)
      if not bestC or cost < bestC then
        local free = true
        for _, t in ipairs(taken) do
          if math.abs(x - t[1]) < half[1] + t[3] + 0.06 and math.abs(y - t[2]) < half[2] + t[4] + 0.06 then free = false break end
        end
        if free and (not ok or ok(x, y)) then best, bestC = { x, y }, cost end
      end
    end
  end
  if best then return best[1], best[2] end
end

------------------------------------------------------------------------------------------
-- how it looks: itself, or see-through, orange where it fits, grey where it doesn't yet. Two materials of the game's own parts menu (ge/client/core.lua makes them
-- at the start: one we made later had no data bound to it and drew nothing). They show through the car's panels: a gearbox's place is under the floor.

local ctx, shop
M.LOOK = { fits = { 'VehicleHighlightMat', 0.45 }, no = { 'vehicleGhost', 0.35 } }      -- the material over it, and how much of itself is left

-- how: 'fits', 'no', nil: as it is. (Asked every frame: done once the game is ready for it.)
function M.tint(id, how)
  local it = items.get(id)
  local o = it and be:getObjectByID(id)
  if not o or it.tint == how or not o.setRenderPass then return end
  local v, meshes = core_vehicle_manager.getVehicleData(id), {}
  for _, f in pairs(v and v.vdata and v.vdata.flexbodies or {}) do if f.mesh then meshes[#meshes + 1] = f.mesh end end
  local look = how and M.LOOK[how]
  if look and not o:prepareTranslucentPermutations() then return end
  for _, m in ipairs(meshes) do o:setMeshAlpha(look and look[2] or 1, m, false) end
  o:clearRenderPass(0)
  o:clearRenderPass(3)
  if look then
    if scenetree.findObject(look[1]) then o:setRenderPass(0, look[1], meshes, false, true) end
    o:setRenderPass(3, '', meshes, true, true)
  end
  it.tint = how
end

------------------------------------------------------------------------------------------
-- its place on a car

local loose = {}            -- item id -> { item, vid, at (units.place's), rec, n, of, t, home, last, fitting }
local coming = {}           -- { vid, rec }: set in it again as soon as it stands there
local lit = nil             -- { vid, meshes, how }: the big thing on a car that's lit up
local hand = nil            -- the loose one your hand is on, the left mouse held
local rattle = 0

local function obj(id) return id and be:getObjectByID(id) end
local function flat(v) return vec3(v.x, v.y, 0):normalized() end

-- Its middle there now, and its x and y axes (world). at: units.place's. (A wheel of the other side has its face the other way.)
function M.where(vid, at, rec)
  local f = obj(vid) and shop.frameOf(vid)
  if not f then return nil end
  if at.wheel then
    local own = units.byId[rec.unit].wheel
    local k = own:sub(2, 2) == at.wheel:sub(2, 2) and 1 or -1
    return shop.hub(vid, at.wheel) or places.toWorld(f, rec.at), f.x * k, f.y * k
  end
  return places.toWorld(f, at.where or rec.at), f.x, f.y
end

-- Meshes of a car lit up, orange or grey ('fits', 'no'): where a thing with no shape of its own belongs. vid nil: none.
function M.light(vid, meshes, how)
  if lit and lit.vid == vid and lit.how == how and lit.n == #meshes then return end
  if lit then
    local o = be:getObjectByID(lit.vid)
    if o and o.clearRenderPass then o:clearRenderPass(0) end
    lit = nil
  end
  local o = vid and be:getObjectByID(vid)
  if not (o and o.setRenderPass) or not o:prepareTranslucentPermutations() then return end
  local look = M.LOOK[how][1]
  if scenetree.findObject(look) then o:setRenderPass(0, look, meshes, false, true) end
  lit = { vid = vid, how = how, n = #meshes }
end

-- Where a loose thing goes on a car (units.place's or smalls.place's), what's known of its kind, its nuts, the lid over it.
local function placeOf(vid, rec, id)
  if rec.piece then return smalls.place(vid, rec, id) end
  return units.place(shop.listOf(vid), rec, id)
end
local function there(vid, at) if at.piece then return smalls.get(vid, at.id) end return shop.listOf(vid)[at.id] end
local function nutsOf(at) return at.piece and smalls.nuts(at.id) or units.nuts(at.id) end
local function lifted(at) if at.bench then return false end if at.piece then local p = at.kind or require('beamngFishing/trip/pieces').kind(at.id) return p ~= nil and (p.at == 'jack' or p.at == 'wheel') end return units.byId[at.id].jack == true end
local function shutOver(l)
  if l.at.bench then return nil end
  if not l.at.piece then return shop.shut(l.vid, l.at.id, l.rec.at) end
  local k = require('beamngFishing/trip/pieces').kind(l.at.id)
  return k and k.at == 'bonnet' and shop.shut(l.vid, 'engine') or nil
end

-- What's set in there and not bolted: { [unit] = its entry }.
function M.on(vid)
  local out = {}
  for _, l in pairs(loose) do if l.vid == vid then out[l.at.id] = l end end
  return out
end

local function seat(l)
  items.seat(l.item, function()
    local p, x, y = M.where(l.vid, l.at, l.rec)
    if not p then return nil end
    return p, x, y
  end)
  M.tint(l.item, nil)
end

-- Set in: the thing in your hands (its item id) at that place (units.place's) of a car. n: nuts done already.
function M.set(id, at, vid, n)
  local it = items.get(id)
  if not (it and at and at.id and obj(vid)) then return false end
  local rec, car = it.data, not at.bench and (shop.cars.of(vid) or shop.cars.adopt(vid)) or nil
  local p = obj(vid):getPosition()
  local l = { item = id, vid = vid, at = at, rec = rec, n = n or 0, of = nutsOf(at), t = 0, home = { p.x, p.y } }
  loose[id] = l
  rec.set = { car = car and car.id, unit = at.id, n = l.n }
  seat(l)
  if ctx.saveProfile then ctx.saveProfile() end
  if ctx.touch then ctx.touch() end
  return true
end

local function free(l)
  loose[l.item] = nil
  l.rec.set = nil
  if hand == l then hand = nil end
end

-- Out again, into your hands, whatever nuts are on it.
function M.out(l)
  if l.fitting then return end
  free(l)
  items.pickUp(l.item, core_camera.getForward())
  sfx.play('clunk', 0.5, 1.1)
  if ctx.touch then ctx.touch() end
end

-- It falls out and lies beside the car, or where that was.
function M.fall(l, text)
  free(l)
  local at = obj(l.vid) and shop.besides(l.vid, { l.rec })[1] or nil
  local p = at and at[1]
  if not p and l.last then
    local g = be:getSurfaceHeightBelow(vec3(l.last.x, l.last.y, l.last.z + 0.5))
    p = vec3(l.last.x, l.last.y, (g and g > -1e5 and g or l.last.z) + l.rec.half[3] + 0.02)
  end
  items.settle(l.item, p, at and at[2] * -1 or nil)
  if text then
    sfx.play('landed')
    shop.say(text)
  end
  if ctx.touch then ctx.touch() end
end

-- The one your eyes rest on, near enough to work on it, or nil. (What's under a shut bonnet isn't seen.) wide: failing that, the one nearest to where you look on the car you stand at,
-- and the way to it: a gearbox's nuts are under the floor, and nobody crawls.
function M.looked(camPos, camFwd, wide)
  local best, bestT
  for id, l in pairs(loose) do
    local f = not l.fitting and items.frame(id)
    if f and f.x and (f.centre - camPos):length() < M.SEE_M + 2 then
      local function u(v) local n = v:normalized() return { n.x, n.y, n.z } end
      local t = M.meets({ camPos.x, camPos.y, camPos.z }, { camFwd.x, camFwd.y, camFwd.z }, { f.centre.x, f.centre.y, f.centre.z }, u(f.x), u(f.y), u(f.z),
        { f.x:length() / 2, f.y:length() / 2, f.z:length() / 2 }, M.AIM_M)
      if t and t < M.SEE_M and (not bestT or t < bestT) and not shutOver(l) then best, bestT = l, t end
    end
  end
  if best or not wide or not next(loose) then return best, bestT end
  local car, miss, way = trunk.beside(camPos, camFwd, M.NEAR_M, M.TURN), nil, nil
  for id, l in pairs(loose) do
    local f = car and l.vid == car.id and not l.fitting and items.frame(id)
    if f and f.x then
      local d = f.centre - camPos
      local along = d:dot(camFwd)
      local m = (d - camFwd * along):length() - math.max(f.x:length(), f.y:length(), f.z:length()) / 2
      if along > 0 and m < M.NUTS_M and (not miss or m < miss) and not shutOver(l) then best, bestT, miss, way = l, d:length(), m, d:normalized() end
    end
  end
  return best, bestT, way
end

-- The last nut is on: the car is made anew with it (shop.fit); till then you see this one there.
function M.finish(l)
  if l.fitting then return end
  l.fitting = true
  local at, why = placeOf(l.vid, l.rec, l.at.id)
  if not at then
    l.fitting, l.n = nil, 0
    shop.say(why or "Doesn't go there", 'fail')
    return
  end
  local name = at.bench and shop.lower(items.get(l.vid).data.name) or trunk.car(obj(l.vid)).name
  local function on(ok, a, does, off)
    loose[l.item], l.fitting = nil, nil
    if not ok then shop.say(tostring(a), 'fail') return end
    sfx.play('clunk', 1, 0.85)
    -- (what it changed, by the car's own numbers; and what came out for it)
    shop.say(string.format('%s bolted to the %s%s%s', l.rec.name, name, does and ' · ' .. does or '', off and off[1] and ' · removed: ' .. shop.lower(off[1].name) or ''), 'tick')
  end
  local ok
  if at.piece then ok = shop.fitSmall(l.vid, l.rec, at, l.item, on) else ok = shop.fit(l.vid, l.rec, at, l.item, on) end
  if ok == false and loose[l.item] then l.fitting, l.n = nil, l.of - 1 end      -- (the car was busy just then: the last nut once more)
end

-- dt s on its nuts: true while it goes on.
function M.work(l, dt, byHand)
  if l.fitting then return false end
  local r = M.turn(l, dt, byHand)
  if r then
    l.rec.set.n = l.n
    ctx.send()
  end
  if r == 'done' or M.last(l) then M.finish(l) end
  return true, r
end

------------------------------------------------------------------------------------------
-- looked at with empty hands: by hand, or out again

local function byHand(l)
  return { name = l.rec.name, detail = l.fitting and 'Fitting...' or M.words(l), dots = not l.fitting and M.dots(l) or nil,
    keys = { { key = 'LMB', text = 'Hold: bolt on by hand' }, { key = 'E', text = 'Take out' } },
    grab = function(on) hand = on and l or nil rattle = 0 end,
    use = function() M.out(l) end }
end
M.looker = { order = 4 }
function M.looker.look(camPos, camFwd, carrying)
  if carrying then return shop.placing(carrying) end
  local l = M.looked(camPos, camFwd)
  return l and byHand(l) or nil
end
-- ... and from beside the car, when there's nothing else there to look at (a door's handle, a filler, the boot).
M.beside = { order = 58 }
function M.beside.look(camPos, camFwd, carrying)
  if carrying or not next(loose) then return nil end
  local l = M.looked(camPos, camFwd, true)
  local into = l and ctx.outing and ctx.outing.lookedInto
  if not l or into and into(trunk.car(obj(l.vid))) then hand = nil return nil end
  return byHand(l)
end

------------------------------------------------------------------------------------------
-- the frame, and the car that goes

-- Room on the ground before you for a thing let go of (items.lua's roomFor).
function M.spot(id, it, f)
  local eye, fwd = core_camera.getPosition(), flat(core_camera.getForward())
  local right = fwd:cross(vec3(0, 0, 1))
  local x, y, h = flat(f.x), flat(f.y), { f.x:length() / 2, f.y:length() / 2, f.z:length() / 2 }
  local ax, ay = { x.x, x.y }, { y.x, y.y }
  local half = { M.span(h, ax, ay, right.x, right.y), M.span(h, ax, ay, fwd.x, fwd.y) }
  local taken = shop.taken({ o = eye, x = right, y = fwd }, { [id] = true }, 8)
  local g0 = be:getSurfaceHeightBelow(vec3(eye.x, eye.y, eye.z)) or eye.z - 1.6
  local px, py = M.room(half, taken, function(a, b)
    local p = eye + right * a + fwd * b
    local g = be:getSurfaceHeightBelow(vec3(p.x, p.y, eye.z + 0.2))
    if not g or math.abs(g - g0) > 0.5 then return false end
    local from, d = vec3(eye.x, eye.y, g0 + 0.5), vec3(p.x - eye.x, p.y - eye.y, 0)
    return not castRayStatic or castRayStatic(from, d:normalized(), d:length()) >= d:length() - 0.01
  end)
  local p = px and eye + right * px + fwd * py or vec3(f.centre)
  local g = be:getSurfaceHeightBelow(vec3(p.x, p.y, math.max(p.z, eye.z) + 0.2))
  return vec3(p.x, p.y, (g and g > -1e5 and g or p.z - h[3]) + h[3] + 0.02)
end

local function owned(vid) local r = shop.cars.of(vid) return r ~= nil and r.owner == 'you' end

function M.update(dt)
  -- (your hand goes on turning while the car is made anew with it)
  if hand and hand.fitting then
    rattle = rattle - dt
    if rattle <= 0 then rattle = 0.45 sfx.play('ratchet', 0.7, 0.9 + 0.2 * math.random()) end
  end
  -- your hand on it
  if hand and not hand.fitting and loose[hand.item] then
    if M.looked(core_camera.getPosition(), core_camera.getForward(), true) == hand then
      rattle = rattle - dt
      if rattle <= 0 then rattle = 0.45 sfx.play('ratchet', 0.7, 0.9 + 0.2 * math.random()) end
      M.work(hand, dt, true)
    end
  end
  local me = core_camera.getPosition()
  for _, l in pairs(loose) do
    local o = obj(l.vid)
    if l.fitting then                                    -- (the car is being made with it)
    elseif not o then M.fall(l)
    elseif shop.cars.busy(l.vid) then
      local p = o:getPosition()
      l.home = { p.x, p.y }
    else
      local p, v = o:getPosition(), o:getVelocity()
      l.home = l.home or { p.x, p.y }                    -- (BeamNG.Earth's origin moved: it stands where it stood)
      l.last = vec3(M.where(l.vid, l.at, l.rec) or p)
      local low = shop.lower(l.rec.name)
      if M.gone(l.home, { p.x, p.y }, math.sqrt(v.x * v.x + v.y * v.y)) then M.fall(l, 'The ' .. low .. ' fell out: not bolted on')
      elseif lifted(l.at) and not shop.jack.lifted(l.vid) then M.fall(l, 'The ' .. low .. ' fell off: not bolted on when the car was lowered')
      elseif not there(l.vid, l.at) then M.fall(l, 'The ' .. low .. ' fell off: its mount is gone')
      elseif not owned(l.vid) and (p - me):length() > M.FAR_M then M.fall(l) end
    end
  end
  for i = #coming, 1, -1 do
    local c = coming[i]
    if not obj(c.vid) then table.remove(coming, i)
    elseif not shop.cars.busy(c.vid) and items.canSpawn() then
      table.remove(coming, i)
      M.again(c.vid, c.rec)
    end
  end
end

-- One that was set in when the car was put away: there again; what doesn't go there any more lies beside it.
function M.again(vid, rec)
  local set = rec.set
  local at = set and placeOf(vid, rec, set.unit)
  if at and lifted(at) and not shop.jack.lifted(vid) then at = nil end
  local side = shop.besides(vid, { rec })[1]
  local p = side and side[1] or obj(vid):getPosition() + vec3(0, 0, 2.5)
  local id = items.spawn('part', rec, p, side and side[2] or vec3(0, 1, 0), true)
  if not id then coming[#coming + 1] = { vid = vid, rec = rec } return end
  if at then
    items.air(id, true)
    M.set(id, at, vid, math.max(0, math.min(nutsOf(at) - 1, tonumber(set.n) or 0)))
  else rec.set = nil end
end

local function put(vid, rec)
  for _, r in ipairs(ctx.P().dropped or {}) do
    if type(r) == 'table' and type(r.set) == 'table' and r.set.car == rec.id then
      local there = false
      for _, l in pairs(loose) do there = there or l.rec == r end
      if not there then coming[#coming + 1] = { vid = vid, rec = r } end
    end
  end
end

-- The car goes out of the world: what's set in it goes with it (its record says so), or lies there if you stand by (it was sold, or towed).
local function away(vid)
  local me = core_camera and core_camera.getPosition()
  for id, l in pairs(loose) do
    if l.vid == vid and not l.fitting then
      if me and l.last and (l.last - me):length() < 30 then M.fall(l)
      else
        loose[id] = nil
        items.remove(id)
      end
    end
  end
end

-- What a driver is told who sits down in a car with something only set in, or nil.
function M.warn(vid)
  for _, l in pairs(loose) do if l.vid == vid then return 'The ' .. shop.lower(l.rec.name) .. ' is not bolted on: it falls out when you drive' end end
end

-- Records that say they sit in a car that is nowhere any more: beside you.
local strays = nil
function M.slow(dt)
  if not strays then return end
  strays = strays - dt
  if strays > 0 then return end
  strays = nil
  local known = {}
  for id in pairs((ctx.state and ctx.state('career') or {}).mine or {}) do known[id] = true end
  for _, r in ipairs(ctx.P().dropped or {}) do
    if type(r) == 'table' and type(r.set) == 'table' and not known[r.set.car] and not tostring(r.set.car):find('^w') then
      local there = false
      for _, l in pairs(loose) do there = there or l.rec == r end
      if not there then
        r.set = nil
        shop.again(r)
      end
    end
  end
end

function M.setup(c, w)
  ctx, shop = c, w
  items.roomFor = function(id, it, f)
    local ok, p = pcall(M.spot, id, it, f)
    return ok and p or nil
  end
  -- (what lies behind a loose one, a gun on the ground under it, isn't what you look at; nor is anything with a part in your hands at its place, the engine on the ground that it goes into)
  items.before = function(camPos, camFwd)
    if shop.atPlace() then return -1 end
    if not next(loose) then return nil end
    local _, t = M.looked(camPos, camFwd)
    return t
  end
  c.on('carOn', put)
  c.on('carOff', away)
end
-- The world's origin is somewhere else (BeamNG.Earth): the car is kilometres away by its numbers, and nothing has fallen out of it.
function M.rebased() for _, l in pairs(loose) do l.home, l.last = nil, nil end end
function M.start() loose, coming, hand, strays = {}, {}, nil, 15 end
function M.stop()
  M.light(nil)
  for id in pairs(loose) do items.remove(id) end          -- (their records are on what lies about, with rec.set)
  loose, coming, hand, strays = {}, {}, nil, nil
end
M.dev = { loose = function() return loose end, coming = function() return coming end }

return M
