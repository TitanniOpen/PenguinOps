#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later

po_sudo_command_string() {
  local item output=""
  for item in "$@"; do
    printf -v item '%q' "${item}"
    output+="${output:+ }${item}"
  done
  printf '%s\n' "${output}"
}

po_sudo_run_change() {
  local description="$1"
  shift
  local rendered
  rendered="$(po_sudo_command_string "$@")"

  po_sec_supported || return 1
  if ! po_confirm_critical_action "${description}" "${rendered}"; then
    po_info "${M[cancelled]}"
    PO_SEC_ACTIONS['sudo-edit']="${M[cancelled]}"
    return 1
  fi
  if ! po_require_sudo "${description}"; then
    return 1
  fi
  if po_run_as_root "$@"; then PO_SEC_ACTIONS['sudo-edit']="${M[done]}"; return 0; fi
  PO_SEC_ACTIONS['sudo-edit']="${M[failed]}"; return 1
}

po_sudo_show_runtime() {
  local status
  status="$(po_sudo_status)"
  if [[ ${1:-} != menu || ! -t 1 ]]; then po_section "${M[sudo_context]}"; fi
  po_info "${M[user]} $(id -un) (EUID ${EUID:-$(id -u)})"
  po_info "${M[source]} $(po_original_user)"
  case "${status}" in
    root) po_ok "root" ;;
    cached) po_ok "sudo $PO_DOT OK" ;;
    authentication-required) po_info "${M[authenticate]}" ;;
    unavailable) po_warn "${M[missing]}" ;;
  esac
}

po_sudo_read_target_user() {
  local default_user
  default_user="$(po_original_user)"
  read -r -p "${M[user]} [${default_user}]: " PO_TARGET_USER || return 1
  PO_TARGET_USER="${PO_TARGET_USER:-${default_user}}"
  if ! po_validate_username "${PO_TARGET_USER}" || ! id "${PO_TARGET_USER}" >/dev/null 2>&1; then
    po_fail "${M[invalid]}"
    return 1
  fi
}

run_sudo_check() {
  local target_user="$1" output group
  group=$(po_admin_group) || group=""

  if [[ ${2:-} != menu || ! -t 1 ]]; then po_section "${M[sudo_audit]}"; fi
  po_sec_clear_area Sudo
  po_sudo_show_runtime
  if [[ -z "${target_user}" ]]; then
    po_warn "${M[check_user]}"
    po_sec_result sudo-user 'NAO VERIFICADO' Sudo "${M[check_user]}"
    return 0
  fi
  if ! po_validate_username "${target_user}" || ! id "${target_user}" >/dev/null 2>&1; then
    po_fail "${M[invalid]}"
    po_sec_result sudo-user 'NAO VERIFICADO' Sudo "${M[invalid]}"
    return 0
  fi

  po_info "${M[group]} $(id -nG "${target_user}")"
  if [[ -n $group ]] && id -nG "${target_user}" | tr ' ' '\n' | grep -qx "$group"; then
    po_ok "${M[user]} ${target_user} $PO_DOT $group"
    po_sec_result sudo-group ADEQUADO Sudo "${M[group]} $PO_DOT $group"
  else
    po_warn "${M[user]} ${target_user} $PO_DOT ${M[not_found]} $PO_DOT $group"
    po_sec_result sudo-group ATENCAO Sudo "${M[check_user]} $PO_DOT $group"
  fi

  if po_require_tools "${PO_ACTION_TOOLS[sudo_audit]}" && po_require_sudo "${M[sudo_audit]}"; then
    if output=$(po_run_as_root env LC_ALL=C sudo -l -U "${target_user}" 2>&1); then
      printf '%s\n' "$output"
      po_sec_result sudo-effective ADEQUADO Sudo "${M[sudo_effective]}"
      if [[ "$output" == *'NOPASSWD: ALL'* ]]; then
        po_sec_result sudo-nopasswd ATENCAO Sudo "${M[sudo_warning]} $PO_DOT NOPASSWD: ALL"
      else po_sec_result sudo-nopasswd ADEQUADO Sudo "NOPASSWD: ALL $PO_DOT ${M[not_found]}"; fi
    else po_sec_result sudo-effective 'NAO VERIFICADO' Sudo "${M[check_fail]}"; fi
    if po_run_as_root visudo -c; then po_sec_result sudo-syntax ADEQUADO Sudo "visudo $PO_DOT OK"
    else po_sec_result sudo-syntax ATENCAO Sudo "visudo $PO_DOT ${M[failed]}"; fi
  else
    po_sec_result sudo-effective 'NAO VERIFICADO' Sudo "${M[permission]}"
  fi
}

po_sudo_validate_configuration() {
  if [[ ${1:-} != menu || ! -t 1 ]]; then po_section "${M[sudo_verify]}"; fi
  if ! po_command_exists visudo; then
    po_fail "${M[missing]} $PO_DOT visudo"
    return 1
  fi
  if ! po_require_sudo "${M[sudo_verify]}"; then return 1; fi
  po_run_as_root visudo -c
}

po_sudo_grant_group() {
  local group
  group=$(po_admin_group) || { po_warn "${M[unsupported]}"; return 1; }
  po_sudo_read_target_user || return 1
  if id -nG "${PO_TARGET_USER}" | tr ' ' '\n' | grep -qx "$group"; then
    po_info "${PO_TARGET_USER} $PO_DOT $group $PO_DOT ${M[unchanged]}"
    return 0
  fi
  po_sudo_run_change "${M[sudo_grant]} $group $PO_DOT $PO_TARGET_USER" usermod -aG "$group" "${PO_TARGET_USER}"
}

po_sudo_revoke_group() {
  local group
  group=$(po_admin_group) || { po_warn "${M[unsupported]}"; return 1; }
  po_sudo_read_target_user || return 1
  if ! id -nG "${PO_TARGET_USER}" | tr ' ' '\n' | grep -qx "$group"; then
    po_info "${PO_TARGET_USER} $PO_DOT $group $PO_DOT ${M[not_found]}"
    return 0
  fi
  po_warn "${M[sudo_lost]}"
  po_sudo_run_change "${M[sudo_revoke]} $group $PO_DOT $PO_TARGET_USER" gpasswd -d "${PO_TARGET_USER}" "$group"
}

po_sudo_build_rule() {
  local user="$1" commands="$2" nopasswd="$3"
  local prefix=""
  [[ "${nopasswd}" == "s" ]] && prefix="NOPASSWD: "
  printf '# Managed by PenguinOps\n%s ALL=(ALL:ALL) %s%s\n' "${user}" "${prefix}" "${commands}"
}

po_sudo_configure_rule() {
  local access_choice nopasswd="n" commands="ALL" raw command_item temp_file target_file backup_file
  local -a command_items=()

  po_sec_supported || return 1
  po_sudo_read_target_user || return 1
  if ! po_command_exists visudo; then
    po_fail "${M[missing]} $PO_DOT visudo"
    return 1
  fi
  if [[ -t 1 ]]; then
    po_menu_header "${M[sudo_rule]}" "${M[screen_sudo_rule]}" "$PO_DOT $PO_TARGET_USER" "${M[nav_security]}" sudo
  else po_menu_title "${M[sudo_rule]} $PO_DOT $PO_TARGET_USER"; fi
  po_menu_row 1 "${M[sudo_full]}"
  po_menu_row 2 "${M[sudo_limited]}"
  po_menu_back
  po_choice access_choice || return 1
  case "${access_choice}" in
    0) return 125 ;;
    1) commands="ALL" ;;
    2)
      read -r -p "${M[sudo_absolute]} $PO_ARROW " raw || return 1
      IFS=',' read -r -a command_items <<<"${raw}"
      commands=""
      for command_item in "${command_items[@]}"; do
        command_item="${command_item#"${command_item%%[![:space:]]*}"}"
        command_item="${command_item%"${command_item##*[![:space:]]}"}"
        if [[ ! $command_item =~ ^/[a-zA-Z0-9_/+.-]+$ || ! -f $command_item || ! -x $command_item ]]; then
          po_fail "${M[invalid]} ${command_item}"
          return 1
        fi
        commands+="${commands:+, }${command_item}"
      done
      [[ -n "${commands}" ]] || { po_fail "${M[invalid]}"; return 1; }
      ;;
    *) po_warn "${M[invalid]}"; return 1 ;;
  esac
  if po_ask_yes_no "${M[sudo_no_pass]}" "n"; then nopasswd="s"; fi
  if [[ "${nopasswd}" == "s" ]]; then
    po_warn "${M[sudo_warning]}"
  fi

  temp_file="$(mktemp "${TMPDIR:-/tmp}/penguinops-sudoers.XXXXXX")"
  trap 'rm -f -- "${temp_file:-}"; trap - RETURN' RETURN
  po_sudo_build_rule "${PO_TARGET_USER}" "${commands}" "${nopasswd}" >"${temp_file}"
  chmod 0440 "${temp_file}"
  po_show_planned_command "${M[preview]}" "$(tr '\n' ' ' <"${temp_file}")"

  if ! po_require_sudo "${M[sudo_create]}"; then return 1; fi
  if ! po_run_as_root visudo -cf "${temp_file}"; then
    po_fail "visudo $PO_DOT ${M[failed]}"
    return 1
  fi
  target_file="/etc/sudoers.d/penguinops-${PO_TARGET_USER}"
  if po_run_as_root test -L "$target_file"; then po_fail "${M[exists]}"; return 1; fi
  if po_run_as_root test -e "${target_file}" &&
    ! po_run_as_root grep -qx '# Managed by PenguinOps' "${target_file}"; then
    po_fail "${M[sudo_abort]}"
    return 1
  fi
  if ! po_confirm_critical_action "${M[sudo_create]} $PO_DOT ${PO_TARGET_USER}" "install -o root -g root -m 0440 ${temp_file} ${target_file}"; then
    po_info "${M[cancelled]}"
    return 0
  fi
  if po_run_as_root test -e "${target_file}"; then
    backup_file="${target_file}.bak.$(date +%F-%H%M%S-%N)"
    po_run_as_root cp -p -- "${target_file}" "${backup_file}" || return 1
    po_info "Backup $PO_DOT ${backup_file}"
  fi
  po_run_as_root install -o root -g root -m 0440 "${temp_file}" "${target_file}" || return 1
  if ! po_run_as_root visudo -c; then
    if [[ -n "${backup_file:-}" ]]; then po_run_as_root cp -p -- "$backup_file" "$target_file" || return 1
    else po_run_as_root rm -f -- "$target_file" || return 1; fi
    PO_SEC_ACTIONS['sudo-edit']="${M[restore]}"
    po_fail "${M[failed]} $PO_DOT ${M[restore]}"
    return 1
  fi
  PO_SEC_ACTIONS['sudo-edit']="${M[done]}"
  po_ok "${M[done]} $PO_DOT ${target_file}."
}

po_sudo_remove_rule() {
  local target_file
  po_sec_supported || return 1
  po_sudo_read_target_user || return 1
  target_file="/etc/sudoers.d/penguinops-${PO_TARGET_USER}"
  if ! po_require_sudo "${M[sudo_rule]}"; then return 1; fi
  if po_run_as_root test -L "$target_file"; then po_fail "${M[exists]}"; return 1; fi
  if ! po_run_as_root test -f "${target_file}"; then
    po_info "${M[not_found]} $PO_DOT ${target_file}"
    return 0
  fi
  if ! po_run_as_root grep -qx '# Managed by PenguinOps' "${target_file}"; then
    po_fail "${M[sudo_abort]}"
    return 1
  fi
  local backup_file
  backup_file="$target_file.bak.$(date +%F-%H%M%S-%N)"
  po_sudo_run_change "${M[sudo_remove]} $PO_DOT ${PO_TARGET_USER}" mv -- "$target_file" "$backup_file" || return 1
  po_info "Backup $PO_DOT $backup_file"
  if ! po_run_as_root visudo -c; then
    po_run_as_root mv -- "$backup_file" "$target_file" || { po_fail "${M[recovery_failed]}"; return 1; }
    PO_SEC_ACTIONS['sudo-edit']="${M[restore]}"
    return 1
  fi
}

PO_SUDO_ITEMS=(sudo_context sudo_audit sudo_verify sudo_grant sudo_revoke sudo_create sudo_remove)
po_print_sudo_menu() {
  local i group last='' tags
  po_menu_header sudo "${M[screen_sudo]}" '' "${M[nav_security]}"
  page=7 offset=${offset:-0}
  if (( PO_HEADER_ROWS )); then po_menu_group_page 7; fi
  po_menu_resume "$page" 7
  for ((i=offset; i<7 && i<offset+page; i++)); do
    case $i in
      0) group=audit tags=read ;;
      1|2) group=audit tags='sudo read' ;;
      3|4) group=admin_groups tags='sudo change' ;;
      *) group=sudo_rules tags='sudo change' ;;
    esac
    if [[ $group != "$last" ]]; then po_menu_heading "$group" 7; last=$group; fi
    if ! po_tools_available "${PO_ACTION_TOOLS[${PO_SUDO_ITEMS[i]}]:-}"; then tags+=' unavailable'; fi
    po_menu_row "$((i+1))" "${M[${PO_SUDO_ITEMS[i]}]}" "$tags"
  done
  if (( page < 7 )); then po_menu_keys previous next back
  else po_menu_back; fi
}

po_sudo_menu_loop() {
  local choice PO_TARGET_USER offset=0 page action
  while true; do
    po_print_sudo_menu
    po_choice choice || return 0
    if po_menu_turn "$page" 7; then continue; fi
    if [[ $choice =~ ^[1-7]$ ]]; then
      action=${PO_SUDO_ITEMS[choice-1]}
      if [[ -t 1 ]]; then po_menu_header "${M[$action]}" "${M[screen_$action]}" '' "${M[nav_security]}" sudo; fi
      if ! po_require_tools "${PO_ACTION_TOOLS[$action]:-}"; then po_pause; continue; fi
    fi
    PO_TARGET_USER=''
    case "${choice}" in
      1) po_sudo_show_runtime menu ;;
      2) if po_sudo_read_target_user; then run_sudo_check "${PO_TARGET_USER}" menu; po_sec_summary; fi ;;
      3) po_sudo_validate_configuration menu || po_warn "${M[check_fail]}" ;;
      4) po_sudo_grant_group || po_warn "${M[failed]}" ;;
      5) po_sudo_revoke_group || po_warn "${M[failed]}" ;;
      6) po_sudo_configure_rule || { (( $? != 125 )) || continue; po_warn "${M[failed]}"; } ;;
      7) po_sudo_remove_rule || po_warn "${M[failed]}" ;;
      0) return 0 ;;
      *) po_warn "${M[invalid]}"; continue ;;
    esac
    case "$choice" in 4|5|6|7) [[ -z "${PO_TARGET_USER:-}" ]] || run_sudo_check "$PO_TARGET_USER";; esac
    po_pause
  done
}
