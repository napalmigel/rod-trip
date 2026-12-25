"""A road driven from its beginning to its end in your slot's game, stop to stop, by the game's own driver on the fast clock: what a player would read on the way, what it cost the car, and what's there at the end.
    python tools/dev/whole_road.py NAME --start fair [--seed 7]      a new road first (easy, fair, hard); without it: the one that's on, from where it is
    python tools/dev/whole_road.py NAME --legs 1                     only so many stops of it
      --x 1        in real time (as it is: as fast as the PC goes, bench/clock.lua)      --kmh 60      how fast it drives      --shots DIR   a picture at each stop and of whatever stops it
      --tank       at a gas station within reach it fills up when the tank is under a third, and pays, as a player would
It ends at the end of the road, or where a player would have something to do: a car that boils, an empty tank, one that is stuck for 40 s. Mend that by hand (or let it be), and call it again: it goes on.
From Python: Road(name) has lua(), say() (what was on the screen since), drive(to), till(...), shot(name)."""
import argparse
import json
import pathlib
import subprocess
import sys
import time

HERE = pathlib.Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import slot as sl  # noqa: E402
import two_games as tg  # noqa: E402

LIB = r'''
local C = beamngFishing_core
local old = rawget(_G, 'WR')
if old and old.off then old.off() end
local W = { said = {}, t = 0 }
_G.WR = W
local K = _G.bfClock
W.st = function() return C.trip.dev.career.state() end
local function say(kind, text) if tostring(text) == '' then return end W.said[#W.said + 1] = { math.floor(W.t * 10 + 0.5) / 10, kind, tostring(text) } end
W.note = say
-- the words on the screen: the game's own message box, our banners, the toasts
W.msg = ui_message
ui_message = function(text, secs, cat, ...) say('message', type(text) == 'table' and (text.txt or jsonEncode(text)) or text) return W.msg(text, secs, cat, ...) end
W.off = function()
  if W.msg then ui_message = W.msg W.msg = nil end
  W.stop = true
  if K then K.off() end
end
local banner, toast
core_jobsystem.create(function()
  while not W.stop do
    local _, d = coroutine.yield()
    if type(d) == 'table' and d.dtSim then
      if K then K.frame(d) end
      W.t = W.t + d.dtSim
      local s = C.state()
      if s.banner ~= banner then banner = s.banner if banner then say('banner', banner) end end
      if W.each then W.each(d.dtSim) end
    end
  end
end)
-- what the HUD shows, now and then (the toast is in there only)
local at = 0
W.each = function(dt)
  at = at + dt
  if at < 0.5 then return end
  at = 0
  local ok, h = pcall(C._hud)
  local g = ok and h and h.goal
  local text = g and tostring(g.tag) .. ' | ' .. tostring(g.title) .. ' | $' .. tostring(g.pay) or nil
  if text ~= toast then toast = text if text then say('toast', text) end end
end
W.car = function()
  local st, v = W.st(), getPlayerVehicle(0)
  -- (the one you sit in, be it a wreck's; else the last one of yours)
  if v and v:getJBeamFilename() ~= 'unicycle' then
    for _, l in ipairs({ st and st.mine or {}, (C.trip.dev.world.state() or {}).wrecks or {} }) do for _, r in pairs(l) do if r.vid == v:getId() then return r, v end end end
  end
  local rec = st and st.mine and st.mine[st.last]
  return rec, rec and rec.vid and be:getObjectByID(rec.vid) or nil
end
W.sit = function() local _, o = W.car() if o and gameplay_walk.isWalking() then gameplay_walk.getInVehicle(o) end return o ~= nil end
W.drive = function(x, y, z, kmh)
  local rec, o = W.car()
  if not o then return 'no car' end
  W.sit()
  local n = map.findClosestRoad(vec3(x, y, z))
  o:queueLuaCommand(string.format("electrics.setIgnitionLevel(3) input.event('brake', 0, 1) controller.mainController.setGearboxMode('arcade') input.event('parkingbrake', 0, 1) ai.setState({ mode = 'manual' }) ai.setTarget(%q) ai.setSpeed(%f) ai.setSpeedMode('limit') ai.driveInLane('on') ai.setAggression(0.35)", tostring(n), kmh / 3.6))
  W.to = vec3(x, y, z)
  return tostring(n)
end
W.halt = function()
  local _, o = W.car()
  if o then o:queueLuaCommand("ai.setMode('disabled') input.event('throttle', 0, 1) input.event('brake', 1, 1) input.event('steering', 0, 1)") end
end
W.park = function()
  local _, o = W.car()
  if o then o:queueLuaCommand("input.event('brake', 0, 1) input.event('parkingbrake', 1, 1)") end
end
W.look = function()
  local st = W.st()
  if not (st and st.mine) then return jsonEncode({ off = true }) end
  local rec, o = W.car()
  local fl, rb = C.trip.area('fluids'), C.trip.area('robot')
  local e = fl and fl.engine and rec and rec.vid and fl.engine(rec.vid) or {}
  local pl = getPlayerVehicle(0)
  local pos = pl and vec3(pl:getPosition())
  local g = st.road and st.road.stops[st.leg]
  local s = rb and rb.state and rb.state() or {}
  local cars, things = 0, 0
  for i = 0, be:getObjectCount() - 1 do local x = be:getObject(i) if x:getActive() and x:getJBeamFilename() ~= 'unicycle' then if x:getJBeamFilename() == 'bfish_item' then things = things + 1 else cars = cars + 1 end end end
  local said = W.said
  W.said = {}
  return jsonEncode({ t = W.t, leg = st.leg, stops = st.road and #st.road.stops or 0, name = g and g.name, d = g and g.x and pos and math.sqrt((g.x - pos.x) ^ 2 + (g.y - pos.y) ^ 2) or nil, km = st.log.km, day = st.log.days, hour = C.hour and C.hour() or st.hour,
    money = C._profile().money, walking = gameplay_walk.isWalking(), v = o and o:getVelocity():length() * 3.6 or nil, lv = fl and rec and rec.vid and fl.read(rec.vid) or nil, temp = e.tempC, running = e.running, dead = e.dead, charge = s.charge,
    up = o and o:getDirectionVectorUp().z or nil, cars = cars, things = things, said = said, road = st.road ~= nil, roads = st.roads or 1, x = W.x, clock = K and K.stats(true).x or nil })
end
return 'there' '''


class Road:
    def __init__(self, name, x=0, shots=None):
        self.name, self.slot, self.shots, self.t, self.said = name, sl.mine(name), shots, 0, []
        sl.hands_off(self.slot)
        self.lua((HERE / 'bench' / 'clock.lua').read_text(encoding='utf-8'))
        if self.lua(LIB) != 'there':
            sys.exit('the game does not take it')
        if x != 1:
            self.lua(f"bfClock.on({{ {f'x = {x}' if x else 'step = 1 / 30'} }}) return 1")

    def lua(self, code):
        out = tg.lua(self.slot, code).strip()
        return json.loads(out) if out[:1] == '"' else out

    def look(self):
        sl.hands_off(self.slot)
        d = json.loads(self.lua('return WR.look()'))
        for t, kind, text in d.get('said') or []:
            print(f'        {t:7.1f}  {kind}: {text}', flush=True)
            self.said.append((t, kind, text))
        return d

    def line(self, d):
        lv = d.get('lv') or {}
        n = lambda k: '  -' if not isinstance(lv.get(k), (int, float)) else f'{100 * lv[k]:3.0f}'
        print(f"{d['t']:7.0f} s  {d['km']:6.2f} km  to {d.get('name') or '(nothing)'} {d.get('d') or 0:5.0f} m  {d.get('v') or 0:3.0f} km/h  fuel {n('fuel')} oil {n('oil')} cool {n('coolant')} batt {n('battery')}  {d.get('temp') or 0:3.0f} C  ${d['money']}"
              f"  charge {round(d['charge'], 2) if isinstance(d.get('charge'), (int, float)) else '-'}  {d['cars']} cars {d['things']} things  day {d['day']} {d.get('hour') or 0:4.1f} h  x{d.get('clock') or 1:.1f}", flush=True)

    def wait(self, s, every=0.5):
        """So many s of the game's own time."""
        end = float(self.lua('return tostring(WR.t)')) + s
        while float(self.lua('return tostring(WR.t)')) < end:
            time.sleep(every)

    def shot(self, name):
        if not self.shots:
            return
        # (a picture is taken at the speed a player has: the interface moves by the real clock)
        subprocess.run([sys.executable, str(HERE / 'slot.py'), 'shot', self.name, str(pathlib.Path(self.shots) / f'{name}.png')], capture_output=True)

    def begin(self, hard, seed=None):
        s = f'os.time = function(...) if select("#", ...) == 0 or (...) == nil then return {seed} end return WR.time(...) end' if seed else ''
        print('begin:', self.lua(f'WR.time = os.time {s} local ok, why = C_ui("start", "{hard}") os.time = WR.time return tostring(ok) .. " " .. tostring(why)'.replace('C_ui', 'beamngFishing_core.trip.area("career").ui')))
        for _ in range(120):
            time.sleep(0.5)
            if self.lua("local r, o = nil, nil if beamngFishing_core.trip.active() then r, o = WR.car() end local h = beamngFishing_core._hud() return tostring(o ~= nil and not h.night and not h.asleep)") == 'true':
                return True
        return False

    def leg(self, kmh, every=2.0, still_s=40):
        """To the next stop. 'stop', 'end', or what a player would have to do."""
        d = self.look()
        g = self.lua('local st = WR.st() local g = st.road and st.road.stops[st.leg] return g and jsonEncode({ g.x, g.y, g.z, g.name, #st.road.stops }) or "none"')
        if g == 'none':
            return 'nowhere to go'
        x, y, z, name, n = json.loads(g)
        leg = d['leg']
        print(f'== stop {leg} of {n}: {name}, {d.get("d") or 0:.0f} m as the crow flies; road node', self.lua(f'return WR.drive({x}, {y}, {z}, {kmh})'), flush=True)
        since, k = None, 0
        while True:
            time.sleep(every)
            d = self.look()
            k += 1
            if k % 5 == 0:
                self.line(d)
            if d['leg'] > leg:
                self.lua('WR.halt() return 1')
                self.wait(4)
                self.lua('WR.park() return 1')
                self.line(self.look())
                return 'end' if d['leg'] > n else 'stop'
            since = (since or d['t']) if (d.get('v') or 0) < 2 else None
            why = (d.get('temp') or 0) > 118 and 'it boils' or (d.get('lv') or {}).get('fuel') == 0 and 'the tank is empty' or d.get('dead') and 'the engine is dead' or (d.get('up') or 1) < 0.3 and 'it lies on its side' \
                or since and d['t'] - since > still_s and 'it stands' or None
            if why:
                self.line(d)
                self.shot(f'stuck_{leg}')
                return why

    def end(self):
        self.lua('WR.off() return 1')


def main():
    sys.stdout.reconfigure(encoding='utf-8')
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument('name')
    ap.add_argument('--start')
    ap.add_argument('--seed', type=int)
    ap.add_argument('--legs', type=int, default=99)
    ap.add_argument('--kmh', type=float, default=60)
    ap.add_argument('--x', type=float, default=0)
    ap.add_argument('--shots')
    a = ap.parse_args()
    r = Road(a.name, a.x, a.shots)
    try:
        if a.start and not r.begin(a.start, a.seed):
            sys.exit('no road began')
        for _ in range(a.legs):
            what = r.leg(a.kmh)
            print('==', what)
            r.shot(f'at_{what}'.replace(' ', '_'))
            if what != 'stop':
                break
    finally:
        r.end()


if __name__ == '__main__':
    main()
