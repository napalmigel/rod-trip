-- What a car is put together with besides its beams: couplers. A Bolide's subframes hang on its body by twenty of them, a Sunburst's struts by four, a limousine's halves, a Wigeon's back window, a race
-- truck's panels. The model names them by tags (a node's couplerTag looks for the node with that tag) and the game closes them as a car comes into the world.
-- obj:commitLoad() opens every coupler of a car and tells nobody, its own list (beamstate.attachedCouplers) goes on having them all. In the console's physics (tools/dev/bench/cars.py) a Bolide and a Scintilla
-- lost their engine and axles by it, 800 joints torn, and a Sunburst's struts came loose without a word; the game itself is kinder, but not always. (25 December 2026.) So whoever calls it says which are closed again, in the same call: bfishShop.lua, bfishWreck.lua.
-- The latches of doors and lids are no part of this: they have controllers, and those two files see to them; which of its places one is in, nearest() says.
local M = {}

M.NEAR_M = 0.005            -- m between the two halves: they're one. More, and it has let go
M.START_M = 0.1             -- m from which the game closes one at birth, if the model doesn't say

-- The pairs a car is made with: { { a, b (cids), n = the node that has the coupler, start = m it's closed from } ... }. nodes: v.data.nodes. Pure.
function M.pairs(nodes)
  local by, out = {}, {}
  for _, n in pairs(nodes or {}) do
    if n.cid and n.pos and type(n.tag) == 'string' and n.tag ~= '' then
      by[n.tag] = by[n.tag] or {}
      table.insert(by[n.tag], n)
    end
  end
  for _, n in pairs(nodes or {}) do
    local start = n.cid and n.pos and n.couplerTag and tonumber(n.couplerStartRadius)
    local best, far = nil, start or 0
    for _, q in ipairs(start and by[n.couplerTag] or {}) do
      local d = math.sqrt((n.pos.x - q.pos.x) ^ 2 + (n.pos.y - q.pos.y) ^ 2 + (n.pos.z - q.pos.z) ^ 2)
      if q.cid ~= n.cid and d <= far then best, far = q, d end
    end
    if best then out[#out + 1] = { n.cid, best.cid, n = n, start = start } end
  end
  table.sort(out, function(p, q) return p[1] < q[1] end)
  return out
end

-- The two halves of a latch (p: one of its couplerNodes) as they stand: a, b, how far apart (m). It may have several places to be in, the notches of a semi's fifth wheel, 24 cm from one to the next: the
-- nearest is the one it's in. (The first within reach, taken before, was the notch beside it, and 13 MN pulled it there: 780 joints.)
function M.nearest(p)
  local a, b, far = beamstate.nodeNameMap[p.cid1], nil, nil
  for _, to in ipairs(type(p.cid2) == 'table' and p.cid2 or { p.cid2 }) do
    local c = beamstate.nodeNameMap[to]
    local d = a and c and obj:nodeLength(a, c)
    if d and (not far or d < far) then b, far = c, d end
  end
  return a, b, far
end

-- Let go for good, also one that's only on its way together.
function M.open(list)
  for _, e in ipairs(list) do
    obj:detachCoupler(e[1], 0)
    obj:detachCoupler(e[2], 0)
  end
end

-- obj:commitLoad(), and these closed again as the game closes them.
function M.commit(list)
  obj:commitLoad()
  for _, e in ipairs(list) do
    local n = e.n
    obj:attachLocalCoupler(e[1], e[2], tonumber(n.couplerStrength) or 1000000, math.max(e.start or M.START_M, 2 * M.NEAR_M), tonumber(n.couplerLockRadius) or 0.025, tonumber(n.couplerLatchSpeed) or 0.3, true)
  end
end

return M
