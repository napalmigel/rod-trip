-- How a hooked fish moves in the water: the fight (fight.lua) says how far out it is, which way it has swung and whether
-- it runs; this makes a swimming fish of it. It has weight (it speeds up and turns, never jumps from place to place),
-- weaves from side to side as it runs, dives on a run and comes up as it tires, shakes its head between runs (seen in the
-- rod's tip), thrashes at the surface near the bank, and lies over on its side when it's beaten. It says what is seen on
-- the water: a boil where it turns under the surface, splashes, the wake the line cuts. Pure: the random source is passed
-- in (tests/test_swim.lua); core.lua draws it.
local M = {}

M.FOLLOW = 13                -- 1/s^2: the spring to where the fight has it (its weight: softer is lazier) ...
M.FOLLOW_RUN = 22            -- ... and on a run
M.WEAVE_M = { 0.35, 0.75 }   -- m: how far it weaves off its way, resting and running (a fresh one, 10 m out)
M.WEAVE_S = { 1.1, 0.45 }    -- s between its turns, resting and running (each up to twice as long)
M.DIVE_M = 1.3               -- m: how deep a fresh fish runs (never nearer the bottom than BOTTOM_M)
M.CRUISE_M = 0.45            -- m deep between runs ...
M.TIRED_M = 0.10             -- ... and beaten, at the surface
M.BOTTOM_M = 0.15
M.DEPTH_SPEED = 1.3          -- m/s: how fast it goes down or up
M.NEAR_M = 5.5               -- m: this near it's up at the surface, thrashing
M.SHAKE_EVERY = { 1.6, 4.2 } -- s between head shakes (resting, still strong) ...
M.SHAKE_S = { 0.45, 0.9 }    -- ... each this long ...
M.SHAKE_HZ = 6.5             -- ... this quick
M.THRASH_EVERY = { 0.35, 1.1 } -- s between the splashes near the bank
M.BOIL_M = 0.7               -- m: a turn or a run starting higher than this shows on the surface
M.TAIL_HZ = { 1.1, 2.6 }     -- tail beats a second, resting and running
M.TAIL_YAW = { 0.12, 0.30 }  -- rad: how far its body swings with them
M.WAKE_SPEED = 0.45          -- m/s: the line cutting the water faster than this leaves a wake
M.ROLL_TIRED = 1.15          -- rad: how far over it lies, beaten

local function between(r, rand) return r[1] + (r[2] - r[1]) * rand() end

-- A fish hooked at p ({ x, y }) in water whose surface is at z.
function M.new(p, z)
  return { x = p.x, y = p.y, vx = 0, vy = 0, depth = 0.3, z = z, weave = 0, weaveTo = 0, weaveIn = 0, shake = 0, shakeT = 0,
    shakeIn = 1.2, thrashIn = 0.4, tail = 0, roll = 0, hx = 0, hy = 1, running = false, events = {} }
end

-- The world moved by d (BeamNG.Earth's origin).
function M.shift(s, d) s.x, s.y, s.z = s.x + d.x, s.y + d.y, s.z + d.z end

local function push(s, kind, size) s.events[#s.events + 1] = { kind = kind, x = s.x, y = s.y, size = size } end

-- What was seen on the water since the last call: { kind = 'boil' | 'thrash', x, y, size (0..1) } ...
function M.takeEvents(s)
  local e = s.events
  s.events = {}
  return e
end

-- Advance dt s. c: x, y: where the fight has it; ax, ay: the flat way out to it from the angler (unit); dist: m;
-- running, runSide (-1, 0, 1), fresh (0..1: the stamina left), junk, tension; z: the water's surface; bottom: m deep there;
-- aground: it's drawn up on the bank (z: the ground there): it lies on its side and beats about.
function M.step(s, dt, c, rand)
  if dt <= 0 then return end
  s.z = c.z
  local fresh = math.max(0, math.min(1, c.fresh or 0))
  local run = c.running and not c.junk
  local k = run and 2 or 1
  local near = c.dist < M.NEAR_M
  local wet = not c.aground
  s.aground = c.aground
  -- its weaving: a new side now and then, across the way out
  s.weaveIn = s.weaveIn - dt
  if s.weaveIn <= 0 then
    s.weaveIn = M.WEAVE_S[k] * (1 + rand())
    local far = math.min(1.6, 0.35 + c.dist / 15) * (0.35 + 0.65 * fresh)
    s.weaveTo = c.junk and 0 or (rand() * 2 - 1) * M.WEAVE_M[k] * far
    if wet and run and s.depth < M.BOIL_M and rand() < 0.5 then push(s, 'boil', 0.35 + 0.4 * fresh) end
  end
  s.weave = s.weave + (s.weaveTo - s.weave) * math.min(1, dt * (run and 5 or 2.5))
  if wet and run and not s.running and s.depth < M.BOIL_M then push(s, 'boil', 0.6 + 0.4 * fresh) end   -- (off it goes: a swirl)
  s.running = run

  local tx, ty = c.x - c.ay * s.weave, c.y + c.ax * s.weave
  local kk = run and M.FOLLOW_RUN or M.FOLLOW
  local damp = 2 * math.sqrt(kk) * 0.85
  -- (never more than it can swim: a cast's end or a jump of the numbers doesn't fling it about)
  local fx, fy = kk * (tx - s.x) - damp * s.vx, kk * (ty - s.y) - damp * s.vy
  s.vx, s.vy = s.vx + fx * dt, s.vy + fy * dt
  local v = math.sqrt(s.vx * s.vx + s.vy * s.vy)
  if v > 9 then s.vx, s.vy, v = s.vx * 9 / v, s.vy * 9 / v, 9 end
  s.x, s.y = s.x + s.vx * dt, s.y + s.vy * dt

  -- how deep
  local want
  if c.junk then want = near and 0.05 or 0.25
  elseif near then want = M.TIRED_M + 0.12 * fresh
  elseif run then want = 0.35 + M.DIVE_M * fresh
  else want = M.TIRED_M + (M.CRUISE_M - M.TIRED_M) * math.min(1, fresh * 2) end
  want = wet and math.max(0.04, math.min(want, (c.bottom or 2) - M.BOTTOM_M)) or 0
  s.depth = s.depth + math.max(-M.DEPTH_SPEED * dt, math.min(M.DEPTH_SPEED * dt, want - s.depth))

  -- a head shake now and then: s.shake swings -1 .. 1 with it
  s.shake = 0
  if s.shakeT > 0 then
    s.shakeT = s.shakeT - dt
    s.shakeP = (s.shakeP or 0) + dt * M.SHAKE_HZ * 2 * math.pi
    s.shake = math.sin(s.shakeP) * math.min(1, s.shakeT * 6) * (0.4 + 0.6 * fresh)
  elseif not run and not c.junk and fresh > 0.05 then
    s.shakeIn = s.shakeIn - dt
    if s.shakeIn <= 0 then
      s.shakeIn, s.shakeT, s.shakeP = between(M.SHAKE_EVERY, rand), between(M.SHAKE_S, rand), 0
    end
  end

  -- near the bank it beats the surface (weaker and weaker)
  if near and not c.junk then
    s.thrashIn = s.thrashIn - dt
    if s.thrashIn <= 0 then
      s.thrashIn = between(M.THRASH_EVERY, rand) * (1.6 - 0.6 * fresh)
      if wet then push(s, 'thrash', 0.3 + 0.7 * fresh) end
    end
  end

  -- which way it points: the way it swims; pulled in, its mouth to the rod, less so the harder it swims
  local wx, wy = -c.ax, -c.ay
  if run then
    wx, wy = c.ax, c.ay
    if (c.runSide or 0) ~= 0 then                      -- (swinging across: + is to the right of the way out)
      wx, wy = wx + 1.4 * c.runSide * c.ay, wy - 1.4 * c.runSide * c.ax
    end
  end
  local n = math.max(1e-6, math.sqrt(wx * wx + wy * wy))
  local lead = run and math.min(0.8, v / 2) or math.min(0.35, v / 6)
  wx, wy = wx / n * (1 - lead) + (v > 0.05 and s.vx / v or 0) * lead, wy / n * (1 - lead) + (v > 0.05 and s.vy / v or 0) * lead
  local g = math.min(1, dt * (run and 5 or 2.5))
  local hx, hy = s.hx + (wx - s.hx) * g, s.hy + (wy - s.hy) * g
  n = math.sqrt(hx * hx + hy * hy)
  if n < 1e-3 then hx, hy, n = -s.hy, s.hx, 1 end      -- (turning right round: by one side)
  s.hx, s.hy = hx / n, hy / n

  -- its tail's beat, harder with the speed; beaten, it lies over
  local work = c.junk and 0 or (run and 1 or 0.35) * (0.4 + 0.6 * fresh)
  s.tail = s.tail + dt * 2 * math.pi * (M.TAIL_HZ[1] + (M.TAIL_HZ[2] - M.TAIL_HZ[1]) * work)
  s.yaw = c.junk and 0 or math.sin(s.tail) * (M.TAIL_YAW[1] + (M.TAIL_YAW[2] - M.TAIL_YAW[1]) * work) + 0.35 * s.shake
  local over = (not c.junk and (c.aground or fresh < 0.12 and not run)) and M.ROLL_TIRED or 0
  s.roll = s.roll + (over - s.roll) * math.min(1, dt * 1.6)
end

-- Where a line from the rod's tip (tx, ty, tz) to the fish goes into the water: x, y (nil: it isn't through the surface).
function M.entry(s, tx, ty, tz)
  local fz = s.z - s.depth
  if tz <= s.z or fz >= s.z then return nil end
  local u = (tz - s.z) / (tz - fz)
  return tx + (s.x - tx) * u, ty + (s.y - ty) * u
end

return M
