-- core.lua's side of the containers against the stubs: the tackle box lists each container and what's in it, the shop
-- sells them and ice, the HUD shows the cooler in kg. (The stubs spawn no physical items.)
local stubs = require('stubs')
local h = require('helpers')
local containers = require('beamngFishing/containers')
local gear = require('beamngFishing/gear')

stubs.groundAt = function() return 0 end
local core = require('beamngFishing/core')
core.onExtensionLoaded()
local T = {}

local function view()
  core.requestProfile()
  return stubs.ui.BeamNGFishingProfile
end

local function box(v, kind)
  for _, b in ipairs(v.boxes) do if b.kind == kind then return b end end
end

function T.a_theTackleBoxListsTheContainers()
  local p = select(3, core.state())
  p.cooler[1] = { id = 'perch', name = 'European perch', kg = 0.4, value = 5, tier = 'common', alive = 0, fresh = 1 }
  local v = view()
  h.eq(#v.boxes, #containers.KINDS, 'every container')
  h.eq(v.boxes[1].kind, 'cooler', 'the cooler first')
  h.eq(v.boxes[1].name, 'Bucket', 'named by its level')
  h.eq(v.boxes[1].cap, 10, '10 kg')
  h.eq(v.boxes[1].kg, 0.4, 'what is in it')
  h.eq(#v.boxes[1].items, 1, 'its catch listed')
  h.eq(#v.cooler, 1, 'and still as the cooler list')
  h.eq(v.coolerKg, 0.4, 'its kg')
  h.eq(box(v, 'freezer').owned, false, 'no freezer yet')
  h.eq(#v.shopBoxes, #gear.BOXES, 'the shop has them')
  h.eq(v.ice.price, gear.ICE.price, 'and ice')
  h.eq(v.coolers[1].maxFish, 3, 'the coolers by weight')
  h.eq(#v.coolers, 3, 'three of them')
end

function T.b_buyingContainersAndIce()
  local p = select(3, core.state())
  p.money = 3000
  core.uiBuy('box', 'keepnet')
  h.eq(box(view(), 'keepnet').owned, true, 'the keepnet is yours')
  stubs.player.jbeam = 'pickup'                         -- (in a car: the ice goes in the bag)
  core.uiBuy('ice')
  h.eq(p.ice, 1, 'a bag of ice in your bag')
  core.uiIceDown()
  h.eq(p.ice, 1, 'it can only be set down on foot')
  stubs.player.jbeam = 'unicycle'
  core.uiBuy('cooler', 2)
  local b = box(view(), 'cooler')
  h.eq(b.name, 'Cool box', 'the cool box')
  h.eq(b.takesIce, true, 'it takes ice')
  h.eq(b.iceHours, nil, 'none in it yet')
end

function T.c_theHudShowsKilos()
  core.requestHud()
  local s = stubs.ui.BeamNGFishingHud
  h.eq(s.capacity, 25, 'the cool box holds 25 kg')
  h.eq(s.cooler, 0.4, 'the kg in it')
  h.eq(s.coolerCount, 1, 'one fish')
end

function T.d_timeWarmsTheCoolerWithoutIce()
  local p = select(3, core.state())
  p.boxes.cooler.temp = 5
  for _ = 1, 120 do core.onUpdate(1, 1) end
  assert(p.boxes.cooler.temp > 5, 'it warmed toward the air: ' .. tostring(p.boxes.cooler.temp))
end

return T
