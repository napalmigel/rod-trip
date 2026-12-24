-- The first start's window (first.lua): shown once a map is there and you in it, until something is chosen; not over the game's own menu, not on a server, not to somebody whose road
-- has begun; put away, it comes again with the next map; what's chosen is kept, and nothing of the road begins before.
require('stubs')
local h = require('helpers')
local first = require('beamngFishing/first')
local T = {}

local w
local function world(cfg)
  w = { cfg = cfg or { road = true, roadHard = 'fair' }, routes = {}, saves = 0, at = 'play', menu = false, server = false, road = nil, on = false, closed = 0 }
  first.forget()
  first.opened(false)
  getCurrentLevelIdentifier = function() return w.level or 'utah' end
  core_gamestate = { state = { state = w.state or 'freeroam' } }
  first.setup({ cfg = w.cfg, save = function() w.saves = w.saves + 1 end, menuOpen = function() return w.menu end, navigate = function(r) w.routes[#w.routes + 1] = r end,
    close = function() w.closed = w.closed + 1 first.opened(false) end, connected = function() return w.server end, at = function() return w.at end,
    set = function(k, v) w.cfg[k] = v if k == 'road' then w.cfg.chosen = true end end,
    trip = { active = function() return w.on end, saved = function() return w.road end, area = function() return { HOW = { easy = { name = 'Easy', text = 'x', money = 120 } }, can = function() return w.can ~= false, w.why end } end } })
end
local function run(s, pl) for _ = 1, math.floor(s / 0.1 + 0.5) do first.update(0.1, pl == nil and {} or pl or nil) end return #w.routes end

function T.shownOnceYouAreThere()
  world()
  h.eq(run(5, false), 0, 'nobody there yet')
  h.eq(run(2), 0) h.eq(run(1), 1) h.eq(w.routes[1], first.ROUTE)
  first.opened(true)
  h.eq(run(60), 1, 'it is up')
end

function T.notNow()
  world() w.at = 'menu.mainmenu' h.eq(run(20), 0, 'the menu of the game') w.at = 'play' h.eq(run(3), 1, 'after it')
  world() w.server = true h.eq(run(20), 0, 'on a server')
  world() w.menu = true h.eq(run(20), 0, 'the backpack is open')
  world() core_gamestate.state.state = 'mission' h.eq(run(20), 0, 'in a mission')
  world({ road = false, roadHard = 'fair', chosen = true }) h.eq(run(20), 0, 'chosen long ago')
end

function T.somethingElseTookTheScreen()
  world()
  h.eq(run(3), 1)
  h.eq(run(first.AGAIN_S + 0.2), 2, 'again')
  h.eq(run(100), first.TRIES, 'and not for ever')
end

function T.whoIsOnTheRoadIsNotAsked()
  world() w.road = { level = 'utah' }
  h.eq(run(10), 0) h.eq(w.cfg.chosen, true) h.eq(w.saves, 1)
  world({ road = false, roadHard = 'fair' }) w.road = { level = 'utah' }
  h.eq(run(3), 1, 'who has it off is')
end

function T.putAwayItComesWithTheNextMap()
  world() run(3) first.opened(true)
  first.later()
  h.eq(w.closed, 1) h.eq(w.cfg.chosen, nil) h.eq(run(60), 1)
  w.level = 'italy'
  h.eq(run(3), 2)
end

function T.whatIsChosen()
  world() h.eq(first.now(w.cfg), nil, 'nothing yet')
  h.eq(first.choose('hard'), true) h.eq(w.cfg.road, true) h.eq(w.cfg.roadHard, 'hard') h.eq(first.now(w.cfg), 'hard') h.eq(w.closed, 1)
  h.eq(first.choose('fishing'), true) h.eq(w.cfg.road, false) h.eq(w.cfg.roadHard, 'hard', 'kept for later') h.eq(first.now(w.cfg), 'fishing')
  h.eq(first.choose('banana'), false) h.eq(first.now(w.cfg), 'fishing')
end

function T.whatItShows()
  world()
  local v = first.view()
  h.eq(v.now, nil) h.eq(#v.levels, 3) h.eq(v.levels[1].money, 120) h.eq(v.noRoad, nil) h.eq(v.waits, nil)
  w.can, w.why = false, 'This map has no road to go'
  h.eq(first.view().noRoad, true)
  w.why, w.road = 'A moment', {}
  h.eq(first.view().noRoad, nil) h.eq(first.view().waits, true)
end

return T
