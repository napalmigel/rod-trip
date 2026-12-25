-- Tyres on a trip: air and holes, two things (the rules: air.lua). One may lose its air on the way (trouble.lua): the car pulls, then flaps. The foot pump puts air in, a stroke at a time, as often as you like;
-- R turns it round and it lets air out. A can of sealant closes the hole: one can, one tyre. At a petrol station its own hose does the pump's work, with bare hands. Another wheel does it too (the
-- workshop's): each wheel keeps its air and its hole when it comes off (part.air, part.hole), a flat one off a wreck often has no hole at all, it has only stood too long.
-- The air itself is the car's (lua/vehicle/extensions/bfishTyre.lua). What each car's tyres have is kept in its record: rec.tyres = { FL = 1 (the right pressure) .. 0 }, rec.holes = { FL = min }.
local air = require('beamngFishing/trip/air')
local items = require('beamngFishing/items')
local trunk = require('beamngFishing/trunk')
local grip = require('beamngFishing/grip')
local M = {}

M.LEAK = 'event:>Vehicle>Failures>tire_leak'
M.COMPRESSOR = 'event:>Vehicle>Pneumatics>Air_Compressor'
M.SEALANT, M.PUMP = 'sealant', 'tyrepump'
M.kinds = { sealant = true, tyrepump = true }     -- (hands.lua: a tool)
M.REACH = 2.4               -- m from your eyes to a tyre
M.WORK_S = 4.2              -- s till the can is empty in it
M.ASK_S = 0.15
M.TELL_S = 2.5              -- s between two looks at the tyres of the car you drive
M.AFTER_S = 3.4             -- s after a car came until its tyres are as they were written down
M.LET_S = 0.1               -- s between the words to the car while air goes out, or comes out of a station's hose
M.STATION_M = 9             -- m from a petrol pump its air hose reaches
M.STATION_PAY = 1           -- $ for a car's four
M.REST, M.WORK = { 0.26, 0.60, -0.24 }, { 0.10, 0.72, -0.16 }   -- m right, ahead, up: where the can is held, at rest and at work
M.SIDE = { 0.24, 0.80, -0.36 }      -- ... and the pump, carried
M.OUT, M.ALONG = 0.24, 0.50 -- m from the wheel's middle to the pump on the ground: away from the car, to the right
M.PEDAL = { 0.62, 0.10 }    -- rad its pedal stands up and is trodden down to

local EXT = "if not bfishTyre then extensions.load('bfishTyre') end if bfishTyre then "
local UP = vec3(0, 0, 1)
local cx, recOf
local known = {}            -- vehicle id -> { FL = 1 .. 0 }
local holes = {}            -- vehicle id -> { FL = min }
local right = {}            -- vehicle id -> { FL = kPa }
local late = {}             -- vehicle id -> { t, levels, holes }
local aim = nil             -- the tyre looked at: { id, n, p (its air), x, y, z, r }
local way = 'in'            -- the pump's: yours to turn (R), and it stays so while it's in your hands
local work = nil            -- the button is held: { kind = 'seal' | 'pump' | 'let' | 'hose', id, n, k (its air now), from, to, t, s (in this stroke), pend }
local paid = {}             -- vehicle id -> it has had its dollar's worth at this station
local askT, tellT, asked = 0, 0, nil
local ghost = nil           -- the item id that's out of sight: the pump stands on the ground
local said = nil

local function tell(id, call) return cx.tell(id, EXT .. call .. ' end') end
local function unit() return settings and settings.getValue and settings.getValue('uiUnitPressure') or 'bar' end
local function put(t, id, n, x) t[id] = t[id] or {} t[id][n] = x end

function M.name(n) return air.name(n) .. ' tire' end
function M.levels(id) return known[id] end
function M.holes(id) return holes[id] end

-- The tyre loses its air in s seconds; pumped up again it has a hole of so many minutes.
function M.leak(id, n, s, hole)
  hole = hole or air.HOLE_MIN[1]
  put(holes, id, n, hole)
  tell(id, string.format('bfishTyre.leak(%q,%.1f,%.2f)', n, s, hole))
end

-- A car's answer (career.lua passes it on). True: it was for this.
function M.says(id, d)
  if d.all and not late[id] then
    known[id], holes[id], right[id] = d.all, type(d.holes) == 'table' and d.holes or holes[id] or {}, d.right or right[id]
  end
  -- (the game set it back, towed, put on its wheels: its tyres are as new by that, and get back what they had)
  if d.setBack then if known[id] and not late[id] then late[id] = { t = 0.4 } end return true end
  if d.tyre == nil then return d.all ~= nil end
  if id == asked then
    -- (at work: what it says counts, and what it hasn't been told yet. A tyre grows as it fills, and its pressure falls by that: what was pumped in is not what's in it)
    if work and work.kind ~= 'seal' and work.id == id and d.tyre and d.tyre.n == work.n then
      work.k = work.kind == 'hose' and d.tyre.p + work.pend or work.kind == 'let' and air.let(d.tyre.p, work.pend) or d.tyre.p
      d.tyre.p = work.k
    end
    aim = d.tyre and { id = id, n = d.tyre.n, p = d.tyre.p, x = d.tyre.x, y = d.tyre.y, z = d.tyre.z, r = d.tyre.r } or nil
  end
  return true
end

------------------------------------------------------------------------------------------
-- what is written down

local function wheelOf(u) return tostring(u):match('^wheel_(%u%u%d*)$') end

-- What a wreck's flat ones have: nobody has looked at them yet.
local function found(r)
  local l, h = {}, {}
  local roll = require('beamngFishing/trip/director').roll
  for _, n in ipairs(r.dress and r.dress.flat or {}) do l[n], h[n] = 0, air.wreckHole(roll(r.seed or 1, 'tyre', n), roll(r.seed or 1, 'hole', n)) end
  return next(l) and l or nil, h
end

-- A car came into the world: its tyres as they were.
function M.came(id, r)
  local l, h = r.tyres, r.holes
  if not l then l, h = found(r) end
  if not l and not (h and next(h)) then return end
  known[id], holes[id] = {}, {}
  for n, k in pairs(l or {}) do known[id][n] = k end
  for n, x in pairs(h or {}) do holes[id][n] = x end
  late[id] = { t = M.AFTER_S }
end
function M.went(id) known[id], holes[id], right[id], late[id], paid[id] = nil, nil, nil, nil, nil end
-- Into its record.
function M.write(r)
  if not (r.vid and known[r.vid]) or late[r.vid] then return end
  r.tyres, r.holes = {}, nil
  for n, k in pairs(known[r.vid]) do r.tyres[n] = math.floor(k * 1000 + 0.5) / 1000 end
  for n, x in pairs(holes[r.vid] or {}) do r.holes = r.holes or {} r.holes[n] = x end
end
local function note(id, n, k)
  if k then put(known, id, n, k) end
  local r = recOf and recOf(id)
  if r then M.write(r) end
end

-- A wheel comes off with its air and its hole, and brings them where it goes.
function M.wheelOff(id, u, part)
  local n = wheelOf(u)
  if not (n and part) then return end
  part.air, part.hole = known[id] and known[id][n] or 1, holes[id] and holes[id][n] or nil
  if known[id] then known[id][n] = nil end
  if holes[id] then holes[id][n] = nil end
  local r = recOf and recOf(id)
  if r and r.tyres then r.tyres[n] = nil end
  if r and r.holes then r.holes[n] = nil end
end
function M.wheelOn(id, u, part)
  local n = wheelOf(u)
  local r = recOf and recOf(id)
  if not (n and part) then return end
  local k = tonumber(part.air) or part.how == 'flat' and 0 or 1
  put(known, id, n, k) put(holes, id, n, part.hole)
  if r then
    r.tyres = r.tyres or {}
    r.tyres[n] = k
    if part.hole or r.holes then r.holes = r.holes or {} r.holes[n] = part.hole end
  end
  late[id] = { t = M.AFTER_S }
end

local function lua(t)
  local s = {}
  for n, x in pairs(t or {}) do s[#s + 1] = string.format('[%q]=%.3f', n, x) end
  return '{' .. table.concat(s, ',') .. '}'
end

function M.slow(dt, vid)                               -- (once a second; vid: the car you sit in or nil)
  for id, l in pairs(late) do
    l.t = l.t - dt
    if l.t <= 0 then
      late[id] = nil
      tell(id, 'bfishTyre.set(' .. lua(known[id]) .. ',' .. lua(holes[id]) .. ') bfishTyre.tell()')
    end
  end
  tellT = tellT - dt
  if vid and tellT <= 0 then
    tellT = M.TELL_S
    tell(vid, 'bfishTyre.tell()')
  end
end

------------------------------------------------------------------------------------------
-- at work

local function kindInHand()
  local id = cx.hands.held(M)
  local it = id and items.get(id)
  return id, it and it.kind
end

local function holeAt(a) return a and holes[a.id] and holes[a.id][a.n] or nil end
local function gauge(a, k) return air.gauge(k, right[a.id] and right[a.id][a.n], unit()) end

-- What a press would do to it now, or nil and why not.
local function jobNow(kind)
  if not aim then return nil, 'Aim at a tire' end
  if kind == M.SEALANT then
    local to, why = air.seal(aim.p, holeAt(aim))
    return to and { kind = 'seal', to = to, text = 'Hold: seal' } or nil, why
  end
  local j, why = air.job(aim.p, way)
  return j and { kind = j.way == 'in' and 'pump' or 'let', to = j.to, text = j.text } or nil, why
end

local function begin(j)
  work = { kind = j.kind, id = aim.id, n = aim.n, k = aim.p, from = aim.p, to = j.to, t = 0, s = air.STROKE_S, pend = 0 }
end

local function flush()
  if not (work and work.pend > 0) then return end
  if work.kind == 'let' then tell(work.id, string.format('bfishTyre.let(%q,%.4f)', work.n, work.pend))
  elseif work.kind == 'hose' then tell(work.id, string.format('bfishTyre.pump(%q,%.4f)', work.n, work.pend)) end
  work.pend = 0
end

-- The button is up, or it's done (why: said).
local function stop(why, sound)
  local w = work
  if not w then return end
  flush()
  work = nil
  if w.kind ~= 'seal' and math.abs(w.k - w.from) > 0.002 then
    if aim and aim.id == w.id and aim.n == w.n then aim.p = w.k end
    note(w.id, w.n, w.k)
    if w.k >= air.SOFT and w.from < air.SOFT then cx.emit('tyre', w.id, w.n) end
    cx.save()
  end
  if why then cx.banner(why, sound or 'tick') end
  cx.send()
end

local function reached(w)
  local at = M.name(w.n) .. ': ' .. gauge(w, w.k)
  if w.to == 1 then return at .. (holes[w.id] and holes[w.id][w.n] and ' · puncture' or '') end
  return at
end

-- A stroke of the pump: heard, and into the tyre.
local function stroke(w)
  local more = air.stroke(w.k, w.to)
  if more < 1e-4 then return false end
  w.k = w.k + more
  tell(w.id, string.format('bfishTyre.pump(%q,%.4f)', w.n, more))
  cx.sfx.play('pump', 0.75, 1.15 + 0.35 * math.min(1, w.k))
  return w.to - w.k > 1e-3
end

-- dt s of it; false: it's over.
local function labour(dt)
  local w = work
  w.t = w.t + dt
  w.k = air.left(w.k, w.kind ~= 'seal' and holes[w.id] and holes[w.id][w.n] or nil, dt)
  if w.kind == 'seal' then
    -- (you hear the hole, the game's own leaking tyre, and it dies away as the glue closes it)
    local k = math.max(0, 1 - w.t / M.WORK_S)
    cx.sfx.loop('sealant', M.LEAK, { near = true, volume = 0.75 * k ^ 1.3, pitch = 0.92 + 0.10 * k })
    return w.t < M.WORK_S
  elseif w.kind == 'pump' then
    w.s = w.s + dt
    while w.s >= air.STROKE_S do
      w.s = w.s - air.STROKE_S
      if not stroke(w) then return false end
    end
    -- (and the air going in with it)
    local into = w.s / 0.34
    if into < 1 then cx.sfx.loop('tyreIn', M.LEAK, { near = true, volume = 0.30 * math.sin(math.pi * into), pitch = 1.25 + 0.4 * math.min(1, w.k) }) end
    return true
  elseif w.kind == 'let' then
    local s = math.min(dt, math.max(0, air.OUT_S * math.log(w.k / w.to)))
    w.k, w.pend = air.let(w.k, s), w.pend + s
    if w.pend >= M.LET_S or s < dt then flush() end
    cx.sfx.loop('tyreOut', M.LEAK, { near = true, volume = 0.35 + 0.45 * math.min(1, w.k), pitch = 0.85 + 0.35 * math.min(1, w.k) })
    return s >= dt
  end
  -- a petrol station's hose
  local more = math.max(0, math.min(air.STATION * dt, w.to - w.k))
  w.k, w.pend = w.k + more, w.pend + more
  if w.pend >= air.STATION * M.LET_S or more < air.STATION * dt then flush() end
  cx.sfx.loop('tyreIn', M.LEAK, { near = true, volume = 0.35, pitch = 1.3 })
  cx.sfx.loop('tyreAir', M.COMPRESSOR, { near = true, volume = 0.45 })
  return more >= air.STATION * dt
end

local function finishSeal(id)
  local w, it = work, items.get(id)
  local had = holes[w.id] and holes[w.id][w.n]
  tell(w.id, string.format('bfishTyre.seal(%q,%.3f,2.5)', w.n, w.to))
  put(holes, w.id, w.n, nil)
  if it and it.data.key then require('beamngFishing/profile').forget(cx.P(), it.data.key) end
  items.remove(id)
  cx.banner(M.name(w.n) .. (had and ': sealed' or ': ' .. gauge(w, w.to)), 'goal')
  cx.emit('tyre', w.id, w.n)
  work, aim = nil, nil
  note(w.id, w.n, w.to)
  cx.save()
  cx.send()
end

function M.press()
  local _, kind = kindInHand()
  local j, why = jobNow(kind)
  if not j then cx.banner(why, 'fail') return true end
  begin(j)
  if kind == M.SEALANT then cx.sfx.play('click', 0.9) end
  return true
end
function M.release() if work and work.kind ~= 'hose' then stop() end end

-- R: the pump lets air out, and pumps again.
function M.reload()
  local _, kind = kindInHand()
  if kind ~= M.PUMP then return end
  stop()
  way = way == 'in' and 'out' or 'in'
  cx.sfx.play('tick', 0.6)
  cx.send()
end

-- Where the pump stands while it works: on the ground beside the wheel, its hose to the valve. { pos, fwd (along the wheel), out }.
local function ground(a, camPos)
  local c = vec3(a.x, a.y, a.z)
  local out = vec3(camPos.x - c.x, camPos.y - c.y, 0)
  out = out:length() > 1e-3 and out:normalized() or vec3(1, 0, 0)
  local along = out:cross(UP)
  local p = c + out * M.OUT + along * M.ALONG
  local g = be and be.getSurfaceHeightBelow and be:getSurfaceHeightBelow(vec3(p.x, p.y, c.z + 0.3))
  return { pos = vec3(p.x, p.y, g and g > -1e5 and g or c.z - (a.r or 0.3)), fwd = along, out = out, valve = c + out * 0.10 - UP * 0.55 * (a.r or 0.3) }
end
local stand = nil           -- ... now, or nil

-- (while it stands on the ground the thing in your hands isn't seen: it's never there twice)
local function hide(id)
  if ghost == id then return end
  for x, a in pairs({ [ghost or false] = 1, [id or false] = 0 }) do
    local o = x and be:getObjectByID(x)
    if o and o.setMeshAlpha then pcall(function() o:setMeshAlpha(a, '', false) end) end
  end
  ghost = id
end

local function askCar(camPos, camFwd, car)
  if car then
    asked = car
    tell(car, string.format('bfishTyre.aim(%.3f,%.3f,%.3f,%.4f,%.4f,%.4f,%.2f)', camPos.x, camPos.y, camPos.z, camFwd.x, camFwd.y, camFwd.z, M.REACH))
  else asked, aim = nil, nil end
end

local HOSE = { 0.05, 0.05, 0.05, 1 }
local function hose(from, to, sag)
  if not (debugDrawer and from and to) then return end
  local ink, prev = ColorF(HOSE[1], HOSE[2], HOSE[3], HOSE[4]), from
  for i = 1, 10 do
    local k = i / 10
    local q = from + (to - from) * k - UP * (4 * sag * k * (1 - k))
    debugDrawer:drawCylinder(prev, q, 0.0065, ink, false)
    prev = q
  end
end

function M.update(dt, camPos, camFwd)
  local id, kind = kindInHand()
  if not id then
    if M.had then M.had, aim, said, way = nil, nil, nil, 'in' stop() items.setWork(nil) hide(nil) stand = nil end
    return
  end
  M.had = true
  askT = askT - dt
  if askT <= 0 then
    askT = M.ASK_S
    local car = not cx.menuOpen() and trunk.near(camPos, 1.6)[1]
    askCar(camPos, camFwd, car and car.id)
  end
  if work and not (aim and aim.id == work.id and aim.n == work.n) then stop() end
  if work then
    local w = work
    if not labour(dt) then
      if w.kind == 'seal' then finishSeal(id) return end
      stop(reached(w))
    else aim.p = w.k end
  end
  local a = kind == M.PUMP and M.SIDE or work and M.WORK or M.REST
  stand = kind == M.PUMP and work and aim and aim.x and ground(aim, camPos) or nil
  hide(stand and id or nil)
  local flat = camFwd:cross(UP)
  flat = flat:length() > 1e-3 and flat:normalized() or vec3(1, 0, 0)
  local up = flat:cross(camFwd)
  if stand then items.setWork(stand.pos + UP * 0.10, stand.fwd)
  elseif kind == M.PUMP then items.setWork(camPos + flat * a[1] + camFwd * a[2] + up * a[3], UP:cross(flat):normalized())
  else
    local shake = work and 0.004 * math.sin(work.t * 47) or 0
    items.setWork(camPos + flat * (a[1] + shake) + camFwd * a[2] + up * a[3], (camFwd * (work and 0.9 or 0.35) - up * 0.4 - flat * 0.3):normalized())
  end
  local now = (aim and aim.id .. aim.n .. math.floor(aim.p * 200) or '') .. (work and work.kind .. math.floor(work.t * 8) or '')
  if now ~= said then said = now cx.send() end
end

-- drawn: the pump on the ground, its pedal going down and up, its hose to the valve; or the station's hose
function M.draw(keep)
  if stand and work then
    local s = work.kind == 'pump' and work.s / air.STROKE_S or 1
    local down = work.kind == 'pump' and (s < 0.42 and math.sin(math.pi / 2 * s / 0.42) or math.cos(math.pi / 2 * math.min(1, (s - 0.42) / 0.45))) or 0
    local a = M.PEDAL[1] + (M.PEDAL[2] - M.PEDAL[1]) * down
    local f = stand.fwd
    keep.tyrePump, keep.tyrePedal, keep.tyreBarrel, keep.tyreRod = true, true, true, true
    cx.visuals.place('tyrePump', 'pump_base', { pos = stand.pos, fwd = f, up = UP }, 1)
    -- (hinged at the back of its base, 11 cm behind its middle)
    local hinge = stand.pos - f * 0.125 + UP * 0.030
    local fwd, up = (f * math.cos(a) + UP * math.sin(a)):normalized(), (UP * math.cos(a) - f * math.sin(a)):normalized()
    cx.visuals.place('tyrePedal', 'pump_pedal', { pos = hinge, fwd = fwd, up = up }, 1)
    -- the barrel from its bearing towards the pedal, the rod from there into it (tools/assets/trip_fluids.py's numbers)
    local foot, head = stand.pos + f * 0.105 + UP * 0.045, hinge + fwd * 0.150
    local d = (head - foot):normalized()
    cx.visuals.place('tyreBarrel', 'pump_barrel', { pos = foot, fwd = d, up = UP }, 1)
    cx.visuals.place('tyreRod', 'pump_rod', { pos = head, fwd = d * -1, up = UP }, 1)
    hose(stand.pos + f * 0.13 + UP * 0.03, stand.valve, 0.05)
  end
  -- (a station's lies on the ground and comes from behind you: straight from its pump it would go through the car)
  if work and work.lies and aim and aim.x then
    hose(work.lies.valve, work.lies.near, 0.02)
    hose(work.lies.near, work.lies.far, -0.01)
  end
end

------------------------------------------------------------------------------------------
-- a petrol station's air: with bare hands at a tyre near one of its pumps

local function post(p)
  local c = cx.area and cx.area('career')
  local best, bestD
  for _, q in ipairs(c and c.pumps and c.pumps() or {}) do
    local d = (vec3(q.x, q.y, p.z) - p):length()
    if math.abs(q.z - p.z) < 4 and d < M.STATION_M and (not bestD or d < bestD) then best, bestD = q, d end
  end
  return best and vec3(best.x, best.y, best.z + 0.9) or nil
end

local hoseT, atPost = 0, nil
M.looker = { order = 50 }
function M.looker.look(camPos, camFwd, carrying)
  if carrying or not (cx and cx.active and cx.active()) then return nil end
  local now = os.clockhp()
  if now > hoseT then
    hoseT, atPost = now + (atPost and M.ASK_S or 0.6), post(camPos)
    local car = atPost and not cx.menuOpen() and trunk.near(camPos, 1.4)[1]
    if atPost or asked then askCar(camPos, camFwd, car and car.id) end
  end
  if not atPost then if work and work.kind == 'hose' then stop() end return nil end
  if not aim or late[aim.id] then return nil end
  local w = work and work.kind == 'hose' and work or nil
  if not w and aim.p > air.RIGHT - 0.03 and aim.p < air.HARD then return nil end
  -- (once a car and station)
  local at = paid[aim.id]
  local pay = not (at and (at - atPost):length() < 3 * M.STATION_M) and M.STATION_PAY or 0
  return { name = M.name(aim.n), detail = gauge(aim, w and w.k or aim.p) .. ' / ' .. gauge(aim, 1), panel = 'tyres',
    keys = { { key = 'LMB', text = w and 'Keep holding' or 'Hold: inflate' .. (pay > 0 and ' · $' .. pay or '') } },
    grab = function(is)
      if not is then if work and work.kind == 'hose' then stop() end return end
      if not aim then return end
      if pay > 0 then
        local c = cx.area('career')
        if not (c and c.pay and c.pay(pay, 'Air')) then cx.banner('$' .. pay .. ' short', 'fail') return end
        paid[aim.id] = atPost
      end
      begin({ kind = 'hose', to = 1 })
      if not aim.x then return end
      local g = ground(aim, camPos)
      local c = vec3(aim.x, aim.y, 0) + UP * (g.pos.z + 0.012)
      work.lies = { valve = g.valve, near = c + g.out * 0.42 + g.fwd * 0.10, far = c + g.out * 2.4 + g.fwd * 0.9 }
    end }
end

-- (hands.lua calls update only with a tool; this one goes on by itself)
local walker = { kinds = {} }
function walker.update(dt)
  if not (work and work.kind == 'hose') then return end
  if not (aim and aim.id == work.id and aim.n == work.n and cx.hands.looking()) then stop() return end
  local w = work
  if w.k > w.to then                                   -- (too hard: the station's gauge lets it out)
    local s = math.min(dt, air.OUT_S * math.log(w.k / w.to))
    w.k = air.let(w.k, s)
    tell(w.id, string.format('bfishTyre.let(%q,%.4f)', w.n, s))
    cx.sfx.loop('tyreOut', M.LEAK, { near = true, volume = 0.6, pitch = 1.1 })
    if s < dt then stop(reached(w)) end
  elseif not labour(dt) then stop(reached(w)) end
  if work then aim.p = w.k end
  cx.send()
end

------------------------------------------------------------------------------------------
-- cards, keys, the HUD

local function carName(id)
  local r = recOf and recOf(id)
  if r and r.name then return r.name end
  local o = be:getObjectByID(id)
  return o and trunk.car(o).name or 'Car'
end

function M.info()
  local _, kind = kindInHand()
  local name = kind == M.PUMP and 'Tire pump' or 'Tire sealant'
  if not aim then return { name = name, detail = kind == M.PUMP and 'Aim at a tire' or 'Repairs one tire' } end
  if kind == M.PUMP then return { name = name, detail = M.name(aim.n) } end
  local word = air.words(aim.p, holeAt(aim))
  return { name = M.name(aim.n), detail = word }
end

function M.keys(id, carrying)
  local it = items.get(id)
  if not (it and M.kinds[it.kind]) then return nil end
  if not carrying then return grip.lying() end
  local out = {}
  local j = work or jobNow(it.kind)
  if aim and j then out[1] = { key = 'LMB', text = work and 'Keep holding' or j.text } end
  if it.kind == M.PUMP and aim then out[#out + 1] = { key = 'R', text = way == 'in' and 'Deflate' or 'Inflate' } end
  out[#out + 1] = { key = 'RMB', text = 'Put down', extra = #out > 0 }
  out[#out + 1] = { key = 'Z', text = 'Put away', extra = true }
  return out
end

-- The list of the four, as that under a bonnet.
local function panel(s, now)
  local l = known[aim.id]
  if not l then return end
  local levels = {}
  for n, k in pairs(l) do levels[n] = k end
  levels[aim.n] = work and work.k or aim.p
  s.panel = { title = carName(aim.id), car = true, rows = air.rows({ levels = levels, holes = holes[aim.id], right = right[aim.id] }, now, unit()) }
end

function M.hud(s)
  local _, kind = kindInHand()
  if not kind then return end
  s.tool = s.tool or {}
  if kind == M.SEALANT then
    s.tool.on, s.tool.out = true, work and math.min(1, work.t / M.WORK_S) or nil
    if aim then
      for i = #(s.itemKeys or {}), 1, -1 do if s.itemKeys[i].key == '' then table.remove(s.itemKeys, i) end end      -- (that the car is shut is no matter here)
      panel(s, { what = aim.n })
    end
    return
  end
  -- the pump: its gauge, the arrow, the tyre
  s.tool.can = { liquid = 'pump', name = 'Aim at a tire' }
  if not aim then return end
  local k = work and work.k or aim.p
  s.tool.can = { liquid = 'pump', name = 'Target ' .. gauge(aim, 1), level = k / air.BAR, mark = 1 / air.BAR, words = gauge(aim, k) }
  local j, why = jobNow(kind)
  s.tool.flow = { ok = work ~= nil or j ~= nil, busy = work and true or nil, why = not work and not j and why or nil, way = way, liquid = 'tyre', name = M.name(aim.n), of = carName(aim.id) }
  for i = #(s.itemKeys or {}), 1, -1 do if s.itemKeys[i].key == '' then table.remove(s.itemKeys, i) end end
  panel(s, { what = aim.n, way = way, from = work and work.from or nil, idle = not s.tool.flow.ok or nil })
end

-- (mode.lua's: the list while the station's air goes in)
function walker.hud(s)
  local seen = cx.hands.looking()
  if seen and seen.panel == 'tyres' and aim and not cx.hands.held(M) then
    panel(s, { what = aim.n, way = aim.p > air.HARD and 'out' or 'in', from = work and work.from or nil })
  end
end

function M.forget() stop() aim, asked, M.had, way, stand, atPost = nil, nil, nil, 'in', nil, nil hide(nil) end

function M.setup(c, of)
  cx, recOf = c, of
  if not c.on then return end
  c.on('unitOff', M.wheelOff)
  c.on('unitOn', M.wheelOn)
  c.on('rest', function(is) for id in pairs(known) do tell(id, string.format('bfishTyre.rest(%s)', tostring(is == true))) end end)      -- (nobody at the keys: rest.lua)
end
function M.on(is)
  known, holes, right, late, paid, work, aim, asked = {}, {}, {}, {}, {}, nil, nil, nil
  if is then cx.hands.register(M) cx.hands.register(walker) cx.hands.looker(M.looker)
  else
    if cx.hands.held(M) then items.setWork(nil) end
    hide(nil)
    stand = nil
    cx.hands.unregister(M) cx.hands.unregister(walker) cx.hands.unregister(M.looker)
  end
end

return M
