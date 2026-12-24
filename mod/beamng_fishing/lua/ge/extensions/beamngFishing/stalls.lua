-- The market stalls in the world: where a level's markets are and their stalls beside the road. The markets are kept
-- in the profile (p.market.sites, by level: the same buyer in the same place next time; market.lua's rules). On a
-- stock level a roadside buyer is put beside the game's road graph (map.getMap) a short drive from where you fish; on
-- BeamNG.Earth the real fish markets, tackle shops and grocers round you (beamngEarth_api.places) are, or else a
-- roadside buyer on the road you came by, each put beside its nearest road once you come near (Earth's roads and
-- ground stream in only round the player) and remembered by lat / lon. A real shop is at its own building: its
-- footprint asked of BeamNG.Earth's public API (buildings) once a session and never kept, so a later BeamNG.Earth that
-- makes its buildings differently is followed; a sign of the game's on the wall facing the road. A roadside buyer, or a
-- shop with no footprint to be had, is a stand of the game's own pieces (Italy's market umbrella, East Coast's produce
-- bin and sign, a crate; our art/shapes/beamngFishing/market_stall.dae where they're missing). The pieces are named
-- bfishStall_<id>_<n>, found again after a Lua reload. Looked at from close, core.lua shows the market's card at the
-- crosshair as for an item (lookAt). Game only; core.lua says when (land, the tackle box, the frame) and asks where the
-- markets are.
local market = require('beamngFishing/market')
local visuals = require('beamngFishing/visuals')

local M = {}

M.SHAPE = 'market_stall'
M.NAME_PREFIX = 'bfishStall_'
M.ROAD_GAP = 2.5            -- m from the road's edge to the stall's front: off the road, a step from a parked car
M.STALL_HALF = { 1.6, 1.3 } -- m: half the stand's width and depth (the ground under it is checked)
M.STALL_H = 3.0             -- m: its height to the umbrella (looked at up to there)
M.LOOK_M = 4                -- m: a market is looked at (its card at the crosshair) from this close
-- the stand, of the game's own pieces: { shape, across (m), toward the road (m), up (m), turn (deg) }, round the
-- umbrella's pole
M.STAND = {
  { '/levels/italy/art/shapes/buildings/italy_clutter_big_umbrella_a.DAE', 0, 0, 0, 0 },
  { '/levels/east_coast_usa/art/shapes/buildings/eca_fv_crate.DAE', 0, 0.75, 0, 90 },    -- (the counter)
  { '/art/shapes/garage_and_dealership/Clutter/wood_crate_a.DAE', 1.3, -0.3, 0, 15 },
  { '/levels/east_coast_usa/art/shapes/buildings/eca_comsign_fishing.dae', 0, 1.27, 0.55, 0, noCollide = true },
}
-- (the materials of its pieces that a map hasn't loaded, one of each file: the counter stood there orange)
M.STAND_MATERIALS = { eca_bld_wood = '/levels/east_coast_usa/art/shapes/buildings/main.materials.json',
  wood_clutters_a = '/art/shapes/garage_and_dealership/Clutter/main.materials.json', ind_plywood_old = '/art/shapes/garage_and_dealership/main.materials.json' }
-- a real shop's sign: the game's "fish" sign on its wall facing the road
M.SIGN = { { '/levels/east_coast_usa/art/shapes/buildings/eca_comsign_fish.dae', 0, 0.05, 2.3, 0 } }
M.BUILDING_SEARCH_M = 80    -- m round a shop's point its building is asked for
M.BUILDING_WAIT_S = 15      -- s the answer is waited for (the stand meanwhile is not shown); then the stand
M.BUILDING_H = 4            -- m: a building's height when BeamNG.Earth doesn't say (looked at up to there)
M.FLAT_M = 0.5              -- m the ground under it may rise and fall; more, and another spot is tried
M.SHOW_M = 450              -- m: BeamNG.Earth's stalls are in the world this close (its ground is only round you)
M.SITE_NEAR_M = 350         -- m: a BeamNG.Earth market is put on its road once you are this close (the roads loaded)
M.ROAD_SEARCH_M = 400       -- m round a BeamNG.Earth market its road is looked for
M.NO_ROAD_M = 60            -- m: this close to a BeamNG.Earth market with no road found, it stands where it is
M.NO_ROAD_WAIT = 12         -- looks (UPDATE_S apart) for a road before that: after a teleport they load for a while
M.CLEAR_M = 6               -- m from any vehicle's middle to a stand put up
M.CRUMB_M = 250             -- m driven between road points remembered on BeamNG.Earth (a roadside buyer goes on the
M.CRUMBS = 60               -- road you came by); this many kept
M.UPDATE_S = 1              -- s between looks at the markets (siting, showing)
M.CELL_M = 250              -- m: the grid the roads are counted in (many in a cell: a town)
M.PLACES_RADIUS = 3000      -- m round you BeamNG.Earth's places are asked for

local hooks = {}            -- profile(), save(), earth() (beamngEarth_api or nil), probe(x, y), changed(), extra() (more sites)
local objs = {}             -- site id -> its TSStatic's id
local shown = {}            -- site id -> { site, pos, fwd }: the stalls in the world now
local spots = nil           -- a stock level's road spots (built once a level)
local pending = nil         -- a places request on its way: { spot, kinds, added, level }
local crumbs = {}           -- BeamNG.Earth: { lat, lon } road points driven past, newest last
local blds = {}             -- site id -> its shop's building this session (building()): a footprint, { asking }, or false
local waits = {}            -- site id -> looks for its road that found none
local updateAt = 0

function M.setHooks(h) hooks = h or {} end

local function earth() return hooks.earth and hooks.earth() or nil end

local function levelKey()
  local ok, id = pcall(function() return getCurrentLevelIdentifier and getCurrentLevelIdentifier() end)
  return ok and id or 'level'
end

local function state() return market.state(hooks.profile()) end
function M.sites() return market.sitesOf(state(), levelKey()) end
-- (and the stands of the fishing events: happenings.lua's)
local function allSites()
  local ok, more = pcall(function() return hooks.extra and hooks.extra() end)
  if not (ok and type(more) == 'table' and #more > 0) then return M.sites() end
  local out = {}
  for _, s in ipairs(M.sites()) do out[#out + 1] = s end
  for _, s in ipairs(more) do out[#out + 1] = s end
  return out
end

local function ground(x, y, fromZ)
  local g = be and be.getSurfaceHeightBelow and be:getSurfaceHeightBelow(vec3(x, y, fromZ))
  if g and g > -1e5 then return g end
end

-- A site's point for distances: lat / lon (BeamNG.Earth: where its stall is, else its place) or x / y.
local function refOf(s)
  if s.lat then return { lat = s.slat or s.lat, lon = s.slon or s.lon } end
  return { x = s.x, y = s.y }
end

-- Where a site is in the game now: its stall's place (or, not put on a road yet, its place's) and the road point it
-- faces, and whether it's on its road; nil if it can't be told (BeamNG.Earth before the world is there).
local function gamePos(s)
  if not s.lat then
    if not s.x then return nil end
    return vec3(s.x, s.y, s.z or 0), vec3(s.fx or s.x, s.fy or s.y + 1, s.fz or s.z or 0), true
  end
  local api = earth()
  if not (api and api.toGame) then return nil end
  if s.slat then
    local x, y, z = api.toGame(s.slat, s.slon, s.sh)
    local fx, fy, fz = api.toGame(s.flat or s.slat, s.flon or s.slon, s.fh or s.sh)
    if not x then return nil end
    return vec3(x, y, z), vec3(fx or x, fy or y + 1, fz or z), true
  end
  local x, y = api.toGame(s.lat, s.lon, 0)
  if not x then return nil end
  return vec3(x, y, 0), nil, false
end
M.gamePos = gamePos

------------------------------------------------------------------------------------------
-- putting a stall beside a road

-- Is a stand's place at c free of vehicles (yours too)? They're where they are now: a car parked there, or you just come.
local function clear(c)
  local n = be and be.getObjectCount and be:getObjectCount() or 0
  for i = 0, n - 1 do
    local v = be:getObject(i)
    local p = v and v.getPosition and v:getPosition()
    if p and (p.x - c.x) ^ 2 + (p.y - c.y) ^ 2 < M.CLEAR_M ^ 2 and math.abs(p.z - c.z) < 6 then return false end
  end
  return true
end

-- The ground a stand would stand on at c, along dir and out (its width and depth): its height, or nil (a slope, water,
-- none, a vehicle there).
local function footing(c, dir, out)
  local top, low = -math.huge, math.huge
  for _, d in ipairs({ { 0, 0 }, { 1, 1 }, { 1, -1 }, { -1, 1 }, { -1, -1 } }) do
    local q = c + dir * (d[1] * M.STALL_HALF[1]) + out * (d[2] * M.STALL_HALF[2])
    local g = ground(q.x, q.y, c.z + 4)
    if not g or (hooks.probe and hooks.probe(q.x, q.y)) then return nil end          -- (no ground, or water)
    top, low = math.max(top, g), math.min(low, g)
  end
  if top - low > M.FLAT_M or not clear(vec3(c.x, c.y, low)) then return nil end
  return low
end

-- The stall's place beside the road at p (dir: along it; r: its half width), on side (1: its right, -1: left) or else
-- the other, a little along the road if need be: { pos (on the ground), face (the road point it faces) }, or nil
-- (no flat, dry ground there).
local function besideRoad(p, dir, r, side)
  dir = vec3(dir.x, dir.y, 0)
  if dir:length() < 1e-3 then dir = vec3(0, 1, 0) end
  dir = dir:normalized()
  local right = dir:cross(vec3(0, 0, 1))
  side = side or 1
  for _, along in ipairs({ 0, 8, -8, 16, -16 }) do
    for _, s in ipairs({ side, -side }) do
      local base = p + dir * along
      local out = right * s
      local c = base + out * ((tonumber(r) or 3) + M.ROAD_GAP + M.STALL_HALF[2])
      local low = footing(c, dir, out)
      if low and math.abs(low - base.z) < 2.5 then
        return { pos = vec3(c.x, c.y, low), face = vec3(base.x, base.y, base.z) }
      end
    end
  end
end

-- A stock level's road spots: along a public road (a node with its two links, both ways in the game's graph: not a
-- junction or a dead end; drivable, not hidden from the navigation, not a gated road), with how many roads are round
-- it.
local function roadSpots()
  if spots then return spots end
  spots = {}
  local m = rawget(_G, 'map')
  local ok, g = pcall(function() return m and m.getMap and m.getMap() end)
  local nodes = ok and type(g) == 'table' and g.nodes
  if type(nodes) ~= 'table' then return spots end
  local cells = {}
  local function cell(x, y) return math.floor(x / M.CELL_M) .. ',' .. math.floor(y / M.CELL_M) end
  for _, n in pairs(nodes) do
    if n.pos then local k = cell(n.pos.x, n.pos.y) cells[k] = (cells[k] or 0) + 1 end
  end
  for id, n in pairs(nodes) do
    local to, links, ok = nil, 0, true
    for id2, e in pairs(n.links or {}) do
      links = links + 1
      e = type(e) == 'table' and e or {}
      if (tonumber(e.drivability) or 1) < 0.5 or e.hiddenInNavi or e.type == 'private' then ok = false end
      if not to and nodes[id2] and nodes[id2].pos then to = nodes[id2].pos end
    end
    if ok and n.pos and to and links == 2 and (tonumber(n.radius) or 0) >= 2 then
      local cx, cy = math.floor(n.pos.x / M.CELL_M), math.floor(n.pos.y / M.CELL_M)
      local d = 0
      for dx = -1, 1 do
        for dy = -1, 1 do d = d + (cells[(cx + dx) .. ',' .. (cy + dy)] or 0) end
      end
      spots[#spots + 1] = { key = tostring(id), x = n.pos.x, y = n.pos.y, z = n.pos.z, radius = n.radius, to = to,
        density = d }
    end
  end
  return spots
end

-- Can this level have markets (BeamNG.Earth, or a level with roads)?
function M.available()
  if earth() then return true end
  return #roadSpots() > 0
end

-- A roadside buyer on a stock level, a short drive from spot ({ x, y }), the first good place by a road: its site.
local function siteStock(spot, kinds)
  local list = M.sites()
  local avoid = {}
  for _, s in ipairs(list) do if s.x then avoid[#avoid + 1] = { x = s.x, y = s.y } end end
  local area = math.floor(spot.x / 500) .. ',' .. math.floor(spot.y / 500)
  local seed = market.hash(levelKey() .. '|' .. #list .. '|' .. area)
  local ranked = market.rankSites(roadSpots(), spot, seed, avoid)
  for i = 1, math.min(#ranked, 40) do
    local c = ranked[i]
    local p = vec3(c.x, c.y, c.z)
    local at = besideRoad(p, c.to - p, c.radius, 1)
    if at then
      return market.addSite(state(), levelKey(), { name = market.buyerName(seed + i), kind = 'roadside',
        label = 'Roadside buyer', kinds = kinds, x = at.pos.x, y = at.pos.y, z = at.pos.z, fx = at.face.x,
        fy = at.face.y, fz = at.face.z, seen = os.time() })
    end
  end
end

-- A roadside buyer on BeamNG.Earth (no market among its places): on a road point you drove past a short way from spot,
-- else at a seeded point round it (put on its nearest road when you come near).
local function siteEarthRoadside(api, spot, kinds)
  local seed = market.hash('earth|' .. math.floor(spot.lat * 20) .. ',' .. math.floor(spot.lon * 20))
  local r = market.rng(seed)
  local lat, lon
  for i = #crumbs, 1, -1 do
    local km = market.distKm(spot, crumbs[i])
    if km and km >= market.SITE_KM[1] and km <= market.SITE_KM[2] then lat, lon = crumbs[i].lat, crumbs[i].lon break end
  end
  if not lat then
    lat, lon = market.offsetGeo(spot.lat, spot.lon,
      market.SITE_KM[1] + r() * (market.SITE_KM[2] - market.SITE_KM[1]), r() * 360)
  end
  local ok, place = pcall(function() return api.place and api.place() end)
  local town = ok and type(place) == 'table' and place.place or nil
  return market.addSite(state(), levelKey(), { name = market.buyerName(seed), kind = 'roadside',
    label = 'Roadside buyer', town = town, kinds = kinds, lat = lat, lon = lon, seen = os.time() })
end

local function knownPlace(pid)
  for _, s in ipairs(M.sites()) do if s.pid == pid then return true end end
  return false
end

local function onPlaces(api, res)
  local q = pending
  if not q or q.level ~= levelKey() then pending = nil return end
  for _, pick in ipairs(market.pickPlaces(type(res) == 'table' and res.places or nil, q.spot, 2)) do
    local pl = pick.place
    if not knownPlace(pl.id) then
      market.addSite(state(), levelKey(), { pid = pl.id, name = pl.name, label = pick.label, kind = 'market',
        kinds = q.kinds, lat = tonumber(pl.lat), lon = tonumber(pl.lon), seen = os.time() })
      q.added = q.added + 1
    end
  end
  if type(res) == 'table' and res.pending then return end   -- (another answer coming)
  pending = nil
  if q.added == 0 then siteEarthRoadside(api, q.spot, q.kinds) end
  if hooks.save then hooks.save() end
  if hooks.changed then hooks.changed() end
end

-- A market near spot ({ x, y } on a stock level, { lat, lon } on BeamNG.Earth: where you fish): the one you know
-- within NEW_SITE_KM, else a new one found (on BeamNG.Earth its places are asked for: it comes a moment later).
-- kinds: the water there ({ lake = true }), for its orders. Returns the site, or nil (none yet, or none at all).
function M.need(spot, kinds)
  if not spot then return nil end
  local api = earth()
  for _, s in ipairs(M.sites()) do
    local km = market.distKm(spot, refOf(s))
    if km and km <= market.NEW_SITE_KM then return s end
  end
  if not api then
    if not spot.x then return nil end
    local s = siteStock(spot, kinds)
    if s and hooks.save then hooks.save() end
    return s
  end
  if not spot.lat or pending then return nil end
  if api.has and api.has('places') and api.places then
    pending = { spot = spot, kinds = kinds, added = 0, level = levelKey() }
    local ok, id = pcall(api.places, spot.lat, spot.lon,
      { radius = M.PLACES_RADIUS, categories = market.PLACE_CATEGORIES, limit = 80 },
      function(res) onPlaces(api, res) end)
    if ok and id then return nil end
    pending = nil
  end
  local s = siteEarthRoadside(api, spot, kinds)
  if hooks.save then hooks.save() end
  return s
end

-- Is a places request on its way (the tackle box: "looking for a market")?
function M.searching() return pending ~= nil end

-- A BeamNG.Earth market put on the road nearest it (its roads loaded round the player at ppos): true once it is.
local function siteEarth(api, s, ppos)
  local x, y = api.toGame(s.lat, s.lon, 0)
  if not x then return false end
  local z = ground(x, y, ppos.z + 300) or ppos.z
  local t = vec3(x, y, z)
  local m = rawget(_G, 'map')
  local at
  local ok, n1, n2 = pcall(function() return m.findClosestRoad(t, M.ROAD_SEARCH_M) end)
  local nodes = ok and n1 and m.getMap and m.getMap().nodes
  local a, b = nodes and nodes[n1], nodes and nodes[n2]
  if a and b then
    local ab = b.pos - a.pos
    local len2 = ab:dot(ab)
    local u = len2 > 1e-6 and math.max(0, math.min(1, (t - a.pos):dot(ab) / len2)) or 0
    local p = a.pos + ab * u
    local r = (a.radius or 3) + ((b.radius or 3) - (a.radius or 3)) * u
    local side = (t - p):dot(ab:cross(vec3(0, 0, 1))) >= 0 and 1 or -1      -- (on the place's side of the road)
    at = besideRoad(p, ab, r, side)
  end
  if not at then
    local d = math.sqrt((ppos.x - x) ^ 2 + (ppos.y - y) ^ 2)
    if d > M.NO_ROAD_M then return false end
    -- (no road: just come here, they may not be loaded yet; then by the place itself, off your car, facing you)
    waits[s.id] = (waits[s.id] or 0) + 1
    if waits[s.id] < M.NO_ROAD_WAIT then return false end
    for _, ring in ipairs({ 0, 8, 14, 22 }) do
      for k = 0, ring > 0 and 7 or 0 do
        local c = t + vec3(math.sin(k * math.pi / 4), math.cos(k * math.pi / 4), 0) * ring
        c.z = ground(c.x, c.y, t.z + 6) or t.z
        local out = vec3(ppos.x - c.x, ppos.y - c.y, 0)
        out = out:length() > 0.1 and out:normalized() or vec3(0, 1, 0)
        local low = footing(c, out:cross(vec3(0, 0, 1)), out)
        if low then at = { pos = vec3(c.x, c.y, low), face = ppos } break end
      end
      if at then break end
    end
    if not at then return false end
  end
  s.slat, s.slon, s.sh = api.toGeo(at.pos.x, at.pos.y, at.pos.z)
  s.flat, s.flon, s.fh = api.toGeo(at.face.x, at.face.y, at.face.z)
  if hooks.save then hooks.save() end
  return s.slat ~= nil
end

------------------------------------------------------------------------------------------
-- the markets in the world: a stand of the game's own pieces, or a real shop's building

local standPieces = nil     -- M.STAND, or (one of its pieces not in this game) our own stall

local function piecesOfStand()
  -- (each time: another map forgets them)
  for name, file in pairs(M.STAND_MATERIALS) do
    if loadJsonMaterialsFile and scenetree and scenetree.findObject and not scenetree.findObject(name) then pcall(loadJsonMaterialsFile, file) end
  end
  if standPieces then return standPieces end
  standPieces = M.STAND
  local fs = rawget(_G, 'FS')
  for _, pc in ipairs(M.STAND) do
    if fs and fs.fileExists and not fs:fileExists(pc[1]) then
      visuals.loadMaterials()
      standPieces = { { visuals.DIR .. M.SHAPE .. '.dae', 0, 0, 0, 0 } }
      break
    end
  end
  return standPieces
end

-- What's solid of a stock level is baked: a stand that comes isn't solid, and one that goes stays so, unseen (somebody drove into one),
-- until it's baked anew. Asked for here, done once at the end of the frame's look at the markets. (BeamNG.Earth bakes its own every few
-- seconds as the world streams, and has quiet times we mustn't break.)
local baked = true
local solid = {}             -- a TSStatic's id -> it's one you can run into
local function bake()
  if baked then return end
  baked = true
  if not earth() and be and be.reloadCollision then pcall(be.reloadCollision, be) end
end

local function unshow(id)
  for _, oid in ipairs(objs[id] or {}) do
    local o = scenetree.findObjectById and scenetree.findObjectById(oid)
    if o then
      if solid[oid] then baked, solid[oid] = false, nil end
      o:delete()
    end
  end
  objs[id], shown[id] = nil, nil
end

-- Pieces ({ shape, across, out, up, turn (deg) }) set round pos facing fwd: made (or found again by name after a Lua
-- reload), or moved. collide: things set on them stay on them. Their object ids.
local function place(s, pieces, pos, fwd, collide)
  local side = fwd:cross(vec3(0, 0, 1))
  local ids = {}
  for k, pc in ipairs(pieces) do
    local name = M.NAME_PREFIX .. s.id .. '_' .. k
    local o = scenetree.findObject and scenetree.findObject(name)
    if not o then
      o = createObject('TSStatic')
      if not o then break end
      o:setField('shapeName', 0, pc[1])
      o:setField('collisionType', 0, (collide and not pc.noCollide) and 'Visible Mesh' or 'None')
      o:setField('decalType', 0, 'None')
      o.canSave = false
      o:registerObject(name)
      if scenetree.MissionGroup then scenetree.MissionGroup:addObject(o) end
      if collide and not pc.noCollide then baked = false end
    elseif collide and not pc.noCollide and o.getPosition and (vec3(o:getPosition()) - (pos + side * pc[2] + fwd * pc[3] + vec3(0, 0, pc[4]))):length() > 0.05 then
      baked = false                                      -- (moved: solid where it was)
    end
    local a = math.rad(pc[5] or 0)
    local q = quatFromDir(fwd * math.cos(a) + side * math.sin(a), vec3(0, 0, 1))
    local mtx = QuatF(q.x, q.y, q.z, q.w):getMatrix()
    mtx:setPosition(pos + side * pc[2] + fwd * pc[3] + vec3(0, 0, pc[4]))
    o:setTransform(mtx)
    ids[#ids + 1] = o:getId()
    if collide and not pc.noCollide then solid[o:getId()] = true end
  end
  return ids
end

-- The stand at pos facing the road point face.
local function showStand(s, pos, face)
  local fwd = face and vec3(face.x - pos.x, face.y - pos.y, 0) or vec3(0, 1, 0)
  fwd = fwd:length() > 1e-3 and fwd:normalized() or vec3(0, 1, 0)
  local cur = shown[s.id]
  if cur and not cur.outline and (cur.pos - pos):length() < 0.05 then return end
  if cur and cur.outline then unshow(s.id) end
  objs[s.id] = place(s, piecesOfStand(), pos, fwd, true)
  shown[s.id] = { site = s, pos = pos, fwd = fwd }
end

-- The market at its shop's building (b: its footprint, BeamNG.Earth's) facing the road point face: the sign on the wall
-- nearest the road. False if its outline can't be put in the game's frame now.
local function showBuilding(api, s, b, face)
  local pts = {}
  for _, c in ipairs(b.outline) do
    local x, y = api.toGame(tonumber(c.lat or c[1]), tonumber(c.lon or c[2]), 0)
    if not x then return false end
    pts[#pts + 1] = { x, y }
  end
  local _, fx, fy = market.toPolygon(pts, face.x, face.y)
  local out = vec3(face.x - fx, face.y - fy, 0)
  out = out:length() > 1e-3 and out:normalized() or vec3(0, 1, 0)
  local z = ground(fx + out.x * 0.8, fy + out.y * 0.8, (face.z or 0) + 30) or face.z or 0
  local pos = vec3(fx, fy, z)                          -- (at its wall, on the ground outside)
  local cur = shown[s.id]
  if cur and cur.outline and (cur.pos - pos):length() < 0.05 then
    cur.outline = pts
    return true
  end
  if cur and not cur.outline then unshow(s.id) end
  objs[s.id] = place(s, M.SIGN, pos, out, false)
  shown[s.id] = { site = s, pos = pos, fwd = out, outline = pts, z = z, h = tonumber(b.height) or M.BUILDING_H }
  return true
end

-- A real shop's building (a BeamNG.Earth place's), asked of BeamNG.Earth once a session, never kept: its footprint
-- (market.pickBuilding), 'asking' while the answer is on its way, or nil (none there, or no such API in this version:
-- the stand then).
local function building(api, s)
  if s.kind ~= 'market' or not s.lat then return nil end
  local b = blds[s.id]
  if b == nil then
    if not (api.has and api.has('buildings') and api.buildings) then blds[s.id] = false return nil end
    blds[s.id] = { asking = true, since = os.clock() }
    local ok = pcall(api.buildings, s.lat, s.lon, { radius = M.BUILDING_SEARCH_M }, function(res)
      local cur = blds[s.id]
      if type(cur) ~= 'table' or not cur.asking then return end
      local found = market.pickBuilding(type(res) == 'table' and res.buildings or nil, s.lat, s.lon)
      if found then blds[s.id] = found
      elseif not (type(res) == 'table' and res.pending) then blds[s.id] = false end
    end)
    if not ok then blds[s.id] = false return nil end
    b = blds[s.id]                                     -- (answered at once: used at once)
    if type(b) == 'table' and b.asking then return 'asking' end
    return b or nil
  end
  if type(b) == 'table' and b.asking then
    if os.clock() - b.since > M.BUILDING_WAIT_S then blds[s.id] = false return nil end
    return 'asking'
  end
  return b or nil
end

-- The market of a site in the world now: { site, pos, fwd (toward its road), outline (a building's: { { x, y } ... })
-- }, or nil.
function M.stallOf(s) return s and shown[s.id] or nil end

-- How far p is from a market in the world (m, on the ground's plane): from its stand's middle, or its building's walls
-- (0 inside it); nil if it isn't in the world.
function M.distTo(s, p)
  local st = s and shown[s.id]
  if not st then return nil end
  if st.outline then return (market.toPolygon(st.outline, p.x, p.y)) end
  return math.sqrt((p.x - st.pos.x) ^ 2 + (p.y - st.pos.y) ^ 2)
end

-- The market nearest pos: its site, how far (m, on the ground's plane), dx, dy (east, north: its way), and its stall
-- if it is in the world; nil when none is known.
function M.nearest(pos)
  local best, bestD, bdx, bdy
  for _, s in ipairs(allSites()) do
    local st = shown[s.id]
    local p = st and st.pos or gamePos(s)
    if p then
      local dx, dy = p.x - pos.x, p.y - pos.y
      local d = st and M.distTo(s, pos) or math.sqrt(dx * dx + dy * dy)
      if not bestD or d < bestD then best, bestD, bdx, bdy = s, d, dx, dy end
    end
  end
  return best, bestD, bdx, bdy, best and shown[best.id] or nil
end

-- Where the n-th thing bought at a market is set down: on the ground in front of its stand, or outside its building's
-- wall by the sign, side by side.
function M.dropPoint(s, n)
  local st = shown[s.id]
  if not st then return nil end
  local side = st.fwd:cross(vec3(0, 0, 1))
  local k = ((tonumber(n) or 0) % 3) - 1
  local out = st.outline and 1.2 or (M.STALL_HALF[2] + 0.7)
  return st.pos + st.fwd * out + side * (k * 0.55) + vec3(0, 0, 0.4), st.fwd
end

-- Every so often (dt: s of play; player: { pos, walking, speed }): BeamNG.Earth's road points remembered while you
-- drive, its markets put on their roads as you come near, the markets in the world shown (at a real shop's building,
-- else a stand), moved, or taken away.
function M.update(dt, player, force)
  updateAt = updateAt - (dt or 0)
  if updateAt > 0 and not force then return end
  updateAt = M.UPDATE_S
  if not player then return end
  local api = earth()
  if api and api.rebasing and api.rebasing() then return end
  local ppos = player.pos
  if api and api.toGeo and not player.walking and (player.speed or 0) > 3 then
    local lat, lon = api.toGeo(ppos.x, ppos.y, ppos.z)
    local last = crumbs[#crumbs]
    local m = rawget(_G, 'map')
    if lat and (not last or (market.distKm(last, { lat = lat, lon = lon }) or 0) * 1000 > M.CRUMB_M) then
      local ok, onRoad = pcall(function() return m and m.findClosestRoad and m.findClosestRoad(ppos, 8) end)
      if ok and onRoad then
        crumbs[#crumbs + 1] = { lat = lat, lon = lon }
        if #crumbs > M.CRUMBS then table.remove(crumbs, 1) end
      end
    end
  end
  local listed = {}
  for _, s in ipairs(allSites()) do
    listed[s.id] = true
    local pos, face, onRoad = gamePos(s)
    if pos and api and not onRoad and api.ready and api.ready() then
      local d = math.sqrt((pos.x - ppos.x) ^ 2 + (pos.y - ppos.y) ^ 2)
      if d < M.SITE_NEAR_M and siteEarth(api, s, ppos) then pos, face, onRoad = gamePos(s) end
    end
    if pos and onRoad then
      local d = (pos - ppos):length()
      if not api or d < M.SHOW_M then
        local b = api and building(api, s)
        if b == 'asking' then                          -- (a moment: then the building, or the stand)
        elseif not (b and showBuilding(api, s, b, face or pos)) then
          showStand(s, pos, face)
        end
        if d < market.MARKET_RADIUS * 2 then s.seen = os.time() end
      elseif shown[s.id] and d > M.SHOW_M + 100 then
        unshow(s.id)
      end
    elseif shown[s.id] then
      unshow(s.id)
    end
  end
  for id in pairs(shown) do if not listed[id] then unshow(id) end end   -- (an event over, another road's markets: its stand gone)
  bake()
end

-- The market the eyes rest on (a ray from pos along dir: vec3s), within LOOK_M: its site and how far, or nil. A stand
-- as a box (STALL_HALF across and deep, STALL_H high, facing its road); a building as its footprint up to its height.
function M.lookAt(pos, dir)
  local best, bestT
  for _, st in pairs(shown) do
    local t
    if st.outline then
      for k = 0, math.floor(M.LOOK_M / 0.1) do       -- (along the ray: the first point inside its walls)
        local q = pos + dir * (k * 0.1)
        if q.z >= st.z - 0.5 and q.z <= st.z + st.h and market.inPolygon(st.outline, q.x, q.y) then
          t = k * 0.1
          break
        end
      end
    else
      local f = st.fwd
      local side = f:cross(vec3(0, 0, 1))
      local p = pos - st.pos
      local o = { p:dot(side), p:dot(f), p.z }
      local d = { dir:dot(side), dir:dot(f), dir.z }
      local lo = { -M.STALL_HALF[1], -M.STALL_HALF[2], 0 }
      local hi = { M.STALL_HALF[1], M.STALL_HALF[2], M.STALL_H }
      local t0, t1 = 0, M.LOOK_M
      for k = 1, 3 do                                  -- (the box's three pairs of sides: where the ray is between)
        if math.abs(d[k]) < 1e-9 then
          if o[k] < lo[k] or o[k] > hi[k] then t0 = math.huge end
        else
          local a, b = (lo[k] - o[k]) / d[k], (hi[k] - o[k]) / d[k]
          if a > b then a, b = b, a end
          t0, t1 = math.max(t0, a), math.min(t1, b)
        end
      end
      if t0 <= t1 then t = t0 end
    end
    if t and (not bestT or t < bestT) then best, bestT = st.site, t end
  end
  return best, bestT
end

-- BeamNG.Earth moved its origin: the stalls moved to their places in the new frame at once.
function M.rebased(player) M.update(0, player, true) end

-- BeamNG.Earth teleported you: the stalls here are far behind, and so is the road you came by.
function M.teleported()
  for id in pairs(shown) do unshow(id) end
  bake()
  pending, crumbs = nil, {}
end

-- Forget them (the level went, its objects with it).
function M.forget()
  objs, shown, spots, pending, crumbs, updateAt, blds = {}, {}, nil, nil, {}, 0, {}
  baked, solid = true, {}
end

-- Take the stalls out of the world (the extension unloaded: they come back on the next load).
function M.clear()
  for id in pairs(shown) do unshow(id) end
  bake()
  M.forget()
end

return M
