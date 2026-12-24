-- The robot's sense for a part it looks for, as a detector in
-- S.T.A.L.K.E.R.: it says roughly which way, never where. A sector, wide from far and narrow from near, whose middle wanders: the part is always somewhere in it. It
-- ticks, faster as you come closer; a part is heard for HEAR_S and then only seen. From GLOW_M on the part itself pulses. It costs no charge: a flat robot finds its way too.
-- Pure (tests/test_sense.lua); the game's side is seeker.lua. A hit: { key (always the same for the same part), x, y, z, ... }.
local M = {}

M.FAR_M = 150               -- m: farther off there's nothing
M.HERE_M = 4                -- m: nearer than this it only says "here"
M.WIDE = { 62, 9 }          -- deg to each side: at FAR_M and at HERE_M ...
M.CAR = { 1.35, 24 }        -- ... at the wheel so many times as wide, and never narrower than this
M.WANDER = 0.55             -- how far off the middle the part may be, of the half width ...
M.WANDER_S = 11             -- ... and s the sector takes to swing from side to side
M.STICK = 0.85              -- another part must be so much nearer to be the one it follows

M.EVERY = { 2.3, 0.13 }     -- s between two ticks: at FAR_M, on top of it
M.HEAR_S = 60               -- s a part is heard in all
M.UNEVEN = 0.35             -- how uneven they come, of the time between two

M.GLOW_M = { 20, 13 }       -- m: here it begins to glow, from here it's full
M.PULSE_S = 2.8             -- s a pulse takes

local function clamp(v, a, b) return math.max(a, math.min(b, v)) end

-- How near, 0 (FAR_M or farther) .. 1 (there): finer close by than far off.
function M.near(d) return 1 - math.sqrt(clamp((d - M.HERE_M) / (M.FAR_M - M.HERE_M), 0, 1)) end

-- Half of the sector (deg).
function M.half(d, inCar)
  local k = M.near(d)
  local w = M.WIDE[1] + (M.WIDE[2] - M.WIDE[1]) * k
  return inCar and clamp(w * M.CAR[1], M.CAR[2], 85) or w
end

-- s to the next tick; u: 0..1, chance.
function M.every(d, u)
  local s = M.EVERY[2] + (M.EVERY[1] - M.EVERY[2]) * (1 - M.near(d)) ^ 1.3
  return s * (1 + M.UNEVEN * (2 * (u or 0.5) - 1))
end

-- A number out of a key, 0..1: each part's sector wanders in its own time.
local function phase(key)
  local n = 7
  for i = 1, #key do n = (n * 31 + key:byte(i)) % 1009 end
  return n / 1009
end

local function wrap(a) return (a + 180) % 360 - 180 end

-- The one it follows: the nearest, or the one it followed (was: its key) unless another is much nearer. me: { x, y, z }. Returns the hit and how far (m).
function M.pick(hits, me, was)
  local best, bestD, old, oldD
  for _, h in ipairs(hits) do
    local d = math.sqrt((h.x - me.x) ^ 2 + (h.y - me.y) ^ 2 + (h.z - me.z) ^ 2)
    if d <= M.FAR_M then
      if not bestD or d < bestD then best, bestD = h, d end
      if h.key == was then old, oldD = h, d end
    end
  end
  if old and bestD > oldD * M.STICK then return old, oldD end
  return best, bestD
end

-- What the dial shows of a hit d m away: { mid, half (deg, mid: from where you look, + to the right), near (0..1), here }. fwd: { x, y }, the way you look; t: s.
function M.sector(hit, d, me, fwd, t, inCar)
  local near = M.near(d)
  if d <= M.HERE_M and not inCar then return { mid = 0, half = 180, near = 1, here = true } end
  local half = M.half(d, inCar)
  local to = wrap(math.deg(math.atan2(hit.x - me.x, hit.y - me.y) - math.atan2(fwd.x, fwd.y)))
  local off = half * M.WANDER * math.sin(2 * math.pi * (t / M.WANDER_S + phase(tostring(hit.key))))
  return { mid = wrap(to + off), half = half, near = near }
end

------------------------------------------------------------------------------------------
-- the ticks. st: { next (s to go), heard = { [key] = s } }

function M.new() return { next = 0, heard = {} } end

-- Is it heard at all? o: { silent (the setting), hush (a fish on, a screen up, you're shut down) }
function M.audible(st, key, o) return not (o.silent or o.hush) and (st.heard[key] or 0) < M.HEAR_S end

-- dt s went by, the part key d m away; u: 0..1, chance. True: now it ticks. How long it has been heard counts by the clock, not by the ticks.
function M.tick(st, dt, key, d, u, o)
  if not M.audible(st, key, o or {}) then st.next = 0 return false end
  st.heard[key] = (st.heard[key] or 0) + dt
  st.next = math.min(st.next, M.every(d, 1)) - dt      -- (come nearer since the last one: it doesn't wait for the old time)
  if st.next > 0 then return false end
  st.next = M.every(d, u)
  return true
end

------------------------------------------------------------------------------------------
-- the glow

-- How bright, 0..1: nothing from GLOW_M[1] on, a slow pulse that never goes quite out.
function M.glow(d, t, key)
  local k = clamp((M.GLOW_M[1] - d) / (M.GLOW_M[1] - M.GLOW_M[2]), 0, 1)
  if k <= 0 then return 0 end
  local p = 0.5 - 0.5 * math.cos(2 * math.pi * (t / M.PULSE_S + phase(tostring(key or ''))))
  return k * (0.18 + 0.82 * p * p)
end

return M
