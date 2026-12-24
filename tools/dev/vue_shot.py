"""A screen of ours drawn without the game: a .vue file with one lot of its data, in Edge without a window, as a picture. For the looks only; whether it opens and answers in the game is
seen in the game.
  python tools/dev/vue_shot.py mod/.../Book.vue data.json out.png [1920x1080]
data.json: { "<event>": <its data>, ... } (what guihooks.trigger would send), optional "click": ["<css selector>", ...] (clicked in turn before the picture),
  "drag": [["<selector>", "<selector>"], ...] (from the middle of the one to the middle of the other), "said": true (what the screen told the game is written over the picture)
Vue is the game's own copy (ui/lib/ext/vue3); pictures under /ui/ come from the mod, those under /vehicles/ out of the game's archives. Edge gets a profile folder of its own."""
import json
import os
import pathlib
import re
import subprocess
import sys
import tempfile
import zipfile

ROOT = pathlib.Path(__file__).resolve().parent.parent.parent
sys.path.insert(0, str(ROOT / 'tools/dev'))
import two_games  # noqa: E402

EDGE = [pathlib.Path(p, 'Microsoft/Edge/Application/msedge.exe') for p in (os.environ.get('ProgramFiles(x86)', ''), os.environ.get('ProgramFiles', ''))]


def local(url, out):
    """A game address as a file beside the page."""
    path = url.lstrip('/')
    to = out / path
    if not to.exists():
        to.parent.mkdir(parents=True, exist_ok=True)
        mod = ROOT / 'mod/beamng_fishing' / path
        if mod.exists():
            to.write_bytes(mod.read_bytes())
        elif path.startswith('vehicles/'):
            with zipfile.ZipFile(f"{two_games.game()}/content/vehicles/{path.split('/')[1]}.zip") as z:
                to.write_bytes(z.read(path))
    return path


def css(text):
    """Our scss is plain nesting and $names: the names are put in, the browser does the nesting."""
    names = dict(re.findall(r'^\$([\w-]+):\s*(.+?);', text, re.M))
    text = re.sub(r'^\$[\w-]+:.*$', '', text, flags=re.M)
    for _ in range(4):
        text = re.sub(r'\$([\w-]+)', lambda m: names.get(m[1], m[0]), text)
    held = dict(re.findall(r'^(%[\w-]+) \{(.*?)\}$', text, re.M))       # (%plate { ... } on a line of its own: put in where it's extended)
    text = re.sub(r'^%[\w-]+ \{.*?\}$', '', text, flags=re.M)
    text = re.sub(r'@extend (%[\w-]+);', lambda m: held.get(m[1], ''), text)
    text = re.sub(r'(\d+) \* (\d+)px(?: \+ (\d+)px)?', lambda m: f'{int(m[1]) * int(m[2]) + int(m[3] or 0)}px', text)      # (13 * $cell + 38px)
    return re.sub(r'^\s*//.*$', '', text, flags=re.M)


def page(vue, data, out):
    src = vue.read_text(encoding='utf-8')
    template = re.search(r'<template>\n(.*)\n</template>', src, re.S)[1]
    script = re.search(r'<script setup>(.*?)</script>', src, re.S)[1]
    style = css(re.search(r'<style[^>]*>(.*?)</style>', src, re.S)[1])
    script = re.sub(r'^import .*$', '', script, flags=re.M)
    names = re.findall(r'^(?:const|let|function|async function) (\w+)', script, re.M)
    whole = json.dumps(data)
    for url in set(re.findall(r'/(?:ui|vehicles)/[\w./-]+\.(?:webp|png|jpg|svg)', style + template + whole)):
        local(url, out)
    fix = lambda s: re.sub(r'(["\'(])/(ui|vehicles)/', r'\1\2/', s)  # noqa: E731
    lib = pathlib.Path(two_games.game(), 'ui/lib/ext/vue3/vue.global.js')
    (out / 'vue.js').write_bytes(lib.read_bytes())
    fonts = ''
    for f in pathlib.Path(two_games.game(), 'ui').rglob('*verpass*'):
        if f.suffix in ('.woff2', '.woff', '.ttf') and 'ono' not in f.name:
            (out / f.name).write_bytes(f.read_bytes())
            weight = '100 900' if 'ariable' in f.name or 'VF' in f.name else {'Bold': '700', 'ExtraBold': '800', 'Black': '900', 'Regular': '400'}.get(f.stem.split('-')[-1])
            if weight:
                fonts += f"@font-face {{ font-family: Overpass; src: url('{f.name}'); font-weight: {weight}; }}\n"
    html = f"""<!doctype html><meta charset="utf-8"><style>{fonts}
:root {{ --fnt-defs: 'Noto Sans', 'Segoe UI', sans-serif; --bng-orange-500: #ff6600; --bng-orange-b400: #ff6600; --bng-off-white: #eee; --bng-off-white-rgb: 238, 238, 238;
  --bng-off-black: #0f0f0f; --bng-off-black-rgb: 15, 15, 15; --bng-corners-1: 0.25rem; --bng-corners-2: 0.5rem; }}
html, body {{ margin: 0; height: 100%; background: {data.get('back') or 'linear-gradient(#8fa7b8, #b7b49a 55%, #5d6146 56%, #4a4c36)'}; overflow: hidden; }}
{fix(style)}</style><div id="app"></div><script src="vue.js"></script><script>
const heard = {{}}
const {{ ref, computed, onMounted, onUnmounted, watch, nextTick }} = Vue
const icons = new Proxy({{}}, {{ get: (_, k) => String(k) }})
const useEvents = () => ({{ on: (n, f) => {{ heard[n] = f }} }})
const told = []
window.bngApi = {{ engineLua: c => told.push(c) }}
const app = Vue.createApp({{ template: {json.dumps(fix(template)).replace('</', '<' + chr(92) + '/')}, setup() {{ {fix(script).replace('</', '<' + chr(92) + '/')}
  return {{ {', '.join(names + ['icons'])} }} }} }})
app.config.errorHandler = e => {{ document.title = 'ERROR ' + e; document.body.append('ERROR ' + e) }}
app.component('BngIcon', {{ template: '<i style="display:inline-block;width:.8em;height:.8em;border:1.5px solid currentColor;border-radius:3px"></i>' }})
app.component('BngBinding', {{ template: '<kbd>?</kbd>' }})
app.mount('#app')
const data = {fix(whole)}
for (const [k, v] of Object.entries(data)) if (heard[k]) heard[k](v)
Vue.nextTick(async () => {{ for (const s of data.click || []) {{ const e = document.querySelector(s); if (e) e.click(); await Vue.nextTick() }}
  for (const [a, b] of data.drag || []) {{
    const mid = s => {{ const e = document.querySelector(s), r = e.getBoundingClientRect(); return [e, r.x + r.width / 2, r.y + r.height / 2] }}
    const [e, x, y] = mid(a), [, u, w] = mid(b), ev = (n, x, y) => new PointerEvent(n, {{ bubbles: true, cancelable: true, button: 0, clientX: x, clientY: y }})
    e.dispatchEvent(ev('pointerdown', x, y)); await Vue.nextTick()
    for (const k of [0.3, 0.7, 1]) {{ window.dispatchEvent(ev('pointermove', x + (u - x) * k, y + (w - y) * k)); await Vue.nextTick() }}
    if (!data.hold) window.dispatchEvent(ev('pointerup', u, w)); await Vue.nextTick() }}
  if (data.said) {{ const d = document.createElement('pre'); d.style = 'position:fixed;left:0;bottom:0;background:#000;color:#fff;font:18px monospace;padding:10px;z-index:99;margin:0'; d.textContent = told.slice(-4).join(' | '); document.body.append(d) }} }})
</script>"""
    (out / 'page.html').write_text(html, encoding='utf-8')
    return out / 'page.html'


def main():
    vue, data, to = pathlib.Path(sys.argv[1]), json.loads(pathlib.Path(sys.argv[2]).read_text(encoding='utf-8')), pathlib.Path(sys.argv[3]).resolve()
    size = (sys.argv + ['1920x1080'])[4] if len(sys.argv) > 4 else '1920x1080'
    edge = next(p for p in EDGE if p.exists())
    with tempfile.TemporaryDirectory(ignore_cleanup_errors=True) as tmp:
        out = pathlib.Path(tmp)
        html = page(vue, data, out)
        subprocess.run([str(edge), '--headless=new', '--disable-gpu', '--hide-scrollbars', '--no-first-run', '--allow-file-access-from-files', f'--user-data-dir={out / "edge"}',
                        f'--window-size={size.replace("x", ",")}', '--virtual-time-budget=3000', f'--screenshot={to}', html.as_uri()], check=True, capture_output=True, timeout=90)
    print(to, to.stat().st_size // 1024, 'KB')


if __name__ == '__main__':
    main()
