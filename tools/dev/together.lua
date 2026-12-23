-- Dev helper (python tools/dev/mcp.py lua tools/dev/together.lua): joins tools/dev/relay.py as if it were a BeamMP server: the
-- few functions of BeamMP's client that session.lua uses, made here over a local socket. _G.bfRelay = { port, name } first, if
-- not 30990. Run again: leaves and joins anew. _G.bfRelayLeave() ends it and takes the functions away again.
-- Not with BeamMP in the game: it has the real ones.
if rawget(_G, 'MPCoreNetwork') and not rawget(_G, 'bfRelayLeave') then return 'BeamMP is loaded: use a server' end
if rawget(_G, 'bfRelayLeave') then bfRelayLeave() end
local socket = require('socket')
local to = rawget(_G, 'bfRelay') or {}
local tcp = assert(socket.tcp())
tcp:settimeout(2)
local ok, err = tcp:connect('127.0.0.1', to.port or 30990)
if not ok then return 'no relay: ' .. tostring(err) end
tcp:settimeout(0)
tcp:setoption('tcp-nodelay', true)

local handlers, part, out = {}, '', ''
local function flush()
  while #out > 0 do
    local n, e, some = tcp:send(out)
    n = n or some or 0
    out = out:sub(n + 1)
    if e then return e ~= 'timeout' and e or nil end
  end
end
local function say(event, text) out = out .. event .. '\t' .. text .. '\n' end

rawset(_G, 'MPCoreNetwork', { isMPSession = function() return tcp ~= nil end, isGoingMPSession = function() return false end })
rawset(_G, 'TriggerServerEvent', say)
rawset(_G, 'AddEventHandler', function(name, fn) handlers[name] = fn end)
rawset(_G, 'RemoveEventHandler', function(name) handlers[name] = nil end)
if to.name then say('rtName', to.name) end

-- read and written once a frame: session.frame is called from the mod's onUpdate
local session = beamngFishing_core.session
local frame = session.frame
session.frame = function(dt)
  if tcp then
    local e = flush()
    while not e do
      local line, why, some = tcp:receive('*l', part)
      if line then
        part = ''
        local event, text = line:match('^([^\t]*)\t(.*)$')
        if handlers[event] then handlers[event](text) end
      else
        part = some or ''
        if why ~= 'timeout' then e = why end
        break
      end
    end
    if e then log('W', 'beamngFishing', 'relay: ' .. tostring(e)) tcp:close() tcp = nil end
  end
  frame(dt)
end
rawset(_G, 'bfRelayLeave', function()
  if tcp then tcp:close() tcp = nil end
  session.frame = frame
  session.update(0)                                    -- (alone again: said good-bye)
  for _, n in ipairs({ 'MPCoreNetwork', 'TriggerServerEvent', 'AddEventHandler', 'RemoveEventHandler', 'bfRelayLeave' }) do rawset(_G, n, nil) end
end)
return 'joined'
