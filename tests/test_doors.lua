-- trip/doors.lua: what's shut on a trip and what is said; that all of it is given back.
local stubs = require('stubs')
local h = require('helpers')
local doors = require('beamngFishing/trip/doors')
local T = {}

function T.whatIsShut()
  local a = {}
  for _, x in ipairs(doors.actions()) do a[x] = true end
  assert(a.reset_physics and a.recover_vehicle and a.vehicle_selector and a.parts_selector and a.switch_next_vehicle and a.nodegrabberGrab)
  assert(not a.toggleWalkingMode and not a.pause and not a.toggleBigMap and not a.photomode and not a.triggerAction0, 'the rest of the game is not touched')
  h.eq(doors.word('vehicle_selector'), doors.WORDS.car) h.eq(doors.word('nodegrabberRender'), nil, 'no line for every press of Ctrl')
  h.eq(doors.word('steering'), nil)
end

function T.pages()
  h.eq(doors.page('pause.vehicleSelector'), 'car') h.eq(doors.page('pause.vehicleSelector.vehicle'), 'car')
  h.eq(doors.page('pause.vehicle.configurationcombined'), 'parts')
  h.eq(doors.page('pause.vehicle'), nil) h.eq(doors.page('pause'), nil) h.eq(doors.page('play'), nil) h.eq(doors.page(nil), nil)
  h.eq(doors.page('mission.details'), 'race') h.eq(doors.page('pause.environment.traffic'), 'traffic') h.eq(doors.page('pause.environment'), nil) h.eq(doors.page('pause.manageVehicles.vehicleDetails'), 'car')
end

function T.thePlayersOwnKeys()
  local k = doors.keys({ { devname = 'keyboard0', contents = { bindings = { { action = 'reset_physics', control = 'r' }, { action = 'horn', control = 'h' },
    { action = 'vehicle_selector', control = 'ctrl e' }, { action = 'nodegrabberRender', control = 'lcontrol' }, { action = 'loadHome', control = 'home', unused = true } } } } })
  h.eq(#k, 2) h.eq(k[1].control, 'r') h.eq(k[1].car, true) h.eq(k[2].control, 'ctrl e') h.eq(k[2].car, false)
  h.eq(#doors.keys(nil), 0)
end

function T.teleports()
  h.eq(doors.allowed('you', 4, true), true, 'out of the car, beside it') h.eq(doors.allowed('you', 800, nil), false, 'no flying')
  h.eq(doors.allowed('car', 0, true), false, 'no repair on the spot') h.eq(doors.allowed('car', 0, false), false, 'nor turned upright')
  h.eq(doors.allowed('car', 300, nil), false) h.eq(doors.allowed('car', 0, nil), true, 'gone wild: the game may catch it')
  h.eq(doors.allowed(nil, 900, true), true, 'traffic')
end

local function thing(id, x) return { getId = function() return id end, getPosition = function() return vec3(x or 0, 0, 0) end } end

function T.shutAndGivenBack()
  local moved, said = {}, {}
  local own = function(veh) moved[#moved + 1] = veh:getId() end
  spawn = { safeTeleport = own }
  local r = quat()
  doors.close({ say = function(t) said[#said + 1] = t end, ours = function(id) return id == 7 and 'car' or id == 1 and 'you' or nil end })
  h.eq(stubs.blocked[doors.GROUP], true) h.eq(stubs.maps[doors.MAP], 'top') h.eq(stubs.maps[doors.CAR_MAP], nil)
  doors.driving(true) h.eq(stubs.maps[doors.CAR_MAP], 'top') doors.driving(false) h.eq(stubs.maps[doors.CAR_MAP], nil) doors.driving(true)
  spawn.safeTeleport(thing(7), vec3(0, 0, 0), r, nil, nil, nil, nil, true)
  h.eq(#moved, 0, 'the car is not repaired') h.eq(#said, 1) assert(said[1]:find('Life on the road', 1, true), 'the way out is said the first time')
  spawn.safeTeleport(thing(9), vec3(500, 0, 0), r) h.eq(moved[1], 9, 'somebody else\'s')
  doors.move(spawn.safeTeleport, thing(7), vec3(500, 0, 0), r) h.eq(moved[2], 7, 'a tow of the trip\'s own')
  spawn.safeTeleport(thing(7), vec3(500, 0, 0), r) h.eq(#moved, 2, 'shut again after it')
  doors.open()
  h.eq(spawn.safeTeleport, own, 'the game\'s own again') h.eq(stubs.blocked[doors.GROUP], false)
  h.eq(stubs.maps[doors.MAP], nil) h.eq(stubs.maps[doors.CAR_MAP], nil)
  doors.open() h.eq(spawn.safeTeleport, own)
  -- somebody wrapped it after us: theirs stays, and ours lets everything through
  doors.close({ say = function() end, ours = function() return 'car' end })
  local ours = spawn.safeTeleport
  spawn.safeTeleport = function(...) return ours(...) end
  local theirs = spawn.safeTeleport
  doors.open()
  h.eq(spawn.safeTeleport, theirs)
  spawn.safeTeleport(thing(7), vec3(500, 0, 0), r) h.eq(moved[#moved], 7) h.eq(#moved, 3)
  spawn = nil
end

function T.aMenusPage()
  local said = 0
  spawn = nil
  doors.close({ say = function() said = said + 1 end, ours = function() end })
  stubs.routes = {}
  doors.opened('pause') h.eq(#stubs.routes, 0)
  doors.opened('pause.vehicleSelector') h.eq(stubs.routes[1], 'play') h.eq(said, 1)
  doors.open()
  doors.opened('pause.vehicleSelector') h.eq(#stubs.routes, 1, 'open again: none of our business')
end

-- (from playing on the planet, 25 December 2026: on foot by the pump the game's own card stood beside ours; and from the car it filled the tank for nothing)
function T.the_games_own_pump()
  local free, paid, shown = 0, {}, {}
  local own, card = function() free = free + 1 end, function(l) shown[#shown + 1] = #l end
  freeroam_gasStations, ui_missionInfo = { refuelCar = own }, { openActivityAcceptDialogue = card }
  local you = getPlayerVehicle
  doors.close({ say = function() end, ours = function(id) return id == 7 and 'car' or id == 1 and 'you' or nil end, refuel = function(id) paid[#paid + 1] = id return true end })
  freeroam_gasStations.refuelCar({}, {}, thing(7)) h.eq(paid[1], 7) h.eq(free, 0, 'paid, not for nothing')
  freeroam_gasStations.refuelCar({}, {}, thing(1)) h.eq(#paid, 1) h.eq(free, 0, 'nobody fills you')
  freeroam_gasStations.refuelCar({}, {}, thing(9)) h.eq(free, 1, 'somebody else\'s')
  local list = function() return { { sorting = { type = 'gasStation' } }, { sorting = { type = 'mission' } } } end
  getPlayerVehicle = function() return thing(1) end
  ui_missionInfo.openActivityAcceptDialogue(list()) h.eq(shown[1], 1)
  ui_missionInfo.openActivityAcceptDialogue({ { sorting = { type = 'gasStation' } } }) h.eq(#shown, 1, 'on foot there is our pump')
  getPlayerVehicle = function() return thing(7) end
  ui_missionInfo.openActivityAcceptDialogue(list()) h.eq(shown[2], 2, 'in the car the game\'s own card')
  doors.open()
  h.eq(freeroam_gasStations.refuelCar, own) h.eq(ui_missionInfo.openActivityAcceptDialogue, card)
  getPlayerVehicle, freeroam_gasStations, ui_missionInfo = you, nil, nil
end

return T
