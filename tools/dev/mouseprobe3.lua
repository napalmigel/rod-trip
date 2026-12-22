-- Dev probe (not part of the mod): python tools/dev/mcp.py lua tools/dev/mouseprobe3.lua, then
-- beamngFishingProbe.events(). Records every value the camera gets from the mouse (core_camera.rotate_yaw_relative),
-- frame by frame, for the next frames with input: to see whether a burst of equal moves arrives as equal values or as
-- a growing series (each one counted from the screen's middle). beamngFishingProbe.remove() puts it back.
local P = rawget(_G, 'beamngFishingProbe')
if P and P.remove then P.remove() end
P = {}
_G.beamngFishingProbe = P
P.frames, P.cur = {}, {}
P.origYaw = require('core/cameraInput').rotate_yaw_relative   -- (the camera's own, even after a reload)
local canvas = scenetree.findObject('Canvas')
core_camera.rotate_yaw_relative = function(val, player)
  -- (with the cursor's distance from the window's middle at that moment: is the value just that?)
  local cx = canvas and canvas.getCursorPosXY and select(1, canvas:getCursorPosXY())
  local w = canvas and canvas.getWindowClientSizeXY and select(1, canvas:getWindowClientSizeXY())
  P.cur[#P.cur + 1] = { v = tonumber(val) or 0, t = os.clockhp(), off = cx and w and (cx - math.floor(w / 2)) or nil }
  return P.origYaw(val, player)
end

function P.tick(dtReal)
  if #P.cur > 0 and #P.frames < 40 then P.frames[#P.frames + 1] = P.cur end
  P.cur = {}
end

function P.reset() P.frames = {} end

function P.remove()
  core_camera.rotate_yaw_relative = P.origYaw
  _G.beamngFishingProbe = nil
  return 'probe removed'
end

-- each frame with input: its values in order (with the ms since the event before, when over 0.3), and their sum
function P.events()
  local out, last = {}, nil
  for i, f in ipairs(P.frames) do
    local sum, vals = 0, {}
    for _, e in ipairs(f) do
      sum = sum + e.v
      local gap = last and (e.t - last) * 1000 or 0
      vals[#vals + 1] = string.format('%g', e.v) .. (e.off and e.off ~= e.v and string.format('[c%g]', e.off) or '')
        .. (gap > 0.3 and string.format('(+%.1fms)', gap) or '')
      last = e.t
    end
    out[#out + 1] = string.format('frame %d: %d events, sum %g: %s', i, #f, sum, table.concat(vals, ' '))
  end
  return #out > 0 and table.concat(out, '\n') or 'no input yet'
end

return 'probe 3 installed'
