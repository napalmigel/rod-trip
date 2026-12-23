-- The fight with a hooked fish: it runs and rests, the player reels (or lets the reel give line), the line's tension
-- follows. Too much tension for too long breaks the line, too little for too long lets the hook fall out, all the line
-- out breaks it too; the fish is landed at the bank. Junk (a boot, a tyre) is dead weight: it never runs and never
-- comes off.
-- The reel's drag (the wheel, kept per rod) is where the spool slips and gives line while you let go of the crank:
-- loose, the fish takes line easily, the line is safe and the fish tires slowly; tight, it tires sooner, but a lunge
-- or a fast run can break the line before the drag gives. Cranking holds the spool: crank through a run and the line
-- goes, whatever the drag. A run swings the fish off to one side: the rod held off to the other side (side strain) tires it faster and
-- turns it; pointed straight at it, the rod gives no leverage. How heavy a fish the tackle holds (M.holds) is a matter of
-- its strength: one that outpulls it hardly tires on it and runs longer, until all the line is out. Pure: the random source
-- is passed in (tests/test_fight.lua, tests/test_drag.lua, tests/test_reels.lua).
local M = {}

-- Tension is the pull over the rod's line strength: 1 breaks it.
M.REEL_SPEED = 2.4      -- m/s the reel brings line in with nothing pulling back (the rod's own: opts.reelSpeed)
M.REEL_EFFORT = 0.15    -- tension the crank adds on its own
M.DRAG = 0.8            -- tension at which the spool slips and gives line, to start with (opts.drag: the rod's own)
M.DRAG_MIN = 0.35       -- the wheel's range: the loosest drag ...
M.DRAG_MAX = 0.95       -- ... and the tightest ...
M.DRAG_STEP = 0.05      -- ... one notch
M.DRAG_STICK = 1.2      -- x: a still spool holds this much over its drag before it slips (set tight, a lunge breaks
                        -- the line before the drag gives). The reel's own: opts.stick (a good one is smooth: near 1)
M.LINE_OUT = 3.0        -- m/s of line given per unit of load over the drag ...
M.LINE_OUT_MAX = 6.0    -- ... at most
M.DRAG_SPEED = 0.03     -- tension each m/s of line running off a slipping spool adds (a big fish's fast run on a
                        -- tight drag breaks the line)
M.LINE_MAX_M = 80       -- the spool (the rod's own: opts.lineMax): all of it out and the line goes
M.SNAP_S = 0.5          -- s at or over 1 before the line breaks (the rod's own: opts.give, a soft one forgives more)
M.MATCH = 1.25          -- a fish that pulls up to this many times the tackle's strength is held: it tires as it should.
                        -- Its weight is what the tackle holds (M.holds); a fish twice as heavy is held half as well:
M.HOLD_TIRE = 1.2       -- ... it tires that much slower (the share held, to this power: a light line can't wear it out) ...
M.HOLD_RUN = 2.2        -- ... its runs are up to this much longer (you can't turn it) ...
M.HOLD_WIND = 0.20      -- ... and between them it comes in slower, down to this much of the reel's speed
M.TYPICAL_POWER = 1.3   -- the fish M.holds has in mind (species.lua's power: a carp, a conger)
M.SLACK = 0.1           -- under this the line is slack ...
M.SLACK_S = 6           -- ... and after this long the hook falls out
M.LAND_M = 1.5          -- m: in reach, landed
M.RESPONSE = 5          -- 1/s: how fast the tension follows (the line's stretch)
M.RUN_RAMP_S = 0.35     -- s a run takes to reach its full pull (the player sees it coming)
M.JUMP_CHANCE = 0.35    -- a jumper's run starts with a leap this often
M.RUN_SIDE_CHANCE = 0.7 -- a run swings off to the left or the right this often (else straight out)
M.RUN_SWING = 1.6       -- m/s a fresh fish swings sideways on such a run
M.RUN_SWING_MAX = 0.7   -- rad (40°) off the line it was hooked on, at most
M.ANGLE_STAMINA_BONUS = 0.35   -- x more stamina drain with the rod held well off to the side, against the run
M.ANGLE_MIN_DEG = 8     -- the rod's angle off the line to the fish: under this it points at it (no leverage) ...
M.ANGLE_FULL_DEG = 35   -- ... full leverage from this (the fish still on screen in the walker's 55° view) ...
M.ANGLE_MAX_DEG = 100   -- ... to this, then less ...
M.ANGLE_ZERO_DEG = 140  -- ... and none with your back to it
M.ANGLE_FOLLOW = 0      -- the rod held to the side the fish swings to (following it, not against it): this share
M.ANGLE_TURN = 0.6      -- full side strain slows a run's swing by this much
M.ANGLE_RESPONSE = 4    -- 1/s: how fast the leverage follows the rod

-- How hard a fish pulls on a run (in starter-line strengths): grows with its weight but levels off, so a big fish is a
-- matter of a stronger line and patience, not impossible. And how many seconds of hard running it has in it.
function M.pullOf(fish)
  if fish.junk then return 0.2 + 0.03 * fish.kg end
  return fish.power * (0.3 + 0.5 * math.log(1 + fish.kg))
end
function M.staminaOf(fish) return fish.junk and 0 or 6 + 4 * fish.kg ^ 0.6 end

-- How well tackle this strong holds a fish: 1 up to MATCH times its strength, less and less past it.
function M.hold(fish, strength)
  if fish.junk then return 1 end
  return math.min(1, M.holds(strength, fish.power) / math.max(1e-6, fish.kg))
end

-- The heaviest fish (kg) tackle this strong holds: what's written on a rod or a reel. (pullOf turned round.)
function M.holds(strength, power)
  return math.max(0.1, math.exp((M.MATCH * strength / (power or M.TYPICAL_POWER) - 0.3) / 0.5) - 1)
end

-- A drag setting kept in range and on a notch.
function M.clampDrag(v)
  v = tonumber(v) or M.DRAG
  v = math.max(M.DRAG_MIN, math.min(M.DRAG_MAX, v))
  return M.DRAG_MIN + math.floor((v - M.DRAG_MIN) / M.DRAG_STEP + 0.5) * M.DRAG_STEP
end

-- The drag as a share of the wheel's range (0: loosest, 1: tightest), and whether it is set so tight that a still
-- spool holds past the line's strength (a lunge can break it).
function M.dragSetting(v) return (M.clampDrag(v) - M.DRAG_MIN) / (M.DRAG_MAX - M.DRAG_MIN) end
function M.dragTight(v, stick) return M.clampDrag(v) * (stick or M.DRAG_STICK) >= 1 end

-- (a run's way: -1 to the left, 1 to the right, 0 straight out)
local function runSide(rand)
  local u = rand()
  if u < M.RUN_SIDE_CHANCE / 2 then return -1 end
  if u < M.RUN_SIDE_CHANCE then return 1 end
  return 0
end

-- A fight with fish (species.pick) hooked dist m away. opts: { strength (the tackle's: gear.setup), reelSpeed, lineMax, drag,
-- stick (the reel's), give (the rod's), tire (x: how fast it tires against you, rested) }.
-- A fish starts with a run. side: how far it has swung off the line it was hooked on (rad, + to the right).
function M.new(fish, dist, rand, opts)
  opts = opts or {}
  local stamina = M.staminaOf(fish)
  local f = { fish = fish, dist = dist, tension = 0, pull = 0, base = M.pullOf(fish), stamina = stamina,
    staminaMax = math.max(stamina, 1e-6), running = not fish.junk, phaseLeft = 1.5 + 2 * rand(), phaseT = 0,
    over = 0, slack = 0, t = 0, result = nil, events = {},
    strength = opts.strength or 1, drag = M.clampDrag(opts.drag or M.DRAG), reelSpeed = opts.reelSpeed or M.REEL_SPEED,
    lineMax = opts.lineMax or M.LINE_MAX_M, slipping = false, lineOut = 0, side = 0, runSide = 0, lever = 0,
    tireX = opts.tire or 1, stick = opts.stick or M.DRAG_STICK, give = opts.give or M.SNAP_S,
    held = M.hold(fish, opts.strength or 1) }
  f.runPull = f.base * (0.9 + 0.4 * rand())
  if f.running and fish.jumps and rand() < M.JUMP_CHANCE then f.events[#f.events + 1] = 'jump' end
  if f.running then f.runSide = runSide(rand) end
  return f
end

-- The drag set to v (kept in range, on a notch): the new setting.
function M.setDrag(f, v)
  f.drag = M.clampDrag(v)
  return f.drag
end

local function nextPhase(f, rand)
  f.phaseT = 0
  local fresh = math.max(0, f.stamina) / f.staminaMax
  if not f.running and f.stamina > 0 then
    f.running = true
    f.runPull = f.base * (0.8 + 0.5 * rand())
    f.phaseLeft = (1 + rand() * (1 + 3 * fresh)) * (1 + (M.HOLD_RUN - 1) * (1 - f.held))    -- shorter runs as it tires
    f.events[#f.events + 1] = 'run'
    if f.fish.jumps and rand() < M.JUMP_CHANCE then f.events[#f.events + 1] = 'jump' end
    f.runSide = runSide(rand)
  else
    f.running = false
    f.phaseLeft = 1.5 + rand() * 2.5
  end
end

-- The rod's leverage on the fish (0..1) with the rod off (rad, + to the right) the line to it: none pointed at it or
-- with your back to it, full from ANGLE_FULL_DEG off; little on the side a run swings to.
function M.leverage(f, off)
  if f.fish.junk then return 0 end
  local deg = math.abs(off) * 180 / math.pi
  local q
  if deg <= M.ANGLE_MIN_DEG or deg >= M.ANGLE_ZERO_DEG then q = 0
  elseif deg < M.ANGLE_FULL_DEG then q = (deg - M.ANGLE_MIN_DEG) / (M.ANGLE_FULL_DEG - M.ANGLE_MIN_DEG)
  elseif deg <= M.ANGLE_MAX_DEG then q = 1
  else q = (M.ANGLE_ZERO_DEG - deg) / (M.ANGLE_ZERO_DEG - M.ANGLE_MAX_DEG) end
  if M.following(f, off) then q = q * M.ANGLE_FOLLOW end
  return q
end

-- The rod on the side a run swings to (it gives the fish its way), or on the other (against it: side strain).
function M.following(f, off)
  return f.running and f.runSide ~= 0 and (off > 0) == (f.runSide > 0)
end
function M.against(f, off)
  return f.running and f.runSide ~= 0 and off ~= 0 and (off > 0) ~= (f.runSide > 0)
end

-- The fish swung into the bank (no water there): it turns back toward the line it was hooked on (asked again while it's
-- still on its way there, it keeps to that).
function M.turnBack(f)
  if f.runSide ~= 0 and f.side ~= 0 then f.runSide = f.side > 0 and -1 or 1 end
  f.side = f.side * 0.9
end

-- The events since the last call ('run', 'jump'), for the sounds and the visuals.
function M.takeEvents(f)
  local e = f.events
  f.events = {}
  return e
end

-- Advance dt s with the player reeling (true) or not; off: the rod's angle off the line to the fish (rad, + to the
-- right; nil: straight at it). Returns the result once there is one: 'landed', 'snapped' (too much tension), 'spooled'
-- (all the line out), 'escaped' (slack line), else nil. f.aground (core.lua sets it): it's drawn up on the bank, where it
-- can't run or shake the hook out, only be dragged on.
function M.step(f, dt, reeling, rand, off)
  if f.result then return f.result end
  f.t = f.t + dt
  local junk = f.fish.junk
  if not junk then
    f.phaseLeft = f.phaseLeft - dt
    f.phaseT = f.phaseT + dt
    if f.aground then f.running, f.phaseLeft = false, math.max(f.phaseLeft, 0.5) end
    if f.phaseLeft <= 0 then nextPhase(f, rand) end
    if f.running and f.stamina <= 0 then f.running, f.phaseLeft = false, 2 end
  end
  f.lever = f.lever + ((off and M.leverage(f, off) or 0) - f.lever) * math.min(1, dt * M.ANGLE_RESPONSE)

  local fresh = math.max(0, f.stamina) / f.staminaMax
  local pull
  if junk then
    pull = f.base
  elseif f.running then
    local ramp = math.min(1, 0.3 + 0.7 * f.phaseT / M.RUN_RAMP_S)
    pull = f.runPull * ramp * (0.9 + 0.1 * math.sin(f.t * 9)) * (0.5 + 0.5 * fresh)
  elseif f.stamina > 0 then
    pull = f.base * 0.25
  else
    pull = f.base * 0.15                               -- worn out: comes in
  end
  pull = pull / f.strength                             -- in this line's strengths
  f.pull = pull

  -- the drag, with the crank let go: the spool slips (gives line) once the pull passes it, a still one a little over
  -- its setting first; the faster the line runs off, the more it takes. Cranking holds the spool. (Junk left alone
  -- pulls nothing out.)
  local target
  f.lineOut = 0
  if reeling then
    f.slipping = false
    target = pull + M.REEL_EFFORT
    f.dist = f.dist - f.reelSpeed * math.max(0.15, 1 - pull / 1.4) * (M.HOLD_WIND + (1 - M.HOLD_WIND) * f.held) * dt
  else
    f.slipping = not junk and pull > (f.slipping and f.drag or f.drag * f.stick)
    target = pull
    if f.slipping then
      f.lineOut = math.min(M.LINE_OUT_MAX, (pull - f.drag) * M.LINE_OUT)
      target = f.drag + M.DRAG_SPEED * f.lineOut
      f.dist = f.dist + f.lineOut * dt
    end
    if not f.running then target = target * 0.6 end   -- (a resting fish: the line sags)
  end
  f.tension = f.tension + (target - f.tension) * math.min(1, dt * M.RESPONSE)

  local tire = (1 + M.ANGLE_STAMINA_BONUS * f.lever) * f.tireX * f.held ^ M.HOLD_TIRE
  if f.running then
    f.stamina = f.stamina - dt * (1 + 2 * f.tension) * tire
  elseif not junk then
    f.stamina = f.stamina - dt * 0.3 * f.tension * tire
  end
  -- a run swings it off to its side (slower as it tires, and against side strain)
  if f.running and f.runSide ~= 0 then
    local swing = f.runSide * M.RUN_SWING * (0.4 + 0.6 * fresh) * (1 - M.ANGLE_TURN * f.lever) / math.max(4, f.dist)
    f.side = math.max(-M.RUN_SWING_MAX, math.min(M.RUN_SWING_MAX, f.side + swing * dt))
  end

  if f.tension >= 1 then f.over = f.over + dt else f.over = math.max(0, f.over - 2 * dt) end
  if f.tension < M.SLACK and not junk and not f.aground then f.slack = f.slack + dt else f.slack = math.max(0, f.slack - 2 * dt) end

  if f.over >= f.give then f.result = 'snapped'
  elseif f.dist >= f.lineMax then f.result = 'spooled'
  elseif f.slack >= M.SLACK_S then f.result = 'escaped'
  elseif f.dist <= M.LAND_M then f.result = 'landed' end
  return f.result
end

return M
