"""The page "Where do you begin?" played through on the planet, with real mouse clicks on the page's own buttons (unseen_keys.py):
    python begin_play.py STEP [STEP ...]          RT_NAME=NAME if you aren't Workshop; slot.py take NAME --level beamng_earth --ask first
Steps, in an order that makes sense:
  see             what's on the screen now, and a picture
  new             from the first window (or the welcome back) to the page: a new road, Fair
  back            the map and back again without a Go, by Esc: the page must be there again, no road begun
  map LAT LON     the map, moved there, a real right click in its middle, Teleport here
  surprise [NAME] Another, then Begin; till NAME comes up, if one is given (a place that planet knows already)
  here            Begin, where you stand
  anyway, town    the two answers of the question for a poor place
  wait            till the road is on, the page is up again or 200 s are over; says which, and how long it took
  over            the phone's Start over
Each step prints what the mod says afterwards; pictures go into --to DIR (else the scratch folder it's run in)."""
import json
import os
import pathlib
import subprocess
import sys
import time

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parents[1]))
import mcp  # noqa: E402
import slot as sl  # noqa: E402
import two_games as tg  # noqa: E402
import unseen_keys  # noqa: E402

sys.stdout.reconfigure(encoding='utf-8')
NAME = os.environ.get('RT_NAME', 'Workshop')
SLOT = sl.mine(NAME)
sl.hands_off(SLOT)
mcp.URL = f'http://127.0.0.1:{tg.PORTS[SLOT]}/mcp'
STATE = """local C = beamngFishing_core local F, T = C.first, C.trip local r = ui_router and ui_router.getCurrent() or {} local v = F.view() local a = beamngEarth_api
local p = a and a.place() or {} local q = a and a.pose() or {}
return jsonEncode({ page = v.page, word = v.word, draw = v.draw and v.draw.name, here = v.here, ask = v.ask, road = T.active(), blind = T.blind() == true, route = tostring(r.name or r.resolved and r.resolved.name),
  map = beamngEarth_settings and beamngEarth_settings.isMapOpen() == true, ready = a and a.ready(), place = p.place, land = p.country, lat = q.lat, lon = q.lon })"""


def lua(code):
    return mcp.tool('run_lua', {'code': code}).strip()


def state():
    t = lua(STATE)
    d = json.loads(t)
    return json.loads(d) if isinstance(d, str) else d


def js(code):
    """An expression, no 'return' in it: with that word ui_eval takes it for a function's body and answers nothing."""
    for _ in range(10):
        t = mcp.tool('ui_eval', {'js': code})
        if 'dispatched' not in t:
            break
        time.sleep(0.4)
    try:
        d = json.loads(t)
        return json.loads(d) if isinstance(d, str) and d[:1] in ('[', '{') else '' if d == '""' else d
    except json.JSONDecodeError:
        return ''                                      # (nothing there yet)


def button(css, text=None, secs=8):
    """The middle of the first thing under css (with that text on it), clicked with the real left button."""
    end = time.time() + secs
    while True:
        at = js(f"""JSON.stringify([...document.querySelectorAll({json.dumps(css)})].filter(e => {json.dumps(text)} === null || e.textContent.trim().startsWith({json.dumps(text)}))
          .slice(0, 1).map(e => e.getBoundingClientRect()).map(r => [r.left + r.width / 2, r.top + r.height / 2, innerWidth, innerHeight])[0] || '')""")
        if at:
            break
        if time.time() > end:
            sys.exit(f'no {css} {text or ""} on the screen: {state()}')
        time.sleep(0.4)
    x, y, w, h = at
    click('LMB', x * 1280 / w, y * 720 / h)


def click(which, x, y):
    wrong = unseen_keys.press(SLOT, which, 0.08, at=(x, y))
    if wrong:
        sys.exit(wrong)


def shot(what):
    to = str(DIR / f'begin_{what}.png')
    subprocess.run([sys.executable, sl.__file__, 'shot', NAME, to], check=False)


def until(good, secs):
    t0 = time.time()
    while time.time() - t0 < secs:
        s = state()
        if good(s):
            return s, time.time() - t0
        time.sleep(0.5)
    return None, secs


def say(what, more=''):
    s = state()
    print(f'{what}: {json.dumps({k: v for k, v in s.items() if v not in (None, "")}, ensure_ascii=False)} {more}', flush=True)
    return s


def step(what, args):
    if what == 'see':
        say(what)
        shot('see')
    elif what == 'new':
        s = state()
        if s['page'] == 'back':
            button('.st-lv button', 'Fair')
            time.sleep(1)
            if state()['page'] == 'sure':
                button('.st-both button', 'Delete')
        elif s['route'] != 'play' and not s['page']:
            button('.st-levels button', 'Fair')
        s, t = until(lambda s: s['page'] == 'where', 15)
        say(what, f'{t:.1f} s' if s else 'FAIL: no page')
        until(lambda s: s['here'] and s['here'].get('facts'), 20)
        shot('page')
    elif what == 'back':
        button('.st-three .st-card', 'Pick')
        s, t = until(lambda s: s['map'], 10)
        print('the map', f'after {t:.1f} s' if s else 'FAIL: not open')
        time.sleep(2)
        shot('map')
        unseen_keys.press(SLOT, 27)
        s, t = until(lambda s: s['page'] == 'where' and not s['map'], 10)
        time.sleep(1.5)
        s = say(what, f'{t:.1f} s' if s else 'FAIL')
        print('ok' if s['page'] == 'where' and s['route'] != 'play' and not s['road'] else 'FAIL')
        shot('back')
    elif what == 'map':
        lat, lon = float(args.pop(0)), float(args.pop(0))
        button('.st-three .st-card', 'Pick')
        until(lambda s: s['map'], 10)
        time.sleep(2)
        # (as a player types it into the map's own search: 'lat, lon')
        said = js(f"""JSON.stringify([document.querySelector('.search-input')].map(i => (i.focus(), i.value = '{lat}, {lon}', i.dispatchEvent(new Event('input', {{ bubbles: true }})),
          i.dispatchEvent(new KeyboardEvent('keydown', {{ key: 'Enter', bubbles: true }})), i.blur(), i.value)))""")
        print('search:', said)
        time.sleep(4)
        shot('map_there')
        x, y, w, h = js("JSON.stringify([document.querySelector('.map-view').getBoundingClientRect()].map(r => [r.left + r.width / 2, r.top + r.height / 2, innerWidth, innerHeight])[0])")
        click('RMB', x * 1280 / w, y * 720 / h)
        time.sleep(1)
        shot('map_menu')
        print('its menu:', js("JSON.stringify([...document.querySelectorAll('.ctx-item')].map(e => e.textContent.trim()))"))
        button('.ctx-item', 'Teleport')
        time.sleep(1)
        say(what)
    elif what == 'surprise':
        want, n = args.pop(0) if args and args[0][:1].isupper() else None, 0
        while n == 0 or want and state()['draw'] != want and n < 70:
            a, n = state()['draw'], n + 1
            button('.st-both button', 'Another')
            s, _ = until(lambda s: s['draw'] != a, 5)
            if n == 1:
                print('another:', a, '->', s and s['draw'])
        button('.st-both button', 'Begin')
        time.sleep(1)
        say(what)
    elif what == 'here':
        button('.st-three > button.st-card', 'Right here')
        time.sleep(1)
        say(what)
    elif what in ('anyway', 'town'):
        button('.st-both button', 'Begin here' if what == 'anyway' else 'Begin in')
        time.sleep(1)
        say(what)
    elif what == 'wait':
        s, t = until(lambda s: not s['blind'] and (s['road'] or s['page'] in ('where', 'ask')), 200)
        time.sleep(2)
        say(what, f'{t:.0f} s' if s else 'FAIL: nothing in 200 s')
        shot('there')
    elif what == 'over':
        lua("beamngFishing_core.uiTrip('over') return 1")
        until(lambda s: s['page'] == 'where', 10)
        say(what)
    else:
        sys.exit(f'no step {what}')


if len(sys.argv) < 2:
    sys.exit(__doc__)
todo = sys.argv[1:]
DIR = pathlib.Path('.')
if '--to' in todo:
    i = todo.index('--to')
    DIR = pathlib.Path(todo[i + 1])
    del todo[i:i + 2]
while todo:
    step(todo.pop(0), todo)
