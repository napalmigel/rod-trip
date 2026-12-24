-- What every choice of every small piece does to a car (trip/pieces.lua), by the game's own loader: run by
--   python tools/dev/jbeam_offline.py --lua tools/dev/pieces_report.lua MODEL [CONFIG]
local pieces, parts = require('beamngFishing/trip/pieces'), require('beamngFishing/trip/parts')
local model, config = ...
if not config then
  local most
  for _, c in ipairs(configs(model)) do local p = population(model, c) if not most or p > most then config, most = c, p end end
end
pieces.configOf = function(m, c, changed) return tree(m, c, changed) end
local was = tree(model, config).partsTree
local list = pieces.list(was, model)
local hp, ms = pieces.power(model, config)
local out, silent, bad, long = { string.format('%s %s: %d pieces, %s hp (asked for in %.0f ms)', model, config, #list, tostring(hp), ms) }, 0, 0, 0
for _, p in ipairs(list) do
  local set = pieces.byId[p.kind].set
  out[#out + 1] = string.format('%s | %s | %s | %s | %s', p.id, p.name, p.on or 'body', p.at, p.part ~= '' and pieces.nameOf((part(model, p.part) or {}).information, p.part, set) or '-')
  for _, name in ipairs(pieces.fits(p)) do
    said = {}
    local w, took = pieces.what(model, config, {}, p.id, name)
    if not w then bad = bad + 1 out[#out + 1] = '     !! ' .. name .. ' ' .. table.concat(said, ' / '):sub(1, 200)
    else
      if not w.line then silent = silent + 1 end
      long = math.max(long, #(w.line or ''), #(w.needs or ''))
      local info = (part(model, name) or {}).information
      out[#out + 1] = string.format('     %-40s $%-6s %-42s %s  %.0f ms%s', pieces.nameOf(info, name, set):sub(1, 40), tostring(info and info.value), w.line or '', w.needs or '', took, #said > 0 and '  !' .. said[1]:sub(1, 100) or '')
    end
  end
end
out[#out + 1] = string.format('%d choices with nothing to say, %d that failed, the longest line %d', silent, bad, long)
return table.concat(out, '\n')
