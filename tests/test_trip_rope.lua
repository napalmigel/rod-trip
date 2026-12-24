-- The tow rope (trip/rope.lua): its pull, the brake of the one behind, a knot; and two stand-in cars on it.
require('stubs')
local h = require('helpers')
local R = require('beamngFishing/trip/rope')
local T = {}

function T.slackItPullsNothing()
  h.eq(R.tension(5.0, 5.5, 3, 1000, 1000), 0)
  h.eq(R.tension(5.5, 5.5, 3, 1000, 1000), 0)
  h.near(R.tension(5.6, 5.5, 0, 1000, 1000), 1100, 1, 'ten centimetres of give')
  h.eq(R.tension(5.52, 5.5, -9, 1000, 1000), 0, 'a rope never pushes')
end

-- Two cars on it, a frame's lag in the pull as in the game: one drives off, the other is dead weight.
local function pull(o)
  local mA, mB = o.kgA or 1000, o.kgB or 1200
  local xA, xB, vA, vB = o.gap or 4, 0, o.v or 0, 0
  local dt, late, was, apart = o.dt or 1 / 60, { 0, 0 }, nil, 0
  local most, closest, last = 0, 1e9, {}
  for i = 1, math.floor((o.s or 12) / dt) do
    local d = xA - xB
    if was then apart = apart + ((d - was) / dt - apart) * math.min(1, dt * 40) end
    was = d
    local n = R.tension(d, R.LONG, apart, mA, mB)
    table.insert(late, n)
    n = table.remove(late, 1)
    most, closest = math.max(most, n), math.min(closest, d)
    local go = vA < (o.top or 8) and (o.force or 3000) or 0
    local roll = 0.02 * mB * 9.81 + (o.grade or 0) * mB * 9.81
    local brake = R.brake(d, R.LONG, -apart) * 6 * mB
    vA = vA + (go - n) / mA * dt
    vB = vB + (n - (vB > 0 and roll + brake or math.min(n, roll))) / mB * dt
    if vB < 0 and not o.grade then vB = 0 end
    xA, xB = xA + vA * dt, xB + vB * dt
    if i * dt > (o.s or 12) - 2 then last[#last + 1] = n end
  end
  local lo, hi = 1e9, 0
  for _, n in ipairs(last) do lo, hi = math.min(lo, n), math.max(hi, n) end
  return { vA = vA, vB = vB, most = most, closest = closest, swing = hi - lo, d = xA - xB }
end

function T.oneCarPullsTheOther()
  for _, fps in ipairs({ 120, 60, 30, 20 }) do
    local r = pull({ dt = 1 / fps })
    assert(math.abs(r.vA - r.vB) < 0.6, fps .. ' fps: they go together: ' .. r.vA .. ' ' .. r.vB)
    assert(r.most < R.SNAP_N, fps .. ' fps: a gentle start holds: ' .. r.most)
    assert(r.closest > 2.5, fps .. ' fps: it does not run into you: ' .. r.closest)
  end
end

function T.aRunAtItSnapsIt()
  local r = pull({ v = 9, top = 9, gap = 2, s = 4 })
  assert(r.most > R.SNAP_N, 'at 30 km/h into a slack rope: ' .. r.most)
end

function T.aLightCarIsNotShaken()
  local r = pull({ kgA = 600, kgB = 450, dt = 1 / 25, force = 1500 })
  assert(r.most < R.SNAP_N and r.closest > 2, r.most .. ' ' .. r.closest)
end

function T.theOneBehindBrakesWhenItComesNearer()
  h.eq(R.brake(5.5, 5.5, 2), 0) h.eq(R.brake(3, 5.5, 0), 0, 'standing: no')
  assert(R.brake(3, 5.5, 2) > R.brake(4.8, 5.5, 2) and R.brake(1, 5.5, 9) <= 1)
  assert(R.brake(4.8, 5.5, 1) < 0.35, 'gently with room') assert(R.brake(3, 5.5, 6) > 0.9, 'hard without')
  h.near(R.brake(5.4, 5.5, 0, 7.5), 1, 1e-9, 'its brake lights are seen') h.eq(R.brake(5.6, 5.5, 0, 7.5), 0, 'taut: no')
end

function T.itHangs()
  h.eq(R.sag(5.5, 5.5), 0) assert(R.sag(3, 5.5) > R.sag(5, 5.5) and R.sag(5, 5.5) > 0.3)
end

function T.oneKnotAndNoMore()
  local rec = { kind = 'camp', id = 'towrope' }
  h.eq(R.longOf(rec), R.LONG) h.eq(R.torn(rec), true) h.eq(rec.torn, true)
  R.knot(rec)
  h.eq(rec.torn, nil) h.eq(R.longOf(rec), R.KNOTTED) h.eq(R.torn(rec), false, 'it snaps at the knot: gone')
end

------------------------------------------------------------------------------------------
-- the game's side

local items = require('beamngFishing/items')
local cmds, objs, inHands, state, banners, saved, known, active
local function world()
  cmds, state, banners, saved, active = {}, {}, {}, 0, true
  local function car(id, y)
    local o = { pos = vec3(0, y, 0) }
    o.getPosition = function() return o.pos end
    o.getNodePosition = function(_, n) return vec3(0, n == 1 and -2 or 2, 0.4) end      -- (its front is at -y)
    o.getVelocity = function() return o.v or vec3(0, 0, 0) end
    o.getDirectionVector = function() return vec3(0, -1, 0) end
    o.queueLuaCommand = function(_, s) cmds[#cmds + 1] = id .. ' ' .. s:gsub('^if not bfishTow.-then (bfishTow.*) end$', '%1') end
    return o
  end
  objs = { [7] = car(7, 0), [8] = car(8, 9) }          -- (8 stands behind 7: from 7's back to 8's front 5 m)
  be.getObjectByID = function(_, id) return objs[id] end
  be.getSurfaceHeightBelow = function() return 0 end
  known = { [7] = { cap = {} }, [8] = { cap = {} } }
  inHands = { id = 50, it = { kind = 'towrope', data = { kind = 'camp', id = 'towrope', key = 'r1' } } }
  items.carried = function() return inHands and inHands.id end
  items.get = function(id) return inHands and inHands.id == id and inHands.it or nil end
  items.remove = function() inHands = nil end
  items.frame = function() return { centre = vec3(0, 3, 1) } end
  package.loaded['beamngFishing/outing'] = { intoHands = function(e) inHands = { id = 51, it = { kind = 'towrope', data = e.rec } } return true end }
  debugDrawer = nil
  R.setup({ active = function() return active end, state = function() return state end, banner = function(s) banners[#banners + 1] = s end, send = function() end, emit = function() end,
    saveProfile = function() saved = saved + 1 end, sfx = { play = function() end }, cars = { of = function(id) return { id = 'c' .. id } end }, P = function() return {} end },
    function(id, s) objs[id]:queueLuaCommand(s) return true end, function(id) return id == 7 and 'Covet' or 'Miramar' end, { dev = { cars = function() return known end } })
  R.start()
  R.says(7, { front = 1, back = 2, kg = 900 }) R.says(8, { front = 1, back = 2, kg = 1100 })
end
local BACK7, FRONT8 = { vec3(0, 3, 1.4), vec3(0, -1, -1):normalized() }, { vec3(0, 6, 1.4), vec3(0, 1, -1):normalized() }

function T.hookedOnWithTwoPresses()
  world()
  local s = R.looker.look(BACK7[1], BACK7[2], 50)
  h.eq(s.detail, 'Covet, back') h.eq(s.keys[1].text, 'Hook it on here')
  s.use()
  h.eq(R.looker.look(BACK7[1], BACK7[2], 50).keys[1].text, 'Take the hook off again')
  s = R.looker.look(FRONT8[1], FRONT8[2], 50)
  h.eq(s.detail, 'Miramar, front') h.eq(s.keys[1].text, 'The other hook here')
  s.use()
  h.eq(inHands, nil, 'it hangs between the cars now') h.eq(state.rope.a[1], 'c7') h.eq(state.rope.b[2], 'front')
  local t = R.tied()
  h.eq(t.long, 5.5)
  -- (looked at with empty hands: off again)
  s = R.looker.look(BACK7[1], BACK7[2], nil)
  h.eq(s.keys[1].text, 'Take it off')
  s.use()
  h.eq(R.tied(), nil) h.eq(inHands.it.data.key, 'r1') h.eq(state.rope, nil)
end

function T.theOneYouDriveLeads()
  world()
  R.dev.tie(inHands.it.data, { car = 7, e = 'back' }, { car = 8, e = 'front' })
  local me = { walking = false, veh = { getId = function() return 7 end } }
  cmds = {}
  R.update(0.02, me)
  h.eq(#cmds, 0, 'slack: nothing')
  for i = 1, 12 do                                     -- (off it goes, till it is 0.1 m past its length)
    objs[7].pos = vec3(0, -0.05 * i, 0)
    R.update(0.05, me)
  end
  local all = table.concat(cmds, '\n')
  assert(all:find('7 bfishTow.pull%("back",0.0,%d'), 'the lead is held back: ' .. all)
  assert(all:find('8 bfishTow.pull%("front",%-?0.0,%-%d'), 'the other one drawn along: ' .. all)
  assert(all:find('8 bfishTow.follow%('), 'and it follows') assert(not all:find('7 bfishTow.follow'))
  h.eq(R.tied().behind, 8)
  -- (you get into the one behind: that one is yours, the other stands on its handbrake)
  cmds = {}
  R.update(0.02, { walking = false, veh = { getId = function() return 8 end } })
  all = table.concat(cmds, '\n')
  assert(all:find('7 bfishTow.let%(true%)') and all:find('8 bfishTow.let%(false%)'), all) h.eq(R.tied().lead, 8)
  R.update(0.02, me)
  -- (nobody drives: it stays where it is)
  cmds = {}
  objs[7].pos = vec3(0, 0, 0)
  R.update(0.02, { walking = true })
  h.eq(cmds[#cmds], '8 bfishTow.let(true)')
end

function T.aCarGoneLeavesTheRope()
  world()
  R.dev.tie(inHands.it.data, { car = 7, e = 'back' }, { car = 8, e = 'front' })
  inHands = nil
  local lay
  items.spawn = function(kind, rec) lay = kind .. ' ' .. rec.key return 60 end
  objs[8] = nil
  R.update(0.02, { walking = true })
  h.eq(R.tied(), nil) h.eq(lay, 'towrope r1')
end

function T.stillOnWhenYouComeBack()
  world()
  R.dev.tie(inHands.it.data, { car = 7, e = 'back' }, { car = 8, e = 'front' })
  local kept = state
  R.stop()
  h.eq(kept.rope.rec.key, 'r1')
  inHands = nil
  world()
  state = kept
  R.start()
  R.update(0.02, { walking = true })
  h.eq(R.tied().long, 5.5)
  R.stop()
end

return T
