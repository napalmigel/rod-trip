-- trip/career.lua and trip/tins.lua: the rules of a trip: its purse and gear, the first car, the log, the tow, the lines, the tins.
require('stubs')
local h = require('helpers')
local career = require('beamngFishing/trip/career')
local tins = require('beamngFishing/trip/tins')
local profile = require('beamngFishing/profile')
local till = require('beamngFishing/trip/till')
local habits = require('beamngFishing/trip/habits')
local seven = require('beamngFishing/trip/seven')
local T = {}

function T.threeTrips()
  local e, f, d = career.choice('easy'), career.choice('fair'), career.choice('hard')
  h.eq(career.choice('nonsense').hard, 'fair')
  assert(e.trouble < f.trouble and f.trouble < d.trouble) assert(e.finds > f.finds and f.finds > d.finds) assert(e.money > d.money)
  f.money = 1 h.eq(career.HOW.fair.money, 60, 'the table is not touched')
end

function T.aPurseOfItsOwn()
  local p = career.newPurse(career.choice('hard'))
  h.eq(p.money, 20) h.eq(p.baits.worm, 4) h.eq(p.rods.starter, true) h.eq(#p.dropped, 0)
  -- saved and read again: what lay about still does; the world's finds aren't in it; a thing without sense is gone
  local rec = profile.record(p, 'camp', 'chair')
  profile.record(p, 'camp', 'beer').find = 'f3'
  p.dropped[#p.dropped + 1] = 'rubbish'
  p.money = 33
  local q = career.oldPurse(p)
  h.eq(#q.dropped, 1) h.eq(q.dropped[1].key, rec.key) h.eq(q.camp.chair or 0, 0, 'not in the bag as well') h.eq(q.money, 33)
  h.eq(career.oldPurse(nil), nil)
end

function T.theFirstCar()
  local seen = {}
  for seed = 1, 60 do
    local r = career.firstCar(career.choice('fair'), career.dice(seed))
    seen[r.model] = true
    h.eq(r.owner, 'you') assert(r.km >= 160000 and r.km < 260000)
    for k, v in pairs(r.fluids) do assert(v > 0 and v <= 1, k) end
    assert(r.fluids.coolant < 0.5, 'thirsty')
  end
  local n = 0
  for _ in pairs(seen) do n = n + 1 end
  h.eq(n, #career.CARS, 'each of them comes up')
  local a, b = career.firstCar(career.choice('fair'), career.dice(5)), career.firstCar(career.choice('fair'), career.dice(5))
  h.eq(a.model, b.model) h.eq(a.km, b.km)
  h.eq(career.firstCar(career.choice('fair'), career.dice(5), { model = 'pigeon', name = 'Pigeon' }).model, 'pigeon')
end

function T.theBoot()
  local all = career.bootOf(career.choice('easy'), function() return true end)
  h.eq(#all, #career.BOOT.easy)
  local some = career.bootOf(career.choice('fair'), function(id) return id == 'beer' or id == 'jerrycan' end)
  h.eq(#some, 2, 'what this version has not is left out') h.eq(some[1].rec.of, 'coolant') h.eq(some[1].rec.l, 2.5)
end

function T.daysAndDistances()
  h.eq(career.newDay(23.9, 0.1), true) h.eq(career.newDay(8, 9), false) h.eq(career.newDay(nil, 9), false) h.eq(career.newDay(21, 5), true, 'slept')
  h.eq(career.kmText(3), '10 m') h.eq(career.kmText(444), '440 m') h.eq(career.kmText(1260), '1.3 km')
end

function T.aTowIsAlwaysThere()
  local how = career.choice('fair')
  local b = career.towBill(5000, how, 100)
  h.eq(b.price, 65) h.eq(b.pay, 65) h.eq(b.wait, 0)
  b = career.towBill(5000, how, 12)
  h.eq(b.pay, 12, 'what you have') h.eq(b.wait, career.TOW_WAIT_H)
  h.eq(career.towBill(5000, career.choice('hard'), 0).pay, 0)
end

function T.oneLineAtATime()
  local q = { { id = 'a', text = 'a', at = 0 }, { id = 'b', text = 'b', at = 0 }, { id = 'c', text = 'c', at = 100 } }
  h.eq(career.nextLine(q, 1, -100).id, 'a') h.eq(career.nextLine(q, 5, 1), nil, 'a pause')
  h.eq(career.nextLine(q, 101, 1).id, 'c', 'b waited too long: nobody needs it any more')
  h.eq(career.nextLine(q, 200, 101), nil)
end

function T.tinsLeanToWhatYouLack()
  local all = function() return true end
  h.eq(next(tins.want({ fuel = 0.5, oil = 0.5, coolant = 0.5 })), nil) h.eq(next(tins.want(nil)), nil)
  local want = tins.want({ fuel = 0.05, oil = 0.8, coolant = 0.9 })
  h.eq(want.fuel, true) h.eq(want.oil, nil) h.eq(want.tyre, nil) h.eq(tins.want({}, { FL = 0.1, FR = 1 }).tyre, true)
  local rand, fuel, base = career.dice(3), 0, 0
  for _ = 1, 300 do
    local t = tins.fill(rand, want, all)
    h.eq(#t.things, tins.THINGS) assert(t.things[1] ~= t.things[2]) assert(t.cash >= tins.CASH[1] and t.cash <= tins.CASH[2])
    for _, e in ipairs(t.things) do if e.of == 'fuel' then fuel = fuel + 1 end end
    for _, e in ipairs(tins.fill(rand, {}, all).things) do if e.of == 'fuel' then base = base + 1 end end
  end
  assert(fuel > 180 and fuel > base * 2, fuel .. ' of 300, else ' .. base)
  for _, e in ipairs(tins.fill(rand, want, function() return false end).things) do assert(e.bait, 'only bait without the others\' things') end
end

function T.leaveWhatYouCan()
  local r = tins.leavable({ kind = 'camp', id = 'beer', key = 7, find = 'f1', l = 2, tree = {} })
  h.eq(r.id, 'beer') h.eq(r.key, nil) h.eq(r.find, nil) h.eq(r.l, 2) h.eq(r.tree, nil)
  h.eq(tins.leavable({ kind = 'rod', id = 'starter' }), nil) h.eq(tins.leavable({ kind = 'camp', id = 'part' }), nil) h.eq(tins.leavable(nil), nil)
  local list = { { rec = { id = 'a' }, trip = 1 }, { rec = { id = 'b' }, trip = 2 }, 'rubbish', { rec = { id = 'c' }, trip = 2 } }
  h.eq(tins.found(list, 2, 0.9, 0), nil, 'not in every box') h.eq(tins.found(list, 2, 0, 0.99).id, 'a', 'not what you left on this trip') h.eq(#list, 3, 'taken')
  h.eq(tins.found(list, 2, 0, 0.5), nil) h.eq(tins.found(list, 3, 0, 1).id, 'c')
end

function T.no7()
  h.eq(seven.word(1, false, false, 1), seven.FIRST[1]) h.eq(seven.word(#seven.FIRST + 1, false, false, 1), seven.FIRST[1])
  h.eq(seven.word(4, true, false, 1), seven.LAST) h.eq(seven.word(4, true, true, 1), seven.WET)
  h.eq(seven.word(1, false, false, 2, 0), seven.LATER[1]) h.eq(seven.word(1, false, false, 3, 3), seven.LATER[4], 'the later ones go on from road to road')
  h.eq(seven.word(3, true, true, 2, 1), seven.LATER_LAST[1]) h.eq(seven.word(3, true, true, 3, 1), seven.LATER_LAST[2])
  local stop = { x = 0, y = 0, z = 0 }
  local function p(x, kind, car) return { x = x, y = 0, z = 1, dx = 1, dy = 0, kind = kind, car = car ~= false } end
  h.eq(seven.spot(stop, { p(5, 'lot'), p(400, 'lot'), p(60, 'water'), p(50, 'lot', false) }), nil, 'too near, too far, in the water, no room')
  h.eq(seven.spot(stop, { p(60, 'roadside'), p(100, 'lot') }).x, 100, 'rather a parking place')
  h.eq(seven.spot(stop, { p(60, 'roadside'), p(100, 'lot') }, { { x = 104, y = 0 } }).x, 60, 'not in another wreck')
  local world = { wrecks = { w1 = { place = { x = 104, y = 0 } } }, finds = {} }
  h.eq(seven.put(world, stop, {}), false) h.eq(seven.put(nil, stop, {}), false)
  h.eq(seven.put(world, stop, { p(60, 'roadside') }), true)
  local r = world.wrecks[seven.ID]
  h.eq(r.owner, 'world') h.eq(r.units.door_FL.gone, true) h.eq(r.place.x, 60) assert(world.finds['no7:1'].thing.id == 'chair')
  r.mark = true
  h.eq(seven.put(world, stop, { p(60, 'roadside') }), true) h.eq(world.wrecks[seven.ID].mark, true, 'there is one of it')
end

function T.whatIsBought()
  local tripgear = require('beamngFishing/tripgear')
  tripgear.byId.testgnome = { id = 'testgnome', worth = 12 }
  h.eq(till.worth({ kind = 'camp', id = 'testgnome' }, 1), 12) h.eq(till.worth({ kind = 'camp', id = 'testgnome' }, 1.25), 10)
  h.eq(till.worth({ kind = 'camp', id = 'beer' }, 1), 1, 'a share of what the shop asks') h.eq(till.worth({ kind = 'rod', id = 'carbon' }, 1), 91) h.eq(till.worth(nil), 0)
  h.eq(till.worth({ kind = 'part', unit = 'radiator', cond = 1 }, 1), 26) h.eq(till.worth({ kind = 'part', unit = 'wheel_FL', cond = 0 }, 1), 4)
  assert(till.worth({ kind = 'part', unit = 'radiator', cond = 0.2 }, 1) < 15) assert(till.worth({ kind = 'part', unit = 'dashboard', cond = 1 }, 1) > 0)
  h.eq(till.worth({ kind = 'camp', id = 'part', unit = 'engine', worth = 41, cond = 0.1 }, 1), 41, 'the workshop knows')
  tripgear.byId.testgnome = nil
end

function T.habits()
  local n, none = {}, 0
  for i = 1, 400 do
    local a = habits.of('w' .. i)
    h.eq(a, habits.of('w' .. i), 'always the same')
    if a then n[a] = (n[a] or 0) + 1 else none = none + 1 end
  end
  assert(none > 60 and none < 140, none .. ' without')
  for _, e in ipairs(habits.LIST) do assert((n[e.id] or 0) > 15, e.id .. ' ' .. tostring(n[e.id])) end
  assert(habits.of('mine5', true), 'your first car has one')
  local rec = { name = 'Ibishu Covet', habit = 'honks' }
  h.eq(habits.known(rec), nil) h.eq(habits.seen(rec, 'honks'), nil) h.eq(habits.seen(rec, 'winks'), nil, 'not its own') h.eq(habits.seen(rec, 'honks'), nil)
  assert(habits.seen(rec, 'honks'):find('The Covet honks', 1, true)) h.eq(habits.seen(rec, 'honks'), nil, 'said once') h.eq(habits.known(rec), habits.byId.honks.short)
end

function T.everythingInTheFirstBootExists()
  local camp = require('beamngFishing/camp')
  for how, list in pairs(require('beamngFishing/trip/career').BOOT) do
    for _, id in ipairs(list) do assert(camp.gear(id), how .. ': there is no ' .. id) end
  end
end

-- (the fishing's goals pay $1360 in all: on the road, where one begins with $60, a fifth of it)
function T.goalsPayLittleOnTheRoad()
  local goals, profile = require('beamngFishing/goals'), require('beamngFishing/profile')
  local p = career.newPurse(career.choice('fair'))
  local sum, whole = 0, 0
  for _, g in ipairs(goals.LIST) do sum, whole = sum + goals.pay(p, g), whole + g.pay h.eq(goals.pay(profile.new(), g), g.pay, 'as ever off it') end
  assert(sum < whole * 0.22 and sum > whole * 0.18, sum .. ' of ' .. whole)
  local money = p.money
  local _, paid = goals.note(p, 'sold')
  h.eq(p.money, money + paid) h.eq(paid, 4)
  -- an older road's purse gets the same
  p.goalShare = nil
  h.eq(career.oldPurse(p).goalShare, career.GOALS)
end

-- A car moved: its bumper that still hangs on goes along, a wheel lost up the road stays, and what's its own body is no second piece
function T.whatHangsOnGoesAlong()
  local nodes = { [0] = { 0, 0, 0, 0 }, { 0.5, 1, 0.2, 0 }, { 0.6, 2.2, -0.1, 199 }, { -0.6, 2.2, -0.1, 199 }, { 1, 40, 0, 7 }, { 2.6, 0, 0, 8 } }
  local o = { getNodeCount = function() return 6 end, getNodePosition = function(_, i) return vec3(nodes[i][1], nodes[i][2], nodes[i][3]) end, getNodeClusterId = function(_, i) return nodes[i][4] end }
  local same = setmetatable({}, { __mul = function(_, v) return v end })
  local out = career.hangsOn(o, 0, same)
  h.eq(#out, 1) h.eq(out[1].node, 2) h.near(out[1].off.y, 2.2, 1e-9)
  o.getNodeClusterId = nil h.eq(#career.hangsOn(o, 0, same), 0, 'an older game')
end

-- With others: whoever is far from the next stop of the road they share has one of their own.
function T.farFromTheSharedRoad()
  local far = { 5000, 612000, 39000 }
  local function m(s) return far[s] end
  h.eq(career.isFar({ 1, 2, 3 }, 1, m), false) h.eq(career.isFar({ 1, 2, 3 }, 2, m), true) h.eq(career.isFar({ 1, 2, 3 }, 9, m), false, 'past its end: by its last stop')
  h.eq(career.isFar({ 1 }, 1, function() end), false, 'nobody knows how far: the shared one') h.eq(career.isFar(nil, 1, m), false) h.eq(career.isFar({}, 1, m), false)
end

-- a road at its end, in numbers of its own: the second road doesn't count the first one's
function T.aRoadInNumbers()
  local road = { start = { name = 'A' }, stops = { { name = 'B' }, { name = 'C' } } }
  local e = career.summary(road, { km = 31.26, days = 4 }, { km = 11.6, day = 2, fish = 3 }, 5)
  h.eq(e.from, 'A') h.eq(e.to, 'C') h.eq(e.stops, 2) h.near(e.km, 19.7, 1e-9) h.eq(e.days, 3) h.eq(e.fish, 2)
  h.eq(career.numbers(e), '19.7 km · 3 days · 2 fish')
  h.eq(career.numbers(career.summary(road, { km = 11.6, days = 1 }, nil, 0)), '11.6 km · 1 day · 0 fish', 'a road from before')
end

return T
