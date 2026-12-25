"""Three and four on one road (docs/trip/together.md): two real games and one or two made-up players, who speak the plugin's language over relay.py as a game's notebook.lua does: join, read, take, lie down, leave.
A third game doesn't fit into this PC, and what more players change is the server's part and what a game makes of four voices at once.
    .venv/Scripts/python.exe tools/dev/road_crowd.py a b [--people 2]        two games on a map with roads, no BeamMP in them (slot.py take NAME --level utah)
    .venv/Scripts/python.exe tools/dev/road_crowd.py --people 4 --alone      no game at all: four made-up ones and the plugin (the wire, who is first): some seconds
A line a check; the exit code is how many failed."""
import argparse
import json
import pathlib
import random
import shutil
import socket
import string
import sys
import tempfile
import threading
import time

HERE = pathlib.Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import road_comes_back as back  # noqa: E402

bad = []


def check(what, ok, more=''):
    print(f"{'ok  ' if ok else 'FAIL'}  {what}{': ' + str(more) if more != '' else ''}", flush=True)
    if not ok:
        bad.append(what)


def till(fn, want=True, most=15.0):
    end = time.time() + most
    while time.time() < end:
        if fn() == want:
            return True
        time.sleep(0.05)
    return fn() == want


class Player:
    """One who is only a voice."""

    def __init__(self, name, level='utah'):
        self.name, self.level, self.token = name, level, ''.join(random.choices(string.ascii_lowercase + string.digits, k=24))
        self.notes, self.got, self.refused, self.done, self.most, self.n = {}, {}, set(), set(), 0, 0

    def join(self):
        self.here, self.over, self.asks, self.h = False, False, None, getattr(self, 'h', 0) + 1
        self.s = socket.create_connection(('127.0.0.1', back.PORT))
        self.lock = threading.Lock()
        self.say('rtName', self.name)
        self.say('rtHello', '2')
        threading.Thread(target=self.read, args=(self.s,), daemon=True).start()
        self.road(o='open', token=self.token, map=self.level, h=self.h)
        return self

    def say(self, event, text):
        with self.lock:
            self.s.sendall(f'{event}\t{text}\n'.encode())

    def road(self, **t):
        self.say('rtRoad', json.dumps(t))

    def read(self, s):
        f = s.makefile('r', encoding='utf-8', errors='replace', newline='\n')
        try:
            for line in f:
                event, _, text = line.rstrip('\n').partition('\t')
                self.most = max(self.most, len(text))
                if event == 'rtRoad':
                    self.hear(json.loads(text))
        except (OSError, ValueError):
            pass

    def hear(self, t):
        o = t['o']
        if o == 'road':
            self.no, self.notes = t['you'], {}
        elif o == 'notes':
            for e in t['list'] or []:
                self.notes[e['k']] = e
        elif o == 'note':
            self.notes[t['k']] = t
        elif o == 'here':
            self.here = True
        elif o == 'yours':
            self.got[t['k']] = t['m']
            self.notes.setdefault(t['k'], {'v': True, 'by': self.no})
            self.road(o='kept', m=t['m'], k=t['k'])
        elif o == 'done':
            self.done.add(t['m'])
        elif o == 'no' and t.get('k'):
            self.refused.add(t['k'])
        elif o == 'asks':
            self.asks = t
        elif o == 'over':
            self.over, self.here = True, False

    def ask(self, **t):
        self.n += 1
        self.road(n=self.n, **t)

    def take(self, k):
        self.ask(o='take', k=k, x={'kind': 'gear', 'rec': {'kind': 'camp', 'id': 'wood'}})

    def lie(self, on):
        k = f'lie:{self.no}'
        self.ask(o='put', k=k, v={'on': on, 'h': 8}, ver=self.notes.get(k, {}).get('ver', 0))
        self.notes[k] = {'v': {'on': on}, 'ver': self.notes.get(k, {}).get('ver', 0) + 1}

    def leave(self):
        try:                                             # (close alone leaves the line open while the reading thread holds it: he never left)
            self.s.shutdown(socket.SHUT_RDWR)
        except OSError:
            pass
        self.s.close()
        self.here = False


def together(jobs):
    th = [threading.Thread(target=j) for j in jobs]
    [t.start() for t in th]
    [t.join() for t in th]


def alone(n):
    """The plugin and n voices: who is first, one who joins in the middle, a road of the size of a long one, a server that falls over."""
    folder = pathlib.Path(tempfile.mkdtemp(prefix='rodtrip_crowd_'))
    server = back.Server(folder)
    server.start()
    try:
        crowd = [Player(f'Voice {i + 1}') for i in range(n)]
        crowd[0].join()
        time.sleep(0.4)
        crowd[0].ask(o='begin', how={'hard': 'fair'})
        check('the first one begins', till(lambda: crowd[0].here))
        plan = [{'k': f'f:{i}', 'v': {'id': str(i), 'x': i * 1.5, 'thing': {'kind': 'camp', 'id': 'wood'}, 'pad': 'x' * 150}} for i in range(1500)]
        for i in range(0, len(plan), 45):
            crowd[0].ask(o='plan', list=plan[i:i + 45])
            time.sleep(0.05)                                # (as many a second as the plugin takes)
        t = time.time()
        together([p.join for p in crowd[1:]])
        check('the others join, all at once, and have all of a long road', till(lambda: all(len([k for k in p.notes if k[:2] == 'f:']) == 1500 and p.here for p in crowd[1:]), most=20),
              f'{time.time() - t:.1f} s, the longest message {max(p.most for p in crowd)} letters')
        keys = [f't:{i}' for i in range(200)]

        def grab(p):
            mine = keys[:]
            random.shuffle(mine)
            for k in mine:
                p.take(k)
                time.sleep(1 / 18)
        together([lambda p=p: grab(p) for p in crowd])
        time.sleep(1.5)
        owners = [sum(k in p.got for p in crowd) for k in keys]
        check(f'{n} grab the same 200 things: each has one owner', set(owners) == {1}, [len(p.got) for p in crowd])
        check('... and each owner wrote it down once', all(set(p.got.values()) <= p.done for p in crowd))
        server.kill()
        time.sleep(0.5)
        server.start()
        together([p.join for p in crowd])
        check('the server fell over: all are back, and everything taken is still taken', till(lambda: all(p.here and all(k in p.notes for k in keys) for p in crowd)))
        for p in crowd[:-1]:
            p.road(o='over', on=True)
        time.sleep(0.6)
        check('all but one want to start over: nothing happens', not any(p.over for p in crowd), (crowd[0].asks or {}).get('left'))
        crowd[-1].road(o='over', on=True)
        check('the last one agrees: over for all', till(lambda: all(p.over for p in crowd)))
        check('the old road is set aside, not deleted', len(list((folder / 'RodTripRoads').glob('utah_*.log'))) == 1 and not (folder / 'RodTripRoads' / 'utah.log').exists())
    finally:
        server.kill()
        shutil.rmtree(folder, ignore_errors=True)


def with_games(a, b, n):
    import road_two as two
    import slot as sl
    folder = pathlib.Path(tempfile.mkdtemp(prefix='rodtrip_crowd_'))
    server = back.Server(folder)
    server.start()
    lua = two.lua
    crowd = []
    try:
        for s, name in ((a, 'Ann'), (b, 'Bo')):
            sl.hands_off(s)
            back.join(s, name)
        for s in (a, b):
            back.on(s)
            lua(s, two.HELPERS)
        level = lua(a, 'return getCurrentLevelIdentifier()')
        crowd = [Player(x, level) for x in ('Cy', 'Di')[:n]]
        together([p.join for p in crowd])
        check(f'{2 + n} on one road', till(lambda: all(p.here for p in crowd)), [p.no for p in crowd])
        names = "local l = {} for _, x in pairs(bfR.all.others()) do l[#l + 1] = x end table.sort(l) return table.concat(l, ' ')"
        for s, own in ((a, 'Bo'), (b, 'Ann')):
            want = ' '.join(sorted([own] + [p.name for p in crowd]))
            check(f'{s} knows them all', till(lambda s=s: lua(s, names), want), lua(s, names))
        # everybody at the same things
        finds = lua(a, "local l = {} for id, f in pairs(bfR.w().finds) do if not (f.by or f.inside or f.field or f.bad) and f.thing.kind == 'camp' then l[#l + 1] = id end end table.sort(l) return table.concat(l, ' ')").split()[:6]
        has = "local n = 0 for _, r in ipairs(beamngFishing_core._profile().dropped) do n = n + 1 end return n"
        for f in finds:
            x, y, z = lua(a, f"local f = bfR.w().finds['{f}'] return bfR.say(f.x, f.y, f.z)").split('|')
            lua(a, f'return bfR.go({x},{y},{z},4)')
            lua(b, f'return bfR.go({x},{y},{z},-4)')
            there = till(lambda: [lua(s, f"return tostring(bfR.thing('{f}') ~= nil)") for s in (a, b)], ['true', 'true'], 20)
            was = [int(lua(s, has)) for s in (a, b)]
            take = f"local I = beamngFishing_core._items if I.carried() then I.drop() end I.pickUp(bfR.thing('{f}'), core_camera.getForward()) return 1"
            jobs = [lambda s=s: lua(s, take) for s in (a, b)] + [lambda p=p: p.take('t:' + f) for p in crowd]
            random.shuffle(jobs)
            together(jobs)
            time.sleep(1.5)
            got = [int(lua(s, has)) - w for s, w in zip((a, b), was)] + [int('t:' + f in p.got) for p in crowd]
            check(f'{2 + n} at one thing at once: one has it', there and sum(got) == 1, got)
        # two games at a wreck, and somebody else's hand takes a part off it
        w, x, y, z = lua(a, 'return bfR.wreck(function(w) return #(w.off or {}) == 0 end)').split('|')
        lua(a, f'return bfR.go({x},{y},{z},4)')
        lua(b, f'return bfR.go({x},{y},{z},-4)')
        check('a wreck stands there for both', till(lambda: [lua(s, f"local m = bfR.made('{w}') return tostring(m and m.step)") for s in (a, b)], ['out', 'out'], 40))
        time.sleep(2)
        crowd[0].take(f'p:{w}:bumper_F')
        lua(a, f"bfR.shop.takeOff(bfR.made('{w}').vid, 'door_FL') return 1")
        for part in ('bumper_F', 'door_FL'):
            check(f'{part} is off it for both', till(lambda: [lua(s, f"return bfR.part('{w}', '{part}')") for s in (a, b)], ['off', 'off']))
        # the night: one doesn't lie down
        h = float(lua(a, 'return bfR.all.hour()'))
        for s in (a, b):
            lua(s, 'beamngFishing_core.campsite.sleep() return 1')
        for p in crowd[:-1]:
            p.lie(True)
        time.sleep(4)
        check('all but one lie down: no night', float(lua(a, 'return bfR.all.hour()')) < h + 0.5, 'waiting for ' + lua(a, "return table.concat(bfR.all.awake(), ', ')"))
        crowd[-1].leave()
        gone = f'local d = (bfR.all.hour() - {h}) % 24 return tostring(d > 1 and d < 23)'
        check('... they leave, and it passes for both', till(lambda: [lua(s, gone) for s in (a, b)], ['true', 'true']))
        crowd[-1].join()
        till(lambda: crowd[-1].here)
        # somebody's game dies in the middle of a gift from the road; they come back
        crowd[-1].take('t:' + 'nothing_there')
        crowd[-1].leave()
        time.sleep(0.5)
        crowd[-1].join()
        check('one whose line broke in the middle of taking is told again', till(lambda: 't:nothing_there' in crowd[-1].got))
        print(f'  the longest message a voice heard: {max(p.most for p in crowd)} letters')
        # all but one want to start over
        for s in (a, b):
            lua(s, 'beamngFishing_core.trip.shared.commons.over() return 1')      # (not in the phone: built, and tried here only)
        for p in crowd[:-1]:
            p.road(o='over', on=True)
        time.sleep(1.5)
        check('all but one want to start over: the road goes on', [lua(s, 'return tostring(beamngFishing_core.trip.shared.state)') for s in (a, b)] == ['on', 'on'], lua(a, "return 'waits for ' .. tostring(bfR.all.overView().waits)"))
        crowd[-1].road(o='over', on=True)
        check('the last one agrees: over for all', till(lambda: [lua(s, 'return tostring(beamngFishing_core.trip.active())') for s in (a, b)], ['false', 'false']) and all(p.over for p in crowd))
        check('and a new one is offered', till(lambda: [lua(s, 'local o = beamngFishing_core.trip.shared.offer return tostring(o and o.road)') for s in (a, b)], ['false', 'false'], 20))
    finally:
        for p in crowd:
            p.leave()
        for s in (a, b):
            try:
                back.leave(s)
                back.off(s)
            except OSError:
                pass
        server.kill()
        shutil.rmtree(folder, ignore_errors=True)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('slots', nargs='*')
    ap.add_argument('--people', type=int, default=2)
    ap.add_argument('--alone', action='store_true')
    o = ap.parse_args()
    sys.stdout.reconfigure(encoding='utf-8')
    alone(o.people) if o.alone else with_games(*o.slots, o.people)
    print(f"\n{len(bad)} wrong{': ' if bad else ''}{'; '.join(bad)}")
    sys.exit(min(len(bad), 100))


if __name__ == '__main__':
    main()
