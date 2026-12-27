#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
source "$SCRIPT_DIR/selfcheck.sh"
source "$PROJECT_ROOT/lib/menu.sh"
source "$PROJECT_ROOT/lib/actions.sh"
source "$PROJECT_ROOT/lib/security.sh"
source "$PROJECT_ROOT/tools/security/admin.sh"
for part in sshd fail2ban sudo firewall packages updates docker onboarding; do
  # shellcheck source=/dev/null
  source "$SCRIPT_DIR/security/$part.sh"
done

po_security_selfcheck() {
  local index=0 item status topic message
  po_sec_clear_area Toolkit
  po_reset_summary
  po_toolkit_self_check_body || :  # The review collects each failure in its own summary.
  for item in "${PO_SUMMARY[@]}"; do
    IFS='|' read -r status topic message <<<"$item"
    case "$status" in OK) status=ADEQUADO;; *) status=ATENCAO;; esac
    po_sec_result "selfcheck-$index" "$status" Toolkit "$topic $PO_DOT $message"
    index=$((index+1))
  done
}
po_run_named_module() {
  local part area status='NAO VERIFICADO' tools=${PO_ACTION_TOOLS[$1]:-}
  case "$1" in
    sshd) area=SSH ;;
    fail2ban) area=Fail2ban; if ! po_command_exists fail2ban-client; then status=ATENCAO; fi ;;
    updates) area=Atualizacoes; status='NAO APLICAVEL' ;;
    firewall) area=Firewall ;;
    sudo) area=Sudo; tools=${PO_ACTION_TOOLS[sudo_audit]} ;;
    docker) area=Docker; if ! po_command_exists docker; then status='NAO APLICAVEL'; fi ;;
  esac
  if [[ -n $tools ]] && ! po_require_tools "$tools"; then
    local -a absent
    po_missing_tools absent "$tools"
    po_sec_clear_area "$area"
    po_sec_result "$1" "$status" "$area" "${M[blocked]} $PO_DOT ${absent[*]}"
    return 0
  fi
  case "$1" in
    sshd|firewall|fail2ban|updates)
      "run_${1}_check" || return 1
      if [[ $(po_family) != unknown ]] && po_sec_ask "${M[correct]}"; then "po_${1}_apply_guided"; fi ;;
    sudo) po_sec_select_user || return 0; run_sudo_check "$PO_SEC_USER" ;;
    docker) run_docker_security_check ;;
    packages) run_packages_check ;;
    selfcheck) po_security_selfcheck ;;
    onboarding) po_security_onboarding ;;
    all)
      po_security_selfcheck
      po_sec_select_user || PO_SEC_USER=''
      for part in sshd sudo firewall fail2ban packages updates docker; do
        (( !PO_SEC_EOF )) || break
        if [[ $part == sudo ]]; then run_sudo_check "$PO_SEC_USER"
        else po_run_named_module "$part" || po_warn "${M[check_fail]} $PO_DOT $part"; fi
      done ;;
    *) po_fail "${M[invalid]} $PO_DOT $1"; return 1 ;;
  esac
}
po_run_with_summary() {
  local id=$1
  if [[ $id == all ]]; then id=review; fi
  if [[ $1 == all || $1 == onboarding ]]; then po_sec_reset; fi
  po_menu_header "${M[nav_$id]:-${M[$id]}}" "${M[screen_$id]}" "$PO_DOT $(po_detect_distro)" "${M[nav_security]}"
  po_warn_unsupported_distro
  if [[ -f /.dockerenv || -f /run/.containerenv ]]; then
    po_sec_result context 'NAO VERIFICADO' Contexto "${M[container_scope]}"
  fi
  po_run_named_module "$1" || po_warn "${M[check_fail]} $PO_DOT $1"
  po_sec_summary
}
po_security_open() {
  case "$1" in
    review) po_run_with_summary all ;;
    sudo) po_sudo_menu_loop; return ;;
    summary) po_sec_summary menu; if po_sec_ask "${M[export]}"; then po_sec_export || :; fi ;;
    admin)
      po_admin_guided || {
        (( $? != 125 )) || return 0
        po_warn "${M[check_fail]}"
      } ;;
    *) po_run_with_summary "$1" ;;
  esac
  (( PO_SEC_EOF )) || po_pause
}
main() {
  local mode=menu
  while (( $# )); do
    case "$1" in
      --lang) po_require_value "$@" || return 2; po_language "$2" || return 2; shift ;;
      --no-confirms) PO_CONFIRM_FLAG=$1 ;;
      --menu|--all|--onboarding) mode=${1#--} ;;
      --module) po_require_value "$@" || return 1; mode=$2; shift ;;
      --help|-h)
        printf '%s\n  %s [--lang CODE] [--no-confirms] [--menu | --all | --onboarding | --module NAME]\n' "${M[usage]}" "$0"
        printf '  --no-confirms  %s\n' "${M[no_confirms]}"
        printf '  sshd sudo firewall fail2ban packages updates docker selfcheck onboarding all\n'; return 0 ;;
      *) po_fail "${M[arguments]} $1"; return 1 ;;
    esac
    shift
  done
  case "$mode" in
    menu) po_submenu security ;;
    sshd|sudo|firewall|fail2ban|packages|updates|docker|selfcheck|onboarding|all)
      PO_PLAIN_TITLES=1 po_run_with_summary "$mode" ;;
    *) po_fail "${M[invalid]} $mode"; return 1 ;;
  esac
}
if [[ ${BASH_SOURCE[0]} == "$0" ]]; then main "$@"; fi
