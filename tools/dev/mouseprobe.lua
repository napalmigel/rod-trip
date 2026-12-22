-- Dev probe (not part of the mod): load with load_file over the game's MCP, then read beamngFishingProbe.report().
-- Records per frame the relative mouse input the camera receives (core_camera.rotate_yaw_relative), the camera's actual
-- yaw change and the engine's mouse lock state, to tell whether a second path turns the camera when the mouse is locked
-- without the right button held.
local P = rawget(_G, 'beamngFishingProbe') or {}
_G.beamngFishingProbe = P

P.frames = {}
P.cur = { sum = 0, n = 0 }
P.locked = P.locked or false
P.lastYaw = nil

if not P.origYaw then P.origYaw = core_camera.rotate_yaw_relative end
core_camera.rotate_yaw_relative = function(val, player)
  P.cur.sum = P.cur.sum + (tonumber(val) or 0)
  P.cur.n = P.cur.n + 1
  return P.origYaw(val, player)
end

if not P.origLocked then P.origLocked = rawget(_G, 'onMouseLocked') end
_G.onMouseLocked = function(l)
  P.locked = l
  if P.origLocked then return P.origLocked(l) end
end

local function yawNow()
  local q = core_camera.getQuat()
  local f = q * vec3(0, 1, 0)
  return math.deg(math.atan2(f.x, f.y))
end

-- called every frame from the hook below
function P.tick(dtReal)
  local y = yawNow()
  local dy = P.lastYaw and (y - P.lastYaw) or 0
  if dy > 180 then dy = dy - 360 elseif dy < -180 then dy = dy + 360 end
  P.lastYaw = y
  if #P.frames < 3000 then
    P.frames[#P.frames + 1] = { t = os.clockhp(), dt = dtReal, input = P.cur.sum, n = P.cur.n, yaw = dy,
      locked = P.locked }
  end
  P.cur = { sum = 0, n = 0 }
end

function P.reset() P.frames = {} end

-- Summary: frames with input, the camera's yaw per unit of input (should be constant if the input is the only path),
-- and frames where the camera turned with no input at all.
function P.report()
  local withIn, ratios, noInputTurn, maxIn, maxYaw = 0, {}, 0, 0, 0
  for _, f in ipairs(P.frames) do
    if f.input ~= 0 then
      withIn = withIn + 1
      ratios[#ratios + 1] = f.yaw / f.input
      maxIn = math.max(maxIn, math.abs(f.input))
    elseif math.abs(f.yaw) > 0.05 then
      noInputTurn = noInputTurn + 1
    end
    maxYaw = math.max(maxYaw, math.abs(f.yaw))
  end
  table.sort(ratios)
  local med = #ratios > 0 and ratios[math.floor(#ratios / 2) + 1] or 0
  return string.format('frames=%d withInput=%d noInputTurn=%d medianYawPerInput=%.3f p10=%.3f p90=%.3f maxInput=%.1f maxYaw=%.2f locked=%s',
    #P.frames, withIn, noInputTurn, med, ratios[math.max(1, math.floor(#ratios * 0.1))] or 0,
    ratios[math.max(1, math.floor(#ratios * 0.9))] or 0, maxIn, maxYaw, tostring(P.locked))
end

-- (driven every frame by beamngFishing_core.onPreRender while this global exists)
return 'probe installed'
