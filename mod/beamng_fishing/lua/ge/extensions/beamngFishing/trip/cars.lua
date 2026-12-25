-- The trip's cars as records (docs/trip/design.md §8): putting one in the world, reading one back, and making one anew where it stands
-- with other parts or with torn joints whole again, all else as it was. The engine changes a car's parts only by respawning it, new; its
-- shape (dents, torn joints, doors open or shut, each part's wear and paint) is written down before by
-- lua/vehicle/extensions/bfishShop.lua and put back after.
--   cars.spawn(rec)               rec at rec.at in the world: its vehicle id at once (its shape, km and fluids come on 0.35 s later), or nil
--   cars.read(vid, done)          done(rec): the car as it is now, plain data (its shape in the file rec.shape); done(nil): it's gone
--   cars.rebuild(vid, change, done, made) made(): the moment the new car is there. change: { parts = { [slot path] = part name, '' or a branch }, gone = { FL = true or false }, mend =
--                                 { x, y, z, r }, lift = m on the jack, cut = { path, wheel }, add = { units put on (bfishShop.lua) } }:
--                                 done(true, how it went) or done(false, why). One at a time a car; nobody sits in it.
--   cars.keepShape(vid, file, done) its shape alone, for any car of its model (rec.shape = file)
--   cars.of(vid) -> rec | cars.where(o) -> rec.at | cars.units(vid) -> units.lua's list | cars.busy(vid) | cars.remove(rec) | cars.adopt(vid, rec)
-- rec: { id, model, config (a .pc's name; nil: the model's own), parts = { [slot path] = part }, off = { unit ids or patterns of slots that are empty }, bare = { small parts it hasn't got },
--   gone = { FL = true } (wheels), paint = { baseColor = { r, g, b, a }, metallic, roughness, clearcoat, clearcoatRoughness } or a list of three,
--   km, looks (its paint: 1 new .. 0 worn off), vars, units, fluids, engine, shape, at = { x, y, z, qx, qy, qz, qw, level } }
local units = require('beamngFishing/trip/units')
local M = {}

M.DIR = '/temp/beamngFishing/cars/'      -- shapes on the way through a rebuild
M.KEEP = '/settings/beamngFishing/cars/' -- ... of the cars kept with the road, when it has no folder of its map's own (older saves name files in here)
M.WAIT_S = 8                             -- s a car gets to write its shape down, and to come to rest in it
M.EAGER_S, M.ASK_S = 1, 0.2              -- s a car made anew is asked every frame whether it's there; from then on, every so many s ...
M.LATE_S, M.HAND_S = 2, 5                -- ... 'Please wait...' after so many; and after so many what came off it is handed out all the same
M.AGAIN_S = 30                           -- s without a sign: made once more
M.SHAKES = 3                             -- times it's made once more, when it gave no sign or flew apart
M.LAND_S = 0.35                          -- s a car just spawned stands before its shape is put on it (put on at once, it flew apart: the game is
                                         -- still moving it to its place)

local cx
local jobs = {}                          -- vehicle id -> { token, step, left, ... }
local byVid = {}                         -- vehicle id -> record
local hid = {}                           -- vehicle id -> { [unit] = { path, wheel, meshes, mark, at } }: off it, but only out of sight (M.hide)
-- What of a kind of car can't bear to be put back as it stood: an sbr's spoiler, up when it was saved, is pulled down by its motor in one step and breaks
-- the window beside it; a race truck's limit straps are too light. Found out by the net (M.remedy) and kept while the game runs; these are known.
local leave = { sbr = { sbr_spoiler_b = true }, racetruck = { racetruck_limitstrap_R = true } }
M.TRIES = 2                              -- times it's made once more for what it tore, before it gets its old parts back
local bad = {}                           -- vehicle id -> true: it stands there without its shape. Its record stays as it is
local tokens = 0
local trees = {}                         -- 'model/config' -> its parts tree, as the game has it

-- Where this map's cars are kept: a wreck's name is its place's, and another map may have one of the same name.
local function keepIn() return cx and cx.folder and cx.folder() .. 'cars/' or M.KEEP end

local function sweep(dir)
  local fs = rawget(_G, 'FS')
  if not (fs and fs.findFiles and fs.removeFile) then return end
  pcall(function() for _, f in ipairs(fs:findFiles(dir, '*.json', 0, true, false)) do fs:removeFile(f) end end)
end

function M.setup(c)
  cx = c
  jobs, bad, hid = {}, {}, {}
  sweep(M.DIR)                                           -- (left by a game that went down in the middle of one)
  if cx.on then cx.on('stopping', function(keep) if not keep then sweep(keepIn()) end end) end     -- (the road starts over: no car of it is ever asked for again)
end

-- (a road that's given up without having been on: its cars' shapes)
function M.drop() sweep(keepIn()) end

local function obj(id) return id and be:getObjectByID(id) end
local function tell(id, call)
  local o = obj(id)
  if not o then return false end
  o:queueLuaCommand("if not bfishShop then extensions.load('bfishShop') end if bfishShop then " .. call .. ' end')
  return true
end
M.tell = tell

------------------------------------------------------------------------------------------
-- the parts tree (pure)

-- The tree without what's named: units ('radiator', 'wheel_FL' isn't one of them: rec.gone), or slots with a pattern in them ('_hood').
function M.strip(tree, patterns, model)
  local list = model and units.list(tree, model) or {}
  local plain = {}
  for _, p in ipairs(patterns) do
    local u = list[p]
    if u then if not u.wheel then u.slot.chosenPartName, u.slot.children = '', nil end
    elseif not units.byId[p] then plain[#plain + 1] = p end
  end
  local function walk(node)
    for path, child in pairs(node.children or {}) do
      local off = false
      for _, p in ipairs(plain) do off = off or path:find(p, 1, true) ~= nil or (child.chosenPartName or ''):find(p, 1, true) ~= nil end
      if off then child.chosenPartName, child.children = '', nil else walk(child) end
    end
  end
  if #plain > 0 then walk(tree) end
  return tree
end

-- ... and without the small parts named (rec.bare: pieces.lua's ids, 'battery'), which M.strip doesn't know.
function M.small(tree, ids, model, gone)
  local pieces = require('beamngFishing/trip/pieces')
  for _, id in ipairs(ids) do
    if pieces.kind(id) then
      local p = pieces.get(pieces.list(tree, model, gone), id)
      local puts = p and p.part ~= '' and pieces.put(model, tree, p, '')
      if puts then M.change(tree, puts) end
    end
  end
  return tree
end

-- The slot at a path ('/covet_body/covet_hood/'), or nil; make: made if it isn't there.
function M.slot(tree, path, make)
  local at, way = tree, '/'
  for id in (path or ''):gmatch('[^/]+') do
    way = way .. id .. '/'
    if not at then return nil end
    if make then
      at.children = at.children or {}
      at.children[id] = at.children[id] or { id = id, path = way, chosenPartName = '' }
    end
    at = at.children and at.children[id]
  end
  return at
end

-- The tree with other parts in it: { [slot path] = part name, '' (empty) or a branch { chosenPartName, children } }.
function M.change(tree, parts)
  local paths = {}
  for p in pairs(parts or {}) do paths[#paths + 1] = p end
  table.sort(paths, function(a, b) if #a ~= #b then return #a < #b end return a < b end)      -- (a slot before what hangs in it)
  for _, p in ipairs(paths) do
    local at, to = M.slot(tree, p, true), parts[p]
    if type(to) == 'table' then at.chosenPartName, at.children = to.chosenPartName, to.children
    elseif at.chosenPartName ~= to then at.chosenPartName, at.children = to, nil end
  end
  return tree
end

-- { [slot path] = part } of a tree.
function M.flat(tree)
  local out = {}
  local function walk(node, path)
    for id, child in pairs(node.children or {}) do
      local p = path .. id .. '/'
      out[p] = child.chosenPartName or ''
      walk(child, p)
    end
  end
  walk(tree, '/')
  return out
end

-- What differs in a tree from the one it was made of: { [slot path] = part }, nothing said of what hangs in an empty slot.
function M.diff(tree, base)
  local a, b, out = M.flat(tree), M.flat(base), {}
  for p, part in pairs(a) do if b[p] ~= part and not (b[p] == nil and part == '') then out[p] = part end end
  return out
end

------------------------------------------------------------------------------------------
-- the game's side of it

-- The configuration a record's car is made of: the game's own (its .pc) with the record's changes.
local function configOf(rec)
  local dir = '/vehicles/' .. rec.model .. '/'
  local name = rec.config
  if not name then
    local info = core_vehicles.getModel(rec.model)
    name = info and info.model and info.model.default_pc
  end
  if not name then return nil end
  local key = rec.model .. '/' .. name
  if not trees[key] then
    local built = core_vehicle_partmgmt.buildConfigFromString(dir, dir .. name .. '.pc')
    trees[key] = require('jbeam/loader').loadJbeamOnlyConfig({ dir, '/vehicles/common/' }, built)
  end
  if not trees[key] then return nil end
  local c = deepcopy(trees[key])
  c.partConfigFilename = 'vehicles/' .. key .. '.pc'
  M.change(c.partsTree, rec.parts)
  if rec.off then
    M.strip(c.partsTree, rec.off, rec.model)
    for _, u in ipairs(rec.off) do
      local w = u:match('^wheel_([FR][LR])$')
      if w then rec.gone = rec.gone or {} rec.gone[w] = true end
    end
  end
  if rec.bare then M.small(c.partsTree, rec.bare, rec.model, rec.gone) end
  if rec.vars then c.vars = tableMerge(c.vars or {}, rec.vars) end
  if rec.paint then
    local p = rec.paint.baseColor and { rec.paint } or rec.paint
    c.paints = { p[1], p[2] or p[1], p[3] or p[1] }
  end
  if rec.gone and next(rec.gone) then c.bfish = { gone = deepcopy(rec.gone) } end
  return c, name
end
M.configOf = configOf

-- A car's own latches, by name ({ [controller] = true }), made without the catch they come into the world with: a lid that stood open is put
-- back open in the new car, and one that's caught by then tears it apart (bfishShop.lua's release). d: a car's data as the game builds it.
function M.unlatched(d, open)
  local n = 0
  for name in pairs(open or {}) do
    local rows = type(d[name]) == 'table' and d[name].couplerNodes
    local col
    for i, row in ipairs(type(rows) == 'table' and rows or {}) do
      if i == 1 then for k, head in ipairs(row) do if head == 'couplingStartRadius' then col = k end end
      else
        if col and #row > 0 and row[col] then row[col], n = false, n + 1 end
        for _, x in pairs(row) do if type(x) == 'table' and x.couplingStartRadius then x.couplingStartRadius = false end end
        if row.couplingStartRadius then row.couplingStartRadius = false end
      end
    end
  end
  return n
end

-- (the game builds a car from its parts: the wheels that are off are left out before it makes them. A thing of ours that is a part off a
-- car gets the car's own meshes, and the folders they are in.) mode.lua passes these on.
function M.onJbeamLoadingPhase1(_, _, vehicle, _, config)
  local b = config and config.bfish
  M.unlatched(vehicle, b and b.open)
  for _, section in ipairs(b and b.gone and { 'pressureWheels', 'wheels', 'hubWheels', 'hubWheelsTSV', 'hubWheelsTSI', 'monoHubWheels' } or {}) do
    for _, row in pairs(type(vehicle[section]) == 'table' and vehicle[section] or {}) do
      if type(row) == 'table' and row.name and b.gone[tostring(row.name):sub(1, 2)] then row.numRays = 0 end
    end
  end
end

local painted = {}                       -- models whose materials are there
local function materials(model)
  if painted[model] or not loadJsonMaterialsFile then return end
  painted[model] = true
  for i = 0, be:getObjectCount() - 1 do                -- (a car of it stands there: the game loaded them)
    local o = be:getObject(i)
    if o and o:getJBeamFilename() == model then return end
  end
  for _, f in ipairs(FS:findFiles('/vehicles/' .. model .. '/', '*materials.json', -1, true, false)) do pcall(loadJsonMaterialsFile, f) end
end
function M.onClientEndMission() painted = {} end

function M.onJbeamLoadingPhase2(_, _, vehicle, _, config)
  local b = config and config.bfish
  if not (b and b.look) then return end
  materials(b.model)
  local group = {}
  for _, n in pairs(vehicle.nodes or {}) do if n.cid then group[#group + 1] = n.cid end end
  table.sort(group)
  vehicle.flexbodies = {}
  for i, m in ipairs(b.look) do
    vehicle.flexbodies[i - 1] = { cid = i - 1, mesh = m.mesh, _group_nodes = group, pos = { x = m.p[1], y = m.p[2], z = m.p[3] },
      rot = { x = m.r[1], y = m.r[2], z = m.r[3] }, scale = m.s and { x = m.s[1], y = m.s[2], z = m.s[3] } or nil,
      materialOverride = m.over, partPath = vehicle.partPath, partOrigin = vehicle.partName }
  end
  local dirs = { '/vehicles/' .. b.model .. '/' }
  for _, d in ipairs(vehicle.directoriesLoaded or {}) do dirs[#dirs + 1] = d end
  vehicle.directoriesLoaded = dirs
end

-- Where a car stands, for a record.
function M.where(o)
  local p = o:getPosition()
  local q = quatFromDir(vec3(o:getDirectionVector()), vec3(o:getDirectionVectorUp()))
  return { x = p.x, y = p.y, z = p.z, qx = q.x, qy = q.y, qz = q.z, qw = q.w, level = getCurrentLevelIdentifier and getCurrentLevelIdentifier() or nil }
end

-- A record's car in the world, facing its way.
function M.spawn(rec)
  local a = rec.at
  local ok, config, name = pcall(configOf, rec)
  if not ok or not config then
    if log then log('W', 'beamngFishing', 'no configuration for a ' .. tostring(rec.model) .. ' ' .. tostring(rec.config) .. ': ' .. tostring(config)) end
    return nil
  end
  if rec.shape and FS:fileExists(rec.shape) then        -- (the lids it had open: made without their catch)
    local read, s = pcall(jsonReadFile, rec.shape)
    for k, how in pairs(read and type(s) == 'table' and s.latches or {}) do
      if how ~= 'attached' then
        config.bfish = config.bfish or {}
        config.bfish.open = config.bfish.open or {}
        config.bfish.open[k] = true
      end
    end
  end
  local af = rawget(_G, 'core_input_actionFilter')      -- (no "switch to next vehicle" hint)
  if af then
    af.setGroup('beamngFishingSpawn', { 'switch_next_vehicle', 'switch_previous_vehicle' })
    af.addAction(0, 'beamngFishingSpawn', true)
  end
  local o
  M.making = rec                                         -- (on a server it's asked in the middle of it whose this is: convoy.lua)
  ok, o = pcall(core_vehicles.spawnNewVehicle, rec.model, { config = config, pos = vec3(a.x, a.y, a.z),
    rot = quat(a.qx or 0, a.qy or 0, a.qz or 0, a.qw or 1), autoEnterVehicle = false, cling = not rec.shape, safeSpawn = false })
  M.making = nil
  if af then af.addAction(0, 'beamngFishingSpawn', false) end
  if not ok or not o then
    if log then log('W', 'beamngFishing', 'no ' .. tostring(rec.model) .. ': ' .. tostring(o)) end
    return nil
  end
  local id = o:getId()
  rec.vid, rec.config = id, name
  byVid[id] = rec
  tokens = tokens + 1
  bad[id] = nil
  if rec.shape and FS:fileExists(rec.shape) then
    -- (owed: what was done to it when it last was made anew, and it never got its shape)
    jobs[id] = { token = 's' .. tokens, step = 'restore', change = rec.owed and { add = rec.owed.add, mend = rec.owed.mend } or {}, file = rec.shape, left = M.WAIT_S, t0 = os.clockhp(), spawned = true, here = a.shaped == true,
      wait = M.LAND_S }
  else
    jobs[id] = { token = 's' .. tokens, step = 'dress', change = {}, left = 0.35, spawned = true }
  end
  if cx then cx.emit('carOn', id, rec) end
  return id
end

-- A car just put in the world hangs on the jack as it did (jack.lua, at carOn).
function M.lift(id, h) if jobs[id] and jobs[id].step == 'restore' then jobs[id].lift = h end end

function M.remove(rec)
  local id = rec.vid
  local o = obj(id)
  -- (you sit in it: out first, or the game puts you into whatever is next)
  local you, walk = o and rawget(_G, 'getPlayerVehicle') and getPlayerVehicle(0), rawget(_G, 'gameplay_walk')
  if you and you.getId and you:getId() == id and walk and walk.setWalkingMode then pcall(walk.setWalkingMode, true, nil, nil, true) end
  if o then o:delete() end
  if cx and id then cx.emit('carOff', id, rec) end
  if id then byVid[id], jobs[id], bad[id], hid[id] = nil, nil, nil, nil end
  rec.vid = nil
end

function M.of(id) return byVid[id] end
function M.all() return byVid end
-- A car in the world gets the colour its record says, as worn as it is. (It must be awake: its parts are painted one by one.)
function M.paint(rec)
  local p = rec.paint and (rec.paint.baseColor and rec.paint or rec.paint[1])
  if not (p and rec.vid and obj(rec.vid)) then return end
  -- (not by core_vehicle_colors.setVehiclePaint: that counts as the player having changed a car, with the achievement for it, and writes the whole configuration down three times)
  local o, v = obj(rec.vid), core_vehicle_manager.getVehicleData(rec.vid)
  if v and v.config then v.config.paints = { deepcopy(p), deepcopy(p), deepcopy(p) } end
  if core_vehicle_manager.liveUpdateVehicleColors then for i = 1, 3 do pcall(core_vehicle_manager.liveUpdateVehicleColors, rec.vid, o, i, deepcopy(p)) end end
  tell(rec.vid, string.format('bfishShop.paint(%s,%.3f)', serialize(p), rec.looks or 1))
end

-- A car nobody has touched is another wreck from now on (world.lua: the same car farther on): its vehicle goes from one record to the other.
function M.hand(id, rec)
  local old = byVid[id]
  if not obj(id) or jobs[id] or old == rec then return false end
  if old then old.vid = nil end
  byVid[id], rec.vid = rec, id
  if cx then cx.emit('carHanded', id, rec) end
  return true
end
M.rec = M.of
-- A car that's in the world already gets a record of its own (or this one).
function M.adopt(id, rec)
  local o = obj(id)
  if not o then return nil end
  local v = core_vehicle_manager.getVehicleData(id)
  rec = rec or byVid[id] or { owner = 'you' }
  rec.id, rec.model, rec.vid = rec.id or ('c' .. id), o:getJBeamFilename(), id
  rec.config = rec.config or (v and tostring(v.config.partConfigFilename or ''):match('([^/]+)%.pc$'))
  byVid[id] = rec
  return rec
end

-- The units of a car in the world (units.lua's list): what's on it now.
function M.units(id)
  local v = core_vehicle_manager.getVehicleData(id)
  if not (v and v.config and v.config.partsTree) then return {} end
  local tree, gone = M.truly(id, v.config)
  return units.list(tree, v.config.model or obj(id):getJBeamFilename(), gone)
end

-- Its parts tree and the wheels it hasn't got, without what's only out of sight on it.
function M.truly(id, c)
  local tree, gone = c.partsTree, c.bfish and c.bfish.gone
  if not hid[id] then return tree, gone end
  tree, gone = deepcopy(tree), deepcopy(gone or {})
  for _, e in pairs(hid[id]) do
    if e.wheel then gone[e.wheel] = true else M.change(tree, { [e.path] = '' }) end
  end
  return tree, gone
end

------------------------------------------------------------------------------------------
-- made anew where it stands, read, kept

local function done(id, ok, a)
  local j = jobs[id]
  jobs[id] = nil
  if j and j.file and j.file:sub(1, #M.DIR) == M.DIR and rawget(_G, 'FS') and FS.removeFile then pcall(FS.removeFile, FS, j.file) end     -- (a rebuild's shape: used up)
  if j and j.done then
    local fine, err = pcall(j.done, ok, a)
    if not fine and log then log('E', 'beamngFishing', 'after a ' .. tostring(j.step) .. ': ' .. tostring(err)) end
  end
end

M.tell = tell                                            -- (a word to its bfishShop.lua)
function M.busy(id) return jobs[id] ~= nil end

local function begin(id, j)
  if not obj(id) then if j.done then j.done(false, 'gone') end return false end
  if jobs[id] then if j.done then j.done(false, 'busy') end return false end
  tokens = tokens + 1
  j.token, j.step, j.left, j.t0, j.at = 'r' .. tokens, 'save', M.WAIT_S, os.clockhp(), M.where(obj(id))
  jobs[id] = j
  if j.snip then
    tell(id, string.format('bfishShop.snip(%q,%q,%s)', j.file, j.token, serialize(j.snip)))
    return true
  end
  if j.before then tell(id, string.format('bfishShop.before(%q,%q)', j.file, j.token)) return true end
  tell(id, string.format('bfishShop.save(%q,%q,%s)', j.file, j.token, j.change and j.change.cut and serialize(j.change.cut) or 'nil'))
  return true
end

function M.rebuild(id, change, fn, made)
  local fluids = cx and cx.area and cx.area('fluids')
  return begin(id, { made = made, change = change or {}, done = fn, file = M.DIR .. id .. '.json', fluids = fluids and fluids.snapshot and fluids.snapshot(id) or nil })
end

-- As it was before a blow (bfishShop.keep(ago) put that by when it came): made anew where it stands now, with that shape. fluids: what was in it then. fn(true) or fn(false, why).
function M.back(id, fluids, fn) return begin(id, { change = {}, before = true, done = fn, file = M.DIR .. id .. '.json', fluids = fluids }) end

function M.keepShape(id, file, fn) return begin(id, { change = {}, file = file, only = true, done = fn }) end

-- Off it without making it anew: a unit only goes out of sight. It stays in the car's physics where it hung, weight and all, which a wheel can (nobody
-- lets the car down without it) and a bumper, a wing, a seat. No freeze of 0.7 s, no dent touched; and the very same part goes on again as quickly.
-- Everything else takes it as gone, and the next time the car is made anew it is. (Its triangles stay: setTriangle brings a broken one back, but counts
-- it twice, past what the car was made with.) u: units.lua's; meshes: its own; fn(true, { cut (its own dents and wear), mark }) or fn(false, why).
-- lid: it's a door, a bonnet, a boot lid. Then it has to stop being one: no handle, nothing to run into, held shut unseen (bfishLids.out). That can't be undone, so it has no mark:
-- on again, it takes the car made anew.
local handles
function M.hide(id, u, meshes, fn, lid)
  return begin(id, { change = {}, only = true, snip = { path = u.path, wheel = u.wheel }, file = M.DIR .. id .. '_cut.json', done = function(ok, d)
    local o = obj(id)
    if not (ok and o and d.cut) then fn(false, ok and "Didn't come off: try again" or d) return end
    for _, m in ipairs(meshes) do o:setMeshAlpha(0, m, false) end
    tell(id, string.format('bfishShop.hide(%s,%s,true%s)', u.wheel and 'nil' or string.format('%q', u.path), u.wheel and string.format('%q', u.wheel) or 'nil', lid and ',true' or ''))
    if lid then handles(id, u.path) end
    tokens = tokens + 1
    local mark = not lid and os.time() .. '.' .. tokens or nil
    hid[id] = hid[id] or {}
    hid[id][u.id] = { path = u.path, wheel = u.wheel, meshes = meshes, mark = mark, at = M.where(o), loose = d.cut.loose }
    fn(true, { cut = d.cut, mark = mark })
  end })
end

-- The game's own handles on what's under that path, and elsewhere those that work a latch of it (the lever by the driver's knee): too small to find. (They're made new with the car.)
function M.handlesOf(d, path)
  local function own(x) return type(x) == 'string' and x:sub(1, #path) == path end
  local latch, out = {}, {}
  for _, c in pairs(d.controller or {}) do if type(c) == 'table' and c.name and own(c.partPath) then latch[c.name] = true end end
  for _, t in pairs(d.triggers or {}) do
    local mine = own(t.partPath)
    for _, links in pairs((d.triggerEventLinksDict or {})[t.cid] or {}) do
      for _, l in ipairs(links) do
        local a = (d.inputActions or {})[l.inputAction]
        for _, name in ipairs(require('beamngFishing/trip/lids').latchesIn(a and a.onDown)) do mine = mine or latch[name] == true end
      end
    end
    if mine and t.abid then out[#out + 1] = t.abid end
  end
  table.sort(out)
  return out
end
function handles(id, path)
  local d, o = core_vehicle_manager.getVehicleData(id), obj(id)
  if not (d and d.vdata and o and o.getTrigger) then return end
  for _, k in ipairs(M.handlesOf(d.vdata, path)) do
    local t = o:getTrigger(k)
    if t then t:setBoxSize(vec3(1e-4, 1e-4, 1e-4)) t:setSphereSize(1e-4) t.visibleDistance = 0 end
  end
end

-- What's only out of sight on a car stays so: whoever shows a whole car again (a wreck that comes back into view, its meshes all at once) shows that too, a door you carried off. Once in SEE_S, and when asked (id).
M.SEE_S = 0.4
local seeIn = 0
function M.unseen(id)
  for vid, list in pairs(id and { [id] = hid[id] } or hid) do
    local o = obj(vid)
    for _, e in pairs(o and list or {}) do for _, m in ipairs(e.meshes) do if not o.getMeshAlpha or (o:getMeshAlpha(m) or 1) > 0 then o:setMeshAlpha(0, m, false) end end end
  end
end
-- (BeamNG.Earth's origin moved: where it stood when a part came off can't be compared any more; it goes on the long way)
function M.rebased() for _, list in pairs(hid) do for _, e in pairs(list) do e.at = { x = 1e9, y = 1e9, z = 0 } end end end

-- The part with this mark, back where it came off: true. false: it's another one, or the car has been elsewhere since (and may have been hit).
M.STILL_M = 0.5
function M.show(id, unit, mark)
  local e, o = hid[id] and hid[id][unit], obj(id)
  if not (e and o and mark and e.mark == mark) or jobs[id] then return false end
  if (tonumber(e.loose) or 0) > 0 then return false end  -- (it hung by a thread: bolted on again it's held by all of its bolts, and that takes a car made anew)
  local a = M.where(o)
  if (a.x - e.at.x) ^ 2 + (a.y - e.at.y) ^ 2 + (a.z - e.at.z) ^ 2 > M.STILL_M ^ 2 then return false end
  for _, m in ipairs(e.meshes) do o:setMeshAlpha(1, m, false) end
  local so = rawget(_G, 'gameplay_seatOccupants')       -- (a seat's meshes are also those of who could sit in it: out of sight again)
  if so and so.refreshOccupantMeshes then pcall(so.refreshOccupantMeshes, id) end
  tell(id, string.format('bfishShop.hide(%s,%s,false)', e.wheel and 'nil' or string.format('%q', e.path), e.wheel and string.format('%q', e.wheel) or 'nil'))
  hid[id][unit] = nil
  if not next(hid[id]) then hid[id] = nil end
  return true
end
function M.hidden(id) return hid[id] end

-- What a car is made of, for its record: what differs from its configuration.
local function describe(rec, id, c)
  local base = configOf({ model = rec.model, config = rec.config })
  local tree, gone = M.truly(id, c)
  rec.parts, rec.off = base and M.diff(tree, base.partsTree) or {}, nil
  rec.gone = gone and next(gone) and deepcopy(gone) or nil
  rec.paint = c.paints and deepcopy(c.paints) or rec.paint
  rec.vars = c.vars and next(c.vars) and deepcopy(c.vars) or nil
end

-- A car made anew that hasn't got its shape yet: its record gets what it's made of now and the shape it had, and what was done to it with that
-- (rec.owed): put in the world from it, it's the car it should be.
local function owe(id, j)
  local rec, v = byVid[id], core_vehicle_manager.getVehicleData(id)
  if not rec or j.spawned or rec.owed == j.change then return end
  local s = jsonReadFile(j.file)
  if type(s) ~= 'table' or not s.nodes or not (v and v.config) then return end
  local file = keepIn() .. tostring(rec.id):gsub('[^%w_%-]', '_') .. '.json'
  jsonWriteFile(file, s, false)
  describe(rec, id, v.config)
  rec.shape, rec.at = file, deepcopy(j.at)
  rec.at.shaped = true
  rec.owed = j.change
  if cx and cx.touch then cx.touch() end
end

-- What it's made of into its record at once, without its shape (that takes the car a moment: read).
function M.noted(id)
  local rec, v = byVid[id], core_vehicle_manager.getVehicleData(id)
  if not (rec and v and v.config) or bad[id] or rec.owed then return false end
  describe(rec, id, v.config)
  return true
end

function M.read(id, fn)
  local rec = byVid[id] or M.adopt(id)
  if not rec then if fn then fn(nil) end return false end
  if bad[id] then if fn then fn(rec) end return true end      -- (what stands there isn't it: the record is)
  local file = keepIn() .. tostring(rec.id):gsub('[^%w_%-]', '_') .. '.json'
  return begin(id, { change = {}, file = file, only = true, done = function(ok)
    local o, v = obj(id), core_vehicle_manager.getVehicleData(id)
    if not (ok and o and v) then if fn then fn(nil) end return end
    describe(rec, id, v.config)
    rec.shape, rec.at, rec.owed = file, M.where(o), nil
    rec.at.shaped = true                               -- (its shape says to the millimetre where it stood)
    local fluids = cx and cx.area and cx.area('fluids')
    if fluids and fluids.read then rec.fluids = fluids.read(id) or rec.fluids end
    if fluids and fluids.engine then rec.engine = fluids.engine(id) or rec.engine end
    if fn then fn(rec) end
  end })
end

-- Did the car come out of it with more torn than went in? (A few joints of what hung by a thread don't count.) A car must never be lost to a
-- spanner: then it's made once more, and if that is no better it gets its old parts back, all of it from the same shape on the disk.
M.SLACK, M.SLACK_X = 4, 0.15
function M.tornMore(d) return (tonumber(d.broken) or 0) > (tonumber(d.torn) or 0) + math.max(M.SLACK, M.SLACK_X * (tonumber(d.torn) or 0)) end

-- What is done about it: 'again', 'back' (its old parts), or nil: left as it is. j: { tries, spawned, change }.
function M.remedy(j, d)
  if d.why or not M.tornMore(d) then return nil end
  if (j.tries or 0) < (d.tore and next(d.tore) and M.TRIES or 1) then return 'again' end
  if not j.back and not j.spawned and not j.handed and (j.change.parts or j.change.gone or j.change.mend) then return 'back' end
end

-- What was torn off a car and lies far behind it is no part of it any more (d.lost: slots, d.rolled: wheels). A player's Pessima had its bumper 356 m
-- down the road, his Miramar a piece 376 m away, and both came out of a rebuild set back whole by the game (24 December 2026). f: { tree, gone }.
function M.without(f, d)
  for path in pairs(d.lost or {}) do if M.slot(f.tree, path) then M.change(f.tree, { [path] = '' }) end end
  for w in pairs(d.rolled or {}) do
    f.gone = f.gone or {}
    f.gone[w] = true
  end
  return f
end

local function respawn(id, j, d)
  local o, v = obj(id), core_vehicle_manager.getVehicleData(id)
  j.step, j.was, j.here, j.begun, j.ask, j.age = 'restore', d, true, nil, 0, 0
  j.t1 = os.clockhp()
  local c = j.back and {} or j.change
  local b = v.config.bfish or {}
  local tree, gone = M.truly(id, v.config)
  j.first = j.first or M.without({ tree = deepcopy(tree), gone = deepcopy(gone) }, d)          -- (how it was before)
  hid[id] = nil
  local config = { partsTree = M.change(deepcopy(j.first.tree), c.parts) }
  config.bfish, b.open = b, d.open or b.open           -- (which of its lids stand open: never what they were the last time)
  b.gone = deepcopy(j.first.gone)
  if c.gone then
    b.gone = b.gone or {}
    for w, off in pairs(c.gone) do b.gone[w] = off or nil end
  end
  j.lift = j.change.lift or d.lift or j.lift or 0          -- (one just put in the world on its stands and made once more: still on them)
  o.autoEnterVehicle = 'false'
  core_vehicle_partmgmt.setConfigOfVehicle(o, config, true)
  if j.made then                                         -- (the new one is there: what stood in for the part can go)
    pcall(j.made)
    j.made = nil
  end
  j.t2 = os.clockhp()
end

-- (asked till it says it has begun: the new car's Lua is there after two frames, or, on a full PC, after seconds)
local function restore(id, j)
  local c = j.back and {} or j.change
  local m, left = c.mend, {}
  j.kind = j.kind or obj(id):getJBeamFilename()
  for _, t in ipairs({ leave[j.kind] or {}, j.leave or {} }) do for p in pairs(t) do left[p] = true end end
  tell(id, string.format('bfishShop.restore(%q,%q,{here=%s,tame=%d,lift=%.3f%s%s%s%s})', j.file, j.token, tostring(j.here == true), j.tame or 0, j.lift or 0, j.spawned and ',landed=true' or '', (c.ease and ',ease=true' or '') .. (next(left) and ',leave=' .. serialize(left) or ''),
    m and string.format(',mend={%.3f,%.3f,%.3f,%.3f}', m[1], m[2], m[3], m[4]) or '', c.add and (',add=' .. serialize(c.add)) or ''))
end

-- A car's answer (workshop.lua passes them on): true when it was for this.
function M.says(id, d)
  local j = jobs[id]
  if not j then return false end
  if d.saved and d.saved == j.token then
    if d.none then done(id, false, 'Not possible') return true end
    if j.only then
      if j.snip then
        local s = jsonReadFile(j.file)
        d.cut = s and s.cut
      end
      done(id, true, d)
      return true
    end
    if j.change.cut then
      local s = jsonReadFile(j.file)
      j.cut = s and s.cut
    end
    respawn(id, j, d)
    return true
  elseif d.begun and d.begun == j.token then
    if j.step == 'restore' then j.begun, j.age = true, 0 end
    return true
  elseif d.reset and d.reset == j.token then               -- (set back whole by the game, or by a key, before it had come to rest)
    if j.step == 'restore' then j.shake = 'was set back' end
    return true
  elseif d.restored and d.restored == j.token then
    if j.step ~= 'restore' then return true end
    local what = M.remedy(j, d)
    if what then
      j.tries, j.back = (j.tries or 0) + 1, what == 'back'
      if what == 'again' then
        j.leave = j.leave or {}
        for p in pairs(d.tore or {}) do j.leave[p] = true end
      end
      if log then
        log('W', 'beamngFishing', string.format('a car came out of a rebuild with %d joints torn, %d before (worst %s, %.2f m off): %s', d.broken or -1, d.torn or -1,
          tostring(d.worst), d.off or -1, what == 'again' and 'made once more' or 'its old parts back'))
      end
      respawn(id, j, j.was or {})
      return true
    end
    if j.t1 then d.ms = { save = (j.t1 - j.t0) * 1000, spawn = (j.t2 - j.t1) * 1000, all = (os.clockhp() - j.t0) * 1000 } end
    d.cut = j.cut
    -- (it was a whole car, and it was the leaving out that did it: the next of its kind doesn't tear first)
    if j.tries and j.leave and not j.back and (tonumber(d.torn) or 0) < 10 and j.kind then
      leave[j.kind] = leave[j.kind] or {}
      for p in pairs(j.leave) do leave[j.kind][p] = true end
    end
    local fluids = cx and cx.area and cx.area('fluids')
    if j.fluids and fluids and fluids.apply then fluids.apply(id, j.fluids) end
    if j.back then done(id, false, j.change.add and 'Too bent to fit: straighten it or find another' or "Can't be taken off without damaging the car") return true end
    done(id, d.why == nil, d)
    if cx and not j.spawned then cx.emit('carRebuilt', id, byVid[id], j.change) end
    return true
  end
  return false
end

-- What came off is his in any case, and what he put on is on: said before the car has answered. Its record knows by now what is still owed to it.
local function hand(id, j)
  local fn = j.done
  owe(id, j)
  j.done, j.handed = nil, true
  if fn then
    local fine, err = pcall(fn, true, { cut = j.cut, late = true })
    if not fine and log then log('E', 'beamngFishing', 'after a late ' .. tostring(j.step) .. ': ' .. tostring(err)) end
  end
end

-- It came to nothing (it never answered, or flew apart): made once more, its shape a little tamer each time (bfishShop.lua's FAR). In the end it's left
-- as it is, and gets its shape when it's put in the world the next time.
local function anew(id, j, why)
  j.shakes, j.shake = (j.shakes or 0) + 1, nil
  local last = j.shakes > M.SHAKES
  if log then log('W', 'beamngFishing', string.format('a car made anew %s, %s: %s', why, tostring(j.file), last and 'its shape stays owed' or 'once more')) end
  if last then
    hand(id, j)
    bad[id] = true
    done(id, true, {})
    return
  end
  j.tame = j.shakes
  respawn(id, j, j.was or {})
end

function M.update(dt)
  seeIn = seeIn - dt
  if seeIn <= 0 and next(hid) then
    seeIn = M.SEE_S
    M.unseen()
  end
  for id, j in pairs(jobs) do
    j.left = j.left - dt
    if not obj(id) then done(id, false, 'Not there any more')
    elseif j.step == 'dress' then
      if j.left <= 0 then
        local r = byVid[id] or {}
        tell(id, string.format('bfishShop.dress(%.1f,%.3f)', r.km or 0, r.looks or 1))
        jobs[id] = nil
      end
    elseif j.step == 'save' then
      if j.left <= 0 then                                  -- (nothing has been done to it yet)
        if log then log('W', 'beamngFishing', 'a car did not write its shape down') end
        done(id, false, 'Not possible right now: try again')
      end
    elseif j.shake then anew(id, j, j.shake)
    elseif (j.wait or 0) > 0 then j.wait = j.wait - dt
    else
      j.age, j.ask = (j.age or 0) + dt, (j.ask or 0) - dt
      if not j.begun then
        if j.age < M.EAGER_S or j.ask <= 0 then
          restore(id, j)
          j.ask = M.ASK_S
        end
        if j.age > M.LATE_S and not j.told and not j.spawned then
          j.told = true
          if M.say then M.say('Please wait...') end
        end
      end
      if j.age > M.HAND_S and j.done and not j.only then hand(id, j) end
      if j.age > (j.begun and M.WAIT_S or M.AGAIN_S) then anew(id, j, j.begun and 'began and never ended' or 'gave no answer') end
    end
  end
end

-- The game calls a car unstable (its physics ran away) and would set it back whole where it stands: not one we're just making. (workshop.lua)
function M.unstable(id, ret)
  local j = jobs[id]
  if not j or j.step ~= 'restore' then return end
  if type(ret) == 'table' then ret.instabilityHandled = true end
  j.shake = 'flew apart'
end

-- Everything of a trip out of the world.
function M.clear()
  for _, rec in pairs(byVid) do M.remove(rec) end
  byVid, jobs = {}, {}
end

return M
