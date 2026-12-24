-- The road rests while nobody is there (trip/rest.lua): when it begins, what keeps it going, what ends it, what a car's controls say of somebody.
require('stubs')
local h = require('helpers')
local rest = require('beamngFishing/trip/rest')
local T = {}

local function wait(r, secs, o)
  local got
  for _ = 1, secs do got = rest.step(r, 1, o or {}) or got end
  return got
end

function T.fiveMinutes()
  local r = rest.new()
  h.eq(wait(r, rest.AFTER_S - 1), nil) h.eq(r.on, false)
  h.eq(rest.step(r, 1, {}), 'rest') h.eq(r.on, true)
  h.eq(wait(r, 9999), nil, 'said once') h.eq(r.on, true)
  h.eq(rest.step(r, 1, { touched = true }), 'wake', 'the first touch')
  h.eq(wait(r, rest.AFTER_S - 1), nil, 'and the five minutes begin anew')
  h.eq(rest.step(r, 1, { moving = true }), nil) h.eq(wait(r, rest.AFTER_S - 1), nil, 'a car that rolls is somebody')
end

function T.somethingToWatch()
  local r = rest.new()
  h.eq(wait(r, rest.WATCH_S - 1, { watched = true }), nil, 'a line out, a fire: longer')
  h.eq(rest.step(r, 1, { watched = true }), 'rest', 'but not for ever')
  -- (in the dark, asleep or shut down, no time passes for it: that has an end of its own)
  r = rest.new()
  h.eq(wait(r, 9999, { hold = true }), nil)
  h.eq(wait(r, rest.AFTER_S, {}), 'rest')
end

function T.aWheelIsNeverQuiteStill()
  h.eq(rest.far({ 0.501, 0 }, { 0.51, 0 }, rest.WHEEL), false, 'a sensor\'s noise')
  h.eq(rest.far({ 0.501, 0 }, { 0.6, 0 }, rest.WHEEL), true)
  h.eq(rest.far({ 1 }, { 1, 2 }, 1), true) h.eq(rest.far(nil, { 1 }, 1), true)
  -- a car asked: noise is nobody, a gear is somebody
  local said = {}
  local pl = { walking = false, speed = 0, veh = { getId = function() return 7 end } }
  local r = rest.new()
  rest.forget()
  rest.look(r, 0.1, pl, function(id, s) said[#said + 1] = { id, s } end)
  h.eq(#said, 0, 'not asked while somebody is just there')
  r.idle = rest.ASK_FROM
  rest.look(r, 0.1, pl, function(id, s) said[#said + 1] = { id, s } end)
  h.eq(said[1][1], 7) assert(loadstring(said[1][2]), 'what it is told can be read')
  rest.controls(7, '0.010,0.000,0,0,1,0,2,0,0')
  h.eq(rest.look(r, 0.1, pl, function() end).touched, false)
  rest.controls(7, '0.013,0.004,0,0,1,0,2,0,0')
  h.eq(rest.look(r, 0.1, pl, function() end).touched, false, 'noise')
  rest.controls(7, '0.013,0.004,0,0,1,1,2,0,0')
  h.eq(rest.look(r, 0.1, pl, function() end).touched, true, 'a gear')
  h.eq(rest.look(r, 0.1, pl, function() end).touched, false)
  rest.controls(8, '9,9,9,9,9,9,9,9,9')
  h.eq(rest.look(r, 0.1, pl, function() end).touched, false, 'another car: not yours')
end

return T
