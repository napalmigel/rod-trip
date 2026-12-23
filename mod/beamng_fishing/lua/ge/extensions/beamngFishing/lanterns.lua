-- The lanterns' light: a real PointLight in the scene for each lit lantern (an item, items.lua; data.lit), kept at its
-- flame as it's carried, set down or ridden in a car, flickering a little; gone when it's put out or the lantern is.
-- As the game's own lights are made (core/cameraModes/relative.lua's camera light: createObject('PointLight'), its
-- intensity in lumens, radius, postApply). Also a source for lights.lua (how light a place is), when that's there.
-- Game only; the numbers are camp.lua's.
local camp = require('beamngFishing/camp')

local M = {}

M.FLAME_UP = 0.0            -- m over the lantern's middle where its globe and flame are (tools/assets/shapes.py
                            -- LANTERN_GLOBE: the box's middle)
M.FLICKER_HZ = 12           -- the light's brightness set this often (each set is a postApply)

local lights = {}           -- item id -> { id (the PointLight's), pos, flickerAt }
local t = 0

local function objOf(l) return l and scenetree.findObjectById and scenetree.findObjectById(l.id) end

local function create(pos)
  local l = createObject and createObject('PointLight')
  if not l then return nil end
  local c = camp.LANTERN_COLOR
  pcall(function()
    l.canSave = false
    l:setField('color', 0, string.format('%.3f %.3f %.3f 1', c[1], c[2], c[3]))
    l:setField('castShadows', 0, '0')                   -- (shadows from a point light cost frames)
    l.radius = camp.LANTERN_RADIUS_M
    l.intensity = camp.LANTERN_LM
    l.isEnabled = true
  end)
  l:registerObject('')
  -- (in the level's group: it goes with the level)
  if scenetree.MissionGroup then pcall(function() scenetree.MissionGroup:addObject(l) end) end
  pcall(function() l:setPosition(pos) end)
  pcall(function() l:postApply() end)
  return { id = l:getId(), pos = pos, flickerAt = 0 }
end

local function remove(id)
  local o = objOf(lights[id])
  if o then o:delete() end
  lights[id] = nil
end

-- Where a lantern's flame is (its frame from items.frame), or nil.
function M.flameAt(f)
  if not (f and f.centre) then return nil end
  local up = f.z and f.z:length() > 1e-4 and f.z:normalized() or vec3(0, 0, 1)
  return f.centre + up * M.FLAME_UP
end

local function shine(id, pos, paused)
  local l = lights[id]
  if l and not objOf(l) then lights[id], l = nil, nil end          -- (the level took it)
  if not l then
    l = create(pos)
    lights[id] = l
  end
  if not l then return end
  local o = objOf(l)
  l.pos = pos
  pcall(function() o:setPosition(pos) end)
  if not paused and t >= l.flickerAt then
    l.flickerAt = t + 1 / M.FLICKER_HZ
    pcall(function()
      o.intensity = camp.LANTERN_LM * camp.flicker(t)
      o:postApply()
    end)
  end
end

-- Every frame: each lit lantern's light at its flame; a light for one newly lit, none for one put out or gone.
-- list: items.all(); frame: items.frame; paused: no flicker; others: other anglers' (company.lua's lamps: key -> its flame).
function M.update(dt, list, frame, paused, others)
  if not paused then t = t + (dt or 0) end
  for id, it in pairs(list) do
    if it.kind == 'lantern' and it.data and it.data.lit then
      local pos = M.flameAt(frame(id))
      if pos then shine(id, pos, paused) end
    end
  end
  for key, pos in pairs(others or {}) do shine(key, pos, paused) end
  for id in pairs(lights) do
    local it = list[id]
    if not (it and it.kind == 'lantern' and it.data and it.data.lit) and not (others and others[id]) then remove(id) end
  end
end

-- How light the lanterns make pos (0..1: the brightest of them there).
function M.at(pos)
  local best = 0
  for _, l in pairs(lights) do
    if l.pos then best = math.max(best, camp.lanternLight((l.pos - pos):length())) end
  end
  return best
end

-- How many are lit now.
function M.count()
  local n = 0
  for _ in pairs(lights) do n = n + 1 end
  return n
end

-- The lanterns as a source of light for lights.lua (another module's: lights.register(name, fn(pos) -> 0..1)), when
-- it's there.
function M.register()
  local ok, L = pcall(require, 'beamngFishing/lights')
  if ok and type(L) == 'table' and type(L.register) == 'function' then
    pcall(L.register, 'lanterns', M.at)
    return true
  end
  return false
end

-- Delete them all (the mod unloading).
function M.clear()
  for id in pairs(lights) do remove(id) end
  lights = {}
end

-- Forget them without deleting (the level unloaded them already).
function M.forget() lights = {} end

return M
