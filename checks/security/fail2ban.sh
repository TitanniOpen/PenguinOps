#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
run_fail2ban_check() {
  local state output
  po_sec_clear_area Fail2ban
  po_section Fail2ban
  if ! po_command_exists fail2ban-client; then
    po_sec_result fail2ban-installed ATENCAO Fail2ban "${M[missing]} $PO_DOT fail2ban-client"; return 0
  fi
  po_sec_result fail2ban-installed ADEQUADO Fail2ban 'fail2ban-client'
  if ! po_command_exists systemctl; then po_sec_result fail2ban-service 'NAO VERIFICADO' Fail2ban "${M[missing]} $PO_DOT systemctl"; return 0; fi
  if ! po_sec_privilege Fail2ban; then
    po_sec_result fail2ban-service 'NAO VERIFICADO' Fail2ban "${M[permission]}"; return 0
  fi
  if ! state=$(po_run_as_root systemctl show fail2ban -p LoadState -p ActiveState 2>/dev/null); then
    po_sec_result fail2ban-service 'NAO VERIFICADO' Fail2ban "${M[check_fail]}"; return 0
  fi
  case "$state" in
    *LoadState=not-found*) po_sec_result fail2ban-service ATENCAO Fail2ban "${M[not_found]}" ;;
    *ActiveState=active*) po_sec_result fail2ban-service ADEQUADO Fail2ban "${M[active]}" ;;
    *ActiveState=*) po_sec_result fail2ban-service ATENCAO Fail2ban "${M[inactive]}" ;;
    *) po_sec_result fail2ban-service 'NAO VERIFICADO' Fail2ban "${M[unknown]}" ;;
  esac
  if output=$(po_run_as_root fail2ban-client status sshd 2>/dev/null); then
    po_sec_result fail2ban-jail ADEQUADO Fail2ban 'sshd'
    printf '%s\n' "$output"
  elif po_run_as_root fail2ban-client status >/dev/null 2>&1; then
    po_sec_result fail2ban-jail ATENCAO Fail2ban "${M[not_running]}"
  else po_sec_result fail2ban-jail 'NAO VERIFICADO' Fail2ban "${M[check_fail]} $PO_DOT sshd"; fi
}

po_fail2ban_apply_guided() {
  local file result=0
  po_sec_supported || return 1
  po_require_tools "${PO_ACTION_TOOLS[transaction]}" fail2ban-client || return 1
  po_sshd_collect || return 1
  [[ -n $PO_SEC_SSH_PORTS ]] || return 1
  file=$(mktemp) || return 1
  paste -sd, <<<"$PO_SEC_SSH_PORTS" >"$file"
  po_info "${M[jail]}"
  po_sec_transaction fail2ban "$file" || result=$?
  rm -f -- "$file"
  run_fail2ban_check
  return "$result"
}
