-- The places of a trip on BeamNG.Earth, behind the same door as a level's (spots.lua): the verges of the real roads, and the real buildings: petrol stations, repair shops
-- and dealers, barns, warehouses, camp sites, asked of BeamNG.Earth's public API (beamngEarth_api: places, buildings, toGeo, toGame). Nothing is known of the planet
-- beforehand: what is round you is looked at as you come, cell by cell, and a site is given once, when all of it could be looked at.
--   M.work(ms, pos, api) -> { { id, places = { spots.lua's place ... } } ... } sites that are ready now, or nil
-- The world's origin moves on BeamNG.Earth, so ids and what's kept are by latitude and longitude (world.lua keeps its records so: M.stamp, M.fresh).
-- The pure part (what a place is, the cells, a footprint's box) is tested with a stand-in planet: tests/test_trip_earth.lua.
local spots = require('beamngFishing/trip/spots')
local planet = require('beamngFishing/trip/planet')

local M = {}

M.LAT_M = 111320            -- m a degree of latitude
M.CELL_NEAR_M = 330         -- m: a cell whose middle is this near is looked at (the road graph reaches about 450 m)
M.END_NEAR_M = 340          -- m: a track's end farther off may only be the graph's
M.VERGE_EVERY_M = 90        -- m you go between two looks at the road graph
M.PLACES_M = 1600           -- m round you places are asked for ...
M.PLACES_EVERY_M = 700      -- ... again after so many
M.BUILD_M = 260             -- m round you all buildings are asked for (barns and sheds have no entry as a place)
M.BUILD_EVERY_M = 200
M.SITE_NEAR_M = 380         -- m: a site this near has its ground loaded: it can be looked at
M.BIG_M = 160               -- m: a footprint longer than this is left out
M.SITES_AT_ONCE = 2
M.KEEP = 800                -- places remembered for near()
M.WAIT_S = 12               -- s an answer is waited for
M.WALLS_S = 45              -- s the walls of a cell's houses are waited for before its roadsides are looked at ...
M.AGAIN_S = 5               -- ... and how often it's asked
M.WALLS_M = 60              -- m round its middle

-- What to ask for (Overture's basic categories: coarse, market.lua has found), and what each is for us: { category, words in the name or nil, kind }, the first that fits.
M.CATEGORIES = { 'gas_station*', 'fuel*', 'automotive*', 'auto_*', 'car_*', 'truck*', 'tire*', 'junk*', 'salvage*', 'scrap*', 'towing*', 'farm*', 'warehouse*', 'storage*', 'industrial*', 'campground*', 'rv_park*' }
M.KINDS = { { 'gas_station', nil, 'station' }, { 'fuel', nil, 'station' }, { 'charging', nil, 'station' },
  { 'junk', nil, 'yard' }, { 'salvage', nil, 'yard' }, { 'scrap', nil, 'yard' }, { 'towing', nil, 'yard' }, { 'tire', nil, 'yard' },
  { 'car_wash', nil, false }, { 'rental', nil, false }, { 'insurance', nil, false }, { 'school', nil, false },
  { 'automotive', { 'gas', 'fuel', 'petrol', 'shell', 'chevron', 'texaco', 'station' }, 'station' }, { 'automotive', nil, 'yard' }, { 'auto_', nil, 'yard' }, { 'car_', nil, 'yard' }, { 'truck', nil, 'yard' },
  { 'farm', { 'market', 'stand', 'shop' }, false }, { 'farm', nil, 'barn' }, { 'warehouse', nil, 'barn' }, { 'storage', nil, 'barn' }, { 'industrial', nil, 'barn' },
  { 'campground', nil, 'camp' }, { 'rv_park', nil, 'camp' } }
-- A building by its own class, where it has one.
M.CLASSES = { barn = 'barn', shed = 'barn', farm = 'barn', farm_auxiliary = 'barn', hangar = 'barn', warehouse = 'barn', industrial = 'barn', silo = 'barn', stable = 'barn', greenhouse = 'barn',
  garage = 'yard', garages = 'yard', factory = 'barn' }

------------------------------------------------------------------------------------------
-- the rules (pure)

function M.kindOf(category, name)
  category, name = tostring(category or ''):lower(), tostring(name or ''):lower()
  for _, k in ipairs(M.KINDS) do
    if category:find(k[1], 1, true) then
      if not k[2] then return k[3] or nil end
      for _, w in ipairs(k[2]) do if name:find(w, 1, true) then return k[3] or nil end end
    end
  end
end

-- The cell a point of the planet is in (spots.CELL m a side, by rows of latitude): its id, its middle's lat, lon.
function M.cellOf(lat, lon)
  local d = spots.CELL / M.LAT_M
  local row = math.floor(lat / d)
  local wide = d / math.max(0.05, math.cos(math.rad((row + 0.5) * d)))
  local col = math.floor(lon / wide)
  return string.format('g%d,%d', row, col), (row + 0.5) * d, (col + 0.5) * wide
end

-- A place's id that is the same wherever the origin is (about 5 m apart).
function M.key(kind, lat, lon) return string.format('%s%.0f,%.0f', kind, lat * 2e4, lon * 2e4) end

-- A footprint ({ outline = { { lat, lon } ... }, height, class }) as a box of the game's: { x0, y0, x1, y1 }, or nil (no shape, too big, too small). toGame(lat, lon) -> x, y
function M.box(b, toGame)
  local x0, y0, x1, y1, n = 1e9, 1e9, -1e9, -1e9, 0
  for _, c in ipairs(type(b) == 'table' and type(b.outline) == 'table' and b.outline or {}) do
    local la, lo = tonumber(c.lat or c[1]), tonumber(c.lon or c[2])
    local x, y
    if la and lo then x, y = toGame(la, lo) end
    if x then x0, y0, x1, y1, n = math.min(x0, x), math.min(y0, y), math.max(x1, x), math.max(y1, y), n + 1 end
  end
  if n < 3 or x1 - x0 > M.BIG_M or y1 - y0 > M.BIG_M or x1 - x0 < 3 or y1 - y0 < 3 then return nil end
  return { x0 = x0, y0 = y0, x1 = x1, y1 = y1, height = tonumber(b.height) or 4 }
end

------------------------------------------------------------------------------------------
-- what is kept, by latitude and longitude

-- Where a thing with x, y, z is on the planet, into it (geo); and back from there, when the origin has moved.
function M.stamp(o, api)
  local lat, lon, h = api.toGeo(o.x, o.y, o.z)
  if lat then o.geo = { lat, lon, h } end
  return o
end
function M.fresh(o, api)
  if not o.geo then return false end
  local x, y, z = api.toGame(o.geo[1], o.geo[2], o.geo[3])
  if not x then return false end
  o.x, o.y, o.z = x, y, z
  return true
end

------------------------------------------------------------------------------------------
-- looking round

local S = nil               -- { cells = { [id] = true }, sites = { [id] = { lat, lon, kind, name, boxes, step } }, queue, vergeAt, placesAt, buildAt, asks }

local seen, api_ = {}, nil  -- the places that came in sight, the last KEEP of them (near); BeamNG.Earth's API as it was last asked

function M.forget() S, seen = nil, {} end
-- These sites were forgotten (world.lua): looked at again if you come back.
function M.anew(ids) for _, id in ipairs(S and ids or {}) do S.cells[id], S.sites[id] = nil, nil end end

-- The origin moved: what is half looked at is looked at again (its points were the old origin's).
function M.rebased()
  for _, p in ipairs(seen) do if api_ then M.fresh(p, api_) end end
  if not S then return end
  S.queue, S.at, S.ready = {}, 1, {}
  for id in pairs(S.open) do S.cells[id] = nil end
  for _, s in pairs(S.sites) do if s.step == 'looking' then s.step = nil end end
  S.open, S.vergeAt = {}, nil
end

local function geoDist(api, lat, lon, pos)
  local x, y = api.toGame(lat, lon, 0)
  return x and math.sqrt((x - pos.x) ^ 2 + (y - pos.y) ^ 2) or math.huge
end

-- A building or a named place into a site: the one within spots.MERGE m, or its own.
local function join(api, kind, lat, lon, name, box)
  local x, y = api.toGame(lat, lon, 0)
  if not x then return end
  for _, s in pairs(S.sites) do
    if geoDist(api, s.lat, s.lon, { x = x, y = y }) < spots.MERGE then
      if s.step then return end                          -- (looked at already)
      if (spots.RANK[kind] or 9) < (spots.RANK[s.kind] or 9) then s.kind = kind end
      s.name = s.name or name
      if box and #s.boxes < 5 then s.boxes[#s.boxes + 1] = box end
      return s
    end
  end
  local id = M.key('s', lat, lon)
  S.sites[id] = { id = id, lat = lat, lon = lon, kind = kind, name = name, boxes = { box } }
  return S.sites[id]
end

local function asking(what) return S.asks[what] and os.clockhp() - S.asks[what] < M.WAIT_S end

local function askPlaces(api, lat, lon)
  if not (api.has and api.has('places') and api.places) then return end
  local mine = S
  S.asks.places = os.clockhp()
  pcall(api.places, lat, lon, { radius = M.PLACES_M, categories = M.CATEGORIES, limit = 60 }, function(res)
    if S ~= mine then return end
    S.asks.places = nil
    for _, p in ipairs(type(res) == 'table' and res.places or {}) do
      local kind = tonumber(p.lat) and tonumber(p.lon) and M.kindOf(p.category, p.name)
      if kind then join(api, kind, tonumber(p.lat), tonumber(p.lon), p.name, nil) end
    end
  end)
end

local function askBuildings(api, lat, lon, radius, site)
  if not (api.has and api.has('buildings') and api.buildings) then if site then site.asked = true end return end
  local mine, what = S, site and site.id or 'buildings'
  S.asks[what] = os.clockhp()
  pcall(api.buildings, lat, lon, { radius = radius }, function(res)
    if S ~= mine then return end
    S.asks[what] = nil
    if site then site.asked = true end
    for _, b in ipairs(type(res) == 'table' and res.buildings or {}) do
      local kind = site and site.kind or M.CLASSES[tostring(b.class or ''):lower()]
      local box = kind and M.box(b, function(la, lo) return api.toGame(la, lo, 0) end)
      if box then
        box.kind = kind
        -- (kept by its middle: the origin may move before it's looked at)
        local cla, clo = api.toGeo((box.x0 + box.x1) / 2, (box.y0 + box.y1) / 2, 0)
        box.lat, box.lon, box.hx, box.hy = cla, clo, (box.x1 - box.x0) / 2, (box.y1 - box.y0) / 2
        if site then if #site.boxes < 5 then site.boxes[#site.boxes + 1] = box end
        elseif cla then join(api, kind, cla, clo, nil, box) end
      end
    end
  end)
end

-- Have the houses there got their walls? (Without them a wreck would be put into a kitchen.) If not, it's asked again soon, but not for ever.
local function walls(api, id, lat, lon, r)
  local x, y = api.toGame(lat, lon, 0)
  if not x or planet.solid(api, x, y, r or M.WALLS_M) then return true end
  local now = os.clockhp()
  S.bare[id] = S.bare[id] or now
  if now - S.bare[id] > M.WALLS_S then return true end
  S.again = S.again or now + M.AGAIN_S
  return false
end

-- The verges round pos: every cell near enough and not looked at yet, as steps that end with its site.
local function lookAtRoads(api, pos)
  local m = map and map.getMap and map.getMap()
  if not (m and m.nodes and next(m.nodes)) then return end
  local cells, open = {}, {}
  local list = spots.verges(m.nodes, function(x, y) return (x - pos.x) ^ 2 + (y - pos.y) ^ 2 < (M.CELL_NEAR_M + 300) ^ 2 end)
  for _, c in ipairs(list) do
    local lat, lon = api.toGeo(c.x, c.y, c.z)
    -- (where the graph itself stops, far from you, every road looks like a track's end)
    if lat and not (c.kind == 'end' and (c.x - pos.x) ^ 2 + (c.y - pos.y) ^ 2 > M.END_NEAR_M ^ 2) then
      local id, mla, mlo = M.cellOf(lat, lon)
      if open[id] == nil then open[id] = not S.cells[id] and geoDist(api, mla, mlo, pos) < M.CELL_NEAR_M and walls(api, id, mla, mlo) end
      if open[id] then
        c.id, c.cell = M.key(c.kind == 'end' and 'e' or 'v', lat, lon), id
        cells[id] = cells[id] or {}
        table.insert(cells[id], c)
      end
    end
  end
  for id, cs in pairs(cells) do
    S.cells[id], S.open[id] = true, true
    local got = {}
    for _, c in ipairs(cs) do
      S.queue[#S.queue + 1] = function()
        local p = spots.verge(c, spots.roadAt)
        if p then p.site = id got[#got + 1] = p end
        p = spots.water and spots.shallow(c)
        if p then
          local la, lo = api.toGeo(p.x, p.y, p.z)
          p.id, p.site = M.key('w', la or 0, lo or 0), id
          got[#got + 1] = p
        end
      end
    end
    S.queue[#S.queue + 1] = function()
      S.open[id] = nil
      if #got > 0 then S.ready[#S.ready + 1] = { id = id, places = got } end
    end
  end
end

local function lookAtSite(api, s)
  s.step = 'looking'
  local boxes = {}
  for _, b in ipairs(s.boxes) do
    local x, y = api.toGame(b.lat, b.lon, 0)
    local g = x and spots.ground(x, y, (S.pos.z or 0) + 200)
    if g then
      -- (the ground beside it, not its roof: M.siteSteps looks round its walls from z0)
      boxes[#boxes + 1] = { kind = b.kind, x0 = x - b.hx, x1 = x + b.hx, y0 = y - b.hy, y1 = y + b.hy, z0 = math.min(g, (spots.ground(x + b.hx + 4, y, g + 3) or g)) - 1, z1 = g + 1 }
    end
  end
  local got, list = {}, {}
  spots.siteSteps(list, { id = s.id, boxes = boxes }, function(p)
    local lat, lon = api.toGeo(p.x, p.y, p.z)
    if lat then p.id = M.key(p.car and 'b' or 'n', lat, lon) .. (p.car and '' or string.format(':%d', #got)) end
    p.name = s.name
    got[#got + 1] = p
  end)
  for _, f in ipairs(list) do S.queue[#S.queue + 1] = f end
  S.queue[#S.queue + 1] = function()
    s.step = 'done'
    if #got > 0 then S.ready[#S.ready + 1] = { id = s.id, places = got, name = s.name } end
  end
end

-- Go on looking, ms at most. pos: you. known(id): this site needs no look (planned long ago). Returns the sites that are ready now, or nil.
function M.work(ms, pos, api, known)
  if not (api and api.toGeo and api.toGame) then return nil end
  api_ = api
  local lat, lon = api.toGeo(pos.x, pos.y, pos.z)
  if not lat then return nil end
  S = S or { cells = {}, open = {}, sites = {}, queue = {}, at = 1, ready = {}, asks = {}, bare = {} }
  S.pos = pos
  local function far(from) return not from or geoDist(api, from[1], from[2], pos) end
  local v = far(S.vergeAt)
  if (v == true or v > M.VERGE_EVERY_M or S.again and os.clockhp() > S.again) and planet.roads() then      -- (not the roads of the place before)
    S.vergeAt, S.again = { lat, lon }, nil
    if known then for id in pairs(known) do S.cells[id] = true end end
    lookAtRoads(api, pos)
  end
  v = far(S.placesAt)
  if (v == true or v > M.PLACES_EVERY_M) and not asking('places') then S.placesAt = { lat, lon } askPlaces(api, lat, lon) end
  v = far(S.buildAt)
  if (v == true or v > M.BUILD_EVERY_M) and not asking('buildings') then S.buildAt = { lat, lon } askBuildings(api, lat, lon, M.BUILD_M) end
  local busy = 0
  for _, s in pairs(S.sites) do if s.step == 'looking' then busy = busy + 1 end end
  for id, s in pairs(S.sites) do
    if not s.step and known and known[id] then s.step = 'done' end
    if not s.step and busy < M.SITES_AT_ONCE and geoDist(api, s.lat, s.lon, pos) < M.SITE_NEAR_M then
      if #s.boxes == 0 and not s.asked then
        if not asking(id) then askBuildings(api, s.lat, s.lon, 60, s) end
      elseif #s.boxes == 0 then s.step = 'done'
      elseif walls(api, id, s.lat, s.lon, 10) then busy = busy + 1 lookAtSite(api, s) end
    end
  end
  local t0 = os.clockhp()
  while S.at <= #S.queue do
    pcall(S.queue[S.at])
    S.at = S.at + 1
    if (os.clockhp() - t0) * 1000 > ms then break end
  end
  if S.at > #S.queue then S.queue, S.at = {}, 1 end
  if #S.ready == 0 then return nil end
  local out = S.ready
  S.ready = {}
  for _, s in ipairs(out) do for _, p in ipairs(s.places) do seen[#seen + 1] = M.stamp(p, api) end end
  while #seen > M.KEEP do table.remove(seen, 1) end
  return out
end

-- The places within radius of pos that have come in sight, the nearest first (kinds: a set, nil: all): what spots.near answers on the planet.
function M.near(pos, radius, kinds)
  local out = {}
  for _, p in ipairs(seen) do
    local d = (p.x - pos.x) ^ 2 + (p.y - pos.y) ^ 2
    if d <= radius * radius and (not kinds or kinds[p.kind]) then out[#out + 1] = { d, p } end
  end
  table.sort(out, function(a, b) return a[1] < b[1] end)
  for i, e in ipairs(out) do out[i] = e[2] end
  return out
end
spots.elsewhere = M.near

-- For tests and the log.
function M.count()
  local n = { cells = 0, sites = {}, queue = S and #S.queue - S.at + 1 or 0 }
  for _ in pairs(S and S.cells or {}) do n.cells = n.cells + 1 end
  for _, s in pairs(S and S.sites or {}) do n.sites[#n.sites + 1] = string.format('%s %s %s, %d buildings, %s', s.id, s.kind, tostring(s.name), #s.boxes, tostring(s.step)) end
  return n
end

return M
