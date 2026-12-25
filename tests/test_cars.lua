-- A car made anew (trip/cars.lua): its parts tree, the latches of its open lids, and what is done when it comes out of it torn.
local cars = require('beamngFishing/trip/cars')
local h = require('helpers')
local T = {}

local function tree()
  return { chosenPartName = 'car', path = '/', children = { body = { path = '/body/', chosenPartName = 'body', children = {
    hood = { path = '/body/hood/', chosenPartName = 'hood_a', children = { scoop = { path = '/body/hood/scoop/', chosenPartName = 'scoop_a' } } },
    door = { path = '/body/door/', chosenPartName = 'door_a' } } } } }
end

function T.a_change_and_what_differs_after_it()
  local t = cars.change(tree(), { ['/body/hood/'] = '', ['/body/door/'] = { chosenPartName = 'door_b', children = { glass = { chosenPartName = 'glass_b' } } } })
  h.eq(cars.slot(t, '/body/hood/').chosenPartName, '')
  assert(cars.slot(t, '/body/hood/').children == nil, 'nothing hangs in an empty slot')
  local d = cars.diff(t, tree())
  h.eq(d['/body/hood/'], '') h.eq(d['/body/door/'], 'door_b') h.eq(d['/body/door/glass/'], 'glass_b')
  -- (the record's word alone makes the same car again)
  h.eq(next(cars.diff(cars.change(tree(), d), t)), nil)
end

function T.an_open_lid_is_made_without_its_first_catch()
  local function car()
    return { hoodLatch = { couplerNodes = { { 'cid1', 'cid2', 'autoCouplingRadius', 'couplingStartRadius', 'breakGroup' }, { 'h8', 'f7', 0.01, 0.1, 'hood' }, { 'h9', 'f9', 0.01, 0.1, 'hood' } } },
      doorLatch = { couplerNodes = { { 'cid1', 'cid2', 'couplingStartRadius' }, { 'd1', 'p1', 0.1 } } }, engine = { x = 1 } }
  end
  local d = car()
  h.eq(cars.unlatched(d, { hoodLatch = true, notThere = true, engine = true }), 2)
  h.eq(d.hoodLatch.couplerNodes[2][4], false) h.eq(d.hoodLatch.couplerNodes[3][4], false)
  h.eq(d.hoodLatch.couplerNodes[2][5], 'hood', 'the rest of the row stays')
  h.eq(d.hoodLatch.couplerNodes[1][4], 'couplingStartRadius', 'the heading too')
  h.eq(d.doorLatch.couplerNodes[2][3], 0.1, 'a shut one still catches')
  h.eq(cars.unlatched(car(), nil), 0)
  h.eq(cars.unlatched(car(), {}), 0)
end

function T.a_car_that_comes_out_torn_is_made_again_then_gets_its_parts_back()
  local wheel = { change = { gone = { RR = true } } }
  h.eq(cars.remedy(wheel, { broken = 0, torn = 0 }), nil)
  h.eq(cars.remedy(wheel, { broken = 3, torn = 0 }), nil, 'a joint or two by a thread')
  h.eq(cars.remedy(wheel, { broken = 90, torn = 83 }), nil, 'a wreck may lose a few more')
  h.eq(cars.remedy(wheel, { broken = 97, torn = 0 }), 'again')
  wheel.tries = 1
  h.eq(cars.remedy(wheel, { broken = 97, torn = 0 }), 'back')
  h.eq(cars.remedy(wheel, { broken = 0, torn = 0 }), nil, 'better the second time: done')
  wheel.back = true
  h.eq(cars.remedy(wheel, { broken = 97, torn = 0 }), nil, 'no end to it otherwise')
  -- (when it knows what tore, it's worth another try without that)
  h.eq(cars.remedy({ tries = 1, change = { gone = {} } }, { broken = 9, torn = 0, tore = { glass = true } }), 'again')
  h.eq(cars.remedy({ tries = 2, change = { gone = {} } }, { broken = 9, torn = 0, tore = { glass = true } }), 'back')
  h.eq(cars.remedy({ change = {}, spawned = true, tries = 1 }, { broken = 97, torn = 0 }), nil, 'a car just put there has nothing to go back to')
  h.eq(cars.remedy({ change = {} }, { why = 'no shape', broken = 97, torn = 0 }), nil)
end

-- (the game's own helpers, as far as they're asked for here)
function deepcopy(t)
  if type(t) ~= 'table' then return t end
  local o = {}
  for k, x in pairs(t) do o[k] = deepcopy(x) end
  return o
end
serialize = serialize or function() return '{}' end
quatFromDir = quatFromDir or function() return { x = 0, y = 0, z = 0, w = 1 } end

-- One car in the world, and what's said to it. It answers when the test says so.
local function world()
  local stubs = require('stubs')
  local w = { said = {}, made = 0, says = {}, touched = 0 }
  local config = { partConfigFilename = 'vehicles/car/base.pc', partsTree = tree(), model = 'car' }
  local o = { getId = function() return 9 end, getJBeamFilename = function() return 'car' end, queueLuaCommand = function(_, s) w.said[#w.said + 1] = s end,
    getPosition = function() return vec3(100, 50, 3) end, getDirectionVector = function() return vec3(0, 1, 0) end, getDirectionVectorUp = function() return vec3(0, 0, 1) end }
  w.old = { be = be, core_vehicle_manager = core_vehicle_manager, core_vehicle_partmgmt = core_vehicle_partmgmt, core_vehicles = core_vehicles, FS = FS }
  be = { getObjectByID = function(_, id) return id == 9 and not w.gone and o or nil end }
  core_vehicle_manager = { getVehicleData = function() return { config = config } end }
  package.loaded['jbeam/loader'] = { loadJbeamOnlyConfig = function() return { partsTree = tree() } end }
  core_vehicle_partmgmt = { buildConfigFromString = function() return {} end, setConfigOfVehicle = function(_, c) w.made = w.made + 1 config = c c.model = 'car' end }
  FS = { fileExists = function(_, f) return stubs.files[f] ~= nil end, removeFile = function(_, f) stubs.files[f] = nil end, findFiles = function() return {} end }
  cars.setup({ emit = function(name) w.last = name end, area = function() return nil end, folder = function() return '/road/' end, touch = function() w.touched = w.touched + 1 end })
  cars.say = function(s) w.says[#w.says + 1] = s end
  w.rec = cars.adopt(9, { id = 'mine1', owner = 'you', model = 'car', config = 'base' })
  function w.token() local t for k = #w.said, 1, -1 do t = w.said[k]:match('restore%(".-","(.-)"') or w.said[k]:match('save%(".-","(.-)"') if t then return t end end end
  function w.saved(more)
    local file, t = w.said[#w.said]:match('save%("(.-)","(.-)"')
    w.file = file
    stubs.files[file] = { v = 2, nodes = { b1 = { 0.2, 0, 0 } }, beams = {}, torn = { 'b1|b2' }, cut = { nodes = {}, beams = {}, torn = {}, cond = {} } }
    local d = { saved = t, torn = 1, lift = 0.28 }
    for k, x in pairs(more or {}) do d[k] = x end
    cars.says(9, d)
  end
  function w.run(s) for _ = 1, s * 50 do cars.update(0.02) end end
  function w.config() return config end
  function w.back() for k, x in pairs(w.old) do _G[k] = x end cars.say = nil end
  w.files = stubs.files
  return w
end
local function asks(w) local n = 0 for _, s in ipairs(w.said) do if s:find('bfishShop.restore', 1, true) then n = n + 1 end end return n end

function T.a_car_that_comes_late_gets_its_shape_all_the_same()
  local w = world()
  local got, a
  cars.rebuild(9, { gone = { RR = true }, cut = { wheel = 'RR' }, lift = 0.28 }, function(ok, d) got, a = ok, d end)
  w.saved()
  w.run(1)
  assert(asks(w) >= 45, 'every frame at first: ' .. asks(w))
  w.run(3.5)
  assert(asks(w) < 80, 'then now and then: ' .. asks(w)) h.eq(got, nil) h.eq(w.says[1], 'Please wait...') h.eq(#w.says, 1)
  w.run(1)
  h.eq(got, true, 'the wheel is his, whatever becomes of the car') assert(a.cut and a.late)
  h.eq(w.rec.gone.RR, true, 'and the record knows it is off') h.eq(w.rec.shape, '/road/cars/mine1.json') assert(w.files[w.rec.shape].nodes.b1)
  h.eq(w.rec.owed.gone.RR, true) h.eq(w.touched, 1)
  w.run(16)
  assert(cars.busy(9)) h.eq(w.made, 1, 'it is still waited for, not made again')
  got = nil
  cars.says(9, { begun = w.token() })
  local n = asks(w)
  w.run(1)
  h.eq(asks(w), n, 'it has begun: not asked any more')
  cars.says(9, { restored = w.token(), broken = 1, torn = 1, off = 0.001 })
  h.eq(cars.busy(9), false) h.eq(got, nil, 'the wheel is not handed out twice') h.eq(w.last, 'carRebuilt')
  w.back()
end

function T.one_that_flies_apart_is_made_once_more_and_tamer()
  local w = world()
  local n, ret = 0, {}
  cars.rebuild(9, { gone = { RR = true } }, function(ok) n = n + (ok and 1 or 100) end)
  w.saved()
  w.run(0.1)
  cars.says(9, { begun = w.token() })
  cars.unstable(9, ret)
  h.eq(ret.instabilityHandled, true, 'the game would set it back whole')
  w.run(0.1)
  h.eq(w.made, 2) assert(w.said[#w.said]:find('tame=1'), w.said[#w.said])
  cars.says(9, { begun = w.token() }) cars.says(9, { reset = w.token() })
  w.run(0.1)
  h.eq(w.made, 3) assert(w.said[#w.said]:find('tame=2'))
  cars.says(9, { begun = w.token() }) cars.says(9, { restored = w.token(), broken = 1, torn = 1 })
  h.eq(n, 1) h.eq(cars.busy(9), false)
  ret = {}
  cars.unstable(9, ret)
  h.eq(ret.instabilityHandled, nil, 'not ours to deal with later')
  w.back()
end

function T.one_that_never_answers_is_owed_its_shape()
  local w = world()
  local n = 0
  cars.rebuild(9, { parts = { ['/body/hood/'] = '' }, add = { { path = '/body/door/' } } }, function(ok) n = n + (ok and 1 or 100) end)
  w.saved()
  w.run(4 * cars.AGAIN_S + 5)
  h.eq(w.made, 1 + cars.SHAKES) h.eq(cars.busy(9), false) h.eq(n, 1)
  h.eq(w.rec.parts['/body/hood/'], '', 'made of what it is made of now') h.eq(w.rec.owed.add[1].path, '/body/door/')
  -- what stands there isn't it: nothing is written down from it
  local file, said = w.files[w.rec.shape], #w.said
  local read
  cars.read(9, function(r) read = r end)
  h.eq(read, w.rec) h.eq(#w.said, said) h.eq(w.files[w.rec.shape], file)
  h.eq(w.files[w.file], nil, 'the one on the way is used up')
  w.back()
end

function T.one_that_never_writes_its_shape_down_is_left_alone()
  local w = world()
  local ok, why
  cars.rebuild(9, { gone = { RR = true } }, function(o, a) ok, why = o, a end)
  w.run(cars.WAIT_S + 0.1)
  h.eq(ok, false) h.eq(w.made, 0) assert(not why:find('answer') and why:find('try again'), why)
  h.eq(w.rec.gone, nil)
  w.back()
end

function T.what_was_torn_off_and_lies_far_behind_is_off_the_car()
  local w = world()
  cars.rebuild(9, { gone = { RR = true } }, function() end)
  w.saved({ lost = { ['/body/hood/'] = true, ['/body/not_there/'] = true }, rolled = { FL = true } })
  local c = w.config()
  h.eq(cars.slot(c.partsTree, '/body/hood/').chosenPartName, '') h.eq(cars.slot(c.partsTree, '/body/door/').chosenPartName, 'door_a')
  h.eq(c.bfish.gone.FL, true) h.eq(c.bfish.gone.RR, true)
  w.back()
end

function T.a_wheel_out_of_sight_is_off_and_the_same_one_comes_back_at_once()
  local w = world()
  local alpha, got = {}, nil
  local o = be:getObjectByID(9)
  o.setMeshAlpha = function(_, x, m) alpha[m] = x end
  cars.hide(9, { id = 'wheel_FL', path = '/body/susp/', wheel = 'FL' }, { 'rim', 'tyre' }, function(ok, a) got = ok and a end)
  local file, t = w.said[#w.said]:match('snip%("(.-)","(.-)"')
  w.files[file] = { cut = { nodes = {}, beams = {}, torn = {}, cond = {} } }
  cars.says(9, { saved = t })
  assert(got and got.cut and got.mark) h.eq(alpha.rim, 0) h.eq(alpha.tyre, 0) h.eq(w.made, 0, 'the car is the same one')
  assert(w.said[#w.said]:find('hide%(nil,"FL",true%)'), w.said[#w.said])
  local _, gone = cars.truly(9, w.config())
  h.eq(gone.FL, true) h.eq((w.config().bfish or {}).gone, nil, 'the car itself knows nothing of it')
  h.eq(cars.show(9, 'wheel_FL', 'another'), false) h.eq(cars.show(9, 'wheel_FR', got.mark), false) h.eq(cars.show(9, 'wheel_FL', nil), false)
  local sat = nil                                       -- (the game's own dummies, kept out of sight, came along with a seat's meshes)
  gameplay_seatOccupants = { refreshOccupantMeshes = function(id) sat = id end }
  h.eq(cars.show(9, 'wheel_FL', got.mark), true) h.eq(alpha.rim, 1) h.eq(cars.hidden(9), nil) h.eq(sat, 9, 'who could sit in it is out of sight again')
  gameplay_seatOccupants = nil
  h.eq(cars.show(9, 'wheel_FL', got.mark), false, 'once')
  w.back()
end

function T.what_is_out_of_sight_is_truly_gone_when_the_car_is_made_anew()
  local w = world()
  local o, at, mark = be:getObjectByID(9), vec3(100, 50, 3), nil
  o.setMeshAlpha, o.getPosition = function() end, function() return at end
  local function hide(u)
    cars.hide(9, u, { 'm' }, function(_, a) mark = a.mark end)
    local file, t = w.said[#w.said]:match('snip%("(.-)","(.-)"')
    w.files[file] = { cut = {} }
    cars.says(9, { saved = t })
  end
  hide({ id = 'wheel_FL', path = '/body/susp/', wheel = 'FL' }) hide({ id = 'bonnet', path = '/body/hood/' })
  cars.rebuild(9, { gone = { RR = true } }, function() end)
  w.saved()
  local c = w.config()
  h.eq(c.bfish.gone.FL, true) h.eq(c.bfish.gone.RR, true) h.eq(cars.slot(c.partsTree, '/body/hood/').chosenPartName, '')
  h.eq(cars.hidden(9), nil)
  cars.says(9, { begun = w.token() }) cars.says(9, { restored = w.token(), broken = 1, torn = 1 })
  -- driven off with a bumper out of sight: it may have been hit since, so the part goes on the long way
  hide({ id = 'bumper_F', path = '/body/door/' })
  at = vec3(140, 50, 3)
  h.eq(cars.show(9, 'bumper_F', mark), false)
  -- one that hung by a thread is bolted on properly, the long way
  cars.rebuild(9, {}, function() end) w.saved()
  cars.says(9, { begun = w.token() }) cars.says(9, { restored = w.token(), broken = 1, torn = 1 })
  cars.hide(9, { id = 'bumper_F', path = '/body/door/' }, { 'm' }, function(_, a) mark = a.mark end)
  local file, t = w.said[#w.said]:match('snip%("(.-)","(.-)"')
  w.files[file] = { cut = { loose = 3 } }
  cars.says(9, { saved = t })
  h.eq(cars.show(9, 'bumper_F', mark), false)
  w.back()
end

function T.a_car_you_worked_on_is_written_down()
  local w = world()
  local shop = require('beamngFishing/trip/workshop')
  local o = be:getObjectByID(9)
  o.setMeshAlpha = function() end
  shop.dev.ctx({ touch = function() w.touched = w.touched + 1 end })
  cars.hide(9, { id = 'wheel_FL', path = '/body/susp/', wheel = 'FL' }, { 'rim' }, function() end)
  local file, t = w.said[#w.said]:match('snip%("(.-)","(.-)"')
  w.files[file] = { cut = {} }
  cars.says(9, { saved = t })
  h.eq(w.rec.gone, nil)
  shop.written(9)
  h.eq(w.rec.gone.FL, true, 'at once: the game may be closed the next moment') h.eq(w.touched, 1)
  -- and its shape when it has come to rest
  shop.dev.writing(shop.WRITE_S - 0.1)
  assert(not w.said[#w.said]:find('bfishShop.save', 1, true))
  shop.dev.writing(0.2)
  assert(w.said[#w.said]:find('bfishShop.save("/road/cars/mine1.json"', 1, true), w.said[#w.said])
  -- somebody else's car isn't ours to write down
  w.rec.owner, w.rec.gone = 'wreck', nil
  shop.written(9)
  h.eq(w.rec.gone, nil)
  shop.dev.ctx(nil)
  w.back()
end

function T.one_put_on_its_stands_and_made_once_more_is_still_on_them()
  local w = world()
  core_vehicles = { spawnNewVehicle = function() return be:getObjectByID(9) end, getModel = function() return {} end }
  w.files['/road/cars/mine1.json'] = { v = 2, nodes = {}, beams = {}, torn = {}, latches = { hoodLatch = 'detached' }, lift = 0.28 }
  w.rec.shape = '/road/cars/mine1.json'
  w.rec.at = { x = 100, y = 50, z = 3, shaped = true }
  h.eq(cars.spawn(w.rec), 9)
  cars.lift(9, 0.28)
  w.run(cars.LAND_S + 0.1)
  assert(w.said[#w.said]:find('lift=0.280,landed=true', 1, true), w.said[#w.said])
  cars.says(9, { begun = w.token() })
  cars.says(9, { restored = w.token(), broken = 40, torn = 0 })       -- (something stood there: it's made once more)
  h.eq(w.made, 1)
  w.run(0.1)
  assert(w.said[#w.said]:find('lift=0.280', 1, true), w.said[#w.said])
  w.back()
end

function T.what_tore_is_put_as_the_model_has_it_and_known_from_then_on()
  local w = world()
  local real, sent = serialize, nil
  serialize = function(t) sent = t return '{}' end
  cars.rebuild(9, { gone = { RR = true } }, function() end)
  w.saved() w.run(0.1)
  assert(not w.said[#w.said]:find('leave='), 'nothing is known of it yet')
  cars.says(9, { begun = w.token() })
  cars.says(9, { restored = w.token(), broken = 12, torn = 1, tore = { car_glass = true, car_spoiler = true } })
  w.run(0.1)
  h.eq(w.made, 2) assert(w.said[#w.said]:find('leave=')) h.eq(sent.car_spoiler, true)
  cars.says(9, { begun = w.token() }) cars.says(9, { restored = w.token(), broken = 1, torn = 1 })
  h.eq(cars.busy(9), false)
  -- the next one of its kind has it from the start
  sent = nil
  cars.rebuild(9, { gone = { RL = true } }, function() end)
  w.saved() w.run(0.1)
  assert(sent and sent.car_glass and sent.car_spoiler)
  serialize = real
  w.back()
end

-- A door taken off without the car made anew stops being a door: its handles go, and the lever that works its latch; back it comes with the car made anew only.
function T.a_door_out_of_sight_has_no_handle()
  local w = world()
  local o, got = be:getObjectByID(9), nil
  o.setMeshAlpha = function() end
  cars.hide(9, { id = 'door_FL', path = '/body/door/' }, { 'm' }, function(ok, a) got = ok and a end, true)
  local file, t = w.said[#w.said]:match('snip%("(.-)","(.-)"')
  w.files[file] = { cut = { nodes = {} } }
  cars.says(9, { saved = t })
  assert(got and got.cut) h.eq(got.mark, nil) h.eq(cars.show(9, 'door_FL', nil), false) h.eq(cars.show(9, 'door_FL', got.mark), false)
  assert(w.said[#w.said]:find('hide%("/body/door/",nil,true,true%)'), w.said[#w.said])
  assert(cars.hidden(9).door_FL)
  w.back()
  local d = { controller = { { name = 'door_L_coupler', partPath = '/body/door/' }, { name = 'hood_latch', partPath = '/body/hood/' } },
    triggers = { [0] = { cid = 0, abid = 0, partPath = '/body/door/' }, { cid = 1, abid = 1, partPath = '/body/hood/' }, { cid = 2, abid = 2, partPath = '/body/' }, { cid = 3, abid = 3, partPath = '/body/' } },
    triggerEventLinksDict = { [2] = { action0 = { { inputAction = 'lever' } } }, [3] = { action0 = { { inputAction = 'horn' } } } },
    inputActions = { lever = { onDown = "controller.getControllerSafe('hood_latch').toggleGroup()" }, horn = { onDown = 'electrics.horn(true)' } } }
  h.eq(table.concat(cars.handlesOf(d, '/body/door/'), ' '), '0') h.eq(table.concat(cars.handlesOf(d, '/body/hood/'), ' '), '1 2', 'and the lever inside')
  h.eq(#cars.handlesOf({}, '/body/'), 0)
end

-- A wreck comes back into view with all of its meshes shown at once: what came off it and is only out of sight stays so. And after BeamNG.Earth's origin moved such a part goes on the long way.
function T.what_is_off_stays_out_of_sight()
  local w = world()
  local alpha, mark, o = {}, nil, be:getObjectByID(9)
  o.setMeshAlpha, o.getMeshAlpha = function(_, x, m) alpha[m] = x end, function(_, m) return alpha[m] end
  cars.hide(9, { id = 'bumper_F', path = '/body/door/' }, { 'bumper' }, function(_, a) mark = a.mark end)
  local file, t = w.said[#w.said]:match('snip%("(.-)","(.-)"')
  w.files[file] = { cut = {} }
  cars.says(9, { saved = t })
  h.eq(alpha.bumper, 0) alpha.bumper = 1 cars.update(0.1) cars.update(cars.SEE_S) h.eq(alpha.bumper, 0)
  alpha.bumper = 1 cars.unseen(9) h.eq(alpha.bumper, 0, 'asked for') cars.unseen(12)
  cars.rebased() h.eq(cars.show(9, 'bumper_F', mark), false)
  w.back()
end

return T
