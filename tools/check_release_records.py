"""Check release bookkeeping and local fork snapshots; never change game files."""
import argparse
import hashlib
import json
from pathlib import Path
import re
import subprocess

from build_project_records import meta, toc_for, version

ROOT = Path(__file__).resolve().parents[1]

def git(*args):
    result = subprocess.run(['git', *args], cwd=ROOT, check=True, capture_output=True, encoding='utf-8', errors='replace').stdout
    return result

def check(base):
    errors = []
    project_version = (ROOT / 'VERSION').read_text().strip()
    if not re.fullmatch(r'\d+\.\d+\.\d+', project_version):
        errors.append('VERSION must contain a semantic version such as 1.0.1.')
    notes = (ROOT / 'CHANGELOG.md').read_text(encoding='utf-8')
    if not re.search(r'^## ' + re.escape(project_version) + r' — \d{4}-\d{2}-\d{2}$', notes, re.M):
        errors.append('CHANGELOG.md needs a dated heading for the current VERSION.')
    manifest = json.loads((ROOT / 'addon-manifest.json').read_text())
    if manifest['projectVersion'] != project_version:
        errors.append('Manifest projectVersion differs from VERSION.')
    comparisons = json.loads((ROOT / 'docs/upstream-comparison.json').read_text())
    rows = {item['folder']: item for item in manifest['addons']}
    toc_names = [p.relative_to(ROOT).as_posix() for p in ROOT.glob('*/*.toc') if p.parts[-2] != 'RXPGuides']
    folders = {name.split('/')[0] for name in toc_names}
    for folder in sorted(folders):
        if folder not in rows:
            errors.append(f'{folder}: missing manifest entry.')
            continue
        toc = toc_for(folder, toc_names)
        text = (ROOT / toc).read_text(encoding='utf-8-sig', errors='replace')
        row = rows[folder]
        if version(text) != row['version']:
            errors.append(f'{folder}: manifest addon version is stale.')
        if row['classification'] == 'locally-patched' and meta(text, 'X-Upstream-Version') != row['upstreamVersion']:
            errors.append(f'{folder}: upstream version missing or inconsistent.')
        for item in comparisons.get(folder, {}).get('changes', []):
            file = ROOT / folder / item['file']
            if item['status'] == 'missing':
                if file.exists():
                    errors.append(f'{folder}/{item["file"]}: refresh comparison; file now exists.')
                continue
            if not file.exists():
                errors.append(f'{folder}/{item["file"]}: comparison references absent file.')
                continue
            data = file.read_bytes().replace(b'\r\n', b'\n')
            if hashlib.sha256(data).hexdigest().upper() != item.get('installedSha256'):
                errors.append(f'{folder}/{item["file"]}: refresh upstream comparison after changes.')
    for folder, row in rows.items():
        if row['classification'] != 'excluded' and folder not in folders:
            errors.append(f'{folder}: manifest lists an addon that is no longer installed.')
    tracked = git('ls-files').splitlines()
    for name in tracked:
        if name.startswith(('RXPGuides/', 'WTF/')) or re.fullmatch(r'RXPGuides.*\.(rar|zip)', name, re.I):
            errors.append(f'Excluded content is still tracked: {name}')
    if base and not re.fullmatch('0{40}', base):
        changed = set(git('diff', '--name-only', base).splitlines())
        changed.update(git('ls-files', '--others', '--exclude-standard').splitlines())
        old_tocs = git('ls-tree', '-r', '--name-only', base).splitlines()
        old_folders = {name.split('/')[0] for name in old_tocs if name.count('/') == 1 and name.endswith('.toc') and not name.startswith('RXPGuides/')}
        source_changes = [name for name in changed if '/' in name and name.split('/')[0] in folders | old_folders and Path(name).suffix.lower() not in {'.md', '.txt', '.textile'}]
        if source_changes:
            for required in ('VERSION', 'CHANGELOG.md', 'docs/ADDONS.md', 'addon-manifest.json'):
                if required not in changed:
                    errors.append(f'Addon change requires updating {required} in the same change.')
            prior = subprocess.run(['git', 'show', base + ':VERSION'], cwd=ROOT, capture_output=True, text=True)
            if prior.returncode == 0:
                old_version = prior.stdout.strip()
                if re.fullmatch(r'\d+\.\d+\.\d+', old_version) and tuple(map(int, project_version.split('.'))) <= tuple(map(int, old_version.split('.'))):
                    errors.append('Addon change requires increasing the collection VERSION.')
    return errors

if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--base', default='HEAD', help='Git revision before this change (HEAD for local uncommitted changes).')
    args = parser.parse_args()
    failures = check(args.base)
    if failures:
        print('\n'.join(failures))
        raise SystemExit(1)
    print('Release records, manifest versions, patched-file snapshots and paid-content exclusions pass.')
