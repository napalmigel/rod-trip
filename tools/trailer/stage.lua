-- The trailer's props, in the running game (python tools/dev/mcp.py lua tools/trailer/stage.lua): makes _G.bfStage. Back up
-- the profile first (tools/dev/profile_backup.lua) and put it back after (profile_restore.lua, then hot_reload.lua).
--   bfStage.kit()                      a well-stocked angler's profile: rods, baits, a cool box with fish in it, camp gear
--   bfStage.pack({ thing ... })        those things in the car you came in (its boot, seats)
--   bfStage.nextFish('pike', 6.2)      what the next strike has on the hook (a third argument: golden)
--   bfStage.bite(2)                    the float waiting now goes under in so many seconds, without nibbles
--   bfStage.catch('perch', 0.6)        a catch's record, as fresh as just landed
--   bfStage.item(kind, data, at, dir)  a thing in the world: its id
--   bfStage.car()                      the player's car, on foot too
local S = {}
_G.bfStage = S
local core = beamngFishing_core
local species = require('beamngFishing/species')
local freshness = require('beamngFishing/freshness')
local profile = require('beamngFishing/profile')

function S.catch(id, kg, gold)
  local s = species.byId[id]
  local c = { id = id, name = s.name, kg = kg, gold = gold == true, junk = s.junk == true, trophy = species.isTrophy(s, kg),
    value = species.value(s, kg, gold), tier = species.tier(s), len = species.lengthOf(s, kg), time = os.time(), water = 'lake' }
  freshness.start(c)
  return c
end

function S.kit()
  core.uiEventMap(false)                               -- (its events' pins off BeamNG.Earth's map first: they'd be orphans)
  local p = core._profile()
  for k in pairs(p) do p[k] = nil end
  for k, v in pairs(profile.new()) do p[k] = v end
  p.money, p.rods, p.rod = 486, { starter = true, carbon = true }, 'carbon'
  p.baits, p.bait = { worm = 14, bread = 9, spinner = 2, shrimp = 8, minnow = 5 }, 'worm'
  p.coolerLevel, p.ice = 2, 1
  p.cooler = { S.catch('perch', 0.62), S.catch('bream', 2.1), S.catch('tench', 1.7) }
  p.boxes.cooler = { ice = 2.5, temp = 5 }
  p.camp = { rest = 1, lantern = 1, trap = 1, boat = 1 }
  profile.normalize(p)
  profile.save(p)
  core.requestProfile()
  return 'kitted out'
end

function S.car()
  local me = getPlayerVehicle(0)
  for i = 0, be:getObjectCount() - 1 do
    local o = be:getObject(i)
    local f = o:getJBeamFilename()
    if f ~= 'unicycle' and not f:find('bfish') and (o ~= me or f ~= 'unicycle') then return o end
  end
end

function S.pack(things)
  local trunk, outing = require('beamngFishing/trunk'), require('beamngFishing/outing')
  local car, out = trunk.car(S.car()), {}
  if not car then return 'no car' end
  for i, t in ipairs(things) do
    local ok, why = outing.store(car, t)
    out[i] = ok and 'in' or tostring(why)
  end
  core.requestProfile()
  return table.concat(out, ', ')
end

function S.nextFish(id, kg, gold)
  species.realPick = species.realPick or species.pick
  species.pick = function(...)
    species.pick = species.realPick
    local s = species.byId[id]
    local f = S.catch(id, kg, gold)
    return { id = id, name = f.name, kg = kg, power = s.power, junk = f.junk, gold = f.gold, trophy = f.trophy, value = f.value,
      tier = f.tier, len = f.len, jumps = s.jumps == true }
  end
end

function S.bite(seconds)
  local st = core.state()
  st.wait, st.nibbles = seconds, 0
  return st.phase
end

function S.item(kind, data, at, dir)
  return core._items.spawn(kind, data or {}, at, dir or vec3(0, 1, 0))
end

return 'stage ready'
