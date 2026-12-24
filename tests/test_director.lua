-- director.lua: the same case the same answer, weights and conditions kept to, not the same thing again and again, words put together, trouble
-- spaced out, a clever brain asked but never needed.
require('stubs')
local h = require('helpers')
local d = require('beamngFishing/trip/director')
local T = {}

function T.theSameCaseTheSameNumber()
  h.eq(d.roll(7, 'a', 1), d.roll(7, 'a', 1))
  assert(d.roll(7, 'a', 1) ~= d.roll(8, 'a', 1) and d.roll(7, 'a', 1) ~= d.roll(7, 'a', 2))
  local n, sum, low = 20000, 0, 0
  for i = 1, n do local r = d.roll(3, 'spot', i) assert(r >= 0 and r < 1) sum = sum + r if r < 0.1 then low = low + 1 end end
  h.near(sum / n, 0.5, 0.01, 'even') h.near(low / n, 0.1, 0.01, 'at the ends too')
end

function T.neighboursHaveNothingToDoWithEachOther()
  -- (two rolls for one place were tied, and every '92 car was a pickup)
  local pairs_, n = {}, 6400
  for i = 1, n do
    local a, b = math.floor(d.roll(3, 'year', i) * 8), math.floor(d.roll(3, 'model', i) * 8)
    pairs_[a * 8 + b] = (pairs_[a * 8 + b] or 0) + 1
  end
  for k = 0, 63 do assert((pairs_[k] or 0) > 60 and pairs_[k] < 145, 'pair ' .. k .. ': ' .. tostring(pairs_[k])) end
end

function T.weightsAndConditions()
  local opts = { { id = 'much', w = 9 }, { id = 'little' }, { id = 'never', w = 100, when = function(c) return c.kind == 'yard' end } }
  local n = { much = 0, little = 0, never = 0 }
  for i = 1, 5000 do local o = d.pick('q', opts, { seed = 1, key = i, kind = 'road' }) n[o.id] = n[o.id] + 1 end
  h.eq(n.never, 0) h.near(n.much / 5000, 0.9, 0.02)
  h.eq(d.pick('q', opts, { seed = 1, key = 'x', kind = 'yard' }) ~= nil, true)
  h.eq(d.pick('q', { opts[3] }, { kind = 'road' }), nil, 'nothing fits')
end

function T.notTheSameAgain()
  local opts, mem, same, last = { { id = 'a' }, { id = 'b' }, { id = 'c' } }, {}, 0, nil
  for _ = 1, 600 do
    local id = d.pick('q', opts, { seed = 5, mem = mem }).id
    if id == last then same = same + 1 end
    last = id
  end
  assert(same / 600 < 0.12, 'seldom twice on end: ' .. same / 600)
  assert(#mem.q <= d.KEEP)
end

function T.words()
  local g = { start = { '#thing.a# by #place#, #left#.' }, thing = { 'old van', 'red covet' }, left = { 'left behind', 'its bonnet up' } }
  local seen, n = {}, 0
  for i = 1, 60 do
    local s = d.words(g, 'start', { seed = 2, key = i, vars = { place = 'the pump' } })
    assert(s:find(' by the pump, ') and not s:find('#'), s)
    assert(s:find('^an old van') or s:find('^a red covet'), s)
    if not seen[s] then seen[s], n = true, n + 1 end
  end
  h.eq(n, 4, 'every way there is')
  h.eq(d.words({ a = { '#a#' } }, 'a', {}), '', 'a circle ends')
  h.eq(d.words({ a = { '#b.cap#!' }, b = { 'go' } }, 'a', {}), 'Go!')
end

function T.troubleKeepsItsDistance()
  local mem, at, last = {}, {}, nil
  for i = 0, 4000 do local km = i * 0.05 if d.pace(mem, km, 1, 9) then at[#at + 1] = km end end
  assert(#at >= 19 and #at <= 41, 'in 200 km: ' .. #at)
  for _, km in ipairs(at) do if last then assert(km - last >= 4.9 and km - last <= 10.1, km - last) end last = km end
end

function T.aBrainIsAskedNotNeeded()
  local opts = { { id = 'a' }, { id = 'b' } }
  d.brain = function() return 'b' end
  h.eq(d.pick('q', opts, { seed = 1, key = 1 }).id, 'b')
  d.brain = function() return 'nonsense' end
  assert(d.pick('q', opts, { seed = 1, key = 1 }))
  d.brain = function() error('away') end
  assert(d.pick('q', opts, { seed = 1, key = 1 }))
  d.brain = nil
end

return T
