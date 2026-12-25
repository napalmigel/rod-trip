-- In the car you drive on the road, for beamngFishing/trip/wayout.lua: does it make any way? Every so often it tells how fast its fastest wheel turns (m/s at the
-- tread) and how much deeper than usual a wheel is in the ground (m), when that's news: beamngFishing_core.tripSays('career', id, { way = { wheel =, sunk = } }).
local M = {}

M.TELL_S = 0.5              -- s between two looks
M.STEP = 1                  -- m/s, and ...
M.DEEP = 0.04               -- ... m: less of a change is no news

M.USUAL_S = 6               -- s in which what's usual is learned: a tyre stands squeezed, 7 cm on a Moonhawk
M.ODD = 0.06                -- m deeper than usual: that's not learned from

M.ROUND = 0.45              -- m to each side of a wheel's hub the ground is asked as well

local left, wheel, sunk, usual = 0, nil, 0, nil        -- (wheel nil: nothing told yet, the first word goes out whatever it is)
local last = nil                                       -- m at the look before: a landing squeezes a tyre for a moment, the ground keeps it

-- m its middle is over the ground when a wheel rests on it, of radius r and width w; lean: how far its axle points up (0: it stands, 1: it lies flat, as on a car on its side).
function M.rests(r, w, lean)
  lean = math.min(1, math.abs(lean))
  return r * math.sqrt(1 - lean * lean) + (w or 0) / 2 * lean
end

-- The ground a wheel is in is ground all round it: of its heights under the hub and on four sides the last but one. (A thin wall it leans over is under three of them, a kerb it stands in under four.)
function M.ground(heights)
  if #heights < 5 then return nil end
  table.sort(heights)
  return heights[2]
end

-- m the deepest wheel is in the ground: its hub nearer to the ground's top than its tyre is high. (A flat one is as low as its rim.)
local function deep()
  local most, base = 0, obj:getPosition()
  local f = obj:getDirectionVector()
  local k = M.ROUND / math.max(1e-3, math.sqrt(f.x * f.x + f.y * f.y))
  local fx, fy = f.x * k, f.y * k
  for _, w in pairs(wheels.wheels or {}) do
    if w.node1 and w.node2 and not w.isBroken then
      local a, b = obj:getNodePosition(w.node1), obj:getNodePosition(w.node2)
      local long = math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2 + (a.z - b.z) ^ 2)
      local x, y, z = base.x + (a.x + b.x) / 2, base.y + (a.y + b.y) / 2, base.z + (a.z + b.z) / 2
      local hs = {}
      for _, o in ipairs({ { 0, 0 }, { fx, fy }, { -fx, -fy }, { fy, -fx }, { -fy, fx } }) do
        local g = obj:getSurfaceHeightBelow(vec3(x + o[1], y + o[2], z + 1))
        if g and g > -1e5 then hs[#hs + 1] = g end
      end
      local g = M.ground(hs)
      local r = w.isTireDeflated and (tonumber(w.hubRadius) or w.radius * 0.6) or w.radius
      if g then most = math.max(most, g + M.rests(r, w.tireWidth, long > 1e-3 and (a.z - b.z) / long or 0) - z) end
    end
  end
  return most < 1.5 and most or 0
end

function M.updateGFX(dt)
  left = left - dt
  if left > 0 then return end
  left = M.TELL_S
  local v = 0
  for _, w in pairs(wheels.wheels or {}) do if not w.isBroken then v = math.max(v, math.abs((w.angularVelocity or 0) * (w.radius or 0.3))) end end
  local now = deep()
  local d = math.min(now, last or now)
  last = now
  if not usual then usual = d elseif d - usual < M.ODD then usual = usual + (d - usual) * M.TELL_S / M.USUAL_S end
  d = math.max(0, d - usual)
  if wheel and math.abs(v - wheel) < M.STEP and math.abs(d - sunk) < M.DEEP then return end
  wheel, sunk = v, d
  obj:queueGameEngineLua(string.format("if beamngFishing_core then beamngFishing_core.tripSays('career',%d,{way={wheel=%.1f,sunk=%.3f}}) end", obj:getId(), v, d))
end

function M.onReset() left, wheel, sunk, usual, last = 0, nil, 0, nil, nil end

return M
