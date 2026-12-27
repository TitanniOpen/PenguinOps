#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Exercise release decisions without GitHub access or credentials."""
import hashlib
from pathlib import Path
import sys
import tempfile
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'packaging'))
import release

SAMPLE = '### Added\n\n- Download a portable archive.\n\n### Upgrade notes\n\n- Keep the extracted files together.'


class ReleaseTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.dist = self.root / 'dist'
        self.dist.mkdir()
        self.names = ['penguinops_1.2.0_all.deb', 'penguinops-1.2.0.noarch.rpm', 'penguinops-1.2.0.tar.gz']
        checksums = ''
        for name in self.names:
            (self.dist / name).write_bytes(name.encode())
            checksums += f'{hashlib.sha256(name.encode()).hexdigest()}  {name}\n'
        (self.dist / 'SHA256SUMS').write_text(checksums)
        self.draft = None
        self.uploads = []
        self.tag = None
        self.head = 'merge'

    def test_only_local_maintainer_merge_can_publish(self):
        pr = dict(base={'repo': {'full_name': release.REPO}, 'ref': 'master'},
                  head={'repo': {'full_name': release.REPO}, 'ref': 'develop'},
                  merged=True, merge_commit_sha='merge', merged_by={'id': 17008092})
        env = dict(GITHUB_REPOSITORY=release.REPO, GITHUB_EVENT_NAME='pull_request',
                   GITHUB_ACTOR='anderbytes', GITHUB_TRIGGERING_ACTOR='anderbytes', GITHUB_ACTOR_ID='17008092')
        release.check_request(pr, 'merge', True, env)
        for change in [dict(merged=False), dict(merge_commit_sha='old'), dict(merged_by={'id': 99}),
                       dict(head={'repo': {'full_name': 'fork/project'}, 'ref': 'develop'}),
                       dict(head={**pr['head'], 'ref': 'other'}), dict(base={**pr['base'], 'ref': 'other'})]:
            with self.subTest(change=change), self.assertRaises(ValueError):
                release.check_request({**pr, **change}, 'merge', True, env)
        for key in env:
            with self.subTest(key=key), self.assertRaises(ValueError):
                release.check_request(pr, 'merge', True, {**env, key: 'other'})

    def test_first_release_is_1_0_0(self):
        folder = self.root / 'docs/releases'
        folder.mkdir(parents=True)
        (folder / 'unreleased.md').write_text('# Unreleased\n')
        (folder / '1.0.0.md').write_text(SAMPLE)
        release.check_notes(self.root, '1.0.0', None)
        for version in ('0.0.0', '0.9.0', '1.0.1', '2.0.0'):
            with self.subTest(version=version), self.assertRaisesRegex(ValueError, 'first release'):
                release.check_notes(self.root, version, None)

    def test_version_and_notes(self):
        folder = self.root / 'docs/releases'
        folder.mkdir(parents=True)
        draft = folder / 'unreleased.md'
        draft.write_text('# Unreleased\n')
        notes = folder / '1.10.0.md'
        notes.write_text(SAMPLE)
        self.assertEqual(release.check_notes(self.root, '1.10.0', '1.9.9'), notes.read_text().strip())
        for version in ('1.9.8', '1.9.9', '1.09.10', '2.0', 'v2.0.0', '2.0.0-rc1'):
            with self.subTest(version=version), self.assertRaises(ValueError):
                release.check_notes(self.root, version, '1.9.9')
        draft.write_text('# Unreleased\n- Still pending')
        with self.assertRaises(ValueError):
            release.check_notes(self.root, '1.10.0', '1.9.9')
        draft.write_text('# Unreleased')
        notes.write_text('### Added\n')
        with self.assertRaises(ValueError):
            release.check_notes(self.root, '1.10.0', '1.9.9')

    def test_repository_release_notes(self):
        folder = Path(__file__).resolve().parents[1] / 'docs/releases'
        for notes in folder.glob('[0-9]*.md'):
            with self.subTest(file=notes.name):
                release.check_sections(notes.read_text().strip())
        title, _, body = (folder / 'unreleased.md').read_text().strip().partition('\n\n')
        self.assertEqual(title, '# Unreleased')
        if body:
            release.check_sections(body, draft=True)

    def test_sdrive_sections(self):
        change = '### Fixed\n\n- Restored SSH access.\n\n'
        release.check_sections(change.strip(), draft=True)
        release.check_sections(SAMPLE.replace('### Upgrade notes', change + '### Upgrade notes'))
        for notes in ('# v1.0.0\n\n' + SAMPLE, SAMPLE.replace('Added', 'Highlights'),
                      change + SAMPLE, SAMPLE + '\n\n' + SAMPLE, change.strip(),
                      SAMPLE.replace('### Added\n\n', '### Added\n'),
                      SAMPLE.replace('- Download', '* Download'), SAMPLE.replace('- Download a portable archive.', '')):
            with self.subTest(notes=notes), self.assertRaises(ValueError):
                release.check_sections(notes)

    def request(self, path, method='GET', data=None):
        if path == 'git/ref/heads/master':
            return {'object': {'sha': self.head}}
        if path == 'git/ref/tags/1.2.0':
            return self.tag
        if path == 'releases?per_page=100':
            return [self.draft] if self.draft else []
        if path == 'releases' and method == 'POST':
            self.assertIsNone(self.draft)
            self.draft = dict(data, id=17, author={'login': 'github-actions[bot]'}, assets=[])
            return self.draft
        if path.startswith('releases/17/assets?name=') and method == 'POST':
            name = path.partition('=')[2]
            self.uploads.append(name)
            self.draft['assets'].append(dict(name=name, state='uploaded',
                                             digest='sha256:' + hashlib.sha256(data).hexdigest()))
            return
        self.assertEqual(path, 'releases/17')
        if method == 'PATCH':
            self.assertEqual(data, {'draft': False})
            self.assertEqual(len(self.draft['assets']), 4)
            self.tag = {'object': {'sha': self.draft['target_commitish']}}
            self.draft.update(draft=False, html_url='https://example.invalid/release')
        return self.draft

    def publish(self, request=None):
        release.publish(self.dist, '1.2.0', 'merge', SAMPLE, request or self.request)

    def interrupt(self):
        def fail(path, *args):
            if path.endswith(self.names[1]):
                raise TimeoutError
            return self.request(path, *args)
        with self.assertRaises(TimeoutError):
            self.publish(fail)
        self.assertTrue(self.draft['draft'])

    def test_failed_upload_resumes_only_missing_assets(self):
        self.interrupt()
        self.publish()
        self.assertEqual(self.uploads, self.names + ['SHA256SUMS'])
        self.assertFalse(self.draft['draft'])
        self.assertEqual(self.draft['name'], 'v1.2.0')
        self.assertEqual(self.draft['body'], SAMPLE)
        self.assertEqual(self.tag['object']['sha'], 'merge')
        with self.assertRaises(ValueError):
            self.publish()

    def test_conflicting_drafts_are_blocked(self):
        self.interrupt()
        for field, value in [('author', {'login': 'other'}), ('target_commitish', 'other'), ('body', 'other')]:
            original = self.draft[field]
            self.draft[field] = value
            with self.subTest(field=field), self.assertRaises(ValueError):
                self.publish()
            self.draft[field] = original
        self.draft['assets'][0]['digest'] = 'sha256:wrong'
        with self.assertRaises(ValueError):
            self.publish()
        self.assertEqual(self.uploads, self.names[:1])

    def test_head_moved_during_upload(self):
        def move_head(path, *args):
            if path == 'releases/17':
                self.head = 'new'
            return self.request(path, *args)
        with self.assertRaises(ValueError):
            self.publish(move_head)
        self.assertTrue(self.draft['draft'])
        self.assertIsNone(self.tag)

    def test_unexpected_or_corrupted_files_block_draft(self):
        extra = self.dist / 'extra.pem'
        extra.touch()
        with self.assertRaises(ValueError):
            self.publish()
        extra.unlink()
        (self.dist / self.names[0]).write_text('changed')
        with self.assertRaises(ValueError):
            self.publish()
        self.assertIsNone(self.draft)


if __name__ == '__main__':
    unittest.main()
