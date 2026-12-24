-- Dev test (python tools/dev/slot.py lua NAME tools/dev/shut_cars.lua, a road or trip on): is a shut car shut? Stands MODELS (_G.shutModels, or all
-- that this level's traffic has) one after another beside you, asks sight.lua from eight sides what of it can be reached into, once a second, and
-- keeps the answers in _G.shutSays ('covet: ok', 'miramar: boot from back 0.4 (legran_trunk ...)'). _G.shutLeft: how many are still to come.
local sight, outing, trunk, places = require('beamngFishing/sight'), require('beamngFishing/outing'), require('beamngFishing/trunk'), require('beamngFishing/places')
local models = _G.shutModels or { 'autobello', 'barstow', 'bastion', 'bluebuck', 'burnside', 'covet', 'etk800', 'etkc', 'etki', 'fullsize', 'hopper', 'lansdale', 'legran', 'midsize', 'midtruck', 'miramar', 'moonhawk',
  'nine', 'pessima', 'pickup', 'roamer', 'sbr', 'scintilla', 'sunburst2', 'van', 'vivace', 'wendover', 'wigeon', 'bx' }
_G.shutSays = {}
local me = getPlayerVehicle(0):getPosition()
local f = core_camera.getForward()
f = vec3(f.x, f.y, 0):normalized()
local at = _G.shutAt or me + f * 7
local job = function(job)
  for i, model in ipairs(models) do
    _G.shutLeft = #models - i + 1
    local z = be:getSurfaceHeightBelow(vec3(at.x, at.y, at.z + 2))
    local ok, o = pcall(core_vehicles.spawnNewVehicle, model, { pos = vec3(at.x, at.y, z + 0.3), rot = quatFromDir(f, vec3(0, 0, 1)), autoEnterVehicle = false, cling = true })
    if ok and o then
      job.sleep(3)
      local bb = o:getSpawnWorldOOBB()
      local c, h = vec3(bb:getCenter()), bb:getHalfExtents()
      local ground = be:getSurfaceHeightBelow(vec3(c.x + 0, c.y, c.z + 3))
      local floor = c.z - h.z
      local fw, up = o:getDirectionVector():normalized(), vec3(0, 0, 1)
      local r = fw:cross(up):normalized()
      local comps, said = outing.compartments(o), {}
      for _, s in ipairs({ { 'back', fw * -1, h.y }, { 'front', fw, h.y }, { 'left', r * -1, h.x }, { 'right', r, h.x } }) do
        for _, far in ipairs({ 0.45, 1.2 }) do
          for _, along in ipairs(s[3] == h.y and { -0.4, 0, 0.4 } or { -1.4, 0, 1.4 }) do
            local side = s[3] == h.y and r or fw
            local eye = vec3(c.x, c.y, floor + 1.42) + s[2] * (s[3] + far) + side * along
            sight.forget()
            local got = {}
            for name in pairs(sight.from(eye, o, comps, {}, false)) do got[#got + 1] = name end
            if #got > 0 then
              table.sort(got)
              local key = table.concat(got, '+') .. ' from ' .. s[1]
              said[key] = (said[key] or 0) + 1
            end
          end
        end
      end
      local list, names = {}, {}
      for k, n in pairs(said) do list[#list + 1] = k .. ' x' .. n end
      for _, cc in ipairs(comps) do names[#names + 1] = cc.id .. '=' .. cc.name end
      table.sort(list)
      _G.shutSays[#_G.shutSays + 1] = model .. ' (' .. table.concat(names, ', ') .. '): ' .. (#list == 0 and 'shut' or table.concat(list, '; '))
      o:delete()
      job.sleep(0.5)
    else _G.shutSays[#_G.shutSays + 1] = model .. ': not here' end
  end
  _G.shutLeft = 0
end
core_jobsystem.create(job)
return #models .. ' cars, some ' .. #models * 5 .. ' s'
