-- market.lua: the orders (seeded, the same each time), the day, prices at a stall, where roadside buyers go, which of
-- BeamNG.Earth's places make a market, the way there in words, and old profiles.
local market = require('beamngFishing/market')
local freshness = require('beamngFishing/freshness')
local profile = require('beamngFishing/profile')
local h = require('helpers')
local T = {}

local function fish(id, value, extra)
  local c = { id = id, name = id, kg = 1, value = value or 100, alive = 0, fresh = 1 }
  for k, v in pairs(extra or {}) do c[k] = v end
  return c
end

function T.ordersAreSeededByPlaceAndDay()
  local site = { id = 'm1', name = "Hal's Fish Stall", kinds = { river = true } }
  local a, b = market.orders(site, 3), market.orders(site, 3)
  assert(#a >= market.ORDERS[1] and #a <= market.ORDERS[2], 'two or three orders: ' .. #a)
  h.eq(#a, #b, 'the same count again')
  for i = 1, #a do
    h.eq(a[i].species, b[i].species, 'the same species again')
    h.eq(a[i].count, b[i].count, 'the same count again')
    h.eq(a[i].grade, b[i].grade, 'the same grade again')
  end
  local seen = {}
  for _, o in ipairs(a) do
    assert(not seen[o.species], 'one order per species')
    seen[o.species] = true
    local s = require('beamngFishing/species').byId[o.species]
    assert(s.kinds.river, o.species .. ' lives in rivers')
    assert(o.mult > 1, 'an order pays more')
    assert(o.grade == 'Fresh' or o.grade == 'Good', 'a grade asked for')
  end
  -- another day, another market: other orders (over a few days, not all the same)
  local differ = false
  for d = 4, 10 do
    local o = market.orders(site, d)
    if o[1].species ~= a[1].species or #o ~= #a then differ = true end
  end
  assert(differ, 'the orders change with the day')
  local sea = market.orders({ id = 'm2', name = 'Harbour', kinds = { sea = true } }, 3)
  for _, o in ipairs(sea) do
    assert(require('beamngFishing/species').byId[o.species].kinds.sea, 'a sea market wants sea fish')
  end
end

function T.ordersFillInTurn()
  local orders = { { species = 'btrout', name = 'Brown trout', grade = 'Fresh', count = 2, mult = 1.5 } }
  local trout = fish('btrout', 20)
  h.eq(market.matches(orders[1], trout), true, 'a fresh trout fills it')
  h.eq(market.matches(orders[1], fish('btrout', 20, { fresh = 0.5 })), false, 'a Good one is not Fresh')
  h.eq(market.matches(orders[1], fish('btrout', 20, { alive = 30 })), true, 'a live one is better than fresh')
  h.eq(market.matches(orders[1], fish('pike', 20)), false, 'another species does not')
  local q = market.quoteAll({ trout, trout, trout }, nil, orders, { 1 })
  h.eq(q[1].order, 1, 'the second trout of the order')
  h.eq(q[1].price, 30, '1.5x')
  h.eq(q[2].order, nil, 'the order full: the third at the plain price')
  h.eq(q[2].price, 20, 'plain')
end

function T.pricesAtAStall()
  local c = fish('perch', 100)
  h.eq(market.quote(c, 1).price, 100, 'caught nearby: its freshness price')
  local q = market.quote(c, 6)
  h.eq(q.away, true, 'brought from 6 km')
  h.eq(q.price, 115, '+15 %')
  c.fresh = 0.2                                         -- Stale
  h.eq(market.quote(c, 6).price, math.floor(freshness.price(c) * 1.15 + 0.5), 'freshness first, then the bonus')
  h.eq(market.quote(fish('boot', 2, { junk = true }), 50).price, 2, 'junk fetches no bonus')
  h.eq(market.quote(c, nil).away, false, 'an old record (no place): no bonus')
  h.near(market.distKm({ lat = 0, lon = 0 }, { lat = 0, lon = 1 }), 111.19, 0.05, 'a degree of longitude, equator')
  h.near(market.distKm({ x = 0, y = 0 }, { x = 3000, y = 4000 }), 5, 1e-9, 'game metres')
  h.eq(market.distKm({ x = 0 }, { lat = 1, lon = 2 }), nil, 'not comparable')
end

function T.aNewDayAtMidnightOrWhenTheClockStands()
  local p = profile.new()
  local ms = market.state(p)
  h.eq(ms.day, 1, 'day 1')
  h.eq(market.tick(ms, 23.9, 1), false, 'evening')
  h.eq(market.tick(ms, 23.99, 1), false, 'later')
  h.eq(market.tick(ms, 0.05, 1), true, 'past midnight')
  h.eq(ms.day, 2, 'day 2')
  h.eq(market.tick(ms, 6, 1), false, 'the clock set forward: the same day')
  for _ = 1, market.DAY_STILL_S - 1 do market.tick(ms, 6, 1) end
  h.eq(ms.day, 2, 'the clock stood')
  h.eq(market.tick(ms, 6, 1), true, 'standing still long enough: a new day anyway')
  h.eq(market.tick(ms, nil, market.DAY_STILL_S), true, 'no clock at all: by play time')
end

function T.progressResetsEachDay()
  local p = profile.new()
  local ms = market.state(p)
  local site = { id = 'm1', name = 'X' }
  local orders = { { count = 2 }, { count = 1 } }
  local got = market.progress(ms, site, 1, orders)
  h.eq(got[1], 0, 'none yet')
  got[1] = 2
  h.eq(market.progress(ms, site, 1, orders)[1], 2, 'kept the same day')
  h.eq(market.progress(ms, site, 2, orders)[1], 0, 'a new day: new orders')
end

function T.roadsideBuyersGoAShortDriveAway()
  local cands = {}
  for i = 0, 60 do                                     -- a road along x, every 100 m; a town at 1.6..2.0 km
    cands[#cands + 1] = { key = i, x = i * 100, y = 0, density = (i >= 16 and i <= 20) and 10 or 1 }
  end
  local ranked = market.rankSites(cands, { x = 0, y = 0 }, 7)
  assert(#ranked > 0, 'somewhere')
  for _, c in ipairs(ranked) do
    assert(c.x >= 1000 and c.x <= 3000, 'within 1..3 km: ' .. c.x)
  end
  assert(ranked[1].x >= 1600 and ranked[1].x <= 2000, 'the town first: ' .. ranked[1].x)
  h.eq(market.rankSites(cands, { x = 0, y = 0 }, 7)[1].key, ranked[1].key, 'the same for the same seed')
  local apart = market.rankSites(cands, { x = 0, y = 0 }, 7, { { x = 1800, y = 0 } })
  for _, c in ipairs(apart) do
    assert(math.abs(c.x - 1800) >= 1000, 'not next to a known market: ' .. c.x)
  end
  local near = market.rankSites({ { key = 1, x = 500, y = 0 } }, { x = 0, y = 0 }, 1)
  h.eq(#near, 1, 'a small map: the ring widens')
  h.eq(#market.rankSites({}, { x = 0, y = 0 }, 1), 0, 'no roads: none')
  local name = market.buyerName(42)
  h.eq(name, market.buyerName(42), 'the same name for the same seed')
  assert(#name > 5, 'a name')
end

function T.earthPlacesMakeMarkets()
  h.eq(market.placeKind('seafood_market'), 'Fish market', 'a fishmonger')
  h.eq(market.placeKind('seafood_restaurant'), nil, 'a restaurant is no market')
  h.eq(market.placeKind('grocery_store'), 'Grocer', 'a grocer buys fish too')
  h.eq(market.placeKind('fishing_store'), 'Bait & tackle', 'a tackle shop')
  h.eq(market.placeKind('bank'), nil, 'a bank is not')
  -- (Overture's coarse categories, as BeamNG.Earth gave them round Mount Shasta: the name decides)
  h.eq(market.placeKind('sporting_goods_store', 'Ted Fay Fly Shop'), 'Bait & tackle', 'a fly shop')
  h.eq(market.placeKind('sporting_goods_store', 'West Coast Facemasks'), nil, 'not every sports shop')
  h.eq(market.placeKind('food_and_beverage_store', 'Dunsmuir Supermarket'), 'Grocer', 'a supermarket')
  h.eq(market.placeKind('food_and_beverage_store', 'Cannon\'s Liquors'), nil, 'a liquor store is not')
  h.eq(market.placeKind('convenience_store', 'Lake Sis General Store'), 'General store', 'a general store')
  h.eq(market.placeKind('convenience_store', 'Rite Aid'), nil, 'a pharmacy is not')
  local from = { lat = 50, lon = 10 }
  local picks = market.pickPlaces({
    { id = 'a', name = 'Spar', category = 'supermarket', lat = 50.001, lon = 10 },
    { id = 'b', name = 'Fischhaus Meier', category = 'seafood_market', lat = 50.02, lon = 10 },
    { id = 'c', name = 'Fischhaus Meier', category = 'seafood_market', lat = 50.0201, lon = 10 },
    { id = 'd', name = '', category = 'seafood_market', lat = 50, lon = 10 },
    { id = 'e', name = 'Bank', category = 'bank', lat = 50, lon = 10 },
  }, from, 3)
  h.eq(#picks, 2, 'the fishmonger once, and the supermarket')
  h.eq(picks[1].place.id, 'b', 'the fishmonger first, though farther')
  h.eq(picks[1].label, 'Fish market', 'its kind')
  h.eq(picks[2].place.id, 'a', 'then the supermarket')
  local lat, lon = market.offsetGeo(50, 10, 2, 90)
  h.near(market.distKm({ lat = 50, lon = 10 }, { lat = lat, lon = lon }), 2, 1e-3, '2 km away')
  assert(lon > 10 and math.abs(lat - 50) < 1e-3, 'to the east')
end

function T.aShopsBuilding()
  local sq = { { 0, 0 }, { 10, 0 }, { 10, 6 }, { 0, 6 } }
  h.eq(market.inPolygon(sq, 5, 3), true, 'inside')
  h.eq(market.inPolygon(sq, 12, 3), false, 'outside')
  local d, x, y = market.toPolygon(sq, 14, 3)
  h.near(d, 4, 1e-9, '4 m from its wall')
  h.eq(x .. ',' .. y, '10,3', 'the nearest point on it')
  h.eq((market.toPolygon(sq, 5, 3)), 0, 'inside: at it')
  -- the building round the shop's point wins over a nearer-edged one; one too far is none
  local lat, lon = 41.148, -122.317
  local function box(dx, dy, w, hgt)            -- (a footprint w by hgt m, its corner dx, dy m from the point)
    local k = 111320 * math.cos(math.rad(lat))
    return { outline = { { lat = lat + dy / 111320, lon = lon + dx / k }, { lat = lat + dy / 111320, lon = lon + (dx + w) / k },
      { lat = lat + (dy + hgt) / 111320, lon = lon + (dx + w) / k }, { lat = lat + (dy + hgt) / 111320, lon = lon + dx / k } } }
  end
  local shop, canopy, far = box(-8, -5, 16, 10), box(9, -3, 6, 6), box(60, 60, 10, 10)
  h.eq(market.pickBuilding({ canopy, shop, far }, lat, lon), shop, 'the one round the point')
  h.eq(market.pickBuilding({ canopy, far }, lat, lon), canopy, 'else the nearest')
  h.eq(market.pickBuilding({ far }, lat, lon), nil, 'none within 40 m')
  h.eq(market.pickBuilding({ { outline = { { lat = lat, lon = lon } } } }, lat, lon), nil, 'not a shape')
  h.eq(market.pickBuilding(nil, lat, lon), nil, 'no answer')
end

function T.theWayThereInWords()
  h.eq(market.compass(0, 1), 'N', 'north')
  h.eq(market.compass(1, 1), 'NE', 'north-east')
  h.eq(market.compass(-1, 0), 'W', 'west')
  h.eq(market.compass(0.1, -1), 'S', 'south')
  h.eq(market.where(347, 0, 1), '350 m N', 'metres')
  h.eq(market.where(2430, 1, 1), '2.4 km NE', 'kilometres')
end

function T.oldProfilesAndDamagedOnes()
  local p = profile.normalize({ money = 10 })
  local ms = market.state(p)
  h.eq(ms.day, 1, 'an old profile: day 1')
  h.eq(type(ms.sites), 'table', 'no markets yet')
  p.market = { day = '4', sites = { test = { { id = 'm1', name = 'A' }, 'junk', { name = 'no id' } } }, got = 5 }
  p = profile.normalize(p)
  ms = market.state(p)
  h.eq(ms.day, 4, 'a day saved as a string')
  h.eq(#ms.sites.test, 1, 'the broken site records dropped')
  h.eq(type(ms.got), 'table', 'the progress repaired')
  for i = 1, market.MAX_SITES + 5 do market.addSite(ms, 'big', { name = 'S' .. i, seen = i }) end
  h.eq(#market.sitesOf(ms, 'big'), market.MAX_SITES, 'only so many remembered')
  h.eq(market.sitesOf(ms, 'big')[1].name, 'S6', 'the longest unvisited forgotten first')
end

return T
