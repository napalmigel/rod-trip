-- Places that are bad for electronics: heard before they're felt, quiet inside a car's metal; the module's own noise goes where it goes, the dust stays (its map:
-- test_trip_fallout.lua); never two near each other, none near the start; a place of an older road is made one of these.
require('stubs')
local field = require('beamngFishing/trip/field')
local fallout = require('beamngFishing/trip/fallout')
local world = require('beamngFishing/trip/world')
local h = require('helpers')
local T = {}

function T.heardBeforeItIsFelt()
  local r = 40
  h.eq(field.strength(40, r), 0) h.eq(field.strength(0, r), 1) h.eq(field.loud(r * field.HEAR, r), 0)
  assert(field.loud(50, r) > 0 and field.strength(50, r) == 0, 'static, and nothing yet')
  local last = 2
  for d = 0, 45, 3 do local k = field.strength(d, r) assert(k <= last) last = k end
end

local function nooks(n, x) local out = {} for i = 1, n do out[i] = { id = 'n' .. i, x = (x or 0) + i, y = 0, z = 0 } end return out end

function T.farApartAndNotAtTheStart()
  local got, fields = 0, {}
  for i = 1, 400 do
    local f = field.at(5, 's' .. i, 'barn', nooks(4, i * 60), fields, { x = 0, y = 0 })
    if f then
      for _, o in ipairs(fields) do assert(math.abs(o.x - f.x) >= field.APART) end
      assert(f.x >= field.START_M and f.long and f.wind and #f.signs >= field.SIGNS[1])
      fields[#fields + 1], got = f, got + 1
    end
  end
  assert(got >= 8 and got <= 24, '24 km of barns: ' .. got)
  h.eq(field.at(5, 's1', 'camp', nooks(4), {}, nil), nil, 'nobody camps in one')
end

function T.theWorldHasTheThingInTheMiddle()
  local places = {}
  for k = 1, 40 do
    for i = 1, 12 do places[#places + 1] = { id = 'n' .. k .. '_' .. i, kind = 'barn', x = k * 700 + (i % 4) * 2, y = math.floor(i / 4) * 2, z = 0, dx = 1, dy = 0, site = 's' .. k } end
  end
  local W, F, Z = world.plan(3, places, { level = 'utah', from = { x = 0, y = 0 } })
  assert(#Z >= 2, 'some: ' .. #Z)
  for _, z in ipairs(Z) do
    local cell
    for _, f in ipairs(F) do if f.field == z.id then cell = f end end
    assert(cell and cell.thing.id == 'cell' and cell.thing.leak == field.LEAK_M and cell.x == z.x, 'the module lies in the middle of its noise')
  end
end

-- the glue: you, a module on the ground, in a car's boot, a car near it
function T.whatItDoesToYouAndYourCar()
  local all, told, spent = {}, {}, 0
  local pl = { pos = vec3(0, 0, 0), walking = true }
  getPlayerVehicle = function() return { getId = function() return 7 end } end
  field.setup({ items = { all = function() return all end, frame = function(id) return { centre = all[id].p } end }, tell = function(id, s) told[#told + 1] = s return true end,
    area = function(n) return n == 'robot' and { spend = function() spent = spent + 1 end } or nil end, sfx = { loop = function() end } })
  all[1] = { kind = 'cell', p = vec3(1, 0, 0), data = { leak = 40 } }                 -- (off an older road: it reached 40 m)
  local state = { finds = {} }
  for _ = 1, 10 do field.update(0.1, pl, state) end
  assert(field.state().k > 0.7 and spent > 3, 'at it: it costs')
  local hud = {}
  field.hud(hud)
  assert(hud.robot.flicker > 0.7)
  hud = { robot = { dark = true } }
  field.hud(hud)
  h.eq(hud.robot.flicker, nil, 'shut down you see nothing of it')
  -- in a car beside it: you're in a cage, the engine isn't
  pl.walking = false
  for _ = 1, 4 do field.update(0.1, pl, state) end
  assert(field.state().k < 0.15 and field.state().car > 0.7)
  assert(told[#told]:find('bfishField.set%(0%.%d+%)'), told[#told])
  -- packed in a boot: it's no item any more, and quiet
  all[1] = nil
  for _ = 1, 4 do field.update(0.1, pl, state) end
  h.eq(field.state().k, 0) h.eq(field.state().loud, 0)
  assert(told[#told]:find('set%(0%)'), 'the car is let go')
  -- not brought into the world yet, it's there all the same
  state.finds.f = { x = 0, y = 1.5, z = 0, thing = { id = 'cell', leak = 7 } }
  pl.walking = true
  for _ = 1, 4 do field.update(0.1, pl, state) end
  assert(field.state().k > 0.5)
  field.forget()
end

-- a place out there: its ground is looked over while you come nearer, then it's where the dust is, and the road through it is clean
function T.itsDustOnTheGround()
  local spots = require('beamngFishing/trip/spots')
  local ground, ray, roadAt = spots.ground, spots.ray, spots.roadAt
  spots.ground = function(x, y) return 0.2 * math.sin(x / 5) + 0.2 * math.cos(y / 4) end
  spots.ray = function(_, _, _, _, _, _, most) return most end
  spots.roadAt = function(_, y) return math.abs(y - 3) - 3 end
  local old = { id = 'zc1', x = 0, y = 0, z = 0, r = 41, signs = { { x = 38, y = 0, z = 0, a = 0, lean = 0 } } }
  h.eq(field.fit(3, old), true, 'a disc of an older road') h.eq(old.r, nil) assert(#old.signs >= 3 and old.signs[1].turn == 0)
  h.eq(field.fit(3, old), false, 'once')
  local bursts, pl, state = 0, { pos = vec3(140, 0, 0), walking = true }, { finds = {}, fields = { zc1 = old } }
  field.setup({ items = { all = function() return {} end }, tell = function() return true end, area = function() end, sfx = { loop = function() end },
    motes = { KINDS = {}, burst = function(kind) h.eq(kind, 'dust') bursts = bursts + 1 end } })
  local frames = 0
  repeat field.update(0.02, pl, state) frames = frames + 1 until field.map('zc1') and field.map('zc1').k or frames > 5000
  local m = field.map('zc1')
  assert(m.k and #m.bad > 10, 'looked over')
  h.eq(field.state().k, 0) h.eq(field.state().loud, 0, 'far off')
  pl.pos = vec3(m.hot[1].x, m.hot[1].y, 0.5)
  for _ = 1, 100 do field.update(0.1, pl, state) end
  assert(field.state().k > 0.9 and bursts > 20, 'on a hot grain, and it glitters')
  pl.pos = vec3(m.hot[1].x, m.hot[1].y, 6)
  for _ = 1, 4 do field.update(0.1, pl, state) end
  h.eq(field.state().k, 0, 'on a roof over it')
  local worst = 0
  for x = -5, 40 do worst = math.max(worst, fallout.at(m, x, 3)) end
  assert(worst < 0.2, 'down the middle of the road: ' .. worst)
  -- the planet's origin moves and turns: its signs say how
  for _, g in ipairs(old.signs) do g.x, g.y = -g.y + 10, g.x end
  local wind = old.wind
  old.x, old.y = 10, 0
  field.moved(old)
  assert(math.abs(math.cos(old.wind - wind - math.pi / 2) - 1) < 1e-6, 'its wind turned with it')
  h.eq(field.map('zc1'), nil, 'to be looked over again')
  field.forget()
  spots.ground, spots.ray, spots.roadAt = ground, ray, roadAt
end

return T
