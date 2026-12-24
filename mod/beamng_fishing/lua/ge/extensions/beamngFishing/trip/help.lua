-- 'Need help?' on the phone's Road app (docs/trip/design.md, Stranded): how badly you need it, what whoever still drives takes for a lift, and the car you left behind, in words.
-- Pure (tests/test_help.lua); career.lua asks it and does what's pressed, stranded.lua knows where a lift goes.
local M = {}

M.CHARGE = 0.15             -- of your charge: less than this left over is a reason to call
M.FUEL, M.BATTERY = 0.005, 0.06   -- of a tank, of a car's battery: as good as none
M.CAR_M = 150               -- m: a car farther off than this isn't with you: it's left behind
M.ROOF_Z = 0.3              -- how upright a car stands (1: on its wheels, -1: on its roof): under this it lies there
M.LIFT = 10                 -- $ for a lift
M.TOW_MOST = 150            -- $ for a tow on the planet, however far

-- Why help is needed now, the worst first: a few words and an id, or nil: it isn't. c: { charge = yours 0..1, car = m to the nearest of your cars (nil: there is none here), up, dead (its engine is done for), drowned (there is water in it),
-- fuel, battery = 0..1 (false: there's none in it; nil: not known), stands (you aren't driving) }.
function M.why(c)
  if c.charge and c.charge < M.CHARGE then return string.format('You have %d %% left', math.floor(100 * math.max(0, c.charge) + 0.5)), 'charge' end
  if not c.car or c.car > M.CAR_M then return 'No car of yours is here', 'car' end
  if c.up and c.up < M.ROOF_Z then return c.up < -0.5 and 'It lies on its roof' or 'It lies on its side', 'up' end
  if c.dead then return c.fuel and c.fuel <= M.FUEL and 'No petrol, and its engine is done for' or 'Its engine is done for', 'engine' end
  if c.drowned then return 'There is water in its engine', 'engine' end
  if c.fuel and c.fuel <= M.FUEL then return 'It has no petrol left', 'fuel' end
  if c.battery == false then return 'It has no battery', 'battery' end
  if c.battery and c.battery <= M.BATTERY and c.stands then return 'Its battery is flat', 'battery' end
end
-- Would it help to be set on the road again near by (it's stuck), or must it go where help is?
function M.far(id) return id == 'engine' or id == 'fuel' or id == 'battery' end

-- What he takes for a lift: { price, pay ($ of yours), thing (one of things, or nil), owe ($ he remembers: the next one takes it), text }. owed: what he remembers from the last time; things: what you could give
-- instead ({ id, name, worth } ...): the cheapest that makes up for it, else the best there is.
function M.lift(money, prices, owed, things)
  local price = math.floor(M.LIFT * (prices or 1) + 0.5) + (owed or 0)
  local out = { price = price, pay = math.min(math.max(0, money), price), owe = 0 }
  local short = price - out.pay
  if short > 0 then
    for _, t in ipairs(things or {}) do
      local b = out.thing
      if not b or (t.worth >= short and (b.worth < short or t.worth < b.worth)) or (b.worth < short and t.worth > b.worth) then out.thing = t end
    end
    if not out.thing then out.owe = short end
  end
  local give = {}
  if out.pay > 0 then give[#give + 1] = '$' .. out.pay end
  if out.thing then give[#give + 1] = 'your ' .. out.thing.name:lower() end
  out.text = #give > 0 and 'He takes ' .. table.concat(give, ' and ') .. (out.owe > 0 and ', and remembers the rest' or '') or 'You have nothing: he remembers it'
  return out
end

-- When a car was left: 'left 18:40', '... yesterday', '... 3 days ago'. left: { day, hour }.
function M.left(left, day)
  if type(left) ~= 'table' or not left.hour then return nil end
  local n = (day or left.day or 1) - (left.day or day or 1)
  local at = string.format('%d:%02d', math.floor(left.hour) % 24, math.floor(left.hour % 1 * 60))
  return 'left ' .. at .. (n == 1 and ' yesterday' or n > 1 and ', ' .. n .. ' days ago' or '')
end

function M.things(n) return n == 0 and 'nothing in it' or n == 1 and '1 thing in it' or n .. ' things in it' end

return M
