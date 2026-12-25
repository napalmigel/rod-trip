-- events.lua: which fishing events there are, what they do to the bites, and how a contest is decided.
local events = require('beamngFishing/events')
local world = require('beamngFishing/events_world')
local species = require('beamngFishing/species')
local market = require('beamngFishing/market')
local profile = require('beamngFishing/profile')
local gear = require('beamngFishing/gear')
local h = require('helpers')
local T = {}

local HERE = { lat = 41.7363, lon = -122.6303 }     -- (I-5, north of Mount Shasta)
local NOW = 1782000000

local function watersFile()
  local dir = package.path:match('^([^;]-)%?%.lua')
  local f = assert(io.open(dir .. 'beamngFishing/waters.tsv', 'rb'))
  local s = f:read('*a')
  f:close()
  return s
end
local TEXT = watersFile()

local function filled(seed, month, here)
  here = here or HERE
  local p = events.normalize({})
  local all = events.waters(TEXT, here.lat, here.lon, 0, 200)
  local function waters(a, b)
    local out = {}
    for _, w in ipairs(all) do if w.km >= a and w.km <= b then out[#out + 1] = w end end
    return out
  end
  events.fill(p.events, here, NOW, month or 12, waters, world, h.rng(seed))
  return p.events, waters
end

function T.theWatersOfTheWorld()
  local last, n = -1e9, 0
  for line in TEXT:gmatch('[^\n]+') do
    local a, b, kind, on, name = line:match('^(%-?%d+)\t(%-?%d+)\t([slr])\t([01])\t([^\t]+)\t[^\t]*$')
    assert(a, 'a line it can read: ' .. line)
    a, b = tonumber(a), tonumber(b)
    assert(a >= last and math.abs(a) <= 9e5 and math.abs(b) <= 18e5, 'sorted, on the globe: ' .. line)
    last, n = a, n + 1
  end
  assert(n > 10000, 'enough of them')
  local near = events.waters(TEXT, HERE.lat, HERE.lon, 0, 200)
  assert(#near >= 20, 'some round Mount Shasta: ' .. #near)
  local marina
  for _, w in ipairs(near) do
    assert(w.km <= 200 and #w.name > 0, 'in reach')
    if w.name == 'Shasta Marina' then marina = w end
  end
  assert(marina and marina.kind == 'lake' and marina.shore and marina.km > 80 and marina.km < 130, 'one we know')
  h.eq(#events.waters(TEXT, HERE.lat, HERE.lon, 0, 1), 0, 'none on the motorway')
end

function T.someNearSomeFar()
  local kinds = {}
  for seed = 1, 60 do
    local ev = filled(seed)
    local near, far, close = 0, 0, false
    for i, e in ipairs(ev.list) do
      local km = market.distKm(HERE, e)
      if e.world then
        far = far + 1
        assert(km > 200, 'far away')
        assert(e.real and e.country, 'after a real one')
      else
        near = near + 1
        assert(km >= 5 and km <= 200, 'in reach: ' .. km)
        if km <= 60 then close = true end
        for j, o in ipairs(ev.list) do
          if j ~= i and not o.world then assert(market.distKm(e, o) >= events.APART_KM, 'apart') end
        end
      end
      kinds[e.type] = (kinds[e.type] or 0) + 1
      assert((e.species ~= nil) == (e.type ~= 'cleanup'), 'a fish it is about')
      assert(#events.titleOf(e) > 3 and #events.textOf(e) > 10 and not events.textOf(e):find('%%'), 'in words')
      assert(e.stop > NOW + 18 * 3600 and e.stop <= NOW + 170 * 3600, 'for days')
      if events.isContest(e) then
        assert(e.prizes[1] > e.prizes[2] and e.prizes[2] > e.prizes[3] and e.prizes[3] >= 5, 'three prizes')
        assert(e.fee >= 5 and e.fee * 5 < e.prizes[1], 'worth the entry')
      end
    end
    h.eq(near, events.NEAR, 'near ones, seed ' .. seed)
    h.eq(far, events.WORLD, 'far ones')
    assert(close, 'one within an hour')
  end
  for _, id in ipairs(events.ORDER) do assert(kinds[id], 'every kind turns up: ' .. id) end
end

function T.inSeason()
  local n = {}
  for m = 1, 12 do n[m] = 0 end
  local ids = {}
  for _, w in ipairs(world) do
    assert(not ids[w.id], 'its own id: ' .. w.id)
    ids[w.id] = true
    assert(events.TYPES[w.type], w.id .. ': a type')
    assert(w.type == 'cleanup' or species.byId[w.species], w.id .. ': a fish of the game')
    assert(math.abs(w.lat) < 72 and math.abs(w.lon) <= 180 and #w.real > 20 and #w.real < 160, w.id)
    assert(w.kind == 'sea' or w.kind == 'lake' or w.kind == 'river', w.id .. ': a water')
    for _, m in ipairs(w.months) do n[m] = n[m] + 1 end
  end
  for m = 1, 12 do assert(n[m] >= 3, 'some in month ' .. m .. ': ' .. n[m]) end
  for m = 1, 12 do
    for _, e in ipairs((filled(m, m)).list) do
      if e.world then
        local w
        for _, x in ipairs(world) do if x.id == e.world then w = x end end
        local ok = false
        for _, x in ipairs(w.months) do ok = ok or x == m end
        assert(ok, w.id .. ' in month ' .. m)
      end
    end
  end
end

function T.endedOrLeftBehind()
  local ev = filled(3)
  h.eq(#events.prune(ev, HERE, NOW + 60), 0, 'all go on')
  local gone = events.prune(ev, { lat = 48.86, lon = 2.35 }, NOW + 60)      -- (off to Paris)
  h.eq(#gone, events.NEAR, 'the near ones are left behind')
  for _, e in ipairs(ev.list) do assert(e.world, 'the far ones stay') end
  h.eq(#events.prune(ev, HERE, NOW + 200 * 3600), events.WORLD, 'over')
  local one = filled(4)
  one.list[1].heat = { t = 5, mine = {} }
  events.prune(one, HERE, NOW + 1e7)
  h.eq(#one.list, 1, 'never one you are fishing')
end

function T.offBeamNGEarth()
  local p = events.normalize({})
  local here = { level = 'italy' }
  h.eq(#events.fill(p.events, here, NOW, 6, nil, world, h.rng(1)), 2, 'two on the level')
  h.eq(#events.fill(p.events, here, NOW, 6, nil, world, h.rng(1)), 0, 'and no more')
  assert(events.isContest(p.events.list[1]) and p.events.list[2].type == 'cleanup', 'a contest and a clean-up')
  assert(events.within(p.events.list[1], here) and not events.within(p.events.list[1], { level = 'utah' }), 'anywhere on it')
  h.eq(#events.prune(p.events, { level = 'utah' }, NOW + 1), 2, 'gone on another level')
end

function T.itsFishBite()
  local worm = gear.bait('worm')
  for _, c in ipairs({ { 'run', 'salmon', 'river' }, { 'derby', 'cod', 'river' }, { 'stocked', 'rtrout', 'lake' } }) do
    local e = { type = c[1], species = c[2], seed = 1 }
    local ctx = { kind = c[3], depth = 1, hour = 13, lat = 30, event = events.effect(e) }
    local list, total = species.candidates(ctx)
    local w = 0
    for _, x in ipairs(list) do if x[1].id == c[2] then w = w + x[2] end end
    h.near(w / total, events.TYPES[c[1]].share, 0.01, c[2] .. "'s share, in any depth and water")
    assert(species.activity(ctx) > species.activity({ kind = c[3], depth = 1, hour = 13, lat = 30 }), 'and more bites')
    ctx.bait = worm
    list, total = species.candidates(ctx)
    assert(total > 0 and species.pick(ctx, h.rng(2)), 'with a bait')
  end
  local junk, n = 0, 4000
  local r = h.rng(5)
  local ctx = { kind = 'lake', depth = 4, hour = 13, event = events.effect({ type = 'cleanup', seed = 1 }) }
  for _ = 1, n do if species.pick(ctx, r).junk then junk = junk + 1 end end
  h.near(junk / n, events.TYPES.cleanup.share, 0.04, 'rubbish at a clean-up')
  local plain = { kind = 'lake', depth = 4, hour = 13 }
  local a, b = species.candidates(plain)
  assert(#a > 5 and b > 0, 'nothing changes without one')
end

-- Someone fair at it lands a fish every 70 s, HEAT_S / 70 in a heat: they win now and then, and are among the prizes
-- often enough to come back.
function T.aFairContest()
  for _, c in ipairs({ { 'derby', 'perch' }, { 'derby', 'carp' }, { 'bag', 'roach' }, { 'count', 'mackerel' }, { 'derby', nil } }) do
    local r = h.rng(11)
    local first, podium, n = 0, 0, 500
    for i = 1, n do
      local e = { type = c[1], species = c[2], kind = c[2] == 'mackerel' and 'sea' or 'lake', seed = i * 7919, prizes = { 100, 50, 25 } }
      events.join(e)
      local ctx = { kind = e.kind, depth = 4, hour = 10, event = events.effect(e) }
      for _ = 1, math.floor(events.HEAT_S / 70) do events.score(e, species.pick(ctx, r)) end
      e.heat.t = events.HEAT_S
      local _, place = events.standings(e)
      if place == 1 then first = first + 1 end
      if place <= 3 then podium = podium + 1 end
    end
    local what = c[1] .. ' ' .. tostring(c[2])
    assert(first / n > 0.05 and first / n < 0.55, what .. ': won ' .. first / n)
    assert(podium / n > 0.2 and podium / n < 0.9, what .. ': in the prizes ' .. podium / n)
  end
end

function T.aHeat()
  local ev = events.normalize({}).events
  local e = { id = 'e1', type = 'derby', species = 'perch', kind = 'lake', lat = 41, lon = -122, place = 'Shasta Marina',
    seed = 42, start = NOW, stop = NOW + 3600, km = 90 }
  e.prizes, e.fee = events.purse(e)
  ev.list[1] = e
  local at = { lat = 41.01, lon = -122 }
  local ok, why = events.canJoin(e, { lat = 42, lon = -122 }, 500, NOW)
  assert(not ok and why:find('at the event'), 'only there')
  ok, why = events.canJoin(e, at, 1, NOW)
  assert(not ok and why:find('%$'), 'the entry')
  assert(events.canJoin(e, at, 500, NOW), 'in')
  events.join(e)
  assert(not events.canJoin(e, at, 500, NOW), 'once')
  local rows, place = events.standings(e)
  h.eq(#rows, events.RIVALS + 1)
  h.eq(place, #rows, 'last with nothing')
  h.eq(events.score(e, { id = 'carp', kg = 9 }), nil, 'another fish does not count')
  h.eq(events.score(e, { id = 'boot', junk = true, kg = 1 }), nil, 'nor a boot')
  h.eq(events.score(e, { id = 'perch', kg = 1.99 }), 1, 'a huge perch leads')
  h.eq(events.score(e, { id = 'perch', kg = 0.1 }), 1, 'and a small one takes nothing away')
  h.eq(events.tick(ev, e, 100, NOW), nil, 'on it goes')
  local again = events.standings(e)
  h.eq(again[2].name, (events.standings(e))[2].name, 'the same others each time')
  local res = events.tick(ev, e, events.HEAT_S, NOW)
  assert(res and res.place == 1 and res.prize == e.prizes[1] and res.fish == 2, 'won')
  assert(e.heat == nil and e.done.place == 1, 'done')
  h.eq(ev.results[1].title, 'Perch derby')
  h.eq(events.tick(ev, e, 10, NOW), nil, 'once only')
  assert(not events.canJoin(e, at, 500, NOW), 'no second heat')
end

function T.fiveBestInABag()
  local e = { type = 'bag', species = 'roach', kind = 'lake', seed = 9 }
  events.join(e)
  for _, kg in ipairs({ 0.1, 0.5, 0.2, 0.3, 0.4, 0.6 }) do events.score(e, { id = 'roach', kg = kg }) end
  local rows, place = events.standings(e)
  h.near(rows[place].score, 2.0, 1e-9, 'the smallest left out')
end

function T.tagsAndStands()
  local e = { type = 'tagged', species = 'bass', seed = 1, prize = 200, tags = 2 }
  local always, never = function() return 0 end, function() return 0.99 end
  h.eq(events.tag(e, { id = 'bass' }, never), nil)
  h.eq(events.tag(e, { id = 'cod' }, always), nil, 'its fish only')
  h.eq(events.tag(e, { id = 'bass' }, always), 200)
  h.eq(events.tag(e, { id = 'bass' }, always), 200)
  h.eq(events.tag(e, { id = 'bass' }, always), nil, 'no tags left')
  local site = { orders = events.orders({ type = 'cleanup', seed = 1 }) }
  local boot = { id = 'boot', junk = true, value = 1, kg = 0.7 }
  h.eq(market.orders(site, 5), site.orders, 'the stand asks for its own')
  h.eq(market.orderFor(site.orders, { 0 }, boot), 1, 'rubbish')
  h.eq(market.orderFor(site.orders, { 0 }, { id = 'carp', kg = 2, value = 10 }), nil, 'no fish')
  assert(market.quoteAll({ boot }, nil, site.orders, { 0 })[1].price >= 8, 'and pays for it')
  h.eq(#events.orders({ type = 'derby', species = 'cod', seed = 1 }), 0)
  h.eq(events.orders({ type = 'bounty', species = 'carp', seed = 1 })[1].species, 'carp')
end

function T.whereAtTheWater()
  local w = { lat = 41, lon = -122 }
  local near = { name = 'North Marina', category = 'marina', lat = 41.005, lon = -122 }
  local list = { { name = 'Beach Diner', category = 'restaurant', lat = 41, lon = -122 },
    { name = 'Sandy Beach', category = 'beach', lat = 41.004, lon = -122 }, near,
    { name = 'Far Marina', category = 'marina', lat = 41.3, lon = -122 } }
  h.eq(events.venue(list, w, 3000), near, 'the marina in reach')
  h.eq(events.venue(list, w, 100), nil, 'none so near')
  h.eq(events.venue(nil, w, 3000), nil)
end

function T.oldSaves()
  local p = profile.normalize({ money = 5 })
  h.eq(p.events.on, false, 'not before the phone shows them')
  h.eq(p.events.map, true)
  p = profile.normalize({ events = { on = true, list = { { id = 'e1', type = 'derby', species = 'nessie', lat = 1, lon = 1, stop = 1,
    seed = 1 }, { type = 'derby' }, 7, { id = 'e2', type = 'run', species = 'cod', lat = 1, lon = 1, stop = 9, seed = 1 } } } })
  h.eq(#p.events.list, 1, 'only what makes sense')
  h.eq(events.ordinal(1) .. events.ordinal(2) .. events.ordinal(3) .. events.ordinal(11), '1st2nd3rd11th')
  h.eq(events.lasts(40 * 3600), '2 days')
  h.eq(events.lasts(5 * 3600), '5 h')
end

return T
