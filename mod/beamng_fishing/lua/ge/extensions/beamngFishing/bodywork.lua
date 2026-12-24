-- The debender: an air hammer that pulls a bent car straight, by hand, where you hold it (Far Cry's repair torch, My Summer
-- Car's body shop). It runs on beer, a bottle screwed in under its grip, hits harder with a cigar lit in its side, and
-- laughs at its work. Work it too long and it overheats: the bit glows, and white hot it may blow off what it's held on;
-- let go and it cools. In your hands it stays there without a button held (it's a tool, not a thing you drag along): the
-- left mouse held on bent metal works it, R puts the next bottle or cigar in from the backpack, E one that lies there.
-- The work on the car itself is the car's (lua/vehicle/extensions/bfishDebend.lua): it says how bent the place you look at
-- is (cm) and how many joints there are torn. The metal comes back to a good working shape, not to new: creases stay
-- where it was bent. Torn metal isn't mended: that takes a new part. core.lua passes the buttons, the frame and the HUD on.
local items = require('beamngFishing/items')
local trunk = require('beamngFishing/trunk')
local visuals = require('beamngFishing/visuals')
local sfx = require('beamngFishing/sfx')
local shape = require('beamngFishing/toolshapes')

local M = {}

M.KIND = 'debender'
M.kinds = { debender = true }   -- (hands.lua: a tool)
M.FEEDS = { beer = true, cigar = true }
M.REACH = 3.2               -- m from the eyes: metal farther than this isn't looked at
M.ARM = 2.1                 -- m from the eyes the bit reaches: farther, you step up to it
M.ASK_S = 0.1               -- s between looks at the car (how bent it is under your eyes)
M.BLOW_S = 0.1              -- s between the pulls (the ear hears 22 blows a second; the metal gets every other one)
M.POWER = 0.05              -- the share of the bend a pull takes at the tip: a dent goes in four seconds, a crushed front in
                            -- half a minute
-- The ball round the bit it works in, seen metal and what's behind it: the wheel makes it bigger or smaller. The pull
-- thins out faster than the ball grows: a big one does a whole front from one place, slower and for more beer.
M.SIZES = { 0.30, 0.45, 0.65, 0.95, 1.35, 1.8 }  -- m, its radius
M.SIZE = 3                  -- the one it starts with, POWER's
M.THIN = 2.3                -- the pull goes by (this ball / that one) to the power of this
M.POWER_MAX = 0.3           -- the most a pull takes
M.SHOW_S = 1.6              -- s the ball is plain to see after the wheel
M.CIGAR_X = 1.6             -- ... times this with a cigar lit
M.BEER_S = 30               -- s of hammering in a bottle: a crushed front, just
M.CIGAR_S = 90              -- s of hammering a cigar burns
-- The heat (0 .. 1: white hot)
M.HEAT_S = 22               -- s of hammering from cold to white hot (a cigar: CIGAR_HEAT times as fast)
M.CIGAR_HEAT = 1.25
M.COOL_S = 11               -- s from white hot to cold, let go of
M.GLOW = { 0.35, 0.55, 0.74, 0.9 }  -- where each step of the glow begins (workshop_shapes.py's debender_hot1 .. 4)
M.DANGER = 0.74             -- hotter than this it may blow ...
M.RISK = 0.045              -- ... so likely in a second when it's white hot, less before
M.AFTER = 0.45              -- the heat left when it has
M.LOW = 0.25                -- a bottle this empty is called low
M.SHAKE_M, M.SHAKE_HZ = 0.06, 7   -- m, Hz: how the thing itself is thrown about at work (the hands' spring leaves a few mm)
-- ... and the buzz over that, drawn (no spring could follow it): the head hammering, the body shaking against it
M.HAMMER_HZ = 21            -- blows a second (just off a third of 60 frames: it rattles, it doesn't stand still)
M.HAMMER_M = 0.008          -- m the head goes back and forth
M.BUZZ_M = 0.0028           -- m the body shakes
M.BUZZ_RAD = 0.011          -- rad it wags
M.RING_S = 0.18             -- s the buzz takes to come up, and to die away when the button is let go
M.REST = { 0.27, 0.80, -0.24 }  -- m to the right, ahead, up: where it's held when it isn't working
M.STRAIGHT = 0.15           -- cm: less than this to go, and there is nothing left to pull
M.WORDS = { { 2.5, 'Badly bent' }, { 0.6, 'Bent' }, { M.STRAIGHT, 'Nearly there' } }   -- cm, from the worst
M.SPRING_L = 0.0395         -- m: the open spring's length at rest (workshop_shapes.py)
M.DIAL_DEG = 240            -- a gauge's needle, from empty to full (upright at half)

local cx                    -- core.lua's: { P, save, st, send, menuOpen }
local hit = nil             -- under the eyes: { id, x, y, z, nx, ny, nz, bent, torn, car (cm, all of it), name, theirs }
local askIn, asked = 0, nil -- s to the next look, the car last asked
local down = false          -- the button is held
local blow = nil            -- s to the next pull; nil: not at work
local from = nil            -- how bent the place was when the button went down (the bar's start)
local said = nil            -- the card as last sent
local t = 0                 -- s it has shaken
local dry = false           -- told of the empty bottle, this press
local heat = 0              -- how hot the head is, 0 .. 1
local glow = nil            -- its light's object id
local shown = 0             -- s the ball is still plain to see
local buzz, buzzT = 0, 0    -- how hard it shakes now (0..1), s it has
local bare = nil            -- the item whose own mesh is hidden: in the hands it is drawn in its parts

function M.setup(c) cx = c end

------------------------------------------------------------------------------------------
-- the rules

-- What's in it: { beer, cigar }, s of hammering left. A new one comes with a full bottle and a cigar.
function M.tank(p)
  local d = type(p.debender) == 'table' and p.debender or { beer = M.BEER_S, cigar = M.CIGAR_S }
  d.beer = math.max(0, math.min(M.BEER_S, tonumber(d.beer) or 0))
  d.cigar = math.max(0, math.min(M.CIGAR_S, tonumber(d.cigar) or 0))
  d.size = math.max(1, math.min(#M.SIZES, math.floor(tonumber(d.size) or M.SIZE)))
  p.debender = d
  return d
end

-- The ball it works in now (m), and how hard it pulls in it, against POWER.
function M.ball(p)
  local r = M.SIZES[M.tank(p).size]
  return r, (M.SIZES[M.SIZE] / r) ^ M.THIN
end

-- s of hammering out of it. Returns the power of the pulls (0: no beer) and what ran out just now ('beer', 'cigar').
function M.burn(p, s)
  local d = M.tank(p)
  if d.beer <= 0 then return 0 end
  local _, thin = M.ball(p)
  local power, out = math.min(M.POWER_MAX, M.POWER * thin * (d.cigar > 0 and M.CIGAR_X or 1)), nil
  if d.cigar > 0 then
    d.cigar = math.max(0, d.cigar - s)
    if d.cigar <= 0 then out = 'cigar' end
  end
  d.beer = math.max(0, d.beer - s)
  if d.beer <= 0 then out = 'beer' end
  return power, out
end

-- The heat after dt s more, at work or not.
function M.warm(h, dt, working, cigar)
  if working then return math.min(1, h + dt / M.HEAT_S * (cigar and M.CIGAR_HEAT or 1)) end
  return math.max(0, h - dt / M.COOL_S)
end

-- How likely it blows in a second, that hot.
function M.risk(h) return h <= M.DANGER and 0 or M.RISK * ((h - M.DANGER) / (1 - M.DANGER)) ^ 2 end

-- The step of the glow (0: none).
function M.glowStep(h)
  local n = 0
  for i, from in ipairs(M.GLOW) do if h >= from then n = i end end
  return n
end

-- A part's name as you'd say it, from the car's own for it ('covet_door_L').
M.PARTS = { { 'hood', 'the bonnet' }, { 'bonnet', 'the bonnet' }, { 'door', 'a door' }, { 'fender', 'a wing' }, { 'bumper', 'a bumper' },
  { 'fascia', 'the front' }, { 'tailgate', 'the tailgate' }, { 'trunk', 'the boot lid' }, { 'hatch', 'the tailgate' }, { 'light', 'a light' },
  { 'mirror', 'a mirror' }, { 'grille', 'the grille' }, { 'spoiler', 'the spoiler' }, { 'glass', 'a window' }, { 'windshield', 'the windscreen' } }
function M.partName(part)
  for _, e in ipairs(M.PARTS) do if (part or ''):lower():find(e[1], 1, true) then return e[2] end end
  return 'a part'
end

-- What R puts in next: 'beer', 'cigar', or nil and why not. have: how many of each are in the backpack.
function M.wants(p, have)
  local d = M.tank(p)
  local beer, cigar = (have.beer or 0) > 0, (have.cigar or 0) > 0
  if d.beer <= M.BEER_S * M.LOW and beer then return 'beer' end
  if d.cigar <= 0 and cigar then return 'cigar' end
  if d.beer < M.BEER_S * 0.95 and beer then return 'beer' end
  if d.beer <= 0 then return nil, 'Out of beer, and none in your backpack' end
  if d.beer >= M.BEER_S * 0.95 and d.cigar > 0 then return nil, 'It has had enough' end
  return nil, 'Nothing for it in your backpack'
end

function M.fill(p, what)
  local d = M.tank(p)
  if what == 'beer' then d.beer = M.BEER_S elseif what == 'cigar' then d.cigar = M.CIGAR_S end
end

-- How bent, in words; and what's torn there (nothing said of a joint or two under a dent still to be pulled).
function M.words(bent, torn)
  local w = 'As straight as it gets'
  for _, e in ipairs(M.WORDS) do if bent >= e[1] then w = e[2] break end end
  local cm = bent >= M.STRAIGHT and string.format(' · %.1f cm out of shape', bent) or ''
  if torn > 0 and bent < M.WORDS[2][1] then return w .. ' · torn: it needs a new part' end
  return w .. cm
end

function M.fuelWords(p)
  local d = M.tank(p)
  local beer = d.beer <= 0 and 'Out of beer' or string.format('Beer %d %%', math.max(1, math.floor(100 * d.beer / M.BEER_S + 0.5)))
  return beer .. (d.cigar > 0 and ' · cigar lit' or ' · no cigar')
end

------------------------------------------------------------------------------------------
-- in your hands

-- The debender in your hands: its item id, or nil.
function M.held()
  local id = items.carried()
  local it = id and items.get(id)
  return it and it.kind == M.KIND and id or nil
end

function M.bent() return hit ~= nil and not hit.theirs and hit.bent >= M.STRAIGHT end
-- ... and near enough to work on?
local function inReach() return M.bent() and hit.far <= M.ARM end
function M.working() return blow ~= nil end

-- The car's answer (bfishDebend.lua's aim).
function M.sees(id, h)
  if id ~= asked then return end
  if not h then hit = nil return end
  h.id = id
  local o = be:getObjectByID(id)
  h.name = o and trunk.car(o).name or 'Car'
  h.far = (vec3(h.x, h.y, h.z) - core_camera.getPosition()):length()
  h.theirs = trunk.own ~= nil and not trunk.own(id)
  hit = h
end

local function say(why, sound)
  cx.st().banner = why
  if sound then sfx.play(sound) end
  cx.send()
end

-- It blew (the car's answer to burst): the bang, sparks and smoke, the part's name.
function M.blew(id, part)
  local at = hit and hit.id == id and vec3(hit.x, hit.y, hit.z)
  if at then
    visuals.motes.burst('embers', at, 0.25)
    visuals.motes.burst('blast', at, 0.12)
  end
  sfx.play('bang')
  local p = cx.P()
  M.tank(p).cigar = 0                                  -- (that put the cigar out)
  cx.save()
  say(part ~= '' and ('Too hot: it blew ' .. M.partName(part) .. ' off') or 'Too hot: it backfired')
end

-- The left mouse: true when it was for the tool (it isn't let go of with that button, nor by a click beside the car).
function M.press()
  if not M.held() then return false end
  down, from, dry = true, nil, false
  if hit and hit.theirs then sfx.play('fail') end
  return true
end

function M.release()
  if down and cx then cx.save() end                    -- (what it drank)
  down = false
  return M.held() ~= nil
end

local function took(what)
  M.fill(cx.P(), what)
  cx.save()
  sfx.play(what == 'beer' and 'bottle' or 'match')
  if what == 'beer' then M.burpIn = 0.7 end
  say(what == 'beer' and 'A fresh bottle' or 'Cigar lit: it hits harder')
end

-- R: the next bottle or cigar in, from the backpack.
function M.reload()
  local p = cx.P()
  local have = p.camp or {}
  local what, why = M.wants(p, have)
  if not what then say(why, 'fail') return end
  have[what] = have[what] - 1
  took(what)
end

-- E on a bottle or a cigar lying there, the debender in hand: it goes in. True when it did. (forget: its record gone)
function M.feed(id)
  local it = M.held() and id and items.get(id)
  if not (it and M.FEEDS[it.kind]) then return false end
  if cx.forget then cx.forget(it.data) end
  items.remove(id)
  took(it.kind)
  return true
end

-- The wheel (dir: 1 up, -1 down): a bigger ball, a smaller one.
function M.resize(dir)
  local d = M.tank(cx.P())
  local n = math.max(1, math.min(#M.SIZES, d.size + dir))
  if n ~= d.size then d.size = n sfx.play('tick', 0.5, 0.8 + 0.08 * (#M.SIZES - n)) end
  shown, askIn = M.SHOW_S, 0
  cx.send()
end

local function tell(id, s)
  local o = be:getObjectByID(id)
  if o then o:queueLuaCommand(s) end
end

-- Every frame of play on foot, before the items' own: where the tool is held, the pulls, the look at the car.
function M.update(dt, camPos, camFwd)
  if M.burpIn then
    M.burpIn = M.burpIn - dt
    if M.burpIn <= 0 then M.burpIn = nil sfx.play('burp') end
  end
  if not M.held() then M.forget() return end
  askIn, shown = askIn - dt, math.max(0, shown - dt)
  if askIn <= 0 then
    askIn = M.ASK_S
    local car = not cx.menuOpen() and trunk.lookAt(camPos, camFwd)
    if car then
      asked = car.id
      tell(car.id, string.format("if not bfishDebend then extensions.load('bfishDebend') end if bfishDebend then bfishDebend.aim(%.4f,%.4f,%.4f,%.5f,%.5f,%.5f,%.2f,%.2f) end",
        camPos.x, camPos.y, camPos.z, camFwd.x, camFwd.y, camFwd.z, M.REACH, (M.ball(cx.P()))))
    else asked, hit = nil, nil end
  end
  local p = cx.P()
  local wasHot = heat >= M.DANGER
  heat = M.warm(heat, dt, blow ~= nil, M.tank(p).cigar > 0)
  if wasHot ~= (heat >= M.DANGER) then cx.send() end
  if blow and hit and math.random() < M.risk(heat) * dt then
    tell(hit.id, string.format('if bfishDebend then bfishDebend.burst(%.3f,%.3f,%.3f) end', hit.nx, hit.ny, hit.nz))
    heat, down = M.AFTER, false
  end
  if down and inReach() and not cx.menuOpen() and M.tank(p).beer > 0 then
    from = math.max(from or 0, hit.bent)
    blow = (blow or 0) - dt
    t = t + dt
    local power, out = M.burn(p, dt)
    if blow <= 0 then
      blow = M.BLOW_S
      tell(hit.id, string.format('if bfishDebend then bfishDebend.pull(%.4f,%.2f) end', power, (M.ball(p))))
    end
    local hard = M.tank(p).cigar > 0 and 1 or 0
    sfx.loop('debender', 'hammer', { near = true, volume = 0.55, pitch = 0.96 + 0.08 * hard + 0.10 * heat + 0.02 * math.sin(t * 5) })
    if t > 0.45 then sfx.loop('debenderLaugh', 'laugh', { near = true, volume = 0.6 + 0.2 * hard, pitch = 1 + 0.18 * math.max(0, heat - 0.5) * 2 }) end   -- (hot, it laughs higher)
    if out == 'cigar' then say('The cigar is out') elseif out == 'beer' then sfx.play('burp') say('Out of beer: R puts a new bottle in') dry = true end
  else
    blow, t = nil, 0
    if down and M.bent() and not dry and M.tank(p).beer <= 0 then
      dry = true
      say((tonumber((p.camp or {}).beer) or 0) > 0 and 'Out of beer: R puts a new bottle in' or 'Out of beer. A market has some', 'fail')
    end
  end
  -- held to the side, its bit toward what you look at; at work, on the metal and shaking
  local right = camFwd:cross(vec3(0, 0, 1))
  right = right:length() > 1e-3 and right:normalized() or vec3(1, 0, 0)
  local up = right:cross(camFwd)
  local pos = camPos + right * M.REST[1] + camFwd * items.drawn(M.REST[2], hit and hit.far) + up * M.REST[3]
  local dir = (camPos + camFwd * 2.2 - pos):normalized()
  if hit and down and not hit.theirs and hit.far <= M.ARM then
    local at = vec3(hit.x, hit.y, hit.z)
    dir = (vec3(hit.nx, hit.ny, hit.nz) * -0.4 + (at - pos):normalized()):normalized()
    local x = dir:cross(vec3(0, 0, 1)):normalized()
    pos = at - dir * shape.tip[2] - x:cross(dir) * shape.tip[3] - x * shape.tip[1]
    if blow then
      local s = math.sin(t * M.SHAKE_HZ * 2 * math.pi)
      pos = pos + dir * (M.SHAKE_M * s) + x * (0.5 * M.SHAKE_M * math.sin(t * M.SHAKE_HZ * 7.3))
    end
  end
  items.setWork(pos, dir)
  local card = M.info()
  local now = card.detail .. tostring(M.bent()) .. tostring(down) .. (down and hit and math.floor(hit.bent * 20) or '')
  if now ~= said then said = now cx.send() end
end

-- The buzz (s: the time, k: how hard, 0..1): the body's shake (m: right, ahead, up), its wag (rad: right, up) and how far
-- out the head is (m).
function M.buzz(s, k)
  local w = 2 * math.pi * M.HAMMER_HZ * s
  local m, a = M.BUZZ_M * k, M.BUZZ_RAD * k
  return m * 0.7 * math.sin(w * 1.37 + 1), -m * 1.3 * math.sin(w), m * math.sin(w * 0.83 + 2),
    a * math.sin(w * 1.21), a * 1.2 * math.sin(w * 0.93 + 1), M.HAMMER_M * k * math.sin(w)
end

-- The item's own mesh hidden (id: it is drawn in its parts), or shown again (nil).
local function bareOnly(id)
  if id == bare then return end
  for _, e in ipairs({ { bare, 1 }, { id, 0 } }) do
    local o = e[1] and be:getObjectByID(e[1])
    if o and o.setMeshAlpha then pcall(function() o:setMeshAlpha(e[2], '') end) end
  end
  bare = id
end

-- The ball round the bit, a thin ring to the eyes and a breath of colour, plainer while the wheel turns; the bends in it,
-- seen or behind the panel, as sparks: red the worst, gone when they're out.
local function drawBall()
  if not (debugDrawer and hit and not hit.theirs and hit.far <= M.ARM and (M.bent() or shown > 0)) then return end
  local c, r = vec3(hit.x, hit.y, hit.z), M.ball(cx.P())
  local k = math.min(1, shown / 0.4)
  debugDrawer:drawSphere(c, r, ColorF(1, 0.55, 0.15, 0.035 + 0.07 * k), false)
  local n = (core_camera.getPosition() - c):normalized()
  local a = n:cross(vec3(0, 0, 1)):normalized()
  local b, prev = a:cross(n), nil
  local ink = ColorF(1, 0.62, 0.22, 0.30 + 0.5 * k)
  for i = 0, 48 do
    local w = 2 * math.pi * i / 48
    local q = c + a * (r * math.cos(w)) + b * (r * math.sin(w))
    if prev then debugDrawer:drawCylinder(prev, q, 0.0025, ink, false) end
    prev = q
  end
  local at = hit.at or {}
  for i = 1, #at - 3, 4 do
    local bad = math.min(1, at[i + 3] / 4)
    debugDrawer:drawSphere(vec3(at[i], at[i + 1], at[i + 2]), 0.004 + 0.005 * bad, ColorF(1, 0.72 - 0.42 * bad, 0.18, 0.45 + 0.3 * bad), false)
  end
end

-- The bit's own light on what's round it (nil: none).
local function shine(at)
  local o = glow and scenetree.findObjectById(glow)
  if not at then
    if o then o:delete() end
    glow = nil
    return
  end
  if not o then
    o = createObject and createObject('PointLight')
    if not o then return end
    pcall(function()
      o.canSave = false
      o:setField('castShadows', 0, '0')
      o.radius = 1.6
      o.isEnabled = true
    end)
    o:registerObject('')
    if scenetree.MissionGroup then pcall(function() scenetree.MissionGroup:addObject(o) end) end
    glow = o:getId()
  end
  pcall(function()
    local k = math.max(0, (heat - M.GLOW[1]) / (1 - M.GLOW[1]))
    o:setPosition(at)
    o:setField('color', 0, string.format('1 %.3f %.3f 1', 0.16 + 0.42 * k, 0.03 + 0.18 * k))
    o.intensity = 220 * k * k + 4
    o:postApply()
  end)
end

-- Its bottle, its cigar and its gauges' needles, on every debender there is (all: the items; keep: the models drawn; dt:
-- s of play). The one in your hands is drawn whole, in its parts: the head hammers, the spring works, the rest shakes.
function M.draw(keep, all, dt)
  local d
  local inHand = M.held()
  buzz = math.max(0, math.min(1, buzz + (blow and 1 or -1) * (dt or 0) / M.RING_S))
  buzzT = buzz > 0 and buzzT + (dt or 0) or 0
  bareOnly(inHand)
  if inHand then drawBall() end
  if not inHand or heat < M.GLOW[1] then shine(nil) end
  for id, it in pairs(all) do
    if it.kind == M.KIND then
      local f = items.frame(id)
      if f and f.y and f.z then
        d = d or M.tank(cx.P())
        local y, z = f.y:normalized(), f.z:normalized()
        local x = f.x:normalized()
        local head = 0
        if id == inHand then
          local a, b, c, r, u, h = M.buzz(buzzT, buzz)
          f.centre = f.centre + x * a + y * b + z * c
          y = (y + x * r + z * u):normalized()
          z = (z - y * z:dot(y)):normalized()
          x = y:cross(z)
          head = h
        end
        local function way(q) return x * q[1] + y * q[2] + z * q[3] end
        local function put(key, model, pos, fwd, up, size)
          keep[key .. id] = true
          visuals.place(key .. id, model, { pos = pos, fwd = fwd, up = up }, size or 1)
        end
        if id == inHand then
          local o = f.centre + way(shape.origin)
          put('debBody', 'debender_body', o, y, z)
          put('debHead', 'debender_head', o + y * head, y, z)
          local step = M.glowStep(heat)
          if step > 0 then
            put('debHot', 'debender_hot' .. step, o + y * head, y, z)
            local tip = f.centre + way(shape.tip) + y * head
            shine(tip - y * 0.03 + z * 0.03)
            if heat >= M.DANGER then visuals.motes.steady('debSteam', 'steam', tip - y * 0.05) end
          end
          put('debSpring', 'debender_spring', f.centre + way(shape.spring), y, z, vec3(1, 1 + head / M.SPRING_L, 1))
        end
        for key, e in pairs({ dialBeer = d.beer / M.BEER_S, dialSmoke = d.cigar / M.CIGAR_S }) do
          -- (at work the needles tremble)
          local a = math.rad((e - 0.5) * M.DIAL_DEG + buzz * 7 * math.sin(buzzT * 71 + e * 9))
          put(key, 'debender_needle', f.centre + way(shape[key]), y, z * math.cos(a) + x * math.sin(a))
        end
        if d.beer > 0 then
          put('debBeer', 'stow_beer', f.centre + way(shape.beer), y, z)
        end
        if d.cigar > 0 then
          local w = way(shape.cigarWay):normalized()
          local up = (z - w * z:dot(w)):normalized()
          local mid = f.centre + way(shape.cigar)
          -- (it burns down: the leaf shorter, its end nearer to the band)
          local from, long = shape.cigarBurnWay[1], shape.cigarBurnWay[2]
          local k = math.max(0.06, d.cigar / M.CIGAR_S)
          local low = mid - up * 0.0095
          put('debCigar', 'cigar_stub', low, w, up)
          put('debLeaf', 'cigar_leaf', low + w * from, w, up, vec3(1, k, 1))
          put('debEmber', 'cigar_ember', low + w * (from + long * k), w, up)
          visuals.motes.steady('debCigar' .. id, blow and items.carried() == id and 'cigarPuff' or 'cigar', mid + w * (from + long * k + 0.014))
        end
      end
    end
  end
end

------------------------------------------------------------------------------------------
-- the card at the crosshair and its keys

function M.info()
  local fuel = M.fuelWords(cx.P())
  if not hit then return { name = 'Debender', detail = fuel } end
  if hit.theirs then return { name = hit.name, detail = 'Not your car: only its driver can straighten it' } end
  if M.bent() and hit.far > M.ARM then return { name = hit.name, detail = M.words(hit.bent, 0) .. ' · step closer' } end
  return { name = hit.name, detail = M.words(hit.bent, hit.torn) }
end
function M.heat() return heat end
function M.setHeat(h) heat = h end                    -- (a dev handle: tests)

-- (over: what else is looked at, the debender in hand: a bottle or a cigar to put in it)
function M.keys(id, carrying, over)
  local it = items.get(id)
  if it and M.FEEDS[it.kind] and not carrying then return { { key = 'LMB', text = 'Hold: carry' }, { key = 'E', text = 'Take' } } end
  if not (it and it.kind == M.KIND) then return nil end
  if not carrying then return { { key = 'LMB', text = 'Pick it up' }, { key = 'E', text = 'Take' } } end
  local keys, p = {}, cx.P()
  local lying = over and over ~= id and items.get(over)
  if inReach() then keys[1] = { key = 'LMB', text = down and 'keep holding' or 'hold: bend it back' } end
  if lying and M.FEEDS[lying.kind] then
    keys[#keys + 1] = { key = 'E', text = lying.kind == 'beer' and 'Put this beer in it' or 'Light this cigar in it' }
  end
  local what, tank = M.wants(p, p.camp or {}), M.tank(p)
  if what and (tank.beer <= M.BEER_S * M.LOW or tank.cigar <= 0) then      -- (R tops it up before that too)
    keys[#keys + 1] = { key = 'R', text = string.format('%s (%d left)', what == 'beer' and 'New beer' or 'New cigar', p.camp[what]) }
  end
  keys[#keys + 1] = { key = 'MW', text = string.format('area: %.1f m across', 2 * M.ball(p)), extra = true }
  keys[#keys + 1] = { key = 'RMB', text = 'Put it down', extra = M.bent() }
  keys[#keys + 1] = { key = 'Z', text = 'Put it away', extra = M.bent() or (lying and M.FEEDS[lying.kind]) and true or nil }
  return keys
end

-- (the card goes down to the hotbar, off the metal you work on: app.vue. out: how much of the bend there is out)
function M.hud(s)
  if not M.held() then return end
  s.tool = { hot = heat >= M.DANGER and (heat >= M.GLOW[4] and 'White hot: let it cool!' or 'Red hot: let go and it cools') or nil }
  if down and from and hit and not hit.theirs then
    s.tool.out = math.max(0, math.min(1, (from - hit.bent) / math.max(0.01, from - M.STRAIGHT)))
  end
end

function M.forget()
  if hit or down or blow or said then items.setWork(nil) end
  if heat > 0 then heat = 0 end
  hit, down, blow, from, said, asked, askIn, t = nil, false, nil, nil, nil, nil, 0, 0
  if glow then shine(nil) end                          -- (the level gone or the mod unloading: its light with it)
end

return M
