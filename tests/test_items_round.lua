-- A carried thing goes round you, not through you, when you turn about (items.lua's round).
require('stubs')
local h = require('helpers')
local items = require('beamngFishing/items')
local T = {}

function T.roundYou()
  h.eq(items.round(0, 1.2, 0.3, 1.15), nil, 'a little turn: straight there')
  h.eq(items.round(0, 0, 0, 1), nil, 'in you already')
  -- turned right about: it never comes nearer than it's held, and gets there
  local x, y = 0.01, 1.2
  local steps, near = 0, 9
  while steps < 200 do
    local ax, ay = items.round(x, y, 0, -1.2)
    ax, ay = ax or 0, ay or -1.2
    x, y = x + (ax - x) * 0.15, y + (ay - y) * 0.15
    near, steps = math.min(near, math.sqrt(x * x + y * y)), steps + 1
    if math.abs(x) < 0.02 and math.abs(y + 1.2) < 0.02 then break end
  end
  assert(steps < 60, 'there after ' .. steps)
  assert(near > 1.0, 'nearest ' .. near)
end

return T
