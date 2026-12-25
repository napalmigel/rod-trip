-- The parts you're looking for (trip/wanted.lua).
require('stubs')
local h = require('helpers')
local wanted = require('beamngFishing/trip/wanted')
local cat = require('beamngFishing/trip/catalogue')
local cars = require('beamngFishing/trip/cars')
local toy = require('toycar')
local T = {}

local function begin()
  local st, told, km = {}, {}, { 10 }
  wanted.setup(function() return st end, function(l) told[#told + 1] = #l end, function() return km[1] end)
  wanted.forget()
  return st, told, km
end
local goods = cat.list({ tree = toy.tree(), stock = toy.tree(), model = 'toy', book = toy.book })
local function mark(id) return wanted.add(wanted.from(assert(cat.find(goods, id)), toy.CAR)) end

function T.marked_kept_with_the_road_and_told()
  local st, told, km = begin()
  assert(mark('exhaust:toy_exhaust_ss'))
  local w = st.wanted[1]
  h.eq(w.model, 'toy') h.eq(w.place, 'exhaust') h.eq(w.part, 'toy_exhaust_ss') h.eq(w.name, 'SS Exhaust') h.eq(w.config, 'base') h.eq(w.km, 10)
  h.eq(w.put['/toy_engine/toy_exhaust/'].chosenPartName, 'toy_exhaust_ss')
  km[1] = 34
  h.eq(wanted.km(w), 24)
  local ok, why = mark('exhaust:toy_exhaust_ss')
  assert(not ok and why:find('Already'))
  assert(wanted.drop('toy_exhaust_ss', 'exhaust'))
  assert(not wanted.drop('toy_exhaust_ss', 'exhaust'))
  h.eq(#wanted.list(), 0)
  h.eq(#told, 2)
end

function T.six_at_most()
  begin()
  local n, ok, why = 0, nil, nil
  for _, g in ipairs(goods) do
    if n < wanted.MAX and not g.needs then assert(mark(g.id)) n = n + 1
    elseif n == wanted.MAX and not ok then ok, why = mark(g.id) assert(not ok and why:find('List full')) end
  end
  h.eq(#wanted.list(), wanted.MAX)
end

function T.no_road_no_list()
  wanted.setup(function() return nil end, nil, nil)
  h.eq(#wanted.list(), 0)
  local ok = mark('exhaust:toy_exhaust_ss')
  assert(not ok)
  assert(wanted.match({ part = 'toy_exhaust_ss' }) == nil)
end

function T.a_loose_part_is_one_or_has_one_in_it()
  begin()
  mark('gearbox:toy_box_4x4')
  local w, inside = wanted.match({ unit = 'gearbox', part = 'toy_box_4x4', tree = { chosenPartName = 'toy_box_4x4' } })
  assert(w and inside == false)
  w, inside = wanted.match({ unit = 'engine', name = 'Engine', part = 'toy_engine_a', tree = { chosenPartName = 'toy_engine_a', children = { toy_transmission = { chosenPartName = 'toy_box_4x4' } } } })
  assert(w and inside == true)
  assert(wanted.match({ unit = 'gearbox', part = 'toy_box' }) == nil)
  assert(wanted.match({}) == nil and wanted.match(nil) == nil)
end

function T.a_wheel_is_the_same_in_front_and_at_the_back_a_brake_is_not()
  begin()
  mark('wheel:alloy_F')
  assert(wanted.match({ unit = 'wheel_RL', part = 'alloy_R' }))
  begin()
  wanted.add({ model = 'toy', place = 'brake_F', piece = true, part = 'toy_brake_F', name = 'Front brakes', put = {}, km = 0 })
  assert(wanted.match({ piece = 'brake_F', part = 'toy_brake_F' }))
  assert(not wanted.match({ piece = 'brake_R', part = 'toy_brake_R' }))
end

function T.what_a_car_has_of_it()
  begin()
  mark('wheel:alloy_F') mark('exhaust:toy_exhaust_ss')
  local tree = toy.tree({ ['/toy_suspension_F/wheel_F_4/'] = 'alloy_F', ['/toy_engine/toy_exhaust/'] = 'toy_exhaust_ss' })
  local hits = wanted.inTree(tree, 'toy')
  h.eq(#hits, 3)
  h.eq(hits[1].place, 'exhaust') h.eq(hits[2].place, 'wheel_FL') h.eq(hits[3].place, 'wheel_FR')
  h.eq(#wanted.inTree(tree, 'toy', { FL = true }), 2)
  h.eq(#wanted.inTree(toy.tree(), 'toy'), 0)
end

function T.a_cars_tree_is_read_once_till_it_changes()
  begin()
  mark('exhaust:toy_exhaust_ss')
  local was, n = cars.configOf, 0
  cars.configOf = function(r)
    n = n + 1
    return { partsTree = toy.tree({ ['/toy_engine/toy_exhaust/'] = r.off and '' or 'toy_exhaust_ss' }) }
  end
  local ok, err = pcall(function()
    local rec = { id = 'w1', model = 'toy', config = 'base' }
    h.eq(#wanted.inCar(rec), 1)
    h.eq(#wanted.inCar(rec), 1)
    h.eq(n, 1)
    rec.off = { 'exhaust' }
    h.eq(#wanted.inCar(rec), 0)
    h.eq(n, 2)
    rec.off = nil
    wanted.drop('toy_exhaust_ss', 'exhaust')
    h.eq(#wanted.inCar(rec), 0)
    h.eq(n, 2, 'nothing wanted: nothing read')
  end)
  cars.configOf = was
  assert(ok, err)
end

function T.in_your_hands_its_off_the_list_with_one_line()
  begin()
  mark('exhaust:toy_exhaust_ss')
  h.eq(wanted.got({ unit = 'exhaust', name = 'Exhaust', part = 'toy_exhaust_ss' }), 'Found: SS Exhaust · removed from wanted parts')
  h.eq(#wanted.list(), 0)
  h.eq(wanted.got({ unit = 'exhaust', name = 'Exhaust', part = 'toy_exhaust_ss' }), nil)
  mark('gearbox:toy_box_4x4')
  h.eq(wanted.got({ unit = 'engine', name = 'Engine', part = 'x', tree = { children = { t = { chosenPartName = 'toy_box_4x4' } } } }, 'bought'), 'Bought: 5-Speed Gearbox, 4x4, inside this engine · removed from wanted parts')
end

return T
