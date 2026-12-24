-- What time it is (daytime.lua): the level's clock is looked for once, not every frame.
require('stubs')
local h = require('helpers')
local daytime = require('beamngFishing/daytime')
local T = {}

function T.the_clock_is_found_once()
  local was = { getObjectByClass, rawget(_G, 'scenetree'), os.clockhp }
  local looked, t, clock = 0, 100, { time = 0.25, getId = function() return 7 end }
  local tree = { [7] = clock }
  getObjectByClass = function() looked = looked + 1 return tree[7] or tree[8] end
  scenetree = { findObjectById = function(id) return tree[id] end }
  os.clockhp = function() return t end
  daytime.forget()
  local ok, e = pcall(function()
    for _ = 1, 50 do h.near(daytime.hour(), 18, 1e-9) end h.eq(looked, 1)
    clock.time = 0.5 h.near(daytime.hour(), 0, 1e-9, 'it goes on') h.eq(looked, 1)
    -- the planet puts another in its place; and its old number goes to something else
    tree[7], tree[8] = {}, { time = 0, getId = function() return 8 end }
    getObjectByClass = function() looked = looked + 1 return tree[8] end
    h.near(daytime.hour(), 12, 1e-9) h.eq(looked, 2) daytime.hour() h.eq(looked, 2)
    -- a level without one: not looked through every frame either
    tree[8] = nil
    h.eq(daytime.hour(), nil) h.eq(daytime.hour(), nil) h.eq(looked, 3)
    t = t + daytime.AGAIN_S + 1 h.eq(daytime.hour(), nil) h.eq(looked, 4)
  end)
  getObjectByClass, scenetree, os.clockhp = was[1], was[2], was[3]
  daytime.forget()
  assert(ok, e)
end

return T
