"""Nobody is set down by a friend by the game (decided 25 December 2026): what the start window says, and where one stands after each choice. Two real games, relay.py, no BeamMP.
    .venv/Scripts/python.exe tools/dev/road_choice.py a b         on a map: b stands somewhere else than a; on BeamNG.Earth let the two be in different places (beamngEarth_lastpos.json) before they start
Joined 'where the road begins' or 'right here'; left and come back while the friend is elsewhere; the line cut; come back by the friend. A line each; the exit code is how many failed. Some four minutes."""
import json
import pathlib
import shutil
import sys
import tempfile
import time

HERE = pathlib.Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import road_comes_back as back  # noqa: E402
import road_two as two  # noqa: E402
import slot as sl  # noqa: E402

lua, bad = two.lua, []


def check(what, ok, more=''):
    print(f"{'ok  ' if ok else 'FAIL'}  {what}{': ' + str(more) if more != '' else ''}", flush=True)
    if not ok:
        bad.append(what)


def at(s):
    return lua(s, 'local p = getPlayerVehicle(0):getPosition() return bfR.say(p.x, p.y, p.z)').split('|')


def far(s, place):
    """m from where s is now to a place of either game."""
    return int(lua(s, f"return bfR.far({','.join(place)})"))


def on(s, most=130):
    t = time.time()
    while time.time() - t < most and back.state(s).strip('"') != 'on false':
        time.sleep(0.4)
    time.sleep(4)
    lua(s, two.HELPERS)
    return round(time.time() - t - 4, 1)


def page(s):
    return json.loads(two.tg.lua(s, 'return jsonEncode(beamngFishing_core.first.view())'))


def main():
    sys.stdout.reconfigure(encoding='utf-8')
    a, b = sys.argv[1:3]
    folder = pathlib.Path(tempfile.mkdtemp(prefix='rodtrip_choice_'))
    server = back.Server(folder)
    server.start()
    try:
        for s in (a, b):
            sl.hands_off(s)
            lua(s, two.HELPERS)
        earth = 'earth' in lua(a, 'return getCurrentLevelIdentifier()')
        back.join(a, 'Ann')
        on(a)
        came = at(b)
        back.join(b, 'Bo', wait=False)
        time.sleep(5)
        v = page(b)
        print('  the window of b:', v['page'], [(p['name'], p['text'], 'on the road' if p.get('on') else 'fishing') for p in v['people']])
        check("the friend's place and km are said", v['page'] == 'with' and len(v['people']) == 1 and '·' in v['people'][0]['text'])
        lua(b, "return tostring(beamngFishing_core.first.choose('continue'))")
        time.sleep(1)
        v = page(b)
        print('  where do you begin:', {k: v.get(k) for k in ('page', 'first', 'here', 'start', 'friends')})
        check('it is asked, and the first choice is not the friend', v['page'] == 'where' and v['first'] == ('here' if earth else 'start'))
        check('nobody has moved meanwhile', far(b, came) < 3, f'{far(b, came)} m')
        lua(b, f"beamngFishing_core.first.where('{v['first']}') return 1")
        t = on(b)
        friend = at(a)
        if earth:
            check('right here: b begins where they stood', far(b, came) < 430, f'{far(b, came)} m from there, {far(b, friend)} m from the friend, {t} s')
        else:
            start = lua(b, 'local s = bfR.c().road.start return bfR.say(s.x, s.y, s.z)').split('|')
            check('where the road begins: b stands there', far(b, start) < 430, f'{far(b, start)} m from it, {far(b, friend)} m from the friend, {t} s')
            lua(a, 'local s = bfR.c().road.stops[#bfR.c().road.stops] return bfR.go(s.x, s.y, s.z)')      # (the friend drives on)
            time.sleep(3)
        time.sleep(4)
        print('  the phone of a says:', lua(a, 'return bfR.career(function(v) local f = v.friends[1] return f.name .. " | " .. tostring(f.place) .. " | " .. tostring(f.d) end)'))
        left, friend = at(b), at(a)
        for way in ('comes back', 'after a cut line'):
            back.leave(b)
            back.off(b)
            back.join(b, 'Bo')
            t = on(b)
            check(f'{way}: where they left', far(b, left) < 4, f'{far(b, left)} m from there, {far(b, friend)} m from the friend, {t} s')
        car = lua(b, 'local n for _, r in pairs(bfR.c().mine) do n = r.name end return n')
        back.leave(b)
        back.off(b)
        back.join(b, 'Bo', 'friend')
        t = on(b)
        near = far(b, friend)
        check('by the friend, because it was pressed', 5 < near < 430, f'{near} m from the friend, {t} s')
        check('... and their car came along', lua(b, 'local d = 1e9 for _, r in pairs(bfR.c().mine) do local o = r.vid and be:getObjectByID(r.vid) if o then d = math.min(d, (o:getPosition() - getPlayerVehicle(0):getPosition()):length()) end end '
                                                      'return tostring(d < 60)') == 'true', car)
    finally:
        for s in (a, b):
            try:
                back.leave(s)
                back.off(s)
            except OSError:
                pass
        server.kill()
        shutil.rmtree(folder, ignore_errors=True)
    print(f"\n{len(bad)} wrong{': ' if bad else ''}{'; '.join(bad)}")
    sys.exit(min(len(bad), 100))


if __name__ == '__main__':
    main()
