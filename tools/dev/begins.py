"""The places "Surprise me" may draw (trip/begins.lua), looked up in BeamNG.Earth's own data, in your slot's game on the planet:
    python tools/dev/begins.py NAME [PLACE ...]        all of them, or these; a line for each, and what's wrong with it
Good is: the place where the list says, petrol and water to fish in within 5 km, and a road out of it by the game's own planner (atlas.ask), twice: three legs or four, the first no
longer than 12 km, none over 17. It asks some 40 s a place, keeps each answer (GAMES/crew/begins.json) and goes on from there the next time; --again asks anew what it knows already.
Nothing is moved, and the mod in that game isn't touched: it can run beside a test. It stops at the first 'hands off'."""
import json
import pathlib
import re
import sys
import tempfile
import time
import unicodedata

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import slot  # noqa: E402
import tidy  # noqa: E402

HERE = pathlib.Path(__file__).resolve().parent
MOD = HERE.parents[1] / 'mod/beamng_fishing/lua/ge/extensions'
OFF_KM, FIRST_KM, LEG_KM = 3, 12, 17
KNOWN = pathlib.Path(slot.GAMES, 'crew', 'begins.json')          # (what was found so far, whichever window asked)


def plain(s):
    return ''.join(c for c in unicodedata.normalize('NFD', s.lower()) if c.isalnum())


def quoted(s):
    """A Lua string, all of it ASCII: on its way into the game a \\u00fc loses its backslash (Füssen was asked for as Fu00fcssen)."""
    return '"' + ''.join(chr(b) if 32 <= b < 127 and b not in (34, 92) else f'\\{b:03d}' for b in s.encode('utf-8')) + '"'


def faults(r):
    out = []
    if r.get('late'):
        out.append(f"{r['late']} questions without an answer")
    # (its status bar's own word for the place, or its search)
    if plain(r['name']) not in plain(r.get('place') or '') and not (r.get('off') is not None and r['off'] <= OFF_KM):
        out.append(f"it says {r.get('place')}; its search: {r.get('found')}, {r.get('off')} km off")
    out += [f'{what}: {r.get(what)}' for what in ('petrol', 'water') if not isinstance(r.get(what), (int, float))]
    roads = r.get('roads') or []
    if not roads:
        out.append('no road')
    for road in roads:
        legs = road.get('legs') or []
        if len(legs) < 3:
            out.append(f"a road of {len(legs)} ({road.get('why')})")
        out += [f"{leg['km']} km to {leg['name']}" for i, leg in enumerate(legs) if leg['km'] > (LEG_KM if i else FIRST_KM)]
    return out


def main():
    sys.stdout.reconfigure(encoding='utf-8')
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    again = '--again' in sys.argv
    name, *only = [a for a in sys.argv[1:] if a != '--again']
    listed = re.findall(r"name = '([^']+)'", (MOD / 'beamngFishing/trip/begins.lua').read_text(encoding='utf-8'))
    known = json.loads(KNOWN.read_text(encoding='utf-8')) if KNOWN.exists() else {}
    todo = [n for n in listed if (n in only if only else again or n not in known or known[n].get('late'))]
    if todo:
        look(name, todo, known)
    rows, bad = [known[n] for n in listed if n in known], 0
    for r in rows:
        f = faults(r)
        bad += bool(f)
        legs = ' / '.join(' '.join(f"{leg['km']}" for leg in road.get('legs') or []) for road in r.get('roads') or [])
        print(f"{'--' if f else 'ok'} {r['name']}, {r['land']}: petrol {r.get('petrol')}, water {r.get('water')} ({r.get('waterName', '')}), {r.get('towns')} towns, it says {r.get('place')}, legs {legs}" + (f"  !! {'; '.join(f)}" if f else ''))
    print(f'{len(rows) - bad} good, {bad} not, {len(listed) - len(rows)} not asked about yet')


def look(name, todo, known):
    names = '{ ' + ', '.join(f'[{quoted(n)}] = true' for n in todo) + ' }'
    report = slot.GAMES / slot.mine(name) / 'current' / 'settings' / 'begins_report.json'

    def keep():
        for r in json.loads(report.read_text(encoding='utf-8')) if report.exists() else []:
            known[r['name']] = r
        KNOWN.write_text(json.dumps(known, ensure_ascii=False, indent=1), encoding='utf-8')

    report.unlink(missing_ok=True)
    source = ', '.join(f"['beamngFishing/trip/{m}'] = {quoted((MOD / f'beamngFishing/trip/{m}.lua').read_text(encoding='utf-8'))}" for m in ('atlas', 'whereto', 'begins'))
    with tempfile.TemporaryDirectory() as d:
        f = pathlib.Path(d, 'begins.lua')
        f.write_text(f"local SOURCE, ONLY = {{ {source} }}, {names}\n" + (HERE / 'begins.lua').read_text(encoding='utf-8'), encoding='utf-8')
        print(tidy.slot('lua', name, str(f)))
    said = ''
    while said != 'done':
        time.sleep(1)
        try:
            now = tidy.slot('lua', name, '-c', 'return begins_check()')
        except SystemExit as e:                                 # (that game was closed, or somebody plays in it: what there is)
            print(f'stopped: {e}')
            break
        if now != said:
            print(now, flush=True)
            keep()
        said = now
    keep()


if __name__ == '__main__':
    main()
