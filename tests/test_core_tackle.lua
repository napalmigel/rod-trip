-- core.lua end to end against the stubs, the tackle: a lure worked in (its bite clock, stop-and-go, no float), the
-- drag on the wheel with a fish on (kept per rod), the rod's angle against a run, a bottom rig (no float in the water).
local stubs = require('stubs')
local h = require('helpers')

-- a lake from y = 10 to 50 in front of the player, 3 m deep; dry land before it
stubs.waterBlock('pond', vec3(0, 30, 0), vec3(40, 40, 20))
stubs.groundAt = function(_, y) return (y >= 10 and y <= 50) and -3 or 0.2 end

local core = require('beamngFishing/core')
core.onExtensionLoaded()
math.randomseed(5)                                      -- (the mod seeds from the clock: the same fights every run)
local T = {}
local RAD = math.pi / 180

local function frame(dt)
  core.onUpdate(dt, stubs.paused and 0 or dt)
  core.onPreRender(dt)
end

local function run(seconds, each)
  local dt = 1 / 30
  for _ = 1, math.floor(seconds / dt + 0.5) do
    if each and each() then return true end
    frame(dt)
  end
  return false
end

local function phase() return (core.state()).phase end
-- (the hotbar slot an item is in now, or nil)
local function slotOf(kind, id)
  for i, s in ipairs(core.hotbar()) do if s.kind == kind and s.id == id then return i end end
end
local function prof() return select(3, core.state()) end
local function hud() return stubs.ui.BeamNGFishingHud end
local function noDrawErrors()
  h.eq((core.state()).drawErrors, nil, 'draw errors')
  h.eq(stubs.degenerate, 0, 'models placed with forward along up')
end

-- the camera turned a (rad) to the left of +Y (negative: to the right)
local function look(a)
  local c, s = math.cos(a), math.sin(a)
  local function turn(_, v) return vec3(v.x * c - v.y * s, v.x * s + v.y * c, v.z) end
  stubs.camQuat = setmetatable({}, { __mul = turn })
end

local function castWith(holdS)
  core.actionDown()
  run(holdS)
  core.actionUp()
  h.eq(phase(), 'flying', 'after letting go')
  run(2.5, function() return phase() ~= 'flying' end)
  h.eq(phase(), 'waiting', 'in the water')
end

function T.a_aLureIsWorkedIn()
  core.toggleRod()
  local p = prof()
  p.baits.spinner = 1
  core.slot(slotOf('bait', 'spinner'))                  -- the spinner (new in the bag: the first empty slot)
  h.eq(p.bait, 'spinner', 'the lure on')
  run(0.3)
  h.eq(stubs.visible('lure'), 1, 'the lure hangs under the tip')
  h.eq(stubs.visible('bobber'), 0, 'no float with a lure')
  h.eq(hud().tackle, 'lure', 'the HUD knows')
  castWith(0.6)
  local st = core.state()
  h.eq(st.nibbles, 0, 'a predator does not nibble a lure')
  run(0.1)
  h.eq(stubs.visible('lure'), 1, 'the lure in the water')
  h.eq(stubs.visible('bobber'), 0, 'and no float')
  -- the bite clock: fast while it is wound, faster just after it stops, slow lying still
  st.wait = 100
  core.actionDown()
  run(1)
  h.near(100 - st.wait, 2.6, 0.15, 'a second wound in')
  h.eq(hud().retrieving, true, 'the HUD: being worked')
  core.actionUp()
  local w = st.wait
  run(0.5)
  h.near(w - st.wait, 0.5 * 2.6 * 1.4, 0.15, 'just stopped: stop-and-go')
  assert(hud().stopGo > 0, 'the HUD: the stop-and-go moment')
  run(0.5)
  w = st.wait
  run(1)
  h.near(w - st.wait, 0.6, 0.1, 'lying still')
  h.eq(hud().stopGo, 0, 'the moment passed')
  core.actionDown()                                     -- a click is no pull: no stop-and-go after it
  run(0.07)
  core.actionUp()
  w = st.wait
  run(0.5)
  h.near(w - st.wait, 0.5 * 0.6, 0.05, 'a click: still lying still')
  noDrawErrors()
end

function T.b_aMissedStrikeKeepsTheLure()
  local st = core.state()
  core.actionUp()
  st.wait = 0
  run(0.1)
  h.eq(phase(), 'bite', 'a strike')
  run(2)                                                -- not clicked
  h.eq(phase(), 'waiting', 'missed')
  h.eq(prof().baits.spinner, 1, 'the lure still on')
  assert(tostring(st.banner):find('lure'), 'said so: ' .. tostring(st.banner))
end

function T.c_aStrikeMidRetrieveHooksAtOnce()
  local st = core.state()
  st.wait = 100
  core.actionDown()
  run(0.2)
  st.wait = 0
  run(0.1)
  h.eq(phase(), 'hooked', 'struck mid-retrieve: hooked')
  h.eq(st.reeling, true, 'and reeling')
  run(0.2)
  h.eq(stubs.visible('bobber'), 0, 'no float on the line')
  h.eq(stubs.visible('fish_'), 1, 'the fish')
  noDrawErrors()
end

function T.d_theWheelSetsTheDrag()
  local st, p = core.state(), prof()
  core.actionUp()
  local f = st.fight
  h.near(f.drag, 0.8, 1e-9, 'the default drag')
  h.eq(hud().wheel, 'drag', 'the HUD: the wheel sets the drag now')
  core.wheel(1)
  h.near(f.drag, 0.85, 1e-9, 'a notch tighter')
  h.near(p.drag.starter, 0.85, 1e-9, 'kept on the rod')
  assert(tostring(st.banner):find('Drag 85'), 'said: ' .. tostring(st.banner))
  run(1)
  h.eq(st.banner ~= nil, true, 'the banner stays a while, late in the fight too')
  for _ = 1, 20 do
    core.wheel(-1)
    run(0.15)
    if st.phase ~= 'hooked' then break end
  end
  h.eq(phase(), 'hooked', 'still on')
  h.near(f.drag, 0.35, 1e-9, 'as loose as it goes')
  h.eq(p.bait, 'spinner', 'no bait change with a fish on')
  local s = hud()
  h.near(s.drag, 0.35, 1e-9, 'the HUD: the drag')
  h.near(s.dragSetting, 0, 1e-9, 'the HUD: its setting')
  h.eq(s.dragTight, false, 'not tight')
  core.toggleRod()                                      -- (away: the fish is lost, the profile saved)
  h.eq(phase(), 'off', 'rod away')
  h.near(stubs.files['/settings/beamngFishing/profile.json'].drag.starter, 0.35, 1e-9, 'saved')
  core.requestProfile()
  h.near(stubs.ui.BeamNGFishingProfile.rods[1].drag, 0.35, 1e-9, 'the tackle box shows it')
end

function T.e_theRodsAngleAgainstARun()
  local p = prof()
  p.baits.worm = 10
  core.toggleRod()
  core.slot(slotOf('bait', 'worm'))                     -- worms, under a float
  castWith(0.6)
  local st = core.state()
  st.wait, st.nibbles = 0, 0
  core.actionDown()
  run(0.1)
  h.eq(phase(), 'hooked', 'a fish on')
  core.actionUp()
  h.near(st.fight.drag, 0.35, 1e-9, 'the drag as left on this rod')
  local f = st.fight
  -- (whatever took it: a perch for this, not a boot)
  st.fish = { id = 'perch', name = 'Perch', kg = 0.6, len = 0.35, power = 1, value = 6, tier = 'common' }
  f.fish = st.fish
  f.drag = 0.8
  f.running, f.runSide, f.phaseLeft, f.phaseT = true, -1, 30, 1   -- (a long run to the left, a fish that won't tire)
  f.stamina, f.staminaMax, f.side = 1000, 1000, 0
  look(-50 * RAD)                                       -- the rod held off to the right
  run(1.5)
  local s = hud()
  h.eq(phase(), 'hooked', 'still on')
  h.eq(s.against, true, 'against the run')
  assert(s.angle > 0.8, 'leverage ' .. s.angle)
  assert(s.fishBearing < -40, 'the fish to the left of the view: ' .. s.fishBearing)
  h.eq(s.runSide, -1, 'swinging left')
  assert(f.side < 0, 'it swung left: ' .. f.side)
  look(50 * RAD)                                        -- the rod to the left: after it
  run(1.5)
  s = hud()
  h.eq(s.following, true, 'following it')
  assert(s.angle < 0.2, 'no leverage: ' .. s.angle)
  look(0)
  f.running = false
  run(1.5)
  assert(hud().angle < 0.3, 'pointed at it: ' .. hud().angle)
  -- swung out over the bank (the pond ends at x = -20): it turns back
  f.running, f.runSide, f.phaseLeft, f.dist, f.side = true, -1, 30, 35, -0.7
  run(0.4)
  h.eq(f.runSide, 1, 'turned back from the bank')
  noDrawErrors()
  core.toggleRod()
end

function T.f_aBottomRig()
  local p = prof()
  p.baits.sinker = 6
  core.toggleRod()
  core.uiSelectBait('sinker')
  h.eq(p.bait, 'sinker', 'the bottom rig on')
  run(0.3)
  h.eq(stubs.visible('sinker'), 1, 'the lead hangs under the tip')
  h.eq(stubs.visible('bobber'), 0, 'no float')
  castWith(0.6)
  run(0.1)
  h.eq(stubs.visible('sinker'), 0, 'on the bottom: out of sight')
  h.eq(stubs.visible('bobber'), 0, 'and no float')
  h.eq(hud().tackle, 'sinker', 'the HUD knows')
  local st = core.state()
  st.wait, st.nibbles = 0, 1
  run(0.1)
  h.eq(phase(), 'nibble', 'a knock on the tip')
  run(1.5, function() return phase() == 'bite' end)
  if phase() ~= 'bite' then st.wait, st.nibbles = 0, 0 run(0.1) end
  h.eq(phase(), 'bite', 'the bite')
  core.actionDown()
  h.eq(phase(), 'hooked', 'struck')
  h.eq(p.baits.sinker, 5, 'a bait used')
  run(0.3)
  h.eq(stubs.visible('bobber'), 0, 'no float on the line')
  core.actionUp()
  noDrawErrors()
  core.requestProfile()
  local rig
  for _, b in ipairs(stubs.ui.BeamNGFishingProfile.baits) do if b.id == 'sinker' then rig = b.rig end end
  h.eq(rig, 'sinker', 'the shop says how it fishes')
  core.toggleRod()
end

return T
