"""Which versions of the stock cars are worth finding, and what on them is: writes tests/versions_stock.lua, what the tests take for a game. (The mod finds them in the player's own game: trip/versions.lua; tools/dev/versions_report.lua runs that on the same
files.)
From the game's own files, read only, no game needed: every version's slots as car_slots.py reads them, the units a player takes off as units.lua finds them (run in LuaJIT), what the game asks
for each. A unit of a version is worth looking for if it's dearer by a third than on the ordinary versions (wrecks.lua's MODELS) and the game lets you put it on one of those.
    python tools/dev/stock_versions.py [--count]        (needs lupa; --count: what differs between versions, unit by unit, and writes nothing)"""
import collections
import colorsys
import pathlib
import re
import sys
import zipfile

from lupa import luajit21

ROOT = pathlib.Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / 'tools/dev'))
import car_slots as cs  # noqa: E402

LUA = ROOT / 'mod/beamng_fishing/lua/ge/extensions'
OUT = ROOT / 'tests/versions_stock.lua'
DEARER = 1.3                # times the ordinary one's price
LEAST = 3                   # such units a version must have
FEW = 1500                  # made at most of a wreck worth telling of (the game's own Population)
STRONG = 1.2                # times the ordinary one's power: a factory's better version ...
SPORT = re.compile(r'sport|_S_|_S$|\bgt|GT|RS|redtail|hawk|snake|special|^150$', re.I)       # ... a sport one by its name; else it's just stronger, and then its works only
WORKS = {'engine', 'gearbox', 'exhaust', 'radiator', 'susp_F', 'susp_R'}
KINDS = {'Rally': 'rally', 'Race': 'race', 'Drift': 'drift', 'Custom': 'custom', 'Factory': 'sport'}
# versions that are a joke, a uniform, a show piece, another body or a film's: not somebody's car that was left in a shed
NOT = re.compile(r'derby|drag|limo|gambl|career|tutorial|guinea|pointless|skid|3wheel|police|polizia|carabin|gendarm|sheriff|interceptor|unmarked|detective|bcpd|excop|taxi|service|autobuggy|crawler|'
                 r'deserttruck|firechief|driving|student|junk|powerglow|turboburger|streetclean|ambul|garage|security|safetycar|parkranger|terrible|awful|horrible|miserable|disappoint|stunned|banger|'
                 r'stabil|donk|chassis|vantastic|itasha|stance|runner$|apm|tricolore|stockcar|gasser|pig_M|rennspecht|delivery|_?ev(_|$)|_E$|_qE$|dually|baja|overland|super$', re.I)
UNITS = ['engine', 'gearbox', 'exhaust', 'radiator', 'susp_F', 'susp_R', 'wheel_FL', 'wheel_FR', 'wheel_RL', 'wheel_RR', 'bonnet', 'boot', 'bumper_F', 'bumper_R', 'seat_FL', 'seat_FR', 'wing_L', 'wing_R']
# the game's words for it, and ours in a note ('the GT exhaust'); none of them: the kind's
WORDS = [('Ultra High Performance', 'racing'), ('High Performance', 'uprated'), ('Heavy Duty', 'heavy duty'), ('Carbon Fiber', 'carbon'), ('GT', 'GT'), ('SS', 'stainless'), ('Race', 'racing'), ('Roadsport', 'roadsport'),
         ('RoadSport', 'roadsport'), ('Rally', 'rally'), ('Off-Road', 'off-road'), ('Custom', 'hand-made'), ('Tuned', 'tuned'), ('Sport', 'sport'), ('Scooped', 'scooped'), ('Vented', 'vented'), ('Turbo', 'turbo'), ('Side', 'side')]
ADJ = {'rally': 'rally', 'race': 'racing', 'drift': 'drift', 'custom': 'tuned', 'sport': 'sport', 'strong': 'stronger', 'turbo': 'turbo', 'offroad': 'off-road'}
NOUN = {'engine': 'engine', 'gearbox': 'transmission', 'exhaust': 'exhaust', 'radiator': 'radiator', 'susp_F': 'front axle', 'susp_R': 'rear axle', 'bonnet': 'hood', 'boot': 'trunk lid', 'bumper_F': 'front bumper',
        'bumper_R': 'rear bumper', 'seat_FL': 'seat', 'seat_FR': 'seat', 'wing_L': 'fender', 'wing_R': 'fender'}


def slots(part):
    """car_slots.slots, for a table that calls its first column 'type' too."""
    out = []
    for key in ('slots', 'slots2'):
        rows = part.get(key)
        if not rows:
            continue
        head = rows[0]
        for r in rows[1:]:
            if not isinstance(r, list) or not r:
                continue
            if key == 'slots':
                out.append((r[0], [r[0]], r[1] if len(r) > 1 else ''))
            else:
                d = dict(zip(head, r))
                name = d.get('name') or d.get('type')
                out.append((name, d.get('allowTypes') or [name], d.get('default') or ''))
    return out


def tree(parts, by, pc, model):
    """A version's parts tree as the game has it (config.partsTree)."""
    chosen = pc.get('parts') or {}

    def walk(name, path, depth):
        out = {}
        for sid, allow, default in slots(parts.get(name) or {}):
            c = chosen.get(sid, default)
            c = c if c in parts else ''
            out[sid] = {'chosenPartName': c, 'path': path + sid + '/', 'may': {k for t in allow for k in by.get(t, [])},
                        'children': walk(c, path + sid + '/', depth + 1) if c and depth < 14 else {}}
        return out
    root = pc.get('mainPartName') or model
    return {'chosenPartName': root, 'path': '/', 'children': walk(root, '/', 0)}


def told(parts, name):
    n = (parts.get(name, {}).get('information') or {}).get('name')
    return n if isinstance(n, str) else ''


def price(parts, node):
    try:
        v = float((parts.get(node['chosenPartName'], {}).get('information') or {}).get('value') or 0)
    except (TypeError, ValueError):
        v = 0
    return v + sum(price(parts, c) for c in node['children'].values())


def flat(node):
    return [node['chosenPartName']] + [x for k in sorted(node['children']) for x in flat(node['children'][k])]


class Garage:
    def __init__(self):
        self.lua = luajit21.LuaRuntime(unpack_returned_tuples=True)
        self.lua.execute(f'package.path = [[{LUA.as_posix()}/?.lua;]] .. package.path')
        self.units = self.lua.eval("require('beamngFishing/trip/units')")
        self.models = [m for m in self.lua.eval("require('beamngFishing/trip/wrecks')")['MODELS'].values()]

    def table(self, node):
        return self.lua.table_from({'chosenPartName': node['chosenPartName'], 'path': node['path'], 'children': self.lua.table_from({k: self.table(c) for k, c in node['children'].items()})})

    def of(self, parts, t, model):
        """{ unit id: { part, all (its whole branch), price, name, may } } of a tree."""
        out = {}
        for uid, u in self.units['list'](self.table(t), model).items():
            n = t
            for s in [x for x in u['path'].split('/') if x]:
                n = n['children'][s]
            if u['part']:
                out[uid] = {'part': u['part'], 'all': tuple(flat(n)), 'price': price(parts, n), 'name': told(parts, u['part']), 'may': n['may']}
        return out


def library():
    """The game's paints by their name and id: (r, g, b)."""
    d = cs.parse(zipfile.ZipFile(cs.G + 'common.zip').read('vehicles/common/paintLibraries/common.paintLibrary.json').decode('utf-8', 'replace'))
    out = {}
    for k, p in d['paints'].items():
        for n in (k, p.get('name')):
            if isinstance(n, str) and p.get('baseColor'):
                out[n.lower()] = tuple(p['baseColor'][:3])
    return out


def word(c, name=''):
    """What one calls a colour, from afar: by its name, if that says it, else by the look of it."""
    for w in ('green', 'blue', 'red', 'white', 'black', 'silver', 'yellow', 'orange', 'grey', 'gray', 'purple', 'brown', 'gold', 'cream', 'pink'):
        if w in str(name).lower():
            return 'gray' if w == 'grey' else w
    h, light, s = colorsys.rgb_to_hls(*[max(0, min(1, x)) ** (1 / 2.2) for x in c])
    if s < 0.13 or light < 0.16 or light > 0.93:
        return 'black' if light < 0.3 else 'gray' if light < 0.72 else 'white'
    h *= 360
    if (h < 45 or h > 345) and light < 0.36 and 15 < h < 45:
        return 'brown'
    if 25 < h < 60 and light > 0.72 and s < 0.6:
        return 'cream'
    return 'red' if h < 14 or h > 340 else 'orange' if h < 40 else 'yellow' if h < 68 else 'green' if h < 170 else 'blue' if h < 262 else 'purple'


def cards(model, lib):
    """What the game says of each version: { name: (Population, Config Type, Power, its three paints or None) }, and its default version."""
    out, default, own, sets = {}, None, dict(lib), {}
    zf = zipfile.ZipFile(cs.G + model + '.zip')
    for n in zf.namelist():
        b = n.split('/')[-1]
        if n.count('/') != 2 or not b.startswith('info') or not b.endswith('.json'):
            continue
        d = cs.parse(zf.read(n).decode('utf-8', 'replace'))
        if b == 'info.json':
            default = d.get('default_pc')
            for k, p in (d.get('paints') or {}).items():
                if isinstance(p, dict) and p.get('baseColor'):
                    own[k.lower()] = tuple(p['baseColor'][:3])
            for s in d.get('multiPaintSetups') or []:
                if isinstance(s, dict):
                    sets[s.get('name')] = s
        else:
            out[b[5:-5]] = d
    for c, d in out.items():
        multi = d.get('defaultMultiPaintSetup') or {}
        multi = multi if isinstance(multi, dict) else sets.get(multi) or {}
        names = [multi.get(f'paint{i}') or d.get(f'defaultPaintName{i}') for i in (1, 2, 3)]
        rgb = [own.get(str(n).lower()) for n in names]
        paint = [x or rgb[0] for x in rgb] if rgb[0] else None
        out[c] = (float(d.get('Population') or 0), d.get('Config Type') or '', float(d.get('Power') or 0), paint and (word(paint[0], names[0]), paint))
    return out, default


def say(name, kind, uid):
    """'the GT exhaust': the game's own word for the part if it has one of WORDS, else the kind's."""
    word = next((ours for theirs, ours in WORDS if re.search(r'\b' + re.escape(theirs) + r'\b', name)), ADJ[kind])
    if uid.startswith('wheel_'):
        return ADJ[kind] + ' wheel'
    return word + ' ' + ('tailgate' if uid == 'boot' and re.search('tailgate|hatch', name) else NOUN[uid])


def versions(g, m, lib, count=None):
    model = m['model']
    parts, pcs = cs.load(model)
    by = collections.defaultdict(list)
    for k, p in parts.items():
        for t in cs.types(p):
            by[t].append(k)
    card, default = cards(model, lib)
    plain = list(m['configs'].values()) if m['configs'] else [default]
    for c in plain:
        if c not in pcs:
            raise SystemExit(f'{model}: no version {c} (wrecks.lua)')
    made = {c: g.of(parts, tree(parts, by, pc, model), model) for c, pc in pcs.items()}
    strong = max(card[c][2] for c in plain if c in card)
    out = []
    for c, us in made.items():
        if c in plain or c not in card:
            continue
        n, kind, hp, paint = card[c]
        special = {}
        for uid in UNITS:
            u, old = us.get(uid), [made[p][uid] for p in plain if uid in made[p]]
            if not u or not old:
                continue
            other = u['all'] not in [o['all'] for o in old]
            dear = other and u['price'] >= DEARER * max(1, max(o['price'] for o in old))
            if count is not None:
                count[uid].append((model, other, dear))
            if dear and any(u['part'] in o['may'] for o in old):
                special[uid] = u
        kind = KINDS.get(kind)
        if NOT.search(c) or not kind or len({k.split('_')[0] for k in special}) < LEAST or (kind == 'sport' and hp < STRONG * strong):
            continue
        if kind == 'sport' and not SPORT.search(c):
            kind, special = 'strong', {k: u for k, u in special.items() if k in WORKS}
            if n > FEW or len(special) < LEAST:
                continue
        if re.search(r'turbo|evolution', c) and kind in ('sport', 'strong'):
            kind = 'turbo'
        if re.search(r'offroad|beast|mighty', c):
            kind = 'offroad'
        design = next((v for k, v in (pcs[c].get('parts') or {}).items() if k.endswith('paint_design')), '')
        stickers = kind in ('rally', 'race') and bool(design) and 'bodycolored' not in design
        out.append((c, kind, int(n), int(hp), paint, stickers, {uid: say(u['name'], kind, uid) for uid, u in special.items()}))
    out.sort(key=lambda v: (-v[2], v[0]))
    return out


def main():
    sys.stdout.reconfigure(encoding='utf-8')
    g, count, lib = Garage(), collections.defaultdict(list), library()
    lines, total = [], 0
    for m in g.models:
        vs = versions(g, m, lib, count)
        total += len(vs)
        lines.append(f"  {m['model']} = {{")
        for c, kind, n, hp, paint, stickers, us in vs:
            body = ', '.join(f"{k} = '{v}'" for k, v in us.items())
            look = ''
            if paint:
                look = f", look = '{paint[0]}', paint = {{ " + ', '.join('{ ' + ', '.join(f'{x:.3g}' for x in p) + ' }' for p in paint[1]) + ' }'
            if stickers:
                look += ', stickers = true'
            lines.append(f"    {{ id = '{c}', kind = '{kind}', n = {n}, hp = {hp}{look},\n      units = {{ {body} }} }},")
        lines.append('  },')
        print(f"{m['model']:10} {len(vs):3}  " + ' '.join(f'{v[0]}:{v[1]}:{v[2]}' for v in vs))
    if '--count' in sys.argv:
        for uid, l in sorted(count.items(), key=lambda kv: -sum(x[2] for x in kv[1])):
            print(f'{uid:12} on {len(l):4} versions, another one on {100 * sum(x[1] for x in l) // len(l):3} %, dearer by a third on {100 * sum(x[2] for x in l) // len(l):3} %, of {len({x[0] for x in l if x[2]})} models')
        return
    OUT.write_text(f'''-- Generated by tools/dev/stock_versions.py from the game's own files, for the tests: change that, never this. The versions of the cars that wrecks are made of (wrecks.lua's MODELS) that somebody was fond of: a factory's sport or
-- turbo, a rally, race, drift or tuned one. n: how many the game says were made; hp; units: what on it is worth looking for: dearer by a third than on the ordinary versions, and it goes on those; in the
-- words a note has for it; look, paint: its colour, in a word and its three paints; stickers: painted for a team.
return {{
  FEW = {FEW},
''' + '\n'.join(lines) + '\n}\n', encoding='utf-8', newline='\n')
    print(total, 'versions ->', OUT)


if __name__ == '__main__':
    main()
