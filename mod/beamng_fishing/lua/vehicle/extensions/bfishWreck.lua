-- What the years, a ditch and other people did to a car, put on it as it comes into the world (trip/world.lua loads this into its wrecks). A dent
-- isn't a crash played out of sight: the metal in a ball is moved by a push, thinning out toward the ball's rim and a little different node by
-- node (creases), and every beam rests at its new length from then on, as after a real crash (the debender and the welder work on it like on any).
--   dress(spec, seed)   spec: { hits = { { x, y, z (0..1 of the car's box: from its left, its front, its foot), r (m), dx, dy, dz (m: left +, back +,
--                       up +) } ... }, flat = { 'FL', ... }, open = { 'bonnet', 'boot', 'door_FL', ... } }
--                       Answers the game side: beamngFishing_core.tripSays('world', id, { dressed = { moved =, broken =, glass =, open = } })
--   open(what), at()    a latch let go; how high the bonnet stands (m over shut)
local couple = require('bfishCouple')
local M = {}

M.CREASE = 0.35            -- the share of a push that differs from node to node
M.STIFF = 0.35             -- what carries the wheels and the engine moves this much of it: the car still stands on its wheels
M.GLASS = 0.10             -- m a pane's corner has moved: it's broken
M.TEAR = 0.55              -- a beam made this much shorter or longer is torn
M.LIFT_S = 1.1             -- s a bonnet is pushed up
M.HOLD_N = 60              -- N that hold it there (its stay), for good
M.LATCHES = { bonnet = { 'hoodLatchCoupler', 'hoodLatchCouplerL', 'hoodLatchCouplerR', 'hoodLatchL', 'hoodLatchR', 'hoodCatchCoupler', 'hoodCoupler' }, boot = { 'trunkCoupler', 'tailgateCoupler', 'tailgateCouplerUpper' },
  door_FL = { 'door_FL_coupler', 'door_L_coupler' }, door_FR = { 'door_FR_coupler', 'door_R_coupler' }, door_RL = { 'door_RL_coupler' }, door_RR = { 'door_RR_coupler' } }

local lifting = nil        -- { t, nodes, up (the bonnet's nodes far from its hinge) }

local function nodes() return v.data.nodes or {} end

-- 0..1 by a number: the same always
local function noise(a, b)
  local s = math.sin(a * 12.9898 + b * 78.233) * 43758.5453
  return s - math.floor(s)
end

local STIFF = { 'suspension', 'hub', 'strut', 'steer', 'engine', 'transmission', 'subframe', 'axle', 'differential', 'wheel', 'spring', 'shock', 'leaf', 'coilover' }
local function stiff(part)
  part = (part or ''):lower()
  for _, w in ipairs(STIFF) do if part:find(w, 1, true) then return true end end
  return false
end

-- commitLoad opens every latch and tells none of them: the doors would hang there loose, and swing. They catch again, from as far as the hit has put them.
M.LATCH_M = 0.25             -- m
local function fasten()
  for _, c in ipairs(controller.getControllersByType and controller.getControllersByType('advancedCouplerControl') or {}) do
    local d = v.data[c.name or '']
    if type(d) == 'table' and type(d.couplerNodes) == 'table' and c.getGroupState and c.getGroupState() == 'attached' then
      for _, p in ipairs(tableFromHeaderTable(d.couplerNodes)) do
        local a, b = couple.nearest(p)
        if a and b then obj:attachLocalCoupler(a, b, tonumber(p.autoCouplingStrength) or 40000, M.LATCH_M, tonumber(p.autoCouplingLockRadius) or 0.005, tonumber(p.autoCouplingSpeed) or 0.2, true) end
      end
    end
  end
end

local function crumple(hits, seed)
  local lo, hi = { 1e9, 1e9, 1e9 }, { -1e9, -1e9, -1e9 }
  for _, n in pairs(nodes()) do
    if n.pos and not n.wheelID then
      local p = { n.pos.x, n.pos.y, n.pos.z }
      for i = 1, 3 do lo[i], hi[i] = math.min(lo[i], p[i]), math.max(hi[i], p[i]) end
    end
  end
  local move, moved = {}, 0
  for cid, n in pairs(nodes()) do
    if n.pos and not n.wheelID then
      local dx, dy, dz = 0, 0, 0
      for i, h in ipairs(hits) do
        -- (x: from the car's left, y: from its front, z: from its foot)
        local cx, cy, cz = hi[1] + (lo[1] - hi[1]) * h.x, lo[2] + (hi[2] - lo[2]) * h.y, lo[3] + (hi[3] - lo[3]) * h.z
        local d2 = (n.pos.x - cx) ^ 2 + (n.pos.y - cy) ^ 2 + (n.pos.z - cz) ^ 2
        if d2 < h.r * h.r then
          local w = (1 - d2 / (h.r * h.r)) ^ 1.5 * (stiff(n.partOrigin) and M.STIFF or 1)
          local k = 1 - M.CREASE + 2 * M.CREASE * noise(n.cid or cid, seed + i)
          dx, dy, dz = dx + h.dx * w * k + 0.1 * w * (noise(cid, seed + 7 * i) - 0.5), dy + h.dy * w * k,
            dz + h.dz * w * k + 0.14 * w * (noise(cid, seed + 11 * i) - 0.5)
        end
      end
      if dx ~= 0 or dy ~= 0 or dz ~= 0 then
        move[n.cid or cid] = { dx, dy, dz }
        moved = moved + 1
      end
    end
  end
  if moved == 0 then return 0, 0, 0 end
  -- (the two halves of a coupler are one piece of metal: moved alike, by the smaller of the two pushes, a subframe's rather than its body's)
  local shut = {}
  for _, e in ipairs(couple.pairs(nodes())) do
    if obj:nodeLength(e[1], e[2]) <= e.start then
      local p, q = move[e[1]] or { 0, 0, 0 }, move[e[2]] or { 0, 0, 0 }
      local less = p[1] ^ 2 + p[2] ^ 2 + p[3] ^ 2 < q[1] ^ 2 + q[2] ^ 2 + q[3] ^ 2 and p or q
      move[e[1]], move[e[2]] = less, less
      shut[#shut + 1] = e
    end
  end
  local up, back = obj:getDirectionVectorUp(), -obj:getDirectionVector()
  local left = back:cross(up)
  for cid, d in pairs(move) do
    local p = obj:getNodePosition(cid)
    obj:setNodePosition(cid, vec3(p.x, p.y, p.z) + left * d[1] + back * d[2] + up * d[3])
  end
  local broken, groups = 0, {}
  for _, b in pairs(v.data.beams or {}) do
    local a, c = b.id1 and move[b.id1], b.id2 and move[b.id2]
    if (a or c) and not b.wheelID and b.id1 ~= b.id2 and nodes()[b.id1] and nodes()[b.id2] then
      local p, q = nodes()[b.id1].pos, nodes()[b.id2].pos
      a, c = a or { 0, 0, 0 }, c or { 0, 0, 0 }
      local was = math.sqrt((p.x - q.x) ^ 2 + (p.y - q.y) ^ 2 + (p.z - q.z) ^ 2)
      local now = math.sqrt((p.x + a[1] - q.x - c[1]) ^ 2 + (p.y + a[2] - q.y - c[2]) ^ 2 + (p.z + a[3] - q.z - c[3]) ^ 2)
      if was > 0.01 then
        local k = now / was
        obj:setBeamLength(b.cid, obj:getBeamRestLength(b.cid) * k)
        if math.abs(k - 1) > M.TEAR and not stiff(nodes()[b.id1].partOrigin) and not stiff(nodes()[b.id2].partOrigin) and (b.beamType or 0) == 0 then
          obj:breakBeam(b.cid)
          broken = broken + 1
        end
      end
      if b.deformGroup and math.max(math.abs(a[1]) + math.abs(a[2]) + math.abs(a[3]), math.abs(c[1]) + math.abs(c[2]) + math.abs(c[3])) > M.GLASS then
        for _, g in ipairs(type(b.deformGroup) == 'table' and b.deformGroup or { b.deformGroup }) do groups[g] = true end
      end
    end
  end
  if obj.commitLoad then
    couple.commit(shut)
    fasten()
  end
  local glass = 0
  for g in pairs(groups) do
    glass = glass + 1
    pcall(beamstate.triggerDeformGroup, g)
  end
  return moved, broken, glass
end

-- A tyre long gone flat: as beamstate.deflateTire leaves it, without its bang and its message (it happened years ago).
local function flat(i)
  local w = v.data.wheels[i]
  if not w then return end
  local group = w.pressureGroup and v.data.pressureGroups and v.data.pressureGroups[w.pressureGroup]
  if group then obj:setGroupPressure(group, 0.1 * 6894.757 + 101325) end
  local function soften(list, spring, damp)
    for _, c in pairs(list or {}) do obj:setBeamSpringDamp(c, spring and v.data.beams[c].beamSpring * spring or 0, damp, -1, -1) end
  end
  soften(w.treadBeams, 0.1, 2)
  soften(w.sideBeams, nil, 10)
  soften(w.peripheryBeams, 0.1, 2)
  for _, c in pairs(w.reinfBeams or {}) do obj:setBeamSpringDamp(c, 0, 0.7, 0, 0) end
  for _, c in pairs(w.pressuredBeams or {}) do obj:setBeamPressureRel(c, 0, math.huge, -1, -1) end
  for _, c in pairs(w.treadNodes or {}) do
    local n = v.data.nodes[c]
    if n.frictionCoef then obj:setNodeFrictionSlidingCoefs(c, n.frictionCoef * 0.6, (n.slidingFrictionCoef or n.frictionCoef) * 0.6) end
  end
  if wheels.wheels[i] then wheels.wheels[i].isTireDeflated = true end
  damageTracker.setDamage('wheels', 'tire' .. w.name, true)
end

local function latch(name)
  local c = controller.getController(name)
  if c and c.detachGroup and c.getGroupState and c.getGroupState() ~= 'detached' then c.detachGroup() return true end
  return c ~= nil
end

-- The bonnet's nodes far from its hinge: they are pushed up.
local function bonnetNodes()
  local all, lo, hi = {}, 1e9, -1e9
  for cid, n in pairs(nodes()) do
    local part = (n.partOrigin or ''):lower()
    if n.pos and part:find('_hood', 1, true) and not part:find('hoodpin', 1, true) then
      all[#all + 1] = { cid = n.cid or cid, y = n.pos.y, m = n.nodeWeight or 0.5 }
      lo, hi = math.min(lo, n.pos.y), math.max(hi, n.pos.y)
    end
  end
  return all, lo, hi
end

function M.open(what)
  local any = false
  for _, name in ipairs(M.LATCHES[what] or {}) do any = latch(name) or any end
  if what == 'bonnet' and any then lifting = { t = 0 } end
  return any
end

local function lift(dt)
  local L = lifting
  L.t = L.t + dt
  if not L.nodes then
    local all, lo, hi = bonnetNodes()
    if #all == 0 then lifting = nil return end
    L.nodes, L.kg = all, 0
    for _, n in ipairs(all) do L.kg = L.kg + n.m end
    -- (hinged at the windscreen, its front goes up; hinged at the nose, some do, its back: the end nearer to the latch)
    local latchY
    for _, name in ipairs({ 'hoodLatchCoupler', 'hoodCoupler' }) do
      for _, c in pairs(v.data.controller or {}) do
        if type(c) == 'table' and c.name == name then
          for _, pair in pairs(c.couplerNodes or {}) do
            local n = type(pair) == 'table' and (beamstate.nodeNameMap or {})[pair[1] or pair.cid1]
            if n and nodes()[n] then latchY = latchY or nodes()[n].pos.y end
          end
        end
      end
    end
    L.front = not latchY or math.abs(latchY - lo) < math.abs(latchY - hi)
    L.lo, L.hi = lo, hi
  end
  -- (pushed up at its free end, about its own weight and more, then held: the stay)
  local g, up = 9.81, obj:getDirectionVectorUp()
  local push = (L.t < M.LIFT_S and 2.4 or 1.15) * L.kg * g
  local sum = 0
  for _, n in ipairs(L.nodes) do n.w = L.front and (L.hi - n.y) or (n.y - L.lo) sum = sum + n.w end
  for _, n in ipairs(L.nodes) do
    local f = push * n.w / math.max(1e-6, sum)
    obj:applyForceVectorTime(n.cid, vec3(up.x * f, up.y * f, up.z * f), dt)
  end
end

function M.dress(spec, seed)
  spec, seed = spec or {}, tonumber(seed) or 1
  local moved, broken, glass = 0, 0, 0
  if spec.hits and #spec.hits > 0 then moved, broken, glass = crumple(spec.hits, seed % 1000) end
  for _, name in ipairs(spec.flat or {}) do
    for i, w in pairs(wheels.wheels or {}) do if w.name == name then pcall(flat, i) end end
  end
  local open = 0
  for _, what in ipairs(spec.open or {}) do if M.open(what) then open = open + 1 end end
  pcall(electrics.setIgnitionLevel, 0)
  obj:queueGameEngineLua(string.format("if beamngFishing_core and beamngFishing_core.tripSays then beamngFishing_core.tripSays('world', %d, { dressed = { moved = %d, broken = %d, glass = %d, open = %d } }) end",
    objectId, moved, broken, glass, open))
end

local function updateGFX(dt)
  if lifting and dt > 0 then lift(dt) end
end

M.updateGFX = updateGFX
M.onReset = function() lifting = nil end

return M
