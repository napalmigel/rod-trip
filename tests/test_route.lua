-- trip/route.lua: a trip's road over a map's places: distances by road, the stops in a sensible order.
require('stubs')
local h = require('helpers')
local route = require('beamngFishing/trip/route')
local T = {}

-- a road 0 .. 10 km along x with a node every 500 m, and a rough short cut from km 0 to km 9
local function map()
  local nodes = {}
  for i = 0, 20 do nodes['n' .. i] = { pos = vec3(i * 500, 0, 0), radius = 4, links = {} } end
  for i = 0, 19 do nodes['n' .. i].links['n' .. (i + 1)] = { drivability = 1 } end
  nodes.n0.links.r1 = { drivability = 0.1 }
  nodes.r1 = { pos = vec3(4500, 2000, 0), radius = 2, links = { n18 = { drivability = 0.1 } } }
  nodes.alone = { pos = vec3(0, 9000, 0), radius = 2, links = {} }
  return nodes
end
local function place(name, x, y, q) return { name = name, pos = vec3(x, y or 20, 0), q = q or { 0, 0, 0, 1 } } end
local function half() return 0.5 end

function T.byRoadNotAsTheCrowFlies()
  local g = route.graph(map())
  local len = route.from(g, 'n0')
  h.near(len.n10, 5000, 1e-6) h.near(len.n20, 10000, 1e-6)
  h.near(len.n18, 9000, 1e-6, 'the rough short cut is not taken')
  h.eq(len.alone, nil)
  local back = route.from(g, 'n20')
  h.near(back.n0, 10000, 1e-6, 'both ways, whichever way the link goes')
end

function T.placesOnARoad()
  local nodes = map()
  local g = route.graph(nodes)
  local p = route.places(nodes, g, { place('A', 0), place('A', 3000), place('too near A', 100), place('in the hills', 3000, 900), place('B', 6000) })
  h.eq(#p, 2) h.eq(p[1].node, 'n0') h.eq(p[2].name, 'B') assert(p[2].q, 'where a car stands goes along')
end

function T.aMapWithoutNames()
  local nodes = map()
  for i = 0, 20, 5 do nodes['up' .. i] = { pos = vec3(i * 500, 700, 0), radius = 3, links = { ['n' .. i] = { drivability = 1 } } } end
  local g = route.graph(nodes)
  local spots = { { id = 'a', kind = 'yard', x = 2000, y = 30, z = 0, dx = 1, dy = 0, car = true, road = 25 }, { id = 'b', kind = 'yard', x = 2100, y = 30, z = 0, dx = 1, dy = 0, car = true },
    { id = 'c', kind = 'barn', x = 9000, y = 25, z = 0, dx = 0, dy = 1, car = true }, { id = 'd', kind = 'barn', x = 6000, y = 25, z = 0, dx = 0, dy = 1, car = true, inside = true },
    { id = 'e', kind = 'water', x = 0, y = -20, z = 0, dx = 0, dy = 1, car = true }, { id = 'f', kind = 'end', x = 4500, y = 5000, z = 0, dx = 0, dy = 1, car = true } }
  local more = route.more(nodes, g, { place('Town', 5000) }, spots)
  local by = {}
  for _, p in ipairs(more) do assert(not by[p.name], 'a name once: ' .. p.name) by[p.name] = p assert((p.pos - vec3(5000, 20, 0)):length() > 600, p.name) end
  assert(by['The western yard'] and by['The eastern barn'] and by['The western shore'], 'by kind and side')
  assert(by['The western shore'].wet and by['The western yard'].dir) h.eq(by['The western shore'].dir, nil, 'no car is put in the shallows') h.eq(by['The western shore'].pos.y, 0, 'the stop is on the road') h.eq(by['The eastern barn'].plain, true)
  for name in pairs(by) do assert(not name:find('track'), 'nowhere near a road: ' .. name) end
  -- a road over them alone, and named ones first where there's a choice
  local p = route.places(nodes, g, more)
  local t = route.plan(p, 3, require('beamngFishing/trip/career').dice(4), g)
  assert(#t.stops >= 2)
  h.eq(route.side(0, 100, 0, 0, 1000), 'old') h.eq(route.side(0, 900, 0, 0, 1000), 'northern') h.eq(route.side(-900, -900, 0, 0, 1000), 'south-western')
end

function T.aTrip()
  local nodes = map()
  local g = route.graph(nodes)
  local p = route.places(nodes, g, { place('A', 0), place('B', 2500), place('C', 5000), place('D', 7500), place('E', 10000) })
  for seed = 1, 40 do
    local r = require('beamngFishing/trip/career').dice(seed)
    local t = route.plan(p, 3, r, g)
    h.eq(#t.stops, 3)
    local seen, sum = { [t.start.name] = true }, 0
    for _, s in ipairs(t.stops) do
      assert(not seen[s.name], 'no place twice') seen[s.name] = true
      assert(s.m >= 2400, 'no leg of nothing') sum = sum + s.m
    end
    h.near(sum, t.m, 1e-6)
    assert((t.stops[3].pos - t.start.pos):length() > 2400, 'it ends somewhere else')
  end
  p[2].wet = true
  local ends = 0
  for seed = 1, 40 do
    local t = route.plan(p, 3, require('beamngFishing/trip/career').dice(seed), g)
    if t.start.name ~= 'B' and t.stops[3].name == 'B' then ends = ends + 1 end
    if t.start.name == 'B' then ends = ends + 1 end
  end
  assert(ends >= 32, 'it ends by the water: ' .. ends .. ' of 40')
  -- right at the water is better than near it, whichever of the two is named by the map
  p[2].wet, p[3].wet, p[3].shore, p[3].plain = true, true, true, true
  ends = 0
  for seed = 1, 40 do
    local t = route.plan(p, 3, require('beamngFishing/trip/career').dice(seed), g)
    if t.start.name == 'C' or t.stops[3].name == 'C' then ends = ends + 1 end
  end
  assert(ends >= 36, 'it ends at the shore: ' .. ends .. ' of 40')
  for seed = 1, 40 do
    local t = route.plan(p, 3, require('beamngFishing/trip/career').dice(seed), g, vec3(0, 0, 0), { C = true })
    assert(t.stops[3].name ~= 'C', 'not where the one before ended')
  end
  p[3].wet, p[3].shore, p[3].plain = nil, nil, nil
  h.eq(#route.plan(p, 9, half, g).stops, 4, 'no more legs than places')
  h.eq(route.plan({ p[1] }, 3, half, g), nil)
  h.eq(route.plan(p, 2, half, g, vec3(7400, 0, 0)).start.name, 'D', 'on from where you are')
end

return T
