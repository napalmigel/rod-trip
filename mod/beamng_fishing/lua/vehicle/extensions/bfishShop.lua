-- The workshop's hands inside a car (any car: beamngFishing/trip/cars.lua loads this extension into it when it needs it).
-- A car can only get other parts, or torn joints whole again, by being made anew (the engine can't do either to a running car). So its
-- shape is written down before, by the names of its nodes, and put back into the new one after: dents, torn joints, which doors stand
-- open, the wear and paint of each part. In between it is held: forces that keep its body where it is, or on the jack, as if bolted to
-- the world.
--   save(file, token, cut) its shape into a file; answers { saved = token, ... }. cut: { path (a slot's), wheel, without, more }: also what is that unit's
--                          own (its dents, torn joints, wear), to go with it: the file's `cut`
--   restore(file, token, o) the shape of a file into this car (made anew, or another one of its model); answers { restored = token, off = m,
--                          broken = n }. Sent every frame until the new car's Lua is there: the first one counts, the old car's says nothing.
--                          o: { here = put where it stood when it was saved (else where it stands now), mend = { x, y, z, r } (its own frame: the
--                          joints torn in that ball stay whole), lift = m on the jack, leave = { [part's name] = true }: put as the model has it, add = { a unit put on: { path, wheel, nodes, beams, torn,
--                          cond } } }
--   mind(on)               its shape kept in memory from now on, as it was in the last seconds (wayout.lua: the world put a wall in its way); keep(ago): the one of so many s
--                          ago put by; before(file, token): that one into a file, answered as save does ({ saved = token, none = true }: there's none)
--   dress(km, looks)       an old car: its odometer, how worn its paint is (1: new)
--   paint(p, looks)        another colour, as old as that: each part of an old car has a paint of its own, which the vehicle's colour no longer reaches
--   aim(ox, oy, oz, dx, dy, dz, reach)  what the eyes' ray meets: answers { aim = { path (the part's), wheel, x, y, z, nx, ny, nz } or false }
--   wear()                 what's damaged: answers { wear = { [part path] = { beams, torn, bent } }, flat = { FL = true } }
--   seam(x, y, z, r)       the joints torn in that ball (world) that a weld would reach: answers { seam = { n, c = { x, y, z } (the ball in its own
--                          frame: restore's mend), at = { x, y, z ... (world) } } }
--   jack(h, speed)         held in the air, h m over where it stood (moved at speed m/s); nil: let go
-- Answers go to beamngFishing_core.tripSays('workshop', id, {...}).
local couple = require('bfishCouple')
local M = {}

M.HOLD_K = 400              -- 1/s^2: what holds it on the jack (a push of 200 N moves it half a millimetre)
M.HOLD_A = 14               -- m/s^2 (and rad/s^2): the most it pulls with
M.MARKS = 10                -- nodes of its shell that say where it is
M.FAR = { 25, 3, 0.6, 0.15 } -- m of its place on the car: farther, and a piece isn't put back where it lay (its joints stay torn). The second, when the car
                            -- flew apart with the first, and so on
M.JUMP_M = 1.5              -- m between where it was and where it is: it isn't the car that moved, but the world's origin
M.EASE_S = 1.3              -- s a car on its wheels is let go in, when an engine has come out of it or gone in
M.STEADY_S = 0.6            -- s after it is made anew until it's asked how it came out
M.DENT_M = 0.28             -- m a part's metal may be out of shape and take that along
M.WEAK_N, M.FIRM_S = 2e4, 0.9 -- N: a joint that bears less doesn't tear for so many s after a shape was put on. (An MD-Series truck's mirror, a dented LeGran's glass: the jolt of a car just
                            -- set down tore them. Taken out once as needless, after three stock cars in the game; the yard, tools/dev/bench/cars.py, has all of them.)
M.TIGHT_M = 0.012           -- m off its own length: a beam under load
M.SPRING_S = 1.8            -- s a new axle's springs take to come to their strength (let go at once, with no wheel on it, they tore its arms off)
M.GAP_M = 0.5               -- m two torn ends may be apart and still be welded: more, and the part is gone
M.WELD_KEEP = 0.25          -- of what a welded joint was pulled out of place stays: it's a weld, not a new car
M.SOFT_S = 1.2              -- s a mended joint or a new part takes to draw to its own length
M.LATCH_M = 0.25            -- m a door's latch that was shut may be off and still catch
M.OPEN_M = 0.06             -- m its halves stand apart: it's open, whatever its latch says

local steps = false         -- the physics step is ours
local held = nil            -- { marks = nodes, x, y, h = their middle's place, f, u = the way it faces, z = m lifted now, to = m, v = m/s, left = s or nil }
local soft = nil            -- { t, list = { { cid, from, to } } }
local springs = nil         -- { t, { beam } ... }: a new axle's, on their way to their strength
local firm = nil            -- { t, list = { { cid, its strength } } }: the weak joints while a shape settles
local drawn = nil           -- { t, till, list = { { beam, its beamPrecompression, its beamPrecompressionTime } } }: the joints the game draws to a length of ours
local due = nil             -- { t, token, places, latches, torn }: what is still to be looked at after a restore

local function answer(s) obj:queueGameEngineLua(string.format("if beamngFishing_core then beamngFishing_core.tripSays('workshop',%d,%s) end", obj:getId(), s)) end

------------------------------------------------------------------------------------------
-- names

-- Which wheel a node is of (its index), its hubcap's too: those have neither a name nor a wheel's number, only the axle they're on.
local function wheelOf(n)
  if n.wheelID then return n.wheelID end
  if type(n.name) == 'string' or not n.node1 then return nil end
  for i, w in pairs(v.data.wheels or {}) do
    if (w.node1 == n.node1 and w.node2 == n.node2) or (w.node1 == n.node2 and w.node2 == n.node1) then return i end
  end
end

-- cid -> its name: the model's own, or its place in its wheel (a tyre's nodes have none) or its hubcap; and the other way round. (Counted over the
-- whole car, the hubcaps' names moved on by nine with a wheel gone: a broken cap in front then broke the other three.)
local function nameNodes()
  local name, cid, count, order = {}, {}, {}, {}
  for _, n in pairs(v.data.nodes) do order[#order + 1] = n end
  table.sort(order, function(a, b) return a.cid < b.cid end)
  for _, n in ipairs(order) do
    local k = n.name
    if type(k) ~= 'string' or cid[k] then
      local i = wheelOf(n)
      local w = i and v.data.wheels and v.data.wheels[i]
      local g = (n.wheelID and 'w:' or 'c:') .. tostring(w and w.name or i or '?')
      count[g] = (count[g] or 0) + 1
      k = g .. ':' .. count[g]
    end
    name[n.cid], cid[k] = k, n.cid
  end
  return name, cid
end

-- A shape written down before the hubcaps had names of their own: they were 'w:?:1' .. over the whole car. Told apart again where they're as many now.
local function older(s, name)
  local caps, n = {}, 0
  for k in pairs(s.nodes) do if k:find('^w:%?:') then n = n + 1 end end
  if n == 0 then return end
  for c, k in pairs(name) do if k:find('^c:') then caps[#caps + 1] = c end end
  if #caps ~= n then return end
  table.sort(caps)
  local function one(k)
    local i = k:match('^w:%?:(%d+)$')
    return i and name[caps[tonumber(i)]] or k
  end
  local function beam(k)
    local p, q, more = k:match('^(.-)|(.-)(#%d+)$')
    if not p then p, q = k:match('^(.-)|(.-)$') end
    if not (p and (p:find('^w:%?:') or q:find('^w:%?:'))) then return k end
    p, q = one(p), one(q)
    if q < p then p, q = q, p end
    return p .. '|' .. q .. (more or '')
  end
  local function keys(t, by)
    local out = {}
    for k, x in pairs(t or {}) do out[by(k)] = x end
    return out
  end
  s.nodes, s.beams, s.tight, s.bent = keys(s.nodes, one), keys(s.beams, beam), s.tight and keys(s.tight, beam), keys(s.bent, beam)
  s.turn = s.turn and keys(s.turn, beam)
  for i, k in ipairs(s.torn) do s.torn[i] = beam(k) end
end

-- Every beam's name: its two nodes', and a number for the second of the same.
local function nameBeams(name)
  local out, count, order = {}, {}, {}
  for _, b in pairs(v.data.beams) do if b.id1 and b.id2 and name[b.id1] and name[b.id2] then order[#order + 1] = b end end
  table.sort(order, function(a, b) return a.cid < b.cid end)
  for _, b in ipairs(order) do
    local p, q = name[b.id1], name[b.id2]
    if q < p then p, q = q, p end
    local k = p .. '|' .. q
    count[k] = (count[k] or 0) + 1
    if count[k] > 1 then k = k .. '#' .. count[k] end
    out[#out + 1] = { k, b }
  end
  return out
end

------------------------------------------------------------------------------------------
-- where a car stands: the rigid move from the model's own places to the world's (Horn's quaternion), over its body

local function rot(q, x, y, z)
  local w, a, b, c = q[1], q[2], q[3], q[4]
  local tx, ty, tz = 2 * (b * z - c * y), 2 * (c * x - a * z), 2 * (a * y - b * x)
  return x + w * tx + b * tz - c * ty, y + w * ty + c * tx - a * tz, z + w * tz + a * ty - b * tx
end
M.rot = rot

-- pairs: { { px, py, pz, qx, qy, qz } ... }: q = R p + t. Returns { q = { w, x, y, z }, t = { x, y, z } }.
function M.fit(list)
  local drop, best = nil, nil
  for _ = 1, 3 do
    local n, a, b = 0, { 0, 0, 0 }, { 0, 0, 0 }
    for i, e in ipairs(list) do
      if not (drop and drop[i]) then
        n = n + 1
        for k = 1, 3 do a[k], b[k] = a[k] + e[k], b[k] + e[k + 3] end
      end
    end
    if n < 3 then return best end
    for k = 1, 3 do a[k], b[k] = a[k] / n, b[k] / n end
    local s = { { 0, 0, 0 }, { 0, 0, 0 }, { 0, 0, 0 } }
    for i, e in ipairs(list) do
      if not (drop and drop[i]) then
        for j = 1, 3 do for k = 1, 3 do s[j][k] = s[j][k] + (e[j] - a[j]) * (e[k + 3] - b[k]) end end
      end
    end
    local N = {
      { s[1][1] + s[2][2] + s[3][3], s[2][3] - s[3][2], s[3][1] - s[1][3], s[1][2] - s[2][1] },
      { s[2][3] - s[3][2], s[1][1] - s[2][2] - s[3][3], s[1][2] + s[2][1], s[3][1] + s[1][3] },
      { s[3][1] - s[1][3], s[1][2] + s[2][1], -s[1][1] + s[2][2] - s[3][3], s[2][3] + s[3][2] },
      { s[1][2] - s[2][1], s[3][1] + s[1][3], s[2][3] + s[3][2], -s[1][1] - s[2][2] + s[3][3] } }
    -- (its greatest eigenvector: by Jacobi's turns, exact also for a car that's upside down)
    local V = { { 1, 0, 0, 0 }, { 0, 1, 0, 0 }, { 0, 0, 1, 0 }, { 0, 0, 0, 1 } }
    for _ = 1, 40 do
      local p, r, big = 1, 2, 0
      for i = 1, 3 do for j = i + 1, 4 do if math.abs(N[i][j]) > big then p, r, big = i, j, math.abs(N[i][j]) end end end
      if big < 1e-12 then break end
      local th = 0.5 * math.atan2(2 * N[p][r], N[r][r] - N[p][p])
      local c, d = math.cos(th), math.sin(th)
      for k = 1, 4 do N[k][p], N[k][r] = c * N[k][p] - d * N[k][r], d * N[k][p] + c * N[k][r] end
      for k = 1, 4 do N[p][k], N[r][k] = c * N[p][k] - d * N[r][k], d * N[p][k] + c * N[r][k] end
      for k = 1, 4 do V[k][p], V[k][r] = c * V[k][p] - d * V[k][r], d * V[k][p] + c * V[k][r] end
    end
    local m = 1
    for i = 2, 4 do if N[i][i] > N[m][m] then m = i end end
    local q = { V[1][m], V[2][m], V[3][m], V[4][m] }
    local x, y, z = rot(q, a[1], a[2], a[3])
    best = { q = q, t = { b[1] - x, b[2] - y, b[3] - z } }
    -- (what hangs off it, or lies beside it, doesn't say how it stands)
    local off, sum = {}, 0
    for i, e in ipairs(list) do
      local px, py, pz = rot(q, e[1], e[2], e[3])
      off[i] = math.sqrt((px + best.t[1] - e[4]) ^ 2 + (py + best.t[2] - e[5]) ^ 2 + (pz + best.t[3] - e[6]) ^ 2)
      sum = sum + off[i]
    end
    local lim = math.max(0.03, 2.2 * sum / #list)
    drop = {}
    for i in ipairs(list) do drop[i] = off[i] > lim end
  end
  return best
end

-- This car now, in the world; at(cid): or as its nodes were (x, y, z).
local function stands(at)
  local base, list = obj:getPosition(), {}
  at = at or function(c) local p = obj:getNodePosition(c) return p.x + base.x, p.y + base.y, p.z + base.z end
  -- (a bumper lying down the road has no say in it: farther from the car's middle than it can be on it)
  local ref = v.data.nodes[v.data.refNodes[0].ref]
  local rx, ry, rz = at(ref.cid)
  for _, n in pairs(v.data.nodes) do
    local x, y, z = at(n.cid)
    if not wheelOf(n) and math.sqrt((x - rx) ^ 2 + (y - ry) ^ 2 + (z - rz) ^ 2)
      < math.sqrt((n.pos.x - ref.pos.x) ^ 2 + (n.pos.y - ref.pos.y) ^ 2 + (n.pos.z - ref.pos.z) ^ 2) + 3 then
      list[#list + 1] = { n.pos.x, n.pos.y, n.pos.z, x, y, z }
    end
  end
  return M.fit(list)
end

local function toWorld(f, x, y, z)
  local a, b, c = rot(f.q, x, y, z)
  return a + f.t[1], b + f.t[2], c + f.t[3]
end
local function toCar(f, x, y, z) return rot({ f.q[1], -f.q[2], -f.q[3], -f.q[4] }, x - f.t[1], y - f.t[2], z - f.t[3]) end

M.wheelOf, M.nameNodes, M.nameBeams, M.stands, M.toWorld, M.toCar = wheelOf, nameNodes, nameBeams, stands, toWorld, toCar      -- (bfishLook.lua's too)

------------------------------------------------------------------------------------------
-- held in place

local function hook()
  if not steps then
    steps = true
    enablePhysicsStepHook()
  end
end

-- A handful of its shell's nodes, spread over it: their middle says where it is. (The same ones each time it is made anew.)
local function marks()
  local ref = v.data.refNodes[0].ref
  local home = v.data.nodes[ref].partOrigin
  local list = {}
  for _, n in pairs(v.data.nodes) do if n.name and n.partOrigin == home then list[#list + 1] = n end end
  table.sort(list, function(p, q) return tostring(p.name) < tostring(q.name) end)
  local out, d, cur = {}, {}, v.data.nodes[ref]
  while cur and #out < M.MARKS do                      -- (the next one is the one farthest from those taken)
    out[#out + 1] = cur.cid
    local far, farD = nil, 0.05
    for i, n in ipairs(list) do
      d[i] = math.min(d[i] or math.huge, (n.pos.x - cur.pos.x) ^ 2 + (n.pos.y - cur.pos.y) ^ 2 + (n.pos.z - cur.pos.z) ^ 2)
      if d[i] > farD then far, farD = n, d[i] end
    end
    cur = far
  end
  return out
end

-- Held as one piece: the whole car accelerated toward its place, every node alike. (Springs on its nodes, tried first, shook the light ones
-- to pieces: they are as stiff as the physics bears already.) left: s, nil: until told; z: m lifted already; at: { [cid] = its place, lifted };
-- f, u: the way it faces.
local function grip(z, at, f, u)
  held = { marks = marks(), z = z or 0, to = z or 0, v = 0.1, ref = v.data.refNodes[0].ref, x = 0, y = 0, h = 0 }
  local base = obj:getPosition()
  for _, c in ipairs(held.marks) do
    local p = at and at[c]
    if not p then
      local q = obj:getNodePosition(c)
      p = { q.x + base.x, q.y + base.y, q.z + base.z }
    end
    held.x, held.y, held.h = held.x + p[1] / #held.marks, held.y + p[2] / #held.marks, held.h + p[3] / #held.marks
  end
  held.h = held.h - held.z
  held.f, held.u = vec3(f or obj:getDirectionVector()):normalized(), vec3(u or obj:getDirectionVectorUp()):normalized()
  hook()
end

local lin, ang = vec3(), vec3()
function M.onPhysicsStep(dt)
  if not held then return end
  if held.z ~= held.to then
    local s = held.v * dt
    held.z = held.z < held.to and math.min(held.to, held.z + s) or math.max(held.to, held.z - s)
  end
  local bx, by, bz = obj:getPositionXYZ()
  local list, n = held.marks, #held.marks
  local x, y, z, vx, vy, vz = bx, by, bz, 0, 0, 0
  for i = 1, n do
    local p, u = obj:getNodePosition(list[i]), obj:getNodeVelocityVector(list[i])
    x, y, z = x + p.x / n, y + p.y / n, z + p.z / n
    vx, vy, vz = vx + u.x / n, vy + u.y / n, vz + u.z / n
  end
  -- (a metre off from one step to the next isn't the car: the world has another origin now, as BeamNG.Earth's gets one. It's held where it is)
  if (held.x - x) ^ 2 + (held.y - y) ^ 2 + (held.h + held.z - z) ^ 2 > M.JUMP_M ^ 2 then
    held.x, held.y, held.h = x, y, z - held.z
    held.f, held.u = vec3(obj:getDirectionVector()), vec3(obj:getDirectionVectorUp())      -- (a tow truck set it down the other way round)
  end
  -- (its turning: from the marks about their middle)
  local wx, wy, wz, rr = 0, 0, 0, 1e-6
  for i = 1, n do
    local p, u = obj:getNodePosition(list[i]), obj:getNodeVelocityVector(list[i])
    local rx, ry, rz = p.x + bx - x, p.y + by - y, p.z + bz - z
    local ux, uy, uz = u.x - vx, u.y - vy, u.z - vz
    wx, wy, wz = wx + ry * uz - rz * uy, wy + rz * ux - rx * uz, wz + rx * uy - ry * ux
    rr = rr + (rx * rx + ry * ry + rz * rz) * 2 / 3
  end
  wx, wy, wz = wx / rr, wy / rr, wz / rr
  local ease = held.left and math.max(0, math.min(1, held.left / (held.over or 0.4))) or 1            -- (let go softly)
  local k, c = M.HOLD_K * ease, 2 * math.sqrt(M.HOLD_K) * ease
  local function lim(a) return math.max(-M.HOLD_A, math.min(M.HOLD_A, a)) end
  lin:set(lim((held.x - x) * k - vx * c), lim((held.y - y) * k - vy * c), lim((held.h + held.z - z) * k - vz * c) + 9.81 * ease * math.min(1, held.z / 0.02))
  local f, u = obj:getDirectionVector(), obj:getDirectionVectorUp()
  local ex = (f.y * held.f.z - f.z * held.f.y + u.y * held.u.z - u.z * held.u.y) * 0.6
  local ey = (f.z * held.f.x - f.x * held.f.z + u.z * held.u.x - u.x * held.u.z) * 0.6
  local ez = (f.x * held.f.y - f.y * held.f.x + u.x * held.u.y - u.y * held.u.x) * 0.6
  ang:set(lim(ex * k - wx * c), lim(ey * k - wy * c), lim(ez * k - wz * c))
  obj:applyClusterLinearAngularAccel(held.ref, lin, ang)
  if held.left then
    held.left = held.left - dt
    if held.left <= 0 then held = nil end
  end
end

-- The jack: h m over where it stood.
function M.jack(h, speed)
  if not h then
    if held then held.left = 0.4 end
    return
  end
  if not held or held.left then grip(0) end
  held.left, held.to, held.v = nil, h, speed or 0.1
end
function M.lift() return held and held.z or 0 end

------------------------------------------------------------------------------------------
-- the shape, out and in

-- The two halves of a latch: how far apart they stand (m), or nil.
local function gapOf(d)
  local best
  for _, p in ipairs(tableFromHeaderTable(d.couplerNodes)) do
    local _, _, l = couple.nearest(p)
    if l and (not best or l < best) then best = l end
  end
  return best
end

-- The latches of its doors, by the names of their controllers: 'attached', 'detached', 'broken' ... The metal has the last word: a controller goes
-- on saying 'attached' when something else has opened its lid.
local function latches()
  local out = {}
  for _, c in pairs(controller.getAllControllers()) do
    if c.typeName == 'advancedCouplerControl' and c.getGroupState then out[c.name] = c.getGroupState() end
  end
  for _, d in pairs(v.data.controller or {}) do
    if d.name and d.couplerNodes and out[d.name] == 'attached' and (gapOf(d) or 0) > M.OPEN_M then out[d.name] = 'detached' end
  end
  return out
end

-- Is it of what the car is built on (its body, its frame)?
local function shell(n)
  local o = tostring(n.partOrigin)
  return o == v.data.nodes[v.data.refNodes[0].ref].partOrigin or o:find('_body', 1, true) ~= nil or o:find('_frame', 1, true) ~= nil or o:find('chassis', 1, true) ~= nil
end

local function under(path, slot) return path ~= nil and path:sub(1, #slot) == slot end

-- Is this path of a unit's own (cut: { path, without = { slots in it that are units themselves } })?
local function ofCut(path, cut)
  if not under(path, cut.path) then return false end
  for _, p in ipairs(cut.without or {}) do if under(path, p) then return false end end
  return true
end

-- What is a unit's own: its dents (against itself: a straight door on a bent car has none), its torn joints, its parts' wear.
local function own(cut, name, places, s)
  local mine, list = {}, {}
  for _, n in pairs(v.data.nodes) do
    local w = wheelOf(n)
    w = w and v.data.wheels[w]
    local yes
    if cut.wheel then yes = w and w.name == cut.wheel else yes = not w and ofCut(n.partPath, cut) end
    if yes then
      local p = places[name[n.cid]]
      mine[name[n.cid]] = true
      list[#list + 1] = { n.pos.x, n.pos.y, n.pos.z, p[1], p[2], p[3], name[n.cid] }
    end
  end
  local out = { nodes = {}, beams = {}, torn = {}, cond = {}, plain = true, still = true }       -- (still: no turn of the wheel is in its lengths)
  local f = not cut.wheel and #list > 3 and M.fit(list)
  for _, e in ipairs(f and list or {}) do
    local x, y, z = toCar(f, e[4], e[5], e[6])
    x, y, z = x - e[1], y - e[2], z - e[3]
    -- (more than DENT_M is no dent: a bonnet's own catch stays on the car when it's open, a metre from the rest of it)
    local d2 = x * x + y * y + z * z
    if d2 > 0.004 ^ 2 and d2 < M.DENT_M ^ 2 then out.nodes[e[7]] = { x, y, z } end
  end
  local function both(k)
    local p, q = k:match('^(.-)|(.-)$')
    return mine[p] and mine[(q:gsub('#%d+$', ''))]
  end
  for k, l in pairs(s.beams) do if both(k) then out.beams[k] = l end end
  out.loose = 0                                        -- (of those that held it to the car, so many are torn)
  for _, k in ipairs(s.torn) do
    if both(k) then out.torn[#out.torn + 1] = k
    else
      local p, q = k:match('^(.-)|(.-)$')
      if mine[p] or mine[(q:gsub('#%d+$', ''))] then out.loose = out.loose + 1 end
    end
  end
  for path, c in pairs(s.cond or {}) do if ofCut(path, cut) then out.cond[path:sub(#cut.path + 1)] = c end end
  return out
end

-- What has been torn off and lies far away. far(node). Returns { [slot path] = true } of the parts of which nothing is left on the car, the
-- topmost only, and { [wheel] = true }.
function M.lostOf(far)
  local all, wheel, slots, rolled = {}, {}, {}, {}
  for _, n in pairs(v.data.nodes) do
    local yes = far(n)
    local w = n.wheelID and v.data.wheels and v.data.wheels[n.wheelID]
    if w then wheel[w.name] = wheel[w.name] ~= false and yes end
    local s = type(n.partPath) == 'string' and n.partPath:match('^(.*/)[^/]*$') or nil
    while s do
      all[s] = all[s] ~= false and yes
      s = s:match('^(.*/)[^/]+/$')
    end
  end
  for s, yes in pairs(all) do
    local up = s:match('^(.*/)[^/]+/$')
    if yes and up and not all[up] then slots[s] = true end
  end
  for w, yes in pairs(wheel) do if yes then rolled[w] = true end end
  return slots, rolled
end

-- The joints the game itself makes longer and shorter: the steering's, a tipper's, a spoiler's: beam -> its hydro. (By beamCID, never bcid: a gear lever's or a transfer case's is turned
-- by its angle, and its bcid is a torsion bar's number. Taken for a beam's, it made some joint of the engine four times as long: 0.4.0-alpha.1 tore a pickup's, 25 December 2026.)
local function turning()
  local out, h = {}, rawget(_G, 'hydros')
  for _, x in ipairs(h and h.hydros or {}) do
    local c = x.beamCID
    if c then out[c] = x end
  end
  return out
end
-- Such a joint as far out as it was: to = its length by its own one. (Said to the engine at once: the game itself says it only when it wants the joint somewhere else, and one that's
-- where it's wanted, a lamp that's up, a wheel still held, would stay at its own length.)
function M.turn(h, to)
  h.state = math.max(tonumber(h.inLimit) or 0.5, math.min(tonumber(h.outLimit) or 1.5, to))
  if h.fsetRelDeformedDisplacement then h.fsetRelDeformedDisplacement(obj, h.bcid, h.state) end
end

-- One joint into a shape s (its name k, its beam's cid c; turns: the game's own hydros).
local function joint(s, k, c, turns)
  if obj:beamIsBroken(c) then s.torn[#s.torn + 1] = k
  else
    local l = obj:getBeamRestLength(c)
    local r = obj:getBeamRefLength(c)
    -- (a turned wheel is no bent rod: how far it's turned is written down by itself, or it would be its straight on from then on)
    local t = turns[c] and tonumber(turns[c].state) or 1
    if math.abs(t - 1) > 1e-4 then l, s.turn[k] = t > 0.05 and l / t or r, t end             -- (drawn all the way in, its own length can't be told: the model's)
    if math.abs(l - r) > 1e-4 then s.beams[k] = l end
    if math.abs(obj:getBeamLength(c) - l) > M.TIGHT_M then s.tight[k] = true end          -- (a spring, a strut: under load as it stands)
  end
  local d = obj:getBeamDeformation(c)
  if d > 0 then s.bent[k] = d end
end

-- What of it lies far off (lost, rolled), and its nodes kept as how far each is from where its model has it: with a part gone the game may take a node from another part, 10 cm on: a
-- pickup's front where its light was. It goes to its new place, as far off it as it was.
local function offsets(s, name)
  s.lost, s.rolled = M.lostOf(function(n)
    local p = s.nodes[name[n.cid]]
    return (p[1] - n.pos.x) ^ 2 + (p[2] - n.pos.y) ^ 2 + (p[3] - n.pos.z) ^ 2 > M.FAR[1] ^ 2
  end)
  for _, n in pairs(v.data.nodes) do
    local p = s.nodes[name[n.cid]]
    p[1], p[2], p[3] = p[1] - n.pos.x, p[2] - n.pos.y, p[3] - n.pos.z
  end
  return s
end

function M.shape(cut)
  local name, turns = nameNodes(), turning()
  local f, base = stands(), obj:getPosition()
  local s = { v = 2, model = v.data.model, fit = f, tight = {}, nodes = {}, beams = {}, turn = {}, torn = {}, bent = {}, latches = latches(), lift = held and held.z or 0 }
  for cid, k in pairs(name) do
    local p = obj:getNodePosition(cid)
    local x, y, z = toCar(f, p.x + base.x, p.y + base.y, p.z + base.z)
    s.nodes[k] = { x, y, z }
  end
  for _, e in ipairs(nameBeams(name)) do joint(s, e[1], e[2].cid, turns) end
  s.coupled = true                                     -- (written down with its couplers closed: bfishCouple.lua. Before that they may have been opened by us)
  -- (an engine's too: its km and what it has suffered are the game's own numbers, all of them in here. plain: no wear of ours is in it, as there was once)
  local ok, cond = pcall(partCondition.getConditions)
  s.cond, s.plain = ok and cond or nil, true
  local w, h = obj:getDirectionVector(), obj:getDirectionVectorUp()
  if held then w, h = held.f, held.u s.hold = { held.x, held.y, held.h } end
  s.f, s.u = { w.x, w.y, w.z }, { h.x, h.y, h.z }
  s.key, s.brake = electrics.values.ignitionLevel, electrics.values.parkingbrake
  s.lamps = { electrics.values.lights_state or 0, electrics.values.fog or 0, electrics.values.hazard_enabled or 0 }
  if cut then
    s.cut = own(cut, name, s.nodes, s)
    if cut.more then                                     -- (what comes off with it as things of their own)
      s.cut.more = {}
      for i, c in ipairs(cut.more) do s.cut.more[i] = own(c, name, s.nodes, s) end
    end
  end
  return offsets(s, name)
end

local function written(file, token, s)
  M.old = token                                        -- (this Lua is the old car's from now on)
  jsonWriteFile(file, s, false)
  local open = {}
  for k, how in pairs(s.latches) do if how ~= 'attached' then open[#open + 1] = string.format('[%q]=true', k) end end
  local function set(t)
    local o = {}
    for k in pairs(t) do o[#o + 1] = string.format('[%q]=true', k) end
    return table.concat(o, ',')
  end
  answer(string.format('{saved=%q,torn=%d,lift=%.3f,run=%s,open={%s},lost={%s},rolled={%s}}', token, #s.torn, s.lift, tostring((electrics.values.rpm or 0) > 200),
    table.concat(open, ','), set(s.lost), set(s.rolled)))
end
function M.save(file, token, cut) written(file, token, M.shape(cut)) end

------------------------------------------------------------------------------------------
-- as it was a moment ago: where its nodes are is read in one go, every NODES_S; its joints, thousands of them, a few a frame, and only again once something has been bent. A blow that
-- comes in between leaves the last whole reading as it is.

M.NODES_S = 0.4             -- s between two looks at where it stands and hangs ...
M.SETS = 6                  -- ... and so many of them kept
M.FEW = 160                 -- joints read a frame ...
M.PARTS = 6                 -- ... and parts' wear (all of them in one frame: 7 ms)
M.CALM_S = 0.6              -- s without a new dent before they're read again
M.BENT = 25                 -- J taken up by its metal: less is no dent
local minds = nil           -- { name, list (its nodes), beams, turns, sets = { { t, p = { x, y, z ... }, turn, f, u, key, brake } ... }, copies = { { t, energy, s } ... }, t, calm, energy, scan }

function M.mind(on)
  if not on then minds = nil return end
  if minds then return end
  local name, list = nameNodes(), {}
  for _, n in pairs(v.data.nodes) do list[#list + 1] = n.cid end
  minds = { name = name, list = list, beams = nameBeams(name), turns = turning(), sets = {}, copies = {}, t = 0, nodesIn = 0, calm = M.CALM_S, energy = beamstate.damage or 0 }
end

local function stood(m)
  local s = #m.sets >= M.SETS and table.remove(m.sets, 1) or { p = {}, turn = {} }
  local base, p, w, h = obj:getPosition(), s.p, obj:getDirectionVector(), obj:getDirectionVectorUp()
  for i, c in ipairs(m.list) do
    local q = obj:getNodePosition(c)
    p[3 * i - 2], p[3 * i - 1], p[3 * i] = q.x + base.x, q.y + base.y, q.z + base.z
  end
  s.t, s.f, s.u, s.key, s.brake = m.t, { w.x, w.y, w.z }, { h.x, h.y, h.z }, electrics.values.ignitionLevel, electrics.values.parkingbrake
  for c, x in pairs(m.turns) do s.turn[c] = tonumber(x.state) end
  m.sets[#m.sets + 1] = s
end

-- The game reads the wear of every part in one go (partCondition.getConditions); what it does that with, a part at a time: its parts and fn(part), or nil.
local function wearers()
  local g, up = debug and debug.getupvalue, {}
  for i = 1, g and 12 or 0 do
    local k, x = g(partCondition.getConditions, i)
    if not k then break end
    up[k] = x
  end
  if type(up.activeParts) ~= 'table' or type(up.getCondition) ~= 'function' or type(up.hasSetPartCondition) ~= 'table' or not next(up.hasSetPartCondition) then return nil end
  local list = {}
  for k in pairs(up.activeParts) do list[#list + 1] = k end
  return list, up.getCondition
end

local function remember(dt)
  local m = minds
  if held or soft or springs or due then return end       -- (somebody works on it)
  m.t, m.nodesIn = m.t + dt, m.nodesIn - dt
  if m.nodesIn <= 0 then m.nodesIn = M.NODES_S stood(m) end
  local energy = beamstate.damage or 0
  if math.abs(energy - m.energy) > M.BENT then m.energy, m.calm, m.scan = energy, 0, nil else m.calm = m.calm + dt end
  local last = m.copies[#m.copies]
  if not m.scan and m.calm >= M.CALM_S and not (last and last.energy == m.energy) then
    m.scan = { i = 0, s = { tight = {}, beams = {}, turn = {}, torn = {}, bent = {} } }
  end
  local scan = m.scan
  if not scan then return end
  if scan.i < #m.beams then
    for i = scan.i + 1, math.min(#m.beams, scan.i + M.FEW) do joint(scan.s, m.beams[i][1], m.beams[i][2].cid, m.turns) end
    scan.i = scan.i + M.FEW
    if scan.i >= #m.beams then scan.s.latches = latches() end
    return
  end
  if not scan.worn then
    scan.parts, scan.wear = wearers()
    scan.worn, scan.s.cond = 0, {}
    if not scan.parts then
      local ok, cond = pcall(partCondition.getConditions)
      scan.s.cond, scan.parts = ok and cond or nil, {}
    end
    return
  end
  for i = scan.worn + 1, math.min(#scan.parts, scan.worn + M.PARTS) do
    local ok, c = pcall(scan.wear, scan.parts[i])
    if ok then scan.s.cond[scan.parts[i]] = c end
  end
  scan.worn = scan.worn + M.PARTS
  if scan.worn < #scan.parts then return end
  m.scan = nil
  m.copies[#m.copies + 1] = { t = m.t, energy = m.energy, s = scan.s }
  if #m.copies > 2 then table.remove(m.copies, 1) end
end

-- (in a blow: nothing of it is in what's put by. The one who asked hears whether there was anything: beamngFishing_core.tripSays('career', id, { kept = true or false }))
function M.keep(ago)
  local m = minds
  local function told(is) obj:queueGameEngineLua(string.format("if beamngFishing_core then beamngFishing_core.tripSays('career',%d,{kept=%s}) end", obj:getId(), tostring(is))) end
  if not m then return told(false) end
  local to, set, copy = m.t - ago, nil, nil
  for i = #m.sets, 1, -1 do if m.sets[i].t <= to then set = m.sets[i] break end end
  for i = #m.copies, 1, -1 do if m.copies[i].t <= to then copy = m.copies[i] break end end
  if not (set and copy) then m.kept = nil return told(false) end
  local p, turn = {}, {}
  for i, x in ipairs(set.p) do p[i] = x end
  for c, x in pairs(set.turn) do turn[c] = x end
  m.kept = { p = p, turn = turn, f = set.f, u = set.u, key = set.key, brake = set.brake, s = copy.s }
  told(true)
end

function M.before(file, token)
  local m = minds
  local k = m and m.kept
  if not k then M.old = token answer(string.format('{saved=%q,none=true}', token)) return end
  m.kept = nil
  local at = {}
  for i, c in ipairs(m.list) do at[c] = { k.p[3 * i - 2], k.p[3 * i - 1], k.p[3 * i] } end
  local f = stands(function(c) local p = at[c] return p[1], p[2], p[3] end)
  local c = k.s
  local s = { v = 2, model = v.data.model, fit = f, tight = c.tight, nodes = {}, beams = c.beams, turn = {}, torn = c.torn, bent = c.bent, latches = c.latches, lift = 0, cond = c.cond, plain = true, coupled = true,
    f = k.f, u = k.u, key = k.key, brake = k.brake }
  for cid, name in pairs(m.name) do s.nodes[name] = { toCar(f, at[cid][1], at[cid][2], at[cid][3]) } end
  -- (the steering as it was when it stood so, not when its joints were read)
  for _, b in ipairs(m.beams) do
    local t = k.turn[b[2].cid]
    if t and math.abs(t - 1) > 1e-4 then s.turn[b[1]] = t end
  end
  written(file, token, offsets(s, m.name))
end

-- A unit's own alone (cut, as save's), for one that comes off out of sight (cars.hide).
function M.snip(file, token, cut)
  jsonWriteFile(file, { cut = M.shape(cut).cut }, false)
  answer(string.format('{saved=%q}', token))
end

-- A car made comes with its engine running: the key and the handbrake as they were.
function M.rest(key, brake)
  if electrics.setIgnitionLevel and (tonumber(key) or 0) < 2 then electrics.setIgnitionLevel(tonumber(key) or 0) end
  if tonumber(brake) then input.event('parkingbrake', tonumber(brake), 1) end
end
-- The lamps that were on, on: { its lights (1, 2: high), fog, the hazards }.
function M.lamps(l)
  if type(l) ~= 'table' then return end
  local function on(i) return l[i] == true or (tonumber(l[i]) or 0) > 0 end
  if on(1) and electrics.setLightsState then electrics.setLightsState(l[1]) end
  if on(2) and electrics.set_fog_lights then electrics.set_fog_lights(true) end
  if on(3) and electrics.set_warn_signal then electrics.set_warn_signal(true) end
end

function M.dress(km, looks)
  M.rest(0, 1)
  M.deafen()                                           -- (dropping on its wheels is no blow)
  if km > 0 or looks < 1 then M.wearOut(km, looks) end
end
M.FADED_M = 8e8             -- (partCondition.lua's wearEndOdometer: m after which a paint can't fade any more)
function M.paint(p, looks)
  if partCondition.setAllPartPaints then partCondition.setAllPartPaints({ p, deepcopy(p), deepcopy(p) }, M.FADED_M * (1 - math.max(0, math.min(1, tonumber(looks) or 1)))) end
end
-- A car's conditions put on it, also on one that has some (an old car gets its km, then those of its shape): the game is told to forget the first ones, or it writes an error for each part ('... twice').
function M.condition(...)
  if partCondition.reset and partCondition.setResetSnapshotKey then
    partCondition.setResetSnapshotKey(nil)               -- (else it would put the first ones back)
    partCondition.reset()
  end
  return partCondition.initConditions(...)
end
function M.wearOut(km, looks) M.condition(nil, (tonumber(km) or 0) * 1000, 1, tonumber(looks) or 1) end

-- An engine without its ECU, or its intake: not even its starter turns (trip/smalls.lua tells each car made without one).
-- (still: it's whole, only without that: bfishFluids.lua doesn't take it for one that has seized)
M.still = false
function M.dead()
  local e = powertrain.getDevice('mainEngine')
  if e and e.disable and not e.isDisabled then e:disable() M.still = true end
end

local function firmly(on, but)
  if on and obj.setBeamStrength then
    firm = { t = 0, list = {} }
    for _, b in pairs(v.data.beams) do
      local n = tonumber(b.beamStrength)
      if b.cid and n and n > 0 and n < M.WEAK_N and not but[b.cid] and not obj:beamIsBroken(b.cid) then
        obj:setBeamStrength(b.cid, 10 * M.WEAK_N)
        firm.list[#firm.list + 1] = { b.cid, n }
      end
    end
  elseif not on and firm then
    for _, e in ipairs(firm.list) do if not obj:beamIsBroken(e[1]) then obj:setBeamStrength(e[1], e[2]) end end
    firm = nil
  end
end
-- Struts and arms the game draws to their length in a car's first half second (beamPrecompressionTime), from the model's own, whatever length they were given: a dented Covet's upper arm
-- was pulled straight again, 7 mm at 6 MN/m, and tore, each time the car was made anew. So the game is told to draw it to the length it had, at once; its own numbers come back after that
-- (they're the ones a reset goes by).
function M.draw(b, l)
  local r = type(b.beamPrecompressionTime) == 'number' and b.beamPrecompressionTime > 0 and obj:getBeamRefLength(b.cid) or 0
  if r <= 0 then return end
  drawn = drawn or { t = 0, till = 0, list = {} }
  drawn.list[#drawn.list + 1] = { b, b.beamPrecompression, b.beamPrecompressionTime }
  b.beamPrecompression, b.beamPrecompressionTime = l / r, 1e-6
end
local function undraw()
  for _, e in ipairs(drawn and drawn.list or {}) do e[1].beamPrecompression, e[1].beamPrecompressionTime = e[2], e[3] end
  drawn = nil
end

-- What a beam that isn't as it was goes to, a little a frame.
local function soften(list)
  if #list > 0 then soft = { t = 0, list = list } end
end

-- The latches that weren't shut let go. The new car is made with every lid shut and asks for its latches at once, before anything of ours runs,
-- and that can't be called off: a bonnet put back where it stood open was still tied to its catch, 40 kN over a metre, and tore the car to pieces
-- in the first tenth of a second (a player's Miramar, 24 December 2026: 97 joints, 242 with its doors open too). So cars.lua has the car made
-- without that first catch where a lid was open (config.bfish.open); this is for what has caught all the same.
local function release(state)
  local asked = false
  for _, d in pairs(v.data.controller or {}) do
    if d.name and d.couplerNodes and state[d.name] ~= nil and state[d.name] ~= 'attached' then
      for _, p in ipairs(tableFromHeaderTable(d.couplerNodes)) do
        asked = asked or (p.couplingStartRadius or false) ~= false
        local a = beamstate.nodeNameMap[p.cid1]
        if a then obj:detachCoupler(a, 0) end
        for _, to in ipairs(type(p.cid2) == 'table' and p.cid2 or { p.cid2 }) do
          local b = beamstate.nodeNameMap[to]
          if b then obj:detachCoupler(b, 0) end
        end
      end
    end
  end
  return asked
end

-- The latches that were shut catch again, from as far as they stand off, and those of a lid that's just been put on, whatever they said without it.
-- (commitLoad opens them all, and tells nobody: their controllers go on saying 'attached')
local function catch(state, new)
  for _, d in pairs(v.data.controller or {}) do
    if d.name and d.couplerNodes then
      for _, p in ipairs(tableFromHeaderTable(d.couplerNodes)) do
        local a, b, l = couple.nearest(p)
        if l and (state[d.name] == 'attached' or new[a] or new[b]) and l < M.LATCH_M then
          obj:attachLocalCoupler(a, b, p.autoCouplingStrength or 40000, M.LATCH_M, p.autoCouplingLockRadius or 0.005, p.autoCouplingSpeed or 0.2, true)
        end
      end
    end
  end
end

M.latches, M.catch = latches, catch                    -- (bfishLook.lua's too)

-- Would a weld in a ball { x, y, z, r } (the car's own frame) join this torn beam again? places: where its nodes are, in that frame.
function M.reaches(b, places, ball)
  local p, q = places[b.id1], places[b.id2]
  if not (p and q) or b.wheelID then return false end
  local x, y, z = (p[1] + q[1]) / 2 - ball[1], (p[2] + q[2]) / 2 - ball[2], (p[3] + q[3]) / 2 - ball[3]
  if x * x + y * y + z * z > ball[4] * ball[4] then return false end
  local l = math.sqrt((p[1] - q[1]) ^ 2 + (p[2] - q[2]) ^ 2 + (p[3] - q[3]) ^ 2)
  return math.abs(l - obj:getBeamRefLength(b.cid)) < M.GAP_M
end

function M.seam(x, y, z, r)
  local f, base, places, at, n = stands(), obj:getPosition(), {}, {}, 0
  local ball = { toCar(f, x, y, z) }
  ball[4] = r
  for _, k in pairs(v.data.nodes) do
    local p = obj:getNodePosition(k.cid)
    places[k.cid] = { toCar(f, p.x + base.x, p.y + base.y, p.z + base.z) }
  end
  for _, b in pairs(v.data.beams) do
    if b.id1 and b.id2 and obj:beamIsBroken(b.cid) and M.reaches(b, places, ball) then
      n = n + 1
      if n % 3 == 1 and #at < 20 then
        local p, q = obj:getNodePosition(b.id1), obj:getNodePosition(b.id2)
        at[#at + 1] = string.format('{%.2f,%.2f,%.2f}', (p.x + q.x) / 2 + base.x, (p.y + q.y) / 2 + base.y, (p.z + q.z) / 2 + base.z)
      end
    end
  end
  answer(string.format('{seam={n=%d,c={%.4f,%.4f,%.4f},at={%s}}}', n, ball[1], ball[2], ball[3], table.concat(at, ',')))
end

-- A file has only names for keys: a gearbox's wear, kept by the number of its gear, came back under '1', and the first gear put in ended the car's Lua
-- (revs, and it doesn't move). So what reads as a number is one again.
function M.numbers(t)
  local out = {}
  for k, x in pairs(t) do out[type(k) == 'string' and tonumber(k) or k] = type(x) == 'table' and M.numbers(x) or x end
  return out
end

-- The game takes every beam that bends, and every one that's said to be bent, for a blow to the engine, the gearbox, the turbo it belongs to (powertrain.lua: its applyDeformGroupDamage). A shape put back
-- is no blow: what those had is in their parts' condition already. So they're deaf while it goes on, and a moment after: the count goes on, and is taken as heard. (Each time a road was gone on with, an engine
-- had more friction, till a cold one died at once.)
M.DEAF_S = 0.5
local deaf = nil            -- { left (s), list = { { device, its function } ... } }
local function hear()
  for _, e in ipairs(deaf and deaf.list or {}) do e[1].applyDeformGroupDamage = e[2] end
  deaf = nil
end
local function deafen()
  if deaf then return end
  deaf = { list = {} }
  local pt = rawget(_G, 'powertrain')
  for _, d in pairs(pt and pt.getDevices and pt.getDevices() or {}) do
    if d.applyDeformGroupDamage then
      deaf.list[#deaf.list + 1] = { d, d.applyDeformGroupDamage }
      d.applyDeformGroupDamage = nil
    end
  end
end

M.deafen = deafen

function M.forgive()
  local pt = rawget(_G, 'powertrain')
  local e = pt and pt.getDevice and pt.getDevice('mainEngine')
  if not (e and e.damageFrictionCoef) then return end
  e.damageFrictionCoef, e.damageDynamicFrictionCoef, e.damageIdleAVReadErrorRangeCoef, e.fastIgnitionErrorChance, e.slowIgnitionErrorChance = 1, 1, 1, 0, 0
end

-- The model's couplers in a shape: which are closed in it, and which have let go. at(cid): where a node of it is, or nil; may(e): it may be drawn together from as far as the game itself does.
local function couplers(at, may)
  local shut, open = {}, {}
  for _, e in ipairs(couple.pairs(v.data.nodes)) do
    local p, q = at(e[1]), at(e[2])
    local d = p and q and math.sqrt((p[1] - q[1]) ^ 2 + (p[2] - q[2]) ^ 2 + (p[3] - q[3]) ^ 2) or 0
    if d <= (may(e, p, q) and e.start or couple.NEAR_M) then shut[#shut + 1] = e else open[#open + 1] = e end
  end
  return shut, open
end

function M.restore(file, token, o)
  if M.old == token or M.done == token then return end    -- (still the old car; or done)
  o = o or {}
  local s = type(file) == 'table' and file or jsonReadFile(file)
  if type(s) ~= 'table' or not s.nodes then M.done = token answer(string.format('{restored=%q,why="no shape"}', token)) return end
  -- (one that did ask for its catch at birth, open as it was: let go a frame before it's put where it hung, or its glass breaks. We're called
  -- every frame till it's done)
  if M.loosed ~= token then
    M.loosed = token
    local asked, name = release(s.latches or {}), nameNodes()
    local _, open = couplers(function(c)
      local p, n = s.nodes[name[c]], v.data.nodes[c].pos
      return p and s.v == 2 and { n.x + p[1], n.y + p[2], n.z + p[3] } or p
    end, function() return not s.coupled or o.mend ~= nil end)
    couple.open(open)
    if asked or #open > 0 then return end
  end
  M.done = token
  deafen()
  answer(string.format('{begun=%q}', token))
  local name, cid = nameNodes()
  older(s, name)
  local f, base = stands(), obj:getPosition()
  local a, b = s.fit and s.fit.t, f and f.t
  if o.here and a and (not b or (a[1] - b[1]) ^ 2 + (a[2] - b[2]) ^ 2 + (a[3] - b[3]) ^ 2 < M.JUMP_M ^ 2) then f = s.fit else o.here = nil end
  if o.here then f.t[3] = f.t[3] - ((tonumber(s.lift) or 0) - (o.lift or 0))         -- (saved up on the jack, and it isn't there now: on its wheels)
  elseif o.landed then f.t[3] = f.t[3] + (o.lift or 0) end                            -- (put down somewhere, and it hangs on the jack there)
  -- a wheel of another kind has other nodes: none of them is this one
  local was, now = {}, {}
  for k in pairs(s.nodes) do local w = k:match('^([wc]:.*):%d+$') if w then was[w] = (was[w] or 0) + 1 end end
  for k in pairs(cid) do local w = k:match('^([wc]:.*):%d+$') if w then now[w] = (now[w] or 0) + 1 end end
  local function known(k)
    local w = k:match('^([wc]:.*):%d+$')
    if w and was[w] ~= now[w] then return nil end
    return s.nodes[k]
  end
  -- (what a unit put on brings with it)
  local dents, cond = {}, s.cond
  for _, u in ipairs(o.add or {}) do
    for k, d in pairs(u.nodes or {}) do dents[k] = d end
    for k, l in pairs(u.beams or {}) do
      s.beams[k] = l
      if s.turn then s.turn[k] = nil end
      if not u.still then s.older = s.older or {} s.older[k] = true end
    end
    for _, k in ipairs(u.torn or {}) do s.torn[#s.torn + 1] = k end
    for path, c in pairs(u.cond or {}) do
      cond = cond or {}
      cond[u.path .. path] = c
    end
  end
  -- (a small part in another's place, a harder spring where a soft one was: the joints of its own are as it's made, not as long as the old one's. keep: what of its slot stayed)
  local anew = {}
  for _, u in ipairs(o.add or {}) do
    if u.new then
      for _, e in ipairs(nameBeams(name)) do
        local b = e[2]
        local mine = under(b.partPath, u.path)
        for _, p in ipairs(u.keep or {}) do mine = mine and not under(b.partPath, p) end
        if mine then
          anew[e[1]] = true
          s.beams[e[1]] = nil
          if s.bent then s.bent[e[1]] = nil end
        end
      end
    end
  end
  if next(anew) then for i = #s.torn, 1, -1 do if anew[s.torn[i]] then table.remove(s.torn, i) end end end
  if cond then pcall(M.condition, M.numbers(cond), 0, 1, 1) end
  -- (written down before that was so, the engine's wear and the blows of every time it was put back in it: forgiven, its wear comes from the fluids)
  local old = not s.plain
  for _, u in ipairs(o.add or {}) do if next(u.cond or {}) and not u.plain and u.engine then old = true end end
  if old then
    M.forgive()
    local f = rawget(_G, 'bfishFluids')                  -- (the same false blows opened its oil pan)
    if f and f.forgive then f.forgive() end
  end
  M.rest(s.key, s.brake)
  M.lamps(s.lamps)
  -- every node to its place; one that wasn't there goes with those near it that were
  local places, fresh = {}, {}
  -- (what's left out and has a motor, a spoiler that rises: its joints have the lengths it was made with, and the motor knows them. Anything else that's
  -- left out, a slack strap, is drawn to its lengths gently, as a new part is)
  local motor = {}
  for _, h in pairs(v.data.hydros or {}) do
    local at = h.partOrigin
    if at and o.leave and o.leave[at] then motor[at] = true end
  end
  local turns = turning()
  local far = M.FAR[math.min(#M.FAR, (tonumber(o.tame) or 0) + 1)]
  for _, n in pairs(v.data.nodes) do
    local p = known(name[n.cid])
    if o.leave and o.leave[n.partOrigin] then p = nil end  -- (what can't bear to be put where it was: as the model has it, among those beside it)
    if p then
      p = s.v == 2 and { n.pos.x + p[1], n.pos.y + p[2], n.pos.z + p[3] } or p
      if (p[1] - n.pos.x) ^ 2 + (p[2] - n.pos.y) ^ 2 + (p[3] - n.pos.z) ^ 2 > far * far then p = { n.pos.x, n.pos.y, n.pos.z } end
      places[n.cid] = p
    else fresh[#fresh + 1] = n end
  end
  -- (each new unit, each new wheel as one piece where what it's joined to stands now: a hub hanging low on the jack, a bent door post)
  local links, groups, new = {}, {}, {}
  for _, b in pairs(v.data.beams) do
    if b.id1 and b.id2 then
      links[b.id1], links[b.id2] = links[b.id1] or {}, links[b.id2] or {}
      table.insert(links[b.id1], b.id2)
      table.insert(links[b.id2], b.id1)
    end
  end
  for _, e in ipairs(couple.pairs(v.data.nodes)) do      -- (a strut hangs by its couplers alone)
    links[e[1]], links[e[2]] = links[e[1]] or {}, links[e[2]] or {}
    table.insert(links[e[1]], e[2])
    table.insert(links[e[2]], e[1])
  end
  local tyre = {}
  for _, n in pairs(v.data.nodes) do if n.wheelID and places[n.cid] then tyre[n.wheelID] = true end end
  for _, n in ipairs(fresh) do
    local w = wheelOf(n)
    local g = w and (tyre[w] and 'c' or 'w') .. w or 'u'         -- (a new cap on a wheel that's there: turned as that is)
    if not w and o.leave and o.leave[n.partOrigin] then g = (motor[n.partOrigin] and 'm' or 'p') .. n.partOrigin end
    for i, u in ipairs(o.add or {}) do if not w and under(n.partPath, u.path) then g = 'u' .. i end end
    groups[g] = groups[g] or {}
    table.insert(groups[g], n)
    if g:sub(1, 1) ~= 'm' then new[n.cid] = true end
  end
  for g, list in pairs(groups) do
    local near, joined = {}, {}
    local w = g:sub(1, 1) == 'w' and v.data.wheels[tonumber(g:sub(2))]
    if w then
      -- (by its hub: the axle's two ends and the arm. A torque arm may be on the body, which isn't where a hanging hub is: the wheel stood askew by it
      -- and broke its hubcap. The others only where there's nothing better)
      local n = 0
      for _, c in ipairs({ w.node1 or -1, w.node2 or -1, w.nodeArm or -1, w.steerAxisUp or -1, w.steerAxisDown or -1, w.torqueCoupling or -1, w.torqueArm or -1 }) do
        if n < 3 and places[c] and not near[c] then near[c], n = true, n + 1 end
      end
    else
      for _, n in ipairs(list) do for _, c in ipairs(links[n.cid] or {}) do if places[c] and not new[c] then near[c] = true end end end
    end
    -- (by its shell alone where there's enough of that: an engine without the axle it sat on hangs low, and would pull the axle askew)
    local solid = {}
    for c in pairs(near) do
      local n = v.data.nodes[c]
      local q, p = n.pos, places[c]
      joined[#joined + 1] = { q.x, q.y, q.z, p[1], p[2], p[3] }
      if shell(n) then solid[#solid + 1] = joined[#joined] end
    end
    if not w and #solid >= 4 then joined = solid end
    local m = #joined >= 3 and M.fit(joined) or { q = { 1, 0, 0, 0 }, t = { 0, 0, 0 } }
    for _, n in ipairs(list) do
      local e = dents[name[n.cid]] or { 0, 0, 0 }
      places[n.cid] = { toWorld(m, n.pos.x + e[1], n.pos.y + e[2], n.pos.z + e[3]) }
    end
  end
  local set = {}
  for c, p in pairs(places) do
    local x, y, z = toWorld(f, p[1], p[2], p[3])
    set[c] = { x, y, z }
    obj:setNodePosition(c, vec3(x - base.x, y - base.y, z - base.z))
  end
  -- the beams: bent as they were, torn as they were; what's mended or new starts at the length it has there and draws home
  local torn, list, brk, mended, refit = {}, {}, {}, 0, 0
  undraw()
  local ramp = 0                                       -- s: the longest the game draws at any of them
  for _, b in pairs(v.data.beams) do ramp = math.max(ramp, tonumber(b.beamPrecompressionTime) or 0) end
  for _, k in ipairs(s.torn) do torn[k] = true end
  -- (a joint that tears with others is welded with them: the game would tear it again with the first of them)
  local mend, groups2 = {}, {}
  if o.mend then
    local beams = nameBeams(name)
    for _, e in ipairs(beams) do
      if torn[e[1]] and M.reaches(e[2], places, o.mend) then
        mend[e[1]] = true
        for _, g in ipairs(type(e[2].breakGroup) == 'table' and e[2].breakGroup or { e[2].breakGroup }) do groups2[g] = true end
      end
    end
    for _, e in ipairs(beams) do
      if torn[e[1]] and not mend[e[1]] then
        for _, g in ipairs(type(e[2].breakGroup) == 'table' and e[2].breakGroup or { e[2].breakGroup }) do if groups2[g] then mend[e[1]] = true end end
      end
    end
  end
  for _, e in ipairs(nameBeams(name)) do
    local k, b = e[1], e[2]
    local p, q = places[b.id1], places[b.id2]
    local whole = false
    if torn[k] then
      whole = mend[k] == true
      if whole then mended = mended + 1 else brk[#brk + 1] = b.cid end
    elseif turns[b.cid] and not motor[b.partOrigin] then
      -- (it begins as far turned as it was, and the game brings it home. In a file from before 0.4.0-alpha.1 the turn is in the length: a car pulled off the road at 17 degrees)
      local h, l = turns[b.cid], s.beams[k]
      if s.turn and not (s.older and s.older[k]) then
        if l then obj:setBeamLength(b.cid, l) end
        if s.turn[k] then M.turn(h, s.turn[k]) end
      elseif l then M.turn(h, l / obj:getBeamRefLength(b.cid)) end
    elseif s.beams[k] and not motor[b.partOrigin] then
      obj:setBeamLength(b.cid, s.beams[k])
      if not (new[b.id1] or new[b.id2]) then M.draw(b, s.beams[k]) end
    end
    -- (with one part gone the game may make its neighbour a little different: a pickup's front without its left light is 5 cm off its old place.
    -- What wasn't under load before isn't now: it takes the length it has here)
    if s.tight and not anew[k] and not motor[b.partOrigin] and not turns[b.cid] and not (whole or torn[k] or s.beams[k] or new[b.id1] or new[b.id2] or s.tight[k]) and (b.beamType or 0) == 0 and not b.wheelID
      and not b.beamPrecompressionTime and p and q then
      local l = math.sqrt((p[1] - q[1]) ^ 2 + (p[2] - q[2]) ^ 2 + (p[3] - q[3]) ^ 2)
      if math.abs(l - obj:getBeamRestLength(b.cid)) > 2 * M.TIGHT_M then obj:setBeamLength(b.cid, l) refit = refit + 1 end
    end
    if (whole or new[b.id1] or new[b.id2]) and (b.beamType or 0) ~= 3 and not b.wheelID then
      local l = math.sqrt((p[1] - q[1]) ^ 2 + (p[2] - q[2]) ^ 2 + (p[3] - q[3]) ^ 2)
      local r = obj:getBeamRestLength(b.cid)
      if whole then r = r + (l - r) * M.WELD_KEEP end
      local pre = tonumber(b.beamPrecompression) or 1
      if not whole and (tonumber(b.beamSpring) or 0) > 0 and (b.beamType or 0) ~= 2 and (b.beamPrecompressionTime or math.abs(pre - 1) > 0.05) then
        springs = springs or { t = 0 }
        springs[#springs + 1] = b
        obj:setBeamSpringDamp(b.cid, b.beamSpring * 0.02, tonumber(b.beamDamp) or 0, -1, -1)
      elseif math.abs(l - r) > 0.004 then
        obj:setBeamLength(b.cid, l)
        list[#list + 1] = { b.cid, l, r }
      end
    end
  end
  if drawn then drawn.till = ramp + 0.2 end
  for _, c in ipairs(brk) do if not obj:beamIsBroken(c) then obj:breakBeam(c) end end
  for _, e in ipairs(nameBeams(name)) do                   -- (the game's own count of what's bent; cracked glass)
    local d = s.bent and s.bent[e[1]]
    if d and not torn[e[1]] then beamstate.onBeamDeformed(e[2].cid, d) end
  end
  release(s.latches or {})
  local shut, open = couplers(function(c) return places[c] end, function(e, p, q)
    if not s.coupled or new[e[1]] or new[e[2]] then return true end
    local w = o.mend                                     -- (a weld closes one it reaches)
    return w and ((p[1] + q[1]) / 2 - w[1]) ^ 2 + ((p[2] + q[2]) / 2 - w[2]) ^ 2 + ((p[3] + q[3]) / 2 - w[3]) ^ 2 < w[4] ^ 2
  end)
  couple.open(open)
  couple.commit(shut)
  release(s.latches or {})
  catch(s.latches or {}, new)
  soften(list)
  local lift = o.lift or 0
  if lift > 0.005 then
    grip(lift, set, s.f and vec3(s.f[1], s.f[2], s.f[3]), s.u and vec3(s.u[1], s.u[2], s.u[3]))
    if s.hold and o.here then held.x, held.y, held.h = s.hold[1], s.hold[2], s.hold[3] end     -- (held where it was put, not where it is this moment)
  elseif o.ease then
    -- (its springs carried an engine till this moment: they threw the car up and broke an sbr's back window. It rises as slowly as a hand would let it)
    grip(0, set, s.f and vec3(s.f[1], s.f[2], s.f[3]), s.u and vec3(s.u[1], s.u[2], s.u[3]))
    held.left, held.over = M.EASE_S, M.EASE_S
  end
  local was = {}
  for _, c in ipairs(brk) do was[c] = true end
  firmly(true, was)
  due = { t = 0, was = was, token = token, set = set, latches = s.latches or {}, torn = #brk, mended = mended, refit = refit, steps = obj:getGraphicsStepCount() }
end

------------------------------------------------------------------------------------------
-- what is looked at, how it is

local tris, points = nil, nil
local function learn()
  tris, points = {}, {}
  local skin = {}
  for _, k in pairs(v.data.triangles or {}) do
    if k.id1 and k.id2 and k.id3 and not k.wheelID and k.id1 ~= k.id2 and k.id2 ~= k.id3 then
      local n = v.data.nodes[k.id1]
      local path = k.partPath or n and n.partPath
      tris[#tris + 1] = { k.id1, k.id2, k.id3, path }
      if path then skin[path] = true end
    end
  end
  for _, n in pairs(v.data.nodes) do if not n.wheelID and n.partPath and not skin[n.partPath] then points[#points + 1] = { n.cid, n.partPath } end end
end

-- What's out of sight on it (a slot's path, or a wheel) isn't met by the eyes either.
local hidden = {}
local function skip()
  for _, t in ipairs(tris) do t[5] = false for p in pairs(hidden) do if t[4] and under(t[4], p) then t[5] = true end end end
  for _, t in ipairs(points) do t[3] = false for p in pairs(hidden) do if under(t[2], p) then t[3] = true end end end
end
-- lid: a door, a bonnet, a boot lid: nobody may run into it either (a crate put into a boot would stand on it). Its triangles go for good, so such a one comes back only
-- with the car made anew; and it's no lid any more (bfishLids.lua).
local lidsOff = {}
function M.lidOff(cid)
  local n = v.data.nodes[cid]
  for p in pairs(lidsOff) do if n and n.partPath and under(n.partPath, p) then return true end end
  return false
end
function M.hide(path, wheel, on, lid)
  hidden[path or ('w:' .. wheel)] = on or nil
  if tris then skip() end
  if not (lid and on and path) then return end
  lidsOff[path] = true
  for _, k in pairs(v.data.triangles or {}) do
    local n = k.id1 and v.data.nodes[k.id1]
    local of = k.partPath or n and n.partPath
    if k.cid and of and under(of, path) then obj:breakCollisionTriangle(k.cid) end
  end
  if bfishLids and bfishLids.out then bfishLids.out(M.lidOff) end
end

function M.away(path)
  for p in pairs(hidden) do if path and under(path, p) then return true end end
  return false
end

M.EDGE_M = 0.16             -- m a ray may miss a thing by (a node of it) that lies before any panel
function M.aim(ox, oy, oz, dx, dy, dz, reach)
  if not tris then learn() skip() end
  local base = obj:getPosition()
  local o, d = vec3(ox, oy, oz) - base, vec3(dx, dy, dz)
  local best, normal, path, wheel = reach, nil, nil, nil
  local px = {}
  local function at(c)
    local p = px[c]
    if not p then p = vec3(obj:getNodePosition(c)) px[c] = p end
    return p
  end
  for i = 1, #tris do
    local t = tris[i]
    local a, b, c = at(t[1]), at(t[2]), at(t[3])
    local dist = not t[5] and intersectsRay_Triangle(o, d, a, b, c)
    if dist and dist > 0 and dist < best then best, normal, path = dist, (b - a):cross(c - a), t[4] end
  end
  -- a wheel: an ellipsoid as big as its tyre
  local discs = {}
  for _, w in pairs(v.data.wheels or {}) do
    if w.node1 and w.node2 and w.radius and not hidden['w:' .. tostring(w.name)] then
      local a, b = at(w.node1), at(w.node2)
      local ax = (b - a):normalized()
      local mid, k = (a + b) / 2, w.radius / math.max(0.05, (w.tireWidth or 0.2) * 0.6)
      if w.nodes and #w.nodes > 4 then
        mid = vec3(0, 0, 0)
        for i = 1, #w.nodes do mid = mid + at(w.nodes[i]) end
        mid = mid / #w.nodes
      end
      discs[#discs + 1] = { mid, w.radius * w.radius, w }
      local function squash(q) return q + ax * (q:dot(ax) * (k - 1)) end
      local e, g = squash(o - mid), squash(d)
      local A, B, C = g:dot(g), e:dot(g), e:dot(e) - w.radius * w.radius
      local D = B * B - A * C
      if D > 0 then
        local t = (-B - math.sqrt(D)) / A
        if t > 0 and t < best then best, normal, path, wheel = t, ax * (ax:dot(d) > 0 and -1 or 1), w.partPath, w.name end
      end
    end
  end
  -- what has no panels: the nearest of its nodes that lies before all of them
  local score = math.huge
  local lim = best - 0.06
  for i = 1, #points do
    local rel = at(points[i][1]) - o
    local along = rel:dot(d)
    if along > 0.15 and along < lim and not points[i][3] then
      local miss = (rel - d * along):length()
      for k = 1, #discs do                             -- (a hub is behind its wheel)
        if (rel + o - discs[k][1]):squaredLength() < discs[k][2] then miss = math.huge end
      end
      if miss < M.EDGE_M and miss + 0.25 * along < score then
        score, best, normal, path, wheel = miss + 0.25 * along, along, d * -1, points[i][2], nil
      end
    end
  end
  if not path or best >= reach then answer('{aim=false}') return end
  -- (its hub, met before the tyre: the wheel's too, when that is what the part is there for)
  for k = 1, not wheel and #discs or 0 do
    if path:find('wheeldata', 1, true) and (o + d * best - discs[k][1]):squaredLength() < discs[k][2] then path, wheel = discs[k][3].partPath, discs[k][3].name end
  end
  normal = normal:length() > 1e-9 and normal:normalized() or d * -1
  if normal:dot(d) > 0 then normal = normal * -1 end
  local q = o + d * best + base
  answer(string.format('{aim={path=%q,wheel=%s,x=%.4f,y=%.4f,z=%.4f,nx=%.3f,ny=%.3f,nz=%.3f,far=%.3f}}', path, wheel and string.format('%q', wheel) or 'nil',
    q.x, q.y, q.z, normal.x, normal.y, normal.z, best))
end

function M.wear()
  local by = {}
  for _, b in pairs(v.data.beams) do
    if b.partPath and not b.wheelID and (tonumber(b.beamSpring) or 0) > 0 then
      local e = by[b.partPath] or { 0, 0, 0 }
      by[b.partPath] = e
      e[1] = e[1] + 1
      if obj:beamIsBroken(b.cid) then e[2] = e[2] + 1
      elseif (b.beamType or 0) == 0 and math.abs(obj:getBeamRestLength(b.cid) - obj:getBeamRefLength(b.cid)) > 0.006 then e[3] = e[3] + 1 end
    end
  end
  local out = {}
  for path, e in pairs(by) do if e[2] + e[3] > 0 or true then out[#out + 1] = string.format('[%q]={%d,%d,%d}', path, e[1], e[2], e[3]) end end
  local flat = {}
  for _, w in pairs(wheels.wheels or {}) do if w.isTireDeflated then flat[#flat + 1] = string.format('[%q]=true', w.name) end end
  answer(string.format('{wear={%s},flat={%s}}', table.concat(out, ','), table.concat(flat, ',')))
end

function M.updateGFX(dt)
  if firm then
    firm.t = firm.t + dt
    if firm.t > M.FIRM_S then firmly(false) end
  end
  if drawn then
    drawn.t = drawn.t + dt
    if drawn.t > drawn.till then undraw() end
  end
  if minds then remember(dt) end
  if deaf and not (due or soft or springs) then
    deaf.left = (deaf.left or M.DEAF_S) - dt
    if deaf.left <= 0 then hear() end
  end
  if springs then
    springs.t = springs.t + dt
    local k = math.min(1, springs.t / M.SPRING_S)
    for i = 1, #springs do
      local b = springs[i]
      if not obj:beamIsBroken(b.cid) then obj:setBeamSpringDamp(b.cid, b.beamSpring * math.max(0.02, k * k), tonumber(b.beamDamp) or 0, -1, -1) end
    end
    if k >= 1 then springs = nil end
  end
  if soft then
    soft.t = soft.t + dt
    local k = math.min(1, soft.t / M.SOFT_S)
    for i = 1, #soft.list do
      local e = soft.list[i]
      if not obj:beamIsBroken(e[1]) then obj:setBeamLength(e[1], e[2] + (e[3] - e[2]) * k) end
    end
    if k >= 1 then soft = nil end
  end
  if due then
    due.t = due.t + dt
    if due.t > M.STEADY_S + 0.4 and not springs and not (held and held.left) then
      local base, off, worst, part = obj:getPosition(), 0, '', nil
      local broken = 0
      for c, p in pairs(due.set) do
        local q = obj:getNodePosition(c)
        local d = math.sqrt((q.x + base.x - p[1]) ^ 2 + (q.y + base.y - p[2]) ^ 2 + (q.z + base.z - p[3]) ^ 2)
        local n = v.data.nodes[c]
        if d > off and not n.wheelID then off, worst, part = d, n.name or '', n.partOrigin end
      end
      -- (which parts tore that hadn't: and the one that ended farthest from where it was put, it may have pulled them)
      local tore, list = {}, {}
      for _, b in pairs(v.data.beams) do
        if obj:beamIsBroken(b.cid) then
          broken = broken + 1
          if not due.was[b.cid] and b.partOrigin then tore[b.partOrigin] = true end
        end
      end
      if next(tore) and part and off > 0.03 then tore[part] = true end
      for k in pairs(tore) do list[#list + 1] = string.format('[%q]=true', k) end
      local shut = {}
      for k, s in pairs(latches()) do shut[#shut + 1] = string.format('[%q]=%q', k, s) end
      answer(string.format('{restored=%q,off=%.4f,worst=%q,broken=%d,torn=%d,mended=%d,refit=%d,tore={%s},latches={%s}}', due.token, off, worst, broken, due.torn, due.mended, due.refit or 0, table.concat(list, ','),
        table.concat(shut, ',')))
      due = nil
    end
  end
end

function M.onReset()
  if due then                                          -- (set back whole in the middle of it: the next one asks again)
    answer(string.format('{reset=%q}', due.token))
    M.done, M.loosed = nil, nil
  end
  firmly(false)
  undraw()
  springs, held, soft, due, tris, points = nil, nil, nil, nil, nil, nil
  if minds then minds = nil M.mind(true) end
  hear()
end
function M.onInit() M.onReset() end

return M
