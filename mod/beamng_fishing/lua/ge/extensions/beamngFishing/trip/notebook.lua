-- The road's notebook, a game's side of it (the server's: server/RodTrip/road.lua, which says what goes over the wire; why it is so: docs/trip/together.md). Pure: no game in it.
--
-- The first promise of a road together is that what's yours comes back, whole and once, whatever happened: a crash, a lost line, a restarted server. So:
--   * What's yours is in your own game's file and nowhere else. What's the road's is in the server's.
--   * A thing changes books in this order: the server writes that it's yours; your game puts it to your things and writes its own file; only then it says 'kept', and the line is crossed out.
--     Whatever breaks in between is said again at the next hello, and `book.moves` (kept in your file, with your things) knows what you have already.
--   * What came is only passed on when its own line is crossed out (N:settled): else a crash would bring it back to you, and the other has it too.
--   * One you give away stays with you, promised, till the server says that the other has written it down. Then it goes from yours, your file is written, and you say 'struck'.
--
-- local n = notebook.new(token, on)         token: M.token's word, made once and kept
--   on: { send(t)               a line to the server
--         open(id) -> book      the server's road is this one: your file of it, opened (or begun). book: a table that is saved with your things, IN THE SAME FILE:
--                               { moves = { [m] = { k, id } } (came), struck = { [m] = true } (went), last = { k ... } }
--         save() -> bool        your file, now: things and book; true only when it's really there
--         add(x, m, k) -> id    a thing is yours: put it to your things (never asked twice: book.moves sees to that). id: what you call it from now on, as in give
--         strike(id)            the one you gave away is gone from yours (it may be gone already: that's fine)
--         promise(id, is)       it's on its way to somebody: nobody may use it (is = false: it isn't, after all). While the line is dead a promise stands; after a crash of the game nothing of
--                               yours may be used before road() was called: one of them may have been given away
--         note(k, note)         a line of the road's is new: { v, ver, by }
--         road(r)               there's a road, all of it is read: { id, how, you, names, here (the numbers on it now), now (the server's clock, s) }; nil: nobody has begun one
--         who(no, name, t)      somebody came (name; t: { id, at }: BeamMP's number of theirs, where they are) or went (nil)
--         at(t)                 somebody is somewhere else now: { id, at }
--         asks(t), over()       somebody wants to start over: { by, on, left = { names } }; all did: there's no such road any more
--         why(what) }           something to tell the player: 'broken' (the server can't write its file)
local M = {}

M.LAST = 60                  -- keys lately taken off the road, told at every hello (the server may have lost its last lines)
M.AGAIN_S = 4                -- s without an answer: 'kept' and 'struck' are said again (they may be, any number of times), a hello too
M.SLOW_S = 1                 -- s after the server said 'too fast'
M.DEAD_S = 20                -- s without an answer to anything else: hello anew. It's never just asked again: late isn't lost, and a gift asked for twice is two gifts
M.PLAN_BYTES = 12000         -- of notes in one message

local N = {}
N.__index = N

-- The word you're known by on a server: random, made once. rand: () -> 0..1.
function M.token(rand)
  local a, out = '0123456789abcdefghijklmnopqrstuvwxyz', {}
  for i = 1, 24 do
    local k = 1 + math.floor(rand() * #a) % #a
    out[i] = a:sub(k, k)
  end
  return table.concat(out)
end

function M.new(token, on)
  return setmetatable({ token = token, on = on, notes = {}, wait = {}, owes = {}, out = {}, n = 0, now = 0, state = 'away' }, N)
end

function N:ask(t, done)
  self.n = self.n + 1
  t.n = self.n
  self.wait[self.n] = { t = t, done = done, at = self.now }
  self.on.send(t)
  return self.n
end
local function answered(self, n)
  local w = self.wait[n or 0]
  if w then self.wait[n] = nil end
  return w
end

-- You're on the server (again): everything open is told anew, so nothing asked before counts any more. name, map: yours, the level's.
function N:hello(map)
  local old = self.wait
  self.wait, self.owes, self.state, self.map, self.reading = {}, {}, 'asking', map, {}
  for _, w in pairs(old) do if w.done then w.done(nil, 'lost') end end      -- (it may have been done all the same: then it's told now)
  -- (numbered: the answer to an older one doesn't know what was done since)
  self.h = (self.h or 0) + 1
  self.on.send({ o = 'open', token = self.token, map = map, h = self.h })
  self.helloAt = self.now
end
function N:gone()                                          -- (the line is dead)
  self.state = 'away'
end

-- What the road says of a key: its note, or nil.
function N:note(k) return self.notes[k] end

function N:begin(how) self:ask({ o = 'begin', how = how }, nil) end

-- Many notes at once, those that aren't there yet (the plan). list: { { k, v } ... }; size(v) -> bytes; done(true) when all of it is written.
function N:plan(list, size, done)
  local at, left = {}, 0
  local function flush()
    if #at == 0 then return end
    left = left + 1
    self:ask({ o = 'plan', list = at }, function(ok)
      left = left - 1
      if not ok then left = 1e9 if done then done(nil) done = nil end
      elseif left == 0 and done then done(true) end
    end)
    at = {}
  end
  local bytes = 0
  left = 1
  for _, e in ipairs(list) do
    local b = size(e)
    if bytes + b > M.PLAN_BYTES then flush() bytes = 0 end
    at[#at + 1], bytes = e, bytes + b
    if not self.notes[e.k] then self.notes[e.k] = { v = e.v, ver = 1, by = self.you } end
  end
  flush()
  left = left - 1
  if left == 0 and done then done(true) end
end

-- A line of the road's, new or over the one you've read. done(true), or done(nil, the note there is now).
function N:put(k, v, done)
  if self.state ~= 'here' then if done then done(nil) end return end
  local was = self.notes[k]
  self:ask({ o = 'put', k = k, v = v, ver = was and was.ver or 0 }, done)
  self.wait[self.n].v = v
end

-- A thing off the road. It isn't yours before the server says so: on.add is called then. done(true), or done(nil): somebody was faster.
-- (v: what the note says: true, if nil)
function N:take(k, x, done, v)
  if self.state ~= 'here' or self.notes[k] then if done then done(nil, self.notes[k]) end return false end
  self:ask({ o = 'take', k = k, x = x, v = v }, done)
  return true
end

function N:promise(id, is)
  self.out[id] = is or nil
  self.on.promise(id, is)
end

-- Is one of yours all yours: has its arrival been crossed out?
function N:settled(id)
  for _, e in pairs(self.book and self.book.moves or {}) do if e.id == id then return false end end
  return true
end

-- One of yours to another player (their number). id: your own name for it, the same at every try. Promised from now on.
function N:give(to, id, x, done)
  if self.state ~= 'here' or not self:settled(id) then if done then done(nil) end return false end
  self:promise(id, true)
  self:ask({ o = 'give', to = to, id = id, x = x }, done)
  return true
end

-- Something to say as soon as your file is written, and till it's answered ('done').
function N:owe(t)
  local e = { t = t, at = self.now }
  self.owes[t.m] = e
  if self.on.save() then
    e.said = true
    self.on.send(t)
  end
end

-- It's yours: into your things, into your file, and only then said.
local function mine(self, t)
  local b = self.book
  if not b.moves[t.m] then
    b.moves[t.m] = { k = t.k, id = self.on.add(t.x, t.m, t.k) }
  end
  self:owe({ o = 'kept', m = t.m, k = t.k })
end

local HEAR = {}
function HEAR.none(self, t)
  if t.h ~= self.h then return end
  self.state, self.notes = 'none', {}
  self.on.road(nil)
end
function HEAR.road(self, t)
  if t.h ~= self.h then return end
  local b = self.on.open(t.id)
  b.moves, b.struck, b.last = b.moves or {}, b.struck or {}, b.last or {}
  self.book = b
  if #b.last > 0 then self.on.send({ o = 'have', list = b.last }) end
  self.state, self.reading, self.you = 'reading', { id = t.id, how = t.how, you = t.you, names = t.names or {}, here = t.here or {}, now = t.now, people = t.people }, t.you
  self.notes, self.offered = {}, {}
end
function HEAR.notes(self, t)
  for _, e in ipairs(t.list or {}) do
    local n = self.notes[e.k]
    if not n or n.ver < e.ver then
      self.notes[e.k] = { v = e.v, ver = e.ver, by = e.by }
      if self.state == 'here' then self.on.note(e.k, self.notes[e.k]) end
    end
  end
end
function HEAR.note(self, t) HEAR.notes(self, { list = { t } }) end
function HEAR.here(self, t)
  if self.state ~= 'reading' or t.h ~= self.h then return end
  self.state = 'here'
  for id in pairs(self.out) do if not self.offered[id] then self:promise(id, false) end end      -- (the line broke before it was asked: it never went)
  -- (what your file says you have and nobody has crossed out: the 'done' was lost, or the server has forgotten. Said again, in a fixed order)
  local open = {}
  for m in pairs(self.book.moves) do if not self.owes[m] then open[#open + 1] = m end end
  table.sort(open)
  for m in pairs(self.book.struck) do if not self.owes[m] then self.book.struck[m] = nil end end       -- (the server doesn't tell of these any more: crossed out)
  for _, m in ipairs(open) do
    self:owe({ o = 'kept', m = m, k = self.book.moves[m].k })
  end
  self.on.road(self.reading)
end
function HEAR.ok(self, t)
  local w = answered(self, t.n)
  if t.k and t.ver and w and (not self.notes[t.k] or self.notes[t.k].ver < t.ver) then
    self.notes[t.k] = { v = w.v, ver = t.ver, by = self.you }
  end
  if w and w.done then w.done(true) end
end
function HEAR.no(self, t)
  local w = answered(self, t.n)
  if t.k and t.now and (not self.notes[t.k] or self.notes[t.k].ver < t.now.ver) then
    self.notes[t.k] = t.now
    self.on.note(t.k, t.now)
  end
  if w and w.t.o == 'give' then self:promise(w.t.id, false) end
  if w and w.done then w.done(nil, t.now) end
end
function HEAR.slow(self, t)
  local w = self.wait[t.n or 0]
  if w then w.slow = self.now + M.SLOW_S end                -- (that one hasn't been looked at: it's the only kind that's asked again)
end
function HEAR.yours(self, t)
  local w = answered(self, t.n)
  if t.k and not self.notes[t.k] then self.notes[t.k] = { v = true, ver = 1, by = self.you } end
  mine(self, t)
  if w and w.done then w.done(true) end
end
function HEAR.offered(self, t)
  self.offered[t.id] = true
  self:promise(t.id, true)
end
-- (once for each move, however often it's told: the same thing may be back with you by now)
function HEAR.gone(self, t)
  local b = self.book
  if not b.struck[t.m] then
    b.struck[t.m], self.out[t.id] = true, nil
    self.on.strike(t.id)
  end
  self:owe({ o = 'struck', m = t.m })
end
-- The line is crossed out. A key off the road is remembered a while: the server may lose its last lines, and would lay the thing out again.
function HEAR.done(self, t)
  local b = self.book
  self.owes[t.m] = nil
  local e = b.moves[t.m]
  if e and e.k then
    b.last[#b.last + 1] = e.k
    while #b.last > M.LAST do table.remove(b.last, 1) end
  end
  b.struck[t.m] = nil
  b.moves[t.m] = nil                                      -- (into the file with the next save: till then it's just known twice)
end
function HEAR.who(self, t) self.on.who(t.no, not t.gone and t.name or nil, t) end
function HEAR.at(self, t) if self.on.at then self.on.at(t) end end
function HEAR.asks(self, t) if self.on.asks then self.on.asks(t) end end
function HEAR.over(self) self.state = 'over' if self.on.over then self.on.over() end end
function HEAR.broken(self) self.state = 'broken' self.on.why('broken') end

-- A line from the server.
function N:hear(t)
  if self.state == 'away' or type(t) ~= 'table' or not HEAR[t.o] then return end
  if self.state == 'asking' and not (t.o == 'road' or t.o == 'none' or t.o == 'broken') then return end      -- (nothing counts before the answer to this hello)
  HEAR[t.o](self, t)
end

-- now: s, any clock.
function N:update(now)
  self.now = now
  if self.state == 'asking' and now - (self.helloAt or 0) > M.AGAIN_S then self:hello(self.map) return end
  if self.state ~= 'here' and self.state ~= 'none' then return end
  for _, e in pairs(self.owes) do
    if now - e.at > M.AGAIN_S then
      e.at = now
      if e.said or self.on.save() then
        e.said = true
        self.on.send(e.t)
      end
    end
  end
  for _, w in pairs(self.wait) do
    if w.slow and now >= w.slow then
      w.slow, w.at = nil, now
      self.on.send(w.t)
    elseif not w.slow and now - w.at > M.DEAD_S then self:hello(self.map) return end
  end
end

return M
