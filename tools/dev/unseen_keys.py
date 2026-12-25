"""Real keys and mouse buttons for a test game on the desktop nobody sees (unseen.py). SendInput can't reach that desktop, but a key message posted to the game's window does: the game hears it as a key
of the keyboard, through its own bindings and action maps (24 December 2026: U plugged the robot in and out, the left button lifted a can). So it shows what a call of the mod's function
doesn't: that the key reaches it. Moving the mouse isn't tried.
    python tools/dev/unseen_keys.py NAME U              U, tapped, in NAME's slot (slot.py)
    python tools/dev/unseen_keys.py NAME U:1.5 E 27     U held for 1.5 s, then E, then Esc (a letter, a digit, or a key's number: 32 space, 27 Esc, 16 shift)
    python tools/dev/unseen_keys.py NAME LMB:2 RMB      the left button held for 2 s, then a right click, in the middle of the window
    python tools/dev/unseen_keys.py NAME LMB@640,200    a click at that pixel of the window (a page's button)
From Python: press(slot, 0x55, hold=0.12), press(slot, 'LMB', 2, at=(640, 200)). A right click with nothing in the
hands leaves the left button dead there, till the pause menu was open and shut (Esc, Esc). It says no while the player is in that game's window, as slot.py does."""
import ctypes
import pathlib
import sys
import threading
import time
from ctypes import wintypes as w

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import slot as sl  # noqa: E402
import unseen  # noqa: E402

DOWN, UP, MOVE = 0x0100, 0x0101, 0x0200
BUTTONS = {'LMB': (0x0201, 0x0202, 1), 'RMB': (0x0204, 0x0205, 2)}
MIDDLE = 360 << 16 | 640


def _post(pid, messages, out):
    """In a thread of its own: a thread sees the windows of the desktop it sits on."""
    u = ctypes.WinDLL('user32', use_last_error=True)
    u.OpenDesktopW.restype, u.OpenDesktopW.argtypes = w.HANDLE, [w.LPCWSTR, w.DWORD, w.BOOL, w.DWORD]
    u.SetThreadDesktop.argtypes = [w.HANDLE]
    u.PostMessageW.argtypes = [w.HWND, w.UINT, w.WPARAM, w.LPARAM]
    desk = u.OpenDesktopW(unseen.NAME, 0, False, 0x10000000)
    if not desk or not u.SetThreadDesktop(desk):
        out.append(f'no such desktop ({ctypes.get_last_error()}): was the game started unseen?')
        return
    found = []

    def look(h, _):
        q = w.DWORD()
        u.GetWindowThreadProcessId(h, ctypes.byref(q))
        if q.value == pid and u.IsWindowVisible(h):
            found.append(h)
        return True
    u.EnumWindows(ctypes.WINFUNCTYPE(w.BOOL, w.HWND, w.LPARAM)(look), 0)
    if not found:
        out.append('no window of that game there')
        return
    for msg, a, b, wait in messages(u):
        for h in found:
            u.PostMessageW(h, msg, a, b)
        time.sleep(wait)


def press(slot, vk, hold=0.12, at=None):
    """One key (its number) or button ('LMB', 'RMB'; at: x, y in the window, else its middle), down and up. None, or what's wrong."""
    sl.hands_off(slot)
    out = []

    def messages(u):
        if vk in BUTTONS:
            down, up, which = BUTTONS[vk]
            to = int(at[1]) << 16 | int(at[0]) if at else MIDDLE
            return [(MOVE, 0, to, 0.05), (down, which, to, hold), (up, 0, to, 0.05)]
        scan = u.MapVirtualKeyW(vk, 0) << 16
        return [(DOWN, vk, 1 | scan, hold), (UP, vk, 1 | scan | 0xC0000000, 0.05)]
    t = threading.Thread(target=_post, args=(sl.pid(slot), messages, out))
    t.start()
    t.join()
    return out[0] if out else None


def main():
    if len(sys.argv) < 3:
        sys.exit(__doc__)
    slot = sl.mine(sys.argv[1])
    for k in sys.argv[2:]:
        key, _, hold = k.partition(':')
        key, _, at = key.partition('@')
        vk = key if key in BUTTONS else int(key) if key.isdigit() and len(key) > 1 else ord(key.upper())
        wrong = press(slot, vk, float(hold or 0.12), [int(n) for n in at.split(',')] if at else None)
        if wrong:
            sys.exit(wrong)


if __name__ == '__main__':
    main()
