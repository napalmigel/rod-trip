-- A car on a rope (beamngFishing/trip/rope.lua loads this extension into both of them): where its hooks go, the pull on them, and what the one behind does by
-- itself: out of gear, its handbrake off, its wheels turned to where the rope goes, a little brake when it comes nearer than the rope is long.
--   ask()                   it answers beamngFishing_core.tripSays('fluids', id, { tow = { front = node id, back = node id, kg } })
--   pull(e, x, y, z, s)     the rope's pull on that end ('front', 'back'), N in the world, for s seconds or until the next word
--   follow(x, y, b)         it is towed: the way its rope goes from its hook (level, in the world), and how hard to brake (0..1)
--   let(stay)               the rope is off, or nobody drives: hands off its wheel (stay: the handbrake on, so that it stays where it is)
local M = {}

M.END_M = 0.9                -- m from a car's end: the hook is this near to it ...
M.LOW = 0.55                 -- ... and in this lower share of its height
M.STIFF = 1e5                -- N/m: beams from here on count as its frame's
M.ROUND_M = 0.85             -- m round the hook: the metal the pull is shared by, each piece by its weight
M.LOCK = 0.55                -- rad its wheels turn, about
M.STEER_S = 0.2              -- s its wheel takes to come round
M.CALM_MS = 9                -- m/s: at this speed it steers half as much, or it would snake
M.AHEAD_S = 0.35             -- s: it knows where its own nose is swinging to

local ends = nil             -- { front = { node, nodes = { { id, share } ... } }, back = ... }
local kg = 0
local now = {}               -- end -> { x, y, z, s }
local towed = nil            -- { x, y, brake }
local wheel, nose, swing = 0, nil, 0      -- its wheel; where its nose pointed a frame ago, how fast that turns (rad/s, > 0: to the right)

-- (a bumper's skin, a lid, a lamp: nothing to hang a car on)
local SOFT = { 'door', 'hood', 'trunk', 'gate', 'hatch', 'lid', 'glass', 'mirror', 'fender', 'spoiler', 'lip', 'light', 'grille', 'canopy', 'plate', 'seat', 'radiator', 'exhaust', 'mudflap',
  'antenna', 'visor', 'intercooler', 'fan', 'hub', 'tire', 'wheel', 'brake', 'pushbar', 'skirt', 'diffuser' }
local function soft(n)
  local s = (n.partOrigin or ''):lower()
  for _, w in ipairs(SOFT) do if s:find(w, 1, true) then return true end end
  return false
end

local function learn()
  ends, kg = {}, 0
  local at, stiff, list = {}, {}, {}
  local low, high, first, last = math.huge, -math.huge, math.huge, -math.huge
  for _, n in pairs(v.data.nodes) do
    local p = obj:getOriginalNodePositionRelative(n.cid)
    at[n.cid] = p
    kg = kg + obj:getNodeMass(n.cid)
    if not n.wheelID then
      low, high, first, last = math.min(low, p.z), math.max(high, p.z), math.min(first, p.y), math.max(last, p.y)
      if not soft(n) then list[#list + 1] = n.cid end
    end
  end
  for _, b in pairs(v.data.beams) do
    if b.id1 and b.id2 and (b.beamType or 0) == 0 and not b.wheelID and (tonumber(b.beamSpring) or 0) >= M.STIFF then
      local k = math.min(2e6, tonumber(b.beamSpring) or 0)
      stiff[b.id1], stiff[b.id2] = (stiff[b.id1] or 0) + k, (stiff[b.id2] or 0) + k
    end
  end
  table.sort(list)
  for _, e in ipairs({ { 'front', first, 1 }, { 'back', last, -1 } }) do
    local best, bestK
    for _, c in ipairs(list) do
      local p = at[c]
      local far = (p.y - e[2]) * e[3]
      if far < M.END_M and p.z < low + (high - low) * M.LOW and (stiff[c] or 0) > 0 then
        local k = stiff[c] * math.sqrt(obj:getNodeMass(c)) * math.exp(-far / 0.3) * math.exp(-math.abs(p.x) / 1.2)
        if not best or k > bestK * 1.0001 then best, bestK = c, k end
      end
    end
    if best then
      local d, sum = { node = best, nodes = {} }, 0
      for _, c in ipairs(list) do
        local m = (at[c] - at[best]):length() < M.ROUND_M and (stiff[c] or 0) > 0 and obj:getNodeMass(c) or 0
        if m > 0 then d.nodes[#d.nodes + 1] = { c, m } sum = sum + m end
      end
      for _, x in ipairs(d.nodes) do x[2] = x[2] / sum end
      ends[e[1]] = d
    end
  end
end

function M.ask()
  if not ends then learn() end
  local s = string.format('kg=%.0f', kg)
  for k, d in pairs(ends) do s = s .. string.format(',%s=%d', k, d.node) end
  obj:queueGameEngineLua(string.format("if beamngFishing_core and beamngFishing_core.tripSays then beamngFishing_core.tripSays('fluids',%d,{tow={%s}}) end", obj:getId(), s))
end

function M.pull(e, x, y, z, s) now[e] = { vec3(x, y, z), s or 0.05 } end

local function roll()                                  -- (first of all: handbrake off, out of gear)
  input.event('parkingbrake', 0, FILTER_DIRECT)
  if controller.mainController and controller.mainController.shiftToGearIndex then controller.mainController.shiftToGearIndex(0) end
end

function M.follow(x, y, b)
  if not towed then roll() end
  towed = { x = x, y = y, brake = b or 0, s = 0.5 }
end

function M.let(stay)
  if towed then
    towed, wheel, nose, swing = nil, 0, nil, 0
    input.event('steering', 0, FILTER_DIRECT)
    input.event('brake', 0, FILTER_DIRECT)
  end
  if stay then input.event('parkingbrake', 1, FILTER_DIRECT) end
end

function M.updateGFX(dt)
  if dt <= 0 then return end
  for e, p in pairs(now) do
    local d = ends and ends[e]
    if d then for _, n in ipairs(d.nodes) do obj:applyForceVectorTime(n[1], p[1] * n[2], dt) end end
    p[2] = p[2] - dt
    if p[2] <= 0 then now[e] = nil end
  end
  if not towed then return end
  local f = obj:getDirectionVector()
  f = vec3(f.x, f.y, 0):normalized()
  local ahead, side = towed.x * f.x + towed.y * f.y, towed.x * f.y - towed.y * f.x      -- (side > 0: to its right)
  local to = math.atan2(side, math.max(0.05, ahead))
  if nose then swing = swing + ((nose.y * f.x - nose.x * f.y) / dt - swing) * math.min(1, dt * 12) end
  nose = f
  local v = obj:getVelocity():length()
  local want = math.max(-1, math.min(1, (to - swing * M.AHEAD_S * math.min(1, v / M.CALM_MS)) / M.LOCK / (1 + (v / M.CALM_MS) ^ 2)))
  wheel = wheel + (want - wheel) * math.min(1, dt / M.STEER_S)
  input.event('steering', wheel, FILTER_DIRECT)
  input.event('brake', towed.brake, FILTER_DIRECT)
end

function M.onReset() now, towed, wheel = {}, nil, 0 end
M._ends = function() if not ends then learn() end return ends, kg end      -- (tests)

return M
