-- The debender's work on a car (any car: the game side, beamngFishing/bodywork.lua, loads this extension into it).
-- A bent car is a car whose beams have a new length: metal stays bent because each beam rests at the length the crash
-- gave it. The debender takes the beams near its tip back toward the length they were made with, a little a pull, and
-- the car's own physics moves the metal: nothing is teleported and nothing else on the car changes.
-- It's a hand tool: the car's skin keeps slight creases where it was bent (KEEP), what carries it (the frame inside, the
-- suspension) comes back whole, so it drives as it should.
--   aim(ox, oy, oz, dx, dy, dz, reach, radius)
--                 what the tool points at: the panel the ray (world, unit direction) meets within reach m. Answers the
--                 game side: beamngFishing_core.debenderSees(id, hit or nil), hit: x, y, z (world), nx, ny, nz (out of the
--                 panel), bent (cm the metal there has still to go, on average, the worst places counting most), torn
--                 (how many joints there are broken), car (the same bent, of the whole car), at (the worst places in there,
--                 seen or behind the panel: { x, y, z, cm, ... }). radius: of the ball round the tip the tool works in (m)
--   pull(power, radius)  one pull at that place; power 0..1: how much of the bend it takes at the tip, less farther out
--   burst(nx, ny, nz)    the tool, red hot, blows up what it's held on: the part there (a bonnet, a wing, a bumper: not the
--                 body, nor what carries a wheel) is torn off and thrown the way of n. Answers debenderBlew(id, the part's name)
-- What's torn apart is not put together again: the engine can't join a broken beam in a running car (a car whose beam
-- was set again flew to pieces, 23 December 2026). A torn-off part needs a new one.
local M = {}

M.RADIUS = 0.65        -- m round the tip the metal follows, if the game doesn't say
M.SHOWN = 12           -- places at most told of
M.PULL_S = 0.09        -- s a pull takes to move the metal (all at once, it would ring and bend something else)
M.STEP_M = 0.008       -- m the most one pull changes a beam: a crushed frame takes many
M.NEAR_M = 0.0004      -- m: a beam this near to where it goes is there
M.EDGE_M = 0.22        -- m: a ray that misses every panel by less still finds the nearest metal (thin bars, a bumper's end)
M.KEEP = 0.5           -- the share of a bend that stays in the skin: a crease one can still see (each beam's own, 0.4 .. 1.6 of it)
M.KEEP_M = 0.045       -- m: ... and never more than this
M.HOPS = 2             -- beams away from a wheel's own axle: this near, it carries the wheel (hub, arms, where they're bolted on)
M.CARRY_X = 2.5        -- what carries a wheel is pulled so much harder: it's what makes a car drive
-- An arm hit hard can pop through into a second position, like a tin lid, its beams as long as ever: lengths won't bring it
-- back. So what carries a wheel is also pushed to where it was made to be, level only: up and down is the springs' business.
M.PUSH_FROM = 0.012    -- m out of place, against the parts round it, before it's pushed
M.PUSH_K = 30000       -- N a metre out of place
M.PUSH_N = 1200        -- N at most on any of them. (5000 N, each by itself, threw the car about and tore it apart)
M.BLAST_M = 0.8        -- m from the bit a part is still blown off
M.BLAST_V = 5.5        -- m/s it's thrown with
M.WORST = 0.25         -- the share of the most bent beams at a place that say how bent it is

local beams, tris, nodeIds, carriers = nil, nil, nil, nil
local px, py, pz = {}, {}, {}          -- the nodes' places now, from the car's origin (read once a call)
local tip = nil                        -- where the tool points: { x, y, z } from the car's origin
local active, t = nil, 0               -- the pull going on: { { cid, from, to } ... }
local pushes = nil                     -- ... and { { cid, its force (world) } ... }
local blast = nil                      -- a part blown off: { left (s), { { cid, its force } ... } }

-- The car's beams that metal is made of, with the length each was made with. Not the wheels' (tyres), not pressured
-- ones (tyres again, airbags), not hydraulics and dampers: their length is their work.
local function learn()
  beams, tris, nodeIds = {}, {}, {}
  local skin = {}                      -- (the nodes panels hang on)
  for _, k in pairs(v.data.triangles or {}) do
    if k.id1 and k.id2 and k.id3 and not k.wheelID then
      tris[#tris + 1] = { k.id1, k.id2, k.id3 }
      skin[k.id1], skin[k.id2], skin[k.id3] = true, true, true
    end
  end
  -- how many beams each node is from a wheel's axle (up to HOPS): what carries the wheels
  local links, carries, edge = {}, {}, {}
  for _, b in pairs(v.data.beams) do
    if not b.wheelID and b.id1 and b.id2 and b.id1 ~= b.id2 then
      links[b.id1], links[b.id2] = links[b.id1] or {}, links[b.id2] or {}
      table.insert(links[b.id1], b.id2)
      table.insert(links[b.id2], b.id1)
    end
  end
  for _, w in pairs(v.data.wheels or {}) do
    for _, n in ipairs({ w.node1, w.node2 }) do if n and not carries[n] then carries[n] = true edge[#edge + 1] = n end end
  end
  -- (a panel's own node that near is only its neighbour, a wing's over the wheel: its part has nothing nearer than that)
  local function partOf(n) local node = v.data.nodes[n] return node and node.partOrigin or '' end
  local holds = {}
  for hop = 1, M.HOPS do
    local nxt = {}
    for _, n in ipairs(edge) do
      for _, o in ipairs(links[n] or {}) do
        if not carries[o] and (hop == 1 or holds[partOf(o)] or not skin[o]) then
          carries[o] = true
          nxt[#nxt + 1] = o
        end
      end
    end
    if hop == 1 then for _, n in ipairs(nxt) do holds[partOf(n)] = true end end
    edge = nxt
  end
  carriers = {}
  for n in pairs(carries) do
    local node = v.data.nodes[n]
    if node and not node.wheelID then carriers[#carriers + 1] = n end
  end
  local moving = {}
  for _, h in pairs(v.data.hydros or {}) do if type(h) == 'table' and h.beamCID then moving[h.beamCID] = true end end
  for _, n in pairs(v.data.nodes) do nodeIds[#nodeIds + 1] = n.cid end
  for _, b in pairs(v.data.beams) do
    local kind = b.beamType or 0
    if not b.wheelID and (kind == 0 or kind == 1 or kind == 4 or kind == 7) and not moving[b.cid]
      and (tonumber(b.beamSpring) or 0) > 0 and b.id1 ~= b.id2 then
      -- (the engine's reference length has a beam's preload in it already, but not one it's drawn to after the start)
      local made = obj:getBeamRefLength(b.cid) * (b.beamPrecompressionTime and tonumber(b.beamPrecompression) or 1)
      if made > 0.01 then
        -- (keep: this beam's share of a bend that stays; uneven, or the panel would only be smaller, not creased)
        local carry = carries[b.id1] == true and carries[b.id2] == true
        local keep = not carry and skin[b.id1] and skin[b.id2] and M.KEEP * (0.4 + 1.2 * ((b.cid * 0.6180339887) % 1)) or 0
        beams[#beams + 1] = { cid = b.cid, a = b.id1, b = b.id2, made = made, keep = keep, worst = 0, carry = carry }
      end
    end
  end
end

local function readNodes()
  if not beams then learn() end
  for i = 1, #nodeIds do
    local c = nodeIds[i]
    local p = obj:getNodePosition(c)
    px[c], py[c], pz[c] = p.x, p.y, p.z
  end
end

-- How far (m, signed) a beam's length now is from where the debender takes it: the one it was made with, less the crease
-- the worst bend it has had leaves.
local function toGo(b, now)
  local off = now - b.made
  if math.abs(off) > math.abs(b.worst) then b.worst = off end
  local crease = math.max(-M.KEEP_M, math.min(M.KEEP_M, b.worst * b.keep))
  if math.abs(off) <= math.abs(crease) then return 0 end
  return crease - off
end

-- How bent (m, the mean of the worst WORST of them) the beams within r of (x, y, z) are, and how many are broken. No
-- place: the whole car.
local function bentAt(x, y, z, r)
  local list, torn = {}, 0
  for i = 1, #beams do
    local b = beams[i]
    local near = not x
    if x and px[b.a] and px[b.b] then
      local dx, dy, dz = (px[b.a] + px[b.b]) / 2 - x, (py[b.a] + py[b.b]) / 2 - y, (pz[b.a] + pz[b.b]) / 2 - z
      near = dx * dx + dy * dy + dz * dz < r * r
    end
    if near then
      if obj:beamIsBroken(b.cid) then torn = torn + 1 else list[#list + 1] = math.abs(toGo(b, obj:getBeamRestLength(b.cid))) end
    end
  end
  if #list == 0 then return 0, torn end
  table.sort(list, function(p, q) return p > q end)
  local n = math.max(1, math.ceil(#list * M.WORST))
  local sum = 0
  for i = 1, n do sum = sum + list[i] end
  return sum / n, torn
end
M.bentAt = bentAt

-- The panel a ray (from the car's origin) meets first: its distance and normal; else the metal nearest to the ray.
local function meet(o, d, reach)
  local best, normal = reach, nil
  for i = 1, #tris do
    local k = tris[i]
    local a, b, c = k[1], k[2], k[3]
    if px[a] and px[b] and px[c] then
      local va, vb, vc = vec3(px[a], py[a], pz[a]), vec3(px[b], py[b], pz[b]), vec3(px[c], py[c], pz[c])
      local dist = intersectsRay_Triangle(o, d, va, vb, vc)
      if dist and dist > 0 and dist < best then
        best, normal = dist, (vb - va):cross(vc - va)
      end
    end
  end
  if normal and normal:length() > 1e-9 then
    normal = normal:normalized()
    if normal:dot(d) > 0 then normal = normal * -1 end
    return best, normal
  end
  local edge = M.EDGE_M
  best = nil
  for i = 1, #beams do
    local b = beams[i]
    if px[b.a] and px[b.b] then
      local rel = vec3((px[b.a] + px[b.b]) / 2, (py[b.a] + py[b.b]) / 2, (pz[b.a] + pz[b.b]) / 2) - o
      local along = rel:dot(d)
      if along > 0.1 and along < reach then
        local miss = (rel - d * along):length()
        if miss < edge then edge, best = miss, along end
      end
    end
  end
  return best, d * -1
end

-- The most bent beams in the ball, not two at one place: { { x, y, z, off }, ... } from the car's origin.
local function worstIn(x, y, z, r)
  local list = {}
  for i = 1, #beams do
    local b = beams[i]
    if px[b.a] and px[b.b] and not obj:beamIsBroken(b.cid) then
      local mx, my, mz = (px[b.a] + px[b.b]) / 2, (py[b.a] + py[b.b]) / 2, (pz[b.a] + pz[b.b]) / 2
      if (mx - x) ^ 2 + (my - y) ^ 2 + (mz - z) ^ 2 < r * r then
        local off = math.abs(toGo(b, obj:getBeamRestLength(b.cid)))
        if off > 0.002 then list[#list + 1] = { mx, my, mz, off } end
      end
    end
  end
  table.sort(list, function(p, q) return p[4] > q[4] end)
  local out, apart = {}, (r * 0.22) ^ 2
  for _, e in ipairs(list) do
    local near = false
    for _, k in ipairs(out) do if (k[1] - e[1]) ^ 2 + (k[2] - e[2]) ^ 2 + (k[3] - e[3]) ^ 2 < apart then near = true break end end
    if not near then out[#out + 1] = e end
    if #out >= M.SHOWN then break end
  end
  return out
end

function M.aim(ox, oy, oz, dx, dy, dz, reach, radius)
  readNodes()
  local base = obj:getPosition()
  local o, d = vec3(ox, oy, oz) - base, vec3(dx, dy, dz)
  local dist, n = meet(o, d, reach or 2.5)
  if not dist then
    tip = nil
    obj:queueGameEngineLua(string.format('if beamngFishing_core then beamngFishing_core.debenderSees(%d) end', obj:getId()))
    return
  end
  tip = o + d * dist
  local r = radius or M.RADIUS
  local bent, torn = bentAt(tip.x, tip.y, tip.z, r)
  local w = tip + base
  local at = {}
  for _, e in ipairs(worstIn(tip.x, tip.y, tip.z, r)) do
    at[#at + 1] = string.format('%.2f,%.2f,%.2f,%.1f', e[1] + base.x, e[2] + base.y, e[3] + base.z, e[4] * 100)
  end
  obj:queueGameEngineLua(string.format('if beamngFishing_core then beamngFishing_core.debenderSees(%d,{x=%.4f,y=%.4f,z=%.4f,nx=%.3f,ny=%.3f,nz=%.3f,bent=%.3f,torn=%d,car=%.3f,at={%s}}) end',
    obj:getId(), w.x, w.y, w.z, n.x, n.y, n.z, bent * 100, torn, bentAt() * 100, table.concat(at, ',')))
end

function M.pull(power, radius)
  local r = radius or M.RADIUS
  if not tip then return 0 end
  readNodes()
  active, t = {}, 0
  for i = 1, #beams do
    local b = beams[i]
    if px[b.a] and px[b.b] and not obj:beamIsBroken(b.cid) then
      local x, y, z = (px[b.a] + px[b.b]) / 2 - tip.x, (py[b.a] + py[b.b]) / 2 - tip.y, (pz[b.a] + pz[b.b]) / 2 - tip.z
      local far = (x * x + y * y + z * z) / (r * r)
      if far < 1 then
        local now = obj:getBeamRestLength(b.cid)
        local want = toGo(b, now)
        if math.abs(want) > M.NEAR_M then
          -- (what carries a wheel: harder, and as hard at the ball's edge as at its middle, almost)
          local step = want * math.min(0.35, (power or 0.08) * (b.carry and M.CARRY_X * (1 - far * far) or 1 - far))
          active[#active + 1] = { b.cid, now, now + math.max(-M.STEP_M, math.min(M.STEP_M, step)) }
        end
      end
    end
  end
  -- (level, in the car's own axes: a model has its left at +x, its back at +y; against the middle of them all, so that the
  -- pushes cancel out and don't move the car)
  pushes = {}
  local off, mx, my = {}, 0, 0
  for i = 1, #carriers do
    local c = carriers[i]
    if px[c] and (px[c] - tip.x) ^ 2 + (py[c] - tip.y) ^ 2 + (pz[c] - tip.z) ^ 2 < r * r then
      local o = obj:getOriginalNodePositionRelative(c) - obj:getNodePositionRelative(c)
      off[#off + 1] = { c, o.x, o.y }
      mx, my = mx + o.x, my + o.y
    end
  end
  local n, worst = #off, 0
  for i = 1, n do
    local o = off[i]
    o[2], o[3] = o[2] - mx / n, o[3] - my / n
    worst = math.max(worst, math.sqrt(o[2] * o[2] + o[3] * o[3]))
  end
  if worst > M.PUSH_FROM then
    local d, u = obj:getDirectionVector(), obj:getDirectionVectorUp()
    local left = u:cross(d):normalized()
    local k = math.min(M.PUSH_K, M.PUSH_N / worst)
    for i = 1, n do pushes[i] = { off[i][1], left * (off[i][2] * k) - d * (off[i][3] * k) } end
  end
  return #active
end

-- The part nearest to the bit that can come off: its name, or nil.
local function partHere()
  local carry = {}
  for i = 1, #carriers do carry[carriers[i]] = true end
  local at = {}
  for _, n in pairs(v.data.nodes) do
    local part = n.partOrigin
    if part and not n.wheelID and px[n.cid] then
      local p = at[part] or { d = math.huge, n = 0, carries = false }
      at[part] = p
      p.n = p.n + 1
      p.d = math.min(p.d, math.sqrt((px[n.cid] - tip.x) ^ 2 + (py[n.cid] - tip.y) ^ 2 + (pz[n.cid] - tip.z) ^ 2))
      p.carries = p.carries or carry[n.cid] == true
    end
  end
  local best, bestD
  for part, p in pairs(at) do
    if not p.carries and p.n >= 4 and p.d < M.BLAST_M and not part:find('body') and not part:find('frame') and not part:find('engine')
      and (not bestD or p.d < bestD) then best, bestD = part, p.d end
  end
  return best
end

function M.burst(nx, ny, nz)
  if not tip then return end
  readNodes()
  local part = partHere()
  local mine = {}
  if part then
    for _, n in pairs(v.data.nodes) do if n.partOrigin == part then mine[n.cid] = true end end
    local groups = {}
    for _, b in pairs(v.data.beams) do
      if mine[b.id1] ~= mine[b.id2] and not obj:beamIsBroken(b.cid) then
        for _, g in ipairs(type(b.breakGroup) == 'table' and b.breakGroup or { b.breakGroup }) do groups[g] = true end
        obj:breakBeam(b.cid)
      end
    end
    for g in pairs(groups) do beamstate.breakBreakGroup(g) end
    local way, list = vec3(nx, ny, nz + 0.7):normalized(), {}
    for c in pairs(mine) do list[#list + 1] = { c, way * (obj:getNodeMass(c) * M.BLAST_V / 0.05 * (0.8 + 0.4 * ((c * 0.618) % 1))) } end
    blast = { 0.05, list }
  end
  active, pushes = nil, nil
  obj:queueGameEngineLua(string.format('if beamngFishing_core then beamngFishing_core.debenderBlew(%d,%q) end', obj:getId(), part or ''))
end

function M.updateGFX(dt)
  if blast then
    local s = math.min(dt, blast[1])
    for i = 1, #blast[2] do obj:applyForceVectorTime(blast[2][i][1], blast[2][i][2], s) end
    blast[1] = blast[1] - dt
    if blast[1] <= 0 then blast = nil end
  end
  if not active then return end
  t = t + dt
  local k = math.min(1, t / M.PULL_S)
  for i = 1, #active do
    local a = active[i]
    if not obj:beamIsBroken(a[1]) then obj:setBeamLength(a[1], a[2] + (a[3] - a[2]) * k) end
  end
  for i = 1, #(pushes or {}) do obj:applyForceVectorTime(pushes[i][1], pushes[i][2], dt) end
  if k >= 1 then active, pushes = nil, nil end
end

-- (the car made anew: its parts may be others)
function M.onReset() beams, tip, active, pushes, blast = nil, nil, nil, nil, nil end
function M.onInit() M.onReset() end
M.onExtensionLoaded = M.onInit

return M
