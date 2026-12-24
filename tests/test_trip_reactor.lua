-- The bioreactor (trip/reactor.lua): what a fish is worth, cooking open and shut, bursting, bones and boots, plugging in.
require('stubs')
local reactor = require('beamngFishing/trip/reactor')
local h = require('helpers')
local T = {}

local function fish(kg, o) local c = { id = 'perch', name = 'European perch', kg = kg, alive = 0, fresh = 1 } for k, v in pairs(o or {}) do c[k] = v end return c end
local function said(list) return table.concat(list, ' ') end

function T.whatAFishIsWorth()
  local perch = reactor.worth(fish(0.4))
  assert(perch > 0.18 and perch < 0.25, 'two perch, an evening: ' .. perch)
  local tuna = reactor.worth(fish(30))
  assert(tuna > 1.5 and tuna < 2.2, 'the biggest: ' .. tuna)
  h.near(reactor.worth(fish(4)) / reactor.worth(fish(1)), 2, 1e-6, 'four times the fish, twice the charge')
  assert(reactor.worth(fish(1, { fresh = 0 })) > 1.45 * reactor.worth(fish(1)), 'rotten is better')
  assert(reactor.worth(fish(1, { alive = 60 })) < reactor.worth(fish(1)), 'alive is worse')
  local _, lean = reactor.worth(fish(1))
  local _, fat = reactor.worth(fish(1, { id = 'mackerel' }))
  h.near(fat / lean, 5, 1e-6, 'oil')
end

function T.openItIsSlowAndSafe()
  local r = reactor.normalize({})
  h.eq(reactor.feed(r, fish(0.4)), true)
  local t, all = 0, {}
  while reactor.cooking(r) do for _, e in ipairs(reactor.cook(r, 0.5)) do all[#all + 1] = e end t = t + 0.5 end
  h.eq(said(all), 'done empty')
  h.near(r.cell, (reactor.worth(fish(0.4))), 1e-6)
  assert(t > 30 and t < 45, 's: ' .. t)
  assert(r.jar > 0 and r.bones > 0)
end

function T.shutItIsFasterAndWhistlesAndBursts()
  local r = reactor.normalize({})
  reactor.feed(r, fish(9)) reactor.feed(r, fish(1))
  reactor.cook(r, 15)
  h.eq(reactor.valve(r), true)
  local t, all = 0, {}
  while #all == 0 or all[#all] ~= 'danger' do for _, e in ipairs(reactor.cook(r, 0.25)) do all[#all + 1] = e end t = t + 0.25 end
  h.eq(said(all), 'whistle danger')
  assert(t > 15 and t < 32, 'time to do something about it: ' .. t)
  h.eq(reactor.valve(r), false)                          -- (opened: it falls)
  reactor.cook(r, 4)
  assert(r.bar < reactor.WHISTLE)
  reactor.valve(r)
  local e = said(reactor.cook(r, 40))
  assert(e:find('blew'), e) h.eq(#r.stomach, 0, 'supper gone') h.eq(r.shut, nil)
  h.eq(reactor.feed(r, fish(1)), false, 'it sulks')
  reactor.cook(r, reactor.HOT_S + 1)
  h.eq(reactor.feed(r, fish(1)), true)
end

function T.shutGivesMore()
  local a, b = reactor.normalize({}), reactor.normalize({})
  reactor.feed(a, fish(0.4)) reactor.feed(b, fish(0.4))
  reactor.valve(b)
  reactor.cook(a, 60) reactor.cook(b, 60)
  h.near(b.cell / a.cell, reactor.SHUT_GIVES, 1e-3)
end

function T.anHourAtOnce()
  local r = reactor.normalize({})
  for i = 1, 4 do h.eq(reactor.feed(r, fish(0.3)), true, i) end
  local ok, why = reactor.feed(r, fish(0.3))
  h.eq(ok, false) assert(why:find('full'))
  reactor.cook(r, 3600)
  h.eq(#r.stomach, 0) h.near(r.cell, 4 * reactor.worth(fish(0.3)), 1e-3)
end

function T.itKeepsSoMuchAndWaits()
  local r = reactor.normalize({})
  reactor.feed(r, fish(25)) reactor.feed(r, fish(5))
  reactor.cook(r, 3600)
  h.eq(r.cell, reactor.CELL) assert(#r.stomach > 0, 'the rest waits')
  h.eq(reactor.cooking(r), false)
  local you = 0
  you = you + reactor.give(r, reactor.PLUG_S / 2, you)
  h.near(you, 0.5, 1e-6) h.eq(reactor.cooking(r), true, 'room again')
  h.near(reactor.give(r, 100, 0.9), 0.1, 1e-9, 'no more than you hold')
end

function T.bootsAndBones()
  local r = reactor.normalize({})
  local ok, what = reactor.feed(r, { id = 'boot', name = 'Old boot', kg = 0.7, junk = true })
  h.eq(ok, true) h.eq(what, 'chokes')
  h.eq(reactor.feed(r, fish(1)), false) h.eq(reactor.cooking(r), false)
  h.eq(reactor.unchoke(r).id, 'boot') h.eq(r.choke, nil)
  h.eq(reactor.feed(r, { id = 'tyre', name = 'Car tyre', kg = 9, junk = true }), false, 'not a tyre')
  h.eq(reactor.feed(r, fish(80)), false, 'too big')
  local n = 0
  while r.bones < 1 do reactor.feed(r, fish(0.3)) reactor.cook(r, 200) r.cell = 0 n = n + 1 end
  assert(n >= 8 and n <= 10, 'fish to a load of bones: ' .. n)
  reactor.feed(r, fish(0.3)) h.eq(reactor.cooking(r), false, 'full of bones')
  h.eq(reactor.shake(r), true) h.eq(reactor.cooking(r), true)
end

function T.theWorstFishFirst()
  local r = reactor.normalize({})
  local list = { fish(1, { alive = 50 }), fish(1, { fresh = 0.8 }), { id = 'boot', junk = true, kg = 1 }, fish(1, { fresh = 0.1 }), fish(40, { fresh = 0 }) }
  h.eq(reactor.pick(r, list), 4)
  h.eq(reactor.pick(r, {}), nil)
end

return T
