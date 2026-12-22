local water = require('beamngFishing/water')
local h = require('helpers')
local T = {}

local function block(x, y, z, size, angleDeg)
  local a = math.rad(angleDeg or 0)
  return { x = x, y = y, z = z, hx = size / 2, hy = size / 2, depth = 50,
    ax = { x = math.cos(a), y = math.sin(a) }, ay = { x = -math.sin(a), y = math.cos(a) }, n = { x = 0, y = 0, z = 1 } }
end

function T.kinds()
  h.eq(water.kindOfName('bngEarthSea_512_3_4', 'WaterBlock'), 'sea')
  h.eq(water.kindOfName('bngEarthSea_L64_1_2_105', 'WaterBlock'), 'lake')
  h.eq(water.kindOfName('bngEarthRiver_R1_2_3_0_5', 'River'), 'river')
  h.eq(water.kindOfName('Ocean', 'WaterPlane'), 'sea')
  h.eq(water.kindOfName('river_01', 'WaterBlock'), 'river')
  h.eq(water.kindOfName('pond', 'WaterBlock'), 'lake')
  h.eq(water.kindOfName('', 'WaterPlane'), 'sea')
  h.eq(water.kindOfName('', 'River'), 'river')
end

function T.blockInsideOutside()
  local b = block(100, 50, 3, 20)
  h.near(water.blockSurface(b, { x = 105, y = 55 }), 3, 1e-9, 'inside')
  assert(water.blockSurface(b, { x = 111, y = 50 }) == nil, 'outside in x')
  assert(water.blockSurface(b, { x = 100, y = 39 }) == nil, 'outside in y')
end

function T.rotatedBlock()
  local b = block(0, 0, 0, 10, 45)
  -- turned 45 degrees: a corner points along x (reaching 7.07 m), an edge faces (1, 1)
  assert(water.blockSurface(b, { x = 6.5, y = 0 }) ~= nil, 'toward the corner')
  assert(water.blockSurface(b, { x = 4.5, y = 4.5 }) == nil, 'past the turned edge')
end

function T.tiltedSurface()
  local b = block(0, 0, 10, 100)
  b.n = { x = 0.01, y = 0, z = math.sqrt(1 - 1e-4) }
  local z = water.blockSurface(b, { x = 40, y = 0 })
  assert(z < 10 and z > 9.5, 'tilted surface ' .. z)
end

function T.planeIsEverywhere()
  local b = { x = 0, y = 0, z = -1, infinite = true, n = { x = 0, y = 0, z = 1 } }
  h.near(water.blockSurface(b, { x = 1e5, y = -1e5 }), -1, 1e-9, 'far off')
end

function T.river()
  local nodes = { { 0, 0, 10, 10, 2 }, { 100, 0, 8, 20, 4 } }
  local z, depth, d = water.riverAt(nodes, { x = 50, y = 6 })
  h.near(z, 9, 1e-9, 'halfway surface')
  h.near(depth, 3, 1e-9, 'halfway depth')
  h.near(d, 6, 1e-9, 'off the centreline')
  assert(water.riverAt(nodes, { x = 50, y = 8 }) == nil, 'past the bank (half width 7.5)')
  assert(water.riverAt(nodes, { x = -10, y = 0 }) == nil, 'before its start')
end

function T.bestTakesTheHighestSurface()
  local blocks = { block(0, 0, 0, 100), block(0, 0, 2, 10) }
  blocks[1].kind, blocks[2].kind = 'sea', 'lake'
  local w = water.best(blocks, {}, { x = 1, y = 1 })
  h.eq(w.kind, 'lake')
  h.eq(water.best(blocks, {}, { x = 30, y = 0 }).kind, 'sea')
  local rivers = { r = { nodes = { { -50, 0, 5, 6, 1 }, { 50, 0, 5, 6, 1 } } } }
  h.eq(water.best(blocks, rivers, { x = 1, y = 1 }).kind, 'river')
  assert(water.best({}, {}, { x = 0, y = 0 }) == nil, 'no water')
end

return T
