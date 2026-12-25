-- hands.lua: which tool is in the hands and what it's asked, what a looker sees and its keys beside those of what you carry; trip/mode.lua's rules:
-- a saved trip put right, an area that fails doing no harm, nothing at all without a trip.
require('stubs')
local h = require('helpers')
local items = require('beamngFishing/items')
local hands = require('beamngFishing/hands')
local mode = require('beamngFishing/trip/mode')
local T = {}

local inHand
items.carried = function() return inHand end
items.get = function(id) return id == 1 and { kind = 'wrench' } or id == 2 and { kind = 'fish' } or nil end

function T.aToolStaysAndIsAsked()
  local got = {}
  local tool = { kinds = { wrench = true }, press = function() got.press = true end, release = function() got.release = true end,
    resize = function(d) got.dir = d end, info = function() return { name = 'Wrench' } end, feed = function(id) return id == 9 end }
  hands.register(tool) hands.register(tool)
  h.eq(hands.press(), false, 'empty hands')
  inHand = 2
  h.eq(hands.press(), false, 'a fish is no tool') h.eq(hands.held(), nil)
  inHand = 1
  h.eq(hands.press(), true) h.eq(hands.release(), true) assert(got.press and got.release)
  h.eq(hands.resize(-1), true) h.eq(got.dir, -1)
  h.eq(hands.reload(), false, 'it has none: R turns it as any other thing')
  h.eq(hands.feed(9), true) h.eq(hands.feed(8), false) h.eq(hands.feed(nil), false)
  h.eq(hands.info().name, 'Wrench')
  hands.unregister(tool)
  h.eq(hands.held(), nil)
  inHand = nil
end

-- (a tool in the hands pushes nothing, whichever it is; it's drawn back before what's near, not through it)
function T.aToolHasNoBodyInYourHands()
  local items = require('beamngFishing/items')
  local tool = { kinds = { somewrench = true } }
  h.eq(items.AIR.somewrench, nil)
  hands.register(tool) h.eq(items.AIR.somewrench, true) hands.unregister(tool)
  h.eq(items.AIR.part, true)
  h.eq(items.drawn(0.74, nil), 0.74) h.eq(items.drawn(0.74, 3), 0.74) h.near(items.drawn(0.74, 0.8), 0.46, 1e-9) h.eq(items.drawn(0.74, 0.1), items.DRAWN_LEAST)
  items.AIR.somewrench = nil
end

-- (one that's held as any thing: its click puts it down, unless its own press had something better to do; and what's let go of at its place goes there)
function T.heldAsAnyThing()
  local under, at, put = false, nil, 0
  local jack = { kinds = { wrench = true }, carry = true, press = function() if not under then return false end end }
  hands.register(jack)
  inHand = 1
  h.eq(hands.works(), false, 'the right mouse throws it')
  h.eq(hands.press(), false, 'put down') h.eq(hands.release(), true)
  under = true h.eq(hands.press(), true, 'set under the car') hands.release()
  jack.carry = function() return at == nil end
  h.eq(hands.works(), false) at = 'place' h.eq(hands.works(), true, 'at its place the right mouse puts it down')
  hands.unregister(jack)
  local book = { kinds = { wrench = true }, carry = true }
  hands.register(book) h.eq(hands.press(), false, 'a book: no work at all') hands.unregister(book)
  local shelf = { order = 1, look = function() return { keys = {}, place = at ~= nil, use = function() put = put + 1 end } end }
  hands.looker(shelf)
  hands.look(nil, nil, true) h.eq(hands.place(), true) h.eq(put, 1, 'in its place')
  at = nil hands.look(nil, nil, true) h.eq(hands.place(), false) h.eq(put, 1)
  at = 1 hands.look(nil, nil, true) inHand = nil h.eq(hands.place(), false, 'empty hands')
  hands.unregister(shelf)
end

function T.whatIsLookedAt()
  local used, held = 0, nil
  local far = { order = 90, look = function() return { name = 'far', keys = {} } end }
  local near = { order = 10, look = function(_, _, carrying) return not carrying and { name = 'Filler', detail = '40 %', keys = { { key = 'E', text = 'Open' } },
    use = function() used = used + 1 end, grab = function(down) held = down end } or nil end }
  hands.looker(far) hands.looker(near)
  h.eq(hands.look(nil, nil, true), true) h.eq(hands.looking().name, 'Filler', 'the nearer one first')
  h.eq(hands.look(nil, nil, true), false, 'the same still')
  local s = {}
  hands.hud(s)
  h.eq(s.target.detail, '40 %') h.eq(s.itemKeys[1].text, 'Open')
  h.eq(hands.use(), true) h.eq(used, 1)
  h.eq(hands.grab(true), true) h.eq(held, true)
  hands.look(nil, nil, false)
  h.eq(hands.grab(false), true, 'let go of, though not looked at any more') h.eq(held, false)
  h.eq(hands.grab(false), false)
  inHand = 2
  hands.look(nil, nil, true)
  s = { itemKeys = { { key = 'E', text = 'Into the car' }, { key = 'LMB', text = 'Let go' } } }
  hands.hud(s)
  h.eq(#s.itemKeys, 2, 'its own keys stay') h.eq(s.target.name, 'far')
  inHand = nil
  hands.unregister(far) hands.unregister(near)
  h.eq(hands.look(nil, nil, true), false)
end

-- What stands on a card beside its words (a part's bolts) goes to the HUD too, and one more of them tight is news.
function T.aCardsBolts()
  local n = 3
  local l = { order = 10, look = function() return { name = 'Engine', detail = 'loose', dots = { n = n, of = 9 }, level = 0.63, keys = {} } end }
  hands.looker(l)
  h.eq(hands.look(nil, nil, true), true) h.eq(hands.look(nil, nil, true), false, 'the same still')
  n = 4
  h.eq(hands.look(nil, nil, true), true, 'a bolt more')
  local s = {}
  hands.hud(s)
  h.eq(s.target.dots.n, 4) h.eq(s.target.dots.of, 9) h.eq(s.target.level, 0.63, 'and how worn it is')
  hands.unregister(l) hands.look(nil, nil, true)
end

function T.aTripPutRight()
  h.eq(mode.normalize(nil), nil) h.eq(mode.normalize({}), nil) h.eq(mode.normalize({ v = 1 }), nil)
  local t = mode.normalize({ v = 1, level = 'utah', played = 'x', areas = { robot = 5, fluids = { a = 1 } } })
  h.eq(t.played, 0) h.eq(type(t.areas.robot), 'table') h.eq(t.areas.fluids.a, 1) h.eq(type(t.areas.world), 'table')
end

function T.nothingWithoutATrip()
  h.eq(mode.active(), false)
  mode.update(0.1, 0.1, nil) mode.levelGone() mode.save() mode.heard('onVehicleSpawned', 1)
  local s = {}
  mode.hud(s)
  h.eq(s.gauges, nil) h.eq(s.trip, nil)
end

function T.theRoadBeginsByItself()
  -- (the areas: only a career that can or can't, and writes down what it is asked)
  for _, a in ipairs(mode.AREAS) do package.loaded['beamngFishing/trip/' .. a] = {} end
  local can, asked, on, files = true, {}, true, {}
  package.loaded['beamngFishing/trip/career'] = { can = function() return can end, ui = function(what, how) asked[#asked + 1] = what .. ' ' .. tostring(how) return true end }
  local map = 'utah'
  getCurrentLevelIdentifier = function() return map end
  local read, write = jsonReadFile, jsonWriteFile
  jsonReadFile = function(p) return files[p] end
  jsonWriteFile = function(p, t) files[p] = t return true end
  mode.setup({ road = function() return on end, roadHard = function() return 'fair' end, st = function() return {} end, send = function() end })
  local pl = { pos = vec3(0, 0, 0) }
  mode.update(1, 1, nil) mode.update(5, 5, nil)
  h.eq(#asked, 0, 'nobody there yet')
  mode.update(1, 1, pl)
  h.eq(#asked, 0, 'the map has just come up')
  mode.update(2, 0, pl)
  h.eq(asked[1], 'start fair', 'then it begins, paused or not')
  mode.update(5, 5, pl)
  h.eq(#asked, 1, 'not asked again at once')
  mode.update(mode.AGAIN_S, 1, pl)
  h.eq(#asked, 2, 'but after a while, if nothing came of it')
  h.eq(mode.start({ name = 'fair', trouble = 1 }), true)
  mode.update(100, 1, pl)
  h.eq(#asked, 2, 'it is on')
  h.eq(files[mode.path('utah')].level, 'utah', 'kept in its own file')
  mode.setHow({ name = 'hard', trouble = 1.5 })
  h.eq(mode.current().how.trouble, 1.5, 'harder on the way')
  mode.levelGone()
  map = 'italy'
  mode.update(3, 1, pl)
  h.eq(asked[3], 'start fair', 'another map, another road')
  mode.levelGone()
  map = 'utah'
  mode.update(3, 1, pl)
  h.eq(asked[4], 'resume fair', 'and back: where it was left')
  mode.levelGone()
  can = false
  mode.update(3, 1, pl)
  h.eq(#asked, 4, 'not where it can not be')
  can, on = true, false
  mode.switched(false)
  mode.update(100, 1, pl)
  h.eq(#asked, 4, 'switched off')
  on = true
  mode.switched(true)
  mode.update(0.1, 0.1, pl)
  h.eq(asked[5], 'resume fair', 'switched on: there at once')
  jsonReadFile, jsonWriteFile, getCurrentLevelIdentifier = read, write, nil
  for _, a in ipairs(mode.AREAS) do package.loaded['beamngFishing/trip/' .. a] = nil end
end

return T
