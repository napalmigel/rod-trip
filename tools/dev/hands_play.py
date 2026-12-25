"""One way to hold things (grip.lua), with real buttons in a test game of yours: every thing taken with a click, kept, put down with the next, held as it was once, thrown; then at your car.
    python tools/dev/hands_play.py NAME                     all of it, some 4 minutes: slot.py take NAME --level utah --road, on foot, first
    python tools/dev/hands_play.py NAME beer part:engine,covet     only these things (a camp or road thing's id, fish, cooler, part:<unit>,<model>)
    python tools/dev/hands_play.py NAME --car battery,part,boot,jack,door    only these at the car
A list of ok and FAIL with the numbers; it takes a battery out of your car and puts it back, a front bumper off, and leaves the jack under it. Not done by it: a real mouse on the game's own door
handle (an unseen window has no cursor), the boat, the trap, a fish off the hook, two players.
Put together from the scripts of 25 December 2026, which ran piece by piece; NOT YET RUN AS THIS ONE FILE."""
import sys
import time

from play_lib import Play

# what it is -> m it should land from where it left the hands, least and most (nil: a tool, the right button puts it down)
THINGS = {'beer': (3.5, 6), 'carbattery': (0.7, 1.4), 'cooler': (1.7, 3.2), 'fish': (3.5, 6), 'chair': (2, 4), 'part:engine,covet': (0.2, 0.8), 'part:wheel_FL,covet': (0.3, 1), 'jack': (0.5, 1.4),
          'towrope': (2.5, 5), 'catalogue': (2.5, 6), 'unbolter': None, 'jerrycan': None}


def thing(p, what):
    kind, _, how = what.partition(':')
    how = "{ '%s', '%s' }" % tuple(how.split(',')) if how else 'nil'
    print(what)
    if p.ask(f"H.make('{kind}', {how})") != 'true':
        return p.ok('made', False)
    time.sleep(1.6)
    p.do('H.look(H.at())')
    p.ok('its card says Take', p.ask("H.key('LMB')") == 'Take')
    p.key('LMB')
    taken = p.ask('H.has()')
    p.do('H.ahead(0.5)', 1.2)
    p.ok('a click takes it, and it stays', taken == 'true' and p.ask('H.has()') == 'true')
    works = THINGS.get(what, 0) is None
    p.do('H.record(true)', 0)
    p.key('LMB', wait=2)
    has, went = p.ask('H.has()') == 'true', p.ask('H.went()').split()
    p.do('H.record(false)', 0)
    if works:
        p.ok('a tool: the click is for its work', has)
    else:
        p.ok('the next click puts it down', not has and 0 < float(went[0]) < 1.6 and float(went[1]) < 0.8, '%s s, %s m off' % tuple(went))
        p.do('H.look(H.at())')
        p.key('LMB', 1.3)
        p.ok('held 1.3 s and let go of: it stays', p.ask('H.has()') == 'true')
    p.do('H.ahead(0.2)', 1)
    p.do('H.record(true)', 0)
    p.key('RMB', wait=2.5)
    has, went = p.ask('H.has()') == 'true', p.ask('H.went()').split()
    p.do('H.record(false)', 0)
    if works:
        p.ok('the right button puts it down', not has and float(went[1]) < 1, '%s m off' % went[1])
    else:
        lo, hi = THINGS.get(what) or (0.2, 7)
        p.ok('the right button throws it, by its weight', not has and lo <= float(went[1]) <= hi, '%s m' % went[1])
    p.do('H.clean()', 0)


def at_car(p, what):
    def stand(*a):
        p.do('H.stand(%s,%s,%s,%s,%s)' % a, 0.9)
        p.do('H.look(H.aim)', 0.7)
    print('at the car:', what)
    if what == 'door':
        stand(0.3, 1.9, 0, 0.9, 0)
        p.do("H.hold('beer')")
        p.do('H.look(H.aim)', 0.6)
        p.ok("the game's own handles are off with full hands", p.ask('core_vehicleTriggers.state.allowInteraction') == 'false')
        p.key('LMB', wait=1.2)
        p.ok('a click on the door puts the beer down, the door stays shut', p.ask('H.has()') == 'false' and p.ask("H.lidIs('door_FR')") == 'shut')
        p.do("H.clean() H.hold('beer')")
        p.do('H.look(H.aim)', 0.6)
        p.key('E', wait=2)
        p.ok('E opens it, the beer in the hand', p.ask('H.has()') == 'true' and p.ask("H.lidIs('door_FR')") == 'open')
        p.key('E', wait=3)
        p.do('H.clean()')
    elif what == 'battery':
        bat = 'C.trip.dev.fluids.cars()[H.car():getId()].battery'
        p.do("H.lid('bonnet', true) H.lid('engine', true)", 2)
        stand(2.9, 0.2, 1.3, 0.1, 0.1)
        was = p.ask(bat)
        p.key('LMB', 4)
        p.ok('held: out, and it stays in the hands', p.ask(bat) == 'false' and p.ask("(I.get(I.carried() or -1) or {}).kind") == 'carbattery', was)
        p.do('H.look(H.aim)', 0.8)
        p.key('LMB', wait=0.8)
        p.ok('a click at its place: in again', p.ask(bat) == was, p.ask(bat))
        p.do("H.lid('bonnet', false) H.lid('engine', false)", 1.5)
    elif what == 'boot':
        p.do("H.lid('boot', true)", 2.5)
        stand(-3.2, 0, -1.7, 0, -0.1)
        for kind in ('beer', 'carbattery', 'cooler'):
            p.do(f"H.hold('{kind}')")
            p.do('H.look(H.aim)', 0.7)
            n = int(p.ask('H.boot()'))
            p.key('LMB', wait=1.2)
            p.ok(f'a click over the open boot: the {kind} is in it', int(p.ask('H.boot()')) == n + 1 and p.ask('I.carried()') == 'nil')
        p.do("H.lid('boot', false)", 2)
    elif what == 'part':
        p.do("C.trip.dev.workshop.takeOff(H.car():getId(), 'bumper_F', function() end)", 6)
        p.do("for id, it in pairs(I.all()) do if it.kind == 'part' then H.id = id end end I.pickUp(H.id, core_camera.getForward())")
        stand(3.6, 0.2, 2.3, 0, -0.2)
        p.key('LMB', wait=1)
        p.ok('a click at its place sets it in, loose', p.ask('next(C.trip.dev.workshop.setin.dev.loose()) ~= nil') == 'true' and p.ask('I.carried()') == 'nil')
    elif what == 'jack':
        stand(0, 2.2, 0, 0.8, -0.2)
        p.do("H.hold('jack')")
        p.do('H.look(H.aim)', 0.6)
        p.key('LMB', wait=0.8)
        p.ok('a click at the car sets it under', p.ask('I.carried()') == 'nil' and p.ask('(C.hands.looking() or {}).name') == 'Jack', p.ask('C.state().banner'))


def main():
    if len(sys.argv) < 2 or sys.argv[1].startswith('-'):
        sys.exit(__doc__)
    p, rest = Play(sys.argv[1]), sys.argv[2:]
    car = rest[rest.index('--car') + 1].split(',') if '--car' in rest else None
    things = [r for r in rest if not r.startswith('--') and not (car and r == ','.join(car))]
    p.do('H.toRoad()', 1)
    for t in things or ([] if car else THINGS):
        thing(p, t)
    for c in car or ([] if things else ['door', 'battery', 'boot', 'jack', 'part']):
        at_car(p, c)
    sys.exit(p.end())


if __name__ == '__main__':
    main()
