-- Car parts for money, where they really are: a stand's two to four used ones on a tarpaulin beside it, and what you ordered (book.lua), on one by the stop's sign or that stand, the day
-- it's there. They are the things themselves, off no car (parts.loose), laid out when you come near: a ware is bought with E, what's paid is taken with E or lifted; till then the left
-- button doesn't carry it off. A catalogue for a car of yours that has none lies there for a dollar.
-- The rules, what lies there and how long an order waits: catalogue.lua. career.lua sets it up; game-side.
local cat = require('beamngFishing/trip/catalogue')
local wanted = require('beamngFishing/trip/wanted')
local book = require('beamngFishing/trip/book')
local M = {}

M.SEE_M = 75                -- m: laid out from this near ...
M.GONE_M = 150              -- ... and out of the world again beyond this
M.EVERY_S = 0.9             -- s between two things laid out (each is made in a tenth of a second or two)
M.OFF_M = 5.5               -- m from a stop's middle
M.BOOK_PRICE = 1
M.TARP = 'trip_tarp'
M.GAP_M = 0.18              -- m between two things on it
M.HALF = { 1.6, 0.62 }      -- m: half of it, along and across, that things are laid on

local cx, get, api = nil, nil, nil
local out = {}              -- what's laid out: key ('order:3', 'm4:2') -> { vids, group = { price, name, said, ... } }
local tarps = {}            -- place's key -> { x, y, z, a }
local madeT, readied = 0, {}

local function P() return cx.P() end
local function km(m) return api.km(m) end

------------------------------------------------------------------------------------------
-- where

local function ground(x, y, z)
  local g = be:getSurfaceHeightBelow(vec3(x, y, z + 1.6))
  return g and g > -1e5 and g or nil
end
-- How the ground lies at a place: it goes into it as n (which way is up there) and z.
local function lies(s)
  local E = 0.9
  local a, b, c, d = ground(s.x + E, s.y, s.z), ground(s.x - E, s.y, s.z), ground(s.x, s.y + E, s.z), ground(s.x, s.y - E, s.z)
  if not (a and b and c and d) or math.max(a, b, c, d) - math.min(a, b, c, d) > 1.2 then s.n = { 0, 0, 1 } return s end
  local x, y = (b - a) / (2 * E), (d - c) / (2 * E)
  local l = math.sqrt(x * x + y * y + 1)
  s.n, s.z = { x / l, y / l, 1 / l }, (a + b + c + d) / 4
  return s
end

-- Level ground r m from a point, turned from an angle on: { x, y, z, a }, or nil.
local function level(x, y, z, r, a)
  local best
  for k = 0, 7 do
    local b = a + k * math.pi / 4
    local px, py = x + math.cos(b) * r, y + math.sin(b) * r
    local lo, hi = 1e9, -1e9
    for _, d in ipairs({ { 0, 0 }, { 1, 0 }, { -1, 0 }, { 0, 0.8 }, { 0, -0.8 } }) do
      local g = be:getSurfaceHeightBelow(vec3(px + d[1], py + d[2], z + 3))
      if not g or g < -1e5 then lo = -1e9 break end
      lo, hi = math.min(lo, g), math.max(hi, g)
    end
    local off = lo > -1e8 and (hi - lo) + 0.3 * math.abs((lo + hi) / 2 - z) or 99
    if not best or off < best.off - 0.05 then best = { x = px, y = py, z = hi, a = b + math.pi, off = off } end
  end
  if best and best.off < 1.2 then return { x = best.x, y = best.y, z = best.z, a = best.a } end
end

-- The tarpaulin's place at a stand (site) or a stop (at), kept once it's found.
local function spotOf(keep, at, site)
  if keep.spot then return keep.spot end
  local s
  if site then
    local p, fwd = api.stand(site)
    if not p then return nil end
    local side = fwd:cross(vec3(0, 0, 1))
    for _, k in ipairs({ 2.9, -2.9, 3.6, -3.6 }) do
      local q = p + side * k - fwd * 0.4
      local g = be:getSurfaceHeightBelow(vec3(q.x, q.y, p.z + 1.5))
      if g and math.abs(g - p.z) < 0.9 then s = { x = q.x, y = q.y, z = g, a = math.atan2(fwd.y, fwd.x) } break end
    end
  elseif at and at.x then s = level(at.x, at.y, at.z, M.OFF_M, 0.9) end
  keep.spot = s and lies(s) or nil
  return keep.spot
end

------------------------------------------------------------------------------------------
-- the things

local function make(recipe, name)
  local loose = require('beamngFishing/trip/parts').loose
  local ok, rec = pcall(loose, recipe.unit or recipe.piece, recipe.model, recipe.cond, { config = recipe.config, parts = recipe.parts, piece = recipe.piece ~= nil })
  if ok and type(rec) == 'table' and rec.part == recipe.part then return rec end      -- (that very part, or none: never the ordinary one in its place)
  if log then log('W', 'beamngFishing', 'could not be made for sale: ' .. tostring(name) .. ': ' .. tostring(rec)) end
end

-- The next place on a tarpaulin for a thing (half its box): in rows from its back left corner, what's long along it, so that an exhaust doesn't lie across. c: { x, y, deep }, changed to
-- where the one after it goes. Its middle (along, across) and whether it's turned.
function M.next(c, half)
  local turned = half[2] > half[1] and half[2] > 0.5
  local a, b = turned and half[2] or half[1], turned and half[1] or half[2]
  if c.x > -M.HALF[1] and c.x + 2 * a > M.HALF[1] + 0.1 then c.x, c.y, c.deep = -M.HALF[1], c.y + c.deep + M.GAP_M, 0 end
  local x, y = c.x + a, c.y + b
  c.x, c.deep = c.x + 2 * a + M.GAP_M, math.max(c.deep, 2 * b)
  return x, y, turned
end
function M.corner() return { x = -M.HALF[1], y = -M.HALF[2], deep = 0 } end

-- One group laid out on the tarpaulin. spot: the place; from: next's c, where it begins. Where the one after it goes, or nil: nothing could be made.
local function lay(key, group, spot, from)
  local vids = {}
  local fwd = vec3(math.cos(spot.a), math.sin(spot.a), 0)
  local side = vec3(-fwd.y, fwd.x, 0)
  local c = { x = from.x, y = from.y, deep = from.deep }
  for i = 1, group.count or 1 do
    local rec
    if group.book then rec = { kind = 'camp', id = book.KIND, model = group.model }
    else rec = i == 1 and make(group.recipe, group.name) or vids[1] and deepcopy(cx.items.get(vids[1]).data) or nil end
    if not rec then break end
    if not group.book and rec.name ~= group.name then rec.what = rec.what or group.name end      -- (which one it is: its card says it from now on)
    local half = rec.half or { 0.14, 0.14, 0.01 }
    local x, y, turned = M.next(c, half)
    local p = vec3(spot.x, spot.y, spot.z) + side * x + fwd * y
    p.z = (ground(p.x, p.y, spot.z) or spot.z) + 0.06
    -- (the game puts a thing down by its first corner, its back towards dir: half its box back from its middle)
    local dir = turned and side or fwd
    p = p - vec3(-dir.y, dir.x, 0) * half[1] + dir * half[2]
    rec.key, rec.find, rec.sale = 'sale:' .. key .. ':' .. i, 'sale:' .. key, key
    local ok, vid = pcall(cx.items.spawn, cx.items.kindOf(rec), rec, p, dir)
    if ok and vid then vids[#vids + 1] = vid end
  end
  if #vids == 0 then return nil end
  out[key] = { vids = vids, group = group }
  return c
end

local function away(key)
  for _, vid in ipairs(out[key] and out[key].vids or {}) do
    local it = cx.items.get(vid)
    if it and type(it.data) == 'table' and it.data.sale == key then cx.items.remove(vid) end
  end
  out[key] = nil
end

-- Bought or fetched: all of the group is yours now, where it lies.
local function yours(key)
  local e = out[key]
  if not e then return nil end
  local p, first = P(), nil
  for _, vid in ipairs(e.vids) do
    local it = cx.items.get(vid)
    if it and type(it.data) == 'table' then
      local r = it.data
      r.find, r.sale = nil, nil
      p.dropSeq = (tonumber(p.dropSeq) or 0) + 1
      r.key = p.dropSeq
      p.dropped[#p.dropped + 1] = r
      first = first or r
    end
  end
  out[key] = nil
  cx.saveProfile()
  cx.touch()
  return first
end

local function take(key)
  local e = out[key]
  if not e then return end
  local g, state = e.group, get()
  if g.order then
    if not cat.fetch(state, g.order) then return end
    local rec = yours(key)
    cx.banner(g.name .. ' · yours', 'open')
    local line = rec and wanted.got(rec, 'fetched')
    if line then api.say(line) end
    return
  end
  if g.price > P().money then cx.banner(string.format('$%d. You have $%d', g.price, P().money), 'fail') return end
  if not g.book then
    local t, why = cat.buy(state, g.site, g.n, P().money)
    if not t then cx.banner(why, 'fail') away(key) return end
  else (state.booked or {})[g.model] = true end
  api.pay(g.price, g.name)
  local rec = yours(key)
  local line = rec and wanted.got(rec, 'bought')
  if line then api.say(line) end
end

------------------------------------------------------------------------------------------
-- now and then

-- Is there a catalogue for that model among your things?
local function hasBook(model)
  local p = P()
  local function is(r) return type(r) == 'table' and r.kind == 'camp' and r.id == book.KIND and r.model == model end
  for _, r in ipairs(p.dropped or {}) do if is(r) then return true end end
  for _, e in ipairs(p.pack or {}) do if is((e.t or {}).rec) then return true end end
  for _, c in pairs(p.cars or {}) do for _, t in ipairs(c.things or {}) do if is(t.rec) then return true end end end
  for _, it in pairs(cx.items.all()) do if is(it.data) and not it.data.sale then return true end end
  return false
end

-- The cars a stand thinks of: yours, and one of somebody else's a day. One car's files are read through a call, so nothing stops for long: nil while there's more to read.
local function customers(site, day, pos)
  local state, how = get()
  local prices = how and how.prices or 1
  local cars, strays = {}, {}
  for id, r in pairs(state.mine) do
    if r.owner ~= 'lent' then cars[#cars + 1] = { id = id, rec = r } end
  end
  table.sort(cars, function(a, b) return a.id < b.id end)
  local models = require('beamngFishing/trip/wrecks').MODELS
  local other = models[1 + math.floor(require('beamngFishing/trip/director').roll((cx.trip() or {}).seed or 1, 'stray', site, day) * #models)]
  if other then strays[1] = { model = other.model } end
  for i, list in ipairs({ cars, strays }) do
    for k, e in ipairs(list) do
      local r = e.rec or e
      local key = site .. '|' .. day .. '|' .. (e.id or r.model)
      if not readied[key] then
        local c, config = cx.cars.configOf({ model = r.model, config = r.config, parts = r.parts, off = r.off, gone = r.gone })
        if not c then readied[key] = { none = true }
        else
          local car = { id = e.id, model = r.model, config = r.config or config, parts = r.parts, tree = c.partsTree, gone = r.gone }
          car.goods = book.goodsOf(car, prices)
          if not car.goods then return nil end                                  -- (being read through)
          car.off, car.cond = {}, {}
          for _, u in ipairs(r.off or {}) do car.off[u:find('^wheel_') and 'wheel' or u] = true end
          for u, x in pairs(r.units or {}) do car.cond[u:find('^wheel_') and 'wheel' or u] = tonumber(x.cond) end
          local at = r.at
          car.here = at and pos and (at.x - pos.x) ^ 2 + (at.y - pos.y) ^ 2 < 120 ^ 2 or nil
          car.name = r.name and api.short(r.name, '') or api.nameOf(r.model)
          car.tree = nil
          readied[key] = car
        end
        return nil
      end
      list[k] = readied[key]
    end
    for k = #list, 1, -1 do if list[k].none then table.remove(list, k) end end
    if i == 2 then return cars, strays end
  end
end

local function standNow(pos)
  local state, how = get()
  local site, d = api.market(pos)
  if not site or d > M.SEE_M then return end
  local day = api.day()
  local s = state.stands and state.stands[site.id]
  if not (s and s.day == day) then
    local cars, strays = customers(site.id, day, pos)
    if not cars then return end
    readied = {}
    for key in pairs(out) do if key:find('^' .. site.id .. ':') then away(key) end end
    cat.today(state, site.id, day, function(seen)
      return cat.stand({ seed = (cx.trip() or {}).seed or 1, site = site.id, day = day, prices = how and how.prices or 1, cars = cars, strays = strays, seen = seen, wanted = function(g) return wanted.has(g.part, g.place) ~= nil end })
    end)
    s = state.stands[site.id]
    s.books = {}
    for _, r in pairs(state.mine) do if r.owner ~= 'lent' and not hasBook(r.model) then s.books[r.model] = true end end
    cx.touch()
  end
  local spot = spotOf(s, nil, site)
  if not spot then return end
  tarps[site.id] = spot
  local x = M.corner()
  for _, t in ipairs(s.things) do
    local key = site.id .. ':' .. t.n
    if out[key] then x = out[key].to or x
    else
      local to = lay(key, { site = site.id, n = t.n, price = t.price, name = t.name, said = t.said, forCar = t.carName, mine = t.car ~= nil, also = t.also, count = t.count, recipe = t.recipe }, spot, x)
      if not to then for i, y in ipairs(s.things) do if y == t then table.remove(s.things, i) break end end
      else out[key].to = to end
      return true
    end
  end
  for model in pairs(s.books or {}) do
    local key = site.id .. ':book:' .. model
    if not out[key] and not hasBook(model) then
      local to = lay(key, { book = true, model = model, price = M.BOOK_PRICE, name = 'Parts catalogue', said = api.nameOf(model), mine = true }, spot, x)
      if to then out[key].to = to end
      return true
    end
  end
end

local function ordersNow(pos)
  local state = get()
  local x = {}
  for _, o in ipairs(state.orders or {}) do
    if o.till and o.at.x then
      local near = (o.at.x - pos.x) ^ 2 + (o.at.y - pos.y) ^ 2 < M.SEE_M ^ 2
      local site = o.at.kind == 'market' and { id = o.at.id } or nil
      local place = (site and site.id or 'stop') .. string.format(':%.0f:%.0f', o.at.x, o.at.y)
      local spot = near and spotOf(o, o.at, site and api.site(site.id)) or nil
      if spot then
        tarps[place] = spot
        local key = 'order:' .. o.n
        if out[key] then x[place] = out[key].to
        else
          local to = lay(key, { order = o.n, price = 0, name = o.name, forCar = o.carName, mine = true, count = o.count, recipe = o.recipe }, spot, x[place] or M.corner())
          if to then out[key].to = to return true end
          -- (it can't be made: the shop's fault, so all of it back)
          cat.off(state, o.n)
          P().money = P().money + o.price
          api.say(string.format('They have no %s after all. Your $%d are back', o.name, o.price))
          return true
        end
      end
    end
  end
end

-- One of what's ordered or looked for looked up: is there still such a part? (A mod that was taken out again takes its own with it.) The money comes back, the wish is crossed out.
local nextUp = 0
local function stillThere()
  local state, all = get(), {}
  for _, o in ipairs(state.orders or {}) do all[#all + 1] = { o = o, model = o.model, part = o.part } end
  for _, w in ipairs(wanted.list()) do all[#all + 1] = { w = w, model = w.model, part = w.part } end
  if #all == 0 then return end
  nextUp = nextUp % #all + 1
  local e = all[nextUp]
  if cat.there(e.model, e.part) then return end
  if e.o then
    cat.off(state, e.o.n)
    away('order:' .. e.o.n)
    P().money = P().money + e.o.price
    api.say(string.format('Nobody makes the %s any more. Your $%d are back', e.o.name, e.o.price))
    cx.saveProfile()
  else
    wanted.drop(e.w.part, e.w.place)
    api.say(string.format('There is no %s to be found any more. Off your list', e.w.name))
  end
  cx.touch()
end

-- About once a second. pos: you.
function M.slow(dt, pos)
  local state = get()
  if not (state and state.mine and pos) then return end
  madeT = madeT - dt
  stillThere()
  for _, e in ipairs(cat.tick(state, cx.clock(), state.log.days, function(id) return state.mine[id] ~= nil end)) do
    if e.sum then P().money = P().money + e.sum cx.saveProfile() away('order:' .. e.order.n) end
    api.say(cat.told(e))
    cx.touch()
  end
  for key, e in pairs(out) do
    local it = cx.items.get(e.vids[1])
    local f = it and cx.items.frame(e.vids[1])
    if not it or f and f.centre and (f.centre - pos):length() > M.GONE_M then away(key) end
  end
  for key, t in pairs(tarps) do if (t.x - pos.x) ^ 2 + (t.y - pos.y) ^ 2 > M.GONE_M ^ 2 then tarps[key] = nil end end
  if madeT > 0 or not cx.items.canSpawn() then return end
  if ordersNow(pos) or standNow(pos) then madeT = M.EVERY_S end
end

------------------------------------------------------------------------------------------
-- looked at

local function saleOf(id)
  local it = id and cx.items.get(id)
  local key = it and type(it.data) == 'table' and it.data.sale
  return key and out[key] and key, key and out[key] and out[key].group
end

local tool = { kinds = {},
  use = function(id)
    local key = saleOf(id)
    if not key then return nil end
    take(key)
    return true
  end,
  grab = function(id)
    local key, g = saleOf(id)
    if not key then return nil end
    if g.price == 0 then take(key) return nil end        -- (paid for: just lift it)
    cx.banner(string.format('$%d first: E', g.price), 'fail')
    return true
  end,
  card = function(id)
    local key, g = saleOf(id)
    if not key then return nil end
    local bits = { g.said, g.forCar and (g.mine and 'for your ' or g.forCar:find('^[AEIOUaeiou]') and 'for an ' or 'for a ') .. g.forCar, g.count and g.count .. ' of them', g.also and 'not with your ' .. table.concat(g.also, ', '):lower() }
    local text = {}
    for i = 1, 4 do if bits[i] then text[#text + 1] = bits[i] end end
    return { name = g.name, detail = table.concat(text, ' · ') }
  end,
  keys = function(id, carrying)
    if carrying then return nil end
    local key, g = saleOf(id)
    if not key then return nil end
    return { { key = 'E', text = g.price == 0 and 'Take it: paid' or string.format('Buy %s · $%d', g.count and 'them' or 'it', g.price) } }
  end,
  draw = function(keep)
    for key, t in pairs(tarps) do
      local k = 'tripTarp' .. key
      keep[k] = true
      -- (it lies as the ground does, a finger above it)
      local n = t.n or { 0, 0, 1 }
      local up, fwd = vec3(n[1], n[2], n[3]), vec3(math.cos(t.a), math.sin(t.a), 0)
      fwd = fwd - up * (fwd.x * up.x + fwd.y * up.y + fwd.z * up.z)
      cx.visuals.place(k, cx.visuals.shapeOr(M.TARP, 'stow_ice'), { pos = vec3(t.x, t.y, t.z) + up * 0.015, fwd = fwd, up = up }, 1)
    end
  end }

-- For the Road app: what waits, what's on its way: { { name, line } ... }.
function M.orders()
  local state, l = get(), {}
  for i, o in ipairs(state and state.orders or {}) do l[i] = { name = o.name, line = cat.line(o, cx.clock(), state.log.days) } end
  return l
end

function M.setup(c, stateFn, a) cx, get, api = c, stateFn, a end
function M.on(is)
  if is then cx.hands.register(tool, true)
  else
    cx.hands.unregister(tool)
    for key in pairs(out) do if not cx.gone() then away(key) end end
    out, tarps, readied, madeT = {}, {}, {}, 0
  end
end
M.dev = { out = function() return out end, tarps = function() return tarps end, take = take, hasBook = hasBook }

return M
