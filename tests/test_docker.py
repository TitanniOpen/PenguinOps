#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Behavior tests with isolated command doubles and no host Docker access."""
import copy
import fcntl
import hashlib
import json
import os
from pathlib import Path
import pty
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
SCRIPT = ROOT / 'tools/docker/upgrade_container_image.sh'


def container(name='app', running=True, image='ghcr.io/example/app:stable'):
    return {
        'Id': 'old-' + name, 'Name': '/' + name, 'Image': 'sha256:old',
        'Config': {'Image': image, 'Env': ['SECRET=never-log-this'],
                   'Cmd': ['serve'], 'Entrypoint': ['/app'], 'User': '1000',
                   'Labels': {'com.docker.compose.project': 'example'},
                   'Healthcheck': {'Test': ['CMD', 'true']},
                   'ExposedPorts': {'8080/tcp': {}}},
        'HostConfig': {'NetworkMode': 'example_default', 'AutoRemove': False,
                       'Binds': ['/srv/config:/config:ro,z'],
                       'Mounts': [{'Type': 'volume', 'Source': 'data', 'Target': '/data',
                                   'VolumeOptions': {'NoCopy': True}}],
                       'Tmpfs': {'/tmp': 'size=64m'},
                       'RestartPolicy': {'Name': 'unless-stopped'},
                       'PortBindings': {'8080/tcp': [{'HostPort': '8080'}]}},
        'Mounts': [{'Type': 'bind', 'Source': '/srv/config', 'Destination': '/config', 'RW': False},
                   {'Type': 'volume', 'Name': 'data', 'Destination': '/data', 'RW': True},
                   {'Type': 'volume', 'Name': 'anonymous-id', 'Destination': '/cache', 'RW': True}],
        'NetworkSettings': {'Networks': {'example_default': {
            'Aliases': ['app'], 'IPAMConfig': {'IPv4Address': '172.20.0.5'},
            'IPAddress': '172.20.0.5', 'EndpointID': 'old-endpoint'}}},
        'State': {'Running': running}, 'RestartCount': 0}


class DockerUpdateTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.path = Path(self.tmp.name)
        for tool in ('docker', 'curl'):
            wrapper = self.path / tool
            wrapper.write_text((ROOT / 'tests/docker_mock.py').read_text())
            wrapper.chmod(0o700)
        self.env = dict(os.environ, PATH=str(self.path) + ':' + os.environ['PATH'],
                        TMPDIR=str(self.path), PO_DOCKER_TEST_DIR=str(self.path),
                        PO_DOCKER_STATE_DIR=str(self.path / 'update-state'),
                        DOCKER_HOST='unix://' + str(self.path / 'docker.sock'))
        self.env.pop('DOCKER_CONTEXT', None)
        self.state = {'containers': [container()], 'images': {'ghcr.io/example/app:stable': 'sha256:old'}}
        key = hashlib.sha256(str(self.path / 'docker.sock').encode()).hexdigest()
        self.lock_path = self.path / 'update-state' / f'update-{key}.lock'

    def run_script(self, *args, expected=0, stdin=subprocess.DEVNULL):
        (self.path / 'state.json').write_text(json.dumps(self.state))
        result = subprocess.run(['bash', str(SCRIPT), *args], env=self.env,
                                stdin=stdin, capture_output=True, text=True, timeout=20)
        self.assertEqual(result.returncode, expected, result.stdout + result.stderr)
        self.assertNotIn('never-log-this', result.stdout + result.stderr)
        self.state = json.loads((self.path / 'state.json').read_text())
        log = self.path / 'calls.jsonl'
        self.calls = [json.loads(line) for line in log.read_text().splitlines()] if log.exists() else []
        return result

    def test_recreate_preserves_configuration_and_anonymous_volume(self):
        original = copy.deepcopy(self.state['containers'][0])
        self.run_script('--all', '--unattended')
        new = self.state['containers'][0]
        self.assertEqual(len(self.state['containers']), 1)
        self.assertTrue(new['State']['Running'])
        self.assertEqual(new['Config'], original['Config'])
        self.assertEqual(new['HostConfig']['Binds'], original['HostConfig']['Binds'])
        self.assertEqual(new['HostConfig']['RestartPolicy'], original['HostConfig']['RestartPolicy'])
        mounts = new['HostConfig']['Mounts']
        self.assertEqual(len(mounts), 2)
        self.assertEqual(mounts[0]['VolumeOptions'], {'NoCopy': True})
        self.assertEqual(mounts[1]['Source'], 'anonymous-id')
        self.assertEqual(new['HostConfig']['Tmpfs'], {'/tmp': 'size=64m'})
        network = new['NetworkSettings']['Networks']['example_default']
        self.assertEqual(network['IPAMConfig'], {'IPv4Address': '172.20.0.5'})
        self.assertNotIn('EndpointID', network)
        self.assertNotIn('IPAddress', network)

    def test_stopped_remains_stopped(self):
        self.state['containers'][0]['State']['Running'] = False
        self.run_script('--all', '--unattended')
        self.assertFalse(self.state['containers'][0]['State']['Running'])
        self.assertFalse(any('start' in args for _, args in self.calls))

    def test_anonymous_mount_with_options_reuses_existing_volume(self):
        self.state['containers'][0]['HostConfig']['Mounts'].append(
            {'Type': 'volume', 'Target': '/cache', 'VolumeOptions': {'NoCopy': True}})
        self.run_script('--all', '--unattended')
        mount = self.state['containers'][0]['HostConfig']['Mounts'][1]
        self.assertEqual(mount['Source'], 'anonymous-id')
        self.assertEqual(mount['VolumeOptions'], {'NoCopy': True})

    def test_shared_pull_and_exclusion(self):
        self.state['containers'] += [container('second', False), container('excluded')]
        self.run_script('--all', '--exclude', 'excluded', '--unattended')
        self.assertEqual(sum('pull' in args for _, args in self.calls), 1)
        self.assertEqual(next(c for c in self.state['containers'] if c['Name'] == '/excluded')['Id'], 'old-excluded')

    def test_selection_and_exclusion_use_the_same_identity(self):
        cid = 'ab12' * 16
        self.state['containers'][0]['Id'] = cid
        for selection, exclusion in [(cid, 'app'), ('app', cid), ('app', cid[:12])]:
            with self.subTest(selection=selection, exclusion=exclusion):
                result = self.run_script('--container-name', selection, '--exclude', exclusion, '--unattended')
                self.assertIn('Selected 0 | Excluded 1', result.stdout)
                self.assertEqual(self.state['containers'][0]['Id'], cid)
                self.assertFalse(any('pull' in args for _, args in self.calls))

    def test_ambiguous_exclusion_stops_before_pull(self):
        self.state['containers'].append(container('second'))
        for index, item in enumerate(self.state['containers']):
            item['Id'] = 'a' * 63 + str(index)
        self.run_script('--all', '--exclude', 'a' * 12, '--unattended', expected=1)
        self.assertFalse(any('pull' in args for _, args in self.calls))

    def test_interactive_batch_asks_once_before_pull(self):
        self.env['PO_LANG'] = 'pt-BR'
        self.state['containers'].append(container('second', False))
        master, slave = pty.openpty()
        self.addCleanup(os.close, master)
        self.addCleanup(os.close, slave)
        os.write(master, b'\n')
        self.run_script('--all', stdin=slave, expected=1)
        self.assertFalse(any('pull' in args for _, args in self.calls))
        os.write(master, b's\n')
        self.run_script('--all', stdin=slave)
        self.assertEqual(sum('pull' in args for _, args in self.calls), 1)
        self.assertTrue(all(not c['Id'].startswith('old-') for c in self.state['containers']))

    def test_unchanged_image(self):
        self.state['remote_image'] = 'sha256:old'
        self.run_script('--all', '--unattended')
        self.assertEqual(self.state['containers'][0]['Id'], 'old-app')
        self.assertFalse(any('stop' in args for _, args in self.calls))

    def test_dry_run_never_mutates(self):
        original = copy.deepcopy(self.state)
        self.run_script('--all', '--dry-run')
        self.assertEqual(original, self.state)
        self.assertFalse(self.lock_path.parent.exists())
        self.assertFalse(any('pull' in args or 'POST' in args for _, args in self.calls))

    def test_pull_failure_leaves_original(self):
        self.state['fail_pull'] = 'ghcr.io/example/app:stable'
        original = copy.deepcopy(self.state['containers'])
        self.run_script('--all', '--unattended', expected=1)
        self.assertEqual(original, self.state['containers'])

    def test_local_image_skipped_without_pull_or_mutation(self):
        self.state['containers'] = [container('media-integrity', image='local/media-integrity:20261011')]
        original = copy.deepcopy(self.state)
        result = self.run_script('--all', '--unattended')
        self.assertEqual(original, self.state)
        self.assertIn('Local build image', result.stdout)
        self.assertIn('Failed=0', result.stdout)
        self.assertFalse(any('pull' in args or 'POST' in args for _, args in self.calls))

    def test_local_image_does_not_prevent_registry_update(self):
        local = container('media-integrity', image='local/media-integrity:20261011')
        self.state['containers'].append(copy.deepcopy(local))
        self.run_script('--all', '--unattended')
        self.assertEqual(next(c for c in self.state['containers'] if c['Name'] == '/media-integrity'), local)
        self.assertEqual(next(c for c in self.state['containers'] if c['Name'] == '/app')['Image'], 'sha256:new')
        pulls = [args[-1] for _, args in self.calls if 'pull' in args]
        self.assertEqual(pulls, ['ghcr.io/example/app:stable'])

    def test_rollback_creation_start_and_health_failures(self):
        for flag, value in [('fail_create', True), ('fail_start', True), ('health', 'unhealthy'), ('health', 'starting')]:
            with self.subTest(flag=flag, value=value):
                self.state = {'containers': [container()], 'images': {'ghcr.io/example/app:stable': 'sha256:old'}, flag: value}
                self.run_script('--all', '--unattended', '--health-timeout', '1', expected=1)
                self.assertEqual(len(self.state['containers']), 1)
                old = self.state['containers'][0]
                self.assertEqual(old['Id'], 'old-app')
                self.assertEqual(old['Name'], '/app')
                self.assertTrue(old['State']['Running'])
                self.assertIn('example_default', old['NetworkSettings']['Networks'])

    def test_failure_does_not_prevent_other_updates(self):
        self.state['fail_pull'] = 'ghcr.io/example/app:stable'
        self.state['containers'].append(container('other', False, 'postgres:17-alpine'))
        self.state['images']['postgres:17-alpine'] = 'sha256:old'
        self.run_script('--all', '--unattended', expected=1)
        self.assertEqual(self.state['containers'][0]['Id'], 'old-app')
        self.assertEqual(self.state['containers'][1]['Config']['Image'], 'postgres:17-alpine')
        self.assertEqual(self.state['containers'][1]['Image'], 'sha256:new')

    def test_unsupported_container_rejected_before_pull(self):
        self.state['containers'][0]['HostConfig']['AutoRemove'] = True
        self.run_script('--all', '--unattended', expected=1)
        self.assertFalse(any('pull' in args for _, args in self.calls))

    def test_shared_namespaces_reject_both_sides(self):
        consumer = container('consumer')
        consumer['HostConfig']['NetworkMode'] = 'container:old-app'
        self.state['containers'].append(consumer)
        self.run_script('--all', '--unattended', expected=1)
        self.assertFalse(any('pull' in args for _, args in self.calls))

    def test_failed_recovery_preserves_original_and_stops_batch(self):
        self.state['containers'].append(container('second'))
        self.state['fail_start'] = True
        self.state['fail_restore'] = True
        result = self.run_script('--all', '--unattended', expected=1)
        self.assertIn('Batch stopped', result.stderr)
        self.assertTrue(any(c['Id'] == 'old-app' for c in self.state['containers']))
        self.assertTrue(any(c['Id'] == 'old-second' for c in self.state['containers']))
        pending = list((self.path / 'update-state').glob('pending-*'))
        self.assertEqual(len(pending), 1)
        recovery = json.loads((pending[0] / 'state.json').read_text())
        self.assertEqual(recovery['stage'], 'recovery_pending')

    def test_pending_recovery_blocks_next_run(self):
        pending = self.path / 'update-state' / 'pending-placeholder'
        pending.mkdir(parents=True)
        pending.parent.chmod(0o700)
        key = hashlib.sha256(str(self.path / 'docker.sock').encode()).hexdigest()
        pending.rename(pending.with_name(f'pending-{key}-app'))
        result = self.run_script('--all', '--unattended', expected=1)
        self.assertIn('Recovery pending', result.stderr)
        self.assertFalse(any('pull' in args for _, args in self.calls))

    def test_lost_original_removal_response_keeps_healthy_replacement(self):
        self.state['containers'].append(container('second'))
        self.state['lost_rm_response'] = 'old-app'
        result = self.run_script('--all', '--unattended', expected=1)
        self.assertIn('Batch stopped', result.stderr)
        remaining = {c['Id']: c for c in self.state['containers']}
        self.assertEqual(set(remaining), {'new-app', 'old-second'})
        self.assertTrue(remaining['new-app']['State']['Running'])
        pending = next(self.lock_path.parent.glob('pending-*/state.json'))
        recovery = json.loads(pending.read_text())
        self.assertEqual(recovery['stage'], 'recovery_pending')
        self.assertEqual(recovery['replacement_id'], 'new-app')
        self.assertEqual(recovery['original_id'], 'old-app')
        failure = json.loads((pending.parent / 'failure.json').read_text())
        self.assertEqual(failure['reason'], 'original_removal_unconfirmed')

    def test_missing_original_prevents_removing_replacement_during_rollback(self):
        self.state.update(fail_start=True, missing_original='old-app')
        result = self.run_script('--all', '--unattended', expected=1)
        self.assertIn('Batch stopped', result.stderr)
        self.assertEqual([c['Id'] for c in self.state['containers']], ['new-app'])
        self.assertFalse(any('rm' in args for _, args in self.calls))

    def test_successful_rollback_keeps_diagnostics_without_pending_state(self):
        self.state['fail_start'] = True
        result = self.run_script('--all', '--unattended', expected=1)
        self.assertIn('Reverted', result.stdout)
        attempts = list((self.path / 'update-state').glob('attempt-*-reverted'))
        self.assertEqual(len(attempts), 1)
        self.assertTrue((attempts[0] / 'failure.json').exists())
        self.assertNotIn('never-log-this', (attempts[0] / 'original.json').read_text())
        self.assertEqual(list((self.path / 'update-state').glob('pending-*')), [])

    def test_automatic_health_window_uses_effective_configuration(self):
        health = self.state['containers'][0]['Config']['Healthcheck']
        health.update({'Interval': 120_000_000_000, 'Timeout': 3_000_000_000,
                       'StartPeriod': 5_000_000_000, 'Retries': 5})
        result = self.run_script('--all', '--unattended')
        self.assertIn('Estimate: 650s', result.stdout)

    def test_no_healthcheck_observes_running_container(self):
        self.state['containers'][0]['Config'].pop('Healthcheck')
        self.run_script('--all', '--unattended')
        self.assertEqual(self.state['containers'][0]['Id'], 'new-app')

    def test_pinned_digest_kept(self):
        reference = 'registry.example.com/app@sha256:' + 'a' * 64
        self.state['containers'][0]['Config']['Image'] = reference
        self.state['images'][reference] = 'sha256:old'
        self.state['remote_image'] = 'sha256:old'
        self.run_script('--all', '--unattended')
        self.assertTrue(any(args[-2:] == ['pull', reference] for _, args in self.calls))
        self.assertEqual(self.state['containers'][0]['Id'], 'old-app')

    def test_explicit_selection_deduplicated(self):
        result = self.run_script('--container-name', 'app', '--container-name', 'app',
                                 '--container-name', 'old-app', '--unattended')
        self.assertIn('Selected 1', result.stdout)
        self.assertEqual(sum('pull' in args for _, args in self.calls), 1)

    def test_missing_container(self):
        self.run_script('--container-name', 'missing', '--unattended', expected=1)

    def test_arguments_and_no_prompts(self):
        for args in [[], ['--unattended'], ['--all'], ['--container-name'],
                     ['--all', '--run-dry'],
                     ['--all', '--container-name', 'app'], ['--health-timeout', '0'],
                     ['--container-name', '-q', '--unattended']]:
            with self.subTest(args=args):
                self.run_script(*args, expected=2)

    def test_lock(self):
        self.lock_path.parent.mkdir(parents=True)
        self.lock_path.parent.chmod(0o700)
        with self.lock_path.open('a') as lock:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
            self.run_script('--all', '--unattended', expected=1)
        self.assertFalse(any('pull' in args for _, args in self.calls))

    def test_remote_context_rejected(self):
        self.env['DOCKER_HOST'] = 'ssh://example.com'
        self.run_script('--all', '--unattended', expected=1)
        self.assertEqual(self.calls, [])


if __name__ == '__main__':
    unittest.main()
