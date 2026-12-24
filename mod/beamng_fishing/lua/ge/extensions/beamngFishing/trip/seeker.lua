-- The game's side of the robot's sense for a wanted part (sense.lua has the rules): the dial by your charge, the ticks, the glow on the part, the word on its card.
-- What is wanted and where such parts are: world.lua's partsNear(pos, radius): { { x, y, z, m, unit | piece, part, want = wanted.lua's entry, item | car (vehicle ids, when it's
-- in the world), wreck | find (their ids) } ... }. robot.lua calls setup, start, stop, update and hud.
-- The glow is a small light of ours in the mod's orange where the part sits, and slow sparks over one that's in view. A light without a shadow lights only what faces it: one
-- under a shut bonnet stays under it and glimmers in the gaps, and a wall's far side stays dark. Sparks and light alike are gone behind a wall.
local sense = require('beamngFishing/trip/sense')
local places = require('beamngFishing/places')
local units = require('beamngFishing/trip/units')
local pieces = require('beamngFishing/trip/pieces')
local smalls = require('beamngFishing/trip/smalls')
local M = {}

M.ASK_S = 0.5               -- s between questions where there's one
M.SHOW_S = 0.1              -- ... between two words to the dial
M.LIGHTS = 3                -- parts that glow at once, the nearest
M.SEE_S = 0.35              -- s between looks whether a part is in view
M.COLOUR = '1 0.50 0.13'    -- the mod's orange, as light
M.RADIUS = { 1.1, 1.7, 2.0 } -- m a light reaches: at least, at most (by the part's size), and behind a panel
M.BRIGHT = { 420, 480 }     -- how bright it is in full: in view, and behind a panel (that one has a shadow: only the gaps let it out)
M.STEP, M.POINTS = 0.7, 5   -- its breath: a point every so many m along it, so many at most
M.GAPS = { { 0.90, 5 }, { 0.70, 3 } }     -- where light gets out of a shut bonnet: so far along its front edge, in so many points; the same up its sides
M.SILL, M.LOW = 5, 0.13     -- ... and from under a car: points along each side, so high (m)
M.BAY_M = 1.1               -- m: nearer to the bonnet's middle than this it's under it
M.MISS_M = 0.38             -- m: how far beside it your eyes may be for that
M.CARD_M = 3                -- m: a part looked at from no farther has its card
M.LOUD = { 0.34, 0.20 }     -- the ticks: on foot, at the wheel
M.SMALL = 0.12              -- m: half as big as a small part is taken for (an ECU, a turbo)
M.HOLDS = { engine = 'engine', gearbox = 'drive', susp_F = 'chassis', susp_R = 'chassis' }      -- which small parts (pieces.lua's groups) hang on a big one

local cx = nil
local on = false
local hits, askT, showT = {}, 0, 0
local ear = sense.new()
local now = nil             -- the one it follows: { hit, d }
local shown = nil           -- what the dial shows
local clock = 0
local lamps = {}            -- key -> { id, seen, wall, at, half, lookT }

local function world() return cx and cx.area('world') end
local function keyOf(h) return tostring(h.find or h.wreck or h.item or h.car) .. '/' .. tostring(h.unit or h.piece or h.part) end

-- What a hit is, of a car's: a unit's id, or a small part's (pieces.lua's, with its axle).
local function unitOf(h) return h.unit or h.piece end

------------------------------------------------------------------------------------------
-- where it is, to the hand's breadth

-- (what sits under a bonnet, what hangs under a car)
local BAY = { engine = true, radiator = true, gearbox = true }
local UNDER = { exhaust = true, susp_F = true, susp_R = true, fueltank = true, gearbox = true }
local function hidden(h, list, ways)
  if h.unit then return list[h.unit] == true end
  local k = pieces.kind(h.piece)
  return k ~= nil and ways[k.at] == true
end
local function inBay(h) return hidden(h, BAY, { bonnet = true }) end
local function isUnder(h) return hidden(h, UNDER, { jack = true, wheel = true }) end

local spots = {}            -- car .. unit -> { at = { x, y, z } in the car's own frame, half } (numbers only: a car's data is never kept)

local function onCar(o, unit)
  local id = o:getId() .. '/' .. tostring(unit)
  if spots[id] ~= nil then return spots[id] end
  spots[id] = false
  if not units.byId[unit] then                          -- (a small part: workshop's smalls.lua knows where it sits, in one place or on both sides)
    pcall(function()
      local p = smalls.get(o:getId(), unit)
      local at = p and smalls.spots(o:getId(), p) or {}
      if at[1] then spots[id] = { at = at[1], all = at, size = { M.SMALL, M.SMALL, M.SMALL }, half = M.SMALL } end
    end)
    return spots[id]
  end
  local shop = cx.area('workshop')
  pcall(function()
    local list = shop.dev.list(o:getId())
    local u = list and list[unit]
    if not u or u.part == '' then return end
    -- (what hangs on it and is a thing of its own isn't it: an engine's exhaust under the whole car)
    local without = {}
    for other, x in pairs(list) do
      if other ~= unit and #x.path > #u.path and x.path:sub(1, #u.path) == u.path then without[x.path] = true end
    end
    local m = require('beamngFishing/trip/parts').measure(extensions.core_vehicle_manager.getVehicleData(o:getId()).vdata, u, without)
    if m then spots[id] = { at = m.at, size = { m.half[1], m.half[2], m.half[3] }, half = math.max(m.half[1], m.half[2], m.half[3]) } end
  end)
  return spots[id]
end

-- Points along a thing's longest side, M.STEP m apart, M.POINTS at most (a 4 m exhaust breathes all along). pos: its middle, x, y, z: its axes, size: half its box.
local function along(pos, x, y, z, size)
  local k = size[1] >= size[2] and size[1] >= size[3] and 1 or size[2] >= size[3] and 2 or 3
  local axis, long = ({ x, y, z })[k], size[k]
  local n = math.max(1, math.min(M.POINTS, math.floor(2 * long / M.STEP + 0.5)))
  local out = {}
  for i = 1, n do out[i] = pos + axis * (long * ((2 * i - 1) / n - 1)) end
  return out
end

-- Where the light of something hidden gets out: along the front edge and the sides of a shut bonnet, under both sides of the car; nil: nowhere (it stands open, it's in the cabin).
local function gaps(h, w)
  local unit, bay = unitOf(h) or '', inBay(h)
  local o = h.car and (bay or isUnder(h)) and be:getObjectByID(h.car)
  if not o then return nil end
  local f, out = places.frame(o), {}
  local function put(x, y, z) out[#out + 1] = places.toWorld(f, { x, y, z }) end
  local lids = bay and require('beamngFishing/trip/lids')
  local lid = lids and (lids.state(h.car, 'engine') or lids.state(h.car, 'bonnet'))      -- (which lid is over the engine is known only once somebody worked on it)
  local b = bay and lid ~= 'open' and lid ~= 'gone' and onCar(o, 'bonnet')
  if b and (places.toWorld(f, b.at) - w.pos):length() < M.BAY_M then           -- (else its engine is at the other end)
    local a, s, front, side = b.at, b.size, M.GAPS[1], M.GAPS[2]
    for i = 1, front[2] do
      local x = (2 * (i - 1) / (front[2] - 1) - 1) * front[1]
      put(a[1] + x * s[1], a[2] - s[2] * (1.01 - 0.10 * x * x), a[3] - 0.62 * s[3])
    end
    for i = 1, side[2] do
      local y = (2 * (i - 1) / (side[2] - 1) - 1) * side[1]
      for _, x in ipairs({ -0.98, 0.98 }) do put(a[1] + x * s[1], a[2] + y * s[2], a[3] + (0.12 + 0.55 * y) * s[3]) end
    end
  elseif isUnder(h) then
    local hx = o:getSpawnWorldOOBB():getHalfExtents().x
    local s = onCar(o, unit)
    local long = s and math.max(0.25, s.size[2]) or 0.3
    for i = 1, M.SILL do
      for _, x in ipairs({ -0.78, 0.78 }) do put(x * hx, (s and s.at[2] or 0) + (2 * (i - 1) / (M.SILL - 1) - 1) * 0.8 * long, M.LOW) end
    end
  end
  return out[1] and out or nil
end

-- { pos, half, points } of a hit now, or nil: it isn't in the world yet.
local function whereIs(h)
  if h.item then
    local f = cx.items.frame(h.item)
    local it = f and cx.items.get(h.item)
    local half = it and it.data and it.data.half
    if not f then return nil end
    local pos = vec3(f.centre)
    if not (half and f.x and f.y and f.z) then return { pos = pos, half = 0.2, points = { pos } } end
    return { pos = pos, half = math.max(half[1], half[2], half[3]), points = along(pos, f.x:normalized(), f.y:normalized(), f.z:normalized(), half) }
  end
  local o = h.car and be:getObjectByID(h.car)
  if not o then return nil end
  local s = onCar(o, unitOf(h))
  if not s then
    local pos = vec3(o:getPosition()) + vec3(0, 0, 0.5)
    return { pos = pos, half = 0.5, points = { pos } }
  end
  places.zones(o)
  local fr = places.frame(o)
  local pos = places.toWorld(fr, s.at)
  -- (hidden, its light sits on top of it under the bonnet, or below the floor: in the middle of it its own metal would hold it in)
  local low, points = isUnder(h) and not inBay(h), nil
  if s.all then points = {} for i, a in ipairs(s.all) do points[i] = places.toWorld(fr, a) end end
  return { pos = pos, half = s.half, points = points or along(pos, fr.x, fr.y, fr.z, s.size), lamp = places.toWorld(fr, { s.at[1], s.at[2], low and M.LOW + 0.04 or s.at[3] + s.size[3] + 0.03 }) }
end

------------------------------------------------------------------------------------------
-- the glow

local function dark(key)
  local l = lamps[key]
  local o = l and l.id and scenetree.findObjectById(l.id)
  if o then o:delete() end
  lamps[key] = nil
end

local function lamp(l)
  local o = l.id and scenetree.findObjectById(l.id)
  if o then return o end
  l.radius, l.shade = nil, false
  o = createObject and createObject('PointLight')
  if not o then return nil end
  pcall(function()
    o.canSave = false
    o:setField('castShadows', 0, '0')
    o:setField('color', 0, M.COLOUR .. ' 1')
    o.isEnabled = true
  end)
  o:registerObject('')
  if scenetree.MissionGroup then pcall(function() scenetree.MissionGroup:addObject(o) end) end
  l.id = o:getId()
  return o
end

-- What stands between your eyes and it: nil (in view), 'panel', 'wall'. Its own metal and glass are no panel.
local function cover(h, pos)
  local s = beamngFishing_core and beamngFishing_core.sight
  if not (s and s.blocked) then return nil end
  local hit, what = s.blocked(core_camera.getPosition(), pos)
  if not hit then return nil end
  if what == 'wall' then return 'wall' end
  if h.item then return 'panel' end
  local d = units.byId[unitOf(h) or '']
  what = tostring(what):lower()
  if d and (d.sheet or d.wheel or d.quick) or what:find('glass') or what:find('windshield') or what == tostring(h.part):lower() then return nil end
  return 'panel'
end

-- Every drawn frame.
local function draw(_, _, dt)
  if not on then return end
  clock = clock + (dt or 0)
  local eye, n, keep = core_camera.getPosition(), 0, {}
  for _, h in ipairs(hits) do
    if h.m > sense.GLOW_M[1] + 5 or n >= M.LIGHTS then break end
    local w = (h.item or h.car) and whereIs(h)
    local d = w and (w.pos - eye):length()
    local k = d and sense.glow(d, clock, h.key) or 0
    if k > 0 then
      n, keep[h.key] = n + 1, true
      local l = lamps[h.key] or { half = w.half, lookT = 0 }
      lamps[h.key] = l
      l.lookT = l.lookT - (dt or 0)
      if l.lookT <= 0 then l.lookT, l.cover = M.SEE_S, cover(h, w.pos) end
      local o = l.cover ~= 'wall' and lamp(l) or nil
      if o then
        pcall(function()
          o:setPosition(l.cover and (w.lamp or w.pos) or w.pos + vec3(0, 0, math.min(0.6, w.half * 0.6) + 0.12))      -- (in view it hangs over it)
          local shade = l.cover ~= nil
          if shade ~= l.shade then l.shade = shade o:setField('castShadows', 0, shade and '1' or '0') end
          local r = l.cover and M.RADIUS[3] or math.max(M.RADIUS[1], math.min(M.RADIUS[2], 0.4 + l.half * 1.6))
          if r ~= l.radius then l.radius, o.radius = r, r end
          o.intensity = (l.cover and M.BRIGHT[2] or M.BRIGHT[1]) * k
          o:postApply()
        end)
      elseif l.id then keep[h.key] = nil end
      if l.cover ~= 'wall' then
        local gap = l.cover and gaps(h, w)
        for i, p in ipairs(gap or w.points) do cx.motes.steady('wantHalo' .. h.key .. i, gap and 'wantGap' or 'wantHalo', p) end
        if not l.cover and d < sense.GLOW_M[2] then cx.motes.steady('want' .. h.key, 'want', w.points[1 + math.floor(clock * 1.3) % #w.points]) end
      end
    end
  end
  for key in pairs(lamps) do if not keep[key] then dark(key) end end
end

local tool = { kinds = {}, draw = draw }

------------------------------------------------------------------------------------------
-- the dial, the ticks

local function show(s)
  if s == nil and shown == nil then return end
  shown = s
  if guihooks then guihooks.trigger('BeamNGFishingSense', s or { off = true }) end
end

-- (nothing is heard with a fish on, a screen up, in the dark)
local function hush()
  local ph = cx.st().phase
  local robot = cx.area('robot')
  return ph == 'bite' or ph == 'hooked' or cx.menuOpen() or (robot and robot.busy()) == true
end

function M.update(dt, pl)
  if not on or dt <= 0 then return end
  if not pl then hits, now = {}, nil show(nil) return end
  askT, showT = askT - dt, showT - dt
  if askT <= 0 then
    askT = M.ASK_S
    local w = world()
    hits = w and w.partsNear and w.partsNear(pl.pos, sense.FAR_M) or {}
    for _, h in ipairs(hits) do h.key = keyOf(h) end
    local h, d = sense.pick(hits, pl.pos, now and now.hit.key)
    now = h and { hit = h, d = d } or nil
  end
  if not now then show(nil) return end
  local h = now.hit
  now.d = math.sqrt((h.x - pl.pos.x) ^ 2 + (h.y - pl.pos.y) ^ 2 + (h.z - pl.pos.z) ^ 2)
  local quiet = { silent = cx.detector ~= nil and not cx.detector(), hush = hush() }
  local tick = sense.tick(ear, dt, h.key, now.d, cx.rand(), quiet)
  if tick then cx.sfx.play('robotTick', pl.walking and M.LOUD[1] or M.LOUD[2], 1.55 + 0.5 * sense.near(now.d)) end
  if tick or showT <= 0 then
    showT = M.SHOW_S
    local f = core_camera.getForward()
    local s = sense.sector(h, now.d, pl.pos, f, cx.clock(), not pl.walking)
    show({ mid = math.floor(s.mid + 0.5), half = math.floor(s.half + 0.5), near = math.floor(s.near * 100 + 0.5) / 100, here = s.here,
      every = math.floor(sense.every(now.d) * 100 + 0.5) / 100, quiet = not sense.audible(ear, h.key, quiet) or nil })
  end
end

------------------------------------------------------------------------------------------
-- its card

-- What it's wanted for, in words.
-- (in: it's in the thing the card is about, or under it)
function M.words(want, inside)
  local car = tostring(want.carName or want.model or 'car')
  return inside and string.format('Wanted: %s, for your %s', want.name, car) or 'Wanted for your ' .. car
end

local function hitOf(fn) for _, h in ipairs(hits) do if h.want and fn(h) then return h end end end

function M.hud(s)
  if not on then return end
  local st = cx.st()
  local h
  local itself = false                                 -- (the card is about the wanted thing, not about what it's in)
  if st.lookItem then
    h = hitOf(function(x) return x.item == st.lookItem end)
    itself = h ~= nil and not (h.want.piece and not h.piece)
  elseif cx.items.carried() then                       -- (a tool held to it)
    local shop = cx.area('workshop')
    local dev = s.target and shop and shop.dev or {}
    -- (what the gun is on, a big one or a small one by itself; or the big one a wanted small one hangs on: the wheel goes to it)
    local a = dev.bolted and dev.bolted() or dev.aimed and dev.aimed()
    if a and a.unit then
      h = hitOf(function(x) return x.car == a.id and unitOf(x) == a.unit.id end)
      itself = h ~= nil
      h = h or hitOf(function(x) return x.car == a.id and x.piece ~= nil and (pieces.kind(x.piece) or {}).group == M.HOLDS[a.unit.id] end)
    end
  else                                                 -- (bare hands, your eyes on it where it sits)
    local eye, f = core_camera.getPosition(), core_camera.getForward()
    h = hitOf(function(x)
      local w = x.car and x.m < M.CARD_M + 4 and whereIs(x)
      for _, p in ipairs(w and w.points or {}) do
        local d = p - eye
        local t = d:dot(f)
        if t > 0.2 and t < M.CARD_M and (d - f * t):length() < M.MISS_M then return cover(x, w.pos) ~= 'wall' end
      end
      return false
    end)
    if h and not s.target then s.look, s.target = h.want.name, { name = h.want.name } end
  end
  if not (h and s.target) then return end
  local u = units.byId[h.unit or '']
  s.target.wanted = M.words(h.want, not (itself or s.target.name == h.want.name or u and s.target.name == u.name))
end

------------------------------------------------------------------------------------------

function M.setup(ctx)
  cx = ctx
  cx.on('wanted', function() askT = 0 end)
  cx.on('carOff', function(id) for k in pairs(spots) do if k:match('^(%d+)/') == tostring(id) then spots[k] = nil end end end)
end

function M.start()
  on, hits, now, askT, ear, spots = true, {}, nil, 0, sense.new(), {}
  cx.hands.register(tool)
end

function M.stop()
  if not on then return end
  on = false
  cx.hands.unregister(tool)
  for key in pairs(lamps) do dark(key) end
  hits, now = {}, nil
  show(nil)
end

M.dev = { hits = function() return hits end, now = function() return now, shown end, ear = function() return ear end, lamps = function() return lamps end,
  give = function(list) hits, askT = list, 1e9 for _, h in ipairs(hits) do h.key = keyOf(h) end now = hits[1] and { hit = hits[1], d = hits[1].m } or nil end }      -- (hits of your own, to look at)

return M
