-- Dev helper (tidy.py sends it): what there is of ours, and of what we can touch, in the game now, as name=number pairs. Changes nothing.
local out = {}
local function put(k, v) out[#out + 1] = k .. '=' .. tostring(v) end
-- vehicles
local n = { item = 0, boat = 0, walker = 0, car = 0, asleep = 0 }
for i = 0, be:getObjectCount() - 1 do
  local o = be:getObject(i)
  local m = o:getJBeamFilename()
  local k = m == 'bfish_item' and 'item' or m == 'bfish_boat' and 'boat' or m == 'unicycle' and 'walker' or 'car'
  n[k] = n[k] + 1
  if o.getActive and not o:getActive() then n.asleep = n.asleep + 1 end
end
for k, v in pairs(n) do put('veh.' .. k, v) end
-- things in the scene
for _, class in ipairs({ 'TSStatic', 'PointLight', 'SpotLight', 'SFXEmitter', 'SFXSource', 'ParticleEmitterNode', 'ParticleData', 'ParticleEmitterData', 'ActionMap', 'DecalRoad' }) do
  put('scene.' .. class, #(scenetree.findClassObjects(class) or {}))
end
local ours, hidden, solid = 0, 0, 0
for _, name in ipairs(scenetree.findClassObjects('TSStatic') or {}) do
  local o = scenetree.findObject(name)
  local shape = o and tostring(o:getField('shapeName', 0) or '') or ''
  if shape:find('beamngFishing', 1, true) or shape:find('bfish', 1, true) or tostring(name):find('^bfish') then
    ours = ours + 1
    if o.isHidden and o:isHidden() then hidden = hidden + 1 end
    if tostring(o:getField('collisionType', 0)) ~= 'None' then solid = solid + 1 end
  end
end
put('ours.TSStatic', ours) put('ours.hidden', hidden) put('ours.solid', solid)
-- actions blocked, our maps on, wrapped functions
local f, blocked = extensions.core_input_actionFilter, 0
local acts = core_input_actions and core_input_actions.getActiveActions and core_input_actions.getActiveActions() or {}
for name in pairs(acts) do if f and f.isActionBlocked and f.isActionBlocked(name) then blocked = blocked + 1 end end
put('actions.blocked', blocked)
local core = rawget(_G, 'beamngFishing_core')
if core and core._mouse then
  local _, _, _, maps = core._mouse()
  local c = 0
  for _ in pairs(maps or {}) do c = c + 1 end
  put('maps.ours', c)
end
local function src(fn) return type(fn) == 'function' and debug.getinfo(fn, 'S').short_src:match('([^/\\]+)"?%]?$') or tostring(fn) end
put('fn.safeTeleport', src(spawn and spawn.safeTeleport)) put('fn.trigger', src(guihooks.trigger)) put('fn.spawnNewVehicle', src(core_vehicles.spawnNewVehicle))
-- the hour, the camera
local t = core_environment.getTimeOfDay()
put('tod.play', t and t.play) put('tod.dayLength', t and math.floor(t.dayLength or 0)) put('cam.fov', math.floor(core_camera.getFovDeg and core_camera.getFovDeg() or 0))
-- files
local function files(dir) local ok, l = pcall(function() return FS:findFiles(dir, '*', -1, true, false) end) return ok and #l or -1 end
put('files.temp', files('/temp/beamngFishing/')) put('files.settings', files('/settings/beamngFishing/'))
collectgarbage() collectgarbage()
put('lua.MB', string.format('%.1f', collectgarbage('count') / 1024))
put('road', core and core.trip and core.trip.active() or false)
table.sort(out)
return table.concat(out, ' ')
