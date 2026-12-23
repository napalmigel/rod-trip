-- What a bank sounds and feels like: small waves at the water's edge; on mild nights crickets, frogs at dusk in the reeds;
-- now and then an owl from the trees, a loon across a lake; mist on the water at dawn, fireflies on warm nights, your breath
-- in the cold; and a flock of ducks on a lake (ducks.lua). The game and BeamNG.Earth play the
-- wind, the rain and the rivers; this is the rest, only while you're on foot. What is heard when is pure (M.wanted,
-- tests/test_evening.lua).
local sfx = require('beamngFishing/sfx')
local visuals = require('beamngFishing/visuals')
local ducks = require('beamngFishing/ducks')
local rig = require('beamngFishing/rig')
local M = {}

M.WATER_M = 16               -- m: the waves are heard this near the water
M.LOOK_S = 1.2               -- s between looks for the nearest water
M.CRICKET_C = 11             -- °C: crickets sing from here up ...
M.FROG_C = 8                 -- ... frogs from here
M.BREATH_C = 5               -- °C: your breath shows under this
M.BREATH_S = 4.6             -- s between breaths
M.MIST_S = 0.27              -- s between two sheets of the thickest mist (about 60 over the water at once)
M.MIST_M = { 20, 80 }        -- m from you they rise (nearer, you'd see that each one is flat)
M.MIST_MIN = 0.15            -- thinner than this there's none
M.FIREFLY_C = 15             -- °C: fireflies from here up
M.FIREFLY_S = 0.22           -- s between two glows of the busiest night
M.FIREFLY_M = { 3, 15 }      -- m from you
M.EVERY = { frog = { 3, 14 }, owl = { 70, 240 }, loon = { 80, 260 } }   -- s between calls
M.FAR = { frog = { 6, 18 }, owl = { 60, 130 }, loon = { 90, 220 } }     -- m they come from

M.DUCKS = 0.75               -- how often a lake has ducks where you come to it
M.DUCKS_M = { 14, 38 }       -- m from you they are then
M.DUCKS_GONE_M = 150         -- m: further than this from them, they're forgotten
M.DUCKS_NIGHT = { 21.5, 5.2 }   -- h they sleep from, and till
M.DUCKS_C = -10              -- °C: colder, they've gone south

local waterAt, lookIn = nil, 0
local flock, visit, moved, lastPos, lastClock = nil, nil, false, nil, 0   -- (visit: where you came to the lake, and whether it has ducks)
local nextCall, breathIn, mistIn, glowIn = {}, 2, 0, 0

local function between(r) return r[1] + (r[2] - r[1]) * math.random() end

-- How loud each is (0..1): hour (0..24), tempC, rain (0..1), water: m to it (nil: none near), kind: 'lake', 'river', 'sea'.
function M.wanted(hour, tempC, rain, water, kind)
  local h = tonumber(hour) or 12
  local t = tonumber(tempC) or 15
  local dry = math.max(0, 1 - 2 * (tonumber(rain) or 0))
  local night = (h >= 21 or h < 4.5) and 1 or (h >= 19.5 and (h - 19.5) / 1.5) or (h < 6 and (6 - h) / 1.5) or 0
  local out = { lapping = 0, crickets = 0, frog = false, owl = false, loon = false, mist = 0, fireflies = 0 }
  if water and water < M.WATER_M then
    local near = 1 - water / M.WATER_M
    out.lapping = near * near * (kind == 'river' and 0.35 or kind == 'sea' and 1 or 0.7)
  end
  out.crickets = night * dry * math.max(0, math.min(1, (t - M.CRICKET_C) / 5)) * 0.8
  out.frog = night > 0.2 and t >= M.FROG_C and water ~= nil and water < 30 and kind ~= 'sea'
  -- (mist: on still fresh water, through the night, thickest round sunrise, gone by nine; not on a warm one)
  if water and water < 40 and (kind == 'lake' or kind == 'river') then
    local dawn = h >= 4 and h < 9 and math.min(1, (h - 4) / 1.2, (9 - h) / 2) or 0
    out.mist = math.max(dawn, 0.5 * night) * dry * math.max(0, math.min(1, (19 - t) / 8)) * (kind == 'river' and 0.6 or 1)
  end
  local dark = (h >= 21 or h < 1.5) and 1 or (h >= 20 and h - 20) or 0
  out.fireflies = dark * dry * math.max(0, math.min(1, (t - M.FIREFLY_C) / 4))
  out.owl = night > 0.6 and dry > 0.3
  out.loon = kind == 'lake' and water ~= nil and dry > 0.3 and (h >= 18 and h < 23.5 or h >= 4 and h < 8)
  return out
end

-- The nearest water round pos: its point, how far, its kind; nil.
local function nearest(pos, surfaceAt)
  for _, r in ipairs({ 1, 3, 6, 10, 15, 24 }) do
    for k = 0, 9 do
      local a = k * math.pi / 5
      local x, y = pos.x + math.cos(a) * r, pos.y + math.sin(a) * r
      local w = surfaceAt({ x = x, y = y })
      if w and math.abs(w.z - pos.z) < 12 then return { pos = vec3(x, y, w.z), dist = r, kind = w.kind } end
    end
  end
end

-- A place for a flock: open water all round it, not too near you.
local function findDucks(o)
  if not visit or (o.pos - visit.pos):length() > 250 then visit = { pos = vec3(o.pos), ducks = math.random() < M.DUCKS } end
  if not visit.ducks or (tonumber(o.tempC) or 15) < M.DUCKS_C then return end
  for _ = 1, 3 do
    local a, d = math.random() * 2 * math.pi, between(M.DUCKS_M)
    local x, y = o.pos.x + math.cos(a) * d, o.pos.y + math.sin(a) * d
    local z = o.waterZ(x, y)
    for k = 0, 5 do
      if z and not o.waterZ(x + 4 * math.cos(k * math.pi / 3), y + 4 * math.sin(k * math.pi / 3)) then z = nil end
    end
    if z then flock = ducks.new(x, y, z, math.random) return end
  end
end

local duckAsk = {}
local function updateDucks(dt, o)
  if moved and (o.clock or 0) - lastClock > 1 then flock, visit = nil, nil end   -- (you drove off meanwhile)
  if moved and flock and lastPos then ducks.shift(flock, o.pos - lastPos) end    -- (BeamNG.Earth's origin moved)
  if moved and visit and lastPos then visit.pos = visit.pos + (o.pos - lastPos) end
  moved = false
  if not flock then return end
  if math.sqrt((flock.x - o.pos.x) ^ 2 + (flock.y - o.pos.y) ^ 2) > M.DUCKS_GONE_M then flock, visit = nil, nil return end
  local h = tonumber(o.hour) or 12
  duckAsk.px, duckAsk.py, duckAsk.wet = o.pos.x, o.pos.y, o.waterZ
  duckAsk.night = h >= M.DUCKS_NIGHT[1] or h < M.DUCKS_NIGHT[2]
  ducks.step(flock, dt, duckAsk, math.random)
  for _, e in ipairs(ducks.takeEvents(flock)) do
    local at = vec3(e.x, e.y, e.z)
    if e.kind == 'quack' then sfx.call('quack', at, 0.55 + 0.45 * e.loud, 0.92 + 0.16 * math.random(), 18, 150, 2)
    else visuals.effect('ripple', at, 0.55) end
  end
end

-- Something heard on the water at pos (a cast coming down): the ducks near it are off.
function M.splashAt(pos) if flock and pos then ducks.startle(flock, pos.x, pos.y, ducks.SPLASH_M, math.random) end end

-- (BeamNG.Earth's origin moved, and all with it: taken up at the next frame)
function M.rebased() moved, waterAt, lookIn = true, nil, 0 end

-- The ducks this frame (keep: the models drawn).
function M.draw(keep)
  if not flock then return end
  local up = vec3(0, 0, 1)
  for i, b in ipairs(flock.birds) do
    local who = b.drake and 'duck_drake' or 'duck_hen'
    local way = vec3(math.cos(b.h), math.sin(b.h), 0)
    local right = way:cross(up)
    -- (feeding, it tips over its breast till its tail points at the sky)
    local fwd = rig.rotate(way, right, -1.35 * b.tip + 0.03 * math.sin(b.bob * 0.7))
    local top = right:cross(fwd):normalized()
    local pos = vec3(b.x, b.y, b.z + 0.006 * math.sin(b.bob) + 0.02 * b.tip)
    visuals.place('duck' .. i, who, { pos = pos, fwd = fwd, up = top }, 1)
    keep['duck' .. i] = true
    -- the head: turning; asleep, laid back along the wing
    local yaw = b.yaw * (1 - b.tuck) + 2.7 * b.tuck * (i % 2 == 0 and 1 or -1)
    local nod = (b.v > 0.1 and 0.012 * math.sin(b.bob * 2) or 0) * (1 - b.tuck)
    visuals.place('duckHead' .. i, who .. '_head', { pos = pos + fwd * (ducks.HEAD_AT[1] + nod - 0.03 * b.tuck)
      + top * (ducks.HEAD_AT[2] - 0.055 * b.tuck), fwd = rig.rotate(fwd, top, yaw), up = top }, 1)
    keep['duckHead' .. i] = true
    if b.v > 0.55 then
      local s = math.min(1, b.v / ducks.HURRY)
      visuals.place('duckWake' .. i, 'wake', { pos = vec3(b.x, b.y, b.z + 0.012) + way * 0.16, fwd = way, up = up }, vec3(0.7, 0.5 + 0.9 * s, 1))
      keep['duckWake' .. i] = true
    end
  end
end

-- o: pos (the eyes), hour, tempC, rain, surfaceAt, fwd, up (the view's); wet(x, y): water there you could fish, not the
-- surface running on under a bank; waterZ(x, y): its height there, nil; ground(x, y, from): its height.
function M.update(dt, o)
  if dt <= 0 then return end
  lookIn = lookIn - dt
  if lookIn <= 0 then
    lookIn = M.LOOK_S
    waterAt = nearest(o.pos, o.surfaceAt)
    if not flock and o.waterZ and waterAt and waterAt.kind == 'lake' then findDucks(o) end
  end
  updateDucks(dt, o)
  lastPos, lastClock = vec3(o.pos), o.clock or 0
  local w = waterAt
  local want = M.wanted(o.hour, o.tempC, o.rain, w and w.dist, w and w.kind)
  if want.lapping > 0.01 then
    sfx.loop('lapping', 'lapping', { pos = w.pos, volume = 0.95 * math.sqrt(want.lapping), ref = 6, max = 50 })
  end
  if want.crickets > 0.01 then sfx.loop('crickets', 'crickets', { volume = 0.6 * want.crickets }) end
  for _, k in ipairs({ 'frog', 'owl', 'loon' }) do
    if want[k] then
      nextCall[k] = (nextCall[k] or between(M.EVERY[k]) * 0.6) - dt
      if nextCall[k] <= 0 then
        nextCall[k] = between(M.EVERY[k])
        local from = k == 'owl' and o.pos or w.pos
        local a, d = math.random() * 2 * math.pi, between(M.FAR[k])
        local at = from + vec3(math.cos(a) * d, math.sin(a) * d, k == 'owl' and 8 or 0)
        sfx.call(k, at, 1, 0.92 + 0.16 * math.random(), d * 0.9, d * 6, 6)
      end
    end
  end
  if want.mist >= M.MIST_MIN then
    mistIn = mistIn - dt
    if mistIn <= 0 then
      mistIn = M.MIST_S / want.mist
      for _ = 1, 5 do                                    -- (a place on the water, the way you look more often)
        local a = math.atan2(o.fwd.y, o.fwd.x) + (math.random() + math.random() - 1) * math.pi
        local d = between(M.MIST_M)
        local x, y = o.pos.x + math.cos(a) * d, o.pos.y + math.sin(a) * d
        local s = o.surfaceAt({ x = x, y = y })
        if s and math.abs(s.z - w.pos.z) < 3 and (not o.wet or o.wet(x, y)) then
          visuals.motes.burst('mist', vec3(x, y, s.z + 0.25), 0.11)
          break
        end
      end
    end
  end
  if want.fireflies > 0.05 then
    glowIn = glowIn - dt
    if glowIn <= 0 then
      glowIn = M.FIREFLY_S / want.fireflies * (0.4 + 1.2 * math.random())
      local a = math.atan2(o.fwd.y, o.fwd.x) + (math.random() + math.random() - 1) * math.pi
      local d = between(M.FIREFLY_M)
      local x, y = o.pos.x + math.cos(a) * d, o.pos.y + math.sin(a) * d
      local g = o.ground and o.ground(x, y, o.pos.z + 3) or o.pos.z - 1.6
      if w and math.abs(w.pos.z - g) < 6 then g = math.max(g, w.pos.z) end
      visuals.motes.burst('firefly', vec3(x, y, g + 0.3 + 1.7 * math.random()), 0.06)
    end
  end
  if (tonumber(o.tempC) or 15) < M.BREATH_C then
    breathIn = breathIn - dt
    if breathIn <= 0 then
      breathIn = M.BREATH_S * (0.85 + 0.3 * math.random())
      visuals.motes.burst('breath', o.pos + o.fwd * 0.22 - o.up * 0.10, 0.55, o.fwd - o.up * 0.25)
    end
  end
end

function M.forget() waterAt, lookIn, nextCall, flock, visit, lastPos = nil, 0, {}, nil, nil, nil end

return M
