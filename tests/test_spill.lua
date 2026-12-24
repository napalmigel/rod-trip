-- What comes out of an open bed by itself (spill.lua): a wall, a roll; not a brake, a bump or a jump.
require('stubs')
local h = require('helpers')
local spill = require('beamngFishing/spill')
local T = {}

local function drive(s, secs, v, up)
  local n = 0
  for i = 1, math.floor(secs * 60 + 0.5) do if spill.step(s, 1 / 60, { 0, v(i / 60), 0 }, up or 1) then n = n + 1 end end
  return n
end

function T.aWall()
  local s = spill.new()
  h.eq(drive(s, 3, function() return 20 end), 0)
  h.eq(drive(s, 2, function(t) return math.max(0, 20 - 10 * t) end), 0, 'the brakes, as hard as they go')
  h.eq(drive(s, 2, function() return 15 end), 1, 'thrown back by a wall') h.eq(drive(s, 2, function() return 15 end), 0)
  h.eq(drive(s, 1, function(t) return t < 0.05 and 15 - 200 * t or 5 end), 1, 'and again')
end

function T.onItsRoof()
  local s = spill.new()
  h.eq(drive(s, 0.3, function() return 5 end, -0.5), 0, 'a moment on its side')
  h.eq(drive(s, 1, function() return 5 end), 0)
  h.eq(drive(s, 20, function() return 0 end, -0.9), 4, 'four things, one after the other, and no more')
  h.eq(drive(s, 2, function() return 0 end), 0) h.eq(drive(s, 5, function() return 0 end, 0.1), 4, 'the next roll')
end

function T.theTopOne()
  local function t(z, c, long) return { at = { z = z, h = 0.2, long = long }, slot = { c = c } } end
  local l = { t(0.5, 'boot'), t(0.7, 'boot'), t(1.4, 'back'), { at = false, slot = { c = 'boot' } }, t(2, 'boot', true) }
  h.eq(spill.top(l, { boot = true }), 2) h.eq(spill.top(l, { boot = true, back = true }), 3) h.eq(spill.top(l, {}), nil)
end

return T
