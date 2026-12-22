-- The trailer's camera and stage hand, in the running game (python tools/dev/mcp.py lua tools/trailer/director.lua):
-- makes _G.bfDirector, ticked by core.lua's dev hook. Then, over run_lua:
--   bfDirector.path({ { pos, at, fov } ... }, seconds)   a free camera along a smooth line, its eyes on another
--   bfDirector.look(at, seconds)                         the walker's view turned to a point, as a hand would
--   bfDirector.walk(pos, at)                             the walker set down there (on the ground), looking at a point
--   bfDirector.day(from, to, seconds)                   the hours run by (core_environment's time: 0 noon, 0.5 midnight)
--   bfDirector.follow(function() return point end, rate)  the walker's eyes kept on a moving point, softly (nil: stop)
--   bfDirector.chase(function() return point end, off, up, fov)  a free camera at `off` from a moving point, eyes `up` over it
--   bfDirector.drive({ point ... }, speed, stop)          the car you sit in, driven through the points (stop: brakes at the last)
--   bfDirector.watch(pos, function() return point end, fov, rate)  a free camera standing there, its eyes on a moving point
--   bfDirector.ui(false)                                 the screens' UI off (and on)
--   bfDirector.adopt()                                   after tools/dev/fish_bot.lua: its tick beside the camera's
--   bfDirector.clear()                                   everything back: the game's camera, the UI, the hook
-- pos and at are vec3s in the game's coordinates (BeamNG.Earth moves its origin as you travel: shoot in one place).
local D = rawget(_G, 'bfDirector') or {}
_G.bfDirector = D
D.ticks = {}

local function smooth(x) return x * x * (3 - 2 * x) end
local function through(a, b, c, d, t)                   -- (Catmull-Rom)
  local t2, t3 = t * t, t * t * t
  return (b * 2 + (c - a) * t + (a * 2 - b * 5 + c * 4 - d) * t2 + (b * 3 - a - c * 3 + d) * t3) * 0.5
end
local function along(keys, field, x)
  local n = #keys
  if n == 1 then return keys[1][field] end
  local s = math.min(n - 1 - 1e-6, x * (n - 1))
  local i = math.floor(s) + 1
  local k = function(j) return keys[math.max(1, math.min(n, j))][field] end
  return through(k(i - 1), k(i), k(i + 1), k(i + 2), s - i + 1)
end

function D.start()
  _G.beamngFishingProbe = { tick = function(dt)
    for id, f in pairs(D.ticks) do
      local ok, err = pcall(f, dt)
      if not ok then D.error, D.ticks[id] = tostring(err), nil end
    end
  end }
end

function D.path(keys, seconds, ease)
  if not commands.isFreeCamera() then commands.setFreeCamera() end
  local t = 0
  D.done = false
  D.ticks.cam = function(dt)
    local x = math.min(1, t / seconds)
    if ease ~= false then x = 0.75 * x + 0.25 * smooth(x) end
    local pos, at, fov = along(keys, 1, x), along(keys, 2, x), along(keys, 3, x)
    local g = be:getSurfaceHeightBelow(pos + vec3(0, 0, 3))
    if g and pos.z < g + 0.22 and g < pos.z + 3 then pos.z = g + 0.22 end        -- (never into the ground)
    local dir = (at - pos):normalized()
    local q = quatFromDir(dir, vec3(0, 0, 1))
    core_camera.setPosRot(0, pos.x, pos.y, pos.z, q.x, q.y, q.z, q.w)
    core_camera.setFOV(0, fov)
    t = t + dt
    if t > seconds then D.done = true end               -- (it stays on the last frame)
  end
end

local function aim(yaw, pitch)
  local cam = core_camera.getCameraDataById(getPlayerVehicle(0):getId())
  gameplay_walk.setRot(vec3(math.sin(yaw), math.cos(yaw), 0), vec3(0, 0, 1))
  cam.unicycle.rotVec.y = 180 + math.deg(pitch)
end
function D.look(at, seconds)
  local f, t = core_camera.getForward(), 0
  local y0, p0 = math.atan2(f.x, f.y), math.asin(f.z)
  D.done = false
  D.ticks.look = function(dt)
    t = t + dt
    local d = (at - core_camera.getPosition()):normalized()
    local dy = (math.atan2(d.x, d.y) - y0 + math.pi) % (2 * math.pi) - math.pi
    local x = smooth(math.min(1, t / math.max(0.01, seconds)))
    aim(y0 + dy * x, p0 + (math.asin(d.z) - p0) * x)
    if t >= seconds then D.done, D.ticks.look = true, nil end
  end
end

-- (rate: how fast the eyes catch up, a second; a little sway, as a person stands)
function D.follow(where, rate)
  if not where then D.ticks.follow = nil return end
  local t, yaw, pitch = 0, nil, nil
  D.ticks.follow = function(dt)
    local at = where()
    if not at then return end
    t = t + dt
    local d = (at - core_camera.getPosition()):normalized()
    local y, p = math.atan2(d.x, d.y), math.asin(d.z)
    if not yaw then
      local f = core_camera.getForward()
      yaw, pitch = math.atan2(f.x, f.y), math.asin(f.z)
    end
    local k = 1 - math.exp(-(rate or 2) * dt)
    yaw = yaw + ((y - yaw + math.pi) % (2 * math.pi) - math.pi) * k
    pitch = pitch + (p - pitch) * k
    aim(yaw + 0.004 * math.sin(t * 0.9), pitch + 0.003 * math.sin(t * 1.3 + 1))
  end
end

function D.walk(pos, at)
  local v = getPlayerVehicle(0)
  if v:getJBeamFilename() ~= 'unicycle' then return 'not on foot' end
  local g = be:getSurfaceHeightBelow(pos + vec3(0, 0, 4))
  local to = at - pos
  local dir = vec3(to.x, to.y, 0):normalized()
  local q = quatFromDir(dir, vec3(0, 0, 1))
  v:setPositionRotation(pos.x, pos.y, (g and g > -1e5 and g or pos.z) + 0.15, q.x, q.y, q.z, q.w)
  D.look(at, 0)
  return 'there'
end

function D.chase(where, off, up, fov, rate)
  if not commands.isFreeCamera() then commands.setFreeCamera() end
  local at
  D.ticks.cam = function(dt)
    local p = where()
    if not p then return end
    at = at and at + (p - at) * (1 - math.exp(-(rate or 4) * dt)) or vec3(p)
    local pos = at + off
    local q = quatFromDir((at + vec3(0, 0, up or 0) - pos):normalized(), vec3(0, 0, 1))
    core_camera.setPosRot(0, pos.x, pos.y, pos.z, q.x, q.y, q.z, q.w)
    core_camera.setFOV(0, fov or 50)
  end
end

function D.watch(pos, where, fov, rate)
  if not commands.isFreeCamera() then commands.setFreeCamera() end
  local at
  D.ticks.cam = function(dt)
    local p = where()
    if not p then return end
    at = at and at + (p - at) * (1 - math.exp(-(rate or 5) * dt)) or vec3(p)
    local q = quatFromDir((at - pos):normalized(), vec3(0, 0, 1))
    core_camera.setPosRot(0, pos.x, pos.y, pos.z, q.x, q.y, q.z, q.w)
    core_camera.setFOV(0, fov or 50)
  end
end

-- The car steers at the next point, its controls sent as a wheel and pedals would. A real wheel's own angle overrides
-- them every frame: so for this car only the 'trailer' source counts, until D.hands(true).
function D.hands(on)
  local v = getPlayerVehicle(0)
  for _, k in ipairs({ 'steering', 'throttle', 'brake', 'parkingbrake' }) do
    v:queueLuaCommand(on and string.format('input.setAllowedInputSource(%q)', k)
      or string.format('input.setAllowedInputSource(%q, "local", false) input.setAllowedInputSource(%q, "trailer", true)', k, k))
  end
end
function D.controls(steer, gas, brake, hold)            -- (steer: + is right)
  getPlayerVehicle(0):queueLuaCommand(string.format('local e = function(k, v) input.event(k, v, 1, nil, nil, nil, "trailer") end '
    .. 'e("steering", %.3f) e("throttle", %.3f) e("brake", %.3f) e("parkingbrake", %d)', steer, gas, brake, hold and 1 or 0))
end
function D.drive(points, speed, stop)
  local i, v = 1, getPlayerVehicle(0)
  D.driven = false
  D.hands(false)
  D.ticks.drive = function()
    local p, f = vec3(v:getPosition()), vec3(v:getDirectionVector())
    local to = points[i] - p
    to.z, f.z = 0, 0
    f = f:normalized()
    if to:length() < (i < #points and 6 or 1.5) or (i == #points and to:dot(f) < 0) then
      i = i + 1
      if not points[i] then
        D.controls(0, 0, 0, stop)
        D.driven, D.ticks.drive = true, nil
        return
      end
      to = points[i] - p
      to.z = 0
    end
    local r = f:cross(vec3(0, 0, 1))
    local steer = math.max(-1, math.min(1, math.atan2(to:dot(r), to:dot(f)) * 1.6))
    local now = v:getVelocity():length()
    local want = stop and i == #points and math.min(speed, math.sqrt(math.max(0, 2 * 2.4 * (to:length() - 0.5)))) or speed
    D.controls(steer, math.max(0, math.min(1, (want - now) * 0.35 + 0.08)), math.max(0, math.min(1, (now - want) * 0.3 - 0.1)))
  end
end

function D.day(from, to, seconds)
  local t = 0
  D.ticks.day = function(dt)
    t = t + dt
    core_environment.setTimeOfDay({ time = from + (to - from) * smooth(math.min(1, t / seconds)), play = false })
    if t >= seconds then D.ticks.day = nil end
  end
end

function D.ui(on) ui_visibility.set(on == true) end

-- (fish_bot.lua sets the hook to its own: called after it, this takes its tick in)
function D.adopt()
  local p = rawget(_G, 'beamngFishingProbe')
  if p and p.tick then D.ticks.bot = p.tick end
  D.start()
end

function D.stopCam()
  D.ticks.cam = nil
  if commands.isFreeCamera() then
    commands.setGameCamera()
    if gameplay_walk and gameplay_walk.isWalking and gameplay_walk.isWalking() then core_camera.setByName(0, 'unicycle') end
  end
end

function D.clear()
  D.hands(true)
  D.ticks = {}
  D.stopCam()
  D.ui(true)
  _G.beamngFishingProbe = nil
end

D.start()
return 'director ready'
