-- A small piece of a car as a thing of its own (trip/parts.lua's piece): what it weighs, what it looks like. (Every part of three cars, made by the game's own loader: tools/dev/loose_offline.lua.)
require('stubs')
local h = require('helpers')
local parts = require('beamngFishing/trip/parts')
local T = {}

local function car(nodes, bodies)
  return { nodes = nodes or {}, flexbodies = bodies or {}, wheels = {}, activeParts = { ['/a/ecu/'] = 'ecu_race', ['/a/ecu/chip/'] = 'chip', ['/a/other/'] = 'other' },
    activePartsData = { ecu_race = { information = { value = 3000 } }, chip = { information = { value = 600 } }, other = { information = { value = 99 } } } }
end
local function p(more)
  local e = { id = 'ecu', kind = 'ecu', name = 'ECU', path = '/a/ecu/', part = 'ecu_race', slot = { chosenPartName = 'ecu_race', path = '/a/ecu/', children = { chip = { chosenPartName = 'chip', path = '/a/ecu/chip/' } } } }
  for k, v in pairs(more or {}) do e[k] = v end
  return e
end

function T.what_has_no_metal_and_no_shape_comes_in_a_box()
  local r = parts.piece(car(), p(), { kg = 0.7 }, 'toy', { cond = 1 })
  h.eq(r.piece, 'ecu') h.eq(r.unit, nil) h.eq(r.part, 'ecu_race') h.eq(r.kg, 0.7) h.eq(r.value, 3600)
  h.eq(r.worth, parts.worth(3600, 1))
  h.eq(#r.look, 1) h.eq(r.look[1].mesh, parts.CARTON)
  for k = 1, 3 do h.near(r.look[1].s[k], 2 * r.half[k], 1e-9) end
  assert(not r.big and r.cells[1] <= 2)
  h.eq(r.tree.children.chip.chosenPartName, 'chip')
  local heavy = parts.piece(car(), p(), { kg = 45 }, 'toy', { cond = 0.5 })
  assert(heavy.big and heavy.half[1] > r.half[1])
end

function T.what_has_is_itself()
  local d = car({ { nodeWeight = 3, pos = { x = 0, y = 0, z = 0 }, partPath = '/a/ecu/' }, { nodeWeight = 5, pos = { x = 1, y = 0.2, z = 0 }, partPath = '/a/ecu/' } },
    { { mesh = 'thing', partPath = '/a/ecu/', _group_nodes = { 1 }, pos = {}, rot = {} } })
  local r = parts.piece(d, p(), { kg = 0.7 }, 'toy', { cond = 1 })
  h.eq(r.kg, 8) h.eq(r.look[1].mesh, 'thing') h.near(r.half[1], 0.5, 1e-9)
end

function T.one_for_both_sides_is_two()
  local d = car({ { nodeWeight = 5, pos = { x = 0, y = 0, z = 0 }, partPath = '/a/ecu/' } })
  local r = parts.piece(d, p({ paths = { '/a/ecu/', '/b/ecu/' } }), { kg = 5 }, 'toy', { cond = 1 })
  h.eq(r.kg, 10) h.eq(r.value, 7200)
end

function T.a_pair_lies_together_and_not_as_it_sits_on_a_car()
  local function node(x, y) return { nodeWeight = 1, pos = { x = x, y = y, z = 0 }, partPath = '/a/ecu/' } end
  local d = car({ node(0.8, -0.7), node(0.9, 0.7), node(-0.8, -0.7), node(-0.9, 0.7) },
    { { mesh = 'left', partPath = '/a/ecu/', _group_nodes = { 1, 2 }, pos = {}, rot = {} }, { mesh = 'right', partPath = '/a/ecu/', _group_nodes = { 3, 4 }, pos = {}, rot = {} } })
  local alone = parts.piece(d, p(), { kg = 5 }, 'toy', { cond = 1 })
  h.near(alone.half[1], 0.9, 1e-9)                     -- (no pair: left as it is)
  local r = parts.piece(d, p(), { kg = 5, set = true }, 'toy', { cond = 1 })
  assert(r.half[1] <= 0.5, r.half[1])
  local l, rr = r.look[1].p[1], r.look[2].p[1]
  assert(l < alone.look[1].p[1] - 0.6 and rr > alone.look[2].p[1] + 0.6, 'both to the middle')
  h.near(l + rr, 0, 1e-9)
  -- both hung on all of its nodes: their names tell
  d.flexbodies[1].mesh, d.flexbodies[2].mesh = 'kit_L', 'kit_R'
  d.flexbodies[1]._group_nodes, d.flexbodies[2]._group_nodes = { 1, 2, 3, 4 }, { 1, 2, 3, 4 }
  local both = parts.piece(d, p(), { kg = 5, set = true }, 'toy', { cond = 1 })
  assert(both.look[1].p[1] < -0.5 and both.look[2].p[1] > 0.5 and both.half[1] <= 0.5)
  h.near(r.half[2], 0.7, 1e-9)
end

function T.what_hangs_on_it_is_no_part_of_it()
  local r = parts.piece(car(), p(), { kg = 1 }, 'toy', { cond = 1, without = { ['/a/ecu/chip/'] = true } })
  h.eq(r.value, 3000) h.eq(r.tree.children.chip.chosenPartName, '')
end

return T
