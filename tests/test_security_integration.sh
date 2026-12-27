#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# OPT-IN: run only inside a disposable Linux VM with systemd and SSH.
set -euo pipefail
PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
if [[ $EUID != 0 || ! -f /etc/penguinops-test-vm ]] ||
   ! grep -qx 'PENGUINOPS_DISPOSABLE_VM' /etc/penguinops-test-vm; then
  printf 'SKIP: requires root and a disposable VM marker. See docs/hardening.md.\n'
  exit 77
fi
source "$PROJECT_ROOT/lib/common.sh"
export PO_LANG=en-US
export LC_ALL=C
case $(po_family) in
  deb) firewall=(ufw nft jq iptables-save ip6tables-save) ;;
  rpm) firewall=(firewall-cmd) ;;
  *) exit 77 ;;
esac
for dependency in ssh sshd ssh-keygen systemctl systemd-run "${firewall[@]}" fail2ban-client useradd userdel runuser; do
  command -v "$dependency" >/dev/null || { printf 'SKIP: missing dependency: %s\n' "$dependency"; exit 77; }
done
integration_dir=$(mktemp -d /tmp/po-security-integration.XXXXXXXX)
integration_user="posec_test_${RANDOM}_$$"
created_user=0
pending_restore=""
cleanup_security_integration() {
  local result=$?
  trap - EXIT INT TERM
  if [[ -n "$pending_restore" ]]; then
    bash "$pending_restore/transaction.sh" restore "$pending_restore" || result=1
  fi
  if (( created_user )); then
    loginctl terminate-user "$integration_user" 2>/dev/null || true
    sleep 2
    [[ "$integration_user" == posec_test_* ]] && userdel -r "$integration_user" || result=1
  fi
  if (( result )) && compgen -G "$integration_dir/*.log" >/dev/null; then tail -n 15 "$integration_dir"/*.log || true; fi
  rm -rf -- "$integration_dir"
  exit "$result"
}
trap cleanup_security_integration EXIT
trap 'printf "Security integration failed at line %s\n" "$LINENO" >&2' ERR
trap 'exit 130' INT
trap 'exit 143' TERM
umask 077
test_password=$(head -c 24 /dev/urandom | base64)
getent passwd "$integration_user" >/dev/null && exit 1
# Register cleanup as soon as user creation may start, including a failed passwd.
created_user=1
printf '%s\n%s\n' "$test_password" "$test_password" |
  bash "$PROJECT_ROOT/tools/security/admin.sh" create "$integration_user"
unset test_password
ssh-keygen -q -t ed25519 -N '' -f "$integration_dir/key"
bash "$PROJECT_ROOT/tools/security/admin.sh" key "$integration_user" "$integration_dir/key.pub"
bash "$PROJECT_ROOT/tools/security/admin.sh" key "$integration_user" "$integration_dir/key.pub"
[[ $(grep -c '^ssh-ed25519 ' "/home/$integration_user/.ssh/authorized_keys") == 1 ]]
[[ $(stat -c %a "/home/$integration_user/.ssh/authorized_keys") == 600 ]]
usermod -aG "$(po_admin_group)" "$integration_user"
sudo -l -U "$integration_user" >/dev/null
ssh_port=$(sshd -T | awk '$1=="port" && !found++ {print $2}')
ssh -p "$ssh_port" -i "$integration_dir/key" -o BatchMode=yes -o ConnectTimeout=5 \
  -o StrictHostKeyChecking=accept-new -o "UserKnownHostsFile=$integration_dir/known_hosts" \
  "$integration_user@127.0.0.1" true

# Validate a real candidate, apply, and exercise EOF-triggered recovery.
ssh_before=$(sha256sum /etc/ssh/sshd_config)
printf 'PermitEmptyPasswords no\n' >"$integration_dir/ssh.proposal"
if bash "$PROJECT_ROOT/tools/security/transaction.sh" apply ssh "$integration_dir/ssh.proposal" \
    "user=$integration_user,addr=127.0.0.1,laddr=127.0.0.1,lport=$ssh_port" en-US --no-confirms \
    </dev/null >"$integration_dir/ssh-cancel.log" 2>&1; then
  printf 'ERROR: SSH rollback expected at EOF.\n'; exit 1
fi
cat "$integration_dir/ssh-cancel.log"
grep -q 'Previous configuration restored' "$integration_dir/ssh-cancel.log"
[[ $(sha256sum /etc/ssh/sshd_config) == "$ssh_before" ]]

# Confirmed changes are still manually recoverable from the independent helper.
printf 'CONFIRM\n' | bash "$PROJECT_ROOT/tools/security/transaction.sh" apply ssh "$integration_dir/ssh.proposal" \
  "user=$integration_user,addr=127.0.0.1,laddr=127.0.0.1,lport=$ssh_port" >"$integration_dir/ssh-commit.log" 2>&1
pending_restore=$(awk '$1=="Backup:" {print $2; exit}' "$integration_dir/ssh-commit.log")
[[ -n "$pending_restore" ]]
cat "$integration_dir/ssh-commit.log"
bash "$pending_restore/transaction.sh" restore "$pending_restore"
pending_restore=""
[[ $(sha256sum /etc/ssh/sshd_config) == "$ssh_before" ]]

if [[ $(po_family) == rpm ]]; then
  zone=$(firewall-cmd --get-active-zones | awk '/^[^ ]/ && !found++ {print $1}')
  [[ -n $zone ]]
  printf 'allow 65001 tcp 127.0.0.1 %s\n' "$zone" >"$integration_dir/fw.proposal"
  rule='rule family="ipv4" source address="127.0.0.1" port port="65001" protocol="tcp" accept'
  check_rule() {
    local rc=0
    firewall-cmd --zone="$zone" --query-rich-rule="$rule" "${@:2}" || rc=$?
    [[ $rc == "$1" ]]
  }
  check_rule 1
  check_rule 1 --permanent
  if bash "$PROJECT_ROOT/tools/security/transaction.sh" apply firewalld "$integration_dir/fw.proposal" \
      </dev/null >"$integration_dir/fw.log" 2>&1; then exit 1; fi
  grep -q 'Previous configuration restored' "$integration_dir/fw.log"
  check_rule 1
  printf 's\n' | bash "$PROJECT_ROOT/tools/security/transaction.sh" apply firewalld "$integration_dir/fw.proposal" \
    '' pt-BR --no-confirms >"$integration_dir/fw.log" 2>&1
  pending_restore=$(awk '$1=="Backup:" {print $2; exit}' "$integration_dir/fw.log")
  check_rule 0
  check_rule 0 --permanent
  bash "$pending_restore/transaction.sh" restore "$pending_restore"
  pending_restore=""
  check_rule 1
  check_rule 1 --permanent
else
# UFW: add a loopback-only rule, then recover without flushing unrelated rules.
printf 'allow 65001 tcp 127.0.0.1\n' >"$integration_dir/ufw.proposal"
ufw_before=$(sha256sum /etc/ufw/user.rules /etc/default/ufw)
if bash "$PROJECT_ROOT/tools/security/transaction.sh" apply ufw "$integration_dir/ufw.proposal" \
    </dev/null >"$integration_dir/ufw.log" 2>&1; then exit 1; fi
cat "$integration_dir/ufw.log"
grep -q 'Previous configuration restored' "$integration_dir/ufw.log"
[[ $(sha256sum /etc/ufw/user.rules /etc/default/ufw) == "$ufw_before" ]]

fi

printf '%s\n' "$ssh_port" >"$integration_dir/fail2ban.proposal"
bash "$PROJECT_ROOT/tools/security/transaction.sh" apply fail2ban "$integration_dir/fail2ban.proposal" \
  >"$integration_dir/fail2ban.log" 2>&1
pending_restore=$(awk '$1=="Backup:" {print $2; exit}' "$integration_dir/fail2ban.log")
[[ -n "$pending_restore" ]]
fail2ban-client status sshd >/dev/null
bash "$pending_restore/transaction.sh" restore "$pending_restore"
pending_restore=""
printf 'Security integration: OK (disposable VM)\n'
