-- Where the others on a server are, in words: 'Wallerstein, Germany · 6 km'. One list for whoever says it: the start window (whereto.lua), the line when somebody comes on the road (commons.lua), the phone's
-- Road page (career.lua). Nobody is ever set down by a friend by the game: it says where they are, and going there is a choice (decided 25 December 2026).
-- The name of a place is told by the game that is there (its own map knows it); where they are now comes with their poses (company.lua), or with that word if there's none yet.
local atlas = require('beamngFishing/trip/atlas')
local M = {}

M.HERE_M = 30                -- m: so near is here
M.TOLD_M = 400               -- m you may have gone since your place was told
M.TOLD_S = 15                -- s between two looks at it

local c = nil                -- { friends() -> { { id, name, pos } ... } (company.lua's), player(), places() -> { { name, pos } ... } (a map's own), fire(t) }
local people = {}            -- id -> { name, at, on }: as the server says
local told, tellIn = nil, 0

------------------------------------------------------------------------------------------
-- the rules (pure)

function M.km(m)
  if m < M.HERE_M then return 'here' end
  return m < 950 and string.format('%d m', math.max(10, math.floor(m / 10 + 0.5) * 10)) or m < 9950 and string.format('%.1f km', m / 1000):gsub('%.0 ', ' ') or string.format('%d km', math.floor(m / 1000 + 0.5))
end
-- place: 'Wallerstein, Germany' or nil; m: how far, or nil: nobody knows.
function M.words(place, m)
  local l = {}
  if type(place) == 'string' and place ~= '' then l[#l + 1] = place end
  if m then l[#l + 1] = M.km(m) end
  return #l > 0 and table.concat(l, ' · ') or 'Place unknown'
end

------------------------------------------------------------------------------------------
-- the game

function M.setup(context) c = context end
function M.forget() people, told, tellIn = {}, nil, 0 end

local function text(v, most) return type(v) == 'string' and v ~= '' and v:gsub('[%c<>]', ''):sub(1, most) or nil end
-- What the server says of one: { id, name, at = { n, lat, lon, h | x, y, z }, on }.
function M.hear(t)
  if type(t) ~= 'table' or t.id == nil then return end
  local id = tostring(t.id)
  local p = people[id] or {}
  people[id] = p
  p.name = text(t.name, 40) or p.name
  if type(t.at) == 'table' then p.at = { n = text(t.at.n, 80), lat = tonumber(t.at.lat), lon = tonumber(t.at.lon), h = tonumber(t.at.h), x = tonumber(t.at.x), y = tonumber(t.at.y), z = tonumber(t.at.z) } end
  if t.on ~= nil then p.on = t.on == true end
end
function M.all(list) people = {} for _, t in ipairs(type(list) == 'table' and list or {}) do M.hear(t) end end
function M.gone(id) people[tostring(id)] = nil end

-- Where you are, as it's told: { n, lat, lon, h } on the planet, { n, x, y, z } elsewhere; or nil.
function M.mine()
  local pl = c and c.player()
  if not (pl and pl.pos) then return nil end
  local p = pl.pos
  if atlas.here() then
    local lat, lon, h = atlas.toGeo(p.x, p.y, p.z)
    return lat and { n = atlas.place(), lat = lat, lon = lon, h = h } or nil
  end
  local best, bestD
  for _, q in ipairs(c.places() or {}) do
    local d = (q.pos.x - p.x) ^ 2 + (q.pos.y - p.y) ^ 2
    if q.name and (not bestD or d < bestD) then best, bestD = q.name, d end
  end
  return { n = best, x = p.x, y = p.y, z = p.z }
end

-- A told place in this game's metres: a vec3, or nil.
function M.point(at)
  if type(at) ~= 'table' then return nil end
  if at.lat and atlas.here() then
    local x, y, z = atlas.toGame(at.lat, at.lon, at.h or 0)
    return x and vec3(x, y, z) or nil
  end
  return at.x and not atlas.here() and vec3(at.x, at.y, at.z or 0) or nil
end

-- How far a point is from you, and which way (vec3 or nil).
function M.off(pos)
  local pl = c and c.player()
  if not (pl and pos) then return nil end
  local x, y = pos.x - pl.pos.x, pos.y - pl.pos.y
  return math.sqrt(x * x + y * y), x, y
end

-- All the others: { { id, name, place, pos, m, text, on } ... }, by name. (With our mod on this server, on the road or just fishing.)
function M.list()
  local by, out = {}, {}
  for _, f in ipairs(c and c.friends() or {}) do by[tostring(f.id)] = { id = tostring(f.id), name = f.name, pos = f.pos } end
  for id, p in pairs(people) do
    local f = by[id] or { id = id, name = p.name }
    by[id] = f
    f.pos, f.place, f.on = f.pos or M.point(p.at), p.at and p.at.n, p.on == true
  end
  for _, f in pairs(by) do
    f.name = f.name or 'Player ' .. f.id
    f.m = M.off(f.pos)
    f.text = M.words(f.place, f.m)
    out[#out + 1] = f
  end
  table.sort(out, function(a, b) if a.name ~= b.name then return a.name < b.name end return a.id < b.id end)
  return out
end
function M.one(id) for _, f in ipairs(M.list()) do if f.id == tostring(id) then return f end end end

-- On the road: your place told again when it's another one.
function M.update(dt)
  tellIn = tellIn - dt
  if tellIn > 0 then return end
  tellIn = M.TOLD_S
  local at = M.mine()
  if not at then return end
  local p, q = M.point(at), M.point(told)
  if told and told.n == at.n and p and q and (p - q):length() < M.TOLD_M then return end
  told = at
  c.fire({ o = 'at', at = at })
end

return M
