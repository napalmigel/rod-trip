-- The crows on a wreck: what you see of it first from down the road. They sit on its roof, its raised bonnet, the ground beside it, look about, hop; come near and
-- they're up, one after another, circle over it calling, and come down again when you've gone; come back too often and they've had enough of you. Only there to be
-- seen. The motion is pure (the random source passed in; tests/test_trip_crows.lua); world.lua gives them the wreck's highest points and draws them.
local M = {}

M.MANY = { 2, 5 }
M.SHY_M = 13               -- m: nearer than this on foot and they go ...
M.SHY_CAR_M = 26           -- ... in a car, or something loud
M.CALM_M = 34              -- m: farther than this again and they come down
M.UP_S = 0.75              -- s at most between the first and the last to go
M.CIRCLE_M = { 9, 17 }     -- m round the wreck they circle
M.HIGH_M = { 7, 13 }       -- m over it
M.SPEED = 8.5              -- m/s on the wing
M.TURN = 2.1               -- rad/s they turn at
M.FLAP_HZ = { 4.6, 3.1 }   -- wingbeats a second: climbing, going round
M.FLAP = 0.85              -- rad a wing goes up and down
M.BANK = 0.5               -- rad they lean into a turn
M.STAY_UP_S = 9            -- s in the air at least
M.TIRED = 3                -- times put up, and they leave for good
M.GONE_M = 170             -- m: that far off they're out of sight
-- What you hear of them (a player, 24 December 2026: "crow less often and in different patterns, because right now it's too easy to find them"): each flock has its own temper; mostly it's quiet, then one of
-- them says something in one of these ways, and now and then another answers.
M.TEMPER = { { w = 0.35, quiet = nil }, { w = 0.45, quiet = { 70, 260 } }, { w = 0.20, quiet = { 25, 110 } } }      -- how many flocks, s of quiet between two calls (nil: not a word till they're put up)
M.PHRASES = { { 0 }, { 0 }, { 0, 0.55 }, { 0, 0.42, 0.84 }, { 0, 1.7 }, { 0, 0.38, 2.6 }, { 0, 0.9, 1.5, 3.4 } }       -- s after the first
M.ANSWER = 0.3             -- of the calls get an answer from another one, ...
M.ANSWER_S = { 1.2, 5 }    -- ... s later
M.UP_CAW_S = { 2.5, 9 }    -- s between calls while they circle over you
M.HOP_S = { 3, 14 }        -- s between hops and looks round
M.HOP_M = 0.35

local function between(r, rand) return r[1] + (r[2] - r[1]) * rand() end
local function wrap(a) return (a + math.pi) % (2 * math.pi) - math.pi end

-- A flock on a wreck. seats: { { x, y, z } ... } (its highest points, then the ground by it: as many as may sit), at: its middle.
function M.new(seats, at, rand)
  local n = math.min(#seats, M.MANY[1] + math.floor(rand() * (M.MANY[2] - M.MANY[1] + 1)))
  local f = { x = at.x, y = at.y, z = at.z, up = 0, birds = {}, events = {}, away = false, times = 0, said = {} }
  local u = rand()
  for _, t in ipairs(M.TEMPER) do
    u = u - t.w
    if u < 0 or t == M.TEMPER[#M.TEMPER] then f.quiet = t.quiet break end
  end
  f.callIn = f.quiet and between(f.quiet, rand) * (0.3 + 0.7 * rand()) or math.huge
  for i = 1, n do
    local s = seats[i]
    f.birds[i] = { seat = s, x = s.x, y = s.y, z = s.z, h = rand() * 2 * math.pi, to = nil, v = 0, vz = 0, doing = 'sit', left = 0, voice = 0.88 + 0.24 * rand(), hopIn = between(M.HOP_S, rand) * rand(),
      phase = rand() * 6.28, roll = 0, r = between(M.CIRCLE_M, rand), high = between(M.HIGH_M, rand), way = rand() < 0.5 and 1 or -1, hop = 0 }
  end
  return f
end

-- Put up by something at x, y. True if they went.
function M.startle(f, x, y, rand)
  if f.away then return false end
  local went = false
  for _, b in ipairs(f.birds) do
    if b.doing == 'sit' then
      b.doing, b.left = 'wait', M.UP_S * rand()
      b.h = math.atan2(b.y - y, b.x - x) + (rand() - 0.5) * 1.2
      went = true
    end
  end
  if went then
    f.times, f.up = f.times + 1, M.STAY_UP_S * (0.8 + 0.6 * rand())
    if f.times >= M.TIRED then f.away = true end
    f.events[#f.events + 1] = { kind = 'caw', x = f.x, y = f.y, z = f.z + 1.5, loud = 1 }
  end
  return went
end

function M.takeEvents(f)
  local e = f.events
  f.events = {}
  return e
end

-- Is anybody of it still there to be drawn?
function M.gone(f) return #f.birds == 0 end

-- dt s on. c: { x, y (you), car = true (in one, or loud) }.
function M.step(f, dt, c, rand)
  if dt <= 0 then return end
  local d = c.x and math.sqrt((c.x - f.x) ^ 2 + (c.y - f.y) ^ 2) or 1e9
  if d < (c.car and M.SHY_CAR_M or M.SHY_M) then M.startle(f, c.x, c.y, rand) end
  f.up = math.max(0, f.up - dt)
  local down = f.up <= 0 and d > M.CALM_M and not f.away
  -- (who says what, and when)
  local flying = false
  for _, b in ipairs(f.birds) do flying = flying or b.doing == 'fly' end
  if flying and f.callIn > M.UP_CAW_S[2] then f.callIn = between(M.UP_CAW_S, rand) end
  f.callIn = f.callIn - dt
  if f.callIn <= 0 and #f.birds > 0 then
    f.callIn = flying and between(M.UP_CAW_S, rand) or f.quiet and between(f.quiet, rand) or math.huge
    local function say(who, at, loud)
      local p = M.PHRASES[1 + math.floor(rand() * #M.PHRASES)]
      for _, t in ipairs(p) do f.said[#f.said + 1] = { who = who, at = at + t * (0.85 + 0.3 * rand()), loud = loud * (0.85 + 0.15 * rand()), long = #p == 1 and rand() < 0.3 } end
    end
    local one = f.birds[1 + math.floor(rand() * #f.birds)]
    say(one, 0, flying and 0.75 or 0.45 + 0.25 * rand())
    if #f.birds > 1 and rand() < M.ANSWER then
      local other = f.birds[1 + math.floor(rand() * #f.birds)]
      if other ~= one then say(other, between(M.ANSWER_S, rand), 0.4 + 0.2 * rand()) end
    end
  end
  for i = #f.said, 1, -1 do
    local e = f.said[i]
    e.at = e.at - dt
    if e.at <= 0 then
      f.events[#f.events + 1] = { kind = 'caw', x = e.who.x, y = e.who.y, z = e.who.z, loud = e.loud, voice = e.who.voice, long = e.long, near = e.who.doing == 'sit' }
      table.remove(f.said, i)
    end
  end
  for i = #f.birds, 1, -1 do
    local b = f.birds[i]
    if b.doing == 'sit' then
      b.hop = math.max(0, b.hop - dt * 4)
      b.hopIn = b.hopIn - dt
      if b.hopIn <= 0 then
        b.hopIn, b.hop = between(M.HOP_S, rand), 1
        b.h = b.h + (rand() - 0.5) * 2.4
      end
    elseif b.doing == 'wait' then
      b.left = b.left - dt
      if b.left <= 0 then
        b.doing, b.v, b.vz = 'fly', 2.5, 3.2
        f.events[#f.events + 1] = { kind = 'flap', x = b.x, y = b.y, z = b.z, loud = 0.8 }
      end
    else
      -- where to: round the wreck, high; home to its seat; or off for good
      local tx, ty, tz
      local ax, ay = b.x - f.x, b.y - f.y
      local from = math.sqrt(ax * ax + ay * ay)
      if f.away then tx, ty, tz = b.x + math.cos(b.h) * 40, b.y + math.sin(b.h) * 40, f.z + 26
      elseif down then
        tx, ty, tz = b.seat.x, b.seat.y, b.seat.z
      else
        local a = math.atan2(ay, ax) + b.way * 0.7
        tx, ty, tz = f.x + math.cos(a) * b.r, f.y + math.sin(a) * b.r, f.z + b.high
      end
      local gx, gy = tx - b.x, ty - b.y
      local far = math.sqrt(gx * gx + gy * gy)
      local turn = wrap(math.atan2(gy, gx) - b.h)
      local most = M.TURN * dt * (down and far < 9 and 2.6 or 1)
      local t = math.max(-most, math.min(most, turn))
      if down or not f.away or from < 30 then b.h = b.h + t end
      b.roll = b.roll + (math.max(-1, math.min(1, turn)) * M.BANK - b.roll) * math.min(1, dt * 3)
      local want = down and math.min(M.SPEED, 1.2 + far * 0.55) or M.SPEED * (0.9 + 0.2 * math.sin(b.phase * 0.2))
      b.v = b.v + (want - b.v) * math.min(1, dt * 1.8)
      local climb = down and (tz + math.min(6, far * 0.32) - b.z) * 1.6 or (tz - b.z) * 0.6
      b.vz = b.vz + (math.max(-4.5, math.min(3.4, climb)) - b.vz) * math.min(1, dt * 3)
      b.x, b.y, b.z = b.x + math.cos(b.h) * b.v * dt, b.y + math.sin(b.h) * b.v * dt, b.z + b.vz * dt
      -- (its wings: hard work going up, easy round, held out as it comes in)
      local hz = M.FLAP_HZ[(b.vz > 0.8 or b.v < 5) and 1 or 2]
      b.phase = b.phase + dt * hz * 2 * math.pi
      b.glide = down and far < 14 and far > 3 or (b.vz < 0.3 and math.sin(b.phase * 0.13) > 0.45)
      if down and far < 0.6 and math.abs(b.z - tz) < 0.8 then
        b.doing, b.x, b.y, b.z, b.v, b.roll, b.hop = 'sit', b.seat.x, b.seat.y, b.seat.z, 0, 0, 1
      elseif f.away and from > M.GONE_M then table.remove(f.birds, i) end
    end
  end
end

-- How its wings stand (rad over level) now.
function M.wing(b) return b.glide and 0.18 or M.FLAP * math.sin(b.phase) + 0.12 end

return M
