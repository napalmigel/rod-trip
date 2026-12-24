-- The car's radio: three stations that still run, on somebody's solar panel. A guitar by itself, a dance band that plays for nobody, an announcer who reads the hour and the weather and
-- waits. Each comes and goes with the country, better by night (as medium wave does); by places bad for electronics and in a storm there's only static. It plays out of the car: get out,
-- and you hear it beside you while you fish. It lives on the car's battery: forgotten overnight, that's a push in the morning.
-- The rules are pure (tests/test_radio.lua); career.lua sets it up. The sounds: tools/trip_sounds_career.py.
local director = require('beamngFishing/trip/director')
local M = {}

M.STATIONS = {
  { id = 'guitar', at = '88.3', name = 'a guitar, and nobody says whose', file = 'radio_guitar', loud = 1 },
  { id = 'dance', at = '95.0', name = 'the dance band, live from somewhere empty', file = 'radio_dance', loud = 0.8 },
  { id = 'voice', at = '104.1', name = 'the announcer', file = 'radio_voice', loud = 0.85, talks = true },
}
M.LOUD = 0.5                -- how loud it plays, of the effects' volume
M.STATIC = 0.22             -- ... and pure static
M.REF_M, M.MAX_M = 2.2, 42  -- m from the car: as loud as inside, and not heard any more
M.REACH_M = 3.4             -- m from a car's middle you reach its radio, on foot
M.CELL_M = 1700             -- m from one good spell of a station to the next bad one, about
M.NIGHT = 0.22              -- so much better by night
M.FULL_S = 5400             -- s a full battery feeds it, the engine off
M.TALK_S = { 60, 130 }      -- s between two things the announcer says that can be made out
M.CLEAR = 0.45              -- ... with a signal better than this

-- What the announcer says (parts through the director). #time#, #deg#, #place#: true.
M.WORDS = {
  say = { '#hour#', '#hour#', '#weather#', '#weather#', '#roads#', '#lost#', '#fish#', '#still#' },
  hour = { 'It is #time#. Nobody is late.', '#time#, by our clock. Our clock is the only one left, so it is right.', 'The time is #time#. The shops would be open now, or shut.', '#time#. You are listening. Thank you.',
    'At the tone it will be #time#. The tone is out of order.' },
  weather = { '#deg# degrees and nobody to complain about it.', 'The weather: #deg# degrees, sky all the way up.', '#deg# degrees in #place#. We have not been to #place#. We assume.',
    'It is #deg# degrees. Tomorrow will be a day as well.' },
  roads = { 'Traffic: one car. Drive carefully.', 'The roads are clear. All of them.', 'A reminder to the car near #place#: your indicator is still on.', 'No delays on any road. No arrivals either.',
    'Roadworks at #place# have been finished by the weather.' },
  lost = { 'Lost and found: a glove, a cassette, everybody.', 'Found: one lunchbox. If it is yours, it was yours.', 'Somebody asked us to play something for Unit #unit#. This is for Unit #unit#.',
    'A birthday today: ours. Eleven years on the air without a complaint.' },
  fish = { 'For the anglers: dusk is good. Dusk is always good.', 'They say the fish are bigger now. They say it slowly, with both hands.', 'Fishing report: it is quiet, and they are hungry.' },
  still = { 'This is 104.1. We are still here. Are you?', 'If you can hear this, you have a battery. Look after it.', 'This was the news. There was none.', 'We go on until the panel is dirty. Somebody should wipe the panel.' },
}

------------------------------------------------------------------------------------------
-- the rules (pure)

-- The next one on the dial: 0 (off), 1, 2, 3, off again.
function M.turn(n) return ((n or 0) + 1) % (#M.STATIONS + 1) end

local function smooth(t) return t * t * (3 - 2 * t) end

-- How well station i comes in at a point (m; the same place always the same), 0..1. night: 0..1; bad: how bad for electronics it is round you, 0..1.
function M.signal(x, y, i, night, bad)
  local u, v = x / M.CELL_M + i * 7.3, y / M.CELL_M - i * 3.1
  local a, b = math.floor(u), math.floor(v)
  local fu, fv = smooth(u - a), smooth(v - b)
  local function at(p, q) return director.roll(i, 'air', p .. ',' .. q) end
  local n = (at(a, b) * (1 - fu) + at(a + 1, b) * fu) * (1 - fv) + (at(a, b + 1) * (1 - fu) + at(a + 1, b + 1) * fu) * fv
  -- (somewhere there's always one of the three: it's seldom gone altogether)
  local s = 0.18 + 1.05 * n + M.NIGHT * (night or 0) - 1.3 * (bad or 0)
  return math.max(0, math.min(1, s))
end

-- What's heard of it: the station, the static, 0..1 each.
function M.mix(s) return 0.1 + 0.9 * smooth(s), 0.05 + 0.95 * (1 - s) ^ 1.7 end

function M.night(h)
  if not h then return 0 end
  return math.max(0, math.min(1, h >= 12 and (h - 18) / 2.5 or (7 - h) / 1.5))
end

function M.clockText(h) return string.format('%d:%02d', math.floor(h) % 24, math.floor(h % 1 * 60)) end

-- The n-th thing the announcer says. c: { seed, time, deg, place, unit }.
function M.say(n, c) return director.words(M.WORDS, 'say', { seed = c.seed, key = 'radio' .. n, vars = { time = c.time, deg = c.deg, place = c.place, unit = c.unit } }) end

------------------------------------------------------------------------------------------
-- the game

local cx, recs, place, geo
local how = {}              -- vehicle id -> { s (its signal, as it comes in now), to }
local talkIn, said = 0, 0

local function obj(id) return id and be:getObjectByID(id) or nil end

-- Whose knob you reach: the car you sit in, or stand at.
local function near()
  local pl = cx.player()
  if not pl then return nil end
  if not pl.walking and pl.veh then return recs()[pl.veh:getId()], pl.veh:getId() end
  local best, id, bestD
  for vid, rec in pairs(recs()) do
    local o = obj(vid)
    local d = o and (vec3(o:getPosition()) - vec3(pl.pos)):length()
    if d and d < M.REACH_M and o:getActive() and (not bestD or d < bestD) then best, id, bestD = rec, vid, d end
  end
  return best, id
end

local function current(vid)
  local fl = cx.area('fluids')
  local lv = fl and fl.read and fl.read(vid)
  return not lv or (lv.battery or 0) > 0.02
end

function M.key()
  local rec, vid = near()
  if not rec then return end
  if not current(vid) then cx.banner('The radio stays dark: no current', 'fail') return end
  rec.radio = M.turn(rec.radio)
  cx.sfx.play('radioTune', 0.8)
  local s = M.STATIONS[rec.radio]
  how[vid], talkIn = nil, 12
  if s then cx.banner(s.at .. ' · ' .. s.name) else
    rec.radio = nil
    cx.banner('Radio off')
  end
  cx.emit('radio', vid, s and s.id or nil)
  cx.touch()
end

-- Once a second: how it comes in, and what's said. pos: you.
function M.slow(pos)
  local robot = cx.area('robot')
  local bad = robot and robot.air and robot.air() or 0
  local h = cx.hour and cx.hour()
  for vid, rec in pairs(recs()) do
    local s, o = M.STATIONS[rec.radio or 0], obj(vid)
    if s and o then
      local p = o:getPosition()
      local x, y = geo(p.x, p.y, p.z)
      how[vid] = how[vid] or {}
      how[vid].to = M.signal(x, y, rec.radio, M.night(h), bad)
      if s.talks and pos and (vec3(p) - vec3(pos)):length() < 8 then
        talkIn = talkIn - 1
        if talkIn <= 0 and how[vid].to > M.CLEAR and h then
          said = said + 1
          local seed = (cx.trip() or {}).seed or 1
          talkIn = M.TALK_S[1] + (M.TALK_S[2] - M.TALK_S[1]) * director.roll(seed, 'talk', said)
          local air = cx.air and cx.air()
          cx.message('104.1: "' .. M.say(said, { seed = seed, time = M.clockText(h), deg = air and math.floor(air + 0.5) or 'Some', place = place() or 'your place',
            unit = 8 + math.floor(director.roll(seed, 'unit', said) * 90) }) .. '"', 9)
        end
      end
    end
  end
end

-- Every frame: what's heard of the nearest one.
function M.update(dt, camPos)
  local best, bestD
  for vid, rec in pairs(recs()) do
    if rec.radio then
      local o = obj(vid)
      if o and dt > 0 then
        local fl = cx.area('fluids')
        if fl and fl.draw and fl.draw(vid, 1 / M.FULL_S, dt) == false and not current(vid) then
          rec.radio = nil
          if cx.player() and (vec3(o:getPosition()) - camPos):length() < 12 then cx.banner('The radio fades away. So does the battery', 'fail') end
        end
      end
      local d = o and rec.radio and (vec3(o:getPosition()) - camPos):length()
      if d and d < M.MAX_M and (not bestD or d < bestD) then best, bestD = vid, d end
    end
  end
  local w = best and how[best]
  if not (w and w.to) then return end
  w.s = (w.s or 0) + (w.to - (w.s or 0)) * math.min(1, dt * 0.8)
  local rec, o = recs()[best], obj(best)
  local s = M.STATIONS[rec.radio]
  local on, off = M.mix(w.s)
  local at = vec3(o:getPosition()) + vec3(o:getDirectionVectorUp()) * 0.6
  -- (a station fades and comes back a little all the time)
  local breath = 1 - 0.12 * (1 - w.s) * math.sin(os.clock() * 1.7) - 0.05 * math.sin(os.clock() * 0.6)
  cx.sfx.loop('radio' .. best, s.file, { near = true, pos = at, ref = M.REF_M, max = M.MAX_M, volume = M.LOUD * s.loud * on * breath })
  cx.sfx.loop('radioStatic' .. best, 'static', { near = true, pos = at, ref = M.REF_M, max = M.MAX_M, volume = M.STATIC * off })
end

-- Its dial on the HUD, while you're at it: the station and how well it comes in.
function M.hud(s)
  local rec, vid = near()
  local at = rec and M.STATIONS[rec.radio or 0]
  if at then s.gauges[#s.gauges + 1] = { id = 'radio', label = at.at, value = math.floor((how[vid] and how[vid].s or 0) * 20 + 0.5) / 20, text = '' } end
end

-- c: the areas' ctx; recsFn() -> the trip's cars by vehicle id; placeFn() -> a name near you; geoFn(x, y, z) -> m, m that stay the same when the world's origin moves.
function M.setup(c, recsFn, placeFn, geoFn) cx, recs, place, geo = c, recsFn, placeFn, geoFn end
function M.forget() how, talkIn = {}, 0 end

return M
