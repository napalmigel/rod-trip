-- The solar storm, the rules: now and then (once in an hour or two of play) the sun throws something at us. The radio says so some minutes
-- ahead, the fish bite like mad till it's there; then the air crackles, your sight flickers and your charge runs out of you. Inside a car
-- hardly anything reaches you (a Faraday cage), under a roof some; a cord into anything is an aerial. It passes in a few minutes.
-- The state: w = { at (s of the trip's play it breaks at), n (how many so far), told (steps said of this one) }.
-- Pure (tests/test_trip_storm.lua); trip/robot.lua plays it, the words come through trip/director.lua.
local director = require('beamngFishing/trip/director')
local M = {}

M.FIRST_MIN = { 55, 95 }     -- min of play till the first
M.NEXT_MIN = { 75, 150 }     -- ... and from one to the next (divided by how.trouble)
M.WARN_S = 260               -- s ahead the radio says so
M.LAST_S = 60                -- s ahead it says it again
M.RISE_S, M.PEAK_S, M.FALL_S = 35, 95, 45
M.DRAIN_S = 210              -- s a full charge lasts in the open at its worst
M.IN_CAR = 0.05              -- the share of it that reaches you in a car ...
M.ROOF = 0.4                 -- ... under a roof
M.CORD = 0.5                 -- ... and at least so much with your cord in something
M.BITE = 0.55                -- x the wait for a bite between the warning and the storm

local function span(t, seed, ...) return t[1] + (t[2] - t[1]) * director.roll(seed, 'storm', ...) end

-- When the next one is, said now (s of play).
function M.plan(w, now, seed, trouble)
  w.n = math.max(0, math.floor(tonumber(w.n) or 0))
  if type(w.at) ~= 'number' then
    w.at = now + 60 * span(w.n == 0 and M.FIRST_MIN or M.NEXT_MIN, seed, w.n) / math.max(0.3, tonumber(trouble) or 1)
    w.told = nil
  end
  return w
end

local function long() return M.RISE_S + M.PEAK_S + M.FALL_S end

-- How strong it is at now (0..1), and how long till it breaks (s; < 0: it has).
function M.level(w, now)
  local t = now - (w.at or math.huge)
  if t <= 0 or t >= long() then return 0, -t end
  if t < M.RISE_S then return t / M.RISE_S, -t end
  if t > M.RISE_S + M.PEAK_S then return (long() - t) / M.FALL_S, -t end
  return 1, -t
end

-- What happens as time goes from one look to the next: 'warn', 'soon', 'breaks', 'over' or nil. Over: the next one is planned.
function M.step(w, now, seed, trouble)
  M.plan(w, now, seed, trouble)
  local left = w.at - now
  local told = w.told or 0
  if left <= -long() then
    local seen = told > 0
    w.n, w.at = w.n + 1, nil
    M.plan(w, now, seed, trouble)
    return seen and 'over' or nil                       -- (one nobody told you of: slept through, or the game was away)
  end
  if left <= 0 then
    if told < 3 then w.told = 3 return 'breaks' end
  elseif left <= M.LAST_S then
    if told < 2 then w.told = 2 return 'soon' end
  elseif left <= M.WARN_S then
    if told < 1 then w.told = 1 return 'warn' end
  end
end

function M.coming(w, now) local left = (w.at or math.huge) - now return left > 0 and left <= M.WARN_S end

-- What of it reaches you: where = { car, roof, cord }.
function M.reaches(level, where)
  local k = where.car and M.IN_CAR or where.roof and M.ROOF or 1
  if where.cord then k = math.max(k, M.CORD) end
  return level * k
end

-- Hours gone by at once: it moves nearer by them, but it never breaks over somebody asleep (put off till they've been up a while).
function M.slept(w, now, hours)
  if type(w.at) ~= 'number' then return end
  w.at = math.max(now + M.WARN_S * 2, w.at - 0.15 * hours * 3600)
  w.told = nil
end

------------------------------------------------------------------------------------------
-- what the radio says

M.WORDS = {
  warn = { '#who#: #what#, #when#. #do#', '#who#. #what#, #when#. #do#', '#noise# #who#: #what#. #when.cap#. #do#' },
  soon = { '#who# again: #soonwhen#. #do#', '#noise# #soonwhen.cap#. #do#', '#noise# ... #do# #soonwhen.cap#.' },
  who = { 'All units', 'To anybody listening', 'Automatic station #nr#', 'Space weather, #nr#', 'Long wave #khz#', 'The observatory, still on', 'Unit #nr#, relaying', 'Aviation weather, nobody flying' },
  what = { 'solar storm on its way', 'the sun has let go of something', 'particle count off the scale', 'a big one, X class', 'geomagnetic storm, G#g#', 'every needle here is at the stop', 'the sun is throwing things again' },
  when = { 'about #min# minutes', '#min# minutes out', 'here in #min# minutes', '#min# minutes, give or take' },
  soonwhen = { 'one minute', 'less than a minute', 'any moment now' },
  ['do'] = { 'Get into something made of metal.', 'Sit in a car, doors shut.', 'A car will do. Unplug first.', 'Pull your cords and get inside something.', 'Cars, containers, a big fridge: get in.', 'Do not stand about in the open.',
    'If you have wires in you, be indoors.' },
  noise = { '(crackle)', '(static)', '(a whistle, then)', '(very faint)' },
  g = { '4', '5' },
  nr = { '4', '9', '12', '17', '23', '31', '44', '58' },
  khz = { '162', '183', '198', '225', '243' },
  over = { 'It is over. #after#', 'Quiet again. #after#', 'The needles are back. #after#' },
  after = { 'Everything smells of ozone.', 'Somewhere a car alarm gives up.', 'The birds start first.', 'Your clock is eleven seconds off.', 'Nothing seems to have burned.', 'The sky looks as if it had been nothing.' },
}

function M.say(what, w, seed)
  return director.words(M.WORDS, what, { seed = seed, key = 'storm' .. tostring(w.n), vars = { min = math.floor(M.WARN_S / 60 + 0.5) } })
end

return M
