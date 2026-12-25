-- What lies in a car weighs on it (lua/vehicle/extensions/bfishLoad.lua): the kilos on the nodes nearest to the thing, all of them, off again when it's out, there again after a reset.
require('stubs')
local h = require('helpers')
local T = {}

local function car()
  local nodes, mass, cid = {}, {}, 0
  for x = -2, 2 do for y = -8, 8 do nodes[cid] = { cid = cid, pos = vec3(x * 0.35, y * 0.28, 0.4), partOrigin = 'x_body' } mass[cid] = 3 cid = cid + 1 end end
  nodes[cid] = { cid = cid, pos = vec3(0, 1.9, 0.9), partOrigin = 'x_trunk' } mass[cid] = 1
  nodes[cid + 1] = { cid = cid + 1, pos = vec3(0, 1.9, 0.3), partOrigin = 'x_wheel_RL' } mass[cid + 1] = 1
  _G.v = { data = { nodes = nodes } }
  _G.obj = { getNodeMass = function(_, c) return mass[c] end, setNodeMass = function(_, c, m) mass[c] = m end }
  local M = dofile(ROOT .. '/mod/beamng_fishing/lua/vehicle/extensions/bfishLoad.lua')
  local function sums()
    local kg, y, x = 0, 0, 0
    for c, m in pairs(mass) do local more = m - (c >= cid and 1 or 3) kg, y, x = kg + more, y + more * nodes[c].pos.y, x + more * nodes[c].pos.x end
    return kg, kg > 1e-6 and y / kg or 0, kg > 1e-6 and x / kg or 0
  end
  return M, sums, mass, cid
end

function T.allOfItWhereItLies()
  local M, sums, mass, lid = car()
  M.set({ { 0.2, 1.7, 0.8, 253 } })
  local kg, y, x = sums()
  h.near(kg, 253, 1e-6) h.near(y, 1.7, 0.15, 'over the rear axle and behind it') h.near(x, 0.2, 0.12)
  h.eq(mass[lid], 1, 'not on the lid') h.eq(mass[lid + 1], 1, 'nor on a wheel')
  local most = 0
  for _, m in pairs(mass) do most = math.max(most, m) end
  assert(most < 60, 'no node carries it alone: ' .. most)
  M.set({ { 0.2, 1.7, 0.8, 253 }, { 0, 0.4, 0.5, 20 } })
  h.near((sums()), 273, 1e-6) M.set({ { 0, 0.4, 0.5, 20 } })
  kg, y = sums() h.near(kg, 20, 1e-6) h.near(y, 0.4, 0.15)
  M.set({}) h.near((sums()), 0, 1e-9, 'as light as it was')
end

-- (two nodes that are caught share one mass in the engine: a few grams on one of them, and the latch tears)
function T.notOnALatch()
  local M, sums, mass = car()
  local near, hitch, post                                    -- the three nodes right where the thing lies
  for c, n in pairs(v.data.nodes) do
    if n.partOrigin == 'x_body' and math.abs(n.pos.y - 1.96) < 0.01 then
      if math.abs(n.pos.x) < 0.01 then near = c elseif math.abs(n.pos.x - 0.35) < 0.01 then hitch = c elseif math.abs(n.pos.x + 0.35) < 0.01 then post = c end
    end
  end
  assert(near and hitch and post)
  local hadB, hadT = rawget(_G, 'beamstate'), rawget(_G, 'tableFromHeaderTable')
  _G.beamstate = { nodeNameMap = { r4 = near, post = post } }
  _G.tableFromHeaderTable = function(t) return t end
  v.data.tailgateCoupler = { couplerNodes = { { cid1 = 't7', cid2 = 'r4' }, { cid1 = 't8', cid2 = { 'post' } } } }
  v.data.nodes[hitch].couplerTag = 'tow'
  M.set({ { 0, 1.96, 0.5, 253 } })
  _G.beamstate, _G.tableFromHeaderTable = hadB, hadT
  h.eq(mass[near], 3, "not on the tailgate's catch") h.eq(mass[post], 3, 'nor on one of several') h.eq(mass[hitch], 3, 'nor on the hitch')
  h.near((sums()), 253, 1e-6, 'all of it all the same')
end

function T.afterAReset()
  local M, sums, mass, lid = car()
  M.set({ { 0, 1.7, 0.8, 100 } })
  for c in pairs(mass) do mass[c] = c >= lid and 1 or 3 end
  M.onReset() h.near((sums()), 100, 1e-6) M.set({}) h.near((sums()), 0, 1e-9)
end

return T
