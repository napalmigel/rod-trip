-- The second scenario of cars_together.py (--scenario tools/dev/ride_together.lua --map utah): both begin the road through the start window's word; 'a' drives, 'b' rides along, gets out where
-- the car is; what stands about of BeamMP's is counted. ROLE is put before this by the script.
local function core() return beamngFishing_core end
local function R(n) return require('beamngFishing/' .. n) end
local function round(t)
  t.wait(ROLE == 'b' and 4 or 0.5)
  MPCoreNetwork.connectToLauncher(true)
  t.till('the launcher answers', MPCoreNetwork.isLauncherConnected, 15)
  t.wait(1)
  MPCoreNetwork.connectToServer('127.0.0.1', '30814', 'here', true)
  t.till('on the server', function() return MPCoreNetwork.isMPSession() and not MPCoreNetwork.isGoingMPSession() end, 120)
  if not t.till('our plugin answers', function() return core() and core().session.status == 'together' end, 60) then error('not together') end
  t.say('you: %s, walking %s, the window is up: %s', tostring(getPlayerVehicle(0) and getPlayerVehicle(0):getJBeamFilename()), tostring(gameplay_walk.isWalking()), tostring(core().first.on and core().first.on()))
  t.wait(3)
  t.shot('join_' .. ROLE)
  t.say('later: you %s, walking %s, offer %s', tostring(getPlayerVehicle(0) and getPlayerVehicle(0):getJBeamFilename()), tostring(gameplay_walk.isWalking()), dumps(core().trip.shared.offer))
  t.till('on my feet by itself', function() return getPlayerVehicle(0) ~= nil and gameplay_walk.isWalking() end, 10)
  t.wait(3)
  t.shot('window_' .. ROLE)
  t.say('the screen: %s', tostring(ui_router and ui_router.getCurrentRoute and dumps(ui_router.getCurrentRoute()) or '?'):sub(1, 200))
  if ROLE == 'b' then t.wait(20) end
  t.till('the road is asked for', function() return core().trip.shared.offer ~= nil and core().first.choose('fair') end, 30)
  if not t.till('on the road', function() return core().trip.active() and core().trip.shared.state == 'on' and not core().trip.blind() end, 60) then error('no road: ' .. tostring(core().trip.shared.state)) end
  t.wait(3)
  local cars, session, trunk = R('trip/cars'), core().session, R('trunk')
  local function mine() for id, r in pairs(cars.all()) do if r.owner == 'you' then return r, be:getObjectByID(id) end end end
  local function theirs()
    for id, v in pairs(MPVehicleGE.getVehicles()) do
      if not v.isLocal and v.jbeam and v.jbeam ~= 'unicycle' and v.isSpawned then local o = be:getObjectByID(v.gameVehicleID) if o then return o, id end end
    end
  end
  local function count()
    local n, wrecks, told = {}, 0, 0
    for id, v in pairs(MPVehicleGE.getVehicles()) do n[#n + 1] = id .. ' ' .. tostring(v.jbeam) .. (v.isLocal and ' mine' or '') end
    for id, r in pairs(cars.all()) do if r.owner == 'world' then wrecks = wrecks + 1 if session.carNo(id) then told = told + 1 end end end
    table.sort(n)
    t.say('BeamMP has: %s; wrecks standing here %d, BeamMP told of %d', table.concat(n, ', '), wrecks, told)
  end
  local function where(what, o)
    local p = o and o:getPosition()
    t.say('%s: %s', what, p and string.format('%.1f %.1f %.1f, %.1f m/s', p.x, p.y, p.z, o:getVelocity():length()) or 'none')
  end
  local rec, car = mine()
  t.say('my car: %s, the server calls it %s', tostring(rec and rec.model), tostring(rec and session.carNo(rec.vid)))
  t.wait(4)
  count()
  local walk = gameplay_walk
  if ROLE == 'a' then
    t.till('the friend is on the road', function() return next(core().trip.shared.commons.others()) end, 60)
    t.wait(18)                                           -- (b walks over)
    t.till('i sit in my car', function() walk.getInVehicle(car) return getPlayerVehicle(0):getId() == car:getId() end, 10)
    t.wait(8)
    count()
    car:queueLuaCommand("controller.mainController.setGearboxMode('arcade') input.event('parkingbrake', 0, 2) electrics.setIgnitionLevel(3)")
    t.wait(3)
    where('before', car)
    car:queueLuaCommand("input.event('throttle', 0.5, 2)")
    for _ = 1, 6 do t.wait(1) where('i drive', car) end
    car:queueLuaCommand("input.event('throttle', 0, 2) input.event('brake', 1, 2)")
    t.wait(4)
    car:queueLuaCommand("input.event('brake', 0, 2) input.event('parkingbrake', 1, 2)")
    where('i stand', car)
    t.wait(14)
    walk.setWalkingMode(true, nil, nil, true)
    t.wait(3)
    t.say('taking off what i can: %s', tostring(R('trip/workshop').takeOff(rec.vid, 'bonnet', function(r, why) t.say('bonnet off: %s', tostring(r and r.name or why)) end)))
    t.wait(8)
    count()
  else
    local o = theirs()
    t.till('the friend\'s car is there', function() o = theirs() return o end, 40)
    where('it stands', o)
    where('i stand', getPlayerVehicle(0))
    t.say('it is %.1f m from mine', car and (car:getPosition() - o:getPosition()):length() or -1)
    -- to its passenger's door, and in, as F does
    local r = vec3(o:getDirectionVector()):cross(vec3(o:getDirectionVectorUp()))
    local p = vec3(o:getPosition()) + r * 2
    p.z = be:getSurfaceHeightBelow(vec3(p.x, p.y, p.z + 2)) + 0.6
    spawn.safeTeleport(getPlayerVehicle(0), p, nil, nil, nil, nil, false)
    walk.setRot(r * -1, vec3(0, 0, 1))
    t.wait(2)
    local card = R('trip/workshop')
    t.say('a word on working on it: %s', tostring(card.stuck(o:getId(), 'bonnet')))
    t.wait(10)
    t.say('in front of me: %s', tostring(walk.getVehicleInFront and walk.getVehicleInFront(0) and walk.getVehicleInFront(0):getId() == o:getId()))
    walk.toggleWalkingMode()
    t.wait(2)
    if getPlayerVehicle(0):getId() ~= o:getId() then walk.getInVehicle(o) t.wait(1) end
    t.say('i sit in it: %s, seat %s', tostring(getPlayerVehicle(0):getId() == o:getId()), dumps(gameplay_seatOccupants.getPlayerPresence(0)))
    for i = 1, 9 do t.wait(1) where('i ride', o) if i == 5 then t.shot('ride') end end
    t.say('stops as i see them: %s', tostring(#((core().trip.dev.career.state() or {}).road or { stops = {} }).stops))
    pcall(function() core().togglePhone() end)
    t.wait(2)
    t.shot('phone')
    pcall(function() core().uiClose() end)
    t.wait(5)
    walk.setWalkingMode(true, nil, nil, true)
    t.wait(2)
    where('i got out', getPlayerVehicle(0))
    where('the car', o)
    t.wait(10)
    local _, seen = R('trip/convoy')._state()
    for no, x in pairs(seen) do local l = {} for m in pairs(x.hidden or {}) do l[#l + 1] = m end t.say('%s hidden: %s', no, table.concat(l, ' ')) end
    count()
  end
end
-- (off the server at the end, whatever came of it: while a game is on one its MCP server is off)
bfScript(function(t)
  local ok, err = xpcall(function() round(t) end, debug.traceback)
  if not ok then t.say('BROKE OFF: %s', tostring(err)) end
  t.wait(ROLE == 'a' and 25 or 1)
  MPCoreNetwork.leaveServer(false)
end)
