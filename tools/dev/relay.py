"""A stand-in for a BeamMP server on this PC: runs the real plugin (server/RodTrip/main.lua) and carries its events between the
games that connect (tools/dev/together.lua in each), over 127.0.0.1 only. For a test with two copies of the game
(two_games.py) while there's no BeamMP: everything of Rod Trip's own is as on a server, BeamMP's part (cars, the others' bodies,
the mods it sends) isn't there.
    .venv/Scripts/python.exe tools/dev/relay.py [--port 30990] [--late 60] [--log]
A message is a line: the event's name, a tab, its text. --late: ms each is held up, as on the way over the net."""
import argparse
import asyncio
import json
import os
import pathlib
import sys
import time

from lupa import luajit21

ROOT = pathlib.Path(__file__).resolve().parents[2]


class Server:
    def __init__(self, late, log):
        self.late, self.log, self.out, self.names, self.next, self.last = late / 1000, log, {}, {}, 0, {}
        self.lua = luajit21.LuaRuntime(unpack_returned_tuples=True)
        g = self.lua.globals()
        t = self.lua.table_from
        start = time.monotonic()
        self.handlers = {}
        g.MP = t({
            'CreateTimer': lambda: t({'GetCurrent': lambda *_: time.monotonic() - start}),
            'RegisterEvent': lambda event, fn: self.handlers.setdefault(event, []).append(fn),      # (as BeamMP: all of them hear it)
            'GetPlayerName': lambda pid: self.names.get(int(pid)),
            'TriggerClientEvent': lambda pid, name, text: self.send(int(pid), name, text),
            'TriggerClientEventJson': lambda pid, name, table: self.send(int(pid), name, json.dumps(self.plain(table), ensure_ascii=False)),
        })
        g.Util = t({'JsonEncode': lambda table: json.dumps(self.plain(table), ensure_ascii=False), 'JsonDecode': lambda s: self.table(json.loads(s))})
        g.FS = t({'CreateDirectory': lambda p: pathlib.Path(p).mkdir(parents=True, exist_ok=True)})
        for f in sorted((ROOT / 'server/RodTrip').glob('*.lua')):      # (as BeamMP does: every file of the plugin's folder, by name)
            self.lua.execute(f.read_text(encoding='utf-8'))

    def plain(self, v):
        """A Lua table as BeamMP's JSON has it: 1..n is a list, the rest an object."""
        if not hasattr(v, 'items'):
            return v
        d = {k: self.plain(x) for k, x in v.items()}
        if d and all(isinstance(k, int) for k in d):
            return [d[k] for k in sorted(d)]
        return {str(k): x for k, x in d.items()}

    def table(self, v):
        if isinstance(v, dict):
            return self.lua.table_from({k: self.table(x) for k, x in v.items()})
        if isinstance(v, list):
            return self.lua.table_from([self.table(x) for x in v])
        return v

    def send(self, pid, name, text):
        w = self.out.get(pid)
        if w:
            # (one after the other, as TCP brings them: timers of the same moment go off in any order, and a road's notes came before the road)
            loop = asyncio.get_running_loop()
            at = self.last[pid] = max(loop.time() + self.late, self.last.get(pid, 0) + 1e-4)
            loop.call_at(at, lambda: w.is_closing() or w.write(f'{name}\t{text}\n'.encode()))
        return True

    def fire(self, event, pid, *args):
        for fn in self.handlers.get(event, []):
            self.lua.globals()[fn](pid, *args)

    async def player(self, reader, writer):
        pid, self.next = self.next, self.next + 1
        self.out[pid], self.names[pid] = writer, f'Angler {pid + 1}'
        print(f'{pid} is here')
        n = {}
        try:
            while line := await reader.readline():
                event, _, text = line.decode('utf-8', 'replace').rstrip('\r\n').partition('\t')
                n[event] = n.get(event, 0) + 1
                if event == 'rtName':
                    self.names[pid] = text
                    continue
                if self.log and (event != 'rtPose' or n[event] % 25 == 1):
                    print(pid, event, text[:160], flush=True)
                self.fire(event, pid, text)
        except ConnectionError:
            pass
        del self.out[pid]
        self.fire('onPlayerDisconnect', pid)
        print(f'{pid} left: {n}', flush=True)


async def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--port', type=int, default=30990)
    ap.add_argument('--late', type=float, default=60)
    ap.add_argument('--log', action='store_true')
    ap.add_argument('--folder', type=pathlib.Path, help='where the server stands: the roads are kept in RodTripRoads there (road.lua)')
    a = ap.parse_args()
    if a.folder:
        a.folder.mkdir(parents=True, exist_ok=True)
        os.chdir(a.folder)
    sys.stdout.reconfigure(encoding='utf-8', errors='replace')      # (a German place name in the log once took the server down)
    s = Server(a.late, a.log)
    print(f'listening on 127.0.0.1:{a.port}', flush=True)
    async with await asyncio.start_server(s.player, '127.0.0.1', a.port, limit=1 << 20) as srv:
        await srv.serve_forever()


if __name__ == '__main__':
    asyncio.run(main())
