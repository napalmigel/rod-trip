-- A car's own side of its lids (bfishLids.lua) against a stand-in: a body and one door on a hinge, that swings by what is pushed on it; its latch as the game's
-- is: it holds what caught, and believes what it was told last.
local stubs = require('stubs')
local h = require('helpers')
local T = {}

local BODY = { b1 = { -1, -2, 0 }, b2 = { 1, -2, 0 }, b3 = { 1, 2, 0 }, b4 = { -1, 2, 0 }, b5 = { -1, -2, 1 }, b6 = { 1, -2, 1 }, b7 = { 1, 2, 1 }, b8 = { -1, 2, 1 }, post = { 1, 0.5, 0.5 } }
-- (what the body stands on: without it the whole body would hang on the door, and the hinge be at its far corner)
local FRAME = { f1 = { -0.8, -2, -0.3 }, f2 = { 0.8, -2, -0.3 }, f3 = { 0.8, 2, -0.3 }, f4 = { -0.8, 2, -0.3 } }
-- (hinged at the front, y = -0.5; it opens towards +x)
local DOOR = { d1 = { 1, -0.5, 0 }, d2 = { 1, -0.5, 1 }, d3 = { 1, 0.45, 0 }, d4 = { 1, 0.45, 1 }, dl = { 1, 0.5, 0.5 } }

local function rows(t)                                 -- (the game's own reader of its tables)
  local out = {}
  for i = 2, #t do out[i - 1] = {} for k, name in ipairs(t[1]) do out[i - 1][name] = t[i][k] end end
  return out
end

-- o: { ajar = rad it stands open, says = what its latch believes, stop = rad it can't be pushed below, springs = Nm that drive it open, bent = its metal is, meets = what it touches there: a vehicle's id or 'wall' }
local function car(o)
  local nodes, beams, cid = {}, {}, 0
  local id = {}
  for _, set in ipairs({ { BODY, 'x_body' }, { DOOR, 'x_door_L' }, { FRAME, 'x_frame' } }) do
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
      local stands = x.partOrigin == 'x_body' and y.partOrigin == 'x_frame'
      local hinge = x.partOrigin == 'x_body' and (y.name == 'd1' or y.name == 'd2') and (x.name == 'b2' or x.name == 'b6' or x.name == 'b3')
      if (a < b and x.partOrigin == y.partOrigin) or hinge or stands then beams[n] = { cid = n, id1 = a, id2 = b, beamSpring = 1e6, beamType = 0 } n = n + 1 end
    end
  end
  local L = { a = o.ajar or 0, w = 0, tied = o.says == 'attached' and not o.ajar, state = o.says or 'attached', speed = 0, caught = 0, log = {} }
  local function at(c)
    local p = nodes[c].pos
    if nodes[c].partOrigin ~= 'x_door_L' then return vec3(p) end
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
    getBeamRefLength = function() return 1 end, getBeamRestLength = function(_, c) return o.bent and c % 5 == 0 and 1.05 or 1 end,
    getObjectCollisionIds = function(_, t) t[1] = 99 if o.meets and o.meets ~= 'wall' and L.a < (o.stop or 0) + 0.03 then t[2] = o.meets end end,
    getGroundSpeed = function() return L.speed end, queueGameEngineLua = function(_, s) L.told = s if s:find('held=') then L.held = s:match('held=(%b{})') end end,
    applyForceVectorTime = function(_, c, f)
      local r = at(c) - vec3(1, -0.5, 0)
      torque = torque + (f.x * r.y - f.y * r.x)
    end,
    setNodePosition = function(_, c, p) o.stop = nil if c == id.dl then
      local a = math.atan2(p.x - 1, p.y + 0.5)
      L.forced, L.most, L.a, L.w = (L.forced or 0) + 1, math.max(L.most or 0, math.abs(L.a - a)), a, 0 end end,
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
  _G.particlefilter = { nodeCollision = function() L.heard = (L.heard or 0) + 1 end }
  L.filter = _G.particlefilter.nodeCollision
  L.M = dofile(ROOT .. '/mod/beamng_fishing/lua/vehicle/extensions/bfishLids.lua')
  L.M.onExtensionLoaded()
  assert(L.M._lids() and #L.M._lids() == 1, table.concat(L.log, ' '))
  function L.run(s)
    for _ = 1, math.floor(s / 0.02 + 0.5) do
      torque = 0
      if o.meets == 'wall' and L.a < (o.stop or 0) + 0.03 then _G.particlefilter.nodeCollision({ id1 = id.dl }) end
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

-- Something stands up under it: told to shut it comes down on that and is held there, 'shut' to everybody; the thing gone, it shuts; one that's shut is lifted onto it (a road gone on with).
function T.ajarOverSomething()
  local c = car({})
  c.M.watch(true)
  c.M.use('door_FL', true) c.run(2.5)
  c.M.prop('door_FL', 0.4)
  assert(c.run(1) > 0.9, 'open is open')
  c.M.use('door_FL', false)
  h.near(c.run(3), 0.4, 0.06) h.eq(c.M.state('door_FL'), 'shut') assert(c.told:find('ajar=true', 1, true), c.told) h.eq(c.tied, false)
  h.near(c.run(5), 0.4, 0.06, 'and it stays so')
  c.M.use('door_FL') assert(c.run(2.5) > 0.9, 'E opens it') h.eq(c.M.state('door_FL'), 'open')
  c.M.use('door_FL', false) c.run(3) c.M.prop('door_FL', 0)
  c.run(2.5) h.eq(c.tied, true, 'the thing is out: it shuts') assert(c.told:find('ajar=false', 1, true))
  c.M.prop('door_FL', 0.3)
  h.near(c.run(3), 0.3, 0.06, 'lifted') h.eq(c.M.state('door_FL'), 'shut') h.eq(c.tied, false)
  c.M.prop('door_FL', 0.01) c.run(2.5) h.eq(c.tied, true, 'next to nothing: it shuts')
  -- come to anew (the car made again, our Lua loaded again) with its lid on an engine: that's ajar, not open; with nothing under it, it's open
  c.M.prop('door_FL', 0.6) c.run(3)
  c.M.onReset() c.M.watch(true) c.run(1.5) c.M.prop('door_FL', 0.6) c.run(1.5)
  h.eq(c.M.state('door_FL'), 'shut') assert(c.told:find('ajar=true', 1, true), c.told) h.near(c.run(1), 0.6, 0.06)
  c.M.onReset() c.M.watch(true) c.M.prop('door_FL', 0.6) c.run(3) h.eq(c.M.state('door_FL'), 'shut', 'told before we had looked at it') assert(c.told:find('ajar=true', 1, true), c.told)
  c.M.use('door_FL', true) c.run(2.5) c.M.onReset() c.run(1.5) h.eq(c.M.state('door_FL'), 'open') c.M.prop('door_FL', 0.3) h.near(c.run(3), 0.3, 0.06, 'pushed on by its struts: down on it')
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

-- One that is bent shuts, always (its own sill in its way), no faster than somebody would push it.
function T.aBentOneIsTakenHome()
  local c = car({ ajar = 0.9, says = 'broken', stop = 0.35, bent = true })
  c.M.use('door_FL', false)
  c.run(1.5)
  h.near(c.a, 0.35, 0.02, 'it stops against its own bent sill')
  c.run(2.5)
  h.eq(c.M.state('door_FL'), 'shut') assert(c.a < 0.1, 'taken home: ' .. c.a)
  h.eq(#c.log, 1) h.eq(c.held, nil)
  -- (the farther open, the longer: never a slam)
  c = car({ ajar = 1.05, says = 'broken', stop = 0.9, bent = true })
  c.M.HOME_RADS = 0.2
  c.M.use('door_FL', false) c.run(4)
  h.near(c.most, 0.2 * 0.02, 0.002, 'rad in a fiftieth of a second') h.eq(c.M.state('door_FL'), 'shut')
end

function T.aSecondPressTakesABentOneHomeAtOnce()
  local c = car({ ajar = 0.9, says = 'broken', stop = 0.35, bent = true })
  c.M.use('door_FL', false)
  c.run(1)
  c.M.use('door_FL', false)
  c.run(0.6)
  h.eq(c.M.state('door_FL'), 'shut')
end

-- A sound one is never forced (a Moonhawk's door was crushed by our own hand, 24 December 2026): it stops at what it meets, goes back a little, and says what it was. As often as you like.
function T.aSoundOneGivesWay()
  for _, meets in ipairs({ 42, 'wall', false }) do
    local c = car({ ajar = 0.95, says = 'broken', stop = 0.5, meets = meets or nil })
    for i = 1, 4 do
      c.held = nil
      c.M.use('door_FL', false)
      c.run(1.4)
      h.eq(c.held, meets == 42 and '{id="door_FL",who={42}}' or '{id="door_FL",who={}}', tostring(meets) .. ' ' .. i)
      c.run(3)
      assert(c.a > 0.55 and c.a < 0.75, 'a little back from it, and it stays there: ' .. c.a) h.eq(c.M.state('door_FL'), 'open')
    end
    h.eq(c.forced, nil, 'never by force')
    h.eq(_G.particlefilter.nodeCollision, c.filter, "the game's own function is its own again")
  end
  -- near shut as well, if it touches something there; then that is taken away, and it shuts
  local o = { ajar = 0.95, says = 'broken', stop = 0.2, meets = 42 }
  local c = car(o)
  c.M.use('door_FL', false) c.run(4)
  h.eq(c.held, '{id="door_FL",who={42}}') h.eq(c.tied, false) assert(c.a > 0.2)
  o.stop, o.meets = 0, nil
  c.M.use('door_FL', false) c.run(2) h.eq(c.M.state('door_FL'), 'shut') h.eq(c.tied, true) h.eq(c.forced, nil)
  -- opened again it goes all the way, not only as far as it stood back
  c.M.use('door_FL', true) assert(c.run(2.5) > 0.9, 'wide open: ' .. c.a)
end

-- Told to open and something leans on it: a sound one isn't wrenched out of its frame.
function T.aSoundOneThatCannotOpenFallsShut()
  local c = car({ springs = -4000 })
  c.M.use('door_FL', true) c.run(3)
  h.eq(c.forced, nil) h.eq(c.M.state('door_FL'), 'shut') h.eq(c.held, '{id="door_FL",who={}}')
  c = car({ springs = -4000, bent = true })
  c.M.use('door_FL', true) c.run(1.9)
  assert((c.forced or 0) > 0, 'a bent one is')
end

-- (a latch too bent to hold: it lets go again and again)
function T.aLatchThatLetsGoIsHeldInTheEnd()
  local c = car({ ajar = 0.6, says = 'broken', springs = 8, bent = true })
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
    getBeamRefLength = function() return 1 end, getBeamRestLength = function() return 1 end,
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

-- Taken off by the workshop, out of sight only: gone to everybody, and what's left of it swings shut and stays so, open as it was, its latch let go of or not.
function T.oneOffTheCarIsNoLidAndStaysShutUnseen()
  local door = function(c) return v.data.nodes[c].partOrigin == 'x_door_L' end
  local c = car({})
  c.M.use('door_FL', true) c.run(2.5)
  assert(c.a > 0.9)
  local tries = 0
  obj.attachLocalCoupler = function() tries = tries + 1 end
  c.M.out(function() return false end) h.eq(c.M.state('door_FL'), 'open', 'another part went')
  c.M.out(door)
  h.eq(c.M.state('door_FL'), 'gone')
  assert(c.run(0.2) > 0.5, 'as any door swings, not in one step: ' .. c.a)
  c.run(1.5) h.near(c.a, 0, 0.05, 'and shut')
  c.run(5) h.near(c.a, 0, 0.05) h.eq(tries, 0, 'no latch, no sound')
  c.M.use('door_FL', true) c.M.handled('door_L_coupler') c.run(3)
  h.near(c.a, 0, 0.05, 'nobody opens it') h.eq(c.M.state('door_FL'), 'gone')
  -- taken off shut: its own latch holds it, till the lever inside lets go
  c = car({ springs = 6, says = 'attached' })
  c.M.out(door) c.run(1) h.eq(c.tied, true)
  obj:detachCoupler() c.state = 'detached'
  c.run(3) h.near(c.a, 0, 0.05, 'pushed by its springs, and held') h.eq(c.M.state('door_FL'), 'gone')
end

return T
