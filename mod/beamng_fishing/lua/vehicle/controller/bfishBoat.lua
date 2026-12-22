-- The inflatable boat's own physics (vehicles/bfish_boat): it floats, is driven, anchored, dragged and towed here. The
-- game side (beamngFishing/boat.lua) tells it where the water is and what the player does, with
-- controller.getControllerSafe('bfishBoat').<fn>(...):
--   water(z, nx, ny, nz, flowX, flowY, wind)  the surface under the boat (a plane through the boat's middle: z there and
--                      its up), the current (m/s) and the wind (m/s: how much it bobs); nil: none here
--   crew(on)           someone's at the tiller: the motor runs and their weight is in it
--   cargo(kg)          what's on the deck weighs that much: it sits deeper
--   hold(on)           both hands on a rod with a fish on: the motor idles, whatever the throttle says
--   pull(fx, fy)       a fish on the line tows it: that force (N, world), at the bow
--   drag(x, y, z)      dragged by hand: the tube nearest that point (world) is pulled to it; nil: let go
-- Why not the engine's own water: on BeamNG.Earth the lakes' tiles tilt a little and the water things float on is one
-- flat block round the player, up to a metre off what's drawn. So the hull has no collision faces for the engine to
-- float, and rides the drawn surface.
--
-- Inputs are any vehicle's: throttle and brake (forward, astern: a boat has no brakes), steering, and the parking brake
-- for the anchor. electrics it sets: bfishTiller (deg, turns the motor), bfishPower (-1 .. 1: the motor's, its sound),
-- bfishAnchor (1: down).
local M = {}
M.type = "auxiliary"

M.SPRING = 10500         -- N/m: how firmly it floats (its draught: about 15 cm with you in it)
M.DAMP = 1050            -- N s/m: its bobbing dies down within a second or so
M.TUBE_M = 0.45          -- m: the most of it that can be under water (its tubes)
M.THRUST = 400           -- N flat out ahead ...
M.ASTERN = 0.45          -- ... and that share of it astern
M.SPOOL = 1.8            -- 1/s: how fast the motor answers the throttle
M.TILLER_DEG = 38        -- deg the motor turns each way
M.CENTRE = 0.05          -- the tiller's play: a real wheel left this near its middle steers straight (nothing centres it)
M.DRAG_1, M.DRAG_2 = 18, 10    -- N s/m, N s^2/m^2 ahead: about 5.4 m/s (19 km/h) flat out
M.SIDE = 520             -- N s/m sideways: it turns where it points, sliding a little
M.TRIM = 26              -- N s/m: the bow lifts as it goes
M.CREW_KG = 75           -- kg you weigh
M.PROP_DEPTH = 0.05      -- m of water over the stern's keel for the propeller to bite
M.ANCHOR_K = 90          -- N/m the anchor's rope pulls back with, past ...
M.ANCHOR_SLACK = 1.2     -- ... m of slack
M.ANCHOR_MAX = 500       -- N at most
M.HAND_K = 900           -- N/m the hands drag it with ...
M.HAND_MAX = 520         -- ... N at most
M.HAND_C = 160           -- N s/m: not flung about
M.SOUND = '/art/sound/beamngFishing/outboard.wav'
M.IDLE_VOL, M.FULL_VOL = 0.22, 0.6       -- the outboard's loudness, idling and flat out ...
M.IDLE_PITCH, M.FULL_PITCH = 0.62, 1.45  -- ... and its pitch
M.WAVE_M = 0.012         -- m of swell in a calm ...
M.WAVE_WIND = 0.0045     -- ... and more a m/s of wind

local hull, allNodes = {}, {}      -- { cid, mass, x, y (its place in the hull), stern, bow }
local total, sternN, bowN = 1, 1, 1
local surface, flow, wind = nil, vec3(0, 0, 0), 0
local crewOn, cargoKg, held = false, 0, false
local towForce, towLeft = nil, 0
local hand, handIdx = nil, nil
local anchorAt, lastBase = nil, nil
local power, t = 0, 0
local sound = nil                  -- the outboard's loop (nil: none yet, false: it can't be made)

local function init()
  hull, allNodes, total, sternN, bowN = {}, {}, 0, 0, 0
  for _, n in pairs(v.data.nodes) do
    local m = obj:getNodeMass(n.cid)
    total = total + m
    allNodes[#allNodes + 1] = { cid = n.cid, mass = m }
    local i = type(n.name) == 'string' and tonumber(n.name:match('^b(%d)[lr]$'))
    if i then
      local e = { cid = n.cid, x = n.pos.x, y = n.pos.y, stern = i <= 1, bow = i >= 4 }
      hull[#hull + 1] = e
      if e.stern then sternN = sternN + 1 end
      if e.bow then bowN = bowN + 1 end
    end
  end
  total = math.max(total, 1)
  sternN, bowN = math.max(1, sternN), math.max(1, bowN)
  surface, towForce, hand, handIdx, anchorAt = nil, nil, nil, nil, nil
  power = 0
  electrics.values.bfishTiller = 0
  electrics.values.bfishPower = 0
  electrics.values.bfishAnchor = 0
end

local function water(z, nx, ny, nz, fx, fy, w)
  if not z then surface = nil return end
  surface = { z = z, nx = nx or 0, ny = ny or 0, nz = math.max(0.5, nz or 1) }
  flow = vec3(fx or 0, fy or 0, 0)
  wind = math.max(0, math.min(20, tonumber(w) or 0))
end

local function crew(on) crewOn = on == true if not on then held = false end end
local function cargo(kg) cargoKg = math.max(0, math.min(250, tonumber(kg) or 0)) end
local function holdMotor(on) held = on == true end

local function pull(fx, fy)
  towForce = fx and vec3(fx, fy, 0) or nil
  towLeft = 0.25                                       -- (s: kept up by the game side, or it stops)
end

local function drag(x, y, z)
  if not x then hand, handIdx = nil, nil return end
  hand = vec3(x, y, z)
end

-- The swell under a point (m over the plane): three slow waves across each other.
local function swell(p)
  local a = M.WAVE_M + M.WAVE_WIND * wind
  return a * (0.55 * math.sin(0.9 * p.x + 0.35 * p.y - 1.7 * t) + 0.35 * math.sin(-0.4 * p.x + 1.15 * p.y - 2.1 * t)
    + 0.25 * math.sin(1.9 * p.x - 1.3 * p.y - 2.9 * t))
end

-- A force f (vec3, N) on the whole boat, spread by mass; with twist (N m about its up): a turn too.
local function push(f, twist, c, up, dt)
  local spinI = 0
  local arms
  if twist and twist ~= 0 then
    arms = {}
    for i, n in ipairs(allNodes) do
      local r = obj:getNodePosition(n.cid) - c
      local a = up:cross(r)                            -- (the way it moves in a turn)
      arms[i] = a
      spinI = spinI + n.mass * a:squaredLength()
    end
  end
  for i, n in ipairs(allNodes) do
    local g = f * (n.mass / total)
    if arms and spinI > 1e-3 then g = g + arms[i] * (twist * n.mass / spinI) end
    obj:applyForceVectorTime(n.cid, g, dt)
  end
end

-- The outboard's sound: idling with someone at the tiller, rising with the throttle; off without.
local function hum()
  if sound == false or (sound == nil and not crewOn) then return end
  if sound == nil then
    local ok, id = pcall(function() return obj:createSFXSource(M.SOUND, 'AudioDefaultLoop3D', 'bfishOutboard', allNodes[1].cid) end)
    sound = ok and id or false
    if not sound then return end
    obj:playSFX(sound)
  end
  local a = math.abs(power)
  obj:setVolumePitch(sound, crewOn and (M.IDLE_VOL + (M.FULL_VOL - M.IDLE_VOL) * a) or 0,
    M.IDLE_PITCH + (M.FULL_PITCH - M.IDLE_PITCH) * a)
end

local function updateGFX(dt)
  if dt <= 0 or #hull == 0 then return end
  t = t + dt
  local ev = electrics.values
  local base = obj:getPosition()
  if lastBase and (base - lastBase):length() > 3 then anchorAt = nil end   -- (put elsewhere, or the world's origin moved)
  lastBase = vec3(base)
  local fwd, up = obj:getDirectionVector():normalized(), obj:getDirectionVectorUp():normalized()
  local flat = vec3(fwd.x, fwd.y, 0)
  flat = flat:length() > 1e-3 and flat:normalized() or vec3(0, 1, 0)
  local side = flat:cross(vec3(0, 0, 1))
  local c, vel = vec3(), vec3()
  for _, n in ipairs(allNodes) do
    c = c + obj:getNodePosition(n.cid) * (n.mass / total)
    vel = vel + obj:getNodeVelocityVector(n.cid) * (n.mass / total)
  end

  -- the motor: the throttle ahead, the brake astern (hands on a fighting fish: it idles)
  local drive = crewOn and not held and ((ev.throttle_input or 0) - (ev.brake_input or 0)) or 0
  power = power + math.max(-1, math.min(1, (drive - power) * math.min(1, M.SPOOL * dt * 2)))
  local steer = crewOn and math.max(-1, math.min(1, ev.steering_input or 0)) or 0
  steer = math.abs(steer) <= M.CENTRE and 0 or (steer - (steer > 0 and M.CENTRE or -M.CENTRE)) / (1 - M.CENTRE)
  local tiller = steer * M.TILLER_DEG
  ev.bfishTiller = (ev.bfishTiller or 0) + (tiller - (ev.bfishTiller or 0)) * math.min(1, dt * 8)
  ev.bfishPower = power
  ev.throttle = math.abs(power)                        -- (what the game's own sounds and apps read)
  hum()

  -- on the water: every point of the keel floats, is damped, and drags through it
  local wet, sternDepth = 0, 0
  if surface then
    local k, d = M.SPRING / #hull, M.DAMP / #hull
    local speed = (vel - flow):dot(flat)
    local lift = M.TRIM * math.abs(speed)
    for _, n in ipairs(hull) do
      local rel = obj:getNodePosition(n.cid)
      local p = base + rel
      local level = surface.z - (surface.nx * rel.x + surface.ny * rel.y) / surface.nz + swell(p)
      local depth = level - p.z
      if n.stern then sternDepth = sternDepth + depth / sternN end
      if depth > 0 then
        local s = math.min(1, depth / 0.10)            -- (skimming: it hardly holds)
        wet = wet + s / #hull
        local v0 = obj:getNodeVelocityVector(n.cid)
        local w = v0 - flow
        local ahead, across = w:dot(flat), w:dot(side)
        local f = vec3(0, 0, k * math.min(depth, M.TUBE_M) - d * v0.z)
        f = f - flat * (s * ahead * (M.DRAG_1 + M.DRAG_2 * math.abs(ahead)) / #hull)
        f = f - side * (s * across * M.SIDE / #hull)
        if n.bow then f = f + vec3(0, 0, s * lift / bowN) elseif n.stern then f = f - vec3(0, 0, s * lift / sternN) end
        obj:applyForceVectorTime(n.cid, f, dt)
      end
    end
  end

  -- the propeller, at the stern: it drives and, turned, swings the stern round
  if surface and wet > 0.2 and sternDepth > M.PROP_DEPTH and math.abs(power) > 0.01 then
    local thrust = power * M.THRUST * (power < 0 and M.ASTERN or 1)
    local a = math.rad(ev.bfishTiller)
    push(flat * (thrust * math.cos(a)), -thrust * math.sin(a) * 1.35, c, up, dt)
  end

  -- the weight in it: you by the tiller, the cargo amidships
  local load = (crewOn and M.CREW_KG or 0) + cargoKg
  if load > 0 then
    for _, n in ipairs(hull) do
      local share = 1 / #hull
      if crewOn then share = (M.CREW_KG * (n.stern and 1.35 or (n.bow and 0.6 or 1.05)) + cargoKg) / load / #hull end
      obj:applyForceVectorTime(n.cid, vec3(0, 0, -9.81 * load * share), dt)
    end
  end

  -- the anchor (the parking brake): down where it was dropped, a slack rope, then it holds
  local brake = ev.parkingbrake_input or 0
  if surface and (brake > 0.5 or not (crewOn or hand)) then    -- (left empty, it lies where you left it)
    anchorAt = anchorAt or (base + c)
    local off = anchorAt - (base + c)
    off.z = 0
    local m = off:length()
    local f = vec3(-vel.x, -vel.y, 0) * 60
    if m > M.ANCHOR_SLACK then f = f + off * (math.min(M.ANCHOR_MAX, (m - M.ANCHOR_SLACK) * M.ANCHOR_K) / m) end
    push(f, 0, c, up, dt)
  else
    anchorAt = nil
  end
  local down = anchorAt and crewOn and 1 or 0
  if down ~= ev.bfishAnchor then
    ev.bfishAnchor = down
    obj:queueGameEngineLua(string.format('if beamngFishing_core and beamngFishing_core.onBoatAnchor then '
      .. 'beamngFishing_core.onBoatAnchor(%s) end', tostring(down == 1)))
  end

  -- a fish on the line: it tows you, and swings the bow its way
  if towForce then
    towLeft = towLeft - dt
    if towLeft <= 0 then towForce = nil
    else push(towForce, flat:cross(towForce).z * 0.5, c, up, dt) end
  end

  -- by hand: the tube nearest the hands (kept while they hold it) pulled after them
  if hand then
    if not handIdx then
      local best
      for i, n in ipairs(allNodes) do
        local q = (base + obj:getNodePosition(n.cid) - hand):length()
        if not best or q < best then best, handIdx = q, i end
      end
    end
    local n = allNodes[handIdx]
    local f = (hand - base - obj:getNodePosition(n.cid)) * M.HAND_K
    f.z = f.z * 0.6
    local a = f:length()
    if a > M.HAND_MAX then f = f * (M.HAND_MAX / a) end
    f = f - vel * M.HAND_C * 0.4
    push(f * 0.7, flat:cross(vec3(f.x, f.y, 0)).z * 0, c, up, dt)
    -- (part of it at the tube itself: it turns to follow)
    for _, q in ipairs(allNodes) do
      local r = (obj:getNodePosition(q.cid) - obj:getNodePosition(n.cid)):length()
      if r < 0.7 then obj:applyForceVectorTime(q.cid, f * (0.3 * (1 - r / 0.7) / 3), dt) end
    end
  end
end

M.init = init
M.reset = init
M.updateGFX = updateGFX
M.water = water
M.crew = crew
M.cargo = cargo
M.hold = holdMotor
M.pull = pull
M.drag = drag

return M
