"""Plays a trip in your slot's game (slot.py) and writes down what a player would have seen: the car you sit in is driven to the next stop by the game's own driver, as a careful
person would, and every few seconds a line says how it goes: km, speed, the levels, the needle, money, charge, frames a second, and every word that came on the screen.
    python tools/dev/trip_play.py NAME [--minutes 10] [--start fair] [--model covet DXi_M] [--kmh 55] [--every 5] [--shots DIR] [--open]
--open: gets out at every stop, opens the lunchbox there and reads what it says, then drives on. --start: begins a new trip first (easy, fair, hard); without it: goes on with the one that's on. It stops at a boiling engine, an empty tank, a car that doesn't move for a minute: that's
where a player has something to do."""
import argparse
import json
import pathlib
import subprocess
import sys
import time

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import slot as sl  # noqa: E402
import two_games as tg  # noqa: E402

LISTEN = r'''
-- every line to the player from now on, and the banners (undone by stop)
local c = beamngFishing_core
if not rawget(_G, 'tripSaid') then
  rawset(_G, 'tripSaid', {})
  rawset(_G, 'tripMessage', ui_message)
  ui_message = function(text, ...) table.insert(tripSaid, tostring(type(text) == 'table' and text.txt or text)) return tripMessage(text, ...) end
end
return 'listening' '''
STOP = r'''
if rawget(_G, 'tripMessage') then ui_message = tripMessage rawset(_G, 'tripMessage', nil) rawset(_G, 'tripSaid', nil) end
local v = getPlayerVehicle(0)
if v and v:getJBeamFilename() ~= 'unicycle' then v:queueLuaCommand("ai.setMode('disabled')") end
return 'undone' '''
DRIVE = r'''
local c = beamngFishing_core
local st = c.trip.dev.career.state()
local g = st and st.road and st.road.stops[st.leg]
if not g then return 'no stop' end
local rec = st.mine[st.last]
local o = rec and be:getObjectByID(rec.vid)
if not o then return 'no car' end
if gameplay_walk.isWalking() then gameplay_walk.getInVehicle(o) end
local n = map.findClosestRoad(vec3(g.x, g.y, g.z))
o:queueLuaCommand(string.format("electrics.setIgnitionLevel(3) input.event('brake', 0, 1) controller.mainController.setGearboxMode('arcade') input.event('parkingbrake', 0, 1) ai.setState({ mode = 'manual' }) ai.setTarget(%q) ai.setSpeed(%f) ai.setSpeedMode('limit') ai.driveInLane('on') ai.setAggression(0.3)", n, KMH / 3.6))
return g.name .. ' ' .. tostring(n)'''
LOOK = r'''
local c = beamngFishing_core
local d = c.trip.dev.career
local st, how = d.state()
if not st or not st.road then return jsonEncode({ off = true }) end
local v = getPlayerVehicle(0)
local rec = st.mine[st.last] or {}
local o = be:getObjectByID(rec.vid or -1)
local fl, rb = c.trip.area('fluids'), c.trip.area('robot')
local e = fl and fl.engine and rec.vid and fl.engine(rec.vid) or {}
local out = { played = math.floor(c.trip.current().played), km = st.log.km, leg = st.leg, legs = #st.road.stops, money = c._profile().money, hour = st.hour, walking = gameplay_walk.isWalking(),
  v = o and o:getVelocity():length() * 3.6 or nil, lv = fl and fl.read and rec.vid and fl.read(rec.vid) or nil, temp = e.tempC, engineKm = e.km, harm = e.harm, said = rawget(_G, 'tripSaid') or {}, banner = c.state().banner,
  fps = 1 / math.max(1e-3, beamngFishingFrame or 0.016), cars = 0, items = 0 }
if rb and rb.view then local ok, r = pcall(rb.view) if ok and type(r) == 'table' then out.charge, out.oil = r.charge, r.oil end end
for i = 0, be:getObjectCount() - 1 do local x = be:getObject(i) if x:getActive() and x:getJBeamFilename() ~= 'unicycle' then if x:getJBeamFilename() == 'bfish_item' then out.items = out.items + 1 else out.cars = out.cars + 1 end end end
local w = c.trip.area('world')
if w and w.view then local ok, r = pcall(w.view) if ok and r then out.seen = #(r.seen or {}) end end
if rawget(_G, 'tripSaid') then rawset(_G, 'tripSaid', {}) end
return jsonEncode(out)'''


HALT = r'''
local v = getPlayerVehicle(0)
-- (the handbrake, not the pedal: held, that one drives an automatic backwards)
v:queueLuaCommand("ai.setMode('disabled') input.event('throttle', 0, 1) input.event('brake', 0, 1) input.event('parkingbrake', 1, 1)")
return 1'''
TO_TIN = r'''
local d = beamngFishing_core.trip.dev.career
local st = d.state()
local s = st.road.stops[st.leg - 1]
local t = s and s.tin
if not t then return 'no lunchbox' end
if not gameplay_walk.isWalking() then gameplay_walk.setWalkingMode(true) end
if not gameplay_walk.isWalking() then return 'still in the car' end      -- (never move the car with this: it would be made new)
rawset(_G, 'bfAt', vec3(t.x, t.y, t.z + 0.06))
d.doors.move(spawn.safeTeleport, getPlayerVehicle(0), vec3(t.x + 1.1, t.y - 0.9, t.z + 0.5), nil, nil, nil, false)
return 'at the lunchbox' '''
OPEN = r'''
local l = beamngFishing_core.hands.looking()
if not l then return 'it is not looked at' end
beamngFishing_core.take()
return l.name .. ': ' .. tostring(l.detail or '') '''


def main():
    sys.stdout.reconfigure(encoding='utf-8')
    ap = argparse.ArgumentParser()
    ap.add_argument('name')
    ap.add_argument('--minutes', type=float, default=10)
    ap.add_argument('--start')
    ap.add_argument('--model', nargs=2)
    ap.add_argument('--kmh', type=float, default=55)
    ap.add_argument('--every', type=float, default=5)
    ap.add_argument('--shots')
    ap.add_argument('--open', action='store_true')
    a = ap.parse_args()
    s = sl.mine(a.name)
    lua = lambda code: tg.lua(s, code).strip().strip('"')
    sl.hands_off(s)
    if a.start:
        if a.model:
            lua(f"beamngFishing_core.trip.dev.career.only('{a.model[0]}', '{a.model[1]}', '{a.model[0]}') return 1")
        print('start:', lua(f"return jsonEncode({{ beamngFishing_core.uiTrip('start', '{a.start}') }})"))
        time.sleep(4)
    lua(LISTEN)
    try:
        print('to', lua(DRIVE.replace('KMH', str(a.kmh))))
        end, leg, still, n = time.time() + a.minutes * 60, None, 0, 0
        while time.time() < end:
            time.sleep(a.every)
            sl.hands_off(s)
            d = json.loads(tg.lua(s, LOOK))
            if d.get('off'):
                print('no trip')
                break
            lv = d.get('lv') or {}
            show = lambda k: '  -' if not isinstance(lv.get(k), (int, float)) else f'{100 * lv[k]:3.0f}'
            print(f"{d['played'] // 60:3d}:{d['played'] % 60:02d}  {d['km']:5.2f} km  stop {d['leg']}/{d['legs']}  {d.get('v') or 0:3.0f} km/h  fuel {show('fuel')} oil {show('oil')} cool {show('coolant')} batt {show('battery')}  "
                  f"{d.get('temp') or 0:3.0f} C  ${d['money']}  charge {d.get('charge', '-')}  {d['cars']} cars {d['items']} things  seen {d.get('seen', '-')}  {(d.get('hour') or 0):.1f} h", flush=True)
            for t in d['said'] if isinstance(d['said'], list) else []:
                print('        >', t)
            if a.shots:
                n += 1
                subprocess.run([sys.executable, str(pathlib.Path(__file__).with_name('slot.py')), 'shot', a.name, f'{a.shots}/{n:03d}.png'], capture_output=True)
            if leg is not None and d['leg'] != leg:
                print('== a stop reached')
                if d['leg'] > d['legs']:
                    print('== the end of the road')
                    break
                if a.open:
                    lua(HALT)
                    time.sleep(6)
                    print('  ', lua(TO_TIN))
                    time.sleep(1.5)
                    lua((pathlib.Path(__file__).with_name('look_at.lua')).read_text(encoding='utf-8'))
                    time.sleep(0.8)
                    print('  ', lua(OPEN))
                    time.sleep(2)
                    if a.shots:
                        subprocess.run([sys.executable, str(pathlib.Path(__file__).with_name('slot.py')), 'shot', a.name, f'{a.shots}/box{d["leg"]}.png'], capture_output=True)
                    print('  ', lua("local h = beamngFishing_core._hud() return jsonEncode(h.panel or 'no note')"))
                print('to', lua(DRIVE.replace('KMH', str(a.kmh))))
            leg = d['leg']
            still = still + a.every if (d.get('v') or 0) < 2 else 0
            if (d.get('temp') or 0) > 118 or lv.get('fuel') == 0 or still >= 60:
                print('== a player would have something to do here')
                break
    finally:
        print(lua(STOP))


if __name__ == '__main__':
    main()
