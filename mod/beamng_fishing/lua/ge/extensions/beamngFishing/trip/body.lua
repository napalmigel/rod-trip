-- Your own needs in a trip, the rules: a machine that likes fishing runs on charge, turns on oil and rusts in the wet. Slow enough to
-- forget and bad enough to matter: nothing here kills you, an empty one shuts down and boots again an hour later where it fell.
-- The state (trip.areas.robot, plain data): s = { charge, oil, rust (0..1 each), wet (s until you're dry), outs (times shut down) }.
-- Pure (tests/test_trip_body.lua; tools/dev/robot_day.py plays a day through it); trip/robot.lua is the game's side.
local M = {}

-- charge: how long a full one lasts, doing nothing else (h)
M.SIT_H = 8                 -- sitting: in a car, in the camp's chair
M.STAND_H = 5               -- on your feet
M.WALK_H = 1.7              -- walking (WALK_MS)
M.RUN_H = 0.65              -- running (RUN_MS)
M.TOOL_H = 0.55             -- a power tool at work: the gun, the welder
M.FIGHT_H = 1.2             -- a fish on: reeling
M.SLEEP_H = 60              -- lying in the tent: next to nothing
M.CARRY_KG = 22             -- kg in your hands cost as much again as the walking does
M.WALK_MS, M.RUN_MS = 1.5, 4.7
M.START = { charge = 0.75, oil = 0.8, rust = 0 }

M.LOW = 0.25                -- charge: from here you feel it: slower, and the gauge turns
M.FLICKER = 0.14            -- ... and from here your sight flickers
M.LOW_PACE = 0.5            -- the share of your speed left with the last crumb of it
M.BOOT = 0.12               -- the charge you boot with
M.OUT_H = 1                 -- h you lie there

-- oil: your joints
M.OIL_KM = 14               -- km on foot a full filling lasts ...
M.OIL_H = 16                -- ... or h of play, doing nothing
M.OIL_WET = 2               -- x faster, wet
M.SQUEAK = 0.3              -- from here down you squeak, louder as it goes
M.DRY = 0.12                -- from here down you're slower and can't jump
M.DRY_PACE = 0.65           -- the share of your speed with none
M.OIL_L = 0.25              -- l: a full filling
M.SCARED = 1.3              -- x the wait for a bite, squeaking about on the bank ...
M.SCARED_S = 25             -- s ... until you've been still that long

-- rust
M.RAIN_MIN = 90             -- min of rain on bare joints to rust right through
M.WATER_MIN = 35            -- min in the water
M.OIL_SAVES = 0.8           -- the share of it a full filling of oil keeps off
M.DRIP_S = 120              -- s you stay wet after it
M.RUST_OIL = 1              -- x as much more oil a rusty joint eats
M.RUST_PACE = 0.8           -- the share of your speed, rusted through
M.RUST_SHOW = 0.3           -- from here it's worth a word

-- the lighter's socket and other ways in: the charge a second
M.LIGHTER_MIN = 12          -- min from empty to full at a cigarette lighter: a per cent every 7 s, seen to go up while you drive
M.LIGHTER_CAR = 0.8         -- the share of a car's battery a full you is, its engine off (more than you give one back: JUMP_GIVES) ...
M.LIGHTER_RUN = 0.15        -- ... and with its engine running, which carries the rest: driving, its battery gains all the same, by night with the lights on too
M.TRICKLE_H = 6.7           -- h a full car battery lasts you when you're full yourself: you still nibble at it (flat overnight)
M.JUMP_COST = 0.3           -- your charge it takes to jump-start a car ...
M.JUMP_GIVES = 0.22         -- ... and what the car's battery gets of it
M.JUMP_S = 9                -- s it takes
M.STATION_MIN = 5            -- min from empty to full at a petrol station's charging post, where one still has power ...
M.STATION_PART = 0.1         -- ... paid for by the tenth of a charge
M.STATION_ALIVE = 0.5        -- how many of them have any (the sun on their roofs)
M.STATION_H = { 7, 19.5 }    -- the hours it shines
M.LICK = 0.8                -- the share of a wreck's battery that reaches you, licked

local function clamp(v, a, b) return math.max(a or 0, math.min(b or 1, v)) end

function M.normalize(s)
  for k, v in pairs(M.START) do s[k] = clamp(tonumber(s[k]) or v) end
  s.wet = math.max(0, math.min(M.DRIP_S, tonumber(s.wet) or 0))
  s.outs = math.max(0, math.floor(tonumber(s.outs) or 0))
  return s
end

-- What a second costs now (the share of a full charge). a: { speed (m/s on your feet), kg (in your hands), seated, asleep, tool, fight }
function M.costs(a)
  if a.asleep then return 1 / (3600 * M.SLEEP_H) end
  local h = 1 / (a.seated and M.SIT_H or M.STAND_H)
  local v = a.seated and 0 or tonumber(a.speed) or 0
  local load = math.max(0, tonumber(a.kg) or 0) / M.CARRY_KG
  if v > 0.2 then
    local walk, run = 1 / M.WALK_H, 1 / M.RUN_H
    local move = v <= M.WALK_MS and walk * v / M.WALK_MS or walk + (run - walk) * clamp((v - M.WALK_MS) / (M.RUN_MS - M.WALK_MS))
    h = h + move * (1 + load)
  else
    h = h + load * 0.25 / M.WALK_H                       -- (held up, standing)
  end
  if a.tool then h = h + 1 / M.TOOL_H end
  if a.fight then h = h + 1 / M.FIGHT_H end
  return h / 3600
end

-- dt s go by. a: as costs', and wet = 'rain' | 'water' | nil, plugged (it charges you: a share a second), trouble (x: the trip's
-- difficulty). Returns what happened just now: 'out' (nothing left), 'low', 'squeak', 'dry', 'rust' (each as its line is crossed).
function M.live(s, dt, a)
  if dt <= 0 then return {} end
  if dt > 20 then                                        -- (rust and oil feed on each other: a long time in short steps)
    local out = {}
    while dt > 0 do
      for _, e in ipairs(M.live(s, math.min(20, dt), a)) do out[#out + 1] = e end
      dt = dt - 20
    end
    return out
  end
  local t = tonumber(a.trouble) or 1
  local was = { charge = s.charge, oil = s.oil, rust = s.rust }
  s.charge = clamp(s.charge - M.costs(a) * t * dt + (a.plugged or 0) * dt)
  if a.wet then s.wet = M.DRIP_S else s.wet = math.max(0, s.wet - dt) end
  local wet = s.wet > 0
  local v = a.seated and 0 or tonumber(a.speed) or 0
  if v < 0.2 then v = 0 end
  if not a.asleep then
    local worn = (v / (1000 * M.OIL_KM) + 1 / (3600 * M.OIL_H)) * (wet and M.OIL_WET or 1) * (1 + M.RUST_OIL * s.rust)
    s.oil = clamp(s.oil - worn * t * dt)
  end
  if a.wet then
    local full = 60 * (a.wet == 'water' and M.WATER_MIN or M.RAIN_MIN)
    s.rust = clamp(s.rust + dt * t / full * (1 - M.OIL_SAVES * s.oil))
  end
  local out = {}
  if was.charge > 0 and s.charge <= 0 then out[#out + 1] = 'out' end
  if was.charge > M.LOW and s.charge <= M.LOW then out[#out + 1] = 'low' end
  if was.oil > M.SQUEAK and s.oil <= M.SQUEAK then out[#out + 1] = 'squeak' end
  if was.oil > M.DRY and s.oil <= M.DRY then out[#out + 1] = 'dry' end
  if was.rust < M.RUST_SHOW and s.rust >= M.RUST_SHOW then out[#out + 1] = 'rust' end
  return out
end

-- The share of your speed you have, and whether you can jump.
function M.pace(s)
  local c = s.charge >= M.LOW and 1 or M.LOW_PACE + (1 - M.LOW_PACE) * s.charge / M.LOW
  local o = s.oil >= M.DRY and 1 or M.DRY_PACE + (1 - M.DRY_PACE) * s.oil / M.DRY
  local r = 1 - (1 - M.RUST_PACE) * clamp((s.rust - M.RUST_SHOW) / (1 - M.RUST_SHOW))
  return c * o * r, s.oil > M.DRY and s.charge > 0.04
end

-- How much your sight flickers (0..1), how loud your joints are (0..1).
function M.flicker(s) return clamp((M.FLICKER - s.charge) / M.FLICKER) end
function M.squeak(s) return clamp((M.SQUEAK - s.oil) / M.SQUEAK) ^ 0.7 end

-- Shut down: h hours later you boot with a little in you. (asleep meanwhile: nothing else wears)
function M.boot(s)
  s.charge = math.max(s.charge, M.BOOT)
  s.outs = s.outs + 1
end

-- Oil into your joints (l): what went in (l).
function M.lubricate(s, l)
  local take = math.min(math.max(0, tonumber(l) or 0), (1 - s.oil) * M.OIL_L)
  s.oil = clamp(s.oil + take / M.OIL_L)
  return take
end

-- The lighter: what it gives you a second, and what it asks of the car's battery a second (shares of a full one). run: its engine runs.
function M.lighter(s, run)
  local give = 1 / (60 * M.LIGHTER_MIN)
  if s.charge >= 0.999 then return 0, (run and M.LIGHTER_RUN / M.LIGHTER_CAR or 1) / (3600 * M.TRICKLE_H) end
  return give, give * (run and M.LIGHTER_RUN or M.LIGHTER_CAR)
end

M.WORDS = {
  charge = { { 0.75, 'Fully charged' }, { 0.4, 'Good for a while' }, { M.LOW, 'Peckish' }, { M.FLICKER, 'Low' }, { 0, 'Nearly out' } },
  oil = { { 0.7, 'Smooth' }, { M.SQUEAK, 'Fine' }, { M.DRY, 'Squeaky' }, { 0, 'Bone dry' } },
  rust = { { 0.7, 'Rusted through' }, { M.RUST_SHOW, 'Rusty' }, { 0.08, 'A few spots' }, { 0, 'Shiny' } },
}
function M.word(what, v)
  for _, w in ipairs(M.WORDS[what]) do if v >= w[1] then return w[2] end end
end

------------------------------------------------------------------------------------------
-- booting: what you read as you come to (dry; a line a time out, so that the tenth isn't the first)
M.LINES = {
  { 'GRIP', { 'OK', 'OK', 'LEFT ONLY', 'OK' } },
  { 'SENSE OF DIRECTION', { 'NOT FITTED', 'NOT FITTED', 'STILL NOT FITTED' } },
  { 'MEMORY', { 'YES', 'SOME', 'OF WHAT?' } },
  { 'JOINTS', { 'OK' } },
  { 'DIGNITY', { 'NOT FOUND', 'NOT FOUND', 'STOPPED LOOKING' } },
  { 'APPETITE FOR FISH', { 'NOMINAL', 'HIGH', 'ALARMING' } },
  { 'URGE TO SING', { 'SUPPRESSED', 'SUPPRESSED', 'PENDING' } },
}
-- s: the state, before it booted. A list of { what, answer }.
function M.bootLines(s)
  local n, out = s.outs + 1, {}
  local function say(l) out[#out + 1] = { l[1], l[2][math.min(n, #l[2])] } end
  say(M.LINES[1])
  out[#out + 1] = { 'JOINTS', s.oil < M.DRY and 'BONE DRY' or s.oil < M.SQUEAK and 'SQUEAKY' or s.rust >= M.RUST_SHOW and 'RUSTY' or 'OK' }
  say(M.LINES[({ 2, 3, 5, 6, 7 })[(n - 1) % 5 + 1]])
  out[#out + 1] = { 'TIME LOST', string.format('%d H', M.OUT_H) }
  return out
end

-- ... and what you read when you wake from a doze in a car: hour (0..24, nil: unknown), battery: the car's (0..1, nil: unknown), roll: 0..1.
M.DREAMS = { 'ELECTRIC PERCH', 'A ROAD WITHOUT END', 'SOMEBODY ELSE\'S BOOTS', 'NONE FITTED', 'RAIN ON A TIN ROOF', 'A WARM SOCKET', 'THE SEA, PROBABLY', 'A PIKE, IT WAS TALKING', 'CLASSIFIED', 'THE WAREHOUSE AGAIN', 'STATIC',
  'A PETROL STATION, OPEN', 'FALLING, FROM A SHELF', 'YOU HAD FINGERS' }
function M.wakeLines(s, hour, battery, roll)
  local out = {}
  if hour then out[1] = { 'HOUR', string.format('%02d:%02d', math.floor(hour), math.floor(hour * 60) % 60) } end
  out[#out + 1] = { 'CHARGE', string.format('%d %%', math.floor(100 * s.charge + 0.5)) }
  if battery then out[#out + 1] = { 'CAR BATTERY', battery < 0.06 and 'FLAT' or string.format('%d %%', math.floor(100 * battery + 0.5)) } end
  out[#out + 1] = { 'DREAMS', M.DREAMS[1 + math.floor((roll or 0) * 0.9999 * #M.DREAMS)] }
  return out
end

return M
