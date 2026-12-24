-- The trip's own Lua inside a car, against stand-ins: bfishTyre.lua (air out slowly, back from a can, which tyre is looked at) and bfishHabit.lua (each habit at its moment, and over again).
require('stubs')
local h = require('helpers')
local DIR = ROOT .. '/mod/beamng_fishing/lua/vehicle/extensions/'
local T = {}

local sent, now = {}, {}
local function car()
  sent, now = {}, { horn = false, lights = 0, warn = false, right = false, vel = vec3(0, 0, 0), pa = { 300000, 300000, 300000, 300000 }, frictions = 0, beams = 0 }
  local nodes = {}
  local function n(x, y, z) nodes[#nodes + 1] = vec3(x, y, z) return #nodes end
  v = { data = { wheels = {}, pressureGroups = {}, nodes = { [100] = { frictionCoef = 1.1, slidingFrictionCoef = 0.9 } }, beams = { [200] = { beamSpring = 5000, beamDamp = 30 } } } }
  wheels = { wheels = {} }
  for i, e in ipairs({ { 'FL', -0.7, 1.3 }, { 'FR', 0.7, 1.3 }, { 'RL', -0.7, -1.3 }, { 'RR', 0.7, -1.3 } }) do
    local side = e[2] < 0 and -1 or 1
    v.data.wheels[i - 1] = { name = e[1], pressureGroup = 'p' .. i, node1 = n(e[2], e[3], 0.3), node2 = n(e[2] + 0.2 * side, e[3], 0.3), treadNodes = { 100 }, treadBeams = { 200 }, sideBeams = { 200 } }
    v.data.pressureGroups['p' .. i] = i
    wheels.wheels[i - 1] = { name = e[1], radius = 0.29 }
  end
  obj = { getId = function() return 5 end, getPosition = function() return vec3(10, 0, 0) end, getNodePosition = function(_, c) return nodes[c] end,
    getGroupPressure = function(_, g) return now.pa[g] end, setGroupPressure = function(_, g, p) now.pa[g] = p end, beamIsBroken = function() return false end,
    setNodeFrictionSlidingCoefs = function() now.frictions = now.frictions + 1 end, setBeamSpringDamp = function(_, _, s) now.beams, now.spring = now.beams + 1, s end,
    getVelocity = function() return now.vel end, getDirectionVector = function() return vec3(0, 1, 0) end, queueGameEngineLua = function(_, s) sent[#sent + 1] = s end }
  electrics = { values = {}, horn = function(on) now.horn = on end, setLightsState = function(l) now.lights = l electrics.values.lights_state = l end, set_warn_signal = function(on) now.warn = on end,
    set_right_signal = function(on) now.right = on end }
  sensors = { gz = -9.81 }
  controller = { getController = function(name) return name == 'hoodLatchCoupler' and { detachGroup = function() now.bonnet = true end } or nil end }
end
local function load_(name) return dofile(DIR .. name .. '.lua') end
local function answer()                                 -- (the last one, as the game side gets it)
  local got
  local s = sent[#sent]
  beamngFishing_core = { tripSays = function(area, id, d) got = { area, id, d } end }
  assert(loadstring(s))()
  return got and got[3], got
end

function T.airGoesAndComesBack()
  car()
  local t = load_('bfishTyre')
  t.onExtensionLoaded()
  for _ = 1, 10 do t.updateGFX(0.05) end
  local d, all = answer()
  h.eq(all[1], 'career') h.eq(all[2], 5) h.eq(d.tyre, false) h.near(d.all.FL, 1, 1e-6) h.near(d.all.RR, 1, 1e-6)
  t.leak('FL', 60)
  local last = now.pa[1]
  for i = 1, 700 do
    t.updateGFX(0.1)
    assert(now.pa[1] <= last + 1e-6, 'only down') last = now.pa[1]
    if i == 100 then t.tell() local p = answer().all.FL assert(p > 0.3 and p < 0.9, 'slowly: ' .. p) end
  end
  h.near(now.pa[1], t.FLAT_PA, 1) h.eq(now.pa[2], 300000, 'the others not') assert(now.spring < 200, 'its rubber limp')
  t.tell() h.near(answer().all.FL, 0, 1e-3)
  t.fill('FL', 2.5)
  for _ = 1, 30 do t.updateGFX(0.1) end
  t.tell() h.near(answer().all.FL, 1, 1e-3) h.eq(now.frictions, 1) h.eq(now.spring, 5000, 'and firm again')
  t.set({ RR = 0.2, RL = 1 })
  t.tell() h.near(answer().all.RR, 0.2, 1e-3) h.near(answer().all.RL, 1, 1e-3)
end

function T.theTyreLookedAt()
  car()
  local t = load_('bfishTyre')
  t.onExtensionLoaded()
  -- (its middle is at x 10 - 0.8: from its left side, a metre off, looking at it, then past it, then from behind the car)
  t.aim(8, 1.3, 0.9, 0.9, 0, -0.42, 2.4) h.eq(answer().tyre.n, 'FL') assert(answer().tyre.p > 0.99)
  t.aim(8, 0, 0.9, 0.9, 0, -0.42, 2.4) h.eq(answer().tyre, false)
  t.aim(8, -1.2, 0.9, 0.9, 0, -0.42, 2.4) h.eq(answer().tyre.n, 'RL')
  t.aim(4, 1.3, 0.9, 0.99, 0, -0.1, 2.4) h.eq(answer().tyre, false, 'too far')
end

local function habit(id)
  car()
  local b = load_('bfishHabit')
  b.set(id)
  for _ = 1, 60 do b.updateGFX(0.05) end
  h.eq(#sent, 0, id .. ': nothing for nothing')
  return b
end

function T.habits()
  local b = habit('honks')
  now.vel = vec3(0, 9, 0) electrics.values.steering_input = 0.8 b.updateGFX(0.05) h.eq(now.horn, false, 'only left')
  electrics.values.steering_input = -0.8 b.updateGFX(0.05) h.eq(now.horn, true) h.eq(answer().habit, 'honks')
  for _ = 1, 10 do b.updateGFX(0.05) end h.eq(now.horn, false, 'and over') h.eq(#sent, 1, 'not again at once')
  b = habit('winks')
  now.vel, electrics.values.brake = vec3(0, 12, 0), 0.9 b.updateGFX(0.05) h.eq(now.right, true)
  for _ = 1, 60 do b.updateGFX(0.05) end h.eq(now.right, false)
  b = habit('flashes')
  now.vel, sensors.gz, electrics.values.lights_state = vec3(0, 9, 0), -20, 1 b.updateGFX(0.05) h.eq(now.lights, 2)
  sensors.gz = -9.81 for _ = 1, 10 do b.updateGFX(0.05) end h.eq(now.lights, 1, 'as they were')
  b = habit('warns')
  now.vel = vec3(0, -2, 0) for _ = 1, 40 do b.updateGFX(0.05) end h.eq(now.warn, true)
  now.vel = vec3(0, 0, 0) for _ = 1, 80 do b.updateGFX(0.05) end h.eq(now.warn, false)
  b = habit('greets')
  electrics.values.rpm = 0 b.updateGFX(0.05) electrics.values.rpm = 900 b.updateGFX(0.05) h.eq(now.lights, 2)
  for _ = 1, 20 do b.updateGFX(0.05) end h.eq(now.lights, 0)
  b = habit('bows')
  now.vel = vec3(0, -2, 0) for _ = 1, 40 do b.updateGFX(0.05) end h.eq(now.bonnet, true)
  b.set(nil) b.updateGFX(0.05)
end

return T
