"""BeamNG's own words in every text a player reads: hood, trunk, windshield, fender, tire, muffler, transmission, gas station; American spelling with them.
  python tools/dev/words.py             changes what's left of the other words (then read the diff: a rubber boot stays a boot, but only if KEEP knows the phrase)
  python tools/dev/words.py --check     only names them, exit code 1 if there are any (tests/run.py asks this too)
  python tools/dev/words.py --game      how often the game itself says each of the two: its translations/en-US (its interface, its cars' names, the names of their parts)
What counts as a text: in Lua and in the .vue files a string with a space or a capital letter in it, or one that's a name, a text, a detail ...; the actions' titles and descriptions; the prose of
README.md and docs/features.md, and the texts for the official repository in docs/publishing.md. What never does: ids and keys ('boot' and 'bonnet' are places and lids in our code, and in what's saved),
paths, patterns, comments, log lines, and what we know the parts of mods' cars by (known.lua)."""
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent.parent
MOD = ROOT / 'mod/beamng_fishing'

# What it is in BeamNG, the longer ones first. (A verb's or a plural's end is taken along: 'tyres' -> 'tires'.)
WORDS = [
    ('boot lid', 'trunk lid'), ('bonnet', 'hood'), ('boot', 'trunk'), ('windscreen', 'windshield'), ('wing', 'fender'), ('silencer', 'muffler'), ('tyre', 'tire'), ('gearbox(?:es)?', 'transmission'),
    ('rear light', 'taillight'), ('wheel cover', 'hubcap'), ('bull bar', 'bullbar'), ('number plate', 'license plate'), ('indicator', 'turn signal'), ('indicates (?=left|right)', 'signals '),
    ('earth wire', 'ground wire'),
    ('petrol station', 'gas station'), ('filling station', 'gas station'), ('petrol pump', 'gas pump'), ('petrol', 'gas'), ('car park', 'parking lot'), ('camp site', 'campsite'), ('lorry', 'truck'),
    ('lorries', 'trucks'), ('motorway', 'highway'), ('saloon', 'sedan'), ('kerb', 'curb'), ('on the verge', 'on the shoulder'), ('spanner', 'wrench'), ('rubbish', 'trash'), ('crisps', 'chips'),
    ('the queue', 'the line'),
    ('colour', 'color'), ('grey', 'gray'), ('metre', 'meter'), ('litre', 'liter'), ('centre', 'center'), ('fibre', 'fiber'), ('catalogue', 'catalog'), ('programme', 'program'), ('aluminium', 'aluminum'),
    ('harbour', 'harbor'), ('neighbour', 'neighbor'), ('favourite', 'favorite'), ('favour', 'favor'), ('flavour', 'flavor'), ('honour', 'honor'), ('labour', 'labor'), ('behaviour', 'behavior'), ('licence', 'license'),
    ('defence', 'defense'), ('mould', 'mold'), ('plough', 'plow'), ('cosy', 'cozy'), ('learnt', 'learned'), ('dreamt', 'dreamed'), ('spoilt', 'spoiled'), ('have burnt', 'have burned'),
    ('burnt out', 'burned out'), ('cancelled', 'canceled'), ('travelled', 'traveled'), ('travelling', 'traveling'), ('traveller', 'traveler'), ('labelled', 'labeled'), ('modelled', 'modeled'),
    ('organis', 'organiz'), ('recognis', 'recogniz'), ('realis(?=e|ing)', 'realiz'), ('synthesis(?=e)', 'synthesiz'), ('customis', 'customiz'), ('normalis', 'normaliz'), ('minimis', 'minimiz'),
    # (round the world, round you; not a round of something)
    (r'(?<!a )(?<!the )round(?= (?:the|you|here|there|them|it)\b)', 'around'),
]
# (with something before it: kilometre, recoloured, fibreglass)
INSIDE = {'colour', 'metre', 'litre', 'fibre', 'honour', 'labour'}
# (nothing after it: a wing, two wings, but no winger)
WHOLE = {'wing', 'boot', 'indicator'}
# Where one of them is another thing: footwear, a computer that starts, what a race car has at its back
KEEP = [r'old boot', r"else\\?'s boots", r'boots(?=, t[yi]res)', r'rubber boots?', r'boot (?:once|up)', r'rear wing', r'Petty Harbour']

# Lua: the names a string is given that make it a text whatever it looks like, the tables whose values are words for a sentence, and what isn't a text though it looks like one
# (not 'over.kind, over.name = 'bonnet', ...': a name is one of a table's own there)
NAMED = re.compile(r'(?<![.\w])(?:name|text|detail|desc|say|short|label|title|why|sub|k|v)\s*=\s*$')
TABLES = {'trip/scraps.lua': ['M.UNIT'], 'trip/versions.lua': ['M.NOUN']}
NOT_TABLES = {'trip/parts.lua': ['M.TELLS']}
NOT_FILES = {'trip/known.lua'}
DOCS = [('README.md', None), ('docs/features.md', None), ('docs/publishing.md', '## The texts')]


def finder():
    parts = []
    for i, (was, _) in enumerate(WORDS):
        before = r'(?<![A-Za-z_])(?:[A-Za-z]*?)' if was in INSIDE else r'(?<![A-Za-z_])'
        after = r's?(?![A-Za-z_])' if was in WHOLE else ''
        parts.append((re.compile(f'({before})({was}){"(" + after + ")" if after else "()"}', re.I), i))
    return parts


FIND = finder()
KEPT = re.compile('|'.join(KEEP), re.I)


def cased(new, was):
    return new.upper() if was.isupper() and len(was) > 1 else new[0].upper() + new[1:] if was[0].isupper() else new


def american(text):
    """The text in BeamNG's words, and what was changed in it: [(was, is)]."""
    kept, done = [], []

    def hide(m):
        kept.append(m[0])
        return f'\x00{len(kept) - 1}\x01'
    out = KEPT.sub(hide, text)
    for rx, i in FIND:
        def put(m, i=i):
            new = cased(WORDS[i][1], m[2])
            if WORDS[i][0].startswith('gearbox') and m[2].lower().endswith('es'):
                new += 's'
            done.append((m[1] + m[2] + m[3], m[1] + new + m[3]))
            return m[1] + new + m[3]
        out = rx.sub(put, out)
    if done:                                             # (an indicator, a turn signal)
        out = re.sub(r'\b([Aa])n (?=turn signal|hood|trunk|tire|gas\b|gray|fender|muffler|license)', r'\1 ', out)
    return re.sub('\x00(\\d+)\x01', lambda m: kept[int(m[1])], out), done


# Where the texts are: (start, end) in a file

def lua_strings(s):
    i, n = 0, len(s)
    while i < n:
        if s.startswith('--', i):
            m = re.match(r'--\[(=*)\[', s[i:])
            if m:
                i = s.find(']' + m[1] + ']', i) + 2 + len(m[1])
            else:
                e = s.find('\n', i)
                i = n if e < 0 else e
            continue
        if s[i] in '"\'':
            j = i + 1
            while s[j] != s[i]:
                j += 2 if s[j] == '\\' else 1
            yield i + 1, j
            i = j + 1
            continue
        i += 1


def reads_like_text(t):
    if re.search(r'^\^|\$$|%[fawlud]\b|%f\[|\[\^?%|^\w+ = ', t) or ('/' in t and ' ' not in t):
        return False
    return ' ' in t or bool(re.match(r'[A-Z]', t))


def table(s, name):
    a = s.find(name + ' = {')
    return (a, s.find('\n\n', a)) if a >= 0 else (0, 0)


def lua(s, key):
    inside = [table(s, t) for t in TABLES.get(key, [])]
    never = [(a, s.find('\n', a)) for a, _ in (table(s, t) for t in NOT_TABLES.get(key, []))]
    for i, j in lua_strings(s):
        before = s[s.rfind('\n', 0, i) + 1:i - 1]
        if any(a <= i < b for a, b in never) or 'log(' in before or re.search(r'(?:\btry\(|:?\b(?:find|g?match|gsub)\()$', before) or before.endswith('[') and s[j + 1:j + 2] == ']':
            continue
        if reads_like_text(s[i:j]) or NAMED.search(before) or before.endswith('= ') and any(a <= i < b for a, b in inside):
            yield i, j


def js_strings(s, a, b):
    for m in re.finditer(r'"((?:[^"\\\n]|\\.)*)"|\'((?:[^\'\\\n]|\\.)*)\'|`((?:[^`\\]|\\.)*)`', s[a:b]):
        k = m.lastindex
        if reads_like_text(m[k]):
            yield a + m.start(k), a + m.end(k)


def vue(s, _):
    blank = lambda m: re.sub(r'[^\n]', '\x00', m[0])  # noqa: E731
    t = re.sub(r'<!--.*?-->|/\*.*?\*/|(?<![:\w])//[^\n]*', blank, s, flags=re.S)
    end = t.find('</template>\n\n<script')
    for m in re.finditer(r'>([^<>]+)(?=<)', t[:end]):
        at = m.start(1)
        for part in re.finditer(r'\{\{.*?\}\}|((?:(?!\{\{)[^\x00])+)', m[1], re.S):
            if part[1]:
                yield at + part.start(), at + part.end()
            else:
                yield from js_strings(t, at + part.start(), at + part.end())
    for m in re.finditer(r'=("[^"]*")', t[:end]):
        for q in re.finditer(r"'([^'\n]*)'|`([^`]*)`", m[1]):
            if reads_like_text(q[q.lastindex]):
                yield m.start(1) + q.start(q.lastindex), m.start(1) + q.end(q.lastindex)
    style = t.find('<style', end)
    yield from js_strings(t, end, style if style > 0 else len(t))


def fields(s, _):
    for m in re.finditer(r'"(?:title|desc|description|label|help|name)"\s*:\s*"((?:[^"\\]|\\.)*)"', s):
        yield m.start(1), m.end(1)


def prose(s, section):
    a, b = 0, len(s)
    if section:
        a = s.find('\n' + section + '\n')
        if a < 0:
            return
        b = s.find('\n## ', a + 5)
    # (code, links' targets and pictures stay; what's to be pasted into the official repository stands in a block of its own there)
    skip = r'\]\([^)]*\)|https?://\S+|<[^>]+>|\[/?[A-Z]+[^\]]*\]' + ('' if section else r'|```.*?```|`[^`\n]*`')
    at, free = a, []
    for m in re.finditer(skip, s[a:b], re.S):
        free.append((at, a + m.start()))
        at = a + m.end()
    for i, j in [*free, (at, b)]:                        # (a line at a time: it's named by its number)
        yield from ((i + m.start(), i + m.end()) for m in re.finditer(r'[^\n]+', s[i:j]))


def files():
    base = MOD / 'lua/ge/extensions/beamngFishing'
    for f in sorted((MOD / 'lua').rglob('*.lua')):
        key = f.relative_to(base).as_posix() if base in f.parents else f.name
        if key not in NOT_FILES:
            yield f, lua, key
    for f in sorted((MOD / 'ui').rglob('*.vue')):
        yield f, vue, None
    for f in [*sorted((MOD / 'lua').rglob('input/actions/*.json')), *sorted((MOD / 'ui').rglob('app.json')), MOD / 'beamngEarth_addon.json']:
        yield f, fields, None
    for name, section in DOCS:
        if (ROOT / name).exists():                       # (the public copy hasn't got all of them)
            yield ROOT / name, prose, section


def left(write=False):
    """What's left of the other words: 'file:line  was -> is  the text'; write: changed."""
    out = []
    for f, spans, key in files():
        s = f.read_bytes().decode('utf-8')
        got, at = [], 0
        for i, j in sorted(set(spans(s, key))):
            if i < at:
                continue
            new, done = american(s[i:j])
            if done:
                line, text = s.count('\n', 0, i) + 1, ' '.join(s[i:j].split())
                out += [f'{f.relative_to(ROOT).as_posix()}:{line}  {was} -> {now}  {text[:110]}' for was, now in done]
            got.append(s[at:i] + new)
            at = j
        if write and got and ''.join(got) + s[at:] != s:
            f.write_bytes((''.join(got) + s[at:]).encode('utf-8'))
    return out


def game():
    sys.path.insert(0, str(ROOT / 'tools/dev'))
    import two_games
    says = []
    for f in pathlib.Path(two_games.game(), 'locales/translations/en-US').glob('*.json'):
        says += re.findall(r'"[^"\n]*"\s*:\s*"((?:[^"\\]|\\.)*)"', f.read_text(encoding='utf-8-sig'))
    count = lambda w: sum(1 for v in says if re.search(r'\b' + w, v, re.I))  # noqa: E731
    print(f'{len(says)} texts of the game')
    for was, now in WORDS:
        a, b = count(was), count(now.strip())
        print(f'{a:5} {was:42} {b:5} {now}' + ('   <- the game says the first more often' if a > b else ''))


def main():
    sys.stdout.reconfigure(encoding='utf-8')
    if '--game' in sys.argv:
        return game()
    check = '--check' in sys.argv
    out = left(write=not check)
    print('\n'.join(out) if out else 'only BeamNG\'s words')
    print(f'{len(out)} {"left" if check else "changed"}')
    return 1 if check and out else 0


if __name__ == '__main__':
    sys.exit(main())
