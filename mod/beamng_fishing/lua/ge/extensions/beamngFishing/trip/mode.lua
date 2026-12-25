-- Trip mode's middle (docs/trip/design.md): it loads the areas (workshop, fluids, robot, world, career: trip/<area>.lua), starts and ends a
-- trip, keeps it in a file, and passes the frame, the HUD and the game's news on. An area that's missing or fails doesn't stop the
-- others: its error is logged (five times at most). With no trip on, nothing here does anything.
-- A trip: { v = 1, seed, level, played (s), began (os.time), how = { hard = 'fair', ... }, areas = { <area> = its own plain data } }.
local planet = require('beamngFishing/trip/planet')
local M = {}

M.AREAS = { 'workshop', 'fluids', 'robot', 'world', 'career' }
M.HEARS = { 'onVehicleSpawned', 'onVehicleDestroyed', 'onVehicleResetted', 'onVehicleSwitched', 'onClientStartMission', 'onClientEndMission',
  'onUiChangedState', 'onInputBindingsChanged',                    -- (a menu's page, the keys: doors.lua)
  'onBeamNGEarthContentChanged',                                   -- (it made something solid: wayout.lua)
  'onBeamNGEarthRebased', 'onBeamNGEarthTeleported',                -- (the world's origin moved: x, y, z kept from before are carried along)
  'onNavgraphReloaded',                                            -- (the map has roads, or others: planet.lua)
  'onInstabilityDetected',                                         -- (a car whose physics ran away: cars.lua)
  'onVehicleTriggersExecuteLink',                                  -- (a door's own handle, a bonnet's: lids.lua)
  'onJbeamLoadingPhase1', 'onJbeamLoadingPhase2' }                 -- (a car being built of its parts: cars.lua)
M.DIR = '/settings/beamngFishing/road/'                  -- each map keeps its own road: <level>.json here ...
M.OLD = '/settings/beamngFishing/trip.json'             -- ... and the one there was before that
M.WAIT_S = 2.5              -- s a map must stand, you in it, before the road begins by itself
M.DARK_S = 1.2              -- s till it's all dark (the HUD's .bf-night): then the world changes ...
M.LIGHT_S = 0.8             -- ... and s it stays dark after that: what has just come has settled
M.READY_S = 3               -- s it's waited for at most, what must be ready first
M.SETTLE_S = 10             -- s more it stays dark, at most, for an area that isn't done (settling()) ...
M.SETTLE_EARTH_S = 13       -- ... on BeamNG.Earth, where the country has to be asked for first
M.AGAIN_S = 20              -- s till it's tried again when it couldn't
M.SAVE_S = 60               -- s of play between saves ...
M.STANDS_MS = 0.5           -- m/s: slower stands: then a picture is made with it (lastlook.lua)
M.SOON_S = 3                -- ... and after something was taken, bought, put down (touch)
M.BEFORE_S = 600            -- s of play between the older ones kept
M.dev = {}                  -- <area> -> its test functions

local rest = require('beamngFishing/trip/rest')
M.shared = require('beamngFishing/trip/shared')
local lastlook = require('beamngFishing/trip/lastlook')
local core                  -- core.lua's: P, save, st, send, player, hands, water, ...
local ctx = nil
local areas = {}            -- name -> module
local trip = nil            -- the one going on
local ears = {}             -- event -> { fn ... }
local slowT, saveT = 0, 0
local waited, tries = 0, 0    -- s this map stands; how often the road was tried on it
local beforeAt = nil        -- the trip's clock when the older one was kept
local quiet = rest.new()     -- nobody there: the road rests
local stopped = false        -- ... and the hour with it
local dark = nil            -- it's dark, so that nobody sees the world change: { t (s to go), go, hold, ready }
local failed = {}           -- area -> errors so far
local opened = nil          -- a server's road that waits for its dark (open)

------------------------------------------------------------------------------------------
-- the rules (pure)

-- A trip as it was saved, put right: nil if it isn't one.
function M.normalize(t)
  if type(t) ~= 'table' or t.v ~= 1 or type(t.level) ~= 'string' then return nil end
  t.seed = math.floor(tonumber(t.seed) or 1)
  t.played = math.max(0, tonumber(t.played) or 0)
  t.how = type(t.how) == 'table' and t.how or {}
  t.areas = type(t.areas) == 'table' and t.areas or {}
  t.director = type(t.director) == 'table' and t.director or {}
  for _, a in ipairs(M.AREAS) do if type(t.areas[a]) ~= 'table' then t.areas[a] = {} end end
  return t
end

-- A new one.
function M.new(level, seed, how)
  return M.normalize({ v = 1, level = level, seed = seed, how = how, began = os.time(), played = 0, areas = {} })
end

------------------------------------------------------------------------------------------
-- the areas

local function guard(name, fn, ...)
  local ok, a, b = pcall(fn, ...)
  if ok then return a, b end
  failed[name] = (failed[name] or 0) + 1
  if failed[name] <= 5 and log then log('E', 'beamngFishing', 'trip, ' .. name .. ': ' .. tostring(a)) end
end

local function each(what, ...)
  for _, name in ipairs(M.AREAS) do
    local m = areas[name]
    if m and m[what] then guard(name, m[what], ...) end
  end
end

function M.active() return trip ~= nil end
function M.current() return trip end
function M.area(name) return areas[name] end

function M.on(event, fn)
  ears[event] = ears[event] or {}
  table.insert(ears[event], fn)
end
function M.emit(event, ...)
  for _, fn in ipairs(ears[event] or {}) do guard('event ' .. event, fn, ...) end
end

-- Once, from core.lua.
function M.setup(c)
  core = c
  ears = {}
  local items, sfx, visuals = require('beamngFishing/items'), require('beamngFishing/sfx'), require('beamngFishing/visuals')
  ctx = setmetatable({ items = items, sfx = sfx, visuals = visuals, motes = visuals.motes, active = M.active, area = M.area, on = M.on, emit = M.emit,
    start = M.start, stop = M.stop, save = M.save, saved = M.saved, resume = M.resume, opened = M.opened, with = function() return M.with end, touch = M.touch, gone = function() return M.gone == true end,
    state = function(name) return trip and trip.areas[name] or {} end,
    trip = function() return trip end,
    inDark = M.inDark, boot = M.boot, dark = function() return dark ~= nil and dark.go ~= nil end, black = function() return dark ~= nil end,
    clock = function() return trip and trip.played or 0 end,
    resting = M.resting,
    folder = function() return M.path(trip and trip.level):gsub('%.json$', '/') end,   -- (files of an area's own, this road's)
    rand = function() return math.random() end,
    banner = function(text, sound)
      c.st().banner = text
      if sound then sfx.play(sound) end
      c.send()
    end,
    tell = function(id, lua)
      local o = be:getObjectByID(id)
      if o then o:queueLuaCommand(lua) end
      return o ~= nil
    end,
    saveProfile = c.save }, { __index = c })
  M.shared.setup({ mode = M, online = function() return c.together ~= nil and c.together() end, fire = function(json) c.fireRoad(json) end, level = function() return getCurrentLevelIdentifier and getCurrentLevelIdentifier() or nil end,
    how = function(h) return areas.career and areas.career.choice(h.hard) or {} end, area = M.area, hour = c.hour, DAY_S = 2880, BEGIN_H = 9,      -- (career.lua's DAY_S, BEGIN_H)
    friends = function() return c.friends and c.friends() or {} end, player = function() return c.player() end, places = function() return areas.career and areas.career.places and guard('its places', areas.career.places) or {} end,
    road = c.road or function() return false end, onFoot = function() local w = rawget(_G, 'gameplay_walk') if w and w.setWalkingMode then pcall(w.setWalkingMode, true) end end,
    setHour = function(h) if areas.career then areas.career.setHour(h) end end, say = function(text) c.message(text, 6) end, rand = math.random,
    place = function(x) return areas.career ~= nil and areas.career.laid(x) end, strike = function(tid) if areas.career then areas.career.struck(tid) end end, promise = function() end })
  ctx.together = M.shared.rules
  ctx.whereabouts = M.shared.friends                   -- (where the others are, in words)
  ctx.choice = M.shared.choice                         -- (where you chose to be on a road with others)
  ctx.commons = M.shared.commons                       -- (what's everybody's on a road with others)
  local cars = require('beamngFishing/trip/cars')
  ctx.cars = cars
  ctx.director = require('beamngFishing/trip/director')   -- (what happens next, in what words; its memory: ctx.mem())
  ctx.mem = function() return trip and trip.director or {} end
  if cars.setup then guard('cars', cars.setup, ctx) end
  areas = {}
  for _, name in ipairs(M.AREAS) do
    local ok, m = pcall(require, 'beamngFishing/trip/' .. name)
    if ok and type(m) == 'table' then
      areas[name], M.dev[name] = m, m.dev
    elseif not tostring(m):find('not found') and log then
      log('E', 'beamngFishing', 'trip area ' .. name .. ': ' .. tostring(m))
    end
  end
  each('setup', ctx)
end

------------------------------------------------------------------------------------------
-- a trip

local function level() return getCurrentLevelIdentifier and getCurrentLevelIdentifier() or nil end

local function begin(t)
  trip = t
  quiet = rest.new()
  rest.forget()
  slowT, saveT, beforeAt = 0, 0, t.played
  M.emit('beginning', t)                               -- (its purse and gear in place of yours, before anybody looks at them)
  for _, name in ipairs(M.AREAS) do
    local m = areas[name]
    if m and m.start then guard(name, m.start, t.areas[name], t.how) end
  end
  if core.setMap then core.setMap(M.MAP, true) end
  M.emit('started', t)
  core.send()
end

-- Where a map's road is kept (before: as it was some time ago, to go back to when something went badly wrong).
-- M.with: the id of a server's road you're on (shared.lua): its file is another one.
M.with = nil
function M.path(l, before)
  return M.DIR .. tostring(l or level()):lower():gsub('[^%w_%-]', '_') .. (M.with and '_with_' .. tostring(M.with):gsub('[^%w]', '') or '') .. (before and '_before' or '') .. '.json'
end

-- The last look at this map's road: its picture's file; for the interface (nil: none).
local function picture(l) return (M.path(l):gsub('%.json$', '.jpg')) end
function M.picture() return level() and lastlook.url(picture()) or nil end

-- A new trip here (how: career.lua's choices). True, or false and why.
function M.start(how)
  if trip then return false, 'Already on the road' end
  local l = level()
  if not l then return false, 'Not here' end
  lastlook.drop(picture())
  begin(M.new(l, os.time() % 2147483647, how or {}))
  M.save()
  return true
end

-- This map's saved one (nil: none), without starting it. before: the older one.
function M.saved(before)
  if not jsonReadFile or not level() or before and M.with then return nil end      -- (with others nobody goes back: what was given away since would be there twice)
  local ok, t = pcall(jsonReadFile, M.path(nil, before))
  t = ok and M.normalize(t) or nil
  if not t and not before and not M.with then
    ok, t = pcall(jsonReadFile, M.OLD)
    t = ok and M.normalize(t) or nil
    if t and t.level ~= level() then t = nil end
  end
  return t
end

-- Go on with the saved one (before: with the older one). True, or false and why.
function M.resume(before)
  if trip then return false, 'Already on the road' end
  local t = M.saved(before)
  if not t then return false, 'No saved road' end
  if t.level ~= level() then return false, 'The saved road is on another map: ' .. t.level end
  begin(t)
  return true
end

-- A road into its file: true when it's in there. (Written beside it and put in its place: a crash in the middle leaves the one before whole.)
function M.write(t)
  if not jsonWriteFile then return false end
  local ok, done = pcall(jsonWriteFile, M.path(t.level), t, false, nil, true)
  if not ok and log then log('E', 'beamngFishing', 'the trip was not saved: ' .. tostring(done)) end
  return ok and done ~= false
end

-- One that shared.lua has read already, begun in the dark: when it's its turn. first(): just before it does.
function M.open(t, first)
  local c = areas.career
  if trip or not (c and c.ui) then return false end
  opened = { t = t, first = first }
  return guard('opening', c.ui, 'open')
end
function M.opened()
  local o = opened
  opened = nil
  if not o or trip or not M.with then return end         -- (the line went while it got dark)
  if o.first then guard('what the server says', o.first) end
  begin(o.t)
  M.save()
end

-- Every area may put its things into its state first (save()). True when it's written.
function M.save()
  if not trip then return false end
  each('save', trip)
  saveT = 0
  if jsonWriteFile then
    if not M.with and trip.played - (beforeAt or 0) >= M.BEFORE_S then
      beforeAt = trip.played
      local older = deepcopy(trip)
      M.emit('older', older)                           -- (whoever has files of his own beside it copies them: the cars' shapes)
      pcall(jsonWriteFile, M.path(trip.level, true), older, false, nil, true)
    end
    return M.write(trip)
  end
  return false
end

-- Something changed that would be missed: saved within SOON_S.
function M.touch() saveT = math.max(saveT, M.SAVE_S - M.SOON_S) end

-- It ends: everything of it out of the world. keep: it can be gone on with (else its files are emptied). gone: the level went, and
-- everything in it.
function M.stop(keep, gone)
  if not trip then return end
  M.wake()
  local was = trip.level
  M.gone = gone == true
  if keep then
    beforeAt = trip.played                             -- (the older one stays as it is: it may be what's gone back to)
    M.save()
  end
  M.emit('stopping', keep, gone)
  each('stop')
  trip = nil
  if core.setMap then core.setMap(M.MAP, false) end
  M.emit('stopped', keep, gone)                        -- (your own purse and gear again)
  if not keep then lastlook.drop(picture(was)) end
  if not keep and jsonWriteFile then
    for _, p in ipairs({ M.path(was, false), M.path(was, true), M.OLD }) do pcall(jsonWriteFile, p, {}, true) end
  end
  M.gone = false
  core.send()
end

-- This map's road, not on now, is given up for a new one: its files emptied, as when one that's on is ended for good.
function M.drop()
  if trip or not M.saved() then return end
  if ctx.cars.drop then guard('cars', ctx.cars.drop) end
  lastlook.drop(picture())
  for _, p in ipairs({ M.path(nil, false), M.path(nil, true), M.OLD }) do pcall(jsonWriteFile, p, {}, true) end
end

-- The level goes, or the mod: the trip is kept, its things are gone with the level.
function M.levelGone()
  M.stop(true, true)
  M.shared.shut()
  dark = nil
  waited, tries = 0, 0
end

-- The road is the game: with the switch on (core.lua's cfg.road) it begins by itself on every map, or goes on where it was left. dt: s, the
-- player there. (career.lua says whether it can be here: free roam, no server; and what beginning takes.)
function M.auto(dt, pl)
  if M.shared.rules() then return end                    -- (on a server the server says)
  if trip or dark or not (core and core.road and core.road()) then waited = 0 return end
  if not pl then waited = 0 return end
  waited = waited + dt
  if waited < (tries == 0 and M.WAIT_S or M.AGAIN_S) then return end
  -- (on BeamNG.Earth: once there's ground here; a new road also needs roads)
  if not planet.there(M.saved() == nil) then waited = waited - 1 return end
  waited, tries = 0, tries + 1
  local c = areas.career
  if not (c and c.ui and c.can) then return end
  local ok = guard('auto', c.can)
  if not ok or core.asks and guard('asked', core.asks) then return end                -- (first.lua: nothing begins before you've said so)
  guard('auto', c.ui, M.saved() and 'resume' or 'start', core.roadHard())
end

-- The switch turned: on, the road is there at once; off, all of it is kept and your own things are back.
function M.switched(on)
  waited, tries = on and M.WAIT_S or 0, 0
  if on or not trip then return end
  local c = areas.career
  if not (c and c.ui and guard('switched', c.ui, 'pause')) then M.stop(true) end      -- (its cars are read first: a second, in the dark)
end

-- It gets dark, then go() is done (once ready() is true, or it took too long: most s), and it's light again as soon as hold() isn't true and the areas have settled (settle s of that at most). False: it's dark already.
function M.inDark(go, hold, ready, most, settle)
  if dark and dark.go then return false, 'Please wait' end
  dark = { t = dark and 0 or M.DARK_S, go = go, hold = hold, ready = ready, most = most or M.READY_S, settle = settle or planet.here() and M.SETTLE_EARTH_S or M.SETTLE_S }
  if core.ensureHud then core.ensureHud() end
  core.send()
  return true
end

-- A line of the self-test while it's dark (you're a machine that looks about before it opens its eyes): what, and what of it. ctx.boot.
function M.boot(what, says)
  if not dark then return end
  dark.lines = dark.lines or {}
  dark.lines[#dark.lines + 1] = { what = tostring(what), says = tostring(says) }
  core.send()
end

-- Has an area something to do yet that's better not seen (world.lua: the map looked over, the first wrecks made)? Its settling() says so; SETTLE_S at most.
local function settling()
  if not trip then return false end
  for _, name in ipairs(M.AREAS) do
    local m = areas[name]
    if m and m.settling and guard(name, m.settling) then return true end
  end
  return false
end

local function darkness(dt)
  dark.t = dark.t - dt
  if dark.t > 0 then return end
  local d = dark
  if d.go then
    if d.ready and d.t > -d.most and not d.ready() then return end
    dark = { t = M.LIGHT_S, hold = d.hold, lines = d.lines, settle = d.settle }
    guard('in the dark', d.go)
  elseif not (d.hold and d.hold()) and not (d.t > -(d.settle or M.SETTLE_S) and settling()) then
    dark = nil
    core.send()
  end
end

-- Easier or harder on the way (how: career.lua's choice(name)): the areas have this very table.
function M.setHow(how)
  if not trip then return end
  for k in pairs(trip.how) do trip.how[k] = nil end
  for k, v in pairs(how) do trip.how[k] = v end
  M.emit('how', trip.how)
  M.touch()
end

------------------------------------------------------------------------------------------
-- nobody there (rest.lua): the areas get dt = 0, as in a paused game, and the hour stands. Whoever counts by a clock of his own (in a car, by the
-- hour) asks ctx.resting(), or hears ctx.on('rest', fn(is)).

function M.resting() return trip ~= nil and quiet.on end
function M.touched() rest.touched() end
function M.controls(id, s) rest.controls(id, s) end

-- (the hour is the player's on BeamNG.Earth, and where he stopped it himself)
local function hourRuns(on)
  local e = rawget(_G, 'core_environment')
  if not (e and e.getTimeOfDay and e.setTimeOfDay) or level() == 'beamng_earth' then return end
  pcall(function()
    local t = e.getTimeOfDay()
    if on and stopped then e.setTimeOfDay({ play = true })
    elseif not on and t and t.play then e.setTimeOfDay({ play = false }) stopped = true end
  end)
  if on then stopped = false end
end

function M.wake()
  quiet.idle = 0
  if not quiet.on then return end
  quiet.on = false
  hourRuns(true)
  M.emit('rest', false)
  core.send()
end

-- Is something on that one sits and watches? (An area's watched(pl) says so, core.lua's too.)
local function watched(pl)
  if core.watched and core.watched(pl) then return true end
  for _, name in ipairs(M.AREAS) do
    local m = areas[name]
    if m and m.watched and guard(name, m.watched, pl) then return true end
  end
  return false
end

local function nobody(dtReal, pl)
  if M.with then return end                              -- (with others the road never rests)
  local o = rest.look(quiet, dtReal, pl, ctx.tell)
  o.hold, o.watched = M.blind() or pl == nil, watched(pl)
  local now = rest.step(quiet, math.min(dtReal, 1), o)
  if now == 'rest' then
    lastlook.ask(picture())
    M.save()
    hourRuns(false)
    M.emit('rest', true)
    core.send()
  elseif now == 'wake' then
    quiet.on = true                                    -- (wake() does what there is to do)
    M.wake()
  end
end

------------------------------------------------------------------------------------------
-- the frame, the HUD, the news

function M.update(dtReal, dt, pl)
  if dark then darkness(dtReal) end
  local c = areas.career
  M.shared.update(dtReal, os.clockhp(), pl, function() return not (dark and dark.go) and c ~= nil and c.can ~= nil and guard('auto', c.can) == true end)
  if not trip then M.auto(dtReal, pl) return end
  if dt > 0 then nobody(dtReal, pl) end
  guard('the last look', lastlook.update, M.blind())
  if quiet.on then dt = 0 end
  trip.played = trip.played + dt
  planet.update()
  each('update', dt, pl, dtReal)
  if dt <= 0 then return end
  slowT, saveT = slowT + dt, saveT + dt
  if slowT >= 1 then
    guard('planet', planet.note)
    each('slow', slowT, pl)
    slowT = 0
  end
  if saveT >= M.SAVE_S then
    saveT = 0
    M.save()
    if pl and not (pl.veh and pl.veh:getVelocity():length() > M.STANDS_MS) then guard('the last look', lastlook.ask, picture()) end
  end
end

-- Into the HUD's state: s.gauges = { { id, label, value (0..1), text, tone ('good', 'low', 'bad') } ... }, s.panel = { title, rows = { { name,
-- detail, value, tone, sel } ... } }: whatever the areas put there.
function M.hud(s)
  if dark then s.asleep, s.night = true, dark.lines end
  if not trip then return end
  s.trip, s.gauges = true, {}
  s.standby = quiet.on or nil                          -- (the one quiet word of it)
  each('hud', s)
  if #s.gauges == 0 then s.gauges = nil end            -- (an empty table would reach the HUD as an object)
end

function M.says(name, id, data)
  local m = trip and areas[name] or areas[name]
  if m and m.says then guard(name, m.says, id, data) end
end

-- The game's own news (HEARS), to whoever has a function of that name.
function M.heard(name, ...)
  guard('planet', planet.heard, name, ...)
  if not trip then return end
  local info = ...
  if name == 'onUiChangedState' and info ~= 'play' and not M.blind() then guard('the last look', lastlook.ask, picture()) end      -- (the menu: one leaves by it)
  if name == 'onBeamNGEarthRebased' then guard('planet', planet.carry, type(info) == 'table' and info.purpose == 'teleport') end
  each(name, ...)
end

-- A key of trip mode's own (the action map MAP, on while a trip is: core/input/actions/beamngFishing.json): an area's key(what).
M.MAP = 'BeamNGFishingTrip'
-- on: pressed (false: let go of).
function M.key(name, what, on)
  rest.touched()
  local m = trip and areas[name]
  if m and m.key and (on == false or not core.menuOpen()) then guard(name, m.key, what, on ~= false) end   -- (let go of, always told)
end

-- A key of an area's that's held counts as let go of (core.lua's unpress): its cut().
function M.cut() if trip then each('cut') end end

-- You see nothing now: it's dark while the world changes, or you're shut down.
function M.blind()
  local r = trip and areas.robot
  return dark ~= nil or (r ~= nil and r.busy ~= nil and r.busy() == true)
end

-- What the phone's Road app shows: { active, saved, <area> = its view() }.
function M.view()
  local t = not trip and M.saved() or nil
  local out = { active = trip ~= nil, saved = t and { level = t.level, played = t.played } or nil, played = trip and trip.played or nil }
  for _, name in ipairs(M.AREAS) do
    local m = areas[name]
    if m and m.view then out[name] = guard(name, m.view) end
  end
  return out
end

return M
