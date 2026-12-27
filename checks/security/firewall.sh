#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
run_firewall_check() {
  local output tool found=0
  local -a tools=(ss)
  po_sec_clear_area Firewall
  po_section "${M[firewall]}"
  if ! po_firewall_available; then
    case $(po_family) in deb) tools+=(ufw) ;; rpm) tools+=(firewall-cmd) ;; esac
  fi
  po_require_tools "${tools[@]}" || :
  if ! po_command_exists ss && ! po_firewall_available; then
    po_sec_result firewall-tools 'NAO VERIFICADO' Firewall "${M[missing]} $PO_DOT ${tools[*]}"
    return 1
  fi
  po_sec_privilege "${M[firewall]}" || {
    po_sec_result firewall-access 'NAO VERIFICADO' Firewall "${M[permission]}"; return 0;
  }
  if po_command_exists ufw; then
    found=1
    if output=$(po_run_as_root env LC_ALL=C ufw status verbose 2>&1); then
      printf '%s\n' "$output"
      case "$output" in
        *"Status: active"*) po_sec_result ufw ADEQUADO Firewall "UFW $PO_DOT ${M[active]}" ;;
        *"Status: inactive"*) po_sec_result ufw ATENCAO Firewall "UFW $PO_DOT ${M[inactive]}" ;;
        *) po_sec_result ufw 'NAO VERIFICADO' Firewall "${M[unknown]} $PO_DOT UFW" ;;
      esac
    else po_sec_result ufw 'NAO VERIFICADO' Firewall "${M[check_fail]} $PO_DOT UFW"; fi
  fi
  if po_command_exists firewall-cmd; then
    found=1
    if po_run_as_root firewall-cmd --state && po_run_as_root firewall-cmd --get-active-zones &&
       po_run_as_root firewall-cmd --list-all-zones; then
      po_sec_result firewalld ADEQUADO Firewall "firewalld $PO_DOT ${M[active]}"
    else po_sec_result firewalld 'NAO VERIFICADO' Firewall "firewalld $PO_DOT ${M[check_fail]}"; fi
  fi
  for tool in nft iptables-save ip6tables-save; do
    po_command_exists "$tool" || continue
    found=1
    po_info "$tool"
    if [[ $tool == nft ]]; then
      if ! po_run_as_root nft list ruleset; then po_sec_result "fw-$tool" 'NAO VERIFICADO' Firewall "${M[failed]} $PO_DOT $tool"; fi
    elif ! po_run_as_root "$tool"; then po_sec_result "fw-$tool" 'NAO VERIFICADO' Firewall "${M[failed]} $PO_DOT $tool"; fi
  done
  if (( !found )); then po_sec_result firewall-tools 'NAO VERIFICADO' Firewall "${M[missing]} $PO_DOT ${M[firewall]}"; fi
  if po_command_exists ss; then
    po_info "${M[ports]} $PO_DOT TCP/UDP"
    if ! po_run_as_root ss -lntup; then po_sec_result firewall-ports 'NAO VERIFICADO' Firewall "${M[check_fail]} $PO_DOT ss"; fi
  else po_sec_result firewall-ports 'NAO VERIFICADO' Firewall "${M[missing]} $PO_DOT ss"; fi
  po_info "${M[fw_docker]}"
}

po_firewall_apply_guided() {
  local action port protocol source file choice result=0 kind=ufw zone=''
  local -a tools=("${PO_ACTION_TOOLS[transaction]}")
  po_sec_supported || return 1
  if [[ $(po_family) == rpm ]]; then tools+=(firewall-cmd); fi
  po_require_tools "${tools[@]}" || return 1
  po_sec_privilege "${M[firewall]}" || return 1
  if po_command_exists firewall-cmd && po_run_as_root firewall-cmd --state >/dev/null 2>&1; then
    kind=firewalld
    po_info "${M[fire_live]}"
    po_run_as_root firewall-cmd --get-active-zones || return 1
    po_sec_read zone "${M[zone]} $PO_ARROW " || return 1
    [[ $zone =~ ^[[:alnum:]_][[:alnum:]_.-]*$ ]] || return 1
    po_run_as_root firewall-cmd --zone="$zone" --list-all || return 1
  else
    if [[ $(po_family) == rpm ]]; then po_warn "firewalld $PO_DOT ${M[inactive]}"; return 1; fi
    if po_command_exists nft; then tools+=(jq); fi
    po_require_tools ufw iptables-save ip6tables-save "${tools[@]}" || return 1
    po_run_as_root bash "$PO_SEC_TX" inspect-firewall || { po_warn "${M[fire_unsafe]}"; return 1; }
    po_run_as_root env LC_ALL=C ufw status numbered || return 1
  fi
  po_menu_header "$kind" "${M[screen_firewall_rules]}" '' "${M[nav_security]}" "${M[firewall]}"
  po_menu_row 1 "${M[fire_add]}" change
  po_menu_row 2 "${M[fire_del]}" change
  if [[ $kind == ufw ]]; then po_menu_row 3 "${M[fire_enable]}" change; fi
  po_menu_back
  po_sec_choice choice || return 0
  case "$choice" in
    0) return 0 ;;
    1|2)
      action=allow; [[ $choice != 2 ]] || action=delete
      po_sec_read port "${M[port]} $PO_ARROW " && po_sec_read protocol "${M[protocol]} [tcp] " &&
        po_sec_read source "${M[source]} IP/CIDR [any] " || return 1
      protocol=${protocol:-tcp}; source=${source:-any}
      [[ $port =~ ^[1-9][0-9]{0,4}$ && $protocol =~ ^(tcp|udp)$ && $source =~ ^(any|[a-fA-F0-9:./]+)$ ]] && (( port <= 65535 )) ||
        { po_warn "${M[invalid]}"; return 1; }
      file=$(mktemp) || return 1
      printf '%s %s %s %s%s\n' "$action" "$port" "$protocol" "$source" "${zone:+ $zone}" >"$file" ;;
    3)
      [[ $kind == ufw ]] || return 1
      po_sshd_collect && [[ -n $PO_SEC_SSH_PORTS ]] || return 1
      po_sec_read source "SSH $PO_DOT ${M[source]} IP/CIDR [any] " || return 1
      source=${source:-any}
      [[ $source =~ ^(any|[a-fA-F0-9:./]+)$ ]] || return 1
      po_info "${M[review_ports]}"
      po_sec_ask "${M[coverage]}" || return 1
      file=$(mktemp) || return 1
      while read -r port; do printf 'allow %s tcp %s\n' "$port" "$source" || return 1; done <<<"$PO_SEC_SSH_PORTS" >"$file"
      printf 'incoming-deny\noutgoing-allow\nenable\n' >>"$file" ;;
    *) po_warn "${M[invalid]}"; return 1 ;;
  esac
  if [[ $kind == ufw ]] && ! po_run_as_root bash "$PO_SEC_TX" preview-ufw "$file"; then rm -f -- "$file"; return 1; fi
  po_sec_transaction "$kind" "$file" || result=$?
  rm -f -- "$file"
  run_firewall_check
  return "$result"
}
