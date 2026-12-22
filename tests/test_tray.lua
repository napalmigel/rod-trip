-- tray.lua: the cooler's tackle tray: small things only, each in its cells, bait onto its pack, out again, and more in
-- it than the cooler itself takes in a car.
require('stubs')
local h = require('helpers')
local profile = require('beamngFishing/profile')
local grids = require('beamngFishing/grids')
local tray = require('beamngFishing/tray')
local T = {}

local function rec(p, kind, id, n)
  local r = profile.record(p, kind, id, n)
  return { kind = 'gear', rec = r }
end

function T.smallThingsOnly()
  local p = profile.normalize(profile.new())
  h.eq(tray.put(p, rec(p, 'bait', 'worm', 10), 0.2), true)
  h.eq(tray.put(p, rec(p, 'camp', 'lantern'), 0.8), true)
  h.eq(tray.put(p, rec(p, 'camp', 'boat'), 9), false, 'no boat in a tray')
  h.eq(tray.put(p, rec(p, 'rod', 'carbon'), 0.3), false, 'nor a rod')
  h.near(tray.kg(p), 1.0, 1e-9)
end

function T.moreThanTheCoolerTakes()
  local p, n = profile.normalize(profile.new()), 0
  while n < 100 and tray.put(p, rec(p, 'camp', 'lantern'), 0.8) do n = n + 1 end
  local w, d = grids.cells({ kind = 'cooler' })
  assert(n * 2 > w * d, 'cells of things in it: ' .. n * 2)
  h.eq(n * 2, tray.COLS[1] * tray.ROWS, 'full is full')
end

function T.baitOntoItsPackAndOut()
  local p = profile.normalize(profile.new())
  tray.put(p, rec(p, 'bait', 'worm', 10), 0.2, { x = 3, y = 1 })
  tray.put(p, rec(p, 'bait', 'worm', 5), 0.2)
  h.eq(#p.tray.things, 1)
  h.eq(p.tray.things[1].rec.count, 15)
  h.eq(p.tray.things[1].slot.x, 3, 'where it was put')
  h.eq(tray.shift(p, 1, { x = 5, y = 1 }), true)
  h.eq(p.tray.things[1].slot.x, 5)
  local lying = #p.dropped
  local t = tray.take(p, 1)
  h.eq(t.rec.count, 15)
  h.eq(#p.dropped, lying + 1, 'in the world again')
  h.eq(#p.tray.things, 0)
end

function T.weighsAndSurvivesASave()
  local p = profile.normalize(profile.new())
  local empty = profile.boxMass(p, 'cooler')
  tray.put(p, rec(p, 'camp', 'lantern'), 0.8)
  h.near(profile.boxMass(p, 'cooler'), empty + 0.8, 1e-9)
  p.tray.things[2] = { kind = 'gear', rec = { kind = 'rod', id = 'carbon' } }
  p.tray.things[3] = 'junk'
  profile.normalize(p)
  h.eq(#p.tray.things, 1, 'only what belongs there')
  assert(p.tray.things[1].slot, 'in its cells')
end

return T
