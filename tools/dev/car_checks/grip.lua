-- how a car pulls away and stops with less air, on each ground: every ground model is made that one for the moment. G.id: the car; G.list = { { model, k }, ... }. Lines in G.out
G = G or {}
local gms = core_environment.groundModels
local function ground(name) for k, g in pairs(gms) do be:setGroundModel(k, (name and gms[name] or g).cdata) end end
G.ground = ground
local o = be:getObjectByID(G.id)
local function car(s) o:queueLuaCommand(s) end
if not G.dir then                                      -- (the flattest 85 m from G.at)
  local best
  for i = 1, 72 do
    local a = i / 72 * 2 * math.pi
    local d, last, worst = vec3(math.cos(a), math.sin(a), 0), nil, 0
    for r = -3, 85, 2 do
      local p = G.at + d * r
      local h = be:getSurfaceHeightBelow(vec3(p.x, p.y, G.at.z + 1.5))
      if not h or h < -1e5 then worst = 9 break end
      if last then worst = math.max(worst, math.abs(h - last)) end
      last = h
      if castRayStatic and r > 0 and castRayStatic(vec3(p.x, p.y, h + 0.6), d, 2) < 2 then worst = 9 break end
    end
    if not best or worst < best[1] then best = { worst, d } end
  end
  G.dir, G.steep = best[2], best[1]
end
car("if not bfishTyre then extensions.load('bfishTyre') end")
local function place()
  local q = quatFromDir(G.dir * -1, vec3(0, 0, 1))
  o:setPositionRotation(G.at.x, G.at.y, be:getSurfaceHeightBelow(vec3(G.at.x, G.at.y, G.at.z + 1.5)) + 0.35, q.x, q.y, q.z, q.w)
end
G.out, G.i, G.step, G.t = {}, 1, 'put', 0
local from, away, top
local function speed() return o:getVelocity():length() end
beamngFishingProbe = { tick = function(dt)
  local r = G.list[G.i]
  if not r then beamngFishingProbe = nil ground(nil) car("input.event('throttle',0,1) input.event('brake',0,1) input.event('parkingbrake',1,1)") G.done = true return end
  G.t = G.t + dt
  local pos = vec3(o:getPosition())
  local function go(step) G.step, G.t = step, 0 end
  if G.step == 'put' then
    ground(nil) car("input.event('throttle',0,1) input.event('brake',0,1) input.event('parkingbrake',1,1)") place()
    car(string.format("bfishTyre.set({FL=%f,FR=%f,RL=%f,RR=%f},{})", r[2], r[2], r[2], r[2]))
    go(r[3] and 'again' or 'still')
  elseif G.step == 'still' and G.t > 2.2 then ground(r[1]) from = pos car("input.event('parkingbrake',0,1) input.event('throttle',1,1)") go('away')
  elseif G.step == 'away' and G.t > 4 then
    away, top = (pos - from):length(), speed()
    ground(nil) car("input.event('throttle',0,1) input.event('parkingbrake',1,1)") place() car(string.format("bfishTyre.set({FL=%f,FR=%f,RL=%f,RR=%f},{})", r[2], r[2], r[2], r[2])) go('again')
  elseif G.step == 'again' and G.t > 2.2 then car("input.event('parkingbrake',0,1) input.event('throttle',1,1)") go('up')
  elseif G.step == 'up' and (speed() > 11.1 or G.t > 9) then car("local w = v.data.wheels[0] obj:queueGameEngineLua(string.format('G.pa = %.0f', (obj:getGroupPressure(v.data.pressureGroups[w.pressureGroup]) - 101325) / 1000))") G.v = speed() ground(r[1]) from = pos car("input.event('throttle',0,1) input.event('brake',1,1)") go('stop')
  elseif G.step == 'stop' and (speed() < 0.4 or G.t > 10) then
    G.out[#G.out + 1] = string.format('%s %.2f (%s kPa): %.1f m in 4 s (%.0f km/h), stops from %.0f in %.1f m%s', r[1], r[2], tostring(G.pa), away or 0, (top or 0) * 3.6, G.v * 3.6, (pos - from):length(), G.t > 10 and ' and slides on at ' .. math.floor(speed() * 3.6) or '')
    G.i = G.i + 1 go('put')
  end
end }
return string.format('dir %.2f %.2f, steepest step %.2f m in 2 m; %d runs', G.dir.x, G.dir.y, G.steep or -1, #G.list)
