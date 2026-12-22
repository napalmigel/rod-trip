-- Dev helper (python tools/dev/mcp.py lua tools/dev/state.lua): a read-only look at the game, to run before a test.
-- Shows the player's vehicle, the rod's phase, whether the game is paused, the water nearby, the items in the world and
-- the profile's totals. It changes nothing.
local core = rawget(_G, 'beamngFishing_core')
local out = {}
local me = getPlayerVehicle(0)
local p = me and me:getPosition()
out[#out + 1] = string.format('player: %s at %s; paused %s', me and me:getJBeamFilename() or 'none',
  p and string.format('%.1f, %.1f, %.1f', p.x, p.y, p.z) or '-', tostring(bullettime and bullettime.getPause()))
if not core or not core._items then
  out[#out + 1] = 'beamngFishing_core is not loaded'
  return table.concat(out, '\n')
end
local hud = core._hud()
out[#out + 1] = string.format('phase %s%s', tostring(hud.phase), hud.aim == false and ' (no water ahead)' or '')
local water = package.loaded['beamngFishing/water']
if water and p then
  local w = water.surfaceAt({ x = p.x, y = p.y })
  out[#out + 1] = string.format('water objects %d; under the player: %s', water.count(),
    w and string.format('%s, surface z %.2f', w.kind, w.z) or 'none')
end
local I = core._items
for id, it in pairs(I.all()) do
  local f = I.frame(id)
  out[#out + 1] = string.format('item %d %s at %.1f, %.1f, %.2f (%.1f m away)', id, tostring(it.part),
    f.centre.x, f.centre.y, f.centre.z, p and (f.centre - p):length() or -1)
end
local pr = core._profile()
out[#out + 1] = string.format('profile: $%d, cooler %d, fish %d, lost %d', pr.money or 0, #(pr.cooler or {}),
  pr.totals and pr.totals.fish or 0, pr.totals and pr.totals.lost or 0)
return table.concat(out, '\n')
