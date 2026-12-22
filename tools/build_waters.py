"""Builds the table of places to fish round the world, for the fishing events (events.lua, happenings.lua):
    python tools/build_waters.py <folder with allCountries.zip and ne_10m_ocean.zip>
from GeoNames (https://download.geonames.org/export/dump/allCountries.zip, CC BY 4.0) and Natural Earth's 1:10m ocean
(https://naciscdn.org/naturalearth/10m/physical/ne_10m_ocean.zip, public domain). Written to
mod/beamng_fishing/lua/ge/extensions/beamngFishing/waters.tsv, one place a line, sorted from south to north:
    lat*1e4 <tab> lon*1e4 <tab> kind (s: sea, l: lake, r: river) <tab> shore (1: on the shore itself; 0: the water's
    middle, a way in to be found) <tab> name <tab> the town near it
A few places in each CELL-degree cell, the best to reach first: a marina, a landing, a pier, a harbour, a dam, then a
lake; each with a town in reach, so with roads."""
import io
import math
import pathlib
import struct
import sys
import zipfile

ROOT = pathlib.Path(__file__).resolve().parent.parent
OUT = ROOT / 'mod/beamng_fishing/lua/ge/extensions/beamngFishing/waters.tsv'

CELL = 0.5              # deg: the grid the places are thinned on
PER_CELL = 2            # places kept in a cell ...
APART_KM = 10           # ... no closer to each other than this
TOWN_KM = {1: 20, 0: 9}     # km to the nearest town of TOWN_POP or more: a shore place, a lake's middle
TOWN_POP = 1000
SEA_KM = 5              # km from the coast: salt water ...
BAY_KM, BAY_M = 18, 4   # ... or this far up a bay the outline leaves out, as low as the sea (m)
LAKE_KM = 2.5           # km from a lake's point: a landing there is on the lake
# what makes a place to fish from: GeoNames' feature code -> (how good, on the shore?)
CODES = {'S.MAR': (9, 1), 'S.PIER': (8, 1), 'S.LDNG': (6, 1), 'S.WHRF': (6, 1), 'S.JTY': (6, 1), 'S.QUAY': (6, 1),
         'L.PRT': (6, 1), 'H.HBR': (5, 1), 'S.FY': (4, 1), 'T.BCH': (4, 1), 'S.DAM': (3, 1), 'H.RSV': (2.5, 0),
         'H.LK': (2, 0)}
LAKES = {'H.LK', 'H.RSV', 'H.LGN', 'S.DAM'}
BAD = ('historical', 'heliport', 'sewage', 'tailing', 'waste', 'ash pond', 'treatment', 'settling', 'evaporation')


def km(la1, lo1, la2, lo2):
    dy = (la2 - la1) * 111.2
    dx = ((lo2 - lo1 + 180) % 360 - 180) * 111.32 * math.cos(math.radians((la1 + la2) / 2))
    return math.hypot(dx, dy)


class Grid:
    """Points by cell: the nearest within r km."""
    def __init__(self, step):
        self.step, self.cells = step, {}

    def add(self, la, lo, v):
        self.cells.setdefault((int(la // self.step), int(lo // self.step)), []).append((la, lo, v))

    def nearest(self, la, lo, r):
        n = int(r / 111.2 / self.step) + 1
        m = int(r / 111.2 / max(0.1, math.cos(math.radians(la))) / self.step) + 1
        a, b = int(la // self.step), int(lo // self.step)
        best, bd = None, r
        for i in range(a - n, a + n + 1):
            for j in range(b - m, b + m + 1):
                for p in self.cells.get((i, j), ()):
                    d = km(la, lo, p[0], p[1])
                    if d <= bd:
                        best, bd = p, d
        return best, bd


def coast(path):
    """The ocean's outline as points at most ~2 km apart."""
    g = Grid(0.1)
    z = zipfile.ZipFile(path)
    data = z.read(next(n for n in z.namelist() if n.endswith('.shp')))
    at = 100
    while at < len(data):
        n = struct.unpack('>i', data[at + 4:at + 8])[0] * 2
        rec = data[at + 8:at + 8 + n]
        at += 8 + n
        if struct.unpack('<i', rec[:4])[0] != 5:
            continue
        parts, points = struct.unpack('<2i', rec[36:44])
        starts = list(struct.unpack(f'<{parts}i', rec[44:44 + 4 * parts])) + [points]
        xy = struct.unpack(f'<{2 * points}d', rec[44 + 4 * parts:44 + 4 * parts + 16 * points])
        for k in range(parts):
            last = None
            for i in range(starts[k], starts[k + 1]):
                lo, la = xy[2 * i], xy[2 * i + 1]
                if abs(lo) > 179.95 or la < -78:
                    last = None
                    continue
                g.add(la, lo, 1)
                if last:
                    d = km(last[0], last[1], la, lo)
                    for s in range(1, int(d / 2)):
                        t = s * 2 / d
                        g.add(last[0] + (la - last[0]) * t, last[1] + (lo - last[1]) * t, 1)
                last = (la, lo)
    return g


def main(src):
    src = pathlib.Path(src)
    shore = coast(next(src.glob('ne_*.zip')))
    towns, lakes, cands = Grid(0.2), Grid(0.05), []
    with zipfile.ZipFile(src / 'allCountries.zip').open('allCountries.txt') as f:
        for line in io.TextIOWrapper(f, 'utf8'):
            r = line.rstrip('\n').split('\t')
            code, la, lo = r[6] + '.' + r[7], float(r[4]), float(r[5])
            if r[6] == 'P':
                if int(r[14] or 0) >= TOWN_POP and r[7] not in ('PPLX', 'PPLH', 'PPLQ', 'PPLW'):
                    towns.add(la, lo, r[1])
                continue
            if code in LAKES:
                lakes.add(la, lo, 1)
            if code in CODES and abs(la) < 72:
                low = r[1].lower()
                if len(r[1]) > 3 and len(r[1]) <= 40 and not any(b in low for b in BAD) and not any(c.isdigit() for c in low):
                    # (many names in other languages: a place people know)
                    known = len(r[3].split(',')) if r[3] else 0
                    good, on = CODES[code]
                    dem = int(r[16]) if r[16].lstrip('-').isdigit() else 99
                    cands.append((good + min(3, math.log1p(known) * 1.3), la, lo, code, on, r[1], dem))
    print(len(cands), 'candidates')
    cands.sort(key=lambda c: (-c[0], c[1], c[2]))
    cells, kept, near = {}, [], Grid(0.2)
    for good, la, lo, code, on, name, dem in cands:
        cell = (int(la // CELL), int(lo // CELL))
        if cells.get(cell, 0) >= PER_CELL or near.nearest(la, lo, APART_KM)[0]:
            continue
        town, _ = towns.nearest(la, lo, TOWN_KM[on])
        if not town:
            continue
        if code in ('H.LK', 'H.RSV', 'S.DAM'):
            kind = 'l'
        elif shore.nearest(la, lo, BAY_KM if -100 < dem <= BAY_M else SEA_KM)[0]:
            kind = 's'
        else:
            if code == 'T.BCH' or code == 'H.HBR' or code == 'S.MAR':
                kind = 'l'
            else:
                kind = 'l' if lakes.nearest(la, lo, LAKE_KM)[0] else 'r'
        cells[cell] = cells.get(cell, 0) + 1
        near.add(la, lo, 1)
        kept.append((la, lo, kind, on, name.replace('\t', ' '), town[2] if town[2].lower() not in name.lower() else ''))
    kept.sort()
    with open(OUT, 'w', encoding='utf8', newline='\n') as f:
        for la, lo, kind, on, name, town in kept:
            f.write(f'{round(la * 1e4)}\t{round(lo * 1e4)}\t{kind}\t{on}\t{name}\t{town}\n')
    n = {k: sum(1 for e in kept if e[2] == k) for k in 'slr'}
    print(len(kept), 'places,', n, sum(1 for e in kept if e[3]), 'on the shore,', OUT.stat().st_size // 1024, 'KB')
    # how many lie within 200 km of some places over the world
    for what, la, lo in (('I-5, N California', 41.74, -122.63), ('Paris', 48.86, 2.35), ('Kyiv', 50.45, 30.52),
                         ('Odesa', 46.48, 30.73), ('Tokyo', 35.68, 139.76), ('Nairobi', -1.29, 36.82),
                         ('Alice Springs', -23.7, 133.88), ('Novosibirsk', 55.03, 82.92), ('Monument Valley', 36.79, -110.14),
                         ('Sahara, Tamanrasset', 22.79, 5.53), ('Delhi', 28.6, 77.2), ('Manaus', -3.1, -60.02)):
        got = [km(la, lo, e[0], e[1]) for e in kept if abs(e[0] - la) < 2]
        print(f'  {what}: {sum(1 for d in got if d < 200)} within 200 km, {sum(1 for d in got if d < 60)} within 60')


if __name__ == '__main__':
    main(sys.argv[1])
