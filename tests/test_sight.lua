-- What stands between the eyes and a thing (sight.lua): a ray against triangles, a car's boot shut, open, and with its window gone; outside a
-- trip nothing is in the way.
local stubs = require('stubs')
local h = require('helpers')
getmetatable(vec3()).__div = getmetatable(vec3()).__div or function(a, b) return vec3(a.x / b, a.y / b, a.z / b) end
local sight = require('beamngFishing/sight')
local T = {}

local now = 0
os.clockhp = function() return now end

function T.aRayAndTriangles()
  local x, y, z = { 0, 1, 0, 0, 1, 0 }, { 0, 0, 1, 0, 0, 1 }, { 1, 1, 1, 2, 2, 2 }
  local tris = { 1, 2, 3, 4, 5, 6 }
  local t, which = sight.cuts(0.2, 0.2, 0, 0, 0, 4, tris, x, y, z, 0, 1)
  h.near(t, 0.25, 1e-9) h.eq(which, 1, 'the nearer one')
  t, which = sight.cuts(0.2, 0.2, 0, 0, 0, 4, tris, x, y, z, 0.3, 1)
  h.near(t, 0.5, 1e-9) h.eq(which, 2, 'from farther on')
  t, which = sight.cuts(0.2, 0.2, 5, 0, 0, -5, tris, x, y, z, 0, 1, function(i) return i == 2 end)
  h.eq(which, 1, 'from the other side, one of them no longer there')
  h.eq(sight.cuts(0.8, 0.8, 0, 0, 0, 4, tris, x, y, z, 0, 1), nil, 'beside them')
  h.eq(sight.cuts(0.2, 0.2, 0, 0, 0, 0.9, tris, x, y, z, 0, 1), nil, 'short of them')
end

function T.theBoxFirst()
  local a = { vec3(1, 0, 0), vec3(0, 1, 0), vec3(0, 0, 1) }
  h.eq(sight.nearBox(vec3(-5, 0, 0), vec3(4, 0, 0), vec3(0, 0, 0), a, { 0.9, 2, 0.7 }, 0), false, 'not far enough')
  h.eq(sight.nearBox(vec3(-5, 0, 0), vec3(4.5, 0, 0), vec3(0, 0, 0), a, { 0.9, 2, 0.7 }, 0), true)
  h.eq(sight.nearBox(vec3(-5, 3, 0), vec3(10, 0, 0), vec3(0, 0, 0), a, { 0.9, 2, 0.7 }, 0.5), false, 'past it')
end

-- a car whose boot has a lid of two triangles at z 1 over a floor at 0.4, open to the sky without it
local lid = { [1] = vec3(-0.6, -0.5, 1), [2] = vec3(0.6, -0.5, 1), [3] = vec3(0.6, 0.5, 1), [4] = vec3(-0.6, 0.5, 1) }
local tris = { { id1 = 1, id2 = 2, id3 = 3, partOrigin = 'covet_backglass' }, { id1 = 1, id2 = 3, id3 = 4, partOrigin = 'covet_backglass' } }
local vdata = { triangles = tris }
local asked = 0
local car = { getId = function() return 9 end, getJBeamFilename = function() return 'covet' end, getPosition = function() return vec3(0, 0, 0) end,
  getNodePosition = function(_, cid) return lid[cid] end, queueLuaCommand = function() asked = asked + 1 end,
  getSpawnWorldOOBB = function() return { getCenter = function() return vec3(0, 0, 0.6) end, getHalfExtents = function() return vec3(0.9, 2, 0.7) end,
    getAxis = function(_, i) return ({ [0] = vec3(1, 0, 0), vec3(0, 1, 0), vec3(0, 0, 1) })[i] end } end }
be.getObjectCount = function() return 1 end
be.getObject = function() return car end
core_vehicle_manager = { getVehicleData = function() return { vdata = vdata } end }

local trip = true
sight.setup(function() return trip end)
local eye, floor = vec3(0, -0.8, 1.9), vec3(0, 0, 0.4)

function T.aShutLid()
  trip, now = true, now + 10
  local hit, part = sight.blocked(eye, floor)
  h.eq(hit, true) h.eq(part, 'covet_backglass')
  h.eq((sight.blocked(eye, vec3(0, -0.3, 1.4))), false, 'what stands on it is there to be had')
  trip = false
  h.eq(sight.blocked(eye, floor), false, 'no trip: as ever')
end

function T.openedItLetsYouIn()
  trip, now = true, now + 10
  h.eq((sight.blocked(eye, floor)), true)
  local shut = { lid[3], lid[4] }
  lid[1], lid[2] = vec3(-0.6, 0.5, 2), vec3(0.6, 0.5, 2)     -- (swung up)
  h.eq((sight.blocked(eye, floor)), true, 'read a moment ago')
  now = now + 1
  h.eq((sight.blocked(eye, floor)), false)
  lid[1], lid[2] = vec3(-0.6, -0.5, 1), vec3(0.6, -0.5, 1)
  now = now + 1
  h.eq((sight.blocked(eye, floor)), true, 'and shut again')
  assert(asked > 0, 'the car is asked for its windows')
  sight.brokenIs(9, { 'covet_backglass' })
  h.eq((sight.blocked(eye, floor)), false, 'its glass gone')
  sight.brokenIs(9, {})
  h.eq((sight.blocked(eye, floor)), true)
end

function T.zHandIsThickerThanARay()          -- (last: it leaves another lid)
  trip, now = true, now + 10
  -- (a gap of 8 cm between two halves of the lid, right under the ray)
  lid[1], lid[2], lid[3], lid[4] = vec3(-0.6, -0.5, 1), vec3(-0.04, -0.5, 1), vec3(-0.04, 0.5, 1), vec3(-0.6, 0.5, 1)
  lid[5], lid[6], lid[7], lid[8] = vec3(0.04, -0.5, 1), vec3(0.6, -0.5, 1), vec3(0.6, 0.5, 1), vec3(0.04, 0.5, 1)
  tris[3], tris[4] = { id1 = 5, id2 = 6, id3 = 7, partOrigin = 'lid' }, { id1 = 5, id2 = 7, id3 = 8, partOrigin = 'lid' }
  vdata = { triangles = tris }                           -- (rebuilt: learnt anew)
  h.eq((sight.blocked(eye, floor)), false, 'a ray gets through')
  h.eq(sight.passes(eye, floor, sight.HAND_M), false, 'a hand does not')
  h.eq(sight.veil(eye, floor), false, 'something flat just does')
  trip = false
  h.eq(sight.passes(eye, floor, sight.HAND_M), true)
end

function T.whatTheLidsSay()
  local shut, open = { id = 'boot', kind = 'lid', state = 'shut' }, { id = 'boot', kind = 'lid', state = 'open' }
  h.eq(sight.heed({ boot = true, back = true }, { shut }).boot, nil, 'known to be shut: no ray talks it open')
  h.eq(sight.heed({ boot = true, back = true }, { shut }).back, true)
  h.eq(sight.heed({ boot = true }, { open }).boot, true)
  h.eq(sight.heed({ boot = true }, nil).boot, true, 'nothing known: the rays')
  local gate, door = { id = 'tailgate', kind = 'lid', state = 'shut' }, { id = 'door_RL', kind = 'door', state = 'open' }
  h.eq(sight.heed({ boot = true }, { gate }).boot, nil)
  h.eq(sight.heed({ boot = true }, { gate, door }).boot, true, 'over the back seat of an estate')
  h.eq(sight.heed({ boot = true }, { gate }, true).boot, true, 'a bed is open at the top')
  h.eq(sight.heed({ boot = true, window = true }, { gate }).boot, true, 'its window gone')
end

return T
