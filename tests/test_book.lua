-- The parts catalogue as a book (trip/book.lua): its pages, the plan ticked in it.
require('stubs')
local h = require('helpers')
local book = require('beamngFishing/trip/book')
local cat = require('beamngFishing/trip/catalogue')
local toy = require('toycar')
local T = {}

local function goods(put) return cat.list({ tree = toy.tree(put), stock = toy.tree(), model = 'toy', book = toy.book }) end

function T.it_is_called_as_the_car_is()
  local name, years = book.title({ Brand = 'Ibishu', Name = 'Pessima', Years = { min = 1988, max = 1991 } }, 'pessima')
  h.eq(name, 'Ibishu Pessima') h.eq(years, '1988\226\128\1471991')
  name, years = book.title(nil, 'pessima')
  h.eq(name, 'Pessima') h.eq(years, nil)
end

function T.ticked_and_crossed_out_again()
  local l, plan = goods(), {}
  assert(book.tick(plan, l, 'exhaust:toy_exhaust_ss'))
  h.eq(plan.exhaust, 'exhaust:toy_exhaust_ss')
  book.tick(plan, l, 'exhaust:toy_exhaust_ss')
  h.eq(plan.exhaust, nil)
  assert(not book.tick(plan, l, 'exhaust:no_such_thing'))
end

function T.what_it_needs_is_ticked_with_it_and_goes_with_it()
  local l, plan = goods(), {}
  book.tick(plan, l, 'exhaust:toy_exhaust_b')
  h.eq(plan.engine, 'engine:toy_engine_b')
  local ok, out = book.tick(plan, l, 'engine:toy_engine_b')
  assert(ok)
  h.eq(next(plan), nil)
  h.eq(out[1], 'Big Exhaust')
end

function T.what_cant_be_in_the_car_together_isnt_in_the_plan_together()
  local l, plan = goods(), {}
  book.tick(plan, l, 'exhaust:toy_exhaust_ss')
  book.tick(plan, l, 'bonnet:toy_hood_cf')
  local _, out = book.tick(plan, l, 'engine:toy_engine_b')       -- (that exhaust is the other engine's)
  h.eq(plan.exhaust, nil) h.eq(plan.engine, 'engine:toy_engine_b') h.eq(plan.bonnet, 'bonnet:toy_hood_cf')
  h.eq(#out, 1) h.eq(out[1], 'SS Exhaust')
  -- and the other way round: the newest word counts
  _, out = book.tick(plan, l, 'exhaust:toy_exhaust_ss')
  h.eq(plan.exhaust, 'exhaust:toy_exhaust_ss') h.eq(plan.engine, nil)
  h.eq(out[1], '2.0L Engine')
  -- a gearbox goes on both
  book.tick(plan, l, 'exhaust:toy_exhaust_ss')
  book.tick(plan, l, 'gearbox:toy_box_4x4')
  book.tick(plan, l, 'engine:toy_engine_b')
  h.eq(plan.gearbox, 'gearbox:toy_box_4x4')
end

function T.the_sheet_adds_up()
  local l, plan = goods(), {}
  book.tick(plan, l, 'bonnet:toy_hood_cf')
  book.tick(plan, l, 'wheel:alloy_F')
  book.tick(plan, l, 'radiator:toy_radiator_race')
  local s = book.sheet(plan, l, { orders = { { id = 'radiator:toy_radiator_race', n = 1 } }, wanted = function(g) return g.place == 'bonnet' end })
  h.eq(#s.rows, 3)
  h.eq(s.price, cat.price(1500) + 4 * cat.price(200))         -- (the radiator is paid for)
  h.eq(s.left, 2)
  h.near(s.kg, 9 - 15, 0.01)
  local by = {}
  for _, r in ipairs(s.rows) do by[r.id] = r end
  h.eq(by['radiator:toy_radiator_race'].state, 'ordered')
  h.eq(by['bonnet:toy_hood_cf'].state, 'wanted')
  h.eq(by['wheel:alloy_F'].count, 4)
end

function T.what_is_in_the_car_is_done()
  local l, plan = goods(), {}
  book.tick(plan, l, 'bonnet:toy_hood_cf')
  local after = goods({ ['/toy_hood/'] = 'toy_hood_cf' })
  local s = book.sheet(plan, after, {})
  h.eq(s.rows[1].state, 'in')
  h.eq(s.price, 0) h.eq(s.left, 0) h.eq(s.kg, 0)
end

local function pages(more)
  local c = { goods = goods(), plan = {}, money = 60, own = true }
  for k, v in pairs(more or {}) do c[k] = v end
  return book.pages(c)
end

function T.the_left_page_has_the_chapters_and_what_is_in_now()
  local p = pages({ how = function(place) if place == 'exhaust' then return 0.62, '62 %, worn' end end })
  local names = {}
  for _, g in ipairs(p.groups) do names[#names + 1] = g.name end
  h.eq(table.concat(names, ' '), 'Engine Drive Chassis Cabin Outside')
  h.eq(p.groups[1].places[1].name, 'Engine')
  h.eq(p.groups[1].places[1].now, '1.5L Engine')
  h.eq(p.groups[1].places[1].n, 1)
  for _, e in ipairs(p.groups[1].places) do if e.id == 'exhaust' then h.eq(e.words, '62 %, worn') h.eq(e.level, 0.62) end end
  h.eq(p.place, 'engine')
end

function T.the_right_page_has_what_goes_there()
  local p = pages({ sel = { place = 'exhaust' } })
  h.eq(p.where, 'Exhaust')
  h.eq(#p.options, 3)
  h.eq(p.options[1].on, true)
  local by = {}
  for _, o in ipairs(p.options) do by[o.name] = o end
  h.eq(by['SS Exhaust'].price, cat.price(700))
  h.eq(by['SS Exhaust'].short, cat.price(700) - 60)
  h.eq(by['Big Exhaust'].needs, '2.0L Engine')
  -- once that is ticked too there's nothing more to say
  p = pages({ sel = { place = 'exhaust' }, plan = { engine = 'engine:toy_engine_b' } })
  for _, o in ipairs(p.options) do assert(not o.needs) end
end

function T.wheels_by_their_looks_and_no_wall_of_them()
  local p = pages({ sel = { place = 'wheel' } })
  h.eq(#p.looks, 2)
  h.eq(p.looks[1].look, 'Toy Steel') h.eq(p.looks[1].on, true)
  h.eq(#p.options, 0, 'none picked yet')
  p = pages({ sel = { place = 'wheel', look = 'Toy Blades' } })
  h.eq(#p.options, 1)
  h.eq(p.options[1].name, '14x6') h.eq(p.options[1].count, 4)
  local many = goods()
  for i = 1, 40 do many[#many + 1] = { id = 'wheel:w' .. i, place = 'wheel', group = 'chassis', where = 'Wheels', look = 'Look ' .. i, size = '15x7', name = 'x', value = 100 + i, kg = 15, each = true, path = '/x/', part = 'w' .. i, rank = 11 } end
  p = pages({ goods = many, sel = { place = 'wheel' } })
  h.eq(#p.looks, book.LOOKS) h.eq(p.more, 42 - book.LOOKS)
  p = pages({ goods = many, sel = { place = 'wheel', all = true } })
  h.eq(#p.looks, 42) h.eq(p.more, nil)
end

function T.whereAnOrderLies()
  local book, km = require('beamngFishing/trip/book'), function(m) assert(m, 'how far is it?') return m .. ' m' end
  h.eq(book.whereText({ kind = 'stop', name = 'Glenbrook', m = 900, wait = 0 }, km), 'the next stop, 900 m')
  h.eq(book.whereText({ kind = 'stop', name = 'Glenbrook', wait = 0 }, km), 'the next stop, Glenbrook', 'the planet: nobody knows yet')
  h.eq(book.whereText({ kind = 'market', m = 70, wait = 1200 }, km), 'a market, 70 m, in 20 min')
end

return T
