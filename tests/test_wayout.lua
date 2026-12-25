-- The way out (trip/wayout.lua): where you were all right, what's seen to be wrong, what a blow is, and the proof that it was the world.
require('stubs')
local h = require('helpers')
local W = require('beamngFishing/trip/wayout')
local T = {}

function T.whereYouWereAllRight()
  local l = {}
  for i = 0, 60 do W.crumb(l, { x = i * 4, y = 0, z = 0 }) end
  h.eq(#l <= W.CRUMBS, true)
  for i = 2, #l do assert(l[i].x - l[i - 1].x >= W.CRUMB_M) end
  -- stuck at 240: the last one far enough back that has room
  local p, z = W.back(l, 240, 0, function() return 1 end, W.BACK_M)
  assert(240 - p.x >= W.BACK_M[1] and 240 - p.x < W.BACK_M[1] + W.CRUMB_M + 4, p.x) h.eq(z, 1)
  -- a wall stands on the last 50 m
  p = W.back(l, 240, 0, function(q) return q.x < 190 and 1 or nil end, W.BACK_M)
  assert(p.x < 190 and p.x > 170, p.x)
  h.eq(W.back(l, 240, 0, function() end, W.BACK_M), nil) h.eq(W.back(l, 9000, 0, function() return 1 end, W.BACK_M), nil, 'another country')
  for _ = 1, 100 do W.crumb(l, { x = 9000 + _ * 10, y = 0, z = 0 }) end
  h.eq(#l, W.CRUMBS)
end

function T.wheelsThatTurnForNothing()
  local s, t = {}, 0
  while not W.spinning(s, 0.5, 6, 0.1, 0) do t = t + 0.5 assert(t < 20) end
  h.near(t, W.SPIN_S - 0.5, 0.01)
  -- rocking free: no
  s = {}
  for i = 1, 60 do h.eq(W.spinning(s, 0.5, 6, i * 0.3, 0), false) end
  -- standing at a light, the engine running: no; backwards counts as well
  s = {} for _ = 1, 60 do h.eq(W.spinning(s, 0.5, 0, 0, 0), false) end
  s = {} local yes for _ = 1, 20 do yes = W.spinning(s, 0.5, -5, 0, 0) end h.eq(yes, true)
end

function T.whatIsWrong()
  h.eq(W.wrong({}), nil) h.eq(W.wrong({ foot = true, up = -1, lies = 99, spins = true }), nil, 'on foot it is the car\'s')
  h.eq(W.wrong({ foot = true, under = 3 }), 'under') h.eq(W.wrong({ under = 3, up = -1, lies = 9 }), 'under', 'the worst first')
  h.eq(W.wrong({ up = 0.1, lies = 1 }), nil, 'it may roll on') h.eq(W.wrong({ up = 0.1, lies = 5 }), 'roof')
  h.eq(select(2, W.wrong({ up = 0.1, lies = 5 })), 'On its side') h.eq(select(2, W.wrong({ up = -0.9, lies = 5 })), 'On its roof')
  h.eq(W.wrong({ inside = true, up = 1 }), 'inside') h.eq(W.wrong({ spins = true, up = 1 }), 'spins')
end

-- v(t) m/s along x, at so many frames a second: the blow it told, if any
local function drive(v, fps, secs)
  local hist, out, n = {}, nil, 0
  for i = 0, secs * fps do
    local t = i / fps
    local b = W.jolt(hist, t, v(t), 0, 0)
    if b then out, n = out or b, n + 1 end
  end
  return out, n
end

function T.aBlow()
  for _, fps in ipairs({ 20, 30, 60, 100, 240 }) do
    -- the hardest braking there is, a hard start, a bump: none
    h.eq(drive(function(t) return math.max(0, 30 - 12 * t) end, fps, 3), nil, 'brakes at ' .. fps)
    h.eq(drive(function(t) return 9 * t end, fps, 3), nil)
    -- 50 km/h against a wall in 60 ms: one, and once
    local b, n = drive(function(t) return t < 1 and 14 or math.max(0, 14 * (1 - (t - 1) / 0.06)) end, fps, 3)
    assert(b, 'a wall at ' .. fps) assert(b.from > 13.9 and b.lost >= W.BLOW_MS, b.lost) h.near(b.x, 1, 1e-9)
    assert(n <= 3, n)
  end
end

function T.theWorldDidThat()
  -- a road along x; a wall that stands at `wall` from `since` on
  local wall, since, now = 40, 5, 0
  local function cast(o, _, far) return now >= since and wall > o[1] and wall - o[1] < far and wall - o[1] or far end
  local seen = {}
  local function look(x) seen[#seen + 1] = { t = now, o = { x, 0, 0.5 }, d = { 1, 0, 0 }, far = 28, free = cast({ x, 0, 0.5 }, nil, 28) } end
  local function near(x) return math.abs(x - 40) < 3 end
  -- 14 m/s: at 5 s the wall comes, 6 m before the nose; hit at 5.4 s
  while now < 5.4 do look(-36 + now * 14) now = now + 0.12 end
  local p = W.changed(seen, now, cast, near)
  assert(p, 'free a moment ago') assert(p.age < 0.7, p.age) h.near(p.x, 40, 1e-6)
  -- it stood there all the time: your driving, however fast
  seen, now, since = {}, 0, -1
  while now < 5.4 do look(-36 + now * 14) now = now + 0.12 end
  h.eq(W.changed(seen, now, cast, near), nil)
  -- it came four seconds ago: you had time
  seen, now, since = {}, 0, 1.4
  while now < 5.4 do look(-36 + now * 14) now = now + 0.12 end
  h.eq(W.changed(seen, now, cast, near), nil)
  -- something new, but not where you hit
  seen, now, since = {}, 0, 5
  while now < 5.4 do look(-36 + now * 14) now = now + 0.12 end
  h.eq(W.changed(seen, now, cast, function() return false end), nil)
end

function T.theGroundIsNoWall()
  -- a ray half a metre up ends on a wall; one that comes down onto the road, laid 3 cm higher now, ends on the road
  h.eq(W.grazed(10.55, 10), false) h.eq(W.grazed(10.02, 10.03), true) h.eq(W.grazed(10.28, nil), false)
end

function T.inTheLog()
  local b = { from = 14.2, to = 0.4, secs = 0.08 }
  local s = W.words(b, { name = 'Bruckell Moonhawk', what = 'wall', off = 0.3, proof = { age = 0.6 }, made = 0.7, near = true, sunk = 0.28 })
  for _, w in ipairs({ 'Moonhawk', '14.2 to 0.4', 'something solid 0.3 m', 'the world put it there', '28 cm in the ground', '0.7 s before, there' }) do assert(s:find(w, 1, true), w .. ' in ' .. s) end
  s = W.words(b, { what = 'car' }) assert(s:find('another car', 1, true) and not s:find('Earth', 1, true))
end

-- The car's own side (bfishWay.lua): how deep it says a wheel is, two looks after another. at(x, y): the ground's height; wheels: { { x, y, z (its hub), lean (its axle's), flat } ... }, sent: what it told last
local function feet(at, ws, looks)
  local now = { ws = ws, at = at }
  local W0 = {}
  local function node(k) local n = math.ceil(k / 2) local w = now.ws[n] local s = (k % 2 == 0) and -0.1 or 0.1 local l = w.lean or 0 return { x = w.x, y = w.y + s * math.sqrt(1 - l * l), z = w.z + s * l } end
  for i in ipairs(ws) do W0[i] = { node1 = 2 * i - 1, node2 = 2 * i, radius = 0.33, hubRadius = 0.19, tireWidth = 0.2 } end
  local said
  local old = { obj = rawget(_G, 'obj'), wheels = rawget(_G, 'wheels'), vec3 = rawget(_G, 'vec3') }
  _G.vec3 = function(x, y, z) return { x = x, y = y, z = z } end
  _G.wheels = { wheels = W0 }
  _G.obj = { getPosition = function() return { x = 0, y = 0, z = 0 } end, getDirectionVector = function() return { x = 1, y = 0, z = 0 } end, getNodePosition = function(_, k) return node(k) end, getId = function() return 7 end,
    getSurfaceHeightBelow = function(_, p) return now.at(p.x, p.y) end, queueGameEngineLua = function(_, s) said = tonumber(s:match('sunk=([%d.]+)')) end }
  local M = dofile(ROOT .. '/mod/beamng_fishing/lua/vehicle/extensions/bfishWay.lua')
  for _ = 1, 20 do M.updateGFX(0.5) end                   -- (it stands: what's usual)
  looks(now, function(n) for _ = 1, n do M.updateGFX(0.5) end return said or 0 end)
  for k in pairs(old) do _G[k] = old[k] end
end

function T.aWheelInTheGround()
  local function flat() return 0 end
  local function car(z, lean) return { { x = 1.3, y = 0.7, z = z, lean = lean }, { x = -1.3, y = 0.7, z = z, lean = lean } } end
  -- caught, 28 cm deep: said after two looks; a tyre squeezed 13 cm for a moment, as after a jump: no word of it
  feet(flat, car(0.27), function(now, look)
    now.ws = car(0.14) look(1) now.ws = car(0.27) assert(look(1) < 0.03) assert(look(4) < 0.03)
    now.ws = car(0.05) look(1) h.near(look(1), 0.22, 0.03)
  end)
  -- on its side its wheels lie as flat as they are wide: that's no ground that caught them
  feet(flat, car(0.27), function(now, look) now.ws = car(0.1, 1) assert(look(4) < W.SUNK_M, look(0)) end)
  -- its nose over a thin garden wall 70 cm high: no. The pavement came up through it: yes
  feet(flat, car(0.27), function(now, look)
    now.at = function(x) return math.abs(x - 1.3) < 0.15 and 0.7 or 0 end assert(look(4) < W.SUNK_M, look(0))
    now.at = function(_, y) return y > 0.5 and 0.15 or 0 end assert(look(4) > W.SUNK_M, look(0))
  end)
end

return T
