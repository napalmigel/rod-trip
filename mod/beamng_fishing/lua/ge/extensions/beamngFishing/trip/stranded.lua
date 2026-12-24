-- Stranded (docs/trip/design.md §7): the way out of everything. Whoever still drives takes you, and what's on your back, to the nearest place that can help; the car stays where it is, as it
-- is, with what's in it. Time gnaws at it a little. At that place stands a loan: somebody's old runabout with a rope and an empty can in it, for going back.
-- For the others (ctx.area('world').stranded; the card, the money for the lift and the list of cars left are career.lua's):
--   offer()        { name, x, y, z, q (a car's way there) or lat, lon (on BeamNG.Earth), m, hours }: the nearest place that can help. Never nil while you're on the road
--   lift(o)        true, or false and why. You're set down there in the dark; what's over 60 kg goes into your boot first. It asks nothing: not your charge, not your car, not which way is up
--   going()        a lift is on: true
--   loan()         { name (of the place it goes back to), m (to there), deposit (paid, or nil), home, car (its name), away (m to it) } or nil
-- State (in world.lua's): { loan = { id, home = { x, y, z, geo }, deposit, out }, n, towns = nothing kept }. A left car's own: rec.left = { gone (things taken), kept (how many there were), at (s played), done }.
-- The rules at the top are pure (tests/test_trip_stranded.lua). Every step of a lift is guarded, and it ends by itself: nobody is left in the dark.
local director = require('beamngFishing/trip/director')
local pockets = require('beamngFishing/pockets')
local stow = require('beamngFishing/stow')
local camp = require('beamngFishing/camp')
local spots = require('beamngFishing/trip/spots')
local country = require('beamngFishing/trip/planet')

local M = {}

M.LEAST_M = 140             -- m: a place nearer than this is one you can see: the next one (if there is another)
M.ROAD_M = 600              -- m off, along any road: where you're set down when no place is known
M.W = { station = 1, market = 1, town = 1, spawn = 2.5, camp = 2.5, barn = 4 }     -- how far a kind of place seems (a station helps more than a shore)
M.HOURS = { { 3000, 1 }, { 12000, 2 } }   -- m -> h of the day; farther: 3
M.BACK_KG = pockets.CARRY_KG
M.FLY_S, M.DARK_S = 26, 9   -- s the dark lasts at most: on the planet (its ground must come), else
M.ROAD_S = 16               -- s after you landed that its roads may take to be known; later: the runabout is looked for once they are, ...
M.LATE_S = 150              -- s ... so long,
M.LATE_M = { 18, 90 }       -- m: ... and stands this far off
M.SETTLE_S = 1.4            -- s the loan gets to come to rest before it's light
-- What you hear in the dark: his door, by the game's own recordings (an old van's): opened, shut; at the place again.
M.DOOR = { open = 'event:>Vehicle>Latches>Door>80s_03_open', shut = 'event:>Vehicle>Latches>Door>80s_03_close' }
M.DOOR_S = 0.8              -- s from the one to the other
M.LOAN_NEAR_M = 90          -- m from the place its loan may stand
M.PLANTS_M = 4.2            -- m round the loan: no bushes there, if it can be
M.HOME_M = 30               -- m from where it stood: brought back
M.DEPOSIT = 15              -- $
M.GIVEN_UP_M = 1500         -- m from you: somebody has fetched it
M.LOANS = { { id = 'pigeon', w = 3, name = 'Ibishu Pigeon', config = 'base', year = 1984 }, { id = 'covet', w = 3, name = 'Ibishu Covet', config = 'DX_M', year = 1988 },
  { id = 'miramar', w = 2, name = 'Ibishu Miramar', config = 'base_M', year = 1966 }, { id = 'autobello', w = 2, name = 'Autobello Piccolina', year = 1963 } }
-- Time at a car left behind
M.GNAW_S = { 2700, 7200, 14400 }   -- s of play after you left it: somebody was there (give or take a third)
M.SHARE = 1 / 3             -- of what lay in it goes at most
M.SAFE_M = 70               -- m from a place with a name nobody touches it
M.KEEPS = { jack = true, unbolter = true, stitcher = true, reactor = true, oiler = true, sealant = true, debender = true, towrope = true, jerrycan = true, carbattery = true, part = true, torch = true }      -- what you can't go on
                            -- without stays (a can's petrol may go)
M.LEAVES = { 'beer', 'mug', 'cigar', 'mustard', 'vest', 'hubcap' }

------------------------------------------------------------------------------------------
-- the rules (pure)

function M.hours(m)
  for _, e in ipairs(M.HOURS) do if m < e[1] then return e[2] end end
  return 3
end

local function flat(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end

-- The place to be taken to: places { { name, x, y, z, kind } ... }. Returns it and m to it, or nil: none.
function M.best(pos, places)
  local best, bestS, bestD
  for pass = 1, 2 do                                    -- (one you can see already only if there's no other)
    for _, p in ipairs(places) do
      local d = flat(p, pos)
      local s = d * (M.W[p.kind] or 5)
      if (pass == 2 or d >= M.LEAST_M) and d > 25 and (not bestS or s < bestS) then best, bestS, bestD = p, s, d end
    end
    if best then break end
  end
  return best, bestD
end

-- A point of a road some way off (nodes: the game's graph): nearest to ROAD_M from you, else whatever road there is; nil: there's none.
function M.roadPoint(pos, nodes)
  local best, bestS
  for id, n in pairs(nodes or {}) do
    if n.pos then
      local d = flat(n.pos, pos)
      local s = math.abs(d - M.ROAD_M) + (d < 60 and 1e5 or 0)
      if not bestS or s < bestS or (s == bestS and tostring(id) < tostring(best.id)) then best, bestS = { id = id, x = n.pos.x, y = n.pos.y, z = n.pos.z, radius = n.radius }, s end
    end
  end
  return best, best and flat(best, pos) or nil
end

-- What goes off your back: list { { kg, ... } ... }, over: kg too much. The heaviest first, no more than needed.
function M.unload(list, over)
  local out, all = {}, {}
  for _, e in ipairs(list) do all[#all + 1] = e end
  table.sort(all, function(a, b) return a.kg > b.kg end)
  for _, e in ipairs(all) do
    if over <= 0 then break end
    if e.kg >= 1 then out[#out + 1] = e over = over - e.kg end
  end
  return out
end

-- When somebody comes by a left car for the nth time (s of play after you left it); nil: not again.
function M.when(seed, id, n)
  local s = M.GNAW_S[n]
  return s and s * (0.67 + 0.66 * director.roll(seed, 'gnaw', id, n)) or nil
end

M.GRAMMAR = {
  start_petrol = { '#took_petrol# #why# #left# #close#', '#took_petrol# #left#', '#open# #took_petrol# #close#' },
  start_thing = { '#took# #why# #left# #close#', '#open# #took# #left#', '#took# #left# #close#' },
  open = { 'Hello.', 'It was not locked.', 'Nobody was here, so I decided for both of us.', 'I knocked.', 'I waited ten minutes.' },
  took_petrol = { 'Took the petrol.', 'I needed the petrol, your car did not.', 'The can is lighter now.', 'Your petrol is getting somebody to the coast.', 'Borrowed the petrol. That is a lie, I took it.' },
  took = { 'Took the #thing#.', 'The #thing# is with me now. It is being used.', 'I have #thing.a# now.', 'I needed the #thing#. I looked for you first.', 'The #thing# came along. It wanted to.' },
  why = { 'It is far to the next one.', 'We are three in the van.', 'You would have done the same.', 'It was going to be a cold night.', '' },
  left = { 'Left you the #left_thing#.', 'There is #left_thing.a# in its place.', 'Take the #left_thing#, it is what I had.' },
  close = { 'Sorry.', 'I shut everything again.', 'Nice car otherwise.', 'Thank you, really.', 'The left rear could use some air.', 'Drive carefully.' },
}

-- One visit to a car: things = what lies in it (p.cars[..].things), kept: how many there were when it was left, gone: how many are gone already. o: { seed, key, name(rec) -> its name, have(id) -> is there such gear }.
-- It changes the list; returns { what = 'petrol' | 'thing', name, left, text }, or nil: there was nothing for them.
function M.visit(things, kept, gone, o)
  local options, at = {}, {}
  if gone + 1 <= math.floor(kept * M.SHARE + 1e-9) then
    for i, t in ipairs(things) do
      local r = t.kind == 'gear' and t.rec or nil
      if r and r.id == 'jerrycan' and r.of == 'fuel' and (tonumber(r.l) or 0) >= 1 then
        if not at.petrol then at.petrol = i options[#options + 1] = { id = 'petrol', w = 4 } end
      elseif r and r.id and not M.KEEPS[r.id] and r.kind ~= 'rod' and r.kind ~= 'reel' then
        local id = 'take:' .. tostring(r.id)
        if not at[id] then at[id] = i options[#options + 1] = { id = id, w = 1 } end
      end
    end
  end
  local got = director.pick('gnaw', options, { seed = o.seed, key = o.key, kept = kept, gone = gone })
  if not got then return nil end
  local i, out = at[got.id], {}
  local t = things[i]
  local leaves = {}
  for _, id in ipairs(M.LEAVES) do if (not o.have or o.have(id)) and id ~= t.rec.id then leaves[#leaves + 1] = { id = id } end end
  local leave = director.pick('gnaw_left', leaves, { seed = o.seed, key = o.key })
  out.name = o.name(t.rec)
  if got.id == 'petrol' then
    out.what, t.rec.l, t.rec.kg = 'petrol', 0, nil
  else
    out.what = 'thing'
    table.remove(things, i)
  end
  local rec
  if leave then
    rec = { kind = 'camp', id = leave.id }
    things[#things + 1] = { kind = 'gear', rec = rec }
    out.left = leave.id
  end
  out.text = director.words(M.GRAMMAR, 'start_' .. out.what, { seed = o.seed, key = 'gnaw' .. o.key, vars = { thing = out.name:lower(), left_thing = (rec and o.name(rec) or 'good weather'):lower() } })
  out.text = out.text:gsub('%s+', ' '):gsub('^%s', ''):gsub('%s$', '')
  return out
end

-- Who took you along, said when it's light again. o: { seed, key, hours, place }.
M.RIDE = {
  start = { '#ride# #time#' },
  -- (who drives is one of your own kind: there's nobody else)
  ride = { 'A delivery unit that still has a route. #quiet#', 'A unit with a trailer full of doors. #doors#', 'A school bus, driving itself, on time. #quiet#', 'An electric truck, very quiet, the driver too.', 'Two units and a dog in a hatchback. #two#',
    'A road worker, yellow paint, some of it left. There is no more road work, it goes anyway. #it#', 'A pickup with a sofa on it. You had the sofa. #quiet#', 'A nurse with rubber hands, on its way to nobody. #it#', 'A tractor, for the most part. #it#',
    'A camper with its curtains drawn. #quiet#' },
  quiet = { 'Not a word the whole way.', 'You were asked what you run on, and then not again.', 'The radio was on. There was nothing on it.', '' },
  doors = { 'You learnt a lot about doors.', 'It is looking for the house to go with them.', '' },
  two = { 'You had the boot. The dog did not trust you. Fair.', 'They argued about a map. The dog navigated.', 'The dog sat in front.' },
  it = { 'It asked what you run on. It nodded.', 'It would not take you farther, it had to be back.', 'It slowed down for every sign.', 'It had the radio on. It was off.', 'It talked to you as if you were asleep.', '' },
  time = { '#place#, #hours# later.', '#hours.cap# later: #place#.', 'You were let out at #place#, #hours# later.' },
}
local HOURS = { 'an hour', 'two hours', 'three hours' }
function M.ride(o)
  local s = director.words(M.RIDE, 'start', { seed = o.seed, key = 'ride' .. tostring(o.key), vars = { place = o.place, hours = HOURS[math.max(1, math.min(3, o.hours))] } })
  return (s:gsub('%s+', ' '))
end

------------------------------------------------------------------------------------------
-- the game's side

local cx, world = nil, nil      -- world: world.lua's { state(), planet(), stamp(o), free(rec foot) ... }
local lifting = nil             -- the lift that's on: { o, t0, step = 'dark' | 'flying' | 'landed' | 'settling', at (clockhp), most, read, rec }
local cache = nil               -- the last offer, and when
local towns = nil               -- on BeamNG.Earth: { list, lat, lon, asked }
local slowT = 0

local function clock() return os.clockhp and os.clockhp() or os.clock() end
local function obj(id) return id and be:getObjectByID(id) or nil end
local function try(what, fn, ...)
  local ok, a, b = pcall(fn, ...)
  if not ok and log then log('E', 'beamngFishing', 'stranded, ' .. what .. ': ' .. tostring(a)) end
  return ok, a, b
end
local function career() return cx.area('career') end
local function mine() local c = career() return c and c.mine and c.mine() or {} end
local function st()
  local s = world.state()
  if not s then return nil end
  s.stranded = type(s.stranded) == 'table' and s.stranded or {}
  return s.stranded
end
local function you() return getPlayerVehicle(0) end
-- (career.lua's voice: what else it has to say waits till this is read)
local function say(text, secs)
  local c = career()
  if c and c.dev and c.dev.say then c.dev.say(text, secs) else cx.message(text, secs) end
end

function M.setup(c, w) cx, world = c, w end
M.owed = nil                    -- a runabout still owed to you: { t (s), to (the place's name) }
function M.forget() lifting, cache, towns, slowT, M.owed = nil, nil, nil, 0, nil end
function M.going() return lifting ~= nil end

------------------------------------------------------------------------------------------
-- where to

local function placesHere()
  local out = {}
  local c = career()
  try('the pumps', function() for _, p in ipairs(c and c.pumps and c.pumps() or {}) do out[#out + 1] = { name = p.name, x = p.x, y = p.y, z = p.z, kind = 'station' } end end)
  try('the markets', function()
    for _, s in ipairs(require('beamngFishing/stalls').sites()) do if s.x and not s.lat then out[#out + 1] = { name = s.name, x = s.x, y = s.y, z = s.z or 0, kind = 'market' } end end
  end)
  try('the places', function()
    for _, p in ipairs(c and c.places and c.places() or {}) do
      if p.pos and p.kind ~= 'station' then out[#out + 1] = { name = p.name, x = p.pos.x, y = p.pos.y, z = p.pos.z, kind = p.kind, q = p.q } end
    end
  end)
  return out
end

-- The towns round here, asked of the planet now and then, so that an offer can be made at once.
local function askTowns(pos)
  local api = cx.earth and cx.earth('towns')
  if not (api and api.towns and world.planet()) then return end
  local lat, lon = world.planet().toGeo(pos.x, pos.y, pos.z)
  if not lat then return end
  if towns and (towns.asked and clock() - towns.asked < 20 or towns.list and math.abs(towns.lat - lat) + math.abs(towns.lon - lon) < 0.04) then return end
  towns = { list = towns and towns.list, lat = lat, lon = lon, asked = clock() }
  local of = towns
  try('the towns', api.towns, lat, lon, { radius = 60000, limit = 80 }, function(r)
    if towns ~= of then return end
    towns.asked = nil
    local list = {}
    for _, t in ipairs(type(r) == 'table' and r.towns or {}) do if t.name and t.name ~= '' and tonumber(t.lat) and tonumber(t.lon) then list[#list + 1] = t end end
    if #list > 0 then towns.list = list end
  end)
end

local function townPlaces()
  local out, api = {}, world.planet()
  for _, t in ipairs(api and towns and towns.list or {}) do
    local x, y, z = api.toGame(t.lat, t.lon, 0)
    if x then out[#out + 1] = { name = t.name, x = x, y = y, z = z, kind = 'town', lat = t.lat, lon = t.lon } end
  end
  return out
end

function M.offer()
  local pl = cx.player()
  if not (world.state() and pl) then return nil end
  if cache and clock() - cache.t < 2 then return cache.o end
  local pos, o = pl.pos, nil
  local far = world.planet() and rawget(_G, 'beamngEarth_core') ~= nil
  local p, d = M.best(pos, far and townPlaces() or not world.planet() and placesHere() or {})
  if p then o = { name = p.name, x = p.x, y = p.y, z = p.z, q = p.q, lat = p.lat, lon = p.lon, m = d * 1.3 }
  else
    local ok, r, rd = try('a road', function() return M.roadPoint(pos, map.getMap().nodes) end)
    if ok and r then o = { name = 'The next road', x = r.x, y = r.y, z = r.z, m = rd, road = true }
    else o = { name = 'Dry ground', x = pos.x, y = pos.y, z = pos.z, m = 0, road = true } end
  end
  o.to, o.hours = o.name, M.hours(o.m)
  cache = { t = clock(), o = o }
  return o
end

------------------------------------------------------------------------------------------
-- setting down

-- Dry, level ground with air over it near a point, for somebody to stand on: vec3. It always finds something: at the worst the ground right there.
local function foothold(at, clearM)
  local cars = world.standing and world.standing() or {}
  local function ok(x, y, z)
    local g = spots.level(x, y, z)
    if not g or math.abs(g - at.z) > 14 or spots.ray(x, y, g + 0.2, 0, 0, 1, 2.2) < 2.2 then return nil end
    for _, c in ipairs(cars) do if (c.x - x) ^ 2 + (c.y - y) ^ 2 < (clearM or 3.2) ^ 2 and math.abs(c.z - g) < 4 then return nil end end
    return g
  end
  for ring = 0, 16 do
    local far = ring * (ring < 6 and 1.6 or 4)
    for k = 0, ring == 0 and 0 or 11 do
      local a = k * math.pi / 6 + ring * 0.3
      local x, y = at.x + math.cos(a) * far, at.y + math.sin(a) * far
      local g = ok(x, y, at.z + 3) or ok(x, y, at.z + 40)
      if g then return vec3(x, y, g) end
    end
  end
  return vec3(at.x, at.y, spots.ground(at.x, at.y, at.z + 60) or at.z)
end

local function stand(at, look)
  local w = rawget(_G, 'gameplay_walk')
  if not w then return end
  local dir = vec3(look.x, look.y, 0)
  dir = dir:length() > 1e-3 and dir:normalized() or vec3(0, 1, 0)
  local up, pos = vec3(0, 0, 1), at + vec3(0, 0, 0.7)
  local function go()
    -- (out of whatever you sit in, whichever way up it is)
    if not (w.isWalking and w.isWalking()) then w.setWalkingMode(true, pos, quatFromDir(dir, up), true) end
    local v = you()
    if v and v:getJBeamFilename() == 'unicycle' then v:setPositionRotation(pos.x, pos.y, pos.z, 0, 0, 0, 1) end
    if w.setRot then w.setRot(dir, up) end
  end
  require('beamngFishing/trip/doors').move(go)
end

-- How many bushes and trees stand within a car's length of a place (rays go through leaves).
local function plants(p)
  local ok, n = pcall(function() return #core_forest.getForestObject():getData():getItemsCircle(vec3(p.x, p.y, p.z), M.PLANTS_M) end)
  return ok and n or 0
end

-- A place for a car near a point, near and not overgrown: { x, y, z, dx, dy, ux, uy, uz }, or nil.
local function bay(at, fine)
  local best, bestS
  for _, p in ipairs(spots.near(at, M.LOAN_NEAR_M, { roadside = true, lot = true, station = true, yard = true, ['end'] = true, camp = true })) do
    if p.car and not p.inside and (not world.freeAt or world.freeAt(p)) and (not fine or fine(p)) then
      local s = flat(p, at) + 25 * math.min(4, plants(p)) + (p.kind == 'roadside' and 20 or 0)
      if not bestS or s < bestS then best, bestS = p, s end
    end
  end
  if best then return best end
  -- (nothing looked at there yet: beside the nearest road, felt for now)
  local ok, p = try('a road there', function()
    if not country.roads() then return nil end
    local a, b = map.findClosestRoad(at, 200)
    local nodes = map.getMap().nodes
    local A, B = nodes[a], nodes[b]
    if not (A and B) then return nil end
    local dx, dy = B.pos.x - A.pos.x, B.pos.y - A.pos.y
    local l = math.sqrt(dx * dx + dy * dy)
    dx, dy = dx / l, dy / l
    local t = math.max(0, math.min(l, (at.x - A.pos.x) * dx + (at.y - A.pos.y) * dy))
    local half, zz = math.max(A.radius or 3, B.radius or 3), A.pos.z + (B.pos.z - A.pos.z) * t / l
    for _, off in ipairs({ half + 1.9, -half - 1.9, half + 3.2, -half - 3.2, half - 1.2, 1.2 - half }) do
      for _, along in ipairs({ 0, 9, -9, 18, -18, 30, -30 }) do
        local x, y = A.pos.x + dx * (t + along) + dy * off, A.pos.y + dy * (t + along) - dx * off
        local z, ux, uy, uz = spots.carFits(x, y, zz + 2.5, dx, dy)
        local q = z and { x = x, y = y, z = z, dx = dx, dy = dy, ux = ux, uy = uy, uz = uz }
        if q and (not world.freeAt or world.freeAt(q)) and (not fine or fine(q)) then
          local s = math.abs(along) + 25 * math.min(4, plants(q))
          if not bestS or s < bestS then best, bestS = q, s end
          if s == 0 then return q end
        end
      end
    end
    return best
  end)
  return ok and p or nil
end

------------------------------------------------------------------------------------------
-- the loan

local function loanRec()
  local s = st()
  return s and s.loan and mine()[s.loan.id] or nil, s and s.loan or nil
end

-- It's fetched: out of the books, out of the world. Returns what lay in its boot (for the next one's).
local function loanGone()
  local s, things = st(), nil
  local rec = loanRec()
  if rec then
    if rec.vid and obj(rec.vid) then cx.cars.remove(rec) end
    mine()[rec.id] = nil
    local p = cx.P()
    if type(p.cars) == 'table' and p.cars[rec.id] then things, p.cars[rec.id] = p.cars[rec.id].things, nil end
  end
  if s then s.loan = nil end
  return things
end

-- Lies something of yours in it, more than came with it?
local function yoursIn(rec)
  for _, t in ipairs(stow.things(cx.P(), rec.id)) do if not (t.kind == 'gear' and t.rec and (t.rec.id == 'towrope' or t.rec.id == 'jerrycan')) then return true end end
  return false
end

-- A small old car that runs, at a place (bay's).
local function newLoan(p, api, had, to)
  local s = st()
  had = had or s.kept
  s.n = (s.n or 0) + 1
  local seed = (cx.trip() or {}).seed or 1
  local m = director.pick('loan', M.LOANS, { seed = seed, key = 'loan' .. s.n, mem = cx.mem and cx.mem() or nil })
  local r = function(what) return director.roll(seed, 'loan', s.n, what) end
  local wrecks = require('beamngFishing/trip/wrecks')
  local c = wrecks.PAINTS[1 + math.floor(r('paint') * #wrecks.PAINTS)]
  local up = vec3(p.ux or 0, p.uy or 0, p.uz or 1)
  local f = vec3(p.dx, p.dy, 0)
  f = (f - up * f:dot(up)):normalized()
  local q = quatFromDir(f * -1, up)
  local rec = { id = 'lent' .. s.n, model = m.id, config = m.config, name = m.name, full = string.format("%s '%02d", m.name, m.year % 100), year = m.year, owner = 'lent', km = 140000 + math.floor(r('km') * 130000),
    looks = 0.55 + 0.25 * r('looks'), paint = { baseColor = { c[1], c[2], c[3], 1 }, metallic = 0, roughness = 0.7, clearcoat = 0.1, clearcoatRoughness = 0.8 },
    fluids = { fuel = 0.45, oil = 0.7, coolant = 0.9, water = 0.2, battery = 0.85 }, engine = { gasket = false, rings = false, bearings = false }, units = {},
    at = { x = p.x, y = p.y, z = p.z + 0.35, qx = q.x, qy = q.y, qz = q.z, qw = q.w, level = getCurrentLevelIdentifier() } }
  rec.engine.km = rec.km
  if api then world.stamp(rec.at) end
  mine()[rec.id] = rec
  local vid = cx.cars.spawn(rec)
  if not vid then mine()[rec.id] = nil return nil end
  s.kept = nil
  s.loan = { id = rec.id, home = { x = p.x, y = p.y, z = p.z }, to = to }
  if api then world.stamp(s.loan.home) end
  local things, pr = {}, cx.P()
  for _, t in ipairs(had or {}) do t.at, t.slot = nil, nil things[#things + 1] = t end      -- (what lay in the last one)
  for _, id in ipairs(had and {} or { 'towrope', 'jerrycan' }) do if camp.gear(id) then things[#things + 1] = { kind = 'gear', rec = { kind = 'camp', id = id } } end end
  pr.cars = type(pr.cars) == 'table' and pr.cars or {}
  pr.cars[rec.id] = #things > 0 and { name = rec.name, things = things } or nil
  return rec
end

function M.loan()
  local rec, l = loanRec()
  local pl = cx.player()
  if not (rec and pl) then return nil end
  local o = obj(rec.vid)
  local at = o and vec3(o:getPosition()) or rec.at
  return { id = rec.id, name = l.to or 'where it stood', m = flat(l.home, pl.pos), deposit = l.deposit, home = l.home, car = rec.name, away = flat(at, pl.pos) }
end

------------------------------------------------------------------------------------------
-- the lift

-- The car of yours that stays: the one you sit in, else the nearest in reach of your hands (its boot takes what's too much for your back).
local function myCar(pl)
  local best, bestD
  for _, rec in pairs(mine()) do
    local o = obj(rec.vid)
    if o and rec.owner ~= 'lent' then
      local d = (vec3(o:getPosition()) - pl.pos):length()
      if d < 60 and (not bestD or d < bestD) then best, bestD = rec, d end
    end
  end
  return best
end

-- What's over BACK_KG off your back and into the boot. What finds no room there you keep.
local function lighten(rec)
  local p = cx.P()
  local burden = require('beamngFishing/burden')
  local over = burden.total(p) - M.BACK_KG
  local o = rec and obj(rec.vid)
  if over <= 0 or not o then return 0 end
  local list = {}
  for _, e in ipairs(p.pack or {}) do list[#list + 1] = { kg = pockets.mass(p, e.t), pack = e.id } end
  for id, n in pairs(type(p.camp) == 'table' and p.camp or {}) do for _ = 1, tonumber(n) or 0 do list[#list + 1] = { kg = (camp.gear(id) or {}).mass or 0, camp = id } end end
  local car, moved = require('beamngFishing/trunk').car(o), 0
  for _, e in ipairs(M.unload(list, over)) do
    local thing
    if e.pack then thing = pockets.take(p, e.pack)
    else
      local r = camp.setDown(p, e.camp)
      thing = r and { kind = 'gear', rec = r }
    end
    if thing then
      if stow.put(p, rec.id, rec.name, thing, car.room, true) then moved = moved + 1
      elseif e.pack then
        if thing.rec then stow.unlist(p, thing.rec) end
        p.pack[#p.pack + 1] = { id = e.pack, t = thing }
      else require('beamngFishing/profile').take(p, thing.rec.key) end
    end
  end
  return moved
end

-- A car of yours stays behind: from now on time does what it does. (career.lua's day and hour stay in the same table.)
local function leave(rec)
  rec.left = type(rec.left) == 'table' and rec.left or {}
  rec.left.at, rec.left.done, rec.left.gone, rec.left.kept = cx.clock(), 0, 0, #stow.things(cx.P(), rec.id)
end

-- Hands empty, line in, up from the chair, unplugged: whatever you were at.
local function letGo()
  local core = beamngFishing_core
  try('unplug', function() local r = cx.area('robot') if r and r.unplug and r.plugged and r.plugged() then r.unplug(nil, true) end end)
  try('what is in your hands', function()
    if cx.items.carried() and not (core and core.pocket and core.pocket()) then cx.items.drop() end
  end)
  try('the rod', function() if core and core.toggleRod and cx.st().phase ~= 'off' and not cx.st().rest then core.toggleRod() end end)
  try('the chair', function() if core and core.campsite and core.campsite.seated and core.campsite.seated() then core.campsite.stand() end end)
end

local function door(how)
  if not cx.sfx or cx.sfx.enabled == false then return end
  pcall(function() Engine.Audio.playOnce('AudioGui', M.DOOR[how], { volume = 0.7 }) end)
end
-- (each once, when it's due: l.hear = { { at (clock), 'open' | 'shut' } ... })
local function hear(l)
  for i = #l.hear, 1, -1 do
    if clock() >= l.hear[i][1] then door(table.remove(l.hear, i)[2]) end
  end
end

local function finish()
  local l = lifting
  if l then door('shut') end                             -- (and he's off)
  lifting, cache = nil, nil
  if not l then return end
  try('saying so', function()
    local text = l.o.road and (l.o.m > 50 and 'Somebody stopped after all. A road, at least.' or 'You are on dry ground again.') or M.ride({ seed = (cx.trip() or {}).seed or 1, key = math.floor(cx.clock()), hours = l.o.hours, place = l.o.name })
    if l.loan then text = text .. ' There is an old ' .. (l.loan.name:match('%s(.+)$') or l.loan.name) .. ' to borrow: the key is in it, $' .. M.DEPOSIT .. ' while you have it.' end
    if l.lost then text = text .. string.format(' The other one is fetched, your $%d with it.', l.lost) end
    say(text, 14)
  end)
  try('writing it down', function() if cx.touch then cx.touch() end cx.send() end)
end

-- You and the loan, at the place (its ground is there).
local function setDown(at)
  local l = lifting
  local p = l.o.m > 50 and bay(at) or nil
  local where, look
  if p then
    local left = vec3(-p.dy, p.dx, 0)
    where = foothold(vec3(p.x, p.y, p.z) + left * 2.3 + vec3(p.dx, p.dy, 0) * 0.4, 1.4)
    look = vec3(p.x, p.y, p.z) - where
  else where, look = foothold(at), vec3(0, 1, 0) end
  try('setting you down', stand, where, look)
  -- (another place's loan is fetched, once you're out of it: one at a time; its deposit goes with it)
  local s = st()
  l.lost = s and s.loan and s.loan.out and (s.loan.deposit or 0) > 0 and s.loan.deposit or nil
  local _, had = try('the old loan', loanGone)
  if p then
    local ok, rec = try('the loan', newLoan, p, world.planet(), had, not l.o.road and l.o.name or nil)
    l.loan = ok and rec or nil
    try('beside it', stand, where, look)                -- (a car made anew takes the seat, now and then)
  end
  if not l.loan then
    -- (what lay in the last one waits for the next)
    if had and st() then st().kept = had end
    if not p and (not l.o.road or world.planet()) then M.owed = { t = 0, to = not l.o.road and l.o.name or nil } end
  end
  l.step, l.at = 'settling', clock()
  l.hear[#l.hear + 1] = { l.at + M.SETTLE_S - M.DOOR_S, 'open' }
end

-- Off you go: it's dark.
local function go()
  local l = lifting
  if not l then return end
  l.dark = clock()
  letGo()
  try('your back', lighten, l.rec)
  if l.rec then leave(l.rec) end
  try('the hours', function()
    local c = beamngFishing_core and beamngFishing_core.campsite
    if c and c.skip then c.skip(l.o.hours) elseif cx.passTime then cx.passTime(l.o.hours) end
  end)
  local core = rawget(_G, 'beamngEarth_core')
  if l.o.lat and core and core.teleport then
    -- on the planet: the map's own Go, with you on your feet first (or the car would come too), career.lua told to let things be
    try('out of the car', function()
      local v = you()
      if v and v:getJBeamFilename() ~= 'unicycle' then stand(foothold(vec3(v:getPosition()), 3.4), vec3(0, 1, 0)) end
    end)
    local c = career()
    if c then c.stay = true end
    l.step, l.at, l.most = 'flying', clock(), M.FLY_S
    local ok, a = try('the Go', core.teleport, l.o.lat, l.o.lon, nil, { record = false })
    if ok and a ~= false then return end
    if c then c.stay = nil end
    local r, d = M.roadPoint(vec3(cx.player().pos), map.getMap().nodes)
    l.o = r and { name = 'The next road', x = r.x, y = r.y, z = r.z, m = d, hours = l.o.hours, road = true } or l.o
  end
  setDown(vec3(l.o.x, l.o.y, l.o.z))
end

-- Every look of the dark: has it got anywhere? (mode.lua holds the dark while this is true.)
local function hold()
  local l = lifting
  if not l then return false end
  local now = clock()
  hear(l)
  local due = now - (l.dark or l.t0) > l.most
  if l.step == 'landed' then
    local pl = cx.player()
    -- (till they're this place's roads, the map's are those you came from: you'd be put into the air)
    local near = pl and country.roads() and select(2, try('a road here', function() return map.findClosestRoad(vec3(pl.pos), 350) end))
    if pl and (near and now - l.at > 1 or now - l.at > M.ROAD_S or due) then
      local at = vec3(pl.pos)
      if near then
        local n = map.getMap().nodes[near]
        if n and n.pos then at = vec3(n.pos.x, n.pos.y, n.pos.z) end
      end
      try('setting down', setDown, at)
    end
  elseif l.step == 'settling' then
    if now - l.at > M.SETTLE_S then finish() end
  end
  if lifting and due then
    if l.step ~= 'settling' then                       -- (the Go never came: at least to a road here)
      l.o = { name = 'The next road', m = 60, hours = l.o.hours, road = true }
      local pl = cx.player()
      try('setting down at last', setDown, pl and vec3(pl.pos) or vec3(0, 0, 0))
    end
    finish()
  end
  return lifting ~= nil
end

function M.lift(o)
  if lifting then return false, 'A moment' end
  local pl = cx.player()
  if not (world.state() and pl) then return false, 'Not now' end
  o = type(o) == 'table' and (o.x or o.lat) and o or M.offer()
  o.name = o.name or o.to or 'The next road'
  o.m = tonumber(o.m) or 0
  o.hours = tonumber(o.hours) or M.hours(o.m)
  local rec = myCar(pl)
  lifting = { o = o, t0 = clock(), step = 'dark', most = o.lat and M.FLY_S or M.DARK_S, rec = rec, read = rec == nil, hear = {} }
  lifting.hear = { { clock() + 0.3, 'open' }, { clock() + 0.3 + M.DOOR_S, 'shut' } }
  local ok, why = cx.inDark(go, hold, function()
    local l = lifting
    if l then hear(l) end
    return l == nil or l.read and #l.hear == 0             -- (he waits till you're in)
  end)
  if not ok then lifting = nil return false, why or 'A moment' end
  if rec then
    -- (it stays as it is: written down now, dents, levels and all)
    local l = lifting
    if cx.cars.busy(rec.vid) or not select(2, try('reading the car', cx.cars.read, rec.vid, function() l.read = true end)) then l.read = true end
  end
  return true
end

-- The planet's own word that you're there.
function M.landed()
  if lifting and lifting.step == 'flying' then 
    lifting.step, lifting.at = 'landed', clock()
    lifting.most = clock() - (lifting.dark or lifting.t0) + M.ROAD_S + 4
  end
end

------------------------------------------------------------------------------------------
-- what time does

local function nameOf(rec)
  local n = stow.name(cx.P(), { kind = 'gear', rec = rec })
  return n and n:gsub(' x%d+$', '') or 'thing'
end

local function safe(at)
  for _, p in ipairs(placesHere()) do if flat(p, at) < M.SAFE_M then return true end end
  for _, p in ipairs(townPlaces()) do if flat(p, at) < 4 * M.SAFE_M then return true end end
  return false
end

local function gnaw(rec, pl)
  local left = rec.left
  local due = left.at and M.when((cx.trip() or {}).seed or 1, rec.id .. math.floor(left.at), (left.done or 0) + 1)
  if not due or cx.clock() - left.at < due then return end
  local o = obj(rec.vid)
  local at = o and vec3(o:getPosition()) or rec.at
  if flat(at, pl.pos) < 400 then return end             -- (not while you're about)
  left.done = (left.done or 0) + 1
  if safe(at) then return end
  local car = (cx.P().cars or {})[rec.id]
  local got = car and M.visit(car.things, left.kept or #car.things, left.gone or 0, { seed = (cx.trip() or {}).seed or 1, key = rec.id .. ':' .. left.done .. ':' .. math.floor(left.at), name = nameOf, have = function(id) return camp.gear(id) ~= nil end })
  if not got then return end
  left.gone = (left.gone or 0) + 1
  rec.note = { text = got.text }                        -- (on its window or under its wiper: scraps.lua)
  if cx.touch then cx.touch() end
end

-- What came with it, in words ('' if there's nothing).
local function boot(rec)
  local has, out = {}, {}
  for _, t in ipairs(stow.things(cx.P(), rec.id)) do if t.kind == 'gear' and t.rec then has[t.rec.id or ''] = true end end
  if has.towrope then out[#out + 1] = 'a rope' end
  if has.jerrycan then out[#out + 1] = 'a can' end
  local s = table.concat(out, ' and ')
  return #out > 0 and string.format(' There is %s in the boot.', s) or ''
end

-- No road was known when you were set down (the planet's come a little later): the runabout stands a little way off then, behind your back if it can be.
local function lateLoan(pl)
  local o = M.owed
  o.t = o.t + 1
  if st().loan or o.t > M.LATE_S then M.owed = nil return end
  if o.t % 3 ~= 0 or not pl.walking or not country.roads() then return end
  local f = core_camera.getForward()
  local function fine(p)
    local d = flat(p, pl.pos)
    return d > M.LATE_M[1] and d < M.LATE_M[2] and ((p.x - pl.pos.x) * f.x + (p.y - pl.pos.y) * f.y < 0.2 * d or o.t > 20 and d > 40)
  end
  local p = bay(pl.pos, fine)
  if not p then return end
  M.owed = nil
  local rec = newLoan(p, world.planet(), nil, o.to)
  if rec then
    say(string.format('An old %s stands %s of here, to borrow: the key is in it, $%d while you have it.', rec.name:match('%s(.+)$') or rec.name, require('beamngFishing/market').where(flat(p, pl.pos), p.x - pl.pos.x, p.y - pl.pos.y), M.DEPOSIT), 10)
  end
end

local function money(sum) cx.P().money = (tonumber(cx.P().money) or 0) + sum end

-- The loan: taken by getting in, back when it stands where it stood and you're out of it, given up when you've gone off without it.
local function lend(pl)
  local rec, l = loanRec()
  if not l then return end
  if not rec then st().loan = nil return end
  local o, v = obj(rec.vid), you()
  local at = o and vec3(o:getPosition()) or rec.at
  local inIt = o and v and v:getId() == rec.vid
  if inIt and not l.out then
    l.out = true
    local c = career()
    local sum = math.min(M.DEPOSIT, math.floor(tonumber(cx.P().money) or 0))
    l.deposit = sum > 0 and c and c.pay and c.pay(sum) and sum or 0
    say(l.deposit > 0 and string.format('$%d deposit, back when it stands where it stood.', l.deposit) .. boot(rec) or 'The deposit can wait, says a note on the wheel.' .. boot(rec), 9)
  elseif l.out and not inIt and pl.walking and o and flat(at, l.home) < M.HOME_M and o:getVelocity():length() < 0.4 then
    local sum = l.deposit or 0
    l.out, l.deposit = nil, nil
    if sum > 0 then money(sum) end
    say(sum > 0 and string.format('The runabout is back where it stood. Your $%d.', sum) or 'The runabout is back where it stood.', 7)
    if cx.touch then cx.touch() end
  elseif not inIt and flat(at, pl.pos) > M.GIVEN_UP_M and not yoursIn(rec) then
    local had = l.out and l.deposit or 0
    loanGone()
    if had > 0 then say(string.format('Somebody has fetched the runabout. Your $%d went with it.', had), 8) end
    if cx.touch then cx.touch() end
  end
end

function M.update(dt, pl)
  slowT = slowT + dt
  if slowT < 1 or lifting then return end
  slowT = 0
  local v = you()
  if world.planet() then askTowns(pl.pos) end
  for _, rec in pairs(mine()) do
    if type(rec.left) == 'table' and rec.left.at then
      if v and rec.vid == v:getId() then rec.left.at, rec.left.kept, rec.left.done, rec.left.gone = nil, nil, nil, nil      -- (you're back in it)
      else try('a left car', gnaw, rec, pl) end
    elseif rec.owner ~= 'lent' and rec.at and not (v and rec.vid == v:getId()) and flat(rec.at, pl.pos) > 400 then
      -- (left behind on foot, or for another car: the same)
      leave(rec)
    end
  end
  try('the loan', lend, pl)
  if M.owed then try('the late loan', lateLoan, pl) end
end

-- Your cars with a note on them now: { { rec, vid } ... } (scraps.lua shows it as a wreck's).
function M.noted()
  local out = {}
  for _, rec in pairs(mine()) do if type(rec.note) == 'table' and not rec.note.read and obj(rec.vid) then out[#out + 1] = { rec = rec, vid = rec.vid, step = 'out' } end end
  return out
end

return M
