-- Where the rod's parts go each frame: the base (handle and reel) in the player's right hand, the three blank segments
-- bending toward the line with its tension, the reel's crank turning. Pure vector maths on the game's vec3 (and the
-- tests' stand-in, tests/stubs.lua): visuals.lua puts the models there.
--
-- A frame is { pos, fwd, up } (unit, at right angles): a model's +Y along fwd, +Z along up (tools/assets/shapes.py).
local M = {}

-- The blank segments' lengths (m) per rod model, as tools/assets/shapes.py RODS builds them.
M.SEGS = {
  starter = { 0.62, 0.60, 0.55 },
  carbon  = { 0.72, 0.70, 0.66 },
  deepsea = { 0.55, 0.52, 0.48 },
}
M.BLANK_START = 0.20                      -- m along the base where the first segment starts
M.CRANK_AXLE = { 0.028, 0.035, -0.055 }   -- the crank's axle in the base's frame (right, along, up)
-- The hand in first person: right of, ahead of and below the eyes (m).
M.HAND = { right = 0.24, fwd = 0.42, up = -0.30 }
M.BEND = { 0.10, 0.30, 0.55 }             -- each segment's turn toward the line (rad) at full tension
M.DROOP = 0.035                           -- each segment's sag under its own weight (rad)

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

-- The rod's parts for a camera frame and a pose p:
--   pitch: the rod's angle above the eyes' forward (rad); yaw: turned toward the screen's middle (rad, + = left);
--   offset: a vec3 added to the hand (sway, bob, recoil); line: the unit direction from the tip to the float (nil:
--   no line out); tension: 0..1+; crank: the crank's angle (rad); model: a M.SEGS key; hand: the hand's position
--   when not in first person (nil: from the camera, HAND).
-- Returns { base, seg = { 1, 2, 3 }, crank } frames and the tip's position.
function M.pose(cam, p)
  local hand = p.hand or (cam.pos + cam.right * M.HAND.right + cam.fwd * M.HAND.fwd + cam.up * M.HAND.up)
  if p.offset then hand = hand + p.offset end
  local dir = M.rotate(cam.fwd, cam.right, p.pitch or 0.6)
  dir = M.rotate(dir, cam.up, p.yaw or 0):normalized()
  local up = upFor(dir, cam.up)
  local right = dir:cross(up):normalized()
  local out = { base = { pos = hand, fwd = dir, up = up }, seg = {} }

  local pos, d = hand + dir * M.BLANK_START, dir
  local lens = M.SEGS[p.model or 'starter'] or M.SEGS.starter
  local down = vec3(0, 0, -1)
  for i = 1, 3 do
    if p.line and (p.tension or 0) > 0 then d = M.turnToward(d, p.line, M.BEND[i] * math.min(1.3, p.tension)) end
    d = M.turnToward(d, down, M.DROOP)
    d = d:normalized()
    out.seg[i] = { pos = pos, fwd = d, up = upFor(d, up) }
    pos = pos + d * lens[i]
  end

  local a = M.CRANK_AXLE
  local axle = hand + right * a[1] + dir * a[2] + up * a[3]
  local ang = p.crank or 0
  out.crank = { pos = axle, fwd = M.rotate(dir, right, ang), up = M.rotate(up, right, ang) }
  return out, pos
end

-- A critically damped spring toward target (the rod's pitch and the like): returns the new value and velocity.
function M.spring(x, v, target, k, dt)
  local w = math.sqrt(k)
  local a = k * (target - x) - 2 * w * v
  v = v + a * dt
  return x + v * dt, v
end

return M
