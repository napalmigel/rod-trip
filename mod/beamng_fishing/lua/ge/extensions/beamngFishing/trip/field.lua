-- Places that are bad for electronics (docs/trip/design.md, a little S.T.A.L.K.E.R., grounded). A battery pack out of an electric bus burst there. Its dust lies where the wind
-- and the rain left it (fallout.lua): in spots, with clean ways through, thick in hollows, ditches and under eaves, none on a road or indoors. You hear it a few steps before you're
-- in it (static), it glitters on the ground, then your sight flickers and your charge goes, a car's engine stumbles. One module of the pack is still whole and worth fetching; it makes
-- a noise of its own, a few metres round it, that comes along in your hands: sheet metal keeps it quiet, a car's boot does. Somebody put signs up.
-- The rules are pure (tests/test_trip_field.lua); the glue below is called by world.lua. A place: a trace of fallout.lua's with { id, signs = { { x, y, z, turn, lean } } }; the
-- module's record carries leak = m it reaches, wherever it goes.
local spots = require('beamngFishing/trip/spots')
local fallout = require('beamngFishing/trip/fallout')

local M = {}

M.ID = 'cell'              -- the module: gear_world.lua's
M.LEAK_M = 7               -- m the module's own noise reaches (it was 34 to 50 once, a disc nobody could walk round)
M.HEAR = 1.7               -- ... and so many times as far it's heard
M.CHANCE = { barn = 0.2, yard = 0.12, station = 0.05, ['end'] = 0.10 }      -- a site has one
M.APART = 1100             -- m between two
M.START_M = 350            -- m: none nearer to where the trip began
M.SIGNS = { 3, 5 }
M.SIGN_SEE_M = 190
M.CAGE = 0.12              -- what comes through a car's body to you in it
M.AIR = 0.2                -- how loud it is by such a place, before you're near anything of it
M.DRAIN = 0.12             -- stronger than this it costs you charge
M.LOOK_S = 0.2
M.SURVEY_M, M.SURVEY_MS = 150, 1   -- m from you its ground is looked over, ms a frame that may take
M.GLITTER_M = 26           -- m from you its dust glitters
M.DUST = { tex = 'firefly.png', add = true, size = { 0.012, 0.055, 0.040, 0.006 }, alpha = { 0.0, 1.0, 0.7, 0.0 }, colour = { 0.55, 0.78, 1.0 }, life = 850, vary = 400,
  gravity = -0.03, drag = 0.6, speed = 0.5, dv = 0.35, spread = 80, every = 9, spin = 0, offset = 0.15, wind = 0.3 }      -- (motes.lua's)
M.GRAIN = { tex = 'firefly.png', add = true, size = { 0.015, 0.070, 0.050, 0.008 }, alpha = { 0.0, 1.0, 0.8, 0.0 }, colour = { 0.60, 0.82, 1.0 }, life = 1100, vary = 500,
  gravity = -0.05, drag = 0.7, speed = 0.75, dv = 0.45, spread = 55, every = 26, spin = 0, offset = 0.35, wind = 0.3 }       -- ... and a hot grain is a little fountain of it
M.CUT_S = { 0.12, 0.45 }   -- s a car's ignition drops out ...
M.CUTS = 1.6               -- ... so many times a second in the worst of it

-- How strong it is so far (m) from a module that reaches r: 0..1.
function M.strength(d, r)
  if d >= r then return 0 end
  return (1 - math.max(0, d) / r) ^ 1.3
end
-- ... and how loud, 0..1: from farther off.
function M.loud(d, r)
  local far = r * M.HEAR
  return d >= far and 0 or (1 - d / far) ^ 1.6
end

-- A place's trace and signs, if it hasn't got them (those of a road begun before 24 December 2026 were discs: { r }). True: it's new.
function M.fit(seed, f)
  if f.long and f.wind then return false end
  for k, x in pairs(fallout.lay(seed, f.id, f.x, f.y, f.z)) do f[k] = x end
  f.r = nil
  f.signs = fallout.signs(f, M.SIGNS[1] + math.floor(spots.hash(seed, 'n' .. f.id) * (M.SIGNS[2] - M.SIGNS[1] + 1)))
  for i, s in ipairs(f.signs) do s.z, s.lean = f.z, (spots.hash(seed, 'l' .. f.id .. i) - 0.5) * 0.5 end
  return true
end

-- Does this site have one, and where? nooks: its places for things (sorted as the site would have them), kind: the site's; others: fields there are; from: where the trip began.
function M.at(seed, id, kind, nooks, others, from)
  if not nooks[1] or spots.hash(seed, 'field' .. id) >= (M.CHANCE[kind] or 0) then return nil end
  local p = nooks[1]
  for _, o in ipairs(others or {}) do if (o.x - p.x) ^ 2 + (o.y - p.y) ^ 2 < M.APART ^ 2 then return nil end end
  if from and (from.x - p.x) ^ 2 + (from.y - p.y) ^ 2 < M.START_M ^ 2 then return nil end
  local f = { id = 'z' .. id, x = p.x, y = p.y, z = p.z }
  M.fit(seed, f)
  return f
end

------------------------------------------------------------------------------------------
-- the game's side

local cx
local now = { k = 0, loud = 0 }        -- where you are now: how strong, how loud
local lookT, carT, told = 0, 0, nil
local noisy = nil                      -- the car whose engine it troubles
local maps = {}                        -- place's id -> its map (fallout.lua's), looked over bit by bit when you're near

function M.setup(c)
  cx = c
  local motes = cx.motes or cx.visuals and cx.visuals.motes
  if motes and motes.KINDS then motes.KINDS.dust, motes.KINDS.grain = M.DUST, M.GRAIN end
end
function M.state() return now end
function M.map(id) return maps[id] end

-- The planet's origin moved: where a place is now, and which way its wind blew (its first sign stands down that way).
function M.moved(f)
  local g = f.signs and f.signs[1]
  if f.long and g then f.wind = math.atan2(g.y - f.y, g.x - f.x) end
  maps[f.id] = nil
end

-- What fallout.lua asks of the ground.
local function look(road)
  return function(x, y, z)
    local g = spots.ground(x, y, z)
    if not g then return nil end
    local w = spots.water and spots.water(x, y)
    if w and w > g + 0.03 then return nil end
    return g, spots.ray(x, y, g + 0.4, 0, 0, 1, 9) < 9, road and spots.roadAt(x, y, g) or nil
  end
end

-- The first time its ground can be asked: which way the wind blew, and its signs there. (Kept with the road.)
function M.settle(f, ask)
  if f.settled then return end
  f.settled = true
  local way = fallout.way(f, ask)
  if way == f.wind then return end
  f.wind = way
  local api = cx.earth and cx.earth('transform')
  for i, g in ipairs(fallout.signs(f, #f.signs)) do
    local s = f.signs[i]
    s.x, s.y, s.z, s.turn, s.set, s.bad, s.geo = g.x, g.y, f.z, g.turn, nil, nil, nil
    if api and api.toGeo then require('beamngFishing/trip/spots_earth').stamp(s, api) end
  end
end

local function survey(f)
  local m = maps[f.id]
  if not m then
    local ask = look(spots.roadAt(f.x, f.y, f.z) ~= nil)
    M.settle(f, ask)
    m = fallout.begin(f)
    m.look = ask
    maps[f.id] = m
  end
  if m.k then return m end
  local till = os.clockhp() + M.SURVEY_MS / 1000
  repeat
    if fallout.survey(m, m.look, 8) then fallout.paint(m) break end
  until os.clockhp() > till
  return m
end

-- The modules there are and how far they reach: { { x, y, z, r } ... }. Those packed in a car's metal are quiet.
local function sources(state)
  local out, all = {}, cx.items.all()
  for id, it in pairs(all) do
    if it.kind == M.ID and it.data and it.data.leak then
      local f = cx.items.frame(id)
      if f then out[#out + 1] = { x = f.centre.x, y = f.centre.y, z = f.centre.z, r = math.min(it.data.leak, M.LEAK_M) } end
    end
  end
  for _, f in pairs(state.finds) do
    if f.thing.id == M.ID and f.thing.leak and not f.out then out[#out + 1] = { x = f.x, y = f.y, z = f.z, r = math.min(f.thing.leak, M.LEAK_M) } end
  end
  return out
end

-- Its dust glitters: now here, now there, the thicker the oftener.
local function glitter(m, pl)
  local motes = cx.motes or cx.visuals and cx.visuals.motes
  if not (motes and motes.burst and m.bad and m.bad[1]) then return end
  local lit = 0
  for _ = 1, 8 do
    local b = m.bad[math.random(#m.bad)]
    if lit < 2 and math.random() < b.k and (b.x - pl.pos.x) ^ 2 + (b.y - pl.pos.y) ^ 2 < M.GLITTER_M ^ 2 then
      lit = lit + 1
      motes.burst('dust', vec3(b.x + (math.random() - 0.5) * 1.4, b.y + (math.random() - 0.5) * 1.4, b.z + 0.04), 0.07)
    end
  end
end

function M.update(dt, pl, state)
  for _, f in pairs(state.fields or {}) do
    if f.long and not (maps[f.id] and maps[f.id].k) and (f.x - pl.pos.x) ^ 2 + (f.y - pl.pos.y) ^ 2 < M.SURVEY_M ^ 2 then survey(f) break end
  end
  lookT = lookT + dt
  if lookT >= M.LOOK_S then
    lookT = 0
    local k, l = 0, 0
    for _, s in ipairs(sources(state)) do
      local d = math.sqrt((s.x - pl.pos.x) ^ 2 + (s.y - pl.pos.y) ^ 2 + (s.z - pl.pos.z) ^ 2)
      k, l = math.max(k, M.strength(d, s.r)), math.max(l, M.loud(d, s.r))
    end
    for id, f in pairs(state.fields or {}) do
      local far = f.long and math.abs(pl.pos.z - f.z) < 25 and fallout.far(f, pl.pos.x, pl.pos.y) or 0
      if far > 0 then
        l = math.max(l, M.AIR * far)
        local m = maps[id]
        if m and m.k then
          k, l = math.max(k, fallout.at(m, pl.pos.x, pl.pos.y, pl.pos.z)), math.max(l, fallout.near(m, pl.pos.x, pl.pos.y))
          glitter(m, pl)
        end
      end
    end
    now.car, now.k, now.loud = k, pl.walking and k or k * M.CAGE, l
    local v = not pl.walking and not pl.boat and getPlayerVehicle(0) or nil
    if k > 0.05 and v then
      noisy = v:getId()
      cx.tell(noisy, string.format("if not bfishField then extensions.load('bfishField') end if bfishField then bfishField.set(%.3f) end", k))
    elseif noisy then
      cx.tell(noisy, 'if bfishField then bfishField.set(0) end')
      noisy = nil
    end
    local career = cx.area('career')
    if l > 0.12 and career and career.once then career.once('field', 'Static. A battery pack burst here: bad for you, and for a car. Its dust lies where the rain left it, in hollows, in ditches, under eaves. Roads are washed clean') end
  end
  if now.loud > 0.01 then
    cx.sfx.loop('tripField', 'fieldnoise', { near = true, volume = 0.26 * now.loud + 0.5 * now.k, pitch = 0.9 + 0.25 * now.k })
    if now.k > 0.1 then cx.sfx.loop('tripHum', 'fieldhum', { near = true, volume = 0.5 * now.k, pitch = 0.96 + 0.1 * now.k }) end
  end
  local robot = cx.area('robot')
  if now.k > M.DRAIN and robot then
    if robot.field then robot.field(now.k, dt) elseif robot.spend then robot.spend('field', dt) end
  end
end

-- Into the HUD's state (after the robot's own): your sight goes with it.
function M.hud(s)
  if now.k <= 0.03 or (s.robot and s.robot.dark) then return end
  s.robot = s.robot or {}
  s.robot.flicker = math.max(tonumber(s.robot.flicker) or 0, math.floor(math.min(1, 1.1 * now.k ^ 1.3) * 10 + 0.5) / 10)
end

-- The signs round the fields, drawn (keep: the models' keys).
function M.draw(keep, state)
  local eye = core_camera.getPosition()
  local motes = cx.motes or cx.visuals.motes
  if motes and motes.steady then
    for id, m in pairs(maps) do
      for i, h in ipairs(m.hot or {}) do
        if h.z and (h.x - eye.x) ^ 2 + (h.y - eye.y) ^ 2 < M.GLITTER_M ^ 2 then motes.steady('hot' .. id .. i, 'grain', vec3(h.x, h.y, h.z + 0.03)) end
      end
    end
  end
  for id, f in pairs(state.fields or {}) do
    if (f.x - eye.x) ^ 2 + (f.y - eye.y) ^ 2 < (M.SIGN_SEE_M + (f.long or 40)) ^ 2 then
      for i, s in ipairs(f.long and f.signs or {}) do
        if not s.set then                              -- (on the ground there: looked for once)
          local g = spots.ground(s.x, s.y, s.z + 12)
          s.set, s.z = true, g or s.z
          s.bad = not g or math.abs(g - f.z) > 14 or nil
        end
        if not s.bad then
          local key = 'tripField' .. id .. i
          keep[key] = true
          -- (its face outward, to who comes; leaning, years of wind)
          local out = vec3(math.cos(f.wind + s.turn), math.sin(f.wind + s.turn), 0)
          local side = vec3(-out.y, out.x, 0)
          cx.visuals.place(key, 'field_sign', { pos = vec3(s.x, s.y, s.z), fwd = out, up = (vec3(0, 0, 1) + side * s.lean + out * (s.lean * 0.4)):normalized() }, 1)
        end
      end
    end
  end
end

function M.forget()
  if noisy then cx.tell(noisy, 'if bfishField then bfishField.set(0) end') end
  now, lookT, noisy, maps = { k = 0, loud = 0 }, 0, nil, {}
end

return M
