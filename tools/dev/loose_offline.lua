-- Every part a catalogue could sell for a car, made as a thing by the game's own part loader (parts.loose), without a window: is it that very part, what does it weigh, how big is it, does it show?
--   python tools/dev/jbeam_offline.py --lua tools/dev/loose_offline.lua pessima LX_M [place]
local model, config, only = ...
local info = jsonReadFile('/vehicles/' .. model .. '/info.json') or {}
core_vehicles = { getModel = function() return { model = { Brand = info.Brand, Name = model, default_pc = config }, configs = { [config] = {} } } end }
core_vehicle_partmgmt = { getTranslation = function(n) return n end }
local cars, parts, cat = require('beamngFishing/trip/cars'), require('beamngFishing/trip/parts'), require('beamngFishing/trip/catalogue')
cars.configOf = function(r)
  local c = tree(r.model, r.config or config)
  cars.change(c.partsTree, deepcopy(r.parts or {}))
  return c, r.config or config
end
local stock = tree(model, config).partsTree
local goods = cat.list({ tree = stock, stock = stock, model = model, book = cat.book(model) })
local car = { model = model, config = config, parts = {} }
local n, bad, boxed, wheels, t = 0, 0, 0, 0, os.clock()
local seen = {}
for _, g in ipairs(goods) do
  seen[g.place] = (seen[g.place] or 0) + 1
  if (not only or g.place == only) and (only or seen[g.place] <= 2) then
    local r = cat.recipe(g, car, 1)
    local rec = parts.loose(r.unit or r.piece, r.model, r.cond, { config = r.config, parts = r.parts, piece = r.piece ~= nil })
    n = n + 1
    local ok = rec and rec.part == g.part and rec.kg > 0 and #rec.look > 0 and rec.half[1] < 2.2 and (rec.unit or '') == (g.unit or '') and (rec.piece or '') == (g.piece or '')
    if rec and rec.look[1] and rec.look[1].mesh == parts.CARTON then boxed = boxed + 1 end
    if not ok then bad = bad + 1 end
    if not ok or only then
      print(string.format('%-4s %-34s %-40s kg %6.1f (the book %6.1f)  worth game $%6.0f (the book %6.0f)  meshes %d  box %s', ok and '' or 'BAD', g.id, rec and rec.part or 'NOTHING', rec and rec.kg or 0, g.kg or 0,
        rec and rec.value or 0, g.value, rec and #rec.look or 0, rec and string.format('%.2f %.2f %.2f', rec.half[1], rec.half[2], rec.half[3]) or ''))
    elseif math.abs(rec.value - g.value) > 0.02 * g.value or math.abs(rec.kg - (g.kg or 0)) > 0.25 * rec.kg then
      print(string.format('note %-34s kg %6.1f, the book %6.1f;  $%6.0f, the book %6.0f', g.id, rec.kg, g.kg or 0, rec.value, g.value))
    end
  end
end
print(string.format('%s %s: %d made, %d bad, %d in a box, %.0f ms each', model, config, n, bad, boxed, (os.clock() - t) * 1000 / n))
for i, l in ipairs(said or {}) do if i <= 8 then print(l) end end
