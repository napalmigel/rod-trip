-- What anglers tell each other (wire.lua): there and back, what isn't believed, and how it's smoothed.
require('stubs')
local h = require('helpers')
local json = require('json')
local wire = require('beamngFishing/wire')
local props = require('beamngFishing/props')
local T = {}

local EARTH = { geo = function(x, y, z) return 41.2 + y / 111320, -122.3 + x / 83800, z end,
  game = function(lat, lon, hh) return (lon + 122.3) * 83800, (lat - 41.2) * 111320, hh end }

local function pose(over)
  local o = { phase = 'hooked', at = wire.place({}, 12.34, -5.6, 101.5), yaw = 1.2, look = -0.1, rod = 'titan', reel = 'brass', pitch = 0.7,
    load = 0.6, wind = 6.2, run = 0, pull = 0.5, finish = { kind = 'fish', x = 10.5, y = 3, z = -1.6 },
    fish = { id = 'pike', len = 0.82, gold = true, fwd = vec3(0.6, 0.8, 0), up = vec3(0, 0, 1) } }
  for k, v in pairs(over or {}) do o[k] = v end
  return o
end
local function through(t) return json.decode(wire.safe(json.encode(t))) end

function T.aPoseThereAndBack()
  local p = wire.readPose(through(wire.pose(pose())))
  h.eq(p.phase, 'hooked') h.eq(p.rod, 'titan') h.eq(p.reel, 'brass')
  h.near(p.yaw, 1.2, 1e-3) h.near(p.look, -0.1, 1e-3) h.near(p.pitch, 0.7, 1e-3) h.near(p.load, 0.6, 0.011) h.near(p.wind, 6.2, 0.06)
  h.near(p.finish.x, 10.5, 0.006) h.near(p.finish.z, -1.6, 0.006)
  h.eq(p.fish.id, 'pike') h.eq(p.fish.gold, true) h.near(p.fish.len, 0.82, 0.006) h.near(p.fish.fwd.y, 0.8, 0.02)
  local x, y, z = wire.toGame({}, p.at)
  h.near(x, 12.34, 0.006) h.near(y, -5.6, 0.006) h.near(z, 101.5, 0.006)
end

function T.aPlaceOnEarthMeansTheSameToBoth()
  -- (two players, two origins: the same latitude and longitude, other metres)
  local other = { geo = EARTH.geo, game = function(lat, lon, hh) local x, y, z = EARTH.game(lat, lon, hh) return x - 5000, y + 2000, z end }
  local p = wire.readPlace(through(wire.place(EARTH, 120.4, -533.2, 973.1)))
  local x, y, z = wire.toGame(other, p)
  h.near(x + 5000, 120.4, 0.02) h.near(y - 2000, -533.2, 0.02) h.near(z, 973.1, 0.006)
  h.eq(wire.toGame({}, p), nil, 'not on a stock map')
  h.eq(wire.toGame(EARTH, wire.place({}, 1, 2, 3)), nil, 'nor the other way round')
end

function T.theRodAwayIsShort()
  local t = wire.pose(pose({ phase = 'off' }))
  h.eq(t.r, nil) h.eq(t.c, nil)
  local p = wire.readPose(through(t))
  h.eq(p.phase, 'off') h.eq(p.rod, nil)
end

function T.rubbishIsntBelieved()
  local good = through(wire.pose(pose()))
  local function with(k, v) local t = through(good) t[k] = v return wire.readPose(t) end
  assert(with('y', 1), 'the good one')
  for _, bad in ipairs({ { 'h', 99 }, { 'h', 'x' }, { 'p', 'here' }, { 'p', { 1, 1e12, 0, 0 } }, { 'p', { 2, 0, 0, 0 } }, { 'y', 0 / 0 }, { 'y', 'n' }, { 'l', 1e9 } }) do
    h.eq(with(bad[1], bad[2]), nil, bad[1])
  end
  h.eq(with('r', '../../x').phase, 'off', 'no such rod: none in the hands')
  h.eq(with('e', 'gold').phase, 'off')
  h.eq(with('c', { 'kraken', 80, 0, 100, 0, 0, 0, 0, 100 }).fish, nil)
  h.eq(with('c', { 'kraken', 80, 0, 100, 0, 0, 0, 0, 100 }).finish, nil, 'and the line to it')
  h.eq(with('c', { 'pike', 80, 0, 0, 0, 0, 0, 0, 0 }).fish, nil, 'no direction')
  h.eq(with('f', { 'fish', 9e9, 0, 0, 0 }).finish, nil, 'too far')
  h.eq(with('f', { 'bomb', 0, 0, 0, 0 }).finish, nil)
  h.eq(wire.readPose(nil), nil) h.eq(wire.readPose('x'), nil) h.eq(wire.readPose({}), nil)
end

function T.betweenTwoPoses()
  local tr = wire.track()
  local function at(x, yaw, s) return wire.readPose(wire.pose(pose({ at = wire.place({}, x, 0, 0), yaw = yaw, time = s }))) end
  wire.push(tr, 10.0, at(0, 3.1, 700.0))
  wire.push(tr, 10.2, at(1, -3.1, 700.2))
  h.eq(wire.at(tr, 9.9) and wire.at(tr, 9.9).at[2], 0, 'the first until its time')
  local p = wire.at(tr, 10.1 + wire.DELAY_S)
  h.near(p.at[2], 50, 1, 'half way')
  h.near(math.abs(p.yaw), math.pi, 0.01, 'the short way round')
  h.near(wire.at(tr, 10.2 + wire.DELAY_S).at[2], 100, 1)
  h.near(wire.at(tr, 14).at[2], 100, 1, 'held')
  h.eq(wire.at(tr, 10.2 + wire.LOST_S + 0.1), nil, 'nothing heard for long: gone')
end

function T.aClumpIsSpread()
  -- a walk at 5 m/s sent five times a second, some of it held up on the way and then all at once: drawn at a walk's pace
  local tr = wire.track()
  local function at(s) return wire.readPose(wire.pose(pose({ at = wire.place({}, 5 * s, 0, 0), time = s + 300 }))) end
  local mail = {}
  for k = 0, 40 do
    local s = k * 0.2
    mail[#mail + 1] = { at = math.max(s, (s > 2 and s < 2.3) and 2.3 or (s > 4.9 and s < 5.2) and 5.2 or 0) + 0.05, sent = s }
  end
  local most, prev, n = 0, nil, 1
  for k = 0, 7 * 60 do
    local now = k / 60
    while mail[n] and mail[n].at <= now do wire.push(tr, now, at(mail[n].sent)) n = n + 1 end
    local p = wire.at(tr, now)
    if p then
      if prev then most = math.max(most, p.at[2] - prev) assert(p.at[2] >= prev - 1, 'never back') end
      prev = p.at[2]
    end
  end
  assert(most <= 14, 'never faster than 8 m/s: ' .. most / 100 * 60)
  h.near(prev / 100, 5 * (7 - 0.05 - wire.DELAY_S), 0.6, 'and not behind')
end

function T.aSenderThatBeganAnew()
  local tr = wire.track()
  local function at(s) return wire.readPose(wire.pose(pose({ time = s }))) end
  wire.push(tr, 50, at(4000))
  wire.push(tr, 51, at(2))
  h.eq(#tr.list, 1) assert(wire.at(tr, 51.5))
end

function T.anotherRodDoesntMix()
  local a, b = wire.readPose(wire.pose(pose())), wire.readPose(wire.pose(pose({ rod = 'starter', reel = 'penny' })))
  h.eq(wire.between(a, b, 0.5).rod, 'titan') h.eq(wire.between(a, b, 1).rod, 'starter')
  local off = wire.readPose(wire.pose(pose({ phase = 'off' })))
  assert(wire.between(a, off, 0.5).finish) h.eq(wire.between(off, a, 0.5).rod, nil)
end

function T.thingsThereAndBack()
  local cases = { { 'fish', { id = 'carp', len = 0.7, gold = true }, 'fish_carp_gold' }, { 'fish', { id = 'tyre', junk = true }, 'stow_junk_tyre' },
    { 'cooler', {}, '/vehicles/bfish_item/cooler.dae' }, { 'rod', { id = 'titan', reel = 'brass' }, 'stow_rod_titan' },
    { 'rod', { id = 'cat' }, 'stow_rod_cat' }, { 'reel', { id = 'ox' }, 'stow_reel_ox' }, { 'pack', { id = 'worm' }, 'stow_pack_worm' },
    { 'tentup', {}, 'stow_tentup' }, { 'chair', {}, 'stow_chair' }, { 'freezer', {}, 'stow_freezer' }, { 'ice', {}, 'stow_ice' } }
  local places = require('beamngFishing/places')
  for i, c in ipairs(cases) do
    local t = wire.thing(i, wire.what(c[1], c[2]), wire.place({}, 1, 2, 3), vec3(0, 1, 0), vec3(0, 0, 1))
    local r = wire.readThing(through(t), props)
    assert(r, c[1] .. ' ' .. tostring(c[2].id))
    local look = places.look(r.look)
    h.eq(look and look.shape, c[3])
  end
  local over = function(o) return wire.readThing(through(wire.thing(1, wire.what('lantern', {}), wire.place({}, 0, 0, 0), vec3(1, 0, 0), vec3(0, 0, 1), o)), props).over end
  h.eq(over({ over = 0.18 }), 0.18, 'how high over the ground') h.eq(over({ over = 0.18, held = true }), nil, 'not in the hands')
  h.eq(over({ over = 9 }), nil, 'nor high up') h.eq(over(), nil)
  local lit = wire.readThing(through(wire.thing(1, wire.what('lantern', { lit = true }), wire.place({}, 0, 0, 0), vec3(1, 0, 0), vec3(0, 0, 1))), props)
  h.eq(lit.lit, true)
  local rod = wire.readThing(through(wire.thing(1, wire.what('rod', { id = 'cat' }), wire.place({}, 0, 0, 0), vec3(1, 0, 0), vec3(0, 0, 1))), props)
  h.eq(rod.look.rec.reel, 'ox', 'the reel it came with')
end

function T.packedInACar()
  local at = wire.onCar('1-0', 0.512, -1.27, 0.8)
  local r = wire.readThing(through(wire.thing(1e8 + 7, wire.what('rod', { id = 'cat' }), at, vec3(0, 1, 0), vec3(0, 0, 1))), props)
  h.eq(r.at[1], 2) h.eq(r.at[2], 51) h.eq(r.at[3], -127) h.eq(r.at[5], '1-0') h.eq(r.open, false)
  h.eq(wire.toGame({}, r.at), nil, 'nowhere in the world by itself')
  for _, bad in ipairs({ { 2, 1, 1, 1 }, { 2, 1, 1, 1, 'x' }, { 2, 1, 1, 1, '1-0; quit()' }, { 2, 1e6, 0, 0, '1-0' }, { 2, 1, 1, 1, 5 }, { 2, 1, 1, 1, '1-1234567890123' } }) do
    h.eq(wire.readPlace(bad), nil)
  end
  local a = wire.thing(1, wire.what('ice', {}), wire.onCar('0-0', 1, 1, 1), vec3(0, 1, 0), vec3(0, 0, 1))
  local b = wire.thing(1, wire.what('ice', {}), wire.onCar('0-1', 1, 1, 1), vec3(0, 1, 0), vec3(0, 0, 1))
  h.eq(wire.same(a, a), true) h.eq(wire.same(a, b), false, 'in another car')
  local p = { time = 1, phase = 'off', at = wire.place({}, 1, 2, 3), yaw = 0, car = '1-0', seat = 'FR' }
  local q = wire.readPose(through(wire.pose(p)))
  h.eq(q.car, '1-0') h.eq(q.seat, 'FR')
  p.seat = nil h.eq(wire.readPose(through(wire.pose(p))).car, nil, 'a car alone is no seat')
  h.eq(wire.readPose({ s = 1, h = 1, p = wire.onCar('1-0', 0, 0, 0), y = 0, l = 0 }), nil, 'nobody stands in a car\'s frame')
end

function T.thingsNobodyKnows()
  local function read(w) return wire.readThing({ k = 1, w = w, p = { 0, 0, 0, 0 }, d = { 0, 100, 0, 0, 0, 100 } }, props) end
  assert(read({ 'reel', 'ox' }))
  for _, w in ipairs({ { 'reel', 'x' }, { 'rod', 'cat', 'x' }, { 'thing', '../car' }, { 'thing', 'nuke' }, { 'fish', 'pike', 1e9 }, { 'junk', 'car' }, { 'pack', 5 }, 'x', {} }) do
    h.eq(read(w), nil, tostring(w[2]))
  end
end

function T.onlyWhatChanged()
  local sent = {}
  local function thing(k, x, lit) return wire.thing(k, wire.what('lantern', { lit = lit }), wire.place({}, x, 0, 0), vec3(0, 1, 0), vec3(0, 0, 1)) end
  local c = wire.changes(sent, { [1] = thing(1, 0), [2] = thing(2, 5) })
  h.eq(#c.add, 2) h.eq(#c.gone, 0)
  h.eq(wire.changes(sent, { [1] = thing(1, 0.01), [2] = thing(2, 5) }), nil, 'a centimetre is nothing')
  h.eq(#wire.changes(sent, { [1] = thing(1, 0.2), [2] = thing(2, 5) }).add, 1)
  h.eq(#wire.changes(sent, { [1] = thing(1, 0.2, true), [2] = thing(2, 5) }).add, 1, 'lit')
  c = wire.changes(sent, { [2] = thing(2, 5) })
  h.eq(#c.add, 0) h.eq(c.gone[1], 1)
  h.eq(wire.changes(sent, { [2] = thing(2, 5) }), nil)
end

function T.manyInTurns()
  local sent, now = {}, {}
  for k = 1, 30 do now[k] = wire.thing(k, wire.what('ice', {}), wire.place({}, k, 0, 0), vec3(0, 1, 0), vec3(0, 0, 1)) end
  local n, looks = 0, 0
  while true do
    local c = wire.changes(sent, now)
    if not c then break end
    assert(#c.add <= wire.PER_TICK)
    n, looks = n + #c.add, looks + 1
  end
  h.eq(n, 30) h.eq(looks, 3)
end

-- BeamMP's launcher aborts on a long packet with "Zp" in it.
function T.theTwoLetters()
  local s = wire.safe(json.encode({ a = 'xZpy', b = 'ZZpp' }))
  assert(not s:find('Zp', 1, true))
  h.eq(json.decode(s).a, 'xZpy') h.eq(json.decode(s).b, 'ZZpp')
end

return T
