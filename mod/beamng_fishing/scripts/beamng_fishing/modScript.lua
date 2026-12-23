-- Run by the mod manager once the mod is mounted. 'manual' keeps the extension loaded across level changes, and the
-- mod manager loads every 'manual' extension right after the modScripts.
setExtensionUnloadMode('beamngFishing_core', 'manual')

-- This can be a BeamMP server's copy, mounted while yours runs. Yours makes way by itself (swap.lua), but 0.1.2 and the ones before it
-- don't know how, and the mod manager doesn't load an extension that's there already: such a one is put away here.
local old = rawget(_G, 'beamngFishing_core')
if type(old) == 'table' and not old.swap then
  if log then log('I', 'beamngFishing', 'an older Rod Trip is running: put away for this copy') end
  pcall(extensions.unload, 'beamngFishing_core')
  -- (called from within a hook, the game still calls the others of this frame: there are none any more)
  for k in pairs(old) do
    if type(k) == 'string' and k:match('^on%u') then old[k] = nil end
  end
  for k in pairs(package.loaded) do
    if type(k) == 'string' and k:gsub('%.', '/'):match('^beamngFishing/') then package.loaded[k] = nil end
  end
end
