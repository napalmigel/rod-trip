-- floors.lua: how big a boot really is, followed over the car's own triangles from where career's boxes stand: a made-up saloon's, a pickup's bed, a van's.
require('stubs')
local h = require('helpers')
local floors = require('beamngFishing/floors')
local T = {}

-- a flat piece, x0..x1 by y0..y1, its height at the four corners (one number: level)
local function sheet(list, part, x0, x1, y0, y1, a, b, c, d)
  b, c, d = b or a, c or a, d or a
  list[#list + 1] = { x0, y0, a, x1, y0, b, x1, y1, c, part }
  list[#list + 1] = { x0, y0, a, x1, y1, c, x0, y1, d, part }
end
-- an upright one from (x0, y0) to (x1, y1)
local function wall(list, part, x0, y0, x1, y1, z0, z1)
  list[#list + 1] = { x0, y0, z0, x1, y1, z0, x1, y1, z1, part }
  list[#list + 1] = { x0, y0, z0, x1, y1, z1, x0, y0, z1, part }
end

-- a boot 1.4 m wide from y 1.2 to 2.2, its floor at 0.5, wheel arches in its front corners, a lid over it, a bumper behind it at the same height
local function saloon(lid)
  local t = {}
  sheet(t, 'car_body', -0.45, 0.45, 1.2, 2.2, 0.5)
  for _, s in ipairs({ -1, 1 }) do
    sheet(t, 'car_body', s * 0.45, s * 0.7, 1.6, 2.2, 0.5)
    sheet(t, 'car_body', s * 0.45, s * 0.7, 1.2, 1.6, 0.8)
    wall(t, 'car_body', s * 0.45, 1.2, s * 0.45, 1.6, 0.5, 0.8)
    wall(t, 'car_body', s * 0.45, 1.6, s * 0.7, 1.6, 0.5, 0.8)
    wall(t, 'car_body', s * 0.7, 1.2, s * 0.7, 2.2, 0.5, 0.95)
  end
  wall(t, 'car_body', -0.7, 1.2, 0.7, 1.2, 0.5, 0.95)
  wall(t, 'car_body', -0.7, 2.2, 0.7, 2.2, 0.5, 0.95)
  sheet(t, 'car_bumper_R', -0.7, 0.7, 2.2, 2.4, 0.5)
  sheet(t, 'car_body', -0.7, 0.7, 0.2, 1.2, 0.5)       -- (the cabin before it)
  sheet(t, 'car_body', -0.7, 0.7, 0.2, 1.22, 1.2)
  if lid ~= false then sheet(t, 'car_trunk', -0.7, 0.7, 1.28, 2.2, 0.95) end      -- (a seam before the lid)
  sheet(t, '', -0.9, -0.5, 1.2, 1.7, 0.6)              -- (a wheel: no part's name)
  sheet(t, 'occupant_generic', -0.3, 0.3, 1.5, 1.7, 0.7)
  return t
end
local BOX = { { floor = 0.52, top = 1.0, rects = { { -0.3, 0.3, 1.5, 2.0 } } } }

local function at(z, x, y)
  local g = z.grid
  local i, j = math.floor((x - g.x0) / floors.CELL) + 1, math.floor((y - g.y0) / floors.CELL) + 1
  return g.h[i] and g.h[i][j], g.top[i] and g.top[i][j]
end

function T.asBigAsItIs()
  local z = floors.measure(BOX, saloon())
  h.near(z.area, 1.4 * 1.0 - 2 * 0.25 * 0.4, 0.12, 'all of it but the arches') h.near(z.floor, 0.5, 1e-6) h.near(z.low, 0.5, 1e-6)
  h.near((at(z, 0.6, 1.9)), 0.5, 1e-6, 'beside the boxes, behind the arch') h.eq((at(z, 0.6, 1.4)), nil, 'the arch') h.eq((at(z, 0, 2.3)), nil, 'the bumper') h.eq((at(z, 0, 1.0)), nil, 'the cabin')
  h.near(select(2, at(z, 0, 1.8)), 0.95 - floors.UNDER_M, 1e-6, 'up to the lid') h.near((at(z, 0, 1.24)), 0.5, 1e-6, 'under the seam, too')
  assert(#z.rects >= 2 and #z.rects <= floors.RECTS)
  local big = z.rects[1]
  assert((big[2] - big[1]) * (big[4] - big[3]) > 0.75, 'the broadest first')
end

-- A floor that rises slowly is one floor, a sill isn't; the lid coming down to the rear, there's less room there.
function T.slopesAndSills()
  local t = {}
  sheet(t, 'car_body', -0.6, 0.6, 1.2, 1.9, 0.5) sheet(t, 'car_body', -0.6, 0.6, 1.9, 2.2, 0.5, 0.5, 0.6, 0.6) sheet(t, 'car_body', -0.6, 0.6, 2.2, 2.5, 0.75)
  sheet(t, 'car_trunk', -0.6, 0.6, 1.2, 2.5, 1.1, 1.1, 0.9, 0.9)
  local z = floors.measure({ { floor = 0.5, top = 1.0, rects = { { -0.3, 0.3, 1.3, 1.8 } } } }, t)
  local f, top = at(z, 0, 2.12)
  assert(f > 0.56 and f < 0.6, f) h.eq((at(z, 0, 2.3)), nil, 'over the sill') h.near(z.low, 0.5, 1e-6)
  assert(top < select(2, at(z, 0, 1.4)), 'the lid is lower there')
end

function T.aBedAndAVan()
  local t = {}
  sheet(t, 'truck_bed', -0.8, 0.8, 0.6, 2.4, 0.75)
  for _, s in ipairs({ -0.8, 0.8 }) do wall(t, 'truck_bed', s, 0.6, s, 2.4, 0.75, 1.2) end
  wall(t, 'truck_bed', -0.8, 0.6, 0.8, 0.6, 0.75, 1.2) wall(t, 'truck_tailgate', -0.8, 2.4, 0.8, 2.4, 0.75, 1.2)
  sheet(t, 'truck_bumper_R', -0.8, 0.8, 2.4, 2.6, 0.76)
  local box = { { floor = 0.77, top = 1.9, rects = { { -0.45, 0.45, 0.7, 2.2 } } } }
  local z = floors.measure(box, t, true)
  h.near(z.area, 1.6 * 1.8, 0.1, 'from side to side, up to the tailgate') h.eq(z.bed, true) h.near(z.top, 1.9, 1e-6, 'nothing over it')
  -- a van's floor goes on to the pedals: to the seats and no farther
  local v = {}
  sheet(v, 'van_body', -0.8, 0.8, -1, 3, 0.7) sheet(v, 'van_body', -0.9, 0.9, -1, 3, 2.2)
  for _, s in ipairs({ -0.8, 0.8 }) do wall(v, 'van_body', s, -1, s, 3, 0.7, 2.2) end
  z = floors.measure({ { floor = 0.7, top = 1.9, rects = { { -0.5, 0.5, 0.6, 2.2 } } } }, v, true, 0)
  h.near(z.grid.y0, 0, 0.051)
end

-- With the lid up there's the sky over it, and a shelf that's really there is still a roof; an engine that's too high for the shut lid goes in, a door that's too broad to lie
-- stands on its edge.
function T.withTheLidUp()
  local places = require('beamngFishing/places')
  local t = saloon()
  sheet(t, 'car_shelf', -0.7, 0.7, 1.2, 1.4, 0.75)
  local z = floors.measure(BOX, t)
  local up = {}
  for _, q in ipairs(t) do if q[10] ~= 'car_trunk' then up[#up + 1] = q end end
  local top, high = floors.sky(z.grid, up)
  local i, j = math.floor((0 - z.grid.x0) / floors.CELL) + 1, math.floor((1.9 - z.grid.y0) / floors.CELL) + 1
  h.near(top[i][j], 0.5 + floors.SKY_M, 1e-6) h.near(high, 0.5 + floors.SKY_M, 1e-6)
  j = math.floor((1.3 - z.grid.y0) / floors.CELL) + 1
  h.near(top[i][j], 0.75 - floors.UNDER_M, 1e-6, 'under the shelf')
  local open = { floor = z.floor, low = z.low, top = high, bed = false, rects = z.rects, area = z.area, sky = 'boot', grid = { x0 = z.grid.x0, y0 = z.grid.y0, nx = z.grid.nx, ny = z.grid.ny, h = z.grid.h, top = top } }
  local shut, lidUp = places.comps({ z }), places.comps({ open })
  local function part(unit, a, b, c) return { kind = 'gear', rec = { kind = 'camp', id = 'part', unit = unit, half = { a / 2, b / 2, c / 2 } } } end
  local v8 = part('engine', 0.7, 0.72, 0.68)
  h.eq(places.spot(nil, shut, v8), nil) h.eq(places.tooBig(shut[1], v8), 'high') h.eq(places.tooBig(lidUp[1], v8), nil)
  local at = places.spot(nil, lidUp, v8)
  h.near(at.z, 0.5, 1e-6) h.near(at.h, 0.68, 1e-6, 'its lowest way')
  local door = part('door_FL', 0.15, 1.3, 1.05)
  at = places.spot(nil, lidUp, door)
  assert(at, 'the door') h.near(math.min(at.w, at.l), 0.15, 0.01) h.near(at.h, 1.05, 0.01, 'on its edge, the lower way') h.eq(at.yaw, 0)
  local _, y, up_ = places.pose(places.look(door), at)
  h.near(math.abs(up_[3]) + math.abs(y[3]), 1, 1e-6, 'one of its axes is up')
  h.eq(places.spot(nil, lidUp, part('bonnet', 1.6, 1.4, 1.2)), nil, 'there is a limit')
  -- gone on with, its lid shut, nothing known of a lid yet: it's in there all the same, where it stood
  local car = { things = { v8 } }
  places.arrange(car, { z, boxes = BOX })
  assert(type(v8.at) == 'table' and v8.at.h > 0.6) h.eq(v8.slot.c, 'boot') h.eq(places.arrange(car, { z, boxes = BOX }), false)
end

-- What's too big for the boot lies over its edge, the lid up over it: on the metal round it, its middle still over the car, nothing of it in the car's own metal; and there's room under it.
function T.overTheEdge()
  local places = require('beamngFishing/places')
  local t, up = saloon(), {}
  for _, q in ipairs(t) do if q[10] ~= 'car_trunk' then up[#up + 1] = q end end
  local z = floors.measure(BOX, t)
  local rim = floors.rim(z.grid, up)
  local function high(x, y) local c = rim.h[math.floor((x - rim.x0) / floors.CELL) + 1] return c and c[math.floor((y - rim.y0) / floors.CELL) + 1] end
  h.near(high(0.7, 1.9), 0.95, 1e-6, 'its side') h.near(high(0, 2.21), 0.95, 1e-6, 'its rear end') h.near(high(0, 1.9), 0.5, 1e-6, 'its floor') h.eq(high(0, 3.2), nil, 'the road')
  local top, most = floors.sky(z.grid, up)
  local open = { floor = z.floor, low = z.low, top = most, bed = false, rects = z.rects, area = z.area, sky = 'boot', rim = rim,
    grid = { x0 = z.grid.x0, y0 = z.grid.y0, nx = z.grid.nx, ny = z.grid.ny, h = z.grid.h, top = top } }
  local comps = places.comps({ open })
  local function part(unit, a, b, c) return { kind = 'gear', rec = { kind = 'camp', id = 'part', unit = unit, big = true, half = { a / 2, b / 2, c / 2 } } } end
  local bonnet, axle = part('bonnet', 1.6, 1.45, 0.2), part('susp_R', 1.78, 0.47, 0.3)
  local at, c = places.spot(nil, comps, bonnet)
  h.eq(at.over, true) h.eq(c.id, 'boot') h.near(at.z, 0.95, 0.01, 'on the edge') assert(at.y > 1.7 and at.y < 2.2 + places.OVER_OUT, at.y) assert(at.y - at.l / 2 > 1.2, 'not in the cabin')
  h.near(places.spot(nil, comps, axle).z, 0.95, 0.01)
  h.eq(places.spot(nil, places.comps({ z }), bonnet), nil, 'the lid shut: no') h.eq(places.spot(nil, comps, part('bonnet', 1.6, 3.4, 0.2)), nil, 'its middle would be behind the car')
  -- an axle on the bonnet; an engine under both, if it goes under
  bonnet.at, bonnet.slot = at, { c = 'boot' }
  local car = { things = { bonnet } }
  local on = places.spot(car, comps, axle)
  h.eq(on.over, true) assert(on.z >= at.z + at.h - 1e-6, 'on it, not in it')
  local low = places.spot(car, comps, part('gearbox', 0.5, 0.5, 0.35))
  h.near(low.z, 0.5, 1e-6, 'under it') h.eq(low.over, nil)
  h.eq(places.spot(car, comps, part('engine', 0.7, 0.7, 0.68)), nil, 'neither through it nor balanced on it')
  -- it stays there, the lid shut again or not
  h.eq(places.arrange(car, { open, boxes = BOX }), true) h.eq(bonnet.at, at) places.stir(car) places.arrange(car, { z, boxes = BOX }) h.eq(bonnet.at, at) h.eq(bonnet.slot.c, 'boot')
end

-- What it can't tell it leaves to the boxes: no floor there at all, less than they stand on.
function T.notTold()
  h.eq(floors.measure(BOX, {}), nil) h.eq(floors.measure({}, saloon()), nil) h.eq(floors.measure(BOX, saloon(false)), nil, 'no lid')
  h.near(floors.measure(BOX, saloon(false), true).area, floors.measure(BOX, saloon()).area, 0.3, 'its lid gone, nothing asked for over it')
  local t = {}
  sheet(t, 'car_body', -0.06, 0.06, 1.2, 2.2, 0.5) sheet(t, 'car_trunk', -0.7, 0.7, 1.2, 2.2, 0.95)
  h.eq(floors.measure(BOX, t), nil)
end

-- In a car: its things lie on it, step by step as high as it is there; a box carries over a hollow; the car's name for itself is still career's, lid or no lid.
function T.inTheCar()
  local places = require('beamngFishing/places')
  local z = floors.measure(BOX, saloon())
  local zones = { z, boxes = BOX }
  local comps = places.comps(zones)
  h.eq(#comps, 1) h.eq(comps[1].name, 'Trunk') h.eq(comps, places.comps(zones), 'the same, asked again')
  h.eq(places.sig(zones), places.sig(BOX))
  local car, n = { things = {} }, 0
  for i = 1, 30 do
    local t = { kind = 'gear', rec = { kind = 'camp', id = 'jerrycan', key = i } }
    local spot, c = places.spot(car, comps, t)
    if not spot then break end
    t.at, t.slot, n = spot, { c = c.id }, n + 1
    car.things[n] = t
    assert(spot.z >= 0.5 - 1e-6 and spot.z + spot.h <= 0.95 + 1e-6, spot.z)
  end
  local few, m = { things = {} }, 0
  for i = 1, 30 do
    local t = { kind = 'gear', rec = { kind = 'camp', id = 'jerrycan', key = i } }
    local spot, c = places.spot(few, places.comps(BOX), t)
    if not spot then break end
    t.at, t.slot, m = spot, { c = c.id }, m + 1
    few.things[m] = t
  end
  assert(n > 1.8 * m, n .. ' cans where there were ' .. m)
  -- hollow in its middle, 6 cm
  local t = {}
  sheet(t, 'car_body', -0.6, 0, 1.2, 2.2, 0.56, 0.5, 0.5, 0.56) sheet(t, 'car_body', 0, 0.6, 1.2, 2.2, 0.5, 0.56, 0.56, 0.5) sheet(t, 'car_trunk', -0.6, 0.6, 1.2, 2.2, 1.1)
  z = floors.measure({ { floor = 0.52, top = 1.0, rects = { { -0.3, 0.3, 1.5, 2.0 } } } }, t)
  local spot = places.spot(nil, places.comps({ z }), { kind = 'cooler' })
  assert(spot and spot.z > 0.5 and spot.z < 0.56, 'a cool box across it')
end

return T
