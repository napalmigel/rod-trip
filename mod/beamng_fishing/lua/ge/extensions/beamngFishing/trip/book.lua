-- The parts catalogue: a worn paper booklet for one model of car, one in nearly every car. Read (E, in your hands), it shows what's in your car and what else goes there, chapter by
-- chapter; what you'd have is ticked off in it and stays ticked: a plan, kept in the book itself (rec.plan). A part, or the whole plan, is ordered (paid now, fetched on the road:
-- shop.lua) or looked for (wanted.lua). What fits and what it costs: catalogue.lua. Its screen: ui/ui-vue/mods/beamngFishing/Book.vue, a route of its own (core.lua's openBook).
-- A book: { kind = 'camp', id = 'catalogue', model = 'pessima', plan = { [place] = good's id } }. For a model you haven't got it shows that model as it's made: a dream to plan.
-- The rules are pure (tests/test_book.lua); career.lua sets it up.
local cat = require('beamngFishing/trip/catalogue')
local wanted = require('beamngFishing/trip/wanted')
local units = require('beamngFishing/trip/units')
local pieces = require('beamngFishing/trip/pieces')
local M = {}

M.KIND = 'catalogue'
M.NEAR_M = 30               -- m to your car within which the book shows it as it is now; farther, as you left it
M.LOOKS = 8                 -- kinds of wheel on a page; the rest behind 'more'
M.LINE_S = 0.4              -- s between two lines on what a part changes (each stops the game for a tenth of one or two: a car reckoned through), the page being there already ...
M.ROWS = 12                 -- ... and only for so many from the first one in sight
M.WORK_MS = 5               -- ms of a frame a car's files are read through in: the page of a big one takes a second or two to come, and nothing stops for it
M.SHOWN_S = 0.4             -- s a page has been there before what stops the game is begun
M.POSE = { x = { 1, 0, 0 }, y = { 0, 0.34, 0.94 }, z = { 0, -0.94, 0.34 } }      -- held up, its cover to you (right, forward, up)
M.NEEDY = 3                 -- where more than so many go in only with something else, they're on the page once that is ticked (a tyre, for rims of its size)

------------------------------------------------------------------------------------------
-- the rules

-- A model as its catalogue calls it: 'Ibishu Pessima', '1988-1991'; and its make and name apart. info: the game's (core_vehicles.getModel(model).model). A mod's may have none of it: its
-- file's name then.
function M.title(info, model)
  info = type(info) == 'table' and info or {}
  local function word(x) return type(x) == 'string' and not x:find('^%s*$') and not x:find('^vehiclesData%.') and not x:find('^ui%.') and x or nil end   -- (a name nobody translated)
  local make, own = word(info.Brand), word(info.Name)
  if not own or own == model then own = cat.plain(model or 'car') end      -- (the game puts the folder's name there itself)
  local name = (make and make .. ' ' or '') .. own
  local y = type(info.Years) == 'table' and info.Years or {}
  local a, b = tonumber(y.min), tonumber(y.max)
  return name, a and (b and b ~= a and string.format('%d\226\128\147%d', a, b) or tostring(a)) or nil, make, own
end

-- A good ticked in the plan, or crossed out again. What it needs is ticked with it; what can't be in the car together with it is crossed out, and so is what needed that. True and the
-- names of what went; or false.
function M.tick(plan, goods, id)
  local g = cat.find(goods, id)
  if not g then return false end
  local out = {}
  local function cross(place)
    local o = cat.find(goods, plan[place])
    plan[place] = nil
    if o then out[#out + 1] = o.name end
  end
  if plan[g.place] == id then plan[g.place] = nil
  else
    plan[g.place] = id
    local n = g.needs and cat.find(goods, g.needs.id)
    if n then plan[n.place] = n.id end
    for place, other in pairs(plan) do
      local o = cat.find(goods, other)
      if o and o ~= g and o ~= n and (not cat.together(o, g) or n and not cat.together(o, n)) then cross(place) end
    end
  end
  for _ = 1, 3 do                                        -- (what needed what is gone now)
    for place, other in pairs(plan) do
      local o = cat.find(goods, other)
      local n = o and o.needs and cat.find(goods, o.needs.id)
      if not o or n and plan[n.place] ~= n.id then cross(place) end
    end
  end
  table.sort(out)
  return true, out
end

-- How far a planned good is: 'in' (it's in the car), 'ordered', 'wanted', or nil. c: { orders (for this car), wanted = fn(good) }.
local function stateOf(g, c)
  if g.on then return 'in' end
  for _, o in ipairs(c.orders or {}) do if o.id == g.id then return 'ordered', o end end
  if c.wanted and c.wanted(g) then return 'wanted' end
end

-- The plan's sheet: { rows = { { id, where, name, price, count, state } ... } in the book's order, price (of what isn't bought yet), kg (heavier by so much with all of it in), left (how
-- many are to be had yet) }.
function M.sheet(plan, goods, c)
  local now, out = {}, { rows = {}, price = 0, kg = 0, left = 0 }
  for _, g in ipairs(goods) do if g.on then now[g.place] = g end end
  for _, g in ipairs(goods) do
    if plan[g.place] == g.id then
      local state = stateOf(g, c)
      local price = cat.sum(g, c.prices)
      out.rows[#out.rows + 1] = { id = g.id, where = g.where, name = g.name, price = price, count = g.each and cat.SET or nil, state = state }
      if not g.on then
        local was = now[g.place]
        out.kg = out.kg + (g.kg and (g.kg - (was and was.kg or 0)) or 0) * (g.each and cat.SET or 1)
        if state ~= 'ordered' then out.price, out.left = out.price + price, out.left + 1 end
      end
    end
  end
  out.kg = math.floor(out.kg * 10 + 0.5) / 10
  return out
end

-- The two pages. c: { goods, plan, sel = { place, look, all }, prices, money, own (it's a car of yours), orders, wanted = fn(good), how = fn(place) -> 0..1, words (nil: nothing known),
-- does = fn(good, its line on the page) -> what it changes, in a few words, or nil }.
-- { groups = { { id, name, places = { { id, name, now, level, words, n, plan (what's ticked there), state } ... } } ... }, place, where, looks = { { look, sizes, from, n, on, ticked } ... },
-- more = looks not shown, look, options = { { id, name, kg, price, count, does, needs, also, on, level, words, ticked, state, short } ... }, sheet }
function M.pages(c)
  local out, by, order = { groups = {}, options = {} }, {}, {}
  local plan, sel = c.plan or {}, c.sel or {}
  for _, g in ipairs(c.goods) do
    local p = by[g.place]
    if not p then
      p = { id = g.place, name = g.where, group = g.group, n = 0 }
      by[g.place] = p
      order[#order + 1] = p
    end
    if g.on then p.now = g.name else p.n = p.n + 1 end
    if plan[g.place] == g.id then p.plan, p.state = g.name, stateOf(g, c) end
  end
  for _, p in ipairs(order) do
    if p.now and c.how then p.level, p.words = c.how(p.id) end
  end
  for _, g in ipairs(cat.GROUPS) do
    local e = { id = g.id, name = g.name, places = {} }
    for _, p in ipairs(order) do if p.group == g.id then e.places[#e.places + 1] = p end end
    if #e.places > 0 then out.groups[#out.groups + 1] = e end
  end
  local at = by[sel.place] or order[1]
  out.place, out.where = at and at.id, at and at.name
  -- wheels: by their looks first, then the sizes and colours of the one you're after
  local look = nil
  if at and at.id == 'wheel' then
    local looks, list = {}, {}
    for _, g in ipairs(c.goods) do
      if g.place == 'wheel' then
        local l = looks[g.look]
        if not l then
          l = { look = g.look, n = 0, from = math.huge, sizes = {}, has = {} }
          looks[g.look] = l
          list[#list + 1] = l
        end
        l.n, l.from = l.n + 1, math.min(l.from, cat.sum(g, c.prices))
        if g.size and not l.has[g.size] then l.has[g.size] = true l.sizes[#l.sizes + 1] = g.size end
        if g.on then l.on = true end
        if plan.wheel == g.id then l.ticked = true end
      end
    end
    if looks[sel.look] then look = sel.look end
    table.sort(list, function(a, b)
      local x, y = (a.on and 2 or 0) + (a.ticked and 1 or 0), (b.on and 2 or 0) + (b.ticked and 1 or 0)
      if x ~= y then return x > y end
      if a.from ~= b.from then return a.from < b.from end
      return a.look < b.look
    end)
    out.looks, out.look = {}, look
    for i, l in ipairs(list) do
      if i <= M.LOOKS or sel.all then
        table.sort(l.sizes)
        out.looks[#out.looks + 1] = { look = l.look, n = l.n, from = l.from, on = l.on, ticked = l.ticked,
          sizes = #l.sizes == 1 and l.sizes[1] or #l.sizes > 1 and l.sizes[1] .. ' to ' .. l.sizes[#l.sizes] or nil }
      end
    end
    out.more = #list > #out.looks and #list - #out.looks or nil
  end
  local needy, said = 0, {}
  for _, g in ipairs(at and c.goods or {}) do if g.place == at.id and g.needs then needy = needy + 1 end end
  for _, g in ipairs(at and c.goods or {}) do
    local n = g.needs and cat.find(c.goods, g.needs.id)
    local shown = needy <= M.NEEDY or not n or plan[n.place] == n.id or plan[g.place] == g.id
    local twin = g.name .. '|' .. tostring(g.price) .. '|' .. tostring(g.needs and g.needs.id)      -- (two of one name at one price: one is enough)
    if g.place == at.id and (at.id ~= 'wheel' or g.look == look) and shown and (not said[twin] or g.on or plan[g.place] == g.id) then
      said[twin] = true
      local price = cat.sum(g, c.prices)
      local state, o = stateOf(g, c)
      out.options[#out.options + 1] = { id = g.id, name = g.each and table.concat({ g.size, g.colour }, ', ') or g.name, kg = g.kg, price = price, count = g.each and cat.SET or nil, does = c.does and c.does(g, #out.options + 1) or nil,
        needs = n and not (plan[n.place] == n.id) and n.name or nil, also = g.also and table.concat(g.also, ', '):lower() or nil, on = g.on, level = g.on and at.level or nil, words = g.on and at.words or nil,
        ticked = plan[g.place] == g.id or nil, state = state, order = o and o.n or nil, short = c.money and price > c.money and price - c.money or nil }
    end
  end
  out.sheet = M.sheet(plan, c.goods, c)
  out.own = c.own or nil
  return out
end

-- The changes of a plan (all that's ticked and not in the car yet), as slots and trees, one within the other in its order: { [slot path] = tree }.
function M.changes(plan, goods, base)
  local out = {}
  for path, x in pairs(base or {}) do out[path] = x end
  local list = {}
  for _, id in pairs(plan) do
    local g = cat.find(goods, id)
    if g and not g.on then for _, b in ipairs(g.build) do list[#list + 1] = b end end
  end
  table.sort(list, function(a, b) return #a.path < #b.path end)
  for _, b in ipairs(list) do out = pieces.plan(out, { [b.path] = b.tree }) end
  return out
end

------------------------------------------------------------------------------------------
-- the game

local cx, get, shop = nil, nil, nil   -- get() -> career.lua's state and how; shop: its door to money and places ({ pay, stops, markets, dist, say })
local reading = nil         -- { rec (the book's record), nth (which of your cars), sel, to, car, goods, sign, from (the first row in sight), rows (what the page's lines are asked for), far }
local kept, keptN = {}, 0   -- goods by the car as it is
local jobs, untilT = {}, 0  -- ... and those being read through: sign -> { co, at }
local now = os.clockhp or os.clock
local lines, hp = {}, {}    -- what a part changes, by car and part: a line, or false; the hp of a plan
local queue, lineT = {}, 0

local function obj(id) return id and be:getObjectByID(id) end
local function modelInfo(model)
  local ok, i = pcall(core_vehicles.getModel, model)
  return ok and i or nil
end

-- Your cars of a model, the nearest first (one that's only lent isn't yours to change).
local function yours(model)
  local out = {}
  local state = get()
  local me = core_camera.getPosition()
  for id, r in pairs(state and state.mine or {}) do
    if r.model == model and r.owner ~= 'lent' then
      local o = obj(r.vid)
      local at = o and vec3(o:getPosition()) or r.at and vec3(r.at.x, r.at.y, r.at.z)
      out[#out + 1] = { id = id, rec = r, o = o, m = at and (at - me):length() or 1e9 }
    end
  end
  table.sort(out, function(a, b) return a.m == b.m and a.id < b.id or a.m < b.m end)
  return out
end

-- The car the book is read for: { rec, id, model, config, parts, name, near, tree, gone, list (the units as they are, near), how(place) }, and how many there are.
local function theCar()
  local model = reading.rec.model
  local all = yours(model)
  local e = all[((reading.nth or 1) - 1) % math.max(1, #all) + 1]
  if not e then
    -- (none of yours: as its maker sends it out; a mod's may not say which version that is)
    if not reading.shown then return { model = model, waits = true }, 0 end      -- (its files, never read yet, stop the game for most of a second: the page comes before that)
    if not reading.far then
      local info = modelInfo(model) or {}
      local config = info.model and info.model.default_pc
      if not config then
        local names = {}
        for name in pairs(info.configs or {}) do names[#names + 1] = name end
        table.sort(names)
        config = names[1]
      end
      local c = config and cx.cars.configOf({ model = model, config = config })
      reading.far = c and { model = model, config = config, parts = {}, tree = c.partsTree } or false
    end
    return reading.far or nil, 0
  end
  local r = e.rec
  local out = { rec = r, id = e.id, model = model, config = r.config, parts = r.parts or {}, name = r.name, near = e.o ~= nil and e.m < M.NEAR_M }
  local w = cx.area('workshop')
  local vm = rawget(_G, 'core_vehicle_manager')
  local v = out.near and vm and vm.getVehicleData(r.vid)
  if v and v.config and v.config.partsTree then
    out.tree, out.gone = cx.cars.truly(r.vid, v.config)
    out.list = w and w.listOf and w.listOf(r.vid) or nil
    if cx.cars.noted then pcall(cx.cars.noted, r.vid) out.parts = r.parts or {} end      -- (its record as it is now: what's made of it is made with that)
  else
    if reading.farOf ~= e.id then
      local c = cx.cars.configOf({ model = model, config = r.config, parts = r.parts, off = r.off, gone = r.gone })
      if not c then return nil, #all end
      reading.farOf, reading.farTree = e.id, c.partsTree
    end
    out.tree, out.gone = reading.farTree, r.gone
  end
  -- (how what's in it is: seen, or as its record has it)
  out.how = function(place)
    local at = place == 'wheel' and { 'wheel_FL', 'wheel_FR', 'wheel_RL', 'wheel_RR' } or { place }
    local worst, words
    for _, id in ipairs(at) do
      local cond, text
      local u = out.list and out.list[id]
      if u and u.part ~= '' and w and w.how then cond, text = w.how(r.vid, u)
      elseif r.units and r.units[id] and tonumber(r.units[id].cond) then
        cond = r.units[id].cond
        text = units.percent(cond) .. ', ' .. units.word(cond)
      end
      if cond and (not worst or cond < worst) then worst, words = cond, text end
    end
    return worst, words
  end
  return out, #all
end

local function signOf(car, prices)
  local s = { car.model, tostring(car.config), tostring(prices) }
  local flat = cat.flat(car.tree)
  local more = {}
  for path, part in pairs(flat) do if part ~= '' then more[#more + 1] = path .. part end end
  for w, is in pairs(car.gone or {}) do if is then more[#more + 1] = 'gone' .. w end end
  table.sort(more)
  return table.concat(s, '|') .. table.concat(more, '|')
end

-- What fits that car: its files are read through a little a frame (toil), so nil and its sign till that's done; then kept. Also for a stand's wares: shop.lua.
function M.goodsOf(car, prices)
  local sign = signOf(car, prices)
  if kept[sign] then return kept[sign], sign end
  local job = jobs[sign]
  if not job then
    job = { co = coroutine.create(function()
      local stock = cx.cars.configOf({ model = car.model, config = car.config })
      coroutine.yield()
      local files = cat.book(car.model)
      coroutine.yield()
      return cat.list({ tree = car.tree, model = car.model, gone = car.gone, stock = stock and stock.partsTree or nil, book = files, prices = prices,
        breathe = function() if now() > untilT then coroutine.yield() end end })
    end) }
    jobs[sign] = job
  end
  job.at = now()
  return nil, sign
end
local function toil(ms)
  local sign = reading and reading.open and jobs[reading.sign or ''] and reading.sign or next(jobs)
  local job = sign and jobs[sign]
  if not job then return end
  untilT = now() + ms / 1000
  local ok, l = coroutine.resume(job.co)
  if not ok then
    if log then log('E', 'beamngFishing', 'a catalogue could not be read through: ' .. tostring(l)) end
    l = {}
  end
  if ok and coroutine.status(job.co) ~= 'dead' then
    if now() - job.at > 20 and not (reading and reading.sign == sign) then jobs[sign] = nil end      -- (nobody asks any more)
    return
  end
  if keptN >= 6 then kept, keptN = {}, 0 end
  kept[sign], keptN, jobs[sign] = l or {}, keptN + 1, nil
  return sign
end

-- What a part changes: the line that's known, nil for now if it isn't yet (worked out after the page is shown), false: nothing to say.
local ENGINE = { engine = true, exhaust = true }
local function does(g, i)
  if g.on or not (g.piece or ENGINE[g.unit or '']) then return nil end
  local key = reading.sign .. '#' .. g.id
  if lines[key] == nil then reading.rows[#reading.rows + 1] = { key = key, good = g, i = i } end
  return lines[key] or nil
end
-- The lines that are worked out next: those in sight.
local function ask()
  queue = { reading.power and hp[reading.power.key] == nil and reading.power or nil }
  local from = reading.from or 1
  for _, e in ipairs(reading.rows or {}) do if lines[e.key] == nil and e.i >= from and e.i < from + M.ROWS then queue[#queue + 1] = e end end
end
local function workOut(e)
  local g, car = e.good, reading.car
  if e.plan then                                       -- (the power with the whole plan in)
    local was, now_ = pieces.power(car.model, car.config, car.parts), pieces.power(car.model, car.config, M.changes(e.plan, reading.goods, car.parts))
    hp[e.key] = was and now_ and { was = was, now = now_ } or false
    return hp[e.key]
  end
  local before = {}
  for path, x in pairs(car.parts) do before[path] = x end
  if g.needs then before = pieces.plan(before, { [g.build[1].path] = g.build[1].tree }) end
  if g.piece then
    local w = pieces.what(car.model, car.config, before, g.piece, g.part)
    return w and w.line or false
  end
  local was = pieces.power(car.model, car.config, before)
  local now = pieces.power(car.model, car.config, pieces.plan(before, { [g.path] = g.tree }))
  return was and now and now ~= was and string.format('%+d hp', now - was) or false
end

-- The power with the whole plan in, only when something of the engine's is in it: known already, or worked out after the page is shown, before its lines.
local function power(plan, goods)
  local any = false
  for _, id in pairs(plan) do
    local g = cat.find(goods, id)
    if g and not g.on and g.group == 'engine' then any = true end
  end
  if not any then return nil end
  local ids = {}
  for _, id in pairs(plan) do ids[#ids + 1] = id end
  table.sort(ids)
  local key = reading.sign .. '#' .. table.concat(ids, '|')
  if hp[key] == nil then reading.power = { key = key, plan = plan } end
  return hp[key] or nil
end

-- (a book somebody ticked for a car that has changed since: what's gone from its pages is gone from the plan)
local function planOf(goods)
  local rec = reading.rec
  rec.plan = type(rec.plan) == 'table' and rec.plan or {}
  for place, id in pairs(rec.plan) do if not cat.find(goods, id) then rec.plan[place] = nil end end
  return rec.plan
end

local function ordersFor(state, car)
  local out = {}
  for _, o in ipairs(state.orders or {}) do if car.id and o.car == car.id then out[#out + 1] = o end end
  return out
end
local function owned(id) local s = get() return s ~= nil and s.mine ~= nil and s.mine[id] ~= nil end

-- Where an order may lie, in words. (On the planet the next stop is a point on the globe, and how far it is comes a moment later or never: its name then.)
function M.whereText(w, km)
  return (w.kind == 'stop' and 'the next stop, ' or 'a market, ') .. (w.m and km(w.m) or w.name or 'on your road') .. ((w.wait or 0) > 0 and ', in ' .. math.floor(w.wait / 60 + 0.5) .. ' min' or '')
end
local function wheres()
  local l = cat.wheres(shop.places())
  for _, w in ipairs(l) do w.text = M.whereText(w, shop.km) end
  return l
end

-- Everything the screen shows.
function M.view(said)
  local state, how = get()
  if not (reading and state) then return nil end
  local car, n = theCar()
  if not car then return nil end
  reading.car = car
  local prices = how and how.prices or 1
  local goods, sign
  if not car.waits then goods, sign = M.goodsOf(car, prices) end
  reading.goods, reading.sign, reading.rows = goods, sign, {}
  local plan = goods and planOf(goods) or {}
  local out = not goods and { busy = true, groups = {}, options = {}, sheet = { rows = {}, price = 0, kg = 0, left = 0 } } or M.pages({ goods = goods, plan = plan, sel = reading.sel, prices = prices, money = cx.P().money, own = car.id ~= nil, orders = ordersFor(state, car), how = car.how,
    wanted = function(g) return wanted.has(g.part, g.place) ~= nil end, does = does })
  local info = modelInfo(car.model)
  local m = info and info.model or {}
  local _, years, make, name = M.title(m, car.model)
  out.make, out.name, out.years = make, name, years
  local c = info and info.configs and info.configs[car.config or '']
  out.version = c and type(c.Configuration) == 'string' and not c.Configuration:find('^vehiclesData%.') and c.Configuration:gsub('%s*%b()%s*$', '') or nil
  out.pic = type(m.preview) == 'string' and not m.preview:find('appDefault') and m.preview or nil      -- (the game's own blank for a car without a picture)
  if car.id then out.car = { name = shop.short(car.name, 'Your '), where = car.near and 'as it stands there' or 'as you left it' } end
  out.cars, out.money = n, cx.P().money
  out.no = string.format('%04d', ((cx.trip() or {}).seed or 0) % 9000 + (state.seq or 0) + 1)
  local l = wheres()
  reading.to = l[((reading.toNth or 1) - 1) % math.max(1, #l) + 1]
  out.to, out.tos = reading.to and { name = reading.to.name, text = reading.to.text } or nil, #l
  reading.power = nil
  out.hp = power(plan, goods or {})
  ask()
  out.orders = {}
  for i, o in ipairs(state.orders or {}) do out.orders[i] = { n = o.n, name = o.name, line = cat.line(o, cx.clock(), state.log.days), back = cat.refund(o, owned) } end
  out.said = said
  return out
end

local function send(said)
  local ok, v = pcall(M.view, said)
  if not ok then
    if log then log('E', 'beamngFishing', 'the catalogue: ' .. tostring(v)) end
    v = nil
  end
  -- (nothing to be read: said on its page, not left open at an empty one)
  v = v or { nothing = true, groups = {}, options = {}, sheet = { rows = {}, price = 0, kg = 0, left = 0 }, money = cx.P().money, name = cat.plain(reading and reading.rec.model or 'car') }
  if guihooks then guihooks.trigger('BeamNGFishingBook', v) end
end

-- One part ordered: paid, on its way. True, or false and why.
local function order(g)
  local state, how = get()
  local car = reading.car
  if not car.id then return false, 'You have no such car' end
  local n = g.needs and cat.find(reading.goods, g.needs.id)
  local o, why = cat.order(state, { good = g, car = { id = car.id, name = shop.short(car.name, ''), model = car.model, config = car.config, parts = car.parts }, to = reading.to, now = cx.clock(), money = cx.P().money,
    prices = how and how.prices or 1 })
  if not o then return false, why end
  shop.pay(o.price)
  wanted.drop(g.part, g.place)
  return true, o, n
end

local function called(list) return #list <= 2 and table.concat(list, ' and ') or #list .. ' things' end

local ACTS = {
  place = function(arg) reading.sel, reading.from = { place = arg }, 1 cx.sfx.play('zip', 0.25, 1.5) end,
  look = function(arg) reading.from = 1 reading.sel = { place = 'wheel', look = arg ~= '' and arg or nil, all = reading.sel and reading.sel.all } cx.sfx.play('zip', 0.25, 1.5) end,
  all = function() reading.sel = { place = 'wheel', all = true } end,
  car = function() reading.nth = (reading.nth or 1) + 1 end,
  to = function() reading.toNth = (reading.toNth or 1) + 1 cx.sfx.play('tick', 0.5) end,
  tick = function(arg)
    local ok, out = M.tick(reading.rec.plan, reading.goods, arg)
    if not ok then return end
    cx.sfx.play('tick', 0.7, 1.3)
    cx.saveProfile()
    if #out > 0 then return 'Crossed out with it: ' .. called(out) end
  end,
  order = function(arg)
    local g = cat.find(reading.goods, arg)
    if not g then return end
    local ok, o = order(g)
    if not ok then cx.sfx.play('fail') return o end
    cx.sfx.play('buy')
    cx.saveProfile()
    cx.save()
    return string.format('Ordered. %s', cat.line(o, cx.clock(), get().log.days))
  end,
  orderAll = function()
    local n, sum, why = 0, 0, nil
    for _, r in ipairs(M.sheet(reading.rec.plan, reading.goods, { orders = ordersFor(get(), reading.car), prices = (select(2, get()) or {}).prices }).rows) do
      if not r.state or r.state == 'wanted' then
        local ok, o = order(cat.find(reading.goods, r.id))
        if ok then n, sum = n + 1, sum + o.price else why = why or o end
      end
    end
    cx.sfx.play(n > 0 and 'buy' or 'fail')
    cx.saveProfile()
    cx.save()
    if n == 0 then return why end
    return string.format('%d ordered for $%d%s', n, sum, why and '. ' .. why or '. Fetch it at ' .. reading.to.name)
  end,
  want = function(arg)
    local g = cat.find(reading.goods, arg)
    if not g then return end
    if wanted.has(g.part, g.place) then
      wanted.drop(g.part, g.place)
      cx.sfx.play('tick', 0.6, 0.9)
      return
    end
    local ok, why = wanted.add(wanted.from(g, { model = reading.car.model, name = shop.short(reading.car.name, '') ~= '' and shop.short(reading.car.name, '') or nil, config = reading.car.config }))
    cx.sfx.play(ok and 'tick' or 'fail', 0.7, 1.2)
    return ok and 'You keep an eye out for it now' or why
  end,
  wantAll = function()
    local n, why = 0, nil
    for _, r in ipairs(M.sheet(reading.rec.plan, reading.goods, { orders = ordersFor(get(), reading.car) }).rows) do
      local g = cat.find(reading.goods, r.id)
      if not r.state and not wanted.has(g.part, g.place) then
        local ok, no = wanted.add(wanted.from(g, { model = reading.car.model, name = shop.short(reading.car.name, ''), config = reading.car.config }))
        if ok then n = n + 1 else why = why or no end
      end
    end
    cx.sfx.play(n > 0 and 'tick' or 'fail', 0.7, 1.2)
    return why or n > 0 and 'You keep an eye out for ' .. (n == 1 and 'it' or 'all ' .. n) or 'You are looking for all of it already'
  end,
  off = function(arg)
    local state = get()
    local sum, o = cat.off(state, tonumber(arg), owned)
    if not sum then return 'It is not on its way any more' end
    cx.P().money = cx.P().money + sum
    cx.saveProfile()
    cx.save()
    cx.sfx.play('sell')
    return string.format('%s called off · +$%d', o.name, sum)
  end,
}

-- The screen asks (core.lua's uiBook).
function M.ui(what, arg)
  if not reading then return end
  if what == 'from' then reading.from = math.max(1, math.floor(tonumber(arg) or 1)) ask() return end      -- (scrolled: other rows in sight)
  local fn = reading.goods and ACTS[what]
  local ok, said = true, nil
  if fn then ok, said = pcall(fn, arg) end
  if not ok then
    if log then log('E', 'beamngFishing', 'the catalogue, ' .. tostring(what) .. ': ' .. tostring(said)) end
    said = nil
  end
  send(said)
end

-- Opened: a book's record (in your hands or in the backpack).
function M.open(rec)
  if not (get() and get().mine) or type(rec) ~= 'table' or not rec.model then return false end
  if not cat.there(rec.model) then                         -- (its mod was taken out)
    shop.say('A catalogue of a car nobody has ever seen. Good paper, though')
    return false
  end
  if not reading or reading.rec ~= rec then reading = { rec = rec } end
  reading.far, reading.farOf, reading.from, reading.shown = nil, nil, 1, nil
  cx.sfx.play('zip', 0.5, 1.2)
  cx.openBook()
  return true
end
-- Its screen is up, or gone.
function M.opened(is)
  if not reading then return end
  reading.open = is
  if is then send() else queue = {} pieces.forget() end
end

-- Every frame: a car's files read through, then the lines the page still waits for, one at a time.
function M.update(dt)
  local done = toil(M.WORK_MS)
  if not (reading and reading.open) then return end
  if reading.car and reading.car.waits then
    reading.wait = (reading.wait or 0) + dt
    if reading.wait > M.SHOWN_S then
      reading.shown, reading.wait = true, nil
      send()
    end
    return
  end
  if done and done == reading.sign then send() lineT = M.LINE_S return end
  lineT = lineT - dt
  if lineT > 0 then return end
  local e = table.remove(queue, 1)
  if e then
    lineT = M.LINE_S
    local ok, line = pcall(workOut, e)
    if e.plan then hp[e.key] = hp[e.key] or false else lines[e.key] = ok and line or false end
    if ok and line then send() end
  end
end

local posed = nil           -- the one that's held the right way up: once, you may turn it
local tool = { kinds = { [M.KIND] = true },
  update = function()
    local id = cx.hands.held(M.tool)
    if id and id ~= posed then
      local p = {}
      for k, a in pairs(M.POSE) do p[k] = vec3(a[1], a[2], a[3]) end
      cx.items.pickUp(id, nil, p)
    end
    posed = id
  end,
  useHeld = function(id)
    local it = cx.items.get(id)
    return it ~= nil and it.kind == M.KIND and M.open(it.data)
  end,
  keys = function(id, carrying)
    local it = carrying and cx.items.get(id)
    if not (it and it.kind == M.KIND and it.data.model) then return nil end
    return { { key = 'E', text = 'Read it' }, { key = 'Z', text = 'Put it away' }, { key = 'RMB', text = 'Put it down' } }
  end,
  card = function(id)
    local it = cx.items.get(id)
    if not (it and it.kind == M.KIND) then return nil end
    local name = M.title((modelInfo(it.data.model) or {}).model, it.data.model)
    return { name = 'Parts catalogue', detail = name }
  end }

M.tool = tool
function M.setup(c, stateFn, shopApi) cx, get, shop = c, stateFn, shopApi end
function M.on(is)
  if is then cx.hands.register(tool) else cx.hands.unregister(tool) end
  reading, queue, kept, keptN, lines, hp, jobs = nil, {}, {}, 0, {}, {}, {}
end

return M
