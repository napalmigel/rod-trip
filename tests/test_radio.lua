-- trip/radio.lua: the dial, how a station comes in, what the announcer says, the battery it lives on.
require('stubs')
local h = require('helpers')
local radio = require('beamngFishing/trip/radio')
local T = {}

function T.theDial()
  local n = 0
  for i = 1, #radio.STATIONS do n = radio.turn(n) h.eq(n, i) end
  h.eq(radio.turn(n), 0, 'and off') h.eq(radio.turn(nil), 1)
end

function T.howItComesIn()
  local good, bad, any, jump, last = 0, 0, 0, 0, nil
  for i = 0, 400 do
    local best = 0
    for s = 1, #radio.STATIONS do
      local v = radio.signal(i * 100, i * 37, s, 0, 0)
      assert(v >= 0 and v <= 1) h.eq(v, radio.signal(i * 100, i * 37, s, 0, 0), 'the same place, the same')
      assert(radio.signal(i * 100, i * 37, s, 1, 0) >= v, 'better by night')
      assert(radio.signal(i * 100, i * 37, s, 0, 1) < 0.1, 'nothing in a storm')
      best = math.max(best, v)
      if s == 1 then
        if v > 0.6 then good = good + 1 elseif v < 0.35 then bad = bad + 1 end
        if last then jump = math.max(jump, math.abs(v - last)) end
        last = v
      end
    end
    if best > 0.5 then any = any + 1 end
  end
  assert(good > 150 and bad > 10, 'it comes and goes: ' .. good .. ', ' .. bad) assert(any > 330, 'mostly there is one: ' .. any) assert(jump < 0.2, 'slowly: ' .. jump)
  local on, off = radio.mix(1) h.near(on, 1, 1e-9) assert(off < 0.06)
  on, off = radio.mix(0) assert(on <= 0.1) h.near(off, 1, 1e-9)
  h.eq(radio.night(13), 0) h.eq(radio.night(23), 1) h.eq(radio.night(3), 1) h.eq(radio.night(8), 0)
end

function T.theAnnouncer()
  local all, n = {}, 0
  for i = 1, 200 do
    local s = radio.say(i, { seed = 5, time = '16:20', deg = 29, place = 'Tourist Area', unit = 31 })
    assert(#s > 12 and not s:find('#'), s)
    if not all[s] then all[s], n = true, n + 1 end
  end
  assert(n >= 20, 'different things: ' .. n)
  h.eq(radio.clockText(16.34), '16:20')
end

function T.itPlaysAndEatsTheBattery()
  local rec, battery, loops, words, out = { id = 'a' }, 0.5, {}, {}, {}
  local car = { getId = function() return 7 end, getPosition = function() return vec3(100, 0, 0) end, getDirectionVectorUp = function() return vec3(0, 0, 1) end, getActive = function() return true end }
  be = { getObjectByID = function(_, id) return id == 7 and car or nil end }
  local pl = { walking = false, veh = car, pos = vec3(100, 0, 0) }
  local cx = { player = function() return pl end, hour = function() return 21 end, air = function() return 17.6 end, trip = function() return { seed = 3 } end, emit = function() end, touch = function() end,
    banner = function(t) out[#out + 1] = t end, message = function(t) words[#words + 1] = t end, sfx = { play = function() end, loop = function(key, file, o) loops[file] = o.volume end },
    area = function(n) return n == 'fluids' and { read = function() return { battery = battery } end, draw = function(_, rate, dt) battery = battery - rate * dt return battery > 0.02 end } or nil end }
  radio.setup(cx, function() return { [7] = rec } end, function() return 'Airfield' end, function(x, y) return x, y end)
  radio.key() h.eq(rec.radio, 1) assert(out[#out]:find('88.3'))
  radio.key() radio.key() h.eq(rec.radio, 3)
  for _ = 1, 400 do radio.slow(pl.pos) for _ = 1, 10 do radio.update(0.1, vec3(100, 0, 1)) end end
  assert(loops.radio_voice and loops.radio_voice > 0 and loops.static > 0) assert(#words >= 2 and words[1]:find('104.1'), 'it says something now and then: ' .. #words) assert(#words < 9)
  h.near(battery, 0.5 - 400 / radio.FULL_S, 1e-6)
  local s = { gauges = {} } radio.hud(s) h.eq(s.gauges[1].label, '104.1') assert(s.gauges[1].value > 0)
  -- you walk off, and it's heard no more; stand at it and turn it off
  pl.walking, loops = true, {}
  radio.update(0.1, vec3(180, 0, 1)) h.eq(next(loops), nil)
  pl.pos = vec3(180, 0, 0) radio.key() h.eq(rec.radio, 3, 'out of reach')
  pl.pos = vec3(102, 0, 0) radio.key() h.eq(rec.radio, nil, 'off')
  -- a flat battery
  battery = 0.021 radio.key() h.eq(rec.radio, 1)
  for _ = 1, 100 do radio.update(0.1, vec3(100, 0, 1)) end
  h.eq(rec.radio, nil, 'it dies with the battery') radio.key() h.eq(rec.radio, nil)
end

return T
