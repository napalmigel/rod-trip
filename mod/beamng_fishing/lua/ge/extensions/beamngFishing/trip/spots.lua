-- Where in the world something can stand or lie (docs/trip/design.md §6): M.near(pos, radius) gives places, each looked at before it is given: flat enough,
-- on the ground, clear of walls, not in the water, not on a road. A place:
--   { id, kind, x, y, z, dx, dy (the way it faces, unit), ux, uy, uz (the ground's up), car = true (room for a car; else for a thing only), inside = true
--     (under a roof), site (its building's or its cell's id), road (m to the road's edge), sees = true (seen from the road), main = true (a proper road's),
--     edge = true (no verge there: at the road's very edge, by the kerb, against the rail), depth (m of water: drowned) }
-- kind: 'roadside' (the verge), 'end' (where a track ends), 'lot' (a parking place), 'station' (fuel), 'yard' (dealers, repair shops, junk), 'barn' (sheds, hangars,
-- warehouses, mines), 'camp', 'water' (the shallows by a bank).
-- They come from a provider: the level itself here (the road graph, its buildings by their models' names, its parking places); BeamNG.Earth's is spots_earth.lua's.
-- The pure part (tests/test_trip_spots.lua) says where to look and what a building is; the looking takes rays, a few hundred a place at most, and is
-- done bit by bit (M.work(ms)).
local bit = require('bit')
local M = {}

M.STEP = 70               -- m of road for one candidate on its verge (each stretch has its own by its hash)
M.CELL = 320              -- m: a cell of the country: its verges are one site
M.VERGE = { 1.7, 3.4 }    -- m from the road's edge to the car's middle, nearest and farthest tried
M.EDGE = { 0.3, -0.35, -1, -1.5 }     -- m from the road's edge to the car's middle, where there's no verge a car could stand on (rails, walls, kerbs): the first that's free
M.PASS = 3.5              -- m of road that must be left beside it
M.FORK = 24               -- m from a junction: no nearer
M.DRIVABLE = 0.15         -- roads rougher than this aren't looked at
M.CAR = { 2.45, 1.05 }    -- m: half a car's length and width, with a little room
M.SLOPE = 0.17            -- m a metre: the steepest ground a car is left on (10 degrees)
M.UNEVEN = 0.28           -- m the ground may differ under a car from a plane
M.DROP = 2.2              -- m it may lie under the road, or over it (less: DROP / 2)
M.CLEAR = 0.45            -- m of air round a car's sides
M.TUNNEL = 14             -- m of air over a road: less, and it's a tunnel or a bridge over it
M.NOOK_STEP = 1.7         -- m between the points asked in and round a building
M.NOOK_MAX = 220          -- points at most a building is asked at
M.WALL = { 0.22, 0.85 }   -- m from a thing to the wall it's put by
M.MERGE = 55              -- m: buildings nearer than this are one site
M.STAND_OUT = { 2.2, 6, 11 }   -- m from a building's walls a car is tried
M.WET = { 0.35, 0.95 }    -- m of water a drowned car stands in

-- What a building is by its model's file name (lower case), the first that fits; false: nothing of ours.
M.NAMES = { { 'sign', false }, { 'billboard', false }, { 'flag', false }, { 'tinsel', false }, { 'fenc', false }, { 'wire', false }, { 'pole', false },
  { 'covered_car', false }, { 'road', false }, { 'bridge', false }, { 'tunnel', false }, { 'backdrop', false }, { 'rock', false }, { 'boulder', false }, { 'light', false },
  { 'clutter', false }, { 'barrier', false }, { 'lamp', false }, { 'campfire', false }, { 'camping', false }, { 'pallet', false }, { 'debri', false }, { 'pile', false }, { 'box', false }, { 'drum', false }, { 'awning', false }, { 'overhead', false }, { 'toolbox', false },
  { 'gas_?station', 'station' }, { 'fuel_?station', 'station' }, { 'gasstation', 'station' }, { 'petrol', 'station' }, { 'filling', 'station' }, { 'service_?station', 'station' },
  { 'dealer', 'yard' }, { 'auto_?repair', 'yard' }, { 'garage', 'yard' }, { 'mechanic', 'yard' }, { 'scrap', 'yard' }, { 'junk', 'yard' }, { 'workshop', 'yard' },
  { 'car_?shop', 'yard' }, { 'con_site', 'yard' }, { 'tyre', 'yard' }, { 'tire_?shop', 'yard' },
  { 'barn', 'barn' }, { 'shed', 'barn' }, { 'hangar', 'barn' }, { 'warehouse', 'barn' }, { 'mill', 'barn' }, { 'old_mine', 'barn' }, { 'cabin', 'barn' }, { 'farm', 'barn' }, { 'hut', 'barn' },
  { 'shack', 'barn' }, { 'silo', 'barn' }, { 'stable', 'barn' }, { 'storage', 'barn' }, { 'depot', 'barn' }, { 'lean_?to', 'barn' }, { 'container', 'barn' }, { 'factory', 'barn' },
  { 'camp', 'camp' }, { 'caravan', 'camp' }, { 'tent', 'camp' }, { 'bbq_roof', 'camp' }, { 'picnic', 'camp' }, { 'ranger', 'camp' }, { 'tourist', 'camp' } }
M.RANK = { station = 1, yard = 2, barn = 3, camp = 4 }      -- (which of several buildings names a site)
M.SMALL = 2.0             -- m: a model lower than this is no building

------------------------------------------------------------------------------------------
-- the rules (pure)

-- a * b, of which the lowest 32 bits are kept (a double holds no more than 53).
local function mul(a, b) return ((math.floor(a / 65536) * b % 65536) * 65536 + a % 65536 * b) % 4294967296 end
local function fold(h, n) return bit.bxor(h, bit.rshift(h, n)) % 4294967296 end

-- 0 .. 1 (not 1) by a seed and any text: the same always. (Folded over itself, not only multiplied: else two texts one letter apart, a car's model and
-- its year, are always the same way apart, and every pickup is of '92.)
function M.hash(seed, text)
  local h = mul(math.floor(tonumber(seed) or 0) % 4294967296, 2654435761)
  text = tostring(text)
  for i = 1, #text do h = mul(fold(bit.bxor(h, text:byte(i)) % 4294967296, 15), 16777619) end
  h = fold(mul(fold(h, 16), 2246822507), 13)
  h = fold(mul(h, 3266489909), 16)
  return math.floor(h / 256) / 16777216
end

-- A model's kind by its path ('/levels/utah/art/shapes/buildings/dealer_c.dae'), or nil.
function M.classify(path)
  path = tostring(path or ''):lower():gsub('\\', '/')
  if path:find('signs?/') then return nil end          -- (road signs: "ranger station", "camping")
  local name = (path:match('([^/]+)$') or ''):gsub('%.%w+$', '')
  for _, e in ipairs(M.NAMES) do if name:find(e[1]) then return e[2] or nil end end
  return nil
end

local function key(x, y) return string.format('%d,%d', math.floor(x / 4 + 0.5), math.floor(y / 4 + 0.5)) end
M.key = key

-- The cell a point is in.
function M.cellOf(x, y) return string.format('c%d,%d', math.floor(x / M.CELL), math.floor(y / M.CELL)) end

-- Points on the verges along a road graph (nodes: id -> { pos, radius, links = { [id] = { drivability } } }), not looked at yet: { id, kind = 'roadside' | 'end', x, y, z (the
-- road there), dx, dy (along the road), sx, sy (from the road to that side), half (m from its middle to its edge) }. A link stored on both of its nodes counts once.
function M.verges(nodes, only)
  local out, done, degree, last = {}, {}, {}, {}
  for a, n in pairs(nodes) do
    for b, d in pairs(n.links or {}) do
      local o = nodes[b]
      if o and n.pos and o.pos then
        local ka, kb = key(n.pos.x, n.pos.y), key(o.pos.x, o.pos.y)
        local x0, y0, x1, y1 = n, o, nil, nil
        if ka > kb then ka, kb, x0, y0 = kb, ka, o, n end
        local edge = ka .. '|' .. kb
        if not done[edge] and ka ~= kb then
          done[edge] = true
          degree[a], degree[b] = (degree[a] or 0) + 1, (degree[b] or 0) + 1
          last[a], last[b] = b, a
          local p, q = x0.pos, y0.pos
          local ex, ey, ez = q.x - p.x, q.y - p.y, q.z - p.z
          local len = math.sqrt(ex * ex + ey * ey)
          if len > 1 and (tonumber(d.drivability) or 1) >= M.DRIVABLE and (not only or only((p.x + q.x) / 2, (p.y + q.y) / 2)) then
            local n0 = math.floor(len / M.STEP + M.hash(7, edge))
            for i = 1, n0 do
              local t = (i - 1 + 0.15 + 0.7 * M.hash(i, edge)) / n0
              local side = M.hash(i + 100, edge) < 0.5 and 1 or -1
              local dx, dy = ex / len, ey / len
              local x, y = p.x + ex * t, p.y + ey * t
              out[#out + 1] = { id = 'v' .. key(x, y), kind = 'roadside', x = x, y = y, z = p.z + ez * t, dx = dx, dy = dy, sx = dy * side, sy = -dx * side,
                half = (x0.radius or 3) + ((y0.radius or 3) - (x0.radius or 3)) * t, ends = { { a, b }, { t * len, (1 - t) * len }, ka == key(n.pos.x, n.pos.y) },
                main = (tonumber(d.drivability) or 1) >= 0.9 or nil }
            end
          end
        end
      end
    end
  end
  -- (how far the next junction is)
  for _, c in ipairs(out) do
    local e, first = c.ends, c.ends[3]
    local da, db = e[2][first and 1 or 2], e[2][first and 2 or 1]
    c.fork = math.min((degree[e[1][1]] or 0) > 2 and da or 1e9, (degree[e[1][2]] or 0) > 2 and db or 1e9)
    c.ends = nil
  end
  -- where a track ends: a car left at the end of it, a little past
  for a, n in pairs(nodes) do
    if degree[a] == 1 and nodes[last[a]] and (not only or only(n.pos.x, n.pos.y)) then
      local o = nodes[last[a]].pos
      local dx, dy = n.pos.x - o.x, n.pos.y - o.y
      local l = math.sqrt(dx * dx + dy * dy)
      if l > 1 then
        dx, dy = dx / l, dy / l
        out[#out + 1] = { id = 'e' .. key(n.pos.x, n.pos.y), kind = 'end', x = n.pos.x, y = n.pos.y, z = n.pos.z, dx = dx, dy = dy, sx = dx, sy = dy, half = n.radius or 3 }
      end
    end
  end
  table.sort(out, function(p, q) return p.id < q.id end)
  return out
end

-- Buildings ({ kind, x0, y0, x1, y1, z0, z1 }: the world's box) gathered into sites: { id, kind, x, y, z, r, boxes }.
function M.sites(buildings)
  local list, sites = {}, {}
  for _, b in ipairs(buildings) do list[#list + 1] = b end
  table.sort(list, function(a, b)
    local ra, rb = M.RANK[a.kind] or 9, M.RANK[b.kind] or 9
    if ra ~= rb then return ra < rb end
    if a.x0 ~= b.x0 then return a.x0 < b.x0 end
    return a.y0 < b.y0
  end)
  for _, b in ipairs(list) do
    local x, y, home = (b.x0 + b.x1) / 2, (b.y0 + b.y1) / 2, nil
    for _, s in ipairs(sites) do
      for _, o in ipairs(s.boxes) do
        local gx, gy = math.max(o.x0 - b.x1, b.x0 - o.x1, 0), math.max(o.y0 - b.y1, b.y0 - o.y1, 0)
        if gx * gx + gy * gy < M.MERGE * M.MERGE * 0.25 or (x - s.x) ^ 2 + (y - s.y) ^ 2 < M.MERGE * M.MERGE then home = s break end
      end
      if home then break end
    end
    if home then home.boxes[#home.boxes + 1] = b
    else sites[#sites + 1] = { id = 's' .. key(x, y), kind = b.kind, x = x, y = y, z = b.z0, boxes = { b } } end
  end
  return sites
end

-- The points asked in and round a box (m out of it on each side): { x, y } ..., NOOK_MAX at most, every one within step.
function M.grid(b, step, out, most)
  local w, h = b.x1 - b.x0 + 2 * out, b.y1 - b.y0 + 2 * out
  step = math.max(step, math.sqrt(w * h / (most or M.NOOK_MAX)))
  local pts, nx, ny = {}, math.max(1, math.floor(w / step + 0.5)), math.max(1, math.floor(h / step + 0.5))
  for i = 0, nx - 1 do
    for k = 0, ny - 1 do pts[#pts + 1] = { x = b.x0 - out + (i + 0.5) * w / nx, y = b.y0 - out + (k + 0.5) * h / ny } end
  end
  return pts
end

-- The parking places in a level's *.sites.json (decoded): { x, y, z, dx, dy } ...
function M.parking(data)
  local out = {}
  for _, p in ipairs(type(data) == 'table' and type(data.parkingSpots) == 'table' and data.parkingSpots or {}) do
    local at, r = p.pos, p.rot
    if type(at) == 'table' and type(r) == 'table' and at[3] and r[4] then
      local x, y, z, w = r[1], r[2], r[3], r[4]
      out[#out + 1] = { x = at[1], y = at[2], z = at[3], dx = 2 * (x * y - w * z), dy = 1 - 2 * (x * x + z * z) }    -- (the box's own y axis, turned)
    end
  end
  return out
end

------------------------------------------------------------------------------------------
-- looking (the engine's rays and heights)

M.water = nil               -- fn(x, y) -> the surface's z there or nil (world.lua gives core.lua's)
M.tree = nil                -- fn(x, y, z, dx, dy) -> does a tree stand where the car would? (BeamNG.Earth's: a ray goes past a thin trunk, or through one that isn't solid yet)
M.house = nil               -- fn(x, y) -> is there a house that's drawn but has no walls yet? (BeamNG.Earth's: planet.lua)

local function ground(x, y, z)
  local g = be:getSurfaceHeightBelow(vec3(x, y, z))
  return g and g > -1e5 and g or nil
end
M.ground = ground

-- m to what's in the way from p along (dx, dy, dz), most at most.
local function ray(x, y, z, dx, dy, dz, most)
  local d = castRayStatic(vec3(x, y, z), vec3(dx, dy, dz), most)
  return d and d < most and d or most
end
M.ray = ray

local DIRS = {}
for i = 0, 7 do DIRS[i + 1] = { math.cos(i * math.pi / 4), math.sin(i * math.pi / 4) } end

-- Is there a car's room at x, y, the car along (dx, dy), its ground looked for from z down? z, ux, uy, uz (the ground's up), or nil and why.
-- wet: { least, most } m of water it may stand in (else none).
function M.carFits(x, y, z, dx, dy, wet)
  local L, W = M.CAR[1], M.CAR[2]
  local rx, ry = dy, -dx
  local c = ground(x, y, z)
  if not c then return nil, 'no ground' end
  if M.house and M.house(x, y) then return nil, 'house' end
  local f, b = ground(x + dx * L, y + dy * L, c + 1.6), ground(x - dx * L, y - dy * L, c + 1.6)
  local r, l = ground(x + rx * W, y + ry * W, c + 1), ground(x - rx * W, y - ry * W, c + 1)
  if not (f and b and r and l) then return nil, 'no ground' end
  local along, across = (f - b) / (2 * L), (r - l) / (2 * W)
  if math.abs(along) > M.SLOPE or math.abs(across) > M.SLOPE then return nil, 'steep' end
  if math.abs((f + b) / 2 - c) > M.UNEVEN or math.abs((r + l) / 2 - c) > M.UNEVEN then return nil, 'uneven' end
  for _, e in ipairs({ { 1, 1 }, { 1, -1 }, { -1, 1 }, { -1, -1 } }) do
    local g = ground(x + dx * L * e[1] + rx * W * e[2], y + dy * L * e[1] + ry * W * e[2], c + 1.8)
    if not g or math.abs(g - (c + along * L * e[1] + across * W * e[2])) > M.UNEVEN * 1.4 then return nil, 'uneven' end
  end
  local s = M.water and M.water(x, y)
  local depth = s and s - c or 0
  if wet then
    if depth < wet[1] or depth > wet[2] then return nil, 'dry' end
  elseif depth > 0.03 then return nil, 'wet' end
  -- the air round it: along its length and its width, at a wheel's height and a window's
  for _, h in ipairs({ 0.55, 1.15 }) do
    local zz = c + h
    if ray(x, y, zz, dx, dy, along, L + M.CLEAR) < L + M.CLEAR or ray(x, y, zz, -dx, -dy, -along, L + M.CLEAR) < L + M.CLEAR then return nil, 'wall' end
    for _, k in ipairs({ -0.75, 0, 0.75 }) do
      local px, py, pz = x + dx * L * k, y + dy * L * k, zz + along * L * k
      if ray(px, py, pz, rx, ry, across, W + M.CLEAR) < W + M.CLEAR or ray(px, py, pz, -rx, -ry, -across, W + M.CLEAR) < W + M.CLEAR then return nil, 'wall' end
    end
  end
  if ray(x, y, c + 0.4, 0, 0, 1, 2.2) < 2.2 then return nil, 'low' end
  if M.tree and M.tree(x, y, c, dx, dy) then return nil, 'tree' end
  -- (up: over the ground's two slopes)
  local ux, uy, uz = -(along * dx + across * rx), -(along * dy + across * ry), 1
  local n = math.sqrt(ux * ux + uy * uy + 1)
  return c, ux / n, uy / n, uz / n, depth
end

-- A verge's candidate (M.verges) looked at: a place, or nil and why. roadAt: fn(x, y, z) -> m from there to the nearest road's edge, or nil (none near).
function M.verge(c, roadAt)
  local road = ground(c.x, c.y, c.z + 2.5) or c.z
  if math.abs(road - c.z) > 3 then return nil, 'no road' end
  if ray(c.x, c.y, road + 1.5, 0, 0, 1, M.TUNNEL) < M.TUNNEL then return nil, 'tunnel' end
  local u = M.hash(3, c.id)
  for i = 0, 2 do
    local out = c.half + M.VERGE[1] + (M.VERGE[2] - M.VERGE[1]) * ((u + i * 0.41) % 1)
    if c.kind == 'end' then out = 1 + 3 * ((u + i * 0.41) % 1) end
    local x, y = c.x + c.sx * out, c.y + c.sy * out
    -- (parked along the road, not quite straight; at a track's end anyhow)
    local a = (M.hash(4 + i, c.id) - 0.5) * (c.kind == 'end' and 1.2 or 0.32)
    if M.hash(9, c.id) < 0.35 then a = a + math.pi end
    local dx, dy = c.dx * math.cos(a) - c.dy * math.sin(a), c.dx * math.sin(a) + c.dy * math.cos(a)
    local z, ux, uy, uz = M.carFits(x, y, road + M.DROP, dx, dy)
    if z and road - z < M.DROP and z - road < M.DROP / 2 then
      local far = roadAt and roadAt(x, y, z)
      -- (its ends too: by a junction the tail may be on the other road)
      local clear = c.kind == 'end' or not far or far > M.CAR[2] + 0.25
      for _, e in ipairs(clear and roadAt and c.kind ~= 'end' and { 1, -1 } or {}) do
        local f = roadAt(x + dx * M.CAR[1] * e, y + dy * M.CAR[1] * e, z)
        clear = clear and (not f or f > M.CAR[2] * 0.7)
      end
      if clear then
        -- (seen from the road: nothing between it and the eyes in a car)
        local ex, ey, ez = x - c.x, y - c.y, z + 0.9 - (road + 1.3)
        local l = math.sqrt(ex * ex + ey * ey + ez * ez)
        if ray(c.x, c.y, road + 1.3, ex / l, ey / l, ez / l, l) >= l - 0.1 then
          return { id = c.id, kind = c.kind, x = x, y = y, z = z, dx = dx, dy = dy, ux = ux, uy = uy, uz = uz, car = true, site = M.cellOf(c.x, c.y), road = far, sees = true, main = c.main }
        end
      end
    end
  end
  -- no verge there: at the road's very edge, along it, if there's room to drive by
  for _, off in ipairs(c.kind == 'roadside' and (c.fork or 0) > M.FORK and M.EDGE or {}) do
    local out = c.half + off
    if c.half + out - M.CAR[2] >= M.PASS then
      local a = (M.hash(5, c.id) - 0.5) * 0.08 + (M.hash(9, c.id) < 0.25 and math.pi or 0)
      local dx, dy = c.dx * math.cos(a) - c.dy * math.sin(a), c.dx * math.sin(a) + c.dy * math.cos(a)
      local x, y = c.x + c.sx * out, c.y + c.sy * out
      local z, ux, uy, uz = M.carFits(x, y, road + 1.2, dx, dy)
      if z and math.abs(z - road) < 0.7 then
        return { id = c.id, kind = c.kind, x = x, y = y, z = z, dx = dx, dy = dy, ux = ux, uy = uy, uz = uz, car = true, site = M.cellOf(c.x, c.y), road = off, sees = true, main = c.main, edge = true }
      end
    end
  end
  return nil, 'no room'
end

-- The shallows near a verge's candidate, where a car would have rolled in: a place in the water, nose down the bank, or nil.
function M.shallow(c)
  for _, sgn in ipairs({ 1, -1 }) do
    local wetAt
    for d = c.half + 4, c.half + 64, 6 do
      if M.water(c.x + c.sx * sgn * d, c.y + c.sy * sgn * d) then wetAt = d break end
    end
    for d = wetAt and wetAt - 4 or 1, wetAt and wetAt + 14 or 0, 2 do
      local x, y = c.x + c.sx * sgn * d, c.y + c.sy * sgn * d
      local s = M.water(x, y)
      local z, ux, uy, uz, depth
      if s then z, ux, uy, uz, depth = M.carFits(x, y, s + 1, c.sx * sgn, c.sy * sgn, M.WET) end
      if z then
        return { id = 'w' .. key(x, y), kind = 'water', x = x, y = y, z = z, dx = c.sx * sgn, dy = c.sy * sgn, ux = ux, uy = uy, uz = uz, car = true, site = 'w' .. M.cellOf(x, y), depth = depth, sees = true }
      end
    end
  end
end

-- The ground at x, y (looked for from z down) if a thing stands there without falling over: its height, or nil.
function M.level(x, y, z)
  local g = ground(x, y, z)
  if not g or (M.water and (M.water(x, y) or -1e9) > g) then return nil end
  for _, d in ipairs(DIRS) do
    local q = ground(x + d[1] * 0.3, y + d[2] * 0.3, g + 0.6)
    if not q or math.abs(q - g) > 0.1 then return nil end
  end
  return ray(x, y, g + 0.05, 0, 0, 1, 0.8) >= 0.8 and g or nil
end

-- One point in or round a building: a nook for a thing (by a wall, room round it, not shut in), or nil. b: the box, base: the ground's height there.
function M.nook(x, y, b, base)
  local g = ground(x, y, base + 1.3)
  if not g or math.abs(g - base) > 0.9 then return nil end
  if M.water and (M.water(x, y) or -1e9) > g then return nil end
  local near, nx, ny, free = nil, 0, 0, 0
  for _, d in ipairs(DIRS) do
    local r = ray(x, y, g + 0.35, d[1], d[2], 0, 6)
    if r < M.WALL[1] then return nil end
    if not near or r < near then near, nx, ny = r, d[1], d[2] end
    if r > 1.4 then free = free + 1 end
  end
  if near > M.WALL[2] or free < 3 then return nil end
  -- (the ground is level enough there, and it isn't a table's top or a step's edge)
  for _, d in ipairs({ { 0.2, 0 }, { -0.2, 0 }, { 0, 0.2 }, { 0, -0.2 } }) do
    local q = ground(x + d[1], y + d[2], g + 0.5)
    if not q or math.abs(q - g) > 0.1 then return nil end
  end
  -- not shut in: from the eyes there, some way leads out of the building's box
  local out = false
  for i = 0, 15 do
    local a = i * math.pi / 8
    local dx, dy = math.cos(a), math.sin(a)
    local tx = dx > 0 and (b.x1 + 1.5 - x) / dx or dx < 0 and (b.x0 - 1.5 - x) / dx or 1e9
    local ty = dy > 0 and (b.y1 + 1.5 - y) / dy or dy < 0 and (b.y0 - 1.5 - y) / dy or 1e9
    local t = math.max(0.5, math.min(tx, ty, 60))
    if ray(x, y, g + 1.3, dx, dy, 0, t) >= t then out = true break end
  end
  if not out then return nil end
  local up = ray(x, y, g + 0.5, 0, 0, 1, 12)
  if up < 1.0 then return nil end
  return { x = x, y = y, z = g, dx = -nx, dy = -ny, inside = up < 12 or nil, wall = near }
end

------------------------------------------------------------------------------------------
-- the level's own provider: everything it has is gathered at once, looked at bit by bit

local lev = nil             -- { key, verges, sites, queue, at, places = { cell -> { place ... } }, all, why }

local function levelBuildings()
  local out = {}
  for _, id in ipairs(scenetree.findClassObjects('TSStatic') or {}) do
    local o = scenetree.findObject(id)
    local shape = o and (o.shapeName or (o.getField and o:getField('shapeName', '')))
    local kind = shape and M.classify(shape)
    if kind then
      local ok, box = pcall(function() return o:getWorldBox() end)
      if ok and box then
        local a, b = box.minExtents, box.maxExtents
        if b.z - a.z > M.SMALL and b.x - a.x < 200 and b.y - a.y < 200 then
          out[#out + 1] = { kind = kind, shape = tostring(shape):match('([^/]+)$'), x0 = a.x, y0 = a.y, z0 = a.z, x1 = b.x, y1 = b.y, z1 = b.z }
        end
      end
    end
  end
  return out
end

-- The fuel stations the level names (its facilities): their pumps' middle.
local function levelStations()
  local out = {}
  local f, g = rawget(_G, 'freeroam_facilities'), rawget(_G, 'freeroam_gasStations')
  if not (f and f.getFacilities and g and g.gasStationCenterRadius) then return out end
  local ok, all = pcall(f.getFacilities, getCurrentLevelIdentifier())
  for _, s in ipairs(ok and type(all) == 'table' and all.gasStations or {}) do
    local good, c = pcall(g.gasStationCenterRadius, s)
    if good and c and c.x == c.x then out[#out + 1] = { kind = 'station', shape = 'pumps', x0 = c.x - 5, y0 = c.y - 5, z0 = c.z - 2, x1 = c.x + 5, y1 = c.y + 5, z1 = c.z + 3, pumps = true } end
  end
  return out
end

local function levelParking()
  local out = {}
  if not (rawget(_G, 'FS') and jsonReadFile) then return out end
  for _, f in ipairs(FS:findFiles('/levels/' .. getCurrentLevelIdentifier() .. '/', '*.sites.json', 1, true, false) or {}) do
    local ok, d = pcall(jsonReadFile, f)
    if ok then for _, p in ipairs(M.parking(d)) do out[#out + 1] = p end end
  end
  return out
end

-- m from x, y to the nearest road's edge (its nodes' heights within 6 m of z), or nil: none within 60 m.
function M.roadAt(x, y, z)
  if not (map and map.findClosestRoad) then return nil end
  local a, b, d = map.findClosestRoad(vec3(x, y, z), 60)
  if not a then return nil end
  local n = map.getMap().nodes
  local p, q = n[a], n[b]
  local ex, ey = q.pos.x - p.pos.x, q.pos.y - p.pos.y
  local t = math.max(0, math.min(1, ((x - p.pos.x) * ex + (y - p.pos.y) * ey) / math.max(1e-6, ex * ex + ey * ey)))
  local cx, cy = p.pos.x + ex * t, p.pos.y + ey * t
  return math.sqrt((x - cx) ^ 2 + (y - cy) ^ 2) - (p.radius + (q.radius - p.radius) * t), d
end

local function put(p)
  local c = M.cellOf(p.x, p.y)
  lev.places[c] = lev.places[c] or {}
  table.insert(lev.places[c], p)
  lev.all[#lev.all + 1] = p
end

local function why(w) if lev then lev.why[w or '?'] = (lev.why[w or '?'] or 0) + 1 end end

local siteSteps

-- What has to be looked at, as a list of small steps (each a function; it may return more of them).
local function steps()
  local list = {}
  for _, c in ipairs(lev.verges) do
    list[#list + 1] = function()
      local p, no = M.verge(c, M.roadAt)
      if p then put(p) else why(no) end
    end
  end
  for i, p in ipairs(lev.parking) do
    list[#list + 1] = function()
      local z, ux, uy, uz = M.carFits(p.x, p.y, p.z + 1.5, p.dx, p.dy)
      if not z then why(ux) return end
      put({ id = 'p' .. key(p.x, p.y), kind = 'lot', x = p.x, y = p.y, z = z, dx = p.dx, dy = p.dy, ux = ux, uy = uy, uz = uz, car = true, site = 'p' .. M.cellOf(p.x, p.y), sees = true, n = i })
    end
  end
  for _, s in ipairs(lev.sites) do siteSteps(list, s, put) end
  -- the shallows: from each verge near water, out into it
  if M.water then
    for _, c in ipairs(lev.verges) do
      list[#list + 1] = function()
        local p = M.shallow(c)
        if p then put(p) end
      end
    end
  end
  return list
end

-- One site's buildings (s: { id, boxes = { { x0, y0, z0, x1, y1, z1, kind, pumps } } }) as steps added to list: the nooks in and round them, a car's stands by
-- their walls and under their roofs. put(place) takes what is found.
siteSteps = function(list, s, put)
  for _, b in ipairs(s.boxes) do
    -- the ground round it: the lowest of what its box's corners and middles stand on
    local base
    list[#list + 1] = function()
      local hs = {}
      for _, e in ipairs({ { 0, 0.5 }, { 1, 0.5 }, { 0.5, 0 }, { 0.5, 1 }, { 0, 0 }, { 1, 0 }, { 0, 1 }, { 1, 1 } }) do
        local x, y = b.x0 - 1 + (b.x1 - b.x0 + 2) * e[1], b.y0 - 1 + (b.y1 - b.y0 + 2) * e[2]
        local g = ground(x, y, math.min(b.z1, b.z0 + 6) + 0.5)
        if g then hs[#hs + 1] = g end
      end
      table.sort(hs)
      base = hs[math.max(1, math.floor(#hs / 2))]
    end
    if not b.pumps then
      for _, q in ipairs(M.grid(b, M.NOOK_STEP, 1.2)) do
        list[#list + 1] = function()
          local n = base and M.nook(q.x, q.y, b, base)
          if not n then return end
          n.id, n.kind, n.site = 'n' .. key(n.x * 3, n.y * 3), b.kind, s.id
          put(n)
        end
      end
    end
    -- a car's stands: along its walls, and in it
    local cx, cy, hx, hy = (b.x0 + b.x1) / 2, (b.y0 + b.y1) / 2, (b.x1 - b.x0) / 2, (b.y1 - b.y0) / 2
    local tries = {}
    for _, out in ipairs(M.STAND_OUT) do
      for side = 0, 3 do
        for _, k in ipairs({ -0.6, 0, 0.6 }) do
          local x = side < 2 and cx + (side == 0 and 1 or -1) * (hx + out) or cx + k * hx
          local y = side < 2 and cy + k * hy or cy + (side == 2 and 1 or -1) * (hy + out)
          tries[#tries + 1] = { x, y, side < 2 and 0 or 1, side < 2 and 1 or 0 }
        end
      end
    end
    if hx > 4 and hy > 4 then
      for _, k in ipairs({ { 0, 0 }, { 0.5, 0 }, { -0.5, 0 }, { 0, 0.5 }, { 0, -0.5 } }) do
        tries[#tries + 1] = { cx + k[1] * hx, cy + k[2] * hy, 1, 0, true }
        tries[#tries + 1] = { cx + k[1] * hx, cy + k[2] * hy, 0, 1, true }
      end
    end
    for i, t in ipairs(tries) do
      list[#list + 1] = function()
        if not base then return end
        local a = (M.hash(i, s.id) - 0.5) * 0.5
        local dx, dy = t[3] * math.cos(a) - t[4] * math.sin(a), t[3] * math.sin(a) + t[4] * math.cos(a)
        local z, ux, uy, uz = M.carFits(t[1], t[2], base + 1.5, dx, dy)
        if not z or math.abs(z - base) > 1.5 then return why(z and 'other floor' or ux) end
        local far = M.roadAt(t[1], t[2], z)
        if far and far < M.CAR[1] then return why('on the road') end
        local inside = ray(t[1], t[2], z + 1.9, 0, 0, 1, 14) < 14 or nil
        if t[5] and not inside then return end
        put({ id = 'b' .. key(t[1], t[2]), kind = b.kind, x = t[1], y = t[2], z = z, dx = dx, dy = dy, ux = ux, uy = uy, uz = uz, car = true, inside = inside, site = s.id, road = far })
      end
    end
  end
end
M.siteSteps = siteSteps

-- Gather the level (its graph, buildings, parking): what's to be looked at, looked at by work().
local function gather()
  local m = map and map.getMap and map.getMap()
  if not (m and m.nodes and next(m.nodes)) then return false end
  lev = { key = getCurrentLevelIdentifier(), places = {}, all = {}, why = {}, at = 1 }
  lev.verges = M.verges(m.nodes)
  local b = levelBuildings()
  for _, s in ipairs(levelStations()) do b[#b + 1] = s end
  lev.sites, lev.parking = M.sites(b), levelParking()
  lev.queue = steps()
  return true
end

-- Look at some more of it, ms at most. True when all of the level is known.
function M.work(ms)
  if not lev or lev.key ~= getCurrentLevelIdentifier() then
    if not gather() then return false end
  end
  local t0 = os.clockhp()
  while lev.at <= #lev.queue do
    local ok, err = pcall(lev.queue[lev.at])
    if not ok then why('error: ' .. tostring(err)) end
    lev.at = lev.at + 1
    if (os.clockhp() - t0) * 1000 > ms then break end
  end
  lev.spent = (lev.spent or 0) + (os.clockhp() - t0) * 1000
  return lev.at > #lev.queue
end

-- (what was looked at on the last level is no good on this one)
local function here()
  local l = getCurrentLevelIdentifier and getCurrentLevelIdentifier()
  return lev ~= nil and (l == nil or lev.key == l)
end
function M.done() return here() and lev.at > #lev.queue end

-- The places within radius of pos (kinds: a set, nil: all), the nearest first. What isn't looked at yet isn't there.
function M.near(pos, radius, kinds)
  local known = here()
  if not known and M.elsewhere then return M.elsewhere(pos, radius, kinds) end      -- (the planet: spots_earth.lua's)
  local out = {}
  for _, p in ipairs(known and lev.all or {}) do
    local d = (p.x - pos.x) ^ 2 + (p.y - pos.y) ^ 2
    if d <= radius * radius and (not kinds or kinds[p.kind]) then out[#out + 1] = { d, p } end
  end
  table.sort(out, function(a, b) return a[1] < b[1] end)
  for i, e in ipairs(out) do out[i] = e[2] end
  return out
end

-- All of them, by site: { <site> = { place ... } } (only when the whole level is known).
function M.bySite()
  local out = {}
  for _, p in ipairs(lev and lev.all or {}) do
    out[p.site] = out[p.site] or {}
    table.insert(out[p.site], p)
  end
  return out
end

-- For the log and tests: how many of each kind, why others weren't taken, the ms it took.
function M.count()
  local n = { car = {}, thing = {} }
  for _, p in ipairs(lev and lev.all or {}) do
    local t = p.car and n.car or n.thing
    local k = p.kind .. (p.inside and ' inside' or '')
    t[k] = (t[k] or 0) + 1
  end
  n.why, n.ms, n.steps, n.at = lev and lev.why, lev and lev.spent, lev and #lev.queue, lev and lev.at
  n.sites = {}
  for _, s in ipairs(lev and lev.sites or {}) do
    local names = {}
    for _, b in ipairs(s.boxes) do names[#names + 1] = b.shape end
    n.sites[#n.sites + 1] = string.format('%s %s (%.0f, %.0f): %s', s.id, s.kind, s.x, s.y, table.concat(names, ' '))
  end
  return n
end

function M.forget() lev = nil end

return M
