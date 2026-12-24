-- What happens next, and in what words: the one door through which the trip's areas ask for anything that could go one way or another
-- (docs/trip/design.md). Behind it are seeded tables: the same trip asks the same question at the same place and gets the same answer, on any
-- map. Something cleverer (M.brain, a small model on a server) may answer in their place one day; it is asked, never waited for.
--   roll(seed, ...)                      a number 0..1 out of a seed and anything that names the case (a place, a car, a day)
--   pick(question, options, context)     one of options: { { id = , w = weight (1), when = function(context) or nil, ... } ... }, or nil if none fits.
--                                        context: { seed, key (what names this case), mem (a table kept with the trip: what was picked last is
--                                        less likely again), and whatever the options' `when` want to know (kind, hour, km, wet, ...) }
--   words(grammar, start, context)       a text put together: grammar = { start = { 'The #thing# is #where#.', ... }, thing = { ... } }; #name# is another
--                                        entry of it, or context.vars.name; #name.a# with "a" or "an", #name.cap# with a capital
--   pace(mem, km, trouble)               is it time for a piece of trouble? (one in 5 to 10 km, how.trouble times as often; never two on end)
-- Pure (tests/test_director.lua).
local spots = require('beamngFishing/trip/spots')

local M = {}

M.REPEAT = { 0.05, 0.25, 0.6 }     -- how likely the last pick is again, the one before it, the one before that (times its weight)
M.KEEP = 6                         -- how many picks a question remembers
M.TROUBLE_KM = { 5, 10 }           -- km between two pieces of trouble, at how.trouble = 1
M.DEPTH = 12                       -- how deep words may be put into each other
M.brain = nil                      -- fn(question, ids, context) -> an id, or nil: not now

function M.roll(seed, ...)
  local parts = { tostring(seed) }
  for i = 1, select('#', ...) do parts[#parts + 1] = tostring((select(i, ...))) end
  return spots.hash(tonumber(seed) or 0, table.concat(parts, '|'))   -- (stirred well: neighbours have nothing to do with each other)
end

local function remember(mem, question, id)
  if not mem then return end
  mem[question] = mem[question] or {}
  table.insert(mem[question], 1, id)
  mem[question][M.KEEP + 1] = nil
end

function M.pick(question, options, context)
  context = context or {}
  local last, fit, total = context.mem and context.mem[question] or {}, {}, 0
  for i, o in ipairs(options) do
    if not o.when or o.when(context) then
      local w = math.max(0, tonumber(o.w) or 1)
      for k = #M.REPEAT, 1, -1 do if last[k] == (o.id or i) then w = w * M.REPEAT[k] end end
      if w > 0 then
        total = total + w
        fit[#fit + 1] = { o, w }
      end
    end
  end
  if #fit == 0 then return nil end
  local got
  if M.brain then
    local ids = {}
    for i, f in ipairs(fit) do ids[i] = f[1].id end
    local ok, id = pcall(M.brain, question, ids, context)
    if ok and id ~= nil then for _, f in ipairs(fit) do if f[1].id == id then got = f[1] end end end
  end
  if not got then
    local at = M.roll(context.seed or 0, question, context.key or '', #last > 0 and context.mem.n or 0) * total
    for _, f in ipairs(fit) do
      got, at = f[1], at - f[2]
      if at < 0 then break end
    end
  end
  if context.mem then
    context.mem.n = (context.mem.n or 0) + 1
    for i, o in ipairs(options) do if o == got then remember(context.mem, question, o.id or i) end end
  end
  return got
end

local VOWEL = { a = true, e = true, i = true, o = true, u = true }
local function dress(s, how)
  if how == 'a' then return (VOWEL[s:sub(1, 1):lower()] and 'an ' or 'a ') .. s end
  if how == 'cap' then return s:sub(1, 1):upper() .. s:sub(2) end
  return s
end

function M.words(grammar, start, context)
  context = context or {}
  local n = 0
  local function put(name, depth)
    local v = context.vars and context.vars[name]
    if v ~= nil then return tostring(v) end
    local list = grammar[name]
    if not list or depth > M.DEPTH then return '' end
    if type(list) == 'string' then list = { list } end
    n = n + 1
    local s = list[1 + math.floor(M.roll(context.seed or 0, 'words', context.key or '', start, name, n) * #list)]
    return (s:gsub('#([%w_]+)%.?(%a*)#', function(sub, how) return dress(put(sub, depth + 1), how) end))
  end
  return put(start, 0)
end

function M.pace(mem, km, trouble, seed)
  trouble = math.max(0.1, tonumber(trouble) or 1)
  if not mem.next then
    mem.count = (mem.count or 0) + 1
    local a, b = M.TROUBLE_KM[1], M.TROUBLE_KM[2]
    mem.next = km + (a + (b - a) * M.roll(seed or 0, 'pace', mem.count)) / trouble
  end
  if km < mem.next then return false end
  mem.next = nil
  M.pace(mem, km, trouble, seed)                       -- (the next one is set at once)
  return true
end

return M
