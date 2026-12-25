-- BeamNG.Earth is made while you're there: first the ground, 15 to 55 s later its roads. Till then the game's map has the roads of the place you were at before, in numbers
-- that mean another place now: a first car once stood by a road of Iowa on the Isle of Skye, 340 m under the grass. This module says what is there already, where a road
-- begins well, and carries along what BeamNG.Earth leaves behind when the world's origin moves (whatever sleeps).
--   M.heard(name, info)       the game's news, whether a road is on or not (mode.lua)
--   M.roads(), M.ground()     are they there, the ones of this place?
--   M.there(roads)            can something begin here? (elsewhere than on the planet: always)
--   M.street(pos)             is there a street near?
--   M.house(x, y)             is a house drawn there that has no walls yet? (spots.carFits asks)
--   M.solid(api, x, y, r)     are the walls and kerbs there?
--   M.tree(x, y, z, dx, dy, m)  does a tree stand there, or in the way as far as m before the car's nose?
--   M.start(pos)              where a new road begins: { pos, q, name }, beside a street that leads somewhere, or nil
--   M.note(), M.carry()       the sleeping cars: where they are, and there again after the origin moved
-- The rules are pure (tests/test_trip_planet.lua).
local M = {}

M.ROADS_S = 75              -- s its roads are waited for, once the ground is there (there may be none at all)
M.GROUND_S = 10             -- s for the kerbs, decks and houses round you, once you're set down: BeamNG.Earth holds them back as long as a car leans on one
M.LEANS_S = 3               -- ... and no longer than this when it's you who stands by a house: they come once you've gone
M.LEAN_M = 3.5              -- m from a house you stand by it (theirs: 3)
M.WALL_M = 6                -- m a car keeps from a house without walls: with you beside it, clear of the house
M.MOVED_S = 8               -- s after the origin moved the map's roads may still be the old origin's
M.FAR_M = 420               -- m round you a street to begin at is looked for
M.LEADS_M = 900             -- m of streets that hang together: these lead somewhere
M.TREE = { 3.4, 1.7 }       -- m along and across from a car's middle: no trunk there ...
M.CLEAR_M = 12              -- ... nor so far before the first car's nose
M.OPEN_M = 35               -- m of free way before a car's nose where a road begins
M.SHORT_M = 12              -- m: a shorter piece of street is no place for a car
M.OFF_M = 1.5               -- m a sleeping car may be off and still be where it was
M.SAYS = { { 3, 'GROUND', 'STILL SOFT' }, { 11, 'ROADS', 'BEING DRAWN' }, { 26, 'ROADS', 'STILL BEING DRAWN' }, { 45, 'PATIENCE', 'RUNNING' } }     -- s in the dark: the self-test's lines while it waits

------------------------------------------------------------------------------------------
-- the rules (pure)

-- What the news make of what's known: s = { roads (true, false, nil: nobody said), quiet (only the origin moved), since (s) }, changed. any: the game's map has roads in it.
function M.learn(s, name, info, now, any)
  if name == 'onClientStartMission' or name == 'onBeamNGEarthRebased' and type(info) == 'table' and info.purpose == 'teleport' then
    s.roads, s.quiet, s.since, s.ground, s.down = false, nil, now, nil, nil
  elseif name == 'onBeamNGEarthRebased' then
    if s.roads ~= false then s.roads, s.quiet, s.since = false, true, now end
  elseif name == 'onNavgraphReloaded' and any then
    s.roads, s.quiet = true, nil
  end
  return s
end

-- Are the roads this place's?
function M.known(s, now, any)
  if not any then return false end
  if s.roads == nil then return true end
  return s.roads or s.quiet == true and now - (s.since or 0) > M.MOVED_S
end

-- The streets round pos to begin at, the best first: { { x, y, z, dx, dy (along it), half (m, its half width), score } ... }. nodes: the map's graph.
function M.streets(nodes, pos, far)
  far = far or M.FAR_M
  local beside, group, long = {}, {}, {}
  for a, n in pairs(nodes) do
    for b, l in pairs(n.links or {}) do
      if nodes[b] then
        beside[a], beside[b] = beside[a] or {}, beside[b] or {}
        beside[a][b], beside[b][a] = l, l
      end
    end
  end
  -- (what hangs together, and how much of it there is)
  for id in pairs(beside) do
    if not group[id] then
      local todo, sum = { id }, 0
      group[id] = id
      while #todo > 0 do
        local a = table.remove(todo)
        for b in pairs(beside[a]) do
          sum = sum + math.sqrt((nodes[a].pos.x - nodes[b].pos.x) ^ 2 + (nodes[a].pos.y - nodes[b].pos.y) ^ 2) / 2
          if not group[b] then group[b] = id todo[#todo + 1] = b end
        end
      end
      long[id] = sum
    end
  end
  local out = {}
  for a, to in pairs(beside) do
    for b, l in pairs(to) do
      if tostring(a) < tostring(b) then
        local p, q = nodes[a].pos, nodes[b].pos
        local ex, ey = q.x - p.x, q.y - p.y
        local len = math.sqrt(ex * ex + ey * ey)
        if len >= M.SHORT_M then
          local t = math.max(0.3, math.min(0.7, ((pos.x - p.x) * ex + (pos.y - p.y) * ey) / (len * len)))
          local x, y = p.x + ex * t, p.y + ey * t
          local d = math.sqrt((x - pos.x) ^ 2 + (y - pos.y) ^ 2)
          if d < far then
            local good, limit = tonumber(l.drivability) or 1, tonumber(l.speedLimit)
            local score = d + (good < 0.6 and 700 or good < 0.79 and 100 or 0) + (long[group[a]] < M.LEADS_M and 900 or 0) + (limit and limit < 6.5 and 150 or 0)
            local function ends(id) local n = 0 for _ in pairs(beside[id]) do n = n + 1 end return n < 2 end
            if ends(a) or ends(b) then score = score + 60 end
            out[#out + 1] = { x = x, y = y, z = p.z + (q.z - p.z) * t, dx = ex / len, dy = ey / len, half = math.max(nodes[a].radius or 3, nodes[b].radius or 3), score = score, id = tostring(a) .. tostring(b) }
          end
        end
      end
    end
  end
  table.sort(out, function(a, b) if a.score ~= b.score then return a.score < b.score end return a.id < b.id end)
  return out
end

-- The first of them with room for a car beside it and a free way before it. fits(x, y, z, dx, dy) -> z or nil (spots.carFits); free(x, y, z, dx, dy) -> m. Returns x, y, z, dx, dy.
function M.verge(streets, fits, free)
  for i = 1, math.min(60, #streets) do
    local s = streets[i]
    for _, off in ipairs({ s.half + 1.9, s.half + 3.2, s.half + 0.6 }) do
      for _, way in ipairs({ 1, -1 }) do
        for _, along in ipairs({ 0, 8, -8 }) do
          local dx, dy = s.dx * way, s.dy * way
          local x, y = s.x + dx * along + dy * off, s.y + dy * along - dx * off
          local z = fits(x, y, s.z + 2.5, dx, dy)
          if z and math.abs(z - s.z) < 1.5 and free(x, y, z, dx, dy) >= M.OPEN_M then return x, y, z, dx, dy end
        end
      end
    end
  end
end

-- Is one of the plants in the way of a car at x, y along (dx, dy), or so many m before it? list: { { x, y, name } ... }; a bush is no tree.
function M.inWay(list, x, y, dx, dy, ahead)
  for _, p in ipairs(list) do
    local ex, ey = p.x - x, p.y - y
    local along, across = ex * dx + ey * dy, math.abs(ex * dy - ey * dx)
    if across < M.TREE[2] and along > -M.TREE[1] and along < M.TREE[1] + (ahead or 0) and not tostring(p.name):lower():find('bush') and not tostring(p.name):lower():find('shrub') then return true end
  end
  return false
end

-- The next line of the self-test after t s of waiting in the dark, told: how many were said. Returns what, says, or nil.
function M.line(t, told)
  local l = M.SAYS[told + 1]
  if l and t >= l[1] then return l[2], l[3] end
end

------------------------------------------------------------------------------------------
-- the game

local S = {}
local asleep, woken = {}, nil         -- the sleeping cars: id -> { lat, lon, h }; those just moved ({ ids, n (frames since) }): awake for a frame, then they sleep on
local waits = nil                     -- { t0, told }: waited for in the dark

local function api()
  local a = rawget(_G, 'beamngEarth_api')
  return a and a.version and a.version() == 1 and a or nil
end
function M.here() return rawget(_G, 'getCurrentLevelIdentifier') ~= nil and getCurrentLevelIdentifier() == 'beamng_earth' end

local function nodes() return map and map.getMap and (map.getMap() or {}).nodes or {} end

function M.heard(name, info)
  if name == 'onClientStartMission' then asleep, woken = {}, nil end
  M.learn(S, name, info, os.clockhp(), next(nodes()) ~= nil)
end

function M.roads() return not M.here() or M.known(S, os.clockhp(), next(nodes()) ~= nil) end

-- Is a house drawn within r m of there? (Its box along the map's axes: a slanting house's is wider than the house.) BeamNG.Earth gives the houses of a tile their walls only
-- when nobody is within 3 m of such a box: a first car stood in a living room of Dingle, the walls came through it later.
local function houses(a, x, y, r)
  local list = a.has('loadedBuildings') and a.loadedBuildings and a.loadedBuildings(x, y, r, 1)
  return type(list) == 'table' and #list > 0
end

-- (its trees are in some hundred forests of its own: 2 ms to ask them all)
function M.tree(x, y, z, dx, dy, ahead)
  if not (M.here() and scenetree and scenetree.findClassObjects) then return false end
  local list, half = {}, (ahead or 0) / 2
  local at = vec3(x + dx * half, y + dy * half, z)
  for _, n in ipairs(scenetree.findClassObjects('Forest') or {}) do
    pcall(function()
      for _, it in ipairs(scenetree.findObject(n):getData():getItemsCircle(at, M.TREE[1] + half + 1)) do
        local p = it:getPosition()
        list[#list + 1] = { x = p.x, y = p.y, name = it:getData():getName() }
      end
    end)
  end
  return M.inWay(list, x, y, dx, dy, ahead)
end

-- The ground under you, and what stands on it.
function M.ground()
  if not M.here() then return true end
  local a = api()
  if not a then return true end
  if not a.ready() then S.down = nil return false end
  S.down = S.down or os.clockhp()
  if not (a.has('collisionReady') and a.collisionReady) or a.collisionReady(nil, nil, 20) ~= false then return true end
  local most = houses(a, nil, nil, M.LEAN_M) and M.LEANS_S or M.GROUND_S
  return os.clockhp() - S.down > most
end

function M.solid(a, x, y, r)
  if not (a and a.has and a.has('collisionReady') and a.collisionReady) then return true end
  return a.collisionReady(x, y, r or 5) ~= false
end

function M.house(x, y)
  local a = M.here() and api()
  return a and not M.solid(a, x, y, 5) and houses(a, x, y, M.WALL_M) or false
end

function M.there(roads)
  if not M.here() then return true end
  if not M.ground() then return false end
  S.ground = S.ground or os.clockhp()
  return not roads or M.roads() or os.clockhp() - S.ground > M.ROADS_S
end

-- For inDark's ready: is it there? Till then the self-test says how it goes (boot: ctx.boot).
function M.awaited(roads, boot)
  if M.there(roads) then waits = nil return true end
  local now = os.clockhp()
  waits = waits or { t0 = now, told = 0 }
  local what, says = M.line(now - waits.t0, waits.told)
  if what then waits.told = waits.told + 1 boot(what, says) end
  return false
end

-- Is there a street round pos ({ x, y }) a road could begin at?
function M.street(pos) return M.roads() and pos ~= nil and #M.streets(nodes(), pos) > 0 end

function M.start(pos)
  if not M.roads() then return nil end
  local spots = require('beamngFishing/trip/spots')
  local x, y, z, dx, dy = M.verge(M.streets(nodes(), pos), spots.carFits, function(x, y, z, dx, dy)
    if M.tree(x, y, z, dx, dy, M.CLEAR_M) then return 0 end
    return math.min(spots.ray(x, y, z + 0.6, dx, dy, 0.02, M.OPEN_M + 5), spots.ray(x - dy * 0.7, y + dx * 0.7, z + 0.9, dx, dy, 0.02, M.OPEN_M + 5))
  end)
  if not x then return nil end
  local q = quatFromDir(vec3(dx, dy, 0), vec3(0, 0, 1))
  return { pos = vec3(x, y, z), q = { q.x, q.y, q.z, q.w }, name = 'The roadside' }
end

-- Every second: where on the globe the sleeping cars are.
function M.note()
  local a = M.here() and api()
  if not (a and be) or a.rebasing and a.rebasing() then return end
  local is = {}
  for i = 0, be:getObjectCount() - 1 do
    local o = be:getObject(i)
    if o and not o:getActive() then
      local p = o:getPosition()
      local lat, lon, h = a.toGeo(p.x, p.y, p.z)
      if lat then is[o:getId()] = { lat, lon, h } end
    end
  end
  asleep = is
end

-- The origin has moved. BeamNG.Earth moves every car with it, but one that sleeps can't be moved: it has to be awake for that frame. gone: you went somewhere else altogether (the map's own Go):
-- then they stay behind, unseen; whose they are puts them somewhere again.
function M.carry(gone)
  local a = M.here() and api()
  if not a then return end
  woken = { n = 0 }
  for id, g in pairs(asleep) do
    local o = be:getObjectByID(id)
    if o and not o:getActive() then
      if gone then o:setMeshAlpha(0, '')
      else
        local p = o:getPosition()
        local x, y, z = a.toGame(g[1], g[2], g[3])
        if x and (x - p.x) ^ 2 + (y - p.y) ^ 2 > M.OFF_M ^ 2 then
          o:setActive(1)
          o:setClusterPosRelRot(-1, x, y, z, 0, 0, 0, 1)
          woken[#woken + 1] = id
        end
      end
    end
  end
end

-- Every frame, before anything else of ours: those that were moved sleep on.
function M.update()
  if not woken then return end
  woken.n = woken.n + 1
  if woken.n < 2 then return end
  for _, id in ipairs(woken) do
    local o = be:getObjectByID(id)
    if o then o:setActive(0) end
  end
  woken = nil
end
function M.carrying() return woken ~= nil end

return M
