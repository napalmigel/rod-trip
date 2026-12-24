-- Where the water is: is there water at a point, how high is its surface and what kind is it (sea, lake, river).
-- Reads the level's water objects (WaterBlock, WaterPlane, River: any map) and, on BeamNG.Earth, its rivers'
-- centrelines (beamngEarth/sea.rivers(): exact widths, where its River objects can't be read back), and which way and
-- how fast a river runs (a float drifts on it: drift.lua). The pure parts (blockSurface, riverAt, riverFlow,
-- kindOfName, best) take plain tables (tests/test_water.lua, test_drift.lua); scan() reads the scene.
local M = {}

M.MIN_DEPTH = 0.3               -- m of water under the surface to fish in: less is a puddle, a beach, the bank
M.SCAN_EVERY_S = 3              -- s between reads of the scene's water objects (BeamNG.Earth adds and drops tiles)
M.RANGE = 400                   -- m: rivers farther than this from the player are left out of the scan (a cast is
                                -- 42 m at most; BeamNG.Earth keeps hundreds of rivers loaded)

-- BeamNG.Earth's object names (beamngEarth/sea.lua): sea tiles, lake tiles ('L' keys), the player's physics block
-- (not drawn, a copy of the tile under the player) and the Rivers.
M.EARTH_SEA = 'bngEarthSea_'
M.EARTH_LAKE = 'bngEarthSea_L'
M.EARTH_PHYS = 'bngEarthSeaPhys'
M.EARTH_RIVER = 'bngEarthRiver_'

local function starts(s, prefix) return s:sub(1, #prefix) == prefix end

-- The kind of water an object's name suggests: BeamNG.Earth's by their prefixes, a stock map's by its words
-- ('Ocean' on East Coast USA, 'river_...' on Italy); 'lake' when nothing says otherwise.
function M.kindOfName(name, class)
  name = tostring(name or '')
  if starts(name, M.EARTH_LAKE) then return 'lake' end
  if starts(name, M.EARTH_SEA) then return 'sea' end
  if starts(name, M.EARTH_RIVER) then return 'river' end
  local low = name:lower()
  if low:find('ocean') or low:find('sea') or low:find('bay') or low:find('harbo') or low:find('coast') then
    return 'sea'
  end
  if class == 'River' or low:find('river') or low:find('stream') or low:find('creek') or low:find('canal') then
    return 'river'
  end
  if class == 'WaterPlane' then return 'sea' end
  return 'lake'
end

-- The surface z of block b over point p (x, y), or nil when p is outside it. b: { x, y, z (the surface at its
-- centre), ax = { x, y }, ay = { x, y } (its local x / y axes in the world, unit), hx, hy (half its size),
-- n = { x, y, z } (its up), infinite = true (a WaterPlane: everywhere) }.
function M.blockSurface(b, p)
  local dx, dy = p.x - b.x, p.y - b.y
  if not b.infinite then
    local lx = dx * b.ax.x + dy * b.ax.y
    local ly = dx * b.ay.x + dy * b.ay.y
    if math.abs(lx) > b.hx or math.abs(ly) > b.hy then return nil end
  end
  local n = b.n
  if n and n.z and n.z > 0.5 then return b.z - (n.x * dx + n.y * dy) / n.z end   -- (a tilted tile's plane)
  return b.z
end

-- On a river's centreline nodes ({ { x, y, z, width, depth }, ... }, z the surface): the surface z and depth at p,
-- and the distance from the centreline, or nil when p is outside its banks.
function M.riverAt(nodes, p)
  local bestD, bz, bdepth
  for i = 1, #nodes - 1 do
    local a, b = nodes[i], nodes[i + 1]
    local ex, ey = b[1] - a[1], b[2] - a[2]
    local len2 = ex * ex + ey * ey
    local t = 0
    if len2 > 1e-9 then t = math.max(0, math.min(1, ((p.x - a[1]) * ex + (p.y - a[2]) * ey) / len2)) end
    local cx, cy = a[1] + ex * t, a[2] + ey * t
    local d = math.sqrt((p.x - cx) ^ 2 + (p.y - cy) ^ 2)
    local half = ((a[4] or 0) + ((b[4] or 0) - (a[4] or 0)) * t) / 2
    if d <= half and (not bestD or d < bestD) then
      bestD = d
      bz = a[3] + (b[3] - a[3]) * t
      bdepth = (a[5] or 1) + ((b[5] or 1) - (a[5] or 1)) * t
    end
  end
  if bestD then return bz, bdepth, bestD end
end

-- Which way a river runs at p, and how fast: { x, y (downstream, unit), speed (m/s), cross (0 on the centreline, 1
-- at the bank) }, or nil when p is outside its banks. Both BeamNG.Earth's rivers (sea.lua: "nodes ... downstream")
-- and the stock maps' Rivers (their nodes run downhill: Italy, Utah, East Coast USA) list their nodes downstream;
-- flow (m/s, the River's flowMagnitudePhysics) below 0 turns it round. Within FLOW_BLEND_M of a node the direction
-- turns toward the node's own (along its neighbours), so a float rounds a bend instead of turning sharp at a node,
-- and runs straight down the middle of a long reach.
M.FLOW_BLEND_M = 8
function M.riverFlow(nodes, flow, p)
  local bestD, bi, bt, bhalf
  for i = 1, #nodes - 1 do
    local a, b = nodes[i], nodes[i + 1]
    local ex, ey = b[1] - a[1], b[2] - a[2]
    local len2 = ex * ex + ey * ey
    local t = 0
    if len2 > 1e-9 then t = math.max(0, math.min(1, ((p.x - a[1]) * ex + (p.y - a[2]) * ey) / len2)) end
    local d = math.sqrt((p.x - a[1] - ex * t) ^ 2 + (p.y - a[2] - ey * t) ^ 2)
    local half = ((a[4] or 0) + ((b[4] or 0) - (a[4] or 0)) * t) / 2
    if d <= half and (not bestD or d < bestD) then bestD, bi, bt, bhalf = d, i, t, half end
  end
  if not bestD then return nil end
  local function unit(x, y)
    local l = math.sqrt(x * x + y * y)
    if l < 1e-9 then return nil end
    return x / l, y / l
  end
  local function along(i)                               -- a node's direction: from the one before to the one after
    local a, b = nodes[math.max(1, i - 1)], nodes[math.min(#nodes, i + 1)]
    return unit(b[1] - a[1], b[2] - a[2])
  end
  local a, b = nodes[bi], nodes[bi + 1]
  local sx, sy = unit(b[1] - a[1], b[2] - a[2])
  if not sx then sx, sy = 1, 0 end
  local len = math.sqrt((b[1] - a[1]) ^ 2 + (b[2] - a[2]) ^ 2)
  local w = math.min(M.FLOW_BLEND_M, len / 2)
  local s = bt * len                                    -- m along the segment
  local ni, u                                           -- the node near, and how far from it (0 at it, 1 at w)
  if s < w then ni, u = bi, s / w
  elseif len - s < w then ni, u = bi + 1, (len - s) / w end
  local x, y = sx, sy
  if ni then
    local nx, ny = along(ni)
    if nx then x, y = nx + (sx - nx) * u, ny + (sy - ny) * u end
  end
  local l = math.sqrt(x * x + y * y)
  if l < 1e-9 then x, y, l = sx, sy, 1 end              -- (a hairpin: the segment's own way)
  local f = tonumber(flow) or 0
  local sgn = f < 0 and -1 or 1
  return { x = sgn * x / l, y = sgn * y / l, speed = math.abs(f),
    cross = bhalf > 0 and math.min(1, bestD / bhalf) or 0 }
end

-- The water over p among blocks and rivers (the shapes above, rivers as { kind, nodes }): the highest surface that
-- covers it, { z, kind, name, maxDepth }, or nil. (Several can cover a point: BeamNG.Earth's overlapping tiles, a
-- River over a lake.) Whether there is water there and not ground over it is the caller's: the ground's height
-- needs the game (core.lua).
function M.best(blocks, rivers, p)
  local out
  for _, b in ipairs(blocks or {}) do
    local z = M.blockSurface(b, p)
    if z and (not out or z > out.z) then out = { z = z, kind = b.kind, name = b.name, maxDepth = b.depth } end
  end
  for name, r in pairs(rivers or {}) do
    local b = r.box
    local z, depth
    if not b or (p.x >= b[1] and p.x <= b[3] and p.y >= b[2] and p.y <= b[4]) then z, depth = M.riverAt(r.nodes, p) end
    if z and (not out or z > out.z) then
      out = { z = z, kind = 'river', name = tostring(name), maxDepth = depth, flow = r.flow, still = r.still }
    end
  end
  return out
end

------------------------------------------------------------------------------------------
-- the scene (game only)

local blocks, rivers, scannedAt = {}, {}, nil

local function axes(obj)
  local ok, rot = pcall(function() return quat(obj:getRotation()) end)
  if not ok or not rot then return { x = 1, y = 0 }, { x = 0, y = 1 }, { x = 0, y = 0, z = 1 } end
  local ax, ay, n = rot * vec3(1, 0, 0), rot * vec3(0, 1, 0), rot * vec3(0, 0, 1)
  local lx, ly = math.sqrt(ax.x * ax.x + ax.y * ax.y), math.sqrt(ay.x * ay.x + ay.y * ay.y)
  if lx < 1e-6 or ly < 1e-6 then return { x = 1, y = 0 }, { x = 0, y = 1 }, { x = 0, y = 0, z = 1 } end
  return { x = ax.x / lx, y = ax.y / lx }, { x = ay.x / ly, y = ay.y / ly }, { x = n.x, y = n.y, z = n.z }
end

local function readBlock(obj, class)
  local name = obj.getName and obj:getName() or ''
  if name == M.EARTH_PHYS then return nil end        -- (a copy of the tile under the player, and it moves)
  local p = obj:getPosition()
  local ax, ay, n = axes(obj)
  local b = { name = name, kind = M.kindOfName(name, class), x = p.x, y = p.y, z = p.z, ax = ax, ay = ay, n = n }
  if class == 'WaterPlane' then
    b.infinite = true
  else
    -- a WaterBlock's surface is at its position, its box size wide and deep (half its z scale below: sea.lua)
    local s = obj:getScale()
    b.hx, b.hy, b.depth = math.abs(s.x) / 2, math.abs(s.y) / 2, math.abs(s.z) / 2
  end
  return b
end

-- A River's flow (m/s: its flowMagnitudePhysics, what pushes things floating in it), or nil.
local function readFlow(obj)
  local ok, v = pcall(function() return obj:getField('flowMagnitudePhysics', 0) end)
  return ok and tonumber(v) or nil
end

-- A River object's nodes, where the engine lets Lua read them back (not on every version: nil then).
local function readRiver(obj)
  if not (obj.getNodeCount and obj.getNodePosition) then return nil end
  local ok, nodes = pcall(function()
    local out = {}
    for i = 0, obj:getNodeCount() - 1 do
      local p = obj:getNodePosition(i)
      out[#out + 1] = { p.x, p.y, p.z, obj.getNodeWidth and obj:getNodeWidth(i) or 4,
        obj.getNodeDepth and obj:getNodeDepth(i) or 1 }
    end
    return out
  end)
  if ok and nodes and #nodes >= 2 then return nodes end
end

local function earthSea()
  local sea = package.loaded['beamngEarth/sea']
  return type(sea) == 'table' and type(sea.rivers) == 'function' and sea or nil
end

-- A river's box round its banks ({ x0, y0, x1, y1 }): a point outside it skips the river's segments.
function M.riverBox(nodes)
  local x0, y0, x1, y1, w = math.huge, math.huge, -math.huge, -math.huge, 0
  for _, n in ipairs(nodes) do
    x0, y0, x1, y1 = math.min(x0, n[1]), math.min(y0, n[2]), math.max(x1, n[1]), math.max(y1, n[2])
    w = math.max(w, (n[4] or 0) / 2)
  end
  return { x0 - w, y0 - w, x1 + w, y1 + w }
end

local function near(box, c)
  if not c then return true end
  local dx = math.max(box[1] - c.x, 0, c.x - box[3])
  local dy = math.max(box[2] - c.y, 0, c.y - box[4])
  return dx * dx + dy * dy <= M.RANGE * M.RANGE
end

-- (still: water that doesn't run, whatever its flow says: BeamNG.Earth's canals, as its river sounds treat them)
local function addRiver(into, name, nodes, flow, center, still)
  local box = M.riverBox(nodes)
  if near(box, center) then into[name] = { nodes = nodes, flow = flow, box = box, still = still or nil } end
end

-- One look through the level for each of these: 2 to 3 ms, for the game goes through all of its objects each time. into: { blocks, rivers }.
local LOOKS = { 'WaterBlock', 'WaterPlane', 'River' }
local function lookFor(class, into, center)
  if class ~= 'River' then
    for _, obj in ipairs(getObjectsByClass(class) or {}) do
      local ok, b = pcall(readBlock, obj, class)
      if ok and b then into.blocks[#into.blocks + 1] = b end
    end
    return
  end
  -- BeamNG.Earth's rivers from its own data (their River objects' nodes are the same lines)
  local seen, sea = {}, earthSea()
  local earthRivers = sea and sea.rivers()
  if type(earthRivers) == 'table' then
    for key, r in pairs(earthRivers) do
      if type(r.nodes) == 'table' and #r.nodes >= 2 then
        seen[M.EARTH_RIVER .. key] = true
        addRiver(into.rivers, M.EARTH_RIVER .. key, r.nodes, r.flow, center, r.kind == 'canal')
      end
    end
  end
  for _, obj in ipairs(getObjectsByClass('River') or {}) do
    local name = obj.getName and obj:getName() or ''
    if not seen[name] then
      local nodes = readRiver(obj)
      if nodes then addRiver(into.rivers, name ~= '' and name or ('River' .. obj:getId()), nodes, readFlow(obj), center) end
    end
  end
end

-- Read the scene's water objects again (every SCAN_EVERY_S, or now with force); rivers only near center (the player). Again and again it's one look a frame, and the lists change when all are done:
-- the three in one frame were a hitch of 6 to 9 ms.
local going = nil               -- { blocks, rivers, n = looks done }
function M.scan(now, force, center)
  if force or not scannedAt then going = { blocks = {}, rivers = {}, n = 0 }
  elseif not going then
    if now - scannedAt < M.SCAN_EVERY_S then return end
    going = { blocks = {}, rivers = {}, n = 0, slowly = true }
  end
  repeat
    going.n = going.n + 1
    lookFor(LOOKS[going.n], going, center)
  until going.n == #LOOKS or going.slowly and not force
  if going.n < #LOOKS then return end
  blocks, rivers, scannedAt, going = going.blocks, going.rivers, now, nil
end

function M.forget() scannedAt, going = nil, nil end

-- The current at p on the river named (water.surfaceAt's name) from the last scan: water.riverFlow's { x, y, speed,
-- cross }, speed 0 on still water; nil when that river isn't there or p is outside its banks.
function M.flowAt(p, name)
  local r = name and rivers[name]
  if not r then return nil end
  local f = M.riverFlow(r.nodes, r.flow, p)
  if f and r.still then f.speed = 0 end
  return f
end

-- The water at p (vec3 or { x, y }) from the last scan: { z, kind, name, maxDepth }, or nil.
function M.surfaceAt(p) return M.best(blocks, rivers, p) end

-- How many water objects the last scan saw (the UI's "no water on this map").
function M.count()
  local n = #blocks
  for _ in pairs(rivers) do n = n + 1 end
  return n
end

return M
