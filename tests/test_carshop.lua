-- carshop.lua: cars for money in the world and on the phone: made when you come near and slow, paid at the car, one ordered and handed over at your stop, your own offered and sold. The game is a small stand-in.
require('stubs')
local h = require('helpers')
local shop = require('beamngFishing/trip/carshop')
local rules = require('beamngFishing/trip/carsale')
local versions = require('beamngFishing/trip/versions')
local trunk = require('beamngFishing/trunk')
local T = {}

local V = {}
V.__index = V
V.__add = function(a, b) return setmetatable({ x = a.x + b.x, y = a.y + b.y, z = a.z + b.z }, V) end
V.__sub = function(a, b) return setmetatable({ x = a.x - b.x, y = a.y - b.y, z = a.z - b.z }, V) end
function V:length() return math.sqrt(self.x ^ 2 + self.y ^ 2 + self.z ^ 2) end

local function inWorld(fn)
  local was = { game = versions.game, look = versions.look, be = be, vec3 = vec3, you = getPlayerVehicle, level = getCurrentLevelIdentifier, ser = serialize, quat = quat, lookAt = trunk.lookAt, calc = rules.calc }
  vec3 = function(x, y, z) if type(x) == 'table' then x, y, z = x.x, x.y, x.z end return setmetatable({ x = x, y = y, z = z }, V) end
  local w = { world = {}, n = 100, said = {}, told = {}, purse = { money = 900, cars = {} }, day = 3, now = 50, off = {}, sent = {}, mine = 0, room = true }
  local function card(value, max, kind) return { Value = value, Years = { min = max - 6, max = max }, Weight = 1300, Population = 5000, ['Config Type'] = kind or 'Factory', Power = 100.4, Transmission = 'Manual', Drivetrain = 'FWD',
    preview = '/vehicles/x/y.jpg' } end
  local models = { covet = { model = { Type = 'Car', Source = versions.OFFICIAL, Name = 'Covet', default_pc = 'DX_M' }, configs = {} },
    vivace = { model = { Type = 'Car', Source = versions.OFFICIAL, Name = 'Vivace', default_pc = 'a' }, configs = { a = card(25700, 2024), b = card(41000, 2024) } },
    bastion = { model = { Type = 'Car', Source = versions.OFFICIAL, Name = 'Bastion', default_pc = 'v6' }, configs = { v6 = card(34500, 2022) } },
    crate = { model = { Type = 'Prop', Name = 'Crate' }, configs = { a = card(10, 2024) } } }
  for _, id in ipairs({ 'DXi_M', 'DX_M', 'LXi_M', 'type_L_M', '15se_M' }) do models.covet.configs[id] = card(18200, 1992) end
  versions.forget()
  versions.game = { version = function() return 'test' end, models = function() return models end, model = function(n) return models[n] end, load = function() end, save = function() end, tree = function() end }
  versions.look = function() return w.sound ~= false and 'fits' or false end
  getPlayerVehicle = function() return { getId = function() return w.sits or 1 end } end
  getCurrentLevelIdentifier = function() return 'utah' end
  serialize = function() return '{}' end
  be = { getObjectByID = function(_, id) return w.world[id] and { getPosition = function() local a = w.world[id].at return vec3(a.x, a.y, a.z) end } or nil end, getSurfaceHeightBelow = function() return 0 end,
    getObjectCount = function() local n = 0 for id in pairs(w.world) do n = math.max(n, id - 99) end return n end, getObject = function(_, i) local r = w.world[100 + i] if not r then return nil end
      return { getJBeamFilename = function() return r.model end, getId = function() return 100 + i end, getDirectionVector = function() return vec3(0, 1, 0) end, getPosition = function() return vec3(r.at.x, r.at.y, 0) end,
        getSpawnWorldOOBB = function() return { getCenter = function() return vec3(r.at.x, r.at.y, 0) end, getHalfExtents = function() return vec3(1, 2.5, 0.7) end } end } end }
  quat = function() return setmetatable({}, { __mul = function(_, v3) return v3 end }) end
  trunk.lookAt = function() return w.looks and { id = w.looks } or nil end
  w.state = { mine = { a = { id = 'a', model = 'covet', config = 'DX_M', name = 'Ibishu Covet', full = "Ibishu Covet '89", year = 1989, km = 150000, owner = 'you', at = { x = 5, y = 0, z = 0 }, units = {}, off = {}, looks = 0.7,
    engine = { km = 150000 }, fluids = {} } }, log = { cars = 1 }, last = 'a' }
  w.cx = { cars = { spawn = function(rec) if w.no then return nil end w.n = w.n + 1 w.world[w.n], rec.vid = rec, w.n return w.n end, remove = function(rec) w.world[rec.vid], rec.vid = nil, nil end, busy = function() return false end },
    items = { canSpawn = function() return true end }, P = function() return w.purse end, area = function(n) return n == 'fluids' and { apply = function(id, l) w.off[id] = l.battery end } or nil end,
    trip = function() return { seed = 7 } end, clock = function() return w.now end, tell = function(_, s) w.sent[#w.sent + 1] = s end, emit = function(n, rec) w.last = n end, banner = function(s) w.told[#w.told + 1] = s end,
    sfx = { play = function() end }, touch = function() end, save = function() end, send = function() end, gone = function() return false end, player = function() return { pos = w.pos } end,
    hands = { looker = function(l) w.looker = l end, unregister = function() end } }
  w.site = { key = 's', name = 'Service Station', x = 0, y = 0, z = 0 }
  w.goal = { name = 'Moab', x = 5000, y = 0, z = 0 }
  local api = { pumps = function() return { w.site } end, markets = function() return {} end, dealers = function() return { { id = 'dealer:x', name = 'Belasco Autos', x = 3000, y = 0, z = 0, dealer = true } } end, side = function() end,
    day = function() return w.day end, km = function(m) return math.floor(m) .. ' m' end, short = function(n) return (tostring(n):gsub('^%S+ ', '')) end, nameOf = function(m) return 'Maker ' .. m end,
    standing = function(p) if w.room then return { pos = vec3(p.x + 20, p.y, 0), q = { 0, 0, 0, 1 } } end end, fits = function() return 0 end, goal = function() return w.goal end,
    pay = function(s) if w.purse.money < s then return false end w.purse.money = w.purse.money - s return true end, say = function(s) w.said[#w.said + 1] = s end, book = function() w.books = (w.books or 0) + 1 end,
    way = function(p) w.way = p return true end }
  package.loaded['beamngFishing/profile'] = package.loaded['beamngFishing/profile'] or require('beamngFishing/profile')
  local earn = package.loaded['beamngFishing/profile'].earn
  package.loaded['beamngFishing/profile'].earn = function(p, v) p.money = p.money + v end
  shop.setup(w.cx, function() return w.state, { prices = 1 } end, api) shop.on(true)
  function w.wait(n, x, speed) w.pos = vec3(x or 0, 0, 0) for _ = 1, n do w.now = w.now + 1 shop.slow(1, w.pos, speed or 0) end end
  function w.list(kind) local l = {} for _, c in ipairs(shop.view(w.pos).list) do if c.kind == kind then l[#l + 1] = c end end return l end
  function w.count() local n = 0 for _ in pairs(w.world) do n = n + 1 end return n end
  local ok, err = pcall(fn, w)
  shop.on(false)
  package.loaded['beamngFishing/profile'].earn = earn
  quat = was.quat
  versions.game, versions.look, be, vec3, getPlayerVehicle, getCurrentLevelIdentifier, serialize, trunk.lookAt, rules.calc = was.game, was.look, was.be, was.vec3, was.you, was.level, was.ser, was.lookAt, was.calc
  versions.forget()
  assert(ok, err)
end

-- (a day on which something stands there)
local function busy(w) for d = 0, 40 do w.day = d shop.rebased() w.pos = vec3(0, 0, 0) if #w.list('used') >= 2 and w.list('used')[1].at == 'Service Station' then return true end end end

function T.they_stand_there_when_you_come_and_slow_down()
  inWorld(function(w)
    assert(busy(w), 'on some day')
    local l = w.list('used')
    h.eq(l[1].at, 'Service Station') h.eq(l[1].here, true) assert(l[1].price > 50 and l[1].pic and #l[1].bars == 4 and l[1].whole > 0 and #l[1].facts == 3) h.eq(w.count(), 0)
    w.wait(4, 160, 25)
    h.eq(w.count(), 0, 'driving by')
    w.wait(2, 160, 5)
    h.eq(w.count(), 1, 'slow: one') w.wait(8, 60, 0)
    local n = 0
    for _, e in ipairs(shop.dev.offers()) do if e.site.name == 'Service Station' then n = n + 1 end end
    h.eq(w.count(), n, 'each once')
    for a, x in pairs(w.world) do for b, y in pairs(w.world) do if a < b then h.eq(shop.inWay({ x.at.x, x.at.y }, { 0, 1 }, { 1, 2.5 }, { y.at.x, y.at.y }, { 0, 1 }, { 1, 2.5 }), false, 'each can drive off') end end end
    for _, rec in pairs(w.world) do h.eq(rec.owner, 'sale') assert(rec.fluids.battery < 0.05, 'its battery is off') h.eq(w.state.mine[rec.id], nil) assert(rec.id:match('^sale%d+$'), rec.id) end
    w.wait(2, 900, 0)
    h.eq(w.count(), 0, 'left behind: gone') w.wait(8, 60, 0) h.eq(w.count(), n, 'and there again')
    w.day = w.day + 30
    w.wait(8, 150, 0)
    for _, rec in pairs(w.world) do assert(shop.of(rec.vid)) end
  end)
end

-- (25 December 2026, in the game: three of them bumper to bumper, the one that was bought went nowhere)
function T.nobody_is_parked_in()
  local function way(x, y, a) a = math.rad(a or 0) return shop.inWay({ 0, 0 }, { 0, 1 }, { 1, 2.5 }, { x, y }, { math.sin(a), math.cos(a) }, { 1, 2.5 }) end
  h.eq(way(0, 5.4), true, 'bumper to bumper') h.eq(way(0, -5.4), true) h.eq(way(0, 9), true, 'before its nose') h.eq(way(0, -9), true, 'it stands before the other\'s') h.eq(way(0, 12), false) h.eq(way(2.5, 0), true, 'no door opens') h.eq(way(3.1, 0), false)
  h.eq(way(3.6, 4.5), false) h.eq(way(0, 6.5, 90), true, 'across its way') h.eq(way(5, 0, 90), false, 'it drives away from it') h.eq(way(-6, 0, 90), true, 'it would drive into it')
end

function T.paid_at_the_car()
  inWorld(function(w)
    busy(w)
    w.wait(8, 60, 0)
    local key, rec = next(shop.dev.out())
    h.eq(w.looker.look(), nil, 'nothing looked at')
    w.looks = rec.vid
    local c = w.looker.look()
    h.eq(c.name, rec.full) assert(c.detail:find(' km$')) h.eq(c.level, (require('beamngFishing/trip/carsale').whole(rec))) h.eq(c.keys[1].text, 'Buy · $' .. rec.price)
    w.purse.money = rec.price - 1
    c.use() h.eq(w.state.mine[rec.id], nil) assert(w.told[#w.told]:find('short'))
    w.purse.money = rec.price + 100
    c.use()
    h.eq(w.state.mine[rec.id], nil, 'asked twice') c = w.looker.look() assert(c.keys[1].text:find('Confirm'))
    c.use()
    h.eq(w.state.mine[rec.id], rec) h.eq(rec.owner, 'you') h.eq(w.purse.money, 100) assert(w.off[rec.vid] > 0.5, 'its battery on') h.eq(w.state.log.cars, 2) h.eq(w.last, 'adopted') h.eq(w.books, 1)
    h.eq(w.looker.look(), nil, 'no longer for sale')
    for _, x in ipairs(w.list('used')) do assert(x.id ~= key, 'nor on the list') end
    w.wait(6, 60, 0)
    local n = 0
    for _, r in pairs(w.world) do if r.id == rec.id then n = n + 1 end end
    h.eq(n, 1) w.wait(2, 900, 0) assert(w.world[rec.vid], 'yours stays')
  end)
end

function T.a_new_one_comes_to_your_stop()
  inWorld(function(w)
    w.wait(8, 0, 0)
    local l = w.list('new')
    h.eq(#l, 2, 'a Vivace, a Bastion') assert(l[1].price < l[2].price and l[1].short) h.eq(l[1].sub:find('new') ~= nil, true) h.eq(l[1].bars, nil)
    h.eq((shop.ui('carorder', l[1].id)), false, 'too dear')
    w.purse.money = 20000
    h.eq((shop.ui('carorder', 'covet/DX_M')), false, 'nobody makes that one') w.goal = nil h.eq((shop.ui('carorder', l[1].id)), false, 'nowhere to bring it') w.goal = { name = 'Moab', x = 5000, y = 0, z = 0 }
    w.sound = false h.eq((shop.ui('carorder', l[1].id)), false, 'one that is no good') h.eq(w.purse.money, 20000) w.sound = nil
    h.eq((shop.ui('carorder', l[1].id)), true) h.eq(w.purse.money, 20000 - l[1].price) h.eq((shop.ui('carorder', l[2].id)), false, 'one at a time') assert(shop.view(w.pos).waits)
    w.wait(5, 4000, 0) h.eq(w.count(), 0)
    w.room = false w.wait(5, 4900, 0) h.eq(w.count(), 0) assert(w.state.sale.order, 'no room there: it is not lost')
    w.room = true w.wait(5, 4900, 0)
    h.eq(w.count(), 1) h.eq(w.state.sale.order, nil)
    local _, rec = next(w.world)
    h.eq(rec.owner, 'you') h.eq(w.state.mine[rec.id], rec) h.eq(rec.fluids.fuel, 1) assert(rec.km < 50) assert(w.said[#w.said]:find('delivered'))
  end)
end

function T.yours_offered_and_sold()
  inWorld(function(w)
    w.wait(2, 0, 0)
    local mine = w.list('mine')[1]
    h.eq(mine.id, 'a') assert(mine.price > 100) h.eq(mine.line, 'Here') assert(mine.now and mine.now < mine.price, 'at a station: at once, for less')
    h.eq((shop.ui('carsell', 'a')), false, 'nobody has offered') h.eq((shop.ui('carask', 'a')), true) h.eq(w.list('mine')[1].asks, true)
    w.now = w.now + rules.OFFER_S[1] - 60 w.wait(1) h.eq(w.list('mine')[1].offer, nil)
    w.now = w.now + rules.OFFER_S[2] w.wait(2, 2000)
    local o = w.list('mine')[1].offer
    assert(o and o.price < mine.price and o.from) assert(w.said[#w.said]:find('Offer: $', 1, true)) h.eq(#w.said, 1, 'said once') h.eq(w.list('mine')[1].now, nil, 'far from any dealer')
    w.purse.cars.a = { things = { {}, { rec = { kind = 'camp', id = 'catalogue' } }, {} } }
    local ok, why = shop.ui('carsell', 'a')
    h.eq(ok, false) h.eq(why, 'Unload first: 2 things') w.purse.cars.a = nil
    w.state.mine.a.vid, w.sits = 1, 1 h.eq((shop.ui('carsell', 'a')), false, 'you sit in it') w.sits, w.state.mine.a.vid = 2, nil
    local money = w.purse.money
    h.eq((shop.ui('carsell', 'a')), true) h.eq(w.purse.money, money + o.price) h.eq(w.state.mine.a, nil) h.eq(w.state.last, nil) h.eq(#w.list('mine'), 0) h.eq(next(w.state.sale.asks), nil)
  end)
  inWorld(function(w)                                    -- (an offer not taken: another comes; kept after all; at once)
    w.wait(1) shop.ui('carask', 'a') w.now = w.now + rules.OFFER_S[2] + 1 w.wait(1) assert(w.list('mine')[1].offer)
    w.day = w.day + 3 w.wait(1) h.eq(w.list('mine')[1].offer, nil) h.eq(w.list('mine')[1].asks, true)
    h.eq((shop.ui('carkeep', 'a')), true) h.eq(w.list('mine')[1].asks, nil)
    local now, money = w.list('mine')[1].now, w.purse.money
    h.eq((shop.ui('cardeal', 'a')), true) h.eq(w.purse.money, money + now)
  end)
end

-- (one that was bought and never driven has no shape written down: made anew when the road is gone on with, it came back smooth)
function T.its_dents_come_back_with_it()
  inWorld(function(w)
    local function dents() local n = 0 for _, s in ipairs(w.sent) do if s:find('bfishWreck.dress', 1, true) then n = n + 1 end end return n end
    local rec = { id = 'sale12', seed = 4, dress = { hits = { {} } }, at = { x = 900, y = 0, z = 0 } }
    w.world[50] = rec
    shop.worn(50, rec, true) h.eq(dents(), 0, 'not before it stands') w.wait(3) h.eq(dents(), 1) w.wait(5) h.eq(dents(), 1, 'once')
    shop.worn(50, rec) w.wait(3) h.eq(dents(), 1, 'not when the workshop has rebuilt it')
    rec.shape = 'a.json' shop.worn(50, rec, true) w.wait(3) h.eq(dents(), 1, 'its shape has them')
    rec.shape, rec.id = nil, 'w17' shop.worn(50, rec, true) w.wait(3) h.eq(dents(), 1, "a wreck's are the world's affair")
  end)
end

-- (a car that wouldn't last, as a Bolide once: nobody is to pay for one)
function T.what_would_not_last_is_not_sold()
  local was, wrecks = shop.NOT_YET, require('beamngFishing/trip/wrecks')
  inWorld(function(w)
    shop.NOT_YET = { vivace = true }
    for _, m in ipairs(wrecks.MODELS) do if m.model ~= 'covet' and m.model ~= 'bastion' then shop.NOT_YET[m.model] = true end end
    busy(w) w.wait(60, 9000) for _ = 1, 30 do shop.view(w.pos) end
    for _, c in ipairs(w.list('new')) do assert(not c.id:find('vivace'), c.id) end h.eq(#w.list('new'), 1)
    assert(#w.list('used') > 0) for _, c in ipairs(w.list('used')) do assert(c.name:find('Covet') or c.name:find('Bastion'), c.name) end
  end)
  shop.NOT_YET = was
  h.eq(next(was), nil, 'none now')
end

-- A used one's gearbox gets what its bar says once, the way the game writes it; from then on the game's own word on it is the bar.
function T.the_gearbox_is_the_games_own()
  inWorld(function(w)
    local one = { gearbox = { km = 200000, harm = 5 }, at = { x = 900, y = 0, z = 0 } }
    w.world[5] = one shop.worn(5, one) h.eq(#w.sent, 0, 'not at once: the workshop gives every part its km first, and a gearbox its health with it')
    h.eq(shop.says(one, { gearbox = { km = 200000, harm = 1 } }), true) h.eq(one.gearbox.harm, 5, 'nor is it asked before that')
    w.wait(3) assert(w.sent[1]:find('bfishGearbox.set(5.000,200000.0)', 1, true), w.sent[1])
    shop.worn(5, { gearbox = { km = 200000, harm = 5 }, shape = 'a.json' }) shop.worn(5, { gearbox = { km = 1, harm = 1 } }) shop.worn(5, {}) w.wait(3) h.eq(#w.sent, 1, 'it is in its shape, it is sound, it is nobody\'s for sale')
    w.world[7] = w.state.mine.a w.state.mine.a.vid = 7
    w.wait(shop.ASK_S + 1) local n = 0 for _, s in ipairs(w.sent) do if s:find('bfishGearbox.tell()', 1, true) then n = n + 1 end end assert(n >= 1 and n <= 2, n)
    h.eq(shop.says(w.state.mine.a, { gearbox = { km = 200000, harm = 8 } }), true) h.eq(w.list('mine')[1].bars[2].v, 0) h.eq(shop.says(w.state.mine.a, {}), false)
  end)
  local was = { powertrain, obj, electrics }
  local told, set
  local box = { damageFrictionCoef = 2, synchroWear = { [1] = 0.1 } }
  function box:getPartCondition() return 1, { damageFrictionCoef = self.damageFrictionCoef, synchroWear = self.synchroWear, isBroken = false } end
  function box:setPartCondition(_, m, s) set = { m, s } self.damageFrictionCoef, self.synchroWear = s.damageFrictionCoef, s.synchroWear end
  powertrain, obj, electrics = { getDevice = function(n) return n == 'gearbox' and box or nil end }, { getId = function() return 9 end, queueGameEngineLua = function(_, s) told = s end }, { values = { odometer = 12345000 } }
  local g = dofile(ROOT .. '/mod/beamng_fishing/lua/vehicle/extensions/bfishGearbox.lua')
  g.set(5, 200000) h.eq(set[1], 2e8) h.eq(set[2].damageFrictionCoef, 5) h.eq(box.synchroWear[1], 0.1, 'the rest as it was') g.set(3, 200000) h.eq(box.damageFrictionCoef, 5, 'never better by it')
  g.tell() assert(told:find('gearbox={km=12345.0,harm=5.000,broken=false}', 1, true), told)
  powertrain = { getDevice = function() end } g.set(5, 1) g.tell()
  powertrain, obj, electrics = was[1], was[2], was[3]
end

function T.the_way_there()
  inWorld(function(w)
    busy(w)
    local l = w.list('used')
    h.eq((shop.ui('carway', l[1].id)), true) h.eq(w.way.name, 'Service Station') h.eq((shop.ui('carway', 'nothing')), false)
    w.state.mine = nil h.eq((shop.ui('carway', l[1].id)), false) h.eq(shop.view(w.pos), nil)
  end)
end

return T
