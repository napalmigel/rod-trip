-- What a bank sounds like when (evening.lua's rule).
require('stubs')
local evening = require('beamngFishing/evening')
local h = require('helpers')
local T = {}

function T.wavesByTheWaterOnly()
  h.eq(evening.wanted(12, 20, 0, nil).lapping, 0, 'no water, no waves')
  local near, far = evening.wanted(12, 20, 0, 1, 'lake').lapping, evening.wanted(12, 20, 0, 10, 'lake').lapping
  assert(near > 0.5 and far < near and far > 0, 'fainter farther off')
  h.eq(evening.wanted(12, 20, 0, 30, 'lake').lapping, 0)
end

function T.cricketsOnMildNights()
  h.eq(evening.wanted(13, 24, 0, 5, 'lake').crickets, 0, 'not by day')
  assert(evening.wanted(23, 20, 0, 5, 'lake').crickets > 0.5, 'on a warm night')
  h.eq(evening.wanted(23, 4, 0, 5, 'lake').crickets, 0, 'not in the cold')
  h.eq(evening.wanted(23, 20, 1, 5, 'lake').crickets, 0, 'nor in the rain')
end

function T.mistAtDawn()
  local dawn = evening.wanted(6.3, 6, 0, 5, 'lake').mist
  assert(dawn > 0.9, 'thick at sunrise: ' .. dawn)
  assert(evening.wanted(23, 6, 0, 5, 'lake').mist < 0.6 * dawn, 'thinner at night')
  h.eq(evening.wanted(11, 6, 0, 5, 'lake').mist, 0, 'gone by the morning')
  h.eq(evening.wanted(6.3, 24, 0, 5, 'lake').mist, 0, 'none on a hot day')
  h.eq(evening.wanted(6.3, 6, 1, 5, 'lake').mist, 0, 'nor in the rain')
  h.eq(evening.wanted(6.3, 6, 0, 5, 'sea').mist, 0, 'nor on the sea')
  h.eq(evening.wanted(6.3, 6, 0, nil).mist, 0, 'nor away from water')
end

function T.firefliesOnWarmNights()
  assert(evening.wanted(22, 21, 0, 5, 'lake').fireflies > 0.9, 'a warm night')
  h.eq(evening.wanted(22, 10, 0, 5, 'lake').fireflies, 0, 'not a cool one')
  h.eq(evening.wanted(15, 25, 0, 5, 'lake').fireflies, 0, 'not by day')
  h.eq(evening.wanted(3, 21, 0, 5, 'lake').fireflies, 0, 'asleep by the small hours')
end

function T.whoCalls()
  local night = evening.wanted(23, 15, 0, 5, 'lake')
  h.eq(night.frog, true) h.eq(night.owl, true) h.eq(night.loon, true)
  local noon = evening.wanted(12, 15, 0, 5, 'lake')
  h.eq(noon.frog, false) h.eq(noon.owl, false) h.eq(noon.loon, false)
  h.eq(evening.wanted(23, 15, 0, 5, 'sea').frog, false, 'no frogs in the sea')
  h.eq(evening.wanted(6, 5, 0, 5, 'lake').loon, true, 'a loon at dawn')
  h.eq(evening.wanted(23, 15, 0, nil).loon, false, 'none without a lake')
end

return T
