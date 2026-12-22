-- Reading the water: where fish are likelier (a deeper pocket, a drop-off, along the bank or by structure such as a
-- pier or a rock) shows now and then on the surface: a ring where one rises, now and then a small jump. The player can
-- read the water before casting, and the same reading makes bites come sooner there (habitat.lua, ctx.quality). Pure:
-- core.lua reads points in view with its water probe and draws the signs (visuals.lua); tests/test_scout.lua.
local M = {}

M.SAMPLE_EVERY_S = 1.0  -- s between reads of a point of water (5 probes each: raycasts, so no more often)
M.RING_M = 4            -- m: the depths round a point are read this far off it, 4 ways
M.MIN_R = 6             -- m: the nearest a point is read (nearer, the player sees the bottom anyway)
M.VIEW_HALF = 0.7       -- rad either side of the view a point is read (about the screen's width)
M.KEEP = 4              -- the best spots remembered
M.LIFE_S = 150          -- s a spot is remembered after it was last read: the fish move on
M.MERGE_M = 6           -- m: points closer than this are one spot
M.MIN_Q = 0.4           -- water poorer than this shows no signs (open water of one depth, a shallow flat)
M.SHOW_MIN_S, M.SHOW_MAX_S = 3, 10   -- s between signs: with the best water about, with only middling water
M.JUMP_CHANCE = 0.3     -- of a sign over the best water: a small jump (a splash), else a ring
M.AVOID_M = 5           -- m: no sign this close to the float (it would read as a nibble)
M.DEEP_M = 4            -- m of water that counts as deep (more counts no more)
M.POCKET_M = 1.5        -- m deeper than the water round it: a full pocket (or drop-off)

local function clamp(x, a, b) return math.max(a, math.min(b, x)) end

-- How good the water is at a point, 0..1: depth (m) there, around: what lies RING_M off it each way (its depth, or
-- false: land, shallows, a pier or a rock over the water).
function M.quality(depth, around)
  around = around or {}
  local d0 = tonumber(depth) or 0
  local deep = clamp((d0 - 0.5) / (M.DEEP_M - 0.5), 0, 1)
  local sum, n, edge, drop = 0, 0, 0, 0
  for _, a in ipairs(around) do
    if a then
      sum, n = sum + a, n + 1
      drop = math.max(drop, math.abs(a - d0))
    else
      edge = edge + 1
    end
  end
  local pocket = n > 0 and clamp((d0 - sum / n) / M.POCKET_M, 0, 1) or 0
  local relief = math.max(pocket, 0.7 * clamp(drop / M.POCKET_M, 0, 1))
  -- one or two ways onto the bank or structure: an edge; hemmed in on every side, a puddle among rocks
  local near = clamp(edge / 2, 0, 1)
  if #around > 0 and edge == #around then near = 0.3 end
  return clamp(0.35 * deep + 0.35 * relief + 0.3 * near, 0, 1)
end

function M.new() return { spots = {} } end

function M.forget(sc)
  sc.spots, sc.nextAt, sc.sampleAt = {}, nil, nil
end

-- A point to read (x, y): somewhere in view from (ox, oy) facing (fx, fy) (flat, unit), between minR and maxR m.
-- rand(): uniform [0, 1).
function M.candidate(rand, ox, oy, fx, fy, minR, maxR)
  local a = math.atan2(fy, fx) + (rand() * 2 - 1) * M.VIEW_HALF
  local r = minR + (maxR - minR) * math.sqrt(rand())   -- (even over the area, not bunched up close)
  return ox + math.cos(a) * r, oy + math.sin(a) * r
end

-- A point read: remembered if the water is good enough (a spot near it kept, the better of the two). Returns the spot.
function M.offer(sc, x, y, z, q, now)
  if q < M.MIN_Q then return nil end
  for _, s in ipairs(sc.spots) do
    if (s.x - x) ^ 2 + (s.y - y) ^ 2 < M.MERGE_M ^ 2 then
      if q > s.q then s.x, s.y, s.z, s.q = x, y, z, q end
      s.seen = now
      return s
    end
  end
  local s = { x = x, y = y, z = z, q = q, seen = now }
  sc.spots[#sc.spots + 1] = s
  table.sort(sc.spots, function(a, b) return a.q > b.q end)
  while #sc.spots > M.KEEP do table.remove(sc.spots) end
  return s
end

-- Shift the spots by (dx, dy, dz): BeamNG.Earth moved its origin.
function M.shift(sc, dx, dy, dz)
  for _, s in ipairs(sc.spots) do s.x, s.y, s.z = s.x + dx, s.y + dy, s.z + (dz or 0) end
end

local function interval(best, rand)
  local u = clamp((best - M.MIN_Q) / (1 - M.MIN_Q), 0, 1)
  return (M.SHOW_MAX_S - (M.SHOW_MAX_S - M.SHOW_MIN_S) * u) * (0.6 + 0.8 * rand())
end

-- A sign due now: the spot (picked among those remembered, the better ones far oftener) and 'ring' or 'jump', or nil.
-- avoid: { x, y } (the float) or nil.
function M.due(sc, now, rand, avoid)
  for i = #sc.spots, 1, -1 do
    if now - sc.spots[i].seen > M.LIFE_S then table.remove(sc.spots, i) end
  end
  local list, total, best = {}, 0, 0
  for _, s in ipairs(sc.spots) do
    if not avoid or (s.x - avoid.x) ^ 2 + (s.y - avoid.y) ^ 2 >= M.AVOID_M ^ 2 then
      list[#list + 1] = s
      total = total + s.q * s.q
      best = math.max(best, s.q)
    end
  end
  if #list == 0 then sc.nextAt = nil return nil end
  if not sc.nextAt then sc.nextAt = now + interval(best, rand) return nil end
  if now < sc.nextAt then return nil end
  sc.nextAt = now + interval(best, rand)
  local r, chosen = rand() * total, list[#list]
  for _, s in ipairs(list) do
    if r < s.q * s.q then chosen = s break end
    r = r - s.q * s.q
  end
  return chosen, (rand() < M.JUMP_CHANCE * chosen.q) and 'jump' or 'ring'
end

return M
