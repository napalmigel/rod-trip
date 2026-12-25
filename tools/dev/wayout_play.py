"""The way out (trip/wayout.lua) in a test game of yours, with the real reset key: a wall that stood there (no card), set free, a wall out of nothing (card, R, as it was before: the same joints torn and
bent as before it), on its roof, you under the ground.
    python tools/dev/wayout_play.py NAME            some 2 minutes: slot.py take NAME --level utah --road first. It switches wayout.force on (the looks ahead, elsewhere only on BeamNG.Earth)
    python tools/dev/wayout_play.py NAME --town 240     on the planet, you in your car in a town: the game's own driver takes it round for so many s, turned about every 45; how often something new stands
                                                    on a ray ahead (and whether it was only the ground a ray grazed), each blow, each card
    python tools/dev/wayout_play.py NAME --crash 10     into so many walls that stood there, at 11 m/s: a card is a false one. Then --roll: on its side with a blow, three times: the same
    python tools/dev/wayout_play.py NAME --parked       the car left standing, you 12 m off, a wall through it: the card, and the car as it was
    python tools/dev/wayout_play.py NAME --house        on the planet: one of its own houses made solid when your car is 12 m off, as BeamNG.Earth does it
        ... --play --gear 2                         the car left in 2nd gear, its engine off, while it's put back; ... --shots DIR: pictures of the cards; ... --car pickup/CONFIG: a new road with that car first
    python tools/dev/wayout_play.py NAME --cost     what the car's memory of itself costs, ms
Its walls are taken away again; the car is made new first (the game's own reset), so not with a car somebody wants to keep."""
import pathlib
import subprocess
import sys
import time

from play_lib import Play

LIB = r'''
local H, C = _G.H, beamngFishing_core
local w = C.trip.dev.career.wayout
H.w = w
H.sit = function() local o = H.car() gameplay_walk.getInVehicle(o) return o ~= nil end
H.unwall = function()
  for _, name in ipairs(scenetree.findClassObjects('TSStatic') or {}) do
    if tostring(name):find('^bfTestWall') then local o = scenetree.findObject(name) if o then o:delete() end end
  end
  be:reloadCollision()
end
H.wall = function(m, of)
  local v = of or getPlayerVehicle(0)
  local f, p = vec3(v:getDirectionVector()), vec3(v:getPosition())
  f = vec3(f.x, f.y, 0):normalized()
  local at = p + f * m
  at.z = be:getSurfaceHeightBelow(vec3(at.x, at.y, at.z + 3))
  local o, q = createObject('TSStatic'), quatFromDir(f, vec3(0, 0, 1))
  o:setField('shapeName', 0, '/levels/Utah/art/shapes/misc/concrete_road_barrier_a.dae')
  o:setField('collisionType', 0, 'Visible Mesh Final')
  o:setPosRot(at.x, at.y, at.z, q.x, q.y, q.z, q.w)
  o.scale, o.canSave = vec3(3, 3, 3), false
  o:registerObject('bfTestWall' .. math.random(1e9))
  scenetree.MissionGroup:addObject(o.obj or o)
  be:reloadCollision()
end
-- out of gear, or left in H.gear, the engine off (its lever's turn was once taken for a joint's length: an engine off its mounts)
H.lever = function(v)
  v:queueLuaCommand(string.format([[
    input.event('parkingbrake', 0, 1)
    local g, m = %d, controller.mainController
    if g > 0 then electrics.setIgnitionLevel(0) if m.setGearboxMode then m.setGearboxMode('realistic') end end
    if m.shiftToGearIndex then m.shiftToGearIndex(g) end]], H.gear or 0))
end
-- a town's streets are short: 90 m of free, level way from a point of a road, whatever it leads over
H.free = function(p)
  for _, n in pairs(map.getMap().nodes) do
    local q = vec3(n.pos)
    if (q - p):length() < 450 then
      local g = H.top(q.x, q.y, q.z + 2)
      for i = 0, 15 do
        local d = vec3(math.cos(i * math.pi / 8), math.sin(i * math.pi / 8), 0)
        local side, ok = d:cross(vec3(0, 0, 1)), g > -1e8
        for _, k in ipairs({ -1.3, 0, 1.3 }) do for _, up in ipairs({ 0.6, 1.2 }) do ok = ok and H.cast({ q.x + side.x * k, q.y + side.y * k, g + up }, { d.x, d.y, 0 }, 90) >= 90 end end
        for m = 6, 90, 6 do ok = ok and math.abs(H.top(q.x + d.x * m, q.y + d.y * m, g + 2) - g) < 0.5 end
        if ok then return { q, q + d * 90, 90 } end
      end
    end
  end
end
-- on a straight of the nearest road; new: whole again (the game's own reset)
H.straight = function(new)
  local v = getPlayerVehicle(0)
  local p, nodes, best, bd = vec3(v:getPosition()), map.getMap().nodes, nil, nil
  for _, n in pairs(nodes) do
    for b in pairs(n.links or {}) do
      local A, B = vec3(n.pos), nodes[b] and vec3(nodes[b].pos)
      local len = B and (B - A):length() or 0
      local d = B and ((A + B) / 2 - p):length()
      if len > 110 and math.abs(A.z - B.z) < len * 0.03 and (n.radius or 0) > 3 and d < 2500 and (not bd or d < bd) then best, bd = { A, B, len }, d end
    end
  end
  best = best or H.free(p)
  if not best then return false end
  local f = best[2] - best[1] f = vec3(f.x, f.y, 0):normalized()
  local at = best[1] + (best[2] - best[1]) * (8 / best[3])
  at.z = be:getSurfaceHeightBelow(vec3(at.x, at.y, at.z + 3)) + 0.3
  H.move(v, at, quatFromDir(f, vec3(0, 0, 1)), nil, nil, nil, nil, new == true)
  H.lever(v)
  return true
end
-- pushed along at v m/s for secs; at `when` s a wall comes, m before it (or come() is called)
H.drive = function(v, secs, when, m, come)
  local car, t, came = getPlayerVehicle(0), 0, false
  _G.beamngFishingProbe = _G.beamngFishingProbe or {}
  _G.beamngFishingProbe.tick = function(dt)
    dt = tonumber(dt) or 0
    t = t + dt
    if t > secs then _G.beamngFishingProbe.tick = nil return end
    if when and not came and t >= when then came = true if come then come() else H.wall(m) end end
    if came and t > when + 0.25 then return end
    local d = vec3(car:getDirectionVector()) * v - vec3(car:getVelocity())
    local k = math.min(1, dt * 4)
    car:applyClusterVelocityScaleAdd(car:getRefNodeId(), 1, d.x * k, d.y * k, 0)
  end
end
H.count = function()
  H.joints = nil
  H.car():queueLuaCommand([[
    local torn, bent, new, was = 0, 0, {}, rawget(_G, 'bfTorn') or {}
    local list = {}
    for _, b in pairs(v.data.beams) do
      if obj:beamIsBroken(b.cid) then
        torn, list[b.cid] = torn + 1, true
        if not was[b.cid] then local k = tostring(b.partOrigin) .. (b.wheelID and ' (wheel)' or '') new[k] = (new[k] or 0) + 1 end
      elseif not b.wheelID and math.abs(obj:getBeamRestLength(b.cid) / obj:getBeamRefLength(b.cid) - 1) > 0.005 then bent = bent + 1 end
    end
    rawset(_G, 'bfTorn', list)
    local say = {}
    for k, n in pairs(new) do say[#say + 1] = n .. ' ' .. k end
    obj:queueGameEngineLua(string.format("_G.H.joints = '%d %d' _G.H.newly = %q _G.H.lies = %q", torn, bent, table.concat(say, ', '), tostring(electrics.values.gearIndex or electrics.values.gear)))
  ]])
end
H.over = function()
  local v = getPlayerVehicle(0)
  local p, f = vec3(v:getPosition()), vec3(v:getDirectionVector()):normalized()
  v:setClusterPosRelRot(v:getRefNodeId(), p.x, p.y, p.z + 1.3, f.x, f.y, f.z, 0)
  v:applyClusterVelocityScaleAdd(v:getRefNodeId(), 0, 0, 0, 0)
end
H.cost = function()
  getPlayerVehicle(0):queueLuaCommand([[
    local hp, t, most, over = HighPerfTimer(), 0, 0, 0
    bfishShop.mind(false) bfishShop.mind(true)
    for i = 1, 400 do hp:stopAndReset() bfishShop.updateGFX(1 / 60) local m = hp:stop() t, most = t + m, math.max(most, m) if m > 1 then over = over + 1 end end
    obj:queueGameEngineLua(string.format("_G.H.ms = '%.3f ms a frame, %.2f at most, %d of 400 over 1 ms'", t / 400, most, over))
  ]])
end
-- every blow's words, whatever the log leaves out
H.listen = function()
  if H.words then return end
  H.words, H.blows = w.words, {}
  w.words = function(b, c) local s = H.words(b, c) H.blows[#H.blows + 1] = s return s end
end
H.deaf = function() if H.words then w.words, H.words = H.words, nil end end
H.top = function(x, y, z) local g = be:getSurfaceHeightBelow(vec3(x, y, z)) return g and g > -1e5 and g or -1e9 end
H.cast = function(o, d, far) return math.min(far, castRayStatic(vec3(o[1], o[2], o[3]), vec3(d[1], d[2], d[3]), far) or far) end
-- what stands there, by its shape's name (a ray through what's drawn)
H.what = function(from, to)
  local ok, hit = pcall(function() return Engine.castRay(from, to, true, false) end)
  local o = ok and hit and hit.obj
  local n = o and (pcall(function() return o:getField('shapeName', 0) end) and o:getField('shapeName', 0) or '') or ''
  return o and ((o.getClassName and o:getClassName() or '?') .. ' ' .. tostring(n):match('[^/]*$')) or 'nothing drawn'
end
-- counts while somebody drives
H.town = function(turn)
  local E = { t = 0, m = 0, news = {}, cards = 0, near = 0, turns = 0, slow = 0, top = 0 }
  H.E = E
  H.listen()
  local last, shown, nextT, turnT = nil, false, 0, turn or 1e9
  _G.beamngFishingProbe = _G.beamngFishingProbe or {}
  _G.beamngFishingProbe.tick = function(dt)
    dt = tonumber(dt) or 0
    E.t, nextT, turnT = E.t + dt, nextT - dt, turnT - dt
    local v = getPlayerVehicle(0)
    local p = vec3(v:getPosition())
    if last and (p - last):length() < 20 then E.m = E.m + (p - last):length() end
    last = p
    E.top = math.max(E.top, vec3(v:getVelocity()):length())
    local o = w.dev.offer() ~= nil
    if o and not shown then E.cards = E.cards + 1 end
    shown = o
    if turnT <= 0 and vec3(v:getVelocity()):length() > 3 then
      turnT, E.turns = turn, E.turns + 1
      local f = vec3(v:getDirectionVector()) f = vec3(-f.x, -f.y, 0):normalized()
      H.move(v, p + vec3(0, 0, 0.3), quatFromDir(f, vec3(0, 0, 1)), nil, nil, nil, nil, false)
      w.calm()
      return
    end
    if nextT > 0 then return end
    nextT = 0.5
    local c = w.changed(w.dev.seen(), os.clockhp(), H.cast, function(x, y, z)
      for _, n in ipairs(E.news) do if E.t - n.t < 3 and (n.x - x) ^ 2 + (n.y - y) ^ 2 < 64 then return false end end
      return true
    end)
    if c and #E.news < 200 then
      local g = H.top(c.x, c.y, c.z + 0.3)
      local at = vec3(c.x, c.y, c.z)
      local n = { t = E.t, x = c.x, y = c.y, graze = math.abs(c.z - g) < 0.12, m = (at - p):length() }
      n.s = string.format('%.0f s: %.0f m off, free %.1f, now %.1f, %.1f s before, %.2f over the ground: %s', E.t, n.m, c.free, c.now, c.age, c.z - g, H.what(p + vec3(0, 0, 0.6), at + (at - p):normalized() * 0.5))
      E.news[#E.news + 1] = n
      if n.m < 6 then E.near = E.near + 1 end
    end
  end
end
H.said = function()
  local E, out, graze = H.E, {}, 0
  _G.beamngFishingProbe.tick = nil
  for _, n in ipairs(E.news) do graze = graze + (n.graze and 1 or 0) out[#out + 1] = (n.graze and 'ground  ' or 'SOLID   ') .. n.s end
  local blows = H.blows or {}
  H.deaf()
  return string.format('%.0f s, %.1f km, %.0f m/s at most, turned about %d times: %d times something new on a ray ahead (%d of them only the ground grazed), %d nearer than 6 m, %d blows, %d CARDS\n%s\n%s',
    E.t, E.m / 1000, E.top, E.turns, #E.news, graze, E.near, #blows, E.cards, table.concat(out, '\n'), table.concat(blows, '\n'))
end
-- walls to drive into, from the roads round here: { from, the way, m, what }
H.walls = function(n)
  local p, nodes, out = vec3(getPlayerVehicle(0):getPosition()), map.getMap().nodes, {}
  for _, a in pairs(nodes) do
    local q = vec3(a.pos)
    if (q - p):length() < 350 then
      local g = H.top(q.x, q.y, q.z + 2)
      for i = 0, 15 do
        local d = vec3(math.cos(i * math.pi / 8), math.sin(i * math.pi / 8), 0)
        local low, high = H.cast({ q.x, q.y, g + 0.6 }, { d.x, d.y, 0 }, 34), H.cast({ q.x, q.y, g + 1.1 }, { d.x, d.y, 0 }, 34)
        local at = q + d * low
        if low > 17 and low < 32 and math.abs(low - high) < 0.4 and math.abs(H.top(at.x - d.x, at.y - d.y, g + 1.5) - g) < 0.7 then
          local side, open = d:cross(vec3(0, 0, 1)), true
          for _, k in ipairs({ -1.1, 1.1 }) do local s = q + side * k if H.cast({ s.x, s.y, g + 0.6 }, { d.x, d.y, 0 }, low - 2) < low - 2.1 then open = false end end
          local far = true
          for _, e in ipairs(out) do if (e.at - at):length() < 12 then far = false end end
          if open and far then out[#out + 1] = { from = vec3(q.x, q.y, g), way = d, m = low, at = at, what = H.what(vec3(q.x, q.y, g + 0.6), at + d) } end
        end
      end
    end
    if #out >= n * 3 then break end
  end
  for i = #out, 2, -1 do local j = math.random(i) out[i], out[j] = out[j], out[i] end
  H.found = out
  return #out
end
H.at = function(i, new)
  local e = H.found[i]
  w.dev.forget()
  H.move(getPlayerVehicle(0), e.from + vec3(0, 0, 0.35), quatFromDir(e.way, vec3(0, 0, 1)), nil, nil, nil, nil, new == true)
  H.lever(getPlayerVehicle(0))
  return e.what .. string.format(', %.0f m', e.m)
end
-- on its side in the air, thrown sideways: it lands with a blow
H.side = function()
  local v = getPlayerVehicle(0)
  local p, f = vec3(v:getPosition()), vec3(v:getDirectionVector()):normalized()
  local r = f:cross(vec3(0, 0, 1))
  local s = math.sqrt(0.5)
  v:setClusterPosRelRot(v:getRefNodeId(), p.x, p.y, p.z + 1.7, f.x * s, f.y * s, f.z * s, s)
  v:applyClusterVelocityScaleAdd(v:getRefNodeId(), 0, r.x * 4, r.y * 4, -6)
end
-- one of BeamNG.Earth's houses let through and made solid again, the way it does it itself (roads.lua registerWalk: a TSStatic's collisionType, be:reloadCollision())
H.houses = function(solid, near)
  if not solid then
    H.off = {}
    for _, name in ipairs(scenetree.findClassObjects('TSStatic') or {}) do
      local o = scenetree.findObject(name)
      local kind = o and tostring(o:getField('collisionType', 0)) or 'None'
      if o and kind ~= 'None' and tostring(o:getField('shapeName', 0)):find('bld', 1, true) and (vec3(o:getPosition()) - near):length() < 400 then
        H.off[#H.off + 1] = { id = o:getID(), kind = kind }
        o:setField('collisionType', 0, 'None')
      end
    end
  else
    for _, e in ipairs(H.off or {}) do local o = scenetree.findObjectById(e.id) if o then o:setField('collisionType', 0, e.kind) end end
  end
  local n = #(H.off or {})
  if solid then H.off = nil end
  be:reloadCollision()
  return n
end
H.parkedCard = function() local s = {} w.hud(s) return s.way and s.way.text end
H.where = function()
  local a, v = rawget(_G, 'beamngEarth_api'), getPlayerVehicle(0)
  local p, n = v:getPosition(), 0
  for _ in pairs(map.getMap().nodes) do n = n + 1 end
  local lat, lon = 0, 0
  if a and a.toGeo then lat, lon = a.toGeo(p.x, p.y, p.z) end
  local place = a and a.place and a.place() or {}
  local h = a and a.loadedBuildings and a.loadedBuildings(p.x, p.y, 200, 2000) or {}
  return string.format('%.4f, %.4f (%s), %d houses within 200 m, %d nodes of road, the car %s', lat, lon, tostring(type(place) == 'table' and (place.name or place.town or place.city) or place), #h, n, tostring(v:getJBeamFilename()))
end
return 'there'
'''


def joints(p):
    p.do('H.count()', 0.7)
    a = p.ask('H.joints').split()
    return (int(a[0]), int(a[1])) if len(a) == 2 else (-1, -1)


SHOTS = None


def shot(p, name):
    """A picture of what a player sees, with --shots DIR."""
    if SHOTS:
        subprocess.run([sys.executable, str(pathlib.Path(__file__).with_name('slot.py')), 'shot', sys.argv[1], f'{SHOTS}/{name}.png'], capture_output=True)


def near(a, b):
    return abs(a[0] - b[0]) <= 2 and abs(a[1] - b[1]) <= max(6, 0.05 * b[1])


def play(p):
    p.do('H.w.force = true H.unwall() H.sit()', 3)
    p.ok('on a straight, the car whole', p.ask('H.straight(true)') == 'true')
    time.sleep(4)
    p.do('H.wall(45) H.drive(9, 6)', 8.5)
    old = joints(p)
    p.ok('a wall that stood there: no card', p.ask('H.w.dev.offer()') == 'nil' and old[0] + old[1] > 20, f'torn {old[0]}, bent {old[1]}')
    purse = p.ask('H.P().money')
    p.ok('set free from the phone', p.ask("C.uiTrip('free', 'car')") == 'true')
    time.sleep(6)
    free = joints(p)
    p.ok('not mended, for nothing', near(free, old) and p.ask('H.P().money') == purse, f"torn {free[0]}, bent {free[1]}, gear {p.ask('H.lies')}; newly torn: {p.ask('H.newly')}")
    p.do('H.unwall() H.straight(false)', 3)
    p.do('H.drive(14, 6, 4, 12)', 7)
    hit = joints(p)
    p.ok('a wall out of nothing: the card', p.ask('H.w.dev.offer() ~= nil') == 'true', f"torn {hit[0]}, bent {hit[1]}, gear {p.ask('H.lies')}; {p.ask('H.w.words(H.w.last.b, H.w.last.c)')}")
    shot(p, 'wayout_card')
    p.key('R', wait=8)
    now = joints(p)
    p.ok('R: as it was before', near(now, free) and not near(hit, free), f"torn {now[0]}, bent {now[1]}, gear {p.ask('H.lies')}")
    p.ok('you in it, the card gone', p.ask('H.w.dev.offer()') == 'nil' and p.ask("getPlayerVehicle(0):getJBeamFilename() ~= 'unicycle'") == 'true')
    time.sleep(10)
    p.ok('and no other card for a car that stands', p.ask('H.w.dev.state().id') == 'nil')
    p.do('H.over()', 8)
    p.ok('on its roof: seen', p.ask('H.w.dev.state().id') == 'roof')
    p.key('R', wait=6)
    p.ok('R: on its wheels', float(p.ask('getPlayerVehicle(0):getDirectionVectorUp().z')) > 0.8)
    p.do('gameplay_walk.setWalkingMode(true, vec3(getPlayerVehicle(0):getPosition()) + vec3(2.5, 0, 0.5))', 3)
    p.do('local u = getPlayerVehicle(0) H.z = u:getPosition().z H.move(u, vec3(u:getPosition()) - vec3(0, 0, 6), nil, nil, nil, false)', 6)
    p.ok('you under the ground: up again by yourself', p.ask('H.w.dev.buried(vec3(getPlayerVehicle(0):getPosition()))') == '0' and float(p.ask('getPlayerVehicle(0):getPosition().z - H.z')) > -20)
    p.do('H.unwall()')


def town(p, secs):
    p.do("H.town(45) getPlayerVehicle(0):queueLuaCommand(\"electrics.setIgnitionLevel(3) input.event('brake', 0, 1) input.event('parkingbrake', 0, 1) controller.mainController.setGearboxMode('arcade') ai.setState({ mode = 'random' }) ai.setSpeed(15) ai.setSpeedMode('limit') ai.driveInLane('on') ai.setAggression(0.4)\")")
    time.sleep(3)
    p.ok('the car says how fast its wheels turn', p.ask('type(H.w.dev.feet().wheel)') == 'number', p.ask('H.w.dev.feet().wheel'))
    time.sleep(secs - 3)
    p.do("getPlayerVehicle(0):queueLuaCommand(\"ai.setMode('disabled') input.event('throttle', 0, 1) input.event('brake', 0, 1) input.event('parkingbrake', 1, 1)\")")
    said = p.lua('return H.said()')
    print(said)
    p.ok('it remembers its way', int(p.ask('#H.w.dev.crumbs().car')) > 3, p.ask('#H.w.dev.crumbs().car'))
    p.ok('no card in all that', ' 0 CARDS' in said)


def crash(p, n):
    """Into walls that stood there all the time: no card may come."""
    n = min(n, int(p.ask(f'H.walls({n})')))
    p.do('H.listen()')
    cards = blows = 0
    for i in range(1, n + 1):
        what = p.ask(f'H.at({i}, true)')
        time.sleep(4.5)                                   # (whole again; till then it has no memory of itself to give back)
        p.do(f'H.blows = {{}} H.w.last = nil H.drive(11, (H.found[{i}].m - 1) / 10)', 1.0)
        time.sleep(4.5)
        card, said = p.ask('H.w.dev.offer() ~= nil') == 'true', p.ask("table.concat(H.blows, ' | ')")
        cards, blows = cards + card, blows + bool(said)
        print(f"        {what}: {said or 'no blow'}{'  CARD' if card else ''}; {p.ask('H.w.dev.feet().sunk')} m in the ground", flush=True)
    p.do('H.deaf()')
    p.ok(f'{n} walls that stood there, {blows} blows: no card', cards == 0 and blows > 0, f'{cards} cards')


def roll(p):
    cards = 0
    for i in range(3):
        p.do('H.listen() H.w.dev.forget() H.straight(true)', 6)
        p.do('H.blows = {} H.side()', 3)
        card = p.ask('H.w.dev.offer() ~= nil') == 'true'
        cards += card
        print(f"        {p.ask("table.concat(H.blows, ' | ')") or 'no blow'}; {p.ask('H.w.dev.feet().sunk')} m in the ground, up {p.ask('getPlayerVehicle(0):getDirectionVectorUp().z')[:5]}{'  CARD' if card else ''}", flush=True)
    p.ok('thrown on its side three times: no card', cards == 0, f'{cards} cards')
    p.do('H.deaf() H.straight(true)', 3)


def parked(p):
    p.do('H.w.dev.forget() H.straight(true)', 5)
    p.do('H.drive(9, 2)', 5)
    old = joints(p)
    p.do('gameplay_walk.setWalkingMode(true)', 1)
    p.do('H.stand(4, 12, 0, 0, 0.6)', 3.5)
    p.ok('you 12 m off it, no card yet', p.ask('H.w.dev.offer()') == 'nil')
    p.do('H.wall(0, H.car())', 3.5)
    p.ok('a wall through it: the card', p.ask('H.w.dev.offer() ~= nil') == 'true' and p.ask('H.parkedCard()') == 'Map glitch: parked car', p.ask('H.parkedCard()'))
    shot(p, 'wayout_parked')
    p.ok('restored from the phone', p.ask("C.uiTrip('free', 'before')") == 'true')
    time.sleep(9)
    now = joints(p)
    p.ok('the car as it was, clear of the wall', near(now, old) and p.ask('H.w.dev.inside(H.car())') == 'false', f'{old} before, {now} now')
    p.do('H.unwall() H.sit()', 2)


def house(p):
    n = int(p.ask('H.walls(8)'))
    hits = [i for i in range(1, n + 1) if 'bld' in p.ask(f'H.found[{i}].what')]
    i = (hits or [1])[0]
    print('        ' + p.ask(f'H.at({i}, true)'))
    let = p.ask(f'H.houses(false, H.found[{i}].at)')
    time.sleep(4.5)
    free = p.ask(f'(function() local e = H.found[{i}] return H.cast({{ e.from.x, e.from.y, e.from.z + 0.6 }}, {{ e.way.x, e.way.y, 0 }}, 40) end)()')
    p.ok(f'{let} of its house pieces let through', float(free) > float(p.ask(f'H.found[{i}].m')) + 1, f'free for {free} m')
    p.do(f'H.w.last = nil H.drive(11, 4, math.max(0.3, (H.found[{i}].m - 12) / 10), 0, function() H.houses(true) end)', 6)
    p.ok('a house of BeamNG.Earth out of nothing: the card', p.ask('H.w.dev.offer() ~= nil') == 'true', p.ask('H.w.last and H.w.words(H.w.last.b, H.w.last.c)'))


def main():
    if len(sys.argv) < 2 or sys.argv[1].startswith('-'):
        sys.exit(__doc__)
    global SHOTS
    p, rest = Play(sys.argv[1]), sys.argv[2:]
    if '--shots' in rest:
        SHOTS = rest.pop(rest.index('--shots') + 1)
        rest.remove('--shots')
    if p.raw(LIB) != 'there':
        sys.exit('no answer')
    if '--cost' in rest:
        p.do('H.w.force = true H.sit()', 3)
        p.do('H.cost()', 1.5)
        print(p.ask('H.ms'))
    elif [k for k in rest if k.startswith('--')]:
        print(p.ask('H.where()'))
        if '--car' in rest:                               # (a new road with that car: the one that's on ends)
            model, config = rest[rest.index('--car') + 1].split('/')
            p.do(f"C.trip.dev.career.only('{model}', '{config}', '{model}') C.uiTrip('start', 'fair')", 45)
            p.do("C.trip.dev.career.only()")
        p.do('H.w.force = true H.sit()', 3)
        print('        ' + p.ask('getPlayerVehicle(0):getJBeamFilename()'))
        n = {k: int(rest[i + 1]) if i + 1 < len(rest) and rest[i + 1].isdigit() else d for i, k in enumerate(rest) for d in (10,) if k.startswith('--')}
        if '--gear' in n:
            p.do(f"H.gear = {n['--gear']}")
        for k, go in (('--play', play), ('--house', house), ('--parked', parked), ('--crash', lambda q: crash(q, n['--crash'])), ('--roll', roll), ('--town', lambda q: town(q, n['--town']))):
            if k in n:
                go(p)
        p.do('H.unwall()')
    else:
        play(p)
    p.do('H.w.force = false', 0)
    sys.exit(p.end())


if __name__ == '__main__':
    main()
