-- How an old engine idles, outside the game: the game's own engine (powertrain/combustionEngine.lua) out of gear, with so many kilometres on it, started cold again and again.
--     python tools/dev/jbeam_offline.py --lua tools/dev/idle_report.lua [TRIES] [S] [CARS] [FRAMES A SECOND] [KM ...]
-- Each line: a first car (career.lua's), its engine's odometer: how many of the tries caught, how many died by themselves in so many seconds, the revs it idled at (middle, lowest and highest
-- tenth). Nothing of the car round the engine is there (no thermals, no clutch, the starter as a full battery turns it): the last word is the game's.
-- (24 December 2026: up to 0.3.0-alpha.3 a rough idle of ours lay on the game's own, which grows with the odometer, and the two multiplied. This showed it: a LeGran of 249,000 km, 0.4 worn, died in 40
-- starts of 40 within a minute, without ours in none.)
local tries, seconds, only, fps, kms = ...
tries, seconds = tonumber(tries) or 20, tonumber(seconds) or 60
local G = _G
local function nop() end
-- (whatever the engine asks of the car, the sounds, the thermals: nothing there)
local function hollow(t) return setmetatable(t or {}, { __index = function(_, k) if type(k) == 'string' and k:find('^[%l_]') then return nop end end }) end
G.obj = hollow({ getRelativeAirDensity = function() return 1 end, getEnvTemperature = function() return 288 end, inWater = function() return false end, getId = function() return 1 end })
G.damageTracker = { setDamage = nop, getDamage = nop }
G.electrics = { values = { throttle = 0, ignitionLevel = 0 } }
G.sounds, G.guihooks, G.controller, G.bdebug, G.props = hollow(), hollow(), { mainController = hollow(), getControllerSafe = function() return hollow() end }, hollow(), hollow()
G.energyStorage = { getStorage = nop, getStorages = function() return {} end }
G.powertrain = hollow({ getDevice = nop })
G.streams = hollow({ willSend = function() return false end })
G.randomGauss3 = G.randomGauss3 or function() return math.random() + math.random() + math.random() end
local real = G.rerequire
G.rerequire = function(name)
  if name:find('Thermals') then return hollow({ engineBlockTemperature = 15 }) end
  if name:find('charger') or name:find('nitrous') then return hollow() end
  return real and real(name) or require(name)
end
package.path = GAME_LUA .. '/vehicle/?.lua;' .. package.path
for _, f in ipairs({ '/common/filters.lua', '/vehicle/ve_utils.lua' }) do local ok, e = pcall(dofile, GAME_LUA .. f) if not ok then said[#said + 1] = f .. ': ' .. tostring(e) end end

local CARS = require('beamngFishing/trip/career').CARS
local function engineOf(c)
  local d = car(c.model, c.config).vdata
  local j
  for _, r in pairs(d.powertrain) do if type(r) == 'table' and r.type == 'combustionEngine' then j = deepcopy(r) end end
  for k, x in pairs(d.mainEngine) do if j[k] == nil then j[k] = x end end
  G.v = { data = d, config = {} }
  return j
end
local combustion = dofile(GAME_LUA .. '/vehicle/powertrain/combustionEngine.lua')

local out = {}
local function run(c, j, km)
  local caught, died, revs = 0, 0, {}
  for _ = 1, tries do
    electrics.values.ignitionLevel = 0
    local e = combustion.new(deepcopy(j))
    e.activeOutputPorts, e.activeOutputPortCount, e.outputAV1 = {}, 0, 0
    e.outputTorque1, e.clutchChildren, e.remainingFuelRatio = 0, {}, 1
    e.updateFuelUsage, e.checkHydroLocking, e.updateSounds = nop, nop, nil
    e.outputTorqueNames, e.outputAVNames, e.activeOutputPorts, e.activeOutputPortCount = { 'outputTorque1' }, { 'outputAV1' }, { 1 }, 1
    e.clutchChildren = { { torqueDiff = 0 } }
    e.inertia = e.inertia or 0.1
    if e.calculateInertia then pcall(e.calculateInertia, e) end
    e:setPartCondition(nil, km * 1000, 1, 1)
    e.engineMiscSounds, e.lastOutputAV1 = {}, 0
    if e.torqueUpdate == nil then e.torqueUpdate = combustion.torqueUpdate end
    e:setIgnition(1)
    electrics.values.ignitionLevel = 3
    e:activateStarter()
    local t, low, up, frame, DT = 0, false, nil, 1 / (tonumber(fps) or 60), 1 / 2000
    while t < seconds do
      for _ = 1, math.floor(frame / DT) do e:torqueUpdate(DT) end
      e:updateGFX(frame)
      t = t + frame
      if not up and (e.starterEngagedCoef or 0) == 0 and e.outputAV1 > e.starterMaxAV then up = t caught = caught + 1 end
      if not up and t > 5 then break end
      if up and t > up + 4 then revs[#revs + 1] = e.outputAV1 * 9.5493 end
      if up and e.isStalled then died = died + 1 break end
    end
  end
  table.sort(revs)
  local function at(x) return revs[math.max(1, math.floor(#revs * x))] or 0 end
  out[#out + 1] = string.format('%-9s %3d,000 km: caught %2d, died %2d of %d; revs %4.0f (%4.0f to %4.0f)', c.model, km / 1000, caught, died, tries, at(0.5), at(0.1), at(0.9))
end

for _, c in ipairs(CARS) do
  if not only or only == 'all' or only:find(c.model) then
    local j = engineOf(c)
    for km in (kms or '100000 147000 218000 312000 500000'):gmatch('%d+') do run(c, j, tonumber(km)) end
  end
end
return table.concat(out, '\n')
