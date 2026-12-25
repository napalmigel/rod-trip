-- The third scenario of cars_together.py (--scenario tools/dev/wreck_together.lua --map utah): 'a' drives a wreck off, 'b' sees its own copy of it go and a's car come; then both sit in one wreck at once: one of
-- them gets it. ROLE is put before this by the script.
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
  t.till('the other one is on the road', function() return next(core().trip.shared.commons.others()) end, 60)
  local world = core().trip.dev.world
  local function state() return core().trip.current().areas.world end
  -- (the same ones in both games: the plan is one)
  local from, l = vec3(771, -149, 144), {}
  for id, w in pairs(state().wrecks) do
    local p = w.place
    if w.state == 'abandoned' and p and p.kind == 'roadside' then l[#l + 1] = { id = id, d = (vec3(p.x, p.y, p.z) - from):length(), model = w.model } end
  end
  table.sort(l, function(p, q) if p.d ~= q.d then return p.d < q.d end return p.id < q.id end)
  local function go(id)
    local p = state().wrecks[id].place
    local side = vec3(p.dx, p.dy, 0):normalized():cross(vec3(0, 0, 1)) * (ROLE == 'a' and 3 or -3)
    for _, m in ipairs({ 40, 1 }) do
      local q = vec3(p.x, p.y, p.z) + side * m
      q.z = be:getSurfaceHeightBelow(vec3(q.x, q.y, p.z + 6)) + 0.7
      if not walk.isWalking() then walk.setWalkingMode(true) end
      core().trip.dev.career.doors.move(spawn.safeTeleport, getPlayerVehicle(0), q, nil, nil, nil, nil, false)
      t.wait(3)
      t.till('wreck ' .. id .. ' stands there', function() local m = world.made()[id] return m and m.step == 'out' and m.vid end, m > 1 and 12 or 25)
    end
    return world.made()[id].vid
  end
  local function push(id, s)                             -- (rolled along, as on a slope)
    for _ = 1, s * 20 do
      local o = be:getObjectByID(id)
      if not o then return end
      local f = vec3(o:getDirectionVector()) * 3
      o:applyClusterVelocityScaleAdd(-1, 0, f.x, f.y, 0.3)
      t.wait(0.05)
    end
  end
  local function report(id, vid)
    local rec = core().trip.dev.career.state().mine[id] or cars.of(vid)
    vid = rec and rec.vid or vid                         -- (one the server wouldn't have was put back: another vehicle)
    local you = getPlayerVehicle(0)
    t.say('you sit in it: %s', tostring(you ~= nil and you:getId() == vid))
    t.say('%s: on the road\'s list %s, its car here %s, owner %s, the server calls it %s, you walk %s', id, tostring(state().wrecks[id] ~= nil), tostring(be:getObjectByID(vid) ~= nil), tostring(rec and rec.owner),
      tostring(rec and session.carNo(vid)), tostring(walk.isWalking()))
    local n = 0
    for no, v in pairs(MPVehicleGE.getVehicles()) do
      if not v.isLocal and v.jbeam ~= 'unicycle' then
        local o = be:getObjectByID(v.gameVehicleID)
        local _, seen = R('trip/convoy')._state()
        if o then where('  of the other: ' .. no .. ' ' .. tostring(v.jbeam) .. ', dents ' .. tostring(seen[no] and seen[no].worn and #seen[no].shape), o) end
      end
    end
  end
  local one, two = l[1].id, l[2].id
  t.say('the first: %s %s, the second: %s %s', one, l[1].model, two, l[2].model)
  local vid = go(one)
  where('it stands', be:getObjectByID(vid))
  local function both()                                  -- (the other one stands here too, and then the clock of this PC)
    t.till('both here', function()
      for _, v in pairs(MPVehicleGE.getVehicles()) do
        local o = not v.isLocal and v.jbeam == 'unicycle' and be:getObjectByID(v.gameVehicleID)
        if o and (o:getPosition() - getPlayerVehicle(0):getPosition()):length() < 12 then return true end
      end
    end, 90)
    t.wait(2)
    while os.time() % 8 ~= 0 do t.wait(0.05) end
  end
  both()
  if ROLE == 'a' then
    walk.getInVehicle(be:getObjectByID(vid))
    t.wait(1)
    push(vid, 3)
  else t.wait(4) end
  t.wait(9)
  report(one, vid)
  if ROLE == 'b' then
    local o = nil
    for no, v in pairs(MPVehicleGE.getVehicles()) do if not v.isLocal and v.jbeam ~= 'unicycle' and no ~= '0-1' then o = be:getObjectByID(v.gameVehicleID) end end
    if o then
      walk.setRot((o:getPosition() - getPlayerVehicle(0):getPosition()):normalized(), vec3(0, 0, 1))
      t.wait(1)
      t.shot('wreck_theirs')
    end
  end
  count()
  if ROLE == 'a' then walk.setWalkingMode(true, nil, nil, true) t.wait(1) end
  vid = go(two)
  both()
  walk.getInVehicle(be:getObjectByID(vid))
  t.wait(1)
  push(vid, 3)
  t.wait(8)
  report(two, vid)
  count()
  local mine_ = {}
  for id in pairs(core().trip.dev.career.state().mine) do mine_[#mine_ + 1] = id end
  table.sort(mine_)
  t.say('my cars: %s', table.concat(mine_, ' '))
end
-- (off the server at the end, whatever came of it: while a game is on one its MCP server is off)
bfScript(function(t)
  local ok, err = xpcall(function() round(t) end, debug.traceback)
  if not ok then t.say('BROKE OFF: %s', tostring(err)) end
  t.wait(ROLE == 'a' and 25 or 1)
  MPCoreNetwork.leaveServer(false)
end)
