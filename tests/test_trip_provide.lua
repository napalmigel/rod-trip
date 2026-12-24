-- What you look for turns up: after how many km, never at the next corner, never two at once; what your car lacks, less; and the rare cars and better parts that lie about anyway: how many of them, where, and that
-- what a note says of them is so.
require('stubs')
local provide = require('beamngFishing/trip/provide')
local wrecks = require('beamngFishing/trip/wrecks')
local finds = require('beamngFishing/trip/finds')
local scraps = require('beamngFishing/trip/scraps')
local director = require('beamngFishing/trip/director')
local units = require('beamngFishing/trip/units')
local versions = require('beamngFishing/trip/versions')
local VERSIONS = dofile(ROOT .. '/tests/versions_stock.lua')
versions.stock = VERSIONS
local h = require('helpers')
local T = {}

function T.whatAPartIs()
  for _, e in ipairs({ { 'pessima_exhaust', 'Exhaust', 'ordinary' }, { 'pessima_exhaust_ss', 'SS Exhaust', 'sport' }, { 'pessima_exhaust_gt', 'GT Exhaust', 'race' }, { 'covet_transmission_6M_race', 'Race 6-Speed Manual Transmission', 'race' },
    { 'pessima_radiator_hp', 'High Performance Radiator', 'sport' }, { 'pessima_hood_carbon', 'Carbon Fiber Hood', 'race' }, { 'pessima_seat_FL', 'Driver Seat', 'ordinary' }, { 'covet_door_L', 'Left Door', 'ordinary' },
    { 'pessima_ecu_sport', 'Sport ECU', 'sport' } }) do h.eq(provide.class({ part = e[1], name = e[2] }), e[3], e[2]) end
end

-- After how many km each comes, over many roads: { median, worst tenth }.
local function after(class, lack)
  local name = ({ ordinary = 'Exhaust', sport = 'Sport Exhaust', race = 'Race Exhaust' })[class]
  local list = {}
  for seed = 1, 400 do
    local s, km, got = {}, 12, nil
    while not got and km < 600 do
      got = select(3, provide.due({ { key = 'p', part = 'x', name = name, km = 12, lack = lack } }, km, s, seed))
      km = km + 0.2
    end
    list[#list + 1] = got - 12
  end
  table.sort(list)
  assert(list[1] >= provide.FROM_KM, 'never at the next corner')
  return list[200], list[360]
end
function T.afterHowManyKm()
  local m, w = after('ordinary') assert(m > 5 and m < 9 and w < 15, 'ordinary: ' .. m .. ', ' .. w)
  local m2, w2 = after('sport') assert(m2 > 14 and m2 < 24 and w2 < 45, 'sport: ' .. m2 .. ', ' .. w2)
  local m3, w3 = after('race') assert(m3 > 40 and m3 < 78 and w3 < 125, 'race: ' .. m3 .. ', ' .. w3)
  local m4 = after('ordinary', true) assert(m4 > m * 1.2, 'what only lacks takes longer: ' .. m4)
end

function T.oneAtATime()
  local s, came = {}, {}
  local list = {}
  for i = 1, 6 do list[i] = { key = 'p' .. i, part = 'p' .. i, name = 'Exhaust', km = 0 } end
  for km = 0, 60, 0.25 do
    local e, _, at = provide.due(list, km, s, 3)
    if e then provide.came(s, e.key, at) came[#came + 1] = at end
  end
  assert(#came > 8, 'they come: ' .. #came)
  for i = 2, #came do assert(came[i] - came[i - 1] >= provide.APART_KM, 'one at a time') end
  h.eq(provide.due(list, 10, { at = 9 }, 3, function() return true end), nil, 'one that lies there already is enough')
end

function T.whatYourCarLacks()
  local list, since = { exhaust = { part = 'pessima_exhaust' }, bonnet = { part = '' }, radiator = { part = 'r' }, engine = { part = 'e' } }, {}
  local l = provide.lacks(list, { model = 'pessima', units = { exhaust = { cond = 0.05 }, radiator = { cond = 0.5 } } }, since, 7)
  h.eq(#l, 2) h.eq(l[1].place, 'exhaust') h.eq(l[2].place, 'bonnet') h.eq(l[1].km, 7) assert(l[1].lack)
  l = provide.lacks({ exhaust = { part = 'x' }, bonnet = { part = 'b' } }, { model = 'pessima', units = {} }, since, 9)
  h.eq(#l, 0) h.eq(next(since), nil)
end

------------------------------------------------------------------------------------------
-- rare ones

local MODEL = {}
for _, m in ipairs(wrecks.MODELS) do MODEL[m.model] = m end

function T.theVersionsAreOfOurModels()
  local n = 0
  for model, list in pairs(VERSIONS) do
    if model ~= 'FEW' then
      assert(MODEL[model], model)
      for _, v in ipairs(list) do
        n = n + 1
        local c = 0
        for u, name in pairs(v.units) do c = c + 1 assert(units.byId[u], u) assert(#name > 4 and name == name:gsub('^%u%l', string.lower), name) end
        assert(c >= 3, model .. ' ' .. v.id)
        for _, plain in ipairs(MODEL[model].configs or {}) do assert(plain ~= v.id, 'an ordinary one is no rare one: ' .. v.id) end
      end
    end
  end
  assert(n > 120)
end

function T.somebodyWasFondOfIt()
  local n, rare, kinds = 0, 0, {}
  for i = 1, 6000 do
    local kind = ({ 'roadside', 'roadside', 'roadside', 'barn', 'end', 'yard', 'station', 'lot', 'camp' })[i % 9 + 1]
    local p = { id = 'p' .. i, kind = kind, site = 's', main = kind == 'roadside' and i % 2 == 0 or nil }
    local w = wrecks.make(11, p, 'utah')
    n = n + 1
    if w.rare then
      rare = rare + 1
      kinds[w.rare] = (kinds[w.rare] or 0) + 1
      assert(kind == 'barn' or kind == 'end' or kind == 'yard' or kind == 'roadside' and not p.main, 'well hidden: ' .. kind)
      assert(w.state == wrecks.RARE_STATE[kind].laidup and 'laidup' or wrecks.RARE_STATE[kind][w.state], w.state)
      local c = 0
      for u, name in pairs(w.prize) do
        c = c + 1
        assert(w.units[u].cond >= wrecks.GOOD and not w.units[u].gone, 'still good: ' .. u)
        for _, off in ipairs(w.off) do assert(off ~= u, 'and still on it') end
        local v for _, x in ipairs(VERSIONS[w.model]) do if x.id == w.config then v = x end end
        h.eq(v.units[u], name)
      end
      assert(c <= wrecks.PRIZES[2]) if c > 0 then assert(w.prize[w.good], 'the best of them is what one comes for') end
      assert(w.looks < 0.6, 'worse to look at than its parts')
    end
  end
  assert(rare > 0.05 * n and rare < 0.12 * n, rare .. ' of ' .. n)
  for _, k in ipairs({ 'rally', 'race', 'drift', 'custom', 'sport', 'turbo' }) do assert((kinds[k] or 0) > 3, k .. ': ' .. tostring(kinds[k])) end
end

-- On a level: one in some 16, wherever it can be hidden.
function T.oneInSoMany()
  local world = require('beamngFishing/trip/world')
  local places = {}
  for i = 0, 300 do places[#places + 1] = { id = 'v' .. i, kind = 'roadside', x = i * 70, y = 6, z = 0, dx = 1, dy = 0, car = true, main = true, site = 'c' .. math.floor(i / 5) } end      -- (a main road, 21 km)
  for k = 1, 12 do for i = 1, 6 do places[#places + 1] = { id = 'b' .. k .. '_' .. i, kind = 'barn', x = k * 1700 + i * 9, y = 400, z = 0, dx = 0, dy = 1, car = true, site = 's' .. k } end end
  local all, rare = 0, 0
  for seed = 1, 60 do
    local W, F = world.plan(seed, places, { level = 'utah', from = { x = 0, y = 0 }, own = 'pessima' })
    local ids = {}
    for _, w in ipairs(W) do
      all = all + 1
      ids[w.id] = w
      if w.rare then rare = rare + 1 h.eq(w.place.kind, 'barn', 'where nobody drives by') assert(w.place.x and w.boot) end
    end
    for _, f in ipairs(F) do if f.by then assert(ids[f.by], 'what lies by it is its own') end end
  end
  assert(rare > all / 22 and rare < all / 11, 'one in ' .. all / rare)
end

function T.theModelYouDriveIsMetALittleMoreOften()
  local with, without = 0, 0
  for i = 1, 4000 do
    local p = { id = 'p' .. i, kind = 'roadside', site = 's', main = true }
    if wrecks.make(3, p, 'utah', nil, { own = 'pessima' }).model == 'pessima' then with = with + 1 end
    if wrecks.make(3, p, 'utah').model == 'pessima' then without = without + 1 end
  end
  assert(with > 0.09 * 4000 and with < 0.15 * 4000, 'one in eight: ' .. with) assert(without < with)
end

function T.partsThatLieAbout()
  local r, n, better, own, max = wrecks.dice(5, 'x'), 0, 0, 0, 0
  for i = 1, 3000 do
    local list = finds.roll('yard', r, nil, 1, function(q) return wrecks.MODELS[1 + math.floor(q() * #wrecks.MODELS)].model end, { seed = 5, key = 's' .. i, own = 'pessima' })
    local here = 0
    for _, t in ipairs(list) do
      if t.kind == 'part' then
        n = n + 1
        if t.tells then
          better = better + 1
          local v for _, x in ipairs(VERSIONS[t.model]) do if x.id == t.config then v = x end end
          h.eq(v.units[t.unit], t.tells, 'its version has it')
        elseif MODEL[t.model].configs then assert(t.config, 'known which version') end
        h.eq(t.better, nil, 'nothing open')
        if t.model == 'pessima' then here = here + 1 own = own + 1 end
      end
    end
    max = math.max(max, here)
  end
  assert(better > 0.12 * n and better < 0.25 * n, 'mostly plain: ' .. better .. ' of ' .. n)
  assert(own > 0.12 * n and own < 0.28 * n, 'a fair share for your car: ' .. own .. ' of ' .. n)
end

function T.itsScene()
  local seen = 0
  for i = 1, 600 do
    local p = { id = 'b' .. i, kind = 'barn', site = 's' }
    local w = wrecks.make(9, p, 'utah')
    if w.rare then
      local s, id = finds.scene(wrecks.dice(9, 'b' .. i), w.state, 'barn', w.off, w.model, nil, { rare = w.rare, version = w.config })
      if id == 'covered' then
        seen = seen + 1
        for _, e in ipairs(s) do if e.thing.kind == 'part' then h.eq(e.thing.config, w.config, 'a spare of its own kind') end end
      end
    end
  end
  assert(seen > 40, 'its cover beside it: ' .. seen)
end

function T.whatANoteSays()
  local rare
  for i = 1, 500 do
    local w = wrecks.make(2, { id = 'b' .. i, kind = 'barn', site = 's' }, 'utah')
    if w.rare and w.look and next(w.prize) and scraps.UNIT[w.good] then rare = w break end
  end
  local me = wrecks.make(2, { id = 'v1', kind = 'roadside', site = 's', main = true }, 'utah')
  me.state = 'dead'
  local named, looked = 0, 0
  for i = 1, 60 do
    me.id = 'w' .. i
    local s = scraps.text(me, { director = director, seed = i, other = rare, unit = rare.good, far = '900 m N' })
    assert(not s:find('#') and s:find('900 m N'), s)
    if s:find(rare.prize[rare.good], 1, true) then named = named + 1 end
    if s:lower():find(rare.look .. ' one', 1, true) then looked = looked + 1 end
    s = scraps.text(me, { director = director, seed = i, unit = 'exhaust', far = '1.2 km NE', named = 'SS Exhaust', kind = 'yard' })
    assert(s:find('SS Exhaust') and s:find('1.2 km NE') and not s:find('#'), s)
  end
  h.eq(named, 60, 'the part by its name') h.eq(looked, 60)
  -- (a rare one is told of rather than an ordinary one a little nearer)
  rare.place.x, rare.place.y = 900, 0
  local plain = wrecks.make(2, { id = 'v2', kind = 'roadside', site = 's', main = true }, 'utah')
  plain.good, plain.place.x, plain.place.y, me.place.x, me.place.y = 'fueltank', 600, 0, 0, 0
  local o, u = scraps.about(me, { a = plain, b = rare }, function() return false end, function(a, b) return math.abs(a.place.x - b.place.x) end)
  if not u:find(scraps.UNIT[scraps.wants(me)] or '%$') then h.eq(o, rare) end
end

return T
