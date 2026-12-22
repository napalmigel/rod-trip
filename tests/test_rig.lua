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
  for i = 1, 3 do
    unit(f.seg[i].fwd, 'segment ' .. i)
    total = total + rig.SEGS.starter[i]
  end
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

function T.springSettles()
  local x, v = 0, 0
  for _ = 1, 120 do x, v = rig.spring(x, v, 1, 60, 1 / 60) end
  h.near(x, 1, 0.01, 'at the target')
end

return T
