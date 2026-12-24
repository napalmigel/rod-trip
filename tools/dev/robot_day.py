"""A day of a trip played through the robot's rules (trip/body.lua, trip/reactor.lua), as a table for docs/trip/design.md:
    python tools/dev/robot_day.py [TROUBLE]           TROUBLE: the difficulty's multiplier (0.6 easy, 1, 1.5 hard)
Needs lupa, as the tests do."""
import pathlib
import sys

from lupa import luajit21

ROOT = pathlib.Path(__file__).resolve().parent.parent.parent
lua = luajit21.LuaRuntime(unpack_returned_tuples=True)
lua.execute(f"package.path = [[{(ROOT / 'mod/beamng_fishing/lua/ge/extensions').as_posix()}/?.lua;]] .. package.path")
play = lua.execute('''
local body, reactor = require('beamngFishing/trip/body'), require('beamngFishing/trip/reactor')
local s, car = body.normalize({}), 1
return function(min, act, trouble)
  local said = {}
  for _ = 1, math.max(1, min * 6) do
    local a = { speed = act.speed, kg = act.kg, seated = act.seated, tool = act.tool, fight = act.fight, wet = act.wet, asleep = act.asleep, trouble = trouble }
    if act.lighter then
      local give, draw = body.lighter(s, act.engine)
      a.plugged = give
      car = math.max(0, math.min(1, car - draw * 10 + (act.engine and 1 / 1000 * 10 or 0)))
    end
    for _, e in ipairs(body.live(s, 10, a)) do said[#said + 1] = e end
    if s.charge <= 0 then body.boot(s) end
  end
  if act.fish then
    local r = reactor.normalize({})
    for kg in act.fish:gmatch('[%d%.]+') do reactor.feed(r, { id = act.id or 'perch', kg = tonumber(kg), fresh = act.fresh or 1, alive = 0 }) end
    reactor.cook(r, 3600)
    s.charge = math.min(1, s.charge + reactor.give(r, 1000, s.charge))
    body.lubricate(s, r.jar)
  end
  return s.charge, s.oil, s.rust, car, body.pace(s), table.concat(said, ', ')
end''')

DAY = [
    (10, 'Look round the car, pack the boot', dict(speed=0.8, kg=4)),
    (18, 'Drive', dict(seated=True)),
    (6, 'It boils: a can of water from the pond, 200 m each way', dict(speed=1.5, kg=10, wet='water')),
    (20, 'Fish while it cools: three perch', dict(speed=0.1)),
    (3, '... the fights', dict(speed=0, fight=True)),
    (15, 'Drive', dict(seated=True)),
    (12, 'A wreck: jack, gun, its radiator off and onto yours', dict(speed=0.6, kg=5, tool=False)),
    (5, '... the gun rattling', dict(speed=0, tool=True)),
    (4, 'Run back for the wrench you left', dict(speed=4.7)),
    (6, 'Two perch (0.4 kg) into the reactor, plug in', dict(speed=0.2, fish='0.4 0.4')),
    (25, 'Drive, plugged into the lighter', dict(seated=True, lighter=True, engine=True)),
    (15, 'Rain: a shed searched, a door carried 300 m', dict(speed=1.2, kg=14, wet='rain')),
    (20, 'Evening at the camp: a carp (3 kg) into the reactor', dict(speed=0.1, fish='3', id='carp')),
    (480, 'The night in the tent', dict(asleep=True)),
    (480, '... or in the car on the lighter, the engine off', dict(seated=True, asleep=True, lighter=True)),
]


def main():
    sys.stdout.reconfigure(encoding='utf-8')
    trouble = float(sys.argv[1]) if len(sys.argv) > 1 else 1.0
    print('| min | What you do | Charge | Oil | Rust | Pace | Car battery | |\n|---|---|---|---|---|---|---|---|')
    total = 0
    for minutes, what, act in DAY:
        c, o, r, car, pace, said = play(minutes, lua.table_from(act), trouble)
        total += minutes
        print(f'| {total} | {what} | {c * 100:.0f} % | {o * 100:.0f} % | {r * 100:.0f} % | {pace * 100:.0f} % | {car * 100:.0f} % | {said} |')


if __name__ == '__main__':
    main()
