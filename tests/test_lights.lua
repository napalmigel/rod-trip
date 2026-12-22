-- Light on the water (lights.lua): the registry, the shape of a car's beams, and the headlights read from the cars
-- (stubbed: the vehicle bridge's cache, a car and the static world's raycast).
local stubs = require('stubs')
local lights = require('beamngFishing/lights')
local h = require('helpers')
local T = {}

local LAMP, NORTH = { x = 0, y = 0, z = 1 }, { x = 0, y = 1, z = 0 }
local function at(x, y, z) return { x = x, y = y, z = z or 0 } end

function T.beamShape()
  h.eq(lights.beam(LAMP, NORTH, at(0, 10), 0), 0, 'lights off')
  local near, far = lights.beam(LAMP, NORTH, at(0, 5), 1), lights.beam(LAMP, NORTH, at(0, 20), 1)
  assert(near > far and far > 0, 'dimmer farther: ' .. near .. ', ' .. far)
  h.eq(lights.beam(LAMP, NORTH, at(0, 26), 1), 0, 'past the low beams')
  assert(lights.beam(LAMP, NORTH, at(0, 35), 2) > 0, 'the high beams reach it')
  h.eq(lights.beam(LAMP, NORTH, at(0, -5), 1), 0, 'behind the car')
  h.eq(lights.beam(LAMP, NORTH, at(10, 5), 1), 0, 'off to the side')
  assert(lights.beam(LAMP, NORTH, at(2, 10), 1) < lights.beam(LAMP, NORTH, at(0, 10), 1), 'dimmer off the axis')
  h.eq(lights.beam(LAMP, NORTH, at(0, 10, 3), 1), 0, 'up a bank over the beams')
  h.eq(lights.beam(LAMP, { x = 0, y = 0, z = 1 }, at(0, 10), 1), 0, 'a car standing on its tail')
  assert(lights.beam(LAMP, NORTH, at(0, 10), 2) > lights.beam(LAMP, NORTH, at(0, 10), 1), 'high beams brighter')
  assert(lights.beam(LAMP, NORTH, at(0, 1), 2) <= 1, 'at most 1')
end

function T.registryTakesTheBrightest()
  lights.register('test_a', function() return 0.3 end)
  lights.register('test_b', function(pos) return pos.x > 0 and 0.7 or 0 end)
  lights.register('test_bad', function() error('broken lantern') end)
  lights.register('test_big', function() return 5 end)
  local l, by = lights.at(vec3(1, 0, 0))
  h.eq(l, 1, 'clamped to 1')
  h.eq(by, 'test_big')
  lights.register('test_big', nil)
  l, by = lights.at(vec3(1, 0, 0))
  h.near(l, 0.7, 1e-9, 'the brightest left')
  h.eq(by, 'test_b')
  l, by = lights.at(vec3(-1, 0, 0))
  h.near(l, 0.3, 1e-9, 'there only the first')
  lights.register('test_a', nil) lights.register('test_b', nil) lights.register('test_bad', nil)
  l, by = lights.at(vec3(-1, 0, 0))
  h.eq(l, 0, 'nothing lit: no cars in the stubs')
  h.eq(by, nil)
end

-- a car at (0, -3) facing north (+y), its box 4.6 m long; the bridge's cache; the static world: ground at z = 0 and,
-- with wall set, a wall across y = 5
local cache, registered, wall = {}, {}, false
local function car(id, model, pos, fwd)
  return {
    getJBeamFilename = function() return model end,
    getId = function() return id end,
    getPosition = function() return vec3(pos) end,
    getDirectionVector = function() return vec3(fwd) end,
    getSpawnWorldOOBB = function()
      local c = vec3(pos) + vec3(0, 0, 0.7)
      return { getCenter = function() return c end, getHalfExtents = function() return vec3(0.9, 2.3, 0.7) end,
        getAxis = function(_, i) return ({ vec3(1, 0, 0), vec3(0, 1, 0), vec3(0, 0, 1) })[i + 1] end }
    end,
  }
end

function T.headlightsOnTheWater()
  local cars = { car(7, 'pickup', vec3(0, -3, 0), vec3(0, 1, 0)), car(8, 'unicycle', vec3(0, 0, 0), vec3(0, 1, 0)) }
  be.getObjectCount = function() return #cars end
  be.getObject = function(_, i) return cars[i + 1] end
  core_vehicleBridge = {
    registerValueChangeNotification = function(v, key) registered[v:getId()] = key end,
    getCachedVehicleData = function(id, key) return cache[id] and cache[id][key] end,
  }
  castRayStatic = function(from, dir, len)
    if wall and dir.y > 0 then
      local d = (5 - from.y) / dir.y
      if d > 0 and d < len then return d end
    end
    return len
  end
  local float = vec3(0, 12, 0)
  h.eq(lights.at(float), 0, 'the car\'s lights not heard of yet')
  h.eq(registered[7], 'lights_state', 'asked to report its lights')
  h.eq(registered[8], nil, 'not the walker')
  cache[7] = { lights_state = 0 }
  h.eq(lights.at(float), 0, 'lights off')
  cache[7].lights_state = 1
  local low, by = lights.at(float)
  assert(low > 0.3, 'low beams on the float 12 m off the nose: ' .. low)
  h.eq(by, 'headlights')
  cache[7].lights_state = 2
  assert(lights.at(float) > low, 'brighter with the high beams')
  h.eq(lights.at(vec3(0, -15, 0)), 0, 'nothing behind it')
  wall = true
  h.eq(lights.at(float), 0, 'a wall between')
  wall = false
  h.eq(lights.at(vec3(0, 100, 0)), 0, 'too far')
  cars = {}
end

return T
