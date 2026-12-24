-- A unit of a car (units.lua) as a thing of its own: what it weighs, how big it is, the car's own meshes it is drawn with, what it's worth;
-- off a car that stands there (workshop.lua) or made up for a yard, a barn, a shelf (loose).
-- A part's record: { kind = 'camp', id = 'part', unit, model, part (what's in its slot), tree (what hangs on it), name, kg, half = { x, y, z } (half its box,
-- m), at = { x, y, z } (its middle, in its car's own frame: x left, y to the rear, z up), look = { { mesh, p, r, s, over } ... }, paints, cond (0..1), km,
-- from (the car it came off, in words), what ('1.5L DOHC I4'), hp (an engine's), own (its dents, torn joints, wear: bfishShop.lua's cut), cells, litres, big (no backpack takes it), worth ($) }
local units = require('beamngFishing/trip/units')
local M = {}

M.LITRES_M3 = 620           -- litres of a boot a m3 of a part's box takes (it's not solid)
M.CELL_M = 0.30             -- m a cell of a boot's grid is wide, for a part
M.BAG_KG = 15               -- kg: heavier, it doesn't go in a backpack
M.VALUE = 0.55              -- the game's own prices ($8400 for an engine) are a world's that has shops: here, to the power of this ($145) ...
M.SCRAP = 0.15              -- ... of which so much is left of a wreck of one

M.PACK = { engine = 'part_lump', gearbox = 'part_lump', susp_F = 'part_lump', susp_R = 'part_lump', fueltank = 'part_lump', exhaust = 'part_lump', silencer = 'part_lump', bonnet = 'part_panel',
  boot = 'part_panel', door_FL = 'part_panel', door_FR = 'part_panel', door_RL = 'part_panel', door_RR = 'part_panel', bumper_F = 'part_panel', bumper_R = 'part_panel',
  wing_L = 'part_panel', wing_R = 'part_panel', windscreen = 'part_panel', seat_F = 'part_seat', seat_FL = 'part_seat', seat_FR = 'part_seat', seat_R = 'part_seat' }

------------------------------------------------------------------------------------------
-- the rules (pure)

-- How big a thing of this box is in a boot: its cells, litres; and is it too big for a backpack?
function M.bulk(half, kg)
  local s = { half[1] * 2, half[2] * 2, half[3] * 2 }
  table.sort(s, function(a, b) return a > b end)
  local function n(m) return math.max(1, math.min(6, math.floor(m / M.CELL_M + 0.6))) end
  local cells = { n(s[1]), n(s[2]) }
  local litres = math.max(1, math.floor(s[1] * s[2] * s[3] * M.LITRES_M3 + 0.5))
  return cells, math.min(400, litres), kg > M.BAG_KG or cells[1] * cells[2] > 4
end

function M.worth(value, cond)
  return math.max(1, math.floor(math.max(1, tonumber(value) or 20) ^ M.VALUE * (M.SCRAP + (1 - M.SCRAP) * cond * cond) + 0.5))
end

-- A unit's own: the box round its nodes, its kg, its meshes about its middle, its price new; and those meshes' names on this car. d: a car's vdata, u: units.list's, without: slot
-- paths in it that don't come along ({ [path] = true }).
function M.measure(d, u, without)
  local function along(path)
    if path:sub(1, #u.path) ~= u.path then return false end
    for p in pairs(without or {}) do if path:sub(1, #p) == p then return false end end
    return true
  end
  local function mine(n)
    local cap = not n.wheelID and type(n.name) ~= 'string' and n.node1        -- (a hubcap's: it knows only the axle it's on)
    if u.wheel then
      local w = n.wheelID and d.wheels[n.wheelID]
      if cap then for _, x in pairs(d.wheels) do if (x.node1 == n.node1 and x.node2 == n.node2) or (x.node1 == n.node2 and x.node2 == n.node1) then w = x end end end
      return w and w.name == u.wheel
    end
    return not n.wheelID and not cap and n.partPath and along(n.partPath)
  end
  local lo, hi, kg = { math.huge, math.huge, math.huge }, { -math.huge, -math.huge, -math.huge }, 0
  for _, n in pairs(d.nodes) do
    if mine(n) then
      kg = kg + (tonumber(n.nodeWeight) or 0)
      local p = { n.pos.x, n.pos.y, n.pos.z }
      for k = 1, 3 do lo[k], hi[k] = math.min(lo[k], p[k]), math.max(hi[k], p[k]) end
    end
  end
  if kg <= 0 then return nil end
  local at, half = {}, {}
  local least = (units.byId[u.id] or {}).half or { 0.045, 0.045, 0.045 }
  for k = 1, 3 do at[k], half[k] = (lo[k] + hi[k]) / 2, math.max(least[k], (hi[k] - lo[k]) / 2) end
  local look, meshes = {}, {}
  for _, f in pairs(d.flexbodies or {}) do
    local yes = f.partPath and along(f.partPath) and f._group_nodes and #f._group_nodes > 0
    if yes and u.wheel then yes = mine(d.nodes[f._group_nodes[#f._group_nodes]] or {}) end
    if yes then
      meshes[#meshes + 1] = f.mesh
      local p, r, s = f.pos or {}, f.rot or {}, f.scale
      look[#look + 1] = { mesh = f.originalMesh or f.mesh, p = { (tonumber(p.x) or 0) - at[1], (tonumber(p.y) or 0) - at[2], (tonumber(p.z) or 0) - at[3] },
        r = { tonumber(r.x) or 0, tonumber(r.y) or 0, tonumber(r.z) or 0 }, s = s and { tonumber(s.x) or 1, tonumber(s.y) or 1, tonumber(s.z) or 1 } or nil,
        over = f.materialOverride }
    end
  end
  local value = 0
  for path, part in pairs(d.activeParts or {}) do
    local info = along(path) and (d.activePartsData or {})[part]
    value = value + (info and info.information and tonumber(info.information.value) or 0)
  end
  return { kg = math.floor(kg * 10 + 0.5) / 10, half = half, at = at, look = look, meshes = meshes, value = u.wheel and value / 2 or value }
end

-- A value at x of the game's own tables: { { 'rpm', name }, { x, y } ... }.
local function along(rows, x, col)
  local px, py
  for i = 2, #rows do
    local rx, ry = tonumber(rows[i][1]), tonumber(rows[i][col or 2])
    if rx and ry then
      if rx >= x then return px and rx > px and py + (ry - py) * (x - px) / (rx - px) or ry end
      px, py = rx, ry
    end
  end
  return py
end

local function blown(d)
  local e = type(d.mainEngine) == 'table' and d.mainEngine
  return e and type(e.supercharger) == 'string' and type(d[e.supercharger]) == 'table'
end

-- The most a car's engine gives (hp), from the numbers it's built of, as the game reckons it (combustionEngine.lua): its torque with what its intake and
-- exhaust add, its boost where its turbo's wastegate holds it, less its own friction; within 3 hp of the
-- game's own cards on 30 cars. nil: it isn't one of those, or has a supercharger (not reckoned: a number too low is worse than none).
function M.power(d)
  local e = type(d.mainEngine) == 'table' and d.mainEngine
  if not (e and type(e.torque) == 'table' and #e.torque > 2) or blown(d) then return nil end
  local function mod(k, x, none) return type(e[k]) == 'table' and #e[k] > 1 and along(e[k], x) or none end
  local t = type(e.turbocharger) == 'string' and type(d[e.turbocharger]) == 'table' and d[e.turbocharger] or nil
  local psi = t and tonumber(type(t.wastegateStart) == 'table' and t.wastegateStart[#t.wastegateStart] or t.wastegateStart) or 0
  local best = 0
  for rpm = 500, tonumber(e.maxRPM) or 7000, 100 do
    local av = rpm * math.pi / 30
    local nm = along(e.torque, rpm) * mod('torqueModMult', rpm, 1) + mod('torqueModIntake', rpm, 0) + mod('torqueModExhaust', rpm, 0)
    if t and type(t.engineDef) == 'table' then nm = nm * (1 + 0.0000087 * psi * 6894.76 * (along(t.engineDef, rpm) or 0)) end
    best = math.max(best, (nm - (tonumber(e.friction) or 0) - (tonumber(e.dynamicFriction) or 0) * av) * av)
  end
  return best > 0 and math.floor(best / 745.7 + 0.5) or nil
end

-- What it is, in the game's own words, for what has something to say ('1.5L DOHC I4', '5-Speed Manual'); and an engine's power.
M.TELLS = { engine = { 'Engine' }, gearbox = { 'Transmission', 'Gearbox', 'Transaxle' } }
function M.tells(d, u)
  local words = M.TELLS[u.id]
  if not words then return nil end
  local info = (d.activePartsData or {})[u.part]
  local s = info and info.information and info.information.name
  if type(s) == 'string' then
    for _, w in ipairs(words) do s = s:gsub('%s*%f[%a]' .. w .. '%f[%A]', '') end
    s = s:gsub('^%s+', ''):gsub('%s+$', '')
    if s == '' or #s > 34 then s = nil end
  else s = nil end
  if s and u.id == 'engine' and blown(d) then s = s .. ', supercharged' end
  return s, u.id == 'engine' and M.power(d) or nil
end
function M.told(what, hp) return what and hp and what .. ', ' .. hp .. ' hp' or what or hp and hp .. ' hp' or nil end

-- How many firm joints there are between two units (a covet's engine is bolted to its front axle: taken away under it, it fell out).
function M.joints(d, u, o)
  local function of(id, x)
    local n = d.nodes[id]
    return n ~= nil and n.partPath ~= nil and n.partPath:sub(1, #x.path) == x.path
  end
  local n = 0
  for _, b in pairs(d.beams or {}) do
    if (b.beamType or 0) ~= 2 and (tonumber(b.beamSpring) or 0) > 1e5 and b.id1 and b.id2
      and ((of(b.id1, u) and of(b.id2, o)) or (of(b.id1, o) and of(b.id2, u))) then n = n + 1 end
  end
  return n
end

-- Where things that came off a car lie: beside it, each at its own place along it, none in another. All in the car's frame (x left, y to the rear, m).
-- list: { { x, y, hx, hy (half its box) } ... }; car: { x, y, hx, hy }; taken: { { x, y, hx, hy } ... } what lies and stands there; side: 1 or -1, yours;
-- ok(x, y): may it lie there (a wall, a slope). Returns { { x, y } or false ... }.
M.GAP_M = 0.12              -- m between two of them
M.SILL_M = 0.35             -- m from the car's side
function M.layout(list, car, taken, side, ok)
  local all, out = { { car.x, car.y, car.hx, car.hy } }, {}
  for _, t in ipairs(taken or {}) do all[#all + 1] = t end
  for i, p in ipairs(list) do
    local places = {}
    for _, s in ipairs({ side, -side }) do
      for lane = 0, 8 do
        for step = 0, 14 do
          local dx, dy = lane * 0.4, math.ceil(step / 2) * 0.22 * (step % 2 == 0 and 1 or -1)
          -- (rather a little further along the car than out in a second row; the other side is a last resort)
          places[#places + 1] = { car.x + s * (car.hx + M.SILL_M + p[3] + dx), p[2] + dy, math.abs(dy) + 1.1 * dx + (s ~= side and 3.5 or 0) }
        end
      end
    end
    table.sort(places, function(a, c) if a[3] ~= c[3] then return a[3] < c[3] end return a[1] * 100 + a[2] < c[1] * 100 + c[2] end)
    out[i] = false
    for _, q in ipairs(places) do
      local free = true
      for _, t in ipairs(all) do
        if math.abs(q[1] - t[1]) < p[3] + t[3] + M.GAP_M and math.abs(q[2] - t[2]) < p[4] + t[4] + M.GAP_M then free = false break end
      end
      if free and (not ok or ok(q[1], q[2])) then
        out[i] = { q[1], q[2] }
        all[#all + 1] = { q[1], q[2], p[3], p[4] }
        break
      end
    end
  end
  return out
end

-- What sits behind the panels where the eyes rest: a standing man meets hardly any of a car's gearbox or exhaust, and the body hides nothing that could be
-- unbolted. boxes: { { id, at = { x, y, z }, half } ... } in the car's frame; o, d: the eyes and their way (a unit) in it; reach: m. Returns their ids, the
-- nearest first, and how far each is. What lies low under the floor is as tall as UP_M more: seen from above and beside, not from beneath.
M.UP_M, M.LOW_M = 0.45, 0.62
function M.behind(boxes, o, d, reach)
  local hit = {}
  for _, b in ipairs(boxes) do
    local t0, t1 = 0, reach
    for k = 1, 3 do
      local lo, hi = b.at[k] - b.half[k] - 0.05, b.at[k] + b.half[k] + 0.05
      if k == 3 and hi < M.LOW_M then hi = math.min(M.LOW_M, hi + M.UP_M) end
      if math.abs(d[k]) < 1e-9 then
        if o[k] < lo or o[k] > hi then t0, t1 = 1, 0 end
      else
        local p, q = (lo - o[k]) / d[k], (hi - o[k]) / d[k]
        t0, t1 = math.max(t0, math.min(p, q)), math.min(t1, math.max(p, q))
      end
    end
    if t0 <= t1 then hit[#hit + 1] = { b.id, t0 } end
  end
  table.sort(hit, function(a, c) if a[2] ~= c[2] then return a[2] < c[2] end return a[1] < c[1] end)
  local ids, far = {}, {}
  for i, e in ipairs(hit) do ids[i], far[e[1]] = e[1], e[2] end
  return ids, far
end

-- How a part looks packed, and its picture: said in its record, or, taken off before there were any, by what it is.
function M.packOf(r) return r.pack or r.name == 'Wheel' and 'part_wheel' or M.PACK[r.unit or ''] or 'part_box' end

-- Its record. how: { cond, km, from, paints, without }.
function M.make(d, u, model, how)
  local m = M.measure(d, u, how.without)
  if not m then return nil end
  local cells, litres, big = M.bulk(m.half, m.kg)
  local pack = u.wheel and 'part_wheel' or M.PACK[u.id] or 'part_box'
  local what, hp = M.tells(d, u)
  return { pack = pack, icon = pack, unit = u.id, what = what, hp = hp, model = model, part = u.part, tree = units.slim(u.slot, how.without), name = u.wheel and 'Wheel' or u.name, kg = m.kg, half = m.half, at = m.at, look = m.look,
    paints = how.paints, cond = how.cond, km = how.km, from = how.from, cells = cells, litres = litres, big = big or nil, value = m.value, worth = M.worth(m.value, how.cond) }
end

------------------------------------------------------------------------------------------
-- without a car (the game's own parts files)

local shelf = {}                          -- 'model/config' -> { vdata, tree }
M.SHELF = 6                               -- cars' data kept at once
local order = {}

local function dataOf(model, config)
  local cars = require('beamngFishing/trip/cars')
  local c, name = cars.configOf({ model = model, config = config })
  if not c then return nil end
  local key = model .. '/' .. name
  if not shelf[key] then
    local dir = '/vehicles/' .. model .. '/'
    local b = require('jbeam/loader').loadJbeam(0, nil, { dir, '/vehicles/common/' }, c)
    if not b then return nil end
    -- (the turns and moves of its slots, which the game gives a mesh only when it loads it)
    local ju = require('jbeam/utils')
    for _, f in pairs(b.vdata.flexbodies or {}) do
      local p, r = f.pos or {}, f.rot or {}
      local x, y, z, rx, ry, rz = ju.getFlexbodyPosRotAfterNodeRotateOffsetMove(f, p.x or 0, p.y or 0, p.z or 0, r.x or 0, r.y or 0, r.z or 0)
      if x ~= nil then f.pos = { x = x, y = y, z = z } end
      if rx ~= nil then f.rot = { x = rx, y = ry, z = rz } end
    end
    shelf[key] = { vdata = b.vdata, tree = b.config.partsTree }
    order[#order + 1] = key
    if #order > M.SHELF then shelf[table.remove(order, 1)] = nil end
  end
  return shelf[key], name
end

-- Which version of its model a part that lies about is off: the common ones mostly, now and then one of the few hundred, or of the twenty built for
-- races. configs: the game's ({ [name] = { Population } }); rnd: 0..1.
function M.pick(configs, rnd)
  local names, sum = {}, 0
  for k, c in pairs(configs or {}) do
    local n = tonumber(c.Population) or 0
    if n > 0 then names[#names + 1] = { k, math.sqrt(n) } sum = sum + math.sqrt(n) end
  end
  table.sort(names, function(a, b) return a[1] < b[1] end)
  local x = rnd * sum
  for _, e in ipairs(names) do
    x = x - e[2]
    if x <= 0 then return e[1] end
  end
  return names[#names] and names[#names][1]
end

-- A part that lies about, off no car in the world: its record, ready for items.spawn('part', ...) or a boot; nil: that model has none such.
-- (0.1 to 0.2 s the first time for a model: ask while the player stands.) how: { config, km, paints, from }.
function M.loose(unit, model, cond, how)
  how = how or {}
  -- (an engine may be of any of its versions, that's what makes one worth finding; the rest are much the same on all of them, and each version read
  -- costs a moment)
  if not how.config and M.TELLS[unit] then
    local info = core_vehicles.getModel(model)
    local name = M.pick(info and info.configs, how.rnd or math.random())
    if name then
      local rec = M.loose(unit, model, cond, { config = name, km = how.km, paints = how.paints, from = how.from })
      if rec then return rec end
    end
  end
  local ok, d = pcall(dataOf, model, how.config)
  if not ok or not d then
    if log then log('W', 'beamngFishing', 'no parts of a ' .. tostring(model) .. ': ' .. tostring(d)) end
    return nil
  end
  local list = units.list(d.tree, model)
  local u = list[unit]
  if not u or u.part == '' then return nil end
  local info = core_vehicles.getModel(model)
  local name = info and info.model and ((info.model.Brand and info.model.Brand .. ' ' or '') .. (info.model.Name or model)) or model
  local without = {}
  for _, o in ipairs(units.drops(list, unit)) do if M.measure(d.vdata, o) then without[o.path] = true end end
  local rec = M.make(d.vdata, u, model, { without = without, cond = cond or 0.6, km = how.km, paints = how.paints, from = how.from or name })
  if rec then rec.kind, rec.id = 'camp', 'part' end
  return rec
end

return M
