-- The world of a trip: the same seed the same wrecks and finds, spread out, something worth having in each; the tables; a find taken is the bag's, one left is nobody's.
require('stubs')
local world = require('beamngFishing/trip/world')
local wrecks = require('beamngFishing/trip/wrecks')
local finds = require('beamngFishing/trip/finds')
local profile = require('beamngFishing/profile')
local h = require('helpers')
local T = {}

-- a country: verges every 60 m along a 12 km road, a station, three yards, four barns, a camp
local function country()
  local out = {}
  for i = 0, 200 do
    local x = i * 60
    out[#out + 1] = { id = 'v' .. i, kind = i % 25 == 0 and 'end' or 'roadside', x = x, y = 6, z = 0, dx = 1, dy = 0, car = true, site = 'c' .. math.floor(x / 320) }
  end
  for k, kind in ipairs({ 'station', 'yard', 'yard', 'yard', 'barn', 'barn', 'barn', 'barn', 'camp' }) do
    local cx = k * 1300
    for i = 1, 30 do
      out[#out + 1] = { id = 'n' .. k .. '_' .. i, kind = kind, x = cx + (i % 6) * 2, y = 60 + math.floor(i / 6) * 2, z = 0, dx = 0, dy = 1, site = 's' .. k, inside = i % 2 == 0 }
      if i % 5 == 0 then out[#out + 1] = { id = 'b' .. k .. '_' .. i, kind = kind, x = cx + i * 2, y = 90, z = 0, dx = 1, dy = 0, car = true, site = 's' .. k } end
    end
  end
  return out
end

local function sig(W, F)
  local s = {}
  for _, w in ipairs(W) do s[#s + 1] = w.id .. w.model .. w.state .. table.concat(w.off, ',') .. w.good end
  for _, f in ipairs(F) do s[#s + 1] = f.id .. tostring(f.thing.id or f.thing.unit) end
  table.sort(s)
  return table.concat(s, ';')
end

-- A Bolide can't bear our dents: none has crashed.
function T.noDentedBolide()
  local wrecks = require('beamngFishing/trip/wrecks')
  local n, more = 0, wrecks.more
  wrecks.more = { { model = 'bolide', name = 'Civetta Bolide', years = { 1978, 1991 }, other = true } }
  for seed = 1, 400 do
    local rec = wrecks.make(seed, { id = 'r' .. seed, kind = 'roadside', x = 0, y = 0, z = 0, dx = 0, dy = 1 }, 'utah', nil, { model = 'bolide', plain = true })
    if rec then n = n + 1 assert(rec.state ~= 'crashed' and #rec.dress.hits == 0, rec.state) h.eq(rec.how, wrecks.WORDS[rec.state]) end
  end
  wrecks.more = more
  h.eq(n, 400)
end

-- A loose part is off a car that stands about, not off one whose files nobody has read yet (half a second in one frame); what you look for stays what it is.
function T.partsOffCarsThatStandAbout()
  local r = require('beamngFishing/trip/wrecks').dice
  local here, t = { 'bastion', 'covet', 'etk800', 'pickup' }, { kind = 'part', unit = 'radiator', model = 'moonhawk', cond = 0.6, config = 'base' }
  local n = world.offOneHere({ id = 'f1' }, t, here, {}, {}, r(1, 'f1'))
  assert(n and n.model ~= 'moonhawk' and n.unit == 'radiator' and n.cond) h.eq(t.model, 'moonhawk', 'the plan itself is left alone')
  h.eq(world.offOneHere({ id = 'f1' }, t, here, { moonhawk = true }, {}, r(1, 'f1')), nil, 'read already')
  h.eq(world.offOneHere({ id = 'f1' }, t, here, {}, { moonhawk = true }, r(1, 'f1')), nil, 'you look for one')
  h.eq(world.offOneHere({ id = 'f1', by = 'w1' }, t, here, {}, {}, r(1, 'f1')), nil, 'it lies by its car')
  h.eq(world.offOneHere({ id = 'f1', wanted = 'x' }, t, here, {}, {}, r(1, 'f1')), nil)
  h.eq(world.offOneHere({ id = 'f1' }, t, { 'covet' }, {}, {}, r(1, 'f1')), nil, 'too few of them')
  h.eq(world.offOneHere({ id = 'f1' }, { kind = 'part', unit = 'hood', model = 'covet' }, here, {}, {}, r(1, 'f1')), nil)
end

-- One you were told of waits for its place to be free: it's never sent elsewhere.
function T.whoMayStandElsewhere()
  local a, b = { id = 'w1' }, { id = 'w2', note = { about = 'w1' } }
  local s = { seen = {}, wrecks = { w1 = a, w2 = b } }
  h.eq(world.mayGo(b, s), true) h.eq(world.mayGo(a, s), false, 'a note names it')
  b.note = false
  h.eq(world.mayGo(a, s), true) a.told = true h.eq(world.mayGo(a, s), false) a.told, a.wanted = nil, 'x' h.eq(world.mayGo(a, s), false) a.wanted, s.seen.w1 = nil, 5 h.eq(world.mayGo(a, s), false)
end

function T.theSameSeedTheSameWorld()
  local o = { level = 'utah', from = { x = 1000, y = 0 } }
  local W, F = world.plan(7, country(), o)
  local back = {}
  for _, p in ipairs(country()) do table.insert(back, 1, p) end        -- (given in another order)
  h.eq(sig(world.plan(7, back, o)), sig(W, F), 'the same')
  assert(sig(world.plan(8, country(), o)) ~= sig(W, F), 'another seed, another world')
  assert(#W >= 12 and #W <= 45, '12 km and nine sites hold a couple of dozen wrecks: ' .. #W)
  assert(#F >= 20 and #F <= 3 * #W + 40, 'finds, two or three by a wreck and a few at each building: ' .. #F .. ' by ' .. #W)
  local ids = {}
  for _, x in ipairs(W) do assert(not ids[x.id], 'one record a wreck') ids[x.id] = true end
  for _, x in ipairs(F) do assert(not ids[x.id]) ids[x.id] = true end
end

function T.spreadOut()
  for seed = 1, 20 do
    local W, F = world.plan(seed, country(), { level = 'utah', from = { x = 1000, y = 0 } })
    local near
    for i, a in ipairs(W) do
      near = near or (math.abs(a.place.x - 1000) < world.FIRST_M and a.place.y == 6)
      for k = i + 1, #W do
        local b = W[k]
        local d = math.sqrt((a.place.x - b.place.x) ^ 2 + (a.place.y - b.place.y) ^ 2)
        assert(d > (a.place.site == b.place.site and world.APART_SITE or world.APART), 'too near: ' .. d)
      end
    end
    assert(near, 'the first one is not far from where you begin')
    for i, a in ipairs(F) do
      if not a.feel then for k = i + 1, #F do
        local b = F[k]
        if not b.feel then assert((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2 > world.THINGS_APART ^ 2) end
      end end
    end
  end
end

function T.twoNobodyHasMetChangePlaces()
  local a = { id = 'wa', place = { x = 0, y = 0, z = 1, dx = 1, dy = 0, kind = 'roadside' }, state = 'dead', at = {} }
  local b = { id = 'wb', place = { x = 1000, y = 500, z = 7, dx = 0, dy = 1, kind = 'roadside' }, state = 'crashed' }
  local s = { wrecks = { wa = a, wb = b }, seen = {}, finds = { t = { by = 'wa', x = -17, y = -2, z = 1, dx = -1, dy = 0 }, k = { by = 'wb', x = 1002, y = 500, z = 7, dx = 1, dy = 0, bad = true }, o = { x = 5, y = 5, z = 0 } } }
  assert(world.unmet(a, s) and world.unmet(b, s))
  world.trade(a, b, s)
  h.eq(a.place.x, 1000) h.eq(b.place.x, 0) h.eq(a.at, nil)
  h.near(s.finds.t.x, 1000 + 2, 1e-6, 'two to its right') h.near(s.finds.t.y, 500 - 17, 1e-6, 'its triangle 17 m behind it still') h.near(s.finds.t.dy, -1, 1e-6) h.eq(s.finds.t.z, 7) assert(s.finds.t.feel)
  h.near(s.finds.k.x, 0, 1e-6) h.near(s.finds.k.y, -2, 1e-6) h.eq(s.finds.k.bad, nil) h.eq(s.finds.o.x, 5)
  world.trade(a, b, s) h.near(s.finds.t.x, -17, 1e-6) h.near(s.finds.t.y, -2, 1e-6)
  s.seen.wa = 1 assert(not world.unmet(a, s), 'seen: it stays where it is') s.seen.wa = nil
  a.met = true assert(not world.unmet(a, s)) a.met = nil
  a.note = { text = 'x', about = 'wb' } assert(not world.unmet(b, s), 'a note tells of it') a.note = nil
  s.finds.t.out = true assert(not world.unmet(a, s)) s.finds.t.out = nil
  b.state = 'drowned' assert(not world.unmet(b, s)) b.id = "No. 7's Covet" b.state = 'abandoned' assert(not world.unmet(b, s))
end

-- (seen in the game, 24 December 2026: 3 km through the town of West Coast USA and not one wreck in sight: they stood in other streets)
function T.theRoadBeforeYou()
  -- a road east with a street north at x = 300, each edge at one end only
  local nodes = {}
  local function node(id, x, y, r, ...) nodes[id] = { pos = { x = x, y = y, z = 0 }, radius = r, links = {} } for _, o in ipairs({ ... }) do nodes[id].links[o] = {} end end
  node('a', 0, 0, 5, 'b') node('b', 100, 0, 5) node('c', 200, 5, 5, 'b', 'd') node('d', 300, 5, 5, 'e', 'n1') node('e', 420, 0, 5) node('f', 700, 0, 5, 'e') node('n1', 300, 200, 3) node('n2', 300, 600, 3, 'n1')
  local way = world.ahead(nodes, 'b', 'c', { x = 120, y = 1 }, { x = 1, y = 0 }, 900)
  h.eq(#way, 4) h.eq(way[1].x, 200) h.eq(way[4].x, 700, 'straight on, both ways round the links') h.near(way[4].m, 580, 2)
  way = world.ahead(nodes, 'b', 'c', { x = 180, y = 1 }, { x = -1, y = 0 }, 900)
  h.eq(way[1].x, 100) h.eq(way[2].x, 0) h.eq(#way, 2, 'the way you go, to its end')
  way = world.ahead(nodes, 'b', 'c', { x = 120, y = 1 }, { x = 1, y = 0 }, 900, { 'b', 'c', 'd', 'n1', 'n2' })
  h.eq(way[1].x, 200, 'not the node behind you') h.eq(way[4].y, 600, 'the way the phone says')
  way = world.ahead(nodes, 'b', 'c', { x = 120, y = 1 }, { x = 1, y = 0 }, 900, { 'b', 'a', 'x' })
  h.eq(way[4].x, 700, 'you go another way than that')
  h.eq(#world.ahead(nodes, 'q', 'c', { x = 0, y = 0 }, { x = 1, y = 0 }, 900), 0)
  way = world.ahead(nodes, 'b', 'c', { x = 120, y = 1 }, { x = 1, y = 0 }, 900)
  local m, off = world.beside(way, 500, 9, 8)
  h.near(m, 380, 4) h.near(off, 9, 1) h.eq(world.beside(way, 500, 40, 8), nil, 'not beside it')
end

function T.whatYouReadInTheDark()
  local l = world.bootLines({ km = 83, cars = 48, seen = 0, days = 1 })
  h.eq(l[2][2], '83 KM') h.eq(l[3][2], '48')
  l = world.bootLines({ km = 83, cars = 48, seen = 3, days = 2 })
  h.eq(l[1][2], '2') h.eq(l[2][2], '48, 3 SEEN')
end

function T.madeWhileYouStandAndAsManyAsThereIsRoomFor()
  h.eq(world.room(20), 12) h.eq(world.room(5), 6) h.eq(world.room(1), 4)
  h.eq(world.patience(0, false, false, 2), world.STAND_S) h.eq(world.patience(5), math.huge, 'a corner taken slowly is no stop')
  assert(world.patience(0, false, false, 0.2) > world.STAND_S, 'not while the picture turns') h.eq(world.patience(25, false, true), world.REST_S, 'at the phone: nobody feels it')
  h.eq(world.patience(22, true), world.MOVE_REST_S, 'at speed only when there is nothing else, and seldom') h.eq(world.patience(22, false), math.huge)
end

function T.notOnTopOfAnybodysCar()
  local function car(x, y, deg, z) return { x = x, y = y, z = z or 0, dx = math.cos(math.rad(deg)), dy = math.sin(math.rad(deg)), l = 2.4, w = 0.95 } end
  assert(world.meet(car(0, 0, 0), car(0, 0, 90), 0), 'on top of it') assert(world.meet(car(0, 0, 0), car(3, 1.5, 0), 0), 'half on it')
  assert(not world.meet(car(0, 0, 0), car(0, 2.5, 0), 0), 'in the next bay') assert(world.meet(car(0, 0, 0), car(0, 2.5, 0), 1), '... too near all the same')
  assert(world.meet(car(0, 0, 0), car(3.2, 0, 90), 0), 'across its nose') assert(not world.meet(car(0, 0, 0), car(4.6, 0, 90), 1))
  assert(world.meet(car(0, 0, 45), car(2.4, 0, 45), 0) and not world.meet(car(0, 0, 45), car(3.2, 0, 45), 0) and world.meet(car(0, 0, 45), car(1.5, 1.5, -45), 0), 'askew')
  assert(not world.meet(car(0, 0, 0), car(0, 0, 0, 7), 0), 'on the bridge over it')
end

function T.everyWreckIsWorthAStop()
  local states, models = {}, {}
  for seed = 1, 60 do
    for _, kind in ipairs({ 'roadside', 'end', 'lot', 'station', 'yard', 'barn', 'camp', 'water' }) do
      local w = wrecks.make(seed, { id = 'x' .. kind, kind = kind, site = 's' }, 'utah')
      states[w.state], models[w.model] = (states[w.state] or 0) + 1, true
      assert(w.owner == 'world' and w.config and w.year <= wrecks.LAST_YEAR and w.km < 420000 and #w.full > 6)
      assert(w.units[w.good].cond >= wrecks.GOOD and not w.units[w.good].gone, w.state .. ': ' .. w.good)
      for _, u in ipairs(w.off) do assert(w.units[u].gone and u ~= w.good, 'gone is gone') end
      for _, name in ipairs(w.dress.flat) do assert(w.good ~= 'wheel_' .. name, 'a flat tyre is no prize') end
      for k, f in pairs(w.fluids) do assert(k == 'battery' and f == false or f >= 0 and f <= 1, k) end
      if w.state == 'stripped' then assert(#w.off >= 2) end
      if w.state == 'crashed' then assert(#w.dress.hits >= 1) end
      if w.state == 'dead' then assert(w.engine.gasket or w.engine.bearings or w.engine.rings) h.eq(w.dress.open[1], 'bonnet', 'seen from the road') end
      h.eq(w.state == 'drowned', kind == 'water') h.eq(w.state == 'laidup' or w.state == 'stripped', w.state == 'laidup' or w.state == 'stripped')
    end
  end
  for s in pairs(wrecks.WORDS) do assert((states[s] or 0) >= 10, s .. ' is met') end
  assert(models.covet and models.pickup and not models.autobello, 'cars of the country')
  local it = {}
  for seed = 1, 60 do it[wrecks.make(seed, { id = 'x', kind = 'roadside' }, 'italy').model] = true end
  assert(it.autobello and not it.fullsize)
end

function T.theTablesNameWhatThereIs()
  for kind, t in pairs(finds.TABLES) do
    assert(finds.MANY[kind], kind)
    for k, w in pairs(t) do assert(finds.THINGS[k] and w > 0, kind .. ': ' .. k) end
  end
  -- without the other areas' gear nothing of theirs is found
  local gear = { beer = true, cigar = true, wood = true }
  local n = 0
  for seed = 1, 40 do
    for kind in pairs(finds.TABLES) do
      for _, t in ipairs(finds.roll(kind, wrecks.dice(seed, kind), gear)) do
        n = n + 1
        assert(t.kind ~= 'part' and (t.kind ~= 'camp' or gear[t.id]), tostring(t.id))
      end
    end
  end
  assert(n > 100)
  local few, many = 0, 0
  for seed = 1, 200 do
    few, many = few + #finds.roll('yard', wrecks.dice(seed, 'y'), nil, 0.7), many + #finds.roll('yard', wrecks.dice(seed, 'y'), nil, 1.4)
  end
  assert(many > few * 1.3, 'easy finds more: ' .. few .. ' ' .. many)
  local can = finds.make('fuel', wrecks.dice(3, 'c'))
  assert(can.id == 'jerrycan' and can.of == 'fuel' and can.l >= 2 and can.l <= 11)
end

function T.scenesTellWhatHappened()
  local ids, n = {}, 0
  for i = 1, 600 do
    local kind = ({ 'roadside', 'end', 'lot', 'yard' })[i % 4 + 1]
    local w = wrecks.make(4, { id = 'v' .. i, kind = kind, site = 's' }, 'utah')
    local s, id = finds.scene(wrecks.dice(4, 'v' .. i), w.state, kind, w.off, w.model, nil)
    if s then
      n = n + 1
      ids[id] = (ids[id] or 0) + 1
      for _, e in ipairs(s) do
        assert(e.thing and math.abs(e.ahead) < 15 and (math.abs(e.right) > 0.9 or math.abs(e.ahead) > 2.7), 'beside the car, not in it: ' .. id)
        if e.thing.kind == 'part' then
          local gone = false
          for _, u in ipairs(w.off) do gone = gone or u == e.thing.unit end
          assert(gone, 'the wheel that lies there is the one it lacks')
        end
      end
      if id == 'thrown' then h.eq(w.state, 'crashed') end
    end
  end
  assert(n > 150 and n < 300, 'about a third of them: ' .. n)
  for _, s in ipairs(finds.SCENES) do assert((ids[s.id] or 0) >= (s.rare and 0 or 5), s.id .. ' is met') if s.rare then h.eq(ids[s.id], nil, 'only by a rare one') end end
end

function T.aFindTakenIsYours()
  local p = profile.normalize({})
  local had = p.camp.beer or 0
  profile.finds['find:x'] = { kind = 'camp', id = 'beer', key = 'find:x', find = 'x' }
  profile.returnDropped(p)
  h.eq(p.camp.beer or 0, had, 'left lying, it is nobody\'s: not given back with your things')
  local rec = profile.take(p, 'find:x')
  assert(rec and rec.id == 'beer' and rec.find == nil) h.eq(p.camp.beer, had + 1) h.eq(profile.take(p, 'find:x'), nil, 'once')
  profile.finds['find:y'] = { kind = 'camp', id = 'beer', key = 'find:y' }
  assert(profile.forget(p, 'find:y')) h.eq(profile.finds['find:y'], nil, 'into the debender: gone') h.eq(p.camp.beer, had + 1)
end

-- A level has a few cars that are all of its wrecks, one after another: like and like far apart, each of a kind fit for its place; what's special stays itself.
function T.theSameFewCars()
  local list = {}
  for i = 1, 40 do
    local kind = i % 8 == 0 and 'barn' or 'roadside'
    list[i] = wrecks.make(7, { id = 'p' .. i, kind = kind, x = i * 500, y = 0, z = 0, dx = 0, dy = 1, car = true }, 'utah', nil, { plain = true })
    list[i].place.x, list[i].place.y, list[i].place.z = i * 500, 0, 0
  end
  list[5].rare, list[6].wanted, list[7].state = 'race', 'x', 'drowned'
  local rare, drowned = list[5].model, list[7].model
  local changed = world.bodies(list, 7, nil)
  assert(#changed > 20, #changed .. ' changed')
  local by, n, colours = {}, 0, {}
  for _, r in ipairs(list) do
    if r.body then
      if not by[r.body] then by[r.body], n = {}, n + 1 end
      for _, o in ipairs(by[r.body]) do
        assert(math.abs(o.place.x - r.place.x) >= world.SAME_M, 'like and like apart')
        h.eq(o.model .. tostring(o.config) .. o.state .. #o.off, r.model .. tostring(r.config) .. r.state .. #r.off, 'the same car')
        assert(o.dress ~= r.dress and o.units ~= r.units, 'each its own record')
      end
      table.insert(by[r.body], r)
      h.eq(r.state == 'laidup', r.place.kind == 'barn' and r.state == 'laidup')
      colours[string.format('%.2f %.2f', r.paint.baseColor[1], r.paint.baseColor[3])] = true
    end
  end
  assert(n <= world.BODIES.open + world.BODIES.barn + 3, n .. ' cars') assert(world.BODIES.open + world.BODIES.barn <= world.DARK, 'all of them made in the dark')
  local c = 0 for _ in pairs(colours) do c = c + 1 end
  assert(c > n, 'in many colours')
  h.eq(list[5].body, nil) h.eq(list[6].body, nil) h.eq(list[7].body, nil) h.eq(list[5].model, rare) h.eq(list[7].model, drowned)
  h.eq(#world.bodies(list, 7, nil), 0, 'once')
end

-- Which car goes where: one of the same body that sleeps far off, the farthest; none that somebody has touched.
function T.whichCarCanBeIt()
  local want = { id = 'a', body = 'b1', place = { kind = 'roadside', x = 0, y = 0 }, state = 'dead' }
  local function e(id, body, m, more) local r = { id = id, body = body, state = 'dead', place = { kind = 'roadside', x = m, y = 0 } } for k, v in pairs(more or {}) do r[k] = v end return { rec = r, m = m } end
  local list = { e('x', 'b1', 700), e('y', 'b1', 1400), e('z', 'b2', 5000), e('t', 'b1', 9000, { touched = true }), e('n', 'b1', 380) }
  h.eq(world.mate(want, 300, list).rec.id, 'y') h.eq(world.mate({ id = 'q', place = want.place }, 300, list), nil, 'one of its own has none')
  h.eq(world.mate(want, 1300, list), nil, 'none from nearer than where it is to go')
  -- none of its body: nobody has met it, so it becomes another car, of which there is no like near there
  local all = {}
  for _, l in ipairs(list) do all[l.rec.id] = l.rec end
  want.body = 'b9' all.a = want
  h.eq(world.recastTo(want, 300, list, all).rec.id, 'z')
  all.near = { id = 'near', body = 'b2', place = { x = 400, y = 0 } }
  h.eq(world.recastTo(want, 300, list, all), nil, 'one like it stands 400 m on, and the b1 ones are near too')
end

-- Whatever lies about is a thing this game has.
function T.everyThingIsReal()
  local gear = require('beamngFishing/gear')
  for name, t in pairs(finds.THINGS) do if t.bait then assert(gear.bait(t.bait), name .. ': no such bait') end end
  for kind, l in pairs(finds.TABLES) do for name in pairs(l) do assert(finds.THINGS[name], kind .. ': ' .. name) end end
end

return T
