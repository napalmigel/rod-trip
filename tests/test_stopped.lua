-- trip/stopped.lua: where a unit that stopped sits and what it left where, its words: hundreds of them, whole ones.
require('stubs')
local h = require('helpers')
local s = require('beamngFishing/trip/stopped')
local T = {}

local function verge(x, y, more) local p = { x = x, y = y, z = 0, dx = 1, dy = 0, kind = 'roadside', car = true, sees = true } for k, v in pairs(more or {}) do p[k] = v end return p end

function T.itSitsBeforeYou()
  local pos, dir = { x = 0, y = 0 }, { x = 1, y = 0 }
  h.eq(s.seat({ verge(60, 0), verge(-220, 0), verge(0, 220), verge(500, 0), verge(220, 0, { sees = false }), verge(220, 0, { kind = 'lot' }) }, pos, dir), nil, 'too near, behind, beside, too far, hidden, no verge')
  h.eq(s.seat({ verge(140, 0), verge(230, 10), verge(330, 0) }, pos, dir).x, 230)
  h.eq(s.seat({ verge(230, 10), verge(330, 0) }, pos, dir, { { x = 300, y = 500 } }), nil, 'not two of them close by')
end

function T.whenTheNextIsDue()
  for seed = 1, 50 do
    local a, b = s.due(seed, 0, 0), s.due(seed, 1, 10)
    assert(a >= s.FIRST_KM[1] and a <= s.FIRST_KM[2]) assert(b >= 10 + s.EVERY_KM[1] and b <= 10 + s.EVERY_KM[2])
  end
end

function T.itsCase()
  local from = { x = 0, y = 0 }
  local function nook(x, kind, inside, car) return { x = x, y = 0, z = 0, kind = kind, inside = inside, car = car } end
  h.eq(s.hide({ nook(100, 'barn'), nook(5000, 'barn'), nook(400, 'roadside', nil, true), nook(400, 'lot', nil, true), nook(400, 'yard', nil, true) }, from, 0.5), nil)
  local n = 0
  for i = 0, 99 do if s.hide({ nook(300, 'station'), nook(800, 'barn', true) }, from, i / 100).kind == 'barn' then n = n + 1 end end
  assert(n > 80 and n < 95, 'rather under a roof: ' .. n)
end

function T.numbers()
  local units, seen = {}, {}
  for i = 1, 40 do
    local n = s.number(5, units)
    assert(not seen[n], 'twice ' .. n) seen[n] = true assert(n >= 9)
    units[#units + 1] = { n = n }
  end
end

function T.itsHead()
  local tilt, turn = s.head(nil)
  assert(tilt < -0.5, 'it hangs')
  tilt, turn = s.head({ x = 0, y = 3, z = 0.9 }) h.near(turn, 0, 1e-6) assert(tilt > 0.2 and tilt < 0.4, 'up at you')
  tilt, turn = s.head({ x = 2, y = 2, z = 0.9 }) h.near(turn, -math.pi / 4, 1e-6, 'you on its right')
  tilt, turn = s.head({ x = 0.1, y = -3, z = 0.9 }) h.near(math.abs(turn), s.LOOK_SIDE, 1e-6, 'behind it: as far as its neck goes')
end

function T.itsWords()
  local cards, wakes, nc, nw = {}, {}, 0, 0
  local kinds = { 'barn', 'yard', 'station', 'camp', 'end' }
  for seed = 1, 400 do
    local u = { n = 9 + seed % 80, friend = 12, x = 0, y = 0, from = 'Airfield', goal = 'Campsite', case = seed % 9 ~= 0 and { x = 300 + seed * 4, y = seed * 3, kind = kinds[1 + seed % 5] } or nil }
    local a, b = s.card(u, seed), s.wake(u, seed)
    for _, t in ipairs({ a, b }) do
      assert(not t:find('#', 1, true), t) assert(not t:find('  ', 1, true), t) assert(not t:find('nil', 1, true), t) assert(not t:find('%.%.'), t)
      assert(t:sub(1, 1) == t:sub(1, 1):upper(), t) assert(#t > 25 and #t < 420, #t .. ': ' .. t) assert(t:match('[%.%?!]$'), t)
    end
    if u.case then assert(a:find(' of here', 1, true), 'where: ' .. a) else assert(not a:find('of here', 1, true), a) end
    if not cards[a] then cards[a] = true nc = nc + 1 end
    if not wakes[b] then wakes[b] = true nw = nw + 1 end
    h.eq(s.card(u, seed), a, 'the same always')
    if rawget(_G, 'SHOW') and seed <= 12 then print(a) print('   >> ' .. b) end
  end
  assert(nc > 380, nc .. ' of 400') assert(nw > 300, nw .. ' of 400')
end

function T.onARoadBetweenRails()
  local nodes = {}
  for i = 0, 20 do nodes['n' .. i] = { pos = vec3(i * 40, 0, 10), radius = 4, links = { ['n' .. (i + 1)] = {} } } end
  local rail = 4.6                                       -- (a rail each side: behind it the road isn't seen)
  local p = s.perch(nodes, vec3(0, 0, 10), vec3(1, 0, 0), {}, function() return 10.05 end, function(a) return math.abs(a.y) < rail end)
  assert(p and p.x >= 130 and p.x <= 340, 'before you') h.near(math.abs(p.y), 4.35, 0.01, 'this side of the rail') h.eq(p.kind, 'roadside')
  h.eq(s.perch(nodes, vec3(0, 0, 10), vec3(1, 0, 0), {}, function() return 2 end, function() return true end), nil, 'not down a cliff')
  h.eq(s.perch(nodes, vec3(0, 0, 10), vec3(1, 0, 0), { { x = 250, y = 0 } }, function() return 10 end, function() return true end), nil, 'not beside another')
  h.eq(s.perch({}, vec3(0, 0, 0), vec3(1, 0, 0), {}, function() return 0 end, function() return true end), nil)
end

return T
