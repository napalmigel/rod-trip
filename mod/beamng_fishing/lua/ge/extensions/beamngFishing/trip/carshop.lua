-- Cars for money, where they really are (the phone's Cars page, CarsApp.vue): used ones stand at petrol stations, at markets and at the dealers a map has, made when you come near and slow down; you look
-- at one, under its bonnet too, and pay at the car (E, twice). Till then its battery is off and nothing comes off it. A new one is ordered on the phone and stands at your next stop when you get there. Yours
-- is offered on the phone and somebody answers after a while; a place that sells cars takes it at once, for less.
-- The rules (what stands where, what it's like, what it costs): carsale.lua. Of the list only the very few things are kept that the days don't say: state.sale = { gone = { [key] = day }, asks = { [car's id]
--   = { s (when it was offered), ask, at, price, from } }, order = { model, config, name, year, price, paint } }. career.lua sets it up; game-side.
local rules = require('beamngFishing/trip/carsale')
local wrecks = require('beamngFishing/trip/wrecks')
local versions = require('beamngFishing/trip/versions')
local atlas = require('beamngFishing/trip/atlas')
local M = {}

M.SEE_M, M.GONE_M = 170, 240  -- m from its place: it's there from this near, and away again beyond this (BeamNG.Earth's solid ground may end 250 m from you: one left standing there fell through it)
M.SLOW_MS = 9                 -- m/s: made only when you're no faster than this (a car made stops the game for a moment) ...
M.CLOSE_M = 70                -- m: ... or this near
M.EVERY_S = 2.5               -- s between two of them
M.PLACE_M, M.LEAST_M = 75, 9  -- m from the pumps or the stand it stands at most, at least
M.DOORS_M, M.TAIL_M, M.NOSE_M = 0.9, 1.2, 6 -- m between two cars side by side; behind one another; before one's nose, to drive off
M.FAR_M = 14000               -- m: farther ones aren't on the list
M.DEAL_M = 70                 -- m from such a place, you and your car: they take it at once
M.STOP_M = 190                -- m from your next stop: what you ordered is there
M.LOOK_M = 2.4                -- m from your eyes to its side
M.SURE_S = 5                  -- s in which E pressed again buys it
M.ASK_S = 25                  -- s between two looks at your cars' gearboxes
M.LIST_S = 4                  -- s the list is good for
M.NOT_YET = {}                -- { [model] = true }: not for sale. What wouldn't last (a Bolide was it till 0.4.0-beta.4: bfishCouple.lua)
M.PLACES_WITH = 6             -- with others a place has as many cars as if there were so many such places: each game knows its own number of them on the planet, and all must see the same cars
M.ELSEWHERE_M = 1.5           -- m: a used one stands elsewhere than its place is written down
M.READ_MS = 3                 -- ms a time for reading which new cars this game has

local cx, get, api = nil, nil, nil
local out = {}                -- those that stand in the world: key -> rec
local cache, cacheT, places, placesT = nil, -1e9, {}, -1e9
local madeT, sure = 0, nil
local news = nil              -- the new ones there are in this game (carsale.new's cars), read a few models at a time; reading: those to come

local function sale() local s = get() if not s then return nil end s.sale = s.sale or {} s.sale.gone, s.sale.asks = s.sale.gone or {}, s.sale.asks or {} return s.sale end
local function seed() return (cx.trip() or {}).seed or 1 end
local function prices() local _, how = get() return how and how.prices or 1 end
local function gap(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end
local function obj(id) return id and be:getObjectByID(id) or nil end
local function you() local v = getPlayerVehicle(0) return v end

------------------------------------------------------------------------------------------
-- the game's own cards

local function config(model, id)
  local m = versions.game and versions.game.model(model)
  return m and m.configs and m.configs[id] or nil, m
end
-- What one like it cost new: the game's $.
local function value(model, id)
  local c = config(model, id)
  local v = c and tonumber(c.Value)
  if v and v > 0 then return v end
  local l = {}
  for _, p in ipairs(versions.plain(model) or {}) do local x = config(model, p) if x and tonumber(x.Value) then l[#l + 1] = tonumber(x.Value) end end
  table.sort(l)
  return l[math.floor(#l / 2) + 1] or 20000
end
local BOX = { manual = 'manual', automatic = 'automatic', dct = 'double clutch', cvt = 'automatic', sequential = 'sequential' }
local DRIVE = { FWD = 'front', RWD = 'rear', AWD = 'all four', ['4WD'] = 'all four' }
local function facts(model, id)
  local c = config(model, id) or {}
  local l = {}
  local hp = tonumber(c.Power)
  if hp then l[#l + 1] = { k = 'horsepower', v = tostring(math.floor(hp + 0.5)) } end
  if type(c.Transmission) == 'string' then l[#l + 1] = { k = 'transmission', v = BOX[c.Transmission:lower()] or c.Transmission:lower() } end
  if type(c.Drivetrain) == 'string' then l[#l + 1] = { k = 'drive', v = DRIVE[c.Drivetrain] or c.Drivetrain } end
  return l
end
local function picture(model, id)
  local c, m = config(model, id)
  local p = c and c.preview or m and m.model and m.model.preview
  return type(p) == 'string' and p or nil
end

-- The new ones there are: some models each time, for READ_MS at most, none while you drive fast. True once they're all read.
local reading
local readOne
local function readNews()
  local t0 = os.clock()
  repeat if readOne() then return true end until (os.clock() - t0) * 1000 > M.READ_MS
  return false
end
function readOne()
  if news and not reading then return true end
  if not reading then
    news, reading = {}, {}
    for name in pairs(versions.game and versions.game.models() or {}) do reading[#reading + 1] = name end
    table.sort(reading)
  end
  local name = table.remove(reading)
  if not name then reading = nil return true end
  local m = versions.game.model(name)
  local i = m and m.model or {}
  if (i.Type == 'Car' or i.Type == 'Truck') and not i.isAuxiliary and not M.NOT_YET[name] then
    local want = {}
    for _, id in ipairs(versions.plain(name) or {}) do want[id] = true end
    for _, v in ipairs(versions.list(name)) do if v.kind == 'sport' or v.kind == 'turbo' or v.kind == 'strong' then want[v.id] = true end end
    for id in pairs(want) do
      local c = m.configs[id]
      local y = type(c) == 'table' and (type(c.Years) == 'table' and c.Years or type(i.Years) == 'table' and i.Years) or {}
      if c and tonumber(c.Value) and (tonumber(c.Weight) or 0) < versions.HEAVY then
        news[#news + 1] = { model = name, config = id, value = tonumber(c.Value), since = tonumber(y.max) or 0, n = tonumber(c.Population) or 100, name = api.nameOf(name) }
      end
    end
  end
  return false
end

------------------------------------------------------------------------------------------
-- where they stand

-- The places that sell cars: { { id, name, x, y, z } ... }.
local function sites()
  if cx.clock() - placesT < M.LIST_S * 3 then return places end
  placesT = cx.clock()
  local l, by = {}, {}
  for _, p in ipairs(api.pumps()) do
    local id = 'pump:' .. tostring(p.key or p.name)
    local s = by[id]
    if not s then s = { id = id, name = p.name, x = 0, y = 0, z = p.z, n = 0 } by[id], l[#l + 1] = s, s end
    s.x, s.y, s.n = s.x + p.x, s.y + p.y, s.n + 1
  end
  for _, s in ipairs(l) do s.x, s.y = s.x / s.n, s.y / s.n end
  for _, s in ipairs(api.markets()) do l[#l + 1] = s end
  for _, s in ipairs(api.dealers()) do l[#l + 1] = s end
  table.sort(l, function(a, b) return a.id < b.id end)
  places = l
  return l
end

local function often()
  local level = getCurrentLevelIdentifier and getCurrentLevelIdentifier() or nil
  return wrecks.often(level, nil, api.side())
end

local function models()
  local l = {}
  for _, m in ipairs(wrecks.MODELS) do if not M.NOT_YET[m.model] then l[#l + 1] = m end end
  return l
end

-- (with others: an offer's key as the server takes one, without a station's spaces)
local function tag(key) return 's:' .. (key:gsub('[^%w_%-%.:,/#+]', '_'):sub(1, 70)) end

-- Every used one that stands somewhere now: { { key, site, rec, price } ... }, the nearest first.
local recs = {}               -- key -> its record, as long as it's on the list
local function offers(pos)
  if cache and cx.clock() - cacheT < M.LIST_S then
    for _, e in ipairs(pos and cache or {}) do e.d = gap(e.site, pos) end
    return cache
  end
  local s = sale()
  if not s then return {} end
  local day, l, keep = api.day(), {}, {}
  for _, site in ipairs(sites()) do
    local d = pos and gap(site, pos) or 0
    if d < M.FAR_M then
      for _, e in ipairs(rules.at(seed(), site.id, day, cx.commons.on() and M.PLACES_WITH or #sites(), site.dealer)) do
        if not s.gone[e.key] and not cx.commons.note(tag(e.key)) then
          local rec = out[e.key] or recs[e.key] or rules.used(seed(), e.key, models(), often())
          if rec and rec.model and versions.there(rec.model) then
            keep[e.key] = rec
            rec.price = rec.price or rules.round(rules.worth(rec, value(rec.model, rec.config), prices()))
            l[#l + 1] = { key = e.key, site = site, rec = rec, price = rec.price, d = d }
          end
        end
      end
    end
  end
  for k, day0 in pairs(s.gone) do if day - (tonumber(day0) or 0) > rules.DAYS[2] + 1 then s.gone[k] = nil end end
  table.sort(l, function(a, b) if a.d ~= b.d then return a.d < b.d end return a.key < b.key end)
  recs, cache, cacheT = keep, l, cx.clock()
  return l
end
local function stale() cache = nil end
-- (with others: somebody else bought it)
function M.soldTo(id)
  for key, rec in pairs(out) do
    if tag(key) == 's:' .. id and rec.owner == 'sale' then
      if rec.vid then pcall(cx.cars.remove, rec) end
      out[key] = nil
    end
  end
  stale()
end

-- Is one car (at its middle, half as big as h, facing f) in the way of another there: beside it no doors would open, before it nobody drives off? All { x, y }; h, k: { across, along }. Pure.
function M.inWay(p, f, h, q, g, k)
  local function from(a, af, ah, b, bh)                  -- (b from a, along and across a's way)
    local dx, dy = b[1] - a[1], b[2] - a[2]
    local along, across = dx * af[1] + dy * af[2], math.abs(dx * af[2] - dy * af[1])
    if across > ah[1] + bh[1] + M.DOORS_M then return false end
    if math.abs(along) < ah[2] + bh[2] + M.TAIL_M then return true end
    return along > 0 and along < ah[2] + bh[2] + M.NOSE_M and across < ah[1] + bh[1]
  end
  local function turned(e, a, b) local c = math.abs(a[1] * b[1] + a[2] * b[2]) local d = math.sqrt(math.max(0, 1 - c * c)) return { e[1] * c + e[2] * d, e[2] * c + e[1] * d } end      -- (as big as it is along the other's way)
  return from(p, f, h, q, turned(k, f, g)) or from(q, g, k, p, turned(h, f, g))
end

local HALF = { 1.0, 2.6 }     -- m: half a car, across and along
local function free(x, y, f)
  local skip = require('beamngFishing/trunk').SKIP
  for i = 0, be:getObjectCount() - 1 do
    local o = be:getObject(i)
    if o and not skip[o:getJBeamFilename()] and o.getSpawnWorldOOBB and not (o.getActive and not o:getActive()) then
      local bb = o:getSpawnWorldOOBB()
      local c, h, d = bb:getCenter(), bb:getHalfExtents(), o:getDirectionVector()
      local l = math.max(0.01, math.sqrt(d.x * d.x + d.y * d.y))
      if M.inWay({ x, y }, f, HALF, { c.x, c.y }, { d.x / l, d.y / l }, { h.x, h.y }) then return false end
    end
  end
  return api.free == nil or api.free(vec3(x, y, 0))
end

-- A free place for a car near a point, from which it can drive off: rec.at gets it. True, or false: there's none.
local function stands(rec, p, least)
  local z = p.z or be:getSurfaceHeightBelow(vec3(p.x, p.y, 5000))
  local s = z and z > -1e5 and api.standing(vec3(p.x, p.y, z), M.PLACE_M, least or M.LEAST_M)
  if not s then return false end
  local ahead = quat(s.q[1], s.q[2], s.q[3], s.q[4]) * vec3(0, 1, 0)
  local l = math.max(0.01, math.sqrt(ahead.x * ahead.x + ahead.y * ahead.y))
  local f = { ahead.x / l, ahead.y / l }
  local tries = {}
  for a = -4, 4 do for b = -5, 5 do tries[#tries + 1] = { a * 3.6, b * 4.5, math.abs(a) * 3.6 + math.abs(b) * 4 } end end
  table.sort(tries, function(a, b) if a[3] ~= b[3] then return a[3] < b[3] end if a[1] ~= b[1] then return a[1] < b[1] end return a[2] < b[2] end)
  for _, t in ipairs(tries) do
    local x, y = s.pos.x + f[2] * t[1] + f[1] * t[2], s.pos.y - f[1] * t[1] + f[2] * t[2]
    if free(x, y, f) then
      local g = api.fits(x, y, s.pos.z + 2.5, f[1], f[2])
      if g and math.abs(g - s.pos.z) < 1.2 then
        rec.at = { x = x, y = y, z = g + 0.1, qx = s.q[1], qy = s.q[2], qz = s.q[3], qw = s.q[4], level = getCurrentLevelIdentifier and getCurrentLevelIdentifier() or nil }
        return true
      end
    end
  end
  return false
end

-- A used one's gearbox has suffered what its bar says: given to the car once, when it's first made, the game's own way; from then on it's in the shape the game writes down with the car.
local GEARS = "if not bfishGearbox then extensions.load('bfishGearbox') end if bfishGearbox then bfishGearbox."
-- Its dents as well (fresh: a car just made, not one the workshop has rebuilt): one you bought and never drove has no shape written down yet, and came back smooth.
-- Both a moment later: its physics have to be there, and the workshop first gives every part of a car just made the wear of its km (bfishShop.dress), a gearbox its health back with it.
local dressing = {}           -- { vid, t, rec, dents }
function M.worn(vid, rec, fresh)
  local dents = fresh and rec.dress and rec.dress.hits and tostring(rec.id):find('^sale') and true or nil
  if not rec.shape and (dents or rec.gearbox and (rec.gearbox.harm or 1) > 1) then dressing[#dressing + 1] = { vid = vid, t = 1.2, rec = rec, dents = dents } end
end
-- ... and every now and then a car of yours says how its gearbox is by now.
local askT = 0
local function ask(state)
  askT = askT - 1
  if askT > 0 then return end
  askT = M.ASK_S
  for _, r in pairs(state.mine) do if r.vid and obj(r.vid) and not cx.cars.busy(r.vid) then cx.tell(r.vid, GEARS .. 'tell() end') end end
end
function M.says(rec, d)
  if not (rec and type(d.gearbox) == 'table') then return false end
  for _, x in ipairs(dressing) do if x.rec == rec then return true end end      -- (it doesn't know yet how worn it is)
  rec.gearbox = d.gearbox
  return true
end

local function put(rec)
  rec.vid = nil
  local ok, vid = pcall(cx.cars.spawn, rec)
  if not (ok and vid) then return nil end
  return vid
end

local function away(key)
  local rec = out[key]
  if rec and rec.owner == 'sale' and rec.vid then pcall(cx.cars.remove, rec) end
  out[key] = nil
end

-- With others it stands where the first of you found room for it (v:<offer>). { x, y, z, lat, lon, h, q = { x, y, z, w } }
local function noted(key)
  local n = cx.commons.note('v' .. tag(key):sub(2))
  if type(n) ~= 'table' or type(n.q) ~= 'table' then return nil end
  local x, y, z = n.x, n.y, n.z
  if atlas.here() and n.lat then x, y, z = atlas.toGame(n.lat, n.lon, n.h or 0) end
  return x and { x = x, y = y, z = z, qx = n.q[1], qy = n.q[2], qz = n.q[3], qw = n.q[4], level = getCurrentLevelIdentifier and getCurrentLevelIdentifier() or nil } or nil
end
local function noteAt(key, a)
  local lat, lon, h = nil, nil, nil
  if atlas.here() then lat, lon, h = atlas.toGeo(a.x, a.y, a.z) end
  cx.commons.put('v' .. tag(key):sub(2), { x = a.x, y = a.y, z = a.z, lat = lat, lon = lon, h = h, q = { a.qx, a.qy, a.qz, a.qw } })
end
-- (another's word came later than ours stood there: put there anew)
function M.placed(id)
  for key, rec in pairs(out) do
    if tag(key) == 's:' .. id and rec.owner == 'sale' and rec.at then
      local a = noted(key)
      if a and gap(a, rec.at) > M.ELSEWHERE_M then away(key) end
    end
  end
end

local function make(e)
  local rec = e.rec
  local there = noted(e.key)
  if there then rec.at = there
  elseif not stands(rec, e.site) then sale().gone[e.key] = api.day() stale() return      -- (nowhere to stand it: nobody sells one there)
  elseif cx.commons.on() then noteAt(e.key, rec.at) end
  -- (its battery is off its clamp till it's paid for)
  rec.charge, rec.fluids.battery = rec.charge or rec.fluids.battery, 0.01
  if put(rec) then out[e.key] = rec else sale().gone[e.key] = api.day() end
end

------------------------------------------------------------------------------------------
-- bought

local function mine(rec)
  local state = get()
  rec.owner, rec.kind = 'you', nil
  state.mine[rec.id], state.log.cars = rec, state.log.cars + 1
  cx.emit('adopted', rec)
  api.book(rec)
end

local buying = nil
local function buy(key, sure_)
  local rec = out[key]
  local s = sale()
  if not (rec and s) then return end
  -- (with others: the first who pays has it)
  if cx.commons.on() and not sure_ then
    if buying == key or rec.price > cx.P().money then return end
    buying = key
    cx.commons.took(tag(key), { kind = 'car', rec = rec }, function(ok) buying = nil if ok then buy(key, true) end end)
    return
  end
  if not api.pay(rec.price, rec.full) then cx.banner(string.format('$%d short', rec.price - cx.P().money), 'fail') return end
  out[key], s.gone[key] = nil, api.day()
  local fl = cx.area('fluids')
  rec.fluids.battery, rec.charge = rec.charge or 0.85, nil
  if fl and fl.apply and rec.vid then fl.apply(rec.vid, { battery = rec.fluids.battery }) end
  rec.price = nil
  mine(rec)
  stale()
  cx.sfx.play('goal')
  api.say(api.short(rec.name) .. ' bought')
  cx.save()
end

-- The one you ordered, at your stop.
local function deliver(stop)
  local s = sale()
  local o = s and s.order
  if not (o and stop and stop.x) then return false end
  local paint = o.paint or { 0.6, 0.6, 0.6 }
  local rec = { id = 'new' .. math.floor(wrecks.dice(seed(), 'order:' .. o.model .. ':' .. (get().log.cars or 1) .. ':' .. api.day())() * 1e8), model = o.model, config = o.config, name = o.name,
    full = string.format("%s '%02d", o.name, o.year % 100), year = o.year, km = 7, looks = 1, units = {}, off = {}, engine = { gasket = false, rings = false, bearings = false, km = 7 },
    fluids = { fuel = 1, oil = 1, coolant = 1, water = 0, battery = 1 },
    paint = { baseColor = { paint[1], paint[2], paint[3], 1 }, metallic = o.metal or 0.35, roughness = 0.3, clearcoat = 0.9, clearcoatRoughness = 0.05 } }
  for _, u in ipairs(wrecks.UNITS) do rec.units[u] = { cond = 1, km = 7 } end
  if not stands(rec, stop, 6) then return false end
  mine(rec)
  if not put(rec) then get().mine[rec.id] = nil return false end
  s.order = nil
  api.say(string.format('New %s delivered', api.short(o.name)), 10)
  cx.sfx.play('goal')
  cx.save()
  return true
end

------------------------------------------------------------------------------------------
-- yours, sold

-- Why it can't be sold just now, or nil.
local function wont(rec)
  local v = you()
  if v and rec.vid == v:getId() then return 'Get out first' end
  if rec.vid and cx.cars.busy(rec.vid) then return 'Busy' end
  local c = (cx.P().cars or {})[rec.id]
  local n = 0
  for _, t in ipairs(c and c.things or {}) do if not (t.rec and t.rec.id == 'catalogue') then n = n + 1 end end      -- (its own parts catalogue goes with it)
  if n > 0 then return n == 1 and 'Unload first: 1 thing' or string.format('Unload first: %d things', n) end
end

local function sell(rec, price, who)
  local state, p = get(), cx.P()
  if rec.vid and obj(rec.vid) then cx.cars.remove(rec) end
  state.mine[rec.id] = nil
  if p.cars then p.cars[rec.id] = nil end
  if state.last == rec.id then state.last = nil end
  sale().asks[rec.id] = nil
  require('beamngFishing/profile').earn(p, price)
  cx.emit('sold', rec, price, who)
  cx.sfx.play('sell')
  cx.banner(string.format('%s sold · +$%d', rec.full or rec.name, price))
  stale()
  cx.save()
end

local function yours(rec) return rules.yours(rec, value(rec.model, rec.config), prices()) end

-- Is there a place that sells cars where you and that car stand: its name, or nil.
local function dealer(pos, rec)
  local at = rec.vid and obj(rec.vid) and obj(rec.vid):getPosition() or rec.at
  for _, s in ipairs(at and at.x and sites() or {}) do if gap(s, pos) < M.DEAL_M and gap(s, at) < M.DEAL_M then return s.name end end
end

------------------------------------------------------------------------------------------
-- now and then

function M.slow(dt, pos, speed)
  local state = get()
  local s = state and state.mine and pos and sale()
  if not s then return end
  madeT = madeT - dt
  ask(state)
  for i = #dressing, 1, -1 do
    local d = dressing[i]
    d.t = d.t - dt
    if d.t <= 0 and not cx.cars.busy(d.vid) then
      table.remove(dressing, i)
      local g = d.rec.gearbox
      if obj(d.vid) and g and (g.harm or 1) > 1 then cx.tell(d.vid, string.format('%sset(%.3f,%.1f) end', GEARS, g.harm, g.km or d.rec.km or 0)) end
      if obj(d.vid) and d.dents then
        cx.tell(d.vid, string.format("extensions.load('bfishWreck') if bfishWreck then bfishWreck.dress(%s, %d) end", serialize({ hits = d.rec.dress.hits, flat = {}, open = {} }), d.rec.seed or 1))
      end
    end
  end
  -- somebody answers, or thinks better of it
  for id, a in pairs(s.asks) do
    local rec = state.mine[id]
    if not rec or rec.owner ~= 'you' then s.asks[id] = nil
    elseif not a.told and cx.clock() >= a.at then
      a.told, a.till = true, api.day() + rules.STANDS_DAYS
      api.say(string.format('Offer: $%d for the %s · phone (K)', a.price, api.short(rec.name)), 10)
      cx.touch()
    elseif a.told and api.day() > a.till then
      local new = rules.answer(seed(), id, cx.clock(), a.ask)
      s.asks[id] = { s = cx.clock(), ask = a.ask, at = new.at, price = new.price, from = new.from }
    end
  end
  if (speed or 0) < M.SLOW_MS then readNews() end
  if s.order and madeT <= 0 then
    local g = api.goal()
    if g and g.x and gap(g, pos) < M.STOP_M and (speed or 0) < 2 * M.SLOW_MS then madeT = M.EVERY_S if deliver(g) then return end end
  end
  -- those that stand near: made; those far behind: gone
  local there = {}
  for _, e in ipairs(offers(pos)) do there[e.key] = e end
  for key, rec in pairs(out) do
    local v = you()
    local d = rec.at and gap(rec.at, pos) or 0
    if d > M.GONE_M or not there[key] and d > 60 and not (v and v:getId() == rec.vid) then away(key) end
  end
  if madeT > 0 or not cx.items.canSpawn() then return end
  for _, e in ipairs(offers(pos)) do
    if not out[e.key] and e.d < M.SEE_M and (e.d < M.CLOSE_M or (speed or 0) < M.SLOW_MS) then
      madeT = M.EVERY_S
      make(e)
      return
    end
  end
end
-- (you reached a stop: what was ordered to it, if it isn't there yet)
function M.arrived(stop) deliver(stop) end

------------------------------------------------------------------------------------------
-- looked at

local function km(n) return (tostring(math.floor(n + 0.5)):reverse():gsub('(%d%d%d)', '%1 '):reverse():gsub('^ ', '')) end

function M.of(vid) for key, rec in pairs(out) do if rec.vid == vid then return key, rec end end end

local looker = { order = 35, look = function(camPos, camFwd, carrying)
  if not next(out) then return nil end
  local car = require('beamngFishing/trunk').lookAt(camPos, camFwd, M.LOOK_M)
  local key, rec = nil, nil
  if car then key, rec = M.of(car.id) end
  if not key then return nil end
  if sure and (sure.key ~= key or cx.clock() - sure.t > M.SURE_S) then sure = nil end
  return { name = rec.full, detail = km(rec.km) .. ' km', level = (rules.whole(rec)),        -- (its bar as on the phone; the price stands by the key)
    keys = { { key = 'E', text = sure and string.format('Confirm · $%d', rec.price) or string.format('Buy · $%d', rec.price) } },
    use = function()
      if rec.price > cx.P().money then cx.banner(string.format('$%d short', rec.price - cx.P().money), 'fail') return end
      if not sure then sure = { key = key, t = cx.clock() } cx.send() return end
      sure = nil
      buy(key)
    end }
end }

------------------------------------------------------------------------------------------
-- the phone


-- The page: { list = { a car: { id, kind = 'used' | 'new' | 'mine', name, sub, pic, price, whole (0..1), bars ({ k, v }), facts, line (where yours is), short, d, at, here, asks, offer, now } ... }, next, waits }.
function M.view(pos)
  local state = get()
  local s = state and state.mine and sale()
  if not s then return nil end
  readNews()                                             -- (somebody looks at the page: they're read quicker)
  local l, money = {}, cx.P().money
  for i, e in ipairs(offers(pos)) do
    if i <= rules.MOST then
      local r = e.rec
      local whole, bars = rules.whole(r)
      l[#l + 1] = { id = e.key, kind = 'used', name = r.name, sub = string.format('%d · %s km', r.year, km(r.km)), pic = picture(r.model, r.config), price = e.price, whole = whole, bars = bars,
        facts = facts(r.model, r.config), short = e.price > money and e.price - money or nil, d = api.km(e.d), at = e.site.name, here = e.d < M.PLACE_M or nil }
    end
  end
  local day = api.day()
  for _, c in ipairs(news and not reading and rules.new(seed(), day, news) or {}) do
    local p = rules.priceNew(c.value, prices())
    l[#l + 1] = { id = c.model .. '/' .. c.config, kind = 'new', name = c.name, sub = math.min(c.since, 2026) .. ' · new', pic = picture(c.model, c.config), price = p,
      facts = facts(c.model, c.config), short = p > money and p - money or nil }
  end
  local own = {}
  for id, r in pairs(state.mine) do if r.owner == 'you' then own[#own + 1] = { id = id, rec = r } end end
  table.sort(own, function(a, b) return a.id < b.id end)
  for _, e in ipairs(own) do
    local r = e.rec
    local ask, now = yours(r)
    local a = s.asks[e.id]
    local whole, bars = rules.whole(r)
    local at = r.vid and obj(r.vid) and obj(r.vid):getPosition() or r.at
    local d = pos and at and at.x and gap(at, pos)
    l[#l + 1] = { id = e.id, kind = 'mine', name = r.name and r.name ~= r.model and r.name or api.nameOf(r.model), sub = (r.year and r.year .. ' · ' or '') .. km(r.km or 0) .. ' km', pic = picture(r.model, r.config), price = a and a.ask or ask or 0, whole = whole, bars = bars, line = d and (d < 12 and 'Here' or api.km(d)) or nil, facts = facts(r.model, r.config), asks = a and true or nil, none = not ask or nil,
      offer = a and a.told and { price = a.price, from = a.from, till = a.till <= day and 'till midnight' or 'till tomorrow' } or nil, now = now and pos and dealer(pos, r) and now or nil }
  end
  local g = api.goal()
  return { list = l, next = g and g.name or nil, waits = s.order and s.order.name or nil, reads = (not news or reading) and true or nil }
end

local function find(id) for _, e in ipairs(offers()) do if e.key == id then return e end end end

-- What's pressed there. True, or false and why.
function M.ui(what, id)
  local state = get()
  local s = state and state.mine and sale()
  if not s then return false, 'Not on the road' end
  if what == 'carway' then
    local e = find(id)
    if not e then return false, 'Already gone' end
    local at = e.rec.vid and e.rec.at or e.site
    return api.way(at, e.rec.name)
  elseif what == 'carorder' then
    if s.order then return false, 'One order at a time' end
    local g = api.goal()
    if not g then return false, 'Needs: a next stop' end
    for _, c in ipairs(news and not reading and rules.new(seed(), api.day(), news) or {}) do
      if c.model .. '/' .. c.config == id then
        local look = versions.look(c.model)
        if not look then return false, 'Sold out' end
        local p = rules.priceNew(c.value, prices())
        if not api.pay(p, c.name) then return false, string.format('$%d short', p - cx.P().money) end
        local card, m = config(c.model, c.config)
        local paint = card and versions.paints(card, m.model and m.model.paints, m.model and m.model.multiPaintSetups)
        s.order = { model = c.model, config = c.config, name = c.name, year = math.min(c.since, 2026), price = p, paint = paint and paint[1] or nil }
        cx.save()
        return true
      end
    end
    return false, 'Sold out'
  end
  local rec = state.mine[id]
  if not (rec and rec.owner == 'you') then return false, 'Not your car' end
  if what == 'carask' then
    local ask = yours(rec)
    if not ask then return false, 'No buyers' end
    local a = rules.answer(seed(), id, cx.clock(), ask)
    s.asks[id] = { s = cx.clock(), ask = ask, at = a.at, price = a.price, from = a.from }
    cx.touch()
    return true
  elseif what == 'carkeep' then s.asks[id] = nil cx.touch() return true end
  local no = wont(rec)
  if no then return false, no end
  if what == 'carsell' then
    local a = s.asks[id]
    if not (a and a.told) then return false, 'No offer yet' end
    sell(rec, a.price, a.from)
    return true
  elseif what == 'cardeal' then
    local pl = cx.player()
    local _, now = yours(rec)
    local who = now and pl and pl.pos and dealer(pl.pos, rec)
    if not who then return false, 'No dealer here' end
    sell(rec, now, who)
    return true
  end
  return false, 'Nothing'
end

------------------------------------------------------------------------------------------

function M.setup(c, stateFn, a)
  cx, get, api = c, stateFn, a
  c.commons = c.commons or require('beamngFishing/trip/commons')      -- (alone, and in the tests: it does nothing)
  -- (the career's own rule for years and km; its file asks for nothing of a career to be read)
  local ok, calc = pcall(require, 'career/modules/valueCalculator')
  if ok and type(calc) == 'table' and calc.getAdjustedVehicleBaseValue then
    local mine_ = rules.calc
    rules.calc = function(v, at)
      local fine, x = pcall(calc.getAdjustedVehicleBaseValue, v, { mileage = at.mileage, age = math.max(0, math.floor(at.age)) })
      return fine and tonumber(x) and x > 0 and x or mine_(v, at)
    end
  end
end
function M.on(is)
  if is then
    cx.hands.looker(looker)
    require('beamngFishing/outing').notFor = function(id) return M.of(id) ~= nil end
  else
    cx.hands.unregister(looker)
    require('beamngFishing/outing').notFor = nil
    for key in pairs(out) do if not cx.gone() then away(key) end end
    out, recs, dressing, sure, madeT = {}, {}, {}, nil, 0
    cache, placesT = nil, -1e9
    news, reading = nil, nil                             -- (another road may have other mods)
  end
end
-- (BeamNG.Earth's origin moved: they stand where they stood, by other numbers)
function M.rebased() for key in pairs(out) do away(key) end cache, placesT = nil, -1e9 end
M.dev = { out = function() return out end, offers = offers, make = make, buy = buy, deliver = deliver, news = function() return news, reading end, value = value, sites = sites }

return M
