-- The start window (Start.vue; docs/trip/design.md §7). The first time ever: "How do you want to play?", just the fishing, or life on the road, easy, fair or hard. From then on, every
-- time a map comes up: "Welcome back", on with what you did last, a new road, or just fishing; nothing of a road begins before you've said so (cfg.each false: it isn't asked, a road goes on
-- by itself). On BeamNG.Earth another page asks where a new road begins (trip/whereto.lua). Put away with Esc, nothing begins, and the phone's Settings open it again.
-- It isn't asked again in the same map: not after a Go on the planet, nor when the game's Lua was loaded anew while a road was on (cfg.riding: on which map one is).
-- On a server with our plugin it's asked too (page 'with'): that server's road, or just fishing (trip/shared.lua says what there is, and does it).
-- core.lua keeps the settings: chosen, road, roadHard, each, riding.
local planet = require('beamngFishing/trip/planet')
local whereto = require('beamngFishing/trip/whereto')
local atlas = require('beamngFishing/trip/atlas')
local brief = require('beamngFishing/trip/brief')
local M = {}

M.ROUTE = 'beamngFishingStart'  -- ui/ui-vue/mods/beamngFishing/index.js registers it
M.WAIT_S = 2.5                  -- s in the map before it's shown
M.AGAIN_S, M.TRIES = 4, 5       -- s after which it's tried again if something else took the screen (the game's own first words), and how often
M.LEVELS = { 'easy', 'fair', 'hard' }

local c                         -- cfg, set(key, value), save(), P(), player(), menuOpen(), navigate(route), close(), connected(), trip (mode.lua), tip() (how fishing begins), at() -> the screen that's up (its name) or nil
local level, t, tries, up = nil, 0, 0, false
local entered = false           -- a map came up since this Lua began (else the Lua was loaded anew in the middle of one)
local done, later = false, false -- answered, in this map; put away
local sure = nil                -- the new road chosen that would take the old one's place: 'easy' ...
local leaving = false           -- the mod is being put away: the road stops, but it was on
local clock = 0
local closing, shut = false, nil -- we close our screen ourselves; else: when it went (Esc: the game itself closes a screen by it, whatever is on it)
local withT, withDone = 0, false -- s since the server said what there is; answered, on this server
local stepped = nil             -- when a page back was last asked for: by the same Esc, if our screen heard it too

M.SAME_S = 0.6                  -- s between the two for them to be one press

local function here() return getCurrentLevelIdentifier and getCurrentLevelIdentifier() or nil end
local function riding(on)
  if c.cfg.riding == on or leaving then return end
  c.cfg.riding = on
  c.save()
end

function M.setup(core)
  c = core
  local close = core.close
  c.close = function() closing = true close() end
  c.up = function() return up end
  c.push = function() if up and guihooks then guihooks.trigger('BeamNGFishingStart', M.view()) end end
  c.show = function() if up then c.push() else c.navigate(M.ROUTE) end end
  whereto.setup(c)
  leaving = false
  if c.trip.on then
    c.trip.on('started', function() riding(here()) end)
    c.trip.on('stopped', function(_, gone) if not gone then riding(nil) end end)      -- (the level went: that's for the next map to say)
  end
end
function M.forget()
  level, t, tries, entered, done, later, sure, leaving = nil, 0, 0, false, false, false, nil, false
  closing, shut, stepped = false, nil, nil
  whereto.forget()
end
-- (the mod is unloaded: the road it takes along with it was on)
function M.leaving() leaving = true end

-- (what there is on the server, newly said)
function M.offered() if up and c then c.push() end end

-- What is chosen: 'fishing', 'easy', 'fair', 'hard', or nil: nothing yet.
function M.now(cfg)
  if not cfg.chosen then return nil end
  return cfg.road and cfg.roadHard or 'fishing'
end

local function roaming()
  local gs = rawget(_G, 'core_gamestate')
  local s = type(gs) == 'table' and type(gs.state) == 'table' and gs.state.state
  return s == nil or s == 'freeroam' or s == 'multiplayer'      -- (BeamMP's own word for it)
end

-- Is it still to be asked, in this map?
local function due()
  if done or later then return false end
  if not c.cfg.chosen then return true end
  if c.cfg.each == false then return false end
  return entered or c.cfg.road == true and c.cfg.riding ~= here()
end

-- May a road begin by itself now? (mode.lua asks, when it could.) True: no, it's asked here, or was put away.
function M.asks()
  if not c then return false end
  if up and not done or later or whereto.on() or due() then return true end        -- (answered, it's still on its way out: it needn't wait for that)
  return whereto.wanted() and whereto.asks()
end

-- The game's news (core.lua).
function M.heard(name, ...)
  if name == 'onClientStartMission' then
    t, tries, entered, done, later, sure = 0, 0, true, false, false, nil
    if c then riding(nil) end
  end
  whereto.heard(name, ...)
end

-- Is there a road of this map, or could there be one?
local function road()
  local career = c.trip.area('career') or {}
  local saved = c.trip.saved()
  if saved or not career.can then return saved, true end
  local ok, why = career.can()
  return nil, ok or not (type(why) == 'string' and why:find('no road'))
end

-- Esc: a page back, or put away. same: our screen heard it as well, and has gone back already.
local function esc(same)
  local page = whereto.page()
  if whereto.on() and not page then return end           -- (its map took the screen)
  if same then c.show()
  elseif page then whereto.where(page.page == 'ask' and 'page' or 'back')
  elseif sure then sure = nil c.show()
  else M.later() end
end

-- On a server: is there one's road to be asked about?
local function server()
  local sh = c.trip.shared
  return c.connected() and sh ~= nil and sh.rules() and sh.offer ~= nil and not sh.offer.none and sh or nil
end
-- On with it, there where you left. (On BeamNG.Earth you may have come up somewhere else: back there first. By a friend only if you say so: choose's 'friend'.)
function M.goOn(sh)
  local t = sh.saved()
  local me = t and t.areas.career.me
  if me and me.lat and whereto.can() and (atlas.farFrom(me) or 0) > whereto.LEFT_M then return whereto.to('left', me) end
  return sh.go()
end
-- (somebody who doesn't want to be asked, and has been on this road: on with it)
local function atServer(dt, pl)
  local sh = server()
  if not sh then
    if withT ~= 0 or withDone then tries = 0 end         -- (off the server: who joins again is asked again, however often they came)
    withT, withDone = 0, false
    return
  end
  if withDone or up or whereto.on() or c.trip.active() or sh.wanted() or c.menuOpen() or not roaming() then return end
  local at = c.at()
  if at and at ~= 'play' then return end
  withT = withT + dt
  if withT < 0.5 then return end
  if tries >= M.TRIES then return end
  withT, tries = 0.5 - M.AGAIN_S, tries + 1
  if c.cfg.each == false and c.cfg.chosen and sh.saved() then
    withDone = true                                      -- (whatever was played last alone: on this server it's the road)
    M.goOn(sh)
    return
  end
  c.navigate(M.ROUTE)
end

-- Every frame, whether anything is chosen or not. dt: s.
function M.update(dt, pl)
  if not c then return end
  clock = clock + dt
  whereto.update(dt)
  if shut then
    local at = c.at()
    if not at or at == 'play' then
      local same = stepped ~= nil and shut - stepped < M.SAME_S
      shut = nil
      esc(same)
    elseif clock - shut > 1 then shut = nil end          -- (something else took the screen: it's tried again after that)
  end
  local now = here()
  if now ~= level then level, t, tries, done, later, sure = now, 0, 0, false, false, nil end
  if not now then return end
  atServer(dt, pl)
  if c.trip.active() then                                -- (gone on with, or begun by hand)
    done = true
    if not c.cfg.chosen then c.cfg.chosen = true c.save() end
    return
  end
  if not due() or up or whereto.on() or not pl or c.menuOpen() or not roaming() or c.connected() or tries >= M.TRIES then t = 0 return end
  local at = c.at()
  if at and at ~= 'play' then t = 0 return end         -- (the game's own menu, a mission's words: after it)
  t = t + dt
  if t < (tries == 0 and M.WAIT_S or M.AGAIN_S) then return end
  local saved, could = road()
  if not planet.there(not saved) then t = t - 1 return end     -- (BeamNG.Earth: nobody is asked while the ground, and for a new road the roads, are still being made)
  -- (somebody who was on the road already, with a version that didn't ask)
  if not c.cfg.chosen and c.cfg.road and saved then c.cfg.chosen = true c.save() end
  if c.cfg.chosen and not could then done = true return end    -- (nothing to choose here)
  t, tries = 0, tries + 1
  if c.cfg.chosen and c.cfg.road and whereto.wanted() then whereto.open() else c.navigate(M.ROUTE) end
end

-- Again, from the phone.
function M.ask() withDone, sure, later = false, nil, not c.trip.active() whereto.drop() c.navigate(M.ROUTE) end

-- The page 'where': what's pressed on it; and a road begun anew (the phone's Start over) asks there first: true then.
function M.where(what, arg)
  if what == 'back' or what == 'page' then stepped = clock end
  return whereto.where(what, arg)
end
-- (not of a road with others: the page's places are elsewhere on the planet, and you'd be flown away from your friends before anybody had said yes)
function M.over() return not c.trip.with and whereto.open(true) end

-- Its screen says it's up, or gone.
function M.opened(on)
  if on then closing, shut = false, nil elseif up and not closing then shut = clock end
  up = on == true
end

-- This map's road in a few words, and the last look at it.
local function told(saved)
  local out = brief.road(saved)
  out.pic = c.trip.picture and c.trip.picture() or nil
  return out
end

local function levels()
  local career, out = c.trip.area('career') or {}, {}
  for i, id in ipairs(M.LEVELS) do
    local h = (career.HOW or {})[id] or {}
    out[i] = { id = id, name = h.name or id, text = h.text or '', money = h.money }
  end
  return out
end

-- What it shows: one of whereto.lua's pages; 'sure': the old road goes; 'back': played before, no road on; else the first page (also to make a road that's on easier or harder).
function M.view()
  local sh = server()
  if sh and not c.trip.active() and not whereto.page() then
    local o, saved, people = sh.offer, sh.saved(), {}
    local how = ((c.trip.area('career') or {}).HOW or {})[o.how and o.how.hard or ''] or {}
    for i, f in ipairs(sh.friends.list()) do people[i] = { id = f.id, name = f.name, text = f.text, on = f.on or nil, known = f.pos ~= nil or nil } end
    return { page = 'with', road = o.road and { was = saved ~= nil, how = how.name or 'Fair', left = saved and brief.road(saved) or nil } or nil, people = people, levels = levels() }
  end
  local page = whereto.page()
  if page then return page end
  local on = c.trip.active()
  local saved, could = nil, true
  if not on then saved, could = road() end
  if saved and sure then return { page = 'sure', road = told(saved) } end
  if c.cfg.chosen and not on and could then
    -- (what you did last comes first, and big)
    local fished = not c.cfg.road
    return { page = 'back', each = c.cfg.each ~= false, levels = levels(), road = saved and told(saved) or nil, fish = brief.fishing(c.P and c.P() or {}),
      cards = saved and (fished and { 'fish', 'road', 'new' } or { 'road', 'new', 'fish' }) or fished and { 'fish', 'new' } or { 'new', 'fish' } }
  end
  return { now = M.now(c.cfg), levels = levels(), waits = saved ~= nil or nil, noRoad = not could or nil }
end

-- A new road, as hard as that. (On BeamNG.Earth: where? The old one goes when the new one begins.)
local function fresh(hard)
  sure = nil
  c.set('roadHard', hard)
  done, later = true, false
  if whereto.can() and whereto.open() then c.set('road', true) return true end
  if c.trip.drop then c.trip.drop() end
  c.set('road', true)
  c.close()
  return true
end

-- Chosen. False: that's nothing one can choose.
--   'continue'                on with this map's road
--   'fishing'                 the road waits
--   'easy', 'fair', 'hard'    a new road (with one here it's asked first); a road that's on gets easier or harder
--   'sure', 'back'            the answer to that
function M.choose(what, arg)
  local sh = server()
  if sh and not c.trip.active() then
    withDone, later = true, false
    if what == 'fishing' then c.close() return true end
    if what == 'friend' then return whereto.to('friend', arg) end                -- (whoever comes back, by a friend: only this way)
    if what == 'continue' and sh.saved() then
      M.goOn(sh)
      if not whereto.page() then c.close() end           -- (the planet wouldn't take them there: the page says so)
      return true
    end
    if whereto.with(what ~= 'continue' and what or nil) then return true end      -- (where do you begin?)
    if not sh.go(what ~= 'continue' and what or nil) then return false end
    c.close()
    return true
  end
  if what == 'back' then sure, stepped = nil, clock c.push() return true end
  if what == 'sure' then return sure ~= nil and fresh(sure) end
  local hard = what == 'easy' or what == 'fair' or what == 'hard'
  if hard and not c.trip.active() then
    if c.cfg.chosen and c.trip.saved() then sure = what c.push() return true end
    return fresh(what)
  end
  if what == 'fishing' then
    if not c.cfg.chosen and c.tip then c.tip() end       -- (in your car nothing else says how it begins: the bar with the keys is there on foot only)
    c.set('road', false)
  elseif what == 'continue' then c.set('road', true)
  elseif hard then
    c.set('roadHard', what)
    c.set('road', true)
  else return false end
  done, later, sure = true, false, nil
  c.close()
  return true
end

-- The tick: shown at every start, or not.
function M.each(on) c.set('each', on == true) end

-- Put away without a choice.
function M.later()
  if server() then withDone = true c.close() return end
  later, sure = not c.trip.active(), nil
  whereto.putAway()
  c.close()
end

return M
