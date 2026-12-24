-- Just enough of the game's GE Lua for core.lua to run outside the game (tests/test_core.lua): vec3, quat, the
-- player's vehicle, the camera, the scene's water objects and our TSStatics, the ground's height, messages, the UI,
-- the sounds, the pause and JSON files.
os.clockhp = os.clockhp or os.clock                   -- (BeamNG's high-resolution clock)
-- (core.lua seeds the dice with the time of day: here always the same, or one run in thirty hooks a carp the first rod can't hold)
local seed = math.randomseed
math.randomseed = function() seed(1) end
local M = { messages = {}, ui = {}, files = {}, groundAt = function() return 0 end, waterObjects = {}, objects = {},
  sounds = {}, routes = {}, paused = false }

local V = {}
V.__index = V
function vec3(x, y, z)
  if type(x) == 'table' then x, y, z = x.x, x.y, x.z end
  return setmetatable({ x = x or 0, y = y or 0, z = z or 0 }, V)
end
V.__add = function(a, b) return vec3(a.x + b.x, a.y + b.y, a.z + b.z) end
V.__sub = function(a, b) return vec3(a.x - b.x, a.y - b.y, a.z - b.z) end
V.__unm = function(a) return vec3(-a.x, -a.y, -a.z) end
V.__mul = function(a, b)
  if type(a) == 'number' then a, b = b, a end
  return vec3(a.x * b, a.y * b, a.z * b)
end
V.__div = function(a, b) return vec3(a.x / b, a.y / b, a.z / b) end
function V:length() return math.sqrt(self.x * self.x + self.y * self.y + self.z * self.z) end
function V:normalized()
  local l = self:length()
  return l > 0 and vec3(self.x / l, self.y / l, self.z / l) or vec3(0, 0, 0)
end
function V:set(x, y, z) if type(x) == 'table' then x, y, z = x.x, x.y, x.z end self.x, self.y, self.z = x, y, z end
function V:dot(b) return self.x * b.x + self.y * b.y + self.z * b.z end
function V:cross(b)
  return vec3(self.y * b.z - self.z * b.y, self.z * b.x - self.x * b.z, self.x * b.y - self.y * b.x)
end

local Q = {}
Q.__mul = function(q, v) return vec3(v) end         -- identity rotation
Q.__index = { inversed = function(q) return q end }
function quat() return setmetatable({ x = 0, y = 0, z = 0, w = 1 }, Q) end
-- (a frame whose forward and up are parallel has no orientation: counted, the tests want none)
M.degenerate = 0
function quatFromDir(fwd, up)
  if up and fwd:normalized():cross(up:normalized()):length() < 0.1 then M.degenerate = M.degenerate + 1 end
  return setmetatable({ x = 0, y = 0, z = 0, w = 1, fwd = fwd, up = up }, Q)
end
function QuatF() return { getMatrix = function() return { setPosition = function(m, p) m.pos = p end } end } end
function MatrixF() return { setPosition = function() end, setFromEuler = function() end } end

function ColorF(r, g, b, a) return { r, g, b, a } end
debugDrawer = { drawLine = function() end, drawSphere = function() end, drawCylinder = function() end }

-- the player: walking at pos; the camera at the eyes facing +Y (cam = { pos })
M.player = { pos = vec3(0, 0, 0), vel = vec3(0, 0, 0), jbeam = 'unicycle' }
local veh = {
  getPosition = function() return vec3(M.player.pos) end,
  getVelocity = function() return vec3(M.player.vel) end,
  getDirectionVectorUp = function() return vec3(0, 0, 1) end,
  getDirectionVector = function() return vec3(0, 1, 0) end,
  getJBeamFilename = function() return M.player.jbeam end,
}
-- (the walker's own commands, and being put somewhere)
M.walkerCmds = {}
function veh:queueLuaCommand(c) M.walkerCmds[#M.walkerCmds + 1] = c end
function veh:setPositionRotation(x, y, z) M.player.pos = vec3(x, y, 0) end
function getPlayerVehicle() return M.player.present ~= false and veh or nil end
M.camQuat = quat()
core_camera = {
  getPosition = function() return M.player.pos + vec3(0, 0, 1.6) end,
  getQuat = function() return M.camQuat end,
  getForward = function() return vec3(0, 1, 0) end,
}
-- (as the engine: from under the ground there is none below)
be = { getSurfaceHeightBelow = function(_, p)
  local g = M.groundAt(p.x, p.y)
  return g <= p.z and g or -1e20
end }

-- a WaterBlock: { name, pos = vec3, scale = vec3 }
function M.waterBlock(name, pos, scale)
  M.waterObjects[#M.waterObjects + 1] = {
    getName = function() return name end,
    getPosition = function() return vec3(pos) end,
    getScale = function() return vec3(scale) end,
    getRotation = function() return quat() end,
    getId = function() return #M.waterObjects end,
  }
end
function getObjectsByClass(class)
  if class == 'WaterBlock' then return M.waterObjects end
  return nil
end
function getObjectByClass() return { time = 0.3 } end           -- 19:12, twilight
function getCurrentLevelIdentifier() return 'test_level' end

-- our TSStatics and emitters
local nextId = 1000
function createObject(class)
  nextId = nextId + 1
  local o = { class = class, id = nextId, fields = {}, hidden = false, deleted = false }
  function o:setField(k, _, v) self.fields[k] = v end
  function o:registerObject() M.objects[self.id] = self end
  function o:getId() return self.id end
  function o:setTransform(m) self.pos = m.pos end
  function o:setScale(s) self.scale = s end
  function o:setHidden(h) self.hidden = h end
  function o:delete() self.deleted = true M.objects[self.id] = nil end
  function o:play() end
  return o
end
scenetree = { findObjectById = function(id) return M.objects[id] end, MissionGroup = { addObject = function() end },
  findObject = function(name) if name == 'Canvas' then return M.canvas end return M.actionMapObjects[name] end }
-- the engine's cursor lock (Canvas:hideAndLockCursor / showAndUnlockCursor): as measured in the game, unlocking leaves
-- the cursor hidden; only setCursorVisible shows it
M.canvas = { locked = false, cursorVisible = true }
function M.canvas:hideAndLockCursor() self.locked, self.cursorVisible = true, false end
function M.canvas:showAndUnlockCursor() self.locked = false end
function M.canvas:setCursorVisible(v) self.cursorVisible = v == true end
function M.canvas:getCursorVisible() return self.cursorVisible end
function M.canvas:isLocked() return self.locked end
function M.canvas:setField(k, _, v) self[k] = v end

-- our action maps (pushed / popped) and the mouse (locked / free)
M.maps, M.actionMapObjects, M.mouseLocked = {}, {}, false
M.blocked = {}
core_input_actionFilter = {
  setGroup = function(name, list) M.blockedGroup = { name = name, list = list } end,
  createActionTemplate = function(names) return names end,
  addAction = function(_, name, on) M.blocked[name] = on end,
}
function pushActionMap(name)
  M.maps[name] = true
  M.actionMapObjects[name .. 'ActionMap'] = M.actionMapObjects[name .. 'ActionMap'] or {}
  return true
end
function pushActionMapHighestPriority(name)             -- (over the 3D view: M.maps says 'top')
  pushActionMap(name)
  M.maps[name] = 'top'
  return true
end
function popActionMap(name) M.maps[name] = nil return true end
package.preload['client/canvas'] = function()
  return { hideCursor = function() M.mouseLocked = true end, showCursor = function() M.mouseLocked = false end }
end
function loadJsonMaterialsFile(path) M.materials = path end
Engine = { Audio = { playOnce = function(_, name) M.sounds[#M.sounds + 1] = name return 1 end } }
simTimeAuthority = {
  getPause = function() return M.paused end,
  pause = function(on) M.paused = on end,
}
M.route = 'play'
ui_router = {
  navigate = function(route) M.routes[#M.routes + 1] = route end,
  getCurrent = function() return { request = { name = M.route } } end,
}

function ui_message(text) M.messages[#M.messages + 1] = text end
guihooks = { trigger = function(name, data) M.ui[name] = data end }
settings = { getValue = function() return 'kg' end }
function jsonReadFile(path) return M.files[path] end
function jsonWriteFile(path, data) M.files[path] = data return true end
function log() end

function M.lastMessage() return M.messages[#M.messages] end

-- The visible objects whose shape name contains pattern.
function M.visible(pattern)
  local n = 0
  for _, o in pairs(M.objects) do
    if o.class == 'TSStatic' and not o.hidden and (o.fields.shapeName or ''):find(pattern, 1, true) then n = n + 1 end
  end
  return n
end

return M
