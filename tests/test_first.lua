-- The start window (first.lua): shown once a map is there and you in it: the first time ever to choose how to play, from then on at every start: on with it, a new road, just fishing.
-- Not over the game's own menu, not on a server, not to somebody whose road is on; put away, it comes again with the next map; nothing of a road begins before it's answered.
require('stubs')
local h = require('helpers')
local first = require('beamngFishing/first')
local T = {}

local w
local function world(cfg, tip)
  w = { cfg = cfg or { road = true, roadHard = 'fair' }, routes = {}, saves = 0, at = 'play', menu = false, server = false, road = nil, on = false, closed = 0 }
  first.forget()
  first.opened(false)
  getCurrentLevelIdentifier = function() return w.level or 'utah' end
  core_gamestate = { state = { state = w.state or 'freeroam' } }
  first.setup({ cfg = w.cfg, tip = tip, save = function() w.saves = w.saves + 1 end, menuOpen = function() return w.menu end, navigate = function(r) w.routes[#w.routes + 1] = r end,
    close = function() w.closed = w.closed + 1 first.opened(false) end, connected = function() return w.server end, at = function() return w.at end,
    set = function(k, v) w.cfg[k] = v if k == 'road' then w.cfg.chosen = true end end,
    trip = { on = function(e, fn) w.ears = w.ears or {} w.ears[e] = fn end, drop = function() w.dropped, w.road = true, nil end, active = function() return w.on end, saved = function() return w.road end, area = function() return { HOW = { easy = { name = 'Easy', text = 'x', money = 120 } }, can = function() return w.can ~= false, w.why end } end } })
end
local function enter(map) w.level = map or w.level or 'utah' first.opened(false) w.routes = {} first.heard('onClientStartMission') end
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
  world({ road = false, roadHard = 'fair', chosen = true }) h.eq(run(20), 0, 'the Lua was loaded anew, no road was on')
end

function T.somethingElseTookTheScreen()
  world()
  h.eq(run(3), 1)
  h.eq(run(first.AGAIN_S + 0.2), 2, 'again')
  h.eq(run(100), first.TRIES, 'and not for ever')
end

function T.whoseRoadIsOnIsNotAsked()
  world() w.on = true
  h.eq(run(10), 0) h.eq(w.cfg.chosen, true) h.eq(w.saves, 1)
  -- the game's Lua loaded anew in the middle of it: it goes on by itself
  world({ road = true, roadHard = 'fair', chosen = true, riding = 'utah' }) w.road = { level = 'utah' }
  h.eq(run(10), 0) h.eq(first.asks(), false)
  -- it was put away before that: not by itself
  world({ road = true, roadHard = 'fair', chosen = true }) w.road = { level = 'utah' }
  h.eq(first.asks(), true) h.eq(run(3), 1)
end

-- Which map a road is on in is kept while it is, and over a reload; not when it's put away, and not into the next map.
function T.whatIsKeptOfARoadThatIsOn()
  world({ road = true, roadHard = 'fair', chosen = true })
  w.ears.started() h.eq(w.cfg.riding, 'utah')
  w.ears.stopped(true, true) h.eq(w.cfg.riding, 'utah', 'the level went') enter() h.eq(w.cfg.riding, nil)
  w.ears.started() w.ears.stopped(true) h.eq(w.cfg.riding, nil, 'put away')
  w.ears.started() first.leaving() w.ears.stopped(true) h.eq(w.cfg.riding, 'utah', 'the mod is loaded anew')
end

local ROAD = { level = 'utah', areas = { career = { leg = 2, last = 'mine1', me = { x = 0, y = 0 }, log = { days = 3, km = 41.26 }, mine = { mine1 = { name = 'Bruckell Moonhawk' } },
  road = { start = { name = 'Goosewater', x = 90, y = 0 }, stops = { { name = 'The bridge', x = 4000, y = 0 }, { name = 'Ranger Station', x = -3000, y = 4000 } } } } } }

function T.atEveryStart()
  world({ road = true, roadHard = 'fair', chosen = true }) w.road = ROAD
  enter() h.eq(first.asks(), true, 'nothing begins before') h.eq(run(3), 1) first.opened(true)
  local v = first.view()
  h.eq(v.page, 'back') h.eq(v.each, true) h.eq(table.concat(v.cards, ' '), 'road new fish')
  h.eq(v.road.title, 'Your road, near Goosewater') h.eq(v.road.facts[1].is, '3') h.eq(v.road.facts[2].is, '41.3 km') h.eq(v.road.facts[3].is, 'Bruckell Moonhawk') h.eq(v.road.facts[4].is, 'Ranger Station, 5.0 km')
  h.eq(first.choose('continue'), true) h.eq(w.cfg.road, true) h.eq(w.closed, 1) h.eq(first.asks(), false) h.eq(run(60), 1, 'answered')
  first.opened(true) h.eq(first.asks(), false, 'its screen goes a moment later: the road does not wait for it')
  first.opened(false)
  -- the next map: again, and here is no road yet
  w.road = nil enter('italy') h.eq(first.asks(), true) h.eq(run(3), 1) h.eq(table.concat(first.view().cards, ' '), 'new fish')
  first.choose('fishing') h.eq(w.cfg.road, false) h.eq(run(60), 1)
  -- they fished last: that first; the road waits
  w.road = ROAD enter('utah') h.eq(run(3), 1) h.eq(table.concat(first.view().cards, ' '), 'fish road new')
  w.road = nil h.eq(table.concat(first.view().cards, ' '), 'fish new')
  -- a map without roads: nothing to choose
  w.can, w.why = false, 'This map has no road to go' enter('smallgrid') h.eq(run(60), 0)
end

function T.theTick()
  world({ road = true, roadHard = 'fair', chosen = true }) w.road = ROAD
  first.each(false) h.eq(w.cfg.each, false) enter() h.eq(run(60), 0) h.eq(first.asks(), false, 'it goes on by itself')
  first.each(true) enter() h.eq(run(3), 1)
end

function T.aNewRoadAsksForTheOldOne()
  world({ road = true, roadHard = 'fair', chosen = true }) w.road = ROAD
  enter() run(3) first.opened(true)
  first.choose('hard') h.eq(first.view().page, 'sure') h.eq(first.view().road.title, 'Your road, near Goosewater') h.eq(w.dropped, nil) h.eq(w.cfg.roadHard, 'fair')
  first.choose('back') h.eq(first.view().page, 'back') h.eq(first.choose('sure'), false)
  first.choose('hard') first.choose('sure') h.eq(w.dropped, true) h.eq(w.cfg.roadHard, 'hard') h.eq(w.cfg.road, true) h.eq(w.closed, 1) h.eq(first.asks(), false)
  -- a road that's on only gets harder, and the first page is for that
  world({ road = true, roadHard = 'fair', chosen = true }) w.road, w.on = ROAD, true
  h.eq(first.view().page, nil) first.choose('hard') h.eq(w.dropped, nil) h.eq(w.cfg.roadHard, 'hard')
end

function T.putAwayItComesWithTheNextMap()
  world() run(3) first.opened(true)
  first.later()
  h.eq(w.closed, 1) h.eq(w.cfg.chosen, nil) h.eq(run(60), 1)
  w.level = 'italy'
  h.eq(run(3), 2)
  -- somebody who has played: nothing begins either, till the phone opens it
  world({ road = true, roadHard = 'fair', chosen = true }) w.road = ROAD
  enter() run(3) first.opened(true) first.later() h.eq(run(60), 1) h.eq(first.asks(), true)
  first.ask() first.choose('continue') h.eq(first.asks(), false)
end

-- The game closes a screen by Esc itself, whatever is on it: with an unseen window our own page never heard the key, and the window came back four times.
function T.escClosesItForGood()
  world() run(3) first.opened(true) first.opened(false)
  h.eq(run(60), 1, 'put away: not tried again') h.eq(first.asks(), true)
  world({ road = true, roadHard = 'fair', chosen = true }) w.road = ROAD
  enter() run(3) first.opened(true) first.choose('hard')
  first.opened(false) h.eq(run(0.2), 2, 'a page back') first.opened(true) h.eq(first.view().page, 'back')
  -- both heard it: one page all the same
  first.choose('hard') first.choose('back') first.opened(false) h.eq(run(0.2), 3) first.opened(true) h.eq(first.view().page, 'back')
  run(2) first.opened(false) h.eq(run(60), 3) h.eq(first.asks(), true)
  -- another screen took it: after that one, again
  world() run(3) first.opened(true) w.at = 'menu.mainmenu' first.opened(false) run(5) w.at = 'play' h.eq(run(5), 2)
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
  w.can, w.why = false, 'This map has no road network'
  h.eq(first.view().noRoad, true)
  w.why, w.road = 'Please wait', {}
  h.eq(first.view().noRoad, nil) h.eq(first.view().waits, true, 'the first page, and there is a road: a version that did not ask')
end

-- In your own car nothing on the screen says how fishing begins: a tip does, the first time only.
function T.howFishingBeginsIsSaidOnce()
  local n = 0
  world({}, function() n = n + 1 end)
  run(3) first.choose('fishing') h.eq(n, 1)
  enter() run(3) first.choose('fishing') h.eq(n, 1, 'known by now')
  world({}, function() n = n + 1 end)
  run(3) first.choose('fair') h.eq(n, 1, 'the road has words of its own')
end

return T
