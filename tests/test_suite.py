#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Public entry points, interactive navigation and isolated file operations."""
import fcntl
import os
from pathlib import Path
import pty
import re
import shutil
import struct
import subprocess
import tarfile
import tempfile
import termios
import unicodedata
import unittest

ROOT = Path(__file__).resolve().parents[1]
LANGUAGES = 'en-US pt-BR es de fr it zh-CN'.split()
MENU = 'bin/po-menu.sh'
SERVER = 'bin/po-server.sh'
CLEAN = 'tools/backup/backup_clean.sh'
CA = 'tools/certificates/generate_ca.sh'
CLIENT = 'tools/certificates/generate_client_keys.sh'
LATEST = 'tools/certificates/letsencrypt_create_latest_files.sh'


class SuiteTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory(prefix='penguin ops ')
        self.addCleanup(temp.cleanup)
        self.path = Path(temp.name)

    def bash(self, *args, stdin='', ok=True, **env):
        result = subprocess.run(['bash', *args], input=stdin, text=True, cwd=ROOT,
                                env={**os.environ, 'PO_LANG': 'en-US', 'HOME': str(self.path), **env},
                                capture_output=True, timeout=12)
        self.assertEqual(result.returncode == 0, ok, result.stdout + result.stderr)
        self.assertNotIn('unbound variable', result.stderr)
        return result.stdout

    def test_locales_and_commands(self):
        reference = {}
        commands = []
        for lang in LANGUAGES:
            lines = (ROOT / 'locales' / f'{lang}.tsv').read_text().splitlines()
            data = dict(line.split('\t') for line in lines)
            self.assertEqual(len(lines), len(data))
            self.assertTrue(all(value.strip() and '▁' not in value for value in data.values()))
            self.assertIn('CONFIRM', data['confirm'])
            self.assertIn('CONFIRM', data['timer'])
            for row in ('overview review selfcheck language', 'previous next server',
                        'previous next favorites print_catalog', 'previous next favorites all'):
                keys = [data['key_' + name] for name in row.split()]
                self.assertTrue(all(re.fullmatch('[A-Z]', key) for key in keys), (lang, keys))
                self.assertEqual(len(keys), len(set(keys)), (lang, keys))
            self.assertNotEqual(data['yes'][0], data['no'][0])
            self.assertEqual(data.keys(), (reference or data).keys())
            reference = data
            shown = self.bash(SERVER, '--lang', lang, '--all')
            listed = shown.splitlines()
            self.assertIn(data['list_only'], shown)
            self.assertEqual(len(re.findall(r'^\[\d+\] ', shown, re.M)), 196)
            actual = [listed[i+1] for i, line in enumerate(listed) if line == data['command']]
            self.assertEqual(len(actual), 196)
            self.assertEqual(commands or actual, actual)
            commands = actual
        self.bash(MENU, '--lang', '../../invalid', ok=False)
        self.bash(SERVER, '--search', 'ssh', '--run', ok=False)

    def test_launcher_outside_checkout_and_registered_path(self):
        launcher = self.path / 'penguinops'
        launcher.symlink_to(ROOT / 'penguinops')
        env = dict(os.environ, PATH=f'{self.path}:{os.environ["PATH"]}', PO_LANG='en-US', NO_COLOR='1')
        for args, status, text in [(['--lang', 'pt-BR', '--help'], 0, 'penguinops [--lang'),
                                   (['--search', 'SSH'], 0, 'SSH'),
                                   (['--search', 'SSH', '--bogus'], 2, '--bogus')]:
            result = subprocess.run(['penguinops', *args], cwd=self.path, env=env, input='0\n',
                                    capture_output=True, timeout=10, text=True)
            self.assertEqual(result.returncode, status, result.stderr)
            self.assertIn(text, result.stdout + result.stderr)
        check = self.bash('checks/selfcheck.sh', PATH=env['PATH'])
        self.assertNotIn('outside PATH', check)
        launcher.unlink()
        launcher.symlink_to('/bin/true')
        self.assertIn('outside PATH', self.bash('checks/selfcheck.sh', PATH=str(self.path) + ':/usr/bin'))

    def test_terminal_and_navigation(self):
        output = self.bash(MENU, stdin='invalid\nL\n2\n3\n1\n/0\n0\n0\n', COLUMNS='42')
        self.assertIn('Invalid input', output)
        self.assertIn('Segurança', output)
        self.assertNotIn('\x1b', output)
        self.assertIn('-' * 42 + '\n', output)
        self.assertIn('System overview', self.bash(MENU, '--search', 'overview'))
        self.assertIn('Podman', self.bash(MENU, '--search', 'podman'))
        self.assertIn('CPU', self.bash(MENU, '--overview'))
        master, slave = pty.openpty()
        try:
            for term, no_color, colored in [('xterm-256color', '', True), ('dumb', '', False), ('xterm', '1', False)]:
                result = subprocess.run(['bash', MENU, '--help'], cwd=ROOT, stdout=slave,
                                        env={**os.environ, 'TERM': term, 'NO_COLOR': no_color, 'FORCE_COLOR': ''},
                                        stdin=subprocess.DEVNULL, timeout=5)
                self.assertEqual(result.returncode, 0)
                help_text = os.read(master, 4096).decode()
                self.assertEqual('\x1b[' in help_text, colored)
                self.assertNotIn('╭', help_text)
                self.assertNotIn('Review shortcuts', help_text)
        finally:
            os.close(slave)
            os.close(master)

    def test_automatic_ssh_terminal_size(self):
        master, slave = pty.openpty()
        self.addCleanup(os.close, master)
        self.addCleanup(os.close, slave)
        fcntl.ioctl(slave, termios.TIOCSWINSZ, struct.pack('HHHH', 18, 42, 0, 0))
        env = dict(os.environ, TERM='xterm-256color', LC_ALL='C.UTF-8', NO_COLOR='1')
        env.pop('COLUMNS', None)
        env.pop('LINES', None)
        for lang in LANGUAGES:
            catalog = dict(row.split('\t') for row in (ROOT / 'locales' / f'{lang}.tsv').read_text().splitlines())
            script = '''source bin/po-menu.sh
po_command_exists() { [[ $1 != docker && $1 != podman ]]; }
po_submenu containers'''
            subprocess.run(['bash', '-c', script], cwd=ROOT, env={**env, 'PO_LANG': lang},
                           stdin=subprocess.DEVNULL, stdout=slave, timeout=5, check=True)
            screen = os.read(master, 4096).decode()
            self.assertIn(f'[{catalog["tag_unavailable"]}]', screen)
            self.assertLessEqual(len(screen.splitlines()) + 1, 18, screen)
            for command in ('checks/security.sh', SERVER):
                with self.subTest(lang=lang, command=command):
                    subprocess.run(['bash', command, '--menu', '--lang', lang, '--no-confirms'],
                                   cwd=ROOT, env=env, stdin=subprocess.DEVNULL, stdout=slave, timeout=5, check=True)
                    screen = os.read(master, 4096).decode()
                    self.assertIn(f'[{catalog["key_next"]}] {catalog["next"]}', screen)
                    header, body = screen.split('╰')
                    self.assertIn('[--no-confirms]', header)
                    purpose = catalog['screen_security' if command == 'checks/security.sh' else 'screen_server']
                    self.assertIn(purpose.replace(' ', ''), ''.join(header.replace('│', '').split()))
                    self.assertNotIn(purpose, body)
                    for line in screen.splitlines():
                        width = sum(2 if unicodedata.east_asian_width(c) in 'WF' else 1 for c in line)
                        self.assertLessEqual(width, 42)
                    self.assertLessEqual(len(screen.splitlines()) + 1, 18)

    def test_menu_layouts(self):
        script = r'''source bin/po-menu.sh
po_host() { echo demo; }
po_overview() { po_rule; }
po_main_menu <<<0
for area in security backup containers certificates linux; do
  po_submenu "$area" <<<0
done
po_print_sudo_menu
bash bin/po-server.sh --menu <<<$'2\n5\n0\n0\n0' '''
        for lang in LANGUAGES:
            catalog = dict(row.split('\t') for row in (ROOT / 'locales' / f'{lang}.tsv').read_text().splitlines())
            for width, height in [(42, 18), (80, 24), (120, 36)]:
                with self.subTest(lang=lang, width=width):
                    result = self.bash('-c', script, PO_LANG=lang, COLUMNS=str(width), LINES=str(height),
                                       LC_ALL='C' if width == 42 else 'C.UTF-8',
                                       NO_COLOR='1' if width == 80 else '', FORCE_COLOR='1')
                    self.assertEqual('\x1b[' in result, width != 80)
                    self.assertNotIn('╭', result)
                    self.assertNotIn(catalog['screen_security'], result)
                    plain = re.sub(r'\x1b\[[0-9;]*m', '', result)
                    for line in plain.splitlines():
                        length = sum(2 if unicodedata.east_asian_width(c) in 'WF' else 1 for c in line)
                        self.assertLessEqual(length, width, line)
                    for tag in ('read', 'sudo', 'change', 'simulate', 'delete', 'link', 'guided'):
                        self.assertIn(f'[{catalog["tag_" + tag]}]', plain)
                    self.assertEqual(catalog['hint_server'] in plain, width >= 80)
                    self.assertNotIn('[sudo/change]', plain)
                    self.assertNotIn('[all/all]', plain)

    def test_all_numbered_routes_and_shortcuts(self):
        groups = [
            'review onboarding summary admin sudo sshd ssh firewall fail2ban docker packages updates',
            'folder home etc single_volume volumes cleanup routine',
            'inspect_docker inspect_podman docker simulate one upgrade single_volume volumes',
            'status renew install latest ca client ssh',
            'autorun bashrc bash_aliases',
        ]
        answers = ['1']
        for area, items in enumerate(groups, 2):
            answers += [str(area), *(str(i+1) for i in range(len(items.split()))), '0']
        answers += ['o', 'R', 'i', '?', '0']
        output = self.bash('-c', '''source bin/po-menu.sh
po_host() { :; }
po_overview() { :; }
po_open() { echo "OPEN $1"; }
po_main_menu''', stdin='\n'.join(answers) + '\n', LINES='24', COLUMNS='80')
        self.assertEqual(re.findall(r'^OPEN (.+)$', output, re.M),
                         ['browse', *' '.join(groups).split(), 'overview', 'review', 'selfcheck'])
        self.assertIn('--no-confirms', output)

    def test_search_and_shared_destinations(self):
        def search(query):
            return self.bash(MENU, '--lang', 'pt-BR', '--search', query, stdin='0\n', COLUMNS='120', LINES='36')

        self.assertIn('Instalar Certbot', search('ceRTboT'))
        self.assertIn('Atualizar cópias de certificados', search('_last.pem'))
        self.assertIn('Revisar configuração do SSH', search('sshd_config'))
        docker = search('Docker')
        self.assertEqual(docker.count('Auditar segurança do Docker'), 1)
        self.assertEqual(docker.count('Salvar um volume Docker'), 1)
        self.assertNotIn('[Atalho]', docker)
        self.assertEqual(search('ssh').count('Gerar par de chaves SSH'), 1)
        for area in ('2', '5'):
            output = self.bash(MENU, '--lang', 'pt-BR', stdin=f'{area}\n7\n/0\n0\n0\n', COLUMNS='120')
            self.assertIn('Certificados e chaves > Gerar par de chaves SSH', output)
            self.assertNotIn('generate_ssh_keys.sh', output)
        (self.path / 'podman').symlink_to('/bin/false')
        output = self.bash(MENU, '--no-confirms', stdin='4\n2\n0\n0\n0\n', COLUMNS='80',
                           PATH=f'{self.path}:{os.environ["PATH"]}')
        self.assertIn('Containers > Podman  (1-4 / 4)', output)
        self.assertIn('[--no-confirms]', output)

    def test_small_security_menu_pages_and_sudo(self):
        result = self.bash('checks/security.sh', '--lang', 'pt-BR', '--menu',
                           stdin='p\na\n5\n0\n0\n', LINES='18', COLUMNS='42')
        self.assertIn('12  Verificar e aplicar atualizações', result)
        self.assertIn('GRUPOS ADMINISTRATIVOS', result)
        self.assertIn('REGRAS SUDOERS', result)
        self.assertNotIn('Entrada inválida', result)

    def test_missing_tools_block_standalone_scripts_before_writes(self):
        # Keep only the bootstrap commands. No real package manager or sudo is on PATH.
        bootstrap = ['bash', 'cat', 'dirname']
        for command in bootstrap:
            (self.path / command).symlink_to('/usr/bin/' + command)
        cases = [
            (CA, 'openssl', ['--name', 'demo', '--output-dir', self.path]),
            ('tools/ssh/generate_ssh_keys.sh', 'ssh-keygen', ['--name', 'demo', '--output-dir', self.path]),
            ('tools/backup/backup_home_folder.sh', 'tar', ['--target-dir', self.path, '--output-dir', self.path]),
            ('tools/docker/upgrade_container_image.sh', 'docker', ['--all', '--dry-run']),
            ('tools/certificates/certbot_renew_certificates.sh', 'certbot', []),
        ]
        for script, tool, args in cases:
            with self.subTest(script=script):
                env = dict(PATH=str(self.path), PO_LANG='en-US', HOME=str(self.path), PO_DEP_MODE='menu')
                self.assertIn('Usage', self.bash(script, '--help', PATH=str(self.path)))
                result = subprocess.run(['bash', script, *args], cwd=ROOT, env=env, input='yes\n',
                                        text=True, capture_output=True, timeout=5)
                self.assertEqual(result.returncode, 1, result.stderr)
                self.assertIn('Missing dependency', result.stderr)
                self.assertIn(tool, result.stderr)
                self.assertNotIn('command not found', result.stderr)
                self.assertNotIn('Install now?', result.stdout + result.stderr)
        self.assertEqual(sorted(p.name for p in self.path.iterdir()), bootstrap)

    def test_review_and_summary_share_session(self):
        output = self.bash('-c', '''source bin/po-menu.sh
po_run_named_module() {
  [[ $1 == all ]] || exit 1
  po_sec_result review ADEQUADO SSH sample-result
}
po_host() { :; }
po_overview() { :; }
po_main_menu''', stdin='R\n2\n3\nn\n0\n0\n')
        self.assertEqual(output.count('sample-result'), 3)
        self.assertNotIn('Press Enter', output)
        self.assertNotIn('Invalid input', output)

    def test_selfcheck_reports_missing_files_to_automation(self):
        for folder in ('bin', 'checks', 'lib', 'locales'):
            (self.path / folder).symlink_to(ROOT / folder)
        shutil.copytree(ROOT / 'tools', self.path / 'tools', ignore=shutil.ignore_patterns('backup_routine.sh'))
        check = self.path / 'checks/selfcheck.sh'
        result = subprocess.run(['bash', check], env=dict(os.environ, PO_LANG='en-US', NO_COLOR='1'),
                                capture_output=True, text=True, timeout=10)
        self.assertIn('FAIL 1', result.stdout)
        self.assertIn('backup_routine.sh', result.stdout)
        self.assertEqual(result.returncode, 1)
        self.assertIn('FAIL 0', self.bash('checks/selfcheck.sh'))

    def test_menu_backup_uses_literal_arguments(self):
        src = self.path / 'data'
        src.mkdir()
        path = 'a file; $(false).txt'
        (src / path).write_text('test')
        self.bash(MENU, stdin=f'3\n1\n{src}\n{self.path}\nmenu report\n*.txt\n0\n0\n')
        with tarfile.open(next(self.path.glob('*menu report.tar.gz'))) as archive:
            self.assertEqual(archive.getnames(), [path])

    def test_server_session_favorites_and_search(self):
        output = self.bash(SERVER, '--menu', stdin='/\nsmartctl\nf 1\n0\nf\n0\n0\n')
        self.assertIn('* SMART status of sda', output)
        self.assertIn('(1-1 / 1)', output)

    def test_localized_select_all(self):
        script = '''source checks/server.sh
po_server_execute_selection() { echo "SELECT $*"; }
main --menu --module logs --effect change'''
        choices = ['a', 't', 'q', 'All', 'TODOS', 'Alle', 'Tout', 'Tutti', '全部']
        for lang in LANGUAGES:
            with self.subTest(lang=lang):
                data = dict(row.split('\t') for row in (ROOT / 'locales' / f'{lang}.tsv').read_text().splitlines())
                for choice in [*choices, data['key_next'], data['key_previous']]:
                    output = self.bash('-c', script, PO_LANG=lang, LINES='24', COLUMNS='80', stdin=choice + '\n0\n')
                    valid = choice.lower() in (data['key_all'].lower(), data['all'].lower())
                    self.assertIn(f'[{data["key_all"]}] {data["all"]}', output)
                    self.assertNotIn(f'[{data["key_next"]}]', output)
                    self.assertEqual('SELECT 0 1 2' in output, valid, choice)
                    self.assertEqual(data['invalid'] in output, not valid, choice)

    def test_exact_confirmation_all_languages(self):
        self.bash('-c', r'''source checks/security.sh
LC_ALL=C.UTF-8
for lang in "${PO_LANGUAGES[@]}"; do
  po_language "$lang" || exit 1
  for no in CONFIRMAR confirm "CONFIRM " yes ""; do
    if po_confirm_critical_action test <<<"$no"; then exit 1; fi
  done
  po_confirm_critical_action test <<<CONFIRM || exit 1
  po_confirm_action test <<<"${M[yes]:0:1}" || exit 1
  if po_confirm_action test <<<""; then exit 1; fi
  foreign=yes
  if [[ $lang == en-US ]]; then foreign=sim; fi
  for ask in po_ask_yes_no po_sec_ask; do
    "$ask" test <<<"${M[yes]^^}" || exit 1
    if "$ask" test <<<"${M[no]}"$'\n'"${M[yes]}"; then exit 1; fi
    if "$ask" test <<<"$foreign"$'\n'"${M[no]}"; then exit 1; fi
    "$ask" test <<<$'nao\n'"${M[yes]}" || exit 1
  done
done''')

    def test_backup_filenames_exclusions_and_private_archives(self):
        src = self.path / 'source'
        src.mkdir()
        (src / '- tricky\nname.txt').write_text('kept')
        (src / '.cache').mkdir()
        (src / '.cache/skip').write_text('cache')
        (src / 'large').write_bytes(b'a' * 1100000)
        self.bash('tools/backup/backup_generico.sh', '--sourcefolder', src, '--outputfolder', self.path,
                  '--filename', 'daily report', '--consider-files', '*.txt')
        archive = next(self.path.glob('*_penguinops_daily report.tar.gz'))
        self.assertEqual(archive.stat().st_mode & 0o777, 0o600)
        with tarfile.open(archive) as backup:
            self.assertEqual(backup.getnames(), ['- tricky\nname.txt'])
        output = src / 'Backups'
        output.mkdir()
        legacy = output / '2000-01-01T00-00-00Z_D_penguinops_old.tar.gz'
        legacy.touch()
        self.bash('tools/backup/backup_routine.sh', '--home-dir', src, '--skip-docker', '--skip-etc')
        self.assertTrue(legacy.exists())
        with tarfile.open(next((output / 'User_home').glob('*.tar.gz'))) as backup:
            self.assertIn('./large', backup.getnames())
            self.assertFalse(any('Backups' in n or '.cache' in n for n in backup.getnames()))

    def test_retention_is_opt_in(self):
        name = '2000-01-01T01-00-00Z_D_penguinops_a.tar.gz'
        eligible = self.path / name
        protected = ['2000-01-01_D_manual.tar.gz', name.replace('01-01', '02-31'), 'personal.tar.gz']
        for file in [name, *protected]:
            (self.path / file).touch()
        link = self.path / name.replace('_a.', '_link.')
        link.symlink_to(self.path / protected[0])
        args = [CLEAN, '--backups-folder', self.path, '--days-retention', '6',
                '--weeks-retention', '3', '--months-retention', '6']
        self.assertIn(name, self.bash(*args))
        self.bash(*args, '--apply', stdin='yes\n', ok=False)
        self.bash(*args, '--dry-run', '--apply', ok=False)
        self.bash(*args, '--unattended', ok=False)
        self.assertTrue(eligible.exists())
        self.bash(*args, '--apply', stdin='CONFIRM\n')
        self.assertFalse(eligible.exists())
        self.assertTrue(link.is_symlink())
        self.assertTrue(all((self.path / file).exists() for file in protected))

    def test_routine_excludes_only_the_literal_backup_root(self):
        for root_name in ('Backup[1]', 'Backup?', 'Backup*', r'Back\up1'):
            with self.subTest(root=root_name):
                home = self.path / ('home-' + root_name)
                root = home / root_name
                root.mkdir(parents=True)
                (root / 'old').touch()
                (home / 'Backup1').mkdir()
                (home / 'Backup1/keep').touch()
                self.bash('tools/backup/backup_routine.sh', '--skip-etc', '--skip-docker',
                          '--home-dir', home, '--backup-root', root)
                with tarfile.open(next((root / 'User_home').glob('*.tar.gz'))) as archive:
                    self.assertIn('./Backup1/keep', archive.getnames())
                    self.assertNotIn(f'./{root_name}/old', archive.getnames())

    def test_monthly_retention_at_month_end(self):
        script = '''date() {
  if [[ $* == '-u +%F' ]]; then echo "$TODAY"
  elif [[ $* == '-u -d 6 months ago +%F' ]]; then command date -u -d "$TODAY 6 months ago" +%F
  else command date "$@"; fi
}
export -f date
bash "$@"'''
        for today, expired, retained in [('2026-08-31', '02-27', '02-28'),
                                         ('2024-08-31', '02-28', '02-29'),
                                         ('2026-09-01', '02-28', '03-01')]:
            with self.subTest(today=today):
                folder = self.path / today
                folder.mkdir()
                names = [f'{today[:4]}-{day}T01-00-00Z_M_penguinops_home.tar.gz' for day in (expired, retained)]
                for name in names:
                    (folder / name).touch()
                preview = self.bash('-c', script, 'test', CLEAN, '--backups-folder', folder,
                                    '--months-retention', '6', '--weeks-retention', '3',
                                    '--days-retention', '6', '--dry-run', TODAY=today)
                self.assertIn(names[0], preview)
                self.assertNotIn(names[1], preview)

    def test_no_confirms_does_not_enable_retention(self):
        archive = self.path / '2000-01-01T01-00-00Z_D_penguinops_old.tar.gz'
        archive.touch()
        answers = f'3\n6\n{self.path}\n\n\n\n'
        self.bash(MENU, '--no-confirms', stdin=answers + '\n0\n0\n')
        self.assertTrue(archive.exists())
        self.bash(MENU, '--lang', 'pt-BR', '--no-confirms', stdin=answers + 's\n0\n0\n')
        self.assertFalse(archive.exists())
        archive.touch()
        routine = ['tools/backup/backup_routine.sh', '--home-dir', self.path, '--backup-root', self.path,
                   '--skip-etc', '--skip-home', '--skip-docker']
        self.bash(*routine, '--skip-clean', ok=False)
        self.bash(*routine, '--dry-run-clean', '--clean', '--no-confirms', ok=False)
        self.bash(*routine, '--dry-run-clean', '--no-confirms')
        self.bash(*routine, '--clean', PO_CONFIRM_FLAG='--no-confirms', ok=False)
        self.assertTrue(archive.exists())
        self.bash(*routine, '--clean', '--no-confirms')
        self.assertFalse(archive.exists())

    def test_key_and_certificate_workflow(self):
        args = ['--days', '2', '--output-dir', self.path]
        self.bash(CA, '--name', 'Demo CA', '--algorithm', 'ed25519', *args)
        self.bash(CA, '--name', '../escape', '--algorithm', 'rsa', *args, ok=False)
        self.bash(CLIENT, '--ca-searchpath', self.path, '--client-name', 'test', *args, stdin='1\n1\n')
        key = self.path / 'test.key'
        self.assertEqual(key.stat().st_mode & 0o777, 0o400)
        ca = self.path / 'Demo CA/Demo CA.crt'
        self.bash(CLIENT, '--ca-cert-file', ca, '--ca-key-file', key, '--client-name', 'bad', *args, ok=False)
        self.assertFalse((self.path / 'bad.key').exists())
        cert = (self.path / 'test.crt').read_bytes()
        for prefix, data in [('cert', cert), ('chain', ca.read_bytes()), ('fullchain', cert + ca.read_bytes()),
                             ('privkey', key.read_bytes())]:
            (self.path / f'{prefix}10.pem').write_bytes(data)
        (self.path / 'cert11.pem').write_bytes(b'incomplete')
        self.bash(LATEST, '--certs-dir', self.path, stdin='\n', ok=False)
        self.assertFalse((self.path / 'cert_last.pem').exists())
        self.bash(LATEST, '--certs-dir', self.path, stdin='y\n')
        self.assertEqual((self.path / 'cert_last.pem').read_bytes(), cert)
        self.assertEqual((self.path / 'privkey_last.pem').stat().st_mode & 0o777, 0o600)
        private = self.path / 'privkey_last.pem'
        private.chmod(0o644)
        preview = self.bash(LATEST, '--certs-dir', self.path, stdin='n\n', ok=False)
        self.assertIn('privkey_last.pem', preview)
        self.assertEqual(private.stat().st_mode & 0o777, 0o644)
        self.bash(LATEST, '--certs-dir', self.path, '--yes')
        self.assertEqual(private.stat().st_mode & 0o777, 0o600)
        self.assertEqual(private.read_bytes(), key.read_bytes())
        ssh = ['tools/ssh/generate_ssh_keys.sh', '--type', 'ed25519', '--name', 'demo', '--comment',
               'demo', '--output-dir', self.path, '--empty-passphrase']
        self.bash(*ssh)
        self.assertTrue((self.path / 'demo.openssh.pub').is_file())
        self.bash(*ssh, ok=False)

    def test_aliases_reject_bashrc_options(self):
        script = 'tools/linux/generate_bash_aliases.sh'
        self.bash(script, '--install', '--yes', '--scripts-root', self.path, ok=False)
        self.bash(script, '--install', '--yes', '--no-local-bin', ok=False)
        self.assertFalse((self.path / '.bash_aliases').exists())

    def test_shell_preview_backup_and_sourcing(self):
        profile = self.path / '.bashrc'
        profile.write_text('# keep\n')
        script = 'tools/linux/generate_bashrc.sh'
        self.assertIn('$HOME/.local/bin', self.bash(script))
        self.assertNotIn('$HOME/.local/bin', self.bash(script, '--no-local-bin'))
        self.bash(script, '--install', stdin='no\n', ok=False)
        self.assertEqual(profile.read_text(), '# keep\n')
        self.bash(script, '--install', '--scripts-root', 'two words; false', '--yes')
        self.assertIn(r'two\ words\;\ false', profile.read_text())
        self.assertEqual(next(self.path.glob('*.bak')).read_text(), '# keep\n')
        self.bash('-c', '''flags=$-; M=keep
source tools/linux/autorun.sh --home-dir "$HOME" --install-bashrc || exit 1
[[ $flags == "$-" && $M == keep && -z ${PO_AUTORUN_HOME:-} ]]''', stdin='y\n')
        self.bash('-n', profile)
        link = self.path / 'link'
        link.symlink_to(profile)
        self.bash(script, '--output-file', link, '--yes', ok=False)


if __name__ == '__main__':
    unittest.main()
