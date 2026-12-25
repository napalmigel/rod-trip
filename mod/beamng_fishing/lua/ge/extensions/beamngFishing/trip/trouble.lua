-- What goes wrong with an old car on a long road, by itself: one thing in 5 to 10 km (director.pace, how.trouble times as often), never two on end, and always one you can put right with
-- what is sold, found or in the boot. You feel or smell it first, the needle says it later.
-- Pure (tests/test_trouble.lua) but for M.slow, which career.lua calls once a second with the car you drive.
local director = require('beamngFishing/trip/director')
local M = {}

M.QUIET_KM = 2.0            -- km from the beginning till anything may
M.SPEED = 6                 -- m/s: it happens while you drive
M.LEAK = { 0.22, 0.6 }      -- l a minute out of the radiator
M.TYRE_S = { 70, 170 }      -- s till a tyre is flat (what made the hole still works in it; pumped up again it loses its air slower: air.lua's HOLE_MIN)
M.AFTER_KM = 4              -- km of peace after something went wrong without us (a gasket, a crash into a rock)

-- options: director.pick's. c: { fuel, coolant, leak, tyres = { FL = 0..1 }, air (no radiator) }
M.OPTIONS = {
  { id = 'leak', w = 3, when = function(c) return not c.air and (c.coolant or 0) > 0.25 and (c.leak or 0) < 0.05 end },
  { id = 'tyre', w = 3, when = function(c) return M.wheel(c.tyres, 0) ~= nil end },
}
-- What you notice (parts through the director).
M.WORDS = {
  leak = { '#smell#', '#drip#' }, tyre = { '#pull#', '#noise#' },
  smell = { 'Sweet smell from the vents: coolant leak.', 'Smell of coolant: check the radiator.', 'Smell of coolant in the car: something leaks.' },
  drip = { 'Wet trail behind the car: something leaks.', 'Something drips under the hood.', 'The car leaves a wet trail: check the radiator.' },
  pull = { 'The car pulls to the #side#: check the tires.', 'The car pulls to the #side#: soft tire?', 'Steering pulls to the #side#: check that tire.' },
  noise = { 'Flapping noise from the #side#: check the tires.', 'Hissing noise on the #side#: a tire loses air.', 'Tire noise on the #side#: soft tire?' },
}

-- A tyre that still has its air, by a number 0..1; nil: none has.
function M.wheel(tyres, u)
  local l = {}
  for n, p in pairs(tyres or {}) do if p > 0.8 then l[#l + 1] = n end end
  -- (a car with one flat gets no second)
  for _, p in pairs(tyres or {}) do if p < 0.5 then return nil end end
  table.sort(l)
  return l[1 + math.floor(u * #l * 0.9999)]
end

local function between(r, u) return r[1] + (r[2] - r[1]) * u end

-- Is it time, and for what? mem: the director's; km driven; c: as OPTIONS', with seed, trouble (how.trouble). nil, or { id, words, leak = l/min | wheel =, s =, hole = min }.
function M.due(mem, km, c)
  if km < M.QUIET_KM then return nil end
  if not director.pace(mem, km, c.trouble, c.seed) then return nil end
  local n = mem.count or 0
  local o = director.pick('trouble', M.OPTIONS, setmetatable({ mem = mem, key = 'trouble' .. n }, { __index = c }))
  if not o then return nil end
  local u = director.roll(c.seed, 'trouble how', n)
  local out = { id = o.id }
  local side
  if o.id == 'leak' then out.leak = between(M.LEAK, u)
  else
    out.wheel = M.wheel(c.tyres, director.roll(c.seed, 'trouble wheel', n))
    out.s, out.hole = between(M.TYRE_S, u), require('beamngFishing/trip/air').holeOf(director.roll(c.seed, 'trouble hole', n))
    side = out.wheel:sub(-1) == 'L' and 'left' or 'right'
  end
  out.words = director.words(M.WORDS, o.id, { seed = c.seed, key = n, vars = { side = side } })
  return out
end

-- Something went wrong by itself: peace for a while.
function M.peace(mem, km) if mem.next then mem.next = math.max(mem.next, km + M.AFTER_KM) end end

return M
