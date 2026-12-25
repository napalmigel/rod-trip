-- Goals: a short list of things to do next, each of them something the game has that you may not have found (the bank
-- stick, the car's boot, a far market, night fishing, the boat), and paid once. They never bar anything: everything
-- can be done in any order, the first three not done yet are the ones shown. A goal is either a number the profile
-- keeps anyway (count: fish caught, species, money) or something that happened (event: core.lua says so with note()).
-- The state is the profile's p.goals = { done = { [id] = true }, n = { [id] = how many so far } }. Pure
-- (tests/test_goals.lua).
local M = {}

local function species(p)
  local n = 0
  for id, j in pairs(p.journal or {}) do
    if id ~= 'boot' and id ~= 'tyre' and (tonumber(j.count) or 0) > 0 then n = n + 1 end
  end
  return n
end
local function best(p)
  local kg = 0
  for id, j in pairs(p.journal or {}) do
    if id ~= 'boot' and id ~= 'tyre' then kg = math.max(kg, tonumber(j.bestKg) or 0) end
  end
  return kg
end
local function total(key) return function(p) return tonumber(p.totals and p.totals[key]) or 0 end end

-- pay: $ once; count(p) and of: done when the count reaches it; event: done when it was noted `of` times (1 if nil)
M.LIST = {
  { id = 'first', pay = 15, title = 'Catch a fish', text = 'Take out the rod (1), face the water. Hold the left mouse, let go to cast.',
    count = total('fish'), of = 1 },
  { id = 'cold', pay = 10, title = 'Put a fish in the cooler', text = 'Hold the fish, look at the cooler and click.',
    event = 'cooler' },
  { id = 'stow', pay = 15, title = 'Pack the car', text = 'Carry the cooler to your car, look at the car, press E.',
    event = 'stow' },
  { id = 'sell', pay = 20, title = 'Sell a catch', text = 'Drive to a market with the cooler in the car.',
    event = 'sold' },
  { id = 'dig', pay = 10, title = 'Dig for worms', text = 'With empty hands, look at soft ground by the water and hold '
    .. 'the left mouse.', event = 'dug' },
  { id = 'five', pay = 25, title = 'Catch 5 species', text = 'Try different baits and different waters.',
    count = species, of = 5 },
  { id = 'ice', pay = 15, title = 'Keep the catch on ice', text = 'Put a bag of ice in a cool box.',
    event = 'ice' },
  { id = 'lure', pay = 30, title = 'Catch a fish on a lure', text = 'Cast a spinner and reel it in, with pauses.',
    event = 'lure' },
  { id = 'rest', pay = 30, title = 'Catch a fish on a bank stick', text = 'Place the rod on the stick (E) and wait. '
    .. 'The bell rings at a bite.', event = 'rest' },
  { id = 'sit', pay = 15, title = 'Sit by the water', text = 'Sit in a folding chair (E): fish bite '
    .. 'sooner.', event = 'sit' },
  { id = 'cook', pay = 30, title = 'Cook your catch', text = 'Light a fire bowl with firewood, put a fish on the '
    .. 'grate, turn it halfway.', event = 'cook' },
  { id = 'sleep', pay = 30, title = 'Sleep by the water', text = 'Pitch a tent and sleep until dawn or dusk, the best '
    .. 'hours to fish.', event = 'sleep' },
  { id = 'order', pay = 30, title = "Fill a market's order", text = 'Every day each market wants certain fish and pays '
    .. 'more for them.', event = 'order' },
  { id = 'five_kg', pay = 40, title = 'Catch a 5 kg fish', text = 'Loosen the drag when it runs, pull the rod the other '
    .. 'way.', count = best, of = 5 },
  { id = 'night', pay = 40, title = 'Catch a fish at night', text = 'Zander, wels and conger feed after dark. A lit '
    .. 'lantern attracts them.', event = 'night' },
  { id = 'minnow', pay = 25, title = 'Trap live bait', text = 'Throw a minnow trap in the water, wait, pull it out.',
    event = 'minnow' },
  { id = 'far', pay = 50, title = 'Sell far away', text = 'Fish sold more than 5 km from where you caught them '
    .. 'pay more.', event = 'far' },
  { id = 'alive', pay = 40, title = 'Sell a live fish', text = 'A keepnet in the water or a livewell in the car keeps '
    .. 'fish alive.', event = 'alive' },
  { id = 'afloat', pay = 60, title = 'Catch a fish from the boat', text = 'Big fish live in deep water.',
    event = 'afloat' },
  { id = 'troll', pay = 60, title = 'Catch a fish trolling', text = 'Pull a spinner slowly behind the boat.',
    event = 'troll' },
  { id = 'event', pay = 50, title = 'Fish at an event', text = 'See Events on the phone (K): near you and around the '
    .. 'world.', event = 'event' },
  { id = 'podium', pay = 100, title = 'Win prize money', text = 'Finish in the top three of a contest.',
    event = 'podium' },
  { id = 'ten', pay = 100, title = 'Catch 10 species', text = 'Rivers, lakes and the sea have different fish.',
    count = species, of = 10 },
  { id = 'trophy', pay = 120, title = 'Catch a trophy', text = 'A very heavy fish of its species. Species on the phone shows the weight.',
    count = total('trophy'), of = 1 },
  { id = 'golden', pay = 100, title = 'Catch a golden fish', text = 'About 3 in 100 fish are golden.',
    count = total('gold'), of = 1 },
  { id = 'twenty', pay = 300, title = 'Catch 20 species', text = 'Almost every species there is.', count = species, of = 20 },
}
M.SHOW = 3                  -- how many are shown as the next ones
local byId = {}
for _, g in ipairs(M.LIST) do byId[g.id] = g end
function M.goal(id) return byId[id] end

-- What a goal pays this player: on the road (career.lua's purse: p.goalShare) a part of it. The whole list is $1360, and one begins there with $60.
function M.pay(p, g) return math.max(1, math.floor(g.pay * (tonumber(p.goalShare) or 1) + 0.5)) end

function M.normalize(p)
  local g = type(p.goals) == 'table' and p.goals or {}
  local done, n = {}, {}
  for id, v in pairs(type(g.done) == 'table' and g.done or {}) do if byId[id] and v then done[id] = true end end
  for id, v in pairs(type(g.n) == 'table' and g.n or {}) do if byId[id] and tonumber(v) then n[id] = tonumber(v) end end
  p.goals = { done = done, n = n }
  return p
end

-- How far along a goal is: so many, of how many.
function M.progress(p, g)
  local of = g.of or 1
  if p.goals.done[g.id] then return of, of end
  local n = g.count and g.count(p) or (p.goals.n[g.id] or 0)
  return math.min(n, of), of
end

-- The goals reached now that weren't before: each paid into p.money. Returns them ({} for none) and the sum. Called
-- after anything that counts, and once when the game is loaded (what an older save has done already).
function M.settle(p)
  if type(p.goals) ~= 'table' or not p.goals.done then M.normalize(p) end
  local out, sum = {}, 0
  for _, g in ipairs(M.LIST) do
    if not p.goals.done[g.id] then
      local n, of = M.progress(p, g)
      if n >= of then
        p.goals.done[g.id], p.goals.n[g.id] = true, nil
        out[#out + 1], sum = g, sum + M.pay(p, g)
      end
    end
  end
  p.money = (tonumber(p.money) or 0) + sum
  return out, sum
end

-- Something happened (an event's name). Returns settle's.
function M.note(p, event)
  if type(p.goals) ~= 'table' or not p.goals.done then M.normalize(p) end
  local hit = false
  for _, g in ipairs(M.LIST) do
    if g.event == event and not p.goals.done[g.id] then p.goals.n[g.id], hit = (p.goals.n[g.id] or 0) + 1, true end
  end
  if not hit then return {}, 0 end
  return M.settle(p)
end

-- The next ones to do (at most SHOW), for the tackle box; how many are done, of how many.
function M.next(p, n)
  local out, done = {}, 0
  for _, g in ipairs(M.LIST) do
    if p.goals and p.goals.done and p.goals.done[g.id] then done = done + 1
    elseif #out < (n or M.SHOW) then out[#out + 1] = g end
  end
  return out, done, #M.LIST
end

return M
