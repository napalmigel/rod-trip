-- A big part in both hands, set in, bolted on (trip/setin.lua): the rules.
require('stubs')
local h = require('helpers')
local setin = require('beamngFishing/trip/setin')
local units = require('beamngFishing/trip/units')
local trunk = require('beamngFishing/trunk')
local T = {}

function T.its_top_is_under_your_eyes_and_it_is_not_in_the_ground()
  local eye = { 10, 20, 1.6 }
  local x, y, z = setin.pose(eye, 0, 1, 0.4, 0.36, 0)       -- (an engine)
  h.near(x, 10, 1e-9) h.near(y, 20 + setin.REACH_M + 0.4, 1e-9)
  local _, near = setin.pose(eye, 0, 1, 0.1, 0.08, 0) h.near(near, 20 + setin.REACH_M + setin.SMALL_M, 1e-9, 'a small box at arm\'s length')
  h.near(z + 0.36, 1.6 - setin.LOW_M, 1e-9, 'its top') assert(z - 0.36 > 0, 'over the ground')
  _, _, z = setin.pose(eye, 0, 1, 0.3, 0.7, 0)              -- (a door, taller than there is room for)
  h.near(z - 0.7, setin.CLEAR_M, 1e-9, 'on the ground')
end

function T.a_long_one_is_carried_across_you()
  local half = { 0.7, 1.8, 0.15 }                           -- (an exhaust)
  local yx, yy = setin.across(half, 0, 1)
  h.eq(yx, 1) h.eq(yy, 0)
  h.near(setin.span(half, { 0, 1 }, { yx, yy }, 0, 1), 0.7, 1e-9, 'toward you it is short')
  h.near(setin.span(half, { 0, 1 }, { yx, yy }, 1, 0), 1.8, 1e-9)
  yx, yy = setin.across({ 0.35, 0.3, 0.36 }, 0, 1)
  h.eq(yy, -1, 'an engine as in a car you stand before')
end

-- (24 December 2026: a gearbox could hardly be put in, for one could not get close enough to the car: what counts is that you stand at the car, whichever side of it)
function T.one_stands_at_a_car_on_any_side_of_it()
  local h_ = { 0.95, 2.4 }                                    -- (a Moonhawk: 1.9 wide, 4.8 long)
  local near, turn = setin.NEAR_M, setin.TURN
  for _, s in ipairs({ { 1.4, 0, -1, 0 }, { -1.4, 0.5, 1, 0 }, { 0, 2.9, 0, -1 }, { 0.3, -2.9, 0, 1 } }) do
    local m, facing, t = trunk.stand({ s[1], s[2] }, { s[3], s[4] }, h_)
    h.eq(m < near, true) h.eq(facing > 0.9, true) h.near(t, m, 1e-6)
  end
  -- along its side to a wheel; past its corner; away from it; at your feet
  local m, facing, t = trunk.stand({ 1.4, -0.5 }, { -0.4, -0.9 }, h_)
  h.near(m, 0.45, 1e-9) h.eq(t ~= nil and facing > turn, true)
  _, facing, t = trunk.stand({ 1.4, 2.0 }, { -0.3, 0.95 }, h_) h.eq(t, nil) h.eq(facing < turn, true, 'past it')
  _, facing, t = trunk.stand({ 1.4, 0 }, { 1, 0 }, h_) h.eq(t, nil) h.near(facing, -1, 1e-9)
  _, facing = trunk.stand({ 1.4, 0 }, { 0.05, 0.05 }, h_) h.eq(facing, 1, 'down at what you hold')
  h.eq(trunk.stand({ 2.6, 0 }, { -1, 0 }, h_) > near, true, 'too far')
  h.eq((trunk.stand({ 0.2, 0.5 }, { 1, 0 }, h_)), 0, 'on its bed')
end

-- Its place, or the boot you look into?
function T.set_in_or_loaded()
  local gearbox, half = { 0, -0.9, 0.5 }, { 0.3, 0.45, 0.25 }
  local function look(e, at) local x, y, z = at[1] - e[1], at[2] - e[2], at[3] - e[3] local l = math.sqrt(x * x + y * y + z * z) return { x / l, y / l, z / l } end
  local beside, tail = { 1.75, 0, 1.6 }, { 0, 3.2, 1.6 }
  h.eq(setin.loaded(beside, look(beside, { 0, 0, 0.6 }), gearbox, half, nil), false, 'a van on the jack: its bed is over the gearbox')
  h.eq(setin.loaded(beside, look(beside, { 0, 0, 0.6 }), gearbox, half, 'Jack up the car first'), true, 'not on the jack: it can only be put on the bed')
  local far = { 1.75, 2.0, 1.6 }
  h.eq(setin.loaded(far, look(far, { 0, 1.9, 0.6 }), gearbox, half, nil), true, 'you stand by the far end of the bed')
  h.eq(setin.loaded(tail, look(tail, { 0, 1.8, 0.7 }), { 0, -1.4, 0.6 }, { 0.35, 0.4, 0.35 }, nil), true, 'an engine, before the open boot')
end

function T.the_eyes_meet_it()
  local X, Y, Z = { 1, 0, 0 }, { 0, 1, 0 }, { 0, 0, 1 }
  h.near(setin.meets({ 0, 0, 0 }, { 0, 1, 0 }, { 0, 3, 0 }, X, Y, Z, { 0.5, 0.5, 0.5 }), 2.5, 1e-9)
  h.eq(setin.meets({ 0, 0, 0 }, { 0, 1, 0 }, { 0.6, 3, 0 }, X, Y, Z, { 0.5, 0.5, 0.5 }), nil)
  assert(setin.meets({ 0, 0, 0 }, { 0, 1, 0 }, { 0.6, 3, 0 }, X, Y, Z, { 0.5, 0.5, 0.5 }, 0.15), 'a near miss')
  h.eq(setin.meets({ 0, 0, 0 }, { 0, 1, 0 }, { 0, -3, 0 }, X, Y, Z, { 0.5, 0.5, 0.5 }), nil, 'behind you')
end

function T.nut_by_nut_and_what_is_done_stays_done()
  local l = { n = 0, of = units.nuts('engine') }
  h.eq(setin.words(l), 'loose') h.eq(setin.dots(l).n, 0) h.eq(setin.dots(l).of, 9)
  local s, nuts, r = 0, 0, nil
  repeat
    r = setin.turn(l, 0.02)
    s = s + 0.02
    if r then nuts = nuts + 1 end
    if nuts == 4 and l.t == 0 then h.eq(setin.dots(l).n, 4) end
  until r == 'done' or s > 60
  h.eq(nuts, 9) h.near(s, 9 * setin.NUT_S, 0.3)
  -- let go of in the middle: it goes on where it was
  l = { n = 2, of = 4 }
  h.eq(setin.turn(l, setin.NUT_S * 0.6), nil) h.eq(setin.turn(l, setin.NUT_S * 0.6), 'nut') h.eq(l.n, 3)
  -- by hand: three times as long
  l, s = { n = 0, of = units.nuts('wheel_FL') }, 0
  repeat r = setin.turn(l, 0.02, true) s = s + 0.02 until r == 'done' or s > 60
  h.near(s, units.nuts('wheel_FL') * setin.NUT_S * setin.HAND_X, 0.3)
end

function T.the_car_is_made_anew_under_the_last_nut()
  local l = { n = 7, of = 9, t = 0.9 }
  h.eq(setin.last(l), false, 'not the last one') l.n, l.t = 8, 0
  h.eq(setin.last(l), false, 'you hear it begin') setin.turn(l, setin.LAST_K * setin.NUT_S + 0.01)
  h.eq(l.n, 8) h.eq(setin.last(l), true)
end

function T.it_waits_grey_with_a_reason()
  local d = units.byId
  h.eq(setin.wait(d.wheel_FL, false, nil), 'Jack up the car first') h.eq(setin.wait(d.wheel_FL, true, nil), nil)
  h.eq(setin.wait(d.engine, false, 'Open the hood first'), 'Open the hood first') h.eq(setin.wait(d.engine, false, nil), nil)
  h.eq(setin.instead(d.gearbox, { engine = true }), 'Bolt on the engine first') h.eq(setin.instead(d.gearbox, {}), nil)
  h.eq(setin.instead(d.engine, { engine = true }), 'Another one is already in place')
  h.eq(setin.instead(d.bumper_F, { engine = true }), nil)
end

function T.the_car_moves_and_it_falls_out()
  h.eq(setin.gone({ 0, 0 }, { 0.1, 0.1 }, 0.2), false, 'it settled a little')
  h.eq(setin.gone({ 0, 0 }, { 0.4, 0 }, 0), true, 'pushed') h.eq(setin.gone({ 0, 0 }, { 0, 0 }, 2), true, 'driven')
end

function T.put_down_on_clear_ground()
  local x, y = setin.room({ 0.35, 0.4 }, {})
  h.eq(x, 0) h.near(y, 0.95, 1e-9, 'before your feet')
  -- a car right before you: beside it, not in it
  local car = { 0, 2.0, 0.9, 1.4 }
  x, y = setin.room({ 0.35, 0.4 }, { car })
  assert(x and (math.abs(x) > 0.9 + 0.35 or y > 2.0 + 1.4 + 0.4), string.format('%.2f %.2f', x, y))
  h.eq(setin.room({ 0.35, 0.4 }, {}, function() return false end), nil, 'a wall all round')
end

-- (24 December 2026: with a Piccolina's engine out, a new one went in through its shut lid: the car had forgotten which one is over its bay)
function T.the_lid_over_a_part_is_found_by_where_it_sits()
  local box = { bonnet = { -0.6, 0.6, 1.0, 1.7 }, boot = { -0.6, 0.6, -1.7, -0.8 }, door_FL = { 0.5, 0.8, -0.6, 0.5 }, tailgate = { -0.6, 0.6, 1.5, 1.6 } }
  local function lids(...) local out = {} for _, id in ipairs({ ... }) do out[#out + 1] = { id = id, kind = id:find('door') and 'door' or id, state = 'shut' } end return out end
  local function over(c, list) local l = setin.under(c, list, function(o) return box[o.id] end) return l and l.id end
  h.eq(over({ 0, 1.3, 0.4 }, lids('door_FL', 'boot', 'bonnet')), 'bonnet', 'an engine at the rear')
  h.eq(over({ 0, -1.6, 0.4 }, lids('door_FL', 'boot', 'bonnet')), 'boot', 'a radiator in front of it')
  h.eq(over({ 0, -1.78, 0.4 }, lids('boot')), 'boot', 'right at its edge')
  h.eq(over({ 0, 0, 0.4 }, lids('door_FL', 'boot', 'bonnet')), nil, 'under the cab: none')
  h.eq(over({ 0.6, 0, 0.4 }, lids('door_FL')), nil, 'a door is no lid over anything')
  local gone = lids('boot') gone[1].state = 'gone'
  h.eq(over({ 0, -1.6, 0.4 }, gone), nil)
end

-- A wheel off the left side goes on the right with its face outward: half a turn. At the hub, as that hangs; anything else at its own place, as the car stands.
function T.a_wheel_of_the_other_side_has_its_face_outward()
  local items = require('beamngFishing/items')
  local was, roomFor, before = be, items.roomFor, items.before
  be = { getObjectByID = function() return {} end }
  local f = { x = vec3(1, 0, 0), y = vec3(0, 1, 0), z = vec3(0, 0, 1), o = vec3(100, 50, 0), origin = vec3(100, 50, 0) }
  setin.setup({ on = function() end }, { frameOf = function() return f end, hub = function(_, w) return vec3(w == 'FR' and -1 or 1, 2, 3) end })
  local function at(place, unit) return setin.where(1, { wheel = place }, { unit = unit, at = { 0, 0, 0 } }) end
  local ok, e = pcall(function()
    local p, x, y = at('FL', 'wheel_FL')
    h.eq(p.x, 1) h.eq(x.x, 1, 'its own side') h.eq(y.y, 1)
    p, x, y = at('FR', 'wheel_FL')
    h.eq(p.x, -1, 'at that hub') h.eq(x.x, -1, 'turned round') h.eq(y.y, -1)
    p, x = at('FL', 'wheel_RL')
    h.eq(x.x, 1, 'a rear one of the same side: as it is')
  end)
  be, items.roomFor, items.before = was, roomFor, before
  assert(ok, e)
end

return T
