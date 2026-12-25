-- Where a car part can be bought (trip/catalogue.lua): what fits, what it costs, a stand's few, an order.
require('stubs')
local h = require('helpers')
local cat = require('beamngFishing/trip/catalogue')
local parts = require('beamngFishing/trip/parts')
local till = require('beamngFishing/trip/till')
local toy = require('toycar')
local T = {}

local function goods(put, more)
  local c = { tree = toy.tree(put), stock = toy.tree(), model = 'toy', book = toy.book }
  for k, v in pairs(more or {}) do c[k] = v end
  return cat.list(c)
end
local function find(l, id) return assert(cat.find(l, id), 'no ' .. id) end

------------------------------------------------------------------------------------------
-- prices

function T.a_sport_exhaust_is_a_few_fish_and_a_race_part_is_days()
  assert(cat.price(400) >= 50 and cat.price(400) <= 90, cat.price(400))
  assert(cat.price(900) >= 100 and cat.price(900) <= 150, cat.price(900))
  assert(cat.price(7700) >= 400 and cat.price(7700) <= 650, cat.price(7700))
end

function T.the_dearer_in_the_game_the_dearer_here_and_never_free()
  local last = 0
  for v = 1, 20000, 7 do
    local p = cat.price(v)
    assert(p >= last, v)
    last = p
  end
  assert(cat.price(nil) >= 2 and cat.price(0) >= 2)
end

function T.nobody_lives_off_buying_and_selling()
  -- on any difficulty: things are dear where you're poor, and yours bring less there
  for _, prices in ipairs({ 0.8, 1, 1.25 }) do
    for v = 5, 15000, 13 do
      for _, cond in ipairs({ 0.1, 0.35, 0.62, 0.9, 1 }) do
        local paid = cat.price(v, cond, prices)
        local got = till.worth({ unit = 'engine', cond = cond, worth = parts.worth(v, cond) }, prices)
        assert(paid >= got, string.format('$%d at %.2f, prices %.2f: bought for %d, sold for %d', v, cond, prices, paid, got))
      end
    end
  end
end

function T.a_used_one_costs_what_is_left_of_it()
  h.eq(cat.price(900, 1), cat.price(900))
  assert(cat.price(900, 0.62) < 0.6 * cat.price(900))
  assert(cat.price(900, 0.4) < cat.price(900, 0.62))
  h.eq(cat.said(0.62), 'used, 62 %')
  h.eq(cat.said(nil), 'new')
  h.eq(cat.said(1), 'new')
end

------------------------------------------------------------------------------------------
-- what fits

function T.everything_that_fits_is_there_with_what_is_in_it_now()
  local l = goods()
  assert(find(l, 'exhaust:toy_exhaust').on)
  assert(not find(l, 'exhaust:toy_exhaust_ss').on)
  h.eq(find(l, 'exhaust:toy_exhaust_ss').group, 'engine')
  h.eq(find(l, 'gearbox:toy_box').group, 'drive')
  h.eq(find(l, 'bonnet:toy_hood_cf').group, 'outside')
  h.eq(find(l, 'seat_FL:toy_seat_race_FL').group, 'cabin')
  h.eq(find(l, 'bonnet:toy_hood_cf').kg, 9)
  assert(not cat.find(l, 'seat_FL:toy_license_plate'), 'nothing anybody would sell')
  assert(not cat.find(l, 'seat_FL:toy_dummy'), 'a passenger is no part')
end

function T.a_new_part_comes_as_this_version_of_the_car_has_it()
  -- (a gearbox's own default is the long cog; this version of the car has the short one)
  local g = find(goods(), 'gearbox:toy_box_4x4')
  h.eq(g.tree.children.toy_cog.chosenPartName, 'toy_cog_short')
  local without = cat.list({ tree = toy.tree(), model = 'toy', book = toy.book })
  h.eq(find(without, 'gearbox:toy_box_4x4').tree.children.toy_cog.chosenPartName, 'toy_cog_long')
end

function T.an_engine_comes_without_what_is_a_thing_of_its_own_and_says_what_wont_go_on_it()
  local l = goods()
  local a, b = find(l, 'engine:toy_engine_a'), find(l, 'engine:toy_engine_b')
  h.eq(a.tree.children.toy_exhaust.chosenPartName, '')
  h.eq(a.tree.children.toy_transmission.chosenPartName, '')
  h.eq(a.value, 5000 + 200)
  assert(a.also == nil)
  h.eq(b.also[1], 'Exhaust')
  -- nothing on it: nothing to say
  assert(find(goods({ ['/toy_engine/toy_exhaust/'] = '' }), 'engine:toy_engine_b').also == nil)
end

function T.what_goes_in_only_with_something_else_says_so()
  local g = find(goods(), 'exhaust:toy_exhaust_b')
  h.eq(g.needs.name, '2.0L Engine')
  h.eq(#g.build, 2)
  h.eq(g.build[1].path, '/toy_engine/')
  h.eq(g.build[2].path, '/toy_engine/toy_exhaust_b/')
  -- with that engine in, it just fits, and the other one's is what needs something
  local l = goods({ ['/toy_engine/'] = 'toy_engine_b' })
  assert(not find(l, 'exhaust:toy_exhaust_b').needs)
  h.eq(find(l, 'exhaust:toy_exhaust_ss').needs.name, '1.5L Engine')
end

function T.a_wheel_is_one_thing_for_all_four_corners_and_costs_half_a_pair()
  local l = goods()
  local n = 0
  for _, g in ipairs(l) do if g.place == 'wheel' then n = n + 1 end end
  h.eq(n, 2, 'kinds of wheel')
  local g = find(l, 'wheel:alloy_F')
  assert(g.each and not g.on)
  h.eq(g.value, 200)
  h.eq(g.kg, 16)
  h.eq(g.name, '14x6 Toy Blades')
  h.eq(find(l, 'wheel:steel_F').name, '13x5 Toy Steel, black')
  assert(find(l, 'wheel:steel_F').on)
  assert(not cat.find(l, 'wheel:toy_skid'), 'skids are no wheels')
end

function T.an_axle_comes_without_its_wheels_and_weighs_what_it_weighs()
  local g = find(goods(), 'susp_F:toy_suspension_F')
  h.eq(g.tree.children.wheel_F_4.chosenPartName, '')
  h.eq(g.value, 1500) h.eq(g.kg, 18)
end

function T.a_node_two_parts_share_weighs_once()
  local P = toy.PARTS
  local was = P.toy_cog_short.nodes
  P.toy_cog_short.nodes = { { 'id' }, { nodeWeight = 4 }, { '5-Speed Gearbox1', 0, 0, 0 }, { 'cog', 0, 0, 0 } }
  local g = find(goods(), 'gearbox:toy_box')
  P.toy_cog_short.nodes = was
  h.eq(g.kg, 20 + 4 + 4)
end

function T.wheels_are_named_by_size_look_and_colour()
  local look, size, colour = cat.wheel('13x5 Ibishu Steel Rear Wheels (Weathered)')
  h.eq(look, 'Ibishu Steel') h.eq(size, '13x5') h.eq(colour, 'Weathered')
  look, size, colour = cat.wheel('14x5.5 Ibishu Type-F Front Wheels')
  h.eq(look, 'Ibishu Type-F') h.eq(size, '14x5.5') h.eq(colour, nil)
  h.eq((cat.wheel('Something Else')), 'Something Else')
end

function T.the_small_pieces_come_in_by_the_same_door()
  local function small(tree)
    local out = {}
    local e = tree.children and tree.children.toy_engine
    if tree.children and tree.children.toy_intake then e = tree end
    local i = e and e.children and e.children.toy_intake
    if i then
      out.intake = { id = 'intake', kind = 'intake', group = 'engine', name = 'Intake', path = i.path, part = i.chosenPartName, slot = i }
      local b = i.children and i.children.toy_boost
      if b then out.boost = { id = 'boost', kind = 'boost', group = 'engine', name = 'Boost controller', path = b.path, part = b.chosenPartName, slot = b } end
    elseif tree.children and tree.children.toy_boost then
      local b = tree.children.toy_boost
      out.boost = { id = 'boost', kind = 'boost', group = 'engine', name = 'Boost controller', path = b.path, part = b.chosenPartName, slot = b }
    end
    return out
  end
  table.insert(cat.sources, small)
  local ok, err = pcall(function()
    local l = goods()
    local t = find(l, 'intake:toy_turbo')
    h.eq(t.piece, 'intake')
    h.eq(t.unit, nil)
    h.eq(t.value, 8000)
    assert(find(l, 'intake:toy_intake').on)
  end)
  table.remove(cat.sources)
  assert(ok, err)
end

function T.the_recipe_is_the_car_with_that_part_in_it()
  local l = goods()
  local car = { model = 'toy', config = 'base', parts = { ['/toy_engine/toy_exhaust/'] = { chosenPartName = 'toy_exhaust_ss' }, ['/toy_hood/'] = { chosenPartName = '' } } }
  local r = cat.recipe(find(l, 'engine:toy_engine_b'), car, 0.7)
  h.eq(r.part, 'toy_engine_b') h.eq(r.unit, 'engine') h.eq(r.model, 'toy') h.eq(r.config, 'base') h.eq(r.cond, 0.7)
  h.eq(r.parts['/toy_engine/'].chosenPartName, 'toy_engine_b')
  assert(r.parts['/toy_engine/toy_exhaust/'] == nil, 'what was changed inside the old engine is out with it')
  h.eq(r.parts['/toy_hood/'].chosenPartName, '')
  h.eq(car.parts['/toy_engine/toy_exhaust/'].chosenPartName, 'toy_exhaust_ss', 'the car itself is left alone')
end

------------------------------------------------------------------------------------------
-- a stand's own few

local function yours(put, more)
  local c = { id = 'car1', model = 'toy', name = 'Toy', config = 'base', here = true, goods = goods(put) }
  for k, v in pairs(more or {}) do c[k] = v end
  return c
end

function T.two_to_four_used_ones_the_same_all_day()
  local seen = {}
  for day = 1, 60 do
    local a = cat.stand({ seed = 9, site = 'm1', day = day, cars = { yours() } })
    local b = cat.stand({ seed = 9, site = 'm1', day = day, cars = { yours() } })
    assert(#a >= 2 and #a <= 4, #a)
    h.eq(#a, #b)
    local places = {}
    for i, t in ipairs(a) do
      h.eq(t.good.id, b[i].good.id)
      h.eq(t.cond, b[i].cond)
      assert(t.cond >= cat.COND[1] and t.cond <= cat.COND[2])
      assert(t.said:find('used'))
      assert(not places[t.good.place], 'two of one place')
      places[t.good.place] = true
      assert(not t.good.needs and not t.good.on)
      assert(t.price <= t.good.new * t.count)
      h.eq(t.count, t.good.each and 2 or 1)
      seen[t.good.id] = true
    end
  end
  local n = 0
  for _ in pairs(seen) do n = n + 1 end
  assert(n >= 5, n .. ' kinds in sixty days')
end

function T.what_your_car_lacks_turns_up_more_often()
  local function count(car)
    local n = 0
    for day = 1, 300 do for _, t in ipairs(cat.stand({ seed = 3, site = 'm1', day = day, cars = { car } })) do if t.good.place == 'radiator' then n = n + 1 end end end
    return n
  end
  local sound, off = count(yours()), count(yours(nil, { off = { radiator = true } }))
  assert(off > sound * 1.2, sound .. ' and ' .. off)
end

function T.a_wanted_one_turns_up_more_often_but_not_surely()
  local function count(wanted)
    local n = 0
    for day = 1, 300 do for _, t in ipairs(cat.stand({ seed = 3, site = 'm1', day = day, cars = { yours() }, wanted = wanted })) do if t.good.id == 'exhaust:toy_exhaust_ss' then n = n + 1 end end end
    return n
  end
  local plain, sought = count(nil), count(function(g) return g.id == 'exhaust:toy_exhaust_ss' end)
  assert(sought > plain * 1.3, plain .. ' and ' .. sought)
  assert(sought < 260, sought)
end

function T.now_and_then_something_for_a_car_you_dont_have()
  local n, all = 0, 0
  for day = 1, 300 do
    for _, t in ipairs(cat.stand({ seed = 5, site = 'm2', day = day, cars = { yours() }, strays = { { model = 'other', name = 'Other', config = 'x', goods = goods() } } })) do
      all = all + 1
      if not t.car then n = n + 1 h.eq(t.model, 'other') end
    end
  end
  assert(n > 0.08 * all and n < 0.3 * all, n .. ' of ' .. all)
  h.eq(#cat.stand({ seed = 5, site = 'm2', day = 1, cars = {} }), 0)
end

function T.the_stand_stays_as_it_was_and_what_you_bought_is_gone()
  local st, made = {}, 0
  local function make(seen)
    made = made + 1
    return cat.stand({ seed = 9, site = 'm1', day = 4, cars = { yours() }, seen = seen })
  end
  local l = cat.today(st, 'm1', 4, make)
  local n = #l
  h.eq(#cat.today(st, 'm1', 4, make), n)
  h.eq(made, 1)
  local t, why = cat.buy(st, 'm1', l[1].n, 0)
  assert(t == nil and why:find('short'))
  t = assert(cat.buy(st, 'm1', l[1].n, 10000))
  assert((t.recipe.unit or t.recipe.piece) and t.recipe.cond == t.cond)
  h.eq(#cat.today(st, 'm1', 4, make), n - 1)
  t, why = cat.buy(st, 'm1', t.n, 10000)
  assert(t == nil and why:find('No longer'))
  cat.today(st, 'm1', 5, make)
  h.eq(made, 2)
end

function T.never_the_same_things_at_every_stand()
  local st, same, all = {}, 0, 0
  for day = 1, 40 do
    local ids = {}
    for _, site in ipairs({ 'm1', 'm2' }) do
      for _, t in ipairs(cat.today(st, site, day, function(seen) return cat.stand({ seed = 2, site = site, day = day, cars = { yours() }, seen = seen }) end)) do
        all = all + 1
        if ids[t.id] then same = same + 1 end
        ids[t.id] = true
      end
    end
  end
  h.eq(same, 0, 'the same thing at two stands on a day, of ' .. all)
end

------------------------------------------------------------------------------------------
-- an order

local function at(name, m, x) return { name = name, x = x or m, y = 0, z = 0, id = name, m = m } end
local function dist(p) return p.m end

function T.it_goes_to_the_next_stop_that_isnt_here_or_a_market_you_know()
  local stops = { at('Behind', 100), at('Here', 200), at('Next', 4000), at('Later', 9000) }
  local w = cat.wheres({ stops = stops, leg = 2, markets = { at('Far', 7000), at('Near', 900) }, dist = dist })
  h.eq(#w, 3)
  h.eq(w[1].name, 'Next') h.eq(w[1].kind, 'stop') h.eq(w[1].wait, 0)
  h.eq(w[2].name, 'Near') assert(w[2].wait > 0)
  h.eq(#cat.wheres({ dist = dist }), 0)
end

local function ordered(more)
  local st = {}
  local c = { good = find(goods(), 'exhaust:toy_exhaust_ss'), car = toy.CAR, to = cat.wheres({ stops = { at('Bay', 4000) }, leg = 1, dist = dist })[1], now = 100, money = 500 }
  for k, v in pairs(more or {}) do c[k] = v end
  return st, cat.order(st, c)
end

function T.an_order_is_paid_and_waits_at_the_stop()
  local st, o = ordered()
  h.eq(o.price, cat.price(700))
  h.eq(cat.line(o, 100, 1), 'Ready when you reach Bay')
  local news = cat.tick(st, 100, 1)
  h.eq(news[1].what, 'here')
  h.eq(#cat.tick(st, 101, 1), 0, 'told once')
  h.eq(#cat.waiting(st, function() return 5 end, 20), 1)
  h.eq(#cat.waiting(st, function() return 50 end, 20), 0)
  local got = assert(cat.fetch(st, o.n))
  h.eq(got.recipe.parts['/toy_engine/toy_exhaust/'].chosenPartName, 'toy_exhaust_ss')
  h.eq(#st.orders, 0)
  h.eq(cat.fetch(st, o.n), nil)
end

function T.at_a_market_it_takes_a_while()
  local st, o = ordered({ to = { kind = 'market', id = 'm1', name = 'Stall', x = 1, y = 2, z = 3, wait = 1200 } })
  h.eq(#cat.tick(st, 200, 1), 0)
  h.eq(cat.line(o, 100, 1), 'At Stall in 20 min')
  assert(cat.fetch(st, o.n) == nil, 'not there yet')
  h.eq(cat.tick(st, 1301, 1)[1].what, 'here')
end

function T.never_fetched_it_goes_back_and_most_of_the_money_comes()
  local st, o = ordered()
  cat.tick(st, 100, 1)
  h.eq(#cat.tick(st, 100, 3), 0)
  h.eq(cat.tick(st, 100, 1 + cat.WAIT_DAYS)[1].what, 'last')
  h.eq(cat.line(o, 100, 1 + cat.WAIT_DAYS), 'Ready at Bay · last day')
  local n = cat.tick(st, 100, 2 + cat.WAIT_DAYS)
  h.eq(n[1].what, 'back')
  h.eq(n[1].sum, math.floor(o.price * cat.BACK + 0.5))
  h.eq(#st.orders, 0)
end

function T.the_car_gone_its_told_once_and_all_the_money_can_come_back()
  local st, o = ordered()
  local function owned() return false end
  local news = cat.tick(st, 100, 1, owned)
  h.eq(#news, 2)
  h.eq(news[2].what, 'gone')
  h.eq(#cat.tick(st, 100, 1, owned), 0)
  h.eq(cat.refund(o, owned), o.price)
  h.eq(cat.off(st, o.n, owned), o.price)
  h.eq(#st.orders, 0)
end

function T.called_off_the_van_was_paid()
  local st, o = ordered()
  h.eq(cat.off(st, o.n, function() return true end), math.floor(o.price * cat.BACK + 0.5))
end

function T.no_money_no_place_or_too_many_is_said()
  local _, o, why = ordered({ money = 3 })
  assert(o == nil and why:find('short'), why)
  _, o, why = ordered({ to = false })
  assert(o == nil and why:find('No delivery'))
  local st = {}
  local c = { good = find(goods(), 'bonnet:toy_hood'), car = toy.CAR, to = { kind = 'stop', name = 'Bay', wait = 0 }, now = 0, money = 5000 }
  for _ = 1, cat.MAX_ORDERS do assert(cat.order(st, c)) end
  o, why = cat.order(st, c)
  assert(o == nil and why:find('Limit reached'))
end

function T.wheels_are_ordered_by_the_set()
  local g = find(goods(), 'wheel:alloy_F')
  h.eq(cat.sum(g), 4 * cat.price(200))
  local _, o = ordered({ good = g })
  h.eq(o.count, 4) h.eq(o.price, 4 * cat.price(200))
end

function T.a_small_piece_comes_without_the_big_things_on_it()
  -- (a wheel hub: its wheel stays yours, and one that won't go on the new hub is said)
  local P = toy.PARTS
  P.toy_suspension_F.slots2 = { { name = 'toy_hub_F', allowTypes = { 'toy_hub_F' }, denyTypes = {}, default = 'toy_hub_4' } }
  P.toy_hub_4 = { slotType = 'toy_hub_F', information = { name = '4-Lug Hubs', value = 75 }, slots2 = { { name = 'wheel_F_4', allowTypes = { 'wheel_F_4' }, denyTypes = {}, default = 'steel_F' } } }
  P.toy_hub_5 = { slotType = 'toy_hub_F', information = { name = '5-Lug Hubs', value = 600 }, slots2 = { { name = 'wheel_F_5', allowTypes = { 'wheel_F_5' }, denyTypes = {}, default = 'race_F' } } }
  P.race_F = { slotType = 'wheel_F_5', information = { name = '15x8 Toy Race Front Wheels', value = 900 }, pressureWheels = { { 'name' }, { numRays = 12 }, { hubNodeWeight = 0.4 }, { nodeWeight = 0.3 } } }
  local function hubs(tree)
    local s = (tree.children or {}).toy_suspension_F
    local n = s and s.children and s.children.toy_hub_F or (tree.children or {}).toy_hub_F
    return n and { hub_F = { id = 'hub_F', kind = 'hub', group = 'chassis', name = 'Front hubs', path = n.path, part = n.chosenPartName, slot = n } } or {}
  end
  table.insert(cat.sources, hubs)
  local ok, err = pcall(function()
    local l = goods()
    local g = find(l, 'hub_F:toy_hub_5')
    h.eq(g.value, 600)
    h.eq(g.tree.children.wheel_F_5.chosenPartName, '')
    h.eq(#g.also, 1) h.eq(g.also[1], 'Wheels')
    local w = find(l, 'wheel:race_F')
    h.eq(w.needs.name, '5-Lug Hubs')
    h.eq(w.build[1].path, '/toy_suspension_F/toy_hub_F/')
  end)
  table.remove(cat.sources)
  P.toy_suspension_F.slots2 = { { name = 'wheel_F_4', allowTypes = { 'wheel_F_4' }, denyTypes = {}, default = 'steel_F' } }
  P.toy_hub_4, P.toy_hub_5, P.race_F = nil, nil, nil
  assert(ok, err)
end

function T.an_order_is_plain_data()
  local _, o = ordered()
  local function plain(x, depth)
    assert(depth < 12)
    if type(x) == 'table' then for k, v in pairs(x) do plain(k, depth + 1) plain(v, depth + 1) end
    else assert(type(x) ~= 'function' and type(x) ~= 'userdata') end
  end
  plain(o, 0)
end

return T
