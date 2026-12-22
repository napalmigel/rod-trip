-- bfishBoat.lua (the boat's vehicle-side physics) run on the boat's own nodes and weights (vehicles/bfish_boat) as one
-- stiff body: how deep and how level it floats, that it stays calm at any frame rate, how fast it goes and turns, that
-- the anchor holds, that it can be hauled at a walk and that a fish tows it. (Its beams, the shore and the engine's own
-- air are the game's: this can't show how it flexes, beaches or feels.)
require('stubs')
local h = require('helpers')
local T = {}

local root = package.path:match('([^;]-)/lua/ge/extensions/%?%.lua')
local function read(p) local f = assert(io.open(root .. p, 'rb')) local s = f:read('*a') f:close() return s end

local V = getmetatable(vec3())
V.squaredLength = V.squaredLength or function(a) return a:dot(a) end

-- the nodes: { name, pos (the model's: bow -Y, left +X), mass }, their middle (by mass) and what they weigh
local NODES, C, MASS = {}, vec3(), 0
for name, x, y, z, w in read('/vehicles/bfish_boat/bfish_boat.jbeam'):gmatch(
  '%[%s*"(%w+)",%s*(%-?[%d.]+),%s*(%-?[%d.]+),%s*(%-?[%d.]+),%s*{%s*"nodeWeight":%s*([%d.]+)') do
  NODES[#NODES + 1] = { name = name, pos = vec3(tonumber(x), tonumber(y), tonumber(z)), mass = tonumber(w) }
  C, MASS = C + NODES[#NODES].pos * tonumber(w), MASS + tonumber(w)
end
C = C * (1 / MASS)

local function newBoat(z0)
  local self = { pos = vec3(0, 0, z0 or 0), vel = vec3(), w = vec3(), t = 0, cues = 0,
    R = { vec3(1, 0, 0), vec3(0, 1, 0), vec3(0, 0, 1) } }   -- (R: the model's axes in the world)
  local I, ref = 0, nil                                -- (one number for its inertia: enough for this)
  for i, n in ipairs(NODES) do
    I = I + n.mass * (n.pos - C):squaredLength() * 0.6
    if n.name == 'c0' then ref = i end
  end
  local function world(r) return self.R[1] * r.x + self.R[2] * r.y + self.R[3] * r.z end
  local function rel(i) return world(NODES[i].pos - C) end
  local F, Q = vec3(), vec3()
  local o = {}
  function o:getNodeMass(i) return NODES[i].mass end
  function o:getPosition() return self.b.pos + rel(ref) end
  function o:getDirectionVector() return -self.b.R[2] end
  function o:getDirectionVectorUp() return vec3(self.b.R[3]) end
  function o:getNodePosition(i) return rel(i) - rel(ref) end
  function o:getNodeVelocityVector(i) return self.b.vel + self.b.w:cross(rel(i)) end
  function o:applyForceVectorTime(i, f) F = F + f Q = Q + rel(i):cross(f) end
  function o:queueGameEngineLua() self.b.cues = self.b.cues + 1 end
  function o:createSFXSource() return 1 end
  function o:playSFX() end
  function o:setVolumePitch() end
  o.b = self
  local data = {}
  for i, n in ipairs(NODES) do data[i] = { cid = i, name = n.name, pos = n.pos } end
  local ev = {}
  local env = setmetatable({ obj = o, v = { data = { nodes = data } }, electrics = { values = ev } }, { __index = _G })
  local chunk = assert(loadstring(read('/lua/vehicle/controller/bfishBoat.lua'), 'bfishBoat'))
  setfenv(chunk, env)
  self.c, self.ev = chunk(), ev
  self.c.init()
  -- s seconds at fps frames a second (each: called every frame)
  function self.run(s, fps, each)
    local dt = 1 / (fps or 60)
    for _ = 1, math.floor(s / dt + 0.5) do
      self.t = self.t + dt
      if each then each(self) end
      F, Q = vec3(0, 0, -9.81 * MASS), vec3()
      self.c.updateGFX(dt)
      self.vel = self.vel + F * (dt / MASS)
      self.w = self.w + Q * (dt / I)
      self.pos = self.pos + self.vel * dt
      for k = 1, 3 do self.R[k] = (self.R[k] + self.w:cross(self.R[k]) * dt):normalized() end
    end
  end
  function self.heading() local f = -self.R[2] return math.atan2(f.y, f.x) end
  function self.speed() return vec3(self.vel.x, self.vel.y, 0):length() end
  function self.pitch() return math.deg(math.asin(math.max(-1, math.min(1, -self.R[2].z)))) end
  function self.roll() return math.deg(math.asin(math.max(-1, math.min(1, self.R[1].z)))) end
  function self.draught() return -(self.pos.z - C.z + 0.02) end       -- (m of it under the water, its middle)
  return self
end

local function afloat(crew)
  local b = newBoat(0.4)
  b.c.water(0, 0, 0, 1, 0, 0, 0)
  if crew then b.c.crew(true) end
  b.run(6)
  return b
end

function T.floatsLevelWithADryDeck()
  local e, b = afloat(false), afloat(true)
  assert(e.draught() > 0.03 and e.draught() < 0.14, 'empty: ' .. e.draught())
  assert(b.draught() > e.draught() + 0.03 and b.draught() < 0.24, 'with you in it: ' .. b.draught())
  assert(math.abs(b.roll()) < 1 and math.abs(b.pitch()) < 5, 'level')
  assert(b.vel:length() < 0.1, 'at rest: ' .. b.vel:length())
  b.c.cargo(60)
  b.run(4)
  assert(b.draught() < 0.30, 'loaded it still floats: ' .. b.draught())
end

function T.calmAtAnyFrameRate()
  for _, fps in ipairs({ 20, 30, 60, 144 }) do
    local b = newBoat(0.8)                              -- (dropped in from most of a metre)
    b.c.water(0, 0, 0, 1, 0, 0, 12)                     -- (and a stiff wind)
    b.c.crew(true)
    b.run(4, fps)
    local top, lean = 0, 0
    b.run(6, fps, function()
      top = math.max(top, b.vel:length(), b.w:length())
      lean = math.max(lean, math.abs(b.roll()), math.abs(b.pitch()))
    end)
    assert(top < 0.6 and lean < 8, fps .. ' fps: moves ' .. top .. ', leans ' .. lean)
  end
end

function T.goesAndTurns()
  local b = afloat(true)
  b.ev.throttle_input = 1
  b.run(15)
  local v = b.speed()
  local bow = b.pitch()
  h.near(b.heading(), math.rad(-90), 0.05, 'straight ahead, its bow first')
  assert(b.vel.y < 0, 'bow first')
  b.ev.steering_input = 1
  local h0 = b.heading()
  b.run(2)
  local rate = math.deg((b.heading() - h0 + math.pi) % (2 * math.pi) - math.pi) / 2
  local roll = b.roll()
  assert(v > 4 and v < 7, 'flat out: ' .. v)
  assert(bow > -1 and bow < 12, 'the bow: ' .. bow)
  assert(rate < -8 and rate > -70, 'steering right turns it right (clockwise), not on the spot: ' .. rate)
  assert(math.abs(roll) < 12, 'no capsizing: ' .. roll)
  b.ev.steering_input, b.ev.throttle_input, b.ev.brake_input = 0, 0, 1
  b.run(12)
  local ahead = b.vel:dot(-b.R[2])
  assert(ahead < -0.8 and ahead > -4, 'the brake runs it astern: ' .. ahead)
end

function T.anchorHoldsInACurrent()
  local b = afloat(true)
  b.c.water(0, 0, 0, 1, 0.8, 0, 0)
  b.run(20)
  assert(b.pos.x > 5, 'let go it drifts: ' .. b.pos.x)
  b.ev.parkingbrake_input = 1
  local x = b.pos.x
  b.run(30)
  assert(b.pos.x - x < 6 and b.speed() < 0.15, 'anchored: ' .. (b.pos.x - x) .. ' m, ' .. b.speed())
  h.eq(b.ev.bfishAnchor, 1)
  local e = afloat(false)                               -- (left empty: where you left it)
  e.c.water(0, 0, 0, 1, 0.8, 0, 0)
  e.run(30)
  assert(math.abs(e.pos.x) < 6 and e.ev.bfishAnchor == 0, 'left empty it stays: ' .. e.pos.x)
end

function T.hauledAtAWalkAndTowedByAFish()
  local b = afloat(false)
  local p = b.pos + vec3(0, -1.9, 0.5)
  b.run(8, 60, function()
    p = p + vec3(0, -1.4 / 60, 0)
    b.c.drag(p.x, p.y, p.z)
  end)
  local behind = (p - b.pos):length()
  assert(behind < 4.0, 'keeps up: ' .. behind)
  assert(math.abs(b.roll()) < 15 and math.abs(b.pitch()) < 15, 'on its keel')
  -- (by boat.lua's own rule, on a line pulled half as hard as it can take: a 1 kg fish, a 5 kg one, a 50 kg wels)
  local rule, v = require('beamngFishing/boat').towForce, {}
  local t
  for i, kg in ipairs({ 1, 5, 50 }) do
    t = afloat(true)
    t.run(10, 60, function() t.c.pull(0, -rule(0.5, kg)) end)
    v[i] = t.speed()
    assert(t.vel.y < 0, 'towed its way')
  end
  assert(v[1] > 0.2 and v[1] < 0.9 and v[2] < 1.6 and v[3] > 1.8 and v[3] < 3.5,
    string.format('towed at %.1f, %.1f, %.1f m/s', v[1], v[2], v[3]))
  t.run(2)
  assert(t.speed() < v[3] * 0.8, 'let go, it slows')
end

return T
