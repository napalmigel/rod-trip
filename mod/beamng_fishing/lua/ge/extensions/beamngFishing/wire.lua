-- What anglers on one server tell each other (pure rules; company.lua draws the others and looks after the sending,
-- session.lua is BeamMP's side, server/RodTrip the plugin that passes it on):
--   a pose, a few times a second while your rod is out: where you stand and look, your rod and reel and how they're held and
--   loaded, what's on the end of your line and where, the fish on it;
--   your things lying about: what each is, where and how it lies, sent when that changes;
--   what goes from hand to hand (gift.lua, sharing.lua).
-- Everything is whole numbers (centimetres, thousandths of a radian, ten-millionths of a degree), so it's short and means the
-- same to everyone. On BeamNG.Earth a place is a latitude, a longitude and a height: every player's world has an origin of its
-- own there. Nothing that comes in is trusted: what isn't a rod, a fish, a number we know is dropped (readPose, readThing).
local gear = require('beamngFishing/gear')
local hearth = require('beamngFishing/hearth')
local freshness = require('beamngFishing/freshness')
local species = require('beamngFishing/species')
local M = {}

M.V = 2                     -- the protocol: everyone on a server has the same (server/RodTrip/main.lua too)
M.POSE_S = 0.2              -- s between two poses with the rod out
M.IDLE_S = 3                -- s ... with it away: only so the others know ...
M.NEAR_S = 0.5              -- s ... or somebody is near enough to be handed something (NEAR_M)
M.NEAR_M = 40
M.THINGS_S = 0.2            -- s between two looks at your things (what moved is sent)
M.DELAY_S = 0.3             -- s behind the others are drawn: there are two poses to go between, though one comes late
M.LOST_S = 8                -- s without a word: they aren't drawn
M.CATCH_UP = 1.5            -- x: how fast a held-up angler goes after what was missed
M.CLOCKS_APART = 0.02       -- s a second: how fast a longer way is believed
M.MOVED_CM = 2              -- a thing that moved less lies still
M.TURNED = 0.03             -- ... or turned less (its axes, 1 long)
M.OVER_M = 1.5              -- m over the ground: higher up a thing's height is told as it is only
M.MAX_THINGS = 60           -- of one player's drawn (more: the nearest to them, as they were sent)
M.PER_TICK = 12             -- things sent at once: the rest at the next look
M.REACH_CM = 20000          -- the line's end, a fish: no farther than this from its angler

M.PHASES = { 'off', 'ready', 'charging', 'flying', 'waiting', 'nibble', 'bite', 'hooked', 'landing', 'result' }
local phaseNo = {}
for i, p in ipairs(M.PHASES) do phaseNo[p] = i end
M.ENDS = { bobber = true, lure = true, sinker = true, fish = true }      -- (what the line ends in)

local function int(v) return math.floor(v + 0.5) end
local function num(v, lo, hi)
  if type(v) ~= 'number' or v ~= v or v < lo or v > hi then return nil end
  return v
end
local function str(v) return type(v) == 'string' and #v <= 24 and v:match('^[%w_]+$') and v or nil end

------------------------------------------------------------------------------------------
-- places. frame: { geo = fn(x, y, z) -> lat, lon, h; game = fn(lat, lon, h) -> x, y, z } on BeamNG.Earth, {} elsewhere.

-- A point of the game's world as it's sent: { on (1: BeamNG.Earth, 0: any other map), a, b, c }.
function M.place(frame, x, y, z)
  if frame.geo then
    local lat, lon, h = frame.geo(x, y, z)
    if not lat then return nil end
    return { 1, int(lat * 1e7), int(lon * 1e7), int((h or 0) * 100) }
  end
  return { 0, int(x * 100), int(y * 100), int(z * 100) }
end

-- ... and one in a car: { 2, x, y, z (cm in the car's own frame: places.frame), the car, as the server calls it ('0-1') }. It's
-- told once, however far the car goes.
M.CAR_CM = 3000             -- no farther than this from the car's middle
local function carId(v) return type(v) == 'string' and #v <= 12 and v:match('^%d+%-%d+$') or nil end
function M.onCar(car, x, y, z) return { 2, int(x * 100), int(y * 100), int(z * 100), car } end

function M.readPlace(p)
  if type(p) ~= 'table' then return nil end
  if p[1] == 2 then
    local x, y, z, car = num(p[2], -M.CAR_CM, M.CAR_CM), num(p[3], -M.CAR_CM, M.CAR_CM), num(p[4], -M.CAR_CM, M.CAR_CM), carId(p[5])
    return x and y and z and car and { 2, x, y, z, car } or nil
  end
  local on, a, b, c = p[1], num(p[2], -9.1e8, 9.1e8), num(p[3], -1.81e9, 1.81e9), num(p[4], -2e6, 2e6)
  if (on ~= 0 and on ~= 1) or not (a and b and c) then return nil end
  return { on, a, b, c }
end

-- ... and back in this player's world: x, y, z, or nil (another kind of map, no world yet).
function M.toGame(frame, p)
  if p[1] == 2 then return nil end
  if p[1] == 1 then
    if not frame.game then return nil end
    return frame.game(p[2] / 1e7, p[3] / 1e7, p[4] / 100)
  end
  if frame.game then return nil end
  return p[2] / 100, p[3] / 100, p[4] / 100
end

------------------------------------------------------------------------------------------
-- poses

-- o: time (s, your own clock: only its steps matter); phase; at (M.place: the eyes); yaw (the way they look, clockwise from north), look (up +) rad; rod, reel (ids); pitch, load
-- (the rod's: rig.pose's pitch and tension); wind, run (rad/s: the handle, the spool running back); rest (it lies in a bank
-- stick: at is the stick's fork); finish = {
-- kind, x, y, z } (m from the eyes: the line's end); pull (0..1+: the line's tension); fish = { id, len, gold, fwd, up }; car,
-- seat: sitting in one (the server's name for it, the game's for the seat).
function M.pose(o)
  local t = { s = int((o.time or 0) * 1000), h = phaseNo[o.phase] or 1, p = o.at, y = int(o.yaw * 1000), l = int((o.look or 0) * 1000),
    v = o.seat and o.car or nil, j = o.car and o.seat or nil }
  if o.phase == 'off' or not o.rod then return t end
  if o.rest then t.q = 1 end
  t.r, t.e = o.rod, o.reel
  t.a, t.b = int((o.pitch or 0) * 1000), int((o.load or 0) * 100)
  if (o.wind or 0) > 0.05 then t.w = int(o.wind * 10) end
  if (o.run or 0) > 0.05 then t.o = int(o.run * 10) end
  local f = o.finish
  if f then t.f = { f.kind, int(f.x * 100), int(f.y * 100), int(f.z * 100), int((o.pull or 0) * 100) } end
  local c = o.fish
  if c then
    t.c = { c.id, int((c.len or 0.4) * 100), c.gold and 1 or 0, int(c.fwd.x * 100), int(c.fwd.y * 100), int(c.fwd.z * 100),
      int(c.up.x * 100), int(c.up.y * 100), int(c.up.z * 100) }
  end
  return t
end

-- A direction of hundredths as { x, y, z }, 1 long; nil when it has none.
local function dir(a, b, c)
  if not (num(a, -110, 110) and num(b, -110, 110) and num(c, -110, 110)) then return nil end
  local l = math.sqrt(a * a + b * b + c * c)
  if l < 50 then return nil end
  return { x = a / l, y = b / l, z = c / l }
end

-- What came in, checked: a pose with everything in m, rad and rad/s, or nil.
function M.readPose(t)
  if type(t) ~= 'table' then return nil end
  local phase, at = M.PHASES[t.h], M.readPlace(t.p)
  local yaw, look, time = num(t.y, -7000, 7000), num(t.l, -1600, 1600), num(t.s, 0, 1e12)
  if not (phase and at and at[1] ~= 2 and yaw and look and time) then return nil end
  local o = { time = time / 1000, phase = phase, at = at, yaw = yaw / 1000, look = look / 1000 }
  local car, seat = carId(t.v), str(t.j)
  if car and seat then o.car, o.seat = car, seat end
  local rod, reel = gear.rod(str(t.r)), gear.reel(str(t.e))
  if not (rod and reel) then o.phase = 'off' return o end
  o.rod, o.reel, o.rest = rod.id, reel.id, t.q == 1
  o.pitch, o.load = (num(t.a, -3200, 3200) or 550) / 1000, (num(t.b, 0, 200) or 0) / 100
  o.wind, o.run = (num(t.w, 0, 400) or 0) / 10, (num(t.o, 0, 400) or 0) / 10
  local f = t.f
  if type(f) == 'table' and M.ENDS[f[1]] then
    local x, y, z = num(f[2], -M.REACH_CM, M.REACH_CM), num(f[3], -M.REACH_CM, M.REACH_CM), num(f[4], -M.REACH_CM, M.REACH_CM)
    if x and y and z then o.finish = { kind = f[1], x = x / 100, y = y / 100, z = z / 100, pull = (num(f[5], 0, 200) or 0) / 100 } end
  end
  local c = t.c
  if type(c) == 'table' and str(c[1]) and species.byId[c[1]] then
    local fwd, up = dir(c[4], c[5], c[6]), dir(c[7], c[8], c[9])
    local len = num(c[2], 1, 400)
    if fwd and up and len then o.fish = { id = c[1], len = len / 100, gold = c[3] == 1, fwd = fwd, up = up } end
  end
  if o.finish and o.finish.kind == 'fish' and not o.fish then o.finish = nil end
  return o
end

local function mix(a, b, u) return a + (b - a) * u end
function M.mixAngle(a, b, u)
  local d = (b - a + math.pi) % (2 * math.pi) - math.pi
  return a + d * u
end
local function mixDir(a, b, u)
  local x, y, z = mix(a.x, b.x, u), mix(a.y, b.y, u), mix(a.z, b.z, u)
  local l = math.sqrt(x * x + y * y + z * z)
  if l < 0.05 then return u < 0.5 and a or b end
  return { x = x / l, y = y / l, z = z / l }
end

-- Between two poses (u: 0 the first .. 1 the second). What can't be halved (the phase, the rod, a cast that landed) is the
-- second's once it's there.
function M.between(a, b, u)
  if u <= 0 then return a end
  if u >= 1 then return b end
  local o = { phase = a.phase, yaw = M.mixAngle(a.yaw, b.yaw, u), look = mix(a.look, b.look, u), rod = a.rod, reel = a.reel,
    rest = a.rest }
  o.at = a.at[1] == b.at[1] and { a.at[1], mix(a.at[2], b.at[2], u), mix(a.at[3], b.at[3], u), mix(a.at[4], b.at[4], u) } or b.at
  if not a.rod then return o end
  if not b.rod or a.rod ~= b.rod then o.pitch, o.load, o.wind, o.run, o.finish, o.fish = a.pitch, a.load, a.wind, a.run, a.finish, a.fish return o end
  o.pitch, o.load, o.wind, o.run = mix(a.pitch, b.pitch, u), mix(a.load, b.load, u), mix(a.wind, b.wind, u), mix(a.run, b.run, u)
  local f, g = a.finish, b.finish
  if f and g and f.kind == g.kind then
    o.finish = { kind = f.kind, x = mix(f.x, g.x, u), y = mix(f.y, g.y, u), z = mix(f.z, g.z, u), pull = mix(f.pull, g.pull, u) }
  else o.finish = f end
  local c, d = a.fish, b.fish
  if c and d and c.id == d.id then
    o.fish = { id = c.id, len = c.len, gold = c.gold, fwd = mixDir(c.fwd, d.fwd, u), up = mixDir(c.up, d.up, u) }
  else o.fish = c end
  return o
end

-- One player's poses as they come in (now: s, this player's own clock).
function M.track() return { list = {} } end
function M.push(tr, now, pose)
  local l = tr.list
  -- They come over TCP, in order, but in clumps: each is put where it was sent, by the sender's clock. How far that is from ours:
  -- the least ever seen (the quickest message), let out a little all the time (two clocks run apart, a way gets longer).
  local ahead = now - pose.time
  local last = l[#l]
  if not tr.ahead or (last and pose.time < last.sent) then            -- (the first; a sender that began anew)
    tr.ahead, tr.list = ahead, {}
    l = tr.list
  else tr.ahead = math.min(ahead, tr.ahead + M.CLOCKS_APART * (now - tr.heard)) end
  l[#l + 1] = { t = pose.time + tr.ahead, sent = pose.time, pose = pose }
  while #l > 16 do table.remove(l, 1) end
  tr.heard = now
end

-- How they are now: a pose, or nil (nothing heard, or not for LOST_S).
function M.at(tr, now)
  local l = tr.list
  if #l == 0 or now - (tr.heard or -1e9) > M.LOST_S then return nil end
  -- the moment shown: DELAY_S ago. With a message late it stops at the last one there is, and then hurries after (CATCH_UP) rather
  -- than jump
  local want = now - M.DELAY_S
  local gone = now - (tr.seen or -1e9)
  local t = want
  if gone >= 0 and gone < 0.5 and want - tr.play < 1 then t = math.min(want, tr.play + gone * M.CATCH_UP) end
  t = math.min(t, math.max(l[#l].t, tr.play or -1e9))
  tr.play, tr.seen = t, now
  if t <= l[1].t then return l[1].pose end
  for i = #l, 1, -1 do
    if l[i].t <= t then
      local a, b = l[i], l[i + 1]
      if not b then return a.pose end
      return M.between(a.pose, b.pose, (t - a.t) / math.max(1e-6, b.t - a.t))
    end
  end
end

------------------------------------------------------------------------------------------
-- things

-- A thing (kind, data: items.lua's) as what it looks like: { 'fish', species, len (cm), gold, g, grade } ..., or nil: not sent.
-- level: the cooler's.
M.GRADES = { 'Alive', 'Fresh', 'Good', 'Stale', 'Spoiled' }
M.STEPS = 20                -- how finely a fish on somebody's grate is told: of the time it takes
function M.what(kind, d, level)
  d = d or {}
  if kind == 'fish' then
    if d.junk then return { 'junk', d.id } end
    local grade, no = freshness.grade(d), 0
    for i, g in ipairs(M.GRADES) do if g == grade then no = i end end
    return { 'fish', d.id, int((d.len or 0.4) * 100), d.gold and 1 or 0, int((d.kg or 0) * 1000), no }
  end
  if kind == 'rod' then return { 'rod', d.id, d.reel or (gear.rod(d.id) or {}).comes } end
  if kind == 'reel' then return { 'reel', d.id } end
  if kind == 'pack' then return { 'pack', d.id } end
  if kind == 'fire' then                               -- (how high it burns, wood in it or hot enough to cook, the fish on it)
    local w = { 'thing', 'fire', d.lit and 1 or 0, int(hearth.flames(d) * 5), hearth.hot(d) and 2 or d.fuel and 1 or 0 }
    local g = d.grill
    if g then
      w[6], w[7], w[8] = g.c.id, int((g.c.len or 0.35) * 100), g.c.gold and 1 or 0
      w[9], w[10] = math.min(40, math.floor(hearth.food(g) * M.STEPS)), g.turned and 1 or 0
    end
    return w
  end
  -- (a part off a car: as big as it is, half its box in cm, how it looks packed, what it's called)
  if kind == 'part' and type(d.half) == 'table' then
    return { 'thing', 'part', 0, int(d.half[1] * 100), int(d.half[2] * 100), int(d.half[3] * 100), require('beamngFishing/trip/parts').packOf(d), tostring(d.name or ''):gsub('[%c<>]', ''):sub(1, 40) }
  end
  return { 'thing', kind, d.lit and 1 or 0, level }
end

-- How it's drawn: what places.look takes ({ kind, c or rec }), and whether it's lit. known: a set of the models there are
-- (props.lua's names). Then what else is told of it: { g, grade } of a fish, { level } of a cooler, a fire's { flames, fuel, hot,
-- fish = { id, len, gold, u (0 raw .. 1 done), turned } }. nil: nothing we know.
function M.looks(w, known)
  if type(w) ~= 'table' then return nil end
  local kind, id = w[1], str(w[2])
  if not id then return nil end
  if kind == 'fish' then
    local len = num(w[3], 1, 400)
    if not (species.byId[id] and len) then return nil end
    return { kind = 'fish', c = { id = id, len = len / 100, gold = w[4] == 1 } }, false, { g = num(w[5], 1, 1e6), grade = M.GRADES[w[6]] }
  elseif kind == 'junk' then
    return known['junk_' .. id] and { kind = 'fish', c = { id = id, junk = true } } or nil
  elseif kind == 'rod' then
    local reel = gear.reel(str(w[3]))
    return gear.rod(id) and reel and { kind = 'gear', rec = { kind = 'rod', id = id, reel = reel.id } } or nil
  elseif kind == 'reel' then
    return gear.reel(id) and { kind = 'gear', rec = { kind = 'reel', id = id } } or nil
  elseif kind == 'pack' then
    return known['pack_' .. id] and { kind = 'gear', rec = { kind = 'bait', id = id } } or nil
  elseif kind == 'thing' and id == 'part' then
    local h = { num(w[4], 1, 300), num(w[5], 1, 300), num(w[6], 1, 300) }
    if not (h[1] and h[2] and h[3] and str(w[7])) then return nil end
    return { kind = 'gear', rec = { kind = 'camp', id = 'part', half = { h[1] / 100, h[2] / 100, h[3] / 100 }, pack = w[7], name = type(w[8]) == 'string' and w[8]:gsub('[%c<>]', ''):sub(1, 40) or nil } }
  elseif kind == 'thing' then
    if not known[id] then return nil end
    local more
    if id == 'fire' then
      more = { flames = (num(w[4], 0, 5) or 5) / 5, fuel = w[5] ~= 0, hot = w[5] == 2 }
      local len = num(w[7], 1, 400)
      if str(w[6]) and species.byId[w[6]] and len then
        more.fish = { id = w[6], len = len / 100, gold = w[8] == 1, u = (num(w[9], 0, 40) or 0) / M.STEPS, turned = w[10] == 1 }
      end
    elseif id == 'cooler' then more = { level = num(w[4], 1, 9) } end
    return { kind = id }, w[3] == 1, more
  end
end

-- A thing as it's sent. key: a number of its own; what: M.what's; at: M.place of its middle; fwd, up: its model's y and z;
-- o: { open (others may pick it up), held (in its owner's hands, on their line), used (somebody sits in it), over (m its middle is
-- over its owner's ground: yours can be higher or lower there, by the snow or by how finely the land is drawn) }.
function M.thing(key, what, at, fwd, up, o)
  local h = o and not o.held and num(o.over, -M.OVER_M, M.OVER_M)
  return { k = key, w = what, p = at, d = { int(fwd.x * 100), int(fwd.y * 100), int(fwd.z * 100), int(up.x * 100), int(up.y * 100),
    int(up.z * 100) }, o = o and o.open and 1 or nil, s = o and (o.held and 1 or o.used and 2) or nil,
    h = h and int(h * 100) or nil }
end

function M.readThing(t, known)
  if type(t) ~= 'table' or not num(t.k, 0, 1e9) or type(t.d) ~= 'table' then return nil end
  local look, lit, more = M.looks(t.w, known)
  local at, d = M.readPlace(t.p), t.d
  local fwd, up = dir(d[1], d[2], d[3]), dir(d[4], d[5], d[6])
  if not (look and at and fwd and up) then return nil end
  return { key = t.k, look = look, lit = lit == true, more = more or {}, at = at, fwd = fwd, up = up, open = t.o == 1, held = t.s == 1, used = t.s == 2,
    over = num(t.h, -M.OVER_M * 100, M.OVER_M * 100) and t.h / 100 or nil }
end

-- Is it still as it was sent? (a, b: M.thing's; not on the same kind of map: no.) On BeamNG.Earth MOVED_CM is in its units: a
-- ten-millionth of a degree is about a centimetre.
function M.same(a, b)
  if a.p[1] ~= b.p[1] or a.p[5] ~= b.p[5] or a.o ~= b.o or a.s ~= b.s then return false end
  for i = 2, 4 do if math.abs(a.p[i] - b.p[i]) > M.MOVED_CM then return false end end
  for i = 1, 6 do if math.abs(a.d[i] - b.d[i]) > M.TURNED * 100 then return false end end
  for i = 1, 10 do if a.w[i] ~= b.w[i] then return false end end
  return true
end

-- What to send of my things now: { add = { thing ... }, gone = { key ... } }, or nil when nothing changed. sent: what the
-- others have (key -> thing), brought up to date here; now: key -> thing.
function M.changes(sent, now)
  local add, gone = {}, {}
  for key, t in pairs(now) do
    if not (sent[key] and M.same(sent[key], t)) and #add < M.PER_TICK then
      add[#add + 1], sent[key] = t, t
    end
  end
  for key in pairs(sent) do
    if not now[key] then gone[#gone + 1], sent[key] = key, nil end
  end
  if #add == 0 and #gone == 0 then return nil end
  return { add = add, gone = gone }
end

-- BeamMP's launcher (2.8) stops dead on a long message with these two letters next to each other: written another way that
-- JSON reads the same.
function M.safe(json) return (json:gsub('Zp', 'Z\\u0070')) end

return M
