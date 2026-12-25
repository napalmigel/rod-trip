-- What is everybody's on a road with others (docs/trip/together.md): the wrecks and what lies about, what of it is taken, the stops, the hour, the night. The server keeps it as notes (notebook.lua says
-- how); here is what the notes mean, and both ways between them and the areas (world.lua, career.lua and its parts). Alone (on() false) all of it does nothing and everything goes on as it always did.
-- The keys (ids: the plan's own):
--   plan            { by, done }: whose game plans the world. It's planned once, for the plan asks more than the seed does
--   h:<site>        on BeamNG.Earth: whose game plans what stands at that site (it has no plan of the whole)
--   w:<wreck> f:<find> z:<field>     as planned, or laid out since: the record itself
--   t:<find> b:<wreck>:<n> p:<wreck>:<unit> a:<wreck> s:<offer>     taken for good: off the ground, out of its boot, off the wreck, the whole wreck (it's somebody's car now), a car bought. The first who asks has it
--   v:<offer>       where a used car stands: by the first who found room for it
--   r:<wreck>       what's in it (tank, battery) and where it stands, once somebody changed that
--   l:<road>:<stop> c:<unit>         a lunchbox, a tool case: opened
--   u:<unit>        one of those who stopped
--   start           on BeamNG.Earth: { lat, lon, name }, where the road began: whoever joins is set down there, if nobody is on it now
--   road, leg       the road's stops (n: which road of the trip); { n, leg (the stop driven to), by }
--   clock           { h (hours since the road began), at (the server's clock, s), slept (h: all of you lay down and it's morning now) }
--   lie:<player>    { on, h }: lies down for the night
--   spot:<player>   where their first car was put: the next one's stands clear of it
-- A thing you take is yours at once in your hands, tagged (rec.tid = its key) till the server has said yes. It says no: somebody was faster, and it goes. asked[key] = the thing, in your file: what was open when the
-- line went is asked again.
local M = {}

M.CLOCK_S = 300              -- s between two times the clock is written down (so that a road nobody is on stands still, as good as)
M.TAKE_OVER_S = 45           -- s somebody else's game may plan before yours does it
M.PUBLISH_S = 2              -- s between two looks for something new in the world (No. 7's car, what you look for)
M.CLOCK_OFF_H = 0.08         -- h your clock may be off before it's set
M.BIG = 8200                 -- bytes a thing may have (the server takes 9000)
M.NIGHT_S = 1.5              -- s all of you lie before the hours go by
M.TAKEN = { t = true, b = true, p = true, a = true, s = true }

local sh = nil               -- shared.lua's: { book() -> the notebook, held() -> your file, live() -> the road is on, area(name), rand(), say(text), touch(), hour(), setHour(h) , day_s }
local plan = { asking = false, mine = false, at = nil }
local present = {}           -- the others on the road now: number -> name
local offset = 0             -- s the server's clock is before ours
local clockT, publishT, watchT = 0, 0, 0
local over = nil             -- somebody wants to start over: { by (a name), mine, left = { names }, t (clockhp) }
local lies, lying, nightT = nil, {}, 0      -- you lie down: { long, to, done }; who else does; s all have

function M.setup(s) sh = s end
local NONE = setmetatable({}, { __index = function() return function() end end })
local function area(name) return sh.area(name) or NONE end      -- (an area that didn't load stops nobody)

function M.forget()
  plan, present, lies, lying, nightT = { asking = false, mine = false, at = nil }, {}, nil, {}, 0
  clockT, publishT, watchT, over = 0, 0, 0, nil
end

-- Are you on a road with others?
function M.on() return sh ~= nil and sh.book() ~= nil and sh.held() ~= nil end
local function notes() local b = sh.book() return b and b.notes or {} end
function M.note(k) if not M.on() then return nil end local n = notes()[k] return n and n.v end
function M.all() return notes() end
function M.me() local b = sh.book() return b and b.you end
-- Those with you on the road now: { [number] = name }.
function M.others() return present end
function M.name(no) return present[tonumber(no) or 0] or (sh.names()[tostring(no)]) or 'Somebody' end

------------------------------------------------------------------------------------------
-- writing

function M.put(k, v, done)
  local b = sh.book()
  if not b then if done then done(nil) end return end
  b:put(k, v, done)
end

-- A thing as it's kept by the server while it's on its way: without what only this game needs. big: how much there may be of it. Pure.
function M.slim(rec, size)
  local out = {}
  for k, v in pairs(rec) do if k ~= 'own' and k ~= 'mark' and k ~= 'key' and k ~= 'find' and k ~= 'tid' and k ~= 'set' and k ~= 'vid' then out[k] = v end end
  for _, k in ipairs({ 'inside', 'look', 'tree', 'paints', 'dress' }) do
    if size(out) <= M.BIG then break end
    out[k] = nil
  end
  return out
end
local function bytes(t) return #jsonEncode(t) end

-- Off the road, into your things. x: { kind = 'gear', rec } | { kind = 'fish', c } | { kind = 'car', rec }: you have it already. done(ok).
function M.took(k, x, done)
  if not M.on() then if done then done(true) end return end
  local b, held = sh.book(), sh.held()
  local mark = x.rec or x.c
  if mark and x.kind ~= 'car' then mark.tid = k end
  held.asked = held.asked or {}
  local w = { kind = x.kind, rec = x.rec and M.slim(x.rec, bytes) or nil, c = x.c }
  if x.kind == 'car' then w.rec.vid = nil end
  held.asked[k] = w
  sh.touch()
  local function answer(ok, now)
    if now == 'lost' then return end                    -- (asked again at the next hello: settle)
    held.asked[k] = nil
    if not ok then
      if x.kind ~= 'car' then area('career').struck(k, nil, w.rec) end
      sh.say('Already taken')
    end
    if done then done(ok == true) end
  end
  local there = b:note(k)
  if there and there.v == false then b:put(k, true, function(ok, now) if ok then area('career').untag(k) end answer(ok, now) end)      -- (a part put back on the wreck, off again)
  elseif not b:take(k, w, answer) then answer(nil) end
end

-- What the notebook asks for: a thing of the road is yours. Is it with you already? Then only its tag goes. Else it waits in your file, to be laid at your feet.
function M.came(x, m, k)
  local held = sh.held()
  if k and held.asked and held.asked[k] then
    held.asked[k] = nil
    area('career').untag(k)
    return k
  end
  if k and k:sub(1, 2) == 'b:' then area('career').struck(k) end      -- (your file still has it in the wreck)
  x.tid = 'm' .. m
  held.came = held.came or {}
  held.came[x.tid] = x
  return x.tid
end

------------------------------------------------------------------------------------------
-- reading: a road opened, a note that comes

local function split(k) return k:match('^(%a+):(.+)$') end

-- The notes into your file before the road begins. held: your file; list: the notes; me: your number.
function M.fill(held, r)
  local list, me = notes(), M.me()
  present, lying = {}, {}
  for _, no in ipairs(r.here or {}) do present[no] = r.names[tostring(no)] or 'Somebody' end
  offset = (tonumber(r.now) or os.time()) - os.time()
  local career, world = held.areas.career, held.areas.world
  area('world').fill(world, list, held.level)
  -- (the boots of wrecks you had looked into: what's gone from them since)
  area('career').boots(career, function(tid) return list[tid] ~= nil end)
  area('career').fill(career, list)
  held.asked = type(held.asked) == 'table' and held.asked or {}
  for k in pairs(held.asked) do
    local n = list[k]
    if n and n.by ~= me then
      held.asked[k] = nil
      area('career').struck(k, career)
    elseif n then
      held.asked[k] = nil
      area('career').untag(k, career)
    end
  end
  for k, n in pairs(list) do
    local kind, id = split(k)
    if kind == 'lie' and n.v.on and present[tonumber(id)] then lying[tonumber(id)] = true end
  end
end

-- What was asked when the line went and nobody knows of: asked again (the road is on).
function M.again()
  local held = sh.held()
  for k, x in pairs(held.asked or {}) do
    if not sh.book():note(k) then
      sh.book():take(k, x, function(ok, now)
        if now == 'lost' then return end
        held.asked[k] = nil
        if not ok then area('career').struck(k) end
      end)
    end
  end
  local mine = M.note('lie:' .. tostring(M.me()))
  if mine and mine.on then M.put('lie:' .. M.me(), { on = false }) end
end

-- A line of somebody else's, while the road is on.
function M.heard(k, n)
  if not (sh.live() and n) then return end
  local world, career = area('world'), area('career')
  if k == 'road' or k == 'leg' then career.told(k, n.v, M.name(n.by)) return end
  if k == 'clock' then
    if n.v.slept and lies then M.wake() end
    M.setClock()
    return
  end
  local kind, id = split(k)
  if not kind then return end
  if kind == 'lie' then
    lying[tonumber(id)] = n.v.on or nil
    if lies == nil and n.v.on then sh.say(M.name(id) .. ' lies down for the night') end
  elseif kind == 'b' then career.struck(k) world.boot(k)
  elseif kind == 't' then world.gone(id, M.name(n.by))
  elseif kind == 'p' then
    local w, unit = id:match('^(.+):([^:]+)$')
    if w and n.v ~= false then world.unitGone(w, unit) end
  elseif kind == 'a' then world.wreckGone(id)
  elseif kind == 'r' then world.wreckIs(id, n.v)
  elseif kind == 's' then career.soldTo(id)
  elseif kind == 'v' then career.stoodAt(id)
  elseif kind == 'l' or kind == 'c' or kind == 'u' then career.told(kind, n.v, M.name(n.by), id)
  elseif kind == 'w' or kind == 'f' or kind == 'z' then world.came(kind, id, n.v) end
end

-- id: BeamMP's number of theirs.
function M.who(no, name, id)
  if name then
    present[no] = name
    local f = id ~= nil and sh.friend and sh.friend(id)
    if sh.live() then sh.say(name .. ' is on the road' .. (f and (f.place or f.m) and ': ' .. f.text or '')) end
  else
    if present[no] and sh.live() then sh.say(present[no] .. ' has left the road') end
    present[no], lying[no] = nil, nil
  end
end

------------------------------------------------------------------------------------------
-- the world's plan: once

-- May your game plan it now? Else somebody else's does, or it's there: true, 'there'.
function M.mayPlan()
  if plan.mine then return true end
  local b = sh.book()
  local n = b and b:note('plan')
  if n and n.v.done then return false, 'there' end
  if plan.asking or not b then return false end
  plan.at = plan.at or os.clockhp()
  if n and n.by == b.you then plan.mine = true return true end      -- (your game went down in the middle of it)
  if n and present[n.by] and os.clockhp() - plan.at < M.TAKE_OVER_S then return false end
  plan.asking = true
  b:put('plan', { done = false }, function(ok) plan.asking, plan.mine = false, ok == true end)
  return false
end

local function list(s)
  local out, had = {}, notes()
  local function add(kind, id, v) if not had[kind .. ':' .. id] then out[#out + 1] = { k = kind .. ':' .. id, v = v } end end
  for id, w in pairs(s.wrecks) do
    local r = {}
    for i, t in ipairs(type(w.boot) == 'table' and w.boot or {}) do t.n = t.n or i end      -- (each thing in its trunk keeps its number: its key)
    for k, v in pairs(w) do if k ~= 'vid' and k ~= 'met' and k ~= 'note' and k ~= 'broken' and k ~= 'at' then r[k] = v end end
    add('w', id, r)
  end
  for id, f in pairs(s.finds) do if not had['t:' .. id] then add('f', id, f) end end
  for id, z in pairs(s.fields or {}) do add('z', id, z) end
  return out
end
M._list = list

function M.planned(s)
  sh.book():plan(list(s), function(e) return bytes(e) + 1 end, function(ok)
    if ok then M.put('plan', { done = true }) else plan.mine = false end
  end)
end

------------------------------------------------------------------------------------------
-- the hour

local function clock() return M.note('clock') end
-- Hours since the road began; nil: nobody has said.
function M.hours()
  local c = M.on() and clock()
  return c and c.h + math.max(0, os.time() + offset - c.at) / sh.DAY_S * 24 or nil
end
function M.hour() local h = M.hours() return h and (sh.BEGIN_H + h) % 24 end
-- The day of the road, 1 the first: the same for all of you.
function M.day() local h = M.hours() return h and 1 + math.floor((sh.BEGIN_H + h) / 24) end
function M.setClock()
  local h, now = M.hour(), sh.hour()
  if not h or not now then return end
  local off = math.abs((h - now + 12) % 24 - 12)
  if off > M.CLOCK_OFF_H then sh.setHour(h) end
end
-- The road begins or goes on for you.
function M.startClock()
  local c = clock()
  if not c then M.put('clock', { h = 0, at = os.time() + offset })
  elseif not next(present) then M.put('clock', { h = c.h, at = os.time() + offset }) end      -- (nobody was here: it stood still)
  M.setClock()
end

-- You lie down: the hours go by when everybody does. fn(long, to): they do. Returns the names of those who are still up.
function M.lie(fn, long)
  lies, nightT = { fn = fn, long = long }, 0
  M.put('lie:' .. M.me(), { on = true, h = long })
end
function M.up()
  if not lies then return end
  lies = nil
  M.put('lie:' .. M.me(), { on = false })
end
function M.lying() return lies ~= nil end
function M.awake()
  local out = {}
  for no, name in pairs(present) do if not lying[no] then out[#out + 1] = name end end
  table.sort(out)
  return out
end

-- All of you slept: your hours go by.
function M.wake()
  local l = lies
  lies = nil
  if not l then return end
  M.put('lie:' .. M.me(), { on = false })
  l.fn()
end

------------------------------------------------------------------------------------------
-- starting over: when all who are on the road say so within a minute (the server counts)

M.OVER_S = 60                -- s a wish stands (the server's number)
function M.over() local b = sh.book() if b then b.on.send({ o = 'over', on = true }) end end
function M.asks(t)
  if not t.on then over = nil return end
  local mine = t.by == M.me() or over ~= nil and over.mine and os.clockhp() - over.t < M.OVER_S
  over = { by = M.name(t.by), mine = mine, left = type(t.left) == 'table' and t.left or {}, t = os.clockhp() }
  if t.by ~= M.me() and not mine then sh.say(over.by .. ' wants to start over: phone (K), Road') end
end
-- For the phone: { asks (whose wish), waits (the names you wait for), away (who has been on this road and isn't here) }.
function M.overView()
  if over and os.clockhp() - over.t > M.OVER_S then over = nil end
  local away = {}
  for no, name in pairs(sh.names()) do if tonumber(no) ~= M.me() and not present[tonumber(no)] then away[#away + 1] = name end end
  table.sort(away)
  return { asks = over and not over.mine and over.by or nil, waits = over and over.mine and table.concat(over.left, ', ') or nil, away = away[1] and table.concat(away, ', ') or nil }
end

local function first() for no in pairs(present) do if no < M.me() then return false end end return true end

------------------------------------------------------------------------------------------

function M.update(dt)
  if not (M.on() and sh.live()) then return end
  local s = area('world').shared()
  area('world').tellWrecks(dt)
  publishT, clockT, watchT = publishT + dt, clockT + dt, watchT + dt
  if watchT > 0.3 then
    watchT = 0
    area('world').watchBoots(function(tid) return notes()[tid] ~= nil end)
  end
  if publishT > M.PUBLISH_S then
    publishT = 0
    if s and (M.note('plan') and M.note('plan').done or area('world').roaming()) then
      local l = list(s)
      if #l > 0 then sh.book():plan(l, function(e) return bytes(e) + 1 end) end
    end
    M.setClock()
  end
  if clockT > M.CLOCK_S then
    clockT = 0
    local h = first() and M.hours()
    if h then M.put('clock', { h = h, at = os.time() + offset }) end
  end
  if lies then
    nightT = #M.awake() == 0 and nightT + dt or 0
    -- (the first of you writes the hour down, the others read it)
    if nightT > M.NIGHT_S and first() then
      M.put('clock', { h = (M.hours() or 0) + lies.long, at = os.time() + offset, slept = lies.long })
      M.wake()
    end
  end
end

return M
