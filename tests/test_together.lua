-- Two anglers on a server, end to end: two copies of core.lua, each with a world, a save and a screen of its own, joined through
-- the real plugin (server/RodTrip/main.lua); BeamMP's part is stood in for. A fish and gear from hand to hand, what lies about
-- picked up, a cooler, a fire and a chair shared, and nothing lost or doubled whatever goes wrong on the way.
local stubs = require('stubs')
local h = require('helpers')
local json = require('json')
jsonEncode, jsonDecode = json.encode, json.decode
local T = {}

stubs.groundAt = function() return 0 end
getmetatable(vec3()).__div = getmetatable(vec3()).__div or function(a, b) return vec3(a.x / b, a.y / b, a.z / b) end
local now = 100
os.clockhp = function() return now end

local me                      -- whose game runs now
local SIZES = { bfish_fire = vec3(0.6, 0.6, 0.355), bfish_chair = vec3(0.64, 0.67, 0.9), bfish_cooler = vec3(0.6, 0.4, 0.3) }
local nextVid = 5000
local function vlist()
  local l = {}
  for _, o in pairs(me.vehicles) do l[#l + 1] = o end
  table.sort(l, function(a, b) return a.id < b.id end)
  return l
end
local function makeVehicle(model, part, pos)
  nextVid = nextVid + 1
  local o = { id = nextVid, model = model, part = part, pos = vec3(pos), size = SIZES[part] or vec3(0.2, 0.2, 0.2), world = me.vehicles }
  function o:getId() return self.id end
  function o:getPosition() return vec3(self.pos) end
  function o:getVelocity() return vec3(0, 0, 0) end
  function o:getJBeamFilename() return self.model end
  function o:getNodeCount() return 8 end
  function o:getNodePosition(i)
    local x, y, z = math.floor(i / 4) % 2, math.floor(i / 2) % 2, i % 2
    return vec3((x - 0.5) * self.size.x, (y - 0.5) * self.size.y, (z - 0.5) * self.size.z)
  end
  function o:queueLuaCommand(s)
    local x, y, z = s:match('%.hold%(([-%d.]+),([-%d.]+),([-%d.]+)')
    if x then self.pos = vec3(tonumber(x), tonumber(y), tonumber(z)) end
  end
  function o:getRefNodeId() return 0 end
  function o:setClusterPosRelRot(_, x, y, z) self.pos = vec3(x, y, z) end
  function o:applyClusterVelocityScaleAdd() end
  function o:delete() self.world[self.id] = nil end
  return o
end
be.getObjectByID = function(_, id) return me.vehicles[id] end
be.getObjectCount = function() return #vlist() end
be.getObject = function(_, i) return vlist()[i + 1] end
be.enterVehicle = function() end
core_vehicles = { spawnNewVehicle = function(model, opts)
  if me.noRoom then return nil end
  local o = makeVehicle(model, opts.config.parts.bfish_item_body, opts.pos)
  me.vehicles[o.id] = o
  return o
end }
local stubCreate = createObject
function createObject(class)
  local o = stubCreate(class)
  function o:setPosition(p) self.pos = vec3(p) end
  function o:postApply() end
  return o
end
core_camera.getForward = function() return vec3(me.fwd) end
jsonReadFile = function(path) return me.files[path] end
jsonWriteFile = function(path, data) me.files[path] = data return true end
guihooks = { trigger = function(name, data) me.ui[name] = data end }

------------------------------------------------------------------------------------------
-- the server and the two of them

local players, handlers, lost, twice = {}, {}, nil, false     -- (twice: every word from hand to hand comes two times)
MP = { CreateTimer = function() return { GetCurrent = function() return now end } end, RegisterEvent = function(e, fn) handlers[e] = fn end,
  GetPlayerName = function(id) return players[id].name end,
  TriggerClientEvent = function(id, name, text)
    if not (lost and lost(id, name, text)) then
      for _ = 1, twice and name == 'rtHand' and 2 or 1 do table.insert(players[id].inbox, { name, text }) end
    end
    return true
  end,
  TriggerClientEventJson = function(id, name, t) return MP.TriggerClientEvent(id, name, json.encode(t)) end }
Util = { JsonEncode = json.encode, JsonDecode = json.decode }
do local p = print print = function() end assert(loadfile(ROOT .. '/server/RodTrip/main.lua'))() print = p end
MPCoreNetwork = { isMPSession = function() return me.on end }
function TriggerServerEvent(name, text) if handlers[name] then _G[handlers[name]](me.id, text) end end      -- (no road.lua here)
function AddEventHandler(name, fn) me.handlers[name] = fn end
function RemoveEventHandler(name) me.handlers[name] = nil end

local function ours(k) return type(k) == 'string' and k:match('^beamngFishing/') end
local function as(p, fn)
  local was = me
  if me then for k in pairs(package.loaded) do if ours(k) then me.loaded[k] = package.loaded[k] package.loaded[k] = nil end end end
  me = p
  for k, v in pairs(p.loaded) do package.loaded[k] = v end
  stubs.player.pos = p.pos
  local a, b = fn(p)
  p.pos = stubs.player.pos
  if was and was ~= p then
    for k in pairs(package.loaded) do if ours(k) then p.loaded[k] = package.loaded[k] package.loaded[k] = nil end end
    me = was
    for k, v in pairs(was.loaded) do package.loaded[k] = v end
    stubs.player.pos = was.pos
  end
  return a, b
end
local function player(id, name, x)
  local p = { id = id, name = name, pos = vec3(x, 0, 0), fwd = vec3(0, 1, 0), vehicles = {}, files = {}, ui = {}, handlers = {}, loaded = {}, inbox = {}, on = false }
  players[id] = p
  as(p, function() p.core = require('beamngFishing/core') p.core.onExtensionLoaded() end)
  return p
end
local ann, bo = player(0, 'Ann', 0), player(1, 'Bo', 2)
local function run(s)
  for _ = 1, math.floor(s * 30 + 0.5) do
    now = now + 1 / 30
    for _, p in ipairs({ ann, bo }) do
      as(p, function()
        local mail = p.inbox
        p.inbox = {}
        for _, m in ipairs(mail) do if p.handlers[m[1]] then p.handlers[m[1]](m[2]) end end
        p.core.onUpdate(1 / 30, 1 / 30)
        p.core.onPreRender(1 / 30)
      end)
    end
  end
end

local function prof(p) return p.core._profile() end
local function hud(p) return p.ui.BeamNGFishingHud end
local function things(p, kind)
  local l = {}
  for id, it in pairs(p.core._items.all()) do if not kind or it.kind == kind then l[#l + 1] = id end end
  return l
end
local function packed(p)                                -- (fish in the backpack)
  local n = 0
  for _, e in ipairs(prof(p).pack) do if e.t.kind == 'fish' then n = n + 1 end end
  return n
end
local function carried(p) local id = p.core._items.carried() return id and p.core._items.get(id), id end
-- the eyes on a point, or on the other angler's chest
local function look(p, at)
  p.fwd = (at - (p.pos + vec3(0, 0, 1.6))):normalized()
  run(0.6)
end
local function lookAt(p, q) look(p, q.pos + vec3(0, 0, 0.5)) end
local function key(p, k)
  for _, e in ipairs(hud(p).itemKeys or {}) do if e.key == k then return e.text end end
end
local species, freshness = require('beamngFishing/species'), require('beamngFishing/freshness')
local function catch(id, kg)
  local s = species.byId[id]
  return freshness.start({ id = id, name = s.name, kg = kg, gold = false, junk = s.junk == true, trophy = false, value = species.value(s, kg, false), tier = species.tier(s),
    len = species.lengthOf(s, kg) })
end
local function spawn(p, kind, data, at) return as(p, function() return p.core._items.spawn(kind, data, at, vec3(0, 1, 0)) end) end
local function hold(p, id) as(p, function() p.core._items.pickUp(id, p.fwd) end) run(0.1) end
local function press(p, what, ...) local a = { ... } as(p, function() p.core[what](unpack(a)) end) end
local function gearItem(p, kind, id, count)
  return as(p, function()
    local rec = require('beamngFishing/profile').record(prof(p), kind, id, count)
    return p.core._items.spawn(p.core._items.kindOf(rec), rec, p.pos + vec3(0, 1, 0.4), vec3(0, 1, 0)), rec
  end)
end
local function put(p, x, y) p.pos = vec3(x, y or 0, 0) end

-- both of them on it afresh, nothing about, 2 m apart
local function begin()
  lost, twice = nil, false
  for _, p in ipairs({ ann, bo }) do
    as(p, function()
      if p.on then p.on = false p.core.onUpdate(1 / 30, 1 / 30) rtLeft(p.id) end
      if p.core.state().phase ~= 'off' then p.core.toggleRod() end
      for _, id in ipairs(things(p)) do p.core._items.remove(id) end
      p.core.setOption('share', 'fish and camp')
      local pr, fresh = prof(p), require('beamngFishing/profile').new()
      for k in pairs(pr) do pr[k] = nil end
      for k, v in pairs(fresh) do pr[k] = v end
      p.core.state().banner = nil
      p.inbox, p.on, p.fwd, p.noRoom = {}, true, vec3(0, 1, 0), nil
    end)
  end
  put(ann, 0) put(bo, 2)
  run(1.5)
  h.eq(ann.core.session.status, 'together') h.eq(bo.core.session.status, 'together')
end
local function fine()
  for _, p in ipairs({ ann, bo }) do
    h.eq(p.core.state().drawErrors, nil, p.name .. "'s draw errors")
    local out, wants, lent = p.core.sharing._state()
    h.eq(next(out), nil, p.name .. ' waits for nothing') h.eq(next(wants), nil, p.name .. ' asks for nothing')
    for _, o in ipairs(things(p)) do h.eq(p.core._items.get(o).promised, nil) end
    local files = p.files['/temp/beamngFishing/session.json']
    h.eq(files.count.errors, 0, tostring(files.count.last))
  end
  h.eq(stubs.degenerate, 0)
end

------------------------------------------------------------------------------------------

function T.aFishFromHandToHand()
  begin()
  hold(ann, spawn(ann, 'fish', catch('perch', 0.62), vec3(0, 1, 1.2)))
  lookAt(ann, bo)
  h.eq(key(ann, 'E'), 'Give to Bo') h.eq(key(ann, 'LMB'), 'Put down')
  press(ann, 'take')
  assert(carried(ann), 'hers until he has it')
  press(ann, 'pocket')
  assert(carried(ann), 'and not into her backpack meanwhile')
  run(0.5)
  h.eq(#things(ann), 0) h.eq(packed(ann), 0)
  local it = carried(bo)
  assert(it, 'in his hands') h.eq(it.data.id, 'perch') h.near(it.data.kg, 0.62, 1e-3) h.eq(it.data.by, 'Ann') assert(it.data.alive > 100)
  h.eq(bo.core.state().banner, 'Ann gave you: European perch') h.eq(ann.core.state().banner, 'Bo has your European perch')
  h.eq(hud(bo).target.detail, "620 g · Ann's catch")
  h.eq(#prof(bo).recent, 0, 'no catch of his in the journal')
  -- the press that lets it go, as with a thing taken out by its number; then back again
  lookAt(bo, ann)
  press(bo, 'take')
  run(0.5)
  h.eq(#things(bo), 0) h.eq(carried(ann).data.by, nil, 'her own catch again')
  fine()
end

function T.nobodyThere()
  begin()
  hold(ann, spawn(ann, 'fish', catch('perch', 0.62), vec3(0, 1, 1.2)))
  look(ann, vec3(0, 5, 1))
  h.eq(key(ann, 'E'), nil) h.eq(key(ann, 'Z'), 'Put away')
  put(bo, 5) run(1.5)
  lookAt(ann, bo)
  h.eq(key(ann, 'E'), nil, 'too far to reach it out')
  fine()
end

function T.hisHandsAreFull()
  begin()
  press(bo, 'toggleRod')
  hold(ann, spawn(ann, 'fish', catch('pike', 3), vec3(0, 1, 1.2)))
  lookAt(ann, bo)
  press(ann, 'take') run(0.5)
  h.eq(#things(ann), 0) h.eq(#things(bo), 1) h.eq(carried(bo), nil, 'at his feet: his rod stays in his hands') h.eq(bo.core.state().phase, 'ready')
  h.eq(bo.core.state().banner, 'Ann put down for you: northern pike')
  local at = bo.vehicles[things(bo)[1]].pos
  assert(at.x < 2 and at.x > 0.8, 'on her side of him: ' .. at.x)
  fine()
end

function T.aRodWithItsReel()
  begin()
  prof(ann).rods.cat = nil
  local id, rec = gearItem(ann, 'rod', 'cat')
  rec.reel = 'brass'
  hold(ann, id) lookAt(ann, bo) press(ann, 'take') run(0.5)
  h.eq(#things(ann), 0) h.eq(#prof(ann).dropped, 0, 'not hers any more, not when she comes back either')
  local it = carried(bo)
  h.eq(it.kind, 'rod') h.eq(it.data.reel, 'brass')
  lookAt(bo, ann) press(bo, 'take') run(0.5)
  h.eq(prof(bo).rods.cat, nil, 'E on her: she is looked at, he holds it: given back') h.eq(#things(bo) + #things(ann), 1)
  fine()
end

function T.aRodIntoTheBag()
  begin()
  local id, rec = gearItem(ann, 'rod', 'cat')
  rec.reel = 'brass'
  hold(ann, id) lookAt(ann, bo) press(ann, 'take') run(0.5)
  look(bo, vec3(2, 9, 1.4))
  press(bo, 'putAway') run(0.2)
  h.eq(prof(bo).rods.cat, true) h.eq(prof(bo).mounted.cat, 'brass') h.eq(#things(bo), 0) h.eq(#prof(bo).dropped, 0)
  -- a second one: he has it already
  hold(ann, (gearItem(ann, 'rod', 'cat'))) lookAt(ann, bo) press(ann, 'take') run(0.5)
  h.eq(ann.core.state().banner, 'Bo has one already') h.eq(carried(ann).data.id, 'cat') h.eq(#prof(ann).dropped, 1)
  fine()
end

function T.baitWoodAndTheRest()
  begin()
  for _, c in ipairs({ { 'bait', 'worm', 7 }, { 'reel', 'ox' }, { 'camp', 'chair' }, { 'camp', 'wood' }, { 'ice', 'ice', 1 } }) do
    hold(ann, (gearItem(ann, unpack(c)))) lookAt(ann, bo) press(ann, 'take') run(0.5)
    local it = carried(bo)
    assert(it, c[1] .. ' ' .. c[2]) h.eq(it.data.id, c[2]) h.eq(it.data.count, c[3])
    h.eq(#things(ann), 0) h.eq(#prof(ann).dropped, 0) h.eq(#prof(bo).dropped, 1)
    look(bo, vec3(2, 9, 1.4)) press(bo, 'pocket') run(0.2)
    h.eq(#prof(bo).dropped, 0, 'in his bag')
  end
  h.eq(prof(bo).baits.worm, 17) h.eq(prof(bo).reels.ox, 1) h.eq(prof(bo).camp.chair, 1) h.eq(prof(bo).camp.wood, 1) h.eq(prof(bo).ice, 1)
  -- not a cooler
  hold(ann, spawn(ann, 'cooler', {}, vec3(0, 1, 1))) lookAt(ann, bo)
  h.eq(key(ann, 'E'), nil)
  fine()
end

function T.aFishOnTheBank()
  begin()
  local id = spawn(ann, 'fish', catch('carp', 6), vec3(1.2, 1, 0.3))
  run(0.6)
  look(bo, vec3(1.2, 1, 0.3))
  h.eq(hud(bo).target.name, "Ann's common carp") h.eq(hud(bo).target.detail, '6.00 kg') h.eq(hud(bo).target.grade, 'Alive') h.eq(key(bo, 'LMB'), 'Take')
  press(bo, 'grabDown') run(0.5)
  h.eq(#things(ann), 0) h.eq(carried(bo).data.id, 'carp') h.eq(ann.core.state().banner, 'Bo took your common carp')
  press(bo, 'grabUp') run(0.3)
  h.eq(carried(bo).data.id, 'carp', 'the button up: his still')
  press(bo, 'grabDown') press(bo, 'grabUp') run(0.3)
  h.eq(carried(bo), nil) h.eq(#things(bo), 1)
  look(ann, bo.vehicles[things(bo)[1]].pos)
  h.eq(hud(ann).target.name, "Bo's common carp")
  assert(id)
  fine()
end

-- Cars (BeamMP's part stood in for): hers is '0-0' with the server, another number in each of the two games; his is '1-0'.
local function cars()
  local list = {}
  for _, p in ipairs({ ann, bo }) do
    p.cars, p.chairs, p.mySeat = {}, {}, nil
    for i, no in ipairs({ '0-0', '1-0' }) do
      as(p, function()
        local o = makeVehicle('pickup', nil, vec3(i * 4, -4, 0))
        o.dir = vec3(0, 1, 0)
        function o:getDirectionVector() return vec3(self.dir) end
        function o:getDirectionVectorUp() return vec3(0, 0, 1) end
        p.vehicles[o.id], p.cars[no], list[p.name .. no] = o, o, o
      end)
    end
  end
  local function rec(p, no) return p.cars[no] and { serverVehicleString = no, gameVehicleID = p.cars[no].id, isLocal = no:sub(1, 1) == tostring(p.id), jbeam = 'pickup' } end
  MPVehicleGE = { getVehicles = function() return {} end, getVehicleByServerID = function(no) return rec(me, no) end,
    getVehicleByGameID = function(id) for no, o in pairs(me.cars) do if o.id == id then return rec(me, no) end end end }
  -- (the game's seats, 0.41)
  gameplay_seatOccupants = {
    getPlayerPresence = function() local s = me.mySeat return s and me.cars[s[1]] and { vehicleId = me.cars[s[1]].id, seatId = s[2] } or nil end,
    getSeats = function(veh)
      local l = {}
      for _, id in ipairs({ 'FL', 'FR' }) do
        local s = me.mySeat
        local who = s and me.cars[s[1]] and me.cars[s[1]].id == veh and s[2] == id and 'player' or me.chairs[veh .. id]
        l[#l + 1] = { seatId = id, occupied = who ~= nil, occupantType = who }
      end
      return l
    end,
    setDummyOccupant = function(veh, seat)
      for _, s in ipairs(gameplay_seatOccupants.getSeats(veh)) do
        if s.seatId == seat then
          if s.occupantType == 'player' then return false, 'occupied' end
          me.chairs[veh .. seat], me.paint = 'dummy', math.random(64, 240)
          return true
        end
      end
      return false, 'invalidSeat'
    end,
    clearDummyOccupant = function(veh, seat) me.chairs[veh .. seat] = nil return true end }
  return list
end
local function noCars()
  for _, p in ipairs({ ann, bo }) do for _, o in pairs(p.cars) do p.vehicles[o.id] = nil end p.cars, p.chairs, p.mySeat = {}, {}, nil end
  MPVehicleGE, gameplay_seatOccupants = nil, nil
end

-- What's packed in her car, in its place there, wherever the car goes.
function T.packedInHerCar()
  begin()
  local list = cars()
  local was = ann.core.company.packed
  ann.core.company.packed = function() return { { car = list['Ann0-0'].id, n = 1, kind = 'chair', data = {}, pos = { 0.3, 1.2, 0.6 }, y = { 0, 1, 0 }, z = { 0, 0, 1 } },
    { car = list['Ann0-0'].id, n = 2, kind = 'rod', data = { id = 'cat', reel = 'swift' }, pos = { -0.3, 1.0, 0.6 }, y = { 0, 1, 0 }, z = { 0, 0, 1 } } } end
  local function drawn(pattern, at)
    for _, o in pairs(stubs.objects) do
      if o.fields.shapeName and not o.hidden and o.fields.shapeName:find(pattern) and o.pos and (vec3(o.pos) - at):length() < 0.02 then return true end
    end
    return false
  end
  local function there() return list['Bo0-0'].pos + vec3(-0.3, -1.2, 0.6) end    -- (x is the car's left, y its rear)
  run(0.6)
  local th = bo.core.company.others()['0'].things
  local n, any = 0, nil
  for _, t in pairs(th) do n, any = n + 1, t end
  h.eq(n, 2) h.eq(any.at[5], '0-0') h.eq(any.now, nil, 'not to be aimed at, nor taken')
  h.eq(drawn('stow_chair', there()), true, 'the chair in its bed') h.eq(drawn('stow_reel_swift', list['Bo0-0'].pos + vec3(0.3, -1.0, 0.6)), true, 'the rod with its reel')
  list['Bo0-0'].pos = vec3(20, 30, 1)                  -- (it drives: nothing more to say)
  run(0.1)
  h.eq(drawn('stow_chair', there()), true, 'and rides along')
  local said = 0
  lost = function(_, name) if name == 'rtThings' then said = said + 1 end end
  run(1)
  h.eq(said, 0, 'told once, however far it goes')
  ann.core.company.packed = function() return {} end
  run(0.6)
  h.eq(next(bo.core.company.others()['0'].things), nil, 'taken out')
  ann.core.company.packed = was
  noCars()
  fine()
end

-- Who gets into a car is seen in it by the others, in their seat; getting out, leaving and moving over free it.
function T.seenInTheSeat()
  begin()
  local list = cars()
  local function dummy(p, no, seat) return p.chairs[list[p.name .. no].id .. seat] end
  ann.mySeat = { '0-0', 'FL' }
  run(1.2)
  h.eq(bo.paint, bo.core.session.GREY, 'grey, not pink') assert(math.random(1, 1000) + math.random(1, 1000) + math.random(1, 1000) ~= 3 * bo.paint, 'the dice as before')
  h.eq(dummy(bo, '0-0', 'FL'), 'dummy', 'she drives') h.eq(dummy(ann, '0-0', 'FL'), nil, 'in her own game she is there herself')
  bo.mySeat = { '0-0', 'FR' }
  run(1.2)
  h.eq(dummy(ann, '0-0', 'FR'), 'dummy', 'he beside her') h.eq(dummy(bo, '0-0', 'FL'), 'dummy')
  bo.mySeat = { '1-0', 'FL' }
  run(1.2)
  h.eq(dummy(ann, '0-0', 'FR'), nil, 'over to his own') h.eq(dummy(ann, '1-0', 'FL'), 'dummy')
  bo.chairs = {}                                       -- (her car put together anew in his game: the game throws the dummies out)
  run(5)
  h.eq(dummy(bo, '0-0', 'FL'), 'dummy', 'there again')
  bo.cars['0-0'] = nil                                 -- (out of sight: BeamMP took it away)
  run(1.2)
  h.eq(next(bo.chairs), nil)
  bo.cars['0-0'] = list['Bo0-0']
  run(1.2)
  h.eq(dummy(bo, '0-0', 'FL'), 'dummy')
  ann.mySeat = nil
  run(1.2)
  h.eq(next(bo.chairs), nil, 'she got out')
  ann.mySeat = { '1-0', 'FL' }                         -- (both say it's their seat)
  run(1.2)
  h.eq(next(bo.chairs), nil, 'nobody on his lap')
  bo.mySeat, ann.mySeat = nil, { '0-0', 'FL' }
  run(1.2)
  h.eq(dummy(bo, '0-0', 'FL'), 'dummy')
  as(bo, function() bo.on = false bo.core.onUpdate(1 / 30, 1 / 30) end)
  h.eq(next(bo.chairs), nil, 'he left the server')
  noCars()
end

-- His ground is 20 cm lower there (no snow in his world, say): what she put down stands on it, as it does on hers.
function T.anotherGround()
  begin()
  local real, his = be.getSurfaceHeightBelow, -0.2
  be.getSurfaceHeightBelow = function(self, p) return me == bo and (p.z >= his and his or -1e30) or real(self, p) end
  local id = spawn(ann, 'lantern', {}, vec3(1.2, 1, 0.1))
  run(0.6)
  local hers, seen = ann.vehicles[id].pos.z, bo.core.company.thing('0', id)
  assert(math.abs(seen.now.pos.z - (hers - 0.2)) < 0.011, seen.now.pos.z .. ' on his ground, ' .. hers .. ' on hers')
  his = -0.35                                          -- (the land there loads: found again within seconds)
  run(2.5)
  assert(math.abs(seen.now.pos.z - (hers - 0.35)) < 0.011, seen.now.pos.z .. ' on his finer ground')
  his = -3                                             -- (no such place in his world: where she said it is)
  run(2.5)
  assert(math.abs(seen.now.pos.z - hers) < 0.011, seen.now.pos.z .. ' as she said')
  be.getSurfaceHeightBelow = real
  fine()
end

-- It flops about: every word of where it is now leaves it where it was drawn, to be looked at and taken.
function T.aFishThatWontLieStill()
  begin()
  local id = spawn(ann, 'fish', catch('perch', 1), vec3(1.2, 1, 0.3))
  run(0.6)
  look(bo, vec3(1.2, 1, 0.3))
  local o, words = ann.vehicles[id], 0
  for i = 1, 60 do
    o.pos = vec3(1.2 + 0.03 * (i % 2), 1, 0.3)
    now = now + 1 / 30
    for _, p in ipairs({ ann, bo }) do
      as(p, function()
        local mail = p.inbox
        p.inbox = {}
        for _, m in ipairs(mail) do
          if m[1] == 'rtThings' and p == bo then words = words + 1 end
          p.handlers[m[1]](m[2])
        end
        if p == bo then assert(p.core.company.thing('0', id).now, 'there in frame ' .. i) end
        p.core.onUpdate(1 / 30, 1 / 30)
        p.core.onPreRender(1 / 30)
      end)
    end
  end
  assert(words >= 5, 'it was told about: ' .. words)
  press(bo, 'grabDown') run(0.5)
  h.eq(carried(bo).data.id, 'perch')
  press(bo, 'grabUp') run(0.3)
  fine()
end

function T.gearIsHers()
  begin()
  gearItem(ann, 'reel', 'ox')
  run(0.6)
  put(bo, 1.5) run(0.6) look(bo, vec3(0, 1, 0.4))
  h.eq(hud(bo).target.name, "Ann's Ox 8000") h.eq(key(bo, ''), 'Ann can hand it to you') h.eq(key(bo, 'LMB'), nil)
  press(bo, 'grabDown') press(bo, 'take') run(0.5)
  h.eq(#things(ann), 1) h.eq(#things(bo), 0) h.eq(bo.core.state().banner, 'Belongs to Ann: they can hand it to you')
  press(ann, 'setOption', 'share', 'everything') run(1)
  h.eq(key(bo, 'LMB'), 'Take')
  press(bo, 'take') run(0.5)
  h.eq(#things(ann), 0) h.eq(carried(bo).data.id, 'ox')
  fine()
end

function T.askedAnyway()
  -- (a game that doesn't keep to what it's told: her game decides)
  begin()
  press(ann, 'setOption', 'share', 'nothing')
  local id = spawn(ann, 'fish', catch('carp', 6), vec3(1.2, 1, 0.3))
  run(0.5)
  as(bo, function() bo.core.sharing.ask('0', id) bo.core.sharing.use('0', id, 'eat') end) run(0.5)
  h.eq(#things(ann), 1) h.eq(#things(bo), 0) h.eq(bo.core.state().banner, 'Belongs to Ann: they can hand it to you')
  -- what's in her hands
  press(ann, 'setOption', 'share', 'everything')
  hold(ann, id)
  as(bo, function() bo.core.sharing.ask('0', id) end) run(0.5)
  h.eq(bo.core.state().banner, 'Ann is holding it') assert(carried(ann))
  put(bo, 60) run(3)
  as(ann, function() ann.core._items.drop() end)
  as(bo, function() bo.core.sharing.ask('0', id) end) run(0.5)
  h.eq(#things(ann), 1, 'from 60 m away') h.eq(#things(bo), 0)
  fine()
end

function T.herCooler()
  begin()
  prof(ann).coolerLevel = 2
  spawn(ann, 'cooler', {}, vec3(1, 1, 0.15))
  run(0.6)
  local function throwIn(id, kg)
    hold(bo, spawn(bo, 'fish', catch(id, kg), vec3(2, 1, 1.2)))
    look(bo, vec3(1, 1, 0.15))
    h.eq(key(bo, 'LMB'), "Put in Ann's cool box")
    press(bo, 'grabDown') press(bo, 'grabUp') run(0.5)
  end
  throwIn('perch', 0.5)
  h.eq(#prof(ann).cooler, 1) h.eq(prof(ann).cooler[1].by, 'Bo') h.eq(#things(bo), 0) h.eq(ann.core.state().banner, 'Bo: European perch in your cool box')
  h.eq(bo.core.state().banner, "European perch: in Ann's cool box")
  throwIn('carp', 12)
  h.eq(#prof(ann).cooler, 1, 'too big') h.eq(#things(bo), 1, 'his still, on the ground') h.eq(bo.core.state().banner, 'Too big')
  fine()
end

function T.aFireForTwo()
  begin()
  local id, rec = gearItem(ann, 'camp', 'fire')
  ann.vehicles[id].pos = vec3(1, 1.2, 0.18)
  run(0.6)
  prof(bo).camp.wood = 2
  local at = vec3(1, 1.2, 0.18)
  look(bo, at)
  h.eq(hud(bo).target.name, "Ann's fire bowl") h.eq(hud(bo).target.detail, 'Empty') h.eq(key(bo, 'E'), 'Add wood (2)')
  press(bo, 'take') run(0.5)
  h.eq(prof(bo).camp.wood, 1) assert(rec.fuel > 400, 'his wood in her bowl')
  h.eq(key(bo, 'E'), 'Light')
  press(bo, 'take') run(0.5)
  h.eq(rec.lit, true) h.eq(ann.core.state().banner, 'Bo lit your fire') h.eq(hud(bo).target.detail, 'Burning')
  run(1.5)
  assert(prof(bo).comfort.warm > 200, 'it warms him too')
  -- his fish on her fire: turned and eaten by him
  hold(bo, spawn(bo, 'fish', catch('perch', 0.5), vec3(2, 1, 1.2))) look(bo, at)
  h.eq(key(bo, 'LMB'), "Put on Ann's fire bowl")
  press(bo, 'grabDown') press(bo, 'grabUp') run(0.5)
  h.eq(rec.grill.c.id, 'perch') h.eq(#things(bo), 0)
  local all = require('beamngFishing/hearth').cookTime(0.5)
  run(all * 0.5)
  h.eq(key(bo, 'E'), 'Turn over') assert(hud(bo).target.detail:find('European perch', 1, true), hud(bo).target.detail)
  press(bo, 'take') run(0.5) assert(rec.grill.turned)
  run(all * 0.5)
  h.eq(key(bo, 'E'), 'Eat')
  press(bo, 'take') run(0.5)
  h.eq(rec.grill, nil) assert(prof(bo).comfort.fed > 600, 'fed') h.eq(prof(ann).comfort.fed, nil) h.eq(ann.core.state().banner, 'Bo ate the European perch')
  fine()
end

function T.herSpareChair()
  begin()
  local id = gearItem(ann, 'camp', 'chair')
  ann.vehicles[id].pos = vec3(1.4, 1.4, 0.45)
  run(1)
  look(bo, vec3(1.4, 1.4, 0.45))
  h.eq(key(bo, 'E'), 'Sit down')
  press(bo, 'take') run(0.5)
  h.eq(bo.core.campsite.seated(), true) h.eq(#things(ann), 0, 'no thing to knock him about') h.eq(ann.core.state().banner, 'Bo sat down in your chair')
  local seen = bo.core.company.thing('0', id)
  h.eq(seen.used, true, 'still there to see') h.near(bo.pos.x, 1.4, 0.05)
  h.eq(#prof(ann).dropped, 1)
  press(bo, 'stand') run(2.5)
  h.eq(bo.core.campsite.seated(), false) h.eq(#things(ann, 'chair'), 1, 'a thing again')
  -- and when he just goes
  local again = things(ann, 'chair')[1]
  run(0.5) put(bo, 2, 0) run(1) look(bo, vec3(1.4, 1.4, 0.45)) press(bo, 'take') run(0.5)
  h.eq(#things(ann), 0) assert(again)
  as(bo, function() bo.on = false bo.core.onUpdate(1 / 30, 1 / 30) rtLeft(1) end) run(0.5)
  h.eq(bo.core.campsite.seated(), false) h.eq(#things(ann, 'chair'), 1)
end

function T.sheSitsInHerOwn()
  begin()
  local id = gearItem(ann, 'camp', 'chair')
  run(0.5)
  look(ann, vec3(0, 1, 0.4)) press(ann, 'take') run(0.6)
  h.eq(ann.core.campsite.seated(), true)
  local t = bo.core.company.thing('0', id)
  assert(t, 'he sees the chair under her') h.eq(t.used, true)
  press(ann, 'stand') run(0.5)
  h.eq(bo.core.company.thing('0', id), nil)
  fine()
end

function T.hisLanternAndTheNight()
  begin()
  local id, rec = gearItem(ann, 'camp', 'lantern')
  put(bo, 1.5) run(0.6) look(bo, vec3(0, 1, 0.4))
  press(bo, 'take') run(0.5)
  h.eq(rec.lit, true)
  local at = as(bo, function() return bo.core._lights.at(vec3(0.5, 1, 0)) end)
  h.eq(at, 1, 'its light is there in his game: the night fish come to it')
  press(bo, 'take') run(0.5)
  h.eq(rec.lit, nil) h.eq(as(bo, function() return bo.core._lights.at(vec3(0.5, 1, 0)) end), 0)
  assert(id)
  fine()
end

function T.noWordFromHim()
  begin()
  local id = spawn(ann, 'fish', catch('perch', 0.62), vec3(0, 1, 1.2))
  hold(ann, id) lookAt(ann, bo)
  lost = function(to, name) return to == 1 and name == 'rtHand' end
  press(ann, 'take') run(5)
  h.eq(#things(ann), 1) h.eq(#things(bo), 0) h.eq(ann.core._items.get(id).promised, nil)
  h.eq(ann.core.state().banner == nil or ann.core.state().banner == 'No answer from Bo', true)
  lost = nil
  press(ann, 'take') run(0.5)
  h.eq(#things(ann), 0) h.eq(#things(bo), 1)
  fine()
end

function T.heLeavesMeanwhile()
  begin()
  hold(ann, spawn(ann, 'fish', catch('perch', 0.62), vec3(0, 1, 1.2))) lookAt(ann, bo)
  lost = function(to, name) return to == 1 and name == 'rtHand' end
  press(ann, 'take') run(0.1)
  as(bo, function() bo.on = false bo.core.onUpdate(1 / 30, 1 / 30) rtLeft(1) end)
  run(0.2)
  h.eq(#things(ann), 1) h.eq(ann.core.state().banner, 'Bo has left')
end

-- She puts it in her car while it's on its way (a way out of the world that knows nothing of sharing): his goes.
function T.putAwayMeanwhile()
  begin()
  for _, what in ipairs({ 'fish', 'reel' }) do
    local id = what == 'fish' and spawn(ann, 'fish', catch('perch', 0.62), vec3(0, 1, 1.2)) or gearItem(ann, 'reel', 'ox')
    hold(ann, id) lookAt(ann, bo) press(ann, 'take')
    as(ann, function()
      local it = ann.core._items.get(id)
      if what == 'reel' then require('beamngFishing/profile').take(prof(ann), it.data.key) end
      ann.core._items.remove(id)
    end)
    run(0.5)
    h.eq(#things(bo), 0, what) h.eq(#prof(bo).dropped, 0) h.eq(bo.core.state().banner, 'Not there any more')
  end
  h.eq(prof(ann).reels.ox, 1)
  fine()
end

-- His answer takes longer than she waits for it.
function T.aLateAnswer()
  begin()
  local held = {}
  hold(ann, spawn(ann, 'fish', catch('perch', 0.62), vec3(0, 1, 1.2))) lookAt(ann, bo)
  lost = function(to, name, text) if to == 0 and name == 'rtHand' then held[#held + 1] = text return true end end
  press(ann, 'take') run(5)
  h.eq(#things(ann) + #things(bo), 2, 'for the time being')
  lost = nil
  for _, text in ipairs(held) do table.insert(ann.inbox, { 'rtHand', text }) end
  run(0.5)
  h.eq(#things(ann), 0) h.eq(#things(bo), 1)
  fine()
end

function T.noRoomForIt()
  begin()
  bo.noRoom = true
  hold(ann, (gearItem(ann, 'reel', 'ox'))) lookAt(ann, bo) press(ann, 'take') run(0.5)
  h.eq(#things(ann), 1) h.eq(#prof(bo).dropped, 0) h.eq(ann.core.state().banner, 'Bo: hands full')
  bo.noRoom = nil
  fine()
end

-- Whatever they do, in any order, with words lost on the way back or forth... a fish is somewhere, once. (A lost 'took' is the one
-- way to two of them; TCP loses no words, so none is lost here but whole anglers.)
local function handAbout(seed)
  local rand = h.rng(seed)
  local function count()
    local n = 0
    for _, p in ipairs({ ann, bo }) do
      n = n + #things(p, 'fish') + #prof(p).cooler + packed(p)
    end
    return n
  end
  prof(ann).coolerLevel, prof(bo).coolerLevel = 3, 3
  spawn(ann, 'cooler', {}, vec3(1, -1, 0.15)) spawn(bo, 'cooler', {}, vec3(1.2, -1.6, 0.15))
  local took, tell = 0, MP.TriggerClientEvent
  MP.TriggerClientEvent = function(id, name, text)
    if name == 'rtHand' and json.decode(text).a == 'took' then took = took + 1 end
    return tell(id, name, text)
  end
  for k = 1, 6 do spawn(k % 2 == 0 and ann or bo, 'fish', catch('perch', 0.2 + 0.1 * k), vec3(0.3 * k, 1 + 0.2 * (k % 3), 0.3)) end
  for _ = 1, 160 do
    local p, q = ann, bo
    if rand() < 0.5 then p, q = bo, ann end
    local r = rand()
    if r < 0.25 then lookAt(p, q) elseif r < 0.6 then look(p, vec3(0.3 * math.ceil(rand() * 6), 1 + 0.2 * math.floor(rand() * 3), 0.3))
    elseif r < 0.8 then look(p, vec3(1.1, -1.3, 0.15)) end
    r = rand()
    if r < 0.35 then press(p, 'grabDown') elseif r < 0.55 then press(p, 'grabUp') elseif r < 0.95 then press(p, 'take') end
    -- (out of the backpack, out of the cooler: back into play)
    if not carried(p) then
      if rand() < 0.5 then press(p, 'slot', math.ceil(rand() * 8)) end
      local c = rand() < 0.3 and table.remove(prof(q).cooler)
      if c then spawn(q, 'fish', c, vec3(0.3 * math.ceil(rand() * 6), 1, 0.3)) end
    end
    if rand() < 0.4 then press(q, rand() < 0.5 and 'grabDown' or 'take') end
    run(rand() * 0.25)
    if p.core.state().phase ~= 'off' then press(p, 'toggleRod') end
  end
  run(5)
  MP.TriggerClientEvent = tell
  h.eq(count(), 6) assert(took >= 5, 'and they did hand them about: ' .. took)
  fine()
end
function T.neverLostNeverDoubled()
  begin()
  handAbout(7)
end
function T.everyWordTwice()
  begin()
  twice = true
  hold(ann, spawn(ann, 'fish', catch('pike', 3.4), vec3(0, 1, 1.2))) lookAt(ann, bo) press(ann, 'take') run(0.5)
  h.eq(#things(ann), 0) h.eq(#things(bo), 1)
  fine()
  begin()
  twice = true
  handAbout(7)
end

return T
