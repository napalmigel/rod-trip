-- phone.lua: the bites in words, what feeds and what it likes, and its view of the markets.
require('stubs')
local phone = require('beamngFishing/phone')
local species = require('beamngFishing/species')
local profile = require('beamngFishing/profile')
local goals = require('beamngFishing/goals')
local h = require('helpers')
local T = {}

function T.bitesInWords()
  local slow, a = phone.biteWord(0.7)
  local good, b = phone.biteWord(1.3)
  local fire, c = phone.biteWord(2.2)
  h.eq(slow, 'Slow')
  h.eq(good, 'Good')
  h.eq(fire, 'Excellent')
  assert(a < b and b < c and a >= 0 and c <= 1, 'the meter follows')
  h.eq(phone.nextTurn(nil), nil, 'no clock, no word')
  for hour = 0, 23.5, 0.5 do assert(#phone.nextTurn(hour) > 0, 'a word for ' .. hour) end
end

function T.theDayHourByHour()
  local day = phone.day({ kind = 'lake', depth = 4 })
  h.eq(#day, 24, 'every hour')
  assert(day[7] > day[13], '06:00 beats 12:00')
  assert(day[20] > day[1], 'dusk beats midnight')
  for _, v in ipairs(day) do assert(v >= 0 and v <= 1, 'a share') end
end

function T.whatFeedsNow()
  local list = phone.feeding({ kind = 'lake', depth = 4, hour = 12 }, { roach = { count = 1 } })
  assert(#list > 2 and #list <= phone.SHOW_BITES, 'a short list')
  for i, e in ipairs(list) do
    assert(not species.byId[e.id].junk, 'no boots')
    h.eq(e.known, e.id == 'roach', e.id .. ' known only once caught')
    if i > 1 then assert(e.share <= list[i - 1].share, 'the likeliest first') end
  end
  h.eq(#phone.feeding({ kind = 'lake', depth = 0, hour = 12 }, {}), 0, 'nothing in no water')
end

function T.favouriteBait()
  local some = 0
  for _, s in ipairs(species.LIST) do
    local f = phone.favourite(s.id)
    if f then some = some + 1 end
    assert(f == nil or type(f) == 'string', 'a name')
  end
  assert(some > 5, 'most kinds have one')
end

-- Its view with everything of core.lua's stood in for: the markets by distance, priced; the way there.
local function cx(p, more)
  local near = { id = 'a', name = 'Near', label = 'Fish stall' }
  local far = { id = 'b', name = 'Far', label = 'Seafood' }
  local c = { P = function() return p end, player = function() return { walking = true, pos = vec3(0, 0, 0) } end,
    hour = function() return 12 end, air = function() return 18.4 end, earth = function() return nil end,
    probe = function(x) if x > 5 then return { depth = 3, kind = 'lake' } end end,
    orders = function(s) return s == near and { { species = 'roach', name = 'Roach', count = 2, grade = 'Good', mult = 1.3 } } or {}, { 1 } end,
    at = function() return nil end,
    send = function() end, dist = function(m) return math.floor(m) .. ' m' end,
    sites = function() return { { site = far, pos = vec3(0, -900, 0) }, { site = near, pos = vec3(200, 0, 0) } } end,
    quote = function(s) return s == near and 40 or 55, 3, s == near and 1 or 0 end }
  for k, v in pairs(more or {}) do c[k] = v end
  return c
end

function T.itsView()
  local p = profile.new()
  p.journal = { roach = { count = 1, bestKg = 0.3 } }
  phone.setup(cx(p))
  local v = phone.view('market')
  h.eq(v.app, 'market')
  h.eq(v.markets[1].name, 'Near', 'the nearest first')
  h.eq(v.markets[1].where, '200 m E')
  h.eq(v.markets[2].where, '900 m S')
  h.eq(v.markets[1].worth, 40)
  h.eq(v.markets[1].orders[1].got, 1, 'one of the two brought already')
  h.eq(v.markets[1].gps, false, 'no GPS off BeamNG.Earth')
  h.eq(v.bites.kind, 'lake', 'the water within reach')
  h.eq(v.bites.temp, 18)
  assert(#v.bites.feeding > 0 and #v.bites.day == 24, 'what bites, and when')
  h.eq(#v.goals, #goals.LIST, 'every goal')
  local ok, why = phone.gps('a')
  h.eq(ok, false)
  assert(#why > 5, 'and why')
  core_groundMarkers = { setPath = function(at) h.eq(at.x, 200) end }
  ok, why = phone.gps('a')
  h.eq(ok, true, 'the game\'s own signs on a stock map') h.eq(why, 'Near')
  core_groundMarkers = nil
end

function T.awayFromWater()
  phone.setup(cx(profile.new(), { probe = function() return nil end }))
  local v = phone.view()
  h.eq(v.bites.feeding, nil, 'no water: nothing told')
  assert(v.bites.turn, 'but the clock still says when')
end

-- Told afresh every few seconds while it's open.
function T.keptFresh()
  local sent = 0
  phone.setup(cx(profile.new(), { send = function() sent = sent + 1 end }))
  phone.opened()
  for _ = 1, 10 do phone.update(phone.VIEW_EVERY_S / 4) end
  h.eq(sent, 2)
end

return T
