-- The small pieces of a car (trip/pieces.lua): on the game's own cars by name, and a made-up one for what fits, stays, comes off and changes. With all the game's parts and numbers:
-- tools/dev/pieces_report.lua.
local pieces = require('beamngFishing/trip/pieces')
local units = require('beamngFishing/trip/units')
local cars = require('cartrees')
local h = require('helpers')
local T = {}

-- a config.partsTree out of a flat list; every slot takes what's in it and one more
local function tree(parts, fits)
  local root = { chosenPartName = 'x', path = '/', children = {} }
  local paths = {}
  for p in pairs(parts) do paths[#paths + 1] = p end
  table.sort(paths, function(a, b) return #a < #b end)
  for _, p in ipairs(paths) do
    local at, path = root, '/'
    for id in p:gmatch('[^/]+') do
      path = path .. id .. '/'
      at.children = at.children or {}
      at.children[id] = at.children[id] or { id = id, path = path, chosenPartName = '', suitablePartNames = {} }
      at = at.children[id]
    end
    at.chosenPartName = parts[p]
    at.suitablePartNames = fits and fits[p] or { parts[p] ~= '' and parts[p] or 'some', 'another' }
  end
  return root
end

function T.every_car_has_its_pieces_in_one_order()
  local seen = {}
  for m, c in pairs(cars) do
    local l, big = pieces.list(tree(c.parts), m), units.list(tree(c.parts), m)
    assert(#l >= 12 and #l <= 34, m .. ' has ' .. #l)
    local last, on = 0, {}
    for _, p in ipairs(l) do
      local k = pieces.byId[p.kind]
      local order = k.order + (p.id:sub(-2) == '_R' and k.axle and 0.5 or 0)
      assert(order > last, m .. ': ' .. p.id .. ' out of its place') last = order
      seen[p.kind] = true
      assert(p.on == nil or big[p.on] or big[p.on .. 'L'], m .. ': ' .. p.id .. ' hangs on ' .. tostring(p.on))
      assert(#p.name < 26 and p.name:sub(1, 1):find('%u'), p.name)
      local place = (p.on or 'body') .. (p.on and '' or p.at == 'cabin' and ' in' or ' out')
      on[place] = (on[place] or 0) + 1
    end
    for place, n in pairs(on) do assert(n <= 7, m .. ': ' .. n .. ' on ' .. place) end      -- (what the wheel goes through)
  end
  -- (rare ones, and what the fixture leaves out)
  local none = { snorkel = true, bullbar = true, muffler = true, pads = true, other = true }
  for _, k in ipairs(pieces.KINDS) do assert(seen[k.id] or none[k.id], 'no car has a ' .. k.id) end
end

-- (a road wheel is 'wheel' in the lists of wanted parts: no piece goes by that)
function T.no_piece_is_called_as_a_unit()
  for _, k in ipairs(pieces.KINDS) do assert(not units.byId[k.id] and k.id ~= 'wheel', k.id) end
end

function T.what_is_none_stays_out()
  for _, s in ipairs({ 'covet_taillight_L_signal_bulb', 'covet_lettering', 'horn', 'etk_engine_ecu_speedlimit', 'pessima_strut_bar', 'bolide_intake_vent', 'covet_header_panel_sign', 'covet_hub_F', 'x_headliner',
    'paint_design', 'covet_enginemounts', 'licenseplate_design_2_1', 'pickup_transfercase_shifter' }) do
    h.eq(pieces.kindOf(s, s:match('^%a+')), nil, s)
  end
  local k, _, axle = pieces.kindOf('pickup_coilover_IFS', 'pickup')
  h.eq(k.id, 'strut') h.eq(axle, 'F') h.eq(pieces.kindOf('tograc_strut_F', 'vivace').id, 'strut')
  h.eq(pieces.kindOf('etk_engine_i4_2.0_ecu', 'etkc').id, 'ecu') h.eq(pieces.kindOf('covet_intake_1.3', 'covet').id, 'intake') h.eq(pieces.kindOf('nine_header_v8_flathead', 'nine').id, 'manifold')
end

-- a car of a few slots
local PARTS = { ['/x_body/'] = 'x_body', ['/x_body/x_engine/'] = 'x_engine', ['/x_body/x_engine/x_engine_ecu/'] = 'x_ecu', ['/x_body/x_engine/x_engine_internals/'] = 'x_internals',
  ['/x_body/x_engine/x_intake/'] = 'x_intake', ['/x_body/x_engine/x_intake/x_header/'] = 'x_header', ['/x_body/x_engine/x_intake/x_header/x_exhaust/'] = 'x_exhaust_race',
  ['/x_body/x_engine/x_transmission/'] = 'x_transmission', ['/x_body/x_engine/x_transmission/x_transfer_case/'] = 'x_transfer_fwd', ['/x_body/x_suspension_F/'] = 'x_suspension_F',
  ['/x_body/x_suspension_F/x_strut_F/'] = 'x_strut_F', ['/x_body/x_suspension_F/wheel_F_4/'] = 'rim_F', ['/x_body/x_suspension_F/wheel_F_4/tire_F_13x5/'] = 'tyre_F', ['/x_body/x_suspension_R/'] = 'x_suspension_R',
  ['/x_body/x_suspension_R/x_strut_R/'] = 'x_strut_R', ['/x_body/x_suspension_R/x_differential_R/'] = '', ['/x_body/x_suspension_R/wheel_R_4/'] = 'rim_R', ['/x_body/x_suspension_R/wheel_R_4/tire_R_13x5/'] = 'tyre_R',
  ['/x_body/x_interior/'] = 'x_interior', ['/x_body/x_interior/x_steer/'] = 'x_steer', ['/x_body/x_interior/x_seat_FL/'] = 'x_seat_race', ['/x_body/x_rollcage/'] = '', ['/x_body/x_sideskirt_L/'] = '',
  ['/x_body/x_sideskirt_R/'] = '' }
local FITS = { ['/x_body/x_suspension_F/x_strut_F/'] = { 'x_strut_F', 'x_strut_F_sport' }, ['/x_body/x_suspension_R/x_strut_R/'] = { 'x_strut_R', 'x_strut_R_sport', 'x_strut_R_race' },
  ['/x_body/x_rollcage/'] = { 'x_rollcage' }, ['/x_body/x_sideskirt_L/'] = { 'x_sideskirt_L', 'x_sideskirt_L_wide' }, ['/x_body/x_sideskirt_R/'] = { 'x_sideskirt_R', 'x_sideskirt_R_wide' },
  ['/x_body/x_interior/x_steer/'] = { 'x_steer', 'x_steer_sport', 'x_steer_rhd' }, ['/x_body/x_suspension_R/x_differential_R/'] = { 'x_differential_R' } }
local function some(change)
  local p = {}
  for k, x in pairs(PARTS) do p[k] = x end
  for k, x in pairs(change or {}) do p[k] = x end
  local t = tree(p, FITS)
  return pieces.list(t, 'x'), units.list(t, 'x'), t
end

function T.each_where_your_hands_get_at_it()
  local l, big = some()
  local ids = {}
  for _, p in ipairs(l) do ids[#ids + 1] = p.id end
  h.eq(table.concat(ids, ' '), 'ecu intake manifold block transfer diff_R strut_F strut_R tyre_F tyre_R steer dash cage skirts')
  h.eq(pieces.stuck(l, big, 'ecu', {}), 'Open the bonnet first') h.eq(pieces.stuck(l, big, 'ecu', { bonnet = true }), nil)
  h.eq(pieces.stuck(l, big, 'block', { bonnet = true }), 'The engine comes out first')
  h.eq(pieces.stuck(l, big, 'steer', {}), 'Open a door first') h.eq(pieces.stuck(l, big, 'cage', { cabin = true }), nil)
  h.eq(pieces.stuck(l, big, 'transfer', {}), 'Jack it up first')
  h.eq(pieces.stuck(l, big, 'strut_F', { lifted = true }), 'Both front wheels come off first')
  h.eq(pieces.stuck(l, big, 'tyre_R', { lifted = true }), 'Both rear wheels come off first')
  h.eq(pieces.stuck(l, big, 'skirts', {}), nil)
  local out
  l, out = pieces.list(select(3, some()), 'x'), units.list(select(3, some()), 'x', { FL = true, FR = true })
  h.eq(pieces.stuck(l, out, 'strut_F', { lifted = true }), nil)
  h.eq(#pieces.of(l, 'engine'), 4) h.eq(#pieces.of(l, 'gearbox'), 1) h.eq(#pieces.of(l, 'body', true), 3) h.eq(#pieces.of(l, 'body', false), 1) h.eq(#pieces.of(l, 'wheel_FL'), 1)
  h.eq(pieces.get(l, 'diff_R').part, '', 'a place for one, for another transfer case would drive it')
end

function T.what_goes_where()
  local l = some()
  local at, why = pieces.place(l, { piece = 'strut_F', part = 'x_strut_F_sport' })
  h.eq(at.id, 'strut_F') h.eq(at.out, 'x_strut_F', 'the old one is in your hands then') h.eq(at.parts['/x_body/x_suspension_F/x_strut_F/'].chosenPartName, 'x_strut_F_sport')
  at, why = pieces.place(l, { piece = 'strut_F', part = 'x_strut_F_sport' }, 'strut_R')
  h.eq(at.parts['/x_body/x_suspension_R/x_strut_R/'].chosenPartName, 'x_strut_R_sport', 'the same for the other axle')
  at, why = pieces.place(l, { piece = 'strut_F', part = 'y_strut_F' })
  h.eq(at, nil) h.eq(why, 'It is not for this car')
  at, why = pieces.place(l, { piece = 'flywheel', part = 'x_flywheel' })
  h.eq(why, 'It goes nowhere on this car')
  at = pieces.place(l, { piece = 'skirts', part = 'x_sideskirt_L_wide' })
  h.eq(at.parts['/x_body/x_sideskirt_L/'].chosenPartName, 'x_sideskirt_L_wide') h.eq(at.parts['/x_body/x_sideskirt_R/'].chosenPartName, 'x_sideskirt_R_wide', 'both sides at once')
  l = some({ ['/x_body/x_rollcage/'] = 'x_rollcage' })
  h.eq(select(2, pieces.place(l, { piece = 'cage', part = 'x_rollcage' })), 'It fits: take the old one off first')
  h.eq(table.concat(pieces.fits(pieces.get(l, 'steer')), ' '), 'x_steer_sport', 'not the one for a car with its wheel on the right')
  h.eq(pieces.keeps(pieces.get(l, 'ecu')), true) h.eq(pieces.keeps(pieces.get(l, 'cage')), false)
end

-- an intake with an exhaust on it: another one takes that over, or can't
local function node(path, part, fits, children) return { id = path:match('([^/]+)/$'), path = path, chosenPartName = part, suitablePartNames = fits or { part }, children = children } end
function T.what_hung_on_the_old_one_stays()
  local E = '/x_intake/x_exhaust/'
  local old = node('/x_intake/', 'x_intake', nil, { x_exhaust = node(E, 'x_exhaust_race', { 'x_exhaust', 'x_exhaust_race' }) })
  local new = node('/x_intake/', 'x_turbo', nil, { x_exhaust = node(E, 'x_exhaust', { 'x_exhaust', 'x_exhaust_race' }), x_header = node('/x_intake/x_header/', 'x_header') })
  h.eq(#pieces.hang(new, old, 'x'), 0) h.eq(new.children.x_exhaust.chosenPartName, 'x_exhaust_race', 'yours, not the one it is drawn with') h.eq(new.children.x_header.chosenPartName, 'x_header')
  new = node('/x_intake/', 'x_derby', nil, { x_exhaust = node(E, 'x_stacks', { 'x_stacks' }) })
  local lost = pieces.hang(new, old, 'x')
  h.eq(#lost, 1) h.eq(lost[1].part, 'x_exhaust_race') h.eq(new.children.x_exhaust.chosenPartName, '', 'none for nothing')
  old.children.x_exhaust.chosenPartName = ''
  new = node('/x_intake/', 'x_turbo', nil, { x_exhaust = node(E, 'x_exhaust', { 'x_exhaust' }) })
  h.eq(#pieces.hang(new, old, 'x'), 0) h.eq(new.children.x_exhaust.chosenPartName, '', 'where none was, none comes')
end

function T.a_plan_inside_a_plan()
  local plan = pieces.plan({ ['/x_body/x_interior/x_seat_FL/'] = 'a', ['/x_body/x_rollcage/'] = 'b' }, { ['/x_body/x_interior/'] = { chosenPartName = 'c' } })
  h.eq(plan['/x_body/x_interior/x_seat_FL/'], nil) h.eq(plan['/x_body/x_rollcage/'], 'b') h.eq(plan['/x_body/x_interior/'].chosenPartName, 'c')
end

local function numbers(o)
  local x = { hp = 100, rpm = 6000, holds = 200, kg = 1000, ratio = { torsionReactorF = 4 }, diff = { differential_F = 'open' }, driven = { F = true }, brake = { F = 1000, R = 600 }, pad = { F = 'basic', R = 'basic' },
    grip = { F = 1, R = 1 }, rough = { F = 0.5, R = 0.5 }, spring = 100, damp = 10, inertia = 0.2, lock = 540 }
  for k, v in pairs(o or {}) do x[k] = v end
  return x
end

function T.one_line_that_says_what_changes()
  local function says(kind, b, a) return pieces.does(kind, numbers(a), numbers(b)) end
  h.eq(says('intake', { hp = 182, kg = 1017 }), '+82 hp, +17 kg') h.eq(says('block', { hp = 85, holds = 552 }), '-15 hp, takes 552 Nm') h.eq(says('ecu', { rpm = 6750 }), 'revs to 6750')
  h.eq(says('final_F', { ratio = { torsionReactorF = 5 } }), 'pulls harder by 25 %, less top speed') h.eq(says('diff_F', { diff = { differential_F = 'lsd' } }), 'limited slip')
  h.eq(says('strut_R', { spring = 150 }), 'stiffer by 50 %') h.eq(says('swaybar_F', { twist = 900 }), nil, 'two sorts of bar: no number') h.eq(says('swaybar_F', { spring = 80 }), 'leans more, softer by 20 %')
  h.eq(says('swaybar_R', { spring = 80, kg = 1004 }, { spring = 0 }), 'leans less in bends, +4 kg')
  h.eq(says('brake_R', { brake = { F = 1000, R = 750 } }), 'brakes harder by 25 %') h.eq(says('pads_F', { pad = { F = 'full-race' } }), 'fades at 975 °C, weak when cold')
  h.eq(says('tyre_F', { grip = { F = 1.15 }, rough = { F = 0.75 } }), 'more grip by 15 %, better off the road') h.eq(says('transfer', { driven = { F = true, R = true } }), 'drives all wheels')
  h.eq(says('steering', { lock = 450 }), 'lock to lock 2.5 turns') h.eq(says('n2o', { shot = 50, kg = 1011 }), '+67 hp on the button, +11 kg')
  h.eq(says('cage', { kg = 1045 }), '+45 kg') h.eq(says('steer', {}), nil, 'only looks') h.eq(says('intake', { hp = 100, kg = 1001 }), nil, 'a kilo is no news')
  h.eq(says('intake', { hp = false }, { hp = 90 }), nil, 'no number it cannot reckon') h.eq(says('intake', { hp = false, blown = true, kg = 1007 }), 'supercharged, +7 kg')
  h.eq(says('diff_R', { diff = { differential_F = 'lsd' }, ratio = { torsionReactorF = 4.2 } }), 'limited slip, pulls harder by 5 %', 'what it is comes first') h.eq(says('spring_F', { spring = 900 }), 'much stiffer')
end

function T.what_else_it_wants()
  h.eq(pieces.needs({}, {}, 'R'), 'Needs a rear differential too')
  h.eq(pieces.needs({}, { { kind = 'final', name = 'Front final drive' } }), 'Brings its own front final drive')
  h.eq(pieces.needs({ { id = 'exhaust', name = 'Exhaust' } }, { { kind = 'pads', name = 'Pads' } }), 'Not with your exhaust')
  h.eq(pieces.needs({ { kind = 'manifold', name = 'Exhaust manifold' } }, {}), 'Goes without exhaust manifold') h.eq(pieces.needs({}, {}), nil)
  local many = {}
  for i, n in ipairs({ 'Left seat', 'Right seat', 'Rear seat', 'Upholstery' }) do many[i] = { kind = 'x', name = n } end
  local s = pieces.needs({}, many)
  assert(#s <= pieces.LINE and s:find('%.%.%.$'), s)
end

function T.a_name_as_the_game_writes_it()
  h.eq(pieces.nameOf({ name = 'Sport Intake' }, 'x'), 'Sport Intake') h.eq(pieces.nameOf({ name = 'Type 1 Custom Left Side Skirt' }, 'x', true), 'Type 1 Custom Side Skirt')
  h.eq(pieces.nameOf(nil, 'covet_intake_sport'), 'intake sport') h.eq(pieces.nameOf({ name = { txt = 'ui.x' } }, 'covet_intake_sport'), 'intake sport')
end

-- who is driven, by the numbers of a car's own drive
function T.the_way_from_the_engine()
  local d = { mainEngine = { torque = { { 'rpm', 'torque' }, { 0, 100 }, { 6000, 100 } }, maxRPM = 6000 }, nodes = { { nodeWeight = 500 }, { nodeWeight = 500 } }, wheels = {}, powertrain = {} }
  for _, w in ipairs({ 'FL', 'FR', 'RL', 'RR' }) do d.wheels[#d.wheels + 1] = { name = w, brakeTorque = 900, noLoadCoef = 1.3, fullLoadCoef = 0.5, loadSensitivitySlope = 0.0001, frictionCoef = 1 } end
  local function add(type_, name, from, i, more) local r = { type = type_, name = name, inputName = from, inputIndex = i, partPath = '/b/' .. (name == 'transfercase' and 'case/c' or 'o') } for k, x in pairs(more or {}) do r[k] = x end table.insert(d.powertrain, r) end
  add('combustionEngine', 'mainEngine', 'dummy', 0) add('manualGearbox', 'gearbox', 'mainEngine', 1) add('shaft', 'transfercase', 'gearbox', 1, { outputPortOverride = { 2 } })
  add('differential', 'differential_F', 'transfercase', 2, { diffType = 'open', gearRatio = 4 }) add('shaft', 'aFL', 'differential_F', 1, { connectedWheel = 'FL' }) add('shaft', 'aFR', 'differential_F', 2, { connectedWheel = 'FR' })
  add('shaft', 'aRL', 'nothing', 1, { connectedWheel = 'RL' })
  local a = pieces.numbers(d, '/b/case/')
  h.eq(a.driven.F, true) h.eq(a.driven.R, nil) h.eq(a.idle, nil) h.eq(a.kg, 1000) h.eq(a.ratio.differential_F, 4) h.eq(a.diff.differential_F, 'open')
  d.powertrain[3].type, d.powertrain[3].outputPortOverride = 'differential', nil
  local b = pieces.numbers(d, '/b/case/')
  h.eq(b.idle, 'R', 'nothing takes its back end') h.eq(pieces.needs({}, {}, b.idle), 'Needs a rear differential too')
  add('differential', 'differential_R', 'transfercase', 1, { diffType = 'open' }) d.powertrain[7].inputName = 'differential_R'
  b = pieces.numbers(d, '/b/case/')
  h.eq(b.driven.R, true) h.eq(b.idle, nil) h.eq(pieces.does('transfer', a, b), 'drives all wheels')
end

-- (cars.configOf gives a name behind the configuration: taken for `light`, it built a car without its metal, and every line said '+1347 kg')
function T.the_whole_car_is_built_for_a_line()
  local was, cars_ = pieces.build, package.loaded['beamngFishing/trip/cars']
  local whole = {}
  package.loaded['beamngFishing/trip/cars'] = { configOf = function() return { partsTree = select(3, some()) }, 'x_config' end }
  pieces.build = function(_, c, light) whole[#whole + 1] = not light return { nodes = {}, wheels = {} }, c.partsTree end
  pieces.put = (function(put) return function(...) pieces.put = put return { ['/x_body/x_rollcage/'] = { chosenPartName = 'x_rollcage' } }, {} end end)(pieces.put)
  local w = pieces.what('x', 'x_config', {}, 'cage', 'x_rollcage')
  pieces.build, package.loaded['beamngFishing/trip/cars'] = was, cars_
  pieces.forget()
  assert(w, 'an answer') h.eq(#whole, 2) h.eq(whole[1] and whole[2], true)
end

-- What has been taken out by hand has its place still, though nobody would list an empty one: an ECU, a differential, one of two of a sort (tools/dev/smalls_report.lua, every stock car).
function T.a_place_emptied_by_hand_is_a_place()
  local E = '/x_body/x_engine/'
  local t = tree({ ['/x_body/'] = 'x_body', [E] = 'x_engine', [E .. 'x_ecu/'] = '', ['/x_body/x_skin_seats/'] = '', ['/x_body/x_skin_interior/'] = 'x_skin_red', ['/x_body/x_differential_R/'] = '' })
  local function find(id, bare) return pieces.get(pieces.list(t, 'x', nil, bare), id) end
  h.eq(find('ecu'), nil) h.eq(find('diff_R'), nil) h.eq(find('trim').path, '/x_body/x_skin_interior/')
  local bare = { [E .. 'x_ecu/'] = '', ['/x_body/x_differential_R/'] = '', ['/x_body/x_skin_seats/'] = '' }
  h.eq(find('ecu', bare).part, '') h.eq(find('diff_R', bare).part, '') h.eq(find('trim', bare).path, '/x_body/x_skin_seats/', 'the one that can be filled')
  h.eq(pieces.place(pieces.list(t, 'x', nil, bare), { piece = 'ecu', part = 'some' }).id, 'ecu')
end

return T
