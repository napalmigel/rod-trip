-- No file of ours sets a global by accident: a name used above its `local`, or a `local` forgotten, writes into everybody's table without a word, and the variable that
-- was meant stays as it was. (24 December 2026: world.lua cleared `inIt` 440 lines above its declaration; a second wanted part was never found in a wreck already looked through.)
local h = require('helpers')
local util = require('jit.util')
local T = {}

local function op(fn, pc)
  local ins = util.funcbc(fn, pc)
  if ins then return bit.band(ins, 0xff), bit.rshift(ins, 16) end
end
-- (which instruction it is, this LuaJIT says itself)
local GSET
for pc = 1, 10 do
  local o, d = op(loadstring('x = 1'), pc)
  if o and util.funck(loadstring('x = 1'), -d - 1) == 'x' then GSET = o break end
end

-- The globals a function, and all in it, writes to: { 'name:line' ... }.
local function written(fn, out)
  for pc = 1, util.funcinfo(fn).bytecodes - 1 do
    local o, d = op(fn, pc)
    if o == GSET then out[#out + 1] = tostring(util.funck(fn, -d - 1)) .. ':' .. util.funcinfo(fn, pc).currentline end
  end
  for k = 1, util.funcinfo(fn).gcconsts do
    local c = util.funck(fn, -k)
    if type(c) == 'proto' then written(c, out) end
  end
  return out
end

function T.itSeesOne()
  h.eq(#written(assert(loadstring('local a a = 1 local function f() a = 2 end')), {}), 0)
  h.eq(table.concat(written(assert(loadstring('local M = {}\nfunction M.f()\n  late = {}\nend\nlocal late = {}\nreturn M')), {}), ' '), 'late:3')
end

function T.noneInTheMod()
  local bad, n = {}, 0
  for path in FILES:gmatch('[^\n]+') do
    n = n + 1
    for _, w in ipairs(written(assert(loadfile(path)), {})) do bad[#bad + 1] = path:match('[^/]+$') .. ' ' .. w end
  end
  assert(n > 50, n) h.eq(table.concat(bad, ', '), '')
end

return T
