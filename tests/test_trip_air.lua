-- Air and holes (trip/air.lua, pure): what the pump, the valve, the sealant do, in words and as a list; and the hand's side (trip/tyres.lua) stroke by stroke, at five frame rates, with a stand-in car.
require('stubs')
local h = require('helpers')
local A = require('beamngFishing/trip/air')
local T = {}

function T.howFarItGoesByItself()
  h.eq(A.stopAt(0, 'in'), 1) h.eq(A.stopAt(0.9, 'in'), 1) h.eq(A.stopAt(1, 'in'), A.OVER, 'on over it only on another press') h.eq(A.stopAt(A.OVER, 'in'), nil)
  h.eq(A.stopAt(1.2, 'out'), 1) h.eq(A.stopAt(1, 'out'), A.LEAST) h.eq(A.stopAt(A.LEAST, 'out'), nil)
  h.eq(select(2, A.job(A.OVER, 'in')), 'Maximum pressure') h.eq(select(2, A.job(0.2, 'out')), 'Minimum pressure')
  h.eq(A.job(0.4, 'in').way, 'in') h.eq(A.job(1, 'out').to, A.LEAST)
  local k, n = 0, 0
  while A.stroke(k, 1) > 1e-6 do k, n = k + A.stroke(k, 1), n + 1 end
  h.near(k, 1, 1e-9) h.eq(n, 20) assert(n * A.STROKE_S < 15, 'a flat one is a quarter of a minute')
end

function T.holes()
  h.eq(A.left(0.7, nil, 1e6), 0.7, 'none: it stays in') h.near(A.left(1, 6, 360), A.SOFT, 1e-9, 'soft after its minutes') h.near(A.left(A.left(1, 6, 100), 6, 50), A.left(1, 6, 150), 1e-12)
  -- enough to get to the next stop, slower or faster by its hole
  assert(A.left(1, A.HOLE_MIN[1], 200) > A.SOFT and A.left(1, A.HOLE_MIN[2], 800) > A.SOFT) assert(A.left(1, A.GASH_MIN, 60) < A.SOFT, 'but not with a big one')
  h.eq(A.seal(0, 5), A.GIVES) h.eq(A.seal(0.9, 5), 0.9, 'takes nothing away') h.eq(A.seal(0, nil), A.GIVES) h.eq(select(2, A.seal(0.6, nil)), 'No puncture') h.eq(select(2, A.seal(1, nil)), 'No puncture')
  local none, small, big = 0, 0, 0
  for i = 0, 99 do local x = A.wreckHole(i / 100, 0.5) if not x then none = none + 1 elseif x == A.GASH_MIN then big = big + 1 else small = small + 1 end end
  h.eq(none, 50) h.eq(small, 35) h.eq(big, 15)
end

function T.inWords()
  h.eq(A.gauge(1, 206.8, 'bar'), '2.1 bar') h.eq(A.gauge(1, 206.8, 'psi'), '30 psi') h.eq(A.gauge(0.5, 206.8, 'kPa'), '103 kPa') h.eq(A.gauge(1, nil, 'feet'), '2.0 bar')
  h.eq(A.name('FL'), 'Front left') h.eq(A.name('RR2'), 'Rear right') h.eq(A.name('MR'), 'Middle right')
  h.eq(A.words(1), 'OK') h.eq(select(2, A.words(1)), nil) h.eq(A.words(0.02, 5), 'Flat') h.eq(select(3, A.words(0.02, 5)), 'Flat', 'an empty one tells nobody that it has a hole')
  h.eq(select(3, A.words(0.6, 6.2)), 'Puncture · soft in 6 min') assert(select(3, A.words(0.5, A.GASH_MIN)):find('Large')) h.eq(A.words(1.2), 'Too high') h.eq(select(2, A.words(0.6)), 'low')
  local r = A.rows({ levels = { RR = 1, FL = 0.5, FR = 1, RL = 0.1 }, holes = { FL = 6 }, right = { FL = 200, FR = 200, RL = 200, RR = 200 } }, { what = 'FL', way = 'in', from = 0.26 }, 'bar')
  h.eq(#r, 4) h.eq(r[1].id .. r[2].id .. r[3].id .. r[4].id, 'FLFRRLRR') h.eq(r[1].sel, true) h.eq(r[1].way, 'in') h.near(r[1].from, 0.2, 1e-9) h.near(r[1].mark, 1 / A.BAR, 1e-9) h.eq(r[1].detail, '1.0 bar') h.eq(r[2].sel, nil) h.eq(r[3].tone, 'bad') h.eq(r[4].say, nil)
end

-- The hand's side, with a car that does as it's told.
function T.strokeByStroke()
  local M, items, trunk = require('beamngFishing/trip/tyres'), require('beamngFishing/items'), require('beamngFishing/trunk')
  local heard, said, saved, ears, rec = {}, {}, 0, {}, { id = 'c1', vid = 7, name = 'Ibishu Covet', tyres = { FL = 0, FR = 1, RL = 1, RR = 1 }, holes = { FL = 6 } }
  local kind, looking, tools, looker, purse, pumps = 'tyrepump', nil, {}, nil, 5, {}
  local car = {}
  local at = { FL = { 0, 0, 0.3 } }
  local cx = { tell = function(_, s)
      heard[#heard + 1] = s
      local n, x = s:match('bfishTyre%.pump%("(%u+)",([%d%.]+)')
      if n then car[n] = car[n] + tonumber(x) M.says(7, { all = { FL = car.FL, FR = 1, RL = 1, RR = 1 } }) end      -- (it tells by itself how it stands: 25 December 2026 that stopped the pump at each stroke)
      n, x = s:match('bfishTyre%.let%("(%u+)",([%d%.]+)')
      if n then car[n] = A.let(car[n], tonumber(x)) end
      n, x = s:match('bfishTyre%.seal%("(%u+)",([%d%.]+)')
      if n then car[n] = tonumber(x) end
      if s:find('bfishTyre%.aim') then M.says(7, { all = { FL = car.FL, FR = 1, RL = 1, RR = 1 }, right = { FL = 200, FR = 200, RL = 200, RR = 200 }, holes = car.hole and { FL = car.hole } or {}, tyre = looking and { n = looking, p = car[looking], x = 0, y = 0, z = 0.3, r = 0.3 } or false }) end
    end, menuOpen = function() return false end, banner = function(w) said[#said + 1] = w end, send = function() end, save = function() saved = saved + 1 end, emit = function() end, P = function() return {} end, active = function() return true end,
    sfx = { play = function() end, loop = function() end }, visuals = { place = function() end }, on = function(e, f) ears[e] = f end,
    area = function() return { pumps = function() return pumps end, pay = function(n) if purse < n then return false end purse = purse - n return true end } end,
    hands = { register = function(t) tools[#tools + 1] = t end, looker = function(l) looker = l end, unregister = function() end, held = function(t) if kind and t == M then return 1 end end, looking = function() return cxLooks end } }
  local was = { items.get, items.setWork, items.remove, trunk.near }
  items.get = function(id) return id == 1 and kind and { kind = kind, data = {} } or nil end
  items.setWork = function() end
  items.remove = function() kind = nil end
  trunk.near = function() return { { id = 7 } } end
  be.getObjectByID = function() end
  local ok, err = pcall(function()
    M.setup(cx, function(id) return id == 7 and rec or nil end) M.on(true)
    local eyes, ahead = vec3(0, -1.2, 1.4), vec3(0, 0.8, -0.6)
    for _, fps in ipairs({ 20, 30, 60, 100, 240 }) do
      local function run(s) for _ = 1, math.floor(s * fps + 0.5) do for _, t in ipairs(tools) do t.update(1 / fps, eyes, ahead) end end end
      local function hud() local s = {} M.hud(s) return s end
      rec.tyres, rec.holes, kind, looking, said, heard = { FL = 0, FR = 1, RL = 1, RR = 1 }, nil, 'tyrepump', 'FL', {}, {}
      car.FL, car.FR, car.RL, car.RR, car.hole = 0, 1, 1, 1, nil
      M.went(7) run(0.4)
      local s = hud()
      h.eq(s.tool.flow.way, 'in') h.eq(s.tool.flow.name, 'Front left tire') h.eq(s.tool.can.words, '0.0 bar') h.eq(s.tool.can.name, 'Target 2.0 bar') h.eq(#s.panel.rows, 4) h.eq(s.panel.rows[1].sel, true)
      -- five seconds: a stroke at once, then one each 0.72 s
      M.press() run(5)
      s = hud() h.eq(s.tool.flow.busy, true) h.eq(s.panel.rows[1].from, 0)
      M.release() h.near(car.FL, 7 * A.STROKE, 1e-3, 'strokes at ' .. fps) h.near(rec.tyres.FL, car.FL, 1e-3, 'written down')
      -- held on: it stops at the right pressure by itself, and says so once
      M.press() run(20) h.near(car.FL, 1, 1e-3) h.eq(#said, 1) h.eq(said[1], 'Front left tire: 2.0 bar') M.release()
      M.press() run(20) M.release() h.near(car.FL, A.OVER, 1e-3, 'and on over it if one goes on, a little')
      said = {} M.press() h.eq(said[1], 'Maximum pressure') M.release()
      -- R: out of it, to the right pressure, then as low as by hand
      M.reload() h.eq(hud().tool.flow.way, 'out')
      M.press() run(9) M.release() h.near(car.FL, 1, 2e-3, 'let out at ' .. fps) M.press() run(12) M.release() h.near(car.FL, A.LEAST, 2e-3) M.press() h.eq(said[#said], 'Minimum pressure') M.release()
      -- out of the hands: it pumps again the next time
      kind = nil run(0.1) kind = 'tyrepump' run(0.4) h.eq(hud().tool.flow.way, 'in')
      -- with a hole: up it goes, and it's said that it won't stay
      car.hole = 6 run(0.4) M.press() run(12) M.release() assert(said[#said]:find('puncture'), said[#said]) assert(hud().panel.rows[1].say:find('Puncture'))
      -- the sealant closes it; it takes its time, and the can is gone
      kind, car.FL = 'sealant', 0.1 run(0.4) M.press() run(4) h.eq(kind, 'sealant') run(0.4) h.eq(kind, nil) h.eq(car.FL, A.GIVES) assert(said[#said]:find('sealed'), said[#said]) h.eq(rec.holes, nil)
    end
    -- a station's air: bare hands, a dollar a car, on by itself till it's right
    kind, looking, pumps, said, car.FL, car.hole = nil, 'FL', { vec3(4, 0, 0) }, {}, 0.3, nil
    local seen
    local function look() seen = looker.look(eyes, ahead, nil) cxLooks = seen end
    os.clockhp, clockWas = function() clockNow = (clockNow or 1000) + 0.3 return clockNow end, os.clockhp
    look() look()
    assert(seen, 'a soft tyre by a pump') h.eq(seen.keys[1].text, 'Hold: inflate · $1') seen.grab(true) h.eq(purse, 4)
    for _ = 1, 300 do look() for _, t in ipairs(tools) do t.update(1 / 60, eyes, ahead) end end
    h.near(car.FL, 1, 2e-3) h.eq(#said, 1) look() h.eq(seen, nil, 'nothing more to do there')
    pumps = {} car.FL = 0.3 look() look() h.eq(seen, nil, 'no pump, no air')
    os.clockhp = clockWas
    -- a wheel takes its air and its hole along
    M.says(7, { all = { FL = 0.4, FR = 1, RL = 1, RR = 1 }, holes = { FL = 9 } })
    local part = {} ears.unitOff(7, 'wheel_FL', part) h.near(part.air, 0.4, 1e-9) h.eq(part.hole, 9) h.eq(M.levels(7).FL, nil)
    ears.unitOn(7, 'wheel_RR', part) h.near(rec.tyres.RR, 0.4, 1e-9) h.eq(rec.holes.RR, 9) heard = {} M.slow(10) assert(heard[1]:find('%["RR"%]=0.400'), heard[1])
    ears.unitOn(7, 'wheel_FR', { how = 'flat' }) h.eq(rec.tyres.FR, 0, 'one from before that was so') ears.unitOn(7, 'engine', {})
    -- set back by the game (a tow, set on its wheels): the car has them new by that, they get back what they had
    M.slow(10) M.says(7, { all = { FL = 0.4, FR = 1, RL = 1, RR = 1 }, holes = { FL = 9 } }) M.says(7, { setBack = true }) M.says(7, { all = { FL = 1, FR = 1, RL = 1, RR = 1 }, holes = {} }) heard = {} M.slow(1)
    assert(heard[1]:find('%["FL"%]=0.400') and heard[1]:find('%["FL"%]=9'), heard[1])
    -- a wreck's flat ones: some with a hole, some without, always the same ones
    M.came(8, { seed = 5, dress = { flat = { 'FL', 'RR' } } }) h.eq(M.levels(8).FL, 0) local a = M.holes(8).FL M.came(8, { seed = 5, dress = { flat = { 'FL', 'RR' } } }) h.eq(M.holes(8).FL, a)
    M.on(false)
  end)
  items.get, items.setWork, items.remove, trunk.near = unpack(was, 1, 4)
  assert(ok, err)
end

return T
