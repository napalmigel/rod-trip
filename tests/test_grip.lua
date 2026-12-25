-- One way to hold things (grip.lua): how far they fly, how they go down, what a double click is.
require('stubs')
local h = require('helpers')
local grip = require('beamngFishing/grip')
local T = {}

-- how far a thing of kg lands, thrown level from the hands, m over the ground (m)
local function flies(kg, m)
  local v, up = grip.speed(kg)
  return v * (up + math.sqrt(up * up + 2 * 9.81 * m)) / 9.81
end

function T.byItsWeight()
  local can, cooler, battery, engine = flies(0.6, 1.4), flies(4, 1.3), flies(16, 1.2), flies(180, 0.6)
  assert(can > 4 and can < 7, 'a can flies: ' .. can)
  assert(cooler > 1.8 and cooler < 3.5, 'a cooler: ' .. cooler)
  assert(battery > 0.7 and battery < 1.3, 'a battery, a metre: ' .. battery)
  assert(engine > 0.3 and engine < 0.6, 'an engine, half a metre: ' .. engine)
  local last = 99
  for kg = 0, 400, 5 do
    local v = grip.speed(kg)
    assert(v <= last and v >= grip.LEAST_MS, 'never faster for being heavier') last = v
  end
  h.eq(grip.speed(nil), grip.THROW_MS)
end

function T.goesDownGently()
  -- from the hands to the ground in about a second, and slow as it touches
  local gap, t = 1.4, 0
  while gap > 0.03 and t < 5 do gap, t = gap - grip.sinks(gap) / 60, t + 1 / 60 end
  assert(t > 0.6 and t < grip.LOWER_S - 0.2, 'in ' .. t .. ' s') assert(grip.sinks(0.03) < 0.6)
  h.eq(grip.sinks(nil), grip.LOWER_MS, 'no ground known') h.eq(grip.sinks(-1), grip.TOUCH_MS)
end

function T.aDoubleClickIsOne()
  grip.took(10)
  h.eq(grip.soon(10), true) h.eq(grip.soon(10.1), true) h.eq(grip.soon(10.5), false)
  h.eq(grip.soon(3), false, 'another clock')
  -- (the button still down a good while after: somebody who carries as it was once)
  h.eq(grip.habit(10.1), false) h.eq(grip.habit(11), true) h.eq(grip.habit(5000), false)
end

function T.theSameWordsEverywhere()
  h.eq(grip.lying()[1].text, 'Take') h.eq(grip.put('on the grate'), 'Put on the grate')
  -- no card, hint or help still speaks of a thing held with the button, or let go of with it
  local bad = {}
  for path in FILES:gmatch('[^\n]+') do
    local n = 0
    for line in io.lines(path) do
      n = n + 1
      if not line:match('^%s*%-%-') and (line:find("'[Hh]old: carry") or line:find("'Let go: ") or line:find("'Pick it up'") or line:find("'E', text = 'Take' }")) then
        bad[#bad + 1] = path:match('[^/]+$') .. ':' .. n
      end
    end
  end
  h.eq(#bad, 0, table.concat(bad, ' '))
end

return T
