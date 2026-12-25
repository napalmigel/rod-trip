-- "Where do you begin?" on BeamNG.Earth (trip/whereto.lua): what's said of a place, the list drawn from, its map opened and closed again, the way there, and the page's own way round.
require('stubs')
local h = require('helpers')
local whereto = require('beamngFishing/trip/whereto')
local begins = require('beamngFishing/trip/begins')
local planet = require('beamngFishing/trip/planet')
local first = require('beamngFishing/first')
local T = {}

local function ok(v, what) h.eq(v and true or false, true, what) end

local function town(name, class, km) return { name = name, class = class, m = km * 1000, lat = 1, lon = 2 } end

function T.whatIsSaidOfAPlace()
  local good = whereto.judge({ petrol = 2200, towns = { town('Here', 'town', 0.3), town('Far', 'town', 30), town('Near', 'village', 6) } })
  h.eq(good.poor, false) h.eq(good.town, nil) h.eq(good.facts[1].is, '2 km') h.eq(good.facts[2].is, 'Near, 6 km')
  local bare = whereto.judge({ petrol = false, towns = { town('Here', 'hamlet', 0.3), town('Hut', 'hamlet', 14), town('Venetie', 'town', 32), town('Big', 'city', 60), town('', 'town', 3), town('Quarter', '', 2) } })
  h.eq(bare.poor, true) h.eq(#bare.lines, 2) h.eq(bare.lines[1], 'No gas station within 5 km') h.eq(bare.lines[2], 'No other town within 9 km')
  h.eq(bare.town.name, 'Venetie', 'a town before a hamlet') h.eq(bare.town.km, 32)
  local dry = whereto.judge({ petrol = false, towns = { town('Next', 'town', 7) } })
  h.eq(#dry.lines, 1, 'a town that near: only what is missing is said') h.eq(dry.town.name, 'Next')
  h.eq(whereto.judge({ petrol = false, towns = { town('Hut', 'hamlet', 14) } }).town.name, 'Hut', 'better than none')
  h.eq(whereto.judge({ petrol = false, towns = {} }).town, nil)
end

function T.whatNobodyKnowsIsNotHeldAgainstIt()
  local j = whereto.judge({})
  h.eq(j.poor, false) h.eq(#j.lines, 0) h.eq(#j.facts, 0)
  h.eq(whereto.judge({ street = false }).lines[1], 'No street')
end

function T.eachPlaceOnceBeforeOneComesAgain()
  local s, seen, n = {}, {}, 5
  for _ = 1, n do local i = whereto.draw(s, n, math.random) h.eq(seen[i], nil) seen[i] = true end
  local last = s.last
  for _ = 1, 40 do
    local i = whereto.draw(s, n, math.random)
    ok(i ~= last and i >= 1 and i <= n, 'never the same twice running') last = i
  end
  h.eq(whereto.draw({}, 1, function() return 0.999 end), 1)
end

function T.theList()
  local names = {}
  ok(#begins >= 40, 'enough of them')
  for _, p in ipairs(begins) do
    h.eq(names[p.name], nil, p.name) names[p.name] = true
    ok(math.abs(p.lat) < 72 and math.abs(p.lon) <= 180 and p.land ~= '' and #p.text > 8 and #p.text < 32, p.name)
  end
end

function T.itsMapOpenedAndClosed()
  local s = {}
  h.eq(whereto.onMap(s, 1, {}), nil, 'it opens') h.eq(whereto.onMap(s, 1, { open = true }), nil) h.eq(whereto.onMap(s, 100, { open = true, loads = true }), nil)
  h.eq(whereto.onMap(s, 0.2, {}), nil, 'from the flat one to the round one') h.eq(whereto.onMap(s, 0.1, { open = true }), nil)
  h.eq(whereto.onMap(s, 0.3, {}), nil) h.eq(whereto.onMap(s, 0.3, {}), 'closed')
  h.eq(whereto.onMap({ seen = true }, 0.1, { loads = true }), 'go') h.eq(whereto.onMap({}, 0.1, { moved = true, open = true }), 'go')
  s = {} h.eq(whereto.onMap(s, 5, { loads = true }), nil) h.eq(whereto.onMap(s, 5, {}), 'never')
end

function T.thePlaceThatDoesNotComeUp()
  h.eq(whereto.lost({ t = 5 }, true), nil) h.eq(whereto.lost({ t = 9 }, true), 'lost', 'it never went') h.eq(whereto.lost({ t = 9 }, false), nil, 'it is about to')
  h.eq(whereto.lost({ t = 60, moved = true }, true), nil) h.eq(whereto.lost({ t = 121, moved = true }, false), 'lost') h.eq(whereto.lost({ t = 500, moved = true, down = true }, false), nil)
end

------------------------------------------------------------------------------------------
-- the page, with a planet that answers as told

local w
local function world(o)
  w = { cfg = { road = false, roadHard = 'fair' }, at = 'play', routes = {}, went = {}, ui = {}, dark = nil, ready = true, petrol = 1000, lat = 10, lon = 10, on = false, map = false,
    towns = { { name = 'Next', class = 'town', lat = 10.05, lon = 10 } } }
  for k, v in pairs(o or {}) do w[k] = v end
  getCurrentLevelIdentifier = function() return 'beamng_earth' end
  core_gamestate = { state = { state = 'freeroam' } }
  local clock = 0
  os.clockhp = function() return clock end
  w.pass = function(s) for _ = 1, math.floor(s * 10 + 0.5) do clock = clock + 0.1 first.update(0.1, {}) if w.dark and not w.dark.done and (w.dark.ready == nil or w.dark.ready()) then
    local d = w.dark d.done = true w.dark = nil d.go() end end end
  map = { getMap = function() return { nodes = w.nodes or { a = { pos = vec3(0, 0, 0), links = { b = {} } }, b = { pos = vec3(60, 0, 0), links = {} } } } end }
  beamngEarth_api = { version = function() return 1 end, has = function() return true end, ready = function() return w.ready end, collisionReady = function() return true end,
    pose = function() return { lat = w.lat, lon = w.lon, x = 5, y = 5, z = 0 } end, place = function() return { place = w.name or 'Here', region = 'Land' } end,
    places = function(lat, lon, _, back) back({ places = w.petrol and { { lat = lat + w.petrol / 111320, lon = lon } } or {}, complete = true }) return 1 end,
    towns = function(_, _, _, back) back({ towns = w.towns, complete = true }) return 1 end,
    teleport = function(lat, lon, name) if w.refuses then return false, 'Loading the ground' end w.went[#w.went + 1] = { lat, lon, name } return true end }
  beamngEarth_settings = { MAP_ROUTE = 'theirMap', isMapOpen = function() return w.map end, navigate = function(r) w.routes[#w.routes + 1] = r w.map = true first.opened(false) end }
  first.forget() first.opened(false)
  first.setup({ cfg = w.cfg, save = function() end, menuOpen = function() return false end, connected = function() return w.server ~= nil end, at = function() return w.at end,
    navigate = function(r) w.routes[#w.routes + 1] = r w.at = r first.opened(true) end, close = function() w.at = 'play' first.opened(false) end,
    set = function(k, v) w.cfg[k] = v if k == 'road' then w.cfg.chosen = true end end,
    trip = { with = w.with, shared = w.server, drop = function() w.dropped, w.road = (w.dropped or 0) + 1, nil end, active = function() return w.on end, saved = function() return w.road end, boot = function() end, inDark = function(go, hold, ready) w.dark = { go = go, hold = hold, ready = ready } return true end,
      area = function() return { can = function() return true end, ui = function(what, arg) w.ui[#w.ui + 1] = what .. ':' .. tostring(arg) w.on = true return true end } end } })
  planet.heard('onClientStartMission') planet.heard('onNavgraphReloaded')
  first.ask()
end
local function page() local p = whereto.page() return p and p.page end
local function heard(name, info) planet.heard(name, info) first.heard(name, info) end
local function there(lat) w.lat = lat w.ready = true heard('onBeamNGEarthTeleported', {}) heard('onNavgraphReloaded') end

local clockhp, api0, set0 = os.clockhp, nil, nil
local function done() os.clockhp, beamngEarth_api, beamngEarth_settings = clockhp, api0, set0 getCurrentLevelIdentifier = function() return 'utah' end first.forget() end

function T.righthere()
  world() first.choose('hard')
  local v = first.view()
  h.eq(v.page, 'where') h.eq(v.here.name, 'Here') h.eq(v.here.land, 'Land') ok(v.draw.name) h.eq(#w.ui, 0, 'nothing has begun')
  h.eq(first.where('here'), true) w.pass(1)
  h.eq(w.ui[1], 'start:hard') h.eq(#w.ui, 1) h.eq(page(), nil) h.eq(#w.went, 0)
  done()
end

function T.aSurprise()
  world() first.choose('easy')
  local a = first.view().draw.name
  first.where('another')
  local b = first.view().draw.name
  ok(a ~= b, 'another one')
  w.petrol = false                                     -- (one out of the list is not asked about again)
  first.where('surprise') h.eq(w.went[1][3], b) h.eq(w.at, 'play')
  w.ready = false w.pass(3) heard('onBeamNGEarthRebased', { purpose = 'teleport' }) w.pass(30) h.eq(#w.ui, 0, 'on the way')
  there(20) w.pass(1) h.eq(w.ui[1], 'start:easy')
  done()
end

function T.pickedOnTheMap()
  world() first.choose('fair') first.where('map')
  h.eq(w.routes[#w.routes], 'theirMap') w.at = 'theirMap' w.pass(20) h.eq(page(), nil)
  w.map, w.at = false, 'play' w.pass(1)                -- (closed without a Go: nothing lost)
  h.eq(page(), 'where') h.eq(w.routes[#w.routes], first.ROUTE)
  first.where('map') w.at = 'theirMap' w.pass(5)
  w.map, w.at, w.ready = false, 'play', false w.pass(2) heard('onBeamNGEarthRebased', { purpose = 'teleport' }) w.pass(20)
  h.eq(page(), nil) h.eq(#w.ui, 0)
  w.towns[1].lat = 30.05
  there(30) w.pass(1) h.eq(w.ui[1], 'start:fair')
  done()
end

function T.inTheMiddleOfNowhereYouAreAsked()
  world() first.choose('fair') first.where('map') w.at = 'theirMap' w.pass(1)
  w.petrol, w.towns = false, { { name = 'Inn', class = 'village', lat = 30.3, lon = 10 } }
  w.map, w.at, w.ready = false, 'play', false heard('onBeamNGEarthRebased', { purpose = 'teleport' }) w.pass(10) there(30) w.pass(2)
  local v = first.view()
  h.eq(v.page, 'ask') h.eq(#v.ask.lines, 2) h.eq(v.ask.town.name, 'Inn') h.eq(#w.ui, 0)
  first.where('page') h.eq(page(), 'where', 'another place')
  first.where('here') w.pass(1) h.eq(page(), 'ask', 'here is as poor')
  first.where('anyway') h.eq(w.ui[1], 'start:fair')
  done()
  -- the town instead: looked at as well, once you're there
  world({ petrol = false, towns = { { name = 'Inn', class = 'village', lat = 10.3, lon = 10 } } }) first.choose('fair') first.where('here') w.pass(1)
  h.eq(first.where('town'), true) h.eq(w.went[1][3], 'Inn')
  done()
end

function T.itDoesNotComeUp()
  world() first.choose('fair') first.where('surprise')
  w.ready = false w.pass(1) heard('onBeamNGEarthRebased', { purpose = 'teleport' }) w.pass(whereto.COMES_S + 1)
  h.eq(#w.went, 2) h.eq(w.went[2][1], 10, 'back to where you were')
  heard('onBeamNGEarthRebased', { purpose = 'teleport' }) there(10) w.pass(1)
  h.eq(page(), 'where') h.eq(first.view().word, 'Place not loaded') h.eq(#w.ui, 0)
  -- nor does the way back, or it isn't known: the page all the same, no road
  first.where('surprise') w.ready = false w.pass(1) heard('onBeamNGEarthRebased', { purpose = 'teleport' }) w.pass(whereto.COMES_S + 1)
  heard('onBeamNGEarthRebased', { purpose = 'teleport' }) w.pass(whereto.COMES_S + 1)
  h.eq(page(), 'where') h.eq(first.view().word, 'Place not loaded') h.eq(#w.ui, 0) w.ready = true
  -- it's refused at once
  w.refuses = true first.where('surprise') h.eq(first.view().word, 'Loading the ground') h.eq(page(), 'where')
  done()
end

function T.backAndPutAway()
  world() first.choose('fair') first.where('back')
  h.eq(page(), nil) h.eq(first.view().page, 'back') h.eq(#first.view().levels, 3)
  first.later() h.eq(whereto.asks(), true, 'put away: nothing begins by itself') h.eq(w.at, 'play') h.eq(page(), nil)
  heard('onClientStartMission') heard('onNavgraphReloaded') h.eq(first.asks(), true) w.pass(4) h.eq(page(), 'where', 'with the next map it is asked again')
  done()
end

-- (chosen long ago, on another map)
function T.whoChoseLongAgoIsAskedOnlyWhere()
  world({ cfg = { road = true, roadHard = 'hard', chosen = true } }) first.opened(false) first.forget() w.at, w.routes = 'play', {}
  w.pass(5) h.eq(w.routes[1], first.ROUTE) h.eq(#w.routes, 1) h.eq(page(), 'where')
  first.where('here') w.pass(1) h.eq(w.ui[1], 'start:hard')
  -- with the tick, too: there's no road yet to go on with
  world({ cfg = { road = true, roadHard = 'hard', chosen = true, each = false } }) first.opened(false) first.forget() w.at, w.routes = 'play', {}
  w.pass(30) h.eq(#w.routes, 0, 'not by the start window') h.eq(first.asks(), true) h.eq(page(), 'where')
  done()
end

-- A road that waits on the planet is given up only when the new one begins.
function T.aNewRoadWithAnOldOneThere()
  world({ cfg = { road = true, roadHard = 'fair', chosen = true }, road = { areas = {} } })
  first.choose('hard') h.eq(first.view().page, 'sure') first.choose('sure')
  h.eq(page(), 'where') h.eq(w.dropped, nil)
  first.where('back') h.eq(first.view().page, 'back') h.eq(first.view().cards[1], 'road', 'it is still there')
  first.choose('hard') first.choose('sure') first.where('here') w.pass(1)
  h.eq(w.dropped, 1) h.eq(w.ui[1], 'start:hard')
  done()
end

function T.elsewhereNothingIsAsked()
  world() getCurrentLevelIdentifier = function() return 'utah' end
  h.eq(whereto.asks(), false) h.eq(whereto.open(), false) h.eq(first.choose('hard'), true) h.eq(page(), nil) h.eq(w.at, 'play')
  done()
end

function T.startedOver()
  -- (on a road with others nobody is asked where: 'surprise me' flew one off to another continent, away from the friend)
  world({ on = true, with = 'abc' }) h.eq(first.over(), false, 'with others') h.eq(page(), nil)
  world({ on = true }) h.eq(first.over(), true) h.eq(page(), 'where')
  first.where('back') h.eq(w.at, 'play') h.eq(#w.ui, 0)
  first.over() first.where('here') w.pass(1) h.eq(w.ui[1], 'over:nil')
  done()
end

-- A road on a server: where you begin is asked, right here first; a friend is one choice among others, and nobody is flown to one without it. Whoever comes back is taken to where they left.
local function server(o)
  local FRIEND = { id = '3', name = 'Ann', text = 'Dingle, Ireland · 900 km', pos = vec3(900000, 0, 0) }
  local sv = { offer = { road = true, was = o.left ~= nil, start = { lat = 40, lon = 9, n = 'Sassari, Italy' } }, gone = {}, friends = { list = function() return o.nobody and {} or { FRIEND } end, one = function(id) return id == '3' and FRIEND or nil end,
    words = function(n, m) return n .. (m and ' ' .. m or '') end, off = function() return 7 end, point = function(p) return p end } }
  sv.rules, sv.busy, sv.wanted = function() return true end, function() return false end, function() return #sv.gone > 0 end
  sv.saved = function() return o.left and { areas = { career = { me = o.left, mine = {}, log = {} } } } or nil end
  sv.go = function(hard, choice) sv.gone[#sv.gone + 1] = { hard = hard, choice = choice } w.on = true return true end
  world({ server = sv })
  beamngEarth_api.toGeo = function() return 52.1, -10.2, 0 end
  return sv
end
function T.aRoadWithOthers()
  local sv = server({})
  h.eq(first.view().page, 'with') h.eq(first.view().people[1].text, 'Dingle, Ireland · 900 km')
  first.choose('continue')
  local p = first.view()
  h.eq(p.page, 'where') h.eq(p.first, 'here', 'right here stands first') h.eq(p.friends[1].name, 'Ann') h.eq(p.start.text, 'Sassari, Italy 7')
  w.pass(5) h.eq(#w.went, 0, 'nobody goes anywhere by themselves') h.eq(#sv.gone, 0)
  first.where('back') h.eq(first.view().page, 'with')
  first.later() w.pass(20) h.eq(#sv.gone, 0, 'Esc: nothing begins') h.eq(#w.went, 0)
  -- right here
  first.ask() first.choose('continue') first.where('here') w.pass(3)
  h.eq(#w.went, 0) h.eq(#sv.gone, 1)
  -- by the friend, because it was pressed: some steps beside them
  sv = server({}) first.choose('hard') h.eq(first.view().page, 'where') first.where('friend', '3')
  h.eq(#w.went, 1) h.near(w.went[1][1], 52.1, 0.001) assert(w.went[1][1] ~= 52.1) h.eq(w.went[1][3], 'Ann')
  -- where the road began
  sv = server({}) first.choose('continue') first.where('start') h.near(w.went[1][1], 40, 0.001)
  -- nobody else there: the page all the same, for the planet is big
  sv = server({ nobody = true }) first.choose('fair') h.eq(first.view().page, 'where') h.eq(first.view().friends[1], nil)
  done()
end
-- Who joins again and again in the same map is asked each time.
function T.askedAtEveryJoin()
  local sv = server({})
  first.opened(false) w.at = 'play'
  for n = 1, 9 do
    w.server = nil w.at = 'play' first.opened(false) w.pass(1)
    w.server, w.routes, w.on = sv, {}, false w.pass(2)
    h.eq(#w.routes, 1, 'join ' .. n)
    first.choose('fishing')
  end
  done()
end
function T.whoeverComesBack()
  -- (near where they left: on with it, and nobody asks)
  local sv = server({ left = { lat = 10.001, lon = 10 } })
  h.eq(first.view().road.was, true)
  first.choose('continue') h.eq(#w.went, 0) h.eq(#sv.gone, 1) h.eq(sv.gone[1].choice, nil)
  -- (the planet has put them somewhere else: back to where they left, not to the friend)
  sv = server({ left = { lat = 48.9, lon = 10.4 } })
  first.choose('continue') h.eq(#w.went, 1) h.near(w.went[1][1], 48.9, 1e-9) h.eq(#sv.gone, 0, 'once they are there')
  -- by the friend only if they say so
  sv = server({ left = { lat = 48.9, lon = 10.4 } })
  first.choose('friend', '3') h.eq(w.went[1][3], 'Ann')
  -- "Continue without asking": where they left too
  sv = server({ left = { lat = 48.9, lon = 10.4 } })
  first.opened(false) first.forget() w.at, w.routes, w.cfg.each, w.cfg.chosen, w.cfg.road = 'play', {}, false, true, false      -- (alone they were just fishing)
  w.pass(4) h.eq(#w.routes, 0, 'not asked') h.near(w.went[1][1], 48.9, 1e-9)
  done()
end

return T
