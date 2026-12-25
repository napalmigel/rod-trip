-- The server's plugin (server/RodTrip/main.lua) with a stand-in for BeamMP's server: who hears what.
local h = require('helpers')
local json = require('json')
local T = {}

-- A server with these players on it: { [id] = name }. inbox: what each was sent.
local function server(players)
  local s = { now = 0, inbox = {}, handlers = {}, players = players }
  local function post(id, name, text)
    s.inbox[id] = s.inbox[id] or {}
    s.inbox[id][#s.inbox[id] + 1] = { name = name, text = text }
  end
  MP = {
    CreateTimer = function() return { GetCurrent = function() return s.now end } end,
    RegisterEvent = function(event, fn) s.handlers[event] = fn end,
    GetPlayerName = function(id) return players[id] end,
    TriggerClientEvent = function(id, name, text) assert(type(text) == 'string', name) post(id, name, text) return true end,
    TriggerClientEventJson = function(id, name, t) post(id, name, json.encode(t)) return true end,
  }
  Util = { JsonEncode = json.encode, JsonDecode = json.decode }
  local out = print
  print = function() end
  assert(loadfile(ROOT .. '/server/RodTrip/main.lua'))()
  print = out
  function s.fire(id, event, text) _G[s.handlers[event]](id, text) end
  function s.got(id, name)
    local out2 = {}
    for _, m in ipairs(s.inbox[id] or {}) do if m.name == name then out2[#out2 + 1] = m.text end end
    return out2
  end
  function s.clear() s.inbox = {} end
  return s
end

local HERE, NEAR, FAR = '1,412751964,-1223413794', '1,412760000,-1223413794', '1,481234567,115000000'

function T.helloAndWelcome()
  local s = server({ [0] = 'Ann', [3] = 'Bo' })
  s.fire(0, 'rtHello', '2')
  local w = json.decode(s.got(0, 'rtWelcome')[1])
  h.eq(w.v, 2) h.eq(w.you, 0) h.eq(w.names['0'], 'Ann')
  s.fire(3, 'rtHello', '2')
  w = json.decode(s.got(3, 'rtWelcome')[1])
  h.eq(w.names['0'], 'Ann')
  h.eq(json.decode(s.got(0, 'rtJoined')[1]).name, 'Bo')
  h.eq(#s.got(3, 'rtJoined'), 0)
end

function T.posesToThoseNear()
  local s = server({ [0] = 'Ann', [1] = 'Bo', [2] = 'Cy', [4] = 'no mod' })
  for id = 0, 2 do s.fire(id, 'rtHello', '2') end
  s.fire(1, 'rtPose', NEAR .. '|{}') s.fire(2, 'rtPose', FAR .. '|{}')
  s.clear()
  for _ = 1, 10 do s.now = s.now + 0.2 s.fire(0, 'rtPose', HERE .. '|{"h":2}') end
  h.eq(#s.got(1, 'rtPose'), 10, 'near: all of them')
  h.eq(s.got(1, 'rtPose')[1], '0|{"h":2}')
  h.eq(#s.got(2, 'rtPose'), 1, 'far: now and then')
  h.eq(#s.got(0, 'rtPose'), 0, 'not to yourself')
  h.eq(#s.got(4, 'rtPose'), 0, 'nor to one without the mod')
end

function T.thingsAreRemembered()
  local s = server({ [0] = 'Ann', [1] = 'Bo', [2] = 'Cy' })
  s.fire(0, 'rtHello', '2') s.fire(1, 'rtHello', '2')
  s.fire(0, 'rtThings', '{"add":[{"k":24,"w":["reel","ox"]},{"k":25,"w":["ice"]}],"gone":{}}')
  h.eq(#json.decode(s.got(1, 'rtThings')[1]).add, 2)
  s.fire(0, 'rtThings', '{"add":[{"k":24,"w":["reel","ox"],"m":1}],"gone":[25]}')
  local t = json.decode(s.got(1, 'rtThings')[2])
  h.eq(t.from, 0) h.eq(t.gone[1], 25)
  s.fire(2, 'rtHello', '2')
  local late = s.got(2, 'rtThings')
  h.eq(#late, 1)
  t = json.decode(late[1])
  h.eq(t.from, 0) h.eq(#t.add, 1) h.eq(t.add[1].k, 24) h.eq(t.add[1].m, 1, 'as it is now')
end

function T.oneLeaves()
  local s = server({ [0] = 'Ann', [1] = 'Bo', [2] = 'Cy' })
  s.fire(0, 'rtHello', '2') s.fire(1, 'rtHello', '2')
  s.fire(0, 'rtThings', '{"add":[{"k":24,"w":["ice"]}]}')
  s.fire(0, 'onPlayerDisconnect')
  h.eq(s.got(1, 'rtGone')[1], '0')
  s.fire(2, 'rtHello', '2')
  h.eq(#s.got(2, 'rtThings'), 0, 'their things gone with them')
  s.clear() s.fire(0, 'rtPose', HERE .. '|{}')
  h.eq(#s.got(1, 'rtPose'), 0, 'no hello, no word')
end

function T.anotherVersion()
  local s = server({ [0] = 'Ann', [1] = 'Bo' })
  s.fire(1, 'rtHello', '2') s.fire(0, 'rtHello', '99')
  h.eq(json.decode(s.got(0, 'rtWelcome')[1]).v, 2)
  h.eq(#s.got(1, 'rtJoined'), 0)
  s.fire(0, 'rtPose', HERE .. '|{}')
  h.eq(#s.got(1, 'rtPose'), 0)
end

function T.tooMuch()
  local s = server({ [0] = 'Ann', [1] = 'Bo' })
  s.fire(0, 'rtHello', '2') s.fire(1, 'rtHello', '2') s.fire(1, 'rtPose', NEAR .. '|{}')
  for _ = 1, 500 do s.fire(0, 'rtPose', HERE .. '|{}') end
  assert(#s.got(1, 'rtPose') <= 40, 'a flood is cut off')
  s.now = s.now + 10 s.clear()
  s.fire(0, 'rtPose', HERE .. '|{}')
  h.eq(#s.got(1, 'rtPose'), 1, 'and forgiven')
  s.clear()
  s.fire(0, 'rtPose', HERE .. '|' .. ('x'):rep(20000))
  s.fire(0, 'rtPose', 'nonsense')
  s.fire(0, 'rtThings', 'not json')
  s.fire(0, 'rtThings', '[]') s.fire(0, 'rtThings', '{"add":5,"gone":"x"}') s.fire(0, 'rtThings', '{"add":[1,"a",{"k":"z"}]}')
  h.eq(#(s.inbox[1] or {}), 0)
  local add = {}
  for k = 1, 200 do add[k] = { k = k, w = { 'ice' } } end
  s.fire(0, 'rtThings', json.encode({ add = add }))
  h.eq(#json.decode(s.got(1, 'rtThings')[1]).add, 80, 'so many things of one player and no more')
end

-- From hand to hand: to the one it's for and nobody else, with the sender's own number on it.
function T.aHandHeldOut()
  local s = server({ [0] = 'Ann', [1] = 'Bo', [2] = 'Cy', [4] = 'no mod' })
  for id = 0, 2 do s.fire(id, 'rtHello', '2') end
  s.clear()
  s.fire(0, 'rtHand', '{"to":1,"from":2,"a":"give","n":7,"k":24,"g":{"k":"fish","i":"pike","g":5400,"e":[4127519,-12234137]}}')
  local t = json.decode(s.got(1, 'rtHand')[1])
  h.eq(t.from, 0, 'who sent it, whatever they say') h.eq(t.to, nil) h.eq(t.a, 'give') h.eq(t.g.i, 'pike') h.eq(t.g.e[2], -12234137)
  h.eq(#s.got(2, 'rtHand'), 0) h.eq(#s.got(0, 'rtHand'), 0)
  s.clear()
  for _, text in ipairs({ '{"to":0,"n":1}', '{"to":4,"n":1}', '{"to":9,"n":1}', '{"to":"x","n":1}', '{"n":1}', '[]', 'x', '5', '{"to":1,"a":"' .. ('x'):rep(13000) .. '"}' }) do
    s.fire(0, 'rtHand', text)
  end
  s.fire(4, 'rtHand', '{"to":1,"n":1}')
  for id = 0, 4 do h.eq(#(s.inbox[id] or {}), 0, 'nobody hears of it: ' .. id) end
end

return T
