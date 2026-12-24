-- Tyres on a trip: one may lose its air on the way (trouble.lua), slowly: the car pulls, then flaps. A can of sealant, today's thing for it, puts it right: screwed on the valve and emptied into
-- the tyre (left mouse held at the wheel). One can, one tyre; it is in the boot at the start, in shops, in No. 7's boxes. Another wheel off a wreck does it too (the workshop's).
-- The air itself is the car's (lua/vehicle/extensions/bfishTyre.lua). What each car's tyres have is kept in its record: rec.tyres = { FL = 0..1 }.
local items = require('beamngFishing/items')
local trunk = require('beamngFishing/trunk')
local M = {}

M.LEAK = 'event:>Vehicle>Failures>tire_leak'
M.KIND = 'sealant'
M.kinds = { sealant = true }  -- (hands.lua: a tool)
M.REACH = 2.4               -- m from your eyes to a tyre
M.WORK_S = 4.2              -- s till the can is empty in it
M.FULL = 0.85               -- a tyre with more air than this wants none
M.ASK_S = 0.15
M.TELL_S = 2.5              -- s between two looks at the tyres of the car you drive
M.AFTER_S = 3.4             -- s after a car came until its tyres are as they were written down
M.REST, M.WORK = { 0.26, 0.60, -0.24 }, { 0.10, 0.72, -0.16 }   -- m right, ahead, up: where the can is held, at rest and at work

local EXT = "if not bfishTyre then extensions.load('bfishTyre') end if bfishTyre then "
local cx, rec
local known = {}            -- vehicle id -> { FL = 0..1 }
local late = {}             -- vehicle id -> { t, levels }
local aim = nil             -- the tyre looked at: { id, n, p }
local down, t, askT, tellT, asked = false, 0, 0, 0, nil

local function tell(id, call) return cx.tell(id, EXT .. call .. ' end') end

-- 'FL' as one says it.
function M.name(n)
  local a = ({ F = 'Front', R = 'Rear' })[n:sub(1, 1)] or 'Middle'
  local b = n:sub(2, 2) == 'L' and 'left' or n:sub(2, 2) == 'R' and 'right' or ''
  return (a .. ' ' .. b .. ' tyre'):gsub('  ', ' ')
end
-- Its air in words.
function M.words(p) return p > M.FULL and 'holds its air' or p > 0.55 and 'a little soft' or p > 0.2 and 'soft' or 'flat' end

function M.levels(id) return known[id] end
function M.leak(id, n, s) tell(id, string.format('bfishTyre.leak(%q,%.1f)', n, s)) end

-- A car's answer (career.lua passes it on). True: it was for this.
function M.says(id, d)
  if d.all then known[id] = d.all end
  if d.tyre == nil then return false end
  if id == asked then aim = d.tyre and { id = id, n = d.tyre.n, p = d.tyre.p } or nil end
  return true
end

-- A car came into the world: its tyres as they were.
function M.came(id, r) if r.tyres then late[id] = { t = M.AFTER_S, levels = r.tyres } end end
function M.went(id) known[id], late[id] = nil, nil end
-- Into its record.
function M.write(r) if r.vid and known[r.vid] and not late[r.vid] then r.tyres = known[r.vid] end end

function M.slow(dt, vid)                               -- (once a second; vid: the car you sit in or nil)
  for id, l in pairs(late) do
    l.t = l.t - dt
    if l.t <= 0 then
      late[id] = nil
      local s = {}
      for n, p in pairs(l.levels) do s[#s + 1] = string.format('%s=%.3f', n, p) end
      tell(id, 'bfishTyre.set({' .. table.concat(s, ',') .. '}) bfishTyre.tell()')
    end
  end
  tellT = tellT - dt
  if vid and tellT <= 0 then
    tellT = M.TELL_S
    tell(vid, 'bfishTyre.tell()')
  end
end

------------------------------------------------------------------------------------------
-- the can in your hands

function M.press()
  if aim and aim.p > M.FULL then cx.banner('That one holds its air', 'fail') return end
  if not aim then cx.banner('Hold it to a tyre', 'fail') return end
  down, t = true, 0
  cx.sfx.play('click', 0.9)
end
function M.release() down, t = false, 0 end

function M.update(dt, camPos, camFwd)
  local id = cx.hands.held(M)
  if not id then
    if M.had then M.had, down, aim = nil, false, nil items.setWork(nil) end
    return
  end
  M.had = true
  askT = askT - dt
  if askT <= 0 then
    askT = M.ASK_S
    local car = not cx.menuOpen() and trunk.near(camPos, 1.6)[1]
    if car then
      asked = car.id
      tell(car.id, string.format('bfishTyre.aim(%.3f,%.3f,%.3f,%.4f,%.4f,%.4f,%.2f)', camPos.x, camPos.y, camPos.z, camFwd.x, camFwd.y, camFwd.z, M.REACH))
    else asked, aim = nil, nil end
  end
  if down and aim then
    t = t + dt
    -- (you hear the hole, the game's own leaking tyre, and it dies away as the glue closes it)
    local k = 1 - t / M.WORK_S
    cx.sfx.loop('sealant', M.LEAK, { near = true, volume = 0.75 * k ^ 1.3, pitch = 0.92 + 0.10 * k })
    if t >= M.WORK_S then
      down = false
      local it = items.get(id)
      tell(aim.id, string.format('bfishTyre.fill(%q,2.5)', aim.n))
      if it and it.data.key then require('beamngFishing/profile').forget(cx.P(), it.data.key) end
      items.remove(id)
      cx.banner(M.name(aim.n) .. ': it holds again', 'goal')
      cx.emit('tyre', aim.id, aim.n)
      if known[aim.id] then known[aim.id][aim.n] = 1 end
      aim = nil
      cx.save()
      return
    end
    cx.send()
  elseif down then down = false end
  local right = camFwd:cross(vec3(0, 0, 1))
  right = right:length() > 1e-3 and right:normalized() or vec3(1, 0, 0)
  local up = right:cross(camFwd)
  local a = down and M.WORK or M.REST
  local shake = down and 0.004 * math.sin(t * 47) or 0
  items.setWork(camPos + right * (a[1] + shake) + camFwd * a[2] + up * a[3], (camFwd * (down and 0.9 or 0.35) - up * 0.4 - right * 0.3):normalized())
end

function M.info()
  if not aim then return { name = 'Tyre sealant', detail = 'One can, one tyre' } end
  return { name = M.name(aim.n), detail = M.words(aim.p) }
end

function M.keys(id, carrying)
  local it = items.get(id)
  if not (it and it.kind == M.KIND) then return nil end
  if not carrying then return { { key = 'LMB', text = 'Pick it up' }, { key = 'E', text = 'Take' } } end
  local out = {}
  if aim and aim.p <= M.FULL then out[1] = { key = 'LMB', text = down and 'keep holding' or 'hold: fill the tyre' } end
  out[#out + 1] = { key = 'RMB', text = 'Put it down', extra = #out > 0 }
  out[#out + 1] = { key = 'Z', text = 'Put it away', extra = true }
  return out
end

function M.hud(s)
  if cx.hands.held(M) then s.tool = s.tool or { on = true, out = down and math.min(1, t / M.WORK_S) or nil } end
end
function M.forget() down, aim, asked, M.had = false, nil, nil, nil end

function M.setup(c, recOf) cx, rec = c, recOf end
function M.on(is)
  known, late, down, aim, asked = {}, {}, false, nil, nil
  if is then cx.hands.register(M)
  else
    if cx.hands.held(M) then items.setWork(nil) end
    cx.hands.unregister(M)
  end
end

return M
