-- A small car made up for the catalogue's tests: its parts as jbeam/io gives them, a book of them, its tree.
local M = {}

local function slot(name, default, deny) return { name = name, allowTypes = { name }, denyTypes = deny or {}, default = default or '' } end
local function part(kind, name, value, kg, slots, more)
  local p = { slotType = kind, information = { name = name, value = value }, slots2 = slots, nodes = { { 'id', 'posX', 'posY', 'posZ' }, { nodeWeight = kg / 2 }, { name .. 1, 0, 0, 0 }, { name .. 2, 1, 0, 0 } } }
  for k, v in pairs(more or {}) do p[k] = v end
  return p
end
local function wheel(axle, name, value) return part('wheel_' .. axle .. '_4', name, value, 9, nil, { pressureWheels = { { 'name' }, { numRays = 10 }, { hubNodeWeight = 0.5 }, { nodeWeight = 0.3 } } }) end

M.PARTS = {
  toy = part('main', 'Toy', 9000, 400, { slot('toy_engine', 'toy_engine_a'), slot('toy_hood', 'toy_hood'), slot('toy_radiator', 'toy_radiator'), slot('toy_suspension_F', 'toy_suspension_F'),
    slot('toy_suspension_R', 'toy_suspension_R'), slot('toy_seat_FL', 'toy_seat_FL') }),
  toy_engine_a = part('toy_engine', '1.5L Engine', 5000, 120, { slot('toy_intake', 'toy_intake'), slot('toy_transmission', 'toy_box_4x4'), slot('toy_exhaust', 'toy_exhaust') }),
  toy_engine_b = part('toy_engine', '2.0L Engine', 8000, 150, { slot('toy_intake_b', 'toy_intake_b'), slot('toy_transmission', 'toy_box_4x4'), slot('toy_exhaust_b', 'toy_exhaust_b') }),
  toy_intake = part('toy_intake', 'Stock Intake', 200, 4),
  toy_turbo = part('toy_intake', 'Stage 3 Turbocharger', 7700, 14, { slot('toy_boost', 'toy_boost') }),
  toy_boost = part('toy_boost', 'Boost Controller', 300, 1),
  toy_boost_race = part('toy_boost', 'Race Boost Controller', 900, 1),
  toy_intake_b = part('toy_intake_b', 'Big Intake', 400, 5),
  toy_box_4x4 = part('toy_transmission', '5-Speed Gearbox, 4x4', 3000, 60, { slot('toy_cog', 'toy_cog_long') }),
  toy_box = part('toy_transmission', '5-Speed Gearbox', 500, 40, { slot('toy_cog', 'toy_cog_long') }),
  toy_cog_long = part('toy_cog', 'Long Cog', 40, 1), toy_cog_short = part('toy_cog', 'Short Cog', 60, 1),
  toy_exhaust = part('toy_exhaust', 'Exhaust', 250, 16),
  toy_exhaust_ss = part('toy_exhaust', 'SS Exhaust', 700, 16),
  toy_exhaust_b = part('toy_exhaust_b', 'Big Exhaust', 900, 18),
  toy_hood = part('toy_hood', 'Hood', 290, 15), toy_hood_cf = part('toy_hood', 'Carbon Hood', 1500, 9),
  toy_radiator = part('toy_radiator', 'Radiator', 390, 5), toy_radiator_race = part('toy_radiator', 'Race Radiator', 650, 5),
  toy_seat_FL = part('toy_seat_FL', 'Seat', 280, 16), toy_seat_race_FL = part('toy_seat_FL', 'Race Seat', 1100, 12),
  toy_license_plate = part('toy_seat_FL', 'Nothing Much', 0, 1),
  toy_dummy = part('toy_seat_FL', 'Passenger', 50, 70, nil, { information = { name = 'Passenger', value = 50, isAuxiliary = true } }),
  toy_suspension_F = part('toy_suspension_F', 'Front Suspension', 1500, 18, { slot('wheel_F_4', 'steel_F') }),
  toy_suspension_R = part('toy_suspension_R', 'Rear Suspension', 1500, 18, { slot('wheel_R_4', 'steel_R') }),
  steel_F = wheel('F', '13x5 Toy Steel Front Wheels (Black)', 100), steel_R = wheel('R', '13x5 Toy Steel Rear Wheels (Black)', 100),
  alloy_F = wheel('F', '14x6 Toy Blades Front Wheels', 400), alloy_R = wheel('R', '14x6 Toy Blades Rear Wheels', 400),
  toy_skid = part('wheel_F_4', 'Skids', 50, 3),
}

local function has(l, x) for _, e in ipairs(l) do if e == x then return true end end return false end
M.book = {
  part = function(name) return M.PARTS[name] end,
  fit = function(s)
    local out = {}
    for name, p in pairs(M.PARTS) do if has(s.allowTypes, p.slotType) and not has(s.denyTypes, p.slotType) then out[#out + 1] = name end end
    table.sort(out)
    return out
  end,
  say = function(name) return M.PARTS[name].information.name end,
}

-- The car as its version is made: front-wheel drive. put: { [slot path] = part } in place of what's there ('' : nothing).
function M.tree(put)
  local chosen = { ['/toy_engine/toy_transmission/'] = 'toy_box', ['/toy_engine/toy_transmission/toy_cog/'] = 'toy_cog_short' }
  for k, v in pairs(put or {}) do chosen[k] = v end
  local function make(name, path)
    local n = { chosenPartName = name, path = path }
    for _, s in ipairs((M.PARTS[name] or {}).slots2 or {}) do
      n.children = n.children or {}
      local to = path .. s.name .. '/'
      local child = make(chosen[to] or s.default, to)
      child.suitablePartNames = M.book.fit(s)
      n.children[s.name] = child
    end
    return n
  end
  return make('toy', '/')
end

M.CAR = { id = 'car1', name = 'your Toy', model = 'toy', config = 'base' }

return M
