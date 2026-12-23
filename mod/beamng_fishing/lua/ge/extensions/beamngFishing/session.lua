-- Playing on a BeamMP server (glue, game only): when you are on one, what company.lua has to say goes to the server's plugin
-- (server/RodTrip) as BeamMP's client events, and what the others say comes back. Your things (items.lua's small vehicles) are
-- kept out of BeamMP's own vehicle sync: a server allows a car or two a player, and would delete a cooler as one too many.
-- BeamMP's files are not changed; everything here is a no-op without it.
local wire = require('beamngFishing/wire')
local company = require('beamngFishing/company')
local M = {}

M.HELLO_S = 4                -- s between two hellos until the server answers
M.HELLOS = 8                 -- ... and after so many it has no plugin of ours: alone among the others
M.NAME = 'beamngFishing'     -- our handlers' name with BeamMP
M.HUD_S = 3                  -- s after the welcome BeamMP's own screen layout is there: ours goes into it (a thing given to you needs its
                             -- keys and its name, the rod never taken out)
M.STATUS_S = 5               -- s between two looks at how it goes, written to STATUS (BeamMP turns the game's MCP server off)
M.STATUS = '/temp/beamngFishing/session.json'

local on, hellos, helloIn = false, 0, 0
local wrapped, original = nil, nil
local say = function() end   -- fn(text): a line on the screen
local hud, hudIn = nil, nil  -- fn(): our HUD into the layout on the screen; s until it's asked for
local count, statusIn = { out = 0, bytes = 0, poses = 0, things = 0, errors = 0 }, 0
M.status = 'alone'           -- 'alone', 'asking', 'together', 'other version', 'no plugin'
M.me = nil

function M.setup(context) say, hud = context.say or say, context.hud end

local function yes(name)
  local net = rawget(_G, 'MPCoreNetwork')
  if type(net) ~= 'table' or type(net[name]) ~= 'function' then return false end
  local ok, v = pcall(net[name])
  return ok and v == true
end
function M.inSession() return yes('isMPSession') end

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
    say("This server has another version of Rod Trip: you and the others can't see each other fish.")
    return
  end
  M.me, M.status = tostring(t.you), 'together'
  company.myName = type(t.names) == 'table' and type(t.names[M.me]) == 'string' and t.names[M.me] or nil
  company.bodyOf, hudIn = M.bodyOf, M.HUD_S
  company.connect(send)
  local names = {}
  for id, name in pairs(type(t.names) == 'table' and t.names or {}) do
    if tostring(id) ~= M.me then
      company.named(id, name)
      names[#names + 1] = tostring(name)
    end
  end
  table.sort(names)
  say(#names == 0 and 'Fishing together: nobody else here yet.' or #names <= 3 and 'Fishing together with ' .. table.concat(names, ', ') .. '.'
    or string.format('Fishing together with %d others.', #names))
end
local function joined(text)
  local t = decode(text)
  if t and t.id ~= nil then company.named(t.id, t.name) end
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
local EVENTS = { rtWelcome = welcome, rtJoined = joined, rtPose = pose, rtThings = things, rtHand = hand, rtGone = function(id) company.gone(id) end }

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

-- BeamMP told of a new vehicle: not of ours. (Its extension's hook is replaced and the game's list of hooks made again.)
function M.keepOut()
  local ge = rawget(_G, 'MPVehicleGE')
  if type(ge) ~= 'table' or type(ge.onVehicleSpawned) ~= 'function' or ge.onVehicleSpawned == wrapped then return end
  local orig = ge.onVehicleSpawned
  original = orig
  wrapped = function(id, ...)
    local o = be and be:getObjectByID(id)
    if o and o:getJBeamFilename() == 'bfish_item' then return end
    return orig(id, ...)
  end
  ge.onVehicleSpawned = wrapped
  if extensions and extensions.hookUpdate then pcall(extensions.hookUpdate, 'onVehicleSpawned') end
end
function M.letIn()
  local ge = rawget(_G, 'MPVehicleGE')
  if type(ge) == 'table' and wrapped and ge.onVehicleSpawned == wrapped then
    ge.onVehicleSpawned = original
    if extensions and extensions.hookUpdate then pcall(extensions.hookUpdate, 'onVehicleSpawned') end
  end
  wrapped, original = nil, nil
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
  on, M.status, M.me = false, 'alone', nil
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
  if M.status == 'asking' then
    helloIn = helloIn - dt
    if helloIn <= 0 then
      helloIn, hellos = M.HELLO_S, hellos + 1
      if hellos > M.HELLOS then
        M.status = 'no plugin'
        say("This server doesn't have Rod Trip's plugin: you can fish, but the others don't see it.")
        return
      end
      local fire = rawget(_G, 'TriggerServerEvent')
      if fire then fire('rtHello', tostring(wire.V)) end
    end
  end
end

return M
