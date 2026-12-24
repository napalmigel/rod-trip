-- The trip mode's own things (trip/): what each is, weighs, costs and takes up, in one line an item, in trip/gear_<area>.lua. camp.lua,
-- items.lua, grids.lua and stow.lua take them from here, so they lie about, are carried, packed and sold as camp gear is.
-- A line: { id = 'jerrycan',            -- also its model: tools/assets/trip_<area>.py's ITEMS['jerrycan'] -> part bfish_jerrycan, stow_jerrycan.dae
--   name = 'Jerry can', desc = '...', price = 12, mass = 1.6,   -- kg; 0 or no price: not for sale. shop = false: never in the shop's list
--   radius = 0.22,                     -- m: how near the eyes' ray must pass to pick it out
--   cells = { 1, 2 }, litres = 20,     -- in the inventory; in a car
--   stands = true, tall = true,        -- it's set down upright; it's looked at along its height
--   pose = 'side',                     -- how it lies packed in a car: 'side', 'lay' (on its back); nil: as it stands
--   also = function(rec) end,          -- a second model in the same place there (a can's band), its name or nil
--   out = 0.2, reach = 3.5 }           -- m it's held farther out; m it's reached from (if not as the rest)
-- Its state (what's in a can, a battery's charge) goes in its record: it.data.<field>, kept in the bag too when `keeps` names the fields
-- (keeps = { 'of', 'l' }: such a thing is one of its own, not one of a pile).
-- Pure.
local M = {}

M.AREAS = { 'workshop', 'fluids', 'robot', 'world', 'career' }
M.LIST = {}
M.byId = {}

for _, area in ipairs(M.AREAS) do
  local ok, list = pcall(require, 'beamngFishing/trip/gear_' .. area)
  if ok and type(list) == 'table' then
    for _, g in ipairs(list) do
      if g.id and not M.byId[g.id] then
        g.trip, g.area = true, area
        M.LIST[#M.LIST + 1], M.byId[g.id] = g, g
      end
    end
  elseif not ok and not tostring(list):find('not found') and log then
    log('E', 'beamngFishing', 'trip gear of ' .. area .. ': ' .. tostring(list))
  end
end

return M
