-- The containers (containers.lua) and how the profile keeps them: coolers by weight, ice, the chest freezer, the
-- keepnet and the livewell, and the move from the old fish-counting cooler.
local containers = require('beamngFishing/containers')
local profile = require('beamngFishing/profile')
local gear = require('beamngFishing/gear')
local fresh = require('beamngFishing/freshness')
local h = require('helpers')
local T = {}

local function fish(id, kg, extra)
  local c = { id = id, name = id, kg = kg, value = 10, tier = 'common', time = 0 }
  for k, v in pairs(extra or {}) do c[k] = v end
  return c
end

local function dead(id, kg) return fresh.normalize(fish(id, kg, { alive = 0, fresh = 1 })) end

function T.coolersHoldKilosAndFishUpToASize()
  local bucket = containers.spec('cooler', 1)
  h.eq(bucket.cap, 10, 'the bucket: 10 kg')
  h.eq(containers.spec('cooler', 2).cap, 25, 'the cool box: 25 kg')
  h.eq(containers.spec('cooler', 3).maxFish, 20, 'the big cooler: fish up to 20 kg')
  h.eq(#gear.COOLERS, 3, 'the freezer is no cooler level any more')
  local items = {}
  h.eq(select(2, containers.fits(bucket, items, nil, fish('carp', 4))), 'big', 'a 4 kg carp: carried loose')
  for _ = 1, 3 do
    h.eq(containers.fits(bucket, items, nil, fish('bream', 2.9)), true, 'a 2.9 kg bream fits')
    items[#items + 1] = fish('bream', 2.9)
  end
  h.near(containers.load(items), 8.7, 1e-9, 'kg in it')
  h.eq(select(2, containers.fits(bucket, items, nil, fish('bream', 2))), 'full', 'no room for 2 kg more')
  h.eq(containers.fits(bucket, items, nil, fish('roach', 1.3)), true, 'just room for 1.3 kg')
end

function T.theProfileStoresByWeight()
  local p = profile.new()
  h.eq(select(2, profile.storeCatch(p, fish('pike', 5))), 'big', 'a 5 kg pike is too big for the bucket')
  h.eq(profile.storeCatch(p, fish('pike', 5), 'cooler', true), true, 'unless forced (no physical fish)')
  h.eq(profile.coolerFull(p), false, '5 of 10 kg')
  h.eq(select(2, profile.storeCatch(p, fish('roach', 1), 'keepnet')), 'none', 'no keepnet yet')
  h.near(profile.boxMass(p, 'cooler'), gear.COOLERS[1].mass + 5, 1e-9, 'heavier by its catch')
end

function T.iceKeepsACoolerCold()
  local box = containers.spec('cooler', 2)
  local state, items = containers.normalize({}), { dead('perch', 0.5) }
  h.eq(select(2, containers.addIce(containers.spec('cooler', 1), {}, {}, gear.ICE.kg)), 'noice', 'the bucket: no ice')
  h.eq(containers.addIce(box, items, state, gear.ICE.kg), true, 'ice in the cool box')
  containers.age(box, state, items, 4 * 3600, 20)
  h.near(state.temp, box.temp, 0.05, 'four hours on: as cold as its ice keeps it')
  h.near(state.ice, gear.ICE.kg / 2, 1e-6, 'half the ice melted at 20 degrees')
  local hours = containers.iceLeft(state, 20) / 3600
  h.near(hours, containers.ICE_HOURS / 2, 1e-6, 'the rest lasts as long again')
  h.near(containers.iceLeft(state, 30) / 3600, containers.ICE_HOURS / 2 * 20 / 30, 1e-6, 'faster when hotter')
  h.eq(containers.iceLeft(state, -5), math.huge, 'no melting in the frost')
  containers.age(box, state, items, 4 * 3600 + 1, 20)
  h.eq(state.ice, 0, 'gone after eight hours')
  containers.age(box, state, items, box.warmS, 20)
  h.near(state.temp, 20 - (20 - box.temp) * math.exp(-1), 0.1, 'then it warms toward the air')
  containers.age(box, state, items, 20 * box.warmS, 20)
  h.near(state.temp, 20, 0.01, 'and in the end is as warm as the air')
end

function T.inTheFrostIceDoesNotWarmIt()
  local box = containers.spec('cooler', 2)
  local state = containers.normalize({ ice = gear.ICE.kg, temp = 0 })
  containers.age(box, state, {}, 3600, -5)
  h.near(state.temp, -5, 0.05, 'as cold as the air')
  h.eq(state.ice, gear.ICE.kg, 'and its ice keeps')
end

function T.coldOnIceSpoilsSlower()
  local box = containers.spec('cooler', 3)
  local iced, warm = containers.normalize({ ice = 2 * gear.ICE.kg, temp = 20 }), containers.normalize({ temp = 20 })
  local a, b = { dead('cod', 3) }, { dead('cod', 3) }
  containers.age(box, iced, a, 3600, 20)
  containers.age(box, warm, b, 3600, 20)
  assert(a[1].fresh > b[1].fresh + 0.3, string.format('on ice %.2f, without %.2f', a[1].fresh, b[1].fresh))
  h.eq(fresh.grade(a[1]), 'Fresh', 'an hour on ice: still fresh')
end

function T.aLongWaitIsManyShortOnes()
  local box = containers.spec('cooler', 2)
  local s1 = containers.normalize({ ice = gear.ICE.kg, temp = 22 })
  local s2 = containers.normalize({ ice = gear.ICE.kg, temp = 22 })
  local a, b = { dead('carp', 3), fish('roach', 0.3) }, { dead('carp', 3), fish('roach', 0.3) }
  fresh.start(a[2])
  fresh.start(b[2])
  local wait = 12 * 3600                               -- (the ice runs out halfway)
  containers.age(box, s1, a, wait, 25)
  for _ = 1, wait / 10 do containers.age(box, s2, b, 10, 25) end
  h.near(s1.temp, s2.temp, 0.01, 'the same temperature')
  h.near(s1.ice, s2.ice, 1e-6, 'the same ice')
  h.near(a[1].fresh, b[1].fresh, 2e-3, 'the same freshness')
  h.near(a[2].fresh, b[2].fresh, 2e-3, 'the same for one that was alive')
end

function T.theFreezerKeepsEverything()
  local p = profile.new()
  p.money = 5000
  h.eq(profile.buy(p, 'box', 'freezer'), true, 'bought')
  h.eq(p.money, 5000 - gear.box('freezer').price, 'paid for')
  h.eq(select(2, profile.buy(p, 'box', 'freezer')), 'Already owned', 'only one')
  local c = fresh.start(fish('cod', 12))
  h.eq(profile.storeCatch(p, c, 'freezer'), true, 'a 12 kg cod in the freezer')
  h.eq(c.alive, 0, 'frozen: no longer alive')
  profile.age(p, 1e6, 30)
  h.eq(c.fresh, 1, 'never spoils')
  h.near(profile.boxMass(p, 'freezer'), 45 + 12, 1e-9, '45 kg empty, plus its catch')
  for _ = 1, 11 do profile.storeCatch(p, dead('cod', 12), 'freezer') end
  h.eq(select(2, profile.storeCatch(p, dead('cod', 12), 'freezer')), 'full', '150 kg and no more')
  h.eq(containers.liftable(profile.boxMass(p, 'freezer')), false, 'too heavy to lift full')
  h.eq(containers.liftable(gear.box('freezer').mass), true, 'but not empty')
end

function T.keepnetAndLivewellKeepFishAlive()
  local p = profile.new()
  p.money = 1000
  profile.buy(p, 'box', 'keepnet')
  profile.buy(p, 'box', 'livewell')
  local a, b, c = fresh.start(fish('roach', 0.3)), fresh.start(fish('perch', 0.4)), fresh.start(fish('bream', 1))
  h.eq(profile.storeCatch(p, a, 'keepnet'), true, 'in the keepnet')
  h.eq(profile.storeCatch(p, b, 'livewell'), true, 'in the livewell')
  h.eq(select(2, profile.storeCatch(p, fish('carp', 7), 'livewell')), 'big', 'a 7 kg carp is too big for the livewell')
  local life = a.alive
  profile.age(p, 3600, 20, { keepnet = true })
  h.eq(a.alive, life, 'an hour in the water: still as alive')
  h.eq(fresh.grade(b), 'Alive', 'the livewell too')
  profile.age(p, 3600, 20, {})
  h.eq(a.alive, 0, 'the keepnet out of the water: it died')
  h.eq(fresh.grade(b), 'Alive', 'the livewell keeps it anywhere')
  profile.storeCatch(p, c, 'keepnet')
  h.eq(profile.takeOut(p, 'keepnet'), c, 'taken out by hand: the last one in')
  h.eq(#profile.contents(p, 'keepnet'), 1, 'the other stays')
  h.eq(profile.sell(p, 1, 'livewell'), fresh.price(b), 'sold from the livewell')
  h.eq(#profile.contents(p, 'livewell'), 0, 'gone')
end

function T.iceBagsAreThingsYouBuy()
  local p = profile.new()
  local ok, rec = profile.buy(p, 'ice', nil, true)
  h.eq(ok, true, 'bought on foot')
  h.eq(rec.kind, 'ice', 'set down at your feet')
  h.eq(p.money, gear.START_MONEY - gear.ICE.price, 'paid')
  h.eq(select(2, profile.addIce(p, 'cooler', rec.key)), 'noice', 'the bucket takes no ice')
  p.money = 1000
  profile.buy(p, 'cooler', 2)
  h.eq(profile.addIce(p, 'cooler', rec.key), true, 'into the cool box')
  h.eq(#p.dropped, 0, 'not lying about any more')
  h.near(profile.boxLoad(p, 'cooler'), gear.ICE.kg, 1e-9, 'its weight in the cooler')
  local _, lying = profile.buy(p, 'ice', nil, true)
  profile.buy(p, 'ice')
  h.eq(p.ice, 1, 'bought in a car: in your bag')
  p = profile.normalize(p)
  h.eq(p.ice, 2, 'the one left lying is back in your bag after a load')
  h.eq(lying.kind, 'ice', 'record')
  h.eq(profile.drop(p, 'ice').kind, 'ice', 'one set down from the bag')
  h.eq(p.ice, 1, 'one left in it')
  h.near(p.boxes.cooler.ice, gear.ICE.kg, 1e-9, 'the cooler kept its ice')
end

function T.theOldChestFreezerIsPaidBack()
  local old = { format = 2, money = 100, coolerLevel = 4, cooler = {} }
  for i = 1, 40 do old.cooler[i] = { id = 'cod', name = 'cod', kg = 3, value = 30, fresh = 0.9, alive = 0 } end
  local p = profile.normalize(old)
  h.eq(p.coolerLevel, 3, 'the big cooler now')
  h.eq(p.money, 100 + profile.FREEZER_REFUND, 'the difference back')
  h.eq(profile.FREEZER_REFUND, 1800 - 600, 'what it had cost over the big cooler then')
  h.eq(#p.cooler, 40, 'the catch kept (over its 60 kg: nothing more goes in)')
  h.eq(profile.coolerFull(p), true, 'full')
  h.eq(p.boxes.cooler.temp, -18, 'as cold as it was')
  h.eq(p.boxes.freezer.owned, false, 'no freezer of its own')
  p = profile.normalize(p)
  h.eq(p.money, 100 + profile.FREEZER_REFUND, 'paid back once')
  h.eq(profile.normalize({ format = 3, coolerLevel = 4, money = 0 }).money, 0, 'a broken level is no refund')
end

function T.damagedBoxesAreRepaired()
  local p = profile.normalize({ money = 5, boxes = { cooler = { ice = 'x' }, keepnet = { owned = true, items = { 'bad',
    { id = 'roach', kg = 0.2 } } }, freezer = 'nonsense' }, ice = -3 })
  h.eq(p.boxes.cooler.ice, 0, 'ice repaired')
  h.eq(#p.boxes.keepnet.items, 1, 'bad entries dropped')
  h.eq(p.boxes.keepnet.owned, true, 'still yours')
  h.eq(p.boxes.freezer.owned, false, 'a broken freezer: not yours')
  h.eq(p.boxes.livewell.owned, false, 'a missing one: not yours')
  h.eq(p.ice, 0, 'no fewer than no bags')
end

return T
