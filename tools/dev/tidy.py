"""What stays behind (a dev test, in your slot's game): counts everything ours, and what we can touch of the game's, before and after rounds of
every way the road, the mod or the level can end. What grows with the rounds is a leak.
    python tools/dev/tidy.py NAME [ENDING ...] [--rounds 5]      endings: reload, over, off, before, anew, reset, tow, lift, level, menu (all of them, in this order)
Every count is taken with the road off, 4 s after the ending. In a round the road is on and used: a reactor boiling, a fire, a lamp, a chair, a storm, the
debender hot in the hand, a rod out. It stops at the first 'hands off' (somebody plays in the window) and leaves it all as it is then."""
import argparse
import pathlib
import subprocess
import sys
import time

ROOT = pathlib.Path(__file__).resolve().parents[2]
HERE = pathlib.Path(__file__).resolve().parent


def slot(*a, wait=300):
    r = subprocess.run([sys.executable, str(HERE / 'slot.py'), *a], capture_output=True, text=True, encoding='utf-8', timeout=wait, cwd=ROOT)
    if r.returncode == 3:
        print('somebody plays in the window: stopped')
        sys.exit(3)
    if r.returncode and a[0] != 'log':
        sys.exit((r.stdout + r.stderr).strip() or 'slot.py failed')
    return (r.stdout + r.stderr).strip().strip('"')


def drift(vals):
    """Do numbers grow all the way from the first round's on?"""
    try:
        n = [float(v) for v in vals[1:]]
    except ValueError:
        return False
    return len(n) > 1 and all(b > a for a, b in zip(n, n[1:]))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('name')
    ap.add_argument('endings', nargs='*')
    ap.add_argument('--rounds', type=int, default=5)
    a = ap.parse_args()
    sys.stdout.reconfigure(encoding='utf-8')

    def lua(code):
        return slot('lua', a.name, '-c', code)

    def file(f):
        return slot('lua', a.name, str(HERE / f))

    def count():
        d = dict(p.split('=', 1) for p in file('tidy.lua').split(' ') if '=' in p)
        file('tidy_walker.lua')
        time.sleep(.6)
        d['walker'] = lua('return tostring(_G.tidyWalker)')
        return d

    def until(code, secs=60, every=1.0):
        end = time.time() + secs
        while time.time() < end:
            if lua(f'return tostring({code})') == 'true':
                return True
            time.sleep(every)
        print('  (waited in vain for ' + code + ')')
        return False

    def road(on):
        if on:
            lua('simTimeAuthority.pause(false) if getPlayerVehicle(0):getJBeamFilename() ~= "unicycle" then gameplay_walk.setWalkingMode(true, nil, nil, true) end '
                'local t = beamngFishing_core.trip if not t.active() then local ok = t.resume() if not ok then t.start({ hard = "fair", trouble = 1, finds = 1, prices = 1 }) end end return 1')
            until('beamngFishing_core.trip.active()', 30)
            time.sleep(6)
        else:
            lua('beamngFishing_core.trip.stop(true) return 1')
            time.sleep(4)

    def use():
        # (a little of everything that makes something)
        lua('''local c, I = beamngFishing_core, beamngFishing_core._items
local v = getPlayerVehicle(0) local p, f = v:getPosition(), core_camera.getForward() f = vec3(f.x, f.y, 0):normalized() local r = f:cross(vec3(0, 0, 1))
local function at(a, b) local q = p + f * a + r * b q.z = be:getSurfaceHeightBelow(vec3(q.x, q.y, q.z + 2)) + 0.05 return q end
local function rec(id, t) t = t or {} t.kind, t.id, t.key = 'camp', id, 'tidy' .. id .. math.random(1e7) return t end
I.spawn('reactor', rec('reactor', { cell = 0.5, jar = 0.1, stomach = { { name = 'Perch', id = 'perch', kg = 1, charge = 0.3, oil = 0.05, secs = 60 } } }), at(2, -1), f)
I.spawn('fire', rec('fire', { fuel = 400, lit = true, since = 60 }), at(2.5, 0.6), f)
I.spawn('lantern', rec('lantern', { lit = true }), at(2, 1.6), f)
local d = I.spawn('debender', rec('debender'), at(1, 0), f)
I.pickUp(d, core_camera.getForward()) c.bodywork.setHeat(0.9)
if c.lamp then c.lamp() end
local rb = c.trip.dev and c.trip.dev.robot if rb and rb.storm then rb.storm(-40) end
require('beamngFishing/sfx').play('thud') return 1''')
        time.sleep(3)

    def end_(how):
        if how == 'reload':
            slot('lua', a.name, str(HERE / 'hot_reload.lua'))
            time.sleep(2)
        elif how == 'over':
            lua('beamngFishing_core.trip.stop(false) return 1')
        elif how == 'off':
            lua('beamngFishing_core.trip.switched(false) return 1')
            until('not beamngFishing_core.trip.active()', 20)
        elif how == 'before':
            lua('beamngFishing_core.trip.stop(true) return 1')
            time.sleep(1)
            lua('beamngFishing_core.trip.resume(true) return 1')
            time.sleep(5)
        elif how == 'anew':
            lua('''local T, c = require('beamngFishing/trunk'), beamngFishing_core for i = 0, be:getObjectCount() - 1 do local o = be:getObject(i)
if T.usable(o) then _G.tidyDone = nil require('beamngFishing/trip/cars').rebuild(o:getId(), {}, function(ok) _G.tidyDone = true end) return o:getJBeamFilename() end end return 'no car' ''')
            until('_G.tidyDone == true', 15)
        elif how in ('tow', 'lift'):
            print('   ', lua(f'local ok, why = beamngFishing_core.trip.area("career").ui("{how}") return tostring(ok) .. " " .. tostring(why)'))
            time.sleep(12)
        elif how == 'reset':
            lua('for i = 0, be:getObjectCount() - 1 do local o = be:getObject(i) if o:getJBeamFilename() ~= "bfish_item" then o:queueLuaCommand("obj:requestReset(RESET_PHYSICS)") end end return 1')
            time.sleep(3)
        elif how in ('level', 'menu'):
            if how == 'menu':
                lua('returnToMainMenu() return 1')
                until('getCurrentLevelIdentifier() == nil', 40)
                time.sleep(3)
            lua('freeroam_freeroam.startFreeroam("/levels/utah/info.json") return 1')
            time.sleep(12)
            until('getCurrentLevelIdentifier() == "utah" and getPlayerVehicle(0) ~= nil and beamngFishing_core ~= nil', 120, 3)
            time.sleep(6)
            lua('if getPlayerVehicle(0):getJBeamFilename() ~= "unicycle" then gameplay_walk.setWalkingMode(true, nil, nil, true) end guihooks.trigger("ChangeState", { state = "play" }) return 1')

    base = None
    for how in a.endings or ['reload', 'over', 'off', 'before', 'anew', 'reset', 'tow', 'lift', 'level', 'menu']:
        road(False)
        rows = [count()]
        for i in range(a.rounds if how not in ('level', 'menu') else min(a.rounds, 2)):
            road(True)
            use()
            end_(how)
            road(False)
            rows.append(count())
            print(f'  {how} {i + 1}', flush=True)
        base = base or rows[0]
        keys = sorted({k for r in rows for k in r})
        print(f'== {how}: ' + 'what is not as it was')
        for k in keys:
            vals = [r.get(k, '-') for r in rows]
            if len(set(vals)) > 1:
                print(f'   {k:26} ' + '  '.join(vals) + ('     <- GROWS' if drift(vals) else ''), flush=True)


if __name__ == '__main__':
    main()
