#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Exercise Bash key reads and cursor movements through a real pseudo-terminal."""
import fcntl
import os
from pathlib import Path
import pty
import re
import select
import signal
import struct
import subprocess
import tempfile
import termios
import time
import unicodedata
import unittest

ROOT = Path(__file__).resolve().parents[1]
UP, DOWN, BACK = '\x1b[A', '\x1b[B', '\x7f'


class KeyboardTests(unittest.TestCase):
    def start(self, *args, size=(80, 24), **env):
        self.master, self.slave = pty.openpty()
        self.addCleanup(os.close, self.master)
        self.addCleanup(os.close, self.slave)
        width, height = size
        fcntl.ioctl(self.slave, termios.TIOCSWINSZ, struct.pack('HHHH', height, width, 0, 0))
        self.original = termios.tcgetattr(self.slave)
        settings = {**os.environ, 'TERM': 'xterm-256color', 'LC_ALL': 'C.UTF-8',
                    'PO_LANG': 'en-US', 'NO_COLOR': '1', **env}
        for key in ('COLUMNS', 'LINES'):
            settings.pop(key, None)
        self.pending = b''
        self.proc = subprocess.Popen(['bash', *args], cwd=ROOT, env=settings, stdin=self.slave,
                                     stdout=self.slave, stderr=self.slave, start_new_session=True)
        self.addCleanup(self.stop, self.proc)

    @staticmethod
    def stop(proc):
        if proc.poll() is None:
            os.killpg(proc.pid, signal.SIGKILL)
            proc.wait()

    def until(self, text):
        end = time.monotonic() + 5
        while text.encode() not in self.pending:
            ready, _, _ = select.select([self.master], [], [], max(0, end - time.monotonic()))
            self.assertTrue(ready, (text, self.proc.poll(), self.pending[-500:]))
            self.pending += os.read(self.master, 8192)
        before, _, self.pending = self.pending.partition(text.encode())
        return before.decode() + text

    def send(self, keys):
        # Do not let the line discipline consume Backspace between printing and read -N.
        end = time.monotonic() + 3
        while termios.tcgetattr(self.slave)[3] & termios.ICANON:
            self.assertLess(time.monotonic(), end)
            time.sleep(.002)
        os.write(self.master, keys.encode())

    def menu(self, focus, keys=''):
        if keys:
            self.send(keys)
        screen = self.until('\x1b8↑↓') + self.until(' › ')
        self.assertIn(focus, screen.rsplit('\x1b7', 1)[-1])
        self.assertNotIn('Backspace', screen)
        return screen

    def pause(self, prompt='Press Enter to continue'):
        screen = self.until(prompt)
        self.assertNotIn('\x1b8↑↓', screen)
        self.assertNotIn('↑↓'.encode(), self.pending)
        return screen

    def finish(self, keys=BACK):
        self.send(keys)
        self.assertEqual(self.proc.wait(timeout=4), 0)
        self.assertEqual(termios.tcgetattr(self.slave), self.original)

    def test_enter_arrows_restore_page_and_exit(self):
        self.start('bin/po-menu.sh', size=(42, 18))
        self.assertNotIn('╭', self.menu('› 1  Server diagnostics'))
        self.assertIn('Choose a server diagnostic module.', self.menu('› 1  Incident triage', '\r'))
        self.menu('› 8  Users', 'n\r')
        self.menu('› 1  Docker', '\x1bOB\r')
        self.menu('› 9  Containers', '\b')
        self.menu('› 1', 'p\r')
        self.menu('› 1', '11\r')
        self.menu('›11  Databases', BACK)
        self.menu('› 1  Server diagnostics', BACK)
        self.finish()

    def test_breadcrumb_colors_and_group_purpose(self):
        self.start('bin/po-server.sh', '--menu', '--lang', 'pt-BR', size=(62, 24),
                   NO_COLOR='', COLORTERM='truecolor')
        self.menu('› 1')
        screen = self.menu('› 1', '2\r')
        self.assertIn('\x1b[1;38;2;125;211;252mPenguinOps', screen)
        self.assertIn('\x1b[38;2;255;255;255m Diagnósticos do servidor', screen)
        self.assertIn('\x1b[1;38;2;255;255;255;48;2;29;78;216m Logs \x1b[0m', screen)
        self.assertIn('\x1b[38;2;175;183;194mConsultar eventos', screen)
        self.assertEqual(screen.count('Consultar eventos'), 1)
        group = self.menu('› 1', '5\r')
        self.assertIn(' Limpeza de logs ', group)
        self.assertIn('Limite a retenção do journal', group)
        self.menu('› 5', BACK)
        self.menu('› 2', BACK)
        self.finish()

    def test_wrapped_header_cells_and_color_fallbacks(self):
        for term, no_color, active in [('xterm-256color', '', '1;38;5;231;48;5;26'),
                                       ('xterm', '', '1;97;44'), ('xterm', '1', '')]:
            with self.subTest(term=term, no_color=no_color):
                self.start('bin/po-server.sh', '--menu', '--module', 'storage', '--no-confirms',
                           size=(42, 18), TERM=term, NO_COLOR=no_color, COLORTERM='', PO_LANG='zh-CN')
                screen = self.menu('› 1')
                frame = screen[screen.index('╭'):screen.index('╯')+1]
                self.assertIn('[--no-confirms]', frame)
                if active:
                    self.assertIn(f'\x1b[{active}m', frame)
                else:
                    self.assertNotIn('\x1b', frame)
                for line in re.sub(r'\x1b\[[0-9;]*m', '', frame).splitlines():
                    self.assertEqual(sum(2 if unicodedata.east_asian_width(c) in 'WF' else 1
                                         for c in line), 42)
                self.finish()

    def test_short_window_keeps_focused_item_above_prompt(self):
        self.start('bin/po-menu.sh', size=(40, 10))
        self.menu('\x1b[1A\x1b[1G\x1b[K› 1  Server diagnostics')
        self.send(DOWN)
        self.until('\x1b[K› 2  Security and access')
        self.finish()

    def test_footer_wrap_language_and_help(self):
        self.start('bin/po-menu.sh', size=(120, 36), NO_COLOR='')
        self.menu('\x1b[1;7m› 1')
        self.send(DOWN * 6)
        self.until('>O< System overview')
        self.menu('› 1  English', DOWN * 4 + '\r')
        self.menu('>I< Idioma', DOWN + '\r')
        self.send(DOWN + '\r')
        self.until('--no-confirms')
        self.menu('>?< Ajuda', BACK)
        self.send('\x1bOA' * 2 + '\r')
        self.until('Buscar › ')
        self.menu('>/< Buscar', 'é' + BACK * 2)
        self.send(DOWN * 4)
        self.until('› 1  Diagnósticos')
        self.send(UP)
        self.until('>0< Sair')
        self.finish('\r')

    def test_edit_and_cancel_forms(self):
        self.start('bin/po-menu.sh')
        self.menu('› 1')
        self.menu('› 1', '12' + BACK * 2 + '3\r')
        self.send('\r')
        self.assertIn('Choose a source folder', self.until('Source › '))
        self.send('pasta com espaço' + BACK + 'o\r')
        self.until('Destination › ')
        screen = self.menu('› 1', BACK)
        self.assertNotIn('backup_generico.sh', screen)
        self.menu('› 3  Backups', BACK)
        self.menu('› 1', '6\r')
        self.menu('› 1  Preview contents', DOWN + '\r')
        self.menu('› 2', BACK)
        self.menu('› 6', BACK)
        self.finish()

    def test_security_and_sudo(self):
        self.start('checks/security.sh', '--menu', '--no-confirms')
        self.menu('› 1')
        self.menu('› 1  Select an existing account', '4\r')
        self.menu('› 4', BACK)
        self.menu('› 1  Current privileges', DOWN + '\r')
        self.assertIn('[--no-confirms]', self.menu('› 5  Manage sudo', BACK))
        self.finish()

    def test_short_sudo_menu_restores_page_and_focus(self):
        self.start('checks/security.sh', '--menu', '--no-confirms', size=(42, 18))
        self.menu('› 1')
        sudo = self.menu('› 1', '5\r')
        self.assertIn('[N] Next', sudo)
        self.assertIn('[--no-confirms]', sudo)
        following = self.menu('› 5', 'n\r')
        self.assertIn('ADMINISTRATOR GROUPS', following)
        self.menu('› 1', 'p\r')
        self.menu('› 5', BACK)
        self.finish()

    def test_review_shortcut_submenu_and_sudo_pause_after_results(self):
        self.start('-c', '''source bin/po-menu.sh
po_host() { :; }
po_overview() { :; }
po_run_named_module() {
  po_sec_result one ADEQUADO SSH checked
  po_sec_result two ATENCAO Sudo pending
}
po_sudo_grant_group() { PO_TARGET_USER=demo; }
run_sudo_check() { echo "AUDIT $1"; }
po_main_menu''', NO_COLOR='')
        self.menu('› 1')
        self.send('r\r')
        summary = self.pause().split('Security review summary')[-1]
        self.assertIn('\x1b[1;33m[Attention]', summary)
        self.assertIn('\x1b[1;32m[OK]', summary)
        self.menu('>R<', '\r')
        self.menu('› 1', '2\r')
        self.send('\r')
        self.assertIn('Security review summary', self.pause())
        self.menu('› 1', '\r')
        self.menu('› 1  Current privileges', '5\r')
        self.send('4\r')
        self.assertIn('AUDIT demo', self.pause())
        self.menu('› 4', '\r')
        self.menu('› 5', BACK)
        self.menu('› 2', BACK)
        self.finish()

    def test_batch_pauses_once_even_on_strict_log_failure(self):
        self.start('-c', r'''source checks/server.sh
journalctl() { printf '[ERROR] x\nWARN: y\n'; return 7; }
export -f journalctl
po_server_reset_command_list
po_server_section logs_essential
po_server_cmd logs_01 'printf first' printf
po_server_cmd logs_02 'journalctl --no-pager' journalctl
po_server_cmd logs_03 'echo last' echo
PO_SERVER_CONTINUE_ON_ERROR=0
po_server_command_selection_loop''', size=(42, 18), PO_LANG='pt-BR', NO_COLOR='')
        self.menu('› 1')
        for keys, focus, expected in [('1,3', '› 1', 2), ('T', '>T<', 1)]:
            self.send(keys + '\r')
            self.until('Executar agora?')
            os.write(self.master, b's\r')
            output = self.pause('Pressione Enter para continuar')
            self.assertIn('─' * 42, output)
            self.assertIn('first\r\n', output)
            self.assertEqual(output.count('[ OK ]'), expected)
            if keys == 'T':
                self.assertIn('\x1b[1;31mERROR\x1b[0m', output)
                self.assertIn('\x1b[1;33mWARN\x1b[0m', output)
                self.assertIn('[FAIL]\x1b[0m Falha (7)', output)
                self.assertNotIn('last', output)
            else:
                self.assertIn('last', output)
            self.menu(focus, '\r')
        self.finish()

    def test_live_interrupt_keeps_terminal_and_waits(self):
        self.start('-c', r'''source checks/server.sh
po_server_collect_group incident follow
PO_SERVER_CMD_COMMANDS[3]='test -t 1 && echo LIVE; kill -INT $$'
po_server_command_selection_loop''')
        self.menu('› 1')
        self.send('4\r')
        self.until('Run now?')
        os.write(self.master, b'y\r')
        output = self.pause()
        self.assertIn('LIVE', output)
        self.assertIn('Cancelled', output)
        self.menu('› 4', '\r')
        self.finish()

    def test_install_batch_then_confirm_execution(self):
        self.start('-c', r'''source checks/server.sh
unset DOCKER_CONTEXT
DOCKER_HOST=unix:///var/run/docker.sock
installed=0
po_command_exists() {
  case $1 in docker|dockerd|podman) (( installed ));; *) return 0;; esac
}
po_is_root() { return 1; }
po_package_manager() { echo apt-get; }
po_package_candidate() { return 0; }
po_require_sudo() { echo AUTH; }
po_run_as_root() { echo "INSTALL $*"; installed=1; }
docker() { [[ $* == 'compose version' ]] && (( installed )); }
po_server_run_command_body() { echo "EXEC $5"; }
main --menu --module containers --no-confirms''')
        screen = self.menu('› 1')
        self.assertIn('[Unavailable]', screen)
        for answer in (b'\r', b'y\r'):
            self.send('1,7,9,11\r')
            offer = self.until('Install now?')
            self.assertIn('sudo -- apt-get install docker.io docker-cli docker-compose-v2 podman', offer)
            self.assertNotIn('AUTH', offer)
            os.write(self.master, answer)
            if answer == b'y\r':
                preview = self.until('Run now?')
                self.assertEqual(preview.count('INSTALL '), 1)
                self.assertIn('AUTH', preview)
                self.assertNotIn('EXEC ', preview)
                os.write(self.master, b'y\r')
                self.assertEqual(re.findall(r'EXEC (\w+)', self.pause()),
                                 ['containers_01', 'containers_07', 'containers_09', 'containers_11'])
            else:
                result = self.pause()
                for marker in ('AUTH', 'INSTALL ', 'Run now?', 'EXEC '):
                    self.assertNotIn(marker, result)
            screen = self.menu('› 1', '\r')
            self.assertEqual('[Unavailable]' in screen, answer == b'\r')
        self.finish()

    def test_hub_install_failures_and_recheck_before_resume(self):
        self.start('-c', r'''source bin/po-menu.sh
installed=0
attempt=0
po_command_exists() { [[ $1 != certbot || $installed == 1 ]]; }
po_package_manager() { echo dnf5; }
po_package_candidate() { return 0; }
po_require_sudo() { attempt=$((attempt+1)); (( attempt > 1 )); }
po_run_as_root() {
  echo "INSTALL $*"
  case $attempt in 2) return 1 ;; 3) return 0 ;; 4) installed=1 ;; esac
}
po_child() { echo "CHILD $1"; }
po_submenu certificates''', PO_LANG='pt-BR')
        self.menu('› 1')
        for attempt in range(1, 5):
            self.send('2\r')
            self.assertIn('dnf5 install certbot', self.until('Instalar agora?'))
            os.write(self.master, b's\r')
            screen = self.pause('Pressione Enter para continuar')
            self.assertEqual('INSTALL ' in screen, attempt > 1)
            self.assertEqual('CHILD tools/certificates/certbot_renew_certificates.sh' in screen, attempt == 4)
            self.menu('› 2', '\r')
        self.finish()

    def test_resolve_named_docker_context_before_offering_engine(self):
        for target in ('ssh://remote', 'unix:///run/docker.sock'):
            with self.subTest(target=target):
                self.start('-c', r'''source bin/po-menu.sh
client=0 engine=0
po_command_exists() {
  case $1 in docker) (( client ));; dockerd) (( engine ));; *) return 0;; esac
}
po_package_manager() { echo apt-get; }
po_package_candidate() { return 0; }
po_require_sudo() { return 0; }
po_run_as_root() {
  case $* in 'apt-get install docker-cli') client=1;; 'apt-get install docker.io') engine=1;; *) exit 1;; esac
}
docker() { [[ $* == 'context inspect '*' lab' ]] && echo "$TARGET"; }
po_child() { echo "RESUMED $client $engine"; }
po_open inspect_docker''', DOCKER_CONTEXT='lab', DOCKER_HOST='unix:///ignored', TARGET=target)
                first = self.until('Install now?')
                self.assertIn('install docker-cli', first)
                self.assertNotIn('docker.io', first)
                os.write(self.master, b'y\r')
                local = target.startswith('unix:')
                if local:
                    self.assertIn('install docker.io', self.until('Install now?'))
                    os.write(self.master, b'y\r')
                self.until(f'RESUMED 1 {int(local)}')
                self.assertEqual(self.proc.wait(timeout=3), 0)

    def test_empty_search_pauses_before_returning_to_hub(self):
        self.start('bin/po-menu.sh')
        self.menu('› 1')
        self.send('/\r')
        self.assertIn('Enter an action', self.until('Search › '))
        self.send('no-such-diagnostic\r')
        screen = self.pause()
        self.assertIn('Review commands matching', screen)
        self.assertIn('No matching entries.', screen)
        self.assertNotIn('Duration', self.menu('>/<', '\r'))
        self.finish()

    def test_tool_preview_and_denied_permission_pause(self):
        self.start('-c', '''source bin/po-menu.sh
po_is_root() { return 1; }
po_require_sudo() { return 1; }
po_submenu backup''')
        self.menu('› 1')
        self.send('3\r')
        self.until('Destination › ')
        self.send('/nonexistent/example\r')
        self.until(' › ')
        self.send('\r')
        screen = self.pause()
        self.assertIn('backup_configs_folder.sh', screen)
        self.assertIn('Permission denied', screen)
        self.menu('› 3', '\r')
        self.finish()

    def test_installation_summary_waits_without_generic_success(self):
        self.start('bin/po-menu.sh', size=(42, 18))
        self.menu('› 1')
        self.send('i\r')
        screen = self.pause()
        self.assertIn('Check project files', screen)
        self.assertIn('Checks performed', screen)
        self.assertIn('Summary', screen)
        self.assertIn('Duration', screen)
        self.assertNotIn('[ OK ] Completed', screen)
        self.menu('>I<', '\r')
        self.finish()

    def test_commands_favorite_and_typed_selections(self):
        self.start('-c', '''source checks/server.sh
po_server_execute_selection() { echo "SELECT $*"; }
main --menu --module logs''', size=(42, 18))
        self.menu('› 1')
        self.menu('› 3  * ', DOWN * 4 + '\r')
        self.menu('› 1  * ', 'F 1\r')
        self.assertIn('SELECT 0 2', self.menu('› 1', '1,3\r'))
        self.assertIn('SELECT 0 1 2 3', self.menu('>A< All', 'A\r'))
        self.menu('› 4', 'n\r')
        self.menu('› 1', 'p\r')
        self.assertIn('SELECT 11', self.menu('›12', '12\r'))
        self.finish()

    def test_dynamic_list_keeps_literal_values(self):
        self.start('-c', '''source lib/common.sh
source lib/menu.sh
items=(item{1..13} 'test path/[a]*.crt')
po_pick_item item items && printf 'PICK %s\\n' "$item"''', size=(42, 18))
        self.menu('› 1')
        self.menu('›14', UP * 2 + '\r')
        self.send('\r')
        self.until('PICK test path/[a]*.crt')
        self.assertEqual(self.proc.wait(timeout=3), 0)

    def test_cancel_certificate_picker_returns_to_search(self):
        with tempfile.TemporaryDirectory(prefix='test ca ') as path:
            subprocess.run(['bash', 'tools/certificates/generate_ca.sh', '--name', 'Demo CA',
                            '--days', '1', '--algorithm', 'ed25519', '--output-dir', path],
                           cwd=ROOT, check=True, stdout=subprocess.PIPE, timeout=8)
            self.start('bin/po-menu.sh', '--search', 'client')
            self.menu('› 1  Certificates')
            self.send('\r')
            self.until('CA (.crt / Folder) › ')
            self.send(path + '\r')
            self.until('Name › ')
            self.send('demo\r')
            self.until('Days [365] › ')
            self.send('\r')
            self.until(' › ')
            cert = self.menu('› 1', path + '\r')
            self.assertIn('.crt', cert)
            self.assertIn('Choose the CA certificate', cert)
            key = self.menu('› 1', '\r')
            self.assertIn('.key', key)
            self.assertIn('Choose the private key', key)
            screen = self.menu('› 1  Certificates', BACK)
            self.assertNotIn('Press Enter', screen)
            self.assertFalse((Path(path) / 'demo.key').exists())
            self.finish()

    def test_eof_and_interrupt_restore_terminal(self):
        self.start('bin/po-menu.sh')
        self.menu('› 1')
        self.finish('\x04')
        self.start('bin/po-menu.sh')
        self.menu('› 1')
        self.send('')
        self.proc.send_signal(signal.SIGINT)
        self.assertNotEqual(self.proc.wait(timeout=3), 0)
        self.assertEqual(termios.tcgetattr(self.slave), self.original)

    def test_dumb_terminal_keeps_line_input(self):
        self.start('bin/po-menu.sh', TERM='dumb')
        screen = self.until('Select an option > ')
        self.assertNotIn('\x1b', screen)
        os.write(self.master, b'?\r')
        help_screen = self.pause()
        self.assertNotIn('\x1b', help_screen)
        self.assertIn('+' + '-'*78 + '+', help_screen)
        self.assertIn('PenguinOps > Help', help_screen)
        os.write(self.master, b'\r')
        self.until('Select an option > ')
        os.write(self.master, b'0\r')
        self.assertEqual(self.proc.wait(timeout=3), 0)


if __name__ == '__main__':
    unittest.main()
