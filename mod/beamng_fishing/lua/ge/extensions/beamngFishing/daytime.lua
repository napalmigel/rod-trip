-- What time it is on the level's clock. It's one object, there as long as the level is, but the game's getObjectByClass looks for it among all of the level's objects each time: 1.6 ms on Utah, and the
-- mod asks every frame (measured 24 December 2026: more than all the rest of it together on foot). So it's found once and known by its id from then on.
local M = {}

M.AGAIN_S = 4               -- s till a level that had no clock is looked through again

local id, none = nil, nil   -- the clock's id; when there was none
local function now() return os.clockhp and os.clockhp() or os.clock() end

local function clock()
  local tree = rawget(_G, 'scenetree')
  local o = id and tree and tree.findObjectById and tree.findObjectById(id) or nil
  if o and o.time ~= nil then return o end
  id = nil
  if none and now() - none < M.AGAIN_S then return nil end
  local ok, tod = pcall(getObjectByClass, 'TimeOfDay')
  tod = ok and tod or nil
  none = not tod and now() or nil
  if tod and tod.getId and tree and tree.findObjectById then id = tod:getId() end
  return tod
end

-- The hour of day (0..24; BeamNG's 0 is noon), or nil without a clock.
function M.hour()
  local tod = clock()
  if not tod or tod.time == nil then return nil end
  return ((tonumber(tod.time) + 0.5) % 1) * 24
end

-- Another level.
function M.forget() id, none = nil, nil end

return M
