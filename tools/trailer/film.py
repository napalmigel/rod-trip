"""The trailer's film crew: what every shot's script needs, over the game's MCP server and record.py.
    import film
    film.stage(True)                      every UI app but the mod's hidden (a style of the page's own: no layout is
                                          changed; stage(False), or a UI reload, takes it off)
    film.lua('return 1')                  Lua in the game (an answer, or its error raised)
    film.ui('document.title')             one JS expression in the game's UI (film.fire(js): not waited for)
    with film.take('cast', 12): ...       records CLIPS/cast.mp4 for 12 s, the block run once the picture is coming in
Set FFMPEG and CLIPS first (or the environment's BF_FFMPEG and BF_CLIPS)."""
import contextlib
import os
import pathlib
import subprocess
import sys
import time

HERE = pathlib.Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / 'dev'))
import mcp  # noqa: E402

FFMPEG = os.environ.get('BF_FFMPEG', 'ffmpeg')
CLIPS = pathlib.Path(os.environ.get('BF_CLIPS', HERE / 'out' / 'clips'))

STYLE = ('.ui-apps-overlay .ui-app-host:not(:has(.fh)):not(:has(.ui-app-host .fh)), .app-infobar-wrapper, '
         '.app-pause-button-host, .toast-host, .UI-Flex-Wrapper { display: none !important; }')


def lua(code, timeout=60):
    text = mcp.tool('run_lua', {'code': code})
    if text.startswith('ERROR') or 'attempt to' in text[:300]:
        raise RuntimeError(text)
    return text


def ui(js):
    text = ''
    for _ in range(10):
        text = mcp.tool('ui_eval', {'js': js})
        if 'dispatched' not in text and text != 'undefined':
            return text
        time.sleep(0.5)
    return text


def fire(js):
    """JS started and not waited for. (ui_eval answers a call with the last one's result: that is read off first, or this
    one wouldn't run.)"""
    ui('1')
    mcp.tool('ui_eval', {'js': js})


def stage(on):
    if on:
        return ui("(() => { let s = document.getElementById('bf-stage'); if (!s) { s = document.createElement('style'); "
                  "s.id = 'bf-stage'; document.head.appendChild(s) } s.textContent = `" + STYLE + "`; return 'staged' })()")
    return ui("(() => { const s = document.getElementById('bf-stage'); if (s) s.remove(); return 'struck' })()")


def director():
    return lua((HERE / 'director.lua').read_text(encoding='utf-8'))


def until(code, seconds=30, every=0.25):
    """Waits for the Lua expression to come true; its last answer."""
    t, text = time.time(), ''
    while time.time() - t < seconds:
        text = lua('return tostring(' + code + ')').strip().strip('"')
        if text not in ('false', 'nil', ''):
            return text
        time.sleep(every)
    raise TimeoutError(f'{code}: still {text} after {seconds} s')


@contextlib.contextmanager
def take(name, seconds):
    out = CLIPS / f'{name}.mp4'
    out.parent.mkdir(parents=True, exist_ok=True)
    out.unlink(missing_ok=True)
    p = subprocess.Popen([sys.executable, str(HERE / 'record.py'), str(out), str(seconds), '--ffmpeg', FFMPEG])
    raw = out.with_suffix('.v.mkv')
    raw.unlink(missing_ok=True)
    while not (raw.exists() and raw.stat().st_size > 0):
        if p.poll() is not None:
            raise RuntimeError('the recorder stopped')
        time.sleep(0.05)
    began = time.time()
    print(f'{name}: rolling')
    try:
        yield lambda: time.time() - began               # (about the time in the clip)
    finally:
        p.wait()
        print(f'{name}: {out}')
