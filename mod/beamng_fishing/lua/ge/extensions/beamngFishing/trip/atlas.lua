-- A trip's road and places on BeamNG.Earth (route.lua does it on a map with an end). The country is real and only what's round you is loaded, so the stops come from
-- beamngEarth_api: towns with their real names, one 4 to 14 km after the other, away from where you began; the last one by water if there is a marina, a beach, a campsite near it.
-- A stop is a point on the globe until you come near; then it's put on the road there (settle). And whatever a trip remembers as x, y, z is kept as lat, lon, h in its file,
-- and carried along when the world's origin moves (points, pack, unpack, moved).
-- The rules are pure (tests/test_atlas.lua).
local M = {}

M.LEG_KM = { 4, 14 }        -- km as the crow flies from one stop to the next: best between these
M.TURN = 75                 -- degrees the road may turn from one leg to the next
M.ASK_M = 26000             -- m round you towns are asked for, for each leg more:
M.ASK_LEG_M = 13000
M.WATER_M = 3000            -- m from the last town a place by water is looked for
M.WATER = { 'marina', 'beach', 'boat_launch', 'pier', 'lake', 'campground', 'rv_park', 'boat_rental', 'boat_*', 'national_park', 'state_park', 'park' }
M.WATER_RANK = { marina = 6, beach = 6, boat_launch = 6, pier = 5, lake = 6, boat_rental = 4, campground = 3, rv_park = 2 }
M.NEAR_M = 380              -- m: a stop this near is put on its road
M.SPEECH = { town = 1.2, village = 1.3, hamlet = 1.1, city = 0.7, megacity = 0.3 }   -- how gladly each kind is driven to (class)

------------------------------------------------------------------------------------------
-- the rules (pure)

local R = 6371000
-- m from a to b ({ lat, lon }), and the way there (degrees from north).
function M.way(a, b)
  local la, lb = math.rad(a.lat), math.rad(b.lat)
  local dlat, dlon = lb - la, math.rad(b.lon - a.lon)
  local h = math.sin(dlat / 2) ^ 2 + math.cos(la) * math.cos(lb) * math.sin(dlon / 2) ^ 2
  local y, x = math.sin(dlon) * math.cos(lb), math.cos(la) * math.sin(lb) - math.sin(la) * math.cos(lb) * math.cos(dlon)
  return 2 * R * math.asin(math.min(1, math.sqrt(h))), math.deg(math.atan2(y, x)) % 360
end

local function turn(a, b) return math.abs((a - b + 180) % 360 - 180) end

-- A row of towns to drive to: start { lat, lon, name }, towns: the api's ({ name, lat, lon, class, population } ...), legs of them, rand() -> 0..1. Returns { start, stops = { { name, lat, lon, m } ... }, m }
-- (m: about as the road goes), or nil: no towns.
function M.chain(start, towns, legs, rand)
  local seen, stops, sum = { [start.name or ''] = true }, {}, 0
  local at, heading = start, nil
  for _ = 1, legs do
    local best, bestS, bestD, bestW
    for _, t in ipairs(towns) do
      if t.name and t.name ~= '' and not seen[t.name] and (t.class or '') ~= '' then
        local d, w = M.way(at, t)
        local km = d / 1000
        local from = M.way(start, t) / 1000
        if km > 1.5 and km < M.LEG_KM[2] * 1.8 then
          local s = (M.SPEECH[t.class] or 1) * 6 - math.max(0, M.LEG_KM[1] - km) * 3 - math.max(0, km - M.LEG_KM[2]) * 1.5 + rand() * 5 + math.min(from, 60) * 0.25
          if heading then s = s - math.max(0, turn(w, heading) - M.TURN) * 0.25 end
          if not bestS or s > bestS then best, bestS, bestD, bestW = t, s, d, w end
        end
      end
    end
    if not best then break end
    seen[best.name] = true
    local m = bestD * 1.3
    stops[#stops + 1] = { name = best.name, lat = best.lat, lon = best.lon, m = m, kind = best.class }
    sum, at, heading = sum + m, best, bestW
  end
  return #stops > 0 and { start = start, stops = stops, m = sum } or nil
end

-- The best place by water of an api.places answer ({ name, category, lat, lon } ...), or nil.
function M.shore(places)
  local best, bestS
  for i, p in ipairs(places or {}) do
    local s = p.name and p.name ~= '' and (M.WATER_RANK[p.category] or (p.name:lower():find('lake') or p.name:lower():find('river') or p.name:lower():find('beach')) and 3)
    if s then
      s = s - i * 0.05
      if not bestS or s > bestS then best, bestS = p, s end
    end
  end
  return best
end

-- Every point a trip's state (career.lua's) remembers: the tables that have x, y, z in them.
function M.points(state)
  local out = {}
  local function add(p) if type(p) == 'table' and (p.x or p.lat) then out[#out + 1] = p end end
  local r = state.road
  if r then
    add(r.start)
    for _, s in ipairs(r.stops or {}) do add(s) add(s.tin) end
  end
  for _, u in ipairs(state.units or {}) do add(u) add(u.case) end
  for _, e in ipairs(state.lying or {}) do add(e) end
  add(state.me)
  for _, rec in pairs(state.mine or {}) do add(rec.at) end
  return out
end

-- Before it's written: lat, lon, h beside x, y, z. toGeo(x, y, z) -> lat, lon, h.
function M.pack(state, toGeo)
  for _, p in ipairs(M.points(state)) do
    if p.x then
      local lat, lon, h = toGeo(p.x, p.y, p.z)
      if lat then p.lat, p.lon, p.h = lat, lon, h end
    end
  end
end

-- After it's read: x, y, z of this world's frame. toGame(lat, lon, h) -> x, y, z.
function M.unpack(state, toGame)
  for _, p in ipairs(M.points(state)) do
    if p.lat then
      local x, y, z = toGame(p.lat, p.lon, p.h or 0)
      if x then p.x, p.y, p.z = x, y, z end
    end
  end
end

-- The world's origin moved: carried along. fromOld(x, y, z) -> x, y, z.
function M.moved(state, fromOld)
  for _, p in ipairs(M.points(state)) do
    if p.x then
      local x, y, z = fromOld(p.x, p.y, p.z)
      if x then p.x, p.y, p.z = x, y, z end
    end
  end
end

------------------------------------------------------------------------------------------
-- the game

local function api()
  local a = rawget(_G, 'beamngEarth_api')
  return a and a.version and a.version() == 1 and a or nil
end

function M.here() return rawget(_G, 'getCurrentLevelIdentifier') and getCurrentLevelIdentifier() == 'beamng_earth' end

-- Can a road be asked for? true, or false and why.
function M.can()
  local a = api()
  if not (a and a.has('towns') and a.has('transform')) then return false, 'This BeamNG.Earth is too old for the road' end
  if not a.ready() then return false, 'The world is still loading' end
  return true
end

-- A road from where you are: done(road) (chain's, its start named after the place), or done(nil, why). It takes a second or a few.
function M.ask(legs, rand, done)
  local a = api()
  local p = a and a.pose()
  if not p then return done(nil, 'The world is still loading') end
  local place = a.has('place') and a.place()
  local start = { lat = p.lat, lon = p.lon, h = p.alt, x = p.x, y = p.y, z = p.z, name = type(place) == 'table' and (place.town or place.name or place.city) or nil }
  local ok, err = a.towns(p.lat, p.lon, { radius = math.min(150000, M.ASK_M + legs * M.ASK_LEG_M), limit = 400 }, function(r)
    local road = M.chain(start, r and r.towns or {}, legs, rand)
    if not road then return done(nil, 'No towns known round here yet: drive a little, then try again') end
    local last = road.stops[#road.stops]
    -- (a word with the map about water there; without an answer the town will do)
    local sent = a.has('places') and a.places(last.lat, last.lon, { radius = M.WATER_M, categories = M.WATER, limit = 60 }, function(q)
      if road.told then return end
      if q and q.pending and not (q.places and q.places[1]) then return end
      road.told = true
      local s = M.shore(q and q.places)
      if s then last.name, last.lat, last.lon, last.wet = s.name, s.lat, s.lon, true end
      done(road)
    end)
    if not sent then done(road) end
  end)
  if not ok then done(nil, err or 'The map does not answer') end
end

-- A stop near you onto its road (map: the game's): its x, y, z from now on. True when it is.
function M.settle(stop, pos)
  local a = api()
  if stop.settled or not a then return stop.settled == true end
  local x, y, z = a.toGame(stop.lat, stop.lon, stop.h or 0)
  if not x then return false end
  stop.x, stop.y, stop.z = x, y, stop.z or z
  if (x - pos.x) ^ 2 + (y - pos.y) ^ 2 > M.NEAR_M ^ 2 then return false end
  local g = a.groundHeight and a.groundHeight(x, y)
  local n1, n2 = map.findClosestRoad(vec3(x, y, g or pos.z), 350)
  local nodes = map.getMap().nodes
  local n = n1 and nodes[n1]
  local m = n2 and nodes[n2]
  if n and m and (vec3(m.pos) - vec3(x, y, m.pos.z)):length() < (vec3(n.pos) - vec3(x, y, n.pos.z)):length() then n = m end
  if not n then return false end
  stop.x, stop.y, stop.z, stop.settled = n.pos.x, n.pos.y, n.pos.z, true
  stop.lat, stop.lon, stop.h = a.toGeo(stop.x, stop.y, stop.z)
  return true
end

function M.toGeo(x, y, z) local a = api() if a then return a.toGeo(x, y, z) end end
function M.toGame(lat, lon, h) local a = api() if a then return a.toGame(lat, lon, h) end end
function M.fromOld(x, y, z) local a = api() if a and a.fromOldFrame then return a.fromOldFrame(x, y, z) end end
-- You (in what you sit in) to a place far off, as its map's Go does it: true, or false and why. You're set down there some seconds later (onBeamNGEarthTeleported).
function M.go(p) local a = api() if a and a.has('teleport') and p.lat then return a.teleport(p.lat, p.lon, p.name) end return false, 'No way there' end
function M.gps(p) local a = api() if a and a.has('gps') and p.lat then return a.gpsSet(p.lat, p.lon, p.name) end return false, 'No GPS' end

return M
