-- Dev helper (python tools/dev/mcp.py lua tools/dev/profile_backup.lua): saves the player's profile as it is now to
-- profile.devbackup.json beside it, before a test that catches, buys or sells. tools/dev/profile_restore.lua puts it back.
local profile = require('beamngFishing/profile')
local core = beamngFishing_core
profile.save(core._profile())
local text = readFile(profile.PATH)
local backup = profile.PATH:gsub('profile%.json$', 'profile.devbackup.json')
writeFile(backup, text)
local p = core._profile()
return string.format('backed up to %s: $%d, cooler %d, fish %d', backup, p.money or 0, #(p.cooler or {}),
  p.totals and p.totals.fish or 0)
