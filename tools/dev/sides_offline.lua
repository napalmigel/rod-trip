-- From how many of a car's four sides can one set each of its big parts in, standing upright beside it? By the rule before 0.3.0-alpha.4 (within 1.9 m of the part's place, looking at it: the
-- best case) and by setin.lua's now (at the car's outside, looking its way). By the game's own part loader, without a window:
--   python tools/dev/jbeam_offline.py --lua tools/dev/sides_offline.lua MODEL [CONFIG] [m the car is lifted by, 0.35]
local units, parts, setin, trunk = require('beamngFishing/trip/units'), require('beamngFishing/trip/parts'), require('beamngFishing/trip/setin'), require('beamngFishing/trunk')
local model, config, lift = ...
if not config or config == '-' then
  local most
  for _, c in ipairs(configs(model)) do local p = population(model, c) if not most or p > most then config, most = c, p end end
end
lift = tonumber(lift) or 0
local EYE, OFF, STEPS = 1.65, 0.45, 12                        -- m your eyes are over the ground; m they can come to a car's side; places along each side
local d = car(model, config)
local v = d.vdata
local list = units.list(d.config.partsTree, model)
local lo, hi = { 1e9, 1e9, 1e9 }, { -1e9, -1e9, -1e9 }
for _, n in pairs(v.nodes) do local p = { n.pos.x, n.pos.y, n.pos.z } for k = 1, 3 do lo[k], hi[k] = math.min(lo[k], p[k]), math.max(hi[k], p[k]) end end
local X, Y, Z = { 1, 0, 0 }, { 0, 1, 0 }, { 0, 0, 1 }
local function unit(a, b) local x, y, z = b[1] - a[1], b[2] - a[2], b[3] - a[3] local l = math.sqrt(x * x + y * y + z * z) return { x / l, y / l, z / l } end
local half = { (hi[1] - lo[1]) / 2, (hi[2] - lo[2]) / 2, (hi[3] - lo[3]) / 2 }
local mid = { (hi[1] + lo[1]) / 2, (hi[2] + lo[2]) / 2, (hi[3] + lo[3]) / 2 }

local SIDES = { { 'left', 1, 1 }, { 'right', 1, -1 }, { 'rear', 2, 1 }, { 'front', 2, -1 } }
local out = {}
for _, id in ipairs({ 'gearbox', 'engine', 'fueltank', 'radiator', 'susp_F', 'susp_R', 'seat_FL', 'seat_R', 'exhaust' }) do
  local u = list[id]
  local m = u and u.part ~= '' and parts.measure(v, u, {})
  if m then
    local was, now, wasM, nowM, all = {}, {}, 0, 0, 0
    for _, s in ipairs(SIDES) do
      local ax, other = s[2], 3 - s[2]
      local a, b = false, false
      for i = -STEPS, STEPS do
        local eye = { 0, 0, lo[3] + EYE - lift }
        eye[ax], eye[other] = mid[ax] + s[3] * (half[ax] + OFF), mid[other] + i / STEPS * half[other]
        local s2 = 0
        for k = 1, 3 do s2 = s2 + math.max(0, math.abs(eye[k] - m.at[k]) - m.half[k]) ^ 2 end
        local step = 2 * half[other] / (2 * STEPS + 1)            -- (how much of the way round the car this place stands for)
        all = all + step
        if s2 < 1.9 ^ 2 then a, wasM = true, wasM + step end
        local to = { mid[1], mid[2], mid[3] }
        to[other] = mid[other] + i / STEPS * half[other] * 0.6
        local way = unit(eye, to)
        local off, facing, t = trunk.stand({ eye[1] - mid[1], eye[2] - mid[2] }, way, half)
        if off <= setin.NEAR_M and (t ~= nil or facing >= setin.TURN) then b, nowM = true, nowM + step end
      end
      if a then was[#was + 1] = s[1] end
      if b then now[#now + 1] = s[1] end
    end
    out[#out + 1] = string.format('| %s | %d%s | %d | %.0f %% | %.0f %% |', units.byId[id].name, #was, #was > 0 and #was < 4 and ' (' .. table.concat(was, ', ') .. ')' or '', #now, 100 * wasM / all, 100 * nowM / all)
  end
end
return string.format('%s %s, %.2f m wide, %.2f long, lifted %.2f m\n| Part | sides before | now | of the way round it, before | now |\n|---|---|---|---|---|\n%s', model, config, 2 * half[1], 2 * half[2], lift, table.concat(out, '\n'))
