-- A fishing item's own physics (vehicles/bfish_item: a fish, the cooler, a rod, a bait pack, camp gear). The game side
-- (beamngFishing/items.lua) drives it with controller.getControllerSafe('bfishItem').<fn>(...):
--   hold(x, y, z, ax, ay, az, bx, by, bz, wriggle, vx, vy, vz, air)
--                      carried: a damped spring pulls the item to that point (world), gravity cancelled; a, b (world
--                      directions of the model's x and y axes, optional): a second spring turns it to that pose;
--                      wriggle 0..1: a live fish fighting in the hands; air (1): it pushes nothing just now (a ghost, items.lua's
--                      air), so it follows briskly however heavy it is
--   hang(x, y, z, energy) a fish on the line: its head held at that point (world: the hook), the rest of it hanging
--                      and swinging; energy 0..1: how hard it thrashes (in bursts)
--   tether(x, y, z, vx, vy, vz, ax, ay, az, bx, by, bz, up)
--                      set down in a car: kept to that place (world, moving with the car at v) and that pose (a, b:
--                      as for hold) by a soft spring, a gummy rope, so it rides along; it still rests on the floor, and
--                      a fish still flops. up (1): no floor under it (the boat's deck): held up too
--   release(vx, vy, vz) let go, with that velocity added (a throw; 0 0 0: dropped)
--   stand(ax, ay, az, bx, by, bz)
--                      camp gear set down on the ground: turned to stand in that pose (a, b: as for hold) about
--                      where it is, and kept so, its sliding damped (pushed into the soil); it still rests on the
--                      ground and a hit still knocks it about (the game side lays it over then: release)
--   flop(strength, dx, dy) a fish on land: hops now and then, beating its tail, the hops leaning toward (dx, dy) (the
--                       water); strength 0..1 (it tires), 0: lies still
--   floor(z, gx, gy, x, y) the ground's top under it: z at x, y (world), rising gx, gy a metre: nothing sinks deeper than
--                       that. The game's snow and sand are soft (a thing went 15 cm into fresh snow, a fish out of sight).
--                       No arguments: none
--   setMass(kg)         a container's weight with what's in it: every node and beam scaled from the part's own (as
--                       career mode's cargo containers do), so it's heavier in the hands and in a car
-- A fish is a soft body (build_props.py: four cross-sections along its spine, fs<0..3><t b l r>, head to tail): its
-- tail beats side to side and it bends; other items are rigid boxes. A heavy thing (over LIGHT_KG) follows the hands
-- slower, on a softer spring and with less pull.
local M = {}
M.type = "auxiliary"

M.HOLD_K = 90            -- 1/s^2: the carrying spring
M.HOLD_C = 14            -- 1/s: its damping (against the carrier's motion, not the world's)
M.TURN_K = 140           -- 1/s^2: the spring turning it to the pose asked for
M.SPIN_C = 18            -- 1/s: how quickly a carried item stops spinning (and the turning spring's damping)
M.MAX_ACC = 80           -- m/s^2: the most the hands pull (a heavy thing lags, a wall stops it)
M.LIGHT_KG = 12          -- kg: up to this an item follows the hands briskly; n times heavier, its spring n times softer
M.HAND_N = 260           -- N: the most the hands pull a heavy thing with (on top of holding it up): a full cooler lags
M.TETHER_K = 80          -- 1/s^2: the gummy rope keeping an item to its place in a car
M.TETHER_C = 14          -- 1/s: its damping (against the car's motion, not the world's)
M.TETHER_ACC = 40        -- m/s^2: the most it pulls (a crash still throws things about)
M.GROUND_C = 2.5         -- 1/s: a fish lying about grips the ground (it doesn't slide and roll off down the bank)
M.HANG_K = 320           -- 1/s^2: the line holding a hanging fish's head at the hook
M.HANG_C = 24            -- 1/s: its damping
M.SWING_C = 0.6          -- 1/s: air on a hanging fish (its swing dies down slowly)
M.BEAT_ACC = 140         -- m/s^2: a full-strength tail beat on the tail's nodes
M.BEAT_HZ = 5            -- tail beats a second while thrashing
M.STAND_K = 120          -- 1/s^2: the spring standing camp gear up (and keeping it so)
M.STAND_C = 6            -- 1/s: its sliding damped (a stick in the soil stays put)
M.FLOOR_K = 900          -- 1/s^2: how firm the ground's top is (a centimetre in: its weight is carried)
M.FLOOR_C = 36           -- 1/s: a fall onto it damped ...
M.FLOOR_GRIP = 7         -- 1/s: ... and a slide over it
M.FLOOR_SINK = -0.012    -- m it may stand in it (it settles about 2 cm deeper than that)

local nodes, masses, rest, section, totalMass = {}, {}, {}, {}, 0
local baseMasses, baseTotal = {}, 0                -- (the part's own node masses: setMass scales from them)
local massScale, springScale, wantScale = 1, 1, nil -- (the weight's scale on the nodes, on the beams, and asked for)
local spine = {}                                   -- a fish's node indices by section, 0 (head) .. tail (empty: a box)
local tail = 0                                      -- the tail's section
local fish = false
local mode, target, axisA, axisB, wriggle = 'free', nil, nil, nil, 0
local air = false                                  -- (hold's: a ghost has no weight in the hands)
local along = vec3(0, 0, 0)                        -- how fast whoever carries it goes (m/s)
local energy, burst, burstLeft, beatPhase = 0, false, 0.3, 0
local flopStrength, flopDir, flopTimer = 0, nil, 0.5
local throwVel = nil
local ground = nil         -- floor's: { z, gx, gy, x, y }
local airborne = 0         -- s left of a hop or a throw (no grip meanwhile)

local function centreOf(list)
  local p, v, m = vec3(), vec3(), 0
  for _, i in ipairs(list) do
    local cid = nodes[i]
    p = p + obj:getNodePosition(cid) * masses[i]
    v = v + obj:getNodeVelocityVector(cid) * masses[i]
    m = m + masses[i]
  end
  m = math.max(m, 1e-6)
  return p / m, v / m, m
end

local allIdx = {}
local function centre() return centreOf(allIdx) end

local function init()
  nodes, masses, rest, section, totalMass, allIdx = {}, {}, {}, {}, 0, {}
  massScale, springScale, wantScale = 1, 1, nil
  baseMasses, baseTotal = {}, 0
  spine, tail = {}, 0
  local c = vec3()
  for _, n in pairs(v.data.nodes) do
    local m = obj:getNodeMass(n.cid)
    local i = #nodes + 1
    nodes[i], masses[i], rest[i] = n.cid, m, vec3(n.pos)
    baseMasses[i] = obj.getOriginalNodeMass and obj:getOriginalNodeMass(n.cid) or m
    baseTotal = baseTotal + baseMasses[i]
    allIdx[i] = i
    local s = type(n.name) == 'string' and tonumber(n.name:match('^fs(%d)')) or nil
    section[i] = s
    if s then
      spine[s] = spine[s] or {}
      table.insert(spine[s], i)
      tail = math.max(tail, s)
    end
    totalMass = totalMass + m
    c = c + vec3(n.pos) * m
  end
  fish = spine[0] ~= nil and tail >= 2
  totalMass = math.max(totalMass, 1e-4)
  c = c / totalMass
  for i = 1, #rest do rest[i] = rest[i] - c end      -- (each node's place in the model, about its centre)
end

-- (a fish's sideways direction now: from its right to its left nodes)
local function sideDir()
  local l, r = vec3(), vec3()
  for s = 0, tail do
    for _, i in ipairs(spine[s] or {}) do
      local pos = obj:getNodePosition(nodes[i])
      if rest[i].x > 1e-4 then l = l + pos elseif rest[i].x < -1e-4 then r = r + pos end
    end
  end
  local d = l - r
  return d:length() > 1e-6 and d:normalized() or vec3(1, 0, 0)
end

-- One frame of tail beating at strength s: the tail swung sideways one way then the other, the head a little the
-- other way (it bends like a swimming fish).
local function beat(s, dt)
  if not fish or s <= 0 then return end
  beatPhase = beatPhase + dt * M.BEAT_HZ * 2 * math.pi
  local push = sideDir() * (math.sin(beatPhase) * M.BEAT_ACC * s)
  for _, i in ipairs(spine[tail]) do obj:applyForceVectorTime(nodes[i], push * masses[i], dt) end
  for _, i in ipairs(spine[tail - 1]) do obj:applyForceVectorTime(nodes[i], push * (0.45 * masses[i]), dt) end
  for _, i in ipairs(spine[0]) do obj:applyForceVectorTime(nodes[i], push * (-0.35 * masses[i]), dt) end
end

-- Bursts of thrashing (for et seconds of strength e), rests between.
local function thrash(e, dt)
  burstLeft = burstLeft - dt
  if burstLeft <= 0 then
    burst = not burst and e > 0
    burstLeft = burst and (0.35 + math.random() * 0.9) or (0.3 + math.random() * 1.6 * (1.3 - e))
  end
  if burst then beat(e, dt) end
end

-- (x, y, z: where it's wanted; ax .. bz: the pose; w: how a live fish wriggles; vx, vy, vz: how fast its carrier goes)
local function hold(x, y, z, ax, ay, az, bx, by, bz, w, vx, vy, vz, a)
  air = a == 1
  mode, target = 'hold', vec3(x, y, z)
  along = vec3(tonumber(vx) or 0, tonumber(vy) or 0, tonumber(vz) or 0)
  if ax and bx then
    axisA, axisB = vec3(ax, ay, az):normalized(), vec3(bx, by, bz):normalized()
  else
    axisA, axisB = nil, nil
  end
  wriggle = math.max(0, math.min(1, tonumber(w) or 0))
end

local function hang(x, y, z, e)
  mode, target = 'hang', vec3(x, y, z)
  energy = math.max(0, math.min(1, tonumber(e) or 0))
end

local tetherVel, tetherUp = vec3(), 0
local function tether(x, y, z, vx, vy, vz, ax, ay, az, bx, by, bz, up)
  tetherUp = up == 1 and 9.81 or 0
  mode, target, tetherVel = 'tether', vec3(x, y, z), vec3(vx, vy, vz)
  axisA, axisB = vec3(ax, ay, az):normalized(), vec3(bx, by, bz):normalized()
end

local function stand(ax, ay, az, bx, by, bz)
  mode, target = 'stand', nil
  axisA, axisB = vec3(ax, ay, az):normalized(), vec3(bx, by, bz):normalized()
end

local function release(vx, vy, vz)
  mode, target, axisA, axisB = 'free', nil, nil, nil
  if vx and (vx ~= 0 or vy ~= 0 or vz ~= 0) then throwVel = vec3(vx, vy, vz) end
end

local function floor(z, gx, gy, x, y)
  ground = z and { z = z - M.FLOOR_SINK, gx = gx or 0, gy = gy or 0, x = x or 0, y = y or 0 } or nil
end

-- (each node under the ground's top pushed back up to it, and gripped)
local function updateFloor(dt)
  local o = obj:getPosition()
  for i, cid in ipairs(nodes) do
    local p = obj:getNodePosition(cid)
    local under = ground.z + ground.gx * (p.x + o.x - ground.x) + ground.gy * (p.y + o.y - ground.y) - (p.z + o.z)
    if under > 0 and under < 0.6 then
      local v = obj:getNodeVelocityVector(cid)
      local up = math.max(0, math.min(160, M.FLOOR_K * under - M.FLOOR_C * v.z))
      obj:applyForceVectorTime(cid, vec3(-v.x * M.FLOOR_GRIP, -v.y * M.FLOOR_GRIP, up) * masses[i], dt)
    end
  end
end

local function flop(strength, dx, dy)
  flopStrength = math.max(0, math.min(1, tonumber(strength) or 0))
  flopDir = dx and vec3(dx, dy, 0) or nil
end

local function applyMass(f)
  totalMass = 0
  for i, cid in ipairs(nodes) do
    masses[i] = baseMasses[i] * f
    obj:setNodeMass(cid, masses[i])
    totalMass = totalMass + masses[i]
  end
  massScale = f
end

-- (the cage's beams stiffen with it: build_props.py sets them by the node mass)
local function applySprings(f)
  for _, b in pairs(v.data.beams or {}) do
    if b.cid and tonumber(b.beamSpring) and tonumber(b.beamDamp) then
      obj:setBeamSpringDamp(b.cid, b.beamSpring * f, b.beamDamp * f, -1, -1)
    end
  end
  springScale = f
end

local function setMass(kg)
  kg = tonumber(kg)
  if fish or not kg or kg <= 0 or baseTotal <= 0 then return end
  wantScale = kg / baseTotal
end

-- A weight change a frame at a time, stiff beams never on light nodes: heavier, the masses first and the springs
-- the frame after; lighter, the springs first. (Both in one frame blew the item apart: the springs took hold first.)
local function stepMass()
  if not wantScale then return end
  if wantScale > springScale then
    if massScale ~= wantScale then applyMass(wantScale) else applySprings(wantScale) end
  else
    if springScale ~= wantScale then applySprings(wantScale) else applyMass(wantScale) end
  end
  if massScale == wantScale and springScale == wantScale then wantScale = nil end
end

-- a velocity change dv for every node over dt (an impulse spread over the frame)
local function kick(dv, dt)
  for i, cid in ipairs(nodes) do
    obj:applyForceVectorTime(cid, dv * (masses[i] / dt), dt)
  end
  airborne = 0.5
end

-- (a fish lying about: its sliding damped, not its fall)
local function grip(dt)
  airborne = airborne - dt
  if not fish or airborne > 0 then return end
  local _, vel = centre()
  if math.abs(vel.z) > 1.5 then return end           -- (falling: no ground under it yet)
  local slide = vec3(vel.x, vel.y, 0) * (-M.GROUND_C)
  for i, cid in ipairs(nodes) do obj:applyForceVectorTime(cid, slide * masses[i], dt) end
end

local function updateHold(dt)
  local c, vel = centre()
  -- a heavy thing: the springs softer by as much as it's heavier (as damped as before), the pull no more than HAND_N
  local heavy = air and 1 or math.max(1, totalMass / M.LIGHT_KG)
  local soft = math.sqrt(heavy)
  local acc = (target - (c + obj:getPosition())) * (M.HOLD_K / heavy) - (vel - along) * (M.HOLD_C / soft)
  local a = acc:length()
  local most = air and M.MAX_ACC or math.min(M.MAX_ACC, M.HAND_N / totalMass)
  if a > most then acc = acc * (most / a) end
  acc = acc + vec3(0, 0, 9.81)                   -- (held up: gravity cancelled)
  -- the turning spring: each node pulled to its place in the pose asked for, less what that would move the whole;
  -- a fish's tail held loosely (it can still bend and beat)
  local turn, mean = {}, vec3()
  if axisA then
    local axisC = axisA:cross(axisB):normalized()
    for i, cid in ipairs(nodes) do
      local o = rest[i]
      local want = c + axisA * o.x + axisB * o.y + axisC * o.z
      local k = M.TURN_K / heavy * ((section[i] == tail and 0.25) or (section[i] == tail - 1 and 0.5) or 1)
      turn[i] = (want - obj:getNodePosition(cid)) * k
      mean = mean + turn[i] * masses[i]
    end
    mean = mean / totalMass
  end
  for i, cid in ipairs(nodes) do
    local m = masses[i]
    local spin = obj:getNodeVelocityVector(cid) - vel
    local f = acc - spin * ((section[i] == tail and M.SPIN_C * 0.3 or M.SPIN_C) / soft)
    if turn[i] then f = f + turn[i] - mean end
    obj:applyForceVectorTime(cid, f * m, dt)
  end
  if wriggle > 0 then thrash(wriggle, dt) end     -- a live fish fighting in the hands
end

local function updateHang(dt)
  if not fish then return updateHold(dt) end
  local head, headVel, headMass = centreOf(spine[0])
  -- the line: the head pulled to the hook, carrying the whole fish's weight; the rest hangs and swings under it
  local acc = (target - (head + obj:getPosition())) * M.HANG_K - headVel * M.HANG_C
  local a = acc:length()
  if a > 200 then acc = acc * (200 / a) end
  acc = acc + vec3(0, 0, 9.81 * totalMass / headMass)
  for _, i in ipairs(spine[0]) do obj:applyForceVectorTime(nodes[i], acc * masses[i], dt) end
  for i, cid in ipairs(nodes) do
    if section[i] ~= 0 then
      obj:applyForceVectorTime(cid, (obj:getNodeVelocityVector(cid) - headVel) * (-M.SWING_C * masses[i]), dt)
    end
  end
  thrash(energy, dt)
end

local function updateTether(dt)
  local c, vel = centre()
  local acc = (target - (c + obj:getPosition())) * M.TETHER_K + (tetherVel - vel) * M.TETHER_C
  local a = acc:length()
  if a > M.TETHER_ACC then acc = acc * (M.TETHER_ACC / a) end
  acc = acc + vec3(0, 0, tetherUp)
  local axisC = axisA:cross(axisB):normalized()
  local turn, mean = {}, vec3()
  for i, cid in ipairs(nodes) do
    local o = rest[i]
    local want = c + axisA * o.x + axisB * o.y + axisC * o.z
    turn[i] = (want - obj:getNodePosition(cid)) * (M.TURN_K * 0.35 * ((section[i] == tail and 0.3) or 1))
    mean = mean + turn[i] * masses[i]
  end
  mean = mean / totalMass
  for i, cid in ipairs(nodes) do
    local spin = obj:getNodeVelocityVector(cid) - vel
    obj:applyForceVectorTime(cid, (acc + turn[i] - mean - spin * (M.SPIN_C * 0.5)) * masses[i], dt)
  end
end

-- (standing: each node turned to its place in the pose about the centre, gravity left to hold it on the ground)
local function updateStand(dt)
  local c, vel = centre()
  local axisC = axisA:cross(axisB):normalized()
  local turn, mean = {}, vec3()
  for i, cid in ipairs(nodes) do
    local o = rest[i]
    local want = c + axisA * o.x + axisB * o.y + axisC * o.z
    turn[i] = (want - obj:getNodePosition(cid)) * M.STAND_K
    mean = mean + turn[i] * masses[i]
  end
  mean = mean / totalMass
  local slide = vec3(vel.x, vel.y, 0) * (-M.STAND_C)
  for i, cid in ipairs(nodes) do
    local spin = obj:getNodeVelocityVector(cid) - vel
    obj:applyForceVectorTime(cid, (turn[i] - mean + slide - spin * (M.SPIN_C * 0.5)) * masses[i], dt)
  end
end

local function updateFlop(dt)
  if flopStrength <= 0 then return end
  flopTimer = flopTimer - dt
  if flopTimer <= 0 then
    -- (slow and clumsy: a hop now and then, only half toward the water: time to grab it again)
    flopTimer = 0.9 + math.random() * (2.2 - 0.9 * flopStrength)
    local s = flopStrength
    local side = flopDir and flopDir:normalized() or vec3(math.random() - 0.5, math.random() - 0.5, 0):normalized()
    side = side + vec3(math.random() - 0.5, math.random() - 0.5, 0) * 1.6
    kick(vec3(0, 0, 1.1 + 1.3 * s) + side * (0.45 * s), dt)
    burst, burstLeft = true, 0.25 + 0.25 * s       -- (and its tail slaps as it hops)
  end
  if burst then
    burstLeft = burstLeft - dt
    if burstLeft <= 0 then burst = false end
    beat(flopStrength, dt)
  end
end

local function updateGFX(dt)
  if dt <= 0 or #nodes == 0 then return end
  stepMass()
  if throwVel then
    kick(throwVel, dt)
    throwVel, airborne = nil, 2.0
  end
  if ground and (mode == 'free' or mode == 'stand') then updateFloor(dt) end
  if mode == 'hold' and target then return updateHold(dt) end
  if mode == 'tether' and target then
    updateTether(dt)
    return updateFlop(dt)
  end
  if mode == 'hang' and target then return updateHang(dt) end
  if mode == 'stand' and axisA then return updateStand(dt) end
  grip(dt)
  updateFlop(dt)
end

M.init = init
M.reset = init
M.updateGFX = updateGFX
M.hold = hold
M.hang = hang
M.tether = tether
M.release = release
M.stand = stand
M.floor = floor
M.flop = flop
M.setMass = setMass

return M
