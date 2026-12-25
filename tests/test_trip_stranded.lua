-- Stranded: the way out of everything. Where a lift goes, what comes off your back, what time does to a car left behind and what it never does; and the lift itself on a stand-in map: in every state you can be in
-- it ends, in the light, on your feet, with the car where it was; the runabout to borrow, its deposit, its going back.
require('stubs')
local stranded = require('beamngFishing/trip/stranded')
local director = require('beamngFishing/trip/director')
local stow = require('beamngFishing/stow')
local profile = require('beamngFishing/profile')
local burden = require('beamngFishing/burden')
local h = require('helpers')
local T = {}

function T.whereTo()
  local at = { x = 0, y = 0 }
  local p, m = stranded.best(at, { { name = 'Near', x = 60, y = 0, kind = 'station' }, { name = 'View', x = 900, y = 0, kind = 'spawn' }, { name = 'Pump', x = 0, y = 1300, kind = 'station' } })
  h.eq(p.name, 'Pump', 'who helps, before a nice view; not the one you can see') h.near(m, 1300, 0.1)
  h.eq(stranded.best(at, { { name = 'Near', x = 60, y = 0, kind = 'station' } }).name, 'Near', 'there is no other')
  h.eq(stranded.best(at, { { name = 'Here', x = 5, y = 0, kind = 'station' } }), nil) h.eq(stranded.best(at, {}), nil)
  h.eq(stranded.hours(900), 1) h.eq(stranded.hours(8000), 2) h.eq(stranded.hours(50000), 3)
  local r, d = stranded.roadPoint(at, { a = { pos = vec3(20, 0, 0) }, b = { pos = vec3(560, 0, 0) }, c = { pos = vec3(4000, 0, 0) } })
  h.eq(r.id, 'b', 'some way off') h.near(d, 560, 0.1)
  h.eq(stranded.roadPoint(at, { a = { pos = vec3(20, 0, 0) } }).id, 'a', 'whatever road there is') h.eq(stranded.roadPoint(at, {}), nil)
end

function T.offYourBack()
  local out = stranded.unload({ { kg = 0.3 }, { kg = 25, n = 'a' }, { kg = 8, n = 'b' }, { kg = 40, n = 'c' } }, 50)
  h.eq(#out, 2) h.eq(out[1].n, 'c') h.eq(out[2].n, 'a')
  h.eq(#stranded.unload({ { kg = 25 } }, 0), 0) h.eq(#stranded.unload({ { kg = 0.4 } }, 10), 0, 'crumbs stay with you')
end

-- what lies in a car
local function boot()
  local out = {}
  for _, id in ipairs({ 'jerrycan', 'jack', 'unbolter', 'beer', 'cigar', 'wood', 'vest', 'towrope', 'torch' }) do out[#out + 1] = { kind = 'gear', rec = { kind = 'camp', id = id } } end
  out[1].rec.of, out[1].rec.l = 'fuel', 18
  out[#out + 1] = { kind = 'fish', fish = {} }
  return out
end
local function name(r) return r.id:gsub('^%l', string.upper) end

function T.timeGnawsAndStops()
  h.eq(stranded.when(1, 'c', #stranded.GNAW_S + 1), nil, 'three times at most')
  local kinds, words = {}, {}
  for seed = 1, 120 do
    local last = 0
    for n = 1, #stranded.GNAW_S do
      local s = stranded.when(seed, 'c', n)
      assert(s > last and s >= 0.67 * stranded.GNAW_S[n], 'one after the other') last = s
    end
    local things, gone = boot(), 0
    local kept, tools = #things, 0
    for n = 1, 9 do
      local got = stranded.visit(things, kept, gone, { seed = seed, key = 'c:' .. n, name = name, have = function(id) return id ~= 'hubcap' end })
      if got then
        gone = gone + 1
        kinds[got.what] = true words[got.text] = (words[got.text] or 0) + 1
        assert(#got.text > 12 and #got.text < 200 and not got.text:find('#') and not got.text:find('  '), got.text)
        assert(got.left and got.left ~= 'hubcap', 'something small in its place')
      end
    end
    assert(gone <= math.floor(kept / 3), 'never more than a third: ' .. gone)
    for _, t in ipairs(things) do if t.rec and stranded.KEEPS[t.rec.id] then tools = tools + 1 end end
    h.eq(tools, 5, 'no tool, no can, no rope')
    local fish = 0
    for _, t in ipairs(things) do if t.kind == 'fish' then fish = fish + 1 end end
    h.eq(fish, 1)
  end
  assert(kinds.petrol and kinds.thing)
  local n = 0
  for _ in pairs(words) do n = n + 1 end
  assert(n > 60, 'in their own words: ' .. n)
  h.eq(stranded.visit({ boot()[4], boot()[5] }, 2, 0, { seed = 1, key = 'x', name = name }), nil, 'two things: nobody takes one of two')
  h.eq(stranded.visit({ boot()[2], boot()[3], boot()[9] }, 3, 0, { seed = 1, key = 'x', name = name }), nil, 'only tools: nothing for them')
end

function T.whoTookYou()
  local seen, n = {}, 0
  for k = 1, 80 do
    local s = stranded.ride({ seed = 4, key = k, hours = 1 + k % 3, place = 'Green River' })
    assert(s:find('Green River') and not s:find('#') and not s:find('  '), s)
    if not seen[s] then n = n + 1 end
    seen[s] = true
  end
  assert(n > 20, 'not the same one again: ' .. n)
end

------------------------------------------------------------------------------------------
-- the lift, on a flat map with a road along y = 0

local clock
local function setup(o)
  o = o or {}
  clock = 1000
  os.clockhp = function() return clock end
  local g = { vehicles = {}, said = {}, hours = 0, mine = {}, w = {}, me = { pos = vec3(0, 0, 0), walking = not o.inCar } }
  g.p = profile.normalize({})
  g.p.money = o.money or 40
  g.p.cars = {}
  local nextId = 10
  local walker = { getId = function() return 1 end, getJBeamFilename = function() return 'unicycle' end, getPosition = function() return vec3(g.me.pos) end, setPositionRotation = function(_, x, y, z) g.me.pos = vec3(x, y, z) end }
  g.car = function(rec, x, y)
    nextId = nextId + 1
    local id, pos = nextId, vec3(x, y, 0)
    rec.vid, rec.at = id, rec.at or { x = x, y = y, z = 0 }
    g.vehicles[id] = { getId = function() return id end, getJBeamFilename = function() return rec.model end, getPosition = function() return vec3(pos) end, getVelocity = function() return vec3(0, 0, 0) end, move = function(p) pos = p end,
      getDirectionVectorUp = function() return vec3(0, 0, -1) end }
    return id
  end
  local seat = nil                                       -- the car you sit in
  getPlayerVehicle = function() return seat and g.vehicles[seat] or walker end
  g.sit = function(id) seat, g.me.walking = id, id == nil end
  be = { getSurfaceHeightBelow = function(_, p) return p.z >= 0 and 0 or -1e20 end, getObjectByID = function(_, id) return g.vehicles[id] end }
  castRayStatic = function(_, _, most) return most end
  getCurrentLevelIdentifier = function() return 'flat' end
  gameplay_walk = { isWalking = function() return seat == nil end, setRot = function() end, setWalkingMode = function(on, pos) seat, g.me.walking, g.me.pos = nil, true, vec3(pos) end }
  if o.noWalk then gameplay_walk.setWalkingMode = function() error('the walker is not there') end end
  local nodes = {}
  for i = -20, 40 do nodes['r' .. i] = { pos = vec3(i * 100, 0, 0), radius = 4 } end
  map = { getMap = function() return { nodes = o.noRoad and {} or nodes } end, findClosestRoad = function(p)
    if o.noRoad then return nil end
    local i = math.max(-20, math.min(39, math.floor(p.x / 100)))
    return 'r' .. i, 'r' .. (i + 1), math.abs(p.y)
  end }
  beamngFishing_core = { campsite = { skip = function(n) g.hours = g.hours + n end } }
  package.loaded['beamngFishing/trunk'] = { car = function() return { room = 400 } end }
  package.loaded['beamngFishing/stalls'] = { sites = function() return {} end }
  local career = { mine = function() return g.mine end, pumps = function() if o.broken then error('no') end return o.places or { { name = 'Pump', x = 1510, y = 20, z = 0 } } end, places = function() return {} end,
    pay = function(n) if g.p.money < n then return false end g.p.money = g.p.money - n return true end }
  g.career = career
  g.made = {}
  local cx = { player = function() return { pos = getPlayerVehicle():getPosition(), walking = g.me.walking } end, area = function(n) return n == 'career' and career or nil end, P = function() return g.p end, st = function() return { phase = 'off' } end,
    trip = function() return { seed = o.seed or 5 } end, clock = function() return g.played or 100 end, message = function(s) g.said[#g.said + 1] = s end, send = function() end, touch = function() g.touched = true end, mem = function() return {} end,
    items = { carried = function() return nil end }, earth = function() return nil end,
    cars = { busy = function() return false end, read = function(_, fn) g.read = fn return true end, remove = function(rec) g.vehicles[rec.vid] = nil rec.vid = nil end,
      spawn = function(rec) if o.noCars then return nil end g.made[#g.made + 1] = rec return g.car(rec, rec.at.x, rec.at.y) end },
    -- (mode.lua's dark: go once it's black, then light when hold lets it)
    inDark = function(go, hold, ready)
      if g.dark then return false, 'Please wait' end
      g.dark = { go = go, hold = hold, ready = ready, t = 0 }
      return true
    end }
  g.heard = {}
  cx.sfx = { enabled = true }
  Engine = { Audio = { playOnce = function(_, e) g.heard[#g.heard + 1] = e:match('_(%a+)$') end } }
  g.cx = cx
  g.world = { state = function() return g.w end, planet = function() return o.planet end, stamp = function(at) at.geo = { 1, 2, 3 } return at end, standing = function() return {} end, freeAt = function() return true end }
  stranded.setup(cx, g.world)
  stranded.forget()
  -- until it's light again: returns s it took
  g.wait = function()
    local t0 = clock
    while g.dark and clock - t0 < 120 do
      clock = clock + 0.05
      local d = g.dark
      d.t = d.t + 0.05
      if d.go then
        if d.t > 4 or not d.ready or d.ready() then
          local go = d.go
          d.go = nil
          local ok, e = pcall(go)
          if not ok then g.err = e end
        end
      elseif not d.hold() then g.dark = nil end
      if g.each then g.each(clock - t0) end
    end
    return clock - t0
  end
  return g
end
local function road(g, n) for _ = 1, n do stranded.update(1.1, g.cx.player()) end end

local function there(g)
  assert(not g.dark, 'light again') h.eq(stranded.going(), false) h.eq(g.err, nil) h.eq(g.me.walking, true, 'on your feet')
  return getPlayerVehicle():getPosition()
end

function T.fromACarOnItsRoof()
  local g = setup({ inCar = true })
  local rec = { id = 'mine1', name = 'Ibishu Covet', model = 'covet', owner = 'you' }
  g.mine.mine1 = rec
  g.sit(g.car(rec, 30, 5))
  g.p.cars.mine1 = { name = 'Ibishu Covet', things = boot() }
  local o = stranded.offer()
  h.eq(o.name, 'Pump') h.eq(o.hours, 1) assert(o.m > 1400)
  h.eq(stranded.lift(o), true) h.eq(select(1, stranded.lift(o)), false, 'one at a time')
  g.each = function(t) if t > 1 and g.read then g.read() g.read = nil end end        -- (its dents and levels are written down before you go)
  local s = g.wait()
  assert(s < 8, 'not long: ' .. s)
  local at = there(g)
  assert((at - vec3(1510, 20, 0)):length() < 60, 'at the pump: ' .. at.x .. ' ' .. at.y) h.eq(g.hours, 1)
  h.eq((g.vehicles[rec.vid]:getPosition() - vec3(30, 5, 0)):length(), 0, 'the car is where it was') h.eq(rec.left.kept, 10)
  h.eq(table.concat(g.heard, ' '), 'open close open close', 'in and out by his door')
  h.eq(#g.made, 1) h.eq(g.made[1].owner, 'lent') assert(g.said[1]:find('Pump') and g.said[1]:find('%$15'), g.said[1])
  local d = (vec3(g.made[1].at.x, g.made[1].at.y, 0) - at):length()
  assert(d > 1.5 and d < 6, 'the runabout beside you: ' .. d)
end

function T.whateverStateYouAreIn()
  local cases = { { 'on foot, no car', {} }, { 'no road at all, no place', { noRoad = true, places = {} } }, { 'no place known', { places = {} } }, { 'the pumps fail', { broken = true } }, { 'no walker', { noWalk = true } },
    { 'no car to lend', { noCars = true } }, { 'nothing in your purse', { money = 0 } } }
  for _, c in ipairs(cases) do
    local g = setup(c[2])
    local ok, why = stranded.lift()
    assert(ok == true, c[1] .. ': ' .. tostring(why))
    local s = g.wait()
    assert(not g.dark and s < 25, c[1] .. ': light after ' .. s) h.eq(stranded.going(), false) h.eq(g.err, nil, c[1])
    if c[1] == 'no place known' then h.near(math.abs(getPlayerVehicle():getPosition().x), 600, 60, 'some way along the road') end
  end
end

function T.tooMuchForYourBack()
  local g = setup()
  local rec = { id = 'mine1', name = 'Ibishu Covet', model = 'covet', owner = 'you' }
  g.mine.mine1 = rec
  g.car(rec, 4, 0)
  g.p.camp = { jerrycan = 2, carbattery = 5, reactor = 1, beer = 2 }
  local before = burden.total(g.p)
  assert(before > stranded.BACK_KG, 'heavy: ' .. before)
  local n = 0
  for _, k in pairs(g.p.camp) do n = n + k end
  stranded.lift()
  g.wait()
  there(g)
  assert(burden.total(g.p) <= stranded.BACK_KG, 'what you can carry: ' .. burden.total(g.p))
  local lies = #stow.things(g.p, 'mine1')
  assert(lies > 0) h.eq(rec.left.kept, lies)
  local m = 0
  for _, k in pairs(g.p.camp) do m = m + k end
  h.eq(m + lies, n, 'nothing lost')
end

function T.theRunabout()
  local g = setup()
  stranded.lift() g.wait()
  local rec = g.made[1]
  local l = stranded.loan()
  h.eq(l.name, 'Pump', 'where it goes back to') h.eq(l.car, rec.name) h.eq(l.deposit, nil, 'nothing to pay before you take it')
  g.sit(rec.vid) road(g, 2)
  h.eq(g.p.money, 25, 'the deposit, once') h.eq(stranded.loan().deposit, 15)
  g.vehicles[rec.vid].move(vec3(900, 0, 0)) road(g, 1) g.sit(nil) g.me.pos = vec3(902, 0, 0) road(g, 1)
  h.eq(g.p.money, 25, 'out of it somewhere: still yours for now')
  g.vehicles[rec.vid].move(vec3(rec.at.x + 8, rec.at.y, 0)) g.me.pos = vec3(rec.at.x + 10, rec.at.y, 0) road(g, 1)
  h.eq(g.p.money, 40, 'back where it stood') h.eq(stranded.loan().deposit, nil) road(g, 3) h.eq(g.p.money, 40, 'once')
  g.sit(rec.vid) road(g, 1) g.vehicles[rec.vid].move(vec3(rec.at.x + 200, 0, 0)) g.sit(nil)
  g.p.cars[rec.id] = { name = rec.name, things = { { kind = 'gear', rec = { kind = 'camp', id = 'beer' } } } }
  g.me.pos = vec3(rec.at.x - 2500, 0, 0) road(g, 1)
  assert(stranded.loan(), 'something of yours is in it: it waits')
  g.p.cars[rec.id] = nil road(g, 1)
  h.eq(stranded.loan(), nil, 'fetched') h.eq(g.mine[rec.id], nil) h.eq(g.p.money, 25)
  g = setup({ money = 4 })
  stranded.lift() g.wait() g.sit(g.made[1].vid) road(g, 1)
  assert(g.p.money >= 0 and g.p.money <= 4, 'who has little is not left standing')
  -- another lift: another runabout, what lay in the first one in it
  g.p.cars[g.made[1].id] = { name = 'x', things = boot() }
  g.sit(nil) g.me.pos = vec3(-1500, 0, 0)
  stranded.lift() g.wait() there(g)
  assert(g.said[#g.said]:find('The old loaner was taken back'), g.said[#g.said])
  h.eq(#g.made, 2) h.eq(g.mine[g.made[1].id], nil, 'one at a time') h.eq(#g.p.cars[g.made[2].id].things, 10, 'nothing lost')
end

function T.whatIsLeftBehind()
  local g = setup()
  local rec = { id = 'mine1', name = 'Ibishu Covet', model = 'covet', owner = 'you', left = { day = 1, hour = 9 } }
  g.mine.mine1 = rec
  g.car(rec, 0, 300)
  g.p.cars.mine1 = { name = 'Ibishu Covet', things = boot() }
  g.played = 100
  road(g, 1) h.eq(rec.left.at, nil, 'you are about')
  g.me.pos = vec3(0, 900, 0) road(g, 1) h.eq(rec.left.at, 100) h.eq(rec.left.day, 1, "career's own stays")
  g.played = 100 + 1700 road(g, 1) h.eq(rec.note, nil, 'too soon')
  g.played = 100 + 3700 road(g, 1)
  assert(rec.note and rec.note.text and rec.left.gone == 1, 'somebody was there') h.eq(#stranded.noted(), 1)
  g.played = 1e6 road(g, 50)
  h.eq(rec.left.gone, 3, 'and that is all') assert(#stow.things(g.p, 'mine1') >= 7)
  g.sit(rec.vid) road(g, 1) h.eq(rec.left.at, nil, "you're back in it") h.eq(rec.left.gone, nil)
  -- at a place with a name nobody touches it
  g = setup()
  rec = { id = 'mine1', name = 'Ibishu Covet', model = 'covet', owner = 'you' }
  g.mine.mine1 = rec
  g.car(rec, 1500, 20)
  g.p.cars.mine1 = { name = 'Ibishu Covet', things = boot() }
  g.played = 100 road(g, 1) g.played = 1e6 road(g, 20)
  h.eq(rec.note, nil) h.eq(#g.p.cars.mine1.things, 10)
end

------------------------------------------------------------------------------------------
-- on the planet

-- (seen on the planet by the lead, 24 December 2026: set down before its roads were known: nothing stood there to borrow, though a minute later there was room everywhere)
function T.theRunaboutComesLate()
  local o = { noRoad = true }
  local g = setup(o)
  core_camera = { getForward = function() return vec3(1, 0, 0) end }
  stranded.lift(stranded.offer()) g.wait() there(g)
  h.eq(#g.made, 0) assert(stranded.owed)
  g.w.stranded.kept = boot()
  road(g, 6) h.eq(#g.made, 0, 'still no road')
  o.noRoad = nil
  road(g, 40)
  h.eq(#g.made, 1, 'now there is one') h.eq(stranded.owed, nil)
  local d = (vec3(g.made[1].at.x, g.made[1].at.y, 0) - vec3(g.me.pos.x, g.me.pos.y, 0)):length()
  assert(d > 15 and d < 95, 'a little way off: ' .. d) assert(g.said[#g.said]:find('Loaner nearby'), g.said[#g.said])
  h.eq(#g.p.cars[g.made[1].id].things, 10, 'with what lay in the last one') h.eq(g.w.stranded.kept, nil)
  road(g, 30) h.eq(#g.made, 1)
end

function T.onThePlanet()
  local planet = { toGeo = function(x, y) return 41 + y / 111000, -122 + x / 84000 end, toGame = function(la, lo) return (lo + 122) * 84000, (la - 41) * 111000, 0 end }
  local function begin(o)
    local g = setup({ planet = planet, inCar = true, noRoad = o.noRoad })
    g.cx.earth = function() return { towns = function(_, _, _, cb) cb({ towns = { { name = 'Weed', lat = 41.1, lon = -122.1 }, { name = 'Dorris', lat = 41.9, lon = -121.8 } } }) end } end
    beamngEarth_core = { teleport = function(la, lo)
      g.flown, g.at0 = { la, lo, g.me.walking, g.career.stay }, clock
      if o.throws then error('no planet') end
      return not o.refuses
    end }
    local rec = { id = 'mine1', name = 'Ibishu Covet', model = 'covet', owner = 'you' }
    g.mine.mine1 = rec
    g.sit(g.car(rec, 30, 5))
    road(g, 2)
    return g, rec
  end
  local g = begin({})
  local o = stranded.offer()
  h.eq(o.name, 'Weed') h.eq(o.hours, 3) h.near(o.lat, 41.1, 1e-9)
  h.eq(stranded.lift(o), true)
  local landed = false
  g.each = function()
    if g.read then g.read() g.read = nil end
    if g.flown and not landed and clock - g.at0 > 6 then landed = true g.me.pos = vec3(520, 60, 0) stranded.landed() end
  end
  local s = g.wait()
  assert(landed and s < 12, 'light when the ground is there: ' .. s)
  there(g)
  h.eq(g.flown[1], 41.1) h.eq(g.flown[3], true, 'on your feet, or the car would come too') h.eq(g.flown[4], true, "career's told")
  h.eq(#g.made, 1) h.eq(g.made[1].at.geo and #g.made[1].at.geo, 3, 'its place on the globe') assert(g.w.stranded.loan.home.geo)
  for _, c in ipairs({ { refuses = true }, { throws = true }, { never = true }, { never = true, noRoad = true } }) do
    g = begin(c)
    stranded.lift()
    s = g.wait()
    assert(s < 36, 'light again whatever comes of it: ' .. s)
    there(g)
    if not c.never then h.eq(g.career.stay, nil, 'it was not to be') end
  end
  beamngEarth_core = nil
end

return T
