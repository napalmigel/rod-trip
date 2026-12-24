-- Which of a car's windows and panels are broken away (beamngFishing/sight.lua asks: through one that's gone you reach in). A window is a
-- part whose beams carry a 'break' deform group; the game notes the beam that set the group off. A panel's collision triangle is gone once
-- its beams are. Many a door has its window's triangles for its own (the pane itself has none): those between the pane's nodes, in the upper half
-- of them (the lower half is the door's skin). broken() answers beamngFishing_core.sight.brokenIs(id, { part, ... }, { triangle, ... }).
local M = {}

local groups = nil          -- part -> { its glass's deform groups }
local panes = {}            -- part -> { the triangles of another part that are its pane }

local function learn()
  groups, panes = {}, {}
  local at, own = {}, {}
  for _, b in pairs(v.data.beams or {}) do
    local g, part = b.deformGroup, b.partOrigin
    if g and part and tostring(part):lower():find('glass') or g and part and tostring(part):lower():find('wind') then
      groups[part] = groups[part] or {}
      for _, name in ipairs(type(g) == 'table' and g or { g }) do groups[part][name] = true end
      at[part] = at[part] or {}
      at[part][b.id1], at[part][b.id2] = true, true
    end
  end
  for _, t in pairs(v.data.triangles or {}) do if t.partOrigin then own[t.partOrigin] = true end end
  for part, set in pairs(at) do
    if not own[part] and tostring(part):lower():find('glass') then
      local lo, hi = math.huge, -math.huge
      for id in pairs(set) do
        local n = v.data.nodes[id]
        if n and n.pos then lo, hi = math.min(lo, n.pos.z), math.max(hi, n.pos.z) end
      end
      local list = {}
      for _, t in pairs(v.data.triangles or {}) do
        if t.cid and t.id1 and set[t.id1] and set[t.id2] and set[t.id3] then
          local z = (v.data.nodes[t.id1].pos.z + v.data.nodes[t.id2].pos.z + v.data.nodes[t.id3].pos.z) / 3
          if z > (lo + hi) / 2 then list[#list + 1] = t.cid end
        end
      end
      panes[part] = list
    end
  end
end

function M.broken()
  if not groups then learn() end
  local hit, out, tris = beamstate and beamstate.deformGroupsTriggerBeam or {}, {}, {}
  for part, list in pairs(groups) do
    for name in pairs(list) do
      if hit[name] then
        out[#out + 1] = string.format('%q', part)
        for _, cid in ipairs(panes[part] or {}) do tris[#tris + 1] = cid end
        break
      end
    end
  end
  -- (what the workshop has taken off out of sight is in nobody's way: bfishShop.lua)
  local away = rawget(_G, 'bfishShop') and bfishShop.away
  if away then
    for _, t in pairs(v.data.triangles or {}) do
      if t.cid and t.id1 and away(t.partPath or v.data.nodes[t.id1] and v.data.nodes[t.id1].partPath) then tris[#tris + 1] = t.cid end
    end
  end
  if beamstate and beamstate.isTriangleBroken then
    for _, t in pairs(v.data.triangles or {}) do if t.cid and t.beamCount and not t.wheelID and beamstate.isTriangleBroken(t.cid) then tris[#tris + 1] = t.cid end end
  end
  obj:queueGameEngineLua(string.format('if beamngFishing_core and beamngFishing_core.sight then beamngFishing_core.sight.brokenIs(%d,{%s},{%s}) end', obj:getId(),
    table.concat(out, ','), table.concat(tris, ',')))
end

return M
