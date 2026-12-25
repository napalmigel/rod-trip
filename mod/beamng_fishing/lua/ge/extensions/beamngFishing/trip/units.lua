-- What a car is made of, as a mechanic says it: a covet's configuration has 141 slots, a player sees some 25 things to take off and put on
-- (docs/trip/design.md §3). A unit is the slot of a car's parts tree it hangs in, with all that hangs on it: a door with its glass and mirror, an
-- engine with its manifolds, turbo and air box. What the game hangs on an engine besides (gearbox, exhaust, radiator) is a unit of its own (drops).
-- What matches nothing here stays on the body.
-- Wheels: the game's configurations have one slot for both wheels of an axle; here each wheel is a unit of its own (cars.lua leaves the one
-- that's off out of the car: `gone`), and the two of an axle are of one kind.
-- Pure (tests/test_units.lua, on 26 of the game's cars): a tree is a car's config.partsTree: { chosenPartName, path, children = { [slot] = ... },
-- suitablePartNames = what the game would let you put there }.
local M = {}

-- id, name, what its slot is called (the model's name taken off it; Lua patterns, from its start), and
--   jack    only with the car on the jack: it stands on this
--   bolts   s of the gun to take it off or put it on
--   bare    these must be off before it
--   under   ... and these, on a car where they are bolted to it (parts.joints)
--   sheet   sheet metal: its dents go with it
--   quick   comes off without the car being made anew (cars.hide): nothing of the car's works depends on it
--   lid     ... and it's a door, a bonnet, a boot lid: it stops being one (on again, it takes the car made anew)
--   moves   its pieces hang from each other: how they hang is no dent
--   half    half its box at least (m): the game's own for it has two nodes
--   drops   what hangs on it in the game's tree and comes off with it as a thing of its own (an engine's 3 m of exhaust)
--   heavy   the car's springs feel it: let up, or down, softly (bfishShop.lua's ease)
--   inner   it sits under the bonnet or the floor: found behind the panels the eyes meet first (parts.behind)
--   called  ... another name for some of them (an air-cooled car's oil cooler)
--   but     ... of the slots that match, not these
M.UNITS = {
  { id = 'engine', name = 'Engine', slot = { '^engine$', '^engine_mid$', '^engine_midengine$', '^engine_ohv$', '^engine_alt$', '^autobuggy_engine$' }, bolts = 9, heavy = true, inner = true,
    drops = { 'gearbox', 'exhaust', 'radiator', 'n2o' } },
  { id = 'gearbox', name = 'Transmission', slot = { '^transmission', '^%w+_transmission', '^transaxle', '^%w+_transaxle' }, bolts = 6, half = { 0.16, 0.28, 0.17 }, heavy = true, inner = true },
  { id = 'radiator', name = 'Radiator', slot = { '^radiator', '^%w+_radiator', '^burnside_radsupport', '^oilcooler' }, called = { ['^oilcooler'] = 'Oil cooler' }, bolts = 3, half = { 0.27, 0.05, 0.19 }, inner = true },
  { id = 'exhaust', name = 'Exhaust', slot = { '^exhaust', '^%w+_exhaust', '^flathead_v8_exhaust', '^downpipe', '^sbr_muffler' }, but = { '^grille_exhaust' }, bolts = 4, half = { 0.12, 0.3, 0.06 }, inner = true },
  { id = 'silencer', name = 'Muffler', slot = { '^muffler', '^desert_muffler' }, bolts = 2, inner = true },
  { id = 'n2o', name = 'Nitrous kit', slot = { '^n2o_system$' }, bolts = 1.5, half = { 0.12, 0.30, 0.12 }, inner = true },
  { id = 'fueltank', name = 'Fuel tank', slot = { '^fueltank$', '^fueltank_L$' }, bolts = 4, half = { 0.30, 0.20, 0.10 }, inner = true },
  { id = 'susp_F', name = 'Front axle', slot = { '^suspension_F$' }, bolts = 8, jack = true, moves = true, bare = { 'wheel_FL', 'wheel_FR' }, under = { 'engine' } },
  { id = 'susp_R', name = 'Rear axle', slot = { '^suspension_R$' }, bolts = 8, jack = true, moves = true, bare = { 'wheel_RL', 'wheel_RR' }, under = { 'engine' } },
  { id = 'bonnet', name = 'Hood', slot = { '^hood$', '^hood_early$', '^hood_popup$', '^hood_support$' }, bolts = 2, sheet = true, quick = true, lid = true },
  { id = 'boot', name = 'Trunk lid', slot = { '^trunk$', '^tailgate$', '^decklid$', '^tailgate_h', '^tailgate_wagon$' }, called = { ['^tailgate'] = 'Tailgate', ['^decklid'] = 'Decklid' }, bolts = 2, sheet = true, quick = true, lid = true },
  { id = 'door_FL', name = 'Left door', slot = { '^door_F?L$', '^door_F?L_%d?[dh]' }, bolts = 3, sheet = true, quick = true, lid = true },
  { id = 'door_FR', name = 'Right door', slot = { '^door_F?R$', '^door_F?R_%d?[dh]' }, bolts = 3, sheet = true, quick = true, lid = true },
  { id = 'door_RL', name = 'Rear left door', slot = { '^door_RL', '^reardoor_L$' }, bolts = 3, sheet = true, quick = true, lid = true },
  { id = 'door_RR', name = 'Rear right door', slot = { '^door_RR', '^reardoor_R$' }, bolts = 3, sheet = true, quick = true, lid = true },
  { id = 'bumper_F', name = 'Front bumper', slot = { '^bumper_F$', '^bumper_F_early$', '^bumper_F_popup$' }, bolts = 2, sheet = true, quick = true },
  { id = 'bumper_R', name = 'Rear bumper', slot = { '^bumper_R$', '^bumper_R_early$' }, bolts = 2, sheet = true, quick = true },
  { id = 'wing_L', name = 'Left fender', slot = { '^fender_F?L$', '^fender_L_' }, bolts = 2.5, sheet = true, quick = true },
  { id = 'wing_R', name = 'Right fender', slot = { '^fender_F?R$', '^fender_R_' }, bolts = 2.5, sheet = true, quick = true },
  { id = 'seat_FL', name = 'Left seat', slot = { '^seat_FL$' }, bolts = 2, quick = true },
  { id = 'seat_FR', name = 'Right seat', slot = { '^seat_FR$' }, bolts = 2, quick = true },
  { id = 'seat_F', name = 'Front bench', slot = { '^seats_F$', '^seat_F$' }, bolts = 2, quick = true },
  { id = 'seat_R', name = 'Rear seat', slot = { '^seats?_R$' }, bolts = 2, quick = true },
  { id = 'headlight_L', name = 'Left headlight', slot = { '^headlight_L$', '^headlight_L_[aep]' }, bolts = 1.2 },
  { id = 'headlight_R', name = 'Right headlight', slot = { '^headlight_R$', '^headlight_R_[aep]' }, bolts = 1.2 },
  { id = 'taillight_L', name = 'Left taillight', slot = { '^taillight_L$', '^taillight_L_[aehw]' }, bolts = 1.2 },
  { id = 'taillight_R', name = 'Right taillight', slot = { '^taillight_R$', '^taillight_R_[aehw]' }, bolts = 1.2 },
  { id = 'windscreen', name = 'Windshield', slot = { '^windshield$', '^glass_F$' }, bolts = 3, quick = true },
}
M.WHEELS = { FL = 'Front left wheel', FR = 'Front right wheel', RL = 'Rear left wheel', RR = 'Rear right wheel' }
M.WHEEL_BOLTS = 2.4

M.byId = {}
for _, u in ipairs(M.UNITS) do M.byId[u.id] = u end
for w, name in pairs(M.WHEELS) do
  M.byId['wheel_' .. w] = { id = 'wheel_' .. w, name = name, wheel = w, bolts = M.WHEEL_BOLTS, jack = true, quick = true }
end

-- How many bolts hold it, for putting it on (setin.lua).
M.NUTS = { engine = 9, gearbox = 6, exhaust = 5, susp_F = 8, susp_R = 8, silencer = 2, n2o = 2, headlight_L = 2, headlight_R = 2, taillight_L = 2, taillight_R = 2 }
function M.nuts(id) return M.NUTS[id] or 4 end

-- A slot's name without its model's ('covet_hood' -> 'hood'; the game's families too: 'etk_engine').
function M.base(slot, model)
  if model and slot:sub(1, #model + 1) == model .. '_' then return slot:sub(#model + 2) end
  local rest = slot:match('^etk_(.+)$') or slot:match('^pickup_(.+)$') or slot:match('^pigeon_(.+)$')
  return rest or slot
end

local function find(slot, model)
  local b = M.base(slot, model)
  for _, u in ipairs(M.UNITS) do
    local not_this = false
    for _, p in ipairs(u.but or {}) do not_this = not_this or b:find(p) ~= nil end
    -- (by its whole name too: an sbr's silencer is all of its exhaust)
    if not not_this then for _, p in ipairs(u.slot) do if b:find(p) or slot:find(p) then return u end end end
  end
  local axle = b:match('^wheel_([FR])_')
  if axle then return { axle = axle } end
end
-- (the same few hundred names at every look at a car)
local names = {}
local function unitOf(slot, model)
  local key = slot .. '|' .. tostring(model)
  if names[key] == nil then names[key] = find(slot, model) or false end
  return names[key] or nil
end
M.unitOf = unitOf

-- The units of a car: { [unit id] = { id, name, path (its slot's), part (what's in it, '' = off), slot = the tree's node, all = { the slots of its kind,
-- { path, slot } } } }, the outermost slot of each kind that has something in it (a car has one for each engine's exhaust, and one of them filled).
-- gone: { FL = true }: that wheel is off.
function M.list(tree, model, gone)
  local out = {}
  -- (a mod's slots may be called anything: known.lua says which are units)
  local mods = require('beamngFishing/trip/known').finder(tree, model)
  local function walk(node, path, inside)
    local ids = {}
    for id in pairs(node.children or {}) do ids[#ids + 1] = id end
    table.sort(ids)
    for _, id in ipairs(ids) do
      local child = node.children[id]
      local at = child.path or (path .. id .. '/')
      local u = unitOf(id, model) or (mods and mods(child)) or nil
      if u and u.axle then
        for _, side in ipairs({ 'L', 'R' }) do
          local w = u.axle .. side
          local key = 'wheel_' .. w
          if not out[key] then
            local off = (gone and gone[w]) or (child.chosenPartName or '') == ''
            out[key] = { id = key, name = M.WHEELS[w], wheel = w, path = at, part = off and '' or child.chosenPartName, slot = child }
          end
        end
      elseif u and not inside[u.id] and not (u.id == 'silencer' and inside.exhaust) then
        local part, was, name = child.chosenPartName or '', out[u.id], u.name
        for p, n in pairs(u.called or {}) do if M.base(id, model):find(p) then name = n end end
        local all = was and was.all or {}
        all[#all + 1] = { path = at, slot = child }
        if not was or (was.part == '' and part ~= '') then was = { id = u.id, name = name, path = at, part = part, slot = child } end
        was.all, out[u.id] = all, was
      end
      local deeper = inside
      if u and u.id then deeper = setmetatable({ [u.id] = true }, { __index = inside }) end
      walk(child, at, deeper)
    end
  end
  walk(tree, '/', {})
  return out
end

-- The unit a part of the car belongs to, by its slot path (and the wheel it's on): the innermost, or nil: the body's.
function M.at(list, path, wheel)
  if wheel and list['wheel_' .. wheel] then
    local w = list['wheel_' .. wheel]
    if w.part ~= '' then return w end
  end
  local best
  for _, u in pairs(list) do
    if not u.wheel and path and path:sub(1, #u.path) == u.path and (not best or #u.path > #best.path) then best = u end
  end
  return best
end

-- The units that hang in this one and come off it as things of their own: { their list entries }.
function M.drops(list, id)
  local u, out = list[id], {}
  for _, x in ipairs(u and not u.wheel and (M.byId[id] or {}).drops or {}) do
    local o = list[x]
    if o and o.part ~= '' and o.path ~= u.path and o.path:sub(1, #u.path) == u.path then out[#out + 1] = o end
  end
  return out
end

-- Why a unit can't come off now, or nil. lifted: the car is on the jack; sits(other): is that one bolted to it?
function M.stuck(list, id, lifted, sits)
  local u, d = list[id], M.byId[id]
  if not (u and d) or u.part == '' then return 'Already off' end
  if d.jack and not lifted then return 'Jack up the car first' end
  for _, b in ipairs(d.bare or {}) do if list[b] and list[b].part ~= '' then return 'Take off the wheels first' end end
  for _, b in ipairs(sits and d.under or {}) do
    if list[b] and list[b].part ~= '' and sits(b) then return 'Take out the ' .. list[b].name:lower() .. ' first' end
  end
end

-- What is missing for a car to stand on its own feet: a list of words, empty: it may come down.
function M.feet(list)
  local out = {}
  for _, a in ipairs({ 'F', 'R' }) do
    if list['susp_' .. a] and list['susp_' .. a].part == '' then out[#out + 1] = a == 'F' and 'the front axle' or 'the rear axle'
    else
      for _, s in ipairs({ 'L', 'R' }) do
        local w = list['wheel_' .. a .. s]
        if w and w.part == '' then out[#out + 1] = 'the ' .. w.name:lower() end
      end
    end
  end
  return out
end

-- What a driver should know who sits down in it: one line, or nil.
function M.lacks(list)
  local function out(id) return list[id] and list[id].part == '' end
  if out('engine') then return 'No engine' end
  if out('gearbox') and list.engine then return "No transmission: the car won't move" end
  -- (an air-cooled one has a place for an oil cooler, an electric one a radiator's that's empty from the works)
  if out('radiator') and list.radiator.name == 'Radiator' and list.engine and not list.engine.part:find('motor') then return 'No radiator: the engine will overheat' end
end

------------------------------------------------------------------------------------------
-- parts that go from car to car

-- A branch of a tree as plain, small data: what's in its slots, no more. without: { [slot path] = true }: those are empty.
function M.slim(node, without)
  local out = { chosenPartName = node.chosenPartName or '' }
  for id, child in pairs(node.children or {}) do
    out.children = out.children or {}
    out.children[id] = without and without[child.path] and { chosenPartName = '' } or M.slim(child, without)
  end
  return out
end

-- The same thing for the other axle: a wheel_F's names as a wheel_R's, and back.
local function turned(s, from, to) return (s:gsub('_' .. from .. '_', '_' .. to .. '_'):gsub('_' .. from .. '$', '_' .. to)) end
function M.turn(node, from, to)
  local out = { chosenPartName = turned(node.chosenPartName or '', from, to) }
  for id, child in pairs(node.children or {}) do
    out.children = out.children or {}
    out.children[turned(id, from, to)] = M.turn(child, from, to)
  end
  return out
end

local function has(list, x)
  for _, e in ipairs(list or {}) do if e == x then return true end end
  return false
end

-- The tyre in a wheel's tree, or nil.
local function tyreOf(node)
  for id, child in pairs(node and node.children or {}) do
    if id:find('tire', 1, true) and (child.chosenPartName or '') ~= '' then return child.chosenPartName end
    local t = tyreOf(child)
    if t then return t end
  end
end

-- Where a loose unit goes on a car: { id, path, tree (what goes in the slot, nil: it's in it already, only that wheel is off) }, or nil and why.
-- p: { unit, part, tree } (a thing's record); id: the unit's place you look at (nil: its own, or the first free one).
function M.place(list, p, id)
  local d = M.byId[p.unit]
  if not d then return nil, "Doesn't fit this car" end
  if d.wheel then
    local free, why = {}, nil
    for _, w in ipairs({ d.wheel, 'FL', 'FR', 'RL', 'RR' }) do
      local u = list['wheel_' .. w]
      if u and u.part == '' and (not id or id == u.id) and not has(free, u) then free[#free + 1] = u end
    end
    if #free == 0 then return nil, id and 'Wheel already on' or 'All wheels already on' end
    for _, u in ipairs(free) do
      local axle, was = u.wheel:sub(1, 1), d.wheel:sub(1, 1)
      local tree = axle == was and p.tree or M.turn(p.tree, was, axle)
      local other = list['wheel_' .. axle .. (u.wheel:sub(2, 2) == 'L' and 'R' or 'L')]
      if not has(u.slot.suitablePartNames, tree.chosenPartName) then why = why or "Wheel nuts don't match this car"
      elseif other and other.part ~= '' and other.part ~= tree.chosenPartName then why = 'Must match the wheel on the other side'
      -- (the two of an axle have one place in the car's parts: with the new tyre on this one only, one of the two would turn into the other)
      elseif other and other.part ~= '' and tyreOf(tree) and tyreOf(u.slot) and tyreOf(tree) ~= tyreOf(u.slot) then why = 'Tire must match the wheel on the other side'
      else return { id = u.id, wheel = u.wheel, path = u.path, tree = not (other and other.part ~= '') and tree or nil } end
    end
    return nil, why
  end
  -- (a left door's place is the left; anything else has one)
  local u, e = list[p.unit], list.engine
  -- (what hangs on an engine has no place while that is out)
  local hangs = has(M.byId.engine.drops, p.unit)
  if not u and hangs and e and e.part == '' then return nil, 'Put in the engine first' end
  if not u or (id and id ~= u.id) then return nil, u and "Doesn't go there" or "Doesn't fit this car" end
  local to
  for _, s in ipairs(u.all or { u }) do if not to and has(s.slot.suitablePartNames, p.part) then to = s end end
  if not to then return nil, hangs and e and e.part ~= '' and u.path:sub(1, #e.path) == e.path and "Doesn't fit this engine" or "Doesn't fit this car" end
  if u.part ~= '' then return nil, 'Take off the old one first' end
  return { id = u.id, path = to.path, tree = p.tree }
end

------------------------------------------------------------------------------------------
-- its state in words

M.STATES = { { 0.85, 'like new' }, { 0.6, 'slightly worn' }, { 0.35, 'worn' }, { 0.12, 'very worn' }, { -1, 'scrap' } }
function M.word(cond)
  for _, s in ipairs(M.STATES) do if cond >= s[1] then return s[2] end end
end
-- What a card says of it beside its bar: only that nothing is left of it.
function M.scrap(cond) return cond < M.STATES[#M.STATES - 1][1] and 'scrap' or nil end
function M.percent(cond) return string.format('%d %%', math.floor(math.max(0, math.min(1, cond)) * 100 + 0.5)) end

return M
