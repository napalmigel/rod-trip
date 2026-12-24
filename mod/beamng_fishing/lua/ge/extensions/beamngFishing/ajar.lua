-- A boot lid over something that's higher than the boot: how far it has to stay open. An engine stands up out of a boot, the lid comes down on it and is tied there, as people do.
-- The angle isn't written down anywhere: it follows from what lies in the car, so it's right again when the road is gone on with, and gone when the engine is out.
-- Pure (tests/test_ajar.lua): the lid's own metal as it is shut, its hinge, the things' boxes, all in the car's frame (x left, y rear, z up). outing.lua asks and tells the car
-- (bfishLids.lua's prop).
local M = {}

M.STEP = 0.05               -- m: how fine lid and things are looked at
M.CLEAR = 0.015             -- m of air between them
M.NEAR_M = 0.08             -- m from the hinge: nothing there keeps it open
M.LEAST = 0.03              -- rad: less is no gap worth a word

local function sub(a, b) return { a[1] - b[1], a[2] - b[2], a[3] - b[3] } end
local function dot(a, b) return a[1] * b[1] + a[2] * b[2] + a[3] * b[3] end
local function cross(a, b) return { a[2] * b[3] - a[3] * b[2], a[3] * b[1] - a[1] * b[3], a[1] * b[2] - a[2] * b[1] } end
local function unit(a) local d = math.sqrt(dot(a, a)) return { a[1] / d, a[2] / d, a[3] / d } end

-- Where a point is, seen along the hinge: how far along it, how far from it, at which angle (0: where the shut lid's middle is; growing as it opens).
local function polar(s, p)
  local d = sub(p, s.a)
  local along = dot(d, s.u)
  local r = { d[1] - along * s.u[1], d[2] - along * s.u[2], d[3] - along * s.u[3] }
  return along, math.sqrt(dot(r, r)), math.atan2(dot(r, s.e2), dot(r, s.e1))
end

-- Its hinge as it really is: a, b as the car's lids have it (bfishLids.lua: the far edge of the plate its latch is on). A hatch goes on above that, its glass, and hangs by the
-- front end of the whole; nil: it isn't hinged so that anything in the boot could hold it up (a pickup's tailgate comes down, a van's doors go sideways).
function M.hinge(tris, a, b)
  local u = unit(sub(b, a))
  if math.abs(u[3]) > 0.7 then return nil end
  local y0, y1, z0, z1, x0, x1 = math.huge, -math.huge, math.huge, -math.huge, math.huge, -math.huge
  for _, t in ipairs(tris) do
    for i = 1, 7, 3 do
      x0, x1, y0, y1, z0, z1 = math.min(x0, t[i]), math.max(x1, t[i]), math.min(y0, t[i + 1]), math.max(y1, t[i + 1]), math.min(z0, t[i + 2]), math.max(z1, t[i + 2])
    end
  end
  local z, y = (a[3] + b[3]) / 2, (a[2] + b[2]) / 2
  if y0 > y - 0.15 then return not (z1 - z0 > y1 - y0 and z < z0 + 0.3 * (z1 - z0)) and a or nil, b end
  local sum, n = 0, 0
  for _, t in ipairs(tris) do for i = 1, 7, 3 do if t[i + 1] < y0 + 0.06 then sum, n = sum + t[i + 2], n + 1 end end end
  return { x0, y0, sum / n }, { x1, y0, sum / n }
end

-- A lid: tris = { { ax, ay, az, bx, ... cz } ... } as it is shut, a, b: its hinge's ends. nil: no lid.
function M.lid(tris, a, b)
  if not tris[1] then return nil end
  local n, m = { 0, 0, 0 }, 0
  for _, t in ipairs(tris) do for i = 1, 9 do n[(i - 1) % 3 + 1] = n[(i - 1) % 3 + 1] + t[i] / 3 end m = m + 1 end
  n = { n[1] / m, n[2] / m, n[3] / m }
  local s = { a = a, u = unit(sub(b, a)), under = {} }
  local d = sub(n, a)
  local k = dot(d, s.u)
  local r = { d[1] - k * s.u[1], d[2] - k * s.u[2], d[3] - k * s.u[3] }
  if dot(r, r) < 0.01 then return nil end
  -- (it opens the way that lifts its middle)
  if cross(s.u, r)[3] < 0 then s.u = { -s.u[1], -s.u[2], -s.u[3] } end
  s.e1 = unit(r)
  s.e2 = cross(s.u, s.e1)
  for _, t in ipairs(tris) do
    local p, q, w = { t[1], t[2], t[3] }, { t[4], t[5], t[6] }, { t[7], t[8], t[9] }
    local e, f = sub(q, p), sub(w, p)
    local g = sub(w, q)
    local steps = math.max(1, math.ceil(math.sqrt(math.max(dot(e, e), dot(f, f), dot(g, g))) / (0.7 * M.STEP)))
    for i = 0, steps do
      for j = 0, steps - i do
        local x, y = i / steps, j / steps
        local along, far, at = polar(s, { p[1] + e[1] * x + f[1] * y, p[2] + e[2] * x + f[2] * y, p[3] + e[3] * x + f[3] * y })
        local key = math.floor(along / M.STEP) * 1000 + math.floor(far / M.STEP)
        if not s.under[key] or at < s.under[key] then s.under[key] = at end      -- (its inside)
      end
    end
  end
  return s
end

-- How far (rad) the lid s must stand open over these things' places (places.lua's t.at), at most `most`. 0: it shuts.
function M.need(s, places, most)
  local need = 0
  for _, at in ipairs(places) do
    if at and not at.long then
      local c, k = 1, 0
      if at.yaw then c, k = math.cos(at.yaw), math.sin(at.yaw) end
      local nx, ny, nz = math.max(1, math.ceil(at.w / M.STEP)), math.max(1, math.ceil(at.l / M.STEP)), math.max(1, math.ceil(at.h / M.STEP))
      for i = 0, nx do
        for j = 0, ny do
          for h = 0, nz do
            if h == nz or i == 0 or i == nx or j == 0 or j == ny then
              local x, y = (i / nx - 0.5) * at.w, (j / ny - 0.5) * at.l
              local along, far, a = polar(s, { at.x + x * c - y * k, at.y + x * k + y * c, at.z + at.h * h / nz })
              if far > M.NEAR_M then
                local shut = s.under[math.floor(along / M.STEP) * 1000 + math.floor(far / M.STEP)]
                -- (under it by more than half a turn: that's behind the hinge)
                if shut and a - shut < math.pi / 2 then need = math.max(need, a - shut + M.CLEAR / far) end
              end
            end
          end
        end
      end
    end
  end
  if need < M.LEAST then return 0 end
  return math.min(need, most or need)
end

return M
