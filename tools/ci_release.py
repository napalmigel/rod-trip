"""Checks release notes and publishes a GitHub release from CI (standard library only).
Reads the tag and repository from arguments or GitHub Actions environment variables, never pasting untrusted text into a shell.
    python tools/ci_release.py check            [--tag v0.4.0] [--repo owner/repo]
    python tools/ci_release.py check-launcher   [--tag v0.4.0]
    python tools/ci_release.py resolve-launcher [--tag v0.4.0] [--repo owner/repo] [--dist dist] [--out-meta dist/launcher-meta.json]
    python tools/ci_release.py preflight        [--tag v0.4.0] [--repo owner/repo] [--dist dist]
    python tools/ci_release.py publish          [--tag v0.4.0] [--repo owner/repo] [--dist dist]  (uses GITHUB_TOKEN from env)
    python tools/ci_release.py test-py          [--skip test_launcher]"""
import argparse
import hashlib
import importlib.util
import json
import os
import pathlib
import re
import subprocess
import sys
import tempfile
import unittest
import urllib.error
import urllib.parse
import urllib.request
from typing import NamedTuple

try:
    import verify as zip_verify
except ImportError:
    from tools import verify as zip_verify

ROOT = pathlib.Path(__file__).resolve().parent.parent
DEFAULT_REPO = 'napalmigel/rod-trip'
API_BASE = 'https://api.github.com'
ZIP_ASSETS = ('beamng_fishing.zip', 'RodTrip-server.zip')
LAUNCHER_ASSET = 'RodTripLauncher.exe'
LAUNCHER_META = 'launcher-meta.json'
LAUNCHER_EXCLUDED = frozenset({'launcher/README.md', 'launcher/verify.py'})
LAUNCHER_EXTRA_INPUTS = ('assets/icon.ico',)
LAUNCHER_TEXT_EXTS = ('.cs', '.cmd', '.txt', '.manifest', '.xml', '.config')
ASSETS = ZIP_ASSETS
VERSION_RE = re.compile(r'^\d+\.\d+\.\d+(?:-[0-9A-Za-z]+(?:\.[0-9A-Za-z]+)*)?$')
LAUNCHER_VERSION_RE = re.compile(r'^\d+\.\d+\.\d+$')
HEADING_RE = re.compile(r'^# +(.+?)\s*#*$')
MD_IMAGE_RE = re.compile(r'!\[[^\]]*\]\(\s*(<[^>]+>|[^)\s]+)(?:\s+["\'][^"\']*["\'])?\s*\)')
HTML_IMAGE_RE = re.compile(r'<img\b[^>]*?\bsrc=["\']([^"\']+)["\']', re.I)
NEXT_LINK_RE = re.compile(r'<([^>]+)>;\s*rel="next"')
FOOTER_HASH_RE = re.compile(r'`([^`\s]+)`\s+`([0-9a-f]{64})`')


class NotesInfo(NamedTuple):
    version: str
    tag: str
    title: str
    body: str
    pictures: tuple


class LauncherCheck(NamedTuple):
    version: str
    matching_tags: tuple


def has_launcher(root=ROOT):
    """True when this source checkout includes the Windows launcher."""
    return (pathlib.Path(root) / 'launcher' / 'build.cmd').is_file()


def release_assets(root=ROOT):
    """Expected GitHub release assets for a checkout: 3 when launcher/build.cmd exists, 2 otherwise."""
    return (*ZIP_ASSETS, LAUNCHER_ASSET) if has_launcher(root) else ZIP_ASSETS


def sha256_file(path):
    h = hashlib.sha256()
    with open(path, 'rb') as f:
        for chunk in iter(lambda: f.read(1 << 20), b''):
            h.update(chunk)
    return h.hexdigest()


def parse_launcher_version(text):
    """Parse launcher/version.txt (X.Y.Z, matching launcher/Releases.cs) into a 3-int tuple."""
    ver = (text or '').strip()
    if not LAUNCHER_VERSION_RE.match(ver):
        raise ValueError(f'invalid launcher/version.txt {ver!r}: expected X.Y.Z')
    return ver, tuple(int(p) for p in ver.split('.'))


def _norm_launcher_bytes(rel_posix, data):
    if rel_posix.lower().endswith(LAUNCHER_TEXT_EXTS):
        return data.replace(b'\r\n', b'\n')
    return data


def _git_run(root, *args):
    return subprocess.run(['git', *args], cwd=root, capture_output=True)


def _launcher_inputs_disk(root):
    """Hash every file that goes into RodTripLauncher.exe from a working tree."""
    base = pathlib.Path(root)
    out = {}
    ldir = base / 'launcher'
    if ldir.is_dir():
        for p in sorted(ldir.rglob('*')):
            if not p.is_file() or '__pycache__' in p.parts:
                continue
            rel = p.relative_to(base).as_posix()
            if rel in LAUNCHER_EXCLUDED:
                continue
            out[rel] = hashlib.sha256(_norm_launcher_bytes(rel, p.read_bytes())).hexdigest()
    for rel in LAUNCHER_EXTRA_INPUTS:
        p = base / rel
        if p.is_file():
            out[rel] = hashlib.sha256(_norm_launcher_bytes(rel, p.read_bytes())).hexdigest()
    return out


def _launcher_inputs_tag(root, tag):
    """Hash every file that goes into RodTripLauncher.exe from a git tag's tree."""
    ls = _git_run(root, 'ls-tree', '-r', '-z', tag, '--', 'launcher', *LAUNCHER_EXTRA_INPUTS)
    if ls.returncode != 0:
        return {}
    out = {}
    for entry in ls.stdout.split(b'\0'):
        if not entry or b'\t' not in entry:
            continue
        meta, path_b = entry.split(b'\t', 1)
        rel = path_b.decode('utf-8')
        if rel in LAUNCHER_EXCLUDED:
            continue
        blob_oid = meta.decode('ascii').split()[2]
        blob = _git_run(root, 'cat-file', 'blob', blob_oid)
        if blob.returncode == 0:
            out[rel] = hashlib.sha256(_norm_launcher_bytes(rel, blob.stdout)).hexdigest()
    return out


def check_launcher_version(current_tag=None, root=ROOT):
    """Enforce that any change to launcher build inputs bumps launcher/version.txt above all earlier tags,
    and return earlier tags (oldest first) whose launcher inputs and version.txt match this checkout."""
    base = pathlib.Path(root)
    if not has_launcher(base):
        return None
    ver_file = base / 'launcher' / 'version.txt'
    if not ver_file.is_file():
        raise ValueError('missing launcher/version.txt')
    cur_ver_str, cur_ver = parse_launcher_version(ver_file.read_text(encoding='utf-8'))
    cur_inputs = _launcher_inputs_disk(base)

    if not (base / '.git').exists():
        return LauncherCheck(version=cur_ver_str, matching_tags=())

    r = _git_run(base, 'for-each-ref', '--sort=creatordate', '--format=%(refname:short)', 'refs/tags/v*')
    if r.returncode != 0:
        return LauncherCheck(version=cur_ver_str, matching_tags=())
    tags = [t.strip() for t in r.stdout.decode('utf-8', 'replace').splitlines() if t.strip()]

    prev = []
    for t in tags:
        if current_tag and t == current_tag:
            continue
        t_inputs = _launcher_inputs_tag(base, t)
        if 'launcher/build.cmd' not in t_inputs or 'launcher/version.txt' not in t_inputs:
            continue
        vb = _git_run(base, 'show', f'refs/tags/{t}:launcher/version.txt')
        if vb.returncode != 0:
            continue
        try:
            t_ver_str, t_ver = parse_launcher_version(vb.stdout.decode('utf-8', 'replace'))
        except ValueError:
            continue
        prev.append((t, t_ver_str, t_ver, t_inputs))

    if not prev:
        return LauncherCheck(version=cur_ver_str, matching_tags=())

    matching = tuple(t for t, _, t_ver, t_inputs in prev if t_ver == cur_ver and t_inputs == cur_inputs)
    if matching:
        return LauncherCheck(version=cur_ver_str, matching_tags=matching)

    highest = max(prev, key=lambda x: x[2])
    if cur_ver <= highest[2]:
        same_ver = [p for p in prev if p[2] == cur_ver]
        ref_tag, _, _, ref_inputs = same_ver[-1] if same_ver else highest
        changed = sorted(k for k in (set(cur_inputs) | set(ref_inputs)) if cur_inputs.get(k) != ref_inputs.get(k))
        detail = ', '.join(changed) if changed else 'launcher/'
        raise ValueError(
            f'launcher changed since {ref_tag} ({detail}), but launcher/version.txt is {cur_ver_str} '
            f'(must be higher than {highest[1]} so old copies notice the update)'
        )
    return LauncherCheck(version=cur_ver_str, matching_tags=())


def format_verify_footer(checksums, tag, repo=DEFAULT_REPO, launcher_built_in=None):
    """Build the two automatic verification lines appended at the end of GitHub release notes."""
    parts = []
    has_exe = False
    for name, digest in checksums:
        if name == LAUNCHER_ASSET:
            has_exe = True
            if launcher_built_in:
                parts.append(f'`{name}` `{digest}` (unchanged, built in `{launcher_built_in}`)')
            else:
                parts.append(f'`{name}` `{digest}`')
        else:
            parts.append(f'`{name}` `{digest}`')
    line1 = '**SHA-256:** ' + ' · '.join(parts)
    if has_exe:
        line2 = (
            f'**Verify:** `python tools/verify.py beamng_fishing.zip RodTrip-server.zip` on tag `{tag}`, '
            f'`python launcher/verify.py {LAUNCHER_ASSET}`, or `gh attestation verify <file> --repo {repo}`.'
        )
    else:
        line2 = (
            f'**Verify:** `python tools/verify.py beamng_fishing.zip RodTrip-server.zip` on tag `{tag}`, '
            f'or `gh attestation verify <file> --repo {repo}`.'
        )
    return f'{line1}\n{line2}'


def append_verify_footer(body, checksums, tag, repo=DEFAULT_REPO, launcher_built_in=None):
    return (
        body.rstrip('\n')
        + '\n\n'
        + format_verify_footer(checksums, tag, repo=repo, launcher_built_in=launcher_built_in)
        + '\n'
    )


def parse_footer_checksums(body):
    """Extract {filename: sha256_hex} from the automatic **SHA-256:** footer line, or {} if absent."""
    for line in reversed((body or '').splitlines()):
        if line.startswith('**SHA-256:**'):
            return dict(FOOTER_HASH_RE.findall(line))
    return {}


def validate_version(version):
    """Validate a bare version like 0.4.0 or 0.4.0-alpha.1 (no leading v)."""
    if not version:
        raise ValueError('version is empty')
    if version.startswith('v') and VERSION_RE.match(version[1:]):
        raise ValueError(f'pass version without leading "v": use {version[1:]!r} instead of {version!r}')
    if not VERSION_RE.match(version):
        raise ValueError(f'invalid version {version!r}: expected X.Y.Z or X.Y.Z-label.N')
    return version


def parse_tag(tag):
    """Parse a release tag v<version> and return <version>."""
    if not tag or not tag.startswith('v'):
        raise ValueError(f'release tag {tag!r} must start with "v"')
    version = tag[1:]
    if not VERSION_RE.match(version):
        raise ValueError(f'invalid release tag {tag!r}: expected vX.Y.Z or vX.Y.Z-label.N')
    return version


def is_prerelease(version):
    return '-' in version


def _unquoted_lines(text):
    """Yield (line_number, line) outside fenced markdown code blocks."""
    fence = None
    for lineno, line in enumerate(text.splitlines(), 1):
        stripped = line.lstrip()
        if fence:
            if stripped.startswith(fence):
                fence = None
            continue
        if stripped.startswith('```') or stripped.startswith('~~~'):
            fence = stripped[:3]
            continue
        yield lineno, line


def extract_heading(notes_text):
    """Return the first top-level '# ' heading from release notes."""
    for _, line in _unquoted_lines(notes_text):
        m = HEADING_RE.match(line)
        if m:
            heading = m.group(1).strip()
            if heading:
                return heading
    raise ValueError('release notes must have a "# " title heading')


def release_title(version, heading):
    if heading.startswith(version):
        return heading
    return f'{version}: {heading}'


def find_picture_links(notes_text):
    """Return list of (line_number, url) for markdown and HTML images in notes_text."""
    found = []
    for lineno, line in _unquoted_lines(notes_text):
        for m in MD_IMAGE_RE.finditer(line):
            url = m.group(1).strip()
            if url.startswith('<') and url.endswith('>'):
                url = url[1:-1].strip()
            found.append((lineno, url))
        for m in HTML_IMAGE_RE.finditer(line):
            found.append((lineno, m.group(1).strip()))
    return found


def exists_exact_case(root, rel_posix):
    """True if rel_posix exists as a regular file under root with exact filename casing."""
    rel = pathlib.PurePosixPath(rel_posix)
    if rel.is_absolute() or not rel.parts or any(part in ('', '.', '..') for part in rel.parts):
        return False
    cur = pathlib.Path(root)
    for part in rel.parts:
        if not cur.is_dir():
            return False
        try:
            entries = {entry.name for entry in cur.iterdir()}
        except OSError:
            return False
        if part not in entries:
            return False
        cur = cur / part
    return cur.is_file()


def check_picture_url(url, tag, repo=DEFAULT_REPO):
    """Check that a picture URL points to repo at tag and return (rel_path, error)."""
    parsed = urllib.parse.urlparse(url)
    if not parsed.scheme and not parsed.netloc and url.startswith('../'):       # (as the notes lie in the repository: from docs/release-notes)
        return 'docs/' + urllib.parse.unquote(url[3:]), None
    if parsed.scheme != 'https' or not parsed.netloc:
        return None, f'picture link is not an https URL for {tag}: {url}'
    parts = [urllib.parse.unquote(p) for p in parsed.path.lstrip('/').split('/')]
    host = parsed.netloc.lower()
    if host == 'raw.githubusercontent.com':
        if len(parts) < 4:
            return None, f'picture link is incomplete: {url}'
        link_repo = f'{parts[0]}/{parts[1]}'
        if parts[2] == 'refs' and len(parts) >= 6 and parts[3] == 'tags':
            ref, rel_parts = parts[4], parts[5:]
        else:
            ref, rel_parts = parts[2], parts[3:]
    elif host == 'github.com' and len(parts) >= 5 and parts[2] in ('raw', 'blob'):
        link_repo = f'{parts[0]}/{parts[1]}'
        ref, rel_parts = parts[3], parts[4:]
    else:
        return None, f'picture link must point to {repo} at {tag}: {url}'
    if link_repo.lower() != repo.lower():
        return None, f'picture link names repo {link_repo!r}, expected {repo!r}: {url}'
    if ref != tag:
        return None, f'picture link names ref {ref!r}, expected {tag!r}: {url}'
    rel_path = '/'.join(rel_parts)
    if not rel_path:
        return None, f'picture link has no file path: {url}'
    return rel_path, None


def on_github(body, tag, repo=DEFAULT_REPO):
    """The notes for a release's page. In the repository their pictures are linked from file to file (../pictures/...), so that whatever shows
    the file shows its own; a release's page isn't a file, and needs the whole address."""
    return re.sub(r'(!\[[^\]]*\]\()\.\./', rf'\g<1>https://raw.githubusercontent.com/{repo}/{tag}/docs/', body)


def check_notes(version, root=ROOT, repo=DEFAULT_REPO):
    """Validate docs/release-notes/<version>.md and all picture links in it."""
    validate_version(version)
    tag = f'v{version}'
    notes_path = pathlib.Path(root) / 'docs' / 'release-notes' / f'{version}.md'
    if not notes_path.is_file():
        raise ValueError(f'missing release notes: docs/release-notes/{version}.md')
    body = notes_path.read_text(encoding='utf-8')
    if not body.strip():
        raise ValueError(f'release notes are empty: docs/release-notes/{version}.md')
    errors = []
    try:
        heading = extract_heading(body)
        title = release_title(version, heading)
    except ValueError as e:
        errors.append(str(e))
        title = ''
    pictures = find_picture_links(body)
    urls = []
    for lineno, url in pictures:
        rel_path, err = check_picture_url(url, tag, repo=repo)
        if err:
            errors.append(f'docs/release-notes/{version}.md:{lineno}: {err}')
            continue
        if not exists_exact_case(root, rel_path):
            errors.append(f'docs/release-notes/{version}.md:{lineno}: picture file not in checkout: {rel_path}')
            continue
        urls.append(url)
    if errors:
        raise ValueError('release notes check failed:\n  ' + '\n  '.join(errors))
    body = on_github(body, tag, repo)
    return NotesInfo(version=version, tag=tag, title=title, body=body, pictures=tuple(u for _, u in find_picture_links(body)))


def _read_launcher_meta(dist_dir):
    meta_path = pathlib.Path(dist_dir) / LAUNCHER_META
    if not meta_path.is_file():
        return None
    try:
        return json.loads(meta_path.read_text(encoding='utf-8'))
    except Exception as e:
        raise RuntimeError(f'unreadable {meta_path}: {e}') from e


def validate_assets(dist_dir, root=ROOT):
    """Verify every expected asset exists in dist_dir and passes verification. Returns [(name, path, sha256)]."""
    dist = pathlib.Path(dist_dir)
    expected = release_assets(root)
    rows = []
    for name in expected:
        p = dist / name
        if not p.is_file():
            raise RuntimeError(f'missing built asset: {p}')
        if name in ZIP_ASSETS:
            _, _, wrong = zip_verify.verify_zip(p, root=root)
            if wrong:
                raise RuntimeError(f'asset {name} failed verify.py:\n  ' + '\n  '.join(wrong))
        elif name == LAUNCHER_ASSET:
            data = p.read_bytes()
            if len(data) < 64 or not data.startswith(b'MZ'):
                raise RuntimeError(f'asset {name} is not a valid Windows executable (missing MZ header)')
        digest = sha256_file(p)
        if name == LAUNCHER_ASSET:
            meta = _read_launcher_meta(dist)
            if meta is not None and meta.get('sha256') and meta['sha256'] != digest:
                raise RuntimeError(
                    f'{LAUNCHER_ASSET} SHA-256 ({digest[:12]}) does not match {LAUNCHER_META} ({meta["sha256"][:12]})'
                )
        rows.append((name, p, digest))
    return rows


class GitHubAPI:
    """Minimal stdlib GitHub REST client for releases. Uses default TLS verification."""

    def __init__(self, token=None, api_base=API_BASE, opener=None, timeout=60):
        self.token = token
        self.api_base = api_base.rstrip('/')
        self.opener = opener or urllib.request.urlopen
        self.timeout = timeout

    def _headers(self, content_type=None):
        h = {
            'Accept': 'application/vnd.github+json',
            'X-GitHub-Api-Version': '2022-11-28',
            'User-Agent': 'rod-trip-release',
        }
        if self.token:
            h['Authorization'] = f'Bearer {self.token}'
        if content_type:
            h['Content-Type'] = content_type
        return h

    def request_json(self, method, url, payload=None):
        data = json.dumps(payload).encode('utf-8') if payload is not None else None
        req = urllib.request.Request(
            url,
            data=data,
            headers=self._headers('application/json' if data is not None else None),
            method=method,
        )
        try:
            with self.opener(req, timeout=self.timeout) as resp:
                raw = resp.read()
                headers = dict(resp.headers.items())
                return resp.status, headers, (json.loads(raw.decode('utf-8')) if raw else None)
        except urllib.error.HTTPError as e:
            detail = e.read().decode('utf-8', 'replace')
            try:
                msg = json.loads(detail).get('message', detail)
            except Exception:
                msg = detail
            raise RuntimeError(f'GitHub API {method} {url} failed ({e.code}): {msg}') from e

    def get_release_by_tag(self, repo, tag):
        """Fetch a published release by tag, or return None on 404."""
        url = f'{self.api_base}/repos/{repo}/releases/tags/{urllib.parse.quote(tag, safe="")}'
        try:
            _, _, rel = self.request_json('GET', url)
            return rel
        except RuntimeError as e:
            if '(404)' in str(e):
                return None
            raise

    def download_bytes(self, url):
        req = urllib.request.Request(url, headers={'User-Agent': 'rod-trip-release'}, method='GET')
        with self.opener(req, timeout=max(self.timeout, 300)) as resp:
            return resp.read()

    def find_release_by_tag(self, repo, tag):
        """Find an existing published or draft release matching tag_name."""
        url = f'{self.api_base}/repos/{repo}/releases?per_page=100'
        while url:
            _, headers, items = self.request_json('GET', url)
            for rel in items or []:
                if rel.get('tag_name') == tag:
                    return rel
            link = headers.get('Link') or headers.get('link') or ''
            m = NEXT_LINK_RE.search(link)
            url = m.group(1) if m else None
        return None

    def create_draft(self, repo, tag, title, body, prerelease):
        url = f'{self.api_base}/repos/{repo}/releases'
        payload = {
            'tag_name': tag,
            'name': title,
            'body': body,
            'draft': True,
            'prerelease': bool(prerelease),
            'make_latest': 'false' if prerelease else 'true',
        }
        _, _, rel = self.request_json('POST', url, payload)
        return rel

    def upload_asset(self, upload_url, path, name):
        base = upload_url.split('{', 1)[0]
        url = f'{base}?name={urllib.parse.quote(name)}'
        data = pathlib.Path(path).read_bytes()
        ctype = 'application/zip' if name.endswith('.zip') else 'application/octet-stream'
        req = urllib.request.Request(
            url,
            data=data,
            headers=self._headers(ctype),
            method='POST',
        )
        try:
            with self.opener(req, timeout=max(self.timeout, 300)) as resp:
                return json.loads(resp.read().decode('utf-8'))
        except urllib.error.HTTPError as e:
            detail = e.read().decode('utf-8', 'replace')
            raise RuntimeError(f'Asset upload {name} failed ({e.code}): {detail}') from e

    def publish_release(self, repo, release_id, prerelease):
        url = f'{self.api_base}/repos/{repo}/releases/{release_id}'
        payload = {
            'draft': False,
            'prerelease': bool(prerelease),
            'make_latest': 'false' if prerelease else 'true',
        }
        _, _, rel = self.request_json('PATCH', url, payload)
        return rel

    def delete_release(self, repo, release_id):
        url = f'{self.api_base}/repos/{repo}/releases/{release_id}'
        self.request_json('DELETE', url)


def _verify_launcher_against_source(cand_path, fresh_bytes, root):
    """Verify a candidate RodTripLauncher.exe using launcher/verify.py. Returns None if ok, else error string."""
    vscript = pathlib.Path(root) / 'launcher' / 'verify.py'
    if not vscript.is_file():
        return 'launcher/verify.py not found'
    if sys.platform == 'win32':
        r = subprocess.run([sys.executable, str(vscript), str(cand_path)], cwd=root, capture_output=True, text=True)
        if r.returncode == 0:
            return None
        return (r.stderr or r.stdout or f'exit {r.returncode}').strip()
    spec = importlib.util.spec_from_file_location('launcher_verify', vscript)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod.differ(pathlib.Path(cand_path).read_bytes(), fresh_bytes)


def resolve_launcher(tag, repo=DEFAULT_REPO, token=None, root=ROOT, dist=None, api=None, out_meta=None, verify_fn=None):
    """Decide whether to reuse an earlier release's verified RodTripLauncher.exe or keep the freshly built one.
    Must run after launcher/build.cmd has produced dist/RodTripLauncher.exe."""
    base = pathlib.Path(root)
    dist_dir = pathlib.Path(dist) if dist is not None else base / 'dist'
    exe_path = dist_dir / LAUNCHER_ASSET
    if not exe_path.is_file():
        raise RuntimeError(f'missing freshly built launcher: {exe_path}')
    fresh_bytes = exe_path.read_bytes()
    if len(fresh_bytes) < 64 or not fresh_bytes.startswith(b'MZ'):
        raise RuntimeError(f'{exe_path} is not a valid Windows executable')

    chk = check_launcher_version(current_tag=tag, root=base)
    if chk is None:
        raise RuntimeError('no launcher/ in this checkout')
    if api is None:
        api = GitHubAPI(token=token)
    verifier = verify_fn or _verify_launcher_against_source

    reused_from = None
    for cand_tag in chk.matching_tags:
        rel = api.get_release_by_tag(repo, cand_tag)
        if not rel or rel.get('draft'):
            continue
        asset = next((a for a in (rel.get('assets') or []) if a.get('name') == LAUNCHER_ASSET), None)
        if not asset or not asset.get('browser_download_url'):
            continue
        try:
            cand_bytes = api.download_bytes(asset['browser_download_url'])
        except Exception as e:
            print(f'note: could not download {LAUNCHER_ASSET} from {cand_tag}: {e}', file=sys.stderr)
            continue
        with tempfile.TemporaryDirectory() as td:
            cand_path = pathlib.Path(td) / LAUNCHER_ASSET
            cand_path.write_bytes(cand_bytes)
            wrong = verifier(cand_path, fresh_bytes, base)
        if wrong is None:
            exe_path.write_bytes(cand_bytes)
            reused_from = cand_tag
            break
        print(f'note: {LAUNCHER_ASSET} from {cand_tag} did not verify ({wrong}); trying next', file=sys.stderr)

    if reused_from is None:
        # Restore freshly built bytes in case launcher/verify.py re-ran build.cmd.
        exe_path.write_bytes(fresh_bytes)

    meta = {
        'version': chk.version,
        'reused_from': reused_from,
        'sha256': sha256_file(exe_path),
    }
    if out_meta:
        mp = pathlib.Path(out_meta)
        mp.parent.mkdir(parents=True, exist_ok=True)
        mp.write_text(json.dumps(meta, indent=2) + '\n', encoding='utf-8', newline='\n')
    gh_out = os.environ.get('GITHUB_OUTPUT')
    if gh_out:
        with open(gh_out, 'a', encoding='utf-8', newline='\n') as f:
            f.write(f'reused_from={reused_from or ""}\n')
    return meta


def preflight(tag, repo=DEFAULT_REPO, token=None, root=ROOT, dist=None, api=None):
    """Read-only check before attesting/publishing: notes, launcher version rule, expected assets, no existing release."""
    version = parse_tag(tag)
    notes = check_notes(version, root=root, repo=repo)
    check_launcher_version(current_tag=tag, root=root)
    dist_dir = pathlib.Path(dist) if dist is not None else pathlib.Path(root) / 'dist'
    asset_rows = validate_assets(dist_dir, root=root)
    if api is None:
        api = GitHubAPI(token=token)
    existing = api.find_release_by_tag(repo, tag)
    if existing is not None:
        state = 'draft' if existing.get('draft') else 'published'
        raise RuntimeError(f'release {tag} already exists ({state}, id={existing.get("id")}); nothing published')
    return notes, asset_rows


def publish(tag, repo=DEFAULT_REPO, token=None, root=ROOT, dist=None, api=None):
    """Verify notes and assets, ensure release does not exist, draft (with SHA-256 footer) -> upload -> publish."""
    if api is None:
        if not token:
            raise RuntimeError('GITHUB_TOKEN is required to publish a release')
        api = GitHubAPI(token=token)
    dist_dir = pathlib.Path(dist) if dist is not None else pathlib.Path(root) / 'dist'
    notes, asset_rows = preflight(tag, repo=repo, token=token, root=root, dist=dist_dir, api=api)
    version = notes.version
    expected_names = tuple(name for name, _, _ in asset_rows)
    checksums = [(name, digest) for name, _, digest in asset_rows]
    meta = _read_launcher_meta(dist_dir) if LAUNCHER_ASSET in expected_names else None
    built_in = meta.get('reused_from') if meta else None
    body_with_footer = append_verify_footer(notes.body, checksums, tag, repo=repo, launcher_built_in=built_in)

    pre = is_prerelease(version)
    draft = api.create_draft(repo, tag, notes.title, body_with_footer, prerelease=pre)
    release_id = draft['id']
    upload_url = draft['upload_url']
    try:
        uploaded = []
        for name, path, _ in asset_rows:
            res = api.upload_asset(upload_url, path, name)
            got_name = res.get('name')
            got_size = res.get('size')
            want_size = path.stat().st_size
            if got_name != name or (got_size is not None and got_size != want_size):
                raise RuntimeError(f'uploaded asset mismatch: got {got_name} ({got_size} B), want {name} ({want_size} B)')
            uploaded.append(got_name)
        if tuple(uploaded) != expected_names:
            raise RuntimeError(f'uploaded assets {uploaded} do not match expected {list(expected_names)}')
        published = api.publish_release(repo, release_id, prerelease=pre)
    except Exception:
        try:
            api.delete_release(repo, release_id)
        except Exception as cleanup_err:
            print(f'warning: failed to remove unfinished draft {release_id}: {cleanup_err}', file=sys.stderr)
        raise
    return published


def run_python_tests(tests_dir=None, skip=()):
    """Discover and run tests/test_*.py skipping any module stems listed in skip."""
    tdir = pathlib.Path(tests_dir) if tests_dir is not None else ROOT / 'tests'
    skip_set = {s[:-3] if s.endswith('.py') else s for s in skip}
    loader = unittest.TestLoader()
    suite = unittest.TestSuite()
    if str(tdir) not in sys.path:
        sys.path.insert(0, str(tdir))
    for path in sorted(tdir.glob('test_*.py')):
        if path.stem in skip_set:
            print(f'skipping {path.name}')
            continue
        suite.addTests(loader.loadTestsFromName(path.stem))
    result = unittest.TextTestRunner(verbosity=2).run(suite)
    return 0 if result.wasSuccessful() else 1


def _resolve_tag(arg_tag):
    if not arg_tag:
        ref_type = os.environ.get('GITHUB_REF_TYPE', '')
        if ref_type and ref_type != 'tag':
            raise ValueError(f'expected a tag ref, got GITHUB_REF_TYPE={ref_type!r}')
    tag = arg_tag or os.environ.get('GITHUB_REF_NAME', '')
    if not tag:
        raise ValueError('no tag given (pass --tag vX.Y.Z or set GITHUB_REF_NAME)')
    return tag


def _resolve_repo(arg_repo):
    return arg_repo or os.environ.get('GITHUB_REPOSITORY') or DEFAULT_REPO


def main(argv=None):
    parser = argparse.ArgumentParser(description='Check release notes and publish a GitHub release.')
    parser.add_argument('command', choices=('check', 'check-launcher', 'resolve-launcher', 'preflight', 'publish', 'test-py'))
    parser.add_argument('--tag', help='Release tag (defaults to GITHUB_REF_NAME)')
    parser.add_argument('--repo', help=f'GitHub owner/repo (defaults to GITHUB_REPOSITORY or {DEFAULT_REPO})')
    parser.add_argument('--dist', help='Directory containing built assets (defaults to dist/)')
    parser.add_argument('--out-meta', help='For resolve-launcher: path to write launcher-meta.json')
    parser.add_argument('--skip', action='append', default=[], help='For test-py: test module name to skip')
    args = parser.parse_args(argv)
    try:
        if args.command == 'test-py':
            return run_python_tests(skip=args.skip)
        if args.command == 'check-launcher':
            tag = args.tag or (os.environ.get('GITHUB_REF_NAME') if os.environ.get('GITHUB_REF_TYPE') == 'tag' else None)
            chk = check_launcher_version(current_tag=tag, root=ROOT)
            if chk is None:
                print('ok: no launcher/ in this checkout')
            elif chk.matching_tags:
                print(f'ok: launcher {chk.version} unchanged since {chk.matching_tags[0]} (eligible for reuse)')
            else:
                print(f'ok: launcher {chk.version} (fresh build)')
            return 0
        tag = _resolve_tag(args.tag)
        repo = _resolve_repo(args.repo)
        if args.command == 'check':
            version = parse_tag(tag)
            notes = check_notes(version, root=ROOT, repo=repo)
            lchk = check_launcher_version(current_tag=tag, root=ROOT)
            kind = 'pre-release' if is_prerelease(version) else 'stable release'
            assets = ', '.join(release_assets(ROOT))
            extra = f'; launcher {lchk.version}' if lchk else ''
            print(f'ok: {notes.tag} ({kind}) -> "{notes.title}" ({len(notes.pictures)} pictures; assets: {assets}{extra})')
            return 0
        token = os.environ.get('GITHUB_TOKEN')
        if args.command == 'resolve-launcher':
            meta = resolve_launcher(tag, repo=repo, token=token, root=ROOT, dist=args.dist, out_meta=args.out_meta)
            if meta['reused_from']:
                print(f'reused {LAUNCHER_ASSET} ({meta["version"]}) from {meta["reused_from"]} ({meta["sha256"][:12]})')
            else:
                print(f'keeping fresh {LAUNCHER_ASSET} ({meta["version"]}) ({meta["sha256"][:12]})')
            return 0
        if args.command == 'preflight':
            notes, rows = preflight(tag, repo=repo, token=token, root=ROOT, dist=args.dist)
            print(f'preflight ok: {notes.tag} ({len(rows)} assets verified, release does not exist yet)')
            return 0
        rel = publish(tag, repo=repo, token=token, root=ROOT, dist=args.dist)
        print(f'published: {rel.get("html_url") or tag} (prerelease={rel.get("prerelease")})')
        return 0
    except (ValueError, RuntimeError) as e:
        print(f'error: {e}', file=sys.stderr)
        return 1


if __name__ == '__main__':
    sys.exit(main())
