-- core.lua against the stubs, for the balance fixes: the swing fills and holds, moving off with the line out is
-- forgiven a moment (with a warning), a trophy landed is marked and counted, and the cooler is never moved but found
-- (and fetched for money when it's far).
local stubs = require('stubs')
local h = require('helpers')

-- a lake from y = 10 to 50 in front of the player, 3 m deep; dry land before it
stubs.waterBlock('pond', vec3(0, 30, 0), vec3(40, 40, 20))
stubs.groundAt = function(_, y) return (y >= 10 and y <= 50) and -3 or 0.2 end

local core = require('beamngFishing/core')
local species = require('beamngFishing/species')
core.onExtensionLoaded()
local T = {}

local function frame(dt)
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

local function phase() return (core.state()).phase end
local function hud() return stubs.ui.BeamNGFishingHud end

local function castWith(holdS)
  core.actionDown()
  run(holdS)
  core.actionUp()
  run(2.5, function() return phase() ~= 'flying' end)
  h.eq(phase(), 'waiting', 'the float in the water')
end

-- A bite at once, struck, and the key let go (the fish runs, nothing snaps for a few seconds).
local function hookOne()
  castWith(0.6)
  local st = core.state()
  st.wait, st.nibbles = 0, 0
  run(0.1)
  h.eq(phase(), 'bite', 'a bite')
  core.actionDown()
  core.actionUp()
  h.eq(phase(), 'hooked', 'struck')
  return st
end

function T.a_swingFillsAndHolds()
  h.eq(core.powerAt(0), 0, 'nothing at first')
  h.near(core.powerAt(core.CHARGE_S / 2), 0.5, 1e-9, 'half way')
  h.eq(core.powerAt(core.CHARGE_S), 1, 'full')
  h.eq(core.powerAt(core.CHARGE_S * 3), 1, 'and it stays full')
  core.toggleRod()
  h.eq(phase(), 'ready', 'rod out')
  core.actionDown()
  run(core.CHARGE_S / 2)
  h.near(hud().power, 0.5, 0.05, 'the meter half full')
  local dropped, last = false, 0
  run(core.CHARGE_S + 2, function()
    local now = (core.state()).power or 0
    if now < last then dropped = true end
    last = now
  end)
  h.eq(dropped, false, 'it never falls back')
  h.eq((core.state()).power, 1, 'held full')
  h.eq(hud().power, 1, 'the HUD too')
  h.eq(phase(), 'charging', 'still swinging')
  core.cancel()                                         -- Q calls it off
  h.eq(phase(), 'ready', 'called off')
end

function T.b_movingOffWithTheFloatOut()
  castWith(0.6)
  local st = core.state()
  st.wait, st.nibbles = 60, 0
  stubs.player.vel = vec3(5, 0, 0)
  run(1.0)
  h.eq(phase(), 'waiting', 'a moment of it is forgiven')
  h.eq(hud().banner, 'Stand still or the line comes in', 'warned')
  stubs.player.vel = vec3(0, 0, 0)
  run(0.2)
  h.eq(hud().banner, nil, 'stopped in time: the warning goes')
  stubs.player.vel = vec3(5, 0, 0)
  run(1.0)
  h.eq(phase(), 'waiting', 'the grace starts again after a stop')
  run(core.MOVE_GRACE_S - 1.0 + 0.2)
  h.eq(phase(), 'ready', 'moved on too long: the line is in')
  h.eq(hud().banner, 'You moved off - line reeled in', 'and told')
  stubs.player.vel = vec3(0, 0, 0)
end

function T.c_movingOffWithAFishOn()
  local p = select(3, core.state())
  local lost = p.totals.lost
  hookOne()
  stubs.player.vel = vec3(4, 0, 0)
  run(1.0)
  h.eq(phase(), 'hooked', 'still on')
  h.eq(hud().banner, "Stand still or you'll lose it", 'warned')
  run(core.MOVE_GRACE_S - 1.0 + 0.2)
  h.eq(phase(), 'result', 'gone')
  h.eq(p.totals.lost, lost + 1, 'counted as lost')
  h.eq(hud().result, 'You moved off and the fish got away.', 'and told')
  h.eq(hud().banner, nil, 'the warning gone')
  stubs.player.vel = vec3(0, 0, 0)
  run(3)
  h.eq(phase(), 'ready', 'ready again')
end

function T.d_aTrophyLanded()
  local st = hookOne()
  local carp = species.byId.carp
  local f = st.fish                                     -- (made a trophy carp, and brought in to the bank)
  f.id, f.name, f.kg, f.junk, f.gold, f.power = 'carp', carp.name, 22, false, false, carp.power
  f.trophy, f.value = species.isTrophy(carp, 22), species.value(carp, 22)
  st.fight.dist = 1
  run(0.1)
  h.eq(phase(), 'landing', 'landed')
  h.eq(hud().catch.trophy, true, 'the catch card can say Trophy')
  h.eq(hud().catch.value, 385, 'worth twice (308), and a quarter more alive')
  local p = select(3, core.state())
  h.eq(p.journal.carp.trophies, 1, 'in the journal')
  h.eq(p.totals.trophy, 1, 'and the totals')
  core.actionDown()                                     -- off the hook (no items in the stubs: into the cooler)
  core.actionUp()
  core.requestProfile()
  local view = stubs.ui.BeamNGFishingProfile
  h.eq(view.cooler[#view.cooler].trophy, true, 'the cooler card marks it')
  for _, j in ipairs(view.journal) do
    if j.id == 'carp' then
      h.eq(j.trophies, 1, 'the journal entry')
      h.eq(j.trophyKg, '21.30 kg', 'and the weight that makes one')
    end
  end
end

-- Physical items for the cooler: core_vehicles and the scene's vehicles, as boxes without nodes (an item's centre is
-- where it was spawned).
local vehicles = {}
local function stubItems()
  local nextId = 5000
  core_vehicles = { spawnNewVehicle = function(model, opts)
    nextId = nextId + 1
    local id, pos = nextId, vec3(opts.pos)
    local o = { model = model }
    function o:getId() return id end
    function o:getPosition() return vec3(pos) end
    function o:getNodeCount() return 0 end
    function o:getVelocity() return vec3() end
    function o:getJBeamFilename() return self.model end
    function o:queueLuaCommand() end
    function o:delete()
      for i, v in ipairs(vehicles) do if v == self then table.remove(vehicles, i) end end
    end
    vehicles[#vehicles + 1] = o
    return o
  end }
  be.getObjectByID = function(_, id)
    for _, v in ipairs(vehicles) do if v:getId() == id then return v end end
  end
  be.getObjectCount = function() return #vehicles end
  be.getObject = function(_, i) return vehicles[i + 1] end
  be.enterVehicle = function() end
end

local function coolers()
  local out = {}
  for id, it in pairs(core._items.all()) do if it.kind == 'cooler' then out[#out + 1] = id end end
  return out
end

function T.e_theCoolerStaysWhereItIs()
  stubItems()
  core.toggleRod()                                      -- (away: just walking)
  local id = core.bringCooler()
  assert(id, 'set down: none was out')
  h.eq(#coolers(), 1, 'one cooler')
  local again, why = core.bringCooler()
  h.eq(again, nil, 'not a second one')
  h.eq(why, 'Your cooler is right here', 'told where it is')
  h.eq(coolers()[1], id, 'the same cooler, not moved')
  core.requestProfile()
  local view = stubs.ui.BeamNGFishingProfile
  h.eq(view.coolerOut, true, 'out')
  h.eq(view.coolerRecover, false, 'near: no fetching offered')

  stubs.player.pos = vec3(-170, -160, 0)                -- walked off south-west
  core.requestProfile()
  view = stubs.ui.BeamNGFishingProfile
  h.eq(view.coolerWhere, 'Your cooler is 230 m away, to the north-east', 'where it is')
  h.eq(view.coolerDist, 233, 'how far')
  h.eq(view.coolerDir, 'north-east', 'which way')
  h.eq(view.coolerRecover, true, 'far: fetching offered')
  h.eq(view.recoverPrice, 25, 'for $25')
  core.uiBringCooler()
  h.eq(stubs.ui.BeamNGFishingProfile.error, 'Your cooler is 230 m away, to the north-east', 'set down: refused')
  h.eq(coolers()[1], id, 'still not moved')

  local p = select(3, core.state())
  stubs.player.pos = vec3(-60, -80, 0)                  -- 100 m off
  h.eq(core.recoverCooler(), false, 'near enough to walk')
  stubs.player.pos = vec3(-170, -160, 0)
  p.money = 10
  h.eq(core.uiRecoverCooler(), false, 'too dear')
  h.eq(stubs.ui.BeamNGFishingProfile.error, 'Not enough money', 'why')
  p.money = 100
  h.eq(core.uiRecoverCooler(), true, 'fetched')
  h.eq(p.money, 75, 'paid')
  local now = coolers()
  h.eq(#now, 1, 'still one cooler')
  assert(now[1] ~= id, 'the far one gone')
  local f = core._items.frame(now[1])
  assert((f.centre - stubs.player.pos):length() < 2, 'at your feet')
  core.requestProfile()
  h.eq(stubs.ui.BeamNGFishingProfile.coolerWhere, 'Your cooler is right here', 'here now')
  for _, c in ipairs(now) do core._items.remove(c) end
  stubs.player.pos = vec3(0, 0, 0)
end

return T
