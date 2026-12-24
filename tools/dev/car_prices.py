"""What car parts cost on the road: trip/catalogue.lua run on the game's own files (read only, no game needed).
  python tools/dev/car_prices.py pessima LX_M            ten typical parts: the game's price, ours, sold for, how many fish that is
  python tools/dev/car_prices.py pessima LX_M all        everything that fits
  python tools/dev/car_prices.py pessima LX_M stand      what lies at a market's stand on eight days
Needs lupa (README, tests): run it with the tests' Python."""
import collections
import json
import os
import pathlib
import re
import sys

from lupa import luajit21

ROOT = pathlib.Path(__file__).resolve().parent.parent.parent
sys.path.insert(0, str(ROOT / 'tools/dev'))
import car_slots  # noqa: E402
import two_games  # noqa: E402

EXT = ROOT / 'mod/beamng_fishing/lua/ge/extensions'


def words():
    """The game's own words, in English: { id: text }."""
    out = {}
    for p in pathlib.Path(two_games.game(), 'locales/translations/en-US').glob('*.json'):
        try:
            out.update({k: v for k, v in json.loads(p.read_text(encoding='utf-8')).items() if isinstance(v, str)})
        except ValueError:
            pass
    return out


class Book:
    """A model's parts as jbeam/io gives them to the module."""

    def __init__(self, lua, model):
        self.lua, self.known, self.words = lua, {}, words()
        self.parts, self.pcs = car_slots.load(model)
        self.by = collections.defaultdict(list)
        for k, p in self.parts.items():
            for t in car_slots.types(p):
                self.by[t].append(k)

    def table(self, x):
        if isinstance(x, dict):
            return self.lua.table_from({k: self.table(v) for k, v in x.items()})
        if isinstance(x, list):
            t = self.lua.table()
            for i, v in enumerate(x):
                t[i + 1] = self.table(v)
            return t
        return x

    def slots(self, p):
        out = []
        for key in ('slots', 'slots2'):
            rows = p.get(key) or []
            for r in rows[1:]:
                if not isinstance(r, list):
                    continue
                d = dict(zip(rows[0], r))
                if key == 'slots':
                    d = {'name': r[0], 'allowTypes': [r[0]], 'denyTypes': [], 'default': r[1] if len(r) > 1 else ''}
                out.append({k: d.get(k) for k in ('name', 'allowTypes', 'denyTypes', 'default') if d.get(k) is not None})
        return out

    def part(self, name):
        if name not in self.parts:
            return None
        if name not in self.known:
            p = self.parts[name]
            i = p.get('information') or {}
            self.known[name] = self.table({'information': {k: v for k, v in i.items() if k in ('value', 'isAuxiliary')}, 'slots2': self.slots(p),
                                           'nodes': p.get('nodes') or [], 'pressureWheels': p.get('pressureWheels') or []})
        return self.known[name]

    def fits(self, allow, deny):
        deny, out = set(deny or []), []
        for t in allow or []:
            for k in self.by.get(t, []):
                if k not in out and not deny & set(car_slots.types(self.parts[k])):
                    out.append(k)
        return sorted(out)

    def fit(self, slot):
        return self.table(self.fits(list(slot['allowTypes'].values()), list((slot['denyTypes'] or self.lua.table()).values())))

    def say(self, name):
        def tr(x, prefix=''):
            if isinstance(x, dict):
                ctx = {k: tr(v) for k, v in (x.get('ctx') or {}).items()}
                return re.sub(r'\{\{\s*(\w+)[^}]*\}\}', lambda m: str(ctx.get(m[1], '')), self.words.get(x.get('txt'), x.get('txt') or ''))
            return self.words.get(x, self.words.get(prefix + str(x), x))
        return tr((self.parts[name].get('information') or {}).get('name') or name, 'ui.vehicleconfig.information.name.')

    def tree(self, model, config):
        """The car's config.partsTree, as the game has it once it's loaded."""
        chosen = self.pcs[config].get('parts') or {}

        def node(name, path, depth):
            t = {'chosenPartName': name or '', 'path': path, 'children': {}}
            for s in self.slots(self.parts.get(name) or {}) if depth < 16 else []:
                part = chosen.get(s['name'], s.get('default') or '')
                child = node(part if part in self.parts else '', path + s['name'] + '/', depth + 1)
                child['suitablePartNames'] = self.fits(s.get('allowTypes'), s.get('denyTypes'))
                t['children'][s['name']] = child
            return t
        root = self.pcs[config].get('mainPartName') or next((k for k, p in self.parts.items() if 'main' in car_slots.types(p) and k == model), model)
        return self.table(node(root, '/', 0))


def runtime():
    lua = luajit21.LuaRuntime(unpack_returned_tuples=True)
    lua.execute(f"package.path = [[{EXT.as_posix()}/?.lua;{(ROOT / 'tests').as_posix()}/?.lua;]] .. package.path require('stubs')")
    return lua


def catch(lua):
    """What a fish brings on average ($): four hours of the day in a lake, a river, the sea."""
    return lua.execute("""
      local s = require('beamngFishing/species')
      math.randomseed(5)
      local sum, n = 0, 0
      for _, k in ipairs({ 'lake', 'river', 'sea' }) do for _, h in ipairs({ 7, 13, 20, 1 }) do for _ = 1, 5000 do
        sum, n = sum + s.pick({ kind = k, depth = 2.5, hour = h }, math.random).value, n + 1
      end end end
      return sum / n""")


def goods(lua, model, config):
    book = Book(lua, model)
    cat = lua.eval("require('beamngFishing/trip/catalogue')")
    b = lua.table_from({'part': book.part, 'fit': book.fit, 'say': book.say})
    return cat, cat.list(lua.table_from({'tree': book.tree(model, config), 'stock': book.tree(model, config), 'model': model, 'book': b}))


def main():
    sys.stdout.reconfigure(encoding='utf-8')
    model, config, what = sys.argv[1], sys.argv[2], (sys.argv + ['ten'])[3]
    lua = runtime()
    cat, l = goods(lua, model, config)
    l = list(l.values())
    fish, worth = catch(lua), lua.eval("require('beamngFishing/trip/parts').worth")
    if what == 'stand':
        car = lua.table_from({'id': 'a', 'model': model, 'name': 'your ' + model, 'here': True, 'goods': lua.table_from(l)})
        st = lua.table()
        for day in range(1, 9):
            for site in ('m1', 'm2'):
                make = lambda seen: cat.stand(lua.table_from({'seed': 7, 'site': site, 'day': day, 'cars': lua.table_from([car]), 'seen': seen}))  # noqa: B023,E731
                print(day, site, ' | '.join(f"{t['name']} ({t['said']}) ${t['price']}" for t in cat.today(st, site, day, make).values()))
        return
    print(f'{model} {config}: {len(l)} things fit; a fish brings ${fish:.0f} on average')
    shelf = None
    for g in l:
        if g['group'] != shelf:
            shelf = g['group']
            print(f'-- {shelf}')
        print(f"  {g['where']:<16} {str(g['name'])[:52]:<53} {g['kg']:>6} kg  game ${g['value']:>6.0f}  here ${g['price']:>4}  used, 62 % ${cat.price(g['value'], 0.62):>4}"
              f"  sells ${worth(g['value'], 1):>4}  {g['price'] / fish:>4.1f} fish{'  IN IT' if g['on'] else ''}{'  needs ' + g['needs']['name'] if g['needs'] else ''}"
              f"{'  not with your ' + ', '.join(g['also'].values()) if g['also'] else ''}")


if __name__ == '__main__':
    main()
