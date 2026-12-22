-- Small helpers for the tests: a seeded random source (the same numbers every run) and assertions.
local M = {}

-- A linear congruential generator: uniform [0, 1), the same sequence for a seed.
function M.rng(seed)
  local s = seed or 1
  return function()
    s = (1103515245 * s + 12345) % 2147483648
    return s / 2147483648
  end
end

function M.near(a, b, eps, what)
  if math.abs(a - b) > (eps or 1e-6) then
    error(string.format('%s: %s, expected %s', what or 'value', tostring(a), tostring(b)), 2)
  end
end

function M.eq(a, b, what)
  if a ~= b then error(string.format('%s: %s, expected %s', what or 'value', tostring(a), tostring(b)), 2) end
end

-- Every goal met already (goals.lua): for tests of what things cost, where a goal's pay would be in the way.
function M.goalsMet(p)
  for _, g in ipairs(require('beamngFishing/goals').LIST) do p.goals.done[g.id] = true end
end

return M
