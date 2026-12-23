-- The copies of the mod on a BeamMP server (swap.lua), with a stand-in for the game's mod manager and its jobs.
local h = require('helpers')
local T = {}

-- mounted: the copies on, by name: { files = { name = size } }; the last one turned on wins, as in the game.
local function world()
  local w = { copies = { beamng_fishing = { ['core.lua'] = 100, ['rig.lua'] = 7 } }, on = { 'beamng_fishing' }, loads = {}, jobs = {} }
  local function top() return w.copies[w.on[#w.on] or ''] or {} end
  FS = { findFiles = function(_, dir) local r = {} for n in pairs(top()) do r[#r + 1] = dir .. n end return r end,
    fileSize = function(_, p) return top()[p:match('[^/]+$')] end,
    isMounted = function(_, p) for _, n in ipairs(w.on) do if '/mods/' .. n .. '.zip' == p then return true end end return false end }
  local swap
  local function code() package.loaded['beamngFishing/swap'] = nil swap = require('beamngFishing/swap') swap.remember() w.running = true end
  extensions = { unload = function(n) w.loads[#w.loads + 1] = '-' .. n w.running = false end,
    load = function(n) w.loads[#w.loads + 1] = '+' .. n code() end }
  local function isOn(name) for i, n in ipairs(w.on) do if n == name then return i end end end
  w.db = {}
  core_modmanager = { getModDB = function(n)
      if w.copies[n] and not w.db[n] then w.db[n] = { modname = n, fullpath = '/mods/' .. n .. '.zip', active = isOn(n) ~= nil } end
      return w.copies[n] and w.db[n] end,
    activateMod = function(n) if not isOn(n) then w.on[#w.on + 1] = n end
      core_modmanager.getModDB(n).active = true
      if w.running then swap.check() else extensions.load('beamngFishing_core') end end }
  function w.off(n) core_modmanager.getModDB(n).active = false table.remove(w.on, isOn(n)) if w.running then swap.turnedOff({ modname = n }) end end
  core_jobsystem = { create = function(fn, _, ...) local c = coroutine.create(fn)
    w.jobs[#w.jobs + 1] = c assert(coroutine.resume(c, { sleep = function() coroutine.yield() end }, ...)) end }
  function w.tick() for _, c in ipairs(w.jobs) do if coroutine.status(c) == 'suspended' then assert(coroutine.resume(c)) end end end
  w.net = false
  MPCoreNetwork = { isMPSession = function() return w.net end, isGoingMPSession = function() return false end }
  beamngFishingSwapJob = nil
  code()
  return w
end
local function away() FS, extensions, core_modmanager, core_jobsystem, MPCoreNetwork, beamngFishingSwapJob = nil, nil, nil, nil, nil, nil end

function T.theServersCopyRunsAndYoursComesBack()
  local w = world()
  w.net = true
  w.copies.multiplayerbeamng_fishing = { ['core.lua'] = 120, ['rig.lua'] = 7 }
  core_modmanager.activateMod('multiplayerbeamng_fishing')
  h.eq(table.concat(w.loads, ' '), '-beamngFishing_core +beamngFishing_core', 'another version: swapped')
  w.off('beamng_fishing')
  h.eq(#w.loads, 2, 'already the one that runs')
  for _ = 1, 5 do w.tick() end
  h.eq(#w.on, 1, 'nothing while the session lasts')
  h.eq(w.db.beamng_fishing.active, true, 'but the list says it is on: it is written once more when the game is closed there')
  w.copies.multiplayerbeamng_fishing, w.on = nil, {}     -- (it leaves: the server's copy deleted, without a hook)
  w.net = false
  w.tick()
  h.eq(w.on[1], 'beamng_fishing', 'yours on again')
  h.eq(#w.loads, 4, 'and its code')
  w.tick() w.tick()
  h.eq(coroutine.status(w.jobs[1]), 'dead')
  away()
end

function T.theSameVersionStays()
  local w = world()
  w.net = true
  w.copies.multiplayerbeamng_fishing = { ['core.lua'] = 100, ['rig.lua'] = 7 }
  core_modmanager.activateMod('multiplayerbeamng_fishing')
  w.off('beamng_fishing')
  h.eq(#w.loads, 0)
  away()
end

function T.aServerWithoutIt()
  local w = world()
  w.net = true
  w.off('beamng_fishing')
  h.eq(table.concat(w.loads, ' '), '-beamngFishing_core', 'put away')
  w.net = false
  w.tick()
  h.eq(w.on[1], 'beamng_fishing') h.eq(w.loads[2], '+beamngFishing_core')
  away()
end

function T.turnedOffByYouItStaysOff()
  local w = world()
  w.off('beamng_fishing')
  h.eq(#w.jobs, 0) h.eq(#w.on, 0)
  away()
end

function T.anotherModIsNoneOfOurs()
  local w = world()
  w.net = true
  w.copies.other = nil
  local swap = require('beamngFishing/swap')
  h.eq(swap.turnedOff({ modname = 'other' }), nil)
  h.eq(#w.jobs, 0) h.eq(#w.loads, 0)
  away()
end

-- The game closed on the server: the list of mods on the disk has yours on, though the manager wrote it off.
function T.closedOnTheServer()
  local w = world()
  local disk = { header = { version = 1 }, mods = { beamng_fishing = { active = false, modname = 'beamng_fishing' }, other = { active = false } } }
  local writes = 0
  jsonReadFile = function(p) return p == 'mods/db.json' and disk or nil end
  jsonWriteFile = function(p, d) h.eq(p, 'mods/db.json') disk, writes = d, writes + 1 return true end
  w.net = true
  w.copies.multiplayerbeamng_fishing = { ['core.lua'] = 100, ['rig.lua'] = 7 }
  core_modmanager.activateMod('multiplayerbeamng_fishing')
  w.off('beamng_fishing')
  for _ = 1, 60 do w.tick() end
  h.eq(disk.mods.beamng_fishing.active, true) h.eq(disk.mods.other.active, false, 'nobody else\'s') h.eq(writes, 1, 'once')
  disk.mods.beamng_fishing.active = false               -- (another mod went off: written anew)
  for _ = 1, 25 do w.tick() end
  h.eq(disk.mods.beamng_fishing.active, true) h.eq(writes, 2)
  jsonReadFile, jsonWriteFile = nil, nil
  away()
end

-- The modScript of a server's copy, run by the mod manager while a version runs that can't make way by itself.
function T.anOlderVersionIsPutAway()
  local unloaded, modes, called = {}, {}, 0
  setExtensionUnloadMode = function(n, m) modes[n] = m end
  extensions = { unload = function(n) unloaded[#unloaded + 1] = n beamngFishing_core = nil end }
  local kept = {}
  for k, v in pairs(package.loaded) do kept[k] = v end
  local function run() assert(loadfile('mod/beamng_fishing/scripts/beamng_fishing/modScript.lua'))() end
  local function has() for k in pairs(package.loaded) do if tostring(k):match('^beamngFishing') then return true end end return false end
  run()
  h.eq(#unloaded, 0, 'none runs: nothing to do') h.eq(modes.beamngFishing_core, 'manual')
  beamngFishing_core = { swap = {}, onUpdate = function() end }
  run()
  h.eq(#unloaded, 0, 'one that knows how is left to do it')
  local old = { onUpdate = function() called = called + 1 end, actionDown = function() end }
  beamngFishing_core = old
  package.loaded['beamngFishing/rig'] = {}
  run()
  h.eq(table.concat(unloaded), 'beamngFishing_core') h.eq(old.onUpdate, nil, 'no hook of its called any more') h.eq(type(old.actionDown), 'function')
  h.eq(has(), false, 'its modules forgotten')
  for k, v in pairs(kept) do package.loaded[k] = v end
  setExtensionUnloadMode, beamngFishing_core = nil, nil
  away()
end

return T
