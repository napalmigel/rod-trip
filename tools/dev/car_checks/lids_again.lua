-- the shuttings, by the car itself: open, wait, shut, wait; N times
be:getObjectByID(L.id):queueLuaCommand(string.format([[
  dipR = { n = 0, t = 0, step = 'open', log = {}, held = 0, shut = 0, want = %d, lid = %q }
  bfishLids.use(dipR.lid, true)
  local was = dipLidGFX or bfishLids.updateGFX
  dipLidGFX = was
  bfishLids.updateGFX = function(dt)
    was(dt)
    local r = dipR
    if not r or r.done then return end
    r.t = r.t + dt
    local l for _, x in ipairs(bfishLids._lids()) do if x.id == r.lid then l = x end end
    if r.step == 'open' and r.t > 2 then r.opened = math.max(r.opened or 0, l.a) r.step, r.t = 'shut', 0 bfishLids.use(r.lid, false)
    elseif r.step == 'shut' and (l.back or r.t > 4) then
      if l.back then r.held = r.held + 1 elseif bfishLids.state(r.lid) == 'shut' then r.shut = r.shut + 1 end
      r.log[#r.log + 1] = string.format('%%.2f s a %%.2f far %%.2f%%s', r.t, l.a, l.far or -1, l.back and ' back' or '')
      r.step, r.t = 'rest', 0
    elseif r.step == 'rest' and r.t > 1.2 then
      r.n = r.n + 1
      if r.n >= r.want then r.done = true
        obj:queueGameEngineLua(string.format('L.out = %%q', string.format('%%s: %%d times: held up %%d, shut %%d; opened to %%.2f; bent now: %%s; %%s | %%s', r.lid, r.n, r.held, r.shut, r.opened, tostring(bfishLids._bent(l)), dipCount(), table.concat(r.log, ', '))))
      else r.step, r.t = 'open', 0 bfishLids.use(r.lid, true) end
    end
  end
  extensions.hookUpdate('updateGFX')
]], L.n or 20, L.lid or 'door_FL'))
return 1
