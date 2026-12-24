-- pockets.lua and the hotbar: a fish or a container out of your hands into the backpack and back, its slot, a full bar,
-- how much you carry, camp gear and ice on the bar, the save.
require('stubs')
local h = require('helpers')
local profile = require('beamngFishing/profile')
local pockets = require('beamngFishing/pockets')
local T = {}

local function fish(id, kg)
  return { kind = 'fish', c = { id = id or 'perch', name = 'Perch', kg = kg or 0.6, len = 0.3, fresh = 1 } }
end

function T.inAndOut()
  local p = profile.new()                               -- (slots: the rod, the worms ..., the bare hook)
  local t = fish()
  local id, n = pockets.put(p, nil, t)
  h.eq(p.hotbar[n].id, id, 'on the first empty slot')
  h.eq(profile.syncHotbar(p), false, 'and it stays there')
  h.eq(#pockets.fish(p), 1)
  h.eq(pockets.take(p, id), t, 'the same fish')
  h.eq(p.hotbar[n], false, 'the slot is empty again')
  h.eq(pockets.take(p, id), nil)
  h.eq(pockets.put(p, 2, { kind = 'gear', rec = {} }), false, 'gear is the profile\'s own')
end

function T.aTakenSlotMovesOver()
  local p = profile.new()
  h.eq(p.hotbar[1].kind, 'rod')
  local id, n = pockets.put(p, 1, { kind = 'cooler' })
  h.eq(id, 'cooler')
  h.eq(n, 1)
  h.eq(profile.slotOf(p, 'rod', 'starter') ~= nil, true, 'the rod moved to another slot')
  h.eq(pockets.put(p, nil, { kind = 'cooler' }), false, 'one cooler only')
end

function T.aFullBarLosesNothing()
  local p = profile.new()
  for _ = 1, 12 do assert(pockets.put(p, nil, fish('roach'))) end
  h.eq(#pockets.fish(p), 12, 'more than the bar holds')
  local id, n = pockets.put(p, 3, fish('pike'))
  h.eq(n, 3, 'the slot asked for')
  h.eq(#pockets.fish(p), 13)
  h.eq(profile.setSlot(p, 3), true, 'the slot emptied')
  h.eq(pockets.get(p, id).t.c.id, 'pike', '... the fish is in the backpack still')
end

function T.soMuchYouCarry()
  local p = profile.new()
  assert(pockets.put(p, nil, fish('wels', 40)))
  assert(pockets.put(p, nil, fish('wels', 21), 5), 'over 60 kg goes, and slows you')
  local ok, why = pockets.put(p, nil, fish('wels', 70), 5)
  h.eq(ok, false)
  h.eq(why, 'Your back takes no more: 66 of 130 kg')
  assert(pockets.put(p, nil, fish('wels', 64), 5), 'up to the limit')
end

-- More weight, less pace: nothing at first, a kilo too many hardly.
function T.whatWeighsSlows()
  h.eq(pockets.pace(0), 1) h.eq(pockets.pace(60), 1)
  assert(pockets.pace(61) > 0.985, 'one kilo over')
  h.near(pockets.pace(130), 0.35, 1e-9) h.near(pockets.pace(400), 0.35, 1e-9)
  h.eq(pockets.arms(20), 1) h.near(pockets.arms(45), 0.8, 1e-9) h.near(pockets.arms(80), 0.45, 1e-9) h.near(pockets.arms(300), 0.28, 1e-9)
  h.eq(pockets.full(129.5, 0.5), nil) h.eq(pockets.full(130, 0.4), nil, 'a trifle always goes') h.eq(type(pockets.full(100, 31)), 'string')
end

function T.whatIsNowhereIsInTheBackpack()
  local p = profile.new()
  h.eq(pockets.gather(p, function() return true end), false, 'the cooler is out in the world')
  h.eq(pockets.gather(p, function() return false end), true)
  h.eq(pockets.get(p, 'cooler').t.kind, 'cooler')
  h.eq(pockets.get(p, 'keepnet'), nil, 'not yours')
  p.boxes.freezer.owned = true
  h.eq(pockets.gather(p, function() return false end), false, 'nobody carries a freezer on their back')
end

function T.campGearAndIce()
  local p = profile.new()
  p.camp = { lantern = 1 }
  p.ice = 2
  p.had.camp = nil
  profile.syncHotbar(p)
  h.eq(profile.slotOf(p, 'camp', 'lantern'), nil, 'a save from before: what was in the bag stays there')
  h.eq(profile.setSlot(p, 6, 'camp', 'lantern'), true)
  h.eq(profile.setSlot(p, 7, 'ice', 'ice'), true)
  p.camp.lantern = 0
  profile.syncHotbar(p)
  h.eq(p.hotbar[6], false, 'set down: out of its slot')
  h.eq(p.hotbar[7].kind, 'ice')
  p.camp.lantern, p.camp.jack = 1, 1
  profile.syncHotbar(p)
  h.eq(p.hotbar[6].id, 'lantern', 'taken again: the slot it had') h.eq(p.hotbar[4].id, 'jack', 'something new: the first empty one')
  -- in your hands, its slot is kept
  p.camp.jack = 0
  profile.keepSlot(4)
  p.camp.chair = 1
  profile.syncHotbar(p)
  h.eq(p.hotbar[4], false) h.eq(p.hotbar[5].id, 'chair')
  profile.keepSlot(nil)
  p = profile.normalize(p)
  h.eq(p.places['camp:jack'], 4, 'remembered')
  p.places.nonsense, p.places['camp:rest'] = 'x', 12
  p = profile.normalize(p)
  h.eq(p.places.nonsense, nil) h.eq(p.places['camp:rest'], nil)
end

function T.savedAndSpoiling()
  local p = profile.new()
  local id = pockets.put(p, 5, fish())
  pockets.put(p, 6, { kind = 'cooler' })
  p.pack[#p.pack + 1] = { id = 'cooler', t = { kind = 'cooler' } }
  p.pack[#p.pack + 1] = { id = 'freezer', t = { kind = 'freezer' } }
  p = profile.normalize(p)
  h.eq(#p.pack, 2, 'one cooler only, and no freezer you never bought')
  h.eq(p.hotbar[5].id, id)
  h.eq(p.hotbar[6].id, 'cooler')
  local c = pockets.get(p, id).t.c
  local before = c.fresh
  h.eq(pockets.age(p, 7200, 25), true)
  assert(c.fresh < before, 'it spoils in your backpack too')
end

return T
