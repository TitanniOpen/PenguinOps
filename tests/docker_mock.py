#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Stateful Docker CLI/HTTP double. Never contacts a Docker daemon."""
import json
import os
import sys
from pathlib import Path

root = Path(os.environ['PO_DOCKER_TEST_DIR'])
state_path = root / 'state.json'
state = json.loads(state_path.read_text())
args = sys.argv[1:]
kind = Path(sys.argv[0]).name
with (root / 'calls.jsonl').open('a') as log:
    log.write(json.dumps([kind, args]) + '\n')


def save():
    state_path.write_text(json.dumps(state))


def find(name):
    for c in state['containers']:
        if c['Id'] == name or c['Name'].lstrip('/') == name:
            return c
    sys.exit(1)


if kind == 'docker':
    if args[:1] == ['--host']:
        args = args[2:]
    if args == ['context', 'show']:
        print('default')
    elif args[:2] == ['context', 'inspect']:
        print('unix:///tmp/po-test.sock')
    elif args == ['info']:
        pass
    elif args == ['ps', '-aq', '--no-trunc']:
        for c in state['containers']:
            print(c['Id'])
    elif args[0] == 'inspect':
        args = args[1:]
        if args[:2] == ['--type', 'container']:
            args = args[2:]
        if '--format' in args:
            print(find(args[0])['Image'])
        else:
            print(json.dumps([find(name) for name in args]))
    elif args[:2] == ['image', 'inspect']:
        print(state['images'][args[2]])
    elif args[0] == 'pull':
        if state.get('fail_pull') == args[1]:
            sys.exit(1)
        state['images'][args[1]] = state.get('remote_image', 'sha256:new')
        save()
    elif args[0] == 'stop':
        find(args[1])['State']['Running'] = False
        save()
    elif args[0] == 'rename':
        if state.get('fail_restore') and args[2] == 'app':
            sys.exit(1)
        find(args[1])['Name'] = '/' + args[2]
        save()
    elif args[:2] == ['network', 'disconnect']:
        find(args[3])['NetworkSettings']['Networks'].pop(args[2])
        save()
    elif args[0] == 'start':
        c = find(args[1])
        if c['Id'].startswith('new') and state.get('fail_start'):
            if state.get('missing_original'):
                state['containers'].remove(find(state['missing_original']))
                save()
            sys.exit(1)
        c['State']['Running'] = True
        health = state.get('health', 'healthy') if c['Id'].startswith('new') else state.get('restore_health', 'healthy')
        c['State']['Health'] = {'Status': health}
        save()
    elif args[0] == 'rm':
        c = find(args[-1])
        state['containers'].remove(c)
        save()
        if state.get('lost_rm_response') == c['Id']:
            sys.exit(1)
    else:
        raise AssertionError(args)
elif kind == 'curl':
    url = next(a for a in args if a.startswith('http://'))
    if url.endswith('/version'):
        print(json.dumps({'ApiVersion': '1.47'}))
    elif '/containers/create?' in url:
        from urllib.parse import parse_qs, urlsplit
        if state.get('fail_create'):
            sys.exit(22)
        data = args[args.index('--data-binary') + 1]
        payload = json.loads(Path(data[1:]).read_text())
        state['last_payload'] = payload
        name = parse_qs(urlsplit(url).query)['name'][0]
        config = {k: v for k, v in payload.items() if k not in ('HostConfig', 'NetworkingConfig')}
        c = {'Id': 'new-' + name, 'Name': '/' + name,
             'Image': state['images'][config['Image']], 'Config': config,
             'HostConfig': payload['HostConfig'], 'Mounts': [],
             'NetworkSettings': {'Networks': payload['NetworkingConfig']['EndpointsConfig']},
             'State': {'Running': False}, 'RestartCount': 0}
        state['containers'].append(c)
        save()
        print(json.dumps({'Id': c['Id']}))
    elif '/networks/' in url and url.endswith('/connect'):
        from urllib.parse import unquote
        net = unquote(url.split('/networks/')[1].split('/')[0])
        data = json.loads(args[args.index('--data-binary') + 1])
        find(data['Container'])['NetworkSettings']['Networks'][net] = data['EndpointConfig']
        save()
    else:
        raise AssertionError(args)
else:
    raise AssertionError(kind)
