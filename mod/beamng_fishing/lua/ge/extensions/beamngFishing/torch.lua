-- Your own lamp, on foot (N, the key that is the headlights' in a car): built into you, so it's always there and nothing has to be found for
-- it. A soft cone out of your brow that goes where you look, a breath behind your eyes, and a weak glow round your feet, so that you see what
-- you hold. A real light in the scene (with shadows), made as the game's own flash is (util/photomodeFlash.lua: a SpotLight).
-- update(dt, o) every frame: o = { eye, fwd (where you look), walking, strength (0..1: a blackout is 0, a low charge or a storm in between) }.
-- Pure: want, follow (tests/test_torch.lua); the rest is the game's side.
local M = {}

M.RANGE_M = 55              -- m it reaches
M.CONE = 82                 -- degrees, all of it, fading from ...
M.CORE = 0                  -- ... its very middle (a wide core has an edge like a drawn circle)
M.POWER = 14000             -- how bright (the flash of the photo mode has 25000)
M.GLOW = 130                -- lumens round you: hands, feet, what you carry
M.GLOW_M = 4.5
M.COLOR = { 1.0, 0.93, 0.80 }  -- a warm white LED
M.LAG = 14                  -- 1/s: how quickly the cone follows your eyes
M.SOFT_S = 0.12             -- s it takes to come up and to go

M.on = false
local level = 0             -- how bright it is now, 0..1
local dir = nil             -- where it points
local spot, glow = nil, nil -- the lights' ids
local shown = nil           -- the last brightness given to them

-- What it should be: 0 off or in a car, else as strong as you are.
function M.want(on, walking, strength)
  if not (on and walking) then return 0 end
  return math.max(0, math.min(1, tonumber(strength) or 1))
end

-- A share of the way for a frame of dt, at k per s.
function M.follow(k, dt) return 1 - math.exp(-k * math.max(0, dt or 0)) end

function M.toggle(on)
  if on == nil then on = not M.on end
  M.on = on == true
  return M.on
end

local function obj(id) return id and scenetree.findObjectById and scenetree.findObjectById(id) or nil end

local function create(class, set)
  local l = createObject and createObject(class)
  if not l then return nil end
  pcall(function()
    l.canSave = false
    l:setField('color', 0, string.format('%.3f %.3f %.3f 1', M.COLOR[1], M.COLOR[2], M.COLOR[3]))
    set(l)
  end)
  l:registerObject('')
  if scenetree.MissionGroup then pcall(function() scenetree.MissionGroup:addObject(l) end) end   -- (it goes with the level)
  return l:getId()
end

local function light()
  if not obj(spot) then
    shown = nil
    spot = create('SpotLight', function(l)
      l:setField('useColorTemperature', 0, 'false')
      l:setField('attenuationRatio', 0, '1 0 0')
      l:setField('innerAngle', 0, tostring(M.CORE))
      l:setField('outerAngle', 0, tostring(M.CONE))
      l:setField('range', 0, tostring(M.RANGE_M))
      l:setField('castShadows', 0, 'true')
      l:setField('texSize', 0, '1024')
    end)
  end
  if not obj(glow) then
    shown = nil
    glow = create('PointLight', function(l)
      l:setField('castShadows', 0, '0')
      l.radius = M.GLOW_M
    end)
  end
  return obj(spot), obj(glow)
end

local function away()
  -- (only what's ours: asked for the object -1 the game finds one of its own, and dies of its loss)
  local a, b = obj(spot), obj(glow)
  if a then a:delete() end
  if b then b:delete() end
  spot, glow, shown, dir = nil, nil, nil, nil
end

function M.update(dt, o)
  local to = M.want(M.on, o.walking and o.eye ~= nil, o.strength)
  level = level + (to - level) * M.follow(1 / M.SOFT_S, dt)
  if math.abs(level - to) < 0.004 then level = to end
  if level <= 0 then
    if spot or glow then away() end
    return
  end
  if not (o.eye and o.fwd) then return end
  dir = dir and (dir + (o.fwd - dir) * M.follow(M.LAG, dt)) or vec3(o.fwd)
  if dir:length() < 0.05 then dir = vec3(o.fwd) end
  dir = dir:normalized()
  local a, b = light()
  local up = math.abs(dir.z) > 0.98 and vec3(0, 1, 0) or vec3(0, 0, 1)
  if a then
    pcall(function()
      a:setPosition(o.eye + dir * 0.18 + up * 0.07)
      local r = quatFromDir(dir, up):toTorqueQuat()
      a:setField('rotation', 0, r.x .. ' ' .. r.y .. ' ' .. r.z .. ' ' .. r.w)
    end)
  end
  if b then pcall(function() b:setPosition(o.eye + dir * 0.35 - vec3(0, 0, 0.25)) end) end
  if shown ~= level then
    shown = level
    pcall(function()
      a.intensity = M.POWER * level
      a.isEnabled = true
      a:postApply()
    end)
    pcall(function()
      b.intensity = M.GLOW * level
      b.isEnabled = true
      b:postApply()
    end)
  end
end

function M.lit() return level > 0.05 end
function M.clear() away() level = 0 end                   -- (the mod unloading)
function M.forget() spot, glow, shown, dir, level = nil, nil, nil, nil, 0 end      -- (the level took them)

return M
