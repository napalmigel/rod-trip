-- Dev helper (tidy.py): the walker's own state, answered into _G.tidyWalker a moment later.
_G.tidyWalker = nil
local v = getPlayerVehicle(0)
if not v then _G.tidyWalker = 'none' return 'none' end
v:queueLuaCommand([[
local pc = controller.getControllerSafe('playerController')
local ext = {}
for _, n in ipairs({ 'bfishRobot', 'bfishSight', 'bfishFluids', 'bfishLids', 'bfishShop', 'bfishTyre', 'bfishHabit', 'bfishWreck', 'bfishField', 'bfishDebend' }) do if rawget(_G, n) then ext[#ext + 1] = n end end
local src = type(pc.walkUpDown) == 'function' and debug.getinfo(pc.walkUpDown, 'S').short_src:match('([%w_]+)%.lua') or '-'
obj:queueGameEngineLua(string.format('_G.tidyWalker=%q', string.format('walk=%s frozen=%s ext=%s', tostring(src), tostring(electrics.values.freezeState), table.concat(ext, '+'))))
]])
return v:getJBeamFilename()
