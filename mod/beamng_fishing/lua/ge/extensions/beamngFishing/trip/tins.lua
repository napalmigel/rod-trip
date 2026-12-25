-- The lunchboxes (tins, for short): at every stop of a trip's road there is one, taped shut, "take what you need, leave what you can" on the tape, with a word from No. 7, a machine
-- that drove here before you in a worse car, and something it could spare. The word is kept in the phone's log. What's in a box leans to what you're short of (want), else it's the dice's.
-- A box is a model of ours in the world (no collision), looked at and opened with E; what's in it then lies beside it, yours.
-- The rules are pure (tests/test_career.lua); career.lua says where the stops are, seven.lua what No. 7 wrote.
local camp = require('beamngFishing/camp')
local seven = require('beamngFishing/trip/seven')
local M = {}

M.SEE_M = 160               -- m: a tin is drawn from this near ...
M.REACH_M = 2.6             -- ... and opened from this near
M.OFF_M = 5                 -- m beside the stop's middle: not under your wheels
M.THINGS = 2                -- things in a tin
M.CASH = { 8, 24 }          -- $ in it
M.NOTE_S = 14               -- s a note stays on screen
M.SHAPE, M.OPEN = 'trip_box', 'trip_box_open'
M.LEFT = '/settings/beamngFishing/left.json'   -- what you left in boxes, on all your trips: found again in one of a later trip
M.LEFT_MOST = 24            -- things kept there
M.LEFT_CHANCE = 0.4         -- a box holds one of them, when there is any

M.FROM = 'No. 7'

-- What may be in one: id (camp gear) or bait; w: how often; for: what it helps when you're short of it (want)
M.TABLE = {
  { id = 'beer', w = 5 }, { id = 'cigar', w = 4 }, { bait = 'worm', n = 8, w = 4 }, { bait = 'shrimp', n = 4, w = 2 }, { id = 'wood', w = 1 },
  { id = 'jerrycan', of = 'fuel', l = 5, w = 2, wants = 'fuel' }, { id = 'jerrycan', of = 'coolant', l = 3, w = 2, wants = 'coolant' },
  { id = 'jerrycan', of = 'oil', l = 1.5, w = 1, wants = 'oil' }, { id = 'sealant', w = 2, wants = 'tyre' }, { id = 'mustard', w = 2 }, { id = 'oiler', l = 0.15, w = 1.5 },
}
M.WANT_W = 16               -- ... so often when you are
M.SHORT = { fuel = 0.2, oil = 0.3, coolant = 0.35 }   -- less than this in the car: short of it

------------------------------------------------------------------------------------------
-- the rules (pure)

-- What you're short of, from a car's levels and its tyres' (0..1): { [what] = true }.
function M.want(levels, tyres)
  local out = {}
  for k, v in pairs(M.SHORT) do if type(levels) == 'table' and levels[k] and levels[k] < v then out[k] = true end end
  for _, p in pairs(type(tyres) == 'table' and tyres or {}) do if p < 0.5 then out.tyre = true end end
  return out
end

-- What's in a tin: { things = { entries of TABLE }, cash }. known(id): there is such a thing in this version.
function M.fill(rand, want, known)
  local list, out = {}, { things = {}, cash = math.floor(M.CASH[1] + rand() * (M.CASH[2] - M.CASH[1]) + 0.5) }
  for _, e in ipairs(M.TABLE) do
    if e.bait or known(e.id) then list[#list + 1] = { e, e.wants and want[e.wants] and M.WANT_W or e.w } end
  end
  for _ = 1, M.THINGS do
    local sum = 0
    for _, c in ipairs(list) do sum = sum + c[2] end
    if sum <= 0 then break end
    local r = rand() * sum
    for i, c in ipairs(list) do
      r = r - c[2]
      if r <= 0 or i == #list then
        out.things[#out.things + 1] = c[1]
        table.remove(list, i)
        break
      end
    end
  end
  return out
end

-- "Leave what you can": may this be left (an item's record)? What is kept of it: its record without what ties it to this trip, or nil.
function M.leavable(rec)
  if type(rec) ~= 'table' or (rec.kind ~= 'camp' and rec.kind ~= 'bait') or rec.id == 'part' then return nil end
  local out = {}
  for k, v in pairs(rec) do if k ~= 'key' and k ~= 'find' and type(v) ~= 'table' then out[k] = v end end
  return out
end

-- One of what was left on other trips (list: { { rec, trip (its seed) } ... }) for a box of this one, taken off the list; u, w: 0..1. nil: none.
function M.found(list, trip, u, w)
  if u >= M.LEFT_CHANCE then return nil end
  local from = {}
  for i, e in ipairs(list) do if type(e) == 'table' and type(e.rec) == 'table' and e.trip ~= trip then from[#from + 1] = i end end
  if #from == 0 then return nil end
  return table.remove(list, from[1 + math.floor(w * #from * 0.9999)]).rec
end

------------------------------------------------------------------------------------------
-- the game

local cx, st, tell
local seen = nil            -- the tin looked at
local shown = nil           -- the note on screen: { text, t (s left) }

-- (a road of your own, far from the others', has boxes of its own)
local function boxKey(state, i) return 'l:' .. (state.own and 'o' .. tostring(cx.commons.me()) .. '.' or '') .. (state.roads or 1) .. ':' .. i end

-- The tins near you: put on the ground once there is ground (z).
function M.slow(state, pos)
  if not pos then return end
  local stops = state.road and state.road.stops or {}
  -- (the stop you drive to has its tin already: you see it as you come)
  for i, s in ipairs(stops) do
    if not s.tin and s.x and (not s.lat or s.settled) and (s.x - pos.x) ^ 2 + (s.y - pos.y) ^ 2 < M.SEE_M ^ 2 then
      local a = (i * 2.39996) % (2 * math.pi)
      local best
      for k = 0, 7 do                                  -- (level ground beside the stop)
        local b = a + k * math.pi / 4
        local x, y = s.x + math.cos(b) * M.OFF_M, s.y + math.sin(b) * M.OFF_M
        local z = be:getSurfaceHeightBelow(vec3(x, y, s.z + 3))
        local off = z and z > -1e5 and math.abs(z - s.z) or 99
        if not best or off < best[4] - 0.05 then best = { x, y, z, off } end
      end
      if best and best[4] < 3 then s.tin = { x = best[1], y = best[2], z = best[3], a = a } end
    end
    if s.tin and not s.tin.open and cx.commons.note(boxKey(state, i)) then s.tin.open = true end      -- (somebody else did)
  end
end

function M.known(id) return camp.gear(id) ~= nil end
local function thingName(rec)
  local g = rec.kind == 'bait' and require('beamngFishing/gear').bait(rec.id) or camp.gear(rec.id)
  return tostring(rec.name or g and g.name or 'thing'):lower()
end

-- Things (entries as TABLE's: { id | bait, n, and what its record gets: of, l, charge, cond }) laid down round a box (at: { x, y, z, a (its way) }), r m from it: yours.
function M.spill(things, at, r)
  local p, profile = cx.P(), require('beamngFishing/profile')
  for k, e in ipairs(things) do
    local rec = e.bait and profile.record(p, 'bait', e.bait, e.n) or profile.record(p, 'camp', e.id)
    for _, f in ipairs({ 'of', 'l', 'charge', 'cond' }) do if e[f] ~= nil then rec[f] = e[f] end end
    if e.id == 'jerrycan' then rec.kg = 1.6 + 0.9 * e.l end
    local a = at.a + 1.2 + k * 1.1
    local pos = vec3(at.x + math.cos(a) * r, at.y + math.sin(a) * r, at.z + 0.25)
    if not cx.items.spawn(cx.items.kindOf(rec), rec, pos, vec3(-math.sin(a), math.cos(a), 0)) then profile.take(p, rec.key) end
  end
end

local function readLeft()
  local ok, l = pcall(jsonReadFile, M.LEFT)
  return ok and type(l) == 'table' and l or {}
end

-- The thing in your hands into an opened box.
local function leave(id, s)
  local it = cx.items.get(id)
  local rec = it and M.leavable(it.data)
  if not rec then cx.banner("Can't be left here", 'fail') return end
  local list = readLeft()
  list[#list + 1] = { rec = rec, trip = cx.trip().seed }
  while #list > M.LEFT_MOST do table.remove(list, 1) end
  pcall(jsonWriteFile, M.LEFT, list, true)
  if it.data.key then require('beamngFishing/profile').forget(cx.P(), it.data.key) end
  cx.items.remove(id)
  s.tin.left = (s.tin.left or 0) + 1
  cx.sfx.play('thud', 0.6)
  cx.banner('Item left in the lunchbox', nil)
  cx.emit('left', rec)
  cx.save()
end

local open
-- (with others: the first who opens it has what's in it)
local function ask(s, i)
  if s.asked then return end
  s.asked = true
  cx.commons.put(boxKey(st(), i), true, function(ok)
    s.asked = nil
    if ok then open(s, i) elseif cx.commons.note(boxKey(st(), i)) then s.tin.open = true cx.banner('Already empty', 'fail') end
  end)
end
function open(s, i)
  local state = st()
  s.tin.open = true
  local fl = cx.area('fluids')
  local rec = state.mine[state.last or '']
  local levels = rec and (fl and fl.read and rec.vid and fl.read(rec.vid) or rec.fluids)
  local got = M.fill(math.random, M.want(levels, rec and rec.tyres), M.known)
  M.spill(got.things, s.tin, 0.45)
  local list = readLeft()
  local old = M.found(list, cx.trip().seed, math.random(), math.random())
  if old and (old.kind == 'bait' or M.known(old.id)) then
    pcall(jsonWriteFile, M.LEFT, list, true)
    M.spill({ setmetatable({ bait = old.kind == 'bait' and old.id or nil, n = old.count }, { __index = old }) }, { x = s.tin.x, y = s.tin.y, z = s.tin.z, a = s.tin.a + 3.6 }, 0.5)
  else old = nil end
  local p = cx.P()
  p.money = p.money + got.cash
  local last, roads = i == #state.road.stops, state.roads or 1
  local text = seven.word(i, last, s.wet, roads, state.later)
  if roads > 1 and not last then state.later = (state.later or 0) + 1 end
  state.notes = state.notes or {}
  table.insert(state.notes, 1, { text = text, from = M.FROM, where = s.name })
  shown = { text = text .. (old and ' PS: the ' .. thingName(old) .. ' is not from me. It was in here already.' or ''), t = M.NOTE_S }
  cx.sfx.play('zip', 0.7, 0.8)
  cx.banner('$' .. got.cash .. ' and a note', 'open')
  cx.save()
end

local function look(camPos, camFwd, carrying)
  seen = nil
  local state = st()
  for i, s in ipairs(state and state.road and state.road.stops or {}) do
    local t = s.tin
    if t and (not t.open or carrying) then
      local d = vec3(t.x, t.y, t.z + 0.08) - camPos
      local a = d:dot(camFwd)
      if a > 0.2 and a < M.REACH_M and (d - camFwd * a):length() < 0.22 + 0.05 * a then
        seen = s
        if t.open then
          return { name = 'Lunchbox', detail = 'Open · leave an item for others', keys = { { key = 'E', text = 'Leave item' } }, use = function() leave(carrying, s) end }
        end
        return { name = 'Lunchbox', detail = 'Closed · marked 7', keys = { { key = 'E', text = 'Open' } }, use = function() if cx.commons.on() then ask(s, i) else open(s, i) end end }
      end
    end
  end
end

local function draw(keep)
  local state = st()
  if not (state and state.road) then return end
  local eye = core_camera.getPosition()
  for i, s in ipairs(state.road.stops) do
    local t = s.tin
    if t and (t.x - eye.x) ^ 2 + (t.y - eye.y) ^ 2 < M.SEE_M ^ 2 then
      local key = 'tripTin' .. i
      keep[key] = true
      cx.visuals.place(key, cx.visuals.shapeOr(t.open and M.OPEN or M.SHAPE, 'stow_ice'),
        { pos = vec3(t.x, t.y, t.z), fwd = vec3(math.cos(t.a), math.sin(t.a), 0), up = vec3(0, 0, 1) }, 1)
    end
  end
end

-- (the note, on screen for a while: a panel of the HUD)
function M.hud(s)
  if not shown or s.panel then return end
  s.panel = { title = 'Note from ' .. M.FROM, rows = { { name = shown.text } } }
end
function M.update(dt)
  if not shown then return end
  shown.t = shown.t - dt
  if shown.t <= 0 then shown = nil cx.send() end
end
function M.forget() seen, shown = nil, nil end
function M.shown() return shown end

local tool = { kinds = {}, draw = draw }
local looker = { look = look, order = 60 }
function M.setup(c, state, say)
  cx, st, tell = c, state, say
  c.commons = c.commons or require('beamngFishing/trip/commons')      -- (alone, and in the tests: it does nothing)
end
function M.on(is)
  if is then cx.hands.register(tool) cx.hands.looker(looker)
  else cx.hands.unregister(tool) cx.hands.unregister(looker) M.forget() end
end

return M
