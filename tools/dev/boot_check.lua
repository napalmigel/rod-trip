-- An engine into the boot of the road's own car, and what lies in it with its places, its kg, the lid and the height of the tail: before and after something (a zip put in, the road gone on with).
-- Run it again and again, on the road, some 3 seconds between: mcp.py lua tools/dev/boot_check.lua
--   1st: stands you behind the car, its lids up; 2nd: the engine of its own model and eight small things in; every time after that it only says how it stands.
-- (It moves you, opens lids and adds things to the car: for test games only.)
local core = beamngFishing_core
if not (core and core.trip.active()) then return 'no road is on' end
local R = function(n) return require('beamngFishing/' .. n) end
local cars, lids, places, stow, outing, trunk = R'trip/cars', R'trip/lids', R'places', R'stow', R'outing', R'trunk'
local o, rec
for i = 0, be:getObjectCount() - 1 do
  local x = be:getObject(i)
  local r = cars.of(x:getId())
  if r and r.owner == 'you' then o, rec = x, r end
end
if not o then return 'your car is not in the world: go nearer' end
local p, id, key = core._profile(), o:getId(), trunk.keyOf(o)
local things, up, shut = stow.things(p, key), {}, false
for _, l in ipairs(lids.list(id)) do
  if l.kind ~= 'door' and not l.engine then
    up[#up + 1] = string.format('%s %s%s %s', l.id, l.state, l.ajar and ', ajar' or '', tostring(l.prop))
    shut = shut or l.state == 'shut'
  end
end
local has = false
for _, t in ipairs(things) do has = has or t.rec and t.rec.unit == 'engine' end
if not has then
  local f, bb = places.frame(o), o:getSpawnWorldOOBB()
  local at = vec3(bb:getCenter()) + vec3(f.y.x, f.y.y, 0):normalized() * (bb:getHalfExtents().y + 0.8)
  if shut or (vec3(getPlayerVehicle(0):getPosition()) - at):length() > 1.5 then
    if getPlayerVehicle(0):getJBeamFilename() ~= 'unicycle' then gameplay_walk.setWalkingMode(true) return 'out of the car: once more' end
    getPlayerVehicle(0):setPositionRotation(at.x, at.y, be:getSurfaceHeightBelow(vec3(at.x, at.y, at.z + 1.5)) + 0.65, 0, 0, 0, 1)
    gameplay_walk.setRot(f.y * -1, vec3(0, 0, 1))
    for _, l in ipairs(lids.list(id)) do if l.kind ~= 'door' and not l.engine and l.state == 'shut' then lids.use(id, l.id, true) end end
    return 'you stand behind it, the lid goes up: once more in 3 s'
  end
  local ok, part = pcall(R'trip/parts'.loose, 'engine', o:getJBeamFilename(), 0.8, {})
  if not (ok and part) then return 'no engine could be made: ' .. tostring(part) end
  part.kind, part.id = part.kind or 'camp', part.id or 'part'
  local car, n = trunk.car(o), 0
  local fine, why = outing.store(car, { kind = 'gear', rec = part }, { c = 'boot' })
  for i = 1, 8 do if outing.store(car, { kind = 'gear', rec = R'profile'.record(p, 'camp', i % 2 == 0 and 'mug' or 'jerrycan') }) then n = n + 1 end end
  return string.format('engine %s %s, small things %d of 8: once more in 3 s', tostring(fine), tostring(why or ''), n)
end
local out, tail, n = {}, 0, 0
for _, t in ipairs(things) do
  out[#out + 1] = stow.name(p, t) .. ' ' .. (t.at and string.format('%s %.2f/%.2f/%.2f', t.slot.c, t.at.x, t.at.y, t.at.z) or t.slot and t.slot.x and string.format('%d.%d', t.slot.x, t.slot.y) or 'NO PLACE')
end
local rear = -math.huge
local nodes = core_vehicle_manager.getVehicleData(id).vdata.nodes
for _, w in pairs(nodes) do if w.pos and tostring(w.partOrigin):find('body') then rear = math.max(rear, w.pos.y) end end
for _, w in pairs(nodes) do
  if w.pos and tostring(w.partOrigin):find('body') and w.pos.y > rear - 0.4 then
    local q = o:getNodePosition(w.cid) + o:getPosition()
    tail, n = tail + q.z - be:getSurfaceHeightBelow(q), n + 1
  end
end
return string.format('%s: %d things, %.1f kg, tail %.3f m, %s\n%s', rec.full or rec.name, #things, outing.carKg(key), tail / math.max(1, n), table.concat(up, '; '), table.concat(out, '\n'))
