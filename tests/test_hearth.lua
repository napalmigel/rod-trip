-- The camp's rules (hearth.lua): wood burning down, a fish on the grate, and what warm, fed and rested do.
require('stubs')
local hearth = require('beamngFishing/hearth')
local h = require('helpers')
local T = {}

local function burning(bundles)
  local rec = {}
  for _ = 1, bundles or 1 do hearth.addWood(rec) end
  hearth.light(rec)
  hearth.burn(rec, 60)
  return rec
end
local function cookTo(rec, u)                            -- (cooked till u of its time; what was said on the way)
  local said = {}
  while rec.grill.t / hearth.cookTime(rec.grill.c.kg) < u do
    local e = hearth.cook(rec, 0.25)
    if e then said[#said + 1] = e end
  end
  return table.concat(said, ' ')
end

function T.woodBurnsDown()
  local rec = {}
  h.eq(hearth.light(rec), false, 'no wood, no fire')
  h.eq(hearth.addWood(rec), true)
  h.eq(hearth.flames(rec), 0, 'not lit yet')
  h.eq(hearth.light(rec), true)
  local first = hearth.flames(rec)
  hearth.burn(rec, hearth.FULL_S)
  assert(hearth.flames(rec) > first, 'it catches')
  h.eq(hearth.hot(rec), true)
  local t = hearth.FULL_S
  while not hearth.burn(rec, 1) do t = t + 1 end
  h.near(t, hearth.LOG_S, 3, 'a bundle lasts')
  h.eq(rec.lit, nil, 'out') h.eq(rec.fuel, nil)
end

function T.itHoldsSoMuchAndRainEatsIt()
  local rec = {}
  local n = 0
  while hearth.addWood(rec) do n = n + 1 end
  h.eq(n, 3, 'three bundles')
  hearth.light(rec)
  local dry = rec.fuel
  hearth.burn(rec, 10, 1)
  h.near(dry - rec.fuel, 10 * hearth.WET_X, 1e-6, 'faster in the rain')
end

function T.whatGoesOnTheGrate()
  local cold = {}
  h.eq(hearth.grill(cold, { kg = 1 }), false, 'no fire')
  local rec = burning()
  h.eq(hearth.grill(rec, { kg = 1, junk = true }), false, 'not a boot')
  h.eq(hearth.grill(rec, { kg = 9 }), false, 'nor a monster')
  h.eq(hearth.grill(rec, { kg = 1 }), true)
  h.eq(hearth.grill(rec, { kg = 1 }), false, 'one at a time')
end

function T.turnedInTimeItIsPerfect()
  local rec = burning(2)
  hearth.grill(rec, { kg = 0.8 })
  h.eq(cookTo(rec, 0.5), 'turn', 'it says when')
  h.eq(select(2, hearth.food(rec.grill)), 'raw')
  h.eq(hearth.turn(rec), true)
  h.eq(hearth.turn(rec), false, 'once')
  h.eq(cookTo(rec, 1.0), 'done')
  h.eq(select(2, hearth.food(rec.grill)), 'perfect')
  cookTo(rec, 1.3)
  h.eq(select(2, hearth.food(rec.grill)), 'good', 'a little long')
  h.eq(cookTo(rec, 1.5), 'burnt')
  h.eq(select(2, hearth.food(rec.grill)), 'burnt')
end

function T.neverTurnedOrTooLate()
  local rec = burning(2)
  hearth.grill(rec, { kg = 0.8 })
  cookTo(rec, 1.0)
  h.eq(select(2, hearth.food(rec.grill)), 'uneven', 'never turned')
  rec = burning(2)
  hearth.grill(rec, { kg = 0.8 })
  cookTo(rec, 0.8)
  hearth.turn(rec)
  cookTo(rec, 1.0)
  h.eq(select(2, hearth.food(rec.grill)), 'good', 'late, but eatable')
end

function T.aLowFireCooksNothing()
  local rec = burning()
  hearth.grill(rec, { kg = 0.5 })
  while rec.fuel > hearth.LOW_S do hearth.burn(rec, 1) end
  local t = rec.grill.t
  h.eq(hearth.cook(rec, 5), nil)
  h.eq(rec.grill.t, t, 'it only lies there')
end

function T.whatACampDoes()
  local p = {}
  hearth.normalize(p)
  h.eq(hearth.helps(p).window, 1, 'nothing yet')
  hearth.wear(p, 1, true)
  h.eq(hearth.helps(p).window, hearth.WARM_WINDOW, 'warm by the fire')
  hearth.wear(p, hearth.WARM_S + 1, false)
  h.eq(hearth.helps(p).window, 1, 'and cold again')
  local s, what = hearth.eat(p, { c = { kg = 1 }, t = hearth.cookTime(1), turned = 0.5 })
  h.eq(what, 'perfect') h.eq(s, hearth.FED_S.perfect)
  h.eq(hearth.helps(p).line, hearth.FED_LINE)
  h.eq(hearth.eat({}, { c = { kg = 1 }, t = 1 }), 0, 'raw: nothing')
  hearth.sleep(p)
  h.eq(hearth.helps(p, true).tire, hearth.RESTED_TIRE)
  h.eq(hearth.helps(p, true).wait, hearth.SEAT_WAIT, 'sitting')
  h.eq(hearth.helps(p).wait, 1, 'standing')
end

function T.brokenSavesAreMended()
  local p = { comfort = { warm = 'x', fed = -3, rested = 1e9, other = 5 } }
  hearth.normalize(p)
  h.eq(p.comfort.warm, nil) h.eq(p.comfort.fed, nil) h.eq(p.comfort.rested, 4 * 3600) h.eq(p.comfort.other, nil)
end

return T
