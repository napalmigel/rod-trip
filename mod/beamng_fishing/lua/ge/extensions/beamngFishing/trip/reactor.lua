-- The bioreactor, the rules: a pressure cooker with a mind of its own. Fish in through its hatch, charge out of its socket, fish oil into
-- the jar under its tap. It chews one fish at a time, holds three more, and keeps what it made in its cell until you plug in. Spoiled
-- fish does even better (it's what biogas is); bones pile up in it until you shake them out, a boot in the hatch chokes it. Its valve
-- stands open: slow and safe. Shut it and it cooks faster and gives more, the needle climbs, it whistles; forget it and it blows its
-- hatch open, with your supper.
-- Its state is its own record's: r = { stomach = { { name, kg, charge, oil, secs, id } ... }, t (s on the first), cell (charges, 0..CELL),
-- jar (l), bones (0..1), choke (what's stuck: a catch), shut (the valve), bar (pressure 0..1), hot (s till it can be lit again) }.
-- Pure (tests/test_trip_reactor.lua); trip/robot.lua and trip/boiler.lua are the game's side.
local M = {}

M.CHARGE = 0.33             -- charges a kilo of fish gives ...
M.POWER = 0.5               -- ... by its weight to this power: four times the fish, twice the charge
M.ALIVE_X = 0.9             -- x: still alive (water and indignation)
M.ROT_X = 1.5               -- x: spoiled right through
M.FAT_X = 0.2               -- x as much more, the fattest
M.OIL_L = 0.10              -- l of oil a kilo of the fattest fish gives (by the same power)
M.KG_MAX = 30               -- kg: bigger doesn't go through the hatch
M.STOMACH = 4               -- fish in it at most (one on the boil, the rest waiting)
M.CELL = 1.5                -- charges it keeps
M.JAR = 0.5                 -- l of oil its jar holds
M.COOK_S, M.COOK_KG_S, M.COOK_MAX_S = 18, 30, 150   -- s a fish takes: so much, and so much more by the root of its weight

M.SHUT_X = 1.9              -- x as fast with the valve shut ...
M.SHUT_GIVES = 1.2          -- ... and x as much charge
M.BAR_OPEN = 0.3            -- the pressure it cooks at with the valve open
M.BAR_S = 34                -- s from there to bursting, shut
M.FALL_S = 6                -- s to fall by the whole scale, opened (or empty)
M.WHISTLE = 0.62            -- it whistles from here ...
M.DANGER = 0.82             -- ... and jumps about from here
M.HOT_S = 45                -- s it needs after it blew
M.BONES = 0.12              -- how much a fish leaves of a full load of bones (and a big one more)
M.PLUG_S = 10               -- s from empty to full at its socket, as long as its cell has that much

-- how fat a fish is (0..1): the rest LEAN
M.LEAN = 0.2
M.FAT = { mackerel = 1, salmon = 1, conger = 0.9, wels = 0.8, carp = 0.6, rtrout = 0.6, btrout = 0.5, tench = 0.5, mullet = 0.5, bream = 0.45,
  grayling = 0.4, chub = 0.35, roach = 0.3 }

function M.normalize(r)
  r.stomach = type(r.stomach) == 'table' and r.stomach or {}
  r.t, r.cell, r.jar = tonumber(r.t) or 0, math.max(0, math.min(M.CELL, tonumber(r.cell) or 0)), math.max(0, math.min(M.JAR, tonumber(r.jar) or 0))
  r.bones, r.bar = math.max(0, tonumber(r.bones) or 0), math.max(0, math.min(1, tonumber(r.bar) or 0))
  return r
end

-- What a catch is worth to it: charges, l of oil, s it takes.
function M.worth(c)
  local kg = math.max(0.02, tonumber(c.kg) or 0.3)
  local fat = M.FAT[c.id] or M.LEAN
  local x = (tonumber(c.alive) or 0) > 0 and M.ALIVE_X or 1 + (M.ROT_X - 1) * (1 - math.max(0, math.min(1, tonumber(c.fresh) or 1)))
  return M.CHARGE * kg ^ M.POWER * x * (1 + M.FAT_X * fat), M.OIL_L * fat * kg ^ M.POWER,
    math.min(M.COOK_MAX_S, M.COOK_S + M.COOK_KG_S * math.sqrt(kg))
end

-- Would it take this one? True, or false and why.
function M.takes(r, c)
  if r.choke then return false, 'Something is stuck in it' end
  if (r.hot or 0) > 0 then return false, 'It is too hot still: let it cool' end
  if #r.stomach >= M.STOMACH then return false, 'Its mouth is full' end
  if c.junk and (tonumber(c.kg) or 1) > 3 then return false, 'It clamps its hatch shut' end
  if not c.junk and (tonumber(c.kg) or 0) > M.KG_MAX then return false, 'Too big for its hatch' end
  return true
end

-- A catch into its hatch. True and what it did ('eats', 'chokes'), or false and why.
function M.feed(r, c)
  M.normalize(r)
  local ok, why = M.takes(r, c)
  if not ok then return false, why end
  if c.junk then r.choke = c return true, 'chokes' end
  local charge, oil, secs = M.worth(c)
  r.stomach[#r.stomach + 1] = { name = c.name, id = c.id, kg = c.kg, charge = charge, oil = oil, secs = secs }
  return true, 'eats'
end

-- Which of these catches it is given first (their index): the one furthest gone; nil: none it takes.
function M.pick(r, catches)
  local best, worst
  for i, c in ipairs(catches) do
    if not c.junk and M.takes(r, c) then
      local f = ((tonumber(c.alive) or 0) > 0 and 1 or 0) + (tonumber(c.fresh) or 1)
      if not worst or f < worst then best, worst = i, f end
    end
  end
  return best
end

function M.cooking(r) return #r.stomach > 0 and not r.choke and (r.hot or 0) <= 0 and r.bones < 1 and r.cell < M.CELL end

-- dt s of it (standing up, on the ground; cook, below). Returns what happened: a list of 'done' (one fish), 'whistle', 'danger', 'blew', 'full', 'bones', 'empty'.
local function step1(r, dt, out)
  if (r.hot or 0) > 0 then
    r.hot = r.hot - dt
    if r.hot <= 0 then r.hot = nil end
  end
  local on = M.cooking(r)
  local was = r.bar
  if on and r.shut then
    r.bar = math.min(1, r.bar + dt / M.BAR_S * (1 - M.BAR_OPEN))
  else
    local rest = on and M.BAR_OPEN or 0
    if r.bar > rest then r.bar = math.max(rest, r.bar - dt / M.FALL_S) else r.bar = math.min(rest, r.bar + dt / 12) end
  end
  if was < M.WHISTLE and r.bar >= M.WHISTLE then out[#out + 1] = 'whistle' end
  if was < M.DANGER and r.bar >= M.DANGER then out[#out + 1] = 'danger' end
  if r.bar >= 1 then
    r.stomach, r.t, r.bar, r.hot, r.shut = {}, 0, 0, M.HOT_S, nil
    out[#out + 1] = 'blew'
    return
  end
  if not on then return end
  local left = dt * (r.shut and M.SHUT_X or 1)
  while left > 0 and M.cooking(r) do
    local f = r.stomach[1]
    local step = math.min(left, f.secs - r.t)
    local share = step / f.secs
    r.cell = math.min(M.CELL, r.cell + f.charge * share * (r.shut and M.SHUT_GIVES or 1))
    r.jar = math.min(M.JAR, r.jar + f.oil * share)
    r.t, left = r.t + step, left - step
    if r.t >= f.secs - 1e-6 then
      table.remove(r.stomach, 1)
      r.t = 0
      r.bones = math.min(1, r.bones + M.BONES * math.max(1, math.min(3, (tonumber(f.kg) or 1) / 3)))
      out[#out + 1] = 'done'
      if r.bones >= 1 then out[#out + 1] = 'bones' end
    end
  end
  if r.cell >= M.CELL then out[#out + 1] = 'full' end
  if #r.stomach == 0 then
    r.shut = nil                                         -- (nothing on the boil: the valve drops open)
    out[#out + 1] = 'empty'
  end
end

function M.cook(r, dt)
  local out = {}
  while dt > 0 do                                        -- (an hour at once is an hour of seconds, till there's nothing to do)
    local d = math.min(1, dt)
    if dt > 1 and not M.cooking(r) and r.bar <= 0 then d = dt end
    step1(r, d, out)
    dt = dt - d
  end
  return out
end

-- The valve: open, or shut. Returns whether it's shut now.
function M.valve(r)
  r.shut = not r.shut and M.cooking(r) or nil
  return r.shut == true
end

-- What's stuck out of its hatch: the catch, or nil. The bones out: whether there were any worth it.
function M.unchoke(r) local c = r.choke r.choke = nil return c end
function M.shake(r) local b = r.bones r.bones = 0 return b >= 0.1 end

-- dt s plugged into its socket with your charge at c (0..1): how much of it goes over.
function M.give(r, dt, c)
  local x = math.min(dt / M.PLUG_S, r.cell, math.max(0, 1 - c))
  r.cell = r.cell - x
  return x
end

-- How far it is with the one on the boil (0..1).
function M.progress(r) local f = r.stomach[1] return f and r.t / f.secs or 0 end

return M
