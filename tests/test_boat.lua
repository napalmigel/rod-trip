-- boat.lua's rules: the surface's slope and following it over a seam, the way out and the way in, the towed line, a
-- fish's pull, the places on the deck.
require('stubs')
local h = require('helpers')
local boat = require('beamngFishing/boat')
local T = {}

-- a shore along x: land for y < 0, the bottom falling 0.2 m a metre out from it
local function shore(_, y) return y > 0 and y * 0.2 or 0 end

function T.planeIsLevelOnLevelWater()
  local x, y, z = boat.plane(5, 5, 5, 1.2)
  h.near(x, 0, 1e-9) h.near(y, 0, 1e-9) h.near(z, 1, 1e-9)
  x, y, z = boat.plane(5, 5.12, 5, 1.2)                 -- (rising 10 % to the east: its up leans west)
  assert(x < 0 and math.abs(y) < 1e-9 and z > 0.99, 'leans down the slope')
end

function T.followsASeamSmoothlyAndATeleportAtOnce()
  local s = boat.follow({}, 10, 0, 0, 0.016)
  h.eq(s.z, 10, 'new: at once')
  boat.follow(s, 10.5, 0, 0, 0.016)
  assert(s.z > 10 and s.z < 10.05, 'a seam is no jolt: ' .. s.z)
  for _ = 1, 300 do boat.follow(s, 10.5, 0, 0, 0.016) end
  h.near(s.z, 10.5, 1e-3, 'there in the end')
  boat.follow(s, 40, 0, 0, 0.016)
  h.eq(s.z, 40, 'another place: at once')
end

function T.stepsOutOnlyWhereYouCanStand()
  local at = boat.wayOut(0, 4, 0, 1, shore)
  assert(at and shore(at.x, at.y) <= boat.WADE_M, 'onto the shallows')
  h.eq(boat.wayOut(0, 30, 0, -1, shore), nil, 'not in deep water')
end

function T.launchesWithRoomForItsStern()
  local at = boat.launchAt(0, -1, 0, 1, shore)
  assert(at and shore(at.x, at.y) >= boat.LAUNCH_DEPTH, 'in water deep enough')
  assert(at.fy > 0, 'its bow out from the bank')
  h.eq(boat.launchAt(0, -20, 0, 1, shore), nil, 'too far from the water')
end

function T.trollsOnlyOnATautLine()
  local x, y, moved = boat.troll(0, -10, 0, 0, 12)
  h.eq(moved, 0, 'slack') h.eq(y, -10) h.eq(x, 0)
  x, y, moved = boat.troll(0, -10, 0, 5, 12)
  h.near(y, -7, 1e-9, 'dragged to the line\'s length') h.near(moved, 3, 1e-9)
end

function T.aFishTowsByItsWeightWithinReason()
  h.eq(boat.towForce(0, 10), 0, 'slack: nothing')
  assert(boat.towForce(1, 10) > boat.towForce(1, 1), 'a heavier one harder')
  h.eq(boat.towForce(1, 500), boat.TOW_MAX, 'never more than that')
end

function T.deckHoldsAFewThingsSideBySide()
  local taken = {}
  for i = 1, 3 do
    local x, y, free = boat.deckPlace(0, 0.4, 0.2, taken)
    assert(free, 'room for number ' .. i)
    for _, t in ipairs(taken) do
      assert(math.sqrt((x - t.x) ^ 2 + (y - t.y) ^ 2) > 0.3, 'clear of the others')
    end
    taken[i] = { x = x, y = y, r = 0.2 }
  end
  local x = boat.deckPlace(0.6, 0.4, 0.27, {}, 0.32)
  assert(math.abs(x) + 0.32 <= boat.TUBES_M + 1e-9, 'a box clear of the tubes')
  assert(boat.inside(0, 0.5, 0.4) and not boat.inside(0, 0.5, 3) and not boat.inside(2, 0, 0.2), 'over it, or not')
end

return T
