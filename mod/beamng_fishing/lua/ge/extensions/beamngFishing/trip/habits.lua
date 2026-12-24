-- The habits of old cars (Pacific Drive's quirks, the most loved thing in it): many a car of a trip has one, always the same, harmless: a bad earth, a loose relay, a worn
-- latch, never a ghost. The first times it's a surprise; when it has happened LEARN times you know it, and the phone says so. lua/vehicle/extensions/bfishHabit.lua does them.
-- Pure (tests/test_career.lua); career.lua loads them into the car you sit in.
local M = {}

M.LEARN = 3                 -- times until you know it
M.SHARE = 0.75              -- of the cars have one

-- say: when you know it (%s: the car); short: in the phone
M.LIST = {
  { id = 'honks', say = 'Hard left, and the %s honks: a wire in its column is worn through.', short = 'Honks at hard left turns: a worn wire' },
  { id = 'winks', say = 'Brake hard and the %s indicates right. A bad earth: everything back there shares one.', short = 'Indicates right when you brake: a bad earth' },
  { id = 'flashes', say = 'The %s flashes its lights at every bump: a loose relay. Not worth an afternoon.', short = 'Flashes its lights at bumps: a loose relay' },
  { id = 'warns', say = 'The %s puts its hazards on in reverse. Somebody put a plug back wrong, and got used to it.', short = 'Hazard lights in reverse: a plug put back wrong' },
  { id = 'greets', say = 'The %s blinks as it starts: the light switch and the ignition share a wire they should not.', short = 'Blinks as it starts: a shared wire' },
  { id = 'bows', say = 'Reverse, and the bonnet of the %s pops: the latch is worn. The catch holds. So far.', short = 'Its bonnet pops in reverse: a worn latch' },
}
M.byId = {}
for _, h in ipairs(M.LIST) do M.byId[h.id] = h end

-- 0..1 from a text (a car's id) and a number, the same always.
local function hash(s, n)
  local h = 5381 + n * 7919
  local function mix(x)
    h = bit.tobit(bit.bxor(h, x) * 27437)
    h = bit.bxor(h, bit.rshift(h, 13))
  end
  for i = 1, #s do mix(s:byte(i)) end
  for i = 1, 3 do mix(n + i * 101) end
  return bit.band(h, 0x3fffffff) / 0x40000000
end

-- The habit of a car by its record's id, or nil: it has none. sure: one of your own first car's: it always has one.
function M.of(id, sure)
  id = tostring(id)
  if not sure and hash(id, 1) >= M.SHARE then return nil end
  return M.LIST[1 + math.floor(hash(id, 2) * #M.LIST)].id
end

-- It happened: rec.habit's count goes up. Returns what's said now that you know it, or nil.
function M.seen(rec, id)
  if rec.habit ~= id then return nil end
  rec.habitSeen = (rec.habitSeen or 0) + 1
  if rec.habitSeen ~= M.LEARN then return nil end
  return M.byId[id].say:format((tostring(rec.name or 'car'):gsub('^%S+ ', '')))
end

-- What the phone says of it: nil, until you know it.
function M.known(rec)
  local h = rec.habit and M.byId[rec.habit]
  return h and (rec.habitSeen or 0) >= M.LEARN and h.short or nil
end

return M
