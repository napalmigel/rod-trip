-- The road's notebook, both halves together: the real plugin (server/RodTrip/road.lua) with a stand-in for BeamMP's server and its disk, and games with things, a file of their own and a line that breaks
-- (trip/notebook.lua). What must never fail: what's yours comes back, whole and once, whatever happens.
local h = require('helpers')
local json = require('json')
local notebook = require('beamngFishing/trip/notebook')
local T = {}

local function copy(t) if type(t) ~= 'table' then return t end local o = {} for k, v in pairs(t) do o[k] = copy(v) end return o end

-- A small dice of its own: the same story for the same seed.
local function dice(seed)
  local s = seed * 7919 + 17
  return function(n)
    s = (s * 16807) % 2147483647
    return n and 1 + s % n or s / 2147483647
  end
end

-- The server and its players. disk: path -> text; what a line carries is in order, and gone when the line breaks.
local function world(roll)
  local w = { now = 0, disk = {}, games = {}, line = {}, told = {} }
  function w.start()                                       -- (the server's program begins: it knows what's on its disk)
    w.on = {}
    MP = { CreateTimer = function() return { GetCurrent = function() return w.now end } end, RegisterEvent = function(e, fn) w.on[e] = fn end, GetPlayerName = function(pid) return 'P' .. pid end,
      TriggerClientEvent = function(pid, name, text)
        assert(name == 'rtRoad' and type(text) == 'string')
        if w.line[pid] then table.insert(w.line[pid].down, text) end
        return true
      end }
    Util = { JsonEncode = json.encode, JsonDecode = json.decode }
    FS = { CreateDirectory = function() end }
    local io_, os_, print_, random = io, os, print, math.random
    io = { open = function(path, mode)
      if mode == 'rb' then
        if not w.disk[path] then return nil end
        return { read = function() return w.disk[path] end, close = function() return true end }
      end
      if w.full then return nil end
      if mode == 'wb' then w.disk[path] = '' end
      return { write = function(_, s) w.disk[path] = (w.disk[path] or '') .. s return true end, close = function() return true end }
    end }
    os = setmetatable({ time = function() return 1766600000 + math.floor(w.now) end, remove = function(p) w.disk[p] = nil return true end,
      rename = function(a, b) w.disk[b], w.disk[a] = w.disk[a], nil return true end }, { __index = os_ })
    math.random = function(a, b) return a + math.floor(roll() * (b - a + 1)) end
    print = function() end
    assert(loadfile(ROOT .. '/server/RodTrip/road.lua'))()
    -- (they stay this server's: its file works are called later)
    print, math.random = print_, random
    w.io, w.os = io, os
    io, os = io_, os_
  end
  function w.fire(event, pid, text)
    local io_, os_, print_ = io, os, print
    io, os, print = w.io, w.os, function() end
    local ok, err = pcall(_G[w.on[event]], pid, text)
    io, os, print = io_, os_, print_
    assert(ok, err)
  end
  -- (the server's program ends, however: every line with it. torn: in the middle of writing one that nobody has been told of)
  function w.crash(torn)
    for _, g in pairs(w.games) do g.cut() end
    if torn then
      for p, s in pairs(w.disk) do if p:find('%.log$') then w.disk[p] = s .. '{"o":"move","m":"m9' end end
    end
    w.start()
  end
  w.start()
  return w
end

-- A game: mem (what's true while it runs) and file (what's true after a crash). Its things: name -> what.
local pids = 0
local function game(w, name, rand)
  local g = { name = name, mem = nil, file = {}, promised = {}, notes = {}, fails = false }
  local token = notebook.token(rand)
  local function begin()
    g.promised, g.road = {}, nil
    g.book = notebook.new(token, {
      send = function(t) if g.pid then table.insert(w.line[g.pid].up, json.encode(t)) end end,
      open = function(id)
        if g.id ~= id then g.mem = copy(g.file[id]) or { things = {}, book = {} } end      -- (the game went on while the line was dead: what's in it counts, not the file)
        g.id = id
        return g.mem.book
      end,
      save = function()
        if g.fails or not g.mem then return false end
        g.file[g.id] = copy(g.mem)
        return true
      end,
      add = function(x) assert(not g.mem.things[x.name], name .. ' has two of ' .. x.name) g.mem.things[x.name] = x return x.name end,
      strike = function(id) g.mem.things[id], g.promised[id] = nil, nil end,
      promise = function(id, is) g.promised[id] = is or nil end,
      note = function(k, n) g.notes[k] = n end,
      road = function(r) g.road = r or false end,
      who = function() end, why = function(what) g.trouble = what end })
  end
  begin()
  function g.join()
    assert(not g.pid)
    pids = pids + 1
    g.pid = pids
    w.line[g.pid] = { up = {}, down = {} }
    g.book:hello('utah')
  end
  function g.cut()                                         -- (the line breaks: what was on it is gone. The server hears of it, sooner or later)
    if not g.pid then return end
    local pid = g.pid
    w.line[pid], g.pid = nil, nil
    g.book:gone()
    return pid
  end
  function g.crash()                                       -- (the game ends without a word: only its file is left)
    g.cut()
    g.mem, g.id = nil, nil
    begin()
  end
  w.games[#w.games + 1] = g
  return g
end

-- One line gets through, up or down, of whichever player. False: there was none.
local function step(w, roll)
  local list = {}
  for i = 1, #w.games do
    local g = w.games[i]
    if g.pid then
      if #w.line[g.pid].up > 0 then list[#list + 1] = { g, 'up' } end
      if #w.line[g.pid].down > 0 then list[#list + 1] = { g, 'down' } end
    end
  end
  if #list == 0 then return false end
  local e = list[roll(#list)]
  local g, q = e[1], w.line[e[1].pid]
  if e[2] == 'up' then w.fire('rtRoad', g.pid, table.remove(q.up, 1)) else g.book:hear(json.decode(table.remove(q.down, 1))) end
  w.now = w.now + 0.05
  return true
end
local function quiet(w, roll, secs)
  for _ = 1, (secs or 30) * 5 do
    while step(w, roll) do end
    w.now = w.now + 0.2
    for _, g in ipairs(w.games) do if g.pid then g.book:update(w.now) end end
  end
  while step(w, roll) do end
end

function T.oneBeginsOneJoins()
  local roll = dice(1)
  local w = world(roll)
  local a, b = game(w, 'a', roll), game(w, 'b', roll)
  a.join() quiet(w, roll, 1)
  h.eq(a.road, false, 'nobody has begun one') h.eq(a.book.state, 'none')
  a.book:begin({ hard = 'fair', seed = 7 }) quiet(w, roll, 1)
  h.eq(a.road.how.seed, 7) h.eq(a.book.state, 'here')
  local plan, done = {}, nil
  for i = 1, 40 do plan[i] = { k = 'w:' .. i, v = { model = 'covet', at = { i, 2, 3 }, pad = ('x'):rep(700) } } end
  a.book:plan(plan, function(v) return #json.encode(v) end, function(ok) done = ok end) quiet(w, roll, 1)
  h.eq(done, true, 'written, in several messages')
  b.join() quiet(w, roll, 1)
  h.eq(b.road.id, a.road.id) h.eq(b.road.you, 2)
  for i = 1, 40 do h.eq(b.book:note('w:' .. i).v.at[1], i) end
  -- who comes with a plan of their own changes nothing
  b.book:begin({ hard = 'hard', seed = 8 })
  b.book:plan({ { k = 'w:1', v = { model = 'other' } } }, function() return 10 end) quiet(w, roll, 1)
  h.eq(a.book:note('w:1').v.model, 'covet') h.eq(a.road.how.seed, 7)
end

function T.whoIsFirst()
  local roll = dice(2)
  local w = world(roll)
  local a, b = game(w, 'a', roll), game(w, 'b', roll)
  a.join() quiet(w, roll, 1) a.book:begin({}) b.join() quiet(w, roll, 1)
  -- both reach for it in the same moment
  local got = {}
  a.book:take('gone:f1', { name = 'f1' }, function(ok) got.a = ok == true end)
  b.book:take('gone:f1', { name = 'f1' }, function(ok) got.b = ok == true end)
  quiet(w, roll, 1)
  assert(got.a ~= got.b, 'one of them') h.eq((a.mem.things.f1 ~= nil), got.a) h.eq((b.mem.things.f1 ~= nil), got.b)
  h.eq(a.book:note('gone:f1').by, b.book:note('gone:f1').by, 'and both know whose it is')
  -- a line both write over: the second one is told what's there
  local now
  a.book:put('hour', 8, function() end) quiet(w, roll, 1)
  a.book:put('hour', 9, function() end) b.book:put('hour', 10, function(ok, n) now = ok or n end) quiet(w, roll, 1)
  h.eq(a.book:note('hour').v, b.book:note('hour').v) h.eq(a.book:note('hour').ver, 2) assert(now)
end

function T.fromHandToHandAndTheGiversGameDies()
  local roll = dice(3)
  local w = world(roll)
  local a, b = game(w, 'a', roll), game(w, 'b', roll)
  a.join() quiet(w, roll, 1) a.book:begin({}) b.join() quiet(w, roll, 1)
  a.book:take('gone:f1', { name = 'f1', cond = 0.6 }) quiet(w, roll, 1)
  a.book:give(2, 'f1', a.mem.things.f1)
  h.eq(a.promised.f1, true, 'nobody may use it now')
  w.fire('rtRoad', a.pid, table.remove(w.line[a.pid].up, 1))
  a.crash()                                                -- (it had just been said)
  quiet(w, roll, 1)
  h.eq(b.mem.things.f1.cond, 0.6, 'it is his') h.eq(a.file[a.road == nil and next(a.file)].things.f1 ~= nil, true, "the giver's file doesn't know yet")
  a.join() quiet(w, roll, 1)
  h.eq(a.mem.things.f1, nil, 'told at the next hello') h.eq(next(a.promised), nil)
end

-- I give you a thing and you give it back, and my game hears of it all at once, twice over: it's still mine.
function T.thereAndBackAgain()
  local roll = dice(6)
  local w = world(roll)
  local a, b = game(w, 'a', roll), game(w, 'b', roll)
  a.join() quiet(w, roll, 1) a.book:begin({}) b.join() quiet(w, roll, 1)
  a.book:take('gone:f1', { name = 'f1' }) quiet(w, roll, 1)
  a.book:give(2, 'f1', a.mem.things.f1) w.fire('rtRoad', a.pid, table.remove(w.line[a.pid].up, 1))
  a.cut() quiet(w, roll, 1)
  h.eq(b.mem.things.f1 ~= nil, true)
  a.join() while #w.line[a.pid].up > 0 do w.fire('rtRoad', a.pid, table.remove(w.line[a.pid].up, 1)) end       -- (here again, but nothing has reached it yet)
  b.book:give(1, 'f1', b.mem.things.f1) while #w.line[b.pid].up > 0 do w.fire('rtRoad', b.pid, table.remove(w.line[b.pid].up, 1)) end
  a.crash() a.join() quiet(w, roll, 1)
  h.eq(a.mem.things.f1 ~= nil, true) h.eq(b.mem.things.f1, nil)
  -- 'gone' comes once more, for the first of the two moves: it strikes nothing now
  a.book.book.struck.m9 = true a.book:hear({ o = 'gone', m = 'm9', id = 'f1' })
  h.eq(a.mem.things.f1 ~= nil, true)
  -- and it can go to the same one again
  a.book:give(2, 'f1', a.mem.things.f1) quiet(w, roll, 1)
  h.eq(a.mem.things.f1, nil) h.eq(b.mem.things.f1 ~= nil, true)
end

-- What has just come is passed on only when it's all yours: a crash would bring it back, and the other would have it as well.
function T.firstMineThenYours()
  local roll = dice(8)
  local w = world(roll)
  local a, b = game(w, 'a', roll), game(w, 'b', roll)
  a.join() quiet(w, roll, 1) a.book:begin({}) b.join() quiet(w, roll, 1)
  a.fails = true
  a.book:take('gone:f1', { name = 'f1' }) quiet(w, roll, 1)
  h.eq(a.mem.things.f1 ~= nil, true) h.eq(a.book:give(2, 'f1', a.mem.things.f1), false, 'a moment') h.eq(a.promised.f1, nil)
  a.fails = false quiet(w, roll, 6)
  h.eq(a.book:settled('f1'), true) h.eq(a.book:give(2, 'f1', a.mem.things.f1), true) quiet(w, roll, 1)
  h.eq(b.mem.things.f1 ~= nil, true)
end

function T.aFullDiskIsNoReasonToForget()
  local roll = dice(4)
  local w = world(roll)
  local a = game(w, 'a', roll)
  a.join() quiet(w, roll, 1) a.book:begin({}) quiet(w, roll, 1)
  -- the player's own: nothing is said while it can't be written, and it's tried again
  a.fails = true
  a.book:take('gone:f1', { name = 'f1' }) quiet(w, roll, 2)
  a.crash()
  a.fails = false
  a.join() quiet(w, roll, 1)
  h.eq(a.mem.things.f1 ~= nil, true)
  -- the server's: it says so, and gives nothing away that it can't remember
  w.full = true
  local ok = 'none'
  a.book:take('gone:f2', { name = 'f2' }, function(x) ok = x end) quiet(w, roll, 1)
  h.eq(ok, nil) h.eq(a.mem.things.f2, nil)
  local b = game(w, 'b', roll)
  b.join() quiet(w, roll, 1)
  h.eq(b.trouble, 'broken')
end

function T.nobodyElseGetsIt()
  local roll = dice(5)
  local w = world(roll)
  local a, b = game(w, 'a', roll), game(w, 'b', roll)
  a.join() quiet(w, roll, 1) a.book:begin({}) b.join() quiet(w, roll, 1)
  a.book:take('gone:f1', { name = 'f1' }) while #w.line[a.pid].up > 0 do step(w, roll) end
  -- b says it has it, or that it was never a's: nothing comes of it. And no token ever leaves the server but its owner's
  local m = json.decode(w.line[a.pid].down[#w.line[a.pid].down])
  w.fire('rtRoad', b.pid, json.encode({ o = 'kept', m = m.m })) w.fire('rtRoad', b.pid, json.encode({ o = 'struck', m = m.m }))
  a.crash() a.join() quiet(w, roll, 1)
  h.eq(a.mem.things.f1 ~= nil, true)
  for _, l in pairs(w.line) do for _, t in ipairs(l.down) do assert(not t:find('token')) end end
  for _, bad in ipairs({ '', '[]', '{"o":"take"}', '{"o":"put","k":"a b","v":1}', '{"o":"nonsense"}', '{"o":"give","to":1,"id":"x","x":{}}', 'null', ('x'):rep(17000) }) do w.fire('rtRoad', b.pid, bad) end
end

-- The one that counts. Things lie on a road, three players take them, hand them on, and everything breaks: games die, lines are cut, files can't be written, the server falls over in the middle of a line.
-- Then all is calm, and everything is there: each thing once, on the road or with one of them, and in that one's file.
local function story(seed, steps)
  local roll = dice(seed)
  local w = world(roll)
  local G = { game(w, 'a', roll), game(w, 'b', roll), game(w, 'c', roll) }
  G[1].join() quiet(w, roll, 1) G[1].book:begin({ seed = seed })
  local THINGS = 24
  local plan = {}
  for i = 1, THINGS do plan[i] = { k = 'f:' .. i, v = { name = 'f' .. i, cond = i } } end
  quiet(w, roll, 1) G[1].book:plan(plan, function() return 40 end) quiet(w, roll, 1)
  local count = { taken = 0, given = 0, crash = 0, cut = 0, server = 0 }
  for _ = 1, steps do
    local g, what = G[roll(3)], roll(100)
    if what <= 64 then step(w, roll)
    elseif what <= 74 and g.pid and g.book.state == 'here' then
      local i = roll(THINGS)
      local n = g.book:note('f:' .. i)
      if n and g.book:take('gone:f' .. i, copy(n.v)) then count.taken = count.taken + 1 end
    elseif what <= 86 and g.pid and g.book.state == 'here' then
      local mine = {}
      for id in pairs(g.mem.things) do if not g.promised[id] then mine[#mine + 1] = id end end
      table.sort(mine)
      if #mine > 0 then
        local id = mine[roll(#mine)]
        if g.book:give(roll(3), id .. '', copy(g.mem.things[id])) then count.given = count.given + 1 end
      end
    elseif what == 87 then if g.pid then g.crash() count.crash = count.crash + 1 end
    elseif what == 88 then
      local pid = g.cut()
      if pid then count.cut = count.cut + 1 if roll(2) == 1 then w.fire('onPlayerDisconnect', pid) end end
    elseif what <= 95 then if not g.pid then g.join() end
    elseif what == 96 then if roll(3) == 1 then w.crash(roll(2) == 1) count.server = count.server + 1 end
    elseif what == 97 then g.fails = not g.fails
    elseif what == 98 and g.mem and not g.fails then g.file[g.id] = copy(g.mem)      -- (saved as ever, whenever)
    else
      w.now = w.now + 1
      for _, x in ipairs(G) do if x.pid then x.book:update(w.now) end end
    end
  end
  for _, g in ipairs(G) do g.fails = false if not g.pid then g.join() end end
  quiet(w, roll, 40)
  local id = G[1].book.reading.id
  local lost, twice, there = {}, {}, 0
  for i = 1, THINGS do
    local n, who = 0, {}
    for _, g in ipairs(G) do
      if g.mem.things['f' .. i] then n = n + 1 who[#who + 1] = g.name h.eq(g.mem.things['f' .. i].cond, i) end
      h.eq((g.file[id] or { things = {} }).things['f' .. i] ~= nil, g.mem.things['f' .. i] ~= nil, 'seed ' .. seed .. ': in the file as in the game')
      h.eq(g.book:note('gone:f' .. i) ~= nil, G[1].book:note('gone:f' .. i) ~= nil, 'all of them read the same')
      h.eq(next(g.promised), nil, 'nothing is on its way any more') h.eq(next(g.mem.book.moves), nil) h.eq(next(g.mem.book.struck), nil)
    end
    if G[1].book:note('gone:f' .. i) == nil then n = n + 1 who[#who + 1] = 'the road' else there = there + 1 end
    if n == 0 then lost[#lost + 1] = i elseif n > 1 then twice[#twice + 1] = i .. ' (' .. table.concat(who, ', ') .. ')' end
  end
  return lost, twice, count, there
end

function T.nothingIsLostAndNothingIsThereTwice()
  local sum = { taken = 0, given = 0, crash = 0, cut = 0, server = 0 }
  for seed = 1, SEEDS or 40 do
    local lost, twice, count = story(seed, 1500)
    h.eq(#lost, 0, 'seed ' .. seed .. ' lost ' .. table.concat(lost, ' ')) h.eq(#twice, 0, 'seed ' .. seed .. ' twice ' .. table.concat(twice, ' '))
    for k, n in pairs(count) do sum[k] = sum[k] + n end
  end
  assert(sum.taken > 500 and sum.given > 1000 and sum.crash > 300 and sum.server > 150, 'enough has happened: ' .. json.encode(sum))
  if SEEDS then print(json.encode(sum)) end
end

-- A power cut takes the server's last lines, after they were told: a player has a thing that lies on the road again, by its book. Their game says so at the next hello.
function T.aPowerCutOnTheServer()
  local roll = dice(9)
  local w = world(roll)
  local a, b = game(w, 'a', roll), game(w, 'b', roll)
  a.join() quiet(w, roll, 1) a.book:begin({}) b.join() quiet(w, roll, 1)
  local path = next(w.disk)
  local before = w.disk[path]
  a.book:take('gone:f1', { name = 'f1' }) quiet(w, roll, 1)
  for _, g in ipairs(w.games) do g.cut() end
  w.disk[path] = before
  w.now = w.now + 60
  w.start()
  b.join() quiet(w, roll, 1) h.eq(b.book:note('gone:f1'), nil, 'it lies there again')
  a.join() quiet(w, roll, 1)
  h.eq(b.book:note('gone:f1') ~= nil, true, 'no: a has it') h.eq(a.mem.things.f1 ~= nil, true)
  -- and the numbers of its moves are never used again
  b.book:take('gone:f2', { name = 'f2' }) a.book:take('gone:f3', { name = 'f3' }) quiet(w, roll, 1)
  h.eq(b.mem.things.f2 ~= nil and a.mem.things.f3 ~= nil, true)
end

function T.theFileStaysSmall()
  local roll = dice(11)
  local w = world(roll)
  local a = game(w, 'a', roll)
  a.join() quiet(w, roll, 1) a.book:begin({ seed = 3 }) quiet(w, roll, 1)
  for i = 1, 400 do a.book:put('hour', i) quiet(w, roll, 0.2) end
  a.book:take('gone:f1', { name = 'f1' }) quiet(w, roll, 1)
  local path = next(w.disk)
  local big = #w.disk[path]
  w.crash()
  a.join() quiet(w, roll, 1)
  assert(#w.disk[path] < big / 20, #w.disk[path] .. ' of ' .. big)
  h.eq(a.book:note('hour').v, 400) h.eq(a.book:note('hour').ver, 400) h.eq(a.book:note('gone:f1') ~= nil, true) h.eq(a.road.how.seed, 3)
  w.crash() a.join() quiet(w, roll, 1) h.eq(a.book:note('hour').ver, 400)
end

return T
