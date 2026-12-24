-- The debender: what it drinks and smokes (bodywork.lua's rules), and its work on a car (bfishDebend.lua, against a
-- stand-in car of a few beams): bent metal comes back but keeps a crease, what carries the car comes back whole, broken
-- beams, tyres and hydraulics are left alone.
require('stubs')
local h = require('helpers')
local bodywork = require('beamngFishing/bodywork')
local T = {}

function T.aNewOneIsFull()
  local d = bodywork.tank({})
  h.eq(d.beer, bodywork.BEER_S) h.eq(d.cigar, bodywork.CIGAR_S)
  d = bodywork.tank({ debender = { beer = 'x', cigar = 1e9 } })
  h.eq(d.beer, 0, 'rubbish in a save') h.eq(d.cigar, bodywork.CIGAR_S)
end

function T.aBottleLastsItsTime()
  local p, s, power, out = { debender = { beer = bodywork.BEER_S, cigar = 0 } }, 0, nil, nil
  repeat power, out = bodywork.burn(p, 0.02) s = s + 0.02 until out or s > 1000
  h.eq(out, 'beer') h.near(s, bodywork.BEER_S, 0.03)
  h.near(power, bodywork.POWER, 1e-9)
  h.eq(bodywork.burn(p, 0.02), 0, 'dry')
end

function T.aCigarHitsHarderAndGoesOut()
  local p = { debender = { beer = bodywork.BEER_S, cigar = 0.05 } }
  local power, out = bodywork.burn(p, 0.02)
  h.near(power, bodywork.POWER * bodywork.CIGAR_X, 1e-9) h.eq(out, nil)
  bodywork.burn(p, 0.02)
  power, out = bodywork.burn(p, 0.02)
  h.eq(out, 'cigar')
  h.near(bodywork.burn(p, 0.02), bodywork.POWER, 1e-9)
end

function T.aBiggerBallPullsLess()
  local last
  for i, r in ipairs(bodywork.SIZES) do
    local p = { debender = { beer = 10, cigar = 0, size = i } }
    h.eq((bodywork.ball(p)), r)
    local power = bodywork.burn(p, 0.02)
    assert(power <= bodywork.POWER_MAX and (not last or power < last), 'weaker the bigger: ' .. power)
    -- (a car is sheets: the metal in the ball grows with its square, or a little faster. All of it together never gets
    -- more out of a bottle in a bigger ball than in the one before)
    if last then assert(power * r ^ 2 <= last * bodywork.SIZES[i - 1] ^ 2 * 1.0001, 'no more work for the beer') end
    last = power
  end
  h.eq(bodywork.tank({ debender = { beer = 1, cigar = 1, size = 99 } }).size, #bodywork.SIZES)
end

function T.heatsAndCools()
  local h1, s = 0, 0
  while h1 < bodywork.DANGER do h1 = bodywork.warm(h1, 0.02, true, false) s = s + 0.02 end
  assert(s > 12, 'a good while before there is any danger: ' .. s)
  h.eq(bodywork.risk(bodywork.DANGER), 0) h.eq(bodywork.risk(0.3), 0)
  assert(bodywork.risk(0.85) < bodywork.risk(1) and bodywork.risk(1) <= 0.05, 'a small chance')
  h.eq(bodywork.glowStep(0.1), 0) h.eq(bodywork.glowStep(0.5), 1) h.eq(bodywork.glowStep(1), 4)
  assert(bodywork.GLOW[3] <= bodywork.DANGER, 'you see it before it can happen')
  s = 0
  while h1 > bodywork.GLOW[1] do h1 = bodywork.warm(h1, 0.02, false) s = s + 0.02 end
  assert(s < 6, 'cool again soon: ' .. s)
  h.eq(bodywork.partName('covet_fender_L'), 'a wing') h.eq(bodywork.partName('etk800_hood'), 'the bonnet') h.eq(bodywork.partName('x'), 'a part')
end

function T.tellsWhatItBlewOff()
  local p, st, said = { debender = { beer = 10, cigar = 50 } }, {}, 0
  bodywork.setup({ P = function() return p end, save = function() end, st = function() return st end, send = function() said = said + 1 end,
    menuOpen = function() return false end })
  bodywork.blew(7, 'covet_hood')
  h.eq(st.banner, 'Too hot: it blew the bonnet off') h.eq(said, 1) h.eq(p.debender.cigar, 0, 'the cigar went out')
  bodywork.blew(7, '')
  h.eq(st.banner, 'Too hot: it backfired')
end

function T.whatItWantsNext()
  local function w(beer, cigar, have) return bodywork.wants({ debender = { beer = beer, cigar = cigar } }, have) end
  local B, C = bodywork.BEER_S, bodywork.CIGAR_S
  h.eq(w(0, 0, { beer = 1, cigar = 1 }), 'beer', 'dry: beer first')
  h.eq(w(B, 0, { beer = 1, cigar = 1 }), 'cigar')
  h.eq(w(B * 0.5, C, { beer = 1 }), 'beer', 'topped up')
  local what, why = w(B, C, { beer = 3, cigar = 3 })
  h.eq(what, nil) h.eq(why, 'It has had enough')
  what, why = w(0, C, { cigar = 2 })
  h.eq(what, nil) assert(why:find('Out of beer'), why)
end

function T.saysHowBent()
  assert(bodywork.words(4.8, 20):find('^Badly bent · 4%.8 cm'), bodywork.words(4.8, 20))
  h.eq(bodywork.words(0.05, 0), 'As straight as it gets')
  assert(bodywork.words(0.05, 3):find('needs a new part'))
end

-- a car of beams: { rest (now, m), made (m), and more of the beam's }
local function car(list, tris, wheels)
  local rest, broken = {}, {}
  local nodes, beams = {}, {}
  for i, b in ipairs(list) do
    local a, c = 2 * i - 2, 2 * i - 1
    nodes[a], nodes[c] = { cid = a }, { cid = c }
    beams[i - 1] = { cid = i - 1, id1 = a, id2 = c, beamSpring = 1e6, wheelID = b.wheelID, beamType = b.beamType }
    rest[i - 1], broken[i - 1] = b[1], b.broken
  end
  _G.v = { data = { nodes = nodes, beams = beams, triangles = tris or {}, wheels = wheels, hydros = { { beamCID = list.hydro } } } }
  local sent
  _G.obj = {
    getNodePosition = function(_, c) return vec3(c % 2 == 0 and -0.1 or 0.1, 0, 0) end,
    getPosition = function() return vec3(0, 0, 0) end, getId = function() return 7 end,
    getBeamRestLength = function(_, c) return rest[c] end, getBeamRefLength = function(_, c) return list[c + 1][2] end,
    beamIsBroken = function(_, c) return broken[c] == true end,
    setBeamLength = function(_, c, l) assert(not broken[c], 'a broken beam let be') rest[c] = l end,
    queueGameEngineLua = function(_, s) sent = s end,
    getDirectionVector = function() return vec3(0, 1, 0) end, getDirectionVectorUp = function() return vec3(0, 0, 1) end,
    getOriginalNodePositionRelative = function(_, c) return vec3((list.away or {})[c] or 0, 0, 0) end,
    getNodePositionRelative = function() return vec3(0, 0, 0) end,
    applyForceVectorTime = function(_, c, f) list.force = list.force or {} list.force[c] = f end,
  }
  _G.intersectsRay_Triangle = _G.intersectsRay_Triangle or function() return math.huge end
  local M = dofile(ROOT .. '/mod/beamng_fishing/lua/vehicle/extensions/bfishDebend.lua')
  return M, rest, function() return sent end
end

local function work(M, times)
  M.aim(0, -1, 0, 0, 1, 0, 3)
  for _ = 1, times do
    M.pull(bodywork.POWER)
    for _ = 1, 6 do M.updateGFX(0.02) end
  end
end

function T.bentMetalComesBackAFrameWhole()
  local M, rest = car({ { 0.45, 0.50 }, { 0.56, 0.50 } })     -- (no panels: a frame)
  work(M, 200)
  h.near(rest[0], 0.50, 0.001) h.near(rest[1], 0.50, 0.001)
end

function T.aPanelKeepsACrease()
  local M, rest = car({ { 0.46, 0.50 }, { 0.50, 0.50 } }, { { id1 = 0, id2 = 1, id3 = 2 } })
  work(M, 200)
  local left = 0.50 - rest[0]
  assert(left > 0.004 and left < 0.04 * 0.85, 'a crease, not the bend: ' .. left)
  local after = rest[0]
  work(M, 50)
  h.near(rest[0], after, 1e-4, 'and it stays that')
  h.eq(rest[1], 0.50, 'straight stays straight')
end

function T.whatCarriesAWheelComesBackWhole()
  -- (the same panel's beam, but on a wheel's axle)
  local M, rest = car({ { 0.46, 0.50 }, { 0.50, 0.50 } }, { { id1 = 0, id2 = 1, id3 = 2 } }, { { node1 = 0, node2 = 1 } })
  work(M, 100)
  h.near(rest[0], 0.50, 0.001)
end

function T.aPoppedArmIsPushedHome()
  -- (its two ends 4 cm apart from where they'd be to each other, its beam as long as ever)
  local list = { away = { [0] = 0.04, [1] = 0 }, { 0.50, 0.50 } }
  local M = car(list, nil, { { node1 = 0, node2 = 1 } })
  work(M, 1)
  local a, b = list.force[0], list.force[1]
  assert(a and b and math.abs(a.x) > 100, 'pushed')
  h.near(a.x + b.x, 0, 1e-6, 'the pushes cancel out: the car stays')
  assert(math.abs(a.x) <= M.PUSH_N + 1e-6, 'gently')
  assert(a.x < 0, 'to its left (+x of the model) is -x of the world, facing +y')
  list = { away = { [0] = 0.01, [1] = 0 }, { 0.50, 0.50 } }
  work((car(list, nil, { { node1 = 0, node2 = 1 } })), 1)
  h.eq(list.force, nil, 'a little play is left alone')
end

function T.leavesTheRestAlone()
  local M, rest = car({ hydro = 2, { 0.45, 0.50, broken = true }, { 0.45, 0.50, wheelID = 1 }, { 0.45, 0.50 }, { 0.45, 0.50, beamType = 3 } })
  work(M, 60)
  for i = 0, 3 do h.eq(rest[i], 0.45, 'beam ' .. i) end
end

function T.tellsTheGame()
  local M, _, sent = car({ { 0.45, 0.50 }, { 0.50, 0.50, broken = true } })
  M.aim(0, -1, 0, 0, 1, 0, 3)
  assert(sent():find('debenderSees%(7,{'), sent())
  assert(sent():find('bent=5%.000') and sent():find('torn=1') and sent():find('at={0%.00,0%.00,0%.00,5%.0}'), sent())
  M.aim(0, -1, 0, 0, -1, 0, 3)
  assert(sent():find('debenderSees%(7%)'), 'nothing there: ' .. sent())
end

function T.blowsOffThePartNotTheBody()
  local M, _, sent = car({ { 0.5, 0.5 }, { 0.5, 0.5 }, { 0.5, 0.5 }, { 0.5, 0.5 } })
  local broke = {}
  for c = 0, 7 do v.data.nodes[c].partOrigin = c < 4 and 'x_body' or 'x_hood' end
  v.data.beams[1].id2 = 4                              -- (body to bonnet)
  v.data.beams[1].breakGroup = 'hood_hinge'
  obj.breakBeam = function(_, c) broke[c] = true end
  obj.getNodeMass = function() return 1 end
  local group
  _G.beamstate = { breakBreakGroup = function(g) group = g end }
  M.aim(0, -1, 0, 0, 1, 0, 3)
  M.burst(0, 0, 1)
  h.eq(group, 'hood_hinge') assert(broke[1] and not broke[0] and not broke[2] and not broke[3], 'only what holds it')
  assert(sent():find('debenderBlew%(7,"x_hood"%)'), sent())
end

return T
