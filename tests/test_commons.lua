-- The road two of you are on (trip/shared.lua, commons.lua, notebook.lua, twice, and the real server/RodTrip/road.lua between them): what one takes is in one game and one only, whatever breaks on the way.
require('stubs')
local h = require('helpers')
local json = require('json')
local T = {}

local function deepcopy(t) if type(t) ~= 'table' then return t end local o = {} for k, v in pairs(t) do o[deepcopy(k)] = deepcopy(v) end return o end

local now, disk, on, people = 0, {}, {}, {}
local real = { io = io, os = os, print = print }

local function asServer(fn, ...)
  local io2 = { open = function(path, m)
    if m == 'rb' then return disk[path] and { read = function() return disk[path] end, close = function() return true end } or nil end
    if m == 'wb' then disk[path] = '' end
    return { write = function(_, t) disk[path] = (disk[path] or '') .. t return true end, close = function() return true end }
  end }
  local os2 = setmetatable({ remove = function(p) disk[p] = nil return true end, rename = function(a, b) disk[b], disk[a] = disk[a], nil return true end }, { __index = real.os })
  local mp, util = MP, Util
  MP = { CreateTimer = function() return { GetCurrent = function() return now end } end, RegisterEvent = function(e, f) on[e] = f end, GetPlayerName = function(id) return people[id].name end,
    TriggerClientEvent = function(id, _, text) local p = people[id] if p and p.line then p.mail[#p.mail + 1] = text end return true end }
  Util = { JsonEncode = json.encode, JsonDecode = json.decode }
  io, os, print = io2, os2, function() end
  local ok, err = pcall(fn, ...)
  io, os, print, MP, Util = real.io, real.os, real.print, mp, util
  assert(ok, err)
end
local function server() on = {} asServer(function() assert(loadfile(ROOT .. '/server/RodTrip/road.lua'))() end) end

-- One game: its file, its things (a list of { rec }), its word on the server.
local OURS = { 'beamngFishing/trip/shared', 'beamngFishing/trip/commons', 'beamngFishing/trip/notebook', 'beamngFishing/trip/friends' }
local function player(id, name)
  local p = { id = id, name = name, line = false, mail = {}, pos = vec3(id * 6000, 0, 0), files = {}, words = {}, said = {}, gone = {}, lost = nil }
  people[id] = p
  function p.boot()                                    -- (the game started: only what's in its files is left)
    for _, m in ipairs(OURS) do package.loaded[m] = nil end
    p.shared = require('beamngFishing/trip/shared')
    p.commons = p.shared.commons
    for _, m in ipairs(OURS) do package.loaded[m] = nil end
    p.on, p.next = nil, nil
    local mode = { blind = function() return false end, new = function() return { things = {}, how = {}, areas = { career = {}, world = {} } } end }
    function mode.current() return p.on end
    function mode.saved() return deepcopy(p.files[mode.with or '']) end
    function mode.write(t) p.files[mode.with] = deepcopy(t) return true end
    function mode.save() if p.on then return mode.write(p.on) end end
    function mode.touch() end
    function mode.stop() mode.save() p.on = nil end
    function mode.open(t, first) p.next = function() first() p.on = t end end
    local function tagged(tid, rid) local l = (p.on or p.held()).things for i = #l, 1, -1 do if l[i].tid == tid then if rid then table.remove(l, i) else l[i].tid = nil end end end end
    p.held = function() return select(2, p.shared._book()) end
    local career = { struck = function(t) tagged(t, true) end, untag = function(t) tagged(t, false) end }
    local world = { gone = function(f) p.gone[f] = true end, shared = function() end }
    p.shared.setup({ mode = mode, fire = function(text) if p.line and not (p.lost and p.lost(text)) then asServer(_G[on.rtRoad], id, text) end end, online = function() return p.line end, level = function() return 'utah' end,
      how = function() return {} end, say = function(t) p.said[#p.said + 1] = t end, rand = math.random, place = function(x) x.rec.tid = nil table.insert(p.on.things, x.rec) return true end, strike = function() end,
      friends = function() return {} end, player = function() return { pos = p.pos } end, places = function() return { { name = 'The mill', pos = vec3(0, 0, 0) }, { name = 'The dam', pos = vec3(9000, 0, 0) } } end, promise = function() end, area = function(n) return setmetatable(n == 'career' and career or world, { __index = function() return function() end end }) end, road = function() return true end,
      hour = function() return 9 end, setHour = function() end, DAY_S = 2880, BEGIN_H = 9, onFoot = function() end })
  end
  function p.leave() p.line = false p.step() asServer(_G[on.onPlayerDisconnect], id) p.mail = {} end
  function p.step()
    jsonReadFile, jsonWriteFile = function(path) return p.words[path] end, function(path, t) p.words[path] = t return true end      -- (each game's own disk)
    local l = p.mail
    p.mail = {}
    for _, text in ipairs(l) do p.shared.hear(text) end
    if p.next then p.next() p.next = nil end
    p.shared.update(0.1, now, { walking = true }, function() return p.on == nil end)
  end
  -- (a thing off the ground into your hands, as world.lua says it)
  function p.take(f) local rec = { kind = 'camp', id = 'wood', f = f } table.insert(p.on.things, rec) p.commons.took('t:' .. f, { kind = 'gear', rec = rec }) end
  function p.has(f) local n = 0 for _, r in ipairs((p.on or p.files[next(p.files)]).things) do if r.f == f then n = n + 1 end end return n end
  p.boot()
  return p
end
local ann, bo
local function live(s) for _ = 1, s * 10 do now = now + 0.1 ann.step() bo.step() end end
local function join(p, hard) p.line = true live(3.5) h.eq(p.shared.go(hard), true) live(3) h.eq(p.shared.state, 'on') end

local clockhp = os.clockhp
local function begin()
  os.clockhp = function() return now end
  now, disk, people = 0, {}, {}
  jsonEncode, jsonDecode = json.encode, json.decode
  server()
  ann, bo = player(0, 'Ann'), player(1, 'Bo')
  join(ann, 'fair') join(bo)
end
local old = { jsonEncode, jsonDecode, jsonReadFile, jsonWriteFile }
local function done() os.clockhp = clockhp jsonEncode, jsonDecode, jsonReadFile, jsonWriteFile = unpack(old) end

function T.oneTakesTheOtherSeesItGo()
  begin()
  h.eq(ann.shared.commons.me(), 1) h.eq(bo.shared.commons.me(), 2) h.eq(bo.shared.offer.road, true) h.eq(ann.commons.others()[2], 'Bo') h.eq(bo.commons.others()[1], 'Ann')
  ann.take('x') live(1)
  h.eq(ann.has('x'), 1) h.eq(ann.on.things[1].tid, nil, 'all hers') h.eq(next(ann.on.asked), nil) h.eq(bo.gone.x, true)
  bo.take('x') live(1)
  h.eq(bo.has('x'), 0, 'too late') h.eq(bo.said[#bo.said], 'Already taken') h.eq(ann.has('x'), 1)
  done()
end

function T.bothAtOnce()
  begin()
  for i = 1, 20 do ann.take('y' .. i) bo.take('y' .. i) live(0.5) h.eq(ann.has('y' .. i) + bo.has('y' .. i), 1, 'one of them has it') end
  done()
end

-- The line goes in the middle of it: before the server heard, after it heard and before its answer came; and a game goes down before it had written anything.
function T.brokenOnTheWay()
  begin()
  ann.lost = function(text) return text:find('"take"') ~= nil end
  ann.take('a') live(0.5) h.eq(bo.gone.a, nil, 'the server never heard')
  ann.leave() ann.lost = nil
  join(ann) live(1)
  h.eq(ann.has('a'), 1) h.eq(bo.gone.a, true, 'asked again') h.eq(next(ann.on.asked), nil)

  ann.take('b') ann.leave()                            -- (heard, the answer never came)
  h.eq(ann.has('b'), 1)
  join(ann) live(1)
  h.eq(ann.has('b'), 1, 'not twice') h.eq(ann.on.things[#ann.on.things].tid, nil)

  ann.take('c')                                        -- (and the game dies with it in its hands)
  local files = deepcopy(ann.files)
  ann.line = false asServer(_G[on.onPlayerDisconnect], 0) ann.mail = {}
  ann.boot() ann.files = files
  live(1)
  join(ann) live(3)
  h.eq(ann.has('c'), 1, 'at her feet') h.eq(ann.has('a'), 1) h.eq(ann.has('b'), 1) h.eq(bo.has('c'), 0)

  -- she had it, the line went before the server heard, and Bo takes it meanwhile: his
  ann.lost = function(text) return text:find('"take"') ~= nil end
  ann.take('d') ann.leave() ann.lost = nil
  bo.take('d') live(1)
  join(ann) live(1)
  h.eq(ann.has('d') + bo.has('d'), 1) h.eq(bo.has('d'), 1)
  done()
end

-- Where the others are is said, in words: to whoever looks at the start window, when somebody comes, and as they go.
function T.whereEverybodyIs()
  begin()
  local f = ann.shared.friends.list()
  h.eq(#f, 1) h.eq(f[1].name, 'Bo') h.eq(f[1].text, 'The dam · 6 km') h.eq(f[1].on, true)
  h.eq(ann.said[#ann.said], 'Bo is on the road: The dam · 6 km')
  h.eq(bo.shared.friends.list()[1].text, 'The mill · 6 km')
  bo.pos = vec3(200, 0, 0) live(16)
  h.eq(ann.shared.friends.list()[1].text, 'The mill · 200 m', 'told as he goes')
  bo.leave() live(1)
  h.eq(ann.said[#ann.said], 'Bo has left the road')
  live(1) h.eq(#ann.shared.friends.list(), 0)
  local F = ann.shared.friends
  h.eq(F.words('Wallerstein, Germany', 5700), 'Wallerstein, Germany · 5.7 km') h.eq(F.words(nil, 612000), '612 km') h.eq(F.words(nil, nil), 'Place unknown') h.eq(F.words('X', 4), 'X · here') h.eq(F.words('X', nil), 'X')
  done()
end

-- Start over: nothing happens till all who are on the road say so, within a minute; the old road's file is kept, and each player's own too.
function T.startOverTogether()
  begin()
  ann.take('x') live(1)
  local was = bo.shared._book().book
  ann.commons.over() live(1)
  h.eq(bo.commons.overView().asks, 'Ann') h.eq(ann.commons.overView().waits, 'Bo') h.eq(bo.said[#bo.said], 'Ann wants to start over: phone (K), Road')
  h.eq(ann.shared.state, 'on') h.eq(bo.shared.state, 'on', 'one alone ends nothing')
  live(61)
  h.eq(bo.commons.overView().asks, nil, 'forgotten') h.eq(ann.commons.overView().waits, nil)
  bo.commons.over() live(1)
  h.eq(ann.shared.state, 'on', 'nobody agrees to a wish from a while ago') h.eq(ann.commons.overView().asks, 'Bo')
  ann.commons.over() live(1)
  h.eq(ann.on, nil) h.eq(bo.on, nil, 'both off it')
  h.eq(disk['RodTripRoads/utah.log'], nil)
  local kept = 0
  for path in pairs(disk) do if path:find('utah_%w+%.log$') then kept = kept + 1 end end
  h.eq(kept, 1, 'set aside, not deleted') h.eq(ann.has('x'), 1, "hers is in her own game's file still")
  live(5)
  h.eq(ann.shared.offer.road, false, 'and a new one may begin') h.eq(was ~= nil, true)
  join(bo, 'hard') join(ann)
  h.eq(ann.on.with, bo.on.with) h.eq(#ann.on.things, 0, 'another road')
  -- somebody who has been on it and isn't here is named in the question
  bo.leave() live(1)
  h.eq(ann.commons.overView().away, 'Bo')
  done()
end

return T
