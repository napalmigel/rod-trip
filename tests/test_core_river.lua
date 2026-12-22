-- core.lua end to end on a BeamNG.Earth river (stubbed: its sea module's rivers and its API's transform, place,
-- weather and GPS): the float drifting downstream and held by the line or the bank, the water read with rises shown,
-- the catch's spot in the journal, pinned and sent to the GPS, and a car's headlights on the water at night.
local stubs = require('stubs')
local h = require('helpers')

-- a river 20 m wide running east along y = 15 in front of the player (at the origin, facing +y): deepest mid-channel
local riverNodes = { { -200, 15, 0, 20, 5 }, { 200, 15, 0, 20, 5 } }
local earthRivers = { R1 = { kind = 'river', flow = 1.5, nodes = riverNodes } }
package.loaded['beamngEarth/sea'] = { rivers = function() return earthRivers end }
stubs.groundAt = function(_, y)
  if y >= 5 and y <= 25 then return -(2 + 2 * (1 - math.abs(y - 15) / 10)) end
  return 0.2
end

local R, COS = 111195, math.cos(math.rad(45))
local gps = {}
beamngEarth_api = {
  version = function() return 1 end,
  has = function() return true end,
  toGeo = function(x, y, z) return 45 + y / R, 9 + x / (R * COS), z end,
  toGame = function(lat, lon, hh) return (lon - 9) * R * COS, (lat - 45) * R, hh or 0 end,
  place = function() return { place = 'Castella', region = 'Liguria', country = 'Italy' } end,
  weather = function() return { rain = 0, tempC = 6 } end,
  gpsSet = function(lat, lon, name) gps[#gps + 1] = { lat, lon, name } return true end,
  rebasing = function() return false end,
  addonOptions = function() return {} end,
}

local visuals = require('beamngFishing/visuals')
local effects = {}
local effect = visuals.effect
visuals.effect = function(kind, pos, size)
  effects[#effects + 1] = { kind = kind, x = pos.x, y = pos.y, size = size }
  return effect(kind, pos, size)
end

local core = require('beamngFishing/core')
core.onExtensionLoaded()
local T = {}

local function frame(dt)
  core.onUpdate(dt, dt)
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
local function holdOff() local st = core.state() st.wait, st.nibbles = 1000, 0 end

local function castWith(holdS)
  core.actionDown()
  run(holdS)
  core.actionUp()
  run(2.5, function() return phase() ~= 'flying' end)
end

function T.a_scoutingShowsRisesOverTheRiver()
  core.toggleRod()
  h.eq(phase(), 'ready', 'rod out')
  effects = {}
  run(90)
  local rings = 0
  for _, e in ipairs(effects) do
    if e.kind == 'ripple' then
      rings = rings + 1
      assert(e.y > 5 and e.y < 25, 'a rise on the river, not on land: y ' .. e.y)
    end
  end
  assert(rings >= 4, rings .. ' rises in 90 s')
  assert(#(core._scouting()).spots > 0, 'good water remembered')
end

function T.b_floatDriftsDownstream()
  castWith(0.3)
  h.eq(phase(), 'waiting', 'on the water')
  local st = core.state()
  h.eq(st.spot.kind, 'river', 'a river')
  h.eq(st.tempC, 6, 'BeamNG.Earth\'s air temperature for the climate')
  assert(st.spot.quality and st.spot.quality > 0, 'its water read')
  local x0, y0 = st.spot.x, st.spot.y
  effects = {}
  run(10, holdOff)
  local moved = st.spot.x - x0
  assert(moved > 6 and moved < 10, 'downstream (east) ' .. moved .. ' m in 10 s')
  h.near(st.spot.y, y0, 1e-6, 'along the river')
  h.near(st.spot.lat, 45 + st.spot.y / R, 1e-9, 'its lat / lon kept up with it')
  local hud = stubs.ui.BeamNGFishingHud
  h.eq(hud.drift and hud.drift.on, true, 'the HUD: drifting')
  assert(hud.drift.speed > 0.6 and hud.drift.speed < 1, 'at ' .. hud.drift.speed .. ' m/s')
  local wake = 0
  for _, e in ipairs(effects) do
    if e.kind == 'ripple' and e.size == 0.25 then
      wake = wake + 1
      h.near(e.y, y0, 1e-6, 'a ring in its wake')
    end
  end
  assert(wake >= 1, 'rings behind the float')
  -- on to the line's end: the cast + LINE_SLACK_M
  run(60, holdOff)
  h.eq(st.drift.held, 'line', 'held by the line')
  local reach = 24 + 5
  h.near(math.sqrt(st.spot.x ^ 2 + st.spot.y ^ 2), reach, 0.3, 'out at the line\'s end')
  h.eq(stubs.ui.BeamNGFishingHud.drift.on, false, 'the HUD: held')
end

function T.c_aBiteStopsItAndTheCatchKeepsItsSpot()
  local st = core.state()
  st.drift.held = nil                                   -- (run on again for the test)
  st.spot.x = 0
  run(1, holdOff)
  local x0 = st.spot.x
  st.wait = 0
  run(0.1)
  h.eq(phase(), 'bite', 'a bite')
  assert(st.spot.x > x0, 'it was drifting')
  local x = st.spot.x
  run(0.5)
  h.near(st.spot.x, x, 1e-9, 'the float stops on a bite')
  core.actionDown()
  h.eq(phase(), 'hooked', 'struck')
  local reeling = true
  assert(run(300, function()
    if phase() ~= 'hooked' then return true end
    local f = core.state().fight
    local want = not f.running and f.tension < 0.75
    if want ~= reeling then
      if want then core.actionDown() else core.actionUp() end
      reeling = want
    end
  end), 'the fight never ended')
  h.eq(phase(), 'landing', 'landed')
  local p = select(3, core.state())
  local c = p.recent[1]
  h.near(c.lat, 45 + st.spot.y / R, 1e-9, 'the catch\'s latitude')
  h.near(c.lon, 9 + st.spot.x / (R * COS), 1e-9, 'and longitude')
  h.eq(c.place, 'Castella, Liguria, Italy', 'and its place')
  core.actionDown() core.actionUp()                     -- off the hook (into the cooler: no items in the stubs)
  h.eq(phase(), 'ready', 'ready again')
end

function T.d_pinTheSpotAndTakeTheGpsThere()
  local p = select(3, core.state())
  core.uiPinCatch(1)
  h.eq(#p.spots, 1, 'the catch\'s spot pinned')
  core.uiPinCatch(1)
  h.eq(#p.spots, 1, 'not twice')
  h.eq(stubs.ui.BeamNGFishingProfile.error, 'Already pinned', 'and the tackle box says so')
  core.uiPinHere()
  h.eq(#p.spots, 1, 'standing by the catch\'s spot: the same spot')
  stubs.player.pos = vec3(-30, 0, 0)                   -- (a walk up the bank)
  core.uiPinHere()
  h.eq(#p.spots, 2, 'and where the player stands')
  h.eq(p.spots[1].name, 'Castella', 'named after the place')
  core.requestProfile()
  stubs.player.pos = vec3(0, 0, 0)
  local view = stubs.ui.BeamNGFishingProfile.spots
  h.eq(#view.pinned, 2, 'both in the tackle box')
  h.eq(view.pinned[1].dist, '0 m', 'the one here')
  assert(view.pinned[2].dist and view.pinned[2].dir, 'the catch\'s with distance and direction')
  h.eq(view.recent[1].pinned, true, 'the catch shows pinned')
  h.eq(stubs.ui.BeamNGFishingProfile.gps, true, 'BeamNG.Earth\'s GPS there')
  core.uiGpsTo(p.spots[2].id)
  h.eq(#gps, 1, 'the GPS set')
  h.near(gps[1][1], p.spots[2].lat, 1e-12, 'to the pin')
  core.uiUnpin(p.spots[1].id)
  h.eq(#p.spots, 1, 'unpinned')
end

function T.e_heldAtTheBank()
  riverNodes[2] = { 8, 15, 0, 20, 5 }                   -- the river ends a little east of the player
  core.onBeamNGEarthWorldReady()                        -- (the water read again)
  castWith(0.3)
  h.eq(phase(), 'waiting', 'on the water')
  run(40, holdOff)
  local st = core.state()
  h.eq(st.drift.held, 'bank', 'held where the water ends')
  assert(st.spot.x < 19, 'not past it: ' .. st.spot.x)
  core.cancel()
  riverNodes[2] = { 200, 15, 0, 20, 5 }
  core.onBeamNGEarthWorldReady()
end

function T.f_headlightsAtNight()
  getObjectByClass = function() return { time = 0.6 } end    -- 02:24
  local cache = {}
  local car = {
    getJBeamFilename = function() return 'pickup' end,
    getId = function() return 11 end,
    getPosition = function() return vec3(0, 0, 0.5) end,
    getDirectionVector = function() return vec3(0, 1, 0) end,
  }
  be.getObjectCount = function() return 1 end
  be.getObject = function() return car end
  core_vehicleBridge = {
    registerValueChangeNotification = function() end,
    getCachedVehicleData = function(id, key) return cache[key] end,
  }
  castWith(0.3)
  h.eq(phase(), 'waiting', 'on the water at night')
  local st = core.state()
  st.nibbles = 0
  run(1.2, function() st.wait = 10 end)
  h.eq(st.light, 0, 'dark: the car\'s lights off')
  h.eq(stubs.ui.BeamNGFishingHud.light, nil, 'the HUD: nothing lit')
  cache.lights_state = 1
  st.wait = 10
  run(1.1)
  assert(st.light > 0.3, 'the low beams on the float: ' .. st.light)
  h.eq(st.lightBy, 'headlights')
  -- the wait shortened as much as the light makes the fish keener (about 1 s of it gone by too)
  assert(st.wait < 8, 'the bite sooner: ' .. st.wait)
  local hud = stubs.ui.BeamNGFishingHud
  h.eq(hud.light and hud.light.by, 'headlights', 'the HUD: lit by the headlights')
  core.cancel()
  getObjectByClass = function() return { time = 0.3 } end
end

return T
