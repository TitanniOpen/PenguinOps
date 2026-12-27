#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
declare -Ag PO_SEC_STATUS=() PO_SEC_AREA=() PO_SEC_MESSAGE=() PO_SEC_ACTIONS=()
declare -ag PO_SEC_ORDER=()
PO_SEC_EOF=0
PO_SEC_USER=""
PO_SEC_SSH_EFFECTIVE=""
PO_SEC_SSH_CONTEXT=""
PO_SEC_SSH_PORTS=""
PO_SEC_TX="$PROJECT_ROOT/tools/security/transaction.sh"

po_sec_reset() {
  PO_SEC_STATUS=(); PO_SEC_AREA=(); PO_SEC_MESSAGE=(); PO_SEC_ACTIONS=(); PO_SEC_ORDER=()
  PO_SEC_EOF=0
}
po_sec_display() {
  local id=$1 label area=${PO_SEC_AREA[$1]}
  case "${PO_SEC_STATUS[$id]}" in
    ADEQUADO) label=ok ;; ATENCAO) label=attention ;; 'NAO APLICAVEL') label=na ;; *) label=unknown ;;
  esac
  case "$area" in
    Administrador) area=${M[admin]} ;; Utilitarios) area=${M[packages]} ;;
    Atualizacoes) area=${M[updates]} ;; Contexto) area=${M[self_os]} ;;
    Onboarding) area=${M[onboarding]} ;; Toolkit) area=PenguinOps ;;
  esac
  po_message "$label" "$PO_COLOR_BOLD$area$PO_COLOR_RESET  ${PO_SEC_MESSAGE[$id]}" "${M[$label]}"
}
po_sec_result() {
  local id=$1
  [[ -n ${PO_SEC_STATUS[$id]:-} ]] || PO_SEC_ORDER+=("$id")
  PO_SEC_STATUS[$id]=$2 PO_SEC_AREA[$id]=$3 PO_SEC_MESSAGE[$id]=$4
  po_sec_display "$id"
}
po_sec_clear_area() {
  local id
  local -a remaining=()
  for id in "${PO_SEC_ORDER[@]}"; do
    if [[ ${PO_SEC_AREA[$id]} == "$1" && $id == "${2:-$id}" ]]; then
      unset 'PO_SEC_STATUS[$id]' 'PO_SEC_AREA[$id]' 'PO_SEC_MESSAGE[$id]'
    else remaining+=("$id"); fi
  done
  PO_SEC_ORDER=("${remaining[@]}")
}
po_sec_read() {
  if (( PO_SEC_EOF )); then return 1; fi
  if ! IFS= read -r -p "$2" "$1"; then PO_SEC_EOF=1; return 1; fi
}
po_sec_choice() {
  (( !PO_SEC_EOF )) || return 1
  if ! po_choice "$1"; then PO_SEC_EOF=1; return 1; fi
}
po_sec_ask() {
  local reply
  while po_sec_read reply "$1 [${M[yes]^}/${M[no]^}] (${M[no]}) "; do
    [[ -n $reply ]] || return 1
    po_answer_is "$reply" "${M[yes]}" && return 0
    po_answer_is "$reply" "${M[no]}" && return 1
    po_warn "${M[invalid]}"
  done
  return 1
}
po_sec_confirm() {
  local reply
  (( !PO_SEC_EOF )) || return 1
  po_warn "${2:-$1}"
  case "$1" in
    account|install-sudo|install-ufw|index|upgrade|fail2ban-index|fail2ban-install|fail2ban)
      po_sec_ask "${M[run]}"; return ;;
  esac
  [[ $PO_CONFIRM_FLAG != --no-confirms ]] || return 0
  po_sec_read reply "${M[confirm]} $PO_ARROW " || return 1
  [[ $reply == CONFIRM ]]
}
po_sec_supported() {
  [[ $(po_family) != unknown ]] || { po_warn "${M[unsupported]}"; return 1; }
}
po_sec_privilege() {
  po_require_sudo "$1" || { po_warn "${M[permission]}"; return 1; }
}
po_sec_action() {
  local id=$1 description=$2 status
  shift 2
  po_sec_supported || return 1
  po_warn "${M[warning]}"
  po_show_planned_command "${M[command]} [sudo]" "$(po_sudo_command_string "$@")"
  if ! po_sec_confirm "$id" "$description"; then PO_SEC_ACTIONS[$id]=${M[cancelled]}; return 1; fi
  if ! po_sec_privilege "$description"; then PO_SEC_ACTIONS[$id]=${M[denied]}; return 1; fi
  if po_run_as_root "$@"; then PO_SEC_ACTIONS[$id]=${M[done]}; return 0; else status=$?; fi
  PO_SEC_ACTIONS[$id]="${M[failed]} ($status)"
  return 1
}
po_sec_transaction() {
  local kind=$1 file=$2 status
  po_sec_supported || return 1
  po_info "${M[configured]} [sudo]"
  sed -n '1,100p' "$file"
  po_info "${M[recovery]}"
  if ! po_sec_confirm "$kind"; then PO_SEC_ACTIONS[$kind]=${M[cancelled]}; return 1; fi
  if ! po_sec_privilege "$kind"; then PO_SEC_ACTIONS[$kind]=${M[denied]}; return 1; fi
  if po_run_as_root bash "$PO_SEC_TX" apply "$kind" "$file" "${PO_SEC_SSH_CONTEXT:-}" "$PO_LANG" ${PO_CONFIRM_FLAG:+"$PO_CONFIRM_FLAG"}; then
    PO_SEC_ACTIONS[$kind]=${M[done]}; return 0
  else status=$?; fi
  PO_SEC_ACTIONS[$kind]="${M[transaction_error]} ($status)"
  return 1
}
po_sec_summary() {
  local id category color
  if [[ ${1:-} == menu && -t 1 ]]; then
    po_menu_header "${M[secure_summary]}" "${M[screen_summary]}" '' "${M[nav_security]}"
  else
    po_section "${M[secure_summary]}"
    if [[ -t 1 ]]; then po_rule; fi
  fi
  if (( ! ${#PO_SEC_ORDER[@]} )); then printf '%s\n' "${M[empty]}"; fi
  for category in ATENCAO 'NAO VERIFICADO' ADEQUADO 'NAO APLICAVEL'; do
    for id in "${PO_SEC_ORDER[@]}"; do
      if [[ ${PO_SEC_STATUS[$id]} == "$category" ]]; then po_sec_display "$id"; fi
    done
  done
  for id in "${!PO_SEC_ACTIONS[@]}"; do
    case "${PO_SEC_ACTIONS[$id]}" in
      "${M[done]}") color=$PO_COLOR_OK ;;
      "${M[failed]}"*|"${M[transaction_error]}"*) color=$PO_COLOR_FAIL ;;
      "${M[denied]}"|"${M[cancelled]}"|"${M[restore]}") color=$PO_COLOR_WARN ;;
      *) color='' ;;
    esac
    printf '%s / %s  %s%s%s\n' "${M[actions]}" "$id" "$color" "${PO_SEC_ACTIONS[$id]}" "$PO_COLOR_RESET"
  done
}
po_sec_export() {
  local output
  po_sec_read output "${M[report]} $PO_ARROW " || return 0
  [[ -n $output ]] || return 0
  if [[ ! -d $(dirname -- "$output") || -e $output || -L $output ]]; then po_warn "${M[exists]}"; return 1; fi
  if (umask 077; set -o noclobber; NO_COLOR=1 po_init_colors; po_sec_summary report >"$output"); then
    po_ok "${M[done]} $PO_DOT $output"
  else po_fail "${M[failed]} $PO_DOT $output"; return 1; fi
}
po_sec_select_user() {
  local user
  po_sec_read user "${M[user]} [${PO_SEC_USER:-$(po_original_user)}] $PO_ARROW " || return 1
  user=${user:-${PO_SEC_USER:-$(po_original_user)}}
  if ! po_validate_username "$user" || ! id "$user" >/dev/null 2>&1 || [[ $(id -u "$user") == 0 ]]; then
    po_warn "${M[check_user]}"; return 1
  fi
  if [[ $user != "$PO_SEC_USER" ]]; then po_sec_clear_area Administrador; fi
  PO_SEC_USER=$user
}
po_sec_verify_access() {
  po_sec_clear_area Administrador access
  [[ -n $PO_SEC_USER ]] || po_sec_select_user || return 1
  po_info "$PO_SEC_USER $PO_DOT ${M[second]}"
  po_sec_ask "${M[access]}" || return 1
  po_sec_result access ADEQUADO Administrador "$PO_SEC_USER $PO_DOT ${M[access_ok]}"
}
