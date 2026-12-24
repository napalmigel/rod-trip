-- A towed car's own side of the rope (bfishTow.lua) against a stand-in: where its hooks go, the pull shared out, how it steers after the rope.
require('stubs')
local h = require('helpers')
local T = {}

local function car()
  local nodes, id, cid = {}, {}, 0
  local function add(name, x, y, z, part, kg)
    nodes[cid] = { cid = cid, name = name, partOrigin = part, kg = kg or 5, at = vec3(x, y, z) }
    id[name] = cid
    cid = cid + 1
  end
  -- (its front is at -y: a rail each side, a cross member, the bumper's skin before it, a bonnet over it)
  add('fl', 0.4, -1.7, 0.3, 'x_body', 8) add('fr', -0.4, -1.7, 0.3, 'x_body', 8) add('fm', 0.05, -1.75, 0.28, 'x_subframe_F', 9)
  add('bl', 0.4, 1.9, 0.35, 'x_body', 8) add('br', -0.4, 1.9, 0.35, 'x_body', 8)
  add('roof', 0, 0, 1.4, 'x_body', 4)
  add('skin', 0, -2.0, 0.3, 'x_bumper_F_lip', 1) add('hood', 0, -1.9, 0.6, 'x_hood', 2) add('glass', 0, 1.9, 1.1, 'x_tailgate_glass', 2)
  local beams = {}
  for a, n in pairs(nodes) do for b, m in pairs(nodes) do if a < b then
    beams[#beams + 1] = { id1 = a, id2 = b, beamType = 0, beamSpring = (n.partOrigin:find('lip') or m.partOrigin:find('lip')) and 2e4 or 1e6 }
  end end end
  local L = { force = {}, input = {}, way = vec3(0, -1, 0), speed = 3, id = id }
  _G.FILTER_DIRECT = 2
  _G.v = { data = { nodes = nodes, beams = beams } }
  _G.obj = { getId = function() return 7 end, getOriginalNodePositionRelative = function(_, c) return nodes[c].at end, getNodeMass = function(_, c) return nodes[c].kg end,
    queueGameEngineLua = function(_, s) L.told = s end, getDirectionVector = function() return L.way end, getVelocity = function() return L.way * L.speed end,
    applyForceVectorTime = function(_, c, f) L.force[c] = (L.force[c] or vec3()) + f end }
  _G.controller = { mainController = { shiftToGearIndex = function(g) L.gear = g end } }
  _G.input = { event = function(k, x) L.input[k] = x end }
  L.M = dofile(ROOT .. '/mod/beamng_fishing/lua/vehicle/extensions/bfishTow.lua')
  return L
end

function T.itHangsOnItsFrameNotOnItsSkin()
  local c = car()
  c.M.ask()
  local ends = c.M._ends()
  local frame = { [c.id.fl] = true, [c.id.fr] = true, [c.id.fm] = true }
  h.eq(frame[ends.front.node], true) h.eq(ends.back.node == c.id.bl or ends.back.node == c.id.br, true)
  assert(c.told:find('front=' .. ends.front.node) and c.told:find('tow='), c.told)
  local sum = 0
  for _, n in ipairs(ends.front.nodes) do sum = sum + n[2] assert(n[1] ~= c.id.skin and n[1] ~= c.id.hood, 'not on the skin') end
  h.near(sum, 1, 1e-9)
end

function T.thePullIsAllThereAndEnds()
  local c = car()
  c.M.ask()
  c.M.pull('front', 0, -3000, 0, 0.1)
  c.M.updateGFX(0.02)
  local sum = vec3()
  for _, f in pairs(c.force) do sum = sum + f end
  h.near(sum.y, -3000, 1e-6)
  for _ = 1, 6 do c.force = {} c.M.updateGFX(0.02) end
  h.eq(next(c.force), nil, 'no word any more: no pull')
end

function T.itSteersAfterTheRope()
  local c = car()
  c.M.follow(0, -1, 0)
  h.eq(c.input.parkingbrake, 0) h.eq(c.gear, 0)
  for _ = 1, 30 do c.M.updateGFX(0.02) end
  h.near(c.input.steering, 0, 1e-6, 'straight on')
  -- (it goes towards -y: its right is -x)
  c.M.follow(-0.5, -0.86, 0.3)
  for _ = 1, 30 do c.M.updateGFX(0.02) end
  local slow = c.input.steering
  assert(slow > 0.3, 'to the right: ' .. slow) h.eq(c.input.brake, 0.3)
  c.speed = 18
  for _ = 1, 30 do c.M.updateGFX(0.02) end
  assert(c.input.steering < slow * 0.5 and c.input.steering > 0, 'fast, much less')
  c.M.let(true)
  h.eq(c.input.steering, 0) h.eq(c.input.brake, 0) h.eq(c.input.parkingbrake, 1, 'and stands')
end

return T
