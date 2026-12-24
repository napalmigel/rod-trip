-- The dust round a burst battery pack (field.lua's places): where it lies and how thick. Made the way the maps of Chernobyl are, "leopard skins": the wind laid one narrow
-- trace, the rain laid it in spots, unlike each other a few steps apart, and water has moved it ever since: into hollows and ditches, to the foot of a slope, under the eaves of a
-- roof; off the crown of a rise, off a road, and none of it ever fell indoors. So a place has clean ways through it, and the ground says where they are.
-- Pure (tests/test_trip_fallout.lua): the ground is asked through a function. A trace: { x, y, z (the pack), wind (rad, the way it was blown), long (m), seed (text) }. Its own axes: s m
-- downwind of the pack, t m to the left of that.
--   local m = fallout.begin(trace)              an empty map
--   fallout.survey(m, look, n)                  looks at n more points of the ground: look(x, y, z) -> its height (looked for from z down) or nil, under a roof?, m to the nearest
--                                               road's edge (< 0: on it) or nil. True when all are looked at
--   fallout.paint(m)                            the dust on it: m.k, m.hot, m.bad (its worse points: { x, y, z, k })
--   fallout.at(m, x, y), .near(m, x, y), .far(trace, x, y)
local spots = require('beamngFishing/trip/spots')

local M = {}

M.LONG = { 30, 46 }         -- m the wind carried it
M.BACK = 7                  -- m it lies upwind
M.WIDE = { 4.5, 11 }        -- m to either side of the wind's line, at the pack and at the trace's end
M.STEP = 1.5                -- m between two points of the map
M.EDGE = 6                  -- m of ground round the trace that's looked at too (what is a hollow there?)
M.SPOTS = { 8.5, 3.4 }      -- m: the size of the rain's spots, the big ones and the small ones in them
M.SHARE = { 0.78, 0.62 }    -- ... and how much each does
M.WILD = 1.0                -- how unlike they are: the spread of the logarithm (0: all the same)
M.CLEAN = 1                 -- dust thinner than this does nothing ...
M.SHARE_BAD = 0.27          -- ... which is so much of the ground the wind reached: the thickest of it, wherever that is
M.EVEN = { 0.5, 3 }         -- (a place is made thicker or thinner for that by so much at most)
M.GAIN = 0.31               -- how bad it is, each time as much again
M.MOST = 0.7                -- the worst of it, but for the hot grains
M.HOLLOW_M = 0.24           -- m lower than what's round it: e times as much; higher: so much less
M.HOLLOW = { 0.3, 2.6 }     -- ... but no less and no more than this
M.STEEP, M.STEEP_X = 0.42, 0.55  -- m a metre: from here on a slope the rain took part of it
M.ROAD_X = 0.08             -- on a road: washed off ...
M.VERGE_M, M.VERGE_X = 2.6, 1.7  -- ... and into its verge
M.ROOF_X = 0.03             -- indoors
M.EAVES_X = 2.0             -- where a roof's water comes down
M.SEEN = 0.25               -- from here on it glitters
M.HOTS = { 2, 4 }           -- hot grains: bits of the pack itself, in the lowest and worst of it
M.HOT_M, M.HOT_K = 1.5, 1   -- m they reach (it falls off like a bell), how bad at them
M.HOT_APART = 8             -- m
M.AHEAD_M = 3.5             -- m round you it's heard from
M.OVER_M = 2.6              -- m over it: out of it
M.FAR_M = 22                -- m round the whole trace something is in the air

local function mix(a, b, k) return a + (b - a) * k end

-- A trace for a place: which way, how long. (The same for a seed and an id.)
function M.lay(seed, id, x, y, z)
  return { x = x, y = y, z = z, seed = tostring(seed) .. id, wind = spots.hash(seed, 'wind' .. id) * 2 * math.pi, long = mix(M.LONG[1], M.LONG[2], spots.hash(seed, 'long' .. id)) }
end

function M.toTrace(f, x, y)
  local c, s = math.cos(f.wind), math.sin(f.wind)
  local dx, dy = x - f.x, y - f.y
  return dx * c + dy * s, dy * c - dx * s
end
function M.toWorld(f, s, t)
  local c, n = math.cos(f.wind), math.sin(f.wind)
  return f.x + s * c - t * n, f.y + s * n + t * c
end

-- Which way was it blown? Not over a cliff, nor into a rock face: of a few ways, its own first, the first with ground under nearly all of it, else the best. look: survey's. (rad)
M.TURNS = { 0, 1, -1, 2, -2, 3 }    -- times 60 degrees
M.GROUND = 0.85
function M.way(f, look)
  local best, most, own = f.wind, -1, f.wind
  for _, k in ipairs(M.TURNS) do
    f.wind = own + k * math.pi / 3
    local n, ok, by = 0, 0, f.z
    for s = 0, f.long, 2 do
      local x, y = M.toWorld(f, s, 0)
      local g = by and look(x, y, by + 1.7)
      by = g and math.abs(g - by) < 1.6 and g or nil
      n, ok = n + 1, ok + (by and 1 or 0)
      for t = -5, by and s % 4 == 0 and 5 or -6, 10 do
        x, y = M.toWorld(f, s, t)
        g = look(x, y, by + 1.7)
        n, ok = n + 1, ok + (g and math.abs(g - by) < 2.5 and 1 or 0)
      end
    end
    if ok / n > most then best, most = f.wind, ok / n end
    if most >= M.GROUND then break end
  end
  f.wind = own
  return best, most
end

-- m to either side the trace is wide, s m downwind.
function M.wide(f, s) return mix(M.WIDE[1], M.WIDE[2], math.max(0, math.min(1, s / f.long)) ^ 0.7) end

-- How much the wind laid there before the rain made spots of it: 0..1.
function M.wind(f, s, t)
  local w = M.wide(f, s)
  local along
  if s < 0 then along = math.exp(-(s / (0.55 * M.BACK)) ^ 2)
  elseif s > f.long then return 0
  else along = math.min(1, 1.6 * (1 - s / f.long)) ^ 0.8 end
  return along * math.exp(-0.9 * (t / w) ^ 2)
end

-- Spots of one size: a smooth field of gauss' numbers (mean 0, spread about 1). The lattice's numbers are kept in made.
local function spotsOf(seed, size, made)
  local function node(i, j)
    local k = i * 4096 + j
    local v = made[k]
    if not v then
      local a, b = spots.hash(0, seed .. 'a' .. i .. ',' .. j), spots.hash(0, seed .. 'b' .. i .. ',' .. j)
      v = math.sqrt(-2 * math.log(math.max(1e-6, a))) * math.cos(2 * math.pi * b)
      made[k] = v
    end
    return v
  end
  return function(s, t)
    local u, v = s / size, t / size
    local i, j = math.floor(u), math.floor(v)
    u, v = u - i, v - j
    u, v = u * u * (3 - 2 * u), v * v * (3 - 2 * v)
    return 1.35 * mix(mix(node(i, j), node(i + 1, j), u), mix(node(i, j + 1), node(i + 1, j + 1), u), v)
  end
end

------------------------------------------------------------------------------------------
-- the map

function M.begin(f)
  local st = M.STEP
  local back = math.ceil((M.BACK + M.EDGE) / st)
  local side = math.ceil((1.7 * M.WIDE[2] + M.EDGE) / st)
  local ahead = math.ceil((f.long + M.EDGE) / st)
  local m = { f = f, back = back, side = side, nx = back + ahead + 1, ny = 2 * side + 1, g = {}, roof = {}, road = {}, order = {}, done = 0 }
  -- (from the pack outward, so that each point's ground is looked for from a little over its neighbour's: a roof isn't taken for the ground, a slope isn't missed)
  local function row(i, from)
    m.order[#m.order + 1] = { i, 0, from, 0 }
    for j = 1, side do
      m.order[#m.order + 1] = { i, j, i, j - 1 }
      m.order[#m.order + 1] = { i, -j, i, 1 - j }
    end
  end
  row(0, 0)
  for i = 1, ahead do row(i, i - 1) end
  for i = 1, back do row(-i, 1 - i) end
  return m
end

local function index(m, i, j)
  if i < -m.back or i >= m.nx - m.back or j < -m.side or j > m.side then return nil end
  return (i + m.back) * m.ny + j + m.side + 1
end

function M.survey(m, look, n)
  for _ = 1, n or 1e9 do
    local o = m.order[m.done + 1]
    if not o then return true end
    m.done = m.done + 1
    local x, y = M.toWorld(m.f, o[1] * M.STEP, o[2] * M.STEP)
    local by = m.g[index(m, o[3], o[4])] or m.f.z
    local k = index(m, o[1], o[2])
    local g, roof, road = look(x, y, by + 1.7)
    if g and math.abs(g - by) > 6 then g = nil end       -- (a cliff's other side)
    m.g[k], m.roof[k], m.road[k] = g, roof or nil, road
  end
  return m.done >= #m.order
end

local ROUND = {}
for a = 0, 7 do ROUND[a + 1] = { math.floor(math.cos(a * math.pi / 4) * 4 + 0.5), math.floor(math.sin(a * math.pi / 4) * 4 + 0.5) } end      -- (6 m round a point)

-- How much of the wind's dust the water left at a point, x times: hollows, slopes, roads, roofs.
function M.water(m, i, j)
  local k = index(m, i, j)
  local g = m.g[k]
  if not g then return 0 end
  if m.roof[k] then return M.ROOF_X end
  local sum, n, rise = 0, 0, 0
  for _, d in ipairs(ROUND) do
    local q = index(m, i + d[1], j + d[2])
    local h = q and not m.roof[q] and m.g[q]
    if h then sum, n, rise = sum + h, n + 1, math.max(rise, math.abs(h - g) / (4 * M.STEP)) end
  end
  local x = 1
  if n >= 4 then x = math.max(M.HOLLOW[1], math.min(M.HOLLOW[2], math.exp((sum / n - g) / M.HOLLOW_M))) end
  if rise > M.STEEP and x < 1.5 then x = x * M.STEEP_X end
  local road = m.road[k]
  if road and road < 0 then return x * M.ROAD_X end
  if road and road < M.VERGE_M then x = x * M.VERGE_X end
  for a = -1, 1 do
    for b = -1, 1 do
      local q = index(m, i + a, j + b)
      if q and m.roof[q] then return x * M.EAVES_X end
    end
  end
  return x
end

function M.paint(m)
  local f = m.f
  local big, small = spotsOf(f.seed .. 'big', M.SPOTS[1], {}), spotsOf(f.seed .. 'small', M.SPOTS[2], {})
  local k, worst, q, open = {}, {}, {}, {}
  for i = -m.back, m.nx - m.back - 1 do
    for j = -m.side, m.side do
      local s, t = i * M.STEP, j * M.STEP
      local w = M.wind(f, s, t)
      local n = index(m, i, j)
      q[n] = w > 0.02 and w * math.exp(M.WILD * (M.SHARE[1] * big(s, t) + M.SHARE[2] * small(s, t))) * M.water(m, i, j) or 0
      local bare = not m.roof[n] and not (m.road[n] and m.road[n] < 0)
      if w > 0.25 and bare and m.g[n] then open[#open + 1] = q[n] end
      if q[n] > 0 and bare then worst[#worst + 1] = { q = q[n], s = s, t = t, n = n } end
    end
  end
  table.sort(open)
  local even = open[1] and M.CLEAN / math.max(1e-3, open[math.max(1, math.floor((1 - M.SHARE_BAD) * #open))]) or 1
  even = math.max(M.EVEN[1], math.min(M.EVEN[2], even))
  for n, x in pairs(q) do k[n] = math.max(0, math.min(M.MOST, M.GAIN * (x * even - M.CLEAN))) end
  m.bad = {}
  for _, c in ipairs(worst) do
    if k[c.n] > M.SEEN then
      local x, y = M.toWorld(f, c.s, c.t)
      m.bad[#m.bad + 1] = { x = x, y = y, z = m.g[c.n], k = k[c.n] }
    end
  end
  table.sort(worst, function(a, b) if a.q ~= b.q then return a.q > b.q end return a.n < b.n end)
  local many = M.HOTS[1] + math.floor(spots.hash(0, f.seed .. 'hots') * (M.HOTS[2] - M.HOTS[1] + 1))
  m.hot = {}
  for _, c in ipairs(worst) do
    if #m.hot >= many or c.q * even < 1.5 * M.CLEAN then break end
    local ok = true
    for _, h in ipairs(m.hot) do ok = ok and (h.s - c.s) ^ 2 + (h.t - c.t) ^ 2 > M.HOT_APART ^ 2 end
    if ok then
      local x, y = M.toWorld(f, c.s, c.t)
      m.hot[#m.hot + 1] = { s = c.s, t = c.t, x = x, y = y, z = m.g[c.n] }
    end
  end
  m.k, m.order = k, nil
  return m
end

------------------------------------------------------------------------------------------
-- asked every now and then

local function read(m, s, t)
  local u, v = s / M.STEP, t / M.STEP
  local i, j = math.floor(u), math.floor(v)
  u, v = u - i, v - j
  local function at(a, b) local n = index(m, a, b) return n and m.k[n] or 0 end
  local k = mix(mix(at(i, j), at(i + 1, j), u), mix(at(i, j + 1), at(i + 1, j + 1), u), v)
  for _, h in ipairs(m.hot) do
    local d2 = (h.s - s) ^ 2 + (h.t - t) ^ 2
    if d2 < 9 * M.HOT_M ^ 2 then k = math.max(k, M.HOT_K * math.exp(-d2 / M.HOT_M ^ 2)) end
  end
  return k
end

-- How bad it is there, 0..1. z: your feet, if they may be on a roof or a bridge over it.
function M.at(m, x, y, z)
  if not m.k then return 0 end
  local s, t = M.toTrace(m.f, x, y)
  local n = z and index(m, math.floor(s / M.STEP + 0.5), math.floor(t / M.STEP + 0.5))
  if n and m.g[n] and z - m.g[n] > M.OVER_M then return 0 end
  return read(m, s, t)
end

-- ... and at the worst a few steps round you: what's heard before it's felt.
function M.near(m, x, y)
  if not m.k then return 0 end
  local s, t = M.toTrace(m.f, x, y)
  local k = read(m, s, t)
  for a = 0, 7 do k = math.max(k, 0.8 * read(m, s + M.AHEAD_M * math.cos(a * math.pi / 4), t + M.AHEAD_M * math.sin(a * math.pi / 4))) end
  return k
end

-- 0..1: how near the whole trace is, known before its ground is.
function M.far(f, x, y)
  local s, t = M.toTrace(f, x, y)
  local ds = math.max(0, -M.BACK - s, s - f.long)
  local dt = math.max(0, math.abs(t) - M.wide(f, s))
  return math.max(0, 1 - math.sqrt(ds * ds + dt * dt) / M.FAR_M)
end

-- Where n signs stand round it: { { x, y, turn (rad from the wind's way: outward) } ... }: the first downwind, one behind the pack, the rest along its sides.
function M.signs(f, n)
  local out = {}
  local function put(s, t, a)
    local x, y = M.toWorld(f, s, t)
    out[#out + 1] = { x = x, y = y, turn = a }
  end
  put(f.long + 1.5, 0, 0)
  put(-M.BACK - 2, 0, math.pi)
  for i = 3, n do
    local s = f.long * (0.25 + 0.5 * (i - 3) / math.max(1, n - 3))
    local side = i % 2 == 0 and -1 or 1
    put(s, side * (1.25 * M.wide(f, s) + 1), side * math.pi / 2)
  end
  return out
end

return M
