-- A car's tyres on a trip (beamngFishing/trip/tyres.lua loads it; the rules are trip/air.lua's): one that loses its air slowly, one that's pumped up again, one with a hole that loses it once more.
-- The game's own flat tyre (beamstate.deflateTire) is a bang and for good; here the air goes and comes, and the car says so by how it drives.
-- A tyre's air is a number: 1 is the pressure the car was made with, 0 flat. Its hole: the minutes in which it goes from 1 to soft.
--   leak(name, s, hole)  the tyre ('FL', 'RR' ...) loses its air in s seconds from now; pumped up again it has that hole
--   set({ FL = 0..1 }, { FL = hole })  as it was when the car was written down
--   seal(name, to, s)    its hole closed, and at least `to` of its air in s seconds (a long flat one off a wreck too: its rubber as it was made, near enough)
--   pump(name, more)     so much more in it, a stroke; let(name, s)  the valve open for s seconds more
--   rest(is)             nobody at the keys: nothing leaks
--   aim(ox, oy, oz, dx, dy, dz, reach)   which tyre the ray (world) meets, or is the nearest to: answers beamngFishing_core.tripSays('career', id, { tyre = { n =, p = (with what is on its way in), d = (m from the
--                     eyes), x, y, z = its middle, r = m } or false, all = { FL = p ... }, holes = { FL = min }, right = { FL = kPa } })
local M = {}

M.FLAT_PA = 0.1 * 6894.757 + 101325   -- what the game leaves in a flat one
M.SAG = 0.45                          -- with less air than this its rubber gives (air.lua's SOFT)
M.GASH = 0.6                          -- min: the hole of one that burst on the way (air.lua's GASH_MIN)
M.OUT_S = 8                           -- s in which it falls to a third with the valve open (air.lua's)
M.STROKE_S = 0.3                      -- s a stroke's air takes to come in
M.NEAR_M = 0.16                       -- m a ray may miss a tyre by

local work = {}             -- wheel's name -> { from, to (Pa), t, s }
local new = {}              -- wheel's name -> Pa as the car was made
local limp = {}             -- wheel's name -> how stiff it is now (nil: as made)
local holes = {}            -- wheel's name -> the min its hole takes from right to soft
local puffs = {}            -- wheel's name -> { left, rate }: a stroke's air on its way in
local since = 0             -- s the holes have not been reckoned yet
local resting = false
local tellIn = nil

local function each(fn)
  for i, w in pairs(wheels.wheels or {}) do
    local d = v.data.wheels[i]
    local g = d and d.pressureGroup and v.data.pressureGroups and v.data.pressureGroups[d.pressureGroup]
    if g and w.name then fn(w.name, g, w, d) end
  end
end

-- (what it was made with is written in its part; one that has none told: what's in it now, if it isn't flat already)
local function learn()
  each(function(n, g, _, d)
    if not new[n] then new[n] = math.max(M.FLAT_PA + 60000, tonumber(d.pressurePSI) and d.pressurePSI * 6894.757 + 101325 or obj:getGroupPressure(g)) end
  end)
end

local function share(n, g) return math.max(0, math.min(1.5, (obj:getGroupPressure(g) - M.FLAT_PA) / (new[n] - M.FLAT_PA))) end
local function pa(n, k) return M.FLAT_PA + (new[n] - M.FLAT_PA) * k end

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

local function list(t, of)
  local o = {}
  for n, x in pairs(t) do o[#o + 1] = string.format('[%q]=%.3f', n, of and of(x) or x) end
  return '{' .. table.concat(o, ',') .. '}'
end

-- (asked: which one is looked at, or false. Told by itself, nothing of that: it would take the tyre out from under the pump)
local function say(tyre, asked)
  learn()
  local all = {}
  each(function(n, g) all[n] = share(n, g) end)
  obj:queueGameEngineLua(string.format("if beamngFishing_core then beamngFishing_core.tripSays('career', %d, { %sall = %s, holes = %s, right = %s }) end", obj:getId(), asked and 'tyre = ' .. (tyre or 'false') .. ', ' or '',
    list(all), list(holes), list(new, function(p) return (p - 101325) / 1000 end)))
end

local function one(name, fn)
  learn()
  each(function(n, g, w, d) if n == name then fn(n, g, w, d) end end)
end

function M.leak(name, s, hole)
  one(name, function(n, g, _, d)
    holes[n] = hole
    work[n] = { from = obj:getGroupPressure(g), to = M.FLAT_PA, t = 0, s = s, g = g, d = d }
  end)
end

-- What a burst or years on a flat did to its rubber, undone.
local function whole(n, w, d)
  if w and w.isTireDeflated then
    limp[n] = limp[n] or 0                        -- (limp too: the game's doing)
    if damageTracker and damageTracker.setDamage then damageTracker.setDamage('wheels', 'tire' .. n, false) end
  end
  if w then w.isTireDeflated = false end
  for _, c in pairs(d.treadNodes or {}) do
    local x = v.data.nodes[c]
    if x and x.frictionCoef then obj:setNodeFrictionSlidingCoefs(c, x.frictionCoef, x.slidingFrictionCoef or x.frictionCoef) end
  end
end

function M.seal(name, to, s)
  one(name, function(n, g, w, d)
    whole(n, w, d)
    holes[n], puffs[n] = nil, nil
    work[n] = { from = obj:getGroupPressure(g), to = pa(n, math.max(to, share(n, g))), t = 0, s = s or 3, g = g, d = d }
  end)
end

-- (what is already on its way comes in with it)
function M.pump(name, more)
  one(name, function(n, _, w, d)
    if w and w.isTireDeflated then whole(n, w, d) end
    work[n] = nil
    local left = more + (puffs[n] and puffs[n].left or 0)
    puffs[n] = { left = left, rate = left / M.STROKE_S }
  end)
end

local function put(n, g, d, k)
  obj:setGroupPressure(g, pa(n, k))
  sag(n, d, k)
end

function M.let(name, s)
  one(name, function(n, g, _, d)
    work[n], puffs[n] = nil, nil
    put(n, g, d, share(n, g) * math.exp(-s / M.OUT_S))
  end)
end

function M.set(levels, h)
  learn()
  each(function(n, g, w, d)
    if h then holes[n] = h[n] end
    local k = levels[n]
    if not k then return end
    if k > 0.97 and k < 1.03 then k = 1 end
    if math.abs(share(n, g) - k) < 0.005 and not (w and w.isTireDeflated and k > 0.1) then return end
    if k > 0.1 and w and w.isTireDeflated then whole(n, w, d) end
    work[n], puffs[n] = nil, nil
    put(n, g, d, k)
  end)
end

function M.rest(is) resting = is == true end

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
    if t > 0.1 and t < reach and ((o + d * t) - c):length() < r and (not bestT or t < bestT) then best, bestT = { n, g, c, w.radius or 0.3 }, t end
  end)
  say(best and string.format('{n=%q,p=%.3f,d=%.2f,x=%.3f,y=%.3f,z=%.3f,r=%.3f}', best[1], share(best[1], best[2]) + (puffs[best[1]] and puffs[best[1]].left or 0), bestT, best[3].x, best[3].y, best[3].z, best[4]) or nil, true)
end

function M.tell() say() end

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
  since = resting and 0 or since + dt
  local due = since >= 0.1 and next(holes) ~= nil
  if next(puffs) or due then
    each(function(n, g, _, d)
      local q, hole = puffs[n], due and not work[n] and holes[n]
      if not (q or hole) then return end
      local k = share(n, g)
      if hole then k = k * math.exp(math.log(M.SAG) * since / (60 * hole)) end
      if q then
        local more = math.min(q.left, q.rate * dt)
        k, q.left = k + more, q.left - more
        if q.left <= 1e-6 then puffs[n], tellIn = nil, tellIn or 0.05 end
      end
      put(n, g, d, k)
    end)
  end
  if since >= 0.1 then since = 0 end
  if tellIn then
    tellIn = tellIn - dt
    if tellIn <= 0 then tellIn = nil say() end
  end
end

M.updateGFX = updateGFX
function M.onExtensionLoaded() learn() tellIn = 0.2 end
function M.onReset()
  work, new, limp, holes, puffs, since = {}, {}, {}, {}, {}, 0
  obj:queueGameEngineLua(string.format("if beamngFishing_core then beamngFishing_core.tripSays('career', %d, { setBack = true }) end", obj:getId()))
end
-- (the game's own burst: it has a big hole from now on)
function M.onTireDeflated(id)
  local w = wheels.wheels and wheels.wheels[id]
  if w and w.name then holes[w.name], work[w.name], puffs[w.name], tellIn = M.GASH, nil, nil, 0.1 end
end

return M
