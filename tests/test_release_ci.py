"""Public tests for tools/verify.py, tools/ci_release.py, and .github/workflows/*.yml.
Runs with the Python standard library only (python -m unittest discover -s tests -p "test_*.py")."""
import io
import json
import os
import pathlib
import re
import subprocess
import sys
import tempfile
import unittest
import urllib.error
import zipfile

ROOT = pathlib.Path(__file__).resolve().parent.parent
if str(ROOT / 'tools') not in sys.path:
    sys.path.insert(0, str(ROOT / 'tools'))

import build as mod_build  # noqa: E402
import ci_release  # noqa: E402
import verify as zip_verify  # noqa: E402


def _make_sample_tree(base):
    """Create a small, valid Rod Trip layout inside base for fast zip and notes tests."""
    (base / 'NOTICE').write_text('Rod Trip\n', encoding='utf-8', newline='\n')
    (base / 'LICENSE').write_text('All rights reserved.\n', encoding='utf-8', newline='\n')
    lua_dir = base / 'mod' / 'beamng_fishing' / 'lua' / 'ge' / 'extensions' / 'beamngFishing'
    lua_dir.mkdir(parents=True)
    (lua_dir / 'core.lua').write_text('local M = {}\nreturn M\n' * 20, encoding='utf-8', newline='\n')
    bin_dir = base / 'mod' / 'beamng_fishing' / 'art'
    bin_dir.mkdir(parents=True)
    (bin_dir / 'tiny.bin').write_bytes(b'\x00\x01\x02\x03')
    srv_dir = base / 'server' / 'RodTrip'
    srv_dir.mkdir(parents=True)
    (srv_dir / 'main.lua').write_text('print("ok")\n' * 15, encoding='utf-8', newline='\n')
    (base / 'server' / 'README.md').write_text('# Server\n', encoding='utf-8', newline='\n')
    pic_dir = base / 'docs' / 'pictures' / '0.5.0-alpha.1'
    pic_dir.mkdir(parents=True)
    (pic_dir / 'shot.jpg').write_bytes(b'\xff\xd8\xff\xd9')
    notes_dir = base / 'docs' / 'release-notes'
    notes_dir.mkdir(parents=True)
    (notes_dir / '0.5.0-alpha.1.md').write_text(
        '![Shot](https://raw.githubusercontent.com/napalmigel/rod-trip/v0.5.0-alpha.1/docs/pictures/0.5.0-alpha.1/shot.jpg)\n\n'
        '# Fresh waters\n\n'
        'See [0.1.2](https://github.com/napalmigel/rod-trip/releases/tag/v0.1.2).\n',
        encoding='utf-8',
        newline='\n',
    )


def _build_zips_in(base, compresslevel=6):
    """Build client and server zips from base at a given zlib level."""
    dist = base / 'dist'
    dist.mkdir(exist_ok=True)
    mod = base / 'mod' / 'beamng_fishing'
    client = dist / 'beamng_fishing.zip'
    server = dist / 'RodTrip-server.zip'
    date = (2026, 12, 25, 0, 0, 0)
    lic = ('\n\n'.join((base / n).read_text(encoding='utf-8') for n in ('NOTICE', 'LICENSE'))).encode('utf-8')

    def write_entry(z, name, data):
        import zlib
        info = zipfile.ZipInfo(name, date)
        comp = zlib.compressobj(compresslevel, zlib.DEFLATED, -15)
        smaller = len(comp.compress(data) + comp.flush()) < len(data)
        z.writestr(info, data, zipfile.ZIP_DEFLATED if smaller else zipfile.ZIP_STORED, compresslevel)

    with zipfile.ZipFile(client, 'w', zipfile.ZIP_DEFLATED) as z:
        for p in sorted((x for x in mod.rglob('*') if x.is_file()), key=lambda x: x.relative_to(mod).as_posix()):
            write_entry(z, p.relative_to(mod).as_posix(), p.read_bytes())
        write_entry(z, mod_build.LICENCE, lic)

    with zipfile.ZipFile(server, 'w', zipfile.ZIP_DEFLATED) as z:
        for p in sorted((base / 'server' / 'RodTrip').rglob('*.lua')):
            write_entry(z, 'Resources/Server/' + p.relative_to(base / 'server').as_posix(), p.read_bytes())
        z.writestr(zipfile.ZipInfo('Resources/Client/beamng_fishing.zip', date), client.read_bytes(), zipfile.ZIP_STORED)
        write_entry(z, 'RodTrip-README.md', (base / 'server' / 'README.md').read_bytes())
        write_entry(z, 'RodTrip-LICENSE.txt', (base / 'LICENSE').read_bytes())
    return client, server


class FakeResponse:
    def __init__(self, status, body=b'', headers=None):
        self.status = status
        self._body = body if isinstance(body, bytes) else json.dumps(body).encode('utf-8')
        self.headers = headers or {}

    def read(self):
        return self._body

    def __enter__(self):
        return self

    def __exit__(self, *exc):
        return False


class VerifyTests(unittest.TestCase):
    def test_client_and_server_verify_across_different_zlib_levels(self):
        with tempfile.TemporaryDirectory() as td:
            base = pathlib.Path(td)
            _make_sample_tree(base)
            c1, s1 = _build_zips_in(base, compresslevel=1)
            b_c1, b_s1 = c1.read_bytes(), s1.read_bytes()
            c9, s9 = _build_zips_in(base, compresslevel=9)
            self.assertNotEqual(b_c1, c9.read_bytes(), 'different zlib levels should differ in raw zip bytes')
            for path, want_kind in ((c9, 'client'), (s9, 'server')):
                kind, count, wrong = zip_verify.verify_zip(path, root=base)
                self.assertEqual(kind, want_kind)
                self.assertGreater(count, 0)
                self.assertEqual(wrong, [])
            # Also verify the level-1 bytes written back out
            c1_copy = base / 'dist' / 'c1.zip'
            s1_copy = base / 'dist' / 's1.zip'
            c1_copy.write_bytes(b_c1)
            s1_copy.write_bytes(b_s1)
            self.assertEqual(zip_verify.verify_zip(c1_copy, root=base)[2], [])
            self.assertEqual(zip_verify.verify_zip(s1_copy, root=base)[2], [])

    def test_verify_catches_tampered_inner_client_zip(self):
        with tempfile.TemporaryDirectory() as td:
            base = pathlib.Path(td)
            _make_sample_tree(base)
            client, server = _build_zips_in(base)
            # Tamper with a file inside the nested client zip in RodTrip-server.zip
            tampered_inner = io.BytesIO()
            with zipfile.ZipFile(client) as src, zipfile.ZipFile(tampered_inner, 'w') as dst:
                for info in src.infolist():
                    data = b'-- tampered\n' if info.filename.endswith('core.lua') else src.read(info)
                    dst.writestr(info, data)
            tampered_server = base / 'dist' / 'bad_server.zip'
            with zipfile.ZipFile(server) as src, zipfile.ZipFile(tampered_server, 'w') as dst:
                for info in src.infolist():
                    data = tampered_inner.getvalue() if info.filename == zip_verify.SERVER_CLIENT else src.read(info)
                    dst.writestr(info, data)
            kind, _, wrong = zip_verify.verify_zip(tampered_server, root=base)
            self.assertEqual(kind, 'server')
            self.assertTrue(any('differs:' in w and 'core.lua' in w for w in wrong), wrong)

    def test_verify_catches_extra_and_missing_files(self):
        with tempfile.TemporaryDirectory() as td:
            base = pathlib.Path(td)
            _make_sample_tree(base)
            client, _ = _build_zips_in(base)
            bad = base / 'dist' / 'bad.zip'
            with zipfile.ZipFile(client) as src, zipfile.ZipFile(bad, 'w') as dst:
                for info in src.infolist():
                    if not info.filename.endswith('tiny.bin'):
                        dst.writestr(info, src.read(info))
                dst.writestr('extra.txt', b'surprise')
            _, _, wrong = zip_verify.verify_zip(bad, root=base)
            self.assertTrue(any('not in the source: extra.txt' in w for w in wrong), wrong)
            self.assertTrue(any('missing from the zip: art/tiny.bin' in w for w in wrong), wrong)


class NotesAndTagTests(unittest.TestCase):
    def test_tag_and_prerelease_rules(self):
        self.assertEqual(ci_release.parse_tag('v0.4.0'), '0.4.0')
        self.assertEqual(ci_release.parse_tag('v0.4.0-alpha.1'), '0.4.0-alpha.1')
        self.assertFalse(ci_release.is_prerelease('0.4.0'))
        self.assertTrue(ci_release.is_prerelease('0.4.0-alpha.1'))
        self.assertTrue(ci_release.is_prerelease('1.0.0-rc.2'))
        for bad in ('', '0.4.0', 'v', 'v0.4', 'v0.4.0;id', 'v../0.4.0', 'v0.4.0-alpha 1'):
            with self.assertRaises(ValueError, msg=bad):
                ci_release.parse_tag(bad)

    def test_real_040_alpha1_notes_pass(self):
        info = ci_release.check_notes('0.4.0-alpha.1', root=ROOT)
        self.assertEqual(info.tag, 'v0.4.0-alpha.1')
        self.assertEqual(info.title, '0.4.0-alpha.1: Real roads, real parts')
        self.assertGreaterEqual(len(info.pictures), 5)

    def test_heading_ignores_fenced_code_blocks(self):
        md = '```sh\n# not a title\n```\n\n# Real heading\n'
        self.assertEqual(ci_release.extract_heading(md), 'Real heading')
        with self.assertRaises(ValueError):
            ci_release.extract_heading('## Only a subheading\n')

    def test_check_notes_rejects_missing_wrong_tag_missing_file_and_wrong_case(self):
        with tempfile.TemporaryDirectory() as td:
            base = pathlib.Path(td)
            _make_sample_tree(base)
            # Missing notes
            with self.assertRaisesRegex(ValueError, 'missing release notes'):
                ci_release.check_notes('9.9.9', root=base)
            # Wrong tag in picture link
            notes = base / 'docs' / 'release-notes' / '0.5.0-alpha.1.md'
            notes.write_text(
                '# Heading\n\n'
                '![Shot](https://raw.githubusercontent.com/napalmigel/rod-trip/v0.4.0-alpha.1/docs/pictures/0.5.0-alpha.1/shot.jpg)\n',
                encoding='utf-8',
                newline='\n',
            )
            with self.assertRaisesRegex(ValueError, 'names ref'):
                ci_release.check_notes('0.5.0-alpha.1', root=base)
            # Picture file missing in checkout
            notes.write_text(
                '# Heading\n\n'
                '![Shot](https://raw.githubusercontent.com/napalmigel/rod-trip/v0.5.0-alpha.1/docs/pictures/0.5.0-alpha.1/missing.jpg)\n',
                encoding='utf-8',
                newline='\n',
            )
            with self.assertRaisesRegex(ValueError, 'not in checkout'):
                ci_release.check_notes('0.5.0-alpha.1', root=base)
            # Wrong case in filename (caught even on Windows!)
            notes.write_text(
                '# Heading\n\n'
                '![Shot](https://raw.githubusercontent.com/napalmigel/rod-trip/v0.5.0-alpha.1/docs/pictures/0.5.0-alpha.1/SHOT.JPG)\n',
                encoding='utf-8',
                newline='\n',
            )
            with self.assertRaisesRegex(ValueError, 'not in checkout'):
                ci_release.check_notes('0.5.0-alpha.1', root=base)
            # Relative picture link rejected
            notes.write_text('# Heading\n\n![Shot](pictures/0.5.0-alpha.1/shot.jpg)\n', encoding='utf-8', newline='\n')
            with self.assertRaisesRegex(ValueError, 'not an https URL'):
                ci_release.check_notes('0.5.0-alpha.1', root=base)
            # from file to file, as they lie in the repository: each server shows its own; the release's page gets the whole address
            notes.write_text('# Heading\n\n![Shot](../pictures/0.5.0-alpha.1/shot.jpg)\n', encoding='utf-8', newline='\n')
            info = ci_release.check_notes('0.5.0-alpha.1', root=base)
            self.assertEqual(len(info.pictures), 1)
            self.assertTrue(info.pictures[0].startswith('https://raw.githubusercontent.com/') and info.pictures[0].endswith('/v0.5.0-alpha.1/docs/pictures/0.5.0-alpha.1/shot.jpg'), info.pictures)
            self.assertIn(info.pictures[0], info.body)
            notes.write_text('# Heading\n\n![Shot](../pictures/0.5.0-alpha.1/none.jpg)\n', encoding='utf-8', newline='\n')
            with self.assertRaisesRegex(ValueError, 'not in checkout'):
                ci_release.check_notes('0.5.0-alpha.1', root=base)
            # HTML <img> with wrong tag rejected
            notes.write_text(
                '# Heading\n\n'
                '<img src="https://raw.githubusercontent.com/napalmigel/rod-trip/main/docs/pictures/0.5.0-alpha.1/shot.jpg">\n',
                encoding='utf-8',
                newline='\n',
            )
            with self.assertRaisesRegex(ValueError, 'names ref'):
                ci_release.check_notes('0.5.0-alpha.1', root=base)


class PublishFlowTests(unittest.TestCase):
    def _run_mock_publish(self, version, existing_releases=None, fail_on_upload=None, with_launcher=False, bad_exe=False):
        calls = []
        existing = existing_releases or []

        def opener(req, timeout=60):
            method = req.get_method()
            url = req.full_url
            raw = req.data
            ctype = req.get_header('Content-type')
            body = json.loads(raw.decode('utf-8')) if (raw and ctype == 'application/json') else None
            calls.append((method, url, body, len(raw) if raw else 0, ctype))
            if method == 'GET' and '/releases?' in url:
                return FakeResponse(200, existing)
            if method == 'POST' and url.endswith('/releases'):
                return FakeResponse(201, {
                    'id': 42,
                    'draft': True,
                    'prerelease': body['prerelease'],
                    'upload_url': 'https://uploads.github.com/repos/napalmigel/rod-trip/releases/42/assets{?name,label}',
                })
            if method == 'POST' and 'uploads.github.com' in url:
                name = url.split('name=', 1)[1]
                if fail_on_upload == name:
                    raise urllib.error.HTTPError(url, 500, 'boom', {}, io.BytesIO(b'{"message":"upload error"}'))
                return FakeResponse(201, {'name': name, 'size': len(raw)})
            if method == 'PATCH' and url.endswith('/releases/42'):
                return FakeResponse(200, {
                    'id': 42,
                    'draft': body['draft'],
                    'prerelease': body['prerelease'],
                    'html_url': f'https://github.com/napalmigel/rod-trip/releases/tag/v{version}',
                })
            if method == 'DELETE' and url.endswith('/releases/42'):
                return FakeResponse(204, b'')
            raise AssertionError(f'unexpected request: {method} {url}')

        with tempfile.TemporaryDirectory() as td:
            base = pathlib.Path(td)
            _make_sample_tree(base)
            if with_launcher:
                (base / 'launcher').mkdir()
                (base / 'launcher' / 'build.cmd').write_text('@echo off\n', encoding='utf-8', newline='\n')
                (base / 'launcher' / 'version.txt').write_text('1.0.0\n', encoding='utf-8', newline='\n')
            if version != '0.5.0-alpha.1':
                (base / 'docs' / 'pictures' / version).mkdir(parents=True, exist_ok=True)
                (base / 'docs' / 'pictures' / version / 'shot.jpg').write_bytes(b'\xff\xd8\xff\xd9')
                (base / 'docs' / 'release-notes' / f'{version}.md').write_text(
                    f'![Shot](https://raw.githubusercontent.com/napalmigel/rod-trip/v{version}/docs/pictures/{version}/shot.jpg)\n\n'
                    '# Stable launch\n',
                    encoding='utf-8',
                    newline='\n',
                )
            _build_zips_in(base)
            if with_launcher:
                exe_bytes = b'NOT-AN-EXE' if bad_exe else (b'MZ' + b'\x00' * 128)
                (base / 'dist' / 'RodTripLauncher.exe').write_bytes(exe_bytes)
            api = ci_release.GitHubAPI(token='test-token', opener=opener)
            res = ci_release.publish(f'v{version}', repo='napalmigel/rod-trip', root=base, api=api)
            return res, calls

    def test_alpha_draft_upload_publish_never_latest(self):
        res, calls = self._run_mock_publish('0.5.0-alpha.1')
        self.assertTrue(res['prerelease'])
        self.assertFalse(res['draft'])
        methods = [c[0] for c in calls]
        self.assertEqual(methods, ['GET', 'POST', 'POST', 'POST', 'PATCH'])
        # Draft creation includes 2-line SHA-256 + Verify footer
        draft_body = calls[1][2]
        self.assertTrue(draft_body['draft'])
        self.assertTrue(draft_body['prerelease'])
        self.assertEqual(draft_body['make_latest'], 'false')
        self.assertEqual(draft_body['name'], '0.5.0-alpha.1: Fresh waters')
        footer_lines = draft_body['body'].strip().splitlines()[-2:]
        self.assertTrue(footer_lines[0].startswith('**SHA-256:**'))
        self.assertTrue(footer_lines[1].startswith('**Verify:**'))
        parsed_hashes = ci_release.parse_footer_checksums(draft_body['body'])
        self.assertEqual(set(parsed_hashes.keys()), {'beamng_fishing.zip', 'RodTrip-server.zip'})
        # Exact two asset names uploaded before publish
        self.assertTrue(calls[2][1].endswith('?name=beamng_fishing.zip'))
        self.assertTrue(calls[3][1].endswith('?name=RodTrip-server.zip'))
        # Publish patch
        pub_body = calls[4][2]
        self.assertFalse(pub_body['draft'])
        self.assertTrue(pub_body['prerelease'])
        self.assertEqual(pub_body['make_latest'], 'false')

    def test_three_assets_when_launcher_present_and_rejects_bad_exe(self):
        res, calls = self._run_mock_publish('0.5.0-alpha.1', with_launcher=True)
        self.assertTrue(res['prerelease'])
        self.assertEqual([c[0] for c in calls], ['GET', 'POST', 'POST', 'POST', 'POST', 'PATCH'])
        self.assertTrue(calls[2][1].endswith('?name=beamng_fishing.zip'))
        self.assertTrue(calls[3][1].endswith('?name=RodTrip-server.zip'))
        self.assertTrue(calls[4][1].endswith('?name=RodTripLauncher.exe'))
        self.assertEqual(calls[4][4], 'application/octet-stream')
        parsed_hashes = ci_release.parse_footer_checksums(calls[1][2]['body'])
        self.assertEqual(set(parsed_hashes.keys()), {'beamng_fishing.zip', 'RodTrip-server.zip', 'RodTripLauncher.exe'})
        with self.assertRaisesRegex(RuntimeError, 'valid Windows executable'):
            self._run_mock_publish('0.5.0-alpha.1', with_launcher=True, bad_exe=True)

    def test_run_python_tests_skips_named_module(self):
        with tempfile.TemporaryDirectory() as td:
            tdir = pathlib.Path(td)
            (tdir / 'test_ok_one.py').write_text(
                'import unittest\nclass T(unittest.TestCase):\n    def test_a(self): self.assertTrue(True)\n',
                encoding='utf-8',
                newline='\n',
            )
            (tdir / 'test_launcher.py').write_text(
                'import unittest\nclass T(unittest.TestCase):\n    def test_fail(self): self.fail("windows only")\n',
                encoding='utf-8',
                newline='\n',
            )
            self.assertEqual(ci_release.run_python_tests(tests_dir=tdir, skip=('test_launcher',)), 0)

    def test_stable_sets_make_latest_true(self):
        res, calls = self._run_mock_publish('0.5.0')
        self.assertFalse(res['prerelease'])
        self.assertEqual(calls[1][2]['make_latest'], 'true')
        self.assertEqual(calls[4][2]['make_latest'], 'true')

    def test_refuses_when_release_or_draft_already_exists(self):
        for is_draft in (False, True):
            with self.assertRaisesRegex(RuntimeError, 'already exists'):
                self._run_mock_publish('0.5.0-alpha.1', existing_releases=[{'id': 9, 'tag_name': 'v0.5.0-alpha.1', 'draft': is_draft}])

    def test_deletes_draft_if_upload_fails(self):
        calls_seen = []

        def run():
            with tempfile.TemporaryDirectory() as td:
                base = pathlib.Path(td)
                _make_sample_tree(base)
                _build_zips_in(base)

                def opener(req, timeout=60):
                    calls_seen.append((req.get_method(), req.full_url))
                    if req.get_method() == 'GET':
                        return FakeResponse(200, [])
                    if req.get_method() == 'POST' and req.full_url.endswith('/releases'):
                        return FakeResponse(201, {
                            'id': 77,
                            'draft': True,
                            'upload_url': 'https://uploads.github.com/repos/napalmigel/rod-trip/releases/77/assets{?name}',
                        })
                    if req.get_method() == 'POST' and 'RodTrip-server.zip' in req.full_url:
                        raise urllib.error.HTTPError(req.full_url, 502, 'bad gateway', {}, io.BytesIO(b'{}'))
                    if req.get_method() == 'POST':
                        return FakeResponse(201, {'name': 'beamng_fishing.zip', 'size': len(req.data)})
                    if req.get_method() == 'DELETE':
                        return FakeResponse(204, b'')
                    raise AssertionError(req.full_url)

                api = ci_release.GitHubAPI(token='t', opener=opener)
                ci_release.publish('v0.5.0-alpha.1', repo='napalmigel/rod-trip', root=base, api=api)

        with self.assertRaisesRegex(RuntimeError, 'Asset upload RodTrip-server.zip failed'):
            run()
        self.assertEqual([m for m, _ in calls_seen], ['GET', 'POST', 'POST', 'POST', 'DELETE'])


class WorkflowSafetyTests(unittest.TestCase):
    def _read(self, name):
        path = ROOT / '.github' / 'workflows' / name
        self.assertTrue(path.is_file(), f'missing workflow {name}')
        return path.read_text(encoding='utf-8')

    def test_plain_lines_have_no_colon_and_space(self):
        """YAML takes "a: b" in an unquoted value for a mapping: GitHub refused both files for the pip line's ":all: lupa" (0.4.0-beta.2's first push)."""
        for name in ('ci.yml', 'release.yml'):
            for n, line in enumerate(self._read(name).splitlines(), 1):
                m = re.match(r'\s*(?:- )?[\w-]+: +(?![\'"|>])(.*?)(?: #.*)?$', line)
                self.assertFalse(m and ': ' in m[1], f'{name}:{n}: quote this value: {line.strip()}')

    def test_workflows_pinned_and_safe(self):
        sha_pin = re.compile(r'^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+@[0-9a-f]{40}(?:\s+#.*)?$')
        for name in ('ci.yml', 'release.yml'):
            text = self._read(name)
            self.assertNotIn('\r\n', text, f'{name} must use LF line endings')
            self.assertNotIn('pull_request_target', text, f'{name} must never use pull_request_target')
            # Every uses: line is pinned by 40-char commit SHA
            uses = re.findall(r'^\s*-?\s*uses:\s*(.+)$', text, re.M)
            self.assertGreater(len(uses), 0)
            for u in uses:
                self.assertRegex(u.strip(), sha_pin, f'{name}: unpinned action {u!r}')
            # No ${{ ... }} inside run: lines (single-line or block)
            lines = text.splitlines()
            for i, line in enumerate(lines):
                if re.match(r'^\s*-?\s*run:\s*', line):
                    rest = line.split('run:', 1)[1].strip()
                    self.assertNotIn('${{', rest, f'{name}:{i + 1}: expression in run line')
                    if rest in ('|', '>'):
                        indent = len(line) - len(line.lstrip())
                        for j in range(i + 1, len(lines)):
                            sub = lines[j]
                            if sub.strip() and (len(sub) - len(sub.lstrip())) <= indent:
                                break
                            self.assertNotIn('${{', sub, f'{name}:{j + 1}: expression in run block')
            # Only secret allowed is GITHUB_TOKEN
            for secret in re.findall(r'secrets\.([A-Za-z0-9_]+)', text):
                self.assertEqual(secret, 'GITHUB_TOKEN', f'{name}: unexpected secret {secret}')

    def test_permissions_read_only_except_publish_job(self):
        ci = self._read('ci.yml')
        self.assertIn('contents: read', ci)
        self.assertNotIn(': write', ci)
        self.assertNotIn('upload-artifact', ci)
        self.assertIn('\n  launcher:\n', ci)
        self.assertIn('runs-on: windows-latest', ci)
        self.assertIn('fetch-depth: 0', ci)
        self.assertIn('ci_release.py check-launcher', ci)
        rel = self._read('release.yml')
        self.assertIn('\npermissions:\n  contents: read\n', rel)
        self.assertEqual(rel.count('contents: write'), 1)
        self.assertEqual(rel.count('id-token: write'), 1)
        self.assertEqual(rel.count('attestations: write'), 1)
        # All write permissions appear strictly inside publish:, after check: and build-launcher:
        check_idx = rel.index('\n  check:\n')
        build_idx = rel.index('\n  build-launcher:\n')
        pub_idx = rel.index('\n  publish:\n')
        self.assertLess(check_idx, build_idx)
        self.assertLess(build_idx, pub_idx)
        for perm in ('contents: write', 'id-token: write', 'attestations: write'):
            self.assertGreater(rel.index(perm), pub_idx)
        self.assertIn('actions/attest-build-provenance@', rel)
        self.assertIn('runs-on: windows-latest', rel[build_idx:pub_idx])
        self.assertIn('ci_release.py resolve-launcher', rel[build_idx:pub_idx])
        self.assertIn("needs.build-launcher.outputs.reused_from == ''", rel[pub_idx:])


def _git_in(cwd, *args):
    subprocess.run(['git', *args], cwd=cwd, capture_output=True, text=True, check=True)


def _fake_pe(timestamp_bytes, guid_bytes, extra=b'\x00' * 32):
    # Minimal PE layout compatible with launcher/verify.py: e_lfanew at [60:64] = 64 -> timestamp at [72:76], GUID at [80:96]
    buf = bytearray(b'MZ' + b'\x00' * 58 + (64).to_bytes(4, 'little') + b'PE\x00\x00' + b'\x00' * 4 + timestamp_bytes + b'\x00' * 4 + guid_bytes + extra)
    return bytes(buf)


class LauncherReuseTests(unittest.TestCase):
    def _init_launcher_git_repo(self, base):
        _make_sample_tree(base)
        (base / 'launcher').mkdir()
        (base / 'launcher' / 'build.cmd').write_text('@echo off\n', encoding='utf-8', newline='\n')
        (base / 'launcher' / 'Program.cs').write_text('class P {}\n', encoding='utf-8', newline='\n')
        (base / 'launcher' / 'version.txt').write_text('1.0.0\n', encoding='utf-8', newline='\n')
        (base / 'launcher' / 'README.md').write_text('# Launcher\n', encoding='utf-8', newline='\n')
        (base / 'launcher' / 'verify.py').write_bytes((ROOT / 'launcher' / 'verify.py').read_bytes())
        (base / 'assets').mkdir()
        (base / 'assets' / 'icon.ico').write_bytes(b'\x00\x00\x01\x00icon')
        _git_in(base, 'init', '-b', 'main')
        _git_in(base, 'config', 'user.name', 'Test')
        _git_in(base, 'config', 'user.email', 'test@example.invalid')
        _git_in(base, 'add', '-A')
        _git_in(base, 'commit', '-m', 'v0.4.0-beta.1')
        _git_in(base, 'tag', '-a', 'v0.4.0-beta.1', '-m', 'beta 1')

    def test_launcher_version_bump_rules(self):
        with tempfile.TemporaryDirectory() as td:
            base = pathlib.Path(td)
            self._init_launcher_git_repo(base)

            # Unchanged -> matches v0.4.0-beta.1
            chk = ci_release.check_launcher_version(current_tag='v0.4.0-beta.2', root=base)
            self.assertEqual(chk.version, '1.0.0')
            self.assertEqual(chk.matching_tags, ('v0.4.0-beta.1',))

            # Editing README.md or verify.py (not compiled into exe) still matches without a bump
            (base / 'launcher' / 'README.md').write_text('# Launcher updated docs\n', encoding='utf-8', newline='\n')
            chk2 = ci_release.check_launcher_version(current_tag='v0.4.0-beta.2', root=base)
            self.assertEqual(chk2.matching_tags, ('v0.4.0-beta.1',))

            # Editing Program.cs without bumping version.txt -> must fail with clear message
            (base / 'launcher' / 'Program.cs').write_text('class P { int x; }\n', encoding='utf-8', newline='\n')
            with self.assertRaisesRegex(ValueError, r'launcher/Program\.cs.*version\.txt is 1\.0\.0.*higher than 1\.0\.0'):
                ci_release.check_launcher_version(current_tag='v0.4.0-beta.2', root=base)

            # Bumping version.txt to 1.0.1 -> valid fresh build
            (base / 'launcher' / 'version.txt').write_text('1.0.1\n', encoding='utf-8', newline='\n')
            chk3 = ci_release.check_launcher_version(current_tag='v0.4.0-beta.2', root=base)
            self.assertEqual(chk3.version, '1.0.1')
            self.assertEqual(chk3.matching_tags, ())

            # Editing assets/icon.ico after tagging v0.4.0-beta.2 without bumping -> fails
            _git_in(base, 'add', '-A')
            _git_in(base, 'commit', '-m', 'v0.4.0-beta.2')
            _git_in(base, 'tag', '-a', 'v0.4.0-beta.2', '-m', 'beta 2')
            (base / 'assets' / 'icon.ico').write_bytes(b'\x00\x00\x01\x00new-icon')
            with self.assertRaisesRegex(ValueError, r'assets/icon\.ico.*higher than 1\.0\.1'):
                ci_release.check_launcher_version(current_tag='v0.4.0-beta.3', root=base)

            # Invalid 4-part version rejected (Releases.cs expects X.Y.Z)
            (base / 'launcher' / 'version.txt').write_text('1.0.1.1\n', encoding='utf-8', newline='\n')
            with self.assertRaisesRegex(ValueError, 'expected X.Y.Z'):
                ci_release.check_launcher_version(current_tag='v0.4.0-beta.3', root=base)

    def test_resolve_launcher_reuses_earliest_verified_and_falls_back_on_mismatch(self):
        import importlib.util
        spec = importlib.util.spec_from_file_location('real_lv', ROOT / 'launcher' / 'verify.py')
        lv = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(lv)

        with tempfile.TemporaryDirectory() as td:
            base = pathlib.Path(td)
            self._init_launcher_git_repo(base)
            # Second tag with identical launcher (simulates beta.2 reusing beta.1)
            (base / 'mod' / 'beamng_fishing' / 'art' / 'tiny.bin').write_bytes(b'\x05\x06\x07\x08')
            _git_in(base, 'add', '-A')
            _git_in(base, 'commit', '-m', 'v0.4.0-beta.2')
            _git_in(base, 'tag', '-a', 'v0.4.0-beta.2', '-m', 'beta 2')

            _build_zips_in(base)
            fresh_exe = _fake_pe(b'\x11\x22\x33\x44', b'\xaa' * 16)
            earlier_exe = _fake_pe(b'\x55\x66\x77\x88', b'\xbb' * 16)  # differs only in timestamp + 16B GUID
            bad_exe = _fake_pe(b'\x55\x66\x77\x88', b'\xbb' * 16, extra=b'\xff' * 32)
            self.assertIsNone(lv.differ(earlier_exe, fresh_exe))
            self.assertIsNotNone(lv.differ(bad_exe, fresh_exe))

            exe_path = base / 'dist' / 'RodTripLauncher.exe'
            meta_path = base / 'dist' / 'launcher-meta.json'
            gh_out = base / 'gh_output.txt'

            def make_opener(exe_for_beta1, exe_for_beta2=None):
                def opener(req, timeout=60):
                    u = req.full_url
                    if u.endswith('/releases/tags/v0.4.0-beta.1'):
                        return FakeResponse(200, {
                            'tag_name': 'v0.4.0-beta.1',
                            'draft': False,
                            'assets': [{'name': 'RodTripLauncher.exe', 'browser_download_url': 'https://dl.invalid/b1.exe'}],
                        })
                    if u.endswith('/releases/tags/v0.4.0-beta.2'):
                        return FakeResponse(200, {
                            'tag_name': 'v0.4.0-beta.2',
                            'draft': False,
                            'assets': [{'name': 'RodTripLauncher.exe', 'browser_download_url': 'https://dl.invalid/b2.exe'}],
                        })
                    if u == 'https://dl.invalid/b1.exe':
                        return FakeResponse(200, exe_for_beta1)
                    if u == 'https://dl.invalid/b2.exe':
                        return FakeResponse(200, exe_for_beta2 if exe_for_beta2 is not None else exe_for_beta1)
                    raise AssertionError(u)
                return opener

            verify_fn = lambda cand, fresh, _r: lv.differ(cand.read_bytes(), fresh)

            # 1. Earliest matching release (v0.4.0-beta.1) verifies -> reused unchanged!
            exe_path.write_bytes(fresh_exe)
            old_out = os.environ.get('GITHUB_OUTPUT')
            os.environ['GITHUB_OUTPUT'] = str(gh_out)
            try:
                api = ci_release.GitHubAPI(token='t', opener=make_opener(earlier_exe))
                meta = ci_release.resolve_launcher(
                    'v0.5.0-alpha.1', root=base, api=api, out_meta=meta_path, verify_fn=verify_fn
                )
            finally:
                if old_out is None:
                    os.environ.pop('GITHUB_OUTPUT', None)
                else:
                    os.environ['GITHUB_OUTPUT'] = old_out
            self.assertEqual(meta['reused_from'], 'v0.4.0-beta.1')
            self.assertEqual(exe_path.read_bytes(), earlier_exe)
            self.assertIn('reused_from=v0.4.0-beta.1', gh_out.read_text(encoding='utf-8'))

            # Check publish notes footer includes "(unchanged, built in `v0.4.0-beta.1`)" and parses all 3 hashes
            draft_bodies = []

            def pub_opener(req, timeout=60):
                m = req.get_method()
                if m == 'GET':
                    return FakeResponse(200, [])
                if m == 'POST' and req.full_url.endswith('/releases'):
                    payload = json.loads(req.data.decode('utf-8'))
                    draft_bodies.append(payload['body'])
                    return FakeResponse(201, {
                        'id': 9, 'draft': True, 'prerelease': True,
                        'upload_url': 'https://uploads.github.com/repos/napalmigel/rod-trip/releases/9/assets{?name}',
                    })
                if m == 'POST':
                    name = req.full_url.split('name=', 1)[1]
                    return FakeResponse(201, {'name': name, 'size': len(req.data)})
                if m == 'PATCH':
                    return FakeResponse(200, {'id': 9, 'draft': False, 'prerelease': True})
                raise AssertionError(req.full_url)

            ci_release.publish('v0.5.0-alpha.1', root=base, api=ci_release.GitHubAPI(token='t', opener=pub_opener))
            self.assertIn('(unchanged, built in `v0.4.0-beta.1`)', draft_bodies[0])
            self.assertEqual(
                set(ci_release.parse_footer_checksums(draft_bodies[0]).keys()),
                {'beamng_fishing.zip', 'RodTrip-server.zip', 'RodTripLauncher.exe'},
            )

            # 2. Earlier downloads fail verification -> keeps fresh build, reused_from=None
            exe_path.write_bytes(fresh_exe)
            api_bad = ci_release.GitHubAPI(token='t', opener=make_opener(bad_exe, bad_exe))
            meta2 = ci_release.resolve_launcher(
                'v0.5.0-alpha.1', root=base, api=api_bad, out_meta=meta_path, verify_fn=verify_fn
            )
            self.assertIsNone(meta2['reused_from'])
            self.assertEqual(exe_path.read_bytes(), fresh_exe)


if __name__ == '__main__':
    unittest.main()
