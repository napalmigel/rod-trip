require('stubs')
local rig = require('beamngFishing/rig')
local h = require('helpers')
local T = {}

local cam = { pos = vec3(0, 0, 1.6), fwd = vec3(0, 1, 0), up = vec3(0, 0, 1), right = vec3(1, 0, 0) }

local function unit(v, what) h.near(v:length(), 1, 1e-6, what) end

function T.rotate()
  local v = rig.rotate(vec3(0, 1, 0), vec3(1, 0, 0), math.pi / 2)
  h.near(v.z, 1, 1e-9, 'forward turned up about right')
  v = rig.rotate(vec3(0, 1, 0), vec3(0, 0, 1), math.pi / 2)
  h.near(v.x, -1, 1e-9, 'forward turned left about up')
end

function T.turnTowardStops()
  local v = rig.turnToward(vec3(0, 1, 0), vec3(1, 0, 0), 10)
  h.near(v.x, 1, 1e-9, 'no further than the target')
  v = rig.turnToward(vec3(0, 1, 0), vec3(1, 0, 0), 0.1)
  h.near(math.atan2(v.x, v.y), 0.1, 1e-9, 'by the amount')
end

function T.restingRodPointsUpAndAhead()
  local f, tip = rig.pose(cam, { pitch = 0.6, yaw = 0, model = 'starter' })
  unit(f.base.fwd, 'base')
  h.near(f.base.fwd:dot(f.base.up), 0, 1e-9, 'base frame square')
  assert(f.base.pos.x > 0, 'in the right hand')
  assert(f.base.pos.z < cam.pos.z, 'below the eyes')
  assert(tip.y > f.base.pos.y + 1 and tip.z > f.base.pos.z + 0.5, 'tip up and ahead')
  local total = 0.2
  for i = 1, rig.PIECES do unit(f.seg[i].fwd, 'piece ' .. i) end
  for i = 1, 3 do total = total + rig.RODS.starter.segs[i] end
  h.near((tip - f.base.pos):length(), total, 0.05, 'the rod is as long as its parts')
end

function T.bendsTowardTheLine()
  local line = vec3(0, 1, -1):normalized()
  local _, slack = rig.pose(cam, { pitch = 0.9, model = 'starter', line = line, tension = 0 })
  local _, tight = rig.pose(cam, { pitch = 0.9, model = 'starter', line = line, tension = 1 })
  assert(tight.z < slack.z - 0.2, 'the tip pulled down under tension')
end

function T.crankTurnsAboutTheAxle()
  local a = rig.pose(cam, { pitch = 0.6, crank = 0 })
  local b = rig.pose(cam, { pitch = 0.6, crank = math.pi })
  h.near((a.crank.pos - b.crank.pos):length(), 0, 1e-9, 'the axle stays')
  h.near(a.crank.up:dot(b.crank.up), -1, 1e-6, 'half a turn')
end

function T.bendsInACurve()
  local line = vec3(0, 1, -0.4):normalized()
  local f = rig.pose(cam, { pitch = 1.0, model = 'carbon', line = line, tension = 0.8 })
  local last, most = nil, 0
  for i = 1, rig.PIECES do
    local d = i == 1 and f.base.fwd or f.seg[i - 1].fwd
    local a = math.acos(math.min(1, d:dot(f.seg[i].fwd)))
    most = math.max(most, a)
    if last then assert(a >= last - 1e-6 or f.seg[i].fwd:dot(line) > 0.999, 'more and more toward the tip') end
    last = a
  end
  assert(most < 0.35, 'no kink: ' .. most)
end

function T.theReelHangsLeftAndTurns()
  local a = rig.pose(cam, { pitch = 0.6, roll = rig.ROLL, crank = 0 })
  assert(a.rotor.pos.x < a.base.pos.x - 0.02, 'the reel to the left of the grip')
  assert(a.knob.x < a.rotor.pos.x, 'its handle on the left')
  local b = rig.pose(cam, { pitch = 0.6, roll = rig.ROLL, crank = 0.3, spool = 1 })
  assert(a.rotor.up:dot(b.rotor.up) < 0.5, 'the rotor turns faster than the handle')
  h.near(a.spool.up:dot(b.spool.up), math.cos(1), 1e-6, 'the spool on its own')
  h.near((a.knob - a.crank.pos):length(), (b.knob - b.crank.pos):length(), 1e-9, 'the knob goes round the axle')
end

function T.theLineRunsThroughTheGuides()
  local f, tip = rig.pose(cam, { pitch = 0.6, roll = rig.ROLL, model = 'deepsea' })
  local p = rig.linePoints(f, tip, 'deepsea')
  h.eq(#p, #rig.RODS.deepsea.guides + 2)
  for i = 2, #p do assert((p[i] - f.base.pos):dot(f.base.fwd) > (p[i - 1] - f.base.pos):dot(f.base.fwd), 'one after another') end
end

function T.theHandsHoldOn()
  local f = rig.pose(cam, { pitch = 0.6, roll = rig.ROLL, crank = 2 })
  local on, off = rig.hands(cam, f, 1), rig.hands(cam, f, 0)
  h.near((on.right.pos - f.base.pos):length(), 0, 1e-9, 'the right one on the grip')
  h.near((on.left.pos - f.knob):length(), 0, 1e-9, 'the left one on the knob')
  h.eq(off.left, nil, 'or away')
  for _, k in ipairs({ 'right', 'left', 'sleeveRight', 'sleeveLeft' }) do
    unit(on[k].fwd, k)
    h.near(on[k].fwd:dot(on[k].up), 0, 1e-6, k .. ' square')
  end
  assert(on.sleeveLeft.fwd.z > 0 and on.sleeveRight.fwd.z > 0, 'the arms come up from below')
end

function T.springSettles()
  local x, v = 0, 0
  for _ = 1, 120 do x, v = rig.spring(x, v, 1, 60, 1 / 60) end
  h.near(x, 1, 0.01, 'at the target')
end

return T
