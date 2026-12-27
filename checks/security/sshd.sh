#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later

po_sshd_bin() {
  command -v sshd 2>/dev/null || { [[ -x /usr/sbin/sshd ]] && printf '/usr/sbin/sshd\n'; }
}

po_sshd_value() {
  awk -v key="${1,,}" '$1==key {$1=""; sub(/^[ \t]+/, ""); print; exit}' <<<"$PO_SEC_SSH_EFFECTIVE"
}

po_sshd_collect() {
  local binary output client server server_port
  local -a context=()
  PO_SEC_SSH_EFFECTIVE=""; PO_SEC_SSH_PORTS=""; PO_SEC_SSH_CONTEXT=""
  binary=$(po_sshd_bin) || {
    po_sec_result ssh-query 'NAO VERIFICADO' SSH "${M[missing]} $PO_DOT sshd"; return 1;
  }
  po_sec_privilege "${M[ssh_context]}" || {
    po_sec_result ssh-query 'NAO VERIFICADO' SSH "${M[permission]}"; return 1;
  }
  if ! po_run_as_root "$binary" -t; then
    po_sec_result ssh-query ATENCAO SSH "${M[syntax]} $PO_DOT ${M[failed]}"; return 1
  fi
  if [[ -n "$PO_SEC_USER" ]]; then
    PO_SEC_SSH_CONTEXT="user=$PO_SEC_USER"
    if [[ -n "${SSH_CONNECTION:-}" ]]; then
      read -r client _ server server_port <<<"$SSH_CONNECTION"
      if [[ "$client" =~ ^[a-fA-F0-9:.]+$ && "$server" =~ ^[a-fA-F0-9:.]+$ && "$server_port" =~ ^[0-9]+$ ]]; then
        PO_SEC_SSH_CONTEXT+=",addr=$client,laddr=$server,lport=$server_port"
      fi
    fi
    context=(-C "$PO_SEC_SSH_CONTEXT")
  fi
  if ! output=$(po_run_as_root "$binary" -T "${context[@]}" 2>/dev/null); then
    po_sec_result ssh-query 'NAO VERIFICADO' SSH "sshd -T $PO_DOT ${M[check_fail]}"; return 1
  fi
  PO_SEC_SSH_EFFECTIVE="$output"
  PO_SEC_SSH_PORTS=$(awk '$1=="port" {print $2}' <<<"$output" | sort -nu)
  po_sec_result ssh-query ADEQUADO SSH "${M[ssh_context]} (${PO_SEC_SSH_CONTEXT:-global})."
  po_info "SSH $PO_DOT ${M[ports]} ${PO_SEC_SSH_PORTS//$'\n'/, }"
}

run_sshd_check() {
  local key value expected status text
  po_sec_clear_area SSH
  po_section SSH
  po_sshd_collect || return 0
  for key in permitrootlogin passwordauthentication pubkeyauthentication permitemptypasswords x11forwarding maxauthtries; do
    value=$(po_sshd_value "$key"); status=ADEQUADO
    case "$key" in
      permitrootlogin|passwordauthentication|permitemptypasswords|x11forwarding) expected=no;;
      pubkeyauthentication) expected=yes;;
      maxauthtries) expected=4;;
    esac
    if [[ -z "$value" ]]; then status='NAO VERIFICADO'
    elif [[ "$key" == maxauthtries ]]; then
      if [[ ! "$value" =~ ^[0-9]+$ ]] || (( value > 4 )); then status=ATENCAO; fi
    elif [[ "$value" != "$expected" ]]; then status=ATENCAO; fi
    text="$key=${value:-${M[unknown]}} $PO_DOT ${M[reference]} $expected"
    po_sec_result "ssh-$key" "$status" SSH "$text"
  done
  po_info "MFA $PO_DOT AuthenticationMethods=$(po_sshd_value authenticationmethods), KbdInteractiveAuthentication=$(po_sshd_value kbdinteractiveauthentication), UsePAM=$(po_sshd_value usepam)"
  po_info "${M[ssh_limits]}"
}

po_sshd_apply_guided() {
  local file option methods result=0
  po_sec_supported || return 1
  po_require_tools "${PO_ACTION_TOOLS[transaction]}" || return 1
  po_sec_select_user || return 1
  po_sshd_collect || return 1
  po_sec_verify_access || return 1
  methods=$(po_sshd_value authenticationmethods)
  file=$(mktemp) || return 1
  chmod 0600 "$file"
  for option in 'PermitRootLogin no' 'PasswordAuthentication no' 'PubkeyAuthentication yes' \
                'PermitEmptyPasswords no' 'X11Forwarding no' 'MaxAuthTries 4'; do
    if [[ "$option" == 'PasswordAuthentication no' && "$methods" != any && "$methods" == *password* ]]; then
      po_warn "${M[ssh_preserve]}"
      continue
    fi
    if po_sec_ask "${M[use]} $option"; then printf '%s\n' "$option" >>"$file"; fi
    (( !PO_SEC_EOF )) || { rm -f -- "$file"; return 1; }
  done
  if [[ ! -s "$file" ]]; then po_info "${M[unchanged]}"; rm -f -- "$file"; return 0; fi
  po_sec_transaction ssh "$file" || result=$?
  rm -f -- "$file"
  run_sshd_check
  return "$result"
}
