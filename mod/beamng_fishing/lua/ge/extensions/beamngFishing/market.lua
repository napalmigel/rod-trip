-- The fish markets: where the catch is sold and tackle bought, in the world (stalls.lua puts the stalls beside the
-- roads, core.lua says when you are at one). The rules here: what a catch fetches at a stall (its freshness, a bonus
-- for one brought from far away, a town's order it fills), each market's orders for the day, the day itself (the
-- level's clock past midnight), where a roadside buyer goes, which of BeamNG.Earth's real places makes a market, and
-- the way there in words ("2.4 km NE"). The state is the profile's p.market (state() repairs it). Pure: no game
-- globals (tests/test_market.lua).
local M = {}
local freshness = require('beamngFishing/freshness')
local species = require('beamngFishing/species')

M.MARKET_RADIUS = 12        -- m: on foot this close to a stall you are at the market: its shop and its orders open
M.SELL_RADIUS = 6           -- m: the cooler (carried or set down) or a loose fish this close to the stall can be sold
M.FETCH_M = 40              -- m: "bring the cooler here" moves it only this far (caught behind something); farther, you
                            -- go and fetch it (at a market it would skip the drive)
M.AWAY_BONUS_KM = 5         -- km: a fish sold this far from where it was caught fetches more ...
M.AWAY_BONUS = 0.15         -- ... this share more (the drive to a far market pays)
M.SITE_KM = { 1.0, 3.0 }    -- km from where you fish a roadside buyer is put: a short drive, never at the water
M.NEW_SITE_KM = 8           -- km: fishing farther than this from every market you know finds you another
M.APART_KM = 1.0            -- km: two roadside buyers no closer than this
M.MAX_SITES = 40            -- markets remembered per level (the one longest unvisited forgotten first)
M.ORDERS = { 2, 3 }         -- orders a market has each day (least, most)
-- an order's price for each fish that fills it, by how rare the species is (a fresh one asked for: FRESH_EXTRA more)
M.ORDER_MULT = { common = 1.3, uncommon = 1.5, rare = 1.8, legendary = 2.2 }
M.FRESH_EXTRA = 0.1
-- the fish an order wants (least, most), by how rare the species is
M.ORDER_COUNT = { common = { 2, 3 }, uncommon = { 1, 2 }, rare = { 1, 1 }, legendary = { 1, 1 } }
M.DAY_STILL_S = 7200        -- s of play with the level's clock standing still: a new day anyway (the orders change)
M.GRADE_RANK = { Spoiled = 1, Stale = 2, Good = 3, Fresh = 4, Alive = 5 }

-- Roadside buyers' names (a seeded pick: the same buyer at the same place)
M.BUYER_FIRST = { "Hal's", "Marta's", "Old Pete's", "Jonas'", "Rosa's", "Lars'", "Nina's", "Big Tom's", "Ida's",
  "Mo's", "Greta's", "Sam's" }
M.BUYER_LAST = { 'Fish Stall', 'Fresh Fish', 'Fish & Bait', 'Catch Buyer', 'Smokehouse' }

-- BeamNG.Earth's places (Overture's categories; beamngEarth_api.places): what to ask for, and what each kind makes.
-- A category containing the text is that kind of market (the first match wins); one containing an EXCLUDE text is
-- none (a seafood restaurant is no market).
M.PLACE_CATEGORIES = { 'seafood*', 'fish*', 'farmers_market*', 'market*', 'marina*', 'grocery*', 'supermarket*',
  'sporting_goods*', 'food_and_beverage*', 'convenience*' }
M.PLACE_KINDS = {
  { 'seafood', 'Fish market', 3 }, { 'fish_market', 'Fish market', 3 }, { 'fishmonger', 'Fish market', 3 },
  { 'fishing', 'Bait & tackle', 3 }, { 'farmers_market', 'Market', 2 }, { 'marina', 'Marina', 2 },
  { 'market', 'Market', 2 }, { 'grocery', 'Grocer', 1 }, { 'supermarket', 'Grocer', 1 },
}
M.PLACE_EXCLUDE = { 'restaurant', 'chips', 'bar', 'cafe', 'charter' }
-- Overture's basic categories, what BeamNG.Earth's places carry, are coarse: a fly shop is a sporting_goods_store, a
-- supermarket a food_and_beverage_store, a general store a convenience_store (round Mount Shasta, 2026-11-26). In
-- these the name decides: { category, words in the name (any), kind, rank }, the first match wins.
M.PLACE_BY_NAME = {
  { 'sporting_goods', { 'fish', 'fly', 'angl', 'tackle', 'bait', 'outfitter', 'marine' }, 'Bait & tackle', 3 },
  { 'food_and_beverage', { 'fish', 'seafood', 'oyster' }, 'Fish market', 3 },
  { 'food_and_beverage', { 'market', 'grocer', 'food', 'supermarket', 'mercantile' }, 'Grocer', 1 },
  { 'convenience', { 'bait', 'tackle' }, 'Bait & tackle', 3 },
  { 'convenience', { 'market', 'general store', 'grocer', 'mercantile' }, 'General store', 1 },
}
M.PLACE_APART_M = 300       -- m: two places closer than this with the same name are one

------------------------------------------------------------------------------------------
-- seeds

-- A string's hash (the same every run): a seed.
function M.hash(s)
  local h = 5381
  s = tostring(s)
  for i = 1, #s do h = (h * 33 + s:byte(i)) % 4294967296 end
  return h
end

-- A seeded random source: uniform [0, 1), the same sequence for a seed (Park and Miller's).
function M.rng(seed)
  local s = math.floor(tonumber(seed) or 1) % 2147483646 + 1
  return function()
    s = (s * 16807) % 2147483647
    return (s - 1) / 2147483646
  end
end

------------------------------------------------------------------------------------------
-- the state (p.market)

-- p.market repaired and returned: { day, still (s the clock stood), hour (last read), sites = { [level] =
-- { site... } }, got = { [site id] = { day, n = { fish delivered per order } } }, seq }.
function M.state(p)
  local ms = type(p.market) == 'table' and p.market or {}
  p.market = ms
  ms.day = math.max(1, math.floor(tonumber(ms.day) or 1))
  ms.still = tonumber(ms.still) or 0
  ms.hour = tonumber(ms.hour)
  ms.seq = math.max(0, math.floor(tonumber(ms.seq) or 0))
  if type(ms.sites) ~= 'table' then ms.sites = {} end
  if type(ms.got) ~= 'table' then ms.got = {} end
  for level, list in pairs(ms.sites) do
    local keep = {}
    for _, s in ipairs(type(list) == 'table' and list or {}) do
      if type(s) == 'table' and type(s.id) == 'string' and type(s.name) == 'string' then keep[#keep + 1] = s end
    end
    ms.sites[level] = keep
  end
  return ms
end

-- The level's markets (a list, made if there's none).
function M.sitesOf(ms, level)
  level = tostring(level or 'level')
  ms.sites[level] = ms.sites[level] or {}
  return ms.sites[level]
end

-- A new market remembered: its id given (m<n>); over MAX_SITES, the one longest unvisited goes.
function M.addSite(ms, level, site)
  local list = M.sitesOf(ms, level)
  ms.seq = ms.seq + 1
  site.id = site.id or ('m' .. ms.seq)
  site.seen = tonumber(site.seen) or 0
  list[#list + 1] = site
  while #list > M.MAX_SITES do
    local old = 1
    for i, s in ipairs(list) do if (s.seen or 0) < (list[old].seen or 0) then old = i end end
    ms.got[list[old].id] = nil
    table.remove(list, old)
  end
  return site
end

-- The level's clock read again (hour 0..24, or nil: none) after dt s of play. True when a new day began: past
-- midnight, or DAY_STILL_S of play with the clock standing still (or no clock).
function M.tick(ms, hour, dt)
  hour = tonumber(hour)
  local new = hour ~= nil and ms.hour ~= nil and ms.hour - hour > 12
  if hour and ms.hour and math.abs(hour - ms.hour) > 1e-4 then ms.still = 0
  else ms.still = ms.still + (tonumber(dt) or 0) end
  if ms.still >= M.DAY_STILL_S then new = true end
  ms.hour = hour
  if new then ms.day, ms.still = ms.day + 1, 0 end
  return new
end

------------------------------------------------------------------------------------------
-- orders

local function livesIn(kinds, s)
  if type(kinds) ~= 'table' or not next(kinds) then return true end
  for k in pairs(s.kinds) do if kinds[k] then return true end end
  return false
end

-- A market's orders for a day: { { species, name, count, grade ('Fresh' | 'Good': at least), mult, tier } ... },
-- 2 or 3 of them, the same for the same market (its name and id) and day. Only fish of its waters (site.kinds: a set
-- of 'sea', 'lake', 'river'; none: any); the common ones asked for more often, the rare ones paying more.
function M.orders(site, day, list)
  if site.orders then return site.orders end           -- (an event's stand: its own, happenings.lua)
  list = list or species.LIST
  local r = M.rng(M.hash((site.name or '') .. '#' .. (site.id or '') .. '|' .. tostring(day)))
  local pool = {}
  for _, s in ipairs(list) do
    if not s.junk and livesIn(site.kinds, s) then pool[#pool + 1] = s end
  end
  local n = math.min(#pool, M.ORDERS[1] + math.floor(r() * (M.ORDERS[2] - M.ORDERS[1] + 1)))
  local out = {}
  for _ = 1, n do
    local total = 0
    for _, s in ipairs(pool) do total = total + s.weight ^ 0.6 end   -- (flattened: the rare ones turn up too)
    local x, pick = r() * total, #pool
    for i, s in ipairs(pool) do
      x = x - s.weight ^ 0.6
      if x < 0 then pick = i break end
    end
    local s = table.remove(pool, pick)
    local tier = species.tier(s)
    local cnt = M.ORDER_COUNT[tier] or { 1, 1 }
    local fresh = tier ~= 'legendary' and r() < 0.5
    out[#out + 1] = { species = s.id, name = s.name, tier = tier, grade = fresh and 'Fresh' or 'Good',
      count = cnt[1] + math.floor(r() * (cnt[2] - cnt[1] + 1)),
      mult = (M.ORDER_MULT[tier] or 1.3) + (fresh and M.FRESH_EXTRA or 0) }
  end
  return out
end

-- How many fish each of a market's orders has had today: { n per order } (a new day: none yet).
function M.progress(ms, site, day, orders)
  local g = ms.got[site.id]
  if type(g) ~= 'table' or g.day ~= day or type(g.n) ~= 'table' then
    g = { day = day, n = {} }
    ms.got[site.id] = g
  end
  for i = 1, #orders do g.n[i] = tonumber(g.n[i]) or 0 end
  return g.n
end

-- Does a catch fill an order (its species, as fresh as asked or fresher)?
function M.matches(order, c)
  if order.junk then return c.junk == true end          -- (a clean-up's: any rubbish)
  if c.junk or c.id ~= order.species then return false end
  local grade = freshness.grade(c)
  return (M.GRADE_RANK[grade] or 0) >= (M.GRADE_RANK[order.grade] or 9)
end

-- The first order a catch fills that still wants fish (got: the counts so far), or nil.
function M.orderFor(orders, got, c)
  for i, o in ipairs(orders or {}) do
    if (got[i] or 0) < o.count and M.matches(o, c) then return i end
  end
end

------------------------------------------------------------------------------------------
-- prices

-- km between two points: both with lat / lon (BeamNG.Earth: the great circle), else x / y in metres (the same level);
-- nil when it can't be told.
function M.distKm(a, b)
  if not (a and b) then return nil end
  if a.lat and a.lon and b.lat and b.lon then
    local r, p1, p2 = 6371, math.rad(a.lat), math.rad(b.lat)
    local dp, dl = p2 - p1, math.rad(b.lon - a.lon)
    local h = math.sin(dp / 2) ^ 2 + math.cos(p1) * math.cos(p2) * math.sin(dl / 2) ^ 2
    return 2 * r * math.asin(math.min(1, math.sqrt(h)))
  end
  if a.x and a.y and b.x and b.y then return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) / 1000 end
  return nil
end

-- What a catch fetches at a market: { price, base (its freshness price), away (true: brought from AWAY_BONUS_KM or
-- more), order (the order's index it fills, or nil), mult }. km: from where it was caught (nil: not known); order,
-- orderIndex: the order it fills.
function M.quote(c, km, order, orderIndex)
  local base = freshness.price(c)
  local mult = 1
  local away = not c.junk and km ~= nil and km >= M.AWAY_BONUS_KM
  if away then mult = mult * (1 + M.AWAY_BONUS) end
  if order then mult = mult * order.mult end
  return { price = math.floor(base * mult + 0.5), base = base, away = away, order = order and orderIndex or nil,
    mult = mult }
end

-- Quotes for several catches at once, the orders filled in turn (the first two trout fill "2 trout", not all five):
-- list { c... }, kmOf(c) -> km or nil, orders, got (the counts so far: not changed). Returns { quote... } in order.
function M.quoteAll(list, kmOf, orders, got)
  local n, out = {}, {}
  for i, v in ipairs(got or {}) do n[i] = v end
  for k, c in ipairs(list) do
    local oi = orders and M.orderFor(orders, n, c)
    if oi then n[oi] = (n[oi] or 0) + 1 end
    out[k] = M.quote(c, kmOf and kmOf(c) or nil, oi and orders[oi], oi)
  end
  return out
end

------------------------------------------------------------------------------------------
-- where markets go

-- Where to put a roadside buyer: the road spots cands ({ key, x, y, density (roads round it: a town) }) ranked best
-- first. Those SITE_KM from `from` (the ring widened when none are), none within APART_KM of a market in avoid; busy
-- roads (towns) first, shuffled a little by seed (the same each time for the same seed).
function M.rankSites(cands, from, seed, avoid)
  local r = M.rng(seed)
  local rings = { M.SITE_KM, { M.SITE_KM[1] * 0.5, M.SITE_KM[2] * 2 }, { 0.3, 1e9 } }
  for _, ring in ipairs(rings) do
    local out = {}
    for _, c in ipairs(cands) do
      local d = math.sqrt((c.x - from.x) ^ 2 + (c.y - from.y) ^ 2) / 1000
      local free = true
      for _, a in ipairs(avoid or {}) do
        if a.x and math.sqrt((c.x - a.x) ^ 2 + (c.y - a.y) ^ 2) / 1000 < M.APART_KM then free = false break end
      end
      if free and d >= ring[1] and d <= ring[2] then out[#out + 1] = c end
    end
    if #out > 0 then
      table.sort(out, function(a, b) return tostring(a.key) < tostring(b.key) end)
      local score = {}
      for _, c in ipairs(out) do score[c] = (c.density or 1) * (0.7 + 0.6 * r()) end
      table.sort(out, function(a, b)
        if score[a] ~= score[b] then return score[a] > score[b] end
        return tostring(a.key) < tostring(b.key)
      end)
      return out
    end
  end
  return {}
end

-- A roadside buyer's name, from a seed.
function M.buyerName(seed)
  local r = M.rng(seed)
  local a = M.BUYER_FIRST[1 + math.floor(r() * #M.BUYER_FIRST)]
  local b = M.BUYER_LAST[1 + math.floor(r() * #M.BUYER_LAST)]
  return a .. ' ' .. b
end

-- A BeamNG.Earth place's kind of market ('Fish market', 'Grocer', ...) and how good a market it is (3 best), or nil:
-- by its category, or in a coarse one by its name too (PLACE_BY_NAME).
function M.placeKind(category, name)
  category = tostring(category or ''):lower()
  if category == '' then return nil end
  for _, x in ipairs(M.PLACE_EXCLUDE) do if category:find(x, 1, true) then return nil end end
  name = tostring(name or ''):lower()
  for _, k in ipairs(M.PLACE_BY_NAME) do
    if category:find(k[1], 1, true) then
      for _, w in ipairs(k[2]) do
        if name:find(w, 1, true) then return k[3], k[4] end
      end
    end
  end
  for _, k in ipairs(M.PLACE_KINDS) do
    if category:find(k[1], 1, true) then return k[2], k[3] end
  end
end

-- The best markets among BeamNG.Earth's places ({ id, name, category, lat, lon }): named, of a kind we know, the
-- best kind first then the nearest to from ({ lat, lon }), one per name within PLACE_APART_M; at most n.
function M.pickPlaces(places, from, n)
  local cands = {}
  for _, pl in ipairs(places or {}) do
    local label, rank = M.placeKind(pl.category, pl.name)
    if label and type(pl.name) == 'string' and pl.name ~= '' and tonumber(pl.lat) and tonumber(pl.lon) then
      cands[#cands + 1] = { place = pl, label = label, rank = rank, km = M.distKm(from, pl) or 0 }
    end
  end
  table.sort(cands, function(a, b)
    if a.rank ~= b.rank then return a.rank > b.rank end
    if a.km ~= b.km then return a.km < b.km end
    return tostring(a.place.id) < tostring(b.place.id)
  end)
  local out = {}
  for _, c in ipairs(cands) do
    local dup = false
    for _, o in ipairs(out) do
      if o.place.name == c.place.name and (M.distKm(o.place, c.place) or 0) * 1000 < M.PLACE_APART_M then dup = true end
    end
    if not dup then out[#out + 1] = c end
    if #out >= (n or 2) then break end
  end
  return out
end

-- A point km away from (lat, lon) toward bearing (degrees clockwise from north): lat, lon (a roadside buyer's spot on
-- BeamNG.Earth when there's no road known to put it on yet).
function M.offsetGeo(lat, lon, km, bearing)
  local d, b = km / 6371, math.rad(bearing)
  local p1, l1 = math.rad(lat), math.rad(lon)
  local p2 = math.asin(math.sin(p1) * math.cos(d) + math.cos(p1) * math.sin(d) * math.cos(b))
  local l2 = l1 + math.atan2(math.sin(b) * math.sin(d) * math.cos(p1), math.cos(d) - math.sin(p1) * math.sin(p2))
  return math.deg(p2), math.deg(l2)
end

------------------------------------------------------------------------------------------
-- a real shop's building (BeamNG.Earth's footprints): the market is at its walls

M.BUILDING_NEAR_M = 40      -- m: a footprint this close to the shop's point is its building (one round it first)

-- Is (x, y) inside the footprint pts ({ { x, y } ... }, in order round it)?
function M.inPolygon(pts, x, y)
  local inside, n = false, #pts
  local j = n
  for i = 1, n do
    local a, b = pts[i], pts[j]
    if (a[2] > y) ~= (b[2] > y) and x < (b[1] - a[1]) * (y - a[2]) / (b[2] - a[2]) + a[1] then inside = not inside end
    j = i
  end
  return inside
end

-- How far (x, y) is from the footprint's walls (m; 0 inside it), and the nearest point on them (x, y).
function M.toPolygon(pts, x, y)
  local best, bx, by = math.huge, x, y
  local n = #pts
  for i = 1, n do
    local a, b = pts[i], pts[i % n + 1]
    local ex, ey = b[1] - a[1], b[2] - a[2]
    local len2 = ex * ex + ey * ey
    local u = len2 > 1e-12 and math.max(0, math.min(1, ((x - a[1]) * ex + (y - a[2]) * ey) / len2)) or 0
    local px, py = a[1] + ex * u, a[2] + ey * u
    local d = math.sqrt((x - px) ^ 2 + (y - py) ^ 2)
    if d < best then best, bx, by = d, px, py end
  end
  return M.inPolygon(pts, x, y) and 0 or best, bx, by
end

-- The shop's building among BeamNG.Earth's footprints ({ { outline = { { lat, lon } ... }, height } ... }) round its
-- point (lat, lon): the one round the point, else the nearest within BUILDING_NEAR_M; nil if none. Only the shapes
-- are trusted, not their classes or names (BeamNG.Earth may make its buildings differently in another version).
function M.pickBuilding(buildings, lat, lon)
  local k = 111320 * math.cos(math.rad(lat))
  local best, bestD
  for _, b in ipairs(type(buildings) == 'table' and buildings or {}) do
    local pts = {}
    for _, c in ipairs(type(b.outline) == 'table' and b.outline or {}) do
      local la, lo = tonumber(c.lat or c[1]), tonumber(c.lon or c[2])
      if la and lo then pts[#pts + 1] = { (lo - lon) * k, (la - lat) * 111320 } end
    end
    if #pts >= 3 then
      local d = M.toPolygon(pts, 0, 0)
      if d <= M.BUILDING_NEAR_M and (not bestD or d < bestD) then best, bestD = b, d end
    end
  end
  return best, bestD
end

------------------------------------------------------------------------------------------
-- the way there

M.COMPASS = { 'N', 'NE', 'E', 'SE', 'S', 'SW', 'W', 'NW' }

-- The compass point of a direction (dx east, dy north).
function M.compass(dx, dy)
  local deg = math.deg(math.atan2(dx, dy)) % 360
  return M.COMPASS[math.floor((deg + 22.5) / 45) % 8 + 1]
end

-- "350 m N", "2.4 km NE": how far (m) and which way (dx east, dy north).
function M.where(m, dx, dy)
  local dir = (math.abs(dx) + math.abs(dy) > 1e-6) and (' ' .. M.compass(dx, dy)) or ''
  if m < 950 then return string.format('%d m%s', math.floor(m / 10 + 0.5) * 10, dir) end
  return string.format('%.1f km%s', m / 1000, dir)
end

return M
