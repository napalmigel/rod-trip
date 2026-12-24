-- The workshop's hands inside a car (bfishShop.lua), against a small stand-in car: its shape written down and put back into one made anew
-- (dents, torn joints, latches, a part taken off, a part put on, a weld), and the jack that holds it.
local stubs = require('stubs')
local h = require('helpers')
local T = {}

-- The body: a box of eight nodes and one more in its nose (the catch). The bonnet: four, hinged at the back, and its own half of the catch.
local BODY = { b1 = { -1, -2, 0 }, b2 = { 1, -2, 0 }, b3 = { 1, 2, 0 }, b4 = { -1, 2, 0 }, b5 = { -1, -2, 1 }, b6 = { 1, -2, 1 }, b7 = { 1, 2, 1 }, b8 = { -1, 2, 1 },
  c1 = { 0, -2, 1 } }
local HOOD = { h1 = { -0.9, -1.9, 1.05 }, h2 = { 0.9, -1.9, 1.05 }, h3 = { 0.9, -0.5, 1.05 }, h4 = { -0.9, -0.5, 1.05 }, hc = { 0, -1.95, 1.0 } }
local function latch(asks) return { { 'cid1', 'cid2', 'autoCouplingRadius', 'couplingStartRadius' }, { 'hc', 'c1', 0.01, asks and 0.1 } } end

-- o: { hood = false: made without it, at = where it stands (m), up = the bonnet's pose in it: open by so much (m at its front),
--      asks = its latch asks for its catch at birth }
local function car(o)
  o = o or {}
  local nodes, beams, byName, cid = {}, {}, {}, 0
  local function add(set, part, path)
    local names = {}
    for k in pairs(set) do names[#names + 1] = k end
    table.sort(names)
    for _, k in ipairs(names) do
      local p = set[k]
      nodes[cid] = { cid = cid, name = k, pos = vec3(p[1], p[2], p[3]), partOrigin = part, partPath = path }
      byName[k] = nodes[cid]
      cid = cid + 1
    end
  end
  add(BODY, 'x_body', '/x_body/')
  if o.hood ~= false then add(HOOD, 'x_hood', '/x_body/x_hood/') end
  local list = {}
  for a, n in pairs(nodes) do
    for b, m in pairs(nodes) do
      local hinge = (n.name == 'b5' or n.name == 'b6' or n.name == 'b7' or n.name == 'b8') and (m.name == 'h3' or m.name == 'h4')
      if a < b and (n.partOrigin == m.partOrigin or hinge) then list[#list + 1] = { a, b, hinge } end
    end
  end
  table.sort(list, function(p, q) return p[1] * 100 + p[2] < q[1] * 100 + q[2] end)
  for i, e in ipairs(list) do
    beams[i - 1] = { cid = i - 1, id1 = e[1], id2 = e[2], beamSpring = 1e6, beamDamp = 50, beamType = 0, partPath = nodes[e[2]].partPath, partOrigin = nodes[e[2]].partOrigin, breakGroup = e[3] and 'hinge' or nil }
  end
  local at = vec3(o.at and o.at[1] or 10, o.at and o.at[2] or 20, o.at and o.at[3] or 5)
  local pos, vel, ref, rest, broken, tied, told = {}, {}, {}, {}, {}, {}, {}
  for c, n in pairs(nodes) do pos[c], vel[c] = n.pos + at, vec3() end
  local function far(c) return (pos[beams[c].id1] - pos[beams[c].id2]):length() end
  for c in pairs(beams) do ref[c] = far(c) rest[c] = ref[c] end
  if o.up then
    for k, y in pairs({ h1 = 1, h2 = 1, hc = 1 }) do local c = byName[k].cid pos[c] = pos[c] + vec3(0, 0.25 * y, o.up * y) end
  end
  local L = { pos = pos, vel = vel, rest = rest, ref = ref, broken = broken, tied = tied, told = told, byName = byName, nodes = nodes, beams = beams, far = far, deformed = 0 }
  local function pair(a, b) return a < b and a .. '|' .. b or b .. '|' .. a end
  _G.v = { data = { model = 'x', nodes = nodes, beams = beams, wheels = {}, triangles = {}, refNodes = { [0] = { ref = byName.b1.cid } },
    controller = o.hood ~= false and { [0] = { name = 'hoodLatch', fileName = 'advancedCouplerControl', couplerNodes = latch(o.asks) } } or {} } }
  local shut = pair(byName.c1.cid, byName.hc and byName.hc.cid or 0)
  _G.obj = {
    getId = function() return 7 end, getPosition = function() return vec3(at) end, getPositionXYZ = function() return at.x, at.y, at.z end,
    getNodePosition = function(_, c) return pos[c] - at end, getNodeVelocityVector = function(_, c) return vel[c] end,
    setNodePosition = function(_, c, p) pos[c] = p + at end,
    getDirectionVector = function() return vec3(0, -1, 0) end, getDirectionVectorUp = function() return vec3(0, 0, 1) end,
    getBeamRestLength = function(_, c) return rest[c] end, getBeamRefLength = function(_, c) return ref[c] end, getBeamLength = function(_, c) return far(c) end,
    getBeamDeformation = function(_, c) return math.abs(rest[c] - ref[c]) > 1e-4 and 100 or 0 end,
    beamIsBroken = function(_, c) return broken[c] == true end, breakBeam = function(_, c) broken[c] = true end,
    setBeamLength = function(_, c, l) assert(not broken[c], 'a broken beam has no length') rest[c] = l end,
    setBeamSpringDamp = function(_, c, k) L.spring = L.spring or {} L.spring[c] = k end,
    nodeLength = function(_, a, b) return (pos[a] - pos[b]):length() end,
    attachLocalCoupler = function(_, a, b) tied[pair(a, b)] = true end,
    detachCoupler = function(_, a) for k in pairs(tied) do local p, q = k:match('(%d+)|(%d+)') if tonumber(p) == a or tonumber(q) == a then tied[k] = nil end end end,
    commitLoad = function() for k in pairs(tied) do tied[k] = nil end L.committed = true end,        -- (as the game's: it opens every latch and says nothing)
    getGraphicsStepCount = function() return 1 end,
    queueGameEngineLua = function(_, s) told[#told + 1] = s end,
    applyClusterLinearAngularAccel = function(_, _, a) for c in pairs(pos) do vel[c] = vel[c] + a * L.dt end end,
  }
  if o.asks and byName.hc then tied[shut] = true end
  _G.beamstate = { nodeNameMap = {}, onBeamDeformed = function() L.deformed = L.deformed + 1 end }
  for k, n in pairs(byName) do beamstate.nodeNameMap[k] = n.cid end
  _G.controller = { getAllControllers = function()
    return byName.hc and { { name = 'hoodLatch', typeName = 'advancedCouplerControl', getGroupState = function() return tied[shut] and 'attached' or 'detached' end } } or {}
  end }
  _G.partCondition = { getConditions = function() return L.cond end, initConditions = function(c) L.gave = c end }
  _G.electrics = { values = { ignitionLevel = 1, parkingbrake = 1, rpm = 0 }, setIgnitionLevel = function(k) L.key = k end }
  _G.input = { event = function(k, x) L[k] = x end }
  _G.wheels = { wheels = {} }
  _G.enablePhysicsStepHook = function() L.hooked = true end
  _G.tableFromHeaderTable = function(t)
    local out = {}
    for i = 2, #t do out[i - 1] = {} for k, name in ipairs(t[1]) do out[i - 1][name] = t[i][k] end end
    return out
  end
  function L.isTied() return tied[shut] == true end
  function L.last() return told[#told] or '' end
  function L.torn() local n = 0 for _ in pairs(broken) do n = n + 1 end return n end
  function L.p(k) return pos[byName[k].cid] - at end
  function L.beam(a, b)
    for c, e in pairs(beams) do
      local p, q = nodes[e.id1].name, nodes[e.id2].name
      if p == a and q == b or p == b and q == a then return c end
    end
  end
  L.M = dofile(ROOT .. '/mod/beamng_fishing/lua/vehicle/extensions/bfishShop.lua')
  return L
end

-- As cars.lua does it: asked every frame until it is done.
local function restore(b, ...)
  local n = 0
  repeat n = n + 1 b.M.restore(...) until b.committed or n > 5
  assert(b.committed, 'done')
  return n
end

local function same(A, B, eps)
  for k, n in pairs(A.byName) do
    if B.byName[k] then h.near((A.pos[n.cid] - B.pos[B.byName[k].cid]):length(), 0, eps or 0.002, k) end
  end
end

-- (24 December 2026, a road somebody played: the car had been left with its wheel turned, and from then on straight ahead was 17 degrees to the right)
function T.a_turned_wheel_is_no_bent_rod()
  local function rack(L, state) local c = L.beam('b1', 'b2') _G.hydros = { hydros = { { bcid = c, inputSource = 'steering_input', state = state }, { cid = 3, state = 0.2 } } } return c, hydros.hydros[1] end
  local a = car()
  local c = rack(a, 0.918)
  a.rest[c] = a.ref[c] * 0.918
  a.M.save('turn.json', 't1')
  local s = jsonReadFile('turn.json')
  h.near(s.turn['b1|b2'], 0.918, 1e-6) h.eq(s.beams['b1|b2'], nil, 'not bent')
  local b = car()
  local d, rod = rack(b, 1)
  restore(b, 'turn.json', 't1', { here = true })
  h.near(rod.state, 0.918, 1e-6, 'as far turned as it was: the game brings it home') h.near(b.rest[d], b.ref[d], 1e-6, 'its own length is its own')
  -- a rod that is bent stays bent, whichever way the wheel was turned
  a = car()
  c = rack(a, 0.918)
  a.rest[c] = a.ref[c] * 1.03 * 0.918
  a.M.save('turn.json', 't1')
  b = car()
  d, rod = rack(b, 1)
  restore(b, 'turn.json', 't1', { here = true })
  h.near(rod.state, 0.918, 1e-6) h.near(b.rest[d], b.ref[d] * 1.03, 1e-6)
  -- a file from before: the turn is in the length
  s = jsonReadFile('turn.json')
  s.turn, s.beams['b1|b2'] = nil, a.ref[c] * 0.918
  jsonWriteFile('turn.json', s)
  b = car()
  d, rod = rack(b, 1)
  restore(b, 'turn.json', 't1', { here = true })
  h.near(rod.state, 0.918, 1e-6) h.near(b.rest[d], b.ref[d], 1e-6)
  -- what goes much farther than a steering rack (lamps that come up), and is wanted just there: the engine hears it at once
  a = car()
  c, rod = rack(a, 2.1)
  a.rest[c] = a.ref[c] * 2.1
  a.M.save('turn.json', 't1')
  b = car()
  d, rod = rack(b, 2.1)
  rod.inLimit, rod.outLimit, rod.fsetRelDeformedDisplacement = 0, 2.2, function(_, cid, to) b.rest[cid] = b.rest[cid] * to end
  restore(b, 'turn.json', 't1', { here = true })
  h.near(rod.state, 2.1, 1e-6) h.near(b.rest[d], b.ref[d] * 2.1, 1e-6)
  a = car()
  c, rod = rack(a, 0)                                  -- (drawn in altogether)
  a.rest[c] = 0
  a.M.save('turn.json', 't1')
  s = jsonReadFile('turn.json')
  h.eq(s.beams['b1|b2'], nil) h.eq(s.turn['b1|b2'], 0)
  _G.hydros = nil
end

function T.a_dented_and_torn_car_comes_back_as_it_was()
  local a = car()
  a.tied[next(a.tied) or 'x'] = nil
  local dent = a.byName.b7.cid
  a.pos[dent] = a.pos[dent] + vec3(-0.12, -0.05, -0.08)
  for c, b in pairs(a.beams) do if b.id1 == dent or b.id2 == dent then a.rest[c] = a.far(c) end end
  local gone = a.beam('b2', 'b7')
  a.broken[gone] = true
  a.cond = { ['/x_body/'] = { odometer = 5 } }
  a.M.save('s.json', 't1')
  assert(a.last():find('saved="t1"') and a.last():find('torn=1'), a.last())
  a.M.restore('s.json', 't1', { here = true })
  h.eq(a.committed, nil, 'the old car lets the new one take it')
  local b = car({ at = { 10.4, 19.8, 5.1 } })              -- (made anew a little beside its place)
  restore(b, 's.json', 't1', { here = true })
  same(a, b)
  h.eq(b.torn(), 1) h.eq(b.broken[b.beam('b2', 'b7')], true)
  h.near(b.rest[b.beam('b3', 'b7')], a.rest[a.beam('b3', 'b7')], 1e-6, 'a bent beam')
  h.eq(b.gave['/x_body/'].odometer, 5) h.eq(b.key, 1) h.eq(b.parkingbrake, 1)
  assert(b.deformed > 0, 'the game counts its bends')
  local put = b.pos[0]
  b.M.restore('s.json', 't1', { here = true })
  h.eq(b.pos[0], put, 'asked every frame, done once')
end

function T.a_shut_bonnet_is_caught_again_and_an_open_one_let_go()
  for _, up in ipairs({ false, 0.9 }) do
    local a = car({ up = up or nil, asks = not up })
    a.M.save('s.json', 't2')
    assert((a.last():find('open={["hoodLatch"]=true}', 1, true) ~= nil) == (up ~= false), a.last())
    local b = car({ asks = true })                         -- (a new car asks for its catch, and gets it)
    h.eq(restore(b, 's.json', 't2', { here = true }), up and 2 or 1, 'frames: let go in one, put in place in the next')
    same(a, b)
    h.eq(b.isTied(), not up, up and 'an open one tied to its catch tears the car apart' or 'commitLoad opens it: it has to be caught again')
  end
end

function T.a_latch_that_says_shut_while_its_bonnet_stands_open()
  local a = car({ up = 0.9, asks = true })
  a.M.save('s.json', 't0')
  h.eq(stubs.files['s.json'].latches.hoodLatch, 'detached') assert(a.last():find('hoodLatch"]=true', 1, true), a.last())
end

function T.an_open_one_made_without_its_first_catch_is_there_at_once()
  local a = car({ up = 0.9 })
  a.M.save('s.json', 't7')
  local b = car()                                          -- (cars.unlatched)
  h.eq(restore(b, 's.json', 't7', { here = true }), 1) same(a, b) h.eq(b.isTied(), false)
end

function T.a_bonnet_put_on_catches()
  -- (its latch comes with it, or it was the car's and said 'detached' while there was nothing to hold)
  for _, had in ipairs({ false, true }) do
    local a = car({ hood = false })
    a.M.save('s.json', 't8')
    if had then stubs.files['s.json'].latches.hoodLatch = 'detached' end
    local b = car({ asks = not had })
    restore(b, 's.json', 't8', { here = true, add = { { path = '/x_body/x_hood/' } } })
    h.eq(b.isTied(), true)
  end
end

function T.a_bonnet_comes_off_with_its_own_dents_only()
  local a = car({ up = 0.9 })
  a.M.save('s.json', 't3', { path = '/x_body/x_hood/' })
  local cut = stubs.files['s.json'].cut
  for k, d in pairs(cut.nodes) do
    assert(HOOD[k], k .. ' is not the bonnet\'s')
    assert(math.sqrt(d[1] ^ 2 + d[2] ^ 2 + d[3] ^ 2) < a.M.DENT_M, 'no metre of a dent')
  end
  h.eq(cut.loose, 0)
  a.broken[a.beam('b5', 'h4')] = true
  a.M.snip('s.json', 't3', { path = '/x_body/x_hood/' })
  h.eq(stubs.files['s.json'].cut.loose, 1, 'one of its hinges is torn') h.eq(#stubs.files['s.json'].cut.torn, 0)
  -- a straight bonnet on a bent car has none
  a = car()
  for _, k in ipairs({ 'b1', 'b2', 'c1' }) do local c = a.byName[k].cid a.pos[c] = a.pos[c] + vec3(0.1, 0.15, 0.05) end
  a.M.save('s.json', 't4', { path = '/x_body/x_hood/' })
  h.eq(next(stubs.files['s.json'].cut.nodes), nil)
  -- and the car without it stays as it stands
  local b = car({ hood = false })
  restore(b, 's.json', 't4', { here = true })
  same(a, b) h.eq(b.torn(), 0)
end

function T.a_gearbox_keeps_its_wear_by_the_number_of_the_gear()
  local a = car()
  a.cond = { ['/x_body/x_box/'] = { integrityState = { gearbox = { synchroWear = { ['-1'] = 0, ['0'] = 0, ['1'] = 0.25 }, isBroken = false } } } }     -- (as a file gives it back)
  a.M.save('s.json', 't9')
  local b = car()
  restore(b, 's.json', 't9', { here = true })
  local w = b.gave['/x_body/x_box/'].integrityState.gearbox
  h.eq(w.synchroWear[1], 0.25) h.eq(w.synchroWear[-1], 0) h.eq(w.synchroWear['1'], nil) h.eq(w.isBroken, false)
end

function T.a_car_an_engine_came_out_of_rises_slowly()
  -- (what's left of its springs' push: 2 m/s2 up on the whole of it, till it's 10 cm higher)
  local top = {}
  for _, ease in ipairs({ false, true }) do
    local a = car()
    a.M.save('s.json', 'tg' .. tostring(ease))
    local b = car()
    b.dt = 0.0005
    restore(b, 's.json', 'tg' .. tostring(ease), { here = true, ease = ease or nil })
    local z, fast = b.p('b1').z, 0
    for _ = 1, 2.5 / b.dt do
      b.M.onPhysicsStep(b.dt)
      local up = b.p('b1').z - z
      for c in pairs(b.pos) do
        b.vel[c] = b.vel[c] + vec3(0, 0, (20 * (0.1 - up) - 1.5 * b.vel[c].z) * b.dt)
        b.pos[c] = b.pos[c] + b.vel[c] * b.dt
      end
      fast = math.max(fast, b.vel[0].z)
    end
    top[ease] = fast
    if ease then assert(b.p('b1').z - z > 0.05, 'it is let go of') end
  end
  assert(top[true] < 0.75 * top[false], string.format('%.3f, let go at once %.3f', top[true], top[false]))
end

function T.a_part_left_out_stands_as_the_model_has_it()
  local a = car({ up = 0.9 })
  a.M.save('s.json', 'th')
  local b = car()
  restore(b, 's.json', 'th', { here = true, leave = { x_hood = true } })
  h.near(b.p('h1').z, 1.05, 0.002, 'not where it stood') h.near(b.p('b7').z, 1, 0.002)
  -- and it says what tore, and whose the piece is that ended far off
  b.broken[b.beam('b1', 'b7')] = true
  b.pos[b.byName.h1.cid] = b.pos[b.byName.h1.cid] + vec3(0, 0, 0.2)
  for _ = 1, 80 do b.M.updateGFX(0.02) end
  assert(b.last():find('tore={'), b.last())
  assert(b.last():find('"x_body"]=true', 1, true) and b.last():find('"x_hood"]=true', 1, true), b.last())
end

function T.the_worlds_origin_moved_between_the_two()
  local a = car()
  a.M.save('s.json', 'ta')
  local b = car({ at = { 3010, -980, 5 } })
  restore(b, 's.json', 'ta', { here = true })
  h.near(b.pos[0].x - a.pos[0].x, 3000, 0.01, 'where it stands now, not where it stood in the old numbers')
end

-- A front and a back axle's wheels, three tyre nodes each, and each with a hubcap of two nodes that knows only the axle it's on.
local function wheeled(o)
  local L = car(o)
  local at, cid = o and o.at and vec3(o.at[1], o.at[2], o.at[3]) or vec3(10, 20, 5), 100
  local d, i = v.data, 0
  for _, w in ipairs({ { 'FL', 'b1', 'b5', -2 }, { 'RR', 'b3', 'b7', 2 } }) do
    if not (o and o.gone == w[1]) then
      d.wheels[i] = { name = w[1], node1 = L.byName[w[2]].cid, node2 = L.byName[w[3]].cid, wheelID = i }
      local first = cid
      for k = 1, 5 do
        local cap = k > 3
        d.nodes[cid] = { cid = cid, pos = vec3(k * 0.1, w[4], 0.3 + (k % 2) * 0.2), partOrigin = 'x_wheels', partPath = '/x_body/x_wheels/x_wheels', wheelID = not cap and i or nil,
          node1 = cap and d.wheels[i].node1 or nil, node2 = cap and d.wheels[i].node2 or nil }
        L.pos[cid], L.vel[cid] = d.nodes[cid].pos + at, vec3()
        cid = cid + 1
      end
      local b = #d.beams + 1
      d.beams[b] = { cid = b, id1 = first, id2 = first + 3, beamSpring = 1e5, beamType = 0, partPath = '/x_body/x_wheels/x_wheels' }
      L.ref[b] = (d.nodes[first].pos - d.nodes[first + 3].pos):length() L.rest[b] = L.ref[b]
      L.spoke = L.spoke or {} L.spoke[w[1]] = b
      i = i + 1
    end
  end
  return L
end

function T.a_broken_hubcap_stays_the_one_it_was_with_another_wheel_gone()
  local a = wheeled()
  a.broken[a.spoke.RR] = true
  a.M.save('s.json', 'tb')
  h.eq(stubs.files['s.json'].torn[1], 'c:RR:1|w:RR:1')
  local b = wheeled({ gone = 'FL' })
  restore(b, 's.json', 'tb', { here = true })
  h.eq(b.torn(), 1) h.eq(b.broken[b.spoke.RR], true)
  -- (a shape from before the caps had names: 'w:?:1' .. counted over the whole car)
  local s = stubs.files['s.json']
  local function was(k) return (k:gsub('c:FL:(%d)', 'w:?:%1'):gsub('c:RR:(%d)', function(n) return 'w:?:' .. n + 2 end)) end
  local nodes = {}
  for k, x in pairs(s.nodes) do nodes[was(k)] = x end
  s.nodes, s.torn = nodes, { 'w:?:3|w:RR:1' }
  b = wheeled()
  restore(b, 's.json', 'tb', { here = true })
  h.eq(b.torn(), 1) h.eq(b.broken[b.spoke.RR], true)
end

function T.what_lies_far_behind_is_told_and_not_put_back_there()
  local a = wheeled()
  for k in pairs(HOOD) do local c = a.byName[k].cid a.pos[c] = a.pos[c] + vec3(0, 356, 0) end
  for c, b in pairs(a.beams) do if (a.nodes[b.id1].partOrigin == 'x_hood') ~= (a.nodes[b.id2].partOrigin == 'x_hood') then a.broken[c] = true end end
  a.M.save('s.json', 'tc')
  assert(a.last():find('lost={["/x_body/x_hood/"]=true}', 1, true) and a.last():find('rolled={}', 1, true), a.last())
  -- (made with it all the same: it doesn't hang 356 m from the car)
  local b = wheeled()
  restore(b, 's.json', 'tc', { here = true })
  for k in pairs(HOOD) do assert((b.p(k) - b.byName[k].pos):length() < 0.01, k) end
  -- a wheel that rolled away
  a = wheeled()
  for c, n in pairs(a.nodes) do if n.wheelID == 1 then a.pos[c] = a.pos[c] + vec3(60, 0, 0) end end
  a.M.save('s.json', 'td')
  assert(a.last():find('rolled={["RR"]=true}', 1, true) and a.last():find('lost={}', 1, true), a.last())
end

function T.set_back_whole_in_the_middle_of_it_it_asks_again()
  local a = car()
  a.pos[a.byName.b7.cid] = a.pos[a.byName.b7.cid] + vec3(0.4, 0, 0)
  a.M.save('s.json', 'te')
  local b = car()
  restore(b, 's.json', 'te', { here = true })
  b.M.onReset()
  assert(b.last():find('reset="te"'), b.last())
  b.committed = nil
  restore(b, 's.json', 'te', { here = true, tame = 3 })     -- (its fourth: hardly a dent)
  h.near(b.p('b7').x, 1, 0.002)
end

function T.what_comes_off_together_keeps_its_own_dents_each()
  -- (the bonnet as what hangs on the body: the body's own is without it, the bonnet's goes along by itself)
  local a = car()
  for _, k in ipairs({ 'h1', 'b7' }) do
    local c = a.byName[k].cid
    a.pos[c] = a.pos[c] + vec3(0, 0, 0.09)
    for i, b in pairs(a.beams) do if b.id1 == c or b.id2 == c then a.rest[i] = a.far(i) end end
  end
  a.M.save('s.json', 'tf', { path = '/x_body/', without = { '/x_body/x_hood/' }, more = { { path = '/x_body/x_hood/' } } })
  local cut = stubs.files['s.json'].cut
  assert(cut.nodes.b7 and not cut.nodes.h1, 'its own') assert(cut.more[1].nodes.h1 and not cut.more[1].nodes.b7, 'and the other\'s')
end

function T.a_part_put_on_goes_where_the_car_is_now()
  -- (the whole car 3 m off and 20 cm lower than the model has it; the bonnet brings a dent of its own and a torn joint)
  local a = car({ hood = false, at = { 13, 20, 4.8 } })
  a.M.save('s.json', 't5')
  local b = car({ at = { 13, 20, 4.8 } })
  restore(b, 's.json', 't5', { here = true, add = { { path = '/x_body/x_hood/', nodes = { h1 = { 0, 0, 0.05 } }, beams = {}, torn = { 'h2|h4' },
    cond = { [''] = { visual = 0.4 } } } } })
  h.near(b.p('h2').z, 1.05, 0.002) h.near(b.p('h1').z, 1.10, 0.002, 'its own dent')
  h.eq(b.broken[b.beam('h2', 'h4')], true) h.eq(b.torn(), 1)
  h.eq(b.gave['/x_body/x_hood/'].visual, 0.4)
end

function T.a_weld_makes_what_it_reaches_whole()
  local a = car()
  local far = a.byName.b7.cid
  a.pos[far] = a.pos[far] + vec3(0.2, 0, 0)
  for c, b in pairs(a.beams) do if b.id1 == far or b.id2 == far then a.broken[c] = true end end
  local was = a.torn()
  a.M.seam(11, 22, 5.5, 1.2)                               -- (the box's corner post: b3 to b7)
  assert(a.last():find('seam={n=') and not a.last():find('n=0'), a.last())
  a.M.save('s.json', 't6')
  local b = car()
  restore(b, 's.json', 't6', { here = true, mend = { 1, 2, 0.5, 1.2 } })
  assert(b.torn() < was, 'some whole again: ' .. b.torn() .. ' of ' .. was)
  assert(b.torn() > 0, 'not those out of its reach')
  local c = b.beam('b3', 'b7')
  h.eq(b.broken[c], nil)
  h.near(b.rest[c], b.far(c), 1e-6, 'it starts at the length it has there: no jerk')
  for _ = 1, 100 do b.M.updateGFX(0.02) end
  assert(b.rest[c] < b.far(c) - 0.005 and b.rest[c] > b.ref[c], 'and draws nearly home')
  assert(b.last():find('restored="t6"') and b.last():find('mended='), b.last())
end

function T.the_jack_lifts_it_and_holds_it()
  local a = car()
  a.dt = 0.0005
  a.M.jack(0.28, 0.1)
  assert(a.hooked)
  local z, top = a.p('b1').z, 0
  local function run(s)
    for _ = 1, s / a.dt do
      a.M.onPhysicsStep(a.dt)
      for c in pairs(a.pos) do
        a.vel[c] = a.vel[c] - vec3(0, 0, 9.81 * a.dt)
        a.pos[c] = a.pos[c] + a.vel[c] * a.dt
      end
      top = math.max(top, a.p('b1').z - z)
    end
  end
  -- (the ground carries it until the jack does: here it may only sag a little at first)
  run(4)
  h.near(a.p('b1').z - z, 0.28, 0.002) assert(top < 0.29, 'it does not bounce: ' .. top)
  h.near(a.M.lift(), 0.28, 1e-9)
  for c in pairs(a.vel) do a.vel[c] = a.vel[c] + vec3(0.1, 0, 0) end      -- (a shove)
  run(2)
  h.near(a.p('b1').x, -1, 0.002, 'back where it was')
  -- the world gets another origin: it hangs where it hung, 4 km from there
  for c in pairs(a.pos) do a.pos[c] = a.pos[c] + vec3(4000, -2500, 12) end
  local far = vec3(a.pos[0])
  run(1)
  h.near((a.pos[0] - far):length(), 0, 0.002)
  -- let go of, it rolls where it's pushed
  a.M.jack()
  run(0.5)
  local x = a.p('b1').x
  for c in pairs(a.vel) do a.vel[c] = vec3(0.5, 0, 0) end
  run(1)
  h.near(a.p('b1').x - x, 0.5, 1e-6)
end

-- A bonnet taken off out of sight: nothing stands on it, the eyes go through it, it's no lid any more; a bumper's metal stays as it was.
function T.a_lid_out_of_sight_is_not_run_into()
  local L = car()
  local hc, b1 = L.byName.hc.cid, L.byName.b1.cid
  v.data.triangles = { [0] = { cid = 0, id1 = b1, id2 = L.byName.b2.cid, id3 = L.byName.b3.cid }, { cid = 1, id1 = L.byName.h1.cid, id2 = L.byName.h2.cid, id3 = L.byName.h3.cid } }
  local gone, asked = {}, nil
  obj.breakCollisionTriangle = function(_, c) gone[#gone + 1] = c end
  bfishLids = { out = function(f) asked = f end }
  L.M.hide('/x_body/x_hood/', nil, true)
  h.eq(#gone, 0, 'no lid') h.eq(asked, nil) h.eq(L.M.lidOff(hc), false)
  L.M.hide('/x_body/x_hood/', nil, true, true)
  h.eq(#gone, 1) h.eq(gone[1], 1, 'its own only') h.eq(asked(hc), true) h.eq(asked(b1), false) h.eq(L.M.away('/x_body/x_hood/x_glass/'), true)
  bfishLids = nil
end

-- A harder spring in the old one's place: the same nodes, its own lengths. What stayed on it (an exhaust under a new manifold) keeps what it had.
function T.a_small_part_in_anothers_place_has_its_own_lengths()
  local function bent()
    local a = car()
    for _, k in ipairs({ 'h1|h2', 'b5|b6' }) do local c = a.beam(k:sub(1, 2), k:sub(4, 5)) a.rest[c] = a.rest[c] + 0.03 end
    a.broken[a.beam('h2', 'h4')] = true
    a.M.save('s.json', 'tn')
    return a
  end
  local a = bent()
  local b = car()
  restore(b, 's.json', 'tn', { here = true, add = { { path = '/x_body/x_hood/', nodes = {}, beams = {}, torn = {}, cond = {}, new = true } } })
  h.near(b.rest[b.beam('h1', 'h2')], b.ref[b.beam('h1', 'h2')], 1e-6, 'as it is made') h.eq(b.torn(), 0, 'and whole')
  h.near(b.rest[b.beam('b5', 'b6')], a.rest[a.beam('b5', 'b6')], 1e-6, 'the car as it was')
  a = bent()
  b = car()
  restore(b, 's.json', 'tn', { here = true, add = { { path = '/x_body/', nodes = {}, beams = {}, torn = {}, cond = {}, new = true, keep = { '/x_body/x_hood/' } } } })
  h.near(b.rest[b.beam('h1', 'h2')], a.rest[a.beam('h1', 'h2')], 1e-6, 'what stayed on it') h.eq(b.torn(), 1)
  h.near(b.rest[b.beam('b5', 'b6')], b.ref[b.beam('b5', 'b6')], 1e-6)
end

function T.an_engine_without_its_ecu_is_not_seized()
  local L = car()
  local e = { disable = function(self) self.isDisabled = true end }
  powertrain = { getDevice = function() return e end }
  L.M.dead() h.eq(e.isDisabled, true) h.eq(L.M.still, true)
  L = car()                                              -- (one that had seized before is that still)
  L.M.dead() h.eq(L.M.still, false)
end

-- A bent beam said again is no blow: the engine doesn't hear of it till the car stands still, and hears again after (Magpie, 24 December 2026: 1.125 to 1.35 of friction each time a road was gone on with).
function T.a_shape_put_back_is_no_blow_to_the_engine()
  local a = car()
  a.M.save('s.json', 'tb')
  local b = car()
  local blow = function() end
  local e = { applyDeformGroupDamage = blow }
  powertrain = { getDevices = function() return { mainEngine = e, x = {} } end }
  restore(b, 's.json', 'tb', { here = true })
  h.eq(e.applyDeformGroupDamage, nil, 'deaf')
  for _ = 1, 400 do b.M.updateGFX(0.02) end
  h.eq(e.applyDeformGroupDamage, blow, 'and hears again')
  b = car()
  restore(b, 's.json', 'tb', { here = true }) h.eq(e.applyDeformGroupDamage, nil)
  b.M.onReset() h.eq(e.applyDeformGroupDamage, blow, 'set back in the middle of it')
  powertrain = nil
end

-- A shape written down before the wear was left out of it has the wear and the blows of every time in its engine: forgiven, once. One written down since is as it says.
function T.an_old_shapes_engine_is_forgiven()
  local a = car()
  a.M.save('s.json', 'tq')
  h.eq(stubs.files['s.json'].plain, true)
  local e
  powertrain = { getDevice = function() return e end, getDevices = function() return {} end }
  for _, plain in ipairs({ true, false }) do
    stubs.files['s.json'].plain = plain or nil
    e = { damageFrictionCoef = 1.75, damageDynamicFrictionCoef = 2, damageIdleAVReadErrorRangeCoef = 22, fastIgnitionErrorChance = 0.2 }
    local b, pan = car(), 0.35
    bfishFluids = { forgive = function() pan = 0 end }
    b.M.restore('s.json', 'tq', { here = true }) b.M.restore('s.json', 'tq', { here = true })
    bfishFluids = nil
    h.eq(pan, plain and 0.35 or 0, 'its oil pan too') h.eq(e.damageFrictionCoef, plain and 1.75 or 1) h.eq(e.fastIgnitionErrorChance, plain and 0.2 or 0)
  end
  powertrain = nil
end

return T
