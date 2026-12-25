-- One way to hold things, whatever it is (a beer, a battery, a fish, a cooler, a wheel, an engine): a click takes it and it stays in your hands with no
-- button held; the next click puts it down where you look, or into its place there; the right button throws it, by its weight. Holding the left button is
-- only ever work: digging, pumping the jack, a tool on the car. A button that comes up never lets go of anything.
-- Here are the words for it on every card, and the rules (pure, tests/test_grip.lua). core.lua has the buttons, hands.lua the tools, items.lua the things.
local M = {}

M.TAKE, M.DOWN, M.THROW, M.PACK = 'Take', 'Put down', 'Throw', 'Put away'

M.SOON_S = 0.22             -- s after a click took a thing in which another is the same one still: a double click doesn't take and drop
M.THROW_MS = 7              -- m/s a light thing is thrown ...
M.LIGHT_KG = 1.5            -- ... up to this weight; heavier, slower: a cooler 3 m, a battery one, an engine half a metre
M.FADE = 0.6
M.LEAST_MS = 1.1            -- m/s the heaviest thing one can lift is heaved
M.UP_MS = 1.5               -- m/s of it upward, for a light one
M.LOWER_MS = 2.2            -- m/s a thing goes down that's put down ...
M.TOUCH_MS = 0.35           -- ... and so much as it touches
M.LOWER_S = 1.6             -- s it may take
M.START_S = 0.3             -- s a heavy one takes to begin to sink; from then on ...
M.HELD_S = 0.12             -- ... so many s without sinking, and it stands on something

-- The keys of a thing that lies there (a fresh table).
function M.lying() return { { key = 'LMB', text = M.TAKE }, { key = 'E', text = M.PACK } } end

-- 'Put in the cooler', 'Put on the grate'.
function M.put(where) return 'Put ' .. where end

-- m/s a thing of kg is thrown, and how much of that upward.
function M.speed(kg)
  local v = math.max(M.LEAST_MS, M.THROW_MS * (M.LIGHT_KG / math.max(M.LIGHT_KG, tonumber(kg) or 1)) ^ M.FADE)
  return v, M.UP_MS * v / M.THROW_MS
end

-- m/s a thing sinks that's put down, gap m over the ground (nil: none is known).
function M.sinks(gap) return math.min(M.LOWER_MS, M.TOUCH_MS + 5 * math.max(0, gap or 1)) end

-- Something was taken with a click (now: s); is one that comes now that click's second half?
M.HABIT_S = 0.35            -- s the button was still down after it: somebody who carries with it held, as it was once; told, not dropped
local tookAt = -1e9
function M.took(now) tookAt = now end
function M.soon(now) return now >= tookAt and now - tookAt < M.SOON_S end
function M.habit(now) return now - tookAt > M.HABIT_S and now - tookAt < 600 end

return M
