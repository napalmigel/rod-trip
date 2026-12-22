-- The spot log (spots.lua): distances and directions, pinning and the tackle box's view.
local spots = require('beamngFishing/spots')
local h = require('helpers')
local T = {}

function T.distanceAndBearing()
  h.near(spots.distance(45, 9, 46, 9), 111195, 50, 'a degree of latitude')
  h.near(spots.distance(0, 0, 0, 1), 111195, 50, 'a degree of longitude on the equator')
  h.near(spots.distance(60, 10, 60, 11), 111195 * 0.5, 100, 'half that at 60°')
  h.near(spots.bearing(45, 9, 46, 9), 0, 1e-6, 'north')
  h.near(spots.bearing(0, 0, 0, 1), 90, 1e-6, 'east')
  h.near(spots.bearing(45, 9, 44, 9), 180, 1e-6, 'south')
  h.near(spots.bearing(0, 1, 0, 0), 270, 1e-6, 'west')
  h.eq(spots.compass(0), 'N')
  h.eq(spots.compass(44), 'NE')
  h.eq(spots.compass(200), 'S')
  h.eq(spots.compass(350), 'N')
  h.near(spots.heading(1, 0), 90, 1e-9, 'facing +x on a level: east')
  h.near(spots.heading(0, -1), 180, 1e-9, 'facing -y: south')
  h.near(spots.heading(1, 0, 1, 0), 0, 1e-9, 'facing the way north lies')
  h.near(spots.heading(0, 1, 1, 0), 270, 1e-9, 'north to the right: facing west')
end

function T.onALevel()
  local d, b = spots.locate({ level = 'italy', x = 0, y = 0 }, { level = 'italy', x = 30, y = 40 })
  h.near(d, 50, 1e-9, 'distance')
  h.near(b, math.deg(math.atan2(30, 40)), 1e-9, 'bearing from +y')
  h.eq(spots.locate({ level = 'italy', x = 0, y = 0 }, { level = 'utah', x = 1, y = 1 }), nil, 'another level')
  h.eq(spots.locate({ level = 'italy', x = 0, y = 0 }, { lat = 45, lon = 9 }), nil, 'Earth\'s spot on a stock level')
end

function T.texts()
  h.eq(spots.distText(322), '320 m')
  h.eq(spots.distText(4230), '4.2 km')
  h.eq(spots.distText(250000), '250 km')
  h.eq(spots.distText(100, true), '330 ft')
  h.eq(spots.distText(4230, true), '2.6 mi')
  h.eq(spots.ago(20), 'just now')
  h.eq(spots.ago(600), '10 min ago')
  h.eq(spots.ago(3 * 3600 + 5), '3 h ago')
  h.eq(spots.ago(86400 + 10), 'yesterday')
  h.eq(spots.ago(5 * 86400), '5 days ago')
end

function T.pinUnpinAndRepair()
  local p = { spots = { { id = 'x' }, { id = 3, lat = 1, lon = 2 }, 'junk' }, spotSeq = 'bad' }
  h.eq(#spots.pins(p), 1, 'what can\'t be found again is dropped')
  h.eq(p.spotSeq, 3, 'the sequence repaired: past the ids there')
  h.eq(spots.pin(p, { lat = 10, lon = 10 }, 1).id, 4, 'a new id')
  local p2 = {}
  local a = spots.pin(p2, { name = 'Weir pool', lat = 45, lon = 9 }, 100)
  h.eq(a.id, 1, 'first pin')
  local none, why, same = spots.pin(p2, { name = 'again', lat = 45.00005, lon = 9 }, 101)
  h.eq(none, nil, 'six metres off: the same spot')
  h.eq(why, 'Already pinned')
  h.eq(same, a, 'that one')
  h.eq(spots.pin(p2, { name = 'nowhere' }, 1), nil, 'no location')
  for i = 1, spots.MAX_PINS + 3 do spots.pin(p2, { lat = 40 + i * 0.01, lon = 9 }, 200 + i) end
  h.eq(#p2.spots, spots.MAX_PINS, 'at most MAX_PINS')
  h.eq(spots.find(p2, 1), nil, 'the oldest let go')
  local newest = p2.spots[1]
  h.eq(spots.unpin(p2, newest.id), true, 'unpinned')
  h.eq(spots.unpin(p2, newest.id), false, 'not twice')
end

function T.viewWithDistancesAndArrows()
  local p = { recent = {
    { id = 'carp', name = 'Common carp', kg = 4.2, time = 1000, place = 'Castella', lat = 45.001, lon = 9 },
    { id = 'boot', name = 'Old boot', kg = 0.7, junk = true, time = 900 },          -- (an old record: no location)
    { id = 'perch', name = 'European perch', kg = 0.3, time = 800, level = 'italy', x = 10, y = 0 },
  } }
  spots.pin(p, spots.fromCatch(p.recent[1], function(kg) return kg .. ' kg' end), 1000)
  local here = { lat = 45, lon = 9 }
  local v = spots.view(p, here, { now = 1600, heading = 90, weight = function(kg) return kg .. ' kg' end })
  h.eq(#v.pinned, 1, 'one pinned')
  local pin = v.pinned[1]
  h.eq(pin.name, 'Castella', 'named after the place')
  h.eq(pin.what, 'Common carp, 4.2 kg', 'what was caught there')
  h.eq(pin.dist, '110 m', 'how far')
  h.eq(pin.dir, 'N', 'which way')
  h.eq(pin.rel, 270, 'facing east, north is to the left')
  h.eq(pin.ago, '10 min ago')
  h.eq(pin.gps, true, 'the GPS can take it there')
  h.eq(#v.recent, 3, 'every recent catch')
  h.eq(v.recent[1].pinned, true, 'the carp\'s spot is pinned')
  h.eq(v.recent[1].detail, '4.2 kg')
  h.eq(v.recent[2].canPin, false, 'no location: nothing to pin')
  h.eq(v.recent[2].detail, nil, 'junk has no weight shown')
  h.eq(v.recent[3].dist, nil, 'a stock level\'s spot, seen from BeamNG.Earth')
  local onLevel = spots.view(p, { level = 'italy', x = 0, y = 0 }, { now = 1600 })
  h.eq(onLevel.recent[3].dist, '10 m', 'on its own level')
  h.eq(onLevel.recent[3].dir, 'E')
  h.eq(spots.view(p, nil, {}).pinned[1].dist, nil, 'nowhere known: no distance')
end

return T
