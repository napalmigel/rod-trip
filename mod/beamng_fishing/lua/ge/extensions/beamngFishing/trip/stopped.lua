-- Those who stopped: every few kilometres one of the others sits by the road, a unit like you that ran out of charge there, in a hi-vis vest, facing the way it wanted to go. Its memory card is
-- still in it (E): what it thought last, and a place, where it left what it couldn't carry. Hold the left mouse and lend it a little of your own charge: it wakes for a moment, says a
-- few words, and sleeps again. What it left lies there in a tool case, better things than by the road (the case is opened like No. 7's lunchboxes).
-- Nothing is put by hand: where one sits and where its case is come from spots.lua's places (any map's), its words from parts (director.lua) with the real names of the places round it.
--   state.units = { { n (its number), x, y, z, fx, fy (it faces that way), look (1..3), card, woken, goal, from, case = { x, y, z, a, kind, open } } ... }, state.unitKm: the next one's due then
-- The rules are pure (tests/test_stopped.lua); career.lua calls the rest.
local market = require('beamngFishing/market')
local director = require('beamngFishing/trip/director')

local M = {}

M.FIRST_KM = { 1.0, 2.0 }   -- km driven till the first one ...
M.EVERY_KM = { 3.0, 5.5 }   -- ... and from one to the next
M.AHEAD_M = { 130, 340 }    -- m before you it comes to sit: as big as a pin there, or behind a bend
M.APART_M = 700             -- m between two of them
M.PERCH_KM = 0.35           -- km one is overdue: then the road's very edge will do (a road between rails and walls has no verge a car could stand on)
M.PERCH = { 0.9, 0.35, -0.25 }   -- m beyond the road's edge, the first that's free
M.CASE_M = { 220, 2200 }    -- m from it its case is
M.SEE_M = 260               -- m: it's drawn from this near ...
M.REACH_M = 3.0             -- ... and reached from this near
M.GIVE = 0.05               -- of your charge it takes to wake it ...
M.KEEP = 0.08               -- ... and what you must have over that
M.GIVE_S = 2.4              -- s you hold the plug
M.AWAKE_S = 20              -- s it stays with you
M.NECK = { 0, -0.026, 0.634 }   -- m: where the head goes on the body (trip_career.py: NECK, less UNIT_LOW)
M.HANG, M.ASIDE = -0.78, 0.16   -- rad: how it hangs, asleep
M.LOOK_UP, M.LOOK_SIDE = 0.55, 1.15   -- rad: as far as it looks up and round at you, awake
M.HEAD_S = 0.7              -- s its head takes to follow
M.CASH = { 20, 55 }         -- $ in a case
M.THINGS = 3
M.LOOKS = 3
M.KINDS = { barn = 4, yard = 3, camp = 2, station = 1.5, ['end'] = 1 }   -- where a case is hidden: how gladly

-- What may be in a case (tins.lua's entries): better than a lunchbox's
M.TABLE = {
  { id = 'carbattery', w = 3, charge = 0.75, cond = 0.8 }, { id = 'gasket', w = 3 }, { id = 'jerrycan', of = 'fuel', l = 10, w = 3 }, { id = 'jerrycan', of = 'oil', l = 4, w = 2 },
  { id = 'jerrycan', of = 'coolant', l = 8, w = 2 }, { id = 'mustard', w = 1 }, { id = 'powerbank', w = 2, charge = 0.8 }, { id = 'debender', w = 1 }, { id = 'lantern', w = 1 },
  { id = 'cigar', w = 1.5 }, { id = 'beer', w = 1.5 }, { bait = 'shrimp', n = 8, w = 1.5 }, { bait = 'spinner', n = 1, w = 1 }, { id = 'chair', w = 0.7 },
}

------------------------------------------------------------------------------------------
-- its words: parts that fit together. vars: from, goal (names of places), n, day, pct, dist, way, friend, car

M.CARD = {
  start = { '#log# #thought# #left#', '#log# #log2# #left#', '#thought# #log# #left#', '#log# #left# #thought#' },
  log = { 'Day #day#, #sky#. #did#', 'Day #day#. #did#', '#did# #sky.cap# all day.', 'Day #day#. #sky.cap#. #did#', 'Left #from# this morning, #sky#. #did#' },
  log2 = { '#did#', 'After that, #small#.' },
  sky = { 'clear', 'dust in the air', 'wind, no clouds', 'too warm for the fan', 'a sky like a blue screen', 'haze', 'one cloud, going the other way' },
  did = { 'Walked from #from#, nobody passed.', 'The car quit after #from#. I went on on foot.', '#pct# % left. Sat down to save the rest.', 'My left knee reports an error. It is right.',
    'Waited for #friend# at #from#. It had the charger.', 'Counted #n# parked cars. None of them mine.', 'Tried to flag down a plastic bag.', 'Found a socket. It was a painted one.',
    'Turned the radio on: the same song since spring.', 'Got as far as here. #goal.cap# is farther.', 'The map says a shop. There is a sign that says shop.' },
  small = { 'nothing, which was nice', '#n# crows', 'a door banging somewhere, all afternoon', 'my shadow, longer than me', 'the sprinklers at #from#, still on time', 'a phone ringing in a parked car' },
  thought = { 'The lamps in town still come on at six.', 'I keep to the right side of the road. Somebody has to.', 'Nobody has asked me for a receipt in a long time.', 'I think they meant to come back. The beds are made.',
    'My firmware is out of date and I feel fine.', 'If this is standby, I do not mind it.', 'I still slow down at the school.', 'It is quieter than they said it would be.', 'I was built to sort parcels. There are still some.',
    'Someone has watered the plants at #from#. It was not me.', 'I have been saving a joke for #friend#.' },
  left = { '#what.cap# is #spot#, #dist# #way# of here. #invite#', 'I left #what# #spot#, #dist# #way# of here. #invite#', 'Too heavy to carry on: #what#. It is #spot#, #dist# #way# of here. #invite#' },
  what = { 'my case', 'what I could not carry', 'the good stuff', 'a case with my tools', 'all I had left' },
  invite = { 'If you read this, it is yours.', 'Take it. I have what I need: a view.', 'Do not let it rust.', '#friend.cap# would have wanted it, but #friend# is late.', 'Leave the case. I like the case.', 'You will need it more than I do.', '' },
}
M.SPOTS = {                 -- where the case is, by the kind of place
  barn = { 'in the shed', 'under the roof there, at the back', 'in the barn, by the wall' }, yard = { 'at the workshop', 'in the yard, behind the cars', 'by the garage wall' },
  station = { 'at the gas station, by the wall', 'behind the gas station' }, camp = { 'at the picnic place', 'by the tables', 'at the camp' }, ['end'] = { 'where the track ends' },
}
M.WAKE = {
  start = { '#hello# #ask# #bye#', '#hello# #tell# #bye#', '#hello# #tell# #ask#' },
  hello = { 'Oh. Hello.', 'Is it evening?', 'You are not #friend#.', '#pct# percent. That is generous.', 'Hm. Still here.', 'I was not asleep. I was buffering.', 'Did I miss the bus?', 'One moment. Finding my hands.' },
  ask = { 'Did they come back?', 'Is the water still there?', 'What year is it? No, do not tell me.', 'Is that your car? I am sorry.', 'Do the lamps still come on at six?', 'Did you see #friend# on the road?', 'Is it far to #goal#? It was always far to #goal#.' },
  tell = { 'I dreamed of a parking lot. It was full.', 'I was on my way to #goal#. Tell them I am nearly there.', 'The card is yours, if you did not take it already. You did. Good.', 'I sat down for five minutes. It has a good view.',
    '#friend.cap# said it would only be around the corner.', 'I can feel the sun on my left side. The right one is a guess.' },
  bye = { 'Good road.', 'Mind your fuse.', 'You can let go now. It was good to boot once more.', 'Do not wait. I will run down by myself, it does not hurt.', 'If you catch a big one, tell me. I will not hear it. Tell me anyway.', 'Keep to the right side.' },
}

------------------------------------------------------------------------------------------
-- the rules (pure)

local function between(r, u) return r[1] + (r[2] - r[1]) * u end

-- km (driven) the next one is due at, after the k-th at `km`.
function M.due(seed, k, km) return km + between(k == 0 and M.FIRST_KM or M.EVERY_KM, director.roll(seed, 'unit due', k)) end

-- ... or at the road's very edge, where no car could stand: a place before you, in sight of the road's middle. nodes: the road graph's; ground(x, y, z) -> the height under a point; free(a, b): nothing
-- between two points, nor over the first.
function M.perch(nodes, pos, dir, units, ground, free)
  local list = {}
  for id, n in pairs(nodes) do
    local dx, dy = n.pos.x - pos.x, n.pos.y - pos.y
    local d = math.sqrt(dx * dx + dy * dy)
    local a = d > 0 and (dx * dir.x + dy * dir.y) / d or 0
    local ok = d >= M.AHEAD_M[1] and d <= M.AHEAD_M[2] and a > 0.6
    for _, u in ipairs(units or {}) do ok = ok and (u.x - n.pos.x) ^ 2 + (u.y - n.pos.y) ^ 2 > M.APART_M ^ 2 end
    local to = ok and nodes[next(n.links or {}) or 0]
    if to then list[#list + 1] = { s = a - math.abs(d - 220) / 400, id = tostring(id), n = n, to = to } end
  end
  table.sort(list, function(a, b) if a.s ~= b.s then return a.s > b.s end return a.id < b.id end)
  for i = 1, math.min(8, #list) do
    local n, to = list[i].n, list[i].to
    local wx, wy = to.pos.x - n.pos.x, to.pos.y - n.pos.y
    local l = math.max(1e-6, math.sqrt(wx * wx + wy * wy))
    for _, out in ipairs(M.PERCH) do
      for side = 1, -1, -2 do
        local r = side * ((n.radius or 4) + out) / l
        local x, y = n.pos.x + wy * r, n.pos.y - wx * r
        local z = ground(x, y, n.pos.z + 1.5)
        if z and math.abs(z - n.pos.z) < 0.6 and free(vec3(x, y, z + 0.75), vec3(n.pos.x, n.pos.y, n.pos.z + 0.75)) then
          return { x = x, y = y, z = z, dx = wx / l, dy = wy / l, kind = 'roadside' }
        end
      end
    end
  end
end

-- Where the next one sits: the best of places (spots.lua's) before you: at a road's edge, seen from it, ahead (dir: the way you go, unit), clear of the others. nil: nowhere now.
function M.seat(places, pos, dir, units)
  local best, bestS
  for _, p in ipairs(places) do
    local dx, dy = p.x - pos.x, p.y - pos.y
    local d = math.sqrt(dx * dx + dy * dy)
    local ok = p.car and (p.kind == 'roadside' or p.kind == 'end') and p.sees ~= false and d >= M.AHEAD_M[1] and d <= M.AHEAD_M[2]
    local a = d > 0 and (dx * dir.x + dy * dir.y) / d or 0
    ok = ok and a > 0.6
    for _, u in ipairs(units or {}) do ok = ok and (u.x - p.x) ^ 2 + (u.y - p.y) ^ 2 > M.APART_M ^ 2 end
    if ok then
      local s = a - math.abs(d - 220) / 400
      if not bestS or s > bestS then best, bestS = p, s end
    end
  end
  return best
end

-- Where its case is: one of places a walk or a short drive from it, rather under a roof and where nobody looks; r: 0..1. nil: none.
function M.hide(places, from, r)
  local list, sum = {}, 0
  for _, p in ipairs(places) do
    local d = math.sqrt((p.x - from.x) ^ 2 + (p.y - from.y) ^ 2)
    local w = M.KINDS[p.kind]
    if w and (not p.car or p.kind == 'end') and d >= M.CASE_M[1] and d <= M.CASE_M[2] then
      w = w * (p.inside and 2.5 or 1)
      list[#list + 1], sum = { p, w }, sum + w
    end
  end
  local at = r * sum
  for _, e in ipairs(list) do
    at = at - e[2]
    if at < 0 then return e[1] end
  end
  return list[#list] and list[#list][1]
end

-- A number none of the others has (7 is taken).
function M.number(seed, units)
  for k = 0, 200 do
    local n = 9 + math.floor(director.roll(seed, 'unit', #units, k) * 88)
    local ok = true
    for _, u in ipairs(units) do ok = ok and u.n ~= n and u.friend ~= n end
    if ok then return n end
  end
  return 9
end

-- What its card says, and what it says itself (u: with its case, from, goal: names of places).
function M.vars(u, seed)
  local c = u.case
  local r = function(k) return director.roll(seed, 'unit', u.n, k) end
  local v = { n = 3 + math.floor(r('count') * 40), day = 40 + math.floor(r('day') * 900), pct = 2 + math.floor(r('pct') * 9), friend = 'Unit ' .. u.friend, from = u.from or 'the last place', goal = u.goal or 'the end of the road' }
  if c then
    local dx, dy = c.x - u.x, c.y - u.y
    local d = math.sqrt(dx * dx + dy * dy)
    v.dist, v.way = d < 950 and string.format('%d m', math.floor(d / 50 + 0.5) * 50) or string.format('%.1f km', d / 1000), ({ N = 'north', NE = 'north-east', E = 'east', SE = 'south-east', S = 'south',
      SW = 'south-west', W = 'west', NW = 'north-west' })[market.compass(dx, dy)] or 'that way'
    local s = M.SPOTS[c.kind] or M.SPOTS['end']
    v.spot = s[1 + math.floor(r('spot') * #s)]
  end
  return v
end
local function tidy(s) return (s:gsub('%s+', ' '):gsub('%s+$', ''):gsub('^%s+', '')) end
function M.card(u, seed)
  local g = M.CARD
  if not u.case then                                    -- (nothing left behind: then only what it thought)
    g = setmetatable({ start = { '#log# #thought#', '#thought# #log#', '#log# #log2# #thought#' } }, { __index = M.CARD })
  end
  return tidy(director.words(g, 'start', { seed = seed, key = 'card' .. u.n, vars = M.vars(u, seed) }))
end
function M.wake(u, seed)
  local v = M.vars(u, seed)
  v.pct = math.floor(M.GIVE * 100 + 0.5)
  return tidy(director.words(M.WAKE, 'start', { seed = seed, key = 'wake' .. u.n, vars = v }))
end

------------------------------------------------------------------------------------------
-- the game

local cx, st, tins
local giving = nil          -- { u, t }: the plug held to one
local awake = {}            -- [n] = s left
local shown = nil           -- its words on screen: { title, text, t }
local heads = {}            -- [n] = { tilt, turn } as drawn now
local lastPos = nil

local function robot() local r = cx.area('robot') return r and r.state and r.state() or nil end

local function show(title, text, s) shown = { title = title, text = text, t = s } cx.send() end

local function add(state, p, pos)
  local spots = require('beamngFishing/trip/spots')
  local seed = cx.trip().seed
  local n = M.number(seed, state.units)
  local u = { n = n, x = p.x, y = p.y, z = p.z, look = 1 + math.floor(director.roll(seed, 'look', n) * M.LOOKS) }
  u.friend = M.number(seed, { unpack(state.units), { n = n } })
  -- (it faces the road)
  local a, b = map.findClosestRoad(vec3(p.x, p.y, p.z))
  local nodes = map.getMap().nodes
  local fx, fy = p.dx or 0, p.dy or 1
  if a and b and nodes[a] and nodes[b] then
    local A, B, P = vec3(nodes[a].pos), vec3(nodes[b].pos), vec3(p.x, p.y, p.z)
    local ab = B - A
    local t = math.max(0, math.min(1, (P - A):dot(ab) / math.max(1e-6, ab:dot(ab))))
    local d = A + ab * t - P
    local l = math.sqrt(d.x * d.x + d.y * d.y)
    if l > 0.5 then fx, fy = d.x / l, d.y / l end
  end
  u.fx, u.fy = fx, fy
  local road = state.road
  local g = road and road.stops[state.leg or 0]
  local was = road and (road.stops[(state.leg or 1) - 1] or road.start)
  u.goal, u.from = g and g.name, was and was.name
  local c = M.hide(spots.near(vec3(p.x, p.y, p.z), M.CASE_M[2]), u, director.roll(seed, 'case', n))
  if c then u.case = { x = c.x, y = c.y, z = c.z, kind = c.kind, a = director.roll(seed, 'case way', n) * 2 * math.pi } end
  state.units[#state.units + 1] = u
  if cx.commons.on() then
    local atlas = require('beamngFishing/trip/atlas')
    for _, q in ipairs(atlas.here() and { u, u.case } or {}) do q.lat, q.lon, q.h = atlas.toGeo(q.x, q.y, q.z) end
    cx.commons.put('u:' .. n, u)
  end
end
-- (with others: somebody else's game has met one, and here it sits too)
function M.another(state) state.unitKm = M.due(cx.trip().seed, #state.units, state.log.km) end

-- Once a second: is one due? state: career.lua's; pos: you; driving.
function M.slow(state, pos, driving)
  if not pos then return end
  state.units = state.units or {}
  local km = state.log.km
  state.unitKm = state.unitKm or M.due(cx.trip().seed, 0, km)
  local v = lastPos and vec3(pos) - lastPos or nil
  lastPos = vec3(pos)
  if km < state.unitKm or not driving or not v or v:length() < 3 or v:length() > 60 then return end
  local ok, spots = pcall(require, 'beamngFishing/trip/spots')
  if not ok then return end
  local p = M.seat(spots.near(pos, M.AHEAD_M[2]), pos, v:normalized(), state.units)
  if not p and km > state.unitKm + M.PERCH_KM then
    p = M.perch(map.getMap().nodes, pos, v:normalized(), state.units, spots.ground, function(a, b)
      local way = b - a
      local l = way:length()
      return castRayStatic(a, way / l, l) >= l - 0.05 and castRayStatic(a, vec3(0, 0, 1), 1.2) >= 1.15
    end)
  end
  if not p then return end
  add(state, p, pos)
  state.unitKm = M.due(cx.trip().seed, #state.units, km)
end

-- Is there one within m of you whose card you haven't read?
function M.near(state, pos, m)
  for _, u in ipairs(pos and state.units or {}) do if not u.card and (u.x - pos.x) ^ 2 + (u.y - pos.y) ^ 2 < m * m then return u end end
end

-- (for tests: one at the roadside place nearest to a point) its number, or nil.
function M.put(state, pos)
  for _, p in ipairs(require('beamngFishing/trip/spots').near(pos, 600, { roadside = true })) do
    if p.car then
      state.units = state.units or {}
      add(state, p, pos)
      return state.units[#state.units]
    end
  end
end

local function readCard(u)
  local seed = cx.trip().seed
  u.card = M.card(u, seed)
  cx.sfx.play('click', 1)
  show('Unit ' .. u.n .. ' · memory card', u.card, 22)
  if u.case then cx.message('Location saved: phone (K), Road.', 6) end
  cx.save()
end

local function wake(u)
  local r = robot()
  if r then r.charge = math.max(0, r.charge - M.GIVE) end
  u.woken = true
  awake[u.n] = M.AWAKE_S
  cx.sfx.play('robotOn', 0.7, 0.85)
  show('Unit ' .. u.n, M.wake(u, cx.trip().seed), M.AWAKE_S)
  cx.emit('woken', u.n)
  cx.save()
end

local openCase
function openCase(u)
  local c = u.case
  -- (with others: the first who opens it has what's in it)
  if cx.commons.on() and u.asked ~= 'yes' then
    if u.asked then return end
    u.asked = 'asked'
    cx.commons.put('c:' .. u.n, true, function(ok)
      u.asked = ok and 'yes' or nil
      if ok then openCase(u) elseif cx.commons.note('c:' .. u.n) then c.open = true cx.banner('Already empty', 'fail') end
    end)
    return
  end
  u.asked = nil
  c.open = true
  local got, cash = {}, math.floor(between(M.CASH, math.random()) + 0.5)
  local list = {}
  for i, e in ipairs(M.TABLE) do if e.bait or tins.known(e.id) then list[#list + 1] = setmetatable({ id = i, w = e.w }, { __index = { e = e } }) end end
  for k = 1, M.THINGS do
    local o = director.pick('case', list, { seed = cx.trip().seed, key = u.n .. '/' .. k, mem = cx.mem() })
    if o then
      got[#got + 1] = o.e
      for i = #list, 1, -1 do if list[i] == o then table.remove(list, i) end end
    end
  end
  tins.spill(got, c, 0.6)
  local p = cx.P()
  p.money = p.money + cash
  cx.sfx.play('zip', 0.8, 0.6)
  cx.banner('$' .. cash .. ' and items from Unit ' .. u.n, 'open')
  cx.save()
end

local function near(camPos, camFwd, x, y, z, r)
  local d = vec3(x, y, z) - camPos
  local a = d:dot(camFwd)
  return a > 0.2 and a < M.REACH_M and (d - camFwd * a):length() < r + 0.05 * a
end

local function look(camPos, camFwd)
  local state = st()
  for _, u in ipairs(state and state.units or {}) do
    if near(camPos, camFwd, u.x, u.y, u.z + 0.45, 0.42) then
      local keys, r = {}, robot()
      if not u.card then keys[1] = { key = 'E', text = 'Read memory card' } end
      local can = r and r.charge > M.GIVE + M.KEEP
      if not u.woken then keys[#keys + 1] = { key = 'LMB', text = giving and 'Keep holding' or string.format('Hold: give %d %% of your charge', math.floor(M.GIVE * 100 + 0.5)) } end
      return { name = 'Unit ' .. u.n, detail = awake[u.n] and 'Awake' or u.woken and 'Shut down' or 'Out of charge', keys = keys,
        use = not u.card and function() readCard(u) end or nil,
        grab = not u.woken and function(down)
          if not down then giving = nil return end
          if not can then cx.banner('Your charge is too low', 'fail') return end
          giving = { u = u, t = 0 }
          cx.sfx.play('tick', 0.8, 0.7)
        end or nil }
    end
    local c = u.case
    if c and not c.open and near(camPos, camFwd, c.x, c.y, c.z + 0.12, 0.3) then
      return { name = 'Tool case', detail = u.card and 'From Unit ' .. u.n or string.format('Marked: %d', u.n), keys = { { key = 'E', text = 'Open' } }, use = function() openCase(u) end }
    end
  end
end

-- One of them: the body, the head on it (awake: up, and after you), the light in its visor.
local function drawUnit(u, eye, keep, dt)
  local k, V = 'tripUnit' .. u.n, cx.visuals
  local up, y = vec3(0, 0, 1), vec3(u.fx, u.fy, 0)
  local x = y:cross(up)
  local o = vec3(u.x, u.y, u.z)
  keep[k], keep[k .. 'h'] = true, true
  V.place(k, V.shapeOr('trip_unit' .. u.look, 'stow_chair'), { pos = o, fwd = y, up = up }, 1)
  local neck = o + x * M.NECK[1] + y * M.NECK[2] + up * M.NECK[3]
  local to = awake[u.n] and eye - neck - up * 0.12
  local tilt, turn = M.head(to and { x = to:dot(x), y = to:dot(y), z = to:dot(up) } or nil)
  local h = heads[u.n] or { tilt, turn }
  local f = 1 - math.exp(-(dt or 0) / (M.HEAD_S / 2.5))
  h[1], h[2] = h[1] + (tilt - h[1]) * f, h[2] + (turn - h[2]) * f
  heads[u.n] = h
  local ahead = y * math.cos(h[2]) - x * math.sin(h[2])
  local at = { pos = neck, fwd = ahead * math.cos(h[1]) + up * math.sin(h[1]), up = up * math.cos(h[1]) - ahead * math.sin(h[1]) }
  V.place(k .. 'h', V.shapeOr('trip_unit' .. u.look .. '_head', 'stow_ice'), at, 1)
  if awake[u.n] and awake[u.n] < M.AWAKE_S - 0.4 and (awake[u.n] > 2 or math.floor(awake[u.n] * 9) % 2 == 0) then      -- (it flickers as it goes)
    keep[k .. 'l'] = true
    V.place(k .. 'l', V.shapeOr('trip_unit_lit', 'stow_ice'), at, 1)
  end
end

local function draw(keep, _, dt)
  local state = st()
  local eye = core_camera.getPosition()
  local function there(x, y) return (x - eye.x) ^ 2 + (y - eye.y) ^ 2 < M.SEE_M ^ 2 end
  for _, u in ipairs(state and state.units or {}) do
    if there(u.x, u.y) then drawUnit(u, eye, keep, dt) end
    local c = u.case
    if c and there(c.x, c.y) then
      local k = 'tripCase' .. u.n
      keep[k] = true
      cx.visuals.place(k, cx.visuals.shapeOr(c.open and 'trip_case_open' or 'trip_case', 'stow_cooler'), { pos = vec3(c.x, c.y, c.z), fwd = vec3(math.cos(c.a), math.sin(c.a), 0), up = vec3(0, 0, 1) }, 1)
    end
  end
end

function M.update(dt)
  if giving then
    giving.t = giving.t + dt
    local s = cx.hands.looking()
    if not (s and s.name == 'Unit ' .. giving.u.n) then giving = nil
    elseif giving.t >= M.GIVE_S then
      local u = giving.u
      giving = nil
      wake(u)
    end
  end
  for n, t in pairs(awake) do
    awake[n] = t > dt and t - dt or nil
    if not awake[n] then cx.sfx.play('robotOff', 0.35, 0.8) end
  end
  if shown then
    shown.t = shown.t - dt
    if shown.t <= 0 then shown = nil cx.send() end
  end
end

function M.hud(s)
  if giving then s.gauges[#s.gauges + 1] = { id = 'give', label = 'Giving charge', value = math.min(1, giving.t / M.GIVE_S), text = '' } end
  if shown and not s.panel then s.panel = { title = shown.title, rows = { { name = shown.text } } } end
end

-- For the phone: { { n, text, d (m to its case), open } ... }, the newest first.
function M.view(pos)
  local out = {}
  for i = #(st().units or {}), 1, -1 do
    local u = st().units[i]
    if u.card then
      out[#out + 1] = { i = i, n = u.n, text = u.card, open = u.case and u.case.open == true or nil, d = u.case and pos and math.sqrt((u.case.x - pos.x) ^ 2 + (u.case.y - pos.y) ^ 2) or nil }
    end
  end
  return out
end

-- Its head: { tilt, turn } (rad; up +, to its left +) toward a point `to` (from its neck, in its own frame: x right, y ahead, z up), as far as a neck goes; nil: asleep.
function M.head(to)
  if not to then return M.HANG, M.ASIDE end
  local flat = math.sqrt(to.x * to.x + to.y * to.y)
  local turn = math.atan2(-to.x, to.y)
  return math.max(-0.5, math.min(M.LOOK_UP, math.atan2(to.z, flat))), math.max(-M.LOOK_SIDE, math.min(M.LOOK_SIDE, turn))
end

-- The word the game drives you to with (phone): the case's place of the i-th, or nil.
function M.where(i)
  local u = (st().units or {})[tonumber(i) or 0]
  return u and u.card and u.case and not u.case.open and u.case or nil
end

local tool, looker = { kinds = {}, draw = draw }, { look = look, order = 55 }
function M.setup(c, state, t)
  cx, st, tins = c, state, t
  c.commons = c.commons or require('beamngFishing/trip/commons')      -- (alone, and in the tests: it does nothing)
end
function M.on(is)
  giving, awake, shown, lastPos, heads = nil, {}, nil, nil, {}
  if is then cx.hands.register(tool) cx.hands.looker(looker) else cx.hands.unregister(tool) cx.hands.unregister(looker) end
end

return M
