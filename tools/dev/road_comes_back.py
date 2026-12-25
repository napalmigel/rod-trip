"""Yours comes back (docs/trip/together.md, step 3): two games on one server's road, each with a car, things and something half done; then the road ends in every way it can end, and what each had before is
compared with what they have after (goes_on.py's list).
    .venv/Scripts/python.exe tools/dev/road_comes_back.py a b [--ways bye,line,server,killed,both] [--states plain,dent,hands,loose] [--keep]
bye: one goes and comes back; line: one's line is cut in the middle of driving; server: the server falls over and is started again; killed: one's game is killed (its process) and started anew; both: both
lines at once. Two games on the same map (slot.py), no BeamMP: the real plugin behind relay.py, its book in a folder of its own that is thrown away at the end (--keep: not).
A line for each, with what isn't the same; the exit code is how many."""
import argparse
import pathlib
import shutil
import subprocess
import sys
import tempfile
import time

HERE = pathlib.Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import goes_on  # noqa: E402
import slot as sl  # noqa: E402
import two_games as tg  # noqa: E402

PORT = 30991
CAR = 'local C, I = beamngFishing_core, beamngFishing_core._items local cs = C.trip.dev.career.state() local rec for _, r in pairs(cs.mine) do if r.vid then rec = r end end local o = be:getObjectByID(rec.vid) '
STATES = {
    'plain': 'return 1',
    # (let fall from 2.5 m, nose down a little: a real dent, some joints)
    'dent': CAR + 'local p = o:getPosition() o:setClusterPosRelRot(o:getRefNodeId(), p.x, p.y, p.z + 2.5, 0.17, 0, 0, 0.985) return 1',
    'hands': CAR + "C.trip.dev.workshop.takeOff(rec.vid, 'bumper_F', function() for id, it in pairs(I.all()) do if it.kind == 'part' then I.pickUp(id, core_camera.getForward()) end end end) return 1",
    'loose': None}


class Server:
    def __init__(self, folder):
        self.folder, self.p = folder, None

    def start(self):
        self.p = subprocess.Popen([sys.executable, str(HERE / 'relay.py'), '--port', str(PORT), '--late', '60', '--folder', str(self.folder)], stdout=subprocess.DEVNULL)
        time.sleep(1.5)

    def kill(self):
        self.p.kill()
        self.p.wait()


def join(slot, name, where=None, wait=True):
    """On the server, and through the start window. where: what's pressed on 'Where do you begin?', if that page comes ('here', 'start', 'friend'; None: the first and big one); wait False: only to the window."""
    tg.lua(slot, f"_G.bfRelay = {{ port = {PORT}, name = '{name}' }} return 1")
    said = tg.lua(slot, (HERE / 'together.lua').read_text(encoding='utf-8'))
    if 'joined' not in said:
        sys.exit(f'{name}: {said}')
    # (what the start window offers: begin one, join, or go on)
    t = time.time()
    while time.time() - t < 30 and 'true' not in tg.lua(slot, 'return tostring(beamngFishing_core.trip.shared.offer ~= nil)'):
        time.sleep(0.3)
    if wait:
        begin(slot, where)


def begin(slot, where=None):
    view = 'local v = beamngFishing_core.first.view() '
    if where == 'friend' and 'true' in tg.lua(slot, view + 'return tostring(v.road ~= nil and v.road.was)'):
        return tg.lua(slot, view + "return tostring(beamngFishing_core.first.choose('friend', v.people[1].id))")
    tg.lua(slot, view + "return tostring(beamngFishing_core.first.choose(v.road and 'continue' or 'fair'))")
    time.sleep(0.3)
    tg.lua(slot, view + f"if v.page == 'where' then local w = '{where or ''}' if w == '' then w = v.first end beamngFishing_core.first.where(w, w == 'friend' and v.friends[1].id or nil) end return 1")


def leave(slot):
    tg.lua(slot, 'if rawget(_G, "bfRelayLeave") then bfRelayLeave() end return 1')


def state(slot):
    try:
        return tg.lua(slot, "local s = beamngFishing_core.trip.shared return tostring(s.state) .. ' ' .. tostring(beamngFishing_core.trip.blind())")
    except OSError:
        return 'no game'


def on(slot, s=120):
    """The road stands, and it's light."""
    t = time.time()
    while time.time() - t < s:
        if state(slot).strip('"') == 'on false':
            time.sleep(8)
            return time.time() - t - 8
        time.sleep(0.5)
    print(f'  FAIL  {slot}: no road after {s} s: {state(slot)}')
    return None


def off(slot, s=20):
    t = time.time()
    while time.time() - t < s:
        if 'false' in tg.lua(slot, 'return tostring(beamngFishing_core.trip.active())'):
            return True
        time.sleep(0.3)
    print(f'  FAIL  {slot}: the road still goes on')
    return False


def do(slot, what):
    if what == 'loose':
        do(slot, 'hands')
        time.sleep(1)
        # (held at its place, as Odo's hands_play.py does it: set in, not bolted)
        tg.lua(slot, CAR + "local d, p = o:getDirectionVector(), o:getPosition() local at = vec3(p) + vec3(d) * 3.4 spawn.safeTeleport(getPlayerVehicle(0), at + vec3(0, 0, 0.7), nil, nil, nil, nil, false) return 1")
        time.sleep(1)
        tg.lua(slot, CAR + 'local n = (vec3(o:getPosition()) + vec3(o:getDirectionVector()) * 2 + vec3(0, 0, 0.45) - vec3(core_camera.getPosition())):normalized() gameplay_walk.setRot(vec3(n.x, n.y, 0):normalized(), '
               'vec3(0, 0, 1)) core_camera.getCameraDataById(getPlayerVehicle(0):getId()).unicycle.rotVec.y = 180 + math.deg(math.asin(n.z)) return 1')
        time.sleep(1.2)
        tg.lua(slot, 'beamngFishing_core.grabDown() beamngFishing_core.grabUp() return 1')
        time.sleep(1)
        print('  set in loose:', tg.lua(slot, 'return tostring(next(beamngFishing_core.trip.dev.workshop.setin.dev.loose()) ~= nil)'))
        return
    said = tg.lua(slot, STATES[what])
    if 'ERR' in said or 'rror' in said:
        print('  ', what, said[:200])
    time.sleep(6 if what in ('hands', 'dent') else 1)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('slots', nargs=2)
    ap.add_argument('--ways', default='bye,line,server,both,killed')
    ap.add_argument('--states', default='plain,dent,hands,loose')
    ap.add_argument('--keep', action='store_true')
    o = ap.parse_args()
    sys.stdout.reconfigure(encoding='utf-8')
    a, b = o.slots
    names, bad = {a: 'Ann', b: 'Bo'}, []
    folder = pathlib.Path(tempfile.mkdtemp(prefix='rodtrip_road_'))
    server = Server(folder)
    server.start()
    try:
        for s in (a, b):
            sl.hands_off(s)
            join(s, names[s])
        for s in (a, b):
            print(f'{names[s]}: on the road after {on(s)} s')
        for what in o.states.split(','):
            for s in (a, b):
                do(s, what)
            for way in o.ways.split(','):
                before = {s: goes_on.listing(s) for s in (a, b)}
                t = time.time()
                if way == 'bye':
                    leave(a)
                    off(a)
                    join(a, 'Ann')
                elif way == 'line':
                    tg.lua(a, CAR + "o:queueLuaCommand('thrusters.applyVelocity(vec3(0, -6, 0))') bfRelayLeave() return 1")
                    off(a)
                    join(a, 'Ann')
                elif way == 'both':
                    for s in (a, b):
                        leave(s)
                    for s in (a, b):
                        off(s)
                        join(s, names[s])
                elif way == 'server':
                    server.kill()
                    for s in (a, b):
                        off(s)
                        leave(s)
                    server.start()
                    for s in (a, b):
                        join(s, names[s])
                elif way == 'killed':
                    level = tg.lua(a, 'return getCurrentLevelIdentifier()').strip('"')
                    tg.lua(a, 'beamngFishing_core.trip.save() return 1')
                    time.sleep(1)
                    subprocess.run(['taskkill', '/F', '/PID', str(sl.pid(a))], capture_output=True)
                    time.sleep(4)
                    sl.start(a, level)
                    join(a, 'Ann')
                for s in (a, b):
                    on(s)
                for s in (a, b):
                    # (driving when the line went: the car stands elsewhere than a second before, and that's right)
                    wrong = [x for x in goes_on.compare(before[s], goes_on.listing(s), 1.5) if not (way == 'line' and s == a and ('stood' in x or 'stands' in x or 'you, m' in x))
                             # (what was in the hands lies at the feet after)
                             and not (what == 'hands' and ('in your hands before, on the ground after' in x or 'lies elsewhere, m: 0 before, 0.' in x))]
                    print(f"{'FAIL' if wrong else 'ok  '}  {what}, {way}, {names[s]}" + ('' if wrong else ': the same') + f' ({time.time() - t:.0f} s)', flush=True)
                    for x in wrong:
                        print('        ' + x)
                        bad.append(f'{what}, {way}, {names[s]}: {x}')
        lines = sum(len(f.read_text(encoding='utf-8').splitlines()) for f in folder.rglob('*.log'))
        print(f"\nthe server's book: {lines} lines; {len(bad)} things not the same")
    finally:
        for s in (a, b):
            try:
                leave(s)
                off(s)
            except OSError:
                pass
        server.kill()
        if not o.keep:
            shutil.rmtree(folder, ignore_errors=True)
    sys.exit(min(len(bad), 100))


if __name__ == '__main__':
    main()
