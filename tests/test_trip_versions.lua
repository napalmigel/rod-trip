-- Which versions somebody was fond of, found in the player's own game: by the cards, by what's in their trees; a modded car without a word about itself; read once, bit by bit, and kept; a mod gone, a car that
-- was no good, a game that went down while one was tried.
require('stubs')
local ver = require('beamngFishing/trip/versions')
local wrecks = require('beamngFishing/trip/wrecks')
local finds = require('beamngFishing/trip/finds')
local h = require('helpers')
local T = {}

-- a car's tree: { [slot] = part or { part, children } }; what may go in a slot: MAY
local MAY = { m_engine = { 'eng', 'eng_t' }, m_transmission = { 'box', 'box6' }, m_exhaust = { 'ex', 'ex_ss' }, m_hood = { 'hood', 'hood_c' }, m_wheel_F_4 = { 'w' }, m_wheel_R_4 = { 'w' }, m_radiator = { 'rad', 'rad_hp' }, paint_design = { '', 'livery' } }
local function tree(slots)
  local function node(l, path)
    local out = {}
    for id, p in pairs(l) do
      local n = { chosenPartName = type(p) == 'table' and p[1] or p, path = path .. id .. '/', suitablePartNames = MAY[id] or {} }
      n.children = type(p) == 'table' and node(p[2], n.path) or nil
      out[id] = n
    end
    return out
  end
  return { chosenPartName = 'm', path = '/', children = node(slots, '/') }
end
local PLAIN = { m_engine = { 'eng', { m_exhaust = 'ex' } }, m_transmission = 'box', m_hood = 'hood', m_radiator = 'rad', m_wheel_F_4 = 'w', m_wheel_R_4 = 'w' }
local FAST = { m_engine = { 'eng_t', { m_exhaust = 'ex_ss' } }, m_transmission = 'box6', m_hood = 'hood_c', m_radiator = 'rad', m_wheel_F_4 = 'w', m_wheel_R_4 = 'w', paint_design = 'livery' }
local INFO = { eng = { value = 1000, name = '1.6L I4 Engine' }, eng_t = { value = 4000, name = '1.6L Turbo I4 Engine' }, box = { value = 500, name = '5-Speed Manual Transmission' }, box6 = { value = 3000, name = 'Race 6-Speed Transmission' },
  ex = { value = 100, name = 'Exhaust' }, ex_ss = { value = 400, name = 'SS Exhaust' }, hood = { value = 100, name = 'Hood' }, hood_c = { value = 600, name = 'Carbon Fiber Hood' }, rad = { value = 90, name = 'Radiator' }, w = { value = 50, name = 'Wheel' } }

local function game(o)
  o = o or {}
  local g = { reads = 0, saved = o.saved, name = '1.0' }
  local cards = o.cards or { a = { Population = 9000, Power = 100, ['Config Type'] = 'Factory' }, b = { Population = 7000, Power = 110, ['Config Type'] = 'Factory' }, police = { Population = 50, Power = 300, ['Config Type'] = 'Police' },
    fast = { Population = 20, Power = 280, ['Config Type'] = 'Rally', defaultMultiPaintSetup = { paint1 = 'Snow', paint2 = 'Red' } }, sport = { Population = 700, Power = 150, ['Config Type'] = 'Factory' }, mine = { Source = 'Custom', Power = 900 } }
  g.models_ = o.models or { m = { model = { Type = 'Car', Brand = 'Kei', Name = 'Mod', Years = { min = 1994, max = 1999 }, paints = { Snow = { baseColor = { 0.9, 0.9, 0.9 } }, Red = { baseColor = { 0.6, 0.05, 0.05 } } } }, configs = cards } }
  ver.stock = nil
  ver.forget()
  ver.game = { version = function() return g.name end, models = function() return g.models_ end, model = function(m) return g.models_[m] end,
    tree = function(_, c) g.reads = g.reads + 1 return tree((c == 'fast' or c == 'gt_race') and FAST or c == 'odd' and { m_engine = 'eng' } or PLAIN) end,
    part = function(_, n) return INFO[n] and { information = o.noPrices and { name = INFO[n].name } or INFO[n] } end,
    load = function() return g.saved end, save = function(t) g.saved = t g.saves = (g.saves or 0) + 1 end }
  return g
end

function T.byTheCards()
  game()
  h.eq(table.concat(ver.plain('m'), ' '), 'a b sport', 'the commonest ones')
  game({ cards = { a = { Population = 9000, Power = 100, ['Config Type'] = 'Factory' }, b = { Population = 8000, Power = 100, ['Config Type'] = 'Factory' }, c = { Population = 7000, Power = 100, ['Config Type'] = 'Factory' },
    gt_sport = { Population = 900, Power = 170, ['Config Type'] = 'Factory' }, v8 = { Population = 300, Power = 190, ['Config Type'] = 'Factory' }, weak = { Population = 100, Power = 105, ['Config Type'] = 'Factory' },
    fast = { Population = 20, Power = 280, ['Config Type'] = 'Rally' }, mine = { Source = 'Custom', ['Config Type'] = 'Race' }, police_race = { Population = 5, ['Config Type'] = 'Race' } } }).models_.m.model.Source = ver.OFFICIAL
  local s = {}
  for i, v in ipairs(ver.list('m')) do s[i] = v.id .. ':' .. v.kind end
  h.eq(table.concat(s, ' '), 'gt_sport:sport v8:strong fast:rally', 'not the weak one, not the player\'s own, no uniform')
end

function T.whatIsSpecialOnOne()
  local g = game()
  local v = ver.find('m', 'fast')
  h.eq(v.kind, 'rally') h.eq(v.look, 'white') h.eq(ver.units('m', 'fast'), nil, 'not known yet') h.eq(g.reads, 0)
  local u = ver.units('m', 'fast', true)
  h.eq(u.engine, 'turbo engine') h.eq(u.exhaust, 'stainless exhaust') h.eq(u.gearbox, 'racing transmission') h.eq(u.bonnet, 'carbon hood') h.eq(u.radiator, nil, 'the same as ever') h.eq(u.wheel_FL, nil)
  h.eq(ver.find('m', 'fast').stickers, true)
  h.eq(ver.units('m', 'police', true), false) h.eq(ver.units('m', 'nothing', true), false)
  -- (kept: another start of the game reads nothing again; another version of the game, or a version more, does)
  ver.save() h.eq(g.saves, 1) ver.save() h.eq(g.saves, 1, 'only what is new')
  local before = g.reads
  ver.forget() h.eq(ver.units('m', 'fast').engine, 'turbo engine') h.eq(g.reads, before) h.eq(ver.find('m', 'fast').stickers, true)
  g.models_.m.configs.new = { Population = 1, ['Config Type'] = 'Race' }
  ver.forget() h.eq(ver.units('m', 'fast'), nil, 'the car has changed')
  g.models_.m.configs.new = nil g.name = '1.1'
  ver.forget() h.eq(ver.units('m', 'fast'), nil, 'the game has')
end

function T.bitByBit()
  local g = game()
  local clock, t = os.clockhp, 0
  os.clockhp = function() t = t + 0.02 return t end         -- (every look at the clock: 20 ms)
  local n = 0
  while not ver.study('m', 'fast', 0) do n = n + 1 assert(n < 60) end
  assert(n >= 4, 'in many small steps: ' .. n)
  h.eq(ver.units('m', 'fast').exhaust, 'stainless exhaust')
  -- (a car whose files are broken: said once, never asked again)
  g = game()
  ver.game.tree = function() error('no such file') end
  while not ver.study('m', 'fast', 0) do end
  os.clockhp = clock
  h.eq(ver.units('m', 'fast'), false)
end

-- A mod's car: no brand, no population, no prices, no type of its versions.
function T.aModThatSaysNothing()
  game({ noPrices = true, models = { kart9 = { model = { Type = 'Car', Name = 'kart9' }, configs = { base = { Source = 'Custom' }, street = { Configuration = 'Street', Source = 'Custom' }, gt_race = { Configuration = 'GT Race', Source = 'Custom' } } } } })
  h.eq(table.concat(ver.plain('kart9'), ' '), 'base street')
  h.eq(#ver.list('kart9'), 1) h.eq(ver.list('kart9')[1].kind, 'race') h.eq(ver.list('kart9')[1].n, ver.UNKNOWN.rare)
  local d = ver.def('kart9')
  h.eq(d.name, 'kart9') h.eq(d.configs[1], 'base') assert(d.years[1] > 1950 and d.years[2] < 2026)
  local w = wrecks.make(3, { id = 'v1', kind = 'roadside', site = 's', main = true }, 'utah', nil, { model = 'kart9' })
  h.eq(w.model, 'kart9') h.eq(w.name, 'kart9') h.eq(w.other, true) assert(w.config == 'base' or w.config == 'street')
  h.eq(wrecks.def('nobody_has_this'), nil) h.eq(wrecks.make(3, { id = 'v1', kind = 'roadside', site = 's' }, 'utah', nil, { model = 'nobody_has_this' }), nil)
end

function T.otherCarsThatCouldStandAbout()
  local g = game()
  g.models_.trailer = { model = { Type = 'Trailer' }, configs = { a = {} } }
  g.models_.kart = { model = { Type = 'Car', Source = 'Some mod' }, configs = { odd = { ['Config Type'] = 'Factory', Population = 5 } } }
  g.models_.buggy = { model = { Type = 'Car', default_pc = 'x' }, configs = { x = { ['Config Type'] = 'Race', Population = 5 } } }
  g.models_.lorry = { model = { Type = 'Truck' }, configs = { x = { ['Config Type'] = 'Factory', Population = 5, Weight = 9000 } } }
  g.models_.covet = { model = { Type = 'Car', Source = ver.OFFICIAL }, configs = { a = { ['Config Type'] = 'Factory', Population = 5 } } }
  g.models_.m.model.Source = ver.OFFICIAL
  local function dice(n) return n == 'kart' and 0.1 or 0.5 end
  h.eq(table.concat(ver.others({ covet = true }, dice, true), ' '), 'kart m')
  h.eq(table.concat(ver.others({ covet = true }, dice, false), ' '), 'm', 'no mods wanted')
  h.eq(ver.look('m'), 'fits') h.eq(ver.look('kart'), false, 'no gearbox, no wheels')
  h.eq(table.concat(ver.others({ covet = true }, dice, true), ' '), 'm', 'and never asked again')
  -- (the game goes down with one that is being tried)
  ver.verdict('m', 'trying') assert(g.saves >= 1 and g.saved.cars.m.verdict == 'trying')
  ver.forget() h.eq(ver.verdict('m'), false, 'not again') h.eq(ver.there('m'), true) h.eq(ver.there('gone_mod'), false)
end

function T.plannedBeforeItIsKnown()
  game({ cards = { a = { Population = 9000, Power = 100, ['Config Type'] = 'Factory' }, b = { Population = 9000, Power = 100, ['Config Type'] = 'Factory' }, c = { Population = 9000, Power = 100, ['Config Type'] = 'Factory' },
    dull = { Population = 900, Power = 170, ['Config Type'] = 'Factory' }, fast = { Population = 20, Power = 280, ['Config Type'] = 'Rally' } } })
  local settled, was = 0, nil
  for i = 1, 12 do
    local w = wrecks.make(5, { id = 'b' .. i, kind = 'barn', site = 's' }, 'utah', nil, { model = 'm', rare = true })
    assert(w.rare and not w.prize and w.config, 'one of them it is')
    was = w.config
    h.eq(wrecks.settle(w), false, 'not known yet')
    h.eq(wrecks.settle(w, true), true)
    h.eq(w.config, 'fast', was .. ' has nothing special: it is another one') h.eq(w.rare, 'rally') assert(w.prize[w.good], w.good) assert(w.units[w.good].cond >= wrecks.GOOD) assert(w.full:find('Rally'))
    settled = settled + 1
    ver.forget() ver.game.load = function() return nil end
  end
  h.eq(settled, 12)
  -- (none of them has: it's an ordinary one after all)
  ver.game.tree = function() return tree(PLAIN) end
  local w = wrecks.make(5, { id = 'b1', kind = 'barn', site = 's' }, 'utah', nil, { model = 'm', rare = true })
  h.eq(wrecks.settle(w, true), true) h.eq(w.rare, nil) assert(w.config == 'a' or w.config == 'b') h.eq(w.full:find('Rally'), nil)
end

function T.aPartPlannedBeforeItIsKnown()
  game({ cards = { a = { Population = 9000, Power = 100, ['Config Type'] = 'Factory' }, b = { Population = 9000, Power = 100, ['Config Type'] = 'Factory' }, c = { Population = 9000, Power = 100, ['Config Type'] = 'Factory' }, fast = { Population = 20, Power = 280, ['Config Type'] = 'Rally' } } })
  local r, open, got, plain = wrecks.dice(3, 'x'), 0, 0, 0
  for _ = 1, 400 do
    local t = finds.make('exhaust', r, function() return 'm' end)
    if t.better then
      open = open + 1
      h.eq(finds.settle(t, true), true) h.eq(t.config, 'fast') h.eq(t.tells, 'stainless exhaust') h.eq(t.better, nil)
    elseif t.tells then got = got + 1 h.eq(t.config, 'fast') else plain = plain + 1 end
  end
  h.eq(open, 1, 'asked once, known from then on') assert(got > 50 and plain > 250)
  local t = finds.make('light', r, function() return 'm' end)
  h.eq(finds.settle(t, true), true) h.eq(t.tells, nil, 'nothing special there: an ordinary one')
end

return T
