-- "Where do you begin?" A new road on BeamNG.Earth asks before it begins (docs/trip/design.md §7): picked on BeamNG.Earth's own map, a place out of our list (begins.lua), or where
-- you stand. The page is the first start's window (first.lua, Start.vue); this module says what's on it and does what's pressed.
--   asks()        first.lua, before a road begins by itself: true, it's asked here (or was put away till the next map)
--   open(over)    the page; over: a road that's on begins anew there (the phone's Start over)
--   where(what)   'map', 'another', 'surprise', 'here'; on the question: 'anyway', 'town', 'page'; 'back'
--   with(hard)    a road on a server (trip/shared.lua): the same page, and on it each friend with where they are ('friend', id) and where the road began ('start'); on other maps than the planet only
--                 these. Nobody is set down by a friend without having pressed that. to(what, id): that at once, without the page (whoever comes back)
-- A picked place is looked at once you're there (petrol, towns, a street): if it's poor you're told before the road begins, and may still have it. A place that doesn't come up: back
-- to where you were. Water isn't said to be missing: BeamNG.Earth's map tells of beaches and piers, not of every lake.
-- The rules are pure (tests/test_whereto.lua).
local planet = require('beamngFishing/trip/planet')
local atlas = require('beamngFishing/trip/atlas')
local begins = require('beamngFishing/trip/begins')
local M = {}

M.PETROL_M = 5000           -- m: petrol this near is near
M.TOWN_M = 9000             -- m: another town this near is one to drive to first
M.ITSELF_M = 1500           -- m: a town this near is the one you're in
M.INSTEAD_M = 80000         -- m: as far a town is offered instead
M.ASK_M, M.RING_M = 3000, 3500   -- m: BeamNG.Earth looks no farther at once; so six more looks round the first, this far off (together some 5 km)
M.ANSWER_S = 14             -- s its answers are waited for, once you're there: after that nothing is said against the place
M.AGAIN_S = 3               -- s till the towns are asked for again (its map of them comes after you)
M.BACK_S = 0.4              -- s the map is closed without a Go: our page again
M.OPENS_S = 6               -- s its map may take to open
M.TAKES_S = 8               -- s after a Go in which the world must have moved, else it was refused
M.COMES_S = 120             -- s till you must have been set down there
M.LEFT_M = 1500             -- m: farther than this from where you left, you're taken back there first
M.TRIES = 5                 -- times the page is tried again if something else took the screen

------------------------------------------------------------------------------------------
-- the rules (pure)

local function km(m) return m < 950 and '< 1 km' or string.format('%d km', math.floor(m / 1000 + 0.5)) end

-- What is known of a place: k = { petrol = m (false: none within PETROL_M; nil: not known), towns = { { name, lat, lon, class, m } ... } (nil: not known), street = false: none to begin on }.
-- Returns { poor, lines = { what's missing ... }, town = { name, km, lat, lon } (the one offered instead), facts = { { what, is } ... } (for a card) }.
function M.judge(k)
  local lines, next_, town, village = {}, nil, nil, nil
  for _, t in ipairs(k.towns or {}) do
    if t.name and t.name ~= '' and (t.class or '') ~= '' and t.m > M.ITSELF_M then
      if not next_ or t.m < next_.m then next_ = t end
      local big = t.class ~= 'village' and t.class ~= 'hamlet'
      if t.m < M.INSTEAD_M then
        if big and (not town or t.m < town.m) then town = t end
        if not big and (not village or t.m < village.m) then village = t end
      end
    end
  end
  if k.street == false then lines[#lines + 1] = 'No street' end
  if k.petrol == false then lines[#lines + 1] = string.format('No gas station within %d km', M.PETROL_M / 1000) end
  if k.towns and not (next_ and next_.m <= M.TOWN_M) then lines[#lines + 1] = string.format('No other town within %d km', M.TOWN_M / 1000) end
  local out = { poor = #lines > 0, lines = lines }
  local to = town or village
  if out.poor and to then out.town = { name = to.name, km = math.floor(to.m / 1000 + 0.5), lat = to.lat, lon = to.lon } end
  out.facts = {}
  if k.petrol ~= nil then out.facts[1] = { what = 'Gas station', is = k.petrol and km(k.petrol) or string.format('> %d km', M.PETROL_M / 1000) } end
  if next_ then out.facts[#out.facts + 1] = { what = 'Next town', is = next_.name .. ', ' .. km(next_.m) } end
  return out
end

-- The next place out of the list: each once before one comes again. s: { left = { i ... }, last } (kept), rand(): [0, 1).
function M.draw(s, n, rand)
  if not s.left or #s.left == 0 then
    s.left = {}
    for i = 1, n do if i ~= s.last or n == 1 then s.left[#s.left + 1] = i end end
  end
  s.last = table.remove(s.left, math.min(#s.left, 1 + math.floor(rand() * #s.left)))
  return s.last
end

-- While its map is up. s: { t (s since what was last seen), seen }, see = { open (that map, flat or round), moved (the world is another place's), loads (or about to be) }. 'go', 'closed', 'never' (it didn't open) or nil.
function M.onMap(s, dt, see)
  if see.moved or see.loads and s.seen and not see.open then return 'go' end
  if see.open then s.seen, s.t = true, 0 return nil end
  s.t = (s.t or 0) + dt
  if s.seen and s.t > M.BACK_S then return 'closed' end
  if not s.seen and s.t > M.OPENS_S then return 'never' end
end

-- The way there. s: { down (you're set down there), moved (the world is that place's), t (s since the Go) }, ready: BeamNG.Earth says it stands. 'lost' or nil.
function M.lost(s, ready)
  if s.down then return nil end
  if s.t > M.COMES_S or not s.moved and ready and s.t > M.TAKES_S then return 'lost' end
end

-- The points petrol is asked for round a place: itself, then the six round it: { { lat, lon } ... }.
function M.ring(lat, lon)
  local out = { { lat, lon } }
  for i = 0, 5 do
    local a = math.rad(i * 60)
    out[#out + 1] = { lat + math.cos(a) * M.RING_M / 111320, lon + math.sin(a) * M.RING_M / (111320 * math.max(0.05, math.cos(math.rad(lat)))) }
  end
  return out
end

-- The nearest of places ({ { lat, lon } ... }) to here ({ lat, lon }): m, the place; or nil.
function M.nearest(here, places)
  local best, which
  for _, p in ipairs(places or {}) do
    local m = p.lat and p.lon and atlas.way(here, p)
    if m and (not best or m < best) then best, which = m, p end
  end
  return best, which
end

------------------------------------------------------------------------------------------
-- the game

local c                     -- first.lua's: cfg, set, menuOpen(), navigate(route), close(), connected(), trip (mode.lua), at(); and show(), push(), up(): is it up?
-- (show(): the page put up, or told what's new; push(): only told, if it's up)
local s = nil               -- what goes on: { page ('where', 'ask'; nil: none), doing ('map', 'going'), over, from, draw, look (what's known of a place), word, ... }
local away, tries = false, 0
local deck = {}             -- the list's order, kept: nothing twice

function M.setup(first) c = first end
function M.forget() s, away, tries, deck = nil, false, 0, {} end

local function api()
  local a = rawget(_G, 'beamngEarth_api')
  return a and a.version and a.version() == 1 and a or nil
end
local function settings() local e = rawget(_G, 'beamngEarth_settings') return type(e) == 'table' and e or nil end

-- Can it be asked at all? (On another map a road begins where that map says.)
function M.can()
  local a = c and planet.here() and api()
  return a and a.has('teleport') and a.has('place') and true or false
end

-- A new road there now, by a choice in the first window?
function M.wanted()
  if not M.can() or c.trip.active() or c.trip.saved() then return false end
  local career = c.trip.area('career')
  return not (career and career.can) or career.can() == true
end

------------------------------------------------------------------------------------------
-- what's round a place

-- The nearest place of some kinds (its categories) within so many m of a point: back(m, the place) once; m false: none there, nil: nobody knows.
function M.find(lat, lon, kinds, within, back)
  local a, from, over = api(), { lat = lat, lon = lon }, false
  local function say(m, p) if not over then over = true back(m, p) end end
  local function found(r)
    local m, p = M.nearest(from, r and r.places)
    if m and m <= within then say(m, p) end
    return over
  end
  local ring = M.ring(lat, lon)
  local sure = true
  -- (those from the ith to the jth, all at once; then on)
  local function round(i, j, on)
    local todo = j - i + 1
    for n = i, j do
      local answered = false
      local function one() answered, todo = true, todo - 1 if todo == 0 and not over then on() end end
      local id = a.places(ring[n][1], ring[n][2], { radius = M.ASK_M, categories = kinds, limit = 40 }, function(r)
        if answered or found(r) or r and r.pending then return end
        sure = sure and r ~= nil and r.complete == true and not r.error
        one()
      end)
      if not id then sure = false one() end
    end
  end
  -- (what it has on its disk first: that's one question)
  local once = false
  local id = a and a.has('places') and a.places(lat, lon, { radius = within, categories = kinds, limit = 40, cachedOnly = true }, function(r)
    if once or found(r) or r and r.pending then return end
    once = true
    if r and r.complete == true and not r.truncated and not r.error then return say(false) end
    round(1, 1, function() round(2, #ring, function() if sure then say(false) else say(nil) end end) end)
  end)
  if not id then say(nil) end
end

-- Looked at: { lat, lon, k (judge's), t0, petrolDone }. Everything is asked at once and comes when it comes.
local function look(lat, lon)
  local l = { lat = lat, lon = lon, k = {}, t0 = os.clockhp() }
  M.find(lat, lon, { 'gas_station' }, M.PETROL_M, function(m)
    l.petrolDone, l.k.petrol = true, m
    if s and s.page and s.look == l then c.push() end
  end)
  return l
end

-- The towns: again and again till its map of them is there.
local function towns(l)
  local a, now = api(), os.clockhp()
  if l.k.towns or l.asking or not (a and a.has('towns')) or l.askedAt and now - l.askedAt < M.AGAIN_S then return end
  l.askedAt, l.asking = now, true
  local ok = a.towns(l.lat, l.lon, { radius = M.INSTEAD_M, limit = 400 }, function(r)
    l.asking = false
    local list, near = {}, false
    for _, t in ipairs(r and r.towns or {}) do
      local m = atlas.way(l, t)
      list[#list + 1] = { name = t.name, lat = t.lat, lon = t.lon, class = t.class, m = m }
      near = near or (t.class or '') ~= '' and m > M.ITSELF_M and m <= M.TOWN_M
    end
    if near or r and r.complete == true and not r.error then
      l.k.towns = list
      if s and s.page and s.look == l then c.push() end
    end
  end)
  if not ok then l.asking = false end
end

local function answered(l) return l.petrolDone and l.k.towns ~= nil or os.clockhp() - l.t0 > M.ANSWER_S end

-- Its name and its land: what BeamNG.Earth's bar says, else the nearest town known, else nil.
local function named(l)
  local a = api()
  local p = a and a.place()
  if type(p) == 'table' and (p.place or p.region or p.country) then
    local land = {}
    for _, k in ipairs({ 'region', 'country' }) do if p[k] and p[k] ~= p.place then land[#land + 1] = p[k] end end
    return p.place or p.street or land[1], table.concat(land, ', ')
  end
  local best
  for _, t in ipairs(l and l.k.towns or {}) do if t.name and t.name ~= '' and (not best or t.m < best.m) then best = t end end
  if best then return best.m < M.ITSELF_M * 2 and best.name or 'Near ' .. best.name, '' end
end

------------------------------------------------------------------------------------------
-- the page

local function here()
  local a = api()
  local p = a and a.pose()
  return p and p.lat and { lat = p.lat, lon = p.lon } or nil
end

local function lookHere()
  local p = here()
  s.look = p and look(p.lat, p.lon) or nil
end

local function another() s.draw = begins[M.draw(deck, #begins, math.random)] end

local function page(which, word)
  s.page, s.doing, s.word = which, nil, word
  c.show()
end

function M.open(over)
  if not M.can() then return false end
  away = false
  s = { over = over == true, from = here() }
  s.from = s.from and { lat = s.from.lat, lon = s.from.lon, name = (named()) } or nil
  another()
  lookHere()
  page('where')
  return true
end

-- Before a road begins by itself (first.lua's asks, every few seconds): true, it's asked; it begins by what's chosen, not by itself.
function M.asks()
  if not M.can() then return false end
  if away or s and s.doing or c.up() then return true end
  local at = c.at()
  if c.menuOpen() or at and at ~= 'play' then return true end
  tries = tries + 1
  if tries > M.TRIES then away = true return true end
  if s then c.show() else M.open() end
  return true
end

-- Put away (the first window's Esc): it comes again with the next map, or from the phone.
function M.putAway() if M.can() and c.cfg.road and not c.trip.active() then s, away = nil, true end end
function M.drop() s = nil end
-- Is it at it: a page of its, its map, or on the way?
function M.on() return s ~= nil end

------------------------------------------------------------------------------------------
-- a road with others

local function friends() return c.trip.shared.friends end
-- Is there anything to choose from? The page, then. False: not here: it begins where such a road begins.
function M.with(hard)
  local earth, list = M.can(), friends().list()
  if not earth and #list == 0 then return false end
  away = false
  s = { with = { hard = hard }, from = earth and here() or nil }
  if earth then another() lookHere() end
  page('where')
  return true
end
-- Without the page: by a friend ('friend', id), or where you left ('left', { lat, lon }). True: on the way, or begun.
function M.to(what, arg)
  s = { with = {}, from = M.can() and here() or nil }
  if M.where(what, arg) then return true end
  s = nil
  return false
end

local function begun(choice)
  local hard = s.with.hard
  s = nil
  c.close()
  return c.trip.shared.go(hard, choice)
end

function M.friendsOf()
  local out = {}
  for i, f in ipairs(friends().list()) do out[i] = { id = f.id, name = f.name, text = f.text, known = f.pos ~= nil or nil } end
  return out
end
-- Where the road began: { text }, or nil: nobody has begun one, or nobody wrote it down.
function M.startOf()
  local o = c.trip.shared.offer or {}
  if not o.road then return nil end
  local at = o.start
  if not at then return not M.can() and {} or nil end
  return { text = friends().words(at.n or at.name, (friends().off(friends().point(at)))) }
end

-- What it shows, or nil: the first page.
function M.page()
  if not s or not s.page then return nil end
  if s.with and s.page == 'where' and not M.can() then
    return { page = 'where', with = true, first = 'start', start = M.startOf(), friends = M.friendsOf() }
  end
  local l = s.look
  local name, land = named(l)
  local j = l and M.judge(l.k)
  if s.page == 'ask' then return { page = 'ask', ask = { name = name or 'This place', land = land, lines = s.verdict.lines, town = s.verdict.town } } end
  local d = s.draw
  return { page = 'where', word = s.word, over = s.over or nil, with = s.with and true or nil, first = s.with and 'here' or nil, start = s.with and M.startOf() or nil, friends = s.with and M.friendsOf() or nil, draw = d and { name = d.name, land = d.land, text = d.text } or nil,
    here = l and name and { name = name, land = land, facts = #j.facts > 0 and j.facts or nil } or nil }
end

------------------------------------------------------------------------------------------
-- there

local function begin()
  if s.with then return begun(s.moved and not s.with.left and { moved = true } or nil) end
  local over, hard = s.over, c.cfg.roadHard
  s = nil
  local career = c.trip.area('career')
  if not (career and career.ui) then return end
  if over and c.trip.active() then return career.ui('over') end
  if c.trip.drop and (not career.can or career.can() == true) then c.trip.drop() end      -- (a road that waited here is given up for this one: it was asked)
  return career.ui('start', hard)
end

local arrived

-- You're on the way to a place, or stand in it (down) and it's looked at: in the dark, till it's known. checked: out of our list, nothing to ask.
local function going(checked, down, back)
  s.page, s.doing, s.word, s.checked, s.down, s.back = nil, 'going', nil, checked, down, back
  s.moved, s.t, s.dark, s.told = down, 0, false, nil
  if not down then s.look = nil end
end

local function ready()
  if not s then return true end
  local a = api()
  if M.lost(s, a and a.ready()) then s.gone = true return true end
  if not s.down then planet.awaited(true, c.trip.boot) return false end
  if s.back then return planet.awaited(false, c.trip.boot) end
  if not s.look then lookHere() end
  if not planet.there(false) then planet.awaited(true, c.trip.boot) return false end
  if not s.told then
    local name = named(s.look)
    if name then s.told = true c.trip.boot('PLACE', name:upper()) end
  end
  if s.checked then return planet.awaited(true, c.trip.boot) end
  if not s.look then return planet.awaited(true, c.trip.boot) end
  towns(s.look)
  -- (nothing there at all: no need to wait for its streets)
  if answered(s.look) and #M.judge(s.look.k).lines > 1 then return true end
  return planet.awaited(true, c.trip.boot) and answered(s.look)
end

local BACK = 'Place not loaded'
arrived = function()
  if not s then return end
  local word = s.back and BACK or nil
  if s.gone then
    s.gone = nil
    if s.moved and not s.back and s.from and atlas.go(s.from) then return going(true, false, true) end
    word = s.moved and BACK or 'Teleport failed'
  end
  if word then lookHere() return page('where', word) end
  if not s.checked and s.look then
    if planet.there(true) then s.look.k.street = planet.street(api().pose()) end
    s.verdict = M.judge(s.look.k)
    if s.verdict.poor then return page('ask') end
  end
  begin()
end

local function go(p, checked)
  local ok, why = atlas.go(p)
  if not ok then return page(s.page or 'where', why or 'World still loading') end
  s.from = s.from or here()
  going(checked, false)
  c.close()
end

-- (some steps beside a point of the planet, not on whoever stands there)
M.BESIDE_M = 40
local function near(p) return { lat = p.lat + M.BESIDE_M / 111320, lon = p.lon, name = p.name } end

function M.where(what, arg)
  if not s then return false end
  if s.with and what == 'friend' then
    local f = friends().one(arg)
    if not f or not f.pos then page('where', 'Place unknown') return true end
    if not M.can() then begun({ by = f.id }) return true end
    local lat, lon = atlas.toGeo(f.pos.x, f.pos.y, f.pos.z)
    go(near({ lat = lat, lon = lon, name = f.name }), true)
    return true
  elseif s.with and what == 'start' then
    local o = (c.trip.shared.offer or {}).start
    if M.can() and o and o.lat then go(near({ lat = o.lat, lon = o.lon, name = o.n or o.name }), true) else begun() end
    return true
  elseif s.with and what == 'left' then
    s.with.left = true                                   -- (there you go on as if you'd never been away)
    go({ lat = arg.lat, lon = arg.lon, name = 'Your road' }, true)
    return true
  end
  if what == 'another' then another() s.word = nil c.show()
  elseif what == 'page' then lookHere() page('where')
  elseif what == 'back' then
    if s.over then s = nil c.close() else s = nil c.show() end
  elseif what == 'map' then
    local e = settings()
    if not (e and e.MAP_ROUTE and e.navigate) then page('where', 'No map in this BeamNG.Earth') return false end
    s.page, s.doing, s.word, s.map, s.moved, s.down = nil, 'map', nil, {}, false, false
    e.navigate(e.MAP_ROUTE)
    if guihooks then guihooks.trigger('toastrMsg', { type = 'info', title = 'Where do you begin?', msg = 'Right-click a place, then Teleport here', config = { timeOut = 9000 } }) end
  elseif what == 'surprise' and s.draw then go(s.draw, true)
  elseif what == 'here' then going(false, true) c.close()
  elseif what == 'anyway' and s.page == 'ask' then c.close() begin()
  elseif what == 'town' and s.verdict and s.verdict.town then go(s.verdict.town, false)
  else return false end
  return true
end

-- The game's news (first.lua).
function M.heard(name, info)
  if name == 'onClientStartMission' or name == 'onClientEndMission' then s, away, tries = nil, false, 0 return end
  if not (s and s.doing) then return end
  if name == 'onBeamNGEarthRebased' and type(info) == 'table' and info.purpose == 'teleport' then s.moved = true
  elseif name == 'onBeamNGEarthTeleported' and s.moved then s.down = true end
end

-- Is its map up, flat or round?
-- (a road with others: the server answers first, and it stays dark till then; not for ever)
local heldT = nil
local function held()
  heldT = heldT or os.clockhp()
  if c.trip.shared.busy() and os.clockhp() - heldT < 12 then return true end
  heldT = nil
  return false
end

local function mapUp()
  local e, m3, at = settings(), rawget(_G, 'beamngEarth_map3d'), c.at()
  return e and e.isMapOpen and e.isMapOpen() or type(m3) == 'table' and m3.isActive and m3.isActive() or at ~= nil and at ~= 'play'
end

-- Every frame. dt: s.
function M.update(dt)
  if not s then return end
  if not M.can() then if not s.with then s = nil end return end
  if s.page and s.look then towns(s.look) end
  if s.doing == 'map' then
    local a = api()
    local e = M.onMap(s.map, dt, { open = mapUp(), moved = s.moved, loads = not a.ready() })
    if e == 'go' then
      local moved = s.moved
      going(false, s.down)
      s.moved = moved
    elseif e then page('where', e == 'never' and 'Map not opened' or nil) end
  elseif s.doing == 'going' then
    s.t = s.t + dt
    if not s.dark then s.dark = c.trip.inDark(arrived, s.with and held or nil, ready, M.COMES_S + planet.ROADS_S + 30) == true end
  end
end

return M
