-- trade.lua and trip/till.lua: what a thing brings, who takes it, what's listed and in which order; and bag.lua's sale: the same price by hand, beside the backpack and on the phone,
-- on the road and off it, short of money, out of reach.
local stubs = require('stubs')
local h = require('helpers')
local trade = require('beamngFishing/trade')
local till = require('beamngFishing/trip/till')
local T = {}

local function gear(rec) return { kind = 'gear', rec = rec } end
local function camp(id) return gear({ kind = 'camp', id = id }) end

function T.whatAThingBrings()
  h.eq(trade.price(camp('jack')), 16, 'a share of the shop\'s price: $45') h.eq(trade.price(camp('jack'), nil, 1.25), 13, 'less where things are dear')
  h.eq(trade.price(camp('chair')), 12) h.eq(trade.price(gear({ kind = 'rod', id = 'starter' })), 0, 'nobody wants that')
  h.eq(trade.price(gear({ kind = 'rod', id = 'carbon' })), 91) h.eq(trade.price(gear({ kind = 'rod', id = 'carbon', reel = 'ox' })), 133, 'with a better reel on it')
  h.eq(trade.price(gear({ kind = 'rod', id = 'carbon', reel = 'penny' })) + trade.price(gear({ kind = 'reel', id = 'swift' })), 91, 'taken apart it brings the same')
  h.eq(trade.price(gear({ kind = 'bait', id = 'shrimp', count = 8 })), 4) h.eq(trade.price(gear({ kind = 'bait', id = 'worm', n = 2 })), 0, 'two worms')
  h.eq(trade.price(gear({ kind = 'camp', id = 'part', unit = 'radiator', cond = 1 }), nil, 1), 26)
  local _, why = trade.price(gear({ kind = 'rod', id = 'carbon' }), nil, 1, { last = true }) h.eq(why, 'your last')
  -- a container: empty only; the cooler stays with you
  local v
  v, why = trade.price({ kind = 'keepnet' }, nil, 1, { full = true }) h.eq(v, 16) h.eq(why, 'not empty')
  v, why = trade.price({ kind = 'keepnet' }) h.eq(v, 16) h.eq(why, nil) h.eq(trade.price({ kind = 'cooler' }), 0)
  local fish = { kind = 'fish', c = { id = 'perch', value = 20, fresh = 1, alive = 0, tier = 'common' } }
  h.eq(trade.price(fish), 20) h.eq(trade.price(fish, { price = 26 }), 26, 'the market\'s price where there is one')
  -- nothing is worth more sold than bought
  local G = require('beamngFishing/gear')
  for _, r in ipairs(G.RODS) do assert(trade.price(gear({ kind = 'rod', id = r.id }), nil, 0.8) <= r.price, r.id) end
  for _, b in ipairs(G.BAITS) do assert(trade.price(gear({ kind = 'bait', id = b.id, count = b.pack }), nil, 0.8) <= b.price, b.id) end
  for _, g in ipairs(require('beamngFishing/camp').GEAR) do if (g.price or 0) > 0 and g.shop ~= false then assert(trade.price(camp(g.id), nil, 0.8) < g.price, g.id) end end
end

function T.whoTakesWhat()
  h.eq(trade.takes('fish', 'market'), true) h.eq(trade.takes('fish', 'pump'), false) h.eq(trade.takes('gear', 'pump'), true) h.eq(trade.takes('gear', nil), false) h.eq(trade.takes('fish', 'none'), true)
  h.eq(trade.stocks('rod', 'pump'), false) h.eq(trade.stocks('ice', 'pump'), true) h.eq(trade.stocks('rod', 'remote'), true) h.eq(trade.stocks('camp', nil), false)
  h.eq(trade.group({ kind = 'fish' }), 'fish') h.eq(trade.group(camp('jack')), 'gear') h.eq(trade.group(camp('hubcap')), 'more') h.eq(trade.group(camp('part')), 'more') h.eq(trade.group({ kind = 'keepnet' }), 'gear')
end

function T.theListAndTheShelves()
  local s = trade.sort({ { group = 'gear', price = 16, sell = true }, { group = 'fish', price = 5, sell = true }, { group = 'fish', price = 30, sell = true, gold = true }, { group = 'more', price = 26, sell = true },
    { group = 'fish', price = 9 }, { group = 'gear', price = 0 }, { group = 'more', price = 60, sell = true } })
  h.eq(#s.fish, 3) h.eq(s.fish[1].price, 30, 'the dearest first') h.eq(s.all.n, 2) h.eq(s.all.value, 35, 'what can go now') h.eq(s.gold, 1)
  h.eq(#s.more, 2) h.eq(s.more[1].price, 60) h.eq(#s.gear, 1, 'what brings nothing is not listed')
  local g = trade.shelves({ { buyKind = 'rod', price = 260 }, { buyKind = 'bait', price = 6 }, { buyKind = 'camp', price = 45 } }, 40, 'pump')
  h.eq(#g, 1, 'a pump has gear and ice') h.eq(g[1].items[1].short, 5) h.eq(g[1].items[1].shut, nil)
  g = trade.shelves({ { buyKind = 'rod', price = 260 }, { buyKind = 'bait', price = 6 } }, 40, nil)
  h.eq(g[1].name, 'Bait and ice') h.eq(g[1].items[1].short, nil) h.eq(g[1].items[1].shut, true) h.eq(g[2].items[1].short, 220)
end

function T.whereYouAre()
  h.eq(trade.line('market', { name = "Marta's Fresh Fish" }).text, "You are at Marta's Fresh Fish")
  local l = trade.line(nil, { name = "Marta's Fresh Fish", where = '1.2 km S', pump = { name = 'Gas', where = '300 m N' } })
  h.eq(l.text, "Marta's Fresh Fish buys, 1.2 km S") h.eq(l.open, false) h.eq(l.way, true) assert(l.more:find('Gas, 300 m N', 1, true))
  h.eq(trade.line('remote', {}).open, true) h.eq(trade.line('none', {}).open, true) h.eq(trade.line(nil, {}).open, false) h.eq(trade.line('pump', { pump = { name = 'Gas' } }).text, 'You are at Gas')
end

------------------------------------------------------------------------------------------
-- in the game: core.lua, on a map without roads (sold where you are), then with the setting

local core = require('beamngFishing/core')
core.onExtensionLoaded()
h.goalsMet(select(3, core.state()))
local function P() return select(3, core.state()) end
local function phone()
  core.phoneOpened(true)
  core.requestProfile()
  local v = stubs.ui.BeamNGFishingProfile
  core.phoneOpened(false)
  return v.phone.trade, v
end
local function find(l, name) for _, e in ipairs(l) do if e.name == name then return e end end end

function T.x_thePhoneAndTheBackpack()
  local p = P()
  p.money, p.camp = 20, { chair = 2, jack = 1 }
  p.cooler = { { id = 'perch', name = 'Perch', kg = 0.4, value = 12, tier = 'common', alive = 0, fresh = 1, time = 0 }, { id = 'pike', name = 'Pike', kg = 3, value = 40, tier = 'common', alive = 0, fresh = 1, time = 0 } }
  p.boxes.keepnet = { owned = true, items = {} }
  local t = phone()
  h.eq(t.line.open, true) h.eq(t.sell.fish[1].name, 'Pike') h.eq(t.sell.all.n, 2) h.eq(t.sell.all.value, 52)
  local chair, jack = find(t.sell.gear, 'Folding chair'), find(t.sell.gear, 'Jack and stands')
  h.eq(chair.price, 12) h.eq(chair.count, 2) h.eq(chair.sell, true) h.eq(jack.price, 16)
  h.eq(find(t.sell.gear, 'Willow Starter'), nil, 'your only rod is not for sale') assert(find(t.sell.gear, 'Keepnet'), 'an empty container')
  -- the backpack says the same price, and the sale pays it
  core.toggleMenu() core.menuOpened(true) core.requestProfile()
  local e = find(stubs.ui.BeamNGFishingProfile.inv.pack, 'Folding chair')
  h.eq(e.price, 12) h.eq(e.sell, true) h.eq(e.group, 'gear')
  h.eq(core.uiMove(e.src, e.id, 'shop'), true) h.eq(P().money, 32) h.eq(P().camp.chair, 1) h.eq(#P().dropped, 0, 'gone for good')
  h.eq(core.uiMove(jack.src, jack.id, 'shop'), true) h.eq(P().money, 48) h.eq(P().camp.jack or 0, 0)
  h.eq(core.uiMove(jack.src, jack.id, 'shop'), false, 'only once')
  local net = find(phone().sell.gear, 'Keepnet')
  h.eq(core.uiMove(net.src, net.id, 'shop'), true) h.eq(P().boxes.keepnet.owned, false) h.eq(find(phone().sell.gear, 'Keepnet'), nil)
  -- a fish by its own row, then all of them
  local perch = find(phone().sell.fish, 'Perch')
  local money = P().money
  h.eq(core.uiMove(perch.src, perch.id, 'shop'), true) h.eq(P().money, money + 12) h.eq(#P().cooler, 1)
  core.uiSellAll(false) h.eq(#P().cooler, 0) h.eq(P().money, money + 52)
  -- the last rod stays, two may be sold down to one
  p.rods.carbon = true
  local rod = find(phone().sell.gear, 'Carbon Pro')
  h.eq(rod.price, 91) h.eq(core.uiMove(rod.src, rod.id, 'shop'), true)
  h.eq(core.uiMove('bag', 'rod:starter', 'shop'), false)
  core.uiClose() core.menuOpened(false)
end

function T.y_shortOfMoneyAndNothingThere()
  local p = P()
  p.money = 10
  local t = phone()
  local tent
  for _, s in ipairs(t.shelves) do tent = tent or find(s.items, 'Ridge tent') end
  h.eq(tent.short, 130) h.eq(tent.price, 140)
  h.eq(core.uiBuy(tent.kind, tent.id, 'bag'), false) h.eq(P().money, 10)
  h.eq(#t.sell.fish, 0) h.eq(t.sell.all.n, 0)
end

return T
