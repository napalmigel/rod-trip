-- The world of a trip (docs/trip/design.md §6): wrecks by the road, in yards and barns, and what people left lying about. Where: spots.lua; what: wrecks.lua and finds.lua,
-- by the trip's seed. Here: the plan (pure: M.plan, tests/test_trip_world.lua) and bringing it into the game and out of it again behind your back.
-- A wreck costs half a second to make, but nothing to show: so it's made early, unseen (its mesh clear as air) and far off, best while you stand still; its dents and flat tyres
-- are put on and it settles; then it is put away (setActive(0): no physics, no drawing). When you come near and look elsewhere it is simply switched on.
-- A find is a thing as any of the mod's (items.lua), nobody's until you take it (profile.finds); taken, it's gone from here for good.
-- State (saved with the trip): { known = { [site] = true }, wrecks = { [id] = record }, finds = { [id] = { x, y, z, dx, dy, thing } }, seen = { [id] = s played }, taken = n,
--   fields = { [id] = field.lua's }, heard = { [wreck id] = the unit a note told of } }.
local spots = require('beamngFishing/trip/spots')
local country = require('beamngFishing/trip/planet')
local wrecks = require('beamngFishing/trip/wrecks')
local finds = require('beamngFishing/trip/finds')
local earth = require('beamngFishing/trip/spots_earth')
local field = require('beamngFishing/trip/field')
local crows = require('beamngFishing/trip/crows')
local scraps = require('beamngFishing/trip/scraps')
local provide = require('beamngFishing/trip/provide')
local units = require('beamngFishing/trip/units')
local versions = require('beamngFishing/trip/versions')
local stranded = require('beamngFishing/trip/stranded')
local profile = require('beamngFishing/profile')
local market = require('beamngFishing/market')
local tripgear = require('beamngFishing/tripgear')

local M = { stranded = stranded }

-- how much there is
M.VERGE_N = 6             -- a cell with so many places on its verges (some 1.2 km of road) has a wreck for sure: about one in 1 to 1.5 km of a drive
M.MAIN = 0.3              -- how much likelier a proper road's verge is to have it than a track's
M.CHANCE = { lot = 0.45, water = 0.30, station = 0.45, yard = 0.95, barn = 0.60, camp = 0.25 }   -- a site has a wreck
M.SECOND = { yard = 0.6, barn = 0.2 }       -- ... and one more
M.APART = 260             -- m between two wrecks of different sites
M.APART_SITE = 7          -- m between two of one
M.THINGS_APART = 1.3      -- m between two finds
M.FIRST_M = 650           -- m: there is a wreck at most this far from where the trip began
M.OTHERS_N = 4            -- so many other cars than our list's (mods', stock ones it leaves out) are among a road's wrecks (wrecks.OTHERS says how often), ...
M.OTHERS_LOOK = 8         -- ... out of so many looked at, at most
M.STUDY_S = 0.6           -- s between two looks into the game's files for what's special on a car, while you stand (in the dark: all the time)
M.RARE_IN = 16            -- on a level one wreck in so many is a rare one (wrecks.lua) at least, if there's anywhere to hide it: how good a place is for that
M.HIDDEN = { barn = 6, ['end'] = 3, yard = 1, roadside = 1 }
M.TRIANGLE_M = 17         -- m behind a broken down car its triangle stands
M.CROWD = { { 100, 5 }, { 250, 16 } }   -- on BeamNG.Earth, where a town is full of sheds: within so many m of a thing at most so many (those that lie by a wreck count, but stay)
M.FAR_OFF_M = 6000        -- m: there, what nobody has seen yet and is so far behind you is forgotten (planned again, much the same, if you come back): the planet has no end, a save has ...
M.SEEN_MOST = 40          -- ... and of the wrecks you saw and left alone the last so many are remembered
M.TIDY_S = 30
-- in and out of the world
M.MAKE_M = 1100           -- m: a wreck this near is made ready (unseen)
M.MUST_M = 330            -- m: ... though there are enough in reserve
M.MODELS_LEAST = 4        -- a loose part is off one of the cars that stand about, if there are so many models of them: the first thing of a model nobody has met yet costs half a second in one frame
M.SHOW_M = 250            -- m: it's there
M.FAR_M = 215             -- m: from this far it may appear though you look that way (a car is a degree wide)
M.HIDE_M = 320            -- m: it's put away
M.EARTH_M = { 235, 245 }  -- m: ... and these two on BeamNG.Earth, whose ground is solid for 250 m round you
M.DROP_M = 1500           -- m: forgotten (made anew if you come back)
M.NEVER_M = 30            -- m: nothing appears nearer
M.OUT = 3                 -- wrecks in the world at once
-- ... with those made and put away: they take no time of a frame, but 175 MB of memory each (measured): so many by the GB that are free
M.READY = { { 10, 12 }, { 7, 9 }, { 4.5, 6 }, { 0, 4 } }
M.WRECK_GB = 0.175
M.KEEP_GB = 2             -- GB: with less free none is made
M.SETTLE_S = 3.2          -- s a new one gets to come to rest
M.DARK = 9                -- wrecks made in the dark at the beginning, one after another (a hitch of most of a second each that nobody sees): one of each body (wrecks.BODY) ...
M.BODIES = { open = 7, barn = 1 }    -- ... of which a map has so many, for what stands in the open and in barns: the others are the same cars in other colours
M.SAME_M = 900            -- m between two of one body at least
M.SPARE_RARE = 0.14       -- on BeamNG.Earth: of the spares are rare ones (the places there are known too late to make one for them)
M.RESERVE = 3             -- wrecks nobody has met that are kept ready, wherever: one of them changes places with the next one on your way (no hitch at all: `trade`) ...
M.SPARES = 5              -- on BeamNG.Earth so many wait besides that have no place yet: only some 300 m of the way ahead are known there, too few to have what stands there ready (`depot`)
M.FEW = 4                 -- ... and once it's light one more is made there only while there are fewer than so many in all
M.KNOWN_M = 500             -- m: gone on with, the wrecks you had seen or been at this near are made in the dark, before the spares: not as you walk up to them
M.SEEN_FIRST = 2          -- ... and at the beginning only the nearest so many of those with a place are waited for
M.COMES_S = 5             -- s from the thought of a wreck till it stands there at rest: on the move one you'd be past by then isn't begun
M.AGAIN_N, M.AGAIN_M = 4, 700    -- one you drove past and left alone comes again farther on, in another colour, as another wreck: when it's so many wrecks ago and so many m behind you
M.TRADE_M = 700           -- m: ... when that is this near, and not made,
M.TRADE_FROM = 450        -- m: ... from at least this far off
M.REST_S = 3              -- s between two makings while you're at the phone, a menu: nobody feels it, ...
M.STAND_S = 14            -- ... while you stand and your view rests, ...
M.CALM_S = 0.7            -- s it has rested then
M.TURN_REST_S = 16        -- ... while you look about, ...
M.CRAWL = 7               -- m/s: slower than this isn't driving
M.MOVE_REST_S = 50        -- ... and on the move: only when the reserve is empty and nothing was in sight for long
M.FADE_S = 1.4            -- s one that comes up before your eyes, far off, takes to
M.SLOW = 2.2              -- m/s: you stand or walk
M.DRY_M = 800             -- m driven without a wreck in sight (a town, a map of many roads): the next one is put on your very road ...
M.AHEAD = { 300, 950 }    -- m: ... this far along it
M.DONOR_M = 120           -- m: ... one that sleeps at least this far off, wherever
M.NOTE_NAMES = 0.6        -- of the notes that could name a part you look for do
M.TROD_M = 150            -- m: ground this near to where you've been is trodden: nothing new is laid out there
M.PACE_S = 3              -- s between two looks for a place for it
M.ITEM_V = 6               -- m/s: faster than this only a triangle is put down (each is a hitch of a tenth of a second): the rest when you slow down
M.ITEMS = 12              -- finds in the world at once
M.ITEM_M = 95             -- m: a find this near is there
M.ITEM_NEAR_M = 14        -- m: none appears nearer than this in view; behind a wall or your back it may
M.ITEM_OFF_M = 130
M.LOOK_S = 0.25           -- s between two looks round
M.CROWS = { dead = 0.28, crashed = 0.42, stripped = 0.35, abandoned = 0.35, laidup = 0.2, drowned = 0.25 }      -- how many wrecks have some
M.GLIMPSE_M = 210          -- m: one that was in view this near stays where it is from now on (rec.met)
M.SEEN_M = 85             -- m: a wreck this near, before your eyes, is one you know of
M.READ_S = 1.5            -- s after the last work on a wreck, and it's written down
M.HANDS_M = 3.2            -- m: this near on foot you may have done something to it
M.ROUND_M = 1.0            -- m of air between a wreck that comes up and any car that stands there
M.DRIVES = 1.5             -- m/s: a car that goes faster than this only drives by
M.HIS_M = 35               -- m: a car of yours (or anybody's) this near to where an unseen wreck was to be: the place is taken, the wreck goes elsewhere
M.BOOT_M = 14             -- m: what's in its boot is there

------------------------------------------------------------------------------------------
-- the plan (pure)

local function dist2(a, b) return (a.x - b.x) ^ 2 + (a.y - b.y) ^ 2 end

-- Do two boxes on the ground meet, with m between them at least? a, b: { x, y, dx, dy (its long way, unit), l, w (half of each), z }. (Not one over the other by a bridge.)
function M.meet(a, b, m)
  if math.abs((a.z or 0) - (b.z or 0)) > 5 then return false end
  local ex, ey = b.x - a.x, b.y - a.y
  local function reach(o, x, y) return math.abs(o.dx * x + o.dy * y) * o.l + math.abs(-o.dy * x + o.dx * y) * o.w end
  for _, ax in ipairs({ { a.dx, a.dy }, { -a.dy, a.dx }, { b.dx, b.dy }, { -b.dy, b.dx } }) do
    if math.abs(ex * ax[1] + ey * ax[2]) > reach(a, ax[1], ax[2]) + reach(b, ax[1], ax[2]) + (m or 0) then return false end
  end
  return true
end

-- A thing by a wreck (f) when the wreck goes from place a to place b: as far ahead of it and to its side as it was. Returns x, y, dx, dy. Pure.
function M.along(f, a, b)
  local function turn(x, y)
    local ahead, right = x * a.dx + y * a.dy, x * a.dy - y * a.dx
    return b.dx * ahead + b.dy * right, b.dy * ahead - b.dx * right
  end
  local x, y = turn(f.x - a.x, f.y - a.y)
  return b.x + x, b.y + y, turn(f.dx or 1, f.dy or 0)
end

-- May one that nobody has seen stand somewhere else, or not at all, because a car stands on its place? Not one you were told of, or look for, or whose name is on a note. Pure.
function M.mayGo(rec, s)
  if s.seen[rec.id] or rec.touched or rec.told or rec.wanted then return false end
  for _, w in pairs(s.wrecks) do if type(w.note) == 'table' and w.note.about == rec.id then return false end end
  return true
end
-- May a wreck be somewhere else than planned: nobody has seen it, heard of it, or done anything to it (and it's no rare one, no one that has what you look for: those stay hidden where they are)? s: the area's state. Pure.
function M.unmet(rec, s)
  if s.seen[rec.id] or s.heard and s.heard[rec.id] or rec.met or rec.touched or rec.shape or rec.rare or rec.wanted or rec.told or rec.state == 'drowned' or rec.broken or not tostring(rec.id):find('^w') then return false end      -- (No. 7's car has its own place)
  for _, w in pairs(s.wrecks) do if type(w.note) == 'table' and w.note.about == rec.id then return false end end
  for _, f in pairs(s.finds) do if f.by == rec.id and f.out then return false end end
  return true
end

-- What is far behind you, on a map without an end, out of the state s (M.FAR_OFF_M, M.SEEN_MOST). Returns the ids of the wrecks that went and of the sites that may be planned again. Pure.
function M.tidy(s, pos)
  local went, sites, keep, touchedSites, old = {}, {}, {}, {}, {}
  local function far(p) return dist2(p, pos) > M.FAR_OFF_M ^ 2 end
  for id, w in pairs(s.wrecks) do
    if w.place and not w.vid and far(w.at or w.place) then
      if M.unmet(w, s) then went[#went + 1] = id
      else
        keep[w.place.site or ''] = true
        if s.seen[id] and not (w.touched or w.shape or w.wanted or w.told) and tostring(id):find('^w') then old[#old + 1] = id end
      end
    elseif w.place then keep[w.place.site or ''] = true end
  end
  table.sort(old, function(a, b) if s.seen[a] ~= s.seen[b] then return s.seen[a] < s.seen[b] end return a < b end)
  for i = 1, #old - M.SEEN_MOST do went[#went + 1] = old[i] s.seen[old[i]] = nil end        -- (its site stays known: nothing new comes there)
  table.sort(went)
  for _, id in ipairs(went) do
    touchedSites[s.wrecks[id].place.site or ''] = true
    s.wrecks[id] = nil
  end
  for id, f in pairs(s.finds) do
    local site = f.site or ''
    if not f.out and not f.wanted and not f.field and far(f) and not (f.by and s.wrecks[f.by]) then
      s.finds[id] = nil
      touchedSites[site] = true
    else keep[site] = true end
  end
  for site in pairs(touchedSites) do
    if site ~= '' and not keep[site] and not s.had[site] then s.known[site] = nil sites[#sites + 1] = site end
  end
  table.sort(sites)
  return went, sites
end

-- The road before you: { { x, y, z, r (its half width), m (along it) } ... }, at most `far` m. nodes: the map's graph (each edge at one of its ends only); a, b: the edge you're on; pos, dir: where you are
-- and go. route: ids to where you're going: that way, if you're on it and go along it; else straight on at every junction, on the same sort of road. Pure.
function M.ahead(nodes, a, b, pos, dir, far, route)
  local out, m, px, py = {}, 0, pos.x, pos.y
  local function add(id)
    local n = nodes[id]
    if not n then return false end
    m = m + math.sqrt((n.pos.x - px) ^ 2 + (n.pos.y - py) ^ 2)
    px, py = n.pos.x, n.pos.y
    out[#out + 1] = { x = px, y = py, z = n.pos.z, r = n.radius or 3, m = m }
    return m < far
  end
  if route and #route > 2 then
    -- (its first nodes may lie behind you)
    local first
    for i = 1, math.min(#route, 3) do
      local n = nodes[route[i]]
      local x, y = n and n.pos.x - pos.x or 0, n and n.pos.y - pos.y or 0
      local l = math.sqrt(x * x + y * y)
      if l > 12 and (x * dir.x + y * dir.y) / l > 0.3 then first = i break end
    end
    if first then
      for i = first, #route do if not add(route[i]) then break end end
      return out
    end
  end
  local A, B = nodes[a], nodes[b]
  if not (A and B) then return out end
  local links = {}
  for id, n in pairs(nodes) do for other in pairs(n.links or {}) do
    links[id], links[other] = links[id] or {}, links[other] or {}
    links[id][other], links[other][id] = true, true
  end end
  local from, to = a, b
  if (B.pos.x - A.pos.x) * dir.x + (B.pos.y - A.pos.y) * dir.y < 0 then from, to = b, a end
  local been = { [from] = true }
  while to and not been[to] and add(to) do
    been[to] = true
    local n, f = nodes[to], nodes[from]
    local dx, dy = n.pos.x - f.pos.x, n.pos.y - f.pos.y
    local l = math.max(1e-3, math.sqrt(dx * dx + dy * dy))
    local best, bestS
    for id in pairs(links[to] or {}) do
      local o = nodes[id]
      if o and not been[id] then
        local x, y = o.pos.x - n.pos.x, o.pos.y - n.pos.y
        local s = (x * dx + y * dy) / math.max(1e-3, math.sqrt(x * x + y * y)) / l - 0.08 * math.abs((o.radius or 3) - (n.radius or 3))
        if not bestS or s > bestS or (s == bestS and id < best) then best, bestS = id, s end
      end
    end
    from, to = to, best
  end
  return out
end

-- How far along such a road a point is, and how far beside it: m, off; nil: farther beside than `most`. Pure.
function M.beside(road, x, y, most)
  local best, bestM
  for i = 2, #road do
    local a, b = road[i - 1], road[i]
    local dx, dy = b.x - a.x, b.y - a.y
    local l2 = math.max(1e-6, dx * dx + dy * dy)
    local t = math.max(0, math.min(1, ((x - a.x) * dx + (y - a.y) * dy) / l2))
    local d = math.sqrt((a.x + dx * t - x) ^ 2 + (a.y + dy * t - y) ^ 2)
    if d < most + math.max(a.r, b.r) and (not best or d < best) then best, bestM = d, a.m + (b.m - a.m) * t end
  end
  return bestM, best
end

-- A wreck goes to a place, with what lies by it. s: the area's state; stamp(f): on the planet. Pure.
function M.move(rec, p, s, stamp)
  local from = rec.place
  for _, f in pairs(s.finds) do
    if f.by == rec.id then
      f.x, f.y, f.dx, f.dy = M.along(f, from, p)
      f.z, f.feel, f.bad = p.z, true, nil
      if stamp then stamp(f) end
    end
  end
  rec.place = { id = p.id, kind = p.kind, site = p.site, x = p.x, y = p.y, z = p.z, dx = p.dx, dy = p.dy, ux = p.ux, uy = p.uy, uz = p.uz, geo = p.geo, edge = p.edge }
  rec.at, rec.note = nil, nil                            -- (what it says is a way from here to there: written anew when it's shown)
end

-- Two of them change places, each with what lies by it. s: the area's state; stamp(f): on the planet. Pure.
function M.trade(one, two, s, stamp)
  local a, b = one.place, two.place
  M.move(one, b, s, stamp)
  M.move(two, a, s, stamp)
end

local function gearThere()
  local g = {}
  for _, e in ipairs(require('beamngFishing/camp').GEAR) do g[e.id] = true end
  return g
end

-- What's in a wreck (rec, at the place p of the site id) and what lies by it. o: M.site's; the finds go into outF; from: m from where the road began.
function M.furnish(seed, id, p, rec, o, outF, from)
  local share, rb = o.share or 1, wrecks.dice(seed, p.id .. ':boot')
  local about = { seed = seed, key = p.id, kind = p.kind, level = o.level, state = rec.state, model = rec.model, from = from, rare = rec.rare, version = rec.config }
  rec.boot = finds.roll('boot', rb, o.gear, share, function(q) return wrecks.MODELS[1 + math.floor(q() * 4)].model end, about)
  -- (the book of its model, very often: catalogue.lua's)
  if o.gear and o.gear.catalogue and rec.state ~= 'drowned' and wrecks.dice(seed, p.id .. ':book')() < finds.CATALOGUE then table.insert(rec.boot, 1, { kind = 'camp', id = 'catalogue', model = rec.model }) end
  -- by it, on the ground: what was going on when it was left (a scene), or this and that beside its doors
  local scene, name
  if (not p.inside or rec.rare) and p.kind ~= 'water' and not p.edge then scene, name = finds.scene(wrecks.dice(seed, p.id .. ':scene'), rec.state, p.kind, rec.off, rec.model, o.gear, { seed = seed, key = p.id, level = o.level, from = from, mem = o.mem, rare = rec.rare, version = rec.config }) end
  rec.scene = name
  for i, s in ipairs(scene or {}) do
    local rx, ry = p.dy, -p.dx                     -- (to the car's right)
    local x, y = p.x + p.dx * s.ahead + rx * s.right, p.y + p.dy * s.ahead + ry * s.right
    local fx, fy
    if type(s.turn) == 'table' then
      fx, fy = p.dx * (s.turn[1] - s.ahead) + rx * (s.turn[2] - s.right), p.dy * (s.turn[1] - s.ahead) + ry * (s.turn[2] - s.right)
    else fx, fy = p.dx * math.cos(s.turn) + rx * math.sin(s.turn), p.dy * math.cos(s.turn) + ry * math.sin(s.turn) end
    local l = math.max(1e-3, math.sqrt(fx * fx + fy * fy))
    if s.thing.id == 'chair' then l = -l end       -- (a thing's front is the other way than it is spawned: engine-notes)
    outF[#outF + 1] = { id = 'f' .. p.id .. ':s' .. i, x = x, y = y, z = p.z, dx = fx / l, dy = fy / l, thing = s.thing, by = rec.id, site = id, feel = true }
  end
  for i, t in ipairs((scene or p.edge) and {} or finds.roll('wreck', rb, o.gear, share, function() return rec.model end, about)) do
    local side, along = rb() < 0.5 and 1 or -1, rb(-1.8, 1.2)
    local x, y = p.x + p.dy * side * rb(1.7, 2.6) + p.dx * along, p.y - p.dx * side * rb(1.7, 2.6) + p.dy * along
    outF[#outF + 1] = { id = 'f' .. p.id .. ':' .. i, x = x, y = y, z = p.z, dx = p.dy * side, dy = -p.dx * side, thing = t, by = rec.id, site = id, feel = true }
  end
  if not scene and rec.state == 'dead' and p.kind == 'roadside' and (not o.gear or o.gear.triangle) and rb() < 0.65 then
    outF[#outF + 1] = { id = 'f' .. p.id .. ':t', x = p.x - p.dx * M.TRIANGLE_M, y = p.y - p.dy * M.TRIANGLE_M, z = p.z, dx = -p.dx, dy = -p.dy, thing = { kind = 'camp', id = 'triangle' }, by = rec.id,
      site = id, feel = true }
  end
end

-- What one site holds. places: spots.lua's of that site; o: { level, share (how.finds), gear (what there is: { [id] = true }), wrecks = { { x, y } ... } (those there are already), must (a wreck, whatever
-- the dice say), fields = { { x, y } ... } (those there are), from = where the trip began }. Returns { record ... }, { find ... }, and a field (field.lua) if it is one.
function M.site(seed, id, places, o)
  o = o or {}
  local r, cars, nooks, kinds = wrecks.dice(seed, 'site' .. id), {}, {}, {}
  for _, p in ipairs(places) do
    if p.car then cars[#cars + 1] = p else nooks[#nooks + 1] = p end
    kinds[p.kind] = (kinds[p.kind] or 0) + (p.edge and 0.5 or 1)      -- (a kerb, a rail: half as likely as a verge)
  end
  -- its own order: by each place's hash, so that one place more or less on another map version moves little
  local function order(list, salt)
    local h = {}
    for _, p in ipairs(list) do h[p] = spots.hash(seed, salt .. p.id) - (p.inside and salt == 'car' and 0.35 or 0) + (p.edge and 0.6 or 0) - (p.main and M.MAIN or 0) end
    table.sort(list, function(a, b) if h[a] ~= h[b] then return h[a] < h[b] end return a.id < b.id end)
  end
  order(cars, 'car')
  order(nooks, 'nook')
  local outW, outF, share = {}, {}, o.share or 1
  local kind = cars[1] and cars[1].kind or nooks[1] and nooks[1].kind
  -- (a site of a station and a yard is a yard, for this)
  for _, k in ipairs({ 'yard', 'barn', 'station', 'camp' }) do if kinds[k] then kind = k break end end
  local many = 0
  local verge = (kinds.roadside or 0) + (kinds['end'] or 0)
  local chance = verge > 0 and math.min(0.97, verge / M.VERGE_N) or M.CHANCE[kind] or 0.3
  if o.must or r() < chance * (0.7 + 0.3 * share) then many = 1 + (r() < (M.SECOND[kind] or 0) and 1 or 0) end
  for _, p in ipairs(cars) do
    if #outW >= many then break end
    local ok = true
    for _, w in ipairs(o.wrecks or {}) do ok = ok and dist2(w, p) > M.APART ^ 2 end
    for _, w in ipairs(outW) do ok = ok and dist2(w.place, p) > M.APART_SITE ^ 2 end
    if ok or o.must then
      local from = o.from and math.floor(math.sqrt(dist2(p, o.from))) or nil
      local plainly                                       -- (on BeamNG.Earth the rare ones come with the spares)
      if o.level == wrecks.EARTH and M.SPARES > 0 then plainly = false end
      local rec = wrecks.make(seed, p, o.level, nil, { from = from, mem = o.mem, own = o.own, side = o.side, rare = plainly })
      if rec then
        rec.place.x, rec.place.y, rec.place.z, rec.place.dx, rec.place.dy = p.x, p.y, p.z, p.dx, p.dy
        rec.place.ux, rec.place.uy, rec.place.uz, rec.place.edge, rec.place.main = p.ux, p.uy, p.uz, p.edge, p.main
        outW[#outW + 1] = rec
        M.furnish(seed, id, p, rec, o, outF, from)
      end
    end
  end
  -- a place bad for electronics: what makes it so, in the middle of it
  local put, bad = {}, nil
  if not o.gear or o.gear[field.ID] then
    local list, k = nooks, kinds['end'] and not nooks[1] and 'end' or kind
    if k == 'end' then
      list = {}
      for _, p in ipairs(cars) do if p.kind == 'end' and not (outW[1] and dist2(p, outW[1].place) < 81) then list[#list + 1] = p end end
    end
    bad = field.at(seed, id, k, list, o.fields, o.from)
    if bad then
      put[1] = bad
      outF[#outF + 1] = { id = 'f' .. bad.id, x = bad.x, y = bad.y, z = bad.z, dx = 1, dy = 0, thing = { kind = 'camp', id = field.ID, leak = field.LEAK_M, charge = 0.9, big = true }, site = id, field = bad.id }
    end
  end
  -- the finds: each kind of place that's there by its own table
  for _, k in ipairs({ 'station', 'yard', 'barn', 'camp' }) do
    if kinds[k] then
      local at = {}
      for _, p in ipairs(nooks) do if p.kind == k then at[#at + 1] = p end end
      local rf = wrecks.dice(seed, id .. ':' .. k)
      local things, n = finds.roll(k, rf, o.gear, share, function(q)
        local of = o.models and #o.models >= M.MODELS_LEAST and o.models
        return of and of[1 + math.floor(q() * #of)] or wrecks.MODELS[1 + math.floor(q() * #wrecks.MODELS)].model
      end, { seed = seed, key = id, kind = k, level = o.level, own = o.own }), 1
      for _, t in ipairs(things) do
        while at[n] do
          local p, ok = at[n], true
          n = n + 1
          for _, q in ipairs(put) do ok = ok and dist2(p, q) > M.THINGS_APART ^ 2 end
          for _, w in ipairs(outW) do ok = ok and dist2(p, w.place) > 9 end
          if ok then
            put[#put + 1] = p
            outF[#outF + 1] = { id = 'f' .. p.id, x = p.x, y = p.y, z = p.z, dx = p.dx, dy = p.dy, thing = t, site = id, inside = p.inside }
            break
          end
        end
      end
    end
  end
  return outW, outF, bad
end

-- All there is on a level: places (spots.lua's, any order), o: M.site's, and from = { x, y } (where the trip begins: a wreck not far from it). Returns { record ... }, { find ... }, { field ... }.
-- Of the wrecks in the list (none of them met yet) most become the same few cars (wrecks.BODY), as far from their like as there are. One of a mod's is one of those cars, if there are any. Those that are something of their own stay: a rare one, one that has
-- what's looked for, a drowned one, one of the model you drive. keep(rec): it stays too. Returns those that changed. Pure.
function M.bodies(list, seed, own)
  local kinds, changed, others = { open = {}, barn = {} }, {}, nil
  local order = {}
  for _, r in ipairs(list) do order[#order + 1] = { r = r, h = spots.hash(seed, 'body' .. tostring(r.id)) - (r.other and 1 or 0) } end
  table.sort(order, function(a, b) if a.h ~= b.h then return a.h < b.h end return tostring(a.r.id) < tostring(b.r.id) end)
  for _, e in ipairs(order) do
    local r = e.r
    local kind = r.state == 'laidup' and 'barn' or 'open'
    if not (r.rare or r.wanted or r.state == 'drowned' or r.body) then
      local all, best, bestD = kinds[kind], nil, nil
      for _, b in ipairs(all) do
        local d = math.huge
        for _, p in ipairs(b.at) do d = math.min(d, dist2(p, r.place)) end
        if d > M.SAME_M ^ 2 and (not bestD or d > bestD) then best, bestD = b, d end
      end
      if (r.other and not others or not r.other and #all < M.BODIES[kind]) or not best or r.model == own then
        others = others or r.other
        r.body = r.id
        all[#all + 1] = { rec = r, at = { r.place } }
      else
        local paint, dice = r.paint, wrecks.dice(seed, 'coat' .. tostring(r.id))
        wrecks.as(r, best.rec)
        r.paint = r.skin and paint or wrecks.colour(r.year, dice)
        best.at[#best.at + 1] = r.place
        changed[#changed + 1] = r
      end
    end
  end
  return changed
end

function M.plan(seed, places, o)
  o = o or {}
  local by, ids, W, F, Z, mem = {}, {}, {}, {}, {}, {}
  for _, p in ipairs(places) do
    if not by[p.site] then by[p.site] = {} ids[#ids + 1] = p.site end
    table.insert(by[p.site], p)
  end
  table.sort(ids)
  local function add(id, must)
    local w, f, z = M.site(seed, id, by[id], { level = o.level, share = o.share, gear = o.gear, must = must, mem = mem, fields = Z, from = o.from, own = o.own, wrecks = (function()
      local l = {}
      for _, r in ipairs(W) do l[#l + 1] = r.place end
      return l
    end)() })
    for _, r in ipairs(w) do W[#W + 1] = r end
    for _, r in ipairs(f) do F[#F + 1] = r end
    Z[#Z + 1] = z
  end
  -- (the one near the start first, so that no other takes its place)
  local first
  if o.from then
    local best
    for _, id in ipairs(ids) do
      for _, p in ipairs(by[id]) do
        if p.car and p.kind == 'roadside' then
          local d = math.sqrt(dist2(p, o.from))
          if d > 90 and d < M.FIRST_M and (not best or math.abs(d - 260) < best) then best, first = math.abs(d - 260), id end
        end
      end
    end
    if first then add(first, true) end
  end
  for _, id in ipairs(ids) do if id ~= first then add(id) end end
  -- (a map of main roads has few places for a rare one by the dice alone: the best hidden wrecks make up for it, till one in so many is. On BeamNG.Earth the spares do: a rare one planned there
  -- would have to be made before your eyes.)
  local have, hidden = 0, {}
  for i, w in ipairs(W) do
    if w.rare then have = have + 1
    elseif M.HIDDEN[w.place.kind] and not w.place.main and not w.place.edge then hidden[#hidden + 1] = { i, spots.hash(seed, 'hide' .. w.id) / M.HIDDEN[w.place.kind], w.id } end
  end
  table.sort(hidden, function(a, b) if a[2] ~= b[2] then return a[2] < b[2] end return a[3] < b[3] end)
  local at = {}
  for _, p in ipairs(places) do at[p.id] = p end
  for n = 1, o.level == wrecks.EARTH and 0 or math.min(#hidden, math.floor(#W / M.RARE_IN + spots.hash(seed, 'rares')) - have) do
    local w = W[hidden[n][1]]
    local p = at[w.place.id]
    local from = o.from and math.floor(math.sqrt(dist2(p, o.from))) or nil
    local rec = wrecks.make(seed, p, o.level, nil, { from = from, rare = true })
    if rec then
      for _, k in ipairs({ 'x', 'y', 'z', 'dx', 'dy', 'ux', 'uy', 'uz' }) do rec.place[k] = p[k] end
      W[hidden[n][1]] = rec
      for i = #F, 1, -1 do if F[i].by == rec.id then table.remove(F, i) end end
      M.furnish(seed, p.site, p, rec, o, F, from)
    end
  end
  -- (the same few cars, and what lies by each as it befits it)
  for _, w in ipairs(M.bodies(W, seed, o.own)) do
    local p = at[w.place.id]
    for i = #F, 1, -1 do if F[i].by == w.id then table.remove(F, i) end end
    if p then M.furnish(seed, p.site, p, w, o, F, o.from and math.floor(math.sqrt(dist2(p, o.from))) or nil) end
  end
  return W, F, Z
end

------------------------------------------------------------------------------------------
-- the game's side

local cx, state, how
local tidyT = 0
local made = {}             -- wreck id -> { rec, vid, step = 'making' | 'ready' | 'out', t, dressed }
local things = {}           -- find id -> the item's vehicle id
local flocks = {}           -- wreck id -> its crows (crows.lua), or false: none
local drawer = nil          -- (what hands.lua draws for us, every frame)
local lookT, makeT, planned = 0, 0, false
local lastPos, speed = nil, 0
local others = nil                -- the cars that aren't of our list, for this road: { names, at }
local studyT, studied = 0, false  -- s since something was looked up in the game's files; true: nothing is left to look up
local boot = nil                  -- { lines, n, t (clockhp of the last one) }: the self-test in the dark at the beginning
local dry, paceT = 0, 0           -- m driven since a wreck was in sight; s since a place was looked for
local lastFwd, calm = nil, 0      -- the way you looked last, s since it changed
local function black() return cx.black ~= nil and cx.black() end      -- (the screen is dark: nobody sees a hitch)
local log_ = {}             -- { what, id, ms, dist ... } the last makings, for tests

local function obj(id) return id and be:getObjectByID(id) or nil end

-- BeamNG.Earth's public API, when this is its planet (its origin moves: what's kept is kept by latitude and longitude too, as .geo); else nil.
local function planet()
  local api = cx and cx.earth and cx.earth('transform')
  return api and api.toGeo and api.toGame and api or nil
end

-- Every place, wreck and find where it is in the game's metres now (a trip gone on with, or the origin moved).
local function refresh()
  local api = planet()
  if not (api and state) then return end
  for _, w in pairs(state.wrecks) do
    if w.place then earth.fresh(w.place, api) end
    if w.at then earth.fresh(w.at, api) end
  end
  for _, f in pairs(state.finds) do earth.fresh(f, api) end
  for _, z in pairs(state.fields or {}) do
    earth.fresh(z, api)
    for _, g in ipairs(z.signs or {}) do earth.fresh(g, api) g.set = nil end      -- (its ground is looked for again)
    field.moved(z)
  end
  local home = type(state.stranded) == 'table' and state.stranded.loan and state.stranded.loan.home
  if home then earth.fresh(home, api) end
  for _, m in pairs(made) do m.stood = nil end
end

local function camera() return core_camera.getPosition(), core_camera.getForward() end

-- Can it be seen from here: before the eyes (a wide view) and nothing of the ground or a building between?
local function inView(at, cam, fwd, r)
  local d = at - cam
  local l = d:length()
  if l < 0.5 then return true end
  d = d * (1 / l)
  local a = d:dot(fwd)
  if a < 0.5 - math.min(0.4, (r or 2.5) / l) then return false end
  return spots.ray(cam.x, cam.y, cam.z, d.x, d.y, d.z, l) > l - (r or 2.5) - 0.5
end

local function placeQuat(p)
  local f = vec3(p.dx, p.dy, 0)
  local up = vec3(p.ux or 0, p.uy or 0, p.uz or 1)
  f = f - up * f:dot(up)
  return quatFromDir(f:normalized() * -1, up)             -- (a model's front is the other way: engine-notes)
end

local function atOf(rec)
  if rec.at then return vec3(rec.at.x, rec.at.y, rec.at.z) end
  return vec3(rec.place.x, rec.place.y, rec.place.z)
end

local function tell(vid, call)
  local o = obj(vid)
  if o then o:queueLuaCommand("if not bfishWreck then extensions.load('bfishWreck') end if bfishWreck then " .. call .. ' end') end
end

local function lua(v)                                    -- (plain data as Lua)
  if type(v) == 'table' then
    local out = {}
    for k, x in pairs(v) do out[#out + 1] = (type(k) == 'number' and '[' .. k .. ']' or '[' .. string.format('%q', k) .. ']') .. '=' .. lua(x) end
    return '{' .. table.concat(out, ',') .. '}'
  end
  return type(v) == 'string' and string.format('%q', v) or type(v) == 'number' and string.format('%.5g', v) or tostring(v)
end

-- A car seen as much as a (0..1). ('' is all of its meshes: also those of the people it could carry, whom the game keeps out of sight. Shown with the rest, four
-- crash-test dummies sat in a wreck, 24 December 2026.)
local function setAlpha(o, a)
  if not (o and o.setMeshAlpha) then return end
  pcall(function() o:setMeshAlpha(a, '') end)
  local so = rawget(_G, 'gameplay_seatOccupants')
  if a > 0 and so and so.refreshOccupantMeshes then pcall(so.refreshOccupantMeshes, o:getId()) end
end

local function note(e)
  e.at = cx.clock()
  log_[#log_ + 1] = e
  if #log_ > 200 then table.remove(log_, 1) end
end

local function slotPath(node, name, way)
  for id, c in pairs(node.children or {}) do
    local p = way .. id .. '/'
    if id == name then return p end
    p = slotPath(c, name, p)
    if p then return p end
  end
end

-- Make a wreck, unseen. Its dents, flat tyres and the rest a frame later (its Lua is there then).
-- A wreck and all that lies by it are gone (its mod was taken out).
local function drop(id, why)
  local rec = state.wrecks[id]
  if not rec then return end
  if log then log('I', 'beamngFishing', string.format('a wreck is gone from the road: %s (%s)', tostring(rec.model), why)) end
  state.wrecks[id] = nil
  for f, x in pairs(state.finds) do if x.by == id and not things[f] then state.finds[f] = nil end end
end

-- What is special on a rare one, now that it's needed; a spare of its own kind that lies by it is off the same version. now: read what isn't known. True: it's settled.
local function settle(rec, now)
  local was = rec.config
  if not wrecks.settle(rec, now) then return false end
  if rec.config ~= was then
    for _, f in pairs(state.finds) do if f.by == rec.id and f.thing.config == was and f.thing.unit and f.thing.unit:find('^wheel') then f.thing.config = rec.config end end
  end
  return true
end

local function replace(rec)
  local id, p = rec.id, rec.place
  versions.verdict(rec.model, false)
  for i = #wrecks.more, 1, -1 do if wrecks.more[i].model == rec.model then table.remove(wrecks.more, i) end end
  if log then log('I', 'beamngFishing', 'no wreck of a ' .. tostring(rec.model) .. ': it does not stand as it should') end
  local new = wrecks.make((cx.trip() or {}).seed or 1, p, getCurrentLevelIdentifier(), id, { plain = true })
  if not new then drop(id, 'nothing stands there') return end
  new.place = p
  new.boot, new.scene = rec.boot, rec.scene
  for k, b in pairs(new.boot or {}) do if b.id == 'catalogue' then b.model = new.model end end
  for f, x in pairs(state.finds) do if x.by == id and not things[f] and (x.thing.kind == 'part') then state.finds[f] = nil end end
  state.wrecks[id] = new
end

local function make(rec, d)
  if not versions.there(rec.model) then drop(rec.id, 'there is no such car in this game any more') return end
  settle(rec, true)
  -- (another car than ours for the first time: if the game goes down with it, it isn't tried again)
  if rec.other then
    local v = versions.verdict(rec.model)
    if v == false then replace(rec) return end
    if v ~= true then versions.verdict(rec.model, 'trying') end
  end
  if not rec.at then
    local p = rec.place
    local q = placeQuat(p)                               -- (as cars.spawn wants it)
    rec.at = { x = p.x, y = p.y, z = p.z + 0.35, qx = q.x, qy = q.y, qz = q.z, qw = q.w, level = getCurrentLevelIdentifier() }
    if planet() then earth.stamp(rec.at, planet()) end
  end
  if rec.skin and not rec.shape then                     -- (the game's own old paint for it: where its slot is differs from model to model)
    local ok, c = pcall(cx.cars.configOf, { model = rec.model, config = rec.config })
    local path = ok and c and slotPath(c.partsTree, 'paint_design', '/')
    rec.parts = rec.parts or {}
    if path then rec.parts[path] = rec.skin end
    rec.skin = nil
  end
  local t, you = os.clockhp(), getPlayerVehicle(0)
  local vid = cx.cars.spawn(rec)
  local ms = (os.clockhp() - t) * 1000
  if you and getPlayerVehicle(0) ~= you then be:enterVehicle(0, you) end     -- (a car made anew takes the seat: you stay where you are)
  if not vid then
    rec.broken = (rec.broken or 0) + 1
    if rec.other then rec.broken = 3 versions.verdict(rec.model, false) end
    return
  end
  setAlpha(obj(vid), 0)
  made[rec.id] = { rec = rec, vid = vid, step = 'making', t = 0 }
  note({ what = 'make', id = rec.id, model = rec.model, state = rec.state, ms = ms, d = d, v = speed })
end

-- A sleeping wreck's car goes to where its record says now: as it is, dents and all, and in no time (a new one is a hitch of most of a second). It must be awake to be moved: this look it's woken,
-- unseen, the next one it's put there, and then it comes to rest like a new one.
local function carry(m, z)
  local o = obj(m.vid)
  setAlpha(o, 0)
  o:setActive(1)
  m.step, m.t, m.fade, m.stood, m.high = 'moving', 0, nil, nil, z and math.max(0.1, math.min(1.2, o:getPosition().z - z)) or m.high or 0.5
end
-- One that sleeps somewhere else than it should: there was no ground under it when it was made, or the planet's origin went on without it.
local function astray(m, rec)
  local p, q = obj(m.vid):getPosition(), atOf(rec)
  return (p.x - q.x) ^ 2 + (p.y - q.y) ^ 2 > 16 or math.abs(p.z - q.z) > 2.5
end
-- Is the ground there that it's to stand on? (On BeamNG.Earth it's made some 400 m round you: what's made farther off falls through.)
local function grounded(rec)
  if not planet() then return true end
  local p = atOf(rec)
  local g = spots.ground(p.x, p.y, p.z + 2.5)
  return g ~= nil and math.abs(g - p.z) < 3
end
local function putThere(m)
  local o, p = obj(m.vid), m.rec.place
  local up = vec3(p.ux or 0, p.uy or 0, p.uz or 1)
  local f = vec3(p.dx, p.dy, 0)
  f = (f - up * f:dot(up)):normalized()
  local turn = quatFromDir(vec3(o:getDirectionVector()), vec3(o:getDirectionVectorUp())):inversed() * quatFromDir(f, up)
  o:setClusterPosRelRot(-1, p.x, p.y, p.z + m.high + 0.06, turn.x, turn.y, turn.z, turn.w)
  o:applyClusterVelocityScaleAdd(-1, 0, 0, 0, 0)
  m.step, m.t, m.dressed = 'making', 0, true
end

-- Another car than ours, made for the first time, unseen: does it stand there as a car should? If not, an ordinary one of ours takes its place, and it's never tried again.
local function standsWell(m)
  local o, p = obj(m.vid), m.rec.place
  local v = core_vehicle_manager and core_vehicle_manager.getVehicleData(m.vid)
  local n = 0
  for _ in pairs(v and v.vdata and v.vdata.wheels or {}) do n = n + 1 end
  local at, up = o:getPosition(), o:getDirectionVectorUp()
  local lost = 0
  for _ in pairs(m.rec.gone or {}) do lost = lost + 1 end
  return (v == nil or n == 4 or n == 4 - lost) and up.z > 0.75 and (at.x - p.x) ^ 2 + (at.y - p.y) ^ 2 < 9 and math.abs(at.z - p.z) < 2.5
end
local function dress(m)
  m.dressed = true
  local rec = m.rec
  local s = rec.dress or {}
  tell(m.vid, string.format('bfishWreck.dress(%s,%d)', lua({ hits = rec.shape and {} or s.hits, flat = s.flat, open = rec.shape and {} or s.open }), rec.seed or 1))
end

-- Where a wreck is now (towed, pushed), into its record.
local function noteAt(m)
  local o = obj(m.vid)
  if not o or m.step == 'making' or m.step == 'moving' then return end       -- (not there yet)
  local p, a = o:getPosition(), m.rec.at or {}
  if m.stood and (p - m.stood):length() < 0.6 then return end
  local at = cx.cars.where and cx.cars.where(o)
  if not at then
    local q = quatFromDir(o:getDirectionVector() * -1, o:getDirectionVectorUp())
    at = { x = p.x, y = p.y, z = p.z, qx = q.x, qy = q.y, qz = q.z, qw = q.w, level = a.level }
  end
  local api = planet()
  m.rec.at = api and earth.stamp(at, api) or at
end

local depot = {}                  -- (wrecks without a place: below)
-- The boxes of what stands in the world now, as M.meet wants them: every car, trailer, prop that is awake (not the walker, not the mod's things), and the wrecks that are out.
local NOT = { unicycle = true, bfish_item = true }
local function standing(but)
  local out = {}
  if not (be.getObjectCount and be.getObject) then return out end
  for i = 0, be:getObjectCount() - 1 do
    local o = be:getObject(i)
    if o and o:getId() ~= but and not NOT[o:getJBeamFilename()] and o.getSpawnWorldOOBB and (not o.getActive or o:getActive()) then
      local bb = o:getSpawnWorldOOBB()
      local c, e, long, wide = bb:getCenter(), bb:getHalfExtents(), bb:getAxis(1), bb:getAxis(0)
      local l, w = e.y, e.x
      if math.abs(long.z) > 0.7 then long, l = bb:getAxis(2), e.z elseif math.abs(wide.z) > 0.7 then w = e.z end       -- (it lies on its side, its nose)
      local n = math.sqrt(long.x * long.x + long.y * long.y)
      if n > 1e-3 then
        local mine
        for _, m in pairs(made) do mine = mine or m.vid == o:getId() end
        for _, m in ipairs(depot) do mine = mine or m.vid == o:getId() end
        out[#out + 1] = { x = c.x, y = c.y, z = c.z, dx = long.x / n, dy = long.y / n, l = l, w = w, mine = mine, drives = o.getVelocity and o:getVelocity():length() > M.DRIVES or nil }
      end
    end
  end
  -- (and your cars that aren't awake or not in the world now: left behind, their ground is theirs)
  local career = cx.area and cx.area('career')
  for _, rec in pairs(career and career.mine and career.mine() or {}) do
    local o = obj(rec.vid)
    if rec.at and (rec.vid ~= but or not but) and not (o and (not o.getActive or o:getActive())) then
      local f = quat(rec.at.qx or 0, rec.at.qy or 0, rec.at.qz or 0, rec.at.qw or 1) * vec3(0, 1, 0)
      local n = math.max(1e-3, math.sqrt(f.x * f.x + f.y * f.y))
      out[#out + 1] = { x = rec.at.x, y = rec.at.y, z = rec.at.z, dx = f.x / n, dy = f.y / n, l = 2.5, w = 1 }
    end
  end
  return out
end

local function footOf(rec)
  local p = rec.place
  if rec.at then
    local q = quat(rec.at.qx or 0, rec.at.qy or 0, rec.at.qz or 0, rec.at.qw or 1) * vec3(0, 1, 0)
    local n = math.sqrt(q.x * q.x + q.y * q.y)
    if n > 0.1 then return { x = rec.at.x, y = rec.at.y, z = rec.at.z, dx = q.x / n, dy = q.y / n, l = 2.75, w = 1.1 } end
  end
  return { x = p.x, y = p.y, z = p.z, dx = p.dx, dy = p.dy, l = 2.75, w = 1.1 }
end

-- Is the ground a wreck is to stand on free, at this moment?
local function freeFor(rec, but)
  local foot = footOf(rec)
  for _, b in ipairs(standing(but)) do if M.meet(foot, b, M.ROUND_M) then return false end end
  return true
end

-- A road gone on with, in the dark: does this wreck stand right beside you, one you've seen? Not if you stand on its place yourself, or your car does.
local function byYou(rec, pos, but)
  return black() and state.seen[rec.id] ~= nil and not M.meet(footOf(rec), { x = pos.x, y = pos.y, z = pos.z, dx = 1, dy = 0, l = 0.4, w = 0.4 }, 0.15) and freeFor(rec, but)
end

-- Is a car near where a wreck that nobody has seen yet was to be?
local function taken(rec, cars)
  local p = atOf(rec)
  for _, b in ipairs(cars) do if not b.mine and not b.drives and (b.x - p.x) ^ 2 + (b.y - p.y) ^ 2 < M.HIS_M ^ 2 and math.abs(b.z - p.z) < 8 then return true end end
  return false
end

local function unmake(id, quick)
  local m = made[id]
  if not m then return end
  if not quick then noteAt(m) end                        -- (quick: it stands in another origin's ground: where it was is written already)
  made[id] = nil
  if obj(m.vid) then cx.cars.remove(m.rec) else m.rec.vid = nil end
end

-- Somebody stands where a wreck nobody has seen was to be: it goes to another place of its kind not far off, or isn't there at all.
local function elsewhere(rec, pos, cars)
  if cx.commons.on() then return end                     -- (with others a wreck is where it's written down)
  unmake(rec.id)
  for id, f in pairs(state.finds) do if f.by == rec.id and not things[id] then state.finds[id] = nil end end
  local was = atOf(rec)
  for _, p in ipairs(planet() and {} or spots.near(was, 1200, { [rec.place.kind] = true })) do
    local ok = p.car and (vec3(p.x, p.y, p.z) - pos):length() > 70 and (p.x - was.x) ^ 2 + (p.y - was.y) ^ 2 > 60 ^ 2
    for _, b in ipairs(ok and cars or {}) do ok = ok and (b.x - p.x) ^ 2 + (b.y - p.y) ^ 2 > M.HIS_M ^ 2 end
    for id, o in pairs(ok and state.wrecks or {}) do ok = ok and (id == rec.id or (atOf(o) - vec3(p.x, p.y, p.z)):length() > 90) end
    if ok then
      rec.place = { id = p.id, kind = p.kind, site = p.site, x = p.x, y = p.y, z = p.z, dx = p.dx, dy = p.dy, ux = p.ux, uy = p.uy, uz = p.uz }
      rec.at = nil
      note({ what = 'moved', id = rec.id })
      return
    end
  end
  state.wrecks[rec.id] = nil
  note({ what = 'left out', id = rec.id })
end

-- Could a car be put down here without a wreck of ours coming up on it (or being there)? For career.lua's cars, a tow.
function M.free(p, m)
  for _, w in pairs(state and state.wrecks or {}) do if (atOf(w) - vec3(p.x, p.y, p.z)):length() < (m or 12) then return false end end
  return true
end

-- How many spares are made in the dark on the planet when so many with a place are there: each of those you know saves one (it takes a second each). Pure.
function M.spares(all) return math.max(math.min(2, M.SPARES), M.SPARES - math.max(0, all - M.SEEN_FIRST)) end

-- How many may be there, made, by the memory that is free now.
function M.room(gb)
  for _, e in ipairs(M.READY) do if gb >= e[1] then return e[2] end end
  return M.READY[#M.READY][2]
end
local function freeGb()
  local e = rawget(_G, 'Engine')
  local ok, m = pcall(function() return e.Platform.getMemoryInfo().availableBytes / 2 ^ 30 end)
  return ok and tonumber(m) or 8
end

-- m ahead at which a car is sent to where a wreck stands, by how fast you go: early enough to be at rest there before it's in sight.
function M.soon(v) return M.SHOW_M + 110 + 8 * math.max(0, v) end

-- s that must have gone by since the last one was made, by how fast you go. dull: nothing in sight for long, and nothing in reserve; busy: you're at a menu, the phone; calm: s your view has
-- rested (a hitch is felt most while the picture turns).
function M.patience(v, dull, busy, calm)
  if busy then return M.REST_S end
  if v < M.SLOW then return (calm or 0) >= M.CALM_S and M.STAND_S or M.TURN_REST_S + M.STAND_S end
  return dull and M.MOVE_REST_S or math.huge
end

local function occupied(vid)
  local v = getPlayerVehicle(0)
  return v ~= nil and v:getId() == vid
end

-- The note under a wreck's wiper, once it's about to be seen (false: none): it tells of another wreck of this trip, or of a part you look for, if one really is not far.
local function noteFor(rec)
  local director = cx.director
  if not (director and director.words) or not scraps.has(rec, wrecks.dice(rec.seed or 1, 'note')()) then return false end
  local function far(a, b) return (atOf(a) - atOf(b)):length() end
  local seed = (cx.trip() or {}).seed or 1
  local w = M.wantedAhead(atOf(rec), scraps.FAR_M, scraps.NEAR_M)
  if w and w.car ~= rec.id and not state.hinted[w.key] and wrecks.dice(rec.seed or 1, 'named')() < M.NOTE_NAMES then
    state.hinted[w.key] = true
    local text = scraps.text(rec, { director = director, seed = seed, other = w.car and state.wrecks[w.car] or nil, unit = w.unit, far = w.far, named = w.name, kind = w.kind })
    return { text = text, about = w.car, unit = w.unit }
  end
  local other, unit, m = scraps.about(rec, state.wrecks, function(id) return state.seen[id] ~= nil or state.heard[id] ~= nil end, far)
  if not other then return false end
  local a, b = atOf(rec), atOf(other)
  local text = scraps.text(rec, { director = director, seed = seed, other = other, unit = unit, far = market.where(m, b.x - a.x, b.y - a.y) })
  return { text = text, about = other.id, unit = unit }
end

-- Nothing in sight for a while: one of the reserve comes to your road, some hundred metres on, where nobody is looking yet. True: it's on its way.
local lastGo = nil                -- the way you go: a unit vector

-- The road before you, some hundred metres of it (M.ahead): the way the phone says, if you go that way. nil and why: there's none.
local function theWay(pos, far)
  if not lastGo or not (rawget(_G, 'map') and map.getMap and map.findClosestRoad) then return nil, 'no way' end
  local nodes, a, b = map.getMap().nodes, map.findClosestRoad(pos)
  if not (a and b) then return nil, 'no road here' end
  local road = cx.state and cx.state('career').road
  local goal = road and road.stops and road.stops[(cx.state('career').leg or 1)]
  local route
  if goal and goal.x and map.getPath then
    local ok, p = pcall(function() return map.getPath(a, (map.findClosestRoad(vec3(goal.x, goal.y, goal.z)))) end)
    route = ok and p or nil
  end
  local way = M.ahead(nodes, a, b, pos, lastGo, far, route)
  if #way < 2 then return nil, 'no road ahead' end
  return way
end

local function onYourRoad(list, pos)
  local way, why = theWay(pos, M.AHEAD[2])
  if not way then return false, why end
  local donor                                            -- (the farthest that sleeps and nobody has met)
  for _, e in ipairs(list) do
    local m, on = made[e.rec.id], M.beside(way, e.p.x, e.p.y, 14)
    if on and not e.rec.met and on > 60 then return false, 'there is one: ' .. e.rec.id end
    if e.unmet and m and m.step == 'ready' and e.d > M.DONOR_M and e.rec.place.kind == 'roadside' and obj(m.vid).setClusterPosRelRot then donor = e end
  end
  if not donor then return false, 'none in reserve' end
  local best, bestM
  for _, p in ipairs(spots.near(pos, M.AHEAD[2], { roadside = true })) do
    local m = p.car and M.beside(way, p.x, p.y, 8)
    if m and m > M.AHEAD[1] and (not bestM or m < bestM) and (vec3(p.x, p.y, p.z) - pos):length() > M.FAR_M then
      local ok = true
      for _, e in ipairs(list) do ok = ok and (e.p - vec3(p.x, p.y, p.z)):length() > 120 end
      if ok and freeFor({ place = p }) then best, bestM = p, m end
    end
  end
  if not best then return false, 'no place by it' end
  local z, api = donor.rec.place.z, planet()
  M.move(donor.rec, best, state, api and function(f) earth.stamp(f, api) end or nil)
  if api then earth.stamp(donor.rec.place, api) end
  carry(made[donor.rec.id], z)
  dry = 0
  note({ what = 'ahead', id = donor.rec.id, d = bestM, v = speed })
  return true
end

-- The model you drive, or nil.
local function ownCar()
  local career = cx.area and cx.area('career')
  local s = career and cx.state and cx.state('career')
  local mine = career and career.mine and career.mine() or {}
  local rec = s and mine[s.last or ''] or select(2, next(mine))
  return rec and rec.owner ~= 'lent' and rec or nil
end

-- The depot: wrecks made while nobody sees it, asleep, without a place. The next one on your way is one of them: no hitch at all.
local spareN = 0
local function depotReady() local n = 0 for _, m in ipairs(depot) do if m.step == 'ready' then n = n + 1 end end return n end
local function depotStep(dt)
  for i = #depot, 1, -1 do
    local m = depot[i]
    local o = obj(m.vid)
    if not o then table.remove(depot, i)
    elseif m.step == 'making' then
      m.t = m.t + dt
      if not m.dressed then dress(m)
      elseif m.t > M.SETTLE_S and m.rec.other and versions.verdict(m.rec.model) ~= true and not standsWell(m) then
        versions.verdict(m.rec.model, false)
        cx.cars.remove(m.rec)
        table.remove(depot, i)
      elseif m.t > M.SETTLE_S then
        if m.rec.other then versions.verdict(m.rec.model, true) end
        m.high = math.max(0.1, math.min(1.2, o:getPosition().z - m.rec.place.z))
        m.step = 'ready'
        o:setActive(0)
        setAlpha(o, 1)
      end
    end
  end
end
-- One more for it, made on a verge that's known and out of sight. True: it's on its way.
local function stock(pos, cam, fwd)
  for _, q in ipairs(spots.near(pos, 420, { roadside = true })) do
    local at = vec3(q.x, q.y, q.z)
    if q.car and not q.edge and (at - pos):length() > M.NEVER_M + 10 and grounded({ place = q }) and freeFor({ place = q }) and (black() or not inView(at + vec3(0, 0, 0.9), cam, fwd, 2.6)) then
      spareN = spareN + 1
      local p = {}
      for k, v in pairs(q) do p[k] = v end
      p.id = string.format('d%d,%d', os.time() % 100000000, spareN)
      local _, lon = planet().toGeo(pos.x, pos.y, pos.z)
      local rare = wrecks.dice((cx.trip() or {}).seed or 1, p.id .. ':spare')() < M.SPARE_RARE
      local rec = wrecks.make((cx.trip() or {}).seed or 1, p, 'beamng_earth', nil, { rare = rare, own = (ownCar() or {}).model, side = lon and wrecks.side(lon) or nil, mem = cx.mem and cx.mem() or nil })
      if not rec then return false end
      for _, k in ipairs({ 'x', 'y', 'z', 'dx', 'dy', 'ux', 'uy', 'uz', 'geo' }) do rec.place[k] = p[k] end
      rec.body = rec.id
      make(rec, (at - pos):length())
      local m = made[rec.id]
      made[rec.id] = nil
      if m then depot[#depot + 1] = m end
      return m ~= nil
    end
  end
  return false
end
-- Of the wrecks you've gone by the one longest ago that nobody went up to or spoke of: its car may be another one now, farther on. Pure: list: { { rec, m (away), at (when it was seen) } ... }.
function M.past(list, s, least)
  local out = {}
  for _, e in ipairs(list) do
    local r = e.rec
    local ok = (s.seen[r.id] or r.met) and not (r.touched or r.shape or r.rare or r.wanted or r.told or r.other or r.broken or r.state == 'drowned') and r.place.kind ~= 'barn' and tostring(r.id):find('^w')
    if ok then
      for _, w in pairs(s.wrecks) do if type(w.note) == 'table' and w.note.about == r.id then ok = false end end
      for _, f in pairs(s.finds) do if f.by == r.id and f.out then ok = false end end
    end
    if ok then out[#out + 1] = e end
  end
  if #out < (least or M.AGAIN_N) then return nil end
  table.sort(out, function(a, b) if a.at ~= b.at then return a.at < b.at end return a.rec.id < b.rec.id end)
  return out[1].m > M.AGAIN_M and out[1] or nil
end
-- A car gets a name, a colour, a boot of its own; the wreck it was stays written down where it stands, without a car (made anew if you ever come back).
local function renamed(m)
  local rec, old = m.rec, deepcopy(m.rec)
  old.vid = nil
  made[old.id], state.wrecks[old.id] = nil, old
  spareN = spareN + 1
  local r = wrecks.dice((cx.trip() or {}).seed or 1, 'again' .. spareN .. old.id)
  rec.id, rec.met, rec.scene, rec.boot = string.format('wa%d,%d', os.time() % 100000000, spareN), nil, nil, nil
  rec.seed = math.floor(r() * 1e6)
  if not rec.look then rec.paint = wrecks.colour(rec.year, r) end
end
-- The same car as another wreck: one you've gone by. Returns made's entry.
local function again(pos)
  local list = {}
  for id, m in pairs(made) do if m.step == 'ready' and obj(m.vid) and obj(m.vid).setClusterPosRelRot then list[#list + 1] = { rec = m.rec, m = (atOf(m.rec) - pos):length(), at = tonumber(state.seen[id]) or 0, made = m } end end
  local e = M.past(list, state, math.max(3, math.min(M.AGAIN_N, M.room(freeGb() + (#list + #depot) * M.WRECK_GB) - 1)))
  if not e then return nil end
  renamed(e.made)
  return e.made
end
-- You've gone somewhere else on the planet: a car nobody has touched comes along, asleep, as one of the spares, or some would have to be made there before your eyes. False: not this one.
local function comesAlong(m)
  local o, r = obj(m.vid), m.rec
  if not (o and o.setClusterPosRelRot) or m.step ~= 'ready' and m.step ~= 'out' or #depot >= M.SPARES + 2 or r.touched or r.shape or r.rare or r.wanted or r.told or r.other or r.broken
    or r.place.kind == 'barn' or r.state == 'laidup' or r.state == 'drowned' or cx.cars.busy(m.vid) then return false end
  local high = o:getPosition().z - r.place.z
  m.high = m.high or high > 0.1 and high < 1.2 and high or 0.5
  renamed(m)
  r.at, m.near, m.dirty, m.fade, m.stood = nil, nil, nil, nil, nil
  o:setActive(0)
  setAlpha(o, 0)
  m.step = 'ready'
  depot[#depot + 1] = m
  return true
end
-- The car that can be this wreck: one of its body, asleep, that nobody has touched, farther from you than the wreck is; the farthest. Pure: list: { { rec, m (away), made } ... }.
function M.mate(rec, m, list)
  local best
  for _, e in ipairs(list) do
    local r = e.rec
    if rec.body and r.body == rec.body and r ~= rec and not (r.touched or r.shape) and e.m > math.max(M.TRADE_FROM, m + 150) and (not best or e.m > best.m) then best = e end
  end
  return best
end
-- ... and is it from now on. The one it was stays written down, and gets a car again when you come near it.
local function hand(m, rec, d)
  local old = m.rec
  if not cx.cars.hand or not cx.cars.hand(m.vid, rec) then return false end
  made[old.id], made[rec.id], m.rec = nil, m, rec
  local id, vid = rec.body, rec.vid
  for _, k in ipairs({ 'parts', 'config', 'gone', 'skin' }) do rec[k] = deepcopy(old[k]) end
  rec.body, rec.vid, rec.at = id, vid, nil
  m.near, m.dirty, m.said = nil, nil, nil
  carry(m)
  if cx.cars.paint then cx.cars.paint(rec) end
  note({ what = 'hand', id = rec.id, was = old.id, d = d, v = speed })
  return true
end
-- No car there is can be this one (e), and nobody has met it yet: then it becomes one there is a car for: the farthest that sleeps and has no like of it near that place. list: M.mate's.
function M.recastTo(rec, m, list, all)
  local best
  for _, e in ipairs(list) do
    local r = e.rec
    if r.body and r ~= rec and not (r.touched or r.shape or r.rare) and (r.state == 'laidup') == (rec.state == 'laidup') and e.m > math.max(M.TRADE_FROM, m + 150) and (not best or e.m > best.m) then
      local ok = true
      for _, o in pairs(all) do if o ~= rec and o ~= r and o.body == r.body and dist2(o.place, rec.place) < M.SAME_M ^ 2 then ok = false break end end
      if ok then best = e end
    end
  end
  return best
end
local function recast(e, list)
  if e.rec.place.kind == 'barn' or not M.unmet(e.rec, state) then return false end
  local b = M.recastTo(e.rec, e.d, list, state.wrecks)
  if not b then return false end
  local rec, api = e.rec, planet()
  wrecks.as(rec, b.rec)
  rec.paint = wrecks.colour(rec.year, wrecks.dice((cx.trip() or {}).seed or 1, 'coat' .. rec.id))
  for id, f in pairs(state.finds) do if f.by == rec.id and not things[id] then state.finds[id] = nil end end
  local F = {}
  M.furnish((cx.trip() or {}).seed or 1, rec.place.site, rec.place, rec, { share = tonumber(how.finds) or 1, gear = gearThere(), level = getCurrentLevelIdentifier(), mem = cx.mem and cx.mem() or nil }, F)
  for _, f in ipairs(F) do state.finds[f.id] = api and earth.stamp(f, api) or f end
  return hand(b.made, rec, e.d)
end
-- One of it stands where a planned one (e) was to stand, in its stead, with things of its own by it; with none left, one you've gone by. True: done.
local function fromDepot(e, pos, moving)
  local m
  local at
  for i, d in ipairs(depot) do
    -- (in a barn rather one that was put there than one that hit something)
    if d.step == 'ready' and obj(d.vid) and obj(d.vid).setClusterPosRelRot and (not at or e.rec.place.kind == 'barn' and depot[at].rec.state == 'crashed' and d.rec.state ~= 'crashed') then at = i end
  end
  if at then m = table.remove(depot, at) end
  m = m or moving and again(pos)
  if m then
    local old, rec, api = e.rec, m.rec, planet()
    local p = old.place
    state.wrecks[old.id] = nil
    for id, f in pairs(state.finds) do if f.by == old.id and not things[id] then state.finds[id] = nil end end
    M.move(rec, p, { finds = {} })
    state.wrecks[rec.id] = rec
    local F = {}
    M.furnish((cx.trip() or {}).seed or 1, p.site, p, rec, { share = tonumber(how.finds) or 1, gear = gearThere(), level = 'beamng_earth', mem = cx.mem and cx.mem() or nil }, F)
    for _, f in ipairs(F) do state.finds[f.id] = api and earth.stamp(f, api) or f end
    made[rec.id] = m
    carry(m)
    if cx.cars.paint then cx.cars.paint(rec) end
    note({ what = 'depot', id = rec.id, d = e.d, v = speed })
    return true
  end
  return false
end

-- Does the player know this one: seen, spoken of, or had their hands on it?
local function known(rec) return state.seen[rec.id] ~= nil or rec.met == true or rec.touched == true or rec.shape ~= nil end

-- (with others: one that somebody stands by, or you do, is there for you too, before your eyes if it must be: the other has it under their hands)
M.FRIEND_M = 15             -- m from a thing that lies about: the same
M.MATE_M = 45               -- m from a wreck: whoever is so near stands by it
local mates = {}                   -- where the others are, this look
M.ON_THE_WAY_S = 12         -- s between two made while you drive, on the planet: what stands ahead there is known for some 300 m only, and it must be there
local function wantedNow(rec, p, d)
  if not cx.commons.on() or d > M.SHOW_M + 80 then return false end
  if planet() and speed >= M.CRAWL and d > 110 and makeT > M.ON_THE_WAY_S then return true end
  if d > M.SHOW_M then return false end
  if d < M.MATE_M and speed < M.CRAWL then return true end
  for _, q in ipairs(mates) do if (q - p):length() < M.MATE_M then return true end end
  return false
end

local function wrecksStep(pos, cam, fwd, dt)
  if country.carrying() then return true end
  if #depot > 0 then depotStep(dt) end
  local list, out, all = {}, 0, 0
  for id, m in pairs(made) do
    if not obj(m.vid) then made[id] = nil m.rec.vid = nil
    else
      all = all + 1
      if m.step == 'out' then out = out + 1 end
    end
  end
  for id, rec in pairs(state.wrecks) do
    if not rec.broken or rec.broken < 3 then
      local p = made[id] and made[id].step == 'out' and obj(made[id].vid):getPosition() or atOf(rec)
      list[#list + 1] = { d = (vec3(p) - pos):length(), rec = rec, p = vec3(p) }
    end
  end
  if M.dev.force then                                    -- (a test wants this one, wherever it is)
    for _, e in ipairs(list) do if e.rec.id == M.dev.force then e.d, e.p = 31, cam - fwd * 40 end end
  end
  table.sort(list, function(a, b) return a.d < b.d end)
  local free, wantMake = freeGb(), nil
  mates = cx.commons.on() and cx.others and cx.others() or {}
  local cars = standing()
  for _, e in ipairs(list) do
    local m = made[e.rec.id]
    if not cx.commons.on() and e.d < M.MAKE_M and not (m and m.step == 'out') and M.mayGo(e.rec, state) and taken(e.rec, cars) then elsewhere(e.rec, pos, cars) return end
  end
  local room = M.room(free + all * M.WRECK_GB)           -- (what these take counts as free, or they'd push each other out)
  -- nobody has met these: they're in reserve; the farthest that sleeps goes first when there are too many
  local reserve, last, busy, has, asleep = 0, nil, false, {}, {}
  for i, e in ipairs(list) do
    local m = made[e.rec.id]
    if m and e.rec.body then has[e.rec.body] = true end
    if m and m.step == 'ready' then
      asleep[#asleep + 1] = { rec = e.rec, m = e.d, made = m }
      last, e.unmet = i, M.unmet(e.rec, state)
      if e.unmet then reserve = reserve + 1 end
    elseif m and m.step ~= 'out' then busy = true end
  end
  local wantTrade, wantFirst, wantHand, wantYours
  local show, hide = M.SHOW_M, M.HIDE_M
  if planet() then show, hide = M.EARTH_M[1], M.EARTH_M[2] end
  -- (in the dark on the planet: the nearest few, those you know, and the rest is spares)
  local enough = 0
  for _ in pairs(made) do enough = enough + 1 end
  enough = planet() ~= nil and black() and enough >= M.SEEN_FIRST
  for i, e in ipairs(list) do
    local m = made[e.rec.id]
    if m and m.step == 'moving' then
      m.t = m.t + dt
      if m.t > 0.15 then putThere(m) end
    elseif m and m.step == 'making' then
      m.t = m.t + dt
      if not m.dressed then dress(m)
      elseif m.t > M.SETTLE_S then
        local o = obj(m.vid)
        if e.rec.other and versions.verdict(e.rec.model) ~= true then
          if standsWell(m) then versions.verdict(e.rec.model, true)
          else
            made[e.rec.id] = nil
            cx.cars.remove(e.rec)
            replace(e.rec)
            return true
          end
        end
        m.stood = vec3(o:getPosition())
        m.step = 'ready'
        o:setActive(0)
        setAlpha(o, 1)
      end
    elseif m and m.step == 'ready' and planet() and e.d < M.HIDE_M + 80 and astray(m, e.rec) then
      -- (as it was made, on its place: set there again; one somebody has had his hands on: made anew from what's written)
      if e.rec.touched or e.rec.shape or e.rec.at and (vec3(e.rec.at.x, e.rec.at.y, 0) - vec3(e.rec.place.x, e.rec.place.y, 0)):length() > 1.5 then unmake(e.rec.id)
      elseif grounded(e.rec) then e.rec.at = nil carry(m) end
    elseif m and m.step == 'ready' then
      local now = wantedNow(e.rec, e.p, e.d)
      if (e.d < show and (e.d > M.NEVER_M or byYou(e.rec, pos, m.vid)) and (out < M.OUT or M.dev.force == e.rec.id) and (black() or e.d > M.FAR_M or not inView(e.p + vec3(0, 0, 0.9), cam, fwd, 2.6))
        or now and not M.meet(footOf(e.rec), { x = pos.x, y = pos.y, z = pos.z, dx = 1, dy = 0, l = 0.4, w = 0.4 }, 0.15)) and freeFor(e.rec, m.vid) then
        local before = not black() and inView(e.p + vec3(0, 0, 0.9), cam, fwd, 2.6)
        if before then setAlpha(obj(m.vid), 0) m.fade = 0 end
        obj(m.vid):setActive(1)
        m.step, out = 'out', out + 1
        if e.rec.note == nil then e.rec.note = noteFor(e.rec) end
        note({ what = 'show', id = e.rec.id, d = e.d, seen = before, v = speed })
      -- (one whose car can be another wreck's is kept, as long as there's memory)
      elseif e.d > M.DROP_M and not e.unmet and not e.rec.body or i == last and all + #depot > room + 2 then unmake(e.rec.id) end
    elseif m and m.step == 'out' then
      if e.d < M.HANDS_M + 1.5 and speed < M.CRAWL and not occupied(m.vid) then m.near = true
      elseif m.near and e.d > 25 then m.near, m.dirty = nil, m.dirty or 0 end
      if m.dirty and not cx.cars.busy(m.vid) then
        m.dirty = m.dirty - dt
        if m.dirty <= 0 then
          m.dirty = nil
          e.rec.touched, e.rec.body = true, nil          -- (no other wreck can be this car any more)
          pcall(cx.cars.read, m.vid, function(rec)
            local api = planet()
            if rec and rec.at and api then earth.stamp(rec.at, api) end
            if m.vid and obj(m.vid) then m.stood = vec3(obj(m.vid):getPosition()) end
            if cx.touch then cx.touch() end
          end)
        end
      end
      if e.d > hide and not occupied(m.vid) and not m.dirty and not cx.cars.busy(m.vid) and (planet() or e.d > 1.5 * hide or not inView(e.p + vec3(0, 0, 0.9), cam, fwd, 2.6)) then
        noteAt(m)
        obj(m.vid):setActive(0)
        if m.fade then m.fade = nil setAlpha(obj(m.vid), 1) end
        m.step = 'ready'
        note({ what = 'hide', id = e.rec.id, d = e.d, seen = inView(e.p + vec3(0, 0, 0.9), cam, fwd, 2.6), v = speed })
      end
      if e.d < M.BOOT_M and e.rec.boot then
        -- (what's in its boot: its own, by its record: career.lua's cars have theirs so too)
        local p = cx.P()
        p.cars = type(p.cars) == 'table' and p.cars or {}
        if #e.rec.boot > 0 and not p.cars[e.rec.id] then
          local t = {}
          for i, rec in ipairs(e.rec.boot) do
            if cx.commons.on() then rec.tid = 'b:' .. e.rec.id .. ':' .. (rec.n or i) rec.n = nil end
            if not (rec.tid and cx.commons.note(rec.tid)) then t[#t + 1] = { kind = 'gear', rec = rec } end
          end
          p.cars[e.rec.id] = { name = e.rec.full or e.rec.name, things = t }
        end
        e.rec.boot = nil
      end
      if not e.rec.met and e.d < M.GLIMPSE_M and inView(e.p + vec3(0, 0, 0.9), cam, fwd, 2.6) then e.rec.met, dry = true, 0 end
      if not state.seen[e.rec.id] and e.d < M.SEEN_M and (e.d < 25 or inView(e.p + vec3(0, 0, 0.9), cam, fwd, 2.6)) then
        state.seen[e.rec.id], state.heard[e.rec.id] = math.floor(cx.clock()), nil
        cx.emit('found', { kind = e.rec.place.kind, id = e.rec.place.id }, e.rec)
      end
    elseif not m and free > M.KEEP_GB and wantedNow(e.rec, e.p, e.d) then
      e.now = true
      local mate = not wantHand and M.mate(e.rec, e.d, asleep)
      if mate and freeFor(e.rec) and grounded(e.rec) then wantHand = { e = e, m = mate.made }
      elseif not wantHand and not wantYours and freeFor(e.rec) and grounded(e.rec) then wantMake, wantYours = e, true end
    elseif not m and (e.d > M.NEVER_M or byYou(e.rec, pos)) and (speed < M.CRAWL or e.d > speed * M.COMES_S) and not stranded.going() and (e.d < M.MAKE_M or black() and not planet() and M.unmet(e.rec, state)) then      -- (in the dark at the beginning: farther ones too, for the reserve)
      -- (the car is there already, somewhere far off, as another wreck)
      local soon = e.d < math.min(M.TRADE_M, M.soon(speed))
      local mate = not wantHand and soon and M.mate(e.rec, e.d, asleep)
      if mate and freeFor(e.rec) and grounded(e.rec) and (e.d > 60 or not inView(e.p + vec3(0, 0, 0.9), cam, fwd, 2.6)) then wantHand = { e = e, m = mate.made } end
      -- (one you've had your hands on, or that a note tells of (rec.must), is made in time wherever you come from: it must be there, with what you left in it, room or no room, and at the price of one hitch)
      local yours = (e.rec.touched or e.rec.shape or e.rec.must) and e.d < M.TRADE_M
      -- (else made while you drive is only one you know of, and only if no car can be it. One before your eyes, or on whose place a car stands now, can wait: it must not keep the others from being made.)
      if (not wantMake or yours and not wantYours) and (not enough or known(e.rec) and e.d < M.KNOWN_M) and (yours or (not has[e.rec.body or ''] or e.d < M.MUST_M and not mate) and (black() or speed < M.CRAWL or e.rec.met or state.seen[e.rec.id])
        and i <= (black() and 1e9 or room) and all + #depot <= room) and free > M.KEEP_GB and (black() or e.d > 60 or not inView(e.p + vec3(0, 0, 0.9), cam, fwd, 2.6)) and freeFor(e.rec) and grounded(e.rec) then
        wantMake, wantYours = e, yours or wantYours
      end
      if not wantFirst and free > M.KEEP_GB and (black() or speed < M.CRAWL) and (e.rec.rare or e.rec.wanted) and grounded(e.rec) then wantFirst = e end
      if not wantTrade and soon and M.unmet(e.rec, state) then wantTrade = e end
    end
  end
  -- (with others none changes its place or its kind: what's written down is what everybody sees)
  if cx.commons.on() then wantTrade = nil end
  if wantHand and not busy and hand(wantHand.m, wantHand.e.rec, wantHand.e.d) then return true end
  -- (the planet: one that has no place yet)
  if planet() and wantTrade and not busy and freeFor(wantTrade.rec) and fromDepot(wantTrade, pos, speed > M.SLOW) then return true end
  if wantTrade and not busy and not planet() and freeFor(wantTrade.rec) and recast(wantTrade, asleep) then return true end
  -- the next one on your way isn't made: one of the reserve, far off, takes its place, and it that one's
  if wantTrade and not busy and freeFor(wantTrade.rec) then
    for i = #list, 1, -1 do
      local e = list[i]
      local m = made[e.rec.id]
      if e.unmet and m and m.step == 'ready' and e.d > math.max(M.TRADE_FROM, wantTrade.d + 150) and e.rec.place.kind == wantTrade.rec.place.kind and obj(m.vid).setClusterPosRelRot then
        local z, api = e.rec.place.z, planet()
        M.trade(wantTrade.rec, e.rec, state, api and function(f) earth.stamp(f, api) end or nil)
        carry(m, z)
        note({ what = 'trade', id = e.rec.id, d = wantTrade.d, v = speed })
        return true
      end
    end
  end
  paceT = paceT + dt
  if not cx.commons.on() and dry > M.DRY_M and speed > M.CRAWL and not busy and paceT > M.PACE_S and reserve > 0 then
    paceT = 0
    local on, why = onYourRoad(list, pos)
    M.dev.pace = why
    if on then return true end
  end
  -- (enough in reserve: a new one only when it's near)
  if wantMake and not wantYours and not black() and reserve >= M.RESERVE and wantMake.d > M.MUST_M then wantMake = nil end
  -- (the planet: one that sleeps can be it when you come near)
  if planet() and wantMake and not wantYours and not black() and (M.unmet(wantMake.rec, state) or wantMake.d > M.MUST_M) and depotReady() + #asleep > 1 then wantMake = nil end
  -- (one that can't change places, and is worth it: before the others, and near by even on the move, once)
  if planet() and not cx.commons.on() and #depot < (black() and M.spares(all) or M.SPARES) and (black() or all + #depot < M.FEW) and free > M.KEEP_GB and all + #depot < room + 2 and not (wantFirst and wantFirst.d < M.MUST_M) then
    local steady = 0
    for _, m in pairs(made) do if m.step ~= 'making' and m.step ~= 'moving' or black() then steady = steady + 1 end end
    if (not wantMake or black() and steady >= M.SEEN_FIRST and not known(wantMake.rec)) and makeT + dt > (black() and 0 or M.patience(speed, false, cx.menuOpen and cx.menuOpen(), calm)) and stock(pos, cam, fwd) then
      makeT = 0
      return true
    end
  end
  if planet() and wantMake and not wantYours then
    -- (in the dark the nearest few and the spares are enough; and no more than there's room for, or each new one sends another away)
    local steady = 0
    for _ in pairs(made) do steady = steady + 1 end
    if black() and steady >= M.SEEN_FIRST and not (known(wantMake.rec) and wantMake.d < M.KNOWN_M) or all + #depot > room then wantMake = nil end
  end
  local must = wantFirst and wantFirst.d < M.MUST_M
  if wantFirst and not wantYours and (must or reserve >= 1) then wantMake = wantFirst end
  makeT = makeT + dt
  if wantMake and makeT > (black() and 0 or wantYours and M.REST_S or M.patience(speed, must or reserve == 0 and dry > M.DRY_M, cx.menuOpen and cx.menuOpen(), calm)) and (black() or wantMake.now or wantMake.d > 60 or not inView(wantMake.p + vec3(0, 0, 0.9), cam, fwd, 2.6))
    and freeFor(wantMake.rec) then
    makeT = 0
    make(wantMake.rec, wantMake.d)
    return true
  end
end

-- The workshop's way to make a unit that lies about a thing (nil: it has none yet): fn(unit, model, cond, seed) -> its record.
local function loose()
  local w = cx.area('workshop')
  return w and w.loose or nil
end

-- The place of the wreck a find lies by, or nil.
local function f_place(f)
  local w = f.by and state.wrecks[f.by]
  return w and w.place or nil
end

-- The models of the cars that are in the world now, asleep or not (and yours): their files are read already.
local function modelsHere()
  local has, out = {}, {}
  local function add(m) if m and wrecks.def(m) and not has[m] then has[m] = true out[#out + 1] = m end end
  for _, m in pairs(made) do add(m.rec.model) end
  for _, m in ipairs(depot) do add(m.rec.model) end
  add((ownCar() or {}).model)
  table.sort(out)
  return out
end

-- A loose part (t, of a find f) that's only named in the plan, off a model nobody has met: off one of those here, or nil: it stays what it is. It does if it's one you look for (looked: a set of models), one of a
-- wreck by it, or something special. Pure: read: the models whose files were read already.
function M.offOneHere(f, t, here, read, looked, r)
  if t.kind ~= 'part' or f.by or f.wanted or t.kg or t.put or t.piece or t.tells or not t.model or read[t.model] or looked[t.model] or #here < M.MODELS_LEAST then return nil end
  for _, m in ipairs(here) do if m == t.model then return nil end end
  local n = { kind = 'part', unit = t.unit, place = t.place, cond = t.cond, model = here[1 + math.floor(r() * #here)] }
  finds.version(n, r)
  return n
end
local readModels = {}

local function findsStep(pos, cam, fwd)
  local cars = standing()
  -- (a car stands on it: it waits, or it would come up on the roof)
  local function underCar(f)
    for _, b in ipairs(cars) do if M.meet({ x = f.x, y = f.y, z = f.z, dx = 1, dy = 0, l = 0.3, w = 0.3 }, b, 0.2) then return true end end
    return false
  end
  -- (with others: one a friend stands by is there for you too, before your eyes if it must be: they have it under their hands)
  local friends = cx.commons.on() and cx.others and cx.others() or {}
  local function friendAt(f)
    for _, q in ipairs(friends) do if (q.x - f.x) ^ 2 + (q.y - f.y) ^ 2 < M.FRIEND_M ^ 2 then return true end end
    return false
  end
  local items, n, best, bestD = cx.items, 0, nil, nil
  local all = items.all()
  for id, vid in pairs(things) do
    local it = all[vid]
    if not it then
      -- (gone, and not by us: into the bag, the debender, a car)
      things[id] = nil
      if state.finds[id] then
        profile.finds[state.finds[id].thing.key or ''] = nil
        cx.emit('found', state.finds[id].site, state.finds[id].thing)
        state.had[state.finds[id].site or ''] = true
        if cx.commons.on() then cx.commons.took('t:' .. id, { kind = 'gear', rec = state.finds[id].thing }) end
        state.finds[id], state.taken = nil, (state.taken or 0) + 1
      end
    else
      n = n + 1
      local f = items.frame(vid)
      if f and (f.centre - pos):length() > M.ITEM_OFF_M then
        state.finds[id].x, state.finds[id].y, state.finds[id].z, state.finds[id].feel = f.centre.x, f.centre.y, f.centre.z - 0.1, nil
        if planet() then earth.stamp(state.finds[id], planet()) end
        profile.finds[state.finds[id].thing.key or ''] = nil
        things[id], state.finds[id].out = nil, nil
        items.remove(vid)
        n = n - 1
      end
    end
  end
  if n >= M.ITEMS then return end
  for id, f in pairs(state.finds) do
    if not things[id] and not f.bad and (f.thing.kind ~= 'part' or f.thing.kg or loose()) then
      local d = math.sqrt((f.x - pos.x) ^ 2 + (f.y - pos.y) ^ 2 + (f.z - pos.z) ^ 2)
      if d < M.ITEM_M and (speed < M.ITEM_V or f.thing.id == 'triangle') and (not bestD or d < bestD) and not underCar(f) and not (f.by and state.wrecks[f.by] and not made[f.by])
        and (d > 60 or not inView(vec3(f.x, f.y, f.z + 0.3), cam, fwd, 0.3) or friendAt(f)) then best, bestD = f, d end
    end
  end
  if not best or not items.canSpawn() then return end
  local z = best.z
  if best.feel then
    -- (planned without a look at the ground: there, or somewhere near where it stands; else on the other side of its car, if that isn't the road)
    z = nil
    local car, tries = f_place(best), { { best.x, best.y } }
    if car then
      local right = (best.x - car.x) * car.dy - (best.y - car.y) * car.dx
      tries[2] = { best.x - 2 * right * car.dy, best.y + 2 * right * car.dx, true }
    end
    for _, at in ipairs(tries) do
      for k = 0, z and -1 or 16 do
        local a, far = k * 2.4, 0.42 * math.sqrt(k)
        local x, y = at[1] + math.cos(a) * far, at[2] + math.sin(a) * far
        local g = spots.level(x, y, best.z + 1.8)
        -- (not out on the road, where the next car would have it: but a triangle)
        if g and math.abs(g - best.z) < 2.2 and (best.thing.id == 'triangle' or (spots.roadAt(x, y, g) or 9) > (at[3] and 0.4 or -0.3)) then best.x, best.y, best.z, z = x, y, g, g break end
      end
    end
    if not z then best.bad = true return end
    best.feel = nil
  end
  local t = best.thing
  if t.kind == 'part' and not t.kg then                  -- (only named in the plan: made now)
    if not versions.there(t.model) then state.finds[best.id] = nil return end
    local function whole(p)
      finds.settle(p, true)
      -- (off which version, and what was put on it: said in the plan; a road from before that was: any)
      return pcall(loose(), p.unit or p.place, p.model, p.cond, (p.config or p.put) and { config = p.config, parts = p.put, piece = p.piece ~= nil or nil } or nil)
    end
    local looked, w = {}, package.loaded['beamngFishing/trip/wanted']
    for _, e in ipairs(w and w.list and w.list() or {}) do looked[e.model or ''] = true end
    local other = M.offOneHere(best, t, modelsHere(), readModels, looked, wrecks.dice((cx.trip() or {}).seed or 1, 'off' .. best.id))
    local ok, rec
    if other then ok, rec = whole(other) end
    if not ok or type(rec) ~= 'table' then
      ok, rec = whole(t)
      readModels[t.model or ''] = true
    end
    if not ok or type(rec) ~= 'table' then best.bad = true return end
    best.thing = rec
    t = rec
  end
  t.key, t.find = 'find:' .. best.id, best.id
  t.tid = cx.commons.on() and 't:' .. best.id or nil
  local fine, vid = pcall(items.spawn, items.kindOf(t), t, vec3(best.x, best.y, z + 0.06), vec3(best.dx, best.dy, 0))
  if not fine or not vid then
    best.bad = true
    if log then log('W', 'beamngFishing', 'a find could not be put down: ' .. tostring(t.id or t.unit) .. ' ' .. tostring(vid)) end
    return
  end
  things[best.id], best.out = vid, true
  profile.finds[t.key] = t
  note({ what = 'thing', id = t.id or t.unit, d = bestD, seen = inView(vec3(best.x, best.y, best.z + 0.3), cam, fwd, 0.3), v = speed })
  return true
end

-- What you hold is yours from now on: a thing of the bag's, like any other you set down.
local function adoptHeld()
  local vid = cx.items.carried()
  local it = vid and cx.items.get(vid)
  local id = it and type(it.data) == 'table' and it.data.find
  if not (id and things[id] == vid) then return end
  local p, t = cx.P(), it.data
  profile.finds[t.key or ''] = nil
  p.dropSeq = (tonumber(p.dropSeq) or 0) + 1
  t.key, t.find = p.dropSeq, nil
  p.dropped[#p.dropped + 1] = t
  local f = state.finds[id]
  cx.commons.took('t:' .. id, { kind = 'gear', rec = t })
  state.had[f and f.site or ''] = true
  things[id], state.finds[id], state.taken = nil, nil, (state.taken or 0) + 1
  cx.emit('found', f and f.site, t)
end

-- What a wreck has on it that's looked for (wanted.lua's inCar), kept: a tree is read once.
local inIt = {}

------------------------------------------------------------------------------------------
-- an area of trip mode

function M.setup(c)
  cx = c
  c.commons = c.commons or require('beamngFishing/trip/commons')      -- (alone, and in the tests: it does nothing)
  spots.water = function(x, y)
    local ok, s = pcall(cx.water.surfaceAt, { x = x, y = y })
    return ok and s and s.z or nil
  end
  spots.house, spots.tree = country.house, country.tree
  field.setup(c)
  stranded.setup(c, { state = function() return state end, planet = planet, stamp = function(o) return planet() and earth.stamp(o, planet()) or o end, standing = standing,
    freeAt = function(p)
      local foot = { x = p.x, y = p.y, z = p.z, dx = p.dx, dy = p.dy, l = 2.6, w = 1.1 }
      for _, b in ipairs(standing()) do if M.meet(foot, b, M.ROUND_M) then return false end end
      return M.free(p, 9)
    end })
  scraps.setup(c, { state = function() return state end, made = function()
    local noted = stranded.noted()                       -- (and your own car, left behind: somebody was there)
    if #noted == 0 then return made end
    local all = {}
    for _, m in pairs(made) do all[#all + 1] = m end
    for _, m in ipairs(noted) do all[#all + 1] = m end
    return all
  end, hear = function(id, unit)
    if state.wrecks[id] and not state.seen[id] then state.heard[id] = unit or true end
  end })
  drawer = { kinds = {}, draw = function(keep, _, dt) M.draw(keep, dt) end }
  c.on('adopted', function(rec) M.adopt(rec) end)
  -- (somebody worked on a wreck: it's written down as it is now, before it is ever put away)
  local function touched(vid)
    for _, m in pairs(made) do if m.vid == vid then m.dirty = M.READ_S end end
  end
  for _, e in ipairs({ 'carRebuilt', 'stitched', 'fluid' }) do c.on(e, touched) end
  -- (a part off a wreck: the others hear of it; one put on it again too)
  c.on('unitOff', function(vid, unit, rec)
    if not cx.commons.on() then return end
    for id, m in pairs(made) do if m.vid == vid and state.wrecks[id] then cx.commons.took('p:' .. id .. ':' .. tostring(unit), { kind = 'gear', rec = rec }) end end
  end)
  c.on('unitOn', function(vid, unit)
    if not cx.commons.on() then return end
    for id, m in pairs(made) do if m.vid == vid and state.wrecks[id] and cx.commons.note('p:' .. id .. ':' .. tostring(unit)) then cx.commons.put('p:' .. id .. ':' .. tostring(unit), false) end end
  end)
  local function wheel(vid, unit)
    touched(vid)
    local w = tostring(unit):match('^wheel_(%u%u)$')
    for _, m in pairs(made) do
      if m.vid == vid and w and m.rec.dress then
        local flat = {}
        for _, x in ipairs(m.rec.dress.flat or {}) do if x ~= w then flat[#flat + 1] = x end end
        m.rec.dress.flat = flat
      end
    end
  end
  c.on('wanted', function() inIt = {} end)
  c.on('tyre', function(vid, n) wheel(vid, 'wheel_' .. tostring(n)) end)      -- (pumped up: it isn't flat again the next time it's made)
  c.on('unitOff', wheel)
  c.on('unitOn', wheel)
end

-- The crows: on some of the wrecks that are out, on their highest points (the roof, a raised bonnet's edge) and the ground beside.
local function seats(o, r)
  local base, top, tops = o:getPosition(), -1e9, {}
  local n = o:getNodeCount()
  for i = 0, n - 1, 2 do
    local p = o:getNodePosition(i)
    top = math.max(top, p.z)
    tops[#tops + 1] = p
  end
  local out = {}
  table.sort(tops, function(a, b) return a.z > b.z end)
  for _, p in ipairs(tops) do
    if p.z < top - 0.5 or #out >= 3 then break end
    local ok = true
    for _, q in ipairs(out) do ok = ok and (q.x - base.x - p.x) ^ 2 + (q.y - base.y - p.y) ^ 2 > 0.3 end
    if ok then out[#out + 1] = { x = base.x + p.x, y = base.y + p.y, z = base.z + p.z } end
  end
  for i = 1, 2 do
    local a, far = r() * 2 * math.pi, r(2.6, 3.8)
    local x, y = base.x + math.cos(a) * far, base.y + math.sin(a) * far
    local g = spots.level(x, y, base.z + 2)
    if g then out[#out + 1] = { x = x, y = y, z = g } end
  end
  return out
end

local function crowsStep(dt, pl)
  for id, m in pairs(made) do
    if m.step == 'out' and flocks[id] == nil then
      local r = wrecks.dice(m.rec.seed or 1, 'crows')
      flocks[id] = false
      local hour = cx.hour and cx.hour() or 12
      if r() < (M.CROWS[m.rec.state] or 0) and not (m.rec.place or {}).inside and hour > 5.5 and hour < 20.5 and cx.rain() < 0.3 then
        local s = seats(obj(m.vid), r)
        if #s >= 2 then flocks[id] = crows.new(s, obj(m.vid):getPosition(), math.random) end
      end
    elseif m.step ~= 'out' then flocks[id] = nil end
  end
  for id, f in pairs(flocks) do
    if not made[id] then flocks[id] = nil
    elseif f then
      crows.step(f, dt, { x = pl.pos.x, y = pl.pos.y, car = not pl.walking }, math.random)
      for _, e in ipairs(crows.takeEvents(f)) do
        local at = vec3(e.x, e.y, e.z)
        if e.kind == 'caw' then cx.sfx.call(e.long and 'caw' or 'caw2', at, 0.75 * e.loud, (e.voice or 1) * (0.97 + 0.06 * math.random()), e.near and 8 or 14, e.near and 150 or 260, 2.2)
        else cx.sfx.call('wings', at, 0.7 * e.loud, 0.95 + 0.1 * math.random(), 5, 60, 1.5) end
      end
      if crows.gone(f) then flocks[id] = false end
    end
  end
end

-- Every drawn frame: the crows, the signs (keep: the models' keys).
function M.draw(keep, dt)
  if not state then return end
  field.draw(keep, state)
  scraps.draw(keep)
  local eye = core_camera.getPosition()
  for id, f in pairs(flocks) do
    for i, b in ipairs(f and f.birds or {}) do
      local pos = vec3(b.x, b.y, b.z)
      if (pos - eye):length() < 220 then
        local fwd, key = vec3(math.cos(b.h), math.sin(b.h), 0), 'crow' .. id .. '_' .. i
        if b.doing ~= 'fly' then
          keep[key] = true
          cx.visuals.place(key, 'crow_sit', { pos = pos + vec3(0, 0, 0.10 * math.sin(math.pi * b.hop)), fwd = fwd, up = vec3(0, 0, 1) }, 1)
        else
          local side = fwd:cross(vec3(0, 0, 1))
          local up = (vec3(0, 0, 1) + side * math.tan(-b.roll)):normalized()
          local nose = (fwd + up * math.max(-0.3, math.min(0.35, b.vz * 0.09))):normalized()
          side = nose:cross(up):normalized()
          local w = crows.wing(b)
          keep[key .. 'b'], keep[key .. 'l'], keep[key .. 'r'] = true, true, true
          cx.visuals.place(key .. 'b', 'crow_fly', { pos = pos, fwd = nose, up = up }, 1)
          local c, s = math.cos(w), math.sin(w)
          -- (each wing turns at its shoulder: its up tilts in as it rises)
          cx.visuals.place(key .. 'l', 'crow_wing_l', { pos = pos + side * 0.035 + nose * 0.05 + up * 0.012, fwd = nose, up = up * c - side * s }, 1)
          cx.visuals.place(key .. 'r', 'crow_wing_r', { pos = pos - side * 0.035 + nose * 0.05 + up * 0.012, fwd = nose, up = up * c + side * s }, 1)
        end
      end
    end
  end
end

function M.hud(s) if state then field.hud(s) scraps.hud(s) end end

-- How bad it is for electronics where you are: 0..1 as you feel it, 0..1 as it's heard (from farther off). For a radio, say.
function M.noise() return field.state().k, field.state().loud end

------------------------------------------------------------------------------------------
-- with others (commons.lua says what comes and goes)

-- What the server's notes say, into a road's own books: the plan, less what is taken since. What this game knows of a wreck itself (its dents, where it was towed to) stays.
function M.fill(s, list, level)
  list = list or cx.commons.all()
  if not (list.plan and list.plan.v.done) and level ~= 'beamng_earth' then return false end
  local mine = type(s.wrecks) == 'table' and s.wrecks or {}
  s.wrecks, s.finds, s.fields = {}, {}, {}
  local off = {}
  for k, n in pairs(list) do
    local kind, id = k:match('^(%a+):(.+)$')
    if kind == 'w' and not list['a:' .. id] then
      s.wrecks[id] = mine[id] or deepcopy(n.v)
      for i, t in ipairs(s.wrecks[id].boot or {}) do t.n = t.n or i end
    elseif kind == 'f' and not list['t:' .. id] then s.finds[id] = deepcopy(n.v)
    elseif kind == 'z' then s.fields[id] = deepcopy(n.v)
    elseif kind == 'p' and n.v ~= false then
      local w, unit = id:match('^(.+):([^:]+)$')
      if w then off[#off + 1] = { w, unit } end
    end
  end
  for _, e in ipairs(off) do if s.wrecks[e[1]] then M.without(s.wrecks[e[1]], e[2]) end end
  for id, w in pairs(s.wrecks) do
    local n = list['r:' .. id]
    if n and type(n.v) == 'table' then
      w.touched, w.body, w.fluids = true, nil, deepcopy(n.v.fluids) or w.fluids
      if type(n.v.at) == 'table' and not (w.at and dist2(w.at, n.v.at) < M.SHIFT_M ^ 2) then w.at, w.shape = deepcopy(n.v.at), nil w.at.shaped = nil end
    end
  end
  if level ~= 'beamng_earth' then s.planned, s.bodies = level, true end
  return true
end

-- A wreck's record without a unit (units.lua's), or a small part (pieces.lua's: which slots that empties is asked of the car's parts tree when it's made).
function M.without(rec, unit)
  local k = units.byId[unit] and 'off' or 'bare'
  rec[k] = type(rec[k]) == 'table' and rec[k] or {}
  for _, u in ipairs(rec[k]) do if u == unit then return end end
  rec[k][#rec[k] + 1] = unit
  rec.touched, rec.body = true, nil
  if rec.units then rec.units[unit] = nil end
end

-- The road's books, once it's planned (nil: not yet).
function M.shared() return state and (planned or planet()) and state or nil end
-- (the planet has no plan of its whole: it's planned site by site, by whoever comes there first)
function M.roaming() return planet() ~= nil end

-- Somebody else has it: a thing that lay about; one out of a boot nobody here has looked into yet; a part off a wreck; the whole wreck.
function M.gone(id)
  local f = state and state.finds[id]
  if not f then return end
  local vid = things[id]
  profile.finds[f.thing.key or ''] = nil
  things[id], state.finds[id] = nil, nil
  if vid then cx.items.remove(vid) end
end
function M.boot(tid)
  local id = tid:match('^b:(.+):%d+$')
  local rec = state and id and state.wrecks[id]
  for i = #(rec and rec.boot or {}), 1, -1 do if 'b:' .. id .. ':' .. (rec.boot[i].n or i) == tid then table.remove(rec.boot, i) end end
end
local vanish = {}                  -- { id, unit }: to come off a wreck that stands here, one after the other
function M.unitGone(id, unit)
  local rec, m = state and state.wrecks[id], made[id]
  if not rec then return end
  if m and m.step == 'out' and obj(m.vid) then vanish[#vanish + 1] = { id = id, unit = unit } return end
  if m then unmake(id) end
  M.without(rec, unit)
end
function M.wreckGone(id)
  if not (state and state.wrecks[id]) then return end
  unmake(id, true)
  state.wrecks[id], state.heard[id] = nil, nil
  local p = cx.P()
  if type(p.cars) == 'table' then p.cars[id] = nil end
end
local function vanishStep()
  local e = vanish[1]
  if not e then return end
  local m, w = made[e.id], cx.area('workshop')
  if not (m and m.step == 'out' and obj(m.vid)) then
    table.remove(vanish, 1)
    M.unitGone(e.id, e.unit)
  elseif w and w.vanish and not cx.cars.busy(m.vid) then
    local went = w.vanish(m.vid, e.unit, function() m.dirty = M.READ_S end)
    if went ~= false then table.remove(vanish, 1) end      -- (false: not now)
  end
end
-- Laid out by somebody else's game: here too.
function M.came(kind, id, v)
  if not M.shared() then return end
  local t = state[({ w = 'wrecks', f = 'finds', z = 'fields' })[kind]]
  if t and not t[id] and not cx.commons.note((kind == 'w' and 'a:' or 't:') .. id) then
    t[id] = deepcopy(v)
    if kind == 'w' then for i, x in ipairs(t[id].boot or {}) do x.n = x.n or i end end
    local api = planet()
    if api then
      earth.fresh(kind == 'w' and t[id].place or t[id], api)
      for _, g in ipairs(kind == 'z' and t[id].signs or {}) do earth.fresh(g, api) g.set = nil end
    end
  end
end
-- The boots of the wrecks that are here: what has gone out of one since the last look, you have taken. noted(tag): somebody's already.
local boots = {}                   -- wreck id -> { [tag] = the thing }
function M.watchBoots(noted)
  if not state then return end
  for id in pairs(boots) do if not made[id] then boots[id] = nil end end
  for id in pairs(made) do
    local car, now = (cx.P().cars or {})[id], {}
    for _, t in ipairs(car and car.things or {}) do
      local tid = t.rec and t.rec.tid
      if type(tid) == 'string' and tid:sub(1, 2) == 'b:' then now[tid] = t end
    end
    for tid, t in pairs(boots[id] or {}) do if not now[tid] and not noted(tid) then cx.commons.took(tid, { kind = 'gear', rec = t.rec }) end end
    boots[id] = now
  end
end

-- What's in a wreck's tank, its battery, where it stands (r:<wreck>): told when somebody here changed it, heard when somebody else did.
M.LEVEL = 0.02                     -- of a full tank: a difference worth telling
M.SHIFT_M = 1.5                    -- m a wreck is elsewhere than was told
local levels, levelT = {}, 0       -- wreck id -> as told last
local function differs(a, b)
  for k, v in pairs(a) do if type(v) == 'number' and math.abs(v - (tonumber(b[k]) or 0)) > M.LEVEL or type(v) ~= 'number' and type(v) ~= 'table' and v ~= b[k] then return true end end
  return false
end
function M.tellWrecks(dt)
  levelT = levelT + dt
  local fl, pl = cx.area('fluids'), cx.player()
  if levelT < 2 or not (state and fl and fl.read and pl) then return end
  levelT = 0
  for id, m in pairs(made) do
    local o = m.step == 'out' and obj(m.vid)
    if o and state.wrecks[id] and not cx.cars.busy(m.vid) then
      local p, was = o:getPosition(), levels[id]
      local lv = fl.read(m.vid)
      if lv and not was then levels[id] = { fluids = lv, at = m.rec.at and { x = m.rec.at.x, y = m.rec.at.y, z = m.rec.at.z } or { x = p.x, y = p.y, z = p.z } }
      elseif lv and (vec3(p) - pl.pos):length() < 8 and (differs(lv, was.fluids) or (vec3(p) - vec3(was.at.x, was.at.y, was.at.z)):length() > M.SHIFT_M and o:getVelocity():length() < 0.3) then
        local at = cx.cars.where(o)
        levels[id] = { fluids = lv, at = at }
        cx.commons.put('r:' .. id, { fluids = lv, at = planet() and earth.stamp(at, planet()) or at })
      end
    end
  end
end
function M.wreckIs(id, v)
  local rec, m = state and state.wrecks[id], made[id]
  if not rec or type(v) ~= 'table' then return end
  local at = type(v.at) == 'table' and deepcopy(v.at) or nil
  if at and planet() then earth.fresh(at, planet()) end
  levels[id] = { fluids = v.fluids or {}, at = at or levels[id] and levels[id].at or rec.at or rec.place }
  rec.fluids = rec.fluids or {}
  for k, x in pairs(v.fluids or {}) do rec.fluids[k] = x end
  rec.touched, rec.body = true, nil
  local moved = at and (vec3(at.x, at.y, at.z) - atOf(rec)):length() > M.SHIFT_M
  if m and obj(m.vid) and not moved then
    local fl = cx.area('fluids')
    if fl and fl.apply then fl.apply(m.vid, v.fluids or {}) end
  elseif moved then
    if m then unmake(id, true) end
    at.shaped, rec.at, rec.shape = nil, at, nil           -- (made again there: its dents are the plan's)
  end
end

-- A wreck that is somebody's now (career.lua): out of these books, the car stays where it is.
function M.adopt(rec)
  if not (state and rec and state.wrecks[rec.id]) then return end
  state.wrecks[rec.id], made[rec.id] = nil, nil
end

function M.start(s, h)
  state, how, planned = s, h or {}, false
  for _, k in ipairs({ 'known', 'wrecks', 'finds', 'seen', 'fields', 'heard', 'hinted', 'trod', 'provide', 'had' }) do state[k] = type(state[k]) == 'table' and state[k] or {} end
  made, things, flocks, lookT, makeT, lastPos, speed, log_ = {}, {}, {}, 0, 0, nil, 0, {}
  dry, paceT, boot, others = M.DRY_M / 2, 0, nil, nil
  boots, vanish, levels = {}, {}, {}
  scraps.forget()
  if cx.hands then cx.hands.register(drawer) cx.hands.looker(scraps) end
  if state.planned == getCurrentLevelIdentifier() then planned = true end
  earth.forget()
  stranded.forget()
  for _, z in pairs(state.fields) do
    local api = planet()
    if api then earth.fresh(z, api) end
    if field.fit((cx.trip() or {}).seed or 1, z) and api then for _, g in ipairs(z.signs) do earth.stamp(g, api) end end
  end
  refresh()
  for _, f in pairs(state.finds) do f.bad, f.out = nil, nil end
  for _, w in pairs(state.wrecks) do w.broken, w.vid = nil, nil end           -- (another session's)
  -- (a mod taken out since: what was its is gone, the road goes on)
  local lost = {}
  for id, w in pairs(state.wrecks) do if not versions.there(w.model) then lost[#lost + 1] = id end end
  for _, id in ipairs(lost) do drop(id, 'there is no such car in this game any more') end
  for id, f in pairs(state.finds) do if f.thing.kind == 'part' and f.thing.model and not versions.there(f.thing.model) then state.finds[id] = nil end end
  -- (a road from before there were bodies: what nobody has met yet becomes the same few cars too; whatever you know of stays as it is)
  if planned and not planet() and not state.bodies then
    local list, seed = {}, (cx.trip() or {}).seed or 1
    for _, w in pairs(state.wrecks) do if w.place.kind ~= 'barn' and M.unmet(w, state) then list[#list + 1] = w end end
    for _, w in ipairs(M.bodies(list, seed, (ownCar() or {}).model)) do
      for id, f in pairs(state.finds) do if f.by == w.id then state.finds[id] = nil end end
      local F = {}
      M.furnish(seed, w.place.site, w.place, w, { share = tonumber(how.finds) or 1, gear = gearThere(), level = getCurrentLevelIdentifier() }, F)
      for _, f in ipairs(F) do state.finds[f.id] = f end
    end
    state.bodies = true
  end
  -- (roads from before 0.3.0-alpha.3: a bait there never was)
  local function real(t) if type(t) == 'table' and t.kind == 'bait' and t.id == 'corn' then t.id = 'bread' end end
  for _, f in pairs(state.finds) do real(f.thing) end
  for _, w in pairs(state.wrecks) do for _, t in ipairs(type(w.boot) == 'table' and w.boot or {}) do real(t) end end
  studied = false
  if cx.water and cx.water.scan then pcall(cx.water.scan, os.clockhp(), true, cx.player() and cx.player().pos or nil) end
end

-- Is there something to do yet that's better done in the dark (mode.lua holds it a few seconds for this)? The map looked over, the nearest wrecks made.
-- What you read meanwhile: the self-test of a machine that has just been switched on (mode.lua's boot shows it). Pure: n: { km (of road), cars (that stand about), seen (of them, by you), days }.
M.BOOT_S = 0.85           -- s between two lines, and s the last one stands
function M.bootLines(n)
  if n.seen > 0 or n.days > 1 then
    return { { 'DAY', tostring(n.days) }, { 'CARS WITH NOBODY IN THEM', string.format('%d, %d SEEN', n.cars, n.seen) }, { 'PEOPLE', 'STILL 0' } }
  end
  return { { 'EYES', 'TWO, NOT A PAIR' }, { 'ROADS', string.format('%d KM', n.km) }, { 'CARS WITH NOBODY IN THEM', tostring(n.cars) }, { 'PEOPLE', '0' }, { 'OWNER', 'NO ANSWER' } }
end
local function booting()
  if not (cx.boot and black()) then return false end
  local now = os.clockhp()
  if not boot then
    local km, cars, seen = 0, 0, 0
    pcall(function()
      local nodes = map.getMap().nodes
      for _, a in pairs(nodes) do for id in pairs(a.links or {}) do if nodes[id] then km = km + (nodes[id].pos - a.pos):length() / 1000 end end end
    end)
    for id in pairs(state.wrecks) do cars, seen = cars + 1, seen + (state.seen[id] and 1 or 0) end
    local log = cx.state and cx.state('career').log
    boot = { lines = M.bootLines({ km = math.floor(km + 0.5), cars = cars, seen = seen, days = log and log.days or 1 }), n = 0, t = 0 }
  end
  if now - boot.t < M.BOOT_S then return true end
  if boot.n >= #boot.lines then return false end
  boot.n, boot.t = boot.n + 1, now
  cx.boot(boot.lines[boot.n][1], boot.lines[boot.n][2])
  return true
end

function M.settling()
  if not state then return false end
  local far = planet()
  if far and not next(state.wrecks) then return country.roads() end       -- (the first places are still looked at; without roads there may be none)
  if not far and not planned then return true end
  local reading = booting()
  -- (a road gone on with right beside a wreck: it's there before the light, or it would only come once you had walked off)
  for id, w in pairs(state.wrecks) do
    local m, pl = made[id], cx.player()
    if pl and not (m and m.step == 'out') and not (w.broken and w.broken >= 3) and (atOf(w) - pl.pos):length() < M.NEVER_M and byYou(w, pl.pos, m and m.vid) and freeGb() > M.KEEP_GB then return true end
  end
  local n, could = 0, 0
  for _ in pairs(made) do n = n + 1 end
  local pl = cx.player()
  for _, w in pairs(state.wrecks) do if pl and not (w.broken and w.broken >= 3) then could = could + 1 end end
  local free = freeGb()
  if far then
    local missing = false                                -- (one you know, near by, that isn't there yet)
    for id, w in pairs(state.wrecks) do
      if pl and not made[id] and known(w) and not (w.broken and w.broken >= 3) and (atOf(w) - pl.pos):length() < M.KNOWN_M and (atOf(w) - pl.pos):length() > M.NEVER_M and freeFor(w) and grounded(w) then missing = true break end
    end
    -- (as many as are kept ready, and at rest: then none has to be made before your eyes)
    local steady = 0
    for _, m in pairs(made) do if m.step == 'ready' or m.step == 'out' then steady = steady + 1 end end
    local streets = #spots.near(cx.player() and cx.player().pos or vec3(0, 0, 0), 420, { roadside = true }) > 0
    return reading or free > M.KEEP_GB and (steady < math.min(M.SEEN_FIRST, could) or streets and not cx.commons.on() and depotReady() < M.spares(n) or missing)
  end
  return reading or free > M.KEEP_GB and n < math.min(M.DARK, could, M.room(free + n * M.WRECK_GB))
end

function M.stop()
  for id in pairs(made) do unmake(id) end
  for _, m in ipairs(depot) do if obj(m.vid) then cx.cars.remove(m.rec) end end
  depot = {}
  for id, vid in pairs(things) do
    if state and state.finds[id] then profile.finds[state.finds[id].thing.key or ''] = nil end
    cx.items.remove(vid)
  end
  if cx.hands then cx.hands.unregister(drawer) cx.hands.unregister(scraps) end
  scraps.forget()
  field.forget()
  stranded.forget()
  made, things, flocks, state = {}, {}, {}, nil
end

function M.save()
  for _, m in pairs(made) do if m.step == 'out' then noteAt(m) end end
end

-- Everything on the level, once it has been looked at.

-- Which other cars of this game are among this road's wrecks: picked by its seed, their parts looked at once (some 50 ms a car, then it's known for good). ms: that long at most now. True: done.
local function pickOthers(ms)
  if not others then
    local skip, seed = {}, (cx.trip() or {}).seed or 1
    for _, m in ipairs(wrecks.MODELS) do skip[m.model] = true end
    wrecks.more = {}
    others = { at = 1, names = versions.others(skip, function(name) return spots.hash(seed, 'other' .. name) end, not cx.commons.on() and (not cx.modCars or cx.modCars())) }      -- (with others no mods' cars: not everybody has them)
  end
  local t0 = os.clockhp()
  while others.names[others.at] and #wrecks.more < M.OTHERS_N and others.at <= M.OTHERS_LOOK do
    local name = others.names[others.at]
    others.at = others.at + 1
    if versions.look(name) then wrecks.more[#wrecks.more + 1] = versions.def(name) end
    if (os.clockhp() - t0) * 1000 > ms then return false end
  end
  return true
end

local function planLevel(pos)
  local share = tonumber(how.finds) or 1
  local W, F, Z = M.plan((cx.trip() or {}).seed or 1, spots.near(pos, 1e6), { level = getCurrentLevelIdentifier(), share = share, gear = gearThere(), from = { x = pos.x, y = pos.y }, own = (ownCar() or {}).model })
  for _, w in ipairs(W) do state.wrecks[w.id] = w end
  for _, f in ipairs(F) do state.finds[f.id] = f end
  for _, z in ipairs(Z) do state.fields[z.id] = z end
  state.planned, state.bodies, planned, studied = getCurrentLevelIdentifier(), true, true, false
end

-- Of a site's new finds (list) those there's room for beside the ones there are (M.CROWD). What lies by a wreck, what somebody looks for and a dangerous place's heart are always kept. Pure.
function M.thin(list, there)
  local out, at = {}, {}
  for _, f in pairs(there) do if f.x then at[#at + 1] = f end end
  for _, f in ipairs(list) do
    local ok = true
    if not (f.by or f.field or f.wanted) then
      for _, c in ipairs(M.CROWD) do
        local n = 0
        for _, g in ipairs(at) do if dist2(f, g) < c[1] ^ 2 then n = n + 1 end end
        ok = ok and n < c[2]
      end
    end
    if ok then out[#out + 1], at[#at + 1] = f, f end
  end
  return out
end

-- On BeamNG.Earth: what came in sight, site by site.
local function planSites(ready, pos)
  local there = {}
  local _, lon = planet().toGeo(pos.x, pos.y, pos.z)
  local side = lon and wrecks.side(lon) or nil
  for _, w in pairs(state.wrecks) do there[#there + 1] = { x = atOf(w).x, y = atOf(w).y } end
  for _, s in ipairs(ready) do
    if not state.known[s.id] then
      state.known[s.id] = true
      local road = false
      for _, p in ipairs(s.places) do road = road or (p.kind == 'roadside' and (vec3(p.x, p.y, p.z) - pos):length() > 90) end
      local fields = {}
      for _, z in pairs(state.fields) do fields[#fields + 1] = z end
      local W, F, Z = M.site((cx.trip() or {}).seed or 1, s.id, s.places, { fields = fields, mem = cx.mem and cx.mem() or nil, level = 'beamng_earth', share = tonumber(how.finds) or 1, gear = gearThere(), models = modelsHere(), wrecks = there, must = #there == 0 and road, own = (ownCar() or {}).model, side = side })
      if cx.commons.on() then
        for _, w in ipairs(M.alike(W, state.wrecks, (cx.trip() or {}).seed or 1, (ownCar() or {}).model)) do
          for i = #F, 1, -1 do if F[i].by == w.id then table.remove(F, i) end end
          M.furnish((cx.trip() or {}).seed or 1, s.id, w.place, w, { share = tonumber(how.finds) or 1, gear = gearThere(), level = 'beamng_earth', mem = cx.mem and cx.mem() or nil }, F)
        end
      end
      for _, w in ipairs(W) do
        if not state.wrecks[w.id] then                   -- (planned a second time, and it changed places since the first: there it stays)
          earth.stamp(w.place, planet())
          w.place.name = s.name
          state.wrecks[w.id] = w
          there[#there + 1] = { x = w.place.x, y = w.place.y }
        end
      end
      for _, f in ipairs(M.thin(F, state.finds)) do state.finds[f.id] = earth.stamp(f, planet()) end
      studied = false
      if Z then
        for _, g in ipairs(Z.signs) do earth.stamp(g, planet()) end
        state.fields[Z.id] = earth.stamp(Z, planet())
      end
    end
  end
end

-- With others most wrecks are the same few cars too (M.bodies): one that has its like asleep somewhere costs no hitch. there: the wrecks there are ({ [id] = record }); new: those just planned. Returns
-- those that changed. Pure.
M.PLANET_BODIES = 6
function M.alike(new, there, seed, own)
  local all, changed = {}, {}
  for id, r in pairs(there) do if r.body == id and not r.touched then all[#all + 1] = r end end
  table.sort(all, function(a, b) return tostring(a.id) < tostring(b.id) end)
  for _, r in ipairs(new) do
    if not (r.rare or r.wanted or r.other or r.state == 'drowned' or r.state == 'laidup' or r.model == own) then
      local best, bestD
      for _, b in ipairs(all) do
        local d = math.huge
        for _, o in pairs(there) do if o.body == b.id then d = math.min(d, dist2(o.place, r.place)) end end
        if b ~= r and d > M.SAME_M ^ 2 and (not bestD or d > bestD) then best, bestD = b, d end
      end
      if #all < M.PLANET_BODIES or not best then
        r.body = r.id
        all[#all + 1] = r
      else
        wrecks.as(r, best)
        r.paint = wrecks.colour(r.year, wrecks.dice(seed, 'coat' .. tostring(r.id)))
        changed[#changed + 1] = r
      end
    end
  end
  return changed
end

-- A site is planned once, by whoever comes there first: the server says who that is.
local asked = {}
local function claimSites(ready, pos)
  if asked.of ~= state then asked = { of = state } end
  for _, s in ipairs(ready) do
    local k = 'h:' .. tostring(s.id):gsub('[^%w_%-%.:,/#+]', '_'):sub(1, 70)
    if state.known[s.id] or asked[k] then            -- (nothing to do)
    elseif cx.commons.note(k) then
      state.known[s.id] = true
      for key, n in pairs(cx.commons.all()) do      -- (forgotten on the way, and here again)
        local kind, id = key:match('^([wfz]):(.+)$')
        local site = kind and type(n.v) == 'table' and (kind == 'w' and (n.v.place or {}).site or n.v.site)
        if site == s.id then M.came(kind, id, n.v) end
      end
    else
      asked[k] = true
      local of = state
      cx.commons.put(k, true, function(ok)
        asked[k] = nil
        if ok and state == of then planSites({ s }, pos) elseif state == of then state.known[s.id] = true end
      end)
    end
  end
end

function M.onBeamNGEarthRebased(info)
  -- (with the map's own Go you're somewhere else: what's out here would stand round you there)
  if type(info) == 'table' and info.purpose == 'teleport' then
    local ids = {}
    for id in pairs(made) do ids[#ids + 1] = id end
    for i = #depot, 1, -1 do if depot[i].step ~= 'ready' then cx.cars.remove(depot[i].rec) table.remove(depot, i) end end
    for _, id in ipairs(ids) do if not comesAlong(made[id]) then unmake(id, true) end end
    for id, vid in pairs(things) do
      if state.finds[id] then
        profile.finds[state.finds[id].thing.key or ''] = nil
        state.finds[id].out = nil
      end
      cx.items.remove(vid)
    end
    things = {}
  end
  earth.rebased()
  refresh()
  lastPos = nil
end
function M.onBeamNGEarthTeleported()
  refresh()
  lastPos = nil
  stranded.landed()
end

------------------------------------------------------------------------------------------
-- what you look for (provide.lua, wanted.lua): it's laid out on new ground, and one can ask where there is some

local function wantedOf()
  local ok, w = pcall(require, 'beamngFishing/trip/wanted')
  return ok and type(w) == 'table' and w.list and w or nil
end
local function roadKm() local c = cx.state and cx.state('career') return c and c.log and tonumber(c.log.km) or 0 end

local function trodKey(x, y)
  local api = planet()
  if not api then return string.format('%d,%d', math.floor(x / M.TROD_M), math.floor(y / M.TROD_M)) end
  local la, lo = api.toGeo(x, y, 0)
  return la and string.format('g%d,%d', math.floor(la * 740), math.floor(lo * 740)) or 'g'
end
local function trodden(p)
  for dx = -1, 1 do for dy = -1, 1 do if state.trod[trodKey(p.x + dx * M.TROD_M, p.y + dy * M.TROD_M)] then return true end end end
  return false
end

-- All you look for: the marked ones, and what your car lacks that isn't marked.
local function lookedFor(km)
  local out, had, w = {}, {}, wantedOf()
  for _, e in ipairs(w and w.list() or {}) do
    out[#out + 1] = { key = e.part, part = e.part, name = e.name, model = e.model, place = e.place, piece = e.piece, config = e.config, put = e.put, km = e.km }
    had[e.model .. '/' .. tostring(e.place)] = true
    if e.place == 'wheel' then for c in pairs(units.WHEELS) do had[e.model .. '/wheel_' .. c] = true end end
  end
  local rec = ownCar()
  if rec and obj(rec.vid) and cx.cars.units then
    state.provide.lacks = state.provide.lacks or {}
    for _, e in ipairs(provide.lacks(cx.cars.units(rec.vid), rec, state.provide.lacks, km)) do if not had[e.model .. '/' .. e.place] then out[#out + 1] = e end end
  end
  return out
end

-- Has one that was laid out for this not been met yet?
local function waits(key)
  for id, r in pairs(state.wrecks) do if r.wanted == key and not state.seen[id] then return true end end
  for _, f in pairs(state.finds) do if f.wanted == key and not f.bad then return true end end
  return false
end

-- Where it could be: new ground, some way off, by your road if there's room: a place for a car (kinds: a set) or a nook for a thing.
local function newGround(pos, kinds, car, key)
  local way = theWay(pos, provide.FAR_M)
  local seed, near, best, bestS = (cx.trip() or {}).seed or 1, planet() and provide.NEAR_PLANET_M or provide.NEAR_M, nil, nil
  for _, p in ipairs(spots.near(pos, provide.FAR_M, kinds)) do
    local d = math.sqrt((p.x - pos.x) ^ 2 + (p.y - pos.y) ^ 2)
    if (p.car == true) == car and d > near and not (car and p.kind == 'roadside' and kinds.hidden and p.main) and not trodden(p) and not (car and state.wrecks['w' .. p.id]) then
      local m = way and M.beside(way, p.x, p.y, car and 40 or 250)
      if m and m < near then m = nil end        -- (round the next corner, as the road goes)
      local s = (m and math.abs(m - 1300) / 1000 or 3 + d / 1000) + 0.9 * wrecks.dice(seed, key .. p.id)()
      if not bestS or s < bestS then
        local ok = true
        for _, w in pairs(state.wrecks) do ok = ok and (not car or (atOf(w) - vec3(p.x, p.y, p.z)):length() > 120) and (w.place.x - p.x) ^ 2 + (w.place.y - p.y) ^ 2 > 9 end
        for _, f in pairs(ok and not car and state.finds or {}) do ok = ok and (f.x - p.x) ^ 2 + (f.y - p.y) ^ 2 > M.THINGS_APART ^ 2 end
        if ok then best, bestS = p, s end
      end
    end
  end
  return best
end

-- One of what's looked for (e, its class: provide.lua's) is laid out. Returns what it is and where, or nil: no room for it here.
local function layOut(e, class, pos)
  local seed = (cx.trip() or {}).seed or 1
  local dice = wrecks.dice(seed, 'lay' .. e.key .. ((state.provide.came[e.key] or {}).n or 0))
  local form, version = provide.form(e, class, dice())
  local unit = e.place == 'wheel' and 'wheel_FL' or e.place
  local api = planet()
  for _ = 1, 2 do
    if form == 'loose' then
      local p = newGround(pos, { yard = true, barn = true, station = true, camp = true }, false, e.key)
      if p then
        local f = { id = 'x' .. p.id, x = p.x, y = p.y, z = p.z, dx = p.dx, dy = p.dy, site = p.site, inside = p.inside, kind = p.kind, wanted = e.key,
          thing = { kind = 'part', unit = not e.piece and unit or nil, piece = e.piece and e.place or nil, place = e.place, model = e.model, part = e.part, config = e.config, put = e.put, cond = math.floor(dice(0.5, 0.92) * 100) / 100 } }
        state.finds[f.id] = api and earth.stamp(f, api) or f
        return 'loose', p
      end
    else
      local p = newGround(pos, class == 'race' and { barn = true, ['end'] = true, yard = true, roadside = true, hidden = true } or { roadside = true, lot = true, yard = true, ['end'] = true }, true, e.key)
      local rec = p and wrecks.make(seed, p, getCurrentLevelIdentifier(), nil, { model = e.model, version = version, whole = true, put = not (version and e.lack) and e.put or nil, with = not e.piece and { [unit] = true } or nil })
      if rec then
        for _, k in ipairs({ 'x', 'y', 'z', 'dx', 'dy', 'ux', 'uy', 'uz', 'edge' }) do rec.place[k] = p[k] end
        rec.wanted = e.key
        local F = {}
        M.furnish(seed, p.site, p, rec, { share = tonumber(how.finds) or 1, gear = gearThere(), level = getCurrentLevelIdentifier() }, F)
        if api then earth.stamp(rec.place, api) end
        state.wrecks[rec.id] = rec
        for _, f in ipairs(F) do state.finds[f.id] = api and earth.stamp(f, api) or f end
        return 'wreck', p
      end
    end
    form = form == 'loose' and 'wreck' or 'loose'
  end
end

-- What's planned but not known yet (which parts a rare one has, which version a better part is off) is looked up while nobody feels it, the nearest first; what was learnt is written down.
local function study(pos, dt)
  studyT = studyT + dt
  if studied and not black() or studyT < (black() and 0 or M.STUDY_S) then return end
  if not (black() or cx.menuOpen and cx.menuOpen() or speed < M.SLOW and calm > 1.5) then return end
  studyT = 0
  local best, bestD, id, what
  for _, r in pairs(state.wrecks) do
    if r.rare and not r.prize then
      local d = (atOf(r) - pos):length()
      if not bestD or d < bestD then best, bestD, what = r, d, 'wreck' end
    end
  end
  for _, f in pairs(best and {} or state.finds) do
    if f.thing.better then
      local d = (f.x - pos.x) ^ 2 + (f.y - pos.y) ^ 2
      if not bestD or d < bestD then best, bestD, what = f.thing, d, 'part' end
    end
  end
  if not best then studied = true versions.save() return end
  if what == 'wreck' then
    if settle(best) then return end
    id = best.config
  else
    local done, need = finds.settle(best)
    if done then return end
    id = need
  end
  versions.study(best.model, id, black() and 40 or 8)
end

-- Asked now and then while you're on the road: does something turn up?
local function provideStep(pos)
  state.trod[trodKey(pos.x, pos.y)] = true
  local km, s = roadKm(), state.provide
  if s.at and math.floor(km / provide.STEP_KM) == math.floor(s.at / provide.STEP_KM) then return end
  local e, class, at = provide.due(lookedFor(km), km, s, (cx.trip() or {}).seed or 1, waits)
  if not e then return end
  local form, p = layOut(e, class, pos)
  -- (no room for it here: it's asked again on the next stretch)
  if not form then return end
  provide.came(s, e.key, at)
  note({ what = 'provide', id = e.key, form = form, class = class, d = (vec3(p.x, p.y, p.z) - pos):length() })
end

-- What part a planned thing is, before it is made (its version's own; what was put on it): { part, tree }, or nil: not known.
local partOf = {}
local reads = 0                    -- cars' trees that may still be read in this call: each new one takes a while
local function named(t)
  if t.better then
    if reads < 1 then return nil end
    reads = reads - 1
    if not finds.settle(t, true) then return nil end
  end
  if t.part then return { kind = 'camp', id = 'part', unit = t.unit, piece = t.piece, model = t.model, part = t.part, tree = select(2, next(t.put or {})) } end
  if not (t.config and t.unit and cx.cars.configOf) then return nil end
  local key = t.model .. '/' .. t.config .. '/' .. t.unit
  if partOf[key] == nil then
    if reads < 1 then return nil end                     -- (another time)
    reads = reads - 1
    local ok, c = pcall(cx.cars.configOf, { model = t.model, config = t.config })
    local u = ok and c and units.list(c.partsTree, t.model)[t.unit]
    partOf[key] = u and u.part ~= '' and { kind = 'camp', id = 'part', unit = t.unit, model = t.model, part = u.part, tree = units.slim(u.slot) } or false
  end
  return partOf[key] or nil
end

local function wantedIn(rec, w)
  local c = inIt[rec.id]
  if not c or c.rec ~= rec or c.touched ~= rec.touched or c.shape ~= rec.shape then
    if reads < 1 then return {} end
    reads = reads - 1
    local ok, l = pcall(w.inCar, rec)
    c = { rec = rec, touched = rec.touched, shape = rec.shape, list = ok and l or {} }
    inIt[rec.id] = c
  end
  return c.list
end

-- What you look for within radius of pos, wherever it is, in the world or only planned: { { x, y, z, m, model, unit or piece, part, want = wanted.lua's entry, item = the thing's id, car = the car's vehicle id
-- (neither: not in the world yet), wreck = its record's id, find = its id } ... }, the nearest first. What it names is really there and stays there. Cheap: it reads one car's parts tree at most in a call, so the first few calls near many
-- may not know them all yet. all: every loose part, looked for or not (want: nil).
function M.partsNear(pos, radius, all)
  local out, w = {}, wantedOf()
  if not state or not (w or all) then return out end
  local models = {}
  for _, e in ipairs(w and w.list() or {}) do models[e.model] = true end
  if not next(models) and not all then return out end
  reads = 1
  for id, r in pairs(state.wrecks) do
    local m = made[id]
    local p = m and m.step == 'out' and obj(m.vid) and obj(m.vid):getPosition() or atOf(r)
    local d = (vec3(p) - pos):length()
    if d < radius and models[r.model] and not (r.broken and r.broken >= 3) then
      for _, h in ipairs(wantedIn(r, w)) do
        local e = h.want
        r.told = true                                    -- (from now on it stays where it is)
        out[#out + 1] = { x = p.x, y = p.y, z = p.z, m = d, model = r.model, unit = not e.piece and h.place or nil, piece = e.piece and h.place or nil, part = e.part, want = e, car = m and m.step == 'out' and m.vid or nil, wreck = id }
      end
    end
  end
  for id, f in pairs(state.finds) do
    local t = f.thing
    if (t.kind == 'part' or t.id == 'part') and not f.bad then
      local fr = things[id] and cx.items.frame(things[id])
      local p = fr and fr.centre or f
      local d = (vec3(p.x, p.y, p.z) - pos):length()
      local r = d < radius and (t.kg and t or (all or models[t.model]) and named(t))
      local e = r and w and w.match(r) or nil
      if r and (e or all) then
        out[#out + 1] = { x = p.x, y = p.y, z = p.z, m = d, model = r.model, unit = r.unit, piece = r.piece, part = r.part, want = e, item = things[id], find = id }
      end
    end
  end
  table.sort(out, function(a, b) return a.m < b.m end)
  return out
end

-- The nearest of what's looked for that lies ahead, for a note, the radio, No. 7: { key, name, unit, m, far = '1.2 km NE', kind (of the place), car = the wreck's id (nil: it lies about), x, y, z }; or nil. least: m, no nearer.
function M.wantedAhead(pos, far, least)
  pos = pos or cx.player() and cx.player().pos
  if not (state and pos) then return nil end
  for _, h in ipairs(M.partsNear(vec3(pos), far or scraps.FAR_M)) do
    if h.want and h.m > (least or scraps.NEAR_M) and not (h.wreck and state.seen[h.wreck]) then
      local f = h.find and state.finds[h.find]
      return { key = h.part, name = h.want.name, unit = h.unit, m = h.m, far = market.where(h.m, h.x - pos.x, h.y - pos.y), kind = h.wreck and state.wrecks[h.wreck].place.kind or f and f.kind or 'yard', car = h.wreck, x = h.x, y = h.y, z = h.z }
    end
  end
end

function M.update(dt, pl, dtReal)
  if not state or not pl then return end
  if planet() then
    if black() or speed < M.SLOW then pickOthers(1) end
    -- (gone on with a road: the country round here is looked at again, though what stands in it is planned already: a tow, those who stopped, the spares need its places)
    local ready = earth.work(3, vec3(pl.pos), planet())
    if ready then if cx.commons.on() then claimSites(ready, vec3(pl.pos)) else planSites(ready, vec3(pl.pos)) end end
  elseif not planned then
    if spots.work(black() and 60 or 6) and pickOthers(black() and 60 or 6) then
      local with = cx.commons.on()
      local may, there = true, nil
      if with then may, there = cx.commons.mayPlan() end
      if may then
        planLevel(vec3(pl.pos))
        if with then cx.commons.planned(state) end
      elseif there then M.fill(state, nil, getCurrentLevelIdentifier()) planned = state.planned ~= nil end
    end
    return
  end
  if M.dev.show then M.debug() end
  if dt <= 0 then return end
  adoptHeld()
  tidyT = tidyT + dt
  if tidyT >= M.TIDY_S then
    tidyT = 0
    if planet() then
      local went, sites = M.tidy(state, pl.pos)
      local p = cx.P()
      for _, id in ipairs(went) do if type(p.cars) == 'table' then p.cars[id] = nil end end
      earth.anew(sites)
      if #went > 0 then studied = false end
    end
  end
  field.update(dt, pl, state)
  vanishStep()
  stranded.update(dt, pl)
  scraps.update(dt)
  crowsStep(dt, pl)
  for _, m in pairs(made) do
    if m.fade then
      m.fade = m.fade + dt / M.FADE_S
      setAlpha(obj(m.vid), math.min(1, m.fade))
      if m.fade >= 1 then m.fade = nil end
    end
  end
  local went = lastPos and (pl.pos - lastPos):length() or 0
  if went < 30 and speed > M.CRAWL then dry = dry + went end
  if went > 50 then speed, lastPos = 0, nil end          -- (put somewhere else)
  if lastPos then speed = speed + (((pl.pos - lastPos):length() / dt) - speed) * math.min(1, dt * 3) end
  if went > 0.05 and went < 30 then lastGo = (vec3(pl.pos) - lastPos):normalized() end
  lastPos = vec3(pl.pos)
  lookT = lookT + dt
  if lookT < (black() and 0.02 or M.LOOK_S) then return end
  local cam, fwd = camera()
  local step = lookT
  lookT = 0
  calm = lastFwd and fwd:dot(lastFwd) > 0.99985 and calm + step or 0       -- (one degree)
  lastFwd = vec3(fwd)
  if speed > M.SLOW then provideStep(vec3(pl.pos)) end
  study(vec3(pl.pos), step)
  if wrecksStep(vec3(pl.pos), cam, fwd, step) then return end
  findsStep(vec3(pl.pos), cam, fwd)
end

function M.says(id, d)
  for _, m in pairs(made) do if m.vid == id and d.dressed then m.said = d.dressed end end
end

function M.onVehicleDestroyed(vid)
  for id, m in pairs(made) do if m.vid == vid then made[id] = nil m.rec.vid = nil end end
end

-- For the phone: the wrecks you have seen or heard of (a note told you: heard = true), the nearest first: { name, how, m (away), at = { x, y } }; how many finds taken.
function M.view()
  if not state then return nil end
  local pl, out = cx.player(), {}
  for id in pairs(state.seen) do
    local rec = state.wrecks[id]
    if rec then
      local p = atOf(rec)
      out[#out + 1] = { id = id, name = rec.full or rec.name, how = rec.how, m = pl and math.floor((p - pl.pos):length()) or nil, at = { x = p.x, y = p.y } }
    end
  end
  for id, unit in pairs(state.heard) do
    local rec = state.wrecks[id]
    if rec then
      local p = atOf(rec)
      out[#out + 1] = { id = id, name = rec.name, how = type(unit) == 'string' and scraps.UNIT[unit] and ('from a note: good ' .. scraps.UNIT[unit]) or 'from a note', heard = true, m = pl and math.floor((p - pl.pos):length()) or nil,
        at = { x = p.x, y = p.y } }
    end
  end
  table.sort(out, function(a, b) return (a.m or 0) < (b.m or 0) end)
  return { seen = out, taken = state.taken or 0 }
end

------------------------------------------------------------------------------------------
-- for tests: beamngFishing_core.trip.dev.world.<fn>

M.dev = { show = false }

-- The debug view: every place, the wrecks and finds planned, as lines (dev.show = true).
function M.debug()
  local cam = core_camera.getPosition()
  local C = { roadside = ColorF(1, 0.6, 0, 0.9), ['end'] = ColorF(1, 0.3, 0, 0.9), lot = ColorF(1, 1, 0, 0.9), water = ColorF(0, 0.5, 1, 0.9), yard = ColorF(1, 0, 0, 0.9), station = ColorF(1, 0, 0.6, 0.9),
    barn = ColorF(0.7, 0, 1, 0.9), camp = ColorF(0, 0.9, 0.4, 0.9) }
  for _, p in ipairs(spots.near(cam, 180)) do
    local at = vec3(p.x, p.y, p.z + 0.25)
    if p.car then
      local d, r = vec3(p.dx, p.dy, 0) * spots.CAR[1], vec3(p.dy, -p.dx, 0) * spots.CAR[2]
      local q = { at + d + r, at + d - r, at - d - r, at - d + r }
      for i = 1, 4 do debugDrawer:drawCylinder(q[i], q[i % 4 + 1], 0.04, C[p.kind]) end
      debugDrawer:drawCylinder(at, at + d, 0.04, C[p.kind])
    else debugDrawer:drawSphere(at, 0.12, p.inside and ColorF(0, 1, 1, 1) or C[p.kind]) end
  end
  for _, w in pairs(state and state.wrecks or {}) do debugDrawer:drawTextAdvanced(atOf(w) + vec3(0, 0, 2.2), String(w.full .. ', ' .. w.state), ColorF(1, 1, 1, 1), true, false, ColorI(0, 0, 0, 160)) end
  for _, f in pairs(state and state.finds or {}) do
    if (vec3(f.x, f.y, f.z) - cam):length() < 180 then
      debugDrawer:drawTextAdvanced(vec3(f.x, f.y, f.z + 0.5), String(tostring(f.thing.id or f.thing.unit)), ColorF(0.7, 1, 0.7, 1), true, false, ColorI(0, 0, 0, 160))
    end
  end
end

-- (a wreck that sleeps, put at a place, or at the nth of the edges: to look at places without making new ones)
function M.dev.put(n)
  local edges = {}
  for _, p in ipairs(spots.near(cx.player().pos, 1e6, { roadside = true })) do if p.edge then edges[#edges + 1] = p end end
  local p = edges[n]
  for id, m in pairs(made) do
    if p and (m.step == 'ready' or m.step == 'out' and M.dev.force == id) and m.rec.place.kind == 'roadside' then
      if m.step == 'out' then noteAt(m) end
      local z = m.rec.place.z
      M.move(m.rec, p, state)
      carry(m, z)
      M.dev.force = id
      return id, #edges, p.x, p.y, p.z
    end
  end
  return nil, #edges
end
function M.dev.lift(o) return stranded.lift(o) end
function M.dev.offer() return stranded.offer() end
function M.dev.count() return planet() and earth.count() or spots.count() end
function M.dev.state() return state end
function M.dev.made()
  local out = { log = log_, speed = speed, dry = dry, pace = M.dev.pace }
  for id, m in pairs(made) do
    local o = obj(m.vid)
    out[id] = { step = m.step, vid = m.vid, model = m.rec.model, state = m.rec.state, said = m.said, crows = flocks[id] and #flocks[id].birds or nil, pos = o and tostring(o:getPosition()), moved = o and m.stood and (o:getPosition() - m.stood):length() }
  end
  local n = 0
  for _ in pairs(things) do n = n + 1 end
  out.things, out.depot = n, #depot
  return out
end
-- The nearest wreck of a state (nil: any) to you: its record's id, place, m away.
function M.dev.nearest(want)
  local pl, best, bestD = cx.player(), nil, nil
  for _, w in pairs(state and state.wrecks or {}) do
    local d = (atOf(w) - pl.pos):length()
    if (not want or w.state == want) and (not bestD or d < bestD) then best, bestD = w, d end
  end
  return best and { id = best.id, name = best.full, state = best.state, kind = best.place.kind, d = bestD, at = { best.place.x, best.place.y, best.place.z }, dir = { best.place.dx, best.place.dy } } or nil
end

return M
