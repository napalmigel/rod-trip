-- a robot that plays the part work through the mod's own functions, a coroutine run by the workshop's frame. wsPlay(function) starts one; wsLog: what it saw.
local W, U, P = require('beamngFishing/trip/workshop'), require('beamngFishing/trip/units'), require('beamngFishing/places')
local C, I = beamngFishing_core, beamngFishing_core._items
if not W.wsHooked then W.wsHooked = true local old = W.update W.update = function(dt, ...) for _, f in pairs(wsHooks or {}) do f(dt) end return old(dt, ...) end end
wsHooks = wsHooks or {}
R = { W = W, U = U, P = P, I = I, C = C }
function R.log(...) wsLog[#wsLog + 1] = string.format(...) end
function R.wait(s) local t = 0 while t < s do t = t + coroutine.yield() end end
function R.till(f, s) local t = 0 while t < s do if f() then return t end t = t + coroutine.yield() end end
function R.car() return be:getObjectByID(wsCar) end
function R.frame() return W.frame(R.car()) end
function R.eyes(at)
  local u = getPlayerVehicle(0)
  local cam = core_camera.getCameraDataById(u:getId())
  local n = (at - core_camera.getPosition()):normalized()
  gameplay_walk.setRot(vec3(n.x, n.y, 0):normalized(), vec3(0, 0, 1))
  cam.unicycle.rotVec.y = 180 + math.deg(math.asin(n.z))
end
function R.stand(from, to)                          -- the car's own frame
  local f = R.frame()
  local a = P.toWorld(f, from)
  local g = be:getSurfaceHeightBelow(vec3(a.x, a.y, a.z + 1.5))
  getPlayerVehicle(0):setPositionRotation(a.x, a.y, g + 0.65, 0, 0, 0, 1)
  R.wait(0.5) R.eyes(P.toWorld(f, to)) R.wait(0.4) R.eyes(P.toWorld(f, to)) R.wait(0.3)
end
function R.find(u) local best, bd local p = vec3(R.car():getPosition()) for id, it in pairs(I.all()) do if it.kind == 'part' and it.data.unit == u and not it.data.find then local f = I.frame(id) local d = f and (f.centre - p):length() or 1e9 if not bd or d < bd then best, bd = id, d end end end if best then return best, I.get(best).data, I.get(best) end end
function R.pick(u) if I.carried() then I.drop() R.wait(0.5) end local id = R.find(u) if not id then R.log('%s: none lies here', u) return nil end I.pickUp(id, core_camera.getForward()) R.wait(0.6) return id end
function R.hud()
  local h, k = C._hud(), {}
  for _, x in ipairs(h.itemKeys or {}) do k[#k + 1] = (x.key or '') .. ' ' .. (x.text or '') end
  return string.format('%s | %s | %s%s', h.target and h.target.name or '-', h.target and h.target.detail or '-', table.concat(k, '; '), h.tool and h.tool.out and string.format(' | %.2f', h.tool.out) or '')
end
function R.pos() local p = R.car():getPosition() return vec3(p) end
function R.set() local o = {} for id, l in pairs(W.dev.setin.dev.loose()) do o[#o + 1] = { id = id, l = l, off = (I.frame(id).centre - W.dev.setin.where(l.vid, l.at, l.rec)):length() } end return o end
function R.told() return table.concat(wsSaid or {}, ' / ') end
-- where to stand for a place c (the car's frame): the nearest side of the car
function R.spot(c, far)
  local o = R.car()
  local lo, hi = { 1e9, 1e9 }, { -1e9, -1e9 }
  local v = core_vehicle_manager.getVehicleData(wsCar).vdata
  for _, n in pairs(v.nodes) do for k, q in ipairs({ n.pos.x, n.pos.y }) do lo[k], hi[k] = math.min(lo[k], q), math.max(hi[k], q) end end
  local w = far or 0.55
  local c4 = { { lo[1] - w, c[2], c[1] - lo[1] }, { hi[1] + w, c[2], hi[1] - c[1] }, { c[1], lo[2] - w, c[2] - lo[2] }, { c[1], hi[2] + w, hi[2] - c[2] } }
  if wsSides then local s = {} for _, i in ipairs(wsSides) do s[#s + 1] = c4[i] end c4 = s end
  table.sort(c4, function(a, b) return a[3] < b[3] end)
  return { c4[1][1], c4[1][2], 0 }
end
function R.hand(kind)
  if I.carried() then I.drop() R.wait(0.3) end
  local rec = require('beamngFishing/profile').record(C._profile(), 'camp', kind)
  require('beamngFishing/outing').intoHands({ kind = 'gear', rec = rec }) R.wait(0.7)
end
function R.empty() if I.carried() then I.drop() R.wait(0.4) end end
function wsPlay(fn)
  wsLog, wsSaid, wsState = {}, {}, 'going'
  local co = coroutine.create(function() fn() end)
  wsHooks.robo = function(dt)
    if coroutine.status(co) == 'dead' then wsHooks.robo = nil return end
    local ok, e = coroutine.resume(co, dt)
    if not ok then wsLog[#wsLog + 1] = 'ERROR ' .. tostring(e) end
    if coroutine.status(co) == 'dead' then wsState = 'done' wsHooks.robo = nil end
  end
end

wsHooks.charge = function() local r = C.trip.dev.robot.state() if r then r.charge = 1 end end
wsHooks.banner = function() local b = C._hud().banner if b and b ~= wsLastBanner then wsLastBanner = b if wsLog then wsLog[#wsLog + 1] = '   says: ' .. tostring(b) end end end
-- to its place with the unit u in the hands; what's shown there
function R.to(u, far, to)
  local id = R.pick(u) if not id then return end
  local rec = I.get(id).data
  local d = U.byId[u]
  local c = d.wheel and wsHub or rec.at
  R.log('%s %.0f kg, held: %s', u, rec.kg, R.hud())
  R.stand(R.spot(c, far), to or c) R.wait(1.2)
  local pl = W.dev.place()
  local f = I.frame(id)
  local p = pl and pl.pos and W.dev.setin.where(pl.vid, pl, rec)
  R.log('at the car (eyes %.2f m): %s | %s, %s', (core_camera.getPosition() - P.toWorld(R.frame(), c)):length(), R.hud(), tostring(I.get(id).tint), p and string.format('%.3f m from its place', (f.centre - p):length()) or 'not at its place')
  return id, rec, pl
end
function R.E() C.take() R.wait(0.8) end
-- the gun on what is set in at c (the car's frame), LMB held for s
function R.hold(s) C.grabDown() local worst, t, c = 0, 0, os.clockhp() while t < s do t = t + coroutine.yield() local n = os.clockhp() worst, c = math.max(worst, n - c), n if s > 8 and not next(W.dev.setin.dev.loose()) then break end end C.grabUp() R.wait(0.2) return t, worst end
function R.sets() local o = {} for _, x in ipairs(R.set()) do o[#o + 1] = string.format('%s %d/%d, %.3f m off', x.l.at.id, x.l.n, x.l.of, x.off) end return #o > 0 and table.concat(o, '; ') or 'nothing loose' end
function R.moved(p) local q = R.pos() return (q - p):length() end
function R.lie() local o = {} for id, it in pairs(I.all()) do if it.kind == 'part' then local c = P.toCar(R.frame(), I.frame(id).centre) o[#o + 1] = string.format('%s at %.2f %.2f %.2f%s', it.data.unit, c[1], c[2], c[3], it.air and ' (ghost)' or '') end end return table.concat(o, '; ') end
function R.brk() wsBrk = nil R.car():queueLuaCommand([[local n = 0 for _, b in pairs(v.data.beams) do if obj:beamIsBroken(b.cid) then n = n + 1 end end obj:queueGameEngineLua('wsBrk = ' .. n)]]) R.till(function() return wsBrk end, 2) return wsBrk end

function R.off(u) wsWhy = nil W.takeOff(wsCar, u, function(r, i, more) wsWhy = r and u .. ' off with ' .. #more or tostring(i) end) R.till(function() return wsWhy end, 10) R.log('%s', tostring(wsWhy)) R.wait(2.5) end
function R.lid(on) C.trip.area('fluids').lids.use(wsCar, 'bonnet', on) R.wait(2.5) end
-- the gun into the hands, on what's set in, to the end
function R.bolt()
  local p0 = R.pos()
  R.hand('unbolter') R.wait(0.3)
  local h = R.hud()
  local a, w = R.hold(15)
  R.till(function() return not next(W.dev.setin.dev.loose()) end, 8) R.wait(1.5)
  R.log('gun: %s; %.1f s, longest frame %.2f s, broken %s, moved %.3f, %s; lying: %s', h, a, w, tostring(R.brk()), R.moved(p0), R.sets(), R.lie())
end
function R.whole(u, far, to)
  local p0 = R.pos()
  local id = R.to(u, far, to) if not id then return end
  R.E() local n = R.set()[1]
  R.log('E: %s; looked at: %s; car moved %.3f', R.sets(), R.hud(), R.moved(p0))
  if not n then R.I.drop() R.wait(2) return end
  R.bolt()
end
function R.jackUp()                                        -- before the left front wheel's place, all the way
  R.hand('jack') R.stand({ 2.0, -0.2, 0 }, { 0.75, -0.2, 0.5 }) C.grabDown() C.grabUp() R.wait(0.8)
  R.stand({ 2.1, -0.23, 0 }, { 0.75, -0.23, 0.15 }) R.hold(5) R.log('jack: %s, up %.2f', R.hud(), W.jack.height(wsCar))
end

function R.shape()                                         -- { [node name] = its place in the car's frame }
  local o, f, v, out = R.car(), R.frame(), core_vehicle_manager.getVehicleData(wsCar).vdata, {}
  local base = vec3(o:getPosition())
  for _, n in pairs(v.nodes) do if n.name then local q = P.toCar(f, base + vec3(o:getNodePosition(n.cid))) out[tostring(n.name)] = { q[1], q[2], q[3] } end end
  return out
end
function R.differ(a, b)
  local d = {}
  for k, p in pairs(a) do local q = b[k] if q then d[#d + 1] = { math.sqrt((p[1] - q[1]) ^ 2 + (p[2] - q[2]) ^ 2 + (p[3] - q[3]) ^ 2), k } end end
  table.sort(d, function(x, y) return x[1] < y[1] end)
  local n = #d
  local far = {} for i = n, math.max(1, n - 7), -1 do far[#far + 1] = string.format('%s %.2f', d[i][2], d[i][1]) end
  return string.format('half within %.4f m, nine of ten within %.4f; farthest %s', d[math.ceil(n / 2)][1], d[math.ceil(n * 0.9)][1], table.concat(far, ' '))
end
return 'ready'
