"""Off to a BeamMP server in one go, for a link on the desktop: BeamMP's launcher, BeamNG.Earth (which starts the game), and into
the server as soon as you're logged in to BeamMP. Joining turns all your other mods off and nothing turns them on again: this
remembers which were on, and turns them on when the game is closed.
    python tools/play.py --server ADDRESS [--port 30814] --earth EXE
EXE: BeamNG.Earth's, in the version of the server's files (it isn't updated on the way: every player and the server need the
same), or its folder: the newest there. The game's own MCP server must be on (its setting enableMcp).
With the game running already, only the joining is done. For tests: --user, --mcp and --beammp name another copy of the game."""
import argparse
import ctypes
import json
import os
import pathlib
import socket
import subprocess
import sys
import time

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent / 'dev'))
import mcp  # noqa: E402

LOGIN_S = 25                    # s BeamMP has to log you in by itself before you're told
JOIN_S = 1800                   # s waited for the log-in
KEPT = 'temp/beamngFishing/mods_before.json'
SAID = 'temp/beamngFishing/session.json'       # (session.lua writes it every 5 s on a server)


def ini():
    d = {}
    f = pathlib.Path(os.environ['LOCALAPPDATA']) / 'BeamNG' / 'BeamNG.drive.ini'
    for line in f.read_text(encoding='utf-8-sig').splitlines():
        k, _, v = line.partition('=')
        d[k.strip()] = v.strip()
    return d


def answers(host, port, seconds=4):
    try:
        with socket.create_connection((host, port), timeout=seconds):
            return True
    except OSError:
        return False


def running(name):
    out = subprocess.run(['tasklist', '/FI', f'IMAGENAME eq {name}', '/NH', '/FO', 'CSV'], capture_output=True, text=True).stdout
    return name.lower() in out.lower()


def until(seconds, test, step=1.0):
    end = time.time() + seconds
    while time.time() < end:
        v = test()
        if v:
            return v
        time.sleep(step)
    return None


def lua(code):
    """What the game says, or None: not up yet, or on a server (BeamMP turns the game's MCP server off there)."""
    try:
        return mcp.tool('run_lua', {'code': code}).strip().strip('"')
    except Exception:
        return None


def press(title, button):
    """Presses the first button that says so in a window of the game's launcher."""
    u, done = ctypes.windll.user32, []
    kind = ctypes.WINFUNCTYPE(ctypes.c_bool, ctypes.c_void_p, ctypes.c_void_p)

    def text(h):
        b = ctypes.create_unicode_buffer(256)
        u.GetWindowTextW(ctypes.c_void_p(h), b, 256)
        return b.value

    def child(h, _):
        if not done and button in text(h):
            u.PostMessageW(ctypes.c_void_p(h), 0x00F5, None, None)
            done.append(h)
        return not done

    def window(h, _):
        t = text(h)
        if t.startswith('BeamNG') and title in t:
            u.EnumChildWindows(ctypes.c_void_p(h), kind(child), None)
        return not done
    u.EnumWindows(kind(window), None)
    return bool(done)


# ----------------------------------------------------------------------------------------
# your mods

def mods(user):
    return json.loads((user / 'mods' / 'db.json').read_text(encoding='utf-8'))


def others_on(db):
    """The mods that are on and that a server turns off: not BeamMP, nor a server's own."""
    return sorted(k for k, m in db.get('mods', {}).items() if m.get('active') and 'multiplayer' not in m.get('dirname', ''))


def keep(user, joined=False, on=None):
    f = user / KEPT
    f.parent.mkdir(parents=True, exist_ok=True)
    on = others_on(mods(user)) if on is None else on
    f.write_text(json.dumps({'on': on, 'joined': joined}), encoding='utf-8')
    return on


def give_back(user, was, joined):
    """was: the mods that were on; those that are off now, on again (in the list the game reads when it starts). joined: you were
    on a server; else only if all of them are off, as after one: one or two off is your own doing. Returns their names."""
    db = mods(user)
    known = [k for k in was if k in db.get('mods', {})]
    off = [k for k in known if not db['mods'][k].get('active')]
    # (Rod Trip and BeamNG.Earth come back by themselves)
    if not off or not joined and any(db['mods'][k].get('active') for k in known if k not in ('beamng_fishing', 'beamng_earth')):
        return []
    for k in off:
        db['mods'][k]['active'] = True
    f = user / 'mods' / 'db.json'
    tmp = f.with_suffix('.tmp')
    tmp.write_text(json.dumps(db, indent=2, ensure_ascii=False), encoding='utf-8', newline='\n')
    os.replace(tmp, f)
    return off


def back(user):
    f = user / KEPT
    if f.is_file():
        was = json.loads(f.read_text(encoding='utf-8'))
        got = give_back(user, was['on'], was['joined'])
        f.unlink()
        if got:
            print(f'{len(got)} mods of yours were off: on again.')


# ----------------------------------------------------------------------------------------

def leave(text):
    print(text)
    input('Press Enter to close this window.')
    sys.exit(1)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--server', required=True)
    ap.add_argument('--port', type=int, default=30814)
    ap.add_argument('--earth')
    ap.add_argument('--user')
    ap.add_argument('--mcp', type=int, default=29292)
    ap.add_argument('--beammp', type=int, default=4444)
    a = ap.parse_args()
    user = pathlib.Path(a.user) if a.user else pathlib.Path(ini()['userFolder']) / 'current'
    mcp.URL = f'http://127.0.0.1:{a.mcp}/mcp'
    print('Rod Trip, together\n')
    if not answers(a.server, a.port):
        leave(f"The server doesn't answer ({a.server}, port {a.port}). Is its computer on?")
    print('The server is up.')
    game = 'BeamNG.drive.x64.exe'
    up = running(game)
    if not up:
        back(user)                                      # (the last time ended before it could)
    if up and (user / KEPT).is_file():                  # (started twice: what the first one remembered counts)
        on = json.loads((user / KEPT).read_text(encoding='utf-8'))['on']
    else:
        on = keep(user)
    print(f'{len(on)} mods of yours are on: remembered.')

    launcher = None
    if not answers('127.0.0.1', a.beammp, 1):
        exe = pathlib.Path(os.environ['APPDATA']) / 'BeamMP-Launcher' / 'BeamMP-Launcher.exe'
        if not exe.is_file():
            leave('BeamMP is not installed: beammp.com')
        print('BeamMP is starting ...')
        info = subprocess.STARTUPINFO(dwFlags=subprocess.STARTF_USESHOWWINDOW, wShowWindow=7)      # (minimised, not in front)
        launcher = subprocess.Popen([str(exe), '--no-launch'], cwd=exe.parent, startupinfo=info, creationflags=subprocess.CREATE_NEW_CONSOLE)
        if not until(90, lambda: answers('127.0.0.1', a.beammp, 1)):
            leave("BeamMP's launcher didn't come up: look at its window.")
    if not up:
        at = pathlib.Path(a.earth or '.')
        exes = [at] if at.is_file() else sorted(at.glob('BeamNG.Earth-*.exe'), key=lambda p: p.stat().st_mtime)
        if not exes:
            leave(f'BeamNG.Earth is not there: {at}')
        print(f'{exes[-1].stem} is starting ...')
        subprocess.Popen([str(exes[-1]), '--no-update-check'], cwd=exes[-1].parent, creationflags=subprocess.CREATE_NEW_CONSOLE)
        until(120, lambda: press('Launcher', 'Launch') or running(game))
    if not until(300, lambda: lua('return freeroam_freeroam and MPCoreNetwork and "up" or "no"') == 'up', 2):
        leave("The game didn't come up, or BeamMP isn't in it.")

    print('The game is up. Logging in to BeamMP ...')
    start, told = time.time(), False
    while lua('return tostring(MPCoreNetwork.isLoggedIn())') != 'true':
        if not running(game):
            back(user)
            leave('The game was closed.')
        if not told and time.time() - start > LOGIN_S:
            told = True
            print('Log in to BeamMP in the game: More > BeamMP (or Multiplayer). You join by yourself after that.')
            lua("guihooks.trigger('toastrMsg', { type = 'info', title = 'Rod Trip', msg = 'Log in to BeamMP: More > BeamMP. "
                "You join the server by yourself after that.', config = { timeOut = 15000 } }) return 1")
        if time.time() - start > JOIN_S:
            leave('Nobody logged in: join by hand (Direct Connect).')
        time.sleep(3)
    time.sleep(3)
    print('Joining ...')
    keep(user, True, on)
    t = time.time()
    lua(f"MPCoreNetwork.connectToServer('{a.server}', {a.port}, 'Rod Trip', true) return 1")
    said = user / SAID
    if until(300, lambda: said.is_file() and said.stat().st_mtime > t + 2 or not running(game), 2) and running(game):
        print("\nYou're in. Tight lines!\n\nLeave this window open: it turns your other mods on again when you close the game.")
    else:
        print('No word from the server yet: look at the game.')
    while running(game):
        time.sleep(3)
    time.sleep(3)                                       # (its list of mods is written on the way out)
    back(user)
    if launcher and launcher.poll() is None:
        launcher.terminate()
    print('Until next time.')
    time.sleep(4)


if __name__ == '__main__':
    main()
