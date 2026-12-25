"""A round on the planet as a player: into your car with F, its engine with V, driven to the nearest gas station by the game's own driver, a can filled there with the left button and poured in.
    python round.py NAME [--from walk|station]"""
import json
import pathlib
import sys
import time

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parents[1]))
from play_lib import Play  # noqa: E402

sys.stdout.reconfigure(encoding='utf-8')
p = Play(sys.argv[1])
p.do("""local a = C.trip.area('career') for id, r in pairs(a.mine()) do if id:find('^mine') and r.vid then H.rec = r H.vid = r.vid end end
H.car = function() return be:getObjectByID(H.vid), H.rec end""")
print(p.lua("return H.rec.name .. ' ' .. tostring(vec3(be:getObjectByID(H.vid):getPosition()))"))


def where():
    return p.lua("local v = be:getObjectByID(H.vid) local q, s = vec3(v:getPosition()), H.site or {x=0,y=0} return string.format('%.0f m to it, %.0f km/h, in it %s', math.sqrt((q.x - s.x) ^ 2 + (q.y - s.y) ^ 2), v:getVelocity():length() * 3.6, tostring(getPlayerVehicle(0):getId() == H.vid))")


p.do('H.stand(-0.2, -1.5, -0.2, 0, 0.6)', 1)
p.do('H.look(H.aim)', 0.6)
p.key('F', wait=2.5)
p.ok('F: you sit in it', 'in it true' in where(), where())
p.key('V', hold=1.5, wait=3)
p.do("be:getObjectByID(H.vid):queueLuaCommand([[obj:queueGameEngineLua('_G.H.rpm = ' .. (electrics.values.rpm or 0))]])", 0.5)
p.ok('V: its engine runs', float(p.ask('H.rpm') or 0) > 400, p.ask('H.rpm'))
print(p.lua("""local S = require('beamngFishing/trip/carshop') local q, best = vec3(be:getObjectByID(H.vid):getPosition()), nil
for _, s in ipairs(S.dev.sites()) do local d = (s.x - q.x) ^ 2 + (s.y - q.y) ^ 2 if s.id:find('^pump') and (not best or d < best) then best, H.site = d, s end end
local n = map.findClosestRoad(vec3(H.site.x, H.site.y, H.site.z), 200) H.node = n
be:getObjectByID(H.vid):queueLuaCommand(string.format("input.event('parkingbrake', 0, 1) controller.mainController.setGearboxMode('arcade') ai.setState({ mode = 'manual' }) ai.setTarget(%q) ai.setSpeed(11) ai.setSpeedMode('limit') ai.driveInLane('on') ai.setAggression(0.3)", n))
return H.site.name .. ' at ' .. tostring(n)"""))
still = 0
for i in range(60):
    time.sleep(2)
    w = where()
    if i % 5 == 0:
        print(w, flush=True)
    still = still + 1 if ' 0 km/h' in w else 0
    if still > 3:
        break
print('stands:', where())
p.do("be:getObjectByID(H.vid):queueLuaCommand(\"ai.setMode('disabled') input.event('throttle', 0, 1) input.event('parkingbrake', 1, 1)\")", 1)
p.end()
