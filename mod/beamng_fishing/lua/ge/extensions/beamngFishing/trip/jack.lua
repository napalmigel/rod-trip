-- The jack and its four stands (docs/trip/design.md §3): what the car stands on comes off only with it up. In your hands it is an item like any
-- tool; at a car the left mouse sets it under the sill beside you. There it is a thing you look at: the left mouse held pumps it, the car
-- rises level and the stands grow with it; E lets it down again and takes it when it's down. A car with a wheel or an axle missing comes down
-- onto blocks of wood (there is one jack, and a car without
-- wheels held it fast): as high as it would stand on its wheels, nothing of it touches the ground, nothing bends. It's held there without the jack,
-- which goes under it again any time. One that lies on its belly is lifted by so much more.
-- The car isn't balanced on anything: bfishShop.lua holds it where it is, as one piece, to a tenth of a millimetre. What you see under it is drawn.
local units = require('beamngFishing/trip/units')
local cars = require('beamngFishing/trip/cars')
local places = require('beamngFishing/places')
local items = require('beamngFishing/items')
local hands = require('beamngFishing/hands')
local trunk = require('beamngFishing/trunk')
local sfx = require('beamngFishing/sfx')
local visuals = require('beamngFishing/visuals')
local grip = require('beamngFishing/grip')

local M = {}

M.UP = 0.28                 -- m it lifts: a wheel hangs clear of the ground
M.WORK = 0.2                -- m up, and it can be worked under
M.ON = 0.02                 -- m over that a car on its blocks is held: bfishShop.lua carries all of it from there on
M.BELLY = { 0.04, 0.4 }     -- m a car without wheels lies lower than it would stand: less isn't lying on its belly; and the most that's made up for
M.GROAN = '/art/sound/spring_creak2.ogg'      -- the steel under load in each stroke, and the springs as the car comes down: the game's own
M.SPRINGS = '/art/sound/spring_compress3.ogg'
M.STROKE_S = 0.85           -- s a stroke of the handle takes ...
M.STROKE_M = 0.047          -- m ... and what it lifts: up in six
M.DOWN_V = 0.07             -- m/s it comes down
M.SEE_M = 2.4               -- m it's looked at from
M.SEE_R = 0.42              -- m from it the eyes' ray may pass
M.SILL = 0.20               -- m over the ground a car's sill is, in its own frame
M.IN = 0.27                 -- m in from the car's side the jack and the stands are

-- Where a car can be stood on something: at each of its four corners the lowest of its shell's nodes (a frame's rail, a sill), about half way to its ends. nodes: { { x, y, z } ... } (its
-- own frame), c: its middle, h: half its size. { { x, y, z } ... }: left and right in front, left and right behind; without a node there, its side as wide as it is. Pure.
function M.corners(nodes, c, h)
  local out = {}
  for _, e in ipairs({ { 1, -1 }, { -1, -1 }, { 1, 1 }, { -1, 1 } }) do
    local best, bestS
    for _, n in ipairs(nodes) do
      local x, y = (n[1] - c[1]) * e[1], (n[2] - c[2]) * e[2]
      if x > 0.22 * h[1] and y > 0.25 * h[2] and y < 0.75 * h[2] then
        local s = n[3] + 0.12 * math.abs(y - 0.5 * h[2])
        if not bestS or s < bestS then best, bestS = n, s end
      end
    end
    out[#out + 1] = best and { best[1], best[2], best[3] } or { c[1] + e[1] * (h[1] - M.IN - 0.05), c[2] + e[2] * 0.5 * h[2], M.SILL }
  end
  return out
end
-- ... and where the jack takes it, on one side (1: left, -1): the outermost of the low ones near y. { x, z }
function M.sill(nodes, c, h, side, y)
  local low, best = math.huge, nil
  for _, n in ipairs(nodes) do if (n[1] - c[1]) * side > 0.22 * h[1] and math.abs(n[2] - y) < 0.7 then low = math.min(low, n[3]) end end
  for _, n in ipairs(nodes) do
    local x = (n[1] - c[1]) * side
    if x > 0.22 * h[1] and math.abs(n[2] - y) < 0.7 and n[3] < low + 0.1 and (not best or x > best[1]) then best = { x, n[3] } end
  end
  if best then return c[1] + side * math.max(0.3, best[1] - 0.04), best[2] end
  return c[1] + side * (h[1] - M.IN), M.SILL
end
-- How many blocks one on the other for so many m, and how high each: { n, m }. Pure.
M.BLOCK_M = 0.2
function M.stack(m) local n = math.max(1, math.floor(m / M.BLOCK_M + 0.5)) return n, math.max(0.03, m) / n end

local ctx, shop
local under = {}            -- vehicle id -> { x, y (its own frame), side, h = m asked for, z = m now, pump, stroke, down, rec (the jack's; nil: it isn't there), base = m it lay too low,
                            --   blocks = on its blocks, want = to be let down as soon as the car can be asked }

------------------------------------------------------------------------------------------
-- what the rest asks

function M.height(vid) return under[vid] and under[vid].z or 0 end
function M.lifted(vid)
  local j = under[vid]
  return j ~= nil and j.z >= M.WORK + (j.base or 0) and not j.down
end
-- The rules (pure). How far it can be pumped up; at rest: down, or on its blocks; and where E lets it down to (short: a wheel or an axle is missing): m, on its blocks?
function M.most(j) return M.UP + (j.base or 0) end
function M.rests(j) return j.blocks == true and j.h <= (j.base or 0) + M.ON + 1e-6 or j.z <= 0.005 and j.h <= 0 end
function M.downTo(j, short)
  local base = j.base or 0
  if j.z < base - 0.005 then return 0, false end         -- (still lying lower than it would stand: back on its belly)
  return short and base + M.ON or base, short == true
end
function M.at(vid) return under[vid] end

------------------------------------------------------------------------------------------
-- under the car

local function extents(o)
  local bb = o:getSpawnWorldOOBB()
  local f = shop.frame(o)
  return f, places.toCar(f, bb:getCenter()), bb:getHalfExtents()
end

-- The nodes of its shell, as it was built.
local function shell(vid)
  local v = core_vehicle_manager and core_vehicle_manager.getVehicleData(vid)
  local d, out = v and v.vdata, {}
  local ref = d and d.refNodes and d.refNodes[0]
  local home = ref and d.nodes[ref.ref] and d.nodes[ref.ref].partOrigin
  for _, n in pairs(home and d.nodes or {}) do
    if n.partOrigin == home and not n.wheelID and n.pos then out[#out + 1] = { n.pos.x, n.pos.y, n.pos.z } end
  end
  return out
end

-- A car on its stands is so in its record too (rec.jack): saved with a wheel off and gone on with, it hangs there again and doesn't sit on its hub.
local function noted(vid)
  local rec, j = cars.of(vid), under[vid]
  if not rec then return end
  rec.jack = j and (j.h > 0.02 or j.blocks) and { side = j.side, x = j.x, y = j.y, cx = j.cx, cy = j.cy, hx = j.hx, hy = j.hy, h = j.h, base = j.base, blocks = j.blocks, bare = j.rec == nil or nil } or nil
  if ctx.touch then ctx.touch() end
end

-- The jack it hung on: the one that lies beside it since the car was put away, or else out of your bag. There is only ever the one.
local function claim(at)
  for id, it in pairs(items.all()) do
    local f = it.kind == 'jack' and id ~= items.carried() and items.frame(id)
    if f and (f.centre.x - at.x) ^ 2 + (f.centre.y - at.y) ^ 2 < M.BESIDE_M ^ 2 then
      items.remove(id)
      return it.data
    end
  end
  return (require('beamngFishing/camp').setDown(ctx.P(), 'jack'))
end

-- A car of yours is in the world again: up, if it was (cars.lua emits carOn).
M.BESIDE_M = 5
function M.back(vid, rec)
  local w = rec and rec.jack
  if type(w) ~= 'table' or not rec.at then return false end
  local item = not w.bare and claim(rec.at) or nil
  local blocks = w.blocks
  if not item and not blocks then
    -- (sold, or left somewhere: it sits down, or on blocks)
    local ok, short = pcall(function() return #units.feet(shop.listOf(vid)) > 0 end)
    if not (ok and short) then rec.jack = nil return false end
    blocks, w.h = true, (w.base or 0) + M.ON
  end
  local j = { base = w.base, blocks = blocks or nil,
    side = w.side or 1, x = w.x or 0.7, y = w.y or 0, cx = w.cx or 0, cy = w.cy or 0, hx = w.hx or 0.85, hy = w.hy or 2, h = w.h or M.UP, z = w.h or M.UP, rec = item,
    coming = 1.2 }                                        -- (s till the car hangs there and the stands can be put to it)
  under[vid] = j
  cars.lift(vid, j.h)
  return true
end

-- Set under a car, at the side you stand at. True, or false and why.
function M.set(vid, rec)
  local o = be:getObjectByID(vid)
  if not o then return false, 'Not there any more' end
  local on = under[vid]
  if on and on.rec then return false, 'Already on a jack' end
  if o:getVelocity():length() > 0.3 then return false, 'Car still rolling' end
  if vec3(o:getDirectionVectorUp()).z < 0.9 then return false, 'Car not on its wheels' end
  local f, c, h = extents(o)
  local me = places.toCar(f, core_camera.getPosition())
  local side = me[1] > c[1] and 1 or -1
  local x, y = c[1] + side * (h.x - M.IN), math.max(c[2] - 0.5, math.min(c[2] + 0.6, me[2]))
  if on then                                             -- (it stands on its blocks)
    on.side, on.x, on.y, on.rec, on.p = side, x, y, rec, nil
    noted(vid)
    return true
  end
  under[vid] = { side = side, x = x, y = y, cx = c[1], cy = c[2], hx = h.x, hy = h.y, h = 0, z = 0, base = M.lower(vid, f, c), rec = rec }
  return true
end

-- How much lower than on its wheels a car lies that has none (its frame's floor is the ground it was built on), in m; nil: it doesn't.
function M.lower(vid, f, c)
  if #units.feet(shop.listOf(vid)) == 0 then return nil end
  local q = places.toWorld(f, { c[1], c[2], 0 })
  local g = be:getSurfaceHeightBelow(vec3(q.x, q.y, q.z + 1.2))
  local d = g and g > -1e5 and g - q.z or 0
  return d > M.BELLY[1] and math.min(M.BELLY[2], d) or nil
end

-- Away from under it (down already): its record is back with the player. at: where it lay.
local function away(vid, lay)
  local j = under[vid]
  if j and j.blocks then                                 -- (the car stays where it is, on its blocks)
    local rec = j.rec
    j.rec, j.pump = nil, nil
    noted(vid)
    return { rec = rec }
  end
  under[vid] = nil
  noted(vid)
  cars.tell(vid, 'bfishShop.jack()')
  if lay and j and j.rec then
    local fwd = core_camera.getForward()
    items.spawn('jack', j.rec, lay, vec3(fwd.x, fwd.y, 0):normalized(), true)
  end
  return j
end

-- The jack out from under it: its record, or nil: there's none.
function M.take(vid) local j = away(vid) return j and j.rec end

function M.pumpBy(vid, m)                              -- (a dev handle: up at once by so much)
  local j = under[vid]
  if not j then return end
  j.h = math.max(0, math.min(M.most(j), j.h + m))
  j.down = m < 0 or nil
  if j.h > (j.base or 0) + M.ON then j.blocks = nil end
  noted(vid)
  cars.tell(vid, string.format('bfishShop.jack(%.3f,%.3f)', j.h, m < 0 and M.DOWN_V or 0.1))
end

function M.letDown(vid)
  local j = under[vid]
  if not j then return end
  -- (it's being made anew, or read, this moment: right after)
  if cars.busy(vid) then j.want = true return end
  j.want = nil
  local on
  j.h, on = M.downTo(j, #units.feet(shop.listOf(vid)) > 0)
  j.down, j.pump, j.onto = true, nil, on or nil
  noted(vid)
  cars.tell(vid, string.format('bfishShop.jack(%.3f,%.3f)', j.h, M.DOWN_V))
  sfx.play('hiss')
end

function M.update(dt)
  for vid, j in pairs(under) do
    local o = be:getObjectByID(vid)
    if not o then M.gone(vid)
    elseif j.coming then
      j.coming = j.coming - dt
      if j.coming <= 0 and not cars.busy(vid) then j.coming, j.p = nil, nil end
    else
      if j.want then M.letDown(vid) end
      if j.pump and j.h < M.most(j) - 1e-4 and not j.stray and not cars.busy(vid) then
        j.stroke = (j.stroke or 0) + dt / M.STROKE_S
        -- (the stroke's sound begins as the last one ends: its first half is the push)
        local k = j.h > 0 and j.stroke * 2 or 1
        if k < 1 then sfx.loop('jackGroan', M.GROAN, { near = true, volume = 0.26 * math.sin(math.pi * k), pitch = 1.40 + 0.15 * k }) end
        if j.stroke >= 1 then
          j.stroke = j.stroke - 1
          if shop.spend('jack', M.STROKE_S) then
            j.h = math.min(M.most(j), j.h + M.STROKE_M)
            j.down, j.onto, j.blocks = nil, nil, nil
            noted(vid)
            cars.tell(vid, string.format('bfishShop.jack(%.3f,%.3f)', j.h, 1.5 * M.STROKE_M / M.STROKE_S))
            sfx.play('pump', 0.9, 0.95 + 0.1 * math.random())
          else
            j.pump = nil
            shop.say('Charge too low', 'fail')
          end
        end
      elseif not j.pump then j.stroke = math.max(0, (j.stroke or 0) - 2 * dt) end
      local was = j.z
      local v = j.down and M.DOWN_V or 1.5 * M.STROKE_M / M.STROKE_S
      j.z = j.z < j.h and math.min(j.h, j.z + v * dt) or math.max(j.h, j.z - v * dt)
      if j.down and j.z <= j.h then
        j.down = nil
        if j.onto then                                   -- (on its blocks: held there, with the jack or without)
          j.onto, j.blocks = nil, true
          noted(vid)
          sfx.play('thud')
        else
          j.h, j.z, j.base = 0, 0, nil
          noted(vid)
          cars.tell(vid, 'bfishShop.jack()')             -- (on its wheels again it's free: held there still, it would not drive off)
          sfx.play('landed')
          sfx.call(M.SPRINGS, nil, 0.34, 1.35, nil, nil, 0.55)
        end
        ctx.send()
      end
      if j.p and j.z <= 0.005 and j.h <= 0 then M.astray(vid, j, places.toCar(shop.frame(o), j.p)) end
      -- (put somewhere else as it stands, towed: what's under it goes along)
      if j.p and j.h > 0 and j.z > 0.005 then
        local at = places.toCar(shop.frame(o), j.p)
        if (at[1] - j.x) ^ 2 + (at[2] - j.y) ^ 2 > M.MOVED_M ^ 2 then j.p = nil end
      end
      if math.floor(was * 100 + 0.5) ~= math.floor(j.z * 100 + 0.5) then ctx.send() end
    end
  end
end

-- The car, down on its wheels, may roll away over it: then the jack is under nothing, and once the car is clear of it, it lies there.
-- at: where the jack is now, in the car's own frame.
M.STRAY_M = 0.3
M.MOVED_M = 1.5
function M.astray(vid, j, at)
  j.stray = (at[1] - j.x) ^ 2 + (at[2] - j.y) ^ 2 > M.STRAY_M ^ 2
  if j.stray and (math.abs(at[1] - j.cx) > j.hx + 0.4 or math.abs(at[2] - j.cy) > j.hy + 0.4) then M.gone(vid) end
end

-- The world has another origin (BeamNG.Earth): what's drawn is looked up anew, under the car.
function M.rebased() for _, j in pairs(under) do j.p = nil end end

-- Its car went (drove off, or was deleted): the jack lies where it stood.
function M.gone(vid)
  local j = under[vid]
  under[vid] = nil
  if j and j.p and j.rec then items.spawn('jack', j.rec, j.p + vec3(0, 0, 0.3), vec3(0, 1, 0), true) end
end

------------------------------------------------------------------------------------------
-- looked at, where it stands

M.looker = { order = 20 }

local function near(camPos, camFwd)
  local best, bestD
  for vid, j in pairs(under) do
    if j.p and j.rec then
      for _, q in ipairs({ j.p + vec3(0, 0, 0.15), j.p + j.out * 0.45 + vec3(0, 0, 0.3) }) do     -- (its head, its handle)
        local d = q - camPos
        local t = d:dot(camFwd)
        local miss = (d - camFwd * t):length()
        if t > 0.2 and t < M.SEE_M and miss < M.SEE_R and (not bestD or miss < bestD) then best, bestD = vid, miss end
      end
    end
  end
  return best
end

function M.looker.look(camPos, camFwd, carrying)
  if not next(under) then return nil end
  local vid = near(camPos, camFwd)
  local it = carrying and items.get(carrying)
  if not vid or (it and it.kind ~= 'unbolter') then return nil end
  local j = under[vid]
  local cm = math.floor((j.z - (j.blocks and M.ON + (j.base or 0) or 0)) * 100 + 0.5)
  local rests = M.rests(j)
  local keys = {}
  if j.h < M.most(j) - 1e-4 and not j.down and not carrying and not j.stray then keys[1] = { key = 'LMB', text = 'Hold: pump up' } end
  if not rests then keys[#keys + 1] = not (j.down or j.want) and { key = 'E', text = 'Lower' } or nil
  elseif not carrying then keys[#keys + 1] = { key = 'E', text = 'Put away' } end
  return { name = 'Jack', detail = j.stray and 'Car rolled off' or j.blocks and rests and 'On blocks' or cm == 0 and 'Under the car' or string.format('%d cm up%s', cm, M.lifted(vid) and ' · high enough to work' or ''), keys = keys,
    grab = not carrying and not j.stray and function(down) j.pump = down or nil end or nil,
    use = function()
      if not M.rests(j) then if not j.down then M.letDown(vid) end return end
      if carrying then return end
      local rec = M.take(vid)
      if rec then
        local p, profile = ctx.P(), require('beamngFishing/profile')
        profile.take(p, rec.key)
        profile.syncHotbar(p)                            -- (back on the slot it had)
        local n = profile.slotOf(p, 'camp', 'jack')
        if ctx.saveProfile then ctx.saveProfile() end
        shop.say('Jack and stands' .. (n and ': slot ' .. n or ' in the backpack'), 'tick')
      end
    end }
end

------------------------------------------------------------------------------------------
-- in your hands

M.tool = { kinds = { jack = true }, carry = true }     -- (put down and thrown as any thing; the click that lets go of it at a car sets it under)
local tool = M.tool
local over = nil            -- the car it would go under now: { id, name }
local lookIn = 0

function tool.press()
  if not over then return false end
  local id, it = hands.held(tool)
  local ok, why = M.set(over.id, it.data)
  if not ok then shop.say(why, 'fail') return end
  items.remove(id)                                     -- (its record stays among what lies in the world: it comes back to the bag)
  over = nil
  sfx.play('clunk', 0.7, 0.8)
  shop.say('Jack in place · hold the left mouse on it to pump')
end

function tool.update(dt, camPos, camFwd)
  if not hands.held(tool) then over = nil return end
  lookIn = lookIn - dt
  if lookIn > 0 then return end
  lookIn = 0.15
  local was = over and over.id
  local car = trunk.lookAt(camPos, camFwd, 2.3)
  over = car and not (under[car.id] and under[car.id].rec) and not (trunk.own ~= nil and not trunk.own(car.id)) and car or nil
  if was ~= (over and over.id) then ctx.send() end
end

function tool.info()
  if over then return { name = over.name, detail = 'Jack goes under this side' } end
  return { name = 'Jack and stands', detail = 'Use at a car' }
end

function tool.keys(id, carrying)
  local it = items.get(id)
  if not (it and it.kind == 'jack') then return nil end
  if not carrying then return grip.lying() end
  local keys = {}
  if over then keys[1] = { key = 'LMB', text = 'Place jack' } end
  local more = keys[1] ~= nil
  if ctx.st().lookCar then keys[#keys + 1] = { key = 'E', text = 'Put in car', extra = more } end
  return keys
end

function tool.hud(s) if hands.held(tool) then s.tool = {} end end
function tool.forget() over = nil end

------------------------------------------------------------------------------------------
-- drawn: the jack at the sill, its arm as high as the car, its handle going up and down; the stands

local UP = vec3(0, 0, 1)
function tool.draw(keep)
  for vid, j in pairs(under) do
    local o = be:getObjectByID(vid)
    if o and not j.coming then
      local f = shop.frame(o)
      local function ground(q)
        local g = be:getSurfaceHeightBelow(vec3(q.x, q.y, q.z + 0.4))
        return g and g > -1e5 and vec3(q.x, q.y, g) or q
      end
      -- (the ground under them is asked once: they stand still)
      if not j.p then
        local nodes, c, h = shell(vid), { j.cx, j.cy }, { j.hx, j.hy }
        j.x, j.top = M.sill(nodes, c, h, j.side, j.y)
        j.p = ground(places.toWorld(f, { j.x, j.y, 0.1 }))
        j.out = vec3(f.x.x * j.side, f.x.y * j.side, 0):normalized()
        j.stands = {}
        for i, at in ipairs(M.corners(nodes, c, h)) do j.stands[i] = { at = at, p = ground(places.toWorld(f, { at[1], at[2], 0.1 })) } end
      end
      local top = places.toWorld(f, { j.x, j.y, j.top or M.SILL })
      local function put(key, model, pos, fwd, up, size)
        key = 'jack' .. key .. vid
        keep[key] = true
        visuals.place(key, model, { pos = pos, fwd = fwd, up = up or UP }, size or 1)
      end
      if j.blocks then
        for i, st in ipairs(j.stands) do
          local t, way = places.toWorld(f, st.at), vec3(f.y.x, f.y.y, 0):normalized()
          local n, m = M.stack(t.z - st.p.z)
          for k = 1, n do put('Block' .. i .. '_' .. k, 'stand_blocks', st.p + UP * ((k - 1) * m), k % 2 == 1 and way or way:cross(UP), UP, vec3(1, 1, m / M.BLOCK_M)) end
        end
      end
      if j.rec then
      put('Body', 'jack_body', j.p, j.out)
      local rise = math.max(0.04, top.z - j.p.z)
      put('Head', 'jack_head', vec3(j.p.x, j.p.y, j.p.z + rise), j.out)
      -- (the arm from its hinge at the back to the head)
      local hinge = j.p + j.out * 0.36 + UP * 0.10
      local way = vec3(j.p.x, j.p.y, j.p.z + rise - 0.02) - hinge
      local len = way:length()
      put('Arm', 'jack_arm', hinge, way / len, UP, vec3(1, len / 0.36, 1))
      local s = j.stroke or 0
      local a = 0.55 + 0.45 * math.sin(math.pi * math.min(1, s)) * (j.pump and 1 or 0.3)
      put('Handle', 'jack_handle', j.p + j.out * 0.40 + UP * 0.13, (j.out * math.cos(a) + UP * math.sin(a)):normalized(), (UP * math.cos(a) - j.out * math.sin(a)):normalized())
      end
      if j.rec and not j.blocks and (j.z > 0.03 or j.h > 0) then
        for i, st in ipairs(j.stands) do
          local t = places.toWorld(f, st.at)
          put('Stand' .. i, 'stand_base', st.p, j.out)
          put('Post' .. i, 'stand_post', vec3(st.p.x, st.p.y, math.max(st.p.z + 0.20, t.z)), j.out)
        end
      end
    end
  end
end

------------------------------------------------------------------------------------------

function M.setup(c, w) ctx, shop = c, w end
function M.start() under = {} end
function M.stop()
  for vid in pairs(under) do cars.tell(vid, 'bfishShop.jack()') end
  under, over = {}, nil
end

return M
