-- A car's tyres on a trip (beamngFishing/trip/tyres.lua loads it): one that loses its air slowly, one that gets it back out of a can.
-- The game's own flat tyre (beamstate.deflateTire) is a bang and for good; here only the air goes, over a minute or two, and the car says so by how it drives.
--   leak(name, s)     the tyre ('FL', 'RR' ...) loses its air in s seconds from now
--   set({ FL = 0..1 })  as it was when the car was written down (1: full)
--   fill(name, s)     full again in s seconds (a long flat one off a wreck too: its rubber as it was made, near enough)
--   aim(ox, oy, oz, dx, dy, dz, reach)   which tyre the ray (world) meets, or is the nearest to: answers beamngFishing_core.tripSays('career', id, { tyre = { n =, p =, d = (m from the
--                     eyes) } or false, all = { FL = p ... } })
local M = {}

M.FLAT_PA = 0.1 * 6894.757 + 101325   -- what the game leaves in a flat one
M.AGAIN = 0.92                        -- filled from a can: so much of what it had when new
M.SAG = 0.45                          -- with less air than this its rubber gives: down to ...
M.NEAR_M = 0.16                       -- m a ray may miss a tyre by

local work = {}             -- wheel's name -> { from, to (Pa), t, s }
local new = {}              -- wheel's name -> Pa as the car was made
local limp = {}             -- wheel's name -> how stiff it is now (nil: as made)
local tellIn = nil

local function each(fn)
  for i, w in pairs(wheels.wheels or {}) do
    local d = v.data.wheels[i]
    local g = d and d.pressureGroup and v.data.pressureGroups and v.data.pressureGroups[d.pressureGroup]
    if g and w.name then fn(w.name, g, w, d) end
  end
end

local function learn() each(function(n, g) if not new[n] then new[n] = math.max(M.FLAT_PA + 60000, obj:getGroupPressure(g)) end end) end

local function share(n, g) return math.max(0, math.min(1, (obj:getGroupPressure(g) - M.FLAT_PA) / (new[n] * M.AGAIN - M.FLAT_PA))) end
local function pa(n, k) return M.FLAT_PA + (new[n] * M.AGAIN - M.FLAT_PA) * k end

-- Its rubber as stiff as its air makes it (k: 0..1), down to what the game leaves of a burst one (beamstate.deflateTire: springs and damping of each kind of its beams): without that a tyre
-- stands round on nothing.
local LIMP = { { 'treadBeams', 0.1, 2 }, { 'peripheryBeams', 0.1, 2 }, { 'sideBeams', 0, 10 }, { 'reinfBeams', 0, 0.7 } }
local function sag(n, d, k)
  local f = math.min(1, k / M.SAG)
  if math.abs(f - (limp[n] or 1)) < 0.04 and not (f == 1 and limp[n]) and not (f == 0 and limp[n] ~= 0) then return end
  limp[n] = f < 1 and f or nil
  for _, e in ipairs(LIMP) do
    for _, c in pairs(d[e[1]] or {}) do
      local b = v.data.beams[c]
      if b and type(b.beamSpring) == 'number' and not obj:beamIsBroken(c) then
        local damp = type(b.beamDamp) == 'number' and b.beamDamp or 0
        local s = b.beamSpring * (e[2] + (1 - e[2]) * f)
        if f == 1 then obj:setBeamSpringDamp(c, s, damp, b.springExpansion or -1, b.dampExpansion or -1)
        else obj:setBeamSpringDamp(c, s, e[3] + (damp - e[3]) * f, -1, -1) end
      end
    end
  end
  for _, c in pairs(d.pressuredBeams or {}) do obj:setBeamPressureRel(c, f, math.huge, -1, -1) end
end

local function all()
  learn()
  local o = {}
  each(function(n, g) o[#o + 1] = string.format('%s=%.3f', n, share(n, g)) end)
  return '{' .. table.concat(o, ',') .. '}'
end

local function say(tyre)
  obj:queueGameEngineLua(string.format("if beamngFishing_core then beamngFishing_core.tripSays('career', %d, { tyre = %s, all = %s }) end", obj:getId(), tyre or 'false', all()))
end

function M.leak(name, s)
  learn()
  each(function(n, g, _, d) if n == name then work[n] = { from = obj:getGroupPressure(g), to = M.FLAT_PA, t = 0, s = s, g = g, d = d } end end)
end

-- What a burst or years on a flat did to its rubber, undone.
local function whole(w, d)
  if w then w.isTireDeflated = false end
  for _, c in pairs(d.treadNodes or {}) do
    local n = v.data.nodes[c]
    if n and n.frictionCoef then obj:setNodeFrictionSlidingCoefs(c, n.frictionCoef, n.slidingFrictionCoef or n.frictionCoef) end
  end
end

function M.fill(name, s)
  learn()
  each(function(n, g, w, d)
    if n == name then
      whole(w, d)
      limp[n] = limp[n] or 0                      -- (a burst one is limp too: the game's doing)
      work[n] = { from = obj:getGroupPressure(g), to = pa(n, 1), t = 0, s = s or 3, g = g, d = d }
    end
  end)
end

function M.set(levels)
  learn()
  each(function(n, g, _, d)
    local k = levels[n]
    if k and k < 0.97 then
      obj:setGroupPressure(g, pa(n, k))
      sag(n, d, k)
      work[n] = nil
    end
  end)
end

function M.aim(ox, oy, oz, dx, dy, dz, reach)
  learn()
  local o, d, base = vec3(ox, oy, oz), vec3(dx, dy, dz), obj:getPosition()
  local best, bestT
  each(function(n, g, w, data)
    local c = (vec3(obj:getNodePosition(data.node1)) + vec3(obj:getNodePosition(data.node2))) * 0.5 + base
    local axis = (vec3(obj:getNodePosition(data.node2)) - vec3(obj:getNodePosition(data.node1))):normalized()
    -- (the ray against the wheel's disc: where it passes the plane of the wheel)
    local k = d:dot(axis)
    local r = (w.radius or 0.3) + M.NEAR_M
    local t = math.abs(k) > 0.15 and (c - o):dot(axis) / k or (c - o):dot(d)
    if t > 0.1 and t < reach and ((o + d * t) - c):length() < r and (not bestT or t < bestT) then best, bestT = { n, g }, t end
  end)
  say(best and string.format('{n=%q,p=%.3f,d=%.2f}', best[1], share(best[1], best[2]), bestT) or nil)
end

function M.tell() say(nil) end

local function updateGFX(dt)
  if dt <= 0 then return end
  for n, w in pairs(work) do
    w.t = w.t + dt
    local k = math.min(1, w.t / w.s)
    -- (going: fast at first, a hiss, then slower)
    if w.to < w.from then k = 1 - (1 - k) ^ 2 end
    obj:setGroupPressure(w.g, w.from + (w.to - w.from) * k)
    if w.d then sag(n, w.d, share(n, w.g)) end
    if w.t >= w.s then work[n], tellIn = nil, 0.1 end      -- (full, or empty: it's known at once)
  end
  if tellIn then
    tellIn = tellIn - dt
    if tellIn <= 0 then tellIn = nil say(nil) end
  end
end

M.updateGFX = updateGFX
function M.onExtensionLoaded() learn() tellIn = 0.2 end
function M.onReset() work, new, limp = {}, {}, {} end

return M
