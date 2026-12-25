-- Car parts for money where they are (trip/shop.lua): a stand's used ones on their tarpaulin, what was ordered at the stop, bought, lifted, left lying. The game is a small stand-in.
require('stubs')
local h = require('helpers')
local shop = require('beamngFishing/trip/shop')
local book = require('beamngFishing/trip/book')
local cat = require('beamngFishing/trip/catalogue')
local wanted = require('beamngFishing/trip/wanted')
local cars = require('beamngFishing/trip/cars')
local parts = require('beamngFishing/trip/parts')
local toy = require('toycar')
local T = {}

local V = {}
V.__index = V
V.__add = function(a, b) return setmetatable({ x = a.x + b.x, y = a.y + b.y, z = a.z + b.z }, V) end
V.__sub = function(a, b) return setmetatable({ x = a.x - b.x, y = a.y - b.y, z = a.z - b.z }, V) end
V.__mul = function(a, b) if type(a) == 'number' then a, b = b, a end return setmetatable({ x = a.x * b, y = a.y * b, z = a.z * b }, V) end
function V:length() return math.sqrt(self.x ^ 2 + self.y ^ 2 + self.z ^ 2) end
function V:cross(b) return setmetatable({ x = self.y * b.z - self.z * b.y, y = self.z * b.x - self.x * b.z, z = self.x * b.y - self.y * b.x }, V) end

local function inWorld(fn)
  local was = { configOf = cars.configOf, book = cat.book, loose = parts.loose, vehicles = core_vehicles, camera = core_camera, be = be, vec3 = vec3, hooks = guihooks, deepcopy = deepcopy }
  vec3 = function(x, y, z) return setmetatable({ x = x, y = y, z = z }, V) end
  local function copy(x) if type(x) ~= 'table' then return x end local o = {} for k, v in pairs(x) do o[k] = copy(v) end return o end
  deepcopy = copy
  core_vehicles = { getModel = function() return { model = { Brand = 'Nobody', Name = 'Toy' }, configs = { base = {} } } end }
  core_camera = { getPosition = function() return vec3(0, 0, 0) end }
  guihooks = { trigger = function() end }
  be = { getObjectByID = function() end, getSurfaceHeightBelow = function(_, p) return p.z > -5 and 0 or -1e6 end }
  cars.configOf = function(r) return { partsTree = toy.tree() }, r.config or 'base' end
  cat.book = function() return toy.book end
  local w = { world = {}, n = 0, said = {}, told = {}, purse = { money = 900, dropped = {}, pack = {}, cars = {} }, day = 1, made = 0 }
  parts.loose = function(place, model, cond, how)
    w.made = w.made + 1
    if w.broken then return nil end
    -- (the part that was asked for: the last of the trees)
    for path, tree in pairs(how.parts) do if path ~= '' then return { kind = 'camp', id = 'part', unit = place, part = w.other or tree.chosenPartName, model = model, cond = cond, name = place, half = { 0.3, 0.2, 0.1 }, tree = tree } end end
  end
  w.state = { mine = { a = { id = 'a', model = 'toy', config = 'base', name = 'Nobody Toy', owner = 'you', at = { x = 0, y = 0, z = 0 }, units = { bonnet = { cond = 0.2 } } } }, log = { km = 5, days = 1 }, leg = 1 }
  local items = {
    kindOf = function(r) return r.id end, canSpawn = function() return true end, all = function() return w.world end, get = function(id) return w.world[id] end, remove = function(id) w.world[id] = nil end,
    spawn = function(kind, rec, pos) w.n = w.n + 1 w.world[w.n] = { kind = kind, data = rec, pos = pos } return w.n end,
    frame = function(id) return w.world[id] and { centre = w.world[id].pos } end,
  }
  w.cx = { cars = cars, items = items, P = function() return w.purse end, area = function() end, trip = function() return { seed = 7 } end, clock = function() return w.clock or 50 end, saveProfile = function() end, save = function() end,
    touch = function() end, sfx = { play = function() end }, openBook = function() end, gone = function() return false end, banner = function(s) w.told[#w.told + 1] = s end,
    hands = { register = function(t) if t.grab then w.tool = t end end, unregister = function() end }, visuals = { shapeOr = function(a) return a end, place = function(k) w.drawn[k] = true end } }
  w.site = { id = 'm1', name = 'Stand', x = 0, y = 0, z = 0 }
  local api = { pay = function(s, what) w.purse.money = w.purse.money - s w.told[#w.told + 1] = what end, km = tostring, short = function(n) return (tostring(n):gsub('^%S+ ', '')) end, say = function(s) w.said[#w.said + 1] = s end,
    day = function() return w.day end, nameOf = function() return 'Nobody Toy' end, places = function() return {} end,
    market = function(pos) if w.site then return w.site, (pos - vec3(w.site.x, w.site.y, 0)):length() end end, site = function() return w.site end, stand = function() return vec3(0, 0, 0), vec3(0, 1, 0) end }
  local get = function() return w.state, { prices = 1 } end
  wanted.setup(function() return w.state end, nil, function() return 5 end)
  wanted.forget()
  book.setup(w.cx, get, api) book.on(true)
  shop.setup(w.cx, get, api) shop.on(true)
  function w.wait(n, pos) for _ = 1, n do shop.slow(1, pos or vec3(5, 0, 0)) for _ = 1, 60 do book.update(0.016) end end end
  function w.count() local n = 0 for _ in pairs(w.world) do n = n + 1 end return n end
  function w.sale(what) for id, it in pairs(w.world) do if it.data.sale and (what == nil or it.data.sale:find(what)) then return id, it end end end
  local ok, err = pcall(fn, w)
  shop.on(false) book.on(false)
  cars.configOf, cat.book, parts.loose, core_vehicles, core_camera, be, vec3, guihooks, deepcopy = was.configOf, was.book, was.loose, was.vehicles, was.camera, was.be, was.vec3, was.hooks, was.deepcopy
  assert(ok, err)
end

function T.a_stands_parts_are_laid_out_one_after_the_other_and_go_when_you_go()
  inWorld(function(w)
    w.wait(1)
    assert(w.count() <= 1, 'all at once')
    w.wait(25)
    local s = w.state.stands.m1
    local n = 0
    for _, t in ipairs(s.things) do n = n + (t.count or 1) end
    h.eq(w.count(), n + 1, "with the catalogue your car hasn't got")
    w.drawn = {}
    w.tool.draw({})
    assert(w.drawn.tripTarpm1)
    w.wait(2, vec3(500, 0, 0))
    h.eq(w.count(), 0)
    w.wait(25)
    h.eq(w.count(), n + 1, 'and there again')
    h.eq(#w.purse.dropped, 0, 'nobody owns them')
  end)
end

function T.a_ware_is_bought_with_e_and_not_carried_off()
  inWorld(function(w)
    w.wait(25)
    local id, it = w.sale('^m1:%d')
    local key = it.data.sale
    local card = w.tool.card(id)
    assert(card.detail:find('used') and not card.detail:find('nil'), card.detail)
    assert(w.tool.keys(id)[1].text:find('^Buy'))
    assert(w.tool.grab(id) == true, 'the left button carried it off')
    h.eq(w.purse.money, 900)
    w.purse.money = 1
    assert(w.tool.use(id))
    h.eq(#w.purse.dropped, 0) assert(w.told[#w.told]:find('you have %$1'))
    w.purse.money = 900
    assert(w.tool.use(id))
    assert(w.purse.money < 900)
    assert(#w.purse.dropped >= 1 and it.data.sale == nil and it.data.find == nil and it.data.key == w.purse.dropped[1].key or #w.purse.dropped > 1)
    assert(w.tool.use(id) == nil, 'it is an ordinary thing now')
    -- it doesn't come back
    w.wait(2, vec3(500, 0, 0)) w.world = {} w.wait(25)
    for _, x in pairs(w.world) do assert(x.data.sale ~= key) end
  end)
end

function T.a_catalogue_for_a_dollar_once()
  inWorld(function(w)
    w.wait(25)
    local id, it = w.sale('book')
    h.eq(it.data.id, 'catalogue') h.eq(it.data.model, 'toy')
    assert(w.tool.use(id))
    h.eq(w.purse.money, 899)
    w.wait(2, vec3(500, 0, 0)) w.wait(25)
    assert(not w.sale('book'), 'another one')
  end)
end

local function ordered(w, id, count)
  w.site = nil
  local g = assert(cat.find(cat.list({ tree = toy.tree(), stock = toy.tree(), model = 'toy', book = toy.book }), id))
  wanted.add(wanted.from(g, toy.CAR))
  local o = assert(cat.order(w.state, { good = g, car = { id = 'a', name = 'Toy', model = 'toy', config = 'base', parts = {} }, to = { kind = 'stop', name = 'Bay', x = 40, y = 0, z = 0, wait = 0 }, now = 50, money = 900 }))
  h.eq(o.count, count)
  w.purse.money = w.purse.money - o.price
  return o
end

function T.what_was_ordered_lies_at_the_stop_and_is_taken()
  inWorld(function(w)
    local o = ordered(w, 'exhaust:toy_exhaust_ss')
    w.wait(3, vec3(400, 0, 0))
    h.eq(w.count(), 0)
    assert(w.said[1]:find('at Bay'), w.said[1])
    w.wait(4, vec3(40, 0, 0))
    local id, it = w.sale('order:' .. o.n)
    h.eq(it.data.part, 'toy_exhaust_ss')
    h.eq(w.tool.keys(id)[1].text, 'Take · paid')
    local paid = w.purse.money
    assert(w.tool.grab(id) == nil, 'what is paid for is simply lifted')
    h.eq(w.purse.money, paid)
    h.eq(#w.state.orders, 0) h.eq(#w.purse.dropped, 1)
    h.eq(#wanted.list(), 0)
    assert(w.said[#w.said]:find('removed from wanted parts'))
    w.wait(4, vec3(40, 0, 0))
    h.eq(w.count(), 1, 'no second one')
  end)
end

function T.four_wheels_are_four_wheels()
  inWorld(function(w)
    local o = ordered(w, 'wheel:alloy_F', 4)
    w.wait(4, vec3(40, 0, 0))
    h.eq(w.count(), 4)
    h.eq(w.made, 1, 'made once, the others are like it')
    assert(w.tool.use((w.sale('order:' .. o.n))))
    h.eq(#w.purse.dropped, 4)
    local keys = {}
    for _, r in ipairs(w.purse.dropped) do assert(not keys[r.key], 'two with one key') keys[r.key] = true end
  end)
end

function T.long_things_lie_along_the_tarpaulin_and_nothing_over_its_end()
  local c = shop.corner()
  local x, y, turned = shop.next(c, { 0.3, 1.5, 0.1 })      -- (an exhaust)
  assert(turned) h.near(x, -0.1, 1e-9) h.near(y, -shop.HALF[2] + 0.3, 1e-9)
  local x2, y2, t2 = shop.next(c, { 0.2, 0.2, 0.2 })
  assert(not t2 and y2 > y, 'a new row') h.near(x2, -shop.HALF[1] + 0.2, 1e-9)
  local x3, y3 = shop.next(c, { 0.2, 0.2, 0.2 })
  assert(x3 > x2 + 0.4) h.near(y3, y2, 1e-9)
end

function T.never_the_ordinary_part_in_its_place()
  for _, how in ipairs({ 'broken', 'other' }) do
    inWorld(function(w)
      w[how] = how == 'other' and 'toy_exhaust' or true
      ordered(w, 'exhaust:toy_exhaust_ss')
      w.wait(4, vec3(40, 0, 0))
      h.eq(w.count(), 0) h.eq(#w.state.orders, 0)
      h.eq(w.purse.money, 900)
      assert(w.said[#w.said]:find('Not available'))
    end)
  end
end

return T
