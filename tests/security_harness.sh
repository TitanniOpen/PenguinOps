#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Sourced only by test_security.py. All privileged/network commands are doubles.
source "${PO_TEST_PROJECT}/checks/security.sh"
source "${PO_TEST_PROJECT}/tools/security/transaction.sh"
TX_ROOT="${PO_SECURITY_TEST_DIR}/root"
TX_BASE="${PO_SECURITY_TEST_DIR}/backups"
mkdir -p "$TX_ROOT/etc/ssh" "$TX_ROOT/etc/ufw" "$TX_ROOT/etc/default" "$TX_ROOT/etc/fail2ban/jail.d" "$TX_BASE"
po_sec_reset

expect_failure() {
  if "$@"; then printf 'Expected %s to fail\n' "$1" >&2; return 1; fi
}
record() { printf '%q ' "$@" >>"${PO_SECURITY_TEST_DIR}/calls"; printf '\n' >>"${PO_SECURITY_TEST_DIR}/calls"; }
po_detect_distro() { printf 'debian\n'; }
po_sec_privilege() { [[ "${DENY:-0}" == 0 ]]; }
po_require_sudo() { [[ "${DENY:-0}" == 0 ]]; }
po_run_as_root() {
  if [[ "${1:-}" == env ]]; then shift; [[ "${1:-}" != LC_ALL=C ]] || shift; fi
  "$@"
}
po_sshd_bin() { printf 'sshd\n'; }
sshd() {
  record sshd "$@"
  [[ "${SSH_FAIL:-0}" == 0 ]] || return 1
  if [[ "${1:-}" == -t ]]; then return 0; fi
  if [[ -f "${PO_SECURITY_TEST_DIR}/ssh-output" ]]; then cat "${PO_SECURITY_TEST_DIR}/ssh-output"
  else
    printf 'port 4022\npermitrootlogin no\npasswordauthentication no\npubkeyauthentication yes\npermitemptypasswords no\nx11forwarding no\nmaxauthtries 4\nauthenticationmethods any\nkbdinteractiveauthentication no\nusepam yes\n'
  fi
}
tx_sshd() { sshd "$@"; }
systemctl() {
  record systemctl "$@"
  case "$*" in
    *firewalld*) return "${FIREWALLD_ACTIVE:-1}";;
    'show -p SystemState --value') printf 'running\n';;
    *LoadState*ActiveState*) printf 'LoadState=loaded\nActiveState=active\n';;
    *LoadState*) printf 'loaded\n';;
    'is-active --quiet '*) return 0;;
    'is-active '*) printf 'active\n';;
    'is-enabled '*) printf 'enabled\n';;
    'reload '*) [[ "${RELOAD_FAIL:-0}" == 0 ]];;
    *) return 0;;
  esac
}
systemd-run() { record timer "$@"; [[ "${TIMER_FAIL:-0}" == 0 ]]; }
timeout() { shift; "$@"; }
ufw() {
  record ufw "$@"
  [[ "${UFW_FAIL:-0}" == 0 ]] || return 1
  case "$*" in status*) printf 'Status: %s\n' "${UFW_STATE:-active}";; esac
}
iptables-save() { printf '%s\n' "${IPTABLES_RULES:-*filter}"; }
ip6tables-save() { printf '*filter\n'; }
nft() { [[ "${NFT_FAIL:-0}" == 0 ]] || return 1; printf '%s\n' "${NFT_RULES:-}"; }
ss() { printf 'tcp LISTEN 0 128 127.0.0.1:4022\n'; }
fail2ban-client() {
  record fail2ban-client "$@"
  if [[ "${F2B_FAIL:-0}" == 1 ]]; then return 1; fi
  if [[ "$*" == 'status sshd' && "${JAIL_MISSING:-0}" == 1 ]]; then return 1; fi
  printf 'Status OK\n'
}
sudo() { record sudo "$@"; printf '(ALL) ALL\n'; }
visudo() { record visudo "$@"; [[ "${VISUDO_FAIL:-0}" == 0 ]]; }
docker() { record docker "$@"; return 1; }
apt-get() { record apt-get "$@"; return 1; }
useradd() { record useradd "$@"; return 1; }
usermod() { record usermod "$@"; return 1; }
passwd() { record passwd; return 1; }

test_prepare_ssh() {
  TEST_OPERATION="$TX_BASE/operation.test"
  mkdir -m 0700 "$TEST_OPERATION"
  printf '# original\nPort 4022\n' >"$TX_ROOT/etc/ssh/sshd_config"
  printf 'PermitEmptyPasswords no\n' >"$TEST_OPERATION/proposal"
  tx_prepare "$TEST_OPERATION" ssh 'user=admin,addr=192.0.2.1,laddr=192.0.2.2,lport=4022'
}

test_firewalld() {
  UFW_STATE=inactive
  dir="$TX_BASE/operation.fw"
  mkdir -m 0700 "$dir"
  printf '%s\n' "${1:-allow 443 tcp 192.0.2.0/24 public}" >"$dir/proposal"
  tx_bounded_perform() { tx_perform "$1"; }
  firewall-cmd() {
    record firewall-cmd "$@"
    local store="$dir/runtime"
    case "$1" in
      --state) return 0 ;;
      --get-active-zones) echo public; return 0 ;;
      --permanent) store="$dir/permanent"; shift ;;
    esac
    [[ $1 == --zone=public ]] || return 2
    case $2 in
      --query-*) [[ -e $store ]] ;;
      --add-*) if [[ $store == */permanent && -n ${SAVE_FAIL:-} ]]; then return 2; fi; touch "$store" ;;
      --remove-*) rm -f "$store" ;;
      *) return 2 ;;
    esac
  }
  tx_prepare "$dir" firewalld ""
}
