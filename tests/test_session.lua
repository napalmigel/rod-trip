-- On a BeamMP server (session.lua, company.lua in core.lua), with a stand-in for BeamMP's client: the hello, what goes out, what
-- comes in is drawn, your things kept out of its vehicle sync, and everything quiet again alone.
local S = require('stubs')
local h = require('helpers')
local json = require('json')
jsonEncode, jsonDecode = json.encode, json.decode
local T = {}

local net = { on = false, out = {}, handlers = {} }
MPCoreNetwork = { isMPSession = function() return net.on end }
function TriggerServerEvent(name, text) net.out[#net.out + 1] = { name = name, text = text } end
function AddEventHandler(name, fn, source) assert(source == 'beamngFishing') net.handlers[name] = fn end
function RemoveEventHandler(name) net.handlers[name] = nil end
local function out(name)
  local r = {}
  for _, m in ipairs(net.out) do if m.name == name then r[#r + 1] = m.text end end
  return r
end

local core = require('beamngFishing/core')
local species = require('beamngFishing/species')
core.onExtensionLoaded()
local function run(s)
  for _ = 1, math.floor(s * 60 + 0.5) do core.onUpdate(1 / 60, 1 / 60) core.onPreRender(1 / 60) end
end
local function join()
  net.on, net.out = true, {}
  run(0.1)
  net.handlers.rtWelcome('{"v":2,"you":4,"names":{"4":"me","7":"Bo"}}')
end
local function alone() net.on = false run(0.1) end
local function shapes()
  local n = {}
  for _, o in pairs(S.objects) do
    if o.fields.shapeName and not o.hidden then local s = o.fields.shapeName:match('([%w_]+)%.dae') n[s] = (n[s] or 0) + 1 end
  end
  return n
end

function T.aloneSaysNothing()
  alone()
  net.out = {}
  run(1)
  h.eq(#net.out, 0) h.eq(core.session.status, 'alone') h.eq(core.company.connected(), false)
end

function T.asksUntilAnswered()
  net.on, net.out = true, {}
  run(9)
  h.eq(#out('rtHello'), 3) h.eq(out('rtHello')[1], '2') h.eq(core.session.status, 'asking')
  h.eq(#out('rtPose'), 0, 'nothing told before the welcome')
  net.handlers.rtWelcome('{"v":2,"you":4,"names":{}}')
  h.eq(core.session.status, 'together')
  run(5)
  h.eq(#out('rtHello'), 3)
  alone()
end

-- BeamMP has a screen layout of its own: our HUD goes into it on joining, not only when the rod is taken out; over its chat.
function T.theHudIsThereAtOnce()
  local added = {}
  ui_appLayouts = { getCurrentLayout = function() return { filename = '/x/beammp.uilayout.json', type = 'beammp', apps = {} } end,
    addApp = function(file, app, at) added[#added + 1] = { file, app, at.bottom } return true end }
  join()
  run(1)
  h.eq(#added, 0)
  run(3)
  h.eq(#added, 1) h.eq(added[1][1], '/x/beammp.uilayout.json') h.eq(added[1][2], core.HUD_APP) h.eq(added[1][3], core.HUD_OVER_CHAT)
  alone() join() run(5)
  h.eq(#added, 1, 'once: taken out again, it stays out')
  alone()
  ui_appLayouts = nil
end

-- A map with a layout of its own (BeamNG.Earth): the bar is there once you're on foot, also if the layout comes late; taken out again, it stays out.
function T.theHudIsThereOnFoot()
  local added, layout, shown = {}, '/x/one.uilayout.json', nil
  ui_appLayouts = { getCurrentLayout = function() return { filename = layout, type = 'x', apps = {} } end, addApp = function(file) added[#added + 1] = file return true end,
    setCurrentLayout = function(file) shown = file end }
  core.barThere(false) run(3)
  local n = #added
  core.barThere(true) run(0.5)
  core.barThere(true) h.eq(#added, n, 'not in the first moment')
  for _ = 1, 4 do run(0.5) core.barThere(true) end
  h.eq(added[#added], '/x/one.uilayout.json')
  h.eq(shown, '/x/one.uilayout.json', 'and on the screen')
  n, layout = #added, '/x/late.uilayout.json'
  for _ = 1, 20 do run(0.5) core.barThere(true) end
  h.eq(#added, n + 1) h.eq(added[#added], '/x/late.uilayout.json')
  core.barThere(false) for _ = 1, 24 do run(0.5) core.barThere(true) end
  h.eq(#added, n + 1, 'once for each')
  ui_appLayouts = nil
end

function T.aServerWithoutThePlugin()
  net.on, net.out = true, {}
  run(60)
  h.eq(core.session.status, 'no plugin') h.eq(#out('rtHello'), 8)
  assert(S.lastMessage():find('plugin'), 'said so')
  h.eq(S.files['/temp/beamngFishing/session.json'].status, 'no plugin')
  alone()
end

function T.anotherVersion()
  net.on = true
  run(0.1)
  net.handlers.rtWelcome('{"v":3,"you":4}')
  h.eq(core.session.status, 'other version')
  net.out = {}
  run(2)
  h.eq(#net.out, 0)
  alone()
end

function T.theRodIsTold()
  join()
  net.out = {}
  run(4)
  local idle = #out('rtPose')
  assert(idle >= 1 and idle <= 3, 'the rod away: hardly a word, ' .. idle)
  core.toggleRod()
  net.out = {}
  run(2)
  local n = #out('rtPose')
  assert(n >= 9 and n <= 11, 'five a second: ' .. n)
  local head, body = out('rtPose')[n]:match('^([^|]*)|(.*)$')
  assert(head:match('^0,%-?%d+,%-?%d+$'), head)
  local t = json.decode(body)
  h.eq(t.r, 'starter') h.eq(t.e, 'penny') h.eq(t.h, 2, 'ready')
  core.toggleRod()
  net.out = {}
  run(0.3)
  h.eq(json.decode(out('rtPose')[1]:match('|(.*)$')).h, 1, 'put away: said at once')
  alone()
end

-- Bo, 6 m to the north, fighting a pike.
local function bo(s, x)
  return '7|' .. json.encode({ s = s, h = 8, p = { 0, x or 0, 600, 160 }, y = 0, l = -100, r = 'titan', e = 'titan', a = 700, b = 60, w = 60,
    f = { 'fish', 200, 1100, -160, 60 }, c = { 'pike', 90, 0, 0, 100, 0, 0, 0, 100 } })
end

function T.theOtherIsDrawn()
  join()
  net.handlers.rtPose(bo(1000))
  run(0.2)
  net.handlers.rtPose(bo(1200))
  run(0.5)
  local n = shapes()
  h.eq(n.rod_titan_base, 1) h.eq(n.reel_titan_crank, 1) h.eq(n.hand_right, 1) h.eq(n.fish_pike, 1)
  net.handlers.rtGone('7')
  run(0.1)
  h.eq(shapes().rod_titan_base, nil, 'gone when they leave')
  alone()
end

function T.withYourOwnRodOutToo()
  join()
  core.toggleRod()
  for k = 0, 5 do net.handlers.rtPose(bo(1000 + 200 * k)) run(0.2) end
  local n = shapes()
  h.eq(n.rod_titan_base, 1) h.eq(n.rod_starter_base, 1, 'yours beside theirs')
  core.toggleRod()
  run(0.1)
  h.eq(shapes().rod_starter_base, nil) h.eq(shapes().rod_titan_base, 1)
  alone()
  h.eq(shapes().rod_titan_base, nil, 'the server left: nobody')
end

function T.theirThings()
  join()
  net.handlers.rtThings('{"from":7,"add":[{"k":5,"w":["thing","cooler",0],"p":[0,100,400,20],"d":[0,100,0,0,0,100]},{"k":6,"w":["rod","cat","ox"],"p":[0,0,300,5],"d":[100,0,0,0,0,100]},{"k":9,"w":["thing","../x",0],"p":[0,0,300,5],"d":[100,0,0,0,0,100]}]}')
  run(0.1)
  local n = shapes()
  h.eq(n.cooler, 1) h.eq(n.stow_rod_cat, 1) h.eq(n.stow_reel_ox, 1)
  net.handlers.rtThings('{"from":7,"gone":[5]}')
  run(0.1)
  h.eq(shapes().cooler, nil)
  net.handlers.rtThings('{"from":4,"add":[{"k":5,"w":["thing","cooler",0],"p":[0,100,400,20],"d":[0,100,0,0,0,100]}]}')
  run(0.1)
  h.eq(shapes().cooler, nil, 'your own, echoed: not drawn')
  alone()
end

function T.rubbishFromTheServer()
  join()
  for _, name in ipairs({ 'rtWelcome', 'rtJoined', 'rtPose', 'rtThings', 'rtGone' }) do
    for _, text in ipairs({ '', '{', '[]', '7|', '7|{}', '{"from":7}', '{"from":7,"add":[[],{},3]}', 'null' }) do net.handlers[name](text) end
  end
  run(0.2)
  alone()
end

function T.itemsStayOutOfBeamMP()
  local told = {}
  MPVehicleGE = { onVehicleSpawned = function(id) told[#told + 1] = id end }
  local updated = 0
  local ext = extensions
  extensions = setmetatable({ hookUpdate = function(name) h.eq(name, 'onVehicleSpawned') updated = updated + 1 end }, { __index = ext })
  local was = be.getObjectByID
  be.getObjectByID = function(_, id) return { getJBeamFilename = function() return id == 5 and 'bfish_item' or 'pickup' end } end
  local before = MPVehicleGE.onVehicleSpawned
  join()
  MPVehicleGE.onVehicleSpawned(5)
  MPVehicleGE.onVehicleSpawned(6)
  h.eq(#told, 1) h.eq(told[1], 6) h.eq(updated, 1)
  core.session.letIn()
  h.eq(MPVehicleGE.onVehicleSpawned, before, 'put back')
  alone()
  be.getObjectByID, extensions, MPVehicleGE = was, ext, nil
end

-- BeamMP as it is (4.23.2): one note for "the next one is somebody else's". Loading takes a second, and you get out meanwhile.
function T.twoGetOutAtOnce()
  local sent, remote, objects, during = {}, false, {}, nil
  local wasGe, wasSpawn, wasGet = rawget(_G, 'MPVehicleGE'), rawget(_G, 'spawn'), be.getObjectByID
  MPVehicleGE = { onVehicleSpawned = function(id)
    if not remote then sent[#sent + 1] = id end
    remote = false
  end }
  be.getObjectByID = function(_, id) return objects[id] end
  local nextId = 100
  spawn = { spawnVehicle = function(model, _, _, _, o)
    nextId = nextId + 1
    local id, name = nextId, o.vehicleName or 'clone'
    for _, x in pairs(objects) do if x.name == name then name = 'clone' .. id end end
    o.vehicleName = name
    objects[id] = { name = name, getField = function(s) return s.name end, getJBeamFilename = function() return model end }
    local d = during
    during = nil
    if d then d() end                                  -- (the keys are listened to while it loads)
    if model == 'broken' then error('no such model') end
    MPVehicleGE.onVehicleSpawned(id)
    return id
  end }
  local before = spawn.spawnVehicle
  local function theirs(model) remote = true return spawn.spawnVehicle(model or 'unicycle', nil, nil, nil, { vehicleName = 'multiplayerVehicle' }) end
  local mine
  local function getOut() mine = spawn.spawnVehicle('unicycle', nil, nil, nil, {}) end
  join()
  theirs() h.eq(#sent, 0, 'theirs alone')
  getOut() h.eq(#sent, 1) h.eq(sent[1], mine, 'yours alone')
  during = getOut
  local his = theirs()
  h.eq(#sent, 2, 'one of the two') h.eq(sent[2], mine, 'yours, not theirs') assert(his ~= mine)
  during = function() getOut() objects[mine] = nil end -- (and back in the car at once)
  theirs() h.eq(#sent, 2, 'gone again: not told of')
  during = function() spawn.spawnVehicle('bfish_item', nil, nil, nil, {}) end
  theirs() h.eq(#sent, 2, 'a thing of yours put down meanwhile is nobody\'s business')
  during = getOut
  h.eq(pcall(theirs, 'broken'), false, 'an error stays one')
  remote = false
  getOut() h.eq(sent[#sent], mine, 'and nothing waits for ever')
  core.session.letIn()
  h.eq(spawn.spawnVehicle, before, 'put back')
  alone()
  MPVehicleGE, spawn, be.getObjectByID = wasGe, wasSpawn, wasGet
end

-- The copy of the mod swapped from within a frame (swap.lua, joining from a map): the game calls the old one's onUpdate once more
-- after it was unloaded. And BeamMP's list of handlers, as it is (4.23): a second one of a name, where there is only that one, is
-- put beside the first. Together they made two anglers of one, and two fish.
function T.theOldCopyStaysGone()
  local on, off = AddEventHandler, RemoveEventHandler
  local list = {}
  AddEventHandler = function(name, fn, source)
    local calls = list[name] or {}
    list[name] = calls
    for i, c in ipairs(calls) do
      if c.source == source then
        calls[i] = calls[#calls]
        if #calls > 1 then calls[#calls] = nil end
        break
      end
    end
    calls[#calls + 1] = { source = source, fn = fn }
  end
  RemoveEventHandler = function(name, source)
    for i, c in ipairs(list[name] or {}) do if c.source == source then table.remove(list[name], i) return end end
    error('none of that name: BeamMP writes an error')
  end
  beamngFishingHandlers = nil
  local function load()
    for k in pairs(package.loaded) do if type(k) == 'string' and k:match('^beamngFishing/') then package.loaded[k] = nil end end
    local c = require('beamngFishing/core')
    c.onExtensionLoaded()
    return c
  end
  local kept = {}
  for k, v in pairs(package.loaded) do if type(k) == 'string' and k:match('^beamngFishing/') then kept[k] = v end end
  net.on = true
  local a = load()
  local update, render = a.onUpdate, a.onPreRender
  update(1 / 60, 1 / 60)
  h.eq(#list.rtHand, 1)
  a.onExtensionUnloaded()
  h.eq(#list.rtHand, 0) h.eq(a.onUpdate, nil, 'no hook of its left')
  local b = load()
  update(1 / 60, 1 / 60)
  h.eq(#list.rtHand, 0, 'dead is dead')
  b.onUpdate(1 / 60, 1 / 60)
  h.eq(#list.rtHand, 1) assert(render)
  -- and should another copy have left its own there all the same
  local c = load()
  c.onUpdate(1 / 60, 1 / 60)
  for name, calls in pairs(list) do h.eq(#calls, 1, name) end
  net.on = false
  c.onUpdate(1 / 60, 1 / 60)
  for name, calls in pairs(list) do h.eq(#calls, 0, name) end
  for k in pairs(package.loaded) do if type(k) == 'string' and k:match('^beamngFishing/') then package.loaded[k] = nil end end
  for k, v in pairs(kept) do package.loaded[k] = v end
  AddEventHandler, RemoveEventHandler, beamngFishingHandlers = on, off, nil
end

return T
