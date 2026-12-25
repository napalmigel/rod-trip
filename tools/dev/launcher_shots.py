"""Pictures of the launcher in its states, from a real console window on a desktop that nobody sees (unseen.py), with real keys: they show what
tests/test_launcher.py can't, that it draws well and hears its keys. Its server, its folders and the programs it starts are made up.
    python tools/dev/launcher_shots.py FOLDER [NAME ...]        needs: pip install pillow; dist/RodTripLauncher.exe (launcher/build.cmd)
Each picture is a scene of SCENES: the console's size, what lies on the made-up PC, the keys, and after how many seconds it's taken."""
import ctypes
import pathlib
import subprocess
import sys
import threading
import time
from ctypes import wintypes as w

ROOT = pathlib.Path(__file__).resolve().parents[2]
sys.path[:0] = [str(ROOT / 'tests'), str(ROOT / 'tools' / 'dev')]
import test_launcher as t  # noqa: E402
import unseen  # noqa: E402

unseen.NAME = 'rodtrip-launcher'                # (not the desktop of the test games)
KEYS = {'Up': 0x26, 'Down': 0x28, 'Enter': 0x0D, 'Esc': 0x1B, 'Space': 0x20}
EARTH, MP = 'BeamNG.Earth-1.11.6-beta.exe', 'BeamMP-Launcher.exe'

# name: what is there ('0.4.0': that version of the mod, 'earth', 'mp': the programs, 'dev': a developer's copy, 'chosen', 'both': chosen with
#       both ticked, 'offline', 'damaged', 'slow': the server gives so many MB a second), keys, seconds to wait then, columns
SCENES = {
    'first': ((), [], 1.5, 100),
    'first-80': ((), [], 1.5, 80),
    'readme': (('real',), ['Up', 'Space', 'Up', 'Up', 'Space', 'Down', 'Down', 'Down'], 0.6, 80),
    'choosing': (('0.3.0', 'mp'), ['Up', 'Space', 'Up', 'Space', 'Up', 'Space', 'Down'], 0.6, 100),
    'news': (('0.4.0',), ['Down', 'Enter'], 0.6, 100),
    'countdown': (('0.4.0', 'earth', 'both', 'mp'), [], 0.9, 100),
    'downloading': (('0.3.0', 'slow', 'both', 'mp'), ['Enter'], 7.0, 100),
    'downloading-80': (('0.3.0', 'slow', 'both', 'mp'), ['Enter'], 7.0, 80),
    'started': (('0.3.0', 'earth', 'both', 'mp'), ['Enter'], 3.0, 100),
    'waiting': (('0.3.0', 'locked', 'chosen', 'earth'), ['Enter'], 2.5, 100),
    'error': (('0.3.0', 'damaged', 'chosen', 'earth'), ['Enter'], 2.5, 100),
    'offline': (('0.4.0', 'offline', 'chosen', 'earth', 'known'), ['Enter'], 2.0, 100),
    'developer': (('dev', 'earth'), [], 1.5, 100),
    'locate': (('nouser',), ['Enter'], 0.6, 100),
    'typed': (('nouser',), ['Enter', 'X', '9', 'Enter'], 0.6, 100),
    'back': (('0.3.0', 'slow', 'earth', 'mp'), ['Enter', 'Esc'], 1.5, 100),           # (Esc in a download: the list again)
    'remove': (('0.4.0',), ['Down', 'Down', 'Down', 'Down', 'Enter'], 0.6, 100),
}
MOD_MB, EARTH_MB, MP_MB = 58_467_926, 253_678_032, 8_349_640       # bytes: as big as the real ones


def there(case, what, github):
    """The made-up PC and what GitHub has."""
    notes = (ROOT / 'docs/release-notes/0.4.0-beta.2.md').read_text(encoding='utf-8')
    if 'real' in what:                                              # (the README's: the versions there really are)
        github.publish('0.1.2', t.mod('0.1.2', 30_986_348), title='the perch has its orange fins back')
        github.publish('0.4.0-beta.2', t.mod('0.4.0-beta.2', MOD_MB), beta=True, title='where do you begin?', notes=notes)
        github.publish('1.11.6-beta', bytes(EARTH_MB), whose=t.EARTH, name=EARTH)
        return github.publish('2.8.1', t.mod('2.8.1', MP_MB), whose=t.MP, name=MP)
    old = github.publish('0.3.0', t.mod('0.3.0', MOD_MB), title='smoother')
    new = github.publish('0.4.0', t.mod('0.4.0', MOD_MB), title='where do you begin?', notes=notes, **({'digest': 'sha256:' + '0' * 64} if 'damaged' in what else {}))
    github.publish('0.5.0-beta.1', t.mod('0.5.0-beta.1', MOD_MB), beta=True, title='new things', notes=notes)
    stand_in = case.stand_in(case.dir / 'stand_in.exe').read_bytes()
    github.publish('1.11.6-beta', stand_in + bytes(EARTH_MB - len(stand_in)), whose=t.EARTH, name=EARTH)
    github.publish('2.8.1', t.mod('2.8.1', MP_MB), whose=t.MP, name=MP)
    if '0.3.0' in what or '0.4.0' in what:
        case.zip.write_bytes(old if '0.3.0' in what else new)
    if 'earth' in what:
        (case.home / 'Desktop' / EARTH).write_bytes(stand_in)
    if 'mp' in what:
        case.stand_in(case.home / 'Roaming' / 'BeamMP-Launcher' / MP)
    if 'dev' in what:
        (case.mods / 'unpacked' / 'beamng_fishing').mkdir(parents=True)
    if 'chosen' in what or 'both' in what:
        case.chosen(earth='earth' in what or 'both' in what, beammp='both' in what)
    if 'known' in what:
        case.check()


def picture(keys, wait, out, wrong):
    """In a thread of its own: a thread sees the windows of the desktop it sits on."""
    u, g = ctypes.WinDLL('user32', use_last_error=True), ctypes.WinDLL('gdi32')
    P = ctypes.c_void_p
    for lib, name, back, args in ((u, 'OpenDesktopW', w.HANDLE, [w.LPCWSTR, w.DWORD, w.BOOL, w.DWORD]), (u, 'SetThreadDesktop', w.BOOL, [w.HANDLE]),
                                  (u, 'PostMessageW', w.BOOL, [w.HWND, w.UINT, w.WPARAM, w.LPARAM]), (u, 'GetDC', P, [w.HWND]), (u, 'PrintWindow', w.BOOL, [w.HWND, P, w.UINT]),
                                  (g, 'CreateCompatibleDC', P, [P]), (g, 'CreateCompatibleBitmap', P, [P, ctypes.c_int, ctypes.c_int]), (g, 'SelectObject', P, [P, P]),
                                  (g, 'GetDIBits', ctypes.c_int, [P, P, w.UINT, w.UINT, P, P, w.UINT])):
        getattr(lib, name).restype, getattr(lib, name).argtypes = back, args
    if not u.SetThreadDesktop(u.OpenDesktopW(unseen.NAME, 0, False, 0x10000000)):
        return wrong.append('no such desktop')
    found = []

    def look(h, _):
        name = ctypes.create_unicode_buffer(64)
        u.GetClassNameW(w.HWND(h), name, 64)
        if name.value == 'ConsoleWindowClass' and u.IsWindowVisible(w.HWND(h)):
            found.append(h)
        return True
    end = time.time() + 10
    while not found and time.time() < end:
        u.EnumWindows(ctypes.WINFUNCTYPE(w.BOOL, w.HWND, w.LPARAM)(look), 0)
        time.sleep(0.1)
    if not found:
        return wrong.append('no window')
    h = found[0]
    time.sleep(1.6)
    for k in keys:
        vk = KEYS.get(k) or ord(k)
        u.PostMessageW(h, 0x0100, vk, 1 | u.MapVirtualKeyW(vk, 0) << 16)
        u.PostMessageW(h, 0x0101, vk, 0xC0000001 | u.MapVirtualKeyW(vk, 0) << 16)
        time.sleep(0.15)
    time.sleep(wait)
    from PIL import Image
    r = w.RECT()
    u.GetClientRect(w.HWND(h), ctypes.byref(r))
    dc = u.GetDC(None)
    mem, bmp = g.CreateCompatibleDC(dc), g.CreateCompatibleBitmap(dc, r.right, r.bottom)
    g.SelectObject(mem, bmp)
    if not u.PrintWindow(h, mem, 3):
        return wrong.append('no picture')
    head = (ctypes.c_uint32 * 10)(40, r.right, ctypes.c_uint32(-r.bottom).value, 1 | 32 << 16)
    data = ctypes.create_string_buffer(r.right * r.bottom * 4)
    g.GetDIBits(mem, bmp, 0, r.bottom, data, head, 0)
    Image.frombuffer('RGB', (r.right, r.bottom), data, 'raw', 'BGRX', 0, 1).save(out)
    u.PostMessageW(h, 0x0010, 0, 0)                                 # (WM_CLOSE)


def shoot(name, folder):
    what, keys, wait, columns = SCENES[name]
    case = t.Launcher('test_offline')
    case.setUp()
    held = None
    try:
        case.user = case.dir / 'a made-up PC of a made-up player' / 'BeamNG' / 'BeamNG.drive'      # (a name fit to be seen)
        case.mods = case.user / 'current' / 'mods'
        case.mods.mkdir(parents=True)
        case.zip = case.mods / t.ZIP
        there(case, what, case.github)
        if 'slow' in what:
            case.github.pace = 25_000_000
        if 'offline' in what:
            case.github.close()
        if 'locked' in what:
            held = open(case.zip, 'rb')
        line = [t.EXE, '--api', case.github.url, '--home', case.home] + ([] if 'nouser' in what else ['--mods', case.mods])
        bat = case.dir / 'run.cmd'
        bat.write_text(f'@mode con: cols={columns} lines=28\n@{subprocess.list2cmdline(map(str, line))}\n@pause\n', encoding='mbcs')
        unseen.run([pathlib.Path(r'C:\Windows\System32\conhost.exe'), r'C:\Windows\System32\cmd.exe', '/d', '/c', bat])
        wrong = []
        thread = threading.Thread(target=picture, args=(keys, wait, folder / f'{name}.png', wrong))
        thread.start()
        thread.join()
        print(name, wrong or 'ok')
    finally:
        if held:
            held.close()
        time.sleep(0.5)
        if 'offline' in what:
            case.github = t.Github()
        case.doCleanups()


def main():
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    folder = pathlib.Path(sys.argv[1])
    folder.mkdir(parents=True, exist_ok=True)
    for name in sys.argv[2:] or SCENES:
        shoot(name, folder)


if __name__ == '__main__':
    main()
