-- ajar.lua: how far a boot lid stays open over what stands up out of the boot. A saloon's flat lid, hinged at its front, and an estate's tailgate, hinged at the roof.
require('stubs')
local h = require('helpers')
local ajar = require('beamngFishing/ajar')
local T = {}

local function flat(x, y0, y1, z) return { { -x, y0, z, x, y0, z, x, y1, z }, { -x, y0, z, x, y1, z, -x, y1, z } } end
local function box(x, y, z, w, l, high) return { x = x, y = y, z = z, w = w, l = l, h = high } end

function T.aFlatLidOverAnEngine()
  local lid = ajar.lid(flat(0.7, 1.2, 2.2, 0.9), { -0.6, 1.2, 0.9 }, { 0.6, 1.2, 0.9 })
  h.eq(ajar.need(lid, { box(0, 1.8, 0.5, 0.5, 0.5, 0.3) }), 0, 'under it: it shuts') h.eq(ajar.need(lid, {}), 0)
  -- 20 cm over the lid, its front edge 35 cm from the hinge
  local rad = ajar.need(lid, { box(0, 1.8, 0.5, 0.5, 0.5, 0.6) })
  h.near(rad, math.atan(0.2 / 0.35), 0.06)
  assert(ajar.need(lid, { box(0, 1.9, 0.5, 0.5, 0.3, 0.6) }) < rad, 'farther back it need not open so far')
  h.near(ajar.need(lid, { box(0, 1.8, 0.5, 0.5, 0.5, 0.6), box(0.4, 1.4, 0.5, 0.2, 0.2, 0.1) }), rad, 1e-9, 'the highest counts')
  h.near(ajar.need(lid, { box(0, 1.8, 0.5, 0.5, 0.5, 0.6) }, 0.2), 0.2, 1e-9, 'no farther than it opens')
  h.eq(ajar.need(lid, { box(0, 3.0, 0.5, 0.5, 0.5, 0.9), { long = true }, false }), 0, 'behind it, a rod, one with no place: not its business')
  -- the hinge named the other way round is the same hinge
  local other = ajar.lid(flat(0.7, 1.2, 2.2, 0.9), { 0.6, 1.2, 0.9 }, { -0.6, 1.2, 0.9 })
  h.near(ajar.need(other, { box(0, 1.8, 0.5, 0.5, 0.5, 0.6) }), rad, 0.03)
  -- turned askew it reaches nearer to the hinge
  local askew = box(0, 1.8, 0.5, 0.5, 0.5, 0.6) askew.yaw = math.rad(45)
  assert(ajar.need(lid, { askew }) > rad)
end

function T.aTailgate()
  local gate = { { -0.6, 2.0, 1.3, 0.6, 2.0, 1.3, 0.6, 2.3, 0.6 }, { -0.6, 2.0, 1.3, 0.6, 2.3, 0.6, -0.6, 2.3, 0.6 } }
  local lid = ajar.lid(gate, { -0.5, 2.0, 1.3 }, { 0.5, 2.0, 1.3 })
  h.eq(ajar.need(lid, { box(0, 1.7, 0.5, 0.5, 0.5, 0.4) }), 0, 'inside')
  local rad = ajar.need(lid, { box(0, 2.2, 0.6, 0.5, 0.6, 0.3) })
  assert(rad > 0.3 and rad < 1.0, 'it stands out at the back: ' .. rad)
  h.eq(ajar.lid({}, { 0, 0, 0 }, { 1, 0, 0 }), nil)
end

-- (the Covet's: its latch is on the lower plate, whose far edge, 74 cm up, was taken for the hinge; the glass goes on to the roof. The pickup's: hinged at its foot)
function T.whereItReallyHangs()
  local hatch = { { -0.7, 1.75, 0.74, 0.7, 1.75, 0.74, 0.7, 1.8, 0.5 }, { -0.6, 1.35, 1.28, 0.6, 1.35, 1.28, 0.7, 1.75, 0.74 } }
  local a, b = ajar.hinge(hatch, { 0.7, 1.75, 0.74 }, { -0.7, 1.75, 0.74 })
  h.near(a[2], 1.35, 1e-9) h.near(a[3], 1.28, 1e-9) h.near(b[2], 1.35, 1e-9) assert(math.abs(a[1] - b[1]) > 1)
  a = { -0.5, 1.2, 0.9 }
  h.eq(ajar.hinge(flat(0.7, 1.2, 2.2, 0.9), a, { 0.5, 1.2, 0.9 }), a, "a saloon's: as it is said")
  local gate = { { -0.8, 2.52, 0.72, 0.8, 2.52, 0.72, 0.8, 2.55, 1.2 }, { -0.8, 2.52, 0.72, 0.8, 2.55, 1.2, -0.8, 2.55, 1.2 } }
  h.eq(ajar.hinge(gate, { 0.8, 2.52, 0.73 }, { -0.8, 2.52, 0.73 }), nil, 'it comes down')
  h.eq(ajar.hinge(gate, { 0.8, 2.52, 0.73 }, { 0.8, 2.52, 1.2 }), nil, 'a van\'s door')
end

return T
