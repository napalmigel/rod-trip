-- What your load does to your pace on foot: the backpack, the tackle on you and what's in your hands (pockets.lua's rules). Up to
-- pockets.CARRY_KG nothing; from there each kilo slows you, till your back takes no more. On the road the robot's own state comes on top and
-- hands the pace on (trip/robot.lua: k()); without it update() does, through the same walker's Lua (bfishRobot.lua).
local pockets = require('beamngFishing/pockets')
local M = {}

M.LOOK_S = 0.3              -- s between looks
M.HOP_K = 0.8               -- slower than this you don't jump

local walkerId, told, lookIn, over = nil, nil, 0, false

-- kg on you now, and in your hands.
function M.total(p)
  local items = require('beamngFishing/items')
  local it = items.get(items.carried() or -1)
  local hands = it and tonumber(it.mass) or 0
  return pockets.load(p) + (p.rods and require('beamngFishing/bag').gearKg(p) or 0) + hands, hands
end

-- What's left of your pace: 1 .. 0.28.
function M.k(p)
  local all, hands = M.total(p)
  return math.min(pockets.pace(all), pockets.arms(hands)), all
end

-- Without the road: every frame. walker: your vehicle on foot, or nil; roadOn: the road does it; say(text): the first time it's too much.
function M.update(dt, p, walker, roadOn, say)
  lookIn = lookIn - (dt or 0)
  if lookIn > 0 then return end
  lookIn = M.LOOK_S
  if not (walker and walker.getId) then return end
  local k, all = M.k(p)
  if all > pockets.CARRY_KG + 0.5 and not over then
    over = true
    say(string.format('Overloaded: %d kg · over %d kg you walk slower', math.floor(all + 0.5), pockets.CARRY_KG))
  elseif all < pockets.CARRY_KG - 3 then over = false end
  if roadOn then told = nil return end
  k = math.floor(k * 20 + 0.5) / 20
  local now = walker:getId() .. ' ' .. k
  if now == told or (k >= 1 and walkerId ~= walker:getId()) then return end
  walkerId, told = walker:getId(), now
  if k >= 1 then walker:queueLuaCommand('if bfishRobot then bfishRobot.undo() end') walkerId = nil return end
  walker:queueLuaCommand(string.format("if not bfishRobot then extensions.load('bfishRobot') end if bfishRobot then bfishRobot.slow(%.2f,%s) end", k, tostring(k > M.HOP_K)))
end

function M.forget() walkerId, told, over = nil, nil, false end
-- (the mod unloading: the walker his own pace again)
function M.clear()
  local o = walkerId and be:getObjectByID(walkerId)
  if o then o:queueLuaCommand('if bfishRobot then bfishRobot.undo() end') end
  M.forget()
end

return M
