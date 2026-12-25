-- The small parts of a car in your hands (an ECU, a turbo, the interior): which of pieces.lua's sorts the unbolter finds where it's aimed, off the car as things of their own,
-- and on again the way big ones go (setin.lua: at its place, E, the nuts). pieces.lua says what there is, where hands get at it, what fits; workshop.lua has the gun and the thing in the hands.
--   * One list for the wheel: the thing aimed at, what hangs on it, what sits behind it (M.order).
--   * Some have a shape (a spoiler, struts, a dashboard), some come in a cardboard box (an ECU, gears): those go onto the big thing they belong to, and that is what lights up.
--   * What a car can't go without (pieces.keeps) changes places: the new one is set in over the old, and with its last nut the old one lies beside you. It comes off by itself too, and the car is
--     as good as it is without: no springs, no brakes, and an engine without its ECU or its intake doesn't start (M.DEAD; bfishShop.dead).
--   * A big part that lies on the ground is a bench (M.bench): what's in it is all within reach there, and a long block, a flywheel, tyres are had there only. It goes by the item's id wherever a car
--     goes by its vehicle's: M.of(id).bench is then that part's item, and there's no car to make anew, its record gets another branch and it lies there with its new look. Tyres go on both wheels of an
--     axle at once: the other one has to lie there too.
-- The rules at the top are pure (tests/test_smalls.lua).
local units = require('beamngFishing/trip/units')
local pieces = require('beamngFishing/trip/pieces')
local parts = require('beamngFishing/trip/parts')
local items = require('beamngFishing/items')
local trunk = require('beamngFishing/trunk')

local M = {}

M.CLOSE_M = 0.35            -- m from where the eyes rest: a small thing on the body is meant by that
M.ROUND_M = 0.9             -- m: ... and one so near is found with the wheel
M.BENCH_M = 2.0            -- m from your eyes to a big part on the ground: you can work on it
M.PAIR_M = 9                -- m from a wheel to the other one of its axle: they get their tyres together
M.DEAD = { 'ecu', 'intake', 'manifold', 'block' }      -- without one of these an engine doesn't start

------------------------------------------------------------------------------------------
-- the rules

-- The wheel's list, ids. seen: the big thing the eyes met, or nil (the body); behind: big things behind it, the nearest first; hangs(id): the pieces on a big thing; free(p): can hands get at it now?
-- close, round: pieces of the body right there, and round about. What sits behind brings only what can be had now; of the thing itself you see all, and why not.
function M.order(seen, behind, hangs, free, close, round)
  local out, had = {}, {}
  local function add(id) if id and not had[id] then had[id] = true out[#out + 1] = id end end
  add(seen)
  if seen then for _, p in ipairs(hangs(seen)) do add(p.id) end end
  for _, p in ipairs(close or {}) do add(p.id) end
  for _, id in ipairs(behind or {}) do
    if not had[id] then
      add(id)
      for _, p in ipairs(hangs(id)) do if free(p) then add(p.id) end end
    end
  end
  for _, p in ipairs(round or {}) do add(p.id) end
  return out
end

-- Those of the body's pieces near a point, the nearest first: two lists, close and round. at(p): its places, { { x, y, z } ... } (the car's frame), met: the one whose own metal the eyes met.
function M.near(list, q, at, met)
  local close, round, far = {}, {}, {}
  for _, p in ipairs(list) do
    if p == met then far[p] = 0
    else for _, c in ipairs(at(p) or {}) do far[p] = math.min(far[p] or math.huge, math.sqrt((c[1] - q[1]) ^ 2 + (c[2] - q[2]) ^ 2 + (c[3] - q[3]) ^ 2)) end end
    if far[p] and far[p] <= M.CLOSE_M then close[#close + 1] = p elseif far[p] and far[p] <= M.ROUND_M then round[#round + 1] = p end
  end
  for _, l in ipairs({ close, round }) do table.sort(l, function(a, b) if far[a] ~= far[b] then return far[a] < far[b] end return a.id < b.id end) end
  return close, round
end

-- The innermost of the pieces a slot's path is in, or nil.
function M.met(list, path)
  local best
  for _, p in ipairs(list) do
    for _, own in ipairs(p.paths) do if path and path:sub(1, #own) == own and (not best or #own > #best.path) then best = { p = p, path = own } end end
  end
  return best and best.p
end

-- What it changed, for the line that says it's on: '142 -> 224 hp, +17 kg'. was, now: the engine's power; does: pieces.does' line.
function M.changed(does, was, now)
  if was and now and was ~= now then
    local rest = does and does:gsub('^[+-]%d+ hp', '')
    return string.format('%d -> %d hp', was, now) .. (rest or '')
  end
  return does
end

-- What an engine lacks to start, of a car's pieces and big things: its name, or nil. (Only what it has a place for and nothing in it.)
function M.lacking(list, big)
  if not (big.engine and big.engine.part ~= '') then return nil end
  for _, id in ipairs(M.DEAD) do
    local p = pieces.get(list, id)
    if p and p.part == '' and p.on == 'engine' then return p.name end
  end
end

-- Nuts for one, by the time it takes to come off.
function M.nuts(id) return math.max(2, math.floor((pieces.kind(id) or { bolts = 2 }).bolts + 0.5)) end

-- The other wheel of an axle among the things that lie there: { { id, rec, d (m away) } ... } -> its id, or nil.
function M.twin(rec, list)
  local axle, side = tostring(rec.unit):match('^wheel_([FR])([LR])$')
  local best
  for _, e in ipairs(list) do
    local a, s = tostring(e.rec.unit):match('^wheel_([FR])([LR])$')
    if a == axle and s and s ~= side and e.rec.model == rec.model and e.rec.part == rec.part and e.d <= M.PAIR_M and (not best or e.d < best.d) then best = e end
  end
  return best and best.id
end

function M.boxed(rec) return rec.look ~= nil and rec.look[1] ~= nil and rec.look[1].mesh == parts.CARTON end

------------------------------------------------------------------------------------------
-- a car

local ctx, shop
local cars = {}             -- vehicle id -> { list, tree, model, gone, at = { [piece id] = its places } }: asked for a frame, kept till the car changes (M.forget)

local out = {}              -- vehicle id -> { [slot path] = true }: taken out of it while it stands here

local function data(vid) local v = core_vehicle_manager.getVehicleData(vid) return v and v.vdata and v.config and v.config.partsTree and v or nil end

-- A big part on the ground, by its item: what's in it. (Some 80 ms the first time for one: a car of its model is thought round it.)
local function benchOf(id, it)
  local r = it.data
  local key = r.unit .. '|' .. tostring(r.part) .. '|' .. tostring(r.tree)
  if cars[id] and cars[id].key == key then return cars[id] end
  local inside = r.tree and pieces.inside(r)
  local list = {}
  for _, p in ipairs(inside and inside.list or {}) do list[#list + 1] = p end
  -- (first the thing itself: nothing to unbolt, it lies there)
  cars[id] = { bench = id, key = key, rec = r, inside = inside, tree = inside and inside.tree, model = r.model, at = {}, list = list, self = { id = r.unit, name = r.name, part = '', lies = true, paths = {} } }
  return cars[id]
end
local function onBench(id) local it = items.get(id) return it and it.kind == 'part' and it.data and it.data.unit and it or nil end

function M.of(vid)
  local lies = onBench(vid)
  if lies then return benchOf(vid, lies) end
  if cars[vid] then return cars[vid] end
  local v, o = data(vid), be:getObjectByID(vid)
  if not (v and o) then return nil end
  local tree, gone = shop.cars.truly(vid, v.config)
  local model = v.config.model or o:getJBeamFilename()
  -- (what somebody has taken out of it: by its record, and what was done just now)
  local bare = {}
  for path, part in pairs((shop.cars.of(vid) or {}).parts or {}) do if part == '' then bare[path] = '' end end
  for path in pairs(out[vid] or {}) do bare[path] = '' end
  local list = {}
  -- (what is only had on the bench isn't had on a car: a tyre, a long block, a flywheel)
  for _, p in ipairs(pieces.list(tree, model, gone, bare)) do if p.at ~= 'bench' then list[#list + 1] = p end end
  cars[vid] = { list = list, tree = tree, model = model, gone = gone, at = {} }
  return cars[vid]
end
function M.forget(vid) if vid then cars[vid] = nil else cars, out = {}, {} end end
function M.get(vid, id)
  local c = M.of(vid)
  return c and (c.self and c.self.id == id and c.self or pieces.get(c.list, id)) or nil
end

-- The big part on the ground your eyes rest on: its item, m away; nil: none. far: m to what's in the way (a car).
function M.bench(camPos, camFwd, far)
  local best, bestT
  local o, d = { camPos.x, camPos.y, camPos.z }, { camFwd.x, camFwd.y, camFwd.z }
  local function u(v) local n = v:normalized() return { n.x, n.y, n.z } end
  for id, it in pairs(items.all()) do
    if it.kind == 'part' and it.data and it.data.unit and not it.seat and id ~= items.carried() then
      local f = items.frame(id)
      if f and f.x and (f.centre - camPos):length() < M.BENCH_M + 2 then
        local t = shop.meets(o, d, { f.centre.x, f.centre.y, f.centre.z }, u(f.x), u(f.y), u(f.z), { f.x:length() / 2, f.y:length() / 2, f.z:length() / 2 }, 0.03)
        if t and t < M.BENCH_M and t < (far or math.huge) + 0.05 and (not bestT or t < bestT) then best, bestT = id, t end
      end
    end
  end
  return best, bestT
end

-- What lies there, for M.twin.
local function lying(id)
  local out, me = {}, items.frame(id)
  for i, it in pairs(items.all()) do
    local f = i ~= id and onBench(i) and not it.seat and i ~= items.carried() and items.frame(i)
    if f and me then out[#out + 1] = { id = i, rec = it.data, d = (f.centre - me.centre):length() } end
  end
  return out
end
local AXLE = { F = 'front', R = 'rear' }

-- Where hands get at things now: { lifted, bonnet, cabin }.
function M.how(vid)
  local fl = ctx.area and ctx.area('fluids')
  local lids = fl and fl.lids
  local doors, open = 0, false
  for _, l in ipairs(lids and lids.list and lids.list(vid) or {}) do if l.kind == 'door' then doors, open = doors + 1, open or l.state ~= 'shut' end end
  return { lifted = shop.jack.lifted(vid), bonnet = shop.shut(vid, 'engine') == nil, cabin = open or doors == 0 }
end

-- Why one can't be had or put on now, or nil.
function M.stuck(vid, id)
  if trunk.friends(vid) then return trunk.THEIRS end
  if (shop.cars.of(vid) or {}).owner == 'lent' then return "Loaner: parts can't be taken off" end
  if (shop.cars.of(vid) or {}).owner == 'sale' then return 'For sale: buy first' end
  local c = M.of(vid)
  if c and c.bench then
    if pieces.kind(id).id == 'tyre' and not M.twin(c.rec, lying(vid)) then return 'Needs: the other ' .. AXLE[tostring(c.rec.unit):match('^wheel_([FR])') or 'F'] .. ' wheel, lying here' end
    return nil
  end
  return c and pieces.stuck(c.list, shop.listOf(vid), id, M.how(vid)) or not c and 'Not there any more' or nil
end

-- Where a piece's places are (the car's frame): by its own nodes, else by those its meshes hang on (a steering wheel is a `prop`, on one node); {}: nowhere to be seen.
function M.spots(vid, p)
  local c, v = M.of(vid), data(vid)
  if c and c.bench then return { c.rec.at } end
  if not (c and v) then return {} end
  if not c.at[p.id] then
    local out = {}
    for i, path in ipairs(p.paths) do
      local m = parts.measure(v.vdata, { id = p.id, path = path, part = p.part, slot = p.slots[i] }, {})
      if m then out[#out + 1] = m.at
      else
        local n, x, y, z = 0, 0, 0, 0
        for _, f in pairs(v.vdata.flexbodies or {}) do
          if f.partPath and f.partPath:sub(1, #path) == path then
            for _, k in ipairs(f._group_nodes or {}) do local q = v.vdata.nodes[k] if q and q.pos then n, x, y, z = n + 1, x + q.pos.x, y + q.pos.y, z + q.pos.z end end
          end
        end
        if n == 0 then
          for _, f in pairs(v.vdata.props or {}) do
            local q = f.partPath and f.partPath:sub(1, #path) == path and v.vdata.nodes[f.idRef]
            if q and q.pos then n, x, y, z = n + 1, x + q.pos.x, y + q.pos.y, z + q.pos.z end
          end
        end
        if n > 0 then out[#out + 1] = { x / n, y / n, z / n } end
      end
    end
    c.at[p.id] = out
  end
  return c.at[p.id]
end

-- The wheel's list where the gun is aimed. seen: the big thing's id or nil, path: the slot's path the eyes met, q: the point (the car's frame), behind: ids.
function M.through(vid, seen, path, q, behind)
  local c = M.of(vid)
  if c and c.bench then
    local all = { c.self.id }
    for _, p in ipairs(c.list) do if p.part ~= '' then all[#all + 1] = p.id end end
    return all
  end
  if not c then return M.order(seen, behind, function() return {} end, function() end) end
  local big, how = shop.listOf(vid), M.how(vid)
  local function hangs(id) return pieces.of(c.list, id) end
  local function free(p) return p.part ~= '' and not pieces.stuck(c.list, big, p.id, how) end
  local body, close, round = {}, nil, nil
  for _, p in ipairs(c.list) do if not p.on and p.part ~= '' then body[#body + 1] = p end end
  local met = M.met(body, path)
  local inside = seen and seen:find('^seat') ~= nil or met ~= nil and met.at == 'cabin'
  if inside then
    -- (in there everything is within an arm's reach)
    close, round = met and { met } or {}, {}
    for _, p in ipairs(body) do if p.at == 'cabin' and p ~= met then close[#close + 1] = p end end
  elseif not seen and q then
    local out = {}
    for _, p in ipairs(body) do if p.at ~= 'cabin' then out[#out + 1] = p end end
    close, round = M.near(out, q, function(p) return M.spots(vid, p) end, met)
  end
  -- (a place with nothing in it is nothing to unbolt)
  return M.order(seen, behind, function(id) local l = {} for _, p in ipairs(hangs(id)) do if p.part ~= '' then l[#l + 1] = p end end return l end, free, close, round)
end

-- How it is: the record's word on it, or on the big thing it hangs on.
local function condOf(vid, p)
  local c = M.of(vid)
  if c and c.bench then local e = (c.rec.inside or {})[p.id] return e and e.cond or c.rec.cond or shop.COND, e end
  local rec = shop.cars.of(vid)
  local of = rec and rec.units or {}
  local e = of[p.id] or p.on and of[p.on] or nil
  return e and e.cond or shop.COND, of[p.id]
end

-- The game's name for what's in there ('Stage 2 Turbocharger'), if it says more than its sort does.
function M.told(d, part, name, set)
  local info = (d.activePartsData or {})[part]
  local s = info and pieces.nameOf(info.information, part, set)
  if not s or s:lower() == tostring(name):lower() then return nil end
  return #s > 34 and s:sub(1, 31):gsub('%s+%S*$', '') .. ' ...' or s
end

-- What it is, by its own name (nil: nothing to add), and how worn, 0..1.
function M.word(vid, p)
  local c = M.of(vid)
  if not c then return nil end                         -- (it lies there anew, or it's gone, since the eyes met it)
  local v = not c.bench and data(vid)
  return v and M.told(v.vdata, p.part, p.name, #p.paths > 1) or nil, (condOf(vid, p))
end

-- One of them as a thing: its record, from the car it's on.
function M.partOf(vid, p)
  local c, v, o = M.of(vid), data(vid), be:getObjectByID(vid)
  if c.bench then
    local cond, known = condOf(vid, p)
    return parts.loose(p.id, c.model, cond, { piece = true, parts = { [c.inside.path] = c.rec.tree }, km = known and known.km or c.rec.km, from = known and known.from or c.rec.from, paints = c.rec.paints })
  end
  local without = {}
  for _, u in pairs(shop.listOf(vid)) do if u.path:sub(1, #p.path) == p.path then without[u.path] = true end end
  local cond, known = condOf(vid, p)
  local rec = parts.piece(v.vdata, p, pieces.kind(p.id), c.model, { cond = cond, km = known and known.km or (shop.cars.of(vid) or {}).km, from = known and known.from or shop.nameOf(o),
    paints = v.config.paints and deepcopy(v.config.paints) or nil, without = without })
  rec.what = M.told(v.vdata, p.part, p.name, #p.paths > 1)
  return rec
end

-- Big things that come off for it, as things of their own: their records.
local function lost(vid, list)
  local out = {}
  for _, u in ipairs(list or {}) do
    local without = {}
    for _, o in ipairs(units.drops(shop.listOf(vid), u.id)) do without[o.path] = true end
    local own = shop.listOf(vid)[u.id]
    local r = own and own.part ~= '' and shop.partOf(vid, own, without)
    if r then out[#out + 1] = r end
    for _, o in ipairs(units.drops(shop.listOf(vid), u.id)) do local x = shop.partOf(vid, o) if x then out[#out + 1] = x end end
  end
  return out
end

local function gather(vid, off)
  local rec = shop.cars.of(vid)
  for _, x in ipairs(off) do if rec and rec.units then rec.units[x.piece or x.unit] = nil end end
end

-- A big part on the ground with another branch in it: its record is what it is now, and it lies where it lay. False: that doesn't go together.
local HOW = { 'part', 'tree', 'kg', 'half', 'at', 'look', 'what', 'hp', 'value', 'worth', 'cells', 'litres', 'big' }
local function rebranch(id, branch, piece, e, empty)
  local c = M.of(id)
  local r = c.rec
  local new = parts.loose(r.unit, r.model, r.cond, { parts = { [c.inside.path] = branch }, km = r.km, paints = r.paints, from = r.from })
  if not new then return false end
  for _, k in ipairs(HOW) do r[k] = new[k] end
  r.tree = branch
  r.mark = nil                                          -- (not the very same thing any more that hung on that car)
  r.inside = r.inside or {}
  r.inside[piece] = e
  -- (one without what it can't run without has no power to speak of: with no long block in it its numbers said 13 hp more)
  r.missing = r.missing or {}
  r.missing[piece] = empty or nil
  for _, x in ipairs(M.DEAD) do if r.missing[x] then r.hp = nil end end
  if not next(r.missing) then r.missing = nil end
  cars[id] = nil
  shop.relay(id, r)
  return true
end

-- One out of a big part on the ground, or into it (part '': out): done as M.takeOff's and M.fit's.
local function atBench(id, p, part, own, e, done)
  local c = M.of(id)
  local why = M.stuck(id, p.id)
  if why then done(nil, why) return false end
  if not shop.claim(id) then done(nil, 'Please wait') return false end
  local was, name, hp = p.part ~= '' and M.partOf(id, p) or nil, c.rec.name, c.rec.hp
  local puts, lost_ = pieces.put(c.model, c.tree, p, part, own)
  local branch = puts and pieces.branch(c.inside, puts)
  local two = pieces.kind(p.id).id == 'tyre' and M.twin(c.rec, lying(id))
  local rec = c.rec
  local empty = part == '' or nil
  local ok = branch and rebranch(id, branch, p.id, e, empty)
  if ok and two then rebranch(two, deepcopy(branch), p.id, e, empty) end
  shop.release(id)
  if not ok then done(nil, puts and "Doesn't fit together" or lost_ or "Doesn't fit together") return false end
  if was then
    local item, r = shop.lay(was)
    done(r, item, {}, hp and rec.hp and hp ~= rec.hp and string.format('%d -> %d hp', hp, rec.hp) or nil)
  else done(rec, nil, {}, hp and rec.hp and hp ~= rec.hp and string.format('%d -> %d hp', hp, rec.hp) or nil) end
  if ctx.saveProfile then ctx.saveProfile() end
  return true
end

-- Off the car: done(its record, its item, what came with it) or done(nil, why).
function M.takeOff(vid, id, done)
  local c, p = M.of(vid), M.get(vid, id)
  local why = not (c and p and p.part ~= '') and 'Already off' or M.stuck(vid, id)
  if why then done(nil, why) return false end
  if c.bench then return atBench(vid, p, '', nil, nil, done) end
  if not shop.claim(vid) then done(nil, 'Please wait') return false end
  local rec = M.partOf(vid, p)
  local puts, gone = pieces.put(c.model, c.tree, p, '')
  local more = lost(vid, gone)
  shop.cars.rebuild(vid, { parts = puts, lift = shop.jack.height(vid) }, function(ok, a)
    if ok then
      out[vid] = out[vid] or {}
      for path in pairs(puts) do out[vid][path] = true end
    end
    shop.release(vid)
    if not ok then done(nil, a) return end
    gather(vid, { rec, unpack(more) })
    local at = shop.besides(vid, { rec, unpack(more) })
    local item, r = shop.lay(rec, at[1] and at[1][1], at[1] and at[1][2])
    if ctx.saveProfile then ctx.saveProfile() end
    ctx.emit('unitOff', vid, id, r)
    for i, x in ipairs(more) do
      local q = at[i + 1]
      local _, y = shop.lay(x, q and q[1], q and q[2], true)
      ctx.emit('unitOff', vid, x.unit, y)
    end
    shop.written(vid)
    done(r, item, more)
  end)
  return true
end

-- Gone off a car because somebody else took it (workshop.vanish): nothing of it is yours.
function M.vanish(vid, id, done)
  local c, p = M.of(vid), M.get(vid, id)
  if not (c and p and p.part ~= '') then done() return true end
  if not shop.claim(vid) then return false end
  local puts = pieces.put(c.model, c.tree, p, '')
  shop.cars.rebuild(vid, { parts = puts, lift = shop.jack.height(vid) }, function(ok)
    if ok then
      out[vid] = out[vid] or {}
      for path in pairs(puts) do out[vid][path] = true end
    end
    shop.release(vid)
    done()
  end)
  return true
end

-- Where a loose one goes on a car: pieces.place's, and where that is to be seen (where: { x, y, z }, the car's frame; big: the big thing it belongs to), or nil and why.
function M.place(vid, rec, id)
  local c = M.of(vid)
  if not c then return nil end
  local at, why = pieces.place(c.list, rec, id)
  local k = pieces.kind(rec.piece)
  if at and c.bench then
    at.piece, at.bench = true, true
    at.where = { c.rec.at[1], c.rec.at[2], c.rec.at[3] + (M.boxed(rec) and 0.8 * c.rec.half[3] or 0) }
    if not M.boxed(rec) and rec.model == c.model and at.id == rec.piece and rec.at then at.where = rec.at end
    return at
  end
  if c.bench then return nil, why end
  if not at then
    -- (it's had on the bench only: the place is there, the car isn't it)
    if k and k.at == 'bench' then why = k.id == 'tyre' and 'Needs: a loose wheel on the ground' or k.id == 'block' and 'Needs: the engine out, on the ground' or 'Needs: the transmission out, on the ground' end
    return nil, why
  end
  local p = pieces.get(c.list, at.id)
  at.piece, at.big = true, p.on
  local spots = M.spots(vid, p)
  if not M.boxed(rec) and rec.model == c.model and at.id == rec.piece and rec.at then at.where = rec.at
  elseif spots[1] then at.where = spots[1] end
  if M.boxed(rec) or not at.where then
    local b = p.on and shop.boxOf(vid, p.on)
    if b then at.where = { b.at[1], b.at[2], b.at[3] + 0.6 * b.half[3] } end
  end
  -- (nothing of it there to go by, its place is empty: in the cabin by the dashboard, else on the car's middle)
  if not at.where and k.at == 'cabin' then local d = pieces.get(c.list, 'dash') at.where = d and M.spots(vid, d)[1] end
  at.where = at.where or rec.at
  return at
end

-- On the car, its last nut done: done(true, answer, what it changed) or done(false, why). gone(): the thing itself may go.
function M.fit(vid, rec, at, gone, done)
  local c, p, v = M.of(vid), M.get(vid, at.id), data(vid)
  local why = not p and "Doesn't fit this car" or M.stuck(vid, at.id)
  if why then done(false, why) return false end
  local to = at.parts[at.path]
  if c.bench then
    return atBench(vid, p, to.chosenPartName, to.children and to or nil, { cond = rec.cond, km = rec.km, from = rec.from }, function(r, x, _, does)
      gone()
      if r then done(true, {}, does, x and { r } or {}) else done(false, x) end
    end)
  end
  local puts, off = pieces.put(c.model, c.tree, p, to.chosenPartName, to.children and to or nil)
  if not puts then done(false, off) return false end
  if not shop.claim(vid) then done(false, 'Please wait') return false end
  local more = lost(vid, off)
  if p.part ~= '' then table.insert(more, 1, M.partOf(vid, p)) end
  local was, power = pieces.numbers(v.vdata, p.path), nil
  -- (with a wheel off, maybe only out of sight, the car is no measure of itself: 38 kg went with a pair of struts, two wheels' weight. Then as the book reckons it)
  local rec_ = shop.cars.of(vid)
  local told = next(c.gone or {}) and rec_ and pieces.what(c.model, rec_.config, rec_.parts, p.id, to.chosenPartName) or nil
  -- (what stays on it, an exhaust on a new manifold, keeps its dents; its own metal starts new)
  local add, keep = {}, {}
  for _, u in pairs(shop.listOf(vid)) do if u.part ~= '' and u.path:sub(1, #p.path) == p.path then keep[#keep + 1] = u.path end end
  for _, path in ipairs(p.paths) do add[#add + 1] = { path = path, nodes = {}, beams = {}, torn = {}, cond = {}, new = true, keep = keep } end
  shop.cars.rebuild(vid, { parts = puts, add = add, lift = shop.jack.height(vid) }, function(ok, a)
    shop.release(vid)
    gone()
    if not ok then done(false, a) return end
    gather(vid, more)
    local car = shop.cars.of(vid) or shop.cars.adopt(vid)
    car.units = car.units or {}
    car.units[at.id] = { cond = rec.cond, km = rec.km, from = rec.from }
    local by = shop.besides(vid, more)
    for i, x in ipairs(more) do
      local q = by[i]
      local _, y = shop.lay(x, q and q[1], q and q[2], i > 1)
      ctx.emit('unitOff', vid, x.piece or x.unit, y)
    end
    ctx.emit('unitOn', vid, at.id, rec)
    shop.written(vid)
    local fresh = data(vid)
    local ok2, now = pcall(pieces.numbers, fresh and fresh.vdata or {}, p.path)
    -- (put back where there was none: only what the engine gives now is worth a word)
    if told then power = at.out and told.line or nil elseif ok2 then power = M.changed(at.out and pieces.does(at.id, was, now) or nil, was.hp, now.hp) end
    -- (all-wheel drive, and nothing at the back to take it)
    if ok2 and now.idle and not was.idle then power = pieces.needs({}, {}, now.idle):gsub('^N', 'n') end
    done(true, a, power, more)
  end, gone)
  return true
end

-- An engine that lacks one of its own doesn't start: the car is told each time it's made.
function M.tell(vid)
  local c = M.of(vid)
  if c and M.lacking(c.list, shop.listOf(vid)) then shop.cars.tell(vid, 'bfishShop.dead()') end
end

-- What a driver is told who sits down in it, or nil.
function M.lacks(vid)
  local c = M.of(vid)
  local s = c and M.lacking(c.list, shop.listOf(vid))
  return s and 'No ' .. (s == 'ECU' and s or s:lower()) .. ": the engine won't start" or nil
end

function M.setup(x, w)
  ctx, shop = x, w
  x.on('carOn', function(vid) M.forget(vid) M.tell(vid) end)
  x.on('carRebuilt', function(vid) M.forget(vid) M.tell(vid) end)
  x.on('carOff', function(vid) M.forget(vid) out[vid] = nil end)
end

return M
