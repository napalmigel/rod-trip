-- The notes under the wipers: what they say is true (the other car is there, it has that part, that far that way), never the same words twice on a trip, nothing left
-- unfilled in them.
require('stubs')
local scraps = require('beamngFishing/trip/scraps')
local wrecks = require('beamngFishing/trip/wrecks')
local director = require('beamngFishing/trip/director')
local h = require('helpers')
local T = {}

local function wreck(i, kind, x)
  local w = wrecks.make(3, { id = 'v' .. i, kind = kind, site = 's' }, 'utah')
  w.place.x, w.place.y = x, 0
  return w
end
local function far(a, b) return math.abs(a.place.x - b.place.x) end

function T.itTellsOfWhatThisOneWants()
  local all, n = {}, 0
  for i = 1, 40 do local w = wreck(i, 'roadside', i * 300) all[w.id] = w end
  for id, w in pairs(all) do
    local o, unit, m = scraps.about(w, all, function(x) return x == 'wv3' end, far)
    assert(o and o.id ~= id and o.id ~= 'wv3', 'another one, not known yet')
    assert(unit == o.good and o.units[unit].cond >= wrecks.GOOD and not o.units[unit].gone, 'and the part in it is good')
    assert(m == far(w, o) and m > scraps.NEAR_M and m < scraps.FAR_M)
    if unit == scraps.wants(w) then n = n + 1 end
  end
  assert(n >= 3, 'often the very part: ' .. n)
  h.eq(scraps.about(all.wv1, { wv1 = all.wv1 }, function() return false end, far), nil, 'nobody else: no note')
end

-- (seen in the game, 24 December 2026: a broken down car's raised bonnet hid the note at its windscreen's foot)
function T.wherePeopleLookForIt()
  local nodes, cid = {}, 0
  local function node(part, x, y, z) cid = cid + 1 nodes[cid] = { cid = cid, partOrigin = part, pos = { x = x, y = y, z = z } } end
  for _, x in ipairs({ -0.6, 0, 0.6 }) do node('covet_windshield', x, -0.9, 0.9) node('covet_windshield', x, -0.4, 1.35) end
  for i = 1, 4 do node('covet_doorglass_L', 0.7, i * 0.2, 1.1) node('van_reardoorglass_L', 0.7, 2 + i * 0.2, 1.1) node('covet_doorglass_R', -0.7, i * 0.2, 1.1) end
  local g = scraps.glass(nodes, false)
  assert(g and not g.window and #g == 2, 'at the windscreen')
  h.eq(nodes[g[1]].pos.z, 0.9, 'its foot') assert(nodes[g[1]].pos.x * nodes[g[2]].pos.x < 0, 'between its two corners')
  g = scraps.glass(nodes, true)
  assert(g.window and #g == 4, 'the bonnet up: on the window')
  for _, c in ipairs(g) do h.eq(nodes[c].partOrigin, 'covet_doorglass_L', "the driver's own, no other") end
  h.eq(scraps.glass({}, true), false) h.eq(scraps.glass({}, false), false)
end

function T.theirWords()
  local seen, count = {}, 0
  for i = 1, 300 do
    local w = wreck(i, i % 5 == 0 and 'barn' or i % 7 == 0 and 'end' or 'roadside', 0)
    if w.state ~= 'drowned' then
      local o = wreck(i + 1000, 'yard', 900)
      local s = scraps.text(w, { director = director, seed = 5, other = o, unit = o.good, far = '900 m E' })
      assert(not s:find('#') and not s:find('  ') and #s > 30 and #s < 420, s)
      assert(s:find('900 m E'), 'the way: ' .. s)
      count = count + 1
      seen[s] = true
    end
  end
  local n = 0
  for _ in pairs(seen) do n = n + 1 end
  assert(n > 0.97 * count, 'all but never the same: ' .. n .. ' of ' .. count)
end

return T
