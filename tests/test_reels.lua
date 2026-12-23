-- The reels: what each holds and does (gear.lua), a fish heavier than the tackle (fight.lua), a reel put on another rod
-- (profile.lua), and where it all sits in the hands (rig.lua with the measures tools/assets/reels.py wrote).
require('stubs')
local fight = require('beamngFishing/fight')
local gear = require('beamngFishing/gear')
local profile = require('beamngFishing/profile')
local places = require('beamngFishing/places')
local stow = require('beamngFishing/stow')
local rig = require('beamngFishing/rig')
local h = require('helpers')
local T = {}

local DT = 1 / 30

-- An ordinary player: the drag never touched, 0.35 to 0.9 s late to each run and rest, the rod straight at the fish.
local function play(kg, gt, seed)
  local rand, me = h.rng(seed), h.rng(seed + 5000)
  local f = fight.new({ id = 'x', kg = kg, power = fight.TYPICAL_POWER }, 22, rand,
    { strength = gt.strength, reelSpeed = gt.speed, lineMax = gt.line, stick = gt.stick, give = gt.give })
  local seen, since, late = true, 0, 0.6
  for _ = 1, 30 * 1500 do
    if f.running ~= seen then
      since = since + DT
      if since > late then seen, since, late = f.running, 0, 0.35 + 0.55 * me() end
    else since = 0 end
    local r = fight.step(f, DT, not seen and f.tension < 0.9, rand, 0.1)
    if r then return r, f.t end
  end
  return 'timeout', f.t
end

local function landed(kg, gt, n)
  local c, t = 0, 0
  for seed = 1, n do
    local r, s = play(kg, gt, seed * 7)
    if r == 'landed' then c, t = c + 1, t + s end
  end
  return c / n, t / math.max(1, c)
end

function T.everyRodHasItsReel()
  local last = 0
  for i, r in ipairs(gear.RODS) do
    local reel = gear.reel(r.comes)
    assert(reel, r.id .. ' comes with a reel')
    h.eq(gear.setup(r, reel).weak, nil, r.id .. ': the two are a match')
    assert(rig.RODS[r.id], r.id .. ' is built')
    assert(r.strength > last, 'each stronger than the one before')
    h.eq(gear.holdsKg(r.strength), ({ 3, 8, 15, 30, 80 })[i], r.id .. ' holds')
    last = r.strength
  end
  for _, r in ipairs(gear.REELS) do h.eq(rig.REELS[r.id].kind, r.kind, r.id .. ' is built as it is sold') end
end

-- What's written on it is true: at that weight an ordinary fight; far over it, the line's all out.
function T.whatItSaysItHolds()
  for _, r in ipairs(gear.RODS) do
    local gt = gear.setup(r, gear.reel(r.comes))
    local kg = gear.holdsKg(gt.strength)
    local at, t = landed(kg, gt, 40)
    assert(at >= 0.95, string.format('%s lands %d %% at %g kg', r.id, at * 100, kg))
    assert(t < 60, string.format('%s: %d s at %g kg', r.id, t, kg))
    local twice, t2 = landed(kg * 2, gt, 40)
    assert(twice >= 0.6 and t2 > 1.5 * t, string.format('%s: twice that %d %%, %d s', r.id, twice * 100, t2))
    local far = landed(kg * 7, gt, 20)
    assert(far <= 0.1, string.format('%s lands %d %% at %g kg', r.id, far * 100, kg * 7))
  end
end

function T.theWeakerOfTheTwoAndTheLine()
  local starter, penny, ox, titan = gear.rod('starter'), gear.reel('penny'), gear.reel('ox'), gear.reel('titan')
  local s = gear.setup(starter, titan)
  h.eq(s.strength, starter.strength, 'a big reel makes no stronger rod')
  h.eq(s.weak, 'rod')
  h.eq(gear.setup(gear.rod('titan'), penny).weak, 'reel')
  -- ... but its line gives you time
  local short, long = landed(10, gear.setup(starter, penny), 40), landed(10, gear.setup(starter, ox), 40)
  assert(long > short + 0.4, string.format('a 10 kg fish on the starter: 50 m %d %%, 220 m %d %%', short * 100, long * 100))
end

function T.howWellItHolds()
  local kg = fight.holds(1)
  h.near(fight.hold({ kg = kg, power = fight.TYPICAL_POWER }, 1), 1, 1e-9, 'up to that: held')
  h.near(fight.hold({ kg = kg * 2, power = fight.TYPICAL_POWER }, 1), 0.5, 1e-9, 'twice: half as well')
  assert(fight.hold({ kg = kg, power = 1.8 }, 1) < 0.8, 'a hard puller counts as heavier')
  h.eq(fight.hold({ kg = 90, junk = true }, 1), 1, 'a tyre is a dead weight')
end

-- A smooth reel can be set tight: its spool gives before the line does.
function T.aSmoothDrag()
  h.eq(fight.dragTight(0.85, gear.reel('penny').stick), true, 'the tin one jerks')
  h.eq(fight.dragTight(0.85, gear.reel('titan').stick), false, 'the big one slips')
end

function T.aReelOnAnotherRod()
  local p = profile.new()
  h.eq(profile.reelOn(p), 'penny', 'as it came')
  h.eq(select(2, profile.mountReel(p, 'swift')), 'That reel is not in your bag')
  p.money = 1000
  h.eq(profile.buy(p, 'reel', 'swift'), true)
  h.eq(p.money, 1000 - gear.reel('swift').price)
  h.eq(profile.buy(p, 'reel', 'penny'), false, 'the tin one is not sold')
  h.eq(profile.mountReel(p, 'swift'), true)
  h.eq(profile.reelOn(p), 'swift')
  h.eq(p.reels.penny, 1, 'the old one in the bag')
  h.eq(p.reels.swift, nil)
  h.eq(profile.setup(p).line, 90)
  h.eq(select(2, profile.mountReel(p, 'penny', 'carbon')), 'That rod is not in your bag')
  profile.buy(p, 'rod', 'carbon')
  h.eq(profile.reelOn(p, 'carbon'), 'swift', 'a rod comes with its own')
  p.reels.swift = 1
  h.eq(select(2, profile.mountReel(p, 'swift')), 'It has one like it already')
  -- set down, with the reel that's on it
  profile.mountReel(p, 'penny', 'carbon')
  local rec = profile.drop(p, 'rod', 'carbon')
  h.eq(rec.reel, 'penny')
  h.eq(stow.icon({ kind = 'gear', rec = rec }), 'rod_carbon_penny')
  profile.take(p, rec.key)
  h.eq(profile.reelOn(p, 'carbon'), 'penny', 'still on it')
  local r2 = profile.drop(p, 'reel', 'swift')
  h.eq(p.reels.swift, 1, 'one of two')
  h.eq(profile.take(p, r2.key).id, 'swift')
  h.eq(p.reels.swift, 2)
end

function T.oldSaves()
  local p = profile.normalize({ money = 5, rods = { starter = true, deepsea = true }, rod = 'deepsea' })
  h.eq(profile.reelOn(p), 'brass', 'the reel it comes with now')
  assert(profile.setup(p).strength >= 2.1 and profile.setup(p).line >= 150 and profile.setup(p).speed >= 2.5, 'no worse than it was')
  p = profile.normalize({ reels = { swift = '2', nosuch = 1, ox = 0 }, mounted = { starter = 'ox', carbon = 'nosuch', nosuch = 'ox' } })
  h.eq(p.reels.swift, 2) h.eq(p.reels.nosuch, nil) h.eq(p.reels.ox, nil)
  h.eq(p.mounted.starter, 'ox') h.eq(p.mounted.carbon, nil) h.eq(p.mounted.nosuch, nil)
end

function T.packedWithItsReel()
  local look = places.look({ kind = 'gear', rec = { kind = 'rod', id = 'starter', reel = 'titan' } })
  h.eq(look.shape, 'stow_rod_starter')
  h.eq(look.also, 'stow_reel_titan')
  local bare = require('beamngFishing/props').rod_starter
  assert(look.box[3] < bare[3], 'as big as the two of them')
  h.eq(places.look({ kind = 'gear', rec = { kind = 'reel', id = 'ox' } }).shape, 'stow_reel_ox')
end

------------------------------------------------------------------------------------------
-- in the hands

local cam = { pos = vec3(0, 0, 1.6), fwd = vec3(0, 1, 0), up = vec3(0, 0, 1), right = vec3(1, 0, 0) }

function T.everyHandleTurnsOnItsShaft()
  for id, g in pairs(rig.REELS) do
    local function pose(a) return rig.pose(cam, { pitch = 0, roll = rig.ROLL, reel = id, crank = a }) end
    local a, b, c = pose(0.4), pose(0.4 + math.pi), pose(0.7)
    h.near((a.crank.pos - c.crank.pos):length(), 0, 1e-9, id .. ': the axle stays')
    h.near((a.knob - a.crank.pos):length(), math.sqrt(g.arm ^ 2 + g.knob ^ 2), 1e-9, id .. ': the knob goes round it')
    -- square across the rod, out to your left
    h.near((a.knob + b.knob):dot(a.right) / 2 - a.crank.pos:dot(a.right), -g.knob, 1e-9, id .. ': out along the axle')
    h.near(a.right:dot(a.base.fwd), 0, 1e-9, id .. ': square across')
    assert(a.knob.x < a.spool.pos.x - 0.03, id .. ': on the left')
    -- winding: forward over the top
    local top, on = pose(g.kind == 'drum' and 0 or math.pi), pose((g.kind == 'drum' and 0 or math.pi) + 0.3)
    local up = top.grip.up
    assert((top.knob - top.crank.pos):dot(up) > 0.04, id .. ': the knob on top')
    assert((on.knob - top.knob):dot(top.base.fwd) > 0.01, id .. ': goes forward')
    -- the model's knob is where the hand is
    local m = on.base.fwd:cross(on.crank.up):normalized()
    h.near(math.abs((on.knob - on.crank.pos):dot(on.crank.up) + g.arm), 0, 1e-9, id .. ": the hand on the model's knob")
    h.near(math.abs(m:dot(on.right)), 1, 1e-6, id .. ': one axle for the two')
  end
end

function T.spinningReelsUnderDrumsOnTop()
  for id, g in pairs(rig.REELS) do
    local f, tip = rig.pose(cam, { pitch = 0.3, roll = rig.ROLL, reel = id, model = 'deepsea' })
    local over = (f.spool.pos - f.base.pos):dot(f.grip.up)
    local p = rig.linePoints(f, tip, 'deepsea')
    local guide = (p[2] - f.seg[3].pos):dot(f.grip.up)
    if g.kind == 'drum' then
      assert(over > 0.04, id .. ' on top')
      assert(guide > 0, id .. ': the guides on top too')
      h.eq(f.rotor, nil, id .. ' has no rotor')
      assert((f.base.pos - f.grip.pos):dot(f.base.fwd) > 0.05, id .. ': the hand behind it')
      -- winding brings the line back over the top of the drum
      local g2 = rig.pose(cam, { pitch = 0.3, roll = rig.ROLL, reel = id, model = 'deepsea', crank = 0.1 })
      local before, after = f.spool.up * -1, g2.spool.up * -1
      assert((after - before):dot(f.base.fwd) < 0, id .. ': the top of the drum comes back')
    else
      assert(over < -0.04, id .. ' under the rod')
      assert(guide < 0, id .. ': the guides under it')
      h.near((f.base.pos - f.grip.pos):length(), 0, 1e-9, id .. ': the hand at the seat')
    end
    local on = rig.hands(cam, f, 1)
    h.near((on.left.pos - f.knob):length(), 0, 1e-9, id .. ': the left hand on the knob')
    h.near((on.right.pos - rig.pose(cam, { pitch = 0.3, roll = rig.ROLL, reel = 'penny' }).grip.pos):length(), g.kind == 'drum' and rig.DRUM.down or 0,
      1e-9, id .. ': the right hand stays')
  end
end

return T
