#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Check the release PR and publish only its verified merge on GitHub Actions."""
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import sys
from urllib.error import HTTPError
from urllib.request import Request, urlopen

REPO = 'TitanniOpen/PenguinOps'
MAINTAINER = 17008092
SECTIONS = ('Added', 'Improved', 'Fixed', 'Security and dependency updates', 'Installer and build', 'Upgrade notes')


def require(condition, message):
    if not condition:
        raise ValueError(message)


def api(path, method='GET', data=None):
    upload = isinstance(data, bytes)
    host = 'uploads' if upload else 'api'
    headers = {'Authorization': 'Bearer ' + os.environ['GH_TOKEN'],
               'Content-Type': 'application/octet-stream' if upload else 'application/json'}
    if data is not None and not upload:
        data = json.dumps(data).encode()
    req = Request(f'https://{host}.github.com/repos/{REPO}/{path}', data, headers, method=method)
    try:
        with urlopen(req, timeout=90) as response:
            return json.load(response)
    except HTTPError as error:
        if error.code == 404 and (path == 'releases/latest' or path.startswith('git/ref/tags/')):
            return None
        raise


def check_request(pr, sha, merged, env):
    require(env['GITHUB_REPOSITORY'] == REPO and env['GITHUB_EVENT_NAME'] == 'pull_request',
            'Expected a PenguinOps pull request')
    for side, branch in [('base', 'master'), ('head', 'develop')]:
        require(pr[side]['repo']['full_name'] == REPO and pr[side]['ref'] == branch,
                'Expected local develop into master')
    if merged:
        require(pr['merged'] and pr['merge_commit_sha'] == sha and pr['merged_by']['id'] == MAINTAINER
                and env['GITHUB_ACTOR_ID'] == str(MAINTAINER)
                and env['GITHUB_ACTOR'] == env['GITHUB_TRIGGERING_ACTOR'], 'Unauthorized merge or rerun')


def version_parts(version):
    require(re.fullmatch(r'(0|[1-9][0-9]*)(\.(0|[1-9][0-9]*)){2}', version), 'Expected X.Y.Z')
    return tuple(map(int, version.split('.')))


def check_sections(notes, draft=False):
    blocks = notes.split('\n\n')
    headings = blocks[::2]
    expected = [f'### {name}' for name in SECTIONS if f'### {name}' in headings]
    require(len(blocks) % 2 == 0 and headings == expected,
            'Use the section names, order and spacing in docs/releases/README.md')
    require(all(re.fullmatch(r'- \S.*', line) for body in blocks[1::2] for line in body.split('\n')),
            'Use one nonempty bullet per line in each release section')
    require(draft or headings[-1] == '### Upgrade notes', 'End the release with ### Upgrade notes')


def check_notes(root, version, previous):
    if previous is None:
        require(version == '1.0.0', 'The first release must be 1.0.0')
    else:
        require(version_parts(version) > version_parts(previous), 'Increase VERSION')
    releases = root / 'docs/releases'
    notes = (releases / f'{version}.md').read_text().strip()
    check_sections(notes)
    require((releases / 'unreleased.md').read_text().strip() == '# Unreleased', 'Reset the release draft')
    return notes


def check_files(directory, version):
    packages = [f'penguinops_{version}_all.deb', f'penguinops-{version}.noarch.rpm',
                f'penguinops-{version}.tar.gz']
    names = packages + ['SHA256SUMS']
    require(sorted(p.name for p in directory.iterdir()) == sorted(names), 'Unexpected release contents')
    hashes = {}
    for name in names:
        file = directory / name
        require(file.is_file() and not file.is_symlink(), 'Expected a regular file')
        hashes[name] = hashlib.sha256(file.read_bytes()).hexdigest()
    actual = (directory / 'SHA256SUMS').read_text().splitlines()
    require(sorted(actual) == sorted(f'{hashes[n]}  {n}' for n in packages), 'Invalid SHA256SUMS')
    return hashes


def publish(directory, version, sha, notes, request=api):
    hashes = check_files(directory, version)
    metadata = dict(tag_name=version, name=f'v{version}', target_commitish=sha, body=notes, draft=True)

    def check_target():
        require(request('git/ref/heads/master')['object']['sha'] == sha, 'Superseded merge')
        require(request(f'git/ref/tags/{version}') is None, 'Tag already exists')

    def verified_names(release):
        require(release['author']['login'] == 'github-actions[bot]' and
                all(release[k] == v for k, v in metadata.items()), 'Conflicting release draft')
        seen = set()
        for asset in release['assets']:
            name = asset['name']
            require(name in hashes and name not in seen and asset['state'] == 'uploaded'
                    and asset['digest'] == 'sha256:' + hashes[name], f'Unexpected remote asset {name}')
            seen.add(name)
        return seen

    check_target()
    drafts = [r for r in request('releases?per_page=100') if r['tag_name'] == version]
    require(len(drafts) <= 1, 'Conflicting releases')
    draft = drafts[0] if drafts else request('releases', 'POST', metadata)
    path = f"releases/{draft['id']}"
    uploaded = verified_names(draft)
    for name, digest in hashes.items():
        if name not in uploaded:
            body = (directory / name).read_bytes()
            require(hashlib.sha256(body).hexdigest() == digest, 'File changed before upload')
            request(f'{path}/assets?name={name}', 'POST', body)
    require(verified_names(request(path)) == set(hashes), 'Incomplete release')
    check_target()
    release = request(path, 'PATCH', {'draft': False})
    require(not release['draft'] and request(f'git/ref/tags/{version}')['object']['sha'] == sha,
            'Verify the published release and tag')
    return release['html_url']


def main(mode):
    env = os.environ
    event = json.loads(Path(env['GITHUB_EVENT_PATH']).read_text())
    sha = env['GITHUB_SHA']
    merged = event['action'] == 'closed'
    require(mode == 'check' or (mode == 'publish' and merged), 'Only publish after a merge')
    check_request(event['pull_request'], sha, merged, env)

    def git(*args):
        return subprocess.check_output(['git', *args], text=True).strip()

    require(git('rev-parse', 'HEAD') == sha, 'Unexpected checkout')
    version = Path('VERSION').read_text().strip()
    latest = api('releases/latest')
    previous = latest['tag_name'] if latest else None
    if previous:
        require(git('show', 'HEAD^1:VERSION') == previous, 'Check the previous master release')
    notes = check_notes(Path('.'), version, previous)
    if mode == 'publish':
        check_request(api(f"pulls/{event['number']}"), sha, True, env)
        print(publish(Path('dist'), version, sha, notes))
    else:
        require(api(f'git/ref/tags/{version}') is None, 'Tag already exists')
        print(f'Release candidate {version} checked at {sha}')


if __name__ == '__main__':
    main(sys.argv[1])
