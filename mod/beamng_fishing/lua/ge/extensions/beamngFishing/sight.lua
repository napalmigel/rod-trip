-- What stands between your eyes and a thing: a car's panels, its windows, a wall. In a trip (on()) nothing is reached through them: a shut
-- boot is shut, an open one, a door that's missing or a window that's gone lets you in. A car's panels are its own collision triangles, read
-- from its nodes where they are now, so bent, open and torn-off ones count as they really hang.
-- blocked(from, to): is something in the way (items.lua's veil, outing.lua). open(car): which of a car's compartments (places.lua's) you can
-- reach into from where your eyes are: { boot = true, ... }, or nil: all of them (no trip on, nothing known of its places).
-- A hand is thicker than a ray: passes(from, to, r) wants five of them through, so a gap between a lid and the panel beside it lets nobody
-- in; and a boot whose lid is known (trip/lids.lua) and shut is shut, whatever a ray finds.
-- The rays are pure (cuts, tests/test_sight.lua); the rest is the game's side.
local M = {}
local trunk = require('beamngFishing/trunk')

M.NEAR_M = 0.05             -- m from the eyes that count for nothing (a panel you lean over)
M.EASE_M = 0.07             -- m before the thing itself: the floor it lies on, a lip it touches
M.NODES_S = 0.12            -- s a car's nodes are good for before they're read again
M.OPEN_S = 0.3              -- s an answer of open() is
M.CAR_M = 3.5               -- m from a car's box: farther off its panels aren't asked
M.FLOOR_UP = { 0.08, 0.20 }  -- m over a boot's floor: seen there, you can reach in (its room as the game has it is higher than its lid) ...
M.SEAT_UP = { 0.20, 0.35, 0.50 }   -- ... and over a seat ...
M.LEAN_UP = { 0.65, 0.80 }  -- ... and, a window gone, higher still: you lean in over its sill (a seat's cushion is far below it)
M.GLASS_S = 2.5             -- s between questions which of its windows are broken

M.HAND_M = 0.06             -- m: half as thick as what goes in for a thing in a boot ...
M.LOOSE_M = 0.03            -- ... and for a thing that lies there

local on = function() return false end
local lidsOf = function() return nil end   -- (vid) -> { { id = 'boot', kind, state } ... } or nil
function M.setup(fn, lids) on, lidsOf = fn, lids or lidsOf end
function M.on() return on() == true end

local cars = {}             -- vehicle id -> { data (weakly: it's megabytes a car), tris = { a, b, c, ... }, part = { ... }, nodes = { cid ... }, x, y, z (by cid), at, glass (part -> true), torn (a triangle's cid -> true), asked }
local opens = {}            -- vehicle id -> { at, list }
local clock = function() return os.clockhp() end

------------------------------------------------------------------------------------------
-- rays (pure)

-- The first triangle a ray cuts. o, d: from where, and all the way (not a unit vector: 0..1 along it), tris: node ids, three each; x, y, z: where
-- the nodes are; from, to: the part of the way that counts; skip(i): not the i-th triangle. Returns how far along (0..1) and which, or nil.
function M.cuts(ox, oy, oz, dx, dy, dz, tris, x, y, z, from, to, skip)
  local best, which = to, nil
  for i = 1, #tris, 3 do
    local a, b, c = tris[i], tris[i + 1], tris[i + 2]
    local ax, ay, az = x[a], y[a], z[a]
    if ax and x[b] and x[c] then
      local e1x, e1y, e1z = x[b] - ax, y[b] - ay, z[b] - az
      local e2x, e2y, e2z = x[c] - ax, y[c] - ay, z[c] - az
      local px, py, pz = dy * e2z - dz * e2y, dz * e2x - dx * e2z, dx * e2y - dy * e2x
      local det = e1x * px + e1y * py + e1z * pz
      if det > 1e-9 or det < -1e-9 then
        local inv = 1 / det
        local tx, ty, tz = ox - ax, oy - ay, oz - az
        local u = (tx * px + ty * py + tz * pz) * inv
        if u >= 0 and u <= 1 then
          local qx, qy, qz = ty * e1z - tz * e1y, tz * e1x - tx * e1z, tx * e1y - ty * e1x
          local w = (dx * qx + dy * qy + dz * qz) * inv
          if w >= 0 and u + w <= 1 then
            local t = (e2x * qx + e2y * qy + e2z * qz) * inv
            if t > from and t < best and not (skip and skip((i + 2) / 3)) then best, which = t, (i + 2) / 3 end
          end
        end
      end
    end
  end
  if which then return best, which end
end

-- Does the way from o along d (all of it) come within m of a box (centre c, axes a (three), half sizes h)?
function M.nearBox(o, d, c, a, h, m)
  local t0, t1 = 0, 1
  for i = 1, 3 do
    local s, v = (o - c):dot(a[i]), d:dot(a[i])
    local half = h[i] + m
    if math.abs(v) < 1e-9 then
      if math.abs(s) > half then return false end
    else
      local e0, e1 = (-half - s) / v, (half - s) / v
      if e0 > e1 then e0, e1 = e1, e0 end
      t0, t1 = math.max(t0, e0), math.min(t1, e1)
      if t0 > t1 then return false end
    end
  end
  return true
end

------------------------------------------------------------------------------------------
-- the cars' panels

local function learn(o)
  local id = o:getId()
  local cv = rawget(_G, 'core_vehicle_manager')
  local d = cv and cv.getVehicleData and cv.getVehicleData(id)
  local vd = d and d.vdata
  if not (vd and vd.triangles) then return nil end
  local c = cars[id]
  if c and c.data[1] == vd then return c end
  for old in pairs(cars) do if be.getObjectByID and not be:getObjectByID(old) then cars[old], opens[old] = nil, nil end end
  c = { data = setmetatable({ vd }, { __mode = 'v' }), tris = {}, part = {}, cid = {}, nodes = {}, x = {}, y = {}, z = {}, at = -1, glass = c and c.glass or {}, torn = {}, asked = -1 }
  local seen = {}
  for key, k in pairs(vd.triangles) do                    -- (its key is what the car itself calls the triangle's cid)
    if type(k) == 'table' and k.id1 and k.id2 and k.id3 and not k.wheelID then
      local n = #c.tris
      c.tris[n + 1], c.tris[n + 2], c.tris[n + 3] = k.id1, k.id2, k.id3
      c.part[(n + 3) / 3], c.cid[(n + 3) / 3] = k.partOrigin or false, k.cid or key
      for _, cid in ipairs({ k.id1, k.id2, k.id3 }) do
        if not seen[cid] then seen[cid] = true c.nodes[#c.nodes + 1] = cid end
      end
    end
  end
  cars[id] = c
  return c
end

local function read(o, c)
  local now = clock()
  if now - c.at < M.NODES_S and now >= c.at then return end
  c.at = now
  local p = o:getPosition()
  for i = 1, #c.nodes do
    local cid = c.nodes[i]
    local q = o:getNodePosition(cid)
    c.x[cid], c.y[cid], c.z[cid] = q.x + p.x, q.y + p.y, q.z + p.z
  end
end

local ASK = "if not bfishSight then extensions.load('bfishSight') end if bfishSight then bfishSight.broken() end"

-- (which of its windows and panels are gone is known in the car: lua/vehicle/extensions/bfishSight.lua answers with their parts' names)
function M.brokenIs(id, parts, tris)
  local c = cars[id]
  if not c then return end
  c.glass = {}
  for _, p in ipairs(parts or {}) do c.glass[p] = true end
  c.torn = {}
  for _, t in ipairs(tris or {}) do c.torn[t] = true end
end

local function cutBy(o, from, d, a, b)
  local bb = o:getSpawnWorldOOBB()
  local h = bb:getHalfExtents()
  if not M.nearBox(from, d, vec3(bb:getCenter()), { vec3(bb:getAxis(0)), vec3(bb:getAxis(1)), vec3(bb:getAxis(2)) }, { h.x, h.y, h.z }, 0.6) then return false end
  local c = learn(o)
  if not c then return false end
  local now = clock()
  if now - c.asked > M.GLASS_S or now < c.asked then
    c.asked = now
    o:queueLuaCommand(ASK)
  end
  read(o, c)
  local _, i = M.cuts(from.x, from.y, from.z, d.x, d.y, d.z, c.tris, c.x, c.y, c.z, a, b, (next(c.glass) or next(c.torn)) and function(k) return c.glass[c.part[k]] == true or c.torn[c.cid[k]] == true end or nil)
  return i ~= nil, i and c.part[i]
end

-- Is something in the way from the eyes to a thing (both vec3)? True and what (a car's part, 'wall'). Always false outside a trip.
function M.blocked(from, to)
  if not M.on() then return false end
  local d = to - from
  local len = d:length()
  if len < 0.2 then return false end
  local a, b = M.NEAR_M / len, 1 - M.EASE_M / len
  if castRayStatic and len > 0.6 then
    local ok, hit = pcall(castRayStatic, from, d / len, len)
    if ok and tonumber(hit) and hit < len - 0.25 then return true, 'wall' end
  end
  for i = 0, be:getObjectCount() - 1 do
    local o = be:getObject(i)
    local model = o and o.getJBeamFilename and o:getJBeamFilename()
    if model and not trunk.SKIP[model] and o.getSpawnWorldOOBB and not (o.getActive and not o:getActive()) and (o:getPosition() - from):length() < 12 then
      local hit, part = cutBy(o, from, d, a, b)
      if hit then return true, part end
    end
  end
  return false
end

-- Does something as thick as r (m) get from the eyes to it: the way itself and four beside it, all free?
function M.passes(from, to, r)
  if not M.on() then return true end
  if M.blocked(from, to) then return false end
  local d = to - from
  if d:length() < 0.2 then return true end
  local side = d:cross(vec3(0, 0, 1))
  side = side:length() > 1e-3 and side:normalized() or vec3(1, 0, 0)
  local up = side:cross(d):normalized()
  for _, o in ipairs({ side * r, side * -r, up * r, up * -r }) do
    if M.blocked(from + o, to + o) then return false end
  end
  return true
end
-- (items.lua's veil: is a loose thing out of reach)
function M.veil(from, to) return M.on() and not M.passes(from, to, M.LOOSE_M) end

------------------------------------------------------------------------------------------
-- a car's compartments

-- What its lids say to what the rays found (out: { boot = true ... }; bed: its load place is an open bed). Pure.
function M.heed(out, lids, bed)
  local tailgate, doorOpen
  for _, l in ipairs(lids or {}) do
    if l.id == 'boot' and l.state == 'shut' then out.boot = nil end
    if l.id == 'tailgate' then tailgate = l.state end
    if l.kind == 'door' and l.state ~= 'shut' then doorOpen = true end
  end
  if tailgate == 'shut' and not doorOpen and not bed and not out.window then out.boot = nil end
  out.window = nil
  return out
end

-- Which of them can be reached into. comps: places.lua's, f: the car's frame (places.lua), things: what's in it. seated: you sit in this car.
local function look(eye, comps, f, things, seated, window)
  local places = require('beamngFishing/places')
  local out = {}
  for _, c in ipairs(comps) do
    if c.blind then out[c.id] = true                   -- (nothing known of its places)
    elseif seated then out[c.id] = c.id ~= 'boot' or nil
    else
      for _, z in ipairs(c.zones) do
        for _, r in ipairs(z.rects) do
          local x, y = (r[1] + r[2]) / 2, (r[3] + r[4]) / 2
          for _, ups in ipairs({ z.seat and M.SEAT_UP or M.FLOOR_UP, z.seat and window and M.LEAN_UP or {} }) do
            for _, up in ipairs(ups) do
              if not out[c.id] and M.passes(eye, places.toWorld(f, { x, y, z.floor + up }), M.HAND_M) then out[c.id] = true end
            end
          end
        end
      end
      for _, t in ipairs(things or {}) do                -- (what lies in it, seen, can be had)
        if not out[c.id] and t.slot and t.slot.c == c.id and t.at then
          local l = places.look(t)
          if l and M.passes(eye, places.toWorld(f, (places.pose(l, t.at))), M.HAND_M) then out[c.id] = true end
        end
      end
    end
  end
  return out
end

-- ... from these eyes into a car (o) with these compartments and things in it.
function M.from(eye, o, comps, things, seated)
  local c = cars[o:getId()]
  local window = c and next(c.glass) ~= nil or nil
  local out, bed = look(eye, comps, require('beamngFishing/places').frame(o), things, seated, window), false
  for _, q in ipairs(comps) do bed = bed or q.name == 'Load bed' end
  out.window = window                                    -- (a window gone: the rays know best)
  return M.heed(out, lidsOf(o:getId()), bed)
end

-- car: trunk.lua's; comps: its compartments. nil: all of them.
function M.open(car, comps, things)
  if not M.on() then return nil end
  local o = be:getObjectByID(car.id)
  if not (o and comps) then return nil end
  local now, was = clock(), opens[car.id]
  if was and now - was.at < M.OPEN_S and now >= was.at then return was.list end
  local mine = getPlayerVehicle and getPlayerVehicle(0)
  local seated = mine ~= nil and mine:getId() == car.id
  local list = M.from(core_camera.getPosition(), o, comps, things, seated)
  opens[car.id] = { at = now, list = list }
  return list
end

function M.any(list) return list == nil or next(list) ~= nil end
function M.forget() cars, opens = {}, {} end

return M
