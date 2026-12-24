-- "Morning. You push." (docs/trip/design.md §1): a car that won't start is leaned on. With empty hands at its back or its front, the left mouse held: the
-- handbrake off, out of gear, it rolls away from you as long as you walk along. Get in while it rolls and turn the key: it catches without a battery
-- (lua/vehicle/extensions/bfishFluids.lua: push, and the bump start). Downhill the first shove is enough. fluids.lua sets it up.
local trunk = require('beamngFishing/trunk')

local M = {}

M.FORCE_N = 1100            -- N you lean with (a machine of a hundred kilos): a small car walks along in 3 s, a van hardly
M.TOP_MS = 2.4              -- m/s: faster than this you only run after it
M.REACH = 1.5               -- m from the eyes to its end
M.KEEP = 2.3                -- m: farther behind than this it has rolled away from you
M.TELL_S = 0.1              -- s between the words to the car
M.STILL_MS = 3.5            -- m/s: a car faster than this isn't one to lean on

local cx, tell, nameOf, fluids
local on = nil              -- { car, way (vec3, level), t, told }

function M.setup(c, t, n, f) cx, tell, nameOf, fluids = c, t, n, f end

-- The end of a car a ray meets first within m: the way it would roll (level, away from you), or nil. box: { centre, axes = { x, y, z }, half = { x, y, z } } (y: along it).
function M.endOf(box, from, way, m)
  local d, t0, t1, face = from - box.centre, 0, m, nil
  for i = 1, 3 do
    local s, v, half = d:dot(box.axes[i]), way:dot(box.axes[i]), box.half[i]
    if math.abs(v) < 1e-6 then
      if math.abs(s) > half then return nil end
    else
      local a, b = (-half - s) / v, (half - s) / v
      if a > b then a, b = b, a end
      if a > t0 then t0, face = a, i end
      t1 = math.min(t1, b)
      if t0 > t1 then return nil end
    end
  end
  if face ~= 2 then return nil end
  local y = box.axes[2] * (d:dot(box.axes[2]) > 0 and -1 or 1)
  y = vec3(y.x, y.y, 0)
  return y:length() > 0.5 and y:normalized() or nil, t0
end

local function boxOf(o)
  local bb = o:getSpawnWorldOOBB()
  local h = bb:getHalfExtents()
  return { centre = vec3(bb:getCenter()), axes = { vec3(bb:getAxis(0)), vec3(bb:getAxis(1)), vec3(bb:getAxis(2)) }, half = { h.x, h.y, h.z } }
end

-- What can be pushed there: { car, way }, or nil. id: that car only.
function M.at(camPos, camFwd, id)
  for _, c in ipairs(trunk.near(camPos, M.REACH)) do
    local o = (not id or c.id == id) and be:getObjectByID(c.id)
    local d = fluids.dev.cars()[c.id]
    if o and not (trunk.own and not trunk.own(c.id)) and not (d and d.engine and d.engine.running) and o:getVelocity():length() < M.STILL_MS then
      local way = M.endOf(boxOf(o), camPos, camFwd, M.REACH)
      if way then return { car = c.id, way = way } end
    end
  end
end

local function lean(a, down)
  if not down then on = nil return end
  on = { car = a.car, way = a.way, t = 0, told = 1 }
  cx.send()
end

-- (on a card that has another use for E already: the key and what it does)
function M.add(s, a)
  s.keys[#s.keys + 1] = { key = 'LMB', text = on and 'keep holding, walk along' or 'hold: push it', extra = true }
  s.grab = function(down) lean(a, down) end
  return s
end

M.looker = { order = 60 }
function M.looker.look(camPos, camFwd, carrying)
  if not (cx and cx.active()) or carrying or fluids.lids.handle() then return nil end
  local a = M.at(camPos, camFwd)
  if not a and on then a = on end
  return a and M.add({ name = nameOf(a.car), keys = {} }, a) or nil
end

function M.update(dt, camPos)
  if not on then return end
  local o = be:getObjectByID(on.car)
  if not o or dt <= 0 then if not o then on = nil end return end
  local box = boxOf(o)
  local behind = (box.centre - camPos):dot(on.way) - box.half[2]
  if behind > M.KEEP or behind < -0.6 then on = nil cx.send() return end
  on.t, on.told = on.t + dt, on.told + dt
  local robot = cx.area('robot')
  if robot and robot.spend and robot.spend('jack', dt) == false then on = nil cx.banner('You have nothing left to push with', 'fail') return end
  if on.told >= M.TELL_S then
    on.told = 0
    tell(on.car, string.format('bfishFluids.push(%.3f,%.3f,%.0f,%.1f)', on.way.x, on.way.y, M.FORCE_N, M.TOP_MS))
  end
  local d = fluids.dev.cars()[on.car]
  if on.t > 1.5 and d and d.battery ~= nil and (not d.battery or d.battery < 0.15) then
    fluids.once('push', 'It rolls. Get in (F) and turn the key (V) while it does: rolling, it starts without a battery.')
  end
end

function M.pushing() return on end
function M.forget() on = nil end

return M
