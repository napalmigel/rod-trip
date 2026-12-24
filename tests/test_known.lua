-- Slots whose names say nothing (trip/known.lua): by their descriptions, by what's in them, and what a mod breaks. On all the game's cars with their names taken away:
-- tools/dev/known_report.lua.
local known = require('beamngFishing/trip/known')
local units = require('beamngFishing/trip/units')
local pieces = require('beamngFishing/trip/pieces')
local cars = require('cartrees')
local h = require('helpers')
local T = {}

local function said(desc, id)
  local k = known.byWords(desc, id)
  return k and (k.unit or k.kind and k.kind .. (k.axle and '_' .. k.axle or '')) or nil
end

function T.what_a_slot_calls_itself()
  for _, x in ipairs({ { 'Engine Management', 'ecu' }, { 'Front Struts', 'strut_F' }, { 'Intake & Exhaust', 'intake' }, { 'Long Block', 'block' }, { 'Rear Final Drive', 'final_R' }, { 'Transfer Case', 'transfer' },
    { 'Front Brake Pads', 'pads_F' }, { 'Rear Brakes', 'brake_R' }, { 'Front Tires', 'tyre_F' }, { 'Rear Tyres', 'tyre_R' }, { 'Steering Wheel', 'steer' }, { 'Rear Sway Bar', 'swaybar_R' },
    { 'Engine', 'engine' }, { 'Transmission', 'gearbox' }, { 'Front Suspension', 'susp_F' }, { 'Rear Wheels', 'wheel_R' }, { 'Hood', 'bonnet' }, { 'Trunk Lid', 'boot' }, { 'Front Left Door', 'door_FL' },
    { 'Rear Right Door', 'door_RR' }, { 'Right Door', 'door_FR' }, { 'Front Bumper', 'bumper_F' }, { 'Left Fender', 'wing_L' }, { 'Driver Seat', 'seat_FL' }, { 'Rear Seats', 'seat_R' },
    { 'Right Headlight', 'headlight_R' }, { 'Left Taillight', 'taillight_L' }, { 'Windshield', 'windscreen' }, { 'Nitrous Oxide System', 'n2o' }, { 'Left Fuel Tank', 'fueltank' }, { 'Muffler', 'silencer' },
    { 'Front Coilovers (adjustable)', 'strut_F' }, { { txt = 'ui.vehicleconfig.frontStruts' }, 'strut_F' }, { 'REAR_SHOCKS', 'shock_R' } }) do h.eq(said(x[1]), x[2], tostring(x[1])) end
  -- (the side may be in the slot's name only)
  h.eq(said('Suspension', 'abc_suspension_R'), 'susp_R') h.eq(said('Suspension', 'abc'), nil, 'no telling which')
  for _, s in ipairs({ 'Spare Tire', 'Strut Brace', 'Engine Mounts', 'Body', 'Glovebox', '', 'Transfer Case Shifter', 'Fuel Door', 'Front Differential Lock Switch', 'Fifth Wheel', 'Rear Wheel Hubs' }) do h.eq(said(s), nil, s) end
  h.eq(known.byWords(nil), nil) h.eq(known.byWords(7), nil) h.eq(known.byWords({}), nil)
end

function T.never_one_of_ours()
  for _, x in ipairs({ { 'x_licenseplate_R' }, { 'paint_design' }, { 'abc', 'Rear License Plate' }, { 'abc', 'Left Tail Light Bulb' }, { 'abc', 'Horn' }, { 'abc', 'Trunk Lettering' }, { 'abc', 'Front Badge' } }) do
    assert(known.never(x[1], x[2]), x[1] .. ' ' .. tostring(x[2]))
  end
  for _, x in ipairs({ { 'x_hood', 'Hood' }, { 'x_ecu', 'Engine Management' }, { 'abc' }, { 'thorn_bar', 'Thorn Bar' } }) do assert(not known.never(x[1], x[2]), x[1]) end
end

local function holds(raw, on, id)
  local k = known.byContents(raw, on, id)
  return k and (k.unit or k.kind .. (k.axle and '_' .. k.axle or '')) or nil
end
local function metal(n, x, y)
  local out = { { 'id', 'posX', 'posY', 'posZ' }, { nodeWeight = 2 } }
  for i = 1, n do out[#out + 1] = { 'n' .. i, x + (i % 2) * 0.1 - 0.05, y, 0.5 } end
  return out
end

function T.what_a_part_holds()
  local HEAD = { 'type', 'name', 'inputName', 'inputIndex' }
  h.eq(holds({ powertrain = { HEAD, { 'combustionEngine', 'mainEngine', 'dummy', 0 } }, mainEngine = { torque = { { 'rpm', 'torque' } } }, nodes = metal(8, 0, -1) }), 'engine')
  h.eq(holds({ powertrain = { HEAD, { 'manualGearbox', 'gearbox', 'clutch', 1 } }, gearbox = { gearRatios = { -3, 0, 3 } } }), 'gearbox')
  h.eq(holds({ mainEngine = { revLimiterRPM = 7000 } }, 'engine'), 'ecu') h.eq(holds({ mainEngine = {} }, 'engine'), 'block')
  h.eq(holds({ turbocharger = { a = 1 }, nodes = metal(3, 0, -1) }, 'engine'), 'intake')
  h.eq(holds({ mainEngine = { radiatorArea = 0.3 } }), 'radiator') h.eq(holds({ energyStorage = { { 'type', 'name' }, { 'fuelTank', 'mainTank' } } }), 'fueltank')
  h.eq(holds({ energyStorage = { { 'type', 'name' }, { 'pressureTank', 'air' } } }), nil, 'air is no fuel')
  h.eq(holds({ pressureWheels = { { 'name' }, { padMaterial = 'sport' } } }, 'susp_F'), 'pads_F') h.eq(holds({ pressureWheels = { { 'name' }, { padMaterial = 'sport' } } }), nil, 'whose?')
  h.eq(holds({ powertrain = { HEAD, { 'differential', 'differential_R', 'driveshaft', 1 } } }, 'susp_R'), 'diff_R') h.eq(holds({ differential_F = { gearRatio = 4.1 } }), 'final_F')
  h.eq(holds({ pressureWheels = { { 'name' }, { hubRadius = 0.2 } } }, 'susp_R'), 'wheel_R') h.eq(holds({ pressureWheels = { { 'name' }, { pressurePSI = 30 } } }, 'wheel_F'), 'tyre_F')
  local lid = { controller = { { 'fileName' }, { 'advancedCouplerControl', { name = 'x' } } }, triangles = { {} } }
  local function at(x, y) lid.nodes = metal(12, x, y) return holds(lid) end
  h.eq(at(0.8, -0.1), 'door_FL') h.eq(at(-0.8, -0.1), 'door_FR') h.eq(at(-0.8, 0.7), 'door_RR') h.eq(at(0, -1.4), 'bonnet') h.eq(at(0, 2), 'boot')
  h.eq(holds({ nodes = metal(4, 0, 0), beams = { { 'n1', 'n2' } } }), nil)
  -- (anything may be in a file)
  for _, x in ipairs({ 5, 'x', false, {}, { mainEngine = 3, powertrain = { 1 }, nodes = 'n', beams = { 7 }, pressureWheels = 4, slots2 = { 1, {}, 'x' }, flexbodies = 1 }, { nodes = { {}, { 'a' }, { 'a', 'b', 'c' } } } }) do
    h.eq(known.byContents(x, 'engine', 'x'), nil)
  end
end

function T.one_slot_by_itself()
  h.eq(known.unit('qwe_1', 'Engine'), 'engine') h.eq(known.unit('qwe_1', nil, { mainEngine = { radiatorArea = 0.3 } }), 'radiator')
  h.eq(known.unit('qwe_1', 'Front Struts'), nil, 'a piece is no unit') h.eq(known.unit('qwe_1', 'License Plate', { mainEngine = { radiatorArea = 0.3 } }), nil) h.eq(known.unit('qwe_1'), nil)
end

------------------------------------------------------------------------------------------
-- a car a mod has to do with: { [slot path] = { its description, the part in it, what fits it ... } }

local function modcar(slots, parts)
  local root = { chosenPartName = 'stock_main', path = '/', children = {} }
  local paths, says = {}, {}
  for p in pairs(slots) do paths[#paths + 1] = p end
  table.sort(paths, function(a, b) return #a < #b end)
  for _, p in ipairs(paths) do
    local at, path, over = root, '/', nil
    for id in p:gmatch('[^/]+') do
      path, over = path .. id .. '/', at
      at.children = at.children or {}
      at.children[id] = at.children[id] or { id = id, path = path, chosenPartName = '', suitablePartNames = {} }
      at = at.children[id]
    end
    local x = slots[p]
    at.chosenPartName = x[2]
    for i = 3, #x do at.suitablePartNames[#at.suitablePartNames + 1] = x[i] end
    if x[2] ~= '' then at.suitablePartNames[#at.suitablePartNames + 1] = x[2] end
    says[tostring(over.chosenPartName) .. p:match('([^/]+)/$')] = x[1]
  end
  local info = { slot = function(part, id) return says[tostring(part) .. id], false end, name = function(part) return parts and parts[part] and parts[part].information and parts[part].information.name end,
    mod = function(part) return (part or '') ~= '' and part:sub(1, 5) ~= 'stock' end, raw = function(part) return parts and parts[part] or { information = {} } end }
  known.mark(root, 'x', info)
  return root, info
end
local CAR = { ['/qa/'] = { 'Body', 'q_body', 'q_body2' }, ['/qa/we/'] = { 'Engine', 'q_eng', 'q_eng2' }, ['/qa/we/rt/'] = { 'Engine Management', 'q_ecu', 'q_ecu2' }, ['/qa/we/zz/'] = { 'Muffler Bearings', 'q_mb', 'q_mb2' },
  ['/qa/ui/'] = { 'Front Suspension', 'q_sf' }, ['/qa/ui/op/'] = { 'Struts', 'q_st', 'q_st2' }, ['/qa/ui/as/'] = { 'Front Wheels', 'q_wh', 'q_wh2' }, ['/qa/ui/as/df/'] = { 'Tires', 'q_ty', 'q_ty2' },
  ['/qa/gh/'] = { 'Rear License Plate', '', 'q_lp' }, ['/qa/jk/'] = { 'Left Skirt', '', 'q_sl', 'q_sl2' }, ['/qa/lz/'] = { 'Side Skirt', '', 'q_k1', 'q_k2' }, ['/qa/xc/'] = { 'Side Skirts', '', 'q_k3', 'q_k4' },
  ['/qa/vb/'] = { 'Rubber Duck', '', 'q_duck' }, ['/qa/nm/'] = { 'Cup Holder', 'q_cup' }, ['/qa/bb/'] = { 'Gear Shift Knob', 'q_k', 'q_kk' }, ['/qa/door_FL/'] = { 'Left Door', 'q_door' } }

function T.a_car_with_names_of_its_own()
  local t = modcar(CAR, { q_k1 = { information = { name = 'Left Wide Skirt' } }, q_k3 = { information = { name = 'Right Wide Skirt' } } })
  local big, l = units.list(t, 'x'), pieces.list(t, 'x')
  h.eq(big.engine.part, 'q_eng') h.eq(big.susp_F.path, '/qa/ui/') h.eq(big.wheel_FL.part, 'q_wh') h.eq(big.wheel_FR.path, '/qa/ui/as/') h.eq(big.door_FL.part, 'q_door')
  local ids = {}
  for _, p in ipairs(l) do ids[#ids + 1] = p.id end
  h.eq(table.concat(ids, ' '), 'ecu strut_F tyre_F skirts other_bb other_jk other_vb other_zz', 'each in its place, the rest at the end; no body, no plate, nothing without a choice')
  h.eq(pieces.get(l, 'ecu').on, 'engine') h.eq(pieces.get(l, 'strut_F').on, 'susp_F') h.eq(pieces.get(l, 'tyre_F').on, 'wheel_F')
  local duck, knob, odd = pieces.get(l, 'other_vb'), pieces.get(l, 'other_bb'), pieces.get(l, 'other_zz')
  h.eq(duck.name, 'Rubber Duck') h.eq(duck.group, 'other') h.eq(duck.at, 'outside') h.eq(duck.more, 1) h.eq(pieces.keeps(duck), false)
  h.eq(knob.at, 'cabin') h.eq(odd.at, 'bonnet', 'it hangs on the engine') h.eq(odd.on, 'engine')
  h.eq(pieces.stuck(l, big, 'other_zz', {}), 'Open the bonnet first')
  -- on and off
  local at = pieces.place(l, { piece = 'other_vb', part = 'q_duck' })
  h.eq(at.id, 'other_vb') h.eq(at.parts['/qa/vb/'].chosenPartName, 'q_duck')
  at = pieces.place(l, { piece = 'other_somewhere', part = 'q_duck' })
  h.eq(at.id, 'other_vb', 'wherever it fits')
  h.eq(select(2, pieces.place(l, { piece = 'other_vb', part = 'y_duck' })), 'It is not for this car')
  h.eq(pieces.kind('other_bb').id, 'other')
  -- (both sides by what they call themselves)
  local s = pieces.swap(pieces.get(l, 'skirts'), 'q_k1')
  h.eq(s['/qa/lz/'].chosenPartName, 'q_k1') h.eq(s['/qa/xc/'].chosenPartName, 'q_k3')
end

-- (a name settles it before a word does; and no mod: nobody asks)
function T.names_come_first()
  local t = modcar({ ['/x_engine/'] = { 'Radiator', 'q_eng', 'q_eng2' }, ['/x_engine/x_engine_ecu/'] = { 'Front Struts', 'q_ecu', 'q_ecu2' }, ['/fancy/'] = { 'Radiator', 'stock_a', 'stock_b' } })
  h.eq(units.list(t, 'x').engine.part, 'q_eng') h.eq(units.list(t, 'x').radiator, nil, "the game's own slot, whatever it says")
  h.eq(pieces.list(t, 'x')[1].id, 'ecu') h.eq(#pieces.list(t, 'x'), 1)
  for m, c in pairs(cars) do
    local some = {}
    for p, part in pairs(c.parts) do some[p] = { 'Engine', part ~= '' and 'stock_' .. part or '', 'stock_other' } end
    local a = modcar(some)
    local n = 0
    for _, p in ipairs(pieces.list(a, m)) do assert(p.kind ~= 'other', m) n = n + 1 end
    assert(n >= 12, m)
  end
end

-- (a car of a mod's made of another's: covet_engine in a car that isn't called covet)
function T.another_cars_names()
  local t = modcar({ ['/covet_body/'] = { '', 'a', 'b' }, ['/covet_body/covet_engine/'] = { '', 'c', 'd' }, ['/covet_body/covet_engine/covet_engine_ecu/'] = { '', 'e', 'f' }, ['/covet_body/covet_hood/'] = { '', 'g', 'h' },
    ['/covet_body/covet_door_L/'] = { '', 'i', 'j' }, ['/covet_body/covet_strange/'] = { '', 'k', 'l' } })
  local big, l = units.list(t, 'x'), pieces.list(t, 'x')
  h.eq(big.engine.part, 'c') h.eq(big.bonnet.part, 'g') h.eq(big.door_FL.part, 'i') h.eq(l[1].id, 'ecu') h.eq(l[2].name, 'Strange', 'no word at all: the name, plain') h.eq(#l, 2)
end

function T.a_broken_mod_breaks_nothing()
  local lines, was = {}, rawget(_G, 'log')
  rawset(_G, 'log', function(_, _, s) lines[#lines + 1] = s end)
  local parts = { ok1 = { information = { name = 'One' } }, bad1 = { mainEngine = {} }, bad2 = { information = {}, nodes = 7 } }
  local t, info = modcar({ ['/a/'] = { 'Rubber Duck', 'ok1', 'bad1', 'bad2', 'ok2' }, ['/b/'] = { 5, 'ok3', 'ok4' }, ['/c/'] = { {}, 'ok3', 'bad1' } }, parts)
  local l = pieces.list(t, 'x')
  h.eq(#l, 2) h.eq(table.concat(pieces.fits(l[1]), ' '), 'ok2', 'what would not load is not offered') h.eq(l[1].more, 1) h.eq(l[2].name, 'B')
  h.eq(known.sound('bad1', info), false) h.eq(known.sound('ok1', info), true) h.eq(known.sound('bad1', nil), true)
  local n = #lines
  assert(n >= 2) pieces.list(t, 'x') h.eq(#lines, n, 'said once')
  -- what throws, and a slot inside itself
  t = { chosenPartName = 'q', children = { zz_a = { id = 'zz_a', path = '/zz_a/', chosenPartName = 'q', suitablePartNames = { 'q', 'r' } } } }
  local at = t.children.zz_a
  for _ = 1, 50 do at.children = { zz_a = { id = 'zz_a', path = at.path .. 'zz_a/', chosenPartName = 'q', suitablePartNames = { 'q', 'r' } } } at = at.children.zz_a end
  local function throws() error('no such file') end
  known.mark(t, 'x', { slot = throws, name = throws, raw = throws, mod = function() return true end })
  l = pieces.list(t, 'x')
  h.eq(#l, 0, 'both parts cannot be read, so neither is offered') h.eq(next(units.list(t, 'x')), nil)
  rawset(_G, 'log', was)
end

return T
