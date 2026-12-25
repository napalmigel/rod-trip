-- A trip's road and places on BeamNG.Earth (route.lua does it on a map with an end). The country is real and only what's round you is loaded, so the stops come from
-- beamngEarth_api: towns, villages, a city's quarters, petrol stations with their real names, one some 3 to 9 km by road after the other, away from where you began; the last one by water if
-- there is a marina, a beach, a campsite near it. Every way is asked for first (plan): BeamNG.Earth's own GPS plans it, with its km; what only a ferry reaches, what no road goes to, what
-- lies round a bay is struck out, and the road is planned anew without it. Where a country is empty the next place is farther, and the phone says how far.
-- A stop is a point on the globe until you come near; then it's put on the road there (settle). And whatever a trip remembers as x, y, z is kept as lat, lon, h in its file,
-- and carried along when the world's origin moves (points, pack, unpack, moved).
-- The rules are pure (tests/test_atlas.lua).
local M = {}

M.LEG_KM = { 3, 9 }         -- km by road from one stop to the next: best between these
M.FAR_KM = 60               -- ... and as the crow flies never more than this
M.ROAD_KM = 45              -- km: a road that's this long gets no more legs (an empty country's: two or one)
M.BEND = 1.35               -- a road is about so many times as long as the crow's way, till it's known
M.WINDING = 3.2             -- a way so many times as long as the crow's, and longer than a good leg, goes round something: not there
M.SLACK_M = 60              -- m the end of a leg may be off along the line
M.OFF_M = 400               -- m from a place the road to it ends, at most: farther, no road goes there
M.SHORT = 6                 -- how much less a place is wanted for each km it's too near (LEG_KM)
M.AWAY = 0.5                -- how much more for each km it's farther from where you began
M.BACK_M = 1200             -- m of the same road back: more, and the place is at the end of it
M.SHUN = 8                  -- how much less a place is wanted that lies by one no road goes to
M.ASKS = 10                 -- ways are asked for at most so often for one road
M.TURN = 75                 -- degrees the road may turn from one leg to the next
M.RINGS = { 12000, 26000, 60000 }     -- m round you towns are asked for, one after the other: an answer has the 400 largest, and round a town in a full country the villages wouldn't be among them
M.THIN = 1.5                -- a first leg so many times a good one's length, while not all the towns round there are known yet: asked again in a while (road.thin)
M.FERRY_MS = 3.4            -- m/s: a way that takes longer than so, on the whole, has a ferry in it (when the GPS doesn't say how one travels)
M.ANSWER_S = 14             -- s an answer is waited for
M.STATIONS_KM = 25          -- km round you petrol stations are asked for: stops, too
M.WATER_M = 3000            -- m from the last town a place by water is looked for
M.WATER = { 'marina', 'beach', 'boat_launch', 'pier', 'lake', 'campground', 'rv_park', 'boat_rental', 'boat_*', 'national_park', 'state_park', 'park' }
M.WATER_RANK = { marina = 6, beach = 6, boat_launch = 6, pier = 5, lake = 6, boat_rental = 4, campground = 3, rv_park = 2 }
M.NEAR_M = 380              -- m: a stop this near is put on its road
M.SPEECH = { town = 1.2, village = 1.3, hamlet = 1.1, city = 0.7, megacity = 0.3, station = 0.95, quarter = 0.8 }   -- how gladly each kind is driven to (class; quarter: a city's)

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

local function same(p) return string.format('%s@%.3f,%.3f', p.name or '', p.lat, p.lon) end
-- (how a way from one place to another is remembered)
local function way(a, b) return same(a) .. '>' .. same(b) end

-- A row of places to drive to: start { lat, lon, name }, places: { name, lat, lon, class } ... (the api's towns; a station's class is 'station'), legs of them, rand() -> 0..1.
-- known: what has been asked already: { [way] = m by road, or false: there's no going there, bend = how winding the roads are here, dead = { [place] = the road ends there } }; dice: each place's own luck, kept from one plan to the next; bad: places no
-- road was found to (all may be nil).
-- Returns { start, stops = { { name, lat, lon, m, sure (that m is the road's own), kind } ... }, m }, or nil: nowhere to go.
function M.chain(start, places, legs, rand, known, dice, bad)
  known, dice = known or {}, dice or {}
  local bend, dead = known.bend or M.BEND, known.dead or {}
  local seen, stops, sum = { [start.name or ''] = true }, {}, 0
  local at, heading = start, nil
  for i = 1, legs do
    local best, bestS, bestM, bestW, bestSure
    for _, t in ipairs(places) do
      if t.name and t.name ~= '' and not seen[t.name] then
        local d, w = M.way(at, t)
        local m = known[way(at, t)]
        if m ~= false and d > 1200 and d < M.FAR_KM * 1000 then
          local km = (m or d * bend) / 1000
          local id = same(t)
          dice[id] = dice[id] or rand()
          local s = (M.SPEECH[t.class ~= '' and t.class or 'quarter'] or 1) * 6 - math.max(0, M.LEG_KM[1] - km) * M.SHORT - math.max(0, km - M.LEG_KM[2]) * 1.5 + dice[id] * 5
            + math.min(M.way(start, t) / 1000, 60) * M.AWAY
          -- (one road in and the same one out: a good end, a poor stop on the way)
          if dead[id] and i < legs then s = s - M.SHUN end
          if heading then s = s - math.max(0, turn(w, heading) - M.TURN) * 0.25 end
          -- (near one that can't be driven to: the same island, most likely)
          for _, b in ipairs(m == nil and bad or {}) do if M.way(t, b) < 0.7 * M.way(at, b) then s = s - M.SHUN break end end
          if not bestS or s > bestS then best, bestS, bestM, bestW, bestSure = t, s, m or d * bend, w, m ~= nil end
        end
      end
    end
    if not best or #stops > 0 and sum + bestM > M.ROAD_KM * 1000 then break end
    seen[best.name] = true
    stops[#stops + 1] = { name = best.name, lat = best.lat, lon = best.lon, m = bestM, sure = bestSure or nil, kind = best.class }
    sum, at, heading = sum + bestM, best, bestW
  end
  return #stops > 0 and { start = start, stops = stops, m = sum } or nil
end

-- Is that a way to drive? leg: { m (by road), ferry, off (m the road ends from the place) }; d: m as the crow flies.
function M.drivable(leg, d)
  if leg.ferry or not leg.m or leg.m <= 0 then return false end
  if (leg.off or 0) > M.OFF_M then return false end
  return not (leg.m > M.LEG_KM[2] * 1000 and leg.m > M.WINDING * d)
end

-- A road whose every way has been asked for. ask(points, back): the way through these points ({ lat, lon } ..., the first where you start); back(answer): { { m, ferry, off, lat, lon (where
-- the road ends there) } for each leg }, false: there's no way through them, nil: nobody answers. done(road, why): chain's, its stops with the road's own m; when nobody answers the best
-- guess, its stops without `sure`.
function M.plan(start, places, legs, rand, ask, done)
  local known, dice, ends, bad, asked = { dead = {} }, {}, {}, {}, 0
  local crow, road_ = 0, 0                             -- m of what's been asked for, both ways
  local single = false                                 -- (no way through them all: each leg by itself, till the one is found)
  local function learn(a, b, leg)
    local id, d = way(a, b), M.way(a, b)
    known[id] = leg and M.drivable(leg, d) and leg.m or false
    if known[id] then
      crow, road_ = crow + d, road_ + leg.m
      known.bend = math.max(1.1, math.min(2.2, (crow * M.BEND + road_ * 3) / (crow * 4)))
    end
    if not known[id] then bad[#bad + 1] = b elseif leg.lat then ends[id] = { leg.lat, leg.lon } end
  end
  local function finish(road)
    -- (asked out: as far as it's known, one stop at least)
    local n = 0
    for _, s in ipairs(road.stops) do if not s.sure then break end n = n + 1 end
    for i = #road.stops, math.max(1, n) + 1, -1 do road.m = road.m - road.stops[i].m table.remove(road.stops) end
    -- (a place's own road is where one drives to)
    local at = start
    for _, s in ipairs(road.stops) do
      local e = ends[way(at, s)]
      at = { name = s.name, lat = s.lat, lon = s.lon }
      if e then s.lat, s.lon = e[1], e[2] end
    end
    done(road)
  end
  local function step()
    local road = M.chain(start, places, legs, rand, known, dice, bad)
    if not road then return done(nil, 'No towns found nearby: drive on, then try again') end
    local points, open = { start }, nil
    for i, s in ipairs(road.stops) do
      points[i + 1] = s
      if not s.sure then open = open or i end
    end
    if not open or asked >= M.ASKS then return finish(road) end
    asked = asked + 1
    local from, to = 1, #road.stops
    if single then from, to = open, open end
    local list = {}
    for i = from, to + 1 do list[#list + 1] = points[i] end
    ask(list, function(answer)
      if answer == nil then
        for _, s in ipairs(road.stops) do s.sure = nil end
        return done(road)
      end
      if answer == false and to > from then single = true
      else
        for i = from, to do
          local leg, last = answer and answer[i - from + 1], answer and answer[i - from]
          learn(points[i], points[i + 1], leg)
          if leg and last and leg.line and last.line and M.back(last.line, leg.line) > math.max(M.BACK_M, 0.35 * leg.m) then known.dead[same(points[i])] = true end
        end
        if answer == false then single = false end
      end
      step()
    end)
  end
  step()
end

-- m from a point to a line of points ({ lat, lon } each), where on it that is (lat, lon), and how many m along it. (Flat round there: it's some km.) lo, hi: only between
-- so many m along it (nil: anywhere).
function M.along(line, p, lo, hi)
  local kx, ky = math.cos(math.rad(p.lat)) * 111320, 110574
  local best, bLat, bLon, bAlong, bI
  local sum = 0
  for i = 2, #line do
    local ax, ay = (line[i - 1][2] - p.lon) * kx, (line[i - 1][1] - p.lat) * ky
    local bx, by = (line[i][2] - p.lon) * kx, (line[i][1] - p.lat) * ky
    local dx, dy = bx - ax, by - ay
    local l, q = math.sqrt(dx * dx + dy * dy), M.way({ lat = line[i - 1][1], lon = line[i - 1][2] }, { lat = line[i][1], lon = line[i][2] })      -- (as drawn flat round p; its own length)
    if not lo or sum + q >= lo and sum <= hi or lo and i == #line and not best then
      local t = l > 0 and math.max(0, math.min(1, -(ax * dx + ay * dy) / (l * l))) or 0
      if lo and q > 0 then t = math.max(math.min(1, math.max(0, (lo - sum) / q)), math.min(t, math.max(0, (hi - sum) / q))) end
      local d = math.sqrt((ax + t * dx) ^ 2 + (ay + t * dy) ^ 2)
      if not best or d < best then
        best, bAlong, bI = d, sum + t * q, i
        bLat, bLon = line[i - 1][1] + t * (line[i][1] - line[i - 1][1]), line[i - 1][2] + t * (line[i][2] - line[i - 1][2])
      end
    end
    sum = sum + q
  end
  return best, bLat, bLon, bAlong, bI
end

-- m one drives back the way one came: how far the line out stays on the line in, from the place on.
function M.back(into, out)
  local sum = 0
  for i = 2, #out do
    local p = { lat = out[i][1], lon = out[i][2] }
    if (M.along(into, p) or 1e9) > 60 then break end
    sum = sum + M.way({ lat = out[i - 1][1], lon = out[i - 1][2] }, p)
  end
  return sum
end

-- What the GPS answered (its route_result: { points, dist, dur, legs = { { m, s } ... } (with places on the way only), steps = { { leg, type, distance, duration } ... }, error }) for the way
-- through points: plan's answer; nil: none worth it. There's always a way: to a place no road goes to it ends where the last road does, 75 km off for St Kilda. Where one gets on a ferry, and
-- off it, the steps have a 'notification': the way of travelling changes.
function M.read(r, points)
  if type(r) ~= 'table' then return nil end
  local line = type(r.points) == 'table' and r.points or {}
  if #line < 2 or r.error or not tonumber(r.dist) then return nil end
  local out, from, boat = {}, 1, {}
  -- (the line's own length against what the GPS says: where on it a leg ends)
  local long, gone, all = 0, 0, 0
  for i = 2, #line do long = long + M.way({ lat = line[i - 1][1], lon = line[i - 1][2] }, { lat = line[i][1], lon = line[i][2] }) end
  for _, l in ipairs(#points > 2 and type(r.legs) == 'table' and r.legs or {}) do all = all + (tonumber(l[1] or l.dist) or 0) end
  if all <= 0 then all = tonumber(r.dist) end
  for _, s in ipairs(type(r.steps) == 'table' and r.steps or {}) do
    if type(s) == 'table' and s.type == 'notification' then boat[tonumber(s.leg) or 1] = true end
  end
  for i = 2, #points do
    local leg = type(r.legs) == 'table' and r.legs[i - 1] or nil
    local m, secs = tonumber(leg and (leg[1] or leg.dist)), tonumber(leg and (leg[2] or leg.dur))
    if not m and #points == 2 then m, secs = tonumber(r.dist), tonumber(r.dur) end
    if not m then return nil end
    gone = gone + m
    local there = all > 0 and long * gone / all or long
    local off, lat, lon, _, at = M.along(line, points[i], math.min(there, long) - M.SLACK_M, there + M.SLACK_M)
    if not off then return nil end
    local piece = {}
    for k = from, math.max(from, (at or from) - 1) do piece[#piece + 1] = line[k] end
    piece[#piece + 1] = { lat, lon }
    from = at or from
    out[#out + 1] = { m = m, line = piece, off = off, lat = lat, lon = lon, ferry = boat[i - 1] or type(r.steps) ~= 'table' and secs and secs > 0 and m > 1500 and m / secs < M.FERRY_MS or nil }
  end
  return out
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
  for _, o in ipairs(state.orders or {}) do add(o.at) add(o.spot) end
  for _, s in pairs(state.stands or {}) do add(s.spot) end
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

-- Where you are, in a word or two.
function M.name()
  local a = api()
  local p = a and a.has('place') and a.place()
  if type(p) ~= 'table' or not (p.place or p.region) then return nil end
  return p.place and p.region and p.place .. ', ' .. p.region or p.place or p.region
end

-- ... and in which country: 'Wallerstein, Germany'.
function M.place()
  local a = api()
  local p = a and a.has('place') and a.place()
  if type(p) ~= 'table' then return nil end
  local l = {}
  for _, k in ipairs({ 'place', 'region', 'country' }) do if type(p[k]) == 'string' and p[k] ~= '' and p[k] ~= l[1] and not (k == 'region' and l[1]) then l[#l + 1] = p[k] end end
  return l[1] and table.concat(l, ', ') or nil
end

-- m from you to a place on the globe ({ lat, lon }), or nil.
function M.farFrom(p)
  local a = api()
  local you = a and a.pose()
  return you and you.lat and p.lat and M.way(you, p) or nil
end

function M.here() return rawget(_G, 'getCurrentLevelIdentifier') and getCurrentLevelIdentifier() == 'beamng_earth' end

-- Can a road be asked for? true, or false and why.
function M.can()
  local a = api()
  if not (a and a.has('towns') and a.has('transform')) then return false, 'Update BeamNG.Earth: this version is too old' end
  if not a.ready() then return false, 'World still loading' end
  return true
end

-- Questions that wait for their answer: { take = fn() -> the answer or nil, back = fn(answer), till }.
local waiting = {}
local routeId = 7100000     -- (far from the ids of its own GPS)
local function await(take, back) waiting[#waiting + 1] = { take = take, back = back, till = os.clockhp() + M.ANSWER_S } end
function M.update()
  for i = #waiting, 1, -1 do
    local w = waiting[i]
    local ok, r = pcall(w.take)
    if not ok or r ~= nil or os.clockhp() > w.till then
      table.remove(waiting, i)
      w.back(ok and r or nil)
    end
  end
end

-- The way through these points by BeamNG.Earth's own planner, without its GPS being set and nothing fetched ahead for it: back(plan's answer).
function M.route(points, back)
  local core = rawget(_G, 'beamngEarth_core')
  local ok, net = pcall(require, 'beamngEarth/net')
  if not (core and core.takeRoute and ok and type(net) == 'table' and net.send) then return back(nil) end
  routeId = routeId + 1
  local id, a, z, via = routeId, points[1], points[#points], nil
  for i = 2, #points - 1 do via = via or {} via[#via + 1] = { points[i].lat, points[i].lon } end
  local sent, went = pcall(net.send, { type = 'route', id = id, lat0 = a.lat, lon0 = a.lon, lat1 = z.lat, lon1 = z.lon, via = via, download = 'off' })
  if not sent or went == false then return back(nil) end
  await(function() return core.takeRoute(id) end, function(r)
    M.lastRoute = r
    back(M.read(r, points))
  end)
end

-- Petrol stations round a point, as places for a road: back({ { name, lat, lon, class = 'station' } ... }).
local function stations(lat, lon, back)
  local f = rawget(_G, 'beamngEarth_finder')
  local id = f and f.send and f.take and f.send(lat, lon, M.STATIONS_KM, { 'fuel' }, 'near')
  if not id then return back({}) end
  await(function() return f.take(id) end, function(r)
    local out = {}
    for _, e in ipairs(type(r) == 'table' and type(r.items) == 'table' and r.items or {}) do
      if type(e.name) == 'string' and e.name ~= '' and tonumber(e.lat) and tonumber(e.lon) then out[#out + 1] = { name = M.plain(e.name), lat = e.lat, lon = e.lon, class = 'station' } end
    end
    back(out)
  end)
end

-- The last stop by water, if there's some near it that a road goes to: back().
local function toWater(road, back)
  local a = api()
  local last, before = road.stops[#road.stops], road.stops[#road.stops - 1] or road.start
  local told = false
  local sent = a.has('places') and a.places(last.lat, last.lon, { radius = M.WATER_M, categories = M.WATER, limit = 60 }, function(q)
    if told or q and q.pending and not (q.places and q.places[1]) then return end
    told = true
    local s = M.shore(q and q.places)
    if not s then return back() end
    M.route({ before, s }, function(answer)
      local leg = answer and answer[1]
      if leg and M.drivable(leg, (M.way(before, s))) and leg.m < 2 * M.LEG_KM[2] * 1000 then
        road.m = road.m - last.m + leg.m
        last.name, last.lat, last.lon, last.m, last.sure, last.wet = s.name, leg.lat, leg.lon, leg.m, true, true
      end
      back()
    end)
  end)
  if not sent then return back() end
  await(function() return told or nil end, function(done) if not done then told = true back() end end)
end

-- A road from where you are: done(road) (chain's, its start named after the place), or done(nil, why). It takes a second or a few: every way in it is asked for. from: { lat, lon, name },
-- when it isn't from where you are.
function M.ask(legs, rand, done, from)
  local a = api()
  local p = a and a.pose()
  if not p then return done(nil, 'World still loading') end
  local place = not from and a.has('place') and a.place()
  local start = from or { lat = p.lat, lon = p.lon, h = p.alt, x = p.x, y = p.y, z = p.z, name = type(place) == 'table' and (place.place or place.town or place.name) or nil }
  local places, had, complete = {}, {}, true
  local function add(l) for _, t in ipairs(l) do if tonumber(t.lat) and not had[same(t)] then had[same(t)] = true places[#places + 1] = t end end end
  local function planned()
    stations(start.lat, start.lon, function(more)
      add(more)
      M.plan(start, places, legs, rand, M.route, function(road, why)
        if not road then return done(nil, why) end
        road.thin = not complete and road.stops[1].m > M.THIN * M.LEG_KM[2] * 1000 or nil
        toWater(road, function() done(road) end)
      end)
    end)
  end
  local function ring(i)
    if not M.RINGS[i] then return planned() end
    local ok, err = a.towns(start.lat, start.lon, { radius = M.RINGS[i], limit = 400 }, function(r)
      add(r and r.towns or {})
      if i == 2 then complete = r ~= nil and r.complete == true end        -- (the widest is hardly ever whole)
      ring(i + 1)
    end)
    if not ok then if #places > 0 then planned() else done(nil, err or 'Map data not available') end end
  end
  ring(1)
end

-- How far it is to a stop by road, from where you are: m, or nil while nobody knows. Asked for now and then, when somebody looks (the phone).
M.LEFT_S, M.LEFT_M = 20, 250     -- asked again after so many s and m
local left = {}              -- { stop, m, t, x, y, asked }
function M.left(stop, pos)
  local a = api()
  if not (a and stop and stop.lat and pos) then return nil end
  local now = os.clockhp()
  if left.stop ~= stop then left = { stop = stop } end
  local moved = not left.x or (left.x - pos.x) ^ 2 + (left.y - pos.y) ^ 2 > M.LEFT_M ^ 2
  if not left.asked and moved and now - (left.t or -1e9) > (left.m and M.LEFT_S or 0) then
    local lat, lon = a.toGeo(pos.x, pos.y, pos.z)
    if lat then
      local mine = left
      mine.asked, mine.t, mine.x, mine.y = true, now, pos.x, pos.y
      M.route({ { lat = lat, lon = lon }, stop }, function(answer)
        mine.asked = false
        if answer and answer[1] then mine.m = answer[1].m end
      end)
    end
  end
  return left.m
end

-- A stop near you onto its road (map: the game's; roads: they are this place's): its x, y, z from now on, till then about where it is. True when it is.
function M.settle(stop, pos, roads)
  local a = api()
  if stop.settled or not a then return stop.settled == true end
  local x, y, z = a.toGame(stop.lat, stop.lon, stop.h or 0)
  if not x then return false end
  stop.x, stop.y, stop.z = x, y, stop.z or z
  if roads == false or (x - pos.x) ^ 2 + (y - pos.y) ^ 2 > M.NEAR_M ^ 2 then return false end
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

-- A shop's name as one would write it: 'EWEN'S GARAGE LTD' isn't shouted. Pure.
function M.plain(name)
  name = tostring(name or ''):gsub('^%s+', ''):gsub('%s+$', '')
  if name == '' then return 'Gas station' end
  if name:find('%l') or #name < 5 then return name end
  return (name:lower():gsub('(%a)([%w\']*)', function(a, b) return a:upper() .. b end))
end

-- The petrol pumps of BeamNG.Earth's real stations round you, as its map gives them to the game (not in the level's own file, where a level's are): { { x, y, z, name, key (that
-- station's own: names come in chains) } ... }. electric: the posts that charge a car instead.
function M.pumps(electric)
  local pois = rawget(_G, 'gameplay_rawPois')
  local out = {}
  for _, e in ipairs(pois and pois.getRawPoiListByLevel and pois.getRawPoiListByLevel('beamng_earth') or {}) do
    local s = type(e.data) == 'table' and e.data.type == 'gasStation' and e.data.facility
    local power = false
    for _, k in ipairs(s and s.energyTypes or {}) do power = power or k == 'electricEnergy' end
    for _, pair in ipairs(s and power == (electric == true) and s.pumps or {}) do
      local o = scenetree.findObject(pair[1])
      local q = o and o:getPosition()
      if q then out[#out + 1] = { x = q.x, y = q.y, z = q.z, name = M.plain(s.name), key = tostring(e.id) } end
    end
  end
  return out
end

-- The real ones that sell cars, round you: { { id, name, lat, lon } ... }, as far as they're known; asked for anew when you've come DEALERS_M farther.
M.DEALERS, M.DEALERS_M = { 'car_dealer', 'used_car_dealer', 'auto_dealer' }, 4000
local dealers, dealersAt = {}, nil
function M.dealers(pos)
  local a = api()
  if not (a and a.has('places') and pos) then return dealers end
  if dealersAt and (dealersAt.x - pos.x) ^ 2 + (dealersAt.y - pos.y) ^ 2 < M.DEALERS_M ^ 2 then return dealers end
  dealersAt = { x = pos.x, y = pos.y }
  local lat, lon = a.toGeo(pos.x, pos.y, pos.z)
  if not lat then return dealers end
  pcall(a.places, lat, lon, { radius = 3 * M.DEALERS_M, categories = M.DEALERS, limit = 30 }, function(q)
    if q and q.pending and not (q.places and q.places[1]) then return end
    local l = {}
    for _, p in ipairs(q and q.places or {}) do
      if p.lat and p.name and p.name ~= '' and tostring(p.category):find('dealer') then l[#l + 1] = { id = 'dealer:' .. tostring(p.id or p.name), name = M.plain(p.name), lat = p.lat, lon = p.lon } end
    end
    if #l > 0 then dealers = l end
  end)
  return dealers
end
function M.dealersMoved() dealersAt = nil end

function M.toGeo(x, y, z) local a = api() if a then return a.toGeo(x, y, z) end end
function M.toGame(lat, lon, h) local a = api() if a then return a.toGame(lat, lon, h) end end
function M.fromOld(x, y, z) local a = api() if a and a.fromOldFrame then return a.fromOldFrame(x, y, z) end end
-- You (in what you sit in) to a place far off, as its map's Go does it: true, or false and why. You're set down there some seconds later (onBeamNGEarthTeleported).
function M.go(p) local a = api() if a and a.has('teleport') and p.lat then return a.teleport(p.lat, p.lon, p.name) end return false, "Can't travel there" end
function M.gps(p) local a = api() if a and a.has('gps') and p.lat then return a.gpsSet(p.lat, p.lon, p.name) end return false, 'No GPS here' end
function M.gpsOff() local a = api() if a and a.has('gps') and a.gpsClear then return a.gpsClear() end return false end

return M
