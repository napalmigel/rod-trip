"""A program on a desktop of its own in this Windows session: its windows are never on your screen and can't take the focus from what you do. It draws, runs and answers
as ever. Nothing of Windows is changed; the desktop is gone with the last program on it.
Real keys and the real mouse can't reach it: for those start the game where it's seen (slot.py take NAME --seen)."""
import ctypes
import subprocess
from ctypes import wintypes as w

NAME = 'rodtrip'


class Startup(ctypes.Structure):
    _fields_ = [('cb', w.DWORD), ('r1', w.LPWSTR), ('desktop', w.LPWSTR), ('title', w.LPWSTR)] + [(n, w.DWORD) for n in ('x', 'y', 'dx', 'dy', 'cx', 'cy', 'fill', 'flags')] + [
        ('show', w.WORD), ('cb2', w.WORD), ('r2', ctypes.c_void_p), ('stdin', w.HANDLE), ('stdout', w.HANDLE), ('stderr', w.HANDLE)]


class Made(ctypes.Structure):
    _fields_ = [('process', w.HANDLE), ('thread', w.HANDLE), ('pid', w.DWORD), ('tid', w.DWORD)]


def run(args, cwd=None):
    """Its process id."""
    u, k = ctypes.WinDLL('user32', use_last_error=True), ctypes.WinDLL('kernel32', use_last_error=True)
    u.CreateDesktopW.restype = w.HANDLE
    u.CreateDesktopW.argtypes = [w.LPCWSTR, w.LPCWSTR, ctypes.c_void_p, w.DWORD, w.DWORD, ctypes.c_void_p]
    if not u.CreateDesktopW(NAME, None, None, 0, 0x10000000, None):      # (GENERIC_ALL; there already: it's opened)
        raise ctypes.WinError(ctypes.get_last_error())
    si, pi = Startup(), Made()
    si.cb, si.desktop = ctypes.sizeof(si), 'winsta0\\' + NAME
    line = ctypes.create_unicode_buffer(subprocess.list2cmdline([str(a) for a in args]))
    if not k.CreateProcessW(None, line, None, None, False, 0x200, None, str(cwd) if cwd else None, ctypes.byref(si), ctypes.byref(pi)):
        raise ctypes.WinError(ctypes.get_last_error())
    k.CloseHandle(pi.thread)
    k.CloseHandle(pi.process)
    return pi.pid
