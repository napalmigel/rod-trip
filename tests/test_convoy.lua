-- The road's cars on a server (trip/convoy.lua): what the others' copy of your car still has and yours hasn't, who hears of which car, and a car the server won't have isn't lost.
local convoy = require('beamngFishing/trip/convoy')
local cars = require('beamngFishing/trip/cars')
local json = require('json')
local h = require('helpers')
local T = {}

local function eqList(a, b, what) h.eq(table.concat(a, ' '), table.concat(b, ' '), what) end

function T.what_is_off_is_told_by_its_topmost_slot()
  local base = { flat = { ['/body/'] = 'body', ['/body/hood/'] = 'hood', ['/body/hood/scoop/'] = 'scoop', ['/body/door/'] = 'door', ['/frame/'] = 'frame', ['/spare/'] = '' }, gone = { RL = true } }
  local off, wheels, new = convoy.compare(base, { flat = { ['/body/'] = 'body', ['/body/hood/'] = '', ['/body/door/'] = 'door', ['/frame/'] = 'frame', ['/spare/'] = '' }, gone = { RL = true, FL = true } })
  eqList(off, { '/body/hood/' }) eqList(wheels, { 'FL' }) h.eq(new, false, 'nothing their copy lacks: it isn\'t made anew')
  -- the same hood on again: nothing to say, nothing to make
  off, wheels, new = convoy.compare(base, base)
  h.eq(#off, 0) h.eq(#wheels, 0) h.eq(new, false)
  -- another door, a part where there was none, a wheel their copy never had
  for _, is in ipairs({ { flat = { ['/body/door/'] = 'door_b' } }, { flat = { ['/spare/'] = 'wheel' } }, { flat = {}, gone = {} } }) do
    is.gone = is.gone or { RL = true }
    for p, x in pairs(base.flat) do is.flat[p] = is.flat[p] or x end
    h.eq(select(3, convoy.compare(base, is)), true)
  end
end

function T.what_comes_in_is_looked_at()
  local decode = jsonDecode
  jsonDecode = json.decode
  local no, off, wheels = convoy.read('1-0|{"o":["/body/hood/","rm -rf","/a/../"],"w":["FL","XX",3]}')
  h.eq(no, '1-0') eqList(off, { '/body/hood/', '/a/../' }) eqList(wheels, { 'FL' })
  h.eq(convoy.read('{"o":[]}'), nil) h.eq(convoy.read('1-0|nonsense'), nil) h.eq(convoy.read(nil), nil)
  jsonDecode = decode
end

-- A game with some cars in it, and a BeamMP that only writes down what it's asked.
local function world()
  local w = { objs = {}, data = {}, said = {}, sent = {}, told = {}, edits = {}, hidden = {}, no = {}, made = {}, forgot = {} }
  w.old = { be = be, cvm = core_vehicle_manager, enc = jsonEncode, dec = jsonDecode, copy = deepcopy, all = cars.all, of = cars.of, hid = cars.hidden, busy = cars.busy, remove = cars.remove, spawn = cars.spawn, truly = cars.truly }
  function deepcopy(t) if type(t) ~= 'table' then return t end local o = {} for k, x in pairs(t) do o[k] = deepcopy(x) end return o end
  jsonEncode, jsonDecode = json.encode, json.decode
  be = { getObjectByID = function(_, id) return w.objs[id] end }
  core_vehicle_manager = { getVehicleData = function(id) return w.data[id] end }
  w.recs = {}
  cars.all = function() return w.recs end
  cars.of = function(id) return w.recs[id] end
  cars.hidden = function(id) return w.hidden[id] end
  cars.busy = function() return false end
  cars.truly = function(id, c)
    local tree = deepcopy(c.partsTree)
    for _, e in pairs(w.hidden[id] or {}) do cars.change(tree, { [e.path] = '' }) end
    return tree, c.bfish and c.bfish.gone
  end
  cars.remove = function(rec) if rec.vid then w.recs[rec.vid] = nil end rec.vid = nil end
  cars.spawn = function(rec) w.made[#w.made + 1] = rec w.put(100 + #w.made, rec) return rec.vid end
  function w.put(id, rec)
    w.objs[id] = { alpha = {}, active = true, v = 0, lua = {}, queueLuaCommand = function(o, s) o.lua[#o.lua + 1] = s end, getVelocity = function(o) return { length = function() return o.v end } end, getId = function() return id end, getActive = function(o) return o.active end, setMeshAlpha = function(o, a, m) o.alpha[m] = a end, getMeshAlpha = function(o, m) return o.alpha[m] or 1 end }
    w.data[id] = { config = { model = 'covet', partsTree = { children = { hood = { chosenPartName = 'hood' }, door = { chosenPartName = 'door' } } } },
      vdata = { nodes = {}, wheels = {}, flexbodies = { [0] = { mesh = 'hood_m', partPath = '/hood/hood' }, { mesh = 'door_m', partPath = '/door/door' } }, props = {} } }
    if rec then rec.vid, w.recs[id] = id, rec end
  end
  convoy.forget()
  convoy.net = { send = function(t) w.sent[#w.sent + 1] = t end, no = function(id) return w.no[id] end, obj = function(no) return w.objs[w.theirs and w.theirs[no] or -1] end,
    tell = function(id) w.told[#w.told + 1] = id convoy.told(id) end, forget = function(id) w.forgot[#w.forgot + 1] = id w.own = nil end, edit = function(id) w.edits[#w.edits + 1] = id end,
    own = function() return w.own or {} end, sit = function(id) w.sits = id end, say = function(t) w.said[#w.said + 1] = t end }
  function w.run(s) for _ = 1, math.floor(s / 0.1 + 0.5) do convoy.update(0.1) end end
  function w.done()
    convoy.forget() convoy.net = nil
    be, core_vehicle_manager, jsonEncode, jsonDecode, deepcopy = w.old.be, w.old.cvm, w.old.enc, w.old.dec, w.old.copy
    for k, f in pairs({ all = 'all', of = 'of', hidden = 'hid', busy = 'busy', remove = 'remove', spawn = 'spawn', truly = 'truly' }) do cars[k] = w.old[f] end
  end
  return w
end

function T.a_part_off_and_on_again_makes_nothing_anew()
  local w = world()
  local rec = { owner = 'you', name = 'Covet' }
  w.put(1, rec) w.run(1)
  h.eq(#w.told, 1, 'yours is BeamMP\'s') w.no[1] = '0-1'
  h.eq(convoy.quiet(1), true, 'made anew: only we say so') w.run(1)
  h.eq(#w.sent, 0, 'whole: nothing to say')
  w.hidden[1] = { hood = { path = '/hood/' } } w.run(1)
  eqList(select(2, convoy.read(w.sent[1])), { '/hood/' })
  w.run(3) h.eq(#w.sent, 1, 'once')
  convoy.joined() w.run(1) h.eq(#w.sent, 2, 'somebody new hears of it')
  w.hidden[1] = nil w.run(1)
  h.eq(#select(2, convoy.read(w.sent[3])), 0) h.eq(#w.edits, 0)
  -- another engine: BeamMP's own way, once for two parts put on one after the other
  w.data[1].config = { model = 'covet', partsTree = { children = { hood = { chosenPartName = 'hood_b' }, door = { chosenPartName = 'door' } } } } w.run(2)
  w.data[1].config = { model = 'covet', partsTree = { children = { hood = { chosenPartName = 'hood_b' }, door = { chosenPartName = 'door_b' } } } } w.run(3)
  h.eq(#w.edits, 0, 'you\'re still at it') w.run(2) h.eq(#w.edits, 1) w.run(9) h.eq(#w.edits, 1)
  assert(w.data[1].config.bfish.gone, 'that no wheel is missing is said')
  w.done()
end

function T.a_wreck_is_nobodys_business_till_its_yours()
  local w = world()
  local rec = { owner = 'world', name = 'Wreck' }
  w.put(1, rec) w.run(1)
  h.eq(convoy.private(1), true) h.eq(#w.told, 0)
  rec.owner = 'you' w.run(1)
  h.eq(convoy.private(1), false) h.eq(#w.told, 1)
  -- (asked in the middle of its making, it has no record yet)
  cars.making = { owner = 'world' } h.eq(convoy.private(99), true) cars.making = nil h.eq(convoy.private(99), false)
  w.done()
end

-- The server has room for so many cars of a player's, and its BeamMP takes the one too many out of the game: it's put back, for you alone.
function T.a_car_the_server_wont_have_isnt_lost()
  local w = world()
  local first, rec = { owner = 'you' }, { owner = 'you', name = 'Covet' }
  w.put(8, first) w.run(convoy.ANSWER_S) h.eq(#w.told, 1)
  local seat = getPlayerVehicle
  getPlayerVehicle = function() return w.objs[1] end
  w.put(1, rec) w.run(1) w.no[1] = '0-1'
  w.objs[1] = nil w.run(1)
  getPlayerVehicle = seat
  h.eq(#w.made, 1) h.eq(rec.vid, 101) h.eq(convoy.private(101), true) h.eq(#w.said, 1) h.eq(w.sits, 101, 'you sat in it')
  w.run(3) h.eq(#w.told, 2, 'not tried again') h.eq(#w.made, 1)
  -- a third isn't even offered; one put away, and there's room
  local third = { owner = 'you' }
  w.put(3, third) h.eq(convoy.private(3), true) w.run(1) h.eq(#w.told, 2) h.eq(#w.made, 1)
  cars.remove(first) w.objs[8] = nil w.run(1) h.eq(#w.told, 3) h.eq(#w.made, 1, 'one you put away yourself stays away')
  w.done()
end

function T.what_sleeps_isnt_there_for_the_others()
  local w = world()
  w.put(7) w.own = { 7 } w.run(5) h.eq(#w.forgot, 0)
  w.objs[7].active = false w.run(2) h.eq(#w.forgot, 0) w.run(2) h.eq(#w.forgot, 1)
  w.run(3) h.eq(#w.told, 0) w.objs[7].active = true w.run(1) h.eq(w.told[1], 7)
  w.done()
end

function T.the_others_copy_loses_what_came_off()
  local w = world()
  w.theirs = { ['1-0'] = 5 }
  convoy.hear('1-0|{"o":["/hood/"],"w":[]}') w.run(1)                -- (told before the car is there)
  w.put(5) w.run(1)
  h.eq(w.objs[5].alpha.hood_m, 0) h.eq(w.objs[5].alpha.door_m, nil)
  w.objs[5].alpha.hood_m = 1 w.run(1) h.eq(w.objs[5].alpha.hood_m, 0, 'shown by somebody else: hidden again')
  w.put(5) w.run(1) h.eq(w.objs[5].alpha.hood_m, 0, 'made anew over here: still off')
  convoy.hear('1-0|{"o":["/door/"],"w":[]}') w.run(1)
  h.eq(w.objs[5].alpha.hood_m, 1) h.eq(w.objs[5].alpha.door_m, 0)
  convoy.left(1) w.run(1) local _, theirs = convoy._state() h.eq(next(theirs), nil)
  w.done()
end

function T.dents_go_once_its_at_rest()
  local w = world()
  w.put(1, { owner = 'you' }) w.no[1] = '0-1' w.objs[1].v = 20 w.run(3)
  h.eq(#w.objs[1].lua, 0, 'on its way') w.objs[1].v = 0 w.run(3) h.eq(#w.objs[1].lua, 1, 'asked once')
  convoy.says(1, '{"n":{},"t":[]}') w.run(1) h.eq(#w.sent, 0, 'straight: nothing to say')
  w.objs[1].v = 20 w.run(1) w.objs[1].v = 0 w.run(1) h.eq(#w.objs[1].lua, 2)
  convoy.says(1, '{"n":{"f1l":[12,-30,4]},"t":["a|b"]}') w.run(2) h.eq(#w.sent, 1)
  convoy.says(1, '{"n":{"f1l":[14,-29,4],"f2l":[9,9,9]},"t":["a|b"]}') w.run(2) h.eq(#w.sent, 1, 'the same dent, a hair off')
  convoy.joined() w.run(1) h.eq(#w.sent, 2)
  w.run(convoy.AGAIN_S) h.eq(#w.objs[1].lua, 3, 'looked at again now and then')
  convoy.says(1, '{"n":{},"t":["a|b"]}') w.run(1) h.eq(#w.sent, 3, 'pulled straight')
  -- ... and onto the copy, when that stands
  w.theirs = { ['1-0'] = 5 } w.put(5) w.objs[5].v = 9
  convoy.hear((w.sent[1]:gsub('^0%-1', '1-0'))) w.run(4) h.eq(#w.objs[5].lua, 0)
  w.objs[5].v = 0 w.run(4) h.eq(#w.objs[5].lua, 1) assert(w.objs[5].lua[1]:find('f1l') and w.objs[5].lua[1]:find('a|b', 1, true))
  convoy.reset(5) w.run(4) h.eq(#w.objs[5].lua, 2, 'set back whole: once more')
  -- (nothing that isn't a joint's name or a length gets into a car's Lua)
  local s = convoy.shape({ n = { ['x") os.exit()'] = { 1, 2, 3 }, a = { 1, 2 }, b = { 1, 2, 9e9 }, c = { 1, 2, 3 } }, t = { 'a|b', 7, 'x y' } })
  h.eq(#s.t, 1) h.eq(next(s.n), 'c') h.eq(next(s.n, 'c'), nil)
  w.done()
end

return T
