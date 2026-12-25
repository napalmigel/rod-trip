-- The models in the world: the rod's parts, the float, the fish, the splashes and ripples, each a TSStatic of ours
-- (no collision, not saved) moved every frame (onPreRender), and the line drawn between the rod's tip and the float.
-- Game only. The models and their materials: art/shapes/beamngFishing (tools/assets/build.py).
local motes = require('beamngFishing/motes')
local M = { motes = motes }

M.DIR = '/art/shapes/beamngFishing/'
M.MATERIALS = M.DIR .. 'main.materials.json'
M.PACKED_MATERIALS = '/vehicles/bfish_item/main.materials.json'   -- (the packed things' models: the items' own)
M.LINE_R = 0.0016               -- the line's radius (m): a thin cylinder reads better than a 1 px line
M.LINE_NEAR_R = 0.0005          -- ... and before your eyes, along the rod
M.EFFECTS = 16                  -- ripples, boils and splashes at once

local objs = {}                 -- key -> { id, shape }
local effects = {}              -- { kind, pos, t, life, size }
local materialsLoaded = false
local C_LINE = ColorF and ColorF(0.95, 0.95, 0.9, 0.85)
local C_LINE_TIGHT = ColorF and ColorF(1, 0.4, 0.3, 0.95)

-- One of each file's materials: with another map the game throws all of them away, and what's made then has none (orange). So they're looked for, not remembered.
M.ONE_OF = { [M.MATERIALS] = 'bfish_box_blue', [M.PACKED_MATERIALS] = 'bfishv_reactor_yellow' }

function M.loadMaterials()
  if not loadJsonMaterialsFile then return end
  local find = scenetree and scenetree.findObject
  for file, name in pairs(M.ONE_OF) do
    if find and not scenetree.findObject(name) or not find and not materialsLoaded then pcall(loadJsonMaterialsFile, file) end
  end
  materialsLoaded = true
end

local function getObj(key, shape)
  local o = objs[key]
  if o then
    local obj = scenetree.findObjectById(o.id)
    if obj and o.shape == shape then return obj, o end
    if obj then obj:delete() end
    objs[key] = nil
  end
  M.loadMaterials()
  local obj = createObject('TSStatic')
  if not obj then return nil end
  obj:setField('shapeName', 0, shape:sub(1, 1) == '/' and shape or (M.DIR .. shape .. '.dae'))
  obj:setField('dynamic', 0, 'true')
  obj:setField('collisionType', 0, 'None')
  obj:setField('decalType', 0, 'None')
  obj.canSave = false
  obj:registerObject('')
  if scenetree.MissionGroup then scenetree.MissionGroup:addObject(obj) end
  o = { id = obj:getId(), shape = shape, hidden = false }
  objs[key] = o
  return obj, o
end

-- shape if its model is there, else fallback (a model not built yet: tools/assets/build.py). (Without the game's
-- file system, as in the tests: there.)
local shapeThere = {}
function M.shapeOr(shape, fallback)
  if shapeThere[shape] == nil then
    local fs = rawget(_G, 'FS')
    local ok, there = true, true
    if fs then ok, there = pcall(function() return fs:fileExists(M.DIR .. shape .. '.dae') end) end
    shapeThere[shape] = ok and there == true
  end
  return shapeThere[shape] and shape or fallback
end

-- Put model shape as key at frame f ({ pos, fwd, up }), scaled by s (a number, or a vec3).
function M.place(key, shape, f, s)
  local obj, o = getObj(key, shape)
  if not obj then return end
  local q = quatFromDir(f.fwd, f.up)
  local m = QuatF(q.x, q.y, q.z, q.w):getMatrix()
  m:setPosition(f.pos)
  obj:setTransform(m)
  local sv = type(s) == 'number' and vec3(s, s, s) or s or vec3(1, 1, 1)
  obj:setScale(sv)
  if o.hidden then obj:setHidden(false); o.hidden = false end
end

function M.hide(key)
  local o = objs[key]
  if not o or o.hidden then return end
  local obj = scenetree.findObjectById(o.id)
  if obj then obj:setHidden(true) end
  o.hidden = true
end

-- Hide every model whose key is not in keep (a set): what the current phase does not draw. One hidden for long is deleted, one a frame (its key
-- may never come again: many have the number of a thing in them that's gone).
M.IDLE = 1800                   -- frames
function M.hideAllBut(keep)
  local old
  for key, o in pairs(objs) do
    if keep[key] then o.idle = 0
    else
      M.hide(key)
      o.idle = (o.idle or 0) + 1
      if o.idle > M.IDLE then old = key end
    end
  end
  if old then
    local obj = scenetree.findObjectById(objs[old].id)
    if obj then obj:delete() end
    objs[old] = nil
  end
end

-- Delete them all (rod away, level gone).
function M.clear()
  for _, o in pairs(objs) do
    local obj = scenetree.findObjectById(o.id)
    if obj then obj:delete() end
  end
  objs, effects = {}, {}
  motes.clear()
end

-- Forget them without deleting (the level unloaded them already).
function M.forget()
  objs, effects = {}, {}
  motes.forget()
end

------------------------------------------------------------------------------------------
-- the line

-- From the tip to the end, sagging by how slack it is (tension 0..1); red only when danger is set (a fight's line
-- near breaking), not for a line that merely hangs straight.
function M.drawLine(tip, at, tension, danger)
  if not debugDrawer then return end
  local len = (at - tip):length()
  local sag = math.max(0, 1 - (tension or 0.2) * 1.4) * math.min(1.2, len * 0.05)
  local col = danger and C_LINE_TIGHT or C_LINE
  local prev, n = tip, 10
  for i = 1, n do
    local u = i / n
    local q = tip + (at - tip) * u - vec3(0, 0, sag * 4 * u * (1 - u))
    debugDrawer:drawCylinder(prev, q, M.LINE_R, col)
    prev = q
  end
end

-- Straight from point to point (the line from the reel through the guides to the tip).
function M.drawPath(points)
  if not debugDrawer then return end
  for i = 2, #points do debugDrawer:drawCylinder(points[i - 1], points[i], M.LINE_NEAR_R, C_LINE) end
end

------------------------------------------------------------------------------------------
-- splashes and ripples: short-lived, expanding, then sinking out of sight (their foam can't fade)

-- kind 'ripple' (a ring spreading on the surface), 'boil' (a swirl where a fish turned under it; fwd: its way) or
-- 'splash' (a crown of spray); size: its scale (m). Each takes one of EFFECTS slots (its own model while it lasts), the
-- oldest given up when all are busy.
local LIFE = { ripple = 1.1, boil = 1.3 }
function M.effect(kind, pos, size, fwd)
  if kind == 'splash' and motes.splash(pos, size or 1) then return end     -- (real spray, where the engine can)
  local slot, oldest = nil, nil
  for i = 1, M.EFFECTS do
    local e = effects[i]
    if not e then slot = i; break end
    if not oldest or e.t / e.life > effects[oldest].t / effects[oldest].life then oldest = i end
  end
  effects[slot or oldest] = { kind = kind, pos = vec3(pos), t = 0, life = LIFE[kind] or 0.5, size = size or 1, fwd = fwd }
end

-- Shift what is kept in world coordinates by d (BeamNG.Earth moved its origin).
function M.shift(d)
  for i = 1, M.EFFECTS do
    if effects[i] then effects[i].pos = effects[i].pos + d end
  end
end

local FLAT = { fwd = vec3(0, 1, 0), up = vec3(0, 0, 1) }

-- Every frame: each effect grown, sunk or gone; keep (a set) gets the keys still drawn.
function M.updateEffects(dt, keep)
  for i = 1, M.EFFECTS do
    local e = effects[i]
    if e then
      e.t = e.t + dt
      local u = e.t / e.life
      if u >= 1 then
        effects[i] = nil
      else
        local key = 'fx' .. i
        local s, z
        if e.kind == 'ripple' or e.kind == 'boil' then
          s = e.size * (0.15 + 1.1 * math.sqrt(u))
          z = e.pos.z + 0.01 - 0.12 * math.max(0, u - 0.6)        -- sinks away at the end
          s = vec3(s, s, 1)
        else
          s = e.size * math.sin(math.pi * math.min(1, u * 1.1)) * 0.9 + 0.01
          z = e.pos.z - 0.25 * u * u
        end
        M.place(key, e.kind, { pos = vec3(e.pos.x, e.pos.y, z), fwd = e.fwd or FLAT.fwd, up = FLAT.up }, s)
        keep[key] = true
      end
    end
  end
end

return M
