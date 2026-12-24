-- How big a car's boot or bed really is. Career's cargo boxes (places.lua) only say where one is, and stand clear of its walls: a saloon's boot had floor left all round them,
-- "full" with half of it empty. So from there the floor is followed over the car's own triangles, as it was built, as far as it goes: level enough, no wall between, and in a
-- closed boot something over it (its lid, its roof): else it's the bumper. How high things may reach there is what's over it.
-- Pure (tests/test_floors.lua); places.lua hands it the triangles and keeps the answer for the car's version.
local M = {}

M.CELL = 0.05               -- m: a step of the floor (places.CELL)
M.OUT_M = 0.9               -- m from career's boxes it's looked for
M.UP_M = 0.24               -- m over the floor beside it a step is looked down on from: under a parcel shelf
M.OFF_M = 0.13              -- m the floor may be off career's boxes, up or down, where they stand ...
M.RISE_M = 0.22             -- ... and as it goes on, off what it is there
M.STEP_M = 0.065            -- m a step may be higher or lower than the one beside it: steeper, it's a wheel arch or a sill
M.WALLS = { 0.07, 0.16 }    -- m over the floor a wall is looked for between two steps
M.LEAST_M = 0.20            -- m of air over it, or it's no room
M.MORE_M = 0.12             -- m higher than career's boxes a thing may reach, if the lid lets it
M.UNDER_M = 0.02            -- m a thing stays under the lid
M.GAPS = 5                  -- steps with nothing over them that are still a boot: the seam between a lid and a roof (an estate's is 20 cm)
M.RECTS = 5                 -- the floor said in so many rectangles, for those who ask roughly
M.LIDS = { 'trunk', 'tailgate', 'hatch', 'decklid', 'liftgate', 'glass', 'window', 'door', 'cover', 'cap' }      -- parts that are over a boot or behind it, no floor of it
M.NOT = { 'occupant', 'wheel', 'tire' }
M.SKY_M = 1.1               -- m over the floor a thing may stand up to with the lid open

local function named(part, list)
  for _, w in ipairs(list) do if part:find(w, 1, true) then return true end end
  return false
end

-- How far along a ray (0 .. 1 of d) it cuts a triangle t = { ax, ay, az, bx, by, bz, cx, cy, cz }, or nil.
local function cut(t, ox, oy, oz, dx, dy, dz)
  local ax, ay, az = t[1], t[2], t[3]
  local e1x, e1y, e1z, e2x, e2y, e2z = t[4] - ax, t[5] - ay, t[6] - az, t[7] - ax, t[8] - ay, t[9] - az
  local px, py, pz = dy * e2z - dz * e2y, dz * e2x - dx * e2z, dx * e2y - dy * e2x
  local det = e1x * px + e1y * py + e1z * pz
  if det < 1e-12 and det > -1e-12 then return nil end
  local sx, sy, sz = ox - ax, oy - ay, oz - az
  local u = (sx * px + sy * py + sz * pz) / det
  if u < 0 or u > 1 then return nil end
  local qx, qy, qz = sy * e1z - sz * e1y, sz * e1x - sx * e1z, sx * e1y - sy * e1x
  local v = (dx * qx + dy * qy + dz * qz) / det
  if v < 0 or u + v > 1 then return nil end
  local k = (e2x * qx + e2y * qy + e2z * qz) / det
  return k >= 0 and k <= 1 and k or nil
end

-- The largest rectangles of a set of steps, one after the other: { { x0, x1, y0, y1 } ... } (m).
local function rects(on, nx, ny, x0, y0)
  local left, all, out = {}, 0, {}
  for i = 1, nx do left[i] = {} for j = 1, ny do left[i][j] = on[i][j] ~= nil if on[i][j] then all = all + 1 end end end
  local got = 0
  while #out < M.RECTS and got < 0.97 * all do
    local best, b
    local run = {}
    for i = 1, nx do
      -- (run[j]: how many steps before i, and it, are free in that row)
      for j = 1, ny do run[j] = left[i][j] and (run[j] or 0) + 1 or 0 end
      for j = 1, ny do
        local w = math.huge
        for k = j, ny do
          w = math.min(w, run[k])
          if w == 0 then break end
          local n = w * (k - j + 1)
          if n > (best or 0) then best, b = n, { i - w + 1, i, j, k } end
        end
      end
    end
    if not best or best < 6 then break end
    for i = b[1], b[2] do for j = b[3], b[4] do left[i][j] = false end end
    got = got + best
    out[#out + 1] = { x0 + (b[1] - 1) * M.CELL, x0 + b[2] * M.CELL, y0 + (b[3] - 1) * M.CELL, y0 + b[4] * M.CELL }
  end
  return out
end

-- zones: a boot's (places.boxZones), tris: { { ax, ay, az, bx, by, bz, cx, cy, cz, part's name } ... } (m, the car's frame). open: a bed, nothing need be over it. front: no farther
-- forward than this (y: where the last row of seats ends; a van's floor goes on to the pedals).
-- One zone in their place: { floor (most of it), low (its lowest), top (its highest), bed = open, rects, grid = { x0, y0, nx, ny, h = { [i] = { [j] = m } }, top = the same } }; or
-- nil: it can't be told.
function M.measure(zones, tris, open, front)
  local x0, x1, y0, y1, top = math.huge, -math.huge, math.huge, -math.huge, -math.huge
  local low = math.huge
  for _, z in ipairs(zones) do
    low, top = math.min(low, z.floor), math.max(top, z.top)
    for _, r in ipairs(z.rects) do x0, x1, y0, y1 = math.min(x0, r[1]), math.max(x1, r[2]), math.min(y0, r[3]), math.max(y1, r[4]) end
  end
  if x1 < x0 then return nil end
  local ox, oy = x0 - M.OUT_M, y0 - M.OUT_M
  local nx, ny = math.floor((x1 - x0 + 2 * M.OUT_M) / M.CELL + 0.5), math.floor((y1 - y0 + 2 * M.OUT_M) / M.CELL + 0.5)
  -- the triangles near each step (a ray asks only those)
  local near = {}
  for _, t in ipairs(tris) do
    local part = tostring(t[10] or '')
    if part ~= '' and not named(part, M.NOT) then
      local a0, a1 = math.min(t[1], t[4], t[7]), math.max(t[1], t[4], t[7])
      local b0, b1 = math.min(t[2], t[5], t[8]), math.max(t[2], t[5], t[8])
      if math.max(t[3], t[6], t[9]) > low - 0.4 then
        local lid = named(part, M.LIDS) and not part:find('body', 1, true)
        for i = math.max(1, math.floor((a0 - ox) / M.CELL)), math.min(nx, math.floor((a1 - ox) / M.CELL) + 2) do
          for j = math.max(1, math.floor((b0 - oy) / M.CELL)), math.min(ny, math.floor((b1 - oy) / M.CELL) + 2) do
            local k = i * 1000 + j
            local q = near[k]
            if not q then q = {} near[k] = q end
            q[#q + 1] = t
            q.lid = q.lid or {}
            q.lid[#q] = lid
          end
        end
      end
    end
  end
  front = math.min(front or -math.huge, y0)
  local none = {}
  local function at(i, j) return ox + (i - 0.5) * M.CELL, oy + (j - 0.5) * M.CELL end
  -- (the highest floor under a point; what's over it)
  local function down(i, j, from, far)
    local x, y = at(i, j)
    local q, best = near[i * 1000 + j] or none, nil
    for n = 1, #q do
      if not q.lid[n] then
        local k = cut(q[n], x + 0.0007, y + 0.0003, from, 0, 0, -far)
        if k and (not best or k < best) then best = k end
      end
    end
    return best and from - best * far
  end
  local function up(i, j, from, far)
    local x, y = at(i, j)
    local q, best = near[i * 1000 + j] or none, nil
    for n = 1, #q do
      local k = cut(q[n], x + 0.0007, y + 0.0003, from, 0, 0, far)
      if k and (not best or k < best) then best = k end
    end
    return best and from + best * far
  end
  local function wall(i, j, a, b, z)
    local x, y = at(i, j)
    local q = near[i * 1000 + j] or none
    for _, m in ipairs(M.WALLS) do
      for n = 1, #q do if cut(q[n], x, y, z + m, (a - i) * M.CELL, (b - j) * M.CELL, 0) then return true end end
    end
    return false
  end
  local h, roof, base, gap = {}, {}, {}, {}
  for i = 1, nx do h[i], roof[i] = {}, {} end
  -- the floor at a step, off m from b at most, and what's over it (from: that of the step it's reached from, for a seam in the lid; bare: how many such in a row); nil: it ends here
  local function look(i, j, b, off, from, bare)
    local z = down(i, j, b + M.UP_M, M.UP_M + off)
    if not z or z - b > off then return nil end
    local over = up(i, j, z + 0.03, 1.6)
    if not over and not open then
      if not from or bare >= M.GAPS then return nil end
      over, bare = from, bare + 1
    else over, bare = math.min(over and over - M.UNDER_M or math.huge, top + (open and 0 or M.MORE_M)), 0 end
    if over - z < M.LEAST_M then return nil end
    return z, over, bare
  end
  local all, list = 0, {}
  for _, z in ipairs(zones) do
    -- from where its boxes surely stand: the one nearest their middle that's as high as most ...
    local seeds, cx, cy, sum = {}, 0, 0, 0
    for _, r in ipairs(z.rects) do
      local a = (r[2] - r[1]) * (r[4] - r[3])
      cx, cy, sum = cx + a * (r[1] + r[2]) / 2, cy + a * (r[3] + r[4]) / 2, sum + a
      for i = math.max(1, math.ceil((r[1] - ox) / M.CELL + 0.5)), math.min(nx, math.floor((r[2] - ox) / M.CELL + 0.5)) do
        for j = math.max(1, math.ceil((r[3] - oy) / M.CELL + 0.5)), math.min(ny, math.floor((r[4] - oy) / M.CELL + 0.5)) do
          local f, o = look(i, j, z.floor, M.OFF_M)
          if f then seeds[#seeds + 1] = { i, j, f, o } end
        end
      end
    end
    all, cx, cy = all + sum, cx / sum, cy / sum
    table.sort(seeds, function(a, b) return a[3] < b[3] end)
    local mid = seeds[math.floor(#seeds / 2) + 1]
    local s, best
    for _, q in ipairs(seeds) do
      local x, y = at(q[1], q[2])
      local d = (x - cx) ^ 2 + (y - cy) ^ 2
      if math.abs(q[3] - mid[3]) < 0.02 and (not best or d < best) then s, best = q, d end
    end
    -- ... as far as it goes
    local n = #list + 1
    if s and h[s[1]][s[2]] == nil then
      h[s[1]][s[2]], roof[s[1]][s[2]], base[s[1] * 1000 + s[2]], gap[s[1] * 1000 + s[2]] = s[3], s[4], s[3], 0
      list[n] = { s[1], s[2] }
    end
    while list[n] do
      local i, j = list[n][1], list[n][2]
      local f0, b, g = h[i][j], base[i * 1000 + j], gap[i * 1000 + j]
      for k = 1, 4 do
        local a, c = i + (k == 1 and 1 or k == 2 and -1 or 0), j + (k == 3 and 1 or k == 4 and -1 or 0)
        if a >= 1 and a <= nx and c >= 1 and c <= ny and h[a][c] == nil and oy + (c - 0.5) * M.CELL >= front then
          local f, o, u = look(a, c, f0, M.STEP_M, roof[i][j], g)
          if f and math.abs(f - b) <= M.RISE_M and not wall(i, j, a, c, math.max(f0, f)) then
            h[a][c], roof[a][c], base[a * 1000 + c], gap[a * 1000 + c] = f, o, b, u
            list[#list + 1] = { a, c }
          end
        end
      end
      n = n + 1
    end
  end
  if #list < 12 then return nil end
  -- (its bounds; what's one step wide and sticks out is no floor)
  local i0, i1, j0, j1 = nx, 1, ny, 1
  local function has(i, j) return h[i] ~= nil and h[i][j] ~= nil end
  for _, q in ipairs(list) do
    local i, j = q[1], q[2]
    if (has(i - 1, j) or has(i + 1, j)) and (has(i, j - 1) or has(i, j + 1)) then
      i0, i1, j0, j1 = math.min(i0, i), math.max(i1, i), math.min(j0, j), math.max(j1, j)
    end
  end
  if i1 < i0 then return nil end
  local g = { x0 = ox + (i0 - 1) * M.CELL, y0 = oy + (j0 - 1) * M.CELL, nx = i1 - i0 + 1, ny = j1 - j0 + 1, h = {}, top = {} }
  local lowest, high, count, hs = math.huge, -math.huge, 0, {}
  for i = 1, g.nx do
    g.h[i], g.top[i] = {}, {}
    for j = 1, g.ny do
      local a, b = i + i0 - 1, j + j0 - 1
      if h[a][b] and (has(a - 1, b) or has(a + 1, b)) and (has(a, b - 1) or has(a, b + 1)) then
        g.h[i][j], g.top[i][j] = h[a][b], roof[a][b]
        lowest, high, count = math.min(lowest, h[a][b]), math.max(high, roof[a][b]), count + 1
        hs[count] = h[a][b]
      end
    end
  end
  if count * M.CELL ^ 2 < 0.5 * all then return nil end      -- (less than its boxes stand on: they know better)
  table.sort(hs)
  return { floor = hs[math.floor(count / 2) + 1], low = lowest, top = high, bed = open == true, rects = rects(g.h, g.nx, g.ny, g.x0, g.y0), grid = g, area = count * M.CELL ^ 2 }
end

-- The same floor with its lid open: how high things may reach now ({ [i] = { [j] = m } }): up to what's still over it, its shelf, the body, else the sky. tris: without the lid's own.
function M.sky(grid, tris)
  local near = {}
  for _, t in ipairs(tris) do
    local part = tostring(t[10] or '')
    if part ~= '' and not named(part, M.NOT) then
      for i = math.max(1, math.floor((math.min(t[1], t[4], t[7]) - grid.x0) / M.CELL)), math.min(grid.nx, math.floor((math.max(t[1], t[4], t[7]) - grid.x0) / M.CELL) + 2) do
        for j = math.max(1, math.floor((math.min(t[2], t[5], t[8]) - grid.y0) / M.CELL)), math.min(grid.ny, math.floor((math.max(t[2], t[5], t[8]) - grid.y0) / M.CELL) + 2) do
          local k = i * 1000 + j
          near[k] = near[k] or {}
          table.insert(near[k], t)
        end
      end
    end
  end
  local top, high = {}, -math.huge
  for i = 1, grid.nx do
    top[i] = {}
    for j = 1, grid.ny do
      local z = grid.h[i][j]
      if z then
        local x, y, best = grid.x0 + (i - 0.5) * M.CELL + 0.0007, grid.y0 + (j - 0.5) * M.CELL + 0.0003, nil
        for _, t in ipairs(near[i * 1000 + j] or {}) do
          local k = cut(t, x, y, z + 0.03, 0, 0, M.SKY_M)
          if k and (not best or k < best) then best = k end
        end
        top[i][j] = best and z + 0.03 + best * M.SKY_M - M.UNDER_M or z + M.SKY_M
        high = math.max(high, top[i][j])
      end
    end
  end
  return top, high
end

-- What a thing too big for the floor could lie on: how high the car's own metal is round it and behind it (tris: without a lid that's open), in the same steps:
-- { x0, y0, nx, ny, h = { [i] = { [j] = m } } }; no h: nothing there.
M.RIM_X, M.RIM_Y = 0.35, 2.0 -- m beside the floor, and behind it
function M.rim(grid, tris)
  local r = { x0 = grid.x0 - math.floor(M.RIM_X / M.CELL) * M.CELL, y0 = grid.y0, h = {} }
  r.nx, r.ny = grid.nx + 2 * math.floor(M.RIM_X / M.CELL), grid.ny + math.floor(M.RIM_Y / M.CELL)
  for i = 1, r.nx do r.h[i] = {} end
  local x1, y1 = r.x0 + r.nx * M.CELL, r.y0 + r.ny * M.CELL
  for _, t in ipairs(tris) do
    local part = tostring(t[10] or '')
    if part ~= '' and not named(part, M.NOT) and math.max(t[2], t[5], t[8]) > r.y0 and math.min(t[2], t[5], t[8]) < y1 and math.max(t[1], t[4], t[7]) > r.x0
      and math.min(t[1], t[4], t[7]) < x1 then
      local ux, uy, uz, vx, vy, vz = t[4] - t[1], t[5] - t[2], t[6] - t[3], t[7] - t[1], t[8] - t[2], t[9] - t[3]
      local long = math.sqrt(math.max(ux * ux + uy * uy, vx * vx + vy * vy, (ux - vx) ^ 2 + (uy - vy) ^ 2))
      local n = math.max(1, math.ceil(long / (0.8 * M.CELL)))
      for a = 0, n do
        for b = 0, n - a do
          local p, q = a / n, b / n
          local i, j = math.floor((t[1] + ux * p + vx * q - r.x0) / M.CELL) + 1, math.floor((t[2] + uy * p + vy * q - r.y0) / M.CELL) + 1
          if i >= 1 and i <= r.nx and j >= 1 and j <= r.ny then
            local z = t[3] + uz * p + vz * q
            if z > (r.h[i][j] or -math.huge) then r.h[i][j] = z end
          end
        end
      end
    end
  end
  return r
end

return M
