-- camp.lua: buying camp gear and setting it down, its records coming back to the bag, the rod in its rest (the
-- strike window, the bell, the frame it's posed from), the lantern's light.
require('stubs')
local camp = require('beamngFishing/camp')
local profile = require('beamngFishing/profile')
local gear = require('beamngFishing/gear')
local h = require('helpers')
local T = {}

function T.gearListed()
  for _, id in ipairs({ 'rest', 'lantern', 'trap', 'chair', 'fire', 'wood', 'tent' }) do
    local g = camp.gear(id)
    assert(g and g.price > 0 and g.name and g.desc, id .. ' is for sale')
  end
  h.eq(camp.gear('sauna'), nil, 'nothing else')
end

function T.buyIntoTheBagOrAtYourFeet()
  local p = profile.new()
  p.money = 100
  local ok, rec = camp.buy(p, 'rest', false)
  h.eq(ok, true, 'bought')
  h.eq(rec, nil, 'into the bag')
  h.eq(camp.count(p, 'rest'), 1, 'one in the bag')
  h.eq(p.money, 100 - camp.gear('rest').price, 'paid')
  ok, rec = camp.buy(p, 'lantern', true)
  h.eq(ok, true, 'bought on foot')
  h.eq(rec.kind, 'camp', 'a record to set down')
  h.eq(rec.id, 'lantern', 'the lantern')
  h.eq(camp.count(p, 'lantern'), 0, 'not in the bag')
  h.eq(camp.lying(p, 'lantern'), 1, 'lying in the world')
  local why
  ok, why = camp.buy(p, 'trap', false)
  h.eq(ok, true, 'a trap too')
  p.money = 1
  ok, why = camp.buy(p, 'lantern', false)
  h.eq(ok, false, 'too dear')
  h.eq(why, 'Not enough money', 'why')
  ok, why = camp.buy(p, 'tent', false)
  h.eq(ok, false, 'no such thing')
end

function T.setDownAndTakeBack()
  local p = profile.new()
  p.camp = { rest = 1 }
  local rec = camp.setDown(p, 'rest')
  assert(rec, 'set down')
  h.eq(camp.count(p, 'rest'), 0, 'out of the bag')
  local none, why = camp.setDown(p, 'rest')
  h.eq(none, nil, 'none left')
  h.eq(why, 'None in the backpack', 'why')
  local back = profile.take(p, rec.key)
  h.eq(back, rec, 'taken')
  h.eq(camp.count(p, 'rest'), 1, 'back in the bag')
  h.eq(camp.lying(p, 'rest'), 0, 'nothing lying about')
end

function T.levelEndBringsItBackWithItsMinnows()
  local p = profile.new()
  p.camp = { trap = 1, lantern = 1 }
  local trap = camp.setDown(p, 'trap')
  trap.minnows = 4
  camp.setDown(p, 'lantern').lit = true
  profile.returnDropped(p)
  h.eq(camp.count(p, 'trap'), 1, 'the trap back')
  h.eq(camp.count(p, 'lantern'), 1, 'the lantern back')
  h.eq(p.baits.minnow, 4, 'its minnows with it')
  -- (an old save: a damaged camp table)
  local q = profile.normalize({ money = 5, camp = { rest = 'x', lantern = -2, sauna = 3 } })
  camp.normalize(q)
  h.eq(q.camp.rest, 0, 'junk is none')
  h.eq(q.camp.lantern, 0, 'never below none')
  h.eq(q.camp.sauna, nil, 'unknown gear dropped')
end

function T.minnowIsABaitForPredators()
  local b = gear.bait('minnow')
  assert(b, 'a bait')
  h.eq(b.pack, 0, 'not sold')
  for _, id in ipairs({ 'pike', 'zander', 'perch', 'bass' }) do
    assert(gear.baitFactor(b, id) > 2, id .. ' loves it')
  end
  assert(gear.baitFactor(b, 'carp') < 1, 'carp do not')
  local p = profile.new()
  local ok = profile.buy(p, 'bait', 'minnow')
  h.eq(ok, false, 'not for sale')
end

function T.restWindowAndBell()
  h.near(camp.strikeWindow(1.25, false), 1.25, 1e-9, 'in hand')
  h.near(camp.strikeWindow(1.25, true), 1.25 * camp.REST_WINDOW_X, 1e-9, 'in a rest: longer')
  assert(camp.REST_WINDOW_X > 1, 'longer')
  h.near(camp.bellVolume(0), 1, 1e-9, 'close by: full')
  h.near(camp.bellVolume(camp.BELL_FAR_M * 3), camp.BELL_MIN, 1e-9, 'far: quiet, still heard')
  assert(camp.bellVolume(10) < 1 and camp.bellVolume(10) > camp.bellVolume(30), 'quieter farther away')
end

function T.restFramePointsAtTheFloat()
  local top, up = vec3(1, 2, 1), vec3(0, 0, 1)
  local cam, fork = camp.restFrame(top, up, vec3(3, 4, -0.9), vec3(0, 1, 0))
  h.near(fork.z, 1 - camp.FORK_DROP, 1e-9, 'in the fork, under the top')
  h.near(cam.fwd:length(), 1, 1e-9, 'unit')
  h.near(cam.fwd.z, 0, 1e-9, 'level')
  h.near(cam.fwd.x, 0.6, 1e-9, 'toward the float')
  h.near(cam.fwd:dot(cam.up), 0, 1e-9, 'square')
  h.near(cam.right:dot(cam.fwd), 0, 1e-9, 'square')
  cam = camp.restFrame(top, up, nil, vec3(-2, 0, 0.3))
  h.near(cam.fwd.x, -1, 1e-9, 'the line in: the stick\'s own way')
end

function T.lanternLight()
  h.eq(camp.lanternLight(0), 1, 'at it')
  h.eq(camp.lanternLight(camp.LANTERN_FULL_M), 1, 'all round it')
  h.eq(camp.lanternLight(camp.LANTERN_RADIUS_M), 0, 'its reach')
  h.eq(camp.lanternLight(50), 0, 'far')
  local a, b = camp.lanternLight(4), camp.lanternLight(7)
  assert(a > b and b > 0 and a < 1, 'falls off')
  for t = 0, 10, 0.07 do
    local f = camp.flicker(t)
    assert(f >= 1 - camp.FLICKER - 1e-9 and f <= 1 + 1e-9, 'flicker within its share')
  end
end

return T
