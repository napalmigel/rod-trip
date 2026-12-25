R = R or {}
local out = {}
for _, cls in ipairs({ 'River', 'WaterBlock', 'WaterPlane' }) do
  for _, name in ipairs(getObjectsByClass and getObjectsByClass(cls) or {}) do
    local o = type(name) == 'string' and scenetree.findObject(name) or name
    if o and cls == 'River' then
      local n = o:getNodeCount()
      for i = 2, n - 2 do
        local c = o:getNodePosition(i)
        local g = be:getSurfaceHeightBelow(vec3(c.x, c.y, c.z + 0.5))
        if g and c.z - g > 1.2 and c.z - g < 3.2 and not R.at then R.at = { x = c.x, y = c.y, z = c.z, g = g } end
      end
      out[#out + 1] = 'river ' .. n
    elseif o then local p, s = o:getPosition(), o:getScale() out[#out + 1] = string.format('%s %.0f %.0f %.1f size %.0f %.0f %.0f', cls, p.x, p.y, p.z, s.x, s.y, s.z) end
  end
end
return table.concat(out, ' | ') .. ' -> ' .. (R.at and string.format('%.1f %.1f %.1f ground %.1f', R.at.x, R.at.y, R.at.z, R.at.g) or 'none')
