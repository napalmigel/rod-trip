-- The inflatable boat, the game's side (vehicles/bfish_boat; lua/vehicle/controller/bfishBoat.lua is its physics). It
-- comes as a bag (camp.lua's 'boat'): carried to the water it is pumped up and floats there; you sit in it (F, as in any
-- vehicle) and drive it with the vehicle's own controls, the parking brake its anchor. Here: where the water under it is
-- (the drawn surface, smoothed over the seams between BeamNG.Earth's tiles), the way out of it (only where you can
-- stand), dragging it by hand, the things on its deck, the line towed behind it, and what its sounder shows.
-- The rules at the top are pure (tests/test_boat.lua); the rest is the game's (core.lua calls it, through hooks).
local M = {}

M.MODEL = 'bfish_boat'
M.SEAM_S = 0.5              -- s the water under it takes to follow a step in the surface (a tile's edge)
M.UNDER_M = 0.6             -- m the water it rides may lag under the drawn surface, at a step up
M.JUMP_M = 3                -- m: a bigger step than that is another place (a teleport): followed at once
M.PLANE_M = 1.2             -- m between the points the surface's slope is read at
M.WADE_M = 0.6              -- m of water you can still step out into
M.STEP_OUT_M = 4.0          -- m: the farthest from the middle of the boat you step out
M.LAUNCH_M = 7.0            -- m: water this close to you is near enough to put the boat in
M.LAUNCH_DEPTH = 0.4        -- m of water it needs to be put in
M.PUMP_S = 4.0              -- s of pumping it up
M.PACK_S = 3.0              -- s of letting it down again
M.TROLL_MAX = 3.0           -- m/s: faster than this with the line out, it comes in
M.TROLL_MIN = 0.4           -- m/s: slower, a lure towed behind isn't working
M.REACH = 3.0               -- m: how far away it can be looked at, to pack it or take hold of it
M.DRAG_M = 4.0              -- m: walk farther than this from the tube you hold and it slips out of your hands
M.TOW_N = { 12, 14 }        -- N a fish pulls the boat with at full tension: so much, and so much more a kg^0.7 (1 kg:
                            -- a drift; 5 kg: a slow walk; a 50 kg wels: a sleigh ride)
M.TOW_MAX = 240             -- N at most
M.TELL_S = 2.0              -- s between tellings of who and what is in it
M.SOUND_EVERY_S = 1.0       -- s between looks at the bottom (the sounder)
-- the deck (from the boat's middle, on the deck: x to its right, y forward): what's set down in it goes here
M.DECK = { x = 0.30, y0 = -0.05, y1 = 1.05 }
M.TUBES_M = 0.46            -- m from the middle to where the tubes begin
M.DECK_IN = { x = 1.10, y0 = -1.45, y1 = 1.95, z0 = -0.35, z1 = 1.6 }   -- ... let go of anywhere in here (thrown: over)

------------------------------------------------------------------------------------------
-- the rules (pure)

-- The surface through three heights: z at the middle, zx and zy d metres along x and y: its up (nx, ny, nz).
function M.plane(z, zx, zy, d)
  local nx, ny = -(zx - z) / d, -(zy - z) / d
  local l = math.sqrt(nx * nx + ny * ny + 1)
  return nx / l, ny / l, 1 / l
end

-- The surface s = { z, nx, ny } following a new reading over dt seconds: smooth over a seam, at once when it's new or
-- far off.
function M.follow(s, z, nx, ny, dt)
  if not s.z or math.abs(z - s.z) > M.JUMP_M then
    s.z, s.nx, s.ny = z, nx, ny
    return s
  end
  local k = 1 - math.exp(-math.max(0, dt) / M.SEAM_S)
  s.z, s.nx, s.ny = s.z + (z - s.z) * k, s.nx + (nx - s.nx) * k, s.ny + (ny - s.ny) * k
  s.z = math.max(s.z, z - M.UNDER_M)                   -- (a step up: not with your head under water)
  return s
end

-- The points round (x, y) from near to far, those toward (fx, fy) first: fn(px, py, r) until it returns something.
local function search(x, y, fx, fy, r0, r1, step, fn)
  local a0 = math.atan2(fy, fx)
  local r = r0
  while r <= r1 + 1e-6 do
    for k = 0, 12 do
      for s = 1, -1, -2 do
        if not (k == 0 and s < 0) and not (k == 12 and s < 0) then
          local a = a0 + s * k * math.pi / 12
          local px, py = x + math.cos(a) * r, y + math.sin(a) * r
          local hit = fn(px, py, r)
          if hit then return hit end
        end
      end
    end
    r = r + step
  end
end

-- Where to step out of the boat at (x, y), looking (fx, fy): the nearest ground, or water shallow enough to stand in.
-- depthAt(x, y): m of water there (0: land). { x, y }, or nil: too deep all round.
function M.wayOut(x, y, fx, fy, depthAt)
  return search(x, y, fx, fy, 1.3, M.STEP_OUT_M, 0.45, function(px, py)
    if (depthAt(px, py) or 0) <= M.WADE_M then return { x = px, y = py } end
  end)
end

-- Where to put it in from (x, y), looking (fx, fy): the nearest water deep enough, half a boat's length out so its stern
-- is in too. { x, y, fx, fy (its bow: out from you) }, or nil: no water near enough.
function M.launchAt(x, y, fx, fy, depthAt)
  return search(x, y, fx, fy, 1.6, M.LAUNCH_M, 0.6, function(px, py, r)
    if (depthAt(px, py) or 0) < M.LAUNCH_DEPTH then return nil end
    local dx, dy = (px - x) / r, (py - y) / r
    if (depthAt(px + dx, py + dy) or 0) < M.LAUNCH_DEPTH then return nil end
    return { x = px + dx * 0.5, y = py + dy * 0.5, fx = dx, fy = dy }
  end)
end

-- The end of a line len m long at (sx, sy), held at (px, py): where it is dragged to when the line comes taut, and how
-- far it moved (0: slack).
function M.troll(sx, sy, px, py, len)
  local dx, dy = sx - px, sy - py
  local d = math.sqrt(dx * dx + dy * dy)
  if d <= len or d < 1e-6 then return sx, sy, 0 end
  local x, y = px + dx / d * len, py + dy / d * len
  return x, y, d - len
end

-- The pull of a hooked fish on the boat (N): by the line's tension (1: about to break) and the fish's weight.
function M.towForce(tension, kg)
  local f = (M.TOW_N[1] + M.TOW_N[2] * math.max(0, tonumber(kg) or 0) ^ 0.7) * math.max(0, math.min(1.2, tension or 0))
  return math.min(M.TOW_MAX, f)
end

-- Is a point of the boat's frame (x right, y forward, z up, from the deck's middle) in it?
function M.inside(x, y, z)
  local d = M.DECK_IN
  return math.abs(x) <= d.x and y >= d.y0 and y <= d.y1 and z >= d.z0 and z <= d.z1
end

-- Where on the deck a thing goes, let go of at (x, y), r its radius on it: the nearest place clear of what's there
-- already (taken: { { x, y, r } ... }), or the nearest at all when it's full. across: half its width across the boat, when
-- that's not r (a box squared up with it).
function M.deckPlace(x, y, r, taken, across)
  local d, side = M.DECK, math.max(0, M.TUBES_M - (across or r))
  local function clampTo(v, a, b) return math.max(a, math.min(b, v)) end
  local bx, by, best
  for i = 0, 6 do
    for j = 0, 12 do
      local px, py = -d.x + 2 * d.x * i / 6, d.y0 + (d.y1 - d.y0) * j / 12
      px = clampTo(px, -side, side)                    -- (not in the tubes)
      local free = true
      for _, t in ipairs(taken or {}) do
        if (px - t.x) ^ 2 + (py - t.y) ^ 2 < ((r + t.r) * 0.85) ^ 2 then free = false break end
      end
      local s = (px - x) ^ 2 + (py - y) ^ 2 + (free and 0 or 100)
      if not best or s < best - 1e-9 then best, bx, by = s, px, py end
    end
  end
  return bx, by, best < 100
end

------------------------------------------------------------------------------------------
-- the game

local hooks = {}            -- core.lua's: { water (the module), probe(x, y), quality(x, y), wind() }
local b = nil               -- the boat out in the world: { id, rec (its dropped record), surf, crewed, ... }
local work = nil            -- pumping it up or letting it down: { kind, t, of, done }

function M.setHooks(h) hooks = h end

local function obj() return b and be:getObjectByID(b.id) or nil end

local function cmd(s)
  local o = obj()
  if o then o:queueLuaCommand("local c = controller.getControllerSafe('bfishBoat') if c then " .. s .. ' end') end
end

-- The boat's vehicle and what it is (nil: not in the world).
function M.out() return obj() end
function M.id() return obj() and b.id or nil end
function M.record() return obj() and b.rec or nil end
function M.isBoat(veh) return veh ~= nil and veh:getJBeamFilename() == M.MODEL end

-- Its frame: the middle of its deck, its right, forward and up.
function M.frame(o)
  o = o or obj()
  if not o then return nil end
  local f, u = vec3(o:getDirectionVector()):normalized(), vec3(o:getDirectionVectorUp()):normalized()
  return vec3(o:getPosition()), f:cross(u), f, u
end

local function toLocal(p, pos, r, f, u)
  local d = p - pos
  return d:dot(r), d:dot(f), d:dot(u)
end

-- Where the eyes are, seated (world).
M.EYE = { -0.42, 1.0 }      -- m forward of the deck's middle, and up from it
function M.eye(o)
  local pos, _, f, u = M.frame(o)
  return pos and pos + f * M.EYE[1] + u * M.EYE[2] or nil
end

-- m of water at x, y (0: land), from core.lua's probe.
local function depthAt(x, y)
  local s, why = hooks.probe(x, y)
  if s then return s.depth end
  return why == 'shallow' and 0.2 or 0
end
M.depthAt = depthAt

-- Is there water to put it in, from p looking along fwd? launchAt's.
function M.canLaunch(p, fwd) return M.launchAt(p.x, p.y, fwd.x, fwd.y, depthAt) end

-- Put it in the water at `at` (launchAt's): its vehicle's id, or nil. rec: its dropped record.
function M.launch(rec, at)
  local s = hooks.water.surfaceAt({ x = at.x, y = at.y })
  if not s or not (rawget(_G, 'core_vehicles') and core_vehicles.spawnNewVehicle) then return nil end
  local player = getPlayerVehicle(0)
  -- (its bow out from you: the spawner turns the model's -Y front to this itself)
  local ok, v = pcall(core_vehicles.spawnNewVehicle, M.MODEL, { pos = vec3(at.x, at.y, s.z + 0.05),
    rot = quatFromDir(vec3(at.fx, at.fy, 0), vec3(0, 0, 1)), autoEnterVehicle = false, cling = false, safeSpawn = false })
  if not ok or not v then
    if log then log('W', 'beamngFishing', 'could not spawn the boat: ' .. tostring(v)) end
    return nil
  end
  if player and getPlayerVehicle(0) ~= player then be:enterVehicle(0, player) end   -- (stay on foot)
  b = { id = v:getId(), rec = rec, surf = {}, soundAt = 0 }
  return b.id
end

-- A boat already in the world taken for ours (left by a Lua reload, or the level started with you in it).
function M.adopt(id, rec) b = { id = id, rec = rec, surf = {}, soundAt = 0 } end

-- Out of the world (let down into its bag, or fetched): its record.
function M.remove()
  local o, rec = obj(), b and b.rec
  b, work = nil, nil
  if o then o:delete() end
  return rec
end

function M.forget() b, work = nil, nil end

-- Any boat in the world that isn't ours now: its id, or nil.
function M.stray()
  if not (be and be.getObjectCount) then return nil end
  for i = 0, be:getObjectCount() - 1 do
    local o = be:getObject(i)
    if o and o.getJBeamFilename and o:getJBeamFilename() == M.MODEL and not (b and b.id == o:getId()) then
      return o:getId()
    end
  end
end

-- Pumping and letting down: started, then stepped each frame until `done` (from the start's caller) is called.
function M.start(kind, at, done) work = { kind = kind, t = 0, of = kind == 'pump' and M.PUMP_S or M.PACK_S, at = at, done = done } end
function M.working() return work end
function M.stop() work = nil end

-- dt s of it, the player at pos: 'stroke' when the pump goes again, 'moved' when they walked off (called off).
function M.stepWork(dt, pos)
  if not work then return nil end
  if (pos - work.at):length() > 2.0 then work = nil return 'moved' end
  local was = math.floor(work.t / 0.8)
  work.t = work.t + dt
  if work.t >= work.of then
    local done = work.done
    work = nil
    done()
    return 'done'
  end
  if math.floor(work.t / 0.8) ~= was then return 'stroke' end
end

-- The boat looked at from camPos along camFwd (on foot): true within REACH of its side.
function M.lookAt(camPos, camFwd)
  local pos, r, f, u = M.frame()
  if not pos then return false end
  -- the view's ray against its box (the tubes, a hand over them)
  local o = camPos - pos
  local t0, t1 = 0, M.REACH
  for _, a in ipairs({ { r, -0.85, 0.85 }, { f, -1.75, 1.95 }, { u, -0.25, 0.55 } }) do
    local s, d = o:dot(a[1]), camFwd:dot(a[1])
    if math.abs(d) < 1e-6 then
      if s < a[2] or s > a[3] then return false end
    else
      local e0, e1 = (a[2] - s) / d, (a[3] - s) / d
      if e0 > e1 then e0, e1 = e1, e0 end
      t0, t1 = math.max(t0, e0), math.min(t1, e1)
      if t0 > t1 then return false end
    end
  end
  return true, t0
end

-- By hand: the tube nearest the hands (a point, world) pulled after them; nil: let go.
function M.drag(p)
  if p then
    cmd(string.format('c.drag(%.3f,%.3f,%.3f)', p.x, p.y, p.z))
    b.dragged = true
  elseif b and b.dragged then
    cmd('c.drag()')
    b.dragged = nil
  end
end

-- A fish on the line tows it: toward (dx, dy) (unit) with f newtons.
function M.pull(dx, dy, f) cmd(string.format('c.pull(%.2f,%.2f)', dx * f, dy * f)) end

-- Both hands on the rod: the motor idles.
function M.hold(on)
  if not b or b.held == on then return end
  b.held = on
  cmd('c.hold(' .. tostring(on == true) .. ')')
end

-- Where to step out, looking along fwd: a point on the ground (or in the shallows), or nil.
function M.exitPoint(fwd)
  local pos = M.frame()
  if not pos then return nil end
  local at = M.wayOut(pos.x, pos.y, fwd.x, fwd.y, depthAt)
  if not at then return nil end
  local g = be:getSurfaceHeightBelow(vec3(at.x, at.y, pos.z + 6))
  return vec3(at.x, at.y, (g and g > -1e5) and g + 0.05 or pos.z)
end

-- The place on its deck of a thing let go of at world point p (its size r on the deck, h half its height; taken:
-- and across: deckPlace's): { at (from the deck's middle: x right, y forward, z up) }, or nil when p isn't in it.
function M.deckAt(p, r, h, taken, across)
  local pos, rt, f, u = M.frame()
  if not pos then return nil end
  local x, y, z = toLocal(p, pos, rt, f, u)
  if not M.inside(x, y, z) then return nil end
  local px, py = M.deckPlace(x, y, r, taken, across)
  return vec3(px, py, h + 0.01)
end

-- Is a world point over (or in) the boat?
function M.nearDeck(p)
  local pos, rt, f, u = M.frame()
  if not pos then return false end
  return M.inside(toLocal(p, pos, rt, f, u))
end

-- Every frame of play: the water under it told to its controller, and who and what is in it. seated: the player is;
-- cargo: kg on its deck. True when it is there.
function M.update(dt, seated, cargo)
  local o = obj()
  if not o then b = nil return false end
  local p = vec3(o:getPosition())
  local w = hooks.water.surfaceAt({ x = p.x, y = p.y })
  if w then
    local d = M.PLANE_M
    local wx = hooks.water.surfaceAt({ x = p.x + d, y = p.y })
    local wy = hooks.water.surfaceAt({ x = p.x, y = p.y + d })
    local zx, zy = wx and wx.z or w.z, wy and wy.z or w.z
    if math.abs(zx - w.z) > 0.3 then zx = w.z end      -- (over a seam: no slope of it)
    if math.abs(zy - w.z) > 0.3 then zy = w.z end
    local nx, ny = M.plane(w.z, zx, zy, d)
    local s = M.follow(b.surf, w.z, nx, ny, dt)
    local flow = w.kind == 'river' and hooks.water.flowAt(p, w.name) or nil
    local fx, fy = 0, 0
    if flow then fx, fy = flow.x * flow.speed, flow.y * flow.speed end
    cmd(string.format('c.water(%.3f,%.4f,%.4f,%.4f,%.2f,%.2f,%.1f)', s.z, s.nx, s.ny,
      math.sqrt(math.max(0.01, 1 - s.nx * s.nx - s.ny * s.ny)), fx, fy, hooks.wind and hooks.wind() or 0))
  else
    b.surf = {}
    cmd('c.water()')
  end
  -- (told again every so often: the game's own vehicle reset, Ctrl+R, starts its controller over)
  b.tellIn = (b.tellIn or 0) - dt
  if b.tellIn <= 0 then b.tellIn, b.crewed, b.cargo, b.held = M.TELL_S, nil, nil, nil end
  if seated ~= b.crewed then
    b.crewed = seated
    cmd('c.crew(' .. tostring(seated == true) .. ')')
  end
  cargo = math.floor((cargo or 0) * 2 + 0.5) / 2
  if cargo ~= b.cargo then
    b.cargo = cargo
    cmd(string.format('c.cargo(%.1f)', cargo))
  end
  -- the sounder: the depth under it and how good the water is (scout.lua's reading)
  b.soundAt = b.soundAt - dt
  if seated and b.soundAt <= 0 then
    b.soundAt = M.SOUND_EVERY_S
    local q, at = hooks.quality(p.x, p.y)
    b.depth, b.fish = at and at.depth or nil, q
  end
  return true
end

-- What its sounder and its dials show: { depth (m, nil: aground), fish (0..1), speed (m/s), anchor }.
function M.dials()
  local o = obj()
  if not o then return nil end
  return { depth = b.depth and math.floor(b.depth * 10 + 0.5) / 10 or nil,
    fish = b.fish and math.floor(b.fish * 20 + 0.5) / 20 or nil,
    speed = math.floor(o:getVelocity():length() * 10 + 0.5) / 10, anchor = b.anchor == true }
end

-- (its controller says when the anchor goes down or comes up)
function M.onAnchor(on) if b then b.anchor = on == true end end

return M
