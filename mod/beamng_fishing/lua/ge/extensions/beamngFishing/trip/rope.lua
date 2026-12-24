-- The tow rope (docs/trip/design.md §7, "Stranded"): a strap with a hook at either end. With it in your hands E at a car's end, low, hooks one end there; E at another
-- car's end the other. From then on it pulls: slack first, then taut, like webbing that gives a little. The car you drive leads; the other one rolls behind,
-- steers after the rope and brakes a little when it comes nearer (lua/vehicle/extensions/bfishTow.lua: each car's own side). Too hard a jerk and it snaps;
-- knotted, once, it's shorter. E at either end takes it off.
-- The pull is worked out here, once for both cars, from where the two hooks are and how fast they part: whatever one is pulled with, the other is too.
-- The rules are pure (tests/test_trip_rope.lua); fluids.lua sets it up.
local items = require('beamngFishing/items')
local M = {}

M.KIND = 'towrope'
M.LONG = 5.5                -- m from hook to hook
M.KNOTTED = 4.0             -- m, once it has snapped and been knotted
M.SPRING = 12000            -- N/m: how much it gives (a small car pulled along: a hand's breadth or two)
M.DAMP = 2600               -- N s/m: webbing swallows most of a jerk, it doesn't throw the cars together
M.SNAP_N = 15000            -- N: more than this (a gentle start: 7000; the foot down with three metres of slack: 16000) ...
M.SNAP_S = 0.03             -- ... for so long, and it's in two
M.REACH = 2.4               -- m from the eyes to a hook's place ...
M.WIDE = 0.5                -- ... and how far beside it you may look
M.KNOT_S = 3                -- s to knot it
M.TAUT_N = 120              -- N: from here on the one behind lets go of its handbrake
M.NEAR = 0.94               -- of its length: nearer than this the one behind brakes
M.STOP_M = 1.8              -- m between the hooks: it means to have stopped by then
M.STOPS = 7.5               -- m/s2 a car on full brakes slows with, about
M.STAND_S = 2.5             -- s both have stood: its handbrake is on again
M.KEEP_S = 0.12             -- s a car goes on pulling without a new word
M.ASK_S = 1                 -- s between askings where a car's hooks go
M.POINTS = 14               -- pieces it's drawn in

------------------------------------------------------------------------------------------
-- rules

-- The rope's pull (N): d m from hook to hook, long: its length, apart: m/s they part (< 0: they come together), kg: the two cars' weights. Between light cars it's
-- softer, or a frame's lag would shake them.
function M.tension(d, long, apart, kgA, kgB)
  local more = d - long
  if more <= 0 then return 0 end
  local both = (kgA or 1000) * (kgB or 1000) / ((kgA or 1000) + (kgB or 1000))
  local k, c = math.min(M.SPRING, both * 22), math.min(M.DAMP, both * 5)
  return math.max(0, k * more + c * apart * math.min(1, more / 0.03))
end

-- How hard the one behind brakes: d m of long between the hooks, coming nearer with v m/s; slows: m/s2 the one in front brakes with (its lights are seen: as
-- hard as that, as soon as the rope hangs).
function M.brake(d, long, v, slows)
  local slack = M.NEAR * long - d
  local seen = (slows or 0) > 2 and d < long and math.min(1, slows / M.STOPS) or 0
  if slack <= 0 or v <= 0.05 then return seen end
  -- (gently while there's room; as hard as it takes to stop a car's length short when there isn't)
  local need = v * v / (2 * math.max(0.3, d - M.STOP_M)) / 7
  return math.min(1, math.max(math.min(0.5, v * 0.2 + slack / long * 0.3), need, seen))
end

-- How deep it hangs (m) over a gap of d, long as it is.
function M.sag(d, long)
  if d >= long then return 0 end
  return math.sqrt(3 / 8 * d * (long - d)) + (d < 0.5 and 0.2 or 0)
end

-- What's left of one that snapped: its record changed; false: nothing worth keeping.
function M.torn(rec)
  if rec.knots then return false end
  rec.torn = true
  return true
end
function M.knot(rec) rec.torn, rec.knots, rec.long = nil, 1, M.KNOTTED end
function M.longOf(rec) return tonumber(rec and rec.long) or M.LONG end

M.ENDS = { front = 'front', back = 'back' }

------------------------------------------------------------------------------------------
-- the game

local cx, tell, nameOf, fluids
local hooks = {}            -- vehicle id -> { front = node, back = node, kg, asked (s ago) }
local first = nil           -- the one end that's on, the rope still in your hands: { car, e }
local tied = nil            -- { rec, a = { car, e }, b = { car, e }, long, d, apart, over, n (N), lead, rolls, stood }
local waiting = nil         -- of a road gone on with: { rec, a = { rec id, e }, b, s }
local knotting = nil        -- s at it
local ground = { t = 0 }    -- the heights under it, looked up now and then
local posed = false         -- it's held at your side

function M.setup(c, t, n, f) cx, tell, nameOf, fluids = c, t, n, f end

local function say(id, s) tell(id, 'if not bfishTow then extensions.load("bfishTow") end if bfishTow then ' .. s .. ' end') end

function M.says(id, d)
  hooks[id] = { front = tonumber(d.front), back = tonumber(d.back), kg = tonumber(d.kg) or 1000, asked = 0 }
end

-- (a car made anew has other nodes, and nothing of ours in it)
function M.drop(id) hooks[id] = nil end

local function ask(id)
  local h = hooks[id]
  if h and (h.kg or h.asked < M.ASK_S) then return end
  hooks[id] = { asked = 0 }
  say(id, 'bfishTow.ask()')
end

local function hookAt(id, e)
  local o, h = be:getObjectByID(id), hooks[id]
  if not (o and h and h[e]) then return nil end
  return vec3(o:getPosition()) + vec3(o:getNodePosition(h[e]))
end

-- The car's end you look at, low: { car, e, p }, or nil.
local function lookEnd(camPos, camFwd)
  local best, bestT
  for id, d in pairs(fluids.dev.cars()) do
    local o = d.cap and be:getObjectByID(id)
    if o and (vec3(o:getPosition()) - camPos):length() < 8 then
      if not (hooks[id] and hooks[id].kg) then ask(id) end
      for e in pairs(M.ENDS) do
        local p = hookAt(id, e)
        local q = p and p - camPos
        local along = q and q:dot(camFwd)
        if q and along > 0.2 and q:length() < M.REACH and (q - camFwd * along):length() < M.WIDE and (not bestT or along < bestT) then best, bestT = { car = id, e = e, p = p }, along end
      end
    end
  end
  return best
end

local function placeWords(a) return nameOf(a.car) .. ', ' .. M.ENDS[a.e] end

local function sound(name, v) cx.sfx.play(name, v or 0.8) end

-- It's off: into your hands, or where it lies (at).
local function off(at)
  local t = tied
  if not t then return end
  tied = nil
  for _, x in ipairs({ t.a, t.b }) do if be:getObjectByID(x.car) then say(x.car, string.format('bfishTow.let(%s)', tostring(x.car ~= t.lead))) end end
  cx.state('fluids').rope = nil
  if at then
    items.spawn(M.KIND, t.rec, at, vec3(1, 0, 0))
  elseif not require('beamngFishing/outing').intoHands({ kind = 'gear', rec = t.rec }) then
    items.spawn(M.KIND, t.rec, core_camera.getPosition() + core_camera.getForward() * 0.6, vec3(1, 0, 0))
  end
  cx.saveProfile()
end

local function snap()
  local a, b, rec = hookAt(tied.a.car, tied.a.e), hookAt(tied.b.car, tied.b.e), tied.rec
  local keep = M.torn(rec)
  sound('bang', 0.7)
  local mid = (a + b) * 0.5
  local t = tied
  if keep then off(mid + vec3(0, 0, 0.1))
  else
    tied = nil
    for _, x in ipairs({ t.a, t.b }) do say(x.car, string.format('bfishTow.let(%s)', tostring(x.car ~= t.lead))) end
    require('beamngFishing/profile').forget(cx.P(), rec.key)
    cx.state('fluids').rope = nil
    cx.saveProfile()
  end
  cx.banner(keep and 'The rope snapped. It lies there: a knot will do, once' or 'It snapped at the knot. That was the rope', 'fail')
  cx.emit('ropeSnapped', t.lead, t.lead == t.a.car and t.b.car or t.a.car)
end

local function tie(rec, a, b)
  tied = { rec = rec, a = a, b = b, long = M.longOf(rec), apart = 0, over = 0, n = 0, stood = 0 }
  ask(a.car) ask(b.car)
  local function id(x) local r = cx.cars and cx.cars.of(x.car) return { r and r.id, x.e } end
  cx.state('fluids').rope = { rec = rec, a = id(a), b = id(b) }
end

local function hook(a)
  local id = items.carried()
  local it = id and items.get(id)
  if not (it and it.kind == M.KIND) then return end
  if it.data.torn then cx.banner('It is in two: knot it first', 'fail') return end
  if not first then
    first = { car = a.car, e = a.e }
    sound('tick')
    cx.banner('On the ' .. nameOf(a.car) .. "'s " .. M.ENDS[a.e] .. '. The other hook goes on another car')
    cx.send()
    return
  end
  if first.car == a.car then
    if first.e == a.e then first = nil sound('tick') cx.send() return end
    cx.banner('That is the same car', 'fail')
    return
  end
  local p, q = hookAt(first.car, first.e), hookAt(a.car, a.e)
  local long = M.longOf(it.data)
  if not (p and q) then first = nil return end
  if (p - q):length() > long + 0.15 then cx.banner(string.format('%.1f m short: bring the cars nearer', (p - q):length() - long), 'fail') return end
  local rec = it.data
  items.remove(id)
  tie(rec, first, { car = a.car, e = a.e })
  first = nil
  sound('thud', 0.5)
  cx.saveProfile()
  cx.banner('Hooked on. Pull away gently: slack first, then it is taut')
end

-- The two cars on it: { lead, behind, d, long, n }, or nil. (The one you drive leads.)
function M.tied()
  if not tied then return nil end
  local lead = tied.lead or tied.a.car
  return { lead = lead, behind = lead == tied.a.car and tied.b.car or tied.a.car, d = tied.d, long = tied.long, n = tied.n, rolls = tied.rolls }
end

local function pull(dt, pl)
  local t = tied
  local a, b = hookAt(t.a.car, t.a.e), hookAt(t.b.car, t.b.e)
  if not (a and b) then
    for _, x in ipairs({ t.a, t.b }) do
      if not be:getObjectByID(x.car) then
        local at = a or b
        off(at and at + vec3(0, 0, 0.1) or nil)
        return
      end
      if not (hooks[x.car] and hooks[x.car].kg) then ask(x.car) end
    end
    t.d = nil
    return
  end
  local way = b - a
  local d = way:length()
  way = d > 1e-3 and way * (1 / d) or vec3(0, 1, 0)
  if t.d then
    local v = (d - t.d) / dt
    if math.abs(v) > 60 then t.d, t.apart = d, 0 return end                  -- (one of them was put somewhere else)
    t.apart = t.apart + (v - t.apart) * math.min(1, dt * 40)
  end
  t.d = d
  if d > t.long + 6 then off(a + vec3(0, 0, 0.1)) cx.banner('The rope came off', 'fail') return end
  local n = M.tension(d, t.long, t.apart, hooks[t.a.car].kg, hooks[t.b.car].kg)
  t.over = n > M.SNAP_N and t.over + dt or 0
  n = math.min(n, M.SNAP_N)
  t.n = n
  if t.over > M.SNAP_S then snap() return end
  local driven = pl and not pl.walking and pl.veh and pl.veh:getId()
  if driven == t.a.car or driven == t.b.car then
    if t.lead ~= driven then                           -- (you changed cars: this one is yours to drive, the other stands till it is pulled)
      if t.lead then
        say(t.lead, 'bfishTow.let(true)')
        say(driven, 'bfishTow.let(false)')
      end
      t.lead, t.rolls, t.go, t.slows = driven, false, nil, 0
    end
  else driven = nil end
  if n > 0 then
    local f = way * n
    say(t.a.car, string.format('bfishTow.pull(%q,%.1f,%.1f,%.1f,%.3f)', t.a.e, f.x, f.y, f.z, M.KEEP_S))
    say(t.b.car, string.format('bfishTow.pull(%q,%.1f,%.1f,%.1f,%.3f)', t.b.e, -f.x, -f.y, -f.z, M.KEEP_S))
  end
  if not t.lead then return end
  local behind = t.lead == t.a.car and t.b or t.a
  local o = be:getObjectByID(behind.car)
  local slow = o and o:getVelocity():length() < 0.25
  if driven and n > M.TAUT_N then t.rolls = true end
  t.stood = (slow and n < M.TAUT_N) and t.stood + dt or 0
  if t.rolls and (t.stood > M.STAND_S or (not driven and slow)) then
    t.rolls = false
    say(behind.car, 'bfishTow.let(true)')
  end
  local front = be:getObjectByID(t.lead)
  local go = front and vec3(front:getVelocity()):dot(vec3(front:getDirectionVector())) or 0
  if t.go then t.slows = (t.slows or 0) + (((math.abs(t.go) - math.abs(go)) / dt) - (t.slows or 0)) * math.min(1, dt * 15) end
  t.go = go
  if t.rolls then
    local w = behind == t.b and way * -1 or way
    -- (hooked by its tail it goes backwards: its wheels straight)
    local level = behind.e == 'front' and vec3(w.x, w.y, 0) or o:getDirectionVector()
    say(behind.car, string.format('bfishTow.follow(%.3f,%.3f,%.3f)', level.x, level.y, M.brake(d, t.long, -t.apart, t.slows)))
  end
end

-- The strap between two points: pieces of webbing end to end (tools/assets/trip_fluids.py's rope_strap, a metre long), a hook at either end reaching for the car.
local function strap(keep, p, q, long, hooked)
  local now = os.clockhp()
  local look = now - ground.t > 0.12
  if look then ground.t = now end
  local sag, prev = M.sag((q - p):length(), long), nil
  for i = 0, M.POINTS do
    local u = i / M.POINTS
    local x = p + (q - p) * u - vec3(0, 0, sag * 4 * u * (1 - u))
    if look then ground[i] = be:getSurfaceHeightBelow(vec3(x.x, x.y, math.max(p.z, q.z) + 0.1)) end
    if ground[i] and x.z < ground[i] + 0.012 then x.z = ground[i] + 0.012 end
    if prev then
      local way = x - prev
      local l = way:length()
      if l > 1e-3 then
        way = way * (1 / l)
        local side = way:cross(vec3(0, 0, 1))
        side = side:length() > 1e-3 and side:normalized() or vec3(1, 0, 0)
        local up = side:cross(way)
        local at = { pos = prev, fwd = way, up = up }
        keep['rope' .. i] = true
        cx.visuals.place('rope' .. i, 'rope_strap', at, vec3(1, l * 1.02, 1))
        if i == 1 then
          keep.ropeHookA = true
          cx.visuals.place('ropeHookA', 'rope_hook', { pos = prev + way * 0.05, fwd = way * -1, up = up }, 1)
        elseif i == M.POINTS and hooked then
          keep.ropeHookB = true
          cx.visuals.place('ropeHookB', 'rope_hook', { pos = x - way * 0.05, fwd = way, up = up }, 1)
        end
      end
    end
    prev = x
  end
end

function M.update(dt, pl)
  if not (cx and cx.active()) then return end
  for _, h in pairs(hooks) do h.asked = (h.asked or 0) + dt end
  if waiting then
    waiting.s = waiting.s + dt
    local at = {}
    for id in pairs(fluids.dev.cars()) do
      local r = cx.cars and cx.cars.of(id)
      for _, k in ipairs({ 'a', 'b' }) do if r and r.id == waiting[k][1] then at[k] = { car = id, e = waiting[k][2] } end end
    end
    if at.a and at.b then tie(waiting.rec, at.a, at.b) waiting = nil
    elseif waiting.s > 30 then
      tied = { rec = waiting.rec, a = { car = -1 }, b = { car = -1 } }      -- (one of them isn't there any more: here it is)
      waiting = nil
      off(core_camera.getPosition() + core_camera.getForward() * 0.8)
    end
  end
  if tied and dt > 0 then pull(dt, pl) end
end

------------------------------------------------------------------------------------------
-- in the hands

M.tool = { kinds = { [M.KIND] = true } }

local function held()
  local id = items.carried()
  local it = id and items.get(id)
  if it and it.kind == M.KIND then return id, it end
end

function M.tool.press()
  local _, it = held()
  if it and it.data.torn then knotting = 0 end
end
function M.tool.release() knotting = nil end

function M.tool.update(dt, camPos, camFwd)
  local _, it = held()
  if it then                                           -- (low at your right, out of the way of what you look at)
    local right = camFwd:cross(vec3(0, 0, 1))
    right = right:length() > 1e-3 and right:normalized() or vec3(1, 0, 0)
    posed = true
    items.setWork(camPos + right * 0.34 + camFwd * 0.74 - vec3(0, 0, 0.34), vec3(0, 0, 1):cross(right))
  elseif posed then
    posed = false
    items.setWork(nil)
  end
  if not it then
    if first and cx then first = nil end               -- (put down: its hook comes off too)
    knotting = nil
    return
  end
  if first then
    local p = hookAt(first.car, first.e)
    if not p or (p - camPos):length() > M.longOf(it.data) + 1 then
      first = nil
      cx.banner("That's as far as it goes: the hook came off", 'tick')
      cx.send()
    end
  end
  if knotting then
    knotting = knotting + dt
    if knotting >= M.KNOT_S then
      knotting = nil
      M.knot(it.data)
      sound('tick')
      cx.saveProfile()
      cx.banner(string.format('Knotted: %.0f m of it left', M.KNOTTED))
      cx.send()
    end
  end
end

function M.tool.info()
  local _, it = held()
  if not it then return nil end
  return { name = 'Tow rope', detail = it.data.torn and 'In two' or first and 'One end is on the ' .. nameOf(first.car) .. "'s " .. M.ENDS[first.e] or it.data.knots and 'Knotted: 4 m, once more and it is gone' or 'For two cars' }
end

function M.tool.keys(id, carrying)
  local it = items.get(id)
  if not (it and it.kind == M.KIND) then return nil end
  if not carrying then return { { key = 'LMB', text = 'Pick it up' }, { key = 'E', text = 'Take' } } end
  local keys = {}
  if it.data.torn then keys[1] = { key = 'LMB', text = knotting and 'keep holding' or 'hold: knot it together' } end
  keys[#keys + 1] = { key = 'RMB', text = 'Put it down' }
  keys[#keys + 1] = { key = 'Z', text = 'Put it away' }
  return keys
end

function M.tool.hud(s)
  local _, it = held()
  if not it then return end
  s.tool = s.tool or {}
  if knotting then s.tool.out = math.min(1, knotting / M.KNOT_S) end
end

-- (every drawn frame, on foot and in a car)
function M.tool.draw(keep)
  if not (cx and cx.active()) then return end
  if tied then
    local a, b = hookAt(tied.a.car, tied.a.e), hookAt(tied.b.car, tied.b.e)
    if a and b then strap(keep, a, b, tied.long, true) end
  end
  local _, it = held()
  local p = first and it and hookAt(first.car, first.e)
  if p then
    local f = items.frame(items.carried())
    if f then strap(keep, p, f.centre, math.min(M.longOf(it.data), (p - f.centre):length() + 0.6)) end
  end
end

function M.tool.forget() first, knotting = nil, nil end

M.looker = { order = 22 }
function M.looker.look(camPos, camFwd, carrying)
  if not (cx and cx.active()) then return nil end
  local it = carrying and items.get(carrying)
  local rope = it and it.kind == M.KIND
  if not rope and (carrying or not tied) then return nil end
  local a = lookEnd(camPos, camFwd)
  if not a then return nil end
  if not rope then
    for _, x in ipairs({ tied.a, tied.b }) do
      if x.car == a.car and x.e == a.e then
        return { name = 'Tow rope', detail = 'on the ' .. placeWords(a), keys = { { key = 'E', text = 'Take it off' } }, use = function() off() sound('tick') cx.banner('The rope is off') end }
      end
    end
    return nil
  end
  if it.data.torn then return nil end
  local same = first and first.car == a.car
  return { detail = placeWords(a), keys = { { key = 'E', text = not first and 'Hook it on here' or same and first.e == a.e and 'Take the hook off again' or same and 'The same car: go to the other one' or 'The other hook here' } },
    use = function() hook(a) end }
end

------------------------------------------------------------------------------------------
-- the road

function M.start()
  local s = cx.state('fluids')
  waiting = s.rope and s.rope.rec and { rec = s.rope.rec, a = s.rope.a or {}, b = s.rope.b or {}, s = 0 } or nil
end

function M.stop()
  if tied then for _, x in ipairs({ tied.a, tied.b }) do if be:getObjectByID(x.car) then tell(x.car, "if bfishTow then bfishTow.let(false) extensions.unload('bfishTow') end") end end end
  first, tied, waiting, knotting, hooks = nil, nil, nil, nil, {}
end

M.dev = { hooks = function() return hooks end, at = hookAt, tie = function(rec, a, b) tie(rec, a, b) end, off = off, now = function() return tied end }

return M
