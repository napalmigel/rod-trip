-- The spot log: where each catch was made (the journal's recent catches carry their lat / lon on BeamNG.Earth, the
-- level and its x, y elsewhere) and the favourite spots the player pins from the tackle box, each shown with how far
-- and which way it lies from where the player stands. Kept in the profile (p.spots, p.spotSeq: added here when
-- missing, so older profiles need nothing). Pure: core.lua says where the player is and which way they look
-- (tests/test_spots.lua).
local M = {}

M.MAX_PINS = 12         -- pinned spots kept: pinning one more lets the oldest go
M.SAME_M = 15           -- m: a pin this close to another is the same spot
M.EARTH_R = 6371000     -- m, the Earth's mean radius (distances between lat / lon)
M.COMPASS = { 'N', 'NE', 'E', 'SE', 'S', 'SW', 'W', 'NW' }

local rad, deg = math.rad, math.deg

-- The distance (m) between two lat / lon (°), along the ground.
function M.distance(lat1, lon1, lat2, lon2)
  local p1, p2 = rad(lat1), rad(lat2)
  local dp, dl = p2 - p1, rad(lon2 - lon1)
  local a = math.sin(dp / 2) ^ 2 + math.cos(p1) * math.cos(p2) * math.sin(dl / 2) ^ 2
  return 2 * M.EARTH_R * math.asin(math.min(1, math.sqrt(a)))
end

-- Which way the second lies from the first: degrees clockwise from north (0..360).
function M.bearing(lat1, lon1, lat2, lon2)
  local p1, p2, dl = rad(lat1), rad(lat2), rad(lon2 - lon1)
  local y = math.sin(dl) * math.cos(p2)
  local x = math.cos(p1) * math.sin(p2) - math.sin(p1) * math.cos(p2) * math.cos(dl)
  return (deg(math.atan2(y, x)) + 360) % 360
end

function M.compass(b)
  return M.COMPASS[math.floor(((tonumber(b) or 0) % 360 + 22.5) / 45) % 8 + 1]
end

-- A direction (fx, fy) as degrees clockwise from north, north being (nx, ny) in the same frame (a level's +y; on
-- BeamNG.Earth, where its transform puts north).
function M.heading(fx, fy, nx, ny)
  nx, ny = nx or 0, ny or 1
  return (deg(math.atan2(nx * fy - ny * fx, nx * fx + ny * fy)) * -1 + 360) % 360
end

-- How far (m) and which way (° from north) to lies from from: both { lat, lon }, or on the same level { level, x, y }
-- (its +y taken as north). nil when they can't be compared (another level, no location).
function M.locate(from, to)
  if not (from and to) then return nil end
  if from.lat and from.lon and to.lat and to.lon then
    return M.distance(from.lat, from.lon, to.lat, to.lon), M.bearing(from.lat, from.lon, to.lat, to.lon)
  end
  if from.x and to.x and from.level and from.level == to.level then
    local dx, dy = to.x - from.x, to.y - from.y
    return math.sqrt(dx * dx + dy * dy), (deg(math.atan2(dx, dy)) + 360) % 360
  end
end

-- '320 m', '4.2 km' (or '350 ft', '2.6 mi').
function M.distText(m, imperial)
  if not m then return nil end
  if imperial then
    local ft = m * 3.28084
    if ft < 1000 then return string.format('%d ft', math.floor(ft / 10 + 0.5) * 10) end
    return string.format(ft < 52800 and '%.1f mi' or '%.0f mi', ft / 5280)
  end
  if m < 1000 then return string.format('%d m', math.floor(m / 5 + 0.5) * 5) end
  return string.format(m < 100000 and '%.1f km' or '%.0f km', m / 1000)
end

function M.ago(s)
  s = math.max(0, tonumber(s) or 0)
  if s < 60 then return 'just now' end
  if s < 3600 then return string.format('%d min ago', math.floor(s / 60)) end
  if s < 86400 then return string.format('%d h ago', math.floor(s / 3600)) end
  local d = math.floor(s / 86400)
  return d == 1 and 'yesterday' or string.format('%d days ago', d)
end

local function located(r)
  return type(r) == 'table' and ((tonumber(r.lat) and tonumber(r.lon)) or (tonumber(r.x) and tonumber(r.y) and r.level))
end

-- The pinned spots (p.spots, newest first), repaired: what can't be found again is dropped.
function M.pins(p)
  local out, top = {}, 0
  for _, s in ipairs(type(p.spots) == 'table' and p.spots or {}) do
    if located(s) and tonumber(s.id) then
      out[#out + 1] = s
      top = math.max(top, tonumber(s.id))
    end
  end
  p.spots = out
  p.spotSeq = math.max(tonumber(p.spotSeq) or 0, top)  -- (a new pin's id never one already there)
  return out
end

-- Pin a spot: rec { name, what, place, lat, lon, level, x, y }, now (os.time). Returns the pin, or nil and why (and
-- the pin already there when it's the same spot).
function M.pin(p, rec, now)
  if not located(rec) then return nil, 'No location saved for this spot' end
  local list = M.pins(p)
  for _, s in ipairs(list) do
    local d = M.locate(s, rec)
    if d and d < M.SAME_M then return nil, 'Already pinned', s end
  end
  p.spotSeq = p.spotSeq + 1
  local s = { id = p.spotSeq, name = rec.name or ('Spot ' .. p.spotSeq), what = rec.what, place = rec.place,
    lat = rec.lat, lon = rec.lon, level = rec.level, x = rec.x, y = rec.y, time = now }
  table.insert(list, 1, s)
  while #list > M.MAX_PINS do table.remove(list) end
  return s
end

function M.unpin(p, id)
  local list = M.pins(p)
  for i, s in ipairs(list) do
    if s.id == tonumber(id) then table.remove(list, i) return true end
  end
  return false
end

function M.find(p, id)
  for _, s in ipairs(M.pins(p)) do if s.id == tonumber(id) then return s end end
end

-- A catch's spot as a pin's record (weight: kg -> text), named after the town ('Castella' of 'Castella, Liguria').
function M.fromCatch(c, weight)
  local what = c.name
  if what and not c.junk and c.kg and weight then what = what .. ', ' .. weight(c.kg) end
  local town = type(c.place) == 'string' and c.place:match('^%s*([^,]+)') or nil
  return { name = town or c.name, what = what, place = c.place, lat = c.lat, lon = c.lon, level = c.level,
    x = c.x, y = c.y }
end

-- The tackle box's view: { pinned = { ... }, recent = { ... } }, each row with dist (text), dir ('NE'), rel (° from
-- where the player looks, for an arrow), ago. here: { lat, lon } or { level, x, y } (nil: where the player is isn't
-- known); opts: { now, heading (° from north, the view), imperial, weight (kg -> text) }.
function M.view(p, here, opts)
  opts = opts or {}
  local now = opts.now or 0
  local out = { pinned = {}, recent = {} }
  local function where(row, rec)
    local d, b = M.locate(here, rec)
    if d then
      row.dist, row.dir, row.metres = M.distText(d, opts.imperial), M.compass(b), d
      if opts.heading then row.rel = math.floor(((b - opts.heading) % 360) + 0.5) end
    end
    return row
  end
  local pins = M.pins(p)
  for _, s in ipairs(pins) do
    out.pinned[#out.pinned + 1] = where({ id = s.id, name = s.name, what = s.what, place = s.place,
      ago = s.time and M.ago(now - s.time) or nil, gps = s.lat ~= nil }, s)
  end
  for i, c in ipairs(type(p.recent) == 'table' and p.recent or {}) do
    local row = { index = i, name = (c.gold and 'Golden ' or '') .. (c.name or 'Fish'),
      detail = (not c.junk and c.kg and opts.weight) and opts.weight(c.kg) or nil, place = c.place,
      ago = c.time and M.ago(now - c.time) or nil, canPin = located(c) and true or false }
    if row.canPin then
      for _, s in ipairs(pins) do
        local d = M.locate(s, c)
        if d and d < M.SAME_M then row.pinned = true break end
      end
    end
    out.recent[#out.recent + 1] = where(row, c)
  end
  return out
end

return M
