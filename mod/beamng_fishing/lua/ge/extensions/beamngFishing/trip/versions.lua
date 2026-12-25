-- Which versions of a car somebody was fond of, and what on them is worth looking for: found in the player's own game, whatever cars and mods it has, never in a list of ours.
-- Two steps. The game's cards say at once which versions there are, how many were made, how strong they are, what they're called (list: cheap). What is special on one takes reading its parts tree and its
-- parts' prices (20 to 60 ms): only when it's first needed, one at a time, while you stand (world.lua's study), and kept in settings/beamngFishing/versions.json: for this version of the game, and for each car as
-- long as it has these very versions; a mod more, a mod less, and that car is read anew.
-- And which other cars (mods, stock ones that wrecks.lua's MODELS leave out) could stand about as wrecks: a car or truck with four wheels, an engine and a gearbox our units know; the last proof is that
-- one stands when it's first made, unseen (world.lua): `verdict`.
-- Pure but for `game` at the end (tests/test_trip_versions.lua, on the game's own numbers: tests/versions_stock.lua).
local units = require('beamngFishing/trip/units')
local M = {}

M.OFFICIAL = 'BeamNG - Official'
M.FEW = 1500               -- made at most (the game's Population) of one that's a rare find
M.PLAIN = 3                -- so many of the commonest versions are what a better one is measured by
M.DEARER = 1.3             -- times the ordinary one's price: then a unit is worth looking for
M.STRONG = 1.2             -- times the ordinary one's power: a factory's better version
M.LEAST = 3                -- kinds of units that must be special on one, or it's no find
M.HEAVY = 3500             -- kg: a car heavier than this isn't one of ours: a lorry takes six seconds to make, and has ten wheels
M.UNKNOWN = { ordinary = 5000, rare = 40 }     -- how many were made, where nobody says so (most mods)

M.KINDS = { Rally = 'rally', Race = 'race', Drift = 'drift', Custom = 'custom', Factory = 'sport' }
-- by a word in its name, where the card doesn't say (most mods)
M.CALLED = { { 'rally', 'rally' }, { 'gravel', 'rally' }, { 'drift', 'drift' }, { 'race', 'race' }, { 'track', 'race' }, { 'circuit', 'race' }, { 'hillclimb', 'race' }, { 'time ?attack', 'race' }, { 'turbo', 'turbo' }, { 'sport', 'sport' },
  { '%f[%a]gt', 'sport' }, { '%f[%a]rs%f[%A]', 'sport' }, { 'offroad', 'offroad' }, { 'off[- ]road', 'offroad' }, { 'custom', 'custom' }, { 'tuned', 'custom' }, { 'stage', 'custom' } }
-- a joke, a uniform, a show piece, a film's: nobody's car that was left in a shed
M.NOT = { 'derby', 'drag', 'limo', 'gambl', 'career', 'tutorial', 'guinea', 'pointless', 'skid', '3wheel', 'police', 'polizia', 'carabin', 'gendarm', 'sheriff', 'interceptor', 'unmarked', 'detective', 'bcpd', 'excop', 'taxi', 'service',
  'autobuggy', 'crawler', 'deserttruck', 'firechief', 'driving', 'student', 'junk', 'powerglow', 'turboburger', 'streetclean', 'ambul', 'garage', 'security', 'safetycar', 'parkranger', 'terrible', 'awful', 'horrible', 'miserable',
  'disappoint', 'stunned', 'banger', 'stabil', 'donk', 'chassis', 'vantastic', 'itasha', 'stance', 'runner$', 'apm', 'tricolore', 'stockcar', 'gasser', 'pig_m', 'rennspecht', 'delivery', '_ev_', '_ev$', '_e$', '_qe$', 'dually', 'baja',
  'overland', 'super$', 'crash', 'test', 'blank', 'empty', 'template', 'simple_traffic' }
M.SPORT = { 'sport', '_s_', '_s$', 'gt', '_rs', 'redtail', 'hawk', 'snake', 'special', '^150$' }      -- a factory's stronger one is a sport one by its name; else it's stronger, and only its works are
M.WORKS = { engine = true, gearbox = true, exhaust = true, radiator = true, susp_F = true, susp_R = true }
M.UNITS = { 'engine', 'gearbox', 'exhaust', 'radiator', 'susp_F', 'susp_R', 'wheel_FL', 'wheel_FR', 'wheel_RL', 'wheel_RR', 'bonnet', 'boot', 'bumper_F', 'bumper_R', 'seat_FL', 'seat_FR', 'wing_L', 'wing_R' }
-- The game's word in a part's name, and ours in a note ('the GT exhaust'); none of them: the kind's
M.WORDS = { { 'ultra high performance', 'racing' }, { 'high performance', 'uprated' }, { 'heavy duty', 'heavy duty' }, { 'carbon', 'carbon' }, { '%f[%a]gt%f[%A]', 'GT' }, { '%f[%a]ss%f[%A]', 'stainless' }, { '%f[%a]race%f[%A]', 'racing' },
  { 'racing', 'racing' }, { 'roadsport', 'roadsport' }, { 'rally', 'rally' }, { 'off%-road', 'off-road' }, { '%f[%a]custom%f[%A]', 'hand-made' }, { '%f[%a]tuned%f[%A]', 'tuned' }, { '%f[%a]sport%f[%A]', 'sport' }, { 'scooped', 'scooped' },
  { 'vented', 'vented' }, { 'turbo', 'turbo' }, { '%f[%a]side%f[%A]', 'side' }, { 'forged', 'forged' }, { 'titanium', 'titanium' } }
M.ADJ = { rally = 'rally', race = 'racing', drift = 'drift', custom = 'tuned', sport = 'sport', strong = 'stronger', turbo = 'turbo', offroad = 'off-road' }
M.NOUN = { engine = 'engine', gearbox = 'transmission', exhaust = 'exhaust', radiator = 'radiator', susp_F = 'front axle', susp_R = 'rear axle', bonnet = 'hood', boot = 'trunk lid', bumper_F = 'front bumper', bumper_R = 'rear bumper',
  seat_FL = 'seat', seat_FR = 'seat', wing_L = 'fender', wing_R = 'fender' }
M.COLOURS = { 'green', 'blue', 'red', 'white', 'black', 'silver', 'yellow', 'orange', 'grey', 'gray', 'purple', 'brown', 'gold', 'cream', 'pink' }

------------------------------------------------------------------------------------------
-- the rules (pure)

local function hit(s, list) for _, p in ipairs(list) do if s:find(p) then return true end end return false end

-- What one calls a colour from afar: by its name if that says it, else by the look of it (r, g, b).
function M.colour(c, name)
  name = tostring(name or ''):lower()
  for _, w in ipairs(M.COLOURS) do if name:find(w, 1, true) then return w == 'grey' and 'gray' or w end end
  if not c then return nil end
  local r, g, b = math.max(0, math.min(1, c[1])) ^ 0.4545, math.max(0, math.min(1, c[2])) ^ 0.4545, math.max(0, math.min(1, c[3])) ^ 0.4545
  local hi, lo = math.max(r, g, b), math.min(r, g, b)
  local light, d = (hi + lo) / 2, hi - lo
  local s = d < 1e-6 and 0 or d / (1 - math.abs(2 * light - 1) + 1e-6)
  if s < 0.13 or light < 0.16 or light > 0.93 then return light < 0.3 and 'black' or light < 0.72 and 'gray' or 'white' end
  local h = hi == r and (g - b) / d % 6 or hi == g and (b - r) / d + 2 or (r - g) / d + 4
  h = h * 60
  if h > 15 and h < 45 and light < 0.36 then return 'brown' end
  if h > 25 and h < 60 and light > 0.72 and s < 0.6 then return 'cream' end
  return (h < 14 or h > 340) and 'red' or h < 40 and 'orange' or h < 68 and 'yellow' or h < 170 and 'green' or h < 262 and 'blue' or 'purple'
end

-- A version's three paints out of its card: { { r, g, b } ... } and the first one's name; nil: it doesn't say. paints: the model's, by name.
function M.paints(info, paints, sets)
  local multi = info.defaultMultiPaintSetup
  if type(multi) == 'string' then
    for _, s in pairs(sets or {}) do if type(s) == 'table' and s.name == multi then multi = s break end end
  end
  multi = type(multi) == 'table' and multi or {}
  local out, first = {}, nil
  for i = 1, 3 do
    local name = multi['paint' .. i] or info['defaultPaintName' .. i]
    local p = type(name) == 'string' and paints and paints[name] or type(name) == 'table' and name or nil
    local c = p and p.baseColor
    if c then out[i] = { tonumber(c[1] or c.x) or 0, tonumber(c[2] or c.y) or 0, tonumber(c[3] or c.z) or 0 } end
    if i == 1 then first = type(name) == 'string' and name or type(name) == 'table' and name.name or nil end
  end
  if not out[1] then return nil end
  out[2], out[3] = out[2] or out[1], out[3] or out[1]
  return out, first
end

-- Which kind of a car a version is by its card: 'sport', 'rally' ..., nil: an ordinary one, or none of ours. strong: the power of the ordinary ones.
function M.kind(id, info, strong)
  local name = id:lower()
  if hit(name, M.NOT) or info.isAuxiliary or info.Source == 'Custom' then return nil end      -- (Custom: one the player saved: that's theirs)
  local kind = M.KINDS[info['Config Type'] or '']
  local hp = tonumber(info.Power) or 0
  if not info['Config Type'] then
    local s = name .. ' ' .. tostring(info.Configuration or ''):lower()
    for _, c in ipairs(M.CALLED) do if s:find(c[1]) then kind = c[2] break end end
    if kind == 'sport' and strong > 0 and hp > 0 and hp < M.STRONG * strong then kind = nil end
    return kind
  end
  if kind == 'sport' then
    if hp < M.STRONG * strong or strong <= 0 then return nil end
    if not hit(name, M.SPORT) then kind = 'strong' end
    if name:find('turbo') or name:find('evolution') then kind = 'turbo' end
  end
  if kind and (name:find('offroad') or name:find('beast') or name:find('mighty')) then kind = 'offroad' end
  return kind
end

-- The commonest versions of a model: what most of them are; and true, if none of them is an ordinary car. configs: { [id] = its card }.
function M.ordinary(configs, default)
  local l = {}
  for id, c in pairs(configs or {}) do
    if c.Source ~= 'Custom' and not c.isAuxiliary and not hit(id:lower(), M.NOT) and (c['Config Type'] == 'Factory' or not c['Config Type'] and not M.kind(id, c, 0)) then
      l[#l + 1] = { id, (tonumber(c.Population) or 0) + (id == default and 0.5 or 0) }
    end
  end
  table.sort(l, function(a, b) if a[2] ~= b[2] then return a[2] > b[2] end return a[1] < b[1] end)
  local out = {}
  for i = 1, math.min(M.PLAIN, #l) do out[i] = l[i][1] end
  -- (none that's ordinary: a race truck, a buggy)
  if #out == 0 and default and configs and configs[default] then return { default }, true end
  return out
end

-- The versions of a model somebody was fond of, by the cards alone: { { id, kind, n, hp, look, paint } ... }, the most made first. plain: the ordinary ones' ids.
function M.better(configs, plain, model)
  local is, strong, out = {}, 0, {}
  for _, id in ipairs(plain) do is[id] = true strong = math.max(strong, tonumber((configs[id] or {}).Power) or 0) end
  for id, c in pairs(configs) do
    local kind = not is[id] and M.kind(id, c, strong)
    if kind then
      local paint, name = M.paints(c, model and model.paints, model and model.multiPaintSetups)
      out[#out + 1] = { id = id, kind = kind, n = tonumber(c.Population) or M.UNKNOWN.rare, hp = math.floor(tonumber(c.Power) or 0), paint = paint, look = paint and M.colour(paint[1], name) or nil }
    end
  end
  table.sort(out, function(a, b) if a.n ~= b.n then return a.n > b.n end return a.id < b.id end)
  return out
end

local function branch(node, out)
  out[#out + 1] = node.chosenPartName or ''
  local ids = {}
  for id in pairs(node.children or {}) do ids[#ids + 1] = id end
  table.sort(ids)
  for _, id in ipairs(ids) do branch(node.children[id], out) end
  return out
end
local function price(node, part)
  local p = (node.chosenPartName or '') ~= '' and part(node.chosenPartName)
  local v = p and p.information and tonumber(p.information.value) or 0
  for _, c in pairs(node.children or {}) do v = v + price(c, part) end
  return v
end
local function nameOf(part, name)
  local n = (part(name) or {}).information
  n = n and n.name
  return type(n) == 'string' and n or type(n) == 'table' and tostring(n.txt or '') or ''
end

-- What a note calls a part: 'GT exhaust': the game's own word for it if it's one of WORDS, else the kind's.
function M.word(name, kind, unit)
  if unit:find('^wheel_') then return M.ADJ[kind] .. ' wheel' end
  name = name:lower()
  local noun = unit == 'boot' and (name:find('tailgate') or name:find('hatch')) and 'tailgate' or M.NOUN[unit]
  for _, w in ipairs(M.WORDS) do if name:find(w[1]) then return w[2] .. ' ' .. noun end end
  return M.ADJ[kind] .. ' ' .. noun
end

-- What's special on a version: { [unit] = a note's word for it }, or false: nothing much. tree: its parts tree, plain: { the ordinary ones' trees }, part: fn(name) -> the part as the game's file has it.
-- pause: fn() called now and then (it's long work: M.study does it bit by bit).
function M.special(tree, plain, model, kind, part, pause)
  local mine, old = units.list(tree, model), {}
  for i, t in ipairs(plain) do old[i] = units.list(t, model) end
  local out, kinds = {}, {}
  for _, id in ipairs(M.UNITS) do
    if pause then pause() end
    local u = mine[id]
    if u and u.part ~= '' and (kind ~= 'strong' or M.WORKS[id]) then
      local all, best, fits, there, same = table.concat(branch(u.slot, {}), '|'), 0, false, false, false
      for _, l in ipairs(old) do
        local o = l[id]
        if o and o.part ~= '' then
          there = true
          same = same or table.concat(branch(o.slot, {}), '|') == all
          best = math.max(best, price(o.slot, part))
          for _, p in ipairs(o.slot.suitablePartNames or {}) do fits = fits or p == u.part end
        end
      end
      if there and fits and not same then
        local v, name = price(u.slot, part), nameOf(part, u.part)
        local dear = v > 0 and v >= M.DEARER * math.max(1, best)
        if v == 0 and best == 0 then                     -- (a mod without prices: by its name then)
          for _, w in ipairs(M.WORDS) do dear = dear or name:lower():find(w[1]) ~= nil end
        end
        if dear then out[id], kinds[id:match('^%a+')] = M.word(name, kind, id), true end
      end
    end
  end
  local n = 0
  for _ in pairs(kinds) do n = n + 1 end
  return n >= M.LEAST and out or false
end

-- Is it painted for a team: a design on it that isn't just its colour (rally and race ones: 'the white one with the stickers')?
function M.stickers(tree, kind)
  if kind ~= 'rally' and kind ~= 'race' then return false end
  local yes = false
  local function walk(node)
    for id, c in pairs(node.children or {}) do
      local p = c.chosenPartName or ''
      if id:find('paint_design$') and p ~= '' and not p:find('bodycolored') then yes = true end
      walk(c)
    end
  end
  walk(tree)
  return yes
end

-- Could such a car be one of ours: an engine, a gearbox and four wheels where the workshop finds them? list: units.list's of its commonest version.
function M.passes(list)
  for _, id in ipairs({ 'engine', 'gearbox', 'wheel_FL', 'wheel_FR', 'wheel_RL', 'wheel_RR' }) do if not list[id] or list[id].part == '' then return false end end
  return true
end

------------------------------------------------------------------------------------------
-- asked by the others; the answers come out of M.game

local cars = {}                  -- model -> { plain, list, by = { [id] = version }, trees = { ... } }
local kept = nil                 -- the file: { game, cars = { [model] = { sign, units = { [id] = { [unit] = word } or false }, stickers = { [id] = true }, verdict } } }
local dirty = false
M.stock = nil                    -- (tests: { [model] = { version with units ... } } instead of a game)

local function car(model)
  if cars[model] then return cars[model] end
  local m = M.game and M.game.model(model)
  if not (m and m.configs and next(m.configs)) then return nil end
  local c = { by = {}, model = m.model or {} }
  local configs = m.configs
  if c.model.Source ~= M.OFFICIAL then
    -- (a mod's versions without a card count as 'Custom', as the player's own of a stock car do: here they're the car's)
    configs = {}
    for id, x in pairs(m.configs) do
      local y = {}
      for k, v in pairs(x) do y[k] = v end
      if y.Source == 'Custom' then y.Source = nil end
      configs[id] = y
    end
  end
  c.plain, c.none = M.ordinary(configs, m.model and m.model.default_pc)
  c.list = M.better(configs, c.plain, m.model)
  local ids = {}
  for id in pairs(m.configs) do ids[#ids + 1] = id end
  table.sort(ids)
  c.sign = table.concat(ids, ' ')
  for _, v in ipairs(c.list) do c.by[v.id] = v end
  cars[model] = c
  return c
end

local function store(model)
  if not kept then
    kept = M.game and M.game.load() or nil
    if type(kept) ~= 'table' or type(kept.cars) ~= 'table' or not M.game or kept.game ~= M.game.version() then kept = { game = M.game and M.game.version() or '', cars = {} } end
    -- (one that was being tried when the game ended: it won't be tried again)
    for _, k in pairs(kept.cars) do if k.verdict == 'trying' then k.verdict = false end end
  end
  local c = car(model)
  local k = kept.cars[model]
  if type(k) ~= 'table' or type(k.units) ~= 'table' or (c and k.sign ~= c.sign) then
    k = { sign = c and c.sign or '', units = {}, stickers = {} }
    kept.cars[model] = k
  end
  return k
end

-- The versions of a model somebody was fond of (M.better's; a version's `units` once they're known, false: nothing special).
function M.list(model)
  if M.stock then return M.stock[model] or {} end
  local c = car(model)
  return c and c.list or {}
end
function M.find(model, id)
  for _, v in ipairs(M.list(model)) do if v.id == id then return v end end
end
function M.plain(model)
  if M.stock then return nil end
  local c = car(model)
  return c and c.plain or nil
end

-- Read it, into the store. pause: fn() or nil.
local function read(v, model, pause)
  local id, k, c = v.id, store(model), car(model)
  local function rest() if pause then pause() end end
  -- (never pcall round a pause: LuaJIT may, but whoever resumes it guards it too)
  if not c.trees then
    local trees = {}
    for _, p in ipairs(c.plain) do trees[#trees + 1] = M.game.tree(model, p) rest() end
    c.trees = trees
  end
  local t = M.game.tree(model, id)
  rest()
  c.info = c.info or {}
  if t and M.stickers(t, v.kind) then k.stickers = k.stickers or {} k.stickers[id] = true end
  -- (a part is unpacked each time it's asked for: once is enough)
  k.units[id] = t and M.special(t, c.trees, model, v.kind, function(name)
    if c.info[name] == nil then local p = M.game.part(model, name) c.info[name] = p and { information = p.information } or false end
    return c.info[name] or nil
  end, pause) or false
  dirty = true
end
local function failed(model, id, why)
  store(model).units[id] = false
  dirty = true
  if log then log('W', 'beamngFishing', 'a version could not be read: ' .. model .. ' ' .. id .. ': ' .. tostring(why)) end
end

-- What's special on a version: { [unit] = word }, false: nothing; nil: not known yet. now: read it at once if it isn't (some 0.1 s, the first of a model more; else M.study).
function M.units(model, id, now)
  local v = M.find(model, id)
  if not v then return false end
  if v.units ~= nil then return v.units end
  local k = store(model)
  if k.units[id] == nil and now then
    local ok, why = pcall(read, v, model)
    if not ok then failed(model, id, why) end
  end
  v.units, v.stickers = k.units[id], k.stickers and k.stickers[id] or nil
  return v.units
end

-- The same, bit by bit: ms at most now (one step may take 60). True when it's known.
local job = nil                  -- { model, id, co }
function M.study(model, id, ms)
  if M.units(model, id) ~= nil then return true end
  if not job or job.model ~= model or job.id ~= id then
    local v = M.find(model, id)
    job = { model = model, id = id, co = coroutine.create(function() read(v, model, coroutine.yield) end) }
  end
  local t0 = os.clockhp()
  repeat
    local ok, why = coroutine.resume(job.co)
    if not ok then failed(model, id, why) end
    if not ok or coroutine.status(job.co) == 'dead' then job = nil return true end
  until (os.clockhp() - t0) * 1000 > ms
  return false
end

-- One of a list of versions: the more were made the likelier, but not by much. u: 0..1.
function M.pick(list, u)
  local sum = 0
  for _, v in ipairs(list) do sum = sum + math.sqrt(v.n) + 4 end
  local at = u * sum
  for _, v in ipairs(list) do
    at = at - math.sqrt(v.n) - 4
    if at < 0 then return v end
  end
  return list[#list]
end

-- Other cars than ours (skip: { [model] = true }) there are in this game: their names, in the order of `dice` (fn(name) -> 0..1).
function M.others(skip, dice, mods)
  local l = {}
  for name in pairs(M.game and M.game.models() or {}) do
    if not skip[name] and store(name).verdict ~= false then
      local m = M.game.model(name)
      local i = m and m.model or {}
      if (i.Type == 'Car' or i.Type == 'Truck') and not i.isAuxiliary and (mods or i.Source == M.OFFICIAL) and #(M.plain(name) or {}) > 0 and not car(name).none
        and (tonumber((m.configs[M.plain(name)[1]] or {}).Weight) or 0) < M.HEAVY then l[#l + 1] = { name, dice(name) } end
    end
  end
  table.sort(l, function(a, b) if a[2] ~= b[2] then return a[2] < b[2] end return a[1] < b[1] end)
  local out = {}
  for i, e in ipairs(l) do out[i] = e[1] end
  return out
end

-- What's known of a car as a wreck: true: one stood; 'fits': its parts are what ours are; 'trying': one is being made right now; false: no good; nil: nobody looked.
function M.verdict(model, say)
  local k = store(model)
  if say ~= nil and k.verdict ~= say then
    k.verdict, dirty = say, true
    if say == 'trying' then M.save() end                 -- (if the game goes down with it, it's not tried again)
  end
  return k.verdict
end
-- ... looked at now, if nobody has (some 30 ms).
function M.look(model)
  local k = store(model)
  if k.verdict == nil then
    local ok, fits = pcall(function()
      local t = M.game.tree(model, (M.plain(model) or {})[1])
      return t ~= nil and M.passes(units.list(t, model))
    end)
    M.verdict(model, ok and fits and 'fits' or false)
  end
  return k.verdict
end

-- A car as wrecks.lua's MODELS have one: { model, name, configs, years, often } , or nil: there's no such car in this game.
function M.def(model)
  local c = car(model)
  if not c then return nil end
  local i, y = c.model, nil
  y = type(i.Years) == 'table' and tonumber(i.Years.min) and i.Years or { min = 1992, max = 2016 }
  local name = ((i.Brand and i.Brand ~= '' and i.Brand .. ' ' or '') .. tostring(i.Name or model))
  return { model = model, name = name, configs = #c.plain > 0 and c.plain or nil, years = { math.min(y.min, 2024), math.min(tonumber(y.max) or y.min, 2024) }, often = { 1, 1 }, other = true }
end
-- Is there such a car in this game at all (its mod may be gone)?
function M.there(model) return M.stock ~= nil or not M.game or M.game.models()[model] ~= nil end

function M.save()
  if not (dirty and kept and M.game) then return end
  dirty = false
  M.game.save(kept)
end
function M.forget() cars, kept, dirty, job = {}, nil, false, nil end

------------------------------------------------------------------------------------------
-- the player's own game

M.FILE = '/settings/beamngFishing/versions.json'
local ctx = {}
if rawget(_G, 'core_vehicles') or rawget(_G, 'extensions') then
  M.game = {
    version = function() return tostring(rawget(_G, 'beamng_versionb') or rawget(_G, 'beamng_version') or '?') end,
    models = function()
      local cv = rawget(_G, 'core_vehicles')
      local ok, m = pcall(function() return cv.getModelsData() end)
      return ok and type(m) == 'table' and m or {}
    end,
    model = function(name)
      if not M.game.models()[name] then return nil end
      local ok, m = pcall(core_vehicles.getModel, name)
      return ok and type(m) == 'table' and m or nil
    end,
    tree = function(model, config)
      local c = config and require('beamngFishing/trip/cars').configOf({ model = model, config = config })
      return c and c.partsTree or nil
    end,
    part = function(model, name)
      local io = require('jbeam/io')
      -- (the game empties its shelf of parts now and then)
      if not (ctx[model] and io.isContextValid and io.isContextValid(ctx[model])) then ctx[model] = io.startLoading({ '/vehicles/' .. model .. '/', '/vehicles/common/' }) end
      return io.getPart(ctx[model], name)
    end,
    load = function() return FS:fileExists(M.FILE) and jsonReadFile(M.FILE) or nil end,
    save = function(t) jsonWriteFile(M.FILE, t, false) end,
  }
end

return M
