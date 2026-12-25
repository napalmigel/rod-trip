-- every lid of a sound car, all at once: opened, shut, twice
be:getObjectByID(L.id):queueLuaCommand([[
  dipA = { t = 0, step = 0, out = {} }
  local was = dipLidGFX or bfishLids.updateGFX
  dipLidGFX = was
  local list = bfishLids._lids()
  for _, l in ipairs(list) do dipA.out[l.id] = { opened = 0, notes = {}, bent = bfishLids._bent(l), metal = #l.metal } end
  bfishLids.updateGFX = function(dt)
    was(dt)
    local r = dipA
    if not r or r.done then return end
    r.t = r.t + dt
    for _, l in ipairs(list) do
      local o = r.out[l.id]
      o.opened = math.max(o.opened, math.abs(l.a or 0))
      if l.back and not o.backNow then o.notes[#o.notes + 1] = string.format('held up at %.2f s, %.2f m', r.t, l.far or -1) end
      o.backNow = l.back
      if l.wasHome then o.home = true end
    end
    if r.t > (r.step % 2 == 0 and 0.5 or 5) and r.step % 2 == 0 and r.step < 4 then
      for _, l in ipairs(list) do bfishLids.use(l.id, true) end r.t, r.step = 0, r.step + 1
    elseif r.step % 2 == 1 and r.t > 2.8 and not r.shutting then
      r.shutting = true for _, l in ipairs(list) do bfishLids.use(l.id, false) end
    elseif r.shutting and r.t > 7.6 then
      for _, l in ipairs(list) do local s = bfishLids.state(l.id) if s ~= 'shut' then local o = r.out[l.id] o.notes[#o.notes + 1] = s end end
      r.shutting, r.t, r.step = nil, 0, r.step + 1
      if r.step >= 4 then
        r.done = true
        local s = {}
        for id, o in pairs(r.out) do s[#s + 1] = string.format('%s %.2f rad%s%s%s', id, o.opened, o.bent and ' BENT?' or '', o.home and ' FORCED' or '', #o.notes > 0 and ' (' .. table.concat(o.notes, '; ') .. ')' or '') end
        table.sort(s)
        obj:queueGameEngineLua(string.format('L.out = %q', dipCount() .. ' | ' .. table.concat(s, ', ')))
      end
    end
  end
  extensions.hookUpdate('updateGFX')
]])
return 1
