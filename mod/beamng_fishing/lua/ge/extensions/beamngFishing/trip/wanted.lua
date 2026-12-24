-- The parts you're looking for: marked in a catalogue (book.lua), six at most, kept with the road. The world brings them a little more often (wrecks.lua, finds.lua), the detector
-- hears them (sense.lua), a stand has one now and then (catalogue.lua). One that's in your hands, bought or fitted is off the list by itself, with one line.
-- An entry, plain data: { model, place (units.lua's id or pieces.lua's; 'wheel': any corner), piece = true (one of pieces.lua's), part (the game's name for it), name, carName,
-- km (the road's when it was marked), config, put = { [slot path] = tree } (a car of that model and config with these parts in it has it) }.
-- Pure but for inCar, which asks cars.lua for a car's tree (tests/test_wanted.lua).
local units = require('beamngFishing/trip/units')
local M = {}

M.MAX = 6

local state, tell, kmNow = nil, nil, nil
local version = 0           -- of the list: what was found out about cars is looked up anew after a change

-- st: fn() -> the table the list is kept in (nil: no road is on); changed: fn(list); km: fn() -> km of the road.
function M.setup(st, changed, km) state, tell, kmNow = st, changed, km end

function M.list()
  local s = state and state()
  if not s then return {} end
  s.wanted = type(s.wanted) == 'table' and s.wanted or {}
  return s.wanted
end

local function changed()
  version = version + 1
  if tell then tell(M.list()) end
end
function M.forget() version = version + 1 end

-- A wheel is the same in front and at the back.
local function plain(part, wheel) return wheel and units.turn({ chosenPartName = part or '' }, 'R', 'F').chosenPartName or part end
local function same(w, part) return part ~= nil and part ~= '' and plain(w.part, w.place == 'wheel') == plain(part, w.place == 'wheel') end

-- What a good of the catalogue's is as an entry. car: { model, name, config }.
function M.from(g, car)
  local put = {}
  for _, b in ipairs(g.build or {}) do put[b.path] = b.tree end
  return { model = car.model, place = g.place, piece = g.piece and true or nil, part = g.part, name = g.name, carName = car.name, config = car.config, put = put, km = kmNow and kmNow() or 0 }
end

function M.has(part, place)
  for i, w in ipairs(M.list()) do if w.place == place and same(w, part) then return i, w end end
end

-- Onto the list. True, or false and why.
function M.add(w)
  local l = M.list()
  if not (state and state()) then return false, 'Not here' end
  if M.has(w.part, w.place) then return false, 'You are looking for it already' end
  if #l >= M.MAX then return false, 'Six at once are enough: cross one out first' end
  l[#l + 1] = w
  changed()
  return true
end

function M.drop(part, place)
  local i, w = M.has(part, place)
  if not i then return false end
  table.remove(M.list(), i)
  changed()
  return true, w
end

function M.km(w) return math.max(0, (kmNow and kmNow() or 0) - (tonumber(w.km) or 0)) end

-- Is a loose part (its record) one of them, or is one in it? The entry, and true if it's only inside.
function M.match(rec)
  if type(rec) ~= 'table' or not rec.part then return nil end
  for _, w in ipairs(M.list()) do if same(w, rec.part) then return w, false end end
  local function within(node)
    for _, child in pairs(type(node) == 'table' and node.children or {}) do
      for _, w in ipairs(M.list()) do if same(w, child.chosenPartName) then return w end end
      local w = within(child)
      if w then return w end
    end
  end
  local w = within(rec.tree)
  if w then return w, true end
end

-- What of a car's tree is wanted: { { want, place (on that car: a wheel's corner), path } ... }. gone: its wheels that are off.
function M.inTree(tree, model, gone)
  local out, l = {}, M.list()
  if #l == 0 or not tree then return out end
  local function walk(node, path)
    local ids = {}
    for id in pairs(node.children or {}) do ids[#ids + 1] = id end
    table.sort(ids)
    for _, id in ipairs(ids) do
      local child = node.children[id]
      local to = child.path or (path .. id .. '/')
      for _, w in ipairs(l) do
        if same(w, child.chosenPartName) then
          if w.place == 'wheel' then
            local axle = id:match('wheel_([FR])')
            for _, side in ipairs(axle and { 'L', 'R' } or {}) do
              if not (gone and gone[axle .. side]) then out[#out + 1] = { want = w, place = 'wheel_' .. axle .. side, path = to } end
            end
          else out[#out + 1] = { want = w, place = w.place, path = to } end
        end
      end
      walk(child, to)
    end
  end
  walk(tree, '/')
  return out
end

-- The same of a car's record (cars.lua's: model, config, parts, off, gone): looked up once for the car as it is and the list as it is.
local known = {}
function M.inCar(rec)
  if type(rec) ~= 'table' or not rec.model or #M.list() == 0 then return {} end
  local s = { version, rec.model, tostring(rec.config) }
  for _, x in ipairs(rec.off or {}) do s[#s + 1] = x end
  local more = {}
  for w, is in pairs(rec.gone or {}) do if is then more[#more + 1] = w end end
  for path, tree in pairs(rec.parts or {}) do more[#more + 1] = path .. '=' .. tostring(type(tree) == 'table' and tree.chosenPartName or tree) end
  table.sort(more)
  local sign = table.concat(s, '|') .. '#' .. table.concat(more, '|')
  local id = rec.id or rec
  local k = known[id]
  if not k or k.sign ~= sign then
    local ok, c = pcall(function() return require('beamngFishing/trip/cars').configOf({ model = rec.model, config = rec.config, parts = rec.parts, off = rec.off, gone = rec.gone }) end)
    k = { sign = sign, hits = ok and c and M.inTree(c.partsTree, rec.model, rec.gone) or {} }
    known[id] = k
  end
  return k.hits
end

-- A part is yours now (its record; how: 'found', 'bought', 'fitted', 'fetched'): off the list. The line for it, or nil: it wasn't wanted.
M.HOW = { found = 'Found', bought = 'Bought', fitted = 'On the car', fetched = 'Fetched' }
function M.got(rec, how)
  local w, inside = M.match(rec)
  if not w then return nil end
  M.drop(w.part, w.place)
  return string.format('%s: %s%s. Off your list', M.HOW[how] or M.HOW.found, w.name, inside and ', inside this ' .. tostring(rec.name or 'part'):lower() or ''), w
end

return M
