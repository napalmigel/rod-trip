-- The trip itself (docs/trip/design.md §2, §7): it begins, goes on and ends here. A poor old car by the road and a boot of basics; a row of places
-- to drive to (route.lua), a log; a purse and gear of the trip's own, so your ordinary fishing save is never touched; the ways round it shut
-- (doors.lua); everything written down every minute, and there again after a restart: the cars, you, what lies about, the hour.
-- What was in the world before (your cars) is put to sleep, not deleted, and wakes where it was when the trip ends.
--   state: { purse = the trip's profile, mine = { [rec.id] = car record }, last = rec.id, me = { x, y, z, dx, dy, car }, lying = { ... }, hour,
--     road = { start, stops, m }, leg (the stop you drive to), log = { km, days, cars, legs = { { name, km, day } ... } }, tins, notes, said = { [id] = true } }
-- For the others: once(id, text), pay(sum, what), price(what), pumps(), mine(), rec(vid). The rules at the top are pure (tests/test_career.lua).
local profile = require('beamngFishing/profile')
local camp = require('beamngFishing/camp')
local trunk = require('beamngFishing/trunk')
local market = require('beamngFishing/market')
local doors = require('beamngFishing/trip/doors')
local route = require('beamngFishing/trip/route')
local atlas = require('beamngFishing/trip/atlas')
local planet = require('beamngFishing/trip/planet')
local tins = require('beamngFishing/trip/tins')
local till = require('beamngFishing/trip/till')
local seven = require('beamngFishing/trip/seven')
local stopped_ = require('beamngFishing/trip/stopped')
local habits = require('beamngFishing/trip/habits')
local tyres = require('beamngFishing/trip/tyres')
local wayout = require('beamngFishing/trip/wayout')
local radio = require('beamngFishing/trip/radio')
local help = require('beamngFishing/trip/help')
local trouble = require('beamngFishing/trip/trouble')
local spots = require('beamngFishing/trip/spots')
local wanted = require('beamngFishing/trip/wanted')
local shop = require('beamngFishing/trip/shop')
local carshop = require('beamngFishing/trip/carshop')
local book = require('beamngFishing/trip/book')

local M = { book = book }

-- The three trips. money: $ to begin with; trouble: leaks, wear, drain times this; finds: how much there is to find; prices: fuel, tows, parts; fuel: how
-- full the tank is; legs: places on the way
M.HOW = {
  easy = { name = 'Easy', text = 'A fair car, a full trunk, small troubles.', money = 120, trouble = 0.6, finds = 1.4, prices = 0.8, fuel = 0.5, legs = 3 },
  fair = { name = 'Fair', text = 'An old car, the basics, the usual troubles.', money = 60, trouble = 1, finds = 1, prices = 1, fuel = 0.3, legs = 4 },
  hard = { name = 'Hard', text = 'A worn-out car, little money, many troubles.', money = 20, trouble = 1.5, finds = 0.7, prices = 1.25, fuel = 0.18, legs = 5 },
}
M.LEVELS = { 'easy', 'fair', 'hard' }
-- On BeamNG.Earth the way is longer, and the first car a step kinder than that: how worn it is, its tank, the old dent.
M.KINDER = { easy = { worn = 0.15, fuel = 0.65, dent = 0.08 }, fair = { worn = 0.25, fuel = 0.5, dent = 0.2 }, hard = { worn = 0.4, fuel = 0.35, dent = 0.45 } }
-- The cars it may begin with (which: by the trip's seed)
M.CARS = {
  { model = 'covet', config = 'DXi_M', name = 'Ibishu Covet' },
  { model = 'pessima', config = 'LX_M', name = 'Ibishu Pessima' },
  { model = 'miramar', config = 'base_M', name = 'Ibishu Miramar' },
  { model = 'legran', config = 'base_i4_M', name = 'Bruckell LeGran' },
  { model = 'moonhawk', config = 'i6m', name = 'Bruckell Moonhawk' },
}
-- faded colours: r, g, b
M.PAINTS = { { 0.50, 0.46, 0.36 }, { 0.30, 0.17, 0.15 }, { 0.10, 0.17, 0.27 }, { 0.44, 0.31, 0.12 }, { 0.13, 0.21, 0.14 }, { 0.46, 0.45, 0.42 }, { 0.22, 0.13, 0.08 } }
-- What's in its boot (camp.lua's and tripgear.lua's ids; one that doesn't exist is left out), and the worms in your backpack
M.BOOT = {
  easy = { 'jack', 'unbolter', 'stitcher', 'reactor', 'oiler', 'sealant', 'sealant', 'tyrepump', 'debender', 'jerrycan', 'jerrycan', 'beer', 'beer', 'cigar', 'chair' },
  fair = { 'jack', 'unbolter', 'reactor', 'oiler', 'sealant', 'tyrepump', 'jerrycan', 'beer', 'cigar' },
  hard = { 'jack', 'unbolter', 'reactor', 'oiler' },
}
M.DENT = { easy = 0.2, fair = 0.45, hard = 0.8 }  -- the old dent in its corner: this share of a light hit (wrecks.lua's)
M.WORMS = { easy = 15, fair = 8, hard = 4 }
M.PRICES = { fuel = 1.6, tow = 25, towKm = 8 }   -- $: a litre; a tow, and each km of it
M.LEG_PAY = 25              -- $ for a leg done, twice that for the last
M.GOALS = 0.2               -- of what the fishing's goals pay else: $2 to $60 each on the road
M.TOW_WAIT_H = 8            -- h you wait for a tow you can't pay
M.DAY_S = 2880              -- s of play in a day, on a map whose hour can be moved (48 min)
M.BEGIN_H = 9               -- the hour a trip begins
M.ARRIVE_M = 45             -- m from a place: you're there
M.WET_M, M.WET_DROP_M = 260, 25   -- m: water so near a place, and not farther below it, is a walk away: a trip rather ends there
M.SHORE_M, M.SHORE_DROP_M = 50, 6    -- ... and so near, and no farther below: it's at the water, you fish from where the car stands
M.ADOPT_M = 30              -- m driven in a car that was nobody's: it's yours
M.ADOPT_WITH_M = 3          -- ... with others on the same road: at once, so that they see you drive it
M.ARRIVE_EARTH_M = 110       -- m from one on BeamNG.Earth (a town's middle, on its road)
-- (BeamNG.Earth's ground is solid only round you: at least 250 m of it each way, 90 at more than 540 km/h. Beyond it a car drops to the bottom of the world: up to 0.4.0-alpha.1 one stayed awake till 900 m)
M.CAR_NEAR_M, M.CAR_FAR_M = 180, 210   -- m on BeamNG.Earth: a car of yours is there from this near, and sleeps from this far
M.CAR_READ_M = 130          -- m: its dents and parts are written down, before it sleeps ...
M.CAR_AGAIN_M = 60          -- m: ... and once more after you were this near again
M.FELL_M = 20               -- m under the ground, and nothing under its wheels: that one fell (risen)
M.STOW_MOST = 3             -- cars of yours that sleep out there; more are taken out, and one made anew is a second's freeze, whatever your speed (met at 80 km/h)
M.JUMP_M = 120              -- m in a second: that wasn't driving (a tow)
M.LINE_S, M.LINE_GAP_S = 9, 14   -- s a line stays; s from one to the next
M.WAIT_LINE_S = 90          -- s: a line that had to wait longer than this isn't said any more
M.CLEAR_M = 2.2             -- m of free ground round another car before yours is put beside it
M.WRECK_M = 7               -- m from the middle of a wreck of the world's, there or on its way
M.END_S = 16                -- s the end of a road stands on the screen
M.PAST_M = 250              -- m driven off from the end of a road, and none begun: how to begin one is said
M.DONE_MOST = 12            -- roads driven to their end that are remembered
M.BOX_M = 90                -- m: the phone tells where a lunchbox is from this near
M.LOW_M, M.HALF_M = 1.7, 3.2   -- m: a car's own nodes lie no lower under its middle, and no farther from it, than this (the rest is what hangs off it)
M.HANGS_M = { 1.5, 3.6, 2 }  -- m to the side, along and up from a car's middle: a piece of it so near is still with it when it's moved
M.UNIT_FAR_M = 3000         -- m: with others, one a friend has met this near is yours too: the next one is due so many km later
M.UNIT_M = 120              -- m: the first of those who stopped is pointed out from this near
M.NOSE_M = 9                -- m from the first car's middle free before it: you drive off, you don't back out
M.PUMP_M = 8                -- m from a petrol pump, on foot: its shop is open to you
M.DOOR_M = 2.0              -- m from a car's middle: beside its door
M.FIRST_M = { 2.1, 3.4 }     -- m beside and behind its middle: where you stand when a road begins
M.READ_S = 45               -- s between two looks at a car's dents and levels (cars.read), the one you drive
M.ASK_S = 25                -- s between two looks for towns to drive to, on BeamNG.Earth
M.THIN_MOST = 3             -- times a road with a long first leg is put off there while the towns round you are still coming in
M.ALONG_M = 60              -- m on BeamNG.Earth: with its map's Go a car this near comes along, one farther off was left behind
M.KEEP_M = 40000            -- m on BeamNG.Earth: no farther than this from the next stop the road stays the same
M.FAR_M = 1500              -- m on BeamNG.Earth: farther than this from where you were, you're somewhere else
M.GONE_S = 6                -- s it stays dark after the map's own Go, at most, while what's near is made
M.LAND_S = 14               -- s there, in the dark, that its roads may take, if a car comes along that has to stand by one
M.OWN_M = 400               -- m on BeamNG.Earth: your own car, that waited, stands beside you when a road ends farther than this from where it began
M.PUMPS_S = 3               -- s the list of BeamNG.Earth's pumps is good for
M.SEVEN_M, M.SEVEN_TRIES = 330, 60   -- on BeamNG.Earth: m from the last stop, and s, a place for No. 7's car is looked for
M.ROADS = 24                -- points a map's roads must have for a road to be there
M.LOOK_MS = 2500            -- ms the country may be looked at at most, before the first road over it is made
M.SEAT_S = 1.5              -- s after everything is back until you sit in the car again (its physics first)
M.SEAT_MOST_S = 20          -- ... and no longer than this while the car is still being put right: made once more, it leaves whoever sits in it in nothing at all
M.LOST_S = 2                -- s without anything to be in (no car, no feet): then you're back where you were

-- What's said once a trip (id -> text; %s: the car's name): what it is and the key for it, one at a time.
M.LINES = {
  begin = 'Your car: %s. Get in: F. Start the engine: V.',
  switch = 'On the road you only have what you find. Your own cars and money are kept: phone (K), Settings, Life on the road.',
  seated = 'Where to drive: phone (K), Road.',
  road = 'New road. Where to drive: phone (K), Road.',
  radio = 'Car radio: O. Three stations.',
  rolling = 'Watch the gauges: fuel, oil, temperature.',
  dry = 'Out of fuel. Bring some in a jerry can, or call a tow: phone (K), Help.',
  dusk = 'Getting dark. Fish bite better now. Headlights drain the battery.',
  adopted = 'Your car now: %s.',
  tin = 'A lunchbox is hidden nearby. Where: phone (K), Road.',
  wreck = 'A wreck: its parts can be used on your car.',
  unit = 'A robot sits by the road ahead.',
  next = 'Next road: phone (K), Road.',
}

------------------------------------------------------------------------------------------
-- the rules (pure)

local function copy(t)
  if type(t) ~= 'table' then return t end
  local o = {}
  for k, v in pairs(t) do o[k] = copy(v) end
  return o
end

-- The choices as the others get them in `how`: hard = 'easy' | 'fair' | 'hard' and its numbers.
function M.choice(hard)
  hard = M.HOW[hard] and hard or 'fair'
  local h = copy(M.HOW[hard])
  h.hard, h.text = hard, nil
  return h
end

-- A purse and gear to begin a trip with: a profile (profile.lua's) of its own.
function M.newPurse(how)
  local p = profile.new()
  p.money, p.goalShare = how.money, M.GOALS
  p.baits = { worm = M.WORMS[how.hard] or 8 }
  return profile.normalize(p)
end

-- A saved purse, put right: what lay about stays lying (profile.normalize would put it back in the bag); the world's own finds aren't
-- in it (world.lua puts those back). nil: there is none.
function M.oldPurse(p)
  if type(p) ~= 'table' then return nil end
  local lying = {}
  for _, r in ipairs(type(p.dropped) == 'table' and p.dropped or {}) do
    if type(r) == 'table' and r.key and not r.find then lying[#lying + 1] = r end
  end
  p.dropped = {}
  profile.normalize(p)
  p.dropped, p.goalShare = lying, M.GOALS
  return p
end

-- The seeded dice: rand() -> 0..1, the same for the same seed.
function M.dice(seed)
  local s = (math.floor(tonumber(seed) or 1) % 2147483646) + 1
  local function rand()
    s = (s * 48271) % 2147483647
    return s / 2147483647
  end
  rand() rand()                                        -- (seeds near each other begin alike)
  return rand
end

-- A paint the sun has been at (cars.lua's), on a car that looks so worn (1 new .. 0): the game's ageing lightens green and blue more than red, and every old car would be mint; so
-- much is taken off first (as wrecks.lua does).
function M.faded(c, looks) return { baseColor = { c[1], math.max(0.02, c[2] - 0.11 * (1 - looks)), math.max(0.02, c[3] - 0.12 * (1 - looks)), 1 }, metallic = 0.02, roughness = 0.8, clearcoat = 0.06, clearcoatRoughness = 0.9 } end

-- The car a trip begins with: its record (without its place). only: that one of CARS' kind.
function M.firstCar(how, rand, only, earth)
  local c = M.CARS[1 + math.floor(rand() * #M.CARS)]
  c = only or c
  local kind = earth and (M.KINDER[how.hard] or M.KINDER.fair) or nil
  local worn = kind and kind.worn or how.hard == 'easy' and 0.25 or how.hard == 'hard' and 0.6 or 0.4
  local id = 'mine' .. math.floor(rand() * 1e6)
  -- (its engine is as old as the car, and that's all it has: 150,000 km easy, 220,000 fair, 310,000 hard, some more or less)
  local km = math.floor(require('beamngFishing/trip/fluidrules').kmFor(1 - worn) / 1000 + rand() * 30 - 15) * 1000 + math.floor(rand() * 1000)
  return { id = id, model = c.model, config = c.config, name = c.name, owner = 'you', km = km,
    paint = M.faded(M.PAINTS[1 + math.floor(rand() * #M.PAINTS)], 0.75 - worn), looks = 0.75 - worn,
    units = { radiator = { cond = 0.9 - worn }, engine = { cond = 1 - worn }, exhaust = { cond = 0.8 - worn } },
    fluids = { fuel = kind and kind.fuel or how.fuel, oil = 0.75 - worn * 0.5, coolant = 0.8 - worn, water = 0.2, battery = 0.8 - worn * 0.5 },
    engine = { gasket = false, rings = false, bearings = false, km = km } }
end

-- Things for its boot (stow.lua's), of what there is in this version (known(id)).
function M.bootOf(how, known)
  local out = {}                                       -- (the bucket is on your back, as ever)
  for _, id in ipairs(M.BOOT[how.hard] or M.BOOT.fair) do
    if known(id) then
      local rec = { kind = 'camp', id = id }
      if id == 'oiler' then rec.l = 0.1 end
      if id == 'jerrycan' then
        rec.of, rec.l = 'coolant', how.hard == 'easy' and 5 or 2.5
        rec.kg = 1.6 + 0.9 * rec.l
      end
      out[#out + 1] = { kind = 'gear', rec = rec }
    end
  end
  return out
end

-- Where something lies from how you stand: 'ahead', 'to the right', 'behind you', 'to the left' (f: where you look).
function M.toward(dx, dy, f)
  local a = math.deg(math.atan2(dx * f.y - dy * f.x, dx * f.x + dy * f.y))        -- (clockwise)
  return math.abs(a) <= 40 and 'ahead' or math.abs(a) >= 140 and 'behind you' or a > 0 and 'to the right' or 'to the left'
end

-- A car's name without its maker: 'Ibishu Miramar' -> 'Miramar', with a word before it; No. 7's keeps its own.
function M.short(name, before)
  name = tostring(name)
  if name:find('^No%. ') then return name end
  return (before or '') .. (name:gsub('^%S+ ', ''))
end

-- A road at its end, in numbers: from (its first place), to, stops, km, days, fish. log: the whole log; began: what it said as this road began (nil: a road from before that was written down).
function M.summary(road, log, began, fish)
  local b = began or { km = 0, day = 1, fish = 0 }
  return { from = road.start and road.start.name or nil, to = road.stops[#road.stops].name, stops = #road.stops, km = math.floor(math.max(0, log.km - (b.km or 0)) * 10 + 0.5) / 10,
    days = math.max(1, log.days - (b.day or 1) + 1), fish = math.max(0, (fish or 0) - (b.fish or 0)) }
end
-- ... and as a line: '11.6 km · 2 days · 3 fish'
function M.numbers(e)
  return string.format('%s km · %d %s · %d fish', tostring(e.km), e.days, e.days == 1 and 'day' or 'days', e.fish)
end

function M.newLog() return { km = 0, days = 1, cars = 1, legs = {} } end

-- The clock went from hour a to hour b: a new day? (it turns at midnight)
function M.newDay(a, b) return a ~= nil and b ~= nil and b < a - 12 end

-- m as they're said.
function M.kmText(m) return m < 950 and string.format('%d m', math.max(10, math.floor(m / 10 + 0.5) * 10)) or string.format('%.1f km', m / 1000) end

-- What a tow of so many metres costs, by the trip's prices, what you pay of it with so much in your purse, and h you wait: { price, pay, wait }.
-- most: $ at most (on the planet it may be a long way).
function M.towBill(m, how, money, most)
  local price = math.floor((M.PRICES.tow + M.PRICES.towKm * m / 1000) * (how.prices or 1) + 0.5)
  price = math.min(price, most or price)
  if money >= price then return { price = price, pay = price, wait = 0 } end
  return { price = price, pay = money, wait = M.TOW_WAIT_H }
end

-- The lines: queue = { { id, text, at (the clock when it was asked for) } ... }. The next to say now, or nil (the last one was said at `said`).
function M.nextLine(queue, now, said)
  while queue[1] and now - queue[1].at > M.WAIT_LINE_S do table.remove(queue, 1) end
  if not queue[1] or now - said < M.LINE_GAP_S then return nil end
  return table.remove(queue, 1)
end

------------------------------------------------------------------------------------------
-- the game

local cx
local state, how = nil, nil       -- this trip's (nil: none)
local by = {}                     -- vehicle id -> its record: every trip car in the world (carOn, carOff)
local again = false               -- another road begins right after this one: `before` stays as it is
local lines, lineAt = {}, -1e9
local before = nil                -- the world before the trip: { asleep = { vehicle ids }, you = { walking, veh, pos, dir }, tod }
local odo = nil                   -- the car you sit in: { vid, pos, m (since you got in) }
local seatIn = nil                -- { id (whose car), t (s to go) }: you sit in it again
local lostT = 0                   -- s you've been in nothing
local hourWas = nil
local towedAt = -1e9              -- the clock when you were set down by a tow
local camIn = nil                 -- s till the camera is put right behind the car you've been put in
local towing = nil                -- a tow on its way over the planet: towPlan's
local travelled = false             -- gone somewhere else on the planet, the ground not there yet
local asking, askAt = false, 0     -- a road is being asked for there; the clock when it may be again
local thin = 0                     -- how often it was put off: not all the towns were known yet
local seventh = 0                 -- how often a place for No. 7's car was looked for
local pumpList, placeList, moreList, pumpTill = nil, nil, nil, nil   -- (pumpTill: s till the pumps are listed again; moreList: placeList and those made up, once the country is known)
local keep, gone = false, false   -- how it is ending
local readAt = 0                  -- the clock when the car you drive is looked at next (its dents, its levels)
local dentIn = nil                -- your first car's old dent, put in it when its Lua is there: { vid, t, hits, seed }
local olderAt, olderPlayed = nil, nil   -- when the older save was last looked at, and how far on it was
local errs = 0

local function walk() return rawget(_G, 'gameplay_walk') end
local function gap(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end   -- (m over the ground)
local function obj(id) return id and be and be.getObjectByID and be:getObjectByID(id) or nil end
local function you() return rawget(_G, 'getPlayerVehicle') and getPlayerVehicle(0) or nil end
local function level() return rawget(_G, 'getCurrentLevelIdentifier') and getCurrentLevelIdentifier() or nil end
local function try(what, fn, ...)
  local ok, a, b = pcall(fn, ...)
  if ok then return a, b end
  errs = errs + 1
  if errs < 9 and log then log('W', 'beamngFishing', 'trip, ' .. what .. ': ' .. tostring(a)) end
  return nil
end

-- (the game's own words for a place: 'levels.utah.spawnpoints.campsite')
local function named(key)
  local t = rawget(_G, '_tr') and key and _tr(key)
  if type(t) == 'string' and t ~= key and t ~= '' then return t end
  return (((tostring(key):match('([^%.]+)$') or tostring(key)):gsub('_', ' '):gsub('(%l)(%u)', '%1 %2'):gsub('^%l', string.upper)))
end

------------------------------------------------------------------------------------------
-- a word to the player

-- Said once a trip, one line at a time, a pause between. secs: how long it stays.
function M.once(id, text, secs)
  if not state or not text then return false end
  state.said = state.said or {}
  if state.said[id] then return false end
  state.said[id] = true
  lines[#lines + 1] = { id = id, text = text, secs = secs, at = cx.clock() }
  return true
end

-- (at once, whatever is waiting: the answer to something you did)
local function tell(text, secs)
  cx.message(text, secs or M.LINE_S)
  if state then lineAt = cx.clock() end
end

local function line(id, name) return M.once(id, name and M.LINES[id]:format(name) or M.LINES[id]) end

------------------------------------------------------------------------------------------
-- the money

-- Pay for something: true, or false: not enough in the purse (nothing taken).
function M.pay(sum, what)
  local p = cx.P()
  sum = math.max(0, math.floor((tonumber(sum) or 0) + 0.5))
  if p.money < sum then return false end
  p.money = p.money - sum
  cx.touch()
  if sum > 0 and what then cx.banner(what .. ' · -$' .. sum, 'sell') end
  return true
end

-- What things cost on this trip: 'fuel' a litre.
function M.price(what) return (M.PRICES[what] or 1) * (how and how.prices or 1) end

-- Trading (trade.lua, by hand till.lua): what the prices are times here (nil: no road is on), and a thing sold.
function M.prices() return state and state.mine and (how and how.prices or 1) or nil end
function M.sold(rec, v, where) till.sold(rec, v, where) end

------------------------------------------------------------------------------------------
-- the places of this map

-- The petrol pumps: { { x, y, z, name = the station's } ... }.
function M.pumps()
  if pumpList and not (pumpTill and os.clockhp() > pumpTill) then return pumpList end
  local out = {}
  pumpTill = atlas.here() and os.clockhp() + M.PUMPS_S or nil       -- (there they come and go with the country)
  if pumpTill then
    out = try('the pumps', atlas.pumps) or out
  else try('the pumps', function()
    local f = freeroam_facilities and freeroam_facilities.getFacilities(level())
    for _, s in ipairs(f and f.gasStations or {}) do
      for _, pair in ipairs(s.pumps or {}) do
        local o = scenetree.findObject(pair[1])
        if o then
          local q = o:getPosition()
          out[#out + 1] = { x = q.x, y = q.y, z = q.z, name = named(s.name) }
        end
      end
    end
  end) end
  pumpList = out
  return out
end

-- Where a robot can plug itself in: the pumps' posts, and on BeamNG.Earth the real ones for electric cars.
function M.posts()
  if not atlas.here() then return M.pumps() end
  local out = {}
  for _, l in ipairs({ M.pumps(), try('the posts', atlas.pumps, true) or {} }) do for _, p in ipairs(l) do out[#out + 1] = p end end
  return out
end

-- The pump nearest to a point: its station's name, m to it, and dx, dy; nil: there is none.
function M.pumpNear(pos)
  local best, bestD
  for _, p in ipairs(state and state.mine and pos and M.pumps() or {}) do
    local d = math.sqrt((p.x - pos.x) ^ 2 + (p.y - pos.y) ^ 2 + (p.z - pos.z) ^ 2)
    if not bestD or d < bestD then best, bestD = p, d end
  end
  if best then return best.name, bestD, best.x - pos.x, best.y - pos.y end
end
-- ... the one you're at, on foot: its name, or nil.
function M.atPump()
  local pl = cx.player()
  if not (pl and pl.walking) then return nil end
  local name, d = M.pumpNear(pl.pos)
  return d and d <= M.PUMP_M and name or nil
end

-- The places with a name: { { name, pos, kind = 'spawn' | 'station', q = the way a car stands there (cars.spawn's), or nil } ... }.
function M.places()
  if moreList then return moreList end
  if placeList then
    if not spots.done() then return placeList end
    -- (and what the world knows of it by now: yards, barns, car parks, shores, crossroads)
    moreList = placeList
    try('more places', function()
      local nodes = map.getMap().nodes
      local all = { unpack(placeList) }
      for _, p in ipairs(route.more(nodes, route.graph(nodes), placeList, spots.near(vec3(0, 0, 0), 1e6))) do
        local q = p.dir and quatFromDir(p.dir, vec3(0, 0, 1))
        p.q = q and { q.x, q.y, q.z, q.w } or nil
        if not p.wet then p.wet, p.shore = M.wetNear(p.pos) end
        all[#all + 1] = p
      end
      cx.water.forget()
      moreList = all
    end)
    return moreList
  end
  local out = {}
  try('the places', function()
    local info = core_levels.getLevelByName(level())
    for _, s in ipairs(info and info.spawnPoints or {}) do
      local o = s.objectname and scenetree.findObject(s.objectname)
      if o then
        local r = quat(o:getRotation()) * quat(0, 0, 1, 0)
        out[#out + 1] = { name = named(s.translationId or s.objectname), pos = vec3(o:getPosition()), kind = 'spawn', q = { r.x, r.y, r.z, r.w } }
      end
    end
  end)
  local seen = {}
  for _, p in ipairs(M.pumps()) do
    if not seen[p.name] then
      seen[p.name] = true
      out[#out + 1] = { name = p.name, pos = vec3(p.x, p.y, p.z), kind = 'station' }
    end
  end
  try('the water', function()
    for _, p in ipairs(out) do p.wet, p.shore = M.wetNear(p.pos) end
    cx.water.forget()
  end)
  placeList = out
  return spots.done() and M.places() or out             -- (the country is known already: the first road knew only what the map names, and no shore)
end

-- Is there water to fish in within WET_M of a place? And is the place right at it (SHORE_M)?
function M.wetNear(pos)
  local w = cx.water
  if not (w and w.scan) then return false end
  w.scan(0, true, pos)
  for ring = 1, 6 do
    for k = 0, 11 do
      local a, r = k * math.pi / 6 + ring * 0.26, ring * M.WET_M / 6
      local x, y = pos.x + math.cos(a) * r, pos.y + math.sin(a) * r
      local s = w.surfaceAt({ x = x, y = y })
      local ground = s and be:getSurfaceHeightBelow(vec3(x, y, s.z + 2))
      if s and ground and ground < s.z - 0.4 and math.abs(s.z - pos.z) < M.WET_DROP_M then return true, r <= M.SHORE_M and math.abs(s.z - pos.z) < M.SHORE_DROP_M or nil end
    end
  end
  return false
end

-- A road over them for so many legs (from: it starts at the place nearest to there), or nil: no roads, no places.
local function planRoad(seed, legs, from)
  local nodes = rawget(_G, 'map') and map.getMap and map.getMap().nodes
  if not (nodes and next(nodes)) then return nil end
  local g = route.graph(nodes)
  local been = {}
  for _, e in ipairs(state and state.done or {}) do been[e.to] = true end
  return route.plan(route.places(nodes, g, M.places()), legs, M.dice(seed), g, from, been)
end

-- (a stop as it's saved: plain numbers)
local function plain(p)
  local at = p.pos or p
  return { name = p.name, x = at.x, y = at.y, z = at.z, lat = p.lat, lon = p.lon, h = p.h, q = p.q, kind = p.kind, wet = p.wet or nil, m = p.m, sure = p.sure or nil }
end

-- A place a car of yours is about to be put on (at: vec3, q: its way): that one if nothing stands there, awake or not (a wreck of the world's waits asleep), else the nearest free ground
-- beside it. but: the vehicle that's to go there.
local function clearOf(at, q, but)
  local ahead = quat(q[1], q[2], q[3], q[4]) * vec3(0, 1, 0)
  local right = ahead:cross(vec3(0, 0, 1)):normalized()
  local w = cx.area('world')
  local function free(p)
    if w and w.free and not w.free(p, M.WRECK_M) then return false end      -- (one that stands there, or is about to)
    for i = 0, be:getObjectCount() - 1 do
      local o = be:getObject(i)
      local model = o and o:getJBeamFilename()
      if o and o ~= but and model ~= 'unicycle' and model ~= 'bfish_item' and o.getSpawnWorldOOBB then
        local bb = o:getSpawnWorldOOBB()
        local h = bb:getHalfExtents()
        if (vec3(bb:getCenter()) - p):length() < math.max(h.x, h.y) + M.CLEAR_M then return false end
      end
    end
    return true
  end
  if free(at) then return at end
  for ring = 1, 5 do
    for _, s in ipairs({ { 1, 0 }, { -1, 0 }, { 0, -1.5 }, { 0, 1.5 }, { 1, -1.5 }, { -1, -1.5 } }) do
      local p = at + right * (s[1] * ring * 3.4) + ahead * (s[2] * ring * 3.4)
      local z = be:getSurfaceHeightBelow(vec3(p.x, p.y, at.z + 1.5))
      if z and math.abs(z - at.z) < 0.35 and free(p) then return vec3(p.x, p.y, z + 0.1) end
    end
  end
  return at
end

-- Where a car can stand near a point (within m, not nearer than least): { pos, q (cars.spawn's), name }, the places the world has looked at first, else the edge of the nearest road.
local function standing(pos, m, least)
  for _, p in ipairs(spots.near(pos, m, { roadside = true, lot = true, station = true, ['end'] = true })) do
    if p.car and (p.x - pos.x) ^ 2 + (p.y - pos.y) ^ 2 >= (least or 0) ^ 2 then
      local q = quatFromDir(vec3(p.dx, p.dy, 0), vec3(0, 0, 1))
      return { pos = vec3(p.x, p.y, p.z), q = { q.x, q.y, q.z, q.w }, name = 'The roadside' }
    end
  end
  if not planet.roads() then return nil end              -- (the game's map still has another place's)
  local a, b = map.findClosestRoad(pos, m)
  local nodes = map.getMap().nodes
  local A, B = a and nodes[a], b and nodes[b]
  if not (A and B) then return nil end
  local pa, pb = vec3(A.pos), vec3(B.pos)
  local ab = pb - pa
  local t = math.max(0, math.min(1, (pos - pa):dot(ab) / math.max(1e-6, ab:dot(ab))))
  local way = vec3(ab.x, ab.y, 0):normalized()
  -- (the verge beside it, felt for now: either side, the way the traffic goes there; else the road's own edge)
  local half, mid = math.max(A.radius or 4, B.radius or 4), pa + ab * t
  if gap(mid, pos) > m then return nil end               -- (the nearest road is a long way off: not here)
  for _, off in ipairs({ half + 1.9, half + 3.2, half + 0.6 }) do
    for _, d in ipairs({ way, way * -1 }) do
      for _, along in ipairs({ 0, 10, -10, 20, -20 }) do
        local p = mid + d * along + d:cross(vec3(0, 0, 1)) * off
        local z = spots.carFits and spots.carFits(p.x, p.y, mid.z + 2.5, d.x, d.y)
        if z and math.abs(z - mid.z) < 1.5 then
          local q = quatFromDir(d, vec3(0, 0, 1))
          return { pos = vec3(p.x, p.y, z), q = { q.x, q.y, q.z, q.w }, name = 'The roadside' }
        end
      end
    end
  end
  local edge = pa + ab * t + way:cross(vec3(0, 0, 1)) * math.max(0, ((A.radius or 4) + (B.radius or 4)) / 2 - 1.1)
  local q = quatFromDir(way, vec3(0, 0, 1))
  return { pos = edge, q = { q.x, q.y, q.z, q.w }, name = 'The roadside' }
end

-- (what the log says as a road begins: at its end its own km, days and fish are told)
local function begins() state.began = { km = state.log.km, day = state.log.days, fish = cx.P().totals.fish } end
local function setRoad(road)
  if not road then state.road, state.leg = nil, nil return end
  state.road, state.leg = { start = plain(road.start), stops = {}, m = road.m }, 1
  begins()
  for i, s in ipairs(road.stops) do state.road.stops[i] = plain(s) end
end

-- ... as it's written down for the others.
function M.roadNote()
  local r = { n = state.roads or 1, start = state.road.start, m = state.road.m, stops = {} }
  for i, s in ipairs(state.road.stops) do
    local o = {}
    for k, v in pairs(s) do if k ~= 'tin' and k ~= 'settled' then o[k] = v end end
    r.stops[i] = o
  end
  return r
end

local function goal() return state.road and state.road.stops[state.leg or 0] end

------------------------------------------------------------------------------------------
-- cars and you in the world

-- Your cars, all of them ({ [rec.id] = rec }); the record of a vehicle in the world (yours or a wreck).
function M.mine() return state and state.mine or {} end
function M.rec(vid) return by[vid] end

-- The car of yours nearest to a point: its record, its vehicle, m.
local function nearest(pos)
  local best, bo, bd
  for _, r in pairs(state.mine) do
    local o = r.owner ~= 'lent' and obj(r.vid)             -- (a lent one isn't yours: world's stranded.lua)
    local d = o and (vec3(o:getPosition()) - pos):length()
    if d and (not bd or d < bd) then best, bo, bd = r, o, d end
  end
  return best, bo, bd
end

local function onFoot()
  local w = walk()
  return w ~= nil and w.isWalking ~= nil and w.isWalking() == true
end

-- You, on foot, there, looking that way.
local function stand(pos, dir)
  local w = walk()
  if not w then return end
  dir = vec3(dir.x, dir.y, 0):normalized()
  local up = vec3(0, 0, 1)
  doors.move(function()
    if onFoot() then spawn.safeTeleport(you(), pos, nil, nil, nil, false)
    else w.setWalkingMode(true, pos, quatFromDir(dir, up), true) end
    if w.setRot then w.setRot(dir, up) end
  end)
end

-- ... at the driver's door of a car that stands at a place (at) its way (q, as cars.spawn has it), looking at it; first: some steps behind it, and the road before you both.
local function beside(at, q, first)
  local ahead = quat(q[1], q[2], q[3], q[4]) * vec3(0, 1, 0)
  local left = vec3(0, 0, 1):cross(ahead):normalized()
  if first then return stand(at + left * M.FIRST_M[1] - ahead * M.FIRST_M[2] + vec3(0, 0, 0.5), ahead - left * 0.42) end
  stand(at + left * M.DOOR_M + ahead * 0.2 + vec3(0, 0, 0.5), left * -1 + ahead * 0.15)
end

local function sitIn(o)
  local w = walk()
  if w and w.getInVehicle then try('into the car', w.getInVehicle, o) else be:enterVehicle(0, o) end
end

-- One that fell through BeamNG.Earth while you were away (saves up to 0.4.0-alpha.1): on its ground again, as it was turned, without the dents it got down there. ground, floor: m, over it and under its wheels (nil: none). Pure.
function M.risen(rec, ground, floor)
  local a = rec.at
  if not (a and a.z and ground) or ground - a.z < M.FELL_M or a.z > 3 and floor and math.abs(floor - a.z) < 3 then return false end      -- (in a tunnel: a road under it)
  local l = math.sqrt((a.qz or 0) ^ 2 + (a.qw or 0) ^ 2)
  a.z, a.shaped, a.h = ground + 0.4, nil, nil
  a.qx, a.qy, a.qz, a.qw = 0, 0, l > 0.1 and a.qz / l or 0, l > 0.1 and a.qw / l or 1
  rec.shape = nil
  return true
end

-- One of the trip's cars into the world.
local function put(rec)
  rec.vid = nil
  if atlas.here() and rec.at then
    local g = rawget(_G, 'beamngEarth_api').groundHeight(rec.at.x, rec.at.y)
    if M.risen(rec, tonumber(g), spots.ground(rec.at.x, rec.at.y, rec.at.z + 2.5)) and log then log('W', 'beamngFishing', tostring(rec.name) .. ' had fallen through the ground: set back on it') end
  end
  local id = try('the ' .. tostring(rec.name), cx.cars.spawn, rec)
  if id then by[id] = rec end
  return id
end

-- What there is in the world before the trip: your cars, and where you are. They are put to sleep (sleepThem) once you're out of them.
local function lookBefore()
  local b = { asleep = {} }
  local v = you()
  if v then
    b.you = { walking = onFoot(), veh = v:getId(), pos = vec3(v:getPosition()), dir = vec3(v:getDirectionVector()) }
    if atlas.here() then b.you.lat, b.you.lon, b.you.h = atlas.toGeo(b.you.pos.x, b.you.pos.y, b.you.pos.z) end
  end
  for i = 0, be:getObjectCount() - 1 do
    local o = be:getObject(i)
    if o and trunk.usable(o) and o.setActive and not trunk.friends(o:getId()) then b.asleep[#b.asleep + 1] = o:getId() end
  end
  return b
end
local function sleepThem()
  for _, id in ipairs(before.asleep) do
    local o = obj(id)
    if o then try('put to sleep', function() o:setActive(0) end) end
  end
end

-- ... and as it was: they wake, and you are where you were (stay: you sit in something of the game's, a challenge's car: left alone).
local function bringBack(b, stay)
  for _, id in ipairs(b.asleep) do
    local o = obj(id)
    if o then try('woken', function() o:setActive(1) end) end
  end
  if b.tod then try('the clock', function() core_environment.setTimeOfDay(b.tod) end) end
  local y = b.you
  if not y or stay then return end
  local o = not y.walking and obj(y.veh)
  local v = atlas.here() and y.lat and you()
  if v then
    -- (the planet: its origin has moved since, you may be on another continent)
    local at, p = vec3(atlas.toGame(y.lat, y.lon, y.h)), vec3(v:getPosition())
    if (at - p):length() < M.OWN_M then y.pos = at
    elseif not o then return
    else
      local to = standing(p, 350)
      local q = to and quat(to.q[1], to.q[2], to.q[3], to.q[4]) or quatFromDir(vec3(v:getDirectionVector()), vec3(0, 0, 1))
      o:setMeshAlpha(1, '')
      doors.move(spawn.safeTeleport, o, to and to.pos or p + vec3(3, 0, 0.5), q, nil, nil, nil, nil, false)
    end
  end
  if o then sitIn(o) else stand(y.pos, y.dir) end
end

-- The hour runs on a trip, on a map where it's the player's to move.
local function clockOn(hour)
  if level() == 'beamng_earth' then return end
  try('the clock', function()
    local t = core_environment.getTimeOfDay()
    if not t then return end
    before.tod = before.tod or { time = t.time, play = t.play, dayLength = t.dayLength }
    core_environment.setTimeOfDay({ time = ((hour or M.BEGIN_H) / 24 - 0.5) % 1, play = true, dayLength = M.DAY_S })
  end)
end

------------------------------------------------------------------------------------------
-- what lies about

-- Everything of yours that lies in the world, with its place (the world's own finds are world.lua's: data.find).
local function writeLying()
  local out = {}
  for id, it in pairs(cx.items.all()) do
    local data = type(it.data) == 'table' and it.data or {}
    -- (a part set in a car goes with that: setin.lua; what's packed in one is in its list: outing.lua)
    local f = data.find == nil and data.set == nil and not it.hanging and not it.inCar and cx.items.frame(id)
    if f and f.centre then
      local y = f.y and f.y:length() > 1e-3 and f.y:normalized() or vec3(0, 1, 0)
      out[#out + 1] = { kind = it.kind, x = f.centre.x, y = f.centre.y, z = f.centre.z, dx = y.x, dy = y.y, key = data.key, data = it.kind == 'fish' and data or nil }
    end
  end
  return out
end

-- ... and back there. Gear that lay about without a place is in your bag again.
local function putLying()
  local p, byKey, placed = cx.P(), {}, {}
  for _, r in ipairs(p.dropped) do byKey[r.key] = r end
  for _, e in ipairs(state.lying or {}) do
    local data = e.key and byKey[e.key] or e.data
    if not data and not e.key and profile.boxMass and p.boxes[e.kind] then data = { mass = profile.boxMass(p, e.kind) } end
    if data then
      local id = try('a ' .. tostring(e.kind), cx.items.spawn, e.kind, data, vec3(e.x, e.y, e.z + 0.03), vec3(e.dx or 0, e.dy or 1, 0), true)
      if id and e.key then placed[e.key] = true end
    end
  end
  local there, bag = {}, {}
  for _, r in ipairs(p.dropped) do table.insert((placed[r.key] or r.set) and there or bag, r) end
  p.dropped = bag
  profile.returnDropped(p)
  p.dropped = there
  profile.syncHotbar(p)
end

------------------------------------------------------------------------------------------
-- a trip begins, goes on, ends

-- Has this map roads enough to go somewhere?
local function roads()
  local nodes = rawget(_G, 'map') and map.getMap and map.getMap().nodes or {}
  local n = 0
  for _ in pairs(nodes) do n = n + 1 if n >= M.ROADS then return true end end
  return false
end

-- One of the game's challenges is on.
local function challenge()
  local m = rawget(_G, 'gameplay_missions_missionManager')
  return m ~= nil and m.getForegroundMissionId ~= nil and m.getForegroundMissionId() ~= nil
end

-- Can one begin here? true, or false and why.
function M.can()
  if cx.active() then return false, 'Already on the road' end
  if cx.dark() then return false, 'Please wait' end
  if cx.connected and cx.connected() and not cx.together() then return false, 'Single player only: not on a server' end
  local l = level()
  if not l then return false, 'Load a map first' end
  local gs = rawget(_G, 'core_gamestate')
  local s = type(gs) == 'table' and gs.state and gs.state.state
  if s and s ~= 'freeroam' and s ~= 'multiplayer' or challenge() then return false, 'Only in free roam' end
  if atlas.here() then return atlas.can() end
  if #M.places() < 2 and not roads() then return false, 'This map has no road network' end
  return true
end

-- (before the areas start: the trip's purse in place of yours, the doors shut)
local function beginning(t)
  state, how = t.areas.career, t.how
  local as = state.mine and cx.roadHard and cx.roadHard()       -- (changed in the settings while it waited)
  if M.HOW[as] and as ~= how.hard then for k, v in pairs(M.choice(as)) do how[k] = v end end
  by, lines, lineAt, odo, seatIn, hourWas, errs, readAt, dentIn = {}, {}, -1e9, nil, nil, nil, 0, 20, nil
  pumpList, placeList, moreList, keep, gone, olderAt, seventh = nil, nil, nil, false, false, nil, 0
  travelled, asking, askAt, thin, M.stay, towing, towedAt = false, false, 0, 0, nil, nil, -1e9
  before, again = before or lookBefore(), false
  tins.on(true)
  till.on(true)
  stopped_.on(true)
  tyres.on(true)
  wayout.on()
  shop.on(true)
  carshop.on(true)
  book.on(true)
  wanted.forget()
  radio.forget()
  state.purse = M.oldPurse(state.purse) or M.newPurse(how)
  cx.changePurse(state.purse)
  trunk.keys = function(id) return by[id] and by[id].id or nil end
  doors.close({ say = function(text) tell(text, 6) end, ours = function(id)
    if by[id] then return 'car' end
    local v = obj(id)
    return v and v:getJBeamFilename() == 'unicycle' and 'you' or nil
  end, refuel = function(id) local f = cx.area('fluids') return f and f.refuel and f.refuel(id) end })
end

-- The first car with a way out of where it stands: M.NOSE_M free before it, else it's turned about, else put on another place near by. at, q.
local function freeAhead(at, q)
  local function free(p, r)
    local f = r * vec3(0, 1, 0)
    f = vec3(f.x, f.y, 0):normalized()
    local s = f:cross(vec3(0, 0, 1))
    for _, side in ipairs({ -0.8, 0, 0.8 }) do
      for _, h in ipairs({ 0.45, 1.0 }) do
        if castRayStatic(p + s * side + vec3(0, 0, h), f, M.NOSE_M) < M.NOSE_M - 0.05 then return false end
      end
    end
    return true
  end
  local r = quat(q[1], q[2], q[3], q[4])
  local back = quatFromDir(r * vec3(0, -1, 0), vec3(0, 0, 1))
  if free(at, r) then return at, q end
  if free(at, back) then return at, { back.x, back.y, back.z, back.w } end
  for _, p in ipairs(spots.near(at, 260, { roadside = true, lot = true, station = true })) do
    local w = p.car and quatFromDir(vec3(p.dx, p.dy, 0), vec3(0, 0, 1))
    local pos = w and vec3(p.x, p.y, p.z)
    if w and free(pos, w) and clearOf(pos, { w.x, w.y, w.z, w.w }) == pos then return pos, { w.x, w.y, w.z, w.w } end
  end
  return at, q
end

-- Its parts catalogue lies in your first car (a road begun before there were any gets it too).
local function giveBook(rec)
  if state.booked or not rec then return end
  state.booked = {}
  local p = cx.P()
  p.cars = type(p.cars) == 'table' and p.cars or {}
  local c = p.cars[rec.id] or { name = rec.name, things = {} }
  p.cars[rec.id], c.things = c, c.things or {}
  c.things[#c.things + 1] = { kind = 'gear', rec = { kind = 'camp', id = book.KIND, model = rec.model } }
end

local clearSpot                -- (below: with others)
-- The friend you chose to begin by, where they are now: a vec3, or nil.
local function byFriend()
  local choice = cx.choice and cx.choice()
  local f = choice and choice.by and cx.whereabouts.one(choice.by)
  return f and f.pos or nil, choice
end
local function newTrip(t)
  local with = cx.commons.on()
  local rand = M.dice(t.seed + (with and 977 * (tonumber(cx.commons.me()) or 1) or 0))       -- (with others: a car of your own)
  if not atlas.here() and not spots.done() then try('the country', spots.work, M.LOOK_MS) end       -- (it's dark: time to look round)
  local rec = M.firstCar(how, rand, M.only, atlas.here())
  local v = you()
  local earth = atlas.here()
  local road = with and state.road or not earth and planRoad(t.seed, how.legs or 4) or nil
  local from = earth and (try('a street to begin at', planet.start, vec3(v:getPosition())) or standing(vec3(v:getPosition()), 400)) or road and road.start or M.places()[1]
  local at = from and (from.pos or from.x and vec3(from.x, from.y, from.z)) or vec3(v:getPosition())
  local q = from and from.q or { 0, 0, 0, 1 }
  if with then at, q = clearSpot(at, q, (byFriend())) end
  at = clearOf(at, q)
  if not with or cx.commons.me() == 1 then at, q = freeAhead(at, q) end
  rec.at = { x = at.x, y = at.y, z = at.z, qx = q[1], qy = q[2], qz = q[3], qw = q[4], level = t.level }
  state.mine, state.last, state.log, state.said, state.lying, state.tins, state.notes = { [rec.id] = rec }, rec.id, M.newLog(), {}, {}, {}, {}
  if not (with and state.road) then
    setRoad(road)
    if with and state.road then cx.commons.put('road', M.roadNote()) end
  end
  state.leg = state.leg or 1
  beside(at, q, true)
  sleepThem()
  local vid = put(rec)
  if not vid then return end
  local hits = require('beamngFishing/trip/wrecks').hit(rand() < 0.5 and 'FR' or 'FL', 0, rand)
  for _, e in ipairs(hits) do for _, k in ipairs({ 'dx', 'dy', 'dz' }) do e[k] = e[k] * (earth and (M.KINDER[how.hard] or M.KINDER.fair).dent or M.DENT[how.hard] or 0.4) end end
  dentIn = { vid = vid, t = 1.2, hits = hits, seed = math.floor(rand() * 1e6) }
  cx.P().cars[rec.id] = { name = rec.name, things = M.bootOf(how, function(x) return camp.gear(x) ~= nil end) }
  giveBook(rec)
  clockOn(with and cx.commons.hour() or M.BEGIN_H)
  if with then
    cx.commons.startClock()
    local lat, lon, h = nil, nil, nil
    if earth then lat, lon, h = atlas.toGeo(at.x, at.y, at.z) end
    cx.commons.put('spot:' .. tostring(cx.commons.me()), { x = at.x, y = at.y, z = at.z, lat = lat, lon = lon, h = h })
    if not cx.commons.note('start') then
      cx.commons.put('start', { x = at.x, y = at.y, z = at.z, lat = lat, lon = lon, h = h, n = earth and try('the place', atlas.place) or road and road.start and road.start.name or nil })
    end
  end
  cx.ensureHud()
  line('begin', M.short(rec.name))
  line('switch')
end

-- The car to go on by when your own place was written down without its latitude (the roads on BeamNG.Earth saved up to 0.3.0-alpha.1, when the level went): the one you sat in, or the last one, if
-- it's known where that is; else nil. Pure.
function M.backTo(s, me)
  for _, id in ipairs({ me and me.car or '', s.last or '' }) do
    local rec = s.mine[id]
    if rec and rec.at and rec.at.lat then return rec end
  end
end

local gather, comeAlong, arrive, withYou   -- (below: gone somewhere else on the planet; towed there)
local function goOn()
  local me, by_ = state.me, nil
  local friend, choice = byFriend()
  if friend or choice and choice.moved then              -- (you chose another place than where you left: your car comes along)
    if atlas.here() then atlas.unpack(state, atlas.toGame) end
    sleepThem()
    gather()
    if friend and not atlas.here() then stand(vec3(friend) + vec3(2, 0, 0.5), vec3(0, 1, 0))
    elseif not onFoot() then local v = you() stand(vec3(v:getPosition()) + vec3(0, 0, 0.3), vec3(v:getDirectionVector())) end
    local last = state.mine[state.last or '']
    comeAlong(state.me and withYou(state.me) or last and last.owner ~= 'lent' and last or nil)
    clockOn(cx.commons.hour() or state.hour)
    cx.commons.startClock()
    return
  end
  if atlas.here() then
    atlas.unpack(state, atlas.toGame)
    local v = you()
    if me and not me.lat then
      by_ = M.backTo(state, me)
      me = by_ and { x = by_.at.x, y = by_.at.y, z = by_.at.z, car = me.car } or nil
    end
    if me and v and gap(me, v:getPosition()) > M.FAR_M then       -- (the planet was entered somewhere else)
      sleepThem()
      gather()
      if not onFoot() then stand(vec3(v:getPosition()) + vec3(0, 0, 0.3), vec3(v:getDirectionVector())) end
      -- (you didn't walk here: the car you drove last is with you, wherever you had left it)
      local last = state.mine[state.last or '']
      comeAlong(withYou(me) or last and last.owner ~= 'lent' and last or nil)
      return
    end
  end
  -- (you sat in one of them: at its door till it stands and you're back in it. In the middle of its place your body broke a LeGran's windshield from inside, each time, as it was made)
  local sat = by_ or me and me.car and state.mine[me.car]
  if sat and sat.at and sat.at.qx then beside(vec3(sat.at.x, sat.at.y, sat.at.z), { sat.at.qx, sat.at.qy, sat.at.qz, sat.at.qw })
  elseif me then stand(vec3(me.x, me.y, me.z + 0.3), vec3(me.dx or 0, me.dy or 1, 0)) end
  sleepThem()
  for _, rec in pairs(state.mine) do
    if not (atlas.here() and me and rec.at) or gap(rec.at, me) <= M.CAR_NEAR_M then put(rec) end
  end
  putLying()
  clockOn(cx.commons.hour() or state.hour)
  if cx.commons.on() then cx.commons.startClock() end
  if me and me.car and state.mine[me.car] then seatIn = { id = me.car, t = M.SEAT_S } end
  try('its catalogue', giveBook, state.mine[state.last or ''] or select(2, next(state.mine)))
  tell('Trip resumed', 5)
end

function M.start()
  if not next(state.mine or {}) then newTrip(cx.trip()) else goOn() end
end

-- (you're out of the car before it goes: the workshop puts all of them away before it's our turn, and with nobody in a seat the game takes whatever is left, or nothing)
local function stopping(k, g)
  keep, gone = k == true, g == true
  if gone or not (state and state.mine) then return end
  local v = you()
  if v and not onFoot() and (by[v:getId()] or cx.cars.of and cx.cars.of(v:getId())) then stand(vec3(v:getPosition()) + vec3(0, 0, 1.5), vec3(v:getDirectionVector())) end
end

-- The arrows on the road to where the phone led you: they go with the road, or a new one began with the old one's.
local led = false
local function arrows(fn, ...) led = true return pcall(fn, ...) end
local function noArrows()
  if not led then return end
  led = false
  if atlas.here() then try('its arrows', atlas.gpsOff) elseif rawget(_G, 'core_groundMarkers') and core_groundMarkers.setPath then pcall(core_groundMarkers.setPath, nil) end
end

-- Everything of it out of the world (the purse and what lies about: `stopped`, once the others have cleared up).
function M.stop()
  doors.open()
  tins.on(false)
  till.on(false)
  stopped_.on(false)
  tyres.on(false)
  shop.on(false)
  carshop.on(false)
  book.on(false)
  if gone or not state then led = false return end
  noArrows()
  local v = you()
  local theirs = v ~= nil and not onFoot() and not by[v:getId()]
  if v and not onFoot() and not theirs then stand(vec3(v:getPosition()) + vec3(0, 0, 1.5), vec3(v:getDirectionVector())) end
  if not again then
    if before then bringBack(before, theirs) end
    before = nil
  end
  for _, rec in pairs(state.mine or {}) do try('put away', cx.cars.remove, rec) end
end

local function stopped()
  trunk.keys = nil
  cx.changePurse(nil)
  state, how, by, odo, lines, seatIn = nil, nil, {}, nil, {}, nil
  if not again or gone then before, again = nil, false end
end

-- Where everything is now, into the state.
local function look()
  if seatIn then return end
  for _, rec in pairs(state.mine) do
    local o = obj(rec.vid)
    local at = o and cx.cars.where(o)
    -- (where its shape was taken: that's to the millimetre)
    local still = at and rec.at and rec.at.shaped and (vec3(at.x, at.y, at.z) - vec3(rec.at.x, rec.at.y, rec.at.z)):length() < 0.05
    if at and not still then rec.at = at end
    if o then tyres.write(rec) end
  end
  local v = you()
  if v then
    local walking = onFoot()
    local rec = not walking and by[v:getId()] or nil
    local d = walking and core_camera.getForward() or v:getDirectionVector()
    local q = v:getPosition()
    if walking or rec or trunk.friends(v:getId()) then state.me = { x = q.x, y = q.y, z = q.z, dx = d.x, dy = d.y, car = rec and rec.id or nil } end
  end
  state.lying = writeLying()
  state.hour = cx.hour and cx.hour() or state.hour
  -- (at once: when the level goes, the planet has no latitudes any more)
  if atlas.here() then try('the globe', atlas.pack, state, atlas.toGeo) end
end

-- (the level going: what was seen a second ago)
function M.save()
  if not (state and state.mine) or cx.gone() or not you() then return end
  try('writing down', look)
end

------------------------------------------------------------------------------------------
-- with others (commons.lua)

-- A thing that came to you while you were away ({ kind = 'fish', c }, { kind = 'gear', rec } or { kind = 'car', rec }; tid: what it's called between the two games) laid at your feet. True: it lies there.
function M.laid(x)
  if not (state and state.mine) or seatIn or not cx.items.canSpawn() then return false end
  if x.kind == 'car' then
    local rec = x.rec
    if not state.mine[rec.id] then
      rec.owner, rec.vid = 'you', nil
      state.mine[rec.id] = rec
      if rec.at then put(rec) end
    end
    return true
  end
  local v, f = you(), core_camera.getForward()
  if not v then return false end
  local p, t = cx.P(), x
  if x.kind == 'gear' then
    local rec = profile.record(p, x.rec.kind, x.rec.id, x.rec.count)
    for k, val in pairs(x.rec) do if k ~= 'key' then rec[k] = val end end
    rec.tid = x.tid
    t = { kind = 'gear', rec = rec }
  else x.c.tid = x.tid end
  f = vec3(f.x, f.y, 0):normalized()
  local id = cx.outing.thingAt(t, vec3(v:getPosition()) + f * 0.9, f, false)
  if not id and t.rec then profile.forget(p, t.rec.key) end
  return id ~= nil
end
-- Everything of yours that has a tag for which is(tag) says yes: rid: gone from wherever you have it, else the tag goes. of: a road's own state that isn't on yet (nil: the one that is).
local function tagged(is, rid, of)
  local p = of and of.purse or cx.P()
  if type(p) ~= 'table' then return end
  local n = 0
  local function hit(d)
    local yes = type(d) == 'table' and d.tid ~= nil and is(d.tid)
    if yes then n = n + 1 end
    return yes
  end
  local function inside(t) return t.c or t.rec or (t.t and (t.t.c or t.t.rec)) or t end
  for id, it in pairs(of and {} or cx.items.all()) do
    if hit(it.data) then if rid then cx.items.remove(id) else it.data.tid = nil end end
  end
  local lists = { p.dropped or {}, p.pack or {} }
  for _, box in ipairs({ 'cooler', 'keepnet', 'livewell', 'freezer' }) do lists[#lists + 1] = type(p[box]) == 'table' and profile.contents(p, box) or {} end
  for _, car in pairs(p.cars or {}) do lists[#lists + 1] = car.things or {} end
  for _, l in ipairs(lists) do
    for i = #l, 1, -1 do
      local d = type(l[i]) == 'table' and inside(l[i])
      if hit(d) then if rid then table.remove(l, i) else d.tid = nil end end
    end
  end
  return n
end
-- One that is somebody else's now; one that's yours for good. rec: what it was, if it may be in your bag by now (there it's only a number).
function M.struck(tid, of, rec)
  local n = tagged(function(t) return t == tid end, true, of)
  local p = of and of.purse or cx.P()
  if n ~= 0 or not (rec and type(p) == 'table') then return end
  local l, by_ = rec.kind == 'camp' and p.camp or rec.kind == 'bait' and p.baits, rec.kind == 'bait' and tonumber(rec.count) or 1
  if type(l) == 'table' and tonumber(l[rec.id]) then l[rec.id] = math.max(0, l[rec.id] - by_) end
end
function M.untag(tid, of) tagged(function(t) return t == tid end, false, of) end
-- What's gone from the wrecks' boots: gone(tag).
function M.boots(of, gone)
  local own = of.mine or {}
  for id, car in pairs(type(of.purse) == 'table' and of.purse.cars or {}) do
    for i = #(car.things or {}), 1, -1 do
      local d = car.things[i].rec
      if not own[id] and type(d) == 'table' and type(d.tid) == 'string' and d.tid:sub(1, 2) == 'b:' and gone(d.tid) then table.remove(car.things, i) end
    end
  end
end

-- What the server's notes say of the stops, the lunchboxes, those who stopped, the cars sold: into your file, before the road begins.
local function here_(p)                                   -- (a point of somebody else's planet, in this game's metres)
  if atlas.here() and p and p.lat then
    local x, y, z = atlas.toGame(p.lat, p.lon, p.h or 0)
    if x then p.x, p.y, p.z = x, y, z end
  end
  return p
end
local setRoad_ = function(s, road)
  s.road = copy(road)
  here_(s.road.start)
  for _, x in ipairs(s.road.stops) do x.tin, x.settled = nil, nil here_(x) end
end
-- On the planet somebody may begin, or go, a long way from the others: then the road they share is none of theirs (state.own): one of their own from where they stand, its stops, lunchboxes and pay for them alone.
-- Near its next stop again (KEEP_M) it's the shared one. stops, leg: the shared road's; m(stop): how far, or nil. Pure.
function M.isFar(stops, leg, m)
  local s = type(stops) == 'table' and stops[math.max(1, math.min(#stops, tonumber(leg) or 1))]
  local d = s and m(s) or nil
  return d ~= nil and d > M.KEEP_M
end
local function sharedIsFar(road, leg) return atlas.here() and road ~= nil and M.isFar(road.stops, leg and leg.leg, atlas.farFrom) end
-- Is the road you share within reach again? Then it's yours once more. True: it is.
local function backOnShared()
  local road, leg = cx.commons.note('road'), cx.commons.note('leg')
  if not road or sharedIsFar(road, leg) then return false end
  state.own = nil
  setRoad_(state, road)
  state.roads, state.leg = road.n, leg and leg.n == road.n and leg.leg or 1
  begins()                                             -- (its numbers, from where you came onto it again)
  return true
end

function M.fill(s, list)
  local function v(k) return list[k] and list[k].v end
  local road, leg = v('road'), v('leg')
  if not s.road and sharedIsFar(road, leg) then s.own = true end      -- (you begin a long way from it)
  if s.own then road, leg = nil, nil end
  if road and (not s.road or s.roads ~= road.n) then setRoad_(s, road) end
  if road then s.roads = road.n end
  if leg and leg.n == s.roads then s.leg = math.max(tonumber(s.leg) or 1, leg.leg) end
  s.units, s.sale = s.units or {}, s.sale or { gone = {}, asks = {} }
  local had = {}
  for _, u in ipairs(s.units) do had[u.n] = u end
  for k, n in pairs(list) do
    local kind, id = k:match('^(%a+):(.+)$')
    if kind == 'u' and not had[n.v.n] then had[n.v.n] = copy(n.v) here_(had[n.v.n]) here_(had[n.v.n].case) s.units[#s.units + 1] = had[n.v.n]
    elseif kind == 's' then s.sale.gone[id] = s.sale.gone[id] or cx.commons.day() or 1 end
  end
  for n, u in pairs(had) do if u.case and v('c:' .. n) then u.case.open = true end end
  table.sort(s.units, function(a, b) return a.n < b.n end)
end

-- A word of somebody else's while you're on the road.
function M.told(k, v, name, id)
  if not (state and state.mine) then return end
  if (k == 'road' or k == 'leg') and state.own then return end
  if k == 'road' and not state.road and sharedIsFar(v, cx.commons.note('leg')) then state.own = true return end
  if k == 'road' then
    local same = state.road and (state.roads or 1) == v.n and #state.road.stops == #v.stops
    for i, s in ipairs(same and v.stops or {}) do same = same and state.road.stops[i].name == s.name and (s.lat ~= nil or state.road.stops[i].x == s.x) end
    if not same then
      setRoad_(state, v)
      state.roads, state.leg = v.n, 1
      begins()
      if v.n > 1 then tell('New road. Where to drive: phone (K), Road.') end
    end
  elseif k == 'leg' then
    while state.road and v.n == (state.roads or 1) and (state.leg or 1) < v.leg and goal() do M.arrived(goal(), name) end
  elseif k == 'u' then
    for _, u in ipairs(state.units or {}) do if u.n == v.n then return end end
    state.units = state.units or {}
    local u = copy(v)
    here_(u) here_(u.case)
    state.units[#state.units + 1] = u
    local p = you()
    if p and gap(u, p:getPosition()) < M.UNIT_FAR_M then stopped_.another(state) end      -- (one met far off says nothing about when you meet your next)
  elseif k == 'c' then
    for _, u in ipairs(state.units or {}) do if u.n == tonumber(id) and u.case then u.case.open = true end end
  end
end
function M.soldTo(key) if state and state.mine then carshop.soldTo(key) end end
function M.stoodAt(key) if state and state.mine then carshop.placed(key) end end

-- The hour of the road (not on the planet: there it's the real one).
function M.setHour(h)
  if level() == 'beamng_earth' then return end
  try('the clock', function() core_environment.setTimeOfDay({ time = (h / 24 - 0.5) % 1, play = true, dayLength = M.DAY_S }) end)
end

-- Where your first car stands on a road with others: where it would alone, or by the friend you chose (friend: a vec3; never without that choice); and clear of the spots their first cars were given
-- (spot:<number>: the cars themselves may not be there yet: two may choose the same place). at, q: where it would, alone.
M.SPOT_M = 14                -- m between two first cars
clearSpot = function(at, q, friend)
  local no, taken = tonumber(cx.commons.me()) or 1, {}
  for k, n in pairs(cx.commons.all()) do
    if k:sub(1, 5) == 'spot:' and k ~= 'spot:' .. no and type(n.v) == 'table' then taken[#taken + 1] = here_(copy(n.v)) end
  end
  local from = friend or at
  for _, f in ipairs(cx.whereabouts and cx.whereabouts.list() or {}) do taken[#taken + 1] = f.pos end      -- (nor on any of them)
  local function ok(pos)
    for _, t in ipairs(taken) do if gap(t, pos) < M.SPOT_M then return false end end
    return true
  end
  if from == at and ok(at) then return at, q end
  for _, p in ipairs(spots.near(from, 420, { roadside = true, lot = true, station = true, ['end'] = true })) do
    local pos = vec3(p.x, p.y, p.z)
    if p.car and not p.edge and ok(pos) then
      local w = quatFromDir(vec3(p.dx, p.dy, 0), vec3(0, 0, 1))
      local r = { w.x, w.y, w.z, w.w }
      if clearOf(pos, r) == pos then return pos, r end
    end
  end
  -- (the planet: its places aren't looked at yet; the verge of a street, a little on)
  for i = 1, atlas.here() and 12 or 0 do
    local a, m = i * 2.4, 12 + 5 * i
    local p = planet.start(from + vec3(math.cos(a) * m, math.sin(a) * m, 0))
    if p and ok(p.pos) and clearOf(p.pos, p.q) == p.pos then return p.pos, p.q end
  end
  -- (no road, no place: level ground round there)
  for i = 1, 24 do
    local a, m = i * 2.4, 12 + 3 * i
    local x, y = from.x + math.cos(a) * m, from.y + math.sin(a) * m
    local z = be:getSurfaceHeightBelow(vec3(x, y, from.z + 2.5))
    local pos = z and math.abs(z - from.z) < 1.5 and vec3(x, y, z + 0.1)
    if pos and ok(pos) and clearOf(pos, q) == pos then return pos, q end
  end
  return at, q
end

-- Everything that lies about, back into your bag: you're off somewhere else.
gather = function()
  local p = cx.P()
  for id, it in pairs(cx.items.all()) do
    if not (type(it.data) == 'table' and it.data.find) then cx.items.remove(id) end
  end
  state.lying = {}
  if #p.dropped > 0 then profile.returnDropped(p) profile.syncHotbar(p) end
end

-- The car that goes with you when you go somewhere else on the planet: the one you sit in, or were beside (me: where you were); nil: you left yours behind, and there it stays.
withYou = function(me)
  local best, bestD
  for id, rec in pairs(state.mine) do
    local d = rec.owner == 'you' and me and rec.at and gap(rec.at, me)
    if me and me.car == id then return rec end
    if d and d < M.ALONG_M and (not bestD or d < bestD) then best, bestD = rec, d end
  end
  return best
end

-- BeamNG.Earth's world has another origin now. With its map's Go (info.purpose 'teleport') you're somewhere else altogether: what stood round you would stand round you there, in the ground or in
-- the air; so it's put away here, and `comeAlong` when the ground is there.
function M.onBeamNGEarthRebased(info)
  if not (state and state.mine) then return end
  try('the new origin', atlas.moved, state, atlas.fromOld)
  try('cars for sale', carshop.rebased)
  if atlas.dealersMoved then atlas.dealersMoved() end
  try('the way out', wayout.rebased, type(info) == 'table' and info.purpose == 'teleport')
  odo = nil
  if type(info) == 'table' and info.purpose == 'teleport' then
    travelled = { rec = withYou(state.me) }
    try('gathering', gather)
    local v = you()
    for _, rec in pairs(state.mine) do if obj(rec.vid) and not (v and rec.vid == v:getId()) then try('put away', cx.cars.remove, rec) end end
    -- (what comes is made while you're there: better not seen)
    if not (towing or M.stay) then cx.inDark(function() end, function() return travelled ~= false end, nil, nil, M.GONE_S) end
  end
end

-- You're somewhere else on the planet: the car that was with you (rec) is there too; one left behind stays where it is. Too far from the road you were on, another is looked for from here.
comeAlong = function(rec)
  travelled = false
  local v = you()
  if not v then return end
  if rec and onFoot() then
    local p = standing(vec3(v:getPosition()), 350)
    if not p then                                      -- (no road known here yet: beside you)
      local f = core_camera.getForward()
      local q = quatFromDir(vec3(f.x, f.y, 0):normalized(), vec3(0, 0, 1))
      p = { pos = vec3(v:getPosition()) + vec3(f.y, -f.x, 0):normalized() * M.DOOR_M, q = { q.x, q.y, q.z, q.w } }
    end
    if cx.commons.on() then p.pos, p.q = clearSpot(p.pos, p.q) end
    local at = clearOf(p.pos, p.q)
    rec.at = { x = at.x, y = at.y, z = at.z, qx = p.q[1], qy = p.q[2], qz = p.q[3], qw = p.q[4], level = level() }
    beside(at, p.q)
    put(rec)
  end
  local g = goal()
  local far = not (g and g.x and gap(g, v:getPosition()) < M.KEEP_M)
  if not cx.commons.on() then
    if far then state.road, state.leg, askAt = nil, 1, 0 end
  elseif atlas.here() and not (state.own and backOnShared()) and far then
    state.own, state.road, state.leg, askAt = cx.commons.note('road') ~= nil or nil, nil, 1, 0
  end
  tell(rec and 'New place. Your car came with you.' or 'New place, no car. For a lift: phone (K), Help.')
  cx.touch()
end
function M.onBeamNGEarthTeleported()
  if state and state.mine and towing then try('the tow', arrive) return end
  if M.stay then travelled, M.stay = false, nil return end     -- (a lift: you went, the car didn't, the road is the same)
  if state and state.mine and travelled then travelled.there = os.clockhp() end
end
-- (the car that comes along on foot needs a road to stand by: a few seconds after the ground)
local function landing()
  if not (travelled and travelled.there) then return end
  if travelled.rec and onFoot() and not planet.roads() and os.clockhp() - travelled.there < M.LAND_S then return end
  local rec = travelled.rec
  travelled = false
  try('coming along', comeAlong, rec)
  local a = try('the place', atlas.name)
  if a and cx.boot then cx.boot('PLACE', a) end
end

-- On the planet a road is asked for once you're there: the towns round here take a moment to be known. Till then you drive as you like.
local function askRoad()
  if cx.commons.note('road') and (not state.own or backOnShared()) then
    if not state.road then M.told('road', cx.commons.note('road')) end
    return
  end
  if asking or not atlas.can() then return end
  asking = true
  askAt = cx.clock() + M.ASK_S
  local of = state
  atlas.ask(how.legs or 4, M.dice(cx.trip().seed + (state.roads or 1) * 7 + #state.log.legs), function(road)
    asking = false
    if not road or state ~= of or state.road then return end
    if road.thin and thin < M.THIN_MOST then thin = thin + 1 return end
    thin = 0
    setRoad(road)
    if cx.commons.on() and not state.own then cx.commons.put('road', M.roadNote()) end
    M.once('road' .. (state.roads or 1), M.LINES.road)
    cx.save()
  end)
end

-- On BeamNG.Earth the ground a car stands on goes when you're far: it's written down and sleeps where it stands (what sleeps doesn't fall, and planet.lua carries it along when the origin moves), and
-- wakes when you come back, in no time.
local stowed, readFar = {}, {}    -- by rec.id: the vehicle that sleeps out there; read since you were near
local function streamCars(pos)
  local n = 0
  for id, vid in pairs(stowed) do if state.mine[id] and state.mine[id].vid == vid and obj(vid) then n = n + 1 else stowed[id] = nil end end
  for _, rec in pairs(state.mine) do
    local o = obj(rec.vid)
    local d = rec.at and gap(rec.at, pos)
    if o and d and stowed[rec.id] then
      if d < M.CAR_NEAR_M then
        o:setActive(1)
        stowed[rec.id] = nil
      end
    elseif o and d and d > M.CAR_READ_M and not readFar[rec.id] and o ~= you() and not cx.cars.busy(rec.vid) then
      readFar[rec.id] = true
      try('reading a car left behind', cx.cars.read, rec.vid)
    elseif o and d and d > M.CAR_FAR_M and o ~= you() and not cx.cars.busy(rec.vid) then
      if n < M.STOW_MOST then
        n = n + 1
        o:setActive(0)
        stowed[rec.id] = rec.vid
      else cx.cars.remove(rec) end
    elseif not o and d and d < M.CAR_NEAR_M then
      readFar[rec.id] = nil
      put(rec)
      return
    elseif d and d < M.CAR_AGAIN_M then readFar[rec.id] = nil end
  end
end

-- Every car of yours that's in the world read whole (parts, dents, levels), then done(). It takes them a few frames.
local function readAll(done)
  local left = 1
  local function one() left = left - 1 if left == 0 then done() end end
  for _, rec in pairs(state.mine) do
    local o = obj(rec.vid)
    if o and (not o.getActive or o:getActive()) and not cx.cars.busy(rec.vid) then     -- (one that sleeps far off was read before it did)
      left = left + 1
      if not try('reading a car', cx.cars.read, rec.vid, one) then one() end
    end
  end
  one()
end

-- (the older save's cars keep the dents they had then)
local function older(t)
  for _, rec in pairs(t.areas.career.mine or {}) do
    local d = rec.shape and jsonReadFile(rec.shape)
    if d then
      rec.shape = rec.shape:gsub('%.json$', '') .. '_older.json'
      jsonWriteFile(rec.shape, d)
    end
  end
end

------------------------------------------------------------------------------------------
-- on the way

local function arrived(g, name)
  local log, p = state.log, cx.P()
  local last = state.leg >= #state.road.stops
  local pay = cx.clock() - towedAt < 15 and 0 or M.LEG_PAY * (last and 2 or 1)      -- (towed there: he drove)
  log.legs[#log.legs + 1] = { name = g.name, km = math.floor(log.km * 10 + 0.5) / 10, day = log.days }
  p.money = p.money + pay
  state.leg = state.leg + 1
  if not name and cx.commons.on() and not state.own then cx.commons.put('leg', { n = state.roads or 1, leg = state.leg }) end
  local more = nil
  if last then
    local e = M.summary(state.road, log, state.began, p.totals.fish)
    state.done = state.done or {}
    table.insert(state.done, 1, e)
    while #state.done > M.DONE_MOST do table.remove(state.done) end
    state.ended = true
    more = { sub = M.numbers(e), act = 'beamngFishing_phone', keyText = 'Next road', stays = M.END_S }
  end
  cx.outing.toast(g.name, pay, (last and 'End of the road' or string.format('Stop %d of %d', state.leg - 1, #state.road.stops)) .. (name and ' · ' .. name .. ' is there' or ''), more)
  cx.sfx.play('goal')
  cx.emit('leg', (g.m or 0) / 1000, g.name)
  line('tin')
  if not name then try('what you ordered', carshop.arrived, g) end
  cx.save()
end
M.arrived = arrived

-- A car that was nobody's, driven far enough: yours.
local function adopt(rec)
  rec.owner = 'you'
  state.mine[rec.id], state.log.cars = rec, state.log.cars + 1
  cx.emit('adopted', rec)
  M.once('adopted_' .. rec.id, M.LINES.adopted:format(tostring(rec.name)))
  -- (two may sit in the same wreck, each in their own game: the server says who was first, and the other one gets out)
  cx.commons.took('a:' .. rec.id, { kind = 'car', rec = rec }, function(ok)
    if ok or not (state and state.mine) then return end
    state.mine[rec.id], rec.owner = nil, 'world'
    if by[rec.vid or -1] == rec then by[rec.vid] = nil end
    local w = cx.area('world')
    if w and w.wreckGone then w.wreckGone(rec.id) end
    cx.save()
  end)
  cx.save()
end

-- Is it time for something to go wrong with the car you drive (trouble.lua)?
local function goWrong(rec, lv, fl)
  local e = fl and fl.engine and fl.engine(rec.vid) or {}
  local mem, km = cx.mem(), state.log.km
  if e.gasket or e.bearings or e.rings or e.dead or e.drowned then trouble.peace(mem, km) end      -- (it has enough to bear)
  local d = trouble.due(mem, km, { fuel = lv and lv.fuel, coolant = lv and lv.coolant, leak = lv and lv.leak, air = lv ~= nil and lv.coolant == nil, tyres = tyres.levels(rec.vid),
    seed = cx.trip().seed, trouble = how.trouble })
  if not d then return end
  if d.id == 'leak' and fl and fl.apply then fl.apply(rec.vid, { leak = d.leak })
  elseif d.id == 'tyre' then tyres.leak(rec.vid, d.wheel, d.s, d.hole) else return end
  tell(d.words, 7)
  cx.emit('trouble', d.id, rec)
end

-- You sat down in one of them: its habit.
local function settle(rec, v)
  if rec.habit == nil then rec.habit = habits.of(rec.id, rec.id:sub(1, 4) == 'mine') or false end
  if rec.habit then v:queueLuaCommand(string.format("extensions.load('bfishHabit') if bfishHabit then bfishHabit.set(%q) end", rec.habit)) end
end

-- (a car's answer: its habit had its moment)
function M.says(id, d)
  if tyres.says(id, d) or wayout.says(id, d) or carshop.says(by[id], d) then return end
  local rec = by[id]
  if not (state and rec and d.habit) then return end
  local text = habits.seen(rec, d.habit)
  if text then M.once('habit_' .. rec.id, text) end
end

function M.slow(dt, pl)
  if not (state and state.mine) or seatIn then return end
  if challenge() then cx.stop(true) return end          -- (begun some way round our doors: the road waits till it's over)
  local v = pl and pl.veh
  local rec = v and not pl.walking and by[v:getId()] or nil
  if rec then
    local pos = vec3(v:getPosition())
    if not odo or odo.vid ~= v:getId() then
      odo = { vid = v:getId(), pos = pos, m = 0 }
      settle(rec, v)
    end
    local d = (pos - odo.pos):length()
    odo.pos = pos
    if d < M.JUMP_M and d > 0.05 then
      odo.m = odo.m + d
      state.log.km = state.log.km + d / 1000
      rec.km = (rec.km or 0) + d / 1000
    end
    state.last = rec.id
    rec.left = { day = state.log.days, hour = cx.hour and cx.hour() or nil }      -- (when you were last in it: help.left)
    if cx.clock() >= readAt and rec.owner == 'you' and not cx.cars.busy(rec.vid) then
      readAt = cx.clock() + M.READ_S
      try('reading a car', cx.cars.read, rec.vid)
    end
    if state.road then line('seated') end
    local fl = cx.area('fluids')
    local lv = fl and fl.read and fl.read(rec.vid)
    if lv and (lv.fuel or 1) <= 0.002 then line('dry') end
    if odo.m > 300 then line('rolling') end
    if odo.m > 900 and lv and (lv.battery or 0) > 0.05 then line('radio') end
    if rec.owner == 'you' and v:getVelocity():length() > trouble.SPEED then goWrong(rec, lv, fl) end
    if rec.owner ~= 'you' and rec.owner ~= 'lent' and rec.owner ~= 'sale' and odo.m >= (cx.commons.on() and M.ADOPT_WITH_M or M.ADOPT_M) then adopt(rec) end
  else odo = nil end
  local h = cx.hour and cx.hour()
  if M.newDay(hourWas, h) then state.log.days = state.log.days + 1 end
  hourWas = h or hourWas
  if h and h > 18.6 and h < 21 then line('dusk') end
  local g, at = goal(), pl and pl.pos
  local earth = atlas.here()
  if earth and at then
    streamCars(at)
    if not state.road and cx.clock() >= askAt then try('a road', askRoad) end
    -- (onto the road there, once the map has this place's: for up to a minute after a Go it still has those of the place before)
    local there = planet.roads()
    for i = state.road and math.max(1, state.leg - 1) or 1, state.road and math.min(#state.road.stops, state.leg) or 0 do try('a stop', atlas.settle, state.road.stops[i], at, there) end
  end
  if g and at and g.x and (not earth or g.settled) and gap(at, g) < (earth and M.ARRIVE_EARTH_M or M.ARRIVE_M) then arrived(g) end
  tins.slow(state, at)
  tyres.slow(dt, rec and rec.vid)
  radio.slow(at)
  try('the shop', shop.slow, dt, at)
  try('cars for sale', carshop.slow, dt, at, v and v:getVelocity():length() or 0)
  stopped_.slow(state, at, rec ~= nil)
  if stopped_.near(state, at, M.UNIT_M) then line('unit') end
  -- (No. 7's car stands at the end of the first road, once the country round there is known)
  if (state.roads or 1) == 1 and not state.seven and (earth and seventh < M.SEVEN_TRIES or not earth and state.seven == nil and spots.done()) and state.road and state.leg >= #state.road.stops and at then
    local e = state.road.stops[#state.road.stops]
    if e.x and (earth and e.settled and gap(at, e) < M.SEVEN_M or not earth and (gap(at, e) > 300 or state.leg > #state.road.stops)) then
      seventh = seventh + 1
      state.seven = try("No. 7's car", function()
        if cx.commons.on() and not (cx.commons.note('plan') or {}).done then return nil end      -- (its wrecks aren't all here yet)
        return seven.put(cx.state('world'), e, spots.near(vec3(e.x, e.y, e.z), seven.NEAR[2])) or false        -- (nowhere to stand: on the planet looked for again, more of it comes in sight)
      end)
    end
  end
  -- (driven off from the end of a road with none begun: how that's done)
  if rec and state.road and not g and at then
    local e = state.road.stops[#state.road.stops]
    if e.x and gap(at, e) > M.PAST_M then M.once('next' .. (state.roads or 1), M.LINES.next) end
  end
  local l = M.nextLine(lines, cx.clock(), lineAt)
  if l then tell(l.text, l.secs) end
  try('writing down', look)
end

function M.update(dt, pl, real)
  landing()
  -- (gone on with a road: the country round it is looked at again, a little a frame; who stopped, their cases, No. 7's car and a tow need its places)
  if atlas.here() then try('the globe answers', atlas.update)
  elseif spots.work and not spots.done() then try('the country', spots.work, 1.5) end
  doors.driving(pl ~= nil and not pl.walking)
  tins.update(dt)
  stopped_.update(dt)
  book.update(dt)
  radio.update(dt, core_camera.getPosition())
  if state and state.mine and not seatIn then try('the way out', wayout.update, dt) end
  if dentIn then
    dentIn.t = dentIn.t - dt
    if dentIn.t <= 0 then
      local d = dentIn
      dentIn = nil
      cx.tell(d.vid, string.format("extensions.load('bfishWreck') if bfishWreck then bfishWreck.dress(%s, %d) end", serialize({ hits = d.hits, flat = {}, open = {} }), d.seed))
      -- (written down as soon as it's in the metal: a road left in its first minute came back with a car without its dent)
      local w = cx.area('workshop')
      if w and w.written then w.written(d.vid) end
    end
  end
  -- (the game's camera was made for another car, or before this one had its size: it sat in the boot once)
  if camIn then
    camIn = camIn - dt
    if camIn <= 0 then
      camIn = nil
      if core_camera.resetCamera then try('the camera', core_camera.resetCamera, 0) end
    end
  end
  -- (whatever it was that took the car from under you)
  lostT = not seatIn and state and state.mine and state.me and not you() and lostT + (real or dt) or 0
  if lostT > M.LOST_S then
    lostT = 0
    local me = state.me
    local o = me.car and state.mine[me.car] and obj(state.mine[me.car].vid)
    if log then log('W', 'beamngFishing', 'you were in nothing at all: back ' .. (o and 'in your car' or 'on your feet')) end
    if o then sitIn(o) elseif me.x then stand(vec3(me.x, me.y, me.z + 0.3), vec3(me.dx or 0, me.dy or 1, 0)) end
  end
  if not seatIn then return end
  seatIn.t = seatIn.t - dt
  if seatIn.t > 0 then return end
  local vid = (state.mine[seatIn.id] or {}).vid
  if seatIn.t > -M.SEAT_MOST_S and vid and cx.cars.busy and cx.cars.busy(vid) then return end
  local o = obj(vid)
  seatIn = nil
  if o then
    sitIn(o)
    camIn = 0.5
  end
end

function M.hud(s)
  if s.gauges and state and state.mine then radio.hud(s) end
  tins.hud(s)
  stopped_.hud(s)
  if state and state.mine then wayout.hud(s) end
end

-- A key of ours (mode.lua's key): the radio's knob.
function M.key() if state and state.mine then radio.key() end end

function M.onBeamNGEarthContentChanged(info) wayout.changedWorld(info) end
function M.onUiChangedState(name) doors.opened(name) end
function M.onInputBindingsChanged() doors.rebind() end

------------------------------------------------------------------------------------------
-- a tow

-- Which car would be towed, where to and what for: { rec, veh, to (a place), m, bill }, or nil and why.
local needed, stranded            -- (below, with the help: why you need it; the world's part of it)
local function towPlan()
  local v = you()
  if not v then return nil, 'Not now' end
  local rec, o = not onFoot() and by[v:getId()] or nil, v
  if not (rec and rec.owner == 'you') then rec, o = nearest(vec3(v:getPosition())) end
  if not rec then return nil, 'No car to tow' end
  local at, best, bestD = vec3(o:getPosition()), nil, nil
  if atlas.here() then
    -- (a car that only sticks: to the next verge; one that won't go: to where help is, the lift's place, with the map's own Go)
    local _, id = needed(vec3(v:getPosition()))
    local s = help.far(id) and stranded()
    local far = s and s.offer and s.offer()
    if far and far.lat then return { rec = rec, veh = o, to = far, go = true, m = far.m, bill = M.towBill(far.m, how, cx.P().money, help.TOW_MOST) } end
    best = standing(at, 450, 25)
    bestD = best and (best.pos - at):length()
  else
    for _, p in ipairs(M.places()) do
      local d = p.q and (p.pos - at):length()
      if d and d > 60 and (not bestD or d < bestD) then best, bestD = p, d end
    end
  end
  if not best then return nil, 'No tow truck available here' end
  local m = bestD * 1.4                                -- (as the road goes, about)
  return { rec = rec, veh = o, to = best, m = m, bill = M.towBill(m, how, cx.P().money, atlas.here() and help.TOW_MOST or nil) }
end

-- What only hangs on it yet (a bumper by its last joints) is a piece of its own to the engine, and stayed behind, torn off for good, when the car was moved: { { node, off (m from the car's
-- own node, as the car stands) } ... }, one for each such piece within reach. A wheel lost up the road isn't: it lies where it lies.
function M.hangsOn(o, main, back)
  if not o.getNodeClusterId then return {} end
  local own, seen, out = o:getNodeClusterId(main), {}, {}
  local ref = vec3(o:getNodePosition(main))
  for i = 0, o:getNodeCount() - 1 do
    local c = o:getNodeClusterId(i)
    if c ~= own and not seen[c] then
      local d = back * (vec3(o:getNodePosition(i)) - ref)
      if math.abs(d.x) < M.HANGS_M[1] and math.abs(d.y) < M.HANGS_M[2] and math.abs(d.z) < M.HANGS_M[3] then
        seen[c] = true
        out[#out + 1] = { node = i, off = d }
      end
    end
  end
  return out
end

-- A car set down where it's towed to, as it is, on its wheels: at (vec3, the ground), q: its way (cars.spawn's). It's moved and turned as one, with what hangs on it; what had come off stays where it lies.
-- (spawn.safeTeleport without a reset looks for a place by itself, and turns nothing.)
local function setDown(o, at, q)
  if not o.setClusterPosRelRot then
    doors.move(spawn.safeTeleport, o, at, quat(q[1], q[2], q[3], q[4]), nil, nil, nil, nil, false)
    return
  end
  local f, up = vec3(o:getDirectionVector()), vec3(o:getDirectionVectorUp())
  local low = 0
  for i = 0, o:getNodeCount() - 1 do
    local n = vec3(o:getNodePosition(i))
    local h = n:dot(up)
    if h < low and h > -M.LOW_M and (n - up * h):length() < M.HALF_M then low = h end
  end
  local was, will = quatFromDir(f, up), quatFromDir(quat(q[1], q[2], q[3], q[4]) * vec3(0, 1, 0), vec3(0, 0, 1))
  local turn, back = was:inversed() * will, was:inversed()
  local main, to = o:getRefNodeId(), vec3(at.x, at.y, at.z - low + 0.08)
  local with = M.hangsOn(o, main, back)                   -- (asked before anything moves)
  local function put(node, x) o:setClusterPosRelRot(node, x.x, x.y, x.z, turn.x, turn.y, turn.z, turn.w) o:applyClusterVelocityScaleAdd(node, 0, 0, 0, 0) end
  put(main, to)
  for _, e in ipairs(with) do put(e.node, to + will * e.off) end
end

-- He has come and gone: the hours you waited, and what's said of it.
local function towed(t)
  local b = t.bill
  if b.wait > 0 then
    if cx.passTime then cx.passTime(b.wait) end
    local h = ((cx.hour and cx.hour() or 12) + b.wait) % 24
    if not atlas.here() then try('the clock', function() core_environment.setTimeOfDay({ time = (h / 24 - 0.5) % 1 }) end) end
  end
  odo, towedAt = nil, cx.clock()
  cx.emit('towed', t.rec, t.m)
  tell(b.wait > 0 and string.format('$%d paid, %d hours waited. Towed to %s.', b.pay, b.wait, t.to.name)
    or string.format('$%d paid. Towed to %s.', b.pay, t.to.name))
  cx.save()
end

function M.tow()
  if not (state and state.mine) then return false, 'Not on the road' end
  local t, why = towPlan()
  if not t then return false, why end
  local p, b = cx.P(), t.bill
  p.money = p.money - b.pay
  if t.go then
    if onFoot() then sitIn(t.veh) end
    local ok, no = atlas.go(t.to)
    if not ok then p.money = p.money + b.pay return false, no or 'No tow available now' end
    towing = t                                         -- (onBeamNGEarthTeleported: there)
    return true
  end
  local at = clearOf(t.to.pos, t.to.q, t.veh)
  setDown(t.veh, at, t.to.q)
  beside(at, t.to.q)
  towed(t)
  return true
end

-- On the planet: set down at the far place, the car under you; onto the next verge with it.
arrive = function()
  local t = towing
  towing, travelled = nil, false
  local v = you()
  local p = v and standing(vec3(v:getPosition()), 350)
  if p and not onFoot() then
    local at = clearOf(p.pos, p.q, v)
    setDown(v, at, p.q)
  end
  towed(t)
end

------------------------------------------------------------------------------------------
-- the phone's Road app

local wayTo, lift                 -- (below, with the help)

-- What's pressed there: true, or false and why. (What changes the world does it in the dark: nobody sees one car turn into another.)
local function seating() return seatIn ~= nil end      -- (dark till you sit in it)
function M.ui(what, arg)
  if what == 'open' then                               -- (a server's road, read already: shared.lua)
    cx.close()
    return cx.inDark(cx.opened, seating, planet.here() and function() return planet.awaited(true, cx.boot) end or nil, planet.here() and planet.ROADS_S or nil)
  elseif what == 'friend' then return M.toFriend(arg)
  elseif cx.with() and (what == 'start' or what == 'resume' or what == 'before' or what == 'over' or what == 'end' or what == 'pause') then return false, 'Not on a server' end
  if what == 'start' or what == 'resume' or what == 'before' then
    if what == 'before' and state and state.mine then    -- (as it was some minutes ago)
      if not cx.saved(true) then return false, 'No older save' end
      cx.close()
      return cx.inDark(function()
        again = true
        cx.stop(true)
        cx.resume(true)
      end, seating)
    end
    local ok, why = M.can()
    if not ok then return false, why end
    cx.close()
    -- (on BeamNG.Earth: once the ground is there; for a new road its streets too)
    local new = what == 'start'
    return cx.inDark(function() if new then cx.start(M.choice(arg)) else cx.resume(what == 'before') end end, seating,
      planet.here() and function() return planet.awaited(new, cx.boot) end or nil, planet.here() and planet.ROADS_S or nil)
  elseif not (state and state.mine) then return false, 'Not on the road'
  elseif what == 'over' then                           -- (from the very first minute again, as hard as it is)
    local hard = how.hard
    cx.close()
    return cx.inDark(function()
      again = true
      cx.stop(false)
      cx.start(M.choice(hard))
    end)
  elseif what == 'pause' then
    cx.close()
    local read = false
    if cx.inDark(function() cx.stop(true) end, nil, function() return read end) then readAll(function() read = true end) end
    return true
  elseif what == 'end' then
    cx.close()
    cx.stop(false)
    return true
  elseif what == 'free' then                           -- (stuck: you, or your car, for nothing)
    local ok, why
    if arg == 'before' then ok, why = wayout.before() else ok, why = wayout.free(arg) end
    if ok then cx.close() end
    return ok, why
  elseif what == 'tow' then
    local ok, why = M.tow()
    if ok then cx.close() end
    return ok, why
  elseif what == 'lift' then
    return lift()
  elseif what == 'car' then return wayTo(arg)
  elseif what == 'on' then                             -- (past the end: another road, from here)
    if goal() then return false, 'Destination already set' end
    local v = you()
    local seed = cx.trip().seed + #state.log.legs
    local function go(road)
      setRoad(road)
      state.roads = (state.roads or 1) + 1
      if cx.commons.on() and not state.own then
        cx.commons.put('road', M.roadNote())
        cx.commons.put('leg', { n = state.roads, leg = 1 })
      end
      cx.save()
    end
    if atlas.here() then
      atlas.ask(how.legs or 4, M.dice(seed), function(road, whyNot) if state and road then go(road) else tell(whyNot or 'No other road found here') end end)
      return true
    end
    local road = planRoad(seed, how.legs or 4, v and vec3(v:getPosition()))
    if not road then return false, 'No other road found here' end
    go(road)
    return true
  elseif type(what) == 'string' and what:sub(1, 3) == 'car' then return carshop.ui(what, arg)
  elseif what == 'gps' then
    local g = goal()
    if not g then return false, 'No destination' end
    if atlas.here() then led = true return atlas.gps(g) end
    if not (rawget(_G, 'core_groundMarkers') and core_groundMarkers.setPath) then return false, 'No GPS here' end
    return arrows(core_groundMarkers.setPath, vec3(g.x, g.y, g.z), { clearPathOnReachingTarget = true })
  elseif what == 'card' then                           -- (the way to what a unit left behind)
    local c = stopped_.where(arg)
    if not (c and rawget(_G, 'core_groundMarkers')) then return false, 'Not there any more' end
    return arrows(core_groundMarkers.setPath, vec3(c.x, c.y, c.z), { clearPathOnReachingTarget = true })
  elseif what == 'wreck' then                          -- (the way to one you have seen)
    local w = cx.area('world')
    local v = w and w.view and w.view()
    local e = v and v.seen and v.seen[tonumber(arg) or 0]
    if not (e and e.at and rawget(_G, 'core_groundMarkers')) then return false, 'Not there any more' end
    local z = be:getSurfaceHeightBelow(vec3(e.at.x, e.at.y, 5000)) or 0
    return arrows(core_groundMarkers.setPath, vec3(e.at.x, e.at.y, z), { clearPathOnReachingTarget = true })
  end
  return false, 'Not possible'
end

------------------------------------------------------------------------------------------
-- help, when you're stranded: where a lift goes and how is the world's (stranded.lua: offer, lift, the loan), what it costs, the cars left behind and the tow are ours

stranded = function()
  local w = cx.area('world')
  return w and w.stranded or nil
end

-- Why you need it now (help.why), or nil.
needed = function(pos)
  local rec, o, d = nearest(pos)
  local fl, robot = cx.area('fluids'), cx.area('robot')
  local lv = rec and fl and fl.read and fl.read(rec.vid) or {}
  local e = rec and fl and fl.engine and fl.engine(rec.vid) or {}
  local r = robot and robot.state and robot.state() or {}
  return help.why({ charge = r.charge, car = d, up = o and o:getDirectionVectorUp().z or nil, dead = e.dead, drowned = e.drowned, fuel = lv.fuel, battery = lv.battery, stands = not (o and o:getVelocity():length() > 1) and not e.running })
end

-- What you could give instead of money: finds, and a beer or a cigar; nothing you can't go on without.
local GIVE = { beer = true, cigar = true, wood = true }
local function gifts()
  local out = {}
  for id, n in pairs(cx.P().camp or {}) do
    local rec = { kind = 'camp', id = id }
    local g = (tonumber(n) or 0) > 0 and (GIVE[id] or till.group(rec) == 'more') and camp.gear(id)
    local v = g and till.worth(rec, how.prices) or 0
    if v > 0 then out[#out + 1] = { id = id, name = g.name, worth = v } end
  end
  table.sort(out, function(a, b) return a.id < b.id end)
  return out
end
local function liftBill() return help.lift(cx.P().money, how.prices, state.owes, gifts()) end

-- A lift: paid first, given back when it doesn't come to it.
lift = function()
  local s = stranded()
  local o, why = nil, nil
  if s and s.offer then o, why = s.offer() end
  if not (o and s.lift) then return false, why or 'No lift available now' end
  local p, b, owed = cx.P(), liftBill(), state.owes
  p.money = p.money - b.pay
  if b.thing then p.camp[b.thing.id] = p.camp[b.thing.id] - 1 end
  state.owes = b.owe > 0 and b.owe or nil
  cx.close()
  local ok, no = s.lift(o)
  if ok then
    cx.emit('lift', o.m, o.name)
    cx.touch()
    return true
  end
  p.money, state.owes = p.money + b.pay, owed
  if b.thing then p.camp[b.thing.id] = (p.camp[b.thing.id] or 0) + 1 end
  return false, no or 'No lift available now'
end

-- The card: { why (nil: you'll manage), lift = { to, d, hours, text }, tow = { car, to, d, wait, price } }. Whatever fails in it, the rest is there: it's the way out of everything.
local function helpView(pos)
  local out = { why = try('the need for help', needed, pos), free = try('the way out', wayout.view) }
  local s = stranded()
  local o = s and s.offer and try('a lift', s.offer)
  local b = o and try('its price', liftBill)
  if o then out.lift = { to = o.name, d = o.m and M.kmText(o.m), hours = o.hours, text = b and b.text or nil } end
  local t = try('a tow', towPlan)
  -- (on the planet it only sets a car that sticks on the next verge: that's to be had for nothing now)
  if t and (t.go or not atlas.here()) then out.tow = { car = M.short(t.rec.name, 'the '), to = t.to.name, d = M.kmText(t.m), price = t.bill.price, wait = t.bill.wait > 0 and t.bill.wait or nil } end
  return out
end

-- Your cars left behind, for the top of the app: { { id, name, text } ... }.
local function leftView(pos)
  local out = {}
  local v = you()
  for id, rec in pairs(state.mine) do
    local d = rec.owner == 'you' and rec.at and gap(rec.at, pos)
    if d and d > help.CAR_M and not (v and rec.vid == v:getId()) then
      local car = (cx.P().cars or {})[id]
      out[#out + 1] = { id = id, m = d, name = M.short(rec.name),
        d = M.kmText(d) .. ' ' .. market.compass(rec.at.x - pos.x, rec.at.y - pos.y), text = table.concat({ help.left(rec.left, state.log.days) or 'left', help.things(car and #car.things or 0) }, ' · '),
        gone = rec.left and (tonumber(rec.left.gone) or 0) > 0 or nil }
    end
  end
  table.sort(out, function(a, b) return a.m < b.m end)
  return out
end

-- The way to a friend, as they were a moment ago.
function M.toFriend(id)
  local f = cx.whereabouts and cx.whereabouts.one(id)
  if not f then return false, 'Not here any more' end
  if not f.pos then return false, 'Place unknown' end
  if atlas.here() then
    local lat, lon = atlas.toGeo(f.pos.x, f.pos.y, f.pos.z)
    led = true
    return atlas.gps({ lat = lat, lon = lon, name = f.name })
  end
  if not (rawget(_G, 'core_groundMarkers') and core_groundMarkers.setPath) then return false, 'No GPS here' end
  return arrows(core_groundMarkers.setPath, vec3(f.pos.x, f.pos.y, f.pos.z), { clearPathOnReachingTarget = true })
end

-- The way to one of them (id).
wayTo = function(id)
  local rec = state.mine[id]
  local a = rec and rec.at
  if not a then return false, 'Not there any more' end
  if atlas.here() then
    local lat, lon = atlas.toGeo(a.x, a.y, a.z)
    led = true
    return atlas.gps({ lat = lat, lon = lon, name = rec.name })
  end
  if not (rawget(_G, 'core_groundMarkers') and core_groundMarkers.setPath) then return false, 'No GPS here' end
  return arrows(core_groundMarkers.setPath, vec3(a.x, a.y, a.z), { clearPathOnReachingTarget = true })
end

------------------------------------------------------------------------------------------
-- the app's view

local function far(p, pos) return pos and p.x and gap(p, pos) or 0 end
local function round1(v) return math.floor((tonumber(v) or 0) * 10 + 0.5) / 10 end

-- The app the phone opens at, or nil: its home screen. (Once at the end of a road: what it was, and the next one.)
function M.phoneAt()
  if not (state and state.ended) then return nil end
  state.ended = nil
  return not goal() and 'road' or nil
end

function M.view()
  local out = {}
  if not (state and state.mine) then
    local can, why = M.can()
    out.why = not can and why or nil
    local t = cx.saved()
    local c = t and t.areas.career
    if c and c.log and c.mine then out.saved = { km = round1(c.log.km), days = c.log.days, car = (c.mine[c.last or ''] or {}).name } end
    return out
  end
  if cx.clock() - (olderAt or -1e9) > 30 then            -- (a file read: not for every look at the phone)
    olderAt = cx.clock()
    local b = cx.saved(true)
    olderPlayed = b and b.played or nil
  end
  local ago = olderPlayed and math.floor((cx.clock() - olderPlayed) / 60 + 0.5)
  out.before = ago and ago >= 1 and { ago = ago == 1 and '1 minute ago' or ago .. ' minutes ago' } or nil
  local pl = cx.player()
  local pos, g, p, L = pl and pl.pos, goal(), cx.P(), state.log
  out.on, out.how = true, how.name
  out.help = helpView(pos or vec3(0, 0, 0))            -- (first, and by itself: whatever fails below, this is there)
  out.left, out.loan = {}, nil
  try('the cars left behind', function()
    out.left = leftView(pos or vec3(0, 0, 0))
    local s = stranded()
    local loan = s and s.loan and s.loan()
    out.loan = loan and { name = loan.name, d = loan.m and M.kmText(loan.m), deposit = loan.deposit } or nil
  end)
  out.with, out.own = cx.commons.on() or nil, state.own
  out.friends = {}
  for i, f in ipairs(cx.whereabouts and cx.whereabouts.list() or {}) do out.friends[i] = { id = f.id, name = f.name, place = f.place, d = f.m and cx.whereabouts.km(f.m) or nil, far = f.m and f.m >= cx.whereabouts.HERE_M or nil } end
  out.log = { km = round1(L.km), days = L.days, cars = L.cars, fish = p.totals.fish }
  out.looking = atlas.here() and not state.road or nil
  if g then
    -- (on the planet by road, as its GPS plans it: 14 km over the hill were 27 on the road)
    local left = atlas.here() and pos and try('the way there', atlas.left, g, pos) or nil
    out.goal = { name = g.name, d = M.kmText(left or far(g, pos)), road = left and true or nil }
  end
  -- (a lunchbox you haven't opened, near enough to look for it)
  for _, s in ipairs(pos and state.road and state.road.stops or {}) do
    local t = s.tin
    local d = t and not t.open and gap(t, pos)
    if d and d < M.BOX_M then out.box = { d = string.format('%d m', math.max(1, math.floor(d + 0.5))), dir = M.toward(t.x - pos.x, t.y - pos.y, core_camera.getForward()) } end
  end
  -- (the road at its end in numbers, and those before it)
  out.roads = {}
  for i, e in ipairs(state.done or {}) do
    if i == 1 and not g and state.road then out.ended = { name = e.to, line = M.numbers(e) }
    else out.roads[#out.roads + 1] = { name = (e.from and e.from .. ' – ' or '') .. e.to, line = M.numbers(e) } end
  end
  out.stops = {}
  for i, s in ipairs(state.road and state.road.stops or {}) do
    out.stops[i] = { name = s.name, km = s.m and (atlas.here() and not s.sure and 'about ' or '') .. M.kmText(s.m), done = i < state.leg, now = i == state.leg }
  end
  local rec, _, d = nearest(pos or vec3(0, 0, 0))
  if rec and d <= help.CAR_M then
    local fl = cx.area('fluids')
    local lv = fl and fl.read and try('the levels', fl.read, rec.vid) or rec.fluids or {}
    out.car = { name = rec.name, habit = habits.known(rec), d = d >= 12 and M.kmText(d) or nil, km = math.floor(rec.km or 0),
      levels = { { 'Fuel', lv.fuel }, { 'Oil', lv.oil }, { 'Coolant', lv.coolant }, { 'Battery', lv.battery } } }
  end
  local w = cx.area('world')
  local wv = w and w.view and try('the wrecks', w.view)
  out.wrecks = {}
  for i, e in ipairs(wv and wv.seen or {}) do if i <= 6 then out.wrecks[i] = { name = e.name, how = e.how, d = e.m and M.kmText(e.m) } end end
  out.wanted, out.orders = {}, shop.orders()
  for i, w in ipairs(wanted.list()) do out.wanted[i] = { name = w.name, car = w.carName } end
  out.cards = {}
  for i, e in ipairs(try('the cards', stopped_.view, pos) or {}) do out.cards[i] = { i = e.i, n = e.n, text = e.text, open = e.open, d = e.d and M.kmText(e.d) or nil } end
  out.notes = state.notes
  out.cars = try('the cars for sale', carshop.view, pos)
  return out
end

------------------------------------------------------------------------------------------

function M.setup(c)
  cx = c
  c.commons = c.commons or require('beamngFishing/trip/commons')      -- (alone, and in the tests: it does nothing)
  cx.on('beginning', beginning)
  cx.on('stopping', stopping)
  cx.on('stopped', stopped)
  cx.on('older', older)
  cx.on('how', function(h) how = h or how end)          -- (as hard as the player likes, changed on the way)
  cx.on('carOn', function(id, rec)
    by[id] = rec
    tyres.came(id, rec)
    try('how worn it is', carshop.worn, id, rec, true)
  end)
  cx.on('carHanded', function(id, rec) by[id] = rec end)
  cx.on('carOff', function(id)
    by[id] = nil
    tyres.went(id)
  end)
  cx.on('carRebuilt', function(id, rec) if rec then tyres.came(id, rec) try('how worn it is', carshop.worn, id, rec) end end)
  cx.on('found', function(_, thing) if type(thing) == 'table' and thing.model and thing.kind ~= 'part' then line('wreck') end end)
  tins.setup(c, function() return state end, tell)
  wayout.setup(c, { you = you, onFoot = onFoot, nearest = nearest, rec = function(id) return by[id] end, standing = standing, clearOf = clearOf, setDown = setDown, beside = beside, stand = stand, say = tell,
    sit = function(o) sitIn(o) camIn = 0.5 end, stands = function(id) cx.tell(id, "input.event('parkingbrake', 1, 1)") end, air = tyres.levels, aired = function(id, air) tyres.came(id, { tyres = air }) end,
    short = M.short, NEAR_M = help.CAR_M })
  stopped_.setup(c, function() return state end, tins)
  tyres.setup(c, function(id) return by[id] end)
  -- (on the planet by latitude and longitude: its origin moves)
  radio.setup(c, function() return by end, function() local g = state and goal() return g and g.name end, function(x, y, z)
    if not atlas.here() then return x, y end
    local lat, lon = atlas.toGeo(x, y, z)
    if not lat then return x, y end
    return lon * 111320 * math.cos(math.rad(lat)), lat * 111320
  end)
  till.setup(c, M.pumps, function() return how and how.prices or 1 end)
  -- what you're looking for, the catalogue, the parts for money
  local function now() return state and state.mine and state or nil, how end
  wanted.setup(now, function(list) c.emit('wanted', list) c.touch() end, function() return state and state.log and state.log.km or 0 end)
  local stalls = require('beamngFishing/stalls')
  local function dist(p)
    local pl = cx.player()
    if not (pl and pl.pos) then return nil end
    if p.x then return gap(p, pl.pos) end
    return atlas.here() and p.lat and try('the way there', atlas.left, p, pl.pos) or nil      -- (the planet's next stop: a point on the globe till you're near; nil: nobody knows yet)
  end
  local api = { pay = M.pay, km = M.kmText, short = M.short, say = function(text) tell(text, 7) end, day = function() return cx.commons.day() or market.state(cx.P()).day end,
    nameOf = function(model) return (book.title((core_vehicles.getModel(model) or {}).model, model)) end,
    places = function() return { stops = state.road and state.road.stops, leg = state.leg, markets = stalls.sites(), dist = dist } end,
    market = function(pos) return stalls.nearest(pos) end, site = function(id) for _, s in ipairs(stalls.sites()) do if s.id == id then return s end end end,
    stand = function(site) return stalls.dropPoint(site, 1) end }
  book.setup(c, now, api)
  shop.setup(c, now, api)
  -- (cars for money: the places a map has for them, and what this road can do)
  api.pumps, api.goal, api.standing, api.fits = M.pumps, function() return state and state.mine and goal() or nil end, standing, spots.carFits
  api.free = function(p) local w = cx.area('world') return not (w and w.free) or w.free(p, M.WRECK_M) end
  api.markets = function()
    local l = {}
    for _, s in ipairs(stalls.sites()) do
      local p = stalls.gamePos(s)
      if p then l[#l + 1] = { id = 'market:' .. s.id, name = s.name or 'The market', x = p.x, y = p.y, z = not s.lat and p.z or nil } end
    end
    return l
  end
  api.dealers = function()
    local l = {}
    local pl = cx.player()
    if atlas.here() then
      for _, d in ipairs(try('the dealers', atlas.dealers, pl and pl.pos) or {}) do
        local x, y = atlas.toGame(d.lat, d.lon, 0)
        if x then l[#l + 1] = { id = d.id, name = d.name, x = x, y = y, dealer = true } end
      end
      return l
    end
    try('the dealers', function()
      for _, f in ipairs((freeroam_facilities and freeroam_facilities.getFacilities(level()) or {}).dealerships or {}) do
        local p = freeroam_facilities.getAverageDoorPositionForFacility(f)
        if p then l[#l + 1] = { id = 'dealer:' .. f.id, name = named(f.name), x = p.x, y = p.y, z = p.z, dealer = true } end
      end
    end)
    return l
  end
  api.side = function()                                  -- (whose cars one meets there: the globe's own, else the map's)
    local pl = cx.player()
    local _, lon = nil, nil
    if atlas.here() and pl then _, lon = atlas.toGeo(pl.pos.x, pl.pos.y, pl.pos.z) end
    return lon and require('beamngFishing/trip/wrecks').side(lon) or nil
  end
  api.way = function(p, name)
    if atlas.here() then
      local lat, lon = atlas.toGeo(p.x, p.y, p.z or 0)
      led = true
      return atlas.gps({ lat = lat, lon = lon, name = name })
    end
    if not (rawget(_G, 'core_groundMarkers') and core_groundMarkers.setPath) then return false, 'No signs here' end
    return arrows(core_groundMarkers.setPath, vec3(p.x, p.y, p.z), { clearPathOnReachingTarget = true })
  end
  api.book = function(rec)                               -- (its catalogue lies in it, if there's none for that model yet)
    if shop.dev.hasBook(rec.model) then return end
    local p = cx.P()
    p.cars = type(p.cars) == 'table' and p.cars or {}
    local b = p.cars[rec.id] or { name = rec.name, things = {} }
    p.cars[rec.id], b.things = b, b.things or {}
    b.things[#b.things + 1] = { kind = 'gear', rec = { kind = 'camp', id = book.KIND, model = rec.model } }
  end
  carshop.setup(c, now, api)
  -- (a wanted part in your hands, off a wreck or off the ground, or on your car: off the list)
  local function got(rec, as)
    local line = type(rec) == 'table' and rec.kind ~= 'fish' and wanted.got(rec, as)
    if line then tell(line, 7) end
  end
  c.on('found', function(_, thing) got(thing, 'found') end)
  c.on('unitOff', function(id, _, part) if not (by[id] and by[id].owner == 'you') then got(part, 'found') end end)
  c.on('unitOn', function(id, _, part) if by[id] and by[id].owner == 'you' then got(part, 'fitted') end end)
end

-- (tests, and the shut keys' answer)
M.dev = { wayout = wayout, shut = function(a) if not (doors.RESET[a] and wayout.key()) then doors.pressed(a) end end, doors = doors, state = function() return state, how, before end, recs = function() return by end, places = M.places,
  pumps = M.pumps, plan = planRoad, towPlan = function() return towPlan() end, tow = M.tow, setDown = setDown, hangsOn = M.hangsOn, say = tell, tins = tins,
  unit = function() return stopped_.put(state, vec3(you():getPosition())) end, tyres = tyres, radio = radio, trouble = trouble,
  ui = function(...) return M.ui(...) end, only = function(model, config, name) M.only = model and { model = model, config = config, name = name or model } or nil end }

return M
