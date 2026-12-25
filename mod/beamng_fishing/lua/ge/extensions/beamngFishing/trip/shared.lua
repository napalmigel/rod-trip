-- Life on the road with others, this game's side of it (why it is so: docs/trip/together.md). The server keeps the road (server/RodTrip/road.lua), notebook.lua speaks with it, commons.lua says what its notes
-- mean, and this is the glue between that and trip/mode.lua: what the start window can offer, which file is yours on which server's road, when it's opened, and what comes and goes.
--   * A server is asked first what there is (offer), and nothing begins before you've said so in the start window (go).
--   * Your road on a server is a file of its own, <level>_with_<the road's id>.json: purse, gear, cars and the notebook's own lines in ONE table, written in one piece. Your road alone isn't touched by it.
--   * It's opened only when the server has told everything (what's yours since, what's gone from yours), and shut when the line goes: written down, and all of it out of the world. So a goodbye, a cut line and
--     a restarted server are one and the same thing here, and after a crash the file is what there was at the last save.
--   * What came to you while you weren't there waits in the file (trip.came) and is put at your feet once you stand there.
local notebook = require('beamngFishing/trip/notebook')
local commons = require('beamngFishing/trip/commons')
local friends = require('beamngFishing/trip/friends')
local M = { commons = commons, friends = friends }

M.ON = true
M.TOKEN = '/settings/beamngFishing/known_as.json'       -- the word this game is known by on servers (made once)
M.WAIT_S = 2.5               -- s a map stands before the server is asked
M.TRIES = 5                  -- hellos without an answer: this server has no road
M.LOOK_S = 4                 -- s between two askings what there is
M.PLACE_S = 0.6              -- s between two things that came put at your feet

local c = nil                -- { mode, fire(text), online(), level(), how(how), area(name), place(thing) -> bool, strike(tid), promise(tid, is), say(text), rand(), hour(), setHour(h) }
local book, held, waited, tries, placeIn, lookIn = nil, nil, 0, 0, 0, 0
local wanted = nil           -- you said so: { hard }
local kept, keptId = nil, nil -- your own file of the road offered, and which one's
local ended = false          -- all of you wished to start over: there's no such road any more
local bodyless = 0           -- s you've been nobody
M.state = 'off'              -- 'off', 'asking', 'none here', 'opening', 'on', 'broken'
M.offer = nil                -- what there is on this server and map: { road, how, was (you've been on it), start (where it began) }, or { none = true }; nil: not asked yet. Who's there, and where: friends.lua
M.names = {}
M.onOffer = nil              -- fn(): it was said anew (the start window shows it)

function M.setup(context)
  c = context
  friends.setup({ friends = c.friends, player = c.player, places = c.places, fire = function(t) if M.rules() then c.fire(jsonEncode(t)) end end })
  commons.setup({ book = function() return book end, held = function() return held end, live = function() return held ~= nil and c.mode.current() == held end, names = function() return M.names end,
    friend = friends.one, area = c.area, say = c.say, rand = c.rand, touch = function() c.mode.touch() end, hour = c.hour, setHour = c.setHour, DAY_S = c.DAY_S, BEGIN_H = c.BEGIN_H })
end

-- (a line for whoever looks into the log after an evening: every step, and why)
local function note(what) if log then log('I', 'beamngFishing', 'road together: ' .. what) end end

local function token()
  local ok, t = pcall(jsonReadFile, M.TOKEN)
  t = ok and type(t) == 'table' and t.word or nil
  if type(t) == 'string' and #t >= 16 then return t end
  t = notebook.token(c.rand)
  pcall(jsonWriteFile, M.TOKEN, { word = t }, true, nil, true)
  return t
end

-- Your file of this road, read or begun. (Never read again while it's going on: what's in the game counts then.)
local function open(id)
  if not (held and held.with == id) then
    c.mode.with = id
    held = c.mode.saved() or c.mode.new(c.level(), M.seed(id), {})
    held.with = id
  end
  held.book, held.came = type(held.book) == 'table' and held.book or {}, type(held.came) == 'table' and held.came or {}
  return held.book
end

-- The same number for everybody on the same road.
function M.seed(id)
  local n = 7
  for i = 1, #id do n = (n * 31 + id:byte(i)) % 2147483647 end
  return n
end

local function save()
  if not held then return false end
  if c.mode.current() == held then return c.mode.save() end
  return c.mode.write(held)
end

local function begin(r)
  local mine = held
  M.state = 'opening'
  -- (in the dark, a second later: by the notes there are then)
  c.mode.open(held, function() if held == mine and book then commons.fill(held, r) end end)
end

local function road(r)
  if not r then                                            -- (nobody has begun one: you do)
    book:begin({ hard = wanted and wanted.hard or 'fair' })
    return
  end
  M.names = r.names
  local n = 0
  for _ in pairs(book.notes) do n = n + 1 end
  note(string.format('%s, you are number %s, %d notes, %d others on it', tostring(r.id), tostring(r.you), n, #(r.here or {})))
  if c.mode.current() == held then                         -- (the line had only slept)
    M.state = 'on'
    commons.again()
    return
  end
  for k, v in pairs(c.how(r.how)) do held.how[k] = v end
  M.state = 'opening'
  if not save() then M.state = 'broken' c.say('Road not saved') return end      -- (a road that can't be written isn't begun)
  friends.all(r.people)
  begin(r)
end

local function connect()
  book = notebook.new(token(), {
    send = function(t) c.fire(jsonEncode(t)) end,
    open = open, save = save, road = road, add = commons.came,
    strike = function(tid)
      if held.came[tid] then held.came[tid] = nil else c.strike(tid) end
    end,
    promise = function(tid, is) c.promise(tid, is) end,
    note = commons.heard,
    who = function(no, name, t)
      if name then
        M.names[tostring(no)] = name
        friends.hear({ id = t.id, name = name, at = t.at, on = true })
      else friends.gone(t.id) end
      commons.who(no, name, t.id)
    end,
    at = friends.hear,
    asks = commons.asks, over = function() ended = true end,
    why = function() M.state = 'broken' note('the server cannot write its file') c.say('Server cannot save the road') end })
end

-- You want to be on this server's road; hard: as hard as that, if nobody has begun one. choice: where you chose to be, if it isn't where you left, or where a road begins by itself: { by = a friend's id } | { moved = true }
-- (you've been set down there already: the planet). False: there can't be one. Nobody is ever set down by a friend without it.
function M.go(hard, choice)
  if not (M.rules() and M.offer and not M.offer.none) then return false end
  wanted, waited = { hard = hard, choice = choice }, M.WAIT_S
  note('wanted' .. (hard and ', ' .. hard or '') .. (M.offer.road and ', there is one' or ', to be begun') .. ', others here: ' .. #friends.list() .. (choice and (choice.by and ', by friend ' .. choice.by or ', set down elsewhere') or ''))
  return true
end
function M.wanted() return wanted ~= nil end
function M.choice() return wanted and wanted.choice or nil end
-- Between a choice and the road (the screen may stay dark).
function M.busy() return wanted ~= nil and M.state ~= 'on' and M.state ~= 'broken' and M.state ~= 'none here' end

-- The line is gone, or you go: all of yours is written down and out of the world.
function M.shut()
  wanted, M.offer, lookIn = nil, nil, 0
  M.state, waited, tries, M.names = 'off', 0, 0, {}
  if not book then return end
  note('shut (the line went, you left, or it was ended)')
  book:gone()
  if held and c.mode.current() == held then c.mode.stop(true) end
  book, held, keptId = nil, nil, nil
  commons.forget()
  friends.forget()
  c.mode.with = nil
end

-- Is it this module that says when a road begins here (on a server), and not mode.lua's own?
function M.rules() return M.ON and c ~= nil and c.online() end

function M.hear(text)
  local ok, t = pcall(jsonDecode, text)
  if not ok or type(t) ~= 'table' then return end
  if t.o == 'look' then
    M.offer = { road = t.road == true, how = type(t.how) == 'table' and t.how or {}, was = t.was == true, id = type(t.id) == 'string' and t.id or nil, start = type(t.start) == 'table' and t.start or nil }
    friends.all(t.people)
    tries = 0
    if M.onOffer then M.onOffer() end
    return
  end
  if not book then return end
  tries = 0
  book:hear(t)
end

-- Your own file of this server's road, read before you're on it (nil: there's none on this PC, or no road): for the start window's 'Continue', and where you left.
function M.saved()
  local id = M.offer and M.offer.was and M.offer.id
  if not id or book then return nil end
  if keptId ~= id then
    c.mode.with = id
    local ok, t = pcall(c.mode.saved)
    c.mode.with = nil
    kept, keptId = ok and t and next(t.areas.career.mine or {}) and t or nil, id
  end
  return kept
end

-- What there is, again (the window is up: somebody may have begun one).
function M.look() if M.rules() and not book then c.fire(jsonEncode({ o = 'look', token = token(), map = c.level(), at = friends.mine() })) end end

-- pl: you, or nil: no map stands. can(): may a road begin right now?
function M.update(dt, now, pl, can)
  if not M.rules() then if M.state ~= 'off' or M.offer or book or wanted then M.shut() end return end
  if M.state == 'none here' or M.state == 'broken' then return end
  -- (whoever joins a server has no car and no figure yet: once you want to be on the road you stand on your feet)
  if not pl and c.level() and (wanted or not M.offer) then
    bodyless = bodyless + dt
    if wanted and bodyless > 1 then bodyless = 0 c.onFoot() end
  else bodyless = 0 end
  if not book then
    if c.mode.current() then c.mode.stop(true) end       -- (your own road, still going on: it waits)
    waited = c.level() and waited + dt or 0
    if waited < M.WAIT_S then return end
    lookIn = lookIn - dt
    if lookIn <= 0 and not (wanted and M.offer) then
      lookIn, tries = M.LOOK_S, M.offer and 0 or tries + 1
      if tries > M.TRIES then
        M.state, M.offer = 'none here', { none = true }
        note('no answer from the server: no road there (its plugin has no road.lua?)')
        if c.road() then c.say('Life on the road: not on this server') end
        return
      end
      M.look()
    end
    if not (wanted and M.offer and pl and can()) then return end
    connect()
    M.state, tries = 'asking', 1
    book:update(now)
    book:hello(c.level())
    return
  end
  if held and M.state == 'on' and c.mode.current() ~= held then M.shut() return end      -- (ended some other way: asked for anew)
  if ended then                                          -- (the file of it stays on this PC: put back on the server, that road is there again)
    ended = false
    note('over: all of you wished to start over')
    M.shut()
    c.say('Road over. Begin a new one.')
    return
  end
  local h = book.h
  book:update(now)
  if book.h ~= h then
    tries = tries + 1
    note('the server is asked again (' .. tries .. ')')
    if tries > M.TRIES then
      M.shut()
      return
    end
  end
  if M.state == 'opening' and c.mode.current() == held then
    M.state = 'on'
    note('on')
    commons.again()
    wanted.choice = nil                                  -- (done: whoever comes back after a cut line is where they left)
  end
  if M.state == 'on' then commons.update(dt) friends.update(dt) end
  -- (what came: into the world, one after the other)
  placeIn = placeIn - dt
  if M.state == 'on' and pl and pl.walking and placeIn <= 0 and not c.mode.blind() and held then
    local tid, x = next(held.came)
    if tid then
      placeIn = M.PLACE_S
      if c.place(x) then held.came[tid] = nil c.mode.touch() end
    end
  end
end

function M._book() return book, held end                    -- (for tests)

return M
