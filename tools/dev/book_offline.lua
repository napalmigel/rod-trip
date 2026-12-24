-- The parts catalogue read through without a window: trip/book.lua on the game's own part loader (jbeam_offline.py), a few parts ticked, ordered, looked for; what its screen would get, as json for vue_shot.py.
--   python tools/dev/jbeam_offline.py --lua tools/dev/book_offline.lua pessima LX_M out.json exhaust "exhaust:pessima_exhaust_ss" "ecu:pessima_engine_ecu_sport" ...
-- (the place whose page is open, then what's ticked. 'order=' or 'want=' before one: that too)
local args = { ... }
local model, config, file, place = args[1], args[2], args[3], args[4]
local info = jsonReadFile('/vehicles/' .. model .. '/info.json') or {}
local infoConfig = jsonReadFile('/vehicles/' .. model .. '/info_' .. config .. '.json') or {}
core_vehicles = { getModel = function(m)
  if infoConfig.Configuration then infoConfig.Configuration = _tr(infoConfig.Configuration) end
  return { model = { Brand = info.Brand, Name = _tr(info.Name), Years = info.Years, default_pc = config, preview = '/vehicles/' .. m .. '/default.jpg' }, configs = { [config] = infoConfig } }
end }
local words = {}
for _, f in ipairs({ 'main', 'vehicleSystems', 'vehiclesGenerated' }) do
  for k, v in pairs(jsonReadFile('/locales/translations/en-US/' .. f .. '.translation.json') or {}) do words[k] = v end
end
local say
function say(n)
  if type(n) ~= 'table' then return words[n] or words['ui.vehicleconfig.information.name.' .. tostring(n)] or n end
  return ((words[n.txt] or tostring(n.txt)):gsub('{{%s*(%w+)[^}]*}}', function(k) return say(n.ctx and n.ctx[k] or '') end))
end
_tr = say
extensions = extensions or {}
extensions.core_locales = { contextTranslate = function(txt, ctx) return say({ txt = txt, ctx = ctx }) end, translate = say }
core_vehicle_partmgmt = { getTranslation = say, buildConfigFromString = function() error('no') end }
core_camera = { getPosition = function() return vec3(0, 0, 0) end }
be = { getObjectByID = function() end }
local sent
guihooks = { trigger = function(_, v) sent = v end }

local book = require('beamngFishing/trip/book')
local wanted = require('beamngFishing/trip/wanted')
local cars = require('beamngFishing/trip/cars')
cars.configOf = function(rec)
  local c = tree(rec.model, rec.config or config)
  cars.change(c.partsTree, deepcopy(rec.parts or {}))
  return c, rec.config or config
end
-- (pieces.lua asks cars.lua too)
local pieces = require('beamngFishing/trip/pieces')

local car = { id = 'a', model = model, config = config, name = (info.Brand or '') .. ' ' .. (_tr(info.Name) or model), owner = 'you', at = { x = 5, y = 3, z = 0 },
  units = { engine = { cond = 0.58 }, exhaust = { cond = 0.31 }, gearbox = { cond = 0.7 }, wheel_FL = { cond = 0.66 }, radiator = { cond = 0.86 }, bonnet = { cond = 0.74 } } }
local state = { mine = { a = car }, log = { km = 41, days = 2 }, road = { stops = {} }, leg = 1 }
local how = { prices = 1 }
local purse = { money = 640 }
local cx = { cars = cars, P = function() return purse end, area = function() end, trip = function() return { seed = 416 } end, clock = function() return 100 end, saveProfile = function() end, save = function() end,
  sfx = { play = function() end }, openBook = function() end, items = {}, hands = {} }
wanted.setup(function() return state end, nil, function() return 41 end)
book.setup(cx, function() return state, how end, { pay = function(s) purse.money = purse.money - s end, km = function(m) return string.format('%.1f km', m / 1000) end,
  short = function(n, before) return (before or '') .. (n:gsub('^%S+ ', '')) end,
  places = function() return { stops = { { name = 'Kettle Bay', x = 4200, y = 0, z = 0 } }, leg = 1, markets = {}, dist = function(p) return p.x end } end })
local rec = { kind = 'camp', id = 'catalogue', model = model, plan = {} }
local t = os.clock()
assert(book.open(rec))
book.opened(true)
print(string.format('opened: %.0f ms', (os.clock() - t) * 1000))
local frames, longest, all = 0, {}, 0
while sent.busy and frames < 5000 do
  local a = os.clock()
  book.update(0.016)
  local ms = (os.clock() - a) * 1000
  frames, all, longest[#longest + 1] = frames + 1, all + ms, ms
end
table.sort(longest, function(a, b) return a > b end)
print(string.format('the page came after %d frames, %.0f ms of work, the longest frames %.0f, %.0f, %.0f, %.0f ms', frames, all, longest[1] or 0, longest[2] or 0, longest[3] or 0, longest[4] or 0))
for i = 5, #args do
  local what, id = args[i]:match('^(%a+)=(.+)$')
  id = id or args[i]
  book.ui('tick', id)
  if what then book.ui(what, id) end
  if sent.said then print(args[i], sent.said) end
end
if place == 'wheel' or not place:find('/') then book.ui('place', (place:gsub('/.*', ''))) end
local n = 0
t = os.clock()
for _ = 1, 400 do
  local a = os.clock()
  book.update(1)
  local ms = (os.clock() - a) * 1000
  if ms > 5 then n = n + 1 end
end
print(string.format('%d lines worked out in %.0f ms', n, (os.clock() - t) * 1000))
for _, o in ipairs(sent.options) do print(string.format('%-34s %6.1f kg  $%-4d %s%s%s', o.name, o.kg, o.price, o.does or '', o.needs and ' | needs ' .. o.needs or '', o.also and ' | not with ' .. o.also or '')) end
print('sheet', sent.sheet.price, sent.sheet.kg, sent.hp and sent.hp.was .. ' -> ' .. sent.hp.now or 'no hp')
for _, l in ipairs(said or {}) do print(l) end
local function json(x)
  if type(x) == 'string' then return '"' .. x:gsub('[%c"\\]', function(c) return string.format('\\u%04x', c:byte()) end) .. '"' end
  if type(x) ~= 'table' then return tostring(x) end
  local parts_ = {}
  if #x > 0 then for i, v in ipairs(x) do parts_[i] = json(v) end return '[' .. table.concat(parts_, ',') .. ']' end
  for k, v in pairs(x) do parts_[#parts_ + 1] = json(tostring(k)) .. ':' .. json(v) end
  return '{' .. table.concat(parts_, ',') .. '}'
end
local f = io.open(file, 'w')
f:write(json({ BeamNGFishingBook = sent }))
f:close()
