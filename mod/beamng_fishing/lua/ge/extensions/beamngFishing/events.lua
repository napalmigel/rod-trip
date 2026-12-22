-- Fishing events: a derby at a marina 60 km off, trout just stocked in a lake, a salmon run, a clean-up, a tagged-fish
-- hunt; and a few round the world, each after a real one held there at this time of the year (events_world.lua). They
-- are a reason to drive somewhere: the phone lists them, BeamNG.Earth's map has them, and each has a stand where it's
-- held (happenings.lua is the game's side of all this).
-- An event: { id, type (TYPES), species (nil: any fish), place, town, country, lat, lon (or level: it is anywhere on that
-- one), kind (its water: 'sea' | 'lake' | 'river'), start, stop (os.time), seed, km (from you when it was made), world
-- (its events_world id), real (what it's after), fee, prizes = { first, second, third }, tags (prizes left), heat, done }.
-- A contest is fished in a heat of HEAT_S from when you check in, against nine others whose catches are drawn like yours:
-- the same rules for all, so how many fish you land is what decides. The state is the profile's p.events (normalize).
-- Pure: the random source and the time are passed in (tests/test_events.lua).
local M = {}
local species = require('beamngFishing/species')
local market = require('beamngFishing/market')

M.NEAR = 5                  -- events kept going round you
M.WORLD = 3                 -- and far away
M.RINGS = { { 5, 60 }, { 20, 120 }, { 40, 200 }, { 60, 200 }, { 5, 200 } }  -- km: how far each of the near ones is
M.APART_KM = 12             -- km between two events
M.LEFT_KM = 320             -- km: a near event this far behind you is dropped for one nearer
M.ZONE_M = 3000             -- m round where it's held: water in here is the event's
M.NEAR_H = { 20, 72 }       -- h a near event lasts (real time, whether you play or not)
M.WORLD_H = { 72, 168 }     -- h one far away does
M.HEAT_S = 1200             -- s of play a contest's heat lasts from when you check in
M.BAG = 5                   -- fish that count in a 'bag' contest: your best so many
M.RIVALS = 9
M.RIVAL_CATCH = { derby = { 1, 6 }, bag = { 3, 11 }, count = { 3, 11 } }    -- the fish a rival lands in a heat
M.TAG_CHANCE = 0.09         -- of the fish of its kind in a tagged-fish hunt, how many wear a tag
M.TAGS = 3                  -- tags one hunt can pay you
M.RESULTS = 20              -- results kept

-- what goes on: title ('%s' the fish), weight (how often), water (nil: any), contest (you check in, for a fee), share (of
-- the bites, its fish's), rate (times as many bites), order (what its stand asks for: { count, mult })
M.TYPES = {
  derby = { title = '%s derby', weight = 3, contest = true, share = 0.45, rate = 1.1 },
  bag = { title = '%s open', weight = 2, contest = true, share = 0.45, rate = 1.1 },
  count = { title = '%s marathon', weight = 1.5, contest = true, share = 0.5, rate = 1.2 },
  tagged = { title = 'Tagged %s hunt', lower = true, weight = 1.5, share = 0.5, rate = 1.1 },
  run = { title = '%s run', weight = 2, share = 0.65, rate = 1.6 },
  stocked = { title = '%s stocked', weight = 1.5, share = 0.6, rate = 1.4, water = { lake = true, river = true } },
  bounty = { title = '%s bounty', weight = 1, share = 0.55, rate = 1.1, order = { 12, 2.5 } },
  cleanup = { title = 'Shore clean-up', weight = 1, share = 0.4, rate = 1, order = { 15, 8 } },
}
M.ORDER = { 'derby', 'bag', 'count', 'tagged', 'run', 'stocked', 'bounty', 'cleanup' }
-- which fish an event of a type is about (nil: any that lives there)
M.FOR = {
  run = { salmon = 5, mackerel = 4, mullet = 2, garfish = 3, bream = 2, roach = 2, bass = 1, cod = 2, rtrout = 1 },
  stocked = { rtrout = 5, btrout = 3, carp = 3, pike = 1, zander = 1, grayling = 1, tench = 1, perch = 1 },
  bounty = { carp = 4, wels = 3, pike = 1, chub = 1, zander = 1 },
}
M.SHORT = { perch = 'Perch', bream = 'Bream', carp = 'Carp', pike = 'Pike', salmon = 'Salmon', wels = 'Catfish',
  mackerel = 'Mackerel', mullet = 'Mullet', flounder = 'Flounder', bass = 'Sea bass', bream_s = 'Seabream', cod = 'Cod',
  conger = 'Conger' }

-- the word on it (one by its seed)
M.TEXTS = {
  derby = { 'The heaviest %s wins, whoever lands it.', 'One fish decides it: the heaviest %s of the heat.' },
  bag = { 'Your five best %s on the scales, all together.', 'Five fish count. Keep swapping the small ones out.' },
  count = { 'The most %s landed wins. Size means nothing.', 'Quick hands win this one: every %s counts the same.' },
  tagged = { 'Some %s in here wear a tag. Land one and ring in the number for the prize.' },
  run = { 'The %s are in and biting. It lasts as long as it lasts.', 'Word is out: %s stacked up along the bank.' },
  stocked = { 'The hatchery truck was here. Fresh %s, and they are hungry.', 'A few hundred %s went in this week.' },
  bounty = { 'Too many %s, they eat the rest. Bring yours to the stand: it pays well over the market.' },
  cleanup = { 'Boots, tyres, whatever comes up. The stand pays for every piece you bring out.' },
}

local NAMES = { 'Marta', 'Jonas', 'Dale', 'Ingrid', 'Pete', 'Rosa', 'Tomek', 'Aiko', 'Lars', 'Nina', 'Earl', 'Sofia', 'Oleh',
  'Bruno', 'Hana', 'Walt', 'Greta', 'Mateo', 'Ida', 'Finn', 'June', 'Kofi', 'Vera', 'Luc' }
local INITIALS = 'ABDFGHKLMNPRSTVW'

------------------------------------------------------------------------------------------
-- the state

function M.normalize(p)
  local e = type(p.events) == 'table' and p.events or {}
  local list = {}
  for _, v in ipairs(type(e.list) == 'table' and e.list or {}) do
    local placed = type(v) == 'table' and ((tonumber(v.lat) and tonumber(v.lon)) or type(v.level) == 'string')
    if placed and type(v.id) == 'string' and M.TYPES[v.type] and tonumber(v.stop) and tonumber(v.seed)
      and (v.species == nil or species.byId[v.species]) then
      list[#list + 1] = v
    end
  end
  p.events = { on = e.on == true, map = e.map ~= false, seq = math.max(0, math.floor(tonumber(e.seq) or 0)), list = list,
    results = type(e.results) == 'table' and e.results or {}, pins = type(e.pins) == 'table' and e.pins or {} }
  return p
end

function M.find(ev, id)
  for i, e in ipairs(ev.list) do if e.id == id then return e, i end end
end

------------------------------------------------------------------------------------------
-- where: the waters round the world (waters.tsv, tools/build_waters.py)

-- The waters from km0 to km1 of (lat, lon): { { lat, lon, kind, shore, name, town, km } ... }. text: the file's.
function M.waters(text, lat, lon, km0, km1)
  local out = {}
  local dLat = km1 / 111.2
  local lo, hi = (lat - dLat) * 1e4, (lat + dLat) * 1e4
  for a, b, k, on, name, town in text:gmatch('(%-?%d+)\t(%-?%d+)\t(%a)\t(%d)\t([^\t\n]*)\t([^\t\n]*)') do
    a = tonumber(a)
    if a > hi then break end                           -- (sorted from the south)
    if a >= lo then
      local w = { lat = a / 1e4, lon = tonumber(b) / 1e4 }
      w.km = market.distKm({ lat = lat, lon = lon }, w)
      if w.km >= km0 and w.km <= km1 then
        w.kind, w.shore = k == 's' and 'sea' or (k == 'r' and 'river' or 'lake'), on == '1'
        w.name, w.town = name, town ~= '' and town or nil
        out[#out + 1] = w
      end
    end
  end
  return out
end

-- Where at a water it is held, from what BeamNG.Earth knows round it (api.places' { name, category, lat, lon } ...): the
-- marina, a boat ramp, a pier, else a beach; nil: where the table says.
M.VENUES = { { 'marina', 3 }, { 'boat_launch', 3 }, { 'boat_ramp', 3 }, { 'pier', 2.5 }, { 'harbo', 2.5 }, { 'beach', 2 },
  { 'campground', 1 } }
function M.venue(places, w, maxM)
  local best, score
  for _, pl in ipairs(places or {}) do
    local cat, name = tostring(pl.category or ''):lower(), tostring(pl.name or '')
    for _, v in ipairs(M.VENUES) do
      if cat:find(v[1], 1, true) and name ~= '' and #name <= 44 then
        local m = (market.distKm(w, pl) or 1e9) * 1000
        local s = v[2] - m / 1500
        if m <= maxM and (not score or s > score) then best, score = pl, s end
        break
      end
    end
  end
  return best
end

------------------------------------------------------------------------------------------
-- making them

local function pickOf(r, list, weight)
  local total = 0
  for _, v in ipairs(list) do total = total + weight(v) end
  if total <= 0 then return nil end
  local x = r() * total
  for _, v in ipairs(list) do
    x = x - weight(v)
    if x < 0 then return v end
  end
  return list[#list]
end

function M.fishName(id)
  if not id then return nil end
  return M.SHORT[id] or species.byId[id].name
end
local function round5(x) return math.floor(x / 5 + 0.5) * 5 end

-- The fish an event of a type at a water is about: one that lives there, in that climate.
function M.pickSpecies(type, kind, lat, r)
  local allow = M.FOR[type]
  local list = {}
  for _, e in ipairs((species.candidates({ kind = kind, depth = 6, lat = lat }))) do
    local s = e[1]
    local tier = species.tier(s)
    if not s.junk and tier ~= 'legendary' and (not allow or allow[s.id]) then
      list[#list + 1] = { id = s.id, w = e[2] ^ 0.6 * (allow and allow[s.id] or 1) }
    elseif allow and allow[s.id] and not s.junk then
      list[#list + 1] = { id = s.id, w = allow[s.id] }
    end
  end
  local got = pickOf(r, list, function(v) return v.w end)
  return got and got.id or nil
end

local TIER_N = { common = 0, uncommon = 1, rare = 2, legendary = 3 }

-- What a contest pays (first, second, third) and costs: more for a rare fish, and for a long drive.
function M.purse(e)
  local s = e.species and species.byId[e.species]
  local base = 90 + 35 * (s and TIER_N[species.tier(s)] or 0) + math.min(200, (tonumber(e.km) or 0) * 0.8)
  local first = round5(base * (e.world and 1.4 or 1))
  return { first, round5(first * 0.5), round5(first * 0.25) }, math.max(5, round5(first * 0.1))
end

-- An event's title and its line, for the phone.
function M.titleOf(e)
  local t = M.TYPES[e.type]
  local n = M.fishName(e.species) or 'Fishing'
  return (t.title:format(t.lower and n:lower() or n))
end
function M.textOf(e)
  local list = M.TEXTS[e.type]
  local n = e.species and M.fishName(e.species):lower() or 'fish'
  return (list[1 + e.seed % #list]:gsub('%%s', n))
end

local function finish(ev, e, now, r, hours)
  ev.seq = ev.seq + 1
  e.id = 'e' .. ev.seq
  e.seed = math.floor(r() * 1e6)
  e.start = now
  e.stop = now + math.floor((hours[1] + r() * (hours[2] - hours[1])) * 3600)
  if M.TYPES[e.type].contest then e.prizes, e.fee = M.purse(e) end
  if e.type == 'tagged' then e.prize, e.tags = 10 * math.floor(12 + r() * 14), M.TAGS end
  ev.list[#ev.list + 1] = e
  return e
end

-- A type for a water, one not going on yet if there is one.
local function pickType(ev, kind, r)
  local on = {}
  for _, e in ipairs(ev.list) do if not e.world then on[e.type] = true end end
  local list = {}
  for _, id in ipairs(M.ORDER) do
    local t = M.TYPES[id]
    if not t.water or t.water[kind] then list[#list + 1] = id end
  end
  return pickOf(r, list, function(id) return M.TYPES[id].weight * (on[id] and 0.05 or 1) end)
end

local function apart(ev, w)
  for _, e in ipairs(ev.list) do
    if e.lat and (market.distKm(e, w) or 1e9) < M.APART_KM then return false end
  end
  return true
end

-- What has ended, or was left far behind, goes (never one whose heat is on). here: { lat, lon } or { level }. Returns the
-- ids gone.
function M.prune(ev, here, now)
  local keep, gone = {}, {}
  for _, e in ipairs(ev.list) do
    local over = now >= e.stop and not e.heat
    if not over and not e.heat and not e.world and here then
      if e.level then over = here.level ~= nil and here.level ~= e.level
      elseif here.lat then over = (market.distKm(here, e) or 0) > M.LEFT_KM end
    end
    if over then gone[#gone + 1] = e.id else keep[#keep + 1] = e end
  end
  ev.list = keep
  return gone
end

-- New ones where some are missing. waters(km0, km1): M.waters' list round you, or nil (off BeamNG.Earth: then two that
-- are anywhere on the level); world: events_world's list; month: 1..12. Returns the new events.
function M.fill(ev, here, now, month, waters, world, r)
  local made = {}
  if here and here.level then
    local n = 0
    for _, e in ipairs(ev.list) do if e.level == here.level then n = n + 1 end end
    for i = n + 1, 2 do
      local type = i == 1 and ({ 'derby', 'bag', 'count' })[1 + math.floor(r() * 3)] or 'cleanup'
      made[#made + 1] = finish(ev, { type = type, level = here.level, place = 'Anywhere on this map', km = 0 }, now, r, M.NEAR_H)
    end
    return made
  end
  if not (here and here.lat) then return made end
  local taken = {}
  local near = 0
  for _, e in ipairs(ev.list) do
    if not e.world then
      near = near + 1
      -- (the ring it fills: the first that holds it and isn't filled)
      local km = market.distKm(here, e) or 0
      for i, ring in ipairs(M.RINGS) do
        if not taken[i] and km >= ring[1] and km <= ring[2] then taken[i] = true break end
      end
    end
  end
  for i, ring in ipairs(M.RINGS) do
    if near >= M.NEAR then break end
    if not taken[i] then
      local list = {}
      for _, w in ipairs(waters and waters(ring[1], ring[2]) or {}) do if apart(ev, w) then list[#list + 1] = w end end
      local w = pickOf(r, list, function(v) return v.shore and 4 or 1 end)
      local type = w and pickType(ev, w.kind, r)
      local sp = type and type ~= 'cleanup' and M.pickSpecies(type, w.kind, w.lat, r) or nil
      if w and not sp and type ~= 'cleanup' then type = 'derby' sp = M.pickSpecies('derby', w.kind, w.lat, r) end
      if w then
        near = near + 1
        made[#made + 1] = finish(ev, { type = type, species = sp, kind = w.kind, lat = w.lat, lon = w.lon, place = w.name,
          town = w.town, shore = w.shore, km = math.floor(w.km + 0.5) }, now, r, M.NEAR_H)
      end
    end
  end
  local far, on = 0, {}
  for _, e in ipairs(ev.list) do if e.world then far = far + 1 on[e.world] = true end end
  while far < M.WORLD do
    local list = {}
    for _, w in ipairs(world or {}) do
      local season = false
      for _, m in ipairs(w.months) do if m == month then season = true end end
      if season and not on[w.id] and (market.distKm(here, w) or 0) > 200 then list[#list + 1] = w end
    end
    local w = pickOf(r, list, function() return 1 end)
    if not w then break end
    on[w.id], far = true, far + 1
    made[#made + 1] = finish(ev, { type = w.type, species = w.type ~= 'cleanup' and w.species or nil, kind = w.kind,
      lat = w.lat, lon = w.lon, place = w.place, country = w.country, world = w.id, real = w.real, as = w.as, shore = true,
      km = math.floor(market.distKm(here, w) + 0.5) }, now, r, M.WORLD_H)
  end
  return made
end

------------------------------------------------------------------------------------------
-- at one

-- Is (lat, lon) (or a level's name) at the event?
function M.within(e, here)
  if not here then return false end
  if e.level then return here.level == e.level end
  if not here.lat then return false end
  return (market.distKm(e, here) or 1e9) * 1000 <= M.ZONE_M
end

-- The event you are at (a heat on first), or nil.
function M.at(ev, here)
  local got
  for _, e in ipairs(ev.list) do
    if M.within(e, here) and (e.heat or not got) then got = e end
  end
  return got
end

-- What it does to the bites there, for species.lua's ctx.event: { share = { [species] = of the bites }, rate }.
function M.effect(e)
  local t = M.TYPES[e.type]
  if e.type == 'cleanup' then return { share = { boot = t.share * 0.65, tyre = t.share * 0.35 }, rate = t.rate } end
  return { share = e.species and { [e.species] = t.share } or {}, rate = t.rate }
end

-- What its stand asks for (market.lua's orders).
function M.orders(e)
  local o = M.TYPES[e.type].order
  if not o then return {} end
  if e.type == 'cleanup' then
    return { { species = 'boot', name = 'Rubbish from the water', count = o[1], grade = 'Any', mult = o[2], tier = 'junk', junk = true } }
  end
  local s = species.byId[e.species]
  return { { species = s.id, name = s.name, count = o[1], grade = 'Good', mult = o[2], tier = species.tier(s) } }
end

-- A fish landed at a tagged-fish hunt: its prize if it wears a tag, else nil.
function M.tag(e, c, r)
  if e.type ~= 'tagged' or c.junk or c.id ~= e.species or (e.tags or 0) <= 0 then return nil end
  if r() >= M.TAG_CHANCE then return nil end
  e.tags = e.tags - 1
  return e.prize
end

------------------------------------------------------------------------------------------
-- a contest

function M.isContest(e) return M.TYPES[e.type].contest == true end

-- Can you check in? true, or false and why. money: yours.
function M.canJoin(e, here, money, now)
  if not M.isContest(e) then return false, 'Nothing to check in for' end
  if e.done then return false, 'You have fished your heat' end
  if e.heat then return false, 'You are checked in' end
  if now >= e.stop then return false, 'It is over' end
  if not M.within(e, here) then return false, 'Check in where it is held' end
  if (tonumber(money) or 0) < e.fee then return false, 'The entry is $' .. e.fee end
  return true
end

function M.join(e) e.heat = { t = 0, mine = {} } end

-- Does a catch count? c: { id, kg, junk }.
function M.counts(e, c) return not c.junk and (e.species == nil or c.id == e.species) end

-- A fish's score alone, and many fish's (kg: a list).
local function total(e, kgs)
  if e.type == 'count' then return #kgs end
  table.sort(kgs, function(a, b) return a > b end)
  if e.type == 'derby' then return kgs[1] or 0 end
  local sum = 0
  for i = 1, math.min(M.BAG, #kgs) do sum = sum + kgs[i] end
  return sum
end

-- The others in it: { { name, fish = { { t (0..1 of the heat), kg } ... } } ... }, the same for the same event.
function M.rivals(e)
  local r = market.rng(e.seed + 17)
  local pool = {}
  if e.species then pool = { species.byId[e.species] }
  else
    for _, c in ipairs((species.candidates({ kind = e.kind or 'lake', depth = 4 }))) do
      if not c[1].junk then pool[#pool + 1] = c[1] end
    end
  end
  local names, out = {}, {}
  for i, n in ipairs(NAMES) do names[i] = n end
  local range = M.RIVAL_CATCH[e.type]
  for _ = 1, M.RIVALS do
    local k = 1 + math.floor(r() * #INITIALS)
    local v = { name = table.remove(names, 1 + math.floor(r() * #names)) .. ' ' .. INITIALS:sub(k, k) .. '.', fish = {} }
    for _ = 1, range[1] + math.floor(r() * (range[2] - range[1] + 1)) do
      local s = pickOf(r, pool, function(x) return x.weight end)
      local kg = math.exp(species.triangular(math.log(s.kg[1]), math.log(s.kg[2]), math.log(s.kg[3]), r()))
      v.fish[#v.fish + 1] = { r(), math.floor(kg * 1000 + 0.5) / 1000 }
    end
    out[#out + 1] = v
  end
  return out
end

-- The table now: { { name, score, me } ... } the best first (yours ahead of an equal one's, with a score), and your place.
function M.standings(e)
  local h = e.heat or e.done or { t = 0, mine = {} }
  local at = e.done and 1 or math.min(1, h.t / M.HEAT_S)
  local rows = {}
  for _, v in ipairs(M.rivals(e)) do
    local kgs = {}
    for _, f in ipairs(v.fish) do if f[1] <= at then kgs[#kgs + 1] = f[2] end end
    rows[#rows + 1] = { name = v.name, score = total(e, kgs) }
  end
  local mine = {}
  for i, kg in ipairs(h.mine or {}) do mine[i] = kg end
  rows[#rows + 1] = { name = 'You', me = true, score = total(e, mine) }
  table.sort(rows, function(a, b)
    if a.score ~= b.score then return a.score > b.score end
    if a.me or b.me then return a.me == true and a.score > 0 or (b.me == true and b.score == 0) end
    return a.name < b.name
  end)
  local place
  for i, row in ipairs(rows) do if row.me then place = i end end
  return rows, place
end

-- A fish landed: taken into the heat if it counts. Returns your place after it, or nil (it doesn't count).
function M.score(e, c)
  if not (e.heat and M.counts(e, c)) then return nil end
  e.heat.mine[#e.heat.mine + 1] = c.kg
  local _, place = M.standings(e)
  return place
end

-- dt s of play gone by. At the heat's end: { place, prize, score, fish } (and it's kept in ev.results), else nil.
function M.tick(ev, e, dt, now)
  local h = e.heat
  if not h then return nil end
  h.t = h.t + dt
  if h.t < M.HEAT_S then return nil end
  h.t = M.HEAT_S
  local rows, place = M.standings(e)
  local score = rows[place].score
  local prize = score > 0 and e.prizes[place] or 0
  e.done = { t = h.t, mine = h.mine, place = place, prize = prize }
  e.heat = nil
  table.insert(ev.results, 1, { title = M.titleOf(e), where = e.place, place = place, of = #rows, score = score,
    count = e.type == 'count' or nil, prize = prize, time = now })
  while #ev.results > M.RESULTS do table.remove(ev.results) end
  return { place = place, prize = prize, score = score, fish = #h.mine }
end

function M.ordinal(n)
  local t = n % 100
  if t >= 11 and t <= 13 then return n .. 'th' end
  return n .. (({ 'st', 'nd', 'rd' })[n % 10] or 'th')
end

-- "2 days", "5 h", "40 min": how long s is, roughly.
function M.lasts(s)
  if s >= 36 * 3600 then return math.floor(s / 86400 + 0.5) .. ' days' end
  if s >= 5400 then return math.floor(s / 3600 + 0.5) .. ' h' end
  return math.max(1, math.floor(s / 60 + 0.5)) .. ' min'
end

return M
