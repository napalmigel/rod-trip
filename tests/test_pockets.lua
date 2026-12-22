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
  local ok, why = pockets.put(p, nil, fish('wels', 18), 5)
  h.eq(ok, false)
  h.eq(why, 'Too heavy: you carry 45 of 60 kg')
  assert(pockets.put(p, nil, fish('wels', 15), 5), 'up to the limit')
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
  profile.syncHotbar(p)
  h.eq(profile.slotOf(p, 'camp', 'lantern'), nil, 'not by itself')
  h.eq(profile.setSlot(p, 6, 'camp', 'lantern'), true)
  h.eq(profile.setSlot(p, 7, 'ice', 'ice'), true)
  p.camp.lantern = 0
  profile.syncHotbar(p)
  h.eq(p.hotbar[6], false, 'set down: out of its slot')
  h.eq(p.hotbar[7].kind, 'ice')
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
