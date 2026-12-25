-- The camp's rules: a fire bowl burning its wood down, a fish on its grate (turned halfway, taken off in time), and what a
-- camp does for you: warm by the fire, fed, rested, sitting still. Only ever a help, never a need: nothing here starves or
-- freezes you. The fire's and the food's state is the bowl's own record (profile.dropped, kind 'camp'): rec.fuel (s of
-- burning left), rec.lit, rec.grill = { c = <the catch>, t = <s on this fire>, turned = <t it was turned at> }; yours is
-- p.comfort = { warm, fed, rested = <s left> }. Pure (tests/test_hearth.lua); campsite.lua is the game side.
local M = {}

-- the fire
M.LOG_S = 420                -- s a bundle of wood burns
M.FUEL_MAX = 3 * M.LOG_S     -- s: as much as the bowl takes
M.LOW_S = 75                 -- s left: only embers, too low to cook on
M.WET_X = 1.8                -- x: how much faster it burns down in the rain
M.FULL_S = 40                -- s a fresh fire takes to its full flames

-- the grill
M.COOK_S, M.COOK_KG_S = 34, 26   -- s a fish takes: so much, and so much more by the root of its weight (kg)
M.COOK_MAX_S = 110
M.TURN_AT = { 0.38, 0.62 }   -- of that: turned in this time, both sides come out even
M.DONE = 0.92                -- of it: done ...
M.BURNT = 1.45               -- ... and burnt from here on
M.GRILL_KG = 6               -- kg: bigger doesn't go on the grate

-- what a camp does
M.WARM_M = 4.5               -- m from a burning fire it keeps you warm ...
M.WARM_S = 240               -- s ... and so long after
M.FED_S = { raw = 0, burnt = 240, uneven = 600, good = 900, perfect = 1500 }   -- s a meal keeps you going (a small fish: less)
M.FED_KG = 0.6               -- kg: a whole meal
M.RESTED_S = 1800            -- s after a sleep
M.WARM_WINDOW = 1.2          -- x the time to strike: your fingers feel the rod
M.FED_LINE = 1.10            -- x the load your line holds: you hold the rod steadier
M.RESTED_TIRE = 1.2          -- x how fast a fish tires against you
M.SEAT_WAIT = 0.85           -- x the wait for a bite, sitting still: they come nearer

------------------------------------------------------------------------------------------
-- the fire

-- A bundle of wood on it: true, or false and why.
function M.addWood(rec)
  local fuel = tonumber(rec.fuel) or 0
  if fuel > M.FUEL_MAX - M.LOG_S * 0.5 then return false, 'No room for more wood' end
  rec.fuel = math.min(M.FUEL_MAX, fuel + M.LOG_S)
  return true
end

function M.light(rec)
  if (tonumber(rec.fuel) or 0) <= 0 then return false, 'Needs: firewood' end
  if not rec.lit then rec.lit, rec.since = true, 0 end
  return true
end

function M.putOut(rec) rec.lit, rec.since = nil, nil end

-- dt s of burning (rain: 0..1). True when it just went out.
function M.burn(rec, dt, rain)
  if not rec.lit then return false end
  rec.since = (rec.since or 0) + dt
  rec.fuel = (tonumber(rec.fuel) or 0) - dt * (1 + (M.WET_X - 1) * math.max(0, math.min(1, rain or 0)))
  if rec.fuel <= 0 then
    rec.fuel = nil
    M.putOut(rec)
    return true
  end
  return false
end

-- How high it burns (0..1): up from the first flame, down to embers at the end.
function M.flames(rec)
  if not rec.lit then return 0 end
  return math.min(1, 0.25 + 0.75 * (rec.since or 0) / M.FULL_S) * math.min(1, 0.15 + 0.85 * (rec.fuel or 0) / (M.LOW_S * 2))
end
function M.hot(rec) return rec.lit == true and (rec.fuel or 0) > M.LOW_S end

------------------------------------------------------------------------------------------
-- the grill

function M.cookTime(kg) return math.min(M.COOK_MAX_S, M.COOK_S + M.COOK_KG_S * math.sqrt(math.max(0.05, tonumber(kg) or 0.3))) end

-- A catch on the grate: true, or false and why.
function M.grill(rec, c)
  if rec.grill then return false, 'Already a fish on the grate' end
  if not rec.lit then return false, 'Light the fire first' end
  if not M.hot(rec) then return false, 'Fire too low: add wood' end
  if c.junk then return false, "Can't be cooked" end
  if (c.kg or 0) > M.GRILL_KG then return false, 'Too big for the grate' end
  rec.grill = { c = c, t = 0 }
  return true
end

-- dt s on the fire. Returns 'turn' when it's time to turn it, 'done' when it is done, 'burnt' when it's too late: each once.
function M.cook(rec, dt)
  local g = rec.grill
  if not g or not M.hot(rec) then return nil end
  local all = M.cookTime(g.c.kg)
  local a = g.t / all
  g.t = g.t + dt
  local b = g.t / all
  if a < M.TURN_AT[1] and b >= M.TURN_AT[1] and not g.turned then return 'turn' end
  if a < M.DONE and b >= M.DONE then return 'done' end
  if a < M.BURNT and b >= M.BURNT then return 'burnt' end
end

function M.turn(rec)
  local g = rec.grill
  if not g or g.turned then return false end
  g.turned = g.t / M.cookTime(g.c.kg)
  return true
end

-- How it is now: how far along (0 raw, 1 done), and what it would be, eaten now: 'raw', 'burnt', 'uneven', 'good', 'perfect'.
function M.food(g)
  local u = g.t / M.cookTime(g.c.kg)
  local even = g.turned and g.turned >= M.TURN_AT[1] and g.turned <= M.TURN_AT[2]
  local what
  if u < M.DONE then what = 'raw'
  elseif u >= M.BURNT then what = 'burnt'
  elseif not g.turned then what = 'uneven'
  elseif even and u < 1.18 then what = 'perfect'
  elseif even or u < 1.18 then what = 'good'
  else what = 'uneven' end
  return u, what
end

------------------------------------------------------------------------------------------
-- what it does for you

function M.normalize(p)
  local c = type(p.comfort) == 'table' and p.comfort or {}
  local out = {}
  for _, k in ipairs({ 'warm', 'fed', 'rested' }) do
    local v = tonumber(c[k])
    if v and v > 0 then out[k] = math.min(v, 4 * 3600) end
  end
  p.comfort = out
  return p
end

-- Eaten: how long it keeps you going (s, 0: nothing).
function M.eat(p, g)
  local _, what = M.food(g)
  local s = M.FED_S[what] * math.min(1, 0.4 + 0.6 * (g.c.kg or 0.2) / M.FED_KG)
  if s > 0 then
    M.normalize(p)
    p.comfort.fed = math.max(p.comfort.fed or 0, s)
  end
  return s, what
end

function M.sleep(p)
  M.normalize(p)
  p.comfort.rested = M.RESTED_S
end

-- dt s of it wearing off; byFire: near one that burns.
function M.wear(p, dt, byFire)
  local c = p.comfort
  if type(c) ~= 'table' then M.normalize(p) c = p.comfort end
  for _, k in ipairs({ 'warm', 'fed', 'rested' }) do
    if c[k] then
      c[k] = c[k] - dt
      if c[k] <= 0 then c[k] = nil end
    end
  end
  if byFire then c.warm = M.WARM_S end
end

-- What helps you now, as multipliers (1: nothing): { window, line, tire, wait }.
function M.helps(p, seated)
  local c = type(p.comfort) == 'table' and p.comfort or {}
  return { window = c.warm and M.WARM_WINDOW or 1, line = c.fed and M.FED_LINE or 1, tire = c.rested and M.RESTED_TIRE or 1,
    wait = seated and M.SEAT_WAIT or 1 }
end

return M
