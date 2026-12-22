-- Dev helper (python tools/dev/mcp.py lua tools/dev/fish_bot.lua): a bot that plays the fishing loop through the mod's
-- own input functions (core.actionDown / actionUp, the same calls the left mouse makes). It takes the rod out if it's
-- away, casts at a fixed swing, strikes on the bite and reels while the tension is low and the fish isn't running. It
-- stops once a fish is landed (hanging on the line), or after LIMIT_S. The core's dev hook ticks it every frame
-- (beamngFishingProbe.tick, core.lua onPreRender).
-- Its log: run_lua 'return table.concat(_G.beamngFishingBotLog, "\n")'. To stop it: _G.beamngFishingProbe = nil.
-- Before you start it: the player at the water's edge facing the water, the game unpaused, the profile backed up.
local SWING_S = 0.45            -- s the swing is held: ~0.8 of full power overshoots a narrow river
local REEL_UNDER = 0.72         -- reel only while the tension is under this
local LIMIT_S = 150

local core = beamngFishing_core
local logLines, t, last, castAt, holding, done = {}, 0, nil, nil, false, false
local function L(s) logLines[#logLines + 1] = string.format('%.1f %s', t, s) end
if core._hud().phase == 'off' then core.toggleRod() end

_G.beamngFishingBotLog = logLines
_G.beamngFishingProbe = { tick = function(dt)
  t = t + dt
  if done or t > LIMIT_S then return end
  local s = core._hud()
  if s.phase ~= last then
    L('phase ' .. tostring(s.phase) .. (s.aim == false and ' (no water ahead)' or '')
      .. (s.result and (' ' .. s.result) or ''))
    last = s.phase
    castAt = nil
  end
  if s.phase == 'landing' then
    done = true
    if holding then holding = false core.actionUp() end
    L('landed')
    return
  end
  if s.phase == 'ready' and s.aim ~= false then
    core.actionDown() L('swing')
  elseif s.phase == 'charging' then
    castAt = castAt or (t + SWING_S)
    if t > castAt then core.actionUp() L(string.format('cast, power %.2f', s.power or 0)) castAt = nil end
  elseif s.phase == 'bite' then
    core.actionDown() core.actionUp() L('strike')
  elseif s.phase == 'hooked' then
    local want = (s.tension or 0) < REEL_UNDER and not s.running
    if want ~= holding then
      holding = want
      if want then core.actionDown() else core.actionUp() end
    end
  elseif holding then
    holding = false core.actionUp()
  end
end }
return 'bot on'
