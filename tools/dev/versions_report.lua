-- trip/versions.lua on the game's own files, without the game: python tools/dev/jbeam_offline.py --lua tools/dev/versions_report.lua MODEL ...
-- What it finds on each car, how long each reading takes; and that it's what tests/versions_stock.lua says (made by stock_versions.py another way).
local ver = require('beamngFishing/trip/versions')
local units = require('beamngFishing/trip/units')
local names, out = { ... }, {}
local function cards(model)
  local cfg = {}
  for _, id in ipairs(configs(model)) do cfg[id] = jsonReadFile('/vehicles/' .. model .. '/info_' .. id .. '.json') or {} end
  return cfg
end
local models = {}
for _, m in ipairs(names) do
  local info = jsonReadFile('/vehicles/' .. m .. '/info.json') or {}
  info.Source = ver.OFFICIAL
  models[m] = { model = info, configs = cards(m) }
end
local lib = jsonReadFile('/vehicles/common/paintLibraries/common.paintLibrary.json')
for _, m in pairs(models) do
  m.model.paints = m.model.paints or {}
  for id, p in pairs(lib and lib.paints or {}) do m.model.paints[p.name or id] = m.model.paints[p.name or id] or p m.model.paints[id] = m.model.paints[id] or p end
end
local file
ver.game = { version = function() return 'offline' end, models = function() return models end, model = function(m) return models[m] end, tree = function(m, c) local t = tree(m, c) return t and t.partsTree end, part = part, load = function() return file end,
  save = function(t) file = t end }
local ok, stock = pcall(dofile, 'tests/versions_stock.lua')
for _, m in ipairs(names) do
  local t0 = os.clock()
  local list = ver.list(m)
  local most, sum, n, same, diff = 0, 0, 0, 0, {}
  for _, v in ipairs(list) do
    local t = os.clock()
    local u = ver.units(m, v.id, true)
    t = (os.clock() - t) * 1000
    most, sum, n = math.max(most, t), sum + t, n + 1
    local w = {}
    for k, s in pairs(u or {}) do w[#w + 1] = s end
    table.sort(w)
    out[#out + 1] = string.format('  %-28s %-8s n %-5d %4d hp %-7s %s %s', v.id, v.kind, v.n, v.hp, tostring(v.look), v.stickers and 'stickers' or '', u and table.concat(w, ', ') or '-')
  end
  local look = os.clock()
  local verdict = ver.look(m)
  local d = ver.def(m)
  out[#out + 1] = string.format('%s: %s, %d to %d, plain: %s | %d better, %d ms a reading (most %d) | %s, %d ms', m, d and d.name or '?', d and d.years[1] or 0, d and d.years[2] or 0, table.concat(ver.plain(m) or {}, ' '), n, n > 0 and sum / n or 0, most,
    tostring(verdict), (os.clock() - look) * 1000)
end
return table.concat(out, '\n')
