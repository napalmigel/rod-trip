-- Playing on a BeamMP server (glue, game only): when you are on one, what company.lua has to say goes to the server's plugin
-- (server/RodTrip) as BeamMP's client events, and what the others say comes back. Your things (items.lua's small vehicles) are
-- kept out of BeamMP's own vehicle sync: a server allows a car or two a player, and would delete a cooler as one too many.
-- BeamMP's files are not changed; everything here is a no-op without it.
local wire = require('beamngFishing/wire')
local company = require('beamngFishing/company')
local trunk = require('beamngFishing/trunk')
local M = {}

M.HELLO_S = 4                -- s between two hellos until the server answers
M.HELLOS = 8                 -- ... and after so many it has no plugin of ours: alone among the others
M.NAME = 'beamngFishing'     -- our handlers' name with BeamMP
M.HUD_S = 3                  -- s after the welcome BeamMP's own screen layout is there: ours goes into it (a thing given to you needs its
                             -- keys and its name, the rod never taken out)
M.STAND_S = 1.5              -- s after the welcome with no body and no car (BeamMP gives none): you're stood on the ground before you
M.SEAT_S = 0.5               -- s between two looks at who sits where
M.STATUS_S = 5               -- s between two looks at how it goes, written to STATUS (BeamMP turns the game's MCP server off)
M.STATUS = '/temp/beamngFishing/session.json'

local on, hellos, helloIn = false, 0, 0
local wrapped, original = nil, nil
local spawns, spawned = nil, nil      -- the game's spawn.spawnVehicle, and ours in its place
local fetching, held = {}, {}         -- the options of the others' vehicles being loaded; your own that came up meanwhile
local resets, resetOf = nil, nil      -- BeamMP's own onVehicleResetted, and ours in its place
local say = function() end   -- fn(text): a line on the screen
local standIn = nil          -- s till you're stood there
local hud, hudIn = nil, nil  -- fn(): our HUD into the layout on the screen; s until it's asked for
local count, statusIn = { out = 0, bytes = 0, poses = 0, things = 0, errors = 0 }, 0
M.status = 'alone'           -- 'alone', 'asking', 'together', 'other version', 'no plugin'
M.me = nil
M.cars = nil                 -- trip/convoy.lua: the cars of the road you share

function M.setup(context) say, hud = context.say or say, context.hud end

local function yes(name)
  local net = rawget(_G, 'MPCoreNetwork')
  if type(net) ~= 'table' or type(net[name]) ~= 'function' then return false end
  local ok, v = pcall(net[name])
  return ok and v == true
end
function M.inSession() return yes('isMPSession') end
-- On somebody's server, or on the way there: whether it has our plugin or not. (company.connected() is true only once our plugin has answered: a road that asked that began by itself 2.5 s after the map
-- stood, on every server without it, and made nine cars there for everybody. All alphas from 0.3.0-alpha.1 to 0.4.0-alpha.1.)
function M.online() return yes('isMPSession') or yes('isGoingMPSession') end

local function decode(text)
  if type(text) ~= 'string' then return nil end
  local ok, t = pcall(jsonDecode, text)
  return ok and type(t) == 'table' and t or nil
end

local function send(event, t)
  local fire = rawget(_G, 'TriggerServerEvent')
  if not fire then return end
  local text = wire.safe(jsonEncode(t))
  if event == 'rtPose' then text = string.format('%d,%d,%d|', t.p[1], t.p[2], t.p[3]) .. text end
  count.out, count.bytes = count.out + 1, count.bytes + #text
  fire(event, text)
end

local function welcome(text)
  local t = decode(text)
  if not t then return end
  if t.v ~= wire.V then
    M.status = 'other version'
    company.connect(nil)
    say("This server has a different version of Rod Trip: players can't see each other fish.")
    return
  end
  M.me, M.status = tostring(t.you), 'together'
  company.myName = type(t.names) == 'table' and type(t.names[M.me]) == 'string' and t.names[M.me] or nil
  company.bodyOf, hudIn, standIn = M.bodyOf, M.HUD_S, M.STAND_S
  company.carNo, company.carObj, company.seat, trunk.own = M.carNo, M.carObj, M.seatOf, M.isYours
  company.connect(send)
  local names = {}
  for id, name in pairs(type(t.names) == 'table' and t.names or {}) do
    if tostring(id) ~= M.me then
      company.named(id, name)
      names[#names + 1] = tostring(name)
    end
  end
  table.sort(names)
  say(#names == 0 and 'Fishing together: no other players yet.' or #names <= 3 and 'Fishing together with ' .. table.concat(names, ', ') .. '.'
    or string.format('Fishing together with %d other players.', #names))
end
local function joined(text)
  local t = decode(text)
  if t and t.id ~= nil then company.named(t.id, t.name) end
  if M.cars then M.cars.joined() end
end
local function pose(text)
  local id, json = tostring(text):match('^(%d+)|(.*)$')
  local t = decode(json)
  if t and id ~= M.me then
    count.poses = count.poses + 1
    company.hearPose(id, t)
  end
end
local function things(text)
  local t = decode(text)
  if t and t.from ~= nil and tostring(t.from) ~= M.me then
    count.things = count.things + 1
    company.hearThings(t.from, t)
  end
end
local function hand(text)
  local t = decode(text)
  if t and t.from ~= nil and tostring(t.from) ~= M.me then
    count.hands = (count.hands or 0) + 1
    company.hearHand(t.from, t)
  end
end
M.onRoad = nil               -- fn(text): a word about the road you share (trip/shared.lua)
local EVENTS = { rtWelcome = welcome, rtJoined = joined, rtPose = pose, rtThings = things, rtHand = hand,
  rtGone = function(id) company.gone(id) if M.cars then M.cars.left(id) end end, rtCar = function(text) if M.cars then M.cars.hear(text) end end,
  rtRoad = function(text) if M.onRoad then M.onRoad(text) end end }
function M.fire(event, json)
  local go = rawget(_G, 'TriggerServerEvent')
  if go then go(event, wire.safe(json)) end
end

-- Where another player's walker stands here (BeamMP's copy of it): a vec3, or nil (in a car, too far, not spawned).
function M.bodyOf(id)
  local ge = rawget(_G, 'MPVehicleGE')
  if type(ge) ~= 'table' or type(ge.getVehicles) ~= 'function' then return nil end
  for _, v in pairs(ge.getVehicles() or {}) do
    if v.jbeam == 'unicycle' and tostring(v.ownerID) == id and v.isSpawned and not v.isDeleted then
      local o = be:getObjectByID(tonumber(v.gameVehicleID) or -1)
      if o then return vec3(o:getPosition()) end
    end
  end
end

-- Two anglers get out of their cars at once. BeamMP takes the next vehicle that comes up for the one it's just fetching from the
-- server; but loading one takes a second, the game goes on listening to your keys, and your own figure is there first. Then yours is
-- never sent, and theirs is, under your name: they see themselves twice (4.23.2; the first evening of two players). So yours waits
-- until theirs is through.
M.THEIRS = 'multiplayerVehicle'       -- what BeamMP calls each of the others' vehicles when it spawns one
local function inTurn()
  local sp = rawget(_G, 'spawn')
  if type(sp) ~= 'table' or type(sp.spawnVehicle) ~= 'function' or spawned then return end
  spawns = sp.spawnVehicle
  spawned = function(model, config, pos, rot, options, ...)
    if not wrapped or type(options) ~= 'table' or options.vehicleName ~= M.THEIRS then
      return spawns(model, config, pos, rot, options, ...)
    end
    fetching[#fetching + 1] = options                  -- (the game writes the name it really gets into it, before the hooks)
    local ok, veh = pcall(spawns, model, config, pos, rot, options, ...)
    for i, o in ipairs(fetching) do if o == options then table.remove(fetching, i) break end end
    if #fetching == 0 and #held > 0 then
      local mine = held
      held = {}
      for _, id in ipairs(mine) do if original and be:getObjectByID(id) then original(id) if M.cars then M.cars.told(id) end end end
    end
    if not ok then error(veh, 0) end
    return veh
  end
  sp.spawnVehicle = spawned
end
local function mustWait(o)
  if #fetching == 0 then return false end
  local name = o.getField and o:getField('name', '')
  for _, f in ipairs(fetching) do if f.vehicleName == name then return false end end
  return true
end

-- BeamMP's vehicles: the server's name ('0-1') of one of the game's, and back; whether it's yours.
local function record(fn, v)
  local ge = rawget(_G, 'MPVehicleGE')
  if type(ge) ~= 'table' or type(ge[fn]) ~= 'function' then return nil end
  local ok, r = pcall(ge[fn], v)
  return ok and type(r) == 'table' and not r.isDeleted and r or nil
end
function M.carNo(id)
  local r = record('getVehicleByGameID', id)
  return r and type(r.serverVehicleString) == 'string' and r.serverVehicleString or nil
end
function M.carObj(no)
  local r = record('getVehicleByServerID', no)
  local o = r and be:getObjectByID(tonumber(r.gameVehicleID) or -1)
  return o and o:getJBeamFilename() ~= 'unicycle' and o or nil
end
function M.isYours(id)
  local r = record('getVehicleByGameID', id)
  return not r or r.isLocal == true
end

-- Who sits in a car is seen in it. The game takes your figure away when you get in and shows the one that is built into the seat
-- (gameplay_seatOccupants, 0.41), but only for you: BeamMP tells nobody. So each angler says which seat of which car is theirs, and the
-- others put the game's own dummy there: seen, as heavy as a passenger, and the seat is taken.
local seated, seatIn = {}, 0          -- id -> { veh, seat, check }: the dummies that are ours
local myCar, mySeat = nil, nil
local function seats() local so = rawget(_G, 'gameplay_seatOccupants') return type(so) == 'table' and so.setDummyOccupant and so or nil end
local function getUp(id)
  local s, so = seated[id], seats()
  seated[id] = nil
  if s and so then pcall(so.clearDummyOccupant, s.veh, s.seat) end
end
function M.seatOf() return myCar, mySeat end
function M.allUp() for id in pairs(seated) do getUp(id) end end
local function taken(so, veh, seat)
  local ok, l = pcall(so.getSeats, veh)
  for _, s in ipairs(ok and type(l) == 'table' and l or {}) do if s.seatId == seat then return s.occupantType == 'dummy' end end
  return false
end
-- (The game paints each dummy at random, bright green or pink: grey, as they are on foot. It asks math.random for the three shares.)
M.GREY = 96
local function sitDown(so, veh, seat)
  local real = math.random
  math.random = function() return M.GREY end
  local ok, sits = pcall(so.setDummyOccupant, veh, seat)
  math.random = real
  return ok and sits == true
end
local function seatThem(dt)
  seatIn = seatIn - dt
  if seatIn > 0 then return end
  seatIn = M.SEAT_S
  local so = seats()
  if not so then return end
  local ok, p = pcall(so.getPlayerPresence, 0)
  p = ok and type(p) == 'table' and p or {}
  local car = p.seatId and p.vehicleId and M.carNo(p.vehicleId) or nil
  local seat = car and tostring(p.seatId) or nil
  if car ~= myCar or seat ~= mySeat then
    myCar, mySeat = car, seat
    company.seated()
  end
  local want, had = company.seats(), {}
  for id in pairs(seated) do had[#had + 1] = id end
  for _, id in ipairs(had) do
    local s, w = seated[id], want[id]
    local o = w and M.carObj(w.car)
    s.check = s.check - M.SEAT_S
    if not (o and o:getId() == s.veh and w.seat == s.seat) then getUp(id)
    elseif s.check <= 0 then                           -- (a car put together anew has thrown them out)
      s.check = 3
      if not taken(so, s.veh, s.seat) then seated[id] = nil end
    end
  end
  for id, w in pairs(want) do
    local o = not seated[id] and M.carObj(w.car)
    if o and not taken(so, o:getId(), w.seat) then
      if sitDown(so, o:getId(), w.seat) then seated[id] = { veh = o:getId(), seat = w.seat, check = 3 } end
    end
  end
end

-- Who joins has nothing of their own there, only a free camera at the map's start. A road waits for somebody who stands on it, so does the start window. (On BeamNG.Earth its own plugin sets them down.)
local function standUp(dt)
  if not standIn then return end
  if getPlayerVehicle(0) or not (getCurrentLevelIdentifier and getCurrentLevelIdentifier()) or getCurrentLevelIdentifier() == 'beamng_earth' then standIn = nil return end
  standIn = standIn - dt
  local walk = rawget(_G, 'gameplay_walk')
  if standIn > 0 or not walk then return end
  standIn = 1
  local p, f = core_camera.getPosition(), core_camera.getForward()
  local z = be:getSurfaceHeightBelow(vec3(p.x, p.y, p.z + 1))
  if not z or z < -1e5 then return end
  pcall(walk.setWalkingMode, true, vec3(p.x, p.y, z + 0.5), quatFromDir(vec3(f.x, f.y, 0):normalized(), vec3(0, 0, 1)), true)
end

-- BeamMP told of a new vehicle: not of ours. (Its extension's hook is replaced and the game's list of hooks made again.)
function M.keepOut()
  local ge = rawget(_G, 'MPVehicleGE')
  if type(ge) ~= 'table' or type(ge.onVehicleSpawned) ~= 'function' or ge.onVehicleSpawned == wrapped then return end
  local orig = ge.onVehicleSpawned
  original = orig
  wrapped = function(id, ...)
    local o = be and be:getObjectByID(id)
    if o and o:getJBeamFilename() == 'bfish_item' then return end
    local c = M.cars
    if o and c and c.private(id) then return end
    if o and c and c.quiet(id) then                      -- (yours, made anew: its new Lua gets BeamMP's part, but nobody is told to make it anew: convoy.lua tells what's different)
      o:queueLuaCommand("extensions.loadModulesInDirectory('lua/vehicle/extensions/BeamMP')")
      return
    end
    if o and mustWait(o) then
      for _, h in ipairs(held) do if h == id then return end end
      held[#held + 1] = id
      return
    end
    orig(id, ...)
    if o and c and M.isYours(id) then c.told(id) end
  end
  ge.onVehicleSpawned = wrapped
  -- (a car being made anew is set back in the middle of it: nobody else's copy is)
  if type(ge.onVehicleResetted) == 'function' then
    local was = ge.onVehicleResetted
    resets = was
    resetOf = function(id, ...)
      if M.cars and M.cars.settling(id) then return end
      if M.cars then M.cars.reset(id) end
      return was(id, ...)
    end
    ge.onVehicleResetted = resetOf
  end
  inTurn()
  if extensions and extensions.hookUpdate then
    pcall(extensions.hookUpdate, 'onVehicleSpawned')
    pcall(extensions.hookUpdate, 'onVehicleResetted')
  end
end

-- What convoy.lua asks of BeamMP.
M.net = {
  send = function(text)
    local fire = rawget(_G, 'TriggerServerEvent')
    if fire then count.out, count.bytes = count.out + 1, count.bytes + #text fire('rtCar', wire.safe(text)) end
  end,
  no = function(id) return M.isYours(id) and M.carNo(id) or nil end,
  obj = function(no) return M.carObj(no) end,
  tell = function(id) if wrapped then wrapped(id) end end,
  -- (off the server, and still in your game)
  forget = function(id)
    local ge = rawget(_G, 'MPVehicleGE')
    if type(ge) == 'table' and ge.onVehicleDestroyed then pcall(ge.onVehicleDestroyed, id) end
  end,
  edit = function(id)
    local ge = rawget(_G, 'MPVehicleGE')
    if type(ge) == 'table' and ge.sendVehicleEdit then pcall(ge.sendVehicleEdit, id) end
  end,
  own = function()
    local ge, out = rawget(_G, 'MPVehicleGE'), {}
    local ok, l = pcall(function() return ge.getOwnMap() end)
    for id in pairs(ok and type(l) == 'table' and l or {}) do
      local o = be:getObjectByID(tonumber(id) or -1)
      if o and o:getJBeamFilename() ~= 'unicycle' then out[#out + 1] = tonumber(id) end
    end
    return out
  end,
  sit = function(id)
    local walk, o = rawget(_G, 'gameplay_walk'), be:getObjectByID(id)
    if walk and walk.getInVehicle and o then pcall(walk.getInVehicle, o) end
  end,
  say = function(text) say(text) end,
}
function M.letIn()
  local ge = rawget(_G, 'MPVehicleGE')
  if type(ge) == 'table' and wrapped and ge.onVehicleSpawned == wrapped then
    ge.onVehicleSpawned = original
    if resets and ge.onVehicleResetted == resetOf then
      ge.onVehicleResetted = resets
      if extensions and extensions.hookUpdate then pcall(extensions.hookUpdate, 'onVehicleResetted') end
    end
    resets, resetOf = nil, nil
    if extensions and extensions.hookUpdate then pcall(extensions.hookUpdate, 'onVehicleSpawned') end
  end
  wrapped, original, held = nil, nil, {}
  local sp = rawget(_G, 'spawn')
  if spawned and type(sp) == 'table' and sp.spawnVehicle == spawned then sp.spawnVehicle, spawned, spawns = spawns, nil, nil end
end

-- (Signed off before signing on: BeamMP, given a second handler of the same name for an event with only that one, keeps the first
-- too, and calls both. Another copy of this code could have left some: REGISTERED is a global.)
M.REGISTERED = 'beamngFishingHandlers'
local closed = false
local function handlers(add)
  local on1, off = rawget(_G, 'AddEventHandler'), rawget(_G, 'RemoveEventHandler')
  if not (on1 and off) or (add and closed) then return false end
  if rawget(_G, M.REGISTERED) then
    for name in pairs(EVENTS) do pcall(off, name, M.NAME) end
    rawset(_G, M.REGISTERED, nil)
  end
  if add then
    for name, f in pairs(EVENTS) do on1(name, f, M.NAME) end
    rawset(_G, M.REGISTERED, true)
  end
  return true
end

function M.leave()
  if not on then return end
  M.allUp()
  if M.cars then M.cars.forget() end
  trunk.own = nil
  on, M.status, M.me, standIn = false, 'alone', nil, nil
  handlers(false)
  company.connect(nil)
end

-- This copy of the code is unloaded: it says and hears nothing any more, whoever still calls it.
function M.close()
  M.leave()
  closed = true
end

-- Every frame, on a server or not (an error here must not stop the fishing: told a few times, then kept quiet).
local errors = 0
function M.frame(dt)
  if closed then return end
  local ok, err = pcall(function()
    M.update(dt)
    company.echoed()
    company.update(dt)
  end)
  if not ok then
    errors = errors + 1
    count.errors, count.last = errors, tostring(err)
    if errors < 5 and log then log('E', 'beamngFishing', 'together: ' .. tostring(err)) end
  end
end

function M.update(dt)
  if not M.inSession() then M.leave() return end
  M.keepOut()
  if not on then
    if not handlers(true) then return end
    on, hellos, helloIn, M.status = true, 0, 0, 'asking'
  end
  if hudIn then
    hudIn = hudIn - dt
    if hudIn <= 0 then
      hudIn = nil
      if hud then pcall(hud) end
    end
  end
  statusIn = statusIn - dt
  if statusIn <= 0 then
    statusIn = M.STATUS_S
    local all = {}
    for id, o in pairs(company.others()) do
      local n = 0
      for _ in pairs(o.things) do n = n + 1 end
      local last = o.track.list[#o.track.list]
      all[id] = { name = o.name, things = n, phase = last and last.pose.phase, rod = last and last.pose.rod, body = M.bodyOf(id) ~= nil }
    end
    pcall(jsonWriteFile, M.STATUS, { t = os.time(), status = M.status, me = M.me, count = count, others = all }, true)
  end
  if M.status == 'together' then
    standUp(dt)
    seatThem(dt)
    if M.cars then
      M.cars.net = M.net
      M.cars.update(dt)
    end
  end
  if M.status == 'asking' then
    helloIn = helloIn - dt
    if helloIn <= 0 then
      helloIn, hellos = M.HELLO_S, hellos + 1
      if hellos > M.HELLOS then
        M.status = 'no plugin'
        say("No Rod Trip plugin on this server: you can fish, but other players can't see it.")
        return
      end
      local fire = rawget(_G, 'TriggerServerEvent')
      if fire then fire('rtHello', tostring(wire.V)) end
    end
  end
end

return M
