#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Security behavior tests. No production daemons, accounts or files are changed."""
import json
import os
from pathlib import Path
import subprocess
import tempfile
import unittest

PROJECT = Path(__file__).resolve().parents[1]


class SecurityTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.path = Path(self.tmp.name)
        self.env = dict(os.environ, PO_TEST_PROJECT=str(PROJECT), PO_SECURITY_TEST_DIR=str(self.path))

    def shell(self, code, stdin='', expected=0):
        result = subprocess.run(['bash', '-c', 'source "$PO_TEST_PROJECT/tests/security_harness.sh"\n' + code],
                                env=self.env, input=stdin, text=True, capture_output=True, timeout=10)
        self.assertEqual(result.returncode, expected, result.stdout + result.stderr)
        return result

    def calls(self):
        log = self.path / 'calls'
        return log.read_text() if log.exists() else ''

    def test_no_permission_is_not_inactive(self):
        result = self.shell('DENY=1; run_firewall_check; po_sec_summary')
        self.assertIn('Not verified', result.stdout)
        self.assertNotIn('UFW | Service is inactive', result.stdout)
        self.assertEqual(self.calls(), '')

    def test_firewalld_commit_and_manual_restore(self):
        self.shell('test_firewalld; tx_execute "$dir" firewalld; '
                   '[[ -e $dir/permanent && -e $dir/runtime ]]; tx_finish "$dir" restore; '
                   '[[ ! -e $dir/permanent && ! -e $dir/runtime ]]', stdin='CONFIRM\n')
        self.assertNotIn('--reload', self.calls())
        self.assertIn('192.0.2.0/24', self.calls())

    def test_firewalld_cancel_and_failed_save_restore_runtime(self):
        for reply in ('', 'CONFIRM\n'):
            with self.subTest(reply=reply):
                self.shell('TX_BASE=$(mktemp -d "$TX_BASE/attempt.XXXXXX"); test_firewalld; SAVE_FAIL=1; '
                           'expect_failure tx_execute "$dir" firewalld; [[ $(<"$dir/state") == restored ]]; '
                           '[[ ! -e $dir/runtime && ! -e $dir/permanent ]]', stdin=reply)

    def test_firewalld_protects_ssh_and_inactive_zone(self):
        for proposal in ('delete 4022 tcp any public', 'allow 443 tcp any other'):
            self.shell(f'TX_BASE=$(mktemp -d "$TX_BASE/attempt.XXXXXX"); expect_failure test_firewalld "{proposal}"')
        self.assertNotIn('--remove-', self.calls())

    def test_rpm_manager_group_and_cache_results(self):
        self.shell('po_detect_distro() { echo rhel; }; dnf() { record dnf "$@"; return 100; }; '
                   'po_command_exists() { [[ $1 != dnf5 ]] && command -v "$1" >/dev/null; }; '
                   '[[ $(po_admin_group) == wheel ]]; run_updates_check; [[ ${PO_SEC_STATUS[upgrades]} == ATENCAO ]]; '
                   'po_detect_distro() { echo fedora; }; unset -f po_command_exists; '
                   'po_command_exists() { command -v "$1" >/dev/null; }; '
                   'dnf5() { record dnf5 "$@"; return 1; }; run_updates_check; '
                   '[[ ${PO_SEC_STATUS[upgrades]} == "NAO VERIFICADO" ]]')
        self.assertIn('dnf -C check-update', self.calls())
        self.assertIn('dnf5 -C check-upgrade', self.calls())

    def test_unsupported_distribution_blocks_guided_writes(self):
        self.shell('po_detect_distro() { echo other; }; expect_failure po_sec_action update test apt-get update', stdin='CONFIRM\n')
        self.assertEqual(self.calls(), '')
    def test_ufw_query_error_is_unknown(self):
        result = self.shell('UFW_FAIL=1; run_firewall_check; [[ ${PO_SEC_STATUS[ufw]} == "NAO VERIFICADO" ]]')
        self.assertNotIn('UFW | Service is inactive', result.stdout)

    def test_ufw_inactive_and_active_are_distinct(self):
        self.shell('UFW_STATE=inactive; run_firewall_check; [[ ${PO_SEC_STATUS[ufw]} == ATENCAO ]]; '
                   'UFW_STATE=active; run_firewall_check; [[ ${PO_SEC_STATUS[ufw]} == ADEQUADO ]]; '
                   '[[ ${#PO_SEC_STATUS[@]} -ge 1 ]]')

    def test_ssh_uses_effective_connection_context_and_port(self):
        self.shell('PO_SEC_USER=admin; SSH_CONNECTION="192.0.2.1 45000 192.0.2.2 4022"; '
                   'run_sshd_check; [[ $PO_SEC_SSH_PORTS == 4022 ]]; '
                   '[[ ${PO_SEC_STATUS[ssh-permitrootlogin]} == ADEQUADO ]]')
        self.assertIn(r'user=admin\,addr=192.0.2.1\,laddr=192.0.2.2\,lport=4022', self.calls())

    def test_failed_ssh_does_not_fallback_to_text(self):
        self.shell('SSH_FAIL=1; run_sshd_check; [[ -z $PO_SEC_SSH_EFFECTIVE ]]; '
                   '[[ -z ${PO_SEC_STATUS[ssh-permitrootlogin]:-} ]]')

    def test_mfa_password_requirement_preserved(self):
        (self.path / 'ssh-output').write_text('port 4022\nauthenticationmethods publickey,password\n')
        result = self.shell('po_sec_select_user() { PO_SEC_USER=admin; }; po_sec_verify_access() { return 0; }; '
                            'po_sshd_apply_guided', stdin='n\nn\nn\nn\nn\n')
        self.assertIn('preserve MFA', result.stdout)
        self.assertNotIn('timer', self.calls())

    def test_fail2ban_inaccessible_vs_missing_jail(self):
        self.shell('F2B_FAIL=1; run_fail2ban_check; [[ ${PO_SEC_STATUS[fail2ban-jail]} == "NAO VERIFICADO" ]]; '
                   'F2B_FAIL=0; JAIL_MISSING=1; run_fail2ban_check; [[ ${PO_SEC_STATUS[fail2ban-jail]} == ATENCAO ]]')

    def test_cancel_and_eof_do_not_execute(self):
        self.shell('expect_failure po_sec_action install-ufw "Instalar" apt-get install -y ufw; '
                   '[[ ${PO_SEC_ACTIONS[install-ufw]} == Cancelled ]]; [[ $PO_SEC_EOF == 1 ]]; '
                   'PO_CONFIRM_FLAG=--no-confirms; expect_failure po_sec_action admin-sudo test usermod')
        self.assertEqual(self.calls(), '')

    def test_security_confirmation_levels(self):
        self.shell('po_run_as_root() { record "$@"; }; '
                   'po_sec_action index test refresh; '
                   'expect_failure po_sec_action admin-key test refused; '
                   'po_sec_action admin-sudo test grant; '
                   'po_sec_transaction fail2ban /dev/null; '
                   'PO_CONFIRM_FLAG=--no-confirms; '
                   'expect_failure po_sec_action upgrade test refused; '
                   'po_sec_action admin-key test authorize; '
                   'po_sec_transaction ssh /dev/null; '
                   'PO_SEC_USER=admin; expect_failure po_sec_verify_access; [[ ! -v PO_SEC_STATUS[access] ]]; '
                   'po_sec_verify_access; [[ ${PO_SEC_STATUS[access]} == ADEQUADO ]]',
                   stdin='y\ny\nCONFIRM\ny\nn\nn\ny\n')
        calls = self.calls()
        for command in ('refresh', 'grant', 'apply fail2ban', 'authorize', 'apply ssh', 'en-US --no-confirms'):
            self.assertIn(command, calls)
        self.assertNotIn('refused', calls)

    def test_eof_common_question_does_not_loop(self):
        self.shell('expect_failure po_ask_yes_no "Continuar?"; expect_failure po_confirm_critical_action "Alterar?"')

    def test_access_confirmation_expires_on_user_change_or_retest(self):
        self.shell('id() { echo 1000; }; PO_SEC_USER=alpha; po_sec_verify_access; '
                   'po_sec_select_user; [[ $PO_SEC_USER == beta && ! -v PO_SEC_STATUS[access] ]]; '
                   'po_sec_verify_access; expect_failure po_sec_verify_access; '
                   '[[ ! -v PO_SEC_STATUS[access] && ${#PO_SEC_ORDER[@]} == 0 ]]; po_sec_summary',
                   stdin='y\nbeta\ny\nn\n')

    def test_summary_replaces_findings_and_export_is_private(self):
        output = self.path / 'report.txt'
        self.env.update(NO_COLOR='', FORCE_COLOR='1')
        result = self.shell('po_sec_result ssh ATENCAO SSH "Antes"; po_sec_result ssh ADEQUADO SSH "Depois"; '
                            '[[ ${#PO_SEC_ORDER[@]} == 1 ]]; po_sec_export', stdin=str(output) + '\n')
        self.assertIn('\x1b[1;32m[OK]', result.stdout)
        self.assertNotIn('\x1b', output.read_text())
        self.assertNotIn('Antes', output.read_text())
        self.assertIn('Depois', output.read_text())
        self.assertEqual(output.stat().st_mode & 0o777, 0o600)

    def test_export_refuses_symlink(self):
        target = self.path / 'target'
        target.write_text('keep')
        link = self.path / 'link'
        link.symlink_to(target)
        self.shell('expect_failure po_sec_export', stdin=str(link) + '\n')
        self.assertEqual(target.read_text(), 'keep')

    def test_ssh_candidate_keeps_includes_and_match(self):
        self.shell('test_prepare_ssh; printf "Include /etc/ssh/sshd_config.d/*.conf\nMatch User special\n X11Forwarding yes\n" '
                   '>>"$TX_ROOT/etc/ssh/sshd_config"; tx_prepare "$TEST_OPERATION" ssh user=admin; '
                   'grep -q "Match User special" "$TEST_OPERATION/main.body"; '
                   'grep -q "Include /etc/ssh/sshd_config.d/" "$TEST_OPERATION/main.body"')

    def test_conflicting_effective_ssh_refuses_before_changes(self):
        (self.path / 'ssh-output').write_text('port 4022\npermitemptypasswords yes\n')
        self.shell('expect_failure test_prepare_ssh; [[ ! -e "$TX_ROOT/etc/ssh/penguinops-hardening.conf" ]]')
        self.assertNotIn('reload', self.calls())

    def test_ssh_idempotent_managed_include(self):
        self.shell('test_prepare_ssh; tx_perform "$TEST_OPERATION"; '
                   'cp "$TX_ROOT/etc/ssh/penguinops-hardening.conf" "$PO_SECURITY_TEST_DIR/first"; '
                   'tx_prepare "$TEST_OPERATION" ssh user=admin; tx_perform "$TEST_OPERATION"; '
                   'cmp "$PO_SECURITY_TEST_DIR/first" "$TX_ROOT/etc/ssh/penguinops-hardening.conf"; '
                   '[[ $(grep -c "^# BEGIN PenguinOps security" "$TX_ROOT/etc/ssh/sshd_config") == 1 ]]; '
                   'grep -q "Port 4022" "$TX_ROOT/etc/ssh/sshd_config"')

    def test_ssh_success_requires_timer_and_confirmation(self):
        self.shell('test_prepare_ssh; tx_bounded_perform() { tx_perform "$1"; }; '
                   'tx_execute "$TEST_OPERATION" ssh; [[ $(cat "$TEST_OPERATION/state") == committed ]]', stdin='CONFIRM\n')
        self.assertLess(self.calls().index('timer '), self.calls().index('systemctl reload'))

    def test_no_confirms_still_requires_live_access(self):
        for reply in ('', 'n\n', '\n', 'y\n', 'yes\n', 'sim\n'):
            with self.subTest(reply=reply):
                expected = 'committed' if reply == 'sim\n' else 'restored'
                result = self.shell('TX_BASE=$(mktemp -d "$TX_BASE/attempt.XXXXXX"); test_firewalld; '
                                    'PO_CONFIRM_FLAG=--no-confirms; po_language pt-BR; '
                                    'expect_failure tx_confirm_access 0; tx_execute "$dir" firewalld || :; '
                                    f'[[ $(<"$dir/state") == {expected} ]]', stdin=reply)
                self.assertIn('Manter as alterações?', result.stdout)
                self.assertNotIn('CONFIRM', result.stdout)

    def test_failed_timer_prevents_application(self):
        self.shell('test_prepare_ssh; TIMER_FAIL=1; tx_bounded_perform() { tx_perform "$1"; }; '
                   'expect_failure tx_execute "$TEST_OPERATION" ssh; [[ $(cat "$TEST_OPERATION/state") == not-applied ]]; '
                   '[[ ! -e "$TX_ROOT/etc/ssh/penguinops-hardening.conf" ]]')
        self.assertNotIn('systemctl reload', self.calls())

    def test_eof_after_apply_restores_original(self):
        self.shell('test_prepare_ssh; tx_bounded_perform() { tx_perform "$1"; }; '
                   'expect_failure tx_execute "$TEST_OPERATION" ssh; [[ $(cat "$TEST_OPERATION/state") == restored ]]; '
                   '[[ ! -e "$TX_ROOT/etc/ssh/penguinops-hardening.conf" ]]; '
                   'cmp "$TEST_OPERATION/main.before" "$TX_ROOT/etc/ssh/sshd_config"')

    def test_reload_failure_attempts_recovery(self):
        self.shell('test_prepare_ssh; systemctl() { record systemctl "$@"; '
                   'if [[ "$1" == reload && ! -e "$PO_SECURITY_TEST_DIR/reload-failed" ]]; then '
                   'touch "$PO_SECURITY_TEST_DIR/reload-failed"; return 1; fi; }; '
                   'tx_bounded_perform() { tx_perform "$1"; }; expect_failure tx_execute "$TEST_OPERATION" ssh; '
                   '[[ $(cat "$TEST_OPERATION/state") == restored ]]')

    def test_expiry_and_commit_race_cannot_keep_restored_change(self):
        self.shell('test_prepare_ssh; printf "pending\n" >"$TEST_OPERATION/state"; tx_perform "$TEST_OPERATION"; '
                   'tx_finish "$TEST_OPERATION" rollback; expect_failure tx_finish "$TEST_OPERATION" commit; '
                   '[[ $(cat "$TEST_OPERATION/state") == restored ]]')

    def test_manual_restore_after_commit(self):
        self.shell('test_prepare_ssh; printf "pending\n" >"$TEST_OPERATION/state"; tx_perform "$TEST_OPERATION"; '
                   'tx_finish "$TEST_OPERATION" commit; tx_finish "$TEST_OPERATION" restore; '
                   '[[ $(cat "$TEST_OPERATION/state") == restored ]]')

    def test_recovery_failure_is_visible(self):
        result = self.shell('test_prepare_ssh; printf "pending\n" >"$TEST_OPERATION/state"; '
                            'tx_rollback_body() { return 1; }; expect_failure tx_finish "$TEST_OPERATION" rollback; '
                            '[[ $(cat "$TEST_OPERATION/state") == recovery-failed ]]')
        self.assertIn('RECOVERY FAILED', result.stderr)

    def test_managed_file_symlink_or_foreign_file_refused(self):
        self.shell('printf "outside\n" >"$PO_SECURITY_TEST_DIR/outside"; '
                   'ln -s "$PO_SECURITY_TEST_DIR/outside" "$TX_ROOT/etc/ssh/penguinops-hardening.conf"; '
                   'expect_failure test_prepare_ssh; [[ $(cat "$PO_SECURITY_TEST_DIR/outside") == outside ]]')

    def test_unknown_firewall_manager_refused(self):
        self.shell('FIREWALLD_ACTIVE=0; expect_failure tx_firewall_guard; FIREWALLD_ACTIVE=1; '
                   'IPTABLES_RULES="-A INPUT -p tcp --dport 123 -j ACCEPT"; expect_failure tx_firewall_guard')

    def test_native_nft_unknown_table_refused(self):
        nft = {'nftables': [{'table': {'family': 'inet', 'name': 'custom'}}]}
        self.env['NFT_RULES'] = json.dumps(nft)
        self.shell('expect_failure tx_firewall_guard')

    def test_firewall_rule_validation_and_preview(self):
        self.shell('printf "allow 4022 tcp 192.0.2.0/24\n" >"$PO_SECURITY_TEST_DIR/rules"; '
                   'tx_ufw_commands "$PO_SECURITY_TEST_DIR/rules" preview; '
                   'printf "allow 99999 tcp any\n" >"$PO_SECURITY_TEST_DIR/rules"; '
                   'expect_failure tx_ufw_commands "$PO_SECURITY_TEST_DIR/rules" apply')
        self.assertIn('ufw --dry-run allow from 192.0.2.0/24 to any port 4022 proto tcp', self.calls())

    def test_docker_findings_redact_env_and_cover_ipv6(self):
        data = [{'Name': '/app', 'Config': {'User': '', 'Env': ['PASSWORD=do-not-expose']},
                 'HostConfig': {'Privileged': True, 'NetworkMode': 'host', 'CapAdd': ['SYS_ADMIN'],
                                'PortBindings': {'80/tcp': [{'HostIp': '::', 'HostPort': '8080'}]}},
                 'Mounts': [{'Source': '/var/run/docker.sock', 'Destination': '/socket', 'RW': False}]}]
        (self.path / 'inspect.json').write_text(json.dumps(data))
        result = self.shell('po_docker_security_evaluate <"$PO_SECURITY_TEST_DIR/inspect.json"')
        self.assertIn('::', result.stdout)
        self.assertIn('SYS_ADMIN', result.stdout)
        self.assertIn('docker.sock', result.stdout)
        self.assertNotIn('do-not-expose', result.stdout)

    def test_docker_unavailable_is_unknown(self):
        self.shell('DENY=1; run_docker_security_check; [[ ${PO_SEC_STATUS[docker]} == "NAO VERIFICADO" ]]')

    def test_docker_user_with_group(self):
        users = ('root:root', 'root:123', '0:123', 'app:root')
        data = [{'Name': '/app', 'Config': {'User': user}} for user in users]
        result = self.shell('po_docker_security_evaluate', stdin=json.dumps(data))
        self.assertEqual([line.split('\t')[1] for line in result.stdout.splitlines()],
                         ['ATENCAO', 'ATENCAO', 'ATENCAO', 'ADEQUADO'])

    def test_docker_sudo_preserves_selected_socket(self):
        self.shell('docker() { record docker "$@"; case "$*" in '
                   'info) return 1;; "--host unix:///run/user/1000/docker.sock ps -aq") return 0;; '
                   '*) return 1;; esac; }; '
                   'DOCKER_HOST=unix:///run/user/1000/docker.sock; unset DOCKER_CONTEXT; '
                   'run_docker_security_check; [[ ${PO_SEC_STATUS[docker]} == ADEQUADO ]]')
        self.assertIn('docker --host unix:///run/user/1000/docker.sock ps -aq', self.calls())

    def test_docker_remote_failure_does_not_switch_to_root_daemon(self):
        self.shell('DOCKER_HOST=tcp://192.0.2.1:2376; unset DOCKER_CONTEXT; '
                   'run_docker_security_check; [[ ${PO_SEC_STATUS[docker]} == "NAO VERIFICADO" ]]')
        self.assertNotIn('ps -aq', self.calls())

    def test_unknown_module_returns_error(self):
        self.shell('source "$PO_TEST_PROJECT/checks/security.sh"; main --module invalid', expected=1)

    def make_key(self):
        key = self.path / 'test-key'
        subprocess.run(['ssh-keygen', '-q', '-t', 'ed25519', '-N', '', '-f', str(key)], check=True)
        return key.with_suffix('.pub')

    def test_public_key_install_preserves_and_deduplicates(self):
        key = self.make_key()
        home = self.path / 'home'
        home.mkdir()
        ssh = home / '.ssh'
        ssh.mkdir()
        auth = ssh / 'authorized_keys'
        auth.write_text('# existing entry\n')
        self.shell('admin_install_key "$PO_SECURITY_TEST_DIR/home" "$(id -u)" "$(id -g)" "$PO_SECURITY_TEST_DIR/test-key.pub"; '
                   'admin_install_key "$PO_SECURITY_TEST_DIR/home" "$(id -u)" "$(id -g)" "$PO_SECURITY_TEST_DIR/test-key.pub"')
        self.assertEqual(auth.read_text().count(key.read_text().strip()), 1)
        self.assertIn('# existing entry', auth.read_text())
        self.assertEqual(ssh.stat().st_mode & 0o777, 0o700)
        self.assertEqual(auth.stat().st_mode & 0o777, 0o600)

    def test_private_key_and_symlink_destination_refused(self):
        self.make_key()
        home = self.path / 'home'
        home.mkdir()
        (home / '.ssh').symlink_to(self.path)
        self.shell('expect_failure admin_validate_key "$PO_SECURITY_TEST_DIR/test-key"; '
                   'expect_failure admin_install_key "$PO_SECURITY_TEST_DIR/home" "$(id -u)" "$(id -g)" "$PO_SECURITY_TEST_DIR/test-key.pub"')

    def test_commented_key_is_inactive_and_restricted_key_stays_restricted(self):
        key = self.make_key().read_text()
        auth = self.path / 'home/.ssh/authorized_keys'
        auth.parent.mkdir(parents=True)
        for prefix in ('# ', 'from="192.0.2.1",restrict '):
            with self.subTest(prefix=prefix):
                auth.write_text(prefix + key)
                self.shell('admin_install_key "$PO_SECURITY_TEST_DIR/home" "$(id -u)" "$(id -g)" "$PO_SECURITY_TEST_DIR/test-key.pub"')
                lines = auth.read_text().splitlines()
                self.assertIn(prefix + key.strip(), lines)
                self.assertEqual(lines.count(key.strip()), int(prefix == '# '))

    def test_onboarding_can_skip_every_step(self):
        result = self.shell('po_security_onboarding', stdin='n\nn\nn\nn\nn\nn\n')
        self.assertIn('Skipped | sshd', result.stdout)
        self.assertNotIn('useradd', self.calls())
        self.assertNotIn('apt-get', self.calls())

    def test_root_match_conflict_refused(self):
        self.shell('test_prepare_ssh; printf "PermitRootLogin no\n" >"$TEST_OPERATION/proposal"; '
                   'tx_sshd() { if [[ "$*" == *user=root* ]]; then printf "permitrootlogin yes\n"; else sshd "$@"; fi; }; '
                   'expect_failure tx_prepare "$TEST_OPERATION" ssh user=admin; [[ ! -e "$TX_ROOT/etc/ssh/penguinops-hardening.conf" ]]')

    def test_public_key_invalid_and_wrong_owner(self):
        self.make_key()
        home = self.path / 'home'
        home.mkdir()
        (self.path / 'bad-key').write_text('ssh-ed25519 not-valid\n')
        self.shell('expect_failure admin_validate_key "$PO_SECURITY_TEST_DIR/bad-key"; '
                   'expect_failure admin_install_key "$PO_SECURITY_TEST_DIR/home" 999999 "$(id -g)" "$PO_SECURITY_TEST_DIR/test-key.pub"')

    def test_firewall_preserves_actual_ssh_port(self):
        self.env['NFT_RULES'] = '{"nftables":[]}'
        self.shell('dir="$TX_BASE/operation.ufw"; mkdir "$dir"; printf "enable\n" >"$dir/proposal"; '
                   'printf "ENABLED=no\n" >"$TX_ROOT/etc/ufw/ufw.conf"; '
                   'printf "IPV6=yes\n" >"$TX_ROOT/etc/default/ufw"; '
                   'expect_failure tx_prepare "$dir" ufw ""; '
                   'printf "allow 4022 tcp any\nenable\n" >"$dir/proposal"; tx_prepare "$dir" ufw ""')

    def test_fail2ban_invalid_configuration_restored(self):
        self.shell('dir="$TX_BASE/operation.fail2ban"; mkdir "$dir"; printf "4022\n" >"$dir/proposal"; '
                   'tx_prepare "$dir" fail2ban ""; F2B_FAIL=1; '
                   'tx_bounded_perform() { tx_perform "$1"; }; expect_failure tx_execute "$dir" fail2ban; '
                   '[[ ! -e "$TX_ROOT/etc/fail2ban/jail.d/99-penguinops-sshd.local" ]]; '
                   '[[ $(cat "$dir/state") == restored ]]')

    def test_ufw_recovery_restores_files_without_flushing_docker(self):
        self.env['NFT_RULES'] = '{"nftables":[]}'
        self.shell('dir="$TX_BASE/operation.ufw"; mkdir "$dir"; printf "allow 4022 tcp any\n" >"$dir/proposal"; '
                   'printf "before\n" >"$TX_ROOT/etc/ufw/user.rules"; printf "before\n" >"$TX_ROOT/etc/default/ufw"; '
                   'tx_prepare "$dir" ufw ""; printf "after\n" >"$TX_ROOT/etc/ufw/user.rules"; '
                   'tx_rollback_body "$dir"; [[ $(cat "$TX_ROOT/etc/ufw/user.rules") == before ]]')
        self.assertNotIn('flush', self.calls())


if __name__ == '__main__':
    unittest.main()
