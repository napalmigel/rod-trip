-- The list "Surprise me" draws from (trip/begins.lua), looked up in BeamNG.Earth's own data, place by place: is it where the list says, are petrol and water within 5 km, and does a road
-- of four legs come out of there (atlas.ask, the very one the game plans)? tools/dev/begins.py puts this checkout's modules before it (SOURCE), sends it once and then calls
-- begins_check() till it says "done". Nothing is moved and the game's own copy of the mod isn't touched, so it can run beside somebody else's test: one question at a time.
-- BeamNG.Earth knows the towns only of regions it has on the disk. Asking 'where is this?' (its status bar's question) fetches a region; the answer is kept from the bar (MINE), or
-- everybody in that game would read they're in Peru. The wrapper goes with begins_check's last call.
-- SOURCE: { [module's name] = its text }; ONLY: { [place's name] = true } or nil for all.
local ROADS, WAIT_S, MINE = 2, 25, 910000
local bar = require('beamngEarth/statusbar')
local net = require('beamngEarth/net')
local wheres, barResult = {}, rawget(_G, 'begins_bar') or bar.onResult
rawset(_G, 'begins_bar', barResult)
bar.onResult = function(msg)
  if type(msg) == 'table' and (tonumber(msg.id) or 0) >= MINE then wheres[msg.id] = wheres[msg.id] or {} for k, v in pairs(msg) do wheres[msg.id][k] = v end return end
  return barResult(msg)
end
local core, real = beamngEarth_core, beamngEarth_api
local queue, flying = {}, nil

-- The API, its questions in a row: the next goes when the one before is answered, or after WAIT_S.
local function ask(fn, ...)
  local args = { ... }
  queue[#queue + 1] = { fn = fn, args = args }
  return #queue
end
local function step()
  if flying and os.clockhp() - flying.t0 > WAIT_S then
    local f = flying
    flying = nil
    f.back({ error = 'no answer' })
  end
  if flying or #queue == 0 then return end
  local q = table.remove(queue, 1)
  local lat, lon, opts, back = unpack(q.args)
  local me = { t0 = os.clockhp(), back = back }
  flying = me
  local ok = real[q.fn](lat, lon, opts, function(r)
    if flying == me and not (r and r.pending) then flying = nil end
    if not me.over then back(r) end
    if not (r and r.pending) then me.over = true end
  end)
  if not ok then flying = nil back({ error = 'refused' }) end
end
local api = setmetatable({ places = function(...) return ask('places', ...) end, towns = function(...) return ask('towns', ...) end }, { __index = real })
local G = setmetatable({ beamngEarth_api = api, beamngEarth_core = core, beamngEarth_settings = beamngEarth_settings, getCurrentLevelIdentifier = getCurrentLevelIdentifier }, { __index = _G })
G._G = G
local mine = {}
G.require = function(name)
  if not SOURCE[name] then return require(name) end
  if mine[name] == nil then
    local f = assert(loadstring(SOURCE[name], name))
    mine[name] = setfenv(f, G)()
  end
  return mine[name]
end
local atlas, whereto = G.require('beamngFishing/trip/atlas'), G.require('beamngFishing/trip/whereto')
local list = G.require('beamngFishing/trip/begins')

local function dice(seed) return function() seed = (seed * 16807) % 2147483647 return seed / 2147483647 end end
local function km(m) return math.floor(m / 100 + 0.5) / 10 end
local out, at, now, geo = {}, 0, nil, MINE + math.floor(os.clockhp()) * 100

-- What's asked of a place, one after the other: each step calls on() when it has its answer.
local function near(kinds, key)
  return function(r, on)
    whereto.find(r.lat, r.lon, kinds, whereto.PETROL_M, function(m, w)
      r[key] = m and km(m) or m == nil and 'nobody knows' or 'none'
      if m then r[key .. 'Name'] = tostring(w.name) .. ', ' .. tostring(w.category) end
      on()
    end)
  end
end
local function road(n)
  return function(r, on)
    atlas.ask(4, dice(n * 7919 + 11), function(got, why)
      local e = { why = why, legs = {} }
      for i, s in ipairs(got and got.stops or {}) do e.legs[i] = { name = s.name, km = km(s.m), kind = s.kind } end
      r.roads[n] = e
      on()
    end, { name = r.name, lat = r.lat, lon = r.lon })
  end
end
-- (what it's called there, and with it the region's towns on the disk: asked till they are)
local TOWNS_S = 60
local function region(r, on)
  geo = geo + 1
  local id, t0, asked = geo, os.clockhp(), 0
  net.send({ type = 'where', id = id, lat = r.lat, lon = r.lon, online = true })
  now.poll = function()
    if os.clockhp() - asked < 2 then return end
    asked = os.clockhp()
    api.towns(r.lat, r.lon, { radius = 40000, limit = 400 }, function(a)
      if not now or now.r ~= r or not now.poll then return end
      local n = #(a and a.towns or {})
      local still = n > 0 and n == r.towns and os.clockhp() - t0 > 8       -- (a border near: the other country's part never comes)
      r.towns = n
      if wheres[id] and wheres[id].place and (a and a.complete == true or still) or os.clockhp() - t0 > TOWNS_S then
        local w = wheres[id] or {}
        r.towns, r.whole, r.place, now.poll = #(a and a.towns or {}), a and a.complete == true, table.concat({ w.place or '?', w.region or '?', w.country or '?' }, ', '), nil
        on()
      end
    end)
  end
end
local STEPS = { near({ 'gas_station' }, 'petrol'), near(atlas.WATER, 'water'), 'name', region }
for n = 1, ROADS do STEPS[#STEPS + 1] = road(n) end

local function on()
  now.step, now.t0 = now.step + 1, os.clockhp()
  local s = STEPS[now.step]
  if not s then
    now = nil
    jsonWriteFile('/settings/begins_report.json', out, true)       -- (after each: that game may be closed on us)
    return
  end
  local of, i = now, now.step
  if s ~= 'name' then return s(now.r, function() if now == of and now.step == i then now.go = true end end) end
  geo = geo + 1
  core.requestGeocode(geo, now.r.name .. ', ' .. now.r.land:match('[^,]+$'):gsub('^ ', ''), now.r.lat, now.r.lon)
end

function begins_check()
  pcall(atlas.update)
  step()
  if now and now.poll then now.poll() end
  if now and STEPS[now.step] == 'name' then
    local g = core.takeGeocode(geo)
    if g then
      local m, w = whereto.nearest(now.r, g.results)
      now.r.off, now.r.found = m and km(m) or nil, w and tostring(w.name or w.label or w.text) or tostring(g.error)
      now.go = true
    end
  end
  if now and (now.go or os.clockhp() - now.t0 > 90) then
    if not now.go then now.r.late = (now.r.late or 0) + 1 queue = {} end
    now.go, now.poll = nil, nil
    on()
  end
  while not now do
    at = at + 1
    local p = list[at]
    if not p then
      bar.onResult = barResult
      rawset(_G, 'begins_bar', nil)
      return 'done'
    end
    if not ONLY or ONLY[p.name] then
      now = { r = { name = p.name, land = p.land, lat = p.lat, lon = p.lon, roads = {} }, step = 0, t0 = os.clockhp() }
      out[#out + 1] = now.r
      on()
    end
  end
  return string.format('%d of %d: %s', at, #list, now.r.name)
end
return begins_check()
