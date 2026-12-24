-- trip/atlas.lua: a trip's stops from the towns of the globe, and its points kept in latitude and longitude.
require('stubs')
local h = require('helpers')
local atlas = require('beamngFishing/trip/atlas')
local T = {}

function T.distances()
  local d, w = atlas.way({ lat = 41, lon = -122 }, { lat = 41.1, lon = -122 })
  h.near(d, 11119, 5) h.near(w, 0, 1e-6)
  d, w = atlas.way({ lat = 0, lon = 0 }, { lat = 0, lon = 0.1 })
  h.near(d, 11119, 5) h.near(w, 90, 1e-6)
end

-- a country of villages about every 5 km
local function country()
  local t = {}
  for i = -8, 8 do for k = -8, 8 do
    t[#t + 1] = { name = 'V' .. i .. ',' .. k, lat = 41 + i * 0.045 + 0.01 * math.sin(k * 3), lon = -122 + k * 0.06, class = (i + k) % 5 == 0 and 'town' or 'village', population = 800 }
  end end
  t[#t + 1] = { name = '', lat = 41.05, lon = -122, class = 'village' }
  t[#t + 1] = { name = 'A district', lat = 41.05, lon = -122.05, class = '' }
  return t
end

function T.aRoadOfTowns()
  local dice = require('beamngFishing/trip/career').dice
  for seed = 1, 60 do
    local r = atlas.chain({ lat = 41, lon = -122, name = 'V0,0' }, country(), 4, dice(seed))
    h.eq(#r.stops, 4)
    local seen, at = { ['V0,0'] = true }, r.start
    for _, s in ipairs(r.stops) do
      assert(not seen[s.name], 'twice') seen[s.name] = true
      assert(s.name ~= '' and s.name ~= 'A district')
      local d = atlas.way(at, s) / 1000
      assert(d > 3 and d < 20, s.name .. ' ' .. d .. ' km') at = s
    end
    assert(atlas.way(r.start, r.stops[4]) > 12000, 'it leads away: ' .. atlas.way(r.start, r.stops[4]))
  end
  h.eq(atlas.chain({ lat = 41, lon = -122 }, {}, 3, function() return 0.5 end), nil)
  h.eq(#atlas.chain({ lat = 41, lon = -122 }, { { name = 'Only', lat = 41.06, lon = -122, class = 'hamlet' } }, 3, function() return 0.5 end).stops, 1)
end

function T.theShore()
  h.eq(atlas.shore({ { name = 'City Park', category = 'park' }, { name = 'Lake Siskiyou Marina', category = 'marina' }, { name = 'Camp', category = 'campground' } }).name, 'Lake Siskiyou Marina')
  h.eq(atlas.shore({ { name = 'Riverside', category = 'park' } }).name, 'Riverside') h.eq(atlas.shore({ { name = 'City Park', category = 'park' } }), nil) h.eq(atlas.shore(nil), nil)
end

function T.everyPointIsCarried()
  local s = { road = { start = { x = 1, y = 1, z = 1 }, stops = { { x = 2, y = 2, z = 2, tin = { x = 3, y = 3, z = 3 } }, { lat = 5, lon = 5 } } }, units = { { x = 4, y = 4, z = 4, case = { x = 5, y = 5, z = 5 } }, { x = 6, y = 6, z = 6 } },
    lying = { { x = 7, y = 7, z = 7 } }, me = { x = 8, y = 8, z = 8 }, mine = { a = { at = { x = 9, y = 9, z = 9 } }, b = {} } }
  h.eq(#atlas.points(s), 10)
  atlas.moved(s, function(x, y, z) return x + 100, y, z end)
  h.eq(s.me.x, 108) h.eq(s.units[1].case.x, 105) h.eq(s.mine.a.at.x, 109) h.eq(s.road.stops[2].x, nil)
  atlas.pack(s, function(x, y, z) return x / 1000, y / 1000, z end)
  h.eq(s.me.lat, 0.108) h.eq(s.road.stops[1].tin.lon, 0.003) h.eq(s.road.stops[2].lat, 5, 'a stop never seen keeps its own')
  atlas.unpack(s, function(lat, lon, z) return lat * 1000 - 50, lon * 1000, z end)
  h.near(s.me.x, 58, 1e-9) h.near(s.road.stops[2].x, 4950, 1e-9)
  h.eq(#atlas.points({}), 0)
end

return T
