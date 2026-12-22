-- Dev helper (python tools/dev/mcp.py lua tools/dev/hot_reload.lua): reloads only the fishing extension and its modules.
-- Unlike reload_lua, BeamNG.Earth doesn't re-stream its tiles and the walker stays where it is. Every item in the world
-- is deleted (the extension's unload removes them), and so is a running dev probe or bot.
_G.beamngFishingProbe = nil
extensions.unload('beamngFishing_core')
for k in pairs(package.loaded) do if k:find('^beamngFishing/') then package.loaded[k] = nil end end
extensions.load('beamngFishing_core')
setExtensionUnloadMode('beamngFishing_core', 'manual')
return 'reloaded: ' .. tostring(beamngFishing_core ~= nil and beamngFishing_core._items ~= nil)
