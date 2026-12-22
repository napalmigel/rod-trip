-- Dev helper (python tools/dev/mcp.py lua tools/dev/profile_restore.lua): undoes a test. It stops the dev probe or bot,
-- removes the items in the world, puts the rod away and restores the profile saved by tools/dev/profile_backup.lua.
-- Items the player had lying around are removed too: note them first (tools/dev/state.lua) and put them back if needed.
-- It leaves the game unpaused: if the player had it paused, pause it again (simTimeAuthority.pause(true)).
local profile = require('beamngFishing/profile')
local core = beamngFishing_core
local backup = profile.PATH:gsub('profile%.json$', 'profile.devbackup.json')
local saved = jsonDecode(readFile(backup) or 'null')
if type(saved) ~= 'table' then return 'no backup at ' .. backup end
_G.beamngFishingProbe = nil
local I = core._items
for id in pairs(I.all()) do I.remove(id) end
if core._hud().phase ~= 'off' then core.toggleRod() end
local p = core._profile()
for k in pairs(p) do p[k] = nil end
for k, v in pairs(saved) do p[k] = v end
profile.normalize(p)
profile.save(p)
core.requestProfile()
return string.format('restored: $%d, cooler %d, fish %d, lost %d', p.money or 0, #(p.cooler or {}),
  p.totals and p.totals.fish or 0, p.totals and p.totals.lost or 0)
