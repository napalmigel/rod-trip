-- The phone (K, on foot and in the boat): the fishing you look up rather than carry, as apps on its screen. Market (what
-- you have to sell and what's to be had, with the prices here: bag.lua's trade; the buyers you know, their orders today, the way), Forecast (what feeds now and when it
-- gets better), and your spots, the goals, the species guide and the settings, which the profile's view carries already;
-- Map is the game's own. The screen is ui/ui-vue/mods/beamngFishing/Phone.vue; core.lua opens it and hands over what it
-- knows (setup's cx).
-- The rules at the top are pure (tests/test_phone.lua); the rest is the game's.
local M = {}
local species = require('beamngFishing/species')
local gear = require('beamngFishing/gear')
local market = require('beamngFishing/market')
local locate = require('beamngFishing/locate')
local goals = require('beamngFishing/goals')

M.VIEW_EVERY_S = 3          -- s between refreshes of the rest while it's open
M.NEAR_M = 60               -- m: water this close is what the bites are told for
M.SHOW_BITES = 6            -- how many species are listed as feeding now

------------------------------------------------------------------------------------------
-- the rules (pure)

-- How the fishing is, from species.activity's number: a word, and 0..1 for a meter.
function M.biteWord(a)
  local v = math.max(0, math.min(1, (a - 0.6) / 1.4))
  if a < 0.9 then return 'Slow', v end
  if a < 1.2 then return 'Fair', v end
  if a < 1.7 then return 'Good', v end
  return 'On fire', v
end

-- When it changes next: a sentence, from the hour (0..24; nil: the clock isn't known).
function M.nextTurn(hour)
  if not hour then return nil end
  hour = hour % 24
  local part = species.dayPart(hour)
  if part == 'twilight' then return hour < 12 and 'Best of the day until 08:00' or 'Best of the day until 21:30' end
  if part == 'night' then return 'Night feeders are out. Dawn starts at 04:30' end
  return 'Picks up at dusk, from 18:00'
end

-- The whole day in this water, hour by hour from 00:00: 24 of biteWord's 0..1.
function M.day(ctx)
  local out, c = {}, {}
  for k, v in pairs(ctx) do c[k] = v end
  for i = 1, 24 do
    c.hour = i - 0.5
    local _, v = M.biteWord(species.activity(c))
    out[i] = math.floor(v * 100 + 0.5) / 100
  end
  return out
end

-- What feeds in this water now, the likeliest first: { { id, name, known, share (of the bites), tier } ... }. ctx:
-- species.candidates'; journal: the profile's (a kind you never caught stays '???').
function M.feeding(ctx, journal)
  local list, total = species.candidates(ctx)
  local out = {}
  for _, e in ipairs(list) do
    if not e[1].junk then
      out[#out + 1] = { id = e[1].id, name = e[1].name, known = journal[e[1].id] ~= nil, share = e[2] / math.max(total, 1e-9),
        tier = species.tier(e[1]) }
    end
  end
  table.sort(out, function(a, b) if a.share ~= b.share then return a.share > b.share end return a.id < b.id end)
  for i = #out, M.SHOW_BITES + 1, -1 do out[i] = nil end
  for _, e in ipairs(out) do e.share = math.floor(e.share * 100 + 0.5) / 100 end
  return out
end

-- The bait a species likes best: its name, or nil when it isn't fussy.
function M.favourite(id)
  local best, name = 1.25, nil
  for _, b in ipairs(gear.BAITS) do
    local v = b.likes[id]
    if v and v > best then best, name = v, b.name end
  end
  return name
end

------------------------------------------------------------------------------------------
-- the game

local cx                    -- core.lua's: { P, player, hour, air, earth (its api with a part, or nil), probe, event (what one does to
                            --   the bites at { lat, lon }), sites
                            --   (every market: { site, pos }), orders(site), quote(site), at (the market you stand at),
                            --   dist (text), send (the profile's view again), trade (bag.lua's) }
local viewT = 0

function M.setup(c) cx = c end

-- Opened: told afresh every VIEW_EVERY_S while it is (update: every frame).
function M.opened() viewT = 0 end

function M.update(dtReal)
  viewT = viewT + (dtReal or 0)
  if viewT < M.VIEW_EVERY_S then return end
  viewT = 0
  cx.send()
end

-- The water you'd fish from here: the nearest within NEAR_M, or nil.
local function waterNear(pos)
  for _, r in ipairs({ 0, 6, 12, 20, 30, 45, M.NEAR_M }) do
    for k = 0, (r == 0 and 0 or 11) do
      local a = k * math.pi / 6
      local s = cx.probe(pos.x + math.cos(a) * r, pos.y + math.sin(a) * r)
      if s then return s end
    end
  end
end

local function bites(pos)
  local s, hour, air = waterNear(pos), cx.hour(), cx.air()
  local out = { hour = hour, temp = air and math.floor(air + 0.5) or nil, turn = M.nextTurn(hour) }
  local w = cx.earth('weather')
  w = w and w.weather()
  out.rain = w and (tonumber(w.rain) or 0) > 0.05 or false
  if not s then return out end
  local geo = cx.earth('transform')
  local lat, lon
  if geo then lat, lon = geo.toGeo(pos.x, pos.y, pos.z) end
  -- (as deep as a good cast reaches, not the puddle at your feet)
  local ctx = { hour = hour, rain = w and w.rain or 0, depth = math.max(3, s.depth), kind = s.kind, lat = lat, tempC = w and tonumber(w.tempC) or nil,
    event = cx.event and cx.event(lat and { lat = lat, lon = lon } or nil) or nil }
  out.kind = s.kind
  out.word, out.level = M.biteWord(species.activity(ctx))
  out.feeding = M.feeding(ctx, cx.P().journal)
  out.day = M.day(ctx)
  return out
end

local function markets(pos)
  local out, here = {}, cx.at()
  local gps, signs = cx.earth('gps') ~= nil, rawget(_G, 'core_groundMarkers') ~= nil and cx.earth('transform') == nil
  for _, e in ipairs(cx.sites()) do
    local s, dx, dy = e.site, e.pos.x - pos.x, e.pos.y - pos.y
    local d = math.sqrt(dx * dx + dy * dy)
    local orders, got = cx.orders(s)
    local m = { id = s.id, name = s.name, label = s.label, town = s.town, d = d, at = here == s,
      where = here == s and 'You are here' or (cx.dist(d) .. ' ' .. market.compass(dx, dy)), gps = signs or gps and s.lat ~= nil, orders = {} }
    for i, o in ipairs(orders) do
      m.orders[i] = { species = o.species, name = o.name, count = o.count, got = got[i] or 0, grade = o.grade, mult = o.mult }
    end
    m.worth, m.fish, m.fills = cx.quote(s)
    out[#out + 1] = m
  end
  table.sort(out, function(a, b) return a.d < b.d end)
  return out
end

-- Its part of the profile's view.
function M.view(app)
  local pl = cx.player()
  local pos = pl and pl.pos or core_camera.getPosition()
  local p = cx.P()
  local out = { app = app, bites = bites(pos), markets = markets(pos), goals = {}, likes = {}, trade = cx.trade and cx.trade() or nil }
  for i, g in ipairs(goals.LIST) do
    local n, of = goals.progress(p, g)
    out.goals[i] = { title = g.title, text = g.text, pay = goals.pay(p, g), n = math.floor(n * 10 + 0.5) / 10, of = of,
      done = p.goals.done[g.id] == true }
  end
  for id in pairs(p.journal) do out.likes[id] = M.favourite(id) end
  return out
end

-- The way to a market (its id): BeamNG.Earth's GPS, or the game's own signs on the road. True, or false and why.
function M.gps(id)
  local api = cx.earth('gps')
  for _, e in ipairs(cx.sites()) do
    local s = e.site
    if s.id == id then
      local signs = rawget(_G, 'core_groundMarkers')
      if not (api and s.lat) and signs and signs.setPath and not cx.earth('transform') then
        return pcall(signs.setPath, vec3(e.pos.x, e.pos.y, e.pos.z or 0), { clearPathOnReachingTarget = true }) == true, s.name
      end
      if not (api and s.lat) then return false, 'No way there is known' end
      local ok, why = api.gpsSet(s.slat or s.lat, s.slon or s.lon, s.name)
      return ok == true, ok and s.name or (why or 'The GPS has no route there')
    end
  end
  return false, 'No such market'
end

return M
