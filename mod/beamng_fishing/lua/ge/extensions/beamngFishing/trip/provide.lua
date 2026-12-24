-- What you look for turns up (docs/trip/design.md §3, "Any part of a car"): a part marked as wanted (wanted.lua's list), and, less, what your own car lacks. Nothing that's planned already changes: one more thing
-- is laid out, on ground you haven't trodden, some way off (world.lua does that): loose in a yard or a barn, or built into a wreck of that model. Never sure, never at the next corner, likelier with every kilometre
-- since you marked it, so that nobody looks for ever; ordering it is the sure way (catalogue.lua).
-- Pure (tests/test_trip_provide.lua, which also says after how many km they come).
local director = require('beamngFishing/trip/director')
local versions = require('beamngFishing/trip/versions')
local M = {}

M.STEP_KM = 0.5            -- km of road: once in each it's asked whether one turns up now
M.FROM_KM = 1.5            -- km since you marked it (or since the last one came): not before
-- The chance in a km: so much at once, and so much more with every km gone by. An ordinary part comes after 5 to 10 km, a sport one after 15 to 25, a race one after 40 to 80
M.RISE = { ordinary = { 0.010, 0.030 }, sport = { 0.002, 0.0036 }, race = { 0.0005, 0.00037 } }
M.LACK = 0.5               -- what your car lacks and you haven't marked: so many times as likely
M.APART_KM = 2             -- km between two that turn up, whatever they are
M.LOOSE = { ordinary = 0.6, sport = 0.45, race = 0.25 }      -- the share that lies about by itself; the rest is still on a car
M.NEAR_M, M.FAR_M = 600, 2600         -- m: it's laid out this far off
M.NEAR_PLANET_M = 360      -- m: ... on BeamNG.Earth, where only the ground round you is known
-- What a part is by the game's name for it and its description: the first that's in it
M.WORDS = { race = { 'race', 'rally', '%f[%a]gt%f[%A]', '_gt%d?%f[%A]', 'drag', 'sequential', 'carbon', 'ultra', 'stage ?3', 'drift', 'dogbox' },
  sport = { 'sport', '%f[%a]ss%f[%A]', '_ss%f[%A]', 'high performance', '_hp%f[%A]', 'turbo', 'supercharg', 'tuned', 'custom', 'performance', 'stage', 'heavy duty', '4%-piston', '6%-piston', 'coilover', 'lsd', 'limited' } }

-- 'ordinary', 'sport' or 'race'. e: { part, name, model, place }.
function M.class(e)
  local s = (tostring(e.part or '') .. ' ' .. tostring(e.name or '')):lower()
  for _, c in ipairs({ 'race', 'sport' }) do
    for _, w in ipairs(M.WORDS[c]) do if s:find(w) then return c end end
  end
  return 'ordinary'
end

-- The chance that it comes in this step, km after it was marked.
function M.chance(class, km, lack)
  if km < M.FROM_KM then return 0 end
  local r = M.RISE[class] or M.RISE.ordinary
  return math.min(0.8, (r[1] + r[2] * km) * M.STEP_KM) * (lack and M.LACK or 1)
end

-- What turns up now (the entry, its class, the km: tell M.came once it's laid out), or nil. list: { { part (or key), name, km (the road's when it was marked), lack } ... }; km: the road's now; s: kept with the road: { at (km asked up to), last (km the last one came),
-- came = { [key] = { n, km } } }; waits(key): one of it is laid out already and nobody has been there.
function M.due(list, km, s, seed, waits)
  s.came = s.came or {}
  local step = math.floor((s.at or km) / M.STEP_KM)
  local last = math.floor(km / M.STEP_KM)
  if s.at == nil or step > last then s.at = km return nil end
  while step < last do
    step = step + 1
    local at = step * M.STEP_KM
    s.at = at
    if not s.last or at - s.last >= M.APART_KM then
      for _, e in ipairs(list) do
        local key = tostring(e.key or e.part)
        local c = s.came[key]
        local since = at - math.max(tonumber(e.km) or 0, c and c.km or 0)
        if not (waits and waits(key)) and director.roll(seed, 'provide', key, step, c and c.n or 0) < M.chance(M.class(e), since, e.lack) then
          return e, M.class(e), at
        end
      end
    end
  end
end

function M.came(s, key, at)
  local c = s.came[key]
  s.came[key], s.last = { n = (c and c.n or 0) + 1, km = at }, at
end

-- How it comes: 'loose' or 'wreck', and, in a wreck, the version it's built into if that is a rare one (versions.lua's), else nil: an ordinary car somebody had put it on. u: 0..1.
function M.form(e, class, u)
  if u < (M.LOOSE[class] or 0.5) then return 'loose' end
  local v = class ~= 'ordinary' and e.config and versions.find(e.model, e.config)
  return 'wreck', v and v.n <= versions.FEW and v.units ~= false and v or nil
end

-- What a car of yours lacks: { { key, model, place, name, km, lack = true } ... }. list: units.list's of it; rec: its record; since: { [unit] = km first noticed } (kept); km: the road's.
M.WANTS = { 'engine', 'gearbox', 'radiator', 'exhaust', 'fueltank', 'susp_F', 'susp_R', 'wheel_FL', 'wheel_FR', 'wheel_RL', 'wheel_RR', 'bonnet', 'door_FL', 'door_FR', 'bumper_F', 'bumper_R', 'headlight_L', 'headlight_R', 'seat_FL' }
M.GONE = 0.15              -- a unit as bad as that is nearly gone
function M.lacks(list, rec, since, km)
  local out = {}
  for _, id in ipairs(M.WANTS) do
    local u, x = list[id], rec.units and rec.units[id]
    if u and (u.part == '' or x and x.cond and x.cond < M.GONE or id == 'engine' and rec.engine and rec.engine.dead) then
      since[id] = since[id] or km
      out[#out + 1] = { key = 'lack:' .. id, model = rec.model, place = id, name = '', km = since[id], lack = true, config = rec.config }
    else since[id] = nil end
  end
  return out
end

return M
