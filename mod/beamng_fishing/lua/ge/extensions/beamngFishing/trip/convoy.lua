-- The road's cars on a server (docs/trip/together.md, "What travels, and how"). BeamMP carries a car somebody drives; this says which of ours it may know of, and tells the others what BeamMP
-- would tell them only by making the car anew in their game: a freeze for each bolt.
--   * A wreck, a car for sale: each game has its own, BeamMP never hears of it. Yours is BeamMP's, by itself, from the moment it's yours (a wreck you drove off in too).
--   * What comes off yours is only hidden on the others' copy (as cars.hide does it): one short message, no car made anew. It's told as what's gone from the car BeamMP made there.
--   * Something on it that their copy never had (another engine) takes BeamMP's own way, a car made anew over there; once for all that you put on within EDIT_S.
--   * Its dents go as it comes to rest (lua/vehicle/extensions/bfishLook.lua: 1 to 4 kB), and are put on the copy when that stands too.
--   * What sleeps while the road is on (the car you came with) isn't there for the others either.
-- session.lua is the door to BeamMP (M.net) and passes on what comes (hear). Pure: compare, read, shape. Tested in tests/test_convoy.lua.
local cars = require('beamngFishing/trip/cars')
local parts = require('beamngFishing/trip/parts')
local units = require('beamngFishing/trip/units')
local trunk = require('beamngFishing/trunk')
local M = {}

M.LOOK_S = 0.5              -- s between two looks at the cars, yours and the others'
M.EDIT_S = 4                -- s after the last new part their copy of your car is made anew
M.ANSWER_S = 15             -- s the server gets to say no to a car (it lets a player have only so many)
M.ASLEEP_S = 3              -- s a car of yours that isn't the road's sleeps before the others don't see it any more
M.MAX = 200                 -- parts gone that are believed of one car
M.STILL_MS, M.MOVED_MS = 0.4, 2   -- m/s: slower, it stands and tells its dents; faster than the second since, it may have new ones
M.AGAIN_S = 15              -- s between two looks at the dents of one that stands (somebody works on it, or it was given them after it was made)
M.NEW_MM = 12               -- mm a node must be elsewhere than was told, or it's the same dent
M.STOOD_S = 2               -- s a copy stands there before dents are put on it

M.net = nil                 -- session.lua's: { send(text), no(id) -> '0-1', obj(no), tell(id), forget(id), edit(id), own() -> { ids }, sit(id), say(text) }
local mine = {}             -- vehicle id -> { rec, base = { flat, gone }, at (when it was told), seen, sent, edit (s left), ask (its dents are to be asked for), shape (what it said), shapeSent }
local theirs = {}           -- a car's number -> { off, wheels, vid, data, hidden = { mesh = true }, shape (its dents, JSON), worn (they're on it), stood (s) }
local alone = setmetatable({}, { __mode = 'k' })       -- records of cars the server wouldn't have: only you see them
local limit = nil           -- so many cars of yours the server takes, once it has said no to one more
local asleep = {}           -- vehicle id -> s it has slept; true: taken from the server
local now, lookIn = 0, 0

local function obj(id) return id and be:getObjectByID(id) end
local function data(id) return core_vehicle_manager.getVehicleData(id) end

------------------------------------------------------------------------------------------
-- the rules (pure)

-- What of a car the others' copy still has and yours hasn't: the slots (the topmost of each branch, sorted) and wheels; and whether yours has something theirs hasn't.
-- base: the car as BeamMP last made it for them, is: as it is, both { flat = cars.flat(tree), gone = { FL = true } }.
function M.compare(base, is)
  local off, wheels, new = {}, {}, false
  local paths = {}
  for p, part in pairs(base.flat) do if part ~= '' and (is.flat[p] or '') == '' then paths[#paths + 1] = p end end
  table.sort(paths)
  for _, p in ipairs(paths) do
    local last = off[#off]
    if not (last and p:sub(1, #last) == last) then off[#off + 1] = p end
  end
  for p, part in pairs(is.flat) do if part ~= '' and base.flat[p] ~= part then new = true end end
  for w, gone in pairs(is.gone or {}) do if gone and not (base.gone or {})[w] then wheels[#wheels + 1] = w end end
  for w, gone in pairs(base.gone or {}) do if gone and not (is.gone or {})[w] then new = true end end
  table.sort(wheels)
  return off, wheels, new
end

-- Dents that came in, checked (bfishLook.lua's { n, t }), or nil.
function M.shape(s)
  if type(s) ~= 'table' then return nil end
  local function name(k) return type(k) == 'string' and #k <= 80 and k:match('^[%w_%-%.#|]+$') ~= nil end
  local out, count = { n = {}, t = {} }, 0
  for k, d in pairs(type(s.n) == 'table' and s.n or {}) do
    local fine = name(k) and type(d) == 'table' and count < 1000
    for i = 1, 3 do fine = fine and type(d[i]) == 'number' and math.abs(d[i]) <= 1500 end
    if fine then out.n[k], count = { d[1], d[2], d[3] }, count + 1 end
  end
  for _, k in ipairs(type(s.t) == 'table' and s.t or {}) do if name(k) and #out.t < 1500 then out.t[#out.t + 1] = k end end
  return out
end

-- Is a car bent otherwise than was told? a, b: bfishLook.lua's.
function M.differs(a, b)
  if #a.t ~= #b.t then return true end
  local none = { 0, 0, 0 }
  for _, two in ipairs({ { a, b }, { b, a } }) do
    for k, d in pairs(two[1].n) do
      local e = two[2].n[k] or none
      for i = 1, 3 do if math.abs(d[i] - e[i]) > M.NEW_MM + (two[2].n[k] and 0 or 10) then return true end end      -- (under 10 mm a node isn't told at all)
    end
  end
  return false
end

-- What came in, checked: the car's number; its slots and wheels that are gone, or nil, nil and its dents; or nothing.
function M.read(text)
  local no, json = tostring(text):match('^(%d+%-%d+)|(.*)$')
  if not no then return nil end
  local ok, t = pcall(jsonDecode, json)
  if not ok or type(t) ~= 'table' then return nil end
  if t.s then return no, nil, nil, M.shape(t.s) end
  local off, wheels = {}, {}
  for _, p in ipairs(type(t.o) == 'table' and t.o or {}) do
    if #off < M.MAX and type(p) == 'string' and #p < 400 and p:match('^/[%w_%-%./]+/$') then off[#off + 1] = p end
  end
  for _, w in ipairs(type(t.w) == 'table' and t.w or {}) do if type(w) == 'string' and w:match('^[FR][LR]$') then wheels[#wheels + 1] = w end end
  return no, off, wheels
end

------------------------------------------------------------------------------------------
-- yours

local function public(rec) return rec ~= nil and rec.owner ~= 'world' and rec.owner ~= 'sale' and not alone[rec] end

-- Has the server room for one more of yours?
local function room()
  local n = 0
  for id, m in pairs(mine) do if obj(id) and m.rec.vid == id then n = n + 1 end end
  return limit == nil or n < limit
end

-- Is this one BeamMP must not hear of? (Asked in the middle of its making too, when it has no record yet but the one it's made from.)
function M.private(id)
  local rec = cars.making or cars.of(id)
  if public(rec) and not mine[id] and not room() then alone[rec] = true end
  return rec ~= nil and not public(rec)
end

local function raw(id)
  local v = data(id)
  if not (v and v.config and v.config.partsTree) then return nil end
  return { flat = cars.flat(v.config.partsTree), gone = deepcopy(v.config.bfish and v.config.bfish.gone or {}) }
end

local function youIn(id)
  local you = getPlayerVehicle and getPlayerVehicle(0)
  return you ~= nil and you:getId() == id
end

-- BeamMP has just told the others of this car (or of another set of parts on it): what they have from now on.
function M.told(id)
  local rec = cars.making or cars.of(id)
  if not public(rec) then return end
  mine[id] = { rec = rec, base = raw(id), at = now, ask = true, sat = youIn(id) }
end

-- A car of yours was made anew (or set back while that's going on): BeamMP isn't to pass it on, we do. True: it's one of those.
function M.quiet(id)
  if not (mine[id] and mine[id].base) then return false end
  mine[id].seen, mine[id].ask = nil, true
  return true
end
function M.settling(id) return mine[id] ~= nil and cars.busy(id) end

local function look(id, m)
  local v = data(id)
  if not (v and v.config and v.config.partsTree) then return end
  local seen = tostring(v.config)
  local hid = {}
  for u in pairs(cars.hidden(id) or {}) do hid[#hid + 1] = u end
  table.sort(hid)
  seen = seen .. table.concat(hid, ' ')
  if seen ~= m.seen then
    m.base = m.base or raw(id)
    m.seen = seen
    local tree, gone = cars.truly(id, v.config)
    local new
    m.off, m.wheels, new = M.compare(m.base, { flat = cars.flat(tree), gone = gone or {} })
    m.edit = new and M.EDIT_S or nil
  end
  local no = M.net.no(id)
  if not no then return end
  if m.edit then
    m.edit = m.edit - M.LOOK_S
    if m.edit <= 0 and not cars.busy(id) then
      -- (BeamMP lays the new configuration over the old one: 'no wheel is missing' has to be said)
      v.config.bfish = v.config.bfish or {}
      v.config.bfish.gone = v.config.bfish.gone or {}
      m.base, m.edit, m.seen = raw(id), nil, nil
      m.shapeSent = nil
      M.net.edit(id)
      return
    end
  end
  local word = no .. ' ' .. table.concat(m.off, ' ') .. ' ' .. table.concat(m.wheels, ' ')
  if word ~= m.sent and (m.sent or #m.off + #m.wheels > 0) then
    m.sent = word
    M.net.send(no .. '|' .. jsonEncode({ o = m.off, w = m.wheels }))
  end
  local v = obj(id):getVelocity():length()
  if v > M.MOVED_MS then m.ask = true end
  if (m.ask or now - (m.asked or 0) > M.AGAIN_S) and v < M.STILL_MS and not cars.busy(id) then
    m.ask, m.asked = nil, now
    obj(id):queueLuaCommand("if not bfishLook then extensions.load('bfishLook') end if bfishLook then bfishLook.tell() end")
  end
  if m.shape and M.differs(m.shape, m.shapeSent or { n = {}, t = {} }) then
    m.shapeSent = m.shape
    M.net.send(no .. '|{"s":' .. jsonEncode(m.shape) .. '}')
  end
end

-- Its dents, from the car itself (bfishLook.lua).
function M.says(id, json)
  local ok, s = pcall(jsonDecode, json)
  if mine[id] and ok then mine[id].shape = M.shape(s) end
end

local function lookAtMine()
  for id, m in pairs(mine) do
    if not obj(id) then
      mine[id] = nil
      -- (the server allows only so many, and its BeamMP takes the one too many out of your game: it's still yours, so it's put back, and only you see it)
      if m.rec.vid == id and now - m.at < M.ANSWER_S then
        alone[m.rec], limit = true, 0
        for k, x in pairs(mine) do if obj(k) and x.rec.vid == k then limit = limit + 1 end end
        if log then log('W', 'beamngFishing', 'the server takes no more cars of yours: ' .. tostring(m.rec.name) .. ' is seen by you alone') end
        M.net.say("Too many cars for this server: others can't see this one")
        cars.remove(m.rec)
        local new = cars.spawn(m.rec)
        if new and m.sat then M.net.sit(new) end
      end
    elseif public(m.rec) then
      m.sat = youIn(id)
      look(id, m)
    end
  end
  for id, rec in pairs(cars.all()) do
    if alone[rec] and room() then alone[rec] = nil end   -- (one was put away: the others see this one now)
    if public(rec) and not mine[id] and obj(id) and not trunk.friends(id) then M.net.tell(id) end      -- (a wreck that's yours now)
  end
  -- (what you came with and what sleeps while you're on the road)
  for _, id in ipairs(M.net.own()) do
    local o = obj(id)
    if o and not cars.of(id) and o.getActive and not o:getActive() then
      asleep[id] = (asleep[id] or 0) + M.LOOK_S
      if asleep[id] >= M.ASLEEP_S then asleep[id] = true M.net.forget(id) end
    elseif asleep[id] ~= true then asleep[id] = nil end
  end
  for id, s in pairs(asleep) do
    local o = obj(id)
    if not o then asleep[id] = nil
    elseif s == true and o:getActive() then asleep[id] = nil M.net.tell(id) end
  end
end

------------------------------------------------------------------------------------------
-- the others'

function M.hear(text)
  local no, off, wheels, shape = M.read(text)
  if not no then return end
  local t = theirs[no] or { off = {}, wheels = {} }
  theirs[no] = t
  if off then t.off, t.wheels, t.stale = off, wheels, true end
  if shape then t.shape, t.worn = jsonEncode(shape), nil end
end
-- (BeamMP has set a copy back whole)
function M.reset(id) for _, t in pairs(theirs) do if t.vid == id then t.worn, t.stood = nil, 0 end end end

-- The meshes of what's gone from a car: its flexbodies and what turns or moves (needles, a wheel's), by the slots they came from.
function M.meshes(v, off, wheels)
  local out = {}
  for _, list in ipairs({ v.vdata.flexbodies or {}, v.vdata.props or {} }) do
    for _, f in pairs(list) do
      if type(f) == 'table' and f.mesh and f.partPath then
        for _, p in ipairs(off) do if f.partPath:sub(1, #p) == p then out[f.mesh] = true end end
      end
    end
  end
  if #wheels > 0 then
    local l = units.list(v.config.partsTree, v.config.model, v.config.bfish and v.config.bfish.gone)
    for _, w in ipairs(wheels) do
      local u = l['wheel_' .. w]
      local m = u and parts.measure(v.vdata, u)
      for _, mesh in ipairs(m and m.meshes or {}) do out[mesh] = true end
    end
  end
  return out
end

local function lookAtTheirs()
  for no, t in pairs(theirs) do
    local o = M.net.obj(no)
    local v = o and data(o:getId())
    if v and v.vdata and v.config and v.config.partsTree then
      if t.vid ~= o:getId() or t.data ~= v.vdata then t.vid, t.data, t.hidden, t.stale, t.worn, t.stood = o:getId(), v.vdata, {}, true, nil, 0 end       -- (made anew: whole again)
      if t.stale then
        t.stale = nil
        local want = M.meshes(v, t.off, t.wheels)
        for mesh in pairs(t.hidden) do if not want[mesh] then o:setMeshAlpha(1, mesh, false) end end
        t.hidden = want
      end
      for mesh in pairs(t.hidden) do if not o.getMeshAlpha or (o:getMeshAlpha(mesh) or 1) > 0 then o:setMeshAlpha(0, mesh, false) end end
      t.stood = o:getVelocity():length() < M.STILL_MS and (t.stood or 0) + M.LOOK_S or 0
      if t.shape and not t.worn and t.stood >= M.STOOD_S then
        t.worn = true
        o:queueLuaCommand(string.format("if not bfishLook then extensions.load('bfishLook') end if bfishLook then bfishLook.take(%q) end", t.shape))
      end
    end
  end
end

-- Somebody new is there: they hear of yours as they are.
function M.joined() for _, m in pairs(mine) do m.sent, m.shapeSent = nil, nil end end
function M.left(pid) for no in pairs(theirs) do if no:match('^(%d+)') == tostring(pid) then theirs[no] = nil end end end

function M.update(dt)
  now, lookIn = now + dt, lookIn - dt
  if lookIn > 0 or not M.net then return end
  lookIn = M.LOOK_S
  lookAtMine()
  lookAtTheirs()
end

function M.forget()
  mine, theirs, asleep, now, lookIn, limit = {}, {}, {}, 0, 0, nil
  for rec in pairs(alone) do alone[rec] = nil end
end

M._state = function() return mine, theirs, asleep end
return M
