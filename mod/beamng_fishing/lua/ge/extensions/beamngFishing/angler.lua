-- What you see of the fishing itself, drawn every frame for core.lua: your gloved hands on the rod and the reel's handle, the
-- reel at work (its handle goes round as fast as the line really comes in, its spool runs back when the drag gives), the
-- line through the guides, and the fish on it: swimming (swim.lua), leaping, and what it does to the water: the line's
-- wake, boils, splashes. Where the rod's parts go is rig.lua's, the models visuals.lua's. As in Fishing Planet and Call of
-- the Wild: The Angler, the reel and both hands are in view, and they show what the gauge says.
local rig = require('beamngFishing/rig')
local swim = require('beamngFishing/swim')
local visuals = require('beamngFishing/visuals')
local sfx = require('beamngFishing/sfx')
local M = {}

M.LINE_PER_TURN = 0.75       -- m of line a turn of the handle brings in (the reel's own: gear.REELS' turn)
M.WIND_FREE = 11             -- rad/s: the handle with nothing pulling back (a lure wound in, the line taken up)
M.WIND_STRAIN = 2.2          -- rad/s: cranking against a fish that won't come: slowly, but round
M.WIND_START = 9             -- 1/s: how fast the hand gets going and stops
M.SPOOL_MAX = 26             -- rad/s: the spool running back (faster, and the eye can't tell)
M.HAND_MOVE = 5              -- 1/s: the left hand to the handle, and away
M.SHAKE_BEND = 0.30          -- how much of the blank's bend a head shake is
M.WAKE_EVERY = 0.50          -- s between the rings the line leaves behind it on the water
M.JUMP_S = 0.8               -- s in the air

-- The phases the left hand is on the reel's handle in (else it hangs by your side).
M.WINDING = { waiting = true, nibble = true, bite = true, hooked = true }

local crank, crankV, spool, spoolV, left = 0, 0, 0, 0, 0
local fish, wakeIn, last = nil, 0, nil            -- (last: where the line went into the water, and the wake's way)

function M.reset()
  crankV, spoolV, left, fish, last = 0, 0, 0, nil, nil
end
function M.hooked(spot) fish, last = swim.new(spot, spot.z), nil end
function M.unhooked() fish, last = nil, nil end
function M.fish() return fish end
function M.shift(d)
  if fish then swim.shift(fish, d) end
  if last then last.x, last.y = last.x + d.x, last.y + d.y end
end

-- The reel this frame. o: phase; working (you wind); inward, outward: m/s of line coming in, running off the spool; turn, tone:
-- the reel's (gear.REELS).
-- Returns the handle's and the spool's angles.
function M.reel(dt, o)
  local want = 0
  if o.working then
    want = o.phase == 'hooked' and math.max(M.WIND_STRAIN, (o.inward or 0) / (o.turn or M.LINE_PER_TURN) * 2 * math.pi) or M.WIND_FREE
  end
  crankV = crankV + (want - crankV) * math.min(1, dt * M.WIND_START)
  crank = (crank + crankV * dt) % (2 * math.pi * 1000)
  local run = math.min(M.SPOOL_MAX, (o.outward or 0) * 9)
  spoolV = spoolV + (run - spoolV) * math.min(1, dt * 12)
  spool = (spool - spoolV * dt) % (2 * math.pi * 1000)
  -- the reel heard: a purr as you wind (its pitch the handle's speed, duller under load), the drag's scream as line runs off
  if crankV > 1 and dt > 0 then                          -- (paused: silent)
    sfx.loop('reel', 'reel', { near = true, volume = 0.45 + 0.30 * math.min(1, crankV / M.WIND_FREE),
      pitch = (0.45 + 0.65 * math.min(1.3, crankV / M.WIND_FREE)) * (o.tone or 1) })
  end
  if (o.outward or 0) > 0.15 and dt > 0 then
    sfx.loop('drag', 'drag', { near = true, volume = 0.60 + 0.40 * math.min(1, o.outward / 3), pitch = 0.6 + 0.25 * math.min(4, o.outward) })
  end
  left = left + ((M.WINDING[o.phase] and 1 or 0) - left) * math.min(1, dt * M.HAND_MOVE)
  return crank, spool
end

-- A head shake's part of the load on the tip.
-- Where it is ({ x, y }), nil: none on.
function M.fishAt() return fish end

function M.shake() return fish and fish.shake * M.SHAKE_BEND or 0 end

-- The rod, the reel, the hands. rod, reel: their ids; f, tip: rig.pose's; first: in somebody's hands (cam: their eyes), not in a
-- rest. who, on: another angler's (company.lua): their models' own keys, and how far their left hand is on the handle (0..1).
function M.drawRod(keep, rod, reel, f, tip, first, cam, who, on)
  local function put(key, shape, frame)
    if who then key = who .. key end
    visuals.place(key, shape, frame, 1)
    keep[key] = true
  end
  local r = 'rod_' .. rod .. '_'
  put('rodBase', r .. 'base', f.base)
  for i = 1, rig.PIECES do put('rodPiece' .. i, r .. 'piece' .. i, f.seg[i]) end
  local q = 'reel_' .. reel .. '_'
  put('reelBody', q .. 'body', f.base)
  put('reelCrank', q .. 'crank', f.crank)
  if f.rotor then put('reelRotor', q .. 'rotor', f.rotor) end
  put('reelSpool', q .. 'spool', f.spool)
  if first then
    on = on or left
    local h = rig.hands(cam, f, on * on * (3 - 2 * on))
    put('handRight', 'hand_right', h.right)
    put('sleeveRight', 'hand_sleeve', h.sleeveRight)
    if h.left then
      put('handLeft', 'hand_left', h.left)
      put('sleeveLeft', 'hand_sleeve', h.sleeveLeft)
    end
  end
  visuals.drawPath(rig.linePoints(f, tip, rod))
end

local function splash(x, y, z, size, loud)
  visuals.effect('splash', vec3(x, y, z), size)
  if loud then sfx.play('splash', loud, 0.9 + 0.3 * math.random()) end
end

-- The fish this frame: f: the fight; x, y: where it has the fish; away: the way out to it (unit, flat); z, bottom: the
-- water's surface and how deep it is there (aground: the bank it's drawn up on); jump: { t } of a leap under way (it's over:
-- 'done' set). Returns its position, forward and up.
function M.moveFish(dt, f, x, y, away, z, bottom, jump, aground)
  if not fish then fish = swim.new({ x = x, y = y }, z) end
  swim.step(fish, dt, { x = x, y = y, ax = away.x, ay = away.y, dist = f.dist, running = f.running, runSide = f.runSide,
    fresh = f.fish.junk and 0 or math.max(0, f.stamina) / f.staminaMax, junk = f.fish.junk, tension = f.tension, z = z,
    bottom = bottom, aground = aground }, math.random)
  local len = f.fish.len or 0.4
  for _, e in ipairs(swim.takeEvents(fish)) do
    if e.kind == 'boil' then
      visuals.effect('boil', vec3(e.x, e.y, z), (0.35 + 0.9 * len) * (0.5 + 0.5 * e.size), vec3(fish.hx, fish.hy, 0))
    else
      splash(e.x, e.y, z, (0.22 + 0.55 * len) * (0.55 + 0.45 * e.size), 0.22 + 0.3 * e.size)
      visuals.effect('ripple', vec3(e.x, e.y, z), 0.5 + len)
    end
  end
  local up = vec3(0, 0, 1)
  local fwd = rig.rotate(vec3(fish.hx, fish.hy, 0), up, fish.yaw or 0)
  local pos = vec3(fish.x, fish.y, z - fish.depth)
  if jump then
    if not jump.started then
      jump.started = true
      splash(pos.x, pos.y, z, 0.5 + len * 0.6, 0.9)
      visuals.effect('ripple', vec3(pos.x, pos.y, z), 0.9)
    end
    jump.t = jump.t + dt
    local u = jump.t / M.JUMP_S
    if u >= 1 then
      jump.done = true
      splash(pos.x, pos.y, z, 0.6 + len * 0.7, 0.85)
      visuals.effect('ripple', vec3(pos.x, pos.y, z), 1.3)
    else
      -- up and over, its head thrown from side to side
      pos = vec3(pos.x, pos.y, z + (0.6 + len) * 4 * u * (1 - u) - 0.1)
      fwd = rig.rotate(fwd, up, 0.5 * math.sin(jump.t * 26))
      local axis = fwd:cross(up)
      if axis:length() > 1e-3 then fwd = rig.rotate(fwd, axis:normalized(), (0.5 - u) * 2.2) end
    end
  end
  local back = rig.upFor(fwd, up)
  if fish.roll > 0.01 and not jump then back = rig.rotate(back, fwd, fish.roll) end
  return pos, fwd, back
end

-- The line cutting the water: a wake where it goes in, as fast as that place moves, and rings left behind it.
function M.wake(dt, keep, tip, z)
  if not fish or dt <= 0 then return end
  if fish.aground then last = nil return end
  local x, y = swim.entry(fish, tip.x, tip.y, tip.z)
  if not x then last = nil return end
  if not last then last = { x = x, y = y, vx = 0, vy = 0 } return end
  local vx, vy = (x - last.x) / dt, (y - last.y) / dt
  if vx * vx + vy * vy > 200 then vx, vy = 0, 0 end            -- (a jump of the view, not the line's)
  local g = math.min(1, dt * 7)
  last.x, last.y, last.vx, last.vy = x, y, last.vx + (vx - last.vx) * g, last.vy + (vy - last.vy) * g
  local v = math.sqrt(last.vx * last.vx + last.vy * last.vy)
  if v < swim.WAKE_SPEED then return end
  local s = math.min(1, (v - swim.WAKE_SPEED) / 2)
  visuals.place('wake', 'wake', { pos = vec3(x, y, z + 0.012), fwd = vec3(last.vx / v, last.vy / v, 0), up = vec3(0, 0, 1) },
    vec3(0.35 + 0.5 * s, 0.4 + 1.2 * s, 1))
  keep.wake = true
  wakeIn = wakeIn - dt
  if wakeIn <= 0 then
    wakeIn = M.WAKE_EVERY
    visuals.effect('ripple', vec3(x, y, z), (0.14 + 0.2 * s) * (0.7 + 0.6 * math.random()))
  end
end

return M
