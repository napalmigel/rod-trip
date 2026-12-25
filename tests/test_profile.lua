local profile = require('beamngFishing/profile')
local gear = require('beamngFishing/gear')
local h = require('helpers')
local T = {}

local function fish(id, kg, extra)
  local c = { id = id, name = id, kg = kg, value = 10, tier = 'common', time = 0 }
  for k, v in pairs(extra or {}) do c[k] = v end
  return c
end

function T.startsWithAStarterKit()
  local p = profile.new()
  h.eq(p.money, gear.START_MONEY, 'money')
  h.eq(profile.rod(p).id, 'starter', 'rod')
  h.eq(profile.bait(p).id, 'worm', 'bait')
  h.eq(profile.capacity(p), gear.COOLERS[1].cap, 'cooler')
end

function T.catchesGoToTheCoolerAndJournal()
  local p = profile.new()
  local r = profile.addCatch(p, fish('perch', 0.4))
  h.eq(r.new, true, 'new species')
  h.eq(r.best, false, 'the first is no personal best')
  h.eq(r.stored, true, 'stored')
  r = profile.addCatch(p, fish('perch', 0.9))
  h.eq(r.best, true, 'heavier')
  h.eq(r.new, false, 'seen before')
  r = profile.addCatch(p, fish('perch', 0.2, { gold = true }))
  h.eq(p.journal.perch.gold, true, 'golden noted')
  h.near(p.journal.perch.bestKg, 0.9, 1e-9, 'best weight')
  h.eq(p.totals.fish, 3, 'counted')
  h.eq(#p.cooler, 3, 'in the cooler')
end

function T.aFullCoolerReleases()
  local p = profile.new()
  for i = 1, profile.capacity(p) do profile.addCatch(p, fish('roach', i / 10)) end
  local r = profile.addCatch(p, fish('roach', 5))
  h.eq(r.stored, false, 'no room')
  h.eq(#p.cooler, profile.capacity(p), 'still full')
  h.eq(p.journal.roach.count, profile.capacity(p) + 1, 'but in the journal')
end

function T.selling()
  local p = profile.new()
  profile.addCatch(p, fish('roach', 0.2, { value = 3 }))
  profile.addCatch(p, fish('carp', 2, { value = 28, gold = true }))   -- (the bucket: 3 kg at most)
  profile.addCatch(p, fish('perch', 0.4, { value = 5 }))
  h.eq(profile.sell(p, 1), 3, 'one sold')
  h.eq(p.money, gear.START_MONEY + 3, 'paid')
  local total, n = profile.sellAll(p, true)
  h.eq(total, 5, 'all but the golden one')
  h.eq(n, 1, 'one more')
  h.eq(#p.cooler, 1, 'the golden one kept')
  h.eq(profile.sell(p, 5), nil, 'nothing there')
  h.eq(p.totals.earned, 8, 'earned')
end

function T.buying()
  local p = profile.new()
  local ok, why = profile.buy(p, 'rod', 'carbon')
  h.eq(ok, false, 'too dear')
  h.eq(why, 'Not enough money', 'why')
  p.money = 1000
  h.eq(profile.buy(p, 'rod', 'carbon'), true, 'bought')
  h.eq(p.rod, 'carbon', 'in hand')
  h.eq(p.money, 1000 - gear.rod('carbon').price, 'paid')
  h.eq(select(2, profile.buy(p, 'rod', 'carbon')), 'Already owned', 'twice')
  h.eq(select(2, profile.buy(p, 'cooler', 3)), 'Buy the smaller one first', 'skipping a cooler')
  h.eq(profile.buy(p, 'cooler', 2), true, 'the next cooler')
  h.eq(profile.capacity(p), gear.COOLERS[2].cap, 'bigger')
  h.eq(profile.buy(p, 'bait', 'shrimp'), true, 'shrimp')
  h.eq(p.baits.shrimp, gear.bait('shrimp').pack, 'a pack')
  h.eq(p.bait, 'shrimp', 'on the hook')
end

function T.baitRunsOut()
  local p = profile.new()
  p.baits.worm = 1
  h.eq(profile.useBait(p).id, 'worm', 'the last worm')
  h.eq(profile.bait(p).id, 'none', 'then a bare hook')
  p.money = 100
  profile.buy(p, 'bait', 'spinner')
  profile.useBait(p)
  h.eq(p.baits.spinner, 1, 'a lure is not used up by a bite')
  profile.useBait(p, true)
  h.eq(p.baits.spinner, 0, 'but goes with the line')
end

function T.normalizeRepairs()
  local p = profile.normalize({ money = '12.7', rods = {}, rod = 'nonsense', cooler = { 'x', { id = 'roach' } },
    coolerLevel = 99, totals = { fish = '3' } })
  h.eq(p.money, 12, 'money')
  h.eq(p.rod, 'starter', 'a rod that exists')
  h.eq(p.rods.starter, true, 'the starter kept')
  h.eq(#p.cooler, 1, 'bad entries dropped')
  h.eq(p.coolerLevel, #gear.COOLERS, 'clamped')
  h.eq(p.totals.fish, 3, 'totals')
  h.eq(profile.normalize(nil).money, gear.START_MONEY, 'from nothing')
end

function T.gearDroppedAndTaken()
  local p = profile.new()
  h.eq(select(2, profile.drop(p, 'rod', 'starter')), "Can't put down your last rod", 'the last rod')
  local worms = p.baits.worm
  local rec = profile.drop(p, 'bait', 'worm')
  h.eq(rec.count, worms, 'the whole stack')
  h.eq(p.baits.worm, 0, 'out of the bag')
  h.eq(profile.bait(p).id, 'none', 'a bare hook')
  h.eq(profile.take(p, rec.key), rec, 'picked up')
  h.eq(p.baits.worm, worms, 'back in the bag')
  h.eq(profile.take(p, rec.key), nil, 'only once')
  p.money = 1000
  local ok, bought = profile.buy(p, 'rod', 'carbon', true)
  h.eq(ok, true, 'bought on foot')
  h.eq(p.rods.carbon, nil, 'lying there, not in the bag')
  h.eq(select(2, profile.buy(p, 'rod', 'carbon', true)), 'Already owned', 'not twice')
  profile.take(p, bought.key)
  h.eq(p.rods.carbon, true, 'taken')
  h.eq(p.rod, 'starter', 'the rod in hand stays')
  local dropped = profile.drop(p, 'rod', 'starter')
  h.eq(p.rod, 'carbon', 'the other rod in hand')
  local _, pack = profile.buy(p, 'bait', 'shrimp', true)
  h.eq(pack.count, gear.bait('shrimp').pack, 'a pack')
  h.eq(p.baits.shrimp or 0, 0, 'not in the bag yet')
  p = profile.normalize(p)
  h.eq(p.rods.starter, true, 'what lay about is back after a load')
  h.eq(p.baits.shrimp, gear.bait('shrimp').pack, 'the pack too')
  h.eq(#p.dropped, 0, 'nothing lying about')
  h.eq(dropped.kind, 'rod', 'record')
end

function T.hotbarLaidOut()
  local p = profile.new()
  h.eq(p.hotbar[1].id, 'starter', 'what you start with: the rod ...')
  h.eq(p.hotbar[2].id, 'worm', '... the worms ...')
  h.eq(p.hotbar[3].id, 'none', '... and the bare hook last')
  h.eq(p.hotbar[4], false, 'nothing kept for what you don\'t have')
  p.rods.carbon = true                                  -- (bought)
  h.eq(profile.syncHotbar(p), true, 'something new')
  h.eq(p.hotbar[4].id, 'carbon', 'into the first empty slot')
  h.eq(profile.setSlot(p, 2, 'rod', 'carbon'), true, 'the carbon rod into slot 2')
  h.eq(p.hotbar[2].id, 'carbon', 'there')
  h.eq(p.hotbar[4].id, 'worm', 'its old slot takes what 2 had: a swap')
  h.eq(profile.slotOf(p, 'rod', 'carbon'), 2, 'found')
  h.eq(profile.setSlot(p, 2), true, 'taken off the bar')
  profile.syncHotbar(p)
  h.eq(p.hotbar[2], false, 'and it stays off while you have it')
  p.baits.worm = 0                                      -- (used up)
  profile.syncHotbar(p)
  h.eq(profile.slotOf(p, 'bait', 'worm'), nil, 'used up: its slot empty')
  p.baits.worm = 6                                      -- (dug some more)
  profile.syncHotbar(p)
  h.eq(profile.slotOf(p, 'bait', 'worm'), 4, 'back: the slot it had')
  h.eq(select(2, profile.setSlot(p, 9, 'rod', 'starter')), 'No such slot', 'only 8')
  h.eq(select(2, profile.setSlot(p, 1, 'rod', 'nonsense')), 'No such item', 'only real gear')
  h.eq(select(2, profile.setSlot(p, 1, 'rod', 'deepsea')), 'Not in the backpack', 'only what you have')
  p.hotbar[3] = { kind = 'rod', id = 'gone' }
  p.hotbar[8] = nil
  p = profile.normalize(p)
  h.eq(p.hotbar[3], false, 'what no longer exists: emptied')
  h.eq(p.hotbar[8], false, 'a hole filled')
  h.eq(#p.hotbar, 8, '8 slots')
  local old = profile.normalize({ money = 5, rods = { starter = true }, baits = { shrimp = 3 },
    hotbar = { { kind = 'rod', id = 'starter' }, { kind = 'rod', id = 'carbon' }, { kind = 'bait', id = 'worm' },
      false, false, false, { kind = 'bait', id = 'shrimp' }, { kind = 'bait', id = 'none' } } })
  h.eq(old.hotbar[2], false, 'an old layout\'s slot kept for a rod not owned: emptied')
  h.eq(old.hotbar[7].id, 'shrimp', 'what you have stays where you put it')
end

function T.freshnessSetsThePrice()
  local fresh = require('beamngFishing/freshness')
  local p = profile.new()
  profile.addCatch(p, fresh.start(fish('perch', 0.5)))
  profile.addCatch(p, fresh.start(fish('roach', 0.2)))
  profile.age(p, 1e6, 2)                 -- (a very long time in the cooler: dead, then spoiled)
  h.eq(fresh.grade(p.cooler[1]), 'Spoiled', 'long forgotten')
  local money = p.money
  h.eq(profile.sell(p, 1), 1, 'a spoiled fish fetches a tenth')
  p.cooler[1].fresh = 0.9
  local total = profile.sellAll(p)
  h.eq(total, 10, 'a fresh one its full price')
  h.eq(p.money, money + 11, 'paid')
end

return T
