-- The ways round a trip, shut while one is on: ordering a car from the selector, another set of parts from a menu, a reset or a recovery that makes
-- the car new again, jumping into another car, being flown over the map. Nothing of the game is changed for good:
--   keys       an action filter of our own (core_input_actionFilter, as career mode has); the game's radial menu asks it as well
--   a line     the same keys, as the player has them set, in an action map of ours on top: they say why nothing happens
--   menus      a page of the pause menu that would do the same is left again at once
--   markers    the challenges' signs in the world aren't there (there's nobody left to race)
--   teleports  spawn.safeTeleport (repair, turn upright, fast travel all end there) refuses the trip's cars and the player, and nobody else
-- open() gives all of it back; it may be called at any time, more than once. What's shut and what is said is pure (tests/test_doors.lua).
local M = {}

M.GROUP = 'beamngFishingTrip'
M.MAP, M.CAR_MAP = 'BeamNGFishingShut', 'BeamNGFishingShutCar'    -- (the second one only at the wheel: R and Home are ours or nobody's on foot)
M.SAY_S = 2.5               -- s between two of these lines
M.STEP_M = 25               -- m: the game puts you beside a car you get out of with the same teleport; farther than this it's flying
M.SPOT_M = 1.5              -- m: ... and a car that has gone wild back on its spot (its physics blew up: let it)

M.OUT = ' (Rather have it all? The phone, K: Settings, Life on the road.)'
M.WORDS = {
  car = 'Out here you only have what you find. The next car is standing by the road somewhere.',
  parts = 'No parts out of a menu out here. They come off another car, by hand.',
  reset = 'What is bent stays bent until you mend it. Stuck? The phone (K), Road: a tow.',
  switch = 'That car is over there and you are here. Walk.',
  fly = 'No flying out here. The road goes there too.',
  race = 'Nobody is left to race.',
  traffic = 'Everybody has left. There is no traffic to switch on.',
}
-- the game's actions that are shut: which word, and car: told only at the wheel
M.SHUT = {
  vehicle_selector = { 'car' }, parts_selector = { 'parts' }, vehicledebugMenu = {},
  reset_physics = { 'reset', car = true }, recover_vehicle = { 'reset', car = true }, recover_vehicle_alt = { 'reset', car = true },
  recover_to_last_road = { 'reset', car = true }, reload_vehicle = { 'reset' }, reload_all_vehicles = { 'reset' }, reset_all_physics = { 'reset' },
  loadHome = { 'reset', car = true }, saveHome = { 'reset', car = true },
  dropPlayerAtCamera = { 'fly' }, dropPlayerAtCameraNoReset = { 'fly' },
  switch_next_vehicle = { 'switch' }, switch_previous_vehicle = { 'switch' },
  toggleAITraffic = {}, toggleTrackBuilder = {},
  nodegrabberAction = {}, nodegrabberGrab = {}, nodegrabberRender = {}, nodegrabberStrength = {}, nodegrabberPadMode = {},
  forceField = {}, funBoom = {}, funBreak = {}, funExtinguish = {}, funFire = {}, funHinges = {}, funTires = {}, funRandomTire = {}, latchesOpen = {},
  latchesClose = {}, funBoost = {}, funBoostBackwards = {}, funFling = {}, funFlingDownward = {},
}
-- the pages of the menus, by how their name begins
M.PAGES = { { 'pause.vehicleSelector', 'car' }, { 'pause.vehicle.vehicleSelector', 'car' }, { 'pause.vehicle.configurationcombined', 'parts' },
  { 'pause.vehicle.tuning', 'parts' }, { 'pause.vehicle.paint', 'parts' }, { 'pause.vehicle.packs', 'parts' }, { 'garagemode', 'parts' },
  { 'pause.manageVehicles', 'car' }, { 'pause.vehicleDetails', 'car' }, { 'pause.vehicle.vehicleDetails', 'car' }, { 'menu.vehiclesnew', 'car' }, { 'menu.vehicleconfig', 'parts' },
  { 'pause.environment.traffic', 'traffic' }, { 'mission.details', 'race' }, { 'pause.career.missionDetails', 'race' } }

------------------------------------------------------------------------------------------
-- the rules (pure)

-- Every action shut, as a list (sorted).
function M.actions()
  local out = {}
  for a in pairs(M.SHUT) do out[#out + 1] = a end
  table.sort(out)
  return out
end

-- What is said when that action's key is pressed (walking or at the wheel), or nil.
function M.word(action)
  local s = M.SHUT[action]
  return s and s[1] and M.WORDS[s[1]] or nil
end

-- Which word a menu's page is shut with, or nil: it's open.
function M.page(route)
  for _, e in ipairs(M.PAGES) do
    if type(route) == 'string' and (route == e[1] or route:sub(1, #e[1] + 1) == e[1] .. '.') then return e[2] end
  end
end

-- The keys to take over from the player's own bindings (core_input_bindings.bindings): { { dev, control, action, car } ... }, a control once.
function M.keys(bindings)
  local out, seen = {}, {}
  for _, d in ipairs(bindings or {}) do
    for _, b in ipairs(type(d.contents) == 'table' and d.contents.bindings or {}) do
      local s = M.SHUT[b.action]
      local key = tostring(d.devname) .. ' ' .. tostring(b.control)
      if s and s[1] and b.control and not b.unused and not seen[key] then
        seen[key] = true
        out[#out + 1] = { dev = d.devname, control = b.control, action = b.action, car = s.car == true, player = b.player }
      end
    end
  end
  return out
end

-- May the game teleport this? what: 'car' (one of the trip's), 'you', nil (somebody else's); far: m to where; reset: the teleport's own
-- argument (true: made new, false: moved as it is, nil: the default, as the game does with a car gone wild).
function M.allowed(what, far, reset)
  if what == 'you' then return far <= M.STEP_M end
  if what == 'car' then return reset == nil and far <= M.SPOT_M end
  return true
end

------------------------------------------------------------------------------------------
-- the game

local say = nil             -- fn(text): a line to the player
local ours = nil            -- fn(vehicle id) -> 'car', 'you' or nil
local shut = false
local pushed = {}           -- our maps on now
local saidAt = -1e9
local told = false          -- the way out was told, this trip
local teleport = nil        -- the game's own spawn.safeTeleport while ours stands in for it
local letThrough = false    -- a move of our own (M.move)

local function tell(word)
  local now = os.clockhp and os.clockhp() or os.clock()
  if not word or not say or now - saidAt < M.SAY_S then return end
  saidAt = now
  say(word .. (told and '' or M.OUT))                  -- (the way out, the first time)
  told = true
end

-- A key of these was pressed (our action map's commands call it through beamngFishing_core.trip.dev.career.shut).
function M.pressed(action) if shut then tell(M.word(action)) end end

local function filter(on)
  local f = rawget(_G, 'core_input_actionFilter') or (extensions and extensions.core_input_actionFilter)
  if not (f and f.addAction and f.setGroup) then return end
  if on then pcall(f.setGroup, M.GROUP, M.actions()) end
  pcall(f.addAction, 0, M.GROUP, on)
end

local function map(name, on)
  if (pushed[name] or false) == on then return end
  pushed[name] = on or nil
  if on then
    if pushActionMapHighestPriority then pcall(pushActionMapHighestPriority, name) end
  elseif popActionMap then pcall(popActionMap, name) end
end

-- Our maps filled with the player's own keys for what's shut (again after every change of the bindings: the game empties all maps then).
local function bind()
  if not (rawget(_G, 'ActionMap') and rawget(_G, 'ActionMapCommandContext') and scenetree) then return end
  local ib = rawget(_G, 'core_input_bindings') or (extensions and extensions.core_input_bindings)
  local ok, err = pcall(function()
    for _, name in ipairs({ M.MAP, M.CAR_MAP }) do
      if not scenetree.findObject(name .. 'ActionMap') then ActionMap(name .. 'ActionMap') end
      scenetree.findObject(name .. 'ActionMap'):clear()
    end
    local ctx = ActionMapCommandContext()
    ctx.type = COMMAND_CONTEXT_TLUA
    for _, k in ipairs(M.keys(ib and ib.bindings)) do
      local am = scenetree.findObject((k.car and M.CAR_MAP or M.MAP) .. 'ActionMap')
      local cmd = string.format("if beamngFishing_core then beamngFishing_core.trip.dev.career.shut('%s') end", k.action)
      am:bind(k.dev, 'beamngFishing_shut_' .. k.action, k.control, false, 0, 0, 1, 0, 3, false, false, false, false, 1, 50, 0, '{}',
        false, '', true, cmd, false, '', -1, false, k.player or 0, ctx)
    end
  end)
  if not ok and log then log('W', 'beamngFishing', 'the shut keys are silent: ' .. tostring(err)) end
end

function M.rebind() if shut then bind() end end

-- A menu's page came up: left again if it's a shut one.
function M.opened(route)
  local w = shut and M.page(route)
  if not w then return end
  local r = rawget(_G, 'ui_router') or (extensions and extensions.ui_router)
  if r and r.navigate then pcall(r.navigate, 'play') end
  saidAt = -1e9                                        -- (this one is always told)
  tell(M.WORDS[w])
end

-- Is it BeamNG.Earth that moves it: you set down after its map's Go, a car caught at the edge of the loaded ground? That's no way round the road, and refused it would be a fall through the world.
local function earthMoves()
  if not (rawget(_G, 'getCurrentLevelIdentifier') and getCurrentLevelIdentifier() == 'beamng_earth') then return false end
  local ok, where = pcall(function() return debug.traceback() end)
  return ok and type(where) == 'string' and where:find('beamngEarth[/\\]') ~= nil
end

local function wrap()
  local s = rawget(_G, 'spawn')
  if teleport or not (type(s) == 'table' and s.safeTeleport) then return end
  teleport = s.safeTeleport
  local was = teleport
  M.wrapper = function(veh, pos, ...)
    local what = shut and not letThrough and veh and pos and ours and ours(veh:getId())
    if what and earthMoves() then
      local a = { ... }
      return was(veh, pos, a[1], a[2], a[3], a[4], a[5], what ~= 'car' and a[6])      -- (a car as it is, dents and all: false)
    end
    if what then
      local you = what == 'you' and getPlayerVehicle(0) or veh
      local reset = select(6, ...)
      if not M.allowed(what, (vec3(pos) - vec3(you:getPosition())):length(), reset) then
        tell(what == 'you' and M.WORDS.fly or M.WORDS.reset)
        return
      end
    end
    return was(veh, pos, ...)
  end
  s.safeTeleport = M.wrapper
end
local function unwrap()
  local s = rawget(_G, 'spawn')
  -- (somebody wrapped it after us: theirs calls ours, which lets everything through from now on)
  if teleport and type(s) == 'table' and s.safeTeleport == M.wrapper then s.safeTeleport = teleport end
  teleport = nil
end

-- A move of the trip's own, which the shut teleport lets through.
function M.move(fn, ...)
  letThrough = true
  local ok, a = pcall(fn, ...)
  letThrough = false
  if not ok and log then log('W', 'beamngFishing', 'a move on a trip: ' .. tostring(a)) end
  return ok, a
end

-- Shut them all. o: { say = fn(text), ours = fn(vehicle id) -> 'car' (the trip's), 'you' (the walker) or nil }
function M.close(o)
  say, ours, shut, told, saidAt = o.say, o.ours, true, false, -1e9
  filter(true)
  bind()
  map(M.MAP, true)
  wrap()
end

-- The game's signs for its challenges in the world: theirs to show again when the road is left (no setting of the player's is touched).
local function signs(on)
  local g = rawget(_G, 'gameplay_markerInteraction')
  if g and g.setMarkersVisibleTemporary then pcall(g.setMarkersVisibleTemporary, on) end
end

-- At the wheel or on foot (every frame; it does something when that changes).
function M.driving(on)
  map(M.CAR_MAP, shut and on == true)
  if shut then signs(false) end                        -- (the game puts them back after each picture it takes of a car)
end

function M.open()
  if shut then signs(true) end
  shut = false
  filter(false)
  map(M.MAP, false)
  map(M.CAR_MAP, false)
  unwrap()
  say, ours = nil, nil
end

function M.isShut() return shut end

return M
