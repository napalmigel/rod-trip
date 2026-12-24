"""Another copy (or two) of the game on this PC, for tests with more than one player: each with a user folder of its own, so
your save, settings and mods aren't touched, small windows, low graphics, and the game's MCP server on a port of its own.
    python tools/dev/two_games.py start FOLDER a b [--level small_island]     FOLDER/a on port 29301, FOLDER/b on 29302
    python tools/dev/two_games.py stop a b
    python tools/dev/two_games.py sync FOLDER a b                              the mod's changed files into both (then hot_reload.lua)
    BF_MCP=29302 python tools/dev/mcp.py lua some.lua                          talks to the second
Needs about 3 GB of memory each on a small map: close your own game first."""
import argparse
import json
import os
import pathlib
import shutil
import subprocess
import sys
import time

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import mcp  # noqa: E402
import unseen  # noqa: E402

ROOT = pathlib.Path(__file__).resolve().parents[2]
PORTS = {'a': 29301, 'b': 29302, 'c': 29303}
EARTH = {'a': 47613, 'b': 47614, 'c': 47617}         # each game's own BeamNG.Earth world server (docs/engine-notes.md, BeamMP)
# (47615 is taken: every one of its servers opens a feed of its own there)
SETTINGS = {'GraphicFullscreen': False, 'GraphicDisplayModes': 'Window', 'GraphicDisplayResolutions': '1280 720', 'GraphicBorderless': False,
            'GraphicOverallQuality': 'Low', 'GraphicMeshQuality': 'Low', 'GraphicTextureQuality': 'Low', 'GraphicShaderQuality': 'Low',
            'GraphicLightingQuality': 'Low', 'GraphicShadowsQuality': 'Low', 'GraphicPostfxQuality': 'Lowest', 'GraphicDynReflectionEnabled': False,
            'GraphicHDREnabled': False, 'onlineFeatures': 'disable', 'telemetry': 'disable', 'enableMcp': True, 'userLanguage': 'en-US',
            'onboardingPopupShown': True}                # (or the main menu starts its "First Drive" by itself)


def game():
    ini = pathlib.Path(os.environ['LOCALAPPDATA']) / 'BeamNG' / 'BeamNG.drive.ini'
    for line in ini.read_text(encoding='utf-8-sig').splitlines():
        k, _, v = line.partition('=')
        if k.strip() == 'installPath':
            return pathlib.Path(v.strip())
    sys.exit('the game was not found')


def lua(name, code):
    mcp.URL = f'http://127.0.0.1:{PORTS[name]}/mcp'
    return mcp.tool('run_lua', {'code': code})


def until(name, code, want, seconds):
    end = time.time() + seconds
    while time.time() < end:
        try:
            if want in lua(name, code):
                return True
        except OSError:
            pass
        time.sleep(2)
    return False


def sync(cur):
    """The mod as it is now, copied in (never linked: the game tidies its folders, and would do so in the repository)."""
    src, dst, n = ROOT / 'mod' / 'beamng_fishing', cur / 'mods' / 'unpacked' / 'beamng_fishing', 0
    for f in src.rglob('*'):
        to = dst / f.relative_to(src)
        if f.is_file() and not (to.exists() and to.stat().st_size == f.stat().st_size and to.stat().st_mtime >= f.stat().st_mtime):
            to.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(f, to)
            n += 1
    print(f'{n} files of the mod copied')


def ours_on(cur):
    """The mod on again, the server's copy gone: a game closed while on a BeamMP server leaves it off, as every mod."""
    (cur / 'mods' / 'multiplayer' / 'beamng_fishing.zip').unlink(missing_ok=True)
    db = cur / 'mods' / 'db.json'
    if db.exists():
        d = json.loads(db.read_text(encoding='utf-8'))
        m = d.get('mods', {}).get('beamng_fishing')
        if m and (not m.get('active') or 'multiplayer' in m.get('dirname', '')):
            del d['mods']['beamng_fishing']              # (found again on the start, and on)
            db.write_text(json.dumps(d, indent=2), encoding='utf-8')


UNSEEN = False                         # started where nobody sees it, nor loses the focus to it (unseen.py)


def run(base, name):
    exe = game() / 'Bin64' / 'BeamNG.drive.x64.exe'
    args = [str(exe), '-nosteam', '-userpath', str(base), '-enablemcp', '-mcpport', str(PORTS[name]), '-bngeport', str(EARTH[name])]
    if UNSEEN:
        unseen.run(args, game())
    else:
        subprocess.Popen(args, cwd=game())
    if not until(name, 'return freeroam_freeroam and "up" or "no"', 'up', 240):
        sys.exit(f'{name} did not come up')
    time.sleep(4)


def stop(name):
    try:
        lua(name, 'core_jobsystem.create(function(job) job.sleep(0.3) shutdown(0) end) return 1')
        for _ in range(40):
            time.sleep(1)
            lua(name, 'return 1')
    except OSError:
        time.sleep(3)


def start(folder, name, level):
    base = (pathlib.Path(folder) / name).resolve()
    cur = base / 'current'
    (cur / 'settings').mkdir(parents=True, exist_ok=True)
    f = cur / 'settings' / 'settings.json'
    if not f.exists():
        f.write_text(json.dumps(SETTINGS, indent=1), encoding='utf-8')
    else:
        d = json.loads(f.read_text(encoding='utf-8'))
        if d.get('onboardingPopupShown') is not True:
            f.write_text(json.dumps({**d, 'onboardingPopupShown': True}, indent=1), encoding='utf-8')
    if not (cur / 'beamng.log').exists():                # (its first start cleans the folder out, mods too: that one goes by itself)
        run(base, name)
        stop(name)
    sync(cur)
    ours_on(cur)
    run(base, name)
    if 'true' not in lua(name, "return tostring(FS:fileExists('/lua/ge/extensions/beamngFishing/core.lua'))"):
        sys.exit(f'{name}: the mod is not mounted')
    if level:
        lua(name, f"freeroam_freeroam.startFreeroamByName('{level}') return 1")
        if not until(name, 'return tostring(getCurrentLevelIdentifier()) .. tostring(getPlayerVehicle(0) ~= nil)', level + 'true', 300):
            sys.exit(f'{name}: the level did not load')
        time.sleep(3)
        lua(name, "guihooks.trigger('MenuHide', false) guihooks.trigger('ChangeState', {state='play'}) return 1")
    print(f'{name} is up on port {PORTS[name]}')


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('do', choices=['start', 'stop', 'sync'])
    ap.add_argument('names', nargs='+')
    ap.add_argument('--level', default='small_island')
    ap.add_argument('--unseen', action='store_true')
    a = ap.parse_args()
    global UNSEEN
    UNSEEN = a.unseen
    if a.do == 'start':
        for n in a.names[1:]:
            start(a.names[0], n, a.level)
    elif a.do == 'sync':
        for n in a.names[1:]:
            sync(pathlib.Path(a.names[0]) / n / 'current')
    else:
        for n in a.names:
            stop(n)


if __name__ == '__main__':
    main()
