-- What a car is made of (trip/units.lua), on the game's own cars.
local units = require('beamngFishing/trip/units')
local versions = require('beamngFishing/trip/versions')
local cars = require('cartrees')
local T = {}

-- a config.partsTree out of the fixture's flat list
local function tree(m)
  local root = { chosenPartName = m, path = '/', children = {} }
  local paths = {}
  for p in pairs(cars[m].parts) do paths[#paths + 1] = p end
  table.sort(paths, function(a, b) return #a < #b end)
  for _, p in ipairs(paths) do
    local at, path = root, '/'
    for id in p:gmatch('[^/]+') do
      path = path .. id .. '/'
      at.children = at.children or {}
      at.children[id] = at.children[id] or { id = id, path = path, chosenPartName = '', suitablePartNames = {} }
      at = at.children[id]
    end
    at.chosenPartName = cars[m].parts[p]
    at.suitablePartNames = { cars[m].parts[p] }
  end
  return root
end

local WHOLE = { 'engine', 'gearbox', 'radiator', 'exhaust', 'fueltank', 'susp_F', 'susp_R', 'wheel_FL', 'wheel_FR', 'wheel_RL', 'wheel_RR', 'bonnet',
  'boot', 'door_FL', 'door_FR', 'bumper_F', 'bumper_R', 'wing_L', 'wing_R', 'headlight_L', 'headlight_R', 'taillight_L', 'taillight_R' }

function T.the_four_cars_have_every_unit()
  for _, m in ipairs({ 'covet', 'pickup', 'etk800', 'midsize' }) do
    local list = units.list(tree(m), m)
    for _, id in ipairs(WHOLE) do
      assert(list[id], m .. ' has no ' .. id)
      assert(list[id].part ~= '', m .. ': its ' .. id .. ' is off')
    end
  end
end

function T.most_cars_have_most_units()
  local thin = {}
  for m in pairs(cars) do
    local list, missing = units.list(tree(m), m), {}
    for _, id in ipairs(WHOLE) do if not list[id] or list[id].part == '' then missing[#missing + 1] = id end end
    if #missing > 4 then thin[#thin + 1] = m .. ': ' .. table.concat(missing, ' ') end
    if ALL then print(m, #missing, table.concat(missing, ' ')) end
  end
  assert(#thin == 0, table.concat(thin, '; '))
end

local function listOf(m, gone) return units.list(tree(m), m, gone) end

function T.the_part_under_the_eyes_belongs_to_the_innermost_unit()
  local l = listOf('covet')
  assert(units.at(l, '/covet_body/covet_door_L/covet_mirror_L/').id == 'door_FL')
  assert(units.at(l, '/covet_body/covet_engine/covet_oilpan/').id == 'engine')
  assert(units.at(l, '/covet_body/covet_engine/covet_transmission/covet_flywheel/').id == 'gearbox')
  assert(units.at(l, '/covet_body/covet_engine/covet_intake/covet_header/covet_exhaust/').id == 'exhaust')
  assert(units.at(l, '/covet_body/covet_suspension_F/covet_hub_F/wheel_F_4/tire_F_13x5/', 'FR').id == 'wheel_FR')
  assert(units.at(l, '/covet_body/covet_suspension_F/covet_steering/').id == 'susp_F')
  assert(units.at(l, '/covet_body/') == nil)
end

function T.one_wheel_off_leaves_the_other()
  local l = listOf('covet', { FL = true })
  assert(l.wheel_FL.part == '' and l.wheel_FR.part ~= '')
  local feet = units.feet(l)
  assert(#feet == 1 and feet[1] == 'the front left wheel', feet[1])
  assert(#units.feet(listOf('covet')) == 0)
end

function T.what_the_car_stands_on_needs_the_jack_and_bare_hubs()
  local l = listOf('covet')
  assert(units.stuck(l, 'wheel_RL', false):find('Jack'))
  assert(units.stuck(l, 'wheel_RL', true) == nil)
  assert(units.stuck(l, 'bonnet', false) == nil)
  assert(units.stuck(l, 'susp_F', true):find('wheels'))
  l = listOf('covet', { FL = true, FR = true })
  assert(units.stuck(l, 'susp_F', true) == nil)
  assert(units.stuck(l, 'wheel_FL', true):find('Already off'))
end

function T.a_wheel_goes_where_one_is_missing_front_or_rear()
  local l = listOf('covet', { FL = true })
  local p = { unit = 'wheel_FR', part = l.wheel_FR.part, tree = units.slim(l.wheel_FR.slot) }
  local at = assert(units.place(l, p))
  assert(at.wheel == 'FL' and at.tree == nil, 'the slot has it already: only that side was off')
  -- both off: the slot is filled again
  local bare = listOf('covet', { FL = true, FR = true })
  at = assert(units.place(bare, p, 'wheel_FL'))
  assert(at.tree.chosenPartName == p.part)
  -- a rear one, in front: its names turned
  local r = { unit = 'wheel_RL', part = l.wheel_RL.part, tree = units.slim(l.wheel_RL.slot) }
  at = assert(units.place(bare, r, 'wheel_FL'))
  assert(at.tree.chosenPartName == l.wheel_FL.slot.chosenPartName, at.tree.chosenPartName)
  assert(next(at.tree.children):find('_F_'), 'its tyre is a front one too')
  local ok, why = units.place(listOf('covet'), p)
  assert(not ok and why == 'All wheels already on')
  ok, why = units.place(listOf('pickup', { FL = true }), p)
  assert(not ok and why:find('Wheel nuts'), why)
end

function T.a_part_fits_its_own_kind_of_car_only()
  local l = listOf('covet')
  local rad = { unit = 'radiator', part = l.radiator.part, tree = units.slim(l.radiator.slot) }
  local ok, why = units.place(l, rad)
  assert(not ok and why:find('old one'))
  l.radiator.part = ''
  assert(units.place(l, rad).path == '/covet_body/covet_radiator/')
  local other = listOf('pickup')
  other.radiator.part = ''
  ok, why = units.place(other, rad)
  assert(not ok and why:find("Doesn't fit this car"))
end

function T.a_branch_is_plain_data()
  local l = listOf('covet')
  local s = units.slim(l.door_FL.slot)
  assert(s.chosenPartName == 'covet_door_L' and s.children.covet_mirror_L.chosenPartName == 'covet_mirror_L')
  assert(s.path == nil and s.suitablePartNames == nil)
end

-- a tree by hand: { [slot] = { part, { children } } }
local function hand(t, path)
  local out = {}
  for id, e in pairs(t) do
    local at = (path or '/') .. id .. '/'
    out[id] = { id = id, path = at, chosenPartName = e[1], suitablePartNames = e.fits or { e[1] }, children = e[2] and hand(e[2], at) or nil }
  end
  return out
end

function T.an_engine_comes_out_alone()
  -- (a Bastion: gearbox and exhaust hang under its engine, the silencers under the exhaust)
  local t = { children = hand({ bastion_body = { 'body', { bastion_radiator = { 'rad' }, bastion_engine = { 'v6', { bastion_transmission = { '8A', { bastion_driveshaft_R = { 'shaft' } } },
    bastion_v6_intake = { 'intake', { bastion_v6_exhmanifold = { 'manifold', { bastion_exhaust = { 'pipes', { bastion_muffler = { 'quad' } } } } } } }, n2o_system = { '' } } } } } }) }
  local l = units.list(t, 'bastion')
  local names = {}
  for _, o in ipairs(units.drops(l, 'engine')) do names[#names + 1] = o.id end
  table.sort(names)
  assert(table.concat(names, ' ') == 'exhaust gearbox', table.concat(names, ' '))        -- (its radiator is the body's: it stays)
  assert(l.exhaust.part == 'pipes' and l.silencer == nil, 'the silencers are the exhaust\'s')
  assert(units.at(l, '/bastion_body/bastion_engine/bastion_v6_intake/bastion_v6_exhmanifold/').id == 'engine', 'the manifold is the engine\'s')
  assert(#units.drops(l, 'gearbox') == 0)
end

function T.the_odd_names_too()
  local function one(m, slot, part) return units.list({ children = hand({ [slot] = { part or 'x' } }) }, m) end
  assert(one('racetruck', 'racetruck_v8_exhaust').exhaust and one('utv', 'utv_i3_exhaust_turbo').exhaust and one('vivace', 'ardente_exhaust').exhaust)
  assert(one('sbr', 'sbr_muffler').exhaust and not one('sbr', 'sbr_muffler').silencer, 'an sbr\'s silencer is all of its exhaust')
  assert(one('pickup', 'pickup_muffler').silencer, 'on the frame: a piece of its own')
  assert(one('percheron', 'percheron_downpipe').exhaust) assert(one('atv', 'atv_grille_exhaust').exhaust == nil, 'a grille')
  assert(one('covet', 'covet_turbo_downpipe').exhaust == nil, 'the turbo\'s own')
  assert(one('pigeon', 'pigeon_i4_transmission').gearbox and one('autobello', 'sbr_transaxle').gearbox)
  assert(one('burnside', 'burnside_radsupport').radiator.name == 'Radiator' and one('autobello', 'autobello_oilcooler').radiator.name == 'Oil cooler')
  assert(one('lansdale', 'lansdale_radsupport_early').radiator == nil, 'the frame of its nose')
  assert(one('nine', 'nine_engine_ohv').engine and one('covet', 'covet_engine_midengine').engine)
end

function T.a_filled_slot_goes_before_an_empty_one_and_a_part_finds_the_one_it_fits()
  local t = { children = hand({ m_engine = { 'v8', { m_exhaust_na = { '', fits = { 'pipes_na' } }, m_exhaust_turbo = { 'pipes_t', fits = { 'pipes_t' } } } } }) }
  local l = units.list(t, 'm')
  assert(l.exhaust.part == 'pipes_t' and #l.exhaust.all == 2)
  t.children.m_engine.children.m_exhaust_turbo.chosenPartName = ''
  l = units.list(t, 'm')
  local at = units.place(l, { unit = 'exhaust', part = 'pipes_t', tree = {} })
  assert(at and at.path == '/m_engine/m_exhaust_turbo/', 'its own slot, not the first empty one')
  local _, why = units.place(l, { unit = 'exhaust', part = 'other', tree = {} })
  assert(why == "Doesn't fit this engine", why)
  -- with the engine out there's no place for what hangs on it, and it says so
  t.children.m_engine.chosenPartName, t.children.m_engine.children = '', nil
  l = units.list(t, 'm')
  _, why = units.place(l, { unit = 'gearbox', part = '5M', tree = {} })
  assert(why == 'Put in the engine first', why)
  assert(units.lacks(l) == 'No engine')
end

-- What closes a car at its back has the game's own name: a sedan's trunk, a pickup's or a hatchback's tailgate.
function T.the_back_by_its_own_name()
  local function name(slot) return units.list({ children = hand({ [slot] = { slot .. '_a' } }) }, 'm').boot.name end
  assert(name('m_trunk') == 'Trunk lid') assert(name('m_tailgate') == 'Tailgate') assert(name('m_decklid') == 'Decklid')
  assert(versions.word('Rally Tailgate', 'rally', 'boot') == 'rally tailgate') assert(versions.word('Carbon Trunk', 'race', 'boot') == 'carbon trunk lid')
end

function T.a_car_says_what_it_lacks()
  local t = { children = hand({ m_engine = { 'v8', { m_transmission = { '' } } }, m_radiator = { '' } }) }
  assert(units.lacks(units.list(t, 'm')):find('transmission'))
  t.children.m_engine.children.m_transmission.chosenPartName = '5M'
  assert(units.lacks(units.list(t, 'm')):find('radiator'))
  t.children.m_engine.chosenPartName = 'm_motor_electric'
  assert(units.lacks(units.list(t, 'm')) == nil, 'an electric one')
  t.children.m_engine.chosenPartName, t.children.m_radiator.chosenPartName = 'v8', 'r'
  assert(units.lacks(units.list(t, 'm')) == nil)
  for _, m in ipairs({ 'covet', 'pickup', 'etk800', 'midsize' }) do assert(units.lacks(listOf(m)) == nil, m) end
end

return T
