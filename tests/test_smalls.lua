-- The small parts of a car in your hands (trip/smalls.lua): what the wheel goes through, what goes into another's place, what a car does without; against a made-up workshop.
require('stubs')
local h = require('helpers')
local smalls = require('beamngFishing/trip/smalls')
local pieces = require('beamngFishing/trip/pieces')
local units = require('beamngFishing/trip/units')
local parts = require('beamngFishing/trip/parts')
local T = {}

local function copy(t) if type(t) ~= 'table' then return t end local o = {} for k, x in pairs(t) do o[k] = copy(x) end return o end

local function ids(l) local out = {} for i, p in ipairs(l) do out[i] = type(p) == 'table' and p.id or p end return table.concat(out, ' ') end

function T.one_list_for_the_wheel()
  local on = { engine = { { id = 'ecu' }, { id = 'intake' } }, gearbox = { { id = 'transfer' }, { id = 'final_F', far = true } }, bumper_F = { { id = 'lip' } } }
  local function hangs(id) return on[id] or {} end
  local function free(p) return not p.far end
  h.eq(ids(smalls.order('engine', { 'radiator', 'engine', 'gearbox' }, hangs, free)), 'engine ecu intake radiator gearbox transfer', 'the thing, what hangs on it, what sits behind and can be had')
  h.eq(ids(smalls.order('bumper_F', { 'radiator' }, hangs, free, nil, { { id = 'lamps' } })), 'bumper_F lip radiator lamps')
  h.eq(ids(smalls.order(nil, { 'gearbox' }, hangs, free, { { id = 'spoiler' } }, { { id = 'skirts' } })), 'spoiler gearbox transfer skirts', 'on the body: what is right there comes first')
  h.eq(#smalls.order(nil, {}, hangs, free), 0)
end

function T.small_things_on_the_body_by_where_you_look()
  local a, b, c = { id = 'spoiler' }, { id = 'skirts' }, { id = 'roof' }
  local at = { [a] = { { 0, 2, 1 } }, [b] = { { 0.8, 0, 0.3 }, { -0.8, 0, 0.3 } }, [c] = {} }
  local close, round = smalls.near({ a, b, c }, { -0.8, 0.2, 0.3 }, function(p) return at[p] end)
  h.eq(ids(close), 'skirts', 'the one of the two on your side') h.eq(#round, 0)
  close, round = smalls.near({ a, b, c }, { 0, 1.5, 1 }, function(p) return at[p] end, c)
  h.eq(ids(close), 'roof', 'its own metal under your eyes') h.eq(ids(round), 'spoiler')
  local dash, steer = { id = 'dash', paths = { '/b/dash/' } }, { id = 'steer', paths = { '/b/dash/steer/' } }
  h.eq(smalls.met({ dash, steer }, '/b/dash/steer/wheel_a'), steer) h.eq(smalls.met({ dash, steer }, '/b/dash/x'), dash) h.eq(smalls.met({ dash }, '/b/door/'), nil) h.eq(smalls.met({ dash }, nil), nil)
end

function T.what_it_changed_in_one_line()
  h.eq(smalls.changed('+82 hp, +17 kg', 142, 224), '142 -> 224 hp, +17 kg') h.eq(smalls.changed('+82 hp', 142, 224), '142 -> 224 hp')
  h.eq(smalls.changed('stiffer by 67 %', 142, 142), 'stiffer by 67 %') h.eq(smalls.changed(nil, nil, nil), nil) h.eq(smalls.changed('supercharged', 142, nil), 'supercharged')
end

------------------------------------------------------------------------------------------
-- a made-up car: an engine with an ECU and an intake that carries the exhaust; struts; a spoiler

local ROOT_ = '/car/'
local E = ROOT_ .. 'car_engine/'
local function slot(id, path, part, fits, children) return { id = id, path = path, chosenPartName = part, suitablePartNames = fits or { part }, children = children } end
local function tree()
  local ex = slot('car_exhaust', E .. 'car_intake/car_exhaust/', 'car_exhaust', { 'car_exhaust', 'car_exhaust_sport' })
  local engine = slot('car_engine', E, 'car_engine_a', nil, {
    car_ecu = slot('car_ecu', E .. 'car_ecu/', 'car_ecu', { 'car_ecu', 'car_ecu_race' }),
    car_intake = slot('car_intake', E .. 'car_intake/', 'car_intake', { 'car_intake', 'car_intake_turbo' }, { car_exhaust = ex }) })
  return { chosenPartName = 'car', path = '/', children = { car = slot('car', ROOT_, 'car', nil, { car_engine = engine,
    car_spoiler = slot('car_spoiler', ROOT_ .. 'car_spoiler/', 'car_spoiler', { 'car_spoiler', 'car_spoiler_race' }) }) } }
end

local function world(o)
  o = o or {}
  local w = { said = {}, laid = {}, rebuilt = {}, emitted = {}, bonnet = true, t = tree(), rec = { owner = o.owner or 'you', units = { engine = { cond = 0.4 }, ecu = { cond = 0.7 } } } }
  local vdata = { nodes = {}, flexbodies = {}, activeParts = {}, activePartsData = { car_intake_turbo = { information = { name = 'Stage 2 Turbo' } } } }
  w.was = { rawget(_G, 'core_vehicle_manager'), rawget(_G, 'be'), pieces.fill, rawget(_G, 'deepcopy') }
  deepcopy = copy
  core_vehicle_manager = { getVehicleData = function() return { vdata = vdata, config = { partsTree = w.t, model = 'car' } } end }
  be = { getObjectByID = function() return { getJBeamFilename = function() return 'car' end } end }
  -- (the game fills a tree: a turbo's intake has the same place for an exhaust)
  pieces.fill = function(_, c)
    local x = c.partsTree.children.car.children.car_engine.children.car_intake
    if not x.children then x.children = { car_exhaust = slot('car_exhaust', E .. 'car_intake/car_exhaust/', '', { 'car_exhaust' }) } end
    return c.partsTree
  end
  w.shop = { COND = 0.6, nameOf = function() return 'Ibishu Covet' end, listOf = function() return units.list(w.t, 'car') end, claim = function() if w.busy then return false end w.busy = true return true end,
    release = function() w.busy = false smalls.forget(7) end, shut = function() return not w.bonnet and 'Open the bonnet first' or nil end, written = function() end, boxOf = function() return { at = { 0, -1.4, 0.4 }, half = { 0.4, 0.3, 0.3 } } end,
    partOf = function(_, u) return { unit = u.id, name = u.name } end, jack = { lifted = function() return false end, height = function() return 0 end },
    besides = function() return {} end,
    lay = function(r) w.laid[#w.laid + 1] = r return 100 + #w.laid, r end,
    cars = { truly = function(_, c) return c.partsTree, nil end, of = function() return w.rec end, tell = function(_, s) w.said[#w.said + 1] = s end,
      rebuild = function(_, change, done, made) w.rebuilt[#w.rebuilt + 1] = change w.finish = function(ok, a, t) if t then w.t = t end if made then made() end done(ok, a or {}) end end } }
  w.on = {}
  smalls.setup({ on = function(e, f) w.on[e] = f end, emit = function(e, _, id) w.emitted[#w.emitted + 1] = e .. ' ' .. tostring(id) end, area = function() return nil end }, w.shop)
  smalls.forget()
  function w.back() core_vehicle_manager, be, pieces.fill, deepcopy = w.was[1], w.was[2], w.was[3], w.was[4] smalls.forget() end
  return w
end

function T.an_ecu_comes_off_in_its_box()
  local w = world()
  local all = smalls.through(7, 'engine', nil, nil, { 'exhaust' })
  h.eq(ids(all), 'engine ecu intake exhaust')
  w.bonnet = false
  h.eq(smalls.stuck(7, 'ecu'), 'Open the bonnet first')
  local why
  h.eq(smalls.takeOff(7, 'ecu', function(_, x) why = x end), false) h.eq(why, 'Open the bonnet first') h.eq(#w.rebuilt, 0)
  w.bonnet = true
  local got, item
  h.eq(smalls.takeOff(7, 'ecu', function(r, i) got, item = r, i end), true)
  h.eq(w.rebuilt[1].parts[E .. 'car_ecu/'], '')
  h.eq(smalls.takeOff(7, 'intake', function(_, x) why = x end), false) h.eq(why, 'One thing at a time')
  local t = tree() t.children.car.children.car_engine.children.car_ecu.chosenPartName = ''
  w.finish(true, {}, t)
  h.eq(got.piece, 'ecu') h.eq(got.part, 'car_ecu') h.eq(item, 101) h.eq(got.cond, 0.7) h.eq(smalls.boxed(got), true) h.eq(w.rec.units.ecu, nil) h.eq(w.emitted[1], 'unitOff ecu')
  h.eq(smalls.lacks(7), 'No ECU on the engine: it will not start')
  w.on.carRebuilt(7) h.eq(w.said[#w.said], 'bfishShop.dead()')
  h.eq(ids(smalls.through(7, 'engine', nil, nil, {})), 'engine intake', 'nothing to unbolt where it was')
  -- it goes back: onto the engine, in its box
  local at = smalls.place(7, got)
  h.eq(at.id, 'ecu') h.eq(at.big, 'engine') h.eq(at.out, nil) h.near(at.where[3], 0.58, 1e-9, 'on top of it')
  w.back()
end

function T.a_turbo_takes_the_old_intakes_place_and_the_exhaust_stays()
  local w = world()
  local rec = { piece = 'intake', part = 'car_intake_turbo', tree = { chosenPartName = 'car_intake_turbo' }, model = 'car', cond = 0.9, look = { { mesh = 'turbo' } }, at = { 0.1, -1.3, 0.8 }, name = 'Intake' }
  local at = smalls.place(7, rec)
  h.eq(at.out, 'car_intake', 'the old one comes out') h.eq(at.where, rec.at)
  local ok, does, off, gone
  h.eq(smalls.fit(7, rec, at, function() gone = true end, function(o, _, d, x) ok, does, off = o, d, x end), true)
  local c = w.rebuilt[1]
  h.eq(c.parts[E .. 'car_intake/'].chosenPartName, 'car_intake_turbo') h.eq(c.parts[E .. 'car_intake/'].children.car_exhaust.chosenPartName, 'car_exhaust')
  h.eq(c.add[1].new, true) h.eq(ids(c.add[1].keep), E .. 'car_intake/car_exhaust/')
  w.finish(true, {})
  h.eq(ok, true) h.eq(gone, true) h.eq(#off, 1) h.eq(w.laid[1].part, 'car_intake') h.eq(w.laid[1].cond, 0.4, "as the engine it was on") h.eq(w.rec.units.intake.cond, 0.9)
  h.eq(ids(w.emitted), 'unitOff intake unitOn intake')
  -- what won't go together: nothing is touched
  pieces.fill = function() return nil end
  smalls.forget()
  h.eq(smalls.fit(7, rec, at, function() end, function(o, a) ok, does = o, a end), false) h.eq(ok, false) h.eq(#w.rebuilt, 1) h.eq(w.busy, false)
  w.back()
end

function T.nothing_comes_off_a_lent_car()
  local w = world({ owner = 'lent' })
  assert(smalls.stuck(7, 'spoiler'):find('lent')) h.eq(smalls.takeOff(7, 'spoiler', function() end), false)
  w.back()
end

function T.a_long_block_goes_in_on_the_bench()
  local w = world()
  local at, why = smalls.place(7, { piece = 'block', part = 'car_internals', model = 'car' })
  h.eq(at, nil) h.eq(why, 'It goes into an engine that is out, on the ground')
  w.back()
  h.eq(smalls.nuts('ecu'), 2) h.eq(smalls.nuts('intake'), 3) h.eq(smalls.nuts('cage'), 6)
end

function T.tyres_go_on_two_wheels_at_once()
  local function w(unit, part, d, id, model) return { id = id, d = d, rec = { unit = unit, part = part, model = model or 'car' } } end
  local me = { unit = 'wheel_FL', part = 'rim', model = 'car' }
  h.eq(smalls.twin(me, { w('wheel_RR', 'rim', 1, 1), w('wheel_FL', 'rim', 1, 2), w('wheel_FR', 'rim', 5, 3), w('wheel_FR', 'rim', 3, 4), w('wheel_FR', 'other', 1, 5), w('wheel_FR', 'rim', 2, 6, 'van') }), 4)
  h.eq(smalls.twin(me, { w('wheel_FR', 'rim', smalls.PAIR_M + 1, 3) }), nil, 'too far off') h.eq(smalls.twin({ unit = 'engine' }, {}), nil)
end

-- A big part on the ground: what's in it by the wheel, a long block out of it and another in; the thing itself lies there with another branch.
function T.an_engine_on_the_ground_is_a_bench()
  local items = require('beamngFishing/items')
  local w = world()
  local was = { items.get, items.all, items.frame, items.carried, pieces.inside, pieces.branch, parts.loose }
  local engine = { unit = 'engine', name = 'Engine', model = 'car', part = 'car_engine_a', tree = { chosenPartName = 'car_engine_a' }, kg = 119, half = { 0.4, 0.3, 0.3 }, at = { 0, -1.4, 0.4 }, cond = 0.5, hp = 89, mark = 'm', look = {} }
  local it = { kind = 'part', data = engine }
  local block = { id = 'block', kind = 'block', name = 'Long block', on = 'engine', at = 'bench', path = E .. 'car_internals/', part = 'car_internals', paths = { E .. 'car_internals/' }, more = 1,
    slot = { path = E .. 'car_internals/', chosenPartName = 'car_internals', suitablePartNames = { 'car_internals', 'car_internals_race' } }, slots = {} }
  block.slots[1] = block.slot
  items.get = function(id) return id == 55 and it or nil end
  items.all = function() return { [55] = it } end
  items.carried = function() return nil end
  items.frame = function() return { centre = vec3(0, 2, 0.3), x = vec3(0.8, 0, 0), y = vec3(0, 0.6, 0), z = vec3(0, 0, 0.6) } end
  pieces.inside = function() return { list = { block }, tree = w.t, path = E } end
  pieces.branch = function(_, puts) return { chosenPartName = 'car_engine_a', children = { car_internals = { chosenPartName = puts[E .. 'car_internals/'].chosenPartName or '' } } } end
  pieces.fill = function(_, c) c.partsTree.children.car.children.car_engine.children.car_internals = { path = E .. 'car_internals/', chosenPartName = 'car_internals_race' } return c.partsTree end
  w.t.children.car.children.car_engine.children.car_internals = { path = E .. 'car_internals/', chosenPartName = 'car_internals' }
  parts.loose = function(unit, model, cond, how) return { unit = not how.piece and unit or nil, piece = how.piece and unit or nil, name = unit, model = model, cond = cond, part = how.piece and 'car_internals' or 'car_engine_a', kg = 121, half = { 0.4, 0.3, 0.3 }, at = { 0, -1.4, 0.4 }, hp = 131, look = {} } end
  w.shop.meets = require('beamngFishing/trip/setin').meets
  local laid
  w.shop.relay = function(id, rec) laid = { id, rec } end
  local ok, e = pcall(function()
    h.eq((smalls.bench(vec3(0, 0, 1.6), vec3(0, 0.84, -0.54):normalized())), 55, 'under your eyes') h.eq(smalls.bench(vec3(0, 0, 1.6), vec3(0, -1, 0)), nil)
    h.eq((smalls.bench(vec3(0, 0, 1.6), vec3(0, 0.84, -0.54):normalized(), 0.5)), nil, 'behind a car')
    h.eq(ids(smalls.through(55)), 'engine block') h.eq(smalls.get(55, 'engine').lies, true) h.eq(smalls.stuck(55, 'block'), nil)
    local rec = { piece = 'block', part = 'car_internals_race', tree = { chosenPartName = 'car_internals_race' }, model = 'car', cond = 0.9, look = { { mesh = parts.CARTON } }, at = { 0, 0, 0 } }
    local at = smalls.place(55, rec)
    h.eq(at.bench, true) h.eq(at.out, 'car_internals')
    local done, does, off
    h.eq(smalls.fit(55, rec, at, function() end, function(o, _, d, x) done, does, off = o, d, x end), true)
    h.eq(done, true) h.eq(does, '89 -> 131 hp') h.eq(off[1].piece, 'block') h.eq(#w.rebuilt, 0, 'no car is made anew')
    h.eq(laid[1], 55) h.eq(engine.tree.children.car_internals.chosenPartName, 'car_internals_race') h.eq(engine.kg, 121) h.eq(engine.mark, nil, 'not the very same any more') h.eq(engine.inside.block.cond, 0.9) h.eq(w.busy, false)
  end)
  items.get, items.all, items.frame, items.carried, pieces.inside, pieces.branch, parts.loose = unpack(was)
  w.back()
  assert(ok, e)
end

return T
