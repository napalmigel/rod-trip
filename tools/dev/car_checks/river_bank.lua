-- your car on the bank before R.at, its nose to the water
local a = R.at
local best
for i = 1, 72 do
  local t = i / 72 * 2 * math.pi
  local dir = vec3(math.cos(t), math.sin(t), 0)
  -- a bank: ground over the water from some metre on, the way there no steeper than 1 in 3
  local last, shore, steep = a.g, nil, 0
  for r = 1, 34 do
    local p = vec3(a.x, a.y, 0) + dir * r
    local g = be:getSurfaceHeightBelow(vec3(p.x, p.y, a.z + 6))
    if not g or g < -1e6 then steep = 9 break end
    steep = math.max(steep, math.abs(g - last)) last = g
    if not shore and g > a.z + 0.1 then shore = r end
    if shore and r >= shore + 9 then break end
  end
  if shore and shore < 22 and steep < 0.4 and (not best or steep < best.steep) then best = { dir = dir, shore = shore, steep = steep } end
end
if not best then return 'no bank' end
R.dir, R.shore = best.dir, best.shore
local p = vec3(a.x, a.y, 0) + best.dir * (best.shore + 7)
local g = be:getSurfaceHeightBelow(vec3(p.x, p.y, a.z + 8))
local o = be:getObjectByID(Q.id)
R.dry = { x = p.x, y = p.y, z = g }
local q = quatFromDir(best.dir, vec3(0, 0, 1))      -- (spawn.safeTeleport leaves a road's car where it is)
o:setPositionRotation(p.x, p.y, g + 0.5, q.x, q.y, q.z, q.w)
return string.format('bank %d m, steepest %.2f a metre, car at %.1f %.1f %.1f', best.shore, best.steep, p.x, p.y, g)
