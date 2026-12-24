"""Whose memory grows: a line a minute from the game in your slot (slot.py), while something else drives (trip_play.py, or the game's own traffic driver): the whole game's (private, in use), Lua's on the
game's side (as it stands; every fifth line after it has tidied up, that's what is really kept), Lua's in all vehicles together and in yours, how many vehicles (ours that are things apart) and objects there are.
    python tools/dev/memory.py NAME [--minutes 30]"""
import argparse
import json
import pathlib
import subprocess
import sys
import time

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import slot as sl  # noqa: E402
import two_games as tg  # noqa: E402

ASK = r'''
bfMem = { n = 0, kb = 0, mine = 0 }
local me = getPlayerVehicle(0)
for i = 0, be:getObjectCount() - 1 do
  local o = be:getObject(i)
  if o then o:queueLuaCommand(string.format("obj:queueGameEngineLua('if bfMem then bfMem.n = bfMem.n + 1 bfMem.kb = bfMem.kb + ' .. math.floor(collectgarbage('count')) .. ' if %s then bfMem.mine = ' .. math.floor(collectgarbage('count')) .. ' end end')", tostring(me ~= nil and o:getId() == me:getId()))) end
end
return 1'''
TELL = r'''
if TIDY then collectgarbage() collectgarbage() end
local cars, things = 0, 0
for i = 0, be:getObjectCount() - 1 do local o = be:getObject(i) if o then if o:getJBeamFilename() == 'bfish_item' then things = things + 1 else cars = cars + 1 end end end
local all = scenetree.getAllObjects() or {}
return jsonEncode({ lua = collectgarbage('count') / 1024, cars = cars, things = things, objects = #all, vlua = (bfMem and bfMem.kb or 0) / 1024, mine = (bfMem and bfMem.mine or 0) / 1024, answered = bfMem and bfMem.n or 0 })'''


def process(port):
    out = subprocess.run(['powershell', '-NoProfile', '-Command', f'$c = Get-NetTCPConnection -LocalPort {port} -State Listen -ErrorAction SilentlyContinue | Select-Object -First 1; '
                          'if ($c) { $p = Get-Process -Id $c.OwningProcess; "$($p.PrivateMemorySize64) $($p.WorkingSet64)" }'], capture_output=True, text=True).stdout.split()
    return [int(x) / 2 ** 20 for x in out] if len(out) == 2 else [0, 0]


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('name')
    ap.add_argument('--minutes', type=float, default=30)
    a = ap.parse_args()
    s = sl.mine(a.name)
    t0 = time.time()
    print('min  private  in use | Lua (game)      | Lua (vehicles)  yours | cars things objects', flush=True)
    n = 0
    while time.time() - t0 <= a.minutes * 60 + 5:
        sl.hands_off(s)
        tg.lua(s, ASK)
        time.sleep(1)
        tidy = n % 5 == 0
        d = tg.lua(s, TELL.replace('TIDY', 'true' if tidy else 'false'))
        d = json.loads(d) if isinstance(d, str) else d
        d = json.loads(d) if isinstance(d, str) else d
        private, used = process(tg.PORTS[s])
        print(f"{(time.time() - t0) / 60:4.1f} {private:7.0f} {used:7.0f} | {d['lua']:6.0f}{' tidied' if tidy else '       '}   | {d['vlua']:6.0f} of {d['answered']:3d}   {d['mine']:5.1f} | {d['cars']:3d} {d['things']:4d} {d['objects']:7d}", flush=True)
        n += 1
        time.sleep(max(0, t0 + n * 60 - time.time()))


main()
