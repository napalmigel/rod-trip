-- Your load and your pace without the road (burden.lua): what the walker is told, and when.
require('stubs')
local h = require('helpers')
local burden = require('beamngFishing/burden')
local pockets = require('beamngFishing/pockets')
local profile = require('beamngFishing/profile')
local T = {}

local function walker()
  local w = { told = {} }
  function w:getId() return 7 end
  function w:queueLuaCommand(c) self.told[#self.told + 1] = c end
  return w
end
local function fish(kg) return { kind = 'fish', c = { id = 'wels', kg = kg } } end

function T.aLightLoadIsLeftAlone()
  local w, said = walker(), {}
  burden.forget()
  for _ = 1, 5 do burden.update(1, profile.new(), w, false, function(t) said[#said + 1] = t end) end
  h.eq(#w.told, 0) h.eq(#said, 0)
end

function T.aHeavyOneSlowsAndIsSaidOnce()
  local w, said, p = walker(), {}, profile.new()
  burden.forget()
  assert(pockets.put(p, nil, fish(95)))
  for _ = 1, 5 do burden.update(1, p, w, false, function(t) said[#said + 1] = t end) end
  h.eq(#w.told, 1, 'told once') assert(w.told[1]:find('slow%(0%.[5-7]')) h.eq(#said, 1)
  p.pack = {}
  for _ = 1, 3 do burden.update(1, p, w, false, function() end) end
  h.eq(#w.told, 2) assert(w.told[2]:find('undo'), 'its own pace again')
end

function T.onTheRoadTheRobotDoesIt()
  local w, p = walker(), profile.new()
  burden.forget()
  assert(pockets.put(p, nil, fish(95)))
  for _ = 1, 5 do burden.update(1, p, w, true, function() end) end
  h.eq(#w.told, 0)
  assert(burden.k(p) < 0.75)
end

return T
