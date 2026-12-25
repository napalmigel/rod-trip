"""At the gas station nearest to your car, as a player: a jerry can in your hands filled at the pump with the left button, then the car's tank filled from it at its filler cap.
    python fuel.py NAME [DIR for a picture]"""
import pathlib
import subprocess
import sys

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parents[1]))
import slot as sl  # noqa: E402
from play_lib import Play  # noqa: E402

sys.stdout.reconfigure(encoding='utf-8')
p = Play(sys.argv[1])
print(p.lua("""local a = C.trip.area('career') for id, r in pairs(a.mine()) do if id:find('^mine') and r.vid then H.rec = r H.vid = r.vid end end
H.car = function() return be:getObjectByID(H.vid), H.rec end
local q, best = vec3(be:getObjectByID(H.vid):getPosition()), nil
for _, s in ipairs(require('beamngFishing/trip/career').pumps()) do local d = (s.x - q.x) ^ 2 + (s.y - q.y) ^ 2 if not best or d < best then best, H.pump = d, s end end
return string.format('%s, %.0f m from the car, $%d', H.pump.name, math.sqrt(best), H.P().money)"""))


def shot(what):
    if len(sys.argv) > 2:
        subprocess.run([sys.executable, sl.__file__, 'shot', sys.argv[1], f'{sys.argv[2]}/round_{what}.png'], check=False)


keys = "local o = {} for _, e in ipairs(C._hud().itemKeys or {}) do o[#o + 1] = tostring(e.key) .. ' ' .. tostring(e.text) end return table.concat(o, ' | ')"
p.do("if not gameplay_walk.isWalking() then gameplay_walk.setWalkingMode(true) end", 1.5)
p.do("H.move(getPlayerVehicle(0), vec3(H.pump.x + 1.6, H.pump.y, be:getSurfaceHeightBelow(vec3(H.pump.x + 1.6, H.pump.y, H.pump.z + 2)) + 0.5), nil, nil, nil, false)", 2)
p.do("H.look(vec3(H.pump.x, H.pump.y, H.pump.z + 0.9))", 0.6)
p.do("H.hold('jerrycan')", 1.2)
p.do("H.look(vec3(H.pump.x, H.pump.y, H.pump.z + 0.9))", 0.8)
print('at the pump:', p.lua(keys))
shot('pump')
litres = "local e = H.id and I.get(H.id) return string.format('%.2f l of %s, $%.2f', e and e.data.l or 0, tostring(e and e.data.of), H.P().money)"
print(p.lua(litres))
p.key('LMB', hold=6, wait=1)
full = p.lua(litres)
p.ok('the left button held at the pump fills it', float(full.split()[0]) > 1, full)
