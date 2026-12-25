-- The road's notebook, on a BeamMP server: life on the road for more than one (docs/trip/together.md). It knows nothing of cars or
-- fish. It keeps lines, says who was first, and sees to it that nothing is lost on its way from one book into another.
--
--   A NOTE is a line everybody reads: key -> { v (what it says), ver (1, 2 ...), by (a player's number) }. The world's plan is notes, and so is every change to it:
--   'this find is gone', 'that radiator is off this wreck', 'the hour'. A key is written by the first who asks; to write over it, one must have read the version there is.
--   A MOVE is a thing on its way into one player's own game: off the road, or out of another's hands. From the moment it's written here it's theirs, even if their PC is on fire: it's
--   told to them again at every hello, until their game says that it has written it down (kept). And whoever gave it is told that it's gone, until their game has written that down
--   too (struck). Only then is the line crossed out. So a thing is never in no book, and once both have said so it's in exactly one.
--   A player is known by a word their game made up for itself (their token; no account, no name), so that they are the same one after a crash, as a guest, or under another name.
--   Nobody but this file ever sees it: the others hear a number.
--
-- Every change is one line appended to a file of the map's, written before anybody is told. It is read again when the server starts.
-- NOT in the plugin's own folder: BeamMP loads a plugin anew whenever a file in there changes, and would forget everything at every line.
--
-- One event each way, 'rtRoad', JSON. From a game (o: what it wants, n: a number of its own that comes back in the answer):
--   look  { token, map, at }                                                   -> look { road (there is one), id, how, was (you've been on it), start (where it began), people = { { id (BeamMP's), name, at, on (the road) } } }:
--                                                                                  nobody is written down by it. at: where you are, as your game puts it ({ n = 'Wallerstein, Germany', lat, lon }): passed on, not read
--   at    { at }                                                                -> at { id, at } to everybody on the road: you're somewhere else now
--   open  { token, map, h (which hello this is: it comes back) }               -> road { id, how, you, names, here = { numbers on it now }, count, now (this server's clock, s) } or none; all notes; what's open (offered,
--                                                                                  yours, gone); here
--   have  { list = { keys lately taken off the road } }                        -> (crosses out what this book has forgotten in a power cut)
--   begin { how }                                                              -> as open, for everybody; no: there's a road already
--   put   { k, v, ver (the one you've read; 0: there's none) }                  -> ok { k, ver }, note to everybody; or no { k, now = the note there is }
--   plan  { list = { { k, v } ... } }                                           -> as put with ver 0 for each; those there are already stay as they are
--   take  { k, x (the thing, as your game wants it back), v (what the note says; nil: true) }   -> yours { m, k, x }, note to everybody; or no
--   give  { to (a player's number), id (your own name for it), x }              -> ok { m }, and yours to them
--   kept  { m, k }                                                              -> done { m }
--   struck { m }                                                                -> done { m }
--   over  { on }                                                                -> asks { by, on, left = { names who haven't said so } } to everybody; when all who are on the road have, within OVER_S: over, and there's
--                                                                                  none any more. Its file is set aside (<map>_<id>.log), never deleted: put back under its name, the road is there again
local DIR = 'RodTripRoads'       -- beside the server, not in Resources
local MAX_BYTES = 16000          -- of a message that comes in
local MAX_VALUE = 9000           -- of one note, one thing (a wreck is about 2600)
local MAX_NOTES = 8000
local MAX_MOVES = 300            -- on their way to one player
local PER_MESSAGE = 12000        -- bytes of notes in one message going out
local RATE, BURST = 20, 120       -- messages a second from one player, and at once
local OVER_S = 60                -- s a wish to start over stands (nobody agrees to something from an hour ago)
local COMPACT = 3                -- x: the file is written anew when the server starts, if it has so many times more lines than there's to say

------------------------------------------------------------------------------------------
-- the book itself: no server in it (tests/test_server_road.lua)

local Road = {}
Road.__index = Road

local function empty(map, tag) return setmetatable({ map = map, tag = tag, s = 0, notes = {}, count = 0, moves = {}, players = {}, last = 0 }, Road) end

-- A move's number. Never one there was: a game that has had it would take the new thing for the old one. (After a power cut the book may have forgotten its last lines: so the server's start is in it.)
function Road:number() return string.format('m%d.%s', self.s + 1, self.tag) end

-- A change, as it's written in the file: the only way anything here ever changes, now or when the file is read again.
function Road:apply(e)
  self.s = self.s + 1
  if e.o == 'begin' then self.id, self.how = e.id, e.how
  elseif e.o == 'player' then
    self.players[e.token] = { no = e.no, name = e.name }
    if e.no > self.last then self.last = e.no end
  end
  if e.k then
    if not self.notes[e.k] then self.count = self.count + 1 end
    self.notes[e.k] = { v = e.v, ver = e.ver, by = e.by }
  end
  if e.o == 'move' then self.moves[e.m] = { to = e.to, from = e.from, id = e.id, k = e.k, x = e.x }
  elseif e.o == 'kept' then
    local m = self.moves[e.m]
    if m and m.from then m.kept = true else self.moves[e.m] = nil end
  elseif e.o == 'struck' then self.moves[e.m] = nil end
end

-- write(e): the line into the file; true when it's in there. What isn't written hasn't happened.
function Road:change(e)
  if not self.write(e) then return false end
  self:apply(e)
  return true
end

function Road:player(token, name)
  local p = self.players[token]
  if p and p.name == name then return p end
  if not self:change({ o = 'player', token = token, no = p and p.no or self.last + 1, name = name }) then return p end        -- (nil: the file can't be written, and nobody can play)
  return self.players[token]
end

function Road:begin(how, id)
  if self.id then return false end
  return self:change({ o = 'begin', id = id, how = how })
end

-- { k, v, ver, by } or nil, the note that's there.
function Road:put(token, k, v, ver)
  local now = self.notes[k]
  if (now and now.ver or 0) ~= (ver or 0) or not now and self.count >= MAX_NOTES then return nil, now end
  local e = { o = 'note', k = k, v = v, ver = (ver or 0) + 1, by = self.players[token].no }
  return self:change(e) and e or nil, now
end

function Road:waiting(token) local n = 0 for _, m in pairs(self.moves) do if m.to == token and not m.kept then n = n + 1 end end return n end

-- Off the road, into this player's game. The key says that it's gone; the first one gets it. In one line, so there's never the one without the other.
function Road:take(token, k, x, v)
  if self.notes[k] or self.count >= MAX_NOTES or self:waiting(token) >= MAX_MOVES then return nil, self.notes[k] end
  local e = { o = 'move', m = self:number(), to = token, k = k, v = v == nil and true or v, ver = 1, by = self.players[token].no, x = x }
  return self:change(e) and e or nil
end

-- Out of one player's game into another's. id: the giver's own name for it; asked twice, it's one move.
function Road:give(token, to, id, x)
  -- (one that has arrived is over: the same thing may have come back since, and go again)
  for m, e in pairs(self.moves) do if e.from == token and e.id == id and not e.kept then return { m = m, to = e.to, x = e.x } end end
  if to == token or self:waiting(to) >= MAX_MOVES then return nil end
  local e = { o = 'move', m = self:number(), to = to, from = token, id = id, x = x }
  return self:change(e) and e or nil
end

-- Their game has it, written down. k: what it was on the road: if this book doesn't know of it any more (a power cut took its last lines), it's crossed out now.
-- Returns whether it's all right, the move, if somebody has to be told that it's gone from theirs, and whether it had to be crossed out now.
function Road:kept(token, m, k)
  local e = self.moves[m]
  if e and e.to == token then
    if not e.kept and not self:change({ o = 'kept', m = m }) then return false end
    return true, self.moves[m]
  end
  if k and not self.notes[k] then return self:change({ o = 'note', k = k, v = true, ver = 1, by = self.players[token].no }), nil, true end
  return true
end

function Road:struck(token, m)
  local e = self.moves[m]
  if e and e.from == token and e.kept then return self:change({ o = 'struck', m = m }) end
  return true
end

-- What's still open for a player, IN THE ORDER IT HAPPENED: { { o = 'yours' | 'gone' | 'offered', m, k, x, id } ... }. (I give you a thing, you give it back, and my game hears of both at once: told the other way
-- round, 'it's gone from yours' would strike the one that has just come back.)
function Road:open(token)
  local out = {}
  for m, e in pairs(self.moves) do
    if e.to == token and not e.kept then out[#out + 1] = { o = 'yours', m = m, k = e.k, x = e.x } end
    if e.from == token then out[#out + 1] = { o = e.kept and 'gone' or 'offered', m = m, id = e.id } end
  end
  table.sort(out, function(a, b) return tonumber(a.m:match('%d+')) < tonumber(b.m:match('%d+')) end)
  return out
end

-- The whole of it in as few lines as it takes, for a file written anew.
function Road:lines()
  local out = {}
  if self.id then out[1] = { o = 'begin', id = self.id, how = self.how } end
  for token, p in pairs(self.players) do out[#out + 1] = { o = 'player', token = token, no = p.no, name = p.name } end
  local moved = {}
  for m, e in pairs(self.moves) do
    local n = e.k and self.notes[e.k]
    out[#out + 1] = { o = 'move', m = m, to = e.to, from = e.from, id = e.id, x = e.x, k = e.k, v = n and n.v, ver = n and n.ver, by = n and n.by }
    if e.k then moved[e.k] = true end
    if e.kept then out[#out + 1] = { o = 'kept', m = m } end
  end
  for k, n in pairs(self.notes) do if not moved[k] then out[#out + 1] = { o = 'note', k = k, v = n.v, ver = n.ver, by = n.by } end end
  -- (a move is named by the number of its line: the next one must not be one there was)
  out[#out + 1] = { o = 'from', s = self.s }
  return out
end

------------------------------------------------------------------------------------------
-- its file: a line a change. files: { read(path) -> text or nil, append(path, text) -> bool, replace(path, text) -> bool }

local function open(map, files, encode, decode, tag)
  local path = DIR .. '/' .. map .. '.log'
  local r, n, bad = empty(map, tag), 0, 0
  for line in (files.read(path) or ''):gmatch('[^\n]+') do
    local ok, e = pcall(decode, line)
    if ok and type(e) == 'table' and type(e.o) == 'string' then
      n = n + 1
      if e.o == 'from' then r.s = math.max(r.s, tonumber(e.s) or 0) else r:apply(e) end
    else bad = bad + 1 end                               -- (the last one, cut off by a crash in the middle of it)
  end
  r.write = function(e) return files.append(path, encode(e) .. '\n') == true end
  local lines = (bad > 0 or n > 200) and r:lines() or nil
  if lines and (bad > 0 or n > COMPACT * #lines) then
    local text = {}
    for i, e in ipairs(lines) do text[i] = encode(e) end
    files.replace(path, table.concat(text, '\n') .. '\n')
  end
  return r, bad
end

RodTripRoad = { open = open, DIR = DIR }

------------------------------------------------------------------------------------------
-- the server

if not MP then return end

local files = {
  read = function(path)
    local f = io.open(path, 'rb') or io.open(path .. '.new', 'rb')      -- (it stopped between the two steps of replace)
    if not f then return nil end
    local s = f:read('*a')
    f:close()
    return s
  end,
  append = function(path, text)
    local f = io.open(path, 'ab')
    if not f then return false end
    local ok = f:write(text) ~= nil
    return f:close() and ok
  end,
  replace = function(path, text)
    local f = io.open(path .. '.new', 'wb')
    if not f then return false end
    f:write(text)
    f:close()
    os.remove(path)                                      -- (Windows doesn't rename onto a file that's there)
    return os.rename(path .. '.new', path) ~= nil
  end,
  aside = function(path, to) return os.rename(path, to) ~= nil end }

local roads, here = {}, {}       -- map -> its book; pid -> { token, map, no, tokens, clock }
local clock = MP.CreateTimer()

local function say(pid, t) MP.TriggerClientEvent(pid, 'rtRoad', Util.JsonEncode(t)) end
local function toAll(map, t, but)
  local text = Util.JsonEncode(t)
  for pid, p in pairs(here) do if p.map == map and p.token and pid ~= but then MP.TriggerClientEvent(pid, 'rtRoad', text) end end
end
-- (a place as a game says it: small, or none)
local function place(at) return type(at) == 'table' and #Util.JsonEncode(at) <= 300 and at or nil end
local function people(map, but)
  local out = {}
  for id, q in pairs(here) do
    if id ~= but and q.map == map then out[#out + 1] = { id = id, name = tostring(MP.GetPlayerName(id) or '?'):sub(1, 40), at = q.at, on = q.token ~= nil } end
  end
  return out
end
local function pidOf(map, token) for pid, p in pairs(here) do if p.map == map and p.token == token then return pid end end end

local function book(map)
  if not roads[map] then
    if FS and FS.CreateDirectory then FS.CreateDirectory(DIR) end
    local bad
    roads[map], bad = open(map, files, Util.JsonEncode, Util.JsonDecode, string.format('%x%03x', os.time(), math.random(0, 4095)))
    print(string.format('Rod Trip: the road on %s: %s, %d notes%s', map, roads[map].id and 'there is one' or 'none yet', roads[map].count, bad > 0 and ', ' .. bad .. ' torn lines left out' or ''))
  end
  return roads[map]
end

local function text(v, most, pattern) return type(v) == 'string' and #v > 0 and #v <= most and v:match(pattern or '^[%w_%-%.:,/#+]+$') and v or nil end
local function fits(v) return v == nil or #Util.JsonEncode({ v }) <= MAX_VALUE end

-- All of it to one who has just come (or to whom it has just begun).
local function tell(pid)
  local p = here[pid]
  local r = book(p.map)
  if not r.id then say(pid, { o = 'none', h = p.h }) return end
  local names = {}
  for _, q in pairs(r.players) do names[tostring(q.no)] = q.name end
  local on = {}
  for id, q in pairs(here) do if q.map == p.map and q.token and id ~= pid then on[#on + 1] = q.no end end
  say(pid, { o = 'road', h = p.h, people = people(p.map, pid), id = r.id, how = r.how, you = p.no, names = names, here = on, count = r.count, now = os.time() })
  local list, size = {}, 0
  for k, n in pairs(r.notes) do
    local e = { k = k, v = n.v, ver = n.ver, by = n.by }
    local l = #Util.JsonEncode(e) + 1
    if size + l > PER_MESSAGE and #list > 0 then say(pid, { o = 'notes', list = list }) list, size = {}, 0 end
    list[#list + 1], size = e, size + l
  end
  say(pid, { o = 'notes', list = list, last = true })
  for _, e in ipairs(r:open(p.token)) do say(pid, e) end
  say(pid, { o = 'here', h = p.h })                      -- (that was all: now it's played)
end

local DO = {}

function DO.look(pid, t)
  local token, map = text(t.token, 64, '^[%w]+$'), text(t.map, 64, '^[%w_%-]+$')
  if not map then return end
  local r = book(map)
  here[pid].map, here[pid].at = map, place(t.at) or here[pid].at
  say(pid, { o = 'look', road = r.id ~= nil, id = r.id, how = r.how, was = token ~= nil and r.players[token] ~= nil, start = r.notes.start and r.notes.start.v, people = people(map, pid) })
end

function DO.at(pid, t, r, p)
  p.at = place(t.at)
  toAll(p.map, { o = 'at', id = pid, at = p.at }, pid)
end

function DO.open(pid, t)
  local token, map = text(t.token, 64, '^[%w]+$'), text(t.map, 64, '^[%w_%-]+$')
  if not (token and #token >= 16 and map) then return end
  local r = book(map)
  local other = pidOf(map, token)
  if other and other ~= pid then here[other] = nil end   -- (their game died, and BeamMP hasn't noticed yet)
  here[pid] = here[pid] or {}
  local name = tostring(MP.GetPlayerName(pid) or '?'):sub(1, 40)
  local who = r:player(token, name)
  if not who then say(pid, { o = 'broken' }) return end  -- (the server can't write: better no road than one that forgets)
  here[pid].token, here[pid].map, here[pid].no, here[pid].h = token, map, who.no, t.h
  toAll(map, { o = 'who', no = here[pid].no, name = name, id = pid, at = here[pid].at }, pid)
  tell(pid)
end

function DO.have(pid, t, r, p)
  for i, k in ipairs(type(t.list) == 'table' and t.list or {}) do
    k = i <= 60 and text(k, 80)
    if k and r.id and not r.notes[k] and r:kept(p.token, '', k) then toAll(p.map, { o = 'note', k = k, v = true, ver = 1, by = p.no }) end
  end
end

function DO.begin(pid, t, r, p)
  if type(t.how) == 'table' and fits(t.how) and r:begin(t.how, string.format('%x%04x', os.time(), math.random(0, 65535))) then
    for id, q in pairs(here) do if q.map == p.map and q.token then tell(id) end end
  else say(pid, { o = 'no', n = t.n }) end
end

function DO.put(pid, t, r, p)
  local k = text(t.k, 80)
  if not (k and r.id and fits(t.v)) then say(pid, { o = 'no', n = t.n, k = k }) return end
  local e, now = r:put(p.token, k, t.v, math.floor(tonumber(t.ver) or 0))
  if not e then say(pid, { o = 'no', n = t.n, k = k, now = now and { v = now.v, ver = now.ver, by = now.by } or nil }) return end
  say(pid, { o = 'ok', n = t.n, k = k, ver = e.ver })
  toAll(p.map, { o = 'note', k = k, v = t.v, ver = e.ver, by = e.by }, pid)
end

function DO.plan(pid, t, r, p)
  local list = {}
  for _, one in ipairs(type(t.list) == 'table' and t.list or {}) do
    local k = type(one) == 'table' and text(one.k, 80)
    if k and r.id and fits(one.v) then
      local e = r:put(p.token, k, one.v, 0)
      if e then list[#list + 1] = { k = k, v = one.v, ver = 1, by = e.by } end
    end
  end
  say(pid, { o = 'ok', n = t.n, wrote = #list })
  if #list > 0 then toAll(p.map, { o = 'notes', list = list }, pid) end
end

function DO.take(pid, t, r, p)
  local k = text(t.k, 80)
  if not (k and r.id and t.x ~= nil and fits(t.x) and fits(t.v)) then say(pid, { o = 'no', n = t.n, k = k }) return end
  local e, now = r:take(p.token, k, t.x, t.v)
  if not e then say(pid, { o = 'no', n = t.n, k = k, now = now and { v = now.v, ver = now.ver, by = now.by } or nil }) return end
  say(pid, { o = 'yours', n = t.n, m = e.m, k = k, x = t.x })
  toAll(p.map, { o = 'note', k = k, v = e.v, ver = 1, by = e.by }, pid)
end

function DO.give(pid, t, r, p)
  local id, to = text(t.id, 80), nil
  for token, q in pairs(r.players) do if q.no == t.to then to = token end end
  local there = to and pidOf(p.map, to)                  -- (only to one who's here)
  local e = id and there and r.id and t.x ~= nil and fits(t.x) and r:give(p.token, to, id, t.x)
  if not e then say(pid, { o = 'no', n = t.n, id = id }) return end
  say(pid, { o = 'ok', n = t.n, m = e.m, id = id })
  local at = pidOf(p.map, e.to)
  if at and not r.moves[e.m].kept then say(at, { o = 'yours', m = e.m, x = e.x, by = p.no }) end
end

-- Start over: only when all who are on the road say so. (Nobody's things are taken by it: they're in the players' own games; and who isn't here is named in the question: their game knows the names.)
function DO.over(pid, t, r, p)
  if not r.id then return end
  local now, left, all = clock:GetCurrent(), {}, {}
  p.over = t.on ~= false and now or nil
  for id, q in pairs(here) do
    if q.map == p.map and q.token then
      all[#all + 1] = id
      if not (q.over and now - q.over <= OVER_S) then left[#left + 1] = (r.players[q.token] or {}).name or '?' end
    end
  end
  if p.over and #left == 0 then
    local path = DIR .. '/' .. p.map
    if files.aside(path .. '.log', path .. '_' .. r.id .. '.log') then
      print('Rod Trip: the road on ' .. p.map .. ' is over, as all on it wished; it is kept in ' .. path .. '_' .. r.id .. '.log')
      roads[p.map] = nil
      for _, id in ipairs(all) do
        say(id, { o = 'over' })
        here[id] = { tokens = BURST, clock = now }
      end
      return
    end
  end
  table.sort(left)
  for _, id in ipairs(all) do say(id, { o = 'asks', by = p.no, on = p.over ~= nil, left = left }) end
end

function DO.kept(pid, t, r, p)
  local m = text(t.m, 20)
  local k = text(t.k, 80)
  if not m then return end
  local ok, move, late = r:kept(p.token, m, k)
  if not ok then return end
  if late then toAll(p.map, { o = 'note', k = k, v = true, ver = 1, by = p.no }, pid) end
  say(pid, { o = 'done', m = m })
  local giver = move and pidOf(p.map, move.from)
  if giver then say(giver, { o = 'gone', m = m, id = move.id }) end
end

function DO.struck(pid, t, r, p)
  local m = text(t.m, 20)
  if m and r:struck(p.token, m) then say(pid, { o = 'done', m = m }) end
end

function rtRoad(pid, data)
  if type(data) ~= 'string' or #data > MAX_BYTES then return end
  local p = here[pid] or { tokens = BURST, clock = clock:GetCurrent() }
  here[pid] = p
  local now = clock:GetCurrent()
  p.tokens = math.min(BURST, (p.tokens or BURST) + math.max(0, now - (p.clock or now)) * RATE)
  p.clock = now
  local ok, t = pcall(Util.JsonDecode, data)
  if not ok or type(t) ~= 'table' then return end
  if p.tokens < 1 then say(pid, { o = 'slow', n = t.n }) return end                          -- (said, so that it's asked again: nothing is dropped in silence)
  p.tokens = p.tokens - 1
  if t.o ~= 'open' and t.o ~= 'look' and not p.token or not DO[t.o] then return end
  DO[t.o](pid, t, p.token and book(p.map), p)
end

function rtRoadLeft(pid)
  local p = here[pid]
  here[pid] = nil
  if p and p.token then toAll(p.map, { o = 'who', no = p.no, gone = true, id = pid }) end
end

MP.RegisterEvent('rtRoad', 'rtRoad')
MP.RegisterEvent('onPlayerDisconnect', 'rtRoadLeft')
