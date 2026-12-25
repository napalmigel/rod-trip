"""python jack.py MODEL WHEELS_OFF('FL FR RL RR'|'FL FR') SLOPE(0|1) ROUNDS : wheels off on the jack, then down and up; broken joints, bent ones, how far it went, each time."""
import sys, time, subprocess, pathlib, json
S = pathlib.Path(__file__).parent
sys.stdout.reconfigure(encoding='utf-8')
def run(*a):
    r = subprocess.run([sys.executable, *map(str, a)], capture_output=True, text=True, encoding='utf-8', cwd=S)
    if r.returncode == 3: print('hands off'); sys.exit(3)
    return (r.stdout + r.stderr).strip()
def ge(c): return run('g.py', '-c', c)
model, off, slope, rounds = sys.argv[1], sys.argv[2].split(), sys.argv[3] == '1', int(sys.argv[4])
at = 'wsSlope' if slope else 'vec3(781.1, -147.26, 144.8)'
print(ge(f"for id in pairs(beamngFishing_core._items.all()) do beamngFishing_core._items.remove(id) end wsAt = {at} wsModel, wsConfig = '{model}', nil local p = wsAt getPlayerVehicle(0):setPositionRotation(p.x, p.y, p.z + 0.7, 0, 0, 0, 1) core_environment.setTimeOfDay({{ time = 0.1 }}) return 1"))
time.sleep(1.5); print(run('g.py', 'stage.lua')); time.sleep(6); run('g.py', 'robo.lua')
(S / '_jk.lua').write_text('''
wsPlay(function()
  local J = require('beamngFishing/trip/jack')
  local function look(what)
    wsJ = nil
    R.car():queueLuaCommand([[local n, b = 0, 0 for _, x in pairs(v.data.beams) do if obj:beamIsBroken(x.cid) then n = n + 1 elseif obj:getBeamDeformation(x.cid) > 0 then b = b + 1 end end obj:queueGameEngineLua(string.format('wsJ = { %d, %d, %.4f }', n, b, beamstate.damage or 0))]])
    R.till(function() return wsJ end, 3)
    local p = R.pos()
    R.log('%s: up %.3f, broken %s, bent %s, damage %s, at %.3f %.3f %.3f, speed %.3f', what, J.height(wsCar), tostring(wsJ and wsJ[1]), tostring(wsJ and wsJ[2]), tostring(wsJ and wsJ[3]), p.x, p.y, p.z, R.car():getVelocity():length())
  end
  look('new')
  J.set(wsCar, require('beamngFishing/camp').setDown(beamngFishing_core._profile(), 'jack') or require('beamngFishing/profile').record(beamngFishing_core._profile(), 'camp', 'jack'))
  J.pumpBy(wsCar, 1) R.wait(4) look('jacked up')
  for _, w in ipairs({ WHEELS }) do R.till(function() return not R.W.dev.cars.busy(wsCar) end, 10) R.wait(0.5) R.off('wheel_' .. w) end
  R.wait(1) look('wheels off')
  local un = require('beamngFishing/trip/units') R.log('missing: %s', table.concat(un.feet(R.W.dev.cars.units(wsCar)), ', '))
  for i = 1, ROUNDS do
    J.letDown(wsCar) R.wait(6) look('down ' .. i)
    local got = J.take(wsCar) R.wait(1.5) look('  without the jack (' .. tostring(got ~= nil) .. ')')
    J.set(wsCar, got) J.pumpBy(wsCar, 1) R.wait(4.5)
  end
  look('up again')
  J.letDown(wsCar) R.wait(6) wsJackRec = J.take(wsCar) R.wait(1) look('left on its blocks')
end)
return 'on'
'''.replace('WHEELS', ', '.join(f"'{w}'" for w in off)).replace('ROUNDS', str(rounds)), encoding='utf-8')
print(run('g.py', '_jk.lua'))
for _ in range(200):
    time.sleep(1)
    if ge('return wsState') == 'done': break
print(ge('return wsState .. "\\n" .. table.concat(wsLog, "\\n")'))
