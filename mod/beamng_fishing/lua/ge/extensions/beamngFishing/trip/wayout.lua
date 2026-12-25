-- The way out when it isn't your driving that stopped you (docs/trip/design.md §7, "Stuck"). BeamNG.Earth makes the world while you're in it: trees and posts turn solid with
-- no look whether a car stands in them, a wall comes through the car you left round the corner, a kerb comes up under a wheel, and wheels that roll while it makes its
-- collision anew can get caught in the ground (its own roads.lua says so, ROLL_MIN_MS). Three things:
--   SET FREE   always there, on every map, for nothing (the phone's Help): you, or your car with all that's in it, stand where you last were all right, as you were, not mended. When
--              we see it ourselves (under the ground, on its roof, something solid through it, wheels that turn and no way made) the card says so, and the game's own
--              reset key does it, which is shut on the road otherwise (doors.lua). Who falls through the world is caught without a key.
--   BLOWS      every hard one goes into the log: what drove, how fast, what stood there, what BeamNG.Earth had made just before.
--   PROOF      that it was the world: a ray that was free a moment ago and isn't now; or a wheel in the ground, where no driving puts it. Nothing else counts, so it's no free repair.
--   AS BEFORE  with that proof, for OFFER_S: the car as it was before the blow (bfishShop.lua keeps that in its memory while it's driven), on the road some way back, with what was in it.
-- The rules at the top are pure (tests/test_wayout.lua); career.lua asks it and lends it its hands (api).
local spots = require('beamngFishing/trip/spots')
local planet = require('beamngFishing/trip/planet')
local trunk = require('beamngFishing/trunk')

local M = {}

M.CRUMB_M = 9               -- m between two places it's remembered that you were all right at ...
M.CRUMBS = 32               -- ... and so many of them: some 290 m of the way
M.BACK_M = { 7, 320 }       -- m from where you're stuck: not nearer than this, nor farther
M.WALL_M = { 20, 320 }      -- ... when it was a wall: there's to be some road before it
M.FOOT_M = { 1.5, 60 }      -- ... on foot
M.ROAD_M = 450              -- m round you a road is looked for, when none of them will do
M.UP = 0.8                  -- how upright a car is that's all right (1: on its wheels)
M.OVER_M = 1.6              -- m over the ground its middle is at most, then
M.ROOF_Z, M.ROOF_S = 0.3, 4 -- lying on its side or roof, for so long: it's stuck
M.SPIN_MS = 2.5             -- m/s the wheels turn at least ...
M.SPIN_S, M.SPIN_M = 8, 0.8 -- ... for so many s, without getting so far: stuck
M.UNDER_M = 1.2             -- m the ground is over you: you're under it
M.FALL_MS, M.FALL_S = 9, 1.2 -- falling so fast under it, for so long: caught
M.HINT_S = 6                -- s the card stays after we see it no more
M.BLOW_MS = 4               -- m/s lost ...
M.BLOW_S = 0.14             -- ... in no more than this: no brake does that
M.FLUNG_MS = 95             -- m/s: no blow takes a car so fast, it was put somewhere
M.ONE_S = 3                 -- s in which several blows are one: what it was before is what it was before the first
M.LOG_S = 1.5               -- s between two blows written down
M.LOOK_S = 0.12             -- s between two looks ahead
M.LOOK_M = { 10, 55 }       -- m of the way ahead that's looked at, at least and at most ...
M.LEAD_S = 2                -- ... and so many s of it
M.HIGH = { { -0.8, 0.55 }, { 0, 0.55 }, { 0.8, 0.55 }, { -0.45, 0.28 }, { 0.45, 0.28 } } -- where the rays go: of half its width to the right, m over the ground
M.PROOF_S = 2.2             -- s ago that it was free there, at most: older, you had time to see it
M.NEWS_M = 0.7              -- m nearer than it was: something new stands there
M.GRAZE_M = 0.12            -- m over the ground's top: a ray that ends there only grazed the ground, which BeamNG.Earth lays anew a little higher or lower; that's no wall
M.SUNK_M = 0.12             -- m a wheel is in the ground after a blow: the ground caught it (a flat tyre's rim is counted as that) ...
M.SUNK_S = 1.7              -- ... within so many s of it (the car says so after two looks, bfishWay.lua)
M.OFFER_S = 45              -- s it's offered: as it was before
M.AGO_S = 0.3               -- s before we hear of a blow it hadn't begun yet
M.PARKED_S = 1              -- s between two looks through the car you left standing; it's looked at within ...
M.PARKED_M = 150            -- ... so many m of you
M.TANKS_S = 1               -- s between two looks at what's in its tanks
M.NOSE_M = 2.2              -- m before the car's nose or in it: that's what it hit

------------------------------------------------------------------------------------------
-- the rules (pure)

-- Remembered that you were all right at p { x, y, z, dx, dy, ... }: a list, the oldest first.
function M.crumb(list, p)
  local l = list[#list]
  if l and (l.x - p.x) ^ 2 + (l.y - p.y) ^ 2 < M.CRUMB_M ^ 2 then return false end
  list[#list + 1] = p
  if #list > M.CRUMBS then table.remove(list, 1) end
  return true
end

-- The last of them that's far enough from where you are and has room now: fits(p) -> z or nil. p, z, or nil.
function M.back(list, x, y, fits, far)
  for i = #list, 1, -1 do
    local p = list[i]
    local d = (p.x - x) ^ 2 + (p.y - y) ^ 2
    if d >= far[1] ^ 2 and d <= far[2] ^ 2 then
      local z = fits(p)
      if z then return p, z end
    end
  end
end

-- Do the wheels turn and it gets nowhere? s: remembered between the calls ({}); wheel: m/s of the fastest of them; x, y: where it is.
function M.spinning(s, dt, wheel, x, y)
  if not s.x or (s.x - x) ^ 2 + (s.y - y) ^ 2 > M.SPIN_M ^ 2 then s.x, s.y, s.t = x, y, 0 end
  s.t = math.abs(wheel or 0) >= M.SPIN_MS and s.t + dt or math.max(0, s.t - dt / 2)
  return s.t >= M.SPIN_S
end

-- What's wrong, the worst first: an id and the words for it, or nil. c: { foot, under (m of ground over you), inside (something solid is through the car), up, lies (s it lies so), spins }.
function M.wrong(c)
  if (c.under or 0) > M.UNDER_M then return 'under', 'Below the map' end
  if c.foot then return nil end
  if c.inside then return 'inside', 'Inside an object' end
  if c.up and c.up < M.ROOF_Z and (c.lies or 0) >= M.ROOF_S then return 'roof', c.up < -0.5 and 'On its roof' or 'On its side' end
  if c.spins then return 'spins', 'Stuck' end
end

-- The speeds of the last moments: h = { { t, x, y, z } ... } gets this one. A blow: { from, to (m/s), secs, x, y (the way it went, a unit) }, or nil.
function M.jolt(h, t, x, y, z)
  if x * x + y * y + z * z > M.FLUNG_MS ^ 2 then for i = #h, 1, -1 do h[i] = nil end return nil end
  h[#h + 1] = { t, x, y, z }
  while h[1] and t - h[1][1] > M.BLOW_S do table.remove(h, 1) end
  local best, from
  for i = 1, #h - 1 do
    local e = h[i]
    local d = math.sqrt((e[2] - x) ^ 2 + (e[3] - y) ^ 2 + (e[4] - z) ^ 2)
    if d >= M.BLOW_MS and (not best or d > best) then best, from = d, e end
  end
  if not best then return nil end
  local v = math.sqrt(from[2] ^ 2 + from[3] ^ 2)
  local n = math.max(1e-6, v)
  for i = #h, 1, -1 do h[i] = nil end                    -- (told once)
  return { lost = best, from = math.sqrt(from[2] ^ 2 + from[3] ^ 2 + from[4] ^ 2), to = math.sqrt(x * x + y * y + z * z), secs = t - from[1], x = from[2] / n, y = from[3] / n, level = v }
end

-- The rays that were cast: seen = { { t, o = { x, y, z }, d = { x, y, z }, far (m that were asked), free (m that were) } ... }, the oldest first. What's new on one of them now, no older than
-- PROOF_S: { x, y, z, age, free, now } , the latest look first; near(x, y, z): is that where it hit? cast(o, d, far) -> m that are free now.
function M.changed(seen, now, cast, near)
  for i = #seen, 1, -1 do
    local r = seen[i]
    if now - r.t > M.PROOF_S then break end
    local m = cast(r.o, r.d, r.far)
    if m < r.free - M.NEWS_M then
      local x, y, z = r.o[1] + r.d[1] * m, r.o[2] + r.d[2] * m, r.o[3] + r.d[3] * m
      if near(x, y, z) then return { x = x, y = y, z = z, age = now - r.t, free = r.free, now = m } end
    end
  end
end

-- Did a ray that ended at height z end on the ground (g: its top there, or nil)?
function M.grazed(z, g) return g ~= nil and math.abs(z - g) < M.GRAZE_M end

-- A blow in the log's words. b: jolt's; c: { name, what ('wall', 'car', 'ground', 'nothing'), off (m before its nose), proof (changed's), made (s since BeamNG.Earth made something solid), kinds, sunk }.
function M.words(b, c)
  local out = { string.format('a blow: %s, %.1f to %.1f m/s in %.2f s', c.name or 'a car', b.from, b.to, b.secs) }
  out[#out + 1] = c.what == 'wall' and string.format('something solid %.1f m before its nose', c.off or 0) or c.what == 'car' and 'another car' or c.what == 'ground' and 'the ground' or 'nothing found there'
  if c.proof then out[#out + 1] = string.format('%.1f s before it was free there: the world put it there', c.proof.age) end
  if (c.sunk or 0) > 0.1 then out[#out + 1] = string.format('a wheel %.0f cm in the ground', c.sunk * 100) end
  if c.made then out[#out + 1] = string.format('BeamNG.Earth made something solid %.1f s before%s', c.made, c.near and ', there' or '') end
  return table.concat(out, '; ')
end

------------------------------------------------------------------------------------------
-- the game

local cx, api
local crumbs = { car = {}, foot = {} }  -- where you were all right; car: of the one you drive (crumbs.id)
local S = {}                            -- what's seen now: { id, text, t (s it's shown yet) }
local feet = {}                         -- the car's own word (bfishWay.lua): { wheel = m/s its fastest one turns, sunk = m the deepest is in the ground }
local spin, speeds, seen = {}, {}, {}
local lookIn, crumbIn, checkIn, logged, keptAt = 0, 0, 0, -1e9, -1e9
local lies, falls = 0, 0
local offer = nil                       -- as it was before: { id (the car's), t (s left), tanks }
local hurt = nil                        -- a blow with nothing found there: { t (s its wheels are watched yet), id, tanks }
local tanks, tanksIn = {}, 0            -- what was in it: { { t, levels, air } ... }
local was = nil                         -- ... before the last blow
local kept, proven = nil, nil           -- the car has its shape from before that (its own word); there's proof, only its word isn't there yet: { id, t }
local parked = nil                      -- the car you left: { id, x, y, free (nothing solid was in it at the last look), t (s till the next) }
local turning_ = false                  -- it's being made as it was
local told = nil                        -- the car whose own side knows that it's looked after
local news = nil                        -- the last time BeamNG.Earth made something solid: { t, x0, y0, x1, y1 }
M.force = false                         -- (tests in the game: the looks ahead on any map)

local function obj(id) return id and be:getObjectByID(id) end
local function now() return os.clockhp() end
local function cast(o, d, far)
  if not castRayStatic then return far end
  return math.min(far, castRayStatic(vec3(o[1], o[2], o[3]), vec3(d[1], d[2], d[3]), far) or far)
end
local function ground(x, y, z)
  local g = be:getSurfaceHeightBelow(vec3(x, y, z))
  return g and g > -1e5 and g or nil
end
-- m of ground over a point: there's none within a step under it, but there is one above. (In a tunnel, under a bridge there's ground under you too.)
local function buried(p)
  if ground(p.x, p.y, p.z + 0.3) then return 0 end
  local top = ground(p.x, p.y, p.z + 60)
  return top and top - p.z or 0
end

-- The car's box as it stands: { c (its middle), f, r, u (its axes, units), h = { half its width, length, height } }.
local function boxOf(o)
  local bb = o:getSpawnWorldOOBB()
  local h = bb:getHalfExtents()
  return { c = vec3(bb:getCenter()), f = vec3(o:getDirectionVector()):normalized(), u = vec3(o:getDirectionVectorUp()):normalized(), r = vec3(o:getDirectionVector()):cross(vec3(o:getDirectionVectorUp())):normalized(), h = { h.x, h.y, h.z } }
end

-- Something solid through it: a ray along its middle, at its windows' height and its seats', from end to end and back. (Its own metal is no static thing.)
local function inside(o)
  local b = boxOf(o)
  local l = b.h[2] * 0.8
  for _, up in ipairs({ -0.05, 0.25 }) do
    for _, side in ipairs({ -0.5, 0.5 }) do
      local mid = b.c + b.u * up + b.r * (b.h[1] * side)
      for _, way in ipairs({ 1, -1 }) do
        local from, d = mid - b.f * (l * way), b.f * way
        if cast({ from.x, from.y, from.z }, { d.x, d.y, d.z }, 2 * l) < 2 * l - 0.05 then return true end
      end
    end
  end
  return false
end

local function keep(p)
  local a = planet.here() and rawget(_G, 'beamngEarth_api')
  if a and a.toGeo then p.lat, p.lon, p.h = a.toGeo(p.x, p.y, p.z) end
  return p
end
-- (the origin moved: where they are now)
local function again(list)
  local a = rawget(_G, 'beamngEarth_api')
  for i = #list, 1, -1 do
    local p = list[i]
    local x, y, z
    if p.lat and a and a.toGame then x, y, z = a.toGame(p.lat, p.lon, p.h) end
    if x then p.x, p.y, p.z = x, y, z else table.remove(list, i) end
  end
end

-- Where a car of yours can be put: where it was all right a while ago, else the edge of the nearest road. { pos, q }, or nil.
local function placeFor(o, far)
  local at = vec3(o:getPosition())
  local function fits(p)
    local z = spots.carFits(p.x, p.y, p.z + 1.4, p.dx, p.dy)
    if not z or math.abs(z - p.z) > 1.5 then return nil end
    local q = quatFromDir(vec3(p.dx, p.dy, 0), vec3(0, 0, 1))
    local pos = vec3(p.x, p.y, z)
    return (api.clearOf(pos, { q.x, q.y, q.z, q.w }, o) - pos):length() < 0.2 and z or nil
  end
  local p, z = nil, nil
  if crumbs.id == o:getId() then p, z = M.back(crumbs.car, at.x, at.y, fits, far or M.BACK_M) end
  if p then
    local q = quatFromDir(vec3(p.dx, p.dy, 0), vec3(0, 0, 1))
    return { pos = vec3(p.x, p.y, z), q = { q.x, q.y, q.z, q.w } }
  end
  local s = api.standing(at, M.ROAD_M)
  if not s and planet.here() then s = planet.start(at) end
  if s then s.pos = api.clearOf(s.pos, s.q, o) end
  return s
end

-- Where you can stand: where you stood a while ago, with air round you. { pos, dir }, or nil.
local function placeForYou(at)
  local p, z = M.back(crumbs.foot, at.x, at.y, function(p)
    local g = ground(p.x, p.y, p.z + 1)
    if not g or math.abs(g - p.z) > 1.2 then return nil end
    for i = 0, 7 do
      local a = i * math.pi / 4
      for _, h in ipairs({ 0.5, 1.4 }) do if cast({ p.x, p.y, g + h }, { math.cos(a), math.sin(a), 0 }, 0.5) < 0.5 then return nil end end
    end
    return g
  end, M.FOOT_M)
  if p then return { pos = vec3(p.x, p.y, z), dir = vec3(p.dx, p.dy, 0) } end
  local s = api.standing(at, M.ROAD_M) or planet.here() and planet.start(at) or nil
  return s and { pos = s.pos, dir = quat(s.q[1], s.q[2], s.q[3], s.q[4]) * vec3(0, 1, 0) } or nil
end

-- Whose turn it is: the car you sit in, or, on foot, the nearest of yours ('car'), or you ('you'). o, rec.
local function carOf()
  local v = api.you()
  if not v then return nil end
  if not api.onFoot() then
    local rec = api.rec(v:getId())
    return rec and v or nil, rec
  end
  local rec, o, d = api.nearest(vec3(v:getPosition()))
  if o and d < api.NEAR_M then return o, rec end
end

-- What was in its tanks and its tyres before now: { levels, air }.
local function tanksBefore()
  local t = now() - M.AGO_S
  for i = #tanks, 1, -1 do if tanks[i].t <= t then return tanks[i] end end
end

local function offered(o, before)
  offer = { id = o:getId(), t = M.OFFER_S, tanks = before }
  cx.sfx.play('robotTick', 0.6, 0.8)
  cx.send()
end

-- As it was before the blow, on the road some way back. True, or false and why.
function M.before()
  local e, v = offer, api.you()
  local o = e and obj(e.id)
  local rec = o and api.rec(e.id)
  if not (v and rec) then return false, 'Too late' end
  if turning_ or cx.cars.busy(e.id) then return false, 'Please wait' end
  local p = placeFor(o, M.WALL_M) or placeFor(o)
  if not p then return false, 'No road nearby' end
  local sat = not api.onFoot()
  offer, turning_ = nil, true
  if log then log('I', 'beamngFishing', string.format('as it was before: %s, %.0f m back', tostring(rec.name), (p.pos - vec3(o:getPosition())):length())) end
  local ok, why = cx.inDark(function()
    api.beside(p.pos, p.q)                               -- (nobody sits in it while it's made anew)
    api.setDown(o, p.pos, p.q)
    cx.cars.back(e.id, e.tanks and e.tanks.levels, function(fine, a)
      turning_ = false
      if fine and e.tanks and e.tanks.air then api.aired(e.id, e.tanks.air) end
      if obj(e.id) then api.stands(e.id) if sat then api.sit(obj(e.id)) end end
      if not fine then
        if log then log('W', 'beamngFishing', 'not as it was: ' .. tostring(a)) end
        api.say('Car moved to the road · damage not restored')
      end
      M.calm()
    end)
  end, function() return turning_ end)
  if not ok then turning_ = false end
  return ok, why
end

-- For the phone: { you = true (on foot: you can be set free), car = its name, why, text }.
function M.view()
  local o, rec = carOf()
  return { you = api.onFoot() or nil, car = rec and api.short(rec.name, 'the ') or nil, why = S.text, sat = not api.onFoot() or nil, before = offer and true or nil }
end

-- Set free. what: 'you' or 'car'. True, or false and why.
function M.free(what)
  local v = api.you()
  if not v then return false, 'Not now' end
  local foot = api.onFoot()
  if what == 'you' and foot then
    local p = placeForYou(vec3(v:getPosition()))
    if not p then return false, 'No safe ground nearby' end
    cx.inDark(function() api.stand(p.pos + vec3(0, 0, 0.4), p.dir) M.calm() end)
    if log then log('I', 'beamngFishing', 'set free: you, ' .. tostring(S.id or 'asked for')) end
    return true
  end
  local o, rec = carOf()
  if not o then return false, 'No car nearby' end
  if cx.cars.busy(o:getId()) then return false, 'Please wait' end
  local p = placeFor(o)
  if not p then return false, 'No road nearby' end
  if log then log('I', 'beamngFishing', string.format('set free: %s, %s, %.0f m on', tostring(rec.name), tostring(S.id or 'asked for'), (p.pos - vec3(o:getPosition())):length())) end
  cx.inDark(function()
    api.setDown(o, p.pos, p.q)
    api.stands(o:getId())
    if foot then api.beside(p.pos, p.q) end
    M.calm()
  end)
  return true
end

-- The game's own reset key, shut on the road: free with it, when we see that you're stuck. True: it was for that.
function M.key()
  if offer then M.before() return true end
  if not S.id then return false end
  M.free(S.id == 'under' and api.onFoot() and 'you' or 'car')
  return true
end

-- Nothing of what was before counts any more (set down somewhere, the origin moved).
function M.calm()
  S, spin, speeds, seen, lies, falls, hurt = {}, {}, {}, {}, 0, 0, nil
  if cx then cx.send() end
end

local function show(id, text)
  if S.id == id then S.t = M.HINT_S return end
  S = { id = id, text = text, t = M.HINT_S }
  cx.send()
end

-- What stands before the car's nose, the way it went: 'car', 'wall', 'ground' or 'nothing', and m from its nose.
local function hit(o, b, bx, way)
  local nose = bx.c + bx.f * (bx.f:dot(way) < 0 and -bx.h[2] or bx.h[2])
  for _, c in ipairs(trunk.near(nose, 3.5)) do if c.id ~= o:getId() then return 'car', 0 end end
  local best
  for _, side in ipairs({ -0.9, -0.45, 0, 0.45, 0.9 }) do
    for _, up in ipairs({ -0.35, 0, 0.3 }) do
      local from = bx.c + bx.r * (bx.h[1] * side) + vec3(0, 0, up)
      local far = bx.h[2] + M.NOSE_M
      local m = cast({ from.x, from.y, from.z }, { way.x, way.y, 0 }, far)
      if m < far and (not best or m < best) then best = m end
    end
  end
  if best then return 'wall', best - bx.h[2] end
  if b.from * b.from - b.level * b.level > b.level * b.level then return 'ground', 0 end      -- (it fell)
  return 'nothing', 0
end

local function blow(o, rec, b)
  local t = now()
  local bx, way = boxOf(o), vec3(b.x, b.y, 0)
  local c = { name = rec and rec.name or nil, sunk = feet.sunk }
  c.what, c.off = hit(o, b, bx, way)
  c.proof = M.changed(seen, t, cast, function(x, y, z)
    return (vec3(x, y, z) - bx.c):length() < bx.h[2] + M.NOSE_M and not M.grazed(z, ground(x, y, z + 0.3))          -- (whichever way it has spun by now)
  end)
  if news and t - news.t < 30 then
    c.made = t - news.t
    c.near = news.x0 and bx.c.x > news.x0 - 3 and bx.c.x < news.x1 + 3 and bx.c.y > news.y0 - 3 and bx.c.y < news.y1 + 3 or nil
  end
  if t - logged > M.LOG_S or c.proof then
    logged = t
    if log then log('I', 'beamngFishing', M.words(b, c)) end
  end
  M.last = { b = b, c = c, t = t }
  -- (the shape from before is put by at once, whatever it was: in a second it's too late)
  if not (planet.here() or M.force) or offer then return end
  if t - keptAt > M.ONE_S then
    keptAt, was, kept, proven = t, tanksBefore(), nil, nil
    cx.cars.tell(o:getId(), string.format('bfishShop.keep(%.2f)', M.AGO_S + b.secs))
  end
  if c.proof then if kept then offered(o, was) else proven = o:getId() end
  elseif c.what ~= 'car' then hurt = { t = M.SUNK_S, id = o:getId(), tanks = was } end
end

-- The car you left standing (you're on foot): a wall may come through it, for BeamNG.Earth keeps its walls back from you alone. Nothing solid was in it a second ago, there is now, and it
-- hasn't moved: the world did that.
local function lookParked(dt, pos)
  local o = told and obj(told)
  if not o or cx.cars.busy(told) or offer or turning_ then parked = nil return end
  if not parked or parked.id ~= told then parked = { id = told, t = 0 } end
  parked.t = parked.t - dt
  if parked.t > 0 then return end
  parked.t = M.PARKED_S
  local p = vec3(o:getPosition())
  if (p - pos):length() > M.PARKED_M then parked.free = nil return end
  local still = parked.x and (p.x - parked.x) ^ 2 + (p.y - parked.y) ^ 2 < 0.04
  local solid = inside(o)
  if solid and still and parked.free then
    if log then log('I', 'beamngFishing', 'something solid came through the car that stood there: the world put it there') end
    was, kept, proven = tanksBefore(), nil, told
    cx.cars.tell(told, string.format('bfishShop.keep(%.2f)', M.PARKED_S + M.AGO_S))
  end
  parked.x, parked.y, parked.free = p.x, p.y, not solid
end

-- The way ahead looked at: where it's free now.
local function look(o, v)
  local bx = boxOf(o)
  local d = v:normalized()
  if math.abs(d:dot(bx.f)) < 0.7 then return end                          -- (sliding sideways: no way ahead)
  local far = math.max(M.LOOK_M[1], math.min(M.LOOK_M[2], v:length() * M.LEAD_S))
  local low = bx.c.z - bx.h[3]
  local t = now()
  for _, e in ipairs(M.HIGH) do
    local p = bx.c + bx.r * (bx.h[1] * e[1]) + d * (bx.h[2] * 0.6)
    local from, way = { p.x, p.y, low + e[2] + d.z * bx.h[2] * 0.6 }, { d.x, d.y, d.z }
    seen[#seen + 1] = { t = t, o = from, d = way, far = far, free = cast(from, way, far) }
  end
  while seen[1] and t - seen[1].t > M.PROOF_S + 0.3 do table.remove(seen, 1) end
end

-- Every frame of play. pl: the player (core.lua's).
function M.update(dt)
  if dt <= 0 or not api then return end
  local v = api.you()
  if not v or cx.black and cx.black() then return end
  local foot, pos = api.onFoot(), vec3(v:getPosition())
  if S.id then
    S.t = S.t - dt
    if S.t <= 0 then S = {} cx.send() end
  end
  if offer then
    offer.t = offer.t - dt
    if offer.t <= 0 or not obj(offer.id) then offer = nil end
    if not offer or math.floor(offer.t) ~= math.floor(offer.t + dt) then cx.send() end
  end
  crumbIn, checkIn, lookIn = crumbIn - dt, checkIn - dt, lookIn - dt
  if foot then
    if planet.here() or M.force then lookParked(dt, pos) end
    if checkIn <= 0 then
      checkIn = 0.4
      local over = buried(pos)
      if over > M.UNDER_M then
        show('under', (select(2, M.wrong({ foot = true, under = over }))))
        falls = vec3(v:getVelocity()).z < -M.FALL_MS and falls + 0.4 or 0
        if falls >= M.FALL_S then falls = 0 M.free('you') end             -- (nobody finds a phone while falling)
      else falls = 0 end
      if over <= 0 and crumbIn <= 0 then
        crumbIn = 0.8
        local g = ground(pos.x, pos.y, pos.z + 0.5)
        if g and pos.z - g < 1.1 then
          local f = core_camera.getForward()
          M.crumb(crumbs.foot, keep({ x = pos.x, y = pos.y, z = g, dx = f.x, dy = f.y }))
        end
      end
    end
    return
  end
  parked = nil
  local id, rec = v:getId(), api.rec(v:getId())
  if not rec or cx.cars.busy(id) then return end
  if crumbs.id ~= id then
    crumbs.id, crumbs.car = id, {}
    spin, speeds, seen, lies, feet = {}, {}, {}, 0, {}
    tanks, hurt = {}, nil
  end
  if told ~= id then                                     -- (a car made anew has forgotten it)
    told, feet, spin = id, {}, {}
    cx.tell(id, "extensions.load('bfishWay') if bfishWay then bfishWay.onReset() end")      -- (its first word comes whatever it is)
    if planet.here() or M.force then cx.cars.tell(id, 'bfishShop.mind(true)') end
  end
  tanksIn = tanksIn - dt
  if tanksIn <= 0 and (planet.here() or M.force) then
    tanksIn = M.TANKS_S
    local fl = cx.area('fluids')
    local l = fl and fl.snapshot and fl.snapshot(id)
    if l then tanks[#tanks + 1] = { t = now(), levels = l, air = api.air(id) } end
    if #tanks > 4 then table.remove(tanks, 1) end
  end
  if hurt then
    hurt.t = hurt.t - dt
    if (feet.sunk or 0) > M.SUNK_M and hurt.id == id and kept then
      if log then log('I', 'beamngFishing', string.format('a wheel %.0f cm in the ground after it: the world caught it', feet.sunk * 100)) end
      offered(v, hurt.tanks)
      hurt = nil
    elseif hurt.t <= 0 then hurt = nil end
  end
  local vel = vec3(v:getVelocity())
  local b = M.jolt(speeds, now(), vel.x, vel.y, vel.z)
  if b then blow(v, rec, b) end
  if (planet.here() or M.force) and lookIn <= 0 and vel:length() > 1.5 then
    lookIn = M.LOOK_S
    look(v, vel)
  end
  if checkIn > 0 then return end
  local step = 0.5 - checkIn                             -- (s since the last look)
  checkIn = 0.5
  local up = v:getDirectionVectorUp().z
  lies = up < M.ROOF_Z and vel:length() < 1 and lies + step or 0
  local still = vel:length() < 1.5
  local c = { under = still and buried(pos) or 0, up = up, lies = lies, spins = M.spinning(spin, step, feet.wheel, pos.x, pos.y), inside = still and planet.here() and inside(v) or false }
  local what, text = M.wrong(c)
  if what then show(what, text) end
  if not what and up > M.UP and vel:length() > 2 then
    local g = ground(pos.x, pos.y, pos.z + 0.5)
    if g and pos.z - g < M.OVER_M then
      local f = v:getDirectionVector()
      M.crumb(crumbs.car, keep({ x = pos.x, y = pos.y, z = g, dx = f.x, dy = f.y }))
    end
  end
end

-- The car's own word (bfishWay.lua): how fast its fastest wheel turns, m a wheel is in the ground.
function M.says(id, d)
  if d.kept ~= nil then
    kept = d.kept == true
    if kept and proven == id and obj(id) then offered(obj(id), was) end
    proven = nil
    return true
  end
  if type(d.way) ~= 'table' then return false end
  if id == crumbs.id then feet.wheel, feet.sunk = tonumber(d.way.wheel), tonumber(d.way.sunk) end
  return true
end

function M.hud(s)
  if offer then
    local foot = api.onFoot()
    s.way = { text = foot and 'Map glitch: parked car' or 'Map glitch', key = foot and 'beamngFishing_phone' or 'reset_physics', keyText = foot and 'Phone: restore car' or 'Restore car', left = offer.t / M.OFFER_S, world = true }
    return
  end
  if not S.id then return end
  local foot = api.onFoot()                              -- (the reset key is the car's: on foot it's the phone's Help)
  s.way = { text = S.text, key = foot and 'beamngFishing_phone' or 'reset_physics', keyText = foot and 'Phone: recover' or 'Recover car' }
end

-- BeamNG.Earth's news (career.lua passes them on).
function M.changedWorld(info)
  if type(info) ~= 'table' or not (type(info.kinds) == 'table' and info.kinds.collision) then return end
  news = { t = now(), x0 = info.x0, y0 = info.y0, x1 = info.x1, y1 = info.y1 }
end
function M.rebased(gone)
  if gone then crumbs, offer = { car = {}, foot = {}, id = crumbs.id }, nil else again(crumbs.car) again(crumbs.foot) end
  news = nil
  M.calm()
end

function M.setup(c, a)
  cx, api = c, a
  c.on('carRebuilt', function(id) if id == told then told = nil end end)
end
function M.on()
  crumbs, news, logged = { car = {}, foot = {} }, nil, -1e9
  parked = nil
  offer, hurt, tanks, turning_, told, was, keptAt, kept, proven = nil, nil, {}, false, nil, nil, -1e9, nil, nil
  S, spin, speeds, seen, lies, falls = {}, {}, {}, {}, 0, 0
end

M.dev = { crumbs = function() return crumbs end, seen = function() return seen end, state = function() return S end, placeFor = placeFor, placeForYou = placeForYou, inside = inside, buried = buried,
  spin = function() return spin end, news = function() return news end, offer = function() return offer end, feet = function() return feet end, forget = function() offer, parked, proven = nil, nil, nil end }

return M
