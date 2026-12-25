-- A saved road and a fisher's purse in a few words (trip/brief.lua), for the start window.
require('stubs')
local h = require('helpers')
local brief = require('beamngFishing/trip/brief')
local T = {}

local function facts(b) local o = {} for _, f in ipairs(b.facts) do o[f.what] = f.is end return o end

function T.aRoadOnThePlanet()
  -- (x and y are of a world whose origin was elsewhere: only the globe counts)
  local t = { areas = { career = { leg = 1, last = 'a', log = { days = 1, km = 2.44 }, mine = { a = { name = 'Bruckell Moonhawk', at = { lat = 38.94, lon = -119.977 } } }, me = { x = 90000, y = 5, lat = 38.94, lon = -119.977 },
    road = { start = { name = 'South Lake Tahoe', x = 0, y = 0, lat = 38.9399, lon = -119.9772 }, stops = { { name = 'Stateline', lat = 38.9649, lon = -119.9397 }, { name = 'Far', lat = 40, lon = -119 } } } } } }
  local b = brief.road(t)
  h.eq(b.title, 'Your road, near South Lake Tahoe')
  h.eq(facts(b)['Next stop'], 'Stateline, ~5.7 km') h.eq(facts(b).Driven, '2.4 km') h.eq(facts(b).Day, '1')
  t.areas.career.me = nil h.eq(brief.road(t).title, 'Your road, near South Lake Tahoe', 'by the car')
  t.areas.career.road = nil b = brief.road(t) h.eq(b.title, 'Your road') h.eq(facts(b)['Next stop'], nil, 'no road known there yet')
end

function T.whatIsMissingIsLeftOut()
  for _, t in ipairs({ {}, { areas = {} }, { areas = { career = { log = {}, mine = {}, road = { stops = {} }, leg = 1 } } } }) do
    local b = brief.road(t)
    h.eq(b.title, 'Your road') h.eq(facts(b)['Next stop'], nil) h.eq(facts(b).Car, nil)
  end
  -- the road is at its end
  h.eq(facts(brief.road({ areas = { career = { leg = 2, log = {}, road = { stops = { { name = 'A' } } } } } }))['Next stop'], 'None · end of the road')
end

function T.justFishing()
  local f = facts(brief.fishing({ money = 240.7, totals = { fish = 12 }, recent = { { name = 'Old boot', junk = true }, { name = 'Pike', place = 'Annecy, Auvergne, France' } } }))
  h.eq(f.Money, '$240') h.eq(f.Caught, '12 fish') h.eq(f['Last fish'], 'Pike') h.eq(f['Last water'], 'Annecy')
  h.eq(#brief.fishing({}).facts, 2, 'nothing caught yet')
end

return T
