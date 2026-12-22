-- Light on the water, for night fishing: night fish bite more where light falls near the float (habitat.lua). A light
-- source registers a function giving its light level (0..1) at a point, lights.at(pos) is the brightest of them:
--   lights.register('lantern', function(pos) return level end)    -- nil instead of the function: removed
-- One source is built in: the cars' headlights, low and high beams, read from each car's electrics (lights_state)
-- through the game's own vehicle bridge, as career mode's tutorial reads the throttle. The beam's shape (beam) is
-- pure (tests/test_lights.lua); reading the cars is guarded, so the test stubs and other maps work without them.
local M = {}

M.LOW_RANGE_M = 25      -- m a car's low beams light the water
M.HIGH_RANGE_M = 40     -- m its high beams
M.LOW_HALF = 0.6        -- rad either side of the car's nose the low beams spread (34°)
M.HIGH_HALF = 0.4       -- rad the high beams spread (23°: narrower, longer)
M.LOW_LEVEL = 0.8       -- light on the water at the low beams' heart (1: the brightest)
M.HIGH_LEVEL = 1.0      -- and at the high beams'
M.ABOVE_M = 1.5         -- m: a point this far over the lamps is out of the beams (they aim level and down)
M.NEAR_M = 50           -- m: cars farther than this from the point aren't looked at, nor listened to
M.LIGHTS_KEY = 'lights_state'   -- the car's electrics: 0 off, 1 low beams, 2 high beams (vehicle/electrics.lua)
M.SKIP = { unicycle = true, bfish_item = true }   -- the walker and our own items have no headlights

local sources, order = {}, {}

-- Add a light source (name: its own; again: replaced), or remove it (fn nil).
function M.register(name, fn)
  if sources[name] == nil and fn then order[#order + 1] = name end
  sources[name] = fn or nil
  if not fn then
    for i, n in ipairs(order) do if n == name then table.remove(order, i) break end end
  end
end

-- The light (0..1) at pos (vec3): the brightest source there, and its name (nil: none lights it). A source that
-- fails is skipped.
function M.at(pos)
  local best, by = 0, nil
  for _, name in ipairs(order) do
    local ok, v = pcall(sources[name], pos)
    v = ok and math.max(0, math.min(1, tonumber(v) or 0)) or 0
    if v > best then best, by = v, name end
  end
  return best, by
end

-- How much a car's lamps (at lamp, facing fwd: tables with x, y, z) light p, 0..1, by its lights_state (1 low, 2
-- high): brightest straight ahead and near, none outside the spread, past the range, or over the lamps.
function M.beam(lamp, fwd, p, state)
  state = tonumber(state) or 0
  if state < 1 then return 0 end
  local high = state >= 2
  local range = high and M.HIGH_RANGE_M or M.LOW_RANGE_M
  local half = high and M.HIGH_HALF or M.LOW_HALF
  local dx, dy = p.x - lamp.x, p.y - lamp.y
  local flat = math.sqrt(dx * dx + dy * dy)
  if flat > range or flat < 1e-3 or p.z - lamp.z > M.ABOVE_M then return 0 end
  local fl = math.sqrt(fwd.x * fwd.x + fwd.y * fwd.y)
  if fl < 1e-6 then return 0 end                      -- (a car on its nose or its tail)
  local c = (dx * fwd.x + dy * fwd.y) / (flat * fl)
  local angle = math.acos(math.max(-1, math.min(1, c)))
  if angle >= half then return 0 end
  return (high and M.HIGH_LEVEL or M.LOW_LEVEL) * (1 - (angle / half) ^ 2) * (1 - (flat / range) ^ 2)
end

------------------------------------------------------------------------------------------
-- the cars' headlights (game only)

local function bridge()
  return rawget(_G, 'core_vehicleBridge') or (rawget(_G, 'extensions') and extensions.core_vehicleBridge)
end

-- A car's lamps: the middle of its nose (its box's front face, a little under half its height), and its forward.
local function front(v)
  local fwd = v:getDirectionVector():normalized()
  local lamp = v:getPosition() + fwd * 2
  if v.getSpawnWorldOOBB then
    local ok, bb = pcall(v.getSpawnWorldOOBB, v)
    if ok and bb then
      local c, h = bb:getCenter(), bb:getHalfExtents()
      local ext, along = { h.x, h.y, h.z }, 0
      local reach = 2
      for i = 1, 3 do
        local a = math.abs(bb:getAxis(i - 1):dot(fwd))
        if a > along then along, reach = a, ext[i] end
      end
      lamp = c + fwd * reach - vec3(0, 0, h.z * 0.2)
    end
  end
  return lamp, fwd
end

-- Is the way from the lamps to p blocked (terrain, a building, a wall: the static world)?
local function blocked(from, p)
  if not castRayStatic then return false end
  local to = vec3(p.x, p.y, p.z + 0.3)
  local d = to - from
  local len = d:length()
  if len < 1 then return false end
  local ok, hit = pcall(castRayStatic, from, d * (1 / len), len)
  return ok and tonumber(hit) ~= nil and hit < len - 1
end

-- The headlights' light at pos: the brightest car near it with its lights on, facing it, not hidden behind the bank.
-- (Each car near is asked once to report its lights when they change: the bridge keeps the last value.)
function M.headlights(pos)
  local br = bridge()
  if not (br and br.getCachedVehicleData and br.registerValueChangeNotification and be and be.getObjectCount) then
    return 0
  end
  local best = 0
  for i = 0, be:getObjectCount() - 1 do
    local v = be:getObject(i)
    local model = v and v.getJBeamFilename and v:getJBeamFilename()
    if model and not M.SKIP[model] and (v:getPosition() - pos):length() < M.NEAR_M then
      pcall(br.registerValueChangeNotification, v, M.LIGHTS_KEY)    -- (once per car: the bridge skips repeats)
      local state = tonumber(br.getCachedVehicleData(v:getId(), M.LIGHTS_KEY))
      if state and state >= 1 then
        local lamp, fwd = front(v)
        local l = M.beam(lamp, fwd, pos, state)
        if l > best and not blocked(lamp, pos) then best = l end
      end
    end
  end
  return best
end

M.register('headlights', M.headlights)

return M
