-- core.lua's camp gear end to end against the stubs, with stand-in physical items (each a box of 8 nodes that stays
-- where it's put): a bank stick bought and stood up, the rod set in it, the bell at a bite, the rod taken out to
-- strike, walking off and driving off; a lantern lit and its light; digging for worms on the bank; a minnow trap
-- filling in the water, pulled out and emptied; everything back in the bag when the level ends.
local stubs = require('stubs')
local h = require('helpers')

-- a lake from y = 10 to 50 in front of the player (its surface at z 0, 3 m deep); dry land before it, 0.2 m up
stubs.waterBlock('pond', vec3(0, 30, 0), vec3(40, 40, 20))
stubs.groundAt = function(_, y) return (y >= 10 and y <= 50) and -3 or 0.2 end

-- (items.frame divides vectors; the stubs' vec3 doesn't yet)
getmetatable(vec3()).__div = getmetatable(vec3()).__div or function(a, b) return vec3(a.x / b, a.y / b, a.z / b) end

-- game time for the items (os.clockhp): advanced by the frames, not the CPU
local now = 100
os.clockhp = function() return now end

-- the stand-in vehicles: spawned items, sized by their part
local SIZES = { bfish_fire = vec3(0.6, 0.6, 0.355), bfish_chair = vec3(0.64, 0.67, 0.9), bfish_tentup = vec3(1.78, 2.9, 1.33),
  bfish_rest = vec3(0.1, 0.06, 0.9), bfish_lantern = vec3(0.16, 0.16, 0.32),
  bfish_trap = vec3(0.24, 0.42, 0.24) }
local vehicles, nextVid = {}, 5000
local function vlist()
  local l = {}
  for _, o in pairs(vehicles) do l[#l + 1] = o end
  table.sort(l, function(a, b) return a.id < b.id end)
  return l
end
local function makeVehicle(model, part, pos)
  nextVid = nextVid + 1
  local o = { id = nextVid, model = model, part = part, pos = vec3(pos), vel = vec3(0, 0, 0), cmds = {},
    size = SIZES[part] or vec3(0.2, 0.2, 0.2) }
  function o:getId() return self.id end
  function o:getPosition() return vec3(self.pos) end
  function o:getVelocity() return vec3(self.vel) end
  function o:getJBeamFilename() return self.model end
  function o:getNodeCount() return 8 end
  function o:getNodePosition(i)                        -- (c<x><y><z> by name: i = 4x + 2y + z; about its centre)
    local x, y, z = math.floor(i / 4) % 2, math.floor(i / 2) % 2, i % 2
    return vec3((x - 0.5) * self.size.x, (y - 0.5) * self.size.y, (z - 0.5) * self.size.z)
  end
  function o:queueLuaCommand(s)
    self.cmds[#self.cmds + 1] = s
    local x, y, z = s:match('%.hold%(([-%d.]+),([-%d.]+),([-%d.]+)')
    if x then self.pos = vec3(tonumber(x), tonumber(y), tonumber(z)) end   -- (carried: in the hands at once)
  end
  function o:getRefNodeId() return 0 end
  function o:setClusterPosRelRot(_, x, y, z) self.pos = vec3(x, y, z) end
  function o:applyClusterVelocityScaleAdd() end
  function o:delete() vehicles[self.id] = nil end
  return o
end
be.getObjectByID = function(_, id) return vehicles[id] end
be.getObjectCount = function() return #vlist() end
be.getObject = function(_, i) return vlist()[i + 1] end
be.enterVehicle = function() end
core_vehicles = {
  spawnNewVehicle = function(model, opts)
    local o = makeVehicle(model, opts.config.parts.bfish_item_body, opts.pos)
    vehicles[o.id] = o
    return o
  end,
}
-- where the view meets the ground (the game's static ray)
function castRayStatic(pos, dir, maxDist)
  for k = 1, 300 do
    local t = maxDist * k / 300
    local q = pos + dir * t
    if q.z <= stubs.groundAt(q.x, q.y) then return t end
  end
  return maxDist
end
-- the lights and models get positions (setPosition) in the stubs too
local stubCreate = createObject
function createObject(class)
  local o = stubCreate(class)
  function o:setPosition(p) self.pos = vec3(p) end
  function o:postApply() self.applied = (self.applied or 0) + 1 end
  return o
end

local core = require('beamngFishing/core')
local camp = require('beamngFishing/camp')
local forage = require('beamngFishing/forage')
local lanterns = require('beamngFishing/lanterns')
core.onExtensionLoaded()
local T = {}

local function frame(dt)
  now = now + dt
  core.onUpdate(dt, stubs.paused and 0 or dt)
  core.onPreRender(dt)
end

local function run(seconds, each)
  local dt = 1 / 30
  for _ = 1, math.floor(seconds / dt + 0.5) do
    if each and each() then return true end
    frame(dt)
  end
  return false
end

local fwd = vec3(0, 1, 0)
core_camera.getForward = function() return vec3(fwd) end
-- the eyes on a point (the camera's position: the player's, 1.6 m up)
local function look(at)
  fwd = (at - core_camera.getPosition()):normalized()
  run(0.15)
end

local function st() return (core.state()) end
local function prof() return select(3, core.state()) end
local function phase() return st().phase end
local function I() return core._items end
local function itemOf(kind)
  for id, it in pairs(I().all()) do if it.kind == kind then return id, it end end
end
local function hud() return stubs.ui.BeamNGFishingHud end
local function played(file)
  for _, s in ipairs(stubs.sounds) do if s:find(file, 1, true) then return true end end
  return false
end
local function noDrawErrors()
  h.eq(st().drawErrors, nil, 'draw errors')
  h.eq(stubs.degenerate, 0, 'degenerate frames')
end

local function castWith(holdS)
  core.actionDown()
  run(holdS)
  core.actionUp()
  run(2.5, function() return phase() ~= 'flying' end)
end

function T.a_buyABankStickOnFoot()
  stubs.player.pos = vec3(0, 8, 0)
  prof().money = 200
  core.uiBuy('camp', 'rest')
  local id, it = itemOf('rest')
  assert(id, 'set down at your feet')
  h.eq(it.data.kind, 'camp', 'its record')
  h.eq(camp.lying(prof(), 'rest'), 1, 'lying in the world')
  h.eq(prof().money, 200 - camp.gear('rest').price, 'paid')
  vehicles[id].pos = vec3(0.3, 9.3, 0.65)              -- (on the bank, a step ahead and to the right)
  run(0.5)
  h.eq(it.standing, true, 'stood up where it landed')
  local stood = false
  for _, c in ipairs(vehicles[id].cmds) do if c:find('stand(', 1, true) then stood = true end end
  h.eq(stood, true, 'the controller told to stand it')
end

function T.b_theRodInItsRest()
  local id = itemOf('rest')
  core.toggleRod()
  look(vec3(0, 20, 0))
  castWith(0.6)
  h.eq(phase(), 'waiting', 'the line out')
  look(vec3(0.3, 9.3, 1.05))
  h.eq(st().lookItem, id, 'looking at the stick')
  h.eq(hud().itemKeys[1].text, 'Place rod', 'the prompt') h.eq(#hud().itemKeys, 1, 'the left button is the reel\'s')
  core.grabDown()                                       -- (the left button: the reel, not the stick)
  h.eq(st().reeling, true, 'reels') h.eq(I().carried(), nil)
  look(vec3(0, 20, 0)) look(vec3(0.3, 9.3, 1.05))
  core.grabUp()
  h.eq(st().reeling, false) h.eq(phase(), 'waiting')
  core.take()                                           -- E
  assert(st().rest and st().rest.id == id, 'in the rest')
  h.eq(stubs.maps.BeamNGFishingRod, nil, 'the hands free: the mouse button the game\'s again')
  h.eq(stubs.blocked.beamngFishingBlocked, false, 'the node grabber back')
  assert(st().nibbles >= camp.REST_NIBBLES, 'a ting of the bell before a bite')
  run(0.3)
  noDrawErrors()
  h.eq(stubs.visible('rod_starter_base'), 1, 'the rod drawn')
  h.eq(stubs.visible('bell'), 1, 'the bell on its tip')
  local base
  for _, o in pairs(stubs.objects) do
    if (o.fields.shapeName or ''):find('rod_starter_base', 1, true) and not o.hidden then base = o.pos end
  end
  assert(base and (base - vec3(0.3, 9.3, 1.1 - camp.FORK_DROP)):length() < 0.01, 'in the stick\'s fork')
  h.eq(hud().rest ~= nil, true, 'the HUD hears of it')
  core.actionDown()                                     -- (the left mouse elsewhere: nothing to cast with)
  h.eq(phase(), 'waiting', 'still out')
  core.slot(1)
  h.eq(phase(), 'waiting', 'the rod is not in hand to put away')
end

function T.c_theBellAndTheStrike()
  local id = itemOf('rest')
  st().wait, st().nibbles = 0, 1
  local n0 = #stubs.sounds
  run(0.2)
  h.eq(phase(), 'nibble', 'a nibble')
  h.eq(played('bell.wav'), true, 'the bell tinged')
  run(5, function() return phase() == 'bite' end)
  h.eq(phase(), 'bite', 'a bite')
  local rings = 0
  for i = n0 + 1, #stubs.sounds do if stubs.sounds[i]:find('bell.wav', 1, true) then rings = rings + 1 end end
  run(1.8)
  h.eq(phase(), 'bite', 'still on after the hand-held window: time to get there')
  local after = 0
  for i = n0 + 1, #stubs.sounds do if stubs.sounds[i]:find('bell.wav', 1, true) then after = after + 1 end end
  assert(after > rings + 3, 'the bell rings on')
  h.eq(hud().rest.bell, 'ringing', 'the HUD hears the bell')
  h.eq(hud().itemKeys[1].text, 'Strike!', 'the prompt on the stick')
  h.eq(st().lookItem, id, 'still looking at it')
  core.grabDown()                                       -- the left mouse on the stick: the rod out, struck
  h.eq(phase(), 'hooked', 'struck')
  h.eq(st().rest, nil, 'out of the rest')
  h.eq(st().reeling, true, 'reeling with the button down')
  h.eq(stubs.maps.BeamNGFishingRod, true, 'in hand again')
  run(0.1)
  h.eq(stubs.maps.BeamNGFishingGrab, true, 'the press that struck still heard where it went down')
  core.grabUp()
  h.eq(st().reeling, false, 'let go: not reeling')
  run(0.1)
  h.eq(stubs.maps.BeamNGFishingGrab, nil, 'the left mouse reels now, the stick looked at or not')
  core.toggleRod()                                      -- (let it go)
  h.eq(phase(), 'off', 'rod away')
end

function T.d_walkingOffLeavesTheRodInItsRest()
  local id = itemOf('rest')
  core.toggleRod()
  look(vec3(0, 20, 0))
  castWith(0.6)
  look(vec3(0.3, 9.3, 1.05))
  core.take()
  st().wait = 60
  stubs.player.pos = vec3(0, 8 - camp.REST_LEASH_M - 2, 0)
  run(0.2)
  h.eq(phase(), 'ready', 'the line in')
  h.eq(st().rest and st().rest.id, id, 'the rod still in its rest')
  h.eq(stubs.visible('rod_starter_base'), 1, 'and drawn there')
  core.toggleRod()
  h.eq(st().banner:find('on the bank stick') ~= nil, true, 'H: where it is')
  stubs.player.pos = vec3(0, 8, 0)
  look(vec3(0.3, 9.3, 1.05))
  h.eq(hud().itemKeys[1].text, 'Take rod', 'the prompt')
  core.take()
  h.eq(st().rest, nil, 'in hand')
  h.eq(phase(), 'ready', 'ready to cast')
end

function T.e_drivingOffLeavesItToo()
  look(vec3(0, 20, 0))
  castWith(0.6)
  look(vec3(0.3, 9.3, 1.05))
  core.take()
  st().wait = 60
  stubs.player.jbeam = 'pickup'
  run(0.7)
  h.eq(phase(), 'ready', 'the line in')
  assert(st().rest, 'the rod left in its rest')
  h.eq(hud().walking, false, 'the HUD hides in the car')
  h.eq(stubs.visible('rod_starter_base'), 1, 'still drawn in its rest')
  stubs.player.jbeam = 'unicycle'
  run(0.2)
  core.take()
  h.eq(st().rest, nil, 'taken back')
end

function T.f_knockedOverTheRodGoesBack()
  local id, it = itemOf('rest')
  look(vec3(0.3, 9.3, 1.05))
  core.take()
  assert(st().rest, 'in the rest')
  vehicles[id].vel = vec3(6, 0, 0)                     -- (a car hits it)
  run(0.5)
  vehicles[id].vel = vec3(0, 0, 0)
  h.eq(it.standing, nil, 'laid over')
  h.eq(st().rest, nil, 'the rod out of it')
  h.eq(phase(), 'off', 'back in the bag')
  run(1)
  h.eq(it.standing, nil, 'it does not stand itself up again')
  core.grabDown()                                       -- (picked up, set down again: it stands)
  h.eq(I().carried(), id, 'carried')
  core.grabUp()
  h.eq(I().carried(), id, 'the button up: still in your hands') h.eq(it.standing, nil)
  run(0.5)
  core.grabDown() core.grabUp()
  h.eq(I().carried(), nil, 'the next click puts it down')
  vehicles[id].pos = vec3(0.3, 9.3, 0.65)
  run(0.5)
  h.eq(it.standing, true, 'stands again')
end

function T.g_theLantern()
  stubs.player.pos = vec3(0, 8, 0)
  core.uiBuy('camp', 'lantern')
  local id, it = itemOf('lantern')
  assert(id, 'at your feet')
  vehicles[id].pos = vec3(-0.4, 9.0, 0.36)
  look(vec3(-0.4, 9.0, 0.4))
  h.eq(st().lookItem, id, 'looking at it')
  h.eq(hud().itemKeys[2].text, 'Light', 'the prompt')
  core.take()
  h.eq(it.data.lit, true, 'lit')
  run(0.2)
  noDrawErrors()
  local light
  for _, o in pairs(stubs.objects) do if o.class == 'PointLight' then light = o end end
  assert(light, 'a light in the scene')
  h.eq(light.radius, camp.LANTERN_RADIUS_M, 'its reach')
  assert(light.intensity <= camp.LANTERN_LM and light.intensity > camp.LANTERN_LM * 0.9, 'its lumens, flickering')
  assert(light.pos and (light.pos - vec3(-0.4, 9.0, 0.36 + lanterns.FLAME_UP)):length() < 1e-6, 'at its flame')
  h.eq(stubs.visible('lantern_glow'), 1, 'its globe glows')
  vehicles[id].pos = vec3(2, 9, 0.36)                  -- (moved: the light goes with it)
  run(0.1)
  assert((light.pos - vec3(2, 9, 0.36 + lanterns.FLAME_UP)):length() < 1e-6, 'the light followed')
  h.near(lanterns.at(vec3(2, 9, 0.5)), 1, 1e-9, 'light by it')
  h.eq(lanterns.at(vec3(30, 30, 0)), 0, 'dark far away')
  vehicles[id].pos = vec3(-0.4, 9.0, 0.36)
  look(vec3(-0.4, 9.0, 0.4))
  h.eq(hud().itemKeys[2].text, 'Put out', 'the prompt')
  core.take()
  run(0.1)
  h.eq(it.data.lit, nil, 'out')
  h.eq(stubs.objects[light.id], nil, 'the light gone')
  h.eq(stubs.visible('lantern_glow'), 0, 'no glow')
end

function T.h_digForWorms()
  stubs.player.pos = vec3(3, 8.6, 0)                   -- (away from the stick and the lantern)
  local worms = prof().baits.worm or 0
  look(vec3(3, 9.6, 0.2))
  local dig, ground = core._dig()
  assert(ground and ground.ok, 'a bank to dig')
  h.eq(stubs.maps.BeamNGFishingDig, true, 'the left mouse digs here')
  h.eq(hud().target.name, 'Soft bank', 'the card at the crosshair')
  h.eq(hud().itemKeys[1].text, 'Hold: dig for worms', 'the prompt')
  core.digDown()
  run(1)
  assert(hud().dig and hud().dig > 0.2 and hud().dig < 0.5, 'digging: ' .. tostring(hud().dig))
  h.eq(played('dig.wav'), true, 'the sound of it')
  run(forage.DIG_S)
  local got = (prof().baits.worm or 0) - worms
  assert(got >= forage.DIG_WORMS[1] and got <= forage.DIG_WORMS[2], 'a few worms: ' .. got)
  dig, ground = core._dig()
  h.eq(dig.active, false, 'done')
  h.eq(ground and ground.ok, false, 'dug out')
  h.eq(stubs.maps.BeamNGFishingDig, nil, 'nothing more to dig there')
  core.digDown()
  run(0.5)
  h.eq(core._dig().active, false, 'no digging a dug-out spot')
  look(vec3(3 + forage.DIG_SPOT_M + 1, 9.6, 0.2))       -- (a few metres along: worms again)
  stubs.player.pos = vec3(3 + forage.DIG_SPOT_M + 1, 8.6, 0)
  look(vec3(3 + forage.DIG_SPOT_M + 1, 9.6, 0.2))
  h.eq(select(2, core._dig()).ok, true, 'a fresh spot')
  core.digDown()
  run(1)
  core.digUp()                                          -- (let go early)
  h.eq(core._dig().active, false, 'stopped')
  stubs.player.pos = vec3(3, 2, 0)                      -- (back from the water)
  look(vec3(3, 3, 0.2))
  h.eq(select(2, core._dig()), nil, 'no bank this far from the water')
  h.eq(stubs.maps.BeamNGFishingDig, nil, 'the left mouse the game\'s')
end

function T.h2_sticksUnderTheTrees()
  local forage = require('beamngFishing/forage')
  forage.STICKS_SHARE = 1                               -- (this pine has dropped some)
  local function tree(x, y, tall)
    return { x = x, y = y, getPosition = function() return vec3(x, y, 0) end, getWorldBox = function() return { minExtents = vec3(x, y, 0), maxExtents = vec3(x, y, tall) } end }
  end
  local trees = { tree(3, -4, 9), tree(30, -4, 0.4) }  -- (a pine, and grass far off)
  local forest = { getData = function() return { getItemsCircle = function(_, pos, m)
    local out = {}
    for _, t in ipairs(trees) do
      if (vec3(t.x, t.y, 0) - vec3(pos.x, pos.y, 0)):length() < m then out[#out + 1] = t end
    end
    return out
  end } end }
  local findObject = scenetree.findObject
  scenetree.findClassObjects = function(c) return c == 'Forest' and { 'woods' } or {} end
  scenetree.findObject = function(n) if n == 'woods' then return forest end return findObject(n) end
  run(6)                                                -- (the forests looked for again)
  stubs.player.pos = vec3(30, -6, 0)
  look(vec3(30, -5, 0.2))
  h.eq(select(2, core._dig()), nil, 'no sticks in the grass')
  stubs.player.pos = vec3(3, -3, 0)
  look(vec3(3, -2, 0.2))
  h.eq(select(2, core._dig()), nil, 'nor two steps from the pine')
  stubs.player.pos = vec3(3, -5.6, 0)
  look(vec3(3, -4.6, 0.2))
  local dig, ground = core._dig()
  assert(ground and ground.ok and ground.kind == 'sticks', 'sticks under the pine')
  h.eq(hud().itemKeys[1].text, 'Hold: gather sticks', 'the prompt')
  local worms, before = prof().baits.worm or 0, select(2, itemOf('wood'))
  h.eq(before, nil, 'no wood lying about')
  core.digDown()
  run(forage.STICKS_S + 0.3)
  h.eq(core._dig().active, false, 'done')
  local id, it = itemOf('wood')
  assert(id and it, 'a bundle on the ground')
  h.eq(it.data.id, 'wood', 'firewood, as the shop\'s')
  h.eq(prof().baits.worm or 0, worms, 'no worms with it')
  core._items.remove(id)
  look(vec3(3, -4.6, 0.2))
  ground = select(2, core._dig())
  h.eq(ground and ground.ok, false, 'cleared for now')
  scenetree.findClassObjects, scenetree.findObject = nil, findObject
end

function T.i_minnowTrap()
  local saved = forage.TRAP_MEAN_S
  forage.TRAP_MEAN_S = 2                               -- (quick, for the test)
  stubs.player.pos = vec3(-3, 8.5, 0)
  core.uiBuy('camp', 'trap')
  local id, it = itemOf('trap')
  assert(id, 'bought')
  vehicles[id].pos = vec3(-3, 12, -1.2)                -- (thrown in: on the bottom, 2 m out)
  run(1.2)
  h.eq(it.wet ~= nil, true, 'in the water')
  h.eq(stubs.visible('bobber'), 1, 'its float over it')
  run(forage.TRAP_SETTLE_S + 12)
  local n = tonumber(it.data.minnows) or 0
  assert(n > 0, 'minnows came in')
  look(vec3(-3, 12, 0))                                 -- (at its float)
  h.eq(st().lookItem, id, 'looked at on its cord, out of arm\'s reach')
  h.eq(hud().itemKeys[1].text, 'Pull in', 'the prompt')
  core.take()
  h.eq(st().banner:find('Pull it out') ~= nil, true, 'not from the water')
  core.grabDown()                                       -- pulled in on its cord
  h.eq(I().carried(), id, 'in your hands')
  run(1.2)
  h.eq(it.wet, nil, 'out of the water')
  n = tonumber(it.data.minnows) or 0
  local before = prof().baits.minnow or 0
  core.take()                                           -- E: the minnows out
  h.eq((prof().baits.minnow or 0) - before, n, 'into the bag')
  h.eq(it.data.minnows, 0, 'the trap empty')
  core.take()                                           -- (E again: nothing more to do with it, and it stays in your hands)
  assert(itemOf('trap'), 'E puts nothing away')
  core.putAway()                                        -- Z: the trap into the bag
  h.eq(itemOf('trap'), nil, 'gone from the world')
  h.eq(camp.count(prof(), 'trap'), 1, 'in the bag')
  core.cycleBait(1)
  local seen = {}
  for _ = 1, 8 do
    seen[prof().bait] = true
    core.cycleBait(1)
  end
  h.eq(seen.minnow, true, 'live minnows on the hook among the baits')
  forage.TRAP_MEAN_S = saved
  core.grabUp() core.grabDown() core.grabUp()
end

-- the camp: buy it, set the bowl down, feed it, light it, cook on it
local hearth = require('beamngFishing/hearth')
local function key(k) core.requestHud() for _, e in ipairs(hud().itemKeys or {}) do if e.key == k then return e.text end end end
local bowl

function T.i1_theFire()
  stubs.player.pos = vec3(0, 4, 0)
  local p = prof()
  p.money = 1000
  core.uiBuy('camp', 'fire')
  local id, it = itemOf('fire')
  assert(id, 'the bowl at your feet')
  bowl = id
  vehicles[id].pos = vec3(0, 5.4, 0.38)
  look(vec3(0, 5.4, 0.38))
  h.eq(st().lookItem, id, 'looked at')
  h.eq(key('E'), 'Put away', 'no wood, nothing to light')
  p.camp.wood = 2
  h.eq(key('E'), 'Add wood (2)')
  core.take()
  h.eq(p.camp.wood, 1, 'a bundle out of the bag')
  h.eq(key('E'), 'Light')
  core.take()
  h.eq(it.data.lit, true, 'burning')
  h.eq(key('LMB'), nil, 'no lifting it now')
  core.grabDown()
  h.eq(I().carried(), nil, 'too hot to carry')
  run(hearth.FULL_S)
  h.eq(hearth.hot(it.data), true)
  assert(stubs.visible('fire_logs') == 1 and stubs.visible('fire_embers') == 1, 'logs and embers in it')
  assert(p.comfort.warm, 'warm beside it')
  core.requestHud()
  h.eq(hud().comfort[1].id, 'warm', 'the HUD says so')
  noDrawErrors()
end

function T.i2_aFishOnTheGrate()
  local p, it = prof(), I().get(bowl)
  local fish = I().spawn('fish', { id = 'perch', name = 'Perch', kg = 0.5, len = 0.33, value = 5, tier = 'common', alive = 0,
    fresh = 1, time = 0 }, vec3(0.2, 5.0, 0.6), vec3(1, 0, 0))
  look(I().frame(fish).centre)
  core.grabDown()
  h.eq(I().carried(), fish, 'in your hands')
  look(vec3(0, 5.4, 0.38))
  h.eq(st().lookItem, bowl)
  h.eq(key('LMB'), 'Put on the grate')
  core.grabUp() h.eq(I().carried(), fish)
  run(0.3) core.grabDown() core.grabUp()
  assert(it.data.grill, 'on the grate')
  h.eq(itemOf('fish'), nil, 'out of your hands')
  h.eq(key('E'), 'Turn over')
  local all = hearth.cookTime(0.5)
  run(all * 0.5)
  core.take()
  assert(it.data.grill.turned > 0.4 and it.data.grill.turned < 0.6, 'turned halfway')
  h.eq(key('E'), nil, 'only wait')
  run(all * 0.5)
  h.eq(key('E'), 'Eat')
  core.take()
  h.eq(it.data.grill, nil, 'eaten')
  assert(p.comfort.fed and p.comfort.fed > 600, 'it keeps you going')
  h.eq(core.campsite.helps().line, hearth.FED_LINE)
  noDrawErrors()
end

function T.i2b_theFireDiesUnderAFish()
  local p, it = prof(), I().get(bowl)
  local wood = p.camp.wood
  it.data.grill = { c = { id = 'perch', name = 'Perch', kg = 0.5, len = 0.33, value = 5, tier = 'common' }, t = 25, turned = 0.5 }
  it.data.fuel = 0.5
  run(1)
  h.eq(it.data.lit, nil, 'out')
  look(vec3(0, 5.4, 0.38))
  p.camp.wood = 0
  h.eq(key('E'), nil, 'no wood, nothing to do')
  core.take()
  assert(st().banner:find('add wood', 1, true), 'and it says why: ' .. tostring(st().banner))
  assert(it.data.grill, 'the fish still there')
  p.camp.wood = 1
  h.eq(key('E'), 'Add wood (1)')
  core.take()
  h.eq(key('E'), 'Light')
  core.take()
  h.eq(it.data.lit, true, 'burning again')
  run(60)
  h.eq(key('E'), 'Eat', 'and it gets done')
  it.data.grill = nil
  p.camp.wood = wood
end

-- (a thing taken out by its number is let go by a press and a release: the press does nothing to what you look at)
function T.i2c_aPressWithSomethingInHand()
  local it = I().get(bowl)
  hearth.putOut(it.data)
  it.data.fuel = nil
  prof().camp.wood = prof().camp.wood + 1
  core.uiSetDownCamp('wood')
  local id = itemOf('wood')
  I().pickUp(id)
  h.eq(I().carried(), id, 'wood in your hands')
  look(vec3(0, 5.4, 0.38))
  h.eq(st().lookItem, bowl)
  core.grabDown()
  h.eq(I().carried(), nil, 'the wood put in, the bowl not taken')
  core.grabUp()
  h.near(it.data.fuel, hearth.LOG_S, 1, 'into the bowl')
  h.eq(itemOf('wood'), nil)
  hearth.light(it.data)
end

function T.i3_itBurnsDownAndGoesIntoTheBag()
  local p, it = prof(), I().get(bowl)
  local wood = p.camp.wood
  it.data.fuel = 1
  run(2)
  h.eq(it.data.lit, nil, 'burnt down')
  h.eq(p.camp.wood, wood, 'the rest still in the bag')
  p.camp.wood = 0
  look(vec3(0, 5.4, 0.38))
  core.take()
  h.eq(itemOf('fire'), nil, 'packed') h.eq(camp.count(p, 'fire'), 1)
end

function T.i4_sittingDown()
  local p = prof()
  p.camp.chair = 1
  core.uiSetDownCamp('chair')
  local id = itemOf('chair')
  vehicles[id].pos = vec3(0, 5.2, 0.65)
  look(vec3(0, 5.2, 0.5))
  h.eq(key('E'), 'Sit down')
  core.take()
  h.eq(core.campsite.seated(), true, 'sitting')
  h.eq(itemOf('chair'), nil, 'no loose chair to sit inside of')
  run(1)
  h.eq(stubs.visible('stow_chair'), 1, 'but there it is, under you')
  h.eq(stubs.maps.BeamNGFishingSeat, true, 'a step stands you up')
  h.eq(core.campsite.helps().wait, hearth.SEAT_WAIT, 'the fish come nearer')
  core.stand()
  h.eq(core.campsite.seated(), false)
  assert(itemOf('chair'), 'the chair behind you')
  run(0.2)
  h.eq(stubs.maps.BeamNGFishingSeat, nil)
  noDrawErrors()
end

function T.i4b_whichChair()
  local p = prof()
  p.camp.chair = p.camp.chair + 1
  core.uiSetDownCamp('chair')
  local ids = {}
  for id, it in pairs(I().all()) do if it.kind == 'chair' then ids[#ids + 1] = id end end
  h.eq(#ids, 2, 'two of them')
  vehicles[ids[1]].pos, vehicles[ids[2]].pos = vec3(0, 5.2, 0.65), vec3(1.2, 5.2, 0.65)
  look(vec3(0, 5.2, 0.5))
  core.take()
  h.eq(core.campsite.seated(), true)
  st().lookItem = itemOf('chair')
  core.take()                                          -- (from the one into the other)
  h.eq(core.campsite.seated(), true, 'sitting in the other')
  assert(itemOf('chair'), 'the first one still stands there')
  core.stand()
  ids = {}
  for id, it in pairs(I().all()) do if it.kind == 'chair' then ids[#ids + 1] = id end end
  h.eq(#ids, 2, 'none lost')
  local id = ids[1]
  look(I().frame(id).centre)
  st().lookItem = id
  I().get(id).tether = { car = 1 }                     -- (in a pickup's bed)
  h.eq(key('E'), 'Put away', 'no sitting down in a car')
  for _, i in ipairs(ids) do I().remove(i) end
end

function T.i5_theTent()
  local p = prof()
  p.camp.tent = 1
  core.uiSetDownCamp('tent')
  local id = itemOf('tent')
  vehicles[id].pos = vec3(0, 5.2, 0.35)
  look(vec3(0, 5.2, 0.35))
  fwd = vec3(0, -0.9, -0.45):normalized()
  st().lookItem = id
  core.take()
  h.eq(itemOf('tent'), nil, 'out of its bag')
  local up = itemOf('tentup')
  assert(up, 'pitched')
  look(I().frame(up).centre)
  assert(key('E'):find('Sleep until', 1, true), 'a bed: ' .. tostring(key('E')))
  core.take()
  run(4)
  assert(p.comfort.rested, 'rested')
  look(I().frame(up).centre)
  core.grabDown()
  h.eq(itemOf('tentup'), nil, 'packed up again') assert(itemOf('tent'), 'in its bag')
  noDrawErrors()
end

function T.i5b_oneSaveANight()
  local write, n = jsonWriteFile, 0
  jsonWriteFile = function(...) n = n + 1 return write and write(...) end
  prof().boxes.cooler.ice = 5
  core.passTime(9)
  jsonWriteFile = write
  h.eq(n, 1, 'saves in a night')
  prof().boxes.cooler.ice = 0
end

function T.i6_whenYouWake()
  local W = core.campsite
  local to, long = W.wake(22)
  h.eq(to, W.DAWN) h.near(long, 8, 1e-9)
  to, long = W.wake(2)
  h.eq(to, W.DAWN) h.near(long, 4, 1e-9)
  to, long = W.wake(10)
  h.eq(to, W.DUSK) h.near(long, 9.5, 1e-9, 'the day slept away')
end

function T.j_setDownFromTheBagAndBackAtLevelEnd()
  local p = prof()
  core.uiSetDownCamp('trap')
  local id = itemOf('trap')
  assert(id, 'set down at your feet')
  h.eq(camp.count(p, 'trap'), 0, 'out of the bag')
  core.uiSetDownCamp('trap')
  h.eq(stubs.ui.BeamNGFishingProfile.error, 'None in the backpack', 'only what you have')
  local view = stubs.ui.BeamNGFishingProfile
  local sold = 0
  for _, g in ipairs(camp.GEAR) do if camp.sold(g, false) then sold = sold + 1 end end   -- (trip mode's: in a trip only)
  h.eq(#view.camp, sold, 'the shop and the bag list the camp gear')
  core.onClientEndMission()
  h.eq(camp.count(p, 'trap'), 1, 'the trap back in the bag')
  h.eq(camp.count(p, 'rest'), 1, 'the stick too')
  h.eq(camp.count(p, 'lantern'), 1, 'and the lantern')
  h.eq(#p.dropped, 0, 'nothing lying about')
  h.eq(phase(), 'off', 'the rod in the bag')
end

return T
