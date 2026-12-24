-- Where a car part can be had for money, as rules and data (no screen here): everything that fits a car and what it costs (list), the two to four used ones that lie at a market's
-- stand today (stand), and one ordered by phone and fetched on the road (order).
-- What fits is the game's own word: each slot's suitablePartNames in the car's parts tree, and jbeam/io's for a slot the car hasn't got yet. The places are the workshop's: its big
-- units (units.lua) and whatever else it can take off by itself (sources: the small pieces).
-- What it costs: a thing sells for the game's price ^ parts.VALUE (parts.worth) and is bought for the game's price ^ BUY, never under OVER times what it would bring: a sport exhaust is
-- a few good fish, a race gearbox days of them. A used one costs what's left of it, by the same curve it sells by.
-- Pure but for book() at the end (tests/test_catalogue.lua; tools/dev/car_prices.py runs it on the game's own files). The random choices are director.roll's: the same road, stand and
-- day give the same things.
local units = require('beamngFishing/trip/units')
local parts = require('beamngFishing/trip/parts')
local pieces = require('beamngFishing/trip/pieces')
local director = require('beamngFishing/trip/director')
local M = {}

M.BUY = 0.7                 -- a new part costs the game's price to the power of this: $400 -> $66, $7700 -> $530 ...
M.OVER = 2                  -- ... and never less than so many times what it would bring sold (nobody lives off buying and selling)
M.USED = 0.95               -- a part with less left of it than this is used

-- The catalogue's chapters (pieces.lua's groups), in their order, and which big units are in them (a unit's id, or its beginning).
M.GROUPS = {
  { id = 'engine', name = 'Engine', of = { 'engine', 'radiator', 'exhaust', 'silencer', 'n2o', 'fueltank' } },
  { id = 'drive', name = 'Drive', of = { 'gearbox' } },
  { id = 'chassis', name = 'Chassis', of = { 'wheel', 'susp' } },
  { id = 'cabin', name = 'Cabin', of = { 'seat' } },
  { id = 'outside', name = 'Outside', of = { 'bonnet', 'boot', 'door', 'bumper', 'wing', 'windscreen', 'headlight', 'taillight' } },
  { id = 'other', name = 'Other', of = {} },               -- (what a mod's car has that nobody here has a word for)
}
-- What a part is taken to cost and weigh in the game's own terms when its maker didn't say and nothing else that goes there does: $, kg.
M.GUESS = { engine = { 7000, 150 }, gearbox = { 900, 42 }, radiator = { 400, 5 }, exhaust = { 400, 16 }, silencer = { 150, 6 }, n2o = { 650, 12 }, fueltank = { 250, 5 }, susp = { 1500, 18 }, wheel = { 250, 17 }, bonnet = { 300, 14 }, boot = { 400, 16 },
  door = { 600, 27 }, bumper = { 350, 12 }, wing = { 250, 8 }, windscreen = { 300, 30 }, headlight = { 170, 2 }, taillight = { 110, 2 }, seat = { 350, 17 } }
M.GUESS_ANY = 300
M.DEPTH = 14                -- slots within slots that are looked into
M.SET, M.PAIR = 4, 2        -- wheels are ordered by the set, and lie at a stand by the pair (the two of an axle must be of a kind)

------------------------------------------------------------------------------------------
-- prices

-- What the game's price is here, for one as new: $, before the road's own prices.
function M.new(value)
  value = math.max(1, tonumber(value) or 0)
  return math.max(value ^ M.BUY, M.OVER * value ^ parts.VALUE)
end

-- What's asked for it: value: the game's price; cond: 0..1 (nil: new); prices: the road's (nil: 1). A round sum, never rounded down to a bargain.
function M.price(value, cond, prices)
  local left = 1
  if cond and cond < M.USED then left = parts.SCRAP + (1 - parts.SCRAP) * math.max(0, cond) ^ 2 end
  local v = M.new(value) * left * (prices or 1)
  local step = v < 50 and 1 or v < 200 and 5 or 10
  return math.max(2, math.ceil(v / step - 0.001) * step)
end

-- Its state, in words: 'new', 'used, 62 %'.
function M.said(cond) return (not cond or cond >= M.USED) and 'new' or 'used, ' .. units.percent(cond) end

-- How many of a good are ordered at once, and what that is together ($ here, new).
function M.count(g) return g.each and M.SET or 1 end
function M.sum(g, prices) return M.price(g.value, nil, prices) * M.count(g) end

local function has(list, x)
  for _, e in ipairs(list or {}) do if e == x then return true end end
  return false
end

-- A part's name when its maker gave it none: the file's, made readable. 'supercar_bumper_F_carbon' of a 'supercar' -> 'Bumper F carbon'.
function M.plain(part, model)
  local s = tostring(part or '')
  if model and s:sub(1, #model + 1) == model .. '_' and #s > #model + 1 then s = s:sub(#model + 2) end
  s = s:gsub('[_%s]+', ' '):gsub('^%s+', ''):gsub('%s+$', '')
  return s == '' and 'Part' or s:sub(1, 1):upper() .. s:sub(2)
end
local function nameOf(book, part, model)
  local n = book.say and book.say(part)
  if type(n) ~= 'string' or n:find('^%s*$') or n:find('^ui%.') then return M.plain(part, model) end
  return (n:gsub('^%s+', ''):gsub('%s+$', ''))
end

local function median(l)
  table.sort(l)
  return l[math.floor((#l + 1) / 2)]
end

------------------------------------------------------------------------------------------
-- a part by itself, out of the game's file of it. A book: { part = fn(name) -> the part as jbeam/io gives it, fit = fn(slot) -> the names that go in it, say = fn(name) -> its name
-- in words (or nil) }

-- The kg of its nodes, by their names (two parts may share one: the last says what it weighs); and what a wheel's or a tyre's say of theirs ({ rays, hub, tyre }), which are made only when the car is.
local function weigh(p)
  local kg, w = {}, 0
  for _, row in ipairs(type(p.nodes) == 'table' and p.nodes or {}) do
    if type(row) == 'table' then
      if row[1] == nil then w = tonumber(row.nodeWeight) or w
      elseif tonumber(row[2]) then
        local own = type(row[#row]) == 'table' and tonumber(row[#row].nodeWeight)
        kg[tostring(row[1])] = own or w
      end
    end
  end
  local round
  for _, row in ipairs(type(p.pressureWheels) == 'table' and p.pressureWheels or {}) do
    if type(row) == 'table' and row[1] == nil then
      round = round or {}
      round.rays, round.hub, round.tyre = tonumber(row.numRays) or round.rays, tonumber(row.hubNodeWeight) or round.hub, tonumber(row.nodeWeight) or round.tyre
    end
  end
  return kg, round
end

-- What a part is when it's bought: itself with what the factory puts into it, for this version of the car where that says (stock: { [slot path] = part }: a gearbox's own default may be
-- the one for four-wheel drive). { tree (as units.lua's, with paths and what fits), value (the game's $), kg }; without: { [unit id] = true } isn't in it (an engine comes without its
-- exhaust); own: the $ of the part itself (0: its maker didn't say). path: the slot it's for; nil: there's no such part.
function M.fresh(book, name, path, model, without, stock)
  local nodes, value, round, wheel = {}, 0, {}, false
  local function make(part, at, depth)
    local p = book.part(part)
    if not p then return nil end
    local k, r = weigh(p)
    if depth == 0 then wheel = r ~= nil end
    for id, x in pairs(k) do nodes[id] = x end
    value = value + math.max(0, tonumber(type(p.information) == 'table' and p.information.value) or 0)
    for key, v in pairs(r or {}) do round[key] = v end
    local node = { chosenPartName = part, path = at }
    for _, s in ipairs(depth < M.DEPTH and type(p.slots2) == 'table' and p.slots2 or {}) do
      local id = s.name or s.type
      if id then
        node.children = node.children or {}
        local to = at .. id .. '/'
        local child
        local unit = units.list({ children = { [id] = { chosenPartName = '', path = to } } }, model)
        local out = false
        for u in pairs(unit) do out = out or (without and without[u]) or false end
        local fits = book.fit(s) or {}
        local own = stock and stock[to]
        if own ~= '' and not has(fits, own) then own = nil end
        if own == nil then own = s.default or '' end
        if not out and own ~= '' then child = make(own, to, depth + 1) end
        child = child or { chosenPartName = '', path = to }
        child.suitablePartNames = fits
        node.children[id] = child
      end
    end
    return node
  end
  local tree = make(name, path or '/', 0)
  if not tree then return nil end
  local kg = 0
  for _, x in pairs(nodes) do kg = kg + x end
  if wheel and round.rays then kg = 2 * round.rays * ((round.hub or 0) + (round.tyre or 0)) end     -- (a wheel weighs what its rim and tyre do; its axle's stubs stay on the car)
  local info = book.part(name).information
  return { tree = tree, value = value, own = math.max(0, tonumber(type(info) == 'table' and info.value) or 0), kg = math.floor(kg * 10 + 0.5) / 10, rolls = wheel and round.rays ~= nil }
end

------------------------------------------------------------------------------------------
-- everything that fits a car

-- The places of a car things go in: the big units, and what other modules can take off by itself (M.sources: fn(tree, model, gone) -> as units.list, each may say its group).
M.sources = { units.list, function(tree, model, gone)
  local out = {}
  for _, p in ipairs(pieces.list(tree, model, gone)) do
    local k = pieces.kind(p.id) or {}
    out[p.id] = out[p.id] or setmetatable({ piece = p.id, rank = 100 + (k.order or 99) + (p.id:find('_R$') and 0.5 or 0), choices = pieces.fits(p), kg = k.kg, pair = k.set }, { __index = p })
  end
  return out
end }

-- The names of what goes in a place: what's in it, and what else fits (of the small pieces not those for a car steered on the other side).
local function choices(u)
  if not u.choices then return u.slot.suitablePartNames or {} end
  local out = { u.part ~= '' and u.part or nil }
  for _, n in ipairs(u.choices) do out[#out + 1] = n end
  return out
end

local function places(tree, model, gone)
  local out = {}
  for _, list in ipairs(M.sources) do
    for id, u in pairs(list(tree, model, gone)) do out[id] = out[id] or u end
  end
  return out
end

local function groupOf(u)
  if u.group then
    for _, g in ipairs(M.GROUPS) do if g.id == u.group then return g.id end end
    return 'other'
  end
  for _, g in ipairs(M.GROUPS) do
    for _, of in ipairs(g.of) do if u.id:sub(1, #of) == of then return g.id end end
  end
  return 'other'
end

-- The big units that aren't in a new one: what drops off this one by itself; for a small piece every one (a turbo comes without the exhaust that hangs on it, a hub without its wheel).
local ALL = setmetatable({}, { __index = function(_, id) return units.byId[id] ~= nil end })
local function dropsOf(u)
  if u.kind then return ALL end
  local out = {}
  local d = units.byId[u.id] or {}
  for _, x in ipairs(d.drops or {}) do out[x] = true end
  for _, x in ipairs(d.bare or {}) do out[x] = true end     -- (nor an axle's wheels: they come off before it)
  return out
end

local RANK = { wheel = 11.5 }
for i, u in ipairs(units.UNITS) do RANK[u.id] = i end

-- What a tree has in its slots: { [slot path] = part }.
function M.flat(tree)
  local out = {}
  local function walk(node, path)
    for id, child in pairs(node.children or {}) do
      local to = child.path or (path .. id .. '/')
      out[to] = child.chosenPartName or ''
      walk(child, to)
    end
  end
  walk(tree, '/')
  return out
end

-- A wheel's name taken apart, to put them on a page by their looks: '13x5 Ibishu Steel Rear Wheels (Weathered)' -> 'Ibishu Steel', '13x5', 'Weathered'.
function M.wheel(name)
  name = tostring(name or '')
  local size, rest = name:match('^(%d+x[%d%.]+)%s+(.+)$')
  rest = rest or name
  local colour = rest:match('%(([^()]+)%)%s*$')
  if colour then rest = rest:gsub('%s*%([^()]+%)%s*$', '') end
  rest = rest:gsub('%s+Front Wheels?$', ''):gsub('%s+Rear Wheels?$', ''):gsub('%s+Wheels?$', '')
  return rest, size, colour
end

-- Everything that fits. c: { tree (its config.partsTree), model, stock (the tree of its version as it was made: what a new part comes with), gone (its wheels that are off:
-- { FL = true }), breathe (nil, or called now and then: a big car takes a while), off (units that are off: { [id] = true }), book, prices (the road's), cond = fn(place id) -> how what's in it is }.
-- A list of { id, group, place, name (what the game calls it), where (the place in words), part, kg, big (two hands or more: no backpack takes it), value (the game's $), new, price ($ here),
--   on (that's in it now), cond (of what's in it now), rank (of its place in the chapter), look, size, colour (a wheel's),
--   needs = { id, name } (it goes in only once this other one is in: a five-lug wheel, once the hubs are), also = { names } (what you have there won't go on it: new ones too),
--   each = true (one of two: both wheels of an axle are of a kind),
--   takes = { [place] = { [part] = true } } (what goes in it in turn, of a good that isn't in), unit or piece, path, tree (what goes in the slot), build = { { path, tree } ... } (all that's to be in the car, in this order) },
-- by the shelf, the place, the price.
function M.list(c)
  local book, out, by = c.book, {}, {}
  local stock = c.stock and M.flat(c.stock)
  local at = places(c.tree, c.model, c.gone)
  local order = {}
  for id in pairs(at) do order[#order + 1] = id end
  table.sort(order)

  -- a wheel is one thing for all four corners: called by its front's name
  local function key(u, part)
    if not u.wheel then return u.id, part end
    return 'wheel', units.turn({ chosenPartName = part }, 'R', 'F').chosenPartName
  end

  local pages = {}
  local function page(part, u)
    local k = part .. '|' .. u.path .. '|' .. u.id
    if pages[k] == nil then
      local p = book.part(part)
      pages[k] = p and not (p.information and p.information.isAuxiliary) and M.fresh(book, part, u.path, c.model, dropsOf(u), stock) or false
    end
    return pages[k] or nil
  end

  local rest = {}                                          -- (good -> what the parts in it cost, for one whose own price nobody knows)
  local function put(u, part, needs)
    if c.breathe then c.breathe() end
    local place, as = key(u, part)
    local id = place .. ':' .. as
    local was = by[id]
    local on = u.part == part and not needs and not (c.off and c.off[u.id])
    if was then
      if on then was.on, was.cond = true, was.cond or c.cond and c.cond(u.id) or nil end
      if was.needs and (not needs or needs.price < was.needs.price) then
        table.remove(was.build, 1)
        was.needs = needs
        if needs then table.insert(was.build, 1, needs.build) end
      end
      return
    end
    local f = page(part, u)
    local built = f and { { path = u.path, tree = units.slim(f.tree) } }
    if f and u.paths and #u.paths > 1 then                 -- (one thing for both sides: skirts)
      local kg, value, own, all = 0, 0, 0, {}
      for path in pairs(pieces.swap(u, part)) do all[#all + 1] = path end
      table.sort(all)
      built = {}
      for _, path in ipairs(all) do
        local x = M.fresh(book, pieces.swap(u, part)[path].chosenPartName, path, c.model, dropsOf(u), stock)
        if x then kg, value, own, built[#built + 1] = kg + x.kg, value + x.value, own + x.own, { path = path, tree = units.slim(x.tree) } end
      end
      f = { tree = f.tree, kg = kg, value = value, own = own }
    end
    -- (nothing anybody would sell: a plate, a passenger; in a wheel's place, skids)
    if not f or u.wheel and not (f.rolls and f.kg > 2) or f.own <= 0 and part:lower():find('licen[cs]e_?plate') then return end
    local value = u.wheel and f.value / 2 or f.value        -- (the game's are for both of an axle)
    local pack = u.wheel and 'part_wheel' or parts.PACK[u.id]
    local kg = f.kg < 0.3 and u.kg or f.kg                  -- (the game gives it no metal of its own)
    if (kg or 0) <= 0 then kg = nil end
    local name = nameOf(book, part, c.model)
    if u.pair then name = name:gsub('%f[%a]Left%s', ''):gsub('%f[%a]Right%s', '') end
    local look, size, colour
    if u.wheel then
      look, size, colour = M.wheel(name)
      name = (size and size .. ' ' or '') .. look .. (colour and ', ' .. colour:lower() or '')
    end
    local g = { id = id, place = place, unit = not u.kind and u.id or nil, piece = u.piece or u.kind and u.id or nil, group = groupOf(u), rank = u.rank or RANK[place] or 99, where = u.wheel and 'Wheels' or u.name, part = part, name = name, kg = kg,
      look = look, size = size, colour = colour,
      big = (pack == 'part_lump' or pack == 'part_panel' or pack == 'part_seat' or (kg or 0) > parts.BAG_KG) or nil, value = value, new = M.price(value), price = M.price(value, nil, c.prices),
      on = on or nil, cond = on and c.cond and c.cond(u.id) or nil, each = u.wheel and true or nil, path = u.path, tree = built[1].tree, needs = needs, build = built }
    if f.own <= 0 then rest[g] = u.wheel and f.value / 2 or f.value end
    if needs then table.insert(g.build, 1, needs.build) end
    -- (what hangs on it now and comes off for the change: does it go on the new one?)
    if not on and not needs then
      local inside = places({ children = { [u.path:match('([^/]+)/$')] = f.tree } }, c.model)
      local without, said = dropsOf(u), {}
      for _, x in ipairs(order) do
        local old = at[x]
        if without[x] and not old.kind and x ~= u.id and old.part ~= '' and old.path:sub(1, #u.path) == u.path and not (inside[x] and has(inside[x].slot.suitablePartNames, old.part)) then
          local name = old.wheel and 'Wheels' or old.name
          if not said[name] then
            said[name], g.also = true, g.also or {}
            g.also[#g.also + 1] = name
          end
        end
      end
    end
    by[id] = g
    out[#out + 1] = g
  end

  for _, id in ipairs(order) do
    for _, part in ipairs(choices(at[id])) do put(at[id], part) end
  end
  -- what goes in once something else is in: the places inside what isn't in it now
  for _, id in ipairs(order) do
    local u = at[id]
    if not (u.wheel and u.wheel ~= 'FL' and u.wheel ~= 'RL') then
      for _, part in ipairs(choices(u)) do
        local g = by[table.concat({ key(u, part) }, ':')]
        if g and not g.on and not g.needs then
          local f = page(part, u)
          local inside = places({ children = { [u.path:match('([^/]+)/$')] = f.tree } }, c.model)
          local names = {}
          for x in pairs(inside) do if x ~= u.id then names[#names + 1] = x end end
          table.sort(names)
          g.takes = {}
          for _, x in ipairs(names) do
            for _, p in ipairs(choices(inside[x])) do
              local place, as = key(inside[x], p)
              g.takes[place] = g.takes[place] or {}
              g.takes[place][as] = true
              put(inside[x], p, { id = g.id, name = g.name, price = g.price, build = g.build[1] })
            end
          end
        end
      end
    end
  end

  -- (no price, no weight given, as mods often leave it: what the others that go there cost and weigh, the middle one)
  local cost, heavy = {}, {}
  for _, g in ipairs(out) do
    cost[g.place], heavy[g.place] = cost[g.place] or {}, heavy[g.place] or {}
    if not rest[g] then table.insert(cost[g.place], g.value) end
    if g.kg then table.insert(heavy[g.place], g.kg) end
  end
  for _, g in ipairs(out) do
    local guess = M.GUESS[g.place] or M.GUESS[(g.place:gsub('_.*$', ''))]
    if rest[g] then
      g.value = rest[g] + (median(cost[g.place]) or guess and guess[1] * (g.each and 0.5 or 1) or M.GUESS_ANY)
      g.new, g.price, g.guessed = M.price(g.value), M.price(g.value, nil, c.prices), true
    end
    g.kg = g.kg or median(heavy[g.place]) or guess and guess[2] or nil
    if g.kg and g.kg > parts.BAG_KG then g.big = true end
  end

  local rank = {}
  for i, g in ipairs(M.GROUPS) do rank[g.id] = i end
  table.sort(out, function(a, b)
    local x, y = rank[a.group] or 99, rank[b.group] or 99
    if x ~= y then return x < y end
    if a.rank ~= b.rank then return a.rank < b.rank end
    if a.value ~= b.value then return a.value < b.value end
    return a.id < b.id
  end)
  return out
end

function M.find(goods, id)
  for _, g in ipairs(goods or {}) do if g.id == id then return g end end
end

-- Can these two be in the car together? (An exhaust made for the old engine can't, with another engine in.)
function M.together(a, b)
  if #a.path > #b.path then a, b = b, a end
  if a.place == b.place then return a.id == b.id end
  if a.on or b.path:sub(1, #a.path) ~= a.path then return true end
  return a.takes ~= nil and a.takes[b.place] ~= nil and a.takes[b.place][b.id:sub(#b.place + 2)] == true
end

-- A good as the thing it becomes: what the workshop needs to make it (parts.loose: that car's version with this part in it). car: { model, config, parts } (as in its record).
function M.recipe(g, car, cond)
  local put = {}
  for path, tree in pairs(car.parts or {}) do put[path] = tree end
  for _, b in ipairs(g.build) do
    for path in pairs(put) do if path:sub(1, #b.path) == b.path then put[path] = nil end end      -- (what was changed inside it before is out with the old one)
    put[b.path] = b.tree
  end
  return { unit = g.unit, piece = g.piece, part = g.part, model = car.model, config = car.config, parts = put, cond = cond or 1 }
end

------------------------------------------------------------------------------------------
-- a stand's own few

M.STAND = { 2, 4 }          -- car parts at a stand on a day, least and most
M.STRAY = 0.18              -- how often one of them is for a car you don't have
M.HERE = 3                  -- the car you came with counts so many times as much as another of yours
M.COND = { 0.35, 0.92 }     -- how much is left of what lies there: it's all used
M.OFF_W, M.WORN_W = 4, 2.5  -- a place with nothing in it, or something under WORN in it, is so much likelier to be helped
M.WORN = 0.5
M.BIG_W = 0.35              -- an engine, an axle: seldom among the fish
M.CHEAP = 0.45              -- the dearer, the rarer: by its price to the power of this
M.WANTED_W = 3              -- one you're looking for is so much likelier
M.KEEP_SEEN = 12            -- things that lay at stands lately don't lie at the next one

-- Is it a thing for a stand of that car's? Only what goes in just so, and what's in it already only when that is worn or off.
local function lies(g, worn) return not g.needs and (not g.on or worn) end

-- What lies there today. c: { seed (the road's), site (the stand's id), day, prices, cars = { { id, model, name, here, goods (list's), off = { [place] = true }, cond = { [place] = 0..1 } } ... } (yours),
-- strays = the same of others, seen = { ids }, wanted = fn(good) -> are you looking for it? }. A list of { n, car (its id, nil: none of yours), model, carName, good, cond, said, price }.
function M.stand(c)
  local out, had, big = {}, {}, false
  local seen = {}
  for _, id in ipairs(c.seen or {}) do seen[id] = true end
  local function roll(...) return director.roll(c.seed or 1, 'stand', c.site, c.day, ...) end
  local function draw(list, x)
    local sum = 0
    for _, e in ipairs(list) do sum = sum + e[2] end
    x = x * sum
    for _, e in ipairs(list) do
      x = x - e[2]
      if x < 0 then return e[1] end
    end
    return list[#list] and list[#list][1]
  end
  local n = M.STAND[1] + math.floor(roll('n') * (M.STAND[2] - M.STAND[1] + 1))
  for i = 1, n do
    for try = 1, 4 do                                       -- (a place that's had, a thing seen elsewhere: another)
      local stray = #(c.strays or {}) > 0 and (#(c.cars or {}) == 0 or roll(i, 'stray') < M.STRAY)
      local from = {}
      for _, car in ipairs(stray and c.strays or c.cars or {}) do from[#from + 1] = { car, car.here and M.HERE or 1 } end
      local car = draw(from, roll(i, try, 'car'))
      if not car then break end
      local by, order = {}, {}
      for _, g in ipairs(car.goods or {}) do
        local cond = car.cond and car.cond[g.place]
        local off = car.off and car.off[g.place]
        if lies(g, off or cond and cond < M.WORN) and not had[car.model .. g.place] and not seen[car.model .. '/' .. g.id] and not (big and g.big and (g.kg or 0) > 60) then
          if not by[g.place] then
            by[g.place] = { w = (off and M.OFF_W or cond and cond < M.WORN and M.WORN_W or 1) * (g.big and (g.kg or 0) > 60 and M.BIG_W or 1), goods = {} }
            order[#order + 1] = g.place
          end
          local l, sought = by[g.place].goods, c.wanted and c.wanted(g)
          l[#l + 1] = { g, (sought and M.WANTED_W or 1) / g.new ^ M.CHEAP }
          if sought and not by[g.place].sought then by[g.place].sought, by[g.place].w = true, by[g.place].w * M.WANTED_W end
        end
      end
      table.sort(order)
      local at = {}
      for _, p in ipairs(order) do at[#at + 1] = { p, by[p].w } end
      local place = draw(at, roll(i, try, 'place'))
      if place then
        local g = draw(by[place].goods, roll(i, try, 'thing'))
        local cond = math.floor((M.COND[1] + (M.COND[2] - M.COND[1]) * roll(i, 'cond')) * 100 + 0.5) / 100
        had[car.model .. place] = true
        big = big or g.big and (g.kg or 0) > 60
        out[#out + 1] = { n = #out + 1, car = not stray and car.id or nil, model = car.model, carName = car.name, good = g, cond = cond, said = M.said(cond), count = g.each and M.PAIR or 1, price = M.price(g.value, cond, c.prices) * (g.each and M.PAIR or 1),
          recipe = M.recipe(g, car, cond) }
        break
      end
    end
  end
  return out
end

-- The stand of today out of the saved state (st: { stands, seen }), laid out by make() (-> stand's list) the first time you come by that day: it stays as it was while you're gone, and what
-- you bought is gone from it. Plain data only: what's kept of a thing is what's sold and made.
function M.today(st, site, day, make)
  st.stands, st.seen = st.stands or {}, st.seen or {}
  local s = st.stands[site]
  if s and s.day == day then return s.things end
  for id, x in pairs(st.stands) do if x.day ~= day then st.stands[id] = nil end end
  s = { day = day, things = {} }
  for _, t in ipairs(make(st.seen) or {}) do
    s.things[#s.things + 1] = { n = t.n, car = t.car, model = t.model, carName = t.carName, id = t.good.id, place = t.good.place, where = t.good.where, name = t.good.name, kg = t.good.kg,
      big = t.good.big, also = t.good.also, count = t.count > 1 and t.count or nil, cond = t.cond, said = t.said, price = t.price, recipe = t.recipe }
    table.insert(st.seen, 1, t.model .. '/' .. t.good.id)
    st.seen[M.KEEP_SEEN + 1] = nil
  end
  st.stands[site] = s
  return s.things
end

-- One of them bought: it, off the stand; or nil and why.
function M.buy(st, site, n, money)
  local s = st.stands and st.stands[site]
  for i, t in ipairs(s and s.things or {}) do
    if t.n == n then
      if t.price > money then return nil, 'You are $' .. (t.price - money) .. ' short' end
      return table.remove(s.things, i)
    end
  end
  return nil, 'It is gone'
end

------------------------------------------------------------------------------------------
-- ordered by phone

M.MAX_ORDERS = 12           -- parts on their way or waiting, at once
M.AWAY_M = 800              -- m: the next stop is sent to only from this far: nearer, it would be there before you've turned the key; the one after it is
M.MARKET_S = 1200           -- s of play until it's at a market (it comes with the next van); a stop of your road has it when you come
M.WAIT_DAYS = 3             -- days it waits for you there; on the last you're told
M.BACK = 0.7                -- never fetched, or called off: so much of your money comes back (the van was paid)

-- Where an order can go: the next stop of your road that isn't here, then the markets you know, the nearest first. c: { stops (the road's), leg (the one you're on your way to), markets,
-- dist = fn(place) -> m }. A list of { kind = 'stop' | 'market', id, name, x, y, z, lat, lon, m, wait (s till it's there) }, three at most.
function M.wheres(c)
  local out = {}
  local function add(kind, p, id, wait)
    out[#out + 1] = { kind = kind, id = id, name = p.name, x = p.x, y = p.y, z = p.z, lat = p.lat, lon = p.lon, m = c.dist(p), wait = wait }
  end
  for i = c.leg or 1, #(c.stops or {}) do
    local d = c.dist(c.stops[i])
    if not d or d >= M.AWAY_M then add('stop', c.stops[i], i, 0) break end
  end
  local near = {}
  for _, s in ipairs(c.markets or {}) do
    local d = c.dist(s)
    if d then near[#near + 1] = { s, d } end
  end
  table.sort(near, function(a, b) return a[2] < b[2] end)
  for _, e in ipairs(near) do
    if #out >= 3 then break end
    add('market', e[1], e[1].id, M.MARKET_S)
  end
  return out
end

-- An order, paid now. st: the saved state ({ orders = { ... }, seq }); c: { good, car = { id, name, model, config, parts }, to (wheres'), now (s of play), money, prices }. The order, which costs
-- order.price; or nil and why.
function M.order(st, c)
  st.orders = st.orders or {}
  if #st.orders >= M.MAX_ORDERS then return nil, 'Twelve parts are on their way or waiting already' end
  if not c.to then return nil, 'There is nowhere to send it' end
  local g = c.good
  local price = M.sum(g, c.prices)
  if price > (c.money or 0) then return nil, 'You are $' .. (price - (c.money or 0)) .. ' short' end
  st.seq = (st.seq or 0) + 1
  local o = { n = st.seq, name = g.name, where = g.where, id = g.id, part = g.part, car = c.car.id, carName = c.car.name, model = c.car.model, kg = g.kg, big = g.big, price = price, count = g.each and M.SET or nil,
    recipe = M.recipe(g, c.car, 1), at = { kind = c.to.kind, id = c.to.id, name = c.to.name, x = c.to.x, y = c.to.y, z = c.to.z, lat = c.to.lat, lon = c.to.lon },
    ready = c.now + (c.to.wait or 0) }
  st.orders[#st.orders + 1] = o
  return o
end

local function take(st, n)
  for i, o in ipairs(st.orders or {}) do if o.n == n then return table.remove(st.orders, i) end end
end

-- What comes back if it's called off: all of it when the car it's for is gone, else BACK of it. owned: fn(car id) -> is it still yours?
function M.refund(o, owned)
  if owned and not owned(o.car) then return o.price end
  return math.floor(o.price * M.BACK + 0.5)
end

-- Called off: $ that come back, and the order; or nil.
function M.off(st, n, owned)
  local o = take(st, n)
  if o then return M.refund(o, owned), o end
end

-- Now and then: now (s of play), day (the road's), owned. What there is to tell: { { order, what = 'here' | 'last' (its last day) | 'gone' (its car: once) | 'back' (it went back), sum (of
-- 'back') } ... }; what went back is off the list, its sum yours.
function M.tick(st, now, day, owned)
  local news = {}
  for i = #(st.orders or {}), 1, -1 do
    local o = st.orders[i]
    if not o.till and now >= o.ready then
      o.till = day + M.WAIT_DAYS
      news[#news + 1] = { order = o, what = 'here' }
    elseif o.till and day > o.till then
      table.remove(st.orders, i)
      news[#news + 1] = { order = o, what = 'back', sum = M.refund(o, owned) }
    elseif o.till and day == o.till and not o.last then
      o.last = true
      news[#news + 1] = { order = o, what = 'last' }
    end
    if owned and not o.orphan and st.orders[i] == o and not owned(o.car) then
      o.orphan = true
      news[#news + 1] = { order = o, what = 'gone' }
    end
  end
  return news
end

-- The orders that wait here. dist: fn(place) -> m (nil: not known now).
function M.waiting(st, dist, reach)
  local out = {}
  for _, o in ipairs(st.orders or {}) do
    local d = o.till and dist(o.at)
    if d and d <= reach then out[#out + 1] = o end
  end
  return out
end

-- Fetched: the order (its recipe makes the thing), off the list; nil: it isn't there.
function M.fetch(st, n)
  for _, o in ipairs(st.orders or {}) do if o.n == n and o.till then return take(st, n) end end
end

-- Where it is, in a line for the phone.
function M.line(o, now, day)
  if not o.till then
    if o.at.kind == 'stop' then return 'Waits for you at ' .. o.at.name end
    return string.format('At %s in %d min', o.at.name, math.max(1, math.ceil((o.ready - now) / 60)))
  end
  local left = o.till - day
  return string.format('Waits at %s, %s', o.at.name, left <= 0 and 'its last day' or left == 1 and 'till tomorrow' or 'for ' .. left .. ' more days')
end

-- What's told of it (tick's news), in a line.
function M.told(e)
  local o = e.order
  if e.what == 'here' then return string.format('%s for your %s is at %s', o.name, o.carName, o.at.name) end
  if e.what == 'last' then return string.format('%s goes back tomorrow: it waits at %s', o.name, o.at.name) end
  if e.what == 'gone' then return string.format('The car %s was for is gone. Fetch it anyway, or call it off: all your money comes back', o.name) end
  return string.format('%s went back unfetched · +$%d', o.name, e.sum)
end

------------------------------------------------------------------------------------------
-- the game's files

local books = {}
-- Is there (still) such a car, such a part in the game's files? (A mod that was taken out again takes its own with it.) part: nil: just the car.
function M.there(model, part)
  local ok, info = pcall(core_vehicles.getModel, model)
  info = ok and info or nil
  if not (info and (info.model and next(info.model) or info.configs and next(info.configs))) then return false end
  if not (part and books[model]) then return true end          -- (its files aren't read for this alone)
  local fine, p = pcall(books[model].part, part)
  return not fine or p ~= nil
end

-- The game's own files of a model as a book.
function M.book(model)
  if books[model] then return books[model] end
  local io = require('jbeam/io')
  local ctx = io.startLoading({ '/vehicles/' .. model .. '/', '/vehicles/common/' })
  local known, words, map = {}, io.getAvailableParts(ctx) or {}, io.getAvailableSlotNameMap(ctx)
  local b = {
    part = function(name)
      if known[name] == nil then known[name] = io.getPart(ctx, name) or false end
      return known[name] or nil
    end,
    fit = function(slot) return (io.getCompatiblePartNamesForSlot(ctx, slot, map)) end,
    say = function(name)
      local w = words[name]
      return w and core_vehicle_partmgmt.getTranslation(w.description, 'ui.vehicleconfig.information.name.') or nil
    end,
  }
  books[model] = b
  return b
end
function M.forget() books = {} end

return M
