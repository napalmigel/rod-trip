-- fight.lua's reel drag and the rod's angle: loose drag gives line and tires the fish slowly, tight tires it fast but
-- breaks the line, cranking through a run breaks it at any drag; side strain against a run tires it sooner.
local fight = require('beamngFishing/fight')
local h = require('helpers')
local T = {}

local DT = 1 / 30
local RAD = math.pi / 180
local starter = { strength = 1.0, reelSpeed = 2.2, lineMax = 50 }
local carbon = { strength = 1.45, reelSpeed = 2.7, lineMax = 80 }
local carp5 = { id = 'carp', kg = 5, power = 1.3 }
local carp6 = { id = 'carp', kg = 6, power = 1.3 }
local carp12 = { id = 'carp', kg = 12, power = 1.3 }

local function with(opts, drag)
  local o = {}
  for k, v in pairs(opts) do o[k] = v end
  o.drag = drag
  return o
end

-- Play a fight to its end: reeling(f), off(f) (the rod's angle); the result and the seconds it took.
local function play(fish, opts, reeling, off, seed)
  local rand = h.rng(seed or 1)
  local f = fight.new(fish, 25, rand, opts)
  for _ = 1, 30 * 600 do
    local r = fight.step(f, DT, reeling(f), rand, off and off(f))
    if r then return r, f.t, f end
  end
  return 'timeout', f.t, f
end

local function smart(f) return not f.running and f.tension < 0.75 end
local function always() return true end
local function against(f) return (f.running and f.runSide ~= 0) and -f.runSide * 50 * RAD or 50 * RAD end

local function count(fish, opts, reeling, off, n)
  local res, t = {}, 0
  for seed = 1, n or 20 do
    local r, s = play(fish, opts, reeling, off, seed)
    res[r] = (res[r] or 0) + 1
    if r == 'landed' then t = t + s end
  end
  return res, (res.landed or 0) > 0 and t / res.landed or 0
end

function T.theWheelsNotches()
  h.near(fight.clampDrag(0.1), fight.DRAG_MIN, 1e-9, 'the loosest')
  h.near(fight.clampDrag(3), fight.DRAG_MAX, 1e-9, 'the tightest')
  h.near(fight.clampDrag(0.83), 0.85, 1e-9, 'on a notch')
  h.near(fight.clampDrag(nil), fight.DRAG, 1e-9, 'unset: the default')
  local f = fight.new(carp5, 20, h.rng(1), { drag = 0.6 })
  h.near(f.drag, 0.6, 1e-9, 'a fight starts at the rod\'s drag')
  h.near(fight.setDrag(f, f.drag + fight.DRAG_STEP), 0.65, 1e-9, 'a notch tighter')
  h.near(fight.dragSetting(fight.DRAG_MIN), 0, 1e-9, 'setting 0')
  h.near(fight.dragSetting(fight.DRAG_MAX), 1, 1e-9, 'setting 1')
  h.eq(fight.dragTight(0.95), true, 'the last notches: tight')
  h.eq(fight.dragTight(0.6), false, 'the middle: safe')
end

-- Each rod keeps its own drag in the profile; old or damaged saves are mended.
function T.theDragIsKeptPerRod()
  local profile = require('beamngFishing/profile')
  local p = profile.new()
  h.eq(profile.dragOf(p, 'starter'), nil, 'never set')
  profile.setDrag(p, 'starter', 0.65)
  profile.setDrag(p, 'nosuchrod', 0.5)
  h.near(profile.dragOf(p, 'starter'), 0.65, 1e-9, 'kept')
  h.eq(p.drag.nosuchrod, nil, 'no such rod')
  local old = profile.normalize({ money = 5 })
  h.eq(type(old.drag), 'table', 'an old save gets the table')
  local bad = profile.normalize({ drag = { starter = '0.7', carbon = 'x', nosuchrod = 0.5 } })
  h.near(bad.drag.starter, 0.7, 1e-9, 'a number saved as a string')
  h.eq(bad.drag.carbon, nil, 'not a number: dropped')
  h.eq(bad.drag.nosuchrod, nil, 'a rod that no longer exists: dropped')
end

-- A carp left to run for 6 s: a loose drag lets it take more line, keeps the tension low and tires it less.
function T.looseDragGivesLineAndTiresItSlowly()
  local function hold(drag)
    local rand = h.rng(3)
    local f = fight.new(carp5, 20, rand, with(starter, drag))
    local sum, n = 0, 0
    for _ = 1, 30 * 6 do
      fight.step(f, DT, false, rand)
      sum, n = sum + f.tension, n + 1
    end
    return f.dist, sum / n, f.stamina
  end
  local dLoose, tLoose, sLoose = hold(0.4)
  local dTight, tTight, sTight = hold(0.9)
  assert(dLoose > dTight + 3, 'line out: loose ' .. dLoose .. ' m, tight ' .. dTight .. ' m')
  assert(tLoose < tTight, 'tension: loose ' .. tLoose .. ', tight ' .. tTight)
  assert(sLoose > sTight, 'stamina left: loose ' .. sLoose .. ', tight ' .. sTight)
end

-- Played well, tight is quicker but breaks a big fish's line; the middle lands it.
function T.tightDragBreaksTheLine()
  local mid, tMid = count(carp6, with(starter, 0.7), smart)
  local tight, tTight = count(carp12, with(starter, 0.95), smart)
  assert(mid.landed >= 18, 'drag 0.7 landed ' .. tostring(mid.landed) .. ' of 20 carp of 6 kg on the starter rod')
  assert((tight.snapped or 0) >= 14, 'drag 0.95 snapped ' .. tostring(tight.snapped) .. ' of 20')
  local loose, tLoose = count(carp12, with(carbon, 0.4), smart)
  local fast, tFast = count(carp12, with(carbon, 0.9), smart)
  h.eq(loose.landed, 20, 'the carbon rod at 0.4')
  h.eq(fast.landed, 20, 'the carbon rod at 0.9: strong enough')
  assert(tFast < 0.8 * tLoose, 'tight is quicker: ' .. tFast .. ' s vs ' .. tLoose .. ' s')
  assert(tMid > 0 and tTight >= 0)
end

-- Cranking holds the spool: through the runs the line goes, however loose the drag.
function T.crankingThroughARunSnapsAtAnyDrag()
  for _, d in ipairs({ fight.DRAG_MIN, 0.6, fight.DRAG_MAX }) do
    local res = count(carp5, with(starter, d), always, nil, 10)
    h.eq(res.snapped, 10, 'cranked through at drag ' .. d)
  end
end

function T.leverage()
  local f = fight.new(carp5, 20, h.rng(1))
  f.running, f.runSide = true, 1                       -- (swinging to the right)
  h.near(fight.leverage(f, 0), 0, 1e-9, 'pointed at it')
  h.near(fight.leverage(f, -50 * RAD), 1, 1e-9, 'held to the left, against it')
  h.near(fight.leverage(f, 50 * RAD), fight.ANGLE_FOLLOW, 1e-9, 'held to the right, after it')
  h.eq(fight.against(f, -50 * RAD), true, 'against')
  h.eq(fight.following(f, 50 * RAD), true, 'following')
  h.near(fight.leverage(f, 170 * RAD), 0, 1e-9, 'your back to it')
  f.running, f.runSide = false, 0                      -- (resting: either side)
  local mid = fight.leverage(f, 20 * RAD)
  assert(mid > 0.3 and mid < 0.6, 'part of it at 20 degrees: ' .. mid)
  h.near(fight.leverage(f, 60 * RAD), 1, 1e-9, 'resting, 60 degrees to the right')
  h.near(fight.leverage({ fish = { junk = true } }, 60 * RAD), 0, 1e-9, 'junk')
end

function T.sideStrainTiresItSooner()
  local plain, tPlain = count(carp12, with(carbon, 0.8), smart)
  local side, tSide = count(carp12, with(carbon, 0.8), smart, against)
  local follow, tFollow = count(carp12, with(carbon, 0.8), smart, function(f) return -against(f) end)
  h.eq(side.landed, 20, 'landed with side strain')
  assert(tSide < 0.92 * tPlain, 'side strain ' .. tSide .. ' s, straight ' .. tPlain .. ' s')
  assert(tFollow > tSide, 'following ' .. tFollow .. ' s, against ' .. tSide .. ' s')
  assert(plain.landed == 20 and follow.landed > 0)
end

-- Runs swing the fish off to the side, never past RUN_SWING_MAX; side strain swings it less.
function T.runsSwingToTheSide()
  local function widest(off)
    local rand = h.rng(9)
    local f = fight.new(carp12, 30, rand, with(carbon, 0.8))
    local most, travel = 0, 0
    for _ = 1, 30 * 20 do
      local before = f.side
      fight.step(f, DT, smart(f), rand, off and off(f))
      most = math.max(most, math.abs(f.side))
      travel = travel + math.abs(f.side - before)
      if f.result then break end
    end
    return most, travel
  end
  local most, travel = widest(nil)
  assert(most > 0.1, 'swung ' .. most .. ' rad')
  assert(most <= fight.RUN_SWING_MAX + 1e-9, 'kept within ' .. most)
  local _, travelSide = widest(against)
  assert(travelSide < travel, 'side strain: ' .. travelSide .. ' rad of swing, else ' .. travel)
  local f = fight.new(carp12, 30, h.rng(1))
  f.runSide, f.side = 1, 0.5
  fight.turnBack(f)
  h.eq(f.runSide, -1, 'turned back from the bank')
  assert(f.side < 0.5, 'and back a little')
  fight.turnBack(f)
  h.eq(f.runSide, -1, 'asked again on its way back: still that way')
end

function T.noRunsOnTheBank()
  local f = fight.new(carp12, 6, h.rng(3))
  f.aground = true
  for _ = 1, 60 * 6 do
    fight.step(f, 1 / 60, false, h.rng(3))
    assert(not f.running, 'it runs on land')
  end
  assert(f.dist <= 6, 'and takes no line: ' .. f.dist)
  -- (a small one, left lying there: it doesn't throw the hook)
  f = fight.new({ id = 'perch', kg = 0.2, power = 1, value = 1 }, 6, h.rng(3))
  f.aground = true
  for _ = 1, 60 * 20 do fight.step(f, 1 / 60, false, h.rng(3)) end
  h.eq(f.result, nil, 'still on')
end

return T
