-- The last look at the road (trip/lastlook.lua): when a picture of it is made, and that it lets go of its view whatever happens.
require('stubs')
local h = require('helpers')
local look = require('beamngFishing/trip/lastlook')
local T = {}

function T.howOften()
  h.eq(look.due(5, nil, false), true) h.eq(look.due(40, 5, false), false) h.eq(look.due(66, 5, false), true) h.eq(look.due(66, nil, true), false, 'it took too long here')
end

function T.aPictureAndNothingLeftBehind()
  look.forget()
  h.eq(look.ask('x.jpg'), false, 'no views here')
  local clock, open, shots, cost = 100, 0, {}, 0.009
  local clockhp, cam = os.clockhp, core_camera
  os.clockhp = function() return clock end
  QuatF = function() return { getMatrix = function() return { setPosition = function() end } end } end
  Point2I, RectI, Frustum = function() return 1 end, function() return 1 end, { construct = function() return 1 end }
  core_camera = { getPosition = function() return vec3(0, 0, 0) end, getQuat = function() return { x = 0, y = 0, z = 0, w = 1 } end, getFovDeg = function() return 60 end }
  local view = { saveToDisk = function(_, p) shots[#shots + 1] = p clock = clock + cost end }
  RenderViewManagerInstance = { getOrCreateView = function() open = open + 1 return view end, getView = function() end, destroyView = function() open = open - 1 end }
  h.eq(look.ask('x.jpg'), true) h.eq(look.ask('x.jpg'), false, 'one at a time')
  for _ = 1, 10 do look.update(false) end
  h.eq(#shots, 1) h.eq(shots[1], 'x.jpg') h.eq(open, 0) h.eq(look.ask('x.jpg'), false, 'just now')
  clock = clock + look.EVERY_S look.ask('x.jpg') look.update(false) h.eq(open, 1) look.update(true) h.eq(open, 0, 'it got dark') h.eq(#shots, 1)
  cost = 0.05 look.ask('x.jpg') for _ = 1, 10 do look.update(false) end h.eq(#shots, 2)
  clock = clock + 1000 h.eq(look.ask('x.jpg'), false, 'too slow a PC for it')
  look.forget() view.saveToDisk = function() error('no') end look.ask('x.jpg') for _ = 1, 10 do look.update(false) end h.eq(open, 0)
  look.forget()
  RenderViewManagerInstance, QuatF, Point2I, RectI, Frustum, os.clockhp, core_camera = nil, nil, nil, nil, nil, clockhp, cam
end

return T
