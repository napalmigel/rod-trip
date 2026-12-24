-- trip/spots.lua: what a building is by its name, where along a road something may stand, sites; the looking, on flat ground with a wall, a slope, water, a road.
require('stubs')
local spots = require('beamngFishing/trip/spots')
local h = require('helpers')
local T = {}

function T.aHashIsAlwaysTheSameAndEven()
  h.eq(spots.hash(5, 'abc'), spots.hash(5, 'abc'))
  assert(spots.hash(5, 'abc') ~= spots.hash(6, 'abc') and spots.hash(5, 'abc') ~= spots.hash(5, 'abd'))
  local n = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 }
  for i = 1, 5000 do
    local u = spots.hash(42, 'v' .. i)
    assert(u >= 0 and u < 1)
    n[1 + math.floor(u * 10)] = n[1 + math.floor(u * 10)] + 1
  end
  for i = 1, 10 do assert(n[i] > 400 and n[i] < 600, 'a tenth of them: ' .. n[i]) end
  -- one roll says nothing of the next (a sum of two would keep to its place)
  local pairs_ = {}
  for i = 1, 6400 do
    local k = math.floor(spots.hash(9, i .. '#3') * 8) .. ',' .. math.floor(spots.hash(9, i .. '#4') * 8)
    pairs_[k] = (pairs_[k] or 0) + 1
  end
  for a = 0, 7 do for b = 0, 7 do
    local c = pairs_[a .. ',' .. b] or 0
    assert(c > 55 and c < 150, 'every pair is met: ' .. a .. ',' .. b .. ': ' .. c)
  end end
end

function T.whatABuildingIs()
  local function k(p) return spots.classify(p) end
  h.eq(k('/levels/Utah/art/shapes/buildings/ut_gas_station.DAE'), 'station')
  h.eq(k('/levels/utah/art/shapes/buildings/dealer_c.dae'), 'yard') h.eq(k('art/ut_autorepair_walls.DAE'), 'yard')
  h.eq(k('/levels/west_coast_usa/art/shapes/buildings/s_bld_warehouse_002.dae'), 'barn') h.eq(k('x/airport_hangar.dae'), 'barn')
  h.eq(k('x/ut_old_shed_v2.DAE'), 'barn') h.eq(k('x/ut_tent_a.DAE'), 'camp')
  h.eq(k('/levels/utah/art/shapes/ut_roadsigns/ut_gas_station.DAE'), nil, 'a road sign') h.eq(k('x/clutter_workshop_shelves_4x1.dae'), nil)
  h.eq(k('/art/shapes/garage_and_dealership/deal_covered_car_barstow_1.dae'), nil) h.eq(k('x/utah_boulder_1.dae'), nil) h.eq(k(nil), nil) h.eq(k('x/house_small1.dae'), nil)
end

local function graph()
  return { a = { pos = vec3(0, 0, 0), radius = 4, links = { b = { drivability = 1 } } }, b = { pos = vec3(700, 0, 0), radius = 4, links = { a = { drivability = 1 }, c = { drivability = 0.4 } } },
    c = { pos = vec3(700, 350, 0), radius = 2, links = {} }, d = { pos = vec3(900, 0, 0), radius = 2, links = { b = { drivability = 0.05 } } } }
end

function T.vergesAlongTheRoads()
  local v = spots.verges(graph())
  local n, ends, side = 0, 0, {}
  for _, c in ipairs(v) do
    if c.kind == 'end' then ends = ends + 1
    else
      n = n + 1
      side[c.sx .. ',' .. c.sy] = true
      assert(math.abs(c.sx * c.dx + c.sy * c.dy) < 1e-9, 'to the side')
      assert(c.x <= 700.1 and c.half >= 2 and c.half <= 4)
      assert(c.x > 700 - 1e-6 or math.abs(c.y) < 1e-6)
    end
  end
  assert(n >= 13 and n <= 17, 'one in 70 m, the link stored twice counted once: ' .. n)
  h.eq(ends, 3, 'where a track ends')
  local w = spots.verges(graph())
  for i, c in ipairs(v) do h.eq(w[i].id, c.id) h.eq(w[i].sx, c.sx) end
end

function T.buildingsNearEachOtherAreOneSite()
  local function b(kind, x, y) return { kind = kind, x0 = x - 5, y0 = y - 5, x1 = x + 5, y1 = y + 5, z0 = 0, z1 = 4 } end
  local s = spots.sites({ b('barn', 40, 0), b('station', 0, 0), b('yard', 400, 0) })
  h.eq(#s, 2) h.eq(s[1].kind, 'station', 'the station names it') h.eq(#s[1].boxes, 2) h.eq(s[2].kind, 'yard')
  local pts = spots.grid(b('barn', 0, 0), 1.7, 1.2)
  assert(#pts > 40 and #pts <= 60)
  assert(#spots.grid({ x0 = 0, y0 = 0, x1 = 150, y1 = 80 }, 1.7, 1.2) <= spots.NOOK_MAX * 1.1, 'a big one no more')
end

function T.parkingPlaces()
  local p = spots.parking({ parkingSpots = { { pos = { 1, 2, 3 }, rot = { 0, 0, 0, 1 } }, { pos = { 1, 2, 3 }, rot = { 0, 0, math.sin(math.pi / 4), math.cos(math.pi / 4) } }, {}, 'x' } })
  h.eq(#p, 2) h.near(p[1].dy, 1) h.near(p[2].dx, -1, 1e-6) h.near(p[2].dy, 0, 1e-6)
  h.eq(#spots.parking(nil), 0)
end

-- a world: the ground's height, a wall at x = wall (rays stop there)
local function world(g, wall)
  be = { getSurfaceHeightBelow = function(_, p) local z = g(p.x, p.y) return z <= p.z and z or -1e20 end }
  castRayStatic = function(p, d, most)
    if wall and math.abs(d.x) > 1e-6 then
      local t = (wall - p.x) / d.x
      if t >= 0 and t < most then return t end
    end
    return most
  end
end

function T.aCarNeedsRoom()
  world(function() return 10 end)
  local z, ux, _, uz = spots.carFits(0, 0, 12, 0, 1)
  h.eq(z, 10) h.near(uz, 1) h.near(ux, 0)
  world(function(x) return 10 + 0.1 * x end)
  z, ux, _, uz = spots.carFits(0, 0, 12, 0, 1)
  assert(z and ux < -0.09 and uz > 0.99, 'on a gentle slope, leaning with it')
  world(function(x) return 10 + 0.4 * x end)
  h.eq(select(2, spots.carFits(0, 0, 12, 0, 1)), 'steep')
  world(function(x, y) return y > 1 and 10.7 or 10 end)
  assert(not spots.carFits(0, 0, 12, 0, 1), 'a step under it')
  world(function() return 10 end, 1.2)
  h.eq(select(2, spots.carFits(0, 0, 12, 0, 1)), 'wall') assert(spots.carFits(-1, 0, 12, 0, 1), 'a metre farther it has room')
  world(function() return 10 end)
  spots.water = function() return 10.6 end
  h.eq(select(2, spots.carFits(0, 0, 12, 0, 1)), 'wet')
  h.eq(spots.carFits(0, 0, 12, 0, 1, spots.WET), 10, 'in the shallows, if it is to drown')
  spots.water = nil
end

function T.onTheVergeNotTheRoad()
  world(function(x) return math.abs(x) < 4 and 10 or 9.6 end)
  local c = { id = 'v1', kind = 'roadside', x = 0, y = 0, z = 10, dx = 0, dy = 1, sx = 1, sy = 0, half = 4 }
  local p = spots.verge(c, function(x) return x - 4 end)
  assert(p and p.car and p.x > 5.5 and p.x < 7.6 and p.z == 9.6 and p.sees)
  assert(not spots.verge(c, function() return 0.5 end), 'another road there')
  world(function(x) return math.abs(x) < 4 and 10 or 5 end)
  assert(not spots.verge(c), 'far under the road')
  -- (as on Italy's coast: a road between rails, 5 km without a wreck)
  c.fork = 200
  p = spots.verge(c)
  assert(p and p.edge and p.x < 3.6 and p.x > 1.4 and p.z == 10, 'at its very edge then')
  assert(c.half + p.x - spots.CAR[2] >= spots.PASS, 'one can still drive by')
  c.fork = 10 assert(not spots.verge(c), 'by a junction it would be in the way') c.fork = 200
  c.half = 2 assert(not spots.verge(c), 'on a narrow road too') c.half = 4
  castRayStatic = function(_, d, most) return d.z > 0.9 and 6 or most end
  h.eq(select(2, spots.verge(c)), 'tunnel')
end

-- (found by reading, 24 December 2026: gone on with on another map, the places of the last one still counted)
function T.placesAreOfTheirLevel()
  local level = getCurrentLevelIdentifier
  world(function() return 10 end)
  map = { getMap = function() return { nodes = { a = { pos = vec3(0, 0, 10), radius = 4, links = { b = { drivability = 1 } } }, b = { pos = vec3(700, 0, 10), radius = 4, links = {} } } } end, findClosestRoad = function() return nil end }
  scenetree = { findClassObjects = function() return {} end, findObject = function() end, findObjectById = function() end }
  h.eq(spots.done(), false)
  while not spots.work(50) do end
  h.eq(spots.done(), true) assert(#spots.near(vec3(300, 0, 10), 500) > 3)
  getCurrentLevelIdentifier = function() return 'another' end
  h.eq(spots.done(), false, 'nothing is known here yet') h.eq(#spots.near(vec3(300, 0, 10), 500), 0)
  getCurrentLevelIdentifier = level
  spots.forget()
end

return T
