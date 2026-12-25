-- Rod Trip (beamngFishing_core): a rod in your hand, a cast, a bite, a fight, the fish held up and into the
-- cooler; sell the catch, buy better tackle, fill the journal. Made for BeamNG.Earth (its sea, lakes and rivers, place
-- names, weather and moving origin) and fine on any level with water.
--
-- Controls (core/input/actions/beamngFishing.json, rebindable in Options > Controls), while walking:
--   1..3   the rods (the one in hand again: put away)     4..8  the baits (on the hook; mouse wheel: the next one)
--   H      rod away / the last rod out          I  the tackle box (cooler, shop, journal)
--   Left mouse (rod out): hold to swing, let go to cast; held while waiting: the float wound slowly in (a lure: worked,
--                         stop-and-go); click (or be holding) when the float goes under; hold to reel the fish
--   Mouse wheel with a fish on: the reel's drag (up: tighter); the view (the rod) held off to the side against a run:
--                         side strain
--   Q (rod out): the line back in, or a swing called off
--   Looking at an item (a landed fish, the cooler, ...): a click takes it, the next puts it down, the right mouse throws it
--   (grip.lua; BeamNGFishingGrab, pushed only then: it comes before the rod's map)
-- With the rod out the mouse looks round without a button (as career mode's walking does): the engine's own
-- Canvas:hideAndLockCursor, the lock the right button uses. (Not client/canvas hideCursor = lockMouse: the camera then
-- gets the cursor's moves with Windows' acceleration on them and the view jumps.) The lock is taken only on the
-- player's own input (the rod out, back from a menu), never polled for; after Alt+Tab the engine locks it again
-- itself on the next mouse move.
-- The number keys and H are an action map of ours (BeamNGFishingWalk) pushed only while walking, the mouse button
-- another (BeamNGFishingRod) only with the rod out: driving, 1..9 still change the camera and the left mouse still
-- grabs nodes. I and K (BeamNGFishingBag; the game leaves both free) work in a car as well.
--
-- Phases: off -> ready -> charging -> flying -> waiting (-> nibble -> waiting)* -> bite -> hooked -> landing -> ready,
-- or -> result (a lost fish, a missed cast) -> ready. Beside the phase, the rod may be in a bank stick (st.rest, E on
-- the stick: camp.lua): the hands free, the line where it was, a bell on the tip at a bite; taken back with the left
-- mouse on the stick (a strike on a bite). Camp gear also: a lantern's light (lanterns.lua), digging for worms on a
-- bank and a minnow trap (forage.lua). The parts: species.lua (what bites), tackle.lua (a float, a lure or a bottom
-- rig: how it fishes), fight.lua (the fight, the drag, the rod's angle),
-- gear.lua (the shop), profile.lua (the player's things), water.lua (where the water is), rig.lua (the rod's pose),
-- visuals.lua (the models), sfx.lua (the sounds), locate.lua (where your cooler is), containers.lua (the cooler and
-- the other boxes), drift.lua (a float on a river), scout.lua (reading the water), lights.lua (light on the water at
-- night), spots.lua (the spot log), market.lua and stalls.lua (the markets: the catch is sold and tackle bought at a
-- stall by the road, on foot beside it), outing.lua (what goes in the car, the inflatable boat, the goals: stow.lua,
-- trunk.lua, boat.lua, goals.lua; seated in the boat counts as on foot here, player().boat says so); the UI: ui/modules/apps/BeamNGFishingHud (the HUD) and
-- ui/ui-vue/mods/beamngFishing (the tackle box).
local M = {}
-- after the camera: onPreRender reads this frame's camera, not the last (extensions run in name order otherwise)
M.dependencies = { 'core_camera' }

local water = require('beamngFishing/water')
local species = require('beamngFishing/species')
local fight = require('beamngFishing/fight')
local gear = require('beamngFishing/gear')
local profile = require('beamngFishing/profile')
local freshness = require('beamngFishing/freshness')
local rig = require('beamngFishing/rig')
local visuals = require('beamngFishing/visuals')
local sfx = require('beamngFishing/sfx')
local items = require('beamngFishing/items')
local locate = require('beamngFishing/locate')
local containers = require('beamngFishing/containers')
local drift = require('beamngFishing/drift')
local scout = require('beamngFishing/scout')
local spots = require('beamngFishing/spots')
local lights = require('beamngFishing/lights')
local tackle = require('beamngFishing/tackle')
local camp = require('beamngFishing/camp')
local forage = require('beamngFishing/forage')
local lanterns = require('beamngFishing/lanterns')
local look = require('beamngFishing/look')
local market = require('beamngFishing/market')
local stalls = require('beamngFishing/stalls')
local boat = require('beamngFishing/boat')
local outing = require('beamngFishing/outing')
local phone = require('beamngFishing/phone')
local pockets = require('beamngFishing/pockets')
local stow = require('beamngFishing/stow')
local bag = require('beamngFishing/bag')
M.events = require('beamngFishing/happenings')         -- (the fishing events; not a local: Lua allows 200)
M.angler = require('beamngFishing/angler')           -- (your hands, the reel at work, the fish on the line)
M.campsite = require('beamngFishing/campsite')       -- (the chair, the fire bowl and its grate, the tent)
M.grip = require('beamngFishing/grip')               -- (one way to hold things: a click takes, a click puts down)
M.hands = require('beamngFishing/hands')             -- (the tools, what else can be looked at)
M.bodywork = require('beamngFishing/bodywork')       -- (the debender: a bent car pulled straight)
M.hands.register(M.bodywork)
M.sight = require('beamngFishing/sight')               -- (nothing is had through a car's panels, in a trip)
M.trade = require('beamngFishing/trade')            -- (what a thing brings, and where)
M.trip = require('beamngFishing/trip/mode')          -- (trip mode: docs/trip/design.md)
M.first = require('beamngFishing/first')              -- (the first start: how do you want to play?)
M.burden = require('beamngFishing/burden')            -- (your load and your pace)
M.torch = require('beamngFishing/torch')              -- (your own lamp, on foot: N)
M.evening = require('beamngFishing/evening')         -- (the bank's sounds: waves, crickets, an owl)
M.company = require('beamngFishing/company')         -- (the others on a server, drawn; you, told to them)
M.sharing = require('beamngFishing/sharing')         -- (from hand to hand with them, their camp used)
M.session = require('beamngFishing/session')         -- (BeamMP: whether you're on one, and what goes to it)
M.swap = require('beamngFishing/swap')               -- (BeamMP: which copy of the mod runs, yours or the server's)

M.ADDON_ID = 'beamng-fishing'        -- the add-on's id in BeamNG.Earth's list (its Options tab)
M.SETTINGS_PATH = '/settings/beamngFishing/settings.json'
M.MENU_ROUTE = 'beamngFishingMenu'   -- ui/ui-vue/mods/beamngFishing/index.js registers it
M.PHONE_ROUTE = 'beamngFishingPhone' -- (the same)
M.HUD_APP = 'beamngFishingHud'
M.HUD_PLACEMENT = { bottom = '6px', left = '50%', width = '800px', height = '300px' }   -- (% places by ratio: centred)
M.HUD_OVER_CHAT = '66px'     -- (its bottom in BeamMP's layout: over the line you write in)
M.SLOTS = profile.SLOTS     -- the hotbar's slots (keys 1..8), laid out by the player (profile.hotbar, the tackle box's bag)
M.BANNER_S = 3              -- s a banner (a short message over the hotbar) stays
M.UI_FAST_S = 0.033         -- the HUD's update while a meter moves fast (the swing, the bite, the fight)
M.BLOCKED_GROUP = 'beamngFishingBlocked'
M.CAMERA_GROUP = 'beamngFishingCameras'
-- On foot the number keys are the hotbar's: the game's "camera 1..10" (the car's cameras: orbit, driver, ...) are
-- blocked meanwhile, or each key also switched the remembered car camera (and its transition jerked the view).
M.CAMERA_ACTIONS = { 'camera_1', 'camera_2', 'camera_3', 'camera_4', 'camera_5', 'camera_6', 'camera_7', 'camera_8',
  'camera_9', 'camera_10' }
M.CHARGE_S = 1.1            -- s of holding to a full swing; held on, it stays full (Q calls it off)
M.MAX_SPEED = 2.5           -- m/s: moving faster with the line out brings it in (or loses the fish) ...
M.BANK_M = 400              -- m over a water's level looked down from for ground its tile runs on under
M.BOAT_LOOK = 0.7           -- the mouse in the boat, times on foot: its camera turns 10 deg a unit, the walker's 7
M.MOVE_GRACE_S = 1.5        -- s ... after this long of it: a step or a stumble is forgiven, with a warning meanwhile
M.MOVE_CLICK_S = 0.25       -- s between the reel's clicks as line runs out while you walk off
M.NIBBLE_S = 0.35           -- s the float twitches on a nibble
M.HANG_LINE = 0.3           -- m of line between the rod's tip and a landed fish's mouth
M.HANG_GRACE_S = 10         -- s a landed fish hangs on the line before it can wriggle off the hook
M.SLIP_PER_S = 0.025        -- then the chance a second that it does (it drops: gone if over the water)
M.TURN_RATE = 0.0007        -- rad a mouse count, turning a held item (R + the mouse)
M.REACH_STEP = 0.1          -- m a notch of the wheel moves a held item nearer or farther
M.RESULT_S = 2.5            -- s a lost fish's message stays before the rod is ready again
M.UI_EVERY_S = 0.08         -- the HUD's update while the rod is out
M.FLOAT_HANG = 0.55         -- m of line between the tip and the float with the line in
M.RETRIEVE_SPEED = 1.6      -- m/s the float comes in while the button is held with no bite (as Sea of Thieves does)
M.RETRIEVE_IN_M = 3.5       -- m: wound this close, the line is in
-- m to the player's left a container is set down (from the tackle box, or bought), and how far round its middle the
-- ground is felt for (it's set on the highest)
M.BOX_SET = { cooler = { 1.0, 0.45 }, livewell = { 1.2, 0.5 }, freezer = { 1.4, 0.6 }, keepnet = { 1.3, 1.0 } }
M.CONDITIONS_S = 1.0        -- s between looks at the light on the water and the float's water (the bite wait follows)
M.REREAD_M = 8              -- m the float moves (drifting, wound in) before its water is read again
M.DARK = { 19.3, 5.2 }      -- hours: from the first to the second a lamp helps
M.LIT = 0.15                -- light on the water at night from which the HUD says it's lit
M.LURE_DEPTH = 0.12         -- m under the surface a lure runs while wound in ...
M.LURE_SINK = 0.35          -- ... m/s it flutters down when you stop ...
M.LURE_SINK_MAX = 0.6       -- ... to this deep at most
M.WAKE_S = 0.45             -- s between the small rings a lure being wound in leaves where the line enters the water
M.FLOAT_UP_M = 0.55         -- m up the line from a hooked fish the float rides
M.AGROUND_M = 0.05          -- m over the ground a fish drawn up on the bank slides
M.BANK_CHECK_S = 0.25       -- s between checks that a fish swinging off to the side is still over water
M.TACKLE_EYE = { bobber = 0.09, lure = 0.035, sinker = 0.028 }   -- m from a model's origin up to where the line ties on

-- The difficulties: the mean wait for a bite (s) and the time to strike (s). The tackle does the rest.
M.DIFFICULTY = {
  relaxed = { meanWait = 7, window = 1.8 },
  normal  = { meanWait = 9, window = 1.25 },
  hard    = { meanWait = 12, window = 0.85 },
}
M.DIFFICULTY_ORDER = { 'relaxed', 'normal', 'hard' }

-- road: life on the road (docs/trip/design.md), the whole of it; roadHard: easy, fair, hard; chosen: how to play was asked and answered (first.lua: no road before that);
-- each: asked anew at every start; riding: the map a road is on in, while it is (first.lua tells the Lua loaded anew from a map entered by it).
-- modCars: cars of the player's mods stand about as wrecks, now and then (trip/world.lua).
-- remoteShop: sell and buy in the tackle box anywhere, as before the markets (off: at a market's stall only); share: what others
-- on a server may do with what you put down (gift.LEVELS)
local cfg = { difficulty = 'normal', hints = true, sounds = true, mouseLook = true, hudAdded = {}, carries = 0,
  remoteShop = false, detector = true, share = 'fish and camp', road = true, roadHard = 'fair', modCars = true, each = true }
M.LEARN_CARRIES = 5         -- the first carries also show a tip at the crosshair (the cooler), then not
local st = { phase = 'off', t = 0 }
local anim = { pitch = 0.55, pitchV = 0, heading = nil }
local prof                     -- the profile (profile.lua), loaded on first use
local uiTimer, clock = 0, 0
local menuOpen, hudMounted = false, false
local mouseLocked = false      -- ours: the cursor hidden and the mouse turning the camera (to undo)
local menuActionActive = false -- the game's own menus (pause, radial) up: the mouse stays free
local maps = {}                -- our action maps pushed now: name -> true
local idleHudAt, aimAt, aimCache = -1, -1, nil
local bannerShown, bannerAt = nil, 0     -- (the banner on the HUD, and since when)
local filterSet, cameraFilterSet, camerasBlocked = false, false, false
local wheelAt = -1
local rand = math.random
local sendHud, sendProfile     -- (below)
local airTemp                  -- (below)
local freeCatch                -- (below)
local settingLock, relock = false, false   -- (setMouseLock at work; the engine let the mouse go: take it back)
local scouting = scout.new()   -- the water read round the player: the spots that show rises (scout.lua)
-- digging for worms (forage.lua): the spots dug out (game time), the dig going on; the bank looked at (ground:
-- { pos, ok, wait }, nil: none) and the last ground point asked about (bank: { pos, yes })
local dig = { spots = {}, active = false, t = 0, at = nil, stepAt = 0, hudAt = -1 }
local ground, bank, groundAt = nil, nil, -1
local gameT = 0             -- s of game time (stops when paused, the rod out or not): the dug spots' clock

------------------------------------------------------------------------------------------
-- small helpers

local function earth()
  local api = rawget(_G, 'beamngEarth_api')
  if api and api.version and api.version() == 1 then return api end
end

local function earthHas(name)
  local api = earth()
  return api and api.has and api.has(name) and api or nil
end

local function diff() return M.DIFFICULTY[cfg.difficulty] or M.DIFFICULTY.normal end

-- The time to strike a bite (s): longer with the rod in a rest (the time to get to it).
local function strikeWindow() return camp.strikeWindow(diff().window, st.rest ~= nil) * M.campsite.helps().window end

local function P()
  if M.purse then return M.purse end                   -- (a trip's own: trip/career.lua)
  if not prof then prof = profile.load() end
  return prof
end

local function save()
  if M.purse then M.trip.touch() return end            -- (kept with the trip, not in your profile's file)
  profile.save(P())
end

-- A message on screen: the HUD shows its own banners, the game's messages only stand in without it (or always=true).
local function message(text, seconds, always)
  if (always or not hudMounted) and ui_message then ui_message(text, seconds or 4, 'beamngFishing', 'phishing') end
end

local function hint(text, seconds)
  if cfg.hints then message(text, seconds or 6, true) end
end

local function imperial()
  return settings and settings.getValue and settings.getValue('uiUnitWeight') == 'lb'
end

local function weightText(kg)
  kg = tonumber(kg) or 0
  if imperial() then
    local lb = kg * 2.20462
    return lb < 1 and string.format('%d oz', math.floor(lb * 16 + 0.5)) or string.format('%.1f lb', lb)
  end
  return kg < 1 and string.format('%d g', math.floor(kg * 1000 + 0.5)) or string.format('%.2f kg', kg)
end
M.weightText = weightText
function M.weightRound(kg) return (weightText(kg):gsub('%.0+ ', ' ')) end    -- ('3 kg', not '3.00 kg')

local hourNow = require('beamngFishing/daytime').hour

local function paused()
  return simTimeAuthority and simTimeAuthority.getPause and simTimeAuthority.getPause() == true
end

-- The player: { veh, walking (on foot: the only way to fish), pos, speed }, or nil (the free camera).
local function player()
  local veh = getPlayerVehicle and getPlayerVehicle(0)
  if not veh then return nil end
  local model, speed = veh:getJBeamFilename(), veh:getVelocity():length()
  if model == boat.MODEL then                          -- (in the boat: as if standing with the eyes at its seat)
    local eye = boat.eye(veh)
    return { veh = veh, walking = true, boat = true, pos = eye - vec3(0, 0, 1.6), eye = eye, speed = speed }
  end
  -- (the walker's origin is at its middle, 0.6 m up; its eyes 0.8 m over that: measured in 0.41)
  local pos = veh:getPosition()
  return { veh = veh, walking = model == 'unicycle', pos = pos, eye = pos + vec3(0, 0, 0.8), speed = speed }
end

-- The camera's frame, and the hand: in first person (walking: the camera at the eyes) from the camera, else beside
-- the player (a camera pulled back from the walker).
local function viewFrame(p)
  local cam = rig.cameraFrame(core_camera.getPosition(), core_camera.getQuat())
  local hand = nil
  if not p.walking or (cam.pos - p.eye):length() > 0.9 then
    local f = vec3(cam.fwd.x, cam.fwd.y, 0)
    f = f:length() > 1e-3 and f:normalized() or vec3(0, 1, 0)
    local r = f:cross(vec3(0, 0, 1))
    hand = p.eye + r * M.company.HAND[1] + f * M.company.HAND[2] + vec3(0, 0, p.walking and M.company.HAND[3] or 0.6)
  end
  return cam, hand
end

-- The water at x, y deep enough to fish: { x, y, z, kind, depth, name }, or nil and why ('land', 'shallow').
local function probe(x, y)
  local w = water.surfaceAt({ x = x, y = y })
  if not w then return nil, 'land' end
  -- (looked for from a little above the water: a river's shape is often wider than its channel, so its edge lies
  -- under the bank: ground over the water there is land)
  local below = be and be.getSurfaceHeightBelow
  local ground = below and be:getSurfaceHeightBelow(vec3(x, y, w.z + 2))
  -- (none: the bank stands higher than that over the water, whose tile runs on under it)
  if below and not (ground and ground > -1e5) then
    local bank = be:getSurfaceHeightBelow(vec3(x, y, w.z + M.BANK_M))
    if bank and bank > w.z then return nil, 'land' end
  end
  local depth
  if ground and ground > -1e5 then depth = w.z - ground else depth = w.maxDepth or 10 end
  if w.maxDepth then depth = math.min(depth, w.maxDepth) end
  if depth < 0 then return nil, 'land' end
  if depth < water.MIN_DEPTH then return nil, 'shallow' end
  return { x = x, y = y, z = w.z, kind = w.kind, depth = depth, name = w.name }
end

local function groundZ(x, y, fromZ)
  local g = be and be.getSurfaceHeightBelow and be:getSurfaceHeightBelow(vec3(x, y, fromZ))
  if g and g > -1e5 then return g end
  return fromZ - 2
end

local function setPhase(phase)
  st.phase, st.t = phase, 0
  uiTimer = 0                                         -- the HUD hears of it at once
end

local function flatDir(from, to)
  local d = vec3(to.x - from.x, to.y - from.y, 0)
  if d:length() < 1e-3 then return nil end
  return d:normalized()
end

------------------------------------------------------------------------------------------
-- the input layers and the mouse

-- Push (on) or pop one of our action maps (core/input/actions/beamngFishing.json "actionMap"): above the game's normal
-- map (not above its First map: Esc stays the menu), and the keys it binds stop there (trapHandledEvents), so 1..9
-- don't also change the camera nor the mouse grab a node. top: above the 3D view too, which otherwise keeps the right
-- mouse button for its own look and never lets the keys have it.
local function setMap(name, on, top)
  on = on == true
  if (maps[name] or false) == on then return end
  maps[name] = on or nil
  if on then
    local push = top and rawget(_G, 'pushActionMapHighestPriority') or pushActionMap
    if push then pcall(push, name) end
    local am = scenetree.findObject and scenetree.findObject(name .. 'ActionMap')
    if am then pcall(function() am.trapHandledEvents = true end) end
  elseif popActionMap then
    pcall(popActionMap, name)
  end
end

-- The cursor hidden and the mouse turning the camera (on), or back as the game had it (off): what the engine does
-- for a held right button (GameViewportCtrl::onRightMouseDown): Canvas:hideAndLockCursor and the canvas taking the
-- mouse buttons itself (alwaysHandleMouseButtons), not the UI. Only on a change: locking again re-centres the mouse
-- mid-turn. (Canvas:isLocked is the editor's object lock, not the mouse's: it can't tell.)
local function setMouseLock(on)
  on = on == true
  if on == mouseLocked then return end
  local c = scenetree.findObject and scenetree.findObject('Canvas')
  if not c then return end
  settingLock = true
  if on then
    if c.hideAndLockCursor then pcall(c.hideAndLockCursor, c) end
    if c.setCursorVisible then pcall(c.setCursorVisible, c, false) end   -- (as client/canvas hideCursor does)
    pcall(c.setField, c, 'alwaysHandleMouseButtons', '', '1')
  else
    pcall(c.setField, c, 'alwaysHandleMouseButtons', '', '0')
    if c.showAndUnlockCursor then pcall(c.showAndUnlockCursor, c) end
    -- (it unlocks but leaves the cursor hidden: in the Esc menu there was no cursor to click with. Shown as the
    -- game's own client/canvas showCursor does)
    if c.setCursorVisible then pcall(c.setCursorVisible, c, true) end
  end
  settingLock = false
  mouseLocked = on
  -- the mouse's axes ours (look.lua) only while we hold the mouse: with it free (a menu, the tackle box) the game's
  -- own cursor needs them. (R + mouse, turning a held item, stays on top.)
  setMap('BeamNGFishingLook', on)
  if on and maps.BeamNGFishingRotate then
    setMap('BeamNGFishingRotate', false)
    setMap('BeamNGFishingRotate', true)
  end
end

-- The mouse turning the view on foot: our BeamNGFishingLook map takes the mouse's axes from the game's camera actions
-- (rotate_camera_hz_mouse, rotate_camera_vt_mouse) and gives the camera each event's own move (look.lua: the engine
-- reports a batch of events as a running total, a wild "acceleration" with a fast-polling mouse).
local looks = { x = look.new(), y = look.new() }
local function now() return (os.clockhp or os.clock)() end

function M.lookX(v, player)
  M.trip.touched()
  local m = look.step(looks.x, tonumber(v) or 0, now())
  if anim.boat then m = m * M.BOAT_LOOK end
  if m ~= 0 and core_camera and core_camera.rotate_yaw_relative then core_camera.rotate_yaw_relative(m, player) end
end

function M.lookY(v, player)
  M.trip.touched()
  local m = look.step(looks.y, tonumber(v) or 0, now())
  if anim.boat then m = m * M.BOAT_LOOK end
  if m ~= 0 and core_camera and core_camera.rotate_pitch_relative then core_camera.rotate_pitch_relative(-m, player) end
end

-- The engine tells of the mouse locked or let go. Its own right-button look (GameViewportCtrl) lets it go when the
-- button comes up, ours or not: taken back the next frame (onUpdate).
function M.onMouseLocked(locked)
  if settingLock then return end
  if not locked and mouseLocked then
    mouseLocked = false
    setMap('BeamNGFishingLook', false)                 -- (the mouse free: the game's again)
    relock = true
  end
end

-- What the mouse should do now: looking round whenever on foot, the rod out or away (unless turned off in the
-- settings); free otherwise (in a car, a menu, the game's pause or radial menu, the tackle box).
local function updateMouse()
  local p = getPlayerVehicle and getPlayerVehicle(0)
  local model = p and p:getJBeamFilename()
  local walking = model == 'unicycle' or model == boat.MODEL
  setMouseLock(cfg.mouseLook and walking and not menuOpen and not menuActionActive)
end

-- The node grabber (Ctrl + left mouse) and the vehicles' click triggers off while the rod is out: the left mouse is
-- the rod's (core_input_actionFilter, as career mode blocks actions).
local function setBlocked(on)
  local f = rawget(_G, 'core_input_actionFilter') or (extensions and extensions.core_input_actionFilter)
  if not (f and f.addAction) then return end
  if not filterSet and f.setGroup and f.createActionTemplate then
    pcall(function() f.setGroup(M.BLOCKED_GROUP, f.createActionTemplate({ 'nodegrabber', 'vehicleTriggers' })) end)
    filterSet = true
  end
  pcall(f.addAction, 0, M.BLOCKED_GROUP, on == true)
end

-- The handles of the game's doors and lids (their dot, their prompt, the left mouse): off with full hands, else on.
function M.handles(full)
  local vt = rawget(_G, 'core_vehicleTriggers')
  if not (vt and vt.state and vt.onMouseLocked) then return end
  local off = vt.state.mouseLocked == true
  if full and not off then
    pcall(vt.onMouseLocked, true)
    M.handlesOff = true
  elseif not full and off and (mouseLocked or M.handlesOff) then
    pcall(vt.onMouseLocked, false)
    M.handlesOff = nil
  end
end

-- The car's camera keys off while walking (M.CAMERA_ACTIONS), back on in a vehicle.
local function setCamerasBlocked(on)
  on = on == true
  if on == camerasBlocked then return end
  local f = rawget(_G, 'core_input_actionFilter') or (extensions and extensions.core_input_actionFilter)
  if not (f and f.addAction) then return end
  if not cameraFilterSet and f.setGroup then
    pcall(f.setGroup, M.CAMERA_GROUP, M.CAMERA_ACTIONS)
    cameraFilterSet = true
  end
  camerasBlocked = on
  pcall(f.addAction, 0, M.CAMERA_GROUP, on)
end

------------------------------------------------------------------------------------------
-- settings (here, or BeamNG.Earth's Options tab for the add-on)

local function saveSettings() pcall(jsonWriteFile, M.SETTINGS_PATH, cfg, true) end

local function applyOptions(values)
  if type(values) ~= 'table' then return end
  if M.DIFFICULTY[values.difficulty] then cfg.difficulty = values.difficulty end
  if type(values.hints) == 'boolean' then cfg.hints = values.hints end
  if type(values.sounds) == 'boolean' then cfg.sounds = values.sounds end
  if type(values.modCars) == 'boolean' then cfg.modCars = values.modCars end
  if type(values.mouseLook) == 'boolean' then cfg.mouseLook = values.mouseLook end
  if type(values.remoteShop) == 'boolean' then cfg.remoteShop = values.remoteShop end
  if type(values.detector) == 'boolean' then cfg.detector = values.detector end
  if type(values.road) == 'boolean' then cfg.road = values.road end
  if type(values.chosen) == 'boolean' then cfg.chosen = values.chosen end
  if type(values.each) == 'boolean' then cfg.each = values.each end
  if type(values.riding) == 'string' then cfg.riding = values.riding end
  if values.shownHint == true then cfg.shownHint = true end
  if values.roadHard == 'easy' or values.roadHard == 'fair' or values.roadHard == 'hard' then cfg.roadHard = values.roadHard end
  if type(values.share) == 'string' then cfg.share = M.sharing.level(values.share) end
  if type(values.hudAdded) == 'table' then cfg.hudAdded = values.hudAdded end
  if tonumber(values.carries) then cfg.carries = tonumber(values.carries) end
  sfx.enabled = cfg.sounds
end

local function loadSettings()
  local ok, data = pcall(jsonReadFile, M.SETTINGS_PATH)
  if ok then applyOptions(data) end
end

function M.setDifficulty(name)
  if not M.DIFFICULTY[name] then return false end
  cfg.difficulty = name
  saveSettings()
  message('Fishing difficulty: ' .. name, 3, true)
  if sendHud then sendHud() end
  return true
end

function M.cycleDifficulty()
  for i, name in ipairs(M.DIFFICULTY_ORDER) do
    if name == cfg.difficulty then return M.setDifficulty(M.DIFFICULTY_ORDER[i % #M.DIFFICULTY_ORDER + 1]) end
  end
  return M.setDifficulty('normal')
end

function M.setOption(key, value)
  if key == 'hints' or key == 'sounds' or key == 'detector' or key == 'mouseLook' or key == 'remoteShop' or key == 'modCars' or key == 'each' then
    cfg[key] = value == true
    sfx.enabled = cfg.sounds
    saveSettings()
    if key == 'mouseLook' and not cfg.mouseLook then setMouseLock(false) end
  elseif key == 'difficulty' then
    M.setDifficulty(value)
  elseif key == 'road' then
    cfg.road, cfg.chosen = value == true, true
    saveSettings()
    M.trip.switched(cfg.road)
  elseif key == 'roadHard' and (value == 'easy' or value == 'fair' or value == 'hard') then
    cfg.roadHard = value
    saveSettings()
    local c = M.trip.area('career')
    if c and c.choice then M.trip.setHow(c.choice(value)) end
  elseif key == 'share' then
    cfg.share = M.sharing.level(value)
    saveSettings()
  end
  if sendProfile then sendProfile() end
end

-- The HUD app put in the player's current layout, once per layout (taken out again, it stays out).
local function ensureHud()
  local la = rawget(_G, 'ui_appLayouts') or (extensions and extensions.ui_appLayouts)
  if not (la and la.getCurrentLayout and la.addApp) then return end
  local ok, cur = pcall(la.getCurrentLayout)
  if not ok or type(cur) ~= 'table' or type(cur.filename) ~= 'string' then return end
  for _, a in ipairs(type(cur.apps) == 'table' and cur.apps or {}) do
    if a.appName == M.HUD_APP then return end
  end
  if cfg.hudAdded[cur.filename] then return end
  local at = {}
  for k, v in pairs(M.HUD_PLACEMENT) do at[k] = v end
  if cur.type == 'beammp' then at.bottom = M.HUD_OVER_CHAT end
  local ok2, added = pcall(la.addApp, cur.filename, M.HUD_APP, at)
  if ok2 and added then
    cfg.hudAdded[cur.filename] = true
    saveSettings()
    -- (it's in the file now; the one on the screen is another table, read before: put on anew, or the bar comes only after the next load)
    if la.setCurrentLayout then pcall(la.setCurrentLayout, cur.filename) end
    local apps = rawget(_G, 'ui_apps') or (extensions and extensions.ui_apps)
    if apps and apps.notifyLayoutsChanged then pcall(apps.notifyLayoutsChanged) end
  end
end

-- On your feet the bar is there, not only once the rod is out (BeamNG.Earth has a layout of its own: the bar was missing on it). Looked for 1 s after you got out, and 8 s later once more: a map may put
-- its layout on a little late.
local afoot = {}                -- { on = you're on foot, at = when it's looked for, again = and once more }
function M.barThere(on)
  if on ~= afoot.on then afoot.on, afoot.at, afoot.again = on, on and clock + 1 or nil, true end
  if afoot.at and clock >= afoot.at then
    ensureHud()
    afoot.at, afoot.again = afoot.again and clock + 8 or nil, false
  end
end

------------------------------------------------------------------------------------------
-- where the containers are

-- The container of a kind (nil: any of them) in the world nearest to pos: its item id, its distance (m) and the way to
-- it (a vec3), or nil.
local function nearestBox(pos, kind)
  local best, bestD, bestV
  for id, it in pairs(items.all()) do
    if it.kind == kind or (kind == nil and containers.isBox(it.kind)) then
      local f = items.frame(id)
      local v = f and f.centre - pos
      if v and (not bestD or v:length() < bestD) then best, bestD, bestV = id, v:length(), v end
    end
  end
  return best, bestD, bestV
end

-- A container (kind nil: any) in the world within that of pos (an item id), or nil.
local function nearBox(pos, within, kind)
  local id, d = nearestBox(pos, kind)
  if id and d < (within or 30) then return id end
end

local function imperialLength()
  return settings and settings.getValue and settings.getValue('uiUnitLength') == 'imperial'
end

-- (a container's name, lower case: the cooler's by its level)
local function boxName(kind) return profile.boxSpec(P(), kind).name:lower() end

-- Where your container of a kind is from pos, in words ('Cooler: 230 m north-east'), and its
-- distance (m) and compass point; nil if it isn't in the world. In a car: that car's place, and outing.boxInCar's
-- (no distance when the car isn't on this map).
local function boxWhere(pos, kind)
  kind = kind or 'cooler'
  local id, d, v = nearestBox(pos, kind)
  local name = kind == 'cooler' and 'cooler' or boxName(kind)
  if not id then
    local c = outing.boxInCar(kind, pos)
    if not c then return nil end
    if not c.veh then return string.format('%s: in the %s, not on this map', name:gsub('^%l', string.upper), c.name), nil, nil, c end
    return locate.where(string.format('%s, in the %s', name, c.name), c.v.x, c.v.y, imperialLength()), c.dist,
      locate.compass(c.v.x, c.v.y), c
  end
  return locate.where(name, v.x, v.y, imperialLength()), d, locate.compass(v.x, v.y)
end

local function coolerWhere(pos) return boxWhere(pos, 'cooler') end

-- A container's thing in the world made as heavy as it is now (its catch, its ice).
local function weighBox(kind)
  local pr = P()
  for id, it in pairs(items.all()) do
    if it.kind == kind then items.setMass(id, profile.boxMass(pr, kind)) end
  end
end

------------------------------------------------------------------------------------------
-- the markets (market.lua's rules, stalls.lua's stalls): the catch is sold and tackle bought at a stall, on foot
-- within MARKET_RADIUS of it ('at' a market); out in the field the tackle box only shows the cooler, and where the
-- nearest market is. cfg.remoteShop: anywhere, as before; a level with no roads for a stall: anywhere too.

local mk = { at = nil, site = nil, dist = nil, dx = 0, dy = 0, checkAt = 0, acc = 0 }

-- Where you are as a market's rules want it: { x, y } and on BeamNG.Earth { lat, lon } too.
local function hereSpot(pos)
  if not pos then return nil end
  local spot = { x = pos.x, y = pos.y }
  local api = earthHas('transform')
  if api then spot.lat, spot.lon = api.toGeo(pos.x, pos.y, pos.z) end
  return spot
end

-- Can you sell and buy now (trade.lua): 'market' (at one), 'remote' (the setting), 'pump' (at a petrol pump, on the road), 'none' (no market
-- can be on this level), or nil (in the field).
local function shopHow()
  if mk.at then return 'market' end
  if cfg.remoteShop then return 'remote' end
  local road = M.trip.active() and M.trip.area('career')
  if road and road.atPump and road.atPump() then return 'pump' end
  if not stalls.available() then return 'none' end
  return nil
end

-- A market's orders today and how many fish each has had.
local function ordersAt(site)
  local ms = market.state(P())
  local day = site.event and 0 or ms.day               -- (an event's stand asks for the same till it's over)
  local orders = market.orders(site, day)
  return orders, market.progress(ms, site, day, orders)
end

-- km from where a catch was made to a market (nil: not known, another level).
local function kmFrom(c, site)
  if type(c.at) ~= 'table' or not site then return nil end
  if site.lat then
    return c.at.lat and market.distKm(c.at, { lat = site.slat or site.lat, lon = site.slon or site.lon }) or nil
  end
  if c.level and getCurrentLevelIdentifier and c.level ~= getCurrentLevelIdentifier() then return nil end
  return market.distKm(c.at, { x = site.x, y = site.y })
end

-- Is a container (kind) at the stall: carried or set down within SELL_RADIUS of it? Without physical items (they
-- can't spawn) it's always with you. Also how far it is (m), when it's out.
local function boxAtStall(stall, kind)
  if not items.canSpawn() or pockets.get(P(), kind) then return true end
  if outing.boxParked(kind, function(at) return stalls.distTo(stall.site, at) end) then return true, 0 end
  local best                                           -- (from its stand, or its building's walls)
  for id, it in pairs(items.all()) do
    local f = it.kind == kind and items.frame(id)
    local d = f and stalls.distTo(stall.site, f.centre)
    if d and (not best or d < best) then best = d end
  end
  return best ~= nil and best <= market.SELL_RADIUS, best
end

-- The loose fish (and junk) at the stall, lying there or in your hands: { { id, c } ... }.
local function looseAt(stall)
  local out = {}
  for id, it in pairs(items.all()) do
    if it.kind == 'fish' and not it.hanging then
      local f = items.frame(id)
      local d = f and stalls.distTo(stall.site, f.centre)
      if d and d <= market.SELL_RADIUS then out[#out + 1] = { id = id, c = it.data } end
    end
  end
  table.sort(out, function(a, b) return a.id < b.id end)
  return out
end

-- What can be sold now, priced: { { src = <a container's kind>, index, c, q } | { src = 'item', id, c, q } | { src =
-- 'car', id, key, index, c, q } (loose in a car parked there) ... } (q:
-- market.quote). At a market: what's in each container at the stall, and the loose fish there, the day's orders filled
-- in turn; remote: the catch within reach (bag.lua's) at the plain price; a pump buys none.
local function sellables()
  local p, out = P(), {}
  local how = shopHow()
  local stall = mk.at and stalls.stallOf(mk.at)
  if how == 'market' and stall then
    local list = {}
    for _, kind in ipairs(containers.KINDS) do
      local catch = profile.contents(p, kind)
      if #catch > 0 and boxAtStall(stall, kind) then
        for i, c in ipairs(catch) do out[#out + 1] = { src = kind, index = i, c = c } list[#list + 1] = c end
      end
    end
    for _, f in ipairs(outing.fishParked(function(at) return stalls.distTo(stall.site, at) end)) do
      out[#out + 1] = f
      list[#list + 1] = f.c
    end
    for _, l in ipairs(looseAt(stall)) do out[#out + 1] = { src = 'item', id = l.id, c = l.c } list[#list + 1] = l.c end
    for _, e in ipairs(pockets.fish(p)) do
      out[#out + 1] = { src = 'pack', id = 'pack:' .. e.id, index = e.id, c = e.t.c }
      list[#list + 1] = e.t.c
    end
    local orders, got = ordersAt(mk.at)
    local site = mk.at
    local qs = market.quoteAll(list, function(c) return kmFrom(c, site) end, orders, got)
    for k, s in ipairs(out) do s.q = qs[k] end
  elseif M.trade.takes('fish', how) then
    out = bag.catches()
    for _, s in ipairs(out) do s.q = market.quote(s.c, nil) end
  end
  return out
end

-- Sell one (a sellables entry): its money, or nil. Priced again alone, so it takes an order still open.
local function sellOne(s)
  local p = P()
  local q = s.q
  if mk.at then
    local orders, got = ordersAt(mk.at)
    q = market.quoteAll({ s.c }, function(c) return kmFrom(c, mk.at) end, orders, got)[1]
  end
  local v
  if s.src == 'item' then
    if items.get(s.id) then
      items.remove(s.id)
      st.lookItem = st.lookItem ~= s.id and st.lookItem or nil
      v = profile.earn(p, q.price)
    end
  elseif s.src == 'car' then
    if outing.takeFish(s.key, s.index, s.c) then v = profile.earn(p, q.price) end
  elseif s.src == 'pack' then
    if pockets.take(p, s.index) then v = profile.earn(p, q.price) end
  else
    v = profile.sell(p, s.index, s.src, q.price)
    if v then weighBox(s.src) end                      -- (the container lighter by it)
  end
  if v and q.order and mk.at then
    local _, got = ordersAt(mk.at)
    got[q.order] = (got[q.order] or 0) + 1
  end
  if v then outing.sold(s.c, q) end
  return v
end

-- (the HUD and the tackle box: the market you're at, or the nearest, and the way there)
local function marketBrief()
  local site = mk.at or mk.site
  if not site then return nil end
  return { at = mk.at ~= nil, name = site.name, label = site.label, town = site.town,
    where = (not mk.at and mk.dist) and market.where(mk.dist, mk.dx, mk.dy) or nil }
end

-- A market near where you are (or fish): known, or found (core's land() and the tackle box ask).
local function findMarket(pos, kinds)
  local spot = hereSpot(pos)
  if spot then pcall(stalls.need, spot, kinds) end
end

-- A few times a second: the day (the orders change at midnight), BeamNG.Earth's stalls put on their roads and
-- shown, the nearest market, and whether you're at one (on foot by its stall; a car or a teleport ends it).
local function updateMarket(dtSim, dtReal, walker, walking)
  mk.acc = mk.acc + (dtSim or 0)
  mk.checkAt = mk.checkAt - (dtReal or 0)
  if mk.checkAt > 0 then return end
  mk.checkAt = 0.25
  local pr = P()
  if market.tick(market.state(pr), hourNow(), mk.acc) then
    save()
    if menuOpen then sendProfile() end
  end
  local pos = walker and walker.pos
  if pos then pcall(stalls.update, mk.acc, walker) end
  mk.acc = 0
  local site, d, dx, dy, stall
  if pos then site, d, dx, dy, stall = stalls.nearest(pos) end
  mk.site, mk.dist, mk.dx, mk.dy = site, d, dx or 0, dy or 0
  local at = (walking and stall and d and d <= market.MARKET_RADIUS) and site or nil
  if at ~= mk.at then
    mk.at = at
    if at then at.seen = os.time() end                 -- (no word on arriving: the stall's card says it, looked at)
    if menuOpen then sendProfile() end
    if sendHud then sendHud(walker) end
  end
end

------------------------------------------------------------------------------------------
-- the line in the water

-- BeamNG.Earth moves its origin under the player: the spot is kept as lat / lon too and found again after a rebase.
local function rememberGeo(spot)
  local api = earthHas('transform')
  if api then
    local lat, lon, h = api.toGeo(spot.x, spot.y, spot.z)
    spot.lat, spot.lon, spot.h = lat, lon, h
  end
end

-- (lat, tempC: the climate, BeamNG.Earth's only; quality: the water read; light: on the water at night; a bottom rig
-- fishes better the deeper it lies: tackle.forDepth)
local function biteCtx()
  return { hour = hourNow(), rain = st.rain, depth = st.spot.depth, kind = st.spot.kind,
    bait = tackle.forDepth(profile.bait(P()), st.spot.depth), lat = st.spot.lat, tempC = st.tempC,
    quality = st.spot.quality, light = st.light, event = M.events.effect(st.spot) }
end

local function scheduleBite()
  local ctx = biteCtx()
  st.wait = species.biteWait(ctx, diff().meanWait, rand) * M.campsite.helps().wait
  st.waitAct = species.activity(ctx)                  -- (the wait shortens or stretches as that changes)
  st.nibbles = math.floor(rand() * 3)                 -- 0..2 twitches before the real thing
  if profile.bait(P()).lure then st.nibbles = 0 end   -- (a predator doesn't nibble a lure: it strikes)
  if st.rest then st.nibbles = math.max(st.nibbles, camp.REST_NIBBLES) end   -- (the bell's warning ting)
end

-- The moving-off warning over (stopped in time, or the line is in): its time and its banner gone.
local function endMoveWarn()
  if st.moveT and st.banner == st.moveWarn then st.banner = nil end
  st.moveT, st.moveWarn = nil, nil
end

local function clearLine()
  st.spot, st.fight, st.fish, st.flight, st.landing, st.reeling, st.fishPos, st.jump = nil, nil, nil, nil, nil, false,
    nil, nil
  endMoveWarn()
  st.drift, st.light, st.lightBy = nil, nil, nil
  st.term, st.pauseT, st.pullT, st.rodOff = nil, nil, nil, nil
  st.lineLen, st.towV, st.trolling, st.towCheck, st.towOk = nil, nil, nil, nil, nil
  anim.heading, anim.lureDepth = nil, nil
  M.angler.unhooked()
end

-- How good the water is at x, y (scout.quality: its depth and what lies round it), and the probe there; nil on land.
local function readWater(x, y, spot)
  spot = spot or probe(x, y)
  if not spot then return nil end
  local around = {}
  for i, d in ipairs({ { 1, 0 }, { 0, 1 }, { -1, 0 }, { 0, -1 } }) do
    local s = probe(x + d[1] * scout.RING_M, y + d[2] * scout.RING_M)
    around[i] = s and s.depth or false
  end
  return scout.quality(spot.depth, around), spot
end

-- The light on the water at the float by night (lights.lua), or nil by day (it makes no difference then).
local function lightOn(s)
  if species.dayPart(hourNow()) ~= 'night' then return nil end
  return lights.at(vec3(s.x, s.y, s.z))
end

local function reelIn(text)
  clearLine()
  setPhase('ready')
  if text then message(text, 3) end
end

local function lose(text, lineLost)
  local p = P()
  profile.lost(p)
  if lineLost then
    local b = profile.bait(p)
    if b.durable then profile.useBait(p, true) end      -- the lure went with the line
  end
  save()
  st.result = { lost = true, text = text }
  clearLine()
  setPhase('result')
  message(text, 4)
end

-- The fish is in: held up, into the cooler and the journal.
local function land()
  local fish, p, api = st.fish, P(), earthHas('place')
  local c = { id = fish.id, name = fish.name, kg = fish.kg, gold = fish.gold, trophy = fish.trophy, junk = fish.junk,
    value = fish.value, tier = fish.tier, time = os.time(), water = st.spot and st.spot.kind,
    level = getCurrentLevelIdentifier and getCurrentLevelIdentifier() or nil }
  if st.spot then                                      -- (where it was caught: a market far from it pays more)
    c.at = { x = st.spot.x, y = st.spot.y, lat = st.spot.lat, lon = st.spot.lon }
    findMarket(vec3(st.spot.x, st.spot.y, st.spot.z), c.water and { [c.water] = true } or nil)
  end
  local place = api and api.place()
  if place then
    local parts = {}
    for _, k in ipairs({ 'place', 'region', 'country' }) do if place[k] then parts[#parts + 1] = place[k] end end
    c.place = table.concat(parts, ', ')
  end
  -- where (the spot log, spots.lua): lat / lon on BeamNG.Earth (its x, y move with the origin), else the level's x, y
  local s = st.spot
  if s and s.lat then c.lat, c.lon = s.lat, s.lon
  elseif s then c.x, c.y = math.floor(s.x * 10 + 0.5) / 10, math.floor(s.y * 10 + 0.5) / 10 end
  local r = profile.recordCatch(p, c)
  save()
  c.len = fish.len
  freshness.start(c)                                   -- (alive: it weakens out of the water, dies, spoils)
  st.catchRecord = c
  -- (its value: what it fetches now, as the cooler shows it: alive, a quarter more)
  st.catch = { id = fish.id, name = fish.name, weight = weightText(fish.kg), value = freshness.price(c),
    gold = fish.gold, trophy = fish.trophy == true, junk = fish.junk, tier = fish.tier, new = r.new, best = r.best,
    stored = true, len = fish.len }
  local dry = st.fight and st.fight.aground             -- (drawn up on the bank: no splash as it's lifted)
  st.fight, st.reeling, st.jump = nil, false, nil
  setPhase('landing')
  -- on the line under the tip as the physical fish (a soft body: it hangs, swings, bends and thrashes); nil if the
  -- items can't spawn (then it's drawn: onPreRender)
  local hook = st.tip and (st.tip - vec3(0, 0, M.HANG_LINE + 0.2))
    or (core_camera.getPosition() + core_camera.getForward() * 1.5)
  local fwd = core_camera.getForward()
  st.hangItem = items.spawn('fish', c, hook, vec3(fwd.x, fwd.y, 0))
  if st.hangItem then items.get(st.hangItem).hanging = true end
  if not dry then sfx.play('splash', 0.8) end
  sfx.play((fish.gold or fish.trophy) and 'gold' or 'catch')
  local note = fish.trophy and ' · trophy' or (r.best and ' · personal best' or (r.new and ' · new species' or ''))
  local text = fish.junk and string.format('Junk: %s %s', fish.name:find('^[AEIOU]') and 'an' or 'a', fish.name:lower())
    or string.format('%s%s: %s, $%d%s', fish.gold and 'Golden ' or '', fish.name, weightText(fish.kg), st.catch.value,
      note)
  message(text, 5)
  if not fish.junk then outing.caught(st.how) end      -- (the goals it meets)
  M.events.caught(c, c.at)                             -- (a contest it counts in, a tag it wears)
end

-- A container set down at the player's feet, as heavy as what's in it: on the ground, upright, as high as the ground
-- under its corners (on a slope it isn't spawned into the hill). Its item id, or nil.
local function boxAtFeet(p, kind)
  local cam = rig.cameraFrame(core_camera.getPosition(), core_camera.getQuat())
  local f = vec3(cam.fwd.x, cam.fwd.y, 0)
  f = f:length() > 1e-3 and f:normalized() or vec3(0, 1, 0)
  local side = f:cross(vec3(0, 0, 1))
  if p.boat then                                       -- (in the boat: over its deck, where it's set down)
    return items.spawn(kind, { mass = profile.boxMass(P(), kind) }, p.pos + f * 0.8 + vec3(0, 0, 1.1), side)
  end
  local set = M.BOX_SET[kind] or M.BOX_SET.cooler
  local at = p.pos - side * set[1] + f * 0.9
  local top, r = -math.huge, set[2]
  for _, d in ipairs({ { 0, 0 }, { r, r }, { -r, r }, { r, -r }, { -r, -r } }) do
    top = math.max(top, groundZ(at.x + d[1], at.y + d[2], p.pos.z + 2))
  end
  -- (the keepnet, two metres long, lies alongside you)
  return items.spawn(kind, { mass = profile.boxMass(P(), kind) }, vec3(at.x, at.y, top + 0.04),
    kind == 'keepnet' and f or side)
end

-- The tackle box's "Set it down": a container of yours (kind; nil: the cooler) at the player's feet when it isn't in
-- the world. One that's out is never moved (it may be in the car's boot): the player is told where it is instead,
-- and offered recoverBox when it's far. Its item id, or nil and why.
function M.bringBox(kind)
  kind = kind or 'cooler'
  local p = player()
  if not (p and p.walking) then return nil, 'On foot only: get out (F)' end
  if not (containers.isBox(kind) and profile.owns(P(), kind)) then return nil, 'Not yours' end
  local where, _, _, car = boxWhere(p.pos, kind)
  if car and not car.veh then                          -- (packed in a car that isn't here: out of it)
    local ok, why = outing.carOut(car.key, car.i)
    return ok or nil, why
  end
  if where then return nil, where end
  local id = boxAtFeet(p, kind)
  if id then pockets.take(P(), kind) end               -- (out of your backpack)
  return id, not id and "Can't be put down here" or nil
end

function M.bringCooler() return M.bringBox('cooler') end

-- A container left far behind (over locate.RECOVER_M) brought to the player's feet, for locate.RECOVER_PRICE: the
-- one way it moves without being carried, and only when the player asks and pays. Its contents are the profile's, so
-- they come with it. true, or false and why.
function M.recoverBox(kind)
  kind = kind or 'cooler'
  local p = player()
  if not (p and p.walking) then return false, 'On foot only: get out (F)' end
  local old, d = nearestBox(p.pos, kind)
  local car = not old and outing.boxInCar(kind, p.pos)
  if car and car.veh then d = car.dist end
  if not d then return false, 'Nothing to recover' end
  local pr = P()
  local ok, why = locate.canRecover(d, pr.money)
  if not ok then return false, why end
  if old and items.carried() == old then items.drop() end
  if not boxAtFeet(p, kind) then return false, "Can't be put down here" end
  if old then items.remove(old) else outing.takeBox(car) end
  pr.money = pr.money - locate.RECOVER_PRICE
  return true
end

function M.recoverCooler() return M.recoverBox('cooler') end

-- The catch off the line as a physical thing. how: 'hand' (taken off the hook into your hands: it's spawned there),
-- 'slip' (it wriggled off), 'release' (let go: Q), 'stow' (the rod put away with it on): those fall from where it
-- hung, and are gone if that's over the water. Its item id, or nil: the items can't spawn (into the cooler then).
freeCatch = function(how)
  local c = st.catchRecord
  if not c then return nil end
  local hung = st.hangItem and items.get(st.hangItem) and st.hangItem
  st.hangItem = nil
  if hung then                                         -- (the physical fish on the line: let go, or into the hands)
    st.catch, st.fish, st.spot, st.catchRecord, st.hang, st.hangPos = nil, nil, nil, nil, nil, nil
    setPhase('ready')
    items.get(hung).released = how == 'release' or nil
    if how ~= 'hand' then
      items.letGo(hung)
      sfx.play('flap', 0.7)
    end
    if sendHud then sendHud() end
    return hung
  end
  local cam = rig.cameraFrame(core_camera.getPosition(), core_camera.getQuat())
  local f = vec3(cam.fwd.x, cam.fwd.y, 0)
  f = f:length() > 1e-3 and f:normalized() or vec3(0, 1, 0)
  local at = st.hangPos
  if how == 'hand' or not at then at = items.holdPoint(cam.pos, cam.fwd, items.HOLD_DIST) end
  st.catch, st.fish, st.spot, st.catchRecord, st.hang, st.hangPos = nil, nil, nil, nil, nil, nil
  setPhase('ready')
  local id = items.spawn('fish', c, at, f)
  if not id then
    if profile.storeCatch(P(), c, 'cooler', true) then save() end   -- (no physical fish: in, whatever its size)
  else
    items.get(id).released = how == 'release' or nil
    if how ~= 'hand' then sfx.play('flap', 0.7) end
  end
  if sendHud then sendHud() end
  return id
end

-- The items' news: a fish got back into the water, or a fish or a bag of ice went into a container (where: its item;
-- false: it doesn't fit, it stays).
-- (why something didn't go into a container)
function M.storeWord(why, bname)
  return (why == 'big' and string.format('Too big for the %s', bname))
    or (why == 'noice' and string.format("Can't put ice in the %s", bname))
    or (why == 'none' and 'Not yours')
    or string.format('No room in the %s', bname)
end

local function onItemEvent(name, it, where)
  local c = it.data
  if name == 'escaped' then
    if not it.released then
      profile.lost(P())
      save()
    end
    if type(where) == 'cdata' or type(where) == 'table' then visuals.effect('splash', vec3(where), 0.5) end
    sfx.play('splash', 0.8)
    st.banner = (c.name or 'Fish') .. (it.released and ' released' or ' escaped')
    message(st.banner .. '.', 3)
  elseif name == 'stored' then
    if it.promised then return false end               -- (on its way to somebody else)
    local box = where and items.get(where)
    local kind = box and box.kind or 'cooler'
    local bname = boxName(kind)
    local ok, why
    if it.kind == 'ice' then ok, why = profile.addIce(P(), kind, c.key)
    else ok, why = profile.storeCatch(P(), c, kind) end
    if not ok then
      st.banner = M.storeWord(why, bname)
      sfx.play('fail')
      if sendHud then sendHud() end
      return false
    end
    save()
    if where then items.setMass(where, profile.boxMass(P(), kind)) end
    if it.kind == 'ice' then
      sfx.play('tick')
      st.banner = 'Ice in the ' .. bname
    elseif c.junk then
      sfx.play('tick')
      st.banner = 'Junk in the ' .. bname .. ' · low value'
    else
      sfx.play('catch', 0.6)
      st.banner = (c.name or 'Fish') .. ' in the ' .. bname
        .. (containers.keepsAlive(profile.boxSpec(P(), kind), items.wet(where)) and (c.alive or 0) > 0
          and ': alive' or '')
    end
    outing.note(it.kind == 'ice' and 'ice' or (kind == 'cooler' and not c.junk and 'cooler') or nil)
  end
  if sendHud then sendHud() end
end

local function strike()
  local p = player()
  local spot = st.spot
  local d = p and math.sqrt((spot.x - p.pos.x) ^ 2 + (spot.y - p.pos.y) ^ 2) or 15
  local pr = P()
  st.fish = species.pick(biteCtx(), rand)
  -- (how it was caught, for the goals)
  st.how = { afloat = p ~= nil and p.boat == true, troll = st.trolling == true, lure = profile.bait(pr).lure == true,
    rest = st.fromRest == true, night = species.dayPart(hourNow()) == 'night' }
  profile.useBait(pr)
  if not st.fish then reelIn('No fish here') return end
  local gt = profile.setup(pr)                         -- (the rod and the reel on it)
  st.fight = fight.new(st.fish, math.max(fight.LAND_M + 1, d), rand, { strength = gt.strength * M.campsite.helps().line,
    tire = M.campsite.helps().tire, reelSpeed = gt.speed, stick = gt.stick, give = gt.give,
    lineMax = gt.line, drag = profile.dragOf(pr, gt.rod.id) or fight.DRAG })   -- (the drag as last set on this rod)
  st.fishPos = vec3(spot.x, spot.y, spot.z - 0.35)
  M.angler.hooked(spot)
  st.lastDist, st.jump = nil, nil
  anim.pitchV = anim.pitchV + 9                       -- the hook set: a yank up
  setPhase('hooked')
  sfx.play('splash', 0.7)
  visuals.effect('splash', vec3(spot.x, spot.y, spot.z), 0.6)
  if not hudMounted then message('Fish on! Hold the left mouse button to reel, let go when the fish runs.', 3) end
end

local function cast(power)
  local p = player()
  if not p then reelIn() return end
  local rod = profile.setup(P())
  local cam, hand = viewFrame(p)
  local from = hand or cam.pos
  local f = vec3(cam.fwd.x, cam.fwd.y, 0)
  f = f:length() > 1e-3 and f:normalized() or vec3(0, 1, 0)
  local dist = rod.cast * (0.2 + 0.8 * power)
  local x, y = from.x + f.x * dist, from.y + f.y * dist
  local spot, why = probe(x, y)
  if spot then rememberGeo(spot) end                  -- (a rebase during the flight keeps it)
  st.flight = { from = st.tip or from, to = vec3(x, y, spot and spot.z or groundZ(x, y, from.z + 5)),
    time = 0.45 + dist / 45, dist = dist }
  st.landing, st.why = spot, why
  st.term = tackle.terminal(profile.bait(P()))         -- (what is on the line, kept: the last bait can go on a bite)
  setPhase('flying')
  anim.pitchV = anim.pitchV - 14                       -- the whip forward
  sfx.play('cast', 0.6 + 0.4 * power, 0.9 + 0.2 * power)
end

------------------------------------------------------------------------------------------
-- input (core/input/actions/beamngFishing.json)

-- The rod put away: what was on the line lost, the models gone, the mouse free. (text: said why, when not asked)
local function stowRod(text)
  if st.phase == 'off' then return end
  st.rest, st.takeHeld = nil, nil                      -- (out of its rest too)
  if st.phase == 'hooked' then profile.lost(P()) save() end
  if st.phase == 'landing' then freeCatch('stow') end
  clearLine()
  setPhase('off')
  visuals.clear()
  setMap('BeamNGFishingRod', false)
  setBlocked(false)
  updateMouse()                                        -- (still looking round on foot)
  sfx.play('tick')
  if text then message(text, 3, true) end
  if sendHud then sendHud() end
end

local function rodOut()
  local p = player()
  if not (p and p.walking) then message('On foot only: get out (F)', 4, true) return end
  water.scan(clock, true, p.pos)
  P()
  setPhase('ready')
  anim.pitch, anim.pitchV = -0.6, 3                    -- comes up into view
  st.rain = nil
  ensureHud()
  setMap('BeamNGFishingRod', true)
  setBlocked(true)
  updateMouse()
  sfx.play('tick')
  if water.count() == 0 then
    hint('No water on this map', 5)
  elseif not cfg.shownHint then
    cfg.shownHint = true
    saveSettings()
    hint('Face the water. Hold the left mouse button to swing, let go to cast. Click when a fish bites.', 6)
  end
end

------------------------------------------------------------------------------------------
-- the rod in a bank stick (camp.lua): st.rest = { id (the stick's item), rod (which rod) }

-- The stick's top (its fork, where the rod lies) and its up, from its frame.
local function restTop(f)
  local up = f.z and f.z:length() > 1e-4 and f.z:normalized() or vec3(0, 0, 1)
  return f.centre + up * ((f.z and f.z:length() or 0.9) * 0.5), up
end

-- How far the player (p) is from the rod in its rest (m, level), or nil.
local function restDist(p)
  local f = st.rest and items.frame(st.rest.id)
  if not (f and p) then return nil end
  return math.sqrt((f.centre.x - p.pos.x) ^ 2 + (f.centre.y - p.pos.y) ^ 2)
end

-- (asked for the rod while it's in its rest: where it is)
local function restBusy()
  local d = restDist(player())
  st.banner = 'Rod on the bank stick' .. (d and string.format(' (%d m)', math.floor(d + 0.5)) or '')
  sfx.play('fail')
  if sendHud then sendHud() end
end

-- The rod set in a standing bank stick (E on it, rod in hand, the line in or out): the hands free (the mouse button
-- and Q the game's again), the line where it is; the bell on the tip rings at a bite. Only one rod out: the stick
-- holds it until it's taken back (takeRod).
local function restRod(id)
  local it = items.get(id)
  if not (it and it.standing) then
    st.banner = 'Put the bank stick on the ground first'
    sfx.play('fail')
    sendHud()
    return
  end
  st.rest = { id = id, rod = P().rod }
  st.reeling = false
  if st.phase == 'waiting' then st.nibbles = math.max(st.nibbles or 0, camp.REST_NIBBLES) end
  setMap('BeamNGFishingRod', false)
  setBlocked(false)
  sfx.play('tick')
  st.banner = 'Rod on the bank stick · the bell rings at a bite'
  sendHud()
end

-- The rod out of its rest into the hands (the left mouse or E on the stick); on a bite, struck at once (held: the
-- button is still down, reeling from the start, as a click on a bite).
local function takeRod(held)
  local r = st.rest
  st.rest = nil
  if r and P().rods[r.rod] then P().rod = r.rod end
  setMap('BeamNGFishingRod', true)
  setBlocked(true)
  updateMouse()
  anim.pitch, anim.pitchV = 0.2, 4                     -- (up into the hands)
  if st.phase == 'bite' then
    st.fromRest = true
    strike()
    st.fromRest = nil
    st.reeling = held == true and st.phase == 'hooked'
    st.takeHeld = st.reeling or nil
  else
    sfx.play('tick')
  end
  sendHud()
end

-- The stick gone from under the rod (knocked over, gone with its item): the line in, the rod back in the bag.
local function checkRest()
  local it = items.get(st.rest.id)
  if it and it.standing then return true end
  stowRod(it and 'Bank stick knocked over · rod put away'
    or 'Bank stick gone · rod put away')
  return false
end

-- The bell on the rod's tip: as loud as it is near (volume: of a full ring).
local function bell(volume)
  st.bells = (st.bells or 0) + 1
  sfx.play('bell', (volume or 1) * camp.bellVolume(restDist(player()) or 0), 1 + 0.04 * (st.bells % 3))
end

-- H: the rod away, or the last one out again.
function M.toggleRod()
  if menuOpen or M.trip.blind() then return end
  if st.rest then restBusy() return end
  if st.phase == 'off' then rodOut() else stowRod() end
end

-- What's in your hands, taken off the hotbar, keeps its slot there (as in Barotrauma): st.home = { id, n }. Its number puts it
-- away again, another number takes that thing instead. The slot, or nil: it came from the ground, a car, a bonnet.
function M.home()
  local h = st.home
  if h and h.id ~= items.carried() then
    st.home, h = nil, nil
    profile.keepSlot(nil)
  end
  return h and h.n
end

function M.homeAt(n)
  local id = items.carried()
  st.home = id and tonumber(n) and { id = id, n = tonumber(n) } or nil
  profile.keepSlot(st.home and st.home.n)
end

-- The hotbar: what you have, each with how many (a bait's; -1: the bare hook, never runs out), or { empty = true }; what's in
-- your hands is held = true. Kept to the bag first (profile.syncHotbar: what ran out leaves its slot, what's new takes one).
function M.hotbar()
  local p, out = P(), {}
  local home = M.home()
  local function can(e, t) e.can = t and t.kind == 'gear' and require('beamngFishing/trip/fluidrules').badge(t.rec) or nil return e end      -- (what's in a jerry can)
  bag.gather()
  if profile.syncHotbar(p) then save() end
  for i = 1, M.SLOTS do
    local it = p.hotbar[i]
    if not it then
      out[i] = { empty = true }
    elseif it.kind == 'rod' then
      out[i] = { kind = 'rod', id = it.id, name = gear.rod(it.id).name, icon = stow.rodIcon(it.id, profile.reelOn(p, it.id)) }
    elseif it.kind == 'camp' then
      out[i] = { kind = 'camp', id = it.id, name = camp.gear(it.id).name, icon = 'camp_' .. it.id, count = camp.count(p, it.id) }
    elseif it.kind == 'ice' then
      out[i] = { kind = 'ice', id = 'ice', name = gear.ICE.name, icon = 'ice', count = p.ice }
    elseif it.kind == 'packed' then                    -- (a fish, a container: with how many fish in it)
      local t = pockets.get(p, it.id).t
      local n = containers.isBox(t.kind) and #profile.contents(p, t.kind) or 0
      out[i] = can({ kind = 'packed', id = it.id, name = stow.name(p, t), icon = stow.icon(t), count = n > 0 and n or -1,
        fish = t.kind == 'fish' }, t)
    else
      out[i] = { kind = 'bait', id = it.id, name = gear.bait(it.id).name,
        count = it.id == 'none' and -1 or (p.baits[it.id] or 0) }
    end
  end
  if home then
    if out[home].empty then
      local t = outing.thingOf(items.get(items.carried()))
      out[home] = can({ kind = 'held', id = 'held', name = stow.name(p, t), icon = stow.icon(t), count = -1 }, t)
    end
    out[home].held = true
  end
  return out
end

local function lineOut() return st.phase ~= 'off' and st.phase ~= 'ready' end

-- Why a thing with a state of its own (a can, a part off a car) doesn't go in the backpack, or nil.
function M.packNo(it)
  if not camp.keeps(it.data) then return nil end
  if it.data.big then return 'Too big for the backpack' end
  local p, kg = P(), items.gearMass(it.data)
  return pockets.full(pockets.load(p) + bag.gearKg(p), kg)
end

-- What's in your hands into the backpack, on slot n (nil: the one it came from, else the first empty one); lying: the item
-- that lies there, instead. True if it went.
function M.pocket(n, lying)
  local id = lying or items.carried()
  n = tonumber(n) or not lying and M.home() or nil
  local it = id and items.get(id)
  if not it then return false end
  if it.promised then return false end                 -- (on its way to somebody else)
  if it.inCar then outing.disown(id, it) end           -- (one in use in a boot: out of the car)
  local p, name = P(), M.itemLabel(id)
  local at, why
  if it.kind == 'fish' or containers.isBox(it.kind) then
    local ok, slot = pockets.put(p, n, outing.thingOf(it), bag.gearKg(p))
    if ok then at = slot else why = slot end
  elseif camp.keeps(it.data) then
    why = M.packNo(it)
    if not why then
      profile.take(p, it.data.key)
      profile.syncHotbar(p)
      local e = p.pack[#p.pack]
      if n and e then profile.setSlot(p, n, 'packed', e.id) end
      at = e and profile.slotOf(p, 'packed', e.id)
    end
  else
    if it.kind == 'trap' and (tonumber(it.data.minnows) or 0) > 0 then      -- (its minnows go in the bag too)
      p.baits.minnow = (p.baits.minnow or 0) + forage.empty(it.data)
    end
    local rec = it.data
    local kind = (rec.kind == 'camp' or rec.kind == 'rod' or rec.kind == 'reel' or rec.kind == 'ice') and rec.kind or 'bait'
    rec.lit = nil                                      -- (a lantern in the bag is out)
    profile.take(p, rec.key)
    profile.syncHotbar(p)
    local kid = kind == 'ice' and 'ice' or rec.id
    if n then profile.setSlot(p, n, kind, kid) end
    at = profile.slotOf(p, kind, kid)
  end
  if why then
    st.banner = why
    sfx.play('fail')
    sendHud()
    return false
  end
  items.remove(id)
  M.home()
  if st.lookItem == id then st.lookItem = nil end
  if not lying then
    setMap('BeamNGFishingRotate', false)
  end
  save()
  sfx.play('tick')
  st.banner = M.putWord(name, at)
  sendHud()
  return true
end

-- (where it went: 'Jack and stands: slot 5', or in the backpack only)
function M.putWord(name, at) return name .. (at and string.format(': slot %d', at) or ' in the backpack') end

-- Z: what's in your hands away, the rod too; E only does and takes.
function M.putAway()
  if M.shut() then return end
  if items.carried() then M.pocket() return end
  if st.phase ~= 'off' then M.toggleRod() end
end

-- Key n: what's in that slot: a rod in hand (the same one again: away), a bait on the hook (not with the line out), anything
-- else into your hands. With something in them already: its own number puts it away, an empty one takes it, another
-- thing's number changes them over. An empty slot does nothing.
function M.slot(n)
  if M.shut() then return end
  local item = M.hotbar()[tonumber(n) or 0]
  if items.carried() then
    if not item or item.empty or item.held then M.pocket(tonumber(n)) return end
    if item.kind ~= 'bait' and not M.pocket() then return end
  end
  if not item or item.empty then return end
  if item.kind ~= 'rod' and item.kind ~= 'bait' then M.unpocket(n) return end
  local p = P()
  if item.kind == 'bait' and lineOut() then
    st.banner = 'Reel in first'
    sfx.play('fail')
    return
  end
  if item.kind == 'rod' then
    if st.rest then restBusy() return end              -- (one rod out at a time)
    if st.phase ~= 'off' and p.rod == item.id then stowRod() return end
    if st.phase ~= 'off' and st.phase ~= 'ready' then
      st.banner = 'Reel in first'
      sfx.play('fail')
      return
    end
    profile.equipRod(p, item.id)
    save()
    if st.phase == 'off' then rodOut() else sfx.play('tick') sendHud() end
  else
    profile.selectBait(p, item.id)
    save()
    st.banner = item.name .. ' on the hook'
    sfx.play('tick')
    sendHud()
  end
end

-- (one more thing carried: both hands are for it, and the keys at the crosshair are learned after a few)
local function carried()
  if st.phase == 'ready' then stowRod() end
  if cfg.carries <= M.LEARN_CARRIES then
    cfg.carries = cfg.carries + 1
    saveSettings()
  end
end

-- What's in slot n (a fish, a container, camp gear, ice; or an item of the bag: { kind, id }) into your hands.
function M.unpocket(n)
  local p, pl = P(), player()
  local s = type(n) == 'table' and n or p.hotbar[tonumber(n) or 0]
  local function no(why) st.banner = why sfx.play('fail') sendHud() end
  if not s then return end
  if not (pl and pl.walking) or pl.boat then return no('On foot only') end
  if lineOut() and not st.rest then return no('Reel in first') end
  if not items.canSpawn() then return no("Can't be taken out here") end
  if s.kind == 'packed' then
    local e, slot = pockets.get(p, s.id), profile.slotOf(p, 'packed', s.id)
    if not e then return end
    if containers.isBox(e.t.kind) and not containers.liftable(pockets.mass(p, e.t)) then return no('Too heavy to lift') end
    pockets.take(p, s.id)
    if not outing.intoHands(e.t) then
      pockets.put(p, slot, e.t)
      return no("Can't be taken out here")
    end
  else
    local rec, why
    if s.kind == 'camp' then rec, why = camp.setDown(p, s.id) else rec, why = profile.drop(p, 'ice') end
    if not rec then return no(why) end
    if not outing.intoHands({ kind = 'gear', rec = rec }) then
      profile.take(p, rec.key)
      return no("Can't be taken out here")
    end
  end
  M.homeAt(n)
  carried()
  save()
  sfx.play('tick', 0.6)
  st.banner = nil
  sendHud()
end

-- What you carry put down where you look: a fish (or junk, or a bag of ice) with a container under your eyes goes in it, anything into an open
-- boot, the rest on the ground.
local function putDown()
  local id = items.carried()
  if not id then return end
  local it, target = items.get(id), st.lookItem and items.get(st.lookItem)
  if M.sharing.letGo(id) then                          -- (over somebody else's: on its way there)
    items.drop()
    setMap('BeamNGFishingRotate', false)
    sendHud()
    return
  end
  if not (it and it.promised) and (M.hands.letGoOver(id, st.lookItem) or M.campsite.letGo(id, st.lookItem)) then   -- (over the fire bowl: onto the grate, into the fire)
    setMap('BeamNGFishingRotate', false)
    sendHud()
    return
  end
  local box = it and (it.kind == 'fish' or it.kind == 'ice') and target and containers.isBox(target.kind)
  if box and profile.wontHold(P(), target.kind, it.kind, it.data) then      -- (the card says why: it goes down beside or on it)
    it.refusedBy = st.lookItem
    items.drop()
  elseif box and onItemEvent('stored', it, st.lookItem) ~= false then
    items.remove(id)
  elseif not outing.letGo(id) then
    items.drop()
  end
  setMap('BeamNGFishingRotate', false)
  if sendHud then sendHud() end
end

-- The catch hanging on the line taken off the hook into your hands (a click on it): across your view, still fighting;
-- put down with your eyes on the cooler it goes in.
local function unhook()
  local id = freeCatch('hand')
  if not id then return end
  items.pickUp(id, core_camera.getForward(), { x = vec3(0, 1, 0), y = vec3(-1, 0, 0), z = vec3(0, 0, 1) })
  M.grip.took(os.clockhp())
  carried()
  stowRod()                                            -- (both hands for the fish: the rod in the bag)
  sfx.play('flap', 0.6)
  local p = player()
  if p and not nearBox(p.pos, 25) then
    local where = coolerWhere(p.pos)
    hint(where and (where .. '.')
      or 'No cooler here. Take it out with its number, or put the fish in your backpack (Z).', 6)
  end
end

-- The left mouse on an item: a click takes it, the next one puts it down where you look (grip.lua: the one way for everything). Held, it's work: a tool's,
-- the jack's. The right mouse: throw it. On the bank stick holding the rod: the rod taken out of it (a strike on a bite).
function M.grabDown()
  if M.shut() then return end
  if st.hauling then outing.haul(false) sendHud() return end
  local full = items.carried() ~= nil
  if not full and M.rodOut() then st.forRod = true M.actionDown() return end     -- (the line is out: the button is the reel's, whatever lies there)
  if not full and st.rest and st.lookItem == st.rest.id then takeRod(true) return end
  if full and M.grip.soon(os.clockhp()) then return end        -- (a double click)
  if M.hands.press() then sendHud() return end         -- (a tool in hand: at work, not put down)
  if M.hands.grab(true) then sendHud() return end
  if full then
    if not M.hands.place() then putDown() end
    sendHud()
    return
  end
  if M.sharing.grab() then return end                  -- (another angler's: asked for; whatever comes of it)
  if st.lookBoat then                                  -- (the boat: hauled after you till the next click)
    outing.haul(true)
    sendHud()
    return
  end
  local look = st.lookItem and items.get(st.lookItem)
  if look and containers.isBox(look.kind) and not containers.liftable(look.mass) then
    st.banner = string.format('Too heavy to lift (%s): empty first', weightText(look.mass))
    sfx.play('fail')
    if sendHud then sendHud() end
    return
  end
  if not look and outing.grab() then                   -- (out of a car's boot, as off the ground)
    M.grip.took(os.clockhp())
    st.took = items.carried()
    carried()
    return
  end
  if M.hands.grabThing(st.lookItem) then sendHud() return end
  if st.lookItem and M.campsite.grab(st.lookItem) then return end   -- (a burning bowl, a pitched tent: not lifted)
  if st.lookItem and items.pickUp(st.lookItem) then
    M.grip.took(os.clockhp())
    st.took = st.lookItem
    carried()
    sfx.play('tick', 0.5)
    if sendHud then sendHud() end
  end
end

-- (the button up: the end of what was held, and never of what's in your hands)
function M.grabUp()
  M.trip.touched()
  if st.forRod then st.forRod = nil M.actionUp() return end
  if st.takeHeld then st.takeHeld, st.reeling = nil, false end   -- (the press that took the rod and struck, let go)
  if st.took and M.grip.habit(os.clockhp()) and items.carried() == st.took and not cfg.shownHandsHint then
    cfg.shownHandsHint = true
    saveSettings()
    hint('No need to hold the button: click again to put down.', 6)
  end
  st.took = nil
  if M.hands.grab(false) or M.hands.release() then sendHud() end
end

-- The rod in your hands with the line out: the left button is its own.
function M.rodOut() return st.phase ~= 'off' and st.phase ~= 'ready' and not st.rest end

function M.throw()
  if not items.carried() then return end
  -- (a tool whose work the left button is: this one puts it down. A part, a tool heaved at an open boot: it's in there, or beside the car, with a word why)
  if M.hands.works() or M.hands.held() and outing.intoCar(items.carried(), true) then putDown() return end
  items.drop(core_camera.getForward():normalized())
  setMap('BeamNGFishingRotate', false)
  sfx.play('cast', 0.5, 1.2)
end

-- R held with something in your hands: the mouse turns it, the view stays (BeamNGFishingRotate takes the mouse's axes).
-- (R on a tool reloads it; one held to its work isn't turned: hands.turns.) R let go always ends it.
function M.rotateMode(on)
  if on == true and M.shut() then on = false end
  if on == true and M.hands.held() and (M.hands.reload() or not M.hands.turns()) then on = false end
  setMap('BeamNGFishingRotate', on == true and items.carried() ~= nil)
end

-- (the mouse's counts while R is held: dragging the side facing you that way)
function M.turnBy(dx, dy)
  if not maps.BeamNGFishingRotate then return end
  items.turn((tonumber(dx) or 0) * M.TURN_RATE, (tonumber(dy) or 0) * M.TURN_RATE)
end

-- The wheel with something in your hands: nearer (toward you) or farther.
function M.holdReach(v)
  v = tonumber(v) or 0
  if v == 0 then return end
  if not M.hands.turns() and M.hands.resize(v > 0 and 1 or -1) then return end -- (a tool's own: the ball it works in)
  items.reach(v > 0 and M.REACH_STEP or -M.REACH_STEP)
end

-- Gear set down in the world (profile.drop / buy on foot: rec): a rod or a bait pack falling in front of the player,
-- or at a point given (at, facing dir: bought at a market's stall). Its item id, or nil (it can't be: it goes back in
-- the bag).
local function setDown(rec, at, dir)
  local cam = rig.cameraFrame(core_camera.getPosition(), core_camera.getQuat())
  local f = vec3(cam.fwd.x, cam.fwd.y, 0)
  f = f:length() > 1e-3 and f:normalized() or vec3(0, 1, 0)
  if dir then f = dir end
  at = at or (cam.pos + f * 0.9 + vec3(0, 0, -0.5))
  local kind = items.kindOf(rec)
  if kind == 'chair' and not dir then f = f * -1 end     -- (it faces where you look: the water)
  local id = items.spawn(kind, rec, at, (kind == 'pack' or kind == 'ice') and f:cross(vec3(0, 0, 1)) or f)
  if not id then profile.take(P(), rec.key) save() end
  return id
end

local function slotOf(kind, id) return profile.slotOf(P(), kind, id) end

-- A catch taken out of the keepnet or the livewell (its item boxId) by hand: the last one put in, into your hands (let
-- go of it as of anything you carry).
local function takeOut(boxId, kind)
  local pr = P()
  local c = profile.takeOut(pr, kind)
  if not c then
    st.banner = 'The ' .. boxName(kind) .. ' is empty'
    sfx.play('fail')
    sendHud()
    return
  end
  local cam = rig.cameraFrame(core_camera.getPosition(), core_camera.getQuat())
  local f = vec3(cam.fwd.x, cam.fwd.y, 0)
  f = f:length() > 1e-3 and f:normalized() or vec3(0, 1, 0)
  local id = items.spawn('fish', c, items.holdPoint(cam.pos, cam.fwd, items.HOLD_DIST), f)
  if not id then profile.storeCatch(pr, c, kind, true) sfx.play('fail') return end   -- (no physical fish: it stays)
  items.pickUp(id, cam.fwd, { x = vec3(0, 1, 0), y = vec3(-1, 0, 0), z = vec3(0, 0, 1) })
  carried()
  save()
  items.setMass(boxId, profile.boxMass(pr, kind))
  sfx.play('flap', 0.6)
  st.banner = (c.name or 'Fish') .. ' out of the ' .. boxName(kind)
  sendHud()
end

-- E on camp gear (it: the item id's): the bank stick takes the rod in hand (or gives it back); the lantern is lit or
-- put out; the trap's minnows are taken out (out of the water); carried, or with nothing else to do, it goes into the
-- bag. False if it isn't camp gear.
local function campUse(id, it)
  if not camp.gear(it.kind) then return false end
  local carrying = items.carried() == id
  if it.kind == 'boat' and outing.canInflate(player()) then   -- (by the water: pumped up; elsewhere, into the bag)
    outing.inflate(id)
    return true
  end
  if it.kind == 'rest' and not carrying then
    if st.rest and st.rest.id == id then takeRod(false) return true end
    if st.phase ~= 'off' and not st.rest then           -- (the rod in hand: into the stick, or nothing)
      if st.phase == 'ready' or st.phase == 'waiting' or st.phase == 'nibble' then restRod(id) else sfx.play('fail') end
      return true
    end
  elseif it.kind == 'lantern' then
    it.data.lit = not it.data.lit or nil
    save()
    sfx.play('tick', 0.6, it.data.lit and 1.2 or 0.8)
    st.banner = it.data.lit and 'Lantern lit' or 'Lantern out'
    sendHud()
    return true
  elseif it.kind == 'trap' then
    if it.wet and not carrying then
      st.banner = 'Pull it out of the water first (left mouse)'
      sfx.play('fail')
      sendHud()
      return true
    end
    if (tonumber(it.data.minnows) or 0) > 0 then
      local pr = P()
      local n = forage.empty(it.data)
      pr.baits.minnow = (pr.baits.minnow or 0) + n
      if profile.bait(pr).id == 'none' then pr.bait = 'minnow' end   -- (a bare hook: baited)
      save()
      sfx.play('flap', 0.5)
      st.banner = string.format('+%d live minnow%s · %d in the backpack', n, n == 1 and '' or 's', pr.baits.minnow)
      outing.note('minnow')
      sendHud()
      return true
    end
  end
  if carrying then return false end
  M.pocket(nil, id)
  return true
end

-- Is it one that E takes, off the ground? (as its prompt says)
function M.takeable(id)
  local it = id and id ~= items.carried() and items.get(id)
  if not it or it.hanging then return false end
  for _, k in ipairs(M.itemKeys(id, false) or {}) do if k.key == 'E' and k.text == M.grip.PACK then return true end end
  return false
end

-- E on an item: a rod, a bait pack or a bag of ice into the bag; the cooler or the freezer opened (the tackle box); a fish
-- taken out of the keepnet or the livewell; camp gear used or taken (campUse). What's in your hands is used on what you
-- look at, or by itself, and never put away with it: that's Z.
function M.take()
  if M.shut() then return end
  if M.sharing.pressUse() then sendHud() return end    -- (to another angler, or with a thing of theirs)
  local held = items.carried()
  if held and M.hands.feed(st.lookItem) then st.lookItem = nil sendHud() return end   -- (a beer into the debender)
  if M.hands.use() then sendHud() return end
  if M.hands.useThing(st.lookItem, held) or M.hands.useHeld(held) then sendHud() return end
  if (held or st.lookItem) and M.campsite.use(held or st.lookItem, held ~= nil, st.lookItem) then
    if sendHud then sendHud() end
    return
  end
  if held and st.lookItem and outing.fitReel(held, st.lookItem) then return end   -- (a reel onto a rod lying there)
  if outing.carUse() then return end                   -- (at a car: what's in your hands into it)
  local id = items.carried() or st.lookItem
  local it = id and items.get(id)
  if not it then
    if st.lookBoat then outing.packUp() return end
    if st.lookMarket and M.events.take(st.lookMarket) then sendHud() return end   -- (an event's stand: checked in)
    if st.lookMarket then M.toggleMenu('cooler') end    -- (a market's stall: selling, its orders, the shop)
    return
  end
  if held then
    if M.takeable(st.lookItem) then M.pocket(nil, st.lookItem) return end      -- (your hands stay as they are)
    if camp.gear(it.kind) and campUse(id, it) then return end
    hint('Z: put away', 3)                         -- (E did that once)
    return
  end
  if containers.isBox(it.kind) then
    if it.kind == 'keepnet' or it.kind == 'livewell' then takeOut(id, it.kind) else M.toggleMenu('cooler') end
    return
  end
  if campUse(id, it) then return end
  if not it.hanging then M.pocket(nil, id) end
end

-- G: set down the rod in hand (not with the line out), or else the bait on the hook (its whole pack).
function M.dropGear()
  if M.shut() then return end
  local p = player()
  if not (p and p.walking) then return end
  local pr = P()
  local rec, why
  if st.rest then restBusy() return end
  if st.phase ~= 'off' then
    if st.phase ~= 'ready' then st.banner = 'Reel in first' sfx.play('fail') sendHud() return end
    rec, why = profile.drop(pr, 'rod', pr.rod)
    if rec then stowRod() end
  else
    rec, why = profile.drop(pr, 'bait', pr.bait)
  end
  if not rec then
    st.banner = why
    sfx.play('fail')
    sendHud()
    return
  end
  save()
  setDown(rec)
  sfx.play('tick', 0.6, 0.8)
  sendHud()
end

-- The car's answer to the debender held to it (lua/vehicle/extensions/bfishDebend.lua): what's under its tip.
function M.debenderSees(id, hit) M.bodywork.sees(id, hit) end
function M.debenderBlew(id, part) M.bodywork.blew(id, part) end

-- E and the wheel while a car is looked at with empty hands (BeamNGFishingCar): the thing the wheel stands at out of it.
function M.carUse() if not M.shut() then outing.carUse() end end
function M.carPick(v) if not M.shut() then outing.carPick(v) end end
-- F in the boat (BeamNGFishingBoat): out onto the bank.
function M.boatOut() if not menuOpen and not paused() then outing.stepOut() end end
-- A step (W) or a jump (Space) while you sit in the chair (BeamNGFishingSeat): up.
function M.stand() if not menuOpen and not paused() then M.campsite.stand() end end
-- (the boat's controller: the anchor went down or came up)
function M.onBoatAnchor(on)
  boat.onAnchor(on)
  if sendHud then sendHud() end
end

function M.actionDown()
  if M.shut() or st.rest then return end               -- (the rod in its rest: not in the hands)
  st.takeHeld = nil
  local ph = st.phase
  if ph == 'off' then
    return
  elseif ph == 'ready' then
    local p = player()
    if not p then return end
    if p.speed > (p.boat and boat.TROLL_MAX or M.MAX_SPEED) then
      message(p.boat and 'Slow down first' or 'Stop first', 2, true)
      return
    end
    setPhase('charging')
  elseif ph == 'charging' then
    cast(st.power or 0)                                -- (the key's release was missed: a press casts)
  elseif ph == 'waiting' or ph == 'nibble' then
    st.reeling = true                                  -- held: the float wound slowly in (a bite meanwhile: hooked)
  elseif ph == 'bite' then
    strike()
    st.reeling = st.phase == 'hooked'                  -- the key is still down: reeling from the start
  elseif ph == 'hooked' then
    st.reeling = true
  elseif ph == 'landing' then
    unhook()                                           -- off the hook into your hands
  elseif ph == 'result' then
    reelIn()
  end
end

-- Q: a swing called off, or the line back in at once.
function M.cancel()
  if menuOpen or st.rest then return end
  local ph = st.phase
  if ph == 'charging' then setPhase('ready')
  elseif ph == 'waiting' or ph == 'nibble' or ph == 'bite' or ph == 'result' then reelIn() sfx.play('click')
  elseif ph == 'landing' then
    local junk = st.catch and st.catch.junk
    freeCatch('release')                               -- let go: back in the water, if over it
    message(junk and 'Dropped' or 'Released', 2, true)
  end
end

function M.actionUp()
  st.takeHeld = nil
  M.trip.touched()
  if st.phase == 'charging' then
    if menuOpen then setPhase('ready') return end
    cast(st.power or 0)
  elseif st.phase == 'hooked' or st.phase == 'waiting' or st.phase == 'nibble' then
    if st.reeling and st.phase ~= 'hooked' then                -- (a lure stopped after a pull: stop-and-go)
      st.pauseT = tackle.stopCounts(profile.bait(P()), st.pullT) and 0 or nil
    end
    st.reeling = false
  end
end

------------------------------------------------------------------------------------------
-- digging for worms (forage.lua): the left mouse held on a bank with empty hands (BeamNGFishingDig, pushed only then)

-- Where the view meets the ground, within reach (forage.DIG_RAY_M along it, DIG_REACH_M from the feet), looking down;
-- or nil. (castRayStatic: what the game's cameras use; else stepped along with the ground's height)
local function lookGround(camPos, camFwd, p)
  if camFwd.z > -0.2 then return nil end
  local d
  if castRayStatic then
    local ok, hit = pcall(castRayStatic, camPos, camFwd, forage.DIG_RAY_M)
    if ok and tonumber(hit) and hit < forage.DIG_RAY_M then d = hit end
  else
    for k = 1, 20 do
      local q = camPos + camFwd * (forage.DIG_RAY_M * k / 20)
      if q.z <= groundZ(q.x, q.y, q.z + 0.5) then d = forage.DIG_RAY_M * k / 20 break end
    end
  end
  if not d then return nil end
  local at = camPos + camFwd * d
  if vec3(at.x - p.pos.x, at.y - p.pos.y, 0):length() > forage.DIG_REACH_M then return nil end
  return at
end

local function stopDig(text)
  dig.active = false
  if text then st.banner = text end
  if sendHud then sendHud() end
end

-- The bank looked at, ten times a second, while the hands are free (the rod away or in its rest, nothing carried, no
-- item looked at): ground, and the left mouse's map for it while it can be dug.
local function updateGround(p, camPos, camFwd)
  local free = (st.phase == 'off' or st.rest ~= nil) and not items.carried() and not st.lookItem and not st.lookTheirs and not menuOpen
    and not p.boat and not st.lookBoat and not st.lookCar
  local was = ground and (ground.ok and 1 or 0) or -1
  if not free then
    ground = nil
    if dig.active then stopDig() end
  elseif clock - groundAt >= 0.1 then
    groundAt = clock
    local at = lookGround(camPos, camFwd, p)
    if not at then
      ground = nil
    else
      if not (bank and (at - bank.pos):length() < 0.4) then     -- (the water round it asked about again only here)
        bank = { pos = at, yes = forage.isBank(at.x, at.y, at.z, probe) }
        bank.trees = not bank.yes and M.campsite.treeNear(at, forage.STICKS_TREE_M, forage.STICKS_TALL_M)
      end
      if (bank.yes or bank.trees) and not outing.carAhead(camPos, camFwd) then   -- (not through a car)
        local kind = not bank.yes and 'sticks' or nil
        local ok, wait = forage.spotFree(dig.spots, at.x, at.y, gameT, kind)
        ground = { pos = at, ok = ok, wait = wait, kind = kind }
      else
        ground = nil
      end
    end
  end
  setMap('BeamNGFishingDig', ground ~= nil and ground.ok == true)
  if (ground and (ground.ok and 1 or 0) or -1) ~= was then
    uiTimer = 0
    if st.phase == 'off' then sendHud(p) end            -- (the prompt at the crosshair at once)
  end
end

-- A dig done: a few worms (more in the rain, at night) into the bag; the spot dug out for a while.
local function finishDig()
  local at = dig.at
  dig.active = false
  if dig.kind == 'sticks' then
    local s = forage.addSpot(dig.spots, at.x, at.y, gameT, 'sticks')
    s.z = at.z
    rememberGeo(s)
    M.campsite.gathered(at)
    return
  end
  local pr = P()
  local wapi = earthHas('weather')
  local w = wapi and wapi.weather()
  local n = forage.digYield({ rain = w and w.rain or 0, part = species.dayPart(hourNow()) }, rand)
  pr.baits.worm = (pr.baits.worm or 0) + n
  if profile.bait(pr).id == 'none' then pr.bait = 'worm' end   -- (a bare hook: baited)
  save()
  local s = forage.addSpot(dig.spots, at.x, at.y, gameT)
  s.z = at.z
  rememberGeo(s)                                       -- (found again after BeamNG.Earth moves its origin)
  bank = nil
  sfx.play('tick')
  st.banner = string.format('+%d earthworm%s · %d in the backpack', n, n == 1 and '' or 's', pr.baits.worm)
  outing.note('dug')
  if sendHud then sendHud() end
end

-- While digging (every frame, the game running): on until done, unless you move off or look away.
local function updateDig(dt, p)
  if not dig.active then return end
  if p.speed > 1.0 or not ground or (ground.pos - dig.at):length() > 0.6 then
    stopDig(dig.kind == 'sticks' and 'Gathering stopped' or 'Digging stopped')
    return
  end
  dig.t = dig.t + dt
  dig.stepAt = dig.stepAt - dt
  if dig.stepAt <= 0 then
    dig.stepAt = forage.DIG_STEP_S
    if dig.kind == 'sticks' then
      dig.stepAt = 0.5 + 0.4 * rand()
      sfx.play('snap', 0.35, 0.5 + 0.25 * rand())        -- (a stick broken to length)
    else
      sfx.play('dig', 0.8, 0.9 + 0.2 * (math.floor(dig.t / forage.DIG_STEP_S) % 3) / 2)
      visuals.effect('dirt', dig.at, 0.3)
    end
  end
  if dig.t >= dig.secs then finishDig() return end
  if clock - dig.hudAt >= M.UI_FAST_S then dig.hudAt = clock sendHud(p) end
end

-- The left mouse on a bank (BeamNGFishingDig): held, digging; let go before it's done, it stops.
function M.digDown()
  if M.shut() or not (ground and ground.ok) then return end
  dig.active, dig.t, dig.at, dig.stepAt, dig.kind = true, 0, ground.pos, 0, ground.kind
  dig.secs = dig.kind == 'sticks' and forage.STICKS_S or forage.DIG_S
end

function M.digUp()
  if dig.active then stopDig(dig.t > 0.3 and (dig.kind == 'sticks' and 'Hold the button to gather' or 'Hold the button to dig') or nil) end
end

-- Every key and button that's held counts as let go of: a menu came up, you sat down in a car, another window has the keys now, and the
-- release may never be heard. Nothing is dropped, cast or struck by it: what's in your hands stays there; the boat isn't hauled any more.
function M.unpress()
  st.forRod, st.took, st.takeHeld, st.reeling = nil, nil, nil, false
  if st.phase == 'charging' then setPhase('ready') end
  if st.hauling then outing.haul(false) end
  if dig.active then stopDig() end
  setMap('BeamNGFishingRotate', false)
  M.hands.cut()
  M.trip.cut()
end

-- (Alt-Tab. A window that never had the focus, a test game's, changes nothing.)
function M.heedFocus()
  local f = Engine and Engine.isProgramFocused
  local ok, on = true, true
  if f then ok, on = pcall(f) end
  on = not ok or on ~= false
  if on == M.focused then return end
  if M.focused and not on then M.unpress() end
  M.focused = on
end

-- No key of ours does anything: one of our screens is up, the game is paused, or it's dark round you (a road begins, you're shut down).
function M.shut()
  M.trip.touched()                                     -- (somebody is there: the road doesn't rest)
  return menuOpen or paused() or M.trip.blind()
end

------------------------------------------------------------------------------------------
-- the tackle box (the menu)

local function navigate(route)
  local r = rawget(_G, 'ui_router') or (extensions and extensions.ui_router)
  if r and r.navigate and pcall(r.navigate, route) then return true end
  if guihooks then guihooks.trigger('ChangeState', { state = route }) return true end
  return false
end

-- In a car, in free play or on a server: your backpack and your phone are with you there. (A race, a mission, a career has other
-- things in mind with its keys.)
M.FREE_PLAY = { freeroam = true, multiplayer = true }
function M.inCar(p)
  local gs = rawget(_G, 'core_gamestate')
  local s = type(gs) == 'table' and type(gs.state) == 'table' and gs.state.state
  return p ~= nil and not p.walking and M.FREE_PLAY[s] == true
end

-- The first start's window (first.lua): it says it is up, or gone.
function M.startOpened(on)
  M.first.opened(on)
  M.menuOpened(on)
  if on and guihooks then guihooks.trigger('BeamNGFishingStart', M.first.view()) end
end

local menuToggledAt = -1
local menuTab = nil             -- the tab the tackle box opens at (nil: the bag)
function M.toggleMenu(tab)
  if clock - menuToggledAt < 0.3 then return end   -- (its key may reach both the menu and the game)
  menuToggledAt = clock
  if menuOpen then
    navigate('play')
  else
    if st.phase == 'charging' then setPhase('ready') end
    P()
    local p = player()
    if p and not cfg.remoteShop then findMarket(p.pos) end   -- (the way to the nearest market: one is known)
    menuTab = type(tab) == 'string' and tab or (mk.at and 'cooler' or nil)   -- (at a stall: its orders, selling)
    navigate(M.MENU_ROUTE)
  end
end

-- Your load and your pace (burden.lua), every frame.
function M.tickBurden(dt, walker, walking)
  M.burden.update(dt, P(), walking and not walker.boat and getPlayerVehicle(0) or nil, M.trip.active(), function(text)
    st.banner = text
    uiTimer, idleHudAt = 0, 0
  end)
end

-- Is it so dark that a lamp is of use (its key is shown then)?
function M.dark()
  local h = hourNow()
  return h ~= nil and (h >= M.DARK[1] or h < M.DARK[2])
end

-- Your own lamp (torch.lua), on foot: N, as the headlights in a car.
function M.lamp()
  if menuOpen then return end
  sfx.play('click', 1, M.torch.toggle() and 1.1 or 0.9)
  uiTimer, idleHudAt = 0, 0
end

-- How strong it is: always, but on the road you're a machine with a battery (trip/robot.lua): out is dark, nearly flat is dim, and a storm
-- or a bad place makes it stutter.
function M.lampStrength()
  local r = M.trip.active() and M.trip.area('robot')
  if not (r and r.state) then return 1 end
  if r.busy() then return 0 end
  local c = (r.state() or {}).charge or 1
  local k = c < 0.10 and 0.35 + 6.5 * c or 1
  if (r.felt and r.felt() or 0) > 0.1 and math.random() < 0.25 * r.felt() then k = 0.2 * k end
  return k
end

-- The phone (phone.lua), out or away: K; app: the one it opens at (nil: its home screen).
function M.togglePhone(app)
  if clock - menuToggledAt < 0.3 then return end
  menuToggledAt = clock
  if menuOpen then navigate('play') return end
  if st.phase == 'hooked' then return end              -- (both hands on the rod)
  if st.phase == 'charging' then setPhase('ready') end
  local p = player()
  if p and not cfg.remoteShop then findMarket(p.pos) end
  local road = M.trip.area('career')
  M.phoneApp = type(app) == 'string' and app or road and road.phoneAt and road.phoneAt() or nil
  navigate(M.PHONE_ROUTE)
end

-- A catalogue opened (trip/book.lua), out of your hands or out of the backpack: that screen first closed, then this one (BOOK_IN s later, or the two fight).
M.BOOK_ROUTE, M.BOOK_IN = 'beamngFishingBook', 0.25
function M.openBook()
  if clock - (M.bookShut or -1) < 0.4 then return end  -- (the E that shuts it reaches the game too)
  if menuOpen then
    M.bookT = M.BOOK_IN
    M.uiClose()
  elseif st.phase ~= 'hooked' then navigate(M.BOOK_ROUTE) end
end
function M.tickBook(dt)
  if not M.bookT then return end
  M.bookT = M.bookT - (dt or 0)
  if M.bookT > 0 or menuOpen then return end
  M.bookT = nil
  navigate(M.BOOK_ROUTE)
end
function M.bookOpened(on)
  M.menuOpened(on == true)
  if not on then M.bookShut = clock end
  local c = M.trip.area('career')
  if c and c.book then c.book.opened(on == true) end
end
function M.uiBook(what, arg)
  local c = M.trip.area('career')
  if c and c.book then c.book.ui(what, arg) end
end
-- ... out of the inventory: what's there read (bag.lua's place and id)
function M.uiRead(from, id)
  local t, c = bag.peek(from, id), M.trip.area('career')
  if not (c and c.book and t and t.rec and c.book.open(t.rec)) then after(false, 'Nothing to read here') end
end

-- (its screen says it is up, or gone)
function M.phoneOpened(on)
  M.phoneUp = on == true
  if M.phoneUp then
    local p = player()
    if p and not p.walking then water.scan(clock, true, p.pos) end     -- (its forecast: in a car nobody has looked for the water yet)
    phone.opened()
  end
  M.events.shown = M.phoneUp
  M.menuOpened(M.phoneUp)
end

-- The phone's Map: the game's own (M; BeamNG.Earth puts its map in that one's place), once the phone is away.
function M.uiMap()
  M.mapT = 0.25
  M.uiClose()
end

local function openMap(dt)
  M.mapT = M.mapT - (dt or 0)
  if M.mapT > 0 or menuOpen then return end
  M.mapT = nil
  local bm = rawget(_G, 'freeroam_bigMapMode')
  if not (bm and bm.enterBigMap and pcall(bm.enterBigMap, { instant = true })) then message('No map here', 3) end
end

-- The menu tells us it opened / closed (its onMounted / onUnmounted). The game runs on behind it.
function M.menuOpened(on)
  on = on == true
  if on == menuOpen then return end
  menuOpen = on
  M.unpress()
  M.trip.touched()
  if on then
    sfx.play('open')
    sendProfile()
  end
  updateMouse()
end

local function after(ok, err, sound)
  M.trip.touched()
  if ok then sfx.play(sound or 'tick') save() else sfx.play('fail') end
  if ok then sendProfile() else sendProfile(err) end
  if sendHud then sendHud() end
  return ok
end

-- (why selling or buying is shut here)
local function shutWhy(what)
  local site = mk.site
  if site and mk.dist then
    return string.format('%s at a market: %s, %s', what, site.name, market.where(mk.dist, mk.dx, mk.dy))
  end
  return what .. (stalls.searching() and ' at a market · searching for one nearby' or ' at a market')
end

-- Sell the i-th catch in a container (kind; nil: the cooler): at a market's stall, from the container there; or
-- remote.
function M.uiSell(i, kind)
  if not shopHow() then return after(false, shutWhy('Sell')) end
  kind = kind or 'cooler'
  for _, s in ipairs(sellables()) do
    if s.src == kind and s.index == tonumber(i) then return after(sellOne(s) ~= nil, 'Nothing to sell', 'sell') end
  end
  local name = kind == 'cooler' and 'cooler' or boxName(kind)
  return after(false, mk.at and ('Bring the ' .. name .. ' to the stall') or 'Nothing to sell')
end

-- Sell a loose fish lying at the stall (or in your hands there: its item id), or in a car parked there (sellables' id).
function M.uiSellItem(id)
  for _, s in ipairs(sellables()) do
    if (s.src == 'item' or s.src == 'car' or s.src == 'pack') and tostring(s.id) == tostring(id) then return after(sellOne(s) ~= nil, 'Nothing to sell', 'sell') end
  end
  return after(false, 'Too far from the stall')
end

-- Sell everything that can be sold here (kind: from that container only; golden ones too unless keepGold).
function M.uiSellAll(keepGold, kind)
  if not shopHow() then return after(false, shutWhy('Sell')) end
  local list = {}
  for _, s in ipairs(sellables()) do
    if not (keepGold == true and s.c.gold) and (kind == nil or s.src == kind) then list[#list + 1] = s end
  end
  table.sort(list, function(a, b)                      -- (each container from its end: the indexes stay good)
    if a.src ~= b.src then return a.src < b.src end
    return (a.index or a.id) > (b.index or b.id)
  end)
  local n = 0
  for _, s in ipairs(list) do if sellOne(s) then n = n + 1 end end
  return after(n > 0, mk.at and 'Nothing to sell · bring the cooler to the stall' or shopHow() == 'pump' and 'Fish sells only at markets' or 'Nothing to sell', 'sell')
end

-- (on foot a rod, a bait pack, a bag of ice or camp gear bought is set down in front of you, or at the stall: taken
-- with E)
local bought = 0

-- Where gear bought now is set down: at a market's stall, its counter's front (at, dir); else nil (at your feet).
local function buyPoint()
  bought = bought + 1
  if mk.at then return stalls.dropPoint(mk.at, bought) end
end
-- into 'bag' (dragged to the backpack in the inventory): there, not on the ground, unless it's too heavy.
function M.uiBuy(kind, id, into)
  if not M.trade.stocks(kind, shopHow()) then return after(false, shutWhy('Buy')) end
  local p = P()
  local held = p.rod
  local walker = player()
  local toWorld = (kind == 'rod' or kind == 'reel' or kind == 'bait' or kind == 'ice' or kind == 'camp') and walker ~= nil
    and walker.walking == true and items.canSpawn()
  if into == 'bag' and pockets.load(p) + bag.gearKg(p) + (kind == 'camp' and items.MASS[id] or 1) <= pockets.MOST_KG then
    toWorld = false
  end
  if kind == 'camp' then
    local ok, res = camp.buy(p, id, toWorld)
    if ok and toWorld and res then
      local at, dir = buyPoint()
      if setDown(res, at, dir) then st.banner = at and 'Bought · at the stall' or 'Bought · at your feet' end
    end
    return after(ok, res, 'sell')
  end
  local ok, res = profile.buy(p, kind, id, toWorld)
  -- (not mid-cast, nor with the rod in its rest)
  if ok and kind == 'rod' and (st.rest or (st.phase ~= 'off' and st.phase ~= 'ready')) then p.rod = held end
  if ok and toWorld and res then
    local at, dir = buyPoint()
    if setDown(res, at, dir) then
      st.banner = kind == 'ice' and ('Bought · ice at ' .. (at and 'the stall' or 'your feet') .. ' · put it in the cooler')
        or (at and 'Bought · at the stall · E: put away' or 'Bought · at your feet · E: put away')
    end
  end
  if ok and kind == 'box' and M.bringBox(id) then st.banner = 'Bought · ' .. boxName(id) .. ' at your feet' end
  if ok and kind == 'cooler' then weighBox('cooler') end
  return after(ok, res, 'sell')
end

-- BeamNG.Earth's GPS to the nearest market.
function M.uiGps()
  local api, site = earthHas('gps'), mk.site
  if not (api and site and site.lat) then return after(false, 'No GPS here') end
  local ok = api.gpsSet(site.slat or site.lat, site.slon or site.lon, site.name)
  if ok then st.banner = 'GPS: ' .. site.name end
  return after(ok == true, 'No route found')
end

function M.uiEquipRod(id)
  if st.rest then return after(false, 'Rod on the bank stick') end
  if st.phase ~= 'off' and st.phase ~= 'ready' then return after(false, 'Reel in first') end
  return after(profile.equipRod(P(), id), 'Not yours')
end

-- Camp gear from the bag set down at your feet (on foot).
function M.uiSetDownCamp(id)
  local walker = player()
  if not (walker and walker.walking and items.canSpawn()) then return after(false, 'On foot only: get out (F)') end
  local rec, why = camp.setDown(P(), id)
  if not rec then return after(false, why) end
  if setDown(rec) then st.banner = camp.gear(id).name .. ' put down' end
  return after(true)
end

-- The bag's hotbar: slot n gets an item (kind, id; one already in another slot moves), or is emptied (kind nil).
function M.uiSetSlot(n, kind, id)
  return after(profile.setSlot(P(), n, kind, id))
end

-- What's in your hands onto slot n (nil: where it came from), from the screen.
function M.uiStow(n)
  local ok = M.pocket(n)
  return after(ok, not ok and st.banner or nil)
end

-- The inventory: a thing from one place to another (bag.lua's places; 'shop': sold), and one into your hands (the
-- screen closes for that).
function M.uiMove(from, id, to, n)
  local ok, why = bag.move(from, id, to, n)
  return after(ok, why, to == 'shop' and 'sell' or 'thud')
end

-- (a car's small things sorted: from, its place's name)
function M.uiSort(from) return after(bag.sort(from)) end

function M.uiHold(from, id)
  local ok, why = bag.hold(from, id)
  after(ok, why)
  if ok then M.uiClose() end
  return ok
end

-- (what's in your hands let go of, from the inventory)
function M.dropHeld()
  if not outing.dropBeside(items.carried()) then putDown() end
  sendProfile()
end

function M.uiSelectBait(id)
  return after(profile.selectBait(P(), id), 'No such bait')
end

-- The mouse wheel (onChange, VALUE: its direction): with a fish on, the reel's drag (up: tighter); else the next bait
-- you have. One step a notch.
function M.wheel(v)
  v = tonumber(v) or 0
  if v == 0 or menuOpen or clock - wheelAt < 0.12 then return end
  wheelAt = clock
  if st.phase == 'hooked' and st.fight then M.adjustDrag(v < 0 and -1 or 1) return end
  M.cycleBait(v < 0 and -1 or 1)
end

-- The drag a notch tighter (dir 1) or looser (-1), with a fish on: kept on this rod's reel for the next fight (saved
-- with the fight's end).
function M.adjustDrag(dir)
  local f = st.fight
  if menuOpen or st.phase ~= 'hooked' or not f then return end
  local before = f.drag
  local now = fight.setDrag(f, before + (dir == -1 and -1 or 1) * fight.DRAG_STEP)
  if math.abs(now - before) < 1e-6 then sfx.play('tick', 0.4) return end   -- (at the end of its travel)
  profile.setDrag(P(), profile.rod(P()).id, now)
  sfx.play('click', 0.6, now > before and 1.25 or 0.8)
  st.banner = string.format('Drag %d %%%s', math.floor(now * 100 + 0.5), fight.dragTight(now, f.stick) and ' · tight' or '')
  sendHud()
end

-- The next bait you have (dir: 1 on, -1 back): round the list, skipping what has run out; not with the line out.
function M.cycleBait(dir)
  if menuOpen then return end
  if lineOut() then st.banner = 'Reel in first' return end
  dir = dir == -1 and -1 or 1
  local p = P()
  local list, cur = gear.BAITS, 1
  for i, b in ipairs(list) do if b.id == p.bait then cur = i end end
  for k = 1, #list do
    local b = list[(cur - 1 + k * dir) % #list + 1]
    if b.id == 'none' or (p.baits[b.id] or 0) > 0 then
      profile.selectBait(p, b.id)
      save()
      sfx.play('tick')
      st.banner = 'Bait: ' .. b.name
      sendHud()
      return
    end
  end
end

function M.uiBringCooler()
  local id, why = M.bringCooler()
  return after(id ~= nil, why)
end

function M.uiRecoverCooler()
  local ok, why = M.recoverCooler()
  return after(ok, why, 'sell')
end

-- A container of yours (kind) set down beside you, when it isn't out (one that is out stays where it is).
function M.uiBringBox(kind)
  local id, why = M.bringBox(kind)
  return after(id ~= nil, why)
end

-- A container of yours left far behind brought to you, for a fee.
function M.uiRecoverBox(kind)
  local ok, why = M.recoverBox(kind)
  return after(ok, why, 'sell')
end

-- A bag of ice from your bag set down at your feet (to carry to the cooler).
function M.uiIceDown()
  local walker = player()
  if not (walker and walker.walking and items.canSpawn()) then return after(false, 'On foot only: get out (F)') end
  local rec, why = profile.drop(P(), 'ice')
  if rec then setDown(rec) end
  return after(rec ~= nil, why)
end

-- A thing packed in a car that isn't on this map (key, its i-th) set down at your feet.
function M.uiCarOut(key, i)
  local ok, why = outing.carOut(tostring(key), tonumber(i))
  return after(ok, why)
end

-- The boat left far behind, back in its bag at your feet, for a fee.
function M.uiRecoverBoat()
  local ok, why = outing.recoverBoat()
  return after(ok, why, 'sell')
end

function M.uiClose() if menuOpen then navigate('play') end end

-- Where the player stands for the spot log: { lat, lon } on BeamNG.Earth, else { level, x, y }; and which way they
-- look (° from north: on Earth from its transform, elsewhere the level's +y); nil without a player or camera.
local function standing()
  local p = player()
  local pos = p and p.pos or (core_camera and core_camera.getPosition())
  if not pos then return nil end
  local f = core_camera.getForward()
  local api = earthHas('transform')
  if api then
    local lat, lon, h = api.toGeo(pos.x, pos.y, pos.z)
    if lat then
      local x0, y0 = api.toGame(lat, lon, h)
      local x1, y1 = api.toGame(lat + 1e-3, lon, h)
      local heading = x0 and x1 and spots.heading(f.x, f.y, x1 - x0, y1 - y0) or nil
      return { lat = lat, lon = lon }, heading
    end
  end
  local level = getCurrentLevelIdentifier and getCurrentLevelIdentifier() or nil
  return { level = level, x = pos.x, y = pos.y }, spots.heading(f.x, f.y, 0, 1)
end

local function spotLog()
  local here, heading = standing()
  return spots.view(P(), here, { now = os.time(), heading = heading, imperial = settings and settings.getValue
    and settings.getValue('uiUnitLength') == 'imperial', weight = weightText })
end

-- Pin the spot where the journal's i-th recent catch was made.
function M.uiPinCatch(i)
  local c = P().recent[tonumber(i) or 0]
  if not c then return after(false, 'No such catch') end
  local pin, why = spots.pin(P(), spots.fromCatch(c, weightText), os.time())
  return after(pin ~= nil, why)
end

-- Pin where the player stands (named after the place there, on BeamNG.Earth).
function M.uiPinHere()
  local here = standing()
  if not here then return after(false, 'No spot to save here') end
  local api = earthHas('place')
  local place = api and api.place()
  if place then
    local parts = {}
    for _, k in ipairs({ 'place', 'region', 'country' }) do if place[k] then parts[#parts + 1] = place[k] end end
    here.name = place.street or place.place or place.region
    here.place = #parts > 0 and table.concat(parts, ', ') or nil
  end
  local pin, why = spots.pin(P(), here, os.time())
  return after(pin ~= nil, why)
end

function M.uiUnpin(id) return after(spots.unpin(P(), id), 'No such spot') end

-- BeamNG.Earth's GPS set to a pinned spot (its route on the roads, as its map's destination).
function M.uiGpsTo(id)
  local s = spots.find(P(), id)
  local api = earthHas('gps')
  if not (s and s.lat and api) then return after(false, 'GPS works only on BeamNG.Earth') end
  local ok, why = api.gpsSet(s.lat, s.lon, s.name)
  if ok then st.banner = 'GPS: ' .. (s.name or 'saved spot') end
  return after(ok == true, why or 'No route found')
end

-- (and to a market in the phone's list)
function M.uiGpsMarket(id)
  local ok, text = phone.gps(id)
  if ok then st.banner = 'GPS: ' .. text end
  return after(ok, text)
end

-- The phone's Events: a page opened (they begin), the GPS to one, checked in, a trip booked, on the map or not.
function M.uiEvents() M.events.opened() sendProfile() end
function M.uiEventGps(id)
  local ok, text = M.events.gps(id)
  if ok then st.banner = 'GPS: ' .. text end
  return after(ok, text)
end
function M.uiEventJoin(id) return after(M.events.join(id)) end
function M.uiEventTravel(id)
  local ok, why = M.events.travel(id)
  if ok and M.events.trip then st.banner = 'Trip booked: get in your car to set off' end
  return after(ok, why)
end
function M.uiEventMap(on) return after(M.events.setMap(on)) end

-- Everything you have to sell, wherever it is: what the phone prices at each market.
local function allCatch()
  local p, out = P(), {}
  for _, kind in ipairs(containers.KINDS) do
    for _, c in ipairs(profile.contents(p, kind)) do out[#out + 1] = c end
  end
  for _, it in pairs(items.all()) do
    if it.kind == 'fish' and not it.hanging and it.data then out[#out + 1] = it.data end
  end
  for _, c in ipairs(outing.fishInCars()) do out[#out + 1] = c end
  for _, e in ipairs(pockets.fish(p)) do out[#out + 1] = e.t.c end
  return out
end

function M.setupPhone()
  M.events.setup({ P = P, save = save, player = player, standing = standing, earth = earthHas, weight = weightText,
    send = function() if menuOpen then sendProfile() end end, toast = outing.toast, note = outing.note,
    banner = function(text) st.banner = text sendHud() end,
    wet = function() local p = player() if p then water.scan(clock, true, p.pos) end return water.count() > 0 end,
    dist = function(m) return locate.distText(m, imperialLength()) end })
  phone.setup({ P = P, player = player, hour = hourNow, air = airTemp, earth = earthHas, probe = probe,
    event = function(at) return M.events.effect(at) end,
    orders = ordersAt, at = function() return mk.at end, send = function() sendProfile() end,
    dist = function(m) return locate.distText(m, imperialLength()) end, trade = bag.trade,
    sites = function()
      local out = {}
      for _, s in ipairs(stalls.sites()) do
        local pos = stalls.gamePos(s)
        if pos then out[#out + 1] = { site = s, pos = pos } end
      end
      return out
    end,
    -- (what all you have would fetch there: the sum, how many fish, how many of them for its orders)
    quote = function(site)
      local list, orders, got = allCatch(), ordersAt(site)
      local sum, fills = 0, 0
      for _, q in ipairs(market.quoteAll(list, function(c) return kmFrom(c, site) end, orders, got)) do
        sum, fills = sum + q.price, fills + (q.order and 1 or 0)
      end
      return sum, #list, fills
    end })
end

-- The menu's view of the profile: money, the shop, the cooler, the journal.
local function profileView(err)
  local p = P()
  local out = { money = p.money, rod = p.rod, bait = p.bait, coolerLevel = p.coolerLevel,
    capacity = profile.capacity(p), totals = p.totals, error = err, difficulty = cfg.difficulty,
    hints = cfg.hints, sounds = cfg.sounds, detector = cfg.detector, mouseLook = cfg.mouseLook, share = cfg.share, rods = {}, baits = {}, coolers = {}, cooler = {}, journal = {},
    coolerValue = 0, openTab = menuTab }
  local lying = {}                                     -- (gear set down in the world: yours, not in the bag)
  for _, rec in ipairs(p.dropped) do lying[rec.kind .. ':' .. rec.id] = true end
  for _, r in ipairs(gear.RODS) do
    local gt = profile.setup(p, r.id)
    out.rods[#out.rods + 1] = { id = r.id, name = r.name, price = r.price, desc = r.desc, cast = gt.cast,
      holds = gear.holdsKg(gt.strength), reel = gt.reel.id, line = gt.line, owned = p.rods[r.id] == true, equipped = p.rod == r.id,
      lying = lying['rod:' .. r.id] == true, drag = profile.dragOf(p, r.id) or fight.DRAG }
  end
  local walker = player()
  out.walking = walker ~= nil and walker.walking == true
  -- the cooler set down somewhere in the world: where it is from you, and the offer to fetch it when it's far
  local here = walker and walker.pos or core_camera.getPosition()
  out.goals, out.cars, out.boat = outing.goalsView(), outing.carsView(here), outing.boatView(here)
  local where, dist, dir = coolerWhere(here)
  -- (packed in a car that isn't on this map, it can be set down here: dist nil)
  out.coolerOut, out.coolerWhere, out.coolerDir = dist ~= nil, where, dir
  out.coolerDist = dist and math.floor(dist + 0.5) or nil
  out.coolerRecover = dist ~= nil and dist > locate.RECOVER_M
  out.recoverPrice = locate.RECOVER_PRICE
  for _, b in ipairs(gear.BAITS) do
    out.baits[#out.baits + 1] = { id = b.id, name = b.name, price = b.price, pack = b.pack, desc = b.desc,
      count = b.id == 'none' and -1 or (p.baits[b.id] or 0), selected = p.bait == b.id, durable = b.durable == true,
      rig = tackle.terminal(b) }
  end
  for _, c in ipairs(gear.COOLERS) do
    local keep = not c.temp and 'no ice, air temperature'
      or string.format('with ice %d °C: keeps %dx longer', c.temp,
        math.floor(freshness.rate(20) / freshness.rate(c.temp) + 0.5))
    out.coolers[#out.coolers + 1] = { level = c.level, name = c.name, cap = c.cap, maxFish = c.maxFish,
      price = c.price, keep = keep, owned = c.level <= p.coolerLevel, next = c.level == p.coolerLevel + 1 }
  end
  -- each container: what's in it, how full, how cold, its ice, whether it's out in the world
  local air, wet = airTemp(), {}
  for id, it in pairs(items.all()) do
    if containers.isBox(it.kind) then wet[it.kind] = wet[it.kind] or items.wet(id) or false end
  end
  local function r1(x) return x and math.floor(x * 10 + 0.5) / 10 end
  -- what each catch fetches here (at a market: its price there, an order it fills, the far-catch bonus) and whether
  -- it can be sold now; the loose fish at the stall
  local quotes, loose = {}, {}
  out.sellValue, out.sellCount, out.stall = 0, 0, {}
  for _, s in ipairs(sellables()) do
    if s.src == 'item' or s.src == 'car' or s.src == 'pack' then loose[#loose + 1] = s
    else
      quotes[s.src] = quotes[s.src] or {}
      quotes[s.src][s.index] = s.q
    end
    out.sellValue, out.sellCount = out.sellValue + s.q.price, out.sellCount + 1
  end
  local stall = mk.at and stalls.stallOf(mk.at)
  out.boxes = {}
  for _, kind in ipairs(containers.KINDS) do
    local spec, list = profile.boxSpec(p, kind), profile.contents(p, kind)
    local state = kind == 'cooler' and p.boxes.cooler or nil
    local left = state and containers.iceLeft(state, air)
    local where, dist, _, car = boxWhere(here, kind)
    local b = { kind = kind, name = spec.name, owned = profile.owns(p, kind),
      out = wet[kind] ~= nil or (car ~= nil and car.veh ~= nil), inCar = car and car.name or nil, where = where,
      recover = dist ~= nil and dist > locate.RECOVER_M,
      wet = wet[kind] == true, kg = r1(profile.boxLoad(p, kind)), cap = spec.cap, maxFish = spec.maxFish,
      temp = r1(containers.temp(spec, state, air)), takesIce = containers.takesIce(spec),
      ice = state and r1(state.ice) or 0, iceHours = left and (left == math.huge and -1 or r1(left / 3600)) or nil,
      alive = containers.keepsAlive(spec, wet[kind] == true), count = #list, items = {}, value = 0,
      sellValue = 0, sellCount = 0 }
    if stall and #list > 0 then                        -- (at a market, one away from the stall: how to sell from it)
      local here, d = boxAtStall(stall, kind)
      if not here then
        b.stallNote = d and string.format('%d m from the stall: bring it within %d m to sell',
          math.floor(d + 0.5), market.SELL_RADIUS) or 'Not out: put it down by the stall to sell'
      end
    end
    local qs = quotes[kind] or {}
    for i, c in ipairs(list) do
      local grade, q = freshness.grade(c), qs[i]
      local price = q and q.price or freshness.price(c)
      b.items[i] = { index = i, id = c.id, name = c.name, value = price, grade = grade,
        weight = weightText(c.kg) .. (grade and (' · ' .. grade) or ''),
        gold = c.gold == true, trophy = c.trophy == true, junk = c.junk == true, tier = c.tier,
        place = c.place, sellable = q ~= nil, order = q and q.order ~= nil or false, away = q and q.away or false }
      b.value = b.value + price
      if q then b.sellValue, b.sellCount = b.sellValue + price, b.sellCount + 1 end
    end
    out.boxes[#out.boxes + 1] = b
    if kind == 'cooler' then out.cooler, out.coolerValue, out.coolerKg = b.items, b.value, b.kg end
  end
  for _, s in ipairs(loose) do
    local grade = freshness.grade(s.c)
    out.stall[#out.stall + 1] = { item = s.id, id = s.c.id, name = s.c.name, value = s.q.price, grade = grade,
      weight = weightText(s.c.kg) .. (grade and (' · ' .. grade) or ''), gold = s.c.gold == true,
      car = s.carName, pack = s.src == 'pack' or nil, junk = s.c.junk == true, tier = s.c.tier, sellable = true, order = s.q.order ~= nil, away = s.q.away or false }
  end
  out.market = marketBrief() or {}
  out.market.shop = shopHow() or false
  out.market.remote = cfg.remoteShop
  out.market.searching = stalls.searching()
  out.market.gps = (earthHas('gps') and mk.site and mk.site.lat) and true or false
  if mk.at then
    local orders, got = ordersAt(mk.at)
    out.market.day = market.state(p).day
    out.market.orders = {}
    for i, o in ipairs(orders) do
      out.market.orders[i] = { species = o.species, name = o.name, count = o.count, got = got[i] or 0,
        grade = o.grade, mult = o.mult, tier = o.tier }
    end
  end
  out.each = cfg.each ~= false
  out.modCars, out.remoteShop, out.road, out.roadHard = cfg.modCars, cfg.remoteShop, cfg.road and cfg.chosen, cfg.roadHard
  out.shopBoxes = {}
  for _, b in ipairs(gear.BOXES) do
    out.shopBoxes[#out.shopBoxes + 1] = { id = b.id, name = b.name, price = b.price, desc = b.desc, cap = b.cap,
      maxFish = b.maxFish, mass = b.mass, owned = profile.owns(p, b.id) }
  end
  out.ice = { count = p.ice, price = gear.ICE.price, kg = gear.ICE.kg, name = gear.ICE.name, desc = gear.ICE.desc,
    hours = containers.ICE_HOURS }
  for _, s in ipairs(species.LIST) do
    local j = p.journal[s.id]
    local kinds = {}
    for _, k in ipairs({ 'sea', 'lake', 'river' }) do if s.kinds[k] then kinds[#kinds + 1] = k end end
    out.journal[#out.journal + 1] = { id = s.id, name = s.name, tier = species.tier(s), caught = j ~= nil,
      count = j and j.count or 0, best = j and weightText(j.bestKg) or nil, bestPlace = j and j.bestPlace or nil,
      gold = j and j.gold == true or false, junk = s.junk == true, kinds = table.concat(kinds, ', '),
      hours = s.hours or 'any time', price = s.price, trophies = j and tonumber(j.trophies) or 0,
      trophyKg = not s.junk and weightText(species.trophyKg(s)) or nil }
  end
  out.spots = spotLog()                                -- (the journal's spot log: pinned spots and recent catches)
  out.gps = earthHas('gps') ~= nil
  -- the bag: what you have (rods, baits left, the bare hook), each with its hotbar slot; and the hotbar as laid out
  out.hotbar = M.hotbar()
  out.bag = {}
  for _, r in ipairs(gear.RODS) do
    if p.rods[r.id] then
      local rested = st.rest ~= nil and st.rest.rod == r.id
      out.bag[#out.bag + 1] = { kind = 'rod', id = r.id, name = r.name, slot = profile.slotOf(p, 'rod', r.id),
        inHand = st.phase ~= 'off' and p.rod == r.id and not rested, inRest = rested }
    end
  end
  -- camp gear (camp.lua): the shop's, and how many are in the bag (count) and lying in the world
  out.camp = {}
  for _, g in ipairs(camp.GEAR) do
    if camp.sold(g, M.trip.active()) or camp.count(p, g.id) > 0 then out.camp[#out.camp + 1] = { id = g.id, name = g.name, price = g.price, desc = g.desc, count = camp.count(p, g.id),
      lying = camp.lying(p, g.id) } end
  end
  for _, b in ipairs(gear.BAITS) do
    local n = b.id == 'none' and -1 or (p.baits[b.id] or 0)
    if n ~= 0 then
      out.bag[#out.bag + 1] = { kind = 'bait', id = b.id, name = b.name, count = n, durable = b.durable == true,
        slot = profile.slotOf(p, 'bait', b.id), onHook = p.bait == b.id }
    end
  end
  if menuOpen and not M.phoneUp then
    local ok, v = pcall(bag.view)
    if ok then out.inv = v else log('E', 'beamngFishing', 'the inventory: ' .. tostring(v)) end
  end
  if M.phoneUp then
    local ok, v = pcall(phone.view, M.phoneApp)
    if ok then out.phone = v else log('E', 'beamngFishing', 'the phone: ' .. tostring(v)) end
    ok, v = pcall(M.events.view)
    if ok and out.phone then out.phone.events = v elseif not ok then log('E', 'beamngFishing', 'the events: ' .. tostring(v)) end
    if out.phone then out.phone.trip = M.trip.view() end
  end
  return out
end

sendProfile = function(err)
  if guihooks then guihooks.trigger('BeamNGFishingProfile', profileView(err)) end
end

function M.requestProfile() sendProfile() end

------------------------------------------------------------------------------------------
-- every frame: the game (onUpdate) ...

-- The swing's power (0..1) after t s of holding: up to 1 in CHARGE_S, then held there.
function M.powerAt(t)
  return math.max(0, math.min(1, (tonumber(t) or 0) / M.CHARGE_S))
end

-- Moving off with the line out (faster than MAX_SPEED): forgiven for MOVE_GRACE_S, with a warning and the reel
-- clicking as line runs out; true once it's been too long. Stopping in time takes the warning away.
local function movedOff(dt, p)
  if p.speed <= (p.boat and boat.TROLL_MAX or M.MAX_SPEED) or (p.boat and st.phase == 'hooked') then
    endMoveWarn()                                      -- (a fish on tows the boat where it likes)
    return false
  end
  if not st.moveT then uiTimer, st.moveClick = 0, 0 end   -- (the HUD hears of it at once)
  st.moveT = (st.moveT or 0) + dt
  st.moveClick = st.moveClick - dt
  if st.moveClick <= 0 then
    st.moveClick = M.MOVE_CLICK_S
    sfx.play('click', 0.5, 1.5)
  end
  st.moveWarn = (p.boat and 'Slow down or the line comes in') or st.phase == 'hooked' and "Stand still or you'll lose the fish" or 'Stand still or the line comes in'
  return st.moveT >= M.MOVE_GRACE_S
end

-- The float wound in while the button is held (no bite yet): toward the player on the water, in when close or when it
-- reaches the bank.
local function retrieve(dt, p)
  local s = st.spot
  local d = vec3(p.pos.x - s.x, p.pos.y - s.y, 0)
  local len = d:length()
  if len <= M.RETRIEVE_IN_M then reelIn() sfx.play('click') return end
  local step = math.min(len, M.RETRIEVE_SPEED * dt)
  local x, y = s.x + d.x / len * step, s.y + d.y / len * step
  st.retrieveCheck = (st.retrieveCheck or 0) - dt
  if st.retrieveCheck <= 0 then                        -- (a probe is a raycast: five times a second)
    st.retrieveCheck = 0.2
    if not probe(x, y) then reelIn() sfx.play('click') return end
  end
  s.x, s.y = x, y
  rememberGeo(s)
end

-- On a river the current carries the float downstream (drift.lua), until shallows or the bank, the line's end or
-- DRIFT_MAX_M; a bite stops it (only 'waiting' and 'nibble' come here).
local function driftFloat(dt, p)
  local s = st.spot
  if not (s and s.kind == 'river') then return end
  local d = st.drift
  if not d then
    d = drift.new()
    st.drift = d
  end
  local flow = water.flowAt(s, s.name)
  local reach = profile.setup(P()).cast + drift.LINE_SLACK_M
  local dx, dy, wake = drift.step(d, dt, flow, { x = s.x - p.pos.x, y = s.y - p.pos.y }, reach)
  if not dx then return end
  local x, y = s.x + dx, s.y + dy
  d.check = (d.check or 0) - dt
  if d.check <= 0 then                                 -- (a probe is a raycast: five times a second ...)
    d.check = 0.2
    local look = d.speed * d.check + 0.3               -- (... so it looks as far ahead as it drifts till the next)
    local ahead = probe(x + flow.x * look, y + flow.y * look)
    if not ahead then drift.ground(d) return end
    s.z, s.depth = ahead.z, ahead.depth                -- (a river falls as it runs: the float with it)
  end
  s.x, s.y = x, y
  rememberGeo(s)
  if wake then visuals.effect('ripple', vec3(s.x, s.y, s.z), 0.25) end
  if not cfg.shownDriftHint then
    cfg.shownDriftHint = true
    saveSettings()
    hint('The current takes your float downstream. Cast upstream and let it run past you.', 6)
  end
end

-- Now and then while the float waits: the light on the water (by night), the water read again where it has moved to,
-- and the wait for a bite shortened or stretched by as much as they changed how keen the fish are.
local function refreshBite(dt)
  st.condAt = (st.condAt or 0) - dt
  if st.condAt > 0 then return end
  st.condAt = M.CONDITIONS_S
  local s = st.spot
  if s.qx and (s.x - s.qx) ^ 2 + (s.y - s.qy) ^ 2 > M.REREAD_M ^ 2 then
    s.quality = readWater(s.x, s.y) or s.quality
    s.qx, s.qy = s.x, s.y
  end
  local was = (st.light or 0) >= M.LIT
  st.light, st.lightBy = lightOn(s)
  if (st.light or 0) >= M.LIT and not was then
    uiTimer = 0
    if not cfg.shownLightHint then
      cfg.shownLightHint = true
      saveSettings()
      hint('Light on the water attracts night fish: they bite sooner.', 6)
    end
  end
  local a = species.activity(biteCtx())
  if st.phase == 'waiting' and st.waitAct and a > 0 and math.abs(a / st.waitAct - 1) > 1e-3 then
    st.wait = math.min(species.MAX_WAIT, st.wait * st.waitAct / a)
  end
  st.waitAct = a
end

-- The water read round the player while the rod is out (a point in view a second): where it's good, fish show now
-- and then, a ring where one rises or a small jump (scout.lua), never at the float.
local function scoutWater(p)
  if not scouting.sampleAt or clock - scouting.sampleAt >= scout.SAMPLE_EVERY_S then
    scouting.sampleAt = clock
    local f = vec3(core_camera.getForward().x, core_camera.getForward().y, 0)
    if f:length() > 1e-3 then
      f = f:normalized()
      local x, y = scout.candidate(rand, p.pos.x, p.pos.y, f.x, f.y, scout.MIN_R, profile.setup(P()).cast)
      local q, at = readWater(x, y)
      if q then scout.offer(scouting, x, y, at.z, q, clock) end
    end
  end
  local s, kind = scout.due(scouting, clock, rand, st.spot)
  if not s then return end
  local pos = vec3(s.x, s.y, s.z)
  if kind == 'jump' then
    local d = math.sqrt((s.x - p.pos.x) ^ 2 + (s.y - p.pos.y) ^ 2)
    visuals.effect('splash', pos, 0.25 + 0.2 * s.q)
    visuals.effect('ripple', pos, 0.6 + 0.3 * s.q)
    sfx.play('splash', 0.35 * math.max(0.2, 1 - d / 45), 1.35)
  else
    visuals.effect('ripple', pos, 0.45 + 0.35 * s.q)
  end
end

-- In the boat: the line out comes along behind once it's taut (boat.troll), its end over the water as deep as it is
-- there; a lure towed at a walking pace fishes as one wound in does (st.trolling). Towed onto the shallows, it comes in.
function M.towLine(dt, p)
  local s = st.spot
  if not (s and p.boat) then st.trolling = nil return end
  local d = math.sqrt((s.x - p.pos.x) ^ 2 + (s.y - p.pos.y) ^ 2)
  st.lineLen = st.reeling and math.min(st.lineLen or d, d) or st.lineLen or d
  local x, y, moved = boat.troll(s.x, s.y, p.pos.x, p.pos.y, st.lineLen)
  st.towV = (st.towV or 0) + (moved / math.max(1e-3, dt) - (st.towV or 0)) * math.min(1, dt * 2)
  st.trolling = st.towV >= boat.TROLL_MIN or nil
  if moved <= 0 then return end
  st.towCheck = (st.towCheck or 0) - dt
  if st.towCheck <= 0 then                             -- (a probe is a raycast: five times a second)
    st.towCheck = 0.2
    local w = probe(x, y)
    if not w then
      reelIn('Too shallow · line reeled in')
      st.banner = 'Too shallow · line reeled in'
      sfx.play('click')
      return
    end
    s.z, s.depth = w.z, w.depth
  end
  s.x, s.y = x, y
  rememberGeo(s)
end

local function updateWater(dt, p)
  if st.reeling and (st.phase == 'waiting' or st.phase == 'nibble') then retrieve(dt, p) end
  if st.spot and p.boat and st.phase ~= 'bite' then M.towLine(dt, p) end
  if not st.spot then return end
  local working = st.reeling or st.trolling == true    -- (the lure on the move, wound in or towed)
  local bait = profile.bait(P())
  if st.phase == 'waiting' or st.phase == 'nibble' then
    if tackle.terminal(bait) == 'float' then driftFloat(dt, p) end
    refreshBite(dt)
  end
  if st.pauseT and not st.reeling then st.pauseT = st.pauseT + dt end
  st.pullT = working and (st.pullT or 0) + dt or 0          -- (how long this pull has lasted)
  if bait.lure and working then                        -- (a lure wound in: small rings where the line cuts the water)
    st.wakeAt = (st.wakeAt or 0) - dt
    if st.wakeAt <= 0 then
      st.wakeAt = M.WAKE_S
      visuals.effect('ripple', vec3(st.spot.x, st.spot.y, st.spot.z), 0.15)
    end
  end
  if st.phase == 'waiting' then
    -- the bite clock: a lure's runs fast while it moves (and faster just after it stops), slow while it lies still
    st.wait = st.wait - dt * tackle.biteClock(bait, working, st.pauseT)
    if st.wait <= 0 then
      if (st.nibbles or 0) > 0 then
        st.nibbles = st.nibbles - 1
        setPhase('nibble')
        sfx.play('nibble')
        if st.rest then bell(0.55) end                 -- (a ting: something's at it)
        visuals.effect('ripple', vec3(st.spot.x, st.spot.y, st.spot.z), 0.35)
      else
        local holding = st.reeling
        setPhase('bite')
        sfx.play('bite')
        sfx.play('biteCue')
        if st.rest then
          bell(1)
          st.bellAt = camp.BELL_EVERY_S
          st.banner = 'Bell: a bite on your rod!'
        end
        visuals.effect('splash', vec3(st.spot.x, st.spot.y, st.spot.z), 0.45)
        visuals.effect('ripple', vec3(st.spot.x, st.spot.y, st.spot.z), 0.8)
        if holding then                                -- the button already down: hooked, as if clicked
          strike()
          st.reeling = st.phase == 'hooked'
        elseif not hudMounted then
          message('Bite! Click to strike!', 1.5)
        end
      end
    end
  elseif st.phase == 'nibble' then
    if st.t >= M.NIBBLE_S then
      setPhase('waiting')
      local lo, hi = 0.6, 2.0
      if st.rest then lo, hi = camp.REST_NIBBLE_WAIT[1], camp.REST_NIBBLE_WAIT[2] end
      st.wait = lo + rand() * (hi - lo)
    end
  elseif st.phase == 'bite' then
    if st.rest then                                    -- (the bell rings on while it has the bait)
      st.bellAt = (st.bellAt or 0) - dt
      if st.bellAt <= 0 then
        st.bellAt = camp.BELL_EVERY_S
        bell(1)
      end
    end
    if st.t >= strikeWindow() then
      local lure = bait.lure
      profile.useBait(P())                             -- it took the bait (a lure stays on)
      save()
      setPhase('waiting')
      scheduleBite()
      st.banner = lure and 'Missed · the fish let go of the lure' or 'Missed · bait taken'
      message(st.banner .. '.', 3)
      sfx.play('fail')
    end
  end
end

-- The flat way from the player to the fish on the line: toward where it was hooked, swung off to its side by its runs.
local function fishDir(p)
  local away = flatDir(p.pos, st.spot) or vec3(0, 1, 0)
  local side = st.fight and st.fight.side or 0
  return side ~= 0 and rig.rotate(away, vec3(0, 0, 1), -side) or away
end

-- How far the rod (the view: it is held in front of you) points off the line to the fish (rad, + to its right).
local function rodOff(p)
  local cam = rig.cameraFrame(core_camera.getPosition(), core_camera.getQuat())
  local v = vec3(cam.fwd.x, cam.fwd.y, 0)
  if v:length() < 1e-3 then return 0 end
  v = v:normalized()
  local d = fishDir(p)
  return math.atan2(v:dot(vec3(d.y, -d.x, 0)), v:dot(d))
end

-- In the boat with a fish on: it tows you (boat.towForce by the line's tension), so where it is goes along ahead of you,
-- the line's length away, as long as there's water there.
function M.towed(dt, p)
  local f, s = st.fight, st.spot
  local d, want = flatDir(p.pos, s) or vec3(0, 1, 0), math.max(2, f.dist)
  local x, y = p.pos.x + d.x * want, p.pos.y + d.y * want
  st.towCheck = (st.towCheck or 0) - dt
  if st.towCheck <= 0 then
    st.towCheck = 0.25
    local w = probe(x, y)
    st.towOk = w ~= nil
    if w then s.z, s.depth = w.z, w.depth end
  end
  if not st.towOk then return end
  s.x, s.y = x, y
  rememberGeo(s)
  local dir = fishDir(p)
  boat.pull(dir.x, dir.y, boat.towForce(f.tension, f.fish.kg))
end

local function updateFight(dt, p)
  local f = st.fight
  st.rodOff = rodOff(p)
  local r = fight.step(f, dt, st.reeling, rand, st.rodOff)
  if p.boat and not r then M.towed(dt, p) end
  st.bankAt = (st.bankAt or 0) - dt
  if not r and f.side ~= 0 and f.dist > 4 and st.bankAt <= 0 then   -- (swung toward the bank: it turns back)
    st.bankAt = M.BANK_CHECK_S
    local at = vec3(p.pos.x, p.pos.y, 0) + fishDir(p) * f.dist
    if not probe(at.x, at.y) then fight.turnBack(f) end
  end
  for _, e in ipairs(fight.takeEvents(f)) do
    if e == 'jump' and not st.jump then st.jump = { t = 0 } end
  end
  local moved = (st.lastDist or f.dist) - f.dist
  st.lastDist = f.dist
  st.lineIn = dt > 0 and math.max(0, moved / dt) or 0  -- (m/s of line wound in: the handle goes round with it)
  if r == 'landed' then land()
  elseif r == 'snapped' then sfx.play('snap') lose('Line snapped · let go of the button when the fish runs', true)
  elseif r == 'spooled' then                           -- (much too big for the tackle: said, with what it holds)
    sfx.play('snap')
    lose('Line ran out · ' .. (f.held < 0.6 and string.format('fish %s, tackle holds %s', M.weightRound(f.fish.kg),
      M.weightRound(gear.holdsKg(profile.setup(P(), st.rest and st.rest.rod).strength))) or 'fish lost'), true)
  elseif r == 'escaped' then lose('Slack line · fish lost') end
end

-- The air's temperature (°C): BeamNG.Earth's weather where it has it, else the game's, else a mild day.
airTemp = function()
  local wapi = earthHas('weather')
  local w = wapi and wapi.weather()
  if w and tonumber(w.tempC) then return w.tempC end
  local env = rawget(_G, 'core_environment')
  local k = env and env.getTemperatureK and env.getTemperatureK()
  if tonumber(k) and k > 150 then return k - 273.15 end
  return freshness.AIR_C
end

-- The rain now (0..1): BeamNG.Earth's weather, looked at now and then (elsewhere: none).
local rainAt, rainIs = -99, 0
function M.rainNow()
  if clock - rainAt > 5 or clock < rainAt then
    rainAt = clock
    local wapi = earthHas('weather')
    local w = wapi and wapi.weather()
    rainIs = w and tonumber(w.rain) or 0
  end
  return rainIs
end

-- Time passing for the catch (a second at a time): the cooler's on ice, the fish lying about or in your hands in the
-- air, the one on the line (the hanging item's data is that same record); the cooler saved now and then.
local ageAt, ageSaveAt = 0, 0
local function ageCatch(dt)
  ageAt = ageAt + dt
  if ageAt < 1 then return end
  dt, ageAt = ageAt, 0
  local air, pr = airTemp(), P()
  local wet = {}                                       -- (the keepnet set in the water: its fish stay alive)
  for id, it in pairs(items.all()) do
    if it.kind == 'keepnet' and items.wet(id) then wet.keepnet = true end
  end
  profile.age(pr, dt, air, wet)                        -- (the containers: the cooler's ice melts, live fish kept)
  for _, it in pairs(items.all()) do
    if it.kind == 'fish' then freshness.age(it.data, dt, air) end
  end
  local packed = outing.age(dt, air)                   -- (the fish lying loose in your cars, and in your slots)
  packed = pockets.age(pr, dt, air) or packed
  if st.catchRecord and not st.hangItem then freshness.age(st.catchRecord, dt, air) end
  ageSaveAt = ageSaveAt + dt
  if ageSaveAt > 60 and not M.passing then
    ageSaveAt = 0
    weighBox('cooler')                                 -- (lighter as its ice melts)
    local any = packed or pr.boxes.cooler.ice > 0
    for _, kind in ipairs(containers.KINDS) do any = any or #profile.contents(pr, kind) > 0 end
    if any then save() end
  end
end

-- Time passing for the camp gear (a second at a time): a minnow trap in the water (it.wet: how long, it.waterZ: the
-- surface over it, it.lookPos: its float there, where it's looked at) fills with minnows (forage.lua).
local campAt = 0
local function tickCamp(dt)
  campAt = campAt + dt
  if campAt < 1 then return end
  dt, campAt = campAt, 0
  local part
  for id, it in pairs(items.all()) do
    if it.kind == 'trap' then
      local f = items.carried() ~= id and items.frame(id)
      local w = f and not (it.tether and it.tether.deck) and probe(f.centre.x, f.centre.y)
      if w and f.centre.z < w.z - 0.05 then
        it.wet, it.waterZ = (it.wet or 0) + dt, w.z
        it.lookPos = vec3(f.centre.x, f.centre.y, w.z)
        if it.wet >= forage.TRAP_SETTLE_S then
          part = part or species.dayPart(hourNow())
          if forage.trapStep(it.data, dt, { kind = w.kind, part = part }, rand) > 0 then save() end
        end
      else
        it.wet, it.waterZ, it.lookPos = nil, nil, nil
      end
    end
  end
end

-- (what evening.lua asks of the bank)
M.bankNow = { up = vec3(0, 0, 1), surfaceAt = water.surfaceAt, ground = groundZ,
  wet = function(x, y) return probe(x, y) ~= nil end,
  waterZ = function(x, y) local w = probe(x, y) return w and w.z end }

-- The chair, the fire, the tent (campsite.lua) and the bank's sounds (evening.lua). (Not in onUpdate itself: Lua allows a
-- function 60 names from outside.)
function M.tickCampsite(dt, walker, camPos, camFwd)
  if dt > 0 then
    M.campsite.update(dt, walker)
    if walker and walker.walking then
      local o = M.bankNow
      o.pos, o.fwd, o.clock = camPos, camFwd, clock
      if clock - (o.at or -9) >= 1 or clock < o.at then  -- (the hour and the weather: once a second)
        o.at, o.hour, o.tempC, o.rain = clock, hourNow(), airTemp(), M.rainNow()
      end
      M.evening.update(dt, o)
    end
  end
  setMap('BeamNGFishingSeat', M.campsite.seated() and not menuOpen)
end

local function onUpdate(dtReal, dtSim)
  if (dtSim or 0) > 0 or st.phase == 'off' then clock = clock + (dtReal or 0) end   -- (stops when paused)
  gameT = gameT + (dtSim or 0)
  if relock then relock = false updateMouse() end
  -- never seated in an item (they are vehicles: the game could put you in one): back on foot
  local pv = getPlayerVehicle and getPlayerVehicle(0)
  if pv and pv:getJBeamFilename() == items.MODEL and rawget(_G, 'gameplay_walk') and gameplay_walk.setWalkingMode then
    pcall(gameplay_walk.setWalkingMode, true, nil, nil, true)
  end
  sfx.update(dtReal or 0)
  M.session.frame(dtReal or 0)                         -- (the others on a server)
  local walker = player()
  local walking = walker ~= nil and walker.walking     -- (seated in the boat too: player().boat)
  anim.boat = walker ~= nil and walker.boat == true
  if walker and not M.begun then M.begun = true outing.begin() end   -- (the goals an older save has met; a boat left out)
  updateMarket(M.trip.resting() and 0 or dtSim, dtReal, walker, walking)   -- (the stalls, and whether you're at one)
  setMap('BeamNGFishingWalk', walking)                -- the hotbar's keys only on foot
  setMap('BeamNGFishingBag', walking or M.inCar(walker))   -- the inventory's and the phone's in a car too
  setCamerasBlocked(walking)
  if walking ~= st.wasWalking then
    if st.wasWalking ~= nil then M.unpress() end
    st.wasWalking = walking
    updateMouse()
  end
  M.barThere(walking)
  M.heedFocus()
  -- the game's vehicle triggers (doors, the boot) switch off while the mouse is locked: ours is a look-round lock
  -- with the cursor at the centre, so they stay on (aimed at the screen's middle). With something in your hands they're
  -- off: a click on a door's handle puts it down, as anywhere, and E opens the door.
  M.handles(walking and items.carried() ~= nil)
  -- the items: what the eyes rest on, the one carried (on foot); the landed fish (always: one in a car's boot flops
  -- too, and goes into a cooler it lands on)
  local camPos, camFwd = core_camera.getPosition(), core_camera.getForward():normalized()
  -- (the water round you: on foot, for what lies about, for the boat, whatever the rod does, and for the phone's forecast in a car)
  if (dtSim or 0) > 0 and (walking or M.phoneUp or next(items.all()) or boat.out()) then
    water.scan(clock, nil, walker and walker.pos or camPos)
  end
  if walking and (dtSim or 0) > 0 then
    st.lookAt = (st.lookAt or 0) - (dtReal or 0)
    if st.lookAt <= 0 then
      st.lookAt = 0.07
      local look = (not menuOpen) and items.lookAt(camPos, camFwd) or nil
      -- (no item there: a market's stall, its card as an item's; E there opens the tackle box at the market)
      local mate = M.sharing.look(walker, camPos, camFwd, look ~= nil or menuOpen)   -- (another angler, a thing of theirs)
      local stall = not look and not st.lookTheirs and not items.carried() and not menuOpen and stalls.lookAt(camPos, camFwd) or nil
      -- (nor a stall: the boat, or a car to pack or unpack, with no rod in the hands)
      local packed = not look and not stall and not menuOpen and outing.sees(camPos, camFwd)      -- (what lies in an open boot, before the car's own cards)
      local own = M.hands.look(camPos, camFwd, not look and not stall and not packed and not menuOpen and (st.phase == 'off' or st.rest ~= nil or items.carried() ~= nil))
      local rest = not M.hands.looking()               -- (what a looker sees comes before the boat, and the car as a place to pack)
      local other = outing.look(walker, camPos, camFwd, rest and not look and not stall and not menuOpen
        and (st.phase == 'off' or st.rest ~= nil or items.carried() ~= nil), rest and items.carried() ~= nil and not menuOpen)
      if look ~= st.lookItem or stall ~= st.lookMarket or other or mate or own then
        st.lookItem, st.lookMarket, uiTimer = look, stall, 0
        if st.phase == 'off' then sendHud(walker) end       -- (the label at the crosshair at once)
      end
    end
    -- (not while a fish is on: the left mouse reels then, whatever's looked at; but kept for the press that began
    -- here, so it's heard let go)
    local grab = (M.hands.looking() ~= nil or st.lookItem ~= nil or st.lookMarket ~= nil or st.lookTheirs ~= nil or items.carried() ~= nil or st.lookBoat == true or outing.seenAt ~= nil) and not menuOpen
      and (st.phase ~= 'hooked' or st.takeHeld == true or items.carried() ~= nil) or st.forRod == true
    if grab ~= (maps.BeamNGFishingGrab or false) then
      if grab then setMap('BeamNGFishingGrab', false) end   -- (pushed again: on top of the rod's map)
      setMap('BeamNGFishingGrab', grab)
    end
    -- (the throw: only with something in your hands. Over the view's own look, unless that's how you look round)
    setMap('BeamNGFishingThrow', items.carried() ~= nil and not menuOpen and not menuActionActive, cfg.mouseLook)
    setMap(outing.CAR_MAP, st.lookCar ~= nil and items.carried() == nil and not menuOpen)
    updateGround(walker, camPos, camFwd)
    if (dtSim or 0) > 0 then updateDig(dtSim, walker) end
  else
    -- (off the hotbar: back there. The game only paused: it stays in your hands)
    if not walking and items.carried() and not (M.home() and M.pocket()) then items.drop() end
    if maps.BeamNGFishingGrab then setMap('BeamNGFishingGrab', false) end
    setMap('BeamNGFishingThrow', false)
    st.lookItem, st.lookMarket, st.lookTheirs, st.lookMate = nil, nil, nil, nil
    outing.unlook()
    M.hands.unlook()
    setMap(outing.CAR_MAP, false)
    if walking ~= true then
      ground = nil
      if dig.active then stopDig() end
      setMap('BeamNGFishingDig', false)
    end
  end
  if maps.BeamNGFishingRotate and (not items.carried() or M.hands.held() and not M.hands.turns()) then setMap('BeamNGFishingRotate', false) end
  if (dtSim or 0) > 0 then
    M.hands.update(dtSim, camPos, camFwd)
    items.update(dtSim, camPos, camFwd)
    if not M.trip.resting() then ageCatch(dtSim) tickCamp(dtSim) end
  end
  outing.update(dtReal, dtSim or 0, walker)            -- (the boat, the car, a goal's toast)
  M.tickCampsite(M.trip.resting() and 0 or dtSim or 0, walker, camPos, camFwd)
  M.events.update(dtReal, dtSim or 0)
  M.first.update(dtReal, walker)
  M.trip.update(dtReal, dtSim or 0, walker)
  M.tickBurden(dtReal, walker, walking)
  M.torch.update(dtReal, { eye = camPos, fwd = camFwd, walking = walking and not (commands and commands.isFreeCamera and commands.isFreeCamera()), strength = M.lampStrength() })
  if walking and not M.torch.on and not M.lampTold and M.dark() then   -- (the first time it's dark)
    M.lampTold = true
    hint('Too dark? Turn on your lamp: N', 7)
  end
  if M.phoneUp and menuOpen then phone.update(dtReal) end
  if M.mapT then openMap(dtReal) end
  M.tickBook(dtReal)
  -- a banner shows for BANNER_S, whatever the rod is doing (a new one starts its own time)
  if st.banner ~= bannerShown then bannerShown, bannerAt = st.banner, clock end
  if st.banner and clock - bannerAt > M.BANNER_S then st.banner, bannerShown = nil, nil end
  -- the hotbar on foot, a couple of times a second (and in a car, the rod left in its rest: the HUD hears it)
  if clock - idleHudAt > 0.5 and (st.phase == 'off' or (st.rest and not walking)) then
    idleHudAt = clock
    sendHud(walker)
  end
  if st.phase == 'off' then return end
  if st.rest and not checkRest() then return end      -- (the stick knocked over or gone: the rod back in the bag)
  if not walking then
    if st.rest then                                    -- (in a car: the line in, the rod left in its rest)
      if lineOut() then
        reelIn('Too far from the rod · line reeled in')
        st.banner = 'Too far from the rod · line reeled in'
      end
      return
    end
    -- in a car (or the free camera): the rod goes away
    stowRod(st.phase == 'hooked' and 'Rod put away · fish lost' or nil)
    return
  end
  local api = earthHas('rebase')
  if api and api.rebasing() then return end            -- positions mean nothing for a frame
  local dt = dtSim or 0
  if dt <= 0 then return end                           -- paused
  st.t = st.t + dt
  water.scan(clock, nil, walker.pos)
  local p = walker
  if not p then
    if st.phase ~= 'ready' then reelIn() end
    return
  end

  local ph = st.phase
  if st.moveT and ph ~= 'waiting' and ph ~= 'nibble' and ph ~= 'bite' and ph ~= 'hooked' then endMoveWarn() end
  if st.phase == 'charging' then
    st.power = M.powerAt(st.t)
  elseif st.phase == 'flying' then
    if st.t >= st.flight.time then
      st.flight = nil
      if st.landing then
        st.spot, st.landing = st.landing, nil
        local wapi = earthHas('weather')
        local w = wapi and wapi.weather()
        st.rain = w and w.rain or 0
        st.tempC = w and tonumber(w.tempC) or nil       -- (the climate: Earth's real air; a stock map's: unknown)
        local s = st.spot
        s.quality, s.qx, s.qy = readWater(s.x, s.y, s), s.x, s.y
        st.light, st.lightBy = lightOn(s)
        st.lineLen = math.sqrt((s.x - p.pos.x) ^ 2 + (s.y - p.pos.y) ^ 2) + 0.5   -- (the line out: a little slack)
        st.condAt, st.drift = M.CONDITIONS_S, nil       -- (a new float: its own drift, not the last catch's)
        setPhase('waiting')
        scheduleBite()
        sfx.play('plop')
        M.evening.splashAt(st.spot)
        visuals.effect('ripple', vec3(st.spot.x, st.spot.y, st.spot.z), 0.6)
        visuals.effect('splash', vec3(st.spot.x, st.spot.y, st.spot.z), 0.3)
      else
        local text = st.why == 'shallow' and 'Too shallow · cast farther out' or 'Landed on dry land'
        clearLine()
        st.result = { lost = false, text = text }
        setPhase('result')
        st.t = M.RESULT_S - 1.2
        message(text .. '.', 3)
        sfx.play('fail')
      end
    end
  elseif st.phase == 'waiting' or st.phase == 'nibble' or st.phase == 'bite' then
    if st.rest then                                    -- (the hands free: walk about, but not far)
      if (restDist(p) or 0) > camp.REST_LEASH_M then
        reelIn('Too far from the rod · line reeled in')
        st.banner = 'Too far from the rod · line reeled in'
      else
        updateWater(dt, p)
      end
    elseif movedOff(dt, p) then
      reelIn('You moved · line reeled in')
      st.banner = 'You moved · line reeled in'
    else updateWater(dt, p) end
  elseif st.phase == 'hooked' then
    if movedOff(dt, p) then lose('You moved · fish lost')
    else updateFight(dt, p) end
  elseif st.phase == 'landing' then
    -- on the line until taken off by hand; a while on, it may wriggle off the hook (junk doesn't)
    local fight = st.catchRecord and freshness.vigour(st.catchRecord) or 0
    if st.catch and not st.catch.junk and st.t > M.HANG_GRACE_S and rand() < M.SLIP_PER_S * fight * dt then
      local name = st.catch.name
      freeCatch('slip')
      message(name .. ' got off the hook', 3, true)
    end
  elseif st.phase == 'result' then
    if st.t >= M.RESULT_S then reelIn() end
  end
  if st.moveT then st.banner = st.moveWarn end         -- (kept up while you move)
  if st.phase ~= 'off' and st.phase ~= 'bite' and st.phase ~= 'hooked' and st.phase ~= 'landing' then scoutWater(p) end

  uiTimer = uiTimer - (dtReal or 0)
  if uiTimer <= 0 then
    local fast = st.phase == 'charging' or st.phase == 'bite' or st.phase == 'hooked'
    uiTimer = fast and M.UI_FAST_S or M.UI_EVERY_S
    sendHud(p)
  end
end

------------------------------------------------------------------------------------------
-- ... and the picture (onPreRender: after the camera moved, so nothing lags a frame behind it)

local function pitchTarget()
  local ph = st.phase
  if st.rest then return camp.REST_PITCH end            -- (lying in the stick's fork; a bite bends its tip: draw)
  if ph == 'charging' then return 0.55 + 1.45 * (st.power or 0) end     -- swung back over the shoulder
  if ph == 'flying' then return st.t < 0.25 and 0.05 or 0.4 end
  if ph == 'waiting' or ph == 'nibble' then return 0.42 end
  if ph == 'bite' then return 0.55 end
  if ph == 'hooked' then return 0.66 + 0.16 * math.min(1.2, st.fight and st.fight.tension or 0) end
  if ph == 'landing' then return 0.55 end                -- (as when ready: the tip, and the fish under it, in view)
  return 0.55
end

-- The fish while it fights: where the fight has it (toward the spot from the player, swung off to the side by its runs, at
-- the line's length), swimming there (angler.lua): its position, forward and up.
local function fishPose(p, dt)
  local f, away = st.fight, fishDir(p)
  local at = vec3(p.pos.x, p.pos.y, 0) + away * f.dist
  -- how deep it is where the fish is; no water there: it's drawn up on the bank, over the ground
  local z, now = st.spot.z, M.angler.fishAt() or at
  local g = be and be.getSurfaceHeightBelow and be:getSurfaceHeightBelow(vec3(now.x, now.y, z + 2))
  local depth = g and g > -1e5 and z - g or st.spot.depth
  local aground = depth < 0.03 and not p.boat
  f.aground = aground
  local pos, fwd, back = M.angler.moveFish(dt, f, at.x, at.y, away, aground and g + M.AGROUND_M or z, depth, st.jump, aground)
  if st.jump and st.jump.done then st.jump = nil end
  st.fishPos, anim.heading = pos, vec3(fwd.x, fwd.y, 0)
  return pos, fwd, back
end

-- keep: the models drawn this frame (a set, filled in: the camp gear's are in it already)
local function draw(dtReal, keep)
  local p = player()
  if not st.rest and not (p and p.walking) then return end   -- (onUpdate puts the rod away; one in its rest stays)
  local cam, hand
  if st.rest then                                      -- the rod in its rest: posed from the stick's fork
    local rf = items.frame(st.rest.id)
    if not rf then return end
    local top, sup = restTop(rf)
    cam, hand = camp.restFrame(top, sup, st.spot and vec3(st.spot.x - top.x, st.spot.y - top.y, 0) or nil, rf.y)
  else
    cam, hand = viewFrame(p)
  end
  local dt = paused() and 0 or math.min(0.05, dtReal or 0)   -- (paused: everything holds still)
  local gt = profile.setup(P(), st.rest and st.rest.rod)
  local rod = gt.rod
  keep = keep or {}
  local ph = st.phase
  local up = vec3(0, 0, 1)

  -- the rod's motion: a spring to the phase's pitch, sway as you walk, a shake under strain
  anim.pitch, anim.pitchV = rig.spring(anim.pitch, anim.pitchV, pitchTarget(), ph == 'flying' and 160 or 60, dt)
  local bob = not st.rest and not p.boat and p.speed > 0.3 and math.sin(clock * 9) * 0.012 * math.min(1, p.speed / 2) or 0
  local breathe = st.rest and 0 or math.sin(clock * 1.3) * 0.006
  local offset = cam.up * (bob + breathe)
  local tension = st.fight and st.fight.tension or 0
  if ph == 'hooked' and dt > 0 then
    local shake = 0.004 * tension * tension
    offset = offset + vec3((rand() - 0.5) * shake, (rand() - 0.5) * shake, (rand() - 0.5) * shake)
  end
  if ph == 'charging' and not st.rest then             -- (the arms swung up and back with the rod)
    offset = offset + cam.up * (0.10 * (st.power or 0)) - cam.fwd * (0.12 * (st.power or 0))
  end
  local working = st.reeling or st.trolling == true    -- (a lure on the move: wound in, or towed behind the boat)
  local crank, spool = M.angler.reel(dt, { phase = st.rest and 'off' or ph, working = st.reeling, inward = st.lineIn, turn = gt.turn, tone = gt.tone,
    outward = ph == 'hooked' and st.fight and st.fight.lineOut or 0 })

  -- what is on the line (as cast, while it is out) and its model: the float, a lure or a lead (the float's model
  -- until theirs are built)
  local out = ph == 'flying' or ph == 'waiting' or ph == 'nibble' or ph == 'bite' or ph == 'hooked'
  local term = out and st.term or tackle.terminal(profile.bait(P()))
  local shape = term == 'float' and 'bobber' or visuals.shapeOr(term, 'bobber')
  local eye = M.TACKLE_EYE[shape] or 0.09
  local inWater = (ph == 'waiting' or ph == 'nibble' or ph == 'bite') and st.spot

  -- where the line goes: the float (a lure just under the surface; a lead's line into the water), or the fish
  local floatPos, fishPos, fishFwd, fishUp
  if ph == 'flying' and st.flight then
    local fl = st.flight
    local u = math.min(1, st.t / fl.time)
    floatPos = fl.from + (fl.to - fl.from) * u + vec3(0, 0, fl.dist * 0.22 * 4 * u * (1 - u))
  elseif inWater and term == 'lure' then
    -- wound in, it runs just under the surface; let be, it flutters down
    local s = st.spot
    local want = working and M.LURE_DEPTH or math.min(M.LURE_SINK_MAX, math.max(M.LURE_DEPTH, (s.depth or 1) - 0.1))
    local d = anim.lureDepth or 0
    anim.lureDepth = d + math.max(-2 * dt, math.min(M.LURE_SINK * dt, want - d))
    local z = s.z - anim.lureDepth
    if ph == 'bite' then z = z - 0.05 * math.abs(math.sin(st.t * 24)) end
    floatPos = vec3(s.x, s.y, z)
  elseif inWater and term == 'sinker' then
    floatPos = vec3(st.spot.x, st.spot.y, st.spot.z)  -- (where the line goes in: the lead lies on the bottom under it)
  elseif inWater then
    local s = st.spot
    local z = s.z + 0.012 * math.sin(clock * 2.3)
    if ph == 'nibble' then z = s.z - 0.03 * math.abs(math.sin(st.t * 28)) end
    if ph == 'bite' then z = s.z - 0.09 - 0.02 * math.sin(st.t * 20) end
    floatPos = vec3(s.x, s.y, z)
  elseif ph == 'hooked' and st.fight and st.spot then
    fishPos, fishFwd, fishUp = fishPose(p, dt)
  end

  -- the load on the rod's tip: with no float, a bite shows there (a lead's line: it knocks on a nibble, pulls round
  -- on the bite; a lure pulls it a little while it is wound); in its rest a bite pulls the tip down, jerking, and a
  -- nibble twitches it
  local tipLoad = ph == 'hooked' and math.max(0.05, tension + M.angler.shake()) or (ph == 'bite' and 0.25 or 0.05)
  if inWater and term == 'sinker' then
    tipLoad = ph == 'bite' and (0.7 + 0.1 * math.sin(st.t * 20))
      or (ph == 'nibble' and (0.3 + 0.25 * math.abs(math.sin(st.t * 28))) or 0.2)
  elseif inWater and term == 'lure' and working then
    tipLoad = 0.2
  end
  if st.rest then
    if ph == 'bite' then tipLoad = 0.45 + 0.3 * math.sin(st.t * 22)
    elseif ph == 'nibble' then tipLoad = 0.05 + 0.3 * math.abs(math.sin(st.t * 28)) end
  end
  local pose = { pitch = anim.pitch, yaw = st.rest and 0 or rig.YAW, roll = not hand and rig.ROLL or 0, offset = offset,
    hand = hand, model = rod.id, reel = gt.reel.id, crank = crank, spool = spool, tension = tipLoad }
  local _, tip0 = rig.pose(cam, pose)
  local target = fishPos or floatPos
  if target then pose.line = (target - tip0):normalized() end
  local frames, tip = rig.pose(cam, pose)
  st.tip = tip

  M.angler.drawRod(keep, rod.id, gt.reel.id, frames, tip, not hand, cam)
  if M.company.connected() then                        -- (the others see it too)
    M.company.show({ phase = ph, cam = st.rest and { pos = hand, fwd = cam.fwd } or hand and { pos = p.eye, fwd = cam.fwd } or cam,
      rest = st.rest ~= nil, rod = rod.id, reel = gt.reel.id, pitch = anim.pitch, load = tipLoad, crank = crank, spool = spool,
      pull = ph == 'hooked' and tension or 0.2, kind = fishPos and 'fish' or shape == 'bobber' and 'bobber' or term == 'lure' and 'lure' or 'sinker',
      at = target, fish = fishPos and { id = st.fish.id, len = st.fish.len, gold = st.fish.gold, fwd = fishFwd, up = fishUp } or nil })
  end
  if st.rest then                                      -- the bite bell clipped to the tip, swinging when it rings
    local swing = (ph == 'bite' and 0.6 * math.sin(st.t * 31)) or (ph == 'nibble' and 0.3 * math.sin(st.t * 31)) or 0
    local bup = rig.rotate(up, cam.right, swing)
    visuals.place('bell', 'bell', { pos = tip, fwd = rig.upFor(bup, cam.fwd), up = bup }, 1)
    keep.bell = true
  end

  if ph == 'landing' and st.catch and st.hangItem and items.get(st.hangItem) then
    -- the physical fish on the line: its head held at the hook under the tip, thrashing (its controller), weaker as it
    -- tires; the line to its mouth
    local hook = tip - vec3(0, 0, M.HANG_LINE)
    items.hang(st.hangItem, hook, st.catchRecord and freshness.vigour(st.catchRecord) or 0)
    visuals.drawLine(tip, items.mouth(st.hangItem) or hook, 0.9)
    st.flapAt = (st.flapAt or 0) - dt
    if st.flapAt <= 0 and not st.catch.junk then
      st.flapAt = 0.5 + math.random() * 1.2
      sfx.play('flap', 0.3 + 0.4 * math.max(0, 1 - st.t / 40))
    end
  elseif ph == 'landing' and st.catch then
    -- (drawn: the items can't spawn) hanging by its mouth from the hook under the tip, nose up, its side to you:
    -- thrashing for its life in bursts, resting between, weaker as it tires (junk only sways)
    local h = st.hang or { left = 0, amp = 0, ph = 0, on = false }
    st.hang = h
    local energy = st.catch.junk and 0 or math.max(0.3, 1 - st.t / 40)
    h.left = h.left - dt
    if h.left <= 0 then
      h.on = not h.on and energy > 0
      h.left = h.on and (0.45 + math.random() * 1.0) or (0.5 + math.random() * 1.8 * (1.4 - energy))
      if h.on then sfx.play('flap', 0.4 + 0.4 * energy) end
    end
    h.amp = h.amp + ((h.on and 1 or 0.1) * energy - h.amp) * math.min(1, dt * 8)
    h.ph = h.ph + dt * (h.on and 12 or 2.5)
    local toCam = vec3(-cam.fwd.x, -cam.fwd.y, 0)
    toCam = toCam:length() > 1e-3 and toCam:normalized() or vec3(1, 0, 0)
    local side = toCam:cross(up)
    local len = st.catch.len or 0.4
    -- lifted out on a short line straight under the tip, which is held as when the line is in: in view
    local mouth = tip - vec3(0, 0, M.HANG_LINE) + side * (math.sin(clock * 1.9) * 0.03 + math.sin(h.ph * 0.5) * 0.06 * h.amp)
    local nose = rig.rotate(up, toCam, math.sin(h.ph) * 0.55 * h.amp + math.sin(clock * 1.3) * 0.06)
    local back = rig.rotate(side, nose, math.sin(h.ph * 0.7 + 1.1) * 0.9 * h.amp)
    visuals.place('fish', 'fish_' .. st.catch.id .. (st.catch.gold and '_gold' or ''), { pos = mouth, fwd = nose, up = back }, len)
    keep.fish = true
    visuals.drawLine(tip, mouth, 0.9)
    st.hangPos = mouth - nose * (len * 0.5)              -- (where it falls from, off the hook)
  elseif fishPos then
    visuals.place('fish', 'fish_' .. st.fish.id .. (st.fish.gold and '_gold' or ''),
      { pos = fishPos, fwd = fishFwd, up = fishUp }, st.fish.len or 0.4)
    keep.fish = true
    if term == 'float' then                            -- (a lure or a lead: no float on the line)
      -- it rides on the line, pulled out straight, a little up it from the fish
      local along = (tip - fishPos):normalized()
      visuals.place('float', 'bobber', { pos = fishPos + along * math.min(M.FLOAT_UP_M, (tip - fishPos):length() * 0.5),
        fwd = rig.upFor(along, anim.heading or vec3(0, 1, 0)), up = along }, 1)
      keep.float = true
    end
    visuals.drawLine(tip, fishPos, tension, tension > 0.85)
    M.angler.wake(dt, keep, tip, st.spot.z)
  elseif floatPos and inWater and term == 'lure' then
    -- the lure: its eye toward the rod, its blade spinning while it moves
    local toRod = flatDir(floatPos, tip) or vec3(0, 1, 0)
    if working then anim.spin = (anim.spin or 0) + dt * 25 end
    visuals.place('float', shape, { pos = floatPos, fwd = rig.rotate(up, toRod, anim.spin or 0), up = toRod }, 1)
    keep.float = true
    visuals.drawLine(tip, floatPos + toRod * eye, working and 0.5 or 0.15)
  elseif floatPos and inWater and term == 'sinker' then
    visuals.drawLine(tip, floatPos, 0.6)               -- (the line straight down to the lead)
  elseif floatPos then
    local tilt = ph == 'bite' and 0.5 or (ph == 'nibble' and 0.2 or 0)
    local fup = rig.rotate(up, vec3(1, 0, 0), tilt * math.sin(st.t * 18))
    visuals.place('float', shape, { pos = floatPos, fwd = rig.upFor(fup, vec3(0, 1, 0)), up = fup }, 1)
    keep.float = true
    visuals.drawLine(tip, floatPos + vec3(0, 0, eye), 0.1)
  else
    -- line in: the float (the lure, the lead) hangs a little under the tip
    local hang = tip - vec3(0, 0, M.FLOAT_HANG) + cam.fwd * 0.05
    visuals.place('float', shape, { pos = hang, fwd = vec3(0, 1, 0), up = up }, 1)
    keep.float = true
    visuals.drawLine(tip, hang + vec3(0, 0, eye), 0.9)
  end

  -- where the cast will land, while swinging: a ring on the water there
  if ph == 'charging' then
    local f = vec3(cam.fwd.x, cam.fwd.y, 0)
    if f:length() > 1e-3 then
      f = f:normalized()
      local from = hand or cam.pos
      local d = gt.cast * (0.2 + 0.8 * (st.power or 0))
      if clock - (st.ringAt or -1) > 0.1 then          -- (a probe is a raycast: ten times a second is plenty)
        st.ringAt, st.ringSpot = clock, probe(from.x + f.x * d, from.y + f.y * d)
      end
      local spot = st.ringSpot
      if spot then
        local s = 0.45 + 0.05 * math.sin(clock * 8)
        visuals.place('aim', 'ripple', { pos = vec3(spot.x, spot.y, spot.z + 0.02), fwd = vec3(0, 1, 0), up = up },
          vec3(s, s, 1))
        keep.aim = true
      end
    end
  end

  visuals.updateEffects(dt, keep)
  visuals.hideAllBut(keep)
end

-- The camp gear's own models, every frame, the rod out or not (keep: their keys go in): a lit lantern's glowing globe
-- (and its light: lanterns.lua), a trap's float on the water over it and its cord down to it.
local function drawCamp(dt, keep)
  local all = items.all()
  lanterns.update(dt, all, items.frame, paused(), M.company.lamps)
  M.campsite.draw(keep, dt <= 0)
  M.hands.draw(keep, all, dt)
  local me = player()
  if me and me.walking then M.evening.draw(keep) end   -- (the ducks)
  for id, it in pairs(all) do
    if it.kind == 'lantern' and it.data and it.data.lit then
      local f = items.frame(id)
      local pos = f and f.y and f.z and lanterns.flameAt(f)
      if pos then
        visuals.place('glow' .. id, 'lantern_glow', { pos = pos, fwd = f.y:normalized(), up = f.z:normalized() }, 1)
        keep['glow' .. id] = true
      end
    elseif it.kind == 'trap' and it.waterZ and items.carried() ~= id then
      local f = items.frame(id)
      if f then
        local buoy = vec3(f.centre.x, f.centre.y, it.waterZ + 0.01 * math.sin(gameT * 2.1 + id))
        visuals.place('buoy' .. id, 'bobber', { pos = buoy, fwd = vec3(0, 1, 0), up = vec3(0, 0, 1) }, 1.4)
        keep['buoy' .. id] = true
        visuals.drawLine(buoy, f.centre, 0.9)
      end
    end
  end
end

-- Hours slept through: what you caught ages by them, the ice melts.
function M.passTime(hours)
  M.passing = true
  for _ = 1, math.min(24 * 60, math.floor(hours * 60)) do ageCatch(60) end
  M.passing = nil
  M.trip.emit('slept', hours)
  weighBox('cooler')
  save()                                               -- (once, not a minute at a time)
end

local function drawFailed(err)
  st.drawErrors = (st.drawErrors or 0) + 1
  if st.drawErrors < 5 and log then log('E', 'beamngFishing', 'draw: ' .. tostring(err)) end
end

local function onPreRender(dtReal)
  local probe = rawget(_G, 'beamngFishingProbe')   -- (a dev measurement, tools/dev/mouseprobe.lua; absent in play)
  if probe and probe.tick then pcall(probe.tick, dtReal) end
  local keep = {}
  local dt = paused() and 0 or math.min(0.05, dtReal or 0)
  visuals.motes.update(dt)                             -- (the spray, the smoke: what the last frame asked for)
  local ok, err = pcall(drawCamp, dt, keep)
  if not ok then drawFailed(err) end
  ok, err = pcall(outing.draw, keep, dt)                   -- (what's packed in the cars)
  if not ok then drawFailed(err) end
  M.company.begin()
  ok, err = pcall(M.company.draw, math.min(0.1, dtReal or 0), keep, M.angler.drawRod, dt <= 0)
  if not ok then drawFailed(err) end
  ok, err = pcall(M.sharing.draw, keep)
  if not ok then drawFailed(err) end
  M.campsite.drawn()
  if st.phase == 'off' then                            -- (the camp gear's, and the dirt a dig throws up)
    visuals.updateEffects(dt, keep)
    visuals.hideAllBut(keep)
    return
  end
  local api = earthHas('rebase')
  if api and api.rebasing() then return end
  ok, err = pcall(draw, dtReal, keep)
  if not ok then drawFailed(err) end
end

------------------------------------------------------------------------------------------
-- the HUD's state

-- How full a container is: '12.4/25 kg' (or in lb).
function M.loadText(kg, cap)
  if imperial() then return string.format('%.0f/%.0f lb', kg * 2.20462, cap * 2.20462) end
  return string.format('%.1f/%d kg', kg, cap)
end

-- An item's name for the HUD ('Common carp, 1.20 kg', 'Cool box (12.4/25 kg)').
function M.itemLabel(id)
  local it = items.get(id)
  if not it then return nil end
  local d = it.data or {}
  if it.kind == 'fish' then
    local grade = freshness.grade(d)
    return (d.gold and 'Golden ' or '') .. (d.name or 'Fish') .. (d.junk and '' or (', ' .. weightText(d.kg or 0)))
      .. (grade and (' · ' .. grade:lower()) or '')
  end
  if containers.isBox(it.kind) then
    local pr = P()
    local spec = profile.boxSpec(pr, it.kind)
    return string.format('%s (%s)', spec.name, M.loadText(profile.boxLoad(pr, it.kind), spec.cap))
  end
  if it.kind == 'ice' then return gear.ICE.name end
  if it.kind == 'rod' then local r = gear.rod(d.id) return r and r.name or 'Rod' end
  if it.kind == 'reel' then local r = gear.reel(d.id) return r and r.name or 'Reel' end
  if it.kind == 'pack' then
    local b = gear.bait(d.id)
    return (b and b.name or 'Bait') .. (d.count and (' x' .. d.count) or '')
  end
  local g = camp.gear(it.kind)
  if g and type(d.name) == 'string' then return d.name end
  if g then
    local n = tonumber(d.minnows) or 0
    return g.name .. (it.kind == 'trap' and n > 0 and string.format(' (%d)', n) or '')
  end
  return 'Item'
end

-- The keys for camp gear looked at (not carried): the bank stick (the rod into it, out of it, a strike), the lantern
-- (light it, put it out), the trap (pull it in on its cord, take the minnows out).
local function campKeys(id, it)
  local keys = {}
  local carry = { key = 'LMB', text = M.grip.TAKE }
  local pack = { key = 'E', text = M.grip.PACK }
  if it.kind == 'rest' then
    if st.rest and st.rest.id == id then
      keys[1] = { key = 'LMB', text = st.phase == 'bite' and 'Strike!' or 'Take rod' }
    elseif st.phase ~= 'off' and not st.rest then      -- (the rod in hand: into the stick when it stands, line still)
      keys[1] = carry
      if it.standing and (st.phase == 'ready' or st.phase == 'waiting' or st.phase == 'nibble') then
        keys[2] = { key = 'E', text = 'Place rod' }
      end
    else
      keys[1], keys[2] = carry, pack
    end
  elseif it.kind == 'lantern' then
    keys[1], keys[2] = carry, { key = 'E', text = it.data.lit and 'Put out' or 'Light' }
  elseif it.kind == 'trap' then
    if it.wet then
      keys[1] = { key = 'LMB', text = 'Pull in' }
    else
      local full = (tonumber(it.data.minnows) or 0) > 0
      keys[1], keys[2] = carry, { key = 'E', text = full and 'Take minnows' or M.grip.PACK }
    end
  elseif it.kind == 'boat' then
    keys[1], keys[2] = carry, { key = 'E', text = outing.canInflate(player()) and 'Inflate' or M.grip.PACK }
  else keys[1], keys[2] = carry, pack end      -- (a thing with no use of its own: trip mode's finds)
  return keys
end

-- What a click does with the thing in your hands: into the car you look into, or down.
function M.downWord(id)
  local car = outing.intoCar(id)
  return car and M.grip.put('in the ' .. car) or M.grip.DOWN
end

-- What your hands can do with anything they hold (a tool has keys of its own).
function M.handKeys(it)
  local keys = {}
  if not M.packNo(it) then keys[1] = { key = 'Z', text = 'Put away' } end
  keys[#keys + 1] = { key = 'RMB', text = M.grip.THROW }
  keys[#keys + 1] = { key = 'R', text = '+ mouse: turn', extra = true }
  keys[#keys + 1] = { key = 'MW', text = 'Nearer / farther', extra = true }
  return keys
end

-- What the keys do with the item looked at (or carried): { { key, text, extra } ... } for the HUD. The extra ones (turn,
-- the wheel) are shown less prominently; the tip (key '') only the first LEARN_CARRIES carries.
function M.itemKeys(id, carrying)
  local it = items.get(id)
  if not it then return nil end
  local own = M.hands.keys(id, carrying, st.lookItem) or M.campsite.keys(id, carrying, st.lookItem)
  if own then
    -- (held over the fire, the reactor: what else your hands can do with it, in small)
    if carrying and not M.hands.works() then
      local has = {}
      for _, k in ipairs(own) do has[k.key] = true end
      if not has.LMB then own[#own + 1] = { key = 'LMB', text = M.downWord(id) } end
      local tool = M.hands.held() ~= nil                 -- (one that isn't turned)
      for _, k in ipairs(M.handKeys(it)) do
        if not (has[k.key] or tool and (k.key == 'R' or k.key == 'MW')) then k.extra = not tool or nil own[#own + 1] = k end
      end
    end
    return own
  end
  if camp.gear(it.kind) and not carrying then return campKeys(id, it) end
  local keys = {}
  local learning = cfg.carries <= M.LEARN_CARRIES
  if carrying then
    local under = st.lookItem and items.get(st.lookItem)
    local into = (it.kind == 'fish' or it.kind == 'ice') and under and containers.isBox(under.kind)
    local no = into and profile.wontHold(P(), under.kind, it.kind, it.data)
    keys[#keys + 1] = { key = 'LMB', text = into and not no and M.grip.put('in the ' .. boxName(under.kind)) or M.downWord(id) }
    if no then keys[#keys + 1] = { key = '', text = M.storeWord(no, boxName(under.kind)) } end
    for _, k in ipairs(M.handKeys(it)) do keys[#keys + 1] = k end
  elseif containers.isBox(it.kind) and not containers.liftable(it.mass) then
    keys[#keys + 1] = { key = '', text = 'Too heavy to lift: empty first' }
  else
    keys[#keys + 1] = { key = 'LMB', text = M.grip.TAKE }
  end
  if carrying and it.kind == 'reel' and st.lookItem and (items.get(st.lookItem) or {}).kind == 'rod' then
    keys[#keys + 1] = { key = 'E', text = 'Put on ' .. M.itemLabel(st.lookItem) }
  elseif not carrying and (it.kind == 'fish' and not it.hanging or it.kind == 'rod' or it.kind == 'reel' or it.kind == 'pack' or it.kind == 'ice') then keys[#keys + 1] = { key = 'E', text = M.grip.PACK }
  elseif camp.gear(it.kind) then                       -- (carried camp gear: what it does in your hands)
    local does = it.kind == 'trap' and (tonumber(it.data.minnows) or 0) > 0 and 'Take minnows' or it.kind == 'boat' and outing.canInflate(player()) and 'Inflate'
      or it.kind == 'lantern' and (it.data.lit and 'Put out' or 'Light')
    if does then keys[#keys + 1] = { key = 'E', text = does } end
  elseif (it.kind == 'cooler' or it.kind == 'freezer') and not carrying then
    keys[#keys + 1] = { key = 'E', text = 'Open' }
  elseif (it.kind == 'keepnet' or it.kind == 'livewell') and not carrying then
    if #profile.contents(P(), it.kind) > 0 then keys[#keys + 1] = { key = 'E', text = 'Take out a fish' } end
  end
  if learning and it.kind == 'fish' and carrying and not (st.lookItem and items.get(st.lookItem)) then
    keys[#keys + 1] = { key = '', text = 'Look at the cooler to put the fish in', extra = true }
  end
  return keys
end

-- The item's card at the crosshair: { name, detail (weight, what's in it), grade (a catch's freshness) }.
function M.itemInfo(id)
  local it = items.get(id)
  if not it then return nil end
  local own = M.hands.held() == id and M.hands.info() or M.hands.card(id)
  if own then return own end
  local d = it.data or {}
  if it.kind == 'fish' then
    return { name = (d.gold and 'Golden ' or '') .. (d.name or 'Fish'),
      detail = not d.junk and (weightText(d.kg or 0) .. (d.trophy and ' · trophy' or '') .. (d.by and ' · ' .. d.by .. "'s catch" or '')) or nil,
      grade = freshness.grade(d) }
  end
  if containers.isBox(it.kind) then
    local pr = P()
    local spec, n = profile.boxSpec(pr, it.kind), #profile.contents(pr, it.kind)
    local parts = { M.loadText(profile.boxLoad(pr, it.kind), spec.cap), n == 1 and '1 fish' or (n .. ' fish') }
    local air = airTemp()
    if containers.keepsAlive(spec, items.wet(id)) then parts[#parts + 1] = 'keeps fish alive'
    elseif it.kind == 'keepnet' then parts[#parts + 1] = 'keeps fish alive in water'
    else
      parts[#parts + 1] = string.format('%d °C', math.floor(containers.temp(spec, pr.boxes.cooler, air) + 0.5))
      local left = it.kind == 'cooler' and containers.iceLeft(pr.boxes.cooler, air)
      if left then parts[#parts + 1] = left == math.huge and 'ice' or string.format('ice %.1f h', left / 3600)
      elseif containers.takesIce(spec) then parts[#parts + 1] = 'no ice' end
    end
    return { name = spec.name, detail = table.concat(parts, ' · ') }
  end
  if it.kind == 'ice' then return { name = gear.ICE.name, detail = weightText(gear.ICE.kg) } end
  if (it.kind == 'rod' and gear.rod(d.id)) or (it.kind == 'reel' and gear.reel(d.id)) then
    local rl = gear.reel(it.kind == 'rod' and items.reelOf(d) or d.id)
    local gt = it.kind == 'rod' and gear.setup(gear.rod(d.id), rl)
    local holds = 'fish up to ' .. M.weightRound(gear.holdsKg((gt or rl).strength))
    return { name = M.itemLabel(id), detail = (gt and rl.name .. ' · ' or '') .. holds }
  end
  if it.kind == 'pack' then
    local b = gear.bait(d.id)
    return { name = b and b.name or 'Bait', detail = d.count and (d.count .. ' in the pack') or nil }
  end
  local g = camp.gear(it.kind)
  if g then
    local detail
    if it.kind == 'rest' then
      local r = st.rest and st.rest.id == id and gear.rod(st.rest.rod)
      detail = r and (r.name .. (st.phase == 'bite' and ' · bite!' or '')) or (it.standing and 'Empty' or nil)
    elseif it.kind == 'boat' then
      local kg = weightText(g.mass):gsub('%.0+ ', ' ')
      detail = outing.canInflate(player()) and kg or (kg .. ' · inflate at the water')
    elseif it.kind == 'lantern' then
      detail = d.lit and 'Lit' or 'Out'
    elseif it.kind == 'trap' then
      local n = tonumber(d.minnows) or 0
      detail = n > 0 and string.format('%d minnow%s', n, n == 1 and '' or 's')
        or (it.wet and 'In the water' or 'Empty')
    end
    return { name = g.name, detail = M.campsite.detail(id) or detail }
  end
  return { name = M.itemLabel(id) }
end

local function hudState(p)
  local pr = P()
  local rod, bait = profile.setup(pr), profile.bait(pr)
  local s = { phase = st.phase, dark = M.dark() or M.torch.on or nil, lamp = M.torch.on or nil, money = pr.money, rod = rod.rod.id, rodName = rod.rod.name, reelName = rod.reel.name, bait = bait.id,
    baitName = bait.name, baitCount = bait.id == 'none' and -1 or (pr.baits[bait.id] or 0),
    cooler = math.floor(profile.boxLoad(pr, 'cooler') * 10 + 0.5) / 10, capacity = profile.capacity(pr),
    coolerCount = #pr.cooler, coolerName = profile.boxSpec(pr, 'cooler').name, difficulty = cfg.difficulty,
    banner = st.banner,
    menuOpen = menuOpen, walking = p ~= nil and p.walking == true, slots = M.hotbar(), slotCount = M.SLOTS,
    mouseLook = mouseLocked == true, market = marketBrief(),
    look = st.lookItem and M.itemLabel(st.lookItem) or nil, carrying = items.carried() and M.itemLabel(items.carried()) or nil }
  local keyed = items.carried() or st.lookItem
  if keyed then
    s.itemKeys = M.itemKeys(keyed, items.carried() ~= nil)
    s.target = M.itemInfo(keyed)
    if items.carried() and M.takeable(st.lookItem) then           -- (E takes that too, whatever you hold)
      local free = true
      for _, k in ipairs(s.itemKeys or {}) do if k.key == 'E' then free = false end end
      if free then s.itemKeys = s.itemKeys or {} table.insert(s.itemKeys, { key = 'E', text = M.grip.PACK .. ': ' .. M.itemLabel(st.lookItem) }) end
    end
  elseif st.lookMarket then                            -- a market's stall: the same card as an item's
    local site = st.lookMarket
    local orders, got = ordersAt(site)
    local open = 0
    for i, o in ipairs(orders) do if (got[i] or 0) < o.count then open = open + 1 end end
    s.look = site.name
    s.target = { name = site.name, detail = (site.label or 'Market') .. (open > 0
      and string.format(' · %d order%s today', open, open == 1 and '' or 's') or '') }
    s.itemKeys = { { key = 'E', text = 'Sell & buy' } }
  elseif ground and ground.kind == 'sticks' then       -- sticks under the trees
    s.look = 'Fallen sticks'
    local detail = ground.ok and 'Firewood'
      or string.format('Empty · more in %d min', math.max(1, math.ceil((ground.wait or 0) / 60)))
    if dig.active then detail = string.format('Gathering... %d %%', math.floor(100 * dig.t / dig.secs)) end
    s.target = { name = s.look, detail = detail }
    s.itemKeys = ground.ok and { { key = 'LMB', act = 'beamngFishing_dig', text = dig.active and 'Keep holding' or 'Hold: gather sticks' } } or {}
  elseif ground then                                   -- a bank to dig for worms in (the same card as an item's)
    s.look = 'Soft bank'
    local detail = ground.ok and 'Worms'
      or string.format('Empty · more in %d min', math.max(1, math.ceil((ground.wait or 0) / 60)))
    if dig.active then detail = string.format('Digging... %d %%', math.floor(100 * dig.t / forage.DIG_S)) end
    s.target = { name = 'Soft bank', detail = detail }
    s.itemKeys = ground.ok and { { key = 'LMB', act = 'beamngFishing_dig', text = dig.active and 'Keep holding' or 'Hold: dig for worms' } } or {}
  end
  -- digging: how far along (0..1)
  if dig.active then s.dig = math.min(1, dig.t / dig.secs) end
  outing.hud(s, p)                                     -- (a goal reached, the boat's dials, a car or the boat looked at)
  M.campsite.hud(s)                                    -- (sitting; warm, fed, rested)
  s.build = M.build                                    -- (a test game says which it is: tools/dev/slot.py)
  M.hands.hud(s)                                       -- (a tool's card; what else is looked at)
  M.trip.hud(s)
  M.events.hud(s, st)                                  -- (a contest's standing, an event's stand looked at)
  M.sharing.hud(s)                                     -- (another angler, a thing of theirs looked at)
  -- (with the line out the left button is the rod's; where the right one looks round, it throws nothing)
  if s.itemKeys then
    local rods = M.rodOut() and not items.carried()
    for i = #s.itemKeys, 1, -1 do
      local k = s.itemKeys[i].key
      if k == 'LMB' and rods or k == 'RMB' and not cfg.mouseLook then table.remove(s.itemKeys, i) end
    end
    if #s.itemKeys == 0 then s.itemKeys = nil end
  end
  for _, it in ipairs(s.slots) do
    it.active = (it.kind == 'rod' and st.phase ~= 'off' and it.id == pr.rod) or (it.kind == 'bait' and it.id == bait.id)
    it.durable = it.kind == 'bait' and gear.bait(it.id).durable == true
  end
  if st.phase == 'off' then return s end
  -- what is on the line ('float', 'lure', 'sinker'), what the wheel does now ('drag' with a fish on, else 'bait'), and
  -- a lure being worked: wound in, or the stop-and-go moment after (stopGo: 1 .. 0 as it passes)
  local out = st.phase ~= 'ready' and st.phase ~= 'charging' and st.phase ~= 'result'
  s.tackle = out and st.term or tackle.terminal(bait)
  s.wheel = st.phase == 'hooked' and 'drag' or 'bait'
  if s.tackle == 'lure' and (st.phase == 'waiting' or st.phase == 'nibble') then
    s.retrieving, s.trolling = st.reeling == true, st.trolling == true
    local pt = not st.reeling and st.pauseT
    s.stopGo = pt and pt < tackle.LURE_PAUSE_S and (1 - pt / tackle.LURE_PAUSE_S) or 0
  end
  if st.phase == 'charging' then s.power = st.power end
  if st.spot then s.water = { kind = st.spot.kind, depth = math.floor(st.spot.depth * 10 + 0.5) / 10 } end
  -- the float on a river (on: carried now; speed m/s; held: why it stopped) and the light on the water by night
  if st.drift and (st.phase == 'waiting' or st.phase == 'nibble' or st.phase == 'bite') then
    local d = st.drift
    s.drift = { on = d.on == true and st.phase ~= 'bite', speed = math.floor(d.speed * 10 + 0.5) / 10, held = d.held }
  end
  if st.light and st.light >= M.LIT and (st.phase == 'waiting' or st.phase == 'nibble' or st.phase == 'bite') then
    s.light = { level = math.floor(st.light * 20 + 0.5) / 20, by = st.lightBy }
  end
  -- the rod in its rest: how far it is, which rod, the bell ringing (a bite) or tinging (a nibble)
  if st.rest then
    local d = restDist(p)
    local r = gear.rod(st.rest.rod)
    s.rest = { dist = d and math.floor(d * 10 + 0.5) / 10 or nil, rod = r and r.name or nil,
      bell = st.phase == 'bite' and 'ringing' or (st.phase == 'nibble' and 'ting' or nil) }
  end
  if st.phase == 'bite' then s.window = math.max(0, 1 - st.t / strikeWindow()) end
  if st.phase == 'hooked' and st.fight then
    local f = st.fight
    s.tension, s.dist, s.lineMax = f.tension, f.dist, f.lineMax
    s.stamina = math.max(0, f.stamina) / f.staminaMax
    s.running, s.reeling, s.junk = f.running, st.reeling == true, f.fish.junk
    -- the drag (in tension's units: a mark on its scale; dragSetting: 0 loosest .. 1 tightest), the line running off
    -- it (m/s), set so tight a lunge can break the line; the rod's angle: its leverage (0..1), against or with the
    -- run, where the fish is from the view (deg, + right) and the way it swings (-1 left, 1 right, 0 none)
    s.drag, s.dragSetting, s.dragTight = f.drag, fight.dragSetting(f.drag), fight.dragTight(f.drag, f.stick)
    s.heavy = f.held < 0.7                             -- (much stronger than the tackle holds)
    s.dragSlip, s.lineOut = f.slipping == true, f.lineOut or 0
    local off = st.rodOff or 0
    s.angle, s.against, s.following = f.lever or 0, fight.against(f, off), fight.following(f, off)
    s.fishBearing = math.floor(-off * 180 / math.pi + 0.5)
    s.runSide = f.running and f.runSide or 0
  end
  if st.phase == 'landing' and st.catch then s.catch = st.catch s.hanging = true end
  if st.phase == 'result' and st.result then s.result = st.result.text end
  if p and st.phase == 'ready' and not st.rest then
    if clock - aimAt > 0.3 then                        -- (a few raycasts: three times a second)
      aimAt, aimCache = clock, nil
      local cam = rig.cameraFrame(core_camera.getPosition(), core_camera.getQuat())
      local f = vec3(cam.fwd.x, cam.fwd.y, 0)
      if f:length() > 1e-3 then
        f = f:normalized()
        aimCache = false
        for _, d in ipairs({ 6, 12, 20, rod.cast * 0.9 }) do
          if probe(p.pos.x + f.x * d, p.pos.y + f.y * d) then aimCache = true break end
        end
      end
    end
    s.aim = aimCache
  end
  return s
end

sendHud = function(p)
  if guihooks then guihooks.trigger('BeamNGFishingHud', hudState(p or player())) end
end

-- The HUD app says when it is on screen (its onMounted / onUnmounted); without it the game's messages stand in.
function M.hudMounted(on)
  hudMounted = on == true
  sendHud()
end

function M.requestHud() sendHud() end

------------------------------------------------------------------------------------------
-- the game's hooks

-- (for the console and tests)
function M.state() return st, cfg, P() end

local function resetLevel()
  M.unpress()
  M.trip.levelGone()                                   -- (first: it writes down where everything of it is)
  if st.phase ~= 'off' then setMap('BeamNGFishingRod', false) end
  items.forget()
  require('beamngFishing/daytime').forget()
  local pr = P()
  if #pr.dropped > 0 then profile.returnDropped(pr) save() end   -- (the gear lying about went with the level)
  setBlocked(false)
  setMouseLock(false)
  visuals.forget()
  lanterns.forget()
  M.torch.forget()
  M.burden.forget()
  sfx.clear()
  water.forget()
  scout.forget(scouting)
  stalls.forget()
  mk.at, mk.site, mk.dist = nil, nil, nil
  clearLine()
  dig.spots, dig.active, ground, bank = {}, false, nil, nil
  setMap('BeamNGFishingDig', false)
  outing.forget()
  M.campsite.leave(true)
  M.hands.forget()
  M.sight.forget()
  M.sharing.forget()
  M.evening.forget()
  M.events.forget()
  M.begun = false
  st = { phase = (st.phase == 'off' or st.rest) and 'off' or 'ready', t = 0 }   -- (a rod in its rest: in the bag)
end

-- A trip's purse and gear in place of yours (p), or yours again (nil): the rod away, and what lies in the world of the one before gone from
-- it: yours back in your bag, a trip's written down with its places (trip/career.lua).
function M.changePurse(p)
  stowRod()
  for id in pairs(items.all()) do items.remove(id) end
  local was = P()
  if not M.purse and #was.dropped > 0 then profile.returnDropped(was) end
  if not M.purse then save() end
  outing.leave(player())
  M.campsite.leave()
  M.hands.forget()
  M.purse, M.begun = p, false
  st.banner = nil
  if sendHud then sendHud() end
end

local function onExtensionLoaded()
  M.swap.remember()
  local okB, b = pcall(jsonReadFile, '/settings/beamngFishing/build.json')
  M.build = okB and type(b) == 'table' and type(b.text) == 'string' and b.text or nil
  math.randomseed(os.time())
  loadSettings()
  items.setHooks(function(x, y) return probe(x, y) end, onItemEvent)
  M.sight.setup(function() return M.trip.active() end, function(id)
    local f = M.trip.area('fluids')
    return f and f.lids and f.lids.list(id) or nil
  end)
  items.setVeil(M.sight.veil)
  items.clearOrphans()
  lanterns.register()                                  -- (a light source for lights.lua, when it's there)
  stalls.setHooks({ profile = P, save = save, probe = function(x, y) return probe(x, y) end, earth = function()
    return earthHas('transform') end, extra = function() return M.events.sites() end, changed = function() if menuOpen then sendProfile() end end })
  bag.setup({ pocket = M.pocket, homeAt = M.homeAt, letGo = putDown, tripOn = function() return M.trip.active() end, P = P, st = function() return st end, player = player, weightText = weightText, loadText = M.loadText,
    lineOut = lineOut, stowRod = stowRod, weighBox = weighBox, air = airTemp, sellables = sellables, sellOne = sellOne,
    shop = shopHow, marketName = function() return mk.at and mk.at.name end,
    -- (on the road: its prices, nil elsewhere; a thing sold; the pump you're at or the nearest: name, m, dx, dy)
    prices = function() local c = M.trip.active() and M.trip.area('career') return c and c.prices and c.prices() or nil end,
    sold = function(rec, v, where)
      local c = M.trip.area('career')
      if c and c.sold then c.sold(rec, v, where) else profile.forget(P(), rec.key) profile.earn(P(), v) end
    end,
    pump = function(pos) local c = M.trip.active() and M.trip.area('career') if c and c.pumpNear then return c.pumpNear(pos) end end,
    marketBrief = marketBrief, searching = function() return stalls.searching() end, where = market.where,
    parked = function()
      local stall = mk.at and stalls.stallOf(mk.at)
      return stall and outing.carsAt(function(at) return stalls.distTo(stall.site, at) end) or {}
    end })
  outing.setup({ P = P, save = save, st = function() return st end, send = function() sendHud() end, player = player,
    probe = function(x, y) return probe(x, y) end, readWater = readWater, water = water, setMap = setMap, drop = setDown,
    yours = function(id)                                 -- (on the road: not a wreck's boot, which goes with it)
      if not M.trip.active() then local own = require('beamngFishing/trunk').own return own == nil or own(id) end
      local rec = require('beamngFishing/trip/cars').of(id)
      return rec ~= nil and (rec.owner == 'you' or rec.owner == 'lent')
    end,
    weightText = weightText, loadText = M.loadText, imperial = imperialLength,
    distText = function(m) return locate.distText(m, imperialLength()) end,
    wind = function()
      local wapi = earthHas('weather')
      local w = wapi and wapi.weather()
      return w and tonumber(w.windMs) or 0
    end,
    hint = function(key, text)                         -- (a word on something new, once)
      if cfg[key] then return end
      cfg[key] = true
      saveSettings()
      hint(text, 7)
    end })
  M.setupPhone()
  M.company.setup({ player = player, earth = function() return earthHas('transform') end, coolerLevel = function() return P().coolerLevel end })
  M.company.packed = outing.packedFor
  M.sharing.setup({ P = P, save = save, st = function() return st end, send = function() if sendHud then sendHud() end end, player = player,
    stow = stowRod, weigh = weighBox, level = function() return cfg.share end, setDown = setDown, weightText = weightText })
  M.session.setup({ say = function(text) message(text, 6, true) end, hud = ensureHud })
  M.bodywork.setup({ P = P, save = save, st = function() return st end, send = function() if sendHud then sendHud() end end,
    menuOpen = function() return menuOpen == true end, forget = function(rec) profile.forget(P(), rec.key) end })
  M.trip.setup({ P = P, save = save, st = function() return st end, send = function() if sendHud then sendHud() end end, player = player,
    hands = M.hands, water = water, hour = hourNow, earth = earthHas, air = airTemp, rain = M.rainNow, passTime = M.passTime, drop = setDown, menuOpen = function() return menuOpen == true end,
    message = function(text, secs) message(text, secs or 6, true) end, setMap = setMap, weightText = weightText, weigh = weighBox,
    watched = function(p) return st.phase ~= 'off' and st.phase ~= 'ready' or M.campsite.watched(p) end,
    detector = function() return cfg.detector ~= false end,
    asks = function() return M.first.asks() end, road = function() return cfg.road == true and cfg.chosen == true end, roadHard = function() return cfg.roadHard end, modCars = function() return cfg.modCars ~= false end,
    changePurse = M.changePurse, openBook = function() M.openBook() end, ensureHud = function() ensureHud() end, close = function() M.uiClose() end, outing = outing, connected = function() return M.session.online() or M.company.connected() end,
    others = function() local l = {} for id in pairs(M.company.others()) do l[#l + 1] = M.company.whereIs(id) end return l end,
    friends = function() local l = {} for id in pairs(M.company.others()) do l[#l + 1] = { id = id, name = M.company.nameOf(id), pos = M.company.whereIs(id) } end table.sort(l, function(a, b) return a.name < b.name end) return l end,
    together = function() return M.session.status == 'together' end, fireRoad = function(json) M.session.fire('rtRoad', json) end })
  M.session.onRoad, M.trip.shared.onOffer, M.session.cars = M.trip.shared.hear, M.first.offered, require('beamngFishing/trip/convoy')
  M.first.setup({ cfg = cfg, set = M.setOption, save = saveSettings, P = P, menuOpen = function() return menuOpen == true end, navigate = navigate, trip = M.trip,
    close = function() M.uiClose() end, connected = function() return M.session.online() or M.company.connected() end,
    tip = function() hint('[action=toggleWalkingMode] Get out   [action=beamngFishing_slot1] Rod', 12) end,
    at = function()
      local r = rawget(_G, 'ui_router')
      local ok, e = pcall(function() return r.getCurrent() end)
      return ok and type(e) == 'table' and (e.name or e.routeName or type(e.resolved) == 'table' and e.resolved.name) or nil
    end })
  M.campsite.setup({ P = P, save = save, st = function() return st end, send = function() if sendHud then sendHud() end end,
    player = player, setDown = setDown, note = outing.note, hour = hourNow, rain = M.rainNow, passTime = M.passTime,
    night = M.trip.shared.commons, fires = function() return M.company.fires end, leftSeat = M.sharing.leftSeat,
    take = function(rec) profile.forget(P(), rec.key) end,
    setHour = function(h)
      local env = rawget(_G, 'core_environment')
      if env and env.setTimeOfDay then pcall(env.setTimeOfDay, { time = (h / 24 - 0.5) % 1 }) end
    end,
    -- (BeamNG.Earth on the real clock: moving it would turn that setting off. Set to manual, or elsewhere: it's yours; not with
    -- others about: they'd have another hour than you)
    clockIsReal = function()
      if M.session.online() or M.company.connected() then return 'together' end
      local e = rawget(_G, 'beamngEarth_settings')
      if not (e and e.get) or (getCurrentLevelIdentifier and getCurrentLevelIdentifier() ~= 'beamng_earth') then return false end
      local ok, mode = pcall(e.get, 'skyMode')
      return ok and mode ~= 'manual'
    end,
    wet = function(x, y, z)
      local w = water.surfaceAt({ x = x, y = y })
      if not w then return false end
      if z then return w.z > z + 0.02 end
      local ground = be and be.getSurfaceHeightBelow and be:getSurfaceHeightBelow(vec3(x, y, w.z + 2))
      return not ground or ground < w.z
    end })
  lights.register('campfire', M.campsite.lightAt)
  local api = earthHas('options')
  if api then applyOptions(api.addonOptions(M.ADDON_ID)) end
  -- (loaded with the game's menu up, after a reload: the mouse stays the menu's; onMenuActionMapEnabled says only
  -- when it changes)
  local b = rawget(_G, 'core_input_bindings')
  if b and b.getMenuActionMapEnabled then menuActionActive = b.getMenuActionMapEnabled() == true end
end

local function onExtensionUnloaded()
  M.first.leaving()
  M.handles(false)
  M.session.close()
  M.session.letIn()
  M.trip.stop(true)
  for id in pairs(items.all()) do items.remove(id) end
  M.hands.forget()                                     -- (the tools' lights, what they hold)
  M.burden.clear()
  outing.leave(player())
  M.campsite.leave()
  visuals.clear()
  lanterns.clear()
  M.torch.clear()
  stalls.clear()
  sfx.clear()
  setMap('BeamNGFishingRod', false)
  setMap('BeamNGFishingWalk', false)
  setMap('BeamNGFishingBag', false)
  setMap('BeamNGFishingGrab', false)
  setMap('BeamNGFishingThrow', false)
  setMap('BeamNGFishingSeat', false)
  setMap('BeamNGFishingDig', false)
  setMap('BeamNGFishingRotate', false)
  setMap(outing.CAR_MAP, false)
  setMap(outing.BOAT_MAP, false)
  setBlocked(false)
  setCamerasBlocked(false)
  setMouseLock(false)
  -- (the last the HUD hears: nothing to show. Else it would stand there as it was, dark even, if it was dark just then)
  if guihooks then guihooks.trigger('BeamNGFishingHud', { phase = 'off' }) end
  -- (gone for good: unloaded from within a hook, as swap.lua does, the game still calls the others' and ours of this frame)
  for k, v in pairs(M) do
    if type(v) == 'function' and tostring(k):match('^on%u') then M[k] = nil end
  end
end

local function onBeamNGEarthRebased()
  -- the float's spot found again from its lat / lon in the new frame; whatever else is kept in world coordinates
  -- (the cast's flight, the fish, the splashes) moved by as much
  local s, api = st.spot or st.landing, earthHas('transform')
  water.forget()
  scout.forget(scouting)                               -- (read again within seconds)
  bank = nil
  M.evening.rebased()
  for _, sp in ipairs(dig.spots) do                    -- (the spots dug out found again too)
    if sp.lat and api then
      local x, y = api.toGame(sp.lat, sp.lon, sp.h)
      if x then sp.x, sp.y = x, y end
    end
  end
  if not s then return end
  if not (s.lat and api) then reelIn() return end
  local x, y, z = api.toGame(s.lat, s.lon, s.h)
  if not x then reelIn() return end
  local d = vec3(x - s.x, y - s.y, z - s.z)
  s.x, s.y, s.z = x, y, z
  if s.qx then s.qx, s.qy = s.qx + d.x, s.qy + d.y end
  if st.flight then st.flight.from, st.flight.to = st.flight.from + d, st.flight.to + d end
  if st.fishPos then st.fishPos = st.fishPos + d end
  M.angler.shift(d)
  visuals.shift(d)
end

local function onBeamNGEarthRebasedAll(info)
  onBeamNGEarthRebased(info)
  M.company.rebased()
  pcall(stalls.rebased, player())                     -- (the stalls to their places in the new frame)
end

local function onBeamNGEarthAddonOptions(info)
  if type(info) == 'table' and info.id == M.ADDON_ID then
    applyOptions(info.values)
    saveSettings()
  end
end

-- The game's own menus (pause, radial menu) up: the mouse free; down again: looking again.
function M.onMenuActionMapEnabled(enabled)
  menuActionActive = enabled == true
  if menuActionActive then M.unpress() end
  updateMouse()
end

M._items = items                 -- (for the console and dev tests over the game's MCP)
M._hud = function() return hudState(player()) end
M._profile = function() return P() end
M._probe = probe
M._lights = lights               -- (lights.at, lights.register: a test light)
M._scouting = function() return scouting end
M._readWater = readWater
M._dig = function() return dig, ground end
-- (the mouse: ours locked, the game's menu up, a relock due, the action maps of ours pushed)
M._mouse = function() return mouseLocked, menuActionActive, relock, maps end
-- (the markets: mk = { at (the site you're at), site (the nearest), dist, dx, dy }, the stalls module, the rules)
M._market = function() return mk, stalls, market end
M.onExtensionLoaded = onExtensionLoaded
M.onExtensionUnloaded = onExtensionUnloaded
M.onUpdate = onUpdate
M.onPreRender = onPreRender
M.onClientStartMission = resetLevel
M.onClientEndMission = resetLevel
M.onVehicleSwitched = function()
  local p = player()
  if not (p and p.walking) and st.rest then            -- (the rod stays in its rest, the line comes in)
    if lineOut() then reelIn('Too far from the rod · line reeled in') end
  elseif not (p and p.walking) then
    stowRod(st.phase == 'hooked' and 'Rod put away · fish lost' or nil)
  elseif st.phase == 'hooked' then lose('Rod put away · fish lost')
  elseif st.phase ~= 'off' and st.phase ~= 'ready' then reelIn() end
end
M.onVehicleResetted = function(id) outing.carReset(id) end
M.onBeamNGEarthTeleported = function()
  if st.phase ~= 'off' then reelIn() end
  water.forget()
  scout.forget(scouting)
  stalls.teleported()                                  -- (far from the market you were at)
  mk.at, mk.site, mk.dist, mk.checkAt = nil, nil, nil, 0
  M.events.forget()
  M.evening.forget()
  M.company.rebased()
end
M.onRecentDevicesChanged = function() M.trip.touched() end          -- (another device was used last: the engine tells)
M.onModActivated = function() require('beamngFishing/trip/known').forget() M.swap.check() end
M.onModDeactivated = function(mod) require('beamngFishing/trip/known').forget() M.swap.turnedOff(mod) end
M.onBeamNGEarthWorldReady = function() water.forget() scout.forget(scouting) end
M.onBeamNGEarthRebased = onBeamNGEarthRebasedAll
M.onBeamNGEarthAddonOptions = onBeamNGEarthAddonOptions

-- The trip mode's ears (trip/mode.lua's `heard`), and a car's answer to one of its areas.
function M.tripSays(area, id, data) M.trip.says(area, id, data) end
-- The phone's Road app: what's pressed there (career.lua's ui).
function M.uiTrip(what, arg)
  local c = M.trip.area('career')
  if not (c and c.ui) then return after(false, 'No road in this version') end
  if what == 'over' and M.first.over() then return after(true) end     -- (on BeamNG.Earth: where?)
  return after(c.ui(what, arg))
end
for _, name in ipairs(M.trip.HEARS) do
  local old = M[name]
  M[name] = function(...) if old then old(...) end M.trip.heard(name, ...) M.first.heard(name, ...) end
end

return M
