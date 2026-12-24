-- You as a machine, in the walker's own Lua (trip/robot.lua loads it into the 'unicycle' while a trip is on): how fast you walk
-- and whether you can jump. The game's playerController keeps its speeds to itself (and debug.setupvalue isn't allowed), so what
-- the keys ask for is kept here and handed on slower: a run by its speed coefficient (0: a walk, 1: a full run; how long the walk
-- vector is makes no difference to a run), a walk by the length of its walk vector. slow(1, true) is the stock walk; undo() gives
-- the controller its functions back.
local M = {}

local pc                    -- the walker's controller
local old = nil             -- its own functions while ours stand in their place
local WALK, RUN = 1.8, 5    -- m/s: its own speeds (read from it)
local wantX, wantY = 0, 0   -- what the keys (or the stick) ask for ...
local wantRun = 0           -- ... and how much of a run (0..1)
local pace, hop = 1, true   -- the share of the speed you get; can you jump

local function its(fn, name)
  if not (debug and debug.getupvalue) then return nil end
  for i = 1, 60 do
    local n, v = debug.getupvalue(fn, i)
    if not n then return nil end
    if n == name then return v end
  end
end

local function pass()
  local speed = (WALK + (RUN - WALK) * wantRun) * pace
  old.setSpeedCoef(math.max(0, (speed - WALK) / (RUN - WALK)))
  local k = math.min(1, speed / WALK) / math.max(1, math.sqrt(wantX * wantX + wantY * wantY))
  old.walkLeftRightRaw(wantX * k)
  old.walkUpDownRaw(wantY * k)
end

-- (a reset empties the walk vector, the keys still held: as the game has it)
local function emptied()
  local v = its(old.walkUpDownRaw, 'walkVector')
  if v and v.x == 0 and v.y == 0 then wantX, wantY = 0, 0 end
end

local NAMES = { 'walkUpDown', 'walkUpDownRaw', 'walkLeftRight', 'walkLeftRightRaw', 'jump', 'setSpeedCoef', 'toggleSpeedCoef' }

local function take()
  if old then return true end
  pc = controller and controller.getControllerSafe('playerController')
  if not (pc and type(pc.walkUpDownRaw) == 'function') then return false end
  old = {}
  for _, n in ipairs(NAMES) do old[n] = pc[n] end
  WALK, RUN = its(pc.updateFixedStep, 'movementSpeedNormal') or WALK, its(pc.updateFixedStep, 'movementSpeedSprint') or RUN
  local v = its(pc.walkUpDownRaw, 'walkVector')
  wantX, wantY, wantRun = v and v.x or 0, v and v.y or 0, its(pc.setSpeedCoef, 'movementSpeedCoef') or 0
  pc.walkUpDown = function(d) emptied() wantY = wantY + d pass() end
  pc.walkLeftRight = function(d) emptied() wantX = wantX + d pass() end
  pc.walkUpDownRaw = function(d) wantY = d pass() end
  pc.walkLeftRightRaw = function(d) wantX = d pass() end
  pc.setSpeedCoef = function(d) wantRun = d pass() end
  pc.toggleSpeedCoef = function() wantRun = 1 - wantRun pass() end
  pc.jump = function(d) if hop then old.jump(d) end end
  return true
end

function M.slow(k, canJump)
  if not take() then return end
  emptied()
  pace, hop = math.max(0.1, math.min(1, k or 1)), canJump ~= false
  pass()
end

function M.undo()
  if not old then return end
  emptied()
  pace = 1
  pass()
  for k, fn in pairs(old) do pc[k] = fn end
  old, hop = nil, true
end

M.onExtensionUnloaded = M.undo

return M
