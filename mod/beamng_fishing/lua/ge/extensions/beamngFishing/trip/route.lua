-- A trip's road: from the places a map has (its spawn points and stations by name) and its road graph, a start and a row of places to drive to,
-- one after the other, the last one far from the first. Distances are the road's. Pure (tests/test_route.lua): career.lua hands over the game's
-- graph (map.getMap().nodes: { [id] = { pos, radius, links = { [id] = { drivability } } } }) and the places.
local M = {}

M.DRIVABLE = 0.25           -- roads worse than this count as so much longer: ROUGH times
M.ROUGH = 4
M.NEAR_M = 220              -- m: a place farther from any road than this is no place to drive to
M.WET = 6000                -- a last stop with water by it is worth so many m of road (the note says there is water at the end)
M.SHORE = 7000              -- ... and one right at the water so many more: you stop, and there it is (a yard 100 m off, over the water, has it on paper)
M.BEEN = 14000              -- an end where a road of yours ended before is worth so much less
M.LEG_MIN_M, M.LEG_MAX_M = 1200, 14000   -- m by road: a leg is best between these
M.FIRST_M = 4000            -- m: the first stop is no farther than this, if there's one: something should come of it soon
M.PLAIN = 700               -- a place that has only its kind for a name is worth so many m less than one the map names
M.MOST = 14                 -- places with those made up
M.APART_M = 650             -- m between them (on a small map: a seventh of it)
M.OFF_M = 60                -- m from a road at most, one that's made up
-- What a place is called that has no name: by its kind and where on the map it lies (%s: the northern, ...). In this order they are taken.
M.NAMES = { { 'station', 'The %s gas station' }, { 'yard', 'The %s yard' }, { 'camp', 'The %s campsite' }, { 'barn', 'The %s barn' }, { 'lot', 'The %s parking lot' }, { 'water', 'The %s shore' },
  { 'end', 'The end of the %s track' }, { 'cross', 'The %s crossroads' } }
M.SIDES = { 'eastern', 'north-eastern', 'northern', 'north-western', 'western', 'south-western', 'southern', 'south-eastern' }

-- The graph both ways, with lengths: { [id] = { { to, m } ... } }.
function M.graph(nodes)
  local g = {}
  for id in pairs(nodes) do g[id] = {} end
  for a, n in pairs(nodes) do
    for b, link in pairs(n.links or {}) do
      local o = nodes[b]
      if o and a ~= b then
        local d = (vec3(n.pos) - vec3(o.pos)):length()
        local w = d * ((tonumber(type(link) == 'table' and link.drivability) or 1) < M.DRIVABLE and M.ROUGH or 1)
        g[a][#g[a] + 1] = { b, w, d }
        g[b][#g[b] + 1] = { a, w, d }
      end
    end
  end
  return g
end

-- The road node nearest a point (that leads anywhere), and m to it.
function M.nearest(nodes, g, pos)
  local best, bestD
  for id, n in pairs(nodes) do
    if #(g[id] or {}) > 0 then
      local d = (vec3(n.pos) - vec3(pos)):length()
      if not bestD or d < bestD or (d == bestD and tostring(id) < tostring(best)) then best, bestD = id, d end
    end
  end
  return best, bestD
end

-- m by road from a node to every other one, and the way back (prev): the cheapest way, its real length.
function M.from(g, start)
  local cost, len, prev, done = { [start] = 0 }, { [start] = 0 }, {}, {}
  local heap, n = { { 0, start } }, 1
  local function push(c, id)
    n = n + 1
    local i = n
    while i > 1 do
      local p = math.floor(i / 2)
      if heap[p][1] <= c then break end
      heap[i] = heap[p]
      i = p
    end
    heap[i] = { c, id }
  end
  local function pop()
    local top, last = heap[1], heap[n]
    heap[n] = nil
    n = n - 1
    if n > 0 then
      local i = 1
      while true do
        local c = 2 * i
        if c > n then break end
        if c < n and heap[c + 1][1] < heap[c][1] then c = c + 1 end
        if heap[c][1] >= last[1] then break end
        heap[i] = heap[c]
        i = c
      end
      heap[i] = last
    end
    return top
  end
  while n > 0 do
    local e = pop()
    local id = e[2]
    if not done[id] then
      done[id] = true
      for _, l in ipairs(g[id] or {}) do
        local c = cost[id] + l[2]
        if not done[l[1]] and (not cost[l[1]] or c < cost[l[1]]) then
          cost[l[1]], len[l[1]], prev[l[1]] = c, len[id] + l[3], id
          push(c, l[1])
        end
      end
    end
  end
  return len, prev
end

-- The places that lie on a road, each with its node: { { name, pos, node, off (m from the road) } ... }, one of a name, none too close to another.
function M.places(nodes, g, list, apart)
  local out = {}
  for _, p in ipairs(list) do
    local node, off = M.nearest(nodes, g, p.pos)
    local ok = node ~= nil and off <= M.NEAR_M
    for _, q in ipairs(out) do
      if ok and (q.name == p.name or q.node == node or (vec3(q.pos) - vec3(p.pos)):length() < (apart or 250)) then ok = false end
    end
    if ok then out[#out + 1] = { name = p.name, pos = p.pos, node = node, off = off, kind = p.kind, q = p.q, wet = p.wet, shore = p.shore, plain = p.plain } end
  end
  return out
end

-- Which side of the map (mx, my: its middle, half: half its size) a point is on: 'northern' ..., or 'old' for its middle.
function M.side(x, y, mx, my, half)
  local dx, dy = x - mx, y - my
  if math.sqrt(dx * dx + dy * dy) < half * 0.18 then return 'old' end
  return M.SIDES[math.floor(math.atan2(dy, dx) / (math.pi / 4) + 0.5) % 8 + 1]
end

-- More places to drive to, for a map that names few: petrol stations, yards, barns, car parks, shores, ends of tracks (list: spots.lua's), and the crossroads of its graph; spread over the map,
-- none near one it has already (have). Each { name, pos, dir (as a car stands there; nil: a crossroads), kind, plain = true, wet, shore (right at the water) }.
function M.more(nodes, g, have, list)
  local x0, y0, x1, y1 = 1e9, 1e9, -1e9, -1e9
  for id, n in pairs(nodes) do
    if #(g[id] or {}) > 0 then x0, y0, x1, y1 = math.min(x0, n.pos.x), math.min(y0, n.pos.y), math.max(x1, n.pos.x), math.max(y1, n.pos.y) end
  end
  if x1 < x0 then return {} end
  local mx, my, half = (x0 + x1) / 2, (y0 + y1) / 2, math.max(x1 - x0, y1 - y0) / 2
  local apart = math.min(M.APART_M, half * 2 / 7)
  local by = {}
  local function put(kind, p) by[kind] = by[kind] or {} table.insert(by[kind], p) end
  for _, p in ipairs(list) do
    if p.car and not p.inside and (p.road or 0) < M.OFF_M then put(p.kind, { id = p.id, pos = vec3(p.x, p.y, p.z), dir = vec3(p.dx, p.dy, 0) }) end
  end
  for id, l in pairs(g) do
    local n, seen = 0, {}
    for _, e in ipairs(l) do if not seen[e[1]] then seen[e[1]], n = true, n + 1 end end
    if n >= 3 then put('cross', { id = tostring(id), pos = vec3(nodes[id].pos) }) end
  end
  local out, names, at = {}, {}, {}
  for _, p in ipairs(have) do at[#at + 1], names[p.name] = p.pos, true end
  for _, k in ipairs(M.NAMES) do
    local l = by[k[1]] or {}
    table.sort(l, function(a, b) return tostring(a.id) < tostring(b.id) end)
    for _, p in ipairs(l) do
      if #have + #out >= M.MOST then return out end
      local name = k[2]:format(M.side(p.pos.x, p.pos.y, mx, my, half))
      local ok = not names[name]
      for _, q in ipairs(at) do ok = ok and (q - p.pos):length() >= apart end
      if ok then
        local node, off = M.nearest(nodes, g, p.pos)
        if off and off <= M.OFF_M then
          -- (a shore's own place is in the shallows: the stop is on the road by it, and no car is put there)
          local wet = k[1] == 'water'
          out[#out + 1] = { name = name, pos = wet and vec3(nodes[node].pos) or p.pos, dir = not wet and p.dir or nil, kind = k[1], plain = true, wet = wet or nil, shore = wet or nil }
          at[#at + 1], names[name] = p.pos, true
        end
      end
    end
  end
  return out
end

-- A trip over them: legs of them, rand() -> 0..1, g: the graph; near: it starts at the place nearest to there, else at one a car can stand on (q).
-- Returns { start = place, stops = { { name, pos, node, m (of road from the one before) } ... }, m = all of it }, or nil: the map has too few.
-- The next stop is one not seen yet, of a good length, away from where you come from; the last is the farthest from the start of those
-- left, best with water by it (wet), best of all right at it (shore).
-- been: { [name] = true }, where your roads ended before: rather somewhere new.
function M.plan(places, legs, rand, g, near, been)
  if #places < 2 then return nil end
  local d = {}
  for i, p in ipairs(places) do d[i] = M.from(g, p.node) end
  local function m(i, k) return d[i][places[k].node] end
  -- (the start: one from which most places can be reached)
  local best, order = -1, {}
  for i = 1, #places do
    local n = 0
    for k = 1, #places do if k ~= i and m(i, k) then n = n + 1 end end
    order[i] = n
    best = math.max(best, n)
  end
  if best < 1 then return nil end
  local starts, standing = {}, {}
  for i = 1, #places do
    if order[i] == best then
      starts[#starts + 1] = i
      if places[i].q then standing[#standing + 1] = i end
    end
  end
  if #standing > 0 then starts = standing end
  local at = starts[math.min(#starts, 1 + math.floor(rand() * #starts))]
  if near then
    local bestD
    for i, p in ipairs(places) do
      local e = (vec3(p.pos) - near):length()
      if order[i] > 0 and (not bestD or e < bestD) then at, bestD = i, e end
    end
  end
  local first, seen, out = at, { [at] = true }, { start = places[at], stops = {}, m = 0 }
  legs = math.min(legs, best)
  for leg = 1, legs do
    local pick, score = nil, nil
    for k = 1, #places do
      local far = not seen[k] and m(at, k)
      if far then
        local s = -math.max(0, M.LEG_MIN_M - far) * 2 - math.max(0, far - M.LEG_MAX_M) * 0.5 + rand() * 900
        -- (on the way out: rather away from the start; the last one the farthest from it)
        s = s + (m(first, k) or 0) * (leg == legs and 2 or 0.25) + (leg == legs and (places[k].wet and M.WET or 0) + (places[k].shore and M.SHORE or 0) - (been and been[places[k].name] and M.BEEN or 0) or 0)
        if leg < legs and places[k].wet then s = s - M.WET / 2 end      -- (kept for the end)
        if leg < legs then s = s - far * 0.15 end
        if leg == 1 and not near then s = s - math.max(0, far - M.FIRST_M) * 2 end
        if places[k].plain and not (leg == legs and places[k].shore) then s = s - M.PLAIN end
        if not score or s > score then pick, score = k, s end
      end
    end
    if not pick then break end
    local p = places[pick]
    out.stops[leg] = { name = p.name, pos = p.pos, node = p.node, kind = p.kind, q = p.q, wet = p.wet, m = m(at, pick) }
    out.m = out.m + m(at, pick)
    seen[pick], at = true, pick
  end
  return #out.stops > 0 and out or nil
end

return M
