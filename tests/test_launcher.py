"""launcher/ (RodTripLauncher.exe) against a small server of its own and made-up folders: an install, an update, the other two programs, and
everything that can go wrong. It never sees the game, nor the settings of whoever runs this: the whole PC is made up (--home), and the only
programs started are little ones built here. Standard library only; skipped where there's no Windows.
    python -m unittest tests/test_launcher.py -v
It builds dist/RodTripLauncher.exe first if a source is newer. ROD_TRIP_LAUNCHER=path tests the .exe that lies there instead."""
import hashlib
import http.server
import importlib.util
import json
import os
import pathlib
import re
import shutil
import subprocess
import tempfile
import threading
import time
import unittest

ROOT = pathlib.Path(__file__).resolve().parent.parent
SOURCE = ROOT / 'launcher'
EXE = pathlib.Path(os.environ.get('ROD_TRIP_LAUNCHER') or ROOT / 'dist' / 'RodTripLauncher.exe').resolve()
ZIP = 'beamng_fishing.zip'
ODD = "100% G\u00fcnther's [mods] & (\u0416)"         # a folder's name with all that ever broke a program
MOD, EARTH, MP = 'napalmigel/rod-trip', 'TecnaGamer/BeamNG.Earth', 'BeamMP/BeamMP-Launcher'
NO_WINDOW = 0x08000000
VERSION = (SOURCE / 'version.txt').read_text().strip()

# What stands in for the programs that Play starts: it writes down where and how it was started.
STAND_IN = 'using System;using System.IO;[assembly:System.Reflection.AssemblyFileVersion("2.8.1")]class P{static void Main(string[] a){string f=typeof(P).Assembly.Location;' \
           'File.WriteAllText(f+".tmp",Directory.GetCurrentDirectory()+"\\n"+string.Join(" ",a));File.Move(f+".tmp",f+".started");}}'


def setUpModule():
    if os.name != 'nt' or 'ROD_TRIP_LAUNCHER' in os.environ:
        return
    newest = max(p.stat().st_mtime for p in SOURCE.iterdir())
    if not EXE.is_file() or EXE.stat().st_mtime < newest:
        r = subprocess.run(['cmd', '/d', '/c', str(SOURCE / 'build.cmd')], capture_output=True, text=True, creationflags=NO_WINDOW)
        assert r.returncode == 0, r.stdout + r.stderr


def sha(data):
    return hashlib.sha256(data).hexdigest()


def mod(version, size=900_000):
    """Not a zip, but the launcher doesn't look into it: bytes of their own for each version."""
    return (version.encode() * (size // len(version) + 1))[:size]


class Github:
    """The releases, as GitHub's API gives them, and their files. A test bends it by its fields."""

    def __init__(self):
        self.releases, self.files, self.asked = {MOD: [], EARTH: [], MP: []}, {}, []
        self.cuts = []                  # for each answer with a file: the byte of the file at which the line breaks, or None
        self.pace = None                # bytes a second, for the pictures (tools/dev/launcher_shots.py)
        self.status = None              # an answer of its own to the lists: (code, headers)
        me = self

        class Handler(http.server.BaseHTTPRequestHandler):
            def do_GET(self):
                me.asked.append((self.path, self.headers.get('If-None-Match'), self.headers.get('Range'), self.headers.get('User-Agent')))
                if self.path.startswith('/go/'):                    # (as GitHub sends a download on to another address)
                    return self.answer(302, b'', {'Location': me.on + self.path[3:]})
                m = re.match(r'/repos/([\w.-]+/[\w.-]+)/releases(/latest)?(\?.*)?$', self.path)
                if m:
                    return self.releases(me.releases[m[1]], m[2])
                body = me.files.get(self.path)
                if body is None:
                    return self.answer(404, b'', {})
                begin = int((self.headers.get('Range') or 'bytes=0-')[6:-1])
                cut = me.cuts.pop(0) if me.cuts else None
                part = {'Content-Range': f'bytes {begin}-{len(body) - 1}/{len(body)}'} if begin else {}
                return self.answer(206 if begin else 200, body[begin:], part, None if cut is None else max(0, cut - begin))

            def releases(self, those, latest):
                if me.status:
                    return self.answer(me.status[0], b'{}', me.status[1])
                if latest and not those:
                    return self.answer(404, b'{}', {})
                body = json.dumps(those[0] if latest else those).encode('utf-8')
                etag = f'W/"{sha(body)}"'
                if self.headers.get('If-None-Match') == etag:
                    return self.answer(304, b'', {'ETag': etag})
                return self.answer(200, body, {'ETag': etag})

            def answer(self, code, body, headers, cut=None):
                self.send_response(code)
                for k, v in headers.items():
                    self.send_header(k, v)
                self.send_header('Content-Length', str(len(body)))
                self.end_headers()
                body = body[:cut]
                for i in range(0, len(body), 1 << 20):
                    self.wfile.write(body[i:i + (1 << 20)])
                    time.sleep((1 << 20) / me.pace if me.pace else 0)
                self.close_connection = cut is not None

            def log_message(self, *_):
                pass

        self.server = http.server.ThreadingHTTPServer(('127.0.0.1', 0), Handler)
        self.server.daemon_threads = True
        self.server.handle_error = lambda *_: None                  # (the launcher hangs up when it's through)
        threading.Thread(target=self.server.serve_forever, daemon=True).start()
        self.url = self.on = f'http://127.0.0.1:{self.server.server_port}'

    def publish(self, version, data=None, beta=False, title='A title', notes='', whose=MOD, name=ZIP, **asset):
        data = mod(version) if data is None else data
        path = f'/dl/{whose}/v{version}/{name}'
        self.files[path] = data
        a = {'name': name, 'size': len(data), 'digest': 'sha256:' + sha(data), 'browser_download_url': f'{self.url}/go{path}', **asset}
        other = {'name': 'other.txt', 'size': 1, 'digest': None, 'browser_download_url': self.url}
        self.releases[whose].insert(0, {'tag_name': 'v' + version, 'name': f'{version}: {title}', 'prerelease': beta, 'draft': False,
                                        'body': notes, 'assets': [other, a]})
        return data

    def close(self):
        self.server.shutdown()
        self.server.server_close()


@unittest.skipUnless(os.name == 'nt', 'a program for Windows')
class Launcher(unittest.TestCase):
    def setUp(self):
        self.dir = pathlib.Path(tempfile.mkdtemp(prefix='rodtrip-')).resolve()
        self.addCleanup(shutil.rmtree, self.dir, True)
        self.home = self.dir / 'home'
        for folder in ('Local', 'Roaming', 'Desktop', 'Downloads'):
            (self.home / folder).mkdir(parents=True)
        self.own = self.home / 'Local' / 'RodTrip'
        self.user = self.dir / ODD
        self.mods = self.user / 'current' / 'mods'
        self.mods.mkdir(parents=True)
        self.zip = self.mods / ZIP
        self.github = Github()
        self.addCleanup(lambda: self.github.close())
        # neighbours of the player's, which nobody may touch
        self.others = {self.mods / 'db.json': b'{"mods":{}}', self.mods / 'other mod.zip': b'PK', self.mods / 'repo' / 'car.zip': b'PK2'}
        for f, data in self.others.items():
            f.parent.mkdir(exist_ok=True)
            f.write_bytes(data)

    def run_it(self, *args, code=0, mods=True):
        line = [EXE, '--api', self.github.url, '--home', self.home, *args] + (['--mods', self.mods] if mods else [])
        r = subprocess.run([str(a) for a in line], capture_output=True, stdin=subprocess.DEVNULL, timeout=90, creationflags=NO_WINDOW)
        said = r.stdout.decode('utf-8', 'replace')
        self.assertEqual(r.returncode, code, said + r.stderr.decode('utf-8', 'replace'))
        return re.sub(r' +', ' ', said).replace('\r', '')

    def check(self, *args, code=0):
        return self.run_it('--selftest', self.mods, *args, code=code, mods=False)

    def install(self, *args, code=0):
        """The install itself; and whatever comes of it, nothing of anybody else's has changed and nothing is left lying about."""
        said = self.check(*args, code=code)
        self.clean()
        return said

    def clean(self):
        there = {p: p.read_bytes() for p in self.mods.rglob('*') if p.is_file() and p != self.zip}
        self.assertEqual(there, self.others)
        self.assertFalse((self.own / 'old' / ZIP).exists())

    def chosen(self, **settings):
        """As if the player had been through the list."""
        self.own.mkdir(exist_ok=True)
        (self.own / 'settings.json').write_text(json.dumps({'chosen': True, **settings}), encoding='utf-8')

    def remembered(self):
        return json.loads((self.own / 'settings.json').read_text(encoding='utf-8'))

    def ini(self, text):
        f = self.home / 'Local' / 'BeamNG' / 'BeamNG.drive.ini'
        f.parent.mkdir(exist_ok=True)
        f.write_text(text, encoding='utf-8', newline='')

    def stand_in(self, path):
        source = self.dir / 'p.cs'
        source.write_text(STAND_IN)
        path.parent.mkdir(parents=True, exist_ok=True)
        csc = pathlib.Path(os.environ['WINDIR']) / 'Microsoft.NET/Framework64/v4.0.30319/csc.exe'
        subprocess.run([csc, '/nologo', '/target:winexe', f'/out:{path}', source], check=True, capture_output=True, creationflags=NO_WINDOW)
        return path

    def started(self, path):
        """[its folder, its arguments] that a stand-in wrote down."""
        note, end = path.with_name(path.name + '.started'), time.time() + 15
        while not note.exists() and time.time() < end:
            time.sleep(0.1)
        return note.read_text(encoding='utf-8').split('\n')

    # ------------------------------------------------------------------------------------ the mod

    def test_install_and_update(self):
        first = self.github.publish('0.1.2')
        self.assertIn('ok Rod Trip 0.1.2', self.install())
        self.assertEqual(self.zip.read_bytes(), first)
        second = self.github.publish('0.10.0', title='where do you begin?')
        self.github.publish('0.9.0')                                    # (published later, but an older version)
        said = self.install()
        self.assertEqual(self.zip.read_bytes(), second)
        self.assertIn('ok Rod Trip 0.10.0 (was 0.1.2)', said)
        self.assertIn("ok What's new Where do you begin?", said)
        self.github.asked.clear()
        self.assertIn('ok Rod Trip 0.10.0\n', self.install())
        self.assertEqual([a[0] for a in self.github.asked], [f'/repos/{MOD}/releases?per_page=100'])     # (nothing to do: only the list)
        self.assertEqual({a[3] for a in self.github.asked}, {'RodTripLauncher'})

    def test_the_first_time_it_offers_the_one_with_the_road(self):
        """Stable was 0.1.2, just fishing: whoever pressed Play the first time got a mod without what its page shows."""
        self.github.publish('0.1.2')
        beta = self.github.publish('0.4.0-beta.2', beta=True)
        self.install()
        self.assertEqual(self.zip.read_bytes(), beta)

    def test_stable_and_beta(self):
        stable = self.github.publish('0.4.0')
        self.github.publish('0.5.0-alpha.2', beta=True)
        beta = self.github.publish('0.5.0-beta.1', beta=True)
        self.github.publish('0.5.0-alpha.10', beta=True)
        self.install()
        self.assertEqual(self.zip.read_bytes(), stable)
        self.install('--beta')
        self.assertEqual(self.zip.read_bytes(), beta)
        self.install()                                                  # (never back to an older one by itself)
        self.assertEqual(self.zip.read_bytes(), beta)
        final = self.github.publish('0.5.0')
        self.install('--beta')
        self.assertEqual(self.zip.read_bytes(), final)

    def refused(self, why, **asset):
        """An update that must not happen: the old one is there as it was."""
        old = self.github.publish('0.4.0')
        self.zip.write_bytes(old)
        self.github.publish('0.5.0', **asset)
        cuts = list(self.github.cuts)
        self.assertIn(why, self.install(code=1))
        self.assertEqual(self.zip.read_bytes(), old)
        self.zip.unlink()                                               # and with none there, none comes
        self.github.cuts = cuts
        self.assertIn(why, self.install(code=1))
        self.assertFalse(self.zip.exists())

    def test_wrong_hash(self):
        self.refused('Download damaged', digest='sha256:' + '0' * 64)

    def test_no_hash(self):
        self.refused('Release without a checksum', digest=None)

    def test_longer_than_said(self):
        self.refused('Download damaged', size=500_000)

    def test_line_cut_for_good(self):
        self.github.cuts = [400_000] * 5
        self.refused('Connection lost')

    def test_line_cut_once(self):
        self.github.cuts = [400_000]
        new = self.github.publish('0.5.0')
        self.install()
        self.assertEqual(self.zip.read_bytes(), new)
        self.assertRegex(self.github.asked[-1][2], r'^bytes=[1-9]\d*-$')      # (it went on where it stopped)

    def test_disk_full(self):
        self.refused('Disk full', size=15 * 10**12)

    def test_no_other_address(self):
        self.github.on = f'http://localhost:{self.github.server.server_port}'
        self.refused('refused: localhost')

    def test_no_write_access(self):
        self.github.publish('0.4.0')
        everybody = '*S-1-1-0'
        subprocess.run(['icacls', self.mods, '/deny', everybody + ':(WD,AD)'], check=True, capture_output=True)
        try:
            self.assertIn('No write access: ' + str(self.mods), self.check(code=1))
        finally:
            subprocess.run(['icacls', self.mods, '/remove:d', everybody], check=True, capture_output=True)
        self.clean()
        self.assertFalse(self.zip.exists())

    def test_waits_for_the_file(self):
        self.zip.write_bytes(self.github.publish('0.4.0'))
        new = self.github.publish('0.5.0')
        held = open(self.zip, 'rb')
        threading.Timer(3, held.close).start()
        self.assertIn('File in use: ' + ZIP, self.install())
        self.assertEqual(self.zip.read_bytes(), new)

    def test_waits_for_the_game(self):
        game = self.dir / 'RodTripTestGame.exe'                         # (the name it looks for in a trial)
        shutil.copy(pathlib.Path(os.environ['SystemRoot']) / 'System32' / 'PING.EXE', game)
        new = self.github.publish('0.5.0')
        p = subprocess.Popen([game, '-n', '5', '127.0.0.1'], stdout=subprocess.DEVNULL, creationflags=NO_WINDOW)
        said = self.install()
        self.assertIsNotNone(p.poll(), 'the game was still running')
        self.assertIn('Close BeamNG.drive to go on', said)
        self.assertEqual(self.zip.read_bytes(), new)

    def test_second_copy(self):
        self.github.publish('0.5.0')
        (self.mods / 'unpacked' / 'beamng_fishing').mkdir(parents=True)
        self.assertIn("Developer's copy in mods\\unpacked, left as it is", self.check())
        self.assertFalse(self.zip.exists())
        (self.mods / 'unpacked' / 'beamng_fishing').rmdir()
        (self.mods / 'repo' / ZIP).write_bytes(b'PK')
        self.assertIn('left as it is', self.check())
        self.assertFalse(self.zip.exists())

    def test_ended_in_the_middle(self):
        """The last time ended between two steps: a half download lies there, or the old one is only in the launcher's own folder."""
        old = self.github.publish('0.4.0')
        self.github.status = 500, {}
        kept = self.own / 'old' / ZIP
        kept.parent.mkdir(parents=True)
        kept.write_bytes(old)
        (self.mods / 'beamng_fishing.download').write_bytes(b'half')
        self.assertIn('GitHub trouble (500)', self.install())
        self.assertEqual(self.zip.read_bytes(), old)

    # ------------------------------------------------------------------------------------ the other two

    def test_fetches_the_others(self):
        """Ticked in the list and not on this PC: from their makers' release, to where they belong, and then started."""
        self.github.publish('0.5.0')
        exe = self.stand_in(self.dir / 'earth.exe').read_bytes()
        self.github.publish('1.11.6-beta', exe, whose=EARTH, name='BeamNG.Earth-1.11.6-beta.exe')
        mp = self.github.publish('2.8.1', whose=MP, name='BeamMP-Launcher.exe')
        self.github.cuts = [None, 3000]                                 # (the mod whole; BeamNG.Earth's line breaks once)
        said = self.run_it('--keys', 'UpArrow|UpArrow|Spacebar|UpArrow|Enter|DownArrow|DownArrow|DownArrow|Enter')
        self.assertIn('[x] BeamNG.Earth None 1.11.6-beta', said)
        self.assertIn('ok BeamNG.Earth 1.11.6-beta', said)
        self.assertIn('ok BeamMP 2.8.1', said)
        self.assertIn('ok Started BeamNG.Earth, BeamMP', said)
        at = self.own / 'BeamNG.Earth' / 'BeamNG.Earth-1.11.6-beta.exe'
        self.assertEqual(at.read_bytes(), exe)
        self.assertEqual((self.home / 'Roaming' / 'BeamMP-Launcher' / 'BeamMP-Launcher.exe').read_bytes(), mp)
        self.assertEqual(list(self.own.glob('*.part')), [])
        self.assertEqual(self.started(at), [str(at.parent), ''])        # (BeamNG.Earth starts BeamMP itself)
        got = self.remembered()
        self.assertTrue(got['chosen'] and got['earth'] and got['beammp'])

    def test_goes_on_the_next_time(self):
        """240 MB on a slow line: what is there of them stays for the next start."""
        self.zip.write_bytes(self.github.publish('0.5.0'))
        data = self.github.publish('1.11.6-beta', whose=EARTH, name='BeamNG.Earth-1.11.6-beta.exe')
        self.chosen(earth=True)
        self.github.cuts = [300_000] * 4
        self.assertIn('Connection lost', self.run_it(code=1))
        self.assertEqual((self.own / 'BeamNG.Earth 1.11.6-beta.part').stat().st_size, 300_000)
        (self.own / 'BeamNG.Earth 1.11.5-beta.part').write_bytes(b'an older one')
        self.github.cuts, self.github.asked = [], []
        self.check()
        self.assertIn('bytes=300000-', [a[2] for a in self.github.asked])
        self.assertEqual((self.own / 'BeamNG.Earth' / 'BeamNG.Earth-1.11.6-beta.exe').read_bytes(), data)
        self.assertEqual(list(self.own.glob('*.part')), [])

    def test_their_download_damaged(self):
        self.zip.write_bytes(self.github.publish('0.5.0'))
        self.github.publish('2.8.1', whose=MP, name='BeamMP-Launcher.exe', digest='sha256:' + '0' * 64)
        self.chosen(beammp=True)
        self.assertIn('Download damaged', self.run_it(code=1))
        self.assertFalse((self.home / 'Roaming' / 'BeamMP-Launcher').exists())

    def test_uses_what_is_there(self):
        """The player's own copies: found, started, and never touched or asked about."""
        self.zip.write_bytes(self.github.publish('0.5.0'))
        self.github.publish('1.12.0-beta', whose=EARTH, name='BeamNG.Earth-1.12.0-beta.exe')
        earth = self.stand_in(self.home / 'Downloads' / 'BeamNG.Earth-1.10.1-beta.dev.562.exe')
        for name in ('BeamNG.Earth-1.9.1.exe', 'BeamNG.Earth-1.10.1-beta.exe', 'BeamNG.Earth-BeamMP-Server-9.exe'):
            (self.home / 'Desktop' / name).write_bytes(b'')
        self.chosen(earth=True)
        self.assertIn('ok BeamNG.Earth 1.10.1-beta.dev.562', self.run_it())
        self.assertEqual(self.started(earth), [str(earth.parent), '--no-beammp'])       # (not ticked: then BeamNG.Earth is told so)
        self.assertEqual([a[0] for a in self.github.asked], [f'/repos/{MOD}/releases?per_page=100'])
        self.assertFalse((self.own / 'BeamNG.Earth').exists())

    def test_beammp_alone(self):
        self.zip.write_bytes(self.github.publish('0.5.0'))
        exe = self.stand_in(self.home / 'Roaming' / 'BeamMP-Launcher' / 'BeamMP-Launcher.exe')
        self.chosen(beammp=True)
        said = self.run_it()
        self.assertIn('ok BeamMP 2.8.1', said)
        self.assertIn('ok Started BeamMP', said)
        self.assertEqual(self.started(exe), [str(exe.parent), ''])

    def test_play_anyway(self):
        old = self.github.publish('0.4.0')
        self.zip.write_bytes(old)
        self.github.publish('0.5.0', digest='sha256:' + '0' * 64)
        exe = self.stand_in(self.home / 'Desktop' / 'BeamNG.Earth-1.11.0-beta.exe')
        self.chosen(earth=True)
        said = self.run_it('--keys', 'Enter|Enter|P')
        self.assertEqual(said.count('!! Rod Trip Download damaged'), 2)     # (once more on Enter)
        self.assertIn('ok Started BeamNG.Earth', said)
        self.assertEqual(self.started(exe)[0], str(exe.parent))
        self.assertEqual(self.zip.read_bytes(), old)

    def test_an_earth_not_tried_yet(self):
        self.zip.write_bytes(self.github.publish('0.5.0'))
        self.chosen(earth=True)
        (self.home / 'Desktop' / 'BeamNG.Earth-1.11.9-beta.exe').write_bytes(b'')
        self.assertNotIn('was tried with', self.run_it('--dry'))
        (self.home / 'Desktop' / 'BeamNG.Earth-1.12.0-beta.exe').write_bytes(b'')
        said = self.run_it('--dry')
        self.assertIn('1.12.0-beta: Rod Trip was tried with 1.11', said)
        self.assertIn('Would start', said)

    # ------------------------------------------------------------------------------------ the list, the start

    def test_the_game_itself(self):
        self.zip.write_bytes(self.github.publish('0.5.0'))
        self.chosen()
        self.assertIn('BeamNG.drive not found', self.run_it(code=1))
        exe = self.stand_in(self.home / ODD / 'BeamNG.drive.exe')
        self.ini(f'installPath = {exe.parent}\\\n')
        self.assertIn('ok Started BeamNG.drive', self.run_it())
        self.assertEqual(self.started(exe), [str(exe.parent), ''])
        exe = self.stand_in(self.dir / 'elsewhere' / 'BeamNG.drive.exe')
        self.ini(f'installPath = {exe.parent}\n')
        self.assertIn('Would start ' + str(exe), self.run_it())         # (in a trial nothing outside --home is started)

    def test_finds_the_folder(self):
        self.github.publish('0.5.0')
        shutil.rmtree(self.mods)
        self.ini(f'\ufeffversion = 0.41.0.0\r\ninstallPath = \r\nuserFolder = {self.user}\r\n')
        self.run_it('--keys', 'Enter|Escape', mods=False, code=1)       # (1: no game here to start)
        self.assertTrue(self.zip.is_file())
        shutil.rmtree(self.user)
        said = self.run_it(mods=False)                                  # it isn't there any more: the list comes, and says so
        self.assertIn("BeamNG.drive's user folder not found", said)
        self.assertIn('Mods folder Not found', said)
        default = self.home / 'Local' / 'BeamNG' / 'BeamNG.drive' / 'current'
        default.mkdir(parents=True)
        for text in ('userFolder =\n', ''):
            self.ini(text)
            self.run_it('--keys', 'Enter|Escape', mods=False, code=1)
            self.assertTrue((default / 'mods' / ZIP).is_file())
            (default / 'mods' / ZIP).unlink()

    def test_shown_by_the_player(self):
        self.github.publish('0.5.0')
        said = self.run_it('--keys', f'Enter|=C:\\nowhere|Enter|={self.user}|UpArrow|UpArrow|UpArrow|Enter|Escape', mods=False, code=1)
        self.assertIn('None of these: C:\\nowhere', said)
        self.assertTrue(self.zip.is_file())
        self.assertEqual(self.remembered()['modsAt'], str(self.user))
        earth = self.dir / ODD / 'BeamNG.Earth-1.11.3-beta.exe'
        earth.write_bytes(b'')
        self.run_it('--keys', f'C|DownArrow|DownArrow|DownArrow|Enter|={earth}|Escape', mods=False)
        self.assertEqual(self.remembered()['earthAt'], str(earth))
        self.chosen(modsAt=str(self.user), earthAt=str(earth), earth=True)
        self.assertIn('Would start ' + str(earth), self.run_it('--dry', mods=False))

    def test_the_list(self):
        self.zip.write_bytes(self.github.publish('0.4.0', title='stable things'))
        notes = '# Head\n\n![p](x)\n\n## \U0001f30d The planet\n\n- **Begin anywhere** on earth. And more\n  of it.\n\n## Install\n\nPut it'
        self.github.publish('0.5.0-beta.1', beta=True, title='new things', notes=notes)
        said = self.run_it('--dry', '--keys', 'UpArrow|Enter|DownArrow|DownArrow|Enter|Escape|DownArrow|Enter|UpArrow|UpArrow|Enter|Escape', code=1)
        self.assertIn('Rod Trip 0.4.0 0.4.0', said)
        self.assertIn('( ) Stable (x) Beta', said)
        self.assertIn("What's new New things", said)
        self.assertIn('The planet\n - Begin anywhere on earth.\n', said)
        self.assertNotIn('Put it', said)
        self.assertIn('Would open ' + str(self.mods), said)
        self.assertIn('0.4.0, would become 0.5.0-beta.1', said)

    def test_a_beta_put_in_by_hand(self):
        self.github.publish('0.4.0')
        self.zip.write_bytes(self.github.publish('0.5.0-beta.1', beta=True))
        said = self.run_it('--keys', 'Escape')
        self.assertIn('Rod Trip 0.5.0-beta.1 0.5.0-beta.1', said)
        self.assertIn('( ) Stable (x) Beta', said)

    def test_unknown_version(self):
        self.zip.write_bytes(b'somebody made this')
        new = self.github.publish('0.5.0')
        self.chosen()
        self.assertIn('Unknown version', self.run_it(code=1))           # (nobody to ask: left as it is)
        self.run_it('--keys', 'C|Enter|Enter', code=1)                  # (asked, and kept)
        self.assertEqual(self.zip.read_bytes(), b'somebody made this')
        self.run_it('--keys', 'C|Enter|R', code=1)
        self.assertEqual(self.zip.read_bytes(), new)

    def test_back_to_stable(self):
        stable = self.github.publish('0.4.0')
        beta = self.github.publish('0.5.0-beta.1', beta=True)
        self.zip.write_bytes(beta)
        self.chosen(beta=True)
        self.assertIn('0.5.0-beta.1 is newer: its saves may not load in 0.4.0', self.run_it('--keys', 'C|UpArrow|Enter|DownArrow|Enter|Enter', code=1))
        self.assertEqual(self.zip.read_bytes(), beta)
        self.chosen(beta=True)
        self.run_it('--keys', 'C|UpArrow|Enter|DownArrow|Enter|B', code=1)
        self.assertEqual(self.zip.read_bytes(), stable)

    def test_remove(self):
        self.zip.write_bytes(self.github.publish('0.4.0'))
        self.chosen()
        self.run_it('--keys', 'C|DownArrow|DownArrow|DownArrow|DownArrow|Enter|Escape')
        self.assertTrue(self.zip.exists())
        self.assertIn('Removed', self.run_it('--keys', 'C|DownArrow|DownArrow|DownArrow|DownArrow|Enter|R'))
        self.assertFalse(self.zip.exists())
        self.assertFalse(self.remembered()['chosen'])                   # (or the next double-click would put it back)
        self.clean()

    def test_offline(self):
        self.zip.write_bytes(self.github.publish('0.4.0'))
        exe = self.stand_in(self.home / 'Desktop' / 'BeamNG.Earth-1.11.0-beta.exe')
        self.chosen(earth=True)
        self.install()                                                  # (the list is known from then on)
        self.github.close()
        self.assertIn('0.4.0 (No connection to GitHub)', self.run_it())
        self.assertEqual(self.started(exe)[0], str(exe.parent))
        self.zip.unlink()
        self.assertIn('No connection to GitHub', self.run_it(code=1))
        self.github = Github()

    def test_asks_github_only_for_news(self):
        self.github.publish('0.4.0')
        self.install()
        self.github.asked.clear()
        self.assertIn('ok Rod Trip 0.4.0', self.install())
        self.assertRegex(self.github.asked[0][1], '^W/"')
        self.github.status = 403, {'X-RateLimit-Remaining': '0', 'X-RateLimit-Reset': str(int(time.time()) + 600)}
        self.assertIn("GitHub's hourly limit", self.install())

    def test_dry_changes_nothing(self):
        self.github.publish('0.5.0')
        self.github.publish('1.11.6-beta', whose=EARTH, name='BeamNG.Earth-1.11.6-beta.exe')
        self.chosen(earth=True)
        before = sorted(self.dir.rglob('*'))
        said = self.run_it('--dry', code=1)
        self.assertIn('Rod Trip None, would become 0.5.0', said)
        self.assertIn('BeamNG.Earth None, would become 1.11.6-beta', said)
        self.assertEqual(sorted(self.dir.rglob('*')), before)

    def test_newer_launcher(self):
        self.zip.write_bytes(self.github.publish('0.5.0'))
        self.github.releases[MOD][0]['assets'].append({'name': 'RodTripLauncher.exe', 'digest': 'sha256:' + '1' * 64})
        there = f'/{MOD}/v0.5.0/launcher/version.txt'
        self.github.files[there] = VERSION.encode() + b'\n'
        self.assertNotIn('is out', self.install())
        self.github.files[there] = b'99.0.0\n'
        self.assertIn('Launcher 99.0.0 is out: github.com/napalmigel/rod-trip/releases', self.install())
        self.github.releases[MOD][0]['assets'][-1]['digest'] = 'sha256:' + sha(EXE.read_bytes())     # (it's this very one)
        self.assertNotIn('is out', self.install())

    def test_same_source_same_program(self):
        """Two builds are the same, but for the 20 bytes that launcher/verify.py knows about."""
        spec = importlib.util.spec_from_file_location('launcher_verify', SOURCE / 'verify.py')
        check = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(check)
        if EXE != check.BUILT.resolve():
            self.skipTest('another .exe is tested')
        first = EXE.read_bytes()
        subprocess.run(['cmd', '/d', '/c', str(SOURCE / 'build.cmd')], check=True, capture_output=True, creationflags=NO_WINDOW)
        second = EXE.read_bytes()
        self.assertIsNone(check.differ(first, second))
        self.assertIsNotNone(check.differ(first, second[:9000] + bytes([second[9000] ^ 1]) + second[9001:]))

    def test_wrong_arguments(self):
        for args in (['--mod', 'x'], ['--selftest'], ['x']):
            self.assertEqual(subprocess.run([EXE, *args], capture_output=True, creationflags=NO_WINDOW).returncode, 2)


class Source(unittest.TestCase):
    """What whoever reads the source may count on."""

    def test_addresses(self):
        text = '\n'.join(p.read_text(encoding='utf-8') for p in SOURCE.glob('*.cs'))
        self.assertEqual(set(re.findall(r'https?://([\w.-]+)', text)), {'api.github.com', 'raw.githubusercontent.com'})

    def test_plain_letters(self):
        for p in SOURCE.glob('*.cs'):
            self.assertTrue(p.read_bytes().isascii(), f'{p.name}: only letters that an old console shows')

    def test_version(self):
        self.assertRegex(VERSION, r'^\d+\.\d+\.\d+$')


if __name__ == '__main__':
    unittest.main()
