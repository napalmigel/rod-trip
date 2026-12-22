-- Dev probe (not part of the mod): python tools/dev/mcp.py lua tools/dev/mouseprobe2.lua, then
-- beamngFishingProbe.report2(). Records per frame what the camera gets from the mouse (core_camera.rotate_yaw_relative:
-- the calls, their sum and the biggest one), the frame time, and whether the game's vehicle triggers are working (the
-- mod keeps them on while it locks the mouse), to compare the mod's look with the right button's on a real mouse.
-- Swing without the right button, pause 3 s, swing with it: report2 splits the frames at the longest still spell.
-- beamngFishingProbe.remove() puts everything back.
local P = rawget(_G, 'beamngFishingProbe') or {}
_G.beamngFishingProbe = P

P.frames = {}
P.cur = { sum = 0, n = 0, big = 0 }
if not P.origYaw then P.origYaw = core_camera.rotate_yaw_relative end
core_camera.rotate_yaw_relative = function(val, player)
  local v = tonumber(val) or 0
  P.cur.sum, P.cur.n = P.cur.sum + v, P.cur.n + 1
  if math.abs(v) > P.cur.big then P.cur.big = math.abs(v) end
  return P.origYaw(val, player)
end

function P.tick(dtReal)
  if #P.frames < 6000 then
    local vt = rawget(_G, 'VehicleTrigger')
    P.frames[#P.frames + 1] = { t = os.clockhp(), dt = dtReal, input = P.cur.sum, n = P.cur.n, big = P.cur.big,
      vt = vt and vt.enabled == true or false }
  end
  P.cur = { sum = 0, n = 0, big = 0 }
end

function P.reset() P.frames = {} end

function P.remove()
  if P.origYaw then core_camera.rotate_yaw_relative = P.origYaw end
  _G.beamngFishingProbe = nil
  return 'probe removed'
end

-- one part of the frames: moving frames, their frame time, events per frame and size of one event, triggers on
local function stats(a, b)
  local mv, dts, still, ns, per, vtOn = 0, {}, {}, {}, {}, 0
  for i = a, b do
    local f = P.frames[i]
    if f.n > 0 then
      mv = mv + 1
      dts[#dts + 1] = f.dt
      ns[#ns + 1] = f.n
      per[#per + 1] = math.abs(f.input) / f.n
      if f.vt then vtOn = vtOn + 1 end
    else
      still[#still + 1] = f.dt
    end
  end
  local function q(t, x)
    table.sort(t)
    return t[math.max(1, math.floor(#t * x))] or 0
  end
  return string.format('moving frames %d (triggers on in %d): dt p50 %.1f p95 %.1f max %.1f ms; still dt p50 %.1f ms; '
    .. 'events/frame p50 %d p95 %d; units/event p50 %.1f p95 %.1f', mv, vtOn, q(dts, 0.5) * 1000, q(dts, 0.95) * 1000,
    q(dts, 1) * 1000, q(still, 0.5) * 1000, q(ns, 0.5), q(ns, 0.95), q(per, 0.5), q(per, 0.95))
end

-- the two swings, split at the longest run of frames without input
function P.report2()
  local first, n = nil, nil                            -- (the still frames before and after left out)
  for i, f in ipairs(P.frames) do
    if f.n > 0 then
      first = first or i
      n = i
    end
  end
  if not first then return 'no mouse input yet' end
  local bestLen, bestAt, run, runAt = 0, nil, 0, nil
  for i = first, n do
    local f = P.frames[i]
    if f.n == 0 then
      if run == 0 then runAt = i end
      run = run + 1
      if run > bestLen then bestLen, bestAt = run, runAt end
    else
      run = 0
    end
  end
  if not bestAt or bestLen < 100 then return 'one part: ' .. stats(first, n) end
  return 'first (no button): ' .. stats(first, bestAt - 1) .. '\nsecond (right button): ' .. stats(bestAt + bestLen, n)
end

-- (driven every frame by beamngFishing_core.onPreRender while this global exists)
return 'probe 2 installed'
