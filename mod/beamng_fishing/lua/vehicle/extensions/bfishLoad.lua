-- What lies in a car weighs on it: a V8 in the boot pulls the tail down, and the car steers and brakes like that. What's packed is no physical thing (beamngFishing/outing.lua), so its
-- kilos go into the car's own metal, into the nodes of its body nearest to where the thing lies: real mass, not a push down, so it's there in a bend and under the brakes as well.
--   set({ { x, y, z, kg } ... })    all that's in it now, places in the car's own frame (jbeam's: x left, y rear, z up); {}: empty again
-- Loaded into a car by outing.lua, which tells it anew whenever something changes or the car is made anew; a reset it mends itself.
-- share is pure (tests/test_load.lua).
local M = {}

M.NODES = 14                 -- so many nodes carry a thing
M.FLAT = 0.35                -- how much a node's height counts against how far it is, seen from above
M.MOST = 12                  -- kg on a node at most for each thing's share: more, and it's spread wider

local added = {}             -- node -> kg of ours on it
local now = {}               -- what's in it, as last told

-- nodes: { { cid, x, y, z } ... }, loads: { { x, y, z, kg } ... }. Returns node -> kg. The nearest carry most, and never one alone: a floor bears it, not a point.
function M.share(nodes, loads)
  local out = {}
  for _, l in ipairs(loads) do
    local kg = tonumber(l[4]) or 0
    if kg > 0 and nodes[1] then
      local by = {}
      for i, n in ipairs(nodes) do by[i] = { n[1], (n[2] - l[1]) ^ 2 + (n[3] - l[2]) ^ 2 + (M.FLAT * (n[4] - l[3])) ^ 2 } end
      table.sort(by, function(a, b) if a[2] ~= b[2] then return a[2] < b[2] end return a[1] < b[1] end)
      local n = math.min(#by, math.max(M.NODES, math.ceil(kg / M.MOST)))
      local sum = 0
      for i = 1, n do by[i][3] = 1 / (0.04 + by[i][2]) sum = sum + by[i][3] end
      for i = 1, n do out[by[i][1]] = (out[by[i][1]] or 0) + kg * by[i][3] / sum end
    end
  end
  return out
end

-- The nodes something is latched or coupled to: a lid's catch, a door's, a hitch. Two that are caught share one mass in the engine, the mean of theirs: a few grams more on one of them,
-- and the latch tears (seen on a Cherrier FCV: its tailgate sprang open over a booklet).
local function caught()
  local out = {}
  local names = beamstate and beamstate.nodeNameMap or {}
  for _, n in pairs(v.data.nodes) do if n.tag or n.couplerTag then out[n.cid] = true end end
  for _, d in pairs(v.data) do
    if type(d) == 'table' and type(d.couplerNodes) == 'table' then
      local ok, list = pcall(tableFromHeaderTable, d.couplerNodes)
      for _, p in ipairs(ok and list or {}) do
        for _, one in ipairs({ p.cid1, p.cid2 }) do
          for _, name in ipairs(type(one) == 'table' and one or { one }) do if names[name] then out[names[name]] = true end end
        end
      end
    end
  end
  return out
end

-- The nodes that can carry something: the body's, a frame's, a bed's; not a wheel, a lid, a bumper, an engine, nor one that a latch holds.
local function bearers()
  local good, any, held = {}, {}, caught()
  for _, n in pairs(v.data.nodes) do
    local part = tostring(n.partOrigin or ''):lower()
    if n.pos and not n.wheelID and not held[n.cid] and part ~= '' and not part:find('wheel') and not part:find('tire') and not part:find('occupant') then
      local p = { n.cid, n.pos.x, n.pos.y, n.pos.z }
      any[#any + 1] = p
      if (part:find('body') or part:find('frame') or part:find('bed') or part:find('chassis')) and not part:find('glass') then good[#good + 1] = p end
    end
  end
  return #good >= M.NODES and good or any
end

local function put()
  local want = #now > 0 and M.share(bearers(), now) or {}
  for cid, kg in pairs(added) do if not want[cid] then obj:setNodeMass(cid, obj:getNodeMass(cid) - kg) added[cid] = nil end end
  for cid, kg in pairs(want) do
    obj:setNodeMass(cid, obj:getNodeMass(cid) - (added[cid] or 0) + kg)
    added[cid] = kg
  end
end

function M.set(loads)
  now = type(loads) == 'table' and loads or {}
  put()
end
-- (a reset gives every node its own mass back)
function M.onReset()
  added = {}
  put()
end

return M
