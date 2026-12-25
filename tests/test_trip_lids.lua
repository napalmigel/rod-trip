-- Doors and lids by hand (trip/lids.lua): what a car says of them, which one your eyes meet, what E and the left mouse do.
require('stubs')
local h = require('helpers')
local lids = require('beamngFishing/trip/lids')
local T = {}

-- (a triangle's distance along a ray, as the game's)
function intersectsRay_Triangle(o, d, a, b, c)
  local e1, e2 = b - a, c - a
  local p = d:cross(e2)
  local det = e1:dot(p)
  if math.abs(det) < 1e-9 then return nil end
  local s = o - a
  local u = s:dot(p) / det
  local q = s:cross(e1)
  local v = d:dot(q) / det
  local t = e2:dot(q) / det
  if u < 0 or v < 0 or u + v > 1 or t < 0 then return nil end
  return t
end

local cmds, on, data = {}, true, {}
local nodes = { [1] = vec3(-1, 2, 0), [2] = vec3(1, 2, 0), [3] = vec3(0, 2, 2), [4] = vec3(-1, 5, 0), [5] = vec3(1, 5, 0), [6] = vec3(0, 5, 2) }
local function world()
  cmds, on = {}, true
  be.getObjectByID = function(_, id) return id == 7 and { getPosition = function() return vec3(0, 0, 0) end, getNodePosition = function(_, n) return vec3(nodes[n]) end } or nil end
  lids.clear()
  lids.blocked, data = nil, {}
  core_vehicle_manager = { getVehicleData = function() return { vdata = data } end }
  core_vehicleTriggers = nil
  lids.setup({ active = function() return on end }, function(id, s) cmds[#cmds + 1] = id .. ' ' .. s end, function() return 'Covet' end)
  lids.says(7, { { id = 'boot', kind = 'boot', name = 'Trunk', state = 'shut', engine = false, tris = { 1, 2, 3 } },
    { id = 'bonnet', kind = 'bonnet', name = 'Hood', state = 'open', engine = true, tris = { 4, 5, 6 } } })
end

-- What holds a sound lid up is said: you, a thing by its name, another car, else just that there is something.
function T.whatIsInTheWay()
  world()
  local said, sound
  local at = { [7] = vec3(0, 0, 0), [1] = vec3(9, 0, 0), [20] = vec3(0, 3, 0), [21] = vec3(6, 3, 0), [30] = vec3(1, 2.5, 0) }
  be.getObjectByID = function(_, id) return at[id] and { getId = function() return id end, getPosition = function() return at[id] end, getNodePosition = function(_, n) return vec3(nodes[n]) end } or nil end
  local was, items = getPlayerVehicle, require('beamngFishing/items')
  local get = items.get
  getPlayerVehicle = function() return { getId = function() return 1 end } end
  items.get = function(id) return id == 20 and { kind = 'part', data = { name = 'Engine' } } or id == 21 and { kind = 'camp', data = { id = 'jack', name = 'Jack and stands' } } or nil end
  lids.setup({ active = function() return on end, banner = function(s) said = s end, sfx = { play = function(s) sound = s end } }, function(id, s) cmds[#cmds + 1] = id .. ' ' .. s end,
    function(id) return id == 30 and 'Moonhawk' or 'Covet' end)
  lids.heldUp(7, { id = 'boot', who = { 21, 20 } }) h.eq(said, 'The engine blocks the trunk', 'the nearer one') h.eq(sound, 'thud')
  lids.heldUp(7, { id = 'boot', who = { 20, 1 } }) h.eq(said, 'Step back: you block the trunk')
  lids.heldUp(7, { id = 'boot', who = { 30 } }) h.eq(said, 'The Moonhawk blocks the trunk')
  lids.heldUp(7, { id = 'bonnet', who = {} }) h.eq(said, 'Something blocks the hood')
  said = nil
  lids.heldUp(7, { id = 'none', who = {} }) lids.heldUp(8, { id = 'boot', who = {} }) h.eq(said, nil)
  getPlayerVehicle, items.get = was, get
end

function T.theTrianglesComeOnce()
  world()
  lids.says(7, { { id = 'boot', kind = 'boot', name = 'Trunk', state = 'open' }, { id = 'bonnet', kind = 'bonnet', name = 'Hood', state = 'gone', engine = true } })
  h.eq(lids.state(7, 'boot'), 'open') h.eq(#lids.list(7)[1].tris, 3) h.eq(lids.state(7, 'engine'), 'gone')
  h.eq(lids.state(7, 'door_FL'), nil) h.eq(lids.state(8, 'boot'), nil)
  h.eq(lids.use(7, 'engine', true), false, 'what is gone is gone')
end

function T.openedAndShutWithE()
  world()
  local eye, way = vec3(0, 0.5, 0.5), vec3(0, 1, 0)
  local s = lids.looker.look(eye, way)
  h.eq(s.name, 'Trunk') h.eq(s.keys[1].key, 'E') h.eq(s.grab, nil)
  s.use()
  h.eq(cmds[1], '7 bfishLids.use("boot",true)')
  s = lids.looker.look(eye, way)
  h.eq(s.keys[1].text, 'Close trunk')
  s.use()
  h.eq(cmds[2], '7 bfishLids.use("boot",false)')
  lids.use(7, 'boot', true)
  s = lids.looker.look(eye, way)
  s.grab(true) s.grab(false)                           -- (the left mouse as well, once a press)
  h.eq(cmds[4], '7 bfishLids.use("boot",false)') h.eq(#cmds, 4)
end

-- (beside a car with four doors there's hardly anything but doors: "Open back right door" stood where its price should, 25 December 2026)
function T.itsPriceIsWantedNotItsDoors()
  world()
  local outing = require('beamngFishing/outing')
  local eye, way, was = vec3(0, 0.5, 0.5), vec3(0, 1, 0), outing.notFor
  local function door(state) lids.says(7, { { id = 'door_FL', kind = 'door', name = 'Front left door', state = state, engine = false, tris = { 1, 2, 3 } } }) end
  door('shut') h.eq(lids.looker.look(eye, way).keys[1].text, 'Open front left door')
  outing.notFor = function(id) return id == 7 end
  h.eq(lids.looker.look(eye, way), nil, 'for sale: the shop has its say')
  door('open') h.eq(lids.looker.look(eye, way).keys[1].text, 'Close front left door')
  lids.says(7, { { id = 'boot', kind = 'boot', name = 'Boot', state = 'shut', engine = false, tris = { 1, 2, 3 } } }) h.eq(lids.looker.look(eye, way).keys[1].text, 'Open boot', 'looked into all the same')
  outing.notFor = was
end

function T.fullHandsAreNoMatter()
  world()
  local eye, way = vec3(0, 0.5, 0.5), vec3(0, 1, 0)
  local s = lids.looker.look(eye, way, 99)
  h.eq(s.name, nil, 'the card stays that of what you carry') h.eq(s.keys[1].text, 'Open trunk')
  s.use()
  s = lids.looker.look(eye, way, 99)                   -- (with a tool in the hands nothing could be shut, 24 December 2026)
  h.eq(s.keys[1].text, 'Close trunk') h.eq(s.name, nil) h.eq(s.grab, nil, 'that button is the tool\'s')
  s.use()
  h.eq(cmds[2], '7 bfishLids.use("boot",false)')
end

function T.theNearerOneAndNotTooFar()
  world()
  h.eq(lids.hit(vec3(0, 0, 0.5), vec3(0, 1, 0), 10).lid.id, 'boot')
  h.eq(lids.hit(vec3(0, 3, 0.5), vec3(0, 1, 0), 10).lid.id, 'bonnet')
  h.eq(lids.hit(vec3(0, -3, 0.5), vec3(0, 1, 0), lids.REACH), nil)
  on = false
  h.eq(lids.looker.look(vec3(0, 0.5, 0.5), vec3(0, 1, 0)), nil, 'no trip, nothing')
end

function T.aCarMadeAnewHasNoGhosts()
  world()
  data = {}                                            -- (the workshop took a wheel off: the same id, other nodes)
  h.eq(lids.state(7, 'boot'), nil, 'the old ones are gone with it')
  h.eq(lids.hit(vec3(0, 0, 0.5), vec3(0, 1, 0), 10), nil)
  lids.says(7, { { id = 'boot', kind = 'boot', name = 'Trunk', state = 'open' } })
  h.eq(lids.known(7), false, 'words without triangles are no lids yet')
  lids.says(7, { { id = 'boot', kind = 'boot', name = 'Trunk', state = 'open', tris = { 4, 5, 6 } } })
  h.eq(#lids.list(7), 1) h.near(lids.hit(vec3(0, 0, 0.5), vec3(0, 1, 0), 10).d, 5, 1e-6, 'where it is now')
end

function T.onlyTheFirstMetalIsLookedAt()
  world()
  local asked
  lids.blocked = function(from, to) asked = to return true end
  h.eq(lids.hit(vec3(0, 0, 0.5), vec3(0, 1, 0), 10), nil, 'a panel before it')
  h.near(asked.y, 2, 1e-6)
  lids.blocked = function() return false end
  h.eq(lids.hit(vec3(0, 0, 0.5), vec3(0, 1, 0), 10).lid.id, 'boot')
end

function T.theGamesOwnHandleComesFirst()
  world()
  local eye, way = vec3(0, 0.5, 0.5), vec3(0, 1, 0)
  core_vehicleTriggers = { state = { crosshairHasTarget = true, allowInteraction = true, useCursorCoordinates = false } }
  h.eq(lids.looker.look(eye, way), nil, 'its dot, its prompt')
  h.eq(lids.looker.look(eye, way, 99).keys[1].key, 'E', 'the left mouse is what you hold: then ours')
  core_vehicleTriggers.state.crosshairHasTarget = false
  h.eq(lids.looker.look(eye, way).name, 'Trunk')
  core_vehicleTriggers = nil
  h.eq(table.concat(lids.latchesIn("controller.getControllerSafe('hoodCatchCoupler').toggleGroupConditional({{'hoodLatchCoupler', 'attached', 'x'}})"), ' '), 'hoodCatchCoupler')
  h.eq(#lids.latchesIn('electrics.toggle_lights()'), 0) h.eq(#lids.latchesIn(nil), 0)
  data.inputActions = { trunk = { onDown = 'controller.getController("trunkCoupler").toggleGroup()' } }
  lids.handled({ inputAction = 'trunk' }, 1, 7) lids.handled({ inputAction = 'trunk' }, 0, 7)
  lids.update(0.05)
  h.eq(#cmds, 0, 'the latch first')
  lids.update(0.06) lids.update(1)
  h.eq(table.concat(cmds, ';'), '7 bfishLids.handled("trunkCoupler")')
end

function T.pushedAtItsEndsOnly()
  local push = require('beamngFishing/trip/push')
  local box = { centre = vec3(0, 0, 0.7), axes = { vec3(1, 0, 0), vec3(0, 1, 0), vec3(0, 0, 1) }, half = { 0.9, 2.1, 0.7 } }
  local way, d = push.endOf(box, vec3(0.2, -3, 1), vec3(0, 1, 0), 1.5)
  h.near(way.y, 1, 1e-9, 'away from you') h.near(d, 0.9, 1e-9)
  way = push.endOf(box, vec3(0.2, 3, 1), vec3(0, -1, 0), 1.5)
  h.near(way.y, -1, 1e-9)
  h.eq(push.endOf(box, vec3(-2, 0, 1), vec3(1, 0, 0), 1.5), nil, 'not from the side')
  h.eq(push.endOf(box, vec3(0, -5, 1), vec3(0, 1, 0), 1.5), nil, 'too far')
  h.eq(push.endOf(box, vec3(0, -3, 1), vec3(0, -1, 0), 1.5), nil, 'looking away')
end

return T
