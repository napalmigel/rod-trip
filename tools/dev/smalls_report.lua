-- Every small part of a car taken out and put back (trip/smalls.lua's way, pieces.put), by the game's own loader: what comes along, whether its place is still there, whether the car loads without it, and as it was with it back:
--   python tools/dev/jbeam_offline.py --lua tools/dev/smalls_report.lua MODEL [CONFIG]
local pieces, units, cars = require('beamngFishing/trip/pieces'), require('beamngFishing/trip/units'), require('beamngFishing/trip/cars')
local model, config = ...
if not config then
  local most
  for _, c in ipairs(configs(model)) do local p = population(model, c) if not most or p > most then config, most = c, p end end
end
local was = tree(model, config).partsTree
local before, big = cars.flat(was), units.list(was, model)
local out, bad = {}, 0
local function say(...) out[#out + 1] = string.format(...) end
local function fault(...) bad = bad + 1 say('  !! ' .. (...), select(2, ...)) end
for _, p in ipairs(pieces.list(was, model)) do
  if p.at ~= 'bench' and p.part ~= '' then
    said = {}
    local puts, lost = pieces.put(model, was, p, '')
    local names = {}
    for i, u in ipairs(lost) do names[i] = u.id end
    say('%s (%s, %s)%s', p.id, p.on or 'body', p.at, #names > 0 and ': with it ' .. table.concat(names, ', ') or '')
    local d = car(model, config, puts)
    local wrong = {}
    for _, x in ipairs(said) do if x:sub(1, 1) == 'E' then wrong[#wrong + 1] = x end end      -- (a warning: a sound that sat on it, a link to it)
    if not d or #wrong > 0 then fault('%s: does not load without it: %s', p.id, table.concat(wrong, ' / '):sub(1, 200)) end
    if d then
      local t = d.config.partsTree
      local again = pieces.get(pieces.list(t, model, nil, puts), p.id)
      if not again then fault('%s: no place for it any more', p.id)
      else
        if again.part ~= '' then fault('%s: there it is again: %s', p.id, again.part) end
        local at, why = pieces.place(pieces.list(t, model, nil, puts), { piece = p.id, part = p.part, tree = units.slim(p.slot) }, p.id)
        if not at then fault('%s: does not go back: %s', p.id, tostring(why))
        else
          local x = at.parts[at.path]
          local back = pieces.put(model, t, again, x.chosenPartName, x.children and x or nil)
          local all = {}
          for k, y in pairs(puts) do all[k] = y end
          for k, y in pairs(back or {}) do all[k] = y end
          local w = back and car(model, config, all)
          if not w then fault('%s: does not load with it back', p.id)
          else
            local is, gone = cars.flat(w.config.partsTree), {}
            for path, part in pairs(before) do if part ~= (is[path] or '') then gone[#gone + 1] = path:match('([^/]+)/$') .. ' ' .. part .. ' -> ' .. tostring(is[path]) end end
            table.sort(gone)
            -- (what came off with it is a thing of its own: that isn't back by itself)
            if #gone > 0 then say('     back, but for %d: %s', #gone, table.concat(gone, ', '):sub(1, 160)) end
          end
        end
      end
    end
  end
end
-- ... and what's in a big part that lies on the ground: every other version of it into it, and that onto the car
pieces.configOf = function(m, c, changed) return tree(m, c or config, changed) end
for _, id in ipairs({ 'engine', 'gearbox', 'wheel_FL', 'wheel_RL', 'susp_F', 'susp_R' }) do
  local u = big[id]
  if u and u.part ~= '' then
    local without = {}
    for _, o in ipairs(units.drops(big, id)) do without[o.path] = true end
    local rec = { unit = id, model = model, part = u.part, tree = units.slim(u.slot, without) }
    local it = pieces.inside(rec, config)
    if not it then fault('%s: no telling what is in it', id)
    else
      local names, n = {}, 0
      for _, p in ipairs(it.list) do
        names[#names + 1] = p.id .. (p.part == '' and ' (none)' or '')
        for _, name in ipairs(p.at == 'bench' and pieces.fits(p) or {}) do
          said = {}
          local puts = pieces.put(model, it.tree, p, name)
          local branch = puts and pieces.branch(it, puts)
          local d = branch and car(model, config, { [u.path] = branch })
          local slot = d and cars.slot(d.config.partsTree, p.path)
          n = n + 1
          if not d then fault('%s: %s with %s does not load', id, p.id, name)
          elseif not slot or slot.chosenPartName ~= name then fault('%s: %s is %s, not %s', id, p.id, tostring(slot and slot.chosenPartName), name) end
        end
      end
      say('on the ground, %s: %s; %d other versions put in', id, table.concat(names, ' '), n)
    end
  end
end
say('%s %s: %d faults', model, config, bad)
return table.concat(out, '\n')
