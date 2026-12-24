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
      assert(s.name ~= '')
      assert(s.m > 2500 and s.m < 12500, s.name .. ' ' .. s.m .. ' m') at = s
    end
    assert(atlas.way(r.start, r.stops[4]) > 9000, 'it leads away: ' .. atlas.way(r.start, r.stops[4]))
  end
  h.eq(atlas.chain({ lat = 41, lon = -122 }, {}, 3, function() return 0.5 end), nil)
  h.eq(#atlas.chain({ lat = 41, lon = -122 }, { { name = 'Only', lat = 41.06, lon = -122, class = 'hamlet' } }, 3, function() return 0.5 end).stops, 1)
end

------------------------------------------------------------------------------------------
-- asked for, way by way. A make-believe planet: roads 1.4 times the crow's way; more where `why(a, b)` says so

local START = { lat = 41, lon = -122, name = 'V0,0' }
local function asker(why, log)
  return function(points, back)
    if log then log[#log + 1] = #points - 1 end
    local out = {}
    for i = 2, #points do
      local a, b = points[i - 1], points[i]
      local leg = { m = 1.4 * atlas.way(a, b), lat = b.lat + 0.001, lon = b.lon, off = 111 }
      local w = why and why(a, b)
      if w == 'none' then return back(false) end
      for k, v in pairs(w or {}) do leg[k] = v end
      out[#out + 1] = leg
    end
    back(out)
  end
end
local function plan(places, ask, legs, seed)
  local got, no
  atlas.plan(START, places, legs or 4, require('beamngFishing/trip/career').dice(seed or 1), ask, function(road, w) got, no = road, w end)
  return got, no
end

function T.everyLegIsTheRoadsOwn()
  for seed = 1, 40 do
    local log = {}
    local r = plan(country(), asker(nil, log), 4, seed)
    h.eq(#r.stops, 4)
    local sum = 0
    for _, s in ipairs(r.stops) do assert(s.sure and s.m > 2500 and s.m < 12500, s.m) sum = sum + s.m end
    h.near(sum, r.m, 1)
    assert(#log <= atlas.ASKS, #log)
  end
end

function T.noFerryNoIslandNoWayRound()
  -- (everything west of the start is over the water: a ferry, no road at all, or 40 km round the bay)
  for _, w in ipairs({ { ferry = true }, 'none', { m = 40000 }, { off = 900 } }) do
    for seed = 1, 25 do
      local r = plan(country(), asker(function(a, b) return (a.lon < -122.02) ~= (b.lon < -122.02) and w or nil end), 4, seed)
      assert(r and #r.stops >= 1)
      for _, s in ipairs(r.stops) do assert(s.lon >= -122.02, s.name .. ' is over the water') assert(s.sure) end
    end
  end
end

function T.anEmptyCountryHasALongLegAndSaysSo()
  local far = { { name = 'Lone', lat = 41.3, lon = -122, class = 'hamlet' }, { name = 'Farther', lat = 41.62, lon = -122, class = 'town' } }
  local r = plan(far, asker())
  h.eq(r.stops[1].name, 'Lone') h.near(r.stops[1].m, 1.4 * 33358, 20) assert(r.stops[1].sure)
  h.eq(#r.stops, 1, 'two of those are too much for a road')
  local none, why = plan({}, asker())
  assert(none == nil and why:find('No towns'))
  -- a village near it and a town: the village
  far[3] = { name = 'Near', lat = 41.04, lon = -122, class = 'village' }
  h.eq(plan(far, asker()).stops[1].name, 'Near')
end

function T.nobodyAnswers()
  local r = plan(country(), function(_, back) back(nil) end)
  h.eq(#r.stops, 4)
  for _, s in ipairs(r.stops) do assert(not s.sure and s.m > 2000 and s.m < 13000) end
end

function T.theStopIsWhereTheRoadEnds()
  local places = country()
  local r = plan(places, asker())
  local by = {}
  for _, p in ipairs(places) do by[p.name] = p end
  for _, s in ipairs(r.stops) do h.near(s.lat, by[s.name].lat + 0.001, 1e-9) end
end

function T.nowhereToGoIsSaid()
  local r, why = plan(country(), asker(function() return 'none' end))
  -- (seven ways asked for and none there: one place is named all the same, not as a sure one)
  assert(r == nil and why or #r.stops == 1 and not r.stops[1].sure)
end

-- (the shape of a real answer: Portree over Raasay to Ose, 24 December 2026, its numbers rounded)
local function answer(more)
  local r = { dist = 9000, dur = 900, points = { { 57.40, -6.20 }, { 57.38, -6.20 }, { 57.36, -6.20 }, { 57.36, -6.16 }, { 57.36, -6.12 } }, legs = { { 4450, 400 }, { 4800, 500 } },
    steps = { { leg = 1, type = 'depart', distance = 4450, duration = 400 }, { leg = 1, type = 'arrive', distance = 0, duration = 0 }, { leg = 2, type = 'depart', distance = 4800, duration = 500 } } }
  for k, v in pairs(more or {}) do r[k] = v end
  return r
end
local THREE = { { lat = 57.40, lon = -6.20 }, { lat = 57.36, lon = -6.201 }, { lat = 57.361, lon = -6.12 } }

function T.whatTheGpsSays()
  local l = atlas.read(answer(), THREE)
  h.eq(#l, 2) h.eq(l[1].m, 4450) h.eq(l[2].m, 4800) h.eq(l[1].ferry, nil) h.eq(l[2].ferry, nil)
  h.near(l[1].off, 60, 2) h.near(l[1].lat, 57.36, 1e-6) h.near(l[1].lon, -6.20, 1e-6) h.near(l[2].off, 111, 2)
  -- one leg: there are no legs in it, the whole is it
  l = atlas.read(answer({ legs = {} }), { THREE[1], THREE[3] })
  h.eq(#l, 1) h.eq(l[1].m, 9000)
end

function T.aFerryIsSeenByItsStep()
  local steps = { { leg = 1, type = 'depart' }, { leg = 2, type = 'turn' }, { leg = 2, type = 'notification', distance = 5187, duration = 1500 }, { leg = 2, type = 'notification' } }
  local l = atlas.read(answer({ steps = steps }), THREE)
  h.eq(l[1].ferry, nil) h.eq(l[2].ferry, true)
  assert(not atlas.drivable(l[2], 5000) and atlas.drivable(l[1], 4400))
  -- a planner that says nothing of its steps: by how long it takes
  l = atlas.read({ dist = 26000, dur = 9000, points = answer().points }, { THREE[1], THREE[3] })
  h.eq(l[1].ferry, true)
end

function T.aStopIsWhereItsLegEndsNotWhereTheRoadComesByAgain()
  -- (the way on passes the village once more, nearer to its middle, on the other carriageway)
  local a, b, c = { lat = 57.40, lon = -6.20 }, { lat = 57.38, lon = -6.1990 }, { lat = 57.40, lon = -6.198 }
  local r = { dist = 4447, dur = 400, legs = { { 2224, 200 }, { 2223, 200 } }, steps = {}, points = { { 57.40, -6.20 }, { 57.39, -6.20 }, { 57.38, -6.20 }, { 57.3801, -6.1992 }, { 57.39, -6.1991 }, { 57.40, -6.198 } } }
  local l = atlas.read(r, { a, b, c })
  h.near(l[1].lat, 57.38, 0.0006) h.near(l[1].off, 60, 45) h.near(l[2].lat, 57.40, 0.0006)
end

function T.whereNoRoadGoes()
  local l = atlas.read(answer({ legs = {} }), { THREE[1], { lat = 57.8, lon = -8.5 } })
  assert(l[1].off > 100000) assert(not atlas.drivable(l[1], 150000))
end

function T.noAnswerIsNoAnswer()
  h.eq(atlas.read(nil, THREE), nil) h.eq(atlas.read({}, THREE), nil) h.eq(atlas.read({ error = 'offline', points = {} }, THREE), nil) h.eq(atlas.read(answer({ legs = {} }), THREE), nil)
end

function T.aVillageAtTheEndOfItsRoadIsTheLastStop()
  -- (V-names at an odd k lie at the end of a road of their own: one drives back 3 km from there)
  local function dead(p) local k = p.name:match(',(-?%d+)$') return k and tonumber(k) % 2 ~= 0 end
  local ends = 0
  for seed = 1, 30 do
    local r = plan(country(), function(points, back)
      local out = {}
      for i = 2, #points do
        local a, b = points[i - 1], points[i]
        local line = { { a.lat, a.lon }, { b.lat - 0.03, b.lon }, { b.lat, b.lon } }
        if dead(a) then table.insert(line, 2, { a.lat - 0.03, a.lon }) end
        out[#out + 1] = { m = 1.4 * atlas.way(a, b), off = 0, lat = b.lat, lon = b.lon, line = line }
      end
      back(out)
    end, 4, seed)
    for i, s in ipairs(r.stops) do if i < #r.stops and dead(s) then ends = ends + 1 end end
  end
  assert(ends <= 12, ends .. ' of 90 stops on the way at the end of a road')
end

function T.drivenBack()
  local into = { { 57.00, -6 }, { 57.02, -6 }, { 57.04, -6 } }
  h.near(atlas.back(into, { { 57.04, -6 }, { 57.03, -6 }, { 57.01, -6 }, { 57.01, -6.1 } }), 3336, 5)
  h.eq(atlas.back(into, { { 57.04, -6 }, { 57.04, -6.05 } }), 0)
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
