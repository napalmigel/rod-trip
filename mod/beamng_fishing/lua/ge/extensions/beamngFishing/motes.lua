-- Particles: the spray of a fish at the surface, a campfire's flames, its smoke and embers, steam off a pan, the breath in
-- the cold, the mist on the water at dawn, fireflies. The game has the pictures (its own art/shapes/particles), but its emitters are made for cars: these are its
-- pictures again at the size of a hand, defined here when first used. burst() for a moment, steady() for as long as it is
-- asked for every frame. Game only: without the engine (the tests) nothing happens.
local M = {}

M.POOL = 18                       -- bursts at once
local ART = 'art/shapes/particles/'
local NODE = 'lightExampleEmitterNodeData1'     -- (the game's plain emitter node: BeamNG's own tools use it)

-- What each is: tex (the game's own; from '/': a path of the mod's); add (it glows: added to the light behind it); size: m across over its life; colour: r, g, b; alpha
-- over its life; life, vary: ms; gravity (< 0: it rises); drag; speed, spread: m/s and degrees off its way; every: ms
-- between two; spin: degrees a second at most; soft: m from the ground or the water it fades over.
M.KINDS = {
  spray = { tex = 'Particle_spray.dds', size = { 0.10, 0.20, 0.30, 0.22 }, alpha = { 0.2, 0.9, 0.7, 0.0 }, life = 700,
    vary = 220, gravity = 1, drag = 0.4, speed = 3.0, dv = 1.1, spread = 40, every = 4, spin = 240, wind = 0 },
  crown = { tex = 'sea_splash2.dds', size = { 0.22, 0.55, 0.80, 0.95 }, alpha = { 0.1, 0.8, 0.5, 0.0 }, life = 520,
    vary = 140, gravity = 0.9, drag = 1.0, speed = 2.0, dv = 0.7, spread = 30, every = 8, spin = 160, wind = 0 },
  sprayBig = { tex = 'Particle_spray.dds', size = { 0.18, 0.36, 0.52, 0.36 }, alpha = { 0.2, 0.9, 0.7, 0.0 }, life = 950,
    vary = 260, gravity = 1, drag = 0.4, speed = 4.3, dv = 1.5, spread = 38, every = 4, spin = 240, wind = 0 },
  crownBig = { tex = 'sea_splash2.dds', size = { 0.4, 1.0, 1.45, 1.7 }, alpha = { 0.1, 0.8, 0.5, 0.0 }, life = 640,
    vary = 160, gravity = 0.9, drag = 1.0, speed = 2.9, dv = 0.9, spread = 26, every = 8, spin = 160, wind = 0 },
  flame = { tex = 'afterfire_orange_flame.dds', add = true, size = { 0.10, 0.42, 0.30, 0.03 }, alpha = { 0.0, 0.9, 0.6, 0.0 },
    colour = { 1, 0.86, 0.72 }, life = 640, vary = 260, gravity = -0.24, drag = 0.9, speed = 0.55, dv = 0.25, spread = 20,
    every = 30, spin = 50, offset = 0.10, wind = 0.12 },
  flameLow = { tex = 'afterfire_orange_flame.dds', add = true, size = { 0.04, 0.18, 0.13, 0.01 }, alpha = { 0.0, 0.7, 0.45, 0.0 },
    colour = { 1, 0.72, 0.5 }, life = 480, vary = 200, gravity = -0.18, drag = 0.9, speed = 0.3, dv = 0.12, spread = 28,
    every = 45, spin = 50, offset = 0.10, wind = 0.1 },
  smoke = { tex = 'particle_smoke_soft_02.dds', size = { 0.14, 0.40, 0.95, 1.7 }, alpha = { 0.0, 0.16, 0.10, 0.0 },
    colour = { 0.62, 0.64, 0.68 }, life = 5200, vary = 1400, gravity = -0.075, drag = 1.1, speed = 0.55, dv = 0.2,
    spread = 12, every = 150, spin = 40, wind = 0.6 },
  embers = { tex = 'firefly.png', add = true, size = { 0.022, 0.030, 0.022, 0.008 }, alpha = { 1, 1, 0.8, 0.0 },
    colour = { 1, 0.55, 0.2 }, life = 2100, vary = 1100, gravity = -0.10, drag = 0.7, speed = 0.9, dv = 0.5, spread = 26,
    every = 150, spin = 0, offset = 0.08, wind = 0.4 },
  breath = { tex = 'particle_smoke_soft_02.dds', size = { 0.03, 0.10, 0.20, 0.30 }, alpha = { 0.0, 0.03, 0.014, 0.0 },
    colour = { 0.95, 0.97, 1.0 }, life = 1300, vary = 300, gravity = -0.02, drag = 2.2, speed = 0.55, dv = 0.15, spread = 9,
    every = 55, spin = 40, offset = 0.01, wind = 0.35 },
  cigar = { tex = 'particle_smoke_soft_02.dds', size = { 0.010, 0.030, 0.075, 0.13 }, alpha = { 0.0, 0.20, 0.10, 0.0 },
    colour = { 0.80, 0.83, 0.88 }, life = 1500, vary = 500, gravity = -0.02, drag = 1.0, speed = 0.13, dv = 0.05, spread = 10,
    every = 55, spin = 40, offset = 0.003, wind = 0.3 },
  cigarPuff = { tex = 'particle_smoke_soft_02.dds', size = { 0.02, 0.08, 0.17, 0.28 }, alpha = { 0.0, 0.34, 0.16, 0.0 },
    colour = { 0.80, 0.83, 0.88 }, life = 1700, vary = 500, gravity = -0.05, drag = 1.4, speed = 0.55, dv = 0.25, spread = 26,
    every = 28, spin = 90, offset = 0.004, wind = 0.3 },
  blast = { tex = 'particle_smoke_soft_02.dds', size = { 0.15, 0.6, 1.1, 1.6 }, alpha = { 0.0, 0.5, 0.22, 0.0 },
    colour = { 0.36, 0.34, 0.33 }, life = 1800, vary = 600, gravity = -0.05, drag = 2.2, speed = 2.6, dv = 1.2, spread = 80,
    every = 6, spin = 120, offset = 0.05, wind = 0.3 },
  steam = { tex = 'particle_smoke_soft_02.dds', size = { 0.05, 0.13, 0.24, 0.36 }, alpha = { 0.0, 0.16, 0.08, 0.0 },
    colour = { 0.95, 0.96, 1.0 }, life = 1500, vary = 500, gravity = -0.07, drag = 1.2, speed = 0.3, dv = 0.12, spread = 20,
    every = 90, spin = 60, offset = 0.05, wind = 0.3 },
  jet = { tex = 'particle_smoke_soft_02.dds', size = { 0.02, 0.10, 0.24, 0.42 }, alpha = { 0.0, 0.34, 0.13, 0.0 },
    colour = { 0.96, 0.97, 1.0 }, life = 900, vary = 260, gravity = -0.05, drag = 1.6, speed = 2.2, dv = 0.5, spread = 7,
    every = 14, spin = 120, offset = 0.01, wind = 0.3 },         -- (the bioreactor's valve and whistle: trip/boiler.lua)
  bones = { tex = 'Particle_spray.dds', size = { 0.03, 0.05, 0.06, 0.05 }, alpha = { 0.9, 0.9, 0.8, 0.0 },
    colour = { 0.86, 0.82, 0.70 }, life = 800, vary = 200, gravity = 1, drag = 0.3, speed = 1.7, dv = 0.8, spread = 24,
    every = 9, spin = 300, wind = 0 },
  mist = { tex = '/art/shapes/beamngFishing/mist.png', size = { 9, 13, 17, 20 }, alpha = { 0.0, 0.07, 0.055, 0.0 },
    colour = { 0.90, 0.94, 1.0 }, life = 16000, vary = 3000, gravity = 0, drag = 0.2, speed = 0.2, dv = 0.12, spread = 90,
    every = 100, spin = 0, wind = 0.25, soft = 0.6 },   -- (a sheet, low and wide: mist_texture.py. It never turns)
  want = { tex = 'firefly.png', add = true, size = { 0.012, 0.030, 0.024, 0.008 }, alpha = { 0.0, 0.85, 0.5, 0.0 },
    colour = { 1, 0.52, 0.14 }, life = 2600, vary = 700, gravity = -0.012, drag = 0.4, speed = 0.12, dv = 0.07, spread = 85,
    every = 260, spin = 0, offset = 0.16, wind = 0.1 },          -- (over a part you look for: trip/seeker.lua)
  wantHalo = { tex = 'firefly.png', add = true, size = { 0.35, 0.85, 0.95, 0.60 }, alpha = { 0.0, 0.20, 0.14, 0.0 },
    colour = { 1, 0.46, 0.10 }, life = 2600, vary = 300, gravity = 0, drag = 0.1, speed = 0.02, dv = 0.01, spread = 90,
    every = 900, spin = 0, offset = 0.03, wind = 0, soft = 0.25 },      -- (its breath: behind a panel only the gaps show it)
  wantGap = { tex = 'firefly.png', add = true, size = { 0.02, 0.055, 0.075, 0.03 }, alpha = { 0.0, 0.70, 0.38, 0.0 },
    colour = { 1, 0.46, 0.10 }, life = 1900, vary = 500, gravity = -0.004, drag = 0.2, speed = 0.05, dv = 0.03, spread = 60,
    every = 640, spin = 0, offset = 0.05, wind = 0.05, soft = 0.03 },
  firefly = { tex = 'firefly.png', add = true, size = { 0.02, 0.075, 0.06, 0.015 }, alpha = { 0.0, 1.0, 0.25, 0.0 },
    colour = { 0.72, 1.0, 0.30 }, life = 2300, vary = 900, gravity = 0, drag = 0.1, speed = 0.30, dv = 0.2, spread = 100,
    every = 60, spin = 0, wind = 0 },
}

local made = {}                   -- kind -> its emitter's name, or false (it can't be)
local bursts, steadies = {}, {}   -- { id, kind, left } ...; key -> { id, kind, wanted }
local TIMES = { 0, 0.22, 0.62, 1 }

local function define(kind)
  if made[kind] ~= nil then return made[kind] end
  made[kind] = false
  local k = M.KINDS[kind]
  if not (k and createObject and scenetree and scenetree.findObject) then return false end
  local name = 'bfish_' .. kind .. '_emitter'
  if scenetree.findObject(name) then made[kind] = name return name end        -- (from before a reload)
  local ok = pcall(function()
    local p = createObject('ParticleData')
    local tex = k.tex:sub(1, 1) == '/' and k.tex:sub(2) or ART .. k.tex
    p:setField('textureName', 0, tex)
    p:setField('animTexName', 0, tex)
    local c = k.colour or { 1, 1, 1 }
    for i = 1, 4 do
      p:setField('sizes', i - 1, tostring(k.size[i]))
      p:setField('times', i - 1, tostring(TIMES[i]))
      p:setField('colors', i - 1, string.format('%.3f %.3f %.3f %.3f', c[1], c[2], c[3], k.alpha[i]))
    end
    p:setField('lifetimeMS', 0, tostring(k.life))
    p:setField('lifetimeVarianceMS', 0, tostring(k.vary))
    p:setField('gravityCoefficient', 0, tostring(k.gravity))
    p:setField('dragCoefficient', 0, tostring(k.drag))
    p:setField('windCoefficient', 0, tostring(k.wind or 1))
    p:setField('spinRandomMin', 0, tostring(-(k.spin or 0)))
    p:setField('spinRandomMax', 0, tostring(k.spin or 0))
    p:setField('spinSpeed', 0, '1')
    p:setField('useInvAlpha', 0, '1')
    p:registerObject('bfish_' .. kind .. '_particle')
    local e = createObject('ParticleEmitterData')
    e:setField('particles', 0, 'bfish_' .. kind .. '_particle')
    e:setField('ejectionPeriodMS', 0, tostring(k.every))
    e:setField('periodVarianceMS', 0, tostring(math.floor(k.every * 0.5)))
    e:setField('ejectionVelocity', 0, tostring(k.speed))
    e:setField('velocityVariance', 0, tostring(k.dv or 0))
    e:setField('ejectionOffset', 0, tostring(k.offset or 0.02))
    e:setField('thetaMin', 0, '0')
    e:setField('thetaMax', 0, tostring(k.spread))
    e:setField('phiVariance', 0, '360')
    e:setField('blendStyle', 0, k.add and 'ADDITIVE' or 'NORMAL')
    e:setField('softParticles', 0, '1')
    e:setField('softnessDistance', 0, tostring(k.soft or 0.1))
    e:registerObject(name)
  end)
  if ok and scenetree.findObject(name) then made[kind] = name end
  return made[kind]
end

local function node(kind)
  local emitter = define(kind)
  if not emitter then return nil end
  local ok, id = pcall(function()
    local n = createObject('ParticleEmitterNode')
    n:setField('emitter', 0, emitter)
    n:setField('dataBlock', 0, NODE)
    n:setField('active', 0, '0')
    n.canSave = false
    n:registerObject('')
    if scenetree.MissionGroup then scenetree.MissionGroup:addObject(n) end
    return n:getId()
  end)
  return ok and id or nil
end

local function obj(id) return id and scenetree.findObjectById(id) end

-- An emitter throws along its own z.
local function aim(n, pos, way)
  local z = way and way:length() > 1e-3 and way:normalized() or vec3(0, 0, 1)
  local ref = math.abs(z.z) > 0.95 and vec3(0, 1, 0) or vec3(0, 0, 1)
  local x = ref:cross(z):normalized()
  local m = MatrixF(true)
  m:setColumn(0, x)
  m:setColumn(1, z:cross(x):normalized())
  m:setColumn(2, z)
  m:setPosition(pos)
  n:setTransform(m)
end

-- kind thrown for secs at pos (way: a vec3, nil: up).
function M.burst(kind, pos, secs, way)
  if not define(kind) then return end
  local slot
  for i = 1, M.POOL do
    local b = bursts[i]
    if not b or (b.left <= -1 and (not slot or b.kind == kind)) then slot = i if not b or b.kind == kind then break end end
  end
  if not slot then return end
  local b = bursts[slot]
  if not b or not obj(b.id) then b = { id = node(kind), kind = kind } bursts[slot] = b end
  local n = obj(b.id)
  if not n then bursts[slot] = nil return end
  if b.kind ~= kind then n:setField('emitter', 0, define(kind)) b.kind = kind end
  aim(n, pos, way)
  n:setField('active', 0, '1')
  b.left = secs
end

-- kind coming from pos as long as this is called every frame, under a key of its own.
function M.steady(key, kind, pos, way)
  if not define(kind) then return end
  local s = steadies[key]
  if s and (s.kind ~= kind or not obj(s.id)) then
    if obj(s.id) then obj(s.id):delete() end
    s = nil
  end
  if not s then
    s = { id = node(kind), kind = kind }
    steadies[key] = s
    if not s.id then return end
  end
  local n = obj(s.id)
  if not n then return end
  aim(n, pos, way)
  if not s.on then n:setField('active', 0, '1') s.on = true end
  s.wanted = true
end

-- Every frame, after everything has asked for what it wants (paused: nothing changes).
function M.update(dt)
  for i = 1, M.POOL do
    local b = bursts[i]
    if b and b.left > -1 then
      local before = b.left
      b.left = b.left - dt
      if before > 0 and b.left <= 0 then
        local n = obj(b.id)
        if n then n:setField('active', 0, '0') end
      end
    end
  end
  for key, s in pairs(steadies) do
    if s.wanted then s.wanted, s.idle = false, 0
    elseif s.on then
      s.on = false
      local n = obj(s.id)
      if n then n:setField('active', 0, '0') end
    else
      s.idle = (s.idle or 0) + dt
      if s.idle > 12 then                              -- (its last smoke gone)
        if obj(s.id) then obj(s.id):delete() end
        steadies[key] = nil
      end
    end
  end
end

-- A fish (a splash of size m across) breaking the surface at pos. False: it can't be drawn here.
function M.splash(pos, size)
  if not define('spray') then return false end
  local big = size > 0.65
  M.burst(big and 'sprayBig' or 'spray', pos, 0.06 + 0.09 * math.min(1.5, size))
  M.burst(big and 'crownBig' or 'crown', pos, 0.05 + 0.06 * math.min(1.5, size))
  return true
end

function M.clear()
  for _, t in pairs({ bursts, steadies }) do
    for _, b in pairs(t) do if obj(b.id) then obj(b.id):delete() end end
  end
  bursts, steadies = {}, {}
end
-- (the level went, its objects with it; the definitions may have too)
function M.forget() bursts, steadies, made = {}, {}, {} end

return M
