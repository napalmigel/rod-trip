-- Rod Trip's part of a BeamMP server: passes on what the anglers tell each other (the mod's wire.lua says what that is), and
-- remembers who has what lying about, for those who join later. It keeps nothing on disk and changes nothing of BeamMP's.
--
-- Put this folder in the server's Resources/Server, and beamng_fishing.zip in its Resources/Client.
--
-- Events, from a player (text: JSON, passed on as it came; only the place in front is read):
--   rtHello  "<protocol>"                    -> rtWelcome { v, you, names }, and everyone's things as they are now
--   rtPose   "<on>,<a>,<b>|<json>"           -> rtPose "<pid>|<json>" to those near
--   rtThings "<json>" { add, gone }          -> rtThings { from, add, gone } to everyone else with the mod
--   rtHand   "<json>" { to, a, n, ... }      -> rtHand { from, a, n, ... } to that one: something handed over, asked for, used
--   rtCar    "<car>|<json>"                  -> rtCar, as it came, to everyone else: what's off a car of theirs (only of theirs: BeamMP's number of it begins with its owner's)
-- and rtGone "<pid>" when one leaves. What a player claims about others is never taken: the id is BeamMP's own.
local V = 2                     -- the protocol: the mod's wire.lua has the same number
local NEAR_M = 600              -- your poses go to those within this far ...
local FAR_S = 4                 -- s: ... and so often to the rest (they know you're about, and where)
local MAX_THINGS = 80           -- remembered of one player
local MAX_BYTES = 16000         -- a longer message is dropped (a full look at your things is about 2000)
local MAX_HAND = 12000          -- ... from hand to hand (a fish with all that's known of it is about 300, a car's engine some thousand)
local RATE, BURST = 14, 40      -- messages a second one player may send, and at once

local anglers = {}              -- pid -> { name, at = { on, x, y (m) }, things, count, tokens, clock, n }
local clock = MP.CreateTimer()

local function angler(pid)
  local a = anglers[pid]
  if not a then
    a = { name = MP.GetPlayerName(pid) or '?', things = {}, count = 0, tokens = BURST, clock = clock:GetCurrent(), far = -FAR_S }
    anglers[pid] = a
  end
  return a
end

-- Not too much, not too often.
local function allowed(a, data)
  local now = clock:GetCurrent()
  a.tokens = math.min(BURST, a.tokens + math.max(0, now - a.clock) * RATE)
  a.clock = now
  if type(data) ~= 'string' or #data > MAX_BYTES or a.tokens < 1 then return false end
  a.tokens = a.tokens - 1
  return true
end

local function distance(a, b)
  if not (a and b) or a[1] ~= b[1] then return math.huge end
  return math.sqrt((a[2] - b[2]) ^ 2 + (a[3] - b[3]) ^ 2)
end

-- "<on>,<a>,<b>" as metres on a plane: good enough to tell near from far.
local function place(text)
  local on, a, b = text:match('^(%d),(%-?%d+),(%-?%d+)$')
  if not on then return nil end
  a, b = tonumber(a), tonumber(b)
  if on == '1' then                                   -- (ten-millionths of a degree)
    local lat = a / 1e7
    return { 1, lat * 111320, b / 1e7 * 111320 * math.cos(math.rad(lat)) }
  end
  return { 0, a / 100, b / 100 }
end

function rtHello(pid, data)
  if tonumber(data) ~= V then
    MP.TriggerClientEventJson(pid, 'rtWelcome', { v = V, you = pid })   -- (its copy says that it's another version)
    return
  end
  local a = angler(pid)
  a.v = V
  local names = {}
  for id, o in pairs(anglers) do
    if o.v then names[tostring(id)] = o.name end
  end
  MP.TriggerClientEventJson(pid, 'rtWelcome', { v = V, you = pid, names = names })
  -- (where everybody is, before anything else: who joins is set down by them)
  for id, o in pairs(anglers) do if id ~= pid and o.v and o.pose then MP.TriggerClientEvent(pid, 'rtPose', o.pose) end end
  for id, o in pairs(anglers) do
    if id ~= pid and o.v and o.count > 0 then
      local add = {}
      for _, t in pairs(o.things) do
        add[#add + 1] = t
        if #add == 12 then MP.TriggerClientEventJson(pid, 'rtThings', { from = id, add = add }) add = {} end
      end
      if #add > 0 then MP.TriggerClientEventJson(pid, 'rtThings', { from = id, add = add }) end
    end
  end
  for id, o in pairs(anglers) do
    if id ~= pid and o.v then MP.TriggerClientEventJson(id, 'rtJoined', { id = pid, name = a.name }) end
  end
end

function rtPose(pid, data)
  local a = anglers[pid]
  if not (a and a.v and allowed(a, data)) then return end
  local head, json = data:match('^([^|]*)|(.*)$')
  if not head then return end
  a.at = place(head) or a.at
  local text, now = pid .. '|' .. json, clock:GetCurrent()
  local far = now - a.far >= FAR_S
  a.pose = text
  if far then a.far = now end
  for id, o in pairs(anglers) do
    if id ~= pid and o.v and (far or distance(a.at, o.at) <= NEAR_M) then MP.TriggerClientEvent(id, 'rtPose', text) end
  end
end

function rtThings(pid, data)
  local a = anglers[pid]
  if not (a and a.v and allowed(a, data)) then return end
  local ok, t = pcall(Util.JsonDecode, data)
  if not ok or type(t) ~= 'table' then return end
  local add, gone = {}, {}
  for _, key in ipairs(type(t.gone) == 'table' and t.gone or {}) do
    key = tostring(key)
    if a.things[key] then a.things[key], a.count = nil, a.count - 1 end
    gone[#gone + 1] = tonumber(key)
  end
  for _, one in ipairs(type(t.add) == 'table' and t.add or {}) do
    local key = type(one) == 'table' and tonumber(one.k) and tostring(one.k)
    if key and (a.things[key] or a.count < MAX_THINGS) then
      if not a.things[key] then a.count = a.count + 1 end
      a.things[key] = one
      add[#add + 1] = one
    end
  end
  if #add == 0 and #gone == 0 then return end
  local text = Util.JsonEncode({ from = pid, add = add, gone = gone })
  for id, o in pairs(anglers) do
    if id ~= pid and o.v then MP.TriggerClientEvent(id, 'rtThings', text) end
  end
end

-- What it is about is for the two games to agree on; the plugin only sees that the one asked is here, and who asks.
function rtHand(pid, data)
  local a = anglers[pid]
  if not (a and a.v and allowed(a, data)) or #data > MAX_HAND then return end
  local ok, t = pcall(Util.JsonDecode, data)
  if not ok or type(t) ~= 'table' then return end
  local to = math.floor(tonumber(t.to) or -1)
  local o = anglers[to]
  if to == pid or not (o and o.v) then return end
  t.to, t.from = nil, pid
  MP.TriggerClientEvent(to, 'rtHand', Util.JsonEncode(t))
end

function rtCar(pid, data)
  local a = anglers[pid]
  if not (a and a.v and allowed(a, data)) or tonumber(data:match('^(%d+)%-%d+|')) ~= pid then return end
  for id, o in pairs(anglers) do
    if id ~= pid and o.v then MP.TriggerClientEvent(id, 'rtCar', data) end
  end
end

function rtLeft(pid)
  if not anglers[pid] then return end
  anglers[pid] = nil
  for id, o in pairs(anglers) do
    if o.v then MP.TriggerClientEvent(id, 'rtGone', tostring(pid)) end
  end
end

MP.RegisterEvent('rtHello', 'rtHello')
MP.RegisterEvent('rtPose', 'rtPose')
MP.RegisterEvent('rtThings', 'rtThings')
MP.RegisterEvent('rtHand', 'rtHand')
MP.RegisterEvent('rtCar', 'rtCar')
MP.RegisterEvent('onPlayerDisconnect', 'rtLeft')
print('Rod Trip ' .. V .. ': anglers can see each other, and hand each other things')
