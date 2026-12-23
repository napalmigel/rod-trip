-- Where the rod's parts go each frame: the base (the handle) in the player's right hand, the blank in nine short pieces bending
-- in a curve toward the line with its tension, the reel on its seat with its handle, rotor and spool turning, the line's way
-- through the guides; and the two gloved hands and their sleeves: the right one on the grip, the left one on the reel's
-- handle, going round with it. A spinning reel hangs under the rod; with a drum reel the rod is turned over in the hands, so
-- the reel sits on top, the guides too, and the right hand holds the grip behind it. Pure vector maths on the game's vec3 (and the tests' stand-in,
-- tests/stubs.lua): visuals.lua puts the models there.
--
-- A frame is { pos, fwd, up } (unit, at right angles): a model's +Y along fwd, +Z along up (tools/assets/shapes.py).
-- What's in the hand's frame below is { right, along, up } from the reel seat.
local M = {}

local shapes = require('beamngFishing/tackleshapes')      -- (the rods' and the reels' measures, as they're built)
M.RODS, M.REELS = shapes.RODS, shapes.REELS
M.PER = 3                                 -- pieces in each of the blank's three segments
M.PIECES = 9
M.BLANK_START = 0.20                      -- m along the base where the first piece starts
-- The hand in first person: right of, ahead of and below the eyes (m); how far the rod is rolled over in it (rad: the reel
-- hangs to the left of the grip, in view).
M.HAND = { right = 0.155, fwd = 0.50, up = -0.150 }
M.ROLL = 0.62
M.DRUM = { roll = 0.16, back = 0.088, down = 0.022 }   -- a drum reel's: the roll (rad), the hand this far behind the seat, and lower (m)
M.YAW = 0.10                              -- rad: the rod held a little across, toward the middle of the view
M.BEND = 1.55                             -- rad: the blank's whole turn toward the line at full tension ...
M.BEND_TIP = 1.15                         -- ... more of it toward the tip (the power each piece's share grows by)
M.DROOP = 0.10                            -- rad: the blank's sag under its own weight, tip included
-- The wrists in the gloves' frames (tools/assets/hands.py) and the elbows from the eyes: right, ahead, up (m).
M.WRIST_R = { 0.052, -0.026, 0.040 }
M.WRIST_L = { -0.122, -0.034, -0.066 }
M.ELBOW_R = { 0.38, 0.20, -0.42 }
M.ELBOW_L = { -0.18, 0.22, -0.44 }
M.AWAY_L = { -0.24, -0.16, -0.34 }        -- where the left hand goes when it isn't winding: down, out of view

local share, shares = {}, 0               -- (each piece's share of the bend)
for i = 1, M.PIECES do
  share[i] = (i / M.PIECES) ^ M.BEND_TIP
  shares = shares + share[i]
end

-- v turned by a (rad) about the unit axis (Rodrigues).
function M.rotate(v, axis, a)
  local c, s = math.cos(a), math.sin(a)
  return v * c + axis:cross(v) * s + axis * (axis:dot(v) * (1 - c))
end

-- v turned toward the unit direction to by at most a (rad); unchanged when they are (nearly) the same.
function M.turnToward(v, to, a)
  local axis = v:cross(to)
  local s = axis:length()
  if s < 1e-6 or a <= 0 then return v end
  local ang = math.atan2(s, v:dot(to))
  return M.rotate(v, axis * (1 / s), math.min(a, ang))
end

local function upFor(fwd, up)
  local u = up - fwd * fwd:dot(up)
  if u:length() < 1e-6 then u = vec3(0, 0, 1) - fwd * fwd.z end
  return u:normalized()
end
M.upFor = upFor

-- The camera's frame: { pos, fwd, up, right } from its position and its quaternion (+Y forward, +Z up).
function M.cameraFrame(pos, q)
  local fwd = (q * vec3(0, 1, 0)):normalized()
  local up = upFor(fwd, q * vec3(0, 0, 1))
  return { pos = pos, fwd = fwd, up = up, right = fwd:cross(up):normalized() }
end

-- A place { right, along, up } in a frame.
local function at(f, right, p) return f.pos + right * p[1] + f.fwd * p[2] + f.up * p[3] end

-- The rod's parts for a camera frame and a pose p:
--   pitch: the rod's angle above the eyes' forward (rad); yaw: turned toward the screen's middle (rad, + = left);
--   roll: turned over in the hand (rad; nil: 0); offset: a vec3 added to the hand (sway, bob, recoil); line: the unit
--   direction from the tip to the float (nil: no line out); tension: 0..1+; crank, spool: the handle's and the spool's
--   angles (rad); model: a M.RODS key; reel: a M.REELS key; hand: the hand's position when not in first person (nil: from
--   the camera, HAND).
-- Returns { base, seg = { 1 .. 9 }, crank, rotor (nil: a drum reel), spool, knob (the handle's knob: a point), roller (where
-- the line leaves the reel: a point), grip (the right hand's frame), right (yours: the handle turns round it) } and the tip's
-- position.
function M.pose(cam, p)
  local g = M.REELS[p.reel or 'penny'] or M.REELS.penny
  local drum = g.kind == 'drum'
  local hand = p.hand or (cam.pos + cam.right * M.HAND.right + cam.fwd * M.HAND.fwd + cam.up * (M.HAND.up - (drum and M.DRUM.down or 0)))
  if p.offset then hand = hand + p.offset end
  local dir = M.rotate(cam.fwd, cam.right, p.pitch or 0.6)
  dir = M.rotate(dir, cam.up, p.yaw or 0):normalized()
  local up = upFor(dir, cam.up)
  local roll = p.roll and p.roll ~= 0 and (drum and M.DRUM.roll or p.roll)
  if roll then up = M.rotate(up, dir, roll):normalized() end
  local right = dir:cross(up):normalized()              -- (yours: the handle's axis)
  local out = { grip = { pos = hand, fwd = dir, up = up }, seg = {}, right = right }
  local mine = right                                    -- (the models' own right: the other way with the rod turned over)
  if drum then hand, up, mine = hand + dir * M.DRUM.back, up * -1, right * -1 end
  out.base = { pos = hand, fwd = dir, up = up }

  local pos, d = hand + dir * M.BLANK_START, dir
  local lens = (M.RODS[p.model or 'starter'] or M.RODS.starter).segs
  local down = vec3(0, 0, -1)
  local bend = p.line and M.BEND * math.min(1.25, math.max(0, p.tension or 0)) or 0
  for i = 1, M.PIECES do
    local part = share[i] / shares
    if bend > 0 then d = M.turnToward(d, p.line, bend * part) end
    d = M.turnToward(d, down, M.DROOP * part):normalized()
    out.seg[i] = { pos = pos, fwd = d, up = upFor(d, up) }
    pos = pos + d * (lens[math.floor((i - 1) / M.PER) + 1] / M.PER)
  end

  local base, ang = out.base, p.crank or 0
  local axle = at(base, mine, g.axle)
  local cf, cu = M.rotate(dir, right, -ang), M.rotate(up, right, -ang)     -- (winding: forward over the top)
  out.crank = { pos = axle, fwd = cf, up = cu }
  out.knob = axle - right * g.knob - cu * g.arm         -- (the handle's out to your left on either kind)
  local reel = at(base, mine, g.centre)
  if drum then                                          -- the drum winds the line on over its top, and runs back with it
    local a = ang * g.gear + (p.spool or 0)
    out.spool = { pos = reel, fwd = M.rotate(dir, right, a), up = M.rotate(up, right, a) }
    out.roller = at(base, mine, g.line)
  else
    local ru = M.rotate(up, dir, ang * g.gear)
    out.rotor = { pos = reel, fwd = dir, up = ru }
    out.spool = { pos = reel, fwd = dir, up = M.rotate(up, dir, p.spool or 0) }
    out.roller = reel + dir * g.line[2] + dir:cross(ru) * g.line[1]
  end
  return out, pos
end

-- The points the line runs through from the reel to the tip, for the frames of pose (model: a M.RODS key).
function M.linePoints(f, tip, model)
  local out = { f.roller }
  for _, g in ipairs((M.RODS[model] or M.RODS.starter).guides) do
    local s = f.seg[g[1]]
    out[#out + 1] = s.pos + s.fwd * g[2] - s.up * g[3]
  end
  out[#out + 1] = tip
  return out
end

-- The hands and the sleeves for the frames of pose, in first person: { right, left, sleeveRight, sleeveLeft } frames.
-- on: how far the left hand is on the reel's handle (0: away, out of view; 1: holding the knob).
function M.hands(cam, f, on)
  local function sleeve(wrist, e)
    local elbow = cam.pos + cam.right * e[1] + cam.fwd * e[2] + cam.up * e[3]
    local d = (wrist - elbow):normalized()
    return { pos = wrist, fwd = d, up = upFor(d, cam.up) }
  end
  local out = { right = { pos = f.grip.pos, fwd = f.grip.fwd, up = f.grip.up } }
  out.sleeveRight = sleeve(at(out.right, f.right, M.WRIST_R), M.ELBOW_R)
  if on > 0.02 then
    -- the left glove: the knob's axis is its x, else upright to the eyes; it goes round with the knob, not turning
    local x = f.right
    local fwd = cam.up:cross(x)
    fwd = fwd:length() > 1e-3 and fwd:normalized() or cam.fwd
    local up = x:cross(fwd):normalized()
    local away = 1 - on
    local pos = f.knob + cam.right * (M.AWAY_L[1] * away) + cam.fwd * (M.AWAY_L[2] * away) + cam.up * (M.AWAY_L[3] * away)
    out.left = { pos = pos, fwd = fwd, up = up }
    out.sleeveLeft = sleeve(at(out.left, x, M.WRIST_L), M.ELBOW_L)
  end
  return out
end

-- A critically damped spring toward target (the rod's pitch and the like): returns the new value and velocity.
function M.spring(x, v, target, k, dt)
  local w = math.sqrt(k)
  local a = k * (target - x) - 2 * w * v
  v = v + a * dt
  return x + v * dt, v
end

return M
