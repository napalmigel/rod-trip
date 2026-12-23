-- Which copy of the mod is running (game only). Joining a BeamMP server that has Rod Trip, BeamMP mounts the server's copy
-- (mods/multiplayer/beamng_fishing.zip) and turns yours off; leaving, it deletes the server's and leaves yours off. The game
-- swaps the files so, not the Lua that runs. This does what is missing, as BeamNG.Earth does for itself:
--   the mounted copy isn't the one the running code came from: the code is unloaded and the mounted copy's loaded;
--   no copy is mounted at all (a server without the mod): the code is unloaded, its models and pictures aren't there;
--   the session over: your own copy is turned on again, if BeamMP was who turned it off;
--   the game closed (or gone down) while on the server: its list of mods says meanwhile that yours is on, for the next start. (In
--   memory too: the mod manager writes the list once more on the way out, when BeamMP deletes the server's copies.)
-- core.lua calls it from onModActivated and onModDeactivated.
local M = {}

M.DIR = '/lua/ge/extensions/beamngFishing/'
M.EXTENSION = 'beamngFishing_core'
M.LOCAL = 'beamng_fishing'             -- your own copy, by the mod manager's name
M.LOOK_S = 0.25                        -- s between two looks whether the session is over
M.DB = 'mods/db.json'                  -- the game's list of mods ...
M.DB_S = 5                             -- s between two looks at what it says of ours
M.TRIES = 3                            -- turned on again so often, if something turns it off once more
M.JOB = 'beamngFishingSwapJob'         -- (a global: it outlives the code it came from)

-- The mounted copy, told by its Lua files and their sizes; nil: none is mounted.
function M.fingerprint()
  local fs = rawget(_G, 'FS')
  if not (fs and fs.findFiles) then return nil end
  local ok, files = pcall(fs.findFiles, fs, M.DIR, '*.lua', 0, false, false)
  if not ok or type(files) ~= 'table' or #files == 0 then return nil end
  local parts = {}
  for _, p in ipairs(files) do
    local okS, n = pcall(fs.fileSize, fs, p)
    parts[#parts + 1] = tostring(p):match('[^/]+$') .. ':' .. tostring(okS and n or '?')
  end
  table.sort(parts)
  return table.concat(parts, ';')
end

local mine = nil
function M.remember() mine = M.fingerprint() end      -- (core.lua, when it's loaded)

-- Pure: what to do. had: what the running code came from; now: what is mounted.
function M.due(had, now)
  if had == nil or now == had then return nil end
  return now == nil and 'unload' or 'swap'
end

local function unload()
  local ext = rawget(_G, 'extensions')
  if ext and ext.unload then pcall(ext.unload, M.EXTENSION) end
  for k in pairs(package.loaded) do
    if type(k) == 'string' and k:gsub('%.', '/'):match('^beamngFishing/') then package.loaded[k] = nil end
  end
end

function M.check()
  local what = M.due(mine, M.fingerprint())
  if not what then return nil end
  if log then
    log('I', 'beamngFishing', what == 'swap' and 'another copy of Rod Trip is mounted: its code loaded'
      or 'no copy of Rod Trip is mounted (a server without it): put away')
  end
  local ext = rawget(_G, 'extensions')
  unload()
  if what == 'swap' and ext and ext.load then pcall(ext.load, M.EXTENSION) end
  return what
end

local function online()
  local net = rawget(_G, 'MPCoreNetwork')
  if type(net) ~= 'table' then return false end
  for _, name in ipairs({ 'isMPSession', 'isGoingMPSession' }) do
    local ok, v = pcall(net[name])
    if ok and v == true then return true end
  end
  return false
end

-- The mod manager's own record of your copy (not a copy of it), or nil.
local function record()
  local mm = rawget(_G, 'core_modmanager')
  local ok, db = pcall(function() return mm.getModDB(M.LOCAL) end)
  return ok and type(db) == 'table' and db or nil
end

-- (by its file, not by what the record says: that says 'on' all the while, see wait)
local function isOn()
  local db, fs = record(), rawget(_G, 'FS')
  if not db then return false end
  local ok, v = pcall(function() return fs:isMounted(db.fullpath) end)
  if ok and type(v) == 'boolean' then return v end
  return db.active == true
end

-- The list on the disk: your copy on. (The manager writes it again whenever a mod goes on or off; it reads it when the game starts.)
function M.keepOn()
  local ok, db = pcall(jsonReadFile, M.DB)
  local m = ok and type(db) == 'table' and type(db.mods) == 'table' and db.mods[M.LOCAL]
  if type(m) ~= 'table' or m.active == true then return false end
  m.active = true
  return (pcall(jsonWriteFile, M.DB, db, true))
end

-- Waits for the session's end and turns your copy on again. (A job of the game's own: the code that began it may be long gone.)
local function wait(job, s)
  if coroutine.running() == nil then s.live = false return end        -- (background jobs are off: it would never end)
  while s.live do
    job.sleep(M.LOOK_S)
    s.disk = (s.disk or 0) + M.LOOK_S
    if s.live and online() then
      local db = record()
      if db and db.active == false then db.active = true end
      if s.disk >= M.DB_S then s.disk = 0 M.keepOn() end
    elseif s.live then
      if isOn() or s.tries >= M.TRIES then
        s.live = false
      else
        s.tries = s.tries + 1
        pcall(rawget(_G, 'core_modmanager').activateMod, M.LOCAL)
      end
    end
  end
end

-- A mod was turned off (mod: the mod manager's record).
function M.turnedOff(mod)
  if type(mod) == 'table' and mod.modname == M.LOCAL then
    local s = rawget(_G, M.JOB)
    if not online() then
      if s then s.live = false end                     -- (you did it, not BeamMP: it stays off)
    elseif not (s and s.live) then
      local js = rawget(_G, 'core_jobsystem')
      s = { live = true, tries = 0 }
      if js and js.create and pcall(js.create, wait, 1, s) then rawset(_G, M.JOB, s) end
    end
  end
  return M.check()
end

return M
