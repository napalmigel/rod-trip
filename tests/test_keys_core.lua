-- run.py: each test by itself
-- The keys on the screen and the keys in your fingers. Every kind of thing there is (camp gear, the road's, a part, fish, ice, rod, reel, bait, the containers), lying
-- there and in your hands, alone, by a car, over a cooler: each key its card names must do something, and none may do something that no card names.
-- And every press that waits for its release gets one, however it is cut off: a menu, the hotbar, a car, another window, a flat battery.
local stubs = require('stubs')
local h = require('helpers')
getmetatable(vec3()).__div = getmetatable(vec3()).__div or function(a, b) return vec3(a.x / b, a.y / b, a.z / b) end
local now, errors = 100, {}
os.clockhp = function() return now end
log = function(l, _, m) if l == 'E' then errors[#errors + 1] = m end end
serialize = function() return '{}' end
function deepcopy(t)
  if type(t) ~= 'table' then return t end
  local o = {}
  for k, v in pairs(t) do o[k] = deepcopy(v) end
  return setmetatable(o, getmetatable(t))
end
castRayStatic = function(_, _, most) return most end   -- (an open plain)

local vehicles, nextVid = {}, 5000
local function vlist()
  local l = {}
  for _, o in pairs(vehicles) do l[#l + 1] = o end
  table.sort(l, function(a, b) return a.id < b.id end)
  return l
end
local function makeVehicle(model, pos, size)
  nextVid = nextVid + 1
  local o = { id = nextVid, model = model, pos = vec3(pos), cmds = {} }
  function o:getId() return self.id end
  o.getID = o.getId
  function o:getPosition() return vec3(self.pos) end
  function o:getVelocity() return vec3(0, 0, 0) end
  function o:getDirectionVector() return vec3(0, 1, 0) end
  function o:getDirectionVectorUp() return vec3(0, 0, 1) end
  function o:getJBeamFilename() return self.model end
  function o:getActive() return true end
  function o:getNodeCount() return 8 end
  function o:getNodePosition(i) return vec3((math.floor(i / 4) % 2 - 0.5) * size.x, (math.floor(i / 2) % 2 - 0.5) * size.y, (i % 2 - 0.5) * size.z) end
  function o:queueLuaCommand(s)
    self.cmds[#self.cmds + 1] = s
    local x, y, z = s:match('%.hold%(([-%d.]+),([-%d.]+),([-%d.]+)')
    if x then self.pos = vec3(tonumber(x), tonumber(y), tonumber(z)) end
  end
  function o:getRefNodeId() return 0 end
  function o:setClusterPosRelRot(_, x, y, z) self.pos = vec3(x, y, z) end
  function o:applyClusterVelocityScaleAdd() end
  function o:setMeshAlpha() end
  function o:delete() vehicles[self.id] = nil end
  function o:getSpawnWorldOOBB()
    local me = self
    return { getCenter = function() return vec3(me.pos) end, getHalfExtents = function() return size * 0.5 end,
      getAxis = function(_, i) return vec3(i == 0 and 1 or 0, i == 1 and 1 or 0, i == 2 and 1 or 0) end }
  end
  vehicles[o.id] = o
  return o
end
be.getObjectByID = function(_, id) return vehicles[id] end
be.getObjectCount = function() return #vlist() end
be.getObject = function(_, i) return vlist()[i + 1] end
getPlayerVehicle(0).getId = function() return 1 end
core_vehicles = { spawnNewVehicle = function(model, o) return makeVehicle(model, o.pos, vec3(0.3, 0.3, 0.3)) end,
  getVehicleDetails = function() return { model = { Brand = 'Burnside', Name = 'Special' } } end }
core_vehicle_manager = { getVehicleData = function() return { vdata = { nodes = {}, beams = {}, triangles = {}, wheels = {} } } end }
gameplay_walk = { setWalkingMode = function() end }
Engine.focused = true
Engine.isProgramFocused = function() return Engine.focused end

local mode = require('beamngFishing/trip/mode')
mode.AREAS = { 'workshop', 'fluids', 'robot' }
local core = require('beamngFishing/core')
beamngFishing_core = core
core.onExtensionLoaded()
local sfx = require('beamngFishing/sfx')
local profile, camp, gear, units = require('beamngFishing/profile'), require('beamngFishing/camp'), require('beamngFishing/gear'), require('beamngFishing/trip/units')
local failed = false                                    -- (the sound of 'no')
local play = sfx.play
sfx.play = function(name, ...) if name == 'fail' then failed = true end return play(name, ...) end

local T = {}
local fwd = vec3(0, 1, 0)
core_camera.getForward = function() return vec3(fwd) end
local I = core._items
local function P() return select(3, core.state()) end
local function st() return (core.state()) end
local function run(seconds)
  for _ = 1, math.max(1, math.floor(seconds * 30 + 0.5)) do
    now = now + 1 / 30
    core.onUpdate(1 / 30, 1 / 30)
    core.onPreRender(1 / 30)
  end
end
local function lookAt(p) fwd = (vec3(p) - core_camera.getPosition()):normalized() run(0.25) end
local function hud() return core._hud() end

-- Everything there is to see of the world, as text: what a key changed is what differs.
local PASSES = { fuel = true, since = true }            -- (what changes by itself)
local function text(v, deep, seen)
  if type(v) == 'number' then return string.format('%.2f', v) end
  if type(v) ~= 'table' then return type(v) == 'function' and 'fn' or tostring(v) end
  if deep > 7 or seen[v] then return '~' end
  seen[v] = true
  local l = {}
  for k, e in pairs(v) do if not PASSES[k] then l[#l + 1] = tostring(k) .. '=' .. text(e, deep + 1, seen) end end
  table.sort(l)
  seen[v] = nil
  return '{' .. table.concat(l, ',') .. '}'
end
local function world()
  local out, all = {}, {}
  for id, it in pairs(I.all()) do all[#all + 1] = { id = id, kind = it.kind, data = it.data, plant = it.plant, thrown = it.thrownAt ~= nil } end
  table.sort(all, function(a, b) return a.id < b.id end)
  out.items, out.carried, out.phase = all, I.carried(), st().phase
  local s = hud()
  out.keys, out.tool, out.asleep = s.itemKeys, s.tool, s.asleep
  local r = mode.dev.robot.state()
  out.you = r and { r.charge, r.oil, r.rust, mode.area('robot').plugged() ~= nil }
  out.maps, out.routes = stubs.maps, #stubs.routes
  local p = P()
  out.bag = { p.camp, p.baits, p.pack, p.ice, p.rods, p.reels, p.mounted, p.dropped, p.cooler, p.hotbar, p.debender, p.cars, p.tray, p.money }
  return text(out, 0, {})
end

------------------------------------------------------------------------------------------
-- the scenes

local fish = { id = 'perch', name = 'European perch', kg = 0.4, value = 5, tier = 'common', alive = 0, fresh = 1, time = 0 }
local FISH = { rec = function() return deepcopy(fish) end }
local BOX = { rec = function() return {} end }
local KINDS = {
  fish = FISH, cooler = BOX, freezer = BOX, keepnet = BOX,
  ice = { rec = function(p) return profile.record(p, 'ice') end },
  rod = { rec = function(p) return profile.record(p, 'rod', 'starter') end },
  reel = { rec = function(p) return profile.record(p, 'reel', 'swift') end },
  pack = { rec = function(p) return profile.record(p, 'bait', 'worm', 5) end },
}
for _, g in ipairs(camp.GEAR) do KINDS[g.id] = { rec = function(p) return profile.record(p, 'camp', g.id) end } end
KINDS.tentup = { rec = function(p) local r = profile.record(p, 'camp', 'tent') r.up = true return r end, kind = 'tentup' }
KINDS.jerrycan = { rec = function(p) local r = profile.record(p, 'camp', 'jerrycan') r.of, r.l, r.kg = 'fuel', 8, 7.6 return r end }
KINDS.powerbank = { rec = function(p) local r = profile.record(p, 'camp', 'powerbank') r.charge = 0.5 return r end }
KINDS.oiler = { rec = function(p) local r = profile.record(p, 'camp', 'oiler') r.l = 0.2 return r end }
KINDS.part = { rec = function(p)
  local r = profile.record(p, 'camp', 'part')
  r.unit, r.name, r.kg, r.cond, r.half, r.at, r.from = 'hood', 'Hood', 12, 0.8, { 0.6, 0.5, 0.05 }, { x = 0, y = -1, z = 0.9 }, 'Covet'
  return r
end }
local ORDER = {}
for k in pairs(KINDS) do ORDER[#ORDER + 1] = k end
table.sort(ORDER)

local car
local function clear()
  core.menuOpened(false)
  stubs.paused, Engine.focused = false, true
  for id in pairs(I.all()) do I.remove(id) end
  if car then car:delete() car = nil end
  local p = P()
  p.pack, p.camp, p.baits, p.ice, p.dropped, p.cooler = {}, { beer = 1, cigar = 1, wood = 1 }, { worm = 8 }, 0, {}, {}
  p.rods, p.reels, p.mounted, p.debender, p.cars = { starter = true, carbon = true }, {}, {}, nil, {}
  stubs.player.pos, stubs.player.jbeam = vec3(0, 0, 0), 'unicycle'
  if st().phase ~= 'off' then core.toggleRod() end
  fwd = vec3(0, 1, 0)
  if not mode.active() then mode.start({ hard = 'fair', trouble = 1, finds = 1, prices = 1 }) end
  local s = mode.dev.robot.state()
  s.charge, s.oil, s.rust, s.wet = 0.504, 0.404, 0.504, 0
  mode.dev.robot.storm(1e6)                            -- (an hour of keys brings one)
  failed = false
  run(1.2)
end

local function spawn(kind, at)
  local d = KINDS[kind]
  P().pack = {}                                        -- (a cooler is never in both places)
  local rec = d.rec(P())
  return I.spawn(d.kind or kind, rec, at, vec3(0, 1, 0))
end

-- scene(kind) -> the item's id: what is in your hands or under your eyes, and what's round you
local SCENES = {}
function SCENES.lying(kind)
  local id = spawn(kind, vec3(0, 1.1, 0.3))
  run(0.1)
  lookAt(I.frame(id).centre)
  return id
end
local function hold(kind)
  local id = spawn(kind, vec3(0, 1.1, 1))
  I.pickUp(id, vec3(0, 1, 0))
  run(0.4)
  return id
end
function SCENES.held(kind) return hold(kind) end
function SCENES.heldByACar(kind)
  car = makeVehicle('burnside', vec3(0, 3.6, 0.8), vec3(2, 5.2, 1.6))
  local id = hold(kind)
  lookAt(vec3(0, 3.6, 0.9))
  return id
end
function SCENES.heldOverTheCooler(kind)
  if kind == 'cooler' then return nil end
  local box = I.spawn('cooler', {}, vec3(0, 1.0, 0.2), vec3(0, 1, 0))
  local id = hold(kind)
  lookAt(I.frame(box).centre)
  return id
end
-- ... over another thing that lies there
local UNDER = { 'beer', 'boat', 'chair', 'fireLit', 'freezer', 'jerrycan', 'keepnet', 'lantern', 'pack', 'powerbank', 'reactor', 'rest', 'rod', 'tent', 'tentup', 'trap' }
KINDS.fireLit = { rec = function(p) local r = profile.record(p, 'camp', 'fire') r.lit, r.fuel, r.since = true, 900, 300 return r end, kind = 'fire' }
for _, under in ipairs(UNDER) do
  SCENES['over ' .. under] = function(kind)
    if kind == under then return nil end
    local other = spawn(under, vec3(0, 1.0, 0.2))
    local id = hold(kind)
    lookAt(I.frame(other).centre)
    return id
  end
end

-- key -> what it calls, pressed and let go of
local KEYS = {
  LMB = function(look) core.grabDown() run(0.7) look() core.grabUp() end,
  RMB = function() if stubs.maps.BeamNGFishingThrow then core.throw() end end,
  E = function() core.take() end,
  Z = function() core.putAway() end,
  R = function() core.rotateMode(true) end,
  MW = function(look) core.holdReach(1) look() core.holdReach(-1) end,
  U = function() mode.key('robot', 'plug', true) mode.key('robot', 'plug', false) end,
}

local reached = 0
local reach = I.reach
I.reach = function(v) if I.carried() then reached = reached + 1 end return reach(v) end

-- What key does in a scene: 'does', 'refuses' (the sound of no), 'nothing'; and the card's word for it (nil: none).
local twice = {}
local function try(scene, kind, key)
  clear()
  if not SCENES[scene](kind) then return nil end
  local word, card
  for _, k in ipairs(hud().itemKeys or {}) do
    if k.key == key then
      if word then twice[string.format('%s, %s: %s, %s and %s', kind, scene, key, word, k.text)] = true end      -- (one key, one meaning)
      word = k.text
    end
    if k.key == 'LMB' then card = k.text end
  end
  local before = world()
  failed, reached = false, 0
  local does = false
  local diff
  local function look()
    local w = world()
    if w ~= before and not diff then
      local n = 1
      while w:byte(n) == before:byte(n) do n = n + 1 end
      diff = '...' .. before:sub(math.max(1, n - 60), n + 40) .. ' -> ' .. w:sub(math.max(1, n - 60), n + 40)
    end
    does = does or w ~= before or reached > 0
  end
  KEYS[key](look)
  run(0.1)
  look()
  core.rotateMode(false)
  return failed and 'refuses' or does and 'does' or 'nothing', word, tostring(st().banner) .. ' ' .. tostring(diff), card
end

-- (a tool that writes down what it hears)
local heard = {}
local spy = { kinds = { chair = true }, press = function() heard.down = true heard.n = (heard.n or 0) + 1 end,
  release = function() if heard.down then heard.up = (heard.up or 0) + 1 end heard.down = false end }

-- Every way a press can be cut off before its release: what happens then, and what it was like afterwards.
local CUTS = {
  { 'the backpack', function() core.menuOpened(true) end, function() core.menuOpened(false) end },
  { 'the game\'s menu', function() core.onMenuActionMapEnabled(true) end, function() core.onMenuActionMapEnabled(false) end },
  { 'another window', function() Engine.focused = false run(0.1) end, function() Engine.focused = true run(0.1) end },
  { 'into a car', function() stubs.player.jbeam = 'burnside' run(0.1) end, function() stubs.player.jbeam = 'unicycle' run(0.1) end },
  { 'Z', function() core.putAway() end, function() end, gone = true },
  { 'its number', function() core.slot(4) end, function() end, gone = true },
  { 'used up', function() I.remove(I.carried()) run(0.1) end, function() end, gone = true },
  { 'the level', function() core.onClientEndMission() run(0.1) end, function() end, gone = true },
  { 'shut down', function() mode.dev.robot.state().charge = 0 run(0.2) end, function() run(40) end, gone = true },
}

function T.c_everyPressHasItsRelease()
  for _, c in ipairs(CUTS) do
    -- the left mouse, on a tool
    clear()
    core.hands.register(spy)
    hold('chair')
    if c[1] == 'its number' then core.pocket(4) core.slot(4) run(0.1) end
    heard = {}
    core.grabDown()
    h.eq(heard.down, true, c[1])
    c[2]()
    run(0.05)
    h.eq(heard.down, false, c[1] .. ': the tool hears it let go') h.eq(heard.up, 1, c[1])
    core.grabUp()                                      -- (and if it comes after all)
    h.eq(heard.up, 1, c[1] .. ': once') h.eq(st().press, nil)
    c[3]()
    core.hands.unregister(spy)
    I.AIR.chair = nil
    -- R, with any thing
    clear()
    hold('chair')
    if c[1] == 'its number' then core.pocket(4) core.slot(4) run(0.1) end
    core.rotateMode(true)
    h.eq(stubs.maps.BeamNGFishingRotate ~= nil, true)
    c[2]() run(0.1)
    h.eq(stubs.maps.BeamNGFishingRotate, nil, c[1] .. ': the mouse turns the view again')
    core.rotateMode(false)
    c[3]()
    -- a thing lifted with the button: still in your hands where nothing took it, and a late release drops nothing
    clear()
    local id = spawn('lantern', vec3(0, 1.1, 0.3))
    run(0.1) lookAt(I.frame(id).centre)
    core.grabDown()
    h.eq(I.carried(), id, c[1])
    c[2]()
    local still = I.carried()
    core.grabUp()
    h.eq(I.carried(), still, c[1] .. ': nothing falls')
    c[3]()
  end
  h.eq(#errors, 0, errors[1])
end

-- (one thing for another in the middle of a press: the button that comes up was for the first)
function T.d_theReleaseIsForWhatThePressWasFor()
  clear()
  local p = P()
  hold('chair') core.pocket(5) run(0.1)
  local id = spawn('lantern', vec3(0, 1.1, 0.3))
  run(0.1) lookAt(I.frame(id).centre)
  core.grabDown()
  core.slot(5)
  h.eq(I.get(I.carried()).kind, 'chair')
  core.grabUp()
  h.eq(I.get(I.carried()).kind, 'chair', 'the chair stays') h.eq(camp.count(p, 'lantern'), 1, 'the lantern on its slot')
  run(0.5)
  core.grabDown()
  h.eq(I.carried(), nil, 'the next click puts it down')
  core.grabUp()
  -- (the game paused: nothing falls and nothing is taken)
  hold('lantern')
  stubs.paused = true
  core.onUpdate(1 / 30, 0) core.slot(5) core.take() core.putAway()
  h.eq(I.get(I.carried()).kind, 'lantern', 'in your hands all the time')
  stubs.paused = false
  run(0.1)
  h.eq(I.get(I.carried()).kind, 'lantern')
end

-- Shut down, no key does anything till you're awake again.
function T.e_nothingInTheDark()
  clear()
  local id = spawn('mug', vec3(0, 1.1, 0.3))
  run(0.1) lookAt(I.frame(id).centre)
  mode.dev.robot.state().charge = 0
  run(3)
  h.eq(mode.area('robot').busy(), true)
  local n = #stubs.routes
  core.take() core.grabDown() core.grabUp() core.slot(1) core.toggleRod() core.dropGear()
  h.eq(I.carried(), nil) assert(I.get(id), 'it lies there') h.eq(st().phase, 'off') h.eq(#stubs.routes, n)
  run(40)
  h.eq(mode.area('robot').busy(), false)
  core.take()
  h.eq(I.get(id), nil, 'awake: taken')
end

-- Nobody there for five minutes: every clock of the road stands, and goes on at the first touch where it was.
function T.f_theRoadRests()
  local rest = require('beamngFishing/trip/rest')
  local tod = { time = 0.2, play = true }
  core_environment = { getTimeOfDay = function() return { time = tod.time, play = tod.play } end, setTimeOfDay = function(t) for k, v in pairs(t) do tod[k] = v end end }
  local function long(secs) for _ = 1, secs * 2 do now = now + 0.5 core.onUpdate(0.5, 0.5) end end
  clear()
  local s, p, told = mode.dev.robot.state(), P(), {}
  mode.on('rest', function(is) told[#told + 1] = is end)
  p.pack = { { id = 'f1', t = { kind = 'fish', c = deepcopy(fish) } } }
  local c = p.pack[1].t.c
  c.time = 0
  core.lookX(1, 0)
  long(rest.AFTER_S - 10)
  h.eq(mode.resting(), false) assert(s.charge < 0.504, 'it goes down so far') h.eq(hud().standby, nil)
  long(12)
  h.eq(mode.resting(), true) h.eq(told[1], true) h.eq(hud().standby, true, 'one quiet word') h.eq(tod.play, false, 'the hour stands')
  local charge, played, age, oil = s.charge, mode.current().played, text(c, 0, {}), s.oil
  long(3 * 3600 / 4)
  h.eq(s.charge, charge, 'your charge') h.eq(s.oil, oil) h.eq(mode.current().played, played, 'the road\'s clock: no storm waited out') h.eq(text(c, 0, {}), age, 'the fish')
  core.lookX(1, 0)
  run(0.1)
  h.eq(mode.resting(), false, 'the first move of the mouse') h.eq(told[2], false) h.eq(tod.play, true) h.eq(hud().standby, nil)
  h.near(s.charge, charge, 1e-4, 'nothing lost by it')
  long(20)
  assert(mode.current().played > played + 19, 'and on')
  -- a fire you sit by is something: a while longer
  local id = spawn('fireLit', vec3(0, 1.0, 0.2))
  I.get(id).data.fuel = 9999
  core.lookX(1, 0)
  long(rest.AFTER_S + 30)
  h.eq(mode.resting(), false, 'somebody watches the fire')
  long(rest.WATCH_S - rest.AFTER_S)
  h.eq(mode.resting(), true)
  -- the hour the player stopped himself is his; the road left while it rests gives everything back
  core.take() run(0.1)
  tod.play = false
  long(rest.WATCH_S + 5) core.take() run(0.1)
  h.eq(tod.play, false, 'not ours to start')
  tod.play = true
  long(rest.WATCH_S + 5)
  h.eq(tod.play, false)
  mode.stop(true)
  h.eq(tod.play, true) h.eq(mode.resting(), false)
  core_environment = nil
  h.eq(#errors, 0, errors[1])
end

-- The mod gone: not one of its action maps stays.
function T.z_noMapStays()
  clear()
  hold('lantern')
  core.rotateMode(true) core.grabDown()
  mode.stop(true)
  core.onExtensionUnloaded()
  for name in pairs(stubs.maps) do error(name .. ' is still pushed') end
end

-- One way for everything (grip.lua): a click takes it, the button up changes nothing, the next click puts it down, gently; the right button throws it.
function T.g_aClickTakesAClickPutsDown()
  local works = { debender = true, jerrycan = true, mustard = true, oiler = true, brush = true, stitcher = true, unbolter = true, gasket = true }
  local n = 0
  for id in pairs(vehicles) do if not I.get(id) then vehicles[id] = nil end end      -- (left there by the level's end)
  for _, kind in ipairs(ORDER) do
    clear()
    local id = SCENES.lying(kind)
    local word = {}
    for _, k in ipairs(hud().itemKeys or {}) do word[k.key] = k.text end
    if word.LMB == 'Take' then
      n = n + 1
      core.grabDown() core.grabUp()
      h.eq(I.carried(), id, kind .. ': taken')
      core.grabDown() core.grabUp()
      h.eq(I.carried(), id, kind .. ': a double click is one')
      fwd = vec3(0, 1, 0)
      run(2)
      h.eq(I.carried(), id, kind .. ': it stays')
      word = {}
      for _, k in ipairs(hud().itemKeys or {}) do word[k.key] = k.text end
      local _, _, tool = core.hands.held()
      if core.hands.works() then
        works[kind] = 'seen'
        h.eq(word.RMB, 'Put down', kind) assert(word.LMB ~= 'Put down', kind)
        core.grabDown() core.grabUp()
        h.eq(I.carried(), id, kind .. ': the left button is for its work')
        core.throw()
      else
        h.eq(word.LMB, 'Put down', kind) h.eq(word.RMB, 'Throw', kind)
        core.grabDown() core.grabUp()
      end
      h.eq(I.carried(), nil, kind .. ': put down')
      -- (it goes down as it was held, never faster than that, and is let go of when it's there)
      local o, last = vehicles[id], nil
      if I.get(id).lower then
        last = o.pos.z
        for _ = 1, 60 do
          run(1 / 30)
          assert(last - o.pos.z < 2.3 / 30 + 0.06, kind .. ': no fall') last = o.pos.z
        end
        assert(o.pos.z < 0.3, kind .. ': on the ground, ' .. o.pos.z) h.eq(I.get(id).lower, nil)
      else assert(tool and I.get(id).down or tool, kind .. ': laid down') end
      -- thrown: by its weight, and only what isn't at work
      if not works[kind] then
        I.pickUp(id, fwd) run(0.4)
        core.throw()
        h.eq(I.carried(), nil, kind)
        local x, y, z
        for _, c in ipairs(o.cmds) do
          local a, b, e = c:match('release%(([-%d.]+),([-%d.]+),([-%d.]+)%)')
          if a then x, y, z = tonumber(a), tonumber(b), tonumber(e) end
        end
        assert(x, kind .. ': let fly')
        local v = require('beamngFishing/grip').speed(I.get(id).mass)
        h.near(math.sqrt(x * x + y * y), v, 0.02, kind .. ': thrown') assert(z > 0)
      end
    end
  end
  assert(n > 30, n .. ' kinds')
  for k, is in pairs(works) do if KINDS[k] then h.eq(is, 'seen', k) end end
  h.eq(#errors, 0, errors[1])
end

-- Somebody who carries as it was once, the button held, and lets go: it stays, and that's said, one time.
function T.i_theOldHabit()
  for _ = 1, 2 do
    clear()
    local id = spawn('beer', vec3(0, 1.1, 0.3))
    run(0.1) lookAt(I.frame(id).centre)
    core.grabDown() run(1) core.grabUp()
    h.eq(I.carried(), id)
  end
  local n = 0
  for _, m in ipairs(stubs.messages) do if m:find('No need to hold the button', 1, true) then n = n + 1 end end
  h.eq(n, 1)
end

-- The game's own door handles are its left mouse's with empty hands; with full ones they're off, and on again after.
function T.h_theGamesHandles()
  local vt = { state = { mouseLocked = false } }
  vt.onMouseLocked = function(is) vt.state.mouseLocked = is end
  core_vehicleTriggers = vt
  clear()
  h.eq(vt.state.mouseLocked, false)
  hold('beer') h.eq(vt.state.mouseLocked, true, 'a click on a handle puts the beer down')
  core.grabDown() core.grabUp() run(0.1)
  h.eq(vt.state.mouseLocked, false, 'the handles are there again')
  hold('unbolter') h.eq(vt.state.mouseLocked, true) core.putAway() run(0.1) h.eq(vt.state.mouseLocked, false)
  hold('beer') stubs.player.jbeam = 'burnside' run(0.1) h.eq(vt.state.mouseLocked, false, 'in a car')
  core_vehicleTriggers = nil
end

for _, under in ipairs(UNDER) do
T['b_everyKeyOver_' .. under:gsub('%W', '')] = function()
  local bad = {}
  do
    for _, kind in ipairs(ORDER) do
      for _, key in ipairs({ 'LMB', 'RMB', 'E', 'Z', 'R', 'MW' }) do
        local what, word, said, card = try('over ' .. under, kind, key)
        if what and word and what ~= 'does' then bad[#bad + 1] = string.format('%s over %s: %s (%s) %s: %s', kind, under, key, word, what, tostring(said)) end
        local same = key == 'E' and what == 'does' and (tostring(card):find('^Put [io]n '))    -- (E does what the click is said to do)
        if what == 'does' and not word and not same then bad[#bad + 1] = string.format('%s over %s: %s does something no card names: %s', kind, under, key, tostring(said)) end
      end
    end
  end
  h.eq(#bad, 0, '\n' .. table.concat(bad, '\n') .. '\n')
  h.eq(#errors, 0, errors[1])
end
end

for _, scene in ipairs({ 'lying', 'held', 'heldByACar', 'heldOverTheCooler' }) do
for part = 1, scene == 'heldByACar' and 5 or 1 do          -- (the slow one in five)
T['a_everyKeyNamedDoesSomething_' .. scene .. part] = function()
  local bad = {}
  do
    for n, kind in ipairs(ORDER) do if scene ~= 'heldByACar' or n % 5 + 1 == part then
      for _, key in ipairs({ 'LMB', 'RMB', 'E', 'Z', 'R', 'MW', 'U' }) do
        local what, word, said = try(scene, kind, key)
        if what and word and what ~= 'does' then bad[#bad + 1] = string.format('%s, %s: %s (%s) %s: %s', kind, scene, key, word, what, tostring(said)) end
        if what == 'does' and not word and key ~= 'U' then bad[#bad + 1] = string.format('%s, %s: %s does something no card names: %s', kind, scene, key, tostring(said)) end
      end
    end end
  end
  for s in pairs(twice) do bad[#bad + 1] = s end
  h.eq(#bad, 0, '\n' .. table.concat(bad, '\n') .. '\n')
  h.eq(#errors, 0, errors[1])
end
end
end

return T
