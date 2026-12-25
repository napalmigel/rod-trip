-- Air in a tyre and a hole in it are two things: the pump gives air, as often as you like; the sealant closes the hole, and leaves a little air, as such a can does. A tyre with a hole that is only pumped up
-- loses it again on the way, slower or faster by its hole.
-- A tyre is a number, k: its air as a share of the right pressure (what the car was made with; 0: flat), and its hole, if it has one: the minutes in which it goes from right to soft (nil: none).
-- Pure (tests/test_trip_air.lua). tyres.lua is the hand's side, lua/vehicle/extensions/bfishTyre.lua the car's.
local M = {}

M.SOFT, M.FLAT = 0.45, 0.20  -- under this its rubber gives (bfishTyre.lua's SAG); under this it's flat
M.RIGHT, M.HARD = 0.97, 1.08 -- from here on it's right; more than this is too hard
M.WEAK = 0.80                -- less than this is worth a word
M.OVER = 1.25                -- as much as the pump can
M.LEAST = 0.30               -- no lower by hand
-- (less air is no better grip in this game, measured 25 December 2026 with a Pessima on snow, deep snow, mud, sand, ice, asphalt at 1, 0.6 and 0.3 of its pressure: it pulls away the same, within 3 %, on mud
-- worse, and stops 3 to 5 % shorter at 0.6. So nothing here says it helps. What does, is other tyres: rally ones on snow pull away 28 % farther and stop 21 % shorter)
M.BAR = 1.30                 -- the end of its bar in the list

M.STROKE_S, M.STROKE = 0.72, 0.05     -- s a stroke of the pump takes, what it gives: 14 s from flat to right
M.OUT_S = 8                  -- s in which it falls to a third with the valve open
M.STATION = 0.24             -- of the right pressure a second out of a petrol station's hose
M.GIVES = 0.50               -- what a can of sealant leaves in an empty one

M.HOLE_MIN = { 4, 14 }       -- min from right to soft: what one picks up on the road
M.GASH_MIN = 0.6             -- ... a big one: only the sealant helps
M.HEARD = 0.12               -- with less air than this in it nobody hears that it has a hole

-- What is left of k after s seconds with that hole.
local TO_SOFT = -math.log(M.SOFT)
function M.left(k, hole, s) return hole and k * math.exp(-TO_SOFT * s / (60 * hole)) or k end
-- ... and after s seconds with the valve open.
function M.let(k, s) return k * math.exp(-s / M.OUT_S) end

-- How far it goes by itself with the button held, from k when it went down: 'in' to the right pressure first, and only on another press on over it; 'out' to the right one first, then to LEAST. nil: no further.
function M.stopAt(k, way)
  if way == 'out' then
    return k > 1.02 and 1 or k > M.LEAST + 0.02 and M.LEAST or nil
  end
  if k < M.RIGHT then return 1 end
  return k < M.OVER - 0.005 and M.OVER or nil
end

-- What a pump can do with it now: { way, to, text }, or nil and why not.
function M.job(k, way)
  local to = M.stopAt(k, way)
  if way == 'out' then
    if not to then return nil, 'Minimum pressure' end
    return { way = 'out', to = to, text = 'Hold: deflate' }
  end
  if not to then return nil, 'Maximum pressure' end
  return { way = 'in', to = to, text = to == 1 and 'Hold: inflate' or 'Hold: overinflate' }
end

-- What one stroke gives to k on the way to `to`.
function M.stroke(k, to) return math.max(0, math.min(M.STROKE, to - k)) end

-- A can of sealant: what it makes of it (its air; the hole is closed), or nil and why it's no use.
function M.seal(k, hole)
  if not hole and k >= M.GIVES then return nil, 'No puncture' end
  return math.max(k, M.GIVES)
end

-- Does a wreck's flat tyre have a hole? Half of them have only stood too long. u, w: two numbers 0..1. nil, or its minutes.
function M.wreckHole(u, w)
  if u < 0.5 then return nil end
  return u < 0.85 and M.holeOf(w) or M.GASH_MIN
end
function M.holeOf(u) return M.HOLE_MIN[1] + (M.HOLE_MIN[2] - M.HOLE_MIN[1]) * u end

------------------------------------------------------------------------------------------
-- in words

M.UNITS = { bar = { 0.01, '%.1f bar' }, psi = { 0.1450377, '%.0f psi' }, kPa = { 1, '%.0f kPa' }, inHg = { 0.2952998, '%.0f inHg' } }      -- of 1 kPa
-- k of a tyre whose right pressure is that many kPa, on a gauge. unit: the game's own setting (uiUnitPressure).
function M.gauge(k, kPa, unit)
  local u = M.UNITS[unit] or M.UNITS.bar
  return string.format(u[2], math.max(0, k) * (kPa or 200) * u[1])
end

-- 'FL' as one says it.
function M.name(n)
  local a = ({ F = 'Front', R = 'Rear' })[n:sub(1, 1)] or 'Middle'
  local b = n:sub(2, 2) == 'L' and 'left' or n:sub(2, 2) == 'R' and 'right' or ''
  return b ~= '' and a .. ' ' .. b or a
end

local function holeWords(hole)
  if hole <= 1.5 then return 'Large puncture' end
  return string.format('Puncture · soft in %d min', math.floor(hole + 0.5))
end

-- How it is: a word for it, the row's tone ('low', 'bad' or nil) and what to say about it (nil: nothing).
function M.words(k, hole)
  local heard = hole and k > M.HEARD
  if k < M.FLAT then return 'Flat', 'bad', heard and holeWords(hole) or 'Flat' end
  if k < M.SOFT then return 'Very low', 'bad', heard and holeWords(hole) or 'Very low' end
  if heard then return 'Puncture', 'low', holeWords(hole) end
  if k > M.HARD then return 'Too high', 'low', 'Too high' end
  if k < M.WEAK then return 'Low', 'low', 'Low' end
  return 'OK'
end

local ORDER = { FL = 1, FR = 2, ML = 3, MR = 4, RL = 5, RR = 6 }
-- The tyres in the order one walks round them by.
function M.names(levels)
  local out = {}
  for n in pairs(levels or {}) do out[#out + 1] = n end
  table.sort(out, function(a, b) local x, y = ORDER[a] or 9, ORDER[b] or 9 if x ~= y then return x < y end return a < b end)
  return out
end

-- The list of a car's tyres, as fluidrules.rows makes that of what's under its bonnet. c: { levels, holes, right (kPa) = by name }. now: { what = a name, way, from (nil: the button isn't held), idle }.
function M.rows(c, now, unit)
  local rows = {}
  for i, n in ipairs(M.names(c.levels)) do
    local k, hole = c.levels[n], (c.holes or {})[n]
    local _, tone, say = M.words(k, hole)
    local at = now ~= nil and now.what == n
    rows[i] = { id = n, icon = 'tyre', name = M.name(n), value = k / M.BAR, mark = 1 / M.BAR, detail = M.gauge(k, (c.right or {})[n], unit), tone = tone, say = say, sel = at or nil,
      way = at and now.way or nil, from = at and now.from and now.from / M.BAR or nil, idle = at and now.idle or nil }
  end
  return rows
end

return M
