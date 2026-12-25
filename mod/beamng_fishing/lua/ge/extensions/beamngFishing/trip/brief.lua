-- A road in a few words, out of its file, without going on with it: what the start window's 'Continue' says ('Welcome back', first.lua). And the same for somebody who last just fished.
-- Pure, but for the names of places (atlas.lua's way over the globe). tests/test_brief.lua.
local atlas = require('beamngFishing/trip/atlas')
local M = {}

M.NEAR_M = 5000             -- m: a place with a name farther off than this doesn't say where you are (the title said 'near' the next stop, 8 km ahead)

local function km(m) return m < 950 and string.format('%d m', math.max(10, math.floor(m / 10 + 0.5) * 10)) or string.format('%.1f km', m / 1000) end

-- m from a to b: over the globe if both know where on it they are (the planet's x, y mean another place each time), else over the map; nil: nobody knows. And whether it was the globe.
local function between(a, b)
  if a.lat and b.lat then return atlas.way(a, b), true end
  if a.lat or b.lat or not (a.x and b.x) then return nil end
  return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2), false
end

-- t: a saved road (mode.lua's). { title, facts = { { what, is } ... } }.
function M.road(t)
  local c = type(t) == 'table' and t.areas and t.areas.career or {}
  local log, mine = type(c.log) == 'table' and c.log or {}, type(c.mine) == 'table' and c.mine or {}
  local car = mine[c.last or '']
  local me = type(c.me) == 'table' and c.me or car and car.at or nil
  local road = type(c.road) == 'table' and c.road or {}
  local out = { title = 'Your road', facts = {} }
  local function fact(what, is) out.facts[#out.facts + 1] = { what = what, is = is } end
  local places = { road.start }
  for _, s in ipairs(road.stops or {}) do places[#places + 1] = s end
  local near, nearM
  for i = 1, #(road.stops or {}) + 1 do
    local p = places[i]
    local m = me and p and type(p.name) == 'string' and p.name ~= '' and between(me, p)
    if m and m < (nearM or M.NEAR_M) then near, nearM = p.name, m end
  end
  if near then out.title = 'Your road, near ' .. near end
  fact('Day', tostring(math.max(1, math.floor(tonumber(log.days) or 1))))
  fact('Driven', string.format('%.1f km', tonumber(log.km) or 0))
  if car and car.name then fact('Car', car.name) end
  local g = (road.stops or {})[tonumber(c.leg) or 0]
  if g and g.name then
    local m, globe = nil, nil
    if me then m, globe = between(me, g) end
    -- (over the globe it's as the crow flies: the road is longer)
    fact('Next stop', g.name .. (m and ', ' .. (globe and '~' or '') .. km(globe and m * atlas.BEND or m) or ''))
  end
  if not g and #(road.stops or {}) > 0 and (tonumber(c.leg) or 0) > #road.stops then fact('Next stop', 'None · end of the road') end
  return out
end

-- p: the profile (your own purse). { title, facts }.
function M.fishing(p)
  local out = { title = 'Just fishing', facts = { { what = 'Money', is = '$' .. math.floor(tonumber(p.money) or 0) }, { what = 'Caught', is = string.format('%d fish', p.totals and tonumber(p.totals.fish) or 0) } } }
  for _, c in ipairs(p.recent or {}) do
    if not c.junk and c.name then
      out.facts[#out.facts + 1] = { what = 'Last fish', is = c.name }
      local place = type(c.place) == 'string' and c.place:match('^%s*([^,]+)') or nil
      if place then out.facts[#out.facts + 1] = { what = 'Last water', is = place } end
      break
    end
  end
  return out
end

return M
