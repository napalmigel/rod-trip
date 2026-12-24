-- What comes out of a car by itself: packed things don't fly about (places.lua holds them), but what lies on top in an open bed, or in a boot whose lid is up or gone,
-- goes over the side when the car lies on its roof or its side, or is stopped by a wall. One at a time, each said, each lying on the road behind: nothing goes unseen.
-- Pure (tests/test_spill.lua); outing.lua does it.
local M = {}

M.HIT_MS = 5.5              -- m/s lost within HIT_S: a crash, no hard braking (that's a tenth of it)
M.HIT_S = 0.15
M.SIDE = 0.35               -- how much of the car's up is up: less, it lies on its side or its roof ...
M.SIDE_S = 0.5              -- ... for so long
M.EVERY_S = 0.7             -- s between two things
M.MOST = { hit = 1, side = 4 }      -- things a crash throws out, and a roll

function M.new() return { t = 0, was = {}, side = 0, out = 0, wait = 0 } end

-- dt; v: { x, y, z } the car's velocity; up: the z of its up axis. Returns true when a thing goes out now.
function M.step(s, dt, v, up)
  if dt <= 0 then return false end
  s.t, s.wait = s.t + dt, math.max(0, s.wait - dt)
  s.was[#s.was + 1] = { t = s.t, v[1], v[2], v[3] }
  while s.was[1] and s.t - s.was[1].t > M.HIT_S do table.remove(s.was, 1) end
  local a = s.was[1]
  local lost = math.sqrt((v[1] - a[1]) ^ 2 + (v[2] - a[2]) ^ 2 + (v[3] - a[3]) ^ 2)
  if lost > M.HIT_MS and #s.was > 2 then
    if s.wait <= 0 then s.out = math.max(s.out, M.MOST.hit) end
    s.was = {}
  end
  s.side = up < M.SIDE and s.side + dt or 0
  if s.side >= M.SIDE_S and not s.lay then s.lay, s.out = true, M.MOST.side end
  if s.side == 0 and up > 0.7 then s.lay = nil end
  if s.out > 0 and s.wait <= 0 then
    s.out, s.wait = s.out - 1, M.EVERY_S
    return true
  end
  return false
end

-- Which of a car's things goes first: the highest in a compartment that's open (open: { boot = true ... }), with nothing on it; not a rod between the seats. Its place in the list, or nil.
function M.top(things, open)
  local best, high
  for i, t in ipairs(things) do
    if t.at and not t.at.long and t.slot and open[t.slot.c] then
      local z = t.at.z + t.at.h
      if not high or z > high then best, high = i, z end
    end
  end
  return best
end

return M
