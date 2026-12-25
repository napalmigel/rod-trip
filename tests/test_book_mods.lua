-- The catalogue of a car out of a mod: no make, no picture, parts without names, prices or weights, hundreds of them in one place, a mod that's gone later (trip/book.lua, catalogue.lua,
-- shop.lua). The mod is made up here.
require('stubs')
local h = require('helpers')
local cat = require('beamngFishing/trip/catalogue')
local book = require('beamngFishing/trip/book')
local wanted = require('beamngFishing/trip/wanted')
local shop = require('beamngFishing/trip/shop')
local cars = require('beamngFishing/trip/cars')
local T = {}

local PARTS = {}
local function slot(name, default) return { name = name, allowTypes = { name }, denyTypes = {}, default = default or '' } end
PARTS.my_race_thing = { slotType = 'main', slots2 = { slot('my_race_thing_engine', 'my_race_thing_engine'), slot('my_race_thing_hood', 'my_race_thing_hood'), slot('my_race_thing_bumper_F', 'my_race_thing_bumper_F') } }
PARTS.my_race_thing_engine = { slotType = 'my_race_thing_engine', slots2 = { slot('my_race_thing_exhaust', 'my_race_thing_exhaust') } }                     -- (no information at all)
PARTS.my_race_thing_engine_v12 = { slotType = 'my_race_thing_engine', information = { name = '', value = 0 }, slots2 = { slot('my_race_thing_exhaust', 'my_race_thing_exhaust') } }
PARTS.my_race_thing_exhaust = { slotType = 'my_race_thing_exhaust', information = { name = 'ui.vehicleconfig.nobody.translated.this' } }
PARTS.my_race_thing_exhaust_b = { slotType = 'my_race_thing_exhaust', information = { name = 'Loud One', value = 'lots' } }
PARTS.my_race_thing_hood = { slotType = 'my_race_thing_hood', information = { name = 'Hood', value = 400 }, nodes = { { 'id' }, { nodeWeight = 6 }, { 'a', 0, 0, 0 }, { 'b', 0, 0, 0 } } }
for i = 1, 400 do
  PARTS['my_race_thing_hood_' .. i] = { slotType = 'my_race_thing_hood', information = i % 2 == 0 and { name = 'Hood ' .. i, value = 100 + i } or {} }
end
PARTS.my_race_thing_hood_long = { slotType = 'my_race_thing_hood', information = { name = string.rep('Extremely Long Vented Carbon ', 9), value = 900 } }
PARTS.my_race_thing_bumper_F = { slotType = 'my_race_thing_bumper_F', information = { name = 'Bumper', value = 100 } }
PARTS.my_race_thing_license_plate = { slotType = 'my_race_thing_bumper_F', information = { name = 'Plate', value = 0 } }

local files = {
  part = function(name) return PARTS[name] end,
  fit = function(s)
    local out = {}
    for name, p in pairs(PARTS) do if p.slotType == s.allowTypes[1] then out[#out + 1] = name end end
    table.sort(out)
    return out
  end,
  say = function(name) return (PARTS[name].information or {}).name end,
}
local function treeOf(put)
  local function make(name, path)
    local n = { chosenPartName = name, path = path }
    for _, s in ipairs((PARTS[name] or {}).slots2 or {}) do
      n.children = n.children or {}
      local child = make(put and put[path .. s.name .. '/'] or s.default, path .. s.name .. '/')
      child.suitablePartNames = files.fit(s)
      n.children[s.name] = child
    end
    return n
  end
  return make('my_race_thing', '/')
end
local function goods() return cat.list({ tree = treeOf(), model = 'my_race_thing', book = files }) end

-- (nothing in what the screen gets reads as a hole in it)
local function clean(x, where)
  where = where or 'view'
  if type(x) == 'table' then for k, v in pairs(x) do clean(v, where .. '.' .. tostring(k)) end
  elseif type(x) == 'string' then assert(not x:find('nil') and not x:find('ui%.vehicle') and not x:find('nan'), where .. ': ' .. x)
  elseif type(x) == 'number' then assert(x == x and x < math.huge, where) end
end

function T.a_car_without_make_or_name_is_called_by_its_file()
  local name, years, make, own = book.title(nil, 'my_race_thing')
  h.eq(name, 'My race thing') h.eq(years, nil) h.eq(make, nil) h.eq(own, 'My race thing')
  h.eq((book.title({ Name = '  ', Brand = '' }, 'x5')), 'X5')
end

function T.a_part_without_a_name_is_called_by_its_file_too()
  h.eq(cat.plain('my_race_thing_engine_v12', 'my_race_thing'), 'Engine v12')
  h.eq(cat.plain('my_race_thing', 'my_race_thing'), 'My race thing')
  h.eq(cat.plain('', 'x'), 'Part')
  h.eq(assert(cat.find(goods(), 'exhaust:my_race_thing_exhaust')).name, 'Exhaust')
end

function T.no_price_is_guessed_from_the_others_there()
  local l = goods()
  for _, g in ipairs(l) do
    assert(g.price and g.price > 1, g.id .. ' costs nothing')
    assert(g.kg and g.kg > 0, g.id .. ' weighs nothing')
    assert(g.name and #g.name > 0)
  end
  local g = cat.find(l, 'bonnet:my_race_thing_hood_1')
  assert(g.guessed and g.value > 100 and g.value < 501, g.value)
  h.eq(g.kg, 12)                                       -- (as the only one that says)
  -- nothing there says anything: what such a thing costs elsewhere
  g = cat.find(l, 'engine:my_race_thing_engine_v12')
  h.eq(g.value, cat.GUESS.engine[1]) h.eq(g.kg, cat.GUESS.engine[2])
  assert(g.big)
  assert(not cat.find(l, 'bumper_F:my_race_thing_license_plate'), 'a number plate is no bumper')
end

function T.four_hundred_in_one_place()
  local l = goods()
  local asked = {}
  local p = book.pages({ goods = l, sel = { place = 'bonnet' }, money = 50, own = true, does = function(_, i) asked[#asked + 1] = i end })
  h.eq(#p.options, 402)
  h.eq(asked[1], 1) h.eq(asked[402], 402)
  clean(p)
end

function T.a_place_nobody_has_a_word_for_has_a_chapter_and_none_has_none()
  local function odd(tree)
    local n = (tree.children or {}).my_race_thing_hood
    return n and { flux = { id = 'flux', kind = 'flux', group = 'other', name = 'Flux capacitor', path = '/flux/', part = '', slot = { path = '/flux/', chosenPartName = '', suitablePartNames = { 'my_race_thing_hood_2' } } } } or {}
  end
  local p = book.pages({ goods = goods() })
  for _, g in ipairs(p.groups) do assert(g.id ~= 'other') end
  table.insert(cat.sources, odd)
  local ok, err = pcall(function()
    p = book.pages({ goods = goods(), sel = { place = 'flux' } })
    h.eq(p.groups[#p.groups].name, 'Other')
    h.eq(p.where, 'Flux capacitor')
    h.eq(p.groups[#p.groups].places[1].now, nil)
  end)
  table.remove(cat.sources)
  assert(ok, err)
end

------------------------------------------------------------------------------------------
-- the book itself, opened

local was = {}
local function world(more)
  was = { configOf = cars.configOf, book = cat.book, vehicles = core_vehicles, camera = core_camera, hooks = guihooks, be = be, vec3 = vec3, there = cat.there }
  local V = {}
  V.__index = V
  V.__sub = function(a, b) return setmetatable({ x = a.x - b.x, y = a.y - b.y, z = a.z - b.z }, V) end
  function V:length() return math.sqrt(self.x ^ 2 + self.y ^ 2 + self.z ^ 2) end
  vec3 = function(x, y, z) return setmetatable({ x = x, y = y, z = z }, V) end
  local w = { sent = {}, said = {}, purse = { money = 900 } }
  local rec = { id = 'a', model = 'my_race_thing', config = 'only', name = 'My race thing', owner = 'you', at = { x = 3, y = 0, z = 0 } }
  w.state = { mine = more and more.mine or { a = rec }, log = { km = 5, days = 1 }, leg = 1 }
  core_vehicles = { getModel = function(m) return m == 'my_race_thing' and { model = {}, configs = { only = {} } } or nil end }
  core_camera = { getPosition = function() return vec3(0, 0, 0) end }
  guihooks = { trigger = function(_, v) w.sent[#w.sent + 1] = v end }
  be = { getObjectByID = function() end }
  cars.configOf = function(r) return r.model == 'my_race_thing' and r.config and { partsTree = treeOf() } or nil, r.config end
  cat.book = function() return files end
  w.cx = { cars = cars, P = function() return w.purse end, area = function() end, trip = function() return { seed = 7 } end, clock = function() return 50 end, saveProfile = function() end, save = function() end, touch = function() end,
    sfx = { play = function() end }, openBook = function() w.opened = true end, hands = { register = function() end, unregister = function() end }, items = { all = function() return {} end, canSpawn = function() return false end }, gone = function() return false end }
  local api = { pay = function(s) w.purse.money = w.purse.money - s end, km = function(m) return m .. ' m' end, short = function(n) return tostring(n) end, say = function(s) w.said[#w.said + 1] = s end,
    places = function() return { stops = { { name = 'Bay', x = 2000, y = 0, z = 0 } }, leg = 1, dist = function(p) return p.x end } end, market = function() end, site = function() end }
  local get = function() return w.state, { prices = 1 } end
  wanted.setup(function() return w.state end, nil, function() return 5 end)
  book.setup(w.cx, get, api) book.on(false)
  shop.setup(w.cx, get, api) shop.on(false)
  return w
end
local function back()
  book.on(false)
  cars.configOf, cat.book, core_vehicles, core_camera, guihooks, be, vec3, cat.there = was.configOf, was.book, was.vehicles, was.camera, was.hooks, was.be, was.vec3, was.there
end
local function inWorld(fn, more)
  local w = world(more)
  local ok, err = pcall(fn, w)
  back()
  assert(ok, err)
end

local function read(w)
  assert(book.open({ kind = 'camp', id = 'catalogue', model = 'my_race_thing' }))
  book.opened(true)
  local frames = 0
  while w.sent[#w.sent].busy and frames < 3000 do book.update(0.016) frames = frames + 1 end
  return w.sent[#w.sent], frames
end

function T.the_page_comes_at_once_and_fills_in()
  inWorld(function(w)
    assert(book.open({ kind = 'camp', id = 'catalogue', model = 'my_race_thing' }))
    book.opened(true)
    local first = w.sent[1]
    assert(first.busy, 'the first page waits for the files')
    h.eq(first.name, 'My race thing')
    clean(first)
    local v, frames = read(w)
    assert(not v.busy and #v.groups > 0, 'never came')
    assert(frames >= 2, 'all in one frame')
    clean(v)
    h.eq(v.pic, nil) h.eq(v.make, nil)
  end)
end

function T.it_can_be_ticked_ordered_and_looked_for()
  inWorld(function(w)
    read(w)
    book.ui('place', 'bonnet')
    book.ui('tick', 'bonnet:my_race_thing_hood_long')
    local v = w.sent[#w.sent]
    h.eq(#v.sheet.rows, 1)
    book.ui('order', 'bonnet:my_race_thing_hood_long')
    v = w.sent[#w.sent]
    h.eq(#v.orders, 1) h.eq(w.purse.money, 900 - cat.price(900))
    clean(v)
    book.ui('want', 'exhaust:my_race_thing_exhaust_b')
    h.eq(#wanted.list(), 1)
    h.eq(wanted.list()[1].name, 'Loud One')
  end)
end

function T.the_games_own_blanks_are_no_name_and_no_picture()
  h.eq((book.title({ Name = 'my_race_thing' }, 'my_race_thing')), 'My race thing')
  inWorld(function(w)
    core_vehicles.getModel = function() return { model = { Name = 'my_race_thing', preview = '/ui/images/appDefault.png' }, configs = { only = {} } } end
    h.eq(read(w).pic, nil)
  end)
end

function T.the_page_is_there_before_a_strange_cars_files_are_read()
  inWorld(function(w)
    local asked, was_ = 0, cars.configOf
    cars.configOf = function(r) asked = asked + 1 return was_(r) end
    assert(book.open({ kind = 'camp', id = 'catalogue', model = 'my_race_thing' }))
    book.opened(true)
    assert(w.sent[1].busy) h.eq(asked, 0, 'read before the page was up')
    book.update(0.1) h.eq(asked, 0)
    book.update(book.SHOWN_S) assert(asked > 0)
  end, { mine = {} })
end

function T.a_model_none_of_yours_is_a_dream_and_cant_be_ordered_for()
  inWorld(function(w)
    local v = read(w)
    h.eq(v.own, nil) h.eq(v.car, nil)
    book.ui('order', 'bonnet:my_race_thing_hood_2')
    h.eq(w.purse.money, 900)
    assert(w.sent[#w.sent].said:find('No such car'))
  end, { mine = {} })
end

function T.a_mod_thats_gone_gives_the_money_back_and_lets_the_wish_go()
  inWorld(function(w)
    read(w)
    book.ui('order', 'bonnet:my_race_thing_hood_long')
    book.ui('want', 'exhaust:my_race_thing_exhaust_b')
    shop.slow(1, vec3(0, 0, 0)) shop.slow(1, vec3(0, 0, 0))
    h.eq(#w.state.orders, 1) h.eq(#wanted.list(), 1)
    local before = #w.said
    core_vehicles.getModel = function() return nil end   -- (the mod is out)
    for _ = 1, 4 do shop.slow(1, vec3(0, 0, 0)) end
    h.eq(#w.state.orders, 0) h.eq(#wanted.list(), 0)
    h.eq(w.purse.money, 900, 'all of it back')
    h.eq(#w.said, before + 2, 'one line each')
  end)
end

function T.a_book_of_a_car_whose_mod_is_out_doesnt_break()
  inWorld(function(w)
    core_vehicles.getModel = function() return nil end
    cars.configOf = function() return nil end
    assert(book.open({ kind = 'camp', id = 'catalogue', model = 'gone_with_the_mod' }) == false)
    h.eq(w.opened, nil)
    assert(w.said[1]:find('not installed'), tostring(w.said[1]))
  end)
end

return T
