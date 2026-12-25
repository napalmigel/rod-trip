"""Your own car left behind on BeamNG.Earth: you walk away from it and come back, and it stands where it stood, the same, without a freeze; then a saved road whose car has fallen through the ground already.
    python tools/dev/car_left_behind.py NAME [--m 750]         first: planet.py up NAME, slot.py take NAME --level beamng_earth, a road going on (--road), you beside your car on open country
Some 3 minutes. It walks you in steps over the ground; the second half ends the road and changes the car's height in the TEST GAME'S saved road, then goes on with it.
As a script of its own not run yet: its parts ran on 25 December 2026 (751 m, asleep at 227, awake at 170, 0 mm off)."""
import argparse
import json
import sys
import time

import slot as sl
from play_lib import Play

WALK = r'''
local D, A = C.trip.dev.career, beamngEarth_api
H.walked, H.worst, H.says = false, 0, {}
local dy, left, v = %d, %d, %d
_G.beamngFishingProbe = _G.beamngFishingProbe or {}
_G.beamngFishingProbe.tick = function(dt) if not C.trip.blind() then H.worst = math.max(H.worst, tonumber(dt) or 0) end end
extensions.core_jobsystem.create(function(job)
  local was
  while left > 0 do
    job.sleep(0.25)
    if not A.rebasing() then
      local u = getPlayerVehicle(0)
      local p, s = vec3(u:getPosition()), math.min(left, v * 0.25)
      left = left - s
      local q = vec3(p.x, p.y + dy * s, p.z)
      local g = be:getSurfaceHeightBelow(vec3(q.x, q.y, p.z + 60))
      if g < -1e5 then g = A.groundHeight(q.x, q.y) or p.z end
      H.move(u, vec3(q.x, q.y, g + 0.7), nil, nil, nil, false)
      local o, r = H.car()
      local is = o and o:getActive() or false
      if is ~= was then was = is H.says[#H.says + 1] = { is, o and math.floor((vec3(o:getPosition()) - q):length()) or -1 } end
    end
  end
  _G.beamngFishingProbe.tick, H.walked = nil, true
end)'''
CAR = r'''
local o, r = H.car()
if not o then return jsonEncode({}) end
local p, sum = o:getPosition(), 0
local la, lo, z = beamngEarth_api.toGeo(p.x, p.y, p.z)
for i = 0, o:getNodeCount() - 1, 7 do sum = sum + o:getNodePosition(i):length() end
return jsonEncode({ id = o:getId(), north = la * 111320, east = lo * 111320 * math.cos(math.rad(la)), z = z, shape = sum, awake = o:getActive(), ground = beamngEarth_api.groundHeight(p.x, p.y) })'''


def car(p):
    text = p.lua(CAR)
    return json.loads(text[text.index('{'):text.rindex('}') + 1])


def walk(p, way, m, v):
    p.lua(WALK % (way, m, v) + ' return 1')
    end = time.time() + m / v * 2 + 20
    while p.ask('H.walked') != 'true':
        if time.time() > end:
            sys.exit('the walk did not end')
        time.sleep(1)
    time.sleep(2.5)
    text = p.lua('return jsonEncode({ says = H.says, worst = H.worst })')
    return json.loads(text[text.index('{'):text.rindex('}') + 1])


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('name')
    ap.add_argument('--m', type=int, default=750)
    o = ap.parse_args()
    p = Play(o.name)
    if p.ask('getCurrentLevelIdentifier()') != 'beamng_earth' or p.ask('H.car() ~= nil') != 'true':
        sys.exit('needs BeamNG.Earth and a road with your car near you')
    was = car(p)
    away = walk(p, -1, o.m, 16)
    far = car(p)
    slept = [d for on, d in away['says'] if not on]
    p.ok('it sleeps while it has ground (250 m of it are sure)', far.get('awake') is False and slept and slept[0] < 250, slept)
    p.ok('it has not fallen', abs(far['z'] - was['z']) < 0.05, round(far['z'] - was['z'], 3))
    back = walk(p, 1, o.m - 5, 22)
    now = car(p)
    off = 100 * ((now['north'] - was['north']) ** 2 + (now['east'] - was['east']) ** 2 + (now['z'] - was['z']) ** 2) ** .5
    p.ok('back: awake, the very same car', now['awake'] and now['id'] == was['id'], [d for on, d in back['says'] if on])
    p.ok('where it stood, cm', off < 3, round(off, 1))
    p.ok('its metal as it was', abs(now['shape'] - was['shape']) < 0.05, round(now['shape'] - was['shape'], 3))
    p.ok('no freeze, s', max(away['worst'], back['worst']) < 0.25, [round(away['worst'], 2), round(back['worst'], 2)])

    print('a saved road whose car lies at the bottom of the world')
    p.do("C.setOption('road', false)", 8)
    f = sl.GAMES / p.slot / 'current/settings/beamngFishing/road/beamng_earth.json'
    d = json.loads(f.read_text(encoding='utf-8'))
    mine = d['areas']['career']['mine']
    for r in mine.values() if isinstance(mine, dict) else mine:
        r['at']['h'] = r['at']['z'] = 0.27
    f.write_text(json.dumps(d), encoding='utf-8')
    p.do("C.setOption('road', true)", 8)
    for _ in range(40):
        if p.ask('C.trip.active() and not C.trip.blind()') == 'true':
            break
        time.sleep(2)
    time.sleep(3)
    now = car(p)
    p.ok('it stands on its ground, m over it', now and -0.2 < now['z'] - now['ground'] < 1.2, round(now['z'] - now['ground'], 2) if now else 'no car')
    sys.exit(p.end())


if __name__ == '__main__':
    main()
