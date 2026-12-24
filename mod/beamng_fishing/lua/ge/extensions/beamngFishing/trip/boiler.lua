-- The bioreactor in the world: a pressure cooker with a mind of its own, set down by the camp or in a car. What it does is reactor.lua's;
-- here it is seen and handled. Which part of it you look at is what the keys do: its hatch (fish in, by hand or from a cooler near it, the
-- furthest gone first; a boot or the bones out), its valve, its socket (your cord), the jar under its tap. It chews, chugs, whistles, burps
-- when a fish is done, and blows its hatch open if you leave the valve shut too long. Its little display shows what's in its cell (%), or an
-- error: E01 let the pressure off, E04 a boot, E07 bones, HOT. Every one that lies about has its own state in its
-- record (it.data). Drawn in its parts, as the debender is in your hands (bodywork.lua).
local rules = require('beamngFishing/trip/reactor')
local shape = require('beamngFishing/trip/robotshapes')
local items = require('beamngFishing/items')
local visuals = require('beamngFishing/visuals')
local sfx = require('beamngFishing/sfx')
local M = {}

M.KIND = 'reactor'
M.kinds = {}                -- (hands.lua: not a tool; a thing with use, grab, letGo, card)
M.FEED_M = 4                -- m round it a cooler may stand to feed it from
M.PART_M = 0.115            -- m from a part your eyes' ray may pass to be on it
M.PARTS = { 'mouth', 'eye', 'lever', 'socket', 'cell', 'tap', 'jar' }
M.IS = { eye = 'valve', lever = 'valve', cell = 'socket', jar = 'tap', mouth = 'hatch', socket = 'socket', tap = 'tap' }
M.OPEN_S = 0.7              -- s its hatch stands open for a bite
M.OPEN_DEG = 105
M.NEEDLE_DEG = 240
M.SHOW_M = 60               -- m: farther than this it's drawn as one piece, still
M.WATCH_M = 6              -- m: nearer to one that cooks, you're somebody who watches it
M.HEAR_M = 45

local cx, robot
local anims = {}            -- item id -> { door, bite, needle, lever, bare, t, on, shakeFor }
local lastPart = nil

function M.setup(c, r) cx, robot = c, r end

local function say(text, sound, volume, pitch)
  if text then cx.st().banner = text end
  if sound then sfx.play(sound, volume, pitch) end
  cx.send()
end

local function anim(id)
  local a = anims[id]
  if not a then a = { door = 0, needle = 0, lever = 0, t = 0 } anims[id] = a end
  return a
end

------------------------------------------------------------------------------------------
-- where it is

-- Its frame: pos (its feet's middle), x, y, z (unit), way(q): a direction of its own; at(name): one of its places.
local function frame(id)
  local f = items.frame(id)
  if not (f and f.x and f.z) then return nil end
  local z, y = f.z:normalized(), f.y:normalized()
  local x = y:cross(z)
  local o = { x = x, y = y, z = z }
  o.way = function(q) return x * q[1] + y * q[2] + z * q[3] end
  o.at = function(name) return f.centre + o.way(shape[name]) end
  o.pos = o.at('origin')
  return o
end

function M.get(id)
  local it = items.get(id)
  if not (it and it.kind == M.KIND) then return nil end
  local f = items.frame(id)
  return rules.normalize(it.data), f and f.centre
end

function M.socket(id)
  local f = frame(id)
  return f and f.at('socket')
end

-- The reactor nearest to p within m, or nil.
function M.near(p, m)
  local best, bestD = nil, m
  for id, it in pairs(items.all()) do
    if it.kind == M.KIND and id ~= items.carried() then
      local f = items.frame(id)
      local d = f and (f.centre - p):length()
      if d and d < bestD then best, bestD = id, d end
    end
  end
  return best
end

-- Does one cook where you see and hear it?
function M.cooksNear(pl)
  for id, it in pairs(items.all()) do
    local f = it.kind == M.KIND and pl and rules.cooking(rules.normalize(it.data)) and items.frame(id)
    if f and (f.centre - pl.pos):length() < M.WATCH_M then return true end
  end
  return false
end

-- The part of it under your eyes: 'hatch', 'valve', 'socket', 'tap' or 'body'.
local function partAt(id)
  local f = frame(id)
  if not (f and core_camera) then return 'body' end
  local cam, fwd = core_camera.getPosition(), core_camera.getForward():normalized()
  local best, bestD = 'body', M.PART_M
  for _, name in ipairs(M.PARTS) do
    local d = f.at(name) - cam
    local off = (d - fwd * d:dot(fwd)):length()
    if off < bestD then best, bestD = M.IS[name], off end
  end
  return best
end

------------------------------------------------------------------------------------------
-- feeding it

-- The fish within its reach that aren't in your hands: { { c, from = 'cooler' ... | 'pack', index } ... }, your backpack's too.
local function larder(id)
  local profile, containers = require('beamngFishing/profile'), require('beamngFishing/containers')
  local p, out = cx.P(), {}
  local at = items.frame(id)
  for bid, it in pairs(items.all()) do
    local f = at and containers.isBox(it.kind) and items.frame(bid)
    if f and (f.centre - at.centre):length() < M.FEED_M then
      for i, c in ipairs(profile.contents(p, it.kind)) do out[#out + 1] = { c = c, from = it.kind, index = i } end
    end
  end
  for _, e in ipairs(p.pack or {}) do
    if e.t.kind == 'fish' and e.t.c then out[#out + 1] = { c = e.t.c, from = 'pack', index = e.id } end
  end
  return out
end

local function best(r, list)
  local cs = {}
  for i, e in ipairs(list) do cs[i] = e.c end
  local i = rules.pick(r, cs)
  return i and list[i] or nil
end

local GULPS = { 'Down it goes', 'It did not chew', 'It hums', 'Gone' }

-- A catch c in through the hatch: true, or false (and it's said why).
local function feed(id, c)
  local it = items.get(id)
  local r = rules.normalize(it.data)
  local ok, what = rules.feed(r, c)
  if not ok then say(what, 'fail') return false end
  anim(id).bite = M.OPEN_S
  if what == 'chokes' then
    say('It gags on the ' .. (c.name or 'thing'):lower(), 'reactorGag', 0.9)
  else
    local charge = r.stomach[#r.stomach].charge
    say(string.format('%s: about %d %% of you', GULPS[math.random(#GULPS)], math.floor(100 * charge + 0.5)), 'reactorHatch', 0.9)
  end
  cx.save()
  return true
end

local function fromLarder(id)
  local it = items.get(id)
  local e = best(rules.normalize(it.data), larder(id))
  if not e then
    local ok, why = rules.takes(it.data, { kg = 0.3 })
    say(ok and 'No fish near it' or why, 'fail')
    return
  end
  if not feed(id, e.c) then return end
  local p = cx.P()
  if e.from == 'pack' then require('beamngFishing/pockets').take(p, e.index)
  else
    table.remove(require('beamngFishing/profile').contents(p, e.from), e.index)
    if cx.weigh then cx.weigh(e.from) end
  end
  cx.save()
end

local function spit(id, c)                               -- (what choked it, back out in front of it)
  local f = frame(id)
  if f then items.spawn('fish', c, f.at('mouth') + f.y * 0.35, f.y) end
end

------------------------------------------------------------------------------------------
-- what the keys do (hands.lua's use, grab, letGo, card, keys)

-- What E does at a part of it: its words and the doing; nil: nothing there.
local function act(id, part)
  local it = items.get(id)
  local r = rules.normalize(it.data)
  if part == 'hatch' then
    if r.choke then
      return 'Pull the ' .. (r.choke.name or 'thing'):lower() .. ' out', function()
        anim(id).bite = M.OPEN_S
        spit(id, rules.unchoke(r))
        cx.save()
        say('It coughs', 'reactorGag', 0.8, 1.15)
      end
    end
    if r.bones >= 1 or (r.bones >= 0.5 and not rules.cooking(r)) then
      return 'Shake the bones out', function()
        anim(id).bite = M.OPEN_S * 1.6
        rules.shake(r)
        cx.save()
        local f = frame(id)
        if f then visuals.motes.burst('bones', f.at('mouth') + f.y * 0.05, 0.25, f.y) end
        say('Bones, mostly', 'reactorBones', 0.9)
      end
    end
    local list = larder(id)
    local e = #r.stomach < rules.STOMACH and (r.hot or 0) <= 0 and best(r, list) or nil
    if e then return string.format('Feed it the %s', (e.c.name or 'fish'):lower()), function() fromLarder(id) end end
    return nil
  elseif part == 'valve' then
    if not rules.cooking(r) then return nil end
    return r.shut and 'Open the valve' or 'Shut the valve', function()
      local shut = rules.valve(r)
      local f = frame(id)
      if not shut and r.bar > 0.4 and f then
        sfx.play('reactorVent', 0.4 + 0.6 * r.bar)
        visuals.motes.burst('jet', f.at('spout'), 0.5 + r.bar, f.way(shape.spoutWay))
      end
      cx.save()
      say(shut and 'Shut: faster, and more of it. Mind the needle' or 'Open: it breathes out', 'reactorLever', 0.8, shut and 0.9 or 1.1)
    end
  elseif part == 'tap' then
    local s = robot.state()
    if r.jar < 0.005 or not s or s.oil > 0.97 then return nil end
    return 'Oil yourself', function()
      r.jar = math.max(0, r.jar - robot.oilMe(r.jar))
      cx.save()
      say(string.format('Joints %d %%. You smell of supper', math.floor(100 * robot.state().oil + 0.5)), 'oilPump', 0.8)
    end
  end
  -- the socket, and anywhere on its belly
  local s, plug = robot.state(), robot.plugged()
  if plug and plug.kind == 'reactor' and plug.id == id then return 'Unplug', function() robot.plugInto('reactor', id) end end
  if part == 'socket' or (r.cell > 0.01 and s and s.charge < 0.98) then
    return 'Plug yourself in', function() robot.plugInto('reactor', id) end
  end
end

local function busy(r) return #r.stomach > 0 or r.choke ~= nil or r.bar > 0.15 end

-- E. (On its belly, cold and empty, with nothing to be had from it: into the backpack, as any thing.)
function M.use(id, held)
  local it = items.get(id)
  if it and it.kind == 'powerbank' and not held and robot.state() and (tonumber(it.data.charge) or 0) > 0.01 then robot.drink(id) return true end
  if not (it and it.kind == M.KIND) or not robot.state() then return false end
  if held then
    local h = items.get(held)
    if h and h.kind == 'powerbank' then
      if robot.bankWhy(h.data, rules.normalize(it.data)) then return false end     -- (the card says why)
      robot.fillBank(held, rules.normalize(it.data))
      return true
    end
    if h and h.kind == 'fish' then
      if feed(id, h.data) then items.remove(held) cx.st().unhookHeld = false end
      return true
    end
    if h and h.kind == 'oiler' and partAt(id) == 'tap' then return robot.joints.fill(held, rules.normalize(it.data)) end
    return false
  end
  local part = partAt(id)
  local _, fn = act(id, part)
  if fn then fn() return true end
  if part ~= 'body' then sfx.play('fail') return true end
  if busy(rules.normalize(it.data)) then say('It is busy', 'fail') return true end
  return false
end

-- The left mouse: carried, unless it's hot.
function M.grab(id)
  local it = items.get(id)
  if not (it and it.kind == M.KIND) then return false end
  local r = rules.normalize(it.data)
  if rules.cooking(r) or r.bar > 0.2 then say('Too hot to carry while it cooks', 'fail') return true end
  local plug = robot.plugged()
  if plug and plug.id == id then robot.unplug('Unplugged') end
  return false
end

function M.letGo(id, under)
  local it, on = items.get(id), items.get(under)
  if not (it and on and on.kind == M.KIND and it.kind == 'fish') or not robot.state() then return false end
  if not feed(under, it.data) then return false end
  items.remove(id)
  cx.st().unhookHeld = false
  return true
end

local function pct(v) return math.floor(100 * v + 0.5) end

function M.card(id)
  local it = items.get(id)
  if it and it.kind == 'powerbank' and robot.state() then
    local c = tonumber(it.data.charge) or 0
    return { name = 'Power bank', detail = c > 0.01 and string.format('%d %% · a snack: %d %% of you', pct(c), pct(c * robot.BANK)) or 'Empty: the reactor fills it' }
  end
  if not (it and it.kind == M.KIND) or id == items.carried() or not robot.state() then return nil end
  local r = rules.normalize(it.data)
  local part = partAt(id)
  local name, detail = 'Bioreactor', nil
  if part == 'valve' then
    name = 'Its valve'
    detail = rules.cooking(r) and string.format('%s · %.1f bar%s', r.shut and 'Shut' or 'Open: slow and safe', 10 * r.bar, r.bar > rules.DANGER and ' · open it!' or '') or 'Nothing on the boil'
  elseif part == 'socket' then
    name, detail = 'Its socket', r.cell > 0.005 and string.format('%d %% of a charge in its cell', pct(r.cell)) or 'Its cell is empty'
  elseif part == 'tap' then
    name, detail = 'Fish oil', r.jar >= 0.005 and string.format('%.2f l in the jar', r.jar) or 'The jar is empty'
  else
    if part == 'hatch' then name = 'Its hatch' end
    if r.choke then detail = 'E04 · the ' .. (r.choke.name or 'thing'):lower() .. ' is stuck in it'
    elseif (r.hot or 0) > 0 then detail = 'Too hot: it needs a minute'
    elseif r.bones >= 1 then detail = 'E07 · full of bones'
    elseif #r.stomach > 0 then
      local f = r.stomach[1]
      detail = string.format('%s · %d %%%s%s', f.name or 'Fish', pct(rules.progress(r)), #r.stomach > 1 and string.format(' · %d more', #r.stomach - 1) or '',
        r.cell >= rules.CELL and ' · its cell is full: plug in' or '')
    elseif r.cell > 0.005 then detail = string.format('%d %% of a charge in it', pct(r.cell))
    else detail = r.bones >= 0.5 and 'Empty · bones in it' or 'Empty · it likes fish, the older the better' end
  end
  return { name = name, detail = detail }
end

function M.keys(id, carrying, over)
  if not robot.state() then return nil end
  local it = items.get(id)
  if carrying then
    local on = over and items.get(over)
    if it and it.kind == 'fish' and on and on.kind == M.KIND then
      local ok, why = rules.takes(rules.normalize(on.data), it.data)
      return { ok and { key = 'LMB', text = 'Let go: into its hatch' } or { key = '', text = why } }
    end
    if it and it.kind == 'powerbank' and on and on.kind == M.KIND then
      local why = robot.bankWhy(it.data, rules.normalize(on.data))
      return { why and { key = '', text = why } or { key = 'E', text = 'Fill it' } }
    end
    return nil
  end
  if it and it.kind == 'powerbank' and (tonumber(it.data.charge) or 0) > 0.01 then
    return { { key = 'E', text = 'Drink it' }, { key = 'LMB', text = 'Hold: carry' } }
  end
  if not (it and it.kind == M.KIND) then return nil end
  local r = rules.normalize(it.data)
  local part = partAt(id)
  local text = act(id, part)
  local out = {}
  if text then out[1] = { key = 'E', text = text }
  elseif part == 'body' and not busy(r) then out[1] = { key = 'E', text = 'Take' } end
  if not rules.cooking(r) and r.bar <= 0.2 then out[#out + 1] = { key = 'LMB', text = 'Hold: carry', extra = part ~= 'body' } end
  return out
end

------------------------------------------------------------------------------------------
-- every frame

local NEWS = {
  done = function(f, a)
    if f then sfx.call('reactor_burp', f.at('mouth'), 0.8, 0.85 + 0.3 * math.random(), 3, 40, 1.4) end
    a.shakeFor = 0.35
    return 'Done. It says so'
  end,
  bones = function() return 'It is full of bones: shake them out of its hatch' end,
  full = function() return 'Its cell is full: plug in, or it waits' end,
  whistle = function() return 'It whistles' end,
  danger = function() return 'The needle is in the red: open its valve!' end,
  blew = function(f, a)
    a.bite, a.door = 9, 1
    sfx.play('bang', 0.9)
    if f then
      visuals.motes.burst('blast', f.at('mouth') + f.y * 0.1, 0.25, f.y)
      visuals.motes.burst('jet', f.at('mouth') + f.y * 0.05, 1.4, f.y)
      visuals.motes.burst('bones', f.at('mouth') + f.y * 0.05, 0.3, f.y)
    end
    return 'It blew its hatch. Supper is in the bushes'
  end,
}

local function news(id, list, f, quiet)
  local text
  for _, e in ipairs(list) do
    if NEWS[e] then text = NEWS[e](f, anim(id)) or text end
    cx.emit('reactor', e, id)
  end
  if text then
    cx.save()
    if not quiet then say(text) end
  end
end

local function works(id, f)                              -- (does it cook: standing, not in your hands, not in the water)
  if id == items.carried() or not f or f.z.z < 0.6 then return false end
  local w = cx.water and cx.water.surfaceAt({ x = f.pos.x, y = f.pos.y })
  return not (w and w.z > f.pos.z + 0.12)
end

-- (tick, not update: hands.lua calls the update of what is registered there, with the camera)
function M.tick(dt, pl)
  for id, it in pairs(items.all()) do
    if it.kind == M.KIND then
      local r, f, a = rules.normalize(it.data), frame(id), anim(id)
      a.t = a.t + dt
      local up = works(id, f)
      if up then news(id, rules.cook(r, dt), f, not (pl and (pl.pos - f.pos):length() < M.HEAR_M))
      elseif r.bar > 0 then r.bar = math.max(0, r.bar - dt / rules.FALL_S) end
      a.on = up and rules.cooking(r)
      if a.bite then a.bite = a.bite - dt if a.bite <= 0 then a.bite = nil end end
      if (r.hot or 0) > 0 then a.bite = math.max(a.bite or 0, 0.3) end       -- (it hangs open till it has cooled)
      if a.shakeFor then a.shakeFor = a.shakeFor - dt if a.shakeFor <= 0 then a.shakeFor = nil end end
      if f and a.on then
        sfx.loop('reactor' .. id, 'reactor_chug', { pos = f.pos, volume = 0.45 + 0.35 * r.bar, pitch = (r.shut and 1.35 or 1) * (0.92 + 0.25 * r.bar), ref = 2.2, max = M.HEAR_M })
        if r.bar >= rules.WHISTLE then
          local k = (r.bar - rules.WHISTLE) / (1 - rules.WHISTLE)
          sfx.loop('whistle' .. id, 'reactor_whistle', { pos = f.at('whistle'), volume = 0.25 + 0.75 * k, pitch = 0.85 + 0.35 * k, ref = 4, max = 120 })
        end
      end
    end
  end
  -- (the card follows your eyes from part to part)
  local look = cx.st().lookItem
  local it = look and items.get(look)
  local part = it and it.kind == M.KIND and partAt(look) or nil
  if part ~= lastPart then lastPart = part cx.send() end
end

-- Hours gone by at once.
function M.slept(hours)
  for id, it in pairs(items.all()) do
    if it.kind == M.KIND then
      local f = frame(id)
      if works(id, f) then
        for _, e in ipairs(rules.cook(rules.normalize(it.data), hours * 3600)) do
          if e == 'blew' then news(id, { 'blew' }, f) end
        end
      end
    end
  end
end

------------------------------------------------------------------------------------------
-- seen

local function bare(id, a, on)
  if a.bare == on then return end
  local o = be:getObjectByID(id)
  if not (o and o.setMeshAlpha) then return end
  if pcall(function() o:setMeshAlpha(on and 0 or 1, '') end) then a.bare = on end
end

local function rot(v, axis, ang)                         -- (v turned round a unit axis)
  local c, s = math.cos(ang), math.sin(ang)
  return v * c + axis:cross(v) * s + axis * (axis:dot(v) * (1 - c))
end

M.DISPLAY_S = 0.35         -- s between two numbers on its display (plugged in, ten go by in a second: each is a shape of its own, and none was seen)
-- What its display says: three characters (0-9, e, h, o, t, dash), or nil: dark.
local GARBLED = { '0', '1', '2', '3', '4', '5', '6', '7', '8', '9', 'e', 'h', 'o', 't', 'dash' }
local function display(r, a)
  if robot.air() > 0.25 then                             -- (a solar storm, a bad place: it says whatever it likes)
    local k = math.floor(a.t * 9)
    local function any(i) return GARBLED[1 + (k * 7919 + i * 104729 + (k * k) % 9973) % #GARBLED] end
    return { any(1), any(2), any(3) }
  end
  if (r.hot or 0) > 0 then return { 'h', 'o', 't' } end
  local code = r.choke and '04' or (r.bones or 0) >= 1 and '07' or a.on and (r.bar or 0) >= rules.DANGER and '01'
  if code then return a.t % 1 < 0.7 and { 'e', code:sub(1, 1), code:sub(2, 2) } or nil end
  local n = math.floor(100 * (r.cell or 0) + 0.5)
  if n ~= a.n and a.n and a.nAt and a.t >= a.nAt and a.t - a.nAt < M.DISPLAY_S then n = a.n elseif n ~= a.n then a.n, a.nAt = n, a.t end
  if n <= 0 and not a.on then return nil end
  local out, text = {}, string.format('%3d', n)
  for i = 1, 3 do
    local ch = text:sub(i, i)
    out[i] = ch ~= ' ' and ch or false
  end
  return out
end
M.WASH_M, M.WASH_IN = 0.105, 0.0185   -- m: how long a fish looks behind the glass, how far behind the ring it goes round
local models = {}
function M.has(id)
  if not id then return false end
  if models[id] == nil then models[id] = visuals.shapeOr('fish_' .. id, false) ~= false end
  return models[id]
end
M.DIGIT_M = 0.024           -- m from one digit to the next

local function drawOne(id, it, f, a, keep, dt)
  local r = it.data
  local t, motes = a.t, visuals.motes
  local bar, cell, jar = r.bar or 0, r.cell or 0, r.jar or 0
  local anger = a.on and math.max(0, (bar - 0.25) / 0.75) or 0
  local shake = a.shakeFor and 0.8 or anger ^ 1.5
  local chew = a.on and 0.35 + 0.65 * anger or 0
  local function put(key, model, pos, fwd, up, size)
    keep[key .. id] = true
    visuals.place(key .. id, model, { pos = pos, fwd = fwd, up = up }, size or 1)
  end
  put('rxBody', 'reactor_body', f.pos, f.y, f.z)
  put('rxGlass', 'reactor_glass', f.pos, f.y, f.z)
  -- the lid: it lifts and rocks as it boils, jumps when it's angry
  local hop = 0.0016 * chew * math.max(0, math.sin(t * 19)) + 0.011 * shake * math.abs(math.sin(t * 31))
  local tx = 0.006 * chew * math.sin(t * 17) + 0.035 * shake * math.sin(t * 43)
  local ty = 0.005 * chew * math.sin(t * 13 + 1) + 0.030 * shake * math.sin(t * 37 + 2)
  local up = (f.z + f.x * tx + f.y * ty):normalized()
  local fwd = (f.y - up * f.y:dot(up)):normalized()
  local side = fwd:cross(up)
  local lid = f.at('lid') + f.z * hop
  local function onLid(name)
    local q, o = shape[name], shape.lid
    return lid + side * (q[1] - o[1]) + fwd * (q[2] - o[2]) + up * (q[3] - o[3])
  end
  put('rxLid', 'reactor_lid', lid, fwd, up)
  -- the needle, trembling with it (clockwise to who looks at it: toward -x)
  a.needle = a.needle + (bar - a.needle) * math.min(1, dt * 5)
  local w = shape.eyeWay
  local face = (side * w[1] + fwd * w[2] + up * w[3]):normalized()
  local high = (up - face * up:dot(face)):normalized()
  local ang = math.rad((a.needle - 0.5) * M.NEEDLE_DEG + (a.on and 1.5 + 5 * anger or 0) * math.sin(t * 47))
  put('rxNeedle', 'reactor_needle', onLid('eye'), face, high * math.cos(ang) - face:cross(high) * math.sin(ang))
  -- the lever: along the pipe it's open, across it shut
  a.lever = a.lever + ((r.shut and 1 or 0) - a.lever) * math.min(1, dt * 9)
  put('rxLever', 'reactor_lever', onLid('lever'), rot(fwd, up, math.rad(-90) * a.lever), up)
  -- the hatch: open for a bite, else rattling on its hinge
  local want = a.bite and 1 or 0
  a.door = a.door + (want - a.door) * math.min(1, dt * (want > a.door and 14 or 9))
  local rattle = 0.6 * chew * math.max(0, math.sin(t * 9.5)) + 4 * shake * math.max(0, math.sin(t * 29))
  put('rxDoor', 'reactor_door', f.at('hinge'), rot(f.y, f.z, -math.rad(M.OPEN_DEG * a.door + rattle)), f.z)
  -- what's on the boil goes round behind the glass, less of it all the time
  local fish = r.stomach and r.stomach[1]
  if fish and M.has(fish.id) then
    a.spin = (a.spin or 0) + dt * (a.on and (r.shut and 2.6 or 1.5) or 0)
    local len = M.WASH_M * (1 - 0.55 * rules.progress(r))
    local out = f.x * math.cos(a.spin) + f.z * math.sin(a.spin)
    local way = f.x * -math.sin(a.spin) + f.z * math.cos(a.spin)
    local bob = 0.030 + 0.006 * math.sin(a.spin * 2.7)
    put('rxFish', 'fish_' .. fish.id, f.at('mouth') - f.y * M.WASH_IN + out * bob + way * (len * 0.5), way, out * -1, vec3(len, len, len))
  end
  if a.on then
    put('rxFire', 'reactor_fire', f.at('fire'), f.y, f.z)
    motes.steady('rxChim' .. id, 'cigarPuff', f.at('chimney'), vec3(0, 0, 1))
    if not r.shut then motes.steady('rxSteam' .. id, 'steam', f.at('spout'), f.way(shape.spoutWay)) end
    if bar >= rules.WHISTLE then motes.steady('rxWhistle' .. id, 'jet', onLid('whistle'), up) end
  elseif (r.hot or 0) > 0 then motes.steady('rxSteam' .. id, 'steam', f.at('mouth') + f.y * 0.04, vec3(0, 0, 1)) end
  if cell > 0.004 then
    put('rxCell', 'reactor_cell', f.at('cell'), f.y, f.z, vec3(1, 1, math.min(1, cell / rules.CELL)))
    put('rxLamp', 'reactor_lamp', f.at('socket'), f.y, f.z)
  end
  local say3, sw = display(r, a), shape.displayWay
  if say3 then
    local face2 = f.way(sw):normalized()
    local high2 = (f.z - face2 * f.z:dot(face2)):normalized()
    for i = 1, 3 do
      if say3[i] then put('rxDigit' .. i, 'reactor_d' .. say3[i], f.at('display') + f.x * (M.DIGIT_M * (2 - i)), face2, high2) end
    end
  end
  if jar > 0.004 then put('rxOil', 'reactor_oil', f.at('jar'), f.y, f.z, vec3(1, 1, math.min(1, jar / rules.JAR))) end
end

-- (one of the tools hands.lua draws: keep, all as there)
function M.draw(keep, all, dt)
  local cam = core_camera.getPosition()
  for id, it in pairs(all) do
    if it.kind == M.KIND then
      local f, a = frame(id), anim(id)
      local near = f ~= nil and (f.pos - cam):length() < M.SHOW_M
      bare(id, a, near)
      if near then drawOne(id, it, f, a, keep, dt or 0) end
    end
  end
  for id in pairs(anims) do if not all[id] then anims[id] = nil end end
  robot.drawCord(cx.player())
end

function M.forget() anims, lastPart = {}, nil end

function M.start() cx.hands.register(M) end

function M.stop()
  for id, a in pairs(anims) do bare(id, a, false) end
  cx.hands.unregister(M)
  anims, lastPart = {}, nil
end

return M
