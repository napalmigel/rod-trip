-- core.lua end to end against the stubs: rod out, cast, a bite, the fight, the catch held up and in the cooler, the
-- tackle box (sell, buy), drawing every frame without an error.
local stubs = require('stubs')
local h = require('helpers')

-- a lake from y = 10 to 50 in front of the player, 3 m deep; dry land before it
stubs.waterBlock('pond', vec3(0, 30, 0), vec3(40, 40, 20))
stubs.groundAt = function(_, y) return (y >= 10 and y <= 50) and -3 or 0.2 end

local core = require('beamngFishing/core')
core.onExtensionLoaded()
h.goalsMet(select(3, core.state()))                    -- (their pay: test_outing_core.lua)
local T = {}

local function frame(dt)
  core.onUpdate(dt, stubs.paused and 0 or dt)
  core.onPreRender(dt)
end

local function run(seconds, each)
  local dt = 1 / 30
  for _ = 1, math.floor(seconds / dt) do
    if each and each() then return true end
    frame(dt)
  end
  return false
end

local function phase() return (core.state()).phase end
-- (the hotbar slot an item is in now, or nil)
local function slotOf(kind, id)
  for i, s in ipairs(core.hotbar()) do if s.kind == kind and s.id == id then return i end end
end
local function noDrawErrors() h.eq((core.state()).drawErrors, nil, 'draw errors')
  h.eq(stubs.degenerate, 0, 'models placed with forward along up')
end

local function castWith(holdS)
  core.actionDown()
  h.eq(phase(), 'charging', 'after pressing')
  run(holdS)
  core.actionUp()
  h.eq(phase(), 'flying', 'after letting go')
  run(2.5, function() return phase() ~= 'flying' end)
end

function T.a_rodOut()
  h.eq(phase(), 'off', 'at the start')
  core.toggleRod()
  h.eq(phase(), 'ready', 'rod out')
  run(0.3)
  noDrawErrors()
  h.eq(stubs.visible('rod_starter_base'), 1, 'the rod in hand')
  h.eq(stubs.visible('rod_starter_piece'), 9, 'its nine pieces')
  h.eq(stubs.visible('reel_penny_spool'), 1, 'the reel') h.eq(stubs.visible('hand_right'), 1, 'a hand on the grip')
  h.eq(stubs.visible('hand_left'), 0, 'the other one free')
  h.eq(stubs.visible('bobber'), 1, 'the float under the tip')
  h.eq(stubs.ui.BeamNGFishingHud.phase, 'ready', 'the HUD heard')
  h.eq(stubs.ui.BeamNGFishingHud.aim, true, 'water ahead')
  assert(stubs.materials, 'the materials loaded')
  h.eq(stubs.maps.BeamNGFishingWalk, true, 'the hotbar keys on foot')
  h.eq(stubs.maps.BeamNGFishingRod, true, 'the mouse button with the rod out')
  h.eq(stubs.canvas.locked, true, 'looking round without a button')
  h.eq(stubs.actionMapObjects.BeamNGFishingRodActionMap.trapHandledEvents, true, 'nothing else gets the click')
  h.eq(stubs.blocked.beamngFishingBlocked, true, 'the node grabber off with the rod out')
  h.eq(stubs.blocked.beamngFishingCameras, true, 'the car camera keys off on foot')
  local slots = stubs.ui.BeamNGFishingHud.slots
  h.eq(#slots, 8, 'eight slots')
  h.eq(slots[1].id, 'starter', 'the starter rod in slot 1')
  h.eq(slots[1].active, true, 'held')
  h.eq(slots[2].id, 'worm', 'what you have, in order: worms in slot 2')
  h.eq(slots[2].active, true, 'on the hook')
  h.eq(slots[3].id, 'none', 'the bare hook last')
  h.eq(slots[4].id, 'cooler', 'the cooler on your back')
  h.eq(slots[5].empty, true, 'the rest empty: nothing kept for a rod not yours yet')
end

function T.b_castOnLandComesBack()
  stubs.camQuat = setmetatable({}, { __mul = function(_, v) return vec3(-v.x, -v.y, v.z) end })   -- facing -Y
  castWith(0.5)
  h.eq(phase(), 'result', 'a missed cast')
  run(1.5)
  h.eq(phase(), 'ready', 'back in')
  stubs.camQuat = quat()
end

function T.c_castIntoTheLakeAndCatch()
  castWith(0.6)
  h.eq(phase(), 'waiting', 'float in the water')
  local st = core.state()
  h.eq(st.spot.kind, 'lake', 'kind')
  h.near(st.spot.depth, 3, 1e-6, 'depth')
  assert(run(120, function() return phase() == 'bite' end), 'no bite in 2 minutes')
  local worms = (select(3, core.state())).baits.worm
  core.actionDown()                                     -- strike, and keep the key down
  h.eq(phase(), 'hooked', 'struck')
  h.eq((core.state()).reeling, true, 'reeling with the key still down')
  h.eq((select(3, core.state())).baits.worm, worms - 1, 'a worm used')
  local reeling = true
  local done = run(300, function()
    if phase() ~= 'hooked' then return true end
    local f = core.state().fight
    local want = not f.running and f.tension < 0.75
    if want ~= reeling then
      if want then core.actionDown() else core.actionUp() end
      reeling = want
    end
  end)
  assert(done, 'the fight never ended')
  noDrawErrors()
  h.eq(phase(), 'landing', 'held up')
  h.eq(stubs.visible('fish_'), 1, 'the fish on the line')
  local p = select(3, core.state())
  h.eq(#p.cooler, 0, 'not in the cooler yet: still on the line')
  assert(p.totals.fish + p.totals.junk == 1, 'counted when landed')
  assert(stubs.files['/settings/beamngFishing/profile.json'], 'saved')
  h.eq(stubs.ui.BeamNGFishingHud.catch ~= nil, true, 'the HUD shows the catch')
  run(3)
  h.eq(phase(), 'landing', 'on the line until taken off by hand')
  core.actionDown()                                     -- off the hook
  core.actionUp()
  h.eq(phase(), 'ready', 'ready again')
  run(0.1)
  h.eq(stubs.visible('fish_'), 0, 'the fish off the line')
  -- (no physical items in the stubs: it goes straight into the cooler)
  h.eq(#p.cooler, 1, 'in the cooler')
  assert(p.journal[p.cooler[1].id], 'in the journal')
end

function T.d_holdingWindsInAndHooksABite()
  castWith(1.0)                                         -- a long cast
  local st = core.state()
  local d0 = math.abs(st.spot.y - stubs.player.pos.y)
  st.wait, st.nibbles = 30, 0
  core.actionDown()                                     -- held while waiting: winding in
  run(1)
  h.eq(phase(), 'waiting', 'still out')
  assert(math.abs(st.spot.y - stubs.player.pos.y) < d0 - 1, 'the float came closer')
  st.wait = 0                                           -- a bite while the button is down: hooked at once
  run(0.1)
  h.eq(phase(), 'hooked', 'held through the bite: hooked')
  h.eq(st.reeling, true, 'and reeling')
  core.actionUp()
  core.toggleRod() core.toggleRod()                     -- (line in again)
  castWith(0.6)
  st.wait, st.nibbles = 0, 1
  run(0.1)
  h.eq(phase(), 'nibble', 'nibbling')
  core.actionDown()
  core.actionUp()
  h.eq(phase() == 'nibble' or phase() == 'waiting', true, 'an early click does not scare it off')
  core.cancel()
end

function T.e1_menusAndAltTab()
  h.eq(stubs.maps.BeamNGFishingLook, true, 'the mouse\'s axes ours while looking round')
  core.onMenuActionMapEnabled(true)
  h.eq(stubs.canvas.locked, false, 'free in the game menu')
  h.eq(stubs.canvas.alwaysHandleMouseButtons, '0', 'its clicks to the menu')
  h.eq(stubs.canvas.cursorVisible, true, 'and a cursor to click with')
  h.eq(stubs.maps.BeamNGFishingLook, nil, 'and the mouse\'s moves: the menu\'s cursor moves')
  core.onMenuActionMapEnabled(false)
  h.eq(stubs.canvas.locked, true, 'locked again after it')
  h.eq(stubs.maps.BeamNGFishingLook, true, 'looking round again')
  h.eq(stubs.canvas.alwaysHandleMouseButtons, '1', 'the mouse buttons to the game, as the right button does')
  core.setOption('mouseLook', false)
  h.eq(stubs.canvas.locked, false, 'the setting off: the right button, as the game does')
  core.setOption('mouseLook', true)
  core.toggleRod() core.toggleRod()
  h.eq(stubs.canvas.locked, true, 'on again')
end

function T.e_walkingOffReelsIn()
  stubs.player.vel = vec3(5, 0, 0)
  run(0.1)
  h.eq(phase(), 'ready', 'reeled in')
  stubs.player.vel = vec3(0, 0, 0)
end

function T.e2_gettingIntoACarPutsTheRodAway()
  stubs.player.jbeam = 'pickup'
  run(0.1)
  h.eq(phase(), 'off', 'rod away in the car')
  h.eq(stubs.maps.BeamNGFishingWalk, nil, 'the number keys back to the cameras')
  h.eq(stubs.maps.BeamNGFishingBag, nil, 'a car in a race: none of our keys')
  core_gamestate = { state = { state = 'freeroam' } }
  run(0.1)
  h.eq(stubs.maps.BeamNGFishingBag, true, 'free play: the inventory and the phone')
  core_gamestate.state.state = 'multiplayer'
  run(0.1)
  h.eq(stubs.maps.BeamNGFishingBag, true, 'on a server as well')
  -- (the phone's forecast there: it looks for the water itself, and again as the car goes)
  local water = require('beamngFishing/water')
  local function word() core.requestProfile() return stubs.ui.BeamNGFishingProfile.phone.bites.word end
  water.forget() water.scan(0, true, vec3(9000, 9000, 0))
  local blocks = stubs.waterObjects
  stubs.waterObjects = {}
  water.scan(0, true, vec3(0, 0, 0))
  stubs.waterObjects = blocks
  core.phoneOpened(true)
  assert(word(), 'the pond beside the road')
  stubs.waterObjects = {}
  run(8)
  h.eq(word(), nil, 'driven on')
  stubs.waterObjects = blocks
  run(8)
  assert(word(), 'and back')
  core.phoneOpened(false)
  core_gamestate.state.state = 'scenario'
  run(0.1)
  h.eq(stubs.maps.BeamNGFishingBag, nil)
  core_gamestate = nil
  h.eq(stubs.blocked.beamngFishingCameras, false, 'and the camera keys work again')
  h.eq(stubs.visible('rod_'), 0, 'no rod beside the car')
  core.toggleRod()
  h.eq(phase(), 'off', 'and it stays away while driving')
  stubs.player.jbeam = 'unicycle'
  core.toggleRod()
  h.eq(phase(), 'ready', 'out again on foot')
  run(0.3)
end

function T.f_rebaseMovesTheFloat()
  local shift = 0
  beamngEarth_api = {
    version = function() return 1 end,
    has = function() return true end,
    rebasing = function() return false end,
    toGeo = function(x, y, z) return x + shift + 1000, y + 1000, z end,
    toGame = function(lat, lon, hh) return lat - 1000 - shift, lon - 1000, hh end,
    weather = function() return { rain = 0.5 } end,
    place = function() return { place = 'Testville', country = 'Testland' } end,
  }
  castWith(0.6)
  local st = core.state()
  local x0 = st.spot.x
  shift = 100
  core.onBeamNGEarthRebased({})
  h.near(st.spot.x, x0 - 100, 1e-6, 'the float moved with the world')
  core.cancel()                                         -- reel in (Q)
  beamngEarth_api = nil
end

function T.g_tackleBox()
  core.toggleMenu()
  h.eq(stubs.routes[#stubs.routes], 'beamngFishingMenu', 'navigated to it')
  stubs.route = 'beamngFishingMenu'
  core.menuOpened(true)
  h.eq(stubs.canvas.locked, false, 'the cursor for the menu')
  h.eq(stubs.paused, false, 'the game runs on')
  local view = stubs.ui.BeamNGFishingProfile
  h.eq(#view.cooler, 1, 'the cooler listed')
  h.eq(#view.journal > 20, true, 'every species in the journal')
  local p = select(3, core.state())
  local money = p.money
  local price = view.cooler[1].value                    -- (as fresh as it is: still alive, a quarter more)
  core.uiSellAll(false)
  h.eq(p.money, money + price, 'sold')
  h.eq(#p.cooler, 0, 'cooler empty')
  h.eq(stubs.ui.BeamNGFishingProfile.error, nil, 'and no complaint')
  core.uiBuy('bait', 'bread')
  h.eq(p.baits.bread, 12, 'bread bought')
  h.eq(p.bait, 'bread', 'and on the hook')
  core.uiBuy('rod', 'deepsea')
  h.eq(stubs.ui.BeamNGFishingProfile.error, 'Not enough money', 'too dear')
  core.uiClose()
  stubs.route = 'play'
  core.menuOpened(false)
  h.eq(stubs.canvas.locked, true, 'looking again after the menu')
  h.eq(stubs.routes[#stubs.routes], 'play', 'back to the game')
end

function T.gz_hotbar()
  local p = select(3, core.state())
  h.eq(p.bait, 'bread', 'bread on the hook (bought above)')
  p.baits.worm = 5                                      -- (earlier tests may have used them all)
  core.slot(slotOf('bait', 'worm'))
  h.eq(p.bait, 'worm', 'worms on the hook')
  local banner = (core.state()).banner
  core.slot(8)                                          -- an empty slot
  h.eq(p.rod, 'starter', 'nothing changes')
  h.eq((core.state()).banner, banner, 'and nothing to say about it')
  p.baits.worm = 0                                      -- (used up: their slot empties)
  h.eq(slotOf('bait', 'worm'), nil, 'no worms, no slot')
  p.baits.worm = 5                                      -- (more dug: back on the bar, the first empty slot)
  assert(slotOf('bait', 'worm'), 'worms on the bar again')
  core.wheel(1)
  h.eq(p.bait, 'bread', 'the wheel: the next bait')
  core.actionDown()                                     -- a cast, then baits are fixed
  run(0.5)
  core.actionUp()
  run(2.5, function() return phase() == 'waiting' end)
  core.slot(slotOf('bait', 'worm'))
  h.eq(p.bait, 'bread', 'no bait swap with the line out')
  core.actionDown()                                     -- a late left click while waiting: nothing
  h.eq(phase(), 'waiting', 'the line stays out')
  core.cancel()                                         -- Q: in
  h.eq(phase(), 'ready', 'reeled in')
  core.slot(1)                                          -- the rod in hand: away
  h.eq(phase(), 'off', 'the same rod again puts it away')
  h.eq(stubs.maps.BeamNGFishingRod, nil, 'the mouse button free again')
  h.eq(stubs.canvas.locked, true, 'still looking round with the rod away')
  stubs.canvas.locked = false                           -- the engine's right-button look lets the mouse go
  core.onMouseLocked(false)
  run(0.05)
  h.eq(stubs.canvas.locked, true, 'the look taken back after the right button')
  h.eq(stubs.blocked.beamngFishingBlocked, false, 'the node grabber back')
  run(0.6)
  h.eq(stubs.ui.BeamNGFishingHud.walking, true, 'the hotbar still shows on foot')
  core.slot(1)
  h.eq(phase(), 'ready', 'out again')
  run(0.3)
end

function T.h_rodAway()
  core.toggleRod()
  h.eq(phase(), 'off', 'rod away')
  h.eq(stubs.visible('rod_'), 0, 'the models gone')
  h.eq(stubs.ui.BeamNGFishingHud.phase, 'off', 'the HUD heard')
  run(0.5)
end

-- A lake's tile runs on under the bank: high ground over it is land, not water with no bottom.
function T.i_highBank()
  local was = stubs.groundAt
  stubs.groundAt = function(_, y) return y >= 30 and 7 or was(_, y) end
  local s, why = core._probe(0, 40)
  h.eq(s, nil, 'no water in a bank 7 m over the lake')
  h.eq(why, 'land', 'dry land')
  stubs.groundAt = was
  h.near(core._probe(0, 40).depth, 3, 0.01, 'the lake again')
end

-- On foot with the rod away and nothing lying about the water round you is still read (the boat rides on it).
function T.j_scannedOnFoot()
  h.eq(phase(), 'off', 'the rod away')
  stubs.waterBlock('newtile', vec3(200, 0, 0), vec3(40, 40, 20))
  run(4)
  local w = require('beamngFishing/water').surfaceAt({ x = 200, y = 0 })
  h.eq(w ~= nil, true, 'a tile streamed in is seen')
end

return T
