local fresh = require('beamngFishing/freshness')
local h = require('helpers')
local T = {}

function T.aliveThenDeadThenSpoiled()
  local c = fresh.start({ id = 'perch', kg = 0.7, value = 10 })
  h.eq(fresh.grade(c), 'Alive', 'just caught')
  h.eq(fresh.vigour(c), 1, 'full of fight')
  local life = fresh.lifetime(0.7)
  fresh.age(c, life / 2, 20)
  h.near(fresh.vigour(c), 0.625, 1e-6, 'weaker as it goes')
  h.eq(c.fresh, 1, 'no spoiling while it lives')
  fresh.age(c, life, 20)
  h.eq(fresh.vigour(c), 0, 'dead')
  h.eq(fresh.grade(c), 'Fresh', 'just died')
  fresh.age(c, fresh.SHELF_S * 0.5, 20)
  h.eq(fresh.grade(c), 'Good', 'half an hour in the air')
  h.eq(fresh.price(c), 9, 'a little less for it')
  fresh.age(c, fresh.SHELF_S, 20)
  h.eq(fresh.grade(c), 'Spoiled', 'an hour and more')
  h.eq(fresh.price(c), 1, 'nearly worthless')
end

function T.coldKeepsIt()
  h.near(fresh.rate(10) / fresh.rate(20), 1 / 3, 1e-9, 'three times as long every 10 degrees cooler')
  assert(fresh.rate(2) < fresh.rate(20) / 3, 'the cooler: over three times as long')
  h.eq(fresh.rate(-18), 0, 'a freezer: never')
  local c = fresh.normalize({ id = 'cod', value = 20, alive = 0, fresh = 0.5 })
  fresh.age(c, 1e6, -18)
  h.eq(c.fresh, 0.5, 'frozen as it was')
end

function T.junkAndOldRecords()
  local boot = fresh.start({ id = 'boot', junk = true, value = 1 })
  fresh.age(boot, 1e6, 30)
  h.eq(fresh.price(boot), 1, 'junk keeps')
  local old = fresh.normalize({ id = 'roach', value = 4 })
  h.eq(fresh.grade(old), 'Fresh', 'an old record: dead, fresh')
end

return T
