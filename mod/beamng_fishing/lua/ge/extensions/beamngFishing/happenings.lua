-- The fishing events in the game (their rules: events.lua). They begin once the phone's Events page is first opened: then
-- some are always going on within 200 km of you, and a few round the world. Each held at a real water: a place of
-- waters.tsv, moved to the marina, pier or beach BeamNG.Earth knows there. On its map they are saved places of its own,
-- put in and taken out through its own functions (a switch on the page; nothing of its map is touched), so a click there
-- sets the GPS as for any other. A stand is put up where an event is held (stalls.lua's, on the nearest road): you check
-- in there, or on the phone, and sell your catch. In a contest the marshals go by the photo your phone takes of each fish
-- landed: it counts at once, and what you do with it then is yours to say.
-- Off BeamNG.Earth two are held anywhere on the level. core.lua calls update, caught, effect, view and the ui functions.
local events = require('beamngFishing/events')
local market = require('beamngFishing/market')
local spots = require('beamngFishing/spots')
local sfx = require('beamngFishing/sfx')
local M = {}

M.WATERS = '/lua/ge/extensions/beamngFishing/waters.tsv'
M.LOOK_S = 1                -- s between looks at where you are, what has ended and the map
M.FILL_S = 600              -- s before the waters are read again for events that couldn't be placed
M.VENUE_M = { shore = 1500, water = 3000 }  -- m round a place its marina is looked for: a shore place; a lake's middle
M.VENUE_WAIT_S = 20         -- s for BeamNG.Earth's answer, then it is held where the table says
M.TRIP_S = 300              -- s a trip booked waits for you to get in your car
M.PIN = 'Fishing: '         -- what its places on BeamNG.Earth's map begin with
M.PIN_NAME = 60             -- letters a place's name can have there: a longer one loses its last words after a comma

local cx                    -- core.lua's: { P, save, player, standing, earth, send, banner, toast, note, weight, dist, wet }
local lookT, clock, fillAt = 0, 0, -1e9
local asking = nil          -- the event whose venue BeamNG.Earth was asked for: { id, at }
local now = os.time

function M.setup(c) cx = c end

local function E()
  local p = cx.P()
  if type(p.events) ~= 'table' or not p.events.list then events.normalize(p) end
  return p.events
end

-- Where you are: { lat, lon } on BeamNG.Earth, else { level }; nil: not known yet.
local function here()
  local at = cx.standing()
  if not at then return nil end
  if at.lat then return at end
  local api = cx.earth('transform')
  if api and api.inWorld and api.inWorld() then return nil end
  return { level = at.level }
end

local function waters(at)
  local f = rawget(_G, 'readFile')
  local ok, text = pcall(function() return f and f(M.WATERS) end)
  if not (ok and type(text) == 'string') then return function() return {} end end
  local all = events.waters(text, at.lat, at.lon, 0, 200)
  return function(a, b)
    local out = {}
    for _, w in ipairs(all) do if w.km >= a and w.km <= b then out[#out + 1] = w end end
    return out
  end
end

------------------------------------------------------------------------------------------
-- BeamNG.Earth's map: its saved places

local function places()
  local s = rawget(_G, 'beamngEarth_settings')
  if s and s.uiPlaces and s.uiPlaceAdd and s.uiPlaceDelete then return s end
end

local function samePlace(a, b)
  return a.name == b.name and math.abs(a.lat - b.lat) < 1e-4 and math.abs(a.lon - b.lon) < 1e-4
end

-- The map's places made to match the events: added, or taken away (only ours: the same id, name and point). One you
-- deleted on the map stays deleted.
function M.syncMap()
  local s = places()
  if not s then return end
  local ev = E()
  local want, changed = {}, false
  if ev.on and ev.map then
    for _, e in ipairs(ev.list) do
      if e.lat and (e.world or e.venue ~= nil) then
        local name = M.PIN .. events.titleOf(e) .. ', ' .. e.place
        while #name > M.PIN_NAME and name:find(',') do name = name:gsub(',[^,]*$', '') end
        want[e.id] = { name = name, lat = e.lat, lon = e.lon }
      end
    end
  end
  for id, pin in pairs(ev.pins) do
    if not want[id] then
      if not pin.gone then
        local ok, got = pcall(s.uiPlaces)
        for _, q in ipairs(ok and type(got) == 'table' and got.places or {}) do
          if q.id == pin.id and samePlace(q, pin) then pcall(s.uiPlaceDelete, q.id) break end
        end
      end
      ev.pins[id], changed = nil, true
    end
  end
  for id, w in pairs(want) do
    if not ev.pins[id] then
      local ok, got = pcall(s.uiPlaceAdd, w.name, string.format('%.6f, %.6f', w.lat, w.lon))
      if not (ok and type(got) == 'table' and got.ok and type(got.places) == 'table') then break end
      local q = got.places[#got.places]
      if not q then break end
      ev.pins[id], changed = { id = q.id, name = q.name, lat = q.lat, lon = q.lon }, true
    end
  end
  if changed then cx.save() end
end

-- (the ones you deleted by hand on the map: noted, so they aren't put back)
local function heedMap()
  local s, ev = places(), E()
  if not s or not next(ev.pins) then return end
  local ok, got = pcall(s.uiPlaces)
  if not (ok and type(got) == 'table' and type(got.places) == 'table') then return end
  local there = {}
  for _, q in ipairs(got.places) do there[q.id] = true end
  for _, pin in pairs(ev.pins) do if not there[pin.id] then pin.gone = true end end
end

function M.setMap(on)
  E().map = on == true
  if not on then heedMap() end
  M.syncMap()
  cx.save()
  return true
end

------------------------------------------------------------------------------------------
-- which there are

-- Where a near event is held, asked of BeamNG.Earth, one at a time.
local function askVenue(at)
  if asking then
    if clock - asking.at < M.VENUE_WAIT_S then return end
    local e = events.find(E(), asking.id)
    if e and e.venue == nil then e.venue = false end
    asking = nil
  end
  local api = cx.earth('places')
  for _, e in ipairs(E().list) do
    if e.lat and not e.world and e.venue == nil then
      if not (api and api.places and api.connected and api.connected()) or events.within(e, at) or e.heat then e.venue = false
      else
        local r = e.shore and M.VENUE_M.shore or M.VENUE_M.water
        asking = { id = e.id, at = clock }
        local id = e.id
        local ok, sent = pcall(api.places, e.lat, e.lon, { radius = r, limit = 200,
          categories = { 'marina*', 'boat*', 'pier*', 'harbo*', 'beach*', 'campground*' } }, function(res)
          local ev = events.find(E(), id)
          if not ev or ev.venue ~= nil then return end
          local got = events.venue(type(res) == 'table' and res.places or nil, ev, r)
          if got then
            ev.lat, ev.lon, ev.venue = got.lat, got.lon, got.name
            if ev.shore then ev.place = got.name end
          elseif not (type(res) == 'table' and res.pending) then ev.venue = false end
          if ev.venue ~= nil then
            if asking and asking.id == id then asking = nil end
            cx.save()
            lookT = 0
          end
        end)
        if not (ok and sent) then e.venue, asking = false, nil end
        return
      end
    end
  end
end

-- What ended goes, what's missing comes. fill: also where nothing could be placed a while ago.
function M.refresh(fill)
  local ev, at = E(), here()
  if not (ev.on and at) then return end
  local t = now()
  local gone = events.prune(ev, at, t)
  for _, id in ipairs(gone) do market.state(cx.P()).got['ev-' .. id] = nil end
  local made = {}
  if fill or #gone > 0 or clock - fillAt > M.FILL_S then
    local short = 0
    for _, e in ipairs(ev.list) do if not e.world then short = short + 1 end end
    if short < events.NEAR and (at.level == nil or short < 2) or #ev.list < events.NEAR + events.WORLD then
      if fill ~= 'opened' or clock - fillAt > 5 then
        fillAt = clock
        made = events.fill(ev, at, t, tonumber(os.date('%m', t)), at.lat and waters(at) or nil,
          require('beamngFishing/events_world'), math.random)
      end
    end
  end
  if #gone + #made > 0 then
    cx.save()
    if M.shown then cx.send() end
  end
end

-- The phone shows them: from the first time on, they go on.
function M.opened()
  local ev = E()
  if not ev.on then ev.on = true cx.save() end
  lookT = 0
  M.refresh('opened')
end

------------------------------------------------------------------------------------------
-- while you play

local function scoreText(e, v)
  if e.type == 'count' then return string.format('%d fish', v) end
  return v > 0 and cx.weight(v) or '-'
end

local function over(e, res)
  if res.prize > 0 then
    cx.P().money = cx.P().money + res.prize
    cx.P().totals.earned = (tonumber(cx.P().totals.earned) or 0) + res.prize
  end
  cx.save()
  sfx.play(res.place <= 3 and res.prize > 0 and 'gold' or 'goal')
  cx.toast(string.format('%s of %d', events.ordinal(res.place), events.RIVALS + 1), res.prize, events.titleOf(e) .. ' is over')
  if res.prize > 0 then cx.note('podium') end
end

function M.update(dtReal, dt)
  clock = clock + (dtReal or 0)
  local ev = E()
  if not ev.on then return end
  for _, e in ipairs(ev.list) do
    if e.heat then
      local res = events.tick(ev, e, dt or 0, now())
      if res then over(e, res) end
      break
    end
  end
  lookT = lookT - (dtReal or 0)
  if lookT > 0 then return end
  lookT = M.LOOK_S
  local at = here()
  if not at then return end
  M.refresh()
  if at.lat then
    askVenue(at)
    M.syncMap()
  end
  local e = events.at(ev, at)
  M.atId = e and e.id or nil
  local pl = cx.player()
  if e and not e.seen and pl and pl.walking then       -- (a word on getting there, once)
    e.seen = true
    cx.banner(events.titleOf(e) .. (events.isContest(e) and ': check in on your phone' or ' here'))
  end
  -- a trip booked: off once you sit in your car
  local trip = M.trip
  if trip then
    local to = events.find(ev, trip.id)
    if not to or clock - trip.at > M.TRIP_S then M.trip = nil
    elseif pl and not pl.walking and not pl.boat and getPlayerVehicle and getPlayerVehicle(0) then
      M.trip = nil
      local api = cx.earth('teleport')
      if api then api.teleport(to.lat, to.lon, to.place) end
    end
  end
end

-- What the event at a spot ({ lat, lon } or, off BeamNG.Earth, nil) does to its bites (species.lua's ctx.event), or nil.
function M.effect(spot)
  local ev = E()
  if not ev.on or #ev.list == 0 then return nil end
  local at = spot and spot.lat and spot or here()
  local e = events.at(ev, at)
  return e and events.effect(e) or nil
end

-- A fish landed (c: its record, at: where { lat, lon }): counted, or its tag rung in.
function M.caught(c, at)
  local ev = E()
  if not ev.on then return end
  local e = events.at(ev, at and at.lat and at or here())
  if not e then return end
  if e.heat then
    local place = events.score(e, c)
    if place then
      cx.banner(string.format('%s for the %s: you are %s', cx.weight(c.kg), events.titleOf(e):lower(), events.ordinal(place)))
      cx.note('event')
      cx.save()
    end
    return
  end
  local prize = events.tag(e, c, math.random)
  if prize then
    cx.P().money = cx.P().money + prize
    cx.P().totals.earned = (tonumber(cx.P().totals.earned) or 0) + prize
    cx.save()
    sfx.play('gold')
    cx.toast(c.name .. ' with a tag', prize, 'Tag rung in')
    cx.note('event')
  end
end

-- The stands of the events near you, for stalls.lua: sites like a market's.
function M.sites()
  local ev, out = E(), {}
  if not ev.on then return out end
  for _, e in ipairs(ev.list) do
    if e.lat and (e.world or e.venue ~= nil) then
      e.site = type(e.site) == 'table' and e.site or { id = 'ev-' .. e.id, kind = 'event', lat = e.lat, lon = e.lon, seen = 0 }
      local s = e.site
      s.name, s.label, s.event, s.town = events.titleOf(e), 'Event stand', e.id, e.place
      s.orders = events.orders(e)
      s.kinds = e.kind and { [e.kind] = true } or nil
      out[#out + 1] = s
    end
  end
  return out
end

-- E at an event's stand: checks you in if you can; true: done with, false: the market's screen opens.
function M.take(site)
  local e = site and site.event and events.find(E(), site.event)
  if not e or not events.isContest(e) or e.heat or e.done then return false end
  return M.join(e.id) == true
end

-- The HUD: how the contest stands, and an event's stand looked at.
function M.hud(s, st)
  local ev = E()
  if not ev.on then return end
  for _, e in ipairs(ev.list) do
    if e.heat then
      local rows, place = events.standings(e)
      local left = math.max(0, math.ceil(events.HEAT_S - e.heat.t))
      s.contest = { title = events.titleOf(e), left = string.format('%d:%02d', math.floor(left / 60), left % 60),
        place = events.ordinal(place), of = #rows, mine = scoreText(e, rows[place].score),
        lead = place > 1 and scoreText(e, rows[1].score) or nil }
      break
    end
  end
  local site = st and st.lookMarket
  local e = site and site.event and s.target and events.find(ev, site.event)
  if e then
    s.target.detail = e.heat and 'You are checked in' or (e.prizes and string.format('First $%d · 20 minutes', e.prizes[1]))
      or (#s.itemKeys > 0 and s.target.detail) or 'Event stand'
    if events.isContest(e) and not e.heat and not e.done then
      s.itemKeys = { { key = 'E', text = string.format('Check in ($%d)', e.fee) } }
    end
  end
end

------------------------------------------------------------------------------------------
-- the phone

function M.join(id)
  local ev = E()
  local e = events.find(ev, id)
  if not e then return false, 'It is over' end
  for _, o in ipairs(ev.list) do if o.heat then return false, 'One contest at a time' end end
  local ok, why = events.canJoin(e, here(), cx.P().money, now())
  if not ok then return false, why end
  if not cx.wet() then return false, 'No water here yet' end     -- (still loading, or BeamNG.Earth draws none here)
  cx.P().money = cx.P().money - e.fee
  events.join(e)
  cx.save()
  sfx.play('goal')
  cx.banner('Checked in: 20 minutes, starting now')
  return true
end

function M.gps(id)
  local e = events.find(E(), id)
  local api = cx.earth('gps')
  if not (e and e.lat and api) then return false, 'The GPS needs BeamNG.Earth' end
  local ok, why = api.gpsSet(e.lat, e.lon, e.place)
  return ok == true, ok and e.place or (why or 'The GPS has no route there')
end

-- A far one: you go there in your car, with all that's in it, once you sit in it (again: called off).
function M.travel(id)
  local e = events.find(E(), id)
  if not (e and e.lat and cx.earth('teleport')) then return false, 'Travel needs BeamNG.Earth' end
  if M.trip and M.trip.id == id then M.trip = nil return true end
  M.trip = { id = id, at = clock }
  return true
end

function M.view()
  local ev, at = E(), here()
  local t, out = now(), { on = ev.on, map = ev.map, onMap = places() ~= nil, list = {}, results = {}, trip = M.trip and M.trip.id }
  for _, e in ipairs(ev.list) do
    local v = { id = e.id, type = e.type, title = events.titleOf(e), text = events.textOf(e), place = e.place,
      town = e.world and e.country or e.town, venue = type(e.venue) == 'string' and e.venue ~= e.place and e.venue or nil,
      fish = e.type == 'cleanup' and 'tyre' or e.species or 'pike', ends = events.lasts(e.stop - t), world = e.world ~= nil,
      real = e.real, as = e.as, contest = events.isContest(e), fee = e.fee, prizes = e.prizes, prize = e.prize, tags = e.tags,
      rate = events.TYPES[e.type].rate, share = math.floor(events.TYPES[e.type].share * 100 + 0.5),
      gps = e.lat ~= nil and cx.earth('gps') ~= nil, at = at ~= nil and events.within(e, at) }
    if at and at.lat and e.lat then
      v.km = market.distKm(at, e)
      v.where = v.at and 'You are here' or (cx.dist(v.km * 1000) .. ' ' .. spots.compass(spots.bearing(at.lat, at.lon, e.lat, e.lon)))
    else v.km, v.where = 0, 'On this map' end
    local o = events.orders(e)[1]
    if o then v.asks = { name = o.name, mult = o.mult, count = o.count } end
    if v.contest then
      local ok, why = events.canJoin(e, at, cx.P().money, t)
      v.join, v.why = ok, why
      if e.heat or e.done then
        local rows, place = events.standings(e)
        v.table = {}
        for i, row in ipairs(rows) do
          v.table[i] = { n = i, name = row.name, me = row.me == true, score = scoreText(e, row.score), prize = e.prizes[i] }
        end
        v.my = events.ordinal(place)
        v.heat = e.heat and math.ceil((events.HEAT_S - e.heat.t) / 60) or nil
        v.done, v.won = e.done ~= nil, e.done and e.done.prize or nil
      end
    end
    out.list[#out.list + 1] = v
  end
  table.sort(out.list, function(a, b) if a.km ~= b.km then return a.km < b.km end return a.id < b.id end)
  for i, r in ipairs(ev.results) do
    out.results[i] = { title = r.title, where = r.where, place = events.ordinal(r.place), of = r.of, prize = r.prize,
      score = r.count and (r.score .. ' fish') or (r.score > 0 and cx.weight(r.score) or 'nothing'), ago = spots.ago(t - r.time) }
  end
  return out
end

-- (the level went, or a teleport)
function M.forget() asking, M.trip, lookT, M.atId, fillAt = nil, nil, 0, nil, -1e9 end

return M
