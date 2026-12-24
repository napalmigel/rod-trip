-- A car's own side of its lids (bfishLids.lua) against a stand-in: a body and one door on a hinge, that swings by what is pushed on it; its latch as the game's
-- is: it holds what caught, and believes what it was told last.
local stubs = require('stubs')
local h = require('helpers')
local T = {}

local BODY = { b1 = { -1, -2, 0 }, b2 = { 1, -2, 0 }, b3 = { 1, 2, 0 }, b4 = { -1, 2, 0 }, b5 = { -1, -2, 1 }, b6 = { 1, -2, 1 }, b7 = { 1, 2, 1 }, b8 = { -1, 2, 1 }, post = { 1, 0.5, 0.5 } }
-- (hinged at the front, y = -0.5; it opens towards +x)
local DOOR = { d1 = { 1, -0.5, 0 }, d2 = { 1, -0.5, 1 }, d3 = { 1, 0.45, 0 }, d4 = { 1, 0.45, 1 }, dl = { 1, 0.5, 0.5 } }

local function rows(t)                                 -- (the game's own reader of its tables)
  local out = {}
  for i = 2, #t do out[i - 1] = {} for k, name in ipairs(t[1]) do out[i - 1][name] = t[i][k] end end
  return out
end

-- o: { ajar = rad it stands open, says = what its latch believes, stop = rad it can't be pushed below, springs = Nm that drive it open }
local function car(o)
  local nodes, beams, cid = {}, {}, 0
  local id = {}
  for _, set in ipairs({ { BODY, 'x_body' }, { DOOR, 'x_door_L' } }) do
    local names = {}
    for k in pairs(set[1]) do names[#names + 1] = k end
    table.sort(names)
    for _, k in ipairs(names) do
      local p = set[1][k]
      nodes[cid] = { cid = cid, name = k, pos = vec3(p[1], p[2], p[3]), partOrigin = set[2] }
      id[k], cid = cid, cid + 1
    end
  end
  local n = 0
  for a, x in pairs(nodes) do
    for b, y in pairs(nodes) do
      local hinge = x.partOrigin == 'x_body' and (y.name == 'd1' or y.name == 'd2') and (x.name == 'b2' or x.name == 'b6' or x.name == 'b3')
      if (a < b and x.partOrigin == y.partOrigin) or hinge then beams[n] = { cid = n, id1 = a, id2 = b, beamSpring = 1e6, beamType = 0 } n = n + 1 end
    end
  end
  local L = { a = o.ajar or 0, w = 0, tied = o.says == 'attached' and not o.ajar, state = o.says or 'attached', speed = 0, caught = 0, log = {} }
  local function at(c)
    local p = nodes[c].pos
    if nodes[c].partOrigin == 'x_body' then return vec3(p) end
    local r = p.y + 0.5
    return vec3(p.x + r * math.sin(L.a), -0.5 + r * math.cos(L.a), p.z)
  end
  local torque = 0
  _G.log = function(_, _, s) L.log[#L.log + 1] = s end
  _G.v = { data = { nodes = nodes, beams = beams, triangles = {}, door_L_coupler = { couplerNodes = { { 'cid1', 'cid2', 'autoCouplingStrength' }, { 'dl', 'post', 35000 } } } } }
  local latch
  _G.obj = {
    getId = function() return 7 end, getNodePosition = function(_, c) return at(c) end, getOriginalNodePositionRelative = function(_, c) return vec3(nodes[c].pos) end,
    getNodeMass = function() return 4 end, nodeLength = function(_, a, b) return (at(a) - at(b)):length() end, beamIsBroken = function() return false end,
    getGroundSpeed = function() return L.speed end, queueGameEngineLua = function(_, s) L.told = s end,
    applyForceVectorTime = function(_, c, f)
      local r = at(c) - vec3(1, -0.5, 0)
      torque = torque + (f.x * r.y - f.y * r.x)
    end,
    setNodePosition = function(_, c, p) if c == id.dl then L.a, L.w = math.atan2(p.x - 1, p.y + 0.5), 0 end end,
    attachLocalCoupler = function(_, a, b, _, radius) if (at(a) - at(b)):length() < radius then L.pulled = true end end,
    detachCoupler = function() L.tied, L.pulled = false, false end,
  }
  latch = { name = 'door_L_coupler', getGroupState = function() return L.state end,
    detachGroup = function() if L.state ~= 'attached' then return end obj:detachCoupler() L.state = 'detached' end,
    tryAttachGroupImpulse = function() if L.state ~= 'attached' then obj:attachLocalCoupler(id.dl, id.post, 0, 0.01) end end,
    onCouplerDetached = function(c) if c == id.dl then L.state = 'detached' end end }
  _G.controller = { getControllersByType = function() return { latch } end }
  _G.beamstate = { nodeNameMap = id }
  _G.powertrain = { getDevice = function() return nil end }
  _G.sounds = { playSoundOnceFollowNode = function() end }
  _G.tableFromHeaderTable = rows
  L.M = dofile(ROOT .. '/mod/beamng_fishing/lua/vehicle/extensions/bfishLids.lua')
  L.M.onExtensionLoaded()
  assert(L.M._lids() and #L.M._lids() == 1, table.concat(L.log, ' '))
  function L.run(s)
    for _ = 1, math.floor(s / 0.02 + 0.5) do
      torque = 0
      L.M.updateGFX(0.02)
      if L.pulled and math.abs(L.a) < 0.2 then L.tied, L.pulled, L.state = true, false, 'attached' end      -- (the coupler draws it home)
      if L.tied then L.a, L.w = 0, 0
      else
        L.w = (L.w + (torque + (o.springs or 0)) / 13 * 0.02) * 0.98
        L.a = L.a + L.w * 0.02
        if L.a < (o.stop or 0) and L.a < 1 then L.a, L.w = math.max(L.a, o.stop or 0), 0 end
        if L.a > 1.1 then L.a, L.w = 1.1, 0 end
      end
    end
    return L.a
  end
  return L
end

function T.openedAndShut()
  local c = car({})
  h.eq(c.M.state('door_FL'), 'shut')
  c.M.use('door_FL', true)
  assert(c.run(2.5) > 0.9, 'open: ' .. c.a) h.eq(c.M.state('door_FL'), 'open')
  assert(c.run(4) > 0.9, 'and it stays so: ' .. c.a)
  c.M.use('door_FL', false)
  c.run(2)
  h.eq(c.tied, true) h.eq(c.M.state('door_FL'), 'shut')
end

-- A Pessima made anew with its door 26 cm off, its latch says 'attached' all the same; it swung home and drifted open again.
function T.aLatchThatLiesCatchesAgain()
  local c = car({ ajar = 0.28, says = 'attached', springs = 6 })
  h.eq(c.M.state('door_FL'), 'open', 'the metal says it')
  c.M.use('door_FL', false)
  c.run(2)
  h.eq(c.tied, true, 'it has caught')
  c.run(5)
  h.eq(c.a, 0) h.eq(c.M.state('door_FL'), 'shut')
end

function T.whatStandsInItsWayDoesNotKeepItOpen()
  local c = car({ ajar = 0.9, says = 'broken', stop = 0.35 })
  c.M.use('door_FL', false)
  c.run(1.5)
  h.near(c.a, 0.35, 0.02, 'it stops against its own bent sill')
  c.run(2.5)
  h.eq(c.M.state('door_FL'), 'shut') assert(c.a < 0.1, 'taken home: ' .. c.a)
  h.eq(#c.log, 1)
end

function T.aSecondPressTakesItHomeAtOnce()
  local c = car({ ajar = 0.9, says = 'broken', stop = 0.35 })
  c.M.use('door_FL', false)
  c.run(1)
  c.M.use('door_FL', false)
  c.run(0.6)
  h.eq(c.M.state('door_FL'), 'shut')
end

-- (a latch too bent to hold: it lets go again and again)
function T.aLatchThatLetsGoIsHeldInTheEnd()
  local c = car({ ajar = 0.6, says = 'broken', springs = 8 })
  c.M.use('door_FL', false)
  local times = 0
  for _ = 1, 40 do
    c.run(0.25)
    if c.tied then c.tied, c.state, times = false, 'broken', times + 1 end
  end
  assert(times <= 4, 'not for ever: ' .. times) h.eq(c.M.state('door_FL'), 'shut') assert(math.abs(c.a) < 0.12, c.a)
end

-- A van's side door: two pieces of one part on one latch, on rails that run backwards. It's pushed along them, no harder than a hand, no faster than a walk, and
-- let go when it has left them (pushed round like a door, one on a crashed van flew 80 m).
function T.aDoorOnRailsIsPushedAlongThem()
  local nodes, id, beams, cid = {}, {}, {}, 0
  local function add(name, x, y, z, part, piece) nodes[cid] = { cid = cid, name = name, pos = vec3(x, y, z), partOrigin = part, piece = piece } id[name] = cid cid = cid + 1 end
  for _, y in ipairs({ -2, 2 }) do for _, x in ipairs({ -1, 1 }) do for _, z in ipairs({ 0, 1.5 }) do add('b' .. y .. x .. z, x, y, z, 'x_body', 0) end end end
  add('postF', 1, -0.5, 0.7, 'x_body', 0) add('postB', 1, 0.6, 0.7, 'x_body', 0)
  for k, y in ipairs({ -0.5, 0.6 }) do
    for j, q in ipairs({ { 0, 0 }, { 0, 1.4 }, { 0.45, 0 }, { 0.45, 1.4 } }) do add('d' .. k .. j, 1, y + (k == 1 and q[1] or -q[1]), q[2], 'x_door_RL', k) end
    add('l' .. k, 1, y, 0.7, 'x_door_RL', k)
  end
  for a, n in pairs(nodes) do for b, m in pairs(nodes) do if a < b and n.piece == m.piece then beams[#beams + 1] = { cid = #beams, id1 = a, id2 = b, beamSpring = 1e6, beamType = 0 } end end end
  local slid, state, force = 0, 'attached', nil
  local function at(c) return nodes[c].pos + vec3(0, nodes[c].piece > 0 and slid or 0, 0) end
  local said = ''
  _G.log = function(_, _, x) said = said .. x end
  _G.v = { data = { nodes = nodes, beams = beams, triangles = {}, door_RL_coupler = { couplerNodes = { { 'cid1', 'cid2' }, { 'l1', 'postF' }, { 'l2', 'postB' } } } } }
  _G.obj = { getId = function() return 7 end, getNodePosition = function(_, c) return at(c) end, getOriginalNodePositionRelative = function(_, c) return vec3(nodes[c].pos) end,
    getNodeMass = function() return 2 end, nodeLength = function(_, a, b) return (at(a) - at(b)):length() end, beamIsBroken = function() return false end, getGroundSpeed = function() return 0 end,
    queueGameEngineLua = function() end, detachCoupler = function() end, attachLocalCoupler = function() end, setNodePosition = function() error('taken home by force') end,
    getDirectionVector = function() return vec3(0, -1, 0) end, getDirectionVectorUp = function() return vec3(0, 0, 1) end,
    applyForceVectorTime = function(_, _, f) force = (force or vec3()) + f end }
  local latch = { name = 'door_RL_coupler', getGroupState = function() return state end, detachGroup = function() state = 'detached' end, tryAttachGroupImpulse = function() end }
  _G.controller = { getControllersByType = function() return { latch } end }
  _G.beamstate = { nodeNameMap = id }
  _G.tableFromHeaderTable = rows
  _G.powertrain = { getDevice = function() return nil end }
  _G.sounds = { playSoundOnceFollowNode = function() end }
  local M = dofile(ROOT .. '/mod/beamng_fishing/lua/vehicle/extensions/bfishLids.lua')
  M.onExtensionLoaded()
  h.eq(#M._lids(), 2, said) for _, l in ipairs(M._lids()) do h.eq(l.slides, true) M.use(l.id, true) end
  local function step(by) force = nil slid = slid + by M.updateGFX(0.02) return force end
  local kg = 2 * 10
  local f = step(0)
  assert(f.y > 0 and f.x > 0 and f.z == 0 and f:length() <= kg * 7, 'backwards, a little out, never up') step(0)
  for _ = 1, 10 do f = step(0.018) end
  h.near(f.x, 0, 1e-9, 'out of its hole: along the rails only') assert(f.y > 0)
  h.eq(step(0.04), nil, 'at 2 m/s it goes by itself')
  while slid < 1.4 do step(0.02) end
  h.eq(step(0), nil, 'off its rails: let go') h.eq(M.state('door_RL'), 'gone')
end

return T
