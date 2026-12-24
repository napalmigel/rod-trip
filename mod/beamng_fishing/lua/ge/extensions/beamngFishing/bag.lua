-- The inventory: your backpack beside what you stand at, as S.T.A.L.K.E.R., Tarkov or DayZ have it (I, or E on a
-- cooler or a stall; the screen is TackleBox.vue). It is made of what is really there: the backpack (rods, reels, baits, camp
-- gear, ice, and pockets.lua's fish and containers), the containers and cars within reach, what lies on the ground
-- round you, and at a market the trader. Everything goes from one to another by one function, move(from, id, to), and
-- what can't go stays where it was. A place is a string: 'bag', 'box:<a container's kind>', 'car:<its key>' (or a spot in
-- them: 'car:<its key>#grid.<column>.<row>' on its page of small things, 'car:<its key>#boot', '#back', '#front' for a big one, 'box:cooler#tray.<column>.<row>'), 'ground',
-- 'held' (your hands), 'shop', or 'reel': onto the rod you use. core.lua gives what it knows in setup's cx and calls gather, view, move and hold.
local M = {}
local gear = require('beamngFishing/gear')
local labels = require('beamngFishing/trip/labels')
local camp = require('beamngFishing/camp')
local containers = require('beamngFishing/containers')
local profile = require('beamngFishing/profile')
local pockets = require('beamngFishing/pockets')
local stow = require('beamngFishing/stow')
local grids = require('beamngFishing/grids')
local places = require('beamngFishing/places')
local tray = require('beamngFishing/tray')
local freshness = require('beamngFishing/freshness')
local items = require('beamngFishing/items')
local outing = require('beamngFishing/outing')
local trunk = require('beamngFishing/trunk')
local sight = require('beamngFishing/sight')
local locate = require('beamngFishing/locate')
local trade = require('beamngFishing/trade')

M.REACH_M = 4               -- m: a container or a thing this near is one you can reach into
M.CAR_M = 2.2               -- m from a car's side: near enough to load it
M.CARS = 3                  -- cars shown at most

local stateOf               -- (below)
local cx                    -- core.lua's: { pocket, homeAt, letGo, P, save, st, player, weightText, loadText, lineOut, stowRod, weighBox, air,
                            --   sellables, sellOne, shop (how you can trade here), marketName, distText, prices, sold, pump,
                            --   marketBrief, searching, where }
function M.setup(c) cx = c end

local function kgOf(p, t) return outing.massOf(p, t) end

-- The tackle you have on you: { { kind, id, n } ... } (n: how many; -1: one of a kind).
local function tackle(p)
  local out = {}
  for _, r in ipairs(gear.RODS) do
    if p.rods[r.id] then out[#out + 1] = { kind = 'rod', id = r.id, n = -1, reel = profile.reelOn(p, r.id) } end
  end
  for _, r in ipairs(gear.REELS) do
    if (p.reels[r.id] or 0) > 0 then out[#out + 1] = { kind = 'reel', id = r.id, n = p.reels[r.id] } end
  end
  for _, b in ipairs(gear.BAITS) do
    local n = b.id ~= 'none' and tonumber(p.baits[b.id]) or 0
    if n > 0 then out[#out + 1] = { kind = 'bait', id = b.id, n = n } end
  end
  for _, g in ipairs(camp.GEAR) do
    local n = camp.count(p, g.id)
    if n > 0 then out[#out + 1] = { kind = 'camp', id = g.id, n = n } end
  end
  if (tonumber(p.ice) or 0) > 0 then out[#out + 1] = { kind = 'ice', id = 'ice', n = p.ice } end
  return out
end

-- kg of it all.
function M.gearKg(p)
  local kg = 0
  for _, g in ipairs(tackle(p)) do
    kg = kg + kgOf(p, { kind = 'gear', rec = g }) * ((g.kind == 'camp' or g.kind == 'ice' or g.kind == 'reel') and g.n or 1)
  end
  return kg
end

-- Your containers that are neither in the world nor in a car: in the backpack.
function M.gather()
  local p = cx.P()
  return pockets.gather(p, function(kind)
    if stow.find(p, kind) then return true end
    for _, it in pairs(items.all()) do if it.kind == kind then return true end end
    return false
  end)
end

------------------------------------------------------------------------------------------
-- what's within reach

local function here()
  local pl = cx.player()
  return pl and pl.walking and not pl.boat and pl.pos or nil, pl
end

-- The cars you can load: those beside you, and at a market those parked at its stall; sitting in one, that one.
local function cars()
  local pos, out, seen = here(), {}, {}
  if not pos then
    local _, pl = here()
    if pl and not pl.walking and trunk.usable(pl.veh) then out[1] = trunk.car(pl.veh) end
    return out
  end
  for _, car in ipairs(trunk.near(pos, M.CAR_M)) do
    if #out < M.CARS and not seen[car.key] and sight.any(outing.open(car)) then out[#out + 1], seen[car.key] = car, true end
  end
  for _, c in ipairs(cx.parked()) do
    local o = not seen[c.key] and trunk.find(c.key, pos)
    if o then out[#out + 1], seen[c.key] = trunk.car(o), true end
  end
  return out
end

-- Where a container of yours is, if you can reach into it: 'on your back', 'beside you', 'in the ...'; else nil.
local function reach(kind, near)
  local p = cx.P()
  if pockets.get(p, kind) then return 'on your back' end
  local pos = here()
  for id, it in pairs(items.all()) do
    if it.kind == kind then
      local f = pos and items.frame(id)
      return f and (f.centre - pos):length() <= M.REACH_M and 'beside you' or nil
    end
  end
  local key = stow.find(p, kind)
  for _, car in ipairs(key and near or {}) do if car.key == key then return 'in the ' .. car.name end end
end

-- What lies round you: item ids, the nearest first.
local function onGround()
  local pos, out = here(), {}
  if not pos then return out end
  local rest = cx.st().rest
  for id, it in pairs(items.all()) do
    if not it.hanging and not it.inCar and it.kind ~= 'minnow' and not (rest and rest.id == id) then
      local f = items.frame(id)
      local d = f and (f.centre - pos):length()
      if d and d <= M.REACH_M then out[#out + 1] = { id = id, d = d } end
    end
  end
  table.sort(out, function(a, b) return a.d < b.d end)
  return out
end

-- The catch within reach, as core.lua's sellables has it: in the containers you can reach into, loose in the cars, round you, in the backpack.
function M.catches()
  M.gather()
  local p, near, out = cx.P(), cars(), {}
  for _, kind in ipairs(containers.KINDS) do
    local l = profile.contents(p, kind)
    if #l > 0 and (not items.canSpawn() or reach(kind, near)) then
      for i, c in ipairs(l) do out[#out + 1] = { src = kind, index = i, c = c } end
    end
  end
  for _, car in ipairs(near) do
    local open = outing.open(car)
    for i, t in ipairs(stow.things(p, car.key)) do
      if t.kind == 'fish' and outing.canReach(open, t) then
        out[#out + 1] = { src = 'car', id = 'car:' .. car.key .. ':' .. i, key = car.key, index = i, c = t.c, carName = car.name }
      end
    end
  end
  for _, g in ipairs(onGround()) do
    local it = items.get(g.id)
    if it.kind == 'fish' then out[#out + 1] = { src = 'item', id = g.id, c = it.data } end
  end
  for _, e in ipairs(pockets.fish(p)) do out[#out + 1] = { src = 'pack', id = 'pack:' .. e.id, index = e.id, c = e.t.c } end
  return out
end

------------------------------------------------------------------------------------------
-- from here to there

-- n of a pack of bait (rec, in the world or in a car), when that's not all of it: a pack of its own, and a function
-- that puts it back; nil: the whole pack.
local function split(p, rec, n)
  local all = rec and rec.kind == 'bait' and tonumber(rec.count) or 0
  n = math.floor(tonumber(n) or all)
  if n < 1 or n >= all then return nil end
  rec.count = all - n
  local part = profile.record(p, 'bait', rec.id, n)
  return { kind = 'gear', rec = part }, function()
    stow.unlist(p, part)
    rec.count = rec.count + n
  end
end

-- A thing out of a place (n of a pack of bait; nil: all): it, and a function that puts it back; or nil and why.
local function takeFrom(from, id, n)
  local p, st = cx.P(), cx.st()
  if from == 'bag' then
    local kind, gid = tostring(id):match('^(%a+):(.+)$')
    if kind == 'packed' then
      local slot = profile.slotOf(p, 'packed', gid)
      local t = pockets.take(p, gid)
      if not t then return nil, 'It is not there any more' end
      return t, function() pockets.put(p, slot, t) end
    end
    local inUse = (kind == 'rod' and gid == p.rod) or (kind == 'bait' and gid == p.bait)
    if inUse and (st.rest or cx.lineOut()) then return nil, 'Reel in first' end
    local rec, why
    if kind == 'camp' then rec, why = camp.setDown(p, gid) else rec, why = profile.drop(p, kind, gid, n) end
    if not rec then return nil, why or 'It is not there any more' end
    if kind == 'rod' and inUse and st.phase ~= 'off' then cx.stowRod() end
    return { kind = 'gear', rec = rec }, function() profile.take(p, rec.key) end
  end
  if from == 'ground' or from == 'held' then
    local it = items.get(tonumber(id))
    if not it or it.hanging then return nil, 'It is not there any more' end
    if not here() then return nil, 'Out of reach' end    -- (from a car's seat)
    if st.rest and st.rest.id == tonumber(id) then return nil, 'Your rod is in it' end
    local part, back = split(p, it.data, n)
    if part then return part, back end
    return outing.thingOf(it), function() end, function()
      items.remove(tonumber(id))
      if st.lookItem == tonumber(id) then st.lookItem = nil end
      st.unhookHeld = false
    end
  end
  local where, key = tostring(from):match('^(%a+):(.+)$')
  if where == 'box' then
    local i, k = tonumber(id), tonumber(tostring(id):match('^t(%d+)$'))
    if not (containers.isBox(key) and reach(key, cars())) then return nil, 'Out of reach' end
    if k then                                            -- (out of its tackle tray)
      local all = tray.things(p)[k]
      local part, back = split(p, all and all.rec, n)
      if part then return part, back end
      local slot, t = all and all.slot, tray.take(p, k)
      if not t then return nil, 'It is not there any more' end
      cx.weighBox(key)
      return t, function() tray.put(p, t, t.kg, slot) cx.weighBox(key) end
    end
    local c = i and profile.takeOut(p, key, i)
    if not c then return nil, 'It is not there any more' end
    cx.weighBox(key)
    return { kind = 'fish', c = c }, function() table.insert(profile.contents(p, key), i, c) cx.weighBox(key) end
  elseif where == 'car' then
    local car = p.cars[key]
    local ok = car and not trunk.find(key, here() or core_camera.getPosition())    -- (one that isn't on this map too)
    for _, c in ipairs(cars()) do ok = ok or c.key == key end
    if not ok then return nil, 'Out of reach' end
    local whole = car.things[tonumber(id) or 0]
    for _, c in ipairs(cars()) do
      local open = c.key == key and outing.open(c)
      if open and whole and not outing.canReach(open, whole) then return nil, outing.SHUT end
    end
    local part, back = split(p, whole and whole.rec, n)
    if part then return part, back end
    local name, was, at = car.name, whole and whole.slot, whole and whole.at
    local t = stow.take(p, key, tonumber(id))
    if not t then return nil, 'It is not there any more' end
    outing.lift(t)
    return t, function()                                 -- (just where it was)
      stow.add(p, key, name, t)
      t.slot, t.at = was, at
    end
  end
  return nil, 'Nothing there'
end

-- A key with a spot in it, '<key>#<compartment>.<x>.<y>': the key, and the spot ({ c, x, y }; nil: anywhere in it).
local function cellsOf(key)
  local k, c, x, y = tostring(key):match('^(.+)#(%a+)%.?(%d*)%.?(%d*)$')
  if k then return k, { c = c, x = tonumber(x), y = tonumber(y) } end
  return key
end

local function carHere(key)
  for _, car in ipairs(cars()) do if car.key == key then return car end end
end

-- A thing into a place: true (and a word on where it went), or false and why.
local function giveTo(to, t)
  local p = cx.P()
  if to == 'bag' then
    if t.kind ~= 'gear' then
      local ok, why = pockets.put(p, nil, t, M.gearKg(p))
      return ok and true or false, why
    end
    local kg = pockets.load(p) + M.gearKg(p)
    local no = pockets.full(kg, kgOf(p, t))
    if no then return false, no end
    if t.rec.big and camp.keeps(t.rec) then return false, 'Too big for your backpack' end
    t.rec.lit = nil
    profile.take(p, t.rec.key)
    return true
  elseif to == 'ground' then
    local pos = here()
    if not (pos and items.canSpawn()) then return false, 'On foot only: get out first (F)' end
    if not outing.setDown(t, pos) then return false, 'It can not be set down here' end
    return true
  end
  local where, key = tostring(to):match('^(%a+):(.+)$')
  local want
  key, want = cellsOf(key)
  if where == 'box' and containers.isBox(key) then
    if not reach(key, cars()) then return false, 'Out of reach' end
    local name = profile.boxSpec(p, key).name:lower()
    local ok, why
    if t.kind == 'fish' then ok, why = profile.storeCatch(p, t.c, key)
    elseif t.rec and t.rec.kind == 'ice' then ok, why = profile.addIce(p, key, t.rec.key)
    elseif key == 'cooler' then
      ok, why = tray.put(p, t, kgOf(p, t), want)
      if not ok then return false, 'The ' .. name .. ': ' .. why end
      cx.weighBox(key)
      return true
    else return false, 'Only fish go in the ' .. name end
    if not ok then
      return false, why == 'big' and 'Too big for the ' .. name or why == 'noice' and 'The ' .. name .. ' keeps no ice'
        or 'The ' .. name .. ' is full'
    end
    cx.weighBox(key)
    outing.note(t.kind ~= 'fish' and 'ice' or (key == 'cooler' and not t.c.junk and 'cooler') or nil)
    return true
  elseif where == 'car' then
    local car = carHere(key)
    if not car then return false, 'Out of reach' end
    local ok, why = outing.store(car, t, want)
    if ok then outing.note(containers.isBox(t.kind) and 'stow' or nil) end
    return ok, why
  end
  return false, 'It does not go there'
end

-- What's at a place, without taking it.
local function peek(from, id)
  local p = cx.P()
  if from == 'bag' then
    local e = pockets.get(p, tostring(id):match('^packed:(.+)$'))
    if e then return e.t end
    for _, g in ipairs(tackle(p)) do if g.kind .. ':' .. g.id == id then return { kind = 'gear', rec = g } end end
  elseif from == 'ground' or from == 'held' then
    local it = items.get(tonumber(id))
    return it and outing.thingOf(it)
  end
  local where, key = tostring(from):match('^(%a+):(.+)$')
  if where == 'box' and containers.isBox(key) then
    local c, k = profile.contents(p, key)[tonumber(id)], tonumber(tostring(id):match('^t(%d+)$'))
    return k and tray.things(p)[k] or c and { kind = 'fish', c = c }
  end
  return where == 'car' and stow.things(p, key)[tonumber(id)] or nil
end

M.peek = peek

-- (what trade.price must know of a thing at a place)
function stateOf(from, t)
  local p, n = cx.P(), 0
  for _ in pairs(from == 'bag' and t.rec and t.rec.kind == 'rod' and p.rods or {}) do n = n + 1 end
  return { last = n == 1, full = containers.isBox(t.kind) and #profile.contents(p, t.kind) > 0 }
end

-- The name of who buys here.
local function buyer(how)
  local pos = here()
  return how == 'market' and cx.marketName() or how == 'pump' and pos and (cx.pump(pos)) or nil
end

-- Sell what's there: true, or false and why. (The same price and the same sale as by hand: trade.lua, trip/till.lua.)
local function sell(from, id)
  local t, how = peek(from, id), cx.shop()
  if not t then return false, 'It is not there any more' end
  if t.kind == 'fish' then
    for _, s in ipairs(cx.sellables()) do
      if s.c == t.c then return cx.sellOne(s) ~= nil, 'Nothing to sell' end
    end
    return false, how == 'pump' and 'Fish goes at a market' or how and 'Bring it to the stall' or 'Sell at a market'
  end
  local v, why = trade.price(t, nil, cx.prices(), stateOf(from, t))
  if v <= 0 then return false, 'Nobody buys that' end
  if why then return false, why == 'your last' and 'Your last rod stays with you' or 'Empty it first' end
  if not trade.takes('gear', how) then return false, 'Sell it at a market or a petrol pump' end
  local got, back, done = takeFrom(from, id)
  if not got then return false, back end
  if done then done() end
  if containers.isBox(t.kind) then cx.P().boxes[t.kind].owned = false end
  cx.sold(got.rec or { kind = 'box', id = t.kind }, v, buyer(how) or 'anywhere')
  return true
end

-- A reel onto the rod you use, from wherever it is; the one that was on it into the backpack: true, or false and why.
local function fit(from, id)
  local p = cx.P()
  local t = from ~= 'bag' and peek(from, id)
  local reel = from == 'bag' and tostring(id):match('^reel:(.+)$') or t and t.kind == 'gear' and t.rec.kind == 'reel' and t.rec.id
  if not reel then return false, 'Only a reel goes there' end
  if cx.lineOut() or cx.st().rest then return false, 'Reel in first' end
  if profile.reelOn(p) == reel then return false, 'It has one like it already' end
  if from ~= 'bag' then
    local ok, why = M.move(from, id, 'bag')
    if not ok then return false, why end
  end
  return profile.mountReel(p, reel)
end

-- A thing (id, at the place from) moved to another place; n: how many of a pack of bait (nil: all), of the same camp
-- gear or bags of ice (nil: one). True, or false and why.
function M.move(from, id, to, n)
  if from == to then return true end
  if to == 'shop' then return sell(from, id) end
  if to == 'reel' then return fit(from, id) end
  if from == 'held' and tonumber(id) ~= items.carried() then return false, 'It is not there any more' end
  if from == 'held' and to == 'ground' then if not outing.dropBeside(items.carried()) then cx.letGo() end return true end
  if from == 'held' and to == 'bag' then return cx.pocket(), cx.st().banner end
  local where, key = tostring(to):match('^(%a+):(.+)$')
  local want
  key, want = cellsOf(key)
  if want and from == 'box:' .. key then                 -- (to other cells of the tray)
    return tray.shift(cx.P(), tostring(id):match('^t(%d+)$'), want)
  elseif want and from == where .. ':' .. key then       -- (... of the same car)
    local car = carHere(key)
    if not car then return false, 'Out of reach' end
    return outing.shift(car, id, want)
  end
  n = tonumber(n)
  if n and from == 'bag' and (tostring(id):find('^camp:') or tostring(id):find('^ice:')) then
    for i = 1, math.max(1, math.floor(n)) do             -- (each a thing of its own)
      local ok, why = M.move(from, id, to)
      if not ok then return i > 1, why end
    end
    return true
  end
  local t, back, done = takeFrom(from, id, n)
  if not t then return false, back end
  local ok, why = giveTo(to, t)
  if not ok then back() return false, why end
  if done then done() end
  return true
end

-- A car's small things sorted: true, or false and why.
function M.sort(from)
  local key = tostring(from):match('^car:(.+)$')
  if not (key and carHere(key)) then return false, 'Out of reach' end
  if not sight.any(outing.open(carHere(key))) then return false, outing.SHUT end
  return outing.sort(key)
end

-- A thing into your hands (the screen is closed by then): true, or false and why.
function M.hold(from, id)
  local pos = here()
  if not (pos and items.canSpawn()) then return false, 'On foot only: get out first (F)' end
  if from == 'held' then return true end
  if cx.lineOut() and not cx.st().rest then return false, 'Reel in first' end
  local t = peek(from, id)
  if t and containers.isBox(t.kind) and not containers.liftable(pockets.mass(cx.P(), t)) then
    return false, 'Too heavy to lift: empty it first'
  end
  if items.carried() and not cx.pocket() then return false, 'Your hands are full: ' .. tostring(cx.st().banner) end
  local kind, gid = tostring(id):match('^(%a+):(.+)$')
  local slot = from == 'bag' and profile.slotOf(cx.P(), kind, gid)
  local back, done
  t, back, done = takeFrom(from, id)
  if not t then return false, back end
  if done then done() end
  if not outing.intoHands(t) then
    if not done or not giveTo('bag', t) then back() end
    return false, 'It can not be taken out here'
  end
  if slot then cx.homeAt(slot) end
  if cx.st().phase == 'ready' then cx.stowRod() end    -- (both hands for it)
  return true
end

------------------------------------------------------------------------------------------
-- the screen's view

local function r1(x) return math.floor((tonumber(x) or 0) * 10 + 0.5) / 10 end

-- (a fish's weight that tackle holds, in words)
local function upTo(strength) return (cx.weightText(gear.holdsKg(strength)):gsub('%.0+ ', ' ')) end
-- (how a drag gives: of itself, or with a jerk that can cost you the line)
local function dragWord(stick) return stick <= 1.05 and 'like oil' or stick <= 1.12 and 'smooth' or stick <= 1.2 and 'fair' or 'sticks' end

local function facts(p, t)
  local out = {}
  local function add(k, v) out[#out + 1] = { k = k, v = v } end
  local r = t.rec
  if r and r.kind == 'rod' then
    local g = gear.rod(r.id)
    local s = gear.setup(g, gear.reel(items.reelOf(r)))
    add('Holds fish up to', upTo(g.strength)) add('Casts', math.floor(s.cast + 0.5) .. ' m')
    add('Bends', g.give >= 0.7 and 'softly: forgives' or 'little: stiff')
    add('Reel on it', s.reel.name)
    if s.weak then add(s.weak == 'reel' and 'With that reel' or 'The reel alone', upTo(s.weak == 'reel' and s.strength or s.reel.strength)) end
  elseif r and r.kind == 'reel' then
    local g, rod = gear.reel(r.id), gear.rod(p.rod)
    add('Holds fish up to', upTo(g.strength)) add('Line on it', g.line .. ' m') add('Winds in', g.speed .. ' m/s')
    add('Drag', dragWord(g.stick))
    if g.cast ~= 1 then add('Casts', string.format('%+d %%', math.floor((g.cast - 1) * 100 + 0.5))) end
    add('Sits', g.kind == 'drum' and 'on top of the rod' or 'under the rod')
    if not r.mounted and p.rods[rod.id] and rod.strength < g.strength then add('On your ' .. rod.name, upTo(rod.strength)) end
  elseif containers.isBox(t.kind) then
    local spec, n = profile.boxSpec(p, t.kind), #profile.contents(p, t.kind)
    add('Load', cx.loadText(profile.boxLoad(p, t.kind), spec.cap))
    add('Fish', n)
    add('Takes fish up to', cx.weightText(spec.maxFish))
  end
  return out
end

local function descOf(t)
  local r = t.rec
  if t.kind == 'fish' then
    local c = t.c
    return (c.junk and 'Junk. Worth a dollar or two.') or (c.place and 'Caught at ' .. c.place .. '.') or nil
  end
  if not r then
    local b = t.kind == 'cooler' and gear.ICE and 'Keeps your catch fresh with a bag of ice in it.' or gear.box(t.kind) and gear.box(t.kind).desc
    return b
  end
  local g = r.kind == 'rod' and gear.rod(r.id) or r.kind == 'reel' and gear.reel(r.id) or r.kind == 'bait' and gear.bait(r.id) or r.kind == 'camp' and camp.gear(r.id)
    or gear.ICE
  return g and g.desc
end

-- (a car's name, for a part that fits it)
local function carName(model)
  local info = core_vehicles and core_vehicles.getModel and core_vehicles.getModel(model)
  local m = info and info.model
  return m and ((m.Brand and m.Brand .. ' ' or '') .. (m.Name or model)) or model
end

-- One item for the screen. quotes: what the market pays for each catch ({ [c] = q }).
local function entry(p, src, id, t, quotes, more)
  local w, h = grids.cells(t)
  local r = t.rec
  local plain = r and { kind = 'gear', rec = { kind = r.kind, id = r.id, name = r.name } } or t
  local e = { src = src, id = tostring(id), kind = r and r.kind or t.kind, name = stow.name(p, plain), icon = stow.icon(t),
    w = w, h = h, weight = t.kind == 'fish' and cx.weightText(kgOf(p, t)) or outing.kgText(kgOf(p, t)), desc = descOf(t), facts = facts(p, t),
    count = r and r.kind == 'bait' and (tonumber(r.count or r.n) or 1) or -1, small = tray.takes(t), big = places.big(t) or nil }
  if t.kind == 'fish' then
    local q = quotes[t.c]
    e.fresh, e.grade = not t.c.junk and (t.c.fresh or 1) or nil, freshness.grade(t.c)
    e.gold, e.trophy, e.tier, e.alive = t.c.gold == true, t.c.trophy == true, t.c.tier, (t.c.alive or 0) > 0
    e.price, e.sell = q and q.price or freshness.price(t.c), q ~= nil
    e.order, e.away = q ~= nil and q.order ~= nil, q ~= nil and q.away == true
  elseif containers.isBox(t.kind) then
    e.count = #profile.contents(p, t.kind)
    if e.count == 0 then e.count = -1 end
  end
  if t.kind ~= 'fish' and src ~= 'shop' and src ~= 'rod' then
    local v, why = trade.price(t, nil, cx.prices(), stateOf(src, t))
    if v > 0 then e.price, e.why, e.sell = v, why, not why and trade.takes('gear', cx.shop()) end
  end
  e.group = trade.group(t)
  local says = r and labels.of(r, carName)               -- (the road's things: how full, how charged, how worn)
  if says then
    e.level, e.tone = says.level, says.tone
    for i, f in ipairs(says.facts) do table.insert(e.facts, i, f) end
  end
  e.read = r and r.kind == 'camp' and r.id == 'catalogue' and src ~= 'shop' or nil
  for k, v in pairs(more or {}) do e[k] = v end
  return e
end

-- What's sold (how: at this kind of place; nil: all of it).
local function goods(p, how)
  local out = {}
  local function add(kind, id, t, price, more)
    if how and not trade.stocks(kind, how) then return end
    local e = entry(p, 'shop', kind .. ':' .. tostring(id), t, {}, more)
    e.buyKind, e.buyId, e.price, e.poor, e.count = kind, id, price, p.money < price, more and more.count or -1
    e.facts = more and more.facts or e.facts
    out[#out + 1] = e
  end
  local lying = {}
  for _, rec in ipairs(p.dropped) do lying[rec.kind .. ':' .. rec.id] = true end
  for _, b in ipairs(gear.BAITS) do
    if (b.pack or 0) > 0 then add('bait', b.id, { kind = 'gear', rec = { kind = 'bait', id = b.id } }, b.price, { count = b.pack }) end
  end
  add('ice', 'ice', { kind = 'gear', rec = { kind = 'ice', id = 'ice' } }, gear.ICE.price)
  for _, r in ipairs(gear.RODS) do
    if not (p.rods[r.id] or lying['rod:' .. r.id] or r.price <= 0) then
      add('rod', r.id, { kind = 'gear', rec = { kind = 'rod', id = r.id } }, r.price)
    end
  end
  for _, r in ipairs(gear.REELS) do
    if r.price > 0 then add('reel', r.id, { kind = 'gear', rec = { kind = 'reel', id = r.id } }, r.price) end
  end
  for _, g in ipairs(camp.GEAR) do if camp.sold(g, cx.tripOn and cx.tripOn()) then add('camp', g.id, { kind = 'gear', rec = { kind = 'camp', id = g.id } }, g.price) end end
  for _, c in ipairs(gear.COOLERS) do
    if c.level == p.coolerLevel + 1 then
      add('cooler', c.level, { kind = 'cooler' }, c.price, { name = c.name, desc = 'In place of your ' .. profile.boxSpec(p, 'cooler').name:lower()
        .. '; what is in it moves over.', facts = { { k = 'Holds', v = c.cap .. ' kg' }, { k = 'Takes fish up to', v = c.maxFish .. ' kg' } },
        weight = cx.weightText(c.mass) })
    end
  end
  for _, b in ipairs(gear.BOXES) do
    if not profile.owns(p, b.id) then
      add('box', b.id, { kind = b.id }, b.price, { weight = cx.weightText(b.mass),
        facts = { { k = 'Holds', v = b.cap .. ' kg' }, { k = 'Takes fish up to', v = b.maxFish .. ' kg' } } })
    end
  end
  return out
end

-- a container's line: how full, how cold, its ice
local function boxNote(p, kind)
  local spec = profile.boxSpec(p, kind)
  local wet = false
  for id, it in pairs(items.all()) do if it.kind == kind then wet = items.wet(id) end end
  if containers.keepsAlive(spec, wet) then return 'keeps them alive' end
  if kind == 'keepnet' then return 'set it in the water to keep them alive' end
  local state, air = kind == 'cooler' and p.boxes.cooler or nil, cx.air()
  local temp = string.format('%d °C', math.floor(containers.temp(spec, state, air) + 0.5))
  if kind == 'freezer' then return temp .. ' · never spoils' end
  if not containers.takesIce(spec) then return temp .. ', no ice' end
  local left = containers.iceLeft(state, air)
  return temp .. (left == math.huge and ' · on ice' or left and string.format(' · ice for %.1f h', left / 3600) or ' · needs ice')
end

-- (what the big things of a car are listed under)
local WHERE = { Boot = 'In the boot', ['Load bed'] = 'On the bed', ['Back seat'] = 'On the back seat', ['Front seat'] = 'On the front seat' }

function M.view()
  M.gather()
  profile.syncHotbar(cx.P())
  local p, st, near = cx.P(), cx.st(), cars()
  local quotes = {}
  for _, s in ipairs(cx.sellables()) do quotes[s.c] = s.q end
  local out = { kg = r1(pockets.load(p) + M.gearKg(p)), cap = pockets.CARRY_KG, most = pockets.MOST_KG, pack = {}, sides = {}, far = {} }
  out.weight = cx.loadText(out.kg, out.cap)
  for _, g in ipairs(tackle(p)) do
    local more = { refKind = g.kind, ref = g.id, slot = profile.slotOf(p, g.kind, g.id) }
    if g.kind == 'camp' or g.kind == 'ice' or g.kind == 'reel' then more.count = g.n > 1 and g.n or -1 end
    local e = entry(p, 'bag', g.kind .. ':' .. g.id, { kind = 'gear', rec = g }, quotes, more)
    if g.kind == 'rod' and g.id == p.rod then
      e.inHand = st.phase ~= 'off'
      out.hand = e
      out.reel = entry(p, 'rod', 'reel', { kind = 'gear', rec = { kind = 'reel', id = g.reel, mounted = true } }, quotes)
      out.holds = upTo(profile.setup(p).strength)       -- (the two together)
    elseif g.kind == 'bait' and g.id == p.bait then out.hook = e
    else out.pack[#out.pack + 1] = e end
  end
  for _, e in ipairs(p.pack or {}) do
    out.pack[#out.pack + 1] = entry(p, 'bag', 'packed:' .. e.id, e.t, quotes,
      { refKind = 'packed', ref = e.id, slot = profile.slotOf(p, 'packed', e.id) })
  end
  -- (the big ones first: they pack well)
  for i, e in ipairs(out.pack) do e.at = i end
  table.sort(out.pack, function(x, y)
    if x.h * x.w ~= y.h * y.w then return x.h * x.w > y.h * y.w end
    return x.at < y.at
  end)
  if cx.shop() then
    local how = cx.shop()
    local brief = how == 'market' and cx.marketBrief()
    out.sides[1] = { id = 'shop', kind = 'shop', name = buyer(how) or 'The shop', items = goods(p, how),
      note = brief and brief.label or how == 'pump' and 'buys parts and finds; fish goes at a market' or how == 'remote' and 'anywhere: your setting' or '' }
  end
  for _, kind in ipairs(containers.KINDS) do
    local at = profile.owns(p, kind) and reach(kind, near)
    if at then
      local spec = profile.boxSpec(p, kind)
      local s = { id = 'box:' .. kind, kind = 'box', name = spec.name, note = at .. ' · ' .. boxNote(p, kind), icon = kind,
        load = cx.loadText(profile.boxLoad(p, kind), spec.cap), full = math.min(1, profile.boxLoad(p, kind) / spec.cap), items = {} }
      for i, c in ipairs(profile.contents(p, kind)) do s.items[i] = entry(p, s.id, i, { kind = 'fish', c = c }, quotes) end
      if kind == 'cooler' then
        local c = tray.comps(p)[1]
        s.comps = { { id = c.id, name = c.name, cols = c.cols, rows = c.rows } }
        for i, t in ipairs(tray.things(p)) do
          s.items[#s.items + 1] = entry(p, s.id, 't' .. i, t, quotes, t.slot and { comp = 'tray', x = t.slot.x, y = t.slot.y })
        end
      end
      out.sides[#out.sides + 1] = s
    elseif profile.owns(p, kind) then
      out.far[#out.far + 1] = kind
    end
  end
  local shown = {}
  local function carSide(key, name, note, car)
    shown[key] = true
    local s = { id = 'car:' .. key, kind = 'car', name = name, note = note, icon = 'car', items = {}, big = {} }
    local open = car and outing.open(car) or nil         -- (a trip's: only where you can reach in)
    local parts, page = {}, grids.carPage((p.cars or {})[key])
    for _, c in ipairs(car and outing.compsOf(car) or {}) do
      if not open or open[c.id] then
        parts[c.id] = { id = c.id, name = WHERE[c.name] or 'In it', items = {} }
        s.big[#s.big + 1] = parts[c.id]
      end
    end
    for i, t in ipairs(stow.things(p, key)) do
      if outing.canReach(open, t) then
        if t.slot and t.slot.c == grids.CAR then s.items[#s.items + 1] = entry(p, s.id, i, t, quotes, { comp = page.id, x = t.slot.x, y = t.slot.y })
        else
          local to = parts[t.slot and t.slot.c or ''] or s.big[1]
          if not to then to = { id = 'boot', name = 'In it', items = {} } s.big[1] = to end
          to.items[#to.items + 1] = entry(p, s.id, i, t, quotes)
        end
      end
    end
    -- (a seat with nothing on it isn't said; the boot always is)
    for k = #s.big, 2, -1 do if not s.big[k].items[1] then table.remove(s.big, k) end end
    s.comps = { page }
    s.load = outing.kgText(outing.carKg(key)) .. ' in it'
    out.sides[#out.sides + 1] = s
  end
  local afoot, pl = here()
  for _, car in ipairs(near) do carSide(car.key, car.name, afoot and 'beside you' or 'you sit in it', car) end
  local ground = { id = 'ground', kind = 'ground', name = 'On the ground', note = 'round you', items = {} }
  for _, g in ipairs(onGround()) do
    if g.id ~= items.carried() then ground.items[#ground.items + 1] = entry(p, 'ground', g.id, outing.thingOf(items.get(g.id)), quotes) end
  end
  local mine = afoot and items.carried() and items.get(items.carried())
  if mine then out.held = entry(p, 'held', items.carried(), outing.thingOf(mine), quotes, { held = true }) end
  if afoot or pl and pl.boat then out.sides[#out.sides + 1] = ground end    -- (from a car's seat the ground is out of reach)
  local pos = here() or core_camera.getPosition()
  -- (your own cars from another map: what lies in them isn't lost. On a road every car stands where it stands, and what's in it is there: a wreck you had looked into was in this list for ever)
  for _, car in ipairs(cx.tripOn and cx.tripOn() and {} or stow.list(p)) do
    if not shown[car.key] and not trunk.find(car.key, pos) then carSide(car.key, car.name, 'not on this map: take your things out') end
  end
  return out
end

-- For the phone's Market: what you have to sell within reach and the goods, each with its price, and where you are with that:
-- { line (trade.line), sell (trade.sort), shelves (trade.shelves) }.
function M.trade()
  local p, how, v = cx.P(), cx.shop(), M.view()
  local list = {}
  local function put(e)
    list[#list + 1] = { src = e.src, id = e.id, kind = e.kind, group = e.group, why = e.why, name = e.name, icon = e.icon, price = e.price, sell = e.sell == true, count = e.count > 1 and e.count or nil, weight = e.weight,
      grade = e.grade, gold = e.gold or nil, order = e.order or nil, away = e.away or nil, state = e.level and e.facts[1] and e.facts[1].v or nil }
  end
  local fish = trade.takes('fish', how)
  local function look(l) for _, e in ipairs(l) do if e.price and not (fish and e.kind == 'fish') then put(e) end end end
  for _, e in ipairs({ v.hand or false, v.hook or false, v.held or false }) do if e then look({ e }) end end
  look(v.pack)
  for _, s in ipairs(v.sides) do if s.kind ~= 'shop' then look(s.items) end end
  -- (at a stall what stands by it counts, a step out of reach or not: the market's own list)
  for _, s in ipairs(fish and cx.sellables() or {}) do
    local src, id = 'box:' .. s.src, s.index
    if s.src == 'item' then src, id = 'ground', s.id elseif s.src == 'car' then src = 'car:' .. s.key elseif s.src == 'pack' then src, id = 'bag', 'packed:' .. s.index end
    put(entry(p, src, id, { kind = 'fish', c = s.c }, { [s.c] = s.q }))
  end
  local shelves = trade.shelves(goods(p), p.money, how)
  for _, s in ipairs(shelves) do
    for i, g in ipairs(s.items) do
      s.items[i] = { kind = g.buyKind, id = g.buyId, name = g.name, icon = g.icon, price = g.price, short = g.short, shut = g.shut, desc = g.desc, weight = g.weight, count = g.count > 1 and g.count or nil }
    end
  end
  local brief, c = cx.marketBrief() or {}, { searching = cx.searching() }
  c.name, c.where = brief.name, brief.where
  local pl = cx.player()
  local name, d, dx, dy = cx.pump(pl and pl.pos)
  if name then c.pump = { name = name, where = cx.where(d, dx, dy) } end
  return { line = trade.line(how, c), sell = trade.sort(list), shelves = shelves, road = cx.prices() ~= nil }
end

return M
