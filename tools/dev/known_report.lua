-- How much of a mod's car we know (trip/known.lua), tried on the game's own with their names taken away, outside the game:
--     python tools/dev/jbeam_offline.py --lua tools/dev/known_report.lua "covet pessima" [wrong]
-- Each car is there four times: as it is, and as three cars of a mod: under another car's name ('car'), with every slot and part of its own called at random ('words': its descriptions are left),
-- and without those too ('bare'). What the first has of big units and small pieces is looked for in the others: found, taken for something else, not found; and what's taken for
-- something it isn't. wrong: say which. Slots and parts that all cars share (/vehicles/common) keep their names, as in a mod.
local pieces, units, known = require('beamngFishing/trip/pieces'), require('beamngFishing/trip/units'), require('beamngFishing/trip/known')
local jio = require('jbeam/io')
local models, wrong = ...

local FAKE = { car = 'modcar', words = 'modwords', bare = 'modbare' }          -- (the folder: /vehicles/modwords_covet/)
local names = {}                                                               -- { [model] = { [its slot or part] = another } }
local function real(path)
  local how, model = tostring(path):match('/vehicles/mod(%l+)_([^/]+)/')
  if not how then return path end
  return (path:gsub('/vehicles/mod%l+_', '/vehicles/')), how, model
end

local function namesOf(model)
  if names[model] then return names[model] end
  local shared, out = {}, {}
  local common = jio.startLoading({ '/vehicles/common/' })
  for slot in pairs(jio.getAvailableSlotNameMap(common)) do shared[slot] = true end
  for _, d in pairs(jio.getAvailableParts(common)) do
    for id, x in pairs(d.slotInfoUi or {}) do
      shared[id] = true
      for _, t in ipairs(x.allowTypes or { x.type }) do shared[t] = true end
    end
  end
  math.randomseed(#model * 7 + model:byte(1))
  local function call(s)
    if type(s) ~= 'string' or s == '' or s == 'main' or shared[s] or out[s] then return end
    local x = {}
    for i = 1, math.random(5, 11) do x[i] = string.char(math.random(97, 122)) end
    out[s] = table.concat(x) .. '_' .. math.random(100, 999)
  end
  local ctx = jio.startLoading({ '/vehicles/' .. model .. '/' })
  for slot in pairs(jio.getAvailableSlotNameMap(ctx)) do call(slot) end
  local all = {}
  for name in pairs(jio.getAvailableParts(ctx)) do all[#all + 1] = name end
  table.sort(all)
  for _, name in ipairs(all) do
    call(name)
    for id, s in pairs(jio.getAvailableParts(ctx)[name].slotInfoUi or {}) do
      call(id) call(s.type)
      for _, t in ipairs(s.allowTypes or {}) do call(t) end
    end
  end
  names[model] = out
  return out
end

-- a file of the mod's: the car's own with the names changed
local function changed(data, how, model)
  if how == 'car' then return data end
  local new = namesOf(model)
  local function to(x)
    if type(x) ~= 'table' then return new[x] or x end
    local out = {}
    for i, y in pairs(x) do out[i] = to(y) end
    return out
  end
  local out = {}
  for name, part in pairs(data) do
    if type(part) == 'table' and part.slotType then
      part.slotType = to(part.slotType)
      for _, key in ipairs({ 'slots', 'slots2' }) do
        local col
        for _, r in ipairs(type(part[key]) == 'table' and part[key] or {}) do
          if not col then col = r
          elseif type(r) == 'table' then
            for i, c in ipairs(col) do
              if c == 'description' then if how == 'bare' then r[i] = '' end else r[i] = to(r[i]) end
            end
          end
        end
      end
      if how == 'bare' then part.information = { name = '', authors = '' } end
      out[new[name] or name] = part
    else out[name] = part end
  end
  -- (a version's file: its parts, or the whole tree)
  if type(out.parts) == 'table' then
    local p = {}
    for slot, x in pairs(out.parts) do p[new[slot] or slot] = new[x] or x end
    out.parts = p
  end
  local function tree(n)
    n.chosenPartName, n.id, n.path, n.partPath, n.suitablePartNames, n.unsuitablePartNames = new[n.chosenPartName] or n.chosenPartName, nil, nil, nil, nil, nil
    local c = {}
    for id, x in pairs(n.children or {}) do tree(x) c[new[id] or id] = x end
    n.children = n.children and c or nil
  end
  if type(out.partsTree) == 'table' then tree(out.partsTree) end
  if out.mainPartName then out.mainPartName = new[out.mainPartName] or out.mainPartName end
  return out
end

local readJson = jsonReadFile
jsonReadFile = function(name)
  local file, how, model = real(name)
  local data = readJson(file)
  return how and data and changed(data, how, model) or data
end
local findFiles = FS.findFiles
FS.findFiles = function(self, dir, ...)
  local folder = real(dir)
  local out = findFiles(self, folder, ...)
  if folder ~= dir then for i, n in ipairs(out) do out[i] = dir .. n:sub(#folder + 1) end end
  return out
end
FS.getUserPath = function() return 'C:/user/' end
FS.getFileRealPath = function(_, name) return (select(2, real(name)) and 'C:/user/mods/unpacked/' or 'C:/game/') .. name end

local function things(tree, model)
  local out, n, any = {}, 0, {}
  for id, u in pairs(units.list(tree, model)) do
    out[u.path] = u.wheel and id:sub(1, -2) or id
    for _, x in ipairs(u.all or {}) do any[x.path] = id end                      -- (a car has a slot for each engine's exhaust: any of them will do)
  end
  local l = pieces.list(tree, model)
  for _, p in ipairs(l) do for _, path in ipairs(p.paths) do out[path] = p.id end if p.kind == 'other' then n = n + 1 end end
  return out, n, any
end

local out, sum = { '| car | things | ' .. table.concat({ 'other name: found', 'else', 'false', 'other', 'words: found', 'else', 'false', 'other', 'bare: found', 'else', 'false', 'other', 'ms' }, ' | ') .. ' |' }, {}
local missed, said_ = {}, {}
for m in models:gmatch('%S+') do
  local best, bp
  for _, c in ipairs(configs(m)) do local p = population(m, c) if not bp or p > bp then best, bp = c, p end end
  local t = tree(m, best).partsTree
  local truth, _, places = things(t, m)
  local info = jio.getAvailableParts(jio.startLoading({ '/vehicles/' .. m .. '/', '/vehicles/common/' }))
  local says = {}
  for _, d in pairs(info) do for id, s in pairs(d.slotInfoUi or {}) do says[id] = known.plain(s.description) or '' end end
  local all = 0
  for _ in pairs(truth) do all = all + 1 end
  local row, new, ms, again = { m .. ' ' .. best, all }, namesOf(m), 0, 0
  sum.all = (sum.all or 0) + all
  for _, how in ipairs({ 'car', 'words', 'bare' }) do
    local model = FAKE[how] .. '_' .. m
    local mt = tree(model, best).partsTree
    local at = os.clock()
    local got, others, any = things(mt, model)
    ms = math.max(ms, (os.clock() - at) * 1000)
    local copy = deepcopy(mt)
    at = os.clock()
    things(copy, model)
    again = math.max(again, (os.clock() - at) * 1000)
    local want, right, else_, false_ = {}, 0, 0, 0
    for path, id in pairs(truth) do
      local p = how == 'car' and path or path:gsub('[^/]+', function(s) return new[s] or s end)
      want[p] = id
      local is = got[p] or any[p]
      if is == id then right = right + 1
      else
        if is and not is:find('^other_') then else_ = else_ + 1 end
        if not is then sum[how .. ' none'] = (sum[how .. ' none'] or 0) + 1 end
        local s = how .. ' ' .. id .. ' -> ' .. tostring(is and is:gsub('^other_.*', 'other') or 'nothing')
        missed[s] = missed[s] or {}
        local last = path:match('([^/]+)/$')
        table.insert(missed[s], last .. ' "' .. (says[last] or '') .. '"')
      end
    end
    for path, id in pairs(places) do want[how == 'car' and path or path:gsub('[^/]+', function(s) return new[s] or s end)] = id end
    for path, id in pairs(got) do
      if not want[path] and not id:find('^other_') then
        false_ = false_ + 1
        local s = how .. ' FALSE ' .. id
        missed[s] = missed[s] or {}
        local last = path:match('([^/]+)/$')
        for a, b in pairs(new) do if b == last then last = a break end end
        table.insert(missed[s], last .. ' "' .. (says[last] or '') .. '"')
      end
    end
    for _, x in ipairs({ right, else_, false_, others }) do row[#row + 1] = x end
    sum[how] = (sum[how] or 0) + right
    sum[how .. ' false'] = (sum[how .. ' false'] or 0) + false_
    sum[how .. ' else'] = (sum[how .. ' else'] or 0) + else_
  end
  row[#row + 1] = string.format('%.0f, again %.1f', ms, again)
  out[#out + 1] = '| ' .. table.concat(row, ' | ') .. ' |'
end
for _, how in ipairs({ 'car', 'words', 'bare' }) do
  out[#out + 1] = string.format('%s: %d of %d found (%.1f %%), %d taken for something else, %d out of reach, the rest under "other"; %d more found than by the names', how, sum[how], sum.all, sum[how] / sum.all * 100, sum[how .. ' else'],
    sum[how .. ' none'] or 0, sum[how .. ' false'])
end
if wrong then
  local l = {}
  for s, x in pairs(missed) do l[#l + 1] = { s, x } end
  table.sort(l, function(a, b) if #a[2] ~= #b[2] then return #a[2] > #b[2] end return a[1] < b[1] end)
  for _, e in ipairs(l) do out[#out + 1] = #e[2] .. '  ' .. e[1] .. ': ' .. table.concat(e[2], ' ', 1, math.min(5, #e[2])) end
end
if #said > 0 then out[#out + 1] = #said .. ' said by the loader: ' .. table.concat(said, '\n', 1, math.min(8, #said)) end
return table.concat(out, '\n')
