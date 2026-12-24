-- The jack and its four stands (docs/trip/design.md §3): what the car stands on comes off only with it up. In your hands it is an item like any
-- tool; at a car the left mouse sets it under the sill beside you. There it is a thing you look at: the left mouse held pumps it, the car
-- rises level and the stands grow with it; E lets it down again, unless a wheel is missing, and takes it when it's down.
-- The car isn't balanced on anything: bfishShop.lua holds it where it is, as one piece, to a tenth of a millimetre. What you see under it is drawn.
local units = require('beamngFishing/trip/units')
local cars = require('beamngFishing/trip/cars')
local places = require('beamngFishing/places')
local items = require('beamngFishing/items')
local hands = require('beamngFishing/hands')
local trunk = require('beamngFishing/trunk')
local sfx = require('beamngFishing/sfx')
local visuals = require('beamngFishing/visuals')

local M = {}

M.UP = 0.28                 -- m it lifts: a wheel hangs clear of the ground
M.WORK = 0.2                -- m up, and it can be worked under
M.GROAN = '/art/sound/spring_creak2.ogg'      -- the steel under load in each stroke, and the springs as the car comes down: the game's own
M.SPRINGS = '/art/sound/spring_compress3.ogg'
M.STROKE_S = 0.85           -- s a stroke of the handle takes ...
M.STROKE_M = 0.047          -- m ... and what it lifts: up in six
M.DOWN_V = 0.07             -- m/s it comes down
M.SEE_M = 2.4               -- m it's looked at from
M.SEE_R = 0.42              -- m from it the eyes' ray may pass
M.SILL = 0.20               -- m over the ground a car's sill is, in its own frame
M.IN = 0.27                 -- m in from the car's side the jack and the stands are

local ctx, shop
local under = {}            -- vehicle id -> { x, y (its own frame), side, h = m asked for, z = m now, pump, stroke, down, rec }

------------------------------------------------------------------------------------------
-- what the rest asks

function M.height(vid) return under[vid] and under[vid].z or 0 end
function M.lifted(vid)
  local j = under[vid]
  return j ~= nil and j.z >= M.WORK and not j.down
end
function M.at(vid) return under[vid] end

------------------------------------------------------------------------------------------
-- under the car

local function extents(o)
  local bb = o:getSpawnWorldOOBB()
  local f = shop.frame(o)
  return f, places.toCar(f, bb:getCenter()), bb:getHalfExtents()
end

-- A car on its stands is so in its record too (rec.jack): saved with a wheel off and gone on with, it hangs there again and doesn't sit on its hub.
local function noted(vid)
  local rec, j = cars.of(vid), under[vid]
  if not rec then return end
  rec.jack = j and j.h > 0.02 and { side = j.side, x = j.x, y = j.y, cx = j.cx, cy = j.cy, hx = j.hx, hy = j.hy, h = j.h } or nil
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
  local item = claim(rec.at)
  if not item then rec.jack = nil return false end        -- (sold, or left somewhere: it sits down)
  local j = { side = w.side or 1, x = w.x or 0.7, y = w.y or 0, cx = w.cx or 0, cy = w.cy or 0, hx = w.hx or 0.85, hy = w.hy or 2, h = w.h or M.UP, z = w.h or M.UP, rec = item,
    coming = 1.2 }                                        -- (s till the car hangs there and the stands can be put to it)
  under[vid] = j
  cars.lift(vid, j.h)
  return true
end

-- Set under a car, at the side you stand at. True, or false and why.
function M.set(vid, rec)
  local o = be:getObjectByID(vid)
  if not o then return false, 'It is gone' end
  if under[vid] then return false, 'There is one under it already' end
  if o:getVelocity():length() > 0.3 then return false, 'It is still rolling' end
  if vec3(o:getDirectionVectorUp()).z < 0.9 then return false, 'Not on its side' end
  local f, c, h = extents(o)
  local me = places.toCar(f, core_camera.getPosition())
  local side = me[1] > c[1] and 1 or -1
  under[vid] = { side = side, x = c[1] + side * (h.x - M.IN), y = math.max(c[2] - 0.5, math.min(c[2] + 0.6, me[2])), cx = c[1], cy = c[2], hx = h.x, hy = h.y, h = 0, z = 0,
    rec = rec }
  return true
end

-- Away from under it (down already): its record is back with the player. at: where it lay.
local function away(vid, lay)
  local j = under[vid]
  under[vid] = nil
  noted(vid)
  cars.tell(vid, 'bfishShop.jack()')
  if lay and j and j.rec then
    local fwd = core_camera.getForward()
    items.spawn('jack', j.rec, lay, vec3(fwd.x, fwd.y, 0):normalized(), true)
  end
  return j
end

function M.pumpBy(vid, m)                              -- (a dev handle: up at once by so much)
  local j = under[vid]
  if not j then return end
  j.h = math.max(0, math.min(M.UP, j.h + m))
  j.down = m < 0 or nil
  noted(vid)
  cars.tell(vid, string.format('bfishShop.jack(%.3f,%.3f)', j.h, m < 0 and M.DOWN_V or 0.1))
end

function M.letDown(vid)
  local j = under[vid]
  if not j then return end
  local short = units.feet(shop.listOf(vid))
  -- (what's there and only set in: said so)
  for u, l in pairs(shop.dev.setin.on(vid)) do
    if units.byId[u].jack then shop.say('The ' .. l.rec.name:lower() .. ' is only set in: bolt it on first', 'fail') return end
  end
  if #short > 0 then
    shop.say('It would sit on its belly: ' .. table.concat(short, ', ') .. (#short > 1 and ' are off' or ' is off'), 'fail')
    return
  end
  if cars.busy(vid) then return end
  j.h, j.down, j.pump = 0, true, nil
  noted(vid)
  cars.tell(vid, string.format('bfishShop.jack(0,%.3f)', M.DOWN_V))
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
      if j.pump and j.h < M.UP - 1e-4 and not j.stray and not cars.busy(vid) then
        j.stroke = (j.stroke or 0) + dt / M.STROKE_S
        -- (the stroke's sound begins as the last one ends: its first half is the push)
        local k = j.h > 0 and j.stroke * 2 or 1
        if k < 1 then sfx.loop('jackGroan', M.GROAN, { near = true, volume = 0.26 * math.sin(math.pi * k), pitch = 1.40 + 0.15 * k }) end
        if j.stroke >= 1 then
          j.stroke = j.stroke - 1
          if shop.spend('jack', M.STROKE_S) then
            j.h = math.min(M.UP, j.h + M.STROKE_M)
            noted(vid)
            j.down = nil
            cars.tell(vid, string.format('bfishShop.jack(%.3f,%.3f)', j.h, 1.5 * M.STROKE_M / M.STROKE_S))
            sfx.play('pump', 0.9, 0.95 + 0.1 * math.random())
          else
            j.pump = nil
            shop.say('No charge left in you for it', 'fail')
          end
        end
      elseif not j.pump then j.stroke = math.max(0, (j.stroke or 0) - 2 * dt) end
      local was = j.z
      local v = j.down and M.DOWN_V or 1.5 * M.STROKE_M / M.STROKE_S
      j.z = j.z < j.h and math.min(j.h, j.z + v * dt) or math.max(j.h, j.z - v * dt)
      if j.down and j.z <= 0 then
        j.down = nil
        cars.tell(vid, 'bfishShop.jack()')               -- (on its wheels again it's free: held there still, it would not drive off)
        sfx.play('landed')
        sfx.call(M.SPRINGS, nil, 0.34, 1.35, nil, nil, 0.55)
      end
      if j.p and j.z <= 0.005 and j.h <= 0 then M.astray(vid, j, places.toCar(shop.frame(o), j.p)) end
      if math.floor(was * 100 + 0.5) ~= math.floor(j.z * 100 + 0.5) then ctx.send() end
    end
  end
end

-- The car, down on its wheels, may roll away over it: then the jack is under nothing, and once the car is clear of it, it lies there.
-- at: where the jack is now, in the car's own frame.
M.STRAY_M = 0.3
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
    if j.p then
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
  local cm = math.floor(j.z * 100 + 0.5)
  local keys = {}
  if j.h < M.UP - 1e-4 and not j.down and not carrying and not j.stray then keys[1] = { key = 'LMB', text = 'hold: pump it up' } end
  if j.z > 0.005 then keys[#keys + 1] = { key = 'E', text = 'let it down' }
  elseif not carrying then keys[#keys + 1] = { key = 'E', text = 'take it' } end
  return { name = 'Jack', detail = j.stray and 'The car has rolled off it' or cm == 0 and 'Under the sill' or string.format('%d cm up%s', cm, j.z >= M.WORK and ' · you can work under it' or ''), keys = keys,
    grab = not carrying and not j.stray and function(down) j.pump = down or nil end or nil,
    use = function()
      if j.z > 0.005 or j.h > 0 then M.letDown(vid) return end
      if carrying then return end
      local rec = away(vid).rec
      if rec then
        local p, profile = ctx.P(), require('beamngFishing/profile')
        profile.take(p, rec.key)
        profile.syncHotbar(p)                            -- (back on the slot it had)
        local n = profile.slotOf(p, 'camp', 'jack')
        if ctx.saveProfile then ctx.saveProfile() end
        shop.say('Jack and stands' .. (n and ': ' .. n or ' in your backpack'), 'tick')
      end
    end }
end

------------------------------------------------------------------------------------------
-- in your hands

M.tool = { kinds = { jack = true } }
local tool = M.tool
local over = nil            -- the car it would go under now: { id, name }
local lookIn = 0

function tool.press()
  if not over then return end
  local id, it = hands.held(tool)
  local ok, why = M.set(over.id, it.data)
  if not ok then shop.say(why, 'fail') return end
  items.remove(id)                                     -- (its record stays among what lies in the world: it comes back to the bag)
  over = nil
  sfx.play('clunk', 0.7, 0.8)
  shop.say('Under it. Hold the left mouse on it and pump')
end

function tool.update(dt, camPos, camFwd)
  if not hands.held(tool) then over = nil return end
  lookIn = lookIn - dt
  if lookIn > 0 then return end
  lookIn = 0.15
  local was = over and over.id
  local car = trunk.lookAt(camPos, camFwd, 2.3)
  over = car and not under[car.id] and not (trunk.own ~= nil and not trunk.own(car.id)) and car or nil
  if was ~= (over and over.id) then ctx.send() end
end

function tool.info()
  if over then return { name = over.name, detail = 'The jack goes under the sill, on this side' } end
  return { name = 'Jack and stands', detail = 'Take it to a car' }
end

function tool.keys(id, carrying)
  local it = items.get(id)
  if not (it and it.kind == 'jack') then return nil end
  if not carrying then return { { key = 'LMB', text = 'Pick it up' }, { key = 'E', text = 'Take' } } end
  local keys = {}
  if over then keys[1] = { key = 'LMB', text = 'set it under' } end
  local more = keys[1] ~= nil
  keys[#keys + 1] = { key = 'RMB', text = 'Put it down', extra = more }
  if ctx.st().lookCar then keys[#keys + 1] = { key = 'E', text = 'Into the car', extra = more } end
  keys[#keys + 1] = { key = 'Z', text = 'Put it away', extra = more }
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
      local top = places.toWorld(f, { j.x, j.y, M.SILL })
      if not j.p then
        j.p = ground(places.toWorld(f, { j.x, j.y, 0.1 }))
        j.out = vec3(f.x.x * j.side, f.x.y * j.side, 0):normalized()
        j.stands = {}
        for i, e in ipairs({ { 1, -0.5 }, { -1, -0.5 }, { 1, 0.5 }, { -1, 0.5 } }) do
          local at = { j.cx + e[1] * (j.hx - M.IN - 0.05), j.cy + e[2] * j.hy }
          j.stands[i] = { at = at, p = ground(places.toWorld(f, { at[1], at[2], 0.1 })) }
        end
      end
      local function put(key, model, pos, fwd, up, size)
        key = 'jack' .. key .. vid
        keep[key] = true
        visuals.place(key, model, { pos = pos, fwd = fwd, up = up or UP }, size or 1)
      end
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
      if j.z > 0.03 or j.h > 0 then
        for i, st in ipairs(j.stands) do
          local t = places.toWorld(f, { st.at[1], st.at[2], M.SILL })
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
