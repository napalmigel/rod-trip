-- The sounds (sfx.lua): several takes never play the same one twice running, and every file that's named is there.
local stubs = require('stubs')
local h = require('helpers')
local sfx = require('beamngFishing/sfx')
local T = {}

local DIR = ROOT .. '/mod/beamng_fishing/art/sound/beamngFishing/'
local function there(file)
  local f = io.open(DIR .. file .. '.wav', 'rb')
  if f then f:close() end
  return f ~= nil
end

local function whole(sounds)
  for name, s in pairs(sounds) do
    if s.file then for k = 1, s.takes or 1 do h.eq(there(s.file .. (s.takes and k or '')), true, name .. ': ' .. s.file .. (s.takes and k or '')) end end
  end
end

function T.everyFileIsThere()
  whole(sfx.SOUNDS)
  whole(require('beamngFishing/trip/fluids').SOUNDS)
  for _, name in ipairs({ 'impactgun', 'gunspin', 'weld', 'spanner', 'glug', 'hum', 'static', 'crackle' }) do h.eq(there(name), true, name) end
end

-- (named by their path: the boat's motor, in a car's Lua, isn't in SOUNDS)
function T.everyPathIsThere()
  local n = 0
  for _, path in ipairs({ 'lua/vehicle/controller/bfishBoat.lua', 'lua/vehicle/controller/bfishItem.lua', 'lua/ge/extensions/beamngFishing/evening.lua',
    'lua/ge/extensions/beamngFishing/boat.lua', 'lua/ge/extensions/beamngFishing/ducks.lua' }) do
    local f = io.open(ROOT .. '/mod/beamng_fishing/' .. path, 'rb')
    if f then
      for file in f:read('*a'):gmatch('art/sound/beamngFishing/([%w_]+)%.wav') do n = n + 1 h.eq(there(file), true, path .. ': ' .. file) end
      f:close()
    end
  end
  h.eq(n > 0, true, 'the outboard at least')
end

function T.neverTheSameTakeTwice()
  local last, heard = nil, {}
  for _ = 1, 60 do
    sfx.play('bolt')
    local now = stubs.sounds[#stubs.sounds]
    h.eq(now ~= last, true, 'another one')
    last, heard[now] = now, true
  end
  local n = 0
  for _ in pairs(heard) do n = n + 1 end
  h.eq(n, 4, 'all four are heard')
end

return T
